import SwiftUI

/// Playlist detail (E4) and its edit mode (E9). Also shows Liked Songs (no reordering there).
struct PlaylistDetailView: View {
    let model: AppModel
    let route: LibraryRoute

    @State private var query = ""
    @State private var sort: TrackSort = .custom
    @State private var editMode: EditMode = .inactive
    @State private var selection = Set<UUID>()
    @State private var showsInlineTitle = false
    @State private var isRenaming = false
    @State private var newName = ""
    @State private var didApplyDebugState = false
    @Environment(\.dismiss) private var dismiss

    private var playlist: Playlist? {
        if case .playlist(let id) = route { return model.library.playlist(id) }
        return nil
    }

    private var isLiked: Bool { route == .liked }
    private var isEditing: Bool { editMode.isEditing }
    private var title: String { playlist?.name ?? "Liked Songs" }
    private var sourceID: String? { playlist?.id.uuidString }

    /// All rows in stored order.
    private var allRows: [PlaylistRow] {
        if let playlist { return model.library.rows(in: playlist) }
        return model.library.likedItems.map { item in
            PlaylistRow(entry: PlaylistEntry(id: UUID.stable(from: item.id), trackID: item.id, addedAt: .distantPast), item: item)
        }
    }

    /// Rows as shown: sorted, then filtered by the find field.
    private var rows: [PlaylistRow] {
        var result = allRows
        switch sort {
        case .custom: break
        case .title: result.sort { $0.item.title.localizedStandardCompare($1.item.title) == .orderedAscending }
        case .artist: result.sort { $0.item.channelTitle.localizedStandardCompare($1.item.channelTitle) == .orderedAscending }
        case .recentlyAdded: result.sort { $0.entry.addedAt > $1.entry.addedAt }
        }
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return result }
        return result.filter {
            $0.item.title.localizedCaseInsensitiveContains(needle) || $0.item.channelTitle.localizedCaseInsensitiveContains(needle)
        }
    }

    private var canReorder: Bool { !isLiked && sort == .custom && query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        if !isLiked && playlist == nil {
            ContentUnavailableView("Playlist deleted", systemImage: "music.note.list")
                .background(DS.base)
        } else {
            decorated
        }
    }

    // The screen is split into three properties so each type-checks on its own.

    private var listCore: some View {
        let shown = rows
        let currentID = model.player.currentItem?.id
        let moveAction: ((IndexSet, Int) -> Void)? = canReorder ? { source, destination in move(source, destination) } : nil
        let deleteAction: ((IndexSet) -> Void)? = isEditing ? nil : { offsets in
            remove(Set(offsets.map { shown[$0].id }))
        }
        return List(selection: $selection) {
            header
            if shown.isEmpty {
                emptyRow
            }
            ForEach(shown) { row in
                songRow(row, in: shown, currentID: currentID)
            }
            .onMove(perform: moveAction)
            .onDelete(perform: deleteAction)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(DS.base)
        .contentMargins(.bottom, DS.Space.l, for: .scrollContent)
        .tint(DS.accent)
        .environment(\.editMode, $editMode)
    }

    private var header: some View {
        PlaylistHeader(
            model: model,
            title: title,
            isLiked: isLiked,
            playlist: playlist,
            items: allRows.map(\.item),
            query: $query,
            sort: $sort,
            isEditing: isEditing
        )
        .listRowInsets(EdgeInsets(top: 4, leading: DS.gutter, bottom: 8, trailing: DS.gutter))
        .listRowBackground(DS.base)
        .listRowSeparator(.hidden)
        .selectionDisabled()
    }

    private var emptyRow: some View {
        let message: String
        if allRows.isEmpty {
            message = isLiked ? "Songs you like show up here." : "No songs yet. Add some from Search."
        } else {
            message = "No songs match “\(query)”."
        }
        return Text(message)
            .font(.subheadline)
            .foregroundStyle(DS.text2)
            .frame(maxWidth: .infinity)
            .padding(.vertical, DS.Space.xl)
            .listRowBackground(DS.base)
            .listRowSeparator(.hidden)
            .selectionDisabled()
    }

    private func songRow(_ row: PlaylistRow, in shown: [PlaylistRow], currentID: String?) -> some View {
        let index = shown.firstIndex(of: row) ?? 0
        return SongRow(item: row.item, subtitle: row.item.displayArtist, isCurrent: row.item.id == currentID) {
            rowTrailing(row)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard !isEditing else { return }
            model.play(shown.map(\.item), startAt: index, sourceName: title, sourceID: sourceID)
        }
        .allowsHitTesting(!isEditing)
        .contextMenu {
            TrackMenuItems(model: model, item: row.item)
        }
        .listRowInsets(EdgeInsets(top: 4, leading: DS.gutter, bottom: 4, trailing: DS.gutter - 8))
        .listRowBackground(rowBackground(row, currentID: currentID))
        .listRowSeparatorTint(DS.hairline)
    }

    @ViewBuilder
    private func rowTrailing(_ row: PlaylistRow) -> some View {
        if let seconds = row.item.durationSeconds, seconds > 0 {
            Text(ISO8601Duration.clockString(seconds: seconds))
                .font(DS.Typo.time)
                .foregroundStyle(DS.text3)
        }
        if !isEditing {
            Menu {
                TrackMenuItems(model: model, item: row.item)
                Button(role: .destructive) {
                    remove(Set([row.id]))
                } label: {
                    Label(isLiked ? "Remove from Liked Songs" : "Remove from Playlist", systemImage: "trash")
                }
            } label: {
                MoreGlyph()
            }
            .accessibilityLabel("More for \(row.item.title)")
        }
    }

    private var withToolbar: some View {
        listCore
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isEditing)
        .toolbar(isEditing ? .hidden : .visible, for: .tabBar)
        .toolbar {
            PlaylistToolbar(
                isEditing: isEditing,
                isLiked: isLiked,
                canDelete: playlist != nil,
                title: title,
                showsInlineTitle: showsInlineTitle,
                selectedCount: selection.count,
                totalCount: allRows.count,
                isPinned: model.library.isPinned(pinRef),
                toggleSelectAll: {
                    selection = selection.count == allRows.count ? [] : Set(allRows.map(\.id))
                },
                setEditing: { editing in
                    withAnimation { editMode = editing ? .active : .inactive }
                },
                addSongs: { model.ui.selectedTab = .search },
                rename: {
                    newName = title
                    isRenaming = true
                },
                togglePin: { model.library.togglePin(pinRef) },
                deletePlaylist: deletePlaylist
            )
        }
    }

    private var decorated: some View {
        withToolbar
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > 300
        } action: { _, scrolledPastHeader in
            withAnimation(.easeInOut(duration: 0.2)) { showsInlineTitle = scrolledPastHeader }
        }
        .safeAreaInset(edge: .bottom) {
            if isEditing {
                EditActionBar(
                    count: selection.count,
                    seconds: model.library.totalSeconds(of: selectedItems),
                    isLiked: isLiked,
                    playNext: {
                        for item in selectedItems.reversed() { model.player.playNext(item) }
                        model.ui.showToast(selection.count == 1 ? "Playing next" : "\(selection.count) songs play next")
                    },
                    addTo: { model.requestAddToPlaylist(selectedItems) },
                    remove: {
                        remove(selection)
                        selection = []
                    }
                )
                .padding(.horizontal, DS.gutter)
                .padding(.bottom, DS.Space.s)
            }
        }
        .alert("Rename playlist", isPresented: $isRenaming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if let playlist { model.library.renamePlaylist(playlist.id, to: newName) }
            }
        }
        .task {
            guard !didApplyDebugState else { return }
            didApplyDebugState = true
            if model.ui.debugPlaylistEditing {
                model.ui.debugPlaylistEditing = false
                editMode = .active
                let all = allRows
                selection = Set([1, 3, 4].filter { all.indices.contains($0) }.map { all[$0].id })
            }
        }
        .onChange(of: editMode.isEditing) { _, editing in
            if !editing { selection = [] }
            // Edit mode owns the bottom of the screen (E9): no tab bar, no mini-player.
            model.ui.hidesMiniPlayer = editing
        }
        .onDisappear {
            model.ui.hidesMiniPlayer = false
        }
    }

    private func deletePlaylist() {
        guard let playlist else { return }
        let before = model.library.snapshot
        let name = playlist.name
        model.library.deletePlaylist(playlist.id)
        dismiss()
        model.ui.showToast("Deleted “\(name)”", systemImage: "trash") { [library = model.library] in
            library.restore(before)
        }
    }

    private var pinRef: PinRef {
        if let playlist { return .playlist(playlist.id) }
        return .liked
    }

    private var selectedItems: [VideoItem] {
        allRows.filter { selection.contains($0.id) }.map(\.item)
    }

    private func rowBackground(_ row: PlaylistRow, currentID: String?) -> Color {
        if selection.contains(row.id) { return DS.accentSoft }
        if row.item.id == currentID && model.player.queue.sourceID == sourceID { return DS.accentSoft.opacity(0.55) }
        return DS.base
    }

    private func move(_ source: IndexSet, _ destination: Int) {
        guard let playlist else { return }
        model.library.moveEntries(inPlaylist: playlist.id, fromOffsets: source, toOffset: destination)
    }

    /// Removes rows (or un-likes them) with an Undo toast.
    private func remove(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        let before = model.library.snapshot
        let count = ids.count
        if let playlist {
            model.library.removeEntries(ids, fromPlaylist: playlist.id)
        } else {
            for row in allRows where ids.contains(row.id) {
                model.library.toggleFavourite(row.item)
            }
        }
        let noun = count == 1 ? "song" : "songs"
        model.ui.showToast("Removed \(count) \(noun)", systemImage: "trash") { [library = model.library] in
            library.restore(before)
        }
    }
}

