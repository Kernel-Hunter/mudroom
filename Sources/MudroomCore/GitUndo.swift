#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import Foundation

/// Whether `undo` may touch a `.git` directory. Rolling back path by path
/// isn't enough there: the files depend on each other, and git adds files
/// Mudroom never wrote. So the whole directory is compared with what the apply
/// left, before anything in the project is written:
/// - if HEAD, a ref the apply wrote, packed-refs, the index or an operation in
///   progress differs, or objects are gone, nothing at all is undone;
/// - `--force` may replace a changed index, config or hook (a copy is saved),
///   never HEAD, a ref or the branch HEAD names;
/// - objects are never deleted; reflogs and scratch files that moved on stay;
/// - a repository the apply created is removed only if nothing has touched it.
enum GitUndo {
    /// File in a rollback bundle: each git directory as it was before the apply.
    static let recordName = "git.json"
    /// Path inside a git directory -> what's there (a hash; "" for objects).
    typealias Listing = [String: String]

    enum Kind { case object, scratch, looseRef, setting, index, head, other }

    /// "sub/.git/refs/heads/x" -> ("sub/.git", "refs/heads/x").
    static func split(_ path: String) -> (dir: String, rel: String)? {
        guard let dir = Applier.gitDirectory(of: path) else { return nil }
        return (dir, String(path.split(separator: "/").joined(separator: "/").dropFirst(dir.count + 1)))
    }

    /// Submodules' own git directories under modules/, told apart by their
    /// files: a submodule's folder may be named `logs` or `objects`.
    static func moduleRoots(_ gitDir: URL, files: some Sequence<String>) -> [String] {
        files.filter { $0.hasPrefix("modules/") && $0.hasSuffix("/HEAD") }.map { String($0.dropLast(5)) }.filter { root in
            ["objects", "commondir"].contains { FileManager.default.fileExists(atPath: gitDir.appendingPathComponent(root + "/" + $0).path) }
        }
    }

    static func kind(_ rel: String, roots: [String] = []) -> Kind {
        var inner = Substring(rel)
        if let root = roots.filter({ rel.hasPrefix($0 + "/") }).max(by: { $0.count < $1.count }) {
            inner = inner.dropFirst(root.count + 1)
        }
        var parts = inner.split(separator: "/").map(String.init)
        if parts.first == "worktrees", parts.count > 2 { parts.removeFirst(2) }
        guard let first = parts.first else { return .other }
        switch first {
        case "objects": return .object  // alternates too: it only adds places to find them
        case "lfs": return parts.count > 1 && parts[1] == "objects" ? .object : .other
        case "logs", "COMMIT_EDITMSG", "ORIG_HEAD", "FETCH_HEAD": return .scratch
        case "refs": return .looseRef
        case "config", "config.worktree", "hooks", "info", "description": return .setting
        case "index": return parts.count == 1 ? .index : .other
        case "packed-refs", "reftable", "rebase-merge", "rebase-apply", "sequencer": return .head
        default:
            // MERGE_HEAD, SQUASH_MSG, BISECT_LOG: something is in progress.
            let busy = first.hasSuffix("_HEAD") || first.hasSuffix("_MSG") || first.hasPrefix("MERGE_") || first.hasPrefix("BISECT_")
            return first == "HEAD" || busy ? .head : .other
        }
    }

