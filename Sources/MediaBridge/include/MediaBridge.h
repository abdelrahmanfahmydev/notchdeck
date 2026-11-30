#ifndef MEDIABRIDGE_H
#define MEDIABRIDGE_H

#ifdef __cplusplus
extern "C" {
#endif

/// Called with a JSON object describing the current track. The string is only
/// valid for the duration of the call.
typedef void (*nd_media_callback)(const char *json, void *context);

void nd_media_start(nd_media_callback callback, void *context);
void nd_media_stop(void);
void nd_media_refresh(void);
void nd_media_send(int command);
/// Move playback to `seconds` (MediaRemote only; silently ignored if unavailable).
void nd_media_seek(double seconds);

#ifdef __cplusplus
}
#endif

#endif /* MEDIABRIDGE_H */
