#import "GMPlayer.h"
#import "GMTrack.h"
#import "GMSubsonicID.h"
#import "GMSubsonicClient.h"
#import "GMCache.h"
#import "GMPlayStats.h"
#import "GMApp.h"
#import "GMLibraryStore.h"
#import "GMMixBuilder.h"
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>

NSString *const GMPlayerDidChange = @"GMPlayerDidChange";

@interface GMPlayer ()
@property (nonatomic, strong) AVPlayer *avPlayer;
@property (nonatomic, strong) NSArray<GMTrack *> *queue;
@property (nonatomic, assign) NSInteger index;
@property (nonatomic, assign) BOOL isPlaying;
@property (nonatomic, strong) id timeObserver;
@property (nonatomic, strong) NSArray<GMTrack *> *baseOrder;   // pre-shuffle order
@property (nonatomic, strong) NSTimer *sleepTimer;
@end

@implementation GMPlayer

static NSString *const kStreamKbps = @"gm.stream.kbps";
static NSString *const kOffline    = @"gm.offline";
static NSString *const kAutoplay   = @"gm.autoplay";

- (instancetype)init {
    if ((self = [super init])) {
        _queue = @[]; _index = -1;
        NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
        _streamKbps = [d objectForKey:kStreamKbps] ? [d integerForKey:kStreamKbps] : 320;
        _offlineOnly = [d boolForKey:kOffline];
        _autoplayEnabled = [d objectForKey:kAutoplay] ? [d boolForKey:kAutoplay] : YES;
        [self setupRemoteCommands];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(itemEnded:)
            name:AVPlayerItemDidPlayToEndTimeNotification object:nil];
    }
    return self;
}

- (void)setStreamKbps:(NSInteger)kbps {
    _streamKbps = kbps;
    [[NSUserDefaults standardUserDefaults] setInteger:kbps forKey:kStreamKbps];
}
- (void)setOfflineOnly:(BOOL)offlineOnly {
    _offlineOnly = offlineOnly;
    [[NSUserDefaults standardUserDefaults] setBool:offlineOnly forKey:kOffline];
}
- (void)setAutoplayEnabled:(BOOL)autoplayEnabled {
    _autoplayEnabled = autoplayEnabled;
    [[NSUserDefaults standardUserDefaults] setBool:autoplayEnabled forKey:kAutoplay];
}

- (GMTrack *)currentTrack {
    return (self.index >= 0 && self.index < (NSInteger)self.queue.count) ? self.queue[self.index] : nil;
}

#pragma mark - Transport

- (void)playTracks:(NSArray<GMTrack *> *)tracks startAt:(NSInteger)index {
    if (!tracks.count) return;
    if (self.offlineOnly) {
        GMTrack *wanted = (index >= 0 && index < (NSInteger)tracks.count) ? tracks[index] : nil;
        NSMutableArray *playable = [NSMutableArray array];
        for (GMTrack *t in tracks)
            if (![t isRemote] || [[GMCache shared] localURLForTrack:t]) [playable addObject:t];
        if (!playable.count) return;                    // nothing downloaded to play offline
        NSInteger ni = wanted ? [playable indexOfObject:wanted] : 0;
        tracks = playable; index = (ni == NSNotFound) ? 0 : ni;
    }
    self.baseOrder = tracks;
    if (self.shuffled) {
        GMTrack *first = (index >= 0 && index < (NSInteger)tracks.count) ? tracks[index] : tracks[0];
        self.queue = [self shuffledFrom:tracks keepingFirst:first];
        self.index = 0;
    } else {
        self.queue = tracks;
        self.index = MAX(0, MIN(index, (NSInteger)tracks.count - 1));
    }
    [self startCurrent];
}

