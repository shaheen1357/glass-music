#import <UIKit/UIKit.h>
@class GMRadioStation;

typedef void (^GMStationReply)(NSArray<GMRadioStation *> *stations, BOOL more);
// Loads one page of stations starting at offset, replies on the main thread.
typedef void (^GMStationLoader)(NSInteger offset, GMStationReply reply);

// A station list with "Load More" paging. Tap plays; swipe saves/removes. Used
// for every directory listing (Popular, Oldies, a genre, a country) and search.
@interface GMStationListViewController : UITableViewController
- (instancetype)initWithTitle:(NSString *)title loader:(GMStationLoader)loader;
// Static results (e.g. search) instead of a pager.
- (void)setStations:(NSArray<GMRadioStation *> *)stations;
@end
