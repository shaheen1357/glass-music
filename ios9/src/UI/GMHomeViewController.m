#import "GMHomeViewController.h"
#import "GMApp.h"
#import "GMLibraryStore.h"
#import "GMCache.h"
#import "GMPlayer.h"
#import "GMTrack.h"
#import "GMTrackCell.h"
#import "GMTrackListViewController.h"
#import "GMSmartShuffle.h"
#import "GMMixBuilder.h"

// Sections: quick actions, Made for You, Downloaded.
enum { GMHomeActions, GMHomeMixes, GMHomeDownloads, GMHomeSectionCount };

@implementation GMHomeViewController {
    NSArray<GMTrack *> *_downloaded;
    NSArray<GMMix *> *_mixes;
}

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleGrouped])) { self.title = @"Home"; }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:[GMTrackCell class] forCellReuseIdentifier:@"t"];
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(reload) name:GMDownloadsChanged object:nil];
    [nc addObserver:self selector:@selector(reload) name:GMLibraryDidChange object:nil];
    [self reload];
}

- (void)reload {
    _downloaded = [[GMCache shared] downloadedTracks];
    _mixes = [GMMixBuilder mixesFromTracks:[GMApp shared].library.tracks];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return GMHomeSectionCount; }

- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    if (s == GMHomeMixes)     return _mixes.count ? @"Made for You" : nil;
    if (s == GMHomeDownloads) return _downloaded.count ? @"Downloaded" : nil;
    return nil;
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    if (s == GMHomeActions)   return 2;
    if (s == GMHomeMixes)     return _mixes.count;
    return _downloaded.count;
}

- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)ip {
    return ip.section == GMHomeActions ? 52 : 56;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == GMHomeActions) {
        UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"a"];
        if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"a"];
        c.textLabel.text = (ip.row == 0) ? @"🔀  Shuffle all songs" : @"✨  Smart Shuffle";
        c.textLabel.textAlignment = NSTextAlignmentCenter;
        c.textLabel.textColor = self.view.tintColor;
        return c;
    }
    if (ip.section == GMHomeMixes) {
        UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"m"];
        if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"m"];
        GMMix *m = _mixes[ip.row];
        c.textLabel.text = m.title; c.detailTextLabel.text = m.subtitle;
        c.detailTextLabel.textColor = [UIColor grayColor];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return c;
    }
    GMTrackCell *c = [t dequeueReusableCellWithIdentifier:@"t" forIndexPath:ip];
    [c configureWithTrack:_downloaded[ip.row]];
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    GMPlayer *p = [GMApp shared].player;
    if (ip.section == GMHomeActions) {
        NSArray *all = [GMApp shared].library.tracks;
        if (!all.count) return;
        if (ip.row == 0) {
            p.shuffled = YES; [p playTracks:all startAt:arc4random_uniform((uint32_t)all.count)];
        } else {
            p.shuffled = NO; [p playTracks:[GMSmartShuffle order:all] startAt:0];
        }
    } else if (ip.section == GMHomeMixes) {
        GMMix *m = _mixes[ip.row];
        GMTrackListViewController *vc = [[GMTrackListViewController alloc]
            initWithTitle:m.title tracks:m.tracks];
        [self.navigationController pushViewController:vc animated:YES];
    } else {
        p.shuffled = NO; [p playTracks:_downloaded startAt:ip.row];
    }
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

@end
