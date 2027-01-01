// The entries of the monitor's ROM for a C program (monitor/README.md, "The
// dispatch table"). The program is built with nicebuild.py --monitor --asm
// mon.nasm, whose stubs call the entries: a call to one of these functions
// is a call to the stub of its name, such as _mon_scr_cls for the entry
// scr_cls. Every function here starts with mon_, so that its name clashes
// with none of the program's. The program runs at 0x40000, with the ROM
// visible, as every program for the monitor does. printf and the other
// output of the C library reach the monitor's outputs through the putc
// vector, without this header.
#ifndef MON_H
#define MON_H

// Back to the monitor's main loop with a status, on a fresh stack. exit()
// of the C library returns to the monitor too, with the stack of the entry.
__attribute__((noreturn)) void mon_exit(int status);

// The version of the dispatch table: the major number in bits 31..16, the
// minor in 15..0.
unsigned mon_version(void);

// A character, bits 7..0, to the outputs that mon_out selects: on the
// screen at the cursor, which moves on; on the line as it is.
void mon_putc(int c);

// The outputs of mon_putc: bit 0 the line, bit 1 the screen, both at reset.
// Returns the old ones.
enum { MON_OUT_LINE = 1, MON_OUT_SCREEN = 2 };
unsigned mon_out(unsigned outputs);

// The screen blank in the current color, the cursor at the top left.
void mon_scr_cls(void);

// The cursor to a column, 0 to 79, and a row, 0 to 31.
void mon_scr_moveto(int col, int row);

// The cursor's column, and its row. The table's scr_getxy gives both at
// once, in R1 and R2, which C cannot take; mon.nasm has a stub for each.
int mon_scr_getx(void);
int mon_scr_gety(void);

// The color of the characters put from now on, bits 31..8 of a screen
// word: the background in 31..20, the foreground in 19..8. Returns the
// old one.
unsigned mon_scr_color(unsigned color);

// Colors for mon_scr_color: a foreground and a background, added or
// or-ed, such as MON_FG_YELLOW | MON_BG_BLUE. A color left out is black.
#define MON_FG_BLACK         0x00000000u
#define MON_FG_RED           0x000F0000u
#define MON_FG_GREEN         0x0000F000u
#define MON_FG_YELLOW        0x000FF000u
#define MON_FG_BLUE          0x00000F00u
#define MON_FG_MAGENTA       0x000F0F00u
#define MON_FG_CYAN          0x0000FF00u
#define MON_FG_WHITE         0x000FFF00u
#define MON_FG_GRAY          0x00088800u
#define MON_FG_LIGHT_RED     0x000F6600u
#define MON_FG_LIGHT_GREEN   0x0008E800u
#define MON_FG_LIGHT_BLUE    0x0000DF00u
#define MON_FG_DARK_BLUE     0x00003600u

#define MON_BG_BLACK         0x00000000u
#define MON_BG_RED           0xF0000000u
#define MON_BG_GREEN         0x0F000000u
#define MON_BG_YELLOW        0xFF000000u
#define MON_BG_BLUE          0x00F00000u
#define MON_BG_MAGENTA       0xF0F00000u
#define MON_BG_CYAN          0x0FF00000u
#define MON_BG_WHITE         0xFFF00000u
#define MON_BG_GRAY          0x88800000u
#define MON_BG_LIGHT_RED     0xF6600000u
#define MON_BG_LIGHT_GREEN   0x8E800000u
#define MON_BG_LIGHT_BLUE    0x0DF00000u
#define MON_BG_DARK_BLUE     0x03600000u

// The files of the SD card's FAT32 file system, from table 1.1, and
// mon_fs_write and mon_fs_delete from table 1.2 (monitor/README.md,
// "Files"; the errors in doc/PROGRAMMING.md, "The monitor's error codes").
// The addresses are NICE word addresses, not C pointers: a name is one
// character per word up to a 0 word, and mon_fs_read and mon_fs_write
// take one byte per word, so a C program passes the address of an array
// of unsigned words of its own, which mon_words gives (below), or of
// words outside its memory, which it reads with nice_peek and writes with
// nice_poke. An error is negative: -1 to -8 those of the SD controller,
// and -16 on those of FAT32.

// The card in a slot mounted, and the files that were open closed. 0, or
// an error.
int mon_fs_mount(unsigned slot);

// A file of the folder NICE of the card's root directory opened, with
// mode 0 to read, with mode 1 to write, made or truncated (table 1.2), or
// with mode 2 a folder: the current folder, whose name is empty, NICE
// itself, whose name is /, or one by its path, or with mode 3 to append,
// at the file's end, which is made when it is not there (table 1.10,
// MON_FS_APPEND). The name is its long name, up to 255 characters, or its
// 8.3 name, in either case (table 1.4), and may be a path,
// GAMES/CHESS.BIN, of the folders inside NICE. A name with no leading /
// starts in the current folder, which is NICE until mon_fs_chdir sets
// another (table 1.11), and one with a leading / in NICE. Two may be
// open at once. A handle, 0 or 1, or an error.
int mon_fs_open(unsigned name, int mode);

