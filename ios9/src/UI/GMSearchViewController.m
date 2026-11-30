#import "GMSearchViewController.h"
#import "GMApp.h"
#import "GMSubsonicClient.h"
#import "GMLibraryStore.h"
#import "GMPlayer.h"
#import "GMTrack.h"
#import "GMTrackCell.h"
#import "GMRecentSearchStore.h"

@interface GMSearchViewController () <UISearchBarDelegate, UITableViewDataSource, UITableViewDelegate>
@end

@implementation GMSearchViewController {
    UISearchBar *_search;
    UITableView *_table;
    NSArray<GMTrack *> *_results;
    NSArray *_recentRows;        // GMTrack (tapped song) or NSDictionary (query)
    BOOL _showingResults;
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

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!_showingResults) [self reloadRecents];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat top = self.topLayoutGuide.length;
    CGFloat W = self.view.bounds.size.width, H = self.view.bounds.size.height;
    _search.frame = CGRectMake(0, top, W, 44);
    _table.frame = CGRectMake(0, top + 44, W, H - top - 44);
}

#pragma mark - Recents

- (void)reloadRecents {
    GMLibraryStore *lib = [GMApp shared].library;
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *item in [GMRecentSearchStore shared].items) {
        if ([item[@"type"] isEqualToString:@"track"]) {
            GMTrack *tr = [lib trackForId:item[@"value"]];
            if (tr) [rows addObject:tr];             // skip songs no longer in the library
        } else {
            [rows addObject:item];
        }
    }
    _recentRows = rows;
    self.navigationItem.rightBarButtonItem = rows.count
        ? [[UIBarButtonItem alloc] initWithTitle:@"Clear" style:UIBarButtonItemStylePlain
                                          target:self action:@selector(clearRecents)]
        : nil;
    [_table reloadData];
}

- (void)clearRecents { [[GMRecentSearchStore shared] clear]; [self reloadRecents]; }

#pragma mark - Search

- (void)runSearch:(NSString *)q {
    GMSubsonicClient *client = [GMApp shared].client;
    if (!q.length || !client) { _showingResults = NO; [self reloadRecents]; return; }
    [[GMRecentSearchStore shared] addQuery:q];
    __weak typeof(self) ws = self;
    [client search:q done:^(NSArray<GMTrack *> *tracks, NSError *error) {
        __strong typeof(ws) ss = ws; if (!ss) return;
        ss->_results = tracks ?: @[]; ss->_showingResults = YES; [ss->_table reloadData];
    }];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    [self runSearch:searchBar.text];
}
- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)text {
    if (![text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].length) {
        _showingResults = NO; [self reloadRecents];
    }
}

#pragma mark - Table

- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    return (!_showingResults && _recentRows.count) ? @"Recent Searches" : nil;
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return _showingResults ? _results.count : _recentRows.count;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (_showingResults) {
        GMTrackCell *c = [t dequeueReusableCellWithIdentifier:@"t" forIndexPath:ip];
        [c configureWithTrack:_results[ip.row]]; return c;
    }
    id row = _recentRows[ip.row];
    if ([row isKindOfClass:[GMTrack class]]) {
        GMTrackCell *c = [t dequeueReusableCellWithIdentifier:@"t" forIndexPath:ip];
        [c configureWithTrack:row]; return c;
    }
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"q"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"q"];
    c.textLabel.text = [@"🔍  " stringByAppendingString:((NSDictionary *)row)[@"value"]];
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    GMPlayer *p = [GMApp shared].player; p.shuffled = NO;
    if (_showingResults) {
        GMTrack *picked = _results[ip.row];
        [[GMRecentSearchStore shared] addTrackId:picked.trackId];
        [p playTracks:_results startAt:ip.row];
        return;
    }
    id row = _recentRows[ip.row];
    if ([row isKindOfClass:[GMTrack class]]) {
        [[GMRecentSearchStore shared] addTrackId:((GMTrack *)row).trackId];
        [p playTracks:@[row] startAt:0];
    } else {
        NSString *q = ((NSDictionary *)row)[@"value"];
        _search.text = q; [self runSearch:q];
    }
}

// Swipe a recent to remove it.
- (BOOL)tableView:(UITableView *)t canEditRowAtIndexPath:(NSIndexPath *)ip { return !_showingResults; }
- (NSArray<UITableViewRowAction *> *)tableView:(UITableView *)t editActionsForRowAtIndexPath:(NSIndexPath *)ip {
    id row = _recentRows[ip.row];
    NSDictionary *item = [row isKindOfClass:[GMTrack class]]
        ? @{@"type": @"track", @"value": ((GMTrack *)row).trackId} : row;
    return @[[UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleDestructive title:@"Remove"
        handler:^(UITableViewRowAction *a, NSIndexPath *pth) {
            [[GMRecentSearchStore shared] removeItem:item]; [self reloadRecents];
        }]];
}

@end
