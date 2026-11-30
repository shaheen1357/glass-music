#import <Foundation/Foundation.h>
@class UIImage;

// A song. Mirrors glass-music's Track: a server song (id prefixed "subsonic:") or
// a local file (id = path). Identity for dedup is contentKey (artist+album+title).
@interface GMTrack : NSObject <NSCopying>

@property (nonatomic, copy)   NSString *trackId;   // stable id
@property (nonatomic, strong) NSURL    *url;       // where the file is / will be cached
@property (nonatomic, copy)   NSString *title;
@property (nonatomic, copy)   NSString *artist;
@property (nonatomic, copy)   NSString *album;
@property (nonatomic, copy)   NSString *albumArtist;
@property (nonatomic, assign) NSInteger trackNumber;
@property (nonatomic, assign) NSInteger discNumber;
@property (nonatomic, assign) NSTimeInterval duration;
@property (nonatomic, strong) NSData   *artworkData;
@property (nonatomic, strong) NSDate   *dateAdded;
@property (nonatomic, copy)   NSString *lyrics;
@property (nonatomic, copy)   NSString *sourcePath;    // server's real path (remote only)
@property (nonatomic, copy)   NSString *genre;
@property (nonatomic, copy)   NSString *coverArtId;    // server cover-art id (remote only)

@property (nonatomic, readonly) BOOL isRemote;
@property (nonatomic, readonly) NSString *contentKey;  // artist\1album\1title, normalised
@property (nonatomic, readonly) NSString *looseKey;    // title\1 int(duration)
@property (nonatomic, readonly) UIImage *artwork;

+ (instancetype)fromSubsonicDict:(NSDictionary *)d;    // one "song"/"child" JSON object
+ (NSArray<GMTrack *> *)fromSubsonicArray:(NSArray *)arr;

// Persistence (for the download index — survives relaunch, works offline).
- (NSDictionary *)dictionaryRepresentation;
+ (instancetype)fromDictionary:(NSDictionary *)d;

@end
