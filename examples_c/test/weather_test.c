// The test of weather_parse.c on the host (Makefile, make test): the
// answers of the files in the directory given, two of which wttr.in gave,
// the settings, the URL, and the UTF-8. It prints a line for each
// check that fails, and the count, and exits with 1 when one does.
//
// Usage: weather_test DIR
#include <stdio.h>
#include <string.h>
#include "../weather_parse.h"

static int passed, failed;

static void check(const char *name, int ok)
{
    if (ok)
        passed++;
    else {
        failed++;
        printf("FAIL: %s\n", name);
    }
}

static void check_str(const char *name, const char *got, const char *want)
{
    check(name, strcmp(got, want) == 0);
    if (strcmp(got, want) != 0)
        printf("      got \"%s\", expected \"%s\"\n", got, want);
}

static int file_status;                 // of the last file

// The answer of a file, taken apart as the monitor's client does, whose own
// tests are those of its parse (monitor/test/http_c.c), and parsed.
static int parse_file(const char *dir, const char *name, struct weather *w, char *text)
{
    char path[512], buf[2049], loc[256] = "";
    snprintf(path, sizeof path, "%s/%s", dir, name);
    FILE *f = fopen(path, "rb");
    if (!f) {
        printf("FAIL: cannot open %s\n", path);
        failed++;
        return 999;
    }
    unsigned n = (unsigned)fread(buf, 1, sizeof buf - 1, f);
    fclose(f);
    buf[n] = 0;
    file_status = 0;
    sscanf(buf, "HTTP/%*s %d", &file_status);
    char *body = strstr(buf, "\r\n\r\n"), *lf = strstr(buf, "\n\n");
    body = body ? body + 4 : lf ? lf + 2 : buf + n;
    char *l = strstr(buf, "\nLocation: ");
    if (l && l < body)
        sscanf(l, "\nLocation: %255s", loc);
    return weather_parse(file_status, loc, body, n - (unsigned)(body - buf), w, text);
}

static void answers(const char *dir)
{
    struct weather w;
    char text[W_TEXT];
    check("ok.http: parsed", parse_file(dir, "ok.http", &w, text) == W_OK);
    check_str("ok.http: place", w.place, "Copenhagen");
    check_str("ok.http: condition", w.cond, "Patchy rain nearby");
    check_str("ok.http: temperature, with the degree sign of ISO 8859-1", w.temp, "+8\xB0" "C");
    char wind[] = {(char)(G_ARROW + 2), '5', 'm', '/', 's', 0};
    check_str("ok.http: wind, with the arrow to the east", w.wind, wind);
    check_str("ok.http: humidity", w.humid, "77%");

    check("zurich.http: parsed", parse_file(dir, "zurich.http", &w, text) == W_OK);
    check_str("zurich.http: the u with umlaut of ISO 8859-1", w.place, "Z\xFCrich");
    char wind2[] = {(char)(G_ARROW + 9), '5', 'k', 'm', '/', 'h', 0};
    check_str("zurich.http: the arrow to the south-west", w.wind, wind2);

    check("lf.http: lines that end in LF alone, no Content-Length",
          parse_file(dir, "lf.http", &w, text) == W_OK);
    check_str("lf.http: blanks around a field dropped", w.cond, "Light snow");
    check_str("lf.http: place", w.place, "Oslo");
    char wind3[] = {(char)(G_ARROW + 6), ' ', '7', 'k', 'm', '/', 'h', 0};
    check_str("lf.http: the arrow to the north-west", w.wind, wind3);
    check_str("lf.http: the humidity before the newline", w.humid, "93%");

    check("unknown.http: status 500", parse_file(dir, "unknown.http", &w, text) == W_STATUS &&
          file_status == 500);
    check_str("unknown.http: the body's first line", text,
              "location not found: location not found");

    check("redirect.http: status 301", parse_file(dir, "redirect.http", &w, text) == W_STATUS &&
          file_status == 301);
    check_str("redirect.http: the Location, cut to W_TEXT", text,
              "https://wttr.in/Copenhagen?format=%l|%C");

    check("fields.http: not 5 fields", parse_file(dir, "fields.http", &w, text) == W_FIELDS);
    check_str("fields.http: the text", text, "Sorry, we are running out of queries");
    check("fields.http: no fields kept", w.place[0] == 0);
    check("an empty body", weather_parse(200, "", "", 0, &w, text) == W_FIELDS && text[0] == 0);
    const char six[] = "a|b|c|d|e|f\n";
    check("six fields", weather_parse(200, "", six, sizeof six - 1, &w, text) == W_FIELDS);
}

