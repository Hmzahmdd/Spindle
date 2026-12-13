import Foundation
import SwiftUI

/// Time-synced lyrics from LRCLIB (lrclib.net), a free lyrics database that needs no account.
@MainActor
final class Lyrics: ObservableObject {
    struct Line: Equatable {
        let time: Double
        let text: String
    }

    enum Status { case idle, loading, notFound, ready }

    @Published private(set) var lines: [Line] = []
    @Published private(set) var status: Status = .idle
    private var key: String?

    func update(for track: Track?, enabled: Bool) {
        guard enabled, let t = track else { return }
        let k = "\(t.artist)|\(t.title)"
        guard k != key else { return }
        key = k
        lines = []
        status = .loading
        Task {
            let found = await Self.fetch(title: t.title, artist: t.artist, album: t.album, duration: t.duration)
            guard self.key == k else { return }
            self.lines = found
            self.status = found.isEmpty ? .notFound : .ready
        }
    }

    /// Index of the line being sung at `position`, if any.
    func index(at position: Double) -> Int? {
        lines.lastIndex(where: { $0.time <= position + 0.15 })
    }

    func showDemo() {
        key = "demo"
        status = .ready
        lines = [
            .init(time: 58, text: "Streetlights hum a slower tune"),
            .init(time: 64, text: "We're driving out past the edge of June"),
            .init(time: 72, text: "Nothing left but the radio"),
            .init(time: 79, text: "And the long road home"),
        ]
    }

    // MARK: - Fetching

    nonisolated private static func fetch(title: String, artist: String, album: String,
                                          duration: Double) async -> [Line] {
        var get = URLComponents(string: "https://lrclib.net/api/get")!
        get.queryItems = [
            .init(name: "track_name", value: title),
            .init(name: "artist_name", value: artist),
            .init(name: "album_name", value: album),
            .init(name: "duration", value: String(Int(duration.rounded()))),
        ]
        if let synced = await request(get.url!, as: Entry.self)?.syncedLyrics {
            return parse(synced)
        }
        // Looser match when album or duration differ.
        var search = URLComponents(string: "https://lrclib.net/api/search")!
        search.queryItems = [.init(name: "track_name", value: title), .init(name: "artist_name", value: artist)]
        if let results = await request(search.url!, as: [Entry].self),
           let synced = results.first(where: { $0.syncedLyrics != nil })?.syncedLyrics {
            return parse(synced)
        }
        return []
    }

    private struct Entry: Decodable { let syncedLyrics: String? }

    nonisolated private static func request<T: Decodable>(_ url: URL, as: T.Type) async -> T? {
        var req = URLRequest(url: url)
        req.setValue("Spindle/0.1 (desktop turntable)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: req),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// Parses LRC text: lines like "[01:23.45] words".
    nonisolated static func parse(_ lrc: String) -> [Line] {
        var out: [Line] = []
        for raw in lrc.split(whereSeparator: \.isNewline) {
            var rest = Substring(raw)
            var times: [Double] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                let parts = tag.split(separator: ":")
                if parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) {
                    times.append(m * 60 + s)
                }
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            for t in times { out.append(Line(time: t, text: text)) }
        }
        return out.sorted { $0.time < $1.time }
    }
}

/// Current lyric line, with the next one faintly below.
struct LyricsView: View {
    @ObservedObject var player: NowPlaying
    @ObservedObject var lyrics: Lyrics
    @ObservedObject var scrub: ScrubState
    let u: CGFloat
    let animate: Bool
    @Environment(\.ink) private var ink

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: !animate)) { ctx in
            let pos = scrub.isScrubbing ? scrub.previewPosition : player.currentPosition(at: ctx.date)
            let i = lyrics.index(at: pos)
            let current = i.map { lyrics.lines[$0].text } ?? ""
            let next = lyrics.lines.indices.contains((i ?? -1) + 1) ? lyrics.lines[(i ?? -1) + 1].text : ""
            VStack(spacing: u * 0.02) {
                Text(current.isEmpty ? (i == nil ? "" : "♪") : current)
                    .font(.system(size: u * 0.06, design: .serif))
                    .foregroundStyle(ink.opacity(0.95))
                    .lineLimit(2)
                    .id("c\(i ?? -1)")
                    .transition(.opacity.combined(with: .offset(y: u * 0.02)))
                Text(next)
                    .font(.system(size: u * 0.034, design: .serif))
                    .foregroundStyle(ink.opacity(0.4))
                    .lineLimit(1)
                    .id("n\(i ?? -1)")
                    .transition(.opacity)
            }
            .multilineTextAlignment(.center)
            .animation(.easeOut(duration: 0.35), value: i)
        }
        .frame(width: u * 1.9, height: u * 0.24, alignment: .top)
        .shadow(color: ink == .white ? .black.opacity(0.55) : .white.opacity(0.35), radius: 8)
    }
}
