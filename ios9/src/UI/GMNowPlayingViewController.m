#import "GMNowPlayingViewController.h"
#import "GMApp.h"
#import "GMPlayer.h"
#import "GMTrack.h"
#import "GMSubsonicID.h"
#import "GMSubsonicClient.h"
#import "GMCache.h"
#import "GMPlaylistStore.h"
#import "GMLyricsViewController.h"
#import "GMIcons.h"
#import <QuartzCore/QuartzCore.h>

static NSString *GMFmtTime(NSTimeInterval s) {
    if (!(s > 0) || s != s) s = 0;
    int t = (int)s; return [NSString stringWithFormat:@"%d:%02d", t / 60, t % 60];
}

@implementation GMNowPlayingViewController {
    CAGradientLayer *_bg;
    UIButton *_close, *_queue;
    UILabel *_dots;
    UIImageView *_art, *_prevArt, *_nextArt;
    UILabel *_artist, *_title, *_subtitle;
    UILabel *_pArtist, *_pTitle, *_nArtist, *_nTitle;   // ghosted neighbour labels
    UISlider *_scrubber;
    UILabel *_elapsed, *_remain;
    UIButton *_prev, *_play, *_next, *_shuffle, *_repeat, *_like, *_dl;
    UIButton *_lyricsBtn;
    BOOL _scrubbing;
    NSString *_artKey, *_pKey, *_nKey;
    UIColor *_teal, *_ctrl, *_side, *_ink, *_mut, *_faint;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _teal  = [UIColor colorWithRed:0.525 green:0.690 blue:0.627 alpha:1];
    _ctrl  = [UIColor colorWithRed:0.77 green:0.78 blue:0.83 alpha:1];
    _side  = [UIColor colorWithRed:0.47 green:0.49 blue:0.57 alpha:1];
    _ink   = [UIColor colorWithRed:0.91 green:0.92 blue:0.96 alpha:1];
    _mut   = [UIColor colorWithRed:0.545 green:0.565 blue:0.627 alpha:1];
    _faint = [UIColor colorWithRed:0.43 green:0.455 blue:0.533 alpha:1];

    self.view.backgroundColor = [UIColor colorWithRed:0.098 green:0.114 blue:0.157 alpha:1];
    _bg = [CAGradientLayer layer];
    _bg.colors = @[(id)[UIColor colorWithRed:0.165 green:0.188 blue:0.259 alpha:1].CGColor,
                   (id)[UIColor colorWithRed:0.125 green:0.141 blue:0.200 alpha:1].CGColor,
                   (id)[UIColor colorWithRed:0.098 green:0.114 blue:0.157 alpha:1].CGColor];
    _bg.locations = @[@0, @0.5, @1];
    [self.view.layer insertSublayer:_bg atIndex:0];

    _close = [self iconButton:@"chevronDown" size:24 color:_ctrl action:@selector(close)];
    _queue = [self iconButton:@"queue" size:22 color:_ctrl action:@selector(showLyrics)];
    [self.view addSubview:_close]; [self.view addSubview:_queue];
    _dots = [self label:13 color:_mut align:NSTextAlignmentCenter]; _dots.text = @"•••";
    [self.view addSubview:_dots];

    _prevArt = [self artView]; _nextArt = [self artView];
    _prevArt.alpha = 0.22; _nextArt.alpha = 0.22;
    _art = [self artView];
    [self.view addSubview:_prevArt]; [self.view addSubview:_nextArt]; [self.view addSubview:_art];

    _pArtist = [self label:11 color:_faint align:NSTextAlignmentLeft];
    _pTitle  = [self label:11 color:_faint align:NSTextAlignmentLeft];
    _nArtist = [self label:11 color:_faint align:NSTextAlignmentRight];
    _nTitle  = [self label:11 color:_faint align:NSTextAlignmentRight];
    for (UILabel *l in @[_pArtist, _pTitle, _nArtist, _nTitle]) [self.view addSubview:l];

    _artist   = [self label:14 color:[UIColor colorWithRed:0.84 green:0.855 blue:0.894 alpha:1] align:NSTextAlignmentCenter];
    _title    = [self label:22 color:_ink align:NSTextAlignmentCenter]; _title.font = [UIFont systemFontOfSize:22 weight:UIFontWeightMedium];
    _subtitle = [self label:13 color:_mut align:NSTextAlignmentCenter];
    [self.view addSubview:_artist]; [self.view addSubview:_title]; [self.view addSubview:_subtitle];

    _scrubber = [[UISlider alloc] init];
    _scrubber.minimumTrackTintColor = _teal;
    _scrubber.maximumTrackTintColor = [UIColor colorWithWhite:1 alpha:0.12];
    UIImage *thumb = [GMIcons glyph:@"dot" size:14 color:_teal];
    [_scrubber setThumbImage:thumb forState:UIControlStateNormal];
    [_scrubber setThumbImage:thumb forState:UIControlStateHighlighted];
    [_scrubber addTarget:self action:@selector(scrubStart) forControlEvents:UIControlEventTouchDown];
    [_scrubber addTarget:self action:@selector(scrubEnd)
        forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    [self.view addSubview:_scrubber];

    _elapsed = [self label:11 color:_mut align:NSTextAlignmentLeft];
    _remain  = [self label:11 color:_mut align:NSTextAlignmentRight];
    [self.view addSubview:_elapsed]; [self.view addSubview:_remain];

    _shuffle = [self iconButton:@"shuffle" size:20 color:_side action:@selector(shuffle)];
    _repeat  = [self iconButton:@"repeat"  size:20 color:_side action:@selector(repeatCycle)];
    _prev    = [self iconButton:@"prev"    size:26 color:_ctrl action:@selector(prev)];
    _play    = [self iconButton:@"play"    size:40 color:_ink  action:@selector(playPause)];
    _next    = [self iconButton:@"next"    size:26 color:_ctrl action:@selector(next)];
    _like    = [self iconButton:@"heart"   size:22 color:_side action:@selector(toggleLike)];
    _dl      = [self iconButton:@"download" size:22 color:_side action:@selector(download)];
    for (UIButton *b in @[_shuffle, _repeat, _prev, _play, _next, _like, _dl]) [self.view addSubview:b];

    _lyricsBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    _lyricsBtn.layer.borderColor = [_teal colorWithAlphaComponent:0.5].CGColor;
    _lyricsBtn.layer.borderWidth = 1; _lyricsBtn.layer.cornerRadius = 17;
    [_lyricsBtn setAttributedTitle:[[NSAttributedString alloc] initWithString:@"LYRICS" attributes:@{
        NSKernAttributeName: @2.5, NSForegroundColorAttributeName: [UIColor colorWithRed:0.624 green:0.765 blue:0.718 alpha:1],
        NSFontAttributeName: [UIFont systemFontOfSize:11]}] forState:UIControlStateNormal];
    [_lyricsBtn addTarget:self action:@selector(showLyrics) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_lyricsBtn];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(update) name:GMPlayerDidChange object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(update) name:GMDownloadsChanged object:nil];
    [self update];
    [self loadArt];
}

