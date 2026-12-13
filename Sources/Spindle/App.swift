import AppKit
import Combine
import ServiceManagement
import SwiftUI

enum SceneStyle: String, CaseIterable, Identifiable {
    case desk = "Desk"
    case topDown = "Top Down"
    var id: String { rawValue }
}

final class Settings: ObservableObject {
    @Published var background: BackgroundStyle {
        didSet { UserDefaults.standard.set(background.rawValue, forKey: "background") }
    }
    @Published var deck: DeckFinish {
        didSet { UserDefaults.standard.set(deck.rawValue, forKey: "deck") }
    }
    @Published var lamp: LampStyle {
        didSet { UserDefaults.standard.set(lamp.rawValue, forKey: "lamp") }
    }
    /// Where the lamp's base stands, as fractions of the screen.
    @Published var lampX: Double
    @Published var lampY: Double
    @Published var lampScale: Double
    static let lampSizes: [(name: String, scale: Double)] = [
        ("Tiny", 0.45), ("Small", 0.65), ("Medium", 0.82), ("Normal", 1), ("Large", 1.25),
    ]
    static func clampLampScale(_ s: Double) -> Double { min(max(s, 0.3), 1.6) }
    static let lampHome = (x: 0.87, y: 0.617)

    @Published var coverMode: CoverMode {
        didSet { UserDefaults.standard.set(coverMode.rawValue, forKey: "coverMode") }
    }
    /// Where the album cover meets the desk, as fractions of the screen.
    @Published var coverX: Double
    @Published var coverY: Double
    static let coverHome = (x: 0.17, y: 0.76)

    func saveCover() {
        UserDefaults.standard.set(coverX, forKey: "coverX")
        UserDefaults.standard.set(coverY, forKey: "coverY")
    }

    func resetCover() {
        coverX = Self.coverHome.x
        coverY = Self.coverHome.y
        saveCover()
    }

    /// Where the history pile sits, as fractions of the screen.
    @Published var pileX: Double
    @Published var pileY: Double
    static let pileHome = (x: 0.83, y: 0.84)

    func savePile() {
        UserDefaults.standard.set(pileX, forKey: "pileX")
        UserDefaults.standard.set(pileY, forKey: "pileY")
    }

    func resetPile() {
        pileX = Self.pileHome.x
        pileY = Self.pileHome.y
        savePile()
    }

    func saveLamp() {
        UserDefaults.standard.set(lampX, forKey: "lampX")
        UserDefaults.standard.set(lampY, forKey: "lampY")
        UserDefaults.standard.set(lampScale, forKey: "lampScale")
    }

    func resetLamp() {
        lampX = Self.lampHome.x
        lampY = Self.lampHome.y
        lampScale = 1
        saveLamp()
    }
    @Published var deskWood: DeskWood {
        didSet { UserDefaults.standard.set(deskWood.rawValue, forKey: "deskWood") }
    }
    @Published private(set) var customImage: NSImage?
    var customImagePath: String? {
        didSet {
            UserDefaults.standard.set(customImagePath, forKey: "customImagePath")
            customImage = customImagePath.flatMap(NSImage.init(contentsOfFile:))
        }
    }

    /// Ask for a picture and use it as the background.
    func chooseCustomImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = "Choose a picture for Spindle's background"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        customImagePath = url.path
        background = .custom
    }
    @Published var scene: SceneStyle {
        didSet { UserDefaults.standard.set(scene.rawValue, forKey: "scene") }
    }
    @Published var showLyrics: Bool {
        didSet { UserDefaults.standard.set(showLyrics, forKey: "showLyrics") }
    }
    init() {
        showLyrics = UserDefaults.standard.object(forKey: "showLyrics") as? Bool ?? true
        let d = UserDefaults.standard
        let hadRoom = d.object(forKey: "showBackground") as? Bool ?? true   // older setting
        background = BackgroundStyle(rawValue: d.string(forKey: "background") ?? "") ?? (hadRoom ? .evening : .wallpaper)
        deck = DeckFinish(rawValue: d.string(forKey: "deck") ?? "") ?? .walnut
        deskWood = DeskWood(rawValue: d.string(forKey: "deskWood") ?? "") ?? .match
        lamp = LampStyle(rawValue: d.string(forKey: "lamp") ?? "") ?? .orange
        lampX = d.object(forKey: "lampX") as? Double ?? Self.lampHome.x
        lampY = d.object(forKey: "lampY") as? Double ?? Self.lampHome.y
        lampScale = d.object(forKey: "lampScale") as? Double ?? 1
        coverMode = CoverMode(rawValue: d.string(forKey: "coverMode") ?? "") ?? .floating
        coverX = d.object(forKey: "coverX") as? Double ?? Self.coverHome.x
        coverY = d.object(forKey: "coverY") as? Double ?? Self.coverHome.y
        pileX = d.object(forKey: "pileX") as? Double ?? Self.pileHome.x
        pileY = d.object(forKey: "pileY") as? Double ?? Self.pileHome.y
        customImagePath = d.string(forKey: "customImagePath")
        customImage = customImagePath.flatMap(NSImage.init(contentsOfFile:))
        scene = SceneStyle(rawValue: UserDefaults.standard.string(forKey: "scene") ?? "") ?? .desk
        if background == .custom, customImage == nil { background = .evening }
    }
}