// Up to n bytes of a file read, one per word from buf. The number read, 0
// at the end, or an error.
int mon_fs_read(int handle, unsigned buf, unsigned n);

// The next entry of a directory: in the 4 words from buf, the 11 bytes of
// the 8.3 name, padded with blanks, and the attributes, 4 bytes to a word
// from bits 7..0, and the size. 1, 0 at the end, or an error.
int mon_fs_readdir(int handle, unsigned buf);

// A file or directory closed; a file opened to write is finished, its
// size written. 0, or an error.
int mon_fs_close(int handle);

// Up to n bytes written to a file opened to write, from bits 7..0 of the
// words from buf. The number written, fewer when the card is full, or an
// error. Table 1.2.
int mon_fs_write(int handle, unsigned buf, unsigned n);

// A file of the folder NICE, or of a folder inside it by its path,
// deleted, with its long-name entries. 0, or an error.
// Table 1.2.
int mon_fs_delete(unsigned name);

// The UDP endpoint, from table 1.3 (monitor/README.md, "The network"): one
// local port, and datagrams of bytes one per word, as for the files. An
// error is negative, from -40 (doc/PROGRAMMING.md, "The monitor's error
// codes").

// The endpoint opened on a local port, or with 0 on one from 49152 to
// 65535, and the port for Ethernet frames enabled. The port, or an error.
int mon_udp_open(unsigned port);

// n bytes, up to 1472, from bits 7..0 of the words from buf, sent as a
// datagram to a port of an IP address, through the gateway of DHCP when
// the address is in another network. 0, or an error.
int mon_udp_send(unsigned ip, unsigned port, unsigned buf, unsigned n);

// Up to n bytes of the next datagram copied, one per word from buf, and
// its source's IP address and port to the 2 words at src, unless src is
// 0; with n 0 nothing, and the datagram stays. Does not wait. The bytes
// copied, 0 when none waits, or an error.
int mon_udp_recv(unsigned buf, unsigned n, unsigned src);

// The endpoint closed, and the port for Ethernet frames disabled. 0.
int mon_udp_close(void);

// The IP address from the network's DHCP server, as BASIC's DHCP gets it,
// with the mask, the gateway, and the DNS server, printing nothing. With
// an address set, it asks for that one. Waits up to 16 seconds. 0, or an
// error. Entry 23 (issue #111).
int mon_net_dhcp(void);

// The poll of the network: the frames that wait taken, a datagram for the
// endpoint held for mon_udp_recv. Never waits. Not negative. A program that
// uses the network calls it every 100 ms or so. Entry 24 (issue #111).
int mon_net_poll(void);

// The IP settings, DNS, and TCP, from table 1.5 (monitor/README.md, "TCP
// and DNS"). A program checks that mon_version is 0x00010005 or more.
// These take C pointers: the program joins mon_c.nasm too, with
// nicebuild.py --monitor --asm mon.nasm --asm mon_c.nasm, whose stubs
// turn a pointer into the address of the ROM's windows: MON_ENTRY names
// the stub of mon_c.nasm, _c_ and the entry's name. An error is negative,
// from -40 (doc/PROGRAMMING.md, "The monitor's error codes").
#define MON_ENTRY(name) __attribute__((import_name("c_" #name)))

// The IP address, the mask, the gateway, and the DNS server, each 0 for
// none, written to cfg. 0. Entry 21.
MON_ENTRY(net_config) int mon_net_config(unsigned cfg[4]);

// The four set from cfg, as mon_net_config gives them, for a network with
// no DHCP. A new IP address ends every TCP connection in MON_E_TRESET. 0.
// Entry 22.
MON_ENTRY(net_set) int mon_net_set(const unsigned cfg[4]);

// The IPv4 address of a name, up to its 0 byte, written to *ip: an
// address with dots, such as 192.168.1.10, as it is, or else the answer of
// the DNS server, which takes up to about 9 seconds. 0, or an error. Entry
// 25.
MON_ENTRY(dns_lookup) int mon_dns_lookup(const char *name, unsigned *ip);

