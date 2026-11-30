#import <Foundation/Foundation.h>
@class GMRadioStation;

// Client for Radio Browser (radio-browser.info): a free, community-run directory
// of ~62,000 internet stations. It asks clients for a descriptive User-Agent, to
// pick one of its mirror servers, and to report each play as a "click". Broken
// streams are hidden. Ported from glass-music's RadioBrowser. All callbacks fire
// on the main thread.
@interface GMRadioBrowser : NSObject

+ (NSArray<NSString *> *)genres;   // hand-picked listening genres

// Stations, most-played first, live ones only. Any of name/countryCode/tag may be nil.
+ (void)stationsWithName:(NSString *)name countryCode:(NSString *)countryCode
                     tag:(NSString *)tag offset:(NSInteger)offset
                    done:(void (^)(NSArray<GMRadioStation *> *stations))done;

// Countries as dicts {name, code, count}, most stations first.
+ (void)countries:(void (^)(NSArray<NSDictionary *> *countries))done;

// The directory's entry for a stream address (logo, place, genre), or nil.
+ (void)stationByURL:(NSURL *)url done:(void (^)(GMRadioStation *station))done;

+ (void)reportClick:(NSString *)uuid;   // best effort
@end
