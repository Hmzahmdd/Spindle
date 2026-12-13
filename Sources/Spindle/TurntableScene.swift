import SwiftUI

/// Keeps the record's angle across pauses. 33⅓ rpm = 200° per second.
final class SpinClock {
    private var base: Double = 0
    private var since: Date?
    private let degreesPerSecond = 200.0

    func angle(at date: Date) -> Double {
        guard let since else { return base }
        return base + date.timeIntervalSince(since) * degreesPerSecond
    }

    func set(playing: Bool) {
        let now = Date()
        if playing, since == nil {
            since = now
        } else if !playing, since != nil {
            base = angle(at: now).truncatingRemainder(dividingBy: 360)
            since = nil
        }
    }
}

final class WindowVisibility: ObservableObject {
    @Published var isVisible = true
}

/// Shared while you drag the record. `offset` keeps the record where you left it.
@MainActor
final class ScrubState: ObservableObject {
    @Published var isScrubbing = false
    @Published var offset: Double = 0          // degrees added to the record's spin
    @Published var previewPosition: Double = 0 // where the song will jump to
}

/// The record's centre in scene coordinates, and how squashed it looks (1 = round).
struct RecordGeometry: Equatable {
    var center: CGPoint
    var squash: CGFloat
    var radius: CGFloat   // horizontal radius on screen
}

struct RecordGeometryKey: PreferenceKey {
    static let defaultValue: RecordGeometry? = nil
    static func reduce(value: inout RecordGeometry?, nextValue: () -> RecordGeometry?) {
        value = nextValue() ?? value
    }
}

private struct HitLayerKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// True in the invisible click layer that sits over the desktop icons.
    var hitLayer: Bool {
        get { self[HitLayerKey.self] }
        set { self[HitLayerKey.self] = newValue }
    }
}

private struct VisualOnly: ViewModifier {
    @Environment(\.hitLayer) private var hitLayer
    func body(content: Content) -> some View { content.opacity(hitLayer ? 0 : 1) }
}

extension View {
    /// Drawn in the visible scene, invisible (but still laid out) in the click layer.
    func visualOnly() -> some View { modifier(VisualOnly()) }
}

struct TurntableScene: View {
    @ObservedObject var player: NowPlaying
    @ObservedObject var settings: Settings
    @ObservedObject var visibility: WindowVisibility
    @ObservedObject var lyrics: Lyrics
    @ObservedObject var scrub: ScrubState
    @ObservedObject var history: History
    @ObservedObject var wall: WallStore
    var hitLayer = false

    @State private var clock = SpinClock()
    @State private var geometry: RecordGeometry?
    @State private var lastAngle: Double = 0
    @State private var dragDegrees: Double = 0
    @State private var startPosition: Double = 0

    /// One full turn of the record moves this many seconds through the song.
    private let secondsPerTurn = 30.0

    private var animate: Bool { visibility.isVisible && !hitLayer }

