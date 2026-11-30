#import <UIKit/UIKit.h>
@class GMTrack;

// A reusable list of tracks with Play / Shuffle header — used for an album, an
// artist, a playlist, or search results. Set `tracks` (now or later, async).
@interface GMTrackListViewController : UITableViewController
@property (nonatomic, strong) NSArray<GMTrack *> *tracks;
- (instancetype)initWithTitle:(NSString *)title tracks:(NSArray<GMTrack *> *)tracks;
@end
