import AppKit
import SwiftUI

/// Everything hanging on the wall and where it is. Saved in ~/Library/Application Support/Spindle/wall.json.
@MainActor
final class WallStore: ObservableObject {
    struct Item: Codable, Identifiable, Equatable {
        enum Kind: Codable, Equatable {
            case artist(String)                      // a PosterArtist id
            case album(title: String, artist: String)
            case image(path: String)
        }
        var id = UUID()
        var kind: Kind
        var x: Double        // centre, as a fraction of the screen width
        var y: Double        // centre, as a fraction of the screen height
        var tilt: Double

        var label: String {
            switch kind {
            case .artist(let id): return PosterArtist.all.first { $0.id == id }?.name.capitalized ?? id
            case .album(let t, let a): return "\(t) — \(a)"
            case .image(let p): return (p as NSString).lastPathComponent
            }
        }
    }

    @Published private(set) var items: [Item] = []
    @Published private var images: [UUID: NSImage] = [:]
    private var loading: Set<UUID> = []
    private var dragOrigin: [UUID: CGPoint] = [:]
    private let maxItems = 16
    private let dir: URL
    private var file: URL { dir.appendingPathComponent("wall.json") }

    init(directory: URL? = nil) {
        dir = directory ?? spindleDataDirectory()
        try? FileManager.default.createDirectory(at: dir.appendingPathComponent("covers"), withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([Item].self, from: data) {
            items = saved
        } else {
            // First run: carry over the band posters chosen earlier, else a starter wall.
            let d = UserDefaults.standard
            var kinds: [Item.Kind] = []
            if let p = d.string(forKey: "posterImagePath") { kinds.append(.image(path: p)) }
            if let ids = d.stringArray(forKey: "posterIDs") {
                kinds += ids.map { .artist($0) }
            } else {
                kinds = [.album(title: "The Dark Side of the Moon", artist: "Pink Floyd"),
                         .artist("bowie"),
                         .album(title: "Rumours", artist: "Fleetwood Mac")]
            }
            kinds.forEach { add($0, save: false) }
            save()
        }
    }

    // MARK: Editing

    func add(_ kind: Item.Kind, save shouldSave: Bool = true) {
        if items.count >= maxItems { items.removeFirst() }
        let spot = freeSpot()
        let tilt = Double.random(in: -2...2)
        items.append(Item(kind: kind, x: spot.x, y: spot.y, tilt: tilt))
        if shouldSave { save() }
    }

    func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
        images[id] = nil
        save()
    }

    func clear() {
        items = []
        images = [:]
        save()
    }

    /// Drag support: positions are fractions of the screen so they survive resolution changes.
    func drag(_ id: UUID, by translation: CGSize, in size: CGSize) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        if dragOrigin[id] == nil {
            dragOrigin[id] = CGPoint(x: items[i].x, y: items[i].y)
            let item = items.remove(at: i)          // bring to the front
            items.append(item)
        }
        guard let o = dragOrigin[id], let j = items.firstIndex(where: { $0.id == id }) else { return }
        items[j].x = min(max(o.x + translation.width / size.width, 0.03), 0.97)
        items[j].y = min(max(o.y + translation.height / size.height, 0.06), 0.94)
    }

    func endDrag(_ id: UUID) {
        dragOrigin[id] = nil
        save()
    }

    /// Search the catalogue for any album and hang its cover.
    func addSearch(_ text: String) async -> Bool {
        guard let hit = await CoverArt.search(text) else { return false }
        add(.album(title: hit.title, artist: hit.artist))
        if let img = NSImage(data: hit.image), let item = items.last {
            images[item.id] = img
            try? hit.image.write(to: coverFile(title: hit.title, artist: hit.artist))
        }
        return true
    }

    // MARK: Images

    func image(for item: Item) -> NSImage? {
        if let img = images[item.id] { return img }
        switch item.kind {
        case .artist:
            return nil
        case .image(let path):
            let img = NSImage(contentsOfFile: path)
            if let img { DispatchQueue.main.async { self.images[item.id] = img } }
            return img
        case .album(let title, let artist):
            let f = coverFile(title: title, artist: artist)
            if let img = NSImage(contentsOf: f) {
                DispatchQueue.main.async { self.images[item.id] = img }
                return img
            }
            if !loading.contains(item.id) {
                loading.insert(item.id)
                Task {
                    if let data = await CoverArt.fetch(title: title, artist: artist), let img = NSImage(data: data) {
                        try? data.write(to: f)
                        self.images[item.id] = img
                    }
                    self.loading.remove(item.id)
                }
            }
            return nil
        }
    }

    /// Fetch every missing cover now (used before taking a snapshot).
    func preload() async {
        for item in items {
            guard case .album(let t, let a) = item.kind, images[item.id] == nil, !loading.contains(item.id) else { continue }
            if let img = NSImage(contentsOf: coverFile(title: t, artist: a)) { images[item.id] = img; continue }
            loading.insert(item.id)
            if let data = await CoverArt.fetch(title: t, artist: a), let img = NSImage(data: data) {
                try? data.write(to: coverFile(title: t, artist: a))
                images[item.id] = img
            }
            loading.remove(item.id)
        }
    }

    // MARK: Private

    private func coverFile(title: String, artist: String) -> URL {
        let safe = "\(artist)-\(title)".lowercased().map { $0.isLetter || $0.isNumber ? $0 : "_" }
        return dir.appendingPathComponent("covers/\(String(safe.prefix(120))).jpg")
    }

    private func freeSpot() -> CGPoint {
        let spots: [CGPoint] = [
            .init(x: 0.1, y: 0.135), .init(x: 0.2, y: 0.142), .init(x: 0.72, y: 0.16),
            .init(x: 0.3, y: 0.12), .init(x: 0.62, y: 0.13),
            .init(x: 0.95, y: 0.14), .init(x: 0.4, y: 0.1), .init(x: 0.85, y: 0.08),
        ]
        for s in spots where !items.contains(where: { hypot($0.x - s.x, $0.y - s.y) < 0.05 }) { return s }
        return .init(x: 0.45 + Double.random(in: -0.1...0.1), y: 0.15 + Double.random(in: -0.05...0.05))
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) { try? data.write(to: file, options: .atomic) }
    }
}