    var body: some View {
        GeometryReader { geo in
            let u = min(geo.size.width / 1.6, geo.size.height) * 0.55
            Group {
                if settings.scene == .desk {
                    DeskScene(player: player, lyrics: lyrics, scrub: scrub, history: history, background: settings.background, customImage: settings.customImage,
                              deskWood: settings.deskWood, lamp: settings.lamp, settings: settings, wall: wall,
                              showLyrics: settings.showLyrics, animate: animate, progress: progress,
                              clock: clock, size: geo.size)
                } else {
                    ZStack {
                        if let theme = settings.background.theme {
                            RoomBackground(size: geo.size, theme: theme).visualOnly()
                        } else if settings.background == .custom, let img = settings.customImage {
                            CustomBackdrop(image: img).frame(width: geo.size.width, height: geo.size.height).visualOnly()
                        }
                        VStack(spacing: u * 0.12) {
                            Turntable(u: u, art: player.artwork, playing: player.isPlaying,
                                      progress: progress, animate: animate, clock: clock,
                                      extraAngle: scrub.offset, scrubbing: scrub.isScrubbing,
                                      hasTrack: player.track != nil,
                                      onPrevious: player.previousTrack, onNext: player.nextTrack,
                                      onPlayPause: player.playPause,
                                      volume: player.volume, onVolume: player.setVolume)
                                .frame(width: u * 1.3, height: u)
                            NowPlayingText(player: player, lyrics: lyrics, scrub: scrub,
                                           showLyrics: settings.showLyrics, u: u, animate: animate)
                                .visualOnly()
                        }
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.5)
                    }
                }
            }
            .coordinateSpace(name: "scene")
            .onPreferenceChange(RecordGeometryKey.self) { geometry = $0 }
            .gesture(hitLayer ? scrubGesture : nil)
        }
        .environment(\.hitLayer, hitLayer)
        .environment(\.deckLook, settings.deck.look)
        .environment(\.ink, settings.background.ink)
        .onChange(of: player.isPlaying && !scrub.isScrubbing, initial: true) { _, spinning in
            clock.set(playing: spinning)
        }
    }

    private var progress: Double {
        guard let t = player.track, t.duration > 0 else { return 0 }
        let pos = scrub.isScrubbing ? scrub.previewPosition : t.position
        return min(max(pos / t.duration, 0), 1)
    }

    // MARK: Scrubbing

    private func angle(of p: CGPoint, _ g: RecordGeometry) -> Double {
        atan2(Double((p.y - g.center.y) / g.squash), Double(p.x - g.center.x)) * 180 / .pi
    }

    /// Drag around the record: clockwise goes forward, anticlockwise goes back.
    private var scrubGesture: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named("scene"))
            .onChanged { v in
                guard let t = player.track, let g = geometry else { return }
                if !scrub.isScrubbing {
                    let dx = (v.startLocation.x - g.center.x) / g.radius
                    let dy = (v.startLocation.y - g.center.y) / (g.radius * g.squash)
                    guard dx * dx + dy * dy <= 1 else { return }   // started on a button or a cover
                    scrub.isScrubbing = true
                    startPosition = player.currentPosition(at: Date())
                    scrub.previewPosition = startPosition
                    lastAngle = angle(of: v.startLocation, g)
                    dragDegrees = 0
                }
                let a = angle(of: v.location, g)
                var d = a - lastAngle
                if d > 180 { d -= 360 } else if d < -180 { d += 360 }
                lastAngle = a
                dragDegrees += d
                scrub.offset += d
                scrub.previewPosition = min(max(startPosition + dragDegrees / 360 * secondsPerTurn, 0),
                                            max(t.duration - 1, 0))
            }
            .onEnded { _ in
                guard scrub.isScrubbing else { return }
                player.seek(to: scrub.previewPosition)
                scrub.isScrubbing = false
            }
    }
}

/// Song title, artist, progress and (optionally) lyrics.
struct NowPlayingText: View {
    @ObservedObject var player: NowPlaying
    @ObservedObject var lyrics: Lyrics
    @ObservedObject var scrub: ScrubState
    let showLyrics: Bool
    let u: CGFloat
    let animate: Bool

    var body: some View {
        VStack(spacing: u * 0.07) {
            Caption(player: player, scrub: scrub, u: u, animate: animate)
            if showLyrics, player.track != nil, lyrics.status == .ready {
                LyricsView(player: player, lyrics: lyrics, scrub: scrub, u: u, animate: animate)
            }
        }
    }
}

// MARK: - Room

