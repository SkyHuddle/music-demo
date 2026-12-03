import SwiftUI

/// The context menu / "•••" menu for one song (E10): Play Next, Add to Queue, Add to Playlist…,
/// Favourite.
struct TrackMenuItems: View {
    let model: AppModel
    let item: VideoItem
    var includeQueueActions = true

    var body: some View {
        if includeQueueActions {
            Section {
                Button {
                    model.playNext(item)
                } label: {
                    Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
                }
                Button {
                    model.addToQueue(item)
                } label: {
                    Label("Add to Queue", systemImage: "text.line.last.and.arrowtriangle.forward")
                }
            }
        }
        Section {
            Button {
                model.requestAddToPlaylist([item])
            } label: {
                Label("Add to Playlist…", systemImage: "text.badge.plus")
            }
            Button {
                model.toggleFavourite(item)
            } label: {
                if model.library.isFavourite(item.id) {
                    Label("Remove from Liked Songs", systemImage: "heart.slash")
                } else {
                    Label("Favourite", systemImage: "heart")
                }
            }
        }
    }
}
