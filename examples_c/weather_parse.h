// The text of the weather display (weather.c): its settings file, the
// URL of wttr.in, and the parse of the answer. It calls nothing of
// the board, so that test/weather_test.c checks it on the host
// (Makefile, make test).
#ifndef WEATHER_PARSE_H
#define WEATHER_PARSE_H

// The codes of the glyphs of the large clock, the halves of a block and
// the whole block, and of the arrows of the wind, those of the character
// ROM (nice_cpu's DEVICES.md 1.8): the low byte of the code point.
enum {
    G_UPPER = 0x80, // U+2580, the upper half of a cell
    G_LOWER = 0x84, // U+2584, the lower half
    G_FULL = 0x88,  // U+2588, the whole cell
    G_ARROW = 0x90, // U+2190 to U+2199: to the west, north, east, south,
                    // at + 0 to + 3, and north-west, north-east,
                    // south-east, south-west, at + 6 to + 9
};

#define CFG_PLACE 64  // the bytes of a place's name, with its 0
#define CFG_HOST 64   // of the server's name

// The settings, from WEATHER.CFG of the card's folder NICE.
struct cfg {
    char place[CFG_PLACE]; // empty: wttr.in guesses from the address
    char host[CFG_HOST];   // wttr.in, or another server
    unsigned port;         // 0 the one of http:// or https://, 80 or 443
    char tls;              // 1 for https://
    char units;            // 0 the server's choice, 'm' metric, 'u' USCS
};

// The settings of a file of lines "key value", with the keys place,
// server (a name or an address, with :port or without, and with http://
// or https:// before it or without), and units (m or u); # starts a comment, and blanks around a value are dropped. cfg
// first gets the defaults. Returns 0, or the number of the first line
// that is not understood, whose setting is left out.
int cfg_parse(struct cfg *cfg, const char *text, unsigned n);

// The bytes of the longest URL, with its 0: https://, a server's name of 63
// bytes with a port of 5 digits, a place of 63 bytes that are all escaped,
// and units with the wind in m/s.
#define URL_SIZE 294

// The URL of the weather, with a 0 at its end, in buf of size bytes.
// Returns its length, or 0 when it does not fit. URL_SIZE bytes hold every
// URL. It asks for the wind in m/s, unless the units are 'u', which have it
// in mph.
unsigned weather_url(const struct cfg *cfg, char *buf, unsigned size);

#define W_TEXT 40     // the bytes of each field, with its 0

// The weather of an answer, each field in the codes of the screen.
struct weather {
    char place[W_TEXT];
    char cond[W_TEXT];
    char temp[W_TEXT];
    char wind[W_TEXT];
    char humid[W_TEXT];
};

// The errors of weather_parse, below 0 and below the monitor's.
enum {
    W_OK = 0,
    W_STATUS = -102,    // a status other than 200; see text
    W_FIELDS = -103,    // a body that is not 5 fields; see text
};

// The answer of the server, whose status, Location, or "", and body of n
// bytes the monitor's HTTP client gave: the body is the 5 fields of the URL
// separated by |. Returns W_OK with w filled, or an error with text, of
// W_TEXT bytes, filled: with W_STATUS the Location of a redirect that was
// not followed, or else the start of the body, as with W_FIELDS.
int weather_parse(int status, const char *location, const char *body, unsigned n,
                  struct weather *w, char *text);

// Bytes of UTF-8 to the codes of the screen, ISO 8859-1, and the arrows
// to G_ARROW + k, up to size - 1 codes and a 0. Blanks at both ends are
// dropped, control codes and anything else outside ISO 8859-1 become ?.
void utf8_to_screen(const char *s, unsigned n, char *out, unsigned size);

#endif
