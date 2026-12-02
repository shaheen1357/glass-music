import SwiftUI
import UniformTypeIdentifiers

private struct ExportItem: Identifiable { let id = UUID(); let url: URL }

struct SettingsView: View {
    @Environment(PlayerEngine.self) private var player
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var playlists: PlaylistStore
    @EnvironmentObject var stats: PlayStatsStore
    @Environment(SubsonicSync.self) private var sync
    @Environment(SubsonicStore.self) private var subsonic
    @Environment(\.dismiss) private var dismiss
    @State private var showImport = false
    @State private var confirmRemoveDownloads = false
    @State private var showServer = false
    @State private var exportItem: ExportItem?
    @State private var showRestore = false
    @State private var restoreMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    SleepTimerMenu {
                        HStack {
                            Label("Sleep Timer", systemImage: "moon.zzz").foregroundStyle(.primary)
                            Spacer()
                            SleepStatusText().foregroundStyle(.secondary)
                        }
                    }
                    Toggle(isOn: Binding(
                        get: { player.autoplayEnabled },
                        set: { player.setAutoplayEnabled($0) }
                    )) {
                        Label("Autoplay", systemImage: "infinity").foregroundStyle(.primary)
                    }
                } header: {
                    Text("Playback")
                } footer: {
                    Text("When your music runs out, Autoplay keeps going with similar songs.")
                }

                Section {
                    Toggle(isOn: Binding(
                        get: { player.gaplessEnabled },
                        set: { player.setGaplessEnabled($0) }
                    )) {
                        Label("Gapless Playback", systemImage: "arrow.right.to.line").foregroundStyle(.primary)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Label("Crossfade", systemImage: "wave.3.forward").foregroundStyle(.primary)
                            Spacer()
                            Text(player.crossfadeDuration < 1 ? "Off" : "\(Int(player.crossfadeDuration))s")
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                        Slider(value: Binding(
                            get: { player.crossfadeDuration },
                            set: { player.setCrossfadeDuration($0) }
                        ), in: 0...12, step: 1)
                    }
                } header: {
                    Text("Track Transitions")
                } footer: {
                    Text("Gapless removes the silence between tracks. Crossfade blends the end of one track into the start of the next; while it's on it takes over from gapless.")
                }

                Section {
                    NavigationLink {
                        EqualizerView()
                    } label: {
                        Label("Equalizer", systemImage: "slider.vertical.3").foregroundStyle(.primary)
                    }
                    Toggle(isOn: Binding(
                        get: { player.normalizationEnabled },
                        set: { player.setNormalizationEnabled($0) }
                    )) {
                        Label("Volume Normalization", systemImage: "speaker.wave.2").foregroundStyle(.primary)
                    }
                } header: {
                    Text("Audio")
                } footer: {
                    Text("Volume normalization learns each track's loudness the first time you play it, then evens it out from the next play on.")
                }

                Section {
                    HStack {
                        Label("Songs", systemImage: "music.note")
                        Spacer()
                        Text("\(library.tracks.count)").foregroundStyle(.secondary)
                    }
                    Button { showImport = true } label: {
                        Label("Import Songs", systemImage: "square.and.arrow.down")
                    }
                    Button { Task { await library.scan(force: true); await sync.syncNow() } } label: {
                        HStack {
                            Label(library.isScanning || sync.state == .syncing ? "Refreshing…" : "Rescan Library",
                                  systemImage: "arrow.clockwise")
                            if library.isScanning || sync.state == .syncing { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(library.isScanning || sync.state == .syncing)
                    Button {
                        Task { await library.fetchMissingArtwork(); await sync.refreshArtwork() }
                    } label: {
                        HStack {
                            Label((library.isFetchingArtwork || sync.isRefreshingArtwork)
                                  ? "Fetching Artwork…" : "Fetch Missing Artwork",
                                  systemImage: "photo.on.rectangle.angled")
                            if library.isFetchingArtwork || sync.isRefreshingArtwork { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(library.isFetchingArtwork || sync.isRefreshingArtwork)
                } header: {
                    Text("Library")
                } footer: {
                    Text("Rescan re-reads your phone's own files and refreshes the library from the server. Fetch Missing Artwork fills in any blank cover — for songs on your phone and for songs that stream from the server.")
                }

                Section {
                    if subsonic.isConfigured {
                        HStack {
                            Label("Server", systemImage: "externaldrive.connected.to.line.below")
                            Spacer()
                            Text(subsonic.serverURLString).foregroundStyle(.secondary)
                                .lineLimit(1).truncationMode(.middle)
                        }
                        HStack {
                            Label("Account", systemImage: "person")
                            Spacer()
                            Text(subsonic.username).foregroundStyle(.secondary)
                        }
                        HStack {
                            Label("Library", systemImage: "music.note.list")
                            Spacer()
                            Text(syncStatusText).foregroundStyle(.secondary)
                        }
                        Toggle(isOn: $library.offlineOnly) {
                            Label("Offline Mode", systemImage: "wifi.slash")
                        }
                        if !library.isOnline {
                            Text("No connection — songs not on this phone are greyed out until you’re back online.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Toggle(isOn: Binding(get: { sync.useMobileData },
                                             set: { sync.setUseMobileData($0) })) {
                            Label("Sync on Mobile Data", systemImage: "antenna.radiowaves.left.and.right")
                        }
                        NavigationLink {
                            DownloadsView()
                        } label: {
                            HStack {
                                Label("Downloads", systemImage: "arrow.down.circle.fill")
                                Spacer()
                                Text(sizeText(sync.storageSizes.downloads)).foregroundStyle(.secondary)
                            }
                        }
                        Toggle(isOn: Binding(get: { sync.downloadOnMobileData },
                                             set: { sync.setDownloadOnMobileData($0) })) {
                            Label("Download on Mobile Data", systemImage: "arrow.down.circle")
                        }
                        // Original streams only after the whole file arrives (then full
                        // EQ and crossfade); 320 / 192 start in seconds, converted on the
                        // server. Download quality applies to downloads started from now.
                        Picker(selection: Binding(get: { sync.streamQuality },
                                                  set: { sync.setStreamQuality($0) })) {
                            ForEach(SubsonicSync.Quality.allCases) { Text($0.label).tag($0) }
                        } label: {
                            Label("Streaming Quality", systemImage: "waveform")
                        }
                        Picker(selection: Binding(get: { sync.downloadQuality },
                                                  set: { sync.setDownloadQuality($0) })) {
                            ForEach(SubsonicSync.Quality.allCases) { Text($0.label).tag($0) }
                        } label: {
                            Label("Download Quality", systemImage: "arrow.down.circle.fill")
                        }
                        HStack {
                            Label("Play Cache", systemImage: "internaldrive")
                            Spacer()
                            Text("\(sizeText(sync.storageSizes.cache)) of 2 GB").foregroundStyle(.secondary)
                        }
                        HStack {
                            Label("Data Used", systemImage: "chart.bar")
                            Spacer()
                            Text(sync.dataUsedText).foregroundStyle(.secondary)
                        }
                        // Two separate buttons for two separate things. The play cache
                        // is songs kept from playing; downloads are what you chose to keep.
                        Button(role: .destructive) { sync.clearCache() } label: {
                            Label("Clear Play Cache", systemImage: "trash")
                        }
                        Button(role: .destructive) { confirmRemoveDownloads = true } label: {
                            Label("Remove All Downloads", systemImage: "arrow.down.circle.dotted")
                        }
                        .disabled(sync.storageSizes.downloads == 0 && sync.downloadsSnapshot().downloading.isEmpty)
                        .confirmationDialog("Remove all downloads?", isPresented: $confirmRemoveDownloads,
                                            titleVisibility: .visible) {
                            Button("Remove All Downloads", role: .destructive) { sync.removeAllDownloads() }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Downloaded playlists and albums stop downloading. Songs stay on the server and still stream.")
                        }
                        Button(role: .destructive) { subsonic.signOut() } label: {
                            Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    } else {
                        Button { showServer = true } label: {
                            Label("Connect to Server", systemImage: "link")
                        }
                    }
                } header: {
                    Text("Server (Streaming)")
                } footer: {
                    Text("Your library and playlists sync automatically in the background — no button. Audio only moves when you play a track or tap download. On cellular, syncing waits unless Sync on Mobile Data is on, and downloads wait for Wi-Fi unless Download on Mobile Data is on. Downloads carry on when you leave the app.")
                }

                Section {
                    Button {
                        if let url = BackupService.makeFile(playlists: playlists, stats: stats) {
                            exportItem = ExportItem(url: url)
                        }
                    } label: {
                        Label("Export Backup", systemImage: "square.and.arrow.up").foregroundStyle(.primary)
                    }
                    Button { showRestore = true } label: {
                        Label("Restore from Backup", systemImage: "arrow.down.doc").foregroundStyle(.primary)
                    }
                } header: {
                    Text("Backup")
                } footer: {
                    Text("Saves your playlists, Liked Songs and play history to a file you can keep or move to a new phone. Your music files aren't included — they rebuild from the Music folder.")
                }

                Section("About") {
                    HStack {
                        Text("Version"); Spacer()
                        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–"
                        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "–"
                        Text("\(short) (\(build))")
                            .foregroundStyle(.secondary)
                    }
                    Text("Local hi-res player · FLAC, ALAC, AAC, MP3, WAV, AIFF")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .fileImporter(isPresented: $showImport,
                          allowedContentTypes: [.audio, .mp3, .mpeg4Audio, .wav, .aiff],
                          allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { library.importFiles(urls) }
            }
            .sheet(item: $exportItem) { ActivityView(items: [$0.url]) }
            .sheet(isPresented: $showServer) { ServerConnectSheet().environment(subsonic) }
            .fileImporter(isPresented: $showRestore, allowedContentTypes: [.json],
                          allowsMultipleSelection: false) { result in
                if case .success(let urls) = result, let url = urls.first {
                    let ok = BackupService.restore(from: url, playlists: playlists, stats: stats)
                    if ok { Haptics.success() }
                    restoreMessage = ok ? "Backup restored." : "Couldn't read that backup file."
                }
            }
            .alert("Restore", isPresented: Binding(get: { restoreMessage != nil },
                                                   set: { if !$0 { restoreMessage = nil } })) {
                Button("OK", role: .cancel) { }
            } message: { Text(restoreMessage ?? "") }
        }
    }

    private var syncStatusText: String {
        if let p = sync.progressText { return p }
        if let w = sync.pushWarning { return w }
        switch sync.state {
        case .syncing: return "Syncing…"
        case .failed(let m): return "Sync failed — \(m)"
        case .done, .idle: return sync.lastSynced == nil ? "Waiting to sync" : "Up to date"
        }
    }
    private func sizeText(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

// MARK: - Connect to a Subsonic / Navidrome server
struct ServerConnectSheet: View {
    @Environment(SubsonicStore.self) private var subsonic
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""
    @State private var user = ""
    @State private var password = ""
    @State private var connecting = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Server address", text: $url)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("Username", text: $user)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Password", text: $password)
                } footer: {
                    if case .failed(let m) = subsonic.state {
                        Text(m).foregroundStyle(.red)
                    } else {
                        Text("e.g. http://140.245.229.48:4533 — your own Navidrome/Subsonic server.")
                    }
                }
            }
            .navigationTitle("Connect to Server")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(connecting ? "Connecting…" : "Connect") {
                        connecting = true
                        Task {
                            await subsonic.connect(serverURL: url, username: user, password: password)
                            connecting = false
                            if subsonic.isConfigured { dismiss() }
                        }
                    }
                    .disabled(connecting || url.isEmpty || user.isEmpty || password.isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
