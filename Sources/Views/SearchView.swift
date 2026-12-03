import SwiftUI

enum SearchFilter: String, CaseIterable, Identifiable {
    case all, songs, videos, live, covers
    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All"
        case .songs: return "Songs"
        case .videos: return "Videos"
        case .live: return "Live"
        case .covers: return "Covers & edits"
        }
    }

    var systemImage: String? {
        switch self {
        case .videos: return "play.rectangle"
        default: return nil
        }
    }

    func matches(_ badges: [VersionBadge]) -> Bool {
        switch self {
        case .all: return true
        case .songs: return !badges.contains(.video) && !badges.contains(.live)
        case .videos: return badges.contains(.video)
        case .live: return badges.contains(.live)
        case .covers: return badges.contains(.cover) || badges.contains(.spedUp)
        }
    }
}

/// Search (E2). The real search is unchanged underneath: it runs only when the user submits
/// (search.list costs 100 quota units). Results are ranked official-first, filtered locally.
struct SearchView: View {
    let model: AppModel

    @State private var filter: SearchFilter = .all

    var body: some View {
        @Bindable var search = model.search
        NavigationStack {
            content
                .background(DS.base)
                .navigationTitle("Search")
                .toolbarTitleDisplayMode(.inlineLarge)
                .searchable(text: $search.query, prompt: "Songs, artists, videos")
                // Only on submit - never per keystroke (search.list = 100 quota units).
                .onSubmit(of: .search) {
                    filter = .all
                    search.submit()
                }
        }
        .tint(DS.text1)
    }

    @ViewBuilder
    private var content: some View {
        let search = model.search
        if !search.hasAPIKey && search.results.isEmpty {
            MissingAPIKeyView()
        } else if search.isLoading {
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if search.results.isEmpty {
            ScrollView {
                VStack(spacing: DS.Space.l) {
                    if let error = search.errorMessage {
                        ErrorCard(message: error)
                    }
                    EmptyStateView(
                        systemImage: "magnifyingglass",
                        title: search.lastSubmittedQuery == nil ? "Find a song" : "No results",
                        message: search.lastSubmittedQuery == nil
                            ? "Type a song or artist and press Search. Official versions are listed first."
                            : "Nothing matched “\(search.lastSubmittedQuery ?? "")”. Try fewer words."
                    ) { EmptyView() }
                    .padding(.top, 60)
                }
                .padding(.horizontal, DS.gutter)
            }
            .scrollDismissesKeyboard(.immediately)
        } else {
            results
        }
    }

    private var results: some View {
        let search = model.search
        let ranked = VersionBadge.rankOfficialFirst(search.results) { $0.versionBadges }
        let filtered = ranked.filter { filter.matches($0.versionBadges) }
        let top = filter == .all ? filtered.first : nil
        let rest = top == nil ? filtered : Array(filtered.dropFirst())
        let currentID = model.player.currentItem?.id
        let source = search.lastSubmittedQuery.map { "Search: \($0)" } ?? "Search"

        return List {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DS.Space.s) {
                    ForEach(SearchFilter.allCases) { option in
                        Chip(title: option.title, systemImage: option.systemImage, isSelected: filter == option) {
                            withAnimation(.snappy) { filter = option }
                        }
                    }
                }
                .padding(.horizontal, DS.gutter)
            }
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if let error = search.errorMessage {
                ErrorCard(message: error)
                    .searchRowStyle(top: 4, bottom: 4)
            }

            if let top {
                TopResultCard(item: top, isCurrent: top.id == currentID) {
                    model.play(filtered, startAt: 0, sourceName: source)
                }
                .contextMenu { TrackMenuItems(model: model, item: top) }
                .searchRowStyle(top: 8, bottom: 8)
            }

            SectionHeader(
                title: top == nil ? "Results" : "Other versions",
                trailing: "\(filtered.count) of \(search.results.count)"
            )
            .searchRowStyle(top: 14, bottom: 4)

            if rest.isEmpty {
                Text("No \(filter.title.lowercased()) in these results.")
                    .font(.subheadline)
                    .foregroundStyle(DS.text2)
                    .searchRowStyle(top: 8, bottom: 8)
            }

            ForEach(rest) { item in
                let index = filtered.firstIndex(of: item) ?? 0
                SongRow(item: item, isCurrent: item.id == currentID, titleLineLimit: 2) {
                    Menu {
                        TrackMenuItems(model: model, item: item)
                    } label: {
                        MoreGlyph()
                    }
                    .accessibilityLabel("More for \(item.title)")
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    model.play(filtered, startAt: index, sourceName: source)
                }
                .accessibilityAction(named: "Play") {
                    model.play(filtered, startAt: index, sourceName: source)
                }
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    Button {
                        model.playNext(item)
                    } label: {
                        Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
                    }
                    .tint(DS.accent)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button {
                        model.addToQueue(item)
                    } label: {
                        Label("Add to Queue", systemImage: "text.line.last.and.arrowtriangle.forward")
                    }
                    .tint(Color(hex: 0x3A3A42))
                }
                .contextMenu { TrackMenuItems(model: model, item: item) }
                .searchRowStyle(top: 6, bottom: 6, isSongRow: true)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .contentMargins(.bottom, DS.Space.l, for: .scrollContent)
    }
}

