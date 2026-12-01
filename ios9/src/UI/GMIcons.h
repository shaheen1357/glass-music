#import <UIKit/UIKit.h>

// Vector glyphs drawn as UIImages, so the UI never depends on a unicode/emoji
// glyph the iOS 9 system font might render as tofu (the old ❚❚ pause bug). Thin
// monochrome line icons for the "quiet" rehaul. Names: play, pause, prev, next,
// shuffle, repeat, repeatOne, heart, heartFill, download, check, chevronDown,
// queue, dot. Drawn in a 24x24 space, scaled to `size`.
@interface GMIcons : NSObject
+ (UIImage *)glyph:(NSString *)name size:(CGFloat)size color:(UIColor *)color;
+ (UIImage *)glyph:(NSString *)name size:(CGFloat)size color:(UIColor *)color lineWidth:(CGFloat)lw;
@end
