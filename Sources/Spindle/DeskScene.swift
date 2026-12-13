import SwiftUI

/// A late-night desk: warm wall, wooden desktop, the turntable seen at an angle,
/// the album cover floating to the left, a glass lamp and a pile of past covers to the right.
struct DeskScene: View {
    @ObservedObject var player: NowPlaying
    @ObservedObject var lyrics: Lyrics
    @ObservedObject var scrub: ScrubState
    @ObservedObject var history: History
    let background: BackgroundStyle
    let customImage: NSImage?
    let deskWood: DeskWood
    let lamp: LampStyle
    @ObservedObject var settings: Settings
    @ObservedObject var wall: WallStore
    let showLyrics: Bool
    let animate: Bool
    let progress: Double
    let clock: SpinClock
    let size: CGSize
    @Environment(\.hitLayer) private var hitLayer
    @State private var lampOrigin: CGPoint?
    @State private var scaleOrigin: Double?
    @State private var pileOrigin: CGPoint?
    @State private var coverOrigin: CGPoint?

    var body: some View {
        let w = size.width, h = size.height
        let deskY = h * 0.56                                   // back edge of the desk
        let u = min(w * 0.42 / 1.3, h * 0.48)                  // turntable unit
        let frontBottom = h * 0.82                             // where the turntable meets the desk
        let cover = min(h * 0.3, w * 0.2)
        let pileSize = min(h * 0.2, w * 0.13)
        // The lamp stands wherever you put it; nearer the front it's drawn bigger.
        let lampX = settings.lampX * w, lampBase = settings.lampY * h
        let depth = min(max((lampBase - h * 0.617) / (h * 0.35), -0.2), 1)
        let lampH = h * 0.44 * (1 + depth * 0.5) * settings.lampScale
        // Things nearer the front of the desk are drawn over things behind them.
        let pileZ: Double = settings.pileY * h < frontBottom - h * 0.05 ? 0.6 : 1.6
        let lampZ: Double = lampBase < frontBottom - h * 0.02 ? 0.5 : (lampBase < h * 0.87 ? 1.3 : 2)

        ZStack {
            if let theme = background.theme {
                Wall(size: size, deskY: deskY, theme: theme,
                     lamp: CGPoint(x: lampX, y: lampBase - lampH * 0.4),
                     glowSize: 0.45 + 0.55 * min(settings.lampScale, 1.3),
                     tint: lamp == .orange ? OrangeMushroomLamp.orange : nil).visualOnly()
                Desk(size: size, deskY: deskY, theme: theme.with(desk: deskWood),
                     lamp: CGPoint(x: lampX, y: lampBase)).visualOnly()
            } else if background == .custom, let customImage {
                CustomBackdrop(image: customImage).frame(width: w, height: h).visualOnly()
            }

            // Posters and album covers on the wall (drag to move)
            WallView(wall: wall, size: size)

            // Lamp cord running off to the right
            Path { p in
                // The cord leaves by whichever side of the screen is nearer
                let side: CGFloat = lampX < w / 2 ? -1 : 1
                let edge = side < 0 ? -10 : w + 10
                p.move(to: CGPoint(x: lampX + side * lampH * lamp.cordOffset, y: lampBase - lampH * 0.01))
                p.addQuadCurve(to: CGPoint(x: edge, y: deskY + h * 0.02),
                               control: CGPoint(x: (lampX + edge) / 2 + side * w * 0.03, y: lampBase + h * 0.03))
            }
            .stroke(Color.black.opacity(0.7), lineWidth: max(2, h * 0.003))
            .visualOnly()
            .zIndex(lampZ - 0.02)

            // Contact shadows
            ContactShadow().frame(width: u * 1.5, height: u * 0.16)
                .position(x: w * 0.5, y: frontBottom)
                .visualOnly()
            ContactShadow().frame(width: lampH * 0.5, height: lampH * 0.08)
                .position(x: lampX, y: lampBase + lampH * 0.01)
                .visualOnly()
                .zIndex(lampZ - 0.01)

            // Album cover: floating, standing, lying flat or on a stand, wherever you put it.
            // The point you move is where it meets the desk; nearer the front it's drawn bigger.
            let footX = settings.coverX * w, footY = settings.coverY * h
            let coverS = cover * min(max(1 + (footY - h * 0.76) / (h * 0.35) * 0.4, 0.8), 1.3)
            let coverZ: Double = footY < frontBottom - h * 0.03 ? 0.4 : 1.4
            let drop = h * 0.33
            FloatingCover(mode: settings.coverMode, size: coverS, art: player.artwork,
                          animate: animate, shadowDrop: drop)
                .frame(width: coverS * 1.8, height: h * 0.7)
                .position(x: footX, y: footY - drop)
                .visualOnly()
                .zIndex(coverZ)
            if hitLayer {
                let box = settings.coverMode.hitBox(size: coverS, drop: drop)
                Rectangle().fill(Color.black.opacity(0.02))
                    .frame(width: box.size.width, height: box.size.height)
                    .contentShape(Rectangle())
                    .position(x: footX + box.center.x, y: footY + box.center.y)
                    .gesture(
                        DragGesture(minimumDistance: 2, coordinateSpace: .named("scene"))
                            .onChanged { v in
                                let o = coverOrigin ?? CGPoint(x: settings.coverX, y: settings.coverY)
                                if coverOrigin == nil { coverOrigin = o }
                                settings.coverX = min(max(o.x + v.translation.width / w, 0.05), 0.95)
                                settings.coverY = min(max(o.y + v.translation.height / h, deskY / h + 0.04), 0.95)
                            }
                            .onEnded { _ in
                                coverOrigin = nil
                                settings.saveCover()
                            }
                    )
                    .zIndex(coverZ)
            }

            // Turntable, top face tilted away from us, front face below it
            VStack(spacing: 0) {
                Turntable(u: u, art: player.artwork, playing: player.isPlaying,
                          progress: progress, animate: animate, clock: clock, castsShadow: false,
                          extraAngle: scrub.offset, scrubbing: scrub.isScrubbing, hasTrack: player.track != nil,
                          onPrevious: player.previousTrack, onNext: player.nextTrack,
                          onPlayPause: player.playPause,
                          volume: player.volume, onVolume: player.setVolume)
                    .frame(width: u * 1.3, height: u)
                    .rotation3DEffect(.degrees(54), axis: (x: 1, y: 0, z: 0),
                                      anchor: .bottom, perspective: 0.45)
                PlinthFront(u: u)
                    .frame(width: u * 1.3, height: u * 0.15)
                    .visualOnly()
            }
            .position(x: w * 0.5, y: frontBottom - u * 0.575)
            .zIndex(1)
            // The tilt squashes the record into an ellipse; report where it really appears.
            .transformPreference(RecordGeometryKey.self) { g in
                if g != nil {
                    g = RecordGeometry(center: CGPoint(x: w * 0.5 - 0.094 * u, y: frontBottom - 0.388 * u),
                                       squash: 0.52, radius: 0.371 * u)
                }
            }

            // Lamp
            Group {
                switch lamp {
                case .mushroom: MushroomLamp(height: lampH)
                case .globe: GlobeLamp(height: lampH * 0.75)
                case .orange: OrangeMushroomLamp(height: lampH * 0.6)
                case .classic: DeskLamp(height: lampH)
                }
            }
                .frame(width: lampH * 0.6, height: lampH, alignment: .bottom)
                .position(x: lampX, y: lampBase - lampH / 2)
                .visualOnly()
                .zIndex(lampZ)

            // Drag the lamp around the desk
            if hitLayer {
                Rectangle().fill(Color.black.opacity(0.02))
                    .frame(width: lampH * (lamp == .orange ? 0.78 : 0.55), height: lampH * lamp.heightFactor)
                    .contentShape(Rectangle())
                    .position(x: lampX, y: lampBase - lampH * lamp.heightFactor / 2)
                    .gesture(
                        DragGesture(minimumDistance: 2, coordinateSpace: .named("scene"))
                            .onChanged { v in
                                // Hold Option while dragging to resize instead: up = bigger, down = smaller.
                                if NSEvent.modifierFlags.contains(.option) || scaleOrigin != nil {
                                    let s0 = scaleOrigin ?? settings.lampScale
                                    if scaleOrigin == nil { scaleOrigin = s0 }
                                    settings.lampScale = Settings.clampLampScale(s0 * pow(2, -v.translation.height / (h * 0.25)))
                                    return
                                }
                                let o = lampOrigin ?? CGPoint(x: settings.lampX, y: settings.lampY)
                                if lampOrigin == nil { lampOrigin = o }
                                settings.lampX = min(max(o.x + v.translation.width / w, 0.04), 0.96)
                                settings.lampY = min(max(o.y + v.translation.height / h, deskY / h + 0.03), 0.97)
                            }
                            .onEnded { _ in
                                lampOrigin = nil
                                scaleOrigin = nil
                                settings.saveLamp()
                            }
                    )
                    .zIndex(lampZ)
            }

            // Everything you've listened to before, newest on top
            ContactShadow().frame(width: pileSize * 1.5, height: pileSize * 0.25)
                .position(x: settings.pileX * w, y: settings.pileY * h + h * 0.03)
                .opacity(history.entries.isEmpty ? 0 : 1)
                .visualOnly()
                .zIndex(pileZ - 0.01)
            HistoryPile(history: history, size: pileSize) { e in
                player.play(source: e.source, trackID: e.trackID, title: e.title, artist: e.artist)
            }
            .position(x: settings.pileX * w, y: settings.pileY * h)
            // Drag the pile anywhere on the desk; a plain click on a cover still replays it.
            .simultaneousGesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .named("scene"))
                    .onChanged { v in
                        let o = pileOrigin ?? CGPoint(x: settings.pileX, y: settings.pileY)
                        if pileOrigin == nil { pileOrigin = o }
                        settings.pileX = min(max(o.x + v.translation.width / w, 0.06), 0.94)
                        settings.pileY = min(max(o.y + v.translation.height / h, deskY / h + 0.1), 0.93)
                    }
                    .onEnded { _ in
                        pileOrigin = nil
                        settings.savePile()
                    }
            )
            .zIndex(pileZ)

