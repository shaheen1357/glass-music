#import "GMSubsonicClient.h"
#import "GMTrack.h"
#import <CommonCrypto/CommonCrypto.h>

static NSString *GMmd5hex(NSString *s) {
    const char *c = [s UTF8String] ?: "";
    unsigned char r[CC_MD5_DIGEST_LENGTH];
    CC_MD5(c, (CC_LONG)strlen(c), r);
    NSMutableString *o = [NSMutableString stringWithCapacity:CC_MD5_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) [o appendFormat:@"%02x", r[i]];
    return o;
}
static NSString *GMrandomSalt(void) {
    NSMutableString *s = [NSMutableString string];
    for (int i = 0; i < 12; i++) [s appendFormat:@"%x", arc4random_uniform(16)];
    return s;
}

@interface GMSubsonicClient ()
@property (nonatomic, copy) NSString *password;
@end

@implementation GMSubsonicClient

- (instancetype)initWithBaseURL:(NSURL *)baseURL username:(NSString *)username password:(NSString *)password {
    if ((self = [super init])) {
        _baseURL = baseURL; _username = [username copy]; _password = [password copy];
    }
    return self;
}

- (NSError *)errorWithMessage:(NSString *)m {
    return [NSError errorWithDomain:@"GMSubsonic" code:1
                          userInfo:@{NSLocalizedDescriptionKey: m ?: @"Server error"}];
}

- (NSURL *)apiURL:(NSString *)endpoint items:(NSArray<NSURLQueryItem *> *)items {
    NSURL *base = [[self.baseURL URLByAppendingPathComponent:@"rest"]
                   URLByAppendingPathComponent:[endpoint stringByAppendingString:@".view"]];
    NSURLComponents *c = [NSURLComponents componentsWithURL:base resolvingAgainstBaseURL:NO];
    if (!c) return nil;
    NSString *salt = GMrandomSalt();
    NSString *token = GMmd5hex([self.password stringByAppendingString:salt]);
    NSMutableArray *q = [@[
        [NSURLQueryItem queryItemWithName:@"u" value:self.username],
        [NSURLQueryItem queryItemWithName:@"t" value:token],
        [NSURLQueryItem queryItemWithName:@"s" value:salt],
        [NSURLQueryItem queryItemWithName:@"v" value:@"1.16.1"],
        [NSURLQueryItem queryItemWithName:@"c" value:@"glass-music"],
        [NSURLQueryItem queryItemWithName:@"f" value:@"json"],
    ] mutableCopy];
    if (items) [q addObjectsFromArray:items];
    c.queryItems = q;
    return c.URL;
}

- (NSURL *)streamURLForId:(NSString *)serverId maxBitRate:(NSInteger)kbps format:(NSString *)format {
    NSMutableArray *items = [@[[NSURLQueryItem queryItemWithName:@"id" value:serverId]] mutableCopy];
    if (kbps > 0) [items addObject:[NSURLQueryItem queryItemWithName:@"maxBitRate" value:@(kbps).stringValue]];
    if (format.length) [items addObject:[NSURLQueryItem queryItemWithName:@"format" value:format]];
    return [self apiURL:@"stream" items:items];
}
- (NSURL *)downloadURLForId:(NSString *)serverId {
    return [self apiURL:@"download" items:@[[NSURLQueryItem queryItemWithName:@"id" value:serverId]]];
}
- (NSURL *)coverArtURLForId:(NSString *)serverId size:(NSInteger)size {
    NSMutableArray *items = [@[[NSURLQueryItem queryItemWithName:@"id" value:serverId]] mutableCopy];
    if (size > 0) [items addObject:[NSURLQueryItem queryItemWithName:@"size" value:@(size).stringValue]];
    return [self apiURL:@"getCoverArt" items:items];
}

// Core GET → the "subsonic-response" dict, on the main thread.
- (void)get:(NSString *)endpoint items:(NSArray *)items done:(GMJSONBlock)done {
    NSURL *u = [self apiURL:endpoint items:items];
    if (!u) { if (done) done(nil, [self errorWithMessage:@"The server address isn't valid."]); return; }
    __weak typeof(self) ws = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithURL:u
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        NSDictionary *sr = nil; NSError *outErr = error;
        if (!error && data) {
            id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            sr = [root isKindOfClass:[NSDictionary class]] ? root[@"subsonic-response"] : nil;
            if (![sr isKindOfClass:[NSDictionary class]]) {
                outErr = [ws errorWithMessage:@"Unexpected response from the server."]; sr = nil;
            } else if ([sr[@"status"] isEqualToString:@"failed"]) {
                id e = sr[@"error"];
                outErr = [ws errorWithMessage:[e isKindOfClass:[NSDictionary class]] ? e[@"message"] : @"Server error"];
                sr = nil;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(sr, outErr); });
    }];
    [task resume];
}

- (void)ping:(GMErrorBlock)done {
    [self get:@"ping" items:nil done:^(NSDictionary *sr, NSError *e) { if (done) done(e); }];
}

