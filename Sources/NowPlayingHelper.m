// Since macOS 15.4 the private MediaRemote framework answers only programs signed by Apple.
// So the app loads this library into /usr/bin/perl, which is one (see NowPlaying.swift).
// stdout: one JSON object per line, whenever what is playing changes. The cover is in a song's first line only.
// stdin: "command <MRMediaRemoteCommand>" or "seek <seconds>" per line. Exits when the app closes it.
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>

extern void MRMediaRemoteRegisterForNowPlayingNotifications(dispatch_queue_t);
extern void MRMediaRemoteGetNowPlayingInfo(dispatch_queue_t, void (^)(CFDictionaryRef));
extern void MRMediaRemoteGetNowPlayingClient(dispatch_queue_t, void (^)(CFTypeRef));
extern CFStringRef MRNowPlayingClientGetBundleIdentifier(CFTypeRef);
extern CFStringRef MRNowPlayingClientGetParentAppBundleIdentifier(CFTypeRef);
extern Boolean MRMediaRemoteSendCommand(int, CFDictionaryRef);
extern void MRMediaRemoteSetElapsedTime(double);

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
