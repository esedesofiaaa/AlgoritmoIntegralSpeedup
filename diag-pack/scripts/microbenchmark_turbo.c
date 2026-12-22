#include <stdio.h>
#include <math.h>
#include <time.h>
static double ahora(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec/1e9;}
int main(void){double t0=ahora(),acc=0,h=1e-6;long long i;
for(i=0;i<400000000LL;i++){double x=i*h,s=sin(x);acc+=x*s*s;}
printf("%.3f\n",ahora()-t0);return acc>1e99?1:0;}
