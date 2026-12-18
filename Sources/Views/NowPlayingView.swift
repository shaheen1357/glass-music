import SwiftUI
import MediaPlayer

// MARK: - Mini player (docked above the tab bar)
struct MiniPlayerView: View {
    @Environment(PlayerEngine.self) private var player
    @Binding var showNowPlaying: Bool

    var body: some View {
        if let track = player.currentTrack {
            // Full-width expand button: opens the player from ANY point that
            // isn't a transport glyph. Real content + .contentShape makes the
            // whole strip (Spacer + reserved control area) hittable despite iOS
            // 26's opaque-pixels hit-testing regression. The controls are an
            // OVERLAY (a sibling layer, NOT nested in the button), so their
            // glyphs capture their own taps and every gap falls through to open.
            Button { showNowPlaying = true } label: {
                HStack(spacing: 12) {
                    ArtworkView(id: track.id, data: track.artworkData, corner: 6)
                        .frame(width: 42, height: 42)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track.title).font(.subheadline.weight(.medium)).lineLimit(1)
                        Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Color.clear.frame(width: 132, height: 44)   // room under the controls
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .overlay(alignment: .trailing) {
                HStack(spacing: 6) {
                    Button { Haptics.tap(); player.previous() } label: {
                        Image(systemName: "backward.fill")
                            .font(.title3).frame(width: 36, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Previous")
                    Button { Haptics.tap(); player.togglePlayPause() } label: {
                        Group {
                            if player.isLoading {
                                ProgressView()                  // fetching from the server
                            } else if player.loadError != nil {
                                Image(systemName: "exclamationmark.circle").foregroundStyle(.red)
                            } else {
                                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            }
                        }
                        .font(.title3).frame(width: 40, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                    Button { Haptics.tap(); player.next() } label: {
                        Image(systemName: "forward.fill")
                            .font(.title3).frame(width: 36, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Next")
                }
                .foregroundStyle(.primary)
                .padding(.trailing, 12)
            }
            // Swipe the strip horizontally to skip (minimumDistance keeps tap-to-open working).
            .simultaneousGesture(
                DragGesture(minimumDistance: 24).onEnded { g in
                    guard abs(g.translation.width) > 50, abs(g.translation.width) > abs(g.translation.height) else { return }
                    Haptics.tap()
                    if g.translation.width < 0 { player.next() } else { player.previous() }
                }
            )
            .overlay(alignment: .bottom) { MiniProgressBar() }
        }
    }
}

// Isolates the mini-player's ~5Hz playhead. The currentTime read lives here, so
// the strip above — artwork, titles, transport glyphs, the skip gesture — stops
// rebuilding five times a second (the same fix ProgressScrubber makes for the
// full player). Only this 2pt line re-evaluates per tick.
private struct MiniProgressBar: View {
    @Environment(PlayerEngine.self) private var player
    var body: some View {
        GeometryReader { geo in
            let frac = player.duration > 0 ? min(1, max(0, player.currentTime / player.duration)) : 0
            Capsule().fill(Color.accentColor)
                .frame(width: geo.size.width * frac, height: 2)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .allowsHitTesting(false)
    }
}

// Isolates the ~4Hz playhead. Keeping the currentTime subscription inside this
// small view means the rest of Now Playing (menus, controls, blurred backdrop)
// doesn't rebuild four times a second — which was eating the first tap on the
// sleep-timer menu and re-decoding the backdrop every tick.
private struct ProgressScrubber: View {
    @Environment(PlayerEngine.self) private var player
    @State private var scrub: Double = 0
    @State private var isScrubbing = false

    var body: some View {
        VStack(spacing: 4) {
            if player.isLive {
                // A station has no length: no bar to drag, just what's on and how.
                Capsule().fill(.white.opacity(0.18)).frame(height: 4)
                    .padding(.vertical, 12)
                HStack {
                    Spacer()
                    FormatTagView(text: player.nowFormat ?? "LIVE")
                    Spacer()
                }
            } else {
                Slider(value: $scrub, in: 0...max(player.duration, 0.1),
                       onEditingChanged: { editing in
                           isScrubbing = editing
                           if !editing { player.seek(to: scrub) }
                       })
                .tint(.white)
                HStack {
                    Text(formatTime(scrub))
                    Spacer()
                    // Apple-Music style: the format sits between the times.
                    if let tag = player.nowFormat { FormatTagView(text: tag) }
                    Spacer()
                    Text("-" + formatTime(max(0, player.duration - scrub)))
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.white.opacity(0.65))
        .onAppear { scrub = player.currentTime }
        .onChange(of: player.currentTime) { _, newValue in
            if !isScrubbing { scrub = newValue }
        }
    }
}

/// The small format tag in the full player ("FLAC", "MP3 320", "LIVE · AAC 128"):
/// the same frosted white as the player's round buttons, so it reads as part of it.
struct FormatTagView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(.white.opacity(0.18), in: Capsule())
            .accessibilityLabel("Playing as \(text)")
    }
}

// MARK: - Full Now Playing screen
struct NowPlayingView: View {
    @Environment(PlayerEngine.self) private var player
    @EnvironmentObject var playlists: PlaylistStore
    @EnvironmentObject var library: LibraryStore
    @Binding var isPresented: Bool

    @State private var showQueue = false
    @State private var showAdd = false
    @State private var showLyrics = false
    @State private var showAlbum = false
    @State private var showArtist = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 8)
            artwork
            Spacer(minLength: 8)
            VStack(spacing: 16) {
                trackInfo
                ProgressScrubber()
                controls
                bottomBar
                utilityRow
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 8)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(background)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showQueue) {
            QueueView()
                .environment(player)
                .environmentObject(playlists)
                .presentationDetents([.medium, .large])
                .presentationBackground(.ultraThinMaterial)
        }
        .sheet(isPresented: $showAdd) {
            if let t = player.currentTrack {
                AddToPlaylistView(track: t).environmentObject(playlists).environmentObject(library)
            }
        }
        .sheet(isPresented: $showLyrics) {
            if let t = player.currentTrack {
                LyricsView(track: t).environment(player)
                    .presentationDetents([.large])
                    .presentationBackground(.ultraThinMaterial)
            }
        }
        .sheet(isPresented: $showAlbum) {
            if let t = player.currentTrack, let album = library.album(for: t) {
                NavigationStack { AlbumDetailView(album: album) }
                    .environment(player).environmentObject(playlists).environmentObject(library)
            }
        }
        .sheet(isPresented: $showArtist) {
            if let t = player.currentTrack, let artist = library.artist(for: t) {
                NavigationStack { ArtistDetailView(artist: artist) }
                    .environment(player).environmentObject(playlists).environmentObject(library)
            }
        }
    }

    // Dark scrim guarantees the white controls are always legible, whatever the artwork.
    private var background: some View {
        ZStack {
            if let data = player.currentTrack?.artworkData, let ui = UIImage(data: data) {
                Image(uiImage: ui)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .ignoresSafeArea()
                    .blur(radius: 45)
            } else {
                Color.black.ignoresSafeArea()
            }
            LinearGradient(colors: [.black.opacity(0.45), .black.opacity(0.82)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }

    private var topBar: some View {
        VStack(spacing: 12) {
            Capsule().fill(.white.opacity(0.5)).frame(width: 40, height: 5)
            HStack {
                circleButton("chevron.down") { isPresented = false }
                Spacer()
                Text("Now Playing").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.9))
                Spacer()
                Menu {
                    if let t = player.currentTrack {
                        Button { showAdd = true } label: { Label("Add to a Playlist…", systemImage: "text.badge.plus") }
                        Button { player.playNext(t) } label: { Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward") }
                        Button { player.addToQueue(t) } label: { Label("Play Last", systemImage: "text.line.last.and.arrowtriangle.forward") }
                        Button { playlists.toggleLike(t) } label: {
                            Label(playlists.isLiked(t) ? "Remove from Liked Songs" : "Love",
                                  systemImage: playlists.isLiked(t) ? "heart.slash" : "heart")
                        }
                        Divider()
                        if library.album(for: t) != nil {
                            Button { showAlbum = true } label: { Label("Go to Album", systemImage: "square.stack") }
                        }
                        if library.artist(for: t) != nil {
                            Button { showArtist = true } label: { Label("Go to Artist", systemImage: "music.mic") }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.headline).foregroundStyle(.white)
                        .frame(width: 38, height: 38).background(.white.opacity(0.18), in: Circle())
                }
            }
        }
        .padding(.top, 8)
        .contentShape(Rectangle())
        .gesture(DragGesture().onEnded { if $0.translation.height > 80 { isPresented = false } })
    }

    private func circleButton(_ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(.white.opacity(0.18), in: Circle())
        }
    }

    private var artwork: some View {
        ArtworkView(id: player.currentTrack?.id ?? "np", data: player.currentTrack?.artworkData, corner: 16)
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 300, maxHeight: 300)
            .scaleEffect(player.isPlaying ? 1.0 : 0.86)
            .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: player.isPlaying)
            // Swipe the cover left/right to change track.
            .gesture(
                DragGesture(minimumDistance: 30).onEnded { g in
                    guard abs(g.translation.width) > 60, abs(g.translation.width) > abs(g.translation.height) else { return }
                    Haptics.tap()
                    if g.translation.width < 0 { player.next() } else { player.previous() }
                }
            )
    }

    private var isLiked: Bool {
        if let track = player.currentTrack { return playlists.isLiked(track) }
        return false
    }

    private var trackInfo: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                // A station: the song on air on top, the station beneath, once it says.
                Text(player.liveTitle ?? player.currentTrack?.title ?? "")
                    .font(.title2.bold()).foregroundStyle(.white).lineLimit(1)
                Text(player.liveTitle != nil ? (player.currentTrack?.title ?? "") : (player.currentTrack?.artist ?? ""))
                    .font(.title3).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            }
            Spacer()
            Button {
                if let track = player.currentTrack { Haptics.tap(); playlists.toggleLike(track) }
            } label: {
                Image(systemName: isLiked ? "heart.fill" : "heart")
                    .font(.title2)
                    .foregroundStyle(isLiked ? Color.accentColor : .white.opacity(0.85))
            }
            .accessibilityLabel(isLiked ? "Remove from Liked Songs" : "Love")
        }
    }

    private var controls: some View {
        HStack {
            Button { Haptics.tap(); player.previous() } label: { Image(systemName: "backward.fill").font(.title) }
                .accessibilityLabel("Previous")
            Spacer()
            Button { Haptics.tap(.medium); player.togglePlayPause() } label: {
                if player.isLoading {
                    ProgressView().controlSize(.large).frame(width: 54, height: 54)
                } else if player.loadError != nil {
                    // Same signal as the mini player: tap to try again.
                    Image(systemName: "exclamationmark.circle").font(.system(size: 54)).foregroundStyle(.red)
                } else {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 54))
                }
            }
            .accessibilityLabel(player.isLoading ? "Loading"
                                : player.loadError != nil ? (player.loadError ?? "Couldn't play")
                                : player.isPlaying ? "Pause" : "Play")
            Spacer()
            Button { Haptics.tap(); player.next() } label: { Image(systemName: "forward.fill").font(.title) }
                .accessibilityLabel("Next")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
    }

    private var bottomBar: some View {
        HStack {
            Button { Haptics.select(); player.cycleShuffleMode() } label: {
                Image(systemName: player.isSmartShuffle ? "sparkles" : "shuffle")
                    .foregroundStyle(player.isShuffled || player.isSmartShuffle
                                     ? Color.accentColor : .white.opacity(0.8))
            }
            .accessibilityLabel("Shuffle")
            .accessibilityValue(player.isSmartShuffle ? "Smart" : (player.isShuffled ? "On" : "Off"))
            Spacer()
            VolumeSlider().frame(height: 28).frame(maxWidth: .infinity).padding(.horizontal, 16)
            Spacer()
            Button { Haptics.select(); player.cycleRepeat() } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                    .foregroundStyle(player.repeatMode == .off ? .white.opacity(0.8) : Color.accentColor)
            }
            .accessibilityLabel("Repeat")
            .accessibilityValue(player.repeatMode == .off ? "Off" : (player.repeatMode == .one ? "One" : "All"))
        }
        .font(.title3)
        .padding(.top, 4)
    }
}