            // What's playing, quietly on the wall
            NowPlayingText(player: player, lyrics: lyrics, scrub: scrub, showLyrics: showLyrics,
                           u: u * 0.75, animate: animate)
                .frame(height: h * 0.4, alignment: .top)
                .position(x: w * 0.5, y: h * 0.17 + h * 0.2)
                .visualOnly()
        }
        .frame(width: w, height: h)
        .clipped()
    }
}

// MARK: - Room

private struct Wall: View {
    let size: CGSize
    let deskY: CGFloat
    let theme: RoomTheme
    let lamp: CGPoint          // where the lamp's light is, in screen points
    var glowSize: CGFloat = 1
    var tint: Color? = nil
    var body: some View {
        let lamp = UnitPoint(x: lamp.x / size.width, y: lamp.y / size.height)
        ZStack {
            LinearGradient(colors: [theme.wallTop, theme.wallBottom],
                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: deskY / size.height))
            // Lamp light on the wall
            RadialGradient(colors: [theme.glow, theme.glowEdge, .clear],
                           center: lamp, startRadius: 0, endRadius: size.width * 0.55 * glowSize)
            // A coloured shade throws coloured light
            if let tint {
                RadialGradient(colors: [tint.opacity(0.55), tint.opacity(0.18), .clear],
                               center: lamp, startRadius: 0, endRadius: size.width * 0.32 * glowSize)
                    .blendMode(.plusLighter)
            }
            // Darker left corner
            LinearGradient(colors: [.black.opacity(theme.corner), .clear],
                           startPoint: .leading, endPoint: UnitPoint(x: 0.45, y: 0.5))
        }
        .ignoresSafeArea()
    }
}