/// Toolbar for the playlist screen: normal (add, more menu) or edit mode (select all, count, done).
private struct PlaylistToolbar: ToolbarContent {
    let isEditing: Bool
    let isLiked: Bool
    let canDelete: Bool
    let title: String
    let showsInlineTitle: Bool
    let selectedCount: Int
    let totalCount: Int
    let isPinned: Bool
    let toggleSelectAll: () -> Void
    let setEditing: (Bool) -> Void
    let addSongs: () -> Void
    let rename: () -> Void
    let togglePin: () -> Void
    let deletePlaylist: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            if isEditing {
                Button(selectedCount == totalCount ? "Deselect All" : "Select All", action: toggleSelectAll)
            }
        }
        ToolbarItem(placement: .principal) {
            principalTitle
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            trailingItems
        }
    }

    @ViewBuilder
    private var principalTitle: some View {
        if isEditing {
            Text(selectedCount == 0 ? "Select songs" : "\(selectedCount) selected")
                .font(.headline)
        } else {
            Text(title)
                .font(.headline)
                .lineLimit(1)
                .opacity(showsInlineTitle ? 1 : 0)
        }
    }

    @ViewBuilder
    private var trailingItems: some View {
        if isEditing {
            Button("Done") { setEditing(false) }
                .fontWeight(.semibold)
        } else {
            Button(action: addSongs) {
                Image(systemName: "plus")
            }
            .accessibilityLabel("Add songs")
            Menu {
                moreMenu
            } label: {
                Image(systemName: "ellipsis")
            }
            .accessibilityLabel("More")
        }
    }

    @ViewBuilder
    private var moreMenu: some View {
        if !isLiked {
            Button { setEditing(true) } label: { Label("Edit", systemImage: "checklist") }
                .disabled(totalCount == 0)
            Button(action: rename) { Label("Rename", systemImage: "pencil") }
        }
        Button(action: togglePin) {
            Label(isPinned ? "Unpin" : "Pin", systemImage: isPinned ? "pin.slash" : "pin")
        }
        if canDelete {
            Button(role: .destructive, action: deletePlaylist) {
                Label("Delete Playlist", systemImage: "trash")
            }
        }
    }
}