- (void)startCurrent {
    GMTrack *t = self.currentTrack;
    if (!t) return;
    NSURL *url = [[GMCache shared] localURLForTrack:t];   // downloaded copy plays offline
    if (!url) {
        if (self.offlineOnly && t.isRemote) { [self stop]; return; }   // offline: don't stream
        if (t.isRemote && self.client) {
            url = [self.client streamURLForId:[GMSubsonicID serverIDFor:t.trackId]
                                   maxBitRate:self.streamKbps format:@"mp3"];
        } else if (t.url) {
            url = t.url;
        }
    }
    if (!url) return;

    [self teardownTimeObserver];
    self.avPlayer = [AVPlayer playerWithURL:url];
    [self addTimeObserver];
    [self.avPlayer play];
    self.isPlaying = YES;
    if (![t.trackId hasPrefix:@"radio:"]) [[GMPlayStats shared] recordPlay:t.trackId];   // live radio isn't a library song
    if (t.isRemote) [self.client scrobble:[GMSubsonicID serverIDFor:t.trackId]];
    [self updateNowPlaying];
    [self changed];
}

- (void)togglePlayPause {
    if (!self.avPlayer) { if (self.currentTrack) [self startCurrent]; return; }
    if (self.isPlaying) { [self.avPlayer pause]; self.isPlaying = NO; }
    else { [self.avPlayer play]; self.isPlaying = YES; }
    [self updateNowPlaying]; [self changed];
}

- (void)next {
    if (!self.queue.count) return;
    if (self.index + 1 < (NSInteger)self.queue.count) { self.index++; [self startCurrent]; }
    else if (self.repeatMode == GMRepeatAll) { self.index = 0; [self startCurrent]; }
    else if ([self appendAutoplay]) { self.index++; [self startCurrent]; }
    else { [self stop]; }
}

// When the queue runs out: keep going with a favourites-leaning tail from the
// library (never for live radio). Returns YES if it added anything.
- (BOOL)appendAutoplay {
    GMTrack *current = self.currentTrack;
    if (!self.autoplayEnabled || [current.trackId hasPrefix:@"radio:"]) return NO;
    NSArray *all = [GMApp shared].library.tracks;
    if (all.count < 2) return NO;
    NSMutableSet *have = [NSMutableSet set];
    for (GMTrack *t in self.queue) [have addObject:t.trackId];
    NSMutableArray *tail = [NSMutableArray array];
    for (GMTrack *t in [GMMixBuilder autoplayFrom:all limit:20])
        if (![have containsObject:t.trackId]) [tail addObject:t];
    if (!tail.count) return NO;
    NSMutableArray *q = [self.queue mutableCopy];
    [q addObjectsFromArray:tail];
    self.queue = q; self.baseOrder = q;
    return YES;
}

- (void)previous {
    if (self.currentTime > 3 || self.index == 0) { [self seekTo:0]; return; }
    if (self.index > 0) { self.index--; [self startCurrent]; }
}

- (void)itemEnded:(NSNotification *)n {
    if (n.object != self.avPlayer.currentItem) return;
    if (self.repeatMode == GMRepeatOne) { [self seekTo:0]; [self.avPlayer play]; return; }
    [self next];
}

- (void)stop {
    [self.avPlayer pause]; self.isPlaying = NO;
    [self updateNowPlaying]; [self changed];
}

- (void)seekTo:(NSTimeInterval)seconds {
    [self.avPlayer seekToTime:CMTimeMakeWithSeconds(MAX(0, seconds), 600)];
    [self updateNowPlaying]; [self changed];
}

#pragma mark - Shuffle / repeat

- (void)toggleShuffle {
    self.shuffled = !self.shuffled;
    GMTrack *current = self.currentTrack;
    if (self.shuffled) {
        self.queue = [self shuffledFrom:(self.baseOrder ?: self.queue) keepingFirst:current];
        self.index = 0;
    } else if (self.baseOrder) {
        NSInteger i = current ? [self.baseOrder indexOfObject:current] : NSNotFound;
        self.queue = self.baseOrder;
        self.index = (i == NSNotFound) ? 0 : i;
    }
    [self changed];
}

- (NSArray<GMTrack *> *)shuffledFrom:(NSArray<GMTrack *> *)tracks keepingFirst:(GMTrack *)first {
    NSMutableArray *rest = [tracks mutableCopy];
    if (first) [rest removeObject:first];
    for (NSUInteger i = rest.count; i > 1; i--) {
        NSUInteger j = arc4random_uniform((uint32_t)i);
        [rest exchangeObjectAtIndex:i - 1 withObjectAtIndex:j];
    }
    NSMutableArray *out = [NSMutableArray array];
    if (first) [out addObject:first];
    [out addObjectsFromArray:rest];
    return out;
}

