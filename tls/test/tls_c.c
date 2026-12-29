// The test of TLS's entries from C (doc/TLS.md, stage 1): mon.h's
// declarations and mon_c.nasm's stubs, which turn C's pointers into the
// addresses of the windows, also those in the control blocks. It prints
// SHA-256 of "abc" (FIPS 180-4), the tag of RFC 8439 §2.8.2 and its open,
// X25519 of RFC 7748 §5.2, random_fill's result, and SHA-384 of "abc"
// (FIPS 180-4), each in hex, a byte at a time, as the standards print
// them, and ecdsa_verify of a valid signature of Wycheproof's
// ecdsa_secp256r1_sha256_test.json, test 1, and of it changed, and the
// client's entries on a handle that is not open, with the alerts written
// through C's pointers, then SHA-512 of "abc" (FIPS 180-4) and Ed25519's
// signature of RFC 8032 §7.1, test 2, and ssh_listen and ssh_hostkey with
// no card, which give MON_E_SSHKEY, and the others on the block that holds
// no session: ssh_state gives MON_TCP_FREE, and the rest MON_E_THANDLE.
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

static const unsigned char edseed[32] __attribute__((aligned(4))) = {
    0x4c, 0xcd, 0x08, 0x9b, 0x28, 0xff, 0x96, 0xda, 0x9d, 0xb6, 0xc3, 0x46,
    0xec, 0x11, 0x4e, 0x0f, 0x5b, 0x8a, 0x31, 0x9f, 0x35, 0xab, 0xa6, 0x24,
    0xda, 0x8c, 0xf6, 0xed, 0x4f, 0xb8, 0xa6, 0xfb};
static const unsigned char edpub[32] __attribute__((aligned(4))) = {
    0x3d, 0x40, 0x17, 0xc3, 0xe8, 0x43, 0x89, 0x5a, 0x92, 0xb7, 0x0a, 0xa7,
    0x4d, 0x1b, 0x7e, 0xbc, 0x9c, 0x98, 0x2c, 0xcf, 0x2e, 0xc4, 0x96, 0x8c,
    0xc0, 0xcd, 0x55, 0xf1, 0x2a, 0xf4, 0x66, 0x0c};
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

static const unsigned char eckey[65] __attribute__((aligned(4))) = {
    0x04, 0x04, 0xaa, 0xec, 0x73, 0x63, 0x57, 0x26, 0xf2, 0x13, 0xfb, 0x8a,
    0x9e, 0x64, 0xda, 0x3b, 0x86, 0x32, 0xe4, 0x14, 0x95, 0xa9, 0x44, 0xd0,
    0x04, 0x5b, 0x52, 0x2e, 0xba, 0x72, 0x40, 0xfa, 0xd5, 0x87, 0xd9, 0x31,
    0x57, 0x98, 0xaa, 0xa3, 0xa5, 0xba, 0x01, 0x77, 0x57, 0x87, 0xce, 0xd0,
    0x5e, 0xaa, 0xf7, 0xb4, 0xe0, 0x9f, 0xc8, 0x1d, 0x6d, 0x1a, 0xa5, 0x46,
    0xe8, 0x36, 0x5d, 0x52, 0x5d};
static unsigned char ecsig[71] __attribute__((aligned(4))) = {
    0x30, 0x45, 0x02, 0x21, 0x00, 0xb2, 0x92, 0xa6, 0x19, 0x33, 0x9f, 0x6e,
    0x56, 0x7a, 0x30, 0x5c, 0x95, 0x1c, 0x0d, 0xcb, 0xcc, 0x42, 0xd1, 0x6e,
    0x47, 0xf2, 0x19, 0xf9, 0xe9, 0x8e, 0x76, 0xe0, 0x9d, 0x87, 0x70, 0xb3,
    0x4a, 0x02, 0x20, 0x01, 0x77, 0xe6, 0x04, 0x92, 0xc5, 0xa8, 0x24, 0x2f,
    0x76, 0xf0, 0x7b, 0xfe, 0x36, 0x61, 0xbd, 0xe5, 0x9e, 0xc2, 0xa1, 0x7c,
    0xe5, 0xbd, 0x2d, 0xab, 0x2a, 0xbe, 0xbd, 0xf8, 0x9a, 0x62, 0xe2};
