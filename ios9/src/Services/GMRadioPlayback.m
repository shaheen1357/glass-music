#import "GMRadioPlayback.h"
#import "GMRadioStation.h"
#import "GMRadioBrowser.h"
#import "GMTrack.h"
#import "GMApp.h"
#import "GMPlayer.h"

@implementation GMRadioPlayback

+ (void)play:(GMRadioStation *)station {
    if (!station) return;
    void (^start)(NSData *) = ^(NSData *art) {
        GMTrack *t = [station asTrackWithArtwork:art];
        [[GMApp shared].player playTracks:@[t] startAt:0];
        if (station.browserUUID.length) [GMRadioBrowser reportClick:station.browserUUID];
    };
    if (station.favicon) {
        NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:station.favicon];
        r.timeoutInterval = 4;
        NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:r
            completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{ start(data); });
        }];
        [task resume];
    } else {
        start(nil);
    }
}

@end
