// Since macOS 15.4 the private MediaRemote framework answers only programs signed by Apple.
// So the app loads this library into /usr/bin/perl, which is one (see NowPlaying.swift).
// stdout: one JSON object per line, whenever what is playing changes. The cover is in a song's first line only.
// stdin: "command <MRMediaRemoteCommand> [<mode>]" or "seek <seconds>" per line. Exits when the app closes it.
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>

extern void MRMediaRemoteRegisterForNowPlayingNotifications(dispatch_queue_t);
extern void MRMediaRemoteGetNowPlayingInfo(dispatch_queue_t, void (^)(CFDictionaryRef));
extern void MRMediaRemoteGetNowPlayingClient(dispatch_queue_t, void (^)(CFTypeRef));
extern CFStringRef MRNowPlayingClientGetBundleIdentifier(CFTypeRef);
extern CFStringRef MRNowPlayingClientGetParentAppBundleIdentifier(CFTypeRef);
extern Boolean MRMediaRemoteSendCommand(int, CFDictionaryRef);
extern void MRMediaRemoteSetElapsedTime(double);
extern void MRMediaRemoteGetSupportedCommands(dispatch_queue_t, void (^)(CFArrayRef));
extern int MRMediaRemoteCommandInfoGetCommand(CFTypeRef);
extern Boolean MRMediaRemoteCommandInfoGetEnabled(CFTypeRef);
extern CFTypeRef MRMediaRemoteCommandInfoCopyValueForKey(CFTypeRef, CFStringRef);

enum { likeTrack = 21, changeRepeat = 25, changeShuffle = 26 };

/// What the player lets others change, and how that stands: "shuffle", "loop" and "liked".
static NSDictionary *options(NSArray *commands) {
    NSMutableDictionary *found = [NSMutableDictionary dictionary];
    for (id info in commands) {
        CFTypeRef command = (__bridge CFTypeRef)info;
        if (!MRMediaRemoteCommandInfoGetEnabled(command)) continue;
        id (^get)(NSString *) = ^id(NSString *key) {
            return CFBridgingRelease(MRMediaRemoteCommandInfoCopyValueForKey(command, (__bridge CFStringRef)[@"kMRMediaRemoteCommandInfo" stringByAppendingString:key]));
        };
        // From 1 to 3; a player that says nothing has it off.
        NSNumber *(^mode)(NSString *) = ^(NSString *key) { return @(MIN(MAX([get(key) intValue], 1), 3)); };
        switch (MRMediaRemoteCommandInfoGetCommand(command)) {
            case changeShuffle: found[@"shuffle"] = mode(@"ShuffleMode"); break;
            case changeRepeat: found[@"loop"] = mode(@"RepeatMode"); break;
            case likeTrack: found[@"liked"] = [get(@"IsActiveKey") boolValue] ? @YES : @NO; break;
        }
    }
    return found;
}

/// Spotify's web player gives 1.6 MB, uncompressed, which held up the app for a third of a second each time.
/// The notch shows a cover at 272 pixels at most.
static NSData *smaller(NSData *art) {
    if (art.length < 100000) return art;
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)art, NULL);
    NSDictionary *size = @{(id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceThumbnailMaxPixelSize: @400};
    CGImageRef image = source ? CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)size) : NULL;
    if (source) CFRelease(source);
    if (!image) return nil;
    NSMutableData *jpeg = [NSMutableData data];
    CGImageDestinationRef file = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)jpeg, CFSTR("public.jpeg"), 1, NULL);
    CGImageDestinationAddImage(file, image, (__bridge CFDictionaryRef)@{(id)kCGImageDestinationLossyCompressionQuality: @0.9});
    BOOL done = CGImageDestinationFinalize(file);
    CFRelease(file);
    CGImageRelease(image);
    return done ? jpeg : nil;
}

static void emit(void) {
    static NSData *last, *cover;
    static NSString *song;
    dispatch_queue_t main = dispatch_get_main_queue();
    MRMediaRemoteGetNowPlayingClient(main, ^(CFTypeRef client) {
        // Sound from a web view comes from a WebKit process: its parent is the app, such as Safari or Kertik itself.
        CFStringRef app = client ? MRNowPlayingClientGetParentAppBundleIdentifier(client) : NULL;
        if (client && !app) app = MRNowPlayingClientGetBundleIdentifier(client);
        NSString *bundleID = [(__bridge NSString *)app copy];
        MRMediaRemoteGetSupportedCommands(main, ^(CFArrayRef commands) {
        NSDictionary *found = options((__bridge NSArray *)commands);
        MRMediaRemoteGetNowPlayingInfo(main, ^(CFDictionaryRef raw) {
            NSDictionary *info = (__bridge NSDictionary *)raw;
            id (^get)(NSString *) = ^id(NSString *key) {
                return info[[@"kMRMediaRemoteNowPlayingInfo" stringByAppendingString:key]];
            };
            NSMutableDictionary *out = [found mutableCopy];
            out[@"title"] = get(@"Title");
            out[@"artist"] = get(@"Artist");
            out[@"album"] = get(@"Album");
            out[@"duration"] = get(@"Duration");
            out[@"elapsed"] = get(@"ElapsedTime");
            out[@"rate"] = get(@"PlaybackRate");
            NSDate *timestamp = get(@"Timestamp");
            if (timestamp) out[@"timestamp"] = @(timestamp.timeIntervalSince1970);
            // Every report brings the cover along, but the app keeps the one it has until the song or the cover is another.
            NSData *art = get(@"ArtworkData");
            NSString *name = [NSString stringWithFormat:@"%@\n%@", out[@"title"], out[@"artist"]];
            if (![name isEqual:song] || ![art isEqual:cover]) out[@"art"] = [smaller(art) base64EncodedStringWithOptions:0];
            song = name;
            cover = [art copy];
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
    });
}

void kertik_now_playing(void) {
    MRMediaRemoteRegisterForNowPlayingNotifications(dispatch_get_main_queue());
    for (NSString *name in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                             @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
                             @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
                             @"kMRMediaRemoteSupportedCommandsDidChangeNotification",
                             @"kMRMediaRemotePlayerSupportedCommandsDidChangeNotification"])
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *n) { emit(); }];
    emit();
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        char line[64];
        while (fgets(line, sizeof line, stdin)) {
            int command, mode = 0;
            double seconds;
            if (sscanf(line, "command %d %d", &command, &mode) >= 1) {
                NSString *key = command == changeShuffle ? @"kMRMediaRemoteOptionShuffleMode" : command == changeRepeat ? @"kMRMediaRemoteOptionRepeatMode" : nil;
                MRMediaRemoteSendCommand(command, key ? (__bridge CFDictionaryRef)@{key: @(mode)} : NULL);
            }
            else if (sscanf(line, "seek %lf", &seconds) == 1) MRMediaRemoteSetElapsedTime(seconds);
        }
        exit(0);
    });
    [NSRunLoop.mainRunLoop run];
}
