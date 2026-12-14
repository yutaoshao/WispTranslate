#import "Wisp.h"
#include <assert.h>

static void CheckCopy(NSString *copied, BOOL replace) {
    NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
    NSPasteboardItem *saved = [NSPasteboardItem new];
    [saved setString:@"original" forType:NSPasteboardTypeString];
    [board setString:@"original" forType:NSPasteboardTypeString];
    __block BOOL done = NO;
    ReadCopy(board, board.changeCount, @[saved], NSWorkspace.sharedWorkspace.frontmostApplication, ^(NSString *text) {
        if (copied && !replace && [copied isEqual:@"selected"]) assert([text isEqual:copied]);
        else assert(!text);
        done = YES;
    });
    if (copied) {
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.22]];
        [board clearContents];
        if ([copied isEqual:@"selected"]) {
            // WPS can clear the pasteboard before declaring its text formats.
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.08]];
            [board clearContents];
        }
        [board setString:copied forType:NSPasteboardTypeString];
        if (replace) {
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.10]];
            [board clearContents];
            [board setString:@"newer" forType:NSPasteboardTypeString];
        }
    }
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:1];
    while (!done && limit.timeIntervalSinceNow > 0)
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    assert(done && [[board stringForType:NSPasteboardTypeString] isEqual:replace ? @"newer" : @"original"]);
    [board releaseGlobally];
}

int main(void) {
    @autoreleasepool {
        CheckCopy(@"selected", NO);
        CheckCopy(@"  ", NO);
        CheckCopy(@"  ", YES);
        CheckCopy(nil, NO);
        for (NSScreen *screen in NSScreen.screens) {
            NSRect area = screen.visibleFrame;
            for (NSValue *point in @[[NSValue valueWithPoint:area.origin],
                [NSValue valueWithPoint:NSMakePoint(NSMaxX(area)+8,NSMaxY(area))]]) {
                assert(NSContainsRect(area, PanelFrame(point.pointValue, NSMakeSize(320,374), area)));
                assert(NSContainsRect(area, PanelFrame(point.pointValue, NSMakeSize(32,28), area)));
            }
        }
        assert(NSScreen.screens.count);
        NSLog(@"%@", Wisp(@"Copy", @"复制"));
    }
}
