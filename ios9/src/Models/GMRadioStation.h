#import <Foundation/Foundation.h>
@class GMTrack;

// An internet radio station: one saved on the Navidrome server (serverID), one
// found in the Radio Browser directory (browserUUID), or both. Identity is the
// stream address, so saved and found copies of one station match. Ported from
// glass-music's RadioStation.
@interface GMRadioStation : NSObject
@property (nonatomic, copy)   NSString *name;
@property (nonatomic, strong) NSURL    *streamURL;
@property (nonatomic, strong) NSURL    *homepage;
@property (nonatomic, strong) NSURL    *favicon;
@property (nonatomic, copy)   NSString *country;
@property (nonatomic, copy)   NSString *state;
@property (nonatomic, copy)   NSString *tags;        // comma-separated
@property (nonatomic, copy)   NSString *codec;
@property (nonatomic, assign) NSInteger bitrate;
@property (nonatomic, copy)   NSString *serverID;    // Navidrome id once saved
@property (nonatomic, copy)   NSString *browserUUID; // Radio Browser id (play counts)

@property (nonatomic, readonly) NSString *stationId;   // streamURL string
@property (nonatomic, readonly) NSString *subtitle;    // "Dallas, Texas · oldies"
@property (nonatomic, readonly) NSString *formatLabel; // "AAC 128", or nil

+ (NSString *)trackPrefix;                    // "radio:"
- (GMTrack *)asTrackWithArtwork:(NSData *)artwork;

// Persistence (for the on-device saved/details cache).
- (NSDictionary *)dictionaryRepresentation;
+ (instancetype)fromDictionary:(NSDictionary *)d;
@end
