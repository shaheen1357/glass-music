#import <Foundation/Foundation.h>

// Recent Searches: free-text queries and tapped songs, newest first, capped and
// persisted. Insert-or-move-to-front (Spotify semantics). Each item is a dict
// { "type": "query"|"track", "value": <text or trackId> }. Ported from
// glass-music's RecentSearchStore (ids only; the library renders the rest).
@interface GMRecentSearchStore : NSObject
+ (instancetype)shared;
- (NSArray<NSDictionary *> *)items;
- (void)addQuery:(NSString *)query;
- (void)addTrackId:(NSString *)trackId;
- (void)removeItem:(NSDictionary *)item;
- (void)clear;
@end