static const unsigned char echash[32] __attribute__((aligned(4))) = {
    0xe3, 0xb0, 0xc4, 0x42, 0x98, 0xfc, 0x1c, 0x14, 0x9a, 0xfb, 0xf4, 0xc8,
    0x99, 0x6f, 0xb9, 0x24, 0x27, 0xae, 0x41, 0xe4, 0x64, 0x9b, 0x93, 0x4c,
    0xa4, 0x95, 0x99, 0x1b, 0x78, 0x52, 0xb8, 0x55};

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
    static unsigned work[MON_EC_WORK];
    struct mon_ecdsa e = {MON_EC_P256, eckey, sizeof eckey, ecsig, sizeof ecsig,
                          echash, sizeof echash, work};
    printf("ecdsa %d\n", mon_ecdsa_verify(&e));
    ecsig[10] ^= 1;
    printf("ecdsa %d\n", mon_ecdsa_verify(&e));
    int alert = 12345;
    printf("tls_open %d", mon_tls_open(7, "example.com", &alert));
    printf(" alert %d\n", alert);
    printf("tls_open %d\n", mon_tls_open(7, "example.com", 0));
    alert = 12345;
    printf("tls_state %d", mon_tls_state(7, &alert));
    printf(" alert written %d\n", alert != 12345);
    printf("tls_send %d\n", mon_tls_send(7, "x", 1));
    printf("tls_recv %d\n", mon_tls_recv(7, out, 1));
    printf("tls_close %d\n", mon_tls_close(-1));
    static unsigned char out6[64] __attribute__((aligned(4)));
    mon_sha512_init(&ctx5);
    mon_sha384_add(&ctx5, &"xabc"[1], 3);
    mon_sha512_end(&ctx5, out6);
    hex("sha512", out6, 64);
    struct mon_ed25519 ed = {edseed, edpub, &"x\x72"[1], 1, out6};
    printf("ed25519 %d\n", mon_ed25519_sign(&ed));
    hex("sig", out6, 64);
    struct mon_ed25519_check ec = {edpub, &"x\x72"[1], 1, out6};
    printf("ed25519_verify %d\n", mon_ed25519_verify(&ec));
    ec.msg = "x";
    printf("ed25519_verify %d\n", mon_ed25519_verify(&ec));
    static unsigned block[MON_SSH_WORDS];
    static char name[66];
    printf("ssh_image %d\n", mon_ssh_image(0x4C400));
    printf("ssh_connect %d\n", mon_ssh_connect(0, block, name, 80 << 16 | 28));
    for (int i = 0; i < 65; i++)
        name[i] = 'a';
    printf("ssh_connect %d\n", mon_ssh_connect(0, block, name, 80 << 16 | 28));
    name[64] = 0;
    printf("ssh_connect %d\n", mon_ssh_connect(0, block, name, 80 << 16 | 28));
    printf("ssh_hostkey %d\n", mon_ssh_hostkey(block, out6));
    static mon_ssh_info_t who;
    printf("ssh_info %d", mon_ssh_info(block, &who));
    printf(" %s %d %d\n", who.user, who.cols, who.rows);
    printf("ssh_listen %d\n", mon_ssh_listen(0, block, 0));
    printf("ssh_listen %d\n", mon_ssh_listen(0, block, "/SSH/KEY"));
    printf("ssh_hostkey %d\n", mon_ssh_hostkey(block, out6));
    printf("ssh_state %d\n", mon_ssh_state(block));
    static mon_ssh_info_t info;
    printf("ssh_send %d\n", mon_ssh_send(block, "x", 1));
    printf("ssh_recv %d\n", mon_ssh_recv(block, out6, 1));
    printf("ssh_info %d of %d\n", mon_ssh_info(block, &info), (int)sizeof info);
    printf("ssh_close %d\n", mon_ssh_close(block, 0));
    return 0;
}
