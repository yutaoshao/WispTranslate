#import "Wisp.h"
#import <ApplicationServices/ApplicationServices.h>

NSRect PanelFrame(NSPoint anchor, NSSize size, NSRect visible) {
    CGFloat x = MAX(NSMinX(visible), MIN(anchor.x, NSMaxX(visible) - size.width));
    CGFloat y = MAX(NSMinY(visible), MIN(anchor.y - size.height, NSMaxY(visible) - size.height));
    return NSMakeRect(x, y, size.width, size.height);
}

static id Attribute(AXUIElementRef element, CFStringRef name) {
    CFTypeRef value = NULL;
    if (!element || AXUIElementCopyAttributeValue(element, name, &value) != kAXErrorSuccess) return nil;
    return CFBridgingRelease(value);
}

static NSString *CleanText(id value) {
    if (![value isKindOfClass:NSString.class]) return nil;
    return [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static BOOL Protected(AXUIElementRef element) {
    return element && ([Attribute(element, CFSTR("AXSubrole")) isEqual:@"AXSecureTextField"] ||
                       [Attribute(element, CFSTR("AXProtectedContent")) boolValue]);
}

static NSString *SelectedText(AXUIElementRef element, NSValue **selectedRange) {
    NSString *text = CleanText(Attribute(element, CFSTR("AXSelectedText")));
    if (text.length) return text;
    id range = Attribute(element, CFSTR("AXSelectedTextRange"));
    CFRange span;
    if (!range || CFGetTypeID((__bridge CFTypeRef)range) != AXValueGetTypeID() ||
        !AXValueGetValue((__bridge AXValueRef)range, kAXValueCFRangeType, &span) ||
        span.location < 0 || span.length <= 0) return nil;
    *selectedRange = [NSValue valueWithRange:NSMakeRange(span.location, span.length)];
    CFTypeRef value = NULL;
    if (AXUIElementCopyParameterizedAttributeValue(element, CFSTR("AXStringForRange"),
        (__bridge CFTypeRef)range, &value) != kAXErrorSuccess) return nil;
    return CleanText(CFBridgingRelease(value));
}

static NSString *PageText(AXUIElementRef page) {
    NSString *text = CleanText(Attribute(page, CFSTR("AXSelectedText")));
    if (text.length) return text;
    id range = Attribute(page, CFSTR("AXSelectedTextMarkerRange"));
    CFTypeRef value = NULL;
    if (!range || AXUIElementCopyParameterizedAttributeValue(page, CFSTR("AXStringForTextMarkerRange"),
        (__bridge CFTypeRef)range, &value) != kAXErrorSuccess) return nil;
    return CleanText(CFBridgingRelease(value));
}

static BOOL ContainsPoint(AXUIElementRef element, CGPoint point) {
    id pos = Attribute(element, CFSTR("AXPosition")), size = Attribute(element, CFSTR("AXSize"));
    CGRect frame;
    return pos && size && CFGetTypeID((__bridge CFTypeRef)pos) == AXValueGetTypeID() &&
        CFGetTypeID((__bridge CFTypeRef)size) == AXValueGetTypeID() &&
        AXValueGetValue((__bridge AXValueRef)pos, kAXValueCGPointType, &frame.origin) &&
        AXValueGetValue((__bridge AXValueRef)size, kAXValueCGSizeType, &frame.size) && CGRectContainsPoint(frame, point);
}

// Only use the standard Copy command. Never guess another menu action from its title alone.
static id CopyCommand(pid_t pid) {
    AXUIElementRef root = AXUIElementCreateApplication(pid);
    AXUIElementSetMessagingTimeout(root, 0.2);
    id bar = Attribute(root, CFSTR("AXMenuBar"));
    CFRelease(root);
    if (!bar) return nil;
    for (id item in Attribute((__bridge AXUIElementRef)bar, CFSTR("AXChildren"))) {
        NSString *title = Attribute((__bridge AXUIElementRef)item, CFSTR("AXTitle"));
        if (![@[@"Edit", @"编辑", @"編輯"] containsObject:title]) continue;
        for (id menu in Attribute((__bridge AXUIElementRef)item, CFSTR("AXChildren"))) {
            for (id child in Attribute((__bridge AXUIElementRef)menu, CFSTR("AXChildren"))) {
                AXUIElementRef entry = (__bridge AXUIElementRef)child;
                if ([@[@"Copy", @"复制", @"拷贝", @"拷貝", @"複製"] containsObject:Attribute(entry, CFSTR("AXTitle"))] &&
                    [[Attribute(entry, CFSTR("AXMenuItemCmdChar")) uppercaseString] isEqual:@"C"] &&
                    [Attribute(entry, CFSTR("AXMenuItemCmdModifiers")) isEqual:@0]) return child;
            }
        }
    }
    return nil;
}

// Some editors publish clipboard formats before the text is ready.
void ReadCopy(NSPasteboard *board, NSInteger before, NSArray *saved, NSRunningApplication *app, BOOL zed,
              void (^completion)(NSString *)) {
    NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + 0.65;
    __block NSInteger observed = before;
    [NSTimer scheduledTimerWithTimeInterval:0.025 repeats:YES block:^(NSTimer *timer) {
        NSInteger count = board.changeCount;
        BOOL expired = NSProcessInfo.processInfo.systemUptime >= deadline;
        if (!app.active || (observed != before && count != observed)) {
            [timer invalidate];
            return completion(nil);
        }
        // A clear without any formats is only the first phase of a WPS copy.
        if (count != before && board.types.count) observed = count;
        NSString *value = count == before ? nil : CleanText([board stringForType:NSPasteboardTypeString]);
        if (!value.length && !expired) return;
        [timer invalidate];
        if (count == before) return completion(nil);
        // A caret in Zed copies a whole line. A real selection can also end in a newline.
        if (zed) {
            NSData *metadata = [board dataForType:@"zed-metadata"];
            id spans = metadata ? [NSJSONSerialization JSONObjectWithData:metadata options:0 error:NULL] : nil;
            if (![spans isKindOfClass:NSArray.class] || ![spans count]) value = nil;
            else for (id span in spans) {
                if (![span isKindOfClass:NSDictionary.class] || ![span[@"is_entire_line"] isEqual:@NO]) value = nil;
            }
        }
        if ([board.types containsObject:NSPasteboardTypeFileURL] || board.pasteboardItems.count != 1) value = nil;
        if (count != board.changeCount || !app.active) return completion(nil);
        [board clearContents];
        if (saved.count && ![board writeObjects:saved]) return completion(nil);
        completion(value.length ? value : nil);
    }];
}

@implementation Selection {
    id _window, _source, _copyCommand;
    NSValue *_range;
    CGPoint _start;
}

+ (instancetype)readFor:(NSRunningApplication *)app at:(CGPoint)start {
    if (!app || app.terminated) return nil;
    AXUIElementRef root = AXUIElementCreateApplication(app.processIdentifier);
    AXUIElementSetMessagingTimeout(root, 0.2);
    BOOL codex = [app.bundleIdentifier isEqual:@"com.openai.codex"];
    if (codex && ![Attribute(root, CFSTR("AXManualAccessibility")) boolValue])
        AXUIElementSetAttributeValue(root, CFSTR("AXManualAccessibility"), kCFBooleanTrue);
    id window = Attribute(root, CFSTR("AXFocusedWindow"));
    id focused = Attribute(root, CFSTR("AXFocusedUIElement"));
    AXUIElementRef hit = NULL;
    AXUIElementCopyElementAtPosition(root, start.x, start.y, &hit);
    id node = CFBridgingRelease(hit);
    CFRelease(root);
    BOOL wps = [app.bundleIdentifier isEqual:@"com.kingsoft.wpsoffice.mac"];
    BOOL zed = [app.bundleIdentifier isEqual:@"dev.zed.Zed"];
    AXUIElementRef focus = (__bridge AXUIElementRef)focused;
    if (!window || CFGetTypeID((__bridge CFTypeRef)window) != AXUIElementGetTypeID() ||
        (focused && CFGetTypeID((__bridge CFTypeRef)focused) != AXUIElementGetTypeID()) ||
        Protected(focus)) return nil;
    if (!node && focus && ContainsPoint(focus, start)) node = focused;
    if (!node && (wps || zed) && ContainsPoint((__bridge AXUIElementRef)window, start)) node = window;
    if (!node) return nil;

    AXUIElementRef element = (__bridge AXUIElementRef)node;
    AXUIElementSetMessagingTimeout(element, 0.2);
    NSString *role = Attribute(element, CFSTR("AXRole"));
    id owner = Attribute(element, CFSTR("AXWindow"));
    if (!role || (owner && ![owner isEqual:window]) || Protected(element) ||
        [@[@"AXButton", @"AXScrollBar", @"AXSlider", @"AXImage", @"AXMenuItem", @"AXToolbar",
           @"AXSplitter", @"AXTitleBar"] containsObject:role]) return nil;

    // Empty text fields must not inherit a selection from a different editor.
    BOOL field = [role isEqual:@"AXTextField"] || [role isEqual:@"AXTextArea"];
    NSValue *range = nil;
    NSString *text = SelectedText(element, &range);
    id source = node;
    // A web leaf may contain only one line. Stay within the page under the drag origin.
    if (!field && ![role isEqual:@"AXWindow"]) {
        for (int depth = 0; node && depth < 48; depth++) {
            AXUIElementRef current = (__bridge AXUIElementRef)node;
            NSString *kind = Attribute(current, CFSTR("AXRole"));
            if (!kind || [kind isEqual:@"AXWindow"] || [kind isEqual:@"AXApplication"]) break;
            if ([kind isEqual:@"AXTextField"] || [kind isEqual:@"AXTextArea"]) {
                if (Protected(current)) return nil;
                field = YES;
                if (!text.length) {
                    text = SelectedText(current, &range);
                    source = node;
                }
                break;
            }
            if ([kind isEqual:@"AXWebArea"]) {
                NSString *page = PageText(current);
                if (page.length && (!text.length || [page containsString:text])) {
                    text = page;
                    source = node;
                }
                break;
            }
            node = Attribute(current, CFSTR("AXParent"));
        }
    }
    if (!field && !text.length && !range && focus && ![focused isEqual:source] && ContainsPoint(focus, start)) {
        text = SelectedText(focus, &range);
        if (text.length || range) source = focused;
    }
    if (!text.length && !range) {
        BOOL webText = codex && [@[@"AXWebArea", @"AXGroup", @"AXStaticText", @"AXTextArea", @"AXTextField", @"AXLink"] containsObject:role];
        NSArray *apps = [NSUserDefaults.standardUserDefaults stringArrayForKey:@"CopyFallbackApps"];
        if ((!wps && !zed && !webText && ![apps containsObject:app.bundleIdentifier]) ||
            (field && ![source isEqual:focused])) return nil;
        source = focused ?: window;
    }
    Selection *selection = [Selection new];
    selection->_pid = app.processIdentifier;
    selection->_text = text;
    selection->_start = start;
    if (!text.length) selection->_range = range;
    selection->_window = window;
    selection->_source = source;
    return selection;
}

- (Selection *)confirmedFor:(NSRunningApplication *)app {
    if (app.processIdentifier != _pid) return nil;
    Selection *current = [Selection readFor:app at:_start];
    if (!current || ![_window isEqual:current->_window] || ![_source isEqual:current->_source]) return nil;
    if (_text.length && ![_text isEqual:current.text]) return nil;
    if (!current.text.length) {
        if (_range && ![_range isEqual:current->_range]) return nil;
        current->_copyCommand = CopyCommand(_pid);
    }
    return current;
}

- (void)copyOnClick:(void (^)(NSString *))completion {
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (app.processIdentifier != _pid) return completion(nil);
    if (_text.length) return completion(_text);

    NSPasteboard *board = NSPasteboard.generalPasteboard;
    NSInteger before = board.changeCount;
    NSMutableArray *saved = [NSMutableArray array];
    for (NSPasteboardItem *item in board.pasteboardItems) {
        NSPasteboardItem *clone = [NSPasteboardItem new];
        for (NSPasteboardType type in item.types) {
            NSData *data = [item dataForType:type];
            if (!data || ![clone setData:data forType:type]) return completion(nil);
        }
        [saved addObject:clone];
    }
    if (before != board.changeCount || !app.active) return completion(nil);
    if (_copyCommand) {
        AXUIElementRef item = (__bridge AXUIElementRef)_copyCommand;
        if (![Attribute(item, CFSTR("AXEnabled")) boolValue] ||
            AXUIElementPerformAction(item, CFSTR("AXPress")) != kAXErrorSuccess) return completion(nil);
    } else {
        for (int down = 1; down >= 0; down--) {
            CGEventRef key = CGEventCreateKeyboardEvent(NULL, 8, down);
            CGEventSetFlags(key, kCGEventFlagMaskCommand);
            CGEventPostToPid(self.pid, key);
            CFRelease(key);
        }
    }
    ReadCopy(board, before, saved, app, [app.bundleIdentifier isEqual:@"dev.zed.Zed"], completion);
}
@end
