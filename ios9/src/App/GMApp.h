#import <Foundation/Foundation.h>
@class GMSubsonicClient, GMLibraryStore, GMPlayer, GMPlaylistStore;

extern NSString *const GMServerConfigChanged;

// The one hub: owns the Subsonic client, the library store, the player and the
// playlist store, and remembers the server across launches.
@interface GMApp : NSObject

+ (instancetype)shared;

@property (nonatomic, strong, readonly) GMLibraryStore *library;
@property (nonatomic, strong, readonly) GMPlayer *player;
@property (nonatomic, strong, readonly) GMPlaylistStore *playlists;
@property (nonatomic, strong, readonly) GMSubsonicClient *client;  // nil until configured

@property (nonatomic, readonly) BOOL isConfigured;
@property (nonatomic, copy, readonly) NSString *serverURLString;
@property (nonatomic, copy, readonly) NSString *username;

// Load persisted config and, if present, build the client and reload the library.
- (void)start;
// Save a new server, rebuild the client, reload. Pass empty password to keep the old one.
- (void)configureServer:(NSString *)urlString username:(NSString *)username password:(NSString *)password;
- (void)reloadLibrary;
- (void)signOut;   // forget the server, stop playback, drop the client

@end
