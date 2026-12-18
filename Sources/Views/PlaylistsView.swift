import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

enum PlaylistListSort: String, CaseIterable, Identifiable {
    case recentlyPlayed = "Recently Played"
    case recentlyAdded = "Recently Added"
    case title = "Title"
    var id: String { rawValue }
}

// MARK: - Cover art (gradient tiles + 4-up mosaic)
struct PlaylistCover: View {
    let tracks: [Track]
    let kind: PlaylistKind
    var corner: CGFloat = 8
    var coverData: Data? = nil

    var body: some View {
        content
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
            )
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .liked:
            ZStack {
                LinearGradient(colors: [Color(red: 0.45, green: 0.18, blue: 0.9),
                                        Color(red: 0.95, green: 0.25, blue: 0.55)],
                               startPoint: .bottomLeading, endPoint: .topTrailing)
                Image(systemName: "heart.fill").font(.system(size: 30, weight: .medium)).foregroundStyle(.white)
            }
        case .podcasts:
            ZStack {
                LinearGradient(colors: [Color(red: 0.12, green: 0.5, blue: 0.42),
                                        Color(red: 0.08, green: 0.28, blue: 0.5)],
                               startPoint: .bottomLeading, endPoint: .topTrailing)
                Image(systemName: "mic.fill").font(.system(size: 28, weight: .medium)).foregroundStyle(.white)
            }
        case .user:
            if let coverData, let ui = UIImage(data: coverData) {
                Image(uiImage: ui).resizable().aspectRatio(contentMode: .fill)
            } else {
                mosaic
            }
        }
    }

    @ViewBuilder private var mosaic: some View {
        let items = Array(tracks.prefix(4))
        if items.isEmpty || items.allSatisfy({ $0.artworkData == nil }) {
            ZStack {
                Color(.systemGray5)
                Image(systemName: "music.note.list").font(.title2).foregroundStyle(.secondary)
            }
        } else if items.count < 4 {
            ArtworkView(id: items[0].id, data: items[0].artworkData, corner: 0)
        } else {
            GeometryReader { geo in
                let s = geo.size.width / 2
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        ArtworkView(id: items[0].id, data: items[0].artworkData, corner: 0).frame(width: s, height: s)
                        ArtworkView(id: items[1].id, data: items[1].artworkData, corner: 0).frame(width: s, height: s)
                    }
                    HStack(spacing: 0) {
                        ArtworkView(id: items[2].id, data: items[2].artworkData, corner: 0).frame(width: s, height: s)
                        ArtworkView(id: items[3].id, data: items[3].artworkData, corner: 0).frame(width: s, height: s)
                    }
                }
            }
        }
    }
}

// MARK: - Playlists list (Apple Music rows + Spotify function: sort/search/pin/new)
struct PlaylistsView: View {
    @EnvironmentObject var playlists: PlaylistStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var stats: PlayStatsStore
    @State private var sort: PlaylistListSort = .recentlyPlayed
    @State private var query = ""
    @State private var showNew = false
    @State private var showImporter = false

    private var m3uTypes: [UTType] {
        [UTType(filenameExtension: "m3u8"), UTType(filenameExtension: "m3u"), .plainText].compactMap { $0 }
    }

