import SwiftUI

struct SearchView: View {

    @Bindable var search: SearchModel
    let player: PlayerController

    var body: some View {
        NavigationStack {
            Group {
                // Without a key the list can only hold DEBUG sample rows (-demoResults).
                if search.hasAPIKey || !search.results.isEmpty {
                    resultsList
                } else {
                    MissingAPIKeyView()
                }
            }
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search.query, prompt: "Search music videos")
            // Only on submit - never per keystroke (search.list = 100 quota units).
            .onSubmit(of: .search) {
                search.submit()
            }
        }
    }

    private var resultsList: some View {
        List {
            if let error = search.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            ForEach(Array(search.results.enumerated()), id: \.element.id) { index, item in
                Button {
                    player.play(items: search.results, startAt: index)
                } label: {
                    SearchResultRow(item: item, isCurrent: player.currentItem?.id == item.id)
                }
                .buttonStyle(.plain)
            }
            if !search.results.isEmpty {
                Text(search.hasAPIKey
                     ? "Searches this session: \(search.apiSearchesThisSession) (100 quota units each; repeat queries are served from cache)."
                     : "Sample rows (debug build without an API key).")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.plain)
        .overlay {
            if search.isLoading {
                ProgressView()
            } else if search.results.isEmpty && search.errorMessage == nil {
                ContentUnavailableView(
                    "Search music videos",
                    systemImage: "music.note",
                    description: Text("Type a query and press Search. Tapping a result plays it and queues the rest.")
                )
            }
        }
    }
}

struct SearchResultRow: View {
    let item: VideoItem
    let isCurrent: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            AsyncImage(url: item.thumbnailURL) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                Color.gray.opacity(0.2)
            }
            .frame(width: 96, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.subheadline.weight(isCurrent ? .bold : .regular))
                    .lineLimit(2)
                Text(item.channelTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if let seconds = item.durationSeconds {
                        Text(ISO8601Duration.clockString(seconds: seconds))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    if item.isKnownNotEmbeddable {
                        TagBadge(text: "Not embeddable", color: .red)
                    } else if item.embeddable == nil {
                        TagBadge(text: "Embeddable?", color: .gray)
                    }
                    if item.regionRestriction?.isBlocked(in: AppConfig.coverageRegionCode) == true {
                        TagBadge(text: "Region-blocked (\(AppConfig.coverageRegionCode))", color: .orange)
                    }
                }
            }
            Spacer(minLength: 0)
            if isCurrent {
                Image(systemName: "speaker.wave.2.fill")
                    .foregroundStyle(.tint)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        // Non-embeddable results stay tappable (to observe the player's error) but are greyed.
        .opacity(item.isKnownNotEmbeddable ? 0.45 : 1)
    }
}

struct TagBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.25), in: Capsule())
            .foregroundStyle(color)
    }
}

struct MissingAPIKeyView: View {
    var body: some View {
        ContentUnavailableView {
            Label("YouTube API key missing", systemImage: "key.slash")
        } description: {
            Text("""
            This build has no YouTube Data API key, so Search and Coverage are disabled.
            Local builds: put YOUTUBE_API_KEY = <key> in Config/Secrets.xcconfig (no quotes).
            CI builds: set the YOUTUBE_API_KEY repository secret and re-run the workflow.
            """)
        }
    }
}
