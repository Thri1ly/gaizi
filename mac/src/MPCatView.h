#import <AppKit/AppKit.h>

typedef NS_ENUM(NSInteger, MPCatMotion) {
    MPSit, MPWalk, MPGroom, MPDoze, MPSleep, MPPet, MPEat, MPYarn, MPChase,
    MPCarry, MPFocus, MPBoxes, MPDriveIdle, MPDriveCruise, MPDriveReverse
};

@protocol MPCatInput <NSObject>
- (void)press:(NSEvent *)event;
- (void)drag:(NSEvent *)event;
- (void)releasePress:(NSEvent *)event;
- (void)openMenu;
@end

@interface MPCatView : NSView
@property(nonatomic, weak) id<MPCatInput> input;
@property(nonatomic) MPCatMotion motion;
@property(nonatomic) CGFloat size;
@property(nonatomic) double elapsed;
@property(nonatomic) double phase;
@property(nonatomic) double pounceAt;
@property(nonatomic) BOOL facesRight;
@property(nonatomic) BOOL driving;
@property(nonatomic) BOOL headlights;
@property(nonatomic) BOOL reversing;
@property(nonatomic) CGFloat wheelAngle;
@property(nonatomic) NSInteger hiddenBox;
@property(nonatomic) NSInteger wrongBox;
@property(nonatomic) double wrongAge;
@property(nonatomic, copy) NSString *bubble;
- (NSInteger)boxAt:(NSPoint)p;
- (BOOL)hasContentAt:(NSPoint)p;
@end

@interface MPYarnView : NSView
@property(nonatomic) CGFloat angle;
@end

@interface MPParkingView : NSView
@end
