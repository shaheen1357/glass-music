#import <Foundation/Foundation.h>

// Per-track play counts and last-played times, persisted. Feeds Smart Shuffle.
@interface GMPlayStats : NSObject
+ (instancetype)shared;
- (NSInteger)playCountFor:(NSString *)trackId;
- (NSDate *)lastPlayedFor:(NSString *)trackId;
- (void)recordPlay:(NSString *)trackId;
@end
