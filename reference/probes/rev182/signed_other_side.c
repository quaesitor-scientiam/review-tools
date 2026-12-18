// The comparison of rev 182 in C: (uint32_t)1 + 1 > (int64_t)-1.
// trace: x + 1 is uint32_t 2; int64_t holds every uint32_t value, so 2 becomes int64_t and 2 > -1
// controls: y zero must print 1; wrap must print 0 (0xffffffff + 1 wraps to 0 in uint32_t)
#include <stdint.h>
#include <stdio.h>
__attribute__((noinline)) int f(uint32_t x, int64_t y) { return x + 1 > y; }
int main(void) {
	printf("y zero: %d\nwrap: %d\nclaim: %d\n", f(1, 0), f(0xffffffffu, 0), f(1, -1));
	return 0;
}