@main
struct SpindleApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("Spindle", systemImage: "record.circle") {
            MenuContent(player: delegate.player, settings: delegate.settings, lyrics: delegate.lyrics,
                        history: delegate.history, wall: delegate.wall)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let player = NowPlaying()
    let settings = Settings()
    let lyrics = Lyrics()
    let scrub = ScrubState()
    let history = History()
    let wall = WallStore()
    private var windows: [NSWindow] = []
    private var bag: Set<AnyCancellable> = []

    private func scene(hit: Bool, visibility: WindowVisibility = WindowVisibility()) -> TurntableScene {
        TurntableScene(player: player, settings: settings, visibility: visibility,
                       lyrics: lyrics, scrub: scrub, history: history, wall: wall, hitLayer: hit)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        // `Spindle --clicktest x,y x,y …` clicks those points (1600×1000 scene, top-left origin)
        // in the click layer and prints what happened. `x,y>x,y` drags.
        if let i = args.firstIndex(of: "--clicktest") {
            runClickTest(Array(args[(i + 1)...]))
            return
        }
        // `Spindle --snapshot out.png` renders the scene to a file and quits (for previews).
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            settings.scene = args.contains("--topdown") ? .topDown : .desk
            if let b = args.firstIndex(of: "--bg"), let s = BackgroundStyle.named(args[b + 1]) { settings.background = s }
            if let b = args.firstIndex(of: "--deck"), let s = DeckFinish.named(args[b + 1]) { settings.deck = s }
            if let b = args.firstIndex(of: "--desk"), let s = DeskWood.named(args[b + 1]) { settings.deskWood = s }
            if let b = args.firstIndex(of: "--lamp"), let s = LampStyle.named(args[b + 1]) { settings.lamp = s }
            if let b = args.firstIndex(of: "--lampat") {
                let c = args[b + 1].split(separator: ",").compactMap { Double($0) }
                settings.lampX = c[0]; settings.lampY = c[1]
                if c.count > 2 { settings.lampScale = c[2] }
            }
            if let b = args.firstIndex(of: "--cover"), let m = CoverMode.named(args[b + 1]) { settings.coverMode = m }
            if let b = args.firstIndex(of: "--coverat") {
                let c = args[b + 1].split(separator: ",").compactMap { Double($0) }
                settings.coverX = c[0]; settings.coverY = c[1]
            }
            if let b = args.firstIndex(of: "--pileat") {
                let c = args[b + 1].split(separator: ",").compactMap { Double($0) }
                settings.pileX = c[0]; settings.pileY = c[1]
            }
            if let b = args.firstIndex(of: "--volume"), let v = Double(args[b + 1]) { player.setDemoVolume(v) }
            if args.contains("--paused") { player.showDemo(art: Self.demoArt()); player.pauseDemo() }
            if args.contains("--demo") { player.showDemo(art: Self.demoArt()); lyrics.showDemo(); history.showDemo() }
            if args.contains("--scrub") { scrub.isScrubbing = true; scrub.previewPosition = 150; scrub.offset = 120 }
            if let b = args.firstIndex(of: "--wall") {
                wall.clear()
                for entry in args[b + 1].split(separator: ";") {
                    let parts = entry.split(separator: "|").map(String.init)
                    wall.add(parts.count == 2 ? .album(title: parts[0], artist: parts[1]) : .artist(parts[0]))
                }
            }
            let out = args[i + 1], hit = args.contains("--hit")
            Task { @MainActor in
                await wall.preload()
                let view = scene(hit: hit)
                    .onPreferenceChange(RecordGeometryKey.self) { g in
                        if let g { print("record center \(g.center) squash \(g.squash)") }
                    }
                    .frame(width: 1600, height: 1000)
                let renderer = ImageRenderer(content: view)
                if let cg = renderer.cgImage,
                   let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: out))
                }
                exit(0)
            }
            return
        }
        NSApp.setActivationPolicy(.accessory)
        player.onSongEnded = { [weak self] track, art in self?.history.add(track, artwork: art) }
        player.start()
        player.$track.combineLatest(settings.$showLyrics)
            .sink { [weak self] track, on in self?.lyrics.update(for: track, enabled: on) }
            .store(in: &bag)
        buildWindows()
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.buildWindows() }
        }
    }

    private func runClickTest(_ steps: [String]) {
        player.dryRun = true
        player.showDemo(art: Self.demoArt())
        history.showDemo()
        settings.scene = CommandLine.arguments.contains("--topdown") ? .topDown : .desk
        let panel = RecordClickPanel(frame: NSRect(x: 0, y: 0, width: 1600, height: 1000), content: scene(hit: true))
        panel.alphaValue = 0
        var t = 0.8
        for step in steps where !step.hasPrefix("--") {
            let pts = step.split(separator: ">").map { p -> NSPoint in
                let c = p.split(separator: ",").compactMap { Double($0) }
                return NSPoint(x: c[0], y: 1000 - c[1])
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                print("— \(step)")
                func send(_ type: NSEvent.EventType, _ p: NSPoint) {
                    if let e = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: panel.windowNumber, context: nil, eventNumber: 0,
                                                  clickCount: 1, pressure: 1) { panel.sendEvent(e) }
                }
                send(.leftMouseDown, pts[0])
                if pts.count > 1 {
                    for k in 1...10 {
                        let f = Double(k) / 10
                        send(.leftMouseDragged, NSPoint(x: pts[0].x + (pts[1].x - pts[0].x) * f,
                                                         y: pts[0].y + (pts[1].y - pts[0].y) * f))
                    }
                    print("scrubbing: \(self.scrub.isScrubbing) preview \(Int(self.scrub.previewPosition))s")
                }
                send(.leftMouseUp, pts.last!)
            }
            t += 0.6
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + t + 0.5) {
            print("final position \(Int(self.player.currentPosition(at: Date())))s")
            print("cover at (\(Int(self.settings.coverX * 1600)), \(Int(self.settings.coverY * 1000)))")
            print("pile at (\(Int(self.settings.pileX * 1600)), \(Int(self.settings.pileY * 1000)))")
            print("lamp at (\(Int(self.settings.lampX * 1600)), \(Int(self.settings.lampY * 1000)))")
            for w in self.wall.items { print("wall: \(w.label) at (\(Int(w.x * 1600)), \(Int(w.y * 1000)))") }
            exit(0)
        }
    }


    /// A made-up album cover for previews.
    private static func demoArt() -> NSImage {
        NSImage(size: NSSize(width: 600, height: 600), flipped: false) { r in
            NSGradient(colors: [NSColor(red: 0.15, green: 0.1, blue: 0.35, alpha: 1),
                                NSColor(red: 0.85, green: 0.35, blue: 0.4, alpha: 1)])?.draw(in: r, angle: 60)
            NSColor(red: 1, green: 0.85, blue: 0.5, alpha: 0.9).setFill()
            NSBezierPath(ovalIn: NSRect(x: 330, y: 330, width: 160, height: 160)).fill()
            return true
        }
    }

    private func buildWindows() {
        windows.forEach { $0.close() }
        windows = NSScreen.screens.flatMap { screen -> [NSWindow] in
            let visibility = WindowVisibility()
            return [DesktopWindow(screen: screen, visibility: visibility,
                                  content: scene(hit: false, visibility: visibility)),
                    RecordClickPanel(screen: screen, content: scene(hit: true))]
        }
    }
}

