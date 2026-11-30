#import "GMNowPlayingViewController.h"
#import "GMApp.h"
#import "GMPlayer.h"
#import "GMTrack.h"
#import "GMSubsonicID.h"
#import "GMSubsonicClient.h"
#import "GMCache.h"
#import "GMPlaylistStore.h"
#import "GMLyricsViewController.h"

static NSString *GMFmtTime(NSTimeInterval s) {
    if (!(s > 0) || s != s) s = 0;
    int t = (int)s; return [NSString stringWithFormat:@"%d:%02d", t / 60, t % 60];
}

@implementation GMNowPlayingViewController {
    UIButton *_close;
    UIImageView *_art;
    UILabel *_title, *_artist, *_elapsed, *_remain;
    UISlider *_scrubber;
    UIButton *_prev, *_playBtn, *_next, *_shuffleBtn, *_repeatBtn;
    UIButton *_likeBtn, *_dlBtn, *_lyricsBtn;
    BOOL _scrubbing;
    NSString *_artKey;
    UIColor *_accent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.07 alpha:1];
    _accent = [UIColor colorWithRed:0.52 green:0.58 blue:0.98 alpha:1];

    _close = [UIButton buttonWithType:UIButtonTypeSystem];
    [_close setTitle:@"⌄" forState:UIControlStateNormal];
    _close.titleLabel.font = [UIFont systemFontOfSize:36];
    [_close setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [_close addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_close];

    _art = [[UIImageView alloc] init];
    _art.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1];
    _art.contentMode = UIViewContentModeScaleAspectFill;
    _art.clipsToBounds = YES; _art.layer.cornerRadius = 10;
    [self.view addSubview:_art];

    _title  = [self label:YES size:22 color:[UIColor whiteColor]];
    _artist = [self label:NO size:17 color:[UIColor colorWithWhite:0.7 alpha:1]];
    [self.view addSubview:_title]; [self.view addSubview:_artist];

    _scrubber = [[UISlider alloc] init];
    _scrubber.minimumTrackTintColor = _accent;
    [_scrubber addTarget:self action:@selector(scrubStart) forControlEvents:UIControlEventTouchDown];
    [_scrubber addTarget:self action:@selector(scrubEnd)
        forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    [self.view addSubview:_scrubber];

    _elapsed = [self label:NO size:12 color:[UIColor colorWithWhite:0.6 alpha:1]];
    _remain  = [self label:NO size:12 color:[UIColor colorWithWhite:0.6 alpha:1]];
    _remain.textAlignment = NSTextAlignmentRight;
    [self.view addSubview:_elapsed]; [self.view addSubview:_remain];

    _prev      = [self control:@"⏮" size:30 action:@selector(prev)];
    _playBtn   = [self control:@"▶"  size:46 action:@selector(playPause)];
    _next      = [self control:@"⏭" size:30 action:@selector(next)];
    _shuffleBtn = [self control:@"🔀" size:22 action:@selector(shuffle)];
    _repeatBtn  = [self control:@"🔁" size:22 action:@selector(repeatCycle)];
    for (UIButton *b in @[_prev, _playBtn, _next, _shuffleBtn, _repeatBtn]) [self.view addSubview:b];

    _likeBtn = [self control:@"♡" size:26 action:@selector(toggleLike)];
    _dlBtn   = [self control:@"⬇" size:24 action:@selector(download)];
    [self.view addSubview:_likeBtn]; [self.view addSubview:_dlBtn];

    _lyricsBtn = [self control:@"Lyrics" size:15 action:@selector(showLyrics)];
    _lyricsBtn.alpha = 0.75;
    [self.view addSubview:_lyricsBtn];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(update)
        name:GMPlayerDidChange object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(update)
        name:GMDownloadsChanged object:nil];
    [self update];
    [self loadArt];
}

- (UILabel *)label:(BOOL)bold size:(CGFloat)sz color:(UIColor *)c {
    UILabel *l = [[UILabel alloc] init];
    l.font = bold ? [UIFont boldSystemFontOfSize:sz] : [UIFont systemFontOfSize:sz];
    l.textColor = c; l.textAlignment = NSTextAlignmentCenter; l.adjustsFontSizeToFitWidth = YES;
    return l;
}
- (UIButton *)control:(NSString *)glyph size:(CGFloat)sz action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:glyph forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:sz];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat W = self.view.bounds.size.width, H = self.view.bounds.size.height;
    _close.frame = CGRectMake(8, 22, 54, 44);
    _dlBtn.frame = CGRectMake(W - 54, 22, 46, 44);
    _likeBtn.frame = CGRectMake(W - 102, 22, 46, 44);
    CGFloat side = MIN(W - 64, H * 0.42);
    _art.frame = CGRectMake((W - side) / 2, 80, side, side);
    CGFloat ty = CGRectGetMaxY(_art.frame) + 26;
    _title.frame  = CGRectMake(28, ty, W - 56, 28);
    _artist.frame = CGRectMake(28, ty + 30, W - 56, 22);
    CGFloat sy = CGRectGetMaxY(_artist.frame) + 26;
    _scrubber.frame = CGRectMake(28, sy, W - 56, 24);
    _elapsed.frame = CGRectMake(28, sy + 26, 60, 14);
    _remain.frame  = CGRectMake(W - 88, sy + 26, 60, 14);
    CGFloat cy = sy + 70, cw = W;
    _playBtn.frame    = CGRectMake(cw/2 - 35, cy, 70, 70);
    _prev.frame       = CGRectMake(cw/2 - 130, cy + 14, 60, 42);
    _next.frame       = CGRectMake(cw/2 + 70,  cy + 14, 60, 42);
    _shuffleBtn.frame = CGRectMake(40, cy + 18, 44, 34);
    _repeatBtn.frame  = CGRectMake(W - 84, cy + 18, 44, 34);
    _lyricsBtn.frame  = CGRectMake(W/2 - 60, cy + 92, 120, 34);
}

