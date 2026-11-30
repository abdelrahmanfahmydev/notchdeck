#import "MediaBridge.h"
#import <Foundation/Foundation.h>
#import <dlfcn.h>

typedef void (*MRGetNowPlayingInfo)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef Boolean (*MRSendCommand)(int, id);
typedef void (*MRSetElapsedTime)(double);
typedef void (*MRRegisterForNotifications)(dispatch_queue_t);

static void *mr_handle = NULL;
static MRGetNowPlayingInfo mr_get = NULL;
static MRSendCommand mr_send = NULL;
static MRSetElapsedTime mr_seek = NULL;
static MRRegisterForNotifications mr_register = NULL;
static nd_media_callback g_callback = NULL;
static void *g_context = NULL;
static dispatch_queue_t g_queue = NULL;
static dispatch_source_t g_timer = NULL;
static id g_observer = NULL;
static NSMutableDictionary *g_last = nil;

static NSString *as_string(id value) {
    if ([value isKindOfClass:[NSString class]]) {
        return (NSString *)value;
    }
    if ([value isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)value stringValue];
    }
    return @"";
}

static double as_double(id value) {
    if ([value isKindOfClass:[NSNumber class]]) {
        return [(NSNumber *)value doubleValue];
    }
    return 0.0;
}

static void emit(NSDictionary *payload) {
    if (g_callback == NULL) {
        return;
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:NULL];
    if (data == nil) {
        return;
    }
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (json != nil) {
        g_callback(json.UTF8String, g_context);
    }
}

static void refresh_now(void) {
    if (mr_get == NULL) {
        emit(@{ @"source": @"none" });
        return;
    }
    mr_get(g_queue, ^(CFDictionaryRef info) {
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        out[@"source"] = @"MediaRemote";
        if (info != NULL) {
            NSDictionary *track = (__bridge NSDictionary *)info;
            out[@"title"] = as_string(track[@"kMRMediaRemoteNowPlayingInfoTitle"]);
            out[@"artist"] = as_string(track[@"kMRMediaRemoteNowPlayingInfoArtist"]);
            out[@"album"] = as_string(track[@"kMRMediaRemoteNowPlayingInfoAlbum"]);
            out[@"elapsed"] = @(as_double(track[@"kMRMediaRemoteNowPlayingInfoElapsedTime"]));
            out[@"duration"] = @(as_double(track[@"kMRMediaRemoteNowPlayingInfoDuration"]));
            out[@"playing"] = @(as_double(track[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"]) > 0.0);
            id artwork = track[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
            if ([artwork isKindOfClass:[NSData class]] && [(NSData *)artwork length] > 0 &&
                [(NSData *)artwork length] < 600000) {
                out[@"artwork"] = [(NSData *)artwork base64EncodedStringWithOptions:0];
            }
            g_last = out;
        } else {
            out[@"title"] = @"";
            out[@"artist"] = @"";
            out[@"playing"] = @NO;
        }
        emit(out);
    });
}

static void load_media_remote(void) {
    if (mr_handle != NULL) {
        return;
    }
    mr_handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    if (mr_handle == NULL) {
        return;
    }
    mr_get = (MRGetNowPlayingInfo)dlsym(mr_handle, "MRMediaRemoteGetNowPlayingInfo");
    mr_send = (MRSendCommand)dlsym(mr_handle, "MRMediaRemoteSendCommand");
    mr_seek = (MRSetElapsedTime)dlsym(mr_handle, "MRMediaRemoteSetElapsedTime");
    mr_register = (MRRegisterForNotifications)dlsym(mr_handle, "MRMediaRemoteRegisterForNowPlayingNotifications");
}

void nd_media_start(nd_media_callback callback, void *context) {
    g_callback = callback;
    g_context = context;
    if (g_queue == NULL) {
        g_queue = dispatch_queue_create("dev.notchdeck.media", DISPATCH_QUEUE_SERIAL);
    }
    load_media_remote();
    if (mr_register != NULL) {
        mr_register(dispatch_get_main_queue());
    }
    if (g_observer == NULL) {
        g_observer = [[NSNotificationCenter defaultCenter]
            addObserverForName:@"kMRMediaRemoteNowPlayingInfoDidChangeNotification"
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) { refresh_now(); }];
    }
    if (g_timer == NULL) {
        g_timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        dispatch_source_set_timer(g_timer, dispatch_time(DISPATCH_TIME_NOW, 0),
                                  2ull * NSEC_PER_SEC, 500ull * NSEC_PER_MSEC);
        dispatch_source_set_event_handler(g_timer, ^{ refresh_now(); });
        dispatch_resume(g_timer);
    }
    refresh_now();
}

void nd_media_refresh(void) {
    refresh_now();
}

void nd_media_stop(void) {
    if (g_timer != NULL) {
        dispatch_source_cancel(g_timer);
        g_timer = NULL;
    }
    if (g_observer != NULL) {
        [[NSNotificationCenter defaultCenter] removeObserver:g_observer];
        g_observer = NULL;
    }
    g_callback = NULL;
    g_context = NULL;
}

void nd_media_send(int command) {
    load_media_remote();
    if (mr_send != NULL) {
        mr_send(command, nil);
        refresh_now();
    }
}

void nd_media_seek(double seconds) {
    load_media_remote();
    if (mr_seek != NULL) {
        mr_seek(seconds);
        refresh_now();
    }
}
