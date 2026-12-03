import SwiftUI
import UIKit

/// Developer screen (Settings > Developer), pushed inside the Settings navigation stack.
struct CoverageView: View {

    let runner: CoverageRunner
    /// Called when a run starts: the shell shows the player (Now Playing, video) above the sheet.
    var onRunStarted: () -> Void = {}

    var body: some View {
        Group {
            List {
                Section {
                    controls
                } footer: {
                    Text("Loads up to \(runner.maxVideos) US most-popular music videos (videos.list chart=mostPopular, 1 quota unit per 50) one by one, muted, in the visible player. Leaving the app cancels the run.")
                }

                if runner.summary.total > 0 {
                    Section("Tally") {
                        SummaryView(summary: runner.summary, planned: runner.plannedTotal)
                    }
                }

                if !runner.results.isEmpty {
                    Section("Results (newest first)") {
                        ForEach(runner.results.reversed()) { result in
                            CoverageResultRow(result: result)
                        }
                    }
                }
            }
            .navigationTitle("Coverage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if let url = runner.csvURL {
                        ShareLink(item: url) {
                            Label("Export CSV", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .tint(DS.accent)
        // A full run takes ~10-20 minutes; keep the screen awake so auto-lock doesn't cancel it.
        .onChange(of: runner.isRunning) { _, running in
            UIApplication.shared.isIdleTimerDisabled = running
        }
    }

    @ViewBuilder
    private var controls: some View {
        if !runner.hasAPIKey {
            Label("YouTube API key missing — see the Search tab.", systemImage: "key.slash")
                .foregroundStyle(.orange)
        }
        if runner.isRunning {
            Button(role: .destructive) {
                runner.cancel(reason: "user")
            } label: {
                Label("Cancel coverage test", systemImage: "stop.circle")
            }
        } else {
            Button {
                runner.start()
                onRunStarted()
            } label: {
                Label("Run coverage test", systemImage: "play.circle")
            }
            .disabled(!runner.hasAPIKey)
        }
        statusRow
    }

    @ViewBuilder
    private var statusRow: some View {
        switch runner.status {
        case .idle:
            Text("Not run yet.").foregroundStyle(.secondary)
        case .fetching(let page):
            HStack {
                ProgressView()
                Text("Fetching chart page \(page)…")
            }
        case .testing(let index, let total):
            VStack(alignment: .leading) {
                ProgressView(value: Double(index - 1), total: Double(max(total, 1)))
                Text("Testing \(index) of \(total)…").font(.footnote.monospacedDigit())
            }
        case .finished:
            Text("Finished. \(runner.quotaUnitsUsed) quota unit(s) used.").foregroundStyle(.green)
        case .cancelled(let reason):
            Text("Cancelled (\(reason)). Partial results below.").foregroundStyle(.orange)
        case .failed(let message):
            Text(message).foregroundStyle(.red).font(.footnote)
        }
    }
}

private struct SummaryView: View {
    let summary: CoverageSummary
    let planned: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            row("Tested", "\(summary.total) / \(planned)")
            row("Playable", "\(summary.playable)  (\(pct(summary.playablePercent)))")
            row("API embeddable but failed", "\(summary.apiEmbeddableButFailed)  (\(pct(summary.apiEmbeddableButFailedPercent)) of all; \(pct(summary.apiEmbeddableFailureRate)) of API-embeddable)")
            row("API not embeddable", "\(summary.apiNotEmbeddable)  (played anyway: \(summary.apiNotEmbeddableButPlayed))")
            row("API region-blocked (US)", "\(summary.apiRegionBlocked)")
            row("Timeouts / load failures", "\(summary.timeouts) / \(summary.loadFailures)")
            if !summary.errorCodeCounts.isEmpty {
                Divider()
                ForEach(summary.sortedErrorCodes) { entry in
                    row("Error \(entry.code) (\(IFrameErrorCode.name(for: entry.code)))", "\(entry.count)")
                }
            }
        }
        .font(.footnote.monospacedDigit())
        .padding(12)
        // iOS 26 Liquid Glass (verified API).
        .glassEffect(.regular, in: .rect(cornerRadius: 14))
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).multilineTextAlignment(.trailing)
        }
    }

    private func pct(_ value: Double) -> String {
        String(format: "%.1f%%", value)
    }
}

private struct CoverageResultRow: View {
    let result: CoverageResult

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(result.index)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 32, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title).font(.footnote).lineLimit(1)
                Text("\(result.videoID) · api_embeddable=\(result.apiEmbeddable.map { $0 ? "true" : "false" } ?? "nil")")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Text(outcomeText)
                .font(.caption.monospaced())
                .foregroundStyle(result.outcome.isPlayable ? Color.green : Color.orange)
        }
    }

    private var outcomeText: String {
        switch result.outcome {
        case .playing(let s): return String(format: "play %.1fs", s)
        case .error(let code): return "err \(code)"
        case .timeout: return "timeout"
        case .loadFailed: return "load fail"
        }
    }
}