// TCP, up to 4 connections at once, each with a control block of
// MON_TCP_CB_WORDS(rx, tx) words in the program's RAM, which is the
// ROM's from mon_tcp_open or mon_tcp_listen until mon_tcp_state gives
// MON_TCP_FREE. The ROM moves a connection only when the program calls an
// entry of the network: a program polls, with mon_net_poll, every 100 ms
// or so.
#define MON_TCP_CB_WORDS(rx, tx) (32 + ((rx) + 3) / 4 + ((tx) + 3) / 4)
#define MON_TCP_SIZES(rx, tx) (((unsigned)(rx) << 16) | (unsigned)(tx))
// The words of a control block that a program may read while the ROM has
// it (issue #207): the local port, the peer's port, and the peer's IP
// address, the peer's two 0 while the handle listens. The rest is the ROM's.
enum {
    MON_TCP_CB_LPORT = 3,
    MON_TCP_CB_RPORT = 4,
    MON_TCP_CB_RIP = 5,
};
enum {
    MON_TCP_FREE = 0,        // the handle is free
    MON_TCP_CONNECTING = 1,  // the handshake, of a listening handle's peer
                             // too; bytes sent go after it
    MON_TCP_OPEN = 2,        // send and receive
    MON_TCP_PEER_CLOSED = 3, // receive what is left, then MON_E_TEOF;
                             // send; close
    MON_TCP_CLOSING = 4,     // after mon_tcp_close; the handle frees itself
    MON_TCP_LISTEN = 5,      // mon_tcp_listen's, until a peer connects
    MON_TCP_HANDSHAKE = 6,   // SSH's handshake, until the shell is open,
                             // of mon_ssh_state alone (table 1.14)
};
enum {
    MON_E_NOIP = -40, MON_E_PORT = -41, MON_E_UCLOSED = -42,
    MON_E_ULONG = -43, MON_E_NOROUTE = -44, MON_E_NODHCP = -45,
    MON_E_NODNS = -46, MON_E_DNSTIME = -47, MON_E_DNSNAME = -48,
    MON_E_DNSFAIL = -49, MON_E_THANDLE = -50, MON_E_TFULL = -51,
    MON_E_TSIZE = -52, MON_E_TREFUSED = -53, MON_E_TRESET = -54,
    MON_E_TTIMEOUT = -55, MON_E_TCLOSED = -56, MON_E_TEOF = -57,
};
// The errors of TLS's entries, table 1.12 (doc/TLS.md)
enum {
    MON_E_NOTLS = -58, MON_E_TLSBUSY = -59, MON_E_TLSCLOCK = -60,
    MON_E_TLSPROTO = -61, MON_E_TLSALERT = -62, MON_E_TLSTAG = -63,
    MON_E_TLSROOT = -64, MON_E_TLSSIG = -65, MON_E_TLSNAME = -66,
    MON_E_TLSDATE = -67, MON_E_TLSCERT = -68,
};
// The errors of SSH's entries, table 1.14 (doc/SSH.md)
enum {
    MON_E_SSHKEY = -69, MON_E_SSHPROTO = -70, MON_E_SSHALG = -71,
    MON_E_SSHTAG = -72, MON_E_SSHTIME = -73,
};
// The words of a session block of mon_ssh_listen, in the program's RAM
enum { MON_SSH_WORDS = 2284 };

// The errors of HTTP's entries, table 1.15 (doc/HTTP.md)
enum {
    MON_E_HTTPURL = -74, MON_E_HTTPBAD = -75, MON_E_HTTPSHORT = -76,
};
// The words of a session block of mon_http_open, in the program's RAM
enum { MON_HTTP_WORDS = 864 };

// The errors of the entries of SSH's client, table 1.16 (doc/SSH.md)
enum {
    MON_E_SSHSIG = -77, MON_E_SSHAUTH = -78,
};
// The error of both sides of SSH for a peer with no strict key exchange
// (#278)
enum { MON_E_SSHSTRICT = -79 };

// A connection opened to a port of an IP address, with the rings of
// MON_TCP_SIZES(rx, tx) bytes, each 64 or more, in the control block cb. Waits
// up to 3 seconds for ARP, sends the SYN, and does not wait for the
// answer. A handle, 0 to 3, or an error. Entry 26.
MON_ENTRY(tcp_open) int mon_tcp_open(unsigned *cb, unsigned ip,
                                     unsigned port, unsigned sizes);

// The state of a handle, MON_TCP_FREE to MON_TCP_LISTEN, or the connection's
// error, or MON_E_THANDLE. A state not known here is one to wait in. Entry 27.
int mon_tcp_state(int h);

// Up to n bytes from buf taken into the ring to send, and sent as far as
// the windows let them. The bytes taken, 0 when the ring is full, or an
// error. Entry 28.
MON_ENTRY(tcp_send) int mon_tcp_send(int h, const void *buf, unsigned n);

// Up to n of the bytes received copied to buf. The bytes copied, 0 when
// none wait, MON_E_TEOF when the peer has closed and every byte is read, or
// an error. Entry 29.
MON_ENTRY(tcp_recv) int mon_tcp_recv(int h, void *buf, unsigned n);

