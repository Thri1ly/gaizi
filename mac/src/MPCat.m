#import "MPCat.h"
#import "MPCatView.h"
#import "MPDriveRoute.h"
#import <math.h>

static double MPNow(void) { return NSProcessInfo.processInfo.systemUptime; }
static CGFloat MPClamp(CGFloat v, CGFloat low, CGFloat high) { return fmax(low, fmin(v, high)); }
static double MPUnit(void) { return (double)arc4random_uniform(10000) / 10000.0; }

// Tween.js v25 Easing.Bounce.Out, ported to C. See licenses/tween.js-LICENSE.txt.
static double MPBounceOut(double t) {
    if (t < 1.0/2.75) return 7.5625*t*t;
    if (t < 2.0/2.75) { t -= 1.5/2.75; return 7.5625*t*t + .75; }
    if (t < 2.5/2.75) { t -= 2.25/2.75; return 7.5625*t*t + .9375; }
    t -= 2.625/2.75;
    return 7.5625*t*t + .984375;
}

static NSScreen *MPScreenNear(NSPoint p) {
    NSScreen *best = nil;
    double nearest = INFINITY;
    for (NSScreen *screen in NSScreen.screens) {
        NSRect f = screen.frame;
        if (NSPointInRect(p, f)) return screen;
        double dx = p.x - MPClamp(p.x, NSMinX(f), NSMaxX(f));
        double dy = p.y - MPClamp(p.y, NSMinY(f), NSMaxY(f));
        double distance = dx*dx + dy*dy;
        if (distance < nearest) { nearest = distance; best = screen; }
    }
    return best;
}

@interface MPOverlayPanel : NSPanel
@end
@implementation MPOverlayPanel
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

static NSPanel *MPPanel(NSString *title) {
    NSWindowStyleMask style = NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel;
    NSPanel *panel = [[MPOverlayPanel alloc] initWithContentRect:NSMakeRect(0, 0, 200, 200)
            styleMask:style backing:NSBackingStoreBuffered defer:NO];
    panel.title = title;
    panel.opaque = NO;
    panel.backgroundColor = NSColor.clearColor;
    panel.hasShadow = NO;
    panel.hidesOnDeactivate = NO;
    panel.releasedWhenClosed = NO;
    panel.becomesKeyOnlyIfNeeded = YES;
    panel.movable = NO;
    panel.excludedFromWindowsMenu = YES;
    panel.animationBehavior = NSWindowAnimationBehaviorNone;
    panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
        NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorIgnoresCycle;
    return panel;
}

@interface MPCat () <MPCatInput>
@end

@implementation MPCat {
    NSPanel *_panel, *_toy, *_parking;
    MPDriveRoute _route;
    double _flashStarted, _wheelAngle;
    MPCatView *_view;
    MPYarnView *_yarnView;
    void (^_command)(NSString *);
    void (^_menu)(void);
    NSDictionary *_options;
    NSTimer *_ticker, *_clickTimer;
    NSRect _area;
    NSPoint _feet, _goal, _downCursor, _downFeet, _lastClick;
    MPCatMotion _state;
    double _elapsed, _duration, _idleAfter, _lastTick, _lastPaint, _checkAreaAt;
    double _ballFrom, _ballFloor, _pounceAt, _caughtAt, _bubbleUntil, _wrongAt;
    NSInteger _hiding, _wrong;
    BOOL _right, _focused, _pass, _pressed, _carried, _doubleClick, _running, _following, _dead;
    NSString *_speech;
}

- (instancetype)initWithOptions:(NSDictionary *)options command:(void (^)(NSString *))command menu:(void (^)(void))menu {
    self = [super init];
    if (!self) return nil;
    _command = [command copy];
    _menu = [menu copy];
    _right = YES;
    _wrong = -1;
    _flashStarted = -INFINITY;
    _panel = MPPanel(@"盖 · 桌宠");
    _view = [[MPCatView alloc] initWithFrame:_panel.contentView.bounds];
    _view.input = self;
    _panel.contentView = _view;
    [self applyOptions:options];
    [self idle];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(screensChanged:)
            name:NSApplicationDidChangeScreenParametersNotification object:nil];
    return self;
}

