import AVKit
import SwiftUI

/// Full-screen Now Playing, presented as a root-level layer (not a fullScreenCover) so the app's
/// single YouTubePlayerView can be moved into the video slot instead of being recreated.
///
/// Song mode: large square artwork over a blurred, darkened copy of it. Video mode: the player
/// full-width at 16:9 with nothing drawn over it. Both share title, scrubber, transport and the
/// bottom row (queue, AirPlay, sleep timer).
struct NowPlayingView: View {
    let model: AppModel

    @State private var dragOffset: CGFloat = 0

    /// Full-screen player surfaces use the mockup's wider 28 pt inset (lists use DS.gutter).
    static let inset: CGFloat = 28

    var body: some View {
        @Bindable var ui = model.ui
        ZStack {
            NowPlayingBackground(item: model.player.currentItem, tinted: model.settings.tintNowPlayingFromArtwork)

            VStack(spacing: 0) {
                header
                if ui.nowPlayingPane == .queue {
                    QueuePane(model: model)
                } else {
                    PlayerPane(model: model)
                }
                NowPlayingBottomBar(model: model)
            }
        }
        .offset(y: dragOffset)
        .sheet(isPresented: $ui.isSleepTimerPresented) {
            SleepTimerSheet(timer: model.sleepTimer)
        }
    }

    private var header: some View {
        @Bindable var ui = model.ui
        return VStack(spacing: 6) {
            Capsule()
                .fill(Color.white.opacity(0.3))
                .frame(width: 38, height: 5)
                .accessibilityHidden(true)
            HStack {
                GlassIconButton(systemImage: "chevron.down", label: "Close Now Playing") {
                    ui.closeNowPlaying()
                }
                Spacer(minLength: DS.Space.s)
                if ui.nowPlayingPane == .player {
                    SegmentedPill(
                        options: [
                            .init(value: NowPlayingMode.song, title: "Song", systemImage: "music.note"),
                            .init(value: NowPlayingMode.video, title: "Video", systemImage: "play.rectangle"),
                        ],
                        selection: $ui.nowPlayingMode,
                        glass: true
                    )
                    .fixedSize()
                } else {
                    Text("Queue")
                        .font(.headline)
                        .foregroundStyle(DS.text1)
                }
                Spacer(minLength: DS.Space.s)
                Color.clear.frame(width: DS.Size.minTap, height: DS.Size.minTap)
            }
        }
        .padding(.horizontal, DS.gutter)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in
                    ui.isNowPlayingDragging = true
                    dragOffset = max(0, value.translation.height)
                }
                .onEnded { value in
                    if value.translation.height > 140 || value.predictedEndTranslation.height > 320 {
                        ui.closeNowPlaying()
                    } else {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { dragOffset = 0 }
                        ui.isNowPlayingDragging = false
                    }
                }
        )
    }
}

// MARK: - Background

/// Blurred, darkened artwork (or a plain graphite gradient when tinting is off).
private struct NowPlayingBackground: View {
    let item: VideoItem?
    let tinted: Bool

