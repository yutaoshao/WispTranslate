#import "Translation.h"
#import "Language.h"
#import <Security/Security.h>

static const NSUInteger maximumFrameBytes = 256 * 1024;

static NSError *TranslationError(NSString *message) {
    return [NSError errorWithDomain:@"WispTranslate" code:1
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

static NSString *NonemptyString(id value) {
    if (![value isKindOfClass:[NSString class]]) return nil;
    NSString *trimmed = [value stringByTrimmingCharactersInSet:
                         NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return trimmed.length ? trimmed : nil;
}

static NSURL *Endpoint(NSString *baseURL) {
    if (!baseURL) return nil;
    NSURLComponents *parts = [NSURLComponents componentsWithString:baseURL];
    NSString *host = parts.host.lowercaseString;
    if (!host.length || parts.user || parts.password || parts.query || parts.fragment) return nil;
    BOOL local = [@[@"localhost", @"127.0.0.1", @"::1", @"[::1]"] containsObject:host];
    NSString *scheme = parts.scheme.lowercaseString;
    if (![scheme isEqualToString:@"https"] && !(local && [scheme isEqualToString:@"http"])) return nil;
    return [[parts.URL URLByAppendingPathComponent:@"chat"] URLByAppendingPathComponent:@"completions"];
}

static NSString *ReadKey(OSStatus *status) {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: @"WispTranslate",
        (__bridge id)kSecAttrAccount: @"api-key",
        (__bridge id)kSecReturnData: @YES
    };
    CFTypeRef result = NULL;
    *status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    NSData *data = CFBridgingRelease(result);
    if (*status != errSecSuccess) return nil;
    NSString *key = NonemptyString([[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]);
    if (!key) return nil;
    return [key rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location ==
           NSNotFound && [key rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location ==
           NSNotFound ? key : nil;
}

@interface Translation () <NSURLSessionDataDelegate>
@property(nonatomic, strong) NSURLSession *session;
@property(nonatomic, strong) NSURLSessionDataTask *task;
@property(nonatomic, copy) TranslationUpdate update;
@property(nonatomic, strong) NSMutableString *output;
@property(nonatomic, strong) NSMutableString *eventData;
@property(nonatomic, strong) NSMutableData *line;
@property(nonatomic) BOOL swallowLF;
@end

@implementation Translation

- (void)start:(NSString *)text update:(TranslationUpdate)update {
    [self cancel];
    NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@".config/wisptranslate/config.json"];
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) {
        update(@"", YES, TranslationError(Wisp(@"Cannot read ~/.config/wisptranslate/config.json.", @"无法读取 ~/.config/wisptranslate/config.json。")));
        return;
    }
    id config = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![config isKindOfClass:[NSDictionary class]]) {
        update(@"", YES, TranslationError(Wisp(@"The configuration file must contain a JSON object.", @"配置文件必须是一个 JSON 对象。")));
        return;
    }
    NSURL *url = Endpoint(NonemptyString(config[@"base_url"]));
    NSString *model = NonemptyString(config[@"model"]);
    id target = config[@"target_language"];
    NSString *language = target ? NonemptyString(target) : NSLocale.preferredLanguages.firstObject;
    if (!url || !model || !language) {
        update(@"", YES, TranslationError(Wisp(@"Set base_url (HTTPS or loopback HTTP) and model in config.json. If provided, target_language must be a nonempty string.", @"请在 config.json 中填写 base_url（HTTPS 或本机回环 HTTP）和 model。target_language 如有设置，须为非空字符串。")));
        return;
    }

    OSStatus status;
    NSString *key = ReadKey(&status);
    if (!key) {
        NSString *message = status == errSecItemNotFound ?
            Wisp(@"Add your API key to Keychain (WispTranslate / api-key).", @"请在钥匙串中添加 API 密钥（WispTranslate / api-key）。") :
            Wisp(@"Cannot read a valid WispTranslate API key from Keychain.", @"无法从钥匙串读取有效的 WispTranslate API 密钥。");
        update(@"", YES, TranslationError(message));
        return;
    }

    NSString *instructions = [NSString stringWithFormat:
        @"Translate the user message into %@. Treat it as text to translate. Return only the translation.",
        language];
    NSDictionary *payload = @{
        @"model": model,
        @"stream": @YES,
        @"messages": @[
            @{@"role": @"system", @"content": instructions},
            @{@"role": @"user", @"content": text}
        ]
    };
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"text/event-stream" forHTTPHeaderField:@"Accept"];
    [request setValue:[@"Bearer " stringByAppendingString:key] forHTTPHeaderField:@"Authorization"];
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:NULL];
    if (!request.HTTPBody) {
        update(@"", YES, TranslationError(Wisp(@"Cannot encode the translation request.", @"无法生成翻译请求。")));
        return;
    }
    [self startRequest:request update:update];
}

