#import <AppKit/AppKit.h>
#import "MPCat.h"
#import "MPCatView.h"
#import "MPSettings.h"
#import "MPState.h"
#include <stdio.h>
#import "MPDriveRoute.h"

// Exercise identical simulation steps at a controlled speed without changing the system pointer.
@interface MPCat (DrivingChecks)
- (void)advanceDrive:(double)dt;
- (void)refresh;
@end

static NSUInteger MPAssertions;

static void MPCheck(BOOL ok, NSString *description) {
    fprintf(stdout, "%s %s\n", ok ? "PASS" : "FAIL", description.UTF8String);
    fflush(stdout);
    if (!ok) [NSException raise:@"MPSelfTestFailure" format:@"%@", description];
    MPAssertions++;
}

static NSURL *MPFindFile(NSURL *directory, NSString *name) {
    NSDirectoryEnumerator *files = [NSFileManager.defaultManager enumeratorAtURL:directory
        includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles errorHandler:nil];
    for (NSURL *file in files) if ([file.lastPathComponent isEqualToString:name]) return file;
    return nil;
}

static void MPResources(void) {
    NSDictionary *meta = NSBundle.mainBundle.infoDictionary;
    MPCheck([meta[@"CFBundleDisplayName"] isEqual:@"盖"] && [meta[@"CFBundleShortVersionString"] isEqual:@"1.1.0"] &&
            [meta[@"CFBundleIdentifier"] isEqual:@"studio.mistpaw.desktop"], @"核对当前应用名、产品版本与兼容标识");
    NSURL *resources = NSBundle.mainBundle.resourceURL;
    NSURL *assets = [resources URLByAppendingPathComponent:@"assets" isDirectory:YES];
    for (NSString *pose in @[@"sit", @"pet", @"sleep", @"eat", @"groom", @"carry", @"pounce", @"walk1", @"walk2", @"drive"]) {
        NSURL *url = [assets URLByAppendingPathComponent:[pose stringByAppendingPathExtension:@"png"]];
        NSData *data = [NSData dataWithContentsOfURL:url];
        NSBitmapImageRep *image = data ? [NSBitmapImageRep imageRepWithData:data] : nil;
        MPCheck(image.bitmapData && image.hasAlpha && image.pixelsWide > 40 && image.pixelsHigh > 40,
                [@"解码带透明通道的角色姿势 " stringByAppendingString:pose]);
    }
    for (NSString *key in @[@"purr", @"trill", @"chime"]) {
        NSURL *url = [assets URLByAppendingPathComponent:[key stringByAppendingPathExtension:@"wav"]];
        NSSound *sound = [[NSSound alloc] initWithContentsOfURL:url byReference:NO];
        MPCheck(sound.duration > 0, [@"载入音效且可读取时长 " stringByAppendingString:key]);
    }
    NSURL *manual = MPFindFile(resources, @"使用手册.html");
    NSString *html = manual ? [NSString stringWithContentsOfURL:manual encoding:NSUTF8StringEncoding error:NULL] : nil;
    MPCheck([html containsString:@"<svg"] && [html containsString:@"纸箱"] && [html containsString:@"macOS"],
            @"应用包内有含 SVG 与纸箱玩法的 Mac 版手册");
    NSURL *source = MPFindFile(resources, @"tween.js-LICENSE.txt");
    NSString *license = source ? [NSString stringWithContentsOfURL:source encoding:NSUTF8StringEncoding error:NULL] : nil;
    MPCheck([license containsString:@"Permission is hereby granted"] && [license containsString:@"Tween.js"],
            @"应用包保留 Tween.js 许可与署名");
}

static void MPRunFor(NSTimeInterval seconds) {
    NSTimeInterval end = NSProcessInfo.processInfo.systemUptime + seconds;
    while (NSProcessInfo.processInfo.systemUptime < end) {
        @autoreleasepool {
            NSTimeInterval left = MAX(0, end - NSProcessInfo.processInfo.systemUptime);
            [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:MIN(left, .02)]];
            [NSApp updateWindows];
        }
    }
}

