// A weather display (issue #128): the weather of a place from wttr.in, fetched
// again every 10 minutes, and the date and the time,
// large, from the clock of the time of day. It runs under the monitor,
// at 0x40000, and uses the network of the ROM from C: its HTTP
// client (doc/HTTP.md, issue #247), which follows a redirect to https://,
// DHCP, and the poll. R fetches
// at once, and Q returns to the monitor. The HTTP client is in the
// dispatch table 1.15, so it needs the core of V4.0.2 or later. The
// digits of the clock are glyphs of its own in the font RAM, and the arrows
// of the wind are the character ROM's.
//
// The settings are in WEATHER.CFG of the card's folder NICE, lines such as
// "place Copenhagen" (weather_parse.h, cfg_parse). With no file, the
// program asks for the place.
//
// Built with nicebuild.py --monitor --asm mon.nasm --asm mon_c.nasm
// (Makefile), as the entries of the network take C pointers.
#include <nice.h>
#include <stdarg.h>
#include <string.h>
#include "mon.h"
#include "weather_parse.h"

#define FETCH_EVERY 600     // seconds between two fetches
#define RETRY_AFTER 60      // seconds after an error
#define FETCH_TIMEOUT 20    // seconds for the answer

// The colors, 0xBBBFFF00, the background and the foreground as RGB of 4
// bits each: warm ones with little blue, easy on the eyes at night, those
// of examples_basic/weather.bas
#define C_TEXT 0x000DB800u      // sand
#define C_DIM 0x00086400u       // brown
#define C_BAR 0x520FD900u       // light yellow on dark brown
#define C_CLOCK 0x000E8200u     // orange
#define C_PLACE 0x000FC500u     // amber
#define C_OK 0x000C9500u        // light brown
#define C_ERR 0x000F4200u       // red

#define COLS NICE_SCREEN_COLS
#define ROW_CLOCK 3             // 4 rows
#define ROW_DATE 8
#define ROW_PLACE 11
#define ROW_COND 13
#define ROW_VALUES 15
#define ROW_STATUS 18
#define ROW_ERROR 19
#define ROW_CFG 21
#define ROW_KEYS (NICE_SCREEN_ROWS - 1)

#define FONT_RAM 0xFFFE0000u
#define FONT_ROM 0xFFFE2000u
#define FONT_BASE 0xFFFFFF86u
#define SCR_STATE 0xFFFFFF80u

static unsigned block[MON_HTTP_WORDS];  // the session of the HTTP client
static struct cfg cfg;
static struct weather weather;      // the last one fetched
static int have_weather;
static unsigned long long weather_at;   // micros of the fetch

// The fetch, a step at each turn of the main loop.
enum { F_IDLE, F_RECV };
static int fstate = F_IDLE;
static unsigned long long fetch_start, next_fetch;
static char url[URL_SIZE];
static char ans[1024];              // the body
static unsigned ans_n;
static int last_error;              // of the last fetch, 0 when it worked
static char error_text[96];

static unsigned long long micros(void)
{
    return nice_micros();
}

// ---- Text

// The format f to buf of size bytes, cut to fit, with %s, %d, and %u
// alone: snprintf would bring in the float formatting of the C library,
// 5K words, and the program must fit below the variables in the 26K
// words of the Nexys4DDR.
static void fmt(char *buf, unsigned size, const char *f, ...)
{
    va_list ap;
    unsigned n = 0;
    va_start(ap, f);
    for (; *f; f++) {
        char num[12];
        const char *s = num;
        if (*f != '%' || (f[1] != 's' && f[1] != 'd' && f[1] != 'u')) {
            num[0] = *f;
            num[1] = 0;
        } else if (*++f == 's') {
            s = va_arg(ap, const char *);
        } else {
            int neg = 0, i = sizeof num - 1;
            unsigned u;
            if (*f == 'd') {
                int v = va_arg(ap, int);
                neg = v < 0;
                u = neg ? 0u - (unsigned)v : (unsigned)v;
            } else
                u = va_arg(ap, unsigned);
            num[i] = 0;
            do
                num[--i] = (char)('0' + u % 10);
            while (u /= 10);
            if (neg)
                num[--i] = '-';
            s = num + i;
        }
        while (*s && n + 1 < size)
            buf[n++] = *s++;
    }
    va_end(ap);
    if (size)
        buf[n] = 0;
}