- (void)update {
    GMPlayer *p = [GMApp shared].player;
    GMTrack *t = p.currentTrack;
    _title.text = t.title ?: @"Not playing";
    _artist.text = t.artist ?: @"";
    BOOL liked = [[GMApp shared].playlists isLiked:t];
    [_likeBtn setTitle:(liked ? @"♥" : @"♡") forState:UIControlStateNormal];
    _likeBtn.alpha = t ? 1 : 0.3;
    BOOL dl = [[GMCache shared] isDownloaded:t], dling = [[GMCache shared] isDownloading:t];
    [_dlBtn setTitle:(dl ? @"✓" : (dling ? @"…" : @"⬇")) forState:UIControlStateNormal];
    _dlBtn.alpha = t ? 1 : 0.3;
    _lyricsBtn.alpha = t ? 0.75 : 0.25;
    _lyricsBtn.enabled = t != nil;
    [_playBtn setTitle:(p.isPlaying ? @"❚❚" : @"▶") forState:UIControlStateNormal];
    _shuffleBtn.alpha = p.shuffled ? 1.0 : 0.4;
    _repeatBtn.alpha = (p.repeatMode == GMRepeatOff) ? 0.4 : 1.0;
    [_repeatBtn setTitle:(p.repeatMode == GMRepeatOne ? @"🔂" : @"🔁") forState:UIControlStateNormal];
    if (!_scrubbing) {
        NSTimeInterval d = p.duration, c = p.currentTime;
        _scrubber.value = d > 0 ? (float)(c / d) : 0;
        _elapsed.text = GMFmtTime(c);
        _remain.text = d > 0 ? [@"-" stringByAppendingString:GMFmtTime(d - c)] : @"";
    }
    static NSString *shownFor; NSString *key = t.coverArtId ?: t.trackId;
    if (t && ![key isEqualToString:shownFor]) { shownFor = key; [self loadArt]; }
}

- (void)loadArt {
    GMTrack *t = [GMApp shared].player.currentTrack;
    GMSubsonicClient *client = [GMApp shared].client;
    if (!t || !t.isRemote || !client) { _art.image = t.artwork; return; }
    NSString *key = t.coverArtId ?: t.trackId; _artKey = key;
    NSString *serverId = t.coverArtId ?: [GMSubsonicID serverIDFor:t.trackId];
    __weak typeof(self) ws = self;
    [client coverArtForId:serverId size:600 done:^(NSData *data, NSError *error) {
        UIImage *img = data ? [UIImage imageWithData:data] : nil;
        __strong typeof(ws) sself = ws;
        if (img && sself && [sself->_artKey isEqualToString:key]) sself->_art.image = img;
    }];
}

- (void)toggleLike {
    GMTrack *t = [GMApp shared].player.currentTrack; if (!t) return;
    BOOL liked = ![[GMApp shared].playlists isLiked:t];
    [[GMApp shared].playlists setLiked:liked forTrack:t];
    if (t.isRemote && [GMApp shared].client)
        [[GMApp shared].client star:[GMSubsonicID serverIDFor:t.trackId] starred:liked];
    [self update];
}
- (void)download {
    GMTrack *t = [GMApp shared].player.currentTrack; if (!t) return;
    if ([[GMCache shared] isDownloaded:t]) [[GMCache shared] removeDownload:t];
    else [[GMCache shared] downloadTrack:t client:[GMApp shared].client];
    [self update];
}

- (void)showLyrics {
    GMTrack *t = [GMApp shared].player.currentTrack; if (!t) return;
    GMLyricsViewController *lv = [[GMLyricsViewController alloc] initWithTrack:t];
    lv.modalTransitionStyle = UIModalTransitionStyleCoverVertical;
    [self presentViewController:lv animated:YES completion:nil];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)playPause { [[GMApp shared].player togglePlayPause]; }
- (void)prev { [[GMApp shared].player previous]; }
- (void)next { [[GMApp shared].player next]; }
- (void)shuffle { [[GMApp shared].player toggleShuffle]; }
- (void)repeatCycle { [[GMApp shared].player cycleRepeat]; }
- (void)scrubStart { _scrubbing = YES; }
- (void)scrubEnd {
    _scrubbing = NO;
    NSTimeInterval d = [GMApp shared].player.duration;
    if (d > 0) [[GMApp shared].player seekTo:_scrubber.value * d];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

@end
