import AppKit
import Foundation
import MudroomCore
import Observation

enum CheckState { case on, off, mixed }

enum ReviewTab: String, CaseIterable, Identifiable {
    case files = "Files"
    case network = "Network"
    var id: String { rawValue }
}

enum DiffLayout: String, CaseIterable, Identifiable {
    case unified = "Unified"
    case split = "Split"
    var id: String { rawValue }
}

/// State of the review screen for one session.
@MainActor
@Observable
final class ReviewModel {
    private(set) var handle: SessionHandle
    /// What the file list shows: base -> work, or a timeline comparison.
    private(set) var snapshot: ReviewSnapshot?
    /// Always base -> work; selections and apply work on this.
    private(set) var baseSnapshot: ReviewSnapshot?
    private(set) var isLoading = false
    var loadError: String?
    var tab: ReviewTab = .files

    // Timeline
    private(set) var timeline: [Snapshot] = []
    /// 0 = compare from the session start (base, the normal review);
    /// n = show only what changed after snapshot n. Read-only.
    var compareFrom: Int = 0 {
        didSet { if oldValue != compareFrom { reload() } }
    }
    var isTimelineView: Bool { compareFrom != 0 }
    var compareSnapshot: Snapshot? { timeline.first { $0.number == compareFrom } }

    // Network
    let configStore: ProjectConfigStore
    private(set) var networkEntries: [NetworkLogEntry] = []
    private(set) var networkRows: [NetworkLog.HostSummary] = []
    private(set) var projectConfig: ProjectConfig?
    var focusedHostRow: String?

    /// Ticked files and hunks. Every change goes through `selectionDidChange`.
    var selection = ReviewSelection() {
        didSet { selectionCache = nil }
    }
    @ObservationIgnored private var selectionCache: ReviewSelection.Pending?
    /// The file (or "folder:<path>" summary row) shown in the right pane.
    var focusedPath: String?
    /// Collapsed folders the user opened.
    var expandedFolders: Set<String> = [] {
        didSet { rebuildRows() }
    }
    /// What the file list shows, by group; folders first.
    private(set) var visibleFolders: [FolderSummary] = []
    private(set) var visibleGroups: [(ChangeGroup, [FileEntry])] = []
    /// Lines of added/deleted files, loaded when one is focused.
    private(set) var detailHunks: [String: [Hunk]] = [:]
    @ObservationIgnored private var detailLoading: Set<String> = []

    /// Result of the last apply/undo, shown as a banner.
    var lastResult: ResultBanner?
    var isWorking = false

    struct ResultBanner: Equatable {
        enum Style { case success, warning, info }
        let style: Style
        let title: String
        let detail: String?
        let offerUndo: Bool
    }

    @ObservationIgnored private var wasRunning: Bool
    /// Bumped by every reload; a load that finishes after a newer one started
    /// is dropped, so an old file list can't land over a fresh one.
    @ObservationIgnored private var loadGeneration = 0

    init(handle: SessionHandle, store: SessionStore) {
        self.handle = handle
        wasRunning = handle.isRunnerAlive
        self.configStore = ProjectConfigStore(store: store)
        // For screenshots and demos: -MudroomTab network, -MudroomFocusHost
        // host:port:false, -MudroomCompareFrom <snapshot number>.
        let d = UserDefaults.standard
        if let t = d.string(forKey: "MudroomTab").flatMap({ ReviewTab(rawValue: $0.capitalized) }) { tab = t }
        focusedHostRow = d.string(forKey: "MudroomFocusHost")
        compareFrom = d.integer(forKey: "MudroomCompareFrom")
    }

    var canUndo: Bool { baseSnapshot?.canUndo == true }
    var agentID: String? { AgentPreset.matching(agent: handle.session.agent, command: handle.session.command)?.id }

    var files: [FileEntry] { snapshot?.files ?? [] }
    /// base -> work files, whatever the timeline shows.
    var baseFiles: [FileEntry] { baseSnapshot?.files ?? [] }
    var focused: FileEntry? { snapshot?.entry(focusedPath) }
    var focusedFolder: FolderSummary? {
        guard let p = focusedPath, p.hasPrefix("folder:") else { return nil }
        return snapshot?.folders.first { "folder:" + $0.path == p }
    }
    var conflicts: [FileEntry] { files.filter { $0.conflict != nil } }
    var isRunning: Bool { handle.isRunnerAlive }

    func updateHandle(_ h: SessionHandle) {
        let statusChanged = h.session.status != handle.session.status
        handle = h
        // Reload once the agent is done: when it says so, or when its runner
        // is gone (killed before it could record the end).
        let running = isRunning
        let stopped = wasRunning && !running
        wasRunning = running
        if stopped || (statusChanged && h.session.status == .finished && !running) { reload() } else if running { loadNetwork() }
    }