#pragma mark - Builders

- (UILabel *)label:(CGFloat)sz color:(UIColor *)c align:(NSTextAlignment)a {
    UILabel *l = [[UILabel alloc] init];
    l.font = [UIFont systemFontOfSize:sz]; l.textColor = c; l.textAlignment = a;
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    return l;
}
- (UIImageView *)artView {
    UIImageView *v = [[UIImageView alloc] init];
    v.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
    v.contentMode = UIViewContentModeScaleAspectFill; v.clipsToBounds = YES;
    v.layer.cornerRadius = 5;
    return v;
}
- (UIButton *)iconButton:(NSString *)name size:(CGFloat)sz color:(UIColor *)c action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    [b setImage:[GMIcons glyph:name size:sz color:c] forState:UIControlStateNormal];
    b.adjustsImageWhenHighlighted = YES;
    if (sel) [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}
- (void)center:(UIView *)v at:(CGPoint)c box:(CGFloat)box {
    v.frame = CGRectMake(c.x - box / 2, c.y - box / 2, box, box);
}

#pragma mark - Layout

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat W = self.view.bounds.size.width, H = self.view.bounds.size.height;
    _bg.frame = self.view.bounds;

    _close.frame = CGRectMake(14, 22, 46, 46);
    _queue.frame = CGRectMake(W - 60, 22, 46, 46);
    _dots.frame  = CGRectMake(W / 2 - 40, 30, 80, 20);

    _artist.frame = CGRectMake(40, 78, W - 80, 20);

    CGFloat S = MIN(W * 0.30, H * 0.33); S = MIN(S, 250); S = MAX(S, 150);
    CGFloat Ssm = S * 0.82;
    CGFloat cy = 118 + S / 2;
    [self center:_art at:CGPointMake(W / 2, cy) box:S];
    [self center:_prevArt at:CGPointMake(W / 2 - S * 0.5 - Ssm * 0.06, cy) box:Ssm];
    [self center:_nextArt at:CGPointMake(W / 2 + S * 0.5 + Ssm * 0.06, cy) box:Ssm];

    CGFloat edge = 150;
    _pArtist.frame = CGRectMake(edge, cy - Ssm / 2 - 24, W / 2 - edge - S / 2, 16);
    _pTitle.frame  = CGRectMake(edge, cy + Ssm / 2 + 8,  W / 2 - edge - S / 2, 16);
    _nArtist.frame = CGRectMake(W / 2 + S / 2, cy - Ssm / 2 - 24, W / 2 - edge - S / 2, 16);
    _nTitle.frame  = CGRectMake(W / 2 + S / 2, cy + Ssm / 2 + 8,  W / 2 - edge - S / 2, 16);

    CGFloat ty = cy + S / 2 + 28;
    _title.frame    = CGRectMake(40, ty, W - 80, 28);
    _subtitle.frame = CGRectMake(40, ty + 32, W - 80, 20);

    CGFloat sy = ty + 78;
    CGFloat sx = W * 0.14;
    _elapsed.frame = CGRectMake(sx, sy - 2, 42, 18);
    _remain.frame  = CGRectMake(W - sx - 42, sy - 2, 42, 18);
    _scrubber.frame = CGRectMake(sx + 50, sy - 8, W - 2 * (sx + 50), 28);

    CGFloat ry = sy + 64;
    [self center:_shuffle at:CGPointMake(W / 2 - 210, ry) box:44];
    [self center:_repeat  at:CGPointMake(W / 2 - 150, ry) box:44];
    [self center:_prev    at:CGPointMake(W / 2 - 80,  ry) box:44];
    [self center:_play    at:CGPointMake(W / 2,       ry) box:68];
    [self center:_next    at:CGPointMake(W / 2 + 80,  ry) box:44];
    [self center:_like    at:CGPointMake(W / 2 + 150, ry) box:44];
    [self center:_dl      at:CGPointMake(W / 2 + 210, ry) box:44];

    _lyricsBtn.frame = CGRectMake(W / 2 - 59, ry + 58, 118, 34);
}