    private var displayed: [Playlist] {
        let all = playlists.playlists
        let q = query.trimmingCharacters(in: .whitespaces)
        let filtered = q.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(q) }
        // Pinned playlists always lead (explicit user override), whatever the sort.
        let pinned = filtered.filter { $0.isPinned }
        let rest = filtered.filter { !$0.isPinned }
        switch sort {
        case .recentlyPlayed:
            // Last played on top, long-ago (and never-played) at the bottom.
            return pinned + stats.byLastPlayed(rest)
        case .title:
            let systemRows = rest.filter { $0.kind != .user }
            let userRest = rest.filter { $0.kind == .user }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            return pinned + systemRows + userRest
        case .recentlyAdded:
            let systemRows = rest.filter { $0.kind != .user }
            let userRest = Array(rest.filter { $0.kind == .user }.reversed())
            return pinned + systemRows + userRest
        }
    }

    var body: some View {
        List {
            ForEach(displayed) { playlist in
                NavigationLink { PlaylistDetailView(playlistID: playlist.id) } label: {
                    row(playlist)
                }
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    Button { playlists.togglePin(playlist) } label: {
                        Label(playlist.isPinned ? "Unpin" : "Pin",
                              systemImage: playlist.isPinned ? "pin.slash" : "pin")
                    }
                    .tint(.orange)
                }
                .swipeActions(edge: .trailing) {
                    if playlist.kind == .user {
                        Button(role: .destructive) { playlists.delete(playlist) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
                .contextMenu {
                    Button { playlists.togglePin(playlist) } label: {
                        Label(playlist.isPinned ? "Unpin" : "Pin to Top",
                              systemImage: playlist.isPinned ? "pin.slash" : "pin")
                    }
                    if playlist.kind == .user {
                        Button(role: .destructive) { playlists.delete(playlist) } label: {
                            Label("Delete Playlist", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Playlists")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Find in Playlists")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showNew = true } label: { Label("New Playlist", systemImage: "plus") }
                    Button { showImporter = true } label: { Label("Import Playlist (M3U)", systemImage: "square.and.arrow.down") }
                } label: { Image(systemName: "plus") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(PlaylistListSort.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: { Label("Sort", systemImage: "arrow.up.arrow.down") }
            }
        }
        .sheet(isPresented: $showNew) {
            NewPlaylistSheet { name in _ = playlists.createPlaylist(name: name) }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: m3uTypes,
                      allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                playlists.importM3U(from: url, library: library)
            }
        }
    }

    private func row(_ playlist: Playlist) -> some View {
        HStack(spacing: 12) {
            PlaylistCover(tracks: playlists.tracks(for: playlist, in: library), kind: playlist.kind,
                          coverData: playlist.coverImageData)
                .frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    if playlist.isPinned {
                        Image(systemName: "pin.fill").font(.caption2).foregroundStyle(Color.accentColor)
                    }
                    Text(playlist.name).font(.body)
                }
                Text(subtitle(playlist)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func subtitle(_ playlist: Playlist) -> String {
        let n = playlists.tracks(for: playlist, in: library).count
        switch playlist.kind {
        case .podcasts: return n == 1 ? "1 episode" : "\(n) episodes"
        default: return "Playlist · " + (n == 1 ? "1 song" : "\(n) songs")
        }
    }
}

private enum PlaylistImportKind: Equatable { case songs, folder }

// MARK: - Playlist detail (Apple Music look + Spotify function)
struct PlaylistDetailView: View {
    let playlistID: String
    @EnvironmentObject var playlists: PlaylistStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var stats: PlayStatsStore
    @Environment(PlayerEngine.self) private var player
    @Environment(SubsonicSync.self) private var sync: SubsonicSync?
    @State private var showAddSongs = false
    @State private var showEditDetails = false
    @State private var sortMode: PlaylistSort = .custom
    @State private var query = ""
    @State private var editMode: EditMode = .inactive
    @State private var showExported = false
    @State private var exportedURL: URL?
    @State private var importKind: PlaylistImportKind?
    @Environment(\.dismiss) private var dismiss

    private var playlist: Playlist? { playlists.playlists.first { $0.id == playlistID } }
    private var storedEntries: [PlaylistStore.Entry] { playlist.map { playlists.entries(for: $0, in: library) } ?? [] }
    private var storedTracks: [Track] { storedEntries.map(\.track) }

    private var canReorder: Bool { sortMode == .custom && playlist?.kind != .liked && query.trimmingCharacters(in: .whitespaces).isEmpty }

    private var displayedTracks: [Track] { displayedEntries.map(\.track) }

    /// Rows on screen with the stored entry each came from, so delete and reorder act
    /// on the right entry (see PlaylistStore.Entry).
    private var displayedEntries: [PlaylistStore.Entry] {
        var items = storedEntries
        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            items = items.filter {
                $0.track.title.localizedCaseInsensitiveContains(q) ||
                $0.track.artist.localizedCaseInsensitiveContains(q) ||
                $0.track.album.localizedCaseInsensitiveContains(q)
            }
        }
        switch sortMode {
        case .custom:
            // Manual/stored order. Liked Songs are stored newest-first (toggleLike
            // inserts at index 0), so they already show the newest like on top.
            break
        case .title: items.sort { $0.track.title.localizedCaseInsensitiveCompare($1.track.title) == .orderedAscending }
        case .artist: items.sort { $0.track.artist.localizedCaseInsensitiveCompare($1.track.artist) == .orderedAscending }
        case .album: items.sort { $0.track.album.localizedCaseInsensitiveCompare($1.track.album) == .orderedAscending }
        case .recentlyAdded:
            // Newest added on top. User playlists append newest LAST, so reverse
            // them; Liked Songs are already stored newest-first, so leave as-is.
            if playlist?.kind != .liked { items.reverse() }
        }
        return items
    }

    private var suggestions: [Track] {
        // "Add more songs" affordance — pointless while the user is filtering, and it
        // scans the whole library twice, so skip it entirely during a search.
        guard playlist?.kind != .podcasts,
              query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        let existing = Set(playlist?.trackIDs ?? [])
        if storedTracks.isEmpty {
            return Array(library.tracks.sorted { $0.dateAdded > $1.dateAdded }.prefix(10))
        }
        let artists = Set(storedTracks.map { $0.artist })
        let albums = Set(storedTracks.map { $0.album })
        let candidates = library.tracks.filter {
            !existing.contains($0.id) && (artists.contains($0.artist) || albums.contains($0.album))
        }
        return Array(candidates.prefix(12))
    }

    var body: some View {
        List {
            Section {
                header.listRowSeparator(.hidden).listRowBackground(Color.clear)
            }

            if displayedTracks.isEmpty {
                Text(query.isEmpty ? "No songs yet. Use ••• → Add Songs." : "No matches.")
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
            } else {
                Section {
                    ForEach(Array(displayedTracks.enumerated()), id: \.element.id) { index, track in
                        TrackRow(track: track, onPlay: {
                            stats.recordPlaylistInteraction(playlistID)
                            player.play(tracks: displayedTracks, startAt: index)
                        })
                    }
                    .onDelete { offsets in
                        let rows = displayedEntries
                        offsets.map { rows[$0].entryID }
                            .forEach { playlists.removeTrack(id: $0, from: playlistID) }
                    }
                    .onMove { source, destination in
                        guard canReorder else { return }
                        var ids = displayedEntries.map(\.entryID)
                        ids.move(fromOffsets: source, toOffset: destination)
                        playlists.reorderVisible(ids, in: playlistID)
                    }
                }
            }

            if !suggestions.isEmpty {
                Section {
                    ForEach(suggestions) { track in
                        HStack(spacing: 12) {
                            ArtworkView(id: track.id, data: track.artworkData, corner: 6).frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title).lineLimit(1)
                                Text(track.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Button { playlists.add(track, to: playlistID) } label: {
                                Image(systemName: "plus.circle").font(.title3).foregroundStyle(Color.accentColor)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text("Suggested Songs").font(.headline).textCase(nil).foregroundStyle(.primary)
                }
            }
        }
        .listStyle(.plain)
        .environment(\.editMode, $editMode)
        .navigationTitle(playlist?.name ?? "Playlist")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Find in Playlist")
        // A downloaded playlist follows its edits: added songs download, removed go.
        .onChange(of: playlist?.trackIDs ?? []) { _, _ in sync?.reconcileDownloads() }
        // Pull down to re-pull this playlist from the server: its metadata, order, song
        // count and any blank covers — the fix for a playlist that came down wrong.
        .refreshable { await sync?.refreshPlaylist(playlistID) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if playlist?.kind == .user {
                        Button { showEditDetails = true } label: { Label("Edit Details", systemImage: "pencil") }
                    }
                    Button {
                        if let p = playlist {
                            exportedURL = playlists.exportM3U(p, tracks: storedTracks)
                            showExported = exportedURL != nil
                        }
                    } label: { Label("Export as M3U", systemImage: "square.and.arrow.up") }
                    Button { showAddSongs = true } label: { Label("Add Songs", systemImage: "plus") }
                    Button { importKind = .songs } label: { Label("Import Songs", systemImage: "square.and.arrow.down") }
                    Button { importKind = .folder } label: { Label("Import Folder", systemImage: "folder.badge.plus") }
                    Picker("Sort By", selection: $sortMode) {
                        ForEach(PlaylistSort.allCases) { Text($0.rawValue).tag($0) }
                    }
                    if canReorder && !storedTracks.isEmpty {
                        Button {
                            withAnimation { editMode = editMode == .active ? .inactive : .active }
                        } label: { Label("Reorder", systemImage: "arrow.up.arrow.down") }
                    }
                    if let sync, sync.isDownloadRule(SubsonicSync.ruleKey(playlistID: playlistID)) {
                        Divider()
                        Button(role: .destructive) {
                            sync.setDownloadRule(SubsonicSync.ruleKey(playlistID: playlistID), on: false)
                        } label: { Label("Remove Download", systemImage: "arrow.down.circle.fill") }
                    }
                    if playlist?.kind == .user {
                        Divider()
                        Button(role: .destructive) {
                            if let p = playlist {
                                playlists.delete(p)
                                sync?.reconcileDownloads()      // its downloads go with it
                                dismiss()
                            }
                        } label: { Label("Delete Playlist", systemImage: "trash") }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .sheet(isPresented: $showAddSongs) {
            AddSongsView(playlistID: playlistID)
                .environmentObject(playlists)
                .environmentObject(library)
                .environment(player)
        }
        .sheet(isPresented: $showEditDetails) {
            EditPlaylistDetailsView(playlistID: playlistID).environmentObject(playlists)
        }
        // One fileImporter, mode chosen by `importKind`. Two separate
        // .fileImporter modifiers on the same view collide — SwiftUI only honors
        // one, which is why "Import Songs" did nothing.
        .fileImporter(
            isPresented: Binding(get: { importKind != nil },
                                 set: { if !$0 { importKind = nil } }),
            allowedContentTypes: importKind == .folder ? [.folder]
                                                       : [.audio, .mp3, .mpeg4Audio, .wav, .aiff],
            allowsMultipleSelection: importKind != .folder
        ) { result in
            if case .success(let urls) = result {
                let ids = library.importFiles(urls)
                // No duplicates: a repeated id in this id-keyed, editable List
                // corrupts row identity and makes swipe-delete remove every copy.
                playlists.addTrackIDs(ids, to: playlistID)
            }
            importKind = nil
        }
        .alert("Exported", isPresented: $showExported) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Saved \(exportedURL?.lastPathComponent ?? "playlist.m3u8") to Files → On My iPhone → Music.")
        }
    }

    private var totalDuration: Double { storedTracks.reduce(0) { $0 + $1.duration } }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            PlaylistCover(tracks: storedTracks, kind: playlist?.kind ?? .user, corner: 12,
                          coverData: playlist?.coverImageData)
                .frame(width: 210, height: 210)
                .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                .frame(maxWidth: .infinity)

            Text(playlist?.name ?? "").font(.title.bold())
            if let details = playlist?.details, !details.isEmpty {
                Text(details).font(.subheadline).foregroundStyle(.secondary)
            }
            Text("\(songCountString(storedTracks.count)) · \(totalTimeString(totalDuration))")
                .font(.caption).foregroundStyle(.secondary)

            controlRow
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }

    // Single Spotify-style control row: secondary actions on the left,
    // shuffle + big play on the right. Icon-only so it fits the 12 mini.
    private var controlRow: some View {
        HStack(spacing: 22) {
            iconButton("plus", label: "Add Songs") { showAddSongs = true }
            if playlist?.kind == .user {
                iconButton("pencil", label: "Edit Details") { showEditDetails = true }
            }
            Menu {
                Picker("Sort By", selection: $sortMode) {
                    ForEach(PlaylistSort.allCases) { Text($0.rawValue).tag($0) }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.title3).foregroundStyle(.primary)
            }
            .accessibilityLabel("Sort")
            CollectionDownloadButton(ruleKey: SubsonicSync.ruleKey(playlistID: playlistID), tracks: storedTracks)
            Spacer(minLength: 8)
            Button {
                stats.recordPlaylistInteraction(playlistID)
                player.playShuffled(displayedTracks)
            } label: {
                Image(systemName: "shuffle").font(.title2)
                    .foregroundStyle(displayedTracks.isEmpty ? Color.secondary : Color.accentColor)
            }
            .contextMenu {
                Button {
                    stats.recordPlaylistInteraction(playlistID)
                    player.playSmartShuffled(displayedTracks)
                } label: { Label("Smart Shuffle", systemImage: "sparkles") }
            }
            .disabled(displayedTracks.isEmpty)
            .accessibilityLabel("Shuffle")
            Button {
                stats.recordPlaylistInteraction(playlistID)
                player.playInOrder(displayedTracks)
            } label: {
                Image(systemName: "play.fill").font(.title2).foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(Color.accentColor.opacity(displayedTracks.isEmpty ? 0.4 : 1.0), in: Circle())
            }
            .disabled(displayedTracks.isEmpty)
            .accessibilityLabel("Play")
        }
        .padding(.top, 4)
    }

    private func iconButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title3).foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Add songs to a playlist (searchable)
struct AddSongsView: View {
    let playlistID: String
    @EnvironmentObject var playlists: PlaylistStore
    @EnvironmentObject var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var justAdded: Set<String> = []

    private var results: [Track] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return library.tracks }
        return library.tracks.filter {
            $0.title.localizedCaseInsensitiveContains(q) || $0.artist.localizedCaseInsensitiveContains(q)
        }
    }

    private var existing: Set<String> {
        Set(playlists.playlists.first { $0.id == playlistID }?.trackIDs ?? [])
    }

    var body: some View {
        NavigationStack {
            List(results) { track in
                let inList = existing.contains(track.id) || justAdded.contains(track.id)
                Button {
                    playlists.add(track, to: playlistID)
                    justAdded.insert(track.id)
                } label: {
                    HStack(spacing: 12) {
                        ArtworkView(id: track.id, data: track.artworkData, corner: 6).frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title).lineLimit(1).foregroundStyle(.primary)
                            Text(track.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: inList ? "checkmark.circle.fill" : "plus.circle")
                            .font(.title3)
                            .foregroundStyle(inList ? Color.accentColor : .secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(inList)
            }
            .listStyle(.plain)
            .searchable(text: $query, prompt: "Find in library")
            .navigationTitle("Add Songs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
}

// MARK: - Add one track to a chosen playlist (from context menu)
// Spotify-style sheet: cover art, a search field, a New Playlist tile, song counts,
// and a trailing check that fills as you tap. Stays open so you can add to several at
// once; swipe down or Done to close. Tapping a playlist you're already in removes it.
struct AddToPlaylistView: View {
    let track: Track
    @EnvironmentObject var playlists: PlaylistStore
    @EnvironmentObject var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var showNew = false
    @State private var query = ""
    @State private var addPulse = 0

    private var targets: [Playlist] {
        let mine = playlists.orderedPlaylists.filter { $0.kind == .user }
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? mine : mine.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }
    private func isIn(_ p: Playlist) -> Bool { p.trackIDs.contains(track.id) }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 2) {
                    Button { showNew = true } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.ultraThinMaterial)
                                Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(Color.accentColor)
                            }
                            .frame(width: 56, height: 56)
                            Text("New Playlist").font(.headline)
                            Spacer()
                        }
                        .padding(.horizontal).padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    ForEach(targets) { p in
                        Button { toggle(p) } label: { row(p) }.buttonStyle(.plain)
                    }

                    if targets.isEmpty {
                        Text(query.isEmpty ? "No playlists yet — make one." : "No playlist matches “\(query)”.")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity).padding(.top, 50)
                    }
                }
                .padding(.top, 4)
            }
            .navigationTitle("Add to Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a playlist")
            .sensoryFeedback(.increase, trigger: addPulse)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.fontWeight(.semibold) }
            }
            .sheet(isPresented: $showNew) {
                NewPlaylistSheet { name in
                    let created = playlists.createPlaylist(name: name)
                    playlists.add(track, to: created.id)
                    dismiss()
                }
            }
        }
    }

    private func row(_ p: Playlist) -> some View {
        let count = p.trackIDs.count
        let inside = isIn(p)
        return HStack(spacing: 12) {
            PlaylistCover(tracks: playlists.tracks(for: p, in: library), kind: p.kind, coverData: p.coverImageData)
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(p.name).font(.body).foregroundStyle(.primary).lineLimit(1)
                Text(count == 1 ? "1 song" : "\(count) songs").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: inside ? "checkmark.circle.fill" : "plus.circle")
                .font(.title2)
                .foregroundStyle(inside ? Color.accentColor : .secondary)
                .animation(.snappy(duration: 0.2), value: inside)
        }
        .padding(.horizontal).padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private func toggle(_ p: Playlist) {
        if isIn(p) {
            playlists.removeTrack(id: track.id, from: p.id)
        } else {
            playlists.add(track, to: p.id)
            addPulse += 1
        }
    }
}