static NSView *MPFindView(NSView *root, Class kind, NSString *label) {
    BOOL canUse = kind != NSTextField.class || ([root isKindOfClass:NSTextField.class] && [(NSTextField *)root isEditable]);
    if (canUse && [root isKindOfClass:kind] && [root.accessibilityLabel isEqualToString:label]) return root;
    for (NSView *child in root.subviews) {
        NSView *found = MPFindView(child, kind, label);
        if (found) return found;
    }
    return nil;
}

static void MPSend(NSControl *control) {
    if (!control || !control.target || !control.action) [NSException raise:@"MPSelfTestControl" format:@"控件或对应操作不存在"];
    [NSApp sendAction:control.action to:control.target from:control];
}

static void MPSettingsChecks(MPState *state) {
    __block NSDictionary *saved = nil;
    NSMutableArray *actions = [NSMutableArray array];
    MPSettings *home = [[MPSettings alloc] initWithOptions:state.options journal:state.journal
        save:^(NSDictionary *options) { saved = [options copy]; }
        command:^(NSString *action) { [actions addObject:action]; }];
    @try {
        NSWindow *window = home.window;
        // Order at the back. No call to activate the application or move the system pointer.
        [window orderBack:nil];
        [window.contentView layoutSubtreeIfNeeded];
        MPCheck(window.visible && [window.title containsString:@"猫咪小屋"], @"创建真实 AppKit 配置窗口");
        NSView *content = window.contentView;
        NSSegmentedControl *tabs = (id)MPFindView(content, NSSegmentedControl.class, @"猫咪小屋页面");
        NSTextField *name = (id)MPFindView(content, NSTextField.class, @"猫咪名字");
        NSSlider *size = (id)MPFindView(content, NSSlider.class, @"桌宠大小");
        NSTextField *minutes = (id)MPFindView(content, NSTextField.class, @"专注时长（分钟）");
        NSSwitch *roam = (id)MPFindView(content, NSSwitch.class, @"自主巡视");
        NSButton *save = (id)MPFindView(content, NSButton.class, @"保存设置");
        MPCheck(tabs && name && size && minutes && roam && save, @"可通过辅助功能标签找到设置控件");
        NSImageView *portrait = [home valueForKey:@"portrait"];
        CGFloat oldHeight = NSHeight(portrait.frame);
        NSSwitch *driving = (id)MPFindView(content, NSSwitch.class, @"驾驶模式");
        NSImage *catArt = portrait.image;
        MPCheck(driving && driving.state==NSControlStateValueOff, @"新设置默认关闭驾驶模式");
        driving.state=NSControlStateValueOn; MPSend(driving);
        MPCheck(portrait.image && portrait.image!=catArt && portrait.image.size.width>portrait.image.size.height,
                @"驾驶模式草稿即时预览整车贴图");
        driving.state=NSControlStateValueOff; MPSend(driving);
        name.stringValue = @"  银栗  ";
        size.doubleValue = 235;
        MPSend(size);
        [portrait.superview layoutSubtreeIfNeeded];
        MPCheck([[[home valueForKey:@"previewName"] stringValue] isEqual:@"银栗"] && NSHeight(portrait.frame) > oldHeight,
                @"编辑后预览新昵称与猫咪尺寸");
        tabs.selectedSegment = 1; MPSend(tabs);
        [home refreshJournal:@{@"pets": @7, @"feeds": @4, @"games": @3, @"focusSessions": @2, @"lastFeedText": @"午后"}];
        NSTextField *first = [[home valueForKey:@"counts"] firstObject];
        MPCheck(!first.hiddenOrHasHiddenAncestor && [first.stringValue containsString:@"7"] &&
                [[[home valueForKey:@"lastFeed"] stringValue] isEqual:@"午后"], @"陪伴手帐切换及即时刷新");
        for (NSString *label in @[@"摸摸头", @"喂小鱼", @"丢毛线球", @"使用手册"])
            MPSend((id)MPFindView(content, NSButton.class, label));
        MPCheck([actions isEqual:@[@"pet", @"feed", @"yarn", @"guide"]], @"手帐互动和手册按钮传递预期操作");
        [window makeFirstResponder:nil];
        minutes.stringValue = @"181";
        MPSend(save);
        MPCheck(!saved && window.visible && tabs.selectedSegment == 0, @"非法分钟数保留窗口并定位到设置页");
        [window makeFirstResponder:nil];
        name.stringValue = @" "; minutes.stringValue = @"1";
        MPSend(save);
        MPCheck(!saved && window.visible, @"拒绝空白昵称");
        [window makeFirstResponder:nil];
        name.stringValue = @"  银栗  "; roam.state = NSControlStateValueOff;
        driving.state=NSControlStateValueOn; MPSend(driving);
        MPSend(save);
        MPCheck([saved[@"driving"] boolValue], @"保存驾驶模式开关");
        MPCheck(!window.visible && [saved[@"name"] isEqual:@"银栗"] && [saved[@"size"] integerValue] == 235 &&
                [saved[@"focusMinutes"] integerValue] == 1 && ![saved[@"roam"] boolValue], @"保存有效设置并关闭窗口");
    } @finally { [home close]; }
    state.options = [MPState normalize:saved];
    __block BOOL committed = NO;
    NSMutableArray *drivingActions=[NSMutableArray array];
    MPSettings *draft = [[MPSettings alloc] initWithOptions:state.options journal:state.journal
        save:^(NSDictionary *options) { committed = YES; } command:^(NSString *action) { [drivingActions addObject:action]; }];
    @try {
        [draft.window orderBack:nil];
        NSSegmentedControl *tabs=(id)MPFindView(draft.window.contentView,NSSegmentedControl.class,@"猫咪小屋页面");
        tabs.selectedSegment=1; MPSend(tabs);
        for (NSString *label in @[@"闪灯招呼",@"环屏兜风",@"倒车入位",@"停车休息"])
            MPSend((id)MPFindView(draft.window.contentView,NSButton.class,label));
        MPCheck([drivingActions isEqual:@[@"flash",@"cruise",@"reverse",@"stop"]] && !MPFindView(draft.window.contentView,NSButton.class,@"摸摸头"),
                @"驾驶手帐使用独立车辆操作");
        tabs.selectedSegment=0; MPSend(tabs);
        NSTextField *name = (id)MPFindView(draft.window.contentView, NSTextField.class, @"猫咪名字");
        name.stringValue = @"未保存";
        MPSend((id)MPFindView(draft.window.contentView, NSButton.class, @"取消"));
        MPCheck(!draft.window.visible && !committed && [state.options[@"name"] isEqual:@"银栗"], @"取消编辑保留原设置");
    } @finally { [draft close]; }
}

