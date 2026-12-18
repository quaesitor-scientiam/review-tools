# rev 183 claims

`bounded_wait.vsh <checkout>` replaces the time limit of the wait in `os.exec` on Windows
(`C.WaitForSingleObject` in `vlib/os/os_windows.c.v`) with each bound in turn, runs
`exec_helpers_test.v` with the checkout's `vnew.exe`, and writes the file back. The recorded run
was on Windows 11 with tcc: the checkout is vlang/v `68dfe4ea07` with the uncommitted change of
branch `fix-flaky-execute-legacy-test`, whose helper sleeps before it exits. Output:
`output_windows.txt`. Controls: no bound (`C.INFINITE`) passes; a bound shorter than the sleep fails.

| Claim (where) | Stands | Output line |
|---|---|---|
| A wait limited to less than the sleep fails the test (rule, row, changelog) | yes | `wait=100 exit=1 ... Left value (len: 3): 259` |
| A wait limited to more than the sleep passes it (rule, row, changelog, panel) | yes | `wait=1000 exit=0 ... 1 passed, 1 total` |
| The test as written passes on correct code | yes | `wait=C.INFINITE exit=0 ... 1 passed, 1 total` |
| A parent that stalls for longer than the sleep passes with no wait (row) | by reading, not run: the child has exited and the exit code is there before the parent asks for it | none |