// MARK: - New playlist sheet
struct NewPlaylistSheet: View {
    var onCreate: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form { TextField("Playlist Name", text: $name).textInputAutocapitalization(.words) }
                .navigationTitle("New Playlist")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Create") { onCreate(name); dismiss() }
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
        }
        .presentationDetents([.height(200)])
    }
}


// MARK: - Edit playlist details (name, description, custom cover)
struct EditPlaylistDetailsView: View {
    let playlistID: String
    @EnvironmentObject var playlists: PlaylistStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var details = ""
    @State private var pickerItem: PhotosPickerItem?
    @State private var coverData: Data?
    @State private var loaded = false

    private var playlist: Playlist? { playlists.playlists.first { $0.id == playlistID } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Group {
                                if let coverData, let ui = UIImage(data: coverData) {
                                    Image(uiImage: ui).resizable().aspectRatio(contentMode: .fill)
                                } else {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12).fill(Color(.systemGray5))
                                        VStack(spacing: 6) {
                                            Image(systemName: "camera.fill").font(.title2)
                                            Text("Choose Photo").font(.caption)
                                        }
                                        .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .frame(width: 160, height: 160)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        Spacer()
                    }
                    if coverData != nil {
                        Button("Remove Photo", role: .destructive) { coverData = nil }
                            .frame(maxWidth: .infinity)
                    }
                }
                .listRowBackground(Color.clear)

                Section {
                    TextField("Playlist Name", text: $name)
                    TextField("Description", text: $details, axis: .vertical).lineLimit(1...4)
                }
            }
            .navigationTitle("Edit Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        playlists.updateDetails(id: playlistID, name: name, details: details)
                        playlists.setCover(coverData, forID: playlistID)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                guard !loaded, let p = playlist else { return }
                name = p.name; details = p.details; coverData = p.coverImageData; loaded = true
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task { @MainActor in
                    guard let data = try? await item.loadTransferable(type: Data.self) else { return }
                    coverData = LibraryStore.thumbnail(from: data, maxDimension: 800) ?? data
                }
            }
        }
    }
}
