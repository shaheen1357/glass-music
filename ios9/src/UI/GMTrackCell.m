#import "GMTrackCell.h"
#import "GMTrack.h"
#import "GMSubsonicID.h"
#import "GMApp.h"
#import "GMSubsonicClient.h"

static NSCache *GMArtCache(void) {
    static NSCache *c; static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [[NSCache alloc] init]; c.countLimit = 300; });
    return c;
}

@implementation GMTrackCell {
    NSString *_artKey;   // guards against reuse putting the wrong image in
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:rid])) {
        self.textLabel.font = [UIFont systemFontOfSize:16];
        self.detailTextLabel.font = [UIFont systemFontOfSize:13];
        self.detailTextLabel.textColor = [UIColor grayColor];
        self.imageView.backgroundColor = [UIColor colorWithWhite:0.92 alpha:1];
        self.imageView.clipsToBounds = YES;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat s = self.contentView.bounds.size.height - 12;
    self.imageView.frame = CGRectMake(12, 6, s, s);
    CGFloat x = CGRectGetMaxX(self.imageView.frame) + 12;
    CGRect tf = self.textLabel.frame;   tf.origin.x = x; tf.size.width = self.contentView.bounds.size.width - x - 12; self.textLabel.frame = tf;
    CGRect df = self.detailTextLabel.frame; df.origin.x = x; df.size.width = tf.size.width; self.detailTextLabel.frame = df;
}

- (void)configureWithTrack:(GMTrack *)track {
    self.textLabel.text = track.title;
    self.detailTextLabel.text = track.artist;

    NSString *key = track.coverArtId ?: track.trackId;
    _artKey = key;
    self.imageView.image = nil;

    UIImage *cached = [GMArtCache() objectForKey:key];
    if (cached) { self.imageView.image = cached; return; }

    GMSubsonicClient *client = [GMApp shared].client;
    if (!client || !track.isRemote) return;
    NSString *serverId = track.coverArtId ?: [GMSubsonicID serverIDFor:track.trackId];
    __weak typeof(self) ws = self;
    [client coverArtForId:serverId size:80 done:^(NSData *data, NSError *error) {
        if (!data) return;
        UIImage *img = [UIImage imageWithData:data];
        if (!img) return;
        [GMArtCache() setObject:img forKey:key];
        __strong typeof(ws) sself = ws;
        if (sself && [sself->_artKey isEqualToString:key]) { sself.imageView.image = img; [sself setNeedsLayout]; }
    }];
}

@end
