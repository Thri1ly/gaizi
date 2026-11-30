#import <AppKit/AppKit.h>
#import <sys/file.h>
#import <fcntl.h>
#import <unistd.h>
#import <errno.h>
#import "MPCat.h"
#import "MPSettings.h"
#import "MPState.h"

extern int MPSelfTest(void);
static NSString *const recallSignal = @"studio.mistpaw.desktop.recall";

@interface MistpawApp : NSObject <NSApplicationDelegate, NSMenuDelegate>
@end

@implementation MistpawApp {
    MPCat *_cat;
    MPState *_state;
    MPSettings *_settings;
    NSMenu *_menu;
    NSStatusItem *_status;
    NSTimer *_clock;
    NSDate *_deadline;
    NSMutableDictionary<NSString *, NSSound *> *_sounds;
    BOOL _pass, _completed, _dirty, _storageError;
    int _lock;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *folder = [support URLByAppendingPathComponent:@"Mistpaw" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *lockURL = [folder URLByAppendingPathComponent:@".running"];
    _lock = open(lockURL.fileSystemRepresentation, O_CREAT|O_RDWR|O_CLOEXEC, 0600);
    if (_lock >= 0 && flock(_lock, LOCK_EX|LOCK_NB) < 0 && (errno == EWOULDBLOCK || errno == EAGAIN)) {
        [NSDistributedNotificationCenter.defaultCenter postNotificationName:recallSignal object:nil userInfo:nil deliverImmediately:YES];
        [NSApp terminate:nil];
        return;
    }
    _state = [[MPState alloc] initWithDirectory:folder];
    _sounds = [NSMutableDictionary dictionary];
    __weak MistpawApp *weak = self;
    _cat = [[MPCat alloc] initWithOptions:_state.options command:^(NSString *action) {
        [weak performAction:action];
    } menu:^{ [weak openCatMenu]; }];
    [self setupApplicationMenu];
    _menu = [[NSMenu alloc] initWithTitle:@"盖"];
    _menu.autoenablesItems = NO;
    _menu.delegate = self;
    _status = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    _status.menu = _menu;
    NSURL *iconURL = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"menu-cat.png"];
    NSImage *icon = [[NSImage alloc] initWithContentsOfURL:iconURL];
    icon.size = NSMakeSize(19, 19);
    icon.template = YES;
    _status.button.image = icon;
    _status.button.imagePosition = NSImageLeading;
    [_status.button setAccessibilityLabel:@"盖桌宠菜单"];
    [self updateStatus];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(settingsClosed:) name:NSWindowWillCloseNotification object:nil];
    [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(receiveRecall:) name:recallSignal object:nil];
    [_cat rehome];
    [_cat setVisible:YES];
    [_cat tell:_state.recovered ? @"已恢复可用的猫咪存档。" : ([_state.options[@"driving"] boolValue] ? @"点我闪灯，双击兜风。" : @"点我摸摸头，辅助点按找玩具。")];
}
- (void)setupApplicationMenu {
    NSMenu *main = [NSMenu new];
    NSMenuItem *applicationItem = [main addItemWithTitle:@"盖" action:NULL keyEquivalent:@""];
    NSMenu *application = [[NSMenu alloc] initWithTitle:@"盖"];
    [application addItemWithTitle:@"退出盖" action:@selector(terminate:) keyEquivalent:@"q"];
    applicationItem.submenu = application;
    NSMenuItem *editItem = [main addItemWithTitle:@"编辑" action:NULL keyEquivalent:@""];
    NSMenu *edit = [[NSMenu alloc] initWithTitle:@"编辑"];
    [edit addItemWithTitle:@"剪切" action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@"拷贝" action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@"粘贴" action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@"全选" action:@selector(selectAll:) keyEquivalent:@"a"];
    editItem.submenu = edit;
    NSApp.mainMenu = main;
}
- (void)addItem:(NSString *)title action:(NSString *)action {
    NSMenuItem *item = [_menu addItemWithTitle:title action:action ? @selector(menuAction:) : NULL keyEquivalent:@""];
    item.target = self;
    item.representedObject = action;
    item.enabled = action != nil;
    if ([action isEqual:@"pass"]) item.state = _pass ? NSControlStateValueOn : NSControlStateValueOff;
}
- (NSString *)remaining {
    NSInteger seconds = MAX(0, (NSInteger)ceil([_deadline timeIntervalSinceNow]));
    return [NSString stringWithFormat:@"%02ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
}
- (void)updateStatus {
    NSString *title = _deadline ? [@" " stringByAppendingString:[self remaining]] : _completed ? @" ✓" : @"";
    if (!_status.button.image && !title.length) title = @"盖";
    _status.button.title = title;
    _status.button.toolTip = _storageError ? @"存档暂时无法写入，下次互动会重试" :
        _completed ? @"专注完成，起来伸个懒腰吧。" : [NSString stringWithFormat:@"%@ · 盖桌宠", _state.options[@"name"]];
}
- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];
    [self addItem:[NSString stringWithFormat:@"%@  ·  桌面猫",_state.options[@"name"]] action:nil];
    if (_completed) [self addItem:@"本次专注已完成 ✓" action:nil];
    if (_storageError) [self addItem:@"当前存档暂时无法保存" action:nil];
    [menu addItem:NSMenuItem.separatorItem];
    if ([_state.options[@"driving"] boolValue]) {
        [self addItem:@"闪灯招呼" action:@"flash"]; [self addItem:@"环屏兜风" action:@"cruise"];
        [self addItem:@"倒车入位" action:@"reverse"]; [self addItem:@"停车休息" action:@"stop"];
    } else {
        [self addItem:@"摸摸头" action:@"pet"]; [self addItem:@"喂小鱼" action:@"feed"];
        [self addItem:@"丢毛线球" action:@"yarn"]; [self addItem:@"追逐光标" action:@"chase"];
        [self addItem:@"纸箱捉迷藏" action:@"boxes"];
        [self addItem:_cat.sleeping ? @"叫醒它" : @"睡一会儿" action:@"sleep-toggle"];
    }
    [menu addItem:NSMenuItem.separatorItem];
    [self addItem:_deadline ? [NSString stringWithFormat:@"结束专注   %@",[self remaining]] :
          [NSString stringWithFormat:@"专注陪伴   %@ 分钟",_state.options[@"focusMinutes"]] action:@"focus"];
    [self addItem:@"猫咪小屋 · 设置" action:@"settings"]; [self addItem:@"使用手册" action:@"guide"];
    [menu addItem:NSMenuItem.separatorItem];
    [self addItem:@"鼠标穿透" action:@"pass"]; [self addItem:_cat.visible ? @"隐藏" : @"显示" action:@"visibility"];
    [self addItem:@"召回到主屏" action:@"home"]; [self addItem:@"退出" action:@"exit"];
}
- (void)menuAction:(NSMenuItem *)item { [self performAction:item.representedObject]; }
- (void)openCatMenu {
    [_menu popUpMenuPositioningItem:nil atLocation:NSEvent.mouseLocation inView:nil];
}
- (void)recall {
    _pass = NO;
    [_cat setPassThrough:NO]; [_cat rehome]; [_cat setVisible:YES]; [_cat tell:@"我在这里。"];
}
- (void)receiveRecall:(NSNotification *)note { [self recall]; }
- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    [self recall];
    return NO;
}
- (void)save {
    _dirty = YES;
    NSError *problem = nil;
    if ([_state save:&problem]) _dirty = _storageError = NO;
    else {
        if (!_storageError) [_cat tell:@"存档暂时无法写入，下次互动会重试。"];
        _storageError = YES;
    }
    [self updateStatus];
}
- (void)record:(NSString *)action {
    [_state record:action at:NSDate.date];
    [self save];
    [_settings refreshJournal:_state.journal];
}
- (void)play:(NSString *)name {
    if (![_state.options[@"sound"] boolValue]) return;
    NSSound *sound = _sounds[name];
    if (!sound) {
        NSURL *url = [[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"assets"]
                      URLByAppendingPathComponent:[name stringByAppendingPathExtension:@"wav"]];
        sound = [[NSSound alloc] initWithContentsOfURL:url byReference:YES];
        if (!sound) return;
        _sounds[name] = sound;
    }
    [sound stop];
    [sound play];
}
- (void)tick:(NSTimer *)timer {
    if (_deadline.timeIntervalSinceNow <= 0) [self stopFocus:YES];
    else [self updateStatus];
}
- (void)stopFocus:(BOOL)completed {
    if (!_deadline) return;
    [_clock invalidate]; _clock = nil;
    _deadline = nil;
    _completed = completed;
    [_cat setFocus:NO];
    if (completed) {
        [self record:@"focus-complete"];
        [_cat tell:@"时间到啦，一起伸个懒腰。"];
        [self play:@"chime"];
    } else [_cat tell:@"好，休息一下。"];
    [self updateStatus];
}
- (void)performAction:(NSString *)action {
    BOOL driving = [_state.options[@"driving"] boolValue];
    if ([@[@"flash",@"cruise",@"reverse",@"stop"] containsObject:action]) {
        if (!driving) return;
        [_cat setVisible:YES];
        BOOL trip = [action isEqual:@"cruise"] || [action isEqual:@"reverse"];
        if (trip) [self stopFocus:NO];
        [_cat act:action];
        if (trip) [self record:action];
    } else if ([@[@"pet",@"feed",@"yarn",@"chase",@"boxes"] containsObject:action]) {
        if (driving) return;
        [_cat setVisible:YES];
        [self stopFocus:NO];
        if (_pass && [action isEqual:@"boxes"]) { _pass = NO; [_cat setPassThrough:NO]; }
        [_cat act:action]; [self record:action];
        [self play:[@[@"pet",@"feed"] containsObject:action] ? @"purr" : @"trill"];
    } else if ([action isEqual:@"sleep-toggle"]) {
        if (driving) return;
        [_cat setVisible:YES]; [self stopFocus:NO]; [_cat act:_cat.sleeping ? @"wake" : @"sleep"];
    } else if ([action isEqual:@"focus"]) {
        if (_deadline) { [self stopFocus:NO]; return; }
        _completed = NO;
        _deadline = [NSDate dateWithTimeIntervalSinceNow:[_state.options[@"focusMinutes"] integerValue] * 60];
        [_cat setVisible:YES]; [_cat setFocus:YES];
        [_cat tell:[NSString stringWithFormat:@"陪你坐 %@ 分钟。", _state.options[@"focusMinutes"]]];
        _clock = [NSTimer timerWithTimeInterval:1 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
        [NSRunLoop.mainRunLoop addTimer:_clock forMode:NSRunLoopCommonModes];
        [self updateStatus];
    } else if ([action isEqual:@"pass"]) {
        _pass = !_pass; [_cat setPassThrough:_pass];
        if (_pass) [_cat tell:@"从菜单栏可以召回我。"];
    } else if ([action isEqual:@"visibility"]) [_cat setVisible:!_cat.visible];
    else if ([action isEqual:@"home"]) [self recall];
    else if ([action isEqual:@"exit"]) [NSApp terminate:nil];
    else if ([action isEqual:@"guide"]) {
        NSURL *guide = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"使用手册.html"];
        if (![NSWorkspace.sharedWorkspace openURL:guide]) {
            NSAlert *alert = [NSAlert new]; alert.messageText = @"未能打开使用手册";
            alert.informativeText = @"请用 Safari 或其他浏览器打开便携包内的「使用手册.html」。"; [alert runModal];
        }
    } else if ([action isEqual:@"settings"]) [self openSettings];
}
- (void)openSettings {
    if (!_settings) {
        __weak MistpawApp *weak = self;
        _settings = [[MPSettings alloc] initWithOptions:_state.options journal:_state.journal save:^(NSDictionary *options) {
            MistpawApp *host = weak;
            if (!host) return;
            host->_state.options = [MPState normalize:options];
            [host->_cat applyOptions:host->_state.options];
            [host save];
        } command:^(NSString *action) { [weak performAction:action]; }];
    }
    [_settings showWindow:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [_settings.window makeKeyAndOrderFront:nil];
}
- (void)settingsClosed:(NSNotification *)note {
    if (note.object != _settings.window) return;
    // Keep the window controller alive through AppKit's complete close/delegate cycle.
    MPSettings *closing = _settings;
    dispatch_async(dispatch_get_main_queue(), ^{ if (self->_settings == closing) self->_settings = nil; });
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender { return NO; }
- (void)applicationWillTerminate:(NSNotification *)notification {
    [_clock invalidate];
    if (_dirty) [self save];
    [_cat invalidate];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [NSDistributedNotificationCenter.defaultCenter removeObserver:self];
    if (_status) [NSStatusBar.systemStatusBar removeStatusItem:_status];
    if (_lock >= 0) close(_lock);
}
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        if (argc == 2 && strcmp(argv[1], "--self-test") == 0) {
            [app finishLaunching];
            return MPSelfTest();
        }
        __attribute__((objc_precise_lifetime)) MistpawApp *host = [MistpawApp new];
        app.delegate = host;
        [app run];
        return 0;
    }
}
