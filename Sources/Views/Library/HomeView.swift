import SwiftUI

/// Home (E1): Jump back in (recently played and pins), Pinned, Recently played, and a clearly
/// labelled "From your library" section. Uses only local library data: never the search quota.
struct HomeView: View {
    let model: AppModel

    var body: some View {
        @Bindable var ui = model.ui
        NavigationStack(path: $ui.homePath) {
            HomeContent(model: model)
                .background(DS.base)
                .navigationTitle(Self.greeting(for: Date()))
                .toolbarTitleDisplayMode(.inlineLarge)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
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
        }
        // Toolbar glyphs stay white; capri is reserved for state.
        .tint(DS.text1)
    }

    static func greeting(for date: Date) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: return "Good morning"
        case 12..<18: return "Good afternoon"
        default: return "Good evening"
        }
    }
}

/// One tile in "Jump back in" / one pin.
enum HomeShortcut: Identifiable, Hashable {
    case liked
    case playlist(Playlist)
    case track(VideoItem)

    var id: String {
        switch self {
        case .liked: return "liked"
        case .playlist(let playlist): return "p-" + playlist.id.uuidString
        case .track(let item): return "t-" + item.id
        }
    }
}

private struct HomeContent: View {
    let model: AppModel

    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        let library = model.library
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.subheadline)
                    .foregroundStyle(DS.text2)
                    .padding(.horizontal, DS.gutter)
                    .padding(.top, -8)

                if library.isEmpty {
                    HomeEmptyState(model: model)
                } else {
                    let jumpBack = jumpBackIn
                    if !jumpBack.isEmpty {
                        VStack(alignment: .leading, spacing: DS.Space.m) {
                            SectionHeader(title: "Jump back in")
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                                ForEach(jumpBack) { shortcut in
                                    JumpBackTile(model: model, shortcut: shortcut)
                                }
                            }
                        }
                        .padding(.horizontal, DS.gutter)
                    }

                    PinnedRow(model: model)

                    let recent = Array(library.recentTracks.prefix(6))
                    if !recent.isEmpty {
                        VStack(alignment: .leading, spacing: DS.Space.xs) {
                            SectionHeader(title: "Recently played")
                            ForEach(Array(recent.enumerated()), id: \.element.id) { index, item in
                                SongRow(item: item, isCurrent: item.id == model.player.currentItem?.id) {
                                    Menu {
                                        TrackMenuItems(model: model, item: item)
                                    } label: {
                                        MoreGlyph()
                                    }
                                    .accessibilityLabel("More for \(item.title)")
                                }
                                .onTapGesture {
                                    model.play(recent, startAt: index, sourceName: "Recently played")
                                }
                                .contextMenu { TrackMenuItems(model: model, item: item) }
                                if index < recent.count - 1 {
                                    Divider().overlay(DS.hairline).padding(.leading, DS.Size.rowArt + DS.Space.m)
                                }
                            }
                        }
                        .padding(.horizontal, DS.gutter)
                    }

                    FromYourLibrary(model: model)
                }
            }
            .padding(.bottom, DS.Space.xl)
        }
        .scrollPosition($position)
        .task {
            guard model.ui.debugScrollToBottom else { return }
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(.easeInOut(duration: 0.8)) {
                position.scrollTo(edge: .bottom)
            }
        }
    }

    /// Up to four: recently played playlists and songs, then pins.
    private var jumpBackIn: [HomeShortcut] {
        let library = model.library
        var result: [HomeShortcut] = []
        var seen = Set<String>()
        func add(_ shortcut: HomeShortcut) {
            guard result.count < 4, seen.insert(shortcut.id).inserted else { return }
            result.append(shortcut)
        }
        for recent in library.snapshot.recents {
            switch recent.kind {
            case .playlist:
                if let id = UUID(uuidString: recent.id), let playlist = library.playlist(id) { add(.playlist(playlist)) }
            case .track:
                if let item = library.item(recent.id) { add(.track(item)) }
            }
        }
        for pin in library.snapshot.pins {
            switch pin {
            case .liked: add(.liked)
            case .playlist(let id): if let playlist = library.playlist(id) { add(.playlist(playlist)) }
            }
        }
        return result
    }
}

private struct JumpBackTile: View {
    let model: AppModel
    let shortcut: HomeShortcut

