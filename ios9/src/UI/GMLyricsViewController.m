#import "GMLyricsViewController.h"
#import "GMLyricsService.h"
#import "GMTrack.h"
#import "GMApp.h"
#import "GMPlayer.h"

@interface GMLyricsViewController () <UITableViewDataSource, UITableViewDelegate>
@end

@implementation GMLyricsViewController {
    GMTrack *_track;
    NSArray<GMLyricLine *> *_synced;
    NSString *_plain;
    BOOL _loaded;
    NSInteger _active;          // index of current line, -1 if none
    BOOL _userScrolling;
    UITableView *_table;        // karaoke
    UITextView *_text;          // plain
    UILabel *_status;           // loading / "No Lyrics"
    UILabel *_titleLabel, *_artistLabel;
}

- (instancetype)initWithTrack:(GMTrack *)track {
    if ((self = [super init])) { _track = track; _active = -1; }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.06 alpha:1];

    UIButton *done = [UIButton buttonWithType:UIButtonTypeSystem];
    [done setTitle:@"Done" forState:UIControlStateNormal];
    done.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [done setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [done addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    done.frame = CGRectMake(0, 24, 80, 44);
    done.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [self.view addSubview:done];

    _titleLabel  = [self label:YES size:18 color:[UIColor whiteColor]];
    _artistLabel = [self label:NO size:14 color:[UIColor colorWithWhite:0.7 alpha:1]];
    _titleLabel.text = _track.title; _artistLabel.text = _track.artist;
    [self.view addSubview:_titleLabel]; [self.view addSubview:_artistLabel];

    _status = [self label:NO size:16 color:[UIColor colorWithWhite:0.6 alpha:1]];
    _status.text = @"Loading…"; _status.textAlignment = NSTextAlignmentCenter; _status.numberOfLines = 0;
    [self.view addSubview:_status];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(tick)
        name:GMPlayerDidChange object:nil];

    __weak typeof(self) ws = self;
    [GMLyricsService resolveForTrack:_track done:^(NSArray<GMLyricLine *> *synced, NSString *plain) {
        __strong typeof(ws) s = ws; if (!s) return;
        s->_synced = synced; s->_plain = plain; s->_loaded = YES;
        [s present];
    }];
}

- (UILabel *)label:(BOOL)bold size:(CGFloat)sz color:(UIColor *)c {
    UILabel *l = [[UILabel alloc] init];
    l.font = bold ? [UIFont boldSystemFontOfSize:sz] : [UIFont systemFontOfSize:sz];
    l.textColor = c; l.textAlignment = NSTextAlignmentCenter;
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    return l;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat W = self.view.bounds.size.width, H = self.view.bounds.size.height;
    _titleLabel.frame  = CGRectMake(70, 26, W - 160, 24);
    _artistLabel.frame = CGRectMake(70, 50, W - 160, 18);
    CGRect body = CGRectMake(0, 80, W, H - 80);
    _table.frame = body; _text.frame = body;
    _status.frame = CGRectMake(30, H / 2 - 40, W - 60, 80);
}

- (void)present {
    _status.hidden = YES;
    if (_synced.count) {
        _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
        _table.backgroundColor = [UIColor clearColor];
        _table.separatorStyle = UITableViewCellSeparatorStyleNone;
        _table.dataSource = self; _table.delegate = self;
        _table.showsVerticalScrollIndicator = NO;
        [self.view addSubview:_table];
    } else if (_plain.length) {
        _text = [[UITextView alloc] initWithFrame:CGRectZero];
        _text.backgroundColor = [UIColor clearColor];
        _text.textColor = [UIColor colorWithWhite:0.92 alpha:1];
        _text.font = [UIFont boldSystemFontOfSize:21];
        _text.editable = NO; _text.text = _plain;
        _text.textContainerInset = UIEdgeInsetsMake(24, 20, 40, 20);
        [self.view addSubview:_text];
    } else {
        _status.hidden = NO;
        _status.text = @"No Lyrics\n\nNo synced or embedded lyrics found for this track.";
    }
    [self.view setNeedsLayout];
}

#pragma mark - Active line (binary search on the player clock)

- (void)tick {
    if (!_synced.count) return;
    NSTimeInterval t = [GMApp shared].player.currentTime;
    NSInteger lo = 0, hi = _synced.count - 1, ans = -1;
    while (lo <= hi) {
        NSInteger mid = (lo + hi) / 2;
        if (_synced[mid].time <= t) { ans = mid; lo = mid + 1; } else { hi = mid - 1; }
    }
    if (ans == _active) return;
    _active = ans;
    [_table reloadData];
    if (ans >= 0 && !_userScrolling) {
        [_table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:ans inSection:0]
                      atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
    }
}

#pragma mark - Karaoke table

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _synced.count; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"l"];
    if (!c) {
        c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"l"];
        c.backgroundColor = [UIColor clearColor];
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        c.textLabel.numberOfLines = 0;
    }
    GMLyricLine *line = _synced[ip.row];
    c.textLabel.text = line.text.length ? line.text : @"♪";
    BOOL on = (ip.row == _active);
    c.textLabel.font = [UIFont boldSystemFontOfSize:on ? 25 : 22];
    c.textLabel.textColor = on ? [UIColor whiteColor]
        : [UIColor colorWithWhite:1 alpha:(ABS(ip.row - _active) == 1 ? 0.5 : 0.3)];
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [[GMApp shared].player seekTo:_synced[ip.row].time];
    [self tick];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)sv {
    _userScrolling = YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(resumeAuto) object:nil];
    [self performSelector:@selector(resumeAuto) withObject:nil afterDelay:4.0];
}
- (void)resumeAuto { _userScrolling = NO; }

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)dealloc {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
