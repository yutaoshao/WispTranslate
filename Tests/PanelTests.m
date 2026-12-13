#define WISP_TEST
#import "../main.m"
#include <assert.h>
#include <mach/mach.h>

static void Measure(const char *stage) {
    task_vm_info_data_t vm;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    assert(task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vm, &count) == KERN_SUCCESS);
    printf("%s: %.2f MiB footprint\n", stage, vm.phys_footprint / 1048576.0);
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        __attribute__((objc_precise_lifetime)) Translator *app = [Translator new];
        NSRect area = NSScreen.mainScreen.visibleFrame;
        [app setValue:[NSValue valueWithRect:area] forKey:@"visible"];
        [app setValue:[NSValue valueWithPoint:NSMakePoint(NSMidX(area), NSMidY(area))] forKey:@"anchor"];
        Measure("AppKit");
        @autoreleasepool {
            [app showButton];
            NSPanel *panel = [app valueForKey:@"panel"];
            assert(panel.visible && !panel.keyWindow);
            NSButton *button = [app valueForKey:@"_translate"];
            assert(!button.hidden && NSContainsRect(button.superview.bounds, button.frame));
            Measure("Button");
            [app render:@"Quiet bay" complete:NO];
            NSButton *copyButton = [app valueForKey:@"_copy"];
            assert(copyButton.hidden && button.hidden);
            NSString *longText = [@"" stringByPaddingToLength:3000 withString:@"宁静的海湾 Quiet bay " startingAtIndex:0];
            [app render:longText complete:YES];
            NSTextView *output = [app valueForKey:@"output"];
            assert(output.frame.size.height > output.enclosingScrollView.contentSize.height);
            assert(!copyButton.hidden && NSContainsRect(copyButton.superview.bounds, copyButton.frame));
            [app render:@"宁静的海湾" complete:YES];
            assert([output.string isEqual:@"宁静的海湾"]);
            Measure("Result");
            [app dismiss];
            assert(!panel.visible && !output.string.length);
        }
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:2]];
        Measure("After dismissal");
        (void)app;
    }
}
