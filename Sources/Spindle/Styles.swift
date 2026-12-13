import SwiftUI

// MARK: - Backgrounds

enum BackgroundStyle: String, CaseIterable, Identifiable {
    case evening = "Warm Evening"
    case midnight = "Midnight Blue"
    case sage = "Sage Green"
    case rose = "Dusty Rose"
    case daylight = "Daylight"
    case wallpaper = "My Wallpaper"
    case custom = "Custom Image"
    var id: String { rawValue }

    /// Colours for the drawn room; nil when the room isn't drawn.
    var theme: RoomTheme? {
        switch self {
        case .evening: return .evening
        case .midnight: return .midnight
        case .sage: return .sage
        case .rose: return .rose
        case .daylight: return .daylight
        case .wallpaper, .custom: return nil
        }
    }

    /// Text colour that reads well on this background.
    var ink: Color { self == .daylight ? Color(red: 0.16, green: 0.11, blue: 0.08) : .white }

    static func named(_ name: String) -> BackgroundStyle? { allCases.first { "\($0)" == name } }
}

struct RoomTheme {
    var wallTop: Color
    var wallBottom: Color
    var glow: Color          // lamp light on the wall
    var glowEdge: Color
    var corner: Double       // how dark the left corner is
    var deskTop: Color
    var deskMid: Color
    var deskBottom: Color
    var deskLight: Color     // pool of lamp light on the desk
    var deskGrain: Double = 1

    static let evening = RoomTheme(
        wallTop: Color(red: 0.22, green: 0.12, blue: 0.08), wallBottom: Color(red: 0.50, green: 0.30, blue: 0.19),
        glow: Color(red: 1.0, green: 0.78, blue: 0.52).opacity(0.85), glowEdge: Color(red: 0.95, green: 0.55, blue: 0.28).opacity(0.35),
        corner: 0.45,
        deskTop: Color(red: 0.46, green: 0.22, blue: 0.11), deskMid: Color(red: 0.30, green: 0.13, blue: 0.06),
        deskBottom: Color(red: 0.14, green: 0.06, blue: 0.03), deskLight: Color(red: 1, green: 0.62, blue: 0.3).opacity(0.45))

    static let midnight = RoomTheme(
        wallTop: Color(red: 0.04, green: 0.06, blue: 0.12), wallBottom: Color(red: 0.13, green: 0.17, blue: 0.29),
        glow: Color(red: 1.0, green: 0.8, blue: 0.58).opacity(0.55), glowEdge: Color(red: 0.45, green: 0.45, blue: 0.7).opacity(0.25),
        corner: 0.5,
        deskTop: Color(red: 0.24, green: 0.15, blue: 0.11), deskMid: Color(red: 0.13, green: 0.08, blue: 0.06),
        deskBottom: Color(red: 0.05, green: 0.03, blue: 0.03), deskLight: Color(red: 1, green: 0.7, blue: 0.45).opacity(0.3))

    static let sage = RoomTheme(
        wallTop: Color(red: 0.13, green: 0.17, blue: 0.13), wallBottom: Color(red: 0.36, green: 0.42, blue: 0.32),
        glow: Color(red: 1.0, green: 0.86, blue: 0.62).opacity(0.7), glowEdge: Color(red: 0.75, green: 0.7, blue: 0.4).opacity(0.3),
        corner: 0.4,
        deskTop: Color(red: 0.48, green: 0.32, blue: 0.19), deskMid: Color(red: 0.31, green: 0.2, blue: 0.11),
        deskBottom: Color(red: 0.14, green: 0.09, blue: 0.05), deskLight: Color(red: 1, green: 0.78, blue: 0.45).opacity(0.38))

    static let rose = RoomTheme(
        wallTop: Color(red: 0.25, green: 0.12, blue: 0.14), wallBottom: Color(red: 0.6, green: 0.38, blue: 0.38),
        glow: Color(red: 1.0, green: 0.82, blue: 0.66).opacity(0.75), glowEdge: Color(red: 0.95, green: 0.55, blue: 0.5).opacity(0.3),
        corner: 0.4,
        deskTop: Color(red: 0.44, green: 0.24, blue: 0.16), deskMid: Color(red: 0.28, green: 0.14, blue: 0.09),
        deskBottom: Color(red: 0.13, green: 0.06, blue: 0.04), deskLight: Color(red: 1, green: 0.68, blue: 0.5).opacity(0.4))

