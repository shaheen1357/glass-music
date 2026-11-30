#import "GMRootViewController.h"

// --- Placeholder screen, one per tab until each is built out. ---
@interface GMPlaceholderViewController : UIViewController
@property (nonatomic, copy) NSString *note;
@end

@implementation GMPlaceholderViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    UILabel *l = [[UILabel alloc] initWithFrame:self.view.bounds];
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    l.textAlignment = NSTextAlignmentCenter;
    l.textColor = [UIColor colorWithWhite:0.6 alpha:1];
    l.font = [UIFont systemFontOfSize:17];
    l.text = self.note ?: self.title;
    [self.view addSubview:l];
}
@end


@interface GMRootViewController ()
@property (nonatomic, strong) UIControl *miniPlayer;
@end

@implementation GMRootViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.tintColor = [UIColor colorWithRed:0.40 green:0.47 blue:0.95 alpha:1]; // accent

    self.viewControllers = @[
        [self tab:@"Home"    note:@"Home — recents, mixes, quick picks"],
        [self tab:@"Library" note:@"Library — songs, albums, artists, playlists"],
        [self tab:@"Radio"   note:@"Radio — stations"],
        [self tab:@"Search"  note:@"Search"],
    ];

    [self buildMiniPlayer];
}

- (UINavigationController *)tab:(NSString *)title note:(NSString *)note {
    GMPlaceholderViewController *vc = [[GMPlaceholderViewController alloc] init];
    vc.title = title;
    vc.note = note;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:title image:nil tag:0];
    return nav;
}

- (void)buildMiniPlayer {
    self.miniPlayer = [[UIControl alloc] init];
    self.miniPlayer.backgroundColor = [UIColor colorWithWhite:0.97 alpha:1];
    [self.miniPlayer addTarget:self action:@selector(presentNowPlaying)
              forControlEvents:UIControlEventTouchUpInside];

    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(16, 0, 240, 56)];
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    l.font = [UIFont systemFontOfSize:15];
    l.textColor = [UIColor darkGrayColor];
    l.text = @"Not playing";
    l.tag = 99;
    [self.miniPlayer addSubview:l];

    UIView *hair = [[UIView alloc] init];
    hair.backgroundColor = [UIColor colorWithWhite:0.85 alpha:1];
    hair.tag = 98;
    [self.miniPlayer addSubview:hair];

    [self.view addSubview:self.miniPlayer];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat h = 56;
    CGFloat barTop = CGRectGetMinY(self.tabBar.frame);
    self.miniPlayer.frame = CGRectMake(0, barTop - h, self.view.bounds.size.width, h);
    [self.miniPlayer viewWithTag:98].frame = CGRectMake(0, 0, self.miniPlayer.bounds.size.width, 0.5);
}

- (void)presentNowPlaying {
    // Placeholder until GMNowPlayingViewController lands.
    GMPlaceholderViewController *np = [[GMPlaceholderViewController alloc] init];
    np.note = @"Now Playing";
    np.view.backgroundColor = [UIColor blackColor];
    np.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:np animated:YES completion:nil];
}

@end
