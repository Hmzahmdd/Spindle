import SwiftUI

enum LampStyle: String, CaseIterable, Identifiable {
    case orange = "Orange Mushroom"
    case mushroom = "Modern Dome"
    case globe = "Opal Globe"
    case classic = "Classic Glass"
    var id: String { rawValue }

    /// How tall the lamp is drawn, relative to the standard lamp height.
    var heightFactor: CGFloat {
        switch self {
        case .globe: 0.75
        case .orange: 0.6
        default: 1
        }
    }
    /// Where the cord leaves the base, relative to lamp height.
    var cordOffset: CGFloat {
        switch self {
        case .globe: 0.08
        case .orange: 0.14
        default: 0.16
        }
    }

    static func named(_ name: String) -> LampStyle? { allCases.first { "\($0)" == name } }
}

private let warmWhite = Color(red: 1, green: 0.93, blue: 0.8)
private let warm = Color(red: 1, green: 0.72, blue: 0.4)

/// Matte dome shade on a slim black stem and a flat round base; light spills out under the rim.
struct MushroomLamp: View {
    let height: CGFloat

    var body: some View {
        let h = height
        let shadeW = h * 0.6, shadeH = h * 0.27
        let matteBlack = LinearGradient(colors: [Color(white: 0.06), Color(white: 0.22), Color(white: 0.05)],
                                        startPoint: .leading, endPoint: .trailing)
        VStack(spacing: 0) {
            // Dome
            ZStack(alignment: .bottom) {
                Ellipse()
                    .fill(LinearGradient(colors: [Color(red: 0.96, green: 0.94, blue: 0.9),
                                                  Color(red: 0.84, green: 0.8, blue: 0.74)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(
                        // Warm bounce on the side facing the wall glow
                        Ellipse().fill(RadialGradient(colors: [warm.opacity(0.35), .clear],
                                                      center: UnitPoint(x: 0.75, y: 0.7), startRadius: 0,
                                                      endRadius: shadeW * 0.5))
                    )
                    .frame(width: shadeW, height: shadeH * 2)
                    .frame(height: shadeH, alignment: .top)
                    .clipped()
                // Lit inside of the rim
                Ellipse()
                    .fill(LinearGradient(colors: [warmWhite, warm.opacity(0.8)], startPoint: .top, endPoint: .bottom))
                    .frame(width: shadeW * 0.98, height: shadeH * 0.16)
                    .offset(y: shadeH * 0.08)
            }
            .frame(width: shadeW, height: shadeH)
            .shadow(color: warm.opacity(0.55), radius: h * 0.06, y: h * 0.05)
            .zIndex(1)

            // Light falling from under the shade onto the stem
            ZStack {
                Ellipse()
                    .fill(RadialGradient(colors: [warmWhite.opacity(0.9), warm.opacity(0.35), .clear],
                                         center: .top, startRadius: 0, endRadius: shadeW * 0.55))
                    .frame(width: shadeW * 1.1, height: h * 0.32)
                    .offset(y: h * 0.12)
                    .blur(radius: h * 0.02)
                Capsule().fill(matteBlack)
                    .frame(width: h * 0.022, height: h * 0.55)
            }
            .frame(height: h * 0.55)

            // Base: flat disc with a lit top
            ZStack(alignment: .top) {
                Capsule().fill(matteBlack)
                    .frame(width: h * 0.34, height: h * 0.055)
                Ellipse().fill(LinearGradient(colors: [warm.opacity(0.55), Color(white: 0.12)],
                                              startPoint: .top, endPoint: .bottom))
                    .frame(width: h * 0.32, height: h * 0.03)
            }
        }
        .frame(height: h, alignment: .bottom)
    }
}

/// A glowing opal glass sphere resting on a short matte cylinder.
struct GlobeLamp: View {
    let height: CGFloat

    var body: some View {
        let h = height
        let d = h * 0.56
        VStack(spacing: -d * 0.06) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [.white, warmWhite, warm, Color(red: 0.85, green: 0.5, blue: 0.25)],
                                         center: UnitPoint(x: 0.45, y: 0.42), startRadius: 0, endRadius: d * 0.6))
                // Opal glass: soft highlight and a darker lower rim
                Circle()
                    .fill(RadialGradient(colors: [.white.opacity(0.55), .clear], center: UnitPoint(x: 0.35, y: 0.28),
                                         startRadius: 0, endRadius: d * 0.2))
                Circle()
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.4), Color(red: 0.7, green: 0.4, blue: 0.2).opacity(0.5)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: d * 0.02)
            }
            .frame(width: d, height: d)
            .shadow(color: warm.opacity(0.9), radius: h * 0.14)
            .zIndex(1)

            // Matte base
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(bottomLeadingRadius: h * 0.01, bottomTrailingRadius: h * 0.01)
                    .fill(LinearGradient(colors: [Color(white: 0.08), Color(white: 0.24), Color(white: 0.06)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: d * 0.42, height: h * 0.14)
                Ellipse().fill(LinearGradient(colors: [warm.opacity(0.8), Color(white: 0.15)],
                                              startPoint: .top, endPoint: .bottom))
                    .frame(width: d * 0.42, height: h * 0.025)
                    .offset(y: -h * 0.012)
            }
        }
        .frame(height: h, alignment: .bottom)
    }
}

/// Glossy orange plastic mushroom lamp: a wide, low dome with a dimple on top,
/// a flared trumpet stem and a round foot, lit from inside.
struct OrangeMushroomLamp: View {
    let height: CGFloat

