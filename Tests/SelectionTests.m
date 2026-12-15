#import "Wisp.h"
#include <assert.h>

typedef NS_ENUM(int, CopyCase) { Plain, Replaced, FileURL, Zed };

static void CheckCopy(NSString *copied, NSString *expected, CopyCase test, NSString *metadata) {
    NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
    NSPasteboardItem *saved = [NSPasteboardItem new];
    [saved setString:@"original" forType:NSPasteboardTypeString];
    [board setString:@"original" forType:NSPasteboardTypeString];
    __block BOOL done = NO;
    BOOL replace = test == Replaced;
    ReadCopy(board, board.changeCount, @[saved], NSWorkspace.sharedWorkspace.frontmostApplication, test == Zed, ^(NSString *text) {
        if (expected) assert([text isEqual:expected]);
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
        NSPasteboardItem *item = [NSPasteboardItem new];
        [item setString:copied forType:NSPasteboardTypeString];
        if (test == FileURL) assert([item setString:@"file:///tmp/document" forType:NSPasteboardTypeFileURL]);
        // Native UTI of the legacy zed-metadata pasteboard format.
        if (metadata) assert([item setString:metadata forType:@"dyn.ah62d4rv4gu81y3pefz00n7dbqvu1k2k"]);
        assert([board writeObjects:@[item]]);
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
        CheckCopy(@"selected", @"selected", Plain, nil);
        CheckCopy(@"one\ntwo\n", @"one\ntwo", Plain, nil);
        CheckCopy(@"document", nil, FileURL, nil);
        CheckCopy(@"unverified", nil, Zed, nil);
        CheckCopy(@"current line", nil, Zed, @"[{\"is_entire_line\":true}]");
        CheckCopy(@"a\nb\n", @"a\nb", Zed, @"[{\"is_entire_line\":false}]");
        CheckCopy(@"  ", nil, Plain, nil);
        CheckCopy(@"  ", nil, Replaced, nil);
        CheckCopy(nil, nil, Plain, nil);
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
