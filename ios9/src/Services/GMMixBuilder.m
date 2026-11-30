#import "GMMixBuilder.h"
#import "GMTrack.h"
#import "GMApp.h"
#import "GMPlaylistStore.h"
#import "GMPlayStats.h"

@implementation GMMix
@end

// Deterministic xorshift RNG so a day's mix is stable instead of reshuffling.
typedef struct { uint64_t s; } GMRng;
static uint64_t gm_next(GMRng *r) {
    r->s ^= r->s << 13; r->s ^= r->s >> 7; r->s ^= r->s << 17; return r->s;
}
static void gm_shuffle(NSMutableArray *a, GMRng *r) {
    for (NSUInteger i = a.count; i > 1; i--) {
        NSUInteger j = (NSUInteger)(gm_next(r) % i);
        [a exchangeObjectAtIndex:i - 1 withObjectAtIndex:j];
    }
}

@implementation GMMixBuilder

+ (NSInteger)score:(GMTrack *)t stats:(GMPlayStats *)stats likes:(GMPlaylistStore *)likes {
    return [stats playCountFor:t.trackId] * 2 + ([likes isLiked:t] ? 5 : 0);
}

+ (GMRng)rng {
    GMRng r; r.s = (uint64_t)MAX(0, (NSInteger)([[NSDate date] timeIntervalSince1970] / 86400.0));
    if (r.s == 0) r.s = 0x9E3779B97F4A7C15ULL;
    return r;
}

+ (NSArray<GMMix *> *)mixesFromTracks:(NSArray<GMTrack *> *)all {
    if (all.count < 8) return @[];   // not worth it for a tiny library
    GMPlayStats *stats = [GMPlayStats shared];
    GMPlaylistStore *likes = [GMApp shared].playlists;
    GMRng rng = [self rng];
    NSMutableArray<GMMix *> *out = [NSMutableArray array];

    // Daily Mix — favourites-leaning pool, shuffled stably for the day.
    NSArray *ranked = [all sortedArrayUsingComparator:^NSComparisonResult(GMTrack *a, GMTrack *b) {
        NSInteger sa = [self score:a stats:stats likes:likes], sb = [self score:b stats:stats likes:likes];
        return sa > sb ? NSOrderedAscending : (sa < sb ? NSOrderedDescending : NSOrderedSame);
    }];
    NSMutableArray *daily = [[ranked subarrayWithRange:NSMakeRange(0, MIN(ranked.count, MAX(30u, all.count / 2)))] mutableCopy];
    gm_shuffle(daily, &rng);
    [out addObject:[self mix:@"daily" title:@"Daily Mix" subtitle:@"For you today"
                     tracks:[daily subarrayWithRange:NSMakeRange(0, MIN(30u, daily.count))]]];

    // Favorites Mix — your most-played artists.
    NSMutableDictionary<NSString *, NSNumber *> *byArtist = [NSMutableDictionary dictionary];
    for (GMTrack *t in all) {
        NSString *a = t.artist ?: @"";
        byArtist[a] = @(byArtist[a].integerValue + [stats playCountFor:t.trackId]);
    }
    NSArray *topArtists = [[byArtist keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        return [b compare:a];
    }] subarrayWithRange:NSMakeRange(0, MIN(3u, byArtist.count))];
    NSMutableArray *top = [NSMutableArray array];
    for (NSString *a in topArtists) if (byArtist[a].integerValue > 0) [top addObject:a];
    if (top.count) {
        NSMutableArray *fav = [NSMutableArray array];
        NSSet *set = [NSSet setWithArray:top];
        for (GMTrack *t in all) if ([set containsObject:(t.artist ?: @"")]) [fav addObject:t];
        if (fav.count >= 5) {
            gm_shuffle(fav, &rng);
            [out addObject:[self mix:@"faves" title:@"Favorites Mix"
                            subtitle:[top componentsJoinedByString:@", "]
                              tracks:[fav subarrayWithRange:NSMakeRange(0, MIN(30u, fav.count))]]];
        }
    }

    // Fresh Finds — recently added, not yet played.
    NSMutableArray *unplayed = [NSMutableArray array];
    for (GMTrack *t in all) if ([stats playCountFor:t.trackId] == 0) [unplayed addObject:t];
    [unplayed sortUsingComparator:^NSComparisonResult(GMTrack *a, GMTrack *b) {
        return [b.dateAdded compare:a.dateAdded ?: [NSDate distantPast]];
    }];
    if (unplayed.count >= 5) {
        [out addObject:[self mix:@"fresh" title:@"Fresh Finds" subtitle:@"Recently added, not yet played"
                         tracks:[unplayed subarrayWithRange:NSMakeRange(0, MIN(30u, unplayed.count))]]];
    }
    return out;
}

+ (NSArray<GMTrack *> *)autoplayFrom:(NSArray<GMTrack *> *)all limit:(NSInteger)limit {
    if (!all.count) return @[];
    GMPlayStats *stats = [GMPlayStats shared];
    GMPlaylistStore *likes = [GMApp shared].playlists;
    GMRng rng = [self rng]; rng.s ^= (uint64_t)arc4random();   // not day-stable; a fresh tail each time
    NSArray *ranked = [all sortedArrayUsingComparator:^NSComparisonResult(GMTrack *a, GMTrack *b) {
        NSInteger sa = [self score:a stats:stats likes:likes], sb = [self score:b stats:stats likes:likes];
        return sa > sb ? NSOrderedAscending : (sa < sb ? NSOrderedDescending : NSOrderedSame);
    }];
    NSMutableArray *pool = [[ranked subarrayWithRange:NSMakeRange(0, MIN(ranked.count, MAX(40u, all.count / 2)))] mutableCopy];
    gm_shuffle(pool, &rng);
    return [pool subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)limit, pool.count))];
}

+ (GMMix *)mix:(NSString *)mid title:(NSString *)title subtitle:(NSString *)subtitle tracks:(NSArray *)tracks {
    GMMix *m = [[GMMix alloc] init];
    m.mixId = mid; m.title = title; m.subtitle = subtitle; m.tracks = tracks;
    return m;
}

@end
