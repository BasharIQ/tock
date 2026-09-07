import AppKit
import SwiftUI

/// Tiny always-on-top, non-activating HUD showing the running task, elapsed
/// time, and live earnings. Draggable; toggled from the menu bar.
final class OverlayPanel: NSPanel {
    static let size = NSSize(width: 250, height: 64)

    init() {
        super.init(contentRect: NSRect(origin: .zero, size: Self.size),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        contentView = NSHostingView(rootView: OverlayContentView())
        positionAtTopRight()
    }

    private func positionAtTopRight() {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        setFrameOrigin(NSPoint(x: visible.maxX - Self.size.width - 16,
                               y: visible.maxY - Self.size.height - 8))
    }

    func toggle() {
        if isVisible {
            orderOut(nil)
        } else {
            positionAtTopRight()
            orderFrontRegardless()
        }
    }
}

struct OverlayContentView: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let store = Store.shared
            let running = store.runningTask()
            HStack(spacing: 10) {
                Circle()
                    .fill(running != nil ? Color.green : Color.secondary.opacity(0.5))
                    .frame(width: 9, height: 9)
                VStack(alignment: .leading, spacing: 3) {
                    Text(running?.name ?? "Not tracking")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(running != nil
                         ? "\(Format.duration(store.runningTaskElapsed(now: context.date))) · $\(Format.moneyString(store.runningEarnings(now: context.date)))"
                         : "⌥⌘S to start")
                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.primary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(width: OverlayPanel.size.width, height: OverlayPanel.size.height)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.quaternary)
            )
        }
    }
}
