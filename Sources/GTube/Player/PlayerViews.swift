import AppKit
import GTubeCore
import SwiftUI

/// Holds the one video view while this place is where the player shows.
struct VideoHost: NSViewRepresentable {
    let player: PlayerModel
    let active: Bool

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.black.cgColor
        return v
    }

    func updateNSView(_ v: NSView, context: Context) {
        let video = player.videoView
        if active {
            if video.superview !== v {
                video.removeFromSuperview()
                video.frame = v.bounds
                video.autoresizingMask = [.width, .height]
                v.addSubview(video)
            }
        } else if video.superview === v {
            video.removeFromSuperview()
        }
    }

    static func dismantleNSView(_ v: NSView, coordinator: ()) {
        for s in v.subviews { s.removeFromSuperview() }
    }
}

/// A place in a page that shows the player (the watch page's, Music's "Now
/// playing" video area, the immersive view).
struct PlayerDock: View {
    let dock: Dock
    var controls = true
    @State private var player = AppModel.shared.player

    var body: some View {
        ZStack {
            Color.black
            if player.slot == .dock(dock) {
                PlayerSurface(player: player, controls: controls ? .full : .none)
            }
        }
        .onAppear { player.setDock(dock, visible: true) }
        .onDisappear { player.setDock(dock, visible: false) }
    }
}

enum ControlsKind { case none, full, mini }

/// The video (or the audio-only cover) with its controls on top.
struct PlayerSurface: View {
    let player: PlayerModel
    var controls: ControlsKind

    var body: some View {
        ZStack {
            VideoHost(player: player, active: true)
            if !player.showsVideo, let v = player.current {
                AudioCover(item: v, music: player.isMusicOwned)
                    .contentShape(Rectangle())
                    .onTapGesture { player.togglePause() }
            }
            StatusOverlay(player: player)
            switch controls {
            case .full: FullControls(player: player)
            case .mini: MiniControls(player: player)
            case .none: EmptyView()
            }
        }
        .clipped()
        .onHover { if $0 { player.showControls() } }
    }
}

struct AudioCover: View {
    let item: VideoItem
    let music: Bool

    var body: some View {
        ZStack {
            Color.black
            VStack(spacing: 8) {
                RemoteImage(url: music ? (item.thumbnail ?? item.thumbnailURL) : "https://i.ytimg.com/vi/\(item.id)/hqdefault.jpg", contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Label("Audio only", systemImage: "headphones")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.bottom, 12)
            }
        }
    }
}

/// Spinner, "Starting in N s", errors with Retry, SponsorBlock notices.
struct StatusOverlay: View {
    let player: PlayerModel

    var body: some View {
        ZStack {
            if player.loading && player.errorText == nil && player.waitLeft == nil {
                ProgressView().controlSize(.large).tint(.white).allowsHitTesting(false)
            }
            if player.holding {
                VStack {
                    Label("2x", systemImage: "forward.fill")
                        .labelStyle(.titleAndIcon)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.6), in: Capsule())
                        .padding(.top, 16)
                    Spacer()
                }
                .allowsHitTesting(false)
            }
            if let left = player.waitLeft {
                VStack {
                    Spacer()
                    VStack(spacing: 4) {
                        Text("Starting in \(left) s").font(.headline)
                        Text("YouTube delays the video by the length of the ad you're not seeing")
                            .font(.caption)
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.white)
                    .padding(12)
                    .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                    .padding(.bottom, 24)
                    .padding(.horizontal, 12)
                }
                .allowsHitTesting(false)
            }
            if let err = player.errorText {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 40))
                    Text(err)
                        .multilineTextAlignment(.center)
                        .lineLimit(6)
                        .textSelection(.enabled)
                    Button("Retry") { player.reloadCurrent() }
                        .buttonStyle(.borderedProminent)
                }
                .foregroundStyle(.white)
                .padding(24)
                .frame(maxWidth: 520)
            }
            if let n = player.notice {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        HStack(spacing: 8) {
                            Image(systemName: "shield.lefthalf.filled")
                            Text(n)
                            Button("Undo") { player.undoSkip() }.buttonStyle(.borderless).fontWeight(.semibold)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.7), in: Capsule())
                        .padding(.trailing, 16)
                        .padding(.bottom, 80)
                    }
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: player.notice)
    }
}