// ---- The screen

static void put(int col, int row, unsigned color, int c)
{
    if (col >= 0 && col < COLS)
        nice_screen_put(col, row, (int)(color | (unsigned char)c));
}

static void clear_row(int row, unsigned color)
{
    for (int c = 0; c < COLS; c++)
        put(c, row, color, ' ');
}

static void text(int col, int row, unsigned color, const char *s)
{
    while (*s)
        put(col++, row, color, *s++);
}

// A row with s in its middle, and blanks around it. Each cell is written
// once, so a row drawn again each second never shows blank between.
static void center(int row, unsigned color, const char *s)
{
    int n = (int)strlen(s), at = (COLS - n) / 2;
    for (int c = 0; c < COLS; c++)
        if (c >= at && c < at + n)
            put(c, row, color, s[c - at]);
        else
            put(c, row, C_TEXT, ' ');
}

// ---- The large clock: digits of 10 by 14 dots, 2 by 4 dots to a cell,
// each 8 by 8 pixels, with glyphs of the font RAM

// A row a number, the left dot in bit 9; those of examples_basic/weather.bas
#define DASH 10
#define COLON 11                    // its first 2 dots alone, a cell wide
static const unsigned short digits[12][14] = {
    {0x0FC, 0x1FE, 0x303, 0x303, 0x303, 0x303, 0x303, 0x303, 0x303, 0x303, 0x303, 0x303, 0x1FE, 0x0FC},
    {0x030, 0x070, 0x0F0, 0x1B0, 0x030, 0x030, 0x030, 0x030, 0x030, 0x030, 0x030, 0x030, 0x1FE, 0x1FE},
    {0x0FC, 0x1FE, 0x303, 0x303, 0x003, 0x006, 0x00C, 0x018, 0x030, 0x060, 0x0C0, 0x180, 0x3FF, 0x3FF},
    {0x0FC, 0x1FE, 0x303, 0x003, 0x003, 0x006, 0x07C, 0x07C, 0x006, 0x003, 0x003, 0x303, 0x1FE, 0x0FC},
    {0x00C, 0x01C, 0x03C, 0x06C, 0x0CC, 0x18C, 0x30C, 0x30C, 0x3FF, 0x3FF, 0x00C, 0x00C, 0x00C, 0x00C},
    {0x3FF, 0x3FF, 0x300, 0x300, 0x300, 0x3FC, 0x3FE, 0x007, 0x003, 0x003, 0x003, 0x303, 0x1FE, 0x0FC},
    {0x07C, 0x0FC, 0x180, 0x300, 0x300, 0x3FC, 0x3FE, 0x307, 0x303, 0x303, 0x303, 0x303, 0x1FE, 0x0FC},
    {0x3FF, 0x3FF, 0x003, 0x003, 0x006, 0x006, 0x00C, 0x00C, 0x018, 0x018, 0x030, 0x030, 0x030, 0x030},
    {0x0FC, 0x1FE, 0x303, 0x303, 0x303, 0x186, 0x0FC, 0x0FC, 0x186, 0x303, 0x303, 0x303, 0x1FE, 0x0FC},
    {0x0FC, 0x1FE, 0x303, 0x303, 0x303, 0x303, 0x383, 0x1FF, 0x0FF, 0x003, 0x003, 0x006, 0x0FC, 0x0F8},
    {0x000, 0x000, 0x000, 0x000, 0x000, 0x000, 0x3FF, 0x3FF, 0x000, 0x000, 0x000, 0x000, 0x000, 0x000},
    {0x000, 0x000, 0x000, 0x000, 0x300, 0x300, 0x000, 0x000, 0x300, 0x300, 0x000, 0x000, 0x000, 0x000},
};
static unsigned char cells[12][4][5];   // the characters of each