private struct Desk: View {
    let size: CGSize
    let deskY: CGFloat
    let theme: RoomTheme
    let lamp: CGPoint          // lamp base, in screen points
    var body: some View {
        let deskH = size.height - deskY
        ZStack(alignment: .top) {
            LinearGradient(colors: [theme.deskTop, theme.deskMid, theme.deskBottom],
                           startPoint: .top, endPoint: .bottom)
            // Wood grain, closer together toward the back
            Canvas { ctx, s in
                var seed: UInt64 = 42
                func rnd() -> CGFloat {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
                }
                for i in 0..<90 {
                    let t = CGFloat(i) / 90
                    let y = s.height * t * t + rnd() * 4
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addCurve(to: CGPoint(x: s.width, y: y + rnd() * 6 - 3),
                               control1: CGPoint(x: s.width * 0.3, y: y - rnd() * 8),
                               control2: CGPoint(x: s.width * 0.7, y: y + rnd() * 8))
                    ctx.stroke(p, with: .color(.black.opacity((0.05 + rnd() * 0.08) * theme.deskGrain)),
                               lineWidth: 0.5 + t * 2.5 * rnd())
                }
            }
            // Pool of lamp light
            EllipticalGradient(colors: [theme.deskLight, .clear],
                               center: UnitPoint(x: lamp.x / size.width - 0.07, y: (lamp.y - deskY) / (size.height - deskY)),
                               startRadiusFraction: 0, endRadiusFraction: 0.55)
            // Back edge highlight
            Rectangle().fill(Color(red: 1, green: 0.75, blue: 0.5).opacity(0.25)).frame(height: 1.5)
        }
        .frame(width: size.width, height: deskH)
        .position(x: size.width / 2, y: deskY + deskH / 2)
    }
}

