import AppKit
import SwiftUI

private struct ToastHUDView: View {
    let icon: String
    let iconColor: Color
    let title: String
    let detail: String?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(iconColor)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.primary)

                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 380, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
    }
}

/// Non-interactive, focus-free floating HUD banner that auto-fades after a short delay.
@MainActor
final class ToastHUDController {
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    func show(
        icon: String,
        iconColor: Color,
        title: String,
        detail: String? = nil,
        durationSeconds: Double = 2.6
    ) {
        dismissTask?.cancel()

        let hudPanel = ensurePanel()
        let content = ToastHUDView(
            icon: icon,
            iconColor: iconColor,
            title: title,
            detail: detail
        )
        let hostingView = NSHostingView(rootView: content)
        hostingView.layoutSubtreeIfNeeded()
        let size = hostingView.fittingSize
        hudPanel.contentView = hostingView

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)

        let width = max(200, min(380, size.width))
        let height = max(40, size.height)
        let x = visibleFrame.midX - width / 2
        let y = visibleFrame.maxY - height - 16

        hudPanel.setFrame(CGRect(x: x, y: y, width: width, height: height), display: true)
        hudPanel.alphaValue = 1
        hudPanel.orderFrontRegardless()

        dismissTask = Task { [weak self] in
            let nanos = UInt64(max(0.5, durationSeconds) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanos)
            guard !Task.isCancelled, let self, let panel = self.panel else { return }

            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                panel.animator().alphaValue = 0
            } completionHandler: {
                Task { @MainActor [weak self] in
                    self?.panel?.orderOut(nil)
                }
            }
        }
    }

    private func ensurePanel() -> NSPanel {
        if let panel {
            return panel
        }

        let created = NSPanel(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 60),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        created.isFloatingPanel = true
        created.level = .statusBar
        created.backgroundColor = .clear
        created.isOpaque = false
        created.hasShadow = true
        created.ignoresMouseEvents = true
        created.hidesOnDeactivate = false
        created.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        self.panel = created
        return created
    }
}
