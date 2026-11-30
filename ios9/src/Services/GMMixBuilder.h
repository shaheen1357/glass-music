#import <Foundation/Foundation.h>
@class GMTrack;

// One auto-generated "Made for You" mix.
@interface GMMix : NSObject
@property (nonatomic, copy) NSString *mixId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSArray<GMTrack *> *tracks;
@end

// Builds mixes from the library + play history, all offline. Day-seeded so a mix
// is stable within a day instead of reshuffling on every render. Ported from
// glass-music's MixBuilder.
@interface GMMixBuilder : NSObject
+ (NSArray<GMMix *> *)mixesFromTracks:(NSArray<GMTrack *> *)all;
// A continuous "radio" tail for autoplay: favourites-leaning, shuffled.
+ (NSArray<GMTrack *> *)autoplayFrom:(NSArray<GMTrack *> *)all limit:(NSInteger)limit;
@end
