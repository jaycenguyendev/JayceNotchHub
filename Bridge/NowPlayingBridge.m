// Loaded into /usr/bin/perl, which macOS 15.4+ still lets read MediaRemote.
// Third-party processes calling MediaRemote directly get no data back.
// Arguments come from environment variables so we never need Perl headers.

#import <Foundation/Foundation.h>
#import <dlfcn.h>

typedef void (*GetInfoFn)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*GetIsPlayingFn)(dispatch_queue_t, void (^)(BOOL));
typedef void (*GetClientFn)(dispatch_queue_t, void (^)(id));
typedef NSString *(*ClientStringFn)(id);
typedef void (*RegisterFn)(dispatch_queue_t);
typedef BOOL (*SendCommandFn)(int, NSDictionary *);
typedef void (*SetElapsedFn)(double);

static void *mediaRemote(void) {
    static void *handle;
    if (!handle) {
        handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    }
    return handle;
}

#define MR_SYM(type, name) ((type)dlsym(mediaRemote(), name))

static dispatch_queue_t queue;
static NSUInteger lastArtworkHash = NSUIntegerMax;

static void emit(NSDictionary *payload) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    if (!json) return;
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static NSString *clientString(ClientStringFn fn, id client) {
    if (!fn || !client) return nil;
    return fn(client);
}

static void refresh(void) {
    GetInfoFn getInfo = MR_SYM(GetInfoFn, "MRMediaRemoteGetNowPlayingInfo");
    GetClientFn getClient = MR_SYM(GetClientFn, "MRMediaRemoteGetNowPlayingClient");
    GetIsPlayingFn getIsPlaying = MR_SYM(GetIsPlayingFn, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    ClientStringFn bundleID = MR_SYM(ClientStringFn, "MRNowPlayingClientGetBundleIdentifier");
    ClientStringFn parentBundleID = MR_SYM(ClientStringFn, "MRNowPlayingClientGetParentAppBundleIdentifier");
    if (!getInfo || !getClient || !getIsPlaying) {
        emit(@{@"error": @"MediaRemote symbols unavailable"});
        exit(2);
    }

    getInfo(queue, ^(NSDictionary *info) {
        NSString *title = info[@"kMRMediaRemoteNowPlayingInfoTitle"];
        if (title.length == 0) {
            lastArtworkHash = NSUIntegerMax;
            emit(@{@"empty": @YES});
            return;
        }
        getClient(queue, ^(id client) {
            getIsPlaying(queue, ^(BOOL isPlaying) {
                double rate = [info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"] doubleValue];
                double elapsed = [info[@"kMRMediaRemoteNowPlayingInfoElapsedTime"] doubleValue];
                NSDate *timestamp = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
                if ([timestamp isKindOfClass:[NSDate class]] && rate > 0) {
                    elapsed += -[timestamp timeIntervalSinceNow] * rate;
                }

                NSMutableDictionary *out = [NSMutableDictionary dictionary];
                out[@"title"] = title;
                out[@"artist"] = info[@"kMRMediaRemoteNowPlayingInfoArtist"] ?: @"";
                out[@"album"] = info[@"kMRMediaRemoteNowPlayingInfoAlbum"] ?: @"";
                out[@"duration"] = @([info[@"kMRMediaRemoteNowPlayingInfoDuration"] doubleValue]);
                out[@"elapsed"] = @(elapsed);
                out[@"playing"] = @(isPlaying || rate > 0);
                out[@"bundleID"] = clientString(bundleID, client) ?: @"";
                out[@"parentBundleID"] = clientString(parentBundleID, client) ?: @"";

                NSData *artwork = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
                if (![artwork isKindOfClass:[NSData class]]) artwork = nil;
                NSUInteger hash = artwork ? (artwork.length ^ artwork.hash) : 0;
                if (hash != lastArtworkHash) {
                    lastArtworkHash = hash;
                    out[@"artwork"] = artwork ? [artwork base64EncodedStringWithOptions:0] : @"";
                }
                emit(out);
            });
        });
    });
}

__attribute__((visibility("default")))
void nph_stream(void *perl, void *cv) {
    (void)perl; (void)cv;
    queue = dispatch_queue_create("jaycenotchhub.nowplaying", DISPATCH_QUEUE_SERIAL);

    RegisterFn registerForNotifications = MR_SYM(RegisterFn, "MRMediaRemoteRegisterForNowPlayingNotifications");
    if (registerForNotifications) registerForNotifications(queue);

    NSArray *names = @[
        @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
        @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
    ];
    for (NSString *name in names) {
        [[NSNotificationCenter defaultCenter] addObserverForName:name object:nil queue:nil
                                                      usingBlock:^(NSNotification *note) {
            (void)note;
            dispatch_async(queue, ^{ refresh(); });
        }];
    }

    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, queue);
    dispatch_source_set_timer(timer, DISPATCH_TIME_NOW, NSEC_PER_SEC, NSEC_PER_SEC / 10);
    dispatch_source_set_event_handler(timer, ^{ refresh(); });
    dispatch_resume(timer);

    // The app holds our stdin open; EOF means it quit, so we quit too.
    [NSThread detachNewThreadWithBlock:^{
        char buffer[64];
        while (fread(buffer, 1, sizeof buffer, stdin) > 0) {}
        exit(0);
    }];

    CFRunLoopRun();
}

__attribute__((visibility("default")))
void nph_send(void *perl, void *cv) {
    (void)perl; (void)cv;
    const char *command = getenv("NPH_COMMAND");
    if (!command) return;

    if (strcmp(command, "seek") == 0) {
        SetElapsedFn setElapsed = MR_SYM(SetElapsedFn, "MRMediaRemoteSetElapsedTime");
        // Milliseconds as an integer: atof would follow the locale's decimal comma.
        const char *millis = getenv("NPH_SEEK_MS");
        if (setElapsed && millis) setElapsed(atoll(millis) / 1000.0);
    } else {
        SendCommandFn send = MR_SYM(SendCommandFn, "MRMediaRemoteSendCommand");
        int code = -1;
        if (strcmp(command, "toggle") == 0) code = 2;
        else if (strcmp(command, "next") == 0) code = 4;
        else if (strcmp(command, "previous") == 0) code = 5;
        if (send && code >= 0) send(code, nil);
    }
    // Give the XPC message time to leave before the process exits.
    usleep(150000);
}