    // MARK: Network

    func loadNetwork() {
        let entries = NetworkLog.read(handle.networkLog)
        if entries != networkEntries {
            networkEntries = entries
            networkRows = NetworkLog.summarize(entries)
        }
        projectConfig = try? configStore.load(handle.session.projectPath)
    }

    var blockedHosts: [String] { Array(Set(networkEntries.filter { !$0.allowed }.map(\.host))).sorted() }

    var focusedHost: NetworkLog.HostSummary? { networkRows.first { $0.id == focusedHostRow } }

    /// True if the project's current allowlist lets `host` through (for
    /// blocked rows that were allowed after the run).
    func isAllowedNow(_ host: String) -> Bool {
        projectConfig?.allowlist(agent: agentID).allows(host) ?? false
    }

    func allowForProject(_ host: String) {
        guard let pattern = HostPattern(host) else { return }
        do {
            projectConfig = try configStore.update(handle.session.projectPath) { $0.allow(pattern) }
            lastResult = .init(style: .success, title: "Allowed \(host)",
                               detail: "Sessions for \(handle.session.projectName) can reach it from now on. This session's log doesn't change.",
                               offerUndo: false)
        } catch {
            lastResult = .init(style: .warning, title: "Couldn't update the allowlist", detail: MudroomError.message(error), offerUndo: false)
        }
    }

    func removeFromProject(_ host: String) {
        guard let pattern = HostPattern(host) else { return }
        do {
            projectConfig = try configStore.update(handle.session.projectPath) { $0.disallow(pattern) }
        } catch {
            lastResult = .init(style: .warning, title: "Couldn't update the allowlist", detail: MudroomError.message(error), offerUndo: false)
        }
    }

    // MARK: Loading

