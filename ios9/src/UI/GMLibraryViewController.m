#import "GMLibraryViewController.h"
#import "GMApp.h"
#import "GMLibraryStore.h"
#import "GMPlaylistStore.h"
#import "GMPlayer.h"
#import "GMTrack.h"
#import "GMSettingsViewController.h"
#import "GMTrackListViewController.h"
#import "GMTrackCell.h"

@implementation GMLibraryViewController {
    UISegmentedControl *_seg;
    NSArray<GMTrack *> *_tracks;        // mode 0
    NSArray<NSDictionary *> *_albums;   // mode 1
    NSArray<NSDictionary *> *_artists;  // mode 2
    NSArray<NSDictionary *> *_playlists;// mode 3
}

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStylePlain])) { self.title = @"Library"; }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:[GMTrackCell class] forCellReuseIdentifier:@"t"];
    self.tableView.rowHeight = 56;

    _seg = [[UISegmentedControl alloc] initWithItems:@[@"Songs", @"Albums", @"Artists", @"Lists"]];
    _seg.selectedSegmentIndex = 0;
    [_seg addTarget:self action:@selector(reload) forControlEvents:UIControlEventValueChanged];
    self.navigationItem.titleView = _seg;

    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"Settings" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(openSettings)];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"Shuffle" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(shuffleAll)];

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(refresh) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(reload) name:GMLibraryDidChange object:nil];
    [nc addObserver:self selector:@selector(reload) name:GMPlaylistsDidChange object:nil];
    [nc addObserver:self selector:@selector(reload) name:GMServerConfigChanged object:nil];
    [self reload];
}

- (void)reload {
    GMApp *app = [GMApp shared];
    _tracks = app.library.tracks;
    _albums = [app.library albums];
    _artists = [app.library artists];
    _playlists = app.playlists.playlists;
    [self.refreshControl endRefreshing];
    [self.tableView reloadData];

    NSString *empty = nil;
    if (!app.isConfigured) empty = @"Tap “Server” to connect to Navidrome.";
    else if (self.rowCount == 0) empty = app.library.lastError ?: @"Nothing here yet — pull to refresh.";
    self.tableView.backgroundView = empty ? [self emptyLabel:empty] : nil;
}

- (UILabel *)emptyLabel:(NSString *)text {
    UILabel *l = [[UILabel alloc] init];
    l.text = text; l.numberOfLines = 0; l.textAlignment = NSTextAlignmentCenter;
    l.textColor = [UIColor grayColor]; l.font = [UIFont systemFontOfSize:15];
    return l;
}

- (NSInteger)rowCount {
    switch (_seg.selectedSegmentIndex) {
        case 1: return _albums.count; case 2: return _artists.count;
        case 3: return _playlists.count; default: return _tracks.count;
    }
}

- (void)refresh { [[GMApp shared] reloadLibrary]; }
- (void)openSettings { [self.navigationController pushViewController:[[GMSettingsViewController alloc] init] animated:YES]; }
- (void)shuffleAll {
    if (!_tracks.count) return;
    [GMApp shared].player.shuffled = YES;
    [[GMApp shared].player playTracks:_tracks startAt:arc4random_uniform((uint32_t)_tracks.count)];
}

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return self.rowCount; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (_seg.selectedSegmentIndex == 0) {
        GMTrackCell *c = [t dequeueReusableCellWithIdentifier:@"t" forIndexPath:ip];
        [c configureWithTrack:_tracks[ip.row]];
        return c;
    }
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"r"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"r"];
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    if (_seg.selectedSegmentIndex == 1) {
        NSDictionary *a = _albums[ip.row]; c.textLabel.text = a[@"name"]; c.detailTextLabel.text = a[@"artist"];
    } else if (_seg.selectedSegmentIndex == 2) {
        c.textLabel.text = _artists[ip.row][@"name"]; c.detailTextLabel.text = nil;
    } else {
        NSDictionary *p = _playlists[ip.row]; c.textLabel.text = p[@"name"];
        c.detailTextLabel.text = [NSString stringWithFormat:@"%@ songs", p[@"count"]];
    }
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    NSInteger mode = _seg.selectedSegmentIndex;
    if (mode == 0) {
        [GMApp shared].player.shuffled = NO;
        [[GMApp shared].player playTracks:_tracks startAt:ip.row];
    } else if (mode == 1) {
        NSDictionary *a = _albums[ip.row];
        [self.navigationController pushViewController:
            [[GMTrackListViewController alloc] initWithTitle:a[@"name"] tracks:a[@"tracks"]] animated:YES];
    } else if (mode == 2) {
        NSDictionary *a = _artists[ip.row];
        [self.navigationController pushViewController:
            [[GMTrackListViewController alloc] initWithTitle:a[@"name"] tracks:a[@"tracks"]] animated:YES];
    } else {
        NSDictionary *p = _playlists[ip.row];
        GMTrackListViewController *vc = [[GMTrackListViewController alloc] initWithTitle:p[@"name"] tracks:@[]];
        [self.navigationController pushViewController:vc animated:YES];
        [[GMApp shared].playlists songsForPlaylist:p[@"id"] client:[GMApp shared].client
            done:^(NSArray<GMTrack *> *tracks) { vc.tracks = tracks; }];
    }
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

@end