    var body: some View {
        ZStack {
            DS.base
            if tinted, let item {
                GeometryReader { proxy in
                    ArtworkView(source: ArtworkSource(item), cornerRadius: 0, showsHairline: false)
                        .frame(width: proxy.size.height * 1.1, height: proxy.size.height * 1.1)
                        .position(x: proxy.size.width / 2, y: proxy.size.height * 0.4)
                        .blur(radius: 70)
                        .saturation(1.3)
                        .opacity(0.9)
                }
                LinearGradient(
                    colors: [Color(hex: 0x0C0C0E, opacity: 0.30), Color(hex: 0x0C0C0E, opacity: 0.55), Color(hex: 0x0C0C0E, opacity: 0.78)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                LinearGradient(colors: [DS.raised2, DS.base], startPoint: .top, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: - Player pane

private struct PlayerPane: View {
    let model: AppModel

    var body: some View {
        let player = model.player
        if model.ui.nowPlayingMode == .video {
            VStack(spacing: 0) {
                VideoSlot(ui: model.ui)
                    .padding(.top, 8)
                ScrollView {
                    VStack(spacing: 22) {
                        NowPlayingInfo(model: model)
                        UpNextPreview(model: model)
                    }
                    .padding(.horizontal, NowPlayingView.inset)
                    .padding(.top, 20)
                    .padding(.bottom, 12)
                }
                .scrollBounceBehavior(.basedOnSize)
                .mask(BottomFadeMask())
            }
        } else {
            VStack(spacing: 0) {
                Spacer(minLength: 8)
                Group {
                    if let item = player.currentItem {
                        ArtworkView(source: ArtworkSource(item), cornerRadius: DS.Radius.hero)
                    } else {
                        RoundedRectangle(cornerRadius: DS.Radius.hero, style: .continuous).fill(DS.raised2)
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .shadow(color: .black.opacity(0.45), radius: 24, y: 12)
                .padding(.horizontal, NowPlayingView.inset)
                .layoutPriority(1)
                Spacer(minLength: 16)
                NowPlayingInfo(model: model)
                    .padding(.horizontal, NowPlayingView.inset)
                Spacer(minLength: 8)
            }
        }
    }
}

/// Scrolling content fades out over its last 28 pt instead of being cut by the bottom row.
struct BottomFadeMask: View {
    var body: some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 28)
        }
    }
}

/// Black 16:9 box that reports its global frame; the root moves the player view onto it.
private struct VideoSlot: View {
    let ui: UIState

    var body: some View {
        Color.black
            .aspectRatio(16 / 9, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                ui.playerSlot = frame
            }
            .onDisappear {
                ui.playerSlot = nil
            }
            .accessibilityLabel("Video")
    }
}

// MARK: - Title, scrubber, transport

private struct NowPlayingInfo: View {
    let model: AppModel
    @State private var transportTaps = 0

    var body: some View {
        let player = model.player
        let item = player.currentItem
        VStack(spacing: 20) {
            HStack(alignment: .center, spacing: DS.Space.m) {
                VStack(alignment: .leading, spacing: 4) {
                    if let source = player.queue.sourceName, player.mode == .normal {
                        Text("From \(source)")
                            .dsEyebrow(DS.textOnGlass2)
                            .lineLimit(1)
                    } else if player.mode == .coverage {
                        Text("Coverage test")
                            .dsEyebrow(DS.textOnGlass2)
                    }
                    Text(item?.title ?? "Nothing playing")
                        .font(DS.Typo.playerTitle)
                        .foregroundStyle(Color.white)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if let item {
                        // Artist — Album when it fits, else just the artist (never a cut-off album).
                        ViewThatFits(in: .horizontal) {
                            Text([item.displayArtist, item.album ?? ""].filter { !$0.isEmpty }.joined(separator: " — "))
                                .lineLimit(1)
                            Text(item.displayArtist)
                                .lineLimit(1)
                        }
                        .font(.title3)
                        .foregroundStyle(DS.textOnGlass2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let item {
                    let favourite = model.library.isFavourite(item.id)
                    GlassIconButton(
                        systemImage: favourite ? "heart.fill" : "heart",
                        label: favourite ? "Remove from Liked Songs" : "Add to Liked Songs",
                        tint: favourite ? DS.accent : DS.text1
                    ) {
                        model.toggleFavourite(item)
                    }
                    Menu {
                        TrackMenuItems(model: model, item: item, includeQueueActions: false)
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(DS.text1)
                            .frame(width: DS.Size.minTap, height: DS.Size.minTap)
                            .contentShape(Circle())
                            .dsGlass(Circle(), interactive: true)
                    }
                    .accessibilityLabel("More")
                }
            }

            Scrubber(
                elapsed: player.elapsedSeconds,
                duration: player.durationSeconds
            ) { seconds in
                player.seek(to: seconds, source: "scrubber")
            }

            HStack {
                transportButton("backward.fill", size: 30, label: "Previous", enabled: player.canGoPrevious) {
                    player.previous(source: "now_playing")
                }
                Spacer()
                transportButton(player.isPlaying ? "pause.fill" : "play.fill", size: 46, label: player.isPlaying ? "Pause" : "Play", enabled: item != nil && player.mode == .normal) {
                    player.togglePlayPause(source: "now_playing")
                }
                Spacer()
                transportButton("forward.fill", size: 30, label: "Next", enabled: player.canGoNext) {
                    player.next(source: "now_playing")
                }
            }
            .padding(.horizontal, 12)
            .sensoryFeedback(.impact(weight: .medium), trigger: transportTaps)
        }
    }

    private func transportButton(_ systemImage: String, size: CGFloat, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            transportTaps += 1
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: size + 34, height: size + 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }
}

/// Track position: 44 pt tall hit area, seeks on release, tabular times.
private struct Scrubber: View {
    let elapsed: Double
    let duration: Double?
    let onSeek: (Double) -> Void

    @State private var dragValue: Double?

    private var shown: Double { dragValue ?? elapsed }
    private var fraction: Double {
        guard let duration, duration > 0 else { return 0 }
        return min(max(shown / duration, 0), 1)
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { proxy in
                let dragging = dragValue != nil
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.22))
                    Capsule().fill(Color.white.opacity(0.9))
                        .frame(width: max(0, proxy.size.width * fraction))
                }
                .frame(height: dragging ? 9 : 5)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard let duration, duration > 0, proxy.size.width > 0 else { return }
                            let x = min(max(value.location.x / proxy.size.width, 0), 1)
                            dragValue = x * duration
                        }
                        .onEnded { _ in
                            if let dragValue { onSeek(dragValue) }
                            dragValue = nil
                        }
                )
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: dragging)
            }
            .frame(height: DS.Size.minTap)

            HStack {
                Text(DurationText.clock(seconds: shown))
                Spacer()
                Text(duration.map { "\u{2212}" + DurationText.clock(seconds: max(0, $0 - shown)) } ?? "--:--")
            }
            .font(DS.Typo.time)
            .foregroundStyle(DS.textOnGlass2)
            .padding(.top, -10)
        }
        .accessibilityElement()
        .accessibilityLabel("Track position")
        .accessibilityValue("\(DurationText.clock(seconds: shown)) of \(DurationText.clock(seconds: duration))")
        .accessibilityAdjustableAction { direction in
            guard let duration else { return }
            switch direction {
            case .increment: onSeek(min(duration, elapsed + 15))
            case .decrement: onSeek(max(0, elapsed - 15))
            @unknown default: break
            }
        }
    }
}

/// Video mode fills the space under the transport with the next two songs.
private struct UpNextPreview: View {
    let model: AppModel

    var body: some View {
        let upcoming = Array(model.player.queue.upcoming.prefix(3))
        if !upcoming.isEmpty, model.player.mode == .normal {
            VStack(alignment: .leading, spacing: 4) {
                Text("Up next")
                    .dsEyebrow(DS.textOnGlass2)
                    .padding(.bottom, 4)
                ForEach(upcoming) { entry in
                    Button {
                        model.player.jump(toEntry: entry.id)
                    } label: {
                        SongRow(item: entry.item, artSize: 40, showsBadges: false)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(DS.Space.m)
            .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
            )
        }
    }
}

// MARK: - Bottom bar

private struct NowPlayingBottomBar: View {
    let model: AppModel

    var body: some View {
        @Bindable var ui = model.ui
        HStack {
            Button {
                withAnimation(.snappy) {
                    ui.nowPlayingPane = ui.nowPlayingPane == .queue ? .player : .queue
                }
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(ui.nowPlayingPane == .queue ? DS.accent : DS.text1)
                    .frame(width: 52, height: 52)
                    .background {
                        if ui.nowPlayingPane == .queue {
                            Circle().fill(Color.white.opacity(0.12))
                        }
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(ui.nowPlayingPane == .queue ? "Hide queue" : "Show queue")

            Spacer()

            AirPlayButton()
                .frame(width: 52, height: 52)
                .accessibilityLabel("AirPlay")

            Spacer()

            TimelineView(.periodic(from: .now, by: 15)) { context in
                let timer = model.sleepTimer
                let label = SleepTimer.compactLabel(mode: timer.mode, remaining: timer.remaining(at: context.date))
                Button {
                    ui.isSleepTimerPresented = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "moon.fill")
                        if let label {
                            Text(label).monospacedDigit()
                        }
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(label == nil ? DS.text1 : DS.accent)
                    .padding(.horizontal, label == nil ? 0 : 16)
                    .frame(minWidth: 52, minHeight: 44)
                    .background {
                        if label != nil {
                            Capsule().fill(DS.accentSoft)
                                .overlay(Capsule().strokeBorder(DS.accent.opacity(0.35), lineWidth: 0.5))
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label == nil ? "Sleep timer" : "Sleep timer, \(label ?? "")")
            }
        }
        .padding(.horizontal, NowPlayingView.inset)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }
}

/// System AirPlay route picker (AVKit).
private struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = UIColor(white: 1, alpha: 0.92)
        view.activeTintColor = UIColor(red: 0x46 / 255, green: 0xA8 / 255, blue: 0xD6 / 255, alpha: 1)
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