// A close, abort 0, which sends the bytes that wait, then the FIN, and
// drops what comes, or an abort, abort 1, which sends a RST. The handle
// frees itself, or at once for an abort or an error. 0, or MON_E_THANDLE.
// Entry 30.
int mon_tcp_close(int h, int abort);

// A handle that waits in MON_TCP_LISTEN for a peer to connect to port, 1 to
// 65535 but 4510, with the rings of MON_TCP_SIZES(rx, tx) bytes in the
// control block cb. The first SYN takes it, through MON_TCP_CONNECTING, to
// MON_TCP_OPEN, one connection for each handle; a failed handshake brings it
// back to MON_TCP_LISTEN. Other handles may listen on the same port. Sends
// nothing, and does not wait. A handle, 0 to 3, or an error. Entry 31.
MON_ENTRY(tcp_listen) int mon_tcp_listen(unsigned *cb, unsigned port,
                                         unsigned sizes);

// The services of table 1.6 (issue #152), which BASIC uses too. A
// program checks that mon_version is 0x00010006 or more. Those with
// MON_ENTRY take C pointers, as those of table 1.5 do.

// A line typed on the console into buf, one character a word, up to n
// characters and a 0 word after them, so buf has n + 1 words: BASIC's
// line, with the scrollback's keys before it, and TAB, which completes
// the name of a file of the card's folder. The number of characters.
// Entry 32.
MON_ENTRY(con_getline) int mon_con_getline(unsigned *buf, unsigned n);

// A line of a .bin file, one character a word up to a 0 word: ADDR WORD
// in hex writes WORD at ADDR in a program's RAM. counts, which the
// program clears before the first line, has the words written, the
// lowest and highest address, the lines skipped, the number of the
// first, the lines, and the end of a program's RAM, which it writes. 1
// when the word was written, 0 for blanks only, -1 when the line was
// skipped. Entry 33.
MON_ENTRY(bin_line) int mon_bin_line(const unsigned *line,
                                     unsigned counts[7]);

// The clock of the time of day set to secs since 1970, in local time,
// and usecs, and on the MEGA65 its real-time clock, in the years 2000 to
// 2099. 0. Entry 34.
int mon_clock_set(unsigned secs, unsigned usecs);

// The DHCP server of the last exchange, and the NTP server that DHCP
// gave, each 0 for none, written to srv. 0. Entry 35.
MON_ENTRY(net_servers) int mon_net_servers(unsigned srv[2]);

// The state after a program, for a program that runs another: F1, F0,
// and U of the SR, the FPU, the sound, the font base, and the mode word
// cleared, the network closed, and the cursor shown at its registers. 0.
// Entry 36.
int mon_restore(void);

// The services of table 1.7 (issue #153), for BASIC's own line and its
// banner. A program checks that mon_version is 0x00010007 or more.

// The word address of the monitor's version, a packed text, four
// characters a word, such as V2.3.1. Entry 37.
unsigned mon_build(void);

// The next byte of the console, waited for when bit 0 of flags is 1, or
// -1 when none waits and bit 0 is 0. Meanwhile it keeps the network going,
// as con_getline does, and with bit 1 shows an address that DHCP gets,
// for a caller whose line is empty. Entry 38.
int mon_con_key(unsigned flags);

// The scrollback: rows further back when rows is above 0, -rows forward
// when it is below 0, and the screen again when it is 0 or reaches the
// screen. No rows further back while the high-resolution mode shows,
// whose picture has the scrollback's words. The rows shown back now, 0
// for the screen. Entry 39.
int mon_scr_back(int rows);

// TAB on a line of words, one character each, with the cursor at cursor
// and room up to end, the word after the last: completes the name of a
// file of the card's folder before the cursor, or lists the matches and
// shows the line again, up to the cursor. The new cursor. Entry 40.
MON_ENTRY(fs_complete) unsigned *mon_fs_complete(unsigned *line, unsigned *cursor,
                                                 unsigned *end);

// The service of table 1.8, for BASIC's screen editor. A program checks
// that mon_version is 0x00010008 or more.

// The rows of the screen that go on from the row above, bit r for row r,
// 1 to 31: mon_putc sets a row's bit when it wraps to it past the last
// column, clears it at a LF and when the row is written again from its
// column 0, and shifts the word when the screen scrolls; scr_cls clears
// it, and so does the end of a program that moved the cursor through
// its registers. Since V2.4.1, in a table that is still 1.8,
// mon_scr_moveto and the end of a program forget a wrap, so that what
// goes to column 0 next starts a line of its own. links the new word,
// or -1 to keep it. The old word. Entry 41.
unsigned mon_scr_links(unsigned links);

