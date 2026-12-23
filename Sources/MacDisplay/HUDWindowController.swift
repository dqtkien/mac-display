import AppKit
import SwiftUI

private struct HUDPillView: View {
    let title: String
    let subtitle: String?
    let systemImage: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 34, height: 34)
                .liquidGlassCircle(tint: .accentColor.opacity(0.45))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 18)
        .padding(.vertical, 9)
        .liquidGlassCapsule()
        .padding(14)
    }
}

@MainActor
public final class HUDWindowController {
    private var panel: NSPanel?
    private var hideWorkItem: DispatchWorkItem?
    private var presentationToken: Int = 0

    public init() {}

    public func show(title: String, subtitle: String?, systemImage: String, duration: TimeInterval = 1.6) {
        hideWorkItem?.cancel()
        presentationToken &+= 1
        let token = presentationToken

        let hosting = NSHostingView(rootView: HUDPillView(title: title, subtitle: subtitle, systemImage: systemImage))
        let targetSize = hosting.fittingSize
        hosting.frame = NSRect(origin: .zero, size: targetSize)

        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.contentView = hosting
        panel.setContentSize(targetSize)

        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let visible = screen.visibleFrame
            let x = visible.midX - (targetSize.width / 2.0)
            let y = visible.minY + 60.0
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        panel.alphaValue = 0.0
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            panel.animator().alphaValue = 1.0
        }

        let workItem = DispatchWorkItem { [weak self] in
            guard let self, self.presentationToken == token, let panel = self.panel else { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.28
                panel.animator().alphaValue = 0.0
            }, completionHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, self.presentationToken == token else { return }
                    panel.orderOut(nil)
                    panel.contentView = nil
                    self.panel = nil
                }
            })
        }
        hideWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: workItem)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        return panel
    }
}
