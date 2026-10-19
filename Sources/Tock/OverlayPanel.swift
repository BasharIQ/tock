import AppKit
import SwiftUI

/// A compact, non-activating Console HUD. It is deliberately plain ink rather
/// than a material panel so it remains legible over every desktop and Space.
final class OverlayPanel: NSPanel {
    static let size = NSSize(width: 320, height: 32)
    static let visibleKey = "TockHUDVisible"
    static var sharedVisible = false

    init() {
        super.init(contentRect: NSRect(origin: .zero, size: Self.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        contentView = NSHostingView(rootView: OverlayContentView())
        if !setFrameUsingName("TockHUD") || !isOnScreen { positionAtTopRight() }
        setFrameAutosaveName("TockHUD")
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { performDrag(with: event) } else { super.sendEvent(event) }
    }

    private var isOnScreen: Bool { NSScreen.screens.contains { $0.visibleFrame.intersects(frame) } }

    private func positionAtTopRight() {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        setFrameOrigin(NSPoint(x: visible.maxX - Self.size.width - 16, y: visible.maxY - Self.size.height - 8))
    }

    func toggle() {
        if isVisible {
            orderOut(nil)
            Self.sharedVisible = false
        } else {
            if !isOnScreen { positionAtTopRight() }
            orderFrontRegardless()
            Self.sharedVisible = true
        }
        UserDefaults.standard.set(Self.sharedVisible, forKey: Self.visibleKey)
    }
}

struct OverlayContentView: View {
    @ObservedObject private var store = Store.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let running = store.runningTask()
            HStack(spacing: 10) {
                Circle().fill(running == nil ? Console.idle : Console.coral).frame(width: 7, height: 7)
                Text((running?.name ?? "NOT TRACKING").uppercased())
                    .font(Console.mono(10)).tracking(0.6).foregroundStyle(Console.paper.opacity(0.6))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(running == nil
                     ? "⌥⌘S to start"
                     : "\(Format.duration(store.runningTaskElapsed(now: context.date))) · \(Console.money(store.runningEarnings(now: context.date)))")
                    .font(Console.mono(12)).monospacedDigit().foregroundStyle(Console.paper)
            }
            .padding(.horizontal, 12)
            .frame(width: OverlayPanel.size.width, height: OverlayPanel.size.height)
            .background(Console.ink, in: RoundedRectangle(cornerRadius: 6))
            .shadow(color: .black.opacity(0.2), radius: 9, y: 4)
        }
    }
}
