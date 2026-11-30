#import "GMPlayStats.h"

static NSString *const kCounts = @"gm.stats.counts";
static NSString *const kLast   = @"gm.stats.last";

@implementation GMPlayStats {
    NSMutableDictionary<NSString *, NSNumber *> *_counts;
    NSMutableDictionary<NSString *, NSNumber *> *_last;   // trackId -> unix time
}

+ (instancetype)shared {
    static GMPlayStats *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[GMPlayStats alloc] init]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
        _counts = [([d dictionaryForKey:kCounts] ?: @{}) mutableCopy];
        _last   = [([d dictionaryForKey:kLast] ?: @{}) mutableCopy];
    }
    return self;
}

- (NSInteger)playCountFor:(NSString *)trackId { return trackId ? _counts[trackId].integerValue : 0; }
- (NSDate *)lastPlayedFor:(NSString *)trackId {
    NSNumber *n = trackId ? _last[trackId] : nil;
    return n ? [NSDate dateWithTimeIntervalSince1970:n.doubleValue] : nil;
}

- (void)recordPlay:(NSString *)trackId {
    if (!trackId) return;
    _counts[trackId] = @([self playCountFor:trackId] + 1);
    _last[trackId] = @([[NSDate date] timeIntervalSince1970]);
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:_counts forKey:kCounts];
    [d setObject:_last forKey:kLast];
}

@end
