#import "GMTrackListViewController.h"
#import "GMApp.h"
#import "GMPlayer.h"
#import "GMTrack.h"
#import "GMTrackCell.h"
#import "GMCache.h"
#import "GMPlaylistStore.h"
#import "GMSubsonicID.h"
#import "GMSubsonicClient.h"

@implementation GMTrackListViewController

- (instancetype)initWithTitle:(NSString *)title tracks:(NSArray<GMTrack *> *)tracks {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        self.title = title; _tracks = tracks ?: @[];
    }
    return self;
}

- (void)setTracks:(NSArray<GMTrack *> *)tracks {
    _tracks = tracks ?: @[];
    if (self.isViewLoaded) [self.tableView reloadData];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:[GMTrackCell class] forCellReuseIdentifier:@"t"];
    self.tableView.rowHeight = 56;
    self.tableView.tableHeaderView = [self header];
}

- (UIView *)header {
    UIView *h = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 56)];
    UIButton *(^mk)(NSString *, SEL) = ^UIButton *(NSString *title, SEL sel) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:title forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:16];
        b.layer.cornerRadius = 8; b.backgroundColor = [UIColor colorWithWhite:0.94 alpha:1];
        [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
        return b;
    };
    UIButton *play = mk(@"▶  Play", @selector(playAll));
    UIButton *shuf = mk(@"🔀  Shuffle", @selector(shuffleAll));
    CGFloat w = (self.view.bounds.size.width - 36) / 2;
    play.frame = CGRectMake(12, 10, w, 38);
    shuf.frame = CGRectMake(24 + w, 10, w, 38);
    play.autoresizingMask = shuf.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [h addSubview:play]; [h addSubview:shuf];
    return h;
}

- (void)playAll {
    if (_tracks.count) { [GMApp shared].player.shuffled = NO; [[GMApp shared].player playTracks:_tracks startAt:0]; }
}
- (void)shuffleAll {
    if (_tracks.count) { [GMApp shared].player.shuffled = YES;
        [[GMApp shared].player playTracks:_tracks startAt:arc4random_uniform((uint32_t)_tracks.count)]; }
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _tracks.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    GMTrackCell *c = [t dequeueReusableCellWithIdentifier:@"t" forIndexPath:ip];
    [c configureWithTrack:_tracks[ip.row]]; return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    [GMApp shared].player.shuffled = NO;
    [[GMApp shared].player playTracks:_tracks startAt:ip.row];
}

- (BOOL)tableView:(UITableView *)t canEditRowAtIndexPath:(NSIndexPath *)ip { return YES; }

- (NSArray<UITableViewRowAction *> *)tableView:(UITableView *)t editActionsForRowAtIndexPath:(NSIndexPath *)ip {
    GMTrack *track = _tracks[ip.row];
    BOOL dl = [[GMCache shared] isDownloaded:track];
    UITableViewRowAction *save = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal
        title:(dl ? @"Remove" : @"Save") handler:^(UITableViewRowAction *a, NSIndexPath *p) {
        if (dl) [[GMCache shared] removeDownload:track];
        else [[GMCache shared] downloadTrack:track client:[GMApp shared].client];
        [t setEditing:NO animated:YES];
    }];
    BOOL liked = [[GMApp shared].playlists isLiked:track];
    UITableViewRowAction *like = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal
        title:(liked ? @"Unlike" : @"Like") handler:^(UITableViewRowAction *a, NSIndexPath *p) {
        [[GMApp shared].playlists setLiked:!liked forTrack:track];
        if (track.isRemote && [GMApp shared].client)
            [[GMApp shared].client star:[GMSubsonicID serverIDFor:track.trackId] starred:!liked];
        [t setEditing:NO animated:YES];
    }];
    like.backgroundColor = [UIColor colorWithRed:0.90 green:0.30 blue:0.42 alpha:1];
    return @[save, like];
}

@end
