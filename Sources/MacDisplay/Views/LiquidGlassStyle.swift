import AppKit
import MacDisplayCore
import SwiftUI

// MARK: - Floating Liquid Glass Helpers (Overlays & Toolbars Only)

private struct LiquidGlassCapsuleModifier: ViewModifier {
    let tint: Color?
    let interactive: Bool

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            let base = Glass.regular
            let tinted = tint.map { base.tint($0) } ?? base
            let finalGlass = interactive ? tinted.interactive() : tinted
            content.glassEffect(finalGlass, in: Capsule())
        } else {
            content
                .background {
                    ZStack {
                        Capsule().fill(.ultraThinMaterial)
                        if let tint {
                            Capsule().fill(tint.opacity(0.14))
                        }
                    }
                }
                .overlay {
                    Capsule().strokeBorder(.white.opacity(0.24), lineWidth: 0.75)
                }
                .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
        }
    }
}

private struct LiquidGlassCircleModifier: ViewModifier {
    let tint: Color?
    let interactive: Bool

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            let base = Glass.regular
            let tinted = tint.map { base.tint($0) } ?? base
            let finalGlass = interactive ? tinted.interactive() : tinted
            content.glassEffect(finalGlass, in: Circle())
        } else {
            content
                .background {
                    ZStack {
                        Circle().fill(.ultraThinMaterial)
                        if let tint {
                            Circle().fill(tint.opacity(0.16))
                        }
                    }
                }
                .overlay {
                    Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.75)
                }
        }
    }
}

extension View {
    func liquidGlassCapsule(
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(LiquidGlassCapsuleModifier(tint: tint, interactive: interactive))
    }

    func liquidGlassCircle(
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        modifier(LiquidGlassCircleModifier(tint: tint, interactive: interactive))
    }
}

// MARK: - App Icon Badge

struct AppIconBadgeView: View {
    var size: CGFloat = 24

    var body: some View {
        if Bundle.main.bundleURL.pathExtension == "app",
           let icon = NSApp?.applicationIconImage,
           icon.size.width > 0 {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.08, green: 0.34, blue: 0.72), Color(red: 0.05, green: 0.16, blue: 0.32)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "display.2")
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: size, height: size)
        }
    }
}

// MARK: - Adaptive Popover Surface Background

private struct VisualEffectBackgroundView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = .popover
        nsView.blendingMode = .behindWindow
        nsView.state = .active
    }
}

struct PopoverSurfaceBackground: View {
    var body: some View {
        ZStack {
            VisualEffectBackgroundView()
            Color(nsColor: .windowBackgroundColor).opacity(0.55)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Restrained Low-Contrast Tag

struct SubtleTag: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .foregroundStyle(tint)
            .background(Capsule().fill(tint.opacity(0.14)))
            .lineLimit(1)
            .fixedSize()
    }
}

// MARK: - System Settings–Style Display Silhouette Thumbnail

struct DisplayThumbnailView: View {
    let display: DisplayInfo
    let isSelected: Bool

    private var isPortrait: Bool {
        let rot = Int(abs(display.rotation).rounded()) % 180
        return rot == 90
    }

    private var screenSize: CGSize {
        if display.isBuiltin {
            return CGSize(width: 78, height: 50)
        }
        return isPortrait ? CGSize(width: 44, height: 64) : CGSize(width: 82, height: 52)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: display.isBuiltin ? 6 : 5, style: .continuous)
                    .fill(screenGradient)
                    .frame(width: screenSize.width, height: screenSize.height)
                    .overlay {
                        if !display.isEnabled {
                            Image(systemName: "moon.zzz.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.55))
                        } else if display.isVirtual {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(.white.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                                .padding(4)
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: display.isBuiltin ? 6 : 5, style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.accentColor : Color.primary.opacity(0.22),
                                lineWidth: isSelected ? 2.5 : 1
                            )
                    }
                    .shadow(color: isSelected ? Color.accentColor.opacity(0.25) : .black.opacity(0.12), radius: isSelected ? 5 : 3, y: 1)
            }

            if display.isBuiltin {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color.primary.opacity(0.24))
                    .frame(width: screenSize.width + 14, height: 4)
                    .padding(.top, 1)
            } else {
                Rectangle()
                    .fill(Color.primary.opacity(0.20))
                    .frame(width: 14, height: 7)
                Capsule()
                    .fill(Color.primary.opacity(0.24))
                    .frame(width: 30, height: 3)
            }
        }
        .frame(height: 76, alignment: .bottom)
    }

    private var screenGradient: LinearGradient {
        if !display.isEnabled {
            return LinearGradient(
                colors: [Color(white: 0.22), Color(white: 0.14)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        if display.isVirtual {
            return LinearGradient(
                colors: [Color.purple.opacity(0.82), Color.indigo.opacity(0.90)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            colors: [
                Color(red: 0.14, green: 0.42, blue: 0.78),
                Color(red: 0.08, green: 0.24, blue: 0.48),
                Color(red: 0.08, green: 0.38, blue: 0.56)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