static void MPStoreChecks(MPState *state, NSURL *dir) {
    NSError *error = nil;
    NSDate *now = [NSDate date];
    [state record:@"pet" at:now]; [state record:@"boxes" at:now]; [state record:@"focus-complete" at:now];
    MPCheck([state save:&error], @"第一次保存到独立临时目录");
    [state record:@"feed" at:now];
    MPCheck([state save:&error], @"第二次保存并轮换好备份");
    MPState *again = [[MPState alloc] initWithDirectory:dir];
    NSDictionary *journal = again.journal;
    MPCheck(!again.recovered && [again.options[@"driving"] boolValue] && [again.options[@"name"] isEqual:@"银栗"] && [again.options[@"size"] integerValue] == 235 &&
            [journal[@"pets"] integerValue] == 1 && [journal[@"feeds"] integerValue] == 1 &&
            [journal[@"games"] integerValue] == 1 && [journal[@"focusSessions"] integerValue] == 1 &&
            ![journal[@"lastFeedText"] isEqual:@"还没喂过小鱼"], @"重载独立存档中的偏好、四项计数和投喂时间");
    NSURL *primary = [dir URLByAppendingPathComponent:@"state.json"];
    MPCheck([@"{" writeToURL:primary atomically:YES encoding:NSUTF8StringEncoding error:&error], @"在测试目录制造损坏存档");
    MPState *backup = [[MPState alloc] initWithDirectory:dir];
    MPCheck(backup.recovered && [backup.options[@"name"] isEqual:@"银栗"] && [backup.journal[@"pets"] integerValue] == 1 &&
            [backup.journal[@"feeds"] integerValue] == 0, @"主存档损坏时恢复到上一次有效备份");
}

