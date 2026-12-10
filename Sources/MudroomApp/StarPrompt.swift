import AppKit
import MudroomCore
import SwiftUI

enum StarLinks {
    static let repo = URL(string: "https://github.com/Kernel-Hunter/mudroom")!

    /// Starring has to happen on GitHub, so this only opens the page.
    @MainActor static func open() { NSWorkspace.shared.open(repo) }
}

/// The small card. It is shown in a panel that never takes focus, see `StarPromptController`.
struct StarCard: View {
    let snoozed: Bool
    let onStar: () -> Void
    let onLater: () -> Void
    let onDismiss: () -> Void
    let onHover: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "star.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 32, height: 32)
                    .background(Color.accentColor.opacity(0.14), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(StarText.title).font(.system(size: 13, weight: .semibold))
                    Text(StarText.body).font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 6) {
                Button(StarText.star, action: onStar).buttonStyle(.borderedProminent)
                Spacer(minLength: 0)
                if !snoozed { Button(StarText.later, action: onLater).buttonStyle(.plain).foregroundStyle(.secondary) }
                Button(StarText.dismiss, action: onDismiss).buttonStyle(.plain).foregroundStyle(.secondary)
            }
            .controlSize(.small)
            .font(.system(size: 12))
        }
        .padding(14)
        .frame(width: 320)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator))
        .onHover(perform: onHover)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(StarText.title) \(StarText.body)")
    }
}

extension StarCard {
    /// `-MudroomSnapshotAction starCard`: renders the card on the window background, for docs.
    @MainActor static func snapshot(to url: URL) {
        let host = NSHostingView(rootView: StarCard(snoozed: false, onStar: {}, onLater: {}, onDismiss: {}, onHover: { _ in })
            .padding(24).background(Color(nsColor: .windowBackgroundColor)))
        let frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.frame = frame
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}

/// A panel that is shown without becoming key or activating the app, so it can never take
/// keystrokes meant for something else. Its buttons still work on a click.
private final class StarPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Watches for real use of the app and shows the star card once, in a corner, for a few seconds.
@MainActor
final class StarPromptController {
    static let shared = StarPromptController()

    private var tracker = StarTracker(store: .defaults)
    private var timer: Timer?
    private var started = Date()
    private var panel: StarPanel?
    private var hideTimer: Timer?
    /// Extra reasons to wait, from the app: an error, a discard question, a session being applied.
    var isAppBusy: () -> Bool = { false }

    private init() {}

    /// Called once at launch. Snapshot runs (documentation screenshots) never count or show it.
    func start() {
        tracker.recordVisit()
        guard !tracker.done else { return }
        started = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        // Active means Mudroom is in front and the person touched the keyboard or mouse in the
        // last ten seconds. A window left open all day is not use.
        let active = NSApp.isActive && Self.secondsSinceInput() < 10
        tracker.addActive(1, active: active)
        guard active, panel == nil,
              Date().timeIntervalSince(started) >= StarRules.minRunning,
              tracker.isDue(), !Self.isBusy(), !isAppBusy() else { return }
        timer?.invalidate()
        timer = nil
        show()
    }

    private static func secondsSinceInput() -> TimeInterval {
        // ~0 is "any event type": the time since any keyboard or mouse input in this session.
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    /// Something else has the person's attention: a sheet or alert, a modal, or the Setup window.
    private static func isBusy() -> Bool {
        if NSApp.modalWindow != nil { return true }
        return NSApp.windows.contains {
            $0.attachedSheet != nil || ($0.isVisible && ($0.level == .modalPanel || $0.title == "Mudroom Setup"))
        }
    }

    private func show() {
        let card = StarCard(
            snoozed: tracker.snoozed,
            onStar: { [weak self] in StarLinks.open(); self?.answer { $0.finish() } },
            onLater: { [weak self] in self?.answer { $0.snooze() } },
            onDismiss: { [weak self] in self?.answer { $0.finish() } },
            onHover: { [weak self] inside in self?.hover(inside) })
        let host = NSHostingView(rootView: card)
        let size = host.fittingSize
        let panel = StarPanel(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = host
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        let screen = NSApp.keyWindow?.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let area = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: area.maxX - size.width - 16, y: area.maxY - size.height - 16))
        self.panel = panel

        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderFrontRegardless()
        } else {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        }
        NSAccessibility.post(element: panel, notification: .announcementRequested,
                             userInfo: [.announcement: "\(StarText.title) \(StarText.body)"])
        armHide()
    }

    private func armHide() {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: StarRules.showFor, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.answer { $0.snooze() } }
        }
    }

    /// Hovering the card keeps it open; leaving restarts the clock.
    private func hover(_ inside: Bool) {
        if inside { hideTimer?.invalidate() } else if panel != nil { armHide() }
    }

    private func answer(_ change: (inout StarTracker) -> Void) {
        hideTimer?.invalidate()
        change(&tracker)
        guard let panel else { return }
        self.panel = nil
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderOut(nil)
        } else {
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.16; panel.animator().alphaValue = 0 },
                                                 completionHandler: { panel.orderOut(nil) })
        }
    }
}