private extension View {
    /// Song rows end in a 44 pt "•••" target, so they sit 8 pt closer to the edge (the glyph
    /// itself lands on the gutter). Cards and headers use the plain gutter and no separators.
    func searchRowStyle(top: CGFloat, bottom: CGFloat, isSongRow: Bool = false) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: DS.gutter, bottom: bottom, trailing: isSongRow ? DS.gutter - 8 : DS.gutter))
            .listRowBackground(DS.base)
            .listRowSeparatorTint(DS.hairline)
            .listRowSeparator(isSongRow ? .automatic : .hidden)
    }
}

/// The first official result, prominently (E2 "Top result").
private struct TopResultCard: View {
    let item: VideoItem
    let isCurrent: Bool
    let play: () -> Void

    var body: some View {
        let badges = item.versionBadges
        HStack(spacing: DS.Space.l) {
            ArtworkView(source: ArtworkSource(item), cornerRadius: 10)
                .frame(width: 76, height: 76)
            VStack(alignment: .leading, spacing: 4) {
                Text(badges.contains(.official) ? "Top result · Official" : "Top result")
                    .dsEyebrow()
                    .lineLimit(1)
                Text(item.title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(isCurrent ? DS.accent : DS.text1)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    ForEach(badges.prefix(2), id: \.self) { VersionBadgeView(badge: $0) }
                    Text([item.displayArtist, item.durationSeconds.map { ISO8601Duration.clockString(seconds: $0) } ?? ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(DS.text2)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: play) {
                Image(systemName: "play.fill")
                    .font(.title3)
                    .foregroundStyle(DS.accentInk)
                    .frame(width: 48, height: 48)
                    .background(DS.accent, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(item.isKnownNotEmbeddable)
            .accessibilityLabel("Play \(item.title)")
        }
        .padding(DS.Space.m)
        .dsCard()
    }
}

private struct ErrorCard: View {
    let message: String

    var body: some View {
        Label {
            Text(message).font(.footnote).foregroundStyle(DS.text1)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color(hex: 0xF2B45A))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Space.m)
        .dsCard()
    }
}

struct MissingAPIKeyView: View {
    var body: some View {
        ScrollView {
            EmptyStateView(
                systemImage: "key.slash",
                title: "Search isn't set up",
                message: "This build has no YouTube Data API key. Add YOUTUBE_API_KEY to Config/Secrets.xcconfig (local) or the repository secret (CI) and rebuild. Your library still works."
            ) { EmptyView() }
            .padding(.top, 80)
        }
        .background(DS.base)
    }
}
