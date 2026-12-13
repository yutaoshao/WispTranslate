#import "Selection.h"
#import "Language.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        for (NSScreen *screen in NSScreen.screens) {
            NSRect area = screen.visibleFrame;
            for (NSValue *point in @[[NSValue valueWithPoint:area.origin],
                [NSValue valueWithPoint:NSMakePoint(NSMaxX(area)+8,NSMaxY(area))]]) {
                assert(NSContainsRect(area, PanelFrame(point.pointValue, NSMakeSize(320,374), area)));
                assert(NSContainsRect(area, PanelFrame(point.pointValue, NSMakeSize(32,32), area)));
            }
        }
        assert(NSScreen.screens.count);
        NSLog(@"%@", Wisp(@"Copy", @"复制"));
    }
}
