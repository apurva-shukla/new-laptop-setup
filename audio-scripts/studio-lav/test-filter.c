#include <assert.h>
#include <stdio.h>
#include "filter.h"
int main(void) {
    double hz[] = {20, 40, 80, 200, 1000};
    for (int j=0;j<5;j++) {
        Filter f = highPass(48000,80,-3);
        double power=0;
        for(int i=0;i<96000;i++) {
            double y=process(&f, sin(2*M_PI*i*hz[j]/48000));
            if(i>=48000) power+=y*y;
        }
        double db=10*log10(power/24000);
        printf("%.0f Hz: %.2f dB\n",hz[j],db);
        assert(fabs(db+3+10*log10(1+pow(80/hz[j],4)))<.01);
    }
}
