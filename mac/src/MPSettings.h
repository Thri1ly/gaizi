#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@interface MPSettings : NSWindowController
- (instancetype)initWithOptions:(NSDictionary *)options
                        journal:(NSDictionary *)journal
                           save:(void (^)(NSDictionary *options))save
                        command:(void (^)(NSString *action))command;
- (void)refreshJournal:(NSDictionary *)journal;
@end

NS_ASSUME_NONNULL_END
