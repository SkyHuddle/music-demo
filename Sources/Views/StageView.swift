import SwiftUI
import YouTubePlayerKit

/// The one and only player surface ("Stage"): full-width 16:9, hosted once in RootView.
///
/// - Never torn down: YouTubePlayerKit's representable pauses the player when its view is
///   dismantled, so this view must stay in the hierarchy for the app's lifetime.
/// - Size: full width minus 8 pt margins at 16:9. On the narrowest iPhone that runs iOS 26
///   (375 pt wide) that is 359 x 202 pt, i.e. never below the 200 x 200 pt-equivalent minimum
///   for the embedded player.
/// - Nothing is drawn on top of the video; status text sits below it.
struct StageView: View {

    let controller: PlayerController
    let videoHeight: CGFloat

    static let horizontalMargin: CGFloat = 8

    static func videoHeight(forContainerWidth width: CGFloat) -> CGFloat {
        max(0, width - 2 * horizontalMargin) * 9 / 16
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            YouTubePlayerView(controller.player)
                .frame(maxWidth: .infinity)
                .frame(height: videoHeight)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            StageStatusLine(controller: controller)
        }
        .padding(.horizontal, Self.horizontalMargin)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }
}

/// One line of live state under the video (never over it).
private struct StageStatusLine: View {
    let controller: PlayerController

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(dotColor)
                .frame(width: 8, height: 8)
            Text(controller.phase.logName)
                .font(.caption.monospaced())
            if let code = controller.lastErrorCode {
                Text("error \(code) · \(IFrameErrorCode.name(for: code))")
                    .font(.caption.monospaced())
                    .foregroundStyle(.orange)
            }
            Spacer(minLength: 4)
            Text(controller.currentItem?.title ?? "Nothing loaded — search and tap a result")
                .font(.caption)
                .lineLimit(1)
                .foregroundStyle(.secondary)
            if controller.mode == .coverage {
                Text("COVERAGE")
                    .font(.caption2.bold())
                    .foregroundStyle(.yellow)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        // iOS 26 Liquid Glass (verified: View.glassEffect(_:in:), Glass.regular).
        .glassEffect(.regular, in: .capsule)
    }

    private var dotColor: Color {
        switch controller.phase {
        case .playing: return .green
        case .buffering: return .yellow
        case .paused, .cued: return .gray
        case .ended: return .blue
        case .unstarted, .unknown: return controller.lastErrorCode == nil ? .gray : .red
        }
    }
}
