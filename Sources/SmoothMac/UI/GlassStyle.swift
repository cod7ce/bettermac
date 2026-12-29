import AppKit
import SmoothMacCore
import SwiftUI

struct VisualEffectBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active
    var appearanceName: NSAppearance.Name

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.appearance = NSAppearance(named: appearanceName)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
        nsView.appearance = NSAppearance(named: appearanceName)
    }
}

struct LiquidGlassStyle: ViewModifier {
    let theme: GlassTheme
    let cornerRadius: CGFloat
    var emphasized: Bool = false

    func body(content: Content) -> some View {
        let isDark = theme == .dark
        let tint: Color = {
            if emphasized {
                return isDark ? Color(red: 0.03, green: 0.06, blue: 0.13).opacity(0.76) : Color.white.opacity(0.72)
            }
            return isDark ? Color(red: 0.08, green: 0.12, blue: 0.22).opacity(0.56) : Color.white.opacity(0.56)
        }()

        let topRim = isDark ? Color.white.opacity(0.45) : Color.white.opacity(0.90)
        let bottomRim = isDark ? Color.white.opacity(0.14) : Color.white.opacity(0.45)
        let shadowColor = isDark ? Color.black.opacity(0.42) : Color.black.opacity(0.16)

        content
            .background {
                ZStack {
                    VisualEffectBlur(
                        material: isDark ? .hudWindow : .popover,
                        appearanceName: isDark ? .vibrantDark : .vibrantLight
                    )
                    tint
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [topRim, Color.white.opacity(0.08), bottomRim],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            }
            .shadow(color: shadowColor, radius: 14, x: 0, y: 8)
            .shadow(color: shadowColor.opacity(0.5), radius: 3, x: 0, y: 2)
    }
}

extension View {
    func liquidGlass(theme: GlassTheme, cornerRadius: CGFloat = 23, emphasized: Bool = false) -> some View {
        modifier(LiquidGlassStyle(theme: theme, cornerRadius: cornerRadius, emphasized: emphasized))
    }
}

extension GlassTheme {
    var primaryText: Color {
        self == .dark ? .white : Color(red: 0.08, green: 0.11, blue: 0.22)
    }

    var secondaryText: Color {
        self == .dark ? Color.white.opacity(0.72) : Color(red: 0.15, green: 0.20, blue: 0.35).opacity(0.72)
    }

    var chipBackground: Color {
        self == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.07)
    }
}