// The NICE word address of a C array of words, for the entries above
// that take one character or byte per word, such as mon_fs_open's name
// and mon_fs_read's buffer, which the program then reads as plain unsigned
// words. Not an entry of the table: its stub in mon_c.nasm returns the
// address at once.
MON_ENTRY(mon_words) unsigned mon_words(const unsigned *p);

// The next entry of a directory, as mon_fs_readdir gives it in the 4
// words from buf, and its name in the words from name, one character per word
// up to a 0 word, 256 words at most: its long name, or else its 8.3 name
// as a name, HELLO.BIN, in lower case where the entry says so. A
// character of a long name outside ASCII is ?. 1, 0 at the end, or an
// error. Table 1.4 (monitor/README.md, "Files").
int mon_fs_readname(int handle, unsigned buf, unsigned name);

// The service of table 1.9, for a program that moves in a file it reads,
// such as BASIC's SEEK, EOF, and LOF. A program checks that mon_version
// is 0x00010009 or more.

// The position of a file opened to read set, in bytes from 0: the next
// mon_fs_read reads from there. A position past the file's size is its
// size, the end. Nothing is read from the card: a chain of clusters that
// breaks before the position is an error of the next mon_fs_read. 0, or
// an error. Entry 42 (monitor/README.md, "Files").
int mon_fs_seek(int handle, unsigned pos);

// The position and the size of a file opened to read, in the 2 words
// from buf, which mon_words gives for a C array; for a file opened to
// write, both are the bytes it has, from table 1.10 on. 0, or an error.
// Entry 43.
int mon_fs_size(int handle, unsigned buf);

// The current folder, of table 1.11 (issue #217), where a name with no
// leading / starts. A program checks that mon_version is 0x0001000B or
// more. It is a path inside NICE, and NICE itself after the cold start
// and after mon_fs_mount. A program's return keeps it.

// The current folder set to the folder of a path, as mode 2 of
// mon_fs_open takes it: GAMES, GAMES/, or /GAMES. A path with no leading
// / goes on from the current folder, / is NICE, and .. alone is the
// folder above, which is an error in NICE. The path is walked first, so
// an error leaves the current folder as it was. 0, or an error: -33 when
// the current folder itself is not on the card, as after a swap, which a
// path with a leading / gets around. Entry 44 (monitor/README.md,
// "Files").
int mon_fs_chdir(unsigned path);

// The current folder's path inside NICE, one character per word up to a
// 0 word, written to the 256 words from buf, with no / at its start or
// its end: GAMES/OLD. Its length, 0 in NICE. Entry 45.
int mon_fs_cwd(unsigned buf);

// The modes of mon_fs_open
enum {
    MON_FS_READ = 0, MON_FS_WRITE = 1, MON_FS_DIR = 2,
    MON_FS_APPEND = 3,                  // table 1.10 (issue #186)
};

// The TLS 1.3 client, table 1.12, in the TLS image of the MEGA65's ROM
// (doc/TLS.md), one connection at a time on a TCP handle. Each gives
// MON_E_NOTLS on a board without it.

// The handshake on the TCP handle h, connecting or open, for the host's
// name, up to its 0 byte, as mon_dns_lookup takes it, with the check of
// the server's certificates; waits up to 10 seconds. 0, or an error:
// MON_E_TLSBUSY while another connection is open, MON_E_TLSCLOCK while
// the clock is not set, MON_E_TLSROOT to MON_E_TLSCERT for certificates
// that do not pass. After an error, the handle is the program's to
// close. When alert is not 0, *alert is the number of the alert: the
// server's, for MON_E_TLSALERT, or the one sent to the server. Entry 46.
MON_ENTRY(tls_open) int mon_tls_open(int h, const char *host, int *alert);

// As mon_tcp_send, on a handle that mon_tls_open took, in records of up
// to 1024 bytes. Entry 47.
MON_ENTRY(tls_send) int mon_tls_send(int h, const void *buf, unsigned n);

// As mon_tcp_recv, on a handle that mon_tls_open took: the bytes of the
// records whose tags fit, MON_E_TEOF after the server's close_notify.
// Entry 48.
MON_ENTRY(tls_recv) int mon_tls_recv(int h, void *buf, unsigned n);

// As mon_tcp_state, on a handle that mon_tls_open took, with
// MON_TCP_PEER_CLOSED only after the server's close_notify or once
// mon_tls_recv has met the end of TCP; with *alert, when alert is not 0,
// as mon_tls_open gives it. Entry 49.
MON_ENTRY(tls_state) int mon_tls_state(int h, int *alert);

// close_notify after the bytes that wait, then the TCP close, as
// mon_tcp_close(h, 0). h -1 frees the TLS connection alone, for a program
// that aborts the TCP connection or whose handle is gone. 0, or an error.
// Entry 50.
int mon_tls_close(int h);

