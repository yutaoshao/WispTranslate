#import "Wisp.h"

// The menu-less agent has no Edit menu to dispatch standard text shortcuts.
@interface SettingsWindow : NSWindow
@end
@implementation SettingsWindow
- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if ((event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask) == NSEventModifierFlagCommand &&
        [self.firstResponder isKindOfClass:NSTextView.class]) {
        NSString *action = @{@"v":@"paste:", @"a":@"selectAll:", @"c":@"copy:", @"x":@"cut:"}[event.charactersIgnoringModifiers];
        if (action) return [NSApp sendAction:NSSelectorFromString(action) to:self.firstResponder from:self];
    }
    return [super performKeyEquivalent:event];
}
@end

@implementation Settings {
    NSPopUpButton *_ui, *_target;
    NSTextField *_base, *_message;
    NSSecureTextField *_key;
    NSComboBox *_model;
    NSButton *_save, *_cancel;
    NSArray<NSTextField *> *_labels;
    NSDictionary *_original;
}

- (void)loadWindow {
    NSWindow *window = [[SettingsWindow alloc] initWithContentRect:NSMakeRect(0,0,496,356)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    self.window = window;
    window.releasedWhenClosed = NO;
    [window center];
    NSView *view = window.contentView;
    window.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace | NSWindowCollectionBehaviorFullScreenAuxiliary;
    _ui = [NSPopUpButton new];
    _target = [NSPopUpButton new];
    _ui.target = self;
    _ui.action = @selector(localize);
    _base = [NSTextField new];
    _base.placeholderString = @"https://api.example.com/v1";
    _model = [NSComboBox new];
    _model.completes = NO;
    _key = [NSSecureTextField new];
    for (NSTextField *field in @[_base, _model, _key]) {
        field.usesSingleLineMode = YES;
        field.lineBreakMode = NSLineBreakByTruncatingMiddle;
        field.cell.scrollable = YES;
    }
    window.initialFirstResponder = _ui;
    NSArray *fields = @[_ui,_target,_base,_model,_key];
    NSMutableArray *labels = [NSMutableArray array];
    for (NSUInteger i = 0; i < fields.count; i++) {
        NSTextField *label = [NSTextField labelWithString:@""];
        CGFloat y = 309 - 40*i - (i > 1 ? 18 : 0);
        label.frame = NSMakeRect(22,y+3,114,20);
        [view addSubview:label];
        [labels addObject:label];
        NSControl *field = fields[i];
        field.frame = NSMakeRect(136,y,338,26);
        [view addSubview:field];
    }
    _labels = labels;
    NSBox *separator = [NSBox new];
    separator.boxType = NSBoxSeparator;
    separator.frame = NSMakeRect(22,251,452,1);
    [view addSubview:separator];
    _message = [NSTextField wrappingLabelWithString:@""];
    _message.frame = NSMakeRect(22,63,452,58);
    _message.font = [NSFont systemFontOfSize:12];
    [view addSubview:_message];
    _cancel = [NSButton buttonWithTitle:@"" target:self action:@selector(cancel:)];
    _save = [NSButton buttonWithTitle:@"" target:self action:@selector(save:)];
    _cancel.keyEquivalent = @"\033";
    _save.keyEquivalent = @"\r";
    _cancel.frame = NSMakeRect(292,16,86,32);
    _save.frame = NSMakeRect(388,16,86,32);
    [view addSubview:_cancel];
    [view addSubview:_save];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(clearSecret:)
        name:NSWindowWillCloseNotification object:window];
}

- (void)clearSecret:(NSNotification *)note {
    [self.window endEditingFor:nil];
    _key.stringValue = @"";
}

- (void)cancel:(id)sender { [self.window close]; }

- (void)localize {
    NSString *language = _ui.selectedItem.representedObject ?: NSLocale.preferredLanguages.firstObject;
    BOOL zh = [language hasPrefix:@"zh"];
    self.window.title = zh ? @"WispTranslate 设置" : @"WispTranslate Settings";
    NSArray *titles = zh ? @[@"界面语言",@"译文语言",@"Base URL",@"模型",@"API Key"]
                         : @[@"Interface",@"Translate to",@"Base URL",@"Model",@"API Key"];
    for (NSUInteger i = 0; i < titles.count; i++) _labels[i].stringValue = titles[i];
    for (NSPopUpButton *popup in @[_ui,_target]) {
        [popup itemAtIndex:0].title = zh ? @"跟随系统" : @"System default";
        [popup synchronizeTitleAndSelectedItem];
    }
    _key.placeholderString = zh ? @"留空保留当前密钥" : @"Leave blank to keep current key";
    _cancel.title = zh ? @"取消" : @"Cancel";
    _save.title = zh ? @"保存" : @"Save";
    _message.textColor = NSColor.secondaryLabelColor;
    _message.stringValue = zh ? @"可选择最近用过的模型或输入模型 ID。密钥保存在系统钥匙串中。" : @"Select a recent model or enter its ID. Keys are stored in Keychain.";
}

static void FillLanguages(NSPopUpButton *popup, NSString *value, NSString *chinese) {
    [popup removeAllItems];
    [popup addItemsWithTitles:@[@"System default",@"简体中文",@"English"]];
    [popup itemAtIndex:1].representedObject = chinese;
    [popup itemAtIndex:2].representedObject = @"en";
    if (!value.length) return;
    NSInteger index = [popup.menu indexOfItemWithRepresentedObject:value];
    if (index == -1) {
        [popup addItemWithTitle:value];
        popup.lastItem.representedObject = value;
        index = popup.numberOfItems - 1;
    }
    [popup selectItemAtIndex:index];
}

- (void)present {
    if (!_window) [self loadWindow];
    if (!self.window.visible) {
        NSError *error = nil;
        _original = LoadConfig(&error);
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        FillLanguages(_ui, [defaults stringForKey:@"InterfaceLanguage"], @"zh");
        FillLanguages(_target, _original[@"target_language"], @"zh-Hans");
        _base.stringValue = _original[@"base_url"] ?: @"";
        _base.toolTip = _base.stringValue;
        [_model removeAllItems];
        _model.stringValue = _original[@"model"] ?: @"";
        if (_model.stringValue.length) [_model addItemWithObjectValue:_model.stringValue];
        for (NSString *item in [defaults stringArrayForKey:@"RecentModels"]) {
            if (![item isEqual:_model.stringValue]) [_model addItemWithObjectValue:item];
        }
        _key.stringValue = @"";
        [self localize];
        _save.enabled = _original != nil;
        if (error) {
            _message.textColor = NSColor.systemRedColor;
            _message.stringValue = error.localizedDescription;
        }
    }
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activate];
    [self.window orderFrontRegardless];
}

- (void)save:(id)sender {
    [self.window makeFirstResponder:nil];
    NSMutableDictionary *values = [@{@"base_url":_base.stringValue, @"model":_model.stringValue} mutableCopy];
    values[@"target_language"] = _target.selectedItem.representedObject;
    NSError *error = nil;
    if (!SaveConfig(_original, values, _key.stringValue, &error)) {
        _message.textColor = NSColor.systemRedColor;
        _message.stringValue = error.localizedDescription;
        return;
    }
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setObject:_ui.selectedItem.representedObject forKey:@"InterfaceLanguage"];
    NSMutableOrderedSet *recent = [NSMutableOrderedSet orderedSet];
    [recent addObject:[_model.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]];
    [recent addObjectsFromArray:_model.objectValues];
    [defaults setObject:[recent.array subarrayWithRange:NSMakeRange(0,MIN(8,recent.count))] forKey:@"RecentModels"];
    [self.window close];
}
@end
