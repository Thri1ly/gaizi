#import <Foundation/Foundation.h>

@interface MPState : NSObject
@property (nonatomic, copy) NSDictionary *options;
@property (nonatomic, readonly) NSDictionary *journal;
@property (nonatomic, readonly) BOOL recovered;
- (instancetype)initWithDirectory:(NSURL *)directory;
- (void)record:(NSString *)action at:(NSDate *)date;
- (BOOL)save:(NSError **)error;
+ (NSDictionary *)normalize:(NSDictionary *)input;
@end
