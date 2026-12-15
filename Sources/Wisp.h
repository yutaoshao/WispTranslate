#import <Cocoa/Cocoa.h>

static inline NSString *Wisp(NSString *english, NSString *chinese) {
    NSString *language = [NSUserDefaults.standardUserDefaults stringForKey:@"InterfaceLanguage"];
    if (!language) language = NSLocale.preferredLanguages.firstObject;
    return [language hasPrefix:@"zh"] ? chinese : english;
}

@interface Selection : NSObject
@property(nonatomic, readonly) NSString *text;
@property(nonatomic, readonly) pid_t pid;
+ (instancetype)readFor:(NSRunningApplication *)app at:(CGPoint)start;
- (Selection *)confirmedFor:(NSRunningApplication *)app;
- (void)copyOnClick:(void (^)(NSString *))completion;
@end

void ReadCopy(NSPasteboard *board, NSInteger before, NSArray *saved, NSRunningApplication *app, BOOL zed,
              void (^completion)(NSString *));
NSRect PanelFrame(NSPoint anchor, NSSize size, NSRect visible);


typedef void (^TranslationUpdate)(NSString *text, BOOL done, NSError *error);

// Call from the main thread. Updates also arrive on the main thread.
@interface Translation : NSObject
- (void)start:(NSString *)text update:(TranslationUpdate)update;
- (void)cancel;
@end


@interface Settings : NSObject
@property(nonatomic, strong) NSWindow *window;
- (void)present;
@end

NSDictionary *LoadConfig(NSError **error);
BOOL SaveConfig(NSDictionary *original, NSDictionary *values, NSString *newKey, NSError **error);

NSDictionary *LoadConfigAt(NSURL *file, NSError **error);
BOOL SaveConfigAt(NSURL *file, NSString *service, NSDictionary *original,
                  NSDictionary *values, NSString *newKey, NSError **error);

NSURL *ConfigEndpoint(NSDictionary *config, NSError **error);
NSString *ConfigAPIKey(NSURL *endpoint, NSError **error);
NSString *ConfigAPIKeyForService(NSURL *endpoint, NSString *service, NSError **error);
