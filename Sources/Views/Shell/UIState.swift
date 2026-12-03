import Observation
import SwiftUI

enum AppTab: String, Hashable {
    case home, library, search
}

enum NowPlayingMode: String, Hashable, Sendable {
    case song, video
}

enum NowPlayingPane: Hashable, Sendable {
    case player, queue
}

enum LibraryRoute: Hashable, Sendable {
    case playlist(UUID)
    case liked
}

enum SettingsRoute: Hashable, Sendable {
    case coverage, log
}

enum LibraryLayout: String, Hashable, Sendable {
    case list, grid
}

struct AddToPlaylistRequest: Identifiable {
    let id = UUID()
    let items: [VideoItem]
}

struct ToastMessage: Identifiable {
    let id = UUID()
    let text: String
    var systemImage = "checkmark"
    var undo: (@MainActor () -> Void)?
}

/// Navigation and presentation state for the whole shell (one instance, owned by AppModel).
@MainActor
@Observable
final class UIState {

    var selectedTab: AppTab = .home
    var homePath: [LibraryRoute] = []
    var libraryPath: [LibraryRoute] = []
    var libraryLayout: LibraryLayout = .list

    // Now Playing (a root-level layer, so the one player view can be moved into it).
    private(set) var isNowPlayingPresented = false
    var nowPlayingMode: NowPlayingMode = .song
    var nowPlayingPane: NowPlayingPane = .player
    /// True once the open animation has finished (the player is only lifted on top after that).
    private(set) var isNowPlayingSettled = false
    var isNowPlayingDragging = false
    /// Global frame of the video slot inside Now Playing (video mode), reported by the slot view.
    var playerSlot: CGRect?

    var isSleepTimerPresented = false
    var isSettingsPresented = false
    var settingsDetent: PresentationDetent = .large
    var settingsPath: [SettingsRoute] = []
    var addToPlaylist: AddToPlaylistRequest?
    /// Set while a screen needs the bottom edge to itself (playlist edit mode).
    var hidesMiniPlayer = false

    private(set) var toast: ToastMessage?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var settleTask: Task<Void, Never>?

    // DEBUG screenshot states (set by launch arguments only).
    var debugPlaylistEditing = false
    var debugScrollToBottom = false

    /// The player view is lifted above Now Playing only while its slot is on screen and still.
    var isPlayerOnTop: Bool {
        isNowPlayingPresented && isNowPlayingSettled && !isNowPlayingDragging
            && nowPlayingMode == .video && nowPlayingPane == .player && playerSlot != nil
    }

    func openNowPlaying(mode: NowPlayingMode? = nil, animated: Bool = true) {
        if let mode { nowPlayingMode = mode }
        nowPlayingPane = .player
        guard !isNowPlayingPresented else { return }
        if animated {
            isNowPlayingSettled = false
            withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) {
                isNowPlayingPresented = true
            }
            settleTask?.cancel()
            settleTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled else { return }
                self?.isNowPlayingSettled = true
            }
        } else {
            isNowPlayingPresented = true
            isNowPlayingSettled = true
        }
    }

    func closeNowPlaying() {
        settleTask?.cancel()
        isNowPlayingSettled = false
        isNowPlayingDragging = false
        withAnimation(.spring(response: 0.38, dampingFraction: 0.92)) {
            isNowPlayingPresented = false
        }
    }

    func showToast(_ text: String, systemImage: String = "checkmark", undo: (@MainActor () -> Void)? = nil) {
        withAnimation(.snappy) {
            toast = ToastMessage(text: text, systemImage: systemImage, undo: undo)
        }
        toastTask?.cancel()
        let seconds: Double = undo == nil ? 2.5 : 5
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.dismissToast()
        }
    }

    func dismissToast() {
        withAnimation(.snappy) {
            toast = nil
        }
    }

    /// Coverage runs load videos in the visible player: show it above a half-height sheet.
    func revealPlayerForCoverage() {
        settingsDetent = .medium
        openNowPlaying(mode: .video)
    }
}
