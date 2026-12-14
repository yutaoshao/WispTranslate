#import "Wisp.h"

@interface Translation (HTTPIntegration)
- (NSURLRequest *)requestForURL:(NSURL *)url model:(NSString *)model key:(NSString *)key
                       language:(NSString *)language text:(NSString *)text plain:(NSURLRequest **)plain;
- (void)startRequest:(NSURLRequest *)request plain:(NSURLRequest *)plain update:(TranslationUpdate)update;
@end

static BOOL Run(NSURL *origin, NSString *path, NSString *text, NSString *errorFragment) {
    Translation *translation = [Translation new];
    NSURL *url = [origin URLByAppendingPathComponent:path];
    NSURLRequest *request = [NSURLRequest requestWithURL:url];
    NSURLRequest *plain = [path hasPrefix:@"json-"] ? [NSURLRequest requestWithURL:[origin URLByAppendingPathComponent:@"success.sse"]] : nil;
    __block BOOL leaked = NO;
    __block BOOL completed = NO;
    __block BOOL passed = NO;
    [translation startRequest:request plain:plain update:^(NSString *received, BOOL done, NSError *error) {
        if (!done) { leaked |= [received containsString:@"{"]; return; }
        completed = YES;
        passed = !leaked && NSThread.isMainThread && [received isEqualToString:text] &&
            (errorFragment ? [error.localizedDescription containsString:errorFragment] : !error);
        if (!passed) NSLog(@"%@ returned %@ / %@.", path, received, error);
    }];

    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:3];
    while (!completed && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    [translation cancel];
    if (!completed) NSLog(@"Timed out: %@", path);
    return passed;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc < 2) return 2;
        NSURL *origin = [NSURL URLWithString:@(argv[1])];
        Translation *translation = [Translation new];
        NSURL *provider = [NSURL URLWithString:@"https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions"];
        for (NSURL *url in @[provider, origin]) {
            for (NSString *model in @[@"qwen4-35b-a3b", @"other"]) {
                NSURLRequest *plain = nil;
                NSURLRequest *built = [translation requestForURL:url model:model key:@"test" language:@"zh-Hans" text:@"Hello" plain:&plain];
                NSDictionary *body = [NSJSONSerialization JSONObjectWithData:built.HTTPBody options:0 error:NULL];
                NSArray *messages = body[@"messages"];
                NSString *prompt = messages.firstObject[@"content"];
                if (messages.count != 2 || ![messages.firstObject[@"role"] isEqual:@"system"] ||
                    ![prompt containsString:@"Simplified Chinese"] || ![prompt containsString:@"Return only one"] ||
                    ![messages.lastObject[@"role"] isEqual:@"user"] || ![messages.lastObject[@"content"] isEqual:@"Hello"]) return 1;
                if (![body[@"stream"] boolValue] || ![body[@"model"] isEqual:model]) return 1;
                if ([url isEqual:provider] && [model isEqual:@"qwen4-35b-a3b"]) {
                    if (![body[@"response_format"][@"type"] isEqual:@"json_object"] || ![prompt containsString:@"JSON"] || !plain) return 1;
                    if (![body[@"enable_thinking"] isEqual:@NO] || ![body[@"temperature"] isEqual:@0]) return 1;
                } else if (plain || body[@"response_format"] || body[@"enable_thinking"] || body[@"temperature"]) return 1;
            }
        }
        NSURLRequest *request = [NSURLRequest requestWithURL:[origin URLByAppendingPathComponent:@"success.sse"]];
        __block BOOL cancelledUpdate = NO;
        [translation startRequest:request plain:nil update:^(__unused NSString *text, __unused BOOL done, __unused NSError *error) {
            cancelledUpdate = YES;
        }];
        [translation cancel];

        BOOL passed = Run(origin, @"success.sse", @"你好，世界🌍", nil) &&
                      Run(origin, @"json-ok.sse", @"你好", nil) &&
                      Run(origin, @"json-invalid.sse", @"", @"Invalid translation JSON") &&
                      Run(origin, @"json-unsupported", @"你好，世界🌍", nil) &&
                      Run(origin, @"json-unrelated", @"", @"HTTP 400") &&
                      Run(origin, @"incomplete.sse", @"你好", @"before") &&
                      Run(origin, @"empty.sse", @"", @"no translation") &&
                      Run(origin, @"invalid.sse", @"", @"invalid") &&
                      Run(origin, @"invalid-utf8.sse", @"", @"UTF-8") &&
                      Run(origin, @"oversized.sse", @"", @"oversized") &&
                      Run(origin, @"filtered.sse", @"你好", @"before") &&
                      Run(origin, @"missing", @"", @"HTTP 404") &&
                      Run(origin, @"redirect", @"", @"redirected") &&
                      Run(origin, @"plain.txt", @"", @"event stream");
        if (cancelledUpdate) NSLog(@"A cancelled request called its update handler.");
        if (!passed || cancelledUpdate) return 1;
        puts("Translation HTTP integration tests passed.");
    }
    return 0;
}
