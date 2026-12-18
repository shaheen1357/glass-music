import SwiftUI

// Browse the on-disk folder tree (owned-library users organize by folders).
struct FolderBrowseView: View {
    let directory: URL
    let title: String
    @EnvironmentObject var library: LibraryStore
    @Environment(PlayerEngine.self) private var player

    private static let audioExtensions: Set<String> = [
        "mp3", "m4a", "aac", "flac", "alac", "wav", "aif", "aiff", "caf", "m4b", "ogg"
    ]

    @State private var items: (folders: [URL], files: [URL]) = ([], [])

    // Read off the main thread into @State. This used to run inside `body`, so the
    // directory listing (a stat per entry) re-hit the disk on every redraw — and on
    // every library change, since the body also reads library.tracks.
    private static func scan(_ directory: URL) -> (folders: [URL], files: [URL]) {
        let fm = FileManager.default
        guard let found = try? fm.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) else { return ([], []) }
        var folders: [URL] = [], files: [URL] = []
        for item in found {
            let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            if isDir { folders.append(item) }
            else if audioExtensions.contains(item.pathExtension.lowercased()) { files.append(item) }
        }
        folders.sort { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
        files.sort { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
        return (folders, files)
    }

    var body: some View {
        let map = Dictionary(library.tracks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        // Track ids are the filename (url.lastPathComponent), so match on that —
        // matching on the full .path always missed and the folder listed no songs.
        let tracks = items.files.compactMap { map[$0.lastPathComponent] }

        List {
            if items.folders.isEmpty && tracks.isEmpty {
                Text("This folder has no music.")
                    .foregroundStyle(.secondary).listRowSeparator(.hidden)
            }
            ForEach(items.folders, id: \.self) { folder in
                NavigationLink {
                    FolderBrowseView(directory: folder, title: folder.lastPathComponent)
                } label: {
                    Label(folder.lastPathComponent, systemImage: "folder.fill")
                }
            }
            ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                TrackRow(track: track, onPlay: { player.play(tracks: tracks, startAt: index) })
            }
        }
        .listStyle(.plain)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: directory) { items = await Task.detached { Self.scan(directory) }.value }
    }
}
