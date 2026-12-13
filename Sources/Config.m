#import "Wisp.h"
#import <Security/Security.h>
#import <fcntl.h>
#import <sys/file.h>
#import <unistd.h>

static NSString *const keyService = @"WispTranslate";

static NSError *ConfigError(NSString *english, NSString *chinese) {
    return [NSError errorWithDomain:@"WispTranslate.Config" code:1
                           userInfo:@{NSLocalizedDescriptionKey: Wisp(english, chinese)}];
}

static NSURL *ConfigFile(void) {
    return [NSURL fileURLWithPath:[NSHomeDirectory() stringByAppendingPathComponent:
                                   @".config/wisptranslate/config.json"]];
}

static NSString *Trim(id value) {
    if (![value isKindOfClass:NSString.class]) return nil;
    return [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSString *ValidKey(id value) {
    NSString *key = Trim(value);
    NSCharacterSet *nonASCII = [[NSCharacterSet characterSetWithRange:NSMakeRange(33, 94)] invertedSet];
    return key.length && [key rangeOfCharacterFromSet:nonASCII].location == NSNotFound ? key : nil;
}

static NSURL *BaseURL(id value) {
    NSString *base = Trim(value);
    if (!base.length) return nil;
    NSURLComponents *parts = [NSURLComponents componentsWithString:base];
    NSString *host = parts.host.lowercaseString;
    if (!host.length || parts.user || parts.password || parts.query || parts.fragment) return nil;
    BOOL local = [@[@"localhost", @"127.0.0.1", @"::1", @"[::1]"] containsObject:host];
    NSString *scheme = parts.scheme.lowercaseString;
    if (![scheme isEqualToString:@"https"] && !(local && [scheme isEqualToString:@"http"])) return nil;
    if (parts.port && (parts.port.integerValue < 1 || parts.port.integerValue > 65535)) return nil;
    return parts.URL;
}

static NSData *Origin(NSURL *url) {
    if (!url) return nil;
    NSURLComponents *parts = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    NSString *scheme = parts.scheme.lowercaseString;
    NSNumber *port = parts.port ?: ([scheme isEqualToString:@"https"] ? @443 : @80);
    NSString *origin = [NSString stringWithFormat:@"%@://%@:%@", scheme, parts.host.lowercaseString, port];
    return [origin dataUsingEncoding:NSUTF8StringEncoding];
}

NSURL *ConfigEndpoint(NSDictionary *config, NSError **error) {
    NSURL *base = BaseURL(config[@"base_url"]);
    id language = config[@"target_language"];
    if (!base || !Trim(config[@"model"]).length || (language && !Trim(language).length)) {
        if (error) *error = ConfigError(@"Set an API Base URL and model. The URL must use HTTPS or loopback HTTP.",
                                        @"请填写 API 地址和模型。地址须使用 HTTPS 或本机回环 HTTP。");
        return nil;
    }
    return [[base URLByAppendingPathComponent:@"chat"] URLByAppendingPathComponent:@"completions"];
}

NSDictionary *LoadConfigAt(NSURL *file, NSError **error) {
    NSError *readError;
    NSData *data = [NSData dataWithContentsOfURL:file options:0 error:&readError];
    if (!data) {
        if ([readError.domain isEqualToString:NSCocoaErrorDomain] &&
            (readError.code == NSFileReadNoSuchFileError || readError.code == NSFileNoSuchFileError))
            return @{};
        if (error) *error = ConfigError(@"Cannot read the configuration file.", @"无法读取配置文件。");
        return nil;
    }
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([json isKindOfClass:NSDictionary.class]) {
        for (NSString *field in @[@"model", @"base_url", @"target_language"]) {
            if (json[field] && ![json[field] isKindOfClass:NSString.class]) {
                if (error) *error = ConfigError(@"Configuration values must be text.", @"配置项必须为文本。");
                return nil;
            }
        }
        return json;
    }
    if (error) *error = ConfigError(@"The configuration file must contain a JSON object.",
                                    @"配置文件必须是一个 JSON 对象。");
    return nil;
}

NSDictionary *LoadConfig(NSError **error) {
    return LoadConfigAt(ConfigFile(), error);
}

static NSDictionary *KeyQuery(NSString *service) {
    return @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: service,
        (__bridge id)kSecAttrAccount: @"api-key"
    };
}

static NSDictionary *ReadKeyItem(NSString *service, OSStatus *status) {
    NSMutableDictionary *query = [KeyQuery(service) mutableCopy];
    query[(__bridge id)kSecReturnData] = @YES;
    query[(__bridge id)kSecReturnAttributes] = @YES;
    CFTypeRef result = NULL;
    *status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    return CFBridgingRelease(result);
}

NSString *ConfigAPIKeyForService(NSURL *endpoint, NSString *service, NSError **error) {
    OSStatus status;
    NSDictionary *item = ReadKeyItem(service, &status);
    NSData *boundOrigin = item[(__bridge id)kSecAttrGeneric];
    if (boundOrigin.length && ![boundOrigin isEqualToData:Origin(endpoint)]) {
        if (error) *error = ConfigError(@"The saved key belongs to another API address. Enter the key in Settings.",
                                        @"已保存的密钥属于其他 API 地址。请在设置中输入密钥。");
        return nil;
    }
    NSData *data = item[(__bridge id)kSecValueData];
    NSString *key = data ? ValidKey([[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]) : nil;
    if (key) return key;
    if (error) *error = status == errSecItemNotFound ?
        ConfigError(@"Add your API key in Settings.", @"请在设置中添加 API 密钥。") :
        ConfigError(@"Cannot read a valid API key from Keychain.", @"无法从钥匙串读取有效的 API 密钥。");
    return nil;
}

NSString *ConfigAPIKey(NSURL *endpoint, NSError **error) {
    return ConfigAPIKeyForService(endpoint, keyService, error);
}

static BOOL SaveLocked(NSURL *file, NSString *service, NSDictionary *original,
                       NSDictionary *values, NSString *newKey, NSError **error) {
    NSDictionary *current = LoadConfigAt(file, error);
    if (!current) return NO;
    if (![current isEqualToDictionary:original]) {
        if (error) *error = ConfigError(@"The configuration changed. Reopen Settings and try again.",
                                        @"配置已变更。请重新打开设置后重试。");
        return NO;
    }

    NSMutableDictionary *updated = [current mutableCopy];
    updated[@"base_url"] = Trim(values[@"base_url"]);
    updated[@"model"] = Trim(values[@"model"]);
    id rawLanguage = values[@"target_language"];
    NSString *language = Trim(rawLanguage);
    if (rawLanguage && !language) {
        if (error) *error = ConfigError(@"The target language must be text.", @"目标语言必须是字符串。");
        return NO;
    }
    updated[@"target_language"] = language.length ? language : nil;
    NSURL *endpoint = ConfigEndpoint(updated, error);
    if (!endpoint) return NO;
    NSData *newOrigin = Origin(endpoint);

    NSString *key = ValidKey(newKey);
    if (newKey.length && !key) {
        if (error) *error = ConfigError(@"The API key must contain printable ASCII with no spaces.",
                                        @"API 密钥必须是无空格的可打印 ASCII 字符。");
        return NO;
    }
    if (!key && ![newOrigin isEqualToData:Origin(BaseURL(current[@"base_url"]))]) {
        if (error) *error = ConfigError(@"Enter an API key when setting or changing the API address.",
                                        @"首次配置或更换 API 地址时，请输入 API 密钥。");
        return NO;
    }

    NSData *json = [NSJSONSerialization dataWithJSONObject:updated
        options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:NULL];
    if (!json) {
        if (error) *error = ConfigError(@"Cannot encode the configuration.", @"无法生成配置文件。");
        return NO;
    }

    NSDictionary *query = KeyQuery(service);
    NSDictionary *oldItem = nil;
    if (key) {
        OSStatus status;
        oldItem = ReadKeyItem(service, &status);
        if (status == errSecSuccess) {
            NSDictionary *secret = @{
                (__bridge id)kSecValueData: [key dataUsingEncoding:NSUTF8StringEncoding],
                (__bridge id)kSecAttrGeneric: newOrigin
            };
            status = SecItemUpdate((__bridge CFDictionaryRef)query, (__bridge CFDictionaryRef)secret);
        } else if (status == errSecItemNotFound) {
            NSMutableDictionary *item = [query mutableCopy];
            item[(__bridge id)kSecValueData] = [key dataUsingEncoding:NSUTF8StringEncoding];
            item[(__bridge id)kSecAttrGeneric] = newOrigin;
            status = SecItemAdd((__bridge CFDictionaryRef)item, NULL);
        }
        if (status != errSecSuccess) {
            if (error) *error = ConfigError(@"Cannot save the API key to Keychain.",
                                            @"无法将 API 密钥保存到钥匙串。");
            return NO;
        }
    }
    if ([json writeToURL:file options:NSDataWritingAtomic error:NULL]) return YES;

    // The origin is saved with the key so a failed rollback cannot send it to the old host.
    OSStatus rollback = errSecSuccess;
    if (key && oldItem) {
        NSDictionary *secret = @{
            (__bridge id)kSecValueData: oldItem[(__bridge id)kSecValueData],
            (__bridge id)kSecAttrGeneric: oldItem[(__bridge id)kSecAttrGeneric] ?: NSData.data
        };
        rollback = SecItemUpdate((__bridge CFDictionaryRef)query, (__bridge CFDictionaryRef)secret);
    } else if (key) {
        rollback = SecItemDelete((__bridge CFDictionaryRef)query);
    }
    if (error) *error = rollback == errSecSuccess ?
        ConfigError(@"Cannot save the configuration file.", @"无法保存配置文件。") :
        ConfigError(@"Cannot save the configuration or restore the old key. Reenter your API key.",
                    @"无法保存配置或恢复旧密钥，请重新输入 API 密钥。");
    return NO;
}

BOOL SaveConfigAt(NSURL *file, NSString *service, NSDictionary *original,
                  NSDictionary *values, NSString *newKey, NSError **error) {
    NSURL *directory = [file URLByDeletingLastPathComponent];
    if (![NSFileManager.defaultManager createDirectoryAtURL:directory withIntermediateDirectories:YES
        attributes:@{NSFilePosixPermissions: @0700} error:NULL]) {
        if (error) *error = ConfigError(@"Cannot create the configuration directory.",
                                        @"无法创建配置目录。");
        return NO;
    }
    NSString *lockPath = [file.path stringByAppendingString:@".lock"];
    int lock = open(lockPath.fileSystemRepresentation, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (lock == -1 || flock(lock, LOCK_EX | LOCK_NB) != 0) {
        if (lock != -1) close(lock);
        if (error) *error = ConfigError(@"Cannot lock the configuration. Try saving again.",
                                        @"无法锁定配置，请重试。");
        return NO;
    }
    BOOL saved = SaveLocked(file, service, original, values, newKey, error);
    close(lock);
    return saved;
}

BOOL SaveConfig(NSDictionary *original, NSDictionary *values, NSString *newKey, NSError **error) {
    return SaveConfigAt(ConfigFile(), keyService, original, values, newKey, error);
}