static void MPMigrationChecks(NSURL *directory) {
    NSDictionary *history = @{@"pets": @19, @"feeds": @5, @"games": @7, @"focusSessions": @2, @"lastFeed": @1700000000};
    NSError *error = nil;
    for (NSString *oldName in @[@"雾爪", @"杏仁"]) {
        NSURL *folder = [directory URLByAppendingPathComponent:oldName isDirectory:YES];
        MPCheck([NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:NO attributes:nil error:&error],
                @"创建独立的旧版存档目录");
        NSURL *file = [folder URLByAppendingPathComponent:@"state.json"];
        NSDictionary *old = @{@"version": @1, @"options": @{@"name":oldName, @"size": @202, @"sound": @YES}, @"journal":history};
        NSData *data = [NSJSONSerialization dataWithJSONObject:old options:0 error:&error];
        MPCheck(data && [data writeToURL:file options:NSDataWritingAtomic error:&error], @"写入 1.0.0 格式的测试存档");
        MPState *loaded = [[MPState alloc] initWithDirectory:folder];
        NSString *expected = [oldName isEqual:@"雾爪"] ? @"盖" : oldName;
        MPCheck([loaded.options[@"name"] isEqual:expected] && [loaded.options[@"size"] isEqual:@202] &&
                [loaded.options[@"sound"] boolValue] && ![loaded.options[@"driving"] boolValue], [@"读取旧名字和个性设置 · " stringByAppendingString:oldName]);
        MPCheck([loaded save:&error], @"保存升级后的档案");
        NSDictionary *saved = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:file] options:0 error:&error];
        MPCheck([saved[@"version"] isEqual:@2] && [saved[@"options"][@"name"] isEqual:expected] &&
                [saved[@"journal"] isEqual:history], @"升级保存完整保留四项手帐计数和投喂时间");
        if ([oldName isEqual:@"雾爪"]) {
            NSMutableDictionary *options = [loaded.options mutableCopy];
            options[@"name"] = @"雾爪";
            loaded.options = [MPState normalize:options];
            MPCheck([loaded save:&error], @"保存用户主动改回的旧昵称");
            MPState *reopened = [[MPState alloc] initWithDirectory:folder];
            MPCheck([reopened.options[@"name"] isEqual:@"雾爪"], @"新格式重启后仍保留用户主动恢复的旧昵称");
        }
    }
}

static NSWindow *MPWindowWithContent(Class viewClass) {
    for (NSWindow *window in NSApp.windows)
        if (window.visible && [window.contentView isKindOfClass:viewClass]) return window;
    return nil;
}

static void MPCatChecks(NSDictionary *options) {
    MPCat *cat = [[MPCat alloc] initWithOptions:options command:^(NSString *action) {} menu:^{}];
    @try {
        [cat rehome]; [cat setVisible:YES];
        MPRunFor(.10);
        NSWindow *panel = MPWindowWithContent(MPCatView.class);
        MPCatView *view = (id)panel.contentView;
        MPCheck(cat.visible && panel && !panel.opaque && !panel.canBecomeKeyWindow,
                @"猫咪以透明、不可抢键盘焦点的真实面板显示");
        [cat act:@"sleep"];
        MPCheck(cat.sleeping && view.motion == MPSleep, @"睡眠操作进入睡姿");
        [cat act:@"wake"]; MPCheck(!cat.sleeping && view.motion == MPSit, @"唤醒恢复坐姿");
        [cat act:@"boxes"];
        NSMutableIndexSet *boxes = [NSMutableIndexSet indexSet];
        for (CGFloat y = 2; y < NSHeight(view.bounds); y += 5) {
            for (CGFloat x = 2; x < NSWidth(view.bounds); x += 5) {
                NSInteger index = [view boxAt:NSMakePoint(x, y)];
                if (index >= 0 && index < 3) [boxes addIndex:(NSUInteger)index];
            }
        }
        MPCheck(view.motion == MPBoxes && boxes.count == 3, @"纸箱游戏已进入，三个箱子的可选区域均存在");
        [cat setPassThrough:YES];
        MPCheck(panel.ignoresMouseEvents && view.motion != MPBoxes, @"整猫穿透设置面板标志并结束纸箱互动");
        [cat setPassThrough:NO];
        [cat act:@"yarn"];
        NSWindow *toy = MPWindowWithContent(MPYarnView.class);
        NSPoint start = toy.frame.origin;
        MPCheck(toy && toy.ignoresMouseEvents && view.motion == MPYarn, @"毛线球使用独立穿透面板显示");
        MPRunFor(.32);
        MPCheck(toy.visible && !NSEqualPoints(start, toy.frame.origin) && view.elapsed > 0,
                @"短时运行实际计时器后毛线球位置和角色动画时间均推进");
        [cat setVisible:NO];
        MPCheck(!cat.visible && !panel.visible && !toy.visible, @"隐藏猫咪时一并收起毛线球");
        [cat setVisible:YES]; [cat rehome];
        MPCheck(cat.visible && panel.visible, @"重新显示并召回主屏");
    } @finally { [cat invalidate]; }
}