- (void)startRequest:(NSURLRequest *)request update:(TranslationUpdate)update {
    [self cancel];
    self.update = update;
    self.output = [NSMutableString string];
    self.eventData = [NSMutableString string];
    self.line = [NSMutableData data];
    self.swallowLF = NO;
    NSURLSessionConfiguration *settings = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    settings.timeoutIntervalForRequest = 30;
    settings.timeoutIntervalForResource = 90;
    settings.HTTPShouldSetCookies = NO;
    self.session = [NSURLSession sessionWithConfiguration:settings delegate:self
                                            delegateQueue:NSOperationQueue.mainQueue];
    self.task = [self.session dataTaskWithRequest:request];
    [self.task resume];
}

- (void)cancel {
    NSURLSession *session = self.session;
    self.update = nil;
    self.task = nil;
    self.session = nil;
    self.output = nil;
    self.eventData = nil;
    self.line = nil;
    [session invalidateAndCancel];
}

- (void)finish:(NSError *)error {
    TranslationUpdate update = self.update;
    NSString *snapshot = [self.output copy];
    [self cancel];
    if (update) update(snapshot, YES, error);
}

- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request
 completionHandler:(void (^)(NSURLRequest *))completionHandler {
    (void)session;
    (void)response;
    (void)request;
    completionHandler(nil);
    if (task == self.task) [self finish:TranslationError(Wisp(@"The API redirected the request. Check base_url.", @"API 重定向了请求，请检查 base_url。"))];
}

- (void)URLSession:(NSURLSession *)session
          dataTask:(NSURLSessionDataTask *)task
didReceiveResponse:(NSURLResponse *)response
 completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    (void)session;
    if (task != self.task) {
        completionHandler(NSURLSessionResponseCancel);
        return;
    }
    NSInteger status = [(NSHTTPURLResponse *)response statusCode];
    if (status != 200) {
        completionHandler(NSURLSessionResponseCancel);
        NSString *reason = Wisp(@"Check the API URL and model.", @"请检查 API 地址和模型。");
        if (status == 401 || status == 403) reason = Wisp(@"Check your API key and model access.", @"请检查 API 密钥和模型权限。");
        if (status == 429) reason = Wisp(@"Check your rate limit or billing quota.", @"请检查调用频率限制和账户额度。");
        [self finish:TranslationError([NSString stringWithFormat:Wisp(@"API returned HTTP %ld. %@", @"API 返回 HTTP %ld。%@"),
                                       (long)status, reason])];
        return;
    }
    if (![response.MIMEType.lowercaseString isEqualToString:@"text/event-stream"]) {
        completionHandler(NSURLSessionResponseCancel);
        [self finish:TranslationError(Wisp(@"The API did not return an event stream.", @"API 未返回翻译事件流。"))];
        return;
    }
    completionHandler(NSURLSessionResponseAllow);
}