// Copies the character ROM to the font RAM, gives each different cell of
// the digits a glyph there, and shows the font RAM. The glyphs, 28, have the
// codes from 1 on, which are blank in the ROM. The bits of a cell, v, are
// its dots, the upper left one in bit 7.
static void big_glyphs(void)
{
    static unsigned char code[256];     // of v, 0 when it has none yet
    unsigned n = 0;
    for (unsigned i = 0; i < 256 * 32; i++)
        nice_poke(FONT_RAM + i, nice_peek(FONT_ROM + i));
    code[0] = ' ';
    code[0xFF] = G_FULL;
    for (int d = 0; d < 12; d++)
        for (int r = 0; r < 4; r++)
            for (int x = 0; x < 5; x++) {
                unsigned v = 0;
                for (int k = 4 * r; k < 4 * r + 4; k++)
                    v = v << 2 | (k < 14 ? digits[d][k] >> (8 - 2 * x) & 3 : 0);
                if (!code[v]) {
                    code[v] = (unsigned char)++n;
                    for (int k = 0; k < 32; k++) {
                        unsigned dots = v >> (6 - k / 8 * 2);
                        nice_poke(FONT_RAM + 32 * n + (unsigned)k,
                                  (dots & 2 ? 0xFF00u : 0) | (dots & 1 ? 0xFFu : 0));
                    }
                }
                cells[d][r][x] = code[v];
            }
    nice_poke(FONT_BASE, FONT_RAM);
}

static void big(int col, int d, int width)
{
    for (int r = 0; r < 4; r++)
        for (int x = 0; x < width; x++)
            put(col + x, ROW_CLOCK + r, C_CLOCK, cells[d][r][x]);
}

// HH:MM:SS, or --:--:-- for a negative s.
static void big_time(long long s)
{
    int d[6];
    for (int i = 0; i < 6; i++)
        d[i] = DASH;
    if (s >= 0) {
        long long t = s % 86400;
        d[0] = (int)(t / 36000), d[1] = (int)(t / 3600 % 10);
        d[2] = (int)(t % 3600 / 600), d[3] = (int)(t % 600 / 60);
        d[4] = (int)(t % 60 / 10), d[5] = (int)(t % 10);
    }
    int col = (COLS - 39) / 2;
    for (int i = 0; i < 6; i++) {
        big(col, d[i], 5);
        col += 6;
        if (i == 1 || i == 3) {
            big(col, COLON, 1);
            col += 2;
        }
    }
}

// ---- The date

static const char *const wdays[7] = {
    "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday",
};
static const char *const months[12] = {
    "January", "February", "March", "April", "May", "June", "July", "August",
    "September", "October", "November", "December",
};

// The day, the month, 1 to 12, and the year of the days since 1970-01-01
// (H. Hinnant's civil_from_days).
static void civil(long long days, int *d, int *m, long long *y)
{
    long long z = days + 719468;
    long long era = (z >= 0 ? z : z - 146096) / 146097;
    long long doe = z - era * 146097;
    long long yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
    long long doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    long long mp = (5 * doy + 2) / 153;
    *d = (int)(doy - (153 * mp + 2) / 5 + 1);
    *m = (int)(mp < 10 ? mp + 3 : mp - 9);
    *y = yoe + era * 400 + (*m <= 2);
}

// The clock of the time of day in seconds, local time, or -1 when it holds
// no time.
static long long now_s(void)
{
    if (!nice_clock_isset())
        return -1;
    return (long long)nice_clock(0);
}