- (BOOL)driving { return [_options[@"driving"] boolValue]; }
- (BOOL)sleeping { return _state == MPSleep; }
- (BOOL)visible { return _running; }
- (CGFloat)catSize { return MPClamp([_options[@"size"] doubleValue], 100, 260); }
- (NSInteger)activity { return (NSInteger)MPClamp([_options[@"activity"] integerValue], 0, 2); }
- (CGFloat)floorPadding { return self.catSize * .08; }
- (CGFloat)leftLimit { return NSMinX(_area) + NSWidth(_panel.frame) * .5; }
- (CGFloat)rightLimit { return MAX(self.leftLimit, NSMaxX(_area) - NSWidth(_panel.frame) * .5); }
- (NSPoint)constrain:(NSPoint)p {
    CGFloat bottom = NSMinY(_area) + self.floorPadding;
    CGFloat top = NSMaxY(_area) - NSHeight(_panel.frame) + self.floorPadding;
    return NSMakePoint(MPClamp(p.x, self.leftLimit, self.rightLimit), MPClamp(p.y, bottom, MAX(top, bottom)));
}
- (void)place {
    if (NSIsEmptyRect(_area)) return;
    _feet = [self constrain:_feet];
    NSPoint origin = NSMakePoint(round(_feet.x - NSWidth(_panel.frame)*.5), round(_feet.y - self.floorPadding));
    if (!NSEqualPoints(_panel.frame.origin, origin)) [_panel setFrameOrigin:origin];
}
- (void)screensChanged:(NSNotification *)note {
    NSScreen *screen = MPScreenNear(_feet);
    if (screen) { _area = screen.visibleFrame; [self place]; }
    if (_state == MPYarn || self.driving) [self idle];
}
- (void)rehome {
    if (self.driving || _state == MPWalk || _state == MPYarn || _state == MPChase || _state == MPBoxes) [self idle];
    NSScreen *screen = NSScreen.screens.firstObject;
    if (!screen) return;
    _area = screen.visibleFrame;
    _feet = NSMakePoint(self.rightLimit - 16, NSMinY(_area) + self.floorPadding + 12);
    [self place]; [self refresh];
}
- (void)applyOptions:(NSDictionary *)options {
    BOOL changed = self.driving != [options[@"driving"] boolValue];
    BOOL resized = [_options[@"size"] integerValue] != [options[@"size"] integerValue];
    _options = [options copy];
    _view.driving = self.driving;
    if (changed || (self.driving && resized)) {
        [self clearInput]; [self idle];
        _right = NO; _flashStarted = -INFINITY; _speech = nil;
    }
    _view.size = self.catSize;
    [_panel setContentSize:NSMakeSize(MAX(215, 1.80*self.catSize), self.driving ? 42+.91*self.catSize : 44+1.28*self.catSize)];
    _panel.level = [_options[@"topmost"] boolValue] ? NSFloatingWindowLevel : NSNormalWindowLevel;
    _toy.level = _panel.level;
    _parking.level = _panel.level;
    if (![_options[@"roam"] boolValue] && _state == MPWalk) [self idle];
    if (![_options[@"bubbles"] boolValue]) _speech = nil;
    [self place]; [self refresh];
}
- (void)setPassThrough:(BOOL)flag {
    _pass = flag;
    if (flag) {
        [self clearInput];
        if (self.driving || _state == MPBoxes || _state == MPCarry) [self idle];
    }
    [self updateHitTest]; [self refresh];
}
- (void)setVisible:(BOOL)visible {
    if (_dead || _running == visible) return;
    _running = visible;
    if (visible) {
        if (NSIsEmptyRect(_area)) [self rehome];
        [_panel orderFrontRegardless];
        _lastTick = MPNow();
        [self refresh];
        __weak MPCat *weakSelf = self;
        _ticker = [NSTimer timerWithTimeInterval:1.0/30 repeats:YES block:^(NSTimer *timer) { [weakSelf tick]; }];
        _ticker.tolerance = .005;
        [NSRunLoop.mainRunLoop addTimer:_ticker forMode:NSRunLoopCommonModes];
    } else {
        [_ticker invalidate]; _ticker = nil;
        [self clearInput];
        if (self.driving || _state == MPYarn || _state == MPChase || _state == MPBoxes || _state == MPCarry) [self idle];
        [_toy orderOut:nil]; [_panel orderOut:nil];
    }
}
- (void)invalidate {
    if (_dead) return;
    [self setVisible:NO];
    [self clearInput];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [_parking close]; [_toy close]; [_panel close];
    _view.input = nil; _command = nil; _menu = nil;
    _dead = YES;
}
- (void)clearInput {
    [_clickTimer invalidate]; _clickTimer = nil;
    _pressed = NO; _carried = NO; _doubleClick = NO;
}
- (void)change:(MPCatMotion)state duration:(double)duration {
    if (_state == MPYarn && state != MPYarn) [_toy orderOut:nil];
    if (_state == MPDriveReverse && state != MPDriveReverse) [_parking orderOut:nil];
    _state = state;
    _elapsed = 0;
    _duration = duration;
}
- (void)idle {
    [self change:(self.driving ? MPDriveIdle : (_focused ? MPFocus : MPSit)) duration:INFINITY];
    const double waits[] = {18,10,5};
    _idleAfter = waits[self.activity] * (.85 + MPUnit() * .7);
}
- (void)setFocus:(BOOL)active {
    _focused = active; [self idle]; [self refresh];
}
- (void)tell:(NSString *)text {
    _speech = [_options[@"bubbles"] boolValue] ? [text copy] : nil;
    _bubbleUntil = MPNow() + 3; [self refresh];
}
- (void)act:(NSString *)action {
    // A menu action supersedes any click still awaiting double-click disambiguation.
    [self clearInput];
    if (self.driving) {
        if ([action isEqual:@"flash"]) {
            _flashStarted=MPNow(); [self tell:@"闪两下灯，和你打个招呼。"];
        } else if ([action isEqual:@"stop"]) {
            [self idle]; [self tell:@"停好啦。"];
        } else if (!_focused && _running && ([action isEqual:@"cruise"] || [action isEqual:@"reverse"])) {
            [self startDrive:[action isEqual:@"reverse"]];
        }
        return;
    }
    if ([action isEqualToString:@"pet"]) {
        [self change:MPPet duration:2.8];
        [self tell:@[@"呼噜，呼噜……", @"再摸摸耳朵。", @"把脑袋交给你。"][arc4random_uniform(3)]];
    } else if ([action isEqualToString:@"feed"]) {
        [self change:MPEat duration:4.2]; [self tell:@"闻到了，小鱼干！"];
    } else if ([action isEqualToString:@"yarn"]) {
        if (_running) [self launchBall];
    } else if ([action isEqualToString:@"chase"]) {
        _following = NO; [self change:MPChase duration:12]; [self tell:@"动动指针，让我追！"];
    } else if ([action isEqualToString:@"boxes"]) {
        _hiding = arc4random_uniform(3); _wrong = -1;
        [self change:MPBoxes duration:INFINITY]; [self tell:@"哪只箱子里藏着猫？"];
    } else if ([action isEqualToString:@"sleep"]) {
        [self change:MPSleep duration:INFINITY]; [self tell:@"我在这里眯一会儿。"];
    } else if ([action isEqualToString:@"wake"]) {
        [self idle]; [self tell:@"醒啦。你在呀！"];
    }
}
- (void)chooseIdle {
    int choice = (int)arc4random_uniform([_options[@"roam"] boolValue] ? 5 : 2);
    if (choice == 0) [self change:MPGroom duration:3.4];
    else if (choice == 1) [self change:MPDoze duration:7 + arc4random_uniform(8)];
    else {
        BOOL right = _feet.x-self.leftLimit < 50 || (self.rightLimit-_feet.x > 50 && arc4random_uniform(2)==0);
        _goal = [self constrain:NSMakePoint(_feet.x + (right ? 1 : -1) * (75.0 + arc4random_uniform(195)), _feet.y)];
        [self change:MPWalk duration:5];
    }
}
- (BOOL)approach:(NSPoint)dest speed:(double)speed delta:(double)dt {
    dest = [self constrain:dest];
    double dx = dest.x-_feet.x, dy = dest.y-_feet.y;
    double distance = hypot(dx,dy);
    if (distance <= 2) return YES;
    if (fabs(dx)>2) _right = dx>0;
    double k = MIN(1.0,speed*dt/distance);
    _feet = NSMakePoint(_feet.x + dx*k, _feet.y+dy*k);
    [self place]; return k>=1.0;
}
- (void)startDrive:(BOOL)reverse {
    NSPoint low = [self constrain:NSMakePoint(NSMinX(_area),NSMinY(_area))];
    NSPoint high = [self constrain:NSMakePoint(NSMaxX(_area),NSMaxY(_area))];
    MPDrivePoint start = {_feet.x,_feet.y};
    if (!reverse) {
        _route = MPCircuit(start,(MPDrivePoint){low.x,low.y},(MPDrivePoint){high.x,high.y});
        [self change:MPDriveCruise duration:INFINITY];
        [self tell:@"出发，绕桌面一圈！"];
        return;
    }
    // Keep the car facing the same direction for both legs: nose forward,
    // then reverse past the starting point into the marked space if room permits.
    _right = high.x-start.x >= start.x-low.x;
    double sign = _right ? 1 : -1;
    NSPoint ahead = [self constrain:NSMakePoint(start.x+sign*self.catSize*.63,start.y)];
    NSPoint spot = [self constrain:NSMakePoint(start.x-sign*self.catSize*.76,start.y)];
    _route = (MPDriveRoute){.points={{ahead.x,ahead.y},{spot.x,spot.y}},.count=2};
    [self change:MPDriveReverse duration:INFINITY];
    if (!_parking) {
        _parking = MPPanel(@"盖 · 停车位");
        _parking.ignoresMouseEvents = YES;
        _parking.contentView = [[MPParkingView alloc] initWithFrame:NSZeroRect];
    }
    double width = self.catSize*1.70, height = self.catSize*.31;
    _parking.level = _panel.level;
    [_parking setFrame:NSMakeRect(spot.x-width*.5,MAX(NSMinY(_area),spot.y-height*.34),width,height) display:YES];
    [_parking orderWindow:NSWindowBelow relativeTo:_panel.windowNumber];
    [self tell:@"看好车位，准备倒车。"];
}
- (void)advanceDrive:(double)dt {
    MPDrivePoint point = {_feet.x,_feet.y};
    BOOL reverse = _state==MPDriveReverse;
    double speed = reverse ? (_route.next==0 ? 102 : 82) : (210+48*self.activity);
    BOOL arrived = MPDriveAdvance(&_route,&point,MAX(0.,dt)*speed);
    if (!reverse && fabs(point.x-_feet.x)>.01) _right=point.x>_feet.x;
    double travelled=hypot(point.x-_feet.x,point.y-_feet.y);
    _wheelAngle += travelled/(self.catSize*.12)*(reverse && _route.next>=1 ? -1 : 1);
    _feet=NSMakePoint(point.x,point.y);
    [self place];
    if (arrived) { [self idle]; [self tell:reverse ? @"倒进车位啦。" : @"绕完一圈，停好啦。"]; }
}
- (void)launchBall {
    [self change:MPYarn duration:10];
    _right = self.rightLimit - _feet.x >= _feet.x - self.leftLimit;
    double d = _right ? 1 : -1;
    _goal = [self constrain:NSMakePoint(_feet.x+d*(self.catSize*1.35+35),_feet.y)];
    _ballFrom = _feet.x + d*self.catSize*.30;
    _ballFloor = _feet.y + self.catSize*.11;
    _pounceAt = _caughtAt = -1;
    if (!_toy) {
        _toy = MPPanel(@"盖 · 毛线球");
        _toy.ignoresMouseEvents = YES;
        _yarnView = [[MPYarnView alloc] initWithFrame:_toy.contentView.bounds];
        _toy.contentView = _yarnView;
    }
    _toy.level = _panel.level;
    [self placeBall:0]; [_toy orderFrontRegardless]; [self tell:@"这团毛线会跑！"];
}
- (void)placeBall:(double)t {
    double arc = t<.23 ? sin(t/.23*M_PI_2) : 1-MPBounceOut((t-.23)/.77);
    double x = _ballFrom+(_goal.x-_ballFrom)*(1-(1-t)*(1-t));
    double edge = self.catSize*.23;
    NSRect f = NSMakeRect(x-edge*.5,_ballFloor+arc*self.catSize*.70-edge*.5,edge,edge);
    [_toy setFrame:f display:NO];
    _yarnView.angle = (_right ? -1 : 1)*t*300;
    _yarnView.needsDisplay = YES;
}
- (void)advanceBall:(double)dt {
    if (_caughtAt >= 0) {
        if (_elapsed-_caughtAt > .85) [self idle];
        return;
    }
    double t = MIN(1.,_elapsed/1.15);
    [self placeBall:t];
    if (_elapsed <= .42) return;
    if (_pounceAt<0 && fabs(_goal.x-_feet.x)<self.catSize*.51) _pounceAt=_elapsed;
    if ([self approach:_goal speed:(135+65*self.activity)*(_pounceAt<0 ? 1 : 1.36) delta:dt] && t>=1) {
        _caughtAt = _elapsed; [_toy orderOut:nil]; [self tell:@"逮到啦！"];
    }
}
- (void)tick {
    double now = MPNow(), delta = MAX(0.,now-_lastTick), dt = MIN(.095,delta);
    _lastTick = now;
    if (now >= _checkAreaAt) {
        _checkAreaAt = now+2;
        NSScreen *screen = MPScreenNear(_feet);
        if (screen && !NSEqualRects(_area,screen.visibleFrame)) [self screensChanged:nil];
    }
    if (!_pressed || _carried) {
        _elapsed += delta;
        if (_elapsed >= _duration) [self idle];
        switch (_state) {
            case MPSit: if (_elapsed >= _idleAfter) [self chooseIdle]; break;
            case MPWalk: if ([self approach:_goal speed:64+24*self.activity delta:dt]) [self idle]; break;
            case MPYarn: [self advanceBall:dt]; break;
            case MPDriveCruise: case MPDriveReverse: [self advanceDrive:dt]; break;
            case MPChase: {
                NSPoint p = NSEvent.mouseLocation;
                double gap = self.catSize*.42, dx = p.x-_feet.x;
                double x = fabs(dx)<gap ? _feet.x : p.x-copysign(gap,dx);
                _following = NSPointInRect(p,_area) && ![self approach:NSMakePoint(x,p.y-self.catSize*.42)
                        speed:215+60*self.activity delta:dt];
                break;
            }
            default: break;
        }
    }
    BOOL slow = (_state == MPDriveIdle && now-_flashStarted>1) || _state == MPSit || _state == MPSleep || _state == MPDoze || _state == MPFocus;
    if (!slow || now-_lastPaint>=.09) [self refresh];
    [self updateHitTest];
}
- (void)refresh {
    double now = MPNow();
    _lastPaint = now;
    _view.motion = _state == MPChase && !_following ? MPSit : _state;
    _view.elapsed = _elapsed; _view.phase = now; _view.facesRight = _right;
    _view.pounceAt = _pounceAt; _view.wheelAngle = _wheelAngle;
    _view.reversing = _state==MPDriveReverse && _route.next>=1;
    double flash=now-_flashStarted;
    _view.headlights = self.driving && ((flash>=0 && flash<.18) || (flash>=.34 && flash<.54));
    _view.hiddenBox = _hiding; _view.wrongBox = _wrong; _view.wrongAge = _elapsed-_wrongAt;
    _view.bubble = now < _bubbleUntil ? _speech : nil;
    _view.needsDisplay = YES;
}
- (void)updateHitTest {
    BOOL ignore = _pass;
    if (!ignore && !_pressed && _running) {
        NSPoint screenPoint = NSEvent.mouseLocation;
        if (NSPointInRect(screenPoint,_panel.frame)) {
            NSPoint base = [_panel convertPointFromScreen:screenPoint];
            ignore = ![_view hasContentAt:[_view convertPoint:base fromView:nil]];
        }
    }
    if (_panel.ignoresMouseEvents != ignore) _panel.ignoresMouseEvents = ignore;
}
- (void)press:(NSEvent *)event {
    if (_pass) return;
    if (event.modifierFlags & NSEventModifierFlagControl) { [self openMenu]; return; }
    if (_state == MPBoxes) {
        NSInteger guess = [_view boxAt:[_view convertPoint:event.locationInWindow fromView:nil]];
        if (guess == _hiding) {
            [self change:MPPet duration:2.8]; [self tell:@"被你发现啦！"];
        } else if (guess >= 0) {
            _wrong = guess; _wrongAt = _elapsed; [self tell:@"是团废纸。再找找？"];
        }
        return;
    }
    NSPoint p = NSEvent.mouseLocation;
    BOOL pending = _clickTimer != nil;
    _doubleClick = pending && event.clickCount >= 2 && hypot(p.x-_lastClick.x,p.y-_lastClick.y)<10;
    [_clickTimer invalidate]; _clickTimer = nil;
    if (pending && !_doubleClick && _command) _command(self.driving ? @"flash" : @"pet");
    _pressed = YES; _carried = NO; _downCursor = p; _downFeet = _feet;
}
- (void)drag:(NSEvent *)event {
    if (!_pressed || _pass) return;
    NSPoint p=NSEvent.mouseLocation;
    double dx=p.x-_downCursor.x, dy=p.y-_downCursor.y;
    if (!_carried) {
        if (hypot(dx,dy)<4) return;
        _carried=YES; [self change:(self.driving ? MPDriveIdle : MPCarry) duration:INFINITY];
        [self tell:self.driving ? @"换个地方停车。" : @"抱稳我呀。"];
    }
    NSScreen *screen = MPScreenNear(p);
    if (screen) _area=screen.visibleFrame;
    _feet=NSMakePoint(_downFeet.x+dx,_downFeet.y+dy); [self place];
}
- (void)releasePress:(NSEvent *)event {
    if (!_pressed) return;
    _pressed = NO;
    if (_carried) { _carried = NO; [self idle]; [self refresh]; return; }
    if (_doubleClick) {
        _doubleClick = NO;
        if (_command) _command(self.driving ? @"cruise" : @"yarn");
        return;
    }
    _lastClick = NSEvent.mouseLocation;
    __weak MPCat *weakSelf = self;
    _clickTimer = [NSTimer timerWithTimeInterval:NSEvent.doubleClickInterval repeats:NO block:^(NSTimer *timer) {
        MPCat *cat = weakSelf;
        if (!cat) return;
        cat->_clickTimer = nil;
        if (cat->_command) cat->_command(cat.driving ? @"flash" : @"pet");
    }];
    [NSRunLoop.mainRunLoop addTimer:_clickTimer forMode:NSRunLoopCommonModes];
}
- (void)openMenu {
    [self clearInput];
    if (_state==MPBoxes || _state==MPCarry) { [self idle]; [self refresh]; }
    if (_menu) _menu();
}
@end
