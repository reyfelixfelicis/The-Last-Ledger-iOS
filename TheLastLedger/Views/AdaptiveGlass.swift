import SwiftUI

/// Wraps sibling glass views in `GlassEffectContainer` on iOS 26+ and falls back to a plain container on iOS 18.
struct AdaptiveGlassContainer<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

private struct AdaptiveGlassSurfaceModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let tintColor: Color?
    let interactive: Bool
    let prominent: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            let baseGlass: Glass = {
                var glass = Glass.regular
                if let tintColor {
                    glass = glass.tint(tintColor)
                }
                if interactive {
                    glass = glass.interactive()
                }
                return glass
            }()
            content
                .glassEffect(baseGlass, in: shape)
        } else {
            content
                .background {
                    shape
                        .fill(prominent ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.ultraThinMaterial))
                        .overlay {
                            if let tintColor {
                                shape.fill(tintColor.opacity(colorScheme == .dark ? 0.22 : 0.14))
                            }
                        }
                }
                .overlay {
                    shape
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(colorScheme == .dark ? 0.24 : 0.72),
                                    Color.white.opacity(colorScheme == .dark ? 0.06 : 0.22)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.75
                        )
                }
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.36 : 0.12),
                    radius: prominent ? 18 : 12,
                    x: 0,
                    y: prominent ? 8 : 4
                )
        }
    }
}

private struct AdaptiveGlassIDModifier<ID: Hashable & Sendable>: ViewModifier {
    let id: ID
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffectID(id, in: namespace)
        } else {
            content.matchedGeometryEffect(id: id, in: namespace)
        }
    }
}

extension View {
    func adaptiveGlassCapsule(
        tint: Color? = nil,
        interactive: Bool = false,
        prominent: Bool = false
    ) -> some View {
        modifier(
            AdaptiveGlassSurfaceModifier(
                shape: Capsule(),
                tintColor: tint,
                interactive: interactive,
                prominent: prominent
            )
        )
    }

    func adaptiveGlassRoundedRect(
        cornerRadius: CGFloat = 22,
        tint: Color? = nil,
        interactive: Bool = false,
        prominent: Bool = true
    ) -> some View {
        modifier(
            AdaptiveGlassSurfaceModifier(
                shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
                tintColor: tint,
                interactive: interactive,
                prominent: prominent
            )
        )
    }

    func adaptiveGlassID<ID: Hashable & Sendable>(_ id: ID, in namespace: Namespace.ID) -> some View {
        modifier(AdaptiveGlassIDModifier(id: id, namespace: namespace))
    }
}

enum GlassPlatformInfo {
    static var isLiquidGlassAvailable: Bool {
        if #available(iOS 26.0, *) {
            return true
        }
        return false
    }
}
