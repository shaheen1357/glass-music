#import <Foundation/Foundation.h>
@class GMTrack;

// Shuffle that feels random rather than being random: liked / never-played songs
// weighted up, recently-played down, then spread so an artist or album doesn't
// come back to back. Ported from glass-music's SmartShuffle.
@interface GMSmartShuffle : NSObject
+ (NSArray<GMTrack *> *)order:(NSArray<GMTrack *> *)tracks;
@end