// MARK: - utility row is defined as an extension member below

extension NowPlayingView {
    var utilityRow: some View {
        HStack {
            SleepTimerMenu {
                HStack(spacing: 6) {
                    Image(systemName: "moon.zzz")
                    if player.sleepTimerMinutes != nil || player.sleepAtTrackEnd {
                        SleepStatusText().font(.caption)
                    }
                }
                .foregroundStyle((player.sleepTimerMinutes != nil || player.sleepAtTrackEnd)
                                 ? Color.accentColor : .white.opacity(0.85))
            }
            Spacer()
            Button { showLyrics = true } label: {
                Image(systemName: "quote.bubble").foregroundStyle(.white.opacity(0.85))
            }
            Spacer()
            Button { showQueue = true } label: {
                Image(systemName: "list.bullet").foregroundStyle(.white.opacity(0.85))
            }
        }
        .font(.title3)
        .padding(.top, 2)
    }
}

// MARK: - System volume slider
struct VolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: .zero)
        view.showsRouteButton = true
        view.tintColor = .white
        return view
    }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}

// MARK: - Queue (editable: reorder / remove / clear)
struct QueueView: View {
    @Environment(PlayerEngine.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let current = player.currentTrack {
                    Section("Now Playing") {
                        TrackRow(track: current)
                            .listRowBackground(Color.clear)
                    }
                }
                if player.upNext.isEmpty {
                    Text("Nothing in the queue")
                        .foregroundStyle(.secondary)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } else {
                    Section {
                        ForEach(player.upNext) { track in
                            TrackRow(track: track, onPlay: { player.jump(to: track) })
                                .listRowBackground(Color.clear)
                        }
                            .onDelete { player.removeFromUpNext(at: $0) }
                            .onMove { player.moveUpNext(from: $0, to: $1) }
                    } header: {
                        HStack {
                            Text("Playing Next")
                            Spacer()
                            Button("Clear") { player.clearUpNext() }
                                .font(.subheadline).textCase(nil)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .navigationTitle("Playing Next")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
                if !player.upNext.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) { EditButton() }
                }
            }
        }
    }
}