#pragma mark - State

- (void)update {
    GMPlayer *p = [GMApp shared].player;
    GMTrack *t = p.currentTrack;
    _artist.text = t.artist ?: @"";
    _title.text = t.title ?: @"Not playing";
    _subtitle.text = t.album ?: @"";

    [_play setImage:[GMIcons glyph:(p.isPlaying ? @"pause" : @"play") size:40 color:_ink] forState:UIControlStateNormal];

    [_shuffle setImage:[GMIcons glyph:@"shuffle" size:20 color:(p.shuffled ? _teal : _side)] forState:UIControlStateNormal];
    NSString *rName = (p.repeatMode == GMRepeatOne) ? @"repeatOne" : @"repeat";
    UIColor *rColor = (p.repeatMode == GMRepeatOff) ? _side : _teal;
    [_repeat setImage:[GMIcons glyph:rName size:20 color:rColor] forState:UIControlStateNormal];

    BOOL liked = [[GMApp shared].playlists isLiked:t];
    [_like setImage:[GMIcons glyph:(liked ? @"heartFill" : @"heart") size:22 color:(liked ? _teal : _side)] forState:UIControlStateNormal];
    _like.enabled = t != nil; _like.alpha = t ? 1 : 0.4;

    BOOL dl = [[GMCache shared] isDownloaded:t], dling = [[GMCache shared] isDownloading:t];
    [_dl setImage:[GMIcons glyph:(dl ? @"check" : @"download") size:22 color:(dl ? _teal : _side)] forState:UIControlStateNormal];
    _dl.alpha = dling ? 0.5 : (t ? 1 : 0.4); _dl.enabled = t != nil;

    _lyricsBtn.alpha = t ? 1 : 0.35; _lyricsBtn.enabled = t != nil;

    if (!_scrubbing) {
        NSTimeInterval d = p.duration, c = p.currentTime;
        _scrubber.value = d > 0 ? (float)(c / d) : 0;
        _elapsed.text = GMFmtTime(c);
        _remain.text = d > 0 ? [@"-" stringByAppendingString:GMFmtTime(d - c)] : @"";
    }

    // Neighbour labels from the queue.
    GMTrack *prevT = [self neighbour:-1], *nextT = [self neighbour:1];
    _pArtist.text = prevT.artist; _pTitle.text = prevT.title;
    _nArtist.text = nextT.artist; _nTitle.text = nextT.title;
    _prevArt.hidden = (prevT == nil); _nextArt.hidden = (nextT == nil);

    static NSString *shownFor; NSString *key = t.coverArtId ?: t.trackId;
    if (t && ![key isEqualToString:shownFor]) { shownFor = key; [self loadArt]; }
}

