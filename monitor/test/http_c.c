// The test of the HTTP client's entries from C (issue #247, doc/HTTP.md),
// built as tcp_c.c is. tools/httptest.py runs it under the monitor of the
// tests in niceemu, against tools/lib/tcppeer.py and tlspeer.py. It reads
// lines from the console, the bytes to read at once, a blank, and a URL,
// up to a line of a dot, fetches each URL, and prints what the entries
// gave: a line of mon_http_open's result, the last of mon_http_recv, the
// status, the length, the redirects, the alert, the bytes of the body and
// their sum, h = 31 h + byte, then the URL, the Location, and the start of
// the body, a line each. The session's block has guards on both sides, and
// one block serves every URL, without a mon_http_close after every other
// one. Last it prints the results of the entries' own errors.
#include <nice.h>
#include <stdio.h>
#include <string.h>
#include "mon.h"

#define GUARD 0x5AFE5AFEu
static unsigned block[MON_HTTP_WORDS + 2];
static char line[700];
static unsigned char buf[1027];
static char start[61];

static void get_line(void)
{
    unsigned n = 0;
    int c;
    for (;;) {
        while ((c = nice_pollc()) < 0)
            ;
        if (c == '\r')
            break;
        if (n + 1 < sizeof line)
            line[n++] = (char)c;
    }
    line[n] = 0;
}

static void fetch(unsigned size, const char *url)
{
    unsigned total = 0, sum = 0;
    int r = mon_http_open(block + 1, url), end = 0;
    if (r == 0)
        for (;;) {
            memset(buf, 0xEE, sizeof buf);
            end = mon_http_recv(block + 1, buf + 1, size);
            if (end < 0)
                break;
            if (buf[0] != 0xEE || buf[1 + end] != 0xEE || (unsigned)end > size)
                printf("A byte past the buffer\n");
            for (int i = 0; i < end; i++, total++) {
                sum = sum * 31 + buf[1 + i];
                if (total < sizeof start - 1)
                    start[total] = (char)(buf[1 + i] < 32 ? '~' : buf[1 + i]);
            }
        }
    start[total < sizeof start - 1 ? total : sizeof start - 1] = 0;
    mon_http_info_t i;
    if (mon_http_info(block + 1, &i) != 0)
        printf("No info\n");
    // An error, and the end, stay
    if (mon_http_recv(block + 1, buf, 1) != (r ? r : end))
        printf("The error did not stay\n");
    printf("=%d %d %d %d %d %d %u %08x\n", r, end, i.status, i.length, i.redirects, i.alert,
           total, sum);
    printf("U %s\nL %s\nB %s\n", i.url, i.location, start);
    if (block[0] != GUARD || block[MON_HTTP_WORDS + 1] != GUARD)
        printf("A word past the block\n");
}

int main(void)
{
    static const unsigned set[4] = {0x0A000009, 0xFFFFFF00, 0, 0};
    static int odd;
    mon_http_info_t i;
    if (mon_version() < 0x0001000F || mon_net_set(set) != 0)
        return 1;
    block[0] = block[MON_HTTP_WORDS + 1] = GUARD;
    printf("\n");
    for (;;) {
        unsigned size = 0;
        const char *p = line;
        get_line();
        if (line[0] == '.')
            break;
        while (*p >= '0' && *p <= '9')
            size = size * 10 + (unsigned)(*p++ - '0');
        fetch(size, p + 1);
        odd ^= 1;
        if (odd && mon_http_close(block + 1) != 0)
            printf("The close failed\n");
    }
    // A close in the middle, a read of no bytes, and each entry's error for
    // a block with no session, and for one below 0x40000
    printf("E %d", mon_http_open(block + 1, "http://10.0.0.2/x"));
    printf(" %d", mon_http_recv(block + 1, buf, 0));
    printf(" %d", mon_http_close(block + 1));
    printf(" %d", mon_http_close(block + 1));
    printf(" %d", mon_http_recv(block + 1, buf, 1));
    printf(" %d", mon_http_info(block + 1, &i));
    printf(" %d\n", mon_http_open((unsigned *)-0x100000, "http://10.0.0.2/x"));
    return 0;
}
