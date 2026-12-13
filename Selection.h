#import <Cocoa/Cocoa.h>

@interface Selection : NSObject
@property(nonatomic, readonly) NSString *text;
@property(nonatomic, readonly) pid_t pid;
+ (instancetype)readFor:(NSRunningApplication *)app;
- (void)copyOnClick:(void (^)(NSString *))completion;
@end

NSRect PanelFrame(NSPoint anchor, NSSize size, NSRect visible);
