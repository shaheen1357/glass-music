#import <UIKit/UIKit.h>

// The app shell: a tab bar (Home / Library / Radio / Search) with a mini-player
// strip above the bar that rises into the full Now Playing screen on tap.
@interface GMRootViewController : UITabBarController
- (void)presentNowPlaying;
@end