/// The YouTube-style control bar along the bottom of the video.
struct FullControls: View {
    let player: PlayerModel
    @State private var app = AppModel.shared

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            VStack(spacing: 0) {
                if player.mode == .fullscreen || player.mode == .compact {
                    Text(player.current?.title ?? "")
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom))
                        .opacity(player.controlsVisible ? 1 : 0)
                }
                Spacer(minLength: 0)
                if !(player.music && player.mode == .docked) {
                    bar(width: w)
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                        .opacity(player.controlsVisible ? 1 : 0)
                        .onAppear { player.updateSubMargin(bar: 64, height: geo.size.height) }
                        .onChange(of: player.controlsVisible) { _, v in
                            player.updateSubMargin(bar: v ? 64 : 0, height: geo.size.height)
                        }
                }
            }
            .animation(.easeInOut(duration: 0.25), value: player.controlsVisible)
        }
    }

    @ViewBuilder
    func bar(width w: Double) -> some View {
        VStack(spacing: 2) {
            SeekBar(player: player).padding(.horizontal, 12)
            HStack(spacing: 2) {
                if player.wantPrev && w >= 400 {
                    icon("backward.end.fill", "Previous (Shift+P)") { app.previous() }
                }
                icon(player.paused ? "play.fill" : "pause.fill", player.paused ? "Play (k)" : "Pause (k)") { player.togglePause() }
                if player.wantNext && w >= 300 {
                    icon("forward.end.fill", "Next (Shift+N)") { app.next() }
                }
                icon(volumeIcon, "Mute (m)") { player.toggleMute() }
                if w >= 500 {
                    Slider(value: Binding(get: { player.volume }, set: { player.setVolume($0) }), in: 0...130)
                        .frame(width: 90)
                        .controlSize(.small)
                }
                if w >= 280 {
                    Text(player.timeText)
                        .monospacedDigit()
                        .font(.callout)
                        .foregroundStyle(.white)
                        .padding(.leading, 8)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if player.highlightVisible && w >= 600 {
                    Button("Jump to highlight") { player.jumpToHighlight() }
                        .buttonStyle(.borderless)
                        .foregroundStyle(Color(hex: "#ff1684"))
                        .help(player.highlight.map { "Jump to \(Format.time($0))" } ?? "")
                }
                if w >= 620 { icon("shield.lefthalf.filled", "Mark a SponsorBlock segment (;)") { SponsorBlockMarker.mark() } }
                if w >= 420 { subtitlesMenu }
                if w >= 540 {
                    icon(player.isAudioOnly ? "headphones.circle.fill" : "headphones", "Audio only (a)") { player.setAudioOnly(!player.isAudioOnly) }
                }
                if w >= 580 { speedMenu }
                if w >= 680 { qualityMenu }
                if w >= 760 {
                    icon("arrow.down.circle", "Download") {
                        if let v = player.current { app.showDownload(v) }
                    }
                }
                if w >= 440 && player.mode != .compact {
                    icon("pip.enter", "Miniplayer (i)") { player.minimize() }
                }
                if w >= 360 {
                    icon(player.mode == .compact ? "arrow.up.left.and.arrow.down.right" : "rectangle.inset.bottomright.filled",
                         player.mode == .compact ? "Restore window (Esc)" : "Compact player (Ctrl+Shift+M)") { app.toggleCompact() }
                }
                if w >= 480 && player.onWatchPage {
                    icon(player.theater ? "rectangle.split.2x1" : "rectangle", player.theater ? "Default view (t)" : "Theater mode (t)") { player.toggleTheater() }
                }
                icon(player.mode == .fullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", "Fullscreen (f)") {
                    player.toggleFullscreen()
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 6)
        }
        .foregroundStyle(.white)
    }

    var volumeIcon: String {
        if player.muted || player.volume <= 0 { return "speaker.slash.fill" }
        if player.volume < 34 { return "speaker.wave.1.fill" }
        if player.volume < 67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    func icon(_ name: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    var subtitlesMenu: some View {
        let c = player.captions
        let on = (player.subChoice ?? .off) != .off
        return Menu {
            Picker("Subtitles", selection: Binding(get: { (player.subChoice ?? .off).key }, set: { player.pickSubtitles($0) })) {
                Text("Off").tag("off")
                Divider()
                ForEach(Array(c.tracks.enumerated()), id: \.offset) { i, t in
                    Text(t.name).tag("t\(i)")
                }
            }
            .pickerStyle(.inline)
            if !c.tracks.isEmpty && !c.translations.isEmpty {
                Menu("Auto-translate") {
                    ForEach(player.suggestedTranslations, id: \.code) { t in
                        Button(t.name) { player.pickSubtitles("x:\(t.code)") }
                    }
                    Divider()
                    ForEach(c.translations, id: \.code) { t in
                        Button(t.name) { player.pickSubtitles("x:\(t.code)") }
                    }
                }
            }
        } label: {
            Image(systemName: on ? "captions.bubble.fill" : "captions.bubble")
                .font(.system(size: 15, weight: .semibold))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 30, height: 30)
        .disabled(c.tracks.isEmpty)
        .help(c.tracks.isEmpty ? "No subtitles" : "Subtitles (c)")
    }

    var speedMenu: some View {
        Menu {
            ForEach([0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 3], id: \.self) { s in
                Button {
                    player.setSpeed(s)
                } label: {
                    if abs(player.speed - s) < 0.01 { Label(s == 1 ? "Normal" : "\(fmt(s))×", systemImage: "checkmark") } else { Text(s == 1 ? "Normal" : "\(fmt(s))×") }
                }
            }
        } label: {
            Text("\(fmt(player.speed))×").font(.callout.weight(.semibold))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Playback speed")
    }

    var qualityMenu: some View {
        Menu {
            ForEach(player.heights, id: \.self) { h in
                Button {
                    player.setQuality(h)
                } label: {
                    if player.playingHeight == h { Label("\(h)p", systemImage: "checkmark") } else { Text("\(h)p") }
                }
            }
        } label: {
            Text("\(player.playingHeight ?? player.quality)p").font(.callout.weight(.semibold))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(player.heights.isEmpty)
        .help("Quality")
    }

    func fmt(_ s: Double) -> String {
        var t = String(format: "%g", s)
        if t.hasSuffix(".0") { t.removeLast(2) }
        return t
    }
}

/// The miniplayer's buttons: play / pause, back to the video, close.
struct MiniControls: View {
    let player: PlayerModel

    var body: some View {
        ZStack {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { player.expand() }
            Button { player.togglePause() } label: {
                Image(systemName: player.paused ? "play.fill" : "pause.fill")
                    .font(.system(size: 20, weight: .bold))
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.55), in: Circle())
            }
            .buttonStyle(.plain)
            VStack {
                HStack {
                    Button { player.expand() } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right").padding(6).background(.black.opacity(0.55), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Expand")
                    Spacer()
                    Button { player.stop() } label: {
                        Image(systemName: "xmark").padding(6).background(.black.opacity(0.55), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Close")
                }
                .padding(6)
                Spacer()
            }
            VStack {
                Spacer()
                GeometryReader { g in
                    Rectangle().fill(Color.red)
                        .frame(width: g.size.width * (player.duration > 0 ? min(max(player.position / player.duration, 0), 1) : 0))
                }
                .frame(height: 3)
            }
        }
        .foregroundStyle(.white)
        .opacity(player.controlsVisible ? 1 : 0.0001)
    }
}

/// The seek bar: what played, what is buffered, SponsorBlock segments and
/// highlights, chapters, a segment being marked, and the time (with a
/// storyboard frame) under the pointer.
struct SeekBar: View {
    let player: PlayerModel
    var tint: Color = .red
    /// The pointer's x while hovering.
    @State private var hoverX: Double?
    @State private var dragging: Double?
    @State private var lastSeek = Date.distantPast

    var body: some View {
        GeometryReader { geo in
            let w = Double(max(geo.size.width, 1))
            let dur = player.duration
            let frac: (Double) -> Double = { dur > 0 ? min(max($0 / dur, 0), 1) : 0 }
            let pos = dragging ?? player.position
            let tall = hoverX != nil || dragging != nil
            let pointer = dragging.map { frac($0) * w } ?? hoverX
            // Read here so changes redraw the canvas.
            let bar = BarState(chapters: player.chapters, segments: player.barSegments, buffered: player.buffered,
                               draft: player.sbDraft, pos: pos, tall: tall, pointer: pointer)
            ZStack(alignment: .leading) {
                Canvas { ctx, size in
                    drawBar(ctx, size: size, bar, frac: frac)
                }
                .frame(height: 20)
                Circle().fill(tint).frame(width: tall ? 14 : 0, height: tall ? 14 : 0).offset(x: CGFloat(w * frac(pos) - (tall ? 7 : 0)))
            }
            .frame(height: 20)
            .overlay(alignment: .leading) {
                if let x = hoverX, dur > 0 {
                    let t = time(at: x, width: w)
                    HoverPreview(text: label(at: t), frame: player.storyboard.flatMap { sb in sb.frame(t).map { (sb, $0) } })
                        .fixedSize()
                        .alignmentGuide(.leading) { d in
                            // Centered over the pointer, kept inside the bar.
                            let dw = Double(d.width)
                            return CGFloat(-min(max(x - dw / 2, 0), max(w - dw, 0)))
                        }
                        .alignmentGuide(VerticalAlignment.center) { d in d.height + 6 }
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let p): hoverX = dur > 0 ? Double(p.x) : nil
                case .ended: hoverX = nil
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        guard dur > 0 else { return }
                        let t = time(at: Double(g.location.x), width: w)
                        dragging = t
                        hoverX = min(max(Double(g.location.x), 0), w)
                        if Date().timeIntervalSince(lastSeek) > 0.08 {
                            lastSeek = Date()
                            player.seek(to: t, exact: false)
                        }
                    }
                    .onEnded { g in
                        guard dur > 0 else { return }
                        player.seek(to: time(at: Double(g.location.x), width: w), exact: true)
                        dragging = nil
                    }
            )
        }
        .frame(height: 20)
        .zIndex(1)
        .animation(.easeOut(duration: 0.12), value: hoverX != nil)
    }

    struct BarState {
        var chapters: [Chapter]
        var segments: [BarSegment]
        var buffered: Double
        var draft: (Double, Double?)?
        var pos: Double
        var tall: Bool
        var pointer: Double?
    }

    /// Chapters split the bar with small gaps, like youtube.com's; the one
    /// under the pointer grows taller.
    private func drawBar(_ ctx: GraphicsContext, size: CGSize, _ st: BarState, frac: (Double) -> Double) {
        let w = size.width, h = size.height
        let pos = st.pos
        var spans: [(Double, Double)] = [(0, w)]
        if player.duration > 0 {
            for c in st.chapters {
                let x = frac(c.start) * w
                if x - spans[spans.count - 1].0 > 4 && w - x > 4 {
                    spans[spans.count - 1].1 = x - 1
                    spans.append((x + 1, w))
                }
            }
        }
        let chaptered = spans.count > 1
        let base: Double = st.tall ? 6 : 4
        for (x0, x1) in spans {
            let hovered = chaptered && st.pointer.map { $0 >= x0 - 1 && $0 <= x1 + 1 } == true
            var c = ctx
            c.clip(to: Path(CGRect(x: x0, y: 0, width: max(x1 - x0, 0), height: h)))
            drawLayers(c, st, width: w, height: h, barHeight: hovered ? 10 : base, frac: frac)
        }
        if let d = st.draft {
            let e = d.1 ?? pos
            let a = w * min(frac(d.0), frac(e))
            ctx.fill(Path(CGRect(x: a, y: h / 2 - 4, width: max(w * abs(frac(e) - frac(d.0)), 2), height: 8)), with: .color(.yellow.opacity(0.7)))
        }
    }

    /// Trough, buffered and played parts, and SponsorBlock segments.
    private func drawLayers(_ ctx: GraphicsContext, _ st: BarState, width w: Double, height h: Double, barHeight bh: Double, frac: (Double) -> Double) {
        let y = (h - bh) / 2
        func bar(_ x0: Double, _ x1: Double, _ color: Color) {
            guard x1 > x0 else { return }
            ctx.fill(Path(roundedRect: CGRect(x: x0, y: y, width: x1 - x0, height: bh), cornerRadius: bh / 2), with: .color(color))
        }
        bar(0, w, .white.opacity(0.25))
        bar(0, w * frac(st.buffered), .white.opacity(0.4))
        for s in st.segments where !s.point {
            let a = w * frac(s.start)
            ctx.fill(Path(CGRect(x: a, y: y, width: max(w * frac(s.end) - a, 2), height: bh)), with: .color(s.color.opacity(0.85)))
        }
        bar(0, w * frac(st.pos), tint)
        for s in st.segments where s.point {
            ctx.fill(Path(CGRect(x: w * frac(s.start) - 1.5, y: h / 2 - 5, width: 3, height: 10)), with: .color(s.color))
        }
    }

    /// The time at `x`, snapped to a chapter start within a few points.
    func time(at x: Double, width w: Double) -> Double {
        let dur = player.duration
        let t = min(max(x / w, 0), 1) * dur
        let slack = 6 * dur / w
        let near = player.chapters.map(\.start).filter { abs($0 - t) <= slack }.min { abs($0 - t) < abs($1 - t) }
        return near ?? t
    }

    func label(at t: Double) -> String {
        let seg = player.barSegments.first { !$0.point && t >= $0.start && t < $0.end }
        var tip = seg.map { "\(Format.time(t)) • \($0.label)" } ?? Format.time(t)
        if let c = player.chapters.last(where: { $0.start <= t }), !c.title.isEmpty {
            tip = c.title + "\n" + tip
        }
        return tip
    }
}

/// The frame and time shown above the seek bar while hovering it.
struct HoverPreview: View {
    let text: String
    let frame: (Storyboard, Storyboard.Frame)?

    var body: some View {
        VStack(spacing: 4) {
            if let fr = frame {
                StoryboardFrame(frame: fr.1, size: CGSize(width: fr.0.width, height: fr.0.height))
                    .frame(width: CGFloat(fr.0.width), height: CGFloat(fr.0.height))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            Text(text)
                .font(.caption.monospacedDigit())
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: frame.map { CGFloat($0.0.width) } ?? 240)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 4))
        }
        .foregroundStyle(.white)
    }
}

/// One frame out of a storyboard sheet.
struct StoryboardFrame: View {
    let frame: Storyboard.Frame
    let size: CGSize
    @State private var sheet: NSImage?
    @State private var loaded: String?
    /// The sheet asked for last (state, so late callbacks see the current one).
    @State private var wanted: String?

    var body: some View {
        ZStack {
            Color.black
            if let img = sheet, loaded == frame.sheet, let cg = crop(img) {
                Image(decorative: cg, scale: 1).resizable()
            }
        }
        .onAppear(perform: load)
        .onChange(of: frame.sheet) { _, _ in load() }
    }

    private func crop(_ img: NSImage) -> CGImage? {
        guard let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let r = CGRect(x: frame.x, y: frame.y, width: Int(size.width), height: Int(size.height))
            .intersection(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        return r.isEmpty ? nil : cg.cropping(to: r)
    }

    private func load() {
        let want = frame.sheet
        wanted = want
        if loaded == want && sheet != nil { return }
        if let c = ImageLoader.shared.cached(want) {
            sheet = c
            loaded = want
            return
        }
        ImageLoader.shared.load(want) { img in
            // Only the sheet still wanted: the pointer may have moved on.
            if wanted == want {
                sheet = img
                loaded = want
            }
        }
    }
}

/// The miniplayer / fullscreen / compact player above everything else.
struct PlayerOverlay: View {
    @State private var player = AppModel.shared.player

    var body: some View {
        GeometryReader { geo in
            switch player.mode {
            case .mini:
                let mw = min(max(geo.size.width * 0.3, 260), 420)
                let mh = mw * 9 / 16
                PlayerSurface(player: player, controls: .mini)
                    .frame(width: mw, height: mh)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
                    .position(x: geo.size.width - mw / 2 - 16, y: geo.size.height - mh / 2 - 16)
            case .fullscreen, .compact:
                PlayerSurface(player: player, controls: .full)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .ignoresSafeArea()
            default:
                EmptyView()
            }
        }
    }
}
