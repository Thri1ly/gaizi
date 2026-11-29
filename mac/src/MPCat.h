#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MPCat : NSObject
- (instancetype)initWithOptions:(NSDictionary *)options
                        command:(void (^)(NSString *action))command
                           menu:(void (^)(void))menu;
- (void)applyOptions:(NSDictionary *)options;
- (void)act:(NSString *)action;
- (void)setFocus:(BOOL)active;
- (void)rehome;
- (void)setPassThrough:(BOOL)flag;
- (void)setVisible:(BOOL)visible;
- (void)tell:(NSString *)text;
- (void)invalidate;
@property(nonatomic, readonly) BOOL sleeping;
@property(nonatomic, readonly) BOOL visible;
@end

NS_ASSUME_NONNULL_END
