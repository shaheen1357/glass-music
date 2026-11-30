#import <Foundation/Foundation.h>
@class GMTrack, GMSubsonicClient;

extern NSString *const GMDownloadsChanged;

// Offline downloads. Keeps a file per track (at stream quality, mp3) plus an index
// that survives relaunch, so downloaded songs list and play with no network.
@interface GMCache : NSObject

+ (instancetype)shared;

- (BOOL)isDownloaded:(GMTrack *)track;
- (BOOL)isDownloading:(GMTrack *)track;
- (NSURL *)localURLForTrack:(GMTrack *)track;    // file URL if downloaded, else nil
- (void)downloadTrack:(GMTrack *)track client:(GMSubsonicClient *)client;
- (void)removeDownload:(GMTrack *)track;
- (void)removeAllDownloads;
- (NSArray<GMTrack *> *)downloadedTracks;        // reconstructed from the index
- (long long)totalBytes;                         // size of all downloaded files

@end
