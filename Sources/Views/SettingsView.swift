import SwiftUI

/// Settings (E15), a sheet from Home/Library. The measuring screens (Coverage, Log) live under
/// Developer now instead of being tabs.
struct SettingsView: View {
    let model: AppModel

    @Environment(\.dismiss) private var dismiss
    @State private var exportURL: URL?

    var body: some View {
        @Bindable var ui = model.ui
        @Bindable var settings = model.settings
        @Bindable var experiment = model.backgroundExperiment // BackgroundExperiment
        NavigationStack(path: $ui.settingsPath) {
            List {
                Section {
                    Toggle("Tint Now Playing from artwork", isOn: $settings.tintNowPlayingFromArtwork)
                    Toggle("Reduce glass", isOn: $settings.reduceGlass)
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("Reduce glass uses solid surfaces instead of glass for the mini-player, buttons and toasts. The system Reduce Transparency setting does the same everywhere.")
                }
                .listRowBackground(DS.raised)

                Section {
                    // BackgroundExperiment: the existing setting, reused.
                    Toggle(isOn: $experiment.isEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Background playback")
                            Text("Keeps playing when you leave the app or lock the screen")
                                .font(.footnote)
                                .foregroundStyle(DS.text2)
                        }
                    }
                } header: {
                    Text("Playback")
                } footer: {
                    Text("Experimental, for measuring on your own device. YouTube's API policies don't permit background playback of the embedded player.")
                }
                .listRowBackground(DS.raised)

                Section {
                    LabeledContent("Playlists", value: "\(model.library.playlists.count)")
                    LabeledContent("Liked songs", value: "\(model.library.snapshot.favourites.count)")
                    if let exportURL {
                        ShareLink(item: exportURL, preview: SharePreview("Library.json")) {
                            Label("Export library", systemImage: "square.and.arrow.up")
                                .foregroundStyle(DS.text1)
                        }
                    } else {
                        Label("Export library", systemImage: "square.and.arrow.up")
                            .foregroundStyle(DS.text3)
                    }
                } header: {
                    Text("Library")
                } footer: {
                    Text("Your library is stored on this device as JSON. Export shares a copy.")
                }
                .listRowBackground(DS.raised)

                Section {
                    NavigationLink(value: SettingsRoute.coverage) {
                        Label("Embed coverage test", systemImage: "chart.bar.xaxis")
                    }
                    NavigationLink(value: SettingsRoute.log) {
                        Label("Event log", systemImage: "list.bullet.rectangle")
                    }
                    LabeledContent("YouTube API key", value: model.hasAPIKey ? "Present" : "Missing")
                } header: {
                    Text("Developer")
                }
                .listRowBackground(DS.raised)

                Section {
                    LabeledContent("Version", value: AppConfig.appVersion)
                    NavigationLink {
                        AcknowledgementsView()
                    } label: {
                        Text("Acknowledgements")
                    }
                } header: {
                    Text("About")
                }
                .listRowBackground(DS.raised)
            }
            .listStyle(.insetGrouped)
            .tint(DS.accent)
            .scrollContentBackground(.hidden)
            .background(DS.base)
            .navigationTitle("Settings")
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .navigationDestination(for: SettingsRoute.self) { route in
                switch route {
                case .coverage:
                    CoverageView(runner: model.coverage) {
                        model.ui.revealPlayerForCoverage()
                    }
                case .log:
                    LogView(log: model.log, experiment: model.backgroundExperiment) // BackgroundExperiment
                }
            }
            .task {
                exportURL = try? model.library.exportFile()
            }
        }
    }
}

private struct AcknowledgementsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.l) {
                Text("YouTubePlayerKit by Sven Tiigi (MIT). Plays videos through the official YouTube IFrame player.")
                Text("Mini-player accessory and Now Playing layout techniques adapted from Beans Music by XIaodou0416 (MIT). See NOTICE.md in the source repository.")
            }
            .font(.body)
            .foregroundStyle(DS.text2)
            .padding(DS.gutter)
        }
        .background(DS.base)
        .navigationTitle("Acknowledgements")
        .navigationBarTitleDisplayMode(.inline)
    }
}
