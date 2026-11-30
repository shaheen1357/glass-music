#import "GMStationListViewController.h"
#import "GMStationCell.h"
#import "GMRadioStation.h"
#import "GMRadioStore.h"
#import "GMRadioPlayback.h"

@implementation GMStationListViewController {
    GMStationLoader _loader;
    NSMutableArray<GMRadioStation *> *_stations;
    BOOL _loading, _more, _failed;
}

- (instancetype)initWithTitle:(NSString *)title loader:(GMStationLoader)loader {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        self.title = title; _loader = [loader copy];
        _stations = [NSMutableArray array]; _more = (loader != nil);
    }
    return self;
}

- (void)setStations:(NSArray<GMRadioStation *> *)stations {
    _stations = [stations mutableCopy] ?: [NSMutableArray array];
    _more = NO; _loading = NO; _failed = NO;
    [self.tableView reloadData];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:[GMStationCell class] forCellReuseIdentifier:@"s"];
    self.tableView.rowHeight = 60;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadRows)
        name:GMRadioStationsChanged object:nil];
    if (_loader && !_stations.count) [self page];
}

- (void)reloadRows { [self.tableView reloadData]; }

- (void)page {
    if (_loading || !_loader) return;
    _loading = YES; [self.tableView reloadData];
    NSInteger offset = _stations.count;
    __weak typeof(self) ws = self;
    _loader(offset, ^(NSArray<GMRadioStation *> *next, BOOL more) {
        __strong typeof(ws) s = ws; if (!s) return;
        s->_loading = NO;
        if (!next) { s->_failed = YES; [s.tableView reloadData]; return; }
        s->_failed = NO;
        NSMutableSet *seen = [NSMutableSet set];
        for (GMRadioStation *x in s->_stations) [seen addObject:x.stationId];
        for (GMRadioStation *x in next) if (![seen containsObject:x.stationId]) [s->_stations addObject:x];
        s->_more = more;
        [s.tableView reloadData];
    });
}

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return _stations.count + ((_more || _loading || (!_stations.count)) ? 1 : 0);
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.row >= (NSInteger)_stations.count) {
        UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"more"];
        if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"more"];
        c.textLabel.textAlignment = NSTextAlignmentCenter;
        c.textLabel.textColor = [UIColor grayColor];
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        if (_loading) c.textLabel.text = @"Loading…";
        else if (_failed) c.textLabel.text = @"Can't reach the station directory. Pull to retry.";
        else if (!_stations.count) c.textLabel.text = @"No stations found.";
        else c.textLabel.text = @"Load More";
        return c;
    }
    GMStationCell *c = [t dequeueReusableCellWithIdentifier:@"s" forIndexPath:ip];
    [c configureWithStation:_stations[ip.row]];
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if (ip.row >= (NSInteger)_stations.count) {
        if (!_loading && (_more || _failed)) [self page];
        return;
    }
    [GMRadioPlayback play:_stations[ip.row]];
}

- (NSArray<UITableViewRowAction *> *)tableView:(UITableView *)t
        editActionsForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.row >= (NSInteger)_stations.count) return nil;
    GMRadioStation *s = _stations[ip.row];
    GMRadioStore *store = [GMRadioStore shared];
    BOOL saved = [store isSaved:s];
    UITableViewRowAction *fav = [UITableViewRowAction
        rowActionWithStyle:saved ? UITableViewRowActionStyleDestructive : UITableViewRowActionStyleNormal
        title:saved ? @"Remove" : @"Save"
        handler:^(UITableViewRowAction *a, NSIndexPath *p) {
            if (saved) [store remove:s]; else [store save:s];
            [t setEditing:NO animated:YES];
        }];
    return @[fav];
}
- (BOOL)tableView:(UITableView *)t canEditRowAtIndexPath:(NSIndexPath *)ip {
    return ip.row < (NSInteger)_stations.count;
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

@end