    /// Every file of a git directory, leaving out reflogs and scratch files.
    /// Empty if there's none; nil if it can't be read.
    static func scan(_ gitDir: URL) -> Listing? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: gitDir.path) else { return [:] }
        guard let found = try? fm.subpathsOfDirectory(atPath: gitDir.path) else { return nil }
        let names = found.map { $0.replacingOccurrences(of: "\\", with: "/") }
        let roots = moduleRoots(gitDir, files: names)
        var listing: Listing = [:]
        for rel in names {
            let name = rel.split(separator: "/").last ?? ""
            // Not git's state; `.mudroom-` is a temp file a killed apply left.
            if rel.hasPrefix("fsmonitor--daemon") || name == ".DS_Store" || name.hasPrefix(".mudroom-") { continue }
            let kind = kind(rel, roots: roots)
            if kind == .scratch { continue }
            let url = gitDir.appendingPathComponent(rel)
            // Objects are named by their content, and packs are big: don't read them.
            if kind == .object {
                var isDirectory: ObjCBool = false
                if fm.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue { listing[rel] = "" }
                continue
            }
            switch try? FileNode.read(at: url) {
            case .file(_, _, let sha):
                listing[rel] = kind == .index ? (try? Data(contentsOf: url)).flatMap(indexDigest) ?? sha : sha
            case .symlink(let target): listing[rel] = "link:" + target
            case nil: return nil
            default: continue
            }
        }
        return listing
    }

    // MARK: - Review

    struct Verdict {
        /// Why nothing may be undone; nil if it may.
        var refusal: String?
        /// Changed paths `--force` replaces, after saving a copy.
        var overwrite: Set<String> = []
        /// Entry paths that are git objects, or reflogs and scratch files.
        var objects: Set<String> = []
        var scratch: Set<String> = []
    }

    private struct Problem {
        let rel: String
        let why: String
        let forceable: Bool
    }

    /// Decides, before anything is written, whether the entries in git
    /// directory `dir` may be rolled back. `before` is the directory as it was
    /// before the apply, `base` the session's copy of the project.
    static func review(_ dir: String, entries: [RollbackEntry], before: Listing, project: URL, base: URL,
                       bundle: URL, force: Bool) -> Verdict {
        var verdict = Verdict()
        let gitDir = project.appendingPathComponent(dir)
        guard let now = scan(gitDir) else {
            verdict.refusal = "left as it is: it can't be read, so nothing was undone."
            return verdict
        }
        let roots = moduleRoots(gitDir, files: Set(now.keys).union(before.keys))
        let written = Dictionary(grouping: entries.filter { split($0.path)?.dir == dir }, by: { split($0.path)!.rel })
        // Repositories the apply made (the whole one, or a submodule's): undo
        // would take HEAD away from them.
        let made = ([""] + roots.map { $0 + "/" }).filter { written[$0 + "HEAD"]?.contains { $0.prior == .absent } == true }
        var problems: [Problem] = []
        // Work committed on the branch HEAD names would be staged in reverse,
        // whether or not the apply wrote that branch.
        for (rel, _) in now where (rel == "HEAD" || rel.hasSuffix("/HEAD")) && kind(rel, roots: roots) == .head {
            guard let line = try? String(contentsOf: gitDir.appendingPathComponent(rel), encoding: .utf8),
                  line.hasPrefix("ref: ") else { continue }
            let module = roots.filter { rel.hasPrefix($0 + "/") }.max { $0.count < $1.count }.map { $0 + "/" } ?? ""
            let ref = module + line.dropFirst(5).trimmingCharacters(in: .whitespacesAndNewlines)
            if written[ref] == nil && now[ref] != before[ref] {
                problems.append(Problem(rel: ref, why: "changed after the apply", forceable: false))
            }
        }
        for rel in Set(now.keys).union(before.keys).union(written.keys).sorted() where !rel.isEmpty {
            let kind = kind(rel, roots: roots)
            let mine = written[rel] ?? []
            let created = made.contains { rel.hasPrefix($0) }
            if kind == .object { mine.forEach { verdict.objects.insert($0.path) } }
            if kind == .scratch {
                mine.forEach { verdict.scratch.insert($0.path) }
                continue
            }
            if mine.isEmpty {
                if kind == .object {
                    if before[rel] != nil && now[rel] == nil {
                        problems.append(Problem(rel: rel, why: "was removed since the apply", forceable: false))
                    }
                } else if now[rel] != before[rel] && (created || (kind != .looseRef && kind != .setting)) {
                    // A branch the user made, or a config change, isn't
                    // touched by undo and can stay.
                    // An unknown file is left where it is by undo; locks and
                    // a changed history depth are not.
                    let unknown = kind == .index || (kind == .other && !rel.hasSuffix(".lock") && !rel.hasSuffix("shallow"))
                    // Something git needs may be gone: never forced past.
                    let gone = now[rel] == nil
                    problems.append(Problem(rel: rel, why: gone ? "was removed since the apply" : "changed after the apply",
                                            forceable: !created && !gone && unknown))
                }
                continue
            }
            let target = project.appendingPathComponent(mine[0].path)
            let current = (try? FileNode.read(at: target)) ?? .unreadable(reason: "lstat failed")
            #if !os(Windows)
            let folder = target.deletingLastPathComponent().path
            if kind != .object && !mine.contains(where: { current == $0.prior })
                && FileManager.default.fileExists(atPath: folder) && access(folder, W_OK) != 0 {
                problems.append(Problem(rel: rel, why: "is in a folder that can't be written", forceable: false))
                continue
            }
            #endif
            if kind == .object { continue }
            if mine.contains(where: { current == $0.applied || current == $0.prior || ($0.pending == true && current == .absent) }) { continue }
            // Directories hold nothing of their own.
            if mine.allSatisfy({ $0.prior.isDirectory || $0.applied.isDirectory }) && (current == .absent || current.isDirectory) { continue }
            // `git status` rewrites the index without changing what's in it.
            if kind == .index, let digest = now[rel], mine.contains(where: { e in
                digest == e.index || digest == e.backup.flatMap { try? Data(contentsOf: bundle.appendingPathComponent($0)) }.flatMap(indexDigest)
            }) { continue }
            let forceable = !created && (kind == .index || kind == .setting || kind == .other)
            if force && forceable { verdict.overwrite.insert(mine[0].path) }
            problems.append(Problem(rel: rel, why: "changed after the apply", forceable: forceable))
        }
        if let first = problems.first(where: { !$0.forceable }) ?? problems.first, !(force && problems.allSatisfy(\.forceable)) {
            var text = "left as it is: \(first.rel) \(first.why), so undoing could lose your work or break the repository. Nothing was undone."
            if problems.allSatisfy(\.forceable) {
                text += " --force undoes it anyway, after saving a copy of what it replaces."
            } else if dir == ".git", let command = command(entries, base: base, bundle: bundle) {
                text += " To go back to before the apply with git instead: \(command)."
            } else {
                text += " Use git to take the repository back yourself."
            }
            verdict.refusal = text
        }
        return verdict
    }

    /// The git commands back to the commit before the apply, when one branch
    /// moved. Only names that are safe to paste into a shell: the agent may
    /// have chosen them.
    private static func command(_ entries: [RollbackEntry], base: URL, bundle: URL) -> String? {
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._/-")
        let packed = packedRefs(base.appendingPathComponent(".git/packed-refs"))
        let branches = entries.compactMap { e -> (String, String)? in
            guard let (dir, rel) = split(e.path), dir == ".git", rel.hasPrefix("refs/heads/") else { return nil }
            let loose = e.backup.flatMap { try? String(contentsOf: bundle.appendingPathComponent($0), encoding: .utf8) }
            guard let sha = (loose ?? packed[rel])?.trimmingCharacters(in: .whitespacesAndNewlines),
                  sha.count >= 40, sha.allSatisfy(\.isHexDigit) else { return nil }
            let name = String(rel.dropFirst("refs/heads/".count))
            guard !name.hasPrefix("-"), name.unicodeScalars.allSatisfy(safe.contains) else { return nil }
            return (name, sha)
        }
        guard branches.count == 1, let (name, sha) = branches.first else { return nil }
        return "git switch \(name), git branch my-work, then git reset --keep \(sha.prefix(12))"
    }

    private static func packedRefs(_ file: URL) -> [String: String] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [:] }
        return text.split(whereSeparator: \.isNewline).reduce(into: [:]) { refs, line in
            let fields = line.split(separator: " ")
            if fields.count == 2 && !line.hasPrefix("#") { refs[String(fields[1])] = String(fields[0]) }
        }
    }

    // MARK: - Index

    /// A hash of what a git index stages (path, mode, object, flags), leaving
    /// out the file timestamps git refreshes. Nil for anything it can't read
    /// fully: a split index, SHA-256 objects, a broken file.
    static func indexDigest(_ data: Data) -> String? {
        let b = [UInt8](data)
        func number(_ at: Int, _ bytes: Int) -> Int { b[at..<at + bytes].reduce(0) { $0 << 8 | Int($1) } }
        guard b.count >= 32, b.starts(with: Array("DIRC".utf8)) else { return nil }
        let version = number(4, 4), end = b.count - 20
        guard (2...4).contains(version) else { return nil }
        var at = 12, previous: [UInt8] = [], staged = Data()
        for _ in 0..<number(8, 4) {
            let start = at
            guard at + 64 <= end else { return nil }
            let flags = number(at + 60, 2)
            staged.append(contentsOf: b[at + 24..<at + 28])  // mode
            staged.append(contentsOf: b[at + 40..<at + 60])  // object
            staged.append(UInt8(flags >> 8 & 0xB0))          // assume-valid, stage
            at += 62
            if flags & 0x4000 != 0 {
                staged.append(contentsOf: b[at..<at + 2])    // skip-worktree, intent-to-add
                at += 2
            }
            // Version 4 keeps the start of the previous name.
            var strip = previous.count
            if version == 4 {
                var byte = b[at]
                strip = Int(byte & 127)
                at += 1
                while byte & 128 != 0 {
                    guard at < end, strip < 1 << 24 else { return nil }
                    byte = b[at]
                    at += 1
                    strip = (strip + 1) << 7 | Int(byte & 127)
                }
            }
            guard at < end, strip <= previous.count, let nul = b[at..<end].firstIndex(of: 0) else { return nil }
            previous = Array(previous.dropLast(strip)) + b[at..<nul]
            staged.append(contentsOf: previous)
            staged.append(0)
            at = version == 4 ? nul + 1 : start + ((nul - start + 8) & ~7)
        }
        // Extensions must end exactly at the checksum.
        while at < end {
            guard at + 8 <= end, !b[at..<at + 4].elementsEqual("link".utf8) else { return nil }
            at += 8 + number(at + 4, 4)
        }
        return at == end ? SafeFS.sha256(staged) : nil
    }
}