// MARK: - Cover art lookup

/// Finds album covers: Apple's iTunes catalogue first, then the Cover Art Archive (MusicBrainz).
enum CoverArt {
    static let curated: [(title: String, artist: String)] = [
        ("The Dark Side of the Moon", "Pink Floyd"), ("Wish You Were Here", "Pink Floyd"), ("The Wall", "Pink Floyd"),
        ("Led Zeppelin IV", "Led Zeppelin"), ("Abbey Road", "The Beatles"),
        ("Sgt. Pepper's Lonely Hearts Club Band", "The Beatles"),
        ("The Rise and Fall of Ziggy Stardust and the Spiders from Mars", "David Bowie"),
        ("Rumours", "Fleetwood Mac"), ("A Night at the Opera", "Queen"), ("Nevermind", "Nirvana"),
        ("OK Computer", "Radiohead"), ("Random Access Memories", "Daft Punk"), ("Legend", "Bob Marley & The Wailers"),
        ("Purple Rain", "Prince"), ("Thriller", "Michael Jackson"), ("Sticky Fingers", "The Rolling Stones"),
        ("Electric Ladyland", "The Jimi Hendrix Experience"), ("The Doors", "The Doors"),
        ("Back to Black", "Amy Winehouse"), ("good kid, m.A.A.d city", "Kendrick Lamar"), ("AM", "Arctic Monkeys"),
        ("Currents", "Tame Impala"), ("Kind of Blue", "Miles Davis"), ("After Hours", "The Weeknd"),
        ("Demon Days", "Gorillaz"),
    ]

    private static let agent = "Spindle/0.1 (personal desktop app)"

    static func fetch(title: String, artist: String) async -> Data? {
        if let d = await itunes(title: title, artist: artist) { return d }
        return await coverArtArchive(title: title, artist: artist)
    }

    /// Free-text search: returns the best album and its cover.
    static func search(_ text: String) async -> (title: String, artist: String, image: Data)? {
        var c = URLComponents(string: "https://itunes.apple.com/search")!
        c.queryItems = [.init(name: "term", value: text), .init(name: "entity", value: "album"),
                        .init(name: "media", value: "music"), .init(name: "limit", value: "10")]
        guard let r: ITunes = await get(c.url!),
              let best = r.results.first(where: { !isSingle($0.collectionName) }) ?? r.results.first,
              let data = await download(bigArt(best.artworkUrl100)) else { return nil }
        return (best.collectionName, best.artistName, data)
    }

    private struct ITunes: Decodable {
        struct R: Decodable { let collectionName: String; let artistName: String; let artworkUrl100: String }
        let results: [R]
    }

