#import <Foundation/Foundation.h>
@class GMTrack;

typedef void(^GMErrorBlock)(NSError *error);
typedef void(^GMTracksBlock)(NSArray<GMTrack *> *tracks, NSError *error);
typedef void(^GMJSONBlock)(NSDictionary *response, NSError *error); // the "subsonic-response" dict
typedef void(^GMDataBlock)(NSData *data, NSError *error);
typedef void(^GMStringBlock)(NSString *value);

// Thin Subsonic (Navidrome) client. Token auth: every call signs the URL with
// md5(password + fresh salt), so the password never crosses the wire. All
// completion blocks fire on the main thread.
@interface GMSubsonicClient : NSObject

- (instancetype)initWithBaseURL:(NSURL *)baseURL username:(NSString *)username password:(NSString *)password;
@property (nonatomic, readonly) NSURL *baseURL;
@property (nonatomic, readonly) NSString *username;

// Signed URLs (synchronous — carry auth in the query).
- (NSURL *)streamURLForId:(NSString *)serverId maxBitRate:(NSInteger)kbps format:(NSString *)format;
- (NSURL *)downloadURLForId:(NSString *)serverId;
- (NSURL *)coverArtURLForId:(NSString *)serverId size:(NSInteger)size;

// Calls.
- (void)ping:(GMErrorBlock)done;
- (void)allSongs:(GMTracksBlock)done;
- (void)search:(NSString *)query done:(GMTracksBlock)done;
- (void)playlists:(GMJSONBlock)done;
- (void)playlist:(NSString *)playlistId done:(GMJSONBlock)done;
- (void)songsForAlbum:(NSString *)albumId done:(GMTracksBlock)done;
- (void)newestAlbums:(GMJSONBlock)done;
- (void)lyricsForId:(NSString *)serverId done:(GMStringBlock)done;
- (void)coverArtForId:(NSString *)serverId size:(NSInteger)size done:(GMDataBlock)done;
- (void)scrobble:(NSString *)serverId;
- (void)star:(NSString *)serverId starred:(BOOL)starred;

// Internet radio stations held on the server (shared with the web player).
- (void)radioStations:(GMJSONBlock)done;   // response[@"internetRadioStations"][@"internetRadioStation"]
- (void)createRadioStation:(NSString *)name streamURL:(NSString *)streamURL
                  homepage:(NSString *)homepage done:(GMErrorBlock)done;
- (void)deleteRadioStation:(NSString *)serverId done:(GMErrorBlock)done;

@end
