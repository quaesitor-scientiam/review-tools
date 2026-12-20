#include <stdint.h>
#include <stdio.h>

// The two sums of later_translated.v, for the C compiler.
static const char *answer(int b) {
	return b ? "true" : "false";
}

static int short_sum(volatile int32_t i, volatile uint32_t u) {
	return i < u + 1 + 1;
}

static int long_sum(volatile int32_t i, volatile uint32_t u) {
	return i < u + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1 + 1;
}

int main(void) {
	printf("short sum: %s\n", answer(short_sum(-1, 1)));
	printf("long sum: %s\n", answer(long_sum(-1, 1)));
	return 0;
}
