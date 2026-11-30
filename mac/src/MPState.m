#import "MPState.h"
#import <math.h>

static NSDictionary *defaults(void) {
    return @{@"name": @"盖", @"size": @160, @"roam": @YES, @"activity": @1,
             @"driving": @NO, @"bubbles": @YES, @"sound": @NO, @"topmost": @YES, @"focusMinutes": @25};
}

static NSInteger bounded(id value, NSInteger low, NSInteger high, NSInteger fallback) {
    if (![value isKindOfClass:NSNumber.class] || !isfinite([value doubleValue])) return fallback;
    double n = [value doubleValue];
    return (NSInteger)MAX((double)low, MIN((double)high, n));
}

@implementation MPState {
    NSURL *_directory;
    NSMutableDictionary *_counts;
    NSDate *_lastFeed;
    BOOL _recovered;
}

+ (NSDictionary *)normalize:(NSDictionary *)input {
    NSDictionary *base = defaults();
    NSMutableDictionary *result = [base mutableCopy];
    if (![input isKindOfClass:NSDictionary.class]) return result.copy;
    NSString *name = input[@"name"];
    if ([name isKindOfClass:NSString.class]) {
        name = [[name componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet] componentsJoinedByString:@""];
        name = [name stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        __block NSUInteger end = 0, count = 0;
        [name enumerateSubstringsInRange:NSMakeRange(0, name.length) options:NSStringEnumerationByComposedCharacterSequences
                              usingBlock:^(NSString *s, NSRange r, NSRange enclosing, BOOL *stop) {
            end = NSMaxRange(r);
            if (++count == 18) *stop = YES;
        }];
        if (end) result[@"name"] = [name substringToIndex:end];
    }
    result[@"size"] = @(bounded(input[@"size"], 100, 260, 160));
    result[@"activity"] = @(bounded(input[@"activity"], 0, 2, 1));
    result[@"focusMinutes"] = @(bounded(input[@"focusMinutes"], 1, 180, 25));
    for (NSString *key in @[@"roam", @"bubbles", @"sound", @"topmost", @"driving"])
        if ([input[key] isKindOfClass:NSNumber.class]) result[key] = @([input[key] boolValue]);
    return result.copy;
}

- (NSData *)validData:(NSURL *)url object:(NSDictionary * __autoreleasing *)result {
    NSNumber *size = nil;
    if (![url getResourceValue:&size forKey:NSURLFileSizeKey error:nil] || size.unsignedLongLongValue > 1024 * 1024) return nil;
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (!data) return nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![obj isKindOfClass:NSDictionary.class] || ![obj[@"options"] isKindOfClass:NSDictionary.class] ||
        ![obj[@"journal"] isKindOfClass:NSDictionary.class]) return nil;
    if (result) *result = obj;
    return data;
}

- (instancetype)initWithDirectory:(NSURL *)directory {
    if (!(self = [super init])) return nil;
    _directory = directory;
    NSDictionary *snapshot = nil;
    NSURL *file = [directory URLByAppendingPathComponent:@"state.json"];
    if (![self validData:file object:&snapshot]) {
        _recovered = [NSFileManager.defaultManager fileExistsAtPath:file.path];
        if ([self validData:[directory URLByAppendingPathComponent:@"state.json.bak"] object:&snapshot]) _recovered = YES;
    }
    NSDictionary *options = snapshot[@"options"];
    // Version 1 wrote its default nickname into every save. Once saved as version 2,
    // the same spelling can be chosen deliberately and must survive the next launch.
    if ([snapshot[@"version"] isEqual:@1] && [options[@"name"] isEqual:@"雾爪"]) {
        NSMutableDictionary *updated = [options mutableCopy];
        updated[@"name"] = defaults()[@"name"];
        options = updated;
    }
    _options = [MPState normalize:options];
    NSDictionary *journal = snapshot[@"journal"];
    _counts = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"pets", @"feeds", @"games", @"focusSessions"])
        _counts[key] = @(bounded(journal[key], 0, INT32_MAX, 0));
    id seconds = journal[@"lastFeed"];
    if ([seconds isKindOfClass:NSNumber.class] && [seconds doubleValue] > 0 && [seconds doubleValue] < 253402300800.)
        _lastFeed = [NSDate dateWithTimeIntervalSince1970:[seconds doubleValue]];
    return self;
}
- (NSDictionary *)journal {
    NSMutableDictionary *result = _counts.mutableCopy;
    if (_lastFeed) {
        NSDateFormatter *format = [NSDateFormatter new];
        format.dateFormat = @"yyyy/MM/dd  HH:mm";
        result[@"lastFeedText"] = [format stringFromDate:_lastFeed];
    } else result[@"lastFeedText"] = @"还没喂过小鱼";
    return result.copy;
}
- (void)record:(NSString *)action at:(NSDate *)date {
    static NSDictionary *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ keys = @{@"pet": @"pets", @"feed": @"feeds", @"yarn": @"games",
                                    @"chase": @"games", @"boxes": @"games", @"cruise": @"games", @"reverse": @"games", @"focus-complete": @"focusSessions"}; });
    NSString *key = keys[action];
    if (!key) return;
    _counts[key] = @(MIN(INT32_MAX, [_counts[key] integerValue] + 1));
    if ([action isEqual:@"feed"]) _lastFeed = date;
}
- (BOOL)save:(NSError **)error {
    if (![NSFileManager.defaultManager createDirectoryAtURL:_directory withIntermediateDirectories:YES attributes:nil error:error]) return NO;
    NSURL *file = [_directory URLByAppendingPathComponent:@"state.json"];
    NSMutableDictionary *stored = _counts.mutableCopy;
    if (_lastFeed) stored[@"lastFeed"] = @(_lastFeed.timeIntervalSince1970);
    NSData *next = [NSJSONSerialization dataWithJSONObject:@{@"version": @2, @"options":_options, @"journal":stored}
                                                   options:NSJSONWritingPrettyPrinted error:error];
    if (!next) return NO;
    NSData *previous = [self validData:file object:NULL];
    if (previous && ![previous writeToURL:[_directory URLByAppendingPathComponent:@"state.json.bak"] options:NSDataWritingAtomic error:error])
        return NO;
    return [next writeToURL:file options:NSDataWritingAtomic error:error];
}
@end