- (void)cycleRepeat {
    self.repeatMode = (self.repeatMode == GMRepeatOff) ? GMRepeatAll
                    : (self.repeatMode == GMRepeatAll) ? GMRepeatOne : GMRepeatOff;
    [self changed];
}

#pragma mark - Sleep timer

- (void)startSleepTimer:(NSInteger)minutes {
    [self cancelSleepTimer];
    if (minutes <= 0) { [self changed]; return; }
    _sleepMinutes = minutes;
    _sleepFireDate = [NSDate dateWithTimeIntervalSinceNow:minutes * 60];
    self.sleepTimer = [NSTimer scheduledTimerWithTimeInterval:minutes * 60 target:self
        selector:@selector(sleepFired) userInfo:nil repeats:NO];
    [self changed];
}
- (void)cancelSleepTimer {
    [self.sleepTimer invalidate]; self.sleepTimer = nil;
    _sleepMinutes = 0; _sleepFireDate = nil;
    [self changed];
}
- (void)sleepFired { [self stop]; [self cancelSleepTimer]; }

#pragma mark - Time / now playing

- (NSTimeInterval)currentTime {
    CMTime t = self.avPlayer.currentTime;
    return CMTIME_IS_NUMERIC(t) ? CMTimeGetSeconds(t) : 0;
}
- (NSTimeInterval)duration {
    GMTrack *t = self.currentTrack;
    CMTime d = self.avPlayer.currentItem.duration;
    if (CMTIME_IS_NUMERIC(d) && CMTimeGetSeconds(d) > 0) return CMTimeGetSeconds(d);
    return t ? t.duration : 0;
}

- (void)addTimeObserver {
    __weak typeof(self) ws = self;
    self.timeObserver = [self.avPlayer addPeriodicTimeObserverForInterval:CMTimeMake(1, 2)
        queue:dispatch_get_main_queue() usingBlock:^(CMTime time) { [ws changed]; }];
}
- (void)teardownTimeObserver {
    if (self.timeObserver) { [self.avPlayer removeTimeObserver:self.timeObserver]; self.timeObserver = nil; }
}

- (void)updateNowPlaying {
    GMTrack *t = self.currentTrack;
    if (!t) { [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = nil; return; }
    NSMutableDictionary *info = [@{
        MPMediaItemPropertyTitle: t.title ?: @"",
        MPMediaItemPropertyArtist: t.artist ?: @"",
        MPMediaItemPropertyAlbumTitle: t.album ?: @"",
        MPMediaItemPropertyPlaybackDuration: @(self.duration),
        MPNowPlayingInfoPropertyElapsedPlaybackTime: @(self.currentTime),
        MPNowPlayingInfoPropertyPlaybackRate: @(self.isPlaying ? 1.0 : 0.0),
    } mutableCopy];
    if (t.artwork) {
        info[MPMediaItemPropertyArtwork] = [[MPMediaItemArtwork alloc] initWithImage:t.artwork];
    }
    [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = info;
}

- (void)setupRemoteCommands {
    MPRemoteCommandCenter *c = [MPRemoteCommandCenter sharedCommandCenter];
    __weak typeof(self) ws = self;
    [c.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) {
        if (!ws.isPlaying) [ws togglePlayPause]; return MPRemoteCommandHandlerStatusSuccess; }];
    [c.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) {
        if (ws.isPlaying) [ws togglePlayPause]; return MPRemoteCommandHandlerStatusSuccess; }];
    [c.togglePlayPauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) {
        [ws togglePlayPause]; return MPRemoteCommandHandlerStatusSuccess; }];
    [c.nextTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) {
        [ws next]; return MPRemoteCommandHandlerStatusSuccess; }];
    [c.previousTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) {
        [ws previous]; return MPRemoteCommandHandlerStatusSuccess; }];
}

- (void)changed {
    [[NSNotificationCenter defaultCenter] postNotificationName:GMPlayerDidChange object:self];
}

- (void)dealloc {
    [self teardownTimeObserver];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
