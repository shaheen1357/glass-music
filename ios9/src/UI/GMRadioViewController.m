#import "GMRadioViewController.h"
#import "GMStationListViewController.h"
#import "GMStationCell.h"
#import "GMRadioStation.h"
#import "GMRadioStore.h"
#import "GMRadioBrowser.h"
#import "GMRadioPlayback.h"

#pragma mark - By Genre

@interface GMRadioGenresViewController : UITableViewController
@end
@implementation GMRadioGenresViewController
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStylePlain])) self.title = @"By Genre";
    return self;
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return [GMRadioBrowser genres].count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"g"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"g"];
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    c.textLabel.text = [[GMRadioBrowser genres][ip.row] capitalizedString];
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    NSString *tag = [GMRadioBrowser genres][ip.row];
    GMStationListViewController *vc = [[GMStationListViewController alloc]
        initWithTitle:[tag capitalizedString] loader:^(NSInteger offset, GMStationReply reply) {
        [GMRadioBrowser stationsWithName:nil countryCode:nil tag:tag offset:offset
            done:^(NSArray<GMRadioStation *> *list) { reply(list, list.count >= 60); }];
    }];
    [self.navigationController pushViewController:vc animated:YES];
}
@end

#pragma mark - By Country

@interface GMRadioCountriesViewController : UITableViewController
@end
@implementation GMRadioCountriesViewController {
    NSArray<NSDictionary *> *_countries;
    BOOL _loaded;
}
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStylePlain])) self.title = @"By Country";
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    __weak typeof(self) ws = self;
    [GMRadioBrowser countries:^(NSArray<NSDictionary *> *list) {
        __strong typeof(ws) s = ws; if (!s) return;
        s->_countries = list; s->_loaded = YES; [s.tableView reloadData];
    }];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return _loaded ? _countries.count : 1;
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"c"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"c"];
    if (!_loaded) { c.textLabel.text = @"Loading countries…"; c.detailTextLabel.text = nil; c.accessoryType = UITableViewCellAccessoryNone; return c; }
    NSDictionary *d = _countries[ip.row];
    c.textLabel.text = d[@"name"];
    c.detailTextLabel.text = [d[@"count"] stringValue];
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if (!_loaded) return;
    NSDictionary *d = _countries[ip.row];
    NSString *code = d[@"code"];
    GMStationListViewController *vc = [[GMStationListViewController alloc]
        initWithTitle:d[@"name"] loader:^(NSInteger offset, GMStationReply reply) {
        [GMRadioBrowser stationsWithName:nil countryCode:code tag:nil offset:offset
            done:^(NSArray<GMRadioStation *> *list) { reply(list, list.count >= 60); }];
    }];
    [self.navigationController pushViewController:vc animated:YES];
}
@end

#pragma mark - Radio tab

@interface GMRadioViewController () <UISearchBarDelegate>
@end

@implementation GMRadioViewController {
    UISearchBar *_search;
    BOOL _searching;
    NSArray<GMRadioStation *> *_results;
    NSString *_searchStatus;
}

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleGrouped])) self.title = @"Radio";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:[GMStationCell class] forCellReuseIdentifier:@"s"];

    _search = [[UISearchBar alloc] init];
    _search.placeholder = @"Stations";
    _search.delegate = self;
    [_search sizeToFit];
    self.tableView.tableHeaderView = _search;

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addStation)];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload)
        name:GMRadioStationsChanged object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [[GMRadioStore shared] refresh];
    [self.tableView reloadData];
}

- (void)reload { if (!_searching) [self.tableView reloadData]; }

#pragma mark - Search

- (void)searchBar:(UISearchBar *)sb textDidChange:(NSString *)text {
    NSString *q = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(runSearch) object:nil];
    if (!q.length) { _searching = NO; _results = nil; _searchStatus = nil; [self.tableView reloadData]; return; }
    _searching = YES; _searchStatus = @"Searching…"; [self.tableView reloadData];
    [self performSelector:@selector(runSearch) withObject:nil afterDelay:0.4];
}
- (void)searchBarSearchButtonClicked:(UISearchBar *)sb { [sb resignFirstResponder]; [self runSearch]; }
- (void)searchBarCancelButtonClicked:(UISearchBar *)sb {
    sb.text = @""; [sb resignFirstResponder];
    _searching = NO; _results = nil; [self.tableView reloadData];
}
- (void)searchBarTextDidBeginEditing:(UISearchBar *)sb { sb.showsCancelButton = YES; }
- (void)searchBarTextDidEndEditing:(UISearchBar *)sb { sb.showsCancelButton = NO; }

