#import <Foundation/Foundation.h>

static inline NSString *Wisp(NSString *english, NSString *chinese) {
    NSString *language = [NSUserDefaults.standardUserDefaults stringForKey:@"InterfaceLanguage"];
    if (!language) language = NSLocale.preferredLanguages.firstObject;
    return [language hasPrefix:@"zh"] ? chinese : english;
}