static void draw_clock(long long s)
{
    char buf[64];
    big_time(s);
    if (s < 0) {
        center(ROW_DATE, C_DIM, "The clock is not set: BASIC's NTP or TIME sets it");
        return;
    }
    int d, m;
    long long y, days = s / 86400;
    civil(days, &d, &m, &y);
    fmt(buf, sizeof buf, "%s %d %s %d", wdays[(days + 4) % 7], d, months[m - 1], (int)y);
    center(ROW_DATE, C_TEXT, buf);
}

// ---- The rest of the screen

static void draw_bar(void)
{
    unsigned c[4];
    char buf[96];
    mon_net_config(c);
    clear_row(0, C_BAR);
    fmt(buf, sizeof buf, "Weather from %s", cfg.host);
    text(1, 0, C_BAR, buf);
    if (c[0])
        fmt(buf, sizeof buf, "IP %u.%u.%u.%u", c[0] >> 24, c[0] >> 16 & 255,
                 c[0] >> 8 & 255, c[0] & 255);
    else
        fmt(buf, sizeof buf, "No IP address");
    text(COLS - 1 - (int)strlen(buf), 0, C_BAR, buf);
    clear_row(ROW_KEYS, C_BAR);
    text(1, ROW_KEYS, C_BAR, "R fetch now    Q back to the monitor");
}

static void draw_weather(void)
{
    char buf[128];
    if (!have_weather) {
        for (int r = ROW_PLACE; r <= ROW_VALUES; r += 2)
            clear_row(r, C_TEXT);
        return;
    }
    center(ROW_PLACE, C_PLACE, weather.place);
    center(ROW_COND, C_TEXT, weather.cond);
    fmt(buf, sizeof buf, "Temperature %s    Wind %s    Humidity %s", weather.temp,
             weather.wind, weather.humid);
    center(ROW_VALUES, C_TEXT, buf);
}

static void status(unsigned color, const char *s)
{
    center(ROW_STATUS, color, s);
}

// The name of an error of the monitor or of weather_parse.
static const char *error_name(int e)
{
    switch (e) {
    case MON_E_NOIP: return "no IP address";
    case MON_E_NOROUTE: return "no answer to ARP from the host or the gateway";
    case MON_E_NODHCP: return "no answer from a DHCP server";
    case MON_E_NODNS: return "no DNS server";
    case MON_E_DNSTIME: return "no answer from the DNS server";
    case MON_E_DNSNAME: return "no such name";
    case MON_E_DNSFAIL: return "the DNS server reported an error";
    case MON_E_TFULL: return "every TCP handle is in use";
    case MON_E_TREFUSED: return "the server refused the connection";
    case MON_E_TRESET: return "the server reset the connection";
    case MON_E_TTIMEOUT: return "no answer from the server";
    case MON_E_NOTLS: return "no TLS on this board, for https://";
    case MON_E_TLSCLOCK: return "the clock is not set, for https://";
    case MON_E_TLSROOT: return "no trusted root, for https://";
    case MON_E_TLSNAME: return "the certificate is for another name";
    case MON_E_TLSDATE: return "the certificate is out of date";
    case MON_E_HTTPBAD: return "the answer is not HTTP";
    case MON_E_HTTPSHORT: return "the answer was cut short";
    default: return e <= MON_E_NOTLS && e >= MON_E_TLSCERT ? "the TLS of https:// failed" : "error";
    }
}

static void draw_status(unsigned long long now)
{
    char buf[128];
    if (fstate != F_IDLE)
        return;                         // the fetch shows its own
    if (have_weather) {
        unsigned min = (unsigned)((now - weather_at) / 60000000u);
        if (min == 0)
            fmt(buf, sizeof buf, "Fetched less than a minute ago");
        else
            fmt(buf, sizeof buf, "Fetched %u minute%s ago", min, min == 1 ? "" : "s");
        status(C_OK, buf);
    } else
        status(C_DIM, "No weather yet");
    if (last_error) {
        unsigned s = now < next_fetch ? (unsigned)((next_fetch - now + 999999) / 1000000) : 0;
        fmt(buf, sizeof buf, "%s, again in %u s", error_text, s);
        center(ROW_ERROR, C_ERR, buf);
    } else
        clear_row(ROW_ERROR, C_TEXT);
}

