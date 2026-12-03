import SwiftUI

struct LogView: View {

    let log: EventLog
    @Bindable var experiment: BackgroundExperiment // BackgroundExperiment

    /// Developer screen (Settings > Developer), pushed inside the Settings navigation stack.
    var body: some View {
        Group {
            List {
                // BackgroundExperiment: settings toggle (default ON).
                Section {
                    Toggle("Keep playing in background", isOn: $experiment.isEnabled)
                    if let outcome = experiment.lastOutcome {
                        Text("Last auto-resume: \(outcome)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Background experiment")
                } footer: {
                    Text("Experiment only. When on, if the player pauses within ~3 s of leaving the app and you didn't pause it, the app calls play() up to 3 times. YouTube's API policies do not permit background playback; this build is for measurement on your own device.")
                }

                Section {
                    ForEach(log.entries.reversed()) { entry in
                        Text(entry.line)
                            .font(.system(.caption2, design: .monospaced))
                            .textSelection(.enabled)
                    }
                } header: {
                    Text("Events: \(log.entries.count) in view, newest first")
                } footer: {
                    Text("Full history: \(log.fileURL.lastPathComponent) in the app's Documents folder (Export shares the whole file).")
                }
            }
            .listStyle(.plain)
            .navigationTitle("Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear", role: .destructive) {
                        log.clearInMemory()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: log.fileURL) {
                        Label("Export log", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
    }
}
