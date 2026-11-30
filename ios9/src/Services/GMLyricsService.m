#import "GMLyricsService.h"
#import "GMTrack.h"
#import "GMApp.h"
#import "GMSubsonicID.h"
#import "GMSubsonicClient.h"

@implementation GMLyricLine
@end

@implementation GMLyricsService

#pragma mark - Resolve

+ (void)resolveForTrack:(GMTrack *)t done:(GMLyricsBlock)done {
    if (!t) { done(nil, nil); return; }

    // 1. Cache (synced wins; a cached plain or miss is honoured without refetch).
    NSDictionary *cached = [self cacheRead:t];
    if (cached) {
        NSArray *syn = [self parse:cached[@"synced"]];
        if (syn.count) { done(syn, nil); return; }
        NSString *p = [cached[@"plain"] length] ? cached[@"plain"] : nil;
        done(nil, p ?: [self embedded:t]);
        return;
    }

    // 2. Server lyrics first for a remote song (often the same tags a local copy has).
    GMSubsonicClient *client = [GMApp shared].client;
    if ([t isRemote] && client) {
        [client lyricsForId:[GMSubsonicID serverIDFor:t.trackId] done:^(NSString *text) {
            NSArray *syn = [self parse:text];
            if (syn.count) { [self cacheWrite:t synced:text plain:nil]; done(syn, nil); return; }
            NSString *serverPlain = text.length ? text : nil;
            [self lrclib:t done:^(NSString *synced, NSString *plain, BOOL definitive) {
                NSArray *s2 = [self parse:synced];
                if (s2.count) { if (definitive) [self cacheWrite:t synced:synced plain:plain]; done(s2, nil); return; }
                NSString *p = [plain length] ? plain : (serverPlain ?: [self embedded:t]);
                if (definitive) [self cacheWrite:t synced:nil plain:(serverPlain ?: plain)];
                done(nil, [p length] ? p : nil);
            }];
        }];
        return;
    }

    // 3. Non-remote: LRCLIB then the embedded tag.
    [self lrclib:t done:^(NSString *synced, NSString *plain, BOOL definitive) {
        NSArray *s2 = [self parse:synced];
        if (s2.count) { if (definitive) [self cacheWrite:t synced:synced plain:plain]; done(s2, nil); return; }
        NSString *p = [plain length] ? plain : [self embedded:t];
        if (definitive) [self cacheWrite:t synced:nil plain:plain];
        done(nil, [p length] ? p : nil);
    }];
}

