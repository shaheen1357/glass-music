#import <Foundation/Foundation.h>
@class GMSubsonicClient, GMTrack;

extern NSString *const GMLibraryDidChange;   // posted when tracks/albums/artists reload

// Holds the song catalog pulled from the server (and derived album/artist groupings).
@interface GMLibraryStore : NSObject

@property (nonatomic, strong, readonly) NSArray<GMTrack *> *tracks;
@property (nonatomic, readonly) BOOL isLoading;
@property (nonatomic, copy, readonly) NSString *lastError;

- (void)reloadWithClient:(GMSubsonicClient *)client;
- (GMTrack *)trackForId:(NSString *)trackId;

// Derived views (built from tracks). Albums/artists are arrays of NSDictionary
// { "name", "artist", "tracks" } kept simple for the list screens.
- (NSArray<NSDictionary *> *)albums;
- (NSArray<NSDictionary *> *)artists;

@end
