#import "GMPlaylistStore.h"
#import "GMSubsonicClient.h"
#import "GMTrack.h"

NSString *const GMPlaylistsDidChange = @"GMPlaylistsDidChange";
static NSString *const kLikedKey = @"gm.liked.keys";

@interface GMPlaylistStore ()
@property (nonatomic, strong) NSArray<NSDictionary *> *playlists;
@property (nonatomic, strong) NSMutableSet<NSString *> *likedKeys;
@end

@implementation GMPlaylistStore

- (instancetype)init {
    if ((self = [super init])) {
        _playlists = @[];
        NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:kLikedKey];
        _likedKeys = saved ? [NSMutableSet setWithArray:saved] : [NSMutableSet set];
    }
    return self;
}

- (void)reloadWithClient:(GMSubsonicClient *)client {
    if (!client) return;
    __weak typeof(self) ws = self;
    [client playlists:^(NSDictionary *sr, NSError *error) {
        if (error) return;
        id list = sr[@"playlists"][@"playlist"];
        NSMutableArray *out = [NSMutableArray array];
        if ([list isKindOfClass:[NSArray class]]) {
            for (NSDictionary *p in list) {
                if (![p isKindOfClass:[NSDictionary class]]) continue;
                [out addObject:@{ @"id": p[@"id"] ?: @"",
                                  @"name": p[@"name"] ?: @"Playlist",
                                  @"count": p[@"songCount"] ?: @0 }];
            }
        }
        ws.playlists = out;
        [[NSNotificationCenter defaultCenter] postNotificationName:GMPlaylistsDidChange object:ws];
    }];
}

- (void)songsForPlaylist:(NSString *)playlistId
                  client:(GMSubsonicClient *)client
                    done:(void (^)(NSArray<GMTrack *> *))done {
    if (!client) { if (done) done(@[]); return; }
    [client playlist:playlistId done:^(NSDictionary *sr, NSError *error) {
        if (error) { if (done) done(@[]); return; }
        if (done) done([GMTrack fromSubsonicArray:sr[@"playlist"][@"entry"]]);
    }];
}

- (BOOL)isLiked:(GMTrack *)track { return track ? [self.likedKeys containsObject:track.contentKey] : NO; }

- (void)setLiked:(BOOL)liked forTrack:(GMTrack *)track {
    if (!track) return;
    if (liked) [self.likedKeys addObject:track.contentKey];
    else [self.likedKeys removeObject:track.contentKey];
    [[NSUserDefaults standardUserDefaults] setObject:self.likedKeys.allObjects forKey:kLikedKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:GMPlaylistsDidChange object:self];
}

@end
