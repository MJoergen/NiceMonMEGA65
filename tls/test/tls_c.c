// The test of TLS's entries from C (doc/TLS.md, stage 1): mon.h's
// declarations and mon_c.nasm's stubs, which turn C's pointers into the
// addresses of the windows, also those in the control blocks. It prints
// SHA-256 of "abc" (FIPS 180-4), the tag of RFC 8439 §2.8.2 and its open,
// X25519 of RFC 7748 §5.2, random_fill's result, and SHA-384 of "abc"
// (FIPS 180-4), each in hex, a byte at a time, as the standards print
// them.
#include <stdio.h>
#include <string.h>
#include "mon.h"

static void hex(const char *what, const unsigned char *p, unsigned n)
{
    printf("%s ", what);
    for (unsigned i = 0; i < n; i++)
        printf("%02x", p[i]);
    printf("\n");
}

static const unsigned char key[32] __attribute__((aligned(4))) = {
    0x80, 0x81, 0x82, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88, 0x89, 0x8a, 0x8b,
    0x8c, 0x8d, 0x8e, 0x8f, 0x90, 0x91, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97,
    0x98, 0x99, 0x9a, 0x9b, 0x9c, 0x9d, 0x9e, 0x9f};
static const unsigned char nonce[12] __attribute__((aligned(4))) = {
    0x07, 0, 0, 0, 0x40, 0x41, 0x42, 0x43, 0x44, 0x45, 0x46, 0x47};
static const unsigned char aad[12] __attribute__((aligned(4))) = {
    0x50, 0x51, 0x52, 0x53, 0xc0, 0xc1, 0xc2, 0xc3, 0xc4, 0xc5, 0xc6, 0xc7};
static const unsigned char scalar[32] __attribute__((aligned(4))) = {
    0xa5, 0x46, 0xe3, 0x6b, 0xf0, 0x52, 0x7c, 0x9d, 0x3b, 0x16, 0x15, 0x4b,
    0x82, 0x46, 0x5e, 0xdd, 0x62, 0x14, 0x4c, 0x0a, 0xc1, 0xfc, 0x5a, 0x18,
    0x50, 0x6a, 0x22, 0x44, 0xba, 0x44, 0x9a, 0xc4};
static const unsigned char point[32] __attribute__((aligned(4))) = {
    0xe6, 0xdb, 0x68, 0x67, 0x58, 0x30, 0x30, 0xdb, 0x35, 0x94, 0xc1, 0xa4,
    0x24, 0xb1, 0x5f, 0x7c, 0x72, 0x66, 0x24, 0xec, 0x26, 0xb3, 0x35, 0x3b,
    0x10, 0xa9, 0x03, 0xa6, 0xd0, 0xab, 0x1c, 0x4c};

int main(void)
{
    static mon_sha256_ctx ctx;
    static unsigned char out[32] __attribute__((aligned(4)));
    static char text[] __attribute__((aligned(4))) =
        "Ladies and Gentlemen of the class of '99: If I could offer you "
        "only one tip for the future, sunscreen would be it.";
    static unsigned char tag[16] __attribute__((aligned(4)));
    static unsigned words[4];
    struct mon_aead a = {key, nonce, aad, sizeof aad, text, strlen(text), tag};

    mon_sha256_init(&ctx);
    mon_sha256_add(&ctx, &"xabc"[1], 3);   // bytes at no multiple of 4
    mon_sha256_end(&ctx, out);
    hex("sha256", out, 32);
    printf("seal %d\n", mon_aead_seal(&a));
    hex("tag", tag, 16);
    hex("text", (unsigned char *)text, 8);
    printf("open %d\n", mon_aead_open(&a));
    printf("text %.8s\n", text);
    tag[0] ^= 1;
    mon_aead_seal(&a);
    tag[0] ^= 1;
    printf("open %d\n", mon_aead_open(&a));
    mon_x25519(out, scalar, point);
    hex("x25519", out, 32);
    printf("random %d\n", mon_random_fill(words, 4));
    static mon_sha384_ctx ctx5;
    static unsigned char out5[48] __attribute__((aligned(4)));
    mon_sha384_init(&ctx5);
    mon_sha384_add(&ctx5, &"xabc"[1], 3);
    mon_sha384_end(&ctx5, out5);
    hex("sha384", out5, 48);
    return 0;
}
