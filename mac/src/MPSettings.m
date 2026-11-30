#import "MPSettings.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static NSColor *MPColor(unsigned rgb) {
    return [NSColor colorWithSRGBRed:((rgb >> 16) & 255) / 255.0
                               green:((rgb >> 8) & 255) / 255.0
                                blue:(rgb & 255) / 255.0 alpha:1];
}

static void MPFrame(NSView *view, CGFloat x, CGFloat y, CGFloat w, CGFloat h) {
    NSRect rect = NSMakeRect(round(x), round(y), MAX(0, round(w)), MAX(0, round(h)));
    if (!NSEqualRects(view.frame, rect)) view.frame = rect;
}

static NSTextField *MPLabel(NSString *text, CGFloat points, NSFontWeight weight, unsigned color) {
    NSTextField *label = [NSTextField labelWithString:text];
    label.font = [NSFont systemFontOfSize:points weight:weight];
    label.textColor = MPColor(color);
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.maximumNumberOfLines = 1;
    return label;
}

static void MPSurface(NSView *view, unsigned fill, CGFloat radius) {
    view.wantsLayer = YES;
    view.layer.backgroundColor = MPColor(fill).CGColor;
    view.layer.cornerRadius = radius;
    view.layer.masksToBounds = radius > 0;
}

static NSImage *MPPortrait(NSString *pose) {
    NSURL *assets = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"assets" isDirectory:YES];
    NSURL *file = [assets URLByAppendingPathComponent:[pose stringByAppendingPathExtension:@"png"]];
    return [[NSImage alloc] initWithContentsOfURL:file];
}

@interface MPSettingsView : NSView
@property(nonatomic, copy) void (^position)(MPSettingsView *);
@end

@implementation MPSettingsView
- (BOOL)isFlipped { return YES; }
- (void)setPosition:(void (^)(MPSettingsView *))position {
    _position = [position copy];
    self.needsLayout = YES;
}
- (void)layout {
    [super layout];
    if (self.position) self.position(self);
}
@end

@interface MPMoonView : MPSettingsView
@end

@implementation MPMoonView
- (void)drawRect:(NSRect)dirty {
    [super drawRect:dirty];
    CGFloat w = NSWidth(self.bounds), h = NSHeight(self.bounds);
    [MPColor(0xE5C484) setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(w - 135, 12, 95, 95)] fill];
    [MPColor(0x7E9F85) setStroke];
    NSBezierPath *lines = [NSBezierPath bezierPath];
    lines.lineWidth = .75;
    for (int i = 0; i < 3; i++) {
        [lines moveToPoint:NSMakePoint(w - 184, h - 14 + i * 6)];
        [lines curveToPoint:NSMakePoint(w - 38, h - 22 + i * 6)
               controlPoint1:NSMakePoint(w - 129, h - 55 + i * 6)
               controlPoint2:NSMakePoint(w - 88, h + i * 6)];
    }
    for (int i = 0; i < 2; i++) {
        CGFloat x = w - 170 + i * 24, y = 25 + i * 22, r = 3 - i;
        [lines moveToPoint:NSMakePoint(x - r, y)]; [lines lineToPoint:NSMakePoint(x + r, y)];
        [lines moveToPoint:NSMakePoint(x, y - r)]; [lines lineToPoint:NSMakePoint(x, y + r)];
    }
    [lines stroke];
}
@end

@interface MPPawMark : MPSettingsView
@end

@implementation MPPawMark
- (void)drawRect:(NSRect)dirty {
    [super drawRect:dirty];
    [MPColor(0xF3CF88) setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(10, 18, 17, 12)] fill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(6, 12, 5, 7)] fill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(12, 7, 5, 8)] fill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(20, 7, 5, 8)] fill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(26, 12, 5, 7)] fill];
}
@end

