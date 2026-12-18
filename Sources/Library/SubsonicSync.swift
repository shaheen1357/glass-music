import Foundation
import Observation

/// Coordinates the Subsonic server with the local library: pulls the catalog and
/// playlists down (so a reinstall restores everything), pushes local playlist
/// edits back up, manages the offline download/cache, and resolves a track to a
/// playable local file for the engine. One @Observable owned by AppServices.
@MainActor
@Observable
final class SubsonicSync {
    enum State: Equatable { case idle, syncing, done, failed(String) }
    enum Availability { case local, downloaded, downloading, waiting, failed, cached, streams }

    let store: SubsonicStore
    private unowned let library: LibraryStore
    private unowned let playlists: PlaylistStore
    private unowned let stats: PlayStatsStore

    private(set) var state: State = .idle
    private(set) var lastSynced: Date?
    private(set) var progressText: String?        // live "Syncing… N songs" for the UI

    /// Every server id that should be on the phone: manualIDs plus the songs of every
    /// downloaded playlist or album. Recomputed by reconcileDownloads().
    private(set) var pinnedIDs: Set<String> = []
    /// Songs downloaded one by one from their ••• menu.
    private(set) var manualIDs: Set<String> = []
    /// Downloaded playlists and albums ("playlist:<id>", "album:<id>").
    private(set) var downloadRules: Set<String> = []
    /// Queued in the background session (running, or waiting for Wi-Fi).
    private(set) var queuedIDs: Set<String> = []
    /// Downloads that failed; shown with a retry, never retried silently.
    private(set) var failedIDs: Set<String> = []
    /// Songs you chose to fetch over mobile data despite the Wi-Fi-only default.
    private var cellularAllowedIDs: Set<String> = []
    private(set) var downloadOnMobileData = UserDefaults.standard.bool(forKey: "downloads.onMobileData")

    /// Original (the FLAC as stored), or converted on the server to MP3.
    enum Quality: String, CaseIterable, Identifiable {
        case original, kbps320, kbps192
        var id: String { rawValue }
        var label: String {
            switch self {
            case .original: return "Original (FLAC)"
            case .kbps320: return "320 kbps"
            case .kbps192: return "192 kbps"
            }
        }
        var bitRate: Int? {
            switch self {
            case .original: return nil
            case .kbps320: return 320
            case .kbps192: return 192
            }
        }
    }
    /// Streaming defaults to 320: Apple's streaming player won't play FLAC over the
    /// network (it opened and abandoned the connection, spinning forever), and a 320
    /// stream is a quarter the size. Original streaming = wait for the whole file.
    private(set) var streamQuality = Quality(rawValue: UserDefaults.standard.string(forKey: "quality.stream") ?? "") ?? .kbps320
    /// Applies to downloads started from now on; existing ones stay as they are.
    private(set) var downloadQuality = Quality(rawValue: UserDefaults.standard.string(forKey: "quality.download") ?? "") ?? .original

    func setStreamQuality(_ q: Quality) {
        streamQuality = q
        UserDefaults.standard.set(q.rawValue, forKey: "quality.stream")
    }
    func setDownloadQuality(_ q: Quality) {
        downloadQuality = q
        UserDefaults.standard.set(q.rawValue, forKey: "quality.download")
    }
    /// Server ids being fetched right now (download button or playback).
    private(set) var fetchingIDs: Set<String> = []
    /// How far each of those fetches has got, 0...1, for the download rings.
    private(set) var fetchProgress: [String: Double] = [:]
    /// Bumped whenever a file lands in or leaves the stream cache. The cache is files
    /// on disk, which SwiftUI can't observe; reading this in availability() makes a
    /// row's badge redraw the moment its download finishes.
    private(set) var cacheVersion = 0
    /// One fetch per song: a second request for the same id (playback starting while
    /// the Download button fetches it, or the next-track prefetch) awaits the first
    /// instead of downloading over the file the player may already have open.
    @ObservationIgnored private var inflight: [String: Task<URL?, Never>] = [:]
    /// Songs being fetched to play right now; while above zero the download queue waits.
    @ObservationIgnored private var playbackFetches = 0
    private let pinnedKey = "subsonic.pinned"

    // Cellular / data controls.
    var useMobileData = UserDefaults.standard.bool(forKey: "subsonic.useMobileData")
    private(set) var dataUsedBytes = UserDefaults.standard.integer(forKey: "subsonic.dataUsed")
    private let cacheCapBytes = 2 * 1024 * 1024 * 1024   // 2 GB auto-cache ceiling (pinned exempt)

    /// The phone is the source of truth. The server only writes back into the library
    /// on a fresh install (restore), decided by THIS flag — never by a song count, so a
    /// deliberately-emptied library is never restored over. Once set, the gate is shut
    /// for this install and sync is strictly phone→server for library/playlist content.
    var libraryProvisioned: Bool {
        get { UserDefaults.standard.bool(forKey: "library.provisioned") }
        set { UserDefaults.standard.set(newValue, forKey: "library.provisioned") }
    }

    init(store: SubsonicStore, library: LibraryStore, playlists: PlaylistStore, stats: PlayStatsStore) {
        self.store = store
        self.library = library
        self.playlists = playlists
        self.stats = stats
        let d = UserDefaults.standard
        manualIDs = Set(d.stringArray(forKey: pinnedKey) ?? [])
        downloadRules = Set(d.stringArray(forKey: "downloads.rules") ?? [])
        failedIDs = Set(d.stringArray(forKey: "downloads.failed") ?? [])
        cellularAllowedIDs = Set(d.stringArray(forKey: "downloads.cellularAllowed") ?? [])
        pinnedIDs = manualIDs
        restoreDownloads()
    }

    var isConfigured: Bool { store.isConfigured }