private struct RoomBackground: View {
    let size: CGSize
    let theme: RoomTheme
    var body: some View {
        ZStack {
            LinearGradient(colors: [theme.wallTop, theme.deskBottom],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [theme.glowEdge, .clear],
                           center: UnitPoint(x: 0.82, y: 0.18), startRadius: 0,
                           endRadius: max(size.width, size.height) * 0.7)
            RadialGradient(colors: [Color(red: 1, green: 0.75, blue: 0.45).opacity(0.10), .clear],
                           center: .center, startRadius: 0, endRadius: size.height * 0.6)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Turntable

struct Turntable: View {
    let u: CGFloat
    let art: NSImage?
    let playing: Bool
    let progress: Double
    let animate: Bool
    let clock: SpinClock
    var castsShadow = true
    var extraAngle: Double = 0
    var scrubbing = false
    var hasTrack = false
    var onPrevious: () -> Void = {}
    var onNext: () -> Void = {}
    var onPlayPause: () -> Void = {}
    var volume: Double = 50
    var onVolume: (Double) -> Void = { _ in }
    @Environment(\.hitLayer) private var hitLayer

    // Layout, in units of u (plinth is 1.3u × 1u).
    private var recordCenter: CGPoint { CGPoint(x: 0.546 * u, y: 0.5 * u) }
    private var recordRadius: CGFloat { 0.42 * u }
    private var pivot: CGPoint { CGPoint(x: 1.1 * u, y: 0.17 * u) }

    private var armAngle: Double { playing ? 38.7 + progress * 14 : 0 }

    var body: some View {
        ZStack {
            Plinth(u: u, castsShadow: castsShadow).visualOnly()

            // Platter side (makes the platter read as a thick disc)
            Circle()
                .fill(LinearGradient(colors: [Color(white: 0.35), Color(white: 0.12)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: recordRadius * 2.1, height: recordRadius * 2.1)
                .shadow(color: .black.opacity(0.6), radius: u * 0.025, y: u * 0.03)
                .position(x: recordCenter.x, y: recordCenter.y + u * 0.045)
                .visualOnly()

            // Platter
            Circle()
                .fill(AngularGradient(colors: [Color(white: 0.55), Color(white: 0.3), Color(white: 0.6),
                                               Color(white: 0.28), Color(white: 0.55)], center: .center))
                .frame(width: recordRadius * 2.1, height: recordRadius * 2.1)
                .shadow(color: .black.opacity(0.5), radius: u * 0.02, y: u * 0.01)
                .position(recordCenter)
                .visualOnly()

            // Record edge
            Circle().fill(Color(white: 0.02))
                .frame(width: recordRadius * 2, height: recordRadius * 2)
                .position(x: recordCenter.x, y: recordCenter.y + u * 0.012)
                .visualOnly()

            // Record (spins; you can also drag it)
            if !hitLayer {
                TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !(playing && animate && !scrubbing))) { ctx in
                    Record(art: art)
                        .rotationEffect(.degrees(clock.angle(at: ctx.date) + extraAngle))
                }
                .frame(width: recordRadius * 2, height: recordRadius * 2)
                .position(recordCenter)
            } else if hasTrack {
                // Almost-transparent disc: enough for macOS to send clicks here and nowhere else.
                Circle()
                    .fill(Color.black.opacity(0.02))
                    .frame(width: recordRadius * 2, height: recordRadius * 2)
                    .background(GeometryReader { g in
                        let f = g.frame(in: .named("scene"))
                        Color.clear.preference(key: RecordGeometryKey.self,
                                               value: RecordGeometry(center: CGPoint(x: f.midX, y: f.midY), squash: 1,
                                                                      radius: f.width / 2))
                    })
                    .position(recordCenter)
            }

            // Light on the vinyl (fixed, does not spin)
            Circle()
                .fill(AngularGradient(colors: [.clear, .white.opacity(0.10), .clear, .clear,
                                               .white.opacity(0.07), .clear, .clear], center: .center,
                                      angle: .degrees(-30)))
                .mask(Circle().stroke(lineWidth: recordRadius * 0.6))
                .frame(width: recordRadius * 1.6, height: recordRadius * 1.6)
                .blendMode(.screen)
                .allowsHitTesting(false)
                .position(recordCenter)
                .visualOnly()

            // Play / pause knob
            if hasTrack || !hitLayer {
                PlayPauseKnob(u: u, playing: playing, action: onPlayPause)
                    .position(x: 0.1 * u, y: 0.89 * u)
            }
            Circle()
                .fill(playing ? Color(red: 1, green: 0.62, blue: 0.25) : Color(white: 0.25))
                .shadow(color: playing ? Color.orange.opacity(0.9) : .clear, radius: u * 0.015)
                .frame(width: u * 0.018, height: u * 0.018)
                .position(x: 0.18 * u, y: 0.9 * u)
                .animation(.easeInOut(duration: 0.4), value: playing)
                .visualOnly()

            // Volume
            if hasTrack || !hitLayer {
                VolumeKnob(u: u, volume: volume, onChange: onVolume)
                    .position(x: 1.13 * u, y: 0.665 * u)
            }

            // Previous / next
            if hasTrack || !hitLayer {
                HStack(spacing: u * 0.035) {
                    DeckButton(symbol: "backward.end.fill", u: u, action: onPrevious)
                    DeckButton(symbol: "forward.end.fill", u: u, action: onNext)
                }
                .position(x: 1.13 * u, y: 0.86 * u)
            }

            // Tonearm base: a short cylinder
            Circle()
                .fill(Color(white: 0.18))
                .frame(width: u * 0.13, height: u * 0.13)
                .position(x: pivot.x, y: pivot.y + u * 0.04)
                .shadow(color: .black.opacity(0.6), radius: u * 0.02, y: u * 0.02)
                .visualOnly()
            Circle()
                .fill(RadialGradient(colors: [Color(white: 0.75), Color(white: 0.3)], center: .topLeading,
                                     startRadius: 0, endRadius: u * 0.08))
                .frame(width: u * 0.13, height: u * 0.13)
                .shadow(color: .black.opacity(0.5), radius: u * 0.01, y: u * 0.006)
                .position(pivot)
                .visualOnly()

            Tonearm(u: u, pivot: pivot)
                .rotationEffect(.degrees(armAngle),
                                anchor: UnitPoint(x: pivot.x / (1.3 * u), y: pivot.y / u))
                .animation(.easeInOut(duration: scrubbing ? 0.15 : 1.4), value: armAngle)
                .visualOnly()
        }
        .frame(width: 1.3 * u, height: u)
    }
}

/// The round knob at the front left: shows ▶ when paused, ❚❚ while playing.
private struct PlayPauseKnob: View {
    let u: CGFloat
    let playing: Bool
    let action: () -> Void
    @Environment(\.hitLayer) private var hitLayer

    var body: some View {
        let d = u * 0.095
        if hitLayer {
            Circle().fill(Color.black.opacity(0.02))
                .frame(width: d * 1.3, height: d * 1.3)
                .contentShape(Circle())
                .onTapGesture(perform: action)
        } else {
            ZStack {
                // Side of the knob
                Circle().fill(Color(white: 0.12))
                    .offset(y: u * 0.016)
                    .shadow(color: .black.opacity(0.6), radius: u * 0.014, y: u * 0.018)
                // Knurled top
                Circle().fill(AngularGradient(colors: [Color(white: 0.75), Color(white: 0.4), Color(white: 0.8),
                                                       Color(white: 0.35), Color(white: 0.75)], center: .center))
                Circle().fill(RadialGradient(colors: [Color(white: 0.85), Color(white: 0.55)], center: .topLeading,
                                             startRadius: 0, endRadius: d))
                    .padding(d * 0.1)
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .font(.system(size: d * 0.32, weight: .bold))
                    .foregroundStyle(Color(white: 0.18))
                    .offset(x: playing ? 0 : d * 0.03)
            }
            .frame(width: d, height: d)
        }
    }
}

/// Volume dial: drag up (or right) to turn it up, down (or left) to turn it down.
private struct VolumeKnob: View {
    let u: CGFloat
    let volume: Double
    let onChange: (Double) -> Void
    @Environment(\.hitLayer) private var hitLayer
    @State private var startVolume: Double?

    private static let sweep = 270.0   // degrees from 0 to 100

    var body: some View {
        let d = u * 0.1
        if hitLayer {
            Circle().fill(Color.black.opacity(0.02))
                .frame(width: d * 1.6, height: d * 1.6)
                .contentShape(Circle())
                .gesture(
                    // Measured on screen, so the tilted deck doesn't change how far you drag.
                    DragGesture(minimumDistance: 0, coordinateSpace: .named("scene"))
                        .onChanged { v in
                            let start = startVolume ?? volume
                            if startVolume == nil { startVolume = start }
                            // About 200 points of travel covers the whole range.
                            onChange(start + (v.translation.width - v.translation.height) * 0.5)
                        }
                        .onEnded { _ in startVolume = nil }
                )
        } else {
            let angle = -Self.sweep / 2 + volume / 100 * Self.sweep
            ZStack {
                // Level marks around the dial; lit up to the current volume
                ForEach(0..<11) { i in
                    Capsule()
                        .fill(Double(i) * 10 <= volume + 0.5
                              ? Color(red: 1, green: 0.66, blue: 0.3)
                              : Color(white: 0.45).opacity(0.6))
                        .frame(width: d * 0.05, height: d * 0.13)
                        .offset(y: -d * 0.7)
                        .rotationEffect(.degrees(-Self.sweep / 2 + Double(i) * Self.sweep / 10))
                }
                // Side of the knob
                Circle().fill(Color(white: 0.1))
                    .frame(width: d, height: d)
                    .offset(y: u * 0.018)
                    .shadow(color: .black.opacity(0.6), radius: u * 0.015, y: u * 0.02)
                // Knurled top
                Circle().fill(AngularGradient(colors: [Color(white: 0.3), Color(white: 0.12), Color(white: 0.35),
                                                       Color(white: 0.1), Color(white: 0.3)], center: .center))
                    .frame(width: d, height: d)
                Circle().fill(RadialGradient(colors: [Color(white: 0.32), Color(white: 0.14)], center: .topLeading,
                                             startRadius: 0, endRadius: d))
                    .frame(width: d * 0.78, height: d * 0.78)
                // Pointer
                Capsule().fill(Color(white: 0.92))
                    .frame(width: d * 0.07, height: d * 0.26)
                    .offset(y: -d * 0.24)
                    .rotationEffect(.degrees(angle))
            }
            .frame(width: d * 1.6, height: d * 1.6)
            .animation(.easeOut(duration: 0.12), value: volume)
        }
    }
}

/// A small raised metal key on the deck.
private struct DeckButton: View {
    let symbol: String
    let u: CGFloat
    let action: () -> Void
    @Environment(\.hitLayer) private var hitLayer

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: u * 0.014, style: .continuous)
        if hitLayer {
            // Invisible click target, a little larger than the key.
            shape.fill(Color.black.opacity(0.02))
                .frame(width: u * 0.12, height: u * 0.09)
                .contentShape(shape)
                .onTapGesture(perform: action)
        } else {
            ZStack {
                // Side of the key
                shape.fill(Color(white: 0.16))
                    .offset(y: u * 0.014)
                    .shadow(color: .black.opacity(0.55), radius: u * 0.012, y: u * 0.015)
                // Top of the key
                shape.fill(LinearGradient(colors: [Color(white: 0.82), Color(white: 0.55)],
                                          startPoint: .top, endPoint: .bottom))
                    .overlay(shape.strokeBorder(.white.opacity(0.5), lineWidth: 0.8))
                Image(systemName: symbol)
                    .font(.system(size: u * 0.03, weight: .bold))
                    .foregroundStyle(Color(white: 0.2))
            }
            .frame(width: u * 0.1, height: u * 0.07)
        }
    }
}

private struct Plinth: View {
    let u: CGFloat
    var castsShadow = true
    @Environment(\.deckLook) private var look
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: u * 0.035, style: .continuous)
        let grain = look.grain, strength = look.grainStrength
        shape
            .fill(LinearGradient(colors: look.top, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(
                Canvas { ctx, size in
                    // Faint wood grain, same every time.
                    var seed: UInt64 = 7
                    func rnd() -> CGFloat {
                        seed = seed &* 6364136223846793005 &+ 1442695040888963407
                        return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
                    }
                    for _ in 0..<70 {
                        let y = rnd() * size.height
                        let amp = rnd() * size.height * 0.01
                        var p = Path()
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addCurve(to: CGPoint(x: size.width, y: y + amp),
                                   control1: CGPoint(x: size.width * 0.33, y: y - amp * 2),
                                   control2: CGPoint(x: size.width * 0.66, y: y + amp * 3))
                        ctx.stroke(p, with: .color(grain.opacity((0.04 + rnd() * 0.06) * strength)), lineWidth: 0.5 + rnd() * 1.5)
                    }
                }
                .clipShape(shape)
            )
            // Glossy lacquer
            .overlay(LinearGradient(colors: [.white.opacity(0.10), .clear, .clear, .white.opacity(0.05)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing)
                .clipShape(shape))
            // Bevelled edge: light along the back, dark along the front
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.3), .white.opacity(0.05),
                                                                .black.opacity(0.35)],
                                                       startPoint: .top, endPoint: .bottom),
                                        lineWidth: u * 0.012))
            .shadow(color: .black.opacity(castsShadow ? 0.65 : 0), radius: u * 0.07, y: u * 0.05)
    }
}