private struct PlaylistHeader: View {
    let model: AppModel
    let title: String
    let isLiked: Bool
    let playlist: Playlist?
    let items: [VideoItem]
    @Binding var query: String
    @Binding var sort: TrackSort
    let isEditing: Bool

    var body: some View {
        VStack(spacing: DS.Space.l) {
            Group {
                if isLiked {
                    LikedArtwork(cornerRadius: DS.Radius.hero)
                } else {
                    CollageArtwork(sources: items.map(ArtworkSource.init), fallbackSeed: title, cornerRadius: DS.Radius.hero)
                }
            }
            .frame(width: isEditing ? 96 : 200, height: isEditing ? 96 : 200)
            .shadow(color: .black.opacity(0.4), radius: 18, y: 10)
            .padding(.top, DS.Space.s)

            VStack(spacing: 4) {
                Text(title)
                    .font(DS.Typo.heroTitle)
                    .foregroundStyle(DS.text1)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text(byline)
                    .font(.subheadline)
                    .foregroundStyle(DS.text2)
                    .lineLimit(1)
                Text(stats)
                    .font(.subheadline)
                    .foregroundStyle(DS.text3)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)

            if !isEditing {
                HStack(spacing: 10) {
                    Button {
                        model.play(items, startAt: 0, sourceName: title, sourceID: playlist?.id.uuidString)
                    } label: {
                        Label("Play", systemImage: "play.fill")
                    }
                    .buttonStyle(.dsPrimary)
                    Button {
                        model.shufflePlay(items, sourceName: title, sourceID: playlist?.id.uuidString)
                    } label: {
                        Label("Shuffle", systemImage: "shuffle")
                    }
                    .buttonStyle(.dsSecondary)
                }
                .disabled(items.isEmpty)

                HStack(spacing: DS.Space.s) {
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(DS.text3)
                        TextField("Find in playlist", text: $query)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                        if !query.isEmpty {
                            Button {
                                query = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(DS.text3)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Clear")
                        }
                    }
                    .font(.subheadline)
                    .padding(.horizontal, DS.Space.m)
                    .frame(minHeight: 40)
                    .background(DS.raised, in: RoundedRectangle(cornerRadius: DS.Radius.field, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: DS.Radius.field, style: .continuous).strokeBorder(DS.hairline, lineWidth: 0.5))

                    Menu {
                        Picker("Sort", selection: $sort) {
                            ForEach(TrackSort.allCases.filter { !isLiked || $0 != .custom }) { Text($0.label).tag($0) }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.up.arrow.down")
                            Text(sort.label).lineLimit(1)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DS.text2)
                        .padding(.horizontal, DS.Space.m)
                        .frame(minHeight: 40)
                        .background(DS.raised, in: RoundedRectangle(cornerRadius: DS.Radius.field, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: DS.Radius.field, style: .continuous).strokeBorder(DS.hairline, lineWidth: 0.5))
                        .fixedSize()
                    }
                    .accessibilityLabel("Sort, \(sort.label)")
                }
            }
        }
    }

