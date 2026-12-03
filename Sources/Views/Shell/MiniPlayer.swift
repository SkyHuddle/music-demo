import SwiftUI

/// The mini-player in `.tabViewBottomAccessory` (the system draws the Liquid Glass container).
/// Circular artwork with a thin capri progress ring, single-line title/artist (truncated, never a
/// marquee), play/pause and next always present. Tap opens Now Playing; a horizontal swipe changes
/// track. Inline placement (tab bar minimised) drops the subtitle and shrinks the artwork.
struct MiniPlayer: View {
    let model: AppModel
    /// Passed in explicitly: the accessory is hosted by the system and doesn't see the
    /// environment values set at the root.
    let solidSurfaces: Bool

    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    @State private var playTaps = 0
    @State private var skipTaps = 0

    private var isInline: Bool {
        if case .inline? = placement { return true }
        return false
    }

    var body: some View {
        let player = model.player
        let item = player.currentItem
        HStack(spacing: isInline ? 8 : 10) {
            ZStack {
                if let item {
                    ArtworkView(source: ArtworkSource(item), cornerRadius: 100, showsHairline: false)
                        .padding(isInline ? 2.5 : 3.5)
                }
                ProgressRing(progress: player.progress, lineWidth: isInline ? 2 : 2.5)
            }
            .frame(width: isInline ? 30 : 40, height: isInline ? 30 : 40)

            VStack(alignment: .leading, spacing: 1) {
                Text(item?.title ?? "")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DS.text1)
                    .lineLimit(1)
                if !isInline, let subtitle = subtitle(for: item) {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(DS.textOnGlass2)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                playTaps += 1
                player.togglePlayPause(source: "mini_player")
            } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: DS.Size.minTap, height: DS.Size.minTap)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")

            Button {
                skipTaps += 1
                player.next(source: "mini_player")
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title3)
                    .frame(width: DS.Size.minTap, height: DS.Size.minTap)
                    .contentShape(Rectangle())
            }
            .disabled(!player.canGoNext)
            .accessibilityLabel("Next")
        }
        .buttonStyle(.plain)
        .foregroundStyle(DS.text1)
        .padding(.leading, isInline ? 4 : 6)
        .padding(.trailing, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // Reduce glass / Reduce Transparency: a solid surface over the system's glass capsule.
            if solidSurfaces {
                Capsule()
                    .fill(DS.solidGlass)
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            model.ui.openNowPlaying()
        }
        .gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    let dx = value.translation.width
                    guard abs(dx) > abs(value.translation.height) * 1.5, abs(dx) > 50 else { return }
                    skipTaps += 1
                    if dx < 0 {
                        player.next(source: "mini_player_swipe")
                    } else {
                        player.previous(source: "mini_player_swipe")
                    }
                }
        )
        .sensoryFeedback(.impact(weight: .light), trigger: playTaps)
        .sensoryFeedback(.selection, trigger: skipTaps)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open Now Playing") {
            model.ui.openNowPlaying()
        }
    }

    private func subtitle(for item: VideoItem?) -> String? {
        guard let item else { return nil }
        let parts = [item.displayArtist, item.album ?? ""].filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
