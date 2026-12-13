import SwiftUI

// MARK: - Desk colours

enum DeskWood: String, CaseIterable, Identifiable {
    case match = "Match Background"
    case walnut = "Walnut"
    case oak = "Light Oak"
    case cherry = "Cherry"
    case ebony = "Ebony"
    case white = "Painted White"
    case green = "Painted Green"
    var id: String { rawValue }

    static func named(_ name: String) -> DeskWood? { allCases.first { "\($0)" == name } }

    /// Top (back), middle and front colours; nil keeps the background's own desk.
    var colors: [Color]? {
        switch self {
        case .match: return nil
        case .walnut: return [Color(red: 0.42, green: 0.25, blue: 0.15), Color(red: 0.27, green: 0.15, blue: 0.08),
                              Color(red: 0.12, green: 0.06, blue: 0.03)]
        case .oak: return [Color(red: 0.78, green: 0.6, blue: 0.4), Color(red: 0.6, green: 0.43, blue: 0.26),
                           Color(red: 0.36, green: 0.24, blue: 0.13)]
        case .cherry: return [Color(red: 0.58, green: 0.22, blue: 0.13), Color(red: 0.4, green: 0.13, blue: 0.07),
                              Color(red: 0.18, green: 0.05, blue: 0.03)]
        case .ebony: return [Color(white: 0.17), Color(white: 0.09), Color(white: 0.03)]
        case .white: return [Color(red: 0.93, green: 0.91, blue: 0.87), Color(red: 0.78, green: 0.76, blue: 0.72),
                             Color(red: 0.52, green: 0.5, blue: 0.47)]
        case .green: return [Color(red: 0.25, green: 0.38, blue: 0.3), Color(red: 0.16, green: 0.26, blue: 0.2),
                             Color(red: 0.07, green: 0.12, blue: 0.09)]
        }
    }
}

extension RoomTheme {
    func with(desk: DeskWood) -> RoomTheme {
        guard let c = desk.colors else { return self }
        var t = self
        t.deskTop = c[0]; t.deskMid = c[1]; t.deskBottom = c[2]
        t.deskGrain = desk == .white ? 0.35 : desk == .oak ? 0.7 : 1
        return t
    }
}

// MARK: - Posters

/// An original typographic poster for a band or musician: name, home town and year, over an abstract pattern.
/// (No album art or logos, just the name in a design of our own.)
struct PosterArtist: Identifiable, Hashable {
    enum Motif { case rings, rays, waves, stripes, dots, grid }

    let id: String
    let name: String
    let line: String          // "London · 1965"
    let motif: Motif
    let colors: [Color]       // background, pattern, text

