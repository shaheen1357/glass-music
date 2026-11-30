#import "GMRadioStation.h"
#import "GMTrack.h"

@implementation GMRadioStation

+ (NSString *)trackPrefix { return @"radio:"; }

- (NSString *)stationId { return self.streamURL.absoluteString ?: self.name; }

- (NSString *)subtitle {
    NSMutableArray *place = [NSMutableArray array];
    if (self.state.length) [place addObject:self.state];
    if (self.country.length) [place addObject:self.country];
    NSMutableArray *genre = [NSMutableArray array];
    for (NSString *raw in [self.tags componentsSeparatedByString:@","]) {
        NSString *t = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (t.length) [genre addObject:t];
        if (genre.count >= 2) break;
    }
    NSMutableArray *parts = [NSMutableArray array];
    if (place.count) [parts addObject:[place componentsJoinedByString:@", "]];
    if (genre.count) [parts addObject:[genre componentsJoinedByString:@", "]];
    return [parts componentsJoinedByString:@" · "];
}

- (NSString *)formatLabel {
    NSString *c = [[self.codec uppercaseString] stringByReplacingOccurrencesOfString:@"AAC+" withString:@"AAC"];
    if (!c.length && self.bitrate <= 0) return nil;
    NSMutableArray *parts = [NSMutableArray array];
    if (c.length) [parts addObject:c];
    if (self.bitrate > 0) [parts addObject:[NSString stringWithFormat:@"%ld", (long)self.bitrate]];
    return [parts componentsJoinedByString:@" "];
}

- (GMTrack *)asTrackWithArtwork:(NSData *)artwork {
    GMTrack *t = [[GMTrack alloc] init];
    t.trackId = [[GMRadioStation trackPrefix] stringByAppendingString:self.stationId];
    t.url = self.streamURL;
    t.title = self.name;
    NSString *sub = self.subtitle;
    t.artist = sub.length ? sub : @"Radio";
    t.album = self.formatLabel ?: @"Radio";
    t.duration = 0;
    t.artworkData = artwork;
    t.dateAdded = [NSDate date];
    return t;
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"name"] = self.name ?: @"";
    d[@"streamURL"] = self.streamURL.absoluteString ?: @"";
    if (self.homepage) d[@"homepage"] = self.homepage.absoluteString;
    if (self.favicon)  d[@"favicon"]  = self.favicon.absoluteString;
    d[@"country"] = self.country ?: @"";
    d[@"state"]   = self.state ?: @"";
    d[@"tags"]    = self.tags ?: @"";
    d[@"codec"]   = self.codec ?: @"";
    d[@"bitrate"] = @(self.bitrate);
    if (self.serverID)    d[@"serverID"]    = self.serverID;
    if (self.browserUUID) d[@"browserUUID"] = self.browserUUID;
    return d;
}

+ (instancetype)fromDictionary:(NSDictionary *)d {
    if (![d isKindOfClass:[NSDictionary class]]) return nil;
    NSString *s = d[@"streamURL"];
    NSURL *url = s.length ? [NSURL URLWithString:s] : nil;
    if (!url) return nil;
    GMRadioStation *st = [[GMRadioStation alloc] init];
    st.name = d[@"name"] ?: @"Station";
    st.streamURL = url;
    if ([d[@"homepage"] length]) st.homepage = [NSURL URLWithString:d[@"homepage"]];
    if ([d[@"favicon"] length])  st.favicon  = [NSURL URLWithString:d[@"favicon"]];
    st.country = d[@"country"]; st.state = d[@"state"]; st.tags = d[@"tags"];
    st.codec = d[@"codec"]; st.bitrate = [d[@"bitrate"] integerValue];
    st.serverID = d[@"serverID"]; st.browserUUID = d[@"browserUUID"];
    return st;
}

@end