// The pieces of TLS, table 1.12, in the TLS image of the MEGA65's ROM
// (doc/TLS.md). Each gives MON_E_NOTLS on a board without it. A buffer
// of words, or of bytes that the entry takes 4 a word, starts at a
// multiple of 4; a buffer of bytes may start anywhere.

// SHA-256: a context of 26 words, started, given bytes, and ended, which
// writes the 32 bytes of the hash to out. 0. Entries 51 to 53.
typedef struct { unsigned w[26]; } mon_sha256_ctx;
MON_ENTRY(sha256_init) int mon_sha256_init(mon_sha256_ctx *c);
MON_ENTRY(sha256_add) int mon_sha256_add(mon_sha256_ctx *c, const void *p,
                                         unsigned n);
MON_ENTRY(sha256_end) int mon_sha256_end(mon_sha256_ctx *c,
                                         unsigned char out[32]);

// ChaCha20-Poly1305 of RFC 8439: a key of 32 bytes, a nonce of 12, the
// extra data, and the buffer, each at a multiple of 4, and the tag of
// 16 bytes. mon_aead_seal encrypts the buffer in place and writes the
// tag: 0. mon_aead_open checks the tag and decrypts the buffer when it
// fits: 0, or MON_E_TLSTAG with the buffer as it was. The bytes of the
// buffer's last word past len are kept. Entries 54 and 55.
struct mon_aead {
    const void *key, *nonce, *aad;
    unsigned aad_len;
    void *buf;
    unsigned len;
    void *tag;
};
MON_ENTRY(aead_seal) int mon_aead_seal(const struct mon_aead *a);
MON_ENTRY(aead_open) int mon_aead_open(const struct mon_aead *a);

// X25519 of RFC 7748: the scalar k and the point u, 32 bytes each, to
// out, each at a multiple of 4. 0. Entry 56.
MON_ENTRY(x25519) int mon_x25519(unsigned char out[32],
                                 const unsigned char k[32],
                                 const unsigned char u[32]);

// RSA's check of a signature of a hash, at a multiple of 4: the
// modulus, its big-endian bytes, 1024 to 4096 bits and a multiple of
// 32, with a leading 0 byte or none, the exponent, up to 4 bytes, and
// the signature, as many bytes as the modulus, with MON_RSA_PKCS1 or
// MON_RSA_PSS, whose salt has 32 bytes, for the SHA-256 hash of 32
// bytes, or MON_RSA_PKCS1_384 for the SHA-384 hash of 48, and a
// workspace of MON_RSA_WORK words. 0 when the signature fits,
// MON_E_TLSSIG when it does not, or MON_E_TLSCERT for a key that cannot
// be used. Entry 57.
enum { MON_RSA_PKCS1 = 0, MON_RSA_PSS = 1, MON_RSA_PKCS1_384 = 2, MON_RSA_WORK = 684 };
struct mon_rsa {
    const unsigned char *n;
    unsigned n_len;
    const unsigned char *e;
    unsigned e_len;
    const unsigned char *sig;
    unsigned sig_len;
    const unsigned char *hash;
    unsigned kind;
    unsigned *work;
};
MON_ENTRY(rsa_verify) int mon_rsa_verify(const struct mon_rsa *r);

// n random words, SHA-256 of the board's noise, written to buf. 0.
// Entry 58.
MON_ENTRY(random_fill) int mon_random_fill(unsigned *buf, unsigned n);

// ECDSA's check of a signature, table 1.13, on the curve P-256 or P-384,
// MON_EC_P256 or MON_EC_P384: the key, 0x04 and its x and y, big-endian,
// 65 or 97 bytes, the signature, an ECDSA-Sig-Value of DER, the SEQUENCE
// of r and s that TLS and X.509 carry, and the hash, at a multiple of 4,
// of which the first 32 or 48 bytes count, and a workspace of
// MON_EC_WORK words. 0 when the signature fits, MON_E_TLSSIG when it
// does not or cannot be read, or MON_E_TLSCERT for a curve or a key that
// cannot be used. Entry 62.
enum { MON_EC_P256 = 256, MON_EC_P384 = 384, MON_EC_WORK = 684 };
struct mon_ecdsa {
    unsigned curve;
    const unsigned char *key;
    unsigned key_len;
    const unsigned char *sig;
    unsigned sig_len;
    const unsigned char *hash;
    unsigned hash_len;
    unsigned *work;
};
MON_ENTRY(ecdsa_verify) int mon_ecdsa_verify(const struct mon_ecdsa *e);

// SHA-384, table 1.13: a context of 50 words, as SHA-256's, whose end
// writes the 48 bytes of the hash to out. 0. Entries 59 to 61.
typedef struct { unsigned w[50]; } mon_sha384_ctx;
MON_ENTRY(sha384_init) int mon_sha384_init(mon_sha384_ctx *c);
MON_ENTRY(sha384_add) int mon_sha384_add(mon_sha384_ctx *c, const void *p,
                                         unsigned n);