    static let all: [PosterArtist] = [
        .init(id: "pinkfloyd", name: "PINK FLOYD", line: "London · 1965", motif: .rings,
              colors: [Color(red: 0.06, green: 0.04, blue: 0.1), Color(red: 0.62, green: 0.3, blue: 0.85), Color(red: 0.95, green: 0.9, blue: 1)]),
        .init(id: "ledzeppelin", name: "LED ZEPPELIN", line: "London · 1968", motif: .rays,
              colors: [Color(red: 0.85, green: 0.74, blue: 0.55), Color(red: 0.55, green: 0.3, blue: 0.15), Color(red: 0.2, green: 0.1, blue: 0.05)]),
        .init(id: "beatles", name: "THE BEATLES", line: "Liverpool · 1960", motif: .dots,
              colors: [Color(red: 0.95, green: 0.93, blue: 0.88), Color(red: 0.15, green: 0.15, blue: 0.15), Color(red: 0.1, green: 0.1, blue: 0.1)]),
        .init(id: "bowie", name: "DAVID BOWIE", line: "London · 1947", motif: .stripes,
              colors: [Color(red: 0.08, green: 0.1, blue: 0.2), Color(red: 0.9, green: 0.25, blue: 0.3), Color(red: 0.95, green: 0.85, blue: 0.4)]),
        .init(id: "fleetwood", name: "FLEETWOOD MAC", line: "London · 1967", motif: .waves,
              colors: [Color(red: 0.92, green: 0.82, blue: 0.68), Color(red: 0.75, green: 0.45, blue: 0.3), Color(red: 0.3, green: 0.16, blue: 0.1)]),
        .init(id: "queen", name: "QUEEN", line: "London · 1970", motif: .rays,
              colors: [Color(red: 0.1, green: 0.05, blue: 0.05), Color(red: 0.85, green: 0.65, blue: 0.2), Color(red: 1, green: 0.9, blue: 0.6)]),
        .init(id: "nirvana", name: "NIRVANA", line: "Aberdeen, WA · 1987", motif: .waves,
              colors: [Color(red: 0.25, green: 0.55, blue: 0.75), Color(red: 0.9, green: 0.95, blue: 1), Color(red: 1, green: 1, blue: 1)]),
        .init(id: "radiohead", name: "RADIOHEAD", line: "Abingdon · 1985", motif: .grid,
              colors: [Color(red: 0.9, green: 0.9, blue: 0.86), Color(red: 0.2, green: 0.35, blue: 0.6), Color(red: 0.12, green: 0.12, blue: 0.15)]),
        .init(id: "daftpunk", name: "DAFT PUNK", line: "Paris · 1993", motif: .grid,
              colors: [Color(red: 0.03, green: 0.03, blue: 0.05), Color(red: 0.95, green: 0.75, blue: 0.3), Color(red: 1, green: 0.85, blue: 0.5)]),
        .init(id: "marley", name: "BOB MARLEY", line: "Nine Mile, Jamaica · 1945", motif: .stripes,
              colors: [Color(red: 0.1, green: 0.35, blue: 0.2), Color(red: 0.95, green: 0.8, blue: 0.2), Color(red: 1, green: 0.95, blue: 0.85)]),
        .init(id: "prince", name: "PRINCE", line: "Minneapolis · 1958", motif: .rings,
              colors: [Color(red: 0.25, green: 0.08, blue: 0.35), Color(red: 0.85, green: 0.5, blue: 0.95), Color(red: 1, green: 0.95, blue: 1)]),
        .init(id: "mj", name: "MICHAEL JACKSON", line: "Gary, Indiana · 1958", motif: .dots,
              colors: [Color(red: 0.08, green: 0.08, blue: 0.08), Color(red: 0.9, green: 0.9, blue: 0.9), Color(red: 1, green: 1, blue: 1)]),
        .init(id: "stones", name: "THE ROLLING STONES", line: "London · 1962", motif: .stripes,
              colors: [Color(red: 0.95, green: 0.92, blue: 0.85), Color(red: 0.8, green: 0.1, blue: 0.12), Color(red: 0.1, green: 0.1, blue: 0.1)]),
        .init(id: "hendrix", name: "JIMI HENDRIX", line: "Seattle · 1942", motif: .waves,
              colors: [Color(red: 0.3, green: 0.08, blue: 0.3), Color(red: 1, green: 0.55, blue: 0.2), Color(red: 1, green: 0.9, blue: 0.6)]),
        .init(id: "doors", name: "THE DOORS", line: "Los Angeles · 1965", motif: .rays,
              colors: [Color(red: 0.12, green: 0.1, blue: 0.08), Color(red: 0.6, green: 0.2, blue: 0.1), Color(red: 0.95, green: 0.85, blue: 0.7)]),
        .init(id: "amy", name: "AMY WINEHOUSE", line: "London · 1983", motif: .dots,
              colors: [Color(red: 0.12, green: 0.06, blue: 0.06), Color(red: 0.85, green: 0.25, blue: 0.3), Color(red: 1, green: 0.92, blue: 0.9)]),
        .init(id: "kendrick", name: "KENDRICK LAMAR", line: "Compton · 1987", motif: .grid,
              colors: [Color(red: 0.9, green: 0.88, blue: 0.82), Color(red: 0.2, green: 0.2, blue: 0.2), Color(red: 0.08, green: 0.08, blue: 0.08)]),
        .init(id: "arctic", name: "ARCTIC MONKEYS", line: "Sheffield · 2002", motif: .waves,
              colors: [Color(red: 0.02, green: 0.02, blue: 0.03), Color(red: 0.95, green: 0.95, blue: 0.95), Color(red: 1, green: 1, blue: 1)]),
    ]

    static let defaultIDs = ["pinkfloyd", "bowie", "fleetwood"]
}