static void MPDrivingChecks(MPState *state) {
    NSInteger games=[state.journal[@"games"] integerValue], pets=[state.journal[@"pets"] integerValue];
    for (NSString *action in @[@"flash",@"cruise",@"reverse",@"stop"]) [state record:action at:NSDate.date];
    MPCheck([state.journal[@"games"] integerValue]==games+2 && [state.journal[@"pets"] integerValue]==pets,
            @"只有兜风与倒车计入游戏");
    NSMutableArray *gestures=[NSMutableArray array];
    MPCat *cat=[[MPCat alloc] initWithOptions:state.options command:^(NSString *action){[gestures addObject:action];} menu:^{}];
    @try {
        [cat rehome]; [cat setVisible:YES];
        NSWindow *panel=MPWindowWithContent(MPCatView.class);
        MPCatView *view=(id)panel.contentView;
        MPCheck(view.driving && view.motion==MPDriveIdle, @"驾驶模式启动时原地停车");
        // Dispatch to this real NSView only. No global event injection or cursor movement.
        for (int pass=0;pass<2;pass++) {
            for (int click=1;click<=pass+1;click++) {
                NSEvent *e=[NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:NSZeroPoint modifierFlags:0
                        timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:panel.windowNumber context:nil
                        eventNumber:click clickCount:click pressure:1];
                [view mouseDown:e]; [view mouseUp:e];
            }
            MPRunFor(NSEvent.doubleClickInterval+.05);
        }
        MPCheck([gestures isEqual:@[@"flash",@"cruise"]], @"驾驶单击只闪灯，双击只兜风");
        [cat act:@"flash"];
        MPCheck(view.headlights,@"闪灯起始时前灯亮起");
        [cat act:@"pet"]; MPCheck(view.motion==MPDriveIdle,@"驾驶模式忽略普通抚摸命令");
        [cat act:@"cruise"];
        NSRect area=panel.screen.visibleFrame, initial=panel.frame;
        CGFloat left=NSMinX(area), right=NSMaxX(area)-NSWidth(initial);
        CGFloat bottom=NSMinY(area), top=NSMaxY(area)-NSHeight(initial);
        NSPoint start=initial.origin, expected=start;
        CGFloat gaps[]={start.x-left,top-start.y,right-start.x,start.y-bottom};
        int side=0;
        for(int j=1;j<4;j++) if(gaps[j]<gaps[side]) side=j;
        if(side==0) expected.x=left; else if(side==1) expected.y=top;
        else if(side==2) expected.x=right; else expected.y=bottom;
        unsigned cornerMask=0; BOOL inBounds=YES;
        NSPoint corners[]={{left,bottom},{left,top},{right,top},{right,bottom}};
        for(int i=0;i<16000 && view.motion==MPDriveCruise;i++) {
            [cat advanceDrive:.05]; [cat refresh];
            NSPoint p=panel.frame.origin;
            if(p.x<left-1 || p.x>right+1 || p.y<bottom-1 || p.y>top+1) inBounds=NO;
            for(int j=0;j<4;j++) if(hypot(p.x-corners[j].x,p.y-corners[j].y)<18) cornerMask |= 1u<<j;
        }
        MPCheck(inBounds && cornerMask==15 && view.motion==MPDriveIdle &&
                hypot(panel.frame.origin.x-expected.x,panel.frame.origin.y-expected.y)<2,
                @"在实际显示器工作区走完四角并准确回到最近的上路点");
        [cat act:@"reverse"];
        NSWindow *space=MPWindowWithContent(MPParkingView.class);
        MPCheck(space && space.ignoresMouseEvents && view.motion==MPDriveReverse, @"倒车显示独立穿透车位");
        CGFloat target=NSMidX(space.frame), startX=NSMidX(panel.frame), furthest=fabs(startX-target);
        for(int i=0;i<500 && view.motion==MPDriveReverse;i++) {
            [cat advanceDrive:.05]; [cat refresh]; furthest=MAX(furthest,fabs(NSMidX(panel.frame)-target));
        }
        MPCheck(view.motion==MPDriveIdle && !space.visible && furthest>fabs(startX-target)+12 &&
                fabs(NSMidX(panel.frame)-target)<2,@"先前进腾位，然后倒回标记位置");
        [cat act:@"cruise"]; [cat setFocus:YES]; [cat act:@"cruise"];
        MPCheck(view.motion==MPDriveIdle,@"专注期间停车"); [cat setFocus:NO];
        [cat act:@"cruise"]; [cat act:@"stop"]; MPCheck(view.motion==MPDriveIdle,@"手动中止行驶");
        [cat act:@"reverse"]; [cat setVisible:NO]; [cat setVisible:YES];
        MPCheck(!space.visible && view.motion==MPDriveIdle,@"隐藏收起车位并终止路线");
        [cat act:@"cruise"]; [cat setPassThrough:YES];
        MPCheck(view.motion==MPDriveIdle && panel.ignoresMouseEvents,@"开启鼠标穿透时停车"); [cat setPassThrough:NO];
        [cat act:@"cruise"]; [cat rehome]; MPCheck(view.motion==MPDriveIdle,@"召回时停车");
        NSMutableDictionary *normal=[state.options mutableCopy]; normal[@"driving"]=@NO;
        [cat act:@"reverse"]; [cat applyOptions:normal]; [cat act:@"pet"];
        MPCheck(!space.visible && !view.driving && view.motion==MPPet,@"切回普通模式后中止倒车并恢复摸头");
    } @finally { [cat invalidate]; }
}