private struct Record: View {
    let art: NSImage?
    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width, g.size.height)
            ZStack {
                Circle().fill(Color(white: 0.05))
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    let rMax = size.width / 2 * 0.97
                    var r = size.width / 2 * 0.37
                    var i = 0
                    while r < rMax {
                        let path = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
                        ctx.stroke(path, with: .color(.white.opacity(i % 6 == 0 ? 0.07 : 0.03)), lineWidth: 0.6)
                        r += size.width * 0.004
                        i += 1
                    }
                    for f in [0.52, 0.66, 0.8] {
                        let rr = size.width / 2 * f
                        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: 2 * rr, height: 2 * rr)),
                                   with: .color(.black), lineWidth: 2)
                    }
                }
                RecordLabel(art: art).frame(width: d * 0.35, height: d * 0.35)
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.9), Color(white: 0.4)], center: .topLeading,
                                         startRadius: 0, endRadius: d * 0.02))
                    .frame(width: d * 0.022, height: d * 0.022)
            }
            .frame(width: d, height: d)
        }
    }
}

private struct RecordLabel: View {
    let art: NSImage?
    var body: some View {
        if let art {
            Image(nsImage: art).resizable().scaledToFill().clipShape(Circle())
        } else {
            GeometryReader { g in
                ZStack {
                    Circle().fill(Color(red: 0.78, green: 0.36, blue: 0.18))
                    Text("SPINDLE")
                        .font(.system(size: g.size.width * 0.12, weight: .bold, design: .serif))
                        .tracking(2)
                        .foregroundStyle(.black.opacity(0.7))
                        .offset(y: -g.size.width * 0.22)
                    Text("33⅓")
                        .font(.system(size: g.size.width * 0.09, design: .serif))
                        .foregroundStyle(.black.opacity(0.6))
                        .offset(y: g.size.width * 0.24)
                }
            }
        }
    }
}

