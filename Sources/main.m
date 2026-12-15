#import "Wisp.h"
#import <os/log.h>
#import <ApplicationServices/ApplicationServices.h>

@interface ClickButton : NSButton
@property(nonatomic, copy) void (^openSettings)(void);
@end
@implementation ClickButton {
    NSTrackingArea *_hover;
    BOOL _inside;
}
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (void)resetCursorRects {
    [self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor];
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_hover) [self removeTrackingArea:_hover];
    _hover = [[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingActiveAlways | NSTrackingInVisibleRect | NSTrackingMouseEnteredAndExited | NSTrackingCursorUpdate
        owner:self userInfo:nil];
    [self addTrackingArea:_hover];
}
- (void)cursorUpdate:(NSEvent *)event { [NSCursor.pointingHandCursor set]; }
- (void)mouseEntered:(NSEvent *)event {
    _inside = YES;
    if (self.image) self.contentTintColor = NSColor.secondaryLabelColor;
    [NSCursor.pointingHandCursor set];
    self.needsDisplay = YES;
}
- (void)mouseExited:(NSEvent *)event {
    _inside = NO;
    if (self.image) self.contentTintColor = NSColor.tertiaryLabelColor;
    self.needsDisplay = YES;
}
- (void)setHidden:(BOOL)hidden {
    _inside = NO;
    if (self.image) self.contentTintColor = NSColor.tertiaryLabelColor;
    [super setHidden:hidden];
    self.needsDisplay = YES;
}
- (void)drawRect:(NSRect)dirty {
    if (_inside || self.highlighted) {
        [[NSColor.labelColor colorWithAlphaComponent:self.highlighted ? 0.12 : 0.055] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,1,1) xRadius:8 yRadius:8] fill];
    }
    [super drawRect:dirty];
}
- (void)rightMouseDown:(NSEvent *)event {
    if (_openSettings) _openSettings();
    else [super rightMouseDown:event];
}
@end

@interface Surface : NSView
@end
@implementation Surface
- (void)drawRect:(NSRect)dirty {
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,0.5,0.5)
                                                         xRadius:10 yRadius:10];
    [NSColor.controlBackgroundColor setFill];
    [shape fill];
    [NSColor.separatorColor setStroke];
    [shape stroke];
}
@end

static NSImage *MenuIcon(void) {
    NSImage *icon = [NSImage imageWithSize:NSMakeSize(16,16) flipped:YES drawingHandler:^BOOL(NSRect __unused rect) {
        NSAffineTransform *scale = [NSAffineTransform transform];
        [scale scaleBy:16.0 / 19.0];
        [scale concat];
        NSBezierPath *path = [NSBezierPath bezierPath];
        path.lineWidth = 1.65;
        path.lineJoinStyle = NSLineJoinStyleRound;
        path.lineCapStyle = NSLineCapStyleRound;
        [path moveToPoint:NSMakePoint(6.2,1.6)];
        [path lineToPoint:NSMakePoint(6.2,3.9)];
        [path moveToPoint:NSMakePoint(1.4,3.9)];
        [path lineToPoint:NSMakePoint(10.9,3.9)];
        [path moveToPoint:NSMakePoint(9.3,4)];
        [path curveToPoint:NSMakePoint(1.8,12.9) controlPoint1:NSMakePoint(8.5,8)
             controlPoint2:NSMakePoint(6,10.9)];
        [path moveToPoint:NSMakePoint(3.5,6.7)];
        [path curveToPoint:NSMakePoint(8.6,11.8) controlPoint1:NSMakePoint(4.4,8.7)
             controlPoint2:NSMakePoint(6,10.4)];
        [path moveToPoint:NSMakePoint(8.75,17.4)];
        [path lineToPoint:NSMakePoint(13.1,6.85)];
        [path lineToPoint:NSMakePoint(17.5,17.4)];
        [path moveToPoint:NSMakePoint(10.2,14)];
        [path lineToPoint:NSMakePoint(16,14)];
        [NSColor.blackColor setStroke];
        [path stroke];
        return YES;
    }];
    icon.template = YES;
    return icon;
}

@interface Translator : NSObject <NSApplicationDelegate, NSMenuDelegate>
@end

@implementation Translator {
    NSPanel *_panel;
    ClickButton *_translate;
    NSButton *_copy;
    Settings *_settings;
    NSStatusItem *_status;
    NSScrollView *_scroll;
    NSTextView *_output;
    NSPoint _down, _anchor;
    NSRect _visible;
    BOOL _tracking;
    NSUInteger _generation;
    Selection *_selection;
    Translation *_request;
    dispatch_queue_t _reader;
}

- (void)dismiss {
    _generation++;
    [_request cancel];
    _request = nil;
    _selection = nil;
    if (_panel.visible) [_panel orderOut:nil];
    if (_output.string.length) _output.string = @"";
}

- (void)openSettings {
    [self dismiss];
    _tracking = NO;
    if (!_settings) _settings = [Settings new];
    [_settings present];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    [self openSettings];
    return NO;
}