MON_ENTRY(sha384_end) int mon_sha384_end(mon_sha384_ctx *c,
                                         unsigned char out[48]);

// The SSH server, table 1.14 (doc/SSH.md), in the TLS image. Each gives
// MON_E_NOTLS on a board without it. A session lives in a block of
// MON_SSH_WORDS words in the program's RAM, which the program gives.

// The host key read from the card into the block, from the file path, as
// mon_fs_open takes it, or from /SSH/HOSTKEY when path is 0: OpenSSH's
// private key file of an Ed25519 key with no passphrase, as ssh-keygen -t
// ed25519 -N "" writes it. The block then holds the TCP handle h, of
// mon_tcp_listen. 0, MON_E_TSIZE for a block below 0x40000, or
// MON_E_SSHKEY for a key that is not there or cannot be read. Entry 63.
MON_ENTRY(ssh_listen) int mon_ssh_listen(int h, unsigned *block,
                                         const char *path);

// The state of the block's session, after a step of it of at most 25 ms, as
// mon_ssh_send and mon_ssh_recv take one: MON_TCP_LISTEN until a client
// connects, MON_TCP_CONNECTING while its TCP connection is half open, and
// MON_TCP_LISTEN again if it does not answer, MON_TCP_HANDSHAKE until its shell is open, MON_TCP_OPEN, and
// MON_TCP_PEER_CLOSED after its EOF. Once the session ended, its error,
// MON_E_SSHPROTO to MON_E_SSHTIME, MON_E_SSHSTRICT, or one of TCP, or
// MON_TCP_PEER_CLOSED after the client's close, until mon_ssh_close; then MON_TCP_CLOSING until
// the TCP handle is free, and MON_TCP_FREE, as for a block that holds no
// session. The TCP control block stays the ROM's until then too. Entry 64.
MON_ENTRY(ssh_state) int mon_ssh_state(unsigned *block);

// Bytes of the session's channel, as mon_tcp_send: the bytes taken, 0 when
// none fit, or while the handshake or a key exchange runs, MON_E_TCLOSED
// once the session ended, or its error. Up to 1024 bytes a call. Entry 65.
MON_ENTRY(ssh_send) int mon_ssh_send(unsigned *block, const void *p, int n);

// The bytes of the session's channel, as mon_tcp_recv: the bytes copied, 0
// when none wait, MON_E_TEOF after the client's EOF or close once every byte
// is read, MON_E_TCLOSED after mon_ssh_close, or the session's error. Entry 66.
MON_ENTRY(ssh_recv) int mon_ssh_recv(unsigned *block, void *p, int n);

// The end of the session: with abort 0, the exit status 0 and the channel's
// close after the bytes that wait, then up to 2 s for the client to close its
// side, and TCP's close; with 1, a RST, and the block is free at once, also
// when its session failed or closes. 0, or MON_E_THANDLE. Entry 67.
MON_ENTRY(ssh_close) int mon_ssh_close(unsigned *block, int abort);

// What the block knows of its session: the user's name of the login, the
// terminal's size, 0 until the client sends one, and the session's end, its
// error or MON_TCP_PEER_CLOSED, 0 while it runs. 0, or MON_E_THANDLE. Entry
// 68.
typedef struct {
    char user[68];                  // up to 64 bytes and a 0
    int cols, rows;
    int end;
} mon_ssh_info_t;
MON_ENTRY(ssh_info) int mon_ssh_info(unsigned *block, mon_ssh_info_t *info);

// The fingerprint of the block's host key, SHA-256 of its public key's
// blob, written to fp, at a multiple of 4: ssh-keygen -l prints it in
// base64. 0, or MON_E_SSHKEY for a block that holds no key. Entry 69.
MON_ENTRY(ssh_hostkey) int mon_ssh_hostkey(const unsigned *block,
                                           unsigned char fp[32]);

// The pieces of SSH, table 1.14 (doc/SSH.md), in the TLS image. Each
// gives MON_E_NOTLS on a board without it.

// SHA-512: a context of SHA-384's, started, given bytes with
// mon_sha384_add, and ended, which writes the 64 bytes of the hash to
// out. 0. Entries 70 and 71.
MON_ENTRY(sha512_init) int mon_sha512_init(mon_sha384_ctx *c);
MON_ENTRY(sha512_end) int mon_sha512_end(mon_sha384_ctx *c,
                                         unsigned char out[64]);