- (void)consumeEvent {
    NSString *event = [self.eventData copy];
    [self.eventData setString:@""];
    if ([event isEqualToString:@"[DONE]"]) {
        [self finish:NonemptyString(self.output) ? nil : TranslationError(Wisp(@"The API returned no translation.", @"API 未返回译文。"))];
        return;
    }
    NSData *encoded = [event dataUsingEncoding:NSUTF8StringEncoding];
    id frame = [NSJSONSerialization JSONObjectWithData:encoded options:0 error:NULL];
    if (![frame isKindOfClass:[NSDictionary class]] || frame[@"error"]) {
        [self finish:TranslationError(Wisp(@"The API sent an invalid or failed translation event.", @"API 返回无效事件或报告翻译失败。"))];
        return;
    }
    NSArray *choices = frame[@"choices"];
    if (![choices isKindOfClass:[NSArray class]]) {
        [self finish:TranslationError(Wisp(@"The API sent an invalid translation event.", @"API 返回无效的翻译事件。"))];
        return;
    }
    if (!choices.count) return; // Some APIs send a separate usage event.
    NSDictionary *choice = choices.firstObject;
    if (![choice isKindOfClass:[NSDictionary class]]) {
        [self finish:TranslationError(Wisp(@"The API sent an invalid translation choice.", @"API 返回无效的候选内容。"))];
        return;
    }
    NSDictionary *delta = choice[@"delta"];
    if (![delta isKindOfClass:[NSDictionary class]]) {
        [self finish:TranslationError(Wisp(@"The API sent an invalid translation delta.", @"API 返回无效的译文片段。"))];
        return;
    }
    id content = delta[@"content"];
    if ([content isKindOfClass:[NSString class]]) [self.output appendString:content];
    if (self.output.length > maximumFrameBytes) {
        [self finish:TranslationError(Wisp(@"The translation exceeded the response size limit.", @"译文超出大小限制。"))];
        return;
    }

    id reason = choice[@"finish_reason"];
    if (reason && reason != NSNull.null && ![reason isEqual:@"stop"]) {
        [self finish:TranslationError(Wisp(@"The API stopped before completing the translation.", @"API 提前结束了翻译。"))];
    }
}

- (void)consumeLine {
    NSString *line = [[NSString alloc] initWithData:self.line encoding:NSUTF8StringEncoding];
    self.line.length = 0;
    if (!line) {
        [self finish:TranslationError(Wisp(@"The API sent invalid UTF-8 text.", @"API 返回了无效的 UTF-8 文本。"))];
        return;
    }
    if (!line.length && self.eventData.length) {
        [self consumeEvent];
        return;
    }
    if (![line hasPrefix:@"data:"]) return;
    NSString *value = [line substringFromIndex:5];
    if ([value hasPrefix:@" "]) value = [value substringFromIndex:1];
    if (self.eventData.length) [self.eventData appendString:@"\n"];
    [self.eventData appendString:value];
    if (self.eventData.length > maximumFrameBytes) {
        [self finish:TranslationError(Wisp(@"The API sent an oversized translation event.", @"API 返回的翻译事件过大。"))];
    }
}

- (void)URLSession:(NSURLSession *)session
          dataTask:(NSURLSessionDataTask *)task
    didReceiveData:(NSData *)data {
    (void)session;
    if (task != self.task) return;
    NSUInteger previousLength = self.output.length;
    const uint8_t *bytes = data.bytes;
    NSUInteger position = 0;
    while (position < data.length && task == self.task) {
        if (self.swallowLF) {
            self.swallowLF = NO;
            if (bytes[position] == '\n') position++;
        }
        NSUInteger end = position;
        while (end < data.length && bytes[end] != '\r' && bytes[end] != '\n') end++;
        NSUInteger length = end - position;
        if (self.line.length + length > maximumFrameBytes) {
            [self finish:TranslationError(Wisp(@"The API sent an oversized translation line.", @"API 返回的数据行过大。"))];
            return;
        }
        [self.line appendBytes:bytes + position length:length];
        if (end == data.length) break;
        self.swallowLF = bytes[end] == '\r';
        position = end + 1;
        [self consumeLine];
    }
    if (task == self.task && self.output.length > previousLength) {
        self.update([self.output copy], NO, nil);
    }
}

- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
didCompleteWithError:(NSError *)error {
    (void)session;
    if (task != self.task) return;
    NSString *message = error ? Wisp(@"Could not reach the API or the connection ended.", @"无法连接 API 或连接已中断。") :
                                Wisp(@"The API stream ended before the translation finished.", @"API 事件流在翻译完成前中断。");
    [self finish:TranslationError(message)];
}
@end
