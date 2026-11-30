#import "GMSmartShuffle.h"
#import "GMTrack.h"
#import "GMApp.h"
#import "GMPlaylistStore.h"
#import "GMPlayStats.h"

@implementation GMSmartShuffle

+ (NSArray<GMTrack *> *)order:(NSArray<GMTrack *> *)tracks {
    if (tracks.count <= 2) return tracks;
    GMPlayStats *stats = [GMPlayStats shared];
    GMPlaylistStore *likes = [GMApp shared].playlists;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];

    // Weighted random key per track (Efraimidis–Spirakis): key = u^(1/w).
    NSMutableArray *keyed = [NSMutableArray arrayWithCapacity:tracks.count];
    for (GMTrack *t in tracks) {
        double w = 1.0;
        if ([likes isLiked:t]) w += 1.0;
        NSInteger plays = [stats playCountFor:t.trackId];
        w += MIN(plays, 10) * 0.08;
        if (plays == 0) w *= 1.3;
        NSDate *last = [stats lastPlayedFor:t.trackId];
        if (last && (now - last.timeIntervalSince1970) < 24 * 3600) w *= 0.25;
        double u = (arc4random() / (double)0xFFFFFFFF);
        if (u <= 0) u = 1e-9;
        [keyed addObject:@{@"t": t, @"k": @(pow(u, 1.0 / w))}];
    }
    [keyed sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double ka = [a[@"k"] doubleValue], kb = [b[@"k"] doubleValue];
        return ka > kb ? NSOrderedAscending : (ka < kb ? NSOrderedDescending : NSOrderedSame);
    }];
    NSMutableArray<GMTrack *> *remaining = [NSMutableArray array];
    for (NSDictionary *d in keyed) [remaining addObject:d[@"t"]];

    // Spread: take the best-ranked song that doesn't repeat the last artist (2) or album.
    NSMutableArray<GMTrack *> *out = [NSMutableArray arrayWithCapacity:remaining.count];
    while (remaining.count) {
        NSMutableSet *recentArtists = [NSMutableSet set];
        for (GMTrack *t in [out subarrayWithRange:NSMakeRange(MAX(0, (NSInteger)out.count - 2), MIN(2, out.count))])
            [recentArtists addObject:[t.artist lowercaseString]];
        NSString *lastAlbum = [out.lastObject.album lowercaseString];
        NSUInteger pick = 0, scan = 0;
        for (NSUInteger i = 0; i < MIN(40u, remaining.count); i++) {
            GMTrack *c = remaining[i];
            if (![recentArtists containsObject:[c.artist lowercaseString]] &&
                ![[c.album lowercaseString] isEqualToString:lastAlbum]) { pick = i; break; }
            scan = i;
        }
        (void)scan;
        [out addObject:remaining[pick]];
        [remaining removeObjectAtIndex:pick];
    }
    return out;
}

@end