private struct ContactShadow: View {
    var body: some View {
        Ellipse()
            .fill(RadialGradient(colors: [.black.opacity(0.65), .clear], center: .center,
                                 startRadius: 0, endRadius: 0.5))
            .background(GeometryReader { g in
                Ellipse().fill(.black.opacity(0.45)).blur(radius: g.size.height * 0.3)
            })
    }
}

// MARK: - Turntable front

private struct PlinthFront: View {
    let u: CGFloat
    @Environment(\.deckLook) private var look
    var body: some View {
        ZStack(alignment: .bottom) {
            // Feet
            HStack {
                foot
                Spacer()
                foot
            }
            .padding(.horizontal, u * 0.08)
            .offset(y: u * 0.025)

            UnevenRoundedRectangle(bottomLeadingRadius: u * 0.025, bottomTrailingRadius: u * 0.025)
                .fill(LinearGradient(colors: look.front, startPoint: .top, endPoint: .bottom))
                // Darker ends suggest the corners turning away from us
                .overlay(LinearGradient(colors: [.black.opacity(0.35), .clear, .clear, .black.opacity(0.35)],
                                        startPoint: .leading, endPoint: .trailing))
                .overlay(alignment: .top) {
                    // Bevel catching the lamp light
                    LinearGradient(colors: [Color(red: 1, green: 0.8, blue: 0.55).opacity(0.45), .clear],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: u * 0.018)
                }
                .overlay(alignment: .trailing) {
                    Capsule().fill(look.badge.opacity(0.85))
                        .frame(width: u * 0.12, height: u * 0.013)
                        .padding(.trailing, u * 0.1)
                }
        }
    }

    private var foot: some View {
        RoundedRectangle(cornerRadius: u * 0.008)
            .fill(Color(white: 0.08))
            .frame(width: u * 0.09, height: u * 0.03)
    }
}

// MARK: - Floating cover

/// The current album as a thick sleeve hanging in the air, a record peeking out of it,
/// bobbing gently, with a soft shadow on the desk below.
private struct FloatingCover: View {
    let mode: CoverMode
    let size: CGFloat
    let art: NSImage?
    let animate: Bool
    let shadowDrop: CGFloat     // from the middle of this view down to where the cover meets the desk

    var body: some View {
        switch mode {
        case .floating: floating
        case .standing: standing
        case .flat: flat
        case .stand: onStand
        }
    }

    private func deskShadow(width: CGFloat, height: CGFloat, opacity: Double, y: CGFloat = 0) -> some View {
        Ellipse().fill(.black.opacity(opacity))
            .frame(width: width, height: height)
            .blur(radius: height * 0.35)
            .offset(y: shadowDrop + y)
    }