// Ed25519's signature of RFC 8032 of the message msg, of len bytes, with
// the private key's 32 bytes, seed, and its public key's 32, pub, written
// to the 64 bytes of sig, R and S. The keys and sig at a multiple of 4.
// The public key is taken as it is, not made from the seed. 0. Entry 72.
struct mon_ed25519 {
    const unsigned char *seed, *pub;
    const void *msg;
    unsigned len;
    unsigned char *sig;
};
MON_ENTRY(ed25519_sign) int mon_ed25519_sign(const struct mon_ed25519 *e);

// The SSH client, table 1.16 (doc/SSH.md), in the TLS image. The handle h
// of mon_tcp_open becomes a session's with the block, for the user, a name
// of 1 to 64 bytes and a 0, and a terminal of size, its columns in bits
// 31..16 and its rows in 15..0. mon_ssh_state then goes on with it, and
// gives MON_TCP_CONNECTING, MON_TCP_HANDSHAKE, and MON_TCP_OPEN once the
// host's shell is open, and mon_ssh_send to mon_ssh_info work as on a
// server's. mon_ssh_hostkey gives the fingerprint of the host's key once
// its signature fits: the program compares it with the one it knows,
// before it sends a secret. 0, MON_E_TSIZE for a block below 0x40000, or
// MON_E_SSHAUTH for a name that cannot be one. Entry 77.
MON_ENTRY(ssh_connect) int mon_ssh_connect(int h, unsigned *block,
                                           const char *user, unsigned size);

// The image of the SSH client at the word address, SSH.BIN, which the
// program loaded into its RAM at 0x4C400, for a board whose ROM has no
// TLS image, or 0 to forget it. The entries of the client and of the
// pieces it is built of then work there too. 0, also with the TLS image
// in the ROM, or MON_E_NOTLS for one that is not whole, or is of another
// version. A program's end forgets it. Entry 78.
__attribute__((import_name("mon_ssh_image")))
int mon_ssh_image(unsigned address);

// The check of Ed25519's signature sig, 64 bytes, of the message msg, of
// len bytes, with the public key pub, 32 bytes. pub and sig at a multiple
// of 4. 0, or MON_E_SSHSIG when it does not fit. Entry 79, table 1.16.
struct mon_ed25519_check {
    const unsigned char *pub;
    const void *msg;
    unsigned len;
    const unsigned char *sig;
};
MON_ENTRY(ed25519_verify) int mon_ed25519_verify(const struct mon_ed25519_check *e);

// The HTTP client, table 1.15 (doc/HTTP.md, issue #247), which fetches a
// URL with GET, follows redirects, and gives the body in pieces. A session
// lives in a block of MON_HTTP_WORDS words in the program's RAM, which the
// program gives, and leaves alone up to mon_http_close. A program checks
// that mon_version is 0x0001000F or more.

// The URL, http://HOST[:PORT]/PATH, or https:// with TLS, up to 527 bytes,
// connected to. A session that the block has is closed first. Waits for DNS,
// up to 9 seconds, for ARP, up to 3, and for TLS's handshake, up to 10. 0,
// or an error of DNS, TCP, or TLS, or MON_E_HTTPURL for a URL that cannot be
// used. After an error too, mon_http_info works, and mon_http_close frees
// the block. Entry 73.
MON_ENTRY(http_open) int mon_http_open(unsigned *block, const char *url);

// Up to n bytes of the body copied to buf, after a step of the session: the
// bytes copied, 0 when none wait, or while the answer has not come,
// MON_E_TEOF once every byte is read, or an error: MON_E_HTTPBAD for an
// answer that is not HTTP, MON_E_HTTPSHORT for one cut short, or one of DNS,
// TCP, or TLS. Does not wait, but at a redirect as mon_http_open does. It has
// no timeout of its own once connected. The body comes for every status, so
// a program checks mon_http_info's. Entry 74.
MON_ENTRY(http_recv) int mon_http_recv(unsigned *block, void *buf, unsigned n);

// What the block knows of its session. The status is 0 until the headers of
// the last answer are read. That of a redirect, such as 301, stays when it is
// not followed: the sixth, one from https:// to http://, or one whose
// Location is no URL of the two. 0, or MON_E_THANDLE for a block with no
// session. Entry 75.
typedef struct {
    int status;             // such as 200, or 0
    int length;             // Content-Length, or -1 when it is not known
    int redirects;          // followed, up to 5
    int alert;              // the alert's number, after an error of TLS
    const char *url;        // in the block: the URL, after the redirects,
    const char *location;   // and the last answer's Location, or ""
} mon_http_info_t;
MON_ENTRY(http_info) int mon_http_info(unsigned *block, mon_http_info_t *info);

// The end of the session, at any time, which drops its connection. 0, or
// MON_E_THANDLE for a block with no session. Entry 76.
MON_ENTRY(http_close) int mon_http_close(unsigned *block);

#endif