- (GMTrack *)neighbour:(NSInteger)delta {
    GMPlayer *p = [GMApp shared].player;
    NSArray *q = p.queue; GMTrack *cur = p.currentTrack;
    if (!cur || !q.count) return nil;
    NSInteger i = [q indexOfObject:cur];
    if (i == NSNotFound) return nil;
    NSInteger j = i + delta;
    return (j >= 0 && j < (NSInteger)q.count) ? q[j] : nil;
}

#pragma mark - Artwork

- (void)loadArt {
    [self loadArtFor:[GMApp shared].player.currentTrack into:_art keyRef:&_artKey size:600];
    [self loadArtFor:[self neighbour:-1] into:_prevArt keyRef:&_pKey size:300];
    [self loadArtFor:[self neighbour:1]  into:_nextArt keyRef:&_nKey size:300];
}

- (void)loadArtFor:(GMTrack *)t into:(UIImageView *)iv keyRef:(NSString *__strong *)keyRef size:(NSInteger)size {
    if (!t) { iv.image = nil; *keyRef = nil; return; }
    GMSubsonicClient *client = [GMApp shared].client;
    if (!t.isRemote || !client) { iv.image = t.artwork; *keyRef = t.trackId; return; }
    NSString *key = t.coverArtId ?: t.trackId; *keyRef = key;
    NSString *serverId = t.coverArtId ?: [GMSubsonicID serverIDFor:t.trackId];
    __weak typeof(self) ws = self; __weak UIImageView *wiv = iv;
    [client coverArtForId:serverId size:size done:^(NSData *data, NSError *error) {
        UIImage *img = data ? [UIImage imageWithData:data] : nil;
        __strong typeof(ws) sself = ws; __strong UIImageView *siv = wiv;
        if (img && sself && siv && [*keyRef isEqualToString:key]) siv.image = img;
    }];
}

#pragma mark - Actions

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
