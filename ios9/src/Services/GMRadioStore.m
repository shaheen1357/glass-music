#import "GMRadioStore.h"
#import "GMRadioStation.h"
#import "GMRadioBrowser.h"
#import "GMApp.h"
#import "GMSubsonicClient.h"

NSString *const GMRadioStationsChanged = @"GMRadioStationsChanged";

@implementation GMRadioStore {
    NSMutableArray<GMRadioStation *> *_saved;
    NSMutableDictionary<NSString *, GMRadioStation *> *_details;   // stationId -> directory info
    NSString *_lastError;
}

+ (instancetype)shared {
    static GMRadioStore *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[GMRadioStore alloc] init]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _saved = [NSMutableArray array];
        _details = [NSMutableDictionary dictionary];
        [self load];
    }
    return self;
}

- (NSArray<GMRadioStation *> *)saved { return _saved; }
- (NSString *)lastError { return _lastError; }

- (BOOL)isSaved:(GMRadioStation *)s {
    for (GMRadioStation *x in _saved) if ([x.stationId isEqualToString:s.stationId]) return YES;
    return NO;
}

#pragma mark - Server

- (void)refresh {
    GMSubsonicClient *client = [GMApp shared].client;
    if (!client) return;
    [client radioStations:^(NSDictionary *sr, NSError *e) {
        if (e) { _lastError = @"Couldn't load your stations from the server."; [self changed]; return; }
        id raw = sr[@"internetRadioStations"][@"internetRadioStation"];
        NSArray *list = [raw isKindOfClass:[NSArray class]] ? raw : (raw ? @[raw] : @[]);
        NSMutableArray *next = [NSMutableArray array];
        for (NSDictionary *r in list) {
            NSString *s = r[@"streamUrl"];
            NSURL *url = s.length ? [NSURL URLWithString:s] : nil;
            if (!url) continue;
            GMRadioStation *st = _details[url.absoluteString];
            if (!st) { st = [[GMRadioStation alloc] init]; st.streamURL = url; }
            st.name = r[@"name"] ?: st.name ?: @"Station";
            if ([r[@"homePageUrl"] length]) st.homepage = [NSURL URLWithString:r[@"homePageUrl"]];
            st.serverID = r[@"id"];
            [next addObject:st];
        }
        _saved = next; _lastError = nil;
        [self persist];
        [self changed];
        [self fillDetails];
    }];
}

// Stations saved elsewhere arrive with only name + address: look each up once in the
// directory for logo/place/genre/format. Ones it doesn't know keep the plain glyph.
- (void)fillDetails {
    for (GMRadioStation *s in [_saved copy]) {
        if (_details[s.stationId]) continue;
        [GMRadioBrowser stationByURL:s.streamURL done:^(GMRadioStation *found) {
            if (!found) { _details[s.stationId] = s; [self persist]; return; }  // asked; don't repeat
            found.name = s.name; found.streamURL = s.streamURL; found.serverID = s.serverID;
            if (!found.homepage) found.homepage = s.homepage;
            _details[s.stationId] = found;
            NSUInteger i = [_saved indexOfObjectPassingTest:^BOOL(GMRadioStation *x, NSUInteger idx, BOOL *stop) {
                return [x.stationId isEqualToString:found.stationId];
            }];
            if (i != NSNotFound) _saved[i] = found;
            [self persist];
            [self changed];
        }];
    }
}

- (void)save:(GMRadioStation *)station {
    GMSubsonicClient *client = [GMApp shared].client;
    if (!client || [self isSaved:station]) return;
    _details[station.stationId] = station;
    [client createRadioStation:station.name streamURL:station.streamURL.absoluteString
                      homepage:station.homepage.absoluteString done:^(NSError *e) {
        if (e) { _lastError = @"Couldn't save the station to the server."; [self changed]; }
        else [self refresh];
    }];
}

- (void)remove:(GMRadioStation *)station {
    GMSubsonicClient *client = [GMApp shared].client;
    NSString *serverID = station.serverID;
    if (!serverID) {
        for (GMRadioStation *x in _saved)
            if ([x.stationId isEqualToString:station.stationId]) { serverID = x.serverID; break; }
    }
    if (!client || !serverID) return;
    [client deleteRadioStation:serverID done:^(NSError *e) {
        if (e) { _lastError = @"Couldn't remove the station from the server."; [self changed]; }
        else [self refresh];
    }];
}

- (void)addName:(NSString *)name streamURL:(NSURL *)streamURL {
    if (!streamURL) return;
    GMRadioStation *s = [[GMRadioStation alloc] init];
    s.name = name.length ? name : @"Station";
    s.streamURL = streamURL;
    [self save:s];
}

#pragma mark - Persistence (Documents/radio-*.plist)

- (NSString *)pathFor:(NSString *)name {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:name];
}

- (void)load {
    NSArray *savedRaw = [NSArray arrayWithContentsOfFile:[self pathFor:@"radio-saved.plist"]];
    for (NSDictionary *d in savedRaw) {
        GMRadioStation *s = [GMRadioStation fromDictionary:d];
        if (s) [_saved addObject:s];
    }
    NSDictionary *detailsRaw = [NSDictionary dictionaryWithContentsOfFile:[self pathFor:@"radio-details.plist"]];
    for (NSString *k in detailsRaw) {
        GMRadioStation *s = [GMRadioStation fromDictionary:detailsRaw[k]];
        if (s) _details[k] = s;
    }
}

- (void)persist {
    NSMutableArray *savedRaw = [NSMutableArray array];
    for (GMRadioStation *s in _saved) [savedRaw addObject:[s dictionaryRepresentation]];
    [savedRaw writeToFile:[self pathFor:@"radio-saved.plist"] atomically:YES];
    NSMutableDictionary *detailsRaw = [NSMutableDictionary dictionary];
    for (NSString *k in _details) detailsRaw[k] = [_details[k] dictionaryRepresentation];
    [detailsRaw writeToFile:[self pathFor:@"radio-details.plist"] atomically:YES];
}

- (void)changed {
    [[NSNotificationCenter defaultCenter] postNotificationName:GMRadioStationsChanged object:self];
}

@end
