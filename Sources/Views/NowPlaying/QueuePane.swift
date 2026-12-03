import SwiftUI

/// The queue (E7), shown in place of the artwork inside Now Playing: now playing, shuffle /
/// reshuffle / repeat, sleep timer, "Up Next" (added by you, with Clear) and "Then from <source>".
/// Hold and drag to reorder, swipe to remove, tap to jump.
struct QueuePane: View {
    let model: AppModel

    var body: some View {
        let player = model.player
        let queue = player.queue
        List {
            QueueNowPlayingRow(model: model)
                .queueRowStyle(top: 4, bottom: 6)

            QueueControls(model: model)
                .queueRowStyle(top: 6, bottom: 6)

            SleepRow(model: model)
                .queueRowStyle(top: 6, bottom: 10)

            if !queue.upNext.isEmpty {
                QueueSectionHeader(title: "Up Next", aux: "Added by you", actionTitle: "Clear") {
                    withAnimation { player.clearUpNext() }
                }
                .queueRowStyle(top: 12, bottom: 2)
                ForEach(queue.upNext) { entry in
                    QueueRow(entry: entry) { player.jump(toEntry: entry.id) }
                }
                .onMove { player.moveUpNext(fromOffsets: $0, toOffset: $1) }
                .onDelete { player.removeUpNext(atOffsets: $0) }
            }

            if !queue.remaining.isEmpty {
                QueueSectionHeader(
                    title: queue.sourceName.map { "Then from \($0)" } ?? "Then",
                    aux: queue.remaining.count == 1 ? "1 song" : "\(queue.remaining.count) songs"
                )
                .queueRowStyle(top: 14, bottom: 2)
                ForEach(Array(queue.remaining.prefix(200))) { entry in
                    QueueRow(entry: entry) { player.jump(toEntry: entry.id) }
                }
                .onMove { player.moveRemaining(fromOffsets: $0, toOffset: $1) }
                .onDelete { player.removeRemaining(atOffsets: $0) }
            }

            if queue.upcoming.isEmpty {
                Text(queue.repeatMode == .off
                     ? "Nothing else queued. Playback stops after this song."
                     : "Repeat is on: the list starts again after this song.")
                    .font(.subheadline)
                    .foregroundStyle(DS.textOnGlass2)
                    .queueRowStyle(top: 16, bottom: 8)
            } else {
                Text("Hold and drag to reorder · swipe left to remove")
                    .font(.footnote)
                    .foregroundStyle(DS.text3)
                    .frame(maxWidth: .infinity)
                    .queueRowStyle(top: 14, bottom: 12)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 0, for: .scrollContent)
        .mask(BottomFadeMask())
    }
}

private extension View {
    func queueRowStyle(top: CGFloat, bottom: CGFloat) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: NowPlayingView.inset - 8, bottom: bottom, trailing: NowPlayingView.inset - 8))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

private struct QueueNowPlayingRow: View {
    let model: AppModel
    @State private var taps = 0

    var body: some View {
        let player = model.player
        VStack(spacing: DS.Space.m) {
            HStack(spacing: DS.Space.m) {
                if let item = player.currentItem {
                    ArtworkView(source: ArtworkSource(item), cornerRadius: 8)
                        .frame(width: 56, height: 56)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Now playing").dsEyebrow(DS.textOnGlass2)
                    Text(player.currentItem?.title ?? "Nothing playing")
                        .font(.headline)
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                    if let item = player.currentItem {
                        Text(item.displayArtist)
                            .font(.subheadline)
                            .foregroundStyle(DS.textOnGlass2)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    taps += 1
                    player.togglePlayPause(source: "queue")
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2)
                        .frame(width: DS.Size.minTap, height: DS.Size.minTap)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                Button {
                    taps += 1
                    player.next(source: "queue")
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.title2)
                        .frame(width: DS.Size.minTap, height: DS.Size.minTap)
                        .contentShape(Rectangle())
                }
                .disabled(!player.canGoNext)
                .accessibilityLabel("Next")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.white)

            ProgressView(value: player.progress)
                .progressViewStyle(.linear)
                .tint(Color.white.opacity(0.85))
                .accessibilityLabel("Track progress")
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: taps)
    }
}

private struct QueueControls: View {
    let model: AppModel

    var body: some View {
        let player = model.player
        let queue = player.queue
        HStack(spacing: DS.Space.s) {
            capsule(
                title: "Shuffle",
                systemImage: "shuffle",
                isOn: queue.isShuffled
            ) {
                player.setShuffle(!queue.isShuffled)
            }
            if queue.isShuffled {
                capsule(title: "Reshuffle", systemImage: "arrow.clockwise", isOn: false) {
                    withAnimation { player.reshuffle() }
                }
            }
            capsule(
                title: queue.repeatMode == .one ? "Repeat one" : "Repeat",
                systemImage: queue.repeatMode == .one ? "repeat.1" : "repeat",
                isOn: queue.repeatMode != .off
            ) {
                player.cycleRepeatMode()
            }
            Spacer(minLength: 0)
        }
    }

    private func capsule(title: String, systemImage: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(isOn ? DS.accentInk : DS.text1)
                .padding(.horizontal, 14)
                .frame(minHeight: DS.Size.minTap)
                .background(isOn ? DS.accent : Color.white.opacity(0.09), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(isOn ? 0 : 0.1), lineWidth: 0.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct SleepRow: View {
    let model: AppModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let timer = model.sleepTimer
            Button {
                model.ui.isSleepTimerPresented = true
            } label: {
                HStack(spacing: DS.Space.s) {
                    Image(systemName: "moon.fill")
                        .foregroundStyle(timer.isActive ? DS.accent : DS.text1)
                    Text("Sleep timer")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DS.text1)
                    Spacer(minLength: DS.Space.s)
                    Text(SleepTimerSheet.statusText(timer: timer, now: context.date))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(DS.textOnGlass2)
                        .lineLimit(1)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DS.text3)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

private struct QueueSectionHeader: View {
    let title: String
    let aux: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: DS.Space.s)
            Text(aux)
                .font(.subheadline)
                .foregroundStyle(DS.textOnGlass2)
                .lineLimit(1)
            if let actionTitle, let action {
                Text("·").foregroundStyle(DS.textOnGlass2)
                Button(actionTitle, action: action)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.white)
                    .buttonStyle(.plain)
                    .frame(minHeight: DS.Size.minTap)
            }
        }
    }
}

private struct QueueRow: View {
    let entry: QueueEntry<VideoItem>
    let onTap: () -> Void

    var body: some View {
        SongRow(item: entry.item, artSize: 44) {
            Image(systemName: "line.3.horizontal")
                .font(.body)
                .foregroundStyle(DS.text3)
                .frame(width: 32, height: DS.Size.minTap)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityAction(named: "Play now", onTap)
        .listRowInsets(EdgeInsets(top: 2, leading: NowPlayingView.inset - 8, bottom: 2, trailing: NowPlayingView.inset - 8))
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(Color.white.opacity(0.08))
    }
}
