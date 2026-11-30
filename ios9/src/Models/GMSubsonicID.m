#import "GMSubsonicID.h"

static NSString *const kPrefix = @"subsonic:";

@implementation GMSubsonicID
+ (NSString *)prefix { return kPrefix; }
+ (BOOL)isRemote:(NSString *)trackId { return [trackId hasPrefix:kPrefix]; }
+ (NSString *)serverIDFor:(NSString *)trackId {
    return [self isRemote:trackId] ? [trackId substringFromIndex:kPrefix.length] : nil;
}
@end
