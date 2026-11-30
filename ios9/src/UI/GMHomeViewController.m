#import "GMHomeViewController.h"
#import "GMApp.h"
#import "GMLibraryStore.h"
#import "GMCache.h"
#import "GMPlayer.h"
#import "GMTrack.h"
#import "GMTrackCell.h"
#import "GMSmartShuffle.h"

@implementation GMHomeViewController {
    NSArray<GMTrack *> *_downloaded;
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

- (void)reload { _downloaded = [[GMCache shared] downloadedTracks]; [self.tableView reloadData]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return 2; }

- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    if (s == 1) return _downloaded.count ? @"Downloaded" : nil;
    return nil;
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    return (s == 0) ? 2 : _downloaded.count;
}

- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)ip {
    return ip.section == 0 ? 52 : 56;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    if (ip.section == 0) {
        UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"a"];
        if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"a"];
        c.textLabel.text = (ip.row == 0) ? @"🔀  Shuffle all songs" : @"✨  Smart Shuffle";
        c.textLabel.textAlignment = NSTextAlignmentCenter;
        c.textLabel.textColor = self.view.tintColor;
        return c;
    }
    GMTrackCell *c = [t dequeueReusableCellWithIdentifier:@"t" forIndexPath:ip];
    [c configureWithTrack:_downloaded[ip.row]];
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    GMPlayer *p = [GMApp shared].player;
    if (ip.section == 0) {
        NSArray *all = [GMApp shared].library.tracks;
        if (!all.count) return;
        if (ip.row == 0) {
            p.shuffled = YES; [p playTracks:all startAt:arc4random_uniform((uint32_t)all.count)];
        } else {
            NSArray *ordered = [GMSmartShuffle order:all];
            p.shuffled = NO; [p playTracks:ordered startAt:0];
        }
    } else {
        p.shuffled = NO; [p playTracks:_downloaded startAt:ip.row];
    }
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

@end
