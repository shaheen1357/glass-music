#import <Foundation/Foundation.h>

// Server track ids are namespaced "subsonic:<serverId>" so a remote song is
// distinguishable from a local (path-id) one.
@interface GMSubsonicID : NSObject
+ (NSString *)prefix;                              // @"subsonic:"
+ (BOOL)isRemote:(NSString *)trackId;
+ (NSString *)serverIDFor:(NSString *)trackId;     // strips the prefix, or nil
@end
