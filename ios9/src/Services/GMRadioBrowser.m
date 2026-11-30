#import "GMRadioBrowser.h"
#import "GMRadioStation.h"

static NSString *const kAgent = @"glass-music/1.0 (iOS 9 music player)";
static NSString *sServer;   // a mirror, chosen once per launch

@implementation GMRadioBrowser

+ (NSArray<NSString *> *)genres {
    return @[@"oldies", @"classic hits", @"classic rock", @"classic country", @"country",
             @"60s", @"70s", @"80s", @"90s", @"jazz", @"blues", @"soul", @"classical",
             @"rock", @"pop", @"hip hop", @"r&b", @"reggae", @"lofi", @"ambient",
             @"chillout", @"electronic", @"latin", @"bollywood", @"news", @"talk"];
}

+ (NSMutableURLRequest *)request:(NSString *)urlString {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlString]];
    [r setValue:kAgent forHTTPHeaderField:@"User-Agent"];
    r.timeoutInterval = 15;
    return r;
}

// Resolve a mirror once, then hand it to the block (may be a background thread).
+ (void)withBase:(void (^)(NSString *base))block {
    if (sServer) { block(sServer); return; }
    NSURLSessionDataTask *task = [[NSURLSession sharedSession]
        dataTaskWithRequest:[self request:@"https://all.api.radio-browser.info/json/servers"]
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        NSString *picked = @"de1.api.radio-browser.info";
        id list = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        if ([list isKindOfClass:[NSArray class]] && [list count]) {
            NSDictionary *any = list[arc4random_uniform((uint32_t)[list count])];
            if ([any[@"name"] length]) picked = any[@"name"];
        }
        sServer = picked;
        block(picked);
    }];
    [task resume];
}

+ (void)get:(NSString *)path query:(NSArray *)query done:(void (^)(id json))done {
    [self withBase:^(NSString *base) {
        NSURLComponents *c = [NSURLComponents componentsWithString:
            [NSString stringWithFormat:@"https://%@%@", base, path]];
        c.queryItems = query;
        NSString *urlString = c.URL.absoluteString;
        if (!urlString) { dispatch_async(dispatch_get_main_queue(), ^{ done(nil); }); return; }
        NSURLSessionDataTask *task = [[NSURLSession sharedSession]
            dataTaskWithRequest:[self request:urlString]
            completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
            id json = (!error && data) ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{ done(json); });
        }];
        [task resume];
    }];
}

+ (GMRadioStation *)stationFromDTO:(NSDictionary *)d {
    if (![d isKindOfClass:[NSDictionary class]]) return nil;
    NSString *s = [d[@"url_resolved"] length] ? d[@"url_resolved"] : d[@"url"];
    NSURL *stream = s.length ? [NSURL URLWithString:s] : nil;
    if (!stream) return nil;
    GMRadioStation *st = [[GMRadioStation alloc] init];
    st.name = [(d[@"name"] ?: @"Station") stringByTrimmingCharactersInSet:
               [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    st.streamURL = stream;
    if ([d[@"homepage"] length]) st.homepage = [NSURL URLWithString:d[@"homepage"]];
    if ([d[@"favicon"] length])  st.favicon  = [NSURL URLWithString:d[@"favicon"]];
    st.country = d[@"country"] ?: @"";
    st.state   = d[@"state"] ?: @"";
    st.tags    = d[@"tags"] ?: @"";
    st.codec   = d[@"codec"] ?: @"";
    st.bitrate = [d[@"bitrate"] integerValue];
    st.browserUUID = d[@"stationuuid"];
    return st;
}

+ (NSArray<GMRadioStation *> *)parseStations:(id)json {
    if (![json isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *d in json) {
        GMRadioStation *st = [self stationFromDTO:d];
        if (st) [out addObject:st];
    }
    return out;
}

+ (void)stationsWithName:(NSString *)name countryCode:(NSString *)countryCode
                     tag:(NSString *)tag offset:(NSInteger)offset
                    done:(void (^)(NSArray<GMRadioStation *> *))done {
    NSMutableArray *q = [@[
        [NSURLQueryItem queryItemWithName:@"hidebroken" value:@"true"],
        [NSURLQueryItem queryItemWithName:@"order" value:@"clickcount"],
        [NSURLQueryItem queryItemWithName:@"reverse" value:@"true"],
        [NSURLQueryItem queryItemWithName:@"offset" value:[NSString stringWithFormat:@"%ld", (long)offset]],
        [NSURLQueryItem queryItemWithName:@"limit" value:@"60"],
    ] mutableCopy];
    if (name.length)        [q addObject:[NSURLQueryItem queryItemWithName:@"name" value:name]];
    if (countryCode.length) [q addObject:[NSURLQueryItem queryItemWithName:@"countrycode" value:countryCode]];
    if (tag.length)         [q addObject:[NSURLQueryItem queryItemWithName:@"tag" value:tag]];
    [self get:@"/json/stations/search" query:q done:^(id json) { if (done) done([self parseStations:json]); }];
}

+ (void)countries:(void (^)(NSArray<NSDictionary *> *))done {
    [self get:@"/json/countries" query:@[
        [NSURLQueryItem queryItemWithName:@"hidebroken" value:@"true"],
        [NSURLQueryItem queryItemWithName:@"order" value:@"stationcount"],
        [NSURLQueryItem queryItemWithName:@"reverse" value:@"true"],
    ] done:^(id json) {
        NSMutableArray *out = [NSMutableArray array];
        if ([json isKindOfClass:[NSArray class]]) {
            for (NSDictionary *d in json) {
                NSInteger count = [d[@"stationcount"] integerValue];
                NSString *code = d[@"iso_3166_1"];
                if (count > 0 && code.length) {
                    [out addObject:@{@"name": d[@"name"] ?: code, @"code": code, @"count": @(count)}];
                }
            }
        }
        if (done) done(out);
    }];
}

+ (void)stationByURL:(NSURL *)url done:(void (^)(GMRadioStation *))done {
    [self get:@"/json/stations/byurl" query:@[
        [NSURLQueryItem queryItemWithName:@"url" value:url.absoluteString ?: @""]
    ] done:^(id json) {
        NSArray *list = [self parseStations:json];
        if (done) done(list.firstObject);
    }];
}

+ (void)reportClick:(NSString *)uuid {
    if (!uuid.length) return;
    [self withBase:^(NSString *base) {
        NSString *u = [NSString stringWithFormat:@"https://%@/json/url/%@", base, uuid];
        [[[NSURLSession sharedSession] dataTaskWithRequest:[self request:u]
            completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {}] resume];
    }];
}

@end
