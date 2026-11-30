#import "GMLibraryViewController.h"
#import "GMApp.h"
#import "GMLibraryStore.h"
#import "GMPlayer.h"
#import "GMTrack.h"
#import "GMSettingsViewController.h"
#import "GMTrackCell.h"

@implementation GMLibraryViewController {
    NSArray<GMTrack *> *_tracks;
}

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStylePlain])) { self.title = @"Library"; }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:[GMTrackCell class] forCellReuseIdentifier:@"t"];
    self.tableView.rowHeight = 56;

    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"Server" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(openSettings)];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"Shuffle" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(shuffleAll)];

    UIRefreshControl *rc = [[UIRefreshControl alloc] init];
    [rc addTarget:self action:@selector(refresh) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = rc;

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(reload) name:GMLibraryDidChange object:nil];
    [nc addObserver:self selector:@selector(reload) name:GMServerConfigChanged object:nil];
    [self reload];
}

- (void)reload {
    _tracks = [GMApp shared].library.tracks;
    [self.refreshControl endRefreshing];
    [self.tableView reloadData];
    if (![GMApp shared].isConfigured) {
        self.tableView.backgroundView = [self emptyLabel:@"Tap “Server” to connect to Navidrome."];
    } else if (_tracks.count == 0) {
        self.tableView.backgroundView = [self emptyLabel:
            [GMApp shared].library.lastError ?: @"No songs yet — pull to refresh."];
    } else {
        self.tableView.backgroundView = nil;
    }
}

- (UILabel *)emptyLabel:(NSString *)text {
    UILabel *l = [[UILabel alloc] init];
    l.text = text; l.numberOfLines = 0; l.textAlignment = NSTextAlignmentCenter;
    l.textColor = [UIColor grayColor]; l.font = [UIFont systemFontOfSize:15];
    return l;
}

- (void)refresh { [[GMApp shared] reloadLibrary]; }
- (void)openSettings {
    GMSettingsViewController *s = [[GMSettingsViewController alloc] init];
    [self.navigationController pushViewController:s animated:YES];
}
- (void)shuffleAll {
    if (!_tracks.count) return;
    [GMApp shared].player.shuffled = YES;
    [[GMApp shared].player playTracks:_tracks startAt:arc4random_uniform((uint32_t)_tracks.count)];
}

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _tracks.count; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    GMTrackCell *c = [t dequeueReusableCellWithIdentifier:@"t" forIndexPath:ip];
    [c configureWithTrack:_tracks[ip.row]];
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    [[GMApp shared].player playTracks:_tracks startAt:ip.row];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

@end
