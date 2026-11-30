#import "GMSettingsViewController.h"
#import "GMServerConnectViewController.h"
#import "GMApp.h"
#import "GMPlayer.h"
#import "GMLibraryStore.h"
#import "GMCache.h"

// Sections.
typedef NS_ENUM(NSInteger, GMSettingsSection) {
    GMSecPlayback, GMSecLibrary, GMSecStorage, GMSecServer, GMSecAbout, GMSettingsSectionCount
};

@implementation GMSettingsViewController

- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleGrouped])) self.title = @"Settings";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload)
        name:GMServerConfigChanged object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload)
        name:GMDownloadsChanged object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload)
        name:GMPlayerDidChange object:nil];
}
- (void)reload { [self.tableView reloadData]; }
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.tableView reloadData]; }

#pragma mark - Helpers

- (NSString *)qualityLabel {
    NSInteger k = [GMApp shared].player.streamKbps;
    return k <= 0 ? @"Original" : [NSString stringWithFormat:@"%ld kbps", (long)k];
}
- (NSString *)sleepLabel {
    GMPlayer *p = [GMApp shared].player;
    if (p.sleepMinutes <= 0 || !p.sleepFireDate) return @"Off";
    NSInteger mins = (NSInteger)ceil([p.sleepFireDate timeIntervalSinceNow] / 60.0);
    return mins > 0 ? [NSString stringWithFormat:@"%ld min left", (long)mins] : @"Off";
}
- (NSString *)sizeText:(long long)bytes {
    return [NSByteCountFormatter stringFromByteCount:bytes countStyle:NSByteCountFormatterCountStyleFile];
}

#pragma mark - Table shape

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return GMSettingsSectionCount; }

- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {
    switch (s) {
        case GMSecPlayback: return @"Playback";
        case GMSecLibrary:  return @"Library";
        case GMSecStorage:  return @"Downloads";
        case GMSecServer:   return @"Server";
        case GMSecAbout:    return @"About";
    }
    return nil;
}

- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {
    if (s == GMSecPlayback)
        return @"Original streams the server's own file; lower bitrates convert on the server and start faster. Offline Mode plays only downloaded songs. Autoplay keeps going with similar songs when the queue runs out.";
    if (s == GMSecAbout)
        return @"glass-music for iOS 9 · Navidrome / Subsonic streaming.";
    return nil;
}

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    switch (s) {
        case GMSecPlayback: return 4;                                   // quality, offline, autoplay, sleep
        case GMSecLibrary:  return 2;                                   // songs, rescan
        case GMSecStorage:  return 2;                                   // downloads, clear
        case GMSecServer:   return [GMApp shared].isConfigured ? 3 : 1; // url/account/signout or connect
        case GMSecAbout:    return 1;
    }
    return 0;
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"v"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"v"];
    c.accessoryType = UITableViewCellAccessoryNone;
    c.accessoryView = nil;
    c.selectionStyle = UITableViewCellSelectionStyleDefault;
    c.textLabel.textColor = [UIColor blackColor];
    c.detailTextLabel.text = nil;
    GMApp *app = [GMApp shared];

    switch (ip.section) {
        case GMSecPlayback:
            if (ip.row == 0) { c.textLabel.text = @"Streaming Quality"; c.detailTextLabel.text = [self qualityLabel];
                               c.accessoryType = UITableViewCellAccessoryDisclosureIndicator; }
            else if (ip.row == 1) {
                c.textLabel.text = @"Offline Mode"; c.selectionStyle = UITableViewCellSelectionStyleNone;
                UISwitch *sw = [[UISwitch alloc] init];
                sw.on = app.player.offlineOnly;
                [sw addTarget:self action:@selector(toggleOffline:) forControlEvents:UIControlEventValueChanged];
                c.accessoryView = sw;
            } else if (ip.row == 2) {
                c.textLabel.text = @"Autoplay"; c.selectionStyle = UITableViewCellSelectionStyleNone;
                UISwitch *sw = [[UISwitch alloc] init];
                sw.on = app.player.autoplayEnabled;
                [sw addTarget:self action:@selector(toggleAutoplay:) forControlEvents:UIControlEventValueChanged];
                c.accessoryView = sw;
            } else { c.textLabel.text = @"Sleep Timer"; c.detailTextLabel.text = [self sleepLabel];
                     c.accessoryType = UITableViewCellAccessoryDisclosureIndicator; }
            break;
        case GMSecLibrary:
            if (ip.row == 0) { c.textLabel.text = @"Songs"; c.selectionStyle = UITableViewCellSelectionStyleNone;
                               c.detailTextLabel.text = [NSString stringWithFormat:@"%lu", (unsigned long)app.library.tracks.count]; }
            else { c.textLabel.text = @"Rescan Library"; c.textLabel.textColor = self.view.tintColor; }
            break;
        case GMSecStorage:
            if (ip.row == 0) { c.textLabel.text = @"Downloaded"; c.selectionStyle = UITableViewCellSelectionStyleNone;
                               NSUInteger n = [[GMCache shared] downloadedTracks].count;
                               c.detailTextLabel.text = [NSString stringWithFormat:@"%lu · %@",
                                   (unsigned long)n, [self sizeText:[[GMCache shared] totalBytes]]]; }
            else { c.textLabel.text = @"Clear Downloads"; c.textLabel.textColor = [UIColor colorWithRed:0.8 green:0.1 blue:0.1 alpha:1]; }
            break;
        case GMSecServer:
            if (!app.isConfigured) { c.textLabel.text = @"Connect to Server"; c.textLabel.textColor = self.view.tintColor;
                                     c.accessoryType = UITableViewCellAccessoryDisclosureIndicator; }
            else if (ip.row == 0) { c.textLabel.text = @"Address"; c.detailTextLabel.text = app.serverURLString;
                                    c.selectionStyle = UITableViewCellSelectionStyleNone; }
            else if (ip.row == 1) { c.textLabel.text = @"Account"; c.detailTextLabel.text = app.username;
                                    c.selectionStyle = UITableViewCellSelectionStyleNone; }
            else { c.textLabel.text = @"Sign Out"; c.textLabel.textColor = [UIColor colorWithRed:0.8 green:0.1 blue:0.1 alpha:1]; }
            break;
        case GMSecAbout: {
            c.textLabel.text = @"Version"; c.selectionStyle = UITableViewCellSelectionStyleNone;
            c.detailTextLabel.text = [NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"] ?: @"0.1.0";
            break;
        }
    }
    return c;
}