+ (NSString *)embedded:(GMTrack *)t {
    NSString *s = [t.lyrics stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return s.length ? s : nil;
}

#pragma mark - LRCLIB (lrclib.net, keyless)

// Navidrome joins artists as "A • B"; LRCLIB knows the song under "A".
+ (NSString *)primaryArtist:(NSString *)artist {
    NSString *first = [[artist componentsSeparatedByString:@" • "] firstObject] ?: artist;
    NSString *t = [first stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    return t.length ? t : artist;
}

// definitive == YES for a real answer (200/404); NO for a network failure, so a
// transient blip is never cached as a permanent "no lyrics".
+ (void)lrclib:(GMTrack *)t done:(void (^)(NSString *synced, NSString *plain, BOOL definitive))done {
    NSString *artist = [self primaryArtist:t.artist];
    if (!t.title.length || !artist.length || [artist isEqualToString:@"Unknown Artist"]) {
        done(nil, nil, YES); return;
    }
    NSURLComponents *c = [NSURLComponents componentsWithString:@"https://lrclib.net/api/get"];
    c.queryItems = @[
        [NSURLQueryItem queryItemWithName:@"artist_name" value:artist],
        [NSURLQueryItem queryItemWithName:@"track_name"  value:t.title],
        [NSURLQueryItem queryItemWithName:@"album_name"  value:t.album ?: @""],
        [NSURLQueryItem queryItemWithName:@"duration"    value:[NSString stringWithFormat:@"%d", (int)(t.duration + 0.5)]],
    ];
    if (!c.URL) { done(nil, nil, YES); return; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:c.URL];
    [req setValue:@"glass-music/1.0 (iOS 9 music player)" forHTTPHeaderField:@"User-Agent"];
    req.timeoutInterval = 12;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        NSString *synced = nil, *plain = nil; BOOL definitive = NO;
        NSHTTPURLResponse *http = [resp isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)resp : nil;
        if (http) {
            if (http.statusCode == 404) { definitive = YES; }        // real miss: cache it
            else if (http.statusCode == 200 && data) {
                NSDictionary *j = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
                if ([j isKindOfClass:[NSDictionary class]]) {
                    definitive = YES;
                    id s = j[@"syncedLyrics"], p = j[@"plainLyrics"];
                    if ([s isKindOfClass:[NSString class]]) synced = s;
                    if ([p isKindOfClass:[NSString class]]) plain = p;
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(synced, plain, definitive); });
    }];
    [task resume];
}

#pragma mark - LRC parsing (multi-timestamp, [offset:], gap markers)

+ (NSArray<GMLyricLine *> *)parse:(NSString *)content {
    if (!content.length) return @[];
    double offset = 0;
    NSMutableArray<GMLyricLine *> *lines = [NSMutableArray array];
    NSCharacterSet *nl = [NSCharacterSet characterSetWithCharactersInString:@"\n\r"];
    for (NSString *raw in [content componentsSeparatedByCharactersInSet:nl]) {
        NSString *rest = raw;
        NSMutableArray<NSNumber *> *times = [NSMutableArray array];
        while ([rest hasPrefix:@"["]) {
            NSRange close = [rest rangeOfString:@"]"];
            if (close.location == NSNotFound) break;
            NSString *tag = [rest substringWithRange:NSMakeRange(1, close.location - 1)];
            double ts;
            if ([self time:tag into:&ts]) {
                [times addObject:@(ts)];
            } else if ([[tag lowercaseString] hasPrefix:@"offset:"]) {
                NSString *v = [[tag substringFromIndex:7] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                offset = [v doubleValue] / 1000.0;
            }
            rest = [rest substringFromIndex:close.location + 1];
        }
        if (!times.count) continue;
        NSString *text = [rest stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        for (NSNumber *tn in times) {
            GMLyricLine *ln = [[GMLyricLine alloc] init];
            ln.time = MAX(0, tn.doubleValue - offset);
            ln.text = text;
            [lines addObject:ln];
        }
    }
    [lines sortUsingComparator:^NSComparisonResult(GMLyricLine *a, GMLyricLine *b) {
        return a.time < b.time ? NSOrderedAscending : (a.time > b.time ? NSOrderedDescending : NSOrderedSame);
    }];
    return lines;
}

// "mm:ss.xx" -> seconds. Returns NO for non-time tags (ti:, ar:, offset:, …).
+ (BOOL)time:(NSString *)tag into:(double *)out {
    NSArray *parts = [tag componentsSeparatedByString:@":"];
    if (parts.count != 2) return NO;
    NSScanner *ms = [NSScanner scannerWithString:parts[0]];
    double m; if (![ms scanDouble:&m] || !ms.isAtEnd) return NO;
    NSArray *sec = [parts[1] componentsSeparatedByString:@"."];
    double s = [sec[0] doubleValue];
    if (![[NSScanner scannerWithString:sec[0]] scanDouble:&s]) return NO;
    double frac = 0;
    if (sec.count > 1) frac = [[@"0." stringByAppendingString:sec[1]] doubleValue];
    *out = m * 60 + s + frac;
    return YES;
}

#pragma mark - Cache (Documents/Lyrics/<key>.plist)

+ (NSString *)cacheDir {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"Lyrics"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    return dir;
}

+ (NSString *)cachePath:(GMTrack *)t {
    NSString *raw = [[NSString stringWithFormat:@"%@-%@-%@-%d",
                      [self primaryArtist:t.artist], t.title ?: @"", t.album ?: @"", (int)(t.duration + 0.5)] lowercaseString];
    NSMutableString *safe = [NSMutableString string];
    NSCharacterSet *ok = [NSCharacterSet alphanumericCharacterSet];
    for (NSUInteger i = 0; i < raw.length && safe.length < 120; i++) {
        unichar ch = [raw characterAtIndex:i];
        [safe appendFormat:@"%C", (unichar)([ok characterIsMember:ch] ? ch : '_')];
    }
    return [[self cacheDir] stringByAppendingPathComponent:[safe stringByAppendingString:@".plist"]];
}

+ (NSDictionary *)cacheRead:(GMTrack *)t {
    return [NSDictionary dictionaryWithContentsOfFile:[self cachePath:t]];
}

+ (void)cacheWrite:(GMTrack *)t synced:(NSString *)synced plain:(NSString *)plain {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    if (synced) d[@"synced"] = synced;
    if (plain)  d[@"plain"]  = plain;
    [d writeToFile:[self cachePath:t] atomically:YES];
}

@end