@interface MPSettings () <NSTextFieldDelegate, NSWindowDelegate>
@property(nonatomic, copy) NSDictionary *original;
@property(nonatomic, copy) void (^saveOptions)(NSDictionary *);
@property(nonatomic, copy) void (^sendCommand)(NSString *);
@property(nonatomic, strong) NSRunningApplication *returnTo;
@property(nonatomic, strong) NSSegmentedControl *tabs;
@property(nonatomic, strong) NSMutableArray<NSScrollView *> *pages;
@property(nonatomic, strong) NSTextField *nameField, *minutesField, *previewName, *sizeValue, *errorLabel, *lastFeed;
@property(nonatomic, strong) NSImageView *portrait;
@property(nonatomic, strong) NSSlider *sizeSlider;
@property(nonatomic, strong) NSSegmentedControl *activity;
@property(nonatomic, strong) NSSwitch *roam, *bubbles, *sound, *topmost, *driving;
@property(nonatomic, strong) NSImage *catPreview, *carPreview;
@property(nonatomic, strong) NSMutableArray<NSTextField *> *counts;
@end

@implementation MPSettings

- (instancetype)initWithOptions:(NSDictionary *)options journal:(NSDictionary *)journal
                           save:(void (^)(NSDictionary *))save command:(void (^)(NSString *))command {
    NSRect visible = (NSScreen.mainScreen ?: NSScreen.screens.firstObject).visibleFrame;
    CGFloat width = visible.size.width > 0 ? MIN(696, MAX(300, visible.size.width - 36)) : 696;
    CGFloat height = visible.size.height > 0 ? MIN(740, MAX(300, visible.size.height - 74)) : 740;
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, width, height)
                                                  styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                            NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                                    backing:NSBackingStoreBuffered defer:NO];
    if ((self = [super initWithWindow:window])) {
        _original = [options copy];
        _saveOptions = [save copy];
        _sendCommand = [command copy];
        _counts = [NSMutableArray array];
        _pages = [NSMutableArray array];
        window.title = @"盖 · 猫咪小屋";
        window.contentMinSize = NSMakeSize(MIN(468, width), MIN(360, height));
        window.releasedWhenClosed = NO;
        window.delegate = self;
        window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
        [self buildWindowWithSize:NSMakeSize(width, height)];
        [self updatePreview:nil];
        [self refreshJournal:journal];
        [window center];
    }
    return self;
}

- (NSButton *)button:(NSString *)title action:(SEL)action {
    NSButton *button = [NSButton buttonWithTitle:title target:self action:action];
    button.bezelStyle = NSBezelStyleRounded;
    [button setAccessibilityLabel:title];
    return button;
}