    /// Upright on the desk, leaning back a touch.
    private var standing: some View {
        let s = size
        return ZStack {
            deskShadow(width: s * 1.15, height: s * 0.16, opacity: 0.4, y: -s * 0.02)
            deskShadow(width: s * 0.9, height: s * 0.05, opacity: 0.6)
            sleeve
                .rotation3DEffect(.degrees(22), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                .rotation3DEffect(.degrees(8), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.55)
                .offset(y: shadowDrop - s / 2)
        }
    }

    /// Lying flat on the desk, turned a little.
    private var flat: some View {
        let s = size
        return ZStack {
            deskShadow(width: s * 1.35, height: s * 0.42, opacity: 0.35, y: -s * 0.12)
            sleeve
                .rotationEffect(.degrees(-12))
                .rotation3DEffect(.degrees(68), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
                .offset(y: shadowDrop - s * 0.17)
        }
    }

    /// Displayed on a small wooden easel.
    private var onStand: some View {
        let s = size
        let wood = LinearGradient(colors: [Color(red: 0.5, green: 0.33, blue: 0.19), Color(red: 0.33, green: 0.2, blue: 0.11)],
                                  startPoint: .leading, endPoint: .trailing)
        let ledgeY = shadowDrop - s * 0.11
        return ZStack {
            deskShadow(width: s * 1.1, height: s * 0.14, opacity: 0.45)
            // Back mast, rising above the sleeve
            RoundedRectangle(cornerRadius: s * 0.01).fill(wood)
                .frame(width: s * 0.045, height: s * 1.3)
                .offset(x: s * 0.02, y: shadowDrop - s * 0.65)
                .shadow(color: .black.opacity(0.3), radius: s * 0.01)
            // Front legs
            ForEach([-1.0, 1.0], id: \.self) { side in
                RoundedRectangle(cornerRadius: s * 0.008).fill(wood)
                    .frame(width: s * 0.035, height: s * 0.14)
                    .rotationEffect(.degrees(side * 10))
                    .offset(x: side * s * 0.33, y: shadowDrop - s * 0.06)
            }
            sleeve
                .rotation3DEffect(.degrees(18), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                .rotation3DEffect(.degrees(6), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.55)
                .offset(y: ledgeY - s / 2)
            // Ledge the sleeve rests on
            RoundedRectangle(cornerRadius: s * 0.012)
                .fill(LinearGradient(colors: [Color(red: 0.6, green: 0.42, blue: 0.25), Color(red: 0.32, green: 0.2, blue: 0.11)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: s * 0.95, height: s * 0.05)
                .offset(x: -s * 0.02, y: ledgeY)
                .shadow(color: .black.opacity(0.4), radius: s * 0.015, y: s * 0.01)
        }
    }

    private var floating: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animate)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let bob = sin(t * 2 * .pi / 6)                    // one slow bob every 6 s
            let sway = sin(t * 2 * .pi / 9)
            ZStack {
                // Shadow on the desk: tighter and darker when the cover dips
                Ellipse()
                    .fill(.black.opacity(0.42 - bob * 0.08))
                    .frame(width: size * (0.95 + bob * 0.06), height: size * 0.14)
                    .blur(radius: size * (0.07 + bob * 0.015))
                    .offset(x: size * 0.08, y: shadowDrop)

                sleeve
                    .rotation3DEffect(.degrees(22 + sway * 3), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
                    .rotation3DEffect(.degrees(6), axis: (x: 1, y: 0, z: 0), perspective: 0.55)
                    .rotationEffect(.degrees(-2 + sway))
                    .offset(y: -bob * size * 0.05)
            }
        }
    }

    private var sleeve: some View {
        let s = size
        let depth = s * 0.03
        let corner = s * 0.012
        return ZStack {
            // Record sliding out of the right side
            Disc()
                .frame(width: s * 0.94, height: s * 0.94)
                .offset(x: s * 0.3)
                .shadow(color: .black.opacity(0.5), radius: s * 0.03)

            // Sleeve thickness: layered cardboard edges behind the face
            ForEach(0..<8) { i in
                RoundedRectangle(cornerRadius: corner)
                    .fill(Color(red: 0.16 - Double(i) * 0.01, green: 0.12 - Double(i) * 0.008, blue: 0.09))
                    .frame(width: s, height: s)
                    .offset(x: -depth * CGFloat(8 - i) / 8, y: depth * CGFloat(8 - i) / 16)
            }

            // Front face
            cover
                .frame(width: s, height: s)
                .overlay(LinearGradient(colors: [.white.opacity(0.22), .clear, .clear, .black.opacity(0.25)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(LinearGradient(colors: [.clear, Color(red: 1, green: 0.6, blue: 0.3).opacity(0.2)],
                                        startPoint: .leading, endPoint: .trailing))
                .clipShape(RoundedRectangle(cornerRadius: corner))
                .overlay(RoundedRectangle(cornerRadius: corner)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.05)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: 1))
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.45), radius: s * 0.06, x: -s * 0.03, y: s * 0.05)
    }

    @ViewBuilder private var cover: some View {
        if let art {
            Image(nsImage: art).resizable().scaledToFill()
        } else {
            // A plain house sleeve until a song is playing.
            ZStack {
                LinearGradient(colors: [Color(red: 0.12, green: 0.18, blue: 0.2),
                                        Color(red: 0.05, green: 0.07, blue: 0.08)],
                               startPoint: .top, endPoint: .bottom)
                GeometryReader { g in
                    let d = g.size.width
                    ZStack {
                        ForEach(0..<6) { i in
                            Circle().stroke(Color(red: 0.85, green: 0.55, blue: 0.3).opacity(0.5 - Double(i) * 0.07),
                                            lineWidth: d * 0.004)
                                .frame(width: d * (0.25 + CGFloat(i) * 0.09))
                        }
                        Text("SPINDLE")
                            .font(.system(size: d * 0.06, weight: .semibold, design: .serif))
                            .tracking(d * 0.01)
                            .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.7).opacity(0.85))
                            .offset(y: d * 0.38)
                    }
                    .frame(width: d, height: g.size.height)
                }
            }
        }
    }
}

/// A plain black record for the sleeve.
private struct Disc: View {
    var body: some View {
        GeometryReader { g in
            let d = g.size.width
            ZStack {
                Circle().fill(Color(white: 0.06))
                ForEach(0..<14) { i in
                    Circle().stroke(.white.opacity(i % 4 == 0 ? 0.08 : 0.035), lineWidth: 0.6)
                        .frame(width: d * (0.4 + CGFloat(i) * 0.04))
                }
                Circle().fill(AngularGradient(colors: [.clear, .white.opacity(0.12), .clear, .white.opacity(0.08), .clear],
                                              center: .center))
                Circle().fill(Color(red: 0.8, green: 0.4, blue: 0.2)).frame(width: d * 0.32)
                Circle().fill(Color(white: 0.1)).frame(width: d * 0.025)
            }
        }
    }
}

// MARK: - Lamp

private struct DeskLamp: View {
    let height: CGFloat

