#import <UIKit/UIKit.h>
@class GMTrack;

// Full-screen lyrics for a track: synced karaoke (active line highlighted,
// auto-scroll, tap a line to seek) when timed lyrics exist, plain scroll
// otherwise. Ported from glass-music's LyricsView.
@interface GMLyricsViewController : UIViewController
- (instancetype)initWithTrack:(GMTrack *)track;
@end
