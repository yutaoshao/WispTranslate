#import "Wisp.h"
#import <Security/Security.h>
#import <sys/stat.h>

static void TestConfig(NSURL *file, NSString *service) {
    NSError *error;
    NSDictionary *empty = LoadConfigAt(file, &error);
    NSCAssert(empty && !empty.count, @"A missing file represents an empty config.");
    NSDictionary *input = @{@"base_url": @" https://api.example.org/v1/ ", @"model": @" small "};
    NSCAssert(!SaveConfigAt(file, service, empty, input, @"", &error) && error,
              @"Initial setup requires a key.");
    NSCAssert(SaveConfigAt(file, service, empty, input, @"fixture-initial", &error),
              @"Initial save failed: %@", error);

    NSDictionary *initial = LoadConfigAt(file, &error);
    NSURL *initialEndpoint = ConfigEndpoint(initial, &error);
    NSCAssert([initialEndpoint.absoluteString isEqual:@"https://api.example.org/v1/chat/completions"],
              @"Endpoint must preserve the API path.");
    NSCAssert([initial[@"model"] isEqual:@"small"], @"Save trims leading and trailing spaces.");
    NSCAssert([ConfigAPIKeyForService(initialEndpoint, service, &error) isEqual:@"fixture-initial"],
              @"The Keychain item must be readable at its configured origin.");

    NSMutableDictionary *withExtra = [initial mutableCopy];
    withExtra[@"other"] = @[@"preserve"];
    NSData *extended = [NSJSONSerialization dataWithJSONObject:withExtra options:0 error:NULL];
    NSCAssert([extended writeToURL:file options:NSDataWritingAtomic error:NULL], @"Seed unrelated settings.");
    NSDictionary *edited = @{@"base_url": @"https://api.example.org:443/custom", @"model": @"large",
                              @"target_language": @"zh-Hans"};
    NSCAssert(!SaveConfigAt(file, service, initial, edited, @"", &error), @"Reject stale snapshots.");
    NSCAssert(SaveConfigAt(file, service, withExtra, edited, @"", &error), @"Same-origin edit failed.");
    NSDictionary *current = LoadConfigAt(file, &error);
    NSCAssert([current[@"other"] isEqual:withExtra[@"other"]], @"Unrelated fields must be preserved.");
    NSCAssert([current[@"target_language"] isEqual:@"zh-Hans"], @"Explicit target was not persisted.");
    NSCAssert([ConfigAPIKeyForService(ConfigEndpoint(current, &error), service, &error)
                isEqual:@"fixture-initial"], @"A blank key must preserve the original.");

    NSDictionary *replacement = @{@"base_url": @"https://different.example.org/v1", @"model": @"different"};
    NSURL *replacementEndpoint = ConfigEndpoint(replacement, &error);
    NSCAssert(!SaveConfigAt(file, service, current, replacement, @"", &error), @"Host change requires a key.");
    NSCAssert(!ConfigAPIKeyForService(replacementEndpoint, service, &error),
              @"Origin checking prevents sending a saved key to the wrong host.");

    NSString *directory = [file URLByDeletingLastPathComponent].path;
    NSCAssert(chmod(directory.fileSystemRepresentation, 0500) == 0, @"Make the config directory read-only.");
    @try {
        NSCAssert(!SaveConfigAt(file, service, current, replacement, @"fixture-replacement", &error),
                  @"A read-only directory must prevent atomic replacement.");
        NSCAssert([LoadConfigAt(file, &error) isEqual:current], @"A failed save must preserve the config.");
        NSCAssert([ConfigAPIKeyForService(initialEndpoint, service, &error) isEqual:@"fixture-initial"],
                  @"A failed save must restore the previous key.");
    } @finally {
        chmod(directory.fileSystemRepresentation, 0700);
    }

    NSCAssert(SaveConfigAt(file, service, current, replacement, @"fixture-replacement", &error),
              @"The provider change with a fresh key failed: %@", error);
    NSCAssert(![LoadConfigAt(file, &error) objectForKey:@"target_language"], @"Omitting a target resets Auto.");
    NSCAssert(!ConfigAPIKeyForService(initialEndpoint, service, &error),
              @"A key for the replacement origin cannot be reused at the previous origin.");
    NSCAssert([ConfigAPIKeyForService(replacementEndpoint, service, &error) isEqual:@"fixture-replacement"],
              @"The newly saved key must work at the replacement origin.");
    NSCAssert(!ConfigEndpoint(@{@"base_url": @"http://api.example.org", @"model": @"m"}, &error),
              @"Plain HTTP is limited to loopback addresses.");
    NSCAssert(ConfigEndpoint(@{@"base_url": @"http://[::1]:8080/v1", @"model": @"m"}, &error),
              @"IPv6 loopback may use plain HTTP.");
}

int main(void) {
    @autoreleasepool {
        NSString *service = [@"WispTranslate.ConfigTests." stringByAppendingString:NSUUID.UUID.UUIDString];
        NSURL *folder = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:service]];
        NSURL *file = [folder URLByAppendingPathComponent:@"config.json"];
        int failed = 0;
        @try {
            TestConfig(file, service);
        } @catch (NSException *exception) {
            NSLog(@"%@", exception.reason);
            failed = 1;
        } @finally {
            NSDictionary *query = @{
                (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
                (__bridge id)kSecAttrService: service,
                (__bridge id)kSecAttrAccount: @"api-key"
            };
            OSStatus status = SecItemDelete((__bridge CFDictionaryRef)query);
            if (status != errSecSuccess && status != errSecItemNotFound) {
                NSLog(@"Could not remove the test Keychain item (%d).", (int)status);
                failed = 1;
            }
            [NSFileManager.defaultManager removeItemAtURL:folder error:NULL];
        }
        if (!failed) puts("Configuration and Keychain integration tests passed.");
        return failed;
    }
}
