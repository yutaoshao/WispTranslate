#import "Language.h"
#import "Selection.h"
#import "Translation.h"
#import <ApplicationServices/ApplicationServices.h>

@interface ClickButton : NSButton
@end
@implementation ClickButton
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
@end

@interface Surface : NSView
@end
@implementation Surface
- (void)drawRect:(NSRect)dirty {
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,0.5,0.5)
                                                         xRadius:10 yRadius:10];
    [NSColor.windowBackgroundColor setFill];
    [shape fill];
    [NSColor.separatorColor setStroke];
    [shape stroke];
}
@end

@interface Translator : NSObject <NSApplicationDelegate>
@end

@implementation Translator {
    NSPanel *_panel;
    NSButton *_translate, *_copy;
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
    [_panel orderOut:nil];
    if (_output) _output.string = @"";
}

- (void)showButton {
    if (!_panel) {
        _panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,32,32)
            styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
            backing:NSBackingStoreBuffered defer:NO];
        _panel.level = NSFloatingWindowLevel;
        _panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                                    NSWindowCollectionBehaviorFullScreenAuxiliary;
        _panel.opaque = NO;
        _panel.backgroundColor = NSColor.clearColor;
        _panel.hidesOnDeactivate = NO;
        _panel.hasShadow = YES;
        Surface *surface = [[Surface alloc] initWithFrame:NSMakeRect(0,0,32,32)];
        _panel.contentView = surface;
        _translate = [ClickButton buttonWithTitle:Wisp(@"Tr", @"译") target:self action:@selector(translate)];
        _translate.bordered = NO;
        _translate.font = [NSFont systemFontOfSize:15 weight:NSFontWeightSemibold];
        _translate.frame = NSMakeRect(1,1,30,30);
        [surface addSubview:_translate];
    }
    _scroll.hidden = _copy.hidden = YES;
    _translate.hidden = NO;
    [_panel setFrame:PanelFrame(_anchor, NSMakeSize(32,32), _visible) display:YES];
    [_panel orderFrontRegardless];
}

- (void)render:(NSString *)text complete:(BOOL)complete {
    if (!_scroll) {
        NSView *surface = _panel.contentView;
        _scroll = [NSScrollView new];
        _scroll.drawsBackground = NO;
        _scroll.hasVerticalScroller = YES;
        _scroll.autohidesScrollers = YES;
        _output = [[NSTextView alloc] initWithFrame:NSMakeRect(0,0,280,30)];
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
        _copy.contentTintColor = NSColor.secondaryLabelColor;
        _copy.frame = NSMakeRect(224,7,84,24);
        [surface addSubview:_copy];
    }
    _translate.hidden = YES;
    _scroll.hidden = NO;
    _copy.hidden = !complete;
    _copy.title = Wisp(@"Copy", @"复制");
    _output.string = text;
    _output.textColor = NSColor.labelColor;
    CGFloat height = ceil([text boundingRectWithSize:NSMakeSize(268,CGFLOAT_MAX)
        options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
        attributes:@{NSFontAttributeName:_output.font}].size.height) + 6;
    height = MIN(MAX(height, 26), MIN(320, _visible.size.height - 60));
    [_panel setFrame:PanelFrame(_anchor, NSMakeSize(320,height+54), _visible) display:YES];
    _scroll.frame = NSMakeRect(15,36,288,height);
    [_output setFrameSize:NSMakeSize(_scroll.contentSize.width, height)];
    [_output.layoutManager ensureLayoutForTextContainer:_output.textContainer];
    [_output scrollRangeToVisible:NSMakeRange(0,0)];
}

- (void)copyResult {
    NSPasteboard *board = NSPasteboard.generalPasteboard;
    [board clearContents];
    _copy.title = [board setString:_output.string forType:NSPasteboardTypeString]
        ? Wisp(@"Copied", @"已复制") : Wisp(@"Failed", @"复制失败");
}

- (void)translate {
    NSUInteger token = ++_generation;
    [self render:Wisp(@"Translating…", @"正在翻译…") complete:NO];
    void (^send)(NSString *) = ^(NSString *text) {
        if (token != self->_generation) return;
        if (!text.length) {
            [self render:Wisp(@"Couldn’t read selection.", @"无法读取选中的文本。") complete:NO];
            return;
        }
        self->_request = [Translation new];
        [self->_request start:text update:^(NSString *fullText, BOOL done, NSError *error) {
            if (token != self->_generation) return;
            [self render:error.localizedDescription ?: fullText complete:done && !error];
            if (done || error) self->_request = nil;
        }];
    };
    if (_selection.text.length) send(_selection.text);
    else [_selection copyOnClick:send];
}

- (void)handle:(NSEvent *)event {
    NSPoint point = NSEvent.mouseLocation;
    if (event.type == NSEventTypeLeftMouseDown) {
        [self dismiss];
        _down = point;
        _tracking = YES;
        return;
    }
    if (event.type != NSEventTypeLeftMouseUp) {
        if (event.type != NSEventTypeKeyDown || event.keyCode == 53 || !_translate.hidden) [self dismiss];
        return;
    }
    if (!_tracking) return;
    _tracking = NO;
    if (event.clickCount < 2 && hypot(point.x-_down.x, point.y-_down.y) < 5) return;
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    NSUInteger token = _generation;
    dispatch_async(_reader, ^{
        Selection *selection = [Selection readFor:app];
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

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    if (!AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)@{
        (__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES})) {
        [NSApp terminate:nil];
        return;
    }
    _reader = dispatch_queue_create("selection", DISPATCH_QUEUE_SERIAL);
    [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskLeftMouseUp |
        NSEventMaskRightMouseDown | NSEventMaskKeyDown | NSEventMaskScrollWheel
        handler:^(NSEvent *event) { [self handle:event]; }];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceDidActivateApplicationNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *__unused note) { [self dismiss]; }];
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