    // MARK: - Automatic sync (no button — runs on launch/foreground)
    /// The one-time repair and a fresh-install restore run through the full sync; after
    /// that, opening the app is cheap.
    private var repairDone: Bool {
        get { UserDefaults.standard.bool(forKey: "sync.playlistRepairDone") }
        set { UserDefaults.standard.set(newValue, forKey: "sync.playlistRepairDone") }
    }
    /// Set after the first full catalog walk that records each server song's real path.
    /// Older installs cached the catalog without paths, so they need one full walk to
    /// match by file name; delta syncs only add new albums and would never backfill.
    private var pathCatalogDone: Bool {
        get { UserDefaults.standard.bool(forKey: "sync.pathCatalogDone") }
        set { UserDefaults.standard.set(newValue, forKey: "sync.pathCatalogDone") }
    }
    /// The server's media count at the last sync — the cheap "did anything change?" test.
    private var lastScanCount: Int {
        get { UserDefaults.standard.integer(forKey: "sync.lastScanCount") }
        set { UserDefaults.standard.set(newValue, forKey: "sync.lastScanCount") }
    }
    /// The missing playlist entries the last catalog diff ran for, so entries the
    /// server itself no longer has don't trigger a diff on every open.
    private var lastDiffedMissing: String {
        get { UserDefaults.standard.string(forKey: "sync.lastDiffedMissing") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "sync.lastDiffedMissing") }
    }
    private var lastPushedSignature: String {
        get { UserDefaults.standard.string(forKey: "sync.lastPushedSignature") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "sync.lastPushedSignature") }
    }
    /// Each server playlist's last-modified stamp as of our last look. The song-count
    /// probe can't see a song added to a playlist in the web UI; a moved stamp can.
    private var playlistStamps: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "sync.playlistStamps") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "sync.playlistStamps") }
    }
    private static func stamp(_ p: SubPlaylist) -> String { "\(p.changed ?? "")|\(p.songCount ?? -1)" }
    private func recordStamps(_ lists: [SubPlaylist]) {
        playlistStamps = Dictionary(lists.map { ($0.id, Self.stamp($0)) }, uniquingKeysWith: { a, _ in a })
    }

    /// One sync at a time. Foregrounding mid-walk used to start a second full walk on
    /// top of the first (and an interrupted one restarted from scratch every open).
    private var syncInFlight = false

    private enum ReconcileMode { case authoritative, merge, additive }

    /// A fingerprint of the user's playlists, so an automatic sync pushes only when
    /// something actually changed on the phone — not on every launch or foreground.
    private func playlistSignature() -> String {
        playlists.playlists
            .filter { $0.kind == .user || $0.kind == .liked }
            .map { "\($0.id)=\($0.name)=\($0.trackIDs.joined(separator: ","))" }
            .joined(separator: "|")
    }

    /// Runs on launch and foreground. The full catalog walk never happens here except
    /// once — a fresh install or the one-time repair. Normally it's a tiny probe: pull
    /// the delta only if the server's song count moved, bring down any new playlist, and
    /// push the phone's edits only when they changed. This is what keeps opening the app
    /// from re-syncing the whole library every time.
    func autoSyncIfAllowed() async {
        guard !syncInFlight, let client = store.client, !library.effectiveOffline else { return }
        if library.isCellular && !useMobileData { return }
        syncInFlight = true
        defer { syncInFlight = false }
        // Run the actual sync in an UNSTRUCTURED Task (not a child of the caller), so the
        // caller's cancellation can't reach it. Launched from pull-to-refresh and from
        // scene changes, the awaiting Task was being torn down mid-request, and that
        // cancellation ran straight into URLSession — killing every search3 at ~60ms
        // ("context canceled", httpStatus 0). The catalog never finished loading, so no
        // cover was ever fetched. Awaiting .value still waits for the real work to finish.
        await Task { await self.autoSyncBody(client) }.value
    }

    private func autoSyncBody(_ client: SubsonicClient) async {
        if shouldRestore() || !repairDone || !pathCatalogDone { await fullSync(); return }

        // Diff the catalog when the song count moved, or when a playlist points at a
        // server song the catalog lacks. The count alone isn't enough: an older build
        // recorded it before fetching, so a song it skipped stayed a greyed placeholder
        // with the count already "seen".
        let count = await serverSongCountChanged(client)
        let missing = playlists.serverEntriesMissing(from: library).sorted().joined(separator: ",")
        if count != nil || (!missing.isEmpty && missing != lastDiffedMissing) {
            // Record only once the diff landed, so a failed pull retries.
            if (try? await syncCatalogDelta(client)) != nil {
                if let count { lastScanCount = count }
                lastDiffedMissing = playlists.serverEntriesMissing(from: library).sorted().joined(separator: ",")
            }
            try? await reconcilePlaylists(client, mode: .merge)
        } else {
            try? await reconcilePlaylists(client, mode: .additive)
        }
        lastSynced = Date()
        reconcileDownloads()                    // downloaded playlists follow their edits
    }

    /// The server's media count if it differs from last sync, else nil. One cheap
    /// request that gates the catalog diff.
    private func serverSongCountChanged(_ client: SubsonicClient) async -> Int? {
        guard let status = try? await client.scanStatus(), !status.scanning else { return nil }
        return status.count != lastScanCount ? status.count : nil
    }

    /// Push the phone's playlists up when they differ from what we last sent. Fire-and-
    /// forget, called on backgrounding so an edit is mirrored promptly.
    func pushIfChanged() {
        guard store.isConfigured, !library.effectiveOffline, repairDone else { return }
        if library.isCellular && !useMobileData { return }
        guard playlistSignature() != lastPushedSignature else { return }
        Task { await pushPlaylists(); lastPushedSignature = playlistSignature() }
    }

    func setUseMobileData(_ on: Bool) {
        useMobileData = on
        UserDefaults.standard.set(on, forKey: "subsonic.useMobileData")
    }

    var dataUsedText: String {
        ByteCountFormatter.string(fromByteCount: Int64(dataUsedBytes), countStyle: .file)
    }
    func resetDataUsed() {
        dataUsedBytes = 0
        UserDefaults.standard.set(0, forKey: "subsonic.dataUsed")
    }
    private func addDataUsed(_ bytes: Int) {
        dataUsedBytes += bytes
        UserDefaults.standard.set(dataUsedBytes, forKey: "subsonic.dataUsed")
    }

    // MARK: - Full sync (streaming-client model: the server is the source of truth)
    /// The heavy path: walk the whole catalog, then reconcile playlists. Used by pull-to-
    /// refresh, the fresh-install restore, and the one-time repair — never on a plain app
    /// open (that goes through autoSyncIfAllowed's cheap probe).
    func syncNow() async {
        guard !syncInFlight else { return }
        syncInFlight = true
        defer { syncInFlight = false }
        // Run the walk in an unstructured Task so the caller's cancellation can't reach
        // it — see autoSyncIfAllowed.
        await Task { await self.fullSync() }.value
    }

    private func fullSync() async {
        guard let client = store.client else { return }
        state = .syncing
        do {
            try await syncCatalog(client)                        // read-only mirror for streaming + dedup
            pathCatalogDone = true    // paths are in; a later playlist/likes error mustn't re-walk
            if let status = try? await client.scanStatus() { lastScanCount = status.count }

            // Server wins for shared playlists on a fresh install or the one-time repair;
            // after that it's a three-way merge so neither side's edits are lost.
            let mode: ReconcileMode = (shouldRestore() || !repairDone) ? .authoritative : .merge
            try await reconcilePlaylists(client, mode: mode)
            try await syncLiked(client)

            repairDone = true
            libraryProvisioned = true
            reconcileDownloads()
            lastPushedSignature = playlistSignature()
            lastSynced = Date()
            state = .done
            progressText = nil
        } catch {
            progressText = nil
            state = .failed((error as? SubsonicError)?.errorDescription ?? error.localizedDescription)
        }
    }

    /// Bring playlists into agreement with the server, per mode. Content keys are
    /// backfilled first so merges compare by song identity, not by local filename.
    private func reconcilePlaylists(_ client: SubsonicClient, mode: ReconcileMode) async throws {
        playlists.reconcileKeys(using: library)
        let lists = try await client.serverPlaylists()
        switch mode {
        case .authoritative:
            progressText = "Restoring playlists…"
            let server = await resolve(lists, client)
            playlists.applyServerPlaylistsAuthoritative(server)
            await pushPhoneOnlyPlaylists(client, server: server)
            if let fresh = try? await client.serverPlaylists() { recordStamps(fresh) }
        case .merge:
            let server = await resolve(lists, client)
            playlists.mergeServerPlaylists(server, using: library)
            recordStamps(lists)
            await pushPlaylists()
        case .additive:
            // Cheap path: only resolve (fetch songs for) playlists the phone lacks, so a
            // new server playlist like hindi arrives without re-pulling everything...
            let haveIDs = Set(playlists.playlists.compactMap { $0.serverID })
            let haveNames = Set(playlists.playlists.filter { $0.kind == .user }.map { $0.name })
            let newOnes = lists.filter { !haveIDs.contains($0.id) && !haveNames.contains($0.name ?? "") }
            if !newOnes.isEmpty { playlists.applyServerPlaylists(await resolve(newOnes, client)) }
            // ...and the ones the phone has whose server stamp moved (a song added in the
            // web UI), merged before any push so the push can't overwrite that edit. With
            // no stamps yet (first run of this build) every known list merges once.
            let stamps = playlistStamps
            let moved = lists.filter { haveIDs.contains($0.id) && stamps[$0.id] != Self.stamp($0) }
            if !moved.isEmpty { playlists.mergeServerPlaylists(await resolve(moved, client), using: library) }
            recordStamps(lists)
            if playlistSignature() != lastPushedSignature { await pushPlaylists() }
        }
        lastPushedSignature = playlistSignature()
        progressText = nil
    }

    /// Resolve server playlists to full entries (one getPlaylist each) with a content key
    /// and a metadata snapshot per song.
    private func resolve(_ lists: [SubPlaylist], _ client: SubsonicClient) async -> [PlaylistStore.ServerPlaylist] {
        var out: [PlaylistStore.ServerPlaylist] = []
        for pl in lists {
            guard let (_, songs) = try? await client.playlist(id: pl.id) else { continue }
            let entries = songs.map { c -> PlaylistStore.ServerEntry in
                let t = client.track(from: c)
                return PlaylistStore.ServerEntry(
                    id: SubsonicID.prefix + c.id, key: t.contentKey,
                    meta: TrackMeta(title: t.title, artist: t.artist, album: t.album, duration: t.duration))
            }
            out.append(PlaylistStore.ServerPlaylist(serverID: pl.id, name: pl.name ?? "Playlist", entries: entries))
        }
        return out
    }

    /// The server's song count moved: diff the whole song list (a few paged search3
    /// requests, the same as the full sync) against the catalog we hold, fold in the new
    /// songs and drop the deleted ones in one rebuild. The old delta walked newest albums,
    /// but Navidrome dates an album by its OLDEST song, so a track added to an album the
    /// server already had never surfaced — not in search, and only as a placeholder in a
    /// playlist. Cover art is fetched only for the new songs.
    private func syncCatalogDelta(_ client: SubsonicClient) async throws {
        defer { progressText = nil }
        let fresh = try await fetchCatalog(client)
        guard !fresh.tracks.isEmpty else { return }          // never wipe on an empty reply
        let known = Set(library.remoteTracks.map { $0.id })
        let freshIDs = Set(fresh.tracks.map { $0.id })
        let added = fresh.tracks.filter { !known.contains($0.id) }
        let removed = known.subtracting(freshIDs)
        guard !added.isEmpty || !removed.isEmpty else { return }
        library.applyRemoteDelta(added: added, removedIDs: removed)
        let addedIDs = Set(added.map { $0.id })
        let jobs = fresh.idsByCover.compactMap { cover, ids -> (cover: String, ids: [String])? in
            let mine = ids.filter { addedIDs.contains($0) }
            return mine.isEmpty ? nil : (cover, mine)
        }
        Task { @MainActor [weak self] in await self?.backfillArtwork(jobs, client: client) }
    }

    /// Restore (server→library) is allowed only on a never-provisioned install whose
    /// library is genuinely empty. After that the gate is shut for this install.
    private func shouldRestore() -> Bool {
        !libraryProvisioned && library.isLocalEmpty && playlists.userPlaylistsEmpty
    }

    private func syncCatalog(_ client: SubsonicClient) async throws {
        // Every song in a few paged search3 requests (500 a page), then ONE merge into
        // the library. The old walk fetched each album separately and re-merged every
        // third album — a full re-sort, regroup and republish on the main thread each
        // time, ~113 of them for 340 albums, which is what froze the UI. Cover art
        // follows in the background, grouped by cover id (one fetch per album cover).
        let fresh = try await fetchCatalog(client)
        let hadArt = Set(library.remoteTracks.filter { $0.artworkData != nil }.map(\.id))
        library.mergeRemote(fresh.tracks, persist: true)     // the one merge + cache
        progressText = nil
        // Only covers we don't already hold.
        let jobs = fresh.idsByCover.compactMap { cover, ids -> (cover: String, ids: [String])? in
            ids.allSatisfy(hadArt.contains) ? nil : (cover, ids)
        }
        Task { @MainActor [weak self] in await self?.backfillArtwork(jobs, client: client) }
    }

    /// The server's whole song list, paged through search3. The running count is plain
    /// text, so it stays live for free. Throws on an empty list from a server that does
    /// have songs (this search form unsupported), so the cached catalog is never wiped.
    private func fetchCatalog(_ client: SubsonicClient) async throws
        -> (tracks: [Track], idsByCover: [String: [String]]) {
        var all: [Track] = []
        var idsByCover: [String: [String]] = [:]
        var offset = 0
        let pageSize = 500
        while true {
            let page = try await client.allSongs(size: pageSize, offset: offset)
            for c in page {
                let t = client.track(from: c)
                all.append(t)
                if let cover = c.coverArt { idsByCover[cover, default: []].append(t.id) }
            }
            offset += page.count
            progressText = "Syncing library… \(all.count) songs"
            if page.count < pageSize { break }
        }
        if all.isEmpty, let status = try? await client.scanStatus(), status.count > 0 {
            throw SubsonicError.malformed
        }
        return (all, idsByCover)
    }

    /// Fetch one thumbnail per album after the catalog is already usable, and apply
    /// them so artwork appears gradually instead of gating the whole sync.
    private func backfillArtwork(_ jobs: [(cover: String, ids: [String])], client: SubsonicClient) async {
        var art: [String: Data] = [:]
        for (i, job) in jobs.enumerated() {
            if let url = client.coverArtURL(id: job.cover, size: 400),
               let data = await Self.fetchThumbnail(url) {
                for id in job.ids { art[id] = data }
            }
            // Apply in batches so covers pop in as they arrive, not all at the end. Each
            // apply re-merges the library and rewrites the catalog cache, so batches are
            // wide (150 songs) to keep that to a handful of passes.
            if art.count >= 150 || i == jobs.count - 1 {
                library.applyRemoteArtwork(art)
                art.removeAll(keepingCapacity: true)
            }
        }
    }

    // MARK: - Manual refresh (per-playlist pull-to-refresh; the Settings artwork button)
    /// Drives the Settings artwork button so it reads as working, not dead.
    private(set) var isRefreshingArtwork = false

    /// Pull-to-refresh on one playlist. Re-pulls its songs straight from the server
    /// (getPlaylist — not the whole-catalog search that can miss a song), folds them into
    /// the catalog so they're real streamable tracks, refreshes the playlist's own
    /// metadata, order and song count, and force-fetches every one of its covers, even the
    /// ones the background backfill skipped. The lever for a playlist whose art or count
    /// came down wrong.
    func refreshPlaylist(_ playlistID: String) async {
        guard let client = store.client,
              let pl = playlists.playlists.first(where: { $0.id == playlistID }),
              let sid = pl.serverID,
              let (meta, songs) = try? await client.playlist(id: sid) else { return }
        // Make sure the songs are in the catalog, so art attaches and they stream.
        library.applyRemoteDelta(added: songs.map { client.track(from: $0) }, removedIDs: [])
        // Refresh this playlist's entries: metadata, order, count.
        let entries = songs.map { c -> PlaylistStore.ServerEntry in
            let t = client.track(from: c)
            return PlaylistStore.ServerEntry(
                id: SubsonicID.prefix + c.id, key: t.contentKey,
                meta: TrackMeta(title: t.title, artist: t.artist, album: t.album, duration: t.duration))
        }
        playlists.mergeServerPlaylists(
            [PlaylistStore.ServerPlaylist(serverID: sid, name: meta.name ?? pl.name, entries: entries)],
            using: library)
        // Force every cover here, past the "already fetched" shortcut.
        let jobs = songs.compactMap { c in c.coverArt.map { (cover: $0, ids: [SubsonicID.prefix + c.id]) } }
        await backfillArtwork(jobs, client: client)
    }

    /// The Settings artwork button, for server songs. The local Fetch Missing Artwork only
    /// ever touched files on the phone, so for streamed songs it did nothing — this re-pulls
    /// the catalog and fetches a cover for every server song that still has none.
    func refreshArtwork() async {
        guard let client = store.client, !isRefreshingArtwork else { return }
        isRefreshingArtwork = true
        defer { isRefreshingArtwork = false }
        guard let fresh = try? await fetchCatalog(client) else { return }
        library.mergeRemote(fresh.tracks, persist: true)
        let have = Set(library.remoteTracks.filter { $0.artworkData != nil }.map(\.id))
        let jobs = fresh.idsByCover.compactMap { cover, ids -> (cover: String, ids: [String])? in
            let miss = ids.filter { !have.contains($0) }
            return miss.isEmpty ? nil : (cover, miss)
        }
        await backfillArtwork(jobs, client: client)
    }

    /// Star / unstar a track on the server (push a Like up). Local-only tracks with
    /// no server copy are skipped.
    func setLiked(_ track: Track, liked: Bool) {
        guard let client = store.client, let sid = SubsonicID.serverID(for: track) else { return }
        Task { try? await client.star(id: sid, starred: liked) }
    }

    private func syncLiked(_ client: SubsonicClient) async throws {
        let songs = try await client.starredSongs()
        // Pull: fold server stars into Liked (union; never drops a local like).
        playlists.mergeLikedFromServer(songs.map { SubsonicID.prefix + $0.id })
    }

    /// Star any liked song that has a server copy but isn't starred on the server yet.
    /// Runs on every push path, so a like made while offline reaches the server on the
    /// next ordinary open — the immediate star at like-time can't, with no connection.
    private func pushLikedStars(_ client: SubsonicClient) async {
        guard let songs = try? await client.starredSongs() else { return }
        let starred = Set(songs.map { $0.id })
        for sid in likedServerIDs() where !starred.contains(sid) {
            try? await client.star(id: sid, starred: true)
        }
    }

    /// Server ids for the phone's currently-liked songs — each song's own server id, or a
    /// local file's server twin by content. Local-only songs with no server copy are
    /// skipped (there's nothing to star yet).
    private func likedServerIDs() -> [String] {
        guard let liked = playlists.liked else { return [] }
        return liked.trackIDs.compactMap { id in
            if id.hasPrefix(SubsonicID.prefix) { return String(id.dropFirst(SubsonicID.prefix.count)) }
            if let t = library.tracksByID[id], let twin = library.remoteTwin(of: t) {
                return SubsonicID.serverID(for: twin)
            }
            return nil
        }
    }

    // MARK: - Push local user playlists to the server (phone edits mirror up)
    /// Map a phone playlist's entries to server song ids — its own, or a local file's
    /// server twin. A local-only song with no server copy is dropped from the pushed
    /// copy (the server can't hold audio it doesn't have) but stays on the phone.
    /// `unmatched` counts the songs the server DOES seem to have (same title) yet no
    /// twin was found for — a failed match, not a phone-only song.
    /// `sent` is the phone entries that made it into `ids` — what the server will hold.
    private func mapSongIDs(_ pl: Playlist) -> (ids: [String], unmatched: [String], sent: [String]) {
        var ids: [String] = []
        var unmatched: [String] = []
        var sent: [String] = []
        for id in pl.trackIDs {
            if id.hasPrefix(SubsonicID.prefix) {
                ids.append(String(id.dropFirst(SubsonicID.prefix.count))); sent.append(id); continue
            }
            guard let t = library.tracksByID[id] else { continue }
            if let twin = library.remoteTwin(of: t), let sid = SubsonicID.serverID(for: twin) {
                ids.append(sid); sent.append(id)
            } else if library.serverHasTitle(t.title) {
                unmatched.append(t.title)
            }
        }
        return (ids, unmatched, sent)
    }

    /// Playlists held back from the last push because some songs failed to match —
    /// shown in Settings so a mismatch is visible instead of silently shrinking the
    /// server's copy (setPlaylist replaces the whole list).
    private(set) var pushWarning: String?

    /// Guards against two pushes running at once (background + foreground can each
    /// trigger one). Without it, both see a playlist with no server id yet and both
    /// create it — which is where the duplicate pairs on the server came from.
    private var pushInFlight = false

    /// Mirror the phone's user playlists up, idempotently. Each phone playlist maps to
    /// exactly one server playlist — by stored server id, else by name (adopting an
    /// existing one), else created fresh. Reconciling against the server's live list
    /// first means a lost or deleted server id is re-created, never duplicated, and a
    /// stale id never silently drops the playlist. Single-flighted.
    func pushPlaylists() async {
        guard let client = store.client, libraryProvisioned, !pushInFlight else { return }
        pushInFlight = true
        defer { pushInFlight = false }

        let serverLists = (try? await client.serverPlaylists()) ?? []
        let liveIDs = Set(serverLists.map(\.id))
        var idByName: [String: String] = [:]
        for s in serverLists { if let n = s.name { idByName[n] = s.id } }

        // A server list that changed since we last looked (edited in the web UI after
        // the last open) is merged in first — setPlaylist replaces the whole list, so
        // pushing the phone's copy blind would erase that edit.
        let stamps = playlistStamps
        let mine = Set(playlists.playlists.compactMap { $0.serverID })
        let moved = serverLists.filter { mine.contains($0.id) && stamps[$0.id] != nil && stamps[$0.id] != Self.stamp($0) }
        if !moved.isEmpty { playlists.mergeServerPlaylists(await resolve(moved, client), using: library) }

        var held: [String] = []
        for pl in playlists.playlists where pl.kind == .user {
            let (songIDs, unmatched, sent) = mapSongIDs(pl)
            guard !songIDs.isEmpty else { continue }
            let target = pl.serverID.flatMap { liveIDs.contains($0) ? $0 : nil } ?? idByName[pl.name]
            if target != nil && !unmatched.isEmpty {
                held.append("\(pl.name) (\(unmatched.count))")
                continue
            }
            do {
                if let target {
                    try await client.setPlaylist(id: target, songIDs: songIDs)
                    if pl.serverID != target { playlists.setServerID(target, forID: pl.id) }
                } else if let created = try await client.createPlaylist(name: pl.name, songIDs: songIDs) {
                    playlists.setServerID(created.id, forID: pl.id)
                    idByName[pl.name] = created.id   // guard a same-named sibling in this same pass
                }
                playlists.markSynced(id: pl.id, entryIDs: sent, using: library)
            } catch { /* best-effort per playlist */ }
        }
        pushWarning = held.isEmpty ? nil
            : "Not synced — songs didn't match the server: " + held.joined(separator: ", ")
        // Our own pushes moved the server's stamps; record them so the next open
        // doesn't mistake them for web-UI edits.
        if let fresh = try? await client.serverPlaylists() { recordStamps(fresh) }
        await pushLikedStars(client)
    }

    /// On a server-authoritative pass, push up only the playlists the server doesn't
    /// already have (by id or name) — a custom phone mix that was never on the server, or
    /// was cleared from it — without disturbing the ones the server owns.
    private func pushPhoneOnlyPlaylists(_ client: SubsonicClient, server: [PlaylistStore.ServerPlaylist]) async {
        let ids = Set(server.map(\.serverID))
        let names = Set(server.map(\.name))
        for pl in playlists.playlists where pl.kind == .user {
            if let sid = pl.serverID, ids.contains(sid) { continue }
            if names.contains(pl.name) { continue }
            let mapped = mapSongIDs(pl)
            guard !mapped.ids.isEmpty else { continue }
            if let created = try? await client.createPlaylist(name: pl.name, songIDs: mapped.ids) {
                playlists.setServerID(created.id, forID: pl.id)
                playlists.markSynced(id: pl.id, entryIDs: mapped.sent, using: library)
            }
        }
        await pushLikedStars(client)
    }

    // MARK: - Offline availability / downloads
    //
    // What should be on the phone = songs downloaded one by one (manualIDs) plus every
    // server song in a downloaded playlist or album (downloadRules), recomputed by
    // reconcileDownloads() after each sync and each change. So a downloaded playlist
    // stays downloaded: songs added later download, songs removed are deleted unless
    // another download still wants them. What IS on the phone is read from disk.

    // Snapshots of the downloads/cache directory filenames, rebuilt only when
    // cacheVersion changes. Lets availability() answer the id-keyed fallback from a set
    // instead of scanning both folders for every row on every scroll. ObservationIgnored
    // so filling them inside the observed availability() read doesn't churn the UI.
    @ObservationIgnored private var dlStems: Set<String> = []
    @ObservationIgnored private var cacheStems: Set<String> = []
    @ObservationIgnored private var stemsVersion = -1
    private func refreshStemsIfNeeded() {
        guard stemsVersion != cacheVersion else { return }
        dlStems = SubsonicCache.stems(in: SubsonicCache.downloadsDir)
        cacheStems = SubsonicCache.stems(in: SubsonicCache.dir)
        stemsVersion = cacheVersion
    }

    func availability(_ track: Track) -> Availability {
        if !SubsonicID.isRemote(track) { return .local }
        _ = cacheVersion
        guard let sid = SubsonicID.serverID(for: track) else { return .streams }
        let cacheURL = SubsonicCache.currentURL(for: track.url)
        refreshStemsIfNeeded()
        let stem = SubsonicCache.stem(sid)
        // Prefer the fast url-keyed check; fall back to the server id (via the snapshot)
        // for playlist placeholders whose url can't match the cache (a /pending path).
        if SubsonicCache.isDownloaded(cacheURL) || dlStems.contains(stem) { return .downloaded }
        if pinnedIDs.contains(sid) {
            if failedIDs.contains(sid) { return .failed }
            if queuedIDs.contains(sid) { return isWaitingForWiFi(sid) ? .waiting : .downloading }
        }
        return (SubsonicCache.cachedFile(for: cacheURL) != nil || cacheStems.contains(stem)) ? .cached : .streams
    }

    /// Fraction downloaded so far for a song being downloaded for offline, else nil.
    func downloadProgress(_ track: Track) -> Double? {
        guard let sid = SubsonicID.serverID(for: track), queuedIDs.contains(sid) else { return nil }
        return fetchProgress[sid] ?? 0
    }

    var isOnCellular: Bool { library.isCellular }

    private func isWaitingForWiFi(_ sid: String) -> Bool {
        library.isCellular && !downloadOnMobileData && !cellularAllowedIDs.contains(sid)
    }

    // Single songs (a song's ••• menu)
    func isManuallyDownloaded(_ track: Track) -> Bool {
        guard let sid = SubsonicID.serverID(for: track) else { return false }
        return manualIDs.contains(sid)
    }

    /// True when a downloaded playlist or album keeps this song on the phone.
    func isHeldByCollection(_ track: Track) -> Bool {
        guard let sid = SubsonicID.serverID(for: track) else { return false }
        return downloadRules.contains { serverIDs(forRule: $0).contains(sid) }
    }

    func download(_ track: Track, allowCellular: Bool = false) {
        guard SubsonicID.isRemote(track), let sid = SubsonicID.serverID(for: track) else { return }
        manualIDs.insert(sid)
        if allowCellular { cellularAllowedIDs.insert(sid) }
        saveDownloadState()
        reconcileDownloads()
    }

    func removeDownload(_ track: Track) {
        guard let sid = SubsonicID.serverID(for: track) else { return }
        manualIDs.remove(sid)
        saveDownloadState()
        reconcileDownloads()
    }

    // Playlists and albums: "playlist:<id>", "album:<id>"
    static func ruleKey(playlistID: String) -> String { "playlist:\(playlistID)" }
    static func ruleKey(albumID: String) -> String { "album:\(albumID)" }

    func isDownloadRule(_ key: String) -> Bool { downloadRules.contains(key) }

    func setDownloadRule(_ key: String, on: Bool, allowCellular: Bool = false) {
        if on {
            downloadRules.insert(key)
            if allowCellular { cellularAllowedIDs.formUnion(serverIDs(forRule: key)) }
        } else {
            downloadRules.remove(key)
        }
        saveDownloadState()
        reconcileDownloads()
    }

    /// Where a playlist's or album's songs stand, for its download button.
    struct CollectionStatus {
        var total = 0, done = 0, waiting = 0, failed = 0
        var partial = 0.0
        var fraction: Double { total == 0 ? 0 : (Double(done) + partial) / Double(total) }
        var complete: Bool { done == total }
    }

    func status(of tracks: [Track]) -> CollectionStatus {
        var s = CollectionStatus()
        for t in tracks where SubsonicID.isRemote(t) {
            s.total += 1
            switch availability(t) {
            case .downloaded: s.done += 1
            case .waiting: s.waiting += 1
            case .failed: s.failed += 1
            case .downloading: s.partial += downloadProgress(t) ?? 0
            default: break
            }
        }
        return s
    }

    // Downloads screen
    struct DownloadsSnapshot {
        var downloading: [Track] = [], waiting: [Track] = [], failed: [Track] = [], done: [Track] = []
    }

    func downloadsSnapshot() -> DownloadsSnapshot {
        _ = cacheVersion
        var s = DownloadsSnapshot()
        let byID = remoteTracksByID()
        for sid in pinnedIDs.sorted() {
            guard let t = byID[sid] else { continue }
            switch availability(t) {
            case .downloaded: s.done.append(t)
            case .waiting: s.waiting.append(t)
            case .failed: s.failed.append(t)
            case .downloading: s.downloading.append(t)
            default: break
            }
        }
        s.done.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        return s
    }

    func retryFailed() {
        failedIDs.removeAll()
        reconcileDownloads()
    }

    /// The one-tap override: queued downloads go now, over mobile data.
    func downloadWaitingOnMobileData() {
        let waiting = queuedIDs.filter(isWaitingForWiFi)
        guard !waiting.isEmpty else { return }
        cellularAllowedIDs.formUnion(waiting)
        BackgroundDownloads.shared.cancel(ids: waiting)       // re-queued below, allowed
        queuedIDs.subtract(waiting)
        saveDownloadState()
        reconcileDownloads(requeue: waiting)
    }

    func removeAllDownloads() {
        manualIDs.removeAll()
        downloadRules.removeAll()
        cellularAllowedIDs.removeAll()
        failedIDs.removeAll()
        BackgroundDownloads.shared.cancelAll()
        queuedIDs.removeAll()
        // Delete outright rather than leave it to reconcile, which holds deletion back
        // until the catalog has loaded: "Remove All" means now, whatever state we're in.
        let fm = FileManager.default
        if let files = try? fm.contentsOfDirectory(at: SubsonicCache.downloadsDir, includingPropertiesForKeys: nil) {
            for f in files { SubsonicCache.removeDownload(SubsonicCache.dir.appendingPathComponent(f.lastPathComponent)) }
        }
        saveDownloadState()
        reconcileDownloads()
    }

    func setDownloadOnMobileData(_ on: Bool) {
        downloadOnMobileData = on
        UserDefaults.standard.set(on, forKey: "downloads.onMobileData")
        if on { downloadWaitingOnMobileData() }
    }

    /// Bring the phone in line with what should be downloaded: queue what's missing,
    /// delete what nothing wants any more. Deletion only runs once the catalog is
    /// loaded, so a half-started app can never wipe your downloads.
    func reconcileDownloads(requeue: Set<String> = []) {
        downloadRules = downloadRules.filter(ruleTargetExists)
        var desired = manualIDs
        for rule in downloadRules { desired.formUnion(serverIDs(forRule: rule)) }
        pinnedIDs = desired
        failedIDs.formIntersection(desired)
        cellularAllowedIDs.formIntersection(desired)

        let fm = FileManager.default
        let desiredStems = Set(desired.map(SubsonicCache.stem))
        if !library.remoteTracks.isEmpty,
           let files = try? fm.contentsOfDirectory(at: SubsonicCache.downloadsDir, includingPropertiesForKeys: nil) {
            for f in files where !desiredStems.contains(f.deletingPathExtension().lastPathComponent) {
                SubsonicCache.removeDownload(SubsonicCache.dir.appendingPathComponent(f.lastPathComponent))
            }
        }
        let gone = queuedIDs.subtracting(desired)
        if !gone.isEmpty { BackgroundDownloads.shared.cancel(ids: gone); queuedIDs.subtract(gone) }

        if let client = store.client {
            let byID = remoteTracksByID()
            for sid in desired where !queuedIDs.contains(sid) && !failedIDs.contains(sid) {
                guard let t = byID[sid], !SubsonicCache.isDownloaded(t.url) else { continue }
                let rate = downloadQuality.bitRate
                let url: URL?
                if let rate { url = client.streamURL(id: sid, maxBitRate: rate, format: "mp3") }
                else { url = client.downloadURL(id: sid) }
                guard let url else { continue }
                let fileName = rate == nil ? t.url.lastPathComponent
                    : SubsonicCache.convertedDownload(for: t.url).lastPathComponent
                BackgroundDownloads.shared.enqueue(
                    id: sid, fileName: fileName, cacheName: t.url.lastPathComponent,
                    expectedBytes: Int64(t.duration * Double(rate ?? 0) * 125),
                    url: url,
                    allowCellular: downloadOnMobileData || cellularAllowedIDs.contains(sid) || requeue.contains(sid))
                queuedIDs.insert(sid)
            }
        }
        saveDownloadState()
        cacheVersion &+= 1
    }

    private func ruleTargetExists(_ rule: String) -> Bool {
        if rule.hasPrefix("playlist:") {
            let id = String(rule.dropFirst("playlist:".count))
            return playlists.playlists.contains { $0.id == id }
        }
        if rule.hasPrefix("album:") {
            // Albums are rebuilt from the catalog; keep the rule until it has loaded.
            let id = String(rule.dropFirst("album:".count))
            return library.albums.isEmpty || library.albums.contains { $0.id == id }
        }
        return false
    }

    private func serverIDs(forRule rule: String) -> Set<String> {
        var tracks: [Track] = []
        if rule.hasPrefix("playlist:") {
            let id = String(rule.dropFirst("playlist:".count))
            if let p = playlists.playlists.first(where: { $0.id == id }) {
                tracks = playlists.tracks(for: p, in: library)
            }
        } else if rule.hasPrefix("album:") {
            let id = String(rule.dropFirst("album:".count))
            tracks = library.albums.first { $0.id == id }?.tracks ?? []
        }
        // A song the phone holds as its own file resolves to that file: nothing to fetch.
        return Set(tracks.compactMap { SubsonicID.isRemote($0) ? SubsonicID.serverID(for: $0) : nil })
    }

    private func remoteTracksByID() -> [String: Track] {
        Dictionary(library.remoteTracks.compactMap { t in SubsonicID.serverID(for: t).map { ($0, t) } },
                   uniquingKeysWith: { a, _ in a })
    }

    private func downloadFinished(_ sid: String, landed: Bool, cancelled: Bool, bytes: Int64) {
        // A cancel is always ours (removed, or re-queued to go over mobile data), and
        // the bookkeeping was done when we cancelled. Acting on it here could clear a
        // song re-queued a moment ago.
        guard !cancelled else { return }
        queuedIDs.remove(sid)
        fetchProgress[sid] = nil
        if landed {
            failedIDs.remove(sid)
            addDataUsed(Int(bytes))
        } else if !cancelled && pinnedIDs.contains(sid) {
            failedIDs.insert(sid)
        }
        saveDownloadState()
        cacheVersion &+= 1
    }

    /// Startup: hook up the background session, carry earlier builds' downloads over,
    /// and restore links iOS may have cleared along with the stream cache.
    private func restoreDownloads() {
        let bg = BackgroundDownloads.shared
        bg.onProgress = { [weak self] sid, f in
            guard let self, self.queuedIDs.contains(sid) else { return }
            self.fetchProgress[sid] = f
        }
        bg.onFinished = { [weak self] sid, landed, cancelled, bytes in
            self?.downloadFinished(sid, landed: landed, cancelled: cancelled, bytes: bytes)
        }
        bg.onReconnected = { [weak self] ids in
            guard let self else { return }
            self.queuedIDs.formUnion(ids)    // reconnected tasks, learned once the async list lands
            self.cacheVersion &+= 1          // refresh their badges
        }
        bg.start()

        let fm = FileManager.default
        // Earlier builds kept downloads as plain files in the stream cache.
        let legacy = Set(manualIDs.map(SubsonicCache.stem))
        if let items = try? fm.contentsOfDirectory(at: SubsonicCache.dir, includingPropertiesForKeys: nil) {
            for u in items where !SubsonicCache.isLink(u) && legacy.contains(u.deletingPathExtension().lastPathComponent) {
                let dest = SubsonicCache.downloadedFile(for: u)
                if !fm.fileExists(atPath: dest.path) { try? fm.moveItem(at: u, to: dest) }
                SubsonicCache.link(u)
            }
        }
        if let files = try? fm.contentsOfDirectory(at: SubsonicCache.downloadsDir, includingPropertiesForKeys: nil) {
            for f in files { SubsonicCache.link(SubsonicCache.dir.appendingPathComponent(f.lastPathComponent)) }
        }
    }

    private func saveDownloadState() {
        let d = UserDefaults.standard
        d.set(Array(manualIDs), forKey: pinnedKey)
        d.set(Array(downloadRules), forKey: "downloads.rules")
        d.set(Array(failedIDs), forKey: "downloads.failed")
        d.set(Array(cellularAllowedIDs), forKey: "downloads.cellularAllowed")
    }

    /// What's on the phone from the server, split the way it's managed: downloads you
    /// chose (kept until removed) and the play cache (kept under 2 GB on its own).
    var storageSizes: (downloads: Int64, cache: Int64) {
        _ = cacheVersion
        return SubsonicCache.sizes()
    }

    /// Clears the play cache only. Downloads stay.
    func clearCache() { SubsonicCache.clear(); cacheVersion &+= 1 }

    // MARK: - Streaming seam (see PlayerEngine "Streaming (hybrid)")
    /// The song's file when it's already on the phone (downloaded or cached), else nil.
    /// A download is answered with the real file in the downloads folder, not the
    /// cache link to it: the player opens files, and links are one more thing to fail.
    func readyFile(for track: Track) -> URL? {
        guard SubsonicID.isRemote(track) else { return nil }
        let u = SubsonicCache.currentURL(for: track.url)
        if SubsonicCache.isDownloaded(u) {
            SubsonicCache.link(u)                    // for everything that checks the cache path
            return SubsonicCache.downloadedFile(for: u)
        }
        return SubsonicCache.cachedFile(for: u)      // original, or the copy kept from streaming
    }

    /// Where to stream a server song from, converted to MP3 at the chosen bitrate. nil
    /// for Original: then the player fetches the whole file and plays it with effects.
    func streamURL(for track: Track) -> URL? {
        guard !library.effectiveOffline, let client = store.client,
              let sid = SubsonicID.serverID(for: track), let rate = streamQuality.bitRate else { return nil }
        return client.streamURL(id: sid, maxBitRate: rate, format: "mp3")
    }

    /// A streamed song's whole file into the cache, so its next play gets the engine.
    /// That is a second fetch of the same song, so only on Wi-Fi (or with Sync on
    /// Mobile Data on); on mobile data the stream alone is the cost.
    /// Keep a copy of a song once it has streamed, at the streaming quality, so the
    /// next play is instant, works offline and gets the full engine. It's a second
    /// fetch of the song (AVPlayer's own bytes can't be kept), so on mobile data only
    /// when Sync on Mobile Data is on. Kept in the play cache (2 GB, least-played out first).
    func fillCacheIfAllowed(_ track: Track) {
        guard !library.isCellular || useMobileData else { return }
        guard let rate = streamQuality.bitRate else {
            Task { _ = await ensureLocal(track) }    // Original: the whole file
            return
        }
        guard let client = store.client, let sid = SubsonicID.serverID(for: track),
              readyFile(for: track) == nil else { return }
        Task {
            guard let url = try? await SubsonicCache.ensureCached(
                id: sid, suffix: "mp3", using: client, maxBitRate: rate, format: "mp3") else { return }
            addDataUsed((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            trimCache()
            cacheVersion &+= 1
        }
    }

    /// Lyrics from the server for a streamed song (Navidrome reads the file's tags or a
    /// .lrc beside it). nil on a network error, so a miss is only cached when the server
    /// actually answered.
    func serverLyrics(_ track: Track) async -> LyricsLoader.Fetched? {
        guard let client = store.client, let sid = SubsonicID.serverID(for: track),
              let list = try? await client.lyrics(songID: sid) else { return nil }
        let synced = list.first { $0.synced == true && !($0.line ?? []).isEmpty }
        let plain = list.first { $0.synced != true && !($0.line ?? []).isEmpty } ?? synced
        func lrc(_ l: SubStructuredLyrics) -> String {
            let off = l.offset ?? 0
            return (l.line ?? []).map { line in
                let ms = max(0, (line.start ?? 0) + off)
                return String(format: "[%02ld:%02ld.%02ld]", ms / 60000, (ms / 1000) % 60, (ms % 1000) / 10)
                    + (line.value ?? "")
            }.joined(separator: "\n")
        }
        let plainText = plain.map { ($0.line ?? []).compactMap(\.value).joined(separator: "\n") }
        return LyricsLoader.Fetched(synced: synced.map(lrc), plain: plainText)
    }

    /// Can this song start right now? Your own files and anything downloaded or cached
    /// always can; a song only on the server needs a connection.
    func canPlayNow(_ track: Track) -> Bool {
        if track.isRadio || SubsonicID.isRemote(track) {
            return readyFile(for: track) != nil || !library.effectiveOffline
        }
        return true
    }

    // MARK: - Quality, as the listener sees it
    /// The tag the player shows for a streamed server song.
    func streamFormat(_ track: Track) -> String? { streamQuality.bitRate.map { "MP3 \($0)" } }

    /// One line for a song's menu: where it plays from and at what quality.
    func qualityDescription(_ track: Track) -> String? {
        if track.isRadio { return nil }
        if !SubsonicID.isRemote(track) {
            return FormatTag.forFile(track.url, duration: track.duration).map { "\($0) · on this phone" }
        }
        let u = SubsonicCache.currentURL(for: track.url)
        if SubsonicCache.isDownloaded(u) {
            return FormatTag.forFile(SubsonicCache.downloadedFile(for: u), duration: track.duration)
                .map { "Downloaded · \($0)" }
        }
        if let c = SubsonicCache.cachedFile(for: u) {
            return FormatTag.forFile(c, duration: track.duration).map { "Cached · \($0)" }
        }
        if let rate = streamQuality.bitRate { return "Streams as MP3 \(rate)" }
        let original = FormatTag.forFile(track.url, duration: 0) ?? "original"
        return "Streams as \(original) · whole file first"
    }

    // MARK: - Playback seam + scrobble
    /// Resolve a track to a local file the engine can open — returns instantly for
    /// local files, downloads-then-returns for a remote one. nil if unreachable.
    func ensureLocal(_ track: Track) async -> URL? {
        if !SubsonicID.isRemote(track) {
            return FileManager.default.fileExists(atPath: track.url.path) ? track.url : nil
        }
        guard let client = store.client, let sid = SubsonicID.serverID(for: track) else {
            return SubsonicCache.isCached(track.url) ? track.url : nil
        }
        // Always the path under this launch's container, never the saved one.
        let cacheURL = SubsonicCache.currentURL(for: track.url)
        if SubsonicCache.isDownloaded(cacheURL) {
            SubsonicCache.link(cacheURL)
            return SubsonicCache.downloadedFile(for: cacheURL)
        }
        if SubsonicCache.isCached(cacheURL) { return cacheURL }
        if let running = inflight[sid] { return await running.value }
        // Wanted as a download but still queued: playing it now IS the download. Take it
        // off the queue (it would fetch the same file again) and keep the copy below.
        if queuedIDs.contains(sid) {
            BackgroundDownloads.shared.cancel(ids: [sid])
            queuedIDs.remove(sid)
        }
        // The song you asked for gets the whole connection while it loads.
        playbackFetches += 1
        if playbackFetches == 1 { BackgroundDownloads.shared.pause() }
        defer {
            playbackFetches -= 1
            if playbackFetches == 0 { BackgroundDownloads.shared.resume() }
        }
        // Cache at the quality this copy will be kept at. A pinned song is headed for the
        // downloads folder, so honour Download Quality; everything else lives in the play
        // cache, so honour Streaming Quality. At 320/192 that's an MP3 transcode saved as
        // .mp3 (its real type). Before this, play and prefetch always pulled the full
        // original — so a 320 listener's cache filled with FLACs that read "FLAC", because
        // prefetch (upcomingTrack) comes through here, not through the quality-aware stream.
        let quality = pinnedIDs.contains(sid) ? downloadQuality : streamQuality
        let rate = quality.bitRate
        let suffix = rate != nil ? "mp3" : (track.url.pathExtension.isEmpty ? "mp3" : track.url.pathExtension)
        fetchingIDs.insert(sid)
        fetchProgress[sid] = 0
        let task = Task<URL?, Never> {
            try? await SubsonicCache.ensureCached(id: sid, suffix: suffix, using: client,
                                                  maxBitRate: rate, format: rate != nil ? "mp3" : nil) { [weak self] f in
                Task { @MainActor in
                    guard let self, self.fetchingIDs.contains(sid) else { return }
                    self.fetchProgress[sid] = f
                }
            }
        }
        inflight[sid] = task
        let url = await task.value
        inflight[sid] = nil
        fetchingIDs.remove(sid)
        fetchProgress[sid] = nil
        if let url {
            addDataUsed((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            if pinnedIDs.contains(sid) {
                SubsonicCache.promote(url)      // it was wanted offline anyway
                failedIDs.remove(sid)
            } else {
                trimCache()
            }
        } else if pinnedIDs.contains(sid) {
            // Playing it pulled this song off the download queue above; if that fetch
            // failed, mark it failed — same as a background failure — so the ring offers
            // a retry instead of it silently dropping out until the next reconcile.
            failedIDs.insert(sid)
            saveDownloadState()
        }
        cacheVersion &+= 1
        // Promoted into the downloads folder: hand the player the file, not the link.
        if let url, SubsonicCache.isDownloaded(url) { return SubsonicCache.downloadedFile(for: url) }
        return url
    }

    /// Keep the play cache under its 2 GB ceiling by evicting its least-played files.
    /// Downloads neither count toward the ceiling nor get evicted: they used to be
    /// counted, so once downloads passed 2 GB every cached song was thrown out.
    private func trimCache() {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: SubsonicCache.dir,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]) else { return }
        let playsByStem: [String: Int] = stats.playCounts.reduce(into: [:]) { acc, kv in
            guard kv.key.hasPrefix(SubsonicID.prefix) else { return }
            acc[SubsonicCache.stem(String(kv.key.dropFirst(SubsonicID.prefix.count)))] = kv.value
        }
        // Read each file's size + mtime ONCE into a tuple, not per sort comparison.
        let entries = items.filter { !SubsonicCache.isLink($0) }.map { url -> (url: URL, size: Int, plays: Int, modified: Date) in
            let v = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return (url, v?.fileSize ?? 0, playsByStem[url.deletingPathExtension().lastPathComponent] ?? 0,
                    v?.contentModificationDate ?? .distantPast)
        }
        var total = entries.reduce(0) { $0 + $1.size }
        guard total > cacheCapBytes else { return }
        // Evict the least-played first (by your own plays), oldest breaking ties — so the
        // songs you keep returning to survive and one-time listens go first.
        let evictable = entries.sorted { $0.plays != $1.plays ? $0.plays < $1.plays : $0.modified < $1.modified }
        for e in evictable where total > cacheCapBytes {
            try? fm.removeItem(at: e.url)
            total -= e.size
        }
        cacheVersion &+= 1
    }

    func scrobble(_ track: Track) {
        guard let client = store.client, let sid = SubsonicID.serverID(for: track) else { return }
        Task { try? await client.scrobble(id: sid, submission: true) }
    }

    // MARK: - Helpers
    private static func fetchThumbnail(_ url: URL) async -> Data? {
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        return LibraryStore.thumbnail(from: data)
    }
}
