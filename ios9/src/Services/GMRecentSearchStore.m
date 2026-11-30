#import "GMRecentSearchStore.h"

static const NSUInteger kMax = 20;

@implementation GMRecentSearchStore {
    NSMutableArray<NSDictionary *> *_items;
}

+ (instancetype)shared {
    static GMRecentSearchStore *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[GMRecentSearchStore alloc] init]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        NSArray *saved = [NSArray arrayWithContentsOfFile:[self path]];
        _items = saved ? [saved mutableCopy] : [NSMutableArray array];
    }
    return self;
}

- (NSArray<NSDictionary *> *)items { return _items; }

- (NSString *)path {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:@"searchhistory.plist"];
}

// Composite identity so a query and a track sharing a string never collide.
- (NSString *)idFor:(NSDictionary *)item {
    NSString *v = item[@"value"] ?: @"";
    if ([item[@"type"] isEqualToString:@"query"]) v = [[v stringByTrimmingCharactersInSet:
        [NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    return [NSString stringWithFormat:@"%@:%@", item[@"type"], v];
}

- (void)add:(NSDictionary *)item {
    NSString *iid = [self idFor:item];
    NSUInteger i = [_items indexOfObjectPassingTest:^BOOL(NSDictionary *x, NSUInteger idx, BOOL *stop) {
        return [[self idFor:x] isEqualToString:iid];
    }];
    if (i != NSNotFound) [_items removeObjectAtIndex:i];
    [_items insertObject:item atIndex:0];
    while (_items.count > kMax) [_items removeLastObject];
    [self persist];
}

- (void)addQuery:(NSString *)query {
    NSString *q = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!q.length) return;
    [self add:@{@"type": @"query", @"value": q}];
}
- (void)addTrackId:(NSString *)trackId {
    if (!trackId.length) return;
    [self add:@{@"type": @"track", @"value": trackId}];
}

- (void)removeItem:(NSDictionary *)item {
    NSString *iid = [self idFor:item];
    NSUInteger i = [_items indexOfObjectPassingTest:^BOOL(NSDictionary *x, NSUInteger idx, BOOL *stop) {
        return [[self idFor:x] isEqualToString:iid];
    }];
    if (i != NSNotFound) { [_items removeObjectAtIndex:i]; [self persist]; }
}

- (void)clear { [_items removeAllObjects]; [self persist]; }

- (void)persist { [_items writeToFile:[self path] atomically:YES]; }

@end