    private static func itunes(title: String, artist: String) async -> Data? {
        var c = URLComponents(string: "https://itunes.apple.com/search")!
        c.queryItems = [.init(name: "term", value: "\(artist) \(title)"), .init(name: "entity", value: "album"),
                        .init(name: "media", value: "music"), .init(name: "limit", value: "25")]
        guard let r: ITunes = await get(c.url!) else { return nil }
        let want = norm(title), who = norm(artist)
        // Only accept a real match: right artist, and the title equal to or starting with ours.
        let hit = r.results
            .filter { norm($0.artistName).contains(who) || who.contains(norm($0.artistName)) }
            .filter { !isSingle($0.collectionName) }
            .first { norm($0.collectionName) == want || norm($0.collectionName).hasPrefix(want) }
        guard let hit else { return nil }
        return await download(bigArt(hit.artworkUrl100))
    }

    private struct MB: Decodable {
        struct G: Decodable { let id: String }
        let releaseGroups: [G]
        enum CodingKeys: String, CodingKey { case releaseGroups = "release-groups" }
    }

    private static func coverArtArchive(title: String, artist: String) async -> Data? {
        var c = URLComponents(string: "https://musicbrainz.org/ws/2/release-group/")!
        c.queryItems = [.init(name: "query", value: "releasegroup:\"\(title)\" AND artist:\"\(artist)\""),
                        .init(name: "fmt", value: "json"), .init(name: "limit", value: "1")]
        await MusicBrainzQueue.shared.waitTurn()   // MusicBrainz allows about one request a second
        guard let r: MB = await get(c.url!), let id = r.releaseGroups.first?.id,
              let url = URL(string: "https://coverartarchive.org/release-group/\(id)/front-500") else { return nil }
        return await download(url)
    }

    // MARK: helpers

    private static func norm(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "the ", with: "").filter { $0.isLetter || $0.isNumber }
    }

    private static func isSingle(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.hasSuffix("- single") || n.hasSuffix("- ep") || n.contains(" ep ")
    }

    private static func bigArt(_ small: String) -> URL? {
        URL(string: small.replacingOccurrences(of: "100x100bb", with: "600x600bb"))
    }

    private static func get<T: Decodable>(_ url: URL) async -> T? {
        guard let data = await download(url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func download(_ url: URL?) async -> Data? {
        guard let url else { return nil }
        var req = URLRequest(url: url)
        req.setValue(agent, forHTTPHeaderField: "User-Agent")
        for attempt in 0..<3 {   // these services rate-limit bursts; back off and retry
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let code = (resp as? HTTPURLResponse)?.statusCode {
                if code == 200, !data.isEmpty { return data }
                if code != 403 && code != 429 && code != 503 { return nil }
            }
            try? await Task.sleep(for: .seconds(1.5 * Double(attempt + 1)))
        }
        return nil
    }
}

/// Spaces out MusicBrainz requests.
actor MusicBrainzQueue {
    static let shared = MusicBrainzQueue()
    private var next = Date.distantPast

    func waitTurn() async {
        let now = Date()
        let start = max(now, next)
        next = start.addingTimeInterval(1.2)
        let wait = start.timeIntervalSince(now)
        if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
    }
}

// MARK: - Wall view

/// Draws the wall items, and in the click layer lets you drag them or right-click to take them down.
struct WallView: View {
    @ObservedObject var wall: WallStore
    let size: CGSize
    @Environment(\.hitLayer) private var hitLayer

    var body: some View {
        let unit = size.height * 0.128
        ForEach(wall.items) { item in
            let content = content(for: item)
            let box = PosterView.size(for: content, width: unit)
            Group {
                if hitLayer {
                    Rectangle()
                        .fill(Color.black.opacity(0.02))
                        .frame(width: box.width, height: box.height)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 2, coordinateSpace: .named("scene"))
                                .onChanged { v in wall.drag(item.id, by: v.translation, in: size) }
                                .onEnded { _ in wall.endDrag(item.id) }
                        )
                        .contextMenu {
                            Text(item.label)
                            Button("Take Down") { wall.remove(item.id) }
                        }
                } else {
                    PosterView(content: content, width: unit)
                }
            }
            .rotationEffect(.degrees(item.tilt))
            .position(x: item.x * size.width, y: item.y * size.height)
        }
    }

    private func content(for item: WallStore.Item) -> PosterView.Content {
        switch item.kind {
        case .artist(let id):
            return PosterArtist.all.first { $0.id == id }.map { .artist($0) } ?? .missing(id)
        case .image:
            return wall.image(for: item).map { .image($0) } ?? .missing(item.label)
        case .album(let t, let a):
            return .album(wall.image(for: item), title: t, artist: a)
        }
    }
}