/// One framed poster on the wall: a band poster, an album cover in a square frame, or your own picture.
struct PosterView: View {
    enum Content {
        case artist(PosterArtist)
        case image(NSImage)
        case album(NSImage?, title: String, artist: String)
        case missing(String)
    }
    let content: Content
    let width: CGFloat

    /// Outer size for a given base width: posters are portrait, album frames are square.
    static func size(for content: Content, width: CGFloat) -> CGSize {
        if case .album = content { return CGSize(width: width * 1.3, height: width * 1.3) }
        return CGSize(width: width, height: width * 1.4)
    }

    var body: some View {
        if case .album(let img, let title, let artist) = content {
            AlbumPrint(image: img, title: title, artist: artist, side: Self.size(for: content, width: width).width)
        } else {
            framed
        }
    }

    private var framed: some View {
        let box = Self.size(for: content, width: width)
        let frame = width * 0.035
        return ZStack {
            Rectangle().fill(Color(white: 0.06))                       // frame
            Group {
                switch content {
                case .artist(let a):
                    ArtistPoster(artist: a)
                case .image(let img):
                    Image(nsImage: img).resizable().scaledToFill()
                case .album(let img, let title, let artist):
                    // Record-frame style: white mat around the square cover
                    ZStack {
                        Color(white: 0.94)
                        Group {
                            if let img {
                                Image(nsImage: img).resizable().scaledToFill()
                            } else {
                                ZStack {
                                    Color(white: 0.15)
                                    VStack(spacing: 4) {
                                        Text(title).font(.system(size: width * 0.08, weight: .semibold, design: .serif))
                                        Text(artist).font(.system(size: width * 0.06)).opacity(0.7)
                                    }
                                    .foregroundStyle(.white.opacity(0.8))
                                    .multilineTextAlignment(.center)
                                    .padding(width * 0.06)
                                }
                            }
                        }
                        .frame(width: box.width * 0.78, height: box.width * 0.78)
                        .clipped()
                        .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
                    }
                case .missing(let name):
                    ZStack {
                        Color(white: 0.2)
                        Text(name).font(.system(size: width * 0.07)).foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
            .frame(width: box.width - frame * 2, height: box.height - frame * 2)
            .clipped()
            // Glass glare
            LinearGradient(colors: [.white.opacity(0.14), .clear, .clear, .white.opacity(0.05)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .padding(frame)
        }
        .frame(width: box.width, height: box.height)
        .shadow(color: .black.opacity(0.5), radius: width * 0.06, x: width * 0.02, y: width * 0.05)
    }
}

/// An album cover stuck straight onto the wall: no frame, just the print,
/// with a tight contact shadow and a soft drop shadow so it sits a layer above the wall.
private struct AlbumPrint: View {
    let image: NSImage?
    let title: String
    let artist: String
    let side: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Color(white: 0.15)
                    VStack(spacing: 4) {
                        Text(title).font(.system(size: side * 0.07, weight: .semibold, design: .serif))
                        Text(artist).font(.system(size: side * 0.05)).opacity(0.7)
                    }
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(side * 0.06)
                }
            }
        }
        .frame(width: side, height: side)
        .clipped()
        // Faint printed-paper sheen and a lit top edge
        .overlay(LinearGradient(colors: [.white.opacity(0.10), .clear, .black.opacity(0.08)],
                                startPoint: .topLeading, endPoint: .bottomTrailing))
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.18)).frame(height: 1) }
        // Two shadows: one hugging the edges, one falling further down the wall
        .shadow(color: .black.opacity(0.45), radius: side * 0.012, x: 0, y: side * 0.01)
        .shadow(color: .black.opacity(0.4), radius: side * 0.07, x: side * 0.025, y: side * 0.06)
    }
}