- (void)buildWindowWithSize:(NSSize)size {
    MPSettingsView *root = [[MPSettingsView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
    MPSurface(root, 0xF8F6EF, 0);
    self.window.contentView = root;
    MPPawMark *mark = [MPPawMark new]; MPSurface(mark, 0x244B3A, 10);
    NSTextField *title = MPLabel(@"猫咪小屋", 22, NSFontWeightSemibold, 0x223A2F);
    NSButton *help = [self button:@"使用手册" action:@selector(quickAction:)];
    help.identifier = @"guide";
    self.tabs = [NSSegmentedControl segmentedControlWithLabels:@[@"生活设置", @"陪伴手帐"]
                                                   trackingMode:NSSegmentSwitchTrackingSelectOne
                                                         target:self action:@selector(selectTab:)];
    self.tabs.segmentStyle = NSSegmentStyleRounded;
    self.tabs.selectedSegment = 0;
    [self.tabs setAccessibilityLabel:@"猫咪小屋页面"];
    NSView *topRule = [NSView new]; MPSurface(topRule, 0xD9DED2, 0);
    NSView *footer = [NSView new]; MPSurface(footer, 0xFFFEF9, 0);
    NSView *bottomRule = [NSView new]; MPSurface(bottomRule, 0xDBDED2, 0);
    self.errorLabel = MPLabel(@"", 12, NSFontWeightMedium, 0x943E24);
    self.errorLabel.maximumNumberOfLines = 2;
    self.errorLabel.lineBreakMode = NSLineBreakByWordWrapping;
    NSButton *cancel = [self button:@"取消" action:@selector(discard:)];
    cancel.keyEquivalent = @"\033";
    NSButton *save = [self button:@"保存设置" action:@selector(commit:)];
    save.keyEquivalent = @"\r";
    self.window.defaultButtonCell = (NSButtonCell *)save.cell;
    for (NSView *v in @[mark, title, help, self.tabs, topRule, footer, bottomRule, self.errorLabel, cancel, save])
        [root addSubview:v];

    for (MPSettingsView *doc in @[[self settingsDocument], [self journalDocument]]) {
        NSScrollView *scroll = [NSScrollView new];
        scroll.drawsBackground = NO;
        scroll.hasVerticalScroller = YES;
        scroll.autohidesScrollers = YES;
        scroll.hasHorizontalScroller = NO;
        scroll.horizontalScrollElasticity = NSScrollElasticityNone;
        scroll.documentView = doc;
        [self.pages addObject:scroll];
        [root addSubview:scroll];
    }
    self.pages[1].hidden = YES;
    __weak MPSettings *weakSelf = self;
    root.position = ^(MPSettingsView *host) {
        MPSettings *owner = weakSelf;
        CGFloat w = NSWidth(host.bounds), h = NSHeight(host.bounds), footerH = 52;
        MPFrame(mark, 22, 13, 36, 36);
        MPFrame(title, 68, 15, w - 204, 32);
        MPFrame(help, w - 112, 15, 93, 28);
        MPFrame(owner.tabs, 21, 59, 188, 27);
        MPFrame(topRule, 0, 92, w, 1);
        for (NSScrollView *scroll in owner.pages) {
            MPFrame(scroll, 0, 93, w, h - 93 - footerH);
            [scroll tile];
            NSView *doc = scroll.documentView;
            [doc setFrameSize:NSMakeSize(scroll.contentSize.width, NSHeight(doc.frame))];
        }
        MPFrame(footer, 0, h - footerH, w, footerH);
        MPFrame(bottomRule, 0, h - footerH, w, 1);
        MPFrame(owner.errorLabel, 22, h - 43, w - 226, 34);
        MPFrame(cancel, w - 191, h - 39, 68, 27);
        MPFrame(save, w - 119, h - 39, 101, 27);
    };
    root.needsLayout = YES;
    [root layoutSubtreeIfNeeded];
    self.window.initialFirstResponder = self.tabs;
}

// Each page has a flipped document view so (0, 0) remains the top when it is scrolled.
- (MPSettingsView *)newPageDocument { return [[MPSettingsView alloc] initWithFrame:NSMakeRect(0, 0, 620, 1)]; }

- (void)addBlock:(NSView *)block document:(MPSettingsView *)doc y:(CGFloat)y height:(CGFloat)height {
    MPFrame(block, 21, y, NSWidth(doc.bounds) - 42, height);
    block.autoresizingMask = NSViewWidthSizable;
    [doc addSubview:block];
}

- (MPSettingsView *)card:(MPSettingsView *)doc title:(NSString *)title y:(CGFloat *)y rowHeights:(NSArray<NSNumber *> *)heights {
    *y += 17;
    [self addBlock:MPLabel(title, 16, NSFontWeightSemibold, 0x263C30) document:doc y:*y height:23];
    *y += 28;
    CGFloat h = 0; for (NSNumber *n in heights) h += n.doubleValue;
    MPSettingsView *card = [MPSettingsView new];
    MPSurface(card, 0xFFFEF9, 9);
    card.layer.borderColor = MPColor(0xD9DED2).CGColor;
    card.layer.borderWidth = 1;
    [self addBlock:card document:doc y:*y height:h];
    *y += h;
    return card;
}

- (MPSettingsView *)preview {
    MPMoonView *hero = [MPMoonView new]; MPSurface(hero, 0x244B3A, 13);
    NSTextField *tag = MPLabel(@"桌面预览", 11, NSFontWeightSemibold, 0xEED296);
    self.previewName = MPLabel(@"", 25, NSFontWeightSemibold, 0xFFFEF6);
    NSTextField *breed = MPLabel(@"银黑虎斑  ·  长毛", 12, NSFontWeightRegular, 0xCDDDCD);
    self.portrait = [NSImageView new];
    self.catPreview = MPPortrait(@"sit");
    self.carPreview = MPPortrait(@"drive");
    self.portrait.image = self.catPreview;
    self.portrait.imageScaling = NSImageScaleProportionallyUpOrDown;
    self.portrait.imageAlignment = NSImageAlignBottom;
    [self.portrait setAccessibilityLabel:@"银黑长毛猫，大小预览"];
    for (NSView *v in @[tag, self.previewName, breed, self.portrait]) [hero addSubview:v];
    __weak MPSettings *weakSelf = self;
    hero.position = ^(MPSettingsView *v) {
        MPSettings *owner = weakSelf;
        CGFloat w = NSWidth(v.bounds), h = NSHeight(v.bounds);
        MPFrame(tag, 20, 20, w - 190, 19);
        MPFrame(owner.previewName, 19, 40, w - 190, 36);
        MPFrame(breed, 20, 82, w - 190, 19);
        CGFloat ph = 65 + (owner.sizeSlider.doubleValue - 100) * .31;
        BOOL driving = owner.driving.state == NSControlStateValueOn;
        CGFloat pw = ph * (driving ? 1.60 : 1.25);
        MPFrame(owner.portrait, w - 16 - pw, h - ph - 3, pw, ph);
    };
    return hero;
}

- (void)formRow:(MPSettingsView *)card y:(CGFloat)y title:(NSString *)title hint:(NSString *)hint
          editor:(NSView *)editor toggle:(BOOL)toggle {
    MPSettingsView *row = [MPSettingsView new];
    MPFrame(row, 0, y, NSWidth(card.bounds), 58);
    row.autoresizingMask = NSViewWidthSizable;
    [card addSubview:row];
    NSTextField *label = MPLabel(title, 13, NSFontWeightSemibold, 0x243A2F);
    NSTextField *note = MPLabel(hint, 11, NSFontWeightRegular, 0x566258);
    note.toolTip = hint;
    [editor setAccessibilityLabel:title];
    [editor setAccessibilityHelp:hint];
    [row addSubview:label]; [row addSubview:note]; [row addSubview:editor];
    NSView *rule = [NSView new]; MPSurface(rule, 0xDEE2D8, 0);
    if (y > 0) [row addSubview:rule];
    row.position = ^(MPSettingsView *v) {
        CGFloat w = NSWidth(v.bounds);
        CGFloat controlW = toggle ? 44 : MIN(218, w * .40);
        CGFloat textW = w - controlW - 46;
        MPFrame(label, 15, 8, textW, 21);
        MPFrame(note, 15, 31, textW, 17);
        MPFrame(editor, w - 15 - controlW, 15, controlW, 28);
        MPFrame(rule, 15, 0, w - 30, 1);
    };
}

- (NSSwitch *)toggle:(MPSettingsView *)card y:(CGFloat)y title:(NSString *)name hint:(NSString *)hint key:(NSString *)key {
    NSSwitch *control = [NSSwitch new];
    control.state = [self.original[key] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    [self formRow:card y:y title:name hint:hint editor:control toggle:YES];
    return control;
}

- (MPSettingsView *)settingsDocument {
    MPSettingsView *doc = [self newPageDocument];
    CGFloat y = 16;
    [self addBlock:[self preview] document:doc y:y height:120];
    y += 120;
    MPSettingsView *look = [self card:doc title:@"外观" y:&y rowHeights:@[@58, @58, @58]];
    self.nameField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.nameField.stringValue = self.original[@"name"] ?: @"盖";
    self.nameField.delegate = self;
    self.nameField.bezelStyle = NSTextFieldRoundedBezel;
    [self formRow:look y:0 title:@"猫咪名字" hint:@"给它起一个你习惯叫的名字。" editor:self.nameField toggle:NO];
    MPSettingsView *size = [MPSettingsView new];
    self.sizeSlider = [NSSlider sliderWithValue:[self.original[@"size"] doubleValue] minValue:100 maxValue:260
                                         target:self action:@selector(updatePreview:)];
    self.sizeSlider.continuous = YES;
    [self.sizeSlider setAccessibilityLabel:@"桌宠大小"];
    self.sizeValue = MPLabel(@"", 13, NSFontWeightSemibold, 0x2B513C);
    self.sizeValue.alignment = NSTextAlignmentRight;
    [size addSubview:self.sizeSlider]; [size addSubview:self.sizeValue];
    __weak MPSettings *weakSelf = self;
    size.position = ^(MPSettingsView *v) {
        MPSettings *owner = weakSelf;
        MPFrame(owner.sizeSlider, 0, 3, NSWidth(v.bounds) - 39, 23);
        MPFrame(owner.sizeValue, NSWidth(v.bounds) - 36, 4, 36, 21);
    };
    [self formRow:look y:58 title:@"桌宠大小" hint:@"猫咪高度，可设为 100 至 260 点。" editor:size toggle:NO];
    self.driving = [self toggle:look y:116 title:@"驾驶模式" hint:@"换上座驾，双击出发。保存后生效。" key:@"driving"];
    self.driving.target = self; self.driving.action = @selector(updatePreview:);
    MPSettingsView *habits = [self card:doc title:@"日常习惯" y:&y rowHeights:@[@58, @58, @58, @58, @58]];
    self.roam = [self toggle:habits y:0 title:@"自主巡视" hint:@"让它偶尔离开原地，在桌面散步。" key:@"roam"];
    self.activity = [NSSegmentedControl segmentedControlWithLabels:@[@"悠闲", @"日常", @"活泼"]
                                                       trackingMode:NSSegmentSwitchTrackingSelectOne target:nil action:NULL];
    self.activity.segmentStyle = NSSegmentStyleRounded;
    self.activity.selectedSegment = MAX(0, MIN(2, [self.original[@"activity"] integerValue]));
    [self formRow:habits y:58 title:@"活动频率" hint:@"选择猫咪平时活动的节奏。" editor:self.activity toggle:NO];
    self.bubbles = [self toggle:habits y:116 title:@"对话气泡" hint:@"显示猫咪在身边的小声回应。" key:@"bubbles"];
    self.sound = [self toggle:habits y:174 title:@"互动音效" hint:@"互动时播放短音效。" key:@"sound"];
    self.topmost = [self toggle:habits y:232 title:@"保持置顶" hint:@"让猫咪显示在普通窗口上方。" key:@"topmost"];
    MPSettingsView *focus = [self card:doc title:@"专注陪伴" y:&y rowHeights:@[@58]];
    MPSettingsView *duration = [MPSettingsView new];
    self.minutesField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.minutesField.stringValue = [self.original[@"focusMinutes"] stringValue] ?: @"25";
    self.minutesField.bezelStyle = NSTextFieldRoundedBezel;
    [self.minutesField setAccessibilityLabel:@"专注时长（分钟）"];
    NSTextField *unit = MPLabel(@"分钟", 12, NSFontWeightRegular, 0x566258);
    [duration addSubview:self.minutesField]; [duration addSubview:unit];
    duration.position = ^(MPSettingsView *v) {
        MPSettings *owner = weakSelf;
        MPFrame(owner.minutesField, 0, 1, NSWidth(v.bounds) - 42, 25);
        MPFrame(unit, NSWidth(v.bounds) - 33, 5, 32, 20);
    };
    [self formRow:focus y:0 title:@"专注时长" hint:@"每次陪伴计时可设为 1 至 180 分钟。" editor:duration toggle:NO];
    [doc setFrameSize:NSMakeSize(NSWidth(doc.frame), y + 20)];
    return doc;
}

- (void)ledgerRow:(MPSettingsView *)card y:(CGFloat)y label:(NSString *)label value:(NSTextField *)value {
    MPSettingsView *row = [MPSettingsView new];
    MPFrame(row, 0, y, NSWidth(card.bounds), 44);
    row.autoresizingMask = NSViewWidthSizable;
    [card addSubview:row];
    NSTextField *title = MPLabel(label, 13, NSFontWeightMedium, 0x263D30);
    value.alignment = NSTextAlignmentRight;
    [row addSubview:title]; [row addSubview:value];
    NSView *rule = [NSView new]; MPSurface(rule, 0xDEE2D8, 0);
    if (y > 0) [row addSubview:rule];
    row.position = ^(MPSettingsView *v) {
        CGFloat w = NSWidth(v.bounds);
        MPFrame(title, 15, 12, 110, 20);
        MPFrame(value, 128, 10, w - 143, 24);
        MPFrame(rule, 15, 0, w - 30, 1);
    };
}

- (MPSettingsView *)journalDocument {
    MPSettingsView *doc = [self newPageDocument];
    CGFloat y = 16;
    MPSettingsView *cover = [MPSettingsView new];
    MPSurface(cover, 0xE8EBDD, 12);
    NSTextField *title = MPLabel(@"陪伴记录", 22, NSFontWeightSemibold, 0x294B36);
    NSTextField *subtitle = MPLabel(@"从第一次摸头开始，记下你们的小日常。", 12, NSFontWeightRegular, 0x536155);
    NSImageView *sleep = [NSImageView new];
    sleep.image = MPPortrait(@"sleep"); sleep.imageScaling = NSImageScaleProportionallyUpOrDown;
    [cover addSubview:title]; [cover addSubview:subtitle]; [cover addSubview:sleep];
    cover.position = ^(MPSettingsView *v) {
        CGFloat w = NSWidth(v.bounds);
        MPFrame(title, 18, 20, w - 168, 32);
        MPFrame(subtitle, 18, 60, w - 155, 20);
        MPFrame(sleep, w - 143, 6, 128, 88);
    };
    [self addBlock:cover document:doc y:y height:100]; y += 100;
    MPSettingsView *ledger = [self card:doc title:@"累计陪伴" y:&y rowHeights:@[@44, @44, @44, @44, @44]];
    NSArray *labels = @[@"摸头次数", @"投喂次数", @"游戏次数", @"完成专注"];
    for (NSUInteger i = 0; i < labels.count; i++) {
        NSTextField *value = MPLabel(@"", 16, NSFontWeightSemibold, 0x2A513C);
        [self.counts addObject:value]; [self ledgerRow:ledger y:i * 44 label:labels[i] value:value];
    }
    self.lastFeed = MPLabel(@"", 13, NSFontWeightRegular, 0x566258);
    [self ledgerRow:ledger y:176 label:@"最近投喂" value:self.lastFeed];
    BOOL driving = [self.original[@"driving"] boolValue];
    NSArray *titles = driving ? @[@"闪灯招呼", @"环屏兜风", @"倒车入位", @"停车休息"] : @[@"摸摸头", @"喂小鱼", @"丢毛线球"];
    NSArray *actions = driving ? @[@"flash", @"cruise", @"reverse", @"stop"] : @[@"pet", @"feed", @"yarn"];
    MPSettingsView *play = [self card:doc title:driving ? @"开车去兜风" : @"和它玩一会儿" y:&y rowHeights:@[driving ? @88 : @56]];
    for (NSUInteger i = 0; i < titles.count; i++) {
        NSButton *button = [self button:titles[i] action:@selector(quickAction:)];
        button.identifier = actions[i];
        NSUInteger columns = driving ? 2 : 3;
        MPFrame(button, 13 + (i % columns) * 98, 12 + (i / columns) * 36, 93, 27);
        [play addSubview:button];
    }
    [doc setFrameSize:NSMakeSize(NSWidth(doc.frame), y + 20)];
    return doc;
}

- (void)refreshJournal:(NSDictionary *)journal {
    NSArray *keys = @[@"pets", @"feeds", @"games", @"focusSessions"];
    for (NSUInteger i = 0; i < self.counts.count; i++) {
        NSNumber *count = journal[keys[i]] ?: @0;
        self.counts[i].stringValue = [NSString stringWithFormat:@"%@ 次",
            [NSNumberFormatter localizedStringFromNumber:count numberStyle:NSNumberFormatterDecimalStyle]];
    }
    NSString *last = journal[@"lastFeedText"];
    self.lastFeed.stringValue = last.length ? last : @"还没喂过小鱼";
}

- (void)selectTab:(id)sender {
    self.pages[0].hidden = self.tabs.selectedSegment != 0;
    self.pages[1].hidden = self.tabs.selectedSegment != 1;
    [self.window recalculateKeyViewLoop];
}

- (void)controlTextDidChange:(NSNotification *)notification {
    if (notification.object == self.nameField) [self updatePreview:nil];
}

- (void)updatePreview:(id)sender {
    NSString *name = [self.nameField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    self.previewName.stringValue = name.length ? name : @"盖";
    BOOL driving = self.driving.state == NSControlStateValueOn;
    self.portrait.image = driving ? self.carPreview : self.catPreview;
    [self.portrait setAccessibilityLabel:driving ? @"驾驶模式座驾预览" : @"银黑长毛猫，大小预览"];
    self.previewName.toolTip = self.previewName.stringValue;
    self.sizeValue.integerValue = (NSInteger)lround(self.sizeSlider.doubleValue);
    self.portrait.superview.needsLayout = YES;
}

- (void)quickAction:(NSButton *)button { if (self.sendCommand) self.sendCommand(button.identifier); }

- (void)invalid:(NSTextField *)field message:(NSString *)message {
    self.errorLabel.stringValue = message;
    self.tabs.selectedSegment = 0;
    [self selectTab:nil];
    [field scrollRectToVisible:field.bounds];
    [self.window makeFirstResponder:field];
    [field selectText:nil];
    NSAccessibilityPostNotification(self.errorLabel, NSAccessibilityValueChangedNotification);
}

- (void)commit:(id)sender {
    // The field editor may still own a partially edited value when Save is clicked.
    if (![self.window makeFirstResponder:nil]) return;
    NSString *name = [self.nameField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    __block NSUInteger characters = 0;
    [name enumerateSubstringsInRange:NSMakeRange(0, name.length) options:NSStringEnumerationByComposedCharacterSequences
                          usingBlock:^(NSString *part, NSRange r, NSRange enclosing, BOOL *stop) {
        if (++characters > 18) *stop = YES;
    }];
    if (!characters || characters > 18 || [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) {
        [self invalid:self.nameField message:@"请填写 1 至 18 个可显示字符的猫咪名字。"]; return;
    }
    NSString *text = [self.minutesField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSInteger minutes = text.integerValue;
    NSCharacterSet *other = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet];
    if (!text.length || [text rangeOfCharacterFromSet:other].location != NSNotFound || minutes < 1 || minutes > 180) {
        [self invalid:self.minutesField message:@"专注时长须为 1 至 180 之间的整数。"]; return;
    }
    NSMutableDictionary *result = [self.original mutableCopy];
    [result addEntriesFromDictionary:@{
        @"name": name, @"size": @((NSInteger)lround(self.sizeSlider.doubleValue)),
        @"driving": @(self.driving.state == NSControlStateValueOn),
        @"roam": @(self.roam.state == NSControlStateValueOn), @"activity": @(self.activity.selectedSegment),
        @"bubbles": @(self.bubbles.state == NSControlStateValueOn), @"sound": @(self.sound.state == NSControlStateValueOn),
        @"topmost": @(self.topmost.state == NSControlStateValueOn), @"focusMinutes": @(minutes)
    }];
    if (self.saveOptions) self.saveOptions([result copy]);
    [self close];
}

- (void)discard:(id)sender { [self close]; }
- (void)cancelOperation:(id)sender { [self close]; }

- (void)showWindow:(id)sender {
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (!self.window.visible && front && front.processIdentifier != NSRunningApplication.currentApplication.processIdentifier)
        self.returnTo = front;
    [super showWindow:sender];
}

- (void)windowWillClose:(NSNotification *)note {
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (front.processIdentifier == NSRunningApplication.currentApplication.processIdentifier && !self.returnTo.terminated)
        [self.returnTo activateWithOptions:0];
    self.returnTo = nil;
}
@end
