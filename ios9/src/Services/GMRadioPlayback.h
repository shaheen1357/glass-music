#import <Foundation/Foundation.h>
@class GMRadioStation;

// Plays a station as a live track: fetch its logo briefly (for the player + lock
// screen), start the stream, then report the play to the directory. Ported from
// glass-music's RadioPlayback.
@interface GMRadioPlayback : NSObject
+ (void)play:(GMRadioStation *)station;
@end
