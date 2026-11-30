#import <Foundation/Foundation.h>
@class GMTrack, GMSubsonicClient;

extern NSString *const GMPlayerDidChange;   // state/track/progress changed

typedef NS_ENUM(NSInteger, GMRepeatMode) { GMRepeatOff, GMRepeatAll, GMRepeatOne };

// Streaming player over the Subsonic stream endpoint. Queue, shuffle, repeat,
// lock-screen controls. (Gapless/crossfade/EQ are a later refinement.)
@interface GMPlayer : NSObject

@property (nonatomic, strong) GMSubsonicClient *client;
@property (nonatomic, assign) NSInteger streamKbps;         // default 320

@property (nonatomic, readonly) GMTrack *currentTrack;
@property (nonatomic, readonly) BOOL isPlaying;
@property (nonatomic, readonly) NSArray<GMTrack *> *queue;
@property (nonatomic, assign)   BOOL shuffled;
@property (nonatomic, assign)   GMRepeatMode repeatMode;
@property (nonatomic, readonly) NSTimeInterval currentTime;
@property (nonatomic, readonly) NSTimeInterval duration;

- (void)playTracks:(NSArray<GMTrack *> *)tracks startAt:(NSInteger)index;
- (void)togglePlayPause;
- (void)next;
- (void)previous;
- (void)seekTo:(NSTimeInterval)seconds;
- (void)toggleShuffle;
- (void)cycleRepeat;

@end
