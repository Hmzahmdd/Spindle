import AppKit
import Combine

enum PlayerSource: String {
    case spotify = "Spotify"
    case music = "Apple Music"
}

struct Track: Equatable {
    var title: String
    var artist: String
    var album: String
    var position: Double
    var duration: Double
    var isPlaying: Bool
    var artworkURL: String?
    var source: PlayerSource
    /// Spotify URI or Apple Music persistent ID, used to replay the song later.
    var trackID: String?
    /// The player's own volume, 0–100.
    var volume: Double?

    var artworkKey: String { "\(source.rawValue)|\(album)|\(title)" }
}

/// Reads what Spotify or Apple Music is playing through AppleScript.
/// Only asks an app that is already running, so it never launches one.
@MainActor
final class NowPlaying: ObservableObject {
    @Published private(set) var track: Track?
    @Published private(set) var artwork: NSImage?
    @Published private(set) var updatedAt = Date()
    /// Volume shown on the knob, 0–100.
    @Published private(set) var volume: Double = 50
    private var lastVolumeChange: Date?
    private var volumeInFlight = false
    private var pendingVolume: Double?

    var isPlaying: Bool { track?.isPlaying ?? false }

    private var timer: Timer?
    private var inFlight = false
    private var artworkKey: String?
    private var artworkOwner: String?   // which song `artwork` belongs to

    /// Called when a song stops being the current one, with its cover if loaded.
    var onSongEnded: ((Track, NSImage?) -> Void)?
    private var lastSeek: Date?
    private let queue = DispatchQueue(label: "spindle.applescript")

    private static let spotifyID = "com.spotify.client"
    private static let musicID = "com.apple.Music"

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        let center = DistributedNotificationCenter.default()
        for name in ["com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo"] {
            center.addObserver(forName: .init(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        refresh()
    }

    /// Where the song is now, counting time since the last poll.
    func currentPosition(at date: Date) -> Double {
        guard let t = track else { return 0 }
        let p = t.position + (t.isPlaying ? date.timeIntervalSince(updatedAt) : 0)
        return min(max(p, 0), t.duration)
    }

    /// Jump to `seconds` in the playing app.
    func seek(to seconds: Double) {
        guard var t = track else { return }
        let s = min(max(seconds, 0), max(t.duration - 1, 0))
        t.position = s
        track = t
        updatedAt = Date()
        lastSeek = Date()
        if dryRun { print("seek to \(Int(s))s"); return }
        let app = t.source == .spotify ? "Spotify" : "Music"
        let script = "tell application \"\(app)\" to set player position to \(String(format: "%.2f", s))"
        queue.async { _ = Self.run(script) }
    }

    /// When true, player commands are printed instead of sent (used by `--clicktest`).
    var dryRun = false

    func nextTrack() { command("next track", label: "next") }
    func previousTrack() { command("previous track", label: "previous") }
    /// Turn the volume to `value` (0–100). Rapid changes are merged so the player isn't flooded.
    func setVolume(_ value: Double) {
        let v = min(max(value, 0), 100)
        volume = v
        lastVolumeChange = Date()
        if dryRun { print("volume \(Int(v.rounded()))"); return }
        guard let t = track else { return }
        pendingVolume = v
        guard !volumeInFlight else { return }
        volumeInFlight = true
        let app = t.source == .spotify ? "Spotify" : "Music"
        func sendNext() {
            guard let target = pendingVolume else { volumeInFlight = false; return }
            pendingVolume = nil
            let script = "tell application \"\(app)\" to set sound volume to \(Int(target.rounded()))"
            queue.async {
                _ = Self.run(script)
                DispatchQueue.main.async { MainActor.assumeIsolated { sendNext() } }
            }
        }
        sendNext()
    }

    func playPause() { command("playpause", label: "play/pause") }

    /// Play a song again from the history.
    func play(source: String, trackID: String?, title: String, artist: String) {
        if dryRun { print("play \(title) — \(artist)"); return }
        let q = { (s: String) in "\"" + s.replacingOccurrences(of: "\\", with: "\\\\")
                                          .replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
        let script: String
        if source == PlayerSource.spotify.rawValue {
            guard let id = trackID else { return }
            script = "tell application \"Spotify\" to play track \(q(id))"
        } else {
            script = """
            tell application "Music"
                set r to {}
                try
                    set r to (every track of library playlist 1 whose persistent ID is \(q(trackID ?? "")))
                end try
                if r is {} then set r to (every track of library playlist 1 whose name is \(q(title)) and artist is \(q(artist)))
                if r is not {} then play item 1 of r
            end tell
            """
        }
        runThenRefresh(script)
    }

    private func command(_ verb: String, label: String) {
        if dryRun { print(label); return }
        guard let t = track else { return }
        let app = t.source == .spotify ? "Spotify" : "Music"
        runThenRefresh("tell application \"\(app)\" to \(verb)")
    }

    private func runThenRefresh(_ script: String) {
        queue.async {
            _ = Self.run(script)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                MainActor.assumeIsolated { self.refresh() }
            }
        }
    }

    /// Fake playing state, used only for `--snapshot --demo` previews.
    func pauseDemo() { track?.isPlaying = false }
    func setDemoVolume(_ v: Double) { volume = v }

    func showDemo(art: NSImage?) {
        track = Track(title: "Midnight Drive", artist: "The Night Owls", album: "After Dark",
                      position: 70, duration: 214, isPlaying: true, artworkURL: nil, source: .spotify)
        artwork = art
        artworkKey = "demo"
        artworkOwner = track?.artworkKey
    }

    func refresh() {
        guard !inFlight else { return }
        inFlight = true
        let spotifyOn = Self.isRunning(Self.spotifyID)
        let musicOn = Self.isRunning(Self.musicID)
        let previous = track?.source

        queue.async {
            var found: [Track] = []
            if spotifyOn, let t = Self.parse(Self.run(Self.spotifyScript)?.stringValue, source: .spotify) {
                found.append(t)
            }
            if musicOn, let t = Self.parse(Self.run(Self.musicScript)?.stringValue, source: .music) {
                found.append(t)
            }
            let pick = found.first(where: \.isPlaying)
                ?? found.first(where: { $0.source == previous })
                ?? found.first
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.apply(pick) }
            }
        }
    }

