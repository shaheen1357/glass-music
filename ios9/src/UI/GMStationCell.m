#import "GMStationCell.h"
#import "GMRadioStation.h"

@implementation GMStationCell {
    NSString *_artKey;   // favicon url of the station currently shown (reuse guard)
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:rid])) {
        self.imageView.contentMode = UIViewContentModeScaleAspectFill;
        self.imageView.clipsToBounds = YES;
        self.detailTextLabel.textColor = [UIColor grayColor];
    }
    return self;
}

+ (NSCache *)artCache {
    static NSCache *c; static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [[NSCache alloc] init]; c.countLimit = 120; });
    return c;
}

+ (UIImage *)glyph {
    // A simple radio dot drawn once, used when a station has no logo.
    static UIImage *img; static dispatch_once_t once;
    dispatch_once(&once, ^{
        CGSize s = CGSizeMake(48, 48);
        UIGraphicsBeginImageContextWithOptions(s, YES, 0);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(ctx, [UIColor colorWithRed:0.52 green:0.58 blue:0.98 alpha:1].CGColor);
        CGContextFillRect(ctx, CGRectMake(0, 0, s.width, s.height));
        CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:1 alpha:0.9].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(20, 20, 8, 8));
        img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return img;
}

- (void)configureWithStation:(GMRadioStation *)s {
    self.textLabel.text = s.name;
    NSString *sub = s.subtitle;
    self.detailTextLabel.text = sub.length ? sub : @"Radio";

    NSString *fmt = s.formatLabel;
    if (fmt.length) {
        UILabel *badge = [[UILabel alloc] init];
        badge.text = fmt; badge.font = [UIFont boldSystemFontOfSize:10];
        badge.textColor = [UIColor grayColor];
        [badge sizeToFit];
        badge.frame = CGRectInset(badge.frame, -6, -2);
        self.accessoryView = badge;
    } else {
        self.accessoryView = nil;
    }

    NSString *key = s.favicon.absoluteString;
    _artKey = key;
    if (!key.length) { self.imageView.image = [GMStationCell glyph]; return; }
    UIImage *cached = [[GMStationCell artCache] objectForKey:key];
    if (cached) { self.imageView.image = cached; return; }
    self.imageView.image = [GMStationCell glyph];

    __weak typeof(self) ws = self;
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:s.favicon];
    r.timeoutInterval = 8;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:r
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        UIImage *img = data ? [UIImage imageWithData:data] : nil;
        if (!img) return;
        [[GMStationCell artCache] setObject:img forKey:key];
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(ws) sself = ws;
            if (sself && [sself->_artKey isEqualToString:key]) { sself.imageView.image = img; [sself setNeedsLayout]; }
        });
    }];
    [task resume];
}

@end