    var body: some View {
        let h = height
        let shadeW = h * 0.56, shadeH = h * 0.64
        let brass = LinearGradient(colors: [Color(red: 0.45, green: 0.33, blue: 0.16),
                                            Color(red: 0.92, green: 0.75, blue: 0.45),
                                            Color(red: 0.40, green: 0.28, blue: 0.13)],
                                   startPoint: .leading, endPoint: .trailing)
        let shade = UnevenRoundedRectangle(topLeadingRadius: shadeW / 2, bottomLeadingRadius: shadeW * 0.06,
                                           bottomTrailingRadius: shadeW * 0.06, topTrailingRadius: shadeW / 2)
        VStack(spacing: 0) {
            ZStack {
                shade.fill(RadialGradient(colors: [Color(red: 1, green: 0.95, blue: 0.82),
                                                   Color(red: 1, green: 0.74, blue: 0.42),
                                                   Color(red: 0.78, green: 0.42, blue: 0.18)],
                                          center: UnitPoint(x: 0.5, y: 0.55), startRadius: 0,
                                          endRadius: shadeW * 0.75))
                // Ribbed glass
                Canvas { ctx, s in
                    let ribs = 16
                    for i in 0...ribs {
                        let x = s.width * CGFloat(i) / CGFloat(ribs)
                        let edge = abs(x / s.width - 0.5) * 2
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: 0))
                        p.addLine(to: CGPoint(x: x, y: s.height))
                        ctx.stroke(p, with: .color(.white.opacity(0.28 * (1 - edge))), lineWidth: s.width * 0.012)
                        ctx.stroke(p.offsetBy(dx: s.width * 0.02, dy: 0),
                                   with: .color(Color(red: 0.6, green: 0.3, blue: 0.1).opacity(0.18)),
                                   lineWidth: s.width * 0.01)
                    }
                }
                .clipShape(shade)
                // Bulb
                Capsule()
                    .fill(RadialGradient(colors: [.white, Color(red: 1, green: 0.9, blue: 0.65), .clear],
                                         center: .center, startRadius: 0, endRadius: shadeW * 0.22))
                    .frame(width: shadeW * 0.3, height: shadeH * 0.5)
                    .blur(radius: h * 0.01)
                    .offset(y: shadeH * 0.02)
                shade.stroke(.white.opacity(0.25), lineWidth: 1)
            }
            .frame(width: shadeW, height: shadeH)
            .shadow(color: Color(red: 1, green: 0.6, blue: 0.25).opacity(0.9), radius: h * 0.12)

            Capsule().fill(brass).frame(width: shadeW * 0.62, height: h * 0.025)  // rim
            Rectangle().fill(brass).frame(width: shadeW * 0.1, height: h * 0.13)  // neck
            UnevenRoundedRectangle(topLeadingRadius: h * 0.1, bottomLeadingRadius: h * 0.012,
                                   bottomTrailingRadius: h * 0.012, topTrailingRadius: h * 0.1)
                .fill(brass)
                .overlay(alignment: .top) {
                    Capsule().fill(.white.opacity(0.35)).frame(width: shadeW * 0.25, height: h * 0.006)
                        .padding(.top, h * 0.02)
                }
                .frame(width: shadeW * 0.72, height: h * 0.2)
        }
        .frame(height: h, alignment: .bottom)
    }
}
