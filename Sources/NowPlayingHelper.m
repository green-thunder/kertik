// Since macOS 15.4 the private MediaRemote framework answers only programs signed by Apple.
// So the app loads this library into /usr/bin/perl, which is one (see NowPlaying.swift).
// stdout: one JSON object per line, whenever what is playing changes.
// stdin: "command <MRMediaRemoteCommand>" or "seek <seconds>" per line. Exits when the app closes it.
#import <Foundation/Foundation.h>

extern void MRMediaRemoteRegisterForNowPlayingNotifications(dispatch_queue_t);
extern void MRMediaRemoteGetNowPlayingInfo(dispatch_queue_t, void (^)(CFDictionaryRef));
extern void MRMediaRemoteGetNowPlayingClient(dispatch_queue_t, void (^)(CFTypeRef));
extern CFStringRef MRNowPlayingClientGetBundleIdentifier(CFTypeRef);
extern CFStringRef MRNowPlayingClientGetParentAppBundleIdentifier(CFTypeRef);
extern Boolean MRMediaRemoteSendCommand(int, CFDictionaryRef);
extern void MRMediaRemoteSetElapsedTime(double);

static void emit(void) {
    static NSData *last;
    dispatch_queue_t main = dispatch_get_main_queue();
    MRMediaRemoteGetNowPlayingClient(main, ^(CFTypeRef client) {
        // Sound from a web view comes from a WebKit process: its parent is the app, such as Safari or Kertik itself.
        CFStringRef app = client ? MRNowPlayingClientGetParentAppBundleIdentifier(client) : NULL;
        if (client && !app) app = MRNowPlayingClientGetBundleIdentifier(client);
        NSString *bundleID = [(__bridge NSString *)app copy];
        MRMediaRemoteGetNowPlayingInfo(main, ^(CFDictionaryRef raw) {
            NSDictionary *info = (__bridge NSDictionary *)raw;
            id (^get)(NSString *) = ^id(NSString *key) {
                return info[[@"kMRMediaRemoteNowPlayingInfo" stringByAppendingString:key]];
            };
            NSMutableDictionary *out = [NSMutableDictionary dictionary];
            out[@"title"] = get(@"Title");
            out[@"artist"] = get(@"Artist");
            out[@"album"] = get(@"Album");
            out[@"duration"] = get(@"Duration");
            out[@"elapsed"] = get(@"ElapsedTime");
            out[@"rate"] = get(@"PlaybackRate");
            NSDate *timestamp = get(@"Timestamp");
            if (timestamp) out[@"timestamp"] = @(timestamp.timeIntervalSince1970);
            out[@"art"] = [get(@"ArtworkData") base64EncodedStringWithOptions:0];
            out[@"app"] = bundleID;
            // Live streams report an infinite duration, which JSON cannot hold.
            for (NSString *key in out.allKeys)
                if ([out[key] isKindOfClass:NSNumber.class] && !isfinite([out[key] doubleValue])) [out removeObjectForKey:key];
            NSData *line = [NSJSONSerialization dataWithJSONObject:out options:NSJSONWritingSortedKeys error:nil];
            if (!line || [line isEqual:last]) return;
            last = line;
            fwrite(line.bytes, 1, line.length, stdout);
            fputc('\n', stdout);
            fflush(stdout);
        });
    });
}

void kertik_now_playing(void) {
    MRMediaRemoteRegisterForNowPlayingNotifications(dispatch_get_main_queue());
    for (NSString *name in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                             @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
                             @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification"])
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *n) { emit(); }];
    emit();
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        char line[64];
        while (fgets(line, sizeof line, stdin)) {
            int command;
            double seconds;
            if (sscanf(line, "command %d", &command) == 1) MRMediaRemoteSendCommand(command, NULL);
            else if (sscanf(line, "seek %lf", &seconds) == 1) MRMediaRemoteSetElapsedTime(seconds);
        }
        exit(0);
    });
    [NSRunLoop.mainRunLoop run];
}