- (void)showButton {
    if (!_panel) {
        _panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,32,28)
            styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
            backing:NSBackingStoreBuffered defer:NO];
        _panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                                    NSWindowCollectionBehaviorFullScreenAuxiliary;
        _panel.opaque = NO;
        _panel.backgroundColor = NSColor.clearColor;
        _panel.acceptsMouseMovedEvents = YES;
        _panel.hidesOnDeactivate = NO;
        _panel.hasShadow = YES;
        Surface *surface = [[Surface alloc] initWithFrame:NSMakeRect(0,0,32,28)];
        _panel.contentView = surface;
        _translate = [ClickButton buttonWithTitle:@"" target:self action:@selector(translate)];
        _translate.bordered = NO;
        _translate.font = [NSFont systemFontOfSize:14 weight:NSFontWeightMedium];
        _translate.frame = NSMakeRect(0,0,32,28);
        __weak Translator *owner = self;
        _translate.openSettings = ^{ [owner openSettings]; };
        [surface addSubview:_translate];
    }
    // WPS places its PDF selection toolbar at the modal panel level.
    BOOL wps = [NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier isEqual:@"com.kingsoft.wpsoffice.mac"];
    _panel.level = wps ? NSModalPanelWindowLevel + 1 : NSFloatingWindowLevel;
    _translate.title = Wisp(@"Tr", @"译");
    _translate.toolTip = Wisp(@"Translate · Right-click for settings", @"翻译 · 右键打开设置");
    _scroll.hidden = _copy.hidden = YES;
    _translate.hidden = NO;
    [_panel setFrame:PanelFrame(_anchor, NSMakeSize(32,28), _visible) display:YES];
    [_panel orderFrontRegardless];
}

- (void)render:(NSString *)text complete:(BOOL)complete {
    if (!_scroll) {
        NSView *surface = _panel.contentView;
        _scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(15,36,288,26)];
        _scroll.drawsBackground = NO;
        _scroll.hasVerticalScroller = YES;
        _scroll.autohidesScrollers = YES;
        _output = [[NSTextView alloc] initWithFrame:NSMakeRect(0,0,280,30)];
        _output.textColor = NSColor.labelColor;
        _output.editable = NO;
        _output.drawsBackground = NO;
        _output.font = [NSFont systemFontOfSize:15];
        _output.textContainer.lineFragmentPadding = 0;
        _output.textContainer.widthTracksTextView = YES;
        _output.verticallyResizable = YES;
        _output.autoresizingMask = NSViewWidthSizable;
        _scroll.documentView = _output;
        [surface addSubview:_scroll];
        _copy = [ClickButton buttonWithTitle:@"" target:self action:@selector(copyResult)];
        _copy.bordered = NO;
        _copy.imagePosition = NSImageOnly;
        _copy.contentTintColor = NSColor.tertiaryLabelColor;
        _copy.frame = NSMakeRect(280,6,28,28);
        [surface addSubview:_copy];
    }
    _translate.hidden = YES;
    _scroll.hidden = NO;
    _copy.hidden = !complete;
    if (complete) [self resetCopy];
    _output.string = text;
    NSLayoutManager *layout = _output.layoutManager;
    [layout ensureLayoutForTextContainer:_output.textContainer];
    CGFloat height = ceil([layout usedRectForTextContainer:_output.textContainer].size.height) + 6;
    height = MIN(MAX(height, 26), MIN(320, _visible.size.height - 60));
    [_panel setFrame:PanelFrame(_anchor, NSMakeSize(320,height+54), _visible) display:YES];
    _scroll.frame = NSMakeRect(15,36,288,height);
    [_output scrollRangeToVisible:NSMakeRange(0,0)];
}

- (void)resetCopy {
    _copy.image = [NSImage imageWithSystemSymbolName:@"doc.on.doc" accessibilityDescription:Wisp(@"Copy", @"复制")];
    _copy.toolTip = Wisp(@"Copy", @"复制");
    [_copy setAccessibilityLabel:_copy.toolTip];
}

- (void)copyResult {
    [self copyTo:NSPasteboard.generalPasteboard];
}

- (void)copyTo:(NSPasteboard *)board {
    [board clearContents];
    BOOL copied = [board setString:_output.string forType:NSPasteboardTypeString];
    _copy.toolTip = copied ? Wisp(@"Copied", @"已复制") : Wisp(@"Failed", @"复制失败");
    _copy.image = [NSImage imageWithSystemSymbolName:copied ? @"checkmark" : @"exclamationmark.triangle"
                          accessibilityDescription:_copy.toolTip];
    [_copy setAccessibilityLabel:_copy.toolTip];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(resetCopy) object:nil];
    [self performSelector:@selector(resetCopy) withObject:nil afterDelay:1.2];
}

