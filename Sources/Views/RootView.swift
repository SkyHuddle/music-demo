import SwiftUI

enum AppTab: String, Hashable {
    case search, coverage, log
}

/// App shell. The Stage (the one YouTube player) sits above the TabView at the root and is never
/// removed or covered, so switching tabs never tears the player down. The TabView uses iOS 26
/// system components (search-role tab, bottom accessory) which get Liquid Glass automatically.
struct RootView: View {

    let model: AppModel

    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: AppTab = .search

    init(model: AppModel) {
        self.model = model
        #if DEBUG
        // CI screenshots: -initialTab search|coverage|log, or Search for -demoQuery (see DebugLaunchOptions).
        if let tab = DebugLaunchOptions.current.launchTab.flatMap(AppTab.init(rawValue:)) {
            _selectedTab = State(initialValue: tab)
        }
        #endif
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                StageView(
                    controller: model.player,
                    videoHeight: StageView.videoHeight(forContainerWidth: geometry.size.width)
                )

                TabView(selection: $selectedTab) {
                    Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                        SearchView(search: model.search, player: model.player)
                    }
                    Tab("Coverage", systemImage: "chart.bar.xaxis", value: AppTab.coverage) {
                        CoverageView(runner: model.coverage)
                    }
                    Tab("Log", systemImage: "list.bullet.rectangle", value: AppTab.log) {
                        LogView(log: model.log, experiment: model.backgroundExperiment) // BackgroundExperiment
                    }
                }
                // iOS 26.0 API (verified: View.tabViewBottomAccessory(content:)). The
                // isEnabled: variant is 26.1+, so the accessory is always present here.
                .tabViewBottomAccessory {
                    NowPlayingAccessory(controller: model.player)
                }
                .tabBarMinimizeBehavior(.onScrollDown)
            }
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase, initial: true) { _, newPhase in
            model.scenePhaseChanged(to: AppScenePhase(newPhase))
        }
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