    /// Returns the load, for callers that need the new list before going on.
    @discardableResult
    func reload(keepSelection: Bool = true) -> Task<Void, Never>? {
        loadNetwork()
        loadGeneration += 1
        let generation = loadGeneration
        guard handle.hasClones else {
            snapshot = .empty
            baseSnapshot = snapshot
            timeline = []
            isLoading = false
            rebuildRows()
            return nil
        }
        timeline = SnapshotStore(handle: handle).list()
        if compareFrom != 0 && compareSnapshot == nil { compareFrom = 0 }
        isLoading = true
        let h = handle
        if let from = compareSnapshot?.directory {
            let n = compareFrom
            return Task {
                let needBase = baseSnapshot == nil
                let (result, base) = await Task.detached(priority: .userInitiated) { () -> (Result<ReviewSnapshot, Error>, ReviewSnapshot?) in
                    (Result { try ReviewSnapshot.loadTimeline(h, from: from) }, needBase ? try? ReviewSnapshot.load(h) : nil)
                }.value
                guard generation == loadGeneration else { return }
                if let base, baseSnapshot == nil {
                    // Selections are set up from the base comparison.
                    let shown = snapshot
                    apply(snapshot: base, keepSelection: false)
                    snapshot = shown
                }
                isLoading = false
                guard n == compareFrom else { return }
                switch result {
                case .success(let snap):
                    snapshot = snap
                    detailHunks = [:]
                    if snap.entry(focusedPath) == nil { focusedPath = snap.files.first?.path }
                    rebuildRows()
                    loadError = nil
                case .failure(let error):
                    loadError = MudroomError.message(error)
                }
            }
        }
        return Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<ReviewSnapshot, Error> in
                Result { try ReviewSnapshot.load(h) }
            }.value
            guard generation == loadGeneration else { return }
            isLoading = false
            guard compareFrom == 0 else { return }
            switch result {
            case .success(let snap):
                apply(snapshot: snap, keepSelection: keepSelection && baseSnapshot != nil)
                loadError = nil
            case .failure(let error):
                loadError = MudroomError.message(error)
            }
        }
    }

    private func apply(snapshot snap: ReviewSnapshot, keepSelection: Bool) {
        let previous = baseSnapshot
        snapshot = snap
        baseSnapshot = snap
        detailHunks = [:]
        // New files (and everything on first load) start selected, unless
        // they can't be applied or are flagged (host-run files, setuid).
        var sel = selection
        sel.refresh(from: previous, to: snap, keep: keepSelection)
        selection = sel
        if snap.entry(focusedPath) == nil && focusedFolder == nil {
            // `-MudroomFocus <path>` on the command line picks the first file shown
            // (used for screenshots and demos).
            let preferred = UserDefaults.standard.string(forKey: "MudroomFocus")
            focusedPath = snap.entry(preferred)?.path ?? snap.files.first?.path
        }
        rebuildRows()
    }

    /// Recomputes the list's sections (after a load or folder toggle).
    private func rebuildRows() {
        guard let snap = snapshot else {
            visibleFolders = []
            visibleGroups = []
            return
        }
        let collapsed = snap.folders.filter { !expandedFolders.contains($0.path) }
        var hidden = Set<Int>()
        for f in collapsed { hidden.formUnion(f.rows) }
        var groups: [ChangeGroup: [FileEntry]] = [:]
        for (i, f) in snap.files.enumerated() where !hidden.contains(i) { groups[f.group, default: []].append(f) }
        visibleFolders = collapsed
        visibleGroups = ChangeGroup.allCases.compactMap { g in groups[g].map { (g, $0) } }
    }

    func toggleFolder(_ path: String) {
        if expandedFolders.contains(path) { expandedFolders.remove(path) } else { expandedFolders.insert(path) }
    }

    /// Loads the lines of an added or deleted file for the detail pane.
    func loadDetail(_ entry: FileEntry) {
        guard case .lines = entry.content, detailHunks[entry.path] == nil, !detailLoading.contains(entry.path) else { return }
        detailLoading.insert(entry.path)
        let h = handle
        let from = compareSnapshot?.directory ?? h.base
        Task {
            let hunks = await Task.detached(priority: .userInitiated) {
                (try? ReviewSnapshot.detail(entry, before: from, after: h.work)) ?? []
            }.value
            detailLoading.remove(entry.path)
            if detailHunks.count > 200 { detailHunks = [:] }
            detailHunks[entry.path] = hunks
        }
    }

    // MARK: Selection

    func checkState(_ f: FileEntry) -> CheckState {
        if f.allowsPartial {
            let open = f.openHunks
            let sel = (selection.hunks[f.path] ?? []).intersection(open)
            if sel.isEmpty { return .off }
            return sel == open ? .on : .mixed
        }
        return selection.files.contains(f.path) ? .on : .off
    }

    func folderState(_ folder: FolderSummary) -> CheckState {
        guard let snap = baseSnapshot else { return .off }
        var on = 0, total = 0
        for i in folder.rows where i < snap.files.count && snap.files[i].canApply {
            total += 1
            if selection.isSelected(snap.files[i]) { on += 1 }
        }
        return on == 0 ? .off : on == total ? .on : .mixed
    }

    func toggleFolderSelection(_ folder: FolderSummary) {
        guard let snap = baseSnapshot else { return }
        let on = folderState(folder) != .on
        var sel = selection
        for i in folder.rows where i < snap.files.count { sel.set(snap.files[i], on) }
        selection = sel
    }

    func toggle(_ path: String) {
        guard let f = snapshot?.entry(path), f.canApply else { return }
        selection.set(f, checkState(f) != .on)
    }

    func toggleFocused() {
        if let folder = focusedFolder { toggleFolderSelection(folder) } else if let focusedPath { toggle(focusedPath) }
    }

    func isHunkSelected(_ path: String, _ id: Int) -> Bool {
        selection.hunks[path]?.contains(id) ?? false
    }

    func toggleHunk(_ path: String, _ id: Int) {
        guard let f = snapshot?.entry(path), f.canApply, !f.appliedHunks.contains(id) else { return }
        var s = selection.hunks[path] ?? []
        if s.contains(id) { s.remove(id) } else { s.insert(id) }
        selection.hunks[path] = s
    }

    func setAll(_ on: Bool) {
        var sel = selection
        for f in baseFiles where f.canApply { sel.set(f, on) }
        selection = sel
    }

    /// Paths and hunk selections the "Apply Selected" button would send.
    /// Computed once per selection change, not per redraw.
    var pendingSelection: ReviewSelection.Pending {
        _ = selection // observed
        if let c = selectionCache { return c }
        let p = selection.pending(baseSnapshot ?? .empty)
        selectionCache = p
        return p
    }

    var selectedCount: Int { pendingSelection.rowCount }

    var applicableCount: Int { baseFiles.reduce(0) { $0 + ($1.canApply ? 1 : 0) } }

    // MARK: Actions

    var canApply: Bool { !isRunning && !isWorking && handle.hasClones && !isTimelineView }

    func applySelected() {
        let s = pendingSelection
        guard !s.isEmpty, let reviewed = baseSnapshot?.reviewed else { return }
        perform(verb: "Applied") { try Applier(handle: $0).apply(paths: s.paths, hunks: s.hunks, reviewed: reviewed) }
    }

    func applyAll() {
        guard let reviewed = baseSnapshot?.reviewed else { return }
        perform(verb: "Applied") { try Applier(handle: $0).apply(paths: nil, reviewed: reviewed) }
    }

    private func perform(verb: String, _ body: @escaping @Sendable (SessionHandle) throws -> ApplyReport) {
        guard canApply else { return }
        isWorking = true
        let h0 = handle
        Task {
            let result = await Task.detached { () -> Result<ApplyReport, Error> in
                Result {
                    var h = h0
                    try SessionGuard.ensureIdle(h)
                    let report = try body(h)
                    if report.wroteAnything { try h.setStatus(.applied) }
                    return report
                }
            }.value
            var h = h0
            switch result {
            case .success(let report):
                try? h.reload()
                handle = h
                // Count rows the user sees; folders applied along with their
                // contents aren't rows.
                let rows = Set(baseFiles.map(\.path))
                let n = report.applied.filter { rows.contains($0) }.count
                let m = report.merged.count
                let c = report.conflicts.count
                if n == 0 && c == 0 {
                    lastResult = .init(style: .info, title: "Nothing to apply", detail: nil, offerUndo: false)
                } else {
                    let files = n == 1 ? "1 file" : "\(n) files"
                    let merged = m == 0 ? "" : "\(m == 1 ? "1 file was" : "\(m) files were") merged with changes in your project. "
                    let detail = merged + (c == 0 ? "Undo puts the previous versions back."
                        : "\(c) \(c == 1 ? "path was" : "paths were") left alone because of conflicts.")
                    lastResult = .init(style: c == 0 ? .success : .warning, title: "\(verb) \(files)",
                                       detail: detail, offerUndo: n > 0)
                }
            case .failure(let error):
                lastResult = .init(style: .warning, title: "Apply failed", detail: MudroomError.message(error), offerUndo: false)
            }
            // Stay busy until the list shows what landed: until then the
            // applied rows still look selected and Undo isn't offered yet.
            // A failed apply may have written some paths too.
            await reload()?.value
            isWorking = false
        }
    }

    func undo() {
        guard !isWorking else { return }
        isWorking = true
        let h0 = handle
        Task {
            let result = await Task.detached { () -> Result<(UndoReport, Bool), Error> in
                Result {
                    var h = h0
                    try SessionGuard.ensureIdle(h)
                    let applier = Applier(handle: h)
                    let report = try applier.undo()
                    let more = applier.canUndo
                    if !more { try h.setStatus(.undone) }
                    return (report, more)
                }
            }.value
            var h = h0
            switch result {
            case .success(let (report, more)):
                try? h.reload()
                handle = h
                lastResult = Self.undoBanner(report, more: more)
            case .failure(let error):
                lastResult = .init(style: .warning, title: "Undo failed", detail: MudroomError.message(error), offerUndo: false)
            }
            await reload()?.value
            isWorking = false
        }
    }

    /// Says what an undo did. Each apply is undone on its own, so after an
    /// earlier apply the session stays "Applied"; the banner says so and
    /// offers the next undo.
    static func undoBanner(_ report: UndoReport, more: Bool) -> ResultBanner {
        let r = report.restored.count, c = report.conflicts.count
        let paths = { (n: Int) in n == 1 ? "1 path" : "\(n) paths" }
        if !report.gitKept.isEmpty {
            let why = report.conflicts.filter { report.gitKept.contains($0.path) }.map(\.description).joined(separator: "\n")
            return .init(style: .warning, title: r == 0 ? "Git was left alone" : "Undid the files, not git",
                         detail: (r == 0 ? "" : "Restored \(paths(r)). ") + why, offerUndo: false)
        }
        if c > 0 {
            // Conflicted paths stay in the bundle: undo again once they're back.
            let kept = "\(paths(c)) changed in your project after the apply, so Mudroom left \(c == 1 ? "it" : "them") as \(c == 1 ? "it is" : "they are")."
            return .init(style: .warning, title: r == 0 ? "Nothing was undone" : "Undid part of the last apply",
                         detail: (r == 0 ? "" : "Restored \(paths(r)). ") + kept + " Put back the applied version to undo \(c == 1 ? "it" : "them") too.",
                         offerUndo: false)
        }
        return .init(style: .info, title: "Undid last apply",
                     detail: "Restored \(paths(r)) in your project." + (more ? " An earlier apply is still in place; Undo again to take it out too." : ""),
                     offerUndo: more)
    }

    func revealInFinder(_ path: String? = nil) {
        let url = path.map { handle.work.appendingPathComponent($0) } ?? handle.project
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