private struct ArtistPoster: View {
    let artist: PosterArtist

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let bg = artist.colors[0], fg = artist.colors[1], ink = artist.colors[2]
            ZStack {
                bg
                Canvas { ctx, s in draw(artist.motif, ctx: ctx, size: s, color: fg) }
                    .frame(width: w, height: h * 0.72)
                    .position(x: w / 2, y: h * 0.38)
                VStack(spacing: h * 0.012) {
                    Spacer()
                    Text(artist.name)
                        .font(.system(size: w * (artist.name.count > 11 ? 0.1 : 0.13), weight: .black, design: .default))
                        .tracking(w * 0.006)
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                    Rectangle().fill(ink.opacity(0.6)).frame(width: w * 0.3, height: max(1, h * 0.004))
                    Text(artist.line.uppercased())
                        .font(.system(size: w * 0.045, weight: .medium, design: .monospaced))
                        .tracking(w * 0.004)
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                        .opacity(0.8)
                }
                .foregroundStyle(ink)
                .padding(.horizontal, w * 0.07)
                .padding(.bottom, h * 0.06)
            }
        }
    }

    private func draw(_ motif: PosterArtist.Motif, ctx: GraphicsContext, size s: CGSize, color: Color) {
        let c = CGPoint(x: s.width / 2, y: s.height / 2)
        switch motif {
        case .rings:
            for i in 0..<9 {
                let r = s.width * (0.08 + CGFloat(i) * 0.05)
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                           with: .color(color.opacity(1 - Double(i) * 0.1)), lineWidth: s.width * 0.018)
            }
        case .rays:
            for i in 0..<24 where i % 2 == 0 {
                let a0 = Double(i) / 24 * 2 * .pi, a1 = Double(i + 1) / 24 * 2 * .pi
                var p = Path()
                p.move(to: CGPoint(x: c.x, y: s.height * 0.9))
                p.addLine(to: CGPoint(x: c.x + cos(a0) * s.width * 2, y: s.height * 0.9 + sin(a0) * s.width * 2))
                p.addLine(to: CGPoint(x: c.x + cos(a1) * s.width * 2, y: s.height * 0.9 + sin(a1) * s.width * 2))
                ctx.fill(p, with: .color(color.opacity(0.85)))
            }
            let r = s.width * 0.2
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: s.height * 0.9 - r, width: r * 2, height: r * 2)), with: .color(color))
        case .waves:
            for i in 0..<10 {
                var p = Path()
                let y0 = s.height * (0.1 + CGFloat(i) * 0.09)
                p.move(to: CGPoint(x: 0, y: y0))
                for x in stride(from: 0, through: s.width, by: 2) {
                    p.addLine(to: CGPoint(x: x, y: y0 + sin(x / s.width * 2 * .pi * 1.5 + CGFloat(i) * 0.6) * s.height * 0.03))
                }
                ctx.stroke(p, with: .color(color.opacity(0.9 - Double(i) * 0.06)), lineWidth: s.width * 0.02)
            }
        case .stripes:
            for i in 0..<6 {
                let band = CGRect(x: 0, y: s.height * (0.15 + CGFloat(i) * 0.11), width: s.width, height: s.height * 0.06)
                ctx.fill(Path(band), with: .color(color.opacity(1 - Double(i) * 0.13)))
            }
        case .dots:
            let n = 7
            for row in 0..<n {
                for col in 0..<n {
                    let x = s.width * (CGFloat(col) + 0.5) / CGFloat(n)
                    let y = s.height * (CGFloat(row) + 0.5) / CGFloat(n)
                    let d = hypot(x - c.x, y - c.y) / (s.width * 0.6)
                    let r = s.width * 0.045 * max(0.2, 1 - d)
                    ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color))
                }
            }
        case .grid:
            // A floor grid running to the horizon
            let horizon = s.height * 0.35
            for i in 0...10 {
                let x = s.width * CGFloat(i) / 10
                var p = Path(); p.move(to: CGPoint(x: c.x, y: horizon)); p.addLine(to: CGPoint(x: (x - c.x) * 3 + c.x, y: s.height))
                ctx.stroke(p, with: .color(color.opacity(0.8)), lineWidth: 1)
            }
            for j in 1...8 {
                let t = pow(CGFloat(j) / 8, 2)
                let y = horizon + (s.height - horizon) * t
                var p = Path(); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: s.width, y: y))
                ctx.stroke(p, with: .color(color.opacity(0.8)), lineWidth: 1)
            }
            let r = s.width * 0.18
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: horizon - r * 1.2, width: r * 2, height: r * 2)),
                     with: .color(color.opacity(0.9)))
        }
    }
}
