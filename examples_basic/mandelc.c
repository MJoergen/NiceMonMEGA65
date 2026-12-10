/*
 * MANDELC.BIN: the inner loop of mandelc.bas, the Mandelbrot set, in C,
 * which mandelc.bas loads above its HIMEM and calls with USR, as
 * sieve.bas calls sieve.bin.
 *
 * USR passes whole words only, so the program passes the point c scaled
 * by 2^28: USR(0xB000, CR * 2^28, CI * 2^28, MAXIT). The function
 * iterates z = z^2 + c from z = 0, and returns the number of iterations
 * after which |z|^2 > 4, or 0 when z stays within for MAXIT of them, as
 * lines 240 to 290 of mandelbrot.bas do in BASIC.
 *
 * clang compiles it to wasm, nicewasm translates that with --inline-fpu,
 * so that each operation on doubles is a few accesses of the FPU, and
 * niceasm assembles it behind mandelc_entry.nasm, whose JMP at 0xB000 is
 * the address that USR calls (Makefile).
 */
int mandel(int crfix, int cifix, int maxit)
{
    const double scale = 1.0 / (1 << 28);
    double cr = crfix * scale, ci = cifix * scale;
    double zr = 0.0, zi = 0.0, r2 = 0.0, i2 = 0.0;
    int n = 0;

    while (r2 + i2 <= 4.0) {
        if (n == maxit)
            return 0;
        zi = 2.0 * zr * zi + ci;
        zr = r2 - i2 + cr;
        r2 = zr * zr;
        i2 = zi * zi;
        n++;
    }
    return n;
}