/// Drawn pointing straight down from the pivot; rotated into place by the parent.
private struct Tonearm: View {
    let u: CGFloat
    let pivot: CGPoint

    var body: some View {
        let length = 0.359 * u
        let needle = CGPoint(x: pivot.x, y: pivot.y + length)
        ZStack {
            // Arm tube with a slight S bend
            Path { p in
                p.move(to: CGPoint(x: pivot.x, y: pivot.y - 0.08 * u))
                p.addLine(to: pivot)
                p.addCurve(to: CGPoint(x: needle.x, y: needle.y - 0.06 * u),
                           control1: CGPoint(x: pivot.x + 0.03 * u, y: pivot.y + 0.12 * u),
                           control2: CGPoint(x: needle.x - 0.03 * u, y: needle.y - 0.16 * u))
            }
            .stroke(LinearGradient(colors: [Color(white: 0.92), Color(white: 0.55)],
                                   startPoint: .leading, endPoint: .trailing),
                    style: StrokeStyle(lineWidth: 0.014 * u, lineCap: .round))
            .shadow(color: .black.opacity(0.5), radius: 0.02 * u, x: 0.025 * u, y: 0.045 * u)

            // Counterweight
            RoundedRectangle(cornerRadius: 0.01 * u)
                .fill(LinearGradient(colors: [Color(white: 0.35), Color(white: 0.15)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 0.045 * u, height: 0.055 * u)
                .position(x: pivot.x, y: pivot.y - 0.08 * u)

            // Headshell
            RoundedRectangle(cornerRadius: 0.006 * u)
                .fill(Color(white: 0.12))
                .frame(width: 0.035 * u, height: 0.075 * u)
                .shadow(color: .black.opacity(0.5), radius: 0.01 * u, x: 0.01 * u, y: 0.015 * u)
                .position(x: needle.x, y: needle.y - 0.03 * u)

            Circle().fill(Color(white: 0.85))
                .frame(width: 0.03 * u, height: 0.03 * u)
                .position(pivot)
        }
        .frame(width: 1.3 * u, height: u)
    }
}

// MARK: - Caption

struct Caption: View {
    @ObservedObject var player: NowPlaying
    @ObservedObject var scrub: ScrubState
    @Environment(\.ink) private var ink
    let u: CGFloat
    let animate: Bool

    var body: some View {
        VStack(spacing: u * 0.025) {
            if let t = player.track {
                Text(t.title)
                    .font(.system(size: u * 0.075, design: .serif).italic())
                    .foregroundStyle(ink.opacity(0.92))
                Text("\(t.artist) · \(t.album)")
                    .font(.system(size: u * 0.032))
                    .foregroundStyle(ink.opacity(0.55))
                TimelineView(.periodic(from: .now, by: 1.0)) { ctx in
                    let pos = scrub.isScrubbing ? scrub.previewPosition
                        : animate ? player.currentPosition(at: ctx.date) : t.position
                    let frac = t.duration > 0 ? pos / t.duration : 0
                    HStack(spacing: u * 0.02) {
                        Text(Self.time(pos))
                        ZStack(alignment: .leading) {
                            Capsule().fill(ink.opacity(0.15))
                            Capsule().fill(ink.opacity(0.7)).frame(width: u * 0.6 * frac)
                        }
                        .frame(width: u * 0.6, height: 2)
                        Text(Self.time(t.duration))
                    }
                    .font(.system(size: u * 0.025).monospacedDigit())
                    .foregroundStyle(ink.opacity(0.45))
                }
                .padding(.top, u * 0.01)
            } else {
                Text("Put a record on.")
                    .font(.system(size: u * 0.06, design: .serif).italic())
                    .foregroundStyle(ink.opacity(0.6))
                Text("Play something in Spotify or Apple Music")
                    .font(.system(size: u * 0.028))
                    .foregroundStyle(ink.opacity(0.35))
            }
        }
        .lineLimit(1)
        .frame(width: u * 1.6)
        .shadow(color: ink == .white ? .black.opacity(0.5) : .white.opacity(0.35), radius: 6)
    }

    static func time(_ s: Double) -> String {
        let s = Int(max(s, 0))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