    private func apply(_ new: Track?) {
        inFlight = false
        // A poll that started before a seek would report the old position.
        if let lastSeek, Date().timeIntervalSince(lastSeek) < 1.2 { return }
        let old = track
        if new != track { track = new }
        // Take the player's volume, unless you've just turned the knob.
        if let v = new?.volume, lastVolumeChange.map({ Date().timeIntervalSince($0) > 2 }) ?? true { volume = v }
        updatedAt = Date()
        // Log a song in the history once you've heard at least 15 seconds of it.
        if let old, old.artworkKey != new?.artworkKey, old.position >= 15 {
            onSongEnded?(old, artworkOwner == old.artworkKey ? artwork : nil)
        }
        guard let new else {
            artworkKey = nil
            artwork = nil
            return
        }
        guard new.artworkKey != artworkKey else { return }
        artworkKey = new.artworkKey
        loadArtwork(for: new)
    }

    private func loadArtwork(for t: Track) {
        let key = t.artworkKey
        switch t.source {
        case .spotify:
            guard let s = t.artworkURL, let url = URL(string: s) else { artwork = nil; return }
            URLSession.shared.dataTask(with: url) { data, _, _ in
                let image = data.flatMap(NSImage.init(data:))
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if self.artworkKey == key { self.artwork = image; self.artworkOwner = key }
                    }
                }
            }.resume()
        case .music:
            queue.async {
                let data = Self.run(Self.musicArtworkScript)?.data
                let image = data.flatMap(NSImage.init(data:))
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if self.artworkKey == key { self.artwork = image; self.artworkOwner = key }
                    }
                }
            }
        }
    }

    // MARK: - AppleScript

    nonisolated private static func isRunning(_ id: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
    }

    nonisolated private static func run(_ source: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        return error == nil ? result : nil
    }

    nonisolated private static func parse(_ text: String?, source: PlayerSource) -> Track? {
        guard let text else { return nil }
        let f = text.components(separatedBy: "\n")
        guard f.count >= 6, f[0] != "stopped", !f[1].isEmpty else { return nil }
        func num(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        return Track(
            title: f[1], artist: f[2], album: f[3],
            position: num(f[4]), duration: num(f[5]),
            isPlaying: f[0] == "playing",
            artworkURL: f.count > 6 && !f[6].isEmpty ? f[6] : nil,
            source: source,
            trackID: f.count > 7 && !f[7].isEmpty ? f[7] : nil,
            volume: f.count > 8 ? Double(f[8]) : nil
        )
    }

    nonisolated private static let spotifyScript = """
    tell application "Spotify"
        try
            set t to current track
            return (player state as string) & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (album of t) & linefeed & (player position as string) & linefeed & (((duration of t) / 1000) as string) & linefeed & (artwork url of t) & linefeed & (id of t) & linefeed & (sound volume as string)
        on error
            return "stopped"
        end try
    end tell
    """

    nonisolated private static let musicScript = """
    tell application "Music"
        try
            set t to current track
            return (player state as string) & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (album of t) & linefeed & (player position as string) & linefeed & ((duration of t) as string) & linefeed & "" & linefeed & (persistent ID of t) & linefeed & (sound volume as string)
        on error
            return "stopped"
        end try
    end tell
    """

    nonisolated private static let musicArtworkScript = """
    tell application "Music"
        try
            return raw data of artwork 1 of current track
        end try
    end tell
    """
}
