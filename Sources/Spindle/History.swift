import AppKit
import SwiftUI

/// ~/Library/Application Support/Spindle, or $SPINDLE_DATA_DIR (used by test runs so they never touch your data).
func spindleDataDirectory() -> URL {
    if let custom = ProcessInfo.processInfo.environment["SPINDLE_DATA_DIR"] {
        return URL(fileURLWithPath: custom, isDirectory: true)
    }
    return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Spindle", isDirectory: true)
}

/// Songs you've listened to, newest first, saved in ~/Library/Application Support/Spindle.
@MainActor
final class History: ObservableObject {
    struct Entry: Codable, Identifiable, Equatable {
        var id = UUID()
        var title: String
        var artist: String
        var album: String
        var source: String
        var playedAt: Date
        var artFile: String?
        var trackID: String?
    }

    @Published private(set) var entries: [Entry] = []
    private var images: [UUID: NSImage] = [:]
    private let maxEntries = 200
    private let dir: URL
    private var listFile: URL { dir.appendingPathComponent("history.json") }

    init(directory: URL? = nil) {
        dir = directory ?? spindleDataDirectory()
        try? FileManager.default.createDirectory(at: dir.appendingPathComponent("art"),
                                                 withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: listFile) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            entries = (try? decoder.decode([Entry].self, from: data)) ?? []
        }
    }

    func add(_ track: Track, artwork: NSImage?) {
        // Don't log the same song twice in a row.
        if let top = entries.first, top.title == track.title, top.artist == track.artist { return }
        var entry = Entry(title: track.title, artist: track.artist, album: track.album,
                          source: track.source.rawValue, playedAt: Date(), trackID: track.trackID)
        if let artwork, let png = Self.thumbnailPNG(artwork) {
            let name = "\(entry.id.uuidString).png"
            if (try? png.write(to: dir.appendingPathComponent("art/\(name)"))) != nil {
                entry.artFile = name
                images[entry.id] = artwork
            }
        }
        entries.insert(entry, at: 0)
        while entries.count > maxEntries { removeArt(entries.removeLast()) }
        save()
    }

    func clear() {
        entries.forEach(removeArt)
        entries = []
        save()
    }

    func image(for entry: Entry) -> NSImage? {
        if let cached = images[entry.id] { return cached }
        guard let file = entry.artFile,
              let img = NSImage(contentsOf: dir.appendingPathComponent("art/\(file)")) else { return nil }
        images[entry.id] = img
        return img
    }

    /// Made-up history for previews.
    func showDemo() {
        let palette: [(NSColor, NSColor)] = [
            (.systemTeal, .systemIndigo), (.systemOrange, .systemPink), (.systemGreen, .systemBlue),
            (.systemYellow, .systemRed), (.systemPurple, .systemTeal), (.systemBrown, .systemOrange),
        ]
        entries = []
        for (i, c) in palette.enumerated() {
            let e = Entry(title: "Song \(i + 1)", artist: "Artist", album: "Album",
                          source: "Spotify", playedAt: Date().addingTimeInterval(Double(-i * 240)))
            images[e.id] = NSImage(size: NSSize(width: 300, height: 300), flipped: false) { r in
                NSGradient(colors: [c.0, c.1])?.draw(in: r, angle: Double(i * 50))
                NSColor.white.withAlphaComponent(0.8).setStroke()
                let p = NSBezierPath(ovalIn: r.insetBy(dx: 70, dy: 70)); p.lineWidth = 6; p.stroke()
                return true
            }
            entries.append(e)
        }
    }

    private func removeArt(_ e: Entry) {
        images[e.id] = nil
        if let f = e.artFile { try? FileManager.default.removeItem(at: dir.appendingPathComponent("art/\(f)")) }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(entries) { try? data.write(to: listFile, options: .atomic) }
    }

    private static func thumbnailPNG(_ image: NSImage, side: CGFloat = 300) -> Data? {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        guard let rep else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}

/// Past album covers lying in a loose pile on the desk, newest on top.
struct HistoryPile: View {
    @ObservedObject var history: History
    let size: CGFloat       // side of one cover
    var maxShown = 7
    var onSelect: (History.Entry) -> Void = { _ in }
    @Environment(\.hitLayer) private var hitLayer

    init(history: History, size: CGFloat, onSelect: @escaping (History.Entry) -> Void = { _ in }) {
        self.history = history
        self.size = size
        self.onSelect = onSelect
    }

    var body: some View {
        let shown = Array(history.entries.prefix(maxShown).reversed())   // bottom → top
        let thick = size * 0.035
        ZStack {
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, e in
                let lift = -CGFloat(i) * thick
                let turn = Self.jitter(e.id, range: 14)
                let slide = CGSize(width: Self.jitter(e.id, range: size * 0.06, salt: 3), height: 0)
                // Cardboard edge, a little below the face, so each sleeve looks thick.
                if !hitLayer {
                sleeve(nil, entry: e, edge: true)
                    .rotationEffect(.degrees(turn))
                    .rotation3DEffect(.degrees(64), axis: (x: 1, y: 0, z: 0), perspective: 0.35)
                    .offset(slide)
                    .offset(y: lift + thick * 0.9)
                }
                sleeve(history.image(for: e), entry: e, edge: false)
                    .rotationEffect(.degrees(turn))
                    .rotation3DEffect(.degrees(64), axis: (x: 1, y: 0, z: 0), perspective: 0.35)
                    .offset(slide)
                    .offset(y: lift)
                    .onTapGesture { onSelect(e) }
                    .help("\(e.title) — \(e.artist)")
            }
        }
        .frame(width: size * 1.5, height: size * 0.9)
        .animation(.spring(duration: 0.6), value: history.entries.first?.id)
    }

    @ViewBuilder
    private func sleeve(_ image: NSImage?, entry: History.Entry, edge: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.01)
        if hitLayer {
            // Invisible click target with exactly the cover's shape.
            shape.fill(Color.black.opacity(0.02)).frame(width: size, height: size).contentShape(shape)
        } else if edge {
            shape.fill(Color(red: 0.12, green: 0.09, blue: 0.07))
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.5), radius: size * 0.03, y: size * 0.02)
        } else {
            Group {
                if let image {
                    Image(nsImage: image).resizable().scaledToFill()
                } else {
                    ZStack {
                        Color(red: 0.2, green: 0.16, blue: 0.13)
                        Text(entry.title)
                            .font(.system(size: size * 0.08, design: .serif).italic())
                            .foregroundStyle(.white.opacity(0.7))
                            .padding(size * 0.1)
                    }
                }
            }
            .frame(width: size, height: size)
            .overlay(LinearGradient(colors: [.white.opacity(0.12), .clear, .black.opacity(0.2)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(shape)
        }
    }

    /// Stable "random" value per entry, so the pile doesn't reshuffle.
    static func jitter(_ id: UUID, range: CGFloat, salt: UInt8 = 0) -> CGFloat {
        let b = id.uuid
        let v = CGFloat((Int(b.0 ^ salt) << 8 | Int(b.5)) % 1000) / 999   // 0…1
        return (v * 2 - 1) * range
    }
}
