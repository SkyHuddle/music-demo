import SwiftUI

/// Add to Playlist (E8): multi-select, "Already added" marking, New playlist, stays open until
/// Done (Cancel discards), then a toast with Undo.
struct AddToPlaylistSheet: View {
    let model: AppModel
    let request: AddToPlaylistRequest

    @Environment(\.dismiss) private var dismiss
    @State private var selected = Set<UUID>()
    @State private var filter = ""
    @State private var isNaming = false
    @State private var newName = ""
    /// Playlists created in this sheet (removed again on Cancel).
    @State private var created: [UUID] = []

    private var items: [VideoItem] { request.items }

    private var playlists: [Playlist] {
        let all = model.library.sortedPlaylists(.recentlyPlayed)
        let needle = filter.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return all }
        return all.filter { $0.name.localizedCaseInsensitiveContains(needle) }
    }

    var body: some View {
        NavigationStack {
            List {
                if let first = items.first {
                    HStack(spacing: DS.Space.m) {
                        ArtworkView(source: ArtworkSource(first), cornerRadius: 8)
                            .frame(width: 48, height: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(items.count == 1 ? first.title : "\(items.count) songs")
                                .font(DS.Typo.rowTitle)
                                .foregroundStyle(DS.text1)
                                .lineLimit(1)
                            Text(items.count == 1 ? subtitle(first) : items.map(\.title).joined(separator: ", "))
                                .font(.subheadline)
                                .foregroundStyle(DS.text2)
                                .lineLimit(1)
                        }
                    }
                    .sheetRowStyle()
                    .listRowSeparator(.hidden, edges: .top)
                }

                HStack(spacing: DS.Space.s) {
                    Image(systemName: "magnifyingglass").foregroundStyle(DS.text3)
                    TextField("Search playlists", text: $filter)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, DS.Space.m)
                .frame(minHeight: 40)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: DS.Radius.field, style: .continuous))
                .sheetRowStyle(top: 6, bottom: 6)

                Button {
                    newName = ""
                    isNaming = true
                } label: {
                    HStack(spacing: DS.Space.m) {
                        Image(systemName: "plus")
                            .font(.title3)
                            .foregroundStyle(DS.text1)
                            .frame(width: 48, height: 48)
                            .background(DS.raised2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(DS.hairline, lineWidth: 0.5))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("New playlist").font(DS.Typo.rowTitle).foregroundStyle(DS.text1)
                            Text(items.count == 1 ? "Create and add this song" : "Create and add these songs")
                                .font(.subheadline)
                                .foregroundStyle(DS.text2)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sheetRowStyle()

                ForEach(playlists) { playlist in
                    let already = items.allSatisfy { item in playlist.entries.contains { $0.trackID == item.id } }
                    let isOn = selected.contains(playlist.id)
                    Button {
                        guard !already else { return }
                        if isOn { selected.remove(playlist.id) } else { selected.insert(playlist.id) }
                    } label: {
                        HStack(spacing: DS.Space.m) {
                            CollageArtwork(sources: model.library.items(in: playlist).map(ArtworkSource.init), fallbackSeed: playlist.name, cornerRadius: 8)
                                .frame(width: 48, height: 48)
                                .opacity(already ? 0.5 : 1)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name)
                                    .font(DS.Typo.rowTitle)
                                    .foregroundStyle(already ? DS.text3 : DS.text1)
                                    .lineLimit(1)
                                Text(already ? "Already added" : (playlist.entries.count == 1 ? "1 song" : "\(playlist.entries.count) songs"))
                                    .font(.subheadline)
                                    .foregroundStyle(already ? DS.text3 : DS.text2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            CheckCircle(state: already ? .muted : (isOn ? .on : .off))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(already)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityHint(already ? "Already in this playlist" : "")
                    .sheetRowStyle()
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .navigationTitle("Add to Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        for id in created { model.library.deletePlaylist(id) }
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { commit() }
                        .disabled(selected.isEmpty && created.isEmpty)
                }
            }
            .alert("New playlist", isPresented: $isNaming) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Create") {
                    let id = model.library.createPlaylist(name: newName)
                    created.append(id)
                    selected.insert(id)
                }
            }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(!selected.isEmpty || !created.isEmpty)
    }

    private func subtitle(_ item: VideoItem) -> String {
        [item.displayArtist, item.album ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func commit() {
        let before = model.library.snapshot
        let targets = selected
        model.library.add(items, toPlaylists: targets)
        dismiss()
        guard !targets.isEmpty else { return }
        let text = targets.count == 1
            ? "Added to \(model.library.playlist(targets.first!)?.name ?? "playlist")"
            : "Added to \(targets.count) playlists"
        model.ui.showToast(text) { [library = model.library] in
            library.restore(before)
        }
    }
}

private extension View {
    func sheetRowStyle(top: CGFloat = 6, bottom: CGFloat = 6) -> some View {
        listRowInsets(EdgeInsets(top: top, leading: DS.gutter, bottom: bottom, trailing: DS.gutter))
            .listRowBackground(Color.clear)
            .listRowSeparatorTint(Color.white.opacity(0.08))
    }
}

/// Selection circle: capri with dark check when on; grey check when already added.
struct CheckCircle: View {
    enum Mark { case off, on, muted }
    let state: Mark

    var body: some View {
        ZStack {
            switch state {
            case .off:
                Circle().strokeBorder(DS.text3, lineWidth: 1.5)
            case .on:
                Circle().fill(DS.accent)
                Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(DS.accentInk)
            case .muted:
                Circle().fill(Color.white.opacity(0.16))
                Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(Color.white.opacity(0.55))
            }
        }
        .frame(width: 26, height: 26)
        .frame(width: DS.Size.minTap, height: DS.Size.minTap)
        .accessibilityHidden(true)
    }
}
