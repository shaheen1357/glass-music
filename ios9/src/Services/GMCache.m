#import "GMCache.h"
#import "GMTrack.h"
#import "GMSubsonicID.h"
#import "GMSubsonicClient.h"

NSString *const GMDownloadsChanged = @"GMDownloadsChanged";

@implementation GMCache {
    NSMutableDictionary<NSString *, NSDictionary *> *_index;   // trackId -> track dict
    NSMutableSet<NSString *> *_downloading;
}

+ (instancetype)shared {
    static GMCache *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[GMCache alloc] init]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _downloading = [NSMutableSet set];
        [[NSFileManager defaultManager] createDirectoryAtPath:[self dir]
            withIntermediateDirectories:YES attributes:nil error:nil];
        NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:[self indexPath]];
        _index = saved ? [saved mutableCopy] : [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSString *)dir {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:@"downloads"];
}
- (NSString *)indexPath { return [[self dir] stringByAppendingPathComponent:@"index.plist"]; }

- (NSString *)fileNameFor:(GMTrack *)track {
    NSString *base = [GMSubsonicID serverIDFor:track.trackId] ?: track.trackId;
    NSMutableString *safe = [NSMutableString string];
    for (NSUInteger i = 0; i < base.length; i++) {
        unichar c = [base characterAtIndex:i];
        [safe appendFormat:@"%c", (isalnum(c) ? (char)c : '_')];
    }
    return [safe stringByAppendingString:@".mp3"];
}
- (NSString *)filePathFor:(GMTrack *)track { return [[self dir] stringByAppendingPathComponent:[self fileNameFor:track]]; }

- (BOOL)isDownloaded:(GMTrack *)track {
    return track && _index[track.trackId] &&
        [[NSFileManager defaultManager] fileExistsAtPath:[self filePathFor:track]];
}
- (BOOL)isDownloading:(GMTrack *)track { return track && [_downloading containsObject:track.trackId]; }

- (NSURL *)localURLForTrack:(GMTrack *)track {
    return [self isDownloaded:track] ? [NSURL fileURLWithPath:[self filePathFor:track]] : nil;
}

- (void)downloadTrack:(GMTrack *)track client:(GMSubsonicClient *)client {
    if (!track || !client || [self isDownloaded:track] || [self isDownloading:track]) return;
    NSString *serverId = [GMSubsonicID serverIDFor:track.trackId];
    if (!serverId) return;
    NSURL *url = [client streamURLForId:serverId maxBitRate:320 format:@"mp3"];
    if (!url) return;

    [_downloading addObject:track.trackId];
    [self notify];
    NSString *dest = [self filePathFor:track];
    __weak typeof(self) ws = self;
    NSURLSessionDownloadTask *task = [[NSURLSession sharedSession] downloadTaskWithURL:url
        completionHandler:^(NSURL *location, NSURLResponse *resp, NSError *error) {
        BOOL ok = NO;
        if (location && !error) {
            [[NSFileManager defaultManager] removeItemAtPath:dest error:nil];
            ok = [[NSFileManager defaultManager] moveItemAtURL:location
                    toURL:[NSURL fileURLWithPath:dest] error:nil];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(ws) ss = ws; if (!ss) return;
            [ss->_downloading removeObject:track.trackId];
            if (ok) { ss->_index[track.trackId] = [track dictionaryRepresentation]; [ss save]; }
            [ss notify];
        });
    }];
    [task resume];
}

- (void)removeDownload:(GMTrack *)track {
    if (!track) return;
    [[NSFileManager defaultManager] removeItemAtPath:[self filePathFor:track] error:nil];
    [_index removeObjectForKey:track.trackId];
    [self save]; [self notify];
}

- (void)removeAllDownloads {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *tid in [_index copy]) {
        GMTrack *t = [GMTrack fromDictionary:_index[tid]];
        if (t) [fm removeItemAtPath:[self filePathFor:t] error:nil];
    }
    [_index removeAllObjects];
    [self save]; [self notify];
}

- (long long)totalBytes {
    NSFileManager *fm = [NSFileManager defaultManager];
    long long total = 0;
    for (NSString *tid in _index) {
        GMTrack *t = [GMTrack fromDictionary:_index[tid]];
        if (!t) continue;
        NSDictionary *attrs = [fm attributesOfItemAtPath:[self filePathFor:t] error:nil];
        total += [attrs fileSize];
    }
    return total;
}

- (NSArray<GMTrack *> *)downloadedTracks {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *tid in _index) {
        GMTrack *t = [GMTrack fromDictionary:_index[tid]];
        if (t && [[NSFileManager defaultManager] fileExistsAtPath:[self filePathFor:t]]) {
            t.url = [NSURL fileURLWithPath:[self filePathFor:t]];
            [out addObject:t];
        }
    }
    return [out sortedArrayUsingComparator:^NSComparisonResult(GMTrack *a, GMTrack *b) {
        return [a.title caseInsensitiveCompare:b.title];
    }];
}

- (void)save { [_index writeToFile:[self indexPath] atomically:YES]; }
- (void)notify { [[NSNotificationCenter defaultCenter] postNotificationName:GMDownloadsChanged object:self]; }

@end