int MPSelfTest(void) {
    MPAssertions = 0;
    NSString *leaf = [@"Mistpaw-self-test-" stringByAppendingString:NSUUID.UUID.UUIDString];
    NSURL *dir = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:leaf isDirectory:YES];
    BOOL created = NO;
    int code = 1;
    @try {
        MPCheck(NSThread.isMainThread && NSApp && NSScreen.screens.count, @"已连接 macOS 图形会话并在主线程运行");
        MPResources();
        NSError *error = nil;
        created = [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:NO attributes:nil error:&error];
        MPCheck(created, @"建立本次自测专用的唯一临时目录");
        MPState *state = [[MPState alloc] initWithDirectory:dir];
        MPCheck([state.options[@"name"] isEqual:@"盖"], @"新存档的猫咪默认名为盖");
        MPMigrationChecks(dir);
        MPSettingsChecks(state);
        MPStoreChecks(state, dir);
        NSMutableDictionary *normal = [state.options mutableCopy];
        normal[@"driving"] = @NO;
        MPCatChecks(normal);
        MPDrivingChecks(state);
        code = 0;
    } @catch (NSException *exception) {
        fprintf(stdout, "ERROR %s\n", exception.reason.UTF8String ?: "Objective-C exception");
    } @finally {
        if (created && ![NSFileManager.defaultManager removeItemAtURL:dir error:NULL]) {
            fprintf(stdout, "FAIL 清理本次自测的临时目录 %s\n", dir.path.UTF8String);
            code = 1;
        }
    }
    fprintf(stdout, "%s %lu 项通过\n", code == 0 ? "OK" : "FAILED", (unsigned long)MPAssertions);
    fflush(stdout);
    return code;
}
