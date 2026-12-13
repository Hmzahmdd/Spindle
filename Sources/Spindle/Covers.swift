import CoreGraphics

/// How the album cover sits in the scene.
enum CoverMode: String, CaseIterable, Identifiable {
    case floating = "Floating"
    case standing = "Standing on the Desk"
    case flat = "Lying Flat"
    case stand = "On a Stand"
    var id: String { rawValue }

    static func named(_ name: String) -> CoverMode? { allCases.first { "\($0)" == name } }

    /// Where to catch clicks, relative to the point where the cover meets the desk.
    func hitBox(size s: CGFloat, drop: CGFloat) -> (center: CGPoint, size: CGSize) {
        switch self {
        case .floating: (CGPoint(x: 0, y: -drop), CGSize(width: s * 1.1, height: s * 1.1))
        case .standing: (CGPoint(x: 0, y: -s / 2), CGSize(width: s * 1.0, height: s * 1.05))
        case .flat: (CGPoint(x: 0, y: -s * 0.17), CGSize(width: s * 1.2, height: s * 0.5))
        case .stand: (CGPoint(x: 0, y: -s * 0.62), CGSize(width: s * 1.0, height: s * 1.25))
        }
    }
}
