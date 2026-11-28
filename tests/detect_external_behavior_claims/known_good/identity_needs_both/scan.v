module m

// Boehm's warning is the one a large block gives.
// Boehm warns here (gc.c:13398). The Boehm count goes up.
// The count is the total; Boehm warns at gc.c:13398.
// The Boehm limit is the 2 MiB block.
// The Boehm rule is the one here: blocks.
fn f() {}