    static let orangeLight = Color(red: 1, green: 0.66, blue: 0.2)
    static let orange = Color(red: 0.98, green: 0.47, blue: 0.06)
    static let orangeDeep = Color(red: 0.78, green: 0.3, blue: 0.02)

    var body: some View {
        let h = height
        let shadeW = h * 1.3, shadeH = h * 0.47
        let stemH = h * 0.36, baseH = h * 0.11
        let gloss = LinearGradient(colors: [Self.orangeDeep, Self.orange, Self.orangeLight, Self.orange, Self.orangeDeep],
                                   startPoint: .leading, endPoint: .trailing)
        VStack(spacing: 0) {
            // Shade
            ZStack {
                MushroomShade()
                    .fill(LinearGradient(colors: [Self.orangeLight, Self.orange, Self.orangeDeep],
                                         startPoint: .top, endPoint: .bottom))
                // Lit from inside: brighter core
                MushroomShade()
                    .fill(RadialGradient(colors: [Color(red: 1, green: 0.85, blue: 0.45).opacity(0.75), .clear],
                                         center: UnitPoint(x: 0.5, y: 0.65), startRadius: 0, endRadius: shadeW * 0.45))
                // Dimple in the top
                Ellipse()
                    .fill(LinearGradient(colors: [Self.orangeDeep.opacity(0.9), Self.orange],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: shadeW * 0.36, height: shadeH * 0.13)
                    .offset(y: -shadeH * 0.41)
                // Glossy highlights
                Ellipse()
                    .fill(RadialGradient(colors: [.white.opacity(0.75), .white.opacity(0)], center: .center,
                                         startRadius: 0, endRadius: shadeW * 0.06))
                    .frame(width: shadeW * 0.12, height: shadeH * 0.2)
                    .offset(x: shadeW * 0.34, y: -shadeH * 0.08)
                MushroomShade()
                    .stroke(LinearGradient(colors: [.white.opacity(0.45), .clear, .clear],
                                           startPoint: .top, endPoint: .bottom), lineWidth: h * 0.008)
                // Shadowed underside of the rim
                Capsule()
                    .fill(LinearGradient(colors: [Self.orangeDeep, Color(red: 0.5, green: 0.17, blue: 0.02)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: shadeW * 0.9, height: shadeH * 0.1)
                    .offset(y: shadeH * 0.45)
            }
            .frame(width: shadeW, height: shadeH)
            .shadow(color: Self.orange.opacity(0.8), radius: h * 0.12)
            .zIndex(1)

            // Flared stem
            ZStack {
                Trumpet().fill(gloss)
                Trumpet().fill(LinearGradient(colors: [.clear, .white.opacity(0.4), .clear],
                                              startPoint: UnitPoint(x: 0.55, y: 0), endPoint: UnitPoint(x: 0.75, y: 0)))
            }
            .frame(width: h * 0.34, height: stemH)
            .overlay(alignment: .top) {
                // Glow spilling from under the shade onto the stem
                Ellipse().fill(Color(red: 1, green: 0.8, blue: 0.4).opacity(0.6))
                    .frame(width: h * 0.2, height: h * 0.05).blur(radius: h * 0.02)
            }

            // Foot
            ZStack(alignment: .top) {
                Capsule().fill(gloss).frame(width: h * 0.52, height: baseH)
                Capsule().fill(LinearGradient(colors: [Self.orangeLight, Self.orange.opacity(0)],
                                              startPoint: .top, endPoint: .bottom))
                    .frame(width: h * 0.46, height: baseH * 0.5)
                    .offset(y: baseH * 0.08)
            }
            .offset(y: -h * 0.02)
        }
        .frame(height: h, alignment: .bottom)
    }
}

/// Low dome with a rounded rim that curls under.
private struct MushroomShade: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.minX + w * 0.03, y: r.minY + h * 0.82))
        // Up and over the dome
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY),
                   control1: CGPoint(x: r.minX - w * 0.02, y: r.minY + h * 0.2),
                   control2: CGPoint(x: r.minX + w * 0.22, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX - w * 0.03, y: r.minY + h * 0.82),
                   control1: CGPoint(x: r.maxX - w * 0.22, y: r.minY),
                   control2: CGPoint(x: r.maxX + w * 0.02, y: r.minY + h * 0.2))
        // Rounded rim curling underneath
        p.addCurve(to: CGPoint(x: r.midX, y: r.maxY),
                   control1: CGPoint(x: r.maxX - w * 0.06, y: r.maxY),
                   control2: CGPoint(x: r.midX + w * 0.3, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.minX + w * 0.03, y: r.minY + h * 0.82),
                   control1: CGPoint(x: r.midX - w * 0.3, y: r.maxY),
                   control2: CGPoint(x: r.minX + w * 0.06, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Narrow at the top, flaring out to the foot.
private struct Trumpet: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, top = w * 0.2
        p.move(to: CGPoint(x: r.midX - top, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX + top, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.maxY),
                   control1: CGPoint(x: r.midX + top, y: r.minY + r.height * 0.6),
                   control2: CGPoint(x: r.maxX - w * 0.1, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.midX - top, y: r.minY),
                   control1: CGPoint(x: r.minX + w * 0.1, y: r.maxY),
                   control2: CGPoint(x: r.midX - top, y: r.minY + r.height * 0.6))
        p.closeSubpath()
        return p
    }
}
