#import "GMApp.h"
#import "GMSubsonicClient.h"
#import "GMLibraryStore.h"
#import "GMPlaylistStore.h"
#import "GMPlayer.h"

NSString *const GMServerConfigChanged = @"GMServerConfigChanged";

static NSString *const kURL  = @"gm.server.url";
static NSString *const kUser = @"gm.server.user";
static NSString *const kPass = @"gm.server.pass";

@interface GMApp ()
@property (nonatomic, strong) GMLibraryStore *library;
@property (nonatomic, strong) GMPlayer *player;
@property (nonatomic, strong) GMPlaylistStore *playlists;
@property (nonatomic, strong) GMSubsonicClient *client;
@end

@implementation GMApp

+ (instancetype)shared {
    static GMApp *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[GMApp alloc] init]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _library = [[GMLibraryStore alloc] init];
        _playlists = [[GMPlaylistStore alloc] init];
        _player = [[GMPlayer alloc] init];
    }
    return self;
}

- (NSString *)serverURLString { return [[NSUserDefaults standardUserDefaults] stringForKey:kURL]; }
- (NSString *)username { return [[NSUserDefaults standardUserDefaults] stringForKey:kUser]; }
- (NSString *)password { return [[NSUserDefaults standardUserDefaults] stringForKey:kPass]; }
- (BOOL)isConfigured { return self.serverURLString.length && self.username.length; }

- (void)start {
    [self rebuildClient];
    if (self.client) [self reloadLibrary];
}

- (void)rebuildClient {
    NSString *urlStr = self.serverURLString;
    NSURL *url = urlStr.length ? [NSURL URLWithString:urlStr] : nil;
    if (url && self.username.length) {
        self.client = [[GMSubsonicClient alloc] initWithBaseURL:url username:self.username password:(self.password ?: @"")];
        self.player.client = self.client;
    } else {
        self.client = nil; self.player.client = nil;
    }
}

- (void)configureServer:(NSString *)urlString username:(NSString *)username password:(NSString *)password {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:(urlString ?: @"") forKey:kURL];
    [d setObject:(username ?: @"") forKey:kUser];
    if (password.length) [d setObject:password forKey:kPass];   // keep old pass if blank
    [self rebuildClient];
    [[NSNotificationCenter defaultCenter] postNotificationName:GMServerConfigChanged object:self];
    [self reloadLibrary];
}

- (void)reloadLibrary {
    if (!self.client) return;
    [self.library reloadWithClient:self.client];
    [self.playlists reloadWithClient:self.client];
}

- (void)signOut {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d removeObjectForKey:kURL]; [d removeObjectForKey:kUser]; [d removeObjectForKey:kPass];
    [self.player stop];
    [self rebuildClient];   // client now nil
    [[NSNotificationCenter defaultCenter] postNotificationName:GMServerConfigChanged object:self];
}

@end
