import Foundation

/// What `undo` may do inside a `.git` directory. Rolling back path by path
/// isn't enough there: the files depend on each other, and git adds files
/// Mudroom never wrote. So:
/// - object files are never deleted (a later commit, branch or reflog may
///   need them), only put back if something removed them;
/// - if HEAD, a ref, the index or a setting changed since the apply, the
///   whole `.git` is left as it is;
/// - `--force` may replace a changed index or setting (a copy is saved),
///   never HEAD or a ref;
/// - reflogs and scratch files that moved on stay as they are.
enum GitUndo {
    enum Kind { case object, ref, index, scratch, other }

    /// "sub/.git/refs/heads/x" -> ("sub/.git", "refs/heads/x").
    static func split(_ path: String) -> (dir: String, rel: String)? {
        guard let dir = Applier.gitDirectory(of: path) else { return nil }
        return (dir, String(path.split(separator: "/").joined(separator: "/").dropFirst(dir.count + 1)))
    }

    static func kind(_ rel: String) -> Kind {
        var parts = rel.split(separator: "/").map(String.init)
        // A submodule's or linked worktree's own git directory.
        if parts.first == "modules", parts.count > 2 {
            let start = parts.indices.dropFirst(2).first { ["objects", "lfs", "refs", "logs", "reftable"].contains(parts[$0]) }
            parts = Array(parts[(start ?? parts.count - 1)...])
        } else if parts.first == "worktrees", parts.count > 2 {
            parts.removeFirst(2)
        }
        guard let first = parts.first else { return .other }
        switch first {
        case "objects": return parts == ["objects", "info", "alternates"] ? .other : .object
        case "lfs": return parts.count > 1 && parts[1] == "objects" ? .object : .other
        case "logs": return .scratch
        case "COMMIT_EDITMSG", "ORIG_HEAD", "FETCH_HEAD": return .scratch
        case "refs", "reftable", "HEAD", "packed-refs": return .ref
        case "index": return parts.count == 1 ? .index : .other
        default: return .other
        }
    }

    /// What to remember about a file the apply is writing, so a later undo can
    /// tell whether git has moved on: the index's entries, or a ref's line.
    static func content(of path: String, at file: URL) -> String? {
        guard let (_, rel) = split(path) else { return nil }
        let kind = kind(rel)
        guard kind == .index || kind == .ref, rel != "packed-refs", let data = try? Data(contentsOf: file) else { return nil }
        if kind == .index { return indexDigest(data) }
        return String(decoding: data.prefix(256), as: UTF8.self).split(whereSeparator: \.isNewline).first.map(String.init)
    }

    // MARK: - Review

    struct Review {
        /// Git directories to leave alone, with why.
        var kept: [String: String] = [:]
        /// Changed paths `--force` replaces, after saving a copy.
        var overwrite: Set<String> = []
    }

    /// Decides, before anything is written, what may be restored in each
    /// `.git` directory among `entries` (the ones not undone yet).
    static func review(_ entries: [RollbackEntry], project: URL, bundle: URL, force: Bool) -> Review {
        var review = Review()
        var changed: [String: [(rel: String, kind: Kind)]] = [:]
        /// True if packed-refs is exactly what this apply wrote.
        func packedIsOurs(_ path: String) -> Bool {
            guard let e = entries.first(where: { $0.path == path }), e.applied != .absent else { return false }
            return (try? FileNode.read(at: project.appendingPathComponent(path))) == e.applied
        }
        for entry in entries {
            guard let (dir, rel) = split(entry.path) else { continue }
            let kind = kind(rel)
            guard kind != .object, kind != .scratch else { continue }
            let target = project.appendingPathComponent(entry.path)
            let current = (try? FileNode.read(at: target)) ?? .unreadable(reason: "lstat failed")
            if entry.pending == true && current == .absent { continue }
            // Directories hold nothing of their own.
            if (entry.prior.isDirectory || entry.applied.isDirectory) && (current == .absent || current.isDirectory) { continue }

            var same = current == entry.applied || current == entry.prior
            // `git pack-refs` and `gc` move a ref's value out of its file.
            if kind == .ref, current == .absent, let at = entry.path.range(of: "/refs/") {
                let packed = entry.path[..<at.lowerBound] + "/packed-refs"
                if !packedIsOurs(String(packed)),
                   packedNames(project.appendingPathComponent(String(packed))).contains(String(entry.path[entry.path.index(after: at.lowerBound)...])) {
                    same = false
                }
            }
            // `git status` rewrites the index without changing what's in it.
            if !same, kind == .index, let data = try? Data(contentsOf: target), let now = indexDigest(data) {
                let backup = entry.backup.flatMap { try? Data(contentsOf: bundle.appendingPathComponent($0)) }
                same = now == entry.content || now == backup.flatMap(indexDigest)
            }
            if !same {
                if force && kind != .ref { review.overwrite.insert(entry.path) } else { changed[dir, default: []].append((rel, kind)) }
            }
        }
        for (dir, paths) in changed {
            review.kept[dir] = reason(paths, entries: entries.filter { split($0.path)?.dir == dir })
        }
        return review
    }

    private static func reason(_ changed: [(rel: String, kind: Kind)], entries: [RollbackEntry]) -> String {
        let first = changed.first { $0.kind == .ref } ?? changed[0]
        let what = "left as it is: \(first.rel) changed after the apply, so restoring it could lose your work."
        guard first.kind == .ref else { return what + " --force replaces it, after saving a copy." }
        return what + " To undo it anyway, keep your work on a branch (git branch my-work), put the repository back where the apply left it"
            + (command(entries).map { " (\($0))" } ?? "") + ", then run undo again."
    }

    /// The git command back to the applied commit, when one branch moved. Only
    /// names that are safe to paste into a shell: the agent chose them.
    private static func command(_ entries: [RollbackEntry]) -> String? {
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._/-")
        let branches = entries.compactMap { e -> (String, String)? in
            guard let rel = split(e.path)?.rel, rel.hasPrefix("refs/heads/"), let sha = e.content,
                  sha.count >= 40, sha.allSatisfy(\.isHexDigit) else { return nil }
            let name = String(rel.dropFirst("refs/heads/".count))
            guard !name.hasPrefix("-"), name.unicodeScalars.allSatisfy(safe.contains) else { return nil }
            return (name, sha)
        }
        guard branches.count == 1, let (name, sha) = branches.first else { return nil }
        return "git switch \(name), then git reset --keep \(sha.prefix(12))"
    }

    static func packedNames(_ file: URL) -> Set<String> {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return Set(String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).compactMap { line in
            let fields = line.split(separator: " ")
            return fields.count == 2 && !line.hasPrefix("#") ? String(fields[1]) : nil
        })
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
