#define WISP_TEST
#import "../Sources/main.m"
#include <assert.h>
#include <mach/mach.h>

static void Measure(const char *stage) {
    task_vm_info_data_t vm;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    assert(task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&vm, &count) == KERN_SUCCESS);
    printf("%s: %.2f MiB footprint\n", stage, vm.phys_footprint / 1048576.0);
}

static void CheckSettings(Translator *app) {
    NSString *root = NSProcessInfo.processInfo.environment[@"CFFIXED_USER_HOME"];
    assert(root && [root.stringByResolvingSymlinksInPath isEqual:NSHomeDirectory().stringByResolvingSymlinksInPath]);
    NSString *folder = [NSHomeDirectory() stringByAppendingPathComponent:@".config/wisptranslate"];
    assert([NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:NULL]);
    NSString *path = [folder stringByAppendingPathComponent:@"config.json"];
    NSDictionary *original = @{@"base_url":@"https://long-workspace-name.example.com/compatible-mode/v1", @"model":@"test-model"};
    NSData *initial = [NSJSONSerialization dataWithJSONObject:original options:0 error:NULL];
    assert([initial writeToFile:path options:NSDataWritingWithoutOverwriting error:NULL]);
    [app showButton];
    ClickButton *button = [app valueForKey:@"_translate"];
    assert(NSEqualSizes(button.frame.size, NSMakeSize(32,28)));
    NSEvent *click = [NSEvent mouseEventWithType:NSEventTypeRightMouseDown location:NSMakePoint(8,8)
        modifierFlags:0 timestamp:0 windowNumber:button.window.windowNumber context:nil eventNumber:1 clickCount:1 pressure:1];
    [app installStatusItem];
    NSStatusItem *item = [app valueForKey:@"_status"];
    assert(item.button.image.isTemplate && item.menu.numberOfItems == 3);
    assert(NSEqualSizes(item.button.image.size, NSMakeSize(16,16)));
    assert([item.menu itemAtIndex:2].action == @selector(terminate:));
    [button rightMouseDown:click];
    Settings *settings = [app valueForKey:@"_settings"];
    assert(settings.window.visible && !button.window.visible);
    NSTextField *base = [settings valueForKey:@"_base"];
    assert(base.usesSingleLineMode);
    assert([base.cell isScrollable]);
    assert([base.toolTip isEqual:original[@"base_url"]]);
    for (NSView *view in settings.window.contentView.subviews)
        assert(NSContainsRect(settings.window.contentView.bounds, view.frame));
    NSEvent *down = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:NSZeroPoint
        modifierFlags:0 timestamp:0 windowNumber:0 context:nil eventNumber:2 clickCount:1 pressure:1];
    [app handle:down];
    [app dismiss]; // A window can activate between mouse-down and mouse-up.
    assert([[app valueForKey:@"tracking"] boolValue]);
    [app handle:click];
    assert(![[app valueForKey:@"tracking"] boolValue]);
    NSComboBox *model = [settings valueForKey:@"_model"];
    NSPopUpButton *ui = [settings valueForKey:@"_ui"];
    NSPopUpButton *target = [settings valueForKey:@"_target"];
    NSButton *save = [settings valueForKey:@"_save"];
    assert([model.stringValue isEqual:@"test-model"]);
    [ui selectItemAtIndex:1];
    [ui sendAction:ui.action to:ui.target];
    assert([save.title isEqual:@"保存"]);
    [target selectItemAtIndex:2];
    model.stringValue = @" ";
    [save performClick:nil];
    assert(settings.window.visible && [[NSData dataWithContentsOfFile:path] isEqual:initial]);
    model.stringValue = @"next-model";
    [save performClick:nil];
    assert(!settings.window.visible);
    [app showButton];
    assert([button.title isEqual:@"译"]);
    [button rightMouseDown:click];
    assert([model.stringValue isEqual:@"next-model"] && target.indexOfSelectedItem == 2);
    assert([model.objectValues containsObject:@"test-model"]);
    [ui selectItemAtIndex:2];
    [ui sendAction:ui.action to:ui.target];
    assert([save.title isEqual:@"Save"]);
    [[settings valueForKey:@"_cancel"] performClick:nil];
    [app menuNeedsUpdate:item.menu];
    assert([[item.menu itemAtIndex:0].title isEqual:@"设置…"]);
    for (int i = 0; i < 5; i++) {
        [item.menu performActionForItemAtIndex:0];
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1];
        while (!settings.window.visible && deadline.timeIntervalSinceNow > 0)
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        assert(settings.window.visible);
        if (i < 4) [settings.window close];
    }
    assert(ui.indexOfSelectedItem == 1);
    [target selectItemAtIndex:0];
    [ui selectItemAtIndex:0];
    [save performClick:nil];
    assert(!settings.window.visible);
    NSDictionary *saved = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:path] options:0 error:NULL];
    assert(!saved[@"target_language"] && [saved[@"model"] isEqual:@"next-model"]);
    puts("Settings integration passed");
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
            [output scrollRangeToVisible:NSMakeRange(longText.length - 1, 1)];
            assert(NSMaxY(output.visibleRect) >= NSHeight(output.bounds) - 30);
            NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
            [app copyTo:board];
            assert([[board stringForType:NSPasteboardTypeString] isEqual:longText]);
            assert(!copyButton.hidden && NSContainsRect(copyButton.superview.bounds, copyButton.frame));
            [app render:@"宁静的海湾" complete:YES];
            assert([output.string isEqual:@"宁静的海湾"]);
            assert(NSMinY(output.visibleRect) == 0 && NSHeight(panel.frame) < 100);
            assert(copyButton.image && !copyButton.title.length);
            [app copyTo:board];
            assert([[board stringForType:NSPasteboardTypeString] isEqual:output.string]);
            assert([copyButton.toolTip isEqual:Wisp(@"Copied", @"已复制")]);
            [board releaseGlobally];
            Measure("Result");
            [app dismiss];
            assert(!panel.visible && !output.string.length);
        }
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:2]];
        Measure("After dismissal");
        CheckSettings(app);
    }
}