// ---- The settings

static unsigned words[256];

// WEATHER.CFG read into cfg, or else the place asked for. 0, or Q pressed.
static int settings(void)
{
    static const char name[] = "WEATHER.CFG";
    static char buf[1024];
    unsigned n = 0;
    int more = 0;                       // the file is longer than buf
    for (unsigned i = 0; i < sizeof name; i++)
        words[i] = (unsigned char)name[i];
    int h = mon_fs_open(mon_words(words), 0);
    if (h >= 0) {
        int r;
        while (!more && (r = mon_fs_read(h, mon_words(words), 256)) > 0)
            for (int i = 0; i < r && !more; i++) {
                if (n < sizeof buf)
                    buf[n++] = (char)words[i];
                else
                    more = 1;
            }
        mon_fs_close(h);
        // Of a file that is longer, the whole lines read count, not the
        // line that is cut.
        while (more && n > 0 && buf[n - 1] != '\n')
            n--;
        int bad = cfg_parse(&cfg, buf, n);
        char msg[64];
        if (more) {
            fmt(msg, sizeof msg, "WEATHER.CFG: only its first %d bytes are read",
                (int)sizeof buf);
            center(ROW_CFG, C_ERR, msg);
        } else if (bad) {
            fmt(msg, sizeof msg, "WEATHER.CFG: line %d is not understood", bad);
            center(ROW_CFG, C_ERR, msg);
        }
        return 0;
    }
    cfg_parse(&cfg, "", 0);
    // No file: the place typed, Enter alone for wttr.in's guess.
    center(ROW_PLACE - 2, C_TEXT, "No WEATHER.CFG in the card's folder NICE.");
    center(ROW_PLACE - 1, C_TEXT, "Type the place, or Enter alone for the one wttr.in guesses:");
    for (;;) {
        clear_row(ROW_PLACE + 1, C_TEXT);
        text(20, ROW_PLACE + 1, C_PLACE, cfg.place);
        put(20 + (int)strlen(cfg.place), ROW_PLACE + 1, C_PLACE, '_');
        int c;
        while ((c = nice_pollc()) < 0)
            mon_net_poll();
        unsigned len = (unsigned)strlen(cfg.place);
        if (c == '\r' || c == '\n')
            break;
        if ((c == 8 || c == 127) && len > 0)
            cfg.place[len - 1] = 0;
        else if (c == 3 || c == 27)
            return 1;
        else if (c >= 32 && c < 127 && len + 1 < sizeof cfg.place) {
            cfg.place[len] = (char)c;
            cfg.place[len + 1] = 0;
        }
    }
    for (int r = ROW_PLACE - 2; r <= ROW_PLACE + 1; r++)
        clear_row(r, C_TEXT);
    return 0;
}

// ---- The fetch

// The fetch ended in error e, which error_text says, unless e is one of
// the monitor's, and is tried again after RETRY_AFTER.
static void fail(int e, unsigned long long now)
{
    if (e != W_STATUS && e != W_FIELDS)
        fmt(error_text, sizeof error_text, "Error %d, %s", e, error_name(e));
    last_error = e;
    next_fetch = now + RETRY_AFTER * 1000000ull;
    fstate = F_IDLE;
}

