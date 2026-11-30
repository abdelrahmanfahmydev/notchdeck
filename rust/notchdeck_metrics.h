/* C ABI for the NotchDeck metrics sampler (Rust). */
#ifndef NOTCHDECK_METRICS_H
#define NOTCHDECK_METRICS_H

#ifdef __cplusplus
extern "C" {
#endif

int nd_init(void);
char *nd_sample_json(void);
void nd_free(char *pointer);

#ifdef __cplusplus
}
#endif

#endif /* NOTCHDECK_METRICS_H */