/// A borderless window that sits at desktop level: under your app windows and desktop icons.
@MainActor
final class DesktopWindow: NSWindow {
    private let visibility: WindowVisibility

    init(screen: NSScreen, visibility: WindowVisibility, content: TurntableScene) {
        self.visibility = visibility
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        contentView = NSHostingView(rootView: content)
        setFrame(screen.frame, display: true)
        orderFront(nil)

        // Stop animating while the desktop is fully covered, to save battery.
        NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: self, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.visibility.isVisible = self.occlusionState.contains(.visible)
            }
        }
    }
}

/// An invisible window just above the desktop icons. Only the record is drawn in it
/// (almost transparent), so macOS sends clicks on the record here and all others pass through.
@MainActor
final class RecordClickPanel: NSPanel {
    convenience init(screen: NSScreen, content: TurntableScene) {
        self.init(frame: screen.frame, content: content)
    }

    init(frame: NSRect, content: TurntableScene) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        contentView = FirstClickHostingView(rootView: content)
        setFrame(frame, display: true)
        orderFront(nil)
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Reacts to the very first click without needing Spindle to be the active app.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
private func chooseWallPictureFile() -> String? {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.message = "Choose a picture to hang on the wall"
    NSApp.activate(ignoringOtherApps: true)
    return panel.runModal() == .OK ? panel.url?.path : nil
}

struct MenuContent: View {
    @ObservedObject var player: NowPlaying
    @ObservedObject var settings: Settings
    @ObservedObject var lyrics: Lyrics
    @ObservedObject var history: History
    @ObservedObject var wall: WallStore
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        if let t = player.track {
            Text("\(t.isPlaying ? "▶︎" : "❚❚")  \(t.title) — \(t.artist)")
            Text("via \(t.source.rawValue)")
        } else {
            Text("Nothing playing")
        }
        Divider()
        Picker("Scene", selection: $settings.scene) {
            ForEach(SceneStyle.allCases) { Text($0.rawValue).tag($0) }
        }
        Menu("Recently Played") {
            if history.entries.isEmpty {
                Text("Nothing yet")
            } else {
                ForEach(history.entries.prefix(40)) { e in
                    Text("\(e.title) — \(e.artist)   \(e.playedAt.formatted(.relative(presentation: .named)))")
                }
                Divider()
                Button("Clear History") { history.clear() }
            }
        }
        Toggle("Show Lyrics", isOn: $settings.showLyrics)
        if settings.showLyrics, player.track != nil, lyrics.status == .notFound {
            Text("No synced lyrics for this song")
        }
        Picker("Background", selection: $settings.background) {
            ForEach(BackgroundStyle.allCases.filter { $0 != .custom || settings.customImage != nil }) {
                Text($0.rawValue).tag($0)
            }
        }
        Button("Choose Background Image…") { settings.chooseCustomImage() }
        Picker("Turntable", selection: $settings.deck) {
            ForEach(DeckFinish.allCases) { Text($0.rawValue).tag($0) }
        }
        Picker("Lamp", selection: $settings.lamp) {
            ForEach(LampStyle.allCases) { Text($0.rawValue).tag($0) }
        }
        Menu("Lamp Size") {
            ForEach(Settings.lampSizes, id: \.name) { size in
                Button {
                    settings.lampScale = size.scale
                    settings.saveLamp()
                } label: {
                    Text(abs(settings.lampScale - size.scale) < 0.01 ? "✓ \(size.name)" : "    \(size.name)")
                }
            }
            Divider()
            Button("Smaller") { settings.lampScale = Settings.clampLampScale(settings.lampScale / 1.15); settings.saveLamp() }
            Button("Bigger") { settings.lampScale = Settings.clampLampScale(settings.lampScale * 1.15); settings.saveLamp() }
            Text("Or hold ⌥ Option and drag the lamp up or down")
        }
        Button("Put the Lamp Back") { settings.resetLamp() }
        Button("Put the History Pile Back") { settings.resetPile() }
        Picker("Album Cover", selection: $settings.coverMode) {
            ForEach(CoverMode.allCases) { Text($0.rawValue).tag($0) }
        }
        Button("Put the Album Cover Back") { settings.resetCover() }
        Picker("Desk", selection: $settings.deskWood) {
            ForEach(DeskWood.allCases) { Text($0.rawValue).tag($0) }
        }
        Menu("Wall") {
            Menu("Hang an Album Cover") {
                ForEach(CoverArt.curated, id: \.title) { a in
                    Button("\(a.title) — \(a.artist)") { wall.add(.album(title: a.title, artist: a.artist)) }
                }
                Divider()
                Button("Search for Any Album…") { searchAlbum() }
            }
            Menu("Hang a Band Poster") {
                ForEach(PosterArtist.all) { a in
                    Button(a.name.capitalized) { wall.add(.artist(a.id)) }
                }
            }
            Button("Hang My Own Picture…") { chooseWallPicture() }
            Divider()
            Menu("Take Down") {
                ForEach(wall.items.reversed()) { item in
                    Button(item.label) { wall.remove(item.id) }
                }
                if !wall.items.isEmpty {
                    Divider()
                    Button("Clear the Wall") { wall.clear() }
                }
            }
            .disabled(wall.items.isEmpty)
            Text("Drag posters on the wall to move them")
        }
        Toggle("Launch at Login", isOn: $launchAtLogin)
            .onChange(of: launchAtLogin) { _, on in
                do {
                    if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                } catch {
                    launchAtLogin = SMAppService.mainApp.status == .enabled
                }
            }
        Divider()
        Button("Quit Spindle") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

extension MenuContent {
    func chooseWallPicture() {
        if let path = chooseWallPictureFile() { wall.add(.image(path: path)) }
    }

    /// Ask for an album name, then hang the best match's cover.
    func searchAlbum() {
        let alert = NSAlert()
        alert.messageText = "Hang an album cover"
        alert.informativeText = "Type an album and artist, for example: Rumours Fleetwood Mac"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        alert.accessoryView = field
        alert.addButton(withTitle: "Hang It")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        Task { @MainActor in
            if await !wall.addSearch(text) {
                let none = NSAlert()
                none.messageText = "Couldn't find “\(text)”"
                none.informativeText = "Try the album title together with the artist's name."
                none.runModal()
            }
        }
    }
}
