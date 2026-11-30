#import "GMTrack.h"
#import "GMSubsonicID.h"
#import <UIKit/UIKit.h>

static NSString *GMStr(id v, NSString *fallback) {
    if ([v isKindOfClass:[NSString class]] && [(NSString *)v length]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    return fallback;
}
static NSInteger GMInt(id v) {
    if ([v respondsToSelector:@selector(integerValue)]) return [v integerValue];
    return 0;
}
static NSString *GMNorm(NSString *s) {
    return [[s lowercaseString] stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
}

@implementation GMTrack

+ (instancetype)fromSubsonicDict:(NSDictionary *)d {
    if (![d isKindOfClass:[NSDictionary class]]) return nil;
    GMTrack *t = [[GMTrack alloc] init];
    NSString *sid = GMStr(d[@"id"], @"");
    t.trackId     = [[GMSubsonicID prefix] stringByAppendingString:sid];
    t.title       = GMStr(d[@"title"], @"Unknown");
    t.artist      = GMStr(d[@"artist"], @"Unknown Artist");
    t.album       = GMStr(d[@"album"], @"Unknown Album");
    id aa = d[@"albumArtist"]; t.albumArtist = [aa isKindOfClass:[NSString class]] ? aa : nil;
    t.trackNumber = GMInt(d[@"track"]);
    t.discNumber  = GMInt(d[@"discNumber"]);
    t.duration    = (NSTimeInterval)GMInt(d[@"duration"]);
    id g = d[@"genre"]; t.genre = [g isKindOfClass:[NSString class]] ? g : nil;
    id p = d[@"path"];  t.sourcePath = [p isKindOfClass:[NSString class]] ? p : nil;
    id ca = d[@"coverArt"]; t.coverArtId = [ca isKindOfClass:[NSString class]] ? ca : sid;
    t.dateAdded   = [NSDate date];
    return t;
}

+ (NSArray<GMTrack *> *)fromSubsonicArray:(NSArray *)arr {
    if (![arr isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:arr.count];
    for (id d in arr) { GMTrack *t = [self fromSubsonicDict:d]; if (t) [out addObject:t]; }
    return out;
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"id"] = self.trackId ?: @"";
    d[@"title"] = self.title ?: @"";
    d[@"artist"] = self.artist ?: @"";
    d[@"album"] = self.album ?: @"";
    if (self.albumArtist) d[@"albumArtist"] = self.albumArtist;
    d[@"track"] = @(self.trackNumber);
    d[@"disc"] = @(self.discNumber);
    d[@"duration"] = @(self.duration);
    if (self.genre) d[@"genre"] = self.genre;
    if (self.sourcePath) d[@"sourcePath"] = self.sourcePath;
    if (self.coverArtId) d[@"coverArt"] = self.coverArtId;
    if (self.url) d[@"url"] = self.url.absoluteString;
    return d;
}

+ (instancetype)fromDictionary:(NSDictionary *)d {
    if (![d isKindOfClass:[NSDictionary class]]) return nil;
    GMTrack *t = [[GMTrack alloc] init];
    t.trackId = GMStr(d[@"id"], @"");
    t.title = GMStr(d[@"title"], @"Unknown");
    t.artist = GMStr(d[@"artist"], @"Unknown Artist");
    t.album = GMStr(d[@"album"], @"Unknown Album");
    id aa = d[@"albumArtist"]; t.albumArtist = [aa isKindOfClass:[NSString class]] ? aa : nil;
    t.trackNumber = GMInt(d[@"track"]);
    t.discNumber = GMInt(d[@"disc"]);
    t.duration = (NSTimeInterval)GMInt(d[@"duration"]);
    id g = d[@"genre"]; t.genre = [g isKindOfClass:[NSString class]] ? g : nil;
    id sp = d[@"sourcePath"]; t.sourcePath = [sp isKindOfClass:[NSString class]] ? sp : nil;
    id ca = d[@"coverArt"]; t.coverArtId = [ca isKindOfClass:[NSString class]] ? ca : nil;
    id u = d[@"url"]; if ([u isKindOfClass:[NSString class]]) t.url = [NSURL URLWithString:u];
    t.dateAdded = [NSDate date];
    return t;
}

- (BOOL)isRemote { return [GMSubsonicID isRemote:self.trackId]; }

- (NSString *)contentKey {
    return [NSString stringWithFormat:@"%@\1%@\1%@",
            GMNorm(self.artist), GMNorm(self.album), GMNorm(self.title)];
}

- (NSString *)looseKey {
    return [NSString stringWithFormat:@"%@\1%ld", GMNorm(self.title), (long)self.duration];
}

- (UIImage *)artwork {
    return self.artworkData ? [UIImage imageWithData:self.artworkData] : nil;
}

- (id)copyWithZone:(NSZone *)zone {
    GMTrack *c = [[GMTrack allocWithZone:zone] init];
    c.trackId = self.trackId; c.url = self.url; c.title = self.title;
    c.artist = self.artist; c.album = self.album; c.albumArtist = self.albumArtist;
    c.trackNumber = self.trackNumber; c.discNumber = self.discNumber;
    c.duration = self.duration; c.artworkData = self.artworkData;
    c.dateAdded = self.dateAdded; c.lyrics = self.lyrics;
    c.sourcePath = self.sourcePath; c.genre = self.genre; c.coverArtId = self.coverArtId;
    return c;
}

- (BOOL)isEqual:(id)object {
    return [object isKindOfClass:[GMTrack class]] &&
           [[(GMTrack *)object trackId] isEqualToString:self.trackId];
}
- (NSUInteger)hash { return self.trackId.hash; }

@end
