#import <Foundation/Foundation.h>
@class GMTrack;

// One timed lyric line. text == "" marks an instrumental gap.
@interface GMLyricLine : NSObject
@property (nonatomic, assign) NSTimeInterval time;   // seconds, 0-based
@property (nonatomic, copy)   NSString *text;
@end

// synced non-nil => karaoke; else plain non-nil => scroll text; else no lyrics.
typedef void (^GMLyricsBlock)(NSArray<GMLyricLine *> *synced, NSString *plain);

// Resolves lyrics for a track: server (getLyricsBySongId) → LRCLIB (lrclib.net,
// free + keyless) → the lyrics embedded in the song's own tags. Results, misses
// included, are cached so the network is hit at most once per track. Ported from
// glass-music's LyricsLoader.
@interface GMLyricsService : NSObject
+ (void)resolveForTrack:(GMTrack *)track done:(GMLyricsBlock)done;
+ (NSArray<GMLyricLine *> *)parse:(NSString *)lrc;   // exposed for the active-line search
@end
