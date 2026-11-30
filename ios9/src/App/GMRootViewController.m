#import "GMRootViewController.h"
#import "GMApp.h"
#import "GMPlayer.h"
#import "GMTrack.h"
#import "GMHomeViewController.h"
#import "GMLibraryViewController.h"
#import "GMSearchViewController.h"
#import "GMRadioViewController.h"
#import "GMNowPlayingViewController.h"

// --- Placeholder screen for tabs not yet built out. ---
@interface GMPlaceholderViewController : UIViewController
@property (nonatomic, copy) NSString *note;
@end
@implementation GMPlaceholderViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor whiteColor];
    UILabel *l = [[UILabel alloc] initWithFrame:self.view.bounds];
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    l.textAlignment = NSTextAlignmentCenter; l.numberOfLines = 0;
    l.textColor = [UIColor colorWithWhite:0.6 alpha:1]; l.font = [UIFont systemFontOfSize:16];
    l.text = self.note ?: self.title;
    [self.view addSubview:l];
}
@end


@interface GMRootViewController ()
@property (nonatomic, strong) UIControl *miniPlayer;
@property (nonatomic, strong) UILabel *miniLabel;
@property (nonatomic, strong) UIButton *miniPlay;
@end

@implementation GMRootViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.tintColor = [UIColor colorWithRed:0.52 green:0.58 blue:0.98 alpha:1];

    GMLibraryViewController *library = [[GMLibraryViewController alloc] init];

    self.viewControllers = @[
        [self nav:[[GMHomeViewController alloc] init] title:@"Home"],
        [self nav:library title:@"Library"],
        [self nav:[[GMRadioViewController alloc] init] title:@"Radio"],
        [self nav:[[GMSearchViewController alloc] init] title:@"Search"],
    ];
    self.selectedIndex = 1;

    [self buildMiniPlayer];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateMini)
        name:GMPlayerDidChange object:nil];
    [self updateMini];
}

- (UIViewController *)placeholder:(NSString *)title note:(NSString *)note {
    GMPlaceholderViewController *vc = [[GMPlaceholderViewController alloc] init];
    vc.title = title; vc.note = note; return vc;
}
- (UINavigationController *)nav:(UIViewController *)root title:(NSString *)title {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:root];
    nav.tabBarItem = [[UITabBarItem alloc] initWithTitle:title image:nil tag:0];
    return nav;
}

- (void)buildMiniPlayer {
    self.miniPlayer = [[UIControl alloc] init];
    self.miniPlayer.backgroundColor = [UIColor colorWithWhite:0.97 alpha:1];
    [self.miniPlayer addTarget:self action:@selector(presentNowPlaying)
              forControlEvents:UIControlEventTouchUpInside];

    UIView *hair = [[UIView alloc] init]; hair.tag = 98;
    hair.backgroundColor = [UIColor colorWithWhite:0.85 alpha:1];
    [self.miniPlayer addSubview:hair];

    self.miniLabel = [[UILabel alloc] init];
    self.miniLabel.font = [UIFont systemFontOfSize:14];
    self.miniLabel.textColor = [UIColor darkGrayColor];
    [self.miniPlayer addSubview:self.miniLabel];

    self.miniPlay = [UIButton buttonWithType:UIButtonTypeSystem];
    self.miniPlay.titleLabel.font = [UIFont systemFontOfSize:22];
    [self.miniPlay setTitleColor:[UIColor darkGrayColor] forState:UIControlStateNormal];
    [self.miniPlay addTarget:self action:@selector(miniPlayTapped)
            forControlEvents:UIControlEventTouchUpInside];
    [self.miniPlayer addSubview:self.miniPlay];

    [self.view addSubview:self.miniPlayer];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat h = 52, W = self.view.bounds.size.width;
    CGFloat barTop = CGRectGetMinY(self.tabBar.frame);
    self.miniPlayer.frame = CGRectMake(0, barTop - h, W, h);
    [self.miniPlayer viewWithTag:98].frame = CGRectMake(0, 0, W, 0.5);
    self.miniLabel.frame = CGRectMake(16, 0, W - 72, h);
    self.miniPlay.frame = CGRectMake(W - 56, 0, 48, h);
}

- (void)updateMini {
    GMPlayer *p = [GMApp shared].player;
    GMTrack *t = p.currentTrack;
    BOOL show = (t != nil);
    self.miniPlayer.hidden = !show;
    if (!show) return;
    self.miniLabel.text = [NSString stringWithFormat:@"%@ — %@", t.title, t.artist];
    [self.miniPlay setTitle:(p.isPlaying ? @"❚❚" : @"▶") forState:UIControlStateNormal];
}

- (void)miniPlayTapped { [[GMApp shared].player togglePlayPause]; }

- (void)presentNowPlaying {
    GMNowPlayingViewController *np = [[GMNowPlayingViewController alloc] init];
    np.modalPresentationStyle = UIModalPresentationFullScreen;
    np.modalTransitionStyle = UIModalTransitionStyleCoverVertical;
    [self presentViewController:np animated:YES completion:nil];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

@end