    var body: some View {
        let library = model.library
        Button {
            open()
        } label: {
            HStack(spacing: 0) {
                artwork
                    .frame(width: 56, height: 56)
                Text(title)
                    .font(DS.Typo.tileTitle)
                    .foregroundStyle(DS.text1)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isCurrent(library) {
                    EqualizerBars(height: 13)
                        .padding(.trailing, 10)
                }
            }
            .frame(minHeight: 56)
            .background(DS.raised)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.tile, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.tile, style: .continuous).strokeBorder(DS.hairline, lineWidth: 0.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var title: String {
        switch shortcut {
        case .liked: return "Liked Songs"
        case .playlist(let playlist): return playlist.name
        case .track(let item): return item.title
        }
    }

    @ViewBuilder
    private var artwork: some View {
        switch shortcut {
        case .liked:
            LikedArtwork(cornerRadius: 0)
        case .playlist(let playlist):
            CollageArtwork(sources: model.library.items(in: playlist).map(ArtworkSource.init), fallbackSeed: playlist.name, cornerRadius: 0)
        case .track(let item):
            ArtworkView(source: ArtworkSource(item), cornerRadius: 0, showsHairline: false)
        }
    }

    private func isCurrent(_ library: LibraryStore) -> Bool {
        let queue = model.player.queue
        switch shortcut {
        case .liked: return false
        case .playlist(let playlist): return queue.sourceID == playlist.id.uuidString && queue.current != nil
        case .track(let item): return queue.currentItem?.id == item.id
        }
    }

    private func open() {
        switch shortcut {
        case .liked: model.ui.homePath.append(.liked)
        case .playlist(let playlist): model.ui.homePath.append(.playlist(playlist.id))
        case .track(let item):
            model.play([item], startAt: 0, sourceName: "Recently played")
        }
    }
}

/// Liked Songs and pinned playlists, as a horizontal row.
struct PinnedRow: View {
    let model: AppModel
    var inLibrary = false

    var body: some View {
        let library = model.library
        let pins = library.snapshot.pins
        if !pins.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                if !inLibrary {
                    SectionHeader(title: "Pinned")
                        .padding(.horizontal, DS.gutter)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: DS.Space.l) {
                        ForEach(pins, id: \.self) { pin in
                            pinTile(pin)
                        }
                    }
                    .padding(.horizontal, DS.gutter)
                }
            }
        }
    }

    @ViewBuilder
    private func pinTile(_ pin: PinRef) -> some View {
        let size: CGFloat = inLibrary ? 88 : 84
        switch pin {
        case .liked:
            tile(title: "Liked Songs", subtitle: inLibrary ? songs(model.library.snapshot.favourites.count) : nil, size: size, route: .liked) {
                LikedArtwork(cornerRadius: DS.Radius.tile)
            }
        case .playlist(let id):
            if let playlist = model.library.playlist(id) {
                tile(title: playlist.name, subtitle: inLibrary ? songs(playlist.entries.count) : nil, size: size, route: .playlist(id)) {
                    CollageArtwork(sources: model.library.items(in: playlist).map(ArtworkSource.init), fallbackSeed: playlist.name, cornerRadius: DS.Radius.tile)
                }
            }
        }
    }

    private func songs(_ count: Int) -> String {
        count == 1 ? "1 song" : "\(count) songs"
    }

    private func tile<Art: View>(title: String, subtitle: String?, size: CGFloat, route: LibraryRoute, @ViewBuilder art: () -> Art) -> some View {
        Button {
            if inLibrary { model.ui.libraryPath.append(route) } else { model.ui.homePath.append(route) }
        } label: {
            VStack(spacing: 6) {
                art().frame(width: size, height: size)
                VStack(spacing: 1) {
                    Text(title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DS.text1)
                        .lineLimit(1)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(DS.text2)
                            .lineLimit(1)
                    }
                }
                .frame(width: size + 8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Lower section: the user's own playlists as large cards. Labelled so it's clear this is the
/// library, not recommendations (no network, no quota).
private struct FromYourLibrary: View {
    let model: AppModel

    var body: some View {
        let playlists = model.library.sortedPlaylists(.recentlyAdded)
        if !playlists.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                VStack(alignment: .leading, spacing: 6) {
                    Divider().overlay(DS.hairline)
                        .padding(.bottom, DS.Space.s)
                    Text("From your library").dsEyebrow()
                    SectionHeader(title: "Your playlists")
                }
                .padding(.horizontal, DS.gutter)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: DS.Space.m) {
                        ForEach(playlists) { playlist in
                            Button {
                                model.ui.homePath.append(.playlist(playlist.id))
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    CollageArtwork(sources: model.library.items(in: playlist).map(ArtworkSource.init), fallbackSeed: playlist.name, cornerRadius: DS.Radius.card)
                                        .frame(width: 150, height: 150)
                                    Text(playlist.name)
                                        .font(DS.Typo.tileTitle)
                                        .foregroundStyle(DS.text1)
                                        .lineLimit(1)
                                    Text(playlist.entries.count == 1 ? "1 song" : "\(playlist.entries.count) songs")
                                        .font(.caption)
                                        .foregroundStyle(DS.text2)
                                }
                                .frame(width: 150, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, DS.gutter)
                }
            }
        }
    }
}

private struct HomeEmptyState: View {
    let model: AppModel

    var body: some View {
        EmptyStateView(
            systemImage: "music.note.house",
            title: "Your home fills up as you listen",
            message: "Play something from Search and it shows up here, with your pins and playlists."
        ) {
            Button {
                model.ui.selectedTab = .search
            } label: {
                Label("Search for a song", systemImage: "magnifyingglass")
            }
            .buttonStyle(.dsPrimary)
            .padding(.top, DS.Space.s)
            .padding(.horizontal, DS.Space.xl)
        }
        .padding(.top, 48)
    }
}