static void settings(void)
{
    struct cfg c;
    check("no file: the defaults", cfg_parse(&c, "", 0) == 0 && strcmp(c.host, "wttr.in") == 0 &&
          c.port == 0 && !c.tls && c.place[0] == 0 && c.units == 0);
    const char *t = "# The weather\r\nplace  San Francisco  \r\n\r\nUNITS M\r\n"
                    "server 10.0.0.2:8080 # the proxy\r\n";
    check("a file with comments, blanks, and CR LF", cfg_parse(&c, t, (unsigned)strlen(t)) == 0);
    check_str("place", c.place, "San Francisco");
    check_str("server", c.host, "10.0.0.2");
    check("port", c.port == 8080);
    check("units", c.units == 'm');
    t = "place Oslo\nwind strong\nserver x:0\nserver y:65536\nserver :80\nunits k\nserver h";
    check("the first bad line is 2", cfg_parse(&c, t, (unsigned)strlen(t)) == 2);
    check_str("the good lines kept", c.place, "Oslo");
    check_str("the last server", c.host, "h");
    check("no port of its own", c.port == 0);
    t = "server HTTPS://wttr.in";
    check("a server with https://", cfg_parse(&c, t, (unsigned)strlen(t)) == 0 && c.tls &&
          c.port == 0 && strcmp(c.host, "wttr.in") == 0);
    t = "server https://h:4437\nserver http://i:81";
    check("the last server again, with http://", cfg_parse(&c, t, (unsigned)strlen(t)) == 0 &&
          !c.tls && c.port == 81 && strcmp(c.host, "i") == 0);
    t = "server https://";
    check("https:// with no server", cfg_parse(&c, t, (unsigned)strlen(t)) == 1);
    char longp[200];
    memset(longp, 'a', sizeof longp);
    memcpy(longp, "place ", 6);
    check("a place too long", cfg_parse(&c, longp, sizeof longp) == 1 && c.place[0] == 0);
}

static void urls(void)
{
    struct cfg c;
    char buf[URL_SIZE];
    cfg_parse(&c, "", 0);
    weather_url(&c, buf, sizeof buf);
    check_str("the URL with no place", buf, "http://wttr.in/?format=%l|%C|%t|%w|%h&M");
    const char *t = "place New York/\xC3\xBC\nunits u\nserver example.org:81\n";
    cfg_parse(&c, t, (unsigned)strlen(t));
    unsigned n = weather_url(&c, buf, sizeof buf);
    check_str("the URL with a place, units, and a server", buf,
              "http://example.org:81/New+York%2F%C3%BC?format=%l|%C|%t|%w|%h&u");
    check("its length", n == strlen(buf));
    check("a buffer too small", weather_url(&c, buf, 40) == 0);
    // The longest: every byte of the place escaped, and the longest server
    char longest[200] = "units m\nplace ";
    memset(longest + strlen(longest), '/', CFG_PLACE - 1);
    strcat(longest, "\nserver https://");
    memset(longest + strlen(longest), 'h', CFG_HOST - 1);
    strcat(longest, ":65535");
    check("the longest settings", cfg_parse(&c, longest, (unsigned)strlen(longest)) == 0 &&
          strlen(c.place) == CFG_PLACE - 1 && strlen(c.host) == CFG_HOST - 1 && c.port == 65535);
    n = weather_url(&c, buf, sizeof buf);
    check("the longest URL fills URL_SIZE", n == URL_SIZE - 1 && n == strlen(buf));
    check("and does not fit in a byte less", weather_url(&c, buf, URL_SIZE - 1) == 0);
}

static void utf8(void)
{
    char out[8];
    utf8_to_screen("ab\x01\x7F" "c", 5, out, sizeof out);
    check_str("control codes as ?", out, "ab??c");
    utf8_to_screen("\xE2\x82\xAC\xF0\x9F\x8C\xA7\xEF\xB8\x8F", 10, out, sizeof out);
    check_str("the euro and an emoji as ?, its variation selector dropped", out, "??");
    utf8_to_screen("\xE2\x86", 2, out, sizeof out);
    check_str("a sequence cut short", out, "?");
    utf8_to_screen("\x80" "a", 2, out, sizeof out);
    check_str("a lone continuation byte", out, "?a");
    utf8_to_screen("abcdefghij", 10, out, sizeof out);
    check_str("cut to the size", out, "abcdefg");
}

int main(int argc, char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "usage: weather_test DIR\n");
        return 2;
    }
    answers(argv[1]);
    settings();
    urls();
    utf8();
    printf("%d of %d checks passed\n", passed, passed + failed);
    return failed != 0;
}
