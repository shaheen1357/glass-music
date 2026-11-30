#import <Foundation/Foundation.h>
@class GMRadioStation;

extern NSString *const GMRadioStationsChanged;

// Your saved radio stations. Navidrome holds the list (shared with the web player);
// saving or removing one here changes it there. Navidrome stores only name/stream/
// homepage, so directory extras (logo, place, genre, format) are kept on the phone,
// keyed by stream address. The list is cached so Radio opens instantly and offline.
// Ported from glass-music's RadioStore.
@interface GMRadioStore : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSArray<GMRadioStation *> *saved;
@property (nonatomic, readonly) NSString *lastError;

- (BOOL)isSaved:(GMRadioStation *)station;
- (void)refresh;
- (void)save:(GMRadioStation *)station;
- (void)remove:(GMRadioStation *)station;
- (void)addName:(NSString *)name streamURL:(NSURL *)streamURL;
@end
