#import "Selection.h"
#import <ApplicationServices/ApplicationServices.h>

NSRect PanelFrame(NSPoint anchor, NSSize size, NSRect visible) {
    CGFloat x = MAX(NSMinX(visible), MIN(anchor.x, NSMaxX(visible) - size.width));
    CGFloat y = MAX(NSMinY(visible), MIN(anchor.y - size.height, NSMaxY(visible) - size.height));
    return NSMakeRect(x, y, size.width, size.height);
}

static id Attribute(AXUIElementRef element, CFStringRef name) {
    CFTypeRef value = NULL;
    if (AXUIElementCopyAttributeValue(element, name, &value) != kAXErrorSuccess) return nil;
    return CFBridgingRelease(value);
}

static NSString *CleanText(id value) {
    if (![value isKindOfClass:NSString.class]) return nil;
    return [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

@implementation Selection {
    id _element;
}

+ (instancetype)readFor:(NSRunningApplication *)app {
    if (!app || app.terminated) return nil;
    AXUIElementRef root = AXUIElementCreateApplication(app.processIdentifier);
    AXUIElementSetMessagingTimeout(root, 0.2);
    id focused = Attribute(root, CFSTR("AXFocusedUIElement"));
    CFRelease(root);
    if (!focused || CFGetTypeID((__bridge CFTypeRef)focused) != AXUIElementGetTypeID()) return nil;
    AXUIElementRef element = (__bridge AXUIElementRef)focused;
    AXUIElementSetMessagingTimeout(element, 0.2);
    NSString *role = Attribute(element, CFSTR("AXRole"));
    if (!role || [Attribute(element, CFSTR("AXSubrole")) isEqual:@"AXSecureTextField"] ||
        [Attribute(element, CFSTR("AXProtectedContent")) boolValue]) return nil;

    NSString *text = CleanText(Attribute(element, CFSTR("AXSelectedText")));
    if (!text.length) {
        // Only opt-in apps may offer a button without a readable selection.
        NSArray *apps = [NSUserDefaults.standardUserDefaults stringArrayForKey:@"CopyFallbackApps"];
        if (![apps containsObject:app.bundleIdentifier]) return nil;
    }
    Selection *selection = [Selection new];
    selection->_pid = app.processIdentifier;
    selection->_text = text;
    selection->_element = focused;
    return selection;
}

- (void)copyOnClick:(void (^)(NSString *))completion {
    NSRunningApplication *app = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (app.processIdentifier != _pid) return completion(nil);
    Selection *current = [Selection readFor:app];
    if (!current || !CFEqual((__bridge CFTypeRef)_element, (__bridge CFTypeRef)current->_element))
        return completion(nil);
    if (current.text.length) return completion(current.text);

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
    if (before != board.changeCount) return completion(nil);
    for (int down = 1; down >= 0; down--) {
        CGEventRef key = CGEventCreateKeyboardEvent(NULL, 8, down);
        CGEventSetFlags(key, kCGEventFlagMaskCommand);
        CGEventPostToPid(self.pid, key);
        CFRelease(key);
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 160 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        NSInteger changed = board.changeCount;
        if (changed == before || NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier != self.pid)
            return completion(nil);
        NSString *value = CleanText([board stringForType:NSPasteboardTypeString]);
        if (changed != board.changeCount || !value.length) return completion(nil);
        [board clearContents];
        if (saved.count && ![board writeObjects:saved]) return completion(nil);
        completion(value);
    });
}
@end
