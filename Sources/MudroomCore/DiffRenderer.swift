import Foundation

/// Turns a `DiffResult` into text for a terminal.
///
/// Text diffs come from `LineDiff` (no `git` process per file) and files are
/// read with `SafeFS`, so a symlink or FIFO planted in work/ can't redirect
/// or stall the output.
public struct DiffRenderer: Sendable {
    public let base: URL
    public let work: URL

    /// Bigger files are summarised by size instead of diffed line by line.
    public static let maxDiffBytes: Int64 = 8 << 20

    public init(base: URL, work: URL) {
        self.base = base
        self.work = work
    }

    public static func octal(_ mode: UInt16) -> String { String(mode, radix: 8) }

    public static func sizeString(_ bytes: Int64?) -> String {
        guard let bytes else { return "-" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// One line per change, e.g. "M  src/app.swift".
    public func statLine(_ c: Change) -> String {
        var line = "\(Self.code(c.kind))  \(TextLines.visible(c.path))\(c.after.isDirectory || (c.kind == .deleted && c.before.isDirectory) ? "/" : "")"
        if let m1 = c.before.mode, let m2 = c.after.mode, m1 != m2 {
            line += "  (mode \(Self.octal(m1)) -> \(Self.octal(m2)))"
        }
        switch (c.kind, c.before, c.after) {
        case (.symlinkChanged, .symlink(let t1), .symlink(let t2)):
            line += "  (\(TextLines.visible(t1)) -> \(TextLines.visible(t2)))"
        case (.added, _, .symlink(let t)):
            line += "  -> \(TextLines.visible(t))"
        case (.typeChanged, let b, let a):
            line += "  (\(b.kindName) -> \(a.kindName))"
        case (.unreadable, .unreadable(let why), _), (.unreadable, _, .unreadable(let why)):
            line += "  (unreadable: \(why); not applied)"
        default:
            break
        }
        if let mode = c.after.mode, mode & 0o6000 != 0 {
            line += "  ! setuid/setgid bit, dropped on apply"
        }
        if let risk = Differ.hostRisk(c.path) {
            line += "  ! \(risk)"
        } else if let note = Differ.agentArtifact(c.path) {
            line += "  ~ \(note)"
        }
        return line
    }

    public func stat(_ result: DiffResult) -> String {
        var out: [String] = []
        writeStat(result) { out.append($0) }
        return out.joined(separator: "\n")
    }

    /// Streams the stat lines, one call per line. With `limit`, at most that
    /// many paths are listed (an `npm install` adds tens of thousands, which
    /// would push the agent's own output out of the terminal's scrollback).
    public func writeStat(_ result: DiffResult, limit: Int? = nil, _ emit: (String) -> Void) {
        let shown = limit.map { min($0, result.changes.count) } ?? result.changes.count
        for c in result.changes.prefix(shown) { emit(statLine(c)) }
        if shown < result.changes.count {
            emit("... and \(result.changes.count - shown) more (all of them: mudroom diff <session> --stat)")
        }
        if !result.gitMetadataChanges.isEmpty {
            emit("git metadata changed (\(Self.entries(result.gitMetadataChanges.count)) under .git/)")
        }
        writeExcluded(result, emit)
        if result.changes.isEmpty && result.gitMetadataChanges.isEmpty {
            if result.excludedChanges.isEmpty { emit("no changes") }
            return
        }
        var counts: [ChangeKind: Int] = [:]
        for c in result.changes { counts[c.kind, default: 0] += 1 }
        let summary = ChangeKind.allCases.compactMap { k in counts[k].map { "\($0) \(k.rawValue)" } }
        if !summary.isEmpty { emit(summary.joined(separator: ", ")) }
    }

    /// One JSON object for a change, for scripts and CI. Keys: `path`,
    /// `kind`, `before` and `after` (each with `type`, and `mode`, `size`,
    /// `sha256` or `target` where they apply), plus `risk`, `note` and
    /// `setuid` when the text diff would mark the line.
    public func jsonLine(_ c: Change) -> String {
        var obj: [String: Any] = ["path": c.path, "kind": c.kind.rawValue,
                                  "before": Self.jsonNode(c.before), "after": Self.jsonNode(c.after)]
        if let mode = c.after.mode, mode & 0o6000 != 0 { obj["setuid"] = true }
        if let risk = Differ.hostRisk(c.path) {
            obj["risk"] = risk
        } else if let note = Differ.agentArtifact(c.path) {
            obj["note"] = note
        }
        return Self.encode(obj)
    }

    /// Streams the changes as JSON lines (one object per line). Paths on the
    /// exclude list come as `{"path": ..., "kind": "excluded"}`.
    public func writeJSON(_ result: DiffResult, _ emit: (String) -> Void) {
        for c in result.changes { emit(jsonLine(c)) }
        if !result.gitMetadataChanges.isEmpty {
            emit(Self.encode(["kind": "git-metadata", "entries": result.gitMetadataChanges.count]))
        }
        for name in result.excludedNames { emit(Self.encode(["path": name, "kind": "excluded"])) }
    }

    static func jsonNode(_ n: FileNode) -> [String: Any] {
        var o: [String: Any] = ["type": n.kindName]
        switch n {
        case .file(let mode, let size, let sha):
            o["mode"] = Int(mode & 0o7777); o["size"] = size; o["sha256"] = sha
        case .directory(let mode): o["mode"] = Int(mode & 0o7777)
        case .symlink(let target): o["target"] = target
        case .unreadable(let why): o["reason"] = why
        case .absent, .special: break
        }
        return o
    }

    static func encode(_ obj: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    /// Full output: a unified diff per text file, a one-line note otherwise.
    public func full(_ result: DiffResult) throws -> String {
        var out: [String] = []
        try writeFull(result) { out.append($0) }
        return out.joined(separator: "\n")
    }

    /// Streams the full diff, one call per file, so nothing big is held in
    /// memory.
    public func writeFull(_ result: DiffResult, _ emit: (String) -> Void) throws {
        for c in result.changes { emit(try render(c)) }
        if !result.gitMetadataChanges.isEmpty {
            emit("git metadata changed (\(Self.entries(result.gitMetadataChanges.count)) under .git/; use --include-git to list)")
        }
        writeExcluded(result, emit)
        if result.isEmpty { emit("no changes") }
    }

    /// One line per path the agent wrote that is on the session's exclude
    /// list, e.g. "X  .env  (on the exclude list; never applied)". Folders
    /// are named once, not file by file.
    public func writeExcluded(_ result: DiffResult, _ emit: (String) -> Void) {
        for name in result.excludedNames {
            emit("X  \(TextLines.visible(name))  (on the exclude list; never applied)")
        }
    }

    func render(_ c: Change) throws -> String {
        let header = statLine(c)
        let beforeFile = if case .file = c.before { true } else { false }
        let afterFile = if case .file = c.after { true } else { false }
        guard c.contentChanged || (c.kind == .added && afterFile) || (c.kind == .deleted && beforeFile)
                || (c.kind == .typeChanged && (afterFile || beforeFile)) else {
            return header
        }
        if max(c.before.size ?? 0, c.after.size ?? 0) > Self.maxDiffBytes {
            return header + "\n    large file " + Self.sizeChange(c, beforeFile: beforeFile, afterFile: afterFile)
        }
        let old = beforeFile ? try SafeFS.readBeneath(base, c.path) : Data()
        let new = afterFile ? try SafeFS.readBeneath(work, c.path) : Data()
        if Self.looksBinary(old) || Self.looksBinary(new) {
            return header + "\n    binary " + Self.sizeChange(c, beforeFile: beforeFile, afterFile: afterFile)
        }
        let hunks = LineDiff.hunks(base: old, work: new)
        let shown = TextLines.visible(c.path)
        var lines = ["diff --git a/\(shown) b/\(shown)"]
        if !beforeFile, let m = c.after.mode { lines.append("new file mode 100\(Self.octal(m & 0o777))") }
        if !afterFile, let m = c.before.mode { lines.append("deleted file mode 100\(Self.octal(m & 0o777))") }
        if beforeFile, afterFile, let a = c.before.mode, let b = c.after.mode, a & 0o7777 != b & 0o7777 {
            lines.append("old mode 100\(Self.octal(a & 0o777))")
            lines.append("new mode 100\(Self.octal(b & 0o777))")
        }
        if hunks.isEmpty {
            lines.append("(empty file)")
            return lines.joined(separator: "\n")
        }
        lines.append(beforeFile ? "--- a/\(shown)" : "--- /dev/null")
        lines.append(afterFile ? "+++ b/\(shown)" : "+++ /dev/null")
        lines.append(Self.unifiedBody(hunks))
        return lines.joined(separator: "\n")
    }

    static func entries(_ n: Int) -> String { n == 1 ? "1 entry" : "\(n) entries" }

    /// "changed (size 4 bytes -> 8 bytes)", "added (33 KB)", "deleted (2 KB)".
    static func sizeChange(_ c: Change, beforeFile: Bool, afterFile: Bool) -> String {
        if !beforeFile { return "added (\(sizeString(c.after.size)))" }
        if !afterFile { return "deleted (\(sizeString(c.before.size)))" }
        return "changed (size \(sizeString(c.before.size)) -> \(sizeString(c.after.size)))"
    }

    /// Hunks in unified-diff form ("@@ -1,3 +1,4 @@", then " ", "-", "+" lines).
    public static func unifiedBody(_ hunks: [Hunk]) -> String {
        var out: [String] = []
        for h in hunks {
            out.append(h.header)
            for l in h.lines {
                let sign = switch l.kind { case .context: " "; case .removed: "-"; case .added: "+" }
                out.append(sign + l.text)
                if l.missingNewline { out.append("\\ No newline at end of file") }
            }
        }
        return out.joined(separator: "\n")
    }

    /// Same heuristic as git: a NUL byte in the first 8000 bytes means binary.
    public static func looksBinary(_ data: Data) -> Bool {
        data.prefix(8000).contains(0)
    }

    /// `looksBinary` for a file inside `root`, read without following symlinks.
    public static func looksBinary(_ root: URL, _ relative: String) throws -> Bool {
        looksBinary(try SafeFS.readBeneath(root, relative, limit: 8000))
    }
}
