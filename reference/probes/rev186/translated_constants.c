/* The same expressions as translated_constants.v, as a C translation unit. */
#include <stdio.h>

#define TWO 2

static const char *text(int x) { return x ? "true" : "false"; }

int main(void) {
	volatile unsigned int u = 1;
	volatile long long l = 0;
	volatile unsigned char b = 255;
	printf("plain: %s\n", text(u > TWO));
	printf("negated: %s\n", text(u > -TWO));
	printf("shifted: %s\n", text(u > (-TWO >> 1)));
	printf("rune sum: %s\n", text(l < 'a' - 100));
	printf("narrow sum: %lld\n", (long long)(b + TWO));
	return 0;
}