// The lookup and the connection, which wait, then the rest in fetch_step,
// where the monitor's client waits once more at a redirect.
static void fetch_start_now(void)
{
    char buf[96];
    unsigned c[4];
    int r;
    mon_net_config(c);
    if (c[0] == 0) {
        status(C_DIM, "Asking for an IP address (DHCP)...");
        r = mon_net_dhcp();
        draw_bar();
        if (r < 0) {
            fail(r, micros());
            return;
        }
    }
    fmt(buf, sizeof buf, "Fetching from %s...", cfg.host);
    status(C_DIM, buf);
    r = mon_http_open(block, url);
    if (r == MON_E_NODNS) {
        status(C_DIM, "Asking for a DNS server (DHCP)...");
        r = mon_net_dhcp();
        draw_bar();
        if (r >= 0)
            r = mon_http_open(block, url);
    }
    if (r < 0) {
        fail(r, micros());
        return;
    }
    ans_n = 0;
    fetch_start = micros();
    fstate = F_RECV;
}

static void fetch_done(unsigned long long now)
{
    struct weather w;
    mon_http_info_t a;
    char text[W_TEXT];
    mon_http_info(block, &a);
    int r = weather_parse(a.status, a.location, ans, ans_n, &w, text);
    mon_http_close(block);              // after which a.location is no more
    if (r != W_OK) {
        if (r == W_STATUS)
            fmt(error_text, sizeof error_text, "HTTP status %d %s", a.status, text);
        else if (r == W_FIELDS)
            fmt(error_text, sizeof error_text, "Not the weather: %s", text);
        fail(r, now);
        return;
    }
    weather = w;
    have_weather = 1;
    weather_at = now;
    last_error = 0;
    next_fetch = now + FETCH_EVERY * 1000000ull;
    fstate = F_IDLE;
    draw_weather();
}

static void fetch_step(unsigned long long now)
{
    int r = MON_E_TEOF;                 // more than the weather: enough of it
    if (ans_n < sizeof ans)
        r = mon_http_recv(block, ans + ans_n, sizeof ans - ans_n);
    if (r > 0)
        ans_n += (unsigned)r;
    else if (r == 0 && now - fetch_start > FETCH_TIMEOUT * 1000000ull)
        r = MON_E_TTIMEOUT;
    if (r == MON_E_TEOF)
        fetch_done(now);
    else if (r < 0) {
        mon_http_close(block);
        fail(r, now);
    }
}

int main(void)
{
    if (mon_version() < 0x0001000F) {
        nice_print("The weather needs the monitor's dispatch table 1.15 or later\n");
        return 1;
    }
    // The glyphs of weather_parse.h are the character ROM's, which has
    // them from V2.6 on: row 0 of the upper half is 0xFFFF there, and 0
    // in the ROM of an older core (doc/SYSTEM.md, "The font").
    if (nice_peek(FONT_ROM + 32 * G_UPPER) != 0xFFFF) {
        nice_print("The weather needs the core of V2.6 or later\n");
        return 1;
    }
    mon_scr_cls();
    nice_poke(SCR_STATE, nice_peek(SCR_STATE) & ~0x40u);    // no cursor
    big_glyphs();
    cfg_parse(&cfg, "", 0);
    draw_bar();
    int quit = settings();
    weather_url(&cfg, url, sizeof url);
    long long shown = -2;
    int was = -1;
    unsigned long long tick = 0;
    next_fetch = micros();
    while (!quit) {
        unsigned long long now = micros();
        int c = nice_pollc();
        if (c == 'q' || c == 'Q')
            break;
        if ((c == 'r' || c == 'R') && fstate == F_IDLE)
            next_fetch = now;
        mon_net_poll();
        // The screen once a second, and when the clock or the fetch moved.
        long long s = now_s();
        if (s != shown || now - tick >= 1000000u || fstate != was) {
            draw_clock(s);
            draw_bar();
            draw_status(now);
            shown = s;
            tick = now;
            was = fstate;
        }
        if (fstate == F_IDLE && now >= next_fetch) {
            clear_row(ROW_ERROR, C_TEXT);
            fetch_start_now();
        } else if (fstate == F_RECV)
            fetch_step(now);
        if (fstate == F_IDLE && was != F_IDLE)
            was = -1;                   // a fetch ended: drawn at once
    }
    if (fstate == F_RECV)
        mon_http_close(block);
    mon_scr_cls();
    return 0;
}
