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

    /// Every file in the project, .git included.
    func everything(_ repo: URL) throws -> [String: FileNode] {
        try TreeSnapshot.scan(repo).nodes.filter { !$0.value.isDirectory }
    }

    /// Undo refuses, even forced, and not one byte of the project changes.
    func refuses(_ a: Applied, _ why: String = "") throws {
        let before = try everything(a.repo)
        for force in [false, true] {
            let report = try a.undo(force: force)
            #expect(report.gitKept == [".git"], "\(why) force=\(force): \(report.conflicts) \(report.restored)")
            #expect(try everything(a.repo) == before, "\(why) force=\(force)")
        }
    }

    @Test("a commit made after the apply: .git is left alone, with and without --force", arguments: [false, true])
    func commitAfterApply(force: Bool) throws {
        let a = try applied()
        try commit(a.repo, "b.txt", "mine\n")
        let mine = try git(a.repo, "rev-parse", "HEAD")
        let before = try everything(a.repo)

        let report = try a.undo(force: force)
        #expect(report.gitKept == [".git"])
        #expect(report.conflicts.map(\.path) == [".git"])
        #expect(report.conflicts.first?.reason.contains("git reset --keep \(a.base.prefix(12))") == true,
                "\(report.conflicts)")
        #expect(report.restored.isEmpty && report.savedAside.isEmpty && report.remaining > 0)
        #expect(try everything(a.repo) == before)
        #expect(try git(a.repo, "rev-parse", "HEAD") == mine)
        try healthy(a.repo)
    }

    @Test("the way out the message gives works, with and without gc", arguments: [false, true])
    func recovery(gc: Bool) throws {
        let a = try applied()
        try commit(a.repo, "b.txt", "mine\n")
        if gc { try git(a.repo, "gc", "-q") }
        let mine = try git(a.repo, "rev-parse", "HEAD")
        let reason = try #require(try a.undo().conflicts.first?.reason)
        #expect(reason.contains("git switch main"), "\(reason)")

        try git(a.repo, "switch", "-q", "main")
        try git(a.repo, "branch", "my-work")
        try git(a.repo, "reset", "-q", "--keep", String(a.base.prefix(12)))
        #expect(try git(a.repo, "rev-parse", "HEAD") == a.base)
        #expect(try git(a.repo, "rev-parse", "my-work") == mine)
        #expect(try read(a.repo.appendingPathComponent("a.txt")) == "one\n")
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
        let before = try everything(a.repo)

        let refused = try a.undo()
        #expect(refused.gitKept == [".git"])
        #expect(refused.conflicts.first?.reason.contains("--force") == true, "\(refused.conflicts)")
        #expect(try everything(a.repo) == before)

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

    @Test("switching to a branch the apply added, or to a new one, blocks undo")
    func headMoved() throws {
        let added = try applied(work: {
            try git($0, "branch", "feature")
            try commit($0, "a.txt", "agent\n")
        })
        try git(added.repo, "switch", "-q", "feature")
        try refuses(added, "switched to the added branch")
        try healthy(added.repo)

        let new = try applied()
        try git(new.repo, "switch", "-qc", "mine")
        try refuses(new, "switch -c")
    }

    @Test("merging the agent's branch after the apply blocks undo")
    func mergedAgentBranch() throws {
        let a = try applied(work: {
            try git($0, "switch", "-qc", "feature")
            try commit($0, "new.txt", "agent\n")
            try git($0, "switch", "-q", "main")
        })
        try git(a.repo, "merge", "-q", "--squash", "feature")
        try refuses(a, "squash merge")
        try git(a.repo, "commit", "-qm", "squashed")
        try refuses(a, "committed")
        try healthy(a.repo)
    }

    @Test("work committed on the branch HEAD names blocks undo, even if the apply never wrote that branch")
    func movedCurrentBranch() throws {
        let merged = try applied(work: {
            try git($0, "switch", "-qc", "feature")
            try commit($0, "a.txt", "agent\n")
        })
        try git(merged.repo, "switch", "-q", "main")
        try git(merged.repo, "merge", "-q", "--ff-only", "feature")
        try refuses(merged, "merged into main")

        for packed in [false, true] {
            let added = try applied(prepare: { if packed { try git($0, "gc", "-q") } }, work: {
                try write("agent\n", to: $0.appendingPathComponent("a.txt"))
                try git($0, "add", "a.txt")
            })
            try git(added.repo, "commit", "-qm", "mine")
            try refuses(added, "committed what the agent staged, packed=\(packed)")
            try healthy(added.repo)
        }
    }

    @Test("a submodule the agent added stays once the user has used it", arguments: ["stash", "branch", "tag"])
    func addedSubmodule(use: String) throws {
        let source = try TempDir()
        let library = source.path("library")
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        try git(library, "init", "-q")
        try commit(library, "lib.txt", "one\n")
        let a = try applied(work: {
            try git($0, "-c", "protocol.file.allow=always", "submodule", "add", "-q", library.path, "foo")
            try git($0, "commit", "-qm", "sub")
        })
        let module = a.repo.appendingPathComponent("foo")
        if use == "stash" {
            try write("mine\n", to: module.appendingPathComponent("lib.txt"))
            try git(module, "stash")
        } else {
            try git(module, use, "mine")
        }
        try refuses(a, use)
        try healthy(module)
    }

    @Test("an alternates file the apply added isn't removed: later refs may need it")
    func alternates() throws {
        let other = try TempDir()
        let store = other.path("store")
        try FileManager.default.createDirectory(at: store, withIntermediateDirectories: true)
        try git(store, "init", "-q")
        try write("elsewhere\n", to: store.appendingPathComponent("x.txt"))
        let blob = try git(store, "hash-object", "-w", "x.txt")
        let a = try applied(work: {
            try write(store.appendingPathComponent(".git/objects").path + "\n",
                      to: $0.appendingPathComponent(".git/objects/info/alternates"))
            try git($0, "update-index", "--add", "--cacheinfo", "100644,\(blob),x.txt")
            try git($0, "commit", "-qm", "borrowed")
        })
        try git(a.repo, "branch", "keep")
        let report = try a.undo()
        #expect(report.conflicts.isEmpty, "\(report.conflicts)")
        try git(a.repo, "fsck", "--full")
        try git(a.repo, "cat-file", "-e", "keep:x.txt")
    }

    @Test("files git didn't make: Mudroom's own temp files are ignored, others need --force")
    func strayFiles() throws {
        let temp = try applied()
        try write("x", to: temp.repo.appendingPathComponent(".git/.mudroom-1a2b3c4d"))
        #expect(try temp.undo().conflicts.isEmpty)

        let stray = try applied()
        try write("x", to: stray.repo.appendingPathComponent(".git/gitk.cache"))
        #expect(try stray.undo().gitKept == [".git"])
        #expect(try stray.undo(force: true).conflicts.isEmpty)
        #expect(try git(stray.repo, "rev-parse", "HEAD") == stray.base)
    }

    #if canImport(Darwin)
    @Test("a ref that can't be replaced stops undo before anything else changes")
    func lockedRef() throws {
        let a = try applied()
        let ref = a.repo.appendingPathComponent(".git/refs/heads/main")
        #expect(chflags(ref.path, UInt32(UF_IMMUTABLE)) == 0)
        defer { _ = chflags(ref.path, 0) }
        let before = try everything(a.repo)
        let report = try a.undo()
        #expect(!report.conflicts.isEmpty && report.restored.isEmpty, "\(report.restored)")
        #expect(try everything(a.repo) == before)

        #expect(chflags(ref.path, 0) == 0)
        #expect(try a.undo().conflicts.isEmpty)
        #expect(try git(a.repo, "rev-parse", "HEAD") == a.base)
        try healthy(a.repo)
    }
    #endif

    @Test("an operation left in progress, or a new worktree, blocks undo")
    func inProgress() throws {
        let merge = try applied()
        try git(merge.repo, "switch", "-qc", "side", merge.base)
        try commit(merge.repo, "side.txt", "side\n")
        try git(merge.repo, "switch", "-q", "main")
        try git(merge.repo, "merge", "--no-commit", "--no-ff", "side")
        try refuses(merge, "merge --no-commit")

        let locked = try applied()
        try write("", to: locked.repo.appendingPathComponent(".git/index.lock"))
        try refuses(locked, "index.lock")

        let tree = try applied()
        try git(tree.repo, "worktree", "add", "-q", tree.f.tmp.path("wt").path, "-b", "wt")
        try refuses(tree, "worktree")
    }

    @Test("a repository the agent created stays once the user has used it")
    func agentInit() throws {
        func made() throws -> Fixture {
            let f = try Fixture { try write("one\n", to: $0.appendingPathComponent("a.txt")) }
            try git(f.work, "init", "-q")
            try git(f.work, "symbolic-ref", "HEAD", "refs/heads/main")
            #expect(try Applier(handle: f.handle).apply(paths: nil, includeGit: true).conflicts.isEmpty)
            return f
        }
        let used = try made()
        try commit(used.project, "a.txt", "mine\n")
        let before = try everything(used.project)
        let report = try Applier(handle: used.handle).undo(force: true)
        #expect(report.gitKept == [".git"], "\(report.conflicts)")
        #expect(try everything(used.project) == before)
        try healthy(used.project)

        let untouched = try made()
        #expect(try Applier(handle: untouched.handle).undo().conflicts.isEmpty)
        #expect(!exists(untouched.project.appendingPathComponent(".git/HEAD")))
    }

    @Test("an interrupted apply (journal only) still sees refs packed since")
    func interrupted() throws {
        let a = try applied()
        try FileManager.default.removeItem(at: a.f.handle.rollbackRoot.appendingPathComponent("0001/manifest.json"))
        try commit(a.repo, "b.txt", "mine\n")
        try git(a.repo, "gc", "-q")
        try refuses(a)
        try healthy(a.repo)
    }

    @Test("old history expired and pruned since the apply: refs are not pointed back at it")
    func pruned() throws {
        let a = try applied(work: { try git($0, "commit", "-q", "--amend", "-m", "amended") })
        try git(a.repo, "reflog", "expire", "--expire=now", "--all")
        try git(a.repo, "prune", "--expire=now")
        try refuses(a)
        try healthy(a.repo)
    }

    @Test("an object the agent overwrote is put back")
    func corruptedObject() throws {
        let a = try applied(work: {
            let blob = try git($0, "rev-parse", "HEAD:a.txt")
            try commit($0, "a.txt", "agent\n")
            let object = $0.appendingPathComponent(".git/objects/\(blob.prefix(2))/\(blob.dropFirst(2))")
            try FileManager.default.removeItem(at: object)
            try write("junk", to: object)
        })
        let report = try a.undo()
        #expect(report.conflicts.isEmpty, "\(report.conflicts)")
        try healthy(a.repo)
    }

    @Test("a submodule whose folder is named like a git directory is judged by its own files",
          arguments: ["libs/logs", "libs/objects"])
    func submodule(path: String) throws {
        let source = try TempDir()
        let library = source.path("library")
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        try git(library, "init", "-q")
        try commit(library, "lib.txt", "one\n")
        func made() throws -> Applied {
            try applied(prepare: {
                try git($0, "-c", "protocol.file.allow=always", "submodule", "add", "-q", library.path, path)
                try git($0, "commit", "-qm", "sub")
            }, work: { try commit($0.appendingPathComponent(path), "lib.txt", "agent\n") })
        }
        let used = try made()
        try commit(used.repo.appendingPathComponent(path), "more.txt", "mine\n")
        try refuses(used, path)
        try healthy(used.repo.appendingPathComponent(path))

        let untouched = try made()
        let report = try untouched.undo()
        #expect(report.conflicts.isEmpty, "\(report.conflicts)")
        #expect(try git(untouched.repo.appendingPathComponent(path), "log", "-1", "--format=%s") == "lib.txt one")
    }

    @Test("an apply from an older Mudroom has no record: judged against base/", arguments: [false, true])
    func noRecord(used: Bool) throws {
        let a = try applied()
        try FileManager.default.removeItem(at: a.f.handle.rollbackRoot.appendingPathComponent("0001/git.json"))
        if used {
            try commit(a.repo, "b.txt", "mine\n")
            try refuses(a)
        } else {
            let report = try a.undo()
            #expect(report.conflicts.isEmpty, "\(report.conflicts)")
            #expect(try git(a.repo, "rev-parse", "HEAD") == a.base)
        }
        try healthy(a.repo)
    }

    #if !os(Windows)
    @Test("a ref folder that can't be written: nothing is restored")
    func unwritable() throws {
        let a = try applied()
        let heads = a.repo.appendingPathComponent(".git/refs/heads")
        chmod(heads.path, 0o500)
        defer { chmod(heads.path, 0o755) }
        if access(heads.path, W_OK) == 0 { return }  // running as root
        try refuses(a)
    }
    #endif

    /// A library repository to add as a submodule.
    func library(in tmp: TempDir, _ name: String) throws -> URL {
        let url = tmp.path(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try git(url, "init", "-q")
        try commit(url, "lib.txt", "one\n")
        return url
    }

    @Test("folders the apply deleted come back, repositories inside them too")
    func deletedNestedRepository() throws {
        let f = try Fixture {
            let lib = $0.appendingPathComponent("vendor/lib")
            try FileManager.default.createDirectory(at: lib, withIntermediateDirectories: true)
            try git(lib, "init", "-q")
            try commit(lib, "lib.txt", "one\n")
        }
        let lib = f.project.appendingPathComponent("vendor/lib")
        let head = try git(lib, "rev-parse", "HEAD")
        try FileManager.default.removeItem(at: f.work.appendingPathComponent("vendor"))
        #expect(try Applier(handle: f.handle).apply(paths: nil, includeGit: true).conflicts.isEmpty)
        let report = try Applier(handle: f.handle).undo()
        #expect(report.conflicts.isEmpty && report.remaining == 0, "\(report.conflicts)")
        #expect(try git(lib, "rev-parse", "HEAD") == head)
        try healthy(lib)
    }

    @Test("a submodule the agent removed comes back")
    func removedSubmodule() throws {
        let tmp = try TempDir()
        let source = try library(in: tmp, "library")
        let a = try applied(prepare: {
            try git($0, "-c", "protocol.file.allow=always", "submodule", "add", "-q", source.path, "deps/foo")
            try git($0, "commit", "-qm", "sub")
        }, work: {
            try git($0, "rm", "-q", "deps/foo")
            try git($0, "commit", "-qm", "drop")
        })
        let report = try a.undo()
        #expect(report.conflicts.isEmpty && report.remaining == 0, "\(report.conflicts)")
        #expect(try read(a.repo.appendingPathComponent("deps/foo/lib.txt")) == "one\n")
        #expect(exists(a.repo.appendingPathComponent(".gitmodules")))
        #expect(try git(a.repo, "status", "--porcelain") == "")
        try healthy(a.repo)
    }

    @Test("work committed in a submodule of a submodule blocks undo")
    func nestedSubmodule() throws {
        let tmp = try TempDir()
        let inner = try library(in: tmp, "inner")
        let outer = try library(in: tmp, "outer")
        try git(outer, "-c", "protocol.file.allow=always", "submodule", "add", "-q", inner.path, "in")
        try git(outer, "commit", "-qm", "inner")
        let a = try applied(prepare: {
            try git($0, "-c", "protocol.file.allow=always", "submodule", "add", "-q", outer.path, "out")
            try git($0, "-c", "protocol.file.allow=always", "submodule", "update", "-q", "--init", "--recursive")
            try git($0, "commit", "-qm", "sub")
            try git($0.appendingPathComponent("out/in"), "switch", "-qC", "work")
        }, work: {
            try write("agent\n", to: $0.appendingPathComponent("out/in/lib.txt"))
            try git($0.appendingPathComponent("out/in"), "add", "lib.txt")
        })
        try git(a.repo.appendingPathComponent("out/in"), "commit", "-qm", "mine")
        try refuses(a)
    }

    @Test("--force never goes past a file that was removed since the apply")
    func removedSharedIndex() throws {
        let a = try applied(prepare: { try git($0, "update-index", "--split-index") })
        let dir = a.repo.appendingPathComponent(".git")
        let shared = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("sharedindex.") }
        #expect(!shared.isEmpty)
        for name in shared { try FileManager.default.removeItem(at: dir.appendingPathComponent(name)) }
        let report = try a.undo(force: true)
        #expect(report.gitKept == [".git"], "\(report.conflicts)")
    }

    @Test("lines the agent added to alternates stay: a later branch may need them")
    func appendedAlternates() throws {
        let tmp = try TempDir()
        let first = try library(in: tmp, "first")
        let second = try library(in: tmp, "second")
        try write("elsewhere\n", to: second.appendingPathComponent("x.txt"))
        let blob = try git(second, "hash-object", "-w", "x.txt")
        let one = first.appendingPathComponent(".git/objects").path + "\n"
        let a = try applied(prepare: {
            try write(one, to: $0.appendingPathComponent(".git/objects/info/alternates"))
        }, work: {
            try write(one + second.appendingPathComponent(".git/objects").path + "\n",
                      to: $0.appendingPathComponent(".git/objects/info/alternates"))
            try git($0, "update-index", "--add", "--cacheinfo", "100644,\(blob),x.txt")
            try git($0, "commit", "-qm", "borrowed")
        })
        try git(a.repo, "branch", "keep")
        #expect(try a.undo().conflicts.isEmpty)
        try git(a.repo, "cat-file", "-e", "keep:x.txt")
    }

    @Test("a folder that can't come back doesn't stop the other files")
    func parentRenamed() throws {
        let f = try Fixture {
            try write("old\n", to: $0.appendingPathComponent("src/old/x.txt"))
            try write("one\n", to: $0.appendingPathComponent("a.txt"))
        }
        try FileManager.default.removeItem(at: f.work.appendingPathComponent("src/old"))
        try write("agent\n", to: f.work.appendingPathComponent("a.txt"))
        #expect(try Applier(handle: f.handle).apply(paths: nil).conflicts.isEmpty)
        try FileManager.default.moveItem(at: f.project.appendingPathComponent("src"),
                                         to: f.project.appendingPathComponent("lib"))
        let report = try Applier(handle: f.handle).undo()
        #expect(!report.conflicts.isEmpty)
        #expect(try read(f.project.appendingPathComponent("a.txt")) == "one\n")
    }

    @Test("an alternates path the agent replaced is kept alongside the old one", arguments: [false, true])
    func replacedAlternates(edited: Bool) throws {
        let tmp = try TempDir()
        let first = try library(in: tmp, "first")
        let second = try library(in: tmp, "second")
        try write("first\n", to: first.appendingPathComponent("x.txt"))
        try write("second\n", to: second.appendingPathComponent("y.txt"))
        let x = try git(first, "hash-object", "-w", "x.txt"), y = try git(second, "hash-object", "-w", "y.txt")
        let a = try applied(prepare: {
            try write(first.appendingPathComponent(".git/objects").path + "\n",
                      to: $0.appendingPathComponent(".git/objects/info/alternates"))
            try git($0, "update-index", "--add", "--cacheinfo", "100644,\(x),x.txt")
            try git($0, "commit", "-qm", "first")
        }, work: {
            // The agent drops x and points at another store instead.
            try git($0, "update-index", "--force-remove", "x.txt")
            try write(second.appendingPathComponent(".git/objects").path + "\n",
                      to: $0.appendingPathComponent(".git/objects/info/alternates"))
            try git($0, "update-index", "--add", "--cacheinfo", "100644,\(y),y.txt")
            try git($0, "commit", "-qm", "second")
        })
        try git(a.repo, "branch", "keep")
        if edited {
            // Another store added by hand after the apply.
            let file = a.repo.appendingPathComponent(".git/objects/info/alternates")
            try write(try read(file) + tmp.path("third").path + "\n", to: file)
            try FileManager.default.createDirectory(at: tmp.path("third"), withIntermediateDirectories: true)
        }
        #expect(try a.undo().conflicts.isEmpty)
        try git(a.repo, "cat-file", "-e", "keep:y.txt")
        try git(a.repo, "cat-file", "-e", "HEAD:x.txt")
    }

    /// `.git/objects/info/alternates` in `repo`.
    func list(_ repo: URL) -> URL { repo.appendingPathComponent(".git/objects/info/alternates") }

    /// Points alternates at `store` through a symlink to a file beside it.
    func linkAlternates(_ repo: URL, to store: URL) throws {
        try write(store.appendingPathComponent(".git/objects").path + "\n",
                  to: repo.appendingPathComponent(".git/objects/info/list"))
        try? FileManager.default.removeItem(at: list(repo))
        try FileManager.default.createSymbolicLink(atPath: list(repo).path, withDestinationPath: "list")
    }

    /// Two other repositories, x.txt borrowed from the first before the
    /// session, and an agent that swaps it for y.txt from the second.
    func borrowing(old: @escaping (URL, URL) throws -> Void, new: @escaping (URL, URL) throws -> Void) throws -> (Applied, TempDir) {
        let tmp = try TempDir()
        let first = try library(in: tmp, "first")
        let second = try library(in: tmp, "second")
        try write("first\n", to: first.appendingPathComponent("x.txt"))
        try write("second\n", to: second.appendingPathComponent("y.txt"))
        let x = try git(first, "hash-object", "-w", "x.txt"), y = try git(second, "hash-object", "-w", "y.txt")
        let a = try applied(prepare: {
            try old($0, first)
            try git($0, "update-index", "--add", "--cacheinfo", "100644,\(x),x.txt")
            try git($0, "commit", "-qm", "first")
        }, work: {
            try git($0, "update-index", "--force-remove", "x.txt")
            try new($0, second)
            try git($0, "update-index", "--add", "--cacheinfo", "100644,\(y),y.txt")
            try git($0, "commit", "-qm", "second")
        })
        try git(a.repo, "branch", "keep")
        return (a, tmp)
    }

    /// Undo went through, and both the old and the agent's commits still read.
    func keptBoth(_ a: Applied) throws {
        let report = try a.undo()
        #expect(report.conflicts.isEmpty && report.remaining == 0, "\(report.conflicts)")
        #expect(try git(a.repo, "rev-parse", "HEAD") == a.base)
        try git(a.repo, "cat-file", "-e", "HEAD:x.txt")
        try git(a.repo, "cat-file", "-e", "keep:y.txt")
        try healthy(a.repo)
    }

    @Test("alternates lines ending in CR don't count as kept: git wouldn't read them")
    func crlfAlternates() throws {
        let (a, tmp) = try borrowing(old: {
            try write($1.appendingPathComponent(".git/objects").path + "\n", to: list($0))
        }, new: {
            let first = try read(list($0)).dropLast()
            try write("\(first)\r\n" + $1.appendingPathComponent(".git/objects").path + "\n", to: list($0))
        })
        defer { withExtendedLifetime(tmp) {} }  // the borrowed stores
        try keptBoth(a)
    }

    #if !os(Windows)
    @Test("an alternates file the agent turned into a symlink stops undo before any branch moves")
    func symlinkedAlternates() throws {
        let (a, tmp) = try borrowing(old: {
            try write($1.appendingPathComponent(".git/objects").path + "\n", to: list($0))
        }, new: { try linkAlternates($0, to: $1) })
        defer { withExtendedLifetime(tmp) {} }  // the borrowed stores
        let report = try a.undo()
        #expect(!report.conflicts.isEmpty)
        #expect(try git(a.repo, "rev-parse", "HEAD") == a.agent)
        // Still the agent's repository, as the apply left it.
        try git(a.repo, "cat-file", "-e", "HEAD:y.txt")
        // The way out: a regular file again.
        let lines = try read(list(a.repo))
        try FileManager.default.removeItem(at: list(a.repo))
        try write(lines, to: list(a.repo))
        try keptBoth(a)
    }

    @Test("alternates that was a symlink before the apply keeps the lines it pointed at")
    func formerlySymlinkedAlternates() throws {
        let (a, tmp) = try borrowing(old: { try linkAlternates($0, to: $1) }, new: {
            try FileManager.default.removeItem(at: list($0))
            try write($1.appendingPathComponent(".git/objects").path + "\n", to: list($0))
        })
        defer { withExtendedLifetime(tmp) {} }  // the borrowed stores
        try keptBoth(a)
    }

    @Test("a stopped undo leaves branches as they were, and the retry restores folder modes")
    func stoppedUndo() throws {
        let tmp = try TempDir()
        let store = try library(in: tmp, "store")
        let a = try applied(prepare: {
            try write(store.appendingPathComponent(".git/objects").path + "\n", to: list($0))
            try git($0, "branch", "topic/x")
            try write("secret\n", to: $0.appendingPathComponent("private/key.txt"))
            #expect(chmod($0.appendingPathComponent("private").path, 0o700) == 0)
        }, work: {
            try git($0, "branch", "-qd", "topic/x")
            try git($0, "switch", "-qc", "topic")
            try commit($0, "a.txt", "agent\n")
            try FileManager.default.removeItem(at: $0.appendingPathComponent("private"))
            try linkAlternates($0, to: store)
        })
        #expect(!(try a.undo()).conflicts.isEmpty)
        #expect(try git(a.repo, "rev-parse", "HEAD") == a.agent)
        try healthy(a.repo)
        let lines = try read(list(a.repo))
        try FileManager.default.removeItem(at: list(a.repo))
        try write(lines, to: list(a.repo))
        let report = try a.undo()
        #expect(report.conflicts.isEmpty && report.remaining == 0, "\(report.conflicts)")
        #expect(try git(a.repo, "rev-parse", "topic/x") == a.base)
        let attributes = try FileManager.default.attributesOfItem(atPath: a.repo.appendingPathComponent("private").path)
        #expect((attributes[.posixPermissions] as? Int) == 0o700)
        try healthy(a.repo)
    }
    #endif

    @Test("a submodule's .git folder that the agent turned into a file comes back in one run")
    func absorbedSubmodule() throws {
        let a = try applied(prepare: {
            let sub = $0.appendingPathComponent("sub")
            try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
            try git(sub, "init", "-q")
            try commit(sub, "s.txt", "sub\n")
            try git($0, "-c", "protocol.file.allow=always", "submodule", "add", "-q", "./sub", "sub")
            try git($0, "commit", "-qm", "submodule")
        }, work: {
            try git($0, "submodule", "--quiet", "absorbgitdirs")
            try commit($0, "a.txt", "agent\n")
        })
        let report = try a.undo()
        #expect(report.conflicts.isEmpty && report.remaining == 0, "\(report.conflicts)")
        #expect(try git(a.repo, "rev-parse", "HEAD") == a.base)
        try healthy(a.repo)
        try healthy(a.repo.appendingPathComponent("sub"))
    }

    @Test("branches the agent renamed or turned into a folder of branches come back")
    func branchesRearranged() throws {
        let renamed = try applied(work: {
            try git($0, "branch", "-m", "main", "trunk")
            try commit($0, "a.txt", "agent\n")
        })
        let nested = try applied(prepare: { try git($0, "branch", "topic") }, work: {
            try git($0, "branch", "-d", "topic")
            try git($0, "branch", "topic/x")
        })
        for a in [renamed, nested] {
            let report = try a.undo()
            #expect(report.conflicts.isEmpty && report.remaining == 0, "\(report.conflicts)")
            #expect(try git(a.repo, "rev-parse", "main") == a.base)
            #expect(try git(a.repo, "symbolic-ref", "HEAD") == "refs/heads/main")
            try healthy(a.repo)
        }
        #expect(try git(nested.repo, "rev-parse", "topic") == nested.base)
    }

    #if canImport(Darwin)
    @Test("a HEAD that can't be replaced stops undo before the added branch goes")
    func lockedHead() throws {
        let a = try applied(work: {
            try git($0, "switch", "-qc", "feature")
            try commit($0, "a.txt", "agent\n")
        })
        let head = a.repo.appendingPathComponent(".git/HEAD")
        #expect(chflags(head.path, UInt32(UF_IMMUTABLE)) == 0)
        defer { _ = chflags(head.path, 0) }
        #expect(!(try a.undo()).conflicts.isEmpty)
        #expect(try git(a.repo, "rev-parse", "HEAD") == a.agent)
        try healthy(a.repo)
        #expect(chflags(head.path, 0) == 0)
        #expect(try a.undo().conflicts.isEmpty)
        #expect(try git(a.repo, "rev-parse", "HEAD") == a.base)
    }
    #endif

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
        let a = try applied(prepare: { try git($0, "checkout", "-qb", "x;id") })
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
