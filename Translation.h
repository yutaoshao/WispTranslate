#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^TranslationUpdate)(NSString *text, BOOL done, NSError * _Nullable error);

// Call from the main thread. Updates also arrive on the main thread.
@interface Translation : NSObject
- (void)start:(NSString *)text update:(TranslationUpdate)update;
- (void)cancel;
@end

NS_ASSUME_NONNULL_END
