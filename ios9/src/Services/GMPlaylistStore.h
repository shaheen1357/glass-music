#import <Foundation/Foundation.h>
@class GMSubsonicClient, GMTrack;

extern NSString *const GMPlaylistsDidChange;

// Server playlists. Each entry is { "id", "name", "count" }; a playlist's songs
// are fetched on demand. (Durable offline-merge of edits is a later refinement.)
@interface GMPlaylistStore : NSObject

@property (nonatomic, strong, readonly) NSArray<NSDictionary *> *playlists;

- (void)reloadWithClient:(GMSubsonicClient *)client;
- (void)songsForPlaylist:(NSString *)playlistId
                  client:(GMSubsonicClient *)client
                    done:(void (^)(NSArray<GMTrack *> *tracks))done;

// Liked = a local set of content keys, persisted. Feeds smart shuffle.
- (BOOL)isLiked:(GMTrack *)track;
- (void)setLiked:(BOOL)liked forTrack:(GMTrack *)track;

@end