    static let daylight = RoomTheme(
        wallTop: Color(red: 0.78, green: 0.73, blue: 0.65), wallBottom: Color(red: 0.92, green: 0.88, blue: 0.81),
        glow: Color(red: 1.0, green: 0.95, blue: 0.85).opacity(0.6), glowEdge: Color(red: 1, green: 0.9, blue: 0.75).opacity(0.2),
        corner: 0.15,
        deskTop: Color(red: 0.74, green: 0.55, blue: 0.36), deskMid: Color(red: 0.58, green: 0.4, blue: 0.24),
        deskBottom: Color(red: 0.36, green: 0.23, blue: 0.13), deskLight: Color(red: 1, green: 0.92, blue: 0.75).opacity(0.3))
}

/// A picture of your choosing behind the scene, slightly dimmed so the turntable stands out.
struct CustomBackdrop: View {
    let image: NSImage
    var body: some View {
        Image(nsImage: image).resizable().scaledToFill()
            .overlay(RadialGradient(colors: [.clear, .black.opacity(0.45)], center: .center,
                                    startRadius: 0, endRadius: 1400))
            .overlay(Color.black.opacity(0.15))
            .clipped()
    }
}

// MARK: - Turntable finishes

enum DeckFinish: String, CaseIterable, Identifiable {
    case walnut = "Walnut"
    case black = "Matte Black"
    case white = "Arctic White"
    case silver = "Brushed Silver"
    case teal = "Retro Teal"
    var id: String { rawValue }

    static func named(_ name: String) -> DeckFinish? { allCases.first { "\($0)" == name } }

    var look: DeckLook {
        switch self {
        case .walnut:
            return DeckLook(top: [Color(red: 0.40, green: 0.24, blue: 0.14), Color(red: 0.24, green: 0.14, blue: 0.08)],
                            grain: .black, grainStrength: 1,
                            front: [Color(red: 0.36, green: 0.21, blue: 0.11), Color(red: 0.22, green: 0.12, blue: 0.06),
                                    Color(red: 0.12, green: 0.07, blue: 0.04)],
                            badge: Color(red: 0.85, green: 0.68, blue: 0.4))
        case .black:
            return DeckLook(top: [Color(white: 0.16), Color(white: 0.08)], grain: .white, grainStrength: 0.15,
                            front: [Color(white: 0.13), Color(white: 0.07), Color(white: 0.03)],
                            badge: Color(white: 0.6))
        case .white:
            return DeckLook(top: [Color(red: 0.95, green: 0.94, blue: 0.91), Color(red: 0.82, green: 0.8, blue: 0.76)],
                            grain: .black, grainStrength: 0.12,
                            front: [Color(red: 0.62, green: 0.44, blue: 0.28), Color(red: 0.45, green: 0.3, blue: 0.18),
                                    Color(red: 0.28, green: 0.18, blue: 0.1)],
                            badge: Color(red: 0.95, green: 0.88, blue: 0.75))
        case .silver:
            return DeckLook(top: [Color(white: 0.78), Color(white: 0.52)], grain: .white, grainStrength: 0.9,
                            front: [Color(white: 0.6), Color(white: 0.4), Color(white: 0.22)],
                            badge: Color(white: 0.2))
        case .teal:
            return DeckLook(top: [Color(red: 0.18, green: 0.45, blue: 0.46), Color(red: 0.09, green: 0.27, blue: 0.29)],
                            grain: .black, grainStrength: 0.3,
                            front: [Color(red: 0.86, green: 0.8, blue: 0.68), Color(red: 0.7, green: 0.63, blue: 0.5),
                                    Color(red: 0.45, green: 0.39, blue: 0.3)],
                            badge: Color(red: 0.85, green: 0.68, blue: 0.4))
        }
    }
}

struct DeckLook {
    var top: [Color]          // deck surface
    var grain: Color          // wood grain / brushed-metal lines
    var grainStrength: Double
    var front: [Color]        // front face, top to bottom
    var badge: Color
}

private struct DeckLookKey: EnvironmentKey { static let defaultValue = DeckFinish.walnut.look }
private struct InkKey: EnvironmentKey { static let defaultValue = Color.white }

extension EnvironmentValues {
    var deckLook: DeckLook {
        get { self[DeckLookKey.self] }
        set { self[DeckLookKey.self] = newValue }
    }
    /// Colour of the song title and lyrics.
    var ink: Color {
        get { self[InkKey.self] }
        set { self[InkKey.self] = newValue }
    }
}