- (void)translate {
    NSUInteger token = ++_generation;
    [self render:Wisp(@"Translating…", @"正在翻译…") complete:NO];
    void (^send)(NSString *) = ^(NSString *text) {
        if (token != self->_generation) return;
        self->_selection = nil;
        if (!text.length) {
            [self render:Wisp(@"No text copied. Select text you can copy and try again.", @"未取到文字，请重新选中可复制的文字后再试。") complete:NO];
            return;
        }
        self->_request = [Translation new];
        [self->_request start:text update:^(NSString *fullText, BOOL done, NSError *error) {
            if (token != self->_generation) return;
            [self render:error.localizedDescription ?: fullText complete:done && !error];
            if (done || error) self->_request = nil;
        }];
    };
    Selection *selection = _selection;
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    dispatch_async(_reader, ^{
        Selection *current = [selection confirmedFor:app];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (token != self->_generation) return;
            if (!current || !app.active) return send(nil);
            [current copyOnClick:send];
        });
    });
}

- (void)handle:(NSEvent *)event {
    if (event.type == NSEventTypeLeftMouseDown) {
        [self dismiss];
        _down = CGEventGetLocation(event.CGEvent);
        _tracking = YES;
        return;
    }
    if (event.type != NSEventTypeLeftMouseUp) {
        if (event.type == NSEventTypeRightMouseDown || (event.type == NSEventTypeKeyDown && event.keyCode == 53))
            _tracking = NO;
        if (event.type != NSEventTypeKeyDown || event.keyCode == 53 || !_translate.hidden) [self dismiss];
        return;
    }
    if (!_tracking) return;
    _tracking = NO;
    CGPoint location = CGEventGetLocation(event.CGEvent);
    if (event.clickCount < 2 && hypot(location.x-_down.x, location.y-_down.y) < 5) return;
    NSPoint point = NSMakePoint(location.x, NSMaxY(NSScreen.screens.firstObject.frame) - location.y);
    CGPoint start = _down;
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    NSUInteger token = _generation;
    // A mouse-up can arrive before the source publishes the last selected character.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 35 * NSEC_PER_MSEC), _reader, ^{
        if (!app.active) return;
        Selection *selection = [Selection readFor:app at:start];
        if (!selection.text.length && app.active) {
            [NSThread sleepForTimeInterval:0.045];
            selection = [Selection readFor:app at:start];
        }
        if (!selection) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (token != self->_generation || !app.active) return;
            for (NSScreen *screen in NSScreen.screens) {
                if (!NSPointInRect(point, screen.frame)) continue;
                self->_visible = screen.visibleFrame;
                self->_anchor = NSMakePoint(point.x+8, point.y-8);
                self->_selection = selection;
                [self showButton];
                break;
            }
        });
    });
}

- (void)openSettingsFromMenu:(id)sender {
    // Let AppKit finish tracking the status menu before requesting focus.
    dispatch_async(dispatch_get_main_queue(), ^{ [self openSettings]; });
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu itemAtIndex:0].title = Wisp(@"Settings…", @"设置…");
    [menu itemAtIndex:2].title = Wisp(@"Quit WispTranslate", @"退出 WispTranslate");
}

- (void)installStatusItem {
    _status = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    _status.button.image = MenuIcon();
    [_status.button setAccessibilityLabel:@"WispTranslate"];
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"WispTranslate"];
    menu.delegate = self;
    [menu addItemWithTitle:@"" action:@selector(openSettingsFromMenu:) keyEquivalent:@""].target = self;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"" action:@selector(terminate:) keyEquivalent:@""].target = NSApp;
    [self menuNeedsUpdate:menu];
    _status.menu = menu;
}

- (void)startMonitoringIfAllowed {
    if (_reader) return;
    if (!AXIsProcessTrusted()) {
        if (!_status.button.toolTip.length) os_log(OS_LOG_DEFAULT, "WispTranslate: Accessibility permission required");
        _status.button.toolTip = Wisp(@"WispTranslate · Enable Accessibility in System Settings",
                                       @"WispTranslate · 请在系统设置中开启辅助功能权限");
        return;
    }
    _status.button.toolTip = @"WispTranslate";
    os_log(OS_LOG_DEFAULT, "WispTranslate: Accessibility granted");
    _reader = dispatch_queue_create("selection", DISPATCH_QUEUE_SERIAL);
    id monitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskLeftMouseUp |
        NSEventMaskRightMouseDown | NSEventMaskKeyDown | NSEventMaskScrollWheel
        handler:^(NSEvent *event) { [self handle:event]; }];
    if (!monitor) {
        _reader = nil;
        os_log_error(OS_LOG_DEFAULT, "WispTranslate: Mouse monitor unavailable");
    }
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [self installStatusItem];
    AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)@{
        (__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES});
    [self startMonitoringIfAllowed];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceDidActivateApplicationNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *__unused note) {
            [self dismiss];
            [self startMonitoringIfAllowed];
        }];
}
@end

#ifndef WISP_TEST
int main(void) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        __attribute__((objc_precise_lifetime)) Translator *delegate = [Translator new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
#endif
