#import "GMLibraryStore.h"
#import "GMSubsonicClient.h"
#import "GMTrack.h"

NSString *const GMLibraryDidChange = @"GMLibraryDidChange";

@interface GMLibraryStore ()
@property (nonatomic, strong) NSArray<GMTrack *> *tracks;
@property (nonatomic, strong) NSMutableDictionary<NSString *, GMTrack *> *byId;
@property (nonatomic, assign) BOOL isLoading;
@property (nonatomic, copy)   NSString *lastError;
@end

@implementation GMLibraryStore

- (instancetype)init {
    if ((self = [super init])) { _tracks = @[]; _byId = [NSMutableDictionary dictionary]; }
    return self;
}

- (void)reloadWithClient:(GMSubsonicClient *)client {
    if (!client || self.isLoading) return;
    self.isLoading = YES; self.lastError = nil;
    __weak typeof(self) ws = self;
    [client allSongs:^(NSArray<GMTrack *> *tracks, NSError *error) {
        ws.isLoading = NO;
        if (error) { ws.lastError = error.localizedDescription; }
        else {
            // Sort by artist, then album, then disc/track — a stable library order.
            NSArray *sorted = [tracks sortedArrayUsingComparator:^NSComparisonResult(GMTrack *a, GMTrack *b) {
                NSComparisonResult r = [a.artist caseInsensitiveCompare:b.artist];
                if (r != NSOrderedSame) return r;
                r = [a.album caseInsensitiveCompare:b.album];
                if (r != NSOrderedSame) return r;
                if (a.discNumber != b.discNumber) return a.discNumber < b.discNumber ? NSOrderedAscending : NSOrderedDescending;
                if (a.trackNumber != b.trackNumber) return a.trackNumber < b.trackNumber ? NSOrderedAscending : NSOrderedDescending;
                return [a.title caseInsensitiveCompare:b.title];
            }];
            ws.tracks = sorted;
            [ws.byId removeAllObjects];
            for (GMTrack *t in sorted) ws.byId[t.trackId] = t;
        }
        [[NSNotificationCenter defaultCenter] postNotificationName:GMLibraryDidChange object:ws];
    }];
}

- (GMTrack *)trackForId:(NSString *)trackId { return trackId ? self.byId[trackId] : nil; }

- (NSArray<NSDictionary *> *)albums {
    NSMutableDictionary *map = [NSMutableDictionary dictionary]; // key -> mutable {name,artist,tracks}
    for (GMTrack *t in self.tracks) {
        NSString *key = [NSString stringWithFormat:@"%@\1%@", t.albumArtist ?: t.artist, t.album];
        NSMutableDictionary *a = map[key];
        if (!a) {
            a = [@{@"name": t.album, @"artist": (t.albumArtist ?: t.artist), @"tracks": [NSMutableArray array]} mutableCopy];
            map[key] = a;
        }
        [a[@"tracks"] addObject:t];
    }
    return [[map allValues] sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"name"] caseInsensitiveCompare:b[@"name"]];
    }];
}

- (NSArray<NSDictionary *> *)artists {
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    for (GMTrack *t in self.tracks) {
        NSString *name = t.artist;
        NSMutableDictionary *a = map[name];
        if (!a) { a = [@{@"name": name, @"tracks": [NSMutableArray array]} mutableCopy]; map[name] = a; }
        [a[@"tracks"] addObject:t];
    }
    return [[map allValues] sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"name"] caseInsensitiveCompare:b[@"name"]];
    }];
}

@end
