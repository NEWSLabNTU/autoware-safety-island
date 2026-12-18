// Copyright (c) 2026, NEWSLab NTU.
// SPDX-License-Identifier: Apache-2.0
//
// Opt-in trace of the poll-mode TX pbuf path in NXP's eth_port.c (CMake
// option ASI_S32Z2_PBUF_TRACE): the linker wraps the two lwIP calls that
// path makes on an outgoing pbuf, and each call prints one console line
// (so it also lands in the RAM log):
//
//   pbt C#<n> in=<p> ref=<r> nx=<next> tl=<tot_len> -> out=<q> ref=<r>
//       pbuf_coalesce, before and after (linkoutput, before the send)
//   pbt F#<n> p=<p> ref=<r> ty=<type> tl=<tot_len>
//       pbuf_free_callback (Tcpip_TxConfirmation, the TX-done release)
//   pbt X p=<p> ref=<r> by=<return address>
//       pbuf_free (any caller outside pbuf.c) on a pbuf pbuf_coalesce handed
//       out and no TX confirmation has released yet: who else drops a
//       reference on an in-flight frame
//
// Written for the first boot on the S32Z280-400EVB, where a TX pbuf
// reached the deferred free with its count already at 0.

#include <stddef.h>
#include <stdint.h>

#include "lwip/pbuf.h"

void asi_s32z2_console_puts(const char *s);

struct pbuf *__real_pbuf_coalesce(struct pbuf *p, pbuf_layer layer);
err_t __real_pbuf_free_callback(struct pbuf *p);
u8_t __real_pbuf_free(struct pbuf *p);

// The pbufs handed to the driver and not yet released by a TX confirmation.
#define PBT_INFLIGHT 32U
static struct pbuf *volatile s_inflight[PBT_INFLIGHT];

static void inflight_add(struct pbuf *p) {
    for (uint32_t i = 0U; i < PBT_INFLIGHT; ++i) {
        if (s_inflight[i] == NULL) {
            s_inflight[i] = p;
            return;
        }
    }
}

static int inflight_has(const struct pbuf *p) {
    for (uint32_t i = 0U; i < PBT_INFLIGHT; ++i) {
        if (s_inflight[i] == p) {
            return 1;
        }
    }
    return 0;
}

static void inflight_drop(const struct pbuf *p) {
    for (uint32_t i = 0U; i < PBT_INFLIGHT; ++i) {
        if (s_inflight[i] == p) {
            s_inflight[i] = NULL;
            return;
        }
    }
}

static uint32_t s_coalesce_n;
static uint32_t s_free_n;

static char *put_str(char *o, const char *s) {
    while (*s != '\0') {
        *o++ = *s++;
    }
    return o;
}

static char *put_hex(char *o, uint32_t v) {
    static const char kHex[] = "0123456789abcdef";
    for (int i = 28; i >= 0; i -= 4) {
        *o++ = kHex[(v >> i) & 0xFU];
    }
    return o;
}

static char *put_dec(char *o, uint32_t v) {
    char tmp[10];
    int n = 0;
    do {
        tmp[n++] = (char)('0' + (v % 10U));
        v /= 10U;
    } while (v != 0U && n < 10);
    while (n > 0) {
        *o++ = tmp[--n];
    }
    return o;
}

struct pbuf *__wrap_pbuf_coalesce(struct pbuf *p, pbuf_layer layer) {
    char line[128];
    char *o = line;
    const uint32_t n = ++s_coalesce_n;
    o = put_str(o, "pbt C#");
    o = put_dec(o, n);
    o = put_str(o, " in=");
    o = put_hex(o, (uint32_t)(uintptr_t)p);
    if (p != NULL) {
        o = put_str(o, " ref=");
        o = put_dec(o, p->ref);
        o = put_str(o, " nx=");
        o = put_hex(o, (uint32_t)(uintptr_t)p->next);
        o = put_str(o, " tl=");
        o = put_dec(o, p->tot_len);
    }
    struct pbuf *q = __real_pbuf_coalesce(p, layer);
    o = put_str(o, " -> out=");
    o = put_hex(o, (uint32_t)(uintptr_t)q);
    if (q != NULL) {
        o = put_str(o, " ref=");
        o = put_dec(o, q->ref);
    }
    o = put_str(o, "\n");
    *o = '\0';
    asi_s32z2_console_puts(line);
    if (q != NULL) {
        inflight_add(q);
    }
    return q;
}

err_t __wrap_pbuf_free_callback(struct pbuf *p) {
    char line[96];
    char *o = line;
    const uint32_t n = ++s_free_n;
    o = put_str(o, "pbt F#");
    o = put_dec(o, n);
    o = put_str(o, " p=");
    o = put_hex(o, (uint32_t)(uintptr_t)p);
    if (p != NULL) {
        o = put_str(o, " ref=");
        o = put_dec(o, p->ref);
        o = put_str(o, " ty=");
        o = put_dec(o, p->type_internal);
        o = put_str(o, " tl=");
        o = put_dec(o, p->tot_len);
    }
    o = put_str(o, "\n");
    *o = '\0';
    asi_s32z2_console_puts(line);
    inflight_drop(p);
    return __real_pbuf_free_callback(p);
}

u8_t __wrap_pbuf_free(struct pbuf *p) {
    if (p != NULL && inflight_has(p)) {
        char line[80];
        char *o = line;
        o = put_str(o, "pbt X p=");
        o = put_hex(o, (uint32_t)(uintptr_t)p);
        o = put_str(o, " ref=");
        o = put_dec(o, p->ref);
        o = put_str(o, " by=");
        o = put_hex(o, (uint32_t)(uintptr_t)__builtin_return_address(0));
        o = put_str(o, "\n");
        *o = '\0';
        asi_s32z2_console_puts(line);
        if (p->ref <= 1U) {
            inflight_drop(p);
        }
    }
    return __real_pbuf_free(p);
}
