import Foundation
import Testing
@testable import MudroomCore

/// Undo after `apply --include-git`, against real repositories. Whatever the
/// user did with git in between, the repository must stay whole and keep
/// their commits.
@Suite("undo keeps .git intact", .enabled(if: ProcessRunner.which("git") != nil))
struct UndoGitTests {
    @discardableResult
    func git(_ dir: URL, _ args: String..., ok: Bool = true) throws -> String {
        let out = try ProcessRunner.capture(ProcessRunner.which("git")!, [
            "-C", dir.path, "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "core.autocrlf=false",
            "-c", "commit.gpgsign=false", "-c", "gc.auto=0",
        ] + args)
        if ok { #expect(out.status == 0, "git \(args.joined(separator: " ")): \(out.stderr)") }
        return out.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func commit(_ repo: URL, _ file: String, _ text: String) throws {
        try write(text, to: repo.appendingPathComponent(file))
        try git(repo, "add", file)
        try git(repo, "commit", "-qm", file + " " + text)
    }

    struct Applied {
        let f: Fixture
        let base: String
        let agent: String
        var repo: URL { f.project }
        func undo(force: Bool = false) throws -> UndoReport { try Applier(handle: f.handle).undo(force: force) }
    }

    /// A repository with one commit, a session where the agent does `work`
    /// (by default commits), applied with .git.
    func applied(prepare: ((URL) throws -> Void)? = nil, work: ((URL) throws -> Void)? = nil) throws -> Applied {
        let f = try Fixture {
            try git($0, "init", "-q")
            try git($0, "symbolic-ref", "HEAD", "refs/heads/main")
            try commit($0, "a.txt", "one\n")
            try prepare?($0)
        }
        let base = try git(f.project, "rev-parse", "HEAD")
        if let work { try work(f.work) } else { try commit(f.work, "a.txt", "agent\n") }
        let report = try Applier(handle: f.handle).apply(paths: nil, includeGit: true)
        #expect(report.conflicts.isEmpty, "\(report.conflicts)")
        return Applied(f: f, base: base, agent: try git(f.project, "rev-parse", "HEAD"))
    }

    func healthy(_ repo: URL) throws {
        let fsck = try ProcessRunner.capture(ProcessRunner.which("git")!, ["-C", repo.path, "fsck", "--full"])
        #expect(fsck.status == 0, "fsck: \(fsck.stdout) \(fsck.stderr)")
        try git(repo, "log", "--all", "--oneline")
        try git(repo, "status", "--porcelain")
    }

    func gitFiles(_ repo: URL) throws -> [String: FileNode] {
        try TreeSnapshot.scan(repo.appendingPathComponent(".git")).nodes.filter { !$0.value.isDirectory }
    }

    @Test("a commit made after the apply: .git is left alone, with and without --force", arguments: [false, true])
    func commitAfterApply(force: Bool) throws {
        let a = try applied()
        try commit(a.repo, "b.txt", "mine\n")
        let mine = try git(a.repo, "rev-parse", "HEAD")
        let before = try gitFiles(a.repo)

        let report = try a.undo(force: force)
        #expect(report.gitKept == [".git"])
        #expect(report.conflicts.map(\.path) == [".git"])
        #expect(report.conflicts.first?.reason.contains("git reset --keep \(a.agent.prefix(12))") == true,
                "\(report.conflicts)")
        #expect(report.remaining > 0)
        #expect(try gitFiles(a.repo) == before)
        #expect(try git(a.repo, "rev-parse", "HEAD") == mine)
        try healthy(a.repo)
    }

    @Test("the way out the message gives works: keep the commits, reset the branch, undo again")
    func recovery() throws {
        let a = try applied()
        try commit(a.repo, "b.txt", "mine\n")
        let mine = try git(a.repo, "rev-parse", "HEAD")
        _ = try a.undo()

        try git(a.repo, "branch", "my-work")
        try git(a.repo, "reset", "-q", "--keep", a.agent)
        let report = try a.undo()
        #expect(report.conflicts.isEmpty, "\(report.conflicts)")
        #expect(report.remaining == 0)
        #expect(try git(a.repo, "rev-parse", "main") == a.base)
        #expect(try git(a.repo, "rev-parse", "my-work") == mine)
        try healthy(a.repo)
    }

    @Test("a branch created on the agent's commit stays valid after undo")
    func branchOnAgentCommit() throws {
        let a = try applied()
        try git(a.repo, "branch", "keep")
        let report = try a.undo()
        #expect(report.conflicts.isEmpty, "\(report.conflicts)")
        #expect(try git(a.repo, "rev-parse", "main") == a.base)
        #expect(try git(a.repo, "rev-parse", "keep") == a.agent)
        try healthy(a.repo)
    }

    @Test("`git status` after the apply doesn't block undo")
    func statusOnly() throws {
        let a = try applied()
        // A new mtime makes git rewrite the index's stat cache.
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)],
                                              ofItemAtPath: a.repo.appendingPathComponent("a.txt").path)
        try git(a.repo, "status")
        let report = try a.undo()
        #expect(report.conflicts.isEmpty, "\(report.conflicts)")
        #expect(report.savedAside.isEmpty)
        #expect(try git(a.repo, "rev-parse", "HEAD") == a.base)
        #expect(try git(a.repo, "status", "--porcelain") == "")
        try healthy(a.repo)
    }

    @Test("something staged after the apply is kept unless --force")
    func stagedAfterApply() throws {
        let a = try applied()
        try write("new\n", to: a.repo.appendingPathComponent("new.txt"))
        try git(a.repo, "add", "new.txt")
        let before = try gitFiles(a.repo)

        let refused = try a.undo()
        #expect(refused.gitKept == [".git"])
        #expect(refused.conflicts.first?.reason.contains("--force") == true, "\(refused.conflicts)")
        #expect(try gitFiles(a.repo) == before)

        let forced = try a.undo(force: true)
        #expect(forced.conflicts.isEmpty, "\(forced.conflicts)")
        #expect(forced.savedAside[".git/index"] != nil)
        #expect(try git(a.repo, "rev-parse", "HEAD") == a.base)
        try healthy(a.repo)
    }

    @Test("refs packed or garbage collected after the apply: nothing in .git is touched",
          arguments: [["pack-refs", "--all"], ["gc", "-q"]])
    func packedAfterApply(command: [String]) throws {
        for extra in [true, false] {
            let a = try applied()
            if extra { try commit(a.repo, "b.txt", "mine\n") }
            let head = try git(a.repo, "rev-parse", "HEAD")
            try git(a.repo, command[0], command[1])
            let report = try a.undo(force: true)
            #expect(report.gitKept == [".git"], "\(report.conflicts)")
            #expect(try git(a.repo, "rev-parse", "HEAD") == head)
            try healthy(a.repo)
        }
    }

    @Test("a branch the agent added, committed on and then packed by the user, is not lost")
    func packedNewBranch() throws {
        let a = try applied(work: {
            try git($0, "checkout", "-qb", "feature")
            try commit($0, "a.txt", "agent\n")
        })
        try commit(a.repo, "b.txt", "mine\n")
        let mine = try git(a.repo, "rev-parse", "HEAD")
        try git(a.repo, "pack-refs", "--all")
        let report = try a.undo(force: true)
        #expect(report.gitKept == [".git"], "\(report.conflicts)")
        #expect(try git(a.repo, "rev-parse", "feature") == mine)
        try healthy(a.repo)
    }

    @Test("a repository whose refs were packed before the session undoes normally")
    func packedBefore() throws {
        let a = try applied(prepare: { try git($0, "gc", "-q") })
        let report = try a.undo()
        #expect(report.conflicts.isEmpty, "\(report.conflicts)")
        #expect(try git(a.repo, "rev-parse", "HEAD") == a.base)
        try healthy(a.repo)
    }

    @Test("the agent ran gc or amended: undo puts the old history back")
    func agentRewrote() throws {
        for work in [["gc", "-q", "--prune=now"], ["commit", "-q", "--amend", "-m", "amended"]] {
            let a = try applied(work: {
                try commit($0, "a.txt", "agent\n")
                if work[0] == "gc" { try git($0, "gc", "-q", "--prune=now") } else { try git($0, "commit", "-q", "--amend", "-m", "amended") }
            })
            let report = try a.undo()
            #expect(report.conflicts.isEmpty, "\(work): \(report.conflicts)")
            #expect(try git(a.repo, "rev-parse", "HEAD") == a.base)
            #expect(try git(a.repo, "status", "--porcelain") == "")
            try healthy(a.repo)
        }
    }

    @Test("the index is compared by what it stages, in every format git writes")
    func indexDigest() throws {
        let tmp = try TempDir()
        let repo = tmp.path("repo")
        try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
        try git(repo, "init", "-q")
        for name in ["a.txt", "dir/b.txt", "dir/c.txt"] { try write(name, to: repo.appendingPathComponent(name)) }
        try git(repo, "add", ".")
        func digest() throws -> String? { GitUndo.indexDigest(try Data(contentsOf: repo.appendingPathComponent(".git/index"))) }
        let first = try #require(try digest())
        try git(repo, "update-index", "--index-version", "4")
        #expect(try digest() == first)
        try git(repo, "update-index", "--skip-worktree", "a.txt")
        #expect(try digest() != first)
        try git(repo, "update-index", "--no-skip-worktree", "a.txt")
        #expect(try digest() == first)
        try git(repo, "update-index", "--split-index")
        #expect(try digest() == nil)
        #expect(GitUndo.indexDigest(Data("index v1\n".utf8)) == nil)
        #expect(GitUndo.indexDigest(Data("DIRC".utf8) + Data(repeating: 255, count: 80)) == nil)
    }

    @Test("an agent-chosen branch name never ends up in the suggested command")
    func unsafeBranchName() throws {
        let a = try applied(work: {
            try git($0, "checkout", "-qb", "x;id")
            try commit($0, "a.txt", "agent\n")
        })
        try commit(a.repo, "b.txt", "mine\n")
        let reason = try #require(try a.undo().conflicts.first?.reason)
        #expect(!reason.contains("git reset"), "\(reason)")
    }

    @Test("undo then apply again brings the agent's commit back")
    func reapply() throws {
        let a = try applied()
        #expect(try a.undo().conflicts.isEmpty)
        // No `git status` here: a rewritten index makes apply refuse the .git.
        try git(a.repo, "fsck", "--full")
        let again = try Applier(handle: a.f.handle).apply(paths: nil, includeGit: true)
        #expect(again.conflicts.isEmpty, "\(again.conflicts)")
        #expect(try git(a.repo, "rev-parse", "HEAD") == a.agent)
        try healthy(a.repo)
    }
}
