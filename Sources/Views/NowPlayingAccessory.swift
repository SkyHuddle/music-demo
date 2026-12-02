import SwiftUI

/// Compact now-playing bar shown via `.tabViewBottomAccessory` (iOS 26). The system renders the
/// accessory container in Liquid Glass; when the tab bar minimizes it moves inline, where we drop
/// the subtitle.
struct NowPlayingAccessory: View {

    let controller: PlayerController

    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    private var isInline: Bool {
        if case .inline? = placement { return true }
        return false
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(controller.currentItem?.title ?? "Nothing playing")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                if !isInline, let channel = controller.currentItem?.channelTitle, !channel.isEmpty {
                    Text(channel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Button {
                controller.togglePlayPause(source: "accessory")
            } label: {
                Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 32, height: 32)
            }
            .disabled(controller.currentItem == nil || controller.mode == .coverage)
            .accessibilityLabel(controller.isPlaying ? "Pause" : "Play")

            Button {
                controller.next(source: "accessory")
            } label: {
                Image(systemName: "forward.fill")
                    .font(.title3)
                    .frame(width: 32, height: 32)
            }
            .disabled(!controller.canGoNext)
            .accessibilityLabel("Next")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }
}
