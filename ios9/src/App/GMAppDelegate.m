#import "GMAppDelegate.h"
#import "GMRootViewController.h"
#import "GMApp.h"
#import <AVFoundation/AVFoundation.h>

@implementation GMAppDelegate

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {

    // Audio keeps playing when the app is backgrounded / the screen locks.
    NSError *err = nil;
    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:&err];
    [[AVAudioSession sharedInstance] setActive:YES error:&err];
    [application beginReceivingRemoteControlEvents];

    [[GMApp shared] start];

    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    self.window.rootViewController = [[GMRootViewController alloc] init];
    [self.window makeKeyAndVisible];
    return YES;
}

@end
