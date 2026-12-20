#pragma once
#include <math.h>

// Butterworth high-pass, 12 dB/octave. State belongs to one input stream.
typedef struct { double b0, a1, a2, s1, s2, gain; } Filter;
static Filter highPass(double rate, double hz, double gainDB) {
    double k = tan(M_PI * hz / rate);
    double norm = 1 / (1 + M_SQRT2 * k + k*k);
    return (Filter){norm, 2*(k*k-1)*norm, (1-M_SQRT2*k+k*k)*norm,
                    0, 0, pow(10, gainDB/20)};
}
static float process(Filter *f, float x) {
    double y = f->b0*x + f->s1;
    f->s1 = -2*f->b0*x - f->a1*y + f->s2;
    f->s2 = f->b0*x - f->a2*y;
    return y * f->gain;
}
