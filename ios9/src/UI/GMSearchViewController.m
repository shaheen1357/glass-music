#import "GMSearchViewController.h"
#import "GMApp.h"
#import "GMSubsonicClient.h"
#import "GMPlayer.h"
#import "GMTrack.h"
#import "GMTrackCell.h"

@interface GMSearchViewController () <UISearchBarDelegate, UITableViewDataSource, UITableViewDelegate>
@end

@implementation GMSearchViewController {
    UISearchBar *_search;
    UITableView *_table;
    NSArray<GMTrack *> *_results;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Search";
    self.view.backgroundColor = [UIColor whiteColor];
    _results = @[];

    _search = [[UISearchBar alloc] init];
    _search.delegate = self;
    _search.placeholder = @"Songs, artists, albums";
    _search.autocapitalizationType = UITextAutocapitalizationTypeNone;

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.dataSource = self; _table.delegate = self; _table.rowHeight = 56;
    [_table registerClass:[GMTrackCell class] forCellReuseIdentifier:@"t"];
    _table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;

    [self.view addSubview:_search];
    [self.view addSubview:_table];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat top = self.topLayoutGuide.length;
    CGFloat W = self.view.bounds.size.width, H = self.view.bounds.size.height;
    _search.frame = CGRectMake(0, top, W, 44);
    _table.frame = CGRectMake(0, top + 44, W, H - top - 44);
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    NSString *q = searchBar.text;
    GMSubsonicClient *client = [GMApp shared].client;
    if (!q.length || !client) { _results = @[]; [_table reloadData]; return; }
    __weak typeof(self) ws = self;
    [client search:q done:^(NSArray<GMTrack *> *tracks, NSError *error) {
        __strong typeof(ws) ss = ws; if (!ss) return;
        ss->_results = tracks ?: @[]; [ss->_table reloadData];
    }];
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _results.count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    GMTrackCell *c = [t dequeueReusableCellWithIdentifier:@"t" forIndexPath:ip];
    [c configureWithTrack:_results[ip.row]]; return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    [GMApp shared].player.shuffled = NO;
    [[GMApp shared].player playTracks:_results startAt:ip.row];
}

@end
