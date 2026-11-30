#import <UIKit/UIKit.h>
@class GMRadioStation;

// A station row: logo (or a radio glyph), name, "place · genre", and a format badge.
@interface GMStationCell : UITableViewCell
- (void)configureWithStation:(GMRadioStation *)station;
@end
