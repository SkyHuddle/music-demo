import SwiftUI
import YouTubePlayerKit

/// App shell.
///
/// Layers (back to front): the one YouTube player view, the TabView (Home, Library, Search) with
/// the mini-player in its bottom accessory, Now Playing, toasts.
///
/// The player view is created once here and never removed (YouTubePlayerKit pauses when its view
/// is dismantled). It is moved, not recreated: while Now Playing shows the video, it is lifted
/// above Now Playing into the video slot's frame; otherwise it stays mounted behind the opaque tab
/// content (song mode shows artwork instead).
struct RootView: View {

    let model: AppModel

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        @Bindable var ui = model.ui
        ZStack {
            PlayerLayer(player: model.player.player, slot: ui.playerSlot, isRevealed: ui.isPlayerOnTop)
                .zIndex(ui.isPlayerOnTop ? 3 : 0)

            AppTabs(model: model)
                .zIndex(1)

            if ui.isNowPlayingPresented {
                NowPlayingView(model: model)
                    .transition(.move(edge: .bottom))
                    .zIndex(2)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = ui.toast {
                ToastView(toast: toast) { ui.dismissToast() }
                    .padding(.bottom, toastBottomPadding)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .environment(\.dsSolidSurfaces, reduceTransparency || model.settings.reduceGlass)
        .tint(DS.accent)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $ui.isSettingsPresented) {
            SettingsView(model: model)
                .presentationDetents([.medium, .large], selection: $ui.settingsDetent)
                .environment(\.dsSolidSurfaces, reduceTransparency || model.settings.reduceGlass)
        }
        .sheet(item: $ui.addToPlaylist) { request in
            AddToPlaylistSheet(model: model, request: request)
                .environment(\.dsSolidSurfaces, reduceTransparency || model.settings.reduceGlass)
        }
        .onChange(of: scenePhase, initial: true) { _, newPhase in
            model.scenePhaseChanged(to: AppScenePhase(newPhase))
        }
    }

    /// Above the tab bar and the mini-player (or Now Playing's bottom row).
    private var toastBottomPadding: CGFloat {
        if model.ui.isNowPlayingPresented { return 84 }
        return model.player.queue.current == nil ? 72 : 128
    }
}

/// The TabView: Home, Library and the search-role tab, with the mini-player accessory.
private struct AppTabs: View {
    let model: AppModel

    var body: some View {
        @Bindable var ui = model.ui
        TabView(selection: $ui.selectedTab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                HomeView(model: model)
            }
            Tab("Library", systemImage: "books.vertical.fill", value: AppTab.library) {
                LibraryView(model: model)
            }
            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                SearchView(model: model)
            }
        }
        .modifier(MiniPlayerAccessory(model: model))
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}

/// Shows the mini-player only when something is queued (normal mode).
private struct MiniPlayerAccessory: ViewModifier {
    let model: AppModel

    @Environment(\.dsSolidSurfaces) private var solidSurfaces

    private var isVisible: Bool {
        model.player.mode == .normal && model.player.queue.current != nil && !model.ui.hidesMiniPlayer
    }

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            // Keeps the TabView's identity stable while the accessory comes and goes.
            content.tabViewBottomAccessory(isEnabled: isVisible) {
                MiniPlayer(model: model, solidSurfaces: solidSurfaces)
                    .environment(\.dsSolidSurfaces, solidSurfaces)
            }
        } else {
            if isVisible {
                content.tabViewBottomAccessory {
                    MiniPlayer(model: model, solidSurfaces: solidSurfaces)
                    .environment(\.dsSolidSurfaces, solidSurfaces)
                }
            } else {
                content
            }
        }
    }
}

/// Hosts the single YouTubePlayerView for the app's lifetime and moves it to `slot` (global
/// coordinates) while revealed. When not revealed it sits, full width at 16:9, behind the opaque
/// tab content and ignores touches.
private struct PlayerLayer: View {
    let player: YouTubePlayer
    let slot: CGRect?
    let isRevealed: Bool

    var body: some View {
        GeometryReader { proxy in
            let container = proxy.frame(in: .global)
            let parked = CGRect(x: container.minX, y: container.minY + 120, width: container.width, height: container.width * 9 / 16)
            let frame = (isRevealed ? slot : nil) ?? parked
            YouTubePlayerView(player)
                .frame(width: frame.width, height: frame.height)
                .background(Color.black)
                .offset(x: frame.minX - container.minX, y: frame.minY - container.minY)
        }
        .ignoresSafeArea()
        .allowsHitTesting(isRevealed)
        .accessibilityHidden(!isRevealed)
    }
}

extension AppScenePhase {
    init(_ phase: ScenePhase) {
        switch phase {
        case .active: self = .active
        case .inactive: self = .inactive
        case .background: self = .background
        @unknown default: self = .unknown
        }
    }
}
