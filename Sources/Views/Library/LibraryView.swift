import SwiftUI

private enum LibrarySegment: String, Hashable {
    case playlists, songs
}

/// Library (E3, E13, E17): pinned row, Playlists | Songs, sort menu, list/grid toggle, calm empty
/// state with no account wall.
struct LibraryView: View {
    let model: AppModel

    @State private var segment: LibrarySegment = .playlists
    @State private var playlistSort: PlaylistSort = .recentlyPlayed
    @State private var songSort: TrackSort = .recentlyAdded
    @State private var isNamingPlaylist = false
    @State private var newPlaylistName = ""

    var body: some View {
        @Bindable var ui = model.ui
        NavigationStack(path: $ui.libraryPath) {
            content
                .background(DS.base)
                .navigationTitle("Library")
                .toolbarTitleDisplayMode(.inlineLarge)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            newPlaylistName = ""
                            isNamingPlaylist = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("New playlist")
                        Button {
                            ui.isSettingsPresented = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Settings")
                    }
                }
                .navigationDestination(for: LibraryRoute.self) { route in
                    PlaylistDetailView(model: model, route: route)
                }
                .alert("New playlist", isPresented: $isNamingPlaylist) {
                    TextField("Name", text: $newPlaylistName)
                    Button("Cancel", role: .cancel) {}
                    Button("Create") {
                        let id = model.library.createPlaylist(name: newPlaylistName)
                        ui.libraryPath.append(.playlist(id))
                    }
                }
        }
        // Toolbar glyphs stay white; capri is reserved for state.
        .tint(DS.text1)
    }

    @ViewBuilder
    private var content: some View {
        let library = model.library
        if library.isEmpty {
            ScrollView {
                LibraryEmptyState(model: model) {
                    newPlaylistName = ""
                    isNamingPlaylist = true
                }
                .padding(.top, DS.Space.xl)
                .padding(.bottom, DS.Space.xl)
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.l) {
                    PinnedRow(model: model, inLibrary: true)

                    SegmentedPill(
                        options: [
                            .init(value: LibrarySegment.playlists, title: "Playlists"),
                            .init(value: LibrarySegment.songs, title: "Songs"),
                        ],
                        selection: $segment
                    )
                    .padding(.horizontal, DS.gutter)

                    toolsRow
                        .padding(.horizontal, DS.gutter)

                    if segment == .playlists {
                        playlistsSection
                    } else {
                        songsSection
                    }
                }
                .padding(.bottom, DS.Space.xl)
            }
        }
    }

    private var toolsRow: some View {
        @Bindable var ui = model.ui
        return HStack {
            Menu {
                if segment == .playlists {
                    Picker("Sort by", selection: $playlistSort) {
                        ForEach(PlaylistSort.allCases) { Text($0.label).tag($0) }
                    }
                } else {
                    Picker("Sort by", selection: $songSort) {
                        ForEach(TrackSort.allCases.filter { $0 != .custom }) { Text($0.label).tag($0) }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.arrow.down")
                    Text(segment == .playlists ? playlistSort.label : songSort.label)
                        .lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DS.text2)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(DS.raised, in: Capsule())
                .overlay(Capsule().strokeBorder(DS.hairline, lineWidth: 0.5))
                .frame(minHeight: DS.Size.minTap)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Sort")
            Spacer()
            if segment == .playlists {
                SegmentedPill(
                    options: [
                        .init(value: LibraryLayout.list, title: "List", systemImage: "list.bullet"),
                        .init(value: LibraryLayout.grid, title: "Grid", systemImage: "square.grid.2x2"),
                    ],
                    selection: $ui.libraryLayout,
                    iconOnly: true
                )
                .fixedSize()
            }
        }
    }

    @ViewBuilder
    private var playlistsSection: some View {
        let library = model.library
        let playlists = library.sortedPlaylists(playlistSort)
        if playlists.isEmpty {
            Text("No playlists yet. Tap + to make one, or add songs from Search.")
                .font(.subheadline)
                .foregroundStyle(DS.text2)
                .padding(.horizontal, DS.gutter)
        } else if model.ui.libraryLayout == .grid {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Space.m, alignment: .top), count: 3), spacing: DS.Space.l) {
                ForEach(playlists) { playlist in
                    Button {
                        model.ui.libraryPath.append(.playlist(playlist.id))
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            CollageArtwork(sources: library.items(in: playlist).map(ArtworkSource.init), fallbackSeed: playlist.name, cornerRadius: DS.Radius.tile)
                                .aspectRatio(1, contentMode: .fit)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(playlist.name)
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(isPlaying(playlist) ? DS.accent : DS.text1)
                                    .lineLimit(1)
                                Text(songCount(playlist.entries.count))
                                    .font(.caption)
                                    .foregroundStyle(DS.text2)
                                    .lineLimit(1)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu { playlistMenu(playlist) }
                }
            }
            .padding(.horizontal, DS.gutter)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(playlists) { playlist in
                    Button {
                        model.ui.libraryPath.append(.playlist(playlist.id))
                    } label: {
                        PlaylistListRow(
                            playlist: playlist,
                            items: library.items(in: playlist),
                            isPlaying: isPlaying(playlist),
                            totalSeconds: library.totalSeconds(of: library.items(in: playlist))
                        )
                    }
                    .buttonStyle(.plain)
                    .contextMenu { playlistMenu(playlist) }
                    if playlist.id != playlists.last?.id {
                        Divider().overlay(DS.hairline).padding(.leading, DS.gutter + DS.Size.listArt + DS.Space.m)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var songsSection: some View {
        let songs = sortedSongs
        if songs.isEmpty {
            Text("Songs you like or add to playlists appear here.")
                .font(.subheadline)
                .foregroundStyle(DS.text2)
                .padding(.horizontal, DS.gutter)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, item in
                    SongRow(item: item, isCurrent: item.id == model.player.currentItem?.id) {
                        Menu {
                            TrackMenuItems(model: model, item: item)
                        } label: {
                            MoreGlyph()
                        }
                        .accessibilityLabel("More for \(item.title)")
                    }
                    .padding(.horizontal, DS.gutter)
                    .padding(.vertical, 4)
                    .onTapGesture {
                        model.play(songs, startAt: index, sourceName: "Songs")
                    }
                    .contextMenu { TrackMenuItems(model: model, item: item) }
                    if index < songs.count - 1 {
                        Divider().overlay(DS.hairline).padding(.leading, DS.gutter + DS.Size.rowArt + DS.Space.m)
                    }
                }
            }
        }
    }

    private var sortedSongs: [VideoItem] {
        let songs = model.library.allSongs
        switch songSort {
        case .title, .custom:
            return songs.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .artist:
            return songs.sorted { $0.channelTitle.localizedStandardCompare($1.channelTitle) == .orderedAscending }
        case .recentlyAdded:
            return songs
        }
    }

    @ViewBuilder
    private func playlistMenu(_ playlist: Playlist) -> some View {
        let items = model.library.items(in: playlist)
        Button {
            model.play(items, startAt: 0, sourceName: playlist.name, sourceID: playlist.id.uuidString)
        } label: {
            Label("Play", systemImage: "play.fill")
        }
        .disabled(items.isEmpty)
        Button {
            model.library.togglePin(.playlist(playlist.id))
        } label: {
            if model.library.isPinned(.playlist(playlist.id)) {
                Label("Unpin", systemImage: "pin.slash")
            } else {
                Label("Pin", systemImage: "pin")
            }
        }
        Button(role: .destructive) {
            let before = model.library.snapshot
            model.library.deletePlaylist(playlist.id)
            model.ui.showToast("Deleted “\(playlist.name)”", systemImage: "trash") { [library = model.library] in
                library.restore(before)
            }
        } label: {
            Label("Delete Playlist", systemImage: "trash")
        }
    }

    private func isPlaying(_ playlist: Playlist) -> Bool {
        model.player.queue.sourceID == playlist.id.uuidString && model.player.queue.current != nil
    }

    private func songCount(_ count: Int) -> String {
        count == 1 ? "1 song" : "\(count) songs"
    }
}

private struct PlaylistListRow: View {
    let playlist: Playlist
    let items: [VideoItem]
    let isPlaying: Bool
    let totalSeconds: Int

    var body: some View {
        HStack(spacing: DS.Space.m) {
            CollageArtwork(sources: items.map(ArtworkSource.init), fallbackSeed: playlist.name, cornerRadius: 8)
                .frame(width: DS.Size.listArt, height: DS.Size.listArt)
            VStack(alignment: .leading, spacing: 3) {
                Text(playlist.name)
                    .font(DS.Typo.rowTitle)
                    .foregroundStyle(isPlaying ? DS.accent : DS.text1)
                    .lineLimit(1)
                Text(subtitle)
                    .font(DS.Typo.rowSubtitle)
                    .foregroundStyle(DS.text2)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isPlaying {
                EqualizerBars(height: 14)
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(DS.text3)
        }
        .padding(.horizontal, DS.gutter)
        .padding(.vertical, DS.Space.s)
        .background(isPlaying ? DS.accentSoft.opacity(0.6) : Color.clear)
        .contentShape(Rectangle())
    }

    private var subtitle: String {
        let count = playlist.entries.count == 1 ? "1 song" : "\(playlist.entries.count) songs"
        return totalSeconds > 0 ? "\(count) · \(DurationText.long(seconds: totalSeconds))" : count
    }
}

/// E17: no account wall; create a playlist or go find a song.
private struct LibraryEmptyState: View {
    let model: AppModel
    let createPlaylist: () -> Void

    var body: some View {
        VStack(spacing: DS.Space.xl) {
            EmptyStateView(
                systemImage: "music.note",
                title: "Nothing here yet",
                message: "Save songs you find, or start a playlist. No account needed."
            ) { EmptyView() }

            VStack(spacing: DS.Space.m) {
                ActionCard(systemImage: "magnifyingglass", title: "Search for a song", subtitle: "Play anything, then save it here") {
                    model.ui.selectedTab = .search
                }
                ActionCard(systemImage: "plus", title: "Create a playlist", subtitle: "Name it now, fill it as you go", action: createPlaylist)
            }
            .padding(.horizontal, DS.gutter)

            Text("Your library stays on this device.")
                .font(.footnote)
                .foregroundStyle(DS.text3)
                .multilineTextAlignment(.center)
                .padding(.horizontal, DS.gutter)
        }
    }
}