#pragma mark - Actions

- (void)toggleOffline:(UISwitch *)sw { [GMApp shared].player.offlineOnly = sw.on; }
- (void)toggleAutoplay:(UISwitch *)sw { [GMApp shared].player.autoplayEnabled = sw.on; }

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    GMApp *app = [GMApp shared];
    if (ip.section == GMSecPlayback && ip.row == 0) [self pickQuality];
    else if (ip.section == GMSecPlayback && ip.row == 3) [self pickSleep];
    else if (ip.section == GMSecLibrary && ip.row == 1) [app reloadLibrary];
    else if (ip.section == GMSecStorage && ip.row == 1) [self confirmClearDownloads];
    else if (ip.section == GMSecServer) {
        if (!app.isConfigured || ip.row == 0 || ip.row == 1) {
            if (!app.isConfigured)
                [self.navigationController pushViewController:[[GMServerConnectViewController alloc] init] animated:YES];
        } else if (ip.row == 2) [self confirmSignOut];
    }
}

- (void)pickQuality {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Streaming Quality" message:nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *opts = @[@[@"Original", @0], @[@"320 kbps", @320], @[@"256 kbps", @256],
                      @[@"192 kbps", @192], @[@"128 kbps", @128]];
    for (NSArray *o in opts) {
        [a addAction:[UIAlertAction actionWithTitle:o[0] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            [GMApp shared].player.streamKbps = [o[1] integerValue]; [self.tableView reloadData];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:a];
}

- (void)pickSleep {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Sleep Timer" message:nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *m in @[@15, @30, @45, @60, @90]) {
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@ minutes", m]
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            [[GMApp shared].player startSleepTimer:m.integerValue]; [self.tableView reloadData];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Off" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        [[GMApp shared].player cancelSleepTimer]; [self.tableView reloadData];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:a];
}

- (void)confirmClearDownloads {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Remove all downloads?"
        message:@"Songs stay on the server and still stream." preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Remove All" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        [[GMCache shared] removeAllDownloads]; [self.tableView reloadData];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:a];
}

- (void)confirmSignOut {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Sign out?"
        message:@"The app forgets the server until you connect again." preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Sign Out" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) {
        [[GMApp shared] signOut]; [self.tableView reloadData];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentSheet:a];
}

// Action sheets need a source on iPad or they assert; anchor to the table.
- (void)presentSheet:(UIAlertController *)a {
    a.popoverPresentationController.sourceView = self.tableView;
    a.popoverPresentationController.sourceRect = CGRectMake(self.tableView.bounds.size.width / 2, self.tableView.bounds.size.height / 2, 1, 1);
    [self presentViewController:a animated:YES completion:nil];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

@end