- (void)allSongs:(GMTracksBlock)done {
    [self get:@"search3" items:@[
        [NSURLQueryItem queryItemWithName:@"query" value:@""],
        [NSURLQueryItem queryItemWithName:@"songCount" value:@"10000"],
        [NSURLQueryItem queryItemWithName:@"albumCount" value:@"0"],
        [NSURLQueryItem queryItemWithName:@"artistCount" value:@"0"],
    ] done:^(NSDictionary *sr, NSError *e) {
        if (e) { if (done) done(nil, e); return; }
        if (done) done([GMTrack fromSubsonicArray:sr[@"searchResult3"][@"song"]], nil);
    }];
}

- (void)search:(NSString *)query done:(GMTracksBlock)done {
    [self get:@"search3" items:@[
        [NSURLQueryItem queryItemWithName:@"query" value:query ?: @""],
        [NSURLQueryItem queryItemWithName:@"songCount" value:@"200"],
    ] done:^(NSDictionary *sr, NSError *e) {
        if (e) { if (done) done(nil, e); return; }
        if (done) done([GMTrack fromSubsonicArray:sr[@"searchResult3"][@"song"]], nil);
    }];
}

- (void)playlists:(GMJSONBlock)done { [self get:@"getPlaylists" items:nil done:done]; }
- (void)playlist:(NSString *)playlistId done:(GMJSONBlock)done {
    [self get:@"getPlaylist" items:@[[NSURLQueryItem queryItemWithName:@"id" value:playlistId]] done:done];
}
- (void)newestAlbums:(GMJSONBlock)done {
    [self get:@"getAlbumList2" items:@[
        [NSURLQueryItem queryItemWithName:@"type" value:@"newest"],
        [NSURLQueryItem queryItemWithName:@"size" value:@"100"]] done:done];
}

- (void)songsForAlbum:(NSString *)albumId done:(GMTracksBlock)done {
    [self get:@"getAlbum" items:@[[NSURLQueryItem queryItemWithName:@"id" value:albumId]]
         done:^(NSDictionary *sr, NSError *e) {
        if (e) { if (done) done(nil, e); return; }
        if (done) done([GMTrack fromSubsonicArray:sr[@"album"][@"song"]], nil);
    }];
}

- (void)lyricsForId:(NSString *)serverId done:(GMStringBlock)done {
    [self get:@"getLyricsBySongId" items:@[[NSURLQueryItem queryItemWithName:@"id" value:serverId]]
         done:^(NSDictionary *sr, NSError *e) {
        NSString *val = nil;
        id lyrics = sr[@"lyricsList"][@"structuredLyrics"];
        if ([lyrics isKindOfClass:[NSArray class]] && [lyrics count]) {
            id lines = [lyrics[0] objectForKey:@"line"];
            if ([lines isKindOfClass:[NSArray class]]) {
                NSMutableArray *txt = [NSMutableArray array];
                for (id ln in lines) { id v = [ln objectForKey:@"value"]; if (v) [txt addObject:v]; }
                val = [txt componentsJoinedByString:@"\n"];
            }
        }
        if (!val.length) { id plain = sr[@"lyrics"][@"value"]; if ([plain isKindOfClass:[NSString class]]) val = plain; }
        if (done) done(val);
    }];
}

- (void)coverArtForId:(NSString *)serverId size:(NSInteger)size done:(GMDataBlock)done {
    NSURL *u = [self coverArtURLForId:serverId size:size];
    if (!u) { if (done) done(nil, [self errorWithMessage:@"bad url"]); return; }
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithURL:u
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(data, error); });
    }];
    [task resume];
}

- (void)scrobble:(NSString *)serverId {
    [self get:@"scrobble" items:@[[NSURLQueryItem queryItemWithName:@"id" value:serverId],
                                  [NSURLQueryItem queryItemWithName:@"submission" value:@"true"]] done:nil];
}
- (void)star:(NSString *)serverId starred:(BOOL)starred {
    [self get:(starred ? @"star" : @"unstar")
        items:@[[NSURLQueryItem queryItemWithName:@"id" value:serverId]] done:nil];
}

- (void)radioStations:(GMJSONBlock)done {
    [self get:@"getInternetRadioStations" items:nil done:done];
}
- (void)createRadioStation:(NSString *)name streamURL:(NSString *)streamURL
                  homepage:(NSString *)homepage done:(GMErrorBlock)done {
    NSMutableArray *items = [@[
        [NSURLQueryItem queryItemWithName:@"name" value:name ?: @"Station"],
        [NSURLQueryItem queryItemWithName:@"streamUrl" value:streamURL ?: @""],
    ] mutableCopy];
    if (homepage.length) [items addObject:[NSURLQueryItem queryItemWithName:@"homepageUrl" value:homepage]];
    [self get:@"createInternetRadioStation" items:items done:^(NSDictionary *sr, NSError *e) { if (done) done(e); }];
}
- (void)deleteRadioStation:(NSString *)serverId done:(GMErrorBlock)done {
    [self get:@"deleteInternetRadioStation" items:@[[NSURLQueryItem queryItemWithName:@"id" value:serverId]]
         done:^(NSDictionary *sr, NSError *e) { if (done) done(e); }];
}

@end