- (void)runSearch {
    NSString *q = [_search.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (!q.length) return;
    __weak typeof(self) ws = self;
    [GMRadioBrowser stationsWithName:q countryCode:nil tag:nil offset:0 done:^(NSArray<GMRadioStation *> *list) {
        __strong typeof(ws) s = ws; if (!s || !s->_searching) return;
        s->_results = list; s->_searchStatus = list.count ? nil : @"No stations found.";
        [s.tableView reloadData];
    }];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return _searching ? 1 : 2; }

- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    if (_searching) return nil;
    return s == 0 ? @"Your Stations" : @"Browse";
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    if (_searching) return _results.count ? _results.count : 1;
    if (s == 0) { NSUInteger n = [GMRadioStore shared].saved.count; return n ? n : 1; }
    return 4;   // Popular US, Oldies, By Genre, By Country
}

- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)ip {
    if (_searching) return 60;
    return ip.section == 0 && [GMRadioStore shared].saved.count ? 60 : 48;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (_searching) {
        if (!_results.count) return [self statusCell:t text:(_searchStatus ?: @"")];
        GMStationCell *c = [t dequeueReusableCellWithIdentifier:@"s" forIndexPath:ip];
        [c configureWithStation:_results[ip.row]]; return c;
    }
    if (ip.section == 0) {
        NSArray *saved = [GMRadioStore shared].saved;
        if (!saved.count) return [self statusCell:t text:@"Save a station from its row and it appears here, and in Navidrome."];
        GMStationCell *c = [t dequeueReusableCellWithIdentifier:@"s" forIndexPath:ip];
        [c configureWithStation:saved[ip.row]]; return c;
    }
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"b"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"b"];
    c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    NSArray *titles = @[@"Popular in the US", @"Oldies & Classics", @"By Genre", @"By Country"];
    c.textLabel.text = titles[ip.row];
    return c;
}

- (UITableViewCell *)statusCell:(UITableView *)t text:(NSString *)text {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"info"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"info"];
    c.textLabel.text = text; c.textLabel.numberOfLines = 0;
    c.textLabel.font = [UIFont systemFontOfSize:14]; c.textLabel.textColor = [UIColor grayColor];
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if (_searching) { if (_results.count) [GMRadioPlayback play:_results[ip.row]]; return; }
    if (ip.section == 0) {
        NSArray *saved = [GMRadioStore shared].saved;
        if (saved.count) [GMRadioPlayback play:saved[ip.row]];
        return;
    }
    UIViewController *vc = nil;
    switch (ip.row) {
        case 0: vc = [[GMStationListViewController alloc] initWithTitle:@"Popular in the US"
                     loader:^(NSInteger offset, GMStationReply reply) {
                     [GMRadioBrowser stationsWithName:nil countryCode:@"US" tag:nil offset:offset
                         done:^(NSArray<GMRadioStation *> *l) { reply(l, l.count >= 60); }]; }];
            break;
        case 1: vc = [[GMStationListViewController alloc] initWithTitle:@"Oldies & Classics"
                     loader:^(NSInteger offset, GMStationReply reply) {
                     [GMRadioBrowser stationsWithName:nil countryCode:nil tag:@"oldies" offset:offset
                         done:^(NSArray<GMRadioStation *> *l) { reply(l, l.count >= 60); }]; }];
            break;
        case 2: vc = [[GMRadioGenresViewController alloc] init]; break;
        default: vc = [[GMRadioCountriesViewController alloc] init]; break;
    }
    [self.navigationController pushViewController:vc animated:YES];
}

// Swipe a saved station to remove it.
- (BOOL)tableView:(UITableView *)t canEditRowAtIndexPath:(NSIndexPath *)ip {
    return !_searching && ip.section == 0 && [GMRadioStore shared].saved.count > 0;
}
- (NSArray<UITableViewRowAction *> *)tableView:(UITableView *)t editActionsForRowAtIndexPath:(NSIndexPath *)ip {
    NSArray *saved = [GMRadioStore shared].saved;
    if (ip.row >= (NSInteger)saved.count) return nil;
    GMRadioStation *s = saved[ip.row];
    return @[[UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleDestructive title:@"Remove"
        handler:^(UITableViewRowAction *a, NSIndexPath *p) { [[GMRadioStore shared] remove:s]; }]];
}

#pragma mark - Add

- (void)addStation {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Add a Station"
        message:@"Name and stream address." preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) { f.placeholder = @"Name"; }];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) {
        f.placeholder = @"http://stream…"; f.keyboardType = UIKeyboardTypeURL;
        f.autocapitalizationType = UITextAutocapitalizationTypeNone; f.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *name = a.textFields[0].text;
        NSURL *url = [NSURL URLWithString:[a.textFields[1].text stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceCharacterSet]]];
        if (url) [[GMRadioStore shared] addName:name streamURL:url];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

@end