    private var byline: String {
        guard let playlist else { return "Your favourites" }
        return "Playlist · Updated \(playlist.updatedAt.formatted(.relative(presentation: .named)))"
    }

    private var stats: String {
        var parts = [items.count == 1 ? "1 song" : "\(items.count) songs"]
        let seconds = model.library.totalSeconds(of: items)
        if seconds > 0 { parts.append(DurationText.long(seconds: seconds)) }
        if let artist = model.library.dominantArtist(in: items) { parts.append("Mostly \(artist)") }
        return parts.joined(separator: " · ")
    }
}

/// Floating glass bar for edit mode (E9).
private struct EditActionBar: View {
    let count: Int
    let seconds: Int
    let isLiked: Bool
    let playNext: () -> Void
    let addTo: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(count) selected")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DS.text1)
                if seconds > 0 {
                    Text(DurationText.long(seconds: seconds))
                        .font(.caption)
                        .foregroundStyle(DS.textOnGlass2)
                }
            }
            .frame(minWidth: 84, alignment: .leading)
            .padding(.leading, 18)
            action("Play Next", "text.line.first.and.arrowtriangle.forward", color: DS.text1, perform: playNext)
            action("Add to…", "text.badge.plus", color: DS.text1, perform: addTo)
            action("Remove", "trash", color: DS.danger, perform: remove)
        }
        .padding(.trailing, 6)
        .frame(minHeight: 64)
        .dsGlass(Capsule())
        .disabled(count == 0)
        .opacity(count == 0 ? 0.6 : 1)
    }

    private func action(_ title: String, _ systemImage: String, color: Color, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 3) {
                Image(systemName: systemImage).font(.system(size: 19, weight: .medium))
                Text(title).font(.caption2.weight(.semibold)).lineLimit(1)
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension UUID {
    /// Deterministic UUID from a string (FNV-1a based), for rows that have no stored id.
    static func stable(from string: String) -> UUID {
        let a = StableHash.fnv1a(string)
        let b = StableHash.fnv1a(string + "#")
        let bytes: [UInt8] = (0..<8).map { UInt8((a >> (8 * UInt64($0))) & 0xFF) } + (0..<8).map { UInt8((b >> (8 * UInt64($0))) & 0xFF) }
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
