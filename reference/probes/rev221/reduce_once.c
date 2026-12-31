typedef unsigned int u32;
// The body of field_reduce_once as vlang commit f85b97948d has it: a mask made without a barrier.
u32 reduce_once(u32 a) { u32 q = 8380417u; u32 x = a - q; u32 mask = (u32)0 - ((~a & x) >> 31); return x + (mask & q); }
// Control that must show a conditional jump on every target: a loop.
u32 control_loop(u32 a) { u32 s = 0; for (u32 i = 0; i < a; i++) s += i ^ a; return s; }
// Control that must show none.
u32 control_flat(u32 a) { return a ^ 5u; }
