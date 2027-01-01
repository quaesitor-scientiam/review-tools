---
name: vreview
description: >
  The project's code-review process (renamed from code-review so the bundled
  skill of that name can never shadow it — the Skill tool resolved the old name
  to the bundled skill despite documented project-over-bundled precedence).
  Runs Phase 1 inline (no sub-agents, so session limits cannot kill it) and adds
  a full-file holistic angle, an H2/QUIC protocol-spec angle, and admission-gate +
  swallowed-write-error checks — the classes of findings Codex keeps catching
  that diff-only review misses. Detector scripts and the conformance matrices
  (H2, QUIC) remain at ${CLAUDE_PLUGIN_ROOT}/skills/code-review/ so every embedded path
  stays valid; run detectors all at once with
  `v run "${CLAUDE_PLUGIN_ROOT}"/detectors/run_detectors.v`.
  Usage: /vreview [PR#|branch|--fix|--comment] [low|medium|high|max]
  (--comment posts the findings on the PR through tools/pr_comments.vsh)
  [lite|standard|high-risk|regression]
disable-model-invocation: false
---

## Hard rules — read before anything else

These come from the user after skipped steps cost them heavy token spend (graphify
PR #149, 2026-11-01). They bind on every machine; they live here, not in local
memory, because memory does not sync.

1. **No artifacts, no pass.** A `/vreview` run counts as a pass only when its
   Artifacts block (per-file contract paragraphs, repeat-offender list, new
   type/function contracts, sibling parity table, test discrimination table,
   acceptance-regression table, and every other artifact this file requires) is written out in the response, with an
   explicit "none" / "N/A — reason" where one is empty. Never report "`/vreview`
   passed" or "clean" for a run that omitted any of it — not to the user, not in a
   commit message, not in a PR body. On PR #149, passes reported clean without the
   artifacts let five `/adversarial-review` rounds (~14M subagent tokens) find 35
   defects; 6 of them were already covered by rules here (the parity table alone
   would have compared `generated_enum_mod` with `resolve_qualified_callee`).
   **A filled-in artifact is not evidence by itself.** Every "pass", "matches" or
   "handled by" cell names what was run or read: the command and its result, or the
   `file:line` opened during this review. A cell that repeats what the author already
   believes is unverified; mark it so. A row holding several entries is several
   unverified rows. On vlang/v#31407 (rev 88) one row read "const untyped, typed, bool,
   enum, sizeof, expr ... pass", and another said "`A` still not listed, handled by pair
   logic" although that logic reads outputs only. Both hid a finding the maintainer
   then reported.
2. **Never skip a required step silently — ask first.** If any required step of this
   skill, of `/adversarial-review`, or of a standing rule (an artifact, a rerun,
   Phase R, a test) looks unnecessary or too costly, stop and ask the user before
   skipping it. Do not decide alone.
   **The text that counts is the file (rev 139).** A copy of this skill or of
   `/adversarial-review` that an earlier turn loaded can be older than the file, or cut short by
   a context summary. Before a pass or a round, read the file on disk, or diff the copy's latest
   rev against the page's subtitle. Missed on vlang/v#31848 (adversarial round 12, 2026-11-25): the
   round ran from a copy loaded before rev 137, so its findings schema had no `set_aside`.
3. **Review loop order.** `/vreview` → fix → rerun `/vreview` after EVERY fix round
   until a pass has no confirmed findings → only then `/adversarial-review` → fix →
   back to `/vreview`. Each adversarial round runs only on the user's explicit yes for
   that round, asked with its scope and rough cost (rev 116).
   Repeat until both are clean in the same round. The inline pass
   is far cheaper; every defect it catches is one the agent swarm need not.
   **Where the code approximates another tool, "clean" can't be reached, so the loop
   stops at a round with no blocking finding.** That covers a resolver, analyzer or
   indexer that picks one reading of what a compiler would do from less than it knows:
   some valid program always breaks the approximation. State the classification, and why,
   before the first adversarial round; ask the user when in doubt. It never covers code
   that rejects or accepts input, handles untrusted data, or touches protocol, crypto,
   concurrency or memory lifetime: those stay "until both are clean". Blocking means:
   a regression from base with a real occurrence; a wrong output on a real tree; or a false
   claim in a doc or comment. Every other confirmed finding is logged as a disclosed limit
   in the project's docs and doesn't trigger another round. Downgrading a regression takes
   a search: name the trees searched and the pattern used, or it stays blocking. A fix for
   a blocking finding still goes back through this loop. On graphify `resolve-remaining`
   (rev 91) four rounds confirmed 22, 13, 20 and 12 findings and ~20M subagent tokens, the
   last three commits changed no edge of the V tree, and one of round 4's 12 occurs in a real
   tree: the 164 false edges between two clones, which is what the review is for.
   **Keep a class ledger; a class found in two rounds in a row stops the patching (rev
   107).** After each round (inline or adversarial), give every confirmed finding a defect
   class (a race on state no lock covers, a planted object in a shared folder, a fix applied
   to part of its sites, a doc claim) and keep one row per round: the round, the class, the
   count. When one class has findings in two consecutive rounds, the next step is not a
   fix: ask the user whether a design change removes the class (a lock that covers the
   state, an allow-list of owners or shapes, a generated list), and name what it would cost.
   **Telling the user that a class came back is not that question (rev 174).** A sentence in a
   report ("this kind of defect came up twice") leaves the next patch to go ahead. The question
   names the design that removes the class, what it costs and what it replaces, and the fix waits
   for the answer. Missed on vlang branch `claude/fastc-block-locals` (2026-12-15): the end of a
   loop header was misjudged in two passes in a row, the report said so, and the fix added a
   clause; adversarial round 1 confirmed the class three times more.
   **The ledger is an artifact (rev 144):** every pass writes it in its Artifacts block, one row
   per round of the change so far, and a class in this row and the last is the question above,
   asked before the fix. Missed on vlang/v#31848 (adversarial round 13, 2026-11-26): false
   sentences, a reworded message whose twin kept the claim, and test gaps were each confirmed in
   round 12; the inline pass after it fixed them one by one, found a false test comment of its
   own and kept no ledger, and round 13 confirmed all three classes again.
   Angle K's model ledger is this rule's instance for code that imitates another tool; this
   one binds for every code, concurrency and untrusted folders included. Missed on
   vlang/v#31848 (adversarial rounds 3 to 5, 2026-11-11, 9, 9 and 11 confirmed): races on
   the unlocked folder listing were patched one window per round (a root moved aside, a
   folder replaced, a root created, a second wipe), and other accounts' objects one kind per
   round (lock files, entries, junk, siblings), while no rule asked for a wipe-wide lock.
   **Every confirmed adversarial finding teaches this skill, and a blind pass shows it (rev
   164).** When an adversarial round closes, each confirmed finding gets, besides its code fix,
   a change here that catches its class next time: a bullet under the angle the corpus row names,
   a sharper wording of the bullet that should have caught it, or a detector, with its corpus
   row. "An existing rule covers it" is a row and a sharper wording, never no change. Before the
   change's PR, a subagent that is told nothing of the findings runs `/vreview` from the changed
   skill (the worktree's `SKILL.md`, read from disk) on the commit the round reviewed, and its
   report is compared with the confirmed list, one row per finding: caught, with the passage of
   the report that names it, or missed. A finding reported in part (the defect named, with a
   run, and one of its contexts or causes not) is a row that says what was left out, and it
   counts as caught only on the user's decision; otherwise it is missed. On vlang branch
   `native-untyped-literal-width` the user counted three such rows as caught.
   A missed finding means the change does not catch it yet:
   rework it and run the blind pass again, and say in each report and in the PR which findings it
   still misses. A missed finding is never closed as taught. A finding that this rule sorts as a
   disclosed limit (code that approximates another tool) still gets its corpus row, and a
   `/vreview` change where one would have caught it. The PR body carries the table. Standing rule
   from the user (2026-12-05: "any findings found by adversarial reviews should be fixed in
   vreview", and "vreview teaching should confirm it can match the findings by adversarial
   reviews"), first applied to vlang branch
   `native-untyped-literal-width` (adversarial round 1, 8 confirmed in 3 classes; a blind pass with
   this rev's rules, by an agent told nothing of them, reported all 8, three of them in part; the
   PR has the rows).
4. **A row that can be run is run (rev 107).** When a required table says what the program
   does with an object, an account, a second copy of itself or a changed line, and the
   program can be started, the cell comes from a run, not from reading the code. The
   plugin's probe runner does the runs: `${CLAUDE_PLUGIN_ROOT}/probes/vprobe.v` (its header
   describes the spec file).
   - `matrix`: one run per place, kind of object and account, with the base build and with
     the head build. It fills Angle G12's shared-place table.
   - `race`: several copies of the command at once, or one copy with a timing window held
     open while another party acts in it. It fills the Angle F Matrix 3 read rows.
   - `mutate`: one run of the tests per one-line mutant. It fills Angle J's mutation log.
   - `trace`: one run of the tests over an instrumented copy. It fills Angle J's "tested
     through every caller" rows: which shapes of input reach a changed predicate through
     which caller, and in which tests.
   - `siblings` (rev 110): no run of the program, two versions of one file. It lists the
     sites of one situation and which of them lack a call that another site gained. It fills
     the "sibling sites" rows of Phase 0 step 7.

   Paste the probe's flagged rows into the artifact and name the command. Each flagged row
   then gets one of three dispositions, written beside it: a finding, a change the PR
   description and the docs already state, or a limit to disclose. A dropped line that no test
   notices ("the append is dropped") is never a limit (rev 205): a named test now catches it, or
   the line goes. `vprobe` accepts a `limit` row for one, so read the dispositions file for it.
   A comment or a plan that promises a later reader is no reader. "The docs state it"
   quotes the sentence, and the sentence has to cover that row's kind of place, object and
   account: one about folders several accounts share does not cover a private folder. A
   row where base removed or succeeded and head keeps or fails is a finding until such a
   quote exists. A cell filled by reasoning where a run was possible is marked unverified,
   and a statement about what base did is never taken from reading: build base and run it.
   A row no probe reaches (a platform this machine lacks, code no command starts) is still
   judged by reading and reported with that label: "not run" describes the evidence, it is
   never a disposition, and it never parks a finding the code supports. A window too narrow
   to hit by timing is not such a row: `race` holds it open (Angle F), so neither "not
   reproduced" nor "benign by reading" is available for it.
   Skipping the probes on a diff they apply to is a skipped step under hard rule 2: ask.
   Why: on vlang/v#31848 (2026-11-11) five blind `/vreview` runs under the rev 107 prose
   rules found 7 to 10 of the 11 round-5 findings, and the misses moved from run to run.
   Two runs filled the "root-owned leftovers in a private folder" cell with "base failed
   here too". `matrix` measured in under a minute that base removed them and head keeps
   them, that a wipe run as root keeps the whole tool cache, and that a file named
   `.toolcache.lock` crashes every wipe; `race` showed a copy failing in 8 of 20 rounds.
   A sixth blind run, with the probes, still found only 6 and partly 2: it filed the
   private-folder row under the docs' sentence about shared folders, parked a read row as
   "not run", and spent its ten mutants away from the name parser. Hence the quote rule
   above, the place labels and generated name shapes (Angle G12), and the generated
   mutants of named functions (Angle J).
   **The probe inputs grow with the round (rev 110).** A probe measures only the rows its spec
   holds, and a spec written for an earlier round holds none for what this round added. Before
   a probe run counts, add to the spec: a row for every behaviour sentence the round added to
   the docs, the help text or a decision the user took (the place, kind of object and setting
   that make the sentence apply); a row for every pair of such sentences that can hold at once;
   and every path an environment variable or an option names, as a `named` row of its own
   (Angle G12). Write in the artifact which rows were added this round, or "none" with the
   reason; `vprobe` prints a note when the spec is older than the head build. The lists that
   were written by hand are now taken from the diff: the mutation run takes its functions from
   `changed_from` (Angle J), and the sites of one situation come from `vprobe siblings`
   (Phase 0 step 7). An option offered to the user is new behaviour too: before asking, give
   each option its rows (what it follows, trusts or removes that base did not, and who else
   can create that object), and state them in the question. Missed on vlang/v#31848
   (adversarial round 7, 2026-11-14, 17 of 17 confirmed: 7 defects, 4 missing tests): the
   matrix spec was written on 2026-11-13 and not changed while round 6 added three behaviours;
   one added row, the path `VTOOLS_CACHE_DIR` names, shows two of the defects in under a
   minute. The option "wipe the folder the link leads to" was recommended to the user without
   its row for a link another account plants.
   **Scratch harnesses are not written in Python (rev 112).** A loop over mutants, probes or
   test files that `vprobe` does not cover is a V program or a `#!/bin/bash` script that wraps
   each run in `timeout -k 10 <secs>`. Python's `subprocess.run(..., timeout=...)` kills only
   the process it started; the compiler that process started keeps running. Say so in every
   brief to a subagent or side session that may write such a loop. Missed on branch
   `claude/fastc-leading-attr-flags` (2026-11-14): six `v3_full` compiles of one test input
   from that branch's review, which the branch tip builds at once, ran for 10 to 21 hours
   until the user killed them by hand. Two started after the review wrote its `gmut*.py`
   mutant loops; what started the other four was not found. Measured on macOS (2026-11-15):
   `/usr/bin/timeout` ends the whole process group, so `timeout sh -c './v test ...'` left
   nothing behind, while the same chain under Python left the grandchild running.
   **On Windows the limit ends the whole tree too.** `vprobe` runs every spec command there in
   a Job Object and ends it after 600 s (exit 124). A Windows harness that kills only the test
   program is not enough: `v test` runs a test again when it exits 1 with no output, which is how
   a killed test exits (`should_retry_execution`, `cmd/tools/testing/common_test.v`). Missed on
   graphify branch `body-type-refs` (2026-11-16): a `vprobe mutate` mutant that made a loop
   endless stalled the run for about 3 hours, and after `graphify_test.exe` was killed twice by
   hand, vprobe counted it as "KILLED (exit 1, no test named)". On Linux and macOS vprobe runs
   every spec command under `timeout -k 10 600`, mutate's and trace's `test` and `build`
   included; until 2026-11-17 those two ran with no limit there. The SIGTERM at the limit reaches
   the whole process group with GNU and with uutils coreutils; the SIGKILL 10 s later reaches the
   whole group only with GNU. Ubuntu 26.04's `/usr/bin/timeout` is uutils, and there
   `timeout -k 2 1 sh -c 'trap "" TERM; sh -c "sleep 9"'` exits 137 and leaves the `sleep`
   running (GNU's `gnutimeout` ends it). A test whose processes ignore SIGTERM can therefore still
   hang a vprobe run on that system: wrap such a test in a shorter GNU limit in the spec
   (`gnutimeout -k 10 580 v test ...`), which ends the whole group before vprobe's own limit.
   **An output diff is split by what each row lost, and every loss is a row (rev 154).** When a
   pass compares what base and head produce on a real input (a graph, generated code, a report),
   a count of the rows only in each and a sentence about what most of them are is no triage.
   Group the rows by kind of change, and list one by one every row where head gives less than
   base: a target that became none, a link that became "unknown" or "undeclared", a value that
   went missing. Each such row gets the run of base and head on its shape, as above. Missed on
   graphify gc-giant-blocks (adversarial round 1, 2026-12-01, blocking): rounds 4 and 5 diffed
   the vlang tree's graphs, 1230 edges only in base and 918 only in head, and wrote "nearly all
   are C calls moving to the nearest declaration". Exactly one of the 918 had become undeclared,
   a call V links through an import of an import, and it was the regression.
5. **A doubt you wrote down is a row to run, not a disclosure (rev 113).** Naming a weakness
   does not settle it. Before a pass is reported, go through everything you wrote in this
   session that says a case is untested, not covered, "not run", "a limit", "only costs X",
   or "cannot be told apart": the skipped-areas list, every limit disposition, and any
   self-review or caveat list in your own answers, earlier turns included. Each such sentence
   gets one of two things, written beside it: the command run in this pass and its result on
   base and on head, or a question put to the user. "No change" after a list of doubts that a
   command here could settle is a skipped step under hard rule 2.
   - **"Only costs X" is a claim about every cause.** A fallback, retry or default that fires
     on a failure fires on every cause of that failure. List the causes (not found, access
     denied, too long, a name the system reads differently) and run each: compare the object
     the fallback then acts on with the object the first attempt looked at. Cost is the
     answer only when they are the same object for every cause.
   - **A row whose two outcomes print the same thing measures nothing.** In a probe or
     fixture, every object says where it came from: a file name or content that differs per
     folder, per twin, per branch. If you find yourself noting that two results look alike
     and cannot be told apart, the fixture is wrong: change it before the row counts.
   - **A kill belongs to the test written for that line.** For each test added for a case,
     find the mutant of that case's branch in the mutation log and read the name of the test
     that killed it. A new test that is the killer of no mutant tests nothing; a branch whose
     mutants are all killed by a test of another case is a GAP, not coverage. A new rejection
     row counts only when the fix removed or one of its partial forms makes it fail, and the
     mutants of a fix include those partial forms (Angle J, "a fix's tests are run against its
     near misses", rev 173).
   - **Behaviour added during the loop restarts Phase 0 for it.** A fallback, retry or mode
     added in answer to a finding or to a question from the user is new code: it gets its own
     contract, its sibling rows, and the enumeration of Angle A's "one spelling" bullet or
     Angle K, before the next pass. When the request can be read as "check that X works" or
     as "make X work", ask which, and state what the second one adds.
   - **Doubts of earlier passes and of reviewing agents are rows too (rev 137).** The doubts of
     this rule are the branch's, not the session's or the round's. Before a pass is reported,
     read every notes, state and artifact file that an earlier pass on the branch left (a pass
     saved half way included) and what each adversarial round returned as set aside, and find
     what was dropped and the reason given for it. This search lists most of them:
     `grep -nEi "not a regression|limit|out of scope|stays (raw|as)|as on (base|master)|same on base|follow-up|moot|anyway|rare|set (it |that |this )?aside|(can.{1,3}t|cannot|could not|not) (easily )?(be )?(test|run|reproduc|check|verif)|unverified|(^|[.;] )low[.;]|only costs|by reading|harmless|benign" <files>`.
     The reason is a claim like any other: "not a regression" is settled by a run of base, "it
     fails there anyway" by a run of the thing said to fail, "can't be tested" by trying to force
     it. A dropped candidate whose reason was never run goes back on the list, whoever dropped it.
     **A reason that names what was not tried is the doubt itself (rev 187).**
     Each `set_aside` entry of an adversarial round has `untried_input`, the input the finder
     did not build. Every one that is not "none" is built and run on base and on head, and the
     result goes beside the entry, which is copied whole into the artifact.
     One too thin to build from ("rare", "edge case") goes to the user as an open doubt. For notes
     that have no such field, add
     `|(did|does|was) not (craft|try|build|run|test|measure|check|force)` and
     `|never (crafted|tried|tested|run|measured)` to the search above and run each line it lists.
     Missed on vlang/v branch `claude/quic-linear-key-share-check` (adversarial round 1,
     2026-12-19): a finder dropped a suspicion with "I did not craft keys", after a run with
     ordinary inputs, and the search did not list it; building the input settled it
     (`output_search_pattern.txt`). A blind pass given only that sentence built a different input.
     The artifact names the files read. Missed on vlang/v#31848 (maintainer review, 2026-11-25):
     the notes of a pass on 2026-11-15 said "any v_filelock_lock failure (ENOLCK too) reads as
     busy ... Builds on such a filesystem fail anyway. Not a regression; possible limit", which is
     the finding. Nobody ran it or asked: base removes the entry, a warm cache takes no lock and
     works, and a cold build does not fail but was still trying after 200 s. Round 11
     settled "every doubt from this round's answers" and did not open that file.
   - **A recorded limit expires when the code under it changes (rev 160).** A limit, an "out of
     scope" line, or a sentence that a shape "stays as on base", written in a brief, one of its
     amendments or a notes file, states what one shape did at the commit where it was run. A
     later commit that changes a function on that shape's path (the reader, a context it takes,
     a fallback it reaches) turns the sentence into a claim about a head nobody ran. Every pass
     reruns each such row on the current head, crossed with every context the branch added after
     the row was written (each new reader, each new source of a type or a value), and writes the
     output beside the sentence. A rerun whose output differs from the sentence is a finding,
     also when the sentence said "the same as base". The search above lists these sentences
     since rev 160 (`limit`, `out of scope`, `stays raw`, `as on base`, `follow-up`). Missed on
     vlang/v PR 33236 (maintainer review of `105158aea5`, 2026-12-05): amendments 1 and 2 of the
     brief recorded `is_other((.other))` as a limit that "stays raw in both modes (as on
     master)". Amendment 3 then gave if and match branches the target's type, and amendment 4
     made a call's `(` pick the parameter's type. Inside a branch, `conv((.yy))` now took the
     target's enum, `main__conv((Access__yy))`: valid C with the wrong member, where base emitted
     raw `.yy` and failed to compile. Every later pass reran the probes of its own amendment and
     none reran that limit.
   - **A limit is rerun with a value the change acts on (rev 178).** "The code misreads this
     input, the same on base and head" was shown for one value, and the change may treat another
     one differently. For each recorded limit, write the value the code reads for a spelling, not
     the value it stands for, and pick the spelling whose misread value enters the changed
     branch. Run it on base and head for each kind of operand the change touches. Where they
     differ, the limit has become a regression. Missed on vlang/v branch
     `asm-intel-ptr-shift-width` (adversarial round 3, 2026-12-16, from a doubt a finder had set
     aside): the change began to refuse a 32-bit shift by 32. The limit "octal counts are read as
     decimal" was rerun with `040`, read as 40, which neither build masks to 0. `032` means 26 and
     is read as 32: base accepted `shr dword ptr [rdi], 032` and head refused it.

   Why: on vlang branch `os-walk-windows-reuse-find-attrs` (adversarial round 1, 2026-11-20,
   12 of 12 confirmed, all unanimous) the inline passes had already written down most of what
   the agents then found. The author's own review lists said the retry "fires on any listing
   failure" and filed it under cost, that "drive-relative forms were not tested", and that
   "the retry path is not covered by the test here"; a probe with twin folders `twin` and
   `twin.` gave both the same file name, and its identical output was recorded as "same on
   both". Each list ended in "No change". Run afterwards from these same rules, the rows
   reproduced ten of the twelve findings in minutes; one of them is a walk that lists through
   a planted junction with no race, which base did not do.
6. **A pass reviews the branch, and a rule reaches back (rev 147).** Three rules bind every
   pass, whatever angles it marks N/A; two of them were written under Angle K and were skipped
   with it.
   - **A rerun reviews the whole branch, not the fix.** A pass after a fix round fills its
     tables for every commit of the branch against its base, not for the lines the fix changed.
   - **A rule added on the branch is run backwards.** When a round adds or changes a rule (in
     this skill, in a detector, or as a decision the user took), the next pass applies it to
     every hunk of the branch, the commits from before the rule included, and the artifact names
     the hunks it was checked on. A rule written for one case reaches every case it describes.
   - **A sibling is evidence of consistency, not of correctness.** A parity row that copies a
     sibling's way of doing a thing (a temp file and a rename, a lock, a retry) checks the
     sibling against the same rule as the new code; where the sibling fails it, both are rows.

   **Planted bugs that survive are kept in a file (rev 147).** Every planted bug that survives
   (hand mutant, generated mutant, or a "per-platform kill" that one platform's tests do not
   catch) gets a row in `$(git rev-parse --absolute-git-dir)/vreview_survivors.tsv`: the
   commit, the file and line, the change, which tests ran, and where it survived. A row leaves
   the file only for a test that now catches it (named, with the run) or a disposition the user
   accepted (quoted). Every pass reads the file first; the artifact gives the count of open
   rows, and a pass with an open row is not clean. A survivor filed with a reason ("covered by
   the gdb counts", "caught in WSL") stays open until the reason is run or accepted.

   Missed on graphify branch `gc-large-blocks` (adversarial round 3, 2026-11-28, 3 of 3
   confirmed): rev 145's "a line whose purpose is a bound is broken like any other", written on
   that branch from its own survivors (array sizes "covered by the gdb counts"), was applied to
   the commit that prompted it and never to those survivors, so the `cap:` lines still had no
   test. Rev 146's "the process stopping" rule was applied to the cache's own path, not to the
   temp file the fix added, copied from a sibling (`save_graph`) that leaked its temp file the
   same way. And two planted bugs that survived on Windows were filed as "caught in WSL".

## Plugin paths
This skill ships in the `review-tools` plugin (git repo, installed at user scope).
Every `${CLAUDE_PLUGIN_ROOT}` below is substituted by Claude Code with the plugin's
install directory, a Windows-style path with forward slashes on Windows. To run the
detectors under WSL from Windows, convert the root first:
`wsl -e bash -lc 'root=$(wslpath -u "<expanded root>"); cd /mnt/s/repo/<checkout> && v run "$root"/detectors/run_detectors.v <files>'`.
The commit gate (`${CLAUDE_PLUGIN_ROOT}/hooks/require_code_review.v`) and the HTML
reference (`${CLAUDE_PLUGIN_ROOT}/reference/code-review-reference.html`) live in the
same plugin; nothing is read from the target repo's `.claude/` directory any more.
All detectors are V programs in `${CLAUDE_PLUGIN_ROOT}/detectors/*.v`, run through the V
runner `${CLAUDE_PLUGIN_ROOT}/detectors/run_detectors.v`, so on Windows the whole loop runs
from PowerShell with no bash or WSL:
`S:\\repo\\vlang\\v.exe run "<expanded root>/detectors/run_detectors.v" <files>` from the
checkout being reviewed (it builds the detectors a run needs once, into `review-tools-bin` in
your own cache folder, `~/.cache` or `XDG_CACHE_HOME`, never the shared temp folder; rev 122).
They are built with `DETECT_V`, else `v` on `PATH`, else the checkout's own `./v`, so a review in
a worktree uses the installed compiler rather than the worktree's, and a build is reused only with
a compiler of the same content (rev 131). The compiler is read once, before the builds, so one
replaced during a run can leave a build under the old one's key.
On WSL/macOS `v run ...` works the same (the bash runner `run_detectors.sh` is gone since
2026-11-30). Past revisions:
`--at <rev> <file>`; detectors themselves never call git.

## Input
$ARGUMENTS (optional: PR number, branch name, --fix, --comment, effort level,
review mode). Review mode is auto-detected from the diff by default (see
Phase 0's Mode Selection) — pass one of `lite`/`standard`/`high-risk`/
`regression` explicitly only to override the auto-detected mode (e.g. a
reviewer wants High-risk rigor on a diff that wouldn't otherwise qualify).

---

## Phase 0 — Gather the diff and full file content

**The scope is the diff against the PR base, NOT the last commit or the upstream
branch.** The dominant cause of missed findings (PR #27413, four rounds running)
was reviewing only the last incremental hunk: when the branch tracks
`origin/<branch>` and you just pushed, `git diff @{upstream}...HEAD` is **empty**,
and a per-commit diff shows only the latest change — so the review never sees the
rest of the PR. Codex always reviews the full PR diff against base; you must too.

1. **Determine the base branch.** PR number passed → use `gh pr view <N> --json
   baseRefName`. No PR number → ask for the branch's own PR first: `gh pr view --json
   number,baseRefName` on the current branch (for a fork, `--repo <upstream>` and the
   `<fork-owner>:<branch>` head), and use its base. Only a branch with no PR falls back to
   `master` (the repo's default; confirm with `git remote show origin` only if `master` does
   not exist). Fetch the base first and use the remote branch (`<remote>/<base>`), never a
   local copy. Find the merge base: `git merge-base <remote>/<base> HEAD`.
   **A pull request from another repository is read, not run, unless the user allows it (rev
   190).** With a PR number, or a branch checked out from someone else's PR, read
   `gh pr view <N> --json isCrossRepository,headRepositoryOwner`.
   When it is `true`, the PR's branch lives in another repository than the one it targets, and
   its code is someone else's: build, run, test and probe none of it on this machine. That covers
   the integration build below, the tests, the probes and planted bugs, and any script or build
   file of the PR. Read its files (`gh pr diff`, `git show <head>:<file>`) and run the detectors
   with `--at`; they read the files and start no program of the PR. Ask the user once, naming the
   PR and the account its branch lives under, whether its code may run here; only a yes in chat
   for that PR allows it. Without one, each row that needs a run says "not run: a pull request
   from another repository, and its code was not allowed to run", and the pass is reported as a
   read-only review, never as clean.
   **The pass builds HEAD merged into the base's tip (rev 161).** In a scratch worktree of
   the fetched `<remote>/<base>`, merge HEAD (with any uncommitted diff applied) and build
   with the command the maintainer or CI uses (in vlang `make`, never `./v self` on the
   checkout). Write the command, the tip and the exit beside the Required checks artifact. A
   merge conflict, or a build that fails where the base alone builds, is a finding. Pass the
   detectors the same base (`run_detectors.v --base $(git merge-base <remote>/<base> HEAD)`),
   since the runner picks `master` first. Missed on vlang/v PR 31407 (maintainer review,
   comment 4814790748, 2026-12-05, P1): every pass ran without a PR number, so every base was
   `master`, and the branch had only ever merged `master`. The PR targets `dev`, which had
   renamed `Scope.lookup_owner(string)` to `lookup_owner_id(u32)`; the new call in
   `checker_asm_raw.v` broke the self-build on `dev` (`./v self` in the review; `make` on a
   merge with `dev` reproduces it) with `unknown method or field: Scope.lookup_owner`. The
   session's own answers had said the branch was 1,750 commits behind `master`, and nothing
   was run for it (hard rule 5).

2. **Get the diff at PR scope:**
   - PR number passed → `gh pr diff <N>`.
   - Otherwise → `git diff $(git merge-base <base> HEAD)...HEAD`. This is the
     entire branch's contribution, the same scope Codex reviews. Do **not** use
     `@{upstream}...HEAD` or `HEAD~1` — both under-scope a pushed branch.
   - Also fold in uncommitted work: `git diff HEAD`.

3. **Classify every `.v` file in that diff** as either NEW (added in this branch
   vs base: `git diff --diff-filter=A --name-only $(git merge-base <base> HEAD)...HEAD`)
   or MODIFIED.

### Select the review mode — before continuing to step 4

**The full process is expensive; not every diff needs the same amount of
it.** Pick exactly one mode from the file/context evidence above — state
which and why as part of the Phase 0 checklist. This is a classification
with evidence, same discipline as everything else in this skill: cite the
files/domains that put the diff in a mode, don't just assert a level of
effort. If `$ARGUMENTS` names a mode explicitly, it overrides
auto-detection — still state the evidence for what auto-detection would
have picked, so a downgrade from what the files imply is visible, not
silent.

- **Lite** — the diff touches ONLY docs (`.md`), test files (`_test.v`,
  `vlib/v/tests/`, `vlib/v/slow_tests/`), or local/non-shared code with no
  protocol, concurrency, security, or cross-file surface. Full-file reads
  and the Phase 0 artifacts stay required, but "N/A" is the expected answer
  for most of them (repeat-offender list, sibling parity table, Angle
  E/F/H matrices) — state N/A explicitly rather than skip the field.
  **Exception — a test that certifies a fix is never Lite.** A test-only diff
  that adds a regression test for a bug, or rests on a claim that the bug is
  "already fixed" (upstream, in an earlier commit, by another PR), takes the
  mode of the code under test. Read the fixed function in full, find every
  writer of the state the fix corrects (each branch that changes the counter,
  map, flag or collection the fix keeps consistent), and for each one either
  point at a test case that goes through it or state why it cannot reach the
  failure. The sibling parity table compares the fix's own sites with those
  writers, not the test harness with other harnesses. One reproduced shape
  does not establish "fixed". Missed on vlang/v#31797 (adversarial review
  round 1, 2026-11-03): a test-only diff pinned FastC's `m[x or { y }] = v`
  panic, fixed upstream by #31394's two `source_token_count` resets; `/vreview`
  ran Lite, never read `read_expression_with_prefix_mode_impl`, and passed
  while `.filter(...)` folds still panicked the same slice (`8 >= 6`) and
  other branches (`$d`, `${}`, `if` values) let the count fall behind and lose
  the target type.
- **Standard** (default) — everything else: ordinary production changes
  with no High-risk-domain surface. Run the full process as documented
  throughout this file, at full strength.
- **High-risk** — the diff touches ANY of: protocol code (H2/QUIC/HTTP),
  the parser/scanner/checker, a new or widened diagnostic, rejection or
  validation gate in any tool (Angle K applies in full), crypto/TLS, an
  `unsafe{}` block, concurrency primitives (locks, condvars,
  goroutines/threads, atomics), or manual resource-lifetime code (C interop,
  `.free()`/`.close()`/`.shutdown()` contracts). Even a small diff in these domains has a track record of
  hiding real findings — see the Bug Corpus.
- **Regression** — this review is running because an external reviewer
  (Codex or human) already found a miss in a prior pass on this exact
  code — i.e. this invocation is (or includes) Phase R. A confirmed miss
  raises the prior on siblings elsewhere in the same PR; treat the whole
  PR at High-risk rigor even if individual files wouldn't otherwise
  qualify.

**In High-risk and Regression modes, the re-entry table and the build-only branches table are
written first, before Phase 1 (rev 192).** They are the two tables a pass under time pressure
skipped: two blind passes on vlang branch `claude/project-thread-wxzyfa` (2026-12-22) left
them out and missed the two findings they exist for. A pass that runs short of time says which
rows it did not reach; it does not drop the table.

**High-risk and Regression both disable the Phase 1 per-angle candidate cap
(step "up to 6 candidates" becomes uncapped — surface every candidate an
angle finds) and require every applicable matrix/artifact
(sibling parity table, Angle E's conformance matrix rows, Angle F's three
concurrency matrices, Angle H's absence-search checklist) to be FULLY
populated, not liberally marked N/A.** In these two modes, "N/A" for an
angle that plausibly applies is itself a claim that needs justification —
state why the angle doesn't apply, don't default to N/A the way Lite mode
does. Standard and Lite keep the per-angle cap and normal N/A discretion.

4. **Read every file in the diff IN FULL — mandatory, no exceptions.**
   - For a NEW file, *every line is in scope*: the whole file is the PR's
     contribution. The bugs Codex keeps finding (content-length not validated, 1xx
     interim responses latched as final, PING ACK before preface) were never in any
     incremental hunk — they were in untouched parts of the new file.
   - Do **not** rationalize "the diff is small, targeted reads of the enclosing
     function are enough." That rationalization is the bug. If a file is NEW or the
     change touches protocol/concurrency logic, read it top to bottom before Phase 1.
   - Diff-only review is blind to pre-existing bugs that interact with the new code;
     full-file reading is the primary source of findings we otherwise miss.
   - **Artifact: per-file contract paragraph.** For every file read in full this
     step, write one paragraph stating its contract — the invariant(s) it exists
     to hold, its before/after state transitions, and what shared state it
     touches. This is the proof the read happened, not a summary of it: "I read
     it" with no paragraph is unverifiable and does not count as Phase 0. Carry
     every paragraph into the Output format's Artifacts block verbatim.

5. **Flag repeat-offender functions — diff-only review is INSUFFICIENT for
   them.** For every function touched by this diff, check whether it was ALSO
   modified in an earlier commit on this same branch: `git log --oneline
   <base>..HEAD -- <file>`, then check each prior commit's diff for the
   function name. A function on its second (or later) touch this branch is a
   repeat offender: it already absorbed one narrow, Phase-R-scoped fix for a
   SPECIFIC reported bug, and that kind of fix does not re-derive the
   function's complete contract — it only closes the one gap that was named.
   For every repeat-offender function, before running Angle A-I on it: write
   its complete contract in one paragraph, from scratch, as if seeing it for
   the first time, then check EVERY line of its CURRENT body (not just the
   newly-changed lines) against that paragraph. This is not optional and not
   covered by a normal diff scan. Concrete cost of skipping it: on
   vlang/v#27643, `evict_idle_h2_if_over_cap` was touched in round 2 (created)
   and round 3 (added a self-eviction guard) — both rounds' `/vreview` passes
   read the diff hunks and found nothing, and round 4's Codex still caught
   the function counting both connection pools in its cap check but only
   ever evicting from one of them, an inconsistency visible on a single
   fresh read of the whole function, never spotted because neither prior
   round re-derived its contract from scratch.
   **Artifact: repeat-offender list.** For every function flagged this step,
   record one row: `function — file:line — prior commits touching it (git log)
   — pass/fail against the from-scratch contract`. An empty list is a valid
   artifact ("no repeat offenders in this diff") — an OMITTED list is not;
   state it explicitly rather than leaving the reader to assume the check ran.

6. **New types/functions get the SAME from-scratch contract check as repeat
   offenders — being new is not a reason for LESS scrutiny.** The repeat-
   offender rule exists because a narrow, Phase-R-scoped fix doesn't re-derive
   a function's full contract — but the identical gap exists for code written
   fresh in this diff: an author's own assumptions about a brand-new type are
   exactly as untested as a revised one, and several bugs in this corpus were
   in code touched exactly once. For every NEW struct, method, or function
   this diff introduces, write its complete contract in one paragraph, from
   scratch, before running Angle A-I on it — do not skip this because "it's
   new, there's nothing to compare it against yet" (step 7 below is precisely
   the check that answers that objection). Missed on vlang/v#27643 round 5
   (pullrequestreview-4631763931): `H2PooledTransport.conn` stored a dialed
   TLS connection by value in a struct written fresh for this PR. The
   contract — "this field must let read()/write()/close() all operate on the
   SAME live connection object for the struct's whole lifetime" — takes one
   sentence to write and immediately raises the question of whether a value
   copy could violate it.
   **Artifact: new type/function contract list.** Same row format as the
   repeat-offender list above, one row per NEW struct/method/function this
   diff introduces. State "none" explicitly if the diff adds no new types or
   functions — do not simply omit the artifact.

7. **Find the closest existing sibling for every new type/function/branch and
   diff intent line-by-line.** Before considering new code finished, ask: does
   an existing, already-working piece of code in this file or a sibling file
   do the SAME class of thing (hold a pooled connection, coordinate a
   singleflight dial, wake a set of waiters, retry a stream error)? If so,
   compare the new code against it clause by clause — every case the sibling
   handles that the new code doesn't is a candidate. This is broader than the
   existing "sibling handler scan" below (which compares match arms within one
   dispatch function): it applies to a whole TYPE or CODE PATH having a
   working analog elsewhere, not just one branch of one match statement. Three
   of six findings on vlang/v#27643 round 5 (pullrequestreview-4631763931) had
   exactly this shape: `H1PooledConn.ssl` was already `&ssl.SSLConn` while the
   newly-written `H2PooledTransport.conn` was a bare value; the same
   function's own h2-success branch already woke singleflight waiters
   immediately while its h1-fallback branch delayed the wake; `h2_round_trip`'s
   own fast path already had an `h2_err_retryable_code` fallthrough retry that
   a new recheck path elsewhere in the same file lacked. In each case the fix
   was to copy a pattern already proven correct one function or one file away
   — a sibling-parity check would have caught all three before Codex did.
   **The parity diff's scope is the sibling's CALL PATH, not just its body.**
   A guard can live in the sibling's CALLER rather than the sibling itself —
   a capability gate, platform check, or admission guard that every path TO
   the sibling passes through is part of the sibling's effective contract,
   and new code that enters the mirrored logic at a different altitude must
   reproduce it. Missed on vlang/v#27712 (Codex P1, pullrequestreview-
   4729311285): `h2_dial_probe_vschannel` faithfully mirrored
   `vschannel_h2_do`'s connect sequence (its doc comment even says so), but
   the `C.vschannel_alpn_supported() != 0` gate — pre-8.1 SChannel can fail
   the whole handshake on an ALPN buffer — lives in `vschannel_ssl_do`, the
   sibling's caller, so a function-body parity diff never saw it; on pre-8.1
   Windows the pooled probe would have failed ordinary HTTPS outright instead
   of degrading to h1. When mirroring function X, grep X's callers and list
   every condition they check before calling X; each one is a parity
   candidate for the new path. Run the mechanical detector for this instance:
   `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_vschannel_pooled_alpn_gate.v
   vlib/net/http/vschannel_pooled_transport_windows.c.v` (exit 1 on
   `e0368d7a2d`, 0 after the gate).
   **The sibling can live in another LANGUAGE or LAYER.** When two layers
   each interpret the same wire field (a C fast-path framing decision and a
   V parser's decode decision), they must share ONE semantics — find the
   existing authoritative parser and mirror it exactly; a hand-rolled weaker
   approximation (substring, prefix, lenient parse) WILL disagree on some
   input, and the disagreement is the bug. Missed on vlang/v#27714 (Codex
   P2, pullrequestreview-4689847198): vschannel.c matched
   `Transfer-Encoding` by SUBSTRING (`xchunked` counted as chunked) while
   `net.http`'s `has_header_token` — acting on the same bytes later —
   matches whole comma-separated tokens; the C loop stopped at an accidental
   fake chunk terminator that V then (correctly) refused to decode, silently
   truncating the body. Same round, same file: a strict-parse-with-safe-
   fallback design ("unparseable → read until close") silently reverted to
   the PRE-FIX hang for the grammar-legal variant `Content-Length: 27 `
   (trailing OWS never trimmed) — when the fallback IS the old bug,
   normalize every legal variation before the strict check and Phase-R
   against variant inputs, not only canonical ones.
   **The sibling can be a build-flag-selected BACKEND of the same interface
   — a fix to ONE backend's security-relevant default does not audit the
   others.** This repo routinely ships 2-4 parallel implementations of one
   capability behind a build tag (`net.mbedtls` / `net.openssl` / SChannel
   for TLS; `_d_use_openssl.v` / `_notd_use_openssl.v` for crypto backends),
   each with its OWN copy of any security-relevant default. Fixing an
   insecure-default gap in ONE backend is not "done" until every OTHER
   backend selected by the SAME build flag has been read for the identical
   gap — grep the flag/interface name (`SSLListener`, `SSLConn`, the shared
   `FetchConfig`/`Request` fields every backend consumes) for its full list
   of implementations first, add one row per backend to the sibling table
   below, don't stop at the one file the original bug report named. Missed
   on vlang/v#28406 (external "Local AI"/Codex review, many rounds,
   2026-09-07): this PR's own headline fix was `net.mbedtls` silently
   accepting any certificate when `validate` defaulted to `false`
   (`MBEDTLS_SSL_VERIFY_OPTIONAL` never aborts the handshake on failure) —
   but `net.openssl`, a SIBLING TLS backend in the SAME PR's own diff,
   never called `SSL_VERIFY_PEER` or verified the requested hostname AT
   ALL, in either its default or explicit-`verify` path — a second,
   independent instance of the exact bug class this PR was written to fix,
   sitting in a file the sibling-search step should have reached but never
   did. A third backend (Windows SChannel) turned out to already validate
   correctly via the OS trust store but had no doc comment saying so,
   itself only found because this check was finally run backend-by-backend
   after the OpenSSL gap surfaced externally.
   **The sibling can also be every OTHER CONSUMER of a config field whose
   DEFAULT you just changed, not only files that mirror its logic.**
   Flipping a shared struct field's default (`validate bool = false` →
   `= true`) changes behavior for every code path that reads that field,
   including ones the diff never touches — grep the field name across the
   whole module tree, not just the primary path the change was written
   for. Same PR: failed HTTP CONNECT/SOCKS5 TLS setup left partial SSL
   state unfreed and the TCP socket open on error, in proxy code the CA-
   bundle/validate-default PR never edited directly but whose behavior the
   default change still altered (a validate:true default now fails more
   often on untrusted proxies, exercising an error path that was already
   leaky and simply hadn't been reached before).
   **The sibling can be the VERIFICATION step of the artifact it checks.**
   When a diff adds a gate that validates a freshly built artifact (a smoke
   test, a post-build self-check, an install precondition), the build command
   that produced the artifact is the sibling: every flag that chose the
   toolchain or configuration for the build (`-cc`, `-cflags`, a target
   triple) must reach the check too, or the check validates a different
   configuration than the one being installed and fails on exactly the
   machines where the explicit choice mattered. Missed on vlang/v#30278
   (medvednikov, pullrequestreview-5531629970): `makev.bat`'s new
   `:smoke_test_updated` compiled hello world with no `-cc` while every build
   of `v_up.exe` passed one, so a `-msvc --local` clone with no bundled TCC
   built a working MSVC compiler and then refused to install it, because the
   driver's implicit default (bundled TCC, then gcc) was absent. Fix: one
   variable (`updated_vflags`) set beside every build of the artifact and
   reused by the check. The mechanical check is the harness test
   `test_install_smoke_tests_with_the_toolchain_that_built_the_compiler` in
   `cmd/tools/makev_test.py` (fails on `531110823f` for all five install
   routes); add one parity row per gate, with the build line as its sibling.
   **The sibling can share a NAMESPACE with the new code, not only its logic.**
   When new code allocates a name, id, slot or key, compare the set it checks
   against every sibling that allocates from the same space, and list what each
   one has already taken by the time the new code runs. A sibling can have the
   same shape and still be a collision source; "follows the same pattern" does
   not answer "can both pick the same value". Missed on vlang/v#31799
   (medvednikov, pullrequestreview-5759552885, P2): the FastC function rename
   mirrored the constant collision pass and was compared with it, but only for
   shape. The constant pass had already allocated `__vf_function_<name>`, so the
   rename reused it and the generated C had conflicting types. Add one row per
   allocator in that space, stating which names the new code's check can see.
   **A helper called for a new purpose gets its own row.** Reusing a function on new
   input (outputs to inputs, one section to another, a rename that widens its role) is
   new code even when no line of the helper changed. Its old callers may have handled
   part of the input beside it, so list every input form the new purpose admits and
   name what handles each. Then grep the fixtures for those forms: a fixture that
   expects the old result for a form the new rule now covers is a question to answer,
   not a settled result. Missed on vlang/v#31407 (medvednikov, comment 6686391495): the
   fixed-input exemption reused the fixed-output helper, which leaves `A` to the pair
   logic, and that logic reads outputs only. So a `u128` input bound through `"A"` got
   an impossible suggestion to clobber `rax`, while
   `asm_raw_clobber_pair_undeclared.vv:54` already showed an `"A"` input being reported.
   **Attribute placement is a parity axis.** For every element kind a parser decides (named
   field, embedded field, section switch, comptime block), emit one row for each attribute
   position the spelling allows (leading before the name, trailing after the type, after the
   default) and state, for each flag the attribute can carry (`skip`, `required`), where the
   flag is recorded and what refuses it. A position with no row is a gap, not an omission.
   **Two checks in one diff read the same input the same way.** When a diff holds two checks
   over one input (a width check and a clobber check over one template), each normalisation one
   applies is a parity row for the other: case folding, prefix stripping, quote stripping,
   suffix handling, operand forms. A step one check has and the other lacks is a candidate, even
   when the lacking check predates the PR. Missed on vlang/v#31407 (adversarial round 6,
   2026-11-08): the clobber check lowercased mnemonics and stripped `lock`, the width check did
   neither, so `MOVL %[x64], %%eax` passed silently.

   **A check added at one site is a row for every site of the same situation: run `vprobe
   siblings` (rev 110, hard rule 4).** When the diff adds a check, a call or a use of a flag at
   one place that handles a situation (a path that is no folder, a failed open, two paths
   compared), every other place that handles the situation needs the same decision. The sites
   are found by the probe, not recalled: give it `source`, `changed_from` (the file at the last
   reviewed revision, the merge base on a first review) and `markers`, the raw text of the
   condition (`os.is_link(`, the error code, the comparison helper). Without markers it takes
   every local function that several functions call and one of them newly calls. For every
   local function called near one site that its function did not call at the base, it prints
   the sites that do not reach it. Paste the rows. Each "NOT in" gets "not needed there,
   because ..." with the `file:line` read, or it is a finding. The probe compares calls, so two
   things stay with the reader: a call reached through a helper that does less than the direct
   call, and a flag one exit path ignores. For each function that receives a flag (`recreate`,
   `dry_run`), name every exit path and where the flag is honoured on it. Missed on
   vlang/v#31848 (adversarial round 7, 2026-11-14, 4 findings): round 6 added "a
   `VTOOLS_CACHE_DIR` link stays" at two of the three places that find a link; two new
   comparisons skipped the respelling that `roots_below` applies on Windows; the build-folder
   test compared locations where its twin compared real paths too; and one branch of
   `wipe_folder_around_tool_roots` dropped `recreate`. The probe's rows for that diff hold the
   first two.
   **One situation, several calls: group the markers (rev 113).** Sites of one situation do
   not always share a text. A walk's root is looked at with `is_dir(`, an entry below it with
   `kind_of_existing_path(`, and a probe run with either marker alone finds one site and
   compares nothing. Write the alternatives as one marker, `a<or>b`
   (`is_dir(<or>kind_of_existing_path(`), and list in the artifact which calls you grouped
   and why they are the same look. When a marker reports "one site only", that is a prompt
   to ask what else takes the same look under another name, not a clean row. Missed on vlang
   branch `os-walk-windows-reuse-find-attrs` (adversarial round 1, 2026-11-20): the retry
   under the `\\?\` spelling was added where an entry is looked at and where it is listed,
   and not where the root is looked at, so a folder that the walk listed from its parent
   gave nothing when it was the root. The probe printed 0 rows for it until the two looks
   were one marker.

   **A fix that holds "in every function" lists every producer of a function body (rev
   198).** When a diff hangs state or a step on the start or end of a function body (a
   declaration at entry, a cleanup at return, a scope that a nested function must not share),
   the sites are not the functions you wrote tests for. They are every place in the tool that
   produces a body, and that list comes from the code: the callers of the function that builds
   or lowers a body, and every place that lowers statements with no function around them.
   Name the second kind in the artifact: top-level statements of a script or a file with no
   `fn main` (the implicit main), constant and global initializers, struct field defaults,
   `init` and test functions, function literals and generic instances. Each gets a row with
   the line that gives it the new step, or a run (base and head) that shows it needs none.
   Missed on vlang/v#35369 (adversarial round 1, 2026-12-24, 3 of 3 refuters): the default of
   a missing key was moved to function entry for functions, function literals and
   initializers, and top-level statements still lowered it the old way: two missing keys written
   11 and 22 read back as `22 140721681827680` under `-prod`, and ASan reported
   stack-use-after-scope.
   The pass's parity table compared the producers it knew; none listed the statements outside
   any function.
   **A producer that runs more than once for one body is a row per run (rev 198).** Where the
   tool lowers one body in parts (top-level statements cut into chunks by a directive or a
   declaration between them, a body lowered once per comptime branch), the fixture holds two
   parts, and a value taken in the first is used in the second. Missed on vlang/v#35369
   (adversarial round 2, 2026-12-24): the script fixture was one chunk, and a version that gave
   only the first chunk its declarations passed it; with an `#include` between two statements, that
   version read `11 140734780096768` under `-prod`, and ASan reported stack-use-after-scope.

   **A step that records something for a later pass names every declaration the later pass reads
   (rev 212).** The list above also holds for a table that one step fills and another reads (a
   summary per callee, an index, a set of names), and most of all when the diff narrows what the
   step fills. The rows are the places the reader can ask from: every kind of declaration that
   can hold the construct (functions, constant, global and struct field initializers, top-level
   statements, function literals, generic methods). For each, a program with the construct there
   and nowhere else, and the same item also used elsewhere in the old, wider way. Log each
   request and whether the table held it, on base and on head. A row base held and head misses is
   a finding, also when base held it by luck and when the generated code comes out the same: the
   fallback then reads something the step existed to avoid. "No request came from there" is an
   answer only from the log, never from reading the callers, and only for a program in which base
   answers a request from that place. The same rows are run again on the fix: a fix that adds the
   kinds of declaration somebody named is the same defect with a shorter list. Prefer a search of
   everything outside functions, and test it with a declaration the parser stores elsewhere.
   Missed on vlang/v branch `claude/project-thread-n0j3sd` (adversarial round 1, 2026-12-27, set
   aside by a finder, then run): a stage that summarizes callees was narrowed from every callee of
   a function to the callees in the arguments of its `.map()` calls. It opened functions only.
   A callee in a `.map()` of a constant, a global or a struct field default had been recorded
   through another function's ordinary call, and no longer was. The pass logged requests over
   functions alone and wrote that no request leaves the argument. The fix then added the three
   declarations and not top-level statements, for which a program that makes no request had been
   run. A blind pass with this rule found a script that reads freed memory on it.

   **A lowering that moves a read out of its expression changes when it runs (rev 198).** When
   a diff turns part of an expression into a statement placed before it (a pending statement, a
   prelude, a temporary declared first), the moved part now runs before every operand to its
   left. List each read the diff moves (a lookup, a load through a pointer, a call), and for each
   run a program whose left operand changes what that read sees: it inserts the key, grows or
   reallocates the container, or frees the object. Compare with the base lowering of the same
   expression and with the plain form the docs describe (`m[k]` beside `&m[k]`), on every C
   compiler CI uses, since C leaves the order of `+` operands open and a test compares with the
   plain form, not a fixed number. Missed on vlang/v#35369 (adversarial round 2, 2026-12-24, 3 of
   3 refuters): the fix made the address of a map entry a `map__get_check` statement before the
   expression. `set(mut m) + *(&m['k'])`, where `set` stores 100, read the stale default, 0, and
   with a present key a left operand that grew the map left the pointer on the old storage, which
   also read 0, under `-prod` and ASan alike; base, whose `map__get` stayed in the expression, read
   100 both times.

   **Artifact: sibling parity table.** One row per new type/function/branch
   checked against a sibling, six columns:

   | new path | sibling | sibling caller guards | matched behavior | intentional divergence | unresolved divergence |

   - **new path** — the new code, `file:line`.
   - **sibling** — the existing analog it was compared against, `file:line`;
     if none exists anywhere in the codebase, say so here explicitly rather
     than skipping the row.
   - **sibling caller guards** — every condition the sibling's CALLERS check
     before invoking it (a capability gate, platform check, admission
     guard), not just the sibling's own body. This is the column that
     closes the rev-18 gap: `h2_dial_probe_vschannel` mirrored
     `vschannel_h2_do`'s body faithfully but missed the ALPN gate living in
     the sibling's CALLER (`vschannel_ssl_do`) — a body-only parity check
     has no column that would have caught it; this one does.
     **A sibling's guard can also live DOWNSTREAM, in the stage that reads its
     output, so list those here too.** If new code decides at an earlier stage
     than the sibling does, name each fact the sibling only knows later, and
     keep the decision for that stage. Missed on graphify#161 (5 findings): the
     `xs.map(<selector>)` recipe returned at extraction, while its siblings
     `mapit:` and `mapto:` are steps `follow_steps` applies after checking the
     receiver is an array. A program's own `Stream.map` was typed as an array,
     and `[]T` lost array-ness. The parity row read "`kids.len == 2`, composes
     steps": it compared what the paths produce, not what the new one drops.
   - **matched behavior** — what the new code correctly mirrors. This is
     positive evidence the comparison actually happened, not just a
     negative-findings list. **Two functions that must give the same answer for
     one input are run over the same inputs (rev 137)** (a path two programs
     resolve, a key two programs compute), and the cell names that run. For a
     path that a setting holds: the forms of Angle A's path list, each from a
     current folder that is plain and from one that is a link, and each with a
     `..` in it.
   - **intentional divergence** — a difference from the sibling that is
     deliberate and justified; state the reason inline (e.g. "sibling
     pools the connection, this path is one-shot by design"). **The reason is a
     claim (rev 137):** name the run that shows it, and show "that cannot be
     done here" by trying it. A caller left on the old function is such a row,
     and its reason is run for every input that reaches it (Angle C, rev 175).
     Missed on vlang/v#31848 (maintainer review,
     2026-11-25): the row for `caller_path` said "both take Windows' reading"
     and gave `os.real_path` as a divergence because there is "no C helper in a
     tool". From a junction, `S:..\cache` is `project\cache` for Windows and the
     wipe, and `elsewhere\cache` for `v up`; and a single-file program builds and
     runs with `C.GetFullPathName`.
   - **unresolved divergence** — a difference with no stated justification.
     This is the actual finding column: every row with a non-empty entry
     here is a Phase 1 candidate, triaged in Phase 2 like anything else.

   **A guard one side has and the other lacks is an unresolved row (rev 202).** "Same rule" is
   not written over two functions that derive the same thing when one handles an input apart (a
   fallback for a dotless name, an empty list, a nil) and the other does not: build that input
   and run both. Missed on vlang branch `arm64-sum-match-array-len` (adversarial round 1,
   2026-12-23).
   **The sibling is also the other shape of the input (rev 202).** When the diff gives one shape
   of an input a behaviour, cross the element kinds (a struct, an alias of one, an array) with the
   positions (the value itself, an element, a field), and run each against the reference. A cell
   that lacks the behaviour is reported, also when base lacks it too: say which, do not drop it.
   Missed on the same branch.
   **The cells are written as a table, and a cell that differs is its own finding (rev 204).** The
   Output block "Shapes table" has one row per element kind and position, filled from runs. A row
   where head lacks the behaviour is listed as a finding of this rule, by that behaviour's name,
   also when another finding's cause explains it, when its fix would mend it, or when the row
   predates the change. The cause goes in its own column; it never replaces the row. Missed by a
   blind pass on the same branch.

   State "none" in matched behavior / intentional divergence / unresolved
   divergence individually where genuinely empty — do not omit a column.

8. **Declare what this review does NOT cover.** Effort-level constraints,
   files excluded from the full-file read, angles skipped, matrix sections
   not walked, detectors not run — every deliberate exclusion must be named,
   not left for a reader to infer from absence. **Artifact: negative
   evidence / skipped areas.** A silent gap reads as "checked and clean"; a
   stated gap reads as "not checked" — these are different claims, and only
   one of them is true when a step was skipped.

**Every hunk has its sentence (rev 145).** List the hunks of the diff (`git diff -U0 <base>`
gives one `@@` line each) and beside each the sentence of the commit message, the PR body or the
approved brief that it serves. A hunk with no such sentence is a finding until the author names
its purpose: an edit applied twice by a replace that matched more than one place lands where no
one reads it. In a large test file, a hunk outside the new tests is the usual place. Missed on
graphify `a7b43ac` (adversarial round of 2026-11-27): adding `import strings` to the test file's
header also added it to an unrelated test's fixture, whose `import x.json2` line was the same;
the pass read the new tests and not the other hunks of that file.

### Phase 0 checklist — produce this before starting Phase 1

**STOP. Do not start Phase 1 until every line below has a real answer.** A
line left blank — instead of filled in, or explicitly marked "N/A"/"none" —
means Phase 0 is not finished. This is the first, local place these
artifacts get written down; producing them here, right after doing the work,
is what makes them reliable — reconstructing the same list from memory at
the end of the review (Output format's Artifacts block) is exactly the
recall-driven failure mode this skill has repeatedly found unreliable.

```
- [ ] Base branch: <name> (gh pr view / git remote show)
- [ ] Diff scope command: <command actually run>
- [ ] Files classified: <N NEW, M MODIFIED>
- [ ] Hunk inventory (rev 145): <one row per `@@` hunk: file, line, the commit message / PR / brief sentence it serves; a hunk with none is a finding>
- [ ] Rules run backwards (hard rule 6, rev 147): <each rule the branch's rounds added or changed: the hunks of every commit of the branch it was checked on, and the result> (or "no rule added on this branch")
- [ ] Survivors file (hard rule 6, rev 147): <path, rows read, open rows with their reason; rows closed this pass with the test that now catches each> (or "no survivor on this branch", with the file's path)
- [ ] Review mode: <Lite/Standard/High-risk/Regression — files/domains that justify it>
- [ ] Full-file read: <files read in full, or "none required">
- [ ] Per-file contract paragraphs: <count> (or "N/A — no file required a full read")
- [ ] Repeat-offender list: <n rows> (or "none")
- [ ] New type/function contract list: <n rows> (or "none")
- [ ] Sibling parity table (new path / sibling / sibling caller guards / matched behavior / intentional divergence / unresolved divergence): <n rows> (or "no new code requiring a sibling check")
- [ ] Class ledger (hard rule 3, rev 107): <one row per round and defect class with its confirmed count; a class in two consecutive rounds means ask the design question before fixing> (or "first round, no confirmed findings yet")
- [ ] Shared-place table (Angle G12, rev 107): <place kind x object kind cells, head vs base> (or "the diff acts on no folder other accounts may write")
- [ ] Ways out / Kinds / Panics (Angle J, rev 172): <per scope end the change acts on, a row per
  way out; per new typed temporary, a row per kind and per context-typed value; per panic branch,
  a row; each names its test, or GAP (a probe that works is GAP, and GAP is a missing-test
  finding); for kinds the three lines of rev 181: sent by a test, sent by a probe only (= finding),
  wrong-type mutant> (or "no scope end acted on, no typed temporary, no made-up value and no panic
  added")
- [ ] Probe runs (hard rule 4, rev 107): <`vprobe` matrix / race / mutate: command, exit code, flagged rows, each row's disposition> (or "N/A — the diff has nothing a command can run", or "not run — reason, and the user's answer")
- [ ] Probe inputs added this round (hard rule 4, rev 110): <per spec: the rows added for this round's new sentences, decisions and pairs of them; every setting's own path as a `named` row; the setting relations and process states run> (or "none — reason")
- [ ] Sibling sites (Phase 0 step 7, rev 110): <`vprobe siblings` command, markers, each "NOT in" row with its answer; per function that takes a flag, each exit path and where the flag is honoured> (or "N/A — the diff adds no check at a site of a shared situation")
- [ ] Written doubts (hard rule 5, rev 113, rev 137): <each sentence of yours in this session, of an earlier pass on this branch or set aside by a reviewing agent that calls a case untested, a limit, "only costs X", "not run" or not worth following: the command run for it and its result on base and head, or the question asked; the notes and artifact files of earlier passes that were read> (or "none written"; or "first pass on the branch")
- [ ] Model ledger (Angle K): <one row per function that models another tool: rounds with confirmed findings, added/removed clauses; two in a row means ask the allow-list question before fixing> (or "no model of another tool in this diff")
- [ ] Accepted-vocabulary inventory (Angle K): <n entries, from which old-code lists; since rev 152 also every kind of input that writes a line the diff moves, reorders, rewrites or drops, with its base and head build> (or "no new or widened rejection, and no generated output moved, in this diff")
- [ ] Changed declared types (Angle K, rev 191): <one row per public name whose type changed and
  per context: what base and head printed or refused> (or "no public declared type changed")
- [ ] Reference-grammar trace (Angle K, rev 101): <reference function and its full line range, one row per consuming branch with adjacency and nesting probe results, plus the caller's line range and a leftover row per token class (rev 104)> (or "no model of another tool's grammar in this diff")
- [ ] Token readers (Angle A, rev 174): <the lexer's added tokens with the file:line of each place
  that makes one; per changed line that counts, compares or looks ahead over tokens, or carries a
  pending value past a branch that reads tokens itself: the programs run, with base, head and
  reference results; per test row written for one token or list member, what the code met there>
  (or "no changed line reads tokens")
- [ ] Comment ledger (Angle I, rev 101): <one row per line `detect_external_behavior_claims` lists,
  one per comment sentence the diff adds or edits about the project's own code, quoted (rev 181),
  one per line `detect_cited_sections` lists, with the words copied from that section (rev 185),
  plus one per citation it did not list, added by hand (rev 210),
  and each RFC the commit names run with `--rfc` on each changed file, with `--prose` on the
  commit message and PR body, one row per `FLAG:` or `not checked:` line with what was done
  about it or the reason it needs nothing (rev 210),
  and one per comment line a rerun's fix adds; sentences in the diff: <n>, rows: <n>>
  (or "the diff adds or edits no comment")
  Since rev 197 also one row per sentence of the commit message and PR body about cause, coverage
  or a count; such sentences: <n>, rows: <n>. No comment in the diff does not empty this.
- [ ] Mutation log (Angle J): <one row per added `||`, `&&`, `if` guard, early return, carried-state boundary (unchanged lines included), input advance, and member of an added `in [...]` list, from the generated inventory (rev 104): mutation command, test that fails, result> (or "none — no added conditions"). The command is `vprobe mutate` with `changed_from` per changed `.v` file, its changed constants included; a hand list goes in the spec beside it (rev 148)
      Since rev 185 also one row per changed line for the likely wrong value of the same type, and
      one per limit for each neighbour `vprobe` plants or leaves to the hand
- [ ] Chosen values (Angle J, rev 185): <per place that picks one entry (a ranked `if` chain too):
      each list it is drawn from,
      that list's first entry planted, the test that fails> (or "no changed line picks one entry out
      of several")
- [ ] Loops in parts (Angle J, rev 216): <per loop over partial reads or writes that holds a
      changed line or calls a changed function, even when no line of the loop changed: each of
      the four hand mutants, the test that fails or SURVIVED> (or "the diff reaches no such loop")
- [ ] New results (Angle C, rev 216): <per result a changed call can now return: each caller
      branch that handles it, each limit of that branch run on base and head, a descriptor past
      FD_SETSIZE included> (or "no call returns anything new")
- [ ] Pinned numbers (Angle J, rev 210): <one row per constant, enum member or wire number the diff
      adds or changes: the number and the section and words of the specification that give it, the
      test line that writes that literal, the planted change of the value, the test that fails>
      (or "the diff adds no such value"). `vprobe mutate` does not change enum values: plant by hand
- [ ] Order claims (Angle J, rev 210): <one row per claim that a check runs before another, in the
      brief, the commit message, a comment or a test name: the whole input that holds every fault,
      the planted order, the test that fails and the words of its failure message>
      (or "no order claim")
- [ ] Order pairs (Angle D, rev 210): <one row per pair of checks that can both fire, a check in
      another function of the same path included: the input that carries both triggers, the code or
      alert on base and on head, whether the commit message lists the pair> (or "no check moves")
- [ ] Error exits (Angle J, rev 210): <the search over the new lines for `!`, `return error` and
      `or {` with its count, then one row per exit: the test line that reads its code, the planted
      other code, the test that fails> (or "the diff adds no error exit")
- [ ] Value classes (Angle J, rev 210): <per guard on a field of a message, header or record: the
      first, a middle and the last value of the field with the row that runs each, the mutant that
      narrows the guard to the sample, the test that fails> (or "no changed guard on a field")
- [ ] Lookups by id (Angle J, rev 210): <one row per lookup of the code under review that finds a
      thing by a number, a name or a key (a section, a header, a map key): the two ids where one
      is only the start of the other, the test line that runs the pair, the planted mutant that
      makes the equality a prefix or a contains test, the test that fails> (or "no lookup by id")
- [ ] Equivalent mutants (Angle J, rev 210): <one row per survivor filed as equivalent, in the
      survivors file or in the report: the input built to tell it from the original (for a set of
      characters or words, one input per member), the output of the original and of the mutant on
      it, from a run, or the run that shows no input can tell them apart> (or "no survivor filed
      as equivalent")
- [ ] Check order swaps (Angle J, rev 217, rev 220): <one row per ordered pair of checks, in each
      function the diff changes, that give different errors and can both fail on one message, also
      when they read different fields (a new check is paired with every check of its function): the
      swap planted, the test that fails and its message>
      (or "no changed function has two such checks"). A pair not reached is named as not reached,
      never left out
- [ ] Plain-error exits (Angle J, rev 217): <one row per exit that stays a plain error, old ones
      too: the specific code planted on that exit, the test that fails on the code> (or "the diff
      touches no such exit"). Rows not reached are named
- [ ] Search bounds (Angle J, rev 217): <per membership or search over a list: the list positions
      the tests put the target at, and a prefix-bounded mutant for each bound 1, 2, 4 and 8 with
      the test that fails> (or "no search over a list"). Bounds not reached are named
- [ ] Helper stage rows (Angle J, rev 217): <one row per test helper in the diff that runs several
      stages: what it returns when an earlier stage fails, the plant that makes stage one fail in
      each row, the test that fails> (or "no multi-stage test helper"). Helpers not read are named
- [ ] Walks (Angle J, rev 212): <per loop of a tree walk the diff adds or changes, a row per node
      kind that can stand between its start and an item: an ordinary call around it, an argument of
      another call, a literal's body, the same kind nested, a chain's receiver, a repeated key: the
      named item behind it in the fixture, the plant that stops there, the test that failed, or
      SURVIVED> (or "the diff changes no tree walk")
- [ ] Exits and secrets (Angle G, rev 213): <one row per exit of each function that holds a secret x
      memory mode: the secrets alive there, what wipes each, the run that searched for all of them>
      (or "the diff holds no secret")
- [ ] Lines for one mode (Angle J, rev 213): <per line of the two searches: the change planted, the
      test of a default run or the CI job that fails, or GAP> (or "none")
- [ ] Copies per mode (Angle J, rev 219): <per slice or array value of each changed statement x
      memory mode: view or copy on base and on head, what frees the copy> (or "none")
- [ ] Generated-code tests (Angle J, rev 221): <per pattern test: its property, the plants on each
      side, the test that failed; per saved-text test: the reach rows> (or "none")
- [ ] Test sentences (Angle I, rev 221): <per sentence about what a test checks, the commit message
      included: where it stands, kept or made a pointer, or its row> (or "none")
- [ ] Readers of bodies (Angle K, rev 221): <per reader of a changed public function: the program,
      base and head> (or "no public function gained a call or a construct")
- [ ] Rows by hand (rev 188): the seven lines of that name in the Output format, each list written
      out before Phase 1 and each row run in Phase 1
- [ ] Inputs tried (rev 205), filled before the mutation run from the three lists of Angle J
      (lines: <n>, <n>, <n>): <E: per earlier version, its valid first message; per pair of checks
      with different errors, an input that fails both: the error asked for and got. G16: per
      property, the input that only looks like it. I: per sentence about an input, the run that
      reaches its line; per promise, the grid of limits and forms. J: per refusal a column per
      state; per list the test that needs its second entry> (or "none: no versions, property,
      promise, state or list in the diff", each named)
- [ ] Integration build (Phase 0 step 1, rev 161): <the PR's base from `gh pr view`, the fetched tip, the build command run on HEAD merged into it, its exit; a conflict or a failed build is a finding>
- [ ] Required checks (Angle J, rev 134): <per check the project's guide or CI requires for the changed area: command, where it ran, summary line; per failing file the test, assert and message on base and head; a check not run with its reason and the user's answer> (or "none required — the guide and CI files read")
- [ ] Exclusions declared: <what and why> (or "none — full scope covered")
```

Carry this checklist forward verbatim into the Output format's Artifacts
block at the end of the review rather than re-deriving it there.

---

## Phase 1 — Find candidates (run inline, no sub-agents)

**Before working through the angles below, spend one pass with NO checklist at
all.** A structured walk through A–I is good at guaranteeing known bug classes
are never skipped, but by construction it cannot surface a shape nobody has
written a bullet for yet — every genuinely novel finding in this corpus was
missed by a COMPLETED A–I pass, not caught by a skipped one (vlang/v#27643
round 5, pullrequestreview-4631763931: 4 of 6 findings were bug shapes with no
existing angle at all). Read the diff (and the full files from Phase 0) once,
deliberately setting aside anything already decided or discussed earlier in
this session — no "we already agreed this design is fine," no assumed
context — and ask only: if a stranger were seeing this cold, with no checklist
and no memory of why any of it was written this way, what's the least obvious
way it breaks? Write down any candidates this produces before moving into the
structured angles; they get triaged in Phase 2 exactly like the rest. This is
not the same exercise as Angle D's full-file read below — Angle D still asks a
list of specific sub-questions; this pass asks none.

**Run the full detector batch next, before working the angles by hand.**
`v run "${CLAUDE_PLUGIN_ROOT}"/detectors/run_detectors.v` runs every applicable
mechanical check against the diff in one pass. Detector output is a set of
candidates requiring verification, not automatic findings — a flag still
needs a triaged CONFIRMED/PLAUSIBLE/REFUTED disposition in Phase 2 like
anything else. **Artifact: detector run log.** Record the command actually
run and its output (or the specific reason a detector could not run — e.g.
platform-gated, file type not present in this diff). A detector that exists
but was never invoked this review is the single most common way a "must"
rule goes unexecuted; the log is what makes that visible instead of assumed.
**A detector without a verdict is an incomplete batch (rev 131).** When the summary line ends with
`N not built: <names>` or `N ended in error: <names>` the exit is 2 and those detectors decided
nothing: fix the build, set `DETECT_V` or read the `[ERR]` row and rerun, or record each one in the
log as not run with its error. Before rev 131 one that failed to compile was left out, one that
crashed was counted as run, and the batch could exit 0. An empty or blank `.v` target ends 13 of
the detectors this way: they take it as unreadable. `N ended at the 60 s limit: <name> on <file>`
is the same, for a detector still running then: rerun that file with a larger `--limit`, or record
the pair as not run.

Work through every angle yourself. For each angle, surface up to 6 candidates
(uncapped in High-risk/Regression mode — see Phase 0's Mode Selection) with
`file`, `line`, a one-line `summary`, and a concrete `failure_scenario`. Pass every
candidate with a nameable failure scenario through — silently dropping half-believed
candidates is the dominant cause of misses.

### Angle A — New-code line scan
Read every added/modified line. For each line ask: what input, state, timing, or
platform makes this wrong?
- Inverted/wrong condition, off-by-one, nil/zero deref, wrong-variable copy-paste
- Error swallowed in `or {}`, missing propagation via `!`
- **Side effect after a chained call that may not return:** when code wraps or
  replaces a callback/handler and chains to the original (abort/exit handlers,
  signal handlers, cleanup hooks), do every side effect it needs (diagnostics,
  flushes, state writes) BEFORE the chained call, and read the original for
  paths that never return (spin loops such as Boehm's `GC_LOOP_ON_ABORT`,
  `abort()`, `exit()`, `longjmp`). Missed on vlang/v#28914
  (pullrequestreview-5309842842): `internal_gc_abort_to_stderr` called
  `GC_default_on_abort(NULL)` first, so with `GC_LOOP_ON_ABORT` set the fatal
  message never reached stderr; the original handler prints first, loops last.
- Lock ordering: what locks are held when this line executes? Is that order
  consistent with the declared nesting in the file header?
- Concurrent access: is each field accessed under its declared guard?
- **Duplicate-signature closures capturing the same variable (V compiler gotcha):**
  when a function spawns/calls two or more inline closure literals with an
  IDENTICAL parameter-list type (e.g. `fn [s] () bool {...}` appearing twice in
  one enclosing function, even in different branches where only one executes at
  runtime), V's closure codegen can conflate their capture contexts — the second
  closure silently observes only the first one's stale, closure-creation-time
  snapshot of the captured variable, not live updates. This is NOT visible from
  a `voidptr()` cast test (that fails for a WORKING closure too — it's an
  unrelated static-typing quirk, not evidence of the bug) and is invisible in a
  single minimal repro with only one such closure; it only reproduces with TWO
  same-signature closures declared in the same function. When you see this
  pattern, verify empirically (bump the captured value from another thread
  after a measured delay, assert the closure observes it) rather than trusting
  that "it's the same mechanism as the other closure that already works."
  Fix: give `s` (or whatever is captured) as an EXPLICIT PARAMETER to plain,
  non-capturing named top-level functions instead of closure literals — this
  sidesteps the conflation entirely. Missed while implementing a fix for Codex
  P1/P2, vlang/v#27643 pullrequestreview-4630174759: `h2_stream_timeout_watchdog`
  was spawned twice from `do_on_stream` (upload phase, response phase), each
  with a `done fn [s] () bool {...}` and (newly added) `activity fn [s] () time.Time
  {...}` closure; the response phase's `activity` closure always returned the
  connection's INITIAL last-activity snapshot, silently defeating the intended
  fix (an idle-timeout reset on response progress) until refactored to named
  functions (`h2_response_phase_done`/`h2_response_phase_since` taking `s
  &H2MuxStream` explicitly).
- **C-interop resource threaded through a struct field, not just a local
  variable, needs the SAME missing-`.free()` scrutiny as a bare local.** A
  type with a documented manual-free contract (`ecdsa.PrivateKey`/`PublicKey`
  wrapping an OpenSSL `EVP_PKEY*`, no GC backing, no finalizer) leaks just as
  surely when it's bundled into a struct field and RETURNED to a caller that
  discards the struct via `_`, as when a bare local var is never freed — but a
  discard-via-`_` at a distant call site produces no diff-visible line naming
  the leaked resource at all, so this shape survives even a careful read of
  the constructor's own call site. Whenever a helper function returns a
  struct containing a manual-free resource, enumerate EVERY caller (not just
  the ones a diff happens to touch) and confirm each either captures-and-frees
  it or forwards it to something that will. This is the same failure mode as
  the plain missing-finalizer case below, one level of indirection removed —
  and mechanical detectors for the plain case (grep "does `.free()` appear
  anywhere for this variable name") are structurally blind to it, since the
  freed identifier (`server.priv_key`) is textually different from the
  constructor's own local variable name (`server_priv`). Missed on
  vlang/v#27680 (found by CI's `sanitize-address-clang`/`sanitize-address-gcc`
  LeakSanitizer jobs, not Codex, not `/vreview`): 7 of
  `tls13_handshake_test.v`'s test functions discarded a returned
  `FakeServerHandshake` (whose `priv_key` field is a real `ecdsa.PrivateKey`)
  as `_`, while 5 sibling call sites in the SAME file already captured it and
  freed it correctly — a sibling-parity gap (Phase 0 step 7) within one
  file's own test helpers. **This one-hop struct-field-threading case IS
  mechanically checkable** — do not assume it needs real data-flow/alias
  analysis before trying: `detect_struct_wrapped_resource_leak.v` resolves
  it with two chained greps (struct field of the resource type → its
  enclosing struct → every function returning that struct and which position
  → every call site's binding at that position), no interprocedural analysis
  required. What genuinely WOULD need deeper analysis — and this detector
  does not attempt — is the resource being re-aliased to another variable
  before the free, nested two-plus struct levels deep, or consumed by a
  caller in a DIFFERENT file. See reference/code-review-misses.md for the full
  breakdown, the corrected count, and why the first framing of this as
  "needs real data-flow tracing" overstated it.
- **Unshared getter return (V-specific):** V's plain array/map assignment
  shares backing storage rather than copying it -- a public getter whose body
  is a bare `return r.field` (no `.clone()`) hands the caller a live,
  mutable alias to internal state, even when the getter's own doc comment
  promises a "snapshot" or "copy". `mut x := receiver.getter(); x[0] = y`
  then silently corrupts the receiver's own state. Run the mechanical
  detector, do not eyeball -- it's an enumerate-and-verify aid (a struct
  return type is flagged even though the detector can't see whether that
  struct itself contains array/map fields, so confirm each candidate by
  hand; a plain value type like an enum is a safe, dismissible candidate):
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_unshared_getter_return.v <file>`.
  Missed on vlang/v#27880 (Codex round 4, three rounds after the file was
  first written): `CryptoStreamReassembler.data()` returned `r.received`
  directly; a caller doing `mut d := r.data(); d[0] = x` corrupted the
  reassembler's own CRYPTO transcript, despite its own doc comment saying
  "this is a growing snapshot". Pointing the newly built detector at the
  rest of the module immediately found two more, still-open instances one
  file away (`Tls13ClientHandshake.application_secrets()`/
  `handshake_secrets()`, each returning a struct with `[]u8` secret
  fields) -- proof the detector generalizes past the one instance it was
  written for, not just re-detecting the original. Root cause of the miss:
  the repeat-offender full-contract-re-derivation rule (Phase 0 above) was
  being applied only to functions with a fresh diff that round, not to
  every function in a file that already qualified as a repeat offender --
  `data()` was never touched by any fix, so it was never individually
  re-examined across three separate review rounds on the same file.
- **Lenient parse used as validation (V-specific):** V's `string.int()`,
  `.u64()`, etc. stop at the first non-digit and return the leading number
  (`'200 OK'` → 200, `'12x'` → 12, `'abc'` → 0); they do **not** reject trailing
  garbage or signal failure. Never treat a successful parse as format validation.
  When parsing untrusted input (a protocol field, header value, user string) and a
  later check assumes a clean value, verify the raw string first (exact length,
  digit-only charset). Missed on PR #27413: `:status` validated via `f.value.int()`
  accepted `'200 OK'` as 200 and delivered a malformed response as success.
- **A missing map key reads as the value type's zero value (V-specific):** `m[k]`
  on a `map[K]Enum` returns the enum's first member when `k` is absent, not an
  error. A guard written as `m[k] != .some_kind` therefore treats an undeclared
  key as that first member. Any check that reads a map of enum kinds (declared
  kinds, flags, categories) must test membership (`k in m`) before comparing the
  value. Missed on the fastc `$new(T)` lowering (`declared_kinds`, first member
  `struct_`): `$new(int)` passed the struct guard and built a value that the
  guard was meant to reject. Grep every `m[...] ==`/`!=` on a map whose value
  type is an enum and confirm each one is guarded by `in` or is provably keyed.
- **Guard completeness (else-branch correctness):** For every new `if`/guard the
  diff introduces, name the invariant it enforces, then trace what happens when the
  guard rejects the value. Does the else branch leave the caller in a well-defined
  state, or does a "success" path still fire and deliver a zero/default that looks
  like success? Never treat "the guard didn't set the field" as "the field was set
  and valid." Ask: is the downstream consumer protected, or does it silently receive
  a zero-value and proceed? Missed on PR #27413: `all_digits(f.value)` guard added
  to `:status` parsing in `h2_conn.v`, but `got_headers = true` still fired on
  rejection — caller received `status == 0` with no error. Run the detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_status_fallthrough.v <file>` (for a past revision: `run_detectors.v --at <rev> <file>`)
  (exits 1 if `:status` guard is present but `got_headers = true` is reachable
  without an error return when the guard fails).
- **Singleton wire field extracted in a loop (validate EVERY occurrence):** when a
  loop over repeated header fields assigns a value that must be singleton
  (`content_length = f.value.int()`, `method = f.value`, …), the last occurrence
  silently wins. A field that is repeatable on the wire but must appear at most once
  (content-length, the request pseudo-headers) needs a duplicate/conflict check, not
  a bare assignment. Missed on PR #27569: `build_request` validated only the last
  `content-length`, so `content-length: 5` then `content-length: 0` was accepted
  (RFC 9110 §8.6 — differing duplicates are malformed). Ask of every `x = f.value`
  in a header loop: "what if this field appears twice with different values?"
- **Error code dropped when carried across a thread/struct-field boundary:**
  when an `IError` caught in one `or {}` block must be replayed later — via a
  singleflight result struct, a deferred callback, a stored "last error" field
  — extracting only `.msg()` into a `string` field and reconstructing with
  plain `error(...)` silently discards `.code()`. Outer retry logic
  (`request.v`'s `is_no_need_retry_error`) decides whether to give up early
  based on specific codes (`net.err_connect_timed_out`, `net.err_timed_out_code`,
  …); losing the code turns a fundamentally hopeless failure into one that
  retries up to `max_retries` times. Grep for a `string`-typed error field with
  no sibling `int`/`_code int` field on the same struct, and for any
  `error(some_var.msg())` where `some_var` came from a caught `or { ... }`
  block rather than being constructed fresh in this function. Missed on
  vlang/v#27643 (Codex P2, pullrequestreview-4627654418): `H2DialCall.err`
  carried only the message; `h2_dial_failed` reconstructed via `error(msg)`.
  Fix: thread the `IError` itself (or its `.msg()`+`.code()` pair) through,
  reconstructing with `error_with_code(msg, code)` when `code != 0`.
- **A NEW cross-cutting error-classification requirement must be threaded
  through EVERY producer of that failure class, not just the one call site
  the finding named.** This generalizes the bullet above from "one struct
  field losing a code across one boundary" to "one FAILURE CLASS needs one
  consistent code across the whole codebase." When a fix introduces a new
  portable/classified error code so a shared consumer (retry logic,
  a caller-facing error message) can recognize a failure uniformly, grep
  every OTHER place that can produce the SAME logical failure — every TLS
  backend, every parser, every async path — and confirm each one maps into
  the SAME code, not just the backend the original report touched. Missed
  repeatedly on vlang/v#28406: a "certificate validation failed, don't
  retry" error code had to be independently re-applied across `net.mbedtls`,
  `net.openssl`, SChannel, HTTP/3's async path, pooled/waiter error
  delivery, AND several distinct mbedTLS failure sites (CA-bundle parse,
  client-cert/key parse, SNI setup) — each missed instance was a SEPARATE
  external-review round on the same PR, not one review that swept the
  whole failure class at once. Before considering such a fix complete: list
  every producer of the failure class by grepping the classified error
  code's own name/constant, not just the file the finding cited.
- **Every new/modified `pub fn` must carry a doc comment (mandatory, not
  optional-if-obvious):** this repo's own `report-missing-fn-doc` CI check
  enforces this, and AGENTS.md's style rule ("Doc comments start with the
  function name") only specifies the FORMAT once a comment exists — it does
  not by itself remind a reviewer that EVERY pub fn needs one. For every
  `pub fn`/`pub struct` method the diff adds or whose signature it changes,
  confirm a doc comment starting with the function name immediately precedes
  it. This is a pure grep, not a judgment call — do not skip it because the
  function "looks self-explanatory". Missed 3 times in one round on
  vlang/v#27881 (Copilot review pullrequestreview-4885595852):
  `new_packet_number_spaces`, `KeyUpdateState.current_phase_bit`, and
  `new_handshake_completion_state` were all new/existing pub fns with no doc
  comment, something CI itself would have flagged, that a normal Angle A
  pass reading "new-code lines" for logic bugs walked right past because it
  wasn't looking for absence-of-comment as its own category of defect.
- **A comment stays on its own function (rev 148).** Code inserted above a function can leave
  that function's doc comment on the new code: the two blocks run together, the new function's doc
  opens with the other one's description, and the other function has none, although its signature
  did not change. `detect_misplaced_doc_comment` (in the batch) lists every function whose comment
  block does not start with its name, and every one that had a block in the base and has none,
  where the base did not already show it; each listed function gets its own comment back or a
  reason. Missed on graphify `gc-large-blocks` (adversarial round 4, 2026-11-28): the new
  `merge_parsed` went between `build_graph_with_library`'s doc comment and that public function.
- **A path interpolated into `os.execute()` needs `os.quoted_path()`, not a
  hand-written quote character — and "I tested it" must name WHICH shell-
  quoting property was tested.** Shell quoting has (at least) three
  independent properties: word-splitting on whitespace, glob expansion, and
  parameter/command substitution (`$VAR`, `` `cmd` ``, `$(cmd)`). POSIX
  double quotes block only the first two; POSIX single quotes (what
  `os.quoted_path()` emits on non-Windows) block all three. A literal
  `"${value}"` wrapper inside an `os.execute('...')` string looks safe and
  passes an argv-boundary probe (does the shell still see it as one
  argument?) while remaining open to `$`/backtick expansion if `value` ever
  contains those characters — which a repo checkout path can, without any
  attacker involved. Before treating a quoting fix as complete, enumerate
  all three properties and confirm the chosen wrapper defends against each,
  rather than testing the first one that comes to mind and calling a green
  result sufficient. Missed on vlang/v#28185 (Codex round 2,
  pullrequestreview-5044197146) on my own prior-round fix
  (pullrequestreview-5033468734): I'd fixed word-splitting on every
  `os.execute()` path argument in `heap_attr_struct_alloc_test.v` except a
  compound `-path "${vlib_dir}|@vlib|@vmodules"` value, deliberately left
  hand-quoted because an argv-boundary probe said it was fine — that probe
  never touched substitution at all. See reference/code-review-misses.md for the
  full repro (`echo "${evil}|@vlib|@vmodules"` with `evil='/tmp/repo$HOME'`
  expands to the real home directory; the same value through
  `os.quoted_path()` does not).
  **Escalation rule: if the SAME file/function absorbs a second narrow fix
  for this SAME bug class, stop patching properties one at a time and ask
  whether an existing sibling eliminates the whole class.** `v3.cmdexec.run()`
  (an argv-based `os.new_process()` wrapper — never invokes a shell on any
  platform) was sitting one file away in `secure_command_test.v` the entire
  time; three separate rounds each patched one more shell-quoting property
  (word-splitting, then substitution, then Windows `%VAR%` expansion)
  instead of noticing the pattern and switching tools. See
  reference/code-review-misses.md (the "third round" row) for the full history.
- **A found value in the place of a literal goes through every step the literal passed (rev
  180).** A diff that replaces a fixed word (a program's bare name, an option, a file name) with
  a value from a lookup, a setting or the user changes no step after it, and each of those steps
  now meets shapes the word never had. When the value goes into a command in one string, follow
  that string to the call that starts the program and name every reader on the way: a split into
  words, a shell, a response file. `os.quoted_path` is written for a shell, so what another
  reader makes of its output is a claim to run. List the shapes the source can return (for a path
  found on PATH: with a space, an apostrophe, letters outside ASCII, a drive root, a `\\` share,
  the `\\?\` form, forward slashes), send each through the exact quoting and reader of the code,
  and compare the word that comes out with the value that went in. A test with a space in the
  path shows one shape. Each shape that changes gets the whole command run on base and on head:
  base may have handed the word to the system, which did the lookup and was never in that string.
  First ask whether the command can be a list of arguments, which has no reader to satisfy.
  Missed on vlang/v branch `guard-pwsh-fallback` (adversarial round 1, 2026-12-17): `v self`
  started `powershell` by name and the change put the path found on PATH into the same string.
  On Windows `os.split_args` drops one of the two backslashes that a quoted share path starts
  with, so a PowerShell on a share, which base started, could not be started. The new test had a
  path with spaces. `reference/probes/rev180` has the shapes.
- **A fallback/retry's trigger must encode the case it was written for, not a
  proxy that also matches other inputs.** For every new "if the primary path
  finds nothing, try X" branch, write down the ONE motivating case, then the
  trigger predicate as the code states it, then enumerate every OTHER input that
  satisfies that predicate. Each is a candidate: the fallback now runs for it
  too, usually through a more permissive path than the primary. Two red flags:
  (a) the trigger is "primary returned none" plus a property the motivating case
  merely HAS (the call name contains `__static__`) instead of one only it has
  (the name came from a selective import); (b) the trigger is a WHOLE-PROGRAM
  scan standing in for a caller-local fact ("no module anywhere ends with this
  import name" for "this caller's import names no module") — any unrelated
  match anywhere flips it. Missed on graphify#149 (adversarial review round 1,
  2026-11-01): a bare-name retry meant for `import zmod_foo { Foo }` fired for
  every qualified static call into a module outside the tree, linking
  `extmod.Config.new()` to an unimported module's `Config.new`; and an
  unrelated `other/zmod_foo/` directory turned it off, losing a call master
  resolved. Phase R of the fix only exercised the motivating case.
- **Widening what reaches a permissive tier is a behavior change for every
  input newly let through.** When a diff makes MORE inputs reach an existing
  lenient fallback (a unique-name match, a first-match lookup, a default
  branch) — by stripping more wrapper layers, admitting more symbol kinds into
  a candidate table, or loosening a prefix test — list what newly reaches it
  and ask what the lenient tier does with each. This is the inverse of
  "impact analysis before narrowing": the new code is correct for its
  motivating input, and the regression is the lenient tier acting on the
  others. Missed three times on graphify#149 (round 3): `callee()` stripping
  every index level let `get().table[0][1](3)` reach the global unique-name
  tier as a method call `table`; a `starts_with('fn')` gate admitted a global
  typed `fnv1a.Sum` as callable.
- **A redirect that reaches further reaches code holding half a pair (rev 150).** When a change
  widens what a renaming macro, wrapper or interposer reaches (a `#define` moved above more
  includes, a wrapper applied to more call sites, a symbol interposed in more units), list every
  name it renames and the pairs among them: create and join, open and close, lock and unlock,
  alloc and free, register and unregister. A site the change newly reaches can call one half for
  an object the other half never saw, made by code the redirect still does not reach (a separately
  compiled file, a library, a prebuilt object). Give each renamed name a base-vs-head row with
  that object, and state the result in the docs or the commit message: the motivating case (an
  unredirected create beside a redirected join) is only one cell of the table. Missed on vlang
  commit `11e97c8a30` (adversarial round of 2026-11-28, confirmed by 3 of 3): FastC's GC thread
  redirects were moved above every source include so that `pthread_helper.h`'s create reaches the
  collector. A header's own `pthread_join` of a thread that a `#flag` file started with plain
  `pthread_create` then went to `GC_pthread_join` and crashed (signal 11), where base ran it. The
  brief's risks named renamed system headers and a header that redefines the name, never the
  other half of a pair.
- **An empty result proves only what its producer can see.** When new code
  concludes something from an empty or missing result ("no instances", "no
  callers", "nothing matched"), read the code that fills it and list everything
  it skips. Each skipped case reaches the new branch with the opposite truth.
  If "none" and "could not tell" can differ, track them apart. Missed on
  graphify#161 (adversarial round 1, 2026-11-04, 2 findings): an empty instance
  list made `str()` on a `T` undeclared, but `collect_call_sites` records only
  parameters typed `T`, `[]T` or `fn () T`, so `g_map({'a': Foo{}})` with a
  `map[K]V` parameter called `Foo.str` and was claimed as V's. The inline review
  had noted the case as a limit, imagining only callers outside the tree.
- **A marker that a set is complete must be withheld when a member is (rev 102).** When
  code writes a claim about a whole set it processed (a `scanned` line, a `done` flag, a cache
  entry that stands for its members), list every filter that can leave a member out of the
  record (a character that cannot be stored, a write error, a size cap) and confirm that each
  one also withholds the marker. A comment saying the skipped case "is handled every time" is a
  claim about the marker: check it against the marker's code. Missed on vlang/v#31848
  (adversarial round 1, 2026-11-08): `record_tool_cache_scan` dropped a root whose path held a
  line break but still wrote `scanned <folder>`, so the next wipe looked the folder up, missed
  the root, and deleted a live build with its lock file.
- **Two spellings of one file (rev 102).** Code that compares paths as strings (a prefix test,
  a map key, `in` over recorded paths) assumes one spelling per file. List what the normalizer
  does on every filesystem the code runs on: `os.real_path` keeps the case it was given on a
  case-insensitive POSIX mount (WSL `/mnt/c`, CIFS, ext4 casefold), so a recorded path and a
  later argument can differ. Where spellings can differ, compare by identity (`os.stat` device
  and inode), or take the safe path when the strings disagree. Missed on vlang/v#31848
  (adversarial round 1): a root recorded as `/mnt/s/Foo/...` was missed by a lookup of
  `/mnt/s/foo/...`, and the wipe deleted it with its live build.
- **A look and the act it guards use one spelling (rev 113).** When code can reach an object
  under two spellings (a plain Windows path and its `\\?\` form, a link and its target, a
  relative and an absolute path), the spelling that was checked is the spelling that is acted
  on. A retry under the other spelling repeats every check under that spelling first, and
  fires only for the cause it was written for (read the error code; "the call failed" is a
  proxy). Take the list of what the two spellings read differently from the system's own
  documentation, not from memory, and give each a base-vs-head row. For Windows paths: a name
  ending in a dot or a space; twins that differ only by that ending (`foo` and `foo.`), with
  different contents; a DOS device name (`NUL`, `CON`, `AUX`, `COM1`, with and without an
  extension); a drive-relative path (`C:x`); a rooted path with no drive (`\x`); a UNC path,
  also with `.` or `..` in it; forward slashes; a relative path while the current folder is a
  UNC or `\\?\` path; and the same object as the root of the operation and as an entry below
  it. Create such objects through the `\\?\` form with an API that takes it literally
  (`New-Item`, `CreateFileW`): `mklink` and `mkdir` with a nested path normalise the name and
  put the object somewhere else. Missed on vlang branch `os-walk-windows-reuse-find-attrs`
  (adversarial round 1, 2026-11-20, 9 of 12 findings): the walk looked at `t\foo.\sub` under
  the plain spelling, which Windows reads as `t\foo\sub`, and after any listing failure listed
  `\\?\...\t\foo.\sub`, another folder. With `foo\sub` made unlistable and `foo.\sub` a
  junction, the walk reported the junction's target. The prefix was also built wrong for
  `\x`, `C:x`, a UNC path with `..` and a UNC current folder, a folder named `NUL` changed
  behaviour unannounced, and the root itself got no retry.
- **The code's own respelling is a spelling, and twins come in every pair of kinds (rev 115).**
  Two additions to the bullet above. First: list every change the code itself makes to a path
  before the look or before the act (a trimmed trailing separator, replaced slashes, a pattern
  joined on such as `dir + '\*'`), and give every root that such a change alters a row, with
  the strings as the code built them. A drive root is the standard case: `C:\` trimmed to `C:`
  is the current folder of that drive for a look, and `C:\*` built from it is the drive root
  for a listing. A comment that says "the same spelling, so the same directory" is a claim
  about every root, the respelled ones included: run it with the current folder of that drive
  set to a link and to a plain folder. Second: where one source says what kind an object is (a
  directory listing) and another is asked by name (an attribute lookup), make the twins in
  every pair of kinds, not only a folder beside a folder: a file `x.` and a file `x ` beside a
  folder `x`, a link beside a folder, a folder beside a file. Run base and head on each.
  Missed on vlang branch `os-walk-windows-reuse-find-attrs` (adversarial round 2, 2026-11-20,
  4 of 8 findings): a new comment said the look and the listing "use the same spelling, so
  both are about the same directory", while `walk_root` trims `S:\` to `S:`, the look then
  reads the current folder of `S:` and the listing reads `S:\*`; with the current folder a
  junction, a walk of `S:\` reported `S:` and stopped. And the twins test had only folders
  `foo` and `foo.`: with a file `x.` beside a folder `x`, base listed `x` a second time as
  `x.\...` and head reports the file `x.`, a difference from base that no test and no doc
  sentence named.
- **A name is read by where it stands in the path (rev 117).** The same name can be read one
  way as the last part of a path and another way as a middle part. On Windows a plain path
  drops a space at the end of its last part, and keeps it in a middle part: a look at `t\d `
  reads `t\d`, while a listing of `t\d \*` and a child `t\d \f` read the real `d `. A dot at
  the end is dropped in both places. So every name of the bullets above gets two rows: as the
  end of the path that is looked at, and followed by what the act appends (`\*`, a child
  name). Run both and compare the objects; do not carry the answer from one place to the
  other. And a comment that lists exceptions ("the one exception is a drive") is a claim that
  the list is complete: each name shape of the rev 113 list is a row against it. Missed on
  vlang branch `os-walk-windows-reuse-find-attrs` (adversarial round 3, 2026-11-21): the
  comment fixed after round 2 named a drive-only path as the one exception. With folders `gsp`
  and `gsp ` side by side, the second look read `gsp` and the listing read `gsp `; after a
  swap of `gsp ` for a junction during the walk, base and head both listed through it. The
  round 1 and 2 rows had tried a trailing space only as the last part.
- **Kinds of object are crossed with kinds of place, a name is also run alone, and a sentence
  is run for every root form (rev 128).** Three additions to the path bullets above. First: a
  table that runs the object kinds (a file link, a directory link, a FIFO, a device) on the
  local disk, and the places (an SMB share, `\\wsl.localhost`, FAT, exFAT) with plain folders
  only, has run two lists and not their product. Every object kind that the code tells apart
  by an attribute, or by whether an open succeeds, gets a row on every kind of place the code
  can meet, as the root and as an entry. A comment that says what the system does with a path
  ("a path that ends in a separator has attributes only when it is a directory") is a claim
  per filesystem: run it on each. Second: each special name is also run as a one-part relative
  path, with a folder of that name in the current folder; that is a third position beside the
  two of rev 117. Third: a doc or PR sentence that says what a respelling changes is run for
  each root form of the table (plain, the `\\?\` form, UNC, a drive alone). Missed on vlang
  branch `os-walk-windows-reuse-find-attrs` (adversarial round 4, 2026-11-22, 3 of 6
  findings): the walk called anything with the reparse attribute that opened under `name\` a
  link. On NTFS a file symlink does not open that way, so the local row matched base; over
  SMB and 9P it does, and a root that is a file symlink, a FIFO or a symlink to a file was
  passed to the callback where base reports nothing. `os.walk('CON')` was walked where base
  gives nothing, and the docs named `NUL` alone. And the PR text said the extra separators
  "stayed in every reported path" for a root ending in `/`, while for `\\?\S:\dir/` base
  reported nothing at all.
- **Names Windows looks up, reads as a device, or reports gone in its own words (rev 119).**
  Four more rows for the rev 113 list. The 8.3 short name of a folder and of a link (a setting
  spelled `LINKTO~1`): a comparison that ignores case only never matches it to the listed long
  name. Every character a search API reads as a pattern, in any name the code hands to one
  (`FindFirstFileW` reads `*`, `?`, `<`, `>` and `"`): such a name finds another object. The
  device names, taken from the Windows the tests run on and not from a list (`GetFullPathNameW`
  of `COM0`, `LPT0`, a superscript `COM`, `CONIN$`, `CONOUT$`): which names a path reaches as a
  device changed between Windows versions, so a name refused as a device may be an ordinary
  file there. And where code decides from an error's text that an object is gone, give every
  call it makes on that path a row with the path gone, and record each text: on Windows
  `os.rm`, `os.rmdir`, `os.ls` and `os.mkdir` say it four different ways, so decide from the
  error code. Missed on vlang/v#31848 (adversarial rounds 9 and 10, 2026-11-20, 5 findings): a
  `VTOOLS_CACHE_DIR` link spelled by its short name was removed as ordinary content while the
  tools pass said it was left (2 findings); `<`, `>` and `"` in a setting respelled it to
  whichever folder the pattern matched; `COM0` and `CONIN$` were refused as devices though a
  path reaches them as files; and the gone check knew only the text of `os.rm`.
- **A repeat check that compares some fields still applies the others (rev 114).** An early
  return that calls a message "already applied" because some of its fields match a stored
  entry (a retransmission, a duplicate, an idempotent repeat) skips everything after it. List
  every field of the message and, for each one the comparison does not include, say what it
  does after the return and whether a repeat may carry a new value for it. A field with its
  own monotonic or cumulative meaning (a retirement point, a maximum, a counter, a window)
  still applies on the repeat; only the identity fields are the repeat. Run
  `detect_partial_dedup_return.v` (exit 1 on a return that is the only statement of an `if`
  comparing a field of a struct parameter with `==` against a field or index of a stored
  entry, not a literal or enum value, while later code reads another of its
  fields). Missed on vlang/v#31596 (maintainer review of `955a334fbc`, 2026-11-20):
  `handle_new_connection_id_frame` returned for a NEW_CONNECTION_ID matching a known sequence,
  connection ID and token, before the Retire Prior To update, so a repeat that raised Retire
  Prior To left sequence 0 in use and sent no RETIRE_CONNECTION_ID (RFC 9000 §5.1.2, §19.15
  ignore only a value that does not increase). The matrix row for the increase was marked
  CONFORMS on a test where the increase came with a new sequence only.
- **A new rule must not overwrite something more precise.** For each new line
  that replaces a value, type or state, ask what it holds before that line, for
  every input and not just the motivating one. If it can already be more exact
  than the new fact, the new fact is a fallback, not a replacement. When a
  comment gives the reason for an exemption, check who else that reason covers.
  Missed on graphify#161 (4 findings): `$if v is $map` replaced any variable's
  type with builtin `map`, so `type Own = map[string]int` lost its own `clone`
  and `map[string]Foo` its elements. The comment said an alias of a map has its
  own methods, and exempted only a variable typed `T`.
- **A helper given a new kind of input was only ever right for the old kinds.**
  When new code passes a helper a form it never received before, read the helper
  against that form. Missed on graphify#161: `fn_return` took the text after the
  last `)`, right for a parameter's function type, wrong for a literal's
  `fn () fn () Foo` (`Foo`) and `fn () (int, Foo)` (none).
- **A recursive walk that calls itself twice on the same child is
  exponential in nesting depth.** In any tree/AST walker, when a new branch
  re-calls the walker on a child that an earlier line already walked (a
  "fallback to the else branch" after a loop that already computed it),
  compute it once. Ask of every recursive call the diff adds: can this node
  nest inside itself (`$else $if` chains, nested expressions), and does each
  level call the walker on its child more than once? Missed on graphify#149
  (round 1): the `$if`-value fallback recomputed `recipe(kids[1])`, doubling
  the work per `$else $if` level (depth 40: 3.1 s vs 0.34 s once fixed).

- **Carried state needs a reset at every boundary the loop can cross.** When a loop
  stores a value from one token and consumes it at a later token (a pending flag set by an
  attribute and read by the next field), list every token that can sit between them
  (separators, section keywords such as `mut:`/`pub:`, a closing brace, another attribute
  group) and state, for each, whether the value is consumed, kept, or cleared. A boundary
  with no answer is a candidate. Missed on vlang/v PR 31981 (adversarial r3,
  2026-11-07): the pending `skip` flag survived `mut:` and was never tested there.
  Accumulation is also a boundary: `x = x || y` and `x = y` differ exactly when two sources
  feed one slot. Test both, with two sources on the same slot.
  **A branch that reads tokens itself is a boundary too (rev 174).** A pending value that is set
  at one token and tested at the top of the loop is not tested on the tokens that a branch further
  down reads with its own `scan()` before it jumps back: it comes out still pending and meets a
  token that belongs to something else. For every pending value whose setting, test or use stands
  in a hunk of the diff, or beside a line the diff adds (a second table filled at the same spot),
  list the branches that read ahead and jump back, and run one program per branch that enters it
  with the value pending. A wrong result is reported whether or not base has it too.
- **Code that counts, compares or looks ahead over tokens meets the ones the lexer adds (rev
  174).** A lexer returns tokens that no byte of the source spells (a `;` at a line end, an
  indent, an end marker, the parts of an interpolation). Open the lexer, list every place that
  returns or arms such a token, and write down after which tokens it does so; that list comes from
  its source and a run that prints tokens, never from memory. Then, for each line of the diff that
  counts a token, tests a count for an exact value, or decides by the token before or after this
  one:
  - write one ordinary program per place inside the construct where the lexer can add a token
    (a line break after each argument, operand and closing bracket, in every clause), and run it
    on base, head and the reference build, beside the same program on one line;
  - for a count tested with `==`, name the input that gives one more and one fewer, and what the
    code does for the rest of the file when the test never holds;
  - for a decision by the next token, print what the code really sees when the construct ends its
    line, and when something follows on the same line.

  "The formatter writes it on one line" is no answer: the compiler takes both. The artifact is the
  token readers table, one row per such line; a wrong row is a finding, regression or not.
  Missed on vlang branch `claude/fastc-block-locals` (adversarial round 1, 2026-12-15): a scan
  found a `for` loop's body by counting two `;`, and a header with a line break after a call's
  argument has three, so the loop variable kept its type after the loop. In the same round,
  `z := ident(Foo{num: 2})` took the type `ident`: a pending name met a `{` that stands after
  a branch that had read the call's `(` itself.
- **A predicate matched by token text must check the token's position, not only its
  spelling.** A flag set when a bare word such as `skip` appears anywhere inside an
  attribute misfires on `@[foo: skip]`, where `skip` is an argument. Before accepting a
  match on a name, list the positions the same token can occupy (attribute name, argument,
  string-content, enum member, field name) and check the match against the one it means.
  Missed on vlang/v PR 31981 (adversarial r3, signatures.v:70): the leading-attribute path
  started calling a helper that matched that word anywhere; the trailing path already did.
- **A check on a type name must run on the form the producer writes, not only the resolved
  one.** A new branch that asks "is this a callable" (or boxed, pointer, enum) on the
  resolved layout (`underlying_alias_type(typ)`) misses a named alias whose layout no longer
  carries the name the check reads. For every new name-based predicate, write the named
  alias of the type next to the unnamed form, and run both. Missed on the fastc `$zero`
  callable branch (`comptime.v:1540`, rev 96): `type Cb = fn (int) int` followed by
  `$zero(Cb)` failed, though the unnamed `$zero(fn (int) int)` worked; `/vreview` read the
  branch and the unnamed test only.
- **A module or scope argument answers for every name in the string it is given (rev 202).** A
  call that resolves a written type, path or constant in a module answers for all the names that
  string holds. After substitution (a generic's arguments, a template, a macro) one string holds
  names written by two parties. List each name by where it was written, and run a program in
  which both places declare that name with different values, once with the first value the
  smaller and once with it the larger: one of the two runs can print the right answer by luck.
  Each kind of name gets its own pair of runs: a type, and a constant used inside a type (the
  length in `[n]T`). A clash of types says nothing about a clash of constants, which can be
  right on base while the type clash already fails there.
  Missed on vlang branch `arm64-sum-match-array-len` (adversarial round 1, 2026-12-23).
- **A module cut out of a name is run on a name with no module (rev 202).** Cutting at the last
  dot returns the whole name when there is no dot, so the lookup goes to a module that does not
  exist, where a builtin or an already known type may still resolve. For each cut the diff adds
  or starts to use, run the dotless name (the main module), plain and generic, with a part that
  only a lookup in the right module finds: an alias, a constant. Missed on the same branch.
- **A test of the nearest bracket gets rows with wrappers inside it (rev 160).** Code
  that classifies a token by the innermost open bracket or by the token beside it (is this `(`
  a call, is this `.` after an operator, is this name a field) gives another answer once a
  wrapper sits between them: grouping parentheses, which change nothing, or a unary operator
  or a cast, which may change the answer and get rows of their own. Probe rows vary both sides
  of the bracket: what comes before it (a name, `)`, `]`, a keyword) and what lies between it
  and the token (`(.x)`, `((.x))`, `-x`, `T(x)`). Rows that vary one side only are half the
  crossing. Missed on vlang/v PR 33236
  (maintainer review, 2026-12-05): `rewrite_contextual_enum_shorthand` takes the parameter's
  enum when the innermost open bracket is a call's `(`. Probes r12 and r13 varied the callee
  (`(conv)(.yy)`, `mk()(.yy)`, `fs[0](.yy)`), and no row put a grouping `(` between the call
  and the shorthand. In `conv((.yy))` the innermost bracket is the grouping one, so the
  shorthand took the enum of the enclosing return or assignment.
- **A predicate that names a kind of operand gets a row for every spelling of that kind (rev
  164).** A change that treats an operand by what it is (`is_integer_literal_expr`, "is a
  constant", "is untyped", "is a temporary") is a claim about every expression the language
  gives that kind, not only about the node kinds the predicate tests. Derive the list from the
  language and its checker, not from the predicate's body, and add the typed neighbours that
  look alike. The checker decides the kind, so ask it: print `typeof(...)` of each spelling on
  base, alone and beside each operand type the change handles. The cases below are what such
  runs printed on V 704ce5b0; they are examples, not a complete list. An untyped integer: a
  literal, a parenthesised or signed literal, an expression of literals (`1 + 1` and `1 << 2` are
  both `int literal`), and a named `const` with an untyped value. Beside an operand the result
  takes the operand's type (`x + (1 + 1)` and `x + one` with `x` u8 are u8; `w + (1 << 2)` with
  `w` u32 is u32), except where the checker makes it `int`: beside an 8- or 16-bit operand, a
  shift or bitwise expression of literals (`x + (1 << 2)`, `x + (8 >> 1)`, `x + (7 & 3)`,
  `x + (7 | 1)`, `x + (7 ^ 1)` and `x + (~1)` are `int`, and so is a shift beside u16 or i8,
  while `x + (2 * 3)`, `x + (7 % 3)` and `x + (3 - 1)` are u8) and a literal outside the
  operand type's range, below its
  minimum (for u8 and u16 any negative literal) or above its maximum (`u8(255) + -1`, `x + 256`,
  `i8(3) + -129` and `i8(3) + 128` are `int`; `i8(3) + -128` is `i8`, and `u32(7) + -1` is
  `u32`). Its neighbours are typed: `sizeof(T)` and `__offsetof` are u32, a character literal is
  a rune, an enum value has its enum's type, and a literal under a cast has the cast's type.
  Give each spelling and each neighbour a run on base, head and the reference build (for a
  backend, the C backend). A spelling the predicate misses where the change meant to cover it is a
  finding (a fix applied to part of its sites), regression or not; a spelling deliberately
  left out is named in the commit text.
  Missed on vlang branch `native-untyped-literal-width` (adversarial round 1, 2026-12-05,
  found by 3 lenses, 3 of 3 refuters each): the fix stopped an untyped literal from widening
  `u32(x) - 1` on `-native`, but `const one = 1` and `sizeof(u8)` in the same place still widened
  it (`(u32(0) - one) >> 31` gave 4294967295 on base and head, 1 under the C backend). The
  sibling branch for 32-bit targets coerces every non-literal operand to its checker type when
  the builder has the checker (the driver passes it); the 64-bit branch reads the width of the
  value built, and `sizeof` is built as an `i64` constant.
- **Neighbours in a list of words are not neighbours in the text (rev 178).** A tokenizer that
  keeps only some of the input (words, identifiers, numbers) drops what stands between them. When
  new code reads `words[i - 1]` or `words[i + 1]` as "the word directly before" or "after",
  read the tokenizer and list everything it skips: an operator, a bracket, a quote, a number, a
  comment. Run one row for each with the two words on both sides of it, beside the row where only
  blanks stand between them. Do the same for a name the user chooses that equals the keyword.
  Missed on vlang/v branch `asm-intel-ptr-shift-width` (adversarial round 2, 2026-12-16, 2 of 2
  refuters): the size keyword was "the word before `ptr`". In `shl [rdi + ptr], 32` with an
  operand named `ptr` the word before it is `rdi`, so the shift was read as 32 bits wide and
  refused, where base accepted it. A test with operands named `word` and `ptr` existed, but its
  mnemonic had a size suffix, which returns before that line.

### Angle B — Removed-behavior audit
For every line the diff **deletes or replaces**: name the invariant it enforced,
then find where the new code re-establishes it. If you can't, that's a candidate.
- **A blanket write replaced by one built piece by piece is run over used storage (rev 202).**
  A zero fill covers a value whatever its parts are; a loop that writes each part covers only
  what the type's resolved layout says is there. Run each spelling of a part (named directly,
  through an alias, nested, through an alias of a nested one) with the storage filled with
  other values first: on fresh memory a short write can read as the zero it should be. Missed on
  vlang branch `arm64-sum-match-array-len` (adversarial round 1, 2026-12-23).
- Removed guard → now-reachable bad state
- Dropped error path → silent failure on a reachable code path
- Narrowed validation leaving a gap
- Rerouted case: when a value moves from one branch to another (an added member
  of an `in [...]` list, a new early return), list the forms the old branch
  handled and confirm the new one handles each. No line is deleted, so read the
  branch it left. Missed on graphify#161 (2 findings): adding `.lock_expr` to the
  tuple path lost the `#i` path that typed `a, b := rlock s { s.pair() }`.
  The same holds when a call is replaced by a new one (a plain `rmdir_all` by a lock-aware
  wipe, rev 102), and a library by another build of it (rev 208, next bullet): list every
  property of the old call, not only its purpose (it removes the target itself, continues past a
  failure, lists items under `--verbose`, handles every target kind its call site passes, such
  as a moved-aside or legacy folder), and give each a base-vs-head row. Missed on vlang/v#31848
  (adversarial round 1, 2026-11-08, 4 findings): moved-aside folders were never removed again, a
  failing nested root stopped the rest of the folder from being cleared, and `--verbose` stopped
  listing what was cleared around a root.
- **Another build of the same library is a replaced call: each side behaviour gets a row (rev
  208).** When the diff gives a platform another build of a library it already used (a source
  build for a prebuilt archive, a bundled copy for the system's, other compile defines), the bug
  it fixes is one difference among many. List the others from both builds' configuration: the
  defines each one gets (the `-D` flags of the build files, the archive's build script), and the
  library's documented settings those reach. Where it writes reports and logs (a file beside the
  program, stderr, a message box, a file an environment variable names); its defaults (for Boehm,
  interior pointers and parallel marking); its threading. Each gets a row: run on base and on
  head, or a decision the user gave. A comment in the touched files that names a difference
  ("instead of in a modal message box and an `<exe>.gc.log` file") is a row to run, not an
  answer. A difference the change keeps gets a test and a sentence in the commit message.
  Missed on vlang branch `claude/heuristic-feistel-84e293` (adversarial round 1, 2026-12-25): tcc
  on Windows went from the prebuilt `libgc.a` to the collector built from source with
  `-DNO_MSGBOX_ON_ERROR=1 -DCONSOLE_LOG=1`. Its reports moved from a `.gc.log` file beside the
  program to stderr, or the file `GC_LOG_FILE` names. No pass asked what else differs between
  the two builds, and no test showed where the reports go.
- **A call moved ahead of the check that chose base's error is crossed with each cause of its
  failure (rev 165).** When the diff makes a call that can fail (an open, a lock, a read) run
  before the check that decided the error base reported (not a directory, not found, not
  empty), list the kinds of object that check refuses and the documented causes of the new
  call's failure (sharing, an ACL, a lock, a missing right), and give each pair a base-vs-head
  row. Base's code is the expected answer; a cause that reports first is a finding. Missed on
  vlang branch `os-rmdir-readonly-windows` (adversarial round 1, 2026-12-08): the removal
  opens for DELETE before it reads whether the object is a directory, so for a file held open
  without share-delete, or whose ACL denies DELETE, `os.rmdir` gave 32 or 5 where base's
  `RemoveDirectoryW` gave 267. The pass's matrix had a file row, with no cause of a refused
  open crossed with it.
- **A function that replaces a library call leaves what that call leaves, in every argument it
  writes (rev 199).** The return code is one of the things a call gives back. When the diff
  replaces a call that writes through a pointer (a context, a handle, a length) with code of
  its own, give each exit of the replaced call a row: the return value and the value of each
  written argument afterwards, read from a run with the argument preset to a marker, on base
  and on head. Then read what the caller does with that argument on its failure path (a free,
  a close, a retry): a number the old call reset and the new code leaves is acted on. List
  also who else can have put a value there before the call, an earlier method on the same
  object among them. Missed on vlang/v PR 36091 (adversarial round 1, 2026-12-24, 3 of 3
  refuters): `net_connect` replaced `mbedtls_net_connect` on Windows and returned its error
  codes, which three passes compared. After a refused connection the library leaves the
  context's socket at minus one and `net_connect` left the old number, so the deferred
  `mbedtls_net_free` of `SSLConn.dial` closed the caller's socket from an earlier failed
  `connect`. An unknown host did the same on base, on every system.
- **An open that replaces a call by name opens only what that call would open (rev 165).**
  When the diff replaces a call that takes a name (`RemoveDirectoryW`, `DeleteFileW`) with an
  open of that name followed by calls on the handle, the open reaches every object the name
  can denote, a named pipe or a device among them, and opening some has an effect of its own:
  a waiting pipe server sees a client connect. A look by name first (`GetFileAttributesW`)
  connects too. Find how the replaced call opens the name and open it the same way:
  `RemoveDirectoryW` asks for a directory (`FILE_DIRECTORY_FILE`), so a pipe is refused before
  it is opened. Do not assume the replaced call opens nothing: `DeleteFileW` on a served pipe
  connects and returns 87. Give the matrix a row per such kind, with an observer that shows the
  effect (a pipe server that reports whether a client came), on base and on head; head may
  open only what base opened. Missed on vlang branch `os-rmdir-readonly-windows` (blind
  `/vreview` pass, 2026-12-08): the removal opened `\\.\pipe\name` with `CreateFileW`, so a
  waiting pipe server got a client and `os.rmdir` returned 267, where base returned 2 and
  connected nothing; the rows had files, folders and links, and no pipe or device.
- **A call rebuilt from its steps gives base's result for every input a step refuses or
  resolves (rev 167).** When the diff replaces a system call with the steps that call takes
  inside (convert the name, resolve a relative path, open, query, act), each step is a place
  where head can differ from base, also before any object is reached. List the steps from the
  call's documentation or a reference implementation (ReactOS for Win32), and for each step:
  the inputs it refuses (for a Windows name conversion: an empty or blank name, a device name
  inside a path such as `dir\nul`, a path over `MAX_PATH` in a build with and without the
  long-path manifest, a `\\?\` path over 32767 characters), each tried both as a full path and
  as a relative one, since the conversion treats the two differently (`C:\x\dir\nul` gave 123
  on head and 3 on base, while `dir\nul` from the current folder gave 5 on both), and the
  inputs it resolves from
  process state (a relative path is opened from the current folder's handle, not rebuilt from
  its text; a drive-relative path from that drive's current folder; a current folder reached
  through a junction that is retargeted after `chdir`). Give each a base-vs-head row with the
  code and the object acted on; a test compares with the replaced call made directly in the
  same process. Where such rows differ in a second round, ask whether handing every refusal that
  comes before an effect to the replaced call removes the class; a mutant that the hand-off
  then hides (head's step gives up, the replaced call acts on the right object) is recorded
  with the run that shows both outcomes. Missed on vlang branch `os-rmdir-readonly-windows`
  (adversarial round 2, 2026-12-09, 5 of 8 findings): the rework converted the name with
  `RtlDosPathNameToNtPathName_U_WithStatus` and reported its status, so `''`, `' '` and
  `dir\nul` gave 123 and a 40000-character path 206, where base's `RemoveDirectoryW` gave 3;
  and it passed no relative-name argument, so with the current folder reached through a
  retargeted junction, `os.rmdir('child')` removed `child` in the new target while base removed
  the one in the folder the process is in. The pass's rows covered the kinds of object the
  open reaches (rev 165), and no input the conversion refuses or resolves.
- **Input sent down another existing path takes that path's costs and promises (rev 182).** When a
  condition now sends some input to a path that already exists (the cloned worker in place of the
  shared one, the fallback for everything), the new path being correct for its old input does not
  settle it: what differs is what the old path gave besides the result. List for both paths what
  they hold until the end, when each gives memory or handles back, in which order results are
  joined, and what depends on the number of workers. Then run the moved input on base and head:
  - **Peak memory and time on programs of the shape that motivated the change, not on ordinary
    ones.** Take the shape that failed on base, make it smaller until base builds it, then grow it
    in each direction on its own (more functions, more types, more branches) and write the peak of
    both builds per step, up to the tool's own limit. A program base builds and head does not is a
    blocking finding, however artificial. An average, or a few real programs, hides it. When the
    path releases scratch in steps, read how many steps the moved input gets: one step means
    that all of it is held to the end.
  - **The output at every number of workers that takes another route, on the project's own
    programs:** one, two, three, four, and more than the machine has. Build several hundred of the
    tests, examples and tools in the tree at each count, not only the generated shapes: those
    repeat one construct and leave the joined tables nothing to reorder. Compare head with itself
    across the counts, then with base. Output that was the same at every count and now is not is
    reported as a finding, also when only the order of lines differs: builds are no longer the same
    on two machines. "Same at every count" names how many of the tree's programs were built.
  - **Each promise names the builds of the tool it holds for (rev 186).** A sentence such as "the
    worker releases its memory after each batch" is true only where the mechanism exists. Find the
    condition it rests on (`$if prealloc`, a flag, an allocator), list the flags and environment
    values that turn that off, build the tool with each, and rerun the row and the new tests. What
    does not hold there goes into the PR text, and a new test either runs there or says why not.
  - **The cost is a row per size and shape, as a percentage (rev 186).** Beside the shape that
    motivated the change, time and measure an ordinary program of the same kind at a small and at a
    large size, alone on the machine, several runs each, and write what the moved input now pays.
    A cost the text leaves the reader to work out from two numbers is reported as a finding.

  Missed on the follow-up to vlang/v PR 34233 (adversarial round of 2026-12-17). The change sent
  all programs except the compiler to the cloned workers. The order of some C declarations then
  depended on the job count, which a finder reported and the pass had not. Worse, each worker kept
  its scratch memory until its last function, so two of nine generated programs that base builds
  stopped at the compiler's memory limit. No finder reported that: the reviewer met it while
  rerunning the round's findings. The pass had measured memory on real programs and on one
  generated shape, and had put the increase down as a cost.
  Missed again on the same follow-up (adversarial round of 2026-12-19, 2 confirmed, 3 of 3 refuters
  each): large ordinary programs took about a fifth more memory, which the text showed in one row
  of a table and did not say; and the release of scratch memory, stated without a condition, does
  nothing in a compiler built with `-no-prealloc`, where the new memory test fails.
- **A failure that stops failing lets its caller go on (rev 205).** A fix for an error on base
  also removes what that error did: it ended the run before the steps after it. For each
  failure the change turns into a success, go up to every caller and list the steps that run
  from there to the end of the program, above all those that rename, remove, overwrite, install
  or report success. For each step, write what it expects the repaired part to have made, and
  which options, modes and defaults make that part produce something else or nothing.
  - **Run the whole command on base and head for each of those cases,** with the option that
    motivated the fix given alone, and with each other option that picks the output left out.
    A command the reviewer always types with an explicit output path never reaches the default
    one. Compare the files after the run as well as the exit code and the text: which files
    are gone, moved or new. Both builds failing is not "the same" when only head moved a file.
  - **"The normal route does that too" is no answer.** It compares two routes of head. The row
    compares the failing case on base with the same case on head. Where the normal route has
    the same defect on base, report both: the old one, and that the change opens a second way.
  Missed on vlang/v branch `vself-generate-c-project-error` (adversarial round 1, 2026-12-19;
  a finder set it aside as "same path as the non-fallback build, so not new" without running
  it). The fix let the bootstrap of `v self` finish with `-generate-c-project`. Without `-o`
  the caller then installed a compiler nobody had built: it moved the user's `v` to `v_old` and
  panicked, where base had stopped with an error and left `v` alone. Every run of the pass had
  given `-o`.
- **A writer that replaces a file another run reads lists the process stopping (rev 146).** When a
  change rewrites how a file is written (one write becomes a stream, a builder becomes chunks), list
  the failures of the old and the new writer side by side, and put the process stopping at each step
  among them: killed, out of memory, an abort of the garbage collector, a panic in the code that
  encodes. A writer that empties the file before it has encoded everything widens that window to
  the whole encoding; a reader that takes a cut line as a whole one then serves it. Compare with any
  sibling that writes a temp file and renames it, and run the reader on a file cut short.
  `detect_in_place_file_write` (in the batch) lists every function that creates a file with
  `os.create` and renames it nowhere; give each the caller that renames it, or why a cut file is
  harmless. Missed on graphify `a7b43ac` (adversarial round of 2026-11-27): `save_cache` stopped
  joining its lines and writing them with one `os.write_file`, emptied the live cache with
  `os.create` and wrote it line by line; a cache cut 40 bytes short loaded a file's entry with 18
  of its 20 symbols. The failure rows of the pass named a failed create, a failed write and a failed
  removal, and `save_graph` beside it already wrote a temp file.
- **A name the diff removes is searched for in the whole tree (rev 139).** For each function,
  type, constant, option or file that the diff deletes or renames, run `git grep -nw <name>` on
  the tree, comments, docs and other file types included, and give each hit an answer. The
  compiler finds the calls that are left, never the comments. Missed on vlang/v#31848
  (adversarial round 12, 2026-11-25): `tool_cache_full_path` was deleted, every other mention of it
  was changed, and the comment of `tool_cache_wipe_absolute` in another file still sends the reader
  to it.

- **A value that stops being refused is run in each storage form (rev 222).** When a change
  turns an output that was `unknown`, empty or an error into a real value, run that value as a
  local, a parameter, a field, a call result and an alias of its type, and compare the content,
  not only that something is printed. The old refusal hid what the code below does with the
  value. Missed on vlang branch `fix-transform-36254-regressions`, adversarial round 1,
  2026-12-31: a generic box of a fixed array alias began to print, and printed memory garbage,
  because the C code boxed the address of the parameter.

### Angle C — Cross-file caller/callee trace
For each changed function, grep for its callers. Does the change break a
precondition, return shape, timing assumption, or ordering dependency at any call
site? Also check callees: does a parallel change in the diff make a downstream
call unsafe?

**A program that hands the change its inputs is a caller too (rev 119).** List every program
that runs the changed command or sets what it reads before running it: grep the repository for
each environment variable, option and config field the change reads (`os.setenv('VCACHE'`, an
environment map passed to a child process) and for the command's name in other tools
(`wipe-cache` in `cmd/tools/vup.v`). A tool that hands over a value it has already changed
(made absolute with `os.abs_path`, trimmed, given a default) skips what the change does with
the raw value. Give each such route a row with every input the change handles specially (a
`..` after a link, a relative path from a folder that was removed), run through that route.
Missed on vlang/v#31848 (adversarial round 9, 2026-11-20): `v up` made VCACHE, V3CACHE,
VTOOLS_CACHE_DIR and VTMP absolute with `os.abs_path` before it ran `v wipe-cache`, so the
wipe's new handling of `..` and of a nameless working folder never ran on that route, and a
relative setting from a removed folder became `/<setting>` and was wiped.

**A function that can newly fail has a row per handler (rev 139).** When a function the diff
changes returns an error where it used to return a value (an empty list, `false`), list its
callers, and for each `or { ... }`, default and retry there write what the program reports and
leaves when exactly that call fails. A handler written for the old failures now answers for the
new one too, and may turn it back into what the change is meant to end. Force the failure at each
call, and on each kind of place that takes another way through the callers (a folder that stays
and one that goes, a first and a second listing), on base and on head. Making the first n calls
fail in one kind of place does not reach a call that only another kind makes. Missed on
vlang/v#31848 (adversarial round 12, 2026-11-25): `names()` was made to fail on a `readdir` error,
and `dir.names() or { [''] }`, just before the removal of a moved-aside folder, reads that as "not
empty, so it stays": exit 0, "was wiped", the folder is left, and base removes it. The inline pass
had made each of the first eight `readdir` calls fail, in the configured tool cache folder only,
which stays after a wipe and is not listed a second time.

**A caller left on the old function has its reason run for everything that reaches it (rev 175).**
When a change gives some callers of a function a stricter or corrected version and leaves others
on the old one, each caller left is a row: the caller, the reason it stays, and the runs that show
the reason. Take the inputs from that caller's own code and its callers: each name in the lists it
tests, the names a condition only sets apart (`!is_one_of(name, [...])`) included, and each branch
above the call. Give each of them the input the change is about, through that caller, on base, on
the change and in the tool the reason cites. A reason shown for one name is not shown for the
others, and a caller with one name untried is a candidate, not a divergence. "Base does the same"
does not settle it either: the change's own sentence about what it fixes then has to name the
caller as left out. Missed on vlang/v PR 34363 (adversarial round 1, 2026-12-15, reported by two
lenses, each 3 of 3 refuters): symbols named like registers (`rsym`) were to lose the width their
prefix gave them in Intel asm blocks. Two of three callers got the corrected lookup; the shift
count kept the old one because "the assembler refuses a shift of a symbol with no size". That had
been run for `shl` only. The first line of the caller names `shld` and `shrd`, whose register
operand gives the size: clang assembles `shld rsymb, rax, 32`, which the checker refused on amd64,
and `shld rsym, eax, 32`, whose count it misread on i386.

**A fix of how a program is found or started covers every place that starts it, in every
language (rev 180).** When the diff changes which program is run, how it is looked up, or what is
passed to it, search the raw name of the program, and of each file it is given, over the whole
tree with no limit on the kind of file (`git grep -niE 'powershell|pwsh'`, `git grep -n
vc_compat_uint.ps1`): makefiles, batch and shell scripts, CI workflows, docs and tests included.
A search with a file pattern (`'*.v'`) is not this search, also when the approved brief used it:
the brief's list is a claim, and its author had the same blind spot. Each hit that starts the
program gets a row: how it finds it, what happens there in the situation the change is for
(run it, or run that line alone), and changed or left. A place that does the same step and still
fails is a finding, also when base fails there too: the author either includes it or asks the
user, and the commit message names it as left. "Out of scope" covers only the places the user
was shown. Missed on vlang/v branch `guard-pwsh-fallback` (adversarial round 1, 2026-12-17): the
brief listed the places that start `powershell` from a search of `.v` and `.vsh` files. The pass
wrote "a `git grep` found no other V code in scope", and the `GNUmakefile` line that runs the
same script with the same program, which fails when PATH has only `pwsh`, was never shown to the
user.

**A renamed EMITTED symbol has "callers" too: every place the generator
spells that name, not only the V callers of the function you changed.** When
a diff changes the C (or any target-language) name a definition is emitted
under — an entry point, an exported wrapper, a mangled helper — the callers
to trace are not the V functions that invoke the generator, but every
rendering path that produces a reference to the renamed symbol: calls,
function values, prototypes, `&name` takes, string tables keyed by C name.
Grep for the OLD spelling as a KEY or string literal across the generator
(`'main'`, `function_c_names[key]`, `fastc_c_function_name_for_key`) and
confirm each path resolves through the same function the definition does;
a rename applied at the definition site only is wrong by construction when
a second resolver exists. Fix shape: put the platform/mode-specific name
into the ONE resolution funnel both the definition and the references call,
never into the definition's own branch. Missed on vlang/v#30672
(medvednikov, pullrequestreview-5541265161): the fastc entry became
`wmain` on Windows at its definition in `parse_function`, while every
reference (`fn again() { main() }`, `f := main`) still rendered `main`
through `c_function_name_for_key('main')` — an unresolved symbol under the
MinGW `-municode` startup the PR was written for. The round's own `/vreview`
Angle C traced the V callers of `fastc_synthesized_main` and stopped there.
Regression test: `vlib/v/gen/fastc/windows_entry_call_test.v` (fails on
`d2c3084ada`, passes once `c_function_name_or` owns the entry name).

**"Which files call this function" is a graph-reachability question, not a
grep-scope question — prefer a real call graph when one is available.** A
single-file grep for a function's callers only ever proves "no callers in
THIS file"; it says nothing about callers elsewhere, and treating that as "no
other callers" is an unverified assumption, not a finding. When the Graphify
MCP (or its standalone CLI, `graphify explain <fn> --graph <graph.json>` —
no MCP restart needed) has a graph extracted for the branch/worktree under
review, use it to get the REAL whole-codebase caller list before asserting a
function's callers are confined to one file. Concretely proven necessary,
not hypothetical: `mbedtls.build_certificate_chain` (vlang/v#27680) is called
from SIX different files across two modules — a single-file check on any ONE
of them sees only a fraction of its true callers. Note Graphify's own graph
is built from whatever source tree was pointed at extraction time — a graph
built against `master` will silently return "no symbols match" for code that
only exists on an unmerged branch/worktree; confirm which tree is indexed
(`graphify overview`) before concluding a symbol doesn't exist. See
reference/code-review-misses.md for the full worked example (`detect_struct_wrapped_
resource_leak.sh`'s `GRAPHIFY_EXE`/`GRAPHIFY_GRAPH` mode) and for the
distinction this drew out: a call-graph question ("who calls X") a symbol
graph answers directly, versus a local-dataflow question ("does this specific
variable get reassigned before that free call") which it structurally cannot
— Graphify's own symbol-kind list has no local-variable node at all, so that
class of question still needs a real AST/dataflow pass, not a graph query.

**Every reader of an event must apply the rule (the divergent-reader miss):** When
the diff adds/changes handling for a protocol event (a frame type, a message), the
same event may be read in more than one place. Grep every caller of the low-level
read (`read_frame`, `recv`, the socket read) and confirm the new rule applies on
each. A second reader that hand-picks a subset ("service control frames, ignore
anything else defensively") is the smell — any rule added to the main dispatch
silently fails there. Missed on #27589: the h2 server reads frames in TWO places —
`serve`→`dispatch_frame` and `send_body`→`pump_for_window` (the flow-control
stall). PR2 added refuse/idle/closed handling to `dispatch_frame` only, so a HEADERS
arriving during a stall went through `pump_for_window`, which dropped it (HPACK
desync, no refuse). Fix: the second reader DELEGATES to the one dispatch. Run the
detector: `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_pump_delegates_dispatch.v <file>`
(flags `pump_for_window` reading frames without `dispatch_frame`; exit 1 on
`6024da169c`, 0 after). **Rule: prefer one dispatch funnel over N parallel readers;
when there must be two, the second delegates to the first.**

**Cross-file protocol handler parity (the empty-arm miss):** When the diff
touches a function that dispatches on a protocol event via `match` (e.g.
`apply_peer_settings`, `apply_settings`, `dispatch_frame`, any match over frame
type or settings ID), find every sibling function in other files that handles the
same event. Compare every `match` arm: an arm that has executable code in the
reference implementation but is comment-only (or absent) in the reviewed function
is a definitive miss — the comment convinced the author nothing was needed, but
the reference file proves otherwise. Canonical missed pattern: `H2MuxConn.
apply_peer_settings` had a comment-only `h2_settings_header_table_size` arm
claiming "nothing to constrain"; both `H2Conn.apply_settings` and
`H2ServerConn.apply_settings` had the same arm with three lines of executable code
setting `encoder.pending_max_table_size` — the mux path was silently skipping the
RFC 7541 §6.3 Dynamic Table Size Update requirement.

**Mandatory mechanical gate** — run for every diff touching an `apply_*settings`
or frame-dispatch function. Do not eyeball; do not skip:
`v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_settings_arm_parity.v <file>`
Exits 1 when any `h2_settings_*` arm in the reviewed file is comment-only/empty
while a sibling `h2_*.v` file has executable code for the same arm. Exits 0 when
all arms with code in one file also have code in siblings (or the arm is
intentionally empty everywhere). Repro: exit 1 on `5be13c6431`, exit 0 after fix.

**Sync vs mux client parity (response validation):** The two HTTP/2 client paths
— synchronous `H2Conn.read_response` (h2_conn.v) and multiplexed
`H2MuxConn.on_response_headers`/`on_response_data` (h2_mux_conn.v) — must enforce
the SAME response-validation invariants. They drift because they are written
separately. When either path adds or has a protocol check, verify the other has
the equivalent. The mux path is usually the stricter/more-complete reference;
audit `read_response` against `on_response_headers` for EACH of: `:status` missing
/ non-3-digit / `<100` / `>599` / `==101`; a 1xx interim carrying END_STREAM;
trailers (a second HEADERS after headers-done) lacking END_STREAM; DATA before the
first HEADERS; DATA after END_STREAM. A gap is a hang (loops in `next_frame()`
waiting for a frame a well-formed stream can no longer send) or a silent-accept of
a malformed response. Canonical missed pattern (commit `a6884cef9d`, Codex on
#27413): `read_response` discarded a 1xx HEADERS with a bare `continue`, so a 1xx
+ END_STREAM hung the request; the mux path already rejected it. **Lesson: when a
reviewer flags ONE instance of a parity gap, audit the WHOLE surface — Codex
flagged only 1xx+END_STREAM, but `read_response` was missing 5 of the mux path's
response-validation invariants.** Mechanical gates:
`v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_h2conn_1xx_end_stream.v` (1xx interim
branch must reject `frame.end_stream` before `continue`) and
`v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_h2conn_response_parity.v` (read_response
must enforce trailers-END_STREAM, DATA-before-HEADERS, and `:status` range/101).
Both exit 1 on the pre-fix commits and 0 after.

**Parity is bidirectional — also audit what the SYNC path does that the MUX path
doesn't.** The mux path isn't always the more-complete reference: it can drop
response *data/metadata* the sync path preserves, not just validation checks.
`H2Conn.read_response` appends non-pseudo trailer fields (a second HEADERS block)
to `H2ClientResponse.headers`, but `H2MuxConn.on_response_headers` HPACK-decoded
the trailer block and dropped every field, only marking the stream ended — so
`grpc-status`/`digest`/etc. were silently lost while the stream "completed
normally" (Codex P2 `a65240ffb0`, discussion_r3477245531). Subtlety: `wait_response`
snapshots `resp_headers` once at headers-done, so trailers need a separate
per-stream `resp_trailers` list flushed into `resp.headers` at stream-end. Gate:
`v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_mux_trailers_preserved.v` (the trailers
branch must append the decoded fields, not merely set `s.ended`).

**A changed REPRESENTATION has consumers too: every reader that parses the
value, not just the producer you edited.** The renamed-emitted-symbol rule above
is one case of a general one. When a diff changes the shape of a value that
other code later takes apart — an edge's target string (`Kind__static__m`
becoming `mod.Kind__static__m`), an id format, a key layout, a recipe step —
grep the RAW shape across the whole tree (`__static__`, `all_before('@')`,
`split(sep)`), not the function you changed, and confirm each reader handles
the new form. Readers that branch on the shape (`if to.contains('.')`) are the
likeliest to silently take a different path. Missed on graphify#149 (round 1,
two findings): qualifying selective-import static calls changed `Edge.to`, and
`call_result` (which types `x := Foo.new()`) and `generated_enum_mod` both
took the qualified path and lost what the bare form had resolved; only the
resolver the diff was written for got a compensating fallback.

**An in-band marker reaches every reader, on every path it is not removed (rev 152).** A
diff that appends a marker to text so that a later pass can find it (a trailing comment on a
generated line, a tag on a key) changes the representation on every path where the marker is
not removed: the lines the pass keeps in place, the lines it never visits (a conditional block,
another output stream), and every line written while the pass is off. Write those paths down,
grep the RAW shape of the marked text across the whole tree for its readers (`trim('"')`,
`all_after('include')`, `split(' ')`), not the readers you know, and run each with a marked line
that reaches it: a reader cleared by reading is unverified (hard rule 4). A marked line that the
producer writes together with other lines (a `#define` before it and an `#undef` after) is moved
alone by a pass that picks lines by the marker. Prefer a channel outside the text (a flag, a
separate list); when the marker stays, the pass removes it from every line it writes.
`detect_inband_marker` (in the batch) lists the appended marker nothing removes, the marked value
written in a run of writes, and a line picked by the marker together with another condition.
Missed on vlang/v PR 33063 (adversarial round 3, 2026-11-30, 4 of 7): `/* v:preinclude */` stayed
on the Objective-C lines the pass kept in place and on preincludes inside a C conditional, so the
TinyCC bridge's `arg.trim('"')` lost the path and TinyCC compiled the `.m` file; and the atomic.h
include was moved away from the `#define inline` and `#undef inline` written around it. The pass
before it checked four readers by reading and called the tag harmless.

**A tightened check replaces every copy of the loose one (rev 103).** When a fix
writes a stricter version of a test the code already makes (a name shape for a
`contains`, an identity match for a string compare), grep the OLD expression's
raw text across every file of the change and switch or justify each hit. A new
helper used at the one call site the finding named leaves the loose test deciding
the same question elsewhere. Missed on vlang/v#31848 (adversarial round 2,
2026-11-09, 3 findings): `is_moved_aside_tool_cache_name` replaced
`contains('.untrusted-')` in the nested-folder pass only; the `--tools` pass kept
it, so a configured `VTOOLS_CACHE_DIR=~/my.untrusted-cache` was removed whole,
lock files included.

**A value that used to be empty has readers too: the ones that test for empty.**
When an expression that returned nothing now returns a weak answer, grep for
`!= ''`, `or {`, "first non-empty" loops and similar, as well as readers of the
new text. Those readers took the empty value as "ask someone else". Also read
what the weak answer does when followed further, and check any comment claiming
it is harmless. Missed on graphify#161 (2 findings): a map literal stating no
type became bare `t:map`, so `map_entries_recipe`'s first-non-empty loop stopped
on it and hid a later entry's `Foo`; and its `keys().first()` reached builtin's
erased `voidptr`, under a comment saying its methods don't depend on the types.

**A changed result takes callers down a branch they never reached, with its own limits (rev
215).** When a diff makes a call return what it did not return before (`EAGAIN` where it
blocked, a short count where it sent everything, an error where it waited), follow every
caller to the branch that handles the new result and list that branch's limits: `select`
refuses a descriptor number at or past `FD_SETSIZE`, a retry has a count, a wait has a
timeout, a buffer has a size. Each limit is a row, run on base and on head with an input that
reaches it: for `select`, a descriptor moved past `FD_SETSIZE` with dup2, both for the call
that changed and for every other user of the descriptor (a reader on the same connection).
Missed on vlang/v#38250 (adversarial round 1, 2026-12-28, 3 of 3 refuters): on macOS a timed
write on a socket numbered past `FD_SETSIZE` used to block in `send` and finish.
With the socket switched to nonblocking, `send` returned `EAGAIN`, the loop went on to
`wait_for_write`, and its `select` refused the descriptor, so the write failed.

### Angle D — Full-file holistic (the Codex angle)
**This angle reads the whole file, not just the diff.** It is the primary fix for
findings our incremental review misses.

For each touched file, after reading it in full:
- What invariants is this module supposed to maintain? Which functions guarantee
  them, and does the diff weaken any guarantee?
- For functions **not** in the diff: do they access state the diff changes? Is that
  access still correct under the new invariants?
- Goroutine/thread lifecycle: for every goroutine spawned, trace all exit paths.
  Is there a path where the goroutine blocks forever (no interrupt, no timeout)?
  Is there a path where the owning resource is closed before the goroutine exits?
- Resource cleanup on error: for every early `return err`, are all acquired
  resources (locks, file handles, refs) released before the return?
- Lock-guarded fields: for each field and its declared guard, scan the whole file
  for accesses outside that guard.
- **Admission-gate invariant (the cross-function miss):** Find every function that
  gates access to a resource — a boolean check like `can_take_new_request()`,
  `can_use_conn()`, or any `if !c.shutting_down` guard. List every condition it
  tests. For each condition, enumerate *all* code paths that are supposed to set it
  — including error sub-paths, early returns, and functions that run adjacent to the
  one that contains the primary setter. Flag any path where the system enters a
  state that *should* make the gate return false, but the gate field isn't set yet.
  The canonical missed pattern: gate checks field F in function A; field F is set in
  function B's happy path, but NOT in B's error sub-paths or in a helper C that runs
  before B's setter. Codex found this twice: `can_take_new_request()` missing the
  stream-ID-exhaustion path, and `cancel_stream`'s WINDOW_UPDATE failure not setting
  `shutting_down` before the RST write that eventually does.
- **Flag-contract invariant (the new-setter miss):** When the diff introduces a new
  code path that sets a shared boolean or status field (e.g. `s.send_dead = true`,
  `c.shutting_down = true`), enumerate every function in the file that reads that
  field. For each reader, identify its implicit contract — what OTHER state must also
  be set when the flag is true? (A flag meaning "stream failed" usually implies
  `s.fail()` was called first, which sets the error message that readers extract via
  `send_failure_reason()`.) Verify the new setter satisfies every reader's contract.
  The canonical missed pattern: diff adds `wake_send(s)` which sets `s.send_dead`;
  `send_body_on_stream` sees `send_dead` and calls `send_failure_reason()`, assuming
  `s.fail()` was called first — but the new path never called it, so
  `send_failure_reason()` returned `('', false)` and the valid server response was
  discarded.
- **Central-scheduler aggregator completeness (the new-deadline-field miss):**
  When a struct has ONE function whose job is "compute the single next time the
  caller must act" by taking the min of several independent optional deadline
  fields (a repeated `if x := opt_field { if d := deadline {...} else {...} }`
  merge pattern — a caller-driven event-loop scheduler is the canonical case,
  but any "aggregate N optional timers into 1" function qualifies), a NEW
  deadline-shaped field added anywhere in the same struct is a candidate the
  aggregator must also merge in — grep the struct definition for every OTHER
  `?u64`/`?time.Duration`-typed field alongside the new one, and confirm each
  one's name actually appears inside the aggregator's body. This is the
  DEADLINE-FIELD sibling of "Flag-contract invariant" above (that bullet
  covers a new WRITER satisfying existing READERS' contracts for a boolean;
  this one covers a new/existing WRITTEN field that has NO reader at all in
  the one place required to actually schedule around it) — the two are easy
  to conflate but the fix shape differs: there, you trace what the reader
  expects; here, you trace whether a reader exists in the right place at all.
  Grep-only check, do not eyeball: list every `?`-typed field on the struct,
  then confirm each name appears in the aggregator function's source. Missed
  TWICE on the same code, by two separate reviews: `QuicConn.closing_deadline`
  and `compute_next_timeout()` were both written in the SAME original commit
  (vlang/v#28083 Phase 9) — the aggregator merged `idle_timeout_deadline()`
  and `loss_detection.next_timeout()` but never `closing_deadline`, so a
  connection reaching `.closing`/`.draining` with nothing else armed returned
  `next_timeout = none` and a real caller-driven event loop would never learn
  to call `process_timeouts()` again despite the RFC 9000 §10.2.2 bound being
  correctly recorded. A LATER, targeted Phase-R fix (adding the missing
  `c.closing_deadline = ...` assignment to `enter_draining`) touched
  `closing_deadline`'s WRITE side and fixed the reported symptom (the field
  wasn't being SET) without ever tracing its READ side — the aggregator gap
  predated that fix and survived it untouched, because the fix was scoped to
  the one reported gap, not to the field's whole read/write contract. Only a
  maintainer's own separate "Local AI Review" pass caught the aggregator gap.
  The integration test masked this too: it always had a stale, never-acked
  PTO timer armed (the fixture never constructs ACK frames back to the
  client), so `next_timeout` was coincidentally non-`none` even with the bug
  present — a same-module white-box test that force-zeroes the OTHER sources
  (`bytes_in_flight = 0`) was needed to isolate the true "nothing else armed"
  scenario and get a clean repro.
- **A deadline the aggregator returns is serviced in every state it is returned in
  (rev 125):** the inverse of the rule above. For each deadline the aggregator merges
  (`compute_next_timeout`'s loss timer, idle timer, closing deadline), write one row per
  connection state (handshaking, established, closing, draining, closed): does the aggregator
  return it there, and does the function that services it (`process_timeouts`) act on it
  there, with the `file:line` of each gate. A state with the first and not the second is a
  finding: the deadline comes back unchanged on every call, and a caller that sleeps until it
  busy-loops. Run the row: enter the state, call the aggregator, call the servicer at the
  deadline, call the aggregator again. Missed on branch `claude/quic-anti-deadlock-pto`
  (adversarial round 2, 2026-11-22, 2 of 2 refuters, both by a run): the new anti-deadlock
  timer stayed in `compute_next_timeout` while draining, where `process_timeouts` never runs
  loss detection; the rev 118 condition table listed RFC conditions, not connection states.
  Base already returned a PTO deadline while draining with a packet in flight.
- **Action-before-flag race (write-then-flag TOCTOU):** When a flag records that a
  network action has happened (e.g. `sent_headers = true` set after the HEADERS
  write completes), there is a window between the action completing and the flag
  being set. A concurrent reader that checks the flag in that window can reach an
  incorrect conclusion (e.g. "HEADERS not sent → request is retryable" even though
  HEADERS may have already reached the server). The fix is to set the flag BEFORE
  the action reaches the transport — under the write lock if the flag is read under
  a lock. Ask: for every flag that records a network action, is the flag set before
  or atomically with the action? Missed on #27413 commit 46d814f5ef: `sent_headers`
  was set after `send_header_block_locked` returned, opening a TOCTOU where a
  concurrent `fail_conn` could see `!sent_headers` and wrongly mark the request
  as retryable even though HEADERS had been sent.
- **Sibling handler scan (the adjacent-arm miss):** When the diff adds a guard or
  fix to one arm of a `match`/`if-else` chain, scan every other arm for the same
  class of deficiency. Fixes applied to one handler are rarely the only handler with
  the problem. Canonical missed pattern: `dispatch_frame` SETTINGS arm got a
  `!handshaked` guard for preface ordering; the PING arm in the same match had the
  identical gap and was never checked. Run the mechanical detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_sibling_arms.v <file> <pattern>`
  where `<pattern>` is the guard/check just introduced (e.g. `handshaked`,
  `flow_size`, `reset_stream`). Output lists every arm with [HAS] or [MISSING];
  review each [MISSING] arm for the same deficiency.
- **Error-scope consistency (the stream-vs-connection miss):** Enumerate every site
  that handles the *same logical error class* and confirm they resolve to the same
  scope. In a multiplexed protocol, a per-stream fault must be a STREAM error
  (RST_STREAM + wake that one waiter), never a `return error` that escapes to the
  connection reader and tears down every in-flight stream. Build a table: for each
  RFC error class (flow control, protocol, stream-closed, …), list every handler and
  whether it does `reset_stream(...)` (stream-scoped) or `return error` (connection-
  scoped); any class handled both ways is a bug. Canonical missed pattern: the stream
  WINDOW_UPDATE overflow path correctly did `reset_stream(.flow_control_error)`, but
  `on_response_data`'s stream-receive-window violation did `return error`, killing the
  whole connection for one stream's fault. Run the mechanical detector — do **not**
  eyeball: `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_error_scope.v <file>` (exits 1
  on any `return error` found inside a reader-thread function; each candidate is
  annotated with its enclosing function name so you can confirm whether it is a
  genuine connection-level fault or a misplaced stream-level error). The detector's
  `READER_FNS` list must include EVERY per-stream handler — on the single-threaded
  *server* that is `on_headers`/`on_continuation`/`on_trailers`/`finalize_headers`/
  `finalize_trailers`/`on_data`, not just the client mux fns. Missed on PR #27569:
  `on_trailers` wasn't in the list, so its "trailers without END_STREAM" `return
  error` (which GOAWAYs the whole connection instead of RST-ing the one stream)
  wasn't flagged — and the detector wasn't even run. When a new per-stream handler
  is added to a protocol driver, add it to `READER_FNS`. (Note: the detector is
  slow on Windows git-bash — per-line subshells — run it in WSL/Linux.)
  **Error-scope is bidirectional.** `detect_error_scope.v` catches a connection
  error (`return error`) that should be per-stream. The INVERSE also misses: a
  per-stream `send_rst_stream` for a fault that must be a CONNECTION error. The
  canonical case is an HPACK `decode()` failure — the decoder mutates the dynamic
  table as it runs, so a failure desyncs it with the peer and corrupts every later
  header block; RFC 9113 §4.3 mandates GOAWAY(COMPRESSION_ERROR), not RST. Missed on
  PR #27569 (`finalize_headers`/`finalize_trailers` RST'd decode failures). For any
  fault that desyncs connection-global state (HPACK table, flow-control accounting),
  ask: "is this per-stream RST really a connection error?" Run
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_hpack_decode_scope.v <file>` (in WSL).
- **Event multiplicity (the bool-for-repeated-event miss):** When the diff
  introduces a boolean flag to record a deferred or pending event (e.g.
  `pending_settings_ack = true`), ask: can this event occur more than once before
  the flag is consumed? A bool is only correct for single-occurrence events; if the
  event can repeat, a counter is required so each occurrence gets its own response.
  Canonical missed pattern: `pending_settings_ack bool` collapsed any number of
  server SETTINGS frames into one deferred ACK — RFC 7540 requires one ACK per
  SETTINGS frame, so N frames before the preface produced only 1 ACK.
- **Accumulating-buffer capacity claims require a drain path (the never-shrinks
  miss):** for any struct field that only ever grows (`buf << data`, no
  reslice/truncate/delete anywhere in the file) but has a byte-size cap
  described in its own doc comment as a "backstop" or "rarely binds in
  practice" defense — check whether that claim is actually TRUE by asking:
  does this field ever get SMALLER? If nothing in the file (or its known
  future caller, per PROGRESS.md/plan docs) ever shrinks it, the cap is NOT a
  backstop on transient/pending data — it is a hard ceiling on the TOTAL
  amount that field will ever hold over its whole lifetime, and the doc
  comment's own "rarely matters" framing is provably false today, regardless
  of what a later phase might add. This is easy to miss because the doc
  comment reads as reasonable and the cap value ("1 MiB is generous") sounds
  plausible in isolation — the miss is in not tracing whether the buffer's
  own lifecycle actually supports the claim. Grep the field name across the
  whole file for anything besides `<<`/append (a reslice assigning a shorter
  slice, `.delete()`, `.clear()`, a separate `discard`/`consume`/`drain`
  method) — if nothing shrinks it, the cap bounds total lifetime size, not
  "buffered but unconsumed" data, and any caller whose legitimate use case
  exceeds the cap (e.g. a single QUIC stream over 1 MiB, an entirely normal
  size) is silently and permanently broken. Missed on vlang/v#27882 (Copilot
  review pullrequestreview-4888843234): `StreamReassembler.received` only
  ever appended; `max_stream_buffered_bytes`'s own doc comment claimed real
  flow control would make the cap "rarely matter in practice," but with no
  drain path at all, the cap WAS the effective total-stream-size ceiling for
  every stream, not a rarely-hit backstop — even fully in-order data hit it.
- **A failure closed at one fixed area is searched for at every other (rev 182).** When a change
  stops input from overflowing a buffer, region, table or index range whose size is an estimate,
  the defect is the estimate, and the program may have more of them. Grep the raw pattern that
  makes such an area (the flag that forbids growing, the reserve call, the headroom constant), not
  the function the change repairs. One row per area: which stage fills it, how its size is
  worked out, what one input item can append at most, and which inputs still reach it with the
  change in place. Then take the program that failed on base and alter it until it goes through
  each of those stages (a generic version of it, another backend, a nested one), and run it on
  head. A program that still fails with the same message is a finding, also when base fails on it
  too: the change's text either names it as not covered or is wrong about what it closes. "It
  does not touch that path" is the reason to look, not an answer. Missed on the follow-up to
  vlang/v PR 34233 (adversarial round of 2026-12-17): ordinary programs were taken off the
  transform's fixed regions, and a program with many generic functions still stopped with the
  same panic in the monomorphize stage, which has regions of its own sized the same way.
- **Terminal state protection (the reordered-event-clobbers-terminal-state
  miss):** for any state enum where a specific value is TERMINAL or absorbing
  (the type's own doc comment, or the protocol spec it implements, says so —
  e.g. RFC 9000 §3.2's Receive Stream State Machine makes `Reset Recvd`
  terminal), enumerate EVERY function that writes to that state field, not
  just the one that sets the terminal value. For each OTHER writer, ask: if
  this function runs AFTER the terminal value has already been set (a
  reordered/stray event arriving late is normal in any packet-based
  protocol, not a corruption signal), does it silently overwrite the
  terminal state with something else? A function that promotes state based
  on an unrelated condition (e.g. "enough bytes have now arrived") without
  first checking "is the current state already terminal" will do exactly
  that. Fix: each such writer either no-ops or explicitly rejects once the
  field already holds a terminal value, mirroring how a caller-facing state
  machine is supposed to work at every entry point, not just the one most
  directly associated with reaching that terminal value. Missed on
  vlang/v#27882 (Copilot review pullrequestreview-4888843234, all 3
  instances the SAME finding at 3 lines): `mark_reset_recvd` set
  `.reset_recvd`, but `note_size_known`/`note_data` — triggered by ordinary
  STREAM-frame arrival, unaware that a RESET_STREAM had already raced ahead
  of a reordered STREAM frame on the wire — unconditionally promoted state
  to `.data_recvd` whenever enough bytes had accumulated, with no check for
  the stream already being reset.
- **Lenient-parse, locally guarded (run the detector, don't eyeball):** V's
  `string.int()/.u64()/...` stop at the first non-digit and return the leading
  number (`'200 OK'`→200, `'12junk'`→12); a successful parse is NOT validation.
  Rule: **every parse of a wire-derived value MUST have a digit/charset guard at
  the parse site** (upstream validation is not enough — it can be refactored away).
  Run the mechanical detector, do not scan by eye:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_lenient_parse.v <file>` (exits non-zero
  on any unguarded parse). Missed twice on #27413 — `:status`, then its twin
  `content-length` — because the angle was treated as a thing to remember instead
  of a grep to run.
- **HPACK decode applies to ALL branches of the same function (decode-then-RST):**
  When a function that may decode an HPACK block has multiple branches — including
  error / state-violation branches — every branch that receives a HEADERS fragment
  must route it through the decoder before disposing of the stream. Skipping the
  decode on an "early exit" RST path desyncs the connection-wide dynamic table (RFC
  7541 §2.2) and silently corrupts every subsequent request. Pattern: if a branch
  sends RST_STREAM without first calling `decoder.decode(fragment)`, ask whether
  there is any HEADERS fragment in scope that the decoder has not yet consumed.
  Run `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_hpack_skip_on_half_closed.v <file>`.
- **Decode-then-discard state must be tracked per FRAME TYPE, not per code path:**
  when a fix adds new state to correctly drain in-flight frames for an
  already-terminated stream (e.g. a server-sent-RST tracking map), check EVERY
  frame type that can still carry a HEADERS fragment for that same stream id
  (HEADERS, CONTINUATION) — not just the frame type the original bug report
  happened to mention (e.g. DATA). The stream struct is gone by this point (it
  was deleted to keep concurrency-limit accounting correct), so a further
  HEADERS/CONTINUATION for it needs its own connection-level scratch buffer,
  decoded then thrown away, mirroring the live-stream decode-then-RST pattern.
- **A per-stream scratch buffer must be cleared at the start of each new logical
  sequence, not just accumulated within one:** `trailer_block`/`hpack_block`
  populated once (e.g. a legitimate trailer section, already decoded) and left
  on the stream struct because the stream lingers (response stalled on flow
  control) will be silently redecoded if a LATER, separate HEADERS sequence
  appends onto the same buffer without clearing it first — reapplying the same
  HPACK incremental-indexing insertions twice desyncs the dynamic table. Any
  code path that starts a brand-new HEADERS block on an existing stream (not a
  CONTINUATION of one already in progress) must clear the accumulator first.
- **Stream-id monotonicity is not a proxy for frame ARRIVAL order:** HTTP/2
  guarantees stream IDs are allocated in increasing order, not that a client
  transmits all of stream N's frames before opening stream N+2 — a client can
  legally interleave HEADERS(N+2) ahead of a queued DATA(N) in its own send
  buffer. Never prune a per-connection tracking map/set keyed by stream id using
  "id < highest-seen-id" as a stand-in for "already delivered"; that reintroduces
  exactly the race the tracking structure was built to close.
- **Bump an exclusion-tracking field at the point the exclusion is DECIDED, not
  at the point the excluded/included work happens to run:** e.g. GOAWAY's
  last_stream_id must exclude streams refused purely for concurrency (RFC 9113
  §5.1.2) but include everything else the server "might have taken action on"
  (§6.8) — including a stream still mid-CONTINUATION. Bumping the tracking field
  only inside the function that runs AFTER a HEADERS block fully assembles
  under-reports for any stream an unrelated connection-level error catches
  before that function ever runs. Bump at stream-creation time, gated by
  whatever decides the exclusion, not at stream-completion time.
  Missed on PR #27589 review 4588368602 (Codex): `on_headers` RST-ed post-END_STREAM
  HEADERS without decoding the fragment; fixed with `over_end` flag routing through
  `finalize_trailers` first. Secondary consequence of the same fix: if a decoder-sync
  path sets `c.awaiting_cont`, a client RST_STREAM during the CONTINUATION wait must
  be passed through as a legal stream cancel (RFC 9113 §6.4) not treated as a
  connection error — always special-case RST_STREAM in the `awaiting_cont != 0` guard.
- **Helper generalization must migrate ALL pre-existing consumers of the old
  idiom (the un-migrated-sibling miss):** when a fix generalizes a helper
  function (e.g. `classify_stream`) to subsume a condition that raw code
  elsewhere in the file used to test directly (`in c.locally_reset`), grep the
  WHOLE file for every OTHER occurrence of that raw idiom the moment the
  generalization lands — do not wait for a reviewer to find the next one.
  Some occurrences may be a genuinely different question in disguise (see the
  `on_data`/`on_headers`/`on_continuation` cases below, which test "have we
  already reacted to this stream once," not "is this stream closed"), but each
  needs an explicit per-site confirmation, not an assumption that a fix in one
  place automatically covers the rest. Missed on #27627 (pullrequestreview-
  4620220448): `classify_stream` was generalized to treat `locally_reset` ids
  as closed in one commit; a SIBLING pre-existing check (the H2PriorityFrame
  self-dependency guard in `dispatch_frame`, `frame.stream_id !in
  c.locally_reset`) predated the generalization and was never migrated — found
  only in the NEXT Codex round. Run the mechanical detector — do not rely on
  memory of which sites were already audited:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_locally_reset_consumers.v <file>`
  (enumerate-and-verify: lists every direct `locally_reset` check outside
  `classify_stream`/`mark_locally_reset` for per-site confirmation).
- **Sibling boolean-flag priority (the two-flags-one-function miss):** when a
  function gates on two or more independent boolean flags on the same struct,
  each with its own early-return branch (e.g. `if s.refused { RST(refused_
  stream); return }` then `if s.self_dep { RST(protocol_error); return }`),
  the CHECK ORDER encodes an implicit priority: whichever flag is tested first
  wins when BOTH are true. Whenever a diff adds or touches ONE such check,
  explicitly ask "what happens if this flag AND every other flag already
  checked in this function are true — is the resulting priority correct?" A
  reviewer skimming only the new/changed lines has no structural reason to
  look at sibling checks that weren't touched. Missed on #27627
  (pullrequestreview-4620412384): `finalize_headers` checked `s.refused` (over
  the concurrency limit — RFC 9113 §5.1.2, implies "safe to retry") before
  `s.self_dep` (RFC 7540 §5.3.1, always malformed) — a stream that was both
  reported the misleadingly retry-safe REFUSED_STREAM instead of the correct,
  more specific PROTOCOL_ERROR. Fix: swap the order so the more-specific/
  always-fatal condition is checked first. Run the mechanical detector — do
  not eyeball function bodies for this by hand:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_flag_priority_order.v <file>`
  (enumerate-and-verify: lists every function with 2+ early-return single-
  field boolean checks, in source order, for an explicit both-true review).
- **A check made to run after new parsing is crossed with the faults that parsing can report
  (rev 210).** When the diff makes an existing refusal run after a step that can also refuse
  (reading what follows it, a new check placed ahead of it), the outcome of the first refusal
  moves for every input that carries its trigger and a fault of the new step. Cross them: one row
  per pair, the old trigger with each fault of each step now ahead of it, run on base and on
  head, with the code or alert of each side in the row. An order claim that lists only the new
  checks against each other is not this table. Missed on vlang/v branch
  claude/quic-server-hello-alerts (adversarial round 1, 2026-12-22, confirmed by 3 of 3
  refuters): a non-empty session id used to get the QUIC protocol violation error before anything
  after it was read; the version check made the extensions parse first, so a hello with a session
  id and a repeated extension, a wrong extension length, a body cut off after the id, or a
  malformed version list now got a decode error. The brief and the pass crossed the new checks
  with each other, and no row crossed them with the old session id refusal.
  **Order changes are listed per pair of checks that can both fire (rev 210).** A pair includes a
  check in another function of the same path (the hello is read in one function, its cipher suites
  refused in another). List each pair with the code or alert of base and of head, in the commit
  message too. Missed on the same branch (found in the same session after adversarial round 2,
  2026-12-23, not one of its five findings): the cipher suite refusal came to run after the version
  check, so a hello with an unsupported cipher and no supported_versions gave 0x146 on head and
  0x128 on base, and the commit message listed no such pair.
- **A per-branch `locally_reset` check is not a substitute for a dispatch-level
  CONTINUATION gate:** RFC 9113 §6.10 requires rejecting ANY CONTINUATION frame
  when no HEADERS/CONTINUATION block is currently incomplete (`awaiting_cont ==
  0`), regardless of whether the frame's stream id happens to be in a
  reset-tracking set. Fixing this inside one consumer (e.g. `on_continuation`'s
  discard branch, by adding `&& c.awaiting_cont == frame.stream_id`) only closes
  the hole for THAT branch — a live, non-reset stream that already completed its
  HEADERS has the identical gap and is not covered by a locally_reset check at
  all. The invariant belongs at the single call-site gate that already exists
  (`dispatch_frame`'s `if c.awaiting_cont != 0 { ... }` guard) — add the
  symmetric `else if frame is H2ContinuationFrame { return error(...) }` arm
  there so every consumer downstream is guaranteed `awaiting_cont ==
  frame.stream_id` before it ever runs. Missed on PR #27589 review
  4613845079 (Codex found the locally_reset instance; a human reviewer caught
  that the branch-local fix was still incomplete). Run
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_orphan_continuation_gate.v`.
- **A map keyed by id is only per-declaration when the id is unique for EVERY
  kind that reaches the lookup.** When new code reads an attribute of a
  candidate through a map keyed by its id (`site_of[c.id].is_main`), find
  where that map is filled and where ids are de-duplicated, and check the
  de-duplication covers every kind the new lookup sees. A table that renames
  colliding functions and types but not constants returns ANOTHER
  declaration's attribute for a constant, and one that drops colliding ids
  (re-keying them per file) returns nothing. Read the attribute from the
  candidate's own record (its file) instead, or use the per-file key. Missed
  twice on graphify#149: round 2, `find_const` read a module-main status for a
  const from `site_of[c.id]`, though every file of a directory declaring that
  const shares the id, so a test could take a `module X` const's recipe;
  round 3, `resolve_callee` read the same map for a function declared once per
  build branch, whose id `site_of` keeps only under `site_key(id, file)`.
- **An inline copy of a shared rule diverges from it.** When new code needs a
  rule a sibling already states as a function (or that the same diff adds as
  one), call it rather than re-typing its condition; if it can't be called,
  every negative half of the copy needs its own test. Missed on graphify#149
  (round 2): `find_const` re-typed `sees_in_module`'s condition, the copy
  drifted from it within one commit, and neither negative half was tested.
- **A value copied out of an arena is not all that survives its free.** When code
  frees a whole arena (`prealloc_scope_end`, `prealloc_scope_free_after`) or any pool
  it cannot enumerate, listing the locals and struct fields it copies out covers only
  what the code names. Runtime state set up on first use survives too, wherever that
  first use happened: a global table, a lazily built cache, a map that grows. For each
  arena, list what the code inside it can touch for the first time, reading the runtime
  (`vlib/builtin`, `os`, the closure runtime) rather than only the modules the diff
  imports. A capturing closure, a first `go`/`spawn`, or a first lazy init inside the
  arena each need an answer. Then test in the mode that unmaps freed memory
  (`-d prealloc_no_recycle`), in a fresh process that has not already set such state up:
  a test binary that ran other tests first, and `MallocScribble`, which does not touch
  mmap blocks, both hide this. Missed twice by `/vreview` on graphify#157 (found by
  `/adversarial-review` round 1, 2026-11-03): `resolve_edges`' `world_build`, the first
  capturing closure of an extract, set up V's `g_closure` table inside `resolve_arena`.
  The artifact listed every copied value, and the `__global` grep covered only the
  compiler modules a worker imports, so the table was left dangling for the next closure
  to write through, and four copies of `vlib/v` segfaulted. Regression test:
  `test_a_prealloc_extract_uses_nothing_it_has_freed` (signal 11 before `a4cdb56`).

### Angle E — Protocol / RFC compliance (H2 and QUIC)
**Requirements-driven, not diff-driven.** A diff-driven review cannot find a
*missing* MUST — an absent requirement produces no diff to react to. For HTTP/2
changes, walk the standing conformance matrix at
`${CLAUDE_PLUGIN_ROOT}/skills/code-review/h2_conformance_matrix.md` for the area touched, not
just the changed lines. It maps every RFC 9113 / 7541 normative requirement to a
`file:line` or commit (CONFORMS / GAP / ADVISORY). A new MUST you discover → add a
GAP row, then close it (fix + detector + test) and flip it to CONFORMS. This is
the proactive complement to the reactive miss corpus; the audit that created it
(2026-06-26) found gaps G1/G2/G4 that no external review had flagged.

For `vlib/net/quic/` changes, walk `${CLAUDE_PLUGIN_ROOT}/skills/code-review/
quic_conformance_matrix.md` the same way — it maps RFC 9000/9001/8446/7301
normative requirements to file:line for the QUIC transport and QUIC-scoped
TLS 1.3 handshake. **This file replaces the "write a checklist before reading
the diff" advice this section used to give for any new protocol integration
(the old G8 note below described that ad-hoc technique).** The ad-hoc version
was tried on vlang/v#27680's own full-file holistic review and it STILL missed
the Fixed Bit check (RFC 9000 §17.2/§17.3.1 — one sentence, easy to state, easy
to forget mid-review) — a third Codex round caught it after the ad-hoc
checklist-in-your-head pass had already run. A standing, maintained file you
walk row-by-row does not depend on recalling every MUST from memory while also
reading a diff; that's the entire lesson H2's matrix already encoded and QUIC's
lacked until this file existed (2026-07-26). When `quic_conformance_matrix.md`
itself doesn't yet cover the area touched (packet protection, streams, loss
detection — later phases not yet on the matrix), fall back to the old
technique (write the checklist by hand from the relevant RFC section) but ALSO
add the new section to the matrix file itself once you've done that work, so
the next review of that area doesn't have to re-derive it from scratch again.

**This is NOT optional advisory text — it is a required step of the review,
same weight as running the test suite, whenever a `vlib/net/quic/` file being
reviewed is not yet in the matrix's own "Files:" list.** Concretely missed on
vlang/v#28083 (net.quic Phase 9, `conn.v`): this exact instruction already
existed in this paragraph, unchanged, the entire time `conn.v` was being
reviewed across MULTIPLE separate `/vreview` invocations that session — and
was skipped every single time, because each invocation was scoped reactively
("check this one finding," "review this specific diff") rather than as a full
canonical pass that would reach this instruction. The result: two real
security gaps (RFC 9000 §17.2.2.1/§7.2 discarded-key and destination-CID
rejection) were found by an EXTERNAL reviewer instead, and a third
(source-CID consistency, RFC 9000 §7.2) was still sitting there unfound until
someone finally executed this exact instruction properly — see
`quic_conformance_matrix.md`'s own "Connection-level state machine" section
for the full writeup. **A narrowly-scoped review invocation does not exempt
you from this step if the file under review has no matrix section** — either
do the RFC-text audit and add the section as part of THAT invocation, or
explicitly state in the review's output that this step was skipped and why,
so the gap is visible rather than silently repeated.

**Artifact: matrix rows checked.** For any H2 or QUIC change, list the
matrix rows walked: `row (requirement) — file:line or commit — status
(CONFORMS/GAP/ADVISORY)`. Include rows confirmed unaffected by this diff,
not only rows touched by it — the matrix's value is in the walk being
exhaustive for the area, not just diff-adjacent. If the diff touches no
H2/QUIC code, state "N/A — no H2/QUIC changes in this diff."

**A diff that introduces a brand-new frame/message TYPE has, by
definition, zero existing matrix rows for it — that is not a reason to
skip the walk, it is the strongest possible trigger for it.** Adding a new
`parse_x_frame`/`encode_x_frame` pair is exactly the "quic_conformance_
matrix.md doesn't yet cover the area touched" case this section already
names as requiring a new section to be added as part of THIS review, not
deferred. For every new frame type, before trusting any hand-written test
as coverage: pull the RFC section defining its wire format and enumerate
EVERY field, in two passes — (1) every FIXED-length field needs an
explicit length/truncation check with the RFC's own error code
(`FRAME_ENCODING_ERROR` for a malformed QUIC frame) BEFORE it is read, not
inferred from "the varint decoder already bounds things"; (2) every field
with a stated value CONSTRAINT (MUST NOT be zero, MUST NOT exceed N) needs
its own rejection, independent of the length check. Missed on vlang/v#28406
(external review, 2026-09-07): this session added five new QUIC frame
parsers (NEW_TOKEN, NEW_CONNECTION_ID, RETIRE_CONNECTION_ID, PATH_CHALLENGE,
PATH_RESPONSE) in one PR; external review subsequently found EVERY one of
them missing at least one of these two checks — NEW_TOKEN accepted a
zero-length token (RFC 9000 §19.7 says MUST NOT be empty) and even had a
regression test LOCKING IN the wrong behavior
(`test_new_token_frame_accepts_zero_length_token`); NEW_CONNECTION_ID's
CID/reset-token/sequence-number/retire-prior-to/length fields and RETIRE_
CONNECTION_ID's sequence-number field all lacked truncation checks; none
of the five ever got a `quic_conformance_matrix.md` row before shipping.
A test asserting the HAPPY-PATH round-trip works is not evidence the
malformed-input paths were considered — write the matrix row (or at least
the RFC-field enumeration) BEFORE writing the parser's tests, not after,
so "what does a truncated/zero/oversized wire value do here" is asked for
every field once, up front, rather than rediscovered field-by-field across
a dozen separate external-review rounds.
**A third pass, for the HANDLER, not the parser (rev 114):** every field
with an effect is tested on every path the handler can take for it, the
"already known / retransmission" path included, and a matrix row is marked
CONFORMS only when its test covers each of those paths. Missed on
vlang/v#31596 (maintainer review of `955a334fbc`): the Retire Prior To row
was CONFORMS on a test where the increase came with a new sequence number;
a repeat of a known sequence with a higher Retire Prior To was dropped by a
"retransmission" early return (see Angle A, "A repeat check that compares
some fields still applies the others").
**A frame the diff sends gets a §13.3 row, and a MUST is never ADVISORY
(rev 116):** for every frame type the diff starts sending, add a matrix row
quoting what RFC 9000 §13.3 says happens when the packet carrying it is lost
(sent again, sent again with current values, or never sent again as for
PATH_RESPONSE), and give that row a test that declares the packet lost by
each loss path (an ACK of later packets, and the loss timer). A matrix row
or code comment that calls a missing MUST a "known limitation", "deferred"
or ADVISORY is a GAP: the label decides nothing (Angle H, "Does a 'this is
out of scope' note actually name what it exempts"). Missed on vlang/v#31596
(maintainer review of `407433ba5a`, 2026-11-21): RETIRE_CONNECTION_ID frames
were cleared from their queue once built and never sent again after loss;
the matrix row read "Known limitation ... ADVISORY" and
`drain_pending_cid_and_path_frames` said "no general retransmission of lost
frames yet". The same row label also hid the client's lost STREAM,
RESET_STREAM, MAX_DATA, MAX_STREAM_DATA and STREAMS_BLOCKED frames (now a GAP
row).
**A condition from RFC pseudocode is copied, not replaced by a stand-in
(rev 118):** when the diff implements an RFC's pseudocode (RFC 9002 Appendix
A, RFC 9204's encoder steps), write one row per condition the pseudocode
tests: its words quoted, the code expression that stands for it, and the
`file:line`. When the code reads a different quantity than the words name
(bytes in flight for "no ack-eliciting packets in flight", a count for "is
empty"), the row names an input where the two differ, or quotes the code that
makes them always equal. A GAP row of the matrix that names a function the
diff touches is one of these rows: its own wording is the predicate to
compare, and the row is closed only with the comparison written out. Missed
on branch `claude/quic-anti-deadlock-pto` (adversarial round 1, 2026-11-22,
confirmed 12 of 12 refuters): `next_timeout` armed the anti-deadlock timer
when `bytes_in_flight == 0`, but a client's ACK-only Initial is padded and so
in flight without being ack-eliciting; the timer then fired at time 0. The
matrix row it was fixing said "with nothing ack-eliciting in flight" and
named that ACK-only case, and the inline pass never compared the two.
**A call in RFC pseudocode happens at every place the RFC makes it
(rev 153):** when the code keeps its own copy of something an RFC procedure
computes or reads (a timestamp standing for `SetLossDetectionTimer()`'s
`now()`, a cached deadline, a flag one step raises), that copy stands in for
the call. Grep the pseudocode for every call of the procedure and write one
row per call site: the RFC section, and the `file:line` where the code updates
its copy, or the reason it never needs to (a server-only branch, a state this
endpoint never enters). A list of writers in a comment or doc is a claim, not
the list: build it from the RFC text. A matrix row marked CONFORMS before the
diff added the copy is checked again against the call it covers, because that
call did nothing in the code until the copy existed. Missed on vlang/v#32765
(medvednikov, review 6124464284, 2026-12-01, P2): `timer_set_at` stood for the
time of `SetLossDetectionTimer()` and was written at Appendix A.5, A.7 and A.9
but not at A.11. An ACK-only first Handshake packet discards the Initial keys
without moving it, so the anti-deadlock probe kept counting from the earlier
ACK and fired early. The field's doc comment listed three writers from memory,
and the matrix's A.11 row stayed CONFORMS for its byte and `pto_count` resets.

The specific H2 checks below are the high-frequency subset:

For changes to HTTP/2 code, check RFC 7540 requirements that are easy to miss in
incremental review:
- **Flow control:** Are send/receive windows bounded to `[0, 2^31-1]`? Does a
  SETTINGS `INITIAL_WINDOW_SIZE` delta that would push any stream window past
  `2^31-1` trigger `FLOW_CONTROL_ERROR` before being applied?
- **WINDOW_UPDATE zero-increment error scope (RFC 7540 §6.9):** A zero-increment
  frame on `stream_id == 0` is a *connection* error (PROTOCOL_ERROR → GOAWAY). A
  zero-increment on `stream_id != 0` is a *stream* error (RST_STREAM on that
  stream), NOT a connection error. For streams the receiver does not track (no entry
  in a stream map, or a single-stream client that only owns one active id), a
  zero-increment frame is silently ignored rather than killing the connection. Check:
  the `inc == 0` guard must live INSIDE the `stream_id == 0` / `stream_id != 0`
  branches, never in a single check that fires before the dispatch. Caught in h2_conn.v
  after commit 42da3499ee: the guard fired before the branch, so a zero-increment on
  an untracked stream fatally killed the connection.
- **Validate-before-mutate in SETTINGS handlers:** When a SETTINGS value triggers
  both a validation check AND a state mutation, compute ALL new values into locals
  first, verify ALL constraints, THEN commit mutations. Never write to a shared field
  before a guard that may `return error` — on the error path, the caller sees a
  half-updated connection with inconsistent state and may retry on it. The canonical
  miss (h2_conn.v `apply_settings`): `peer.initial_window_size` and
  `stream_send_window` were both written before the delta-overflow guard; a
  catch-and-retry caller then called `do()` again on a connection whose
  `initial_window_size` still held the rejected (large) value, giving the new stream
  an overflow-magnitude send window.
- **Frame ordering:** Can any control frame (SETTINGS ACK, PING ACK) be emitted
  before the client connection preface? After a GOAWAY?
- **State machine:** Can a stream ID be reused or exceed `0x7fff_ffff`? Is
  `RST_STREAM` with `REFUSED_STREAM` treated as retryable?
- **Stream-state classifier keyed on a monotonic counter must test id PARITY:**
  A server tracks `last_stream_id` for *client*-initiated (odd) ids only. Any
  classifier that decides idle-vs-closed by `id <= last_stream_id` alone is wrong
  for the *other* parity: a never-opened EVEN (server-initiated) id below the
  counter is still **idle**, not closed — a frame on it is a connection
  PROTOCOL_ERROR (RFC 9113 §5.1), not STREAM_CLOSED / silently-ignored. "Closed"
  must be `id & 1 == 1 && id <= last_stream_id`. Missed on #27589
  (`classify_stream` had no `& 1` guard). Run the mechanical detector — do not
  eyeball: `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_stream_state_even_idle.v <file>`
  (flags a `classify_stream` returning `.closed` with no parity guard; exit 1 on
  `e97d398e02`, exit 0 after fix). General lesson: a counter advances over only one
  peer's id space, so "below the counter" still contains never-opened ids of the
  opposite parity.
- **Error handling:** On a connection error, are all in-flight streams woken with
  an appropriate error before the reader exits? Are non-idempotent requests whose
  HEADERS may have been delivered marked non-retryable?
- **Preface ordering:** Does the connection preface (magic + SETTINGS) always
  arrive before any stream frame or ACK from the client?
- **Flow-control credit gate — `flow_size` not `data.len` (padding miss):** In
  every DATA frame handler, `send_window_update` and `conn_recv_window` debits/
  credits MUST be conditioned on `frame.flow_size > 0` and use `frame.flow_size`
  as the amount — NOT `frame.data.len`. `flow_size` is the full wire payload
  (padding included); `data.len` is the stripped body (padding excluded). A
  padding-only DATA frame has `data.len == 0` but `flow_size > 0`; gating on
  `data.len` silently skips window credit for those bytes, permanently shrinking
  the receive window and eventually stalling unrelated streams. Run the mechanical
  detector — do **not** eyeball:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_padding_credit.v <file>`.
  Missed on #27413: H2Conn and H2ServerConn wrapped correct `flow_size` update
  calls inside `if frame.data.len > 0 { }`, so padding-only frames leaked window.
- **HPACK direction — `SETTINGS_HEADER_TABLE_SIZE` constrains the encoder:**
  When a SETTINGS frame from the peer contains `SETTINGS_HEADER_TABLE_SIZE`, it
  limits the dynamic table our *encoder* may use for outgoing request headers
  (RFC 7541 §6.3 / RFC 7540 §6.5.2). It does NOT constrain our *decoder*, which
  handles incoming response headers. Check: every handler for this setting must
  (a) call `encoder.dyn_table.set_max_size(n)` to evict entries exceeding the new
  limit immediately, AND (b) schedule a Dynamic Table Size Update prefix (5-bit
  integer, high_bits=`0x20`) to be emitted at the start of the next header block
  (`encoder.pending_max_table_size = n`) — omitting (b) desyncs the peer's decoder
  even when (a) is present. Do NOT update `decoder.set_max_dynamic_size()` here.
  Missed on #27413 commit 37f86172ff: the SETTINGS handler called
  `c.decoder.set_max_dynamic_size(st.value)` — backwards. A server setting this to
  0 silently broke HPACK response decoding when entries were later referenced under
  a table the decoder had no longer stored.
- **Body completeness — validate content-length at END_STREAM:** If a response
  header `content-length` is present, the body bytes delivered by the peer MUST
  equal that declared length when END_STREAM arrives. Any code path that returns
  the response object after `ended == true` without comparing `body_so_far` to
  `body_expected` silently delivers truncated (or overlong) bodies as success.
  Check: at every early-return on `ended`, either there is no content-length
  (`body_expected == 0`) or `body_so_far == body_expected`. Missed on #27413
  commit 0aa2c8d543: `wait_response` returned `resp` on `ended && got_headers`
  with no length check, so a server that sent END_STREAM prematurely produced a
  silent partial body.
- **1xx informational responses — do not latch `headers_done` early:** HTTP/2
  permits a server to send one or more 1xx HEADERS frames (100 Continue, 103 Early
  Hints) before the final non-1xx response HEADERS. Any code that sets a "headers
  received" flag (e.g. `headers_done`, `got_headers`) on the *first* HEADERS frame
  will treat the final 200/40x response as trailers, and the caller receives the
  wrong status. Rule: only set `headers_done`/`got_headers` when `:status >= 200`.
  For `1 ≤ status < 200`, re-wait for another HEADERS block. Missed on #27413
  commit 0aa2c8d543: `on_response_headers` set `s.headers_done = true`
  unconditionally on the first HEADERS block; `wait_response` latched `got_headers`
  on that first 1xx, then when the final 200 HEADERS arrived it fell into the
  trailers path and was silently discarded.
- **Trailer-field scope for `content-length`:** HEADERS frame processing loops
  that handle both initial response headers and trailers must guard `content-length`
  (and other "response body sizing" fields) with `!got_headers` — i.e. only apply
  these fields from the FIRST non-1xx HEADERS block. A `content-length` field
  appearing in a trailer HEADERS frame (second HEADERS after DATA, `got_headers`
  already true) must NOT overwrite `body_expected` or `has_content_length`. If it
  does, the body-completeness check at stream end compares the full body against the
  trailer's content-length (likely 0 or unrelated), producing a spurious truncation
  error on a fully-received response. Caught in h2_conn.v after commit 42da3499ee.
- **Upload half-close after early final response:** When a server sends a final
  response HEADERS with END_STREAM while the client is still uploading a large body
  (flow-control blocked), the server's END_STREAM closes only the server-to-client
  half of the HTTP/2 stream. The client upload half is still open from the server's
  perspective — the server keeps the stream counted against
  `SETTINGS_MAX_CONCURRENT_STREAMS` until the client closes it. Any code path that
  detects `server_ended` and returns without either (a) sending RST_STREAM or
  (b) sending the remaining DATA with END_STREAM causes a stream slot leak on the
  server, eventually causing REFUSED_STREAM or connection stalls. Missed on #27413
  commit 85267dd17b: `send_body_on_stream` returned cleanly on `server_ended`
  without RST_STREAM, so the server held the stream open indefinitely.
- **An older version's valid message, and a message with two faults (rev 205).** For code that
  reads the first message of a protocol that has versions, build one message that was valid in each
  earlier version the specification names, from that version's own text: without the fields it did
  not have, with the values it allowed and the new version forbids. Where the version is not
  supported, each is refused with the error the specification names for that, not with the error of
  some other check. Then take every two checks that give different errors and stand one after the
  other, and send one input that fails both. The row quotes which error the specification asks for
  and shows the one that came out; a check that runs before the version is known is the usual cause.
  Missed on vlang/v branch `claude/quic-tls-server-handshake` (adversarial round 1, 2026-12-18, 2 of
  3 refuters): a ClientHello from before TLS 1.3 got decode_error when it had no extensions,
  illegal_parameter when it offered compression, and unexpected_message when it had a session ID,
  never protocol_version. The tests changed one field of a TLS 1.3 message at a time.
- **A moved check lists every pair it re-orders, each run on base and head (rev 217).** When a
  diff moves a check before or behind others (a refusal put after a parser, a parse lifted into
  the caller), cross it with every check of the function's exit list, whatever its topic (a cipher
  suite against a malformed version list): one input per pair that fails both, run on the base
  build and on head, written as an Order pairs row (rev 210). The pairs come from the exit list,
  not from the tests or from the checks that look related. A pair whose error differs is a row of
  the table the commit message or PR body holds. A pair that table does not hold is a finding even
  when both builds refuse; "intended by the message" quotes the sentence that lists that pair.
  Missed on vlang/v PR 38423 (adversarial round 1, 2026-12-28, 10 confirmed, 3 from the regress
  lens): the session-ID refusal moved behind the extension parsing; a blind pass ran two pairs
  (a session ID with a repeated extension, with a cut-off body), called them intended, and never
  tried an unsupported suite with an odd version list (base: handshake_failure, head: decode_error).

### Angle F — Concurrency / race matrix

**This angle produces three required matrices, not a prose impression.** A
race-review claim like "looks safe" or "I checked the locking" isn't
auditable — a second reader has no way to tell whether it was actually
enumerated or eyeballed. A filled-in table is: every row is either right or
wrong, checkable by anyone who reads the code, the same shift Angle E made
by replacing a from-memory protocol checklist with a maintained matrix.

**Matrix 1 — Shared-state matrix** (`shared field → readers → writers →
lock`): for every shared field/data structure touched by the diff, one row
naming every reader, every writer, and the lock declared to guard it. A
reader/writer pair not separated by that lock is a Matrix-1 finding.

**Matrix 2 — Wait/wake matrix** (`wait predicate → all mutators →
wake/broadcast path`): for every condition-variable wait predicate in the
file (`for !cond { cv.wait() }`), one row listing every variable in the
predicate, every code path that mutates ANY of them (full-file, not just
the diff), and whether each mutator's path actually reaches a
`cv.broadcast()`/`cv.signal()` call. A mutator with no wake path is a
permanent-hang finding — see the "Condition-variable liveness" bullet below
for the full technique and three historical instances.

**Matrix 3 — Lock-scope commit matrix** (`action sized under lock →
committed under same protection?`): for every place a value, capacity
check, or decision is computed WHILE a lock is held, one row naming that
action and whether the corresponding mutation/commit happens under the
SAME critical section — or whether the lock is released in between (a
TOCTOU gap). This is the general shape behind the singleflight-registration
TOCTOU, the wmu→fmu recheck-completeness gap, and the partial-guard-miss
bullets below: something is decided under protection, then acted on after
that protection lapsed.
**Take Matrix 3's rows from the reads, not from the locks (rev 107).** A row
for each lock the code takes misses every decision made under none. Grep the
changed functions for each read of shared state that a later action depends
on (a folder listing, `stat`, `exists`, `real_path`, a file or record read,
a map shared across threads) and give each its own row: what may change it
between the read and the action (another process, another account, a second
copy of this same program), and what the action does then. Order matters
inside one row: an identity taken after the listing it guards misses a swap
in between. A removal that fails because a concurrent copy removed it first
is a row too, and the row follows the action into the library call: a
recursive delete (`rmdir_all`, `rm -r`) lists and removes children one by
one and fails on the first child another copy removed, so an `exists` check
before it decides nothing. A row whose result is that the program loses or
removes something the change exists to protect (a live build, a held lock, a
user's data) is a finding even where base behaved the same: "same as base"
excuses a regression check, not the change's own promise. Report it, or
disclose it in the docs as a limit. Missed on vlang/v#31848 (adversarial rounds 3 to 5, 2026-11-11,
6 findings): rows named the record lock and the build locks; the folder
listing, the folder identity taken after it, and a root created after the
walk had no row, and two concurrent wipes failed each other with ENOENT.
**Run the second copy with `vprobe race` (rev 107, hard rule 4).** Every read
row that names a second copy of the program, or another process, gets a run:
the matrix's spec with `copies` and `rounds`, plus an `actor` command for the
third party a row names (a build that creates or moves a folder). A round
where a copy of the head build fails, or where the final tree differs from
the one a single copy leaves, is a finding or a disclosed limit, also when
base fails more often. The report also counts the actor's own failures: a
build that fails beside the wipe is the row's result as much as a failing
wipe. A race the rounds did not hit is not shown absent: hold its window open.
**Hold a narrow window open (rev 107, hard rule 4).** For a read row whose
window timing cannot hit (a listing, then an identity or a check, then the
action), put a pause at the row's line and let the other party act in it. In
the `race` spec: `edits` with the file (in a scratch copy of the tree), the
line, the text on it and the same text with `{pause}` in front; `build` with
the command that builds the program from that copy, and `head` naming what it
builds; `in_pause` with the command the other party would run in that window
(the rename, the new folder, the second writer); `copies` 1. The probe builds
the program with the pause, restores the source, runs `in_pause` when the
program stops there, and prints what the program printed afterwards and how
the final tree differs from an undisturbed run. A round where the program
never stopped at the pause is printed as NOT MEASURED, and the probe exits 1:
the pause is on a line that run did not reach. Compare both with what the
docs and comments promise for that case. `{pause}` is V code; for another
language write the two statements yourself (create the `at_pause` file in
`work`, wait for `go_on`). One pause per row: the gap between a listing and
the identity taken for it, between a check and the act it guards, between
two passes over one folder.
**A read row's parties come from a grep, the program's own first (rev 108).**
Rows written from memory name the parties a threat model suggests (another
account, a second copy) and miss the program itself. For each read row, grep
the codebase for every path that creates, renames, replaces or removes the
object the row looks at (`os.rename`, `mkdir`, `symlink`, `rm`, `rmdir` on that
path or on what builds it), and name each one as a party. The work the change
protects comes first: a build is a writer of the very folders a wipe keeps for
it. Two shapes always get their own row and their own pause:
- **An identity taken once and used later** (a resolved path, a listing, an
  inode captured when the run starts): the row says what the action does when
  the object at that path changes kind during the run, such as a link replaced
  by a real folder, or a folder moved aside and made again. Keep where the
  object lies as well as what it resolved to.
- **A look that picks between a protected way and a generic, destructive one**
  (`is_dir`, `lstat`, an item's kind, and then a recursive removal by name): the
  object can change between the look and the act, so the act must not depend on
  the look. Open first, and decide from what was opened. A fallback must never
  reach a recursive removal by name. `detect_look_then_recursive_remove` lists
  this shape in any function that also opens folders.
A window that an earlier pass named, even as a limit, stays a row until the
PR text discloses it. A limit that drops out of the record is a finding.
Missed on vlang/v#31848 (maintainer review of `9ea0bfa719`, 2026-11-14, two
[P2]). The wipe kept only the resolved path of each known tool cache folder.
So when a build replaced the default `<VTMP>/tools` link by a real folder, the
VTMP pass removed that build. A known folder seen as missing during a build's
rename-and-recreate fell through to `remove_tree` by name, which removed the
new folder's build. The pass had three read rows written from memory, and the
only parties were another account and a second wipe. An earlier pass had
named the `item()`-to-removal window as a limit, but the PR never disclosed
it, and no pause ever sat at that look.
**A writer is a sequence of steps, and only some of them are protected (rev 109).**
The protection a writer relies on (a lock, an open handle) starts at one of its
steps. Every step before it is unprotected. List each writer's steps in order,
mark where the protection starts, and give every earlier step its own row
against every action the reviewed code takes, removing an empty folder
included. The pause goes at the act itself, and a fallback branch that looks
again before it acts is its own look and act, with its own pause. In a race
row, also read what each copy prints against the final tree, not only its exit
status: a message that names a cause ("a build moved it aside") is a claim
about who acted. Missed on vlang/v#31848 (adversarial round 6, 2026-11-14,
after the rev 108 rule was applied): a build makes its tool cache folder and
only later creates its lock file, and a wipe in that gap removed the empty
folder, so the build failed. When two wipes ran at once, one printed that a
build had moved the folder aside. The only pause in `wipe_item` sat before the
open, so the removal in the fallback branch was never held open.

**The race report pairs the lines with the tree (rev 110).** `vprobe race` lists
every line that one copy alone never prints, in the rounds that end with the
tree one copy alone leaves, and exits 1 for them. Give each such line a
disposition: it says something was kept, skipped or failed, and the final tree
does not show it. Missed on vlang/v#31848 (adversarial round 7, 2026-11-14):
the sentence above already asked for this reading. The last race report held
`was wiped, except for the tools another process has locked right now: vfake`
next to "0/20 rounds differ", and nobody paired the two; the other wipe had
removed those entries.

**The program's own earlier passes are a party, and a set worked out again forgets (rev
119).** A program that runs in passes (a tools pass, then one over VTMP, then one over
V3CACHE) changes, in an early pass, what a later pass looks up. For every place a later pass
knows by a lookup (where a link leads, a real path, the listing of a parent), list every
earlier pass that removes, replaces or makes an object on the way to it, and give each pass
selection that runs both (the default run, two selectors together) a row, with a pause
between the passes. A fix that works such a set out again at each use must also keep what
the earlier uses knew. On Windows, where the folder the code holds is only a path, the rev 108
look-then-act rows run there too, with a junction swapped in after the look. Missed on
vlang/v#31848 (adversarial rounds 9 and 10, 2026-11-20, 6 findings): round 9 found the rev 108
shape one level down, a known folder inside a link that a build replaces, and on Windows a
junction swapped in after the path check. The round 9 fix worked the known set out again on
every pass, and round 10 found four ways it then forgot a folder: behind the default
`<VTMP>/tools` link the wipe's own tools pass removes, behind a setting link a build moves
aside, and through a `..` after a link that an earlier step removed. The read rows named builds
and a second wipe, never the run's own earlier pass.

**Artifact: concurrency matrices.** All three tables above, one set per
diff. State "none" for a matrix with no applicable rows (e.g. a diff with
no condition variables gets "none" for Matrix 2) rather than omitting it —
an omitted matrix and a genuinely empty one must not look the same.

**Run the race detector on the tests the concurrent code reaches (rev 95).** When the
diff touches threads, locks, channels, atomics or a field shared between threads, run
`v -race test <the test files that exercise the changed code>` and record the command,
the exit code and the races reported. `-race` builds with ThreadSanitizer. A test file
that hits a data race is marked `FAIL` even when its asserts pass, the runner exits 1, and
the output holds `WARNING: ThreadSanitizer: data race` with the V `file:line` of both
accesses (a race-built program run directly exits 66 instead). Read the output for that
warning rather than trusting the exit code, since a plain test failure also exits 1. Each
race is a Matrix 1 candidate, triaged like any other. It builds only on Linux, macOS,
FreeBSD and NetBSD; native Windows refuses (`` `-race` is not supported on windows/amd64 ``),
and so does Clang itself (`-fsanitize=thread` is unsupported for both the windows-gnu and
windows-msvc targets), so on Windows run it in WSL
(`wsl -e bash -lc 'cd <checkout> && v -race test <files>'`) with a `v` built from the same
commit as the checkout (compare `v version`). State its limits with the result: it finds
only races the run actually interleaves, so a clean run does not clear Matrix 1; it cannot
see a missed or late wake, or a TOCTOU across a released lock, so Matrices 2 and 3 stay
manual; race builds drop the GC and `-prealloc`, so code that depends on them runs
differently; and code behind `$if windows` (SChannel, Win32 threading) never runs in WSL,
so list it as not race-checked rather than covered. Checked 2026-11-07 in WSL: a test whose
two threads do an unguarded `c.n++` was marked FAIL with exit 1 and both stacks at the
increment; the same program built and run directly exited 66; native Windows refused it.

**Artifact: race detector run.** The command, where it ran, the exit code and the races
reported; or "N/A — no concurrent code in this diff"; or "not run — reason".

For each shared data structure touched by the diff, enumerate every writer and
every reader. For each writer/reader pair, verify they are always separated by the
declared lock. Pay special attention to:
- **Lock-nesting vs sequential — verify before claiming:** Before surfacing a
  "lock A held while B acquired" candidate, scan the actual code between the
  `A.lock()` and `B.lock()` calls for an `A.unlock()`. If an `A.unlock()`
  appears between the two, the acquisitions are *sequential* (no overlap) — drop
  the candidate. Only surface lock-order candidates where both locks demonstrably
  overlap (A.lock() … B.lock() … with no intervening A.unlock()). False-positive
  example: two `lock()` calls six lines apart with an `unlock()` at line N+9
  — looks nested on a fast scan, is sequential on careful reading.
- Fields updated by the reader goroutine and read by request goroutines
- Fields set on one goroutine's error path and checked on another's happy path
- **Condition-variable liveness (wake invariant) — fills Matrix 2:** For each condition variable
  in the file, find its wait predicate (`for !cond { cv.wait() }`). Enumerate
  ALL variables in that predicate — not just the ones the diff touches. Every
  code path that modifies ANY of those variables MUST call `cv.broadcast()` or
  `cv.signal()`. This is a full-file check, not just a diff check: credit returned
  to `c.send_window`, a flag like `s.send_dead` set to true, or `s.ended` set to
  true are all predicate modifications that require a broadcast. Missed cases
  on #27413:
  - `send_window += excess` in `send_body_on_stream` recheck block without
    `fcv.broadcast()` — upload goroutines in `fcv.wait()` stayed blocked
    forever (commit 90e221f6e4, caught by detector).
  - Final response `on_response_headers` set `s.headers_done` and called
    `s.cv.signal()` but did NOT call `c.fcv.broadcast()` — upload goroutines
    blocked in `fcv.wait()` on `s.send_dead` never woke when the server sent
    an early final response with END_STREAM (commit dc488c9965).
  - RST_STREAM handler signaled `s.cv` and called `s.fail()` but did NOT call
    `c.fcv.broadcast()` — upload goroutines blocked in `fcv.wait()` on
    `s.send_dead` never woke when the server reset the stream (commit 4390e1773f).
  Run the mechanical detector for the send_window case:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_missing_fcv_broadcast.v <file>` (for a past revision: `run_detectors.v --at <rev> <file>`)
  (exits 1 if `send_window += excess` appears in `send_body_on_stream` without
  `fcv.broadcast()` before the following `fmu.unlock()`). For the broader check,
  list the full predicate of every `cv.wait()` call in the file and verify every
  modifier of each predicate variable calls broadcast. Connection-death paths must
  also broadcast (covered under goroutine lifecycle above).
- **Singleflight wake timing (broadcasts, but too late):** the cv-liveness check
  above only asks "does every path eventually wake waiters" — a coordinator that
  does `unshareable_work(); wake()` instead of `wake(); unshareable_work()` passes
  that check every time (it DOES broadcast) while still head-of-line-blocking
  every waiter behind however long the unshareable work takes. Separately ask:
  once the FACT a waiter's own branch depends on is known (e.g. "this origin
  speaks h1, not h2"), is the wake positioned immediately after that fact is
  settled, or after some ADDITIONAL work that only this caller — not the waiters
  — actually needs? A resource that cannot be shared across concurrent callers
  (an HTTP/1.1 connection mid-exchange) should never be the reason waiters keep
  sleeping once the routing decision they need is already final. Missed on
  vlang/v#27643 (Codex P2, pullrequestreview-4631763931): `h2_dial_and_do`'s
  h1-fallback branch delayed `call.cv.broadcast()` until after ITS OWN
  `conn.exchange()` fully completed (a round-3 choice to let one waiter reuse the
  connection), serializing unrelated concurrent requests behind one response —
  a regression from ordinary h1 pooling, where concurrent first-time callers to a
  fresh origin dial independently (RFC 9112 §9.4 names this exact failure mode as
  the reason multiple connections exist). No mechanical detector: whether a wake
  is positioned "early enough" requires knowing what the waiter's post-wake branch
  depends on, which is a semantic question — trace it by hand for every
  singleflight/coordinator pattern the diff touches.
- **Singleflight registration TOCTOU across a caller/callee boundary — a Matrix 3 instance:** the
  existing lock-scope TOCTOU bullets below all look for a gap WITHIN one function
  between reading shared state and acting on it. A distinct shape: function A
  checks shared state under a lock, releases it, then calls function B, which
  independently checks a DIFFERENT piece of shared state (e.g. "is anyone
  currently registering a new resource for this key") before committing to
  expensive/exclusive work (a new handshake, a new singleflight coordinator). If
  B's check doesn't ALSO re-verify the state A originally checked, a state change
  in the window between A's check and B's entry is invisible — B commits to
  redundant work and can orphan whatever just won the race. Missed on
  vlang/v#27643 (Codex P2, pullrequestreview-4631763931): `h2_round_trip` checked
  `t.h2_conns[key]` under a lock it released before calling `h2_dial_and_do`,
  which only checked `t.dialing[key]` — a concurrent dial that finished in that
  window went undetected, causing a redundant handshake and an orphaned
  connection. Fix: the callee rechecks the CALLER's original state under its own
  fresh lock before committing. Ask, for any fast-path/slow-path split across two
  functions: does the slow path re-verify everything the fast path already ruled
  out, or does it trust a now-stale snapshot?
- **An unlocked early return is a decision too (rev 102) — a Matrix 3 instance.** In a
  check, lock, re-check pattern the first check can return without ever taking the lock. List
  every writer that can remove what that check saw (a compaction, a prune, a rewrite that drops
  entries it cannot verify yet) and confirm the early return cannot skip a write the caller
  needs; if one can, take the lock first. Give the early return its own Matrix 3 row, not only
  the locked commit path. Missed on vlang/v#31848 (adversarial round 1, 2026-11-08, 3
  findings): `register_tool_cache_root` returned when an unlocked read already listed the root,
  while a concurrent `record_tool_cache_scan` held the lock and was dropping that root because
  its folder did not exist yet; the second registration added to close exactly that window
  took the same early return.
- **Transport / external-object thread-safety:** When the design calls a shared
  external object (a socket, a TLS `SSL*`, a DB handle, a C library) from more than
  one thread — e.g. a reader thread in `read()` while request threads `write()` —
  do NOT assume the object is full-duplex-safe. Raw TCP sockets are; a TLS
  connection is NOT (one OpenSSL/mbedTLS `SSL*` must not be read and written
  simultaneously). For every backend that satisfies the transport interface, check
  its concurrency contract; if any isn't safe for the access pattern, the design
  needs a serialized/non-blocking I/O adapter (a naive single I/O mutex deadlocks a
  blocking reader). Missed on #27413: `H2MuxConn`'s reader/writer threads share one
  transport; safe for the test pipe and raw TCP, unsafe for `SSLConn`.
- **A socket-level readiness poll cannot see library-internal buffered data:**
  when a transport adapter wraps a library that can hold more decrypted/decoded
  data internally than one call hands back (mbedTLS/OpenSSL: `ssl_read`/`SSL_read`
  return at most the caller's buffer size per call; any remainder from an
  already-received TLS record stays buffered, needing no new socket bytes), an
  outer raw `select()`-style readiness poll run BEFORE the wrapped call is
  unsound: the socket can correctly report "nothing new" while the library
  already has data ready to hand back immediately. If the poll's timeout is
  propagated as the read's own result, a consumer that treats read timeouts as
  benign (a mux reader retrying) never drains the buffered data until unrelated
  new socket bytes arrive — or never. Fix: delete the outer poll and let the
  wrapped call's own internal bounded wait (its configured read_timeout) drive
  it — it always tries the non-blocking-in-effect buffered path first. Missed on
  #27643 (Codex P1, pullrequestreview-4626225521): `H2PooledTransport.read()`
  polled the socket before calling `SSLConn.read()`. Run
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_tls_read_precheck_poll.v <file>`
  (flags a `read(mut buf ...) !int` method on a struct wrapping `ssl.SSLConn`
  whose first data-availability check is an outer `wait_for_read()` before the
  wrapped `conn.read()` call).
- **Unbounded peer-controlled accumulation (DoS):** Enumerate every connection-
  level buffer, counter, or MAP the reader appends to / increments / inserts into
  per incoming frame (`<recv>.<field> <<`, `++`, `+=`, or `<recv>.<field>[...] =`,
  for ANY of the file's own mut receiver names, not just `c` — H3Conn's receiver
  is `h`). Each MUST have a size cap OR active pruning (a `.delete(` call for that
  field elsewhere in the file), or a peer exhausts memory / sets up a burst —
  precedent: `h2_max_recv_header_block` bounds the CONTINUATION buffer;
  `request_streams`/`request_decoders` are bounded by deletion, not a cap. Run the
  enumerate-and-verify aid (not a clean gate — it surfaces candidates; some are
  bounded by an admission limit, the protocol, or a cross-file check this
  single-file detector can't see):
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_unbounded_accum.v <file>`. For each
  accumulator with no cap, confirm it is bounded by other means; if it is
  peer-driven and not drained in-handler, it needs a cap. Missed on #27413:
  `pending_ping_acks`/`pending_settings_acks` grew unbounded while a peer held the
  connection pre-preface. Missed on #28129 (dead_request_streams, 2026-08-21, see
  reference/code-review-misses.md): the detector was scoped to H2 only (`^h2_.*\.v` in
  the batch runner's manifest — now `.*\.v`) AND hardcoded to receiver `c` with
  no map-assignment pattern, so it matched literally nothing in h3_conn.v; the
  SAME bug class had already been found and fixed twice in the same function, on
  the two fields sitting right next to the missed one — an inline comment
  rationalizing the miss ("deliberately left alone, it's tiny") is exactly the
  shape that suppresses a sibling-search re-check. When you fix an unbounded
  accumulator, grep the same struct's OTHER fields for the same growth pattern —
  don't stop at the one the finding named, especially if a neighbor has its own
  confident-sounding comment explaining why it's fine.
  **A `NO CAP FOUND` flag is cleared only by a bound on EVERY path, never by a
  partial cap or an in-code waiver.** Two dismissals that are both findings:
  (1) a cap keyed on a peer-chosen discriminator (frame type, stream type,
  setting ID) must name a bound for every value, unknown/grease values
  included; a cap on DATA/HEADERS only leaves every other type unbounded.
  (2) a comment such as "deliberately unbounded for v1" on a map keyed by
  pre-authentication input (source address, unvalidated connection ID) is a
  finding to report, not a waiver to accept. Missed twice on vlang/v#28164
  (Codex, reviewed commit `29a933e6c3`, rev 72), with the detector flagging both:
  `H3FrameDecoder.pending` capped only DATA/HEADERS, so any other frame type
  declaring a huge length buffered every byte; `H3Server.peer_by_str` stored
  every datagram's source address before QUIC routing and was never pruned.
- **A new pool/cache on an existing parent object must inherit ALL of that
  object's public capacity limits, not just its own new map:** when a diff
  adds a second pooled/cached resource alongside an existing one on the same
  parent (e.g. a second connection pool on `Transport`, next to the h1 pool),
  audit every one of the parent's documented capacity/lifetime knobs
  (`max_idle_conns`, `max_idle_conns_per_host`, `idle_timeout`) against the NEW
  structure individually — "it's tracked in its own separate map" does not
  exempt it from limits the parent's own contract already promises callers.
  Missed on vlang/v#27643 (Codex P2, pullrequestreview-4627654418): `h2_conns`
  (a new per-origin connection pool added alongside the existing `h1_idle`
  pool) had no eviction of its own, so a client touching many distinct h2
  origins accumulated one live TLS socket + reader thread per origin forever,
  ignoring `Transport.max_idle_conns` — a limit the h1 pool in the SAME
  `Transport` already enforces. Fix: an eviction helper mirroring the existing
  pool's own (only evicting a currently-idle entry, oldest-idle first),
  invoked from the same locked section that registers each new entry.
  **The general rule this instance is one case of, easy to miss when only the
  ORIGINAL gap (h2 had zero eviction) is what gets fixed:** a limit shared
  across sibling pools must be enforced SYMMETRICALLY — the CHECK that decides
  "are we over budget" and the ACTION that frees budget must reference the
  SAME set of pools. It is not enough for the check to be pool-complete
  (`total_idle_locked() + h2_conns.len` correctly counts both) if the action
  only ever acts on one of them. This is easy to miss on a re-touch of the
  same function because the check line reads correctly in isolation. Run
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_pool_cap_scope_symmetry.v
  vlib/net/http/transport.v` — do not eyeball this one either: on
  vlang/v#27643 round 4, the eviction helper that fixed the ORIGINAL gap
  still only ever evicted from `h2_conns` even after a budget filled
  entirely by `h1_idle`, and separately, `checkout()`'s `idle_timeout`
  expiry had no `h2_conns` equivalent at all — the SAME class of gap,
  caught by this detector, still open as of round 4 and finally fixed in
  round 5 (a separate `H2MuxConn.is_idle_expired`, checked in
  `h2_round_trip`'s own fast path — `checkout()` itself stays h1-only by
  design, since it returns `&H1PooledConn`; the detector still flags it
  when scoped to `transport.v` alone, but passes clean when scoped to
  `transport_h2.v`, confirming the sibling enforcement lives there).
  **A second, narrower dimension of the same "check vs action" symmetry,
  found in round 5 (Codex P3, pullrequestreview-4631763931):** even when a
  check correctly references BOTH pools, it must also apply the SAME
  ELIGIBILITY FILTER as the action for connections WITHIN one of those
  pools. `evict_oldest_idle_locked`'s cap check counted `h2_conns.len` —
  every h2 connection, busy or idle — while its own eviction scan two dozen
  lines below only ever considers entries with `active_streams == 0`. A
  busy h2 connection inflated the check's total without ever being
  something the scan could act on, so an unrelated genuinely-idle h1
  connection got evicted to "fix" a budget that was never actually over.
  Run `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_idle_cap_counts_busy_conns.v
  vlib/net/http/transport.v` (narrow, function-specific — flags a bare
  `h2_conns.len` in `evict_oldest_idle_locked`'s cap-check section). **A
  fix for this exact bug can ITSELF get the eligibility filter subtly
  wrong** — excluding a just-registered entry from the CHECK the same way
  it's excluded from CANDIDACY under-counts the pool (the entry still
  occupies a slot even though it can never be picked as its own victim);
  verify a fix like this against the FULL existing test suite, not just
  the one scenario the finding named.
- **A per-request watchdog/timer thread must be bounded by its OWN poll
  granularity, not just by the configured deadline:** when a diff spawns one
  background goroutine per request to enforce a caller-configured timeout, ask
  whether that goroutine's lifetime is bounded by the deadline alone (one bare
  `time.sleep(timeout)`) or by something shorter. If the deadline defaults to a
  large value (e.g. 30s) but most requests complete in milliseconds, "one
  thread per request" becomes "one thread per request lingering for the full
  deadline" under any sustained throughput — self-caught while reviewing the
  read-timeout enforcement fix for vlang/v#27643 (pullrequestreview-4627654418)
  before push. Fix: poll in short bounded steps, checking the request's
  completion state after each, so the watchdog exits shortly after the request
  actually finishes rather than always waiting out the configured timeout.
- **A network-wait timeout's clock must exclude non-network work that
  deliberately runs during its window:** when a watchdog/deadline is documented
  as bounding I/O wait time, but the design deliberately lets OTHER work (a
  caller-supplied callback, a downstream write, disk I/O) run concurrently or
  unlocked during that same window for an unrelated, legitimate reason (e.g. so
  a slow callback doesn't stall delivery to other consumers), ask: is that other
  work's duration excluded from the timeout's clock, or does the clock keep
  running through it? If the "since" timestamp the watchdog reads is only
  updated by network events (a frame arriving), any non-network work sharing
  that window gets silently counted against the network budget. Missed on
  vlang/v#27643 (Codex P2, pullrequestreview-4631763931): the h2 pooled-client
  response watchdog stayed armed while `wait_response()` ran a caller's
  `on_data` callback outside the stream lock — a callback slower than
  `read_timeout` got its stream falsely reset even though nothing was waiting
  on the network. Fix: a boolean flag set around the excluded work's span; the
  watchdog's "since" function reports "now" (clock paused) while the flag is
  true. **Testing note:** if the design's OTHER mechanisms (e.g. a reader thread
  that races ahead of a slow consumer by design) can independently satisfy the
  watchdog's exit condition before the timing bug would ever fire, a normal
  end-to-end test is a FALSE GUARD regardless of chosen delays — verify this by
  tracing what ELSE could make the watchdog exit cleanly before concluding a
  peer/timing-based repro will actually exercise the bug; a direct unit test of
  the clock-pausing mechanism itself may be the only reliable option.
- **Lock scope vs. committed action (TOCTOU):** When a lock is acquired to read a
  value that determines a frame size or write payload, the lock must remain held
  until the write completes — not just until the value is read. A lock released
  after reading but before writing creates a TOCTOU window: the value can be
  updated by another thread (under the same lock), the peer ACK'd, and the
  resulting frame may then violate a new protocol constraint. Ask: in any path
  where lock A is held to compute chunk/payload size, is lock A still held when
  the write lock (lock B) is acquired and the frame goes on the wire? If not, can
  the sizing value change between A.unlock() and B.lock()? Canonical missed pattern:
  `send_body_on_stream` read `peer_max_frame` under `fmu`, released `fmu`, then
  acquired `wmu` to write DATA — reader could shrink `peer_max_frame` + send
  SETTINGS ACK in the window, causing an oversized DATA frame after the peer
  started enforcing the new limit. Run the mechanical detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_fmu_scope.v <file>` (for a past revision: `run_detectors.v --at <rev> <file>`)
  (exits 1 if `c.fmu.unlock()` precedes `c.wmu.lock()+H2DataFrame` in
  `send_body_on_stream` with no intervening `return` or `fmu.lock()`).
- **wmu→fmu recheck completeness (all fmu-protected state) — a Matrix 3 instance:** When a `wmu→fmu`
  recheck block exists (a nested `fmu.lock()` taken while holding `wmu`), the
  block was added to handle ONE known race. Enumerate ALL reader-mutable
  fmu-protected state that can change in the same TOCTOU window — not just the
  field named in the comment. Common sources: `peer_max_frame` (SETTINGS_MAX_FRAME_SIZE),
  `s.send_window` (INITIAL_WINDOW_SIZE delta applied per-stream), connection flags.
  For each field: if the reader can change it between the outer `fmu.unlock()` and
  this inner `fmu.lock()`, it needs its own recheck guard. Missed on commit 42da3499ee:
  the `wmu→fmu` block in `send_body_on_stream` already handled `peer_max_frame` but
  not `s.send_window`; an INITIAL_WINDOW_SIZE reduction in the window drove
  `s.send_window` negative after the debit, causing DATA to exceed the peer's new
  stream window → FLOW_CONTROL_ERROR. Run the mechanical detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_initial_window_recheck.v <file>` (for a past revision: `run_detectors.v --at <rev> <file>`)
  (exits 1 if the wmu→fmu block in `send_body_on_stream` lacks an `s.send_window < 0`
  guard).
- **A reader-side recheck only closes a TOCTOU if the WRITER serializes too —
  check the SETTER's lock:** A re-read of shared state right before a "committed
  action" only helps if the re-read lock is held *until* the action, OR the writer
  of that state takes the lock the action is fenced by. The `peer_max_frame`
  senders re-read it under `fmu`, **release `fmu`**, then write the frame under
  `wmu` (held across both) — so the re-read only *minimises* the window (the
  comments admit "to minimise the TOCTOU window"). The residual race stayed open
  because the SETTER (`apply_peer_settings`'s `h2_settings_max_frame_size` arm)
  updated `peer_max_frame` under `fmu`-only: a lowered value could land in the
  `fmu`-release → write gap. So when you see a reader-side recheck guarding a write,
  trace the field's SETTER: does it hold the lock the writer holds across
  read→use (here `wmu`)? If the writer fences the action with lock A but the setter
  only takes lock B (used for the re-read), the A-fenced region still races — make
  the setter take lock A too (here: update `peer_max_frame` under `wmu`→`fmu`, like
  the `header_table_size` arm fences the HPACK encoder under `wmu`). Detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_peer_max_frame_wmu.v <file>` (exits 1 if
  the SETTINGS_MAX_FRAME_SIZE arm sets `peer_max_frame` without holding `wmu`).
  vlang/v#27413 discussion_r3474404838.
- **Pre-loop TOCTOU: fix the loop, fix the entry too — a Matrix 3 instance:** When a TOCTOU is fixed by
  adding per-iteration `lock/read/unlock` re-reads inside a loop, immediately ask:
  does the code BEFORE the loop entry use the same snapshot at the same vulnerable
  point? A loop fix scoped to "iterations 2…N" silently leaves "iteration 0" (the
  first write before the loop) with the original race. Canonical missed pattern
  (commit 42da3499ee): `send_header_block_locked` CONTINUATION loop was fixed with
  per-iteration `fmu.lock/read/unlock` re-reads — but the first multi-frame HEADERS
  write (immediately before the loop) still used the stale `max` snapshot from
  function entry. Run the mechanical detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_headers_max_reread.v <file>` (for a past revision: `run_detectors.v --at <rev> <file>`)
  (exits 1 if the first multi-frame HEADERS write in `send_header_block_locked` has
  no `fmu` re-read between the function-entry snapshot and the write).
- **Swallowed write-error windows:** For each `or {}` on a write/IO operation, ask:
  is there an admission gate (e.g. `shutting_down`, `closed`) that *should* be set
  when this write fails? Verify that either (a) the `or {}` is replaced by a handler
  that sets the gate, or (b) a subsequent operation in the *same code path* always
  sets the gate before returning. A dangerous window exists when write A fails
  silently (`or {}`), then write B follows in the same path and *also* fails, and
  only B's failure sets the gate — because between A and B the admission gate is
  unset and another goroutine can observe the resource as healthy. Run the mechanical
  detector: `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_swallowed_write.v <file>` (exits
  1 on any `or {}` on a write/send/IO call; for each candidate, verify the enclosing
  function calls `note_write_failure()` / `teardown_transport()` or sets
  `shutting_down`/`closed` on its failure path).
- **Admission-flag setter serialization (recheck must be authoritative):** When a
  write critical section rechecks a terminal/admission flag (`goaway`, `closed`,
  `shutting_down`) under lock S while holding write-lock W, then *releases S but
  keeps W* and performs the wire write — the recheck only closes the race if EVERY
  setter of that flag also serializes on W. Enumerate every writer of each flag the
  recheck tests (Grep `<flag> = true`). For each setter ask: does it acquire W before
  setting, or is it self-healing (e.g. the setter implies transport death, so the
  pending write fails anyway)? A setter that runs on the reader thread, leaves the
  transport alive, and takes only S is the bug: it can land in the window between the
  recheck (S released) and the write (W still held). Canonical missed pattern (commit
  4496950803): `do_on_stream` rechecks `closed||goaway||shutting_down` under `smu`
  while holding `wmu`, but the `H2GoawayFrame` handler set `c.goaway` under `smu` only
  — a GOAWAY in that window opened a stream after the peer said stop (RFC 7540 §6.8).
  Fix: the GOAWAY handler takes `wmu` before `smu`. Run the mechanical detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_goaway_wmu_serialize.v <file>`
  (exits 1 if the `H2GoawayFrame` arm sets `c.goaway` without a `c.wmu.lock()`).
- **Double-close / who-owns-the-close (and "safe because local-scope" comments):**
  When a teardown path closes a fd/handle that another thread ALSO closes, ask who
  owns the single close. A classic shape: a shutdown routine force-closes a socket
  to wake a worker blocked in a read (on Windows `net.shutdown` does NOT wake
  `select()`; only `net.close`/closesocket does), and the woken worker's `defer`
  then closes the SAME fd again. That is a double-close: between the two closes the
  fd/SOCKET value can be REUSED by any socket the process opens, so the second
  close lands on an unrelated socket. A SOCKET handle is a process-global resource;
  any safety comment that argues "this is safe because <local scope>" (e.g. "the
  accept loop already stopped") is a RED FLAG — it reasons about one subsystem while
  the resource is shared process-wide. Require an explicit ownership transfer: the
  force-closer records what it closed and the worker skips its close (or vice
  versa), so the fd is closed exactly once. Canonical missed pattern (commit
  ae40710fe8, re-flagged by Codex after an earlier WRONG "double-close is safe"
  comment): `close_idle` called `net.close` on Windows AND the worker's `handle_conn`
  defer called `conn.shutdown()` on the same handle. Fix: `was_force_closed` ownership
  set; keep the tracker lock across the loop so the POSIX sole-closer stays ordered
  after `net.shutdown`. **Then enumerate ALL side effects of the call you gate
  away.** The first attempt at the ownership transfer *skipped* `conn.shutdown()`
  entirely on the force-closed path — but `shutdown()` does two things: free the
  mbedtls TLS resources (SSL ctx, config, certs, RNG, ALPN) AND `net.close` the
  socket. Skipping it to avoid the second close leaked all the TLS state (Codex,
  #27542, commit 31405a6150). When you gate a call to suppress ONE side effect,
  list its other side effects and preserve them: here, relinquish socket ownership
  (`conn.owns_socket = false`, since `shutdown` gates `net.close` on `owns_socket`)
  and STILL call `conn.shutdown()` so the TLS free always runs. Run the mechanical
  detector: `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_close_idle_double_close.v`
  (exits 1 if the worker does not relinquish ownership via `owns_socket = false`,
  or if `conn.shutdown()` is gated away on the force-closed path — catching both
  the double-close and the TLS-cleanup leak).
- **A TOCTOU guard on ONE side effect does not protect every OTHER side effect
  in the same branch (partial-guard miss) — a Matrix 3 instance:** when a branch performs an
  "exactly once, only by whichever caller wins a race" cleanup — deleting a
  shared-map entry after an identity/ownership check confirms this caller
  still owns the entry — enumerate EVERY OTHER statement in that same branch
  that shares the identical "exactly once" requirement (a `.release()` call,
  a refcount decrement, closing a resource). Each one needs the SAME win/lose
  boolean, not just the first statement a fix happened to guard. A dangerous
  tell: an idempotent call (`shutdown_when_idle()` — just sets a bool, safe to
  call twice) sitting right next to a non-idempotent one (`release()` —
  decrements a shared counter) with only the delete gated makes it easy to
  reason "this block is all safe to call twice" without checking that EVERY
  statement in it actually has that property. Missed on vlang/v#27643
  (self-caught in review, not Codex, pullrequestreview-4636271901):
  `h2_round_trip`'s idle-expiry eviction guarded `t.h2_conns.delete(key)`/
  `t.h2_dial_id.delete(key)` with `if voidptr(existing) == voidptr(conn)`
  (added specifically so a caller that lost the removal race skips the
  delete), but the following `conn.shutdown_when_idle()`/`conn.release()` ran
  UNCONDITIONALLY. Two concurrent callers racing the same idle-expired
  connection — or a concurrent `Transport.close_idle()`, which releases every
  h2 conn unconditionally by design — both fell through to the ungated
  `release()`, over-decrementing `H2MuxConn.refs` (verified empirically:
  `refs == -1` with two racers). This is the sibling of `close_idle()`'s own
  "clear the map atomically with collection, so no caller can ever re-release
  a connection this call has already claimed" pattern and of
  `evict_oldest_idle_locked`'s atomic delete-and-return-victim pattern,
  applied to only HALF of the branch's side effects — the branch that
  introduced the gap (round 5) was itself the fix for a DIFFERENT finding,
  and neither that round's own `/vreview` pass nor Codex caught it; it
  surfaced only on a later, unprompted fresh-eyes re-review with no code
  changes to react to. Fix: compute the win/lose boolean once
  (`won_removal := voidptr(existing) == voidptr(conn)`), gate every
  "exactly once" side effect on it, not just the map mutation. Run the
  mechanical detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_ungated_release_after_conditional_delete.v <file>`
  (enumerate-and-verify: flags a `.release()`/`.shutdown_when_idle()`/
  `.close()`/`.free()`/`.shutdown()` call that runs unconditionally after an
  identity-guarded `.delete()` earlier in the same function).
- **Shutdown-driving thread blocking on a full resource (wake/cleanup self-deadlock):**
  When the SAME thread both (a) blocks on a bounded resource and (b) is responsible
  for the shutdown wake/cleanup, a full resource wedges shutdown. Classic shape: an
  accept loop does `ch <- conn` (blocking send to a worker pool) and, after the loop,
  runs the shutdown sequence (`ch.close` → `close_idle` → `ws.wait`) — all on one
  thread — while `stop()`/`close()` only flip `s.state` from another thread. If every
  worker is busy and the channel buffer fills, the accept thread blocks on the send,
  never re-checks `s.state`, and never reaches the cleanup, so `stop()` is delayed
  until a worker frees a slot (up to a handshake/operation timeout). For every
  blocking call on a thread that also drives shutdown, require a state-polling escape
  (a `select` with a timeout branch that re-checks the stop flag), and have that
  thread clean up the in-hand item it could not enqueue. Detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_tls_accept_send_interruptible.v` (exits 1
  on a bare `ch <- conn` with no interruptible `select`). vlang/v#27552
  (discussion_r3474019355). **Testing note:** a shutdown/liveness test that PASSES on
  the buggy commit is a FALSE GUARD — Phase R (reproduce → exit 1 on the buggy commit)
  is mandatory here; force the timing assert to fail once to read the real measured
  value. To genuinely stall an mbedtls server handshake a client must send a *valid*
  ClientHello then withhold the rest (a bare `dial_tcp` fails fast), and the handshake
  budget comes from `accept_timeout` when finite (not the `tls_handshake_timeout`
  fallback) — see reference/code-review-misses.md.
- **Spawned blocking reader needs a guaranteed wake path at teardown:** When a
  constructor `spawn`s a background thread that blocks in `transport.read()` (or any
  blocking I/O on a handle it does not own), there must be a teardown path that is
  GUARANTEED to close/interrupt that handle — otherwise an idle retirement or
  last-reference release leaks the thread and the connection forever (a blocking read
  on a silent transport never returns). Red flags: a close/shutdown callback that is
  *optional* (`fn () = unsafe { nil }`) or a transport abstraction with no `close()`,
  so the only wake mechanism can be absent; teardown that guards the close with
  `!= unsafe { nil }` and silently no-ops when nil. Require the closer to be non-nil
  (panic/assert at construction) so the teardown→close→reader-exit chain always exists.
  Detector: `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_mux_requires_closer.v` (exits 1 if
  `new_h2_mux_conn` accepts a nil `close_transport`). vlang/v#27413
  (discussion_r3475761576). **Testing note:** if the fix makes the bad input panic, the
  nil case can't be exercised at runtime (panic aborts the V test binary) — reproduce it
  STATICALLY with the detector; a runtime test that passes a *valid* closer is a false
  guard for the nil bug (it works on the buggy commit too). See reference/code-review-misses.md.
- **A pointer a constructor stores is checked by the constructor (rev 185).** The bullet above
  holds for more than a closer. For each constructor and parameter struct the diff adds or changes,
  list every pointer, interface and callback it stores and the later call that uses it first. Each
  gets a run with nil and, where the type has a `free` or `close`, a run with the object already
  released. A call that builds an object and gives no error, after which a later step crashes or
  fails for a reason that names neither the parameter nor the caller, is a finding, also when only
  the project's own code can pass the value: the constructor refuses nil, and a released object
  where the type can tell (a flag, a handle set to nil). `@[required]` asks for the field to be
  written, not for a value other than nil. Where nil is documented as "none", the row quotes that
  sentence. An object released after the constructor has returned stays the caller's duty, and the
  doc says so. A refusal that returns an error is tested at run time; the testing note above is for
  a panic.
  Missed on vlang/v branch `claude/quic-tls-server-handshake` (adversarial round 2, 2026-12-19, 3
  of 3 refuters): `Tls13ServerHandshake.new` checked the random, the ALPN names and two connection
  IDs, and took nil credentials; the first valid ClientHello then ended the program with signal 11.
  The bullet above was read as a rule about background readers.

- **A guard against re-entry covers every wait and lock in the function it guards, not only the
  action it was written for (rev 192).** When code can be entered again while it runs (a signal
  handler, a callback, a destructor, a fork handler) and the diff adds a guard for that (a depth
  counter, a flag), list every place on the re-entered path that waits (a safepoint, a lock, a
  condition, a join). For each one, name the guard that keeps a re-entered caller from waiting
  there while the outer call holds what the awaited party needs. Plant the guard's removal at
  each wait, one at a time, and read which test fails. Missed on vlang branch
  `claude/project-thread-wxzyfa` (adversarial round 1, 2026-12-22, finding 1 of 4): vgc's start
  of a collection returned for a nested caller, and the safepoint a few lines later in the same
  function did not. A signal handler that allocated inside a free waited for the collection
  while holding a lock the sweep needed, and the program hung. Inline passes 3 to 5 had each
  fixed one signal case at a time. The row counts only when the re-entering party is real: a
  signal sent with `pthread_kill` or `raise` while the outer call holds the lock, a callback the
  outer call really makes. Setting the depth counter by hand, or calling the inner function from a
  test, shows what the code does with that state, not that the state is reached; such a row is
  marked simulated, and the finding stays open until the real party is run. A blind pass found this
  case with a simulation and filed it as plausible.
- **Code that starts acting on a thread from outside lists the states the thread can be in (rev
  192).** When a change stops, suspends, scans, signals or inspects other threads where base did
  not, list where a thread can be when it is reached: on its own stack, on an alternate signal
  stack, on a stack of its own (ucontext, a coroutine, a fiber), inside the code that acts on it,
  exiting, not yet started, blocked in the kernel. Run each state the system offers, and compare
  every backend of the change: a check that one system's path has (here, the stack pointer
  against the stack's bounds on macOS and Windows) is a row for the others. Missed on the same
  round (finding 2): on Linux the stop signal rejected only an alternate signal stack, so a
  thread sleeping on a ucontext stack made the collection scan unmapped memory and crash. Base
  had left such a thread alone unless it allocated.
- **A setting of the descriptor is shared by every user of it (rev 216).** The mode flags of a
  socket or file (`O_NONBLOCK`, `O_APPEND`, close-on-exec), its timeouts and its options belong
  to the open file, not to the call or the thread that sets them, so each is a Matrix 1 row with
  every user of the descriptor as a reader. When a diff changes one for the length of a call and
  puts it back, write and run, on base and on head, one row each for: a mode the caller set
  before the call (the restore puts back what was read, not a cached field such as
  `is_blocking`); another thread reading or writing the descriptor while it is switched (its
  calls now take the waiting branch, with that branch's limits: Angle C, rev 216); a second call
  of the same kind whose restore ends the first one's switch; and a close by another thread
  before the restore, after which the number can belong to another socket. A flag given to one
  call (`MSG_DONTWAIT`) changes nothing others share: a diff that drops one for a switch of the
  descriptor is a regression row on every system that honours the flag. Missed on vlang/v#38250
  (adversarial round 1, 2026-12-28, 4 findings, 3 of 3 refuters each): a timed write switched the
  socket to nonblocking for its length on every system. A mode the caller set was reset, a
  reader numbered past `FD_SETSIZE` failed during the write, a second timed writer on Linux lost
  its timeout (head blocked 3 of 3 times, base timed out 3 of 3), and on macOS a restore after a
  close made an unrelated socket blocking in about one round in seven.
- **An event that comes as the child ends is run at each step of the ending (rev 218).** When a
  tool watches a child and also acts on events it receives (a signal it passes on, a key, a
  request to stop), list the steps by which it finds that the child ended and lets it go: the
  last look that saw it alive, the collection (`wait`), the release of what held its descendants
  (a job object, a process group), and the last look at the events received. For each order of
  one event against those steps, hold the window open (`vprobe race`, or a child that ends on a
  cue) and send the event inside it, with a descendant that outlives the child. The event has to
  reach what the doc says it reaches at every step, or the doc says where it stops. A test that
  sends its signal while the child plainly runs covers one order only. Missed on `v timeout`
  branch `claude/zealous-gates-360e5e` (adversarial round 1, 2026-12-24, 2 of 10 findings, 3 of 3
  refuters each): on Unix a signal that came as the command ended reached its group in a few runs
  of twenty; on Windows a Ctrl-Break whose grandchild survived the key left that grandchild alive
  or killed by timing, because the wait released the job before the late key was looked at.
### Angle G — Security
For changes that touch TLS/crypto, `unsafe {}` blocks, or protocol parsing arithmetic, check the
security-specific surface. Skip this angle for pure doc/test-only changes with no C interop and no
wire-parsing code.
- **G1 TLS/crypto config:** In any file that creates or configures an `SslConfig` or connects via
  mbedTLS, verify: (a) `min_version` is explicitly set; (b) the cert validation callback is
  non-null for production code; (c) the ALPN list is complete and ordered (`h2` before `http/1.1`).
  Plaintext fallback paths must be guarded or documented. Run the mechanical detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_tls_weak_config.v`
  (exits 1 if any changed file creates `SslConfig{}` or assigns `ssl_config` with no `min_version`
  anywhere in that file).
- **G2 unsafe{} block scrutiny:** Every `unsafe {}` block in changed files is a potential
  memory-safety hole. For each block: (a) trace pointer arithmetic for out-of-bounds access;
  (b) verify slice length/capacity bounds before indexing; (c) check C-interop object lifetime —
  does the V GC own the pointed-to object, or did C allocate it? Run the mechanical detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_unsafe_blocks.v`
  (exits 1 and lists every changed file containing `unsafe {}`; review each occurrence).
- **G3 Wire-integer arithmetic overflow:** Protocol arithmetic on wire-derived values (window
  sizes, content-length, frame sizes) wraps silently for `u32`/`i32` in V. For every arithmetic
  expression that adds or multiplies wire-derived fields: verify the result cannot exceed the V
  type's max before reaching a range guard. The canonical miss pattern: `u32 + u32` wraps to a
  small value that passes a guard comparing against the same `u32` max — the guard sees the
  wrapped result and incorrectly accepts it.
  **This check is NOT limited to wire-decoded (parse-side) values — encode-side, caller-supplied
  values are the RISKIER case, not a safer one to skip.** A parse-side `a + b > limit` check is
  often provably overflow-safe because `a`/`b` both come from a bounded decoder (e.g.
  `decode_varint`, itself capped at 2^62-1) — but the identical-LOOKING check on the ENCODE side,
  where the value is an arbitrary caller-supplied parameter with no such bound, is NOT
  automatically safe just because it mirrors a parse-side check that IS. When a new
  offset+length-style bound check is added by copying an existing sibling check (parse→encode or
  vice versa), re-derive whether the safety argument's PRECONDITION (each operand individually
  bounded) actually holds at the NEW call site — do not assume "the sibling already proved this
  pattern safe" transfers across the parse/encode boundary. If it doesn't hold, use an
  overflow-safe form instead (bound the unconstrained operand alone first, then a subtraction-
  based comparison: `if a > limit { reject }` then `if b > 0 && a > limit - b { reject }`, never
  `if a + b > limit`). Missed on vlang/v#27882 (Copilot review pullrequestreview-4888843234,
  self-inflicted): `encode_stream_frame`'s `offset + u64(data.len) > max_varint` check was copied
  verbatim from `parse_crypto_frame`'s own (correctly overflow-safe, since both its operands come
  from `decode_varint`) check in an EARLIER round of this same review — the copy carried the
  check's SHAPE but not its precondition, since `encode_stream_frame`'s `offset` is caller-
  supplied and can be arbitrarily close to `u64::MAX`, making the sum itself wrap.
  **A size made from a caller's count is such a sum, protocol or not (rev 214).** G3 names wire
  fields, and a pass on code with no protocol marks it N/A. Every product or sum of a count and
  an element size that reaches an allocator, a copy or a size field gets a row: the largest
  count the type holds, the product at that count, and the line that refuses the count before
  the multiplication. With no such line, run the count that wraps to a small size, and a
  negative one, on head; a call that returns success with less room than was asked is a
  finding, however large the count. A cast to an unsigned type after the product recovers
  nothing. The guard divides (the count against the limit over the element size), and a type
  of size zero gets its own row. Missed on vlang-science/vsl branch
  `cuda-fix-add-scalar-memory-tests` (adversarial round 1, 2026-12-28, 3 of 3 refuters): the
  byte size of a device allocation was the element size times the count, cast afterwards; a
  count just past two to the power 61 of eight-byte elements came back as success with eight
  bytes. Three inline passes tried a negative count, zero and small counts.
- **G4 Information leakage:** `eprintln`, `println`, and log calls that interpolate internal state
  risk leaking session IDs, keys, or user data. For every log/print call in the diff, verify the
  interpolated variables are safe to expose (frame types, error codes, byte counts are fine; keys,
  tokens, passwords, session IDs are not). Run the mechanical detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_info_leak.v`
  (exits 1 if any log/print call interpolates a variable whose name contains `token`, `key`,
  `secret`, `password`, `nonce`, or `credential`).
- **G5 Request smuggling:** HTTP/2 forbids Transfer-Encoding (RFC 7540 §8.1.2.2 — connection-
  specific headers are prohibited). Any `transfer-encoding` header forwarded to an HTTP/1.1 backend
  without stripping creates a request-smuggling vector. Grep changed handler files for
  `'transfer-encoding'`; flag any occurrence that is not actively stripped or rejected.
- **G6 Timing-safe comparisons:** V's `==` on strings is NOT timing-safe — it leaks shared-prefix
  length via timing side-channel. Any `==` comparison where either operand is named `token`,
  `key`, `secret`, `password`, `nonce`, or `credential` must use a constant-time comparison
  function. Grep changed files for `== .*token`, `token.* ==`, and analogues for the other names.
- **G7 Self-referential C-interop struct stored by value:** a C-interop wrapper struct whose
  setup call (`dial`/`connect`/`accept`/`init`) wires an internal pointer to the struct's OWN
  address (e.g. mbedtls's `mbedtls_ssl_set_bio(&s.ssl, &s.server_fd, ...)`) becomes unsafe to
  copy afterward — assigning it into a value-typed struct field bitwise-copies the bytes,
  leaving the copy's internal pointer aimed at the ORIGINAL object's fields, not its own. Any
  struct meant to OWN such a connection for later reuse (pooling, handing to a background
  reader) must store it by pointer. Before writing a NEW pooled/long-lived wrapper around a
  connection type, grep for how an EXISTING pooled wrapper in the same file/module stores the
  identical type — a fresh wrapper written without that sibling-search check is exactly how
  this class of bug gets introduced. Run the mechanical detector:
  `v run \"${CLAUDE_PLUGIN_ROOT}\"/detectors/detect_pooled_conn_stored_by_value.v <file>`
  (exits 1 if a struct field is `ssl.SSLConn`/`mbedtls.SSLConn`/`openssl.SSLConn` by value
  instead of `&ssl.SSLConn` etc). Missed on vlang/v#27643 (Codex P1,
  pullrequestreview-4631763931): `H2PooledTransport.conn` was a bare value field while the
  sibling `H1PooledConn.ssl` (same file family) was already `&ssl.SSLConn`.
- **G8 Hand-rolled/standalone crypto path — G1's checks re-derived, not grepped:** G1's own
  detector (`detect_tls_weak_config.v`) is keyed on `SslConfig{}`/`ssl_config` construction —
  it is BLIND to any TLS/handshake implementation that deliberately bypasses that construct
  (a hand-rolled protocol state machine, a "standalone" X.509 call that never builds an
  `mbedtls_ssl_context`, a from-scratch TLS 1.3 layered under something else). For ANY new file
  whose own doc comments say "standalone", "does not construct an SSL context", or "bypasses
  the SSLConn-mediated path" — this is not a hint to relax G1, it is a signal to run G1's
  checklist BY HAND since the detector cannot: (a) is the hostname/SAN/CN actually checked
  against the peer's certificate somewhere, by SOME caller, with a REAL hostname value (not
  `nil`/empty by default)? (b) is ALPN (or whatever protocol-selection mechanism the spec
  requires) actually sent AND the peer's selection actually validated against what was
  offered? (c) is every MUST-level authentication/binding value the spec defines (e.g. a
  connection-ID or session-binding field meant to detect a MITM/off-path attacker) actually
  compared, not merely parsed and stored? (d) **is the certificate actually AUTHORIZED for
  the role it's being accepted in** — chain-of-trust and hostname say nothing about whether
  a leaf cert's KeyUsage permits digitalSignature or its ExtendedKeyUsage permits serverAuth;
  a real TLS stack enforces this via a SEPARATE call (mbedTLS: `mbedtls_ssl_check_cert_usage`)
  that a standalone `mbedtls_x509_crt_verify`-only path never gets for free. And (e) does the
  claimed algorithm/scheme actually match the peer's REAL key properties, not just its general
  TYPE — a signature-verification call that only checks "is this an EC key" (not "is this
  SPECIFICALLY the curve the claimed scheme name requires") accepts a P-384/P-521 key under a
  scheme name that names P-256 specifically; this is a protocol-identity mismatch, not broken
  crypto, and just as invisible to a diff-driven read as (a)-(d). A verification FUNCTION existing and being fully
  correct in isolation is not evidence any of this holds — trace its actual call sites and
  confirm a real value reaches it end-to-end; an unwired or nil-defaulted parameter at any
  point downgrades a implemented check to a no-op. Missed on vlang/v#27680
  pullrequestreview-4781706846 (Codex, 3 rounds after this exact file had already been through
  `/vreview`): `net.mbedtls.verify_certificate_chain` passed `cn: nil` to
  `mbedtls_x509_crt_verify` (no caller ever had a hostname to give it — the standalone design
  didn't expose one), so ANY certificate for ANY hostname passed as long as the CA chain
  validated; `net.quic`'s ClientHello never sent an `application_layer_protocol_negotiation`
  extension at all (RFC 9001 §8.1 makes this mandatory for QUIC — no diff-driven angle
  reacted, because there was no "wrong" line, only an absent one); server transport
  parameters were correctly checked for `initial_source_connection_id` but never for
  `original_destination_connection_id`/`retry_source_connection_id` (RFC 9000 §7.3's own
  anti-tampering authentication, exactly the "off-path attacker" scenario G8 asks about).
  **A FOURTH round (pullrequestreview-4783410111) found checklist items (d) and (e) above —
  both added AS A RESULT of this round, meaning the checklist that existed at review time
  still didn't cover them.** `verify_server_certificate_chain` checked chain-of-trust and
  hostname (G8's original (a)) but never KeyUsage/ExtendedKeyUsage (P1 — the highest severity
  finding on this PR so far); the ECDSA CertificateVerify path confirmed a key was SOME EC
  key but never that it was the SPECIFIC curve (secp256r1) the SignatureScheme name claims.
  Both fixed by wiring up EXISTING, unmodified mbedTLS library functions
  (`mbedtls_x509_crt_check_key_usage`/`check_extended_key_usage`, `mbedtls_pk_ec`+
  `mbedtls_ecp_keypair_get_group_id`) that a standalone caller simply never invoked — this
  codebase added no new crypto, only closed a wiring gap, the same shape as G8's original
  ALPN/hostname findings. **Honest limitation, stated rather than glossed over:** neither fix
  could be regression-tested against the ACTUAL rejection case with a real certificate — this
  repo has no fixture with a restrictive KeyUsage/EKU or a non-P256 EC key, and fabricating
  one requires either a full X.509-writing binding or an external tool, neither done here.
  Tests cover the positive path (existing certs still accepted) and the closest available
  negative proxy (an RSA key exercises the same "not the expected key shape" guard clause a
  wrong-curve EC key would also hit) — genuine coverage, but not a substitute for a real
  wrong-curve/restricted-EKU certificate exercising the literal reported scenario. When a
  finding's rejection path can't be proven with an available fixture, SAY SO explicitly in
  the fix's own commit/test comments rather than presenting adjacent-case coverage as if it
  were the same thing.
  **This is now a standing matrix, not an ad-hoc technique.** The original advice here was
  "write out every MUST/MUST NOT as a checklist BEFORE reading the diff" — an ephemeral,
  reconstruct-it-from-memory-every-time checklist. That ad-hoc version was tried on this exact
  PR's own subsequent full-file holistic review and it STILL missed the Fixed Bit check (RFC
  9000 §17.2/§17.3.1), caught only by a third Codex round (pullrequestreview-4782360314) —
  proof that recall-driven checklisting isn't reliable even right after being named as the
  fix for a related miss. `${CLAUDE_PLUGIN_ROOT}/skills/code-review/quic_conformance_matrix.md` is the
  closed version of this: a maintained file, walked row-by-row like Angle E's H2 matrix,
  not re-derived from scratch each review. Walk it for any `vlib/net/quic/` change; extend it
  (new section, not a new file) when a later phase (packet protection, streams, loss
  detection) adds requirements it doesn't cover yet.
- **G9 Time-unit-scale mismatch — verify the convention via an EXISTING TEST
  ASSERTION, not by inspecting one sibling's conversion call:** when a module
  combines a computed `time.Duration` (real, nanosecond-scale per V's `time`
  package) with a raw `u64`/`i64` clock value (`now`, a stored timestamp) via
  arithmetic, the raw value's OWN scale (nanoseconds? milliseconds? something
  else entirely) is easy to get backwards, and a WRONG assumption about it is
  self-reinforcing: once one function in the module gets it wrong, every
  later function "fixed" to match that function's own (wrong) pattern looks
  locally consistent while being wrong in the same direction. The reliable
  source of truth is NOT a doc comment phrase like "milliseconds, matching
  every other deadline in this file" (that can itself be the author's own
  wrong assumption, restated with confidence) — it's an EXISTING TEST that
  already asserts a concrete before/after relationship between the raw value
  and a named `time.*` constant (e.g. `assert x == 1000 * time.nanosecond`
  for a `now`-delta of exactly 1000, or `assert smoothed_rtt == 100 *
  time.millisecond` for a 100_000_000-unit delta) — that assertion is already
  passing, so it is empirical proof of the TRUE convention, not an opinion
  about it. Before writing OR reviewing any fix that adds/removes a
  `.milliseconds()`/`* time.millisecond`/similar conversion at a boundary
  between a `Duration` and a raw clock value, grep the module's own test
  files for an assertion of this shape and let it settle the question — do
  not infer the convention from a neighboring function's own conversion
  call, since that function can be the FIRST instance of the exact same
  mistake. Missed and then self-caught on vlang/v#28083 (net.quic Phase 9):
  `idle_timeout_deadline()`'s original `baseline + u64(timeout)` (no
  conversion) was actually CORRECT — `now` throughout the module is a
  `time.sys_mono_now()`-sourced nanosecond instant (documented in
  `IdleTimeoutState.last_reset`'s own doc comment, one line the author had
  already read but not weighted correctly) — but a fix session, working from
  an assumption carried over from an EARLIER, ALSO-WRONG fix elsewhere in the
  same file (`closing_or_draining_deadline`'s pre-existing `.milliseconds()`
  call, which looked like established precedent), "corrected" it to ADD
  `.milliseconds()`, making the deadline arrive almost immediately instead
  of after the real timeout. The regression test written to Phase-R this
  even PASSED against the (actually broken) pre-fix code on the first
  attempt, because its own `now`-delta magnitudes were ALSO chosen under the
  same wrong millisecond assumption — a variant of the stale-timer-masks-the-
  gap pattern, but caused by BOTH the code and the test sharing one
  incorrect premise rather than one masking the other. The convention was
  only settled by grepping `loss_detection_test.v`'s own pre-existing,
  already-passing assertions (`assert ld.rtt.latest_rtt == 1000 *
  time.nanosecond` for a `now`/`time_sent` delta of exactly 1000), which
  independently and unambiguously proved nanosecond-scale. No mechanical
  detector for this one — the correct convention is a semantic fact about
  the module, not a syntactic pattern; the actionable habit is "grep for an
  existing `assert ... == N * time.<unit>` in the module's own test suite
  before trusting any doc comment or sibling conversion call."

- **G10 A path read back from a file is input (rev 102).** A cache, record or manifest that
  stores paths is written by code, but read back it holds whatever a crash, an older format or a
  person left there. Before joining a stored suffix onto a folder the code is about to delete
  under, reject `..`, `.`, empty and absolute parts (and `/` as a separator on Windows), even
  when the file lives in a folder only this user can write. Missed on vlang/v#31848
  (adversarial round 1, 2026-11-08): `roots_in` joined the rest of `root <folder>\..\elsewhere`
  onto the wiped folder, and the wipe emptied a tool cache outside it.
- **G11 Code reused on a place others can write keeps no ownership assumption (rev 103).** When
  code written for a folder only this user controls (repair by `chmod`, take a lock, trust a
  file's name) is applied to one other accounts could write, such as a folder moved aside
  because it was untrusted, list each step that assumes the files there are ours and give a
  planted file at that step: owned by someone else, unreadable, held by another account's lock,
  a folder where a file is expected. Each must leave the operation working, or be refused with
  no effect on the other targets. Missed on vlang/v#31848 (adversarial round 2, 2026-11-09,
  2 findings): the lock-aware wipe, run on a moved-aside folder, tried to `chmod` a planted
  root-owned lock file with this user's suffix, failed, and its `!` aborted every later wipe
  pass, so `v wipe-cache` and `v up` failed every time; base removed the folder.
- **G12 A shared-place table: kinds of place by what can appear there (rev 107).** When the
  diff acts on a folder other accounts may write (a shared temp folder, a moved-aside or
  sibling folder found by name), fill a table. Rows: every kind of place the code can reach,
  a private folder of this user, a shared sticky folder, one owned by root (a `sudo` run, or
  leftovers of one), one owned by another account. Columns: what can exist there, taken from
  the operating system's list, not from the names the code sorts: a file, a folder, a symlink,
  a hard link, a FIFO, an unreadable object, another account's object, a name that only nearly
  matches the expected shape. Each cell gives what the code does and whether base did the same.
  A fix that widens what is kept or removed gets a base-vs-head row for every place kind, not
  only the shared one the finding named. Two more axes: the account running the program (the
  user, root through `sudo` with the user's home or environment kept, another account), since
  a check against the running account's id flips meaning when root runs it; and every folder
  the code finds by name pattern (siblings, moved-aside copies) as its own place, with rows for
  an exact match, a near-miss name, a non-folder at that name, and one another account owns.
  Missed on vlang/v#31848 (adversarial round 5,
  2026-11-11, 3 findings): round 4's "keep what other accounts own" also kept root-owned
  leftovers in a private root and a `sudo` wipe kept the user's whole cache, both removed by
  base; `<root>.untrusted-*` siblings were taken whatever their shape, type or owner, so
  another account's folder there failed every wipe.
  **Fill the table with `vprobe matrix` (rev 107, hard rule 4).** Build the base revision
  beside the head build (a scratch worktree of the merge base, or a copy of the head tree
  with the changed files swapped for their base versions when nothing else differs). In
  the spec set `cmd`, every environment variable the command reads (a path under `{root}`,
  or `""`), `prepare` with the real commands that create the tree, `places` with every
  folder the code acts on (private, shared, and the ones it uses only when they exist),
  `named` with each name pattern the code looks for (an exact match and a near-miss), and
  `shapes` with every name shape a parser in the diff splits (such as `{name}-{id}.ext`,
  with its values): the probe makes the malformed names itself (a field empty, dropped, not
  digits, with a leading zero), so none depends on the reviewer thinking of it. Write each
  place and name as `label: path`, the label being its kind of place (`private`, `shared`,
  `root's`, `found by name`): rows are grouped by it and each gets its own disposition, so
  a private folder never shares one with a shared folder. Start it
  as root on Linux or WSL (`wsl -u root`), so the other-owner kinds and the root account
  run; started as a user it prints the rows it did not run, and those stay unverified.
  Give `work` a new or empty folder: the probe deletes `root` and `template` inside it and
  refuses a folder it did not make. Or leave `work` out: the probe then makes its own folder in
  the temp folder (`TMPDIR` when set, on macOS too, where V's `os.temp_dir()` is always
  /tmp; a `TMPDIR` that names no folder stops the probe with exit 2, on macOS as on Linux),
  with a random part in its name (mode 700 on Linux and macOS, 755 when
  started as root, for `user`), and removes it when it exits, a failed run included; a probe
  that is killed leaves it (rev 129). Until rev 129 that default was `<temp>/vprobe_<pid>`, a name
  another account could create first; the probe took such an empty folder, or a link to one,
  and ran its scripts from it (found by the sibling search of review-tools rev 122, which made
  the same change to `run_detectors.v`). A cell it could not run is listed as skipped and the
  probe exits 1: a skipped cell is unverified, not clean.
  Read every row: `DIFF object` (one build keeps what the other removes), `DIFF exit`,
  `FAILS on both` (base failing too excuses nothing in a place the change touches), `DIFF
  others` (the object changed what else was kept or removed) and `ESCAPE` (something
  outside the tree changed). The report's last section pairs each output line that names
  the object or its place with the object's final state: "wiped" over a kept object, or
  "kept" over one that is gone, is an Angle I finding. The probe is a measuring tool, so
  check it too: a row that makes no sense gets one run by hand before it is reported.
  When the program under test is V itself, put `V_C_ERROR_BUG_REPORT_DISABLED=1` in `env`
  and never compile a program in `prepare` beyond what the tree needs: a C compile that
  fails under the probe's environment uploads an automatic bug report otherwise.
  **Two more axes (rev 109).** Run as root, an object that another account owns, in a folder
  that account can write to (a sticky one included), can be swapped by its owner at any time:
  every action root takes on it by name after a look (a `chmod`, an open, an unlink) is a read
  row with that owner as the other party, and a pause. And run the matrix once more with every
  mode that promises to change nothing (`--dry-run`), requiring an unchanged tree in every
  cell, link targets included. Missed on vlang/v#31848 (adversarial round 6, 2026-11-14): a
  root wipe repaired another user's lock file in a sticky folder with a `chmod` by name, which
  follows a link the owner swaps in; and a dry run wrote a probe file into `VTOOLS_CACHE_DIR`,
  through a planted link. The matrix had run only the real command.
  **The path a setting names is a place, and so is the process (rev 110).** Every path an
  environment variable, an option or a config field names goes into `named` itself, not only
  the folders inside it: what the code does when a file, a link, or another account's link is
  at that path (`other_link_to_dir`, `other_link_to_file`; the probe makes them when started
  as root). Code that follows a link and then changes what it reaches (`os.real_path`, a
  `readlink`, an open that follows) takes a trust decision: name who can create or replace
  each link on the way and the check made before following, or it is a finding. Run the matrix
  once per relation between the settings that the docs or the help name (one path inside
  another, two settings naming one path, one a link to another, a relative path, a trailing
  separator, a spelling that differs in case on Windows), and once per process state the diff
  reads: a working folder that can be entered but not read (`cd {root}/x && ...` in `cmd`), a
  low descriptor limit (`ulimit -n`), an unset variable. Missed on vlang/v#31848 (adversarial
  round 7, 2026-11-14, 5 findings): a wipe followed a `VTOOLS_CACHE_DIR` link that another
  account had planted and emptied the folder it led to; it removed the folder its own link led
  to; with the link at the `VTMP` path, or leading to `VCACHE`, it removed the link or left the
  cache folder missing; and started from a folder it could not read, it failed on every link.
  None of these was a row: the matrix had one setting layout and one working folder.
  **A pattern in the docs is the set to test, and a superuser branch is a behaviour (rev
  119).** For each name pattern the docs or the help give for names the code treats specially
  (`<folder>.untrusted-*`), the `named` rows include a name the pattern admits and the code's
  own shape check refuses (`vtools.untrusted-x` beside a check for `<digits>-<digits>`), with
  every object kind and owner, and its disposition quotes the sentence. Every branch that
  exempts the superuser (`if superuser`, a `uid == 0` test) is a behaviour too: the docs and the
  help state it, the matrix has its root row, and a test holds each clause of the check it
  skips. Missed on vlang/v#31848 (adversarial rounds 9 and 10, 2026-11-20, 5 findings): round 9
  found any `<folder>.untrusted-*` object another account planted taken in as the wipe's own
  folder, failing every wipe and `v up`. The round 9 fix left another account's object only in
  V's own `<seconds>-<pid>` shape, so round 10 found `vtools.untrusted-x` still failing every
  wipe (3 findings), and the superuser removing such objects with no sentence saying so.

- **G13 A wipe covers every byte the object was allocated, not its length (rev 176).** When the
  diff adds or changes code that clears a secret (a `free`, `zeroize`, `reset`, a call of
  `secure_zero`, `memset_s`, `OPENSSL_cleanse`), write one row per function that fills the
  buffer it clears, the functions the diff does not touch included: the expression that
  allocates it, its length and capacity for a caller's array that is longer than it looks, and
  which bytes the wipe leaves. In V `a.clone()` copies the whole capacity, so a 64 byte secret
  cut with `trim(32)` and cloned gives a key with `len=32 cap=64`, and `secure_zero`, which stops
  at the length, leaves the last 32 bytes in memory. `a[..n].clone()` copies only `n` bytes. Run
  the row: fill an array past its final length with a marker, shorten it, pass it to each
  constructor, and read `cap` and the bytes past the length. The fix is in the constructor (copy
  only the bytes of the key); a wipe up to `cap` would write into a caller's array when the
  buffer is shared. A copy the diff adds is a row too, for a public value as well: it may carry the
  rest of the caller's buffer along. "Every constructor makes a buffer of the right size" is a
  claim to run, not a reason to drop the row. Missed on vlang/v branch
  `claude/project-thread-cb3ouy` (commit `0a3123af0b`, adversarial round 1, 2026-12-15): the
  diff made `PrivateKey.free` wipe the key, and a clean pass had called `new_from_seed`
  correct because it clones. One finder wrote "Every constructor makes len == cap == 32 ... By
  reading" and set it aside; running that row showed the 32 bytes.
- **G14 A new write goes only to memory the function owns (rev 189).** When the diff adds a write
  to a buffer that the function did not allocate itself (a wipe, a sort, a reuse in place), write
  one row per thing that can own the buffer. For one that a callback, a function value or a method
  returned, the rows are: a fresh array, the whole input, a part of the input (front and tail), an
  array that the callback keeps and returns again (a global, a cached result), and another
  argument of the call. Run each on base and on head, twice in a row, and compare the result and
  every array involved before and after. An overlap check against one argument answers one row. A
  doc sentence that states the write ("the returned array is wiped too") does not settle the row:
  say what a caller gets who returns a kept array. Missed on vlang/v branch
  `claude/project-thread-iuvp05` (commit `2e91b86e49`, adversarial round 1, 2026-12-20, 3 of 3
  refuters): `hmac.new` wiped the array `hash_func` returned for a long key. With a hash that
  caches its results the second MAC was wrong, and with one kept array it was all zeros; base was
  right. The clean pass had filed the row as documented.
  **A new `free`, `close` or `reset` is run on a value nobody set up (rev 189).** Call it on the
  zero value of its type, through each pointer field that is then nil, and twice on a real one; run
  the zero value on base too, where a generated method may accept it. Missed on the same round:
  the new `Hmac.free` crashed on `Hmac[D]{}`, and base accepted it.
  **A new `free` is run on every handle to what it wipes (rev 193).** A value copy of a struct
  shares the memory its array and pointer fields point at, and a used-after-free guard that reads
  the struct's own field (`len == 0`, a flag) sees only the handle `free` ran on. Run four rows,
  each in every memory mode: free the original, then use a copy made before; free the copy, then use
  the original; free both; and under `-autofree` a copy the compiler frees itself, such as one a
  function returns into an inner scope (read the generated C for the inserted `__free(&copy)`; a
  direct copy may be refused there instead, which is a row too). For each row write what the
  other handle does: panics, errors, or goes on with wiped or released memory. A row that goes on
  silently is a finding unless the docs state that exact row, in each direction and each mode; a
  sentence for one direction does not cover the other, and "released" is false in a mode that
  only wipes. A type the diff makes public, or a cast the docs show (`block as T`), makes these
  rows reachable to callers; check whether base already allowed the cast. Missed on vlang/v
  branch `claude/key-wiping-aes` (adversarial round 1, 2026-12-23, 2 findings, 3 of 3 refuters
  each): the pass ran only the first row. Freeing a copy made with `block as aes.AesCipher` wiped
  the keys of `block`, which then encrypted with an all-zero key schedule instead of panicking, and
  `-autofree` did the same with no `free` in the program; the README described only the first row
  and said "released" also under `-prealloc`.
  **A new `free`, or more work in an old one, is compiled against copies in every mode (rev 213).**
  A mode in which the compiler frees by itself may refuse to copy a value whose type it has to
  clean up. For each type whose `free` the diff adds or extends, compile small programs that copy
  a value of it (`d := *c`, a field, an element, a returned value; in `main` and in another
  function) on base and on head, in each mode. One that base compiled and head refuses is a
  finding, or a sentence in the PR text. One refused form does not settle the others: on the
  branch named below a refuter whose forms base refused too called the finding wrong, and the
  finder's program compiled on base.
  **Every secret is searched for at every exit, in every mode (rev 213).** List the exits of each
  function that holds a secret: each `return`, each call with `!` or `?` that can leave, each
  `or` block that returns, a panic that a caller can recover. For each exit list every secret
  created before that line, objects that hold one included (a MAC, a cipher, a hash state), and
  what wipes it there in each memory mode. Read a cleanup under a mode condition
  (`$if !autofree { x.free() }`) as two rows: in the other mode it does nothing, and the wipe has
  to come from a step that this exit may not reach. Then run each exit that an input can force,
  with a pattern for every secret in its row, not only for the one the exit is about. An object
  created before a step that can fail, and first needed after it, moves behind that step. Missed
  on vlang/v branch `claude/project-thread-b82hlh` (commit `337beb818b`, adversarial round 1,
  2026-12-28, not refuted): PSIV `decrypt` created its MAC before a decryption that a forged tag
  stops with an error. Under `-autofree` that exit left the one-time key on the heap. The test of
  the exit searched for the plaintext only, and passed in that mode.
  **A sentence that promises a wipe is run in every memory mode (rev 189).** For each doc or
  comment sentence such as "wipes its temporary copies", search memory for the secret under each
  mode of the compiler (for V the default, `-gc none`, `-autofree`, `-ownership`, `-prealloc`) and
  for each parameter value the function accepts but the standard does not use (a block size smaller
  than the one the hash has). A mode the search cannot see into is said so. The limits that the docs
  list are a claim to be complete: each row with a copy left is in that list or is a finding.
  Missed on the same round: `-autofree` clones a slice that a hash assigns to a local, and a small
  block size makes the hash buffer the padded key; the README named neither.
  **The secrets to search for are every value that gives the key back with public data (rev
  193).** List them by reading every function that uses the key, also those the diff does not
  touch: the stored key and subkeys, and each working value from which the key or a wiped subkey
  can be computed together with what an attacker sees (a keystream block XOR'd into a public
  value, a tag mask such as E(K, J0) beside the public tag, the correct tag of a rejected message,
  an intermediate block of a key schedule). Search memory for each after the wipe, as above. In V
  a local fixed array that is sliced (`ks[..]`, `expected[..]`) or passed as `mut` through an
  interface is copied to the heap: grep the generated C of each such function for `memdup` and
  `new_array_from_c_array`, and give each hit a row. A fix of that pattern in one function (a
  comment saying a sliced local goes to the heap) is the prompt to check every sibling function.
  Missed on the same round: `free` wiped the round keys and H, but `encrypt` and `decrypt` left
  E(K, J0) and the expected tag on the heap, and H follows from E(K, J0) and the public tag; the
  pass had searched for the round keys and H only, although the diff's own comment in
  `new_aes_gcm` named the heap copy of a sliced local.
  **Each secret is searched for in every form the code holds it in (rev 196).** A search pattern
  made from the input before the code transforms it matches no copy of the transformed value. For
  each working value, list the steps between the input and that copy (clamping, reduction, a
  byte swap into words, an XOR with a public value) and register a pattern of the value as the
  copy holds it, from a known input. Check each pattern against its copy: plant the copy on the heap
  (a fixed array turned back into a heap array) and see the pattern's own bit fail. Missed on vlang
  branch `claude/key-wiping-ed25519` (adversarial round 1, 2026-12-24): the test searched for the
  first and last 12 bytes of the unclamped hash, and clamping changes bytes 0 and 31, so a heap
  copy of the clamped scalar passed every test.
  **A secret the result holds by design is searched for too.** Compare the result with what is
  expected without copying it, wipe the result, then end the search: a value left out of the
  patterns because the returned key holds it is the one a stray copy of goes unseen. Found by the
  blind pass on the same commit: the key creation test never searched for the seed, and a seed
  clone freed without a wipe passed.
- **G15 Every function of a type that can hold a secret is read for copies, called or not (rev
  203).** Run this when the diff wipes a secret, or a doc or comment says that one is wiped. In V
  a slice of a fixed array (`a[..]`, `a[..n]`, `a[n..]`) is a new heap array that nobody wipes,
  inside `unsafe {}` too, where a slice of a heap array is a view. A slice written as a `mut`
  argument (`f(mut a[..])`) is a view of the fixed array instead, and its row says so. (1) List the
  types and fixed arrays the secret passes through, struct fields included. (2) Open every
  non-test file that declares or takes one, whole, not its diff, and grep it for `[..`, `..]` and
  for a range between two indexes. (3) Write the "Secret slices" output lines: one row per hit on a
  fixed array, and one row per method of each listed type, "no slice" where it has none. A hit's
  row says which secret the value can hold for any caller the signature allows, what the generated
  C does there (`new_array_from_c_array`, `memdup`), and who wipes that copy.
  **A copy nobody wipes is a finding at the library line, one finding per function.** These are not
  reasons to drop it or to file it under the tests: only a test calls the function; this diff
  passes it public values only; the line is older than the diff; no code calls it. A test that wipes
  or works around such a copy is evidence for the library finding, not the finding. A generated C
  file holds only the functions its program reaches: compile a caller of each function first.
  Missed on vlang branch `claude/key-wiping-ed25519` (adversarial round 3, 2026-12-24), and again
  by the blind pass of rev 200, whose rule stood under Angle J: it reported one method's copy as a
  problem of the test that called it, and did not name the other method.

- **G16 A check named after a property is run on an input that only looks like it (rev 205).** For
  each test in security code whose name, comment or branch speaks of a property ("same origin",
  "local", "trusted", "owned by us", "signed by X"), write what the code compares and what the
  property means, from the specification or the library's doc. Where the two differ, build the
  object that passes the comparison and lacks the property, and the one that has the property and
  fails the comparison, and run both. A comparison of names, lengths or flags for a property that
  rests on a key or a signature is a finding without further argument. The library's own comment
  about the shortcut is evidence, not an excuse.
  Missed on vlang/v branch `claude/quic-tls-server-handshake` (adversarial round 1, 2026-12-18, 3 of
  3 refuters): "self-signed" was decided by equal subject and issuer names, which exempts a
  certificate from the signature check, so a SHA-1 certificate that another key had signed passed
  when both carried one name.

### Angle H — Absence search (what MUST exist but doesn't)

**A diff only shows what changed — it cannot show what should have changed
and didn't, or what was never there at all.** Every angle above (A–G) reacts
to a line that exists; this one is different in kind, not degree — for each
question below, the finding IS the silence, not a line. This exact
principle already runs the two most mature systematic mechanisms in this
skill: Angle E's H2/QUIC conformance matrices (a MUST with no matching
`file:line` is a GAP row) and Angle G's G8 hand-rolled-crypto checklist (a
verification step no call site actually reaches is a no-op). Angle H names
the general frame those two specialize, so the same discipline gets applied
everywhere — not only to protocol and crypto — instead of staying buried
inside one security sub-bullet where it's easy to forget applies more
broadly.

Ask, for every file/function touched or newly introduced:

- **What MUST exist but has no diff line?** A mandatory extension, a
  required validation step, a spec-mandated field the code silently never
  sets or sends. Angle E's matrices are the maintained answer for H2/QUIC —
  walk them. For anything else, derive the requirement from the relevant
  spec/contract by hand and write it down as a checklist item BEFORE
  searching for it, the same way Angle G's G8 does for crypto; do not trust
  recall alone (rev 23's own retrospective: an ad-hoc "checklist from
  memory" pass on this exact code still missed a one-sentence MUST).
- **What field/extension/authentication check is absent?** Not "is this
  check wrong" but "is this check missing entirely" — a certificate
  property never verified, an identity binding never compared, a
  capability gate that some but not all callers pass through. Angle G's G8
  is the maintained answer for TLS/crypto identity; the same question
  applies to any other authorization/authentication surface this codebase
  grows.
- **What error path/wakeup/free is required but missing?** For every
  condition-variable a waiter blocks on, does EVERY state transition it
  depends on actually signal it (a missed transition is a permanent hang,
  not a wrong value)? For every acquired resource, does EVERY return/error
  path release or free it? For every admission gate, does EVERY code path
  that touches the guarded resource actually check it? This is Angle F's
  own territory (swallowed-write-error windows, admission-gate invariants,
  `.free()` audits) — Angle H's contribution is running it as an
  EXHAUSTIVE enumeration (every waiter, every path, every caller), not just
  the one site a diff happened to touch. **No maintained matrix exists for
  this domain yet**, unlike E and G8 — state that limitation rather than
  implying equivalent coverage, and enumerate by hand each time until one
  gets built.
- **Does a "this is out of scope" note actually name what it exempts, or
  does it just READ like it covers more than it does?** A scope-narrowing
  comment ("connection migration is out of v1 scope") is a claim about ONE
  capability, not a blanket exemption for every requirement that happens to
  mention the same wire object. Before writing (or trusting) such a note:
  pull the relevant RFC section and list every MUST/SHOULD that names the
  object in question, then mark each one "exempted by this scope note" or
  "applies regardless of the deferral" — explicitly, not by implication.
  The failure mode is specifically that the note READS as if it justifies
  skipping everything nearby, and nobody re-checks which requirements are
  actually independent of the deferred capability. Missed on vlang/v#28406
  (external review, 2026-09-07): new NEW_CONNECTION_ID/RETIRE_CONNECTION_ID
  frame handling was written to a generic no-op `else` branch with a
  comment that connection migration is out of v1 scope — true for the
  capability of USING an alternate connection ID, but RFC 9000 §5.1.2's
  "when Retire Prior To increases, the receiver MUST stop using the
  corresponding connection IDs" and §19.16's "a RETIRE_CONNECTION_ID naming
  a sequence number this endpoint never issued MUST be treated as
  PROTOCOL_VIOLATION" are both independent of whether migration itself is
  implemented — this endpoint has exactly one locally-issued CID (sequence
  0) regardless, so the §19.16 validation was fully actionable, deferred
  only because the scope note read as broader than it actually was.

- **Does every cache key cover every input that can change the cached
  output?** A key over an external tool's output (a precompiled header, an
  object, a probe result) that names the tool and its argument vector still
  leaves out what the tool reads from its environment: `CPATH`,
  `C_INCLUDE_PATH`, `INCLUDE`, `PATH` (which picks the toolchain and the
  headers it brings), and the working directory a relative `-I` resolves
  against. Enumerate every input of the tool (command line, environment,
  cwd, the files it reads) and name where each one enters the key, or why
  it cannot change the output. The sibling is usually another key over the
  same tool already in the codebase: diff the two input lists. Missed on
  vlang/v#31581 (medvednikov, review 5725704734, comment 4433887205):
  `v3_windows_pch_key(identity, args)` hashed the compiler identity, the
  header text and the arguments, while the sibling `v3_include_search`
  already keyed on the include environment. Switching `CPATH` from `sdk1`
  to `sdk2` reused the old PCH: a fresh unit emitted `ret i32 101` where a
  plain compile gave `102`. Run the mechanical enumerate-and-verify check
  on every changed file: `detect_cache_key_environment.v` (flags a
  `*_key`/`*_identity`/`*_signature` function that takes an argument vector
  and names no `getenv`/`environ`/`environment`/`getwd`; exit 1 on
  `035f15b229`'s `windows_pch.v`, 0 on `67dbd968cd`'s). A flag is a
  candidate, not a bug: confirm it by naming where each environment input
  enters, for example a cache directory that already carries it.

- **Does a broad delete's target contain something another pass decided to
  keep?** A recursive delete of a parent folder undoes every protection applied
  below it. For each `rmdir_all` or equivalent, list what that folder can hold
  that some other pass keeps (a held lock, an in-use entry, a pinned file), from
  every configuration that can place it there: the configured path as well as
  the default one. Also list every other folder the
  same run clears, and every keeper that can sit inside another keeper. When a
  finding names one path, the fix protects the list that path came from, and
  its test takes the path as a parameter. Missed on vlang/v#31848 (medvednikov,
  comment 6688815559, reviewed `fa9eed702f`): the fix for the same bug one round
  earlier exempted the literal `<VTMP>/tools`, while `tool_cache_wipe_targets()`
  in the same file also returns `VTOOLS_CACHE_DIR`, so
  `VTOOLS_CACHE_DIR=<VTMP>/custom-tools` still lost the stage and lock of a live
  build while the output said it had kept them. The same shape held for
  `<VCACHE>/tools`, `<V3CACHE>/tools` and a root inside another root. A list from
  the environment was not enough either: the next round removed the only spelling that
  led to a root, so the wipe after it deleted the build. Ask what marks the thing on
  disk, and find it there. Regression test:
  `test_wipe_cache_keeps_a_live_build_wherever_the_tool_root_is` in
  `cmd/tools/vwipe-cache_test.v`. No detector: which folders can hold what is a
  fact about the configuration, not a syntactic pattern.

- **A look that fails must not decide for the destructive branch (rev 109).** When a
  function that classifies something (a file's kind, its owner, a lock's state) falls back to
  an answer that means "could not tell" (a failed `lstat`, `EMFILE`, `EACCES`), list what every
  caller does with that answer. "Could not tell" must keep the object and report a failure; it
  must never take the branch that removes, overwrites or unlocks. Trigger the failure in a
  test: `ulimit -n` low for descriptors, a folder without read or search permission. Missed on
  vlang/v#31848 (adversarial round 6, 2026-11-14): out of descriptors, the wipe's `item()`
  reported a lock file as an unknown object of nobody's, and a root wipe then deleted the lock
  file a running build held. An earlier pass had noted that `item()` degrades, and never asked
  what its callers do with that.
- **A failed look has causes: list them per kind of object (rev 110).** Once "could not tell"
  keeps the object and fails the run, every cause of "could not tell" is a failure of the whole
  run. For each call in the look, list the errors it can return for each kind of object (a
  file, a folder, a link, one the user cannot read) and each process state that reaches the
  call, a fallback branch included. Say for each whether the object really cannot be looked
  at, or only this way of looking failed. The second kind needs another way to look, not a
  failure. Run one row per cause (Angle G12's process states); a test of one cause does not
  cover the branch. Missed on vlang/v#31848 (adversarial round 7, 2026-11-14, 2 findings): the
  rev 109 fix made an unknown name fail the wipe and tested it with `EMFILE`. The same
  fallback runs whenever the working folder cannot be opened, and opens the name with
  `O_NOFOLLOW`, which fails with `ELOOP` on every link: a wipe started from such a folder
  failed where base succeeded.
- **Every system call of a look or a listing has a failure row, the ones after a successful
  open included, and a loop's end is told from an error (rev 135).** The rev 110 bullet above
  is not only for the first call. For each OS or library call the diff adds: what does the code
  do when that call fails, and is that the same as what it does for a true negative answer? A
  discarded return value that leaves a zeroed struct reads as "no directory, no link"; a loop
  that runs `while the call succeeds` reads any error as "no more entries". Both turn "could
  not tell" into a confident wrong answer and report nothing. Read the end condition's error
  code and name the one value that means the end. Then take from the call's own documentation
  where it is not supported (which file systems, which servers, which redirectors), and compare
  with the call base used: where base's call works on such a place and the new one does not,
  a silent skip there is a regression from base, and "every place on this machine supports
  it" does not answer it. A failure no place here produces is forced (Angle J, rev 135), and
  the fallback is another way to ask through what is already open, not a guess. Missed on
  vlang/v#32768 (maintainer review, 2026-11-23, 2 findings, after four adversarial rounds):
  `walk_list` ignored the result of `GetFileInformationByHandle`, so a folder that had opened
  for listing was taken for a file when the look failed; and its listing loop ended on any
  failure of `GetFileInformationByHandleEx`, so a server that does not support that listing
  class gave an empty folder, where base lists it with `FindFirstFile`.
- **A state read from a failed call names the error codes that mean it (rev 137).** When the code
  turns the failure of a call into a named outcome (busy, gone, absent, shut, unsupported), take
  the list of the call's error codes from its own documentation, name the ones that mean that
  outcome, and give every other one an outcome that fails the run and reports the code's own
  text. This holds also where failing is the normal answer: a lock attempt, an exclusive create,
  a removal of what may be gone. Read `errno` (`GetLastError`) before the next call, a `close`
  included, can change it. The check is one run per code, not per call: force the call to fail
  with each documented code (on Linux an `LD_PRELOAD` shim of the call, limited to the one object;
  elsewhere a hand mutant that sets the code), and write the exit code, what is left and the
  message beside it, on base and on head. Two codes of different meaning with one report are a
  finding. The rev 135 mutant of Angle J cannot show this: it returns the value that a busy lock
  returns too, and the tests of the free case kill it. So also run the code with only the right
  codes read as that outcome: if every test still passes, no test tells the two apart. Missed on
  vlang/v#31848 (maintainer review, 2026-11-25): `try_lock` reported every failure of
  `fcntl(F_SETLK)` as "another process has locked", so for `EINTR`, `EIO`, `EINVAL`, `ENOLCK` and
  `EOPNOTSUPP`, as for `EAGAIN` and `EACCES`, the wipe exits 0 and keeps an idle entry that base
  removes. With the call always failing 35 of 214 tests fail; with only the two contention codes
  read as busy all 214 pass. The rev 109 bullet above was written for this PR and names "a lock's
  state"; no saved artifact of a later pass has a failure row for this function.
- **Every best-effort failure in a safety mechanism is a disclosed limit or a finding (rev
  102).** For each `or { return }`, timeout or skipped write in code whose job is to protect
  something (a registration, a lock, a marker), state what it leaves unprotected when it fires,
  and find the sentence in the docs that says so. A limit list that reads as complete ("only X,
  Y and Z are missed") is false while another silent failure exists. Missed on vlang/v#31848
  (adversarial round 1, 2026-11-08): `register_tool_cache_root` gave up after 10 s on the record
  lock, or on any write error, and the build went on unregistered, while the docs named only an
  older V, a hand move and another environment.

**Artifact: absence-search checklist.** One line per question above: the
requirement/check/path considered, whether it's present (`file:line`) or a
GAP, and — if a GAP — whether it was fixed this review or logged. State
"none applicable to this diff" explicitly for a question that genuinely
doesn't apply, rather than omitting it.

- **A catch-all replaced by a list is checked against every writer (rev 222).** When a change
  narrows a record from "all" to a list filled at each site, take the sites from the code that
  does the thing, not from memory: for a box, every place any backend writes one, the places the
  front end leaves to the backend included (a channel send, also in `select`). Each site gets
  one program, in a generic body and outside one, with a type that nothing else records, and the
  expected text spelled out, since building it from a plain box of the same type records the
  type. Missed on vlang branch `fix-transform-36254-regressions`, adversarial round 1,
  2026-12-31: `ch <- x` in a generic function read back as `unknown interface value`.

### Angle I — Doc-contract-to-call-site parity

**A function can be 100% correct and still lie to the next reader.**
Angles A–H all ask questions about the CODE — is it right, is a check
absent. This angle asks a different question: does the function's DOC
COMMENT fully and accurately describe the contract its real callers
already depend on? A doc comment that under-specifies a parameter's
semantics, or states a calling-order rule an existing caller doesn't
follow, is invisible to every other angle — the code is correct, the
behavior is correct, no test fails.

For every function this diff introduces or whose doc comment this diff
changes:
- **Parameter semantics vs. real call sites.** If the doc describes what a
  parameter must contain (a length, a composed value, a specific
  encoding), pull up every actual call site's expression for that argument
  and confirm the doc's description matches it exactly — not "close
  enough." A doc that says "the header's length" when every caller
  actually passes `header.len + something_else` will mislead the next
  caller who reads only the doc. Missed on vlang/v#27880 (GitHub Copilot,
  pullrequestreview-4875246955): `pad_initial_payload`'s `header_len` doc
  never mentioned it must include the packet-number field length, even
  though its one real caller already did.
- **MUST-X-before-Y ordering vs. existing callers.** If the doc states a
  required call order ("callers MUST call A before B"), grep every
  existing caller of B (including test files) and confirm each one
  actually calls A first. Do this both when the function is new AND
  — separately — every time a LATER commit tightens or adds such an
  ordering rule to an EXISTING function's doc comment; a caller written
  before the rule existed is not automatically compliant with it. Missed
  on the same PR: `parse_retry_packet`'s "MUST call
  verify_retry_integrity_tag first" sentence was added in a later round
  than the test that called it in the wrong order — the repeat-offender
  contract re-derivation (Phase 0) checked the tightened function's own
  body against the new rule, but never swept its existing callers.
- **Two specific triggers to watch for, since neither is caught by any
  other angle:** (1) a NEW function written inside a FIX commit — fix
  verification checks "does this satisfy the reported finding," not "does
  this new function's doc fully specify its contract"; (2) a doc-only
  contract-tightening edit to an EXISTING function that changes no runtime
  behavior — the "impact analysis before narrowing behavior" check (Phase
  4 of `/review-respond`) only fires on BEHAVIORAL changes, so a doc-only
  clarification slips past it with no test to catch the resulting
  inconsistency.
- **Each new sentence is held against each new test and each place (rev 139).** Put every
  sentence the round adds to the docs, the help and the messages beside the tests the round adds,
  and look for a test whose expected result the sentence denies. A sentence with no exception in
  it speaks for every kind of place and state the program tells apart: run it on each. A message
  that says what the program left alone is compared with what it did before printing it. Missed on
  vlang/v#31848 (adversarial round 12, 2026-11-25): the docs said "If no entry of the tool is
  there, it only names the tool", and `test_a_moved_aside_folder_stays_while_a_lock_in_it_is_refused`,
  written the same day, has no entry there and expects the wipe to fail; and a summary said of a
  lock file that it "was left as it is" after the wipe had set its mode to 0600.
- **A claim that something doesn't exist is a search result: search for the
  concept.** Before writing "X has none" in a comment or doc, grep the concept
  and read the hits, rather than one guessed name. Missed on graphify#161:
  "`params` has none builtin declares" came from a grep for `MethodParam`, and
  builtin declares `FunctionParam`.
- **A comment that hands a guarantee to another function is a claim about
  THAT function — read it.** "X stays private (test_private)", "bounded by
  the caller's cap", "validated upstream" each name a delegate. Open the
  delegate and confirm it covers every case the new code lets through. Two
  predicates for one concept (`is_test_file`, any `*_test.*.v`, versus
  `test_private`, `_test.v` only) are the usual gap. Missed on graphify#149
  (round 2): `sees_in_module`'s doc said another test's declarations stay
  private through `test_private`, which does not cover `b_test.c.v`.
- **A field's doc that names its consumers goes stale when the diff adds
  one.** When new code starts reading an existing field, grep the field's own
  doc for "only", "used by", or a named function, and update it. Missed on
  graphify#149 (round 2): `DeclSite.no_main` still said only a type alias's
  lookup used it.
- **Prose docs (README, design notes, changelog lines) state behavior too.**
  Check each sentence the diff adds against the code's actual condition, word
  for word: "a `-d` option" for a predicate that also accepts `prod`, `test`
  and `js` understates it. Missed on graphify#149 (round 3).
  Check it end to end (rev 102): run the documented case through the top-level command and
  its dry run, not only through the function that implements it, and read every
  standard-library helper the sentence relies on on each platform (`os.home_dir` reads
  `USERPROFILE` on Windows; `os.is_abs_path` accepts the drive-relative `\cache` there). Missed
  on vlang/v#31848 (adversarial round 1, 2026-11-08, 5 findings): the help said entries are
  kept when "a directory is in the way" of the lock, true of `claim()` alone but not of a full
  wipe, which sorts the directory first and removes it; it named `HOME`, which Windows ignores;
  it said relative paths are ignored, and `\cache\roots` was accepted.
- **The commit message and the PR body are docs too (rev 150).** Each sentence of them that says
  what another tool does ("the C backend does not include the header") or that the output did not
  change ("byte-identical") gets a comment-ledger row, checked like a comment: a claim about
  another tool against every mode of that tool that reaches the case (its default output, its
  portable or object output), and "identical" against the diff of the two outputs, which names
  every remaining difference (a build hash counts). The detector reads files only, so write these
  rows by hand from `git log -1 --format=%B` and the PR body. Missed on vlang commit `11e97c8a30`
  (adversarial round of 2026-11-28, 2 findings, confirmed by 3 of 3): the message said the C
  backend does not include `pthread_helper.h`, true of its default output while its portable
  output writes the header's text; it called the C backend's output byte-identical over a measured
  one-line difference in the embedded build hash. The fix of the first then said "as under the C
  backend's gc.h", and the C backend writes its own `v_gc_` redirects instead; a run caught that.
  **"Fails before the fix" is run per test it names (rev 199).** A sentence in the PR body, the
  commit message or a comment that says tests fail without the change is one claim per test
  listed under it. Run each on the base with the test file copied in, and write the result
  beside the sentence. A test that pins behaviour an earlier change gave passes on base: say so
  in the text. Missed on vlang/v PR 36091 (adversarial round 1, 2026-12-24, 2 of 2 refuters):
  the body said of its tests "each failing before the fix", and the OpenSSL test, added with
  no code change behind it, passed on base.
  **A general sentence with a counted exception is run over the whole table (rev 182).** "X holds
  for a 32-bit operand, with one exception" claims every operand type, position, operator and file
  mode that the words cover. Take the types from the compiler's list, not from the change's tests,
  cross them with each mode that changes a type's meaning (a translated file, another target), and
  run one row per cell on base, head and the reference. The artifact is that grid: a line for
  every type of the compiler's list, the platform `int` included, a column for every mode, and in
  each cell whether the sentence holds. A list of the rows the change altered is not it: a type the
  change leaves alone can be the one that breaks the sentence. Each cell that breaks it is a
  finding in the text, also when base gives the same value. Write the exception as a rule that
  can be checked, not as a count. Missed on vlang/v PR 34195 (adversarial round of 2026-12-14,
  3 of 3 refuters): the PR text gave one exception for translated files, a literal on the left
  of an `i32`. An operand of type `int` there broke the sentence on either side; the table of
  differences had rows for that kind of file, and none for that type.
- **A sentence is held against the rest of its paragraph (rev 188).** For each sentence that says a
  kind of item is, or is not, treated some way (an input bound to a variable is not counted),
  find every other sentence near it whose words also cover that item (each fixed register of an
  input is counted). Where both cover one input, run it: one of the two is false for it, and
  the general one gets its exception. Split each kind by the properties the code branches on before
  you look, since both sentences are true of the input the author had in mind.
  Missed on vlang/v PR 35178 (adversarial round 2, 2026-12-18): those two sentences stood in one
  paragraph of the docs, and an input of constraint `"a"` bound to a variable is counted. The
  rule above looks for a stated exception; here none was stated.
- **A commit message's sentences about cause and count get ledger rows (rev 197).** Each
  sentence of the commit message and the PR body that says why something happened, what a change
  covers or how many of something there are is a comment-ledger row, about the project's own code
  too. Recount a number over the noun the sentence uses, by a command that lists the members by
  name: for "cases", break each site and read which cases fail. Read sites, variables, loop
  bodies and files are other nouns, and each can give another number.
  Missed on the review-tools fix of the gate test's short-hash width (adversarial round,
  2026-12-24, confirmed by 3 of 3): the message gave the number of places that read a hash as
  the number of cases that compare one.
- **A sentence that says which inputs base got wrong is run on the ones it may get right (rev
  206).** "Any other value gave a wrong result" in a commit message, PR body or comment covers
  every value but the exceptions it names. Write what base computes with the bad value left in
  (which factor, mask or shift it goes through), and find the values for which that has no
  effect: zero, the neutral element, a multiple of the factor, a point of small order. Run each on
  base, beside one ordinary value that must come out wrong. One that comes out right goes into the
  sentence as an exception, or the sentence says "could".
  Missed on vlang/v branch `claude/project-thread-bcqg7y` (adversarial round 1, 2026-12-27, not
  refuted): the message said that a receiver holding any point but the identity gave a wrong sum.
  Base multiplied the old point by a power of two, so every point of order two, four or eight
  dropped out and the sum was right. The pass ran three receivers and none of those.
- **A before/after list in a commit message is run on base, outcome by outcome (rev 217).** A
  sentence that lists what base did for a class of inputs ("before, such a hello got A, B or C")
  gets one run on the base build for each outcome it names; an outcome no input of the class
  reaches is false. Beside the runs, read base's own check order for the whole class: a check that
  ran earlier and answered first makes the later outcomes unreachable. The list is never written
  from the diff (hard rule 4). Missed on vlang/v PR 38423 (adversarial round 1, 2026-12-28, 1 of
  10): the message said a hello that does not offer TLS 1.3 got missing_extension for no key
  share or a key share that is no point. Base checked the versions first, so that hello got
  handshake_failure, or missing_extension for the versions; the key-share checks never ran.
- **A cause is settled on the state the failing run had (rev 197).** When two readers of one
  thing disagree (a test and the program under test, two tools, two runs), list every difference
  between them: the program each one starts (`command -v` in each one's own environment),
  environment variables, configuration, time. Vary one at a time on state copied from a failing
  run. To say that a difference plays no part takes that run. A state built by hand can lack what
  makes the difference matter: list what the captured state holds (every file of its store, its
  indexes and caches, its settings) and give the built one each of them, or capture the state.
  Missed on the same fix (confirmed by 3 of 3): the git versions of the test and of the gate
  were ruled out on repositories built by hand with no multi-pack-index; the test's own clone
  has one, and with it the two printed short hashes of different lengths.
- **Every error a changed dispatch returns is a row per kind of input (rev 163).** When the diff
  changes how input is sorted into handlers (a frame type, a message kind, a token), list every
  error the changed code returns, run one input of each kind on base and head, and write the code
  each gives. A code that changed is a sentence in the commit message, also when the new one is
  the one the specification names. A comment or message that says when a check fires ("as soon as
  its type is read") is checked against the bytes the code reads before it fires. Missed on
  vlang/v PR 28164's h3 client fixes (adversarial round of 2026-12-06, confirmed 3 of 3): an empty
  CANCEL_PUSH or GOAWAY on a request stream went from H3_FRAME_ERROR to H3_FRAME_UNEXPECTED with
  no word in the message, and the comment said a refused type is refused as soon as its type is
  read, while the reader waits for the length too.
- **A subsystem is one consumer per operation (rev 104).** When a comment says what a
  subsystem of another tool does with the input ("V's ORM skips it", "json ignores it"), each
  operation that reads the input is a consumer of its own: `create table`, `insert`, `select`
  and `update` for an ORM, encode and decode for a codec. Run the program through each one;
  when they disagree, the comment names the ones it is true of. Missed on vlang/v PR 31981
  (adversarial round 8, 2026-11-09): "V's ORM skips `@[skip: x]`" was checked through
  `create table` only. V's `insert` still writes that column and panics, while fastc drops it
  everywhere.

- **A diagnostic names the token the user wrote.** For each error message a change adds or
  reuses, build the smallest program that triggers it and read the text: the name it prints
  must be the spelling in the source (`os.Result`, not `os`). Missed on PR 31981 (adversarial
  r3, decl.v:3170): the refusal named the module for a qualified embed.
- **A comment about the project's own code has a row too, a test's included (rev 181).** The
  detector of the next bullet lists comments about another tool. Its count is silent on the others,
  so "no new comment states what another tool does" never closes the comment ledger. Every comment
  sentence the diff adds or edits gets a row: in the code, above a test, above a constant that
  holds a test program, and inside that program. Beside the sentence stand the lines that show it.
  For `each`, `every`, `all`, `only`, `never` and a count, list the members the word covers, one by
  one, with the line for each; one member for which the sentence is false makes it a finding.
  **Each row quotes its sentence, and the rows are counted.** Write the number of comment sentences
  in the diff (the added and edited comment lines, read top to bottom, test files included) beside
  the number of rows. One line for a file or a group ("test comments: match the code") is no row,
  and a ledger with fewer rows than sentences is unfinished.
  Missed on vlang/v, FastC's `@[noreturn]` call as an arm of a value `if` (adversarial round 1,
  2026-12-17; the refuters split, reading settled it): a test comment said "Each function prints
  its own value", and of the program's functions only `fail`, one arm of `chain` and `main` print.
  The ledger of both inline passes had one row, for a sentence about what valid V allows. A first
  blind pass with this bullet, which did not yet ask for quotes and a count, wrote "Test comments:
  match the code" over that sentence.
  **A sentence about what a build or a run needs is read once per platform (rev 214).** "Needs
  X to build", "works without Y" and "with or without the flag" are true or false for each
  platform's own files. List the files each platform compiles (name suffixes, `$if` blocks,
  flag lines) and find X in each list; a run on the review machine shows one of them. Where X
  is in one platform's files only, the sentence names that platform, or it is a finding.
  Missed on the same vsl branch (same round, 3 of 3 refuters): a test file's header said the
  module needs the CUDA headers to build. The only include lines are in the Windows flags file,
  added by the same branch; Linux and macOS set paths and libraries and read no header. The
  ledger row was a run without the flag, on Windows. Sharpens the rev 119 bullet below, which
  names `$if` branches behind a behaviour, not the files a platform's build reads.
- **A cited section is quoted, one row per citation (rev 185).** A comment, doc or error text that
  names a section (an RFC, a manual page, another project's doc) gets one ledger row for each
  section it names, and the row quotes the words of that section that say what the sentence says.
  "Section read" is no evidence. The quote stands in quotation marks, copied from the document; a
  paraphrase ("the field is required") is no quote. Beside it stands the part of the sentence it
  carries: who acts, on what, and what decides. A row holds one section, never two. "True, but not
  stated", "a policy" and "true in spirit" are the result "not in that section", which is a
  finding. Two sections behind one sentence are two claims: each has to carry
  the whole sentence, or the sentence is split so that each half names its own source. A section
  that says something near it (that a field must be present, and not what it means) is a false
  citation and a finding. The section is opened in this pass, in the document the project follows.
  **The rows come from `detect_cited_sections`.** It is in the batch and numbers one line per
  section of an RFC that it reads in a new or changed sentence (it misses some, so add those by
  hand); name a changed `.h` or `.c` file to the
  batch yourself, since it picks none. Copy its lines into the ledger before reading a section and
  fill each one. The count under the ledger is the detector's count plus the rows added by hand
  (sections it missed and sections of other documents); a line without a quote is a row that was
  not checked, and a pass with one is not finished.
  Missed on vlang/v branch `claude/quic-tls-server-handshake` (adversarial round 2, 2026-12-19, set
  aside by a finder, settled by reading both): "RFC 9001 §8.1 and RFC 7301 §3.2: the server's
  order decides". Only RFC 7301 says that. The ledger of the pass before had the row, with the
  evidence "sections read".
- **A sentence about an input names an input that reaches its line (rev 205).** When a comment or a
  doc says what the code does with some input ("a key given twice keeps its last value", "an empty
  line is skipped here"), its ledger row holds that input and a run from the program's
  outermost entry to that line. An earlier check that refuses the input makes the sentence false
  there: a finding, also when the line alone would do what it says.
  Missed on vlang/v branch `claude/quic-tls-server-handshake` (adversarial round 1, 2026-12-18, 3 of
  3 refuters): the doc of `select_key_share` said what happens with two shares for one group, which
  the parser had already refused.
- **A promise in a doc is run at each field's limits (rev 205).** "Rejects settings that
  cannot work", "reads all records": list the fields or forms the sentence covers. For each field,
  run the smallest and the largest value that the format can carry, and the two beyond them
  (an empty value, one longer than its length field can say). For a format that holds several of a
  thing, run each way it can hold them: one per container, several in one, other data
  between them. The row is the grid, one result per cell; one wrong cell makes the sentence false.
  Missed on vlang/v branch `claude/quic-tls-server-handshake` (adversarial round 1, 2026-12-18, two
  suspicions the finders had set aside, confirmed by running them): `new` took ALPN names of 0 and
  256 bytes, and one PEM block with two certificates in it was loaded as one.
- **Every text of the commit is searched for citations, and a permissive rule needs its
  sentence (rev 210).** The citation search reads the commit message, the PR body and the
  comments of the test files as well as the source comments, and every document they name, not
  only the one the change implements (rev 150 made the message a doc and rev 185 made a citation
  a quote; this joins them). A sentence that says a document tells an actor to ignore, accept or
  skip something rests on a quoted sentence that says so; a section that only makes it possible
  (a length prefix that lets a reader skip an entry) is not in that section. Missed on vlang/v
  branch claude/quic-server-hello-alerts (adversarial round 1, 2026-12-22, confirmed by 3 of 3
  refuters): the commit message and a test comment said RFC 6066, section 3, tells a server to
  ignore a name of a type it does not know; the section says only that later types start with a
  length field and that names may be treated as opaque. The ledger of the pass held quoted rows
  for the sentences of the source comments that cite RFC 9846 and none for the test comment or
  the message.
- **A cited section and a quoted sentence are run against the text of the RFC (rev 210).** For each
  RFC the commit names, in any text of it, run this on every changed file (<rfc> is the text
  of the RFC, <base> the file before the change; the batch does not pass `--rfc`, so it is by hand):
  `v run "${CLAUDE_PLUGIN_ROOT}"/detectors/detect_cited_sections.v --rfc <rfc> <file> <base>`
  Exit 1 means a FLAG line or something that was not checked. A FLAG line is a finding until
  the sentence is rewritten or the right section is quoted; an ok line says only that the words
  are there, and a verb the section does not use can flag falsely: read the section. A
  `not checked:` line is a row to do by hand, never a pass. The detector is a partial first pass:
  it misses citations, quotes and claim words, so exit 0 does not show that a text is right, and
  each cite is still read against its section (the `--rfc mode` block in its source). A
  commit message or PR body is run with `--prose`.
  Missed on
  vlang/v branch claude/quic-server-hello-alerts (adversarial round 2, 2026-12-23, confirmed by 2
  of 2 refuters): a test comment said RFC 9846 section 6.2 gives each alert a number; 6.2 has
  descriptions and the numbers are in the enum of section 6. Round 1 had one false citation too
  (RFC 6066 section 3), so the class came back in two rounds.
- **A checker of another document is run on a real copy of it, one form at a time (rev 210).**
  Reading the checker and planting mutants finds what its author thought of; the document holds
  forms the author did not. List them from a copy of the document with a command, never from
  memory: the lines in column 0 that are no numbered heading, each line that ends in a hyphen,
  each page break with its header and footer, each shape of the line that names the document.
  Each form gets an input, a fixture and a run, and the output is read against the document. Run
  every mode under another name too (a commit message in a file that does not end in `.md`),
  each lookup with an id that is only the prefix of another, and a file that lacks each line the
  checker looks for. A form with no fixture is a finding. "The lookup is exact equality" is a
  reading: write a file with sections 6.1 and 6.10, cite one, and run it. A checker that reads the
  words next to a cite gets one false word in each place a claim can stand: before the cite, after
  it, past a bracket or a comma, after `and`, in a heading only, after a `!`. A false word that
  prints ok is a finding. Missed on review-tools rev 210 (two blind passes of rev 210,
  2026-12-23, 8 and 9 of 14 caught): the first named the skipped cites but not a quote broken at
  a hyphen, an unnumbered heading that ends no section, a message read without `--prose`, a
  prefix section number or a file with no name line. The second missed the prefix number again
  (read, not run), a claim word only in a heading and `!`, and passed `RFC 9846 section 6.2
  (Error Alerts) says zebras are fatal.` and `zebra alerts are in RFC 9846 section 6.2 and fatal.`
- **A sentence that says all, every, each or never is checked against every row (rev 210).** In a
  comment on a table of test rows, a list of cases or a set of branches, the claim is read against
  each member, and the ledger row says which were read. Missed on vlang/v
  branch claude/quic-server-hello-alerts (adversarial round 2, 2026-12-23, confirmed by 1 of 2
  refuters): the comment of a refusal table
  said all rows list the same
  groups as a valid hello; the X25519 row lists others and takes the first hello only, so the
  second-hello X25519 path had no test.
- **Every new comment that says what another tool does gets a probe (rev 101).** Run
  `detect_external_behavior_claims` (in the batch; it lists the comment lines the diff adds
  that name V, its parser or checker, the C backend, GCC, Clang, TCC or MSVC, or say the code
  mirrors or matches something; since rev 144 also an operating system or its C library, and
  every new line of a comment block that has such a line). Give each line a row in the comment
  ledger: the claim, and the program that confirms it, run through every consumer the change names, not one. A claim
  checked through one consumer is unverified for the rest. Every row is also checked against
  the code the comment describes and against the other comments on the same rule: a sentence
  true of the other tool but narrower or wider than this code is a false claim about this code.
  **The code, not its comments (rev 126).** A row for a doc or page line about what another file
  does (a Detectors row, a README line about a script) quotes the line of that file's code, or a
  run of it, that shows the claim. That file's header is a claim too: where the two disagree, the
  code decides and the header is a finding. Missed in review-tools rev 122 (2026-11-22): its new
  Detectors row said `detect_struct_wrapped_resource_leak` reads the batch's base copy as its
  regex and finds nothing, as its header said; its code has ignored an existing file in that
  slot since the V port, and a batch run flags the known-bad file.
  **A comment about the system is a claim about another tool (rev 144).** An operating system,
  its C library and its calls are other tools: a comment that says what Windows,
  `GetFullPathNameW`, glibc or "the system" does gets a row and a probe on that system, through
  the call the code makes. A claim's subject can sit on another line of its block ("Windows
  makes a path into another ...: it drops the dots and spaces at the end of each name"), so the
  detector lists every new line of a comment block that names one. Missed on vlang/v#31848
  (adversarial round 13, 2026-11-26): the doc comment of the new public `winpath.full_path` and
  a comment beside it said `GetFullPathNameW` drops the dots and spaces at the end of each name;
  it drops them from the last name only, and one dot from any other (`C:\r\mid \leaf` keeps its
  space). The detector listed neither, and round 12 had found another false sentence in the
  first one.
  **C itself is another tool, and a comment that did not change can stop being true (rev
  154).** A comment that says what the C language or its compiler does ("C has one namespace")
  is listed by the detector (`C has`, `C's`, `in C`, `C namespace`, `C compiler`, `C standard`;
  not the bare word C, which binding code uses in most comments). And a function whose body
  changed under a doc comment that did not is listed by `detect_misplaced_doc_comment`: its doc
  gets a ledger row read against the new body. Missed on graphify gc-giant-blocks (adversarial
  round 1, 2026-12-01, 2 findings): "C has one namespace, so ... one the caller can see none of
  is undeclared" was listed by no run (V refuses a C call no file declares), and
  `c_binding_callee` returned none for split ids under a base comment saying the call reaches
  each copy through variants_of.
  **V and its test runner are another tool too (rev 218).** A comment that says what the
  language or `v test` does (what a failed `assert` skips, when a `defer` runs, which exit `v
  test` runs again) gets a ledger row and a probe in each place such code can stand: in the test
  function itself and in a helper it calls, in a script and in a module. Missed on `v timeout`
  branch `claude/zealous-gates-360e5e` (adversarial round 1, 2026-12-24, 1 of 10 findings, 3 of
  3 refuters): a comment written in the fix of an inline pass said a failed assert ends the test
  without its defers. That holds for an assert inside a helper only; in the test function the
  defers run. The pass that wrote it had closed its comment ledger before the fix.
  **A workflow's and a script's comments are claims too, and so are the garbage collector's
  (rev 146).** The detector reads the `#` comments of `.yml`, `.yaml` and `.sh` targets, and the
  batch selects those files; it lists Boehm, libgc and `GC` as another tool. A comment about what a
  step counts or measures is probed in the tool's own source: the line that prints what is counted.
  Missed on graphify `a7b43ac` (adversarial round of 2026-11-27): two comments in `ci.yml` said the
  warnings the step counts are for a large block Boehm "refused"; Boehm prints that warning when it
  gives out a block with blacklisted pages (`thirdparty/libgc/gc.c:13398`), and a refusal ends in
  the abort at `gc.c:18672` or a NULL return at `:18674`, neither of which the step counts.
  **A quantifier quotes its condition (rev 147).** A new comment or doc line that says `every`,
  `all`, `only`, `never` or `always` about another tool gets a ledger row that quotes, from the
  tool's source or documentation, the condition the word summarises, next to the line; the
  detector marks such lines `[quantifier]`. A summary of a reading is not a quote of it. Missed on
  graphify `gc-large-blocks` (adversarial round 3, 2026-11-28): the fix for the line above said
  Boehm "warns of every large block it gives out with blacklisted pages"; the source warns only
  when `size_needed > BL_LIMIT && size_avail - size_needed > BL_LIMIT`, and the pass had read it.
  **A list of cases is a claim that it is complete (rev 162).** A doc or comment that lists the
  cases of something ("the two differ where `dst` exists: ...") is checked for what it leaves
  out, not only for whether each item is true. Take the cases from the whole text of each
  system's documentation of the call (the description and remarks, not only the error list) and
  add two axes that kinds of object do not cover: how the arguments relate (the same file through
  two hard links, the same path) and how they are spelled (a separator at the end, a relative
  path). One row each, run on every system the doc names. A case that differs and is not listed
  is a finding, unless the doc says its list holds only the cases the tests pin. Missed on vlang
  branch `os-replace-file` (adversarial round 1, 2026-12-06, 3 of 7 findings): the doc comment
  of the new `os.replace_file` listed four differences, each true. The brief took its cases from
  the ERRORS section of `rename(2)`, and its axes were kinds of `src` and `dst`; the page's
  DESCRIPTION says that for two hard links to one file `rename()` "does nothing" (Windows
  removes `src`), and a separator at the end of `dst` is dropped on Windows and refused on POSIX.
  **A sentence that names one cited line as the thing lists the others (rev 148).** A comment or
  doc sentence that says something is the one at a cited line ("a refused block is the abort at
  `gc.c:18672`") is a claim that no other path gives the same outcome. Its ledger row lists every
  exit of the cited function (and of the functions it returns through) that ends in that outcome,
  with its line; opening the cited line confirms only that the line exists. The detector marks such
  lines `[identity]`, a sentence that runs over two lines included. Missed on graphify
  `gc-large-blocks` (adversarial round 4, 2026-11-28): the rewrite cut to "cite the source line"
  kept "a refused block is the abort at gc.c:18672"; `GC_alloc_large` also refuses by returning
  NULL at `:18674`, and the pass had opened only `:18672`.
  **A fix to one sentence is a search for its twins (rev 144), and so is a change of what a
  platform gets (rev 208, below).** When a fix changes what one
  sentence, message or comment says (adds an exception, rewords an outcome), grep the docs, the
  help text, the output messages and the comments for the phrase it changed and for the outcome
  it qualifies (`the wipe fails`, `left as it is`), and give each hit a row checked against the
  same case. Missed on vlang/v#31848 (adversarial round 13): round 12's fixes added "unless the
  lock file alone keeps a folder V moved aside" to one docs sentence, and reworded one summary
  text that said a lock file "was left as it is" after its mode was changed. The twin docs
  sentence ("stays, and the wipe fails and names it", false when no entry of the tool is there)
  and the twin text, for a lock file that cannot be opened, kept the old claim.
  On a rerun, every comment line the fix adds or edits gets a row too. The detector reads
  whole-line `//` comments only; a trailing comment after code needs a row by hand.
  **A change of what a platform gets is a search for the old choice (rev 208).** When the diff
  changes which build, library, archive or backend a platform, compiler or flag combination gets
  (a prebuilt archive swapped for a source build, a system library for a bundled one), the
  sentences that described the old choice sit in lines the diff does not touch, and no detector
  lists them. Name the old choice each way a text can: its path, `prebuilt`, the library's name
  beside the platform and the compiler ("linked on Windows with tcc"). Grep for each in the
  touched files, in the files that share their build tag (`*_d_gcboehm.c.v`), in the tests and in
  the docs. Each hit gets a ledger row read against the new choice and against each combination
  the change leaves on the old one (`-d dynamic_boehm` still links the archive). A sentence now
  true of other builds than it names is a finding. These rows are written by hand and counted
  apart under the ledger: "grepped, N hits, N rows". Missed on vlang branch
  `claude/heuristic-feistel-84e293` (adversarial round 1, 2026-12-25): the change made tcc on
  Windows compile the Boehm collector from source. `gc_startup_d_gcboehm.c.v` and two tests under
  `vlib/v/tests`, none of them in the diff, still said the prebuilt libgc is "linked on Windows
  with tcc".
  **User docs get rows too (rev 111).** Pass each touched `.md` file with its base copy: the
  detector then lists every new prose line, whether or not it names a tool, since a docs
  sentence about a check describes the check's model of another tool. A sentence whose effect
  depends on a condition ("as its padding may take it") is probed on each side of the
  condition; stated as a fact, it must hold on both. Missed on vlang/v PR 31407 (adversarial
  round 15, 2026-11-14): "an alignment directive ... ends the prefix" was never in the ledger.
  **The batch feeds the docs rows (rev 120).** `run_detectors.v` runs this detector on every
  `.md` target, and its no-arg mode selects changed `.md` files; when you name the targets,
  name the touched `.md` files too. Before writing the ledger, check that the batch log's
  `=== run_detectors:` line names a base and that a `detect_external_behavior_claims.v` line
  sits under each touched `.md` target, and take that line's count as the docs rows' count. The
  base is the merge base with `master`, else `main`, else the branch `origin/HEAD` names (rev
  122); where none exists, pass `--base <rev>`: with `base none` every line of the file is
  listed (over 4000 for this file). A target the log shows with `(no detector applies to this
  file)` got no rows from the batch: give its new lines rows by hand, or write why it needs
  none; a name shown as `--- skipped:` was not scanned at all, so check its spelling (rev 122).
  Missed on vlang/v#31848 (inline pass after adversarial round 10, 2026-11-21): the runner gave
  the detector `.v` files only, so `doc/docs.md` ran no detector and none of its 108 new lines
  had a ledger row; a `/vreview` of the PR under rev 119 found the gap (2026-11-22).
  **The ledger has one row per listed line, counted (rev 111, verification).** Write the
  detector's count beside the ledger and give every listed line a row, even one that says "no
  claim about another tool"; a ledger shorter than the count is unfinished. A blind rev 111 run
  of the same diff got 46 lines from the detector, wrote 9 rows, and the `.p2align` sentence
  was not among them. Missed on
  vlang/v PR 31981 (adversarial round 7, 2026-11-08): "with a default V accepts and ignores it"
  had been checked through json2 output only, while V's comptime `attrs` records the flag; "an
  item starts after `;` or `,`, as V's parser forms it" was false; and a test comment written
  during the fix said "only when a name follows" beside code that also merges `pub`. A blind
  `/vreview` of the same commit under rev 101 found five of the round's six findings; the one it
  missed was that last comment, compared with V and not with the code beside it.

  **Artifact: comment ledger.** One row per line the detector lists, per comment sentence the
  diff adds or edits about the project's own code (rev 181), per line `detect_cited_sections`
  lists and per citation it missed
  (rev 210), per `FLAG:` or `not checked:` line of its `--rfc` runs (rev 210), and per comment line
  a rerun's fix adds: `file:line — claim — program and consumers run — code it describes and
  whether it matches — result`.

- **Probe a claim about another tool where the code relies on it (rev 105).** A comment that
  says what GCC (or another tool) does is probed in the configuration the comment is about, not
  in the one a fix produces. For a register-allocation claim, compile the program without the
  clobber or constraint the message suggests, at `-O0` and `-O2`, and print the placement
  (`# %[x]` in the template). Missed on vlang/v PR 31407 (adversarial round 7, 2026-11-08):
  "GCC puts a narrow `A` input in `rax`" had been probed with an `rdx` clobber present; without
  it GCC used `%edx` at `-O2`.
- **"No compiler does it" names the run that would have shown it (rev 188).** A sentence that
  another tool does not do something (shares, merges, warns, reorders) rests on a probe that found
  nothing, and a probe finds nothing also when it could not. Its ledger row holds three things: a
  control in which the same probe does see the effect, or sees a close relative of it; every
  optimization level, `-O0` to `-O3` and also `-Og`, `-Os` and `-Oz`; and the input in which the
  tool can know what the effect needs: the two values written as one constant in the function,
  not only passed in, once small and once too large for 32 bits, and both of one width (a C
  literal `5` is an `int`: beside a 64-bit variable it shares in no build). Where one build does
  it, the sentence names the build. A record that gives only the answer, without the program and
  the levels, supports no sentence: run it again.
  Missed on vlang/v PR 35178 (adversarial round 1, 2026-12-18): a README said that neither GCC nor
  clang gave a literal the register of a variable with the same value. GCC does, for an in-out
  output that starts as that constant, from `-O1` up; when the value comes from memory it does
  not, at any level. clang does too: for 5 at `-Os` and `-Oz` only, for 2 to the 32 from `-O1` up.
  The first record of this rev tried 5 up to `-O3` and said "clang at no level", the second
  added the levels and said "for size only" (`output_sharing.txt`).
- **A claim about what happens to an object later is traced through the rest of the run (rev
  107).** When a message, help line or doc sentence says what becomes of an object after the
  current step ("left for a later wipe", "kept from then on", "retried next time", "left as it
  is"), follow that object forward from the line that prints the claim through every step the
  run still takes: the rest of the function, then each pass the callers run afterwards. Any
  later step that can remove, change or reprocess the object in the same run makes the claim
  false. The function that prints the claim is the wrong place to check it, since the steps
  that break it come after it returns. Missed on vlang/v#31848 (adversarial round 5,
  2026-11-11): the wipe printed that a root moved aside during the wipe was "left for a later
  wipe", and the caller's clear-around pass removed that idle moved-aside folder in the same
  run.
- **A sentence that discloses one consequence covers one consequence (rev 115).** A doc
  sentence that states a mechanism and then one thing that follows from it ("what an entry is
  comes from the listing, so a file that the callback replaces by a directory is not entered")
  is read as the whole list. Write the list out: each kind the mechanism can record (file,
  folder, link), each thing the object can be when it is used (each kind, and gone), and each
  party that can change it (the caller's callback, another process). Run base and head on
  every pair. Then the docs name every pair that differs from base, either by a rule that
  covers them all or by one sentence each. A tree that nobody changes counts as well: when two
  sources disagree about an object at rest (Angle A, rev 115), that difference needs its
  sentence too. Missed on vlang branch `os-walk-windows-reuse-find-attrs` (adversarial round
  2, 2026-11-20, 2 of 8 findings): the docs named only "a file that the callback replaces by a
  directory". An entry listed as a link and replaced by a real directory is treated the same
  way, and base entered it; a file `x.` beside a folder `x` differs from base with nothing
  changing during the walk.
- **What the brief puts out of scope goes into the docs where a sentence could be read to
  cover it (rev 138).** A design brief's "out of scope" list is read by the author and the
  reviewer; the user of the function reads the doc comment. For each out-of-scope line, find
  the doc sentence a reader would take to promise it ("a directory that was replaced by a link
  is not entered"), and either narrow that sentence to what the code does or add the limit
  beside it. Then run the excluded case on base and head and write down what happens. A
  protection is named with its reach: which part of the path, which moment, whose change (the
  callback's own, the entry it was just given included). Missed on vlang branch
  `os-walk-linux-dtype` (adversarial round 1, 2026-11-25, 2 findings): the brief said a folder
  above an entry that is replaced by a link is still followed, and the docs said a replaced
  directory is not entered; a walk reported a file outside its tree, as base does. And the
  docs said an entry replaced by a directory "before the walk reaches it" is not entered,
  while the case that changed from base is the entry a `walk_with_context` callback has just
  been given.
- **A sentence about what the program does gets a row per platform branch (rev 119).** Where an
  `$if windows` (or any system) branch sits behind a behaviour, the program does two things. A
  docs sentence, help line or status text that states the behaviour ("will be moved aside on
  next tool build", "`..` is taken as the system takes it") is checked against each branch, and
  against each route that reaches the behaviour (Angle C, rev 119). A line printed on every
  system and true on one is a finding. Missed on vlang/v#31848 (adversarial round 9,
  2026-11-20, 2 findings): the candidate list told Windows users a default folder "will be
  moved aside", which a Windows build never does; and the docs said a `..` after a link is
  taken as the system takes it, which `v up` undid before the wipe ran.
- **A sentence that says when a value is given is read back from the value (rev 159).** "Code X
  when C" is also read "code X only when C". List every way the code can end in X: each call
  whose failure the function passes on as X, each mapping to X, and for each of them the causes
  of that failure that hard rule 5 lists (gone, too long, access denied, a name the system reads
  differently). Run each cause on base and head. A cause the sentence does not name gets its
  own sentence, or a run that shows it does not reach X. The comment ledger checks the
  sentence from both ends: a row for C giving X is half the row. And every comment of the
  branch that says what base does, test files included, is run on base in this pass, whichever
  pass wrote it: the ledger covers the branch's comment lines, not only those this pass's fix
  added (hard rule 6). Missed on vlang branch `os-walk-ext-dir-windows` (adversarial round 4,
  2026-12-02, 2 of 4 findings): the walk_dir doc said a listing error has noent "when it or a
  directory above it is gone"; the ledger row ran a removed folder and a removed parent, while a
  folder `x.` with no `x` beside it, and a path over the length limit with long paths off, both
  exist and give noent. A test comment from round 3 said master "reported the files of `gsp`
  under both"; no pass ran it, and master lists `gsp ` correctly.
- **A classification by status value names every producer of each value (rev 194).** When code
  sorts statuses, error codes or alert numbers into a meaning ("the certificate was rejected",
  "the peer closed"), a value can come from more than the one place the author had in mind: the
  local check, the peer's own report of the same failure (SChannel reports a fatal TLS alert
  that the server sends with the same certificate codes as its own check), a lower layer, a
  fallback backend. Write the artifact before judging the comments:
  1. **The list is read from the header, not from memory.** Read every code of the families
     that can carry the meaning in the header that defines them (`winerror.h`: `CERT_E_`,
     `TRUST_E_`, `SEC_E_`, `CRYPT_E_`; `errno.h`; the library's error header), one row each:
     in the list, or out with its reason. The rows left out are the near misses of the
     negative test (Angle J, rev 194).
  2. **Each value in the list gets its producers**, from the producer's documentation: who
     returns it, and for which cause. One input per producer is run, on every backend the
     comment names.
  3. **Each comment about the class is a ledger row per producer.** A sentence that says what
     the class means ("says that the server's certificate was rejected") and one that compares
     with another backend ("as net.mbedtls gives it") are false for a producer they do not fit.
     That is a finding in the text, also when the behaviour is wanted.
  Missed on vlang branch `claude/relaxed-shaw-1c8226` (adversarial round 2, 2026-12-24, 3 of 3
  refuters): `util.v` mapped SChannel's certificate statuses to
  `net.err_tls_certificate_invalid_code` so that they are not retried. A raw server answering the
  ClientHello with a fatal alert (bad, unsupported, revoked or expired certificate, unknown CA)
  got that code too with `validate: false`, while net.mbedtls gives one other code for all of
  them; three comments were false. The ledger had checked each comment against vschannel's own
  certificate check only. In the same round `TRUST_E_EXPLICIT_DISTRUST`, a chain-policy verdict,
  was missing from the list, and no pass had read the header.
  **A producer is also a route: every read and write that can meet the status (rev 195).** The
  same status can reach the code through the handshake, through a read or a write after it, and
  through each transport the module has (a one-shot request, a pooled connection, an HTTP/2
  stream). List every call of the backend that can return it (grep the low-level read, write and
  handshake calls and each wrapper around them), and for each one write what it keeps of the
  status: passes it to the classifier, keeps one value (a timeout) and drops the rest, or turns it
  into text. A sentence that says what a status gives ("returns code 11 and is not retried") gets
  one run per route, with the status arriving at that moment (an alert sent after the server has
  read the request, not only during the handshake), and the attempts counted.
  **A verdict is read from every peer that gives it (rev 195).** A sentence that names what the
  peer decided ("the server rejected the certificate") covers every way a peer says so. Take the
  list from the peers' own sources, not from the values measured: the table each TLS library uses
  to turn a verification result into an alert (OpenSSL's `ssl_x509err2alert`, mbedTLS and
  others), and the specification's rule on which alerts may carry the verdict (RFC 5246 §7.4.6:
  for an unacceptable client chain the server "MAY ... send a fatal alert", and names none). Run
  each alert on that
  list through each route, and give each status it arrives as a row of step 1. A value the sentence
  does not fit narrows the sentence or joins the list, with its reason.
  Missed on the same branch (adversarial round 3, 2026-12-24, on the README paragraph the round 2
  fixes added): "a fatal alert from the server ... returns `net.err_tls_certificate_invalid_code`
  ... and the request is not retried" held on the one-shot route only. Alert 48 or 42 sent after
  the server had read the request gave code 0 and five attempts on the default pooled route and
  on HTTP/2, because `VSchannelPooledTransport.read`, `VSchannelH2Transport.read` and
  `vschannel_write_error` keep only a timeout status (2 of 3 refuters). And alerts 40 and 51,
  which OpenSSL sends for a client certificate it rejects, arrive as `SEC_E_ILLEGAL_MESSAGE` and
  `SEC_E_DECRYPT_FAILURE`, which are not on the list, so the request is retried (3 of 3).
- **What a test reads is said in one place (rev 221).** A sentence that says what a test checks
  (in a README, a source comment, a commit message or the test's own comment) has to stay true
  each time the test changes. List every such sentence of the change, the commit message
  included, beside the test it describes: the Test sentences table. Keep one, in the test's doc
  comment, and turn the others into a pointer to it, or give each a row matched both ways
  against the test's code. A test comment states what the test asserts and what its helper
  returns, and nothing wider: no "each", "only" or "nothing else" that an input does not bear
  out. When the change replaces a mechanism, search the docs of every module that used the old
  one for its words. A heading or paragraph put into the middle of a doc is read with the
  paragraph after it, whose "it" now points at the new text. A sentence that sends the reader to
  another document for something (its limits, its list of targets) is followed: the row quotes
  the passage there that holds it, or the pointer is a finding. Missed on vlang branch
  `subtle-value-barrier` (adversarial rounds 1 to 7, seventeen confirmed): the commit message
  said the tests check that each helper's result comes straight from the barrier, a README said
  a test reads the machine code of the selections, and comments said nothing may be combined
  with the mask afterwards. Each was wider than its test, each fix reworded one copy, and the
  README of a second module still described the mechanism the change had removed. Existing
  rule: "A sentence reaches as far as its test table" (rev 201). Why it failed: it was applied
  to one sentence at a time, and the same statement stood in three places.
- **A sentence reaches as far as its test table: route x moment x input (rev 201).** A README,
  doc or test comment that says what happens names a set of cases, in words or by implication:
  the routes (each transport and setting: pooled, one-shot, HTTP/2 on; read and write), the
  moments (during the handshake, after the request, after part of the response) and the inputs
  (each alert, each status). Write that set out as a table before the ledger rows, one axis per
  kind, each axis taken from the code and from the registry, never from the sentence's own words:
  1. **A family named by examples is the whole family.** "such as unknown_ca, bad_certificate"
     names every member, read from the registry that defines them (IANA's TLS alert registry for
     alerts: certificate_unobtainable, bad_certificate_status_response,
     bad_certificate_hash_value and certificate_required are certificate alerts too). Each
     member is a row: run, or out of the sentence with its reason.
  2. **Every cell is a test row or a run written down in this pass,** or the sentence is narrowed
     to the cells that are. A section that says it covers two moments needs each of its
     sentences run at both; a sentence that contrasts routes ("on other routes the error only
     says ...") needs each of those routes run with each kind of input.
  3. **What the message says is a cell too.** "The error's code and message give the status" is
     checked per route and per status: follow each status to every function that can build the
     message (a request error may hand a status on to a connect error that writes its own text).
  4. **A test comment that names its coverage is matched both ways.** For "the rows are the
     alerts the README names", "each row backs a sentence", "on every route", "any other alert":
     map each row to its sentence and each named item to its row, and read the quantifier
     against the rows the table holds. A named item with no row, a row with no sentence, a route
     where the claim does not hold, and "any" over a sample are findings.
  Missed on vlang branch `claude/relaxed-shaw-1c8226` (adversarial round 4 on `bf85583ddc`,
  2026-12-25, 5 of 7 findings, and one more found by the inline pass on the fix): the README said
  that with `disable_connection_reuse` the error gives the Schannel status and elsewhere only
  says the read failed, but an alert during the handshake kept its status on every route, and
  `internal_error` on the one-shot route came back as "Failed to connect to host"; its "such as"
  list of certificate alerts was false for alerts 111, 113, 114 and 116, which keep their status
  and are retried; the alert table's comments said its rows were the README's alerts (no row for
  `bad_certificate`, `certificate_revoked` or `certificate_expired`, a row for alert 49 the README
  does not name)
  and that a certificate alert gives code 11 on every route (pooled HTTP/2 gives code 0, as the
  README says); and, in the fix, "any other alert" over the three the table runs.
  **An option's help text is such a sentence, and each of its clauses is a cell (rev 218).** A
  help line that says what an option changes ("only CMD itself is ended then, not what it
  started") states two behaviours: what still happens and what no longer does. Each clause gets
  a test row in the mode the option sets, and a planted early return in that mode's branch has
  to fail one of them. Missed on `v timeout` branch `claude/zealous-gates-360e5e` (adversarial
  round 1, 2026-12-24, 1 of 10 findings, 3 of 3 refuters): the tests showed that with
  `--foreground` what the command started was left alone, and none that the command itself was
  ended at the limit; a planted return before the kill passed every test on Windows and Linux.
- **One error, one row per path that meets it (rev 201).** When the change classifies an error
  on some paths (a read wrapper, a write wrapper, a pooled and a one-shot transport, a request
  and a connect error), list every path from the low-level call up to the caller, and per path
  what happens to the error: classified, kept as text, handed to another builder, or dropped
  because data has already arrived (a response with some bytes read takes the error as the end of
  its body). Run each path with the error arriving before any byte and after part of the response.
  Paths that differ get the same handling or a sentence each; a "same on every route" sentence
  over them is a finding. And each branch the change adds is reached: read the low-level call's
  source for the statuses it can record. A branch no input can reach is removed or stated as
  unreachable, and a comment or commit message that says the status arrives there is a finding.
  Missed on the same branch and round (3 of 7 findings): `internal_error` on the one-shot route
  went from `vschannel_request_error` to `vschannel_connect_error`, which drops the status; a
  one-shot response that alert 48 cut off after 2 of 100 bytes came back as status 200 with the
  short body, because `vschannel_finish_response` takes an error as one only when nothing was
  read, while the pooled route gave code 11 (the user kept it as a stated limit); and
  `vschannel_write` records only an `EncryptMessage` failure or a socket error, yet the change gave
  `vschannel_write_error` a certificate branch and the commit message said alerts arrive "through
  `vschannel_read` or `vschannel_write`".
- **"X ignores Y" is checked against every reader of Y that the mode can reach (rev 194).** A
  sentence that a backend, mode or path does not use an option claims every route the call can
  take in that mode: a retry, a redo after a failed handshake, a fallback into another backend.
  Find the option's readers in the whole module, not in the files of the backend named, then
  trace from the mode's entry to each reader (graphify `shortest_path`). A reader that is
  reached, also on one failure only, makes the sentence false: name the route, or narrow the
  sentence. Missed on the same branch and round (a suspicion the finders set aside, which the
  user called concerning): a test comment said the vschannel backend ignores `verify`. The pass
  searched `.verify` in the vschannel files only, while `vschannel_retry_handshake` redoes the
  request through net.mbedtls on `SEC_E_INVALID_TOKEN`, and net.mbedtls reads `verify`.
- **A difference from base needs the user's decision, quoted with its question (rev 159).** A
  record, brief or review that says "the user decided" quotes the question and the answer word
  for word. A paraphrase is not a decision. Before a pass, list each output where head differs
  from base (Angle B, and the base-vs-head rows of hard rule 4), and match each to a quoted
  question that named that kind of output. A difference that no question named goes to the
  user, also when the docs already state it: a doc sentence the author wrote is not the user's
  answer. Missed on vlang branch `os-walk-ext-dir-windows` (adversarial round 4, 2026-12-02):
  the record said the user decided that walk_ext's paths stay "byte for byte" as master's. The
  question had asked how paths are spelled from the root, so the docs' exception for names that
  end in a space below the root was never put to the user. The round's finders read the
  paraphrase as a rule and the docs as a breach of it; three of its six confirmed candidates
  were this one question.

**Artifact:** for every doc comment touched or introduced this diff that
states a parameter's composition or a MUST-order rule, one line: the
stated contract, and confirmation (or a logged gap) that every real call
site/existing caller actually satisfies it. Add one line per delegated
guarantee (the delegate read, and whether it covers the case) and per field
or prose doc touched.

- **A commit or PR sentence about the diff is checked against the diff (rev 222).** A sentence
  such as "these files also carry formatting changes" or "no other change" is run: `git diff
  --stat` against `git diff -w --stat`, and the formatter in check mode on the base files. Run
  it again after every rebase, since the base may have taken the change. Missed on vlang branch
  `fix-transform-36254-regressions`, adversarial round 1, 2026-12-31: the message announced
  formatting churn that the base already had.

### Angle J — Test discrimination (would the tests catch the plausible wrong version?)

**A passing test proves the code does something; it does not prove the test
can tell the right behavior from the nearest wrong one.** Angles A–I review
the code. This angle reviews the tests the diff adds or relies on, and it is
the angle the adversarial review's test lens kept beating `/vreview` on: 11 of
26 confirmed findings across three rounds of graphify#149 were tests that
would stay green under a plausible regression. For every behavior the diff
adds or changes:

- **Both sides of every new gate.** For each new boolean condition (a filter,
  an admission check, a dedupe), name the input that must pass and the one that
  must be rejected, and point at the test asserting each. A gate tested only on
  its passing side survives being replaced by `true`. graphify#149: the global
  gate (untyped vs typed non-fn), `named_fn_type`'s "resolves to a function"
  guard, `enum_mods`' de-duplication.
- **Every clause of a compound condition.** For `a && b && c`, each clause
  needs a test that fails when that clause ALONE is dropped. graphify#149:
  `csite.no_main && csite.is_main && is_test_file(file)` had a positive test
  only, so dropping either of the last two clauses passed everything.
  **A clause drop that does not compile is planted by hand (rev 171).** A mutation-log row
  "INVALID: does not compile" is a planted bug that never ran: not a kill, not a skip. Read
  its text. When the drop took a keyword or a branch with the clause, plant the same drop by
  hand with the rest kept, and record that run. Since rev 171 `vprobe` keeps the keyword of a
  condition after `$if`, `} $else $if`, `return if` and an assignment of `$if` itself. A loop
  cut over a map shows as NOT APPLICABLE, not INVALID. Missed on vlang/v branch
  `os-survivor-tests` (a `vprobe mutate` run, 2026-12-12): three rows on `vlib/os/file.c.v`
  were INVALID because the drop of `$if freestanding || syscalls {` left `syscalls {`; kept as
  `$if syscalls {` and `$if freestanding {`, they compiled and gave real results.
- **Every member of an `in [...]` list is a clause (rev 101).** `tok in [.semicolon, .comma]`
  is `tok == .semicolon || tok == .comma`: drop each member alone and confirm a test fails.
  Missed on vlang/v PR 31981 (adversarial round 7, 2026-11-08): every fixture separated items
  with `;`, so removing `.comma` from the separator list passed the whole test file.
- **A list's rejecting side is tried with a near miss no test holds (rev 194).** A test that some
  values must stay out of a list (codes that stay retryable, words that are not keywords) shows
  only the values it holds. Take the near misses from the source the list comes from (every code
  of the same families in the header: Angle I, rev 194), then test them all, or plant each one
  the test leaves out into the list and record the run. A planted value that the test already
  holds shows the test works, never that it covers the list. Missed on vlang branch
  `claude/relaxed-shaw-1c8226` (adversarial round 2, 2026-12-24, 2 of 3 refuters): the test of
  the retryable codes held five; the pass's mutant added one of those five, and adding
  `SEC_E_ILLEGAL_MESSAGE` or `SEC_E_DECRYPT_FAILURE` to the rejection list passed every test.
- **A fix put on several paths is reverted on each one alone (rev 201).** When one change goes
  into several wrappers, routes or call sites (the read and the write helper, the pooled and the
  one-shot transport), plant the old body back into each of them alone and run the tests. A
  revert that every test passes is a survivor: write the test that reaches that path, or show
  that no input can (Angle I, "One error, one row per path", rev 201) and take the branch out.
  Missed on vlang branch `claude/relaxed-shaw-1c8226` (adversarial round 4 on `bf85583ddc`,
  2026-12-25): `vschannel_write_error` with its old timeout-only body passed all 7 tests of the
  change; the pass's planted bugs were all in the read helper.
- **A branch reached by falling out of several lists gets a row for each list (rev 178).** In
  `if name !in shifts && name !in rotates { read the suffix }` the branch serves every other
  spelling: the suffixed forms of each list. Clause drops and member drops do not cover it,
  since they change who enters, not who should. Write one test row per list, in the spelling that
  enters the branch, for each answer the branch can give, and plant by hand two wrong versions:
  the branch open to one list only, and one `!in` widened so that its suffixed forms no longer
  enter. Where the lists are short, generate the whole table (each member, each suffix, each
  operand form) in place of picked rows. Missed on vlang/v branch `asm-intel-ptr-shift-width`
  (adversarial round 2, 2026-12-16, 2 of 2 refuters): the suffix rows were `shlq`, `shrl`, `shlw`
  and `shrb`; no rotate, `sal` or `sar` had one. All but one of 61 planted bugs were caught, the
  last an equivalent one, and both wrong versions above passed every test.
- **A kill by a platform-gated test is a per-platform kill (rev 101).** Run
  `detect_platform_gated_tests` (in the batch; it lists test functions whose body starts with
  a `$if ... { return }` gate, and since rev 145 those whose whole body is one `$if ... { }`
  block with no `$else`). When every failing line of a mutant is in a listed test, the
  discrimination row names the hosts the kill holds on, and the branch needs an ungated test
  unless the branch itself is platform-specific. Missed on vlang/v PR 31981 (adversarial
  round 7): resetting the pending flags at an embedded field, and accepting an embedded field
  with a default, were pinned only by tests gated on macOS and Linux. Missed again on graphify
  `a7b43ac` (adversarial round of 2026-11-27): the cut-cache test was wrapped whole in
  `$if !windows { }`, a shape the detector did not list, and `f.close()` before `os.rm` matters
  only on Windows, where removing an open file fails. A line whose effect differs by platform
  needs its test on the platform where it differs, or the user's decision to leave it untested.
  **A function the diff splits has a planted bug at the call to the new part (rev 202).** Code
  moved into a helper leaves the old callers depending on one new line. In each old caller put
  its empty return (`return none`, `return ''`) in place of the call, and run the tests. This
  is a changed line, so it is planted also when whole-function mutation is declined. Missed on
  vlang branch `arm64-sum-match-array-len` (adversarial round 1, 2026-12-23).
  **A kill counts only under a command that CI or the default test run uses (rev 202).** A
  test that fails only with a flag added by hand (another backend, `-prod`, a define) guards
  nothing unless a CI step runs it with that flag: name the step (`file:line`), or the planted
  bug is a survivor. This holds most for code the diff moved into a new function: the test of
  the old path may run that path only under the flag. Missed on vlang branch
  `arm64-sum-match-array-len` (adversarial round 1, 2026-12-23).
  **The test goes through the changed line (rev 147).** A test of a helper the line calls does
  not cover the line: a branch that calls `close_and_remove` is covered on Windows by a test that
  reaches that branch on Windows, not by a test of `close_and_remove`. A planted bug that only a
  gated test catches is a survivor on the other platforms (hard rule 6's file), unless the branch
  itself runs on one platform only. Missed on graphify `gc-large-blocks` (adversarial round 3,
  2026-11-28): `save_cache`'s failed-write branch was tested only by a test gated off Windows; the
  pass credited a Windows test of the helper, and filed the branch's Windows survivors as "caught
  in WSL".
  **"That mode was run" does not answer a gated control (rev 194).** A listed test answers for
  the hosts and flags it runs under, never for the default build. When the code under test has a
  default and an optional implementation (a TLS backend, an allocator), each one needs both sides
  in its own default build: a good input accepted, a bad one rejected. A rejection test with no
  acceptance test on the same backend passes against a check that rejects everything.
  **A planted bug goes into the check the test exists for, in its own language (rev 194).**
  `vprobe` generates mutants from V functions only. When the check is in C (a `thirdparty`
  validator, a `.c` file a module compiles), plant in it, as hand mutants of the spec or by
  hand, the three wrong versions a check can have: reject
  everything, accept everything, check the wrong item (another name, another field). Run the
  module's offline tests on each, with the default backend. A wrong version that every test
  passes is a survivor, also when the gap is older than the branch (hard rule 6).
  Missed on vlang branch `claude/relaxed-shaw-1c8226` (adversarial round 2, 2026-12-24, 3 of 3
  refuters): the trusted-issuer control ran only under `$if no_vschannel ?`, so on the default
  vschannel backend no offline test showed a good certificate accepted with `validate: true`;
  the detector listed the gate and the pass wrote that the mode was run. Every planted bug of the
  pass was in V; making `thirdparty/vschannel/vschannel.c` report an untrusted root for every
  chain, or check a wrong server name, left every offline `vlib/net/http` test green.
  **A test hook counts only the code compiled with it (rev 199).** A wrapper that a test header
  puts around a call (a close, a free, an allocation) sees that call in the generated code and
  not in a library built apart. For each event the test counts, list every place that can
  cause it, with the unit it is compiled in, and plant the wrong version in which the
  uncounted place acts last (the two closes in the other order). A test that stays green needs
  a wrapper around the generated code's entry into that library. Each counter also gets a
  control that makes the event on purpose and expects the count to rise, and the header
  defines no name the code under test falls back on: its own copy hides that fallback.
  **A property that must hold from creation is read at creation (rev 199).** When the change
  says a resource is made with a property so that no moment lacks it (a handle no child
  inherits, a file made private, a lock taken on open), a test that reads the property
  afterwards passes for "made wrong, repaired at once". Plant that version; the test has to see
  the creating call's arguments, through a wrapper where needed.
  Missed on vlang/v PR 36091 (adversarial round 1, 2026-12-24, 2 of 2 refuters each): with the
  dial closing its socket before the library freed the same number, all eight tests passed, as
  the hooked close was the first one; and a socket made inheritable whose flag was cleared on
  the next line passed the mbedtls and the SChannel test, which looked at connected sockets.
  **Leftover state is tested through every route that leaves it (rev 207).** When a fix clears
  or ignores something an object still holds from an earlier call (a socket number, a pointer,
  a flag) at the place that would misuse it, the tests reach that place from the leftover. List
  the routes that leave it: each call that stores the value, crossed with each way that call
  can end with the value still stored (it failed; it worked and the object was shut down).
  Each route gets a test that then makes the guarded use. Then plant the fix moved into the
  exit of the one route the first test took (the clear placed only where that call fails). A
  test file that stays green reaches the leftover by one route only.
  Missed on vlang/v PR 36091 (adversarial round 2, 2026-12-25, 2 of 2 refuters): the fix cleared
  a stored socket number at the start of `dial`, and every test left the number there with a
  connect that failed. With the clear moved to the failure exit of the connect, all tests
  passed, while a connect or a dial that worked and was shut down, followed by a dial that
  failed, closed a socket that was no longer the object's.
  **A value a test needs unused is picked after the test's own takers (rev 207).** A test
  that picks something that has to stay free (a port nothing listens on, a file name that does
  not exist, an unused id) and then makes an object that takes one from the same pool (a
  listener on a port the system chooses, a temporary file) can hand the picked value to its own
  object, and then passes or hangs for another reason than the one it names. For each such
  pick, list what the test creates between the pick and its use, counting an argument that is
  evaluated before the helper it is passed to runs. Move the pick behind those, while they
  still hold theirs. The search covers every helper of the file, not the test first named.
  Missed on vlang/v PR 36091 (maintainer review, 2026-12-26): a test of a refused connection
  picked its closed port as a call argument, and the helper then bound a listener on a port
  the system chose. The maintainer named one test; a second helper had the same order. The
  clash itself was not reproduced by a probe on Windows or Linux.
  **The planted bugs are generated, and a constant is one (rev 148).** The mutation log's command
  is `vprobe mutate` with `changed_from` for every changed `.v` file. Bugs picked by hand go into
  the spec's `mutants` beside the generated ones, never in their place: a pass whose planted bugs
  are only a hand list is not clean, and skipping the probe is a question for the user (hard rule
  2). `vprobe` now also halves and doubles every top-level integer constant whose line changed: a
  threshold the tests try only at its far extremes passes one of the two, and the fix is a test
  just inside the threshold. Missed on graphify `gc-large-blocks` (adversarial round 4,
  2026-11-28, 2 findings): the pass ran a hand list of 13 planted bugs. `vprobe`'s own list held
  `g.symbols = with_cap(...)` dropped, which leaves the library step's arrays growing by doubling
  and passes every test; no list held `stale_temp_age = 3600` changed, and 1800, 60 and 1 all pass.
  Since rev 154 `vprobe` also drops each field line of a literal written one field per line in a
  changed function, so the field takes its default (the zero value unless the struct declares one): a value a new caller reads from a table
  the change fills (`copy: copy_of(s.file, roots)`) had no planted bug. A one-line literal is not
  covered, and a field that cannot be left out (a required one) shows as INVALID. Missed on
  graphify gc-giant-blocks (adversarial round 1, 2026-12-01): with `copy:` removed from both
  entries of the C call table, all 629 tests passed.
  **A constant with no planted bug is a row (rev 163).** Since rev 163 `vprobe` also reads a value
  cast to an integer type and an expression of integer literals (`u64(1024 * 1024)`, `1 << 20`),
  and prints every changed constant it planted no bug for (a name, a call, a string, 0). Each one
  it prints gets a mutation-log row filled by hand: the value changed by hand, and the test that
  fails. "Integer constants changed: none" on a diff that adds a constant is not a clean line:
  open the diff's `const` lines. Missed on vlang/v PR 28164's h3 client fixes (adversarial round
  of 2026-12-06, confirmed 3 of 3): `max_h3_request_headers_frame_payload = u64(1024 * 1024)` was
  skipped and the run printed "none"; no test sends a HEADERS frame near 1 MiB.
- **A state check is tried in every state (rev 163).** For a comparison of a value with one member
  of an enum that has three or more members (`r.mode == .frame_header`), the tests put the value
  in each member at that line, and a test fails when the check also accepts any one other state.
  `vprobe` plants these (`x == .a` becomes `x != .b`, one per other member, for enums declared
  in the same file). A planted bug that drops the comparison whole is killed by any test of the
  state the check keeps out; read which test killed it (hard rule 5): a kill with "no test
  named" is no evidence for the states. Missed on vlang/v PR 28164's h3 client fixes (adversarial
  round of 2026-12-06, confirmed 3 of 3): the reader has three modes and the tests ended a stream
  inside a frame header and inside a DATA payload, never inside an unknown frame's payload, so
  `r.mode != .data_payload` passed every test.
- **An item with a length is run with length 0 (rev 163).** Every branch that acts on an item that
  carries a length (a frame, a record, a chunk, a field) gets a test with an empty one, in each
  position it can take (first, between others, last). An empty item is where a check on "is there
  data" and a check on "did the item start" part. Missed on vlang/v PR 28164's h3 client fixes
  (adversarial round of 2026-12-06, confirmed 3 of 3): an empty DATA frame before HEADERS is
  refused by base and head, and `if decoded.data_start && decoded.data.len > 0` passed every test.
- **Every way out of a scope whose end the change acts on (rev 172).** When the change runs,
  moves or trims work at the end of a scope (defers, a cleanup, an unlock, a drop), the tests
  leave that scope by each way out the language has, listed from the parser's jump statements,
  not from memory (in V's v3 the jump kinds of `flat.v`): the normal end, `return`, `break`,
  `continue`, a labelled jump, `goto`, and a propagation (`?`, `or { return }`). Each test counts
  the runs: once per entry into the scope.
  Then break the existing code that runs the scope's work on a jump (in V's C backend
  `gen_loop_control_defers`) and read which test fails. Missed on vlang branch
  `fix-comptime-if-expr-defer` (adversarial round 1, 2026-12-11, 3 of 3 refuters): the new
  tests left a defer-carrying expression block only by `return`. With the loop-control defers
  disabled, the tests of the round passed; the table test added after the round fails.
- **Each kind of type through a new typed temporary (rev 172).** When generated code the change
  adds declares, copies or holds a value of an input's own type (a temporary, a holder, a
  cast), the tests send a value of each kind the type system declares, listed from its type
  declarations (in V's v3, the variants of `types.Type` other than `Unknown`), not from the
  kinds in mind: each primitive, `char`, `rune`, `isize` and `usize`, string, `nil`, `none`,
  array, fixed array, channel, map, pointer, function, Option, Result, struct, interface, enum,
  sum type, alias, multi-return, and void. A kind with no test is a row of the test
  discrimination table even when a probe shows it works today. Missed on the same round:
  the tests held int, string, struct, fixed array and Option values, while multi-return,
  array, map, function, interface and reference values went through the same temporary with
  no test.
  A value whose own type is not the one its context writes it as gets rows of its own: one with
  no type of its own (`none`, `nil`, an untyped literal, an empty literal) in each context that
  gives it one (assignment, argument, field, each element of a multi-value return). A temporary
  typed from the value is wrong there. Missed by every pass of the same change, found by a blind
  pass: `return $if { defer ...; none }, 2` in a `(?int, int)` function declared the temporary as
  the generic Option and initialised it with `__v_option_i64`; base compiled it.
  **A value the generated code makes up in the input's type is such a temporary (rev 181).** A zero
  or an empty literal written in the other arm's type (`(T){0}`) has no name, and still gets the
  rows of this bullet: the plausible wrong version is a table from type to zero that is right for
  the kinds the test holds. Plant that mutant for one kind with no test (drop the pointer from the
  type) and read whether the new test fails. The Ways out / Kinds / Panics block is written in
  every pass whose diff changes generated code. A pass that leaves the block out has not run this
  bullet, and "every probe shape builds" does not stand in for it.
  The Kinds part has three lines. **Sent by a test:** the kinds that a test in the tree sends
  through the value, each with its test line. **Sent by a probe only:** every other kind; when the
  line is not empty it is one finding, a missing test, also when all its probes pass. **Wrong-type
  mutant:** the edit for one kind of the second line, and what the test in the tree did. Missed on
  the change of the next bullet: both inline passes probed many kinds, wrote no such block, and the
  test held int, struct, string, Option and Result arms only. With the pointer dropped from the type
  of the zero, that test passed and a `&Ss` arm no longer compiled. Of two blind passes without the
  three lines, one reported the gap; the other probed some eighty kinds, wrote that all pass, and
  reported no gap.
- **A value made up for a part that has none is used again further out (rev 181).** When a change
  gives a part of an expression a value or a type it does not have (a zero after a call that never
  returns, a dummy beside an arm that leaves, a type id that means "no value"), the expression
  around it takes that value and that type as real. Give it these rows, each on base, on head and
  on the reference build:
  - **Arms that give no value, in pairs.** List them from the parser: a call that never returns,
    and each way of leaving (`return`, `break`, `continue`, `goto`, a propagation). Join every two
    of them in one inner expression, in both orders.
  - **That pair as an arm of an outer expression** whose other arm is a struct, then a string,
    then a scalar: through an else-if chain, a nested block, an `or` block and a match arm. A row
    whose other arm is an integer proves nothing about a made-up `0`, which is an integer itself.
  - **A row of the kind the change is for, failing on head, is a finding of this pass.** It is not
    filed as "fails on base too" or "a twin fails without the new part": base failing is why the
    change exists. A twin only tells where the cause lies, and it changes one thing: the new kind
    of arm is replaced by a second arm of the kind beside it. A twin that swaps in another kind
    shows nothing about this pair.
  - **The design question.** Ask whether the code needs the made-up value: the part without a value
    can run as a statement, followed by the other arm's value. Where that works, name it to the
    user before a second kind of arm gets a case of its own.

  Missed on vlang/v, FastC's `@[noreturn]` call as an arm of a value `if`, uncommitted on
  `575d7159e3` (adversarial round 1, 2026-12-17, 2 of 2 refuters). The helper gave a void arm
  beside an arm that leaves the value `0` and the type "no value". One level deep that is right.
  `if n == 2 { mk(n) } else if n == 9 { fail() } else { continue }` with a struct from `mk` did not
  compile: the inner pair is an `int` in C. Two inline passes had run over a hundred shapes:
  the only way of leaving in them was `return`, and none held `continue` or `break`. A first blind
  pass ran `break` beside the call, saw it fail, and did not count it, because `break` beside
  `return` fails on base without the call; `break` beside `break` builds there.
- **A panic branch in new code is a branch with a row (rev 172).** A test binary stops at a
  panic, so an internal-error branch tends to stay out of the test discrimination table. List
  it there. Reach it from a unit test by making the function return an error that its caller
  turns into the panic, or put the gap to the user; "no input reaches it" names the input
  kinds tried. Missed on the same round: the "no C type" panic of
  `gen_block_expr_value_then_defers` had no test and no row, and its void branch was reached
  only by a hand-built node. The user chose to return an error, which a unit test now pins.
- **A new test is run on base (rev 154).** Run each test the change adds on the base revision
  (copy the test and the helpers it needs into a base tree). A test of behaviour the change
  claims to alter that passes on base cannot tell head from base: it names the planted bug it
  catches, or its assertion is made to hold on head only. The test discrimination table gets a
  column for it. A kill count does not show this: each single planted bug can be caught by some
  other test while base's behaviour needs two of them at once. Missed on graphify gc-giant-blocks
  (adversarial round 1, 2026-12-01): the C.DWORD conversion test asserted
  `starts_with('C.DWORD@')`, which base's first declaration passes as well as head's nearest
  one; of the round's seven C-step tests four passed on base, and that one claimed a change.
  **A test that runs several programs is one test per program (rev 182).** A test that loops over
  inputs, or builds one program after another, fails on base at the first that fails and says
  nothing about the rest. Run every member alone on base: cut the others out, or call its builder
  directly. Remove the added steps too (a second flag, another compiler), because one of them can
  be what fails. Each member that passes on base gets a larger or sharper input until it fails
  there, or the planted bug only it catches is named, or it is dropped. Missed on the follow-up to
  vlang/v PR 34233 (adversarial round of 2026-12-17): the table said "fails on master" for a test
  of four programs, and the one with sum type variants built there. After it was made larger, a
  second of the four turned out to pass on a newer master as well.
- **A test of a memory change is run in every memory mode, and names the order it sees (rev
  189).** Three points for each new test of a wipe, a release or a reuse.
  *Mode:* run the test under each mode of the compiler (for V the default, `-gc none`, `-autofree`,
  `-ownership`, `-prealloc`) and read the cause of each failure: the code, or the way the test is
  built. `d.x = x[..]` shares memory in one mode and clones in another, so a test that looks
  through such a slice looks at the wrong array there. Name the CI job that runs each mode the
  change makes a promise for; a promise that no job runs is a GAP. The run covers every test
  file the change adds, those with a `// vtest vflags:` line included: the runner adds those
  flags to the mode, it does not replace it. A test whose tool cannot see into a mode (a heap scan
  through allocation hooks under an arena allocator) skips that mode with the reason in the test,
  and its positive control (the secret found while it is live) runs in each mode it does not skip;
  where the control fails, the "nothing found" tests of that mode prove nothing (rev 193; missed on
  vlang/v branch `claude/key-wiping-aes`, adversarial round 1, 2026-12-23: the pass ran the
  new tests under four modes but not `-prealloc`, where `aes_key_wipe_test.c.v` failed its two
  controls and a planted no-op `free` passed its three scans).
  *A line for one mode has a test that a default run starts (rev 213):* list each added line that
  matters in one memory mode only. Two searches over the diff find them: `$if` with a mode name
  (`autofree`, `prealloc`, `gcboehm`), and comments that name a mode ("with `-autofree` ..."),
  since the line may have no condition at all, such as a slice in place of a plain assignment.
  Break each one and run the tests the way CI runs them, without adding the mode by hand. One
  that passes is a GAP, also when a run you started by hand in that mode fails: nobody repeats
  that run. The fix is a test that starts the compiler in that mode, or a CI job that does, named
  from the CI files. Missed on vlang/v branch `claude/project-thread-b82hlh` (adversarial round
  1, 2026-12-28, not refuted): two fixes for `-autofree` could be taken back with every default
  test passing. The pass had run all files under `-autofree` by hand and called the mode covered;
  "a promise that no job runs is a GAP", above, was there and was not applied.
  *A statement changed for one mode is compared in all of them (rev 219):* for each statement the
  diff adds, changes, splits or joins that takes a slice, or assigns an array or a string, read
  the generated C of its function on base and on head in every memory mode (`v -gc none
  -ownership -o x.c`), and write per slice: a view or a copy, and what frees the copy. A cell that
  differs from base is what the change is for, or it is a finding; a mode the change does not name
  has no such reason. Every value on the line is a row, also one whose text did not change: the
  form of the statement decides too. `a, b := x[..n], x[n..]` gives two views under `-ownership`,
  and with `b := x[n..]` on a line of its own `b` is a copy. No test for leftover secrets sees it
  when the copy holds public data, and no test result shows it: count allocations, or read the C.
  An edit made during the review ("this half does not need it") is new code and gets the same rows
  before the pass is reported. Missed on vlang/v branch `claude/project-thread-bcqg7y` (the
  Ed25519 seed fix, adversarial round 1, 2026-12-30, confirmed): the fix split the statement
  into two `unsafe` views, and the pass took the second `unsafe` back because no test needed it,
  without joining the statement again. Every test passed in every mode, the C was read under
  `-autofree` only, and `-ownership` then copied the public key on each signature and never
  freed it.
  *Order:* plant the right statement in the wrong place: the wipe after the release, and the wipe
  after each early return (`$if prealloc { return }`). A test that hands in memory which the
  release skips cannot see the first.
  *Late patterns:* a pattern known only after the call (a key the call draws at random) misses
  every block released during the call, when a search at release time has no pattern yet. The
  search keeps released blocks, or copies of them, until the end, and a planted release without a
  wipe must fail the test. Missed on the same branch (adversarial round 1, 2026-12-24): the
  `generate_key` test registered the seed after the call returned, so a seed freed unwiped, in
  `generate_key` or a function under it, passed.
  *Leftovers:* a block can hold a secret from memory the test released before the search began
  (a test's own unwiped temporaries), and a mode that reuses memory (`-autofree`, `-ownership`)
  hands it to the code under test. Run each new test of each mode many times (50 or more) and read
  every failure: does the block hold the pattern when it is allocated? Remove the cause, not the
  count: the test keeps its expected secrets on the stack or in memory it never releases before the
  search ends, and wipes every other copy it makes. A filter in the helper that clears or masks
  leftovers was patched in rounds 1 and 2 of the same branch and then hid a real copy: a buffer
  allocated before the search and freed unwiped by the code under test was cleared when reused.
  *A search helper's own state (rev 200):* list each field with the call that clears it; a field
  that one search fills and only a full reset clears carries one search's facts into the next. A
  control for a list (kept blocks, patterns) puts its target between two other entries, so a helper
  that handles only the first entry, or reads every entry at one offset, fails it. Missed on the
  same branch (adversarial round 2), with a whole-block decision from a partial overlap.
  *Slicing a fixed array copies it (rev 200).* `a[..]` on a `[N]u8` that holds a secret makes a heap
  copy nobody wipes, in a test too: grep the test for it. Where the copy is made in the library
  function the test calls, the finding is the library's (Angle G, G15). A comment that says where
  a secret lives ("on the stack") is checked in the generated C too: V `memdup`s a local whose field
  address is taken. A pass under
  `-ownership` does not show that a test reuses no moved value: the check misses a move of an
  array that a function declared below its caller returns, serially too, and the parallel build
  checks functions in another order, so one test file passed there and failed with
  `-no-parallel` (Windows and Linux). Run both `-ownership` and `-ownership -no-parallel`, and
  read each value passed by value before the test reads or wipes it again. Missed on the same
  branch (adversarial round 3).
  Missed on the same round as the leftovers: the sign test failed about one run in four
  under `-autofree` on Windows, from the hash the test itself had computed.
  *Whole suite:* a planted bug survives only when every test that reaches the line passes, not the
  one test file beside it. Run the tests of the callers too before the survivor is called a gap.
  Missed on vlang/v commit `2e91b86e49` (adversarial round 1, 2026-12-20): the three `Digest.free`
  tests failed under `-autofree` through their own slices, and every test passed with the wipe
  behind `$if prealloc { return }`. The round also confirmed two survivors (the wipe behind the
  release, and `if d.nx > 0` around it) that a test of `crypto.hmac` catches: all three refuters
  had run the test file of the digest only.
- **An overlap guard is tested with a part, not with the whole (rev 189).** A check that two
  buffers share memory gets one row for each way to share: the same start, only the tail, only the
  middle, and touching without sharing. Plant the comparison of the two start addresses; a test
  must fail. Missed on the same round: the one test used a function that returns its whole input,
  so `a.data != b.data` in place of `any_overlap` passed every test, and wiped the key of a caller
  whose function returns `b[1..]`.
- **A count by size counts every block of that size (rev 169).** A test that counts live blocks,
  handles or files of one size, name or kind sees every one the run makes, not only the one under
  test. List, from the code of every function the run reaches, each allocation and its size
  formula (a UTF-8 copy of a wide string of `len` units is `3 * len + 1` bytes, and `to_wide` of
  a string of `len` bytes is `(len + 1) * 2`),
  with the inputs the test does not choose (environment entries, hidden ones too, the machine's
  paths), and show that none can share the watched size: in the code, or by a guard the test
  runs. Then run the test with an input of each colliding size: it fails only when the watched
  object leaks. A comment that explains extra blocks by a number seen in one run is a doubt (hard
  rule 5), not a cause. Missed on vlang branch `fix-vlib-to-wide-leaks` (adversarial round 2,
  2026-12-11, 3 of 3 refuters): the watchdog test reserved the sizes of each environment string
  and of its UTF-16 buffer, not the `3 * len + 1` copy `os.environ()` leaves of every raw entry;
  an extra entry 75 characters long failed the test with the fix in place, and a comment had put
  extra blocks of 106 bytes (`3 * 35 + 1`) down as blocks the run makes, without finding them.
- **A check reads only what the test set, or the test clears the rest (rev 209).** A test that
  looks through something it is handed (the environment, a folder or a table it did not make,
  the open handles) with a matcher wider than what it put there (names in any case, a prefix,
  every key, a whole listing) passes or fails by what its caller happens to have. Write one row
  per such read: the matcher, what the test set, and what else the matcher takes in. For each
  thing in the last column, run the test with that thing present and with the code under test
  right: a failure is a finding. Where one platform reads two names as one and another does not,
  run the other platform with both present. A failure thought of and judged unlikely is a row
  and a run, not a dropped thought (hard rule 5).
  Missed on review-tools branch `claude/lucid-einstein-75f24d` (adversarial round 1, 2026-12-26,
  3 of 3 refuters): a new check matched two environment names in any case on every system against
  a fixed list. On macOS and Linux, a developer who had exported `path` beside `PATH` got a
  failed check with the code right. The pass had thought of it and written nothing down.
- **An expected value the code under test builds is no oracle (rev 145).** For each new test,
  read where its expected value comes from. When it is computed by a helper that calls the
  function under test (or a function the change also rewrote), the comparison checks the code
  against itself: compare with a literal, with the base revision's output, or with an
  independent build of the value. Missed on graphify `a7b43ac` (adversarial round of
  2026-11-27): the chunked graph.json was compared with `graph_to_json`, which the same commit
  rewrote to call the chunked writer.
- **A line whose purpose is a bound is broken like any other (rev 145).** When the change exists
  to bound something the output does not show (memory held, chunk size, open handles, retries,
  time), break each line that enforces the bound (drop the flush, the trim, the early close)
  and run the tests. A survivor whose reason is "the output is the same" is the gap: the test
  must measure the bound itself (the largest buffer, the bytes written before the last flush,
  the count of calls). A run outside the tree (gdb, a heap trace) is a hand-forced state under
  rev 142, not a test. Missed on graphify `a7b43ac` (adversarial round of 2026-11-27): deleting
  every `o.spill(false)!` put the whole graph.json back in one buffer and every test passed;
  the review's own planted bugs that only changed array sizes survived and were filed as
  "covered by the gdb counts".
- **Inputs on which the alternatives differ.** If the code chooses between two
  branches, results or targets, the fixture must make the wrong choice give a
  DIFFERENT observable result. graphify#149: the `$if` fallback test's two
  branches both returned `int`, so taking the wrong branch gave the same edge.
  **An unusual spelling is tested where the clean-up changes the answer (rev 177).** When the
  code folds case or trims a text before it compares it or looks it up, write one row per such
  call: the text it cleans, the answer with the call, and the answer without it. A test row
  counts for that call only when the two answers differ. An unusual spelling of a word that is
  NOT in the list gives "no match" either way and tests nothing; take a word that is in it. Two
  calls on one line are two rows: one uppercase input can kill the first and say nothing about
  the second. `vprobe mutate` drops each such call of a changed function (`.to_lower()`,
  `.trim_space()` and the like, outside quotes) as a mutant of its own. Missed on vlang/v branch
  `asm-intel-ptr-shift-width` (adversarial round 1, 2026-12-15): the checker folds the word
  `ptr` and the size keyword before it. The one uppercase row was `DWORD PTR`, and "not a
  64-bit size" is the answer for it folded or not. Without the fold on the keyword every test
  passed, and a valid shift of a `QWORD PTR` operand by 32 was refused.
- **A promise the signature now makes is tested where it is made (rev 179).** When a diff drops a
  `mut`, a defensive copy or a clone because the callee does not change its argument, that
  sentence is now a contract. For each function and method that carries it, and for each caller
  that lost its copy, plant two writes to the argument after the work is done: one to a part
  that decides the result, and **one to a part the function ignores or normalizes** (a bit it
  masks, a field it overwrites, spare capacity), which is also what the old code wrote when it
  needed the `mut`. The first changes a later result, so a vector or round trip test fails by
  accident; only a test that compares the argument before and after sees the second. For both, a
  test of that same module must fail. A kill by a test of a deprecated or forwarding path does not
  count: that test leaves with the path. Missed on the move of `x.crypto.curve25519` to
  `crypto.x25519` (vlang/v, adversarial round 2, 2026-12-16):
  with such a write in `derive_shared_secret` only the old path's test failed, and with one in
  the HPKE code that had lost its clone no test failed at all. That one flipped bit 0 of the key,
  which X25519 masks. A blind rerun with the first draft of this bullet flipped byte 1, read the
  failing vector test as cover and reported the HPKE code as tested.
- **Each branch of each changed lookup.** A function with an unqualified and a
  qualified path, an exact and a fuzzy match, or a per-file and a per-id key
  needs a case down each. graphify#149: `zero()` on a qualified flag enum, the
  exact-vs-reaches tie-break, the per-file site key.
- **Phase R with the nearest wrong implementation, not only `if false`.**
  Disabling a fix outright shows the test notices the fix's absence. Also
  mutate it to the most plausible WRONG version — the old key, the looser
  prefix, the other branch, a dropped clause — and confirm a test fails for
  each. A fix that survives "plausible wrong" mutations is pinned; one that
  only fails `if false` is not.
- **A rejection test must observe the rejection, not a successful build.** For
  a gate that refuses an input, assert the failing exit AND the diagnostic text.
  A test that only checks the program runs passes when the gate is missing,
  because the input then compiles through another path. Run the test on the buggy
  code and confirm the test fails there. The refused input itself usually builds
  there, since the gate is what's missing, so only the exit and the diagnostic
  tell the two versions apart.
  Missed on the fastc `$new(int)` case: the build succeeded and printed `0` before
  the guard fix, so an assertion on the run output would have been green.
- **Test the consumer that reads the type, not only the producer.** A value whose
  static type comes from a new lowering (a pointer, an alias) must be exercised
  through every consumer that needs that type: a printing or interpolation
  context, a field access, a deref. Bind it to a local first, because an
  unbound expression can lose its type on a path the test never takes. Missed on
  the fastc `$new` change: `q := $new(Foo); println((*q).a)` failed to compile
  while the assert-only and return-position tests passed.
- **Mutate the writers, not only the reader.** When the fix keeps a counter or
  invariant consistent at N sites (resets, re-syncs, guards), a mutation of
  the site that READS the state proves the fixture notices a broken read; it
  says nothing about writers the fixture never passes through. List every
  writer of that state, add one fixture shape per writer the test does not
  yet reach, and drop each fix site in turn to confirm a test fails.
  vlang/v#31797: mutating only `target_type := u32(0)` passed review while
  `.filter`, `$d`, `${}` and `if` targets were untested, and all four were
  still broken.
- **One row per branch, with the configuration that reaches it.** Every
  `x or { fallback }`, `if ... else`, early `continue` and per-mode path in the
  new code gets its own row, naming the test AND the mode, flag or naming
  scheme under which that test reaches it. A test that runs a program in two
  modes does not cover a branch that only one mode reaches; one row per
  condition hides that. If writing the test showed that a mode cannot reach
  the case (it passed with the fix disabled), record that mode as not covering
  the branch, do not let it count. vlang/v#31799 (adversarial review round 1,
  2026-11-03): the FastC rename's `function_c_names[key] or { fastc_signature_c_name(...) }`
  fallback, the path of the real `builtin` collision, had no row; the test
  collided only with target libc headers, where the table is always
  populated, so dropping the fallback or gating the rename on that mode still
  passed. The author had seen the compact mode pass without the fix while
  writing the test. The undotted main-module key path had no row either.
- **A GAP must name every observable and show none differs.** Before writing
  "GAP: cannot be pinned" for a rejecting side or a mutation, list the
  observables: program output, return values, AND the artifacts the code
  writes (generated C, emitted files, logs, cache entries). For a compiler,
  code generator or formatter, the generated text is always an observable:
  assert on it. vlang/v#31799 round 2: "the method keeps its name" was
  recorded as a GAP ("needs a builtin collision"), and a mutant renaming the
  method instead of the free function passed; four lines asserting on the
  generated C pinned it.
- **The stream a message goes to is an observable (rev 205).** A test that reads the output of a
  command as one text cannot tell stdout from stderr, and `os.exec` in V returns the two as
  one. For each line the diff prints, or moves, plant by hand the same line on the other
  stream (`eprintln` for `println` and back). When no test fails, the change claims a stream
  that nothing checks, which is a missing test: run the command with one stream sent away
  (`2>/dev/null`, or a process with both pipes read apart) and assert on each. This holds also
  when the commit message or a comment names no stream: callers that capture stdout see the
  difference. Siblings that read both as one are no reason to leave it out. Missed on vlang/v
  branch `vself-generate-c-project-error` (adversarial round 1, 2026-12-19, confirmed by 2 of 3):
  the first error and the line announcing the fallback went to stderr, and either one sent to
  stdout passed the new test. The log had mutants that dropped either line, and none that moved
  one.
- **Assert that the incidental path was taken.** When the fixture reaches the
  code under test only through a property incidental to the test (a name
  prefix, a size threshold, a module that happens to keep conventional
  names), assert that the path ran (a marker in the output, a symbol in the
  generated text), not only the end result. Otherwise a change to that
  property makes the test pass trivially. vlang/v#31799 round 2: compact-mode
  coverage depended on `starts_with('math')` in the compact-naming rule; the
  test now asserts `__vf_function_mathgeom__Pair_sum(i64 ` in each mode.
- **A test pins a number from the specification (rev 210).** An expected value that the test
  computes with the function or constant under test holds for every value that constant takes.
  For each constant, enum member or wire number the diff adds, plant a change of its value; a
  survivor needs a row that writes the number from the specification. Missed on vlang/v branch
  claude/quic-server-hello-alerts (the same round, confirmed by 3 of 3 refuters): the number of
  the new alert was changed by one and both test files still passed, since every expected code
  was built from the name of the alert. No mutant of the pass changed that value.
  `vprobe mutate` does not change an enum value, so plant it by hand. The pass writes a Pinned
  numbers row for each, with the words of the specification that give the number.
- **An added error exit has a test that reads its code (rev 210).** For each added error exit
  (a propagating !, an or block that returns an error), plant a different code on it and read
  that a test fails on the code, not only on is-an-error. Missed on vlang/v branch
  claude/quic-server-hello-alerts (the same round, confirmed by 3 of 3 refuters): replacing the
  propagated parse error of the version list by a version alert left both test files green,
  because no row sent a broken version list and asserted its code.
  Count the exits from the source (a search over the new lines for `!`, `return error` and `or {`),
  one row each (rev 210). Missed again on the same branch (round 2, 2026-12-23, confirmed by 2 of 2
  refuters): three exits of the fixed part (cipher suites length, cut off after the session id,
  missing extensions length) were each swapped for a version alert and the tests passed, since the
  rows of the fixed part read `err.msg()` and none read `err.code()`. The Error exits row of the
  Artifacts block holds the count.
- **A kill counts for the reason the test names (rev 210).** Hard rule 5 says a kill belongs to
  the test written for that line; read the failure message of the killing test as well. An order
  test that fails because its fixture is cut short (a body ending after a length byte, so a
  truncation error comes first) kills the planted order for an incidental reason and pins
  nothing. For each order claim, write a whole input that carries every fault and run the planted
  order against it. Missed on vlang/v branch claude/quic-server-hello-alerts (the same round,
  confirmed by 3 of 3 refuters): moving the version check behind the session id check failed only
  a test whose body ends after the id length byte; no row held a whole hello with a bad version,
  an offer of TLS 1.3 and a session id.
  The pass writes an Order claims row for each order claim, with the failure message of the
  test that kills the planted order. A pass that does not read that message has not run it.
- **A guard on a field is pinned by rows for each class of its values (rev 210).** A guard that
  reads one value of a field (a type byte, a length, a count) also decides the outcome for every
  other value, so one sample row pins one point. Write rows at the first, a middle and the last
  value of the field (types 1, a middle one and 255; lengths 1, a middle one and the maximum a
  real client sends, 32 for a session id), and plant the mutant that narrows the guard to the
  sample (`== 1`, `!= 1`). A survivor is a finding. Missed on vlang/v branch
  claude/quic-server-hello-alerts (adversarial round 2, 2026-12-23, each confirmed by 2 of 2
  refuters): the guard on a name of length 0 and type 0 covers the types 2 to 255 and the rows
  used type 1, so a mutant `name_type != 1` survived; every session id row had one id of one
  byte, so `session_id_len == 1` survived, and a client sends 32. The Value classes row of the
  Artifacts block holds the rows.
- **A mutant is equivalent when a run says so, not a reading (rev 210).** A survivor that is
  filed as equivalent gets an Equivalent mutants row: the input built to tell it from the
  original, one per member when the code tests a set (`.`, `?` and `!` as sentence ends; a
  header with spaces and with a tab after the number), and the output of both builds; where
  `vprobe` asks its dispositions file to quote code for an equivalent row, quote it there too. A
  row that differs is a missing test. Missed on review-tools rev 210 (blind passes 3 and 4,
  2026-12-23 and 12-24): both left `!` as a sentence end unnamed, and pass 4 judged the three
  sentence-end mutants "equivalent by reading" when no fixture of the 88 holds a `!`; both named
  the name line but not the text after the number. The bullet on a
  checker's skip lists these forms, and
  two passes in a row did not run them.
- **A lookup by id is a row of the Artifacts block, with its prefix pair run (rev 210).** Code that
  finds a thing by a number, a name or a key (a section `6.1` beside `6.10`, a header, a map key)
  gets one Lookups by id row: the two ids where one starts the other, the test that runs them,
  and the mutant that turns the equality into a prefix or contains test with the test that
  fails. Running the pair and seeing the right answer is half a row: the other half is the test
  that would notice the wrong one. Missed on review-tools rev 210 (blind passes 2 and 3
  of rev 210, 2026-12-23): the first read the lookup as exact equality and ran nothing; the
  second ran 6.1 and 6.10, saw correct output and named no missing fixture. Two passes in a row
  missed it with the rule in a bullet, so the row is part of the Artifacts block.
- **A checker's skip is printed, counted and not a pass; its fixtures pin each stop (rev 210).**
  A detector or pass that cannot check a cite, a quote or a file prints that line with the
  reason, counts it in its result and does not exit 0. Its own fixtures hold a row for each
  character that ends a clause, each heading shape, each header form (spaces and a tab after the
  number), each sentence end (`.`, `?` and `!`), an odd count of quote marks in one
  block with a later pair after it, a number that is only a prefix of another (6.1 beside 6.10), a
  word that stands only in a heading, a file with no name line, and each kind of skip; plant the
  mutant that removes each and read which fixture fails. A skip that exits 0 is a finding unless
  the checker documents that it leaves that out; an untested stop is a finding. Missed on
  review-tools rev 210 (adversarial round 1, 2026-12-23, 14
  confirmed: 13 by 3 of 3 refuters, one by 2 of 3): `--rfc` dropped a cite of another RFC, a cite
  with no RFC, and a quote in a trailing comment with "none flagged" and exit 0; the form
  `section 6.2: claim` read no words and printed ok; five stops and shapes had no fixture.
- **What a checker's reader did not take is listed from the raw text, and a filter that
  quiets a line is run on what it must still list (rev 210).** A printed skip covers only the
  inputs the reader saw. Count the same things a second way, on the text before any parsing (each
  number behind a section word, each quote mark), and list every one that no result row took.
  A comment or a string is found by the language's own scanner, not by the look of a line. A
  row says ok only for the object it was checked against: a quote under two cited sections is
  not ok for the one that lacks it, and the object is known by where it stands, not by its
  text. What is counted the second way is listed with no pairing and no length filter, and its
  base-copy key holds everything whose change has to bring the line back. A filter
  added to quiet a false line gets one run per way
  the quieted shape can be a real input, each of which must still be listed, and a command
  written in a skill is run as written. Missed on review-tools rev 210 (/vreview at
  09d3c1b, 2026-12-24): a false quote in a bare line of a block comment, behind a V string that
  holds a double quote, or in curly marks, and the later numbers of `section 6.2 and 9.9`,
  exited 0; the first rule that quieted `TLS 1.3` also quieted `PSK 4.2.11`. The second look
  built from those (/vreview at tree 751378a) still paired marks and matched text: a curly
  single quote around an apostrophe exited 0, a changed quote over three sentences was hidden by
  the base copy, a cite printed ok for the quote of another comment, and a Latin-1 byte crashed
  the run.
- **An assertion of "nothing changed" must read the thing that could change.**
  A negative case has to put the state under test on the path it asserts about.
  graphify `resolve-regular-sites`: a test that a branch of values narrows nothing
  read a field of another variable than the match subject, so it could not fail.
  Mutate every `or { return }` of the new code, since each is a branch with a row.
- **A fix's tests are run against its near misses (rev 173).** Beside the generated mutants,
  plant each partial form of the fix by hand: only the spelling that was reported handled (CR LF
  but not a lone CR), the bytes deleted where the fix turns them into a separator, the first
  occurrence only. When the tests pass the fix and one of these, that is a GAP: add the input
  only the full rule handles. And run each new rejection row alone against the fix removed and
  against each partial form: a row that every one of them still rejects, for another reason,
  tests an older check and kills nothing. Give it an input some form accepts, or drop it. A
  row the removed fix rejects can still count: a CR inside a value is rejected by the old code
  and by the fix, and kills only the form that deletes the CR. Hard rule 5's "a kill belongs to
  the test written for that line" then names, for each new row, the form it kills. Missed on
  vlang branch `verify-solver-crlf` (adversarial round 1, 2026-12-13, 3 of 3 confirmed): the
  fix turned every CR in solver output into a space before splitting; the CR LF only form
  passed all new tests, and a new rejection row with a Boolean value for an integer input was
  rejected by every form, the fix removed included.
- **A test row reaches the thing it is written for (rev 174).** A row that stands for one token,
  branch or member of a list ("a name that holds a quote") counts only when a run shows
  the code meeting it there: print the value at the decision, or plant the wrong answer for that
  member alone (the member added to an allow-list, or taken out of it) and see this row fail. A
  row that passes with its member planted both ways tests something in front of it, such as a
  token the lexer adds (Angle A, rev 174). Such a row is a finding, and so is a comment beside the
  code that names what comes next in the input and is wrong about it: print that too. Missed on
  vlang branch `claude/fastc-block-locals` (adversarial round 1, 2026-12-15): rows for a
  statement starting with `*` or `(` after a loop's body put it on the next line, where the code
  met the scanner's `;`.
- **No row counts without a targeted test and a tried mutation.** "No mutation
  tried", or an untargeted suite ("all 223 existing tests") as the
  rejecting-side test, is a GAP row, not evidence. vlang/v#31799 pass 1 counted
  both.

- **An assertion must hold on every target its guard admits.** For each
  literal in an assertion (a type spelling, a width, a path separator, a symbol
  prefix), ask which platform or configuration fixed it, and whether the test
  can run anywhere that value differs. Read the value from the code that decides
  it, or run the case under the differing target. Passing on the author's host
  says nothing about this. vlang/v#31799 (medvednikov,
  pullrequestreview-5759552885, P3): the collision test asserted `i64` for
  `int`, true on the 64-bit host and false on linux/x86; it now reads
  `fastc_output_c_type('int')`, with a generate-only linux/x86 case.
  **The current folder is a configuration too (rev 113).** A test whose expected value is
  built from `os.getwd()`, the temp folder or the home folder is run once more from a folder
  of another shape: a drive root (`S:\`, where the path already ends in a separator), a UNC
  path, a path with a space. Missed on vlang branch `os-walk-windows-reuse-find-attrs`
  (adversarial round 1, 2026-11-20): a unit test built `\\?\` + `getwd()` + `\a\b` and failed
  when started from a drive root, with the code under test correct.
  **A final `$else` admits every target nobody named (rev 141).** For a value that a `$if` chain
  picks per system (a table of error numbers, a path, a size), list what each branch admits from
  the project's own list of targets (in vlang `vlib/v/pref/os_targets.v`), not from the systems in
  mind. Then generate the C of the test file for each target (`v -os <target> -o t.c x_test.v`) and
  read the value each one gets, beside that target's own (its header, or the number the code
  under test reads through `C.`). Simpler still: take a system's number in an expected value from
  the target itself (`C.EAGAIN`), which the rev 137 bullet allows as the system's own answer.
  Missed on vlang/v#31848 (maintainer review of `6ea1414d18`, 2026-11-26, P3): the errno tables
  of the test went `$if windows`, `$else $if linux`, `$else` with the BSD and macOS numbers, so
  Android and Termux, whose numbers are Linux's, expect `EDEADLK` (35) to read as a held lock;
  Solaris, QNX, Haiku and Serenity get the same table. The rule above came from the same
  reviewer's P3 on vlang/v#31799. Both review notes of the round checked the expected values
  against rev 137 only and called literals the good answer; the brief's systems were "macOS/BSD,
  no host", from memory; and the round's `-os` checks compiled `cmd/v` and `vup.v` for five
  targets, which a wrong number passes.

- **Compare base and head on variations, not only your own tests.** For a change
  to what a program's input yields (a resolver, extractor, generator or parser),
  write down the shapes the rule was not written for, then run each on BOTH base
  and head and read the difference. At least: a user type with a method named as
  a builtin's; an alias of the builtin type with its own method; a concrete and a
  generic value; a nested and a multi-value form; a sibling that states less
  coming first; a value the rule's own guard exempts; and a call the existing
  collector can't read. Every difference gets a compiled program showing head is
  right, or it is a finding. This is cheap: one fixture and two builds. A real
  tree doesn't replace it, since it only exercises the shapes it happens to hold,
  and mutants only test the gates the author thought of. Missed on graphify#161:
  39 of 39 mutants were caught and vlang showed none newly unresolved, then
  `/adversarial-review` confirmed 18 findings, nearly all by this comparison.
  **Also run these shapes.** Each has one row in the variation table, whatever the
  rule looks like. Missed by a `/vreview` that wrote this table with 15 rows and
  passed on the graphify `resolve-regular-sites` branch (2026-11-05); together
  they are 15 of the 20 findings `/adversarial-review` then confirmed there:
  - **What else the rule's mark reaches.** A rule written for one case that marks
    or filters every case (a guard recorded for all `$if T is X` so an interface
    can use it): run each other value the mark now touches, an alias of the named
    type and another type parameter in particular, and read what the mark does to
    the old result, in both the positive and the negative branch.
  - **A value that fails the rule's condition but passes its shortcut.** Where the
    code writes "not read here" or "keeps every X", give it an X the program itself
    rejects (an instance that doesn't implement the interface). A shortcut that
    was harmless on an unresolved edge is a wrong edge once the rule resolves it.
  - **Every spelling of the condition, on both sides.** List the forms the parser
    and the old readers accept (`T`, `T.unaliased_typ`, `mut x T`, `[]Iface`, `|`
    unions) and run each through every new reader. A parity row that says "guard
    parsing" without naming each normalization the sibling does is not a row.
  - **A set the rule accepts with a member it can't answer.** A loop that collects
    answers for a set and skips what it doesn't know returns a partial answer that
    reads as complete. Run the mixed set, and grep the real tree for it.
  - **The name as something other than the rule assumed.** A field of that name,
    function-typed and data-typed, as well as a method.
  - **A new key form and everything that clears it.** For each new map or cache,
    list the forms its writers use as keys (a path, not only a name) and check each
    invalidator against each form, then rebind the root of a path in a closure and
    a nested `it`.
  - **Types named from two modules.** Anything that compares types: first grep for
    the module's existing comparator (`same_type`) and use it. Written text plus
    module disagrees on `Foo` and `lib.Foo`, and on `[]string` across modules.
  After fixing a finding from this list, re-run the real-tree comparison before
  calling it done. There, two of the fixes broke sites the rule was written for:
  the corpus diff caught both, the tests caught neither.
  **And these, from round 2 of the same branch** (2026-11-05: 22 confirmed findings
  that came down to 6 defects and 5 test gaps; 5 of the defects were these shapes,
  all in code the round 1 fixes wrote):
  - **A lookup's "none" read as "absent".** A negative conclusion drawn from a
    lookup that also returns none for "can't pick one" or "stopped looking" (two
    embeds, a copy per platform, a depth limit, a type outside the graph, a file it
    may not see). Run each. Conclude absence only from a search that finished.
  - **A set built by owner holds more than its comment says.** For each new
    collection, list what else its filter admits and compare with the comment's
    claim (`iface_fns`, "the methods it declares", also took methods written with
    a body on the interface, so real implementers were dropped).
  - **A made-up value through every reader of the real one.** A stand-in or default
    must meet every test applied after it, nested ones and their `else` included
    (a bare `map` stand-in failed `$map`, so the `else` kept it).
  - **Widening a pattern to a representation two source forms share.** Before
    accepting a wider encoded form, list every source form that encodes to it and
    run each (`t:&T` is both `mut x T` and `x &T`, and V's `is` differs on them).
    Then grep every caller of the widened predicate: splitting the forms at one
    caller leaves the others (the fix guarded the `$if x is Foo` retype, while
    `$if x is $map` kept the wider check, and `x &T` lost base's fallback to an
    unrelated type's method, found by the next pass's full-file read). Run every
    form at every caller against base, and again after each fix to one of them
    (the fix restored `x &T` only, so `mut x T` still linked `Own.clone` where V
    calls builtin's, found by the rerun; the fix that held matched base).
  - **Seeing through one wrapper when the code strips another.** New unwrapping
    composed with existing stripping: run an alias of each wrapper the stripper
    takes off (`type Pint = &int` became `int` and met `$int`).
  - **A new early return ahead of a function's "undecided" exits.** A `return false`
    added before a `none` path turns "can't tell" into a decision for every test
    that path used to leave alone. Run a value the function doesn't decide (the fix
    for `Pint` above also made `$alias` and `$pointer` false, and V holds both).
  - **A test helper that skips a pipeline stage can't reach what that stage makes.**
    If a branch depends on a later or earlier stage (ids made unique per file), a
    fixture through a helper that skips it passes on the bug. Phase R on the buggy
    code is what shows this: the first test of the alias case above passed there,
    because `graph_of` doesn't run `disambiguate_ids`.
  **And these, from the graphify plain-names batch** (2026-11-05 to 06, rounds of 22,
  13, 20 and 12 confirmed findings):
  - **A node the parser wrote has no source of its own.** Code that reads the file's
    text at a node's position assumes the node came from that text. List what the parser
    lowers or generates into that node kind, and run each in every syntactic position:
    a statement and an expression can lower differently. `literal_captures` read
    `fn [a, b]` at a literal's offset, and a `$tmpl` in an expression is a literal the
    parser writes (vlib/v/parser/tmpl.v), so every local was dropped. The risk had been
    written down and tried only on `return $tmpl(...)`, which lowers another way. A
    reader that finds no such text must leave the old result alone, not take "nothing".
  - **A gate on one path, and the tier the call falls to.** A rule that stops one path
    hands the input to whatever comes next. List every later tier that can give the same
    answer and run the rejected input through to the end. `conversion()` returned none
    because the caller could see functions, then a later tier linked the type anyway when
    the lookup couldn't pick between two copies. Grep every caller of the helper the gate
    wraps (`type_conversion`), not only the path you changed.
  - **A tree with two copies of what the program assumes is one.** A real-tree comparison
    only exercises what that tree holds. Also run a root with two clones of a project or a
    vendored copy of a core module. Dropping an unseen candidate from a tier turned "two
    copies, leave it open" into "one left, link it": 164 false edges between the clones in
    S:/vProjects/native-backend, while the V tree alone showed none.

- **Shapes for attribute and field-declaration changes.** Run each of these on base and head
  before writing the variation table: a keyword or flag word used as an argument inside
  another attribute (`@[foo: skip]`); a leading attribute followed by a section keyword; two
  attribute groups before one field; a grouped declaration after a flagged one; each embedded
  route (plain, qualified, default-carrying, trailing semicolon, closing brace, generic).

- **Shapes for code that models another tool's input (an assembler, a register
  allocator, a shell).** Run each on base and head and, where they disagree, on the
  tool itself (`as` and `objdump`, `gcc -S` with a `# %0 %1` template comment):
  - **Every literal spelling the tool accepts**: decimal, `0x`, leading-zero octal
    (`010` is 8 in GNU as), `0b`, a sign and a doubled sign (`-8`, `+-8`, `--8`),
    a negative immediate (`$-8`), a character literal, an expression (`8+8`), a symbol.
    A parser that reads fewer spellings than the tool reads the rest wrong, not
    nothing.
    Run `detect_numeric_text_compare.v` (in the batch, rev 143): it lists every added line
    that compares a string with a number written as text (`== '0'`, `in ['', '0', '0x0']`),
    whatever the function is called. Each listed line gets one probe per spelling above of
    the value it names, the width masks of that value included (all ones of a byte written as
    255 or `0xff`, a shift count that masks to zero). Missed on vlang/v PR 31407 (adversarial
    round of 2026-11-26, 5 of 5 confirmed): the rule that an instruction changing nothing is
    not a write compared immediates and displacements with a few spellings, and the pass after
    amendment 4 probed only the spellings in the docs' own examples, so a zero written `0b0` or
    `00`, all ones written 255, the base-less `lea` of the GNU as NOP and a shift by 64 were
    reported, while base accepted them.
  - **The size the instruction really moves**, for every place the model takes a size
    from an operand: a count operand (`shlq %cl, mem`), a scalar view of a vector
    register (`movsd`/`movq %xmm0, mem` move 8 bytes), an operand reference, and the
    fallback for an unknown form placed in a scratch slot next to a tracked one.
  - **Each tracked construct nested in itself and in each other one**: a frame in a
    frame, a save of the frame register inside the frame, a save inside a gap.
    One state slot for a construct that can nest is a finding.
  - **Each operand position of each form the model handles**: memory first and memory
    last (`xchg mem, reg` and `xchg reg, mem`), through each base register it tracks.
  - **A directive or prefix alone between the two halves** of anything carried across
    statements (`rep` then `.p2align` then `movsb`), once with a member of each class the
    code treats alike: a directive that emits padding and one that emits nothing (`.globl`).
    **A directive whose effect depends on its argument or position is two members (rev 111):**
    run it where it acts and where it does nothing (`.p2align 4` before an unaligned
    instruction, and `.p2align 0`, `.balign 1` or an already aligned offset). The docs
    sentence that describes the case is checked against both runs.
  - **Every split of a carried sequence into statements (rev 111).** For each sequence the
    model carries state across (`rep`, `wait`, `movsb`), run every way of cutting it into
    lines: each word on its own line, the first two on one line, the last two on one line, all
    on one line, and each order the tool accepts. The state must be right after each cut, not
    only after the cuts the fixtures use.
  - **Every implementation of the tool the build may run (rev 111).** Where the target can be
    built by more than one implementation of the modelled tool (GNU as, and the LLVM assembler
    that clang uses, the default on macOS), run each probe through each one. A program one
    implementation accepts is a valid program, even if the other rejects it, and the model must
    match that implementation's reading of it or leave it unchecked.
    Missed on vlang/v PR 31407 (adversarial round 15, 2026-11-14, 2 of 4): the probes of the
    carried `rep` cut `rep` / `wait` / `movsb` three ways and ran GNU as only. A lone
    `rep wait` line, which GNU as rejects and clang assembles as `repz fwait`, kept `rep`
    pending, and the next `movsb` was reported as writing `rcx`. The docs sentence "an
    alignment directive ... ends the prefix" was probed with `.p2align 4` only; with
    `.p2align 0` both assemblers emit `f3 a4` and the prefix still applies.
  - **`vprobe asm` runs these three rules (rev 111, verification).** Give it every sequence
    the model carries state across, with `{a|b}` for each directive argument or word to vary
    (`rep ; .p2align {0|4} ; movsb`), every assembler the build may run (it refuses fewer
    than two), the checker command and a V file to wrap the template in. It makes every
    choice and every split into lines, runs each through the checker and each assembler, and
    flags a row the assemblers treat differently and a pair of choices that assemble
    differently while the checker's verdict stays the same. Each flagged row gets a
    disposition. A rerun builds its probe rows from the rules as they are now: the blind
    rev 111 run reused the previous round's 176-row inventory, which had `.p2align 4` and
    no `rep wait` line, ran GNU as only, and missed both findings again. The probe flags
    both on the unfixed code (`rep wait` / `movsb`, and `.p2align 0` / `.balign 1`).
  - **Each form of each instruction the model treats as neutral or as ending its state.**
    A `call` to a function returns; `call 1f; 1: pop %%rbx` leaves its return address on the
    stack. A jump the model does not follow still reorders what runs. Run every form, and
    check the gate the docs say skips a form really does (read it, do not trust the brief).
  - **The suggested fix, compiled, for every register or operand the message can name**,
    at `-O0` as well as `-O2`: `rbp` cannot be clobbered at `-O0`, and two clobbers beside a
    narrow `"A"` input leave it no register.
    Compiling is not enough: the fix must also give correct code. Read the `gcc -S` output, or run
    it and compare values. Then run the fixed program through the new check: a check that
    accepts a fix giving wrong code is a finding too. Missed on vlang/v#31407 (adversarial round 6,
    2026-11-08): for a narrow `"A"` input the message suggested `"a"` plus an `rdx` clobber. That
    compiled and the check accepted it, but `mull` overwrote the input register GCC reused after
    the block, so one call returned 2 instead of 2147483650. An input the template writes needs
    an output (`+a`, `+A`), whatever the message says.
  - **Every spelling through every classifier (rev 105).** When two helpers decide about the
    same operand (one says "a plain symbol", another "a label of the template"), each
    normalisation either one applies (quote stripping, a relocation suffix such as `@PLT`, case
    folding) is a probe for the other: run the spelling through both. A normalisation that strips
    text also needs a probe where that text is part of the name, not a suffix: a quoted
    `"x@y"` beside `getpc@PLT`. Missed on vlang/v PR 31407 (adversarial rounds 7 and 8,
    2026-11-08 to 10): round 6 taught the symbol test `@` but not the label test, so
    `call getpc@PLT` to `getpc:` passed as a call to a function; round 7's fix stripped `@`
    before comparing, so `call "x@y"` to the label `"x@y":` broke.
  - **A neutral call is a claim about every calling convention (rev 105).** A model that lets a
    `call` leave the stack as it was assumes what the callee does to the caller's stack. List
    the conventions the target allows (cdecl, `stdcall`, `fastcall`, a struct return through a
    hidden pointer, SysV and `ms_abi` stack arguments) and compile a callee of each with
    `gcc -S`: read its `ret` (a `ret` with a byte count pops arguments) and its stores to `n(%rsp)` (a callee owns
    the argument slots above its return address and may change them). A fix for the convention a
    finding names is checked against all of them, on every arch the code runs on. Missed on
    vlang/v PR 31407: round 7 found i386 `stdcall` and struct-returning callees ending in
    a 4-byte `ret`; the fix covered 32-bit only, and round 8 found an amd64 callee writing `8(%rsp)`,
    the slot `push %%rbx` had made.
  - **A list's near misses are its rejecting side (rev 105).** For a list of mnemonics, names or
    kinds, the entries a plausible wrong list would add (siblings with a similar name or role,
    such as `cbw`, `cwde` and `cdqe` beside `cwd`, `cdq` and `cqo`) each need a fixture that fails
    when added. Testing every member shows the list is not too short, never that it is not too
    long. Missed on vlang/v PR 31407 (adversarial round 7): no fixture held `cbw` or `cltq`, so
    adding them to the `rdx` writers passed every test.
  Missed on vlang/v#31407 (adversarial round 4, 2026-11-07): 17 of 19 confirmed findings
  were one of these five shapes, and the stack model's tests held none of them. Round 5 (rev 98, 9 confirmed) found the
  last three: the get-PC `call`, an inert directive after `rep`, jumps that the brief said
  were skipped, an `rbp` clobber hint, and a two-clobber hint beside an `"A"` input.

**Artifact: base-vs-head variation table.** One row per shape: `rule — shape —
base result — head result — same, or the program that justifies the change, or
finding`. State "N/A — reason" for a diff that changes no program's output.

- **A killed mutant shows the clause matters, not that a given line tests it.** For
  each mutant, record the fixture lines that failed, then check that every line written
  to pin that path is among them. A line that never fails tests nothing, whatever its
  comment says. Run an unmutated control through the same build and test path first,
  and confirm the mutation changed the intended site, not an earlier textual match.
  Missed on vlang/v#31407 (medvednikov, comment 6686391495): adding a second output made
  `movl %1, %0` in `const_operands()` name `other` instead of the constant. The
  const-skip mutant was still killed, by lines 86 and 88 to 91, never by line 85. For
  operands written by position, count them again after any edit to the operand list.
- **Read a run's result past its noise, not its first lines.** A filter that keeps the
  first N lines of a compiler's output shows warnings and hides the assertion, so a real
  failure reads as an environment failure, or the reverse. Filter the noise out by pattern,
  and print the count of what was dropped. graphify plain-names round 4: `Select-Object
  -First 3` showed only a C warning on eight tests that had in fact run, and another run
  credited every mutant to an unrelated test that was already failing, because the control
  wasn't enforced by the script: make the script stop when the control fails.

- **An accumulating assignment is a compound condition.** `x = x || y` over several
  attribute groups or several sources needs a fixture where each operand alone decides the
  result, and a fixture where a later source would overwrite an earlier one if `||` became
  `=`. Mutate `||` to `=` and confirm a test fails. Missed on PR 31981 (adversarial r3,
  test-adequacy): the OR-to-assignment mutation passed the whole test file.
- **Every spelling of an entry condition gets a row, not only the common one.** A branch
  reached through several grammar routes (a default-carrying form, a qualified name, a
  trailing semicolon, a closing brace on the same line, a generic) needs one fixture per
  route. A mutation that deletes the check must fail a test for each route, or the table
  names the untested route as a GAP. Missed on PR 31981 (adversarial r3): one spelling of the
  embedded refusal was tested; deleting the check for the other routes passed.
- **A mutation row cites the command that was run.** "Mutation tried" with no command, or
  "not run", is a GAP; the table's last column records the result of the run, not an
  expectation.
- **A block-valued operand keeps its grouping in every operand position.** When an
  emitter wraps a block or statement-expression value (`unsafe { … }`, `lock x { … }`,
  `({ … })`) and adds parens only before some following tokens (`.`, `[`), every other
  position is a candidate: as the LEFT operand of a binary operator (`unsafe { a + b } * c`
  emitted as `a + b * c`), as a RIGHT operand (the inner operator binds to the left
  operand), and nested inside another block. Run each operator in both positions, nested
  and not, against base; a wrong value is a finding even when base shares it, because the
  change's own grouping is what should have covered it. Missed on the fastc transparent
  unsafe regroup (`expr.v:2615`, `$zero`/`$new` branch, rev 96): four confirmed findings
  from `/adversarial-review` (left operand, nested, right operand, plus the alias
  `$zero`) that `/vreview` passed, because the angle that reviews a regroup read the
  `.`/`[` branch only. Mechanical gate: run `vlib/v/gen/fastc` probes `unsafe { a + b } * c`,
  `2 * unsafe { a + b }`, `unsafe { unsafe { a } + b } * c` with `-b fastc` and compare with
  the expected value.

- **Duplicated code is tested in both places, or compared (rev 102).** When a change keeps two
  copies of the same code (a standalone tool and its built-in twin), run the behavior tests
  against each copy or add a test that compares the copies, so a fix applied to one alone fails
  a test. When the change adds state that later runs consult (a record, a cache, a `scanned`
  mark), check every fixture that runs twice: a hand-made fixture added after the first run is
  invisible to a lookup that a real producer would have fed, so the second run tests nothing.
  Missed on vlang/v#31848 (adversarial round 1, 2026-11-08, 5 findings): every lock-aware
  folder-wipe test ran only the standalone copy; the build's registration order, a concurrent
  register and compaction, and each of the two moved-aside registrations had no test that a
  plausible wrong version fails; `test_wipe_cache_leaves_a_root_beside_the_selected_folder`
  never made its folder a root. A function that differs between the copies on purpose (the
  entry point, the option parser) is outside the comparison, so each copy of it needs its own
  test (rev 103: on round 2 the built-in `wipe_caches` call to the new removal could be deleted
  with every test green).
- **A hand-written list in a test that has been missed twice is generated instead (rev
  107).** When a test checks against a list (the functions two copies share, the flags a
  table covers) and the list has already lagged behind the code once, do not extend it by
  hand again: make the test derive it from the source (every same-named function, const and
  struct in both files) and keep only an explicit list of what differs on purpose, so new
  code is covered by default. Missed twice on vlang/v#31848 (adversarial rounds 4 and 5,
  2026-11-11): the copies test's `shared` list was extended after round 4, and round 5 found
  a const, two structs and three helpers still missing from it.
- **A new argument is mutated at each call site, and a write the callee reads is moved past
  the call (rev 118).** `vprobe mutate` changes conditions, loops, releases and field writes;
  it does not change what a call is given or the order of two statements. So for each
  parameter the diff adds, give the spec one hand mutant per call site that passes the value
  the old code meant (`none`, `0`, `false`), and for each field the diff writes just before a
  call that reads it (a flag, then a function that asks for it), one hand mutant that moves
  the write after the call. Each needs a test that it fails, read by name in the log: a
  default the callee also reaches by another path (an `.initial` space that is the default
  anyway) lets a test of the other path pass. Missed on branch
  `claude/quic-anti-deadlock-pto` (adversarial round 1, 2026-11-22): passing `none` as
  `process_timeouts`'s probe space, and setting `handshake_ack_received` after the ACK's
  `pto_count` decision, passed all seven new tests; the only end-to-end probe test had no
  Handshake keys, where the wrong space is the default.
  Since rev 125 `vprobe mutate` also forces every `if` guard to fire (`if true {`), whatever
  its body; before, a guard was mutated only when its body returned, continued or broke, so
  a guard around a write had no mutant. Missed on the same branch (adversarial round 2):
  `if in_flight { ld.timer_set_at = now }` forced on passed every test, though an ACK-only
  packet must not restart the anti-deadlock timer (RFC 9002 Appendix A.5).
  **The argument that names a context is swapped for the ambient one (rev 202).** For each
  module, file, scope or target argument the diff adds, or starts to give a new value, plant the
  value the surrounding code holds (the current module, the current file). `vprobe` plants no
  such bug. It must fail a test, whose fixture is built from a place where the two differ and
  declares the looked-up name in both with different values: built where the value is declared,
  they are the same and every test passes. Missed on vlang branch `arm64-sum-match-array-len`
  (adversarial round 1, 2026-12-23).
- **Every constant handed to a system call is a mutant, and a callback is swapped with the act
  beside it (rev 128).** Two more hand mutants that the generated list never holds. For each
  access right, share mode, flag or class value the diff passes to an OS or library call: one
  mutant per neighbouring value that still lets the common case work (share mode 7 to 3 and to
  5, the specific right to the generic one, one flag dropped). A mutant to 0 that an
  incidental test kills does not stand for them. Each needs a fixture where the two values
  differ, taken from the call's own documentation (a second handle with delete access, an
  object that denies one of the rights the generic one asks for). And where the code calls a
  user callback before or after a look or a listing: one mutant that swaps the two, with a
  fixture whose callback changes the very object it was given, not a sibling. Missed on vlang
  branch `os-walk-windows-reuse-find-attrs` (adversarial round 4, 2026-11-22, 3 of 6
  findings): the share mode without delete sharing, the list right replaced by generic read,
  and a folder listed before the callback was called for it, each passed both test files.
  With a folder held open with delete access, or one that denies read-extended-attributes, the
  first two list nothing where base lists the folder.
- **Each line that sets what a function returns gets a hand mutant (rev 159).** `vprobe
  mutate` changes conditions, loops, releases and fields; it does not change the value an
  assignment gives. For each line of a changed function that sets a value the function returns
  or reports (an error code, a kind, a flag), one hand mutant that sets a value nothing else
  gives (`failed = 424242`). Read its killer by name, and check that the test fails for that
  line: a test that expects the same value from an earlier line of the path (the open's own
  code, where a later line maps to that code too) passes with the mapping gone. A line no test
  reaches through its own path gets a test that does, or a fixture shown not to exist. Missed
  on vlang branch `os-walk-ext-dir-windows` (adversarial round 4, 2026-12-02): both `failed =
  error_code_notdir` lines of walk_list_with_name set to 424242 passed every test file. The
  three test rows that expect 267 got it from the failed open itself, which gives 267 for a
  file; the record had said the mapping was covered, by reading.
  **The likely wrong value is planted too (rev 185).** A value nothing else gives is killed by any
  assert on the result, so its kill says only that the result is looked at. For the same line,
  plant also the nearest value of the same type that the code has at hand: the other list (all
  candidates for the ones a filter left), the first entry for the chosen one, the request's
  value for the configured one, the field of the previous step. Do the same where the result is
  passed on (an argument, a field of a message). A survivor means that in every test the two values
  are equal: add a test in which they differ. For a choice out of a list, that is a test whose
  right answer is not the first entry of either list. Each place that picks one entry
  (`x[0]`, `.first()`, `.last()`, a filter, a loop that returns on the first match) gets a row in
  the "Chosen values" artifact with every list the choice is drawn from, and for each of those
  lists, as it stands before any filter, its first entry planted in the place of the result.
  Planting a change to how the filtered list is built (its order, its membership, its last entry)
  is another row and does not stand in for this one. `vprobe` does not plant these, as it does not
  know types.
  Missed on vlang/v branch `claude/quic-tls-server-handshake` (adversarial round 2, 2026-12-19, 3
  of 3 refuters): `common[0]` as `alpn_protocols[0]`, the server's first protocol
  whether or not the client offers it, passed all three new test files, and so did the same swap in
  the message that carries the answer. Every test negotiated the server's first protocol.
  **A choice by priority is a place that picks one entry (rev 187).** An `if` chain over ranked
  candidates (a preferred group, the first version both sides support) picks one out of several as
  much as a read of the first entry does, and none of the shapes above names it. Each such chain
  gets a row in "Chosen values": the candidates in rank order, and the first two swapped in the
  code. The test that fails offers both candidates and expects the first-ranked one;
  a test that offers one candidate passes both orders. Missed on vlang/v branch
  `claude/quic-linear-key-share-check` (adversarial round 1, 2026-12-19, 3 of 3 refuters): the
  server preferred X25519 and fell back to secp256r1; swapping the two in the share choice and
  in the group it asks for passed every test, because none offered both
  (`output_priority_mutants.txt`).
- **The properties of one record are crossed (rev 188).** Where code reads several properties of
  one item (its direction, fixed or not, bound to a literal or not), each pair of values that can
  hold at once is a row with a test that sends that pair. A test of each property alone passes when
  a branch looks at the wrong one first. For each `if`/`else if` whose conditions can both be true,
  plant by hand the second test ahead of the first (`fixed && literal == none` for `fixed`); for
  each branch nested in another, plant it open to one of the outer condition's cases only
  (`is_early` where the outer one is `is_early || is_inout`). `vprobe` drops a clause or a write,
  and a test of another case kills that; it plants neither of these.
  Missed on vlang/v PR 35178 (adversarial rounds 1 and 2, 2026-12-18): no test had an in-out output
  fixed to one register, nor a fixed input bound to a literal, and both planted bugs passed every
  test (`output_mutants.txt`).
- **Rewrite steps that exclude each other get a row that needs both (rev 223).** A normaliser
  written as `if A { strip the brackets } else if B { strip the dot }` does one step per input.
  List its steps, and for every pair joined by `else`, ask whether one input can need both
  (`[::1].`, `[example.com.]`). Then write that row and expect the result of both steps; plant
  by hand the `else if` as a second `if`. Rows that hold each form alone pass either way, and
  the mutant passes them. Where two steps are not exclusive, each step is also tried after the
  other (a strip that uncovers a second strip). Missed on vlang branch
  `claude/quic-client-server-name`, commit `cb8f75d71f` (adversarial round, 2026-12-31, 2
  confirmed of 15 candidates): `normalise_client_server_name` kept the brackets of `[::1].` and
  sent `example.com.` for `[example.com.]` (a trailing dot, RFC 6066 section 3 forbids it), and
  the `else if` as a second `if` passed every test.
- **A rewrite accepts more than its rows say (rev 223).** A strip, trim or rewrite rule has
  an accepted set: read what the code takes, not what motivated it. Each kind inside that set
  gets a positive row, and the motivating kind alone does not pin the others. Plant the rule
  cut back to the motivating kind (bracket stripping only for IPv6); a test that kills it only
  through a refusal row (`[]`) killed it by accident, and that is no row for the kind. When a
  run shows the code takes a kind its doc does not name (`[example.com]`, where the doc says
  IPv6), "lenient, not wrong" is no disposition: name the test that pins that kind, or the
  missing test is the finding. Missed on the same branch: no row held `[example.com]`, and the
  IPv6-only mutant was killed only by the `[]` refusal row.
- **A value the code fills in has a test that tells it from its neighbour (rev 188).** For each
  default the change gives a missing part (no constraint, no name, no option), plant the nearest
  value that is also valid (`=r` for `+r`, nothing for `r`). The test that fails leaves the part
  out, and sits where the two give different answers: at the limit, not below it.
  Missed in the same round 1: both defaults of an operand without a constraint passed every test
  when changed, although the docs say that such an operand is counted.
- **A helper that takes several names is swapped for one name at each new call (rev 188).** For
  each function called in a condition the change adds, read which spellings it accepts. When a
  new condition asks a helper that accepts synonyms (`amd64`, `x64`, `x86_64`), plant an equality
  with the commonest name at that call. The test that fails uses another name. That the
  other names work when you try them is no answer: the row asks for the test. The helper's own
  tests do not count, and nor does another caller's: they pass with this call wrong.
  Missed in the same round 1: no fixture row was spelled `x64` or `x86_64`.
- **A limit is tested on both sides, one step away (rev 185).** For each comparison with a number
  or a length the diff adds or changes, a test sends the value one below and one above; where one
  value alone is right (a field of fixed length), both are refused. For each end of a slice and each
  index counted from a length, a test fails when the end is one off: an input with exactly one byte
  too many, not one with a whole second object behind it. Since rev 185 `vprobe mutate` plants
  these: a comparison with an integer literal or a `.len` becomes its neighbours (`!=` becomes `<`
  and `>`, `<` becomes `<=`), and `x.len - N` in brackets gets N one less and one more. It plants
  none in a `for` header, for a comparison of two names (`n > max_size`; `data.len > max_size` is
  planted), with a negative number, or written without spaces: plant those by hand. A length and a
  mask against 0 give none, since no edit there tells two values apart. Another neighbour that
  changes nothing (an unsigned value against 0) gets its `equivalent` row.
  Missed on vlang/v branch `claude/quic-tls-server-handshake` (adversarial round 2, 2026-12-19, one
  3 of 3, one set aside by a finder): `random.len != 32` as `random.len < 32` and
  `der[..der.len - 1]` as `der[..der.len - 2]` passed every test. The tests sent 31 bytes and a
  whole second certificate. The generated list had no such mutant, and the rule on bounds (rev
  145) is about limits the output does not show.
  **A limit behind a cast, a call or a division is still a limit (rev 215).** `vprobe mutate`
  plants a neighbour only where one side is an integer literal or a `.len`. For every other
  comparison on a changed line (`i64(count) > i64(max_int) / elem`, two names, a constant),
  plant the neighbour operator by hand, and a nearer limit too: the constant replaced by a
  smaller one that every test value still passes. The test that fails them sends the last
  value the comparison accepts and checks that the next stage was reached, not only that
  the first refused value is refused. Read the generated list for each comparison of the
  line before counting the line as covered. Missed on vlang-science/vsl branch
  `cuda-fix-add-scalar-memory-tests` (adversarial round 2, 2026-12-28, 3 of 3 refuters): the
  generated list held `count < 0` as `count <= 0` and `elem > 0` as `elem >= 0`, and nothing
  for the third comparison of that line. With `>=` there, and with the limit lowered to two
  to the power 50, every test passed: they sent the first refused count and one far below
  the limit. A limit made from a variable gets a second value of that variable too: with the
  element size in the division replaced by 8, the one size the tests use, every test passed.
  Sharpens the rev 185 bullet above, which leaves a comparison of two names to the hand and
  names no cast, call or division.
- **Each system call is made to fail once (rev 135).** One hand mutant per OS or library call
  the diff adds, beside the constant mutants of rev 128: the call's result is replaced by its
  failure value (and, for a call that fills a buffer, the buffer left as it was). Run the
  tests and the base-vs-head rows with it. The mutant is not there to be killed by a test of
  the happy path: it shows what the program does on a place where the call is not supported,
  which no fixture on this machine may be able to build. Write the outcome beside it: the same
  report as base, a visible failure, or a silent difference. A silent difference is a finding.
  A fallback written for it gets a seam or a mutant that takes it, and a test that names what
  the fallback reported. Missed on vlang/v#32768 (maintainer review, 2026-11-23): the mutants
  of four rounds changed the constants and the branches of `walk_list`, none made
  `GetFileInformationByHandle` or the first listing call fail, and with either failing the
  walk reports a readable tree as empty.
- **A call that leaves links alone is swapped for one that follows them, and a list an output
  prints is cut to its first item (rev 144).** Two more hand mutants. For each call a changed
  function makes so as not to follow a link (`lstat`, `O_NOFOLLOW`, an `is_link` check): one
  mutant that follows it (`os.lstat` to `os.stat`), with a fixture that puts a link to the very
  object the code holds at that place. For each list a changed message or summary joins: one
  mutant that prints its first item only, with a fixture that has two. Missed on vlang/v#31848
  (adversarial round 13, 2026-11-26): `os.lstat` to `os.stat` in the POSIX `is_at`, and
  `failed.join(', ')` to `failed[0]` in the wipe's summary, each passed all 220 tests with `v`
  rebuilt from the broken tree; the round's hand mutants broke each changed condition and no
  other line.
- **A fallback for a place this machine lacks is forced at the library boundary, and every
  test file runs under it (rev 138).** Where the diff keeps a slower path for a system that
  does not give what the fast path reads (a listing with no entry kinds, a clock with no
  monotonic source), a unit test that hands the function the fallback's input by a parameter
  covers that function only. Also run the whole of every test file of the change with the
  library call replaced so that the place looks like one without the feature (on Linux a
  small shared object loaded with `LD_PRELOAD` that wraps `readdir` and clears the kind; on
  other systems a build flag or a mutant of the one read). A test that passes on the fast
  path and fails there has an expectation that holds for the fast path alone: its guard is
  wider than its assertion (the "every target its guard admits" bullet above). Missed on vlang
  branch `os-walk-linux-dtype` (adversarial round 1, 2026-11-25): two expectations of
  `walk_links_test.v` were changed from Windows to Windows or Linux. On a Linux file system
  whose listing says no kind the walk looks every entry up by name, as its own docs say, and
  both tests fail there; the new test file of the same commit already allowed for that case.
- **Each refusal is crossed with each state that reaches it (rev 205).** A function that runs in
  more than one state (a first and a second message of a kind, before and after a retry, a resumed
  connection) has its checks tested in each. Write a table: one row per check, one column per state,
  each cell the test that sends the bad input in that state. One mutant per column: the checks are
  skipped in that state alone. What a message brings in is crossed too: for each value stored from
  it, a second message with another value, and a test that reads which of the two was kept.
  Missed on vlang/v branch `claude/quic-tls-server-handshake` (adversarial round 1, 2026-12-18, 3 of
  3 refuters): every bad offer was sent in a first ClientHello. With the checks left out for the one
  after a HelloRetryRequest, and with the first one's transport parameters kept, all tests passed.
- **A list is tested with two entries, the wanted one not first (rev 205).** For each list the code
  walks, searches or sends (the peer's offers, names, entries to write), a test has two entries
  and its result needs the second: the wanted value stands last, and the second entry is looked for
  in the output. Plant by hand: only the first entry is sent or copied. `vprobe mutate` plants two
  forms since rev 205: `x in list` as a look at the first entry (only where the list is a name,
  not `[1, 2]`, `f(y)` or `xs[1..]`; on a map it does not compile and is listed as not
  applicable), and a statement that only appends (`list << x`), dropped; a value with a call,
  `or` block, `!`, `?` or `<-` still runs. It skips an append in a block on one line, to a left
  side with anything but names, `.`, `[` and `]` (`m['k'] << x`, `xs[i + 1] << x`), before a
  `/* */` comment, and one whose value goes on to a further line (`out << Foo{`):
  plant those by hand. One line of a longer expression (`b << 8` under `x := a |`) reads as an
  append; its drop does not compile and is listed as not applicable, as is any drop that does
  not. Text in a string or in a `/* */` comment over several lines is planted too and is no
  statement: its disposition says so. A shift that is a block's value, alone on its line, reads
  as an append and is planted too. A dropped append that survives is a missing test, or a value
  that nothing reads: search for the reader; where there is none, the line goes.
  Missed on vlang/v branch `claude/quic-tls-server-handshake` (adversarial round 1, 2026-12-18, two
  by 3 of 3 refuters, one set aside by a finder): no test listed TLS 1.3 after another version, none
  sent a chain of two certificates, and the client's Finished was added to a transcript that nothing
  read afterwards.
- **Each place a function leaves its result is asserted, in every twin and way out (rev 206).** A
  function that sets a `mut` receiver or argument and returns a value has two results. Write a
  table before the mutation run: one row per function the test calls (the twin the diff does not
  change included), one column per result, one row more per way out (no items, an early return).
  Each cell is the assert that reads it. A call whose value the test throws away is an empty cell:
  a missing-test finding, also when the code is right. Per cell, plant a wrong value of the same
  type there and nowhere else, by hand (`vprobe mutate` does not change a returned name).
  Missed on vlang/v branch `claude/project-thread-bcqg7y` (adversarial round 1, 2026-12-27, not
  refuted): the test read the value `multi_scalar_mult` returns and not the one its twin
  `vartime_multiscalar_mult` returns. The twin returning the identity passed every test.
- **"May be one of the items" is tested at an index other than the first (rev 206).** Where a
  comment, a doc or a test says that the output may also be one of the inputs, the test takes each
  index, or the first and the last. The wrong version to plant does the write too early by one
  item, not by the whole loop: after the first item was read, before the second.
  Missed on the same branch (same round, not refuted): the receiver was tested as the first point
  only. A reset placed after the first table was built passed every test and gave a wrong sum
  for the second point. The pass had planted the reset ahead of the whole loop, which is caught.
- **A walk is tested with the wanted item behind each kind of node (rev 212).** Code that walks a
  tree to find items (calls, names, nodes of a kind) is wrong most easily by stopping early, and a
  fixture whose items all sit at the top of the walk never shows it. List the node kinds that can
  stand between the start and an item: an ordinary call around it, an argument of another call, a
  function literal's body, a nested item of the same kind, the receiver of a chain, a second
  item with the same key. The fixture has one named item behind each, and the assert compares the
  whole set found. With two loops (find the containers, then the items in them), each loop gets its
  own list. Per kind, plant a version of the loop that does not go below it; per early exit, plant
  the exit as an end of the whole walk. A plant that passes is a missing-test finding.
  Missed on vlang/v branch `claude/project-thread-n0j3sd` (adversarial round 1, 2026-12-27, 2
  confirmed, not refuted): the test had items in nested `.map()` calls, a chain and a literal. A
  first loop that skipped call arguments or literal bodies passed it, and so did a second loop
  that stopped at any ordinary call. The pass had planted "no descent at all", which is caught.
- **The rows of "Inputs tried" come from three lists, printed before the mutation run (rev 205).**
  Run them from the checkout, with the PR base, and fill the rows before anything slow starts:
  ```sh
  words='every|each|all |only|refuse|reject|accept|return|skip|keep|first|last|two|both'
  git diff -U0 <base> -- '*.v' '*.vsh' '*.h' ':!*_test.v' | grep -niE \
    "^\+(.*//|\s*\*).*($words)"
  git diff -U0 <base> -- '*.v' '*.vsh' ':!*_test.v' | grep -nE \
    '^\+.*(\[\]([^u]|u(16|32|64))|[a-z_0-9.)] !?in [a-z])' | grep -vE '^[0-9]+:\+[[:space:]]*//'
  git diff -U0 <base> -- '*.v' '*.vsh' ':!*_test.v' | grep -nE '^\+.*(\.state|State \{)'
  ```
  The first lists doc sentences. Read each with the whole comment it stands in: one that says what
  happens to some input, or that promises something of all of a kind, gets its Angle I row with a
  run; the others are only counted. The second lists the places that hold, take, return or search a
  list: each list gets its row above, once, with the test whose result needs the second entry. The
  third lists the states (add by hand a state kept under another name): a function that goes on in
  more than one gets the table above, and one hand mutant per state, every check skipped in that
  state alone. `vprobe` plants none of those.
  Write the three line counts and the number of rows. A cell without a test is a missing-test
  finding, also when a probe shows the code right. A value that nothing reads is a finding too: "a
  later change will read it" is not a disposition. A pass without this artifact is unfinished and
  says so.
  Missed on vlang/v branch `claude/quic-tls-server-handshake` (first blind pass of rev 205): it ran
  every generated mutant, skipped the comment ledger and this artifact, missed five of the ten
  findings and found one in part. It filed the append that nothing reads as a stated limit.
- **What the system gives per item is forced per item: all, none, and one (rev 140).** Read
  in the call's own documentation whether the value the fallback exists for is a property of
  the place or of each item (`d_type` is per entry: a server may send the kind of some entries
  of one directory and not of others). For a per-item value the forced runs of the bullet
  above are at least four: every item has it, no item has it, one item lacks it, and an item
  the code never uses lacks it (`.` in a listing). Run every test file of the change under
  each. A test helper that sums the items up into one answer for the whole container ("this
  file system says kinds") is a model of the system with fewer states than the system has:
  each expectation is taken from the item it asserts about, and the helper counts only the
  items the code under test uses. Missed on vlang/v#32926 (maintainer review of `b70f02a1a9`,
  2026-11-25, P2): a helper added in the fix round returned false when any entry of a folder,
  `.` included, had no kind, and the tests then expected no child to have one. With `readdir`
  wrapped so that only `.` has no kind, or only one child, two tests fail while the walk is
  right. The fix round had forced one state, no entry with a kind, and rev 138's wording
  ("the place looks like one without the feature") has the same two states.
- **A state forced by hand in the review is not a test in the tree (rev 142).** A run under a
  wrapper, a mount or an environment that the review sets up from outside shows the code is
  right today; it guards nothing tomorrow. For each state the two bullets above force, name
  the lines that only that state reaches, and for each line one of two things: the test in the
  tree that arranges the state itself (a seam the test can call, a wrapper the test builds, a
  fixture), or a sentence in the PR's test plan that the line is covered by hand runs only.
  Then break the line that carries the system's value into the code, so that the rare value
  becomes the common one, and run the tests as the tree runs them, with no wrapper: a
  survivor is the gap. Missed on vlang/v#32926 (adversarial round 2, 2026-11-26): with
  `typ: ent.d_type` changed to turn kind 0 into "file", every walk test passes on ext4 and
  tmpfs, where only a walk's root has no kind, and the walk then skips whole directories on a
  listing without kinds. The same tests fail under the review's `LD_PRELOAD` wrapper, which
  the tree does not have. The hand mutants of two rounds had "unknown kind not looked up"
  one line further on, and its survival was filed as equal in results.
  **A survivor is a limit only where no test host can build its killing input (rev 162).** A
  probe run by hand that shows the code right in the state a mutant needs settles how head
  behaves today, not whether the suite catches the mutant. A `limit` disposition whose reason is
  that every cell sits where the mutant changes nothing (one volume, one account) while a test
  could arrange the other state (a folder on another volume from an environment variable,
  `/dev/shm` or the cache folder; a second handle; another process) is a finding: write that
  test, with a printed skip where the state is missing, and read the mutant's killer by name.
  "Limit" stays for a state no host the tests run on can build, and the reason says why.
  Missed on vlang branch `os-replace-file` (adversarial round 1, 2026-12-06, 2 of 7 findings):
  the pass generated `u32(3)` (`MOVEFILE_COPY_ALLOWED` added, rev 128), saw it survive, and
  filed it as a limit, "every cell is on one volume ... the cross-volume case is shown by the
  probe xvol.v"; the round added a copy on `EXDEV` on Linux, which also passed every test.
- **A mutation run over edited source is a forced state too (rev 165).** A second `mutate` run
  whose source was changed to reach a branch (a class number or a constant swapped, a call made
  to fail) shows which tests notice that branch while the state is forced. Its kills are not
  kills of the suite as the tree runs it. Mark each such kill in the mutation log as "killed
  only under the forced source", and give the branch what the rev 142 bullet asks: a test in
  the tree that arranges the state (a build flag the test file runs itself under, a seam), or
  the test plan's sentence. Read a test whose name says it checks that branch's work
  ("restores", "clears") the same way: break the line that does the work in the normal run
  and see that the test fails. Missed on vlang branch `os-rmdir-readonly-windows` (adversarial
  round 1, 2026-12-08, 4 findings): the pass forced the fallback by setting class 21 to 9999
  in a copy, counted that run's kills as coverage, and never asked how the shipped suite
  reaches the fallback. On NTFS nothing does, and the two tests named "restores attributes
  after a sharing failure" fail at the open, before any attribute is read.
- **A fixture is removed by a route the change does not touch (rev 165).** A test that cleans
  up with the function under test leaves its fixture behind when that function breaks, and
  the next run starts from it. Remove fixtures another way: put back the attributes and the
  ACL, then remove with a call the change did not rewrite. Clean the same names at the start
  of the test, and give every fixture a `defer`. Run the file once under the main mutant and
  list what is left behind. Missed on vlang branch `os-rmdir-readonly-windows` (adversarial
  round 1, 2026-12-08): with the ignore-read-only flag dropped, read-only folders stayed in
  the test session folder, and `test_rmdir_all_removes_a_tree_of_read_only_directories` had
  no `defer` at all.
- **Each case a comment or a doc names has a test (rev 165).** List the cases that the change's
  comments, doc comments and docs name ("even dangling ones", a missing path, a trailing
  separator, a link to a file) with the result each promises, and find the test of each. A
  case on which base and head agree today still needs one: the next edit has nothing to
  fail. Missed on vlang branch `os-rmdir-readonly-windows` (adversarial round 1, 2026-12-08):
  the comment in `rm` says directory links are removed "even dangling ones", and no test made
  a dangling link; a missing path, a folder that denies DELETE, a trailing separator and a
  file symlink had no test either.
  **A failure the change swallows is such a case, and its mutant is planted by hand (rev 184).**
  For each `or {}`, `or { return }` and `or { continue }` the change adds, plant the version that
  does not swallow (`or { panic(err) }`) and read which test fails. `vprobe mutate` does not
  generate this mutant, so a log where all of its own are killed says nothing about the handler.
  When no test fails, nothing makes the call fail: that is a missing test and a finding, and
  "the handler is simple" is no reason to leave it out. Name who can make the call fail in use (a
  second copy of the program that got there first, a folder without write permission, a file held
  open) and make it fail that way on each platform the line runs on.
  Missed on vlang branch `native-cli-test-stale-compilers` (adversarial round 1, 2026-12-18): a
  doc comment promised that a file that cannot be removed is kept, and no test held such a file.
  The finder planted the panic, saw it pass, and set it aside as "not a plausible regression";
  two runs that clean up at the same moment reach it.
- **Each bit of a mask argument is a mutant with its own killer (rev 167).** For a share mode,
  an access mask or a flags word the change passes, make one mutant per set bit with that bit
  cleared, and read which test kills each. A bit's test needs the party that bit lets in: for
  `FILE_SHARE_READ`, a second handle that holds read access and shares all; a holder that asks
  for DELETE only does not need the read share. Missed on vlang branch
  `os-rmdir-readonly-windows` (adversarial round 2, 2026-12-09): dropping `FILE_SHARE_READ` from
  the removal's open passed all 23 tests, since the held-folder test's holder had no read
  right; with a `GENERIC_READ` holder, base removed the folder and the mutant gave 32.
- **Each member of a trigger list, and a code outside it, has a test (rev 167).** When an
  `in [...]` list or a code comparison decides whether a fallback runs, give each member a test
  that enters the fallback, and at least one code outside the list a test that does not; the
  mutants are each member removed, `if true` and `if false`. Where the codes cannot arise on the
  test host, add a seam the test file runs itself under (a `-d` define that makes the call
  report a given code, rev 142) rather than calling the branch a limit. A fallback that changes
  something and puts it back (clears an attribute, restores it) is invisible to a test that
  reads the state after the call: observe during the call (a change notification on the parent,
  a second thread), and confirm the observer with the mutant; a timestamp the restore rewrites
  too shows nothing. Missed on vlang branch `os-rmdir-readonly-windows` (adversarial round 2,
  2026-12-09): only 87 of the triggers 87, 50 and 1 was tested, and sending every error to the
  fallback passed, as a non-empty read-only folder had its flag cleared and put back. The first
  test written for it compared the folder's change time and did not kill that mutant; a change
  notification did.
- **The tests that guard one line must not all skip at once (rev 142).** For each line of new
  code, list the tests that fail when it is broken, and beside each test the conditions under
  which it returns early or gives up (the user is root, a limit is too high to reach, a
  platform, a missing tool). Where the conditions of all of them can hold together, that is
  an environment in which the line has no test: name it, run the mutant there, and remove one
  condition. A test that needs a limit sets the limit for itself (`setrlimit`) and does not
  give up when the machine's is high. Missed on vlang/v#32926 (adversarial round 2,
  2026-11-26): "a directory that fails to open is passed over" had two tests; one returns
  early for uid 0, the other gives up after holding 100000 descriptors. As root with a limit
  of 1048576, a container's usual state, both print a skip line and the file exits 0 with
  `return walk_is_dir_by_name(item.path)` changed to `return false`. Each skip had been
  named in its own row.
  **An assert that runs and can no longer fail is a skip that prints nothing (rev 184).** The list
  above holds tests that return early. A test can also run to its end in an environment where the
  right and the wrong version give the same answer, because the system answers the test's input
  another way there. For each clause whose killer rests on a refusal (no permission, access
  denied, read-only, busy, a limit), write which accounts, platforms and settings get that
  refusal and which do not: root, a container, an elevated account, a file system without
  permissions. Run the mutant as root too, not only as yourself; where that cannot be done, the
  row says so and stays open. When nothing kills the mutant in one of them, the clause has no test
  there. That is a finding, also when the code is right and an ordinary account kills it. The fix
  makes the test bring the refusal about itself: a child that gives up its rights first, an access
  list it sets, a handle it holds.
  Missed on vlang branch `native-cli-test-stale-compilers` (adversarial round 1, 2026-12-18, 2 of 3
  refuters could not refute it): "a process counts as ended only when the signal call fails with
  no such process" was pinned by one assert, on the init process, whose refusal only an ordinary
  account gets. As root the call succeeds, and the version without the error check passed every
  test. The mutation log said killed, from runs as an ordinary account only.
  **A gate on an environment variable is opened by someone, or the test never runs (rev 214).**
  For each variable a new or changed test returns early without, search the workflows, the
  test runners and the docs for who sets it, and write the step beside the test. A runner that
  compiles the file without the variable runs nothing behind the gate and reports it passed. A
  test file that no step runs with its gate open is a finding, also where older files of the
  repository are treated the same way: say so, and add the file to the step that sets the
  variable. The mutation run is made once with the variables of that step and no others: a
  mutant only a local variable kills is a survivor there. Missed on the same vsl branch
  (adversarial round 1, 2026-12-28, 3 of 3 refuters): six of seven tests of a new file
  returned early without a variable that one CI step sets, for one other file. The pass ran
  them with the variable set by hand and wrote "no CI job runs these" as a note. Sharpens the
  rev 162 and rev 202 bullets on kills under a build flag, which name flags, not variables.
  **The step that opens a gate is itself reached (rev 215).** Naming the step that sets the
  variable is half the row. Write beside it the job's trigger (`on:` and the job's `if:`),
  its runner, and every `exit` and skip between the step's first line and the line that
  runs the test. A job that starts only by hand, or a line behind an exit this runner takes,
  opens the gate for nobody: the row says "no run reaches it", and the commit message and
  the comments say the same. The tests of the file that need no variable get a row of their
  own: the automatic job that runs them, or none, since a runner that hides the folder hides
  them too. A line whose failure only prints a warning is no run either. Missed on the same
  vsl branch (adversarial round 2, 2026-12-28, 3 of 3 refuters): the fix for the finding
  above added the file to the one step that sets the variable. That job starts on a manual
  dispatch only and leaves with exit 0 before the line when the runner shows no GPU, and the
  workflow's own text says no GPU runner is configured. The commit message said the step
  "now runs" the file. Sharpens the rev 214 bullet above, which stops at who sets it.
  **A call on an object with nothing left to do tests nothing (rev 214).** For each public
  method, list its calls in the tests with the state of the receiver at each: nil, already
  released, live. A method called only on nil or released objects, or in a `defer` after which
  nothing is checked, has no test of its work: plant the empty body by hand and run. Generated
  mutants do not make an empty body of a one-line method, so its absence from the survivors is
  no kill. Missed on the same vsl branch (same round, 3 of 3 refuters): the release method that
  drops the error was called on a nil value, after a successful release, and in two `defer`
  blocks; with its body emptied all seven tests passed.
  **A test's failing input rests on what the other library promises (rev 214).** A test that
  makes a library call fail (a pointer it never gave out, a closed handle, a size it cannot
  serve) gets a row that quotes the sentence of that library's documentation which promises
  an error for that input. Where the documentation is silent or says undefined, the result on
  the review machine is one platform's answer: build the failure from a documented one (a
  second release of the same pointer, where the header promises an error), or give the test a
  switch of its own and say who sets it. "Ran sixty times here" is no promise. Missed on the
  same vsl branch (same round, 3 of 3 refuters): a test handed the device copy and release
  calls an address the device never allocated; the header requires a pointer from its own
  allocator and promises an error only for a second release.
  **A test's expected starting state is run under every flag that changes it (rev 216).** For
  each assert on a state the test did not set itself (a socket's mode, a buffer size, a
  default), grep the module for the build flags that set it (`$if <flag> ?`) and run the test
  under each, CI job or not. Where a flag changes the start, the test reads the state first and
  asserts that it is unchanged, not that it has one value. Missed on vlang/v#38250 (adversarial
  round 1, 2026-12-28, 3 of 3 refuters): the new test asserted that a socket starts blocking and
  failed under `-d net_nonblocking_sockets`, which starts every socket nonblocking. No CI job
  sets the flag, so no run had shown it.
  **A loop that sends or reads in parts is planted with its four usual bugs (rev 216).** For a
  loop over partial reads or writes that a diff changes or newly reaches (a loop around a changed
  call counts, even when no line of the loop changed; so do its offset and deadline lines), plant
  by hand, one at
  a time: the offset not advanced (each part starts from the buffer's start); the deadline
  restarted after each part; the timed path taken by an untimed call (a mode or flag applied
  where it must not be); and the bound removed (no switch, no flag). The tests that kill them
  need a peer that reads the whole stream and compares it byte for byte, a peer that keeps
  reading slowly so that every part succeeds and only the deadline can stop the loop, an
  untimed call followed by a check of the state, and a bound on the elapsed time beside every
  "it timed out" assert. A watchdog that ends a stuck call after some seconds lets a version
  that ignored its timeout pass, unless the test checks how long the call took. A byte check
  that prints both buffers on failure can flood the log or hang the runner: report the first
  offset that differs. Missed on vlang/v#38250 (same round, 4 findings, 3 of 3 refuters each
  but one, 2 of 3): resending from the start, restarting the deadline and switching the mode for
  untimed writes each passed every test of the module on Linux and macOS, and the new test's
  "timed out" assert passed on Linux with no bound at all, because its watchdog closed the peer
  after three seconds.
  **A skip at run time on a capability is a gate, also inside a fixture helper (rev 162).** The
  rev 101 per-platform rule and `detect_platform_gated_tests` see `$if` gates only. A test or a
  helper it calls that gives up when the machine lacks something (`os.symlink(...) or { return
  error('skip') }` under a loop that goes on; a second volume; root; a tool) is gated the same
  way, and a helper's skip is a skip of every cell built through it. Its row in the test
  discrimination table names the hosts where it runs and where it does not (Windows without the
  right to create symbolic links: no Developer Mode, not elevated); the skip prints a line that
  names what was left out; and the PR names where those cells do not run. Missed on vlang branch
  `os-replace-file` (adversarial round 1, 2026-12-06, 1 of 7 findings): where `os.symlink`
  fails, all 12 link cells of `replace_file_test.v`, the only test of the documented link
  behaviour, are skipped and the file still reports OK. Nothing skipped on the review machine,
  and the runtime skip was not treated as a gate.
  A test that prints "skipping" and returns is such a gate. Where the same cell can be built
  another way that needs no right (a junction for a directory link on Windows), build it that
  way too, so the cell runs on every host (rev 165). Missed again on vlang branch
  `os-rmdir-readonly-windows` (adversarial round 1, 2026-12-08): both `os.rm` link tests skip
  where symbolic links need a right, and no junction cell went through `os.rm`.
  The other way round is a defect too: a new test whose setup needs that capability and does
  not skip fails on a host without it, for a reason that has nothing to do with what it checks,
  and every assertion after that line never runs (rev 168). For each call in a new test's setup
  or helpers that needs a right, a setting or a platform feature (`os.symlink`, a second volume,
  root, a network, a tool), grep the sibling tests in the same folder for that call. Where they
  catch its error and skip (`err.code() == 1314 || err.code() == 87`, then `return`), the new test
  must do the same; `or { panic(err) }` or a `!` on that call is a finding. Put the call that
  may skip first, in a cell of its own, so a skip leaves the cells that need no right running.
  Missed on vlang branch `fix-os-to-wide-leaks-2` (adversarial round 1, 2026-12-10, 3 of 3):
  `link_allocations_windows_test.c.v` called `os.symlink` through a helper with
  `or { panic(err) }`; without Developer Mode or elevation CreateSymbolicLinkW fails with 1314
  (87 for the unprivileged flag on older Windows), the test failed, and its hard-link half never
  ran. `link_errors_windows_test.v` and `is_executable_windows_test.v` skip that case. The review
  ran on a machine where symbolic links work, and read the setup as setup, not as a gate.
- **An expected value does not come from the function the code uses (rev 137).** For each new or
  changed test, list the calls in its expected values and the calls in the code under test. A call
  on both lists makes the test compare the code with itself. Give the test another source: the
  system's own answer (the function its documentation names), the object itself (the folder the
  file ends up in), or a literal. Then run the test where the two sources differ; a case where
  they agree does not show which of them the test holds. For a path that means a current folder
  that is a link, beside the shapes of rev 113. Missed on vlang/v#31848 (maintainer review,
  2026-11-25): `caller_path` found the folder current on a drive with `os.real_path`, and its test
  expected `os.join_path(os.real_path(wd), name)`. From a junction both give the junction's
  target and Windows gives the junction, so the test could not fail; its two hand mutants switched
  off the two branches and left that call alone.
- **A test hook stands in for a call, not for the code after it (rev 139).** Where a test makes a
  call "fail" through a hook, the lines between the real call and what the hook returns (reading
  the error code, the close, the choice of outcome) run in no test that uses the hook. List those
  lines and break each at its own place, not in a helper that the hook calls too, and not only with
  a value that another test shows. A line whose breakage no test sees gets a test that makes the
  real call fail (an `LD_PRELOAD` library the test builds, a place where the call fails), or is put
  to the user. Missed on vlang/v#31848 (adversarial round 12, 2026-11-25): the hook `lock_error`
  returns `tool_cache_refused_lock(code)`. With `EAGAIN` in place of the code that `try_lock` reads
  after `fcntl`, the defect the maintainer reported is back and all 217 tests pass. The mutants of
  the inline pass changed the helper, or set that code to 0, which the test with a real holder sees.
- **A system's message in an expected value is asked of the system (rev 139).** The text of a
  system error differs between C libraries (`EIO` is "Input/output error" in glibc and "I/O error"
  in musl), systems and languages. Take it from the function that gives it for the code the test
  expects (`os.posix_get_error_msg`), or compare the code. The rev 137 bullet above allows that: what
  is tested is which code is reported, not its text. And run each new test, not only build it
  (rev 115), with each C library and flag set of the project's CI that this machine has. Missed on
  vlang/v#31848 (adversarial round 12, 2026-11-25): a new test expects "Input/output error", and with
  `VFLAGS='-cc musl-gcc -gc none'`, as in the CI job `tools-docker-ubuntu-musl`, it fails.
- **A changed predicate is tested through every caller, a second run included (rev 107).** When
  a fix changes what a predicate accepts (what marks a root, which names count as ours), grep
  every caller of the predicate and of any function that copies its logic, and give each one a
  test that the change decides. Where the program stores what the first run found (a record, a
  cache, an index) and a later run reads it back, that later run is a separate caller: run the
  fixture twice and assert on the second run. A test covers the change only if it asserts the
  case the change newly accepts (or newly rejects): a test of what the predicate still refuses,
  run through the same caller, does not cover a widening. Missed on vlang/v#31848
  (adversarial round 5, 2026-11-11): round 4 let a lock file of any user mark a root; the
  test reached it only through the walk of a first wipe, never through the record lookup
  a second wipe uses.
  **Measure it with `vprobe trace` (rev 107, hard rule 4).** Give the probe `source`,
  `test_file`, `test`, and every new or changed predicate in `functions`. It wraps each call
  of them and of the bool functions that call them, runs the tests once, and prints for each
  shape of input which caller brought it to the predicate and in which tests. Every line of
  its Gaps section is an accepted input that one caller is tested with and another never
  sees: a missing test, or a caller that cannot receive that input. Say which, per line,
  with the reason. Read the tables as well, for a refused input some caller never sees and
  for call sites no test reaches. It sees only tests that run the code in their own process;
  for a test that starts a separately built program the rows stay judged by reading.
- **Every parser of a name shape gets its own malformed-name tests (rev 107).** For each
  function that splits or matches a structured name (`<tool>-<hash>.<uid>`,
  `.<tool>.<uid>.toolcache.lock`), test the field boundaries in that function: empty field,
  non-digit where digits are expected, leading zeros, digits followed by more text, a missing
  or doubled separator. Covering one parser does not cover a sibling parser of a related
  shape: list them all (grep the separator or suffix literal) and tick each one. Missed on
  vlang/v#31848 (adversarial round 5, 2026-11-11): no test gave the lock-name matcher a uid
  part that is not digits, and the entry-name matcher had no boundary tests either (an
  entry with a leading-zero uid counted as another user's).
- **Run the mutants with `vprobe mutate`, and read which test killed each (rev 107, hard rule
  4).** Name every new or changed predicate and every name parser in `functions` (with
  `source`, their file): the probe generates one mutant per clause of each `&&`/`||`
  condition and per early-return guard of those functions, and these run before any
  hand-picked mutant (`--list` prints them unrun). Give further mutants as a file, line,
  text and replacement. The probe applies each, runs the
  tests, restores the file, and prints KILLED with the tests that newly fail, or SURVIVED. A
  survivor is a gap. So is a mutant of a changed predicate that only a test about something
  else kills: name the test that should have failed and add it. Run it on a scratch copy of
  the tree, not on the PR's worktree. The probe guards its own verdicts: it runs the
  unmutated tests (twice first, again during the sweep) and a null mutant (a comment
  appended to the file), reruns every killed mutant once, and ignores a test that fails
  without a mutant or under the null mutant. A test that fails in only one of a mutant's two
  runs is ignored for that mutant only, and the row reads `UNSTABLE` when no other test
  killed it. The probe names those tests. A flaky test, or one that fails whenever the source
  file is edited, in the diff's own test files is a finding of its own. An INVALID or
  UNSTABLE row was not settled: the probe exits 1 for it, and it is neither a kill nor a
  survivor. On vlang/v#31848 two blind
  runs took a test of what the changed predicate still refuses for coverage of what it
  newly accepts; the run that ran mutants reported the gap.
  **A mutant ended at the time limit is a kill only when the code never reached it (rev
  119).** When an unmutated run of the tests reaches the time limit too, the probe prints
  `TIME LIMIT` and files every mutant that also reached it as `TIMEOUT, not a kill`, untested.
  Run fewer specs at once, or the tree on a faster filesystem (an ext4 copy, not
  `/mnt/<drive>`), and rerun; never read such a run's kills. Before rev 119 the probe called
  each of them `KILLED (exit 124)`. Missed on vlang/v#31848 (inline pass after adversarial
  round 10, 2026-11-21): four specs side by side on `/mnt/s` reported 63 mutants (15 or 16 a
  spec) killed by the time limit while 4 unmutated runs a spec also ended there; rerun on ext4
  copies, the same four specs had 60 survivors where the first run showed 34.
  **A kill at the time limit is a test without a bound (rev 156).** When a mutant is killed only
  by the time limit and the unmutated run ends well before it, the test that would have caught
  the mutant reached an input with no bound: a walk of a whole drive, a wait with no deadline, a
  retry with no end. Name that input, then either give the case a row of its own that fails fast
  (a bounded tree, a deadline), or make the code refuse the input before the unbounded part, so
  that the mutant becomes equivalent; write which in the mutation log. A kill that costs a drive
  walk is not one a CI run will make. Missed on vlang branch `os-walk-ext-dir-windows`
  (adversarial round 1, 2026-12-01): with the root check of `walk_ext_windows` removed, the empty
  root listed `\*`, the root of the current drive, and the only failing row failed after walking
  it. The log read `KILLED | ... TIME LIMIT` against an unmutated run of under two seconds, and
  the skeptical review named it and changed nothing.
  **A kill that rests on a fixed delay has a margin, and its row names it (rev 183).** When a
  test catches its mutant only because something lasts a fixed time (a child that sleeps before
  it exits, a timer, a pause before the next step), the mutant is caught only while it misses
  that time. Find each such delay in the new or changed tests and write in the mutation log:
  the delay, what the code under test must do within it, and two more mutants beside the one
  that removes the step: the step bounded by less than the delay, and the step bounded by more
  (a wait with a time limit in place of a wait without one). The second passes wherever the
  test can only see the delay; then either the test is changed so that no bound passes it (the
  child waits for something only the finished step gives), or the row is a limit stated in the
  test's comment and put to the user, with how much a stalled machine must lose to hide the
  bug. A fixed delay is never a kill "on every machine". Missed on vlang branch
  `fix-flaky-execute-legacy-test` (adversarial round 1, 2026-12-17, 2 of 3 refuters could not
  refute it): the new test `test_exec_waits_for_a_process_that_closed_its_output` has its child
  close its output, sleep and then exit with a code the test checks. Both inline passes logged
  the dropped wait as killed and planted no bounded wait. On Windows a wait limited to less than
  the sleep fails the test, and one limited to more than it passes.
- **The mutants come from the diff: `changed_from`, and three more generated kinds (rev 110).**
  **`changed_from` is required, and loops are cut (rev 111).** `vprobe mutate` now refuses a
  spec with `source` and no `changed_from` (use an empty file for a new file). It also
  generates two mutants per `for x in items {` loop: the loop sees only the first item, and
  only the last. A loop that looks at every word of a line and is tested only with the word
  that matters first passes either cut. **Since rev 152 two more:** the loop sees the items in
  reverse order, and a loop that skips items with a `continue` of its own stops after the first
  item that gets past the skips. **The generated mutants of a new or changed function run even
  when the mutation run is limited to changed lines; hand-picked mutants do not replace them.**
  Missed on vlang/v PR 33063 (adversarial round 3, 2026-11-30, 2 of 7): of nine hand mutants of
  `fastc_take_preinclude_directives` eight were killed and one changed nothing, while writing the moved lines in reverse,
  or moving those of the first tagged group only, passed both tests: each test had one
  preinclude to move, in one group. Missed on vlang/v PR 31407 (adversarial round 15,
  2026-11-14, 2 of 4): the last sweep named three functions by hand, so the dropped
  `words.all(...)` clause of the `rep_pending` line in `check_inline_asm_raw_clobbers` was
  never generated, and no kind cut `inline_asm_raw_has_unread_prefix`'s loop over the
  mnemonic's words; both survived every fixture.
  **Every survivor gets its own disposition, checked (rev 111, verification).** Name a file of
  `id<TAB>key<TAB>kind<TAB>reason` rows in the spec's `dispositions` (the key, printed beside
  each survivor, names the mutant; since rev 125 a row whose key is not its id's mutant is
  refused, because a new mutant kind renumbers the ids); kind is finding, stated (the
  reason quotes the docs sentence), limit, or equivalent. An equivalent row quotes, in
  backticks, the code elsewhere in the file that makes the mutant change nothing. The probe
  refuses a range or list in place of one id, an equivalent row that quotes no such code, and
  a survivor with no row, and exits 1 until each is fixed. The blind rev 111 run generated the
  dropped `words.all(...)` mutant, saw it survive, and filed it in a bulk "equivalent by
  reading: #244, #245, #249" list; no code makes that clause redundant.
  **An equivalent row may cite a probe instead (rev 170, verification).** When what makes the
  mutant change nothing is a fact outside the file (a compiler flag that turns on another, what
  an OS call returns), the reason holds `probe: <command> => "<text>"`. vprobe runs the command
  in the spec's `tree` (else in its own current folder) and refuses the row unless it exits 0
  and prints the text. The reason still says why that fact makes the mutant change nothing,
  and a dropped release stays refused. Missed on vlang/v branch `os-survivor-tests`
  (2026-12-11): rows such as a dropped `freestanding ||` (a `-d syscalls` build also sets
  `freestanding`), Windows `ls` skipping `.` and `..`, and `CreatePipe` ignoring `nLength` had
  no code in the file to quote.
  Give `vprobe mutate` `changed_from`, the file as the last mutation run saw it (the merge base
  the first time). Every function whose text differs is added to `functions`, predicate or
  not, so a function changed after its last run cannot be left out. For those functions the
  probe also generates: both constant answers for a lone comparison that is stored or returned
  (`stays := x != .gone`, `return a !in b`); the argument as it came for every call of a local
  function that respells a string (`tool_cache_location(candidate)` becomes `candidate`); the
  same for a string method that only respells (`word.to_lower()` becomes `word`, rev 177); and
  the guard mutant when a comment stands between the `if` and its `return`. Run the whole
  generated list, not a selection from it. Missed on vlang/v#31848 (adversarial round 7,
  2026-11-14, 3 findings): the last runs named three functions by hand; `wipe_item` and
  `new_tool_cache_wipe_run`, changed after their own run, were not named again, and no
  generated kind covered a stored comparison or a dropped respelling. The generated list for
  that diff (124 mutants over 18 functions) holds all three mutants the agents found alive.
- **A test that stages a window asserts what the program says, not only the tree (rev 110).**
  A test that makes another party act between a look and an act (a hook, a pause, a second
  process) checks three things: what is on disk at the end, every summary line that names the
  object, and the exit status. A stored answer such as `stays := ...` feeds the summary alone,
  so a test of the tree cannot see it flipped. Missed on vlang/v#31848 (adversarial round 7): a
  build put a folder where the wipe was about to remove a link; the test checked the entry and
  the lock file, and `stays := false`, which makes the wipe report the kept folder as wiped,
  passed.
- **What the output says about an object holds for every line that names it (rev 103).** When
  a fix stops one message from contradicting what the run does ("keeping" a file that is then
  deleted), find every function that writes a line about the same object, in the real run and
  in the dry run, and add a test that asserts the contradicting lines are ABSENT, not only that
  the right line is present. Missed on vlang/v#31848 (adversarial round 2, 2026-11-09, 4
  findings): the fix took the folder's "keeping" line out, but `wipe_tool_cache_directory`
  still wrote `keeping <lock>` for each lock file before the folder was removed, and the dry
  run said `except <folder>` for a folder the real run deletes; the test checked only that a
  `removing <folder>` line was present.
- **A dry run carries the state the real run makes (rev 109).** A dry run is a second
  implementation of the run. For every change the real run makes that a later decision reads
  (a lock file it creates, a folder its removals leave empty, a link or file it removes), the
  dry run needs the same answer. Compare the dry run with the real run on every summary line,
  not only on the per-item lines, with one fixture per such change. Missed on vlang/v#31848
  (adversarial round 6, 2026-11-14, 4 findings): the dry run said a folder would go because it
  did not count the lock file the real run creates; it said a link or an empty nested tool
  cache folder would stay because it was still on disk; and the dry-run test compared only the
  "would remove" and "removing" lines.
- **Every resource held on purpose is a mutant (rev 109).** For each lock, handle or
  descriptor the code keeps by design (`held << lock`, a release placed late), add a mutant
  that releases it right after taking it, and a test that observes the hold from another
  process (a second process's lock attempt must wait). An inventory built from conditions never
  lists it, because holding is not a condition. Missed on vlang/v#31848 (adversarial round 6):
  a version of `probe()` that let every build lock go at once passed all the tests, though the
  wipe promises that a build starting meanwhile waits.
  **One mutant and one test per path that reaches the resource (rev 110).** List every way the
  code comes to hold it (a lock file that exists, one the code has just made, one it repaired)
  and observe the hold from another process on each. Missed on vlang/v#31848 (adversarial
  round 7): the test wrote the lock file before the wipe, so a `claim()` that makes the file
  and never locks it passed all 116 tests.
- **Every release is a mutant (rev 113).** `vprobe mutate` now generates one mutant per
  statement of a changed function that only gives a resource back (`C.FindClose(h)`,
  `C.CloseHandle(h)`, `free(p)`, `f.close()`, `mu.unlock()`), with that statement dropped. A
  test that compares results passes without the release, so a survivor here is the normal
  case and needs a decision: a test that observes the resource (the process's handle count
  before and after many runs, a second open that must succeed, a lock another thread must
  get), or a limit written beside the row. Do not file it as equivalent: a leak changes what
  the program does over time, and the probe refuses that kind for a dropped release. Missed on vlang branch `os-walk-windows-reuse-find-attrs`
  (adversarial round 1, 2026-11-20): the walk without its `C.FindClose` passed every test,
  and the generated list had no mutant for it because a release is not a condition.
  Memory a system call allocated for the code (a converted name freed with
  `RtlFreeUnicodeString`, a buffer from `LocalAlloc`) is such a resource (rev 167): measure the
  process's private bytes before and after many calls, after a warmup, and check that the
  measure moves with the mutant and not without it; skip only on a build where it moves without
  one (no garbage collector), with the skip printed. Missed on vlang branch
  `os-rmdir-readonly-windows` (adversarial round 2, 2026-12-09): dropping the free passed all 23
  tests; after 300000 calls private memory was 17 MB with the mutant and 2 MB without it.
- **A test undoes a change to the machine right after the step that needs it (rev 157).** In V
  a panic ends the program without running its defers, and an `or { panic(err) }` in a helper
  or a fault in the code under test is a panic. A test that changes something its folder's
  removal does not undo (a deny entry, an attribute that blocks removal, a mount, a junction
  out of its folder, an environment variable another test reads) undoes it right after the
  step that needs it, before any assert, and keeps the `defer` as a second line. Check it by
  breaking the code so that it panics inside that window and looking at what is left. Missed
  on vlang branch `os-walk-ext-dir-windows` (adversarial round 2, 2026-12-01): a test denied
  the listing of a folder and removed the deny in a `defer` only; a mutant that panicked
  during the walk left the deny and a junction behind, and the session folder could not be
  removed.
  **Better, a state that ends with the process (rev 158).** Where the test can get the same condition
  from something the process holds (a handle opened without sharing in place of a deny entry,
  a lock it holds in place of a lock file), a panic can not leave it behind, and no cleanup is
  needed. A cleanup of what an earlier run left is a last resort: it must look where that run
  left it (`v test` gives each session its own temporary folder) and must not remove what a
  process that still runs holds. Missed on the same branch (adversarial round 3, 2026-12-01):
  the fix of round 2 swept the temporary folder for trees of the same test with another
  process id. Under `v test` it never saw an earlier session's folder, and run directly it
  removed the tree of a copy that was still running; `os.rmdir_all` can not remove a tree
  that holds a folder denied the listing, so the left deny also kept the session's folder.
- **A new test file is built with every compiler the project's CI uses (rev 115).** Read the
  CI configuration for the compiler flags of each job that runs the tests (in vlang, `VFLAGS`
  in `.github/workflows/*.yml`, for example `-cc tcc -no-retry-compilation`, `-cc msvc`,
  `-cc gcc`, `-cc clang`). Build every new or changed test file once per flag set this machine
  has, with the fallback to another compiler switched off, and name the flag sets that were
  not run. The flags include every other one the CI test step passes, not only the compiler: in
  vlang `-W` for `test-self`, which refuses a deprecated call that a plain run only warns about
  (rev 192; missed on vlang branch `claude/project-thread-wxzyfa`, adversarial round 1, finding
  4: the new `gc_two_copies_vgc_test.v` called the deprecated `os.execute`).
  A local run that prints "falling back to" has not tested the first compiler. For
  each C function a test declares itself (`fn C.Name(...)`), search the other tests for the
  same name before writing it: a sibling that reaches it through `GetProcAddress` or inside a
  `$if` is written that way because some compiler's import library lacks the function. Missed
  on vlang branch `os-walk-windows-reuse-find-attrs` (adversarial round 2, 2026-11-20, 1 of 8
  findings): the new `walk_windows_test.c.v` declared `C.GetProcessHandleCount`, which the
  bundled TCC import library does not have, so the file does not link under the Windows TCC
  job's `-cc tcc -no-retry-compilation`. `exec_handles_windows_test.c.v` in the same folder
  says so in a comment and loads the function by name. Every local run passed through the
  fallback to gcc.
  **An expected value the C compiler decides is written as the expression (rev 215).** A
  test line that expects a number for a size or a layout (`sizeof` of a struct without
  fields is the case below) holds for the compilers that were run. A CI line with no `-cc`
  takes V's first choice, the bundled tcc, and another compiler only when tcc fails. Where
  the test file cannot be built here with a compiler the CI may use, put the expression
  alone in a small program with no import, build it with each compiler this machine has,
  the fallback off, and write the values beside the assert. Where they differ, the assert
  uses the expression, not the number. Missed on vlang-science/vsl branch
  `cuda-fix-add-scalar-memory-tests` (adversarial round 2, 2026-12-28, 3 of 3 refuters, both
  finders): a new test expected size 0 for three elements of a struct without fields. gcc
  and clang give such a struct no byte, tcc and MSVC one. The pass ran gcc only: tcc stops
  on that module's headers on Windows, MSVC was taken as unsupported from the README and not
  tried, though it builds the file and fails the assert, and the CI line names no compiler.
  Sharpens the rev 115 bullet above, which asks for builds and stops where none can be made.
  **A probe row stands for the compiler it names only when it says so (rev 166).** The same
  holds for every row of a probe, crossing or matrix that builds with a named compiler, and for
  every sentence such a row backs: record per row whether the build printed "falling back to"
  (or build with the fallback switched off and take a failure as the row's result). A row that
  fell back is a row of the fallback compiler. Before a row backs a claim about the compiler it
  names, compare it with the fallback compiler's own row: equal outcomes are checked for this
  first. Missed on vlang/v#33435 (maintainer review, 2026-12-08): the crossing probe read
  `build=ok` from the exit code in its `tcc_*_userres` rows, a program linking its own resource
  object. TinyCC had failed with `'__start_rsrc' defined twice` and V had built with GCC, so
  every such row equalled `gcc_*_userres`, and the doc sentence "TinyCC drops V's [manifest]"
  and a "measured" artifact cell rested on them.
- **A test that starts the compiler again is run under each CI flag set, both controls
  included, and does not pass those flags on (rev 149).** A test that runs `@VEXE` (or a name
  bound to it) builds a second program, and that build reads the `VFLAGS` and `VOSARGS` of the
  process that runs the test unless the test clears them. In vlang, `v test`, `v test-self` and
  `v test-all` unset `VFLAGS` before they start a test (`cmd/tools/vtest.v`, `vtest-self.v`,
  `vtest-all.v`), so the outer flags reach the child when the test file is run directly
  (`./v file_test.v`, as several CI steps do) and not under those runners; read what the
  project's runner does before deciding which runs show it. So the rev 115 and rev 139 runs are
  not only of the test file: run the test's known-pass row and its known-fail row (the fix taken
  out) once per CI flag set this machine has, run directly as well as through the runner, and
  read both results. A flag set that makes the known-pass row fail is a
  false failure; one that makes the known-fail row pass is a test that stops telling the two apart
  there, as when the flag set leaves out the file under test (`-gc none` drops the Boehm GC
  bindings). Clear the outer flags the way the folder's siblings do (`os.unsetenv('VFLAGS')` in
  `testsuite_begin`, or `'VFLAGS': ''` in the map given to `run_in_merged_with_env`), and name in
  the test's own arguments every setting the bug needs (`-gc boehm`). `detect_nested_vexe_env`
  (in the batch) flags a test that starts the compiler and clears nothing while a sibling in its
  folder clears. Missed on vlang commit 6469f6f4d0 (adversarial round of 2026-11-28, 3 of 3
  refuters): `pthread_typedef_test.v` built its program with a plain `cmdexec.run(@VEXE, ...)`;
  run directly, `VFLAGS='-cc gcc'` failed it with the fix in place and `VFLAGS='-gc none'` passed
  it without the fix, while 108 tests of the same folder clear VFLAGS and say why. Under `v test`
  it passed and failed as it should for each of the 8 flag sets a blind rerun of this rule ran.
  The inline passes ran the test with the default flags only, though rev 115 and rev 139 ask for
  each flag set.
- **Code that reads a C struct by field is built and run with every backend, and compared with
  base (rev 138).** The C backend lets the C compiler lay a `C.` struct out from the system's
  header. A backend that makes machine code itself (`-native`), or writes its own headers
  (FastC), lays it out from the fields the V source declares, and those may be in another
  order than the system's. So for every field of a `C.` struct that the diff reads or writes
  (`ent.d_type`, `st.st_mode`), and every struct it passes to a C call: build a program that
  reaches the line once per backend the project ships, with the base tree and with the head
  tree, and compare the output with the C build. A sibling that already reads the same struct
  does not settle it: the backend may know only the field the sibling reads. In vlang:
  `v -native`, `v -b fastc`, and the default; a backend that fails to build the program on
  base as well is named as not run. Missed on vlang branch `os-walk-linux-dtype` (adversarial
  round 1, 2026-11-25): the new Linux walk reads `d_type` and `d_name` of `C.dirent`. V
  declares that struct with macOS's field order, the native backend takes the offsets from the
  declaration, and every reported name lost its first two bytes while no folder was entered;
  base built the same way was right. The inline pass had run TCC, gcc, clang and the FastC
  bootstrap test, and no `-native` build.
- **A C constant handed to a system call is read out of the build for every target, and "not
  built here" names the command that was tried (rev 140).** The C backend takes the value of
  `C.O_DIRECTORY` from the system's header for the target. A backend that makes machine code
  itself keeps its own table of such values, and a table can be right for one architecture
  only: the open flags, `ioctl` numbers and some error numbers differ between amd64 and arm64
  on the same system. So for every `C.` constant the diff passes to a system or library call:
  list the backends and the target architectures the project ships for that system, and for
  each pair build a program that reaches the call. Where the target cannot be run, it can
  usually still be built (in vlang `v -b arm64 -os linux -o x.o file.v` on an amd64 machine):
  disassemble the call site, read the value that is passed, and compare it with the kernel or
  libc header of that target. Grep the repository for the constant's name first: a comment
  beside another use may already say where it differs. A line of the record that says a
  target was "not built here" or "cannot be checked here" is a claim like any other (hard
  rule 5): it names the command that was tried and the error it gave, or it is not written.
  A test of the change that is gated to one architecture is a row for every other
  architecture, not a disposition. Missed on vlang/v#32926 (maintainer review of
  `b70f02a1a9`, 2026-11-25, P1): the new Linux walk opens a directory with `C.O_DIRECTORY |
  C.O_NOFOLLOW`. The native backend's table gives every Linux target the amd64 values, so an
  arm64 build passes `O_DIRECT | O_LARGEFILE` in their place. The record said "not built:
  arm64" and judged the target by the layout of one struct; the cross build takes seconds on
  the machine the review ran on, and `vlib/builtin/linux_bare/bf.v` states the difference in
  a comment. The rev 138 bullet above was written from the same branch the same day and
  names struct fields and backends, not constants and targets.
- **A change to how a backend computes a value gets an operand table against the reference
  backend and base (rev 164).** For a diff that changes how a compiler backend picks a type,
  width, sign or rounding for an operation, generate the table, do not pick cases: every operand
  type (each width and sign), each operand position (left, right, both), each operand spelling
  of Angle A's rev 164 bullet, and each context the result is used in (assigned, returned,
  passed, compared, shifted, used as an index or as an operand of other arithmetic, each into a
  slot of the same, a wider and a narrower type, and inside a cast to a wider and to a narrower
  type). Run every row on base, on head and on the reference build (in vlang the C backend,
  `v run`), and give each row a test row: a row with no test is a gap the pass reports. A row
  where base agreed with the reference and head does not is a finding and
  blocking, also when head agrees with the checker's type: say which meaning the change chose
  and ask the user when it differs from what users got before. A commit or PR sentence that the
  change "matches" the checker or another backend is checked against the whole table (rev 150).
  Missed on vlang branch `native-untyped-literal-width` (adversarial round 1, 2026-12-05, 4
  findings from the robustness and sibling-parity lenses and a rerun of the correctness lens, 3
  of 3 refuters each): the fix computed a u8 or u16 operand with a literal at its own width, so
  on `-native` `int(c - 48)` with `c` u8 47 gave 255 and with `c` u16 47 gave 65535, where base
  and the C backend gave -1, and `i64(x + 1)` with `x` 255 gave 0 where both gave 256. With no
  cast at all, `x + 1` passed to an `i64` parameter or returned as `i64` gave 0, `1000 + (x +
  1)` gave 1000, and `arr[x + 1]` read element 0 instead of 256. The test's casts
  (`int((u32(x ^ y) - 1) >> 31)`, `u32(x ^ y)`, `i64(1)`) held no u8 or u16 operand and a
  literal in a wider slot or under a widening cast. Sharpens "Compare base and head on
  variations", which asks for shapes written by hand, not a generated table of operands and
  uses.
  **The other side of a "compared" or "operand" row is a table of its own (rev 182).** Where the
  changed result is compared or used in more arithmetic, the value beside it takes every type of
  the compiler's list, the opposite sign included, with -1 and both ends of its range, and the row
  runs under all six comparisons and as a loop condition. "No row has base right and head wrong"
  is written only with the axes that were crossed; an axis left out is named in the same sentence.
  The result is also cast to every type of the list and the cast is read at a wider type, as in
  `i64(int(x - 1))`, in each kind of file the compiler treats differently: a cast can keep bits
  that the narrower operation no longer makes.
  Missed on vlang/v PR 34195, found after its merge (2026-12-17): the PR kept `x + 1` at u32,
  and its test programs never compared a result with a signed value. `x + 1 > y` with `x` u32 1
  and `y` i64 -1 was true on base and in C and is false since, and a loop with that condition is
  skipped where it ran. The author had told the user that no row had got worse.
  **An operand that is an expression of constants is a row of its own (rev 186).** A table of
  variables and single literals never reaches the code that decides what such an operand is. For
  both sides, and under arithmetic as well as comparison, cross the operand types with: a named
  constant, untyped and typed, small and too large for the other operand's type; a constant defined
  by another; a local or parameter with a constant's name; each unary and each binary operator of
  the language over constants, taken from its grammar and not from the change's own list; those in
  parentheses and nested; a rune literal; a literal in each base, decimal included, each with and
  without underscores, on both sides of each range end; an enum of each storage type whose value
  needs the top bit, compared and after a cast to each wider type; `sizeof` and any other operand
  whose type in the language differs from its type in the generated code; a variable with a constant
  (`u - c`), compared with each type of the other sign; and each operator over two variables of
  different types, beside a third type. Where a value can be held in another type than the checker
  gives it, add a row where the two differ. Every operator a list in the change names also gets the
  mutant that drops it. The "Operand table" artifact has one line per axis of this list with its
  spellings and number of rows, or "not run" and the reason: an axis the generator lacks is
  otherwise dropped without a word. A line "not run" is a skipped step (hard rule 2), and a few
  hand-written rows per axis replace it.
  **The reference is chosen per kind of file (rev 186).** Where the language promises another
  language's meaning, as a translated file does for C, the reference is that language's compiler on
  the same expression, not the project's other backend: in such a file V's C backend is itself
  wrong on a rune sum, and a table against it calls the right answer a regression.
  **The project's own programs are the second table (rev 186).** Build every test, test input and
  example in the tree that the changed backend accepts, on base and on head, and compare output
  and exit status. Run each program that differs on the reference, and say for each whether it went
  from right to wrong. The inputs other tests keep (`testdata`, `.vv`) count: they hold the shapes
  a generator's author does not think of.
  **Patches on an inferred type are a design question (rev 186).** When the changed code guesses a
  source type from how the value is stored and then excepts shapes one by one (a constant, a
  literal, a rune), ask before the first adversarial round whether one function can derive the type
  from the expression. Each exception is a shape somebody noticed.
  **An operand with two types is compared with a value between them (rev 186).** Where an operand
  has one type in the language and another in the generated code, the code may use either, and which
  one can depend on the other side. For each such operand (`sizeof`, a sum of two types, an
  enum) write down both types and the range of each. Compare it with a variable of each sign that
  holds a value inside one range and outside the other, and with a negative one: no other value
  tells the two apart. The types of every table are the language's own list, copied into the
  artifact, with the platform-sized ones (`int`, `isize`, `usize`); a type left out is an axis line
  "not run".
  **A limit inside the change is exceeded once (rev 186).** A recursion that gives up at a depth, a
  loop that stops at a count, a table with a fixed size: build the input one past it by repeating
  the shape (a sum of 70 terms for a depth of 64), and run it on base, on head and on the
  reference. The answer the code falls back to is a result like any other, so a wrong one is a
  finding, also when nobody writes such input by hand: generated code does. Where the limit only
  guards against a cycle, build a cycle first: if the compiler stops before the code is
  reached, the limit protects nothing and goes. Moving a limit, or counting fewer steps, moves the
  wrong answer to another input. On this branch the first fix counted constants only, and a chain
  of 64 constants, each defined by the one before, was still compared wrongly.
  **A fix for one use of an operand is tried in its other uses (rev 186).** When the change corrects
  how a kind of operand is cast, run that kind through every use the language has for it, on base,
  head and the reference. This small table is written before the large ones: one row per kind the
  change names (an enum of each storage type, `sizeof`, a rune, a narrow integer) and one column
  per use: `==` and `!=` with a value of its own kind, `<`, `match`, arithmetic, a cast, an
  argument, a field. For an enum the first columns are `e == .top`, the same with `!=`, and
  `match e { .top {} }`, with `top` a value that needs the top bit: a cast to an integer tests none
  of them. A use that stays wrong is fixed or named in the PR text; "enums are fixed" over one fixed
  use is a false claim.
  Missed on vlang branch `native-mixed-sign-comparison` (adversarial round 1, 2026-12-18, 8
  confirmed, 3 of 3 refuters each, 4 of them regressions): the pass ran tables of every type pair,
  with literals on either side, and no named constant or operator over constants. In a translated
  file `u > -two` with `u` u32 1 turned from false to true. A fifth regression came out only when
  the author ran V's own test inputs on both builds: `b + large` with `b` u8 120 and the constant
  600 turned from 720 to 208. One test input in the tree, `literal_promotion.vv`, showed it. A blind
  pass with the first wording of this rule then left three of its axes out of the table without
  saying so, and by crossing two variables with a third found sums in normal files that neither the
  round nor the author had: the line per axis and that axis come from it. A second blind pass had
  every axis and missed two crossings inside one: the top enum value cast only to its own width, and
  underscores only in hex literals. So the line for an axis lists its spellings, not only their
  number. A third pass reported every finding, and its small programs held an operand no axis
  named: `u < sizeof(u8) - 2`, right on base and wrong on head. Following it up showed
  `i64(-1) < u - c` wrong on both, since both values were held as signed and the change looked
  at the values.
  Missed again on the same branch (adversarial round of 2026-12-19, 3 confirmed, 3 of 3 refuters
  each), after three passes with the rules above. `l < sizeof(u8) - 2` with `l` i64 4294967296 was
  false on base and in C, and true on head: the rows for `sizeof` compared it with -1 and with
  unsigned values only. `i < u + 1 + 1` continued to 70 terms, in a translated file, turned from
  false to true, since the walk over the sum gave up after 64. An enum stored as u32 was fixed
  under a cast and stayed unequal to its own top value under `==`, which the text did not say.
  While fixing them the author crossed every operator with all twelve integer types and found a
  fourth: `u + n > h` with `u` u32 1, `n` int -3 and `h` u64 4294967296 was right on base and
  wrong on head. The table for that axis had no `int` column, and no line said so.
- **A change to the type or library that does the arithmetic gets an edge-value table against
  base (rev 211).** For a diff that moves a numeric computation to another type, width or
  library (an f64 loop to an f32 BLAS call, a scalar loop to a vector or GPU kernel, a wide
  accumulator to the element type), list every intermediate value the old code computed, with
  the type that held it: each product, each sum, each scaled value. For each one build these
  inputs, as rows of the variation table of "Compare base and head on variations": one
  whose true intermediate value is outside the range of the new type while the final result is
  inside it, with terms of both signs; one where large terms cancel and leave a small one; one
  at the smallest values of the new type; and one with NaN and with inf already in the input.
  Run every row on base and on head, through the public entry point, for every element type
  the code takes and with each build of the library the project supports. A row where base
  and head differ is a finding, also when every test passes: above all a finite value on base
  that is NaN or inf on head, and equally a NaN or inf on base that head turns into a number.
  Tests written beside the change hold values of ordinary size. A sentence in a
  commit, PR or comment that results are "the same as before" is checked against this table.
  A difference the user accepts (the rounding of the narrower type) is written in the doc
  comment with a measured example, per library build.
  Missed on vlang-science/vtl branch `nn-attention-blas` (adversarial round 1 on `cad85ae`,
  2026-12-26, 1 confirmed): the commit moved multi-head attention from sums in f64 to f32 BLAS
  products. With tokens of 1e20 and 2e20 beside 0.1 and 0.2, and a key weight that flips one
  sign, the scores leave the f32 range before the softmax: base gave `[0.1, 0.2, 0.1, 0.2]`
  and the commit `[nan, nan, 0.1, 0.2]`. No pass before the round ran a value outside the f32
  range. The pass after the fix found the cancelling row: a weight of 0.37754068 on base and
  0.5 since, which the user accepted. Sharpens "Compare base and head on variations", which
  names resolvers and parsers, and the rev 164 operand table, which names compiler backends.
- **A rule in a layer several targets share is tested on each target (rev 164).** When the
  changed code is shared by targets the tests split up (an SSA builder that the amd64 and the
  arm64 backends both lower, a C emitter used for each OS), list the targets that reach the line
  and the test that covers it on each. A test gated to one target (`$if linux && amd64`) is a row
  for that target only; the others need a test that runs there, or a target-independent test of
  the shared layer, or the user's decision. Run the bug and the fix on each target this machine
  or a reachable one has (an SSH host counts): a bug the gated test was written for may exist on
  the others too. Missed on vlang branch `native-untyped-literal-width` (adversarial round 1,
  2026-12-05, 3 of 3 refuters): the width rule lives in `vlib/v/ssa/builder.v`, which the arm64
  backend uses too, and its only test ran under `$if linux && amd64`; on macOS arm64 it passed
  with 0 asserts, and a probe built with `-b arm64` from base on the same Mac printed
  `byte_eq(3, 3)` as -1 (1 under the C backend and with the reworked fix).
  Sharpens the rev 101 and rev 140 bullets, which named platforms and C constants, not targets
  of a shared layer.
- **The checks the project requires are run to the end in every round (rev 134).** Read the
  reviewed project's own guide (`AGENTS.md`, `CONTRIBUTING.md`) and its CI configuration, list
  the checks they require for the changed area, and run each one on the code the round ends
  with: a run from before the last edit is an earlier round's run. The tests of the changed
  files do not stand in for a suite the guide names; the suite is there for what else depends on
  the change. "To the end" means fail-fast off, no time limit reached, and the runner's own
  summary line read. A check that is not run (a system this machine lacks, a run too long, one
  the guide says to ask about first) is named with its reason and put to the user (hard rule 2).
  **A file that fails is compared with base by what failed.** Run the same check on base, built
  the same way on the same machine; one such run serves every round until base changes. For
  each file that fails on head, write each failing test with its assert and message (or the
  compile error) on both sides, with paths, temporary names, cache keys and process ids taken
  out. A difference that stays when both sides are rerun is a finding. Equal exit codes are not
  "the same failure": under `v test` two different failed asserts and a compile error give the
  same one. A file that stops before its tests run (a compile or link error, a missing header)
  tested nothing on that side: list it as not run, even when base stops the same way.
  **In vlang, for a change in `cmd/v` or `vlib/v`**, first run
  `vlib/v/gen/fastc/compiler_bootstrap_test.v` on Linux, 30 to 45 s: it builds `cmd/v` with the
  FastC generator, which refuses code that the C backend takes. FastC cannot build `cmd/v` for
  Windows at all (it refuses a `spawn` in `driver.v`), and there the test passes with 0 asserts,
  so a pass on Windows says nothing. It comes before `v test vlib/v/`, which `AGENTS.md`
  requires, and does not replace it.
  Missed on vlang/v#31848 (found 2026-11-23, in the branch since 9ea0bfa719, 2026-11-14, so
  through adversarial rounds 8 to 11 and their inline passes): FastC refuses the loop
  `for access in [C.O_RDONLY, C.O_WRONLY]` in `cmd/v/toolcache_nix.c.v`, so `v -b fastc cmd/v`
  failed. The rounds' notes record the test files of the changed code and no run of the suite.
  When it was run, 54 of its failing files failed on plain master on that machine too (some need
  `sqlite3.h` or X11, which it lacks), and the first comparison, by exit code, had to be redone
  by failing test, assert and message.
  **In vlang, for a change in `cmd/tools` (rev 139)**, run `v -silent -N -W -check build-tools` on
  Linux and on Windows, the step of `tools_ci.yml`: 22 to 26 s here, and it checks every tool.
  `-os macos` and the like check one file for a system this machine lacks. A module that one
  system's `$if` branch alone uses is an unused import on the others: a plain build prints a
  warning and goes on, `-W` refuses it. Missed on vlang/v#31848 (adversarial round 12, 2026-11-25):
  `cmd/tools/vup.v` imports `v.util.winpath` and uses it under `$if windows`; the step passes on
  master and on Windows, and fails on Linux. The inline pass had built `cmd/v`, and not the tools,
  in 24 modes, `-W` among them.
- **Equivalent is judged at the changed function's own result (rev 115).** A survivor is
  equivalent only when the mutated function returns and stores the same things as before.
  When another function makes up for the difference later (a second look before use), the
  mutant still changes what this function hands on. That value has a stated meaning (a field
  comment, a doc sentence), so either a unit test of this function asserts the meaning, with a
  fixture that holds the case, or the clause and the sentence both go. A dropped release filed
  as a limit follows hard rule 5: the limit names the run that shows why no test can see it
  (the build mode in which the resource comes back anyway, and the one in which it does not),
  or it is put to the user. Missed on vlang branch `os-walk-windows-reuse-find-attrs`
  (adversarial round 2, 2026-11-20, 2 of 8 findings): six mutation runs of the inline passes
  showed `&& (attr & 0x400) == 0` alive and three showed `free(wpattern)` alive. The first was
  filed as equivalent because `walk_enters` looks again, though the field it sets is
  documented as "a directory that is not a link" and the unit test of `walk_push_entries` had
  no link in its folder. The second was filed as a limit on the reasoning that the collector
  owns the buffer, with no run under `-gc none`.
- **A kill counts from a run that shows the test ran, on a system that reaches the line (rev
  119).** Four checks before a hand mutant's result goes into the log. First, read the test's
  own line: with `-stats` V prints `OK [n/m] ... k asserts | main.test_name()`. A test file that
  does not compile prints `FAIL 0.000 ms` with no test line, and a `-run-only` name that matches
  nothing passes with no test run at all; a kill names the failing assert's line, a survival
  names the test and its assert count. Second, type-check every changed test file on each
  system its `$if` branches name (`v -check file_test.v` on Linux and on Windows): a block under
  `$if !windows` is not checked on Windows, nor the reverse. Third, mutate a line where it is
  reached: a branch only one system reaches (a case-insensitive filesystem's, as on macOS; a
  `$if windows` block) is run on that system, or on one that behaves the same. On Linux and
  WSL a Windows drive mounted at `/mnt/<drive>` ignores case and reports inodes as macOS does,
  so a test whose folders lie there reaches the macOS branch. A mutant that survives where its
  line is never reached is no survivor and no kill: say where it ran. Fourth, when no layout is
  known that makes a mutant differ, build the code and the mutant and run both over candidate
  layouts (`vprobe matrix` with the mutant build in base's place, or the command by hand), then
  write the test for a layout where they differ. Missed on vlang/v#31848 (inline pass after
  adversarial round 10, 2026-11-21): of the tests written for that pass's survivors, two passed
  under their mutants because their layouts did not make the mutated clause matter, one failed
  on the code,
  one did not compile on Linux (a `mut` call on a temporary under `$if !windows`, which the
  Windows check skipped), and the spelling branch that only macOS reaches survived every ext4
  run. Each was caught only because the mutant was run by hand, with the test's own line read,
  before the kill was logged.
  **A kill under a build flag counts only where a CI job uses that flag (rev 162).** A branch
  under a compile-time condition other than the system (`freestanding || syscalls`, `$if prod`, a
  `-d` name, `-gc none`) is reached only by a build with that flag, so a kill there is a
  per-flag kill, as a kill by a platform-gated test is a per-platform one (rev 101). Search the
  CI configuration (`.github/workflows`, `ci/`) for the flag and name the job that builds with it.
  With none, the mutant is a survivor in CI: the PR says that no CI job runs that branch and how
  it was run by hand (in vlang, `./v -syscalls -stats file_test.v`; `v -syscalls test` stops
  with "exec not supported in freestanding builds"). Missed on vlang branch `os-replace-file`
  (adversarial round 1, 2026-12-06, 1 of 7 findings): `bf_rename`'s result set to 0 passed the
  default run and failed only under `-syscalls`, which no job builds; the pass logged it as
  "killed under `-syscalls`" and stopped there.
- **A test of a compile-time condition covers the compiler's lists, not the targets at hand (rev
  191).** When the diff picks a declaration or code by `$if`, the targets its test tries are a claim
  that they stand for every value the condition can take. Take the architectures and systems from
  the compiler's own lists (vlang: `known_arch_names` in `vlib/v/pref/os_targets.v`, and the
  names `directive_target_os` accepts in `pref.v`), give each truth value of the condition a
  row for every kind that differs (each 32-bit architecture, each system beside the one the test
  names), where `-check` reaches them. Then plant near misses that agree with the condition on
  every target the test lists, a list of those architectures in place of the pointer-size flag
  and the flag narrowed to the tested system, and run the test on each. A survivor is a GAP.
  Missed on a vlang branch (adversarial round 1, 2026-12-22): the test tried four architectures
  on one system.
- **Every input advance is a mutant (rev 104).** In code that scans or parses, delete each
  statement the diff adds that moves the input on (`tok = scan.scan()`, `p.next()`, a
  `lookahead.scan()` whose result is kept), one mutant each. A dropped advance is the commonest
  scanner defect, and an inventory built from conditions never lists it, because it is not a
  condition. Missed on vlang/v PR 31981 (adversarial round 8, 2026-11-09): deleting the scan
  after a call's `)` passed every test; `@[foo(x): skip]` fails under that mutant.
- **An index kept beside a filtered list is tested past a skipped item (rev 188).** When a loop
  counts every item and keeps only some, the position of an item and its place among the kept ones
  are two numbers that are equal until the first skip. Plant the one for the other wherever either
  is used (`kept.len` for `index`), and write a test with a skipped item ahead of the one whose
  looked-up value decides the result. Deleting the advance is the mutant above and does not stand
  in for this one: it gives every item the first position, which ordinary tests notice.
  Missed on vlang/v PR 35178 (adversarial round 1, 2026-12-18): operands whose constraint allows
  memory or a constant are skipped, literals are looked up by position, and no test had a skipped
  operand before a literal. The wrong index would have refused valid code.
- **Build the mutation inventory from the diff, not from the function under review (rev
  104).** Generate the candidate list, then give every hit a row:

  ```sh
  git diff $(git merge-base <base> HEAD) -U0 -- '*.v' ':!*_test.v' \
    | grep -E '^\+' | grep -vE '^\+\+\+|^\+[[:space:]]*//' \
    | grep -E '\bif\b|\bfor\b|\bmatch\b|\belse\b|\breturn\b|\bcontinue\b|\bbreak\b|or \{|in \[|&&|\|\||\.scan\(\)|\.next\(\)'
  ```

  Diffing against the merge base, not `...HEAD`, folds in uncommitted work; comment lines are
  dropped. Early returns, `continue`, `break`, `else` and `or {` are in the pattern because the
  mutation log already requires rows for them.

  Each member of an `in [...]` list is its own row: a whole-list mutant (`if false`) killed by
  one member's test does not stand for the others. Add one clear-at-the-boundary mutant per
  boundary row of Angle A's carried-state list, including boundaries in lines the diff did not
  change, since the grep cannot see them. On every rerun compare the generated list with the
  inventory file; a hit with no row is a GAP. Missed on vlang/v PR 31981 (adversarial round 8):
  the inventory mutated `[.comma, .semicolon]` member by member but the refusal list
  `[.rsbr, .colon, .lsbr, .rcbr, .eof]` only as `if false`, so only `.rsbr` was tested; and it
  covered the scanner in `signatures.v` but had no mutant clearing the pending flag at
  `decl.v`'s unchanged `pub mut:` branch, whose one test runs only on macOS and Linux.

**Artifact: test discrimination table.** One row per new gate, clause, branch
or choice: `condition — mode/configuration reaching it — passing-side test —
rejecting-side test (or GAP, with the observables considered) — plausible-wrong
mutation tried — result — fixture lines that failed — passes on base? (rev 154)`. State "no new conditions"
explicitly when the diff adds none.
Three more groups of rows (rev 172), each with the test that covers it or GAP:
- **Ways out:** for each scope whose end the change acts on, one row per way out the parser's
  jump statements list (normal end, `return`, `break`, `continue`, labelled jump, `goto`,
  propagation).
- **Kinds:** for each new typed temporary, holder or copy, one row per kind the type
  declarations list (in V's v3 the variants of `types.Type`: each primitive, char, rune, string,
  nil, none, array, fixed array, channel, map, pointer, function, Option, Result, struct,
  interface, enum, sum type, alias, multi-return, void).
- **Panics:** one row per panic or internal-error branch in new code.
A cell filled by a probe run is GAP, not coverage: a probe that works today pins nothing. Each
GAP row is a finding (a missing test) unless the user accepted it. Missed by a blind pass of
2026-12-11: it ran break, continue and eleven value kinds as probes, saw them work, and reported
no missing test, because the table had rows for conditions only.

- **A branch that one build reaches has a test that fails when it is removed (rev 192).** A
  redirect or `#if` branch that only some builds compile (an object file built with other
  defines, a header included before or after another, a cached module) is planted away in each,
  and a named test must fail. When the whole-program build reaches the same effect by another
  route, the test calls through the route the branch serves. Missed on the same round as the
  two Angle F bullets of rev 192 (finding 3): the vgc branch of `vlib/v/pthread_helper.h` is
  reached only through the separate `pthread_helper.o`, since the program's own redirect comes
  first; every test passed with the branch removed. The rows are listed from the diff, not from
  memory. This command lists every added `#if`, `#ifdef`, `#else` and redirecting `#define` in a
  C header or a file built on its own:
  `git diff <base> -- '*.h' '*.c' | grep -nE '^\+\s*#\s*(if|ifdef|ifndef|elif|else|define)'`.
  Each line it prints is one row, with the planted change and the name of the
  test that failed. A digest, a
  "unchanged" note or a line count of such a file is not a row. A blind pass that skipped this list
  reported `pthread_helper.h` only by its digest and missed the finding.
- **A test that counts exits in source text is mutated with each form the language allows (rev
  216).** A test that scans source lines for error exits counts the forms its patterns name. List
  the forms from the grammar, not from the test: a return of an error built by any helper, of a
  wrapped or cast error, a propagation mid-line or before a trailing comment, an or block that
  returns the error, a statement split over lines. Plant a new exit of each into the function and
  run: a form that leaves the test green is one it does not count. Extend the count, or the
  comment names the forms it does not count; "any new exit fails it" is false until each form
  does. Missed on vlang/v PR 38423 (adversarial round 1, 2026-12-28, 10 confirmed): the count
  saw four forms; six other forms of a new exit passed all three test files.
- **A test that reads generated code is planted on every side of what it checks, and names its
  reach (rev 221).** A test that asserts a property of generated C or of a listing by patterns
  (a line starts with a call, a count of branches, one line holds a name) sees only what its
  patterns name. Write the property as one sentence, then plant edits that keep every value and
  break the property: left of the checked token, right of it, on the line before and the line
  after, in a second statement that the generator writes in another form, in an earlier return,
  inside the argument, and an early exit inside each loop the test reads. Run each; one that
  passes is a gap. When a second round finds such a
  plant, the design question of hard rule 3 is a comparison of whole definitions with a saved
  text. That comparison has a reach of its own, written as the Generated-code tests table, each
  row with a plant that fails or the sentence of the docs that states the limit: the functions
  that feed or call the compared ones, from the call graph and not from the test's list; each
  build the code names in a compile-time condition (a release build, a target, a memory mode),
  planted with a branch under that condition; each attribute that leaves the compared text
  alone (overflow checking, inlining); and the flags the test itself is built with. Missed on
  vlang branch `subtle-value-barrier` (adversarial rounds 1 to 7, December 26 to 30, eighteen
  test gaps confirmed): pattern checks of a constant-time barrier were patched one hole per
  round for six rounds (the mask used raw after the checked line, a second assignment, a raw
  bit left of the call, an early return, a term after the call). The class came back in
  every round and each fix added a clause. Round 7, after the switch to saved texts, found
  the reach: a function that feeds the mask, a branch for release builds only, and an overflow
  attribute that no test guarded. A test that parses another tool's listing is also run on the
  output of each implementation of that tool the hosts have: the listing readers of this branch
  wanted the separator one disassembler prints and another does not (round 3). Existing rule:
  "A test that counts exits in source text is mutated with each form the language allows" (rev
  216), written for source text.
- **Each ordered pair of checks in each changed function is swapped, one table row each (rev 217).**
  For every function the diff changes, list its checks that give different errors and can both
  fail on one message, also when they read different fields (length against repeat, name against
  repeat, empty against overlong; a new check against every older check of its function, such as
  an extension-order check against the session-id and the compression checks, rev 220): one row
  per ordered
  pair of the Check order swaps table, filled by moving one block and running. The row names the
  failing test and its message (hard rule 5). A swap every test passes is a gap: add the input that
  fails both checks. The pairs are read from the function, not from the order claims of the message
  (rev 210). Missed on vlang/v PR 38423 (adversarial round 1, 2026-12-28, 2 of 10): swapping the
  repeat check with the overlong-length check in an extension-list parser, and the repeated-name
  check with the empty and overlong name checks in a name-list parser, passed every test; a blind
  pass listed both as not planted. Missed again on vlang branch `claude/quic-psk-last-extension`
  (adversarial round 1, 2026-12-30, 1 of 1): a new check that the pre_shared_key extension is last,
  placed after the version, session-id and compression checks of a ClientHello parser, was
  swapped with none of them in the inline pass, which wrote one row (against the version check)
  because the rule said checks that read one input and the older checks read other fields; moving
  the new loop before the session-id check, and before the compression check, passed every test.
- **A plain-error exit has a row with a coded mutant of that exit (rev 217).** For each exit the
  docs or the table say stays a plain error (truncated, overlong), old exits included: one row of
  the Plain-error exits table with a specific alert code planted on that very exit, and the test
  that fails on the code, not the message. A mutant killed on another exit proves nothing for this
  one (rev 210 asks it only of added exits). Missed on vlang/v PR 38423 (adversarial round 1,
  2026-12-28, 1 of 10): a truncated and an overlong extension given an alert code passed every
  test; a blind pass killed a mutant of a third exit and saw no gap.
- **A search is tested past every bound the code could use (rev 217).** For a membership or search
  over a list, plant a prefix-bounded mutant for each bound 1, 2, 4 and 8, and write the Search
  bounds table of the list positions the tests use for the target. A test whose target sits only
  at the first entries, or only at the first and the last, cannot fail the mutant of bound 2.
  Missed on vlang/v PR 38423 (adversarial round 1, 2026-12-28, 1 of 10): a test named "searched,
  not sampled" held 1.3 in the first two entries only; a blind pass planted first-only and
  last-only and kept no row for a bound of two.
- **A test helper is read for what it returns when an earlier stage fails (rev 217).** For every
  test helper in the diff that runs several stages and returns one result (a refusal, a status),
  write one Helper stage rows entry: what it returns when stage one fails, and the plant that
  makes stage one fail in each row of the test. A helper that hands back the first stage's refusal
  makes an equal-message assertion hold for the wrong reason; the helper returns the refusing
  stage and each test asserts it. Missed on vlang/v PR 38423 (adversarial round 1, 2026-12-28,
  1 of 10): two of three rows stayed green with the extras on the first hello, refused at the first
  stage, as a retry helper returned that refusal as the second; a blind pass listed it as not
  planted.
- **A list the user sets is tested with each entry its documentation reads apart (rev 218).** For
  a search over a list that the user or the system sets (PATH, an include path, folders in a
  variable), take from the system's documentation every entry read differently from a plain
  folder: an empty entry, `.`, a relative folder, a folder that may not be searched, a file where
  a folder should be. Each gets a test row on each system the code runs on, and a planted filter
  that drops that entry has to fail one. A comment that calls the search "shell-like" names these
  entries. Missed on `v timeout` branch `claude/zealous-gates-360e5e` (adversarial round 1,
  2026-12-24, 1 of 10 findings, 3 of 3 refuters): no test held an empty or a `.` entry, and a
  planted filter of both passed every test on Linux.

**A diff that adds a diagnostic, a rejection or a validation gate fails in two
directions, and every angle above hunts only one of them.** Angles A–J ask
whether the new check misses a case it should report (a false negative). The
other direction is the one a maintainer finds first: a program the previous
build compiled and ran correctly, now refused (a false positive). vlang/v#31407
(medvednikov, comment 6633807070, 2026-11-04): six rounds — three `/vreview`,
three `/adversarial-review` — on the raw-asm clobber check found nothing, then
the maintainer built the pre-PR revision and the PR head side by side and ran
four ordinary programs through both: a named `const` operand (typed by V at
native width, emitted by cgen as an uncast value, so GCC used 32 bits), the
`flags` clobber (already listed beside `cc` in `util.asm_clobber_is_special`),
an `.intel_syntax` region (operand order reversed, so "the last operand is the
destination" was wrong), and an `.if 0` body (never assembled). All four passed
on the old build and were rejected by the PR. None was exotic: each was a word
from the input vocabulary the old build already accepted that nobody had
enumerated, because every lens was pointed at the new check and none at the
old acceptance surface.

**A diff that moves, reorders, rewrites or drops generated output gets this angle too (rev
152).** Output that used to compile in one order is accepted input as well: a program whose
moved line depended on what came before it (an earlier header, a `#define` a build flag writes,
the wrapper lines written around it) builds on base and fails on head, with no new diagnostic
anywhere. Enumerate, from the producer's code, every kind of input that writes a line the diff
moves and every line that can stand next to it, write the smallest program per kind, and build
it with base and with head. Missed on vlang/v PR 33063 (adversarial round 3, 2026-11-30, 1 of
7, with two shapes): moving `#preinclude` lines ahead of the other includes broke a preinclude that needs a type
from an earlier `#include`, and moved it ahead of the `#define` a `#flag -D` writes; the angle
was not run because the diff added no rejection.

**A changed declared type gets one program per way V reads the type (rev 191).** When the diff
changes the declared type of a `pub` field, parameter, return value, constant or type alias, in one
branch of a `$if` too, the type is accepted input: a program that builds on base may stop building,
or build and behave otherwise, with no new diagnostic anywhere. **This runs also when the diff adds
no rejection.** For each public name whose type changed, write one program per context below, have
each print which branch ran or the type V gives it, and build and run it with base and with head.
"It builds on head" is not a pass: compare the output. A literal written straight into a call takes
the expected type, so it shows nothing about an inferred container.

- the value passed, returned, appended and assigned where a sum type with a variant of the old type
  is wanted, and cast to that sum type. Each context gets its own row: one can lose the value
  without a word while another fails in the C compiler or in the checker;
- `is` and `match` on a sum type that holds both the old and the new type, built from the value;
- `$if T is <old type>` in a generic function, and `$if f.typ is <old type>` over the fields of
  the struct;
- inferred containers bound to a variable first (an array literal, a map value) and `.map`, then
  passed where a container of the old type is wanted;
- the value given to a parameter, a struct field and a `&` reference of the old type;
- the result type of arithmetic with an unsigned and with a narrower operand (`typeof`);
- what the program prints for the type and the value.

A context that behaves differently with no diagnostic is a finding of its own, and so is one that
fails in the C compiler. The list is a start: add the other ways the changed type is read. Missed
on a vlang branch that widened public fields (adversarial round 1, 2026-12-22): the inline passes
reported none of the shapes the round confirmed.

For every diff that adds or widens a rejection:

- **Acceptance widening is a regression surface too, and the reference is the target base's
  parser, built fresh.** A backend that accepts a construct the frontend refuses is a
  defect when the target base's own diagnostics refuse it: grep the diagnostic text in the
  parser (for example `cannot use attributes on embedded structs`) and build the reference
  from the PR base, not from the worktree's own binary, which can be older than the base.
  Do not exclude widening from scope on the grounds that the program is "invalid" until the
  parser diagnostics for that input have been checked. vlang/v PR 31981 (2026-11-07): the
  fastc change accepted `Inner @[json: '-']` on an embedded field; a reviewer pointed at the
  parser's diagnostic. The review had scoped widening out, and the parity check ran against a
  stale binary, so neither step read the parser.
- **Refusals must cover every entry point to a construct, not only the common one.** When a
  refusal applies to a construct (embedded fields refuse @[skip] and @[required]), list each
  spelling that reaches it (trailing, default-carrying, leading) and check each one refuses.
  A leading flag that is dropped silently on an embedded field is the same defect as a
  trailing one that is refused. PR 31981, finding 2.

- **Enumerate the accepted vocabulary first, from the code, not from memory.**
  Find every list the OLD code uses to accept or classify this input: keyword
  tables, synonym lists (`asm_clobber_is_special`), directive sets, constraint
  letters and their modifiers (`=`, `+`, `&`, `%`), each modifier beside each
  other operand kind it can share a register with, every expression kind an operand may be, every binding an
  identifier may resolve to (local, parameter, const, global, enum value).
  Write the list down as an artifact BEFORE judging the new check. For each
  entry state whether the new check handles it, ignores it correctly, or
  misclassifies it. An entry the new check never considers is a candidate,
  not a pass.
- **A gate that tests spelling admits more than its name says.** When a condition
  decides from text or shape (`is_ident`, `starts_with`, a character class, a regex),
  list what else has that spelling, then read how the real AST classifies each one:
  keywords, literals, type names, enum values. Each is a vocabulary entry with its own
  program. Prefer deciding from the AST node. Missed on vlang/v#31407 (medvednikov,
  comment 6686391495): `inline_asm_is_ident` was treated as "a named variable", but
  `true` and `false` pass it too, so `"r" (true)` was rejected as 8-bit. Round two had
  already shown `const flag = true` as a C `int`; the fix covered constants, and the
  same reasoning was never tried on the bare literal.
- **Build the list from the source, then keep it open.** Name the old-code location
  each entry came from, one entry per row. A list written from memory, or handed to
  finders in a prompt, repeats the author's blind spots: #31407's round-four finders
  got a list of binding kinds with no literal in it, and none tried one.
- **A list that mirrors another tool is enumerated from that tool (rev 106).** When code keeps
  its own copy of another tool's vocabulary (the prefix words or mnemonics an assembler takes,
  the flags a compiler accepts), derive the copy from the tool, not from its manual or from
  memory: feed it every candidate word and keep the ones it accepts, reading the output (the
  encoded bytes, the parsed form) to tell the vocabulary from coincidence. Take candidates from
  the tool's own binary, including every suffix of each string, since a tail-merged string table
  stores `wait` only inside `fwait`. Missed on vlang/v PR 31407 (adversarial round 9, 2 of 3):
  the unread-prefix list was written from the parser's list and the segment words; GNU as also
  takes `wait`, `ht`, `hnt`, `word`, `aword` and `adword`, each read as a mnemonic with the real
  instruction as an operand, so a balanced save and restore was reported. The same pass found the
  string aliases `smov`, `ssto`, `slod`, `scmp` and `ssca`, which a `rep` count must cover.
- **A public type name left behind as an alias is a narrowed type (rev 179).** A diff that moves
  or renames a public type and leaves an alias at the old name, or that changes the receiver of a
  public method, adds no rejection and still gets this angle: V does not take an alias for the
  type everywhere. **First ask whether the old name can keep its own type** and forward only the
  work: that removes the class, and costs a second copy of the type's methods until the old path
  goes. Put it to the user with the count of programs each design changes (hard rule 3). Where an
  alias stays, write one program per way a user's own declaration can hold the name, for
  every exported type (interfaces and option structs too, not only the main one). Run each on
  base with the old name, and on head with the old and with the new name. The ways to start from:
  - the type embedded in a struct, its methods called on that struct, and that struct passed
    where an embedded interface is wanted. **An exported interface is a row of its own here**: a
    struct that embeds it and calls its method (`struct H { m.Iface }`, `h.method()`) is
    not the `implements` row and not the `match` row, and passing those two says nothing of it;
  - a struct that `implements` the interface, and a `match` on a value of the interface type;
  - a variant of a sum type, and the return type of a method of the user's interface;
  - an array, a map, a channel and a `[]thread` filled from a method that returns the type;
  - the user's own alias of the name, of the value and of a pointer, with a call chained after
    `!` or `or {}`, not only a lone call, and a static method (`Mine.new()`);
  - a function type, a generic argument given and inferred;
  - a comptime type check (`$if f.typ is m.T` over a struct's fields): it compiles and takes the
    other branch, so print which branch ran. Try it with and without `import m as x`: on vlang/v
    the branch changed only under the other name (`comptime_field.v`);
  - **the type's name as the program prints it** (`typeof`, `println` of a value, an error message
    that holds it): report a changed name as a finding of its own, not as a consequence of the
    move. Where the docs do not state it, a user who compares or logs the text finds it first.
    Print a value of **every** exported type, the option structs with their defaults and a struct
    of the user that holds or embeds them included, and give the finding one row per type with
    both texts; a table of the main types alone hides a change in the text's shape;
  - each method with a changed receiver as a value (`f := key.m`) and as an expression (`T.m`),
    called the way base wanted it.

  The list has grown in each round so far, so it is a start, not the vocabulary. For the same
  reason a doc that tells users what breaks gives the rule (change the import) and examples;
  "two uses" or "these are the known ones" is a claim that the next program disproves. Missed on
  the vlang/v commits that moved `x.crypto.curve25519` to `crypto.x25519` (adversarial rounds 1
  and 2, 2026-12-16). Round 1: the README said two uses break, and four more kinds did. Round 2:
  its table, corrected from round 1, had no embedded `Derivator` and no chained call on a user's
  alias; 25 more programs were run in between and none was of either kind. A blind rerun with a
  first draft of this bullet then reported `implements` and `match` on the interface but not the
  embedded one, and dropped the printed names as a consequence of the move. A second one reported
  the names of the key types; its own output also held the changed `SharedOpts` text, and the
  report did not. Keeping the old types ended the class: of 152 programs that base runs, 46 behaved
  differently with aliases and 1 with the old types kept. Programs and output:
  `reference/probes/rev179`.
- **Build the pre-PR program, not the test.** For each vocabulary entry, write
  the smallest valid program that uses it and that the old build accepts; run
  it through both builds (or through the checker's fixture mode when the host
  cannot execute it). The maintainer's method on #31407 is the template:
  `git worktree add` at the merge-base, build both, run every program through
  both. A fixture in the PR that contains only the inputs the author thought of
  is not this step.
- **Scope directives and modes, not lines.** When the checked input has
  region-changing constructs (a syntax switch, an assembler or preprocessor
  conditional, a macro definition, a mode flag, `$if`), ask what each one does
  to the lines AFTER it, not whether skipping the construct's own line is
  right. "The directive is skipped" was true on #31407 and irrelevant.
- **Treat your own grounding as a hypothesis.** The CONTEXT handed to finders
  on #31407 asserted "AT&T templates" and "an identifier is a typed variable"
  as facts; both were the bugs. Any sentence in a review brief that begins
  "the input is always…" or "X is a…" is a claim the review must test, not a
  premise finders may rely on. Put such sentences into the vocabulary list as
  entries to attack.
- **Trace the reference grammar end to end before probing (rev 101).** When the diff
  scans or parses input that another tool also parses (an attribute group, a template, a
  directive line), read the reference function from its first line to its closing brace and
  record that line range in the artifact. Stopping at the branch you came to check is not a
  read. Then write one row per branch that consumes input: what it consumes, and what ends an
  item there (a separator, a fixed number of tokens, the first closing bracket, the end of the
  group). From those rows build two probes for each branch, run on default V (or the reference
  tool), base and head:
  - **adjacency**: the next item written directly after the branch's construct with no
    separator (`@[json: 'x' skip]`, `@[foo(x) skip]`, `@[foo skip]`);
  - **nesting**: each bracket the model counts, nested in itself (`@[foo(bar(x), skip)]`),
    because the reference may stop at the first closing bracket where the model counts depth.

  A sentence about the reference grammar that comes from a session summary, memory, an earlier
  round or a code comment is a hypothesis to re-derive from the source in this pass. Missed on
  vlang/v PR 31981 (adversarial round 7, 2026-11-08, 12 confirmed, 11 unanimous): a summary
  carried across context compaction said V's attribute items are "separated by top-level `,`
  or `;`". The review read `parse_field_attrs_with_kinds_mode` up to the dot merge and stopped,
  never reaching the one-token `: arg` branch, and every probe put a separator between items.
  V starts the next item as soon as one ends, so `@[json: 'x' skip]` and `@[foo(bar(x), skip)]`
  lost a flag the base set.

  **Artifact: reference-grammar trace.** The reference function and its full line range, one
  row per consuming branch (`branch — reference file:line — what ends the item — model
  file:line — adjacency probe result — nesting probe result`), then the caller's line range and
  one leftover row per token class (rev 104), or "no model of another tool's grammar in this
  diff".
- **What the reference leaves is read by its caller (rev 104).** When the reference function
  can stop before the construct ends (V's attribute group ends at its first `]`, a call's
  arguments at their first `)`), the tokens it leaves go back to its caller, and the caller's
  recovery is part of the grammar: a catch-all `else { p.next() }`, a skip-to-sync loop, a test
  for a following `=`. Extend the trace into the caller, name its line range, and give the
  leftover path its own row. Probe the leftover with one token of each class (`]`, `,`, `;`, a
  number, a string, `=`, `(`, `{`) and, after it, with each thing that can follow (another
  attribute group, `= default`, the next field), in every position the model calls the scanner
  from (leading, trailing, after a default). A model that copies one leftover token (a stray
  `]`) has ported part of the caller, and the other classes are the regression. Phase 0 step
  7's call-path rule applies to a reference grammar as it does to a sibling. Missed on vlang/v
  PR 31981 (adversarial round 8, 2026-11-09, 8 confirmed): round 7's fix skipped the `]` that
  a nested `@[a[b]]` leaves, but V's `struct_decl` drops any token it doesn't expect
  (parser.v:3105), so `@[a[1], 2]`, `@[default: x[0] + 1]` and `@[x[0] == 1]`, which base built,
  were refused. The same leftover makes V give a following group to the next field and ignore
  `= 1`, which fastc has never modelled.
- **A slot that takes one token takes any token (rev 104).** When a reference branch consumes
  exactly one token of any kind (V's `name: arg`), probe the slot with each opener the model
  counts anywhere (`{`, `(`, `[`) and each token on the model's refusal list, and run each
  probe through the whole build down to the C compiler. List every other pass in the model over
  the same input (a brace counter that finds the end of a struct body, a pre-scan for fields)
  and give each a row: the scanner function can agree with the reference while another pass
  miscounts. Missed on vlang/v PR 31981 (adversarial round 8): V accepts `@[foo: { skip]`;
  fastc's attribute scanner did too, but another brace-counting pass ended the struct in the
  wrong place and the build failed in C, on base and head.
- **Read what the next stage actually emits; never infer it from the type.** A
  rule that predicts another tool's behaviour (what register GCC picks, what an
  assembler does with a directive) is a claim about that tool's real input and
  semantics. Generate the output (`-o out.c`) and run the tool. The first fix for
  #31407's const finding reasoned from V types ("a typed constant keeps its type"):
  round-two probes showed `bool` constants as C `int`, `sizeof` as `size_t`, enum
  constants as `int`, and `u16(1) + 2` promoted to `int`. Modelling `.previous` as
  "return to the site" was wrong the same way: it swaps, and `.popsection` restores
  both sections. When the prediction cannot be made reliable, stay silent on that
  input rather than guess; the downstream tool still rejects the real mismatch.
- **A model of another tool that keeps failing is the bug.** If two review rounds
  in a row find new defects in code that re-implements another tool's rules, stop
  patching and replace the model with an allow-list of inputs you can prove, staying
  silent on the rest. On #31407 the assembler state machine took 18, 15 and 13
  confirmed defects across three rounds. The allow-list that replaced it is about
  half the size, and its next round found 14 narrower gaps, closed by tightening the
  list or disclosed as limits. A diagnostic can always say less. State what the
  silence gives up in the PR. The rule binds at the second round even when each finding has a one-clause fix, and it
  covers a resolver or analyzer as well as a diagnostic: anything that picks one reading
  of what another tool would do. graphify's call resolver modelled V's order between a
  function, a type and a const through 22, 13 and 20 confirmed findings, each with a compiled
  program behind it. Replacing the model with "only where the caller can see no function of
  the name" removed the clauses, changed none of the 14 real edges it existed for, and
  brought differences from base on the fixtures from 102 to 40. Disclose what it gives up.
  **Keep a model ledger, because nobody counts rounds by memory.** For every function
  that models another tool (a stack or register tracker, a constraint allocator, an
  assembler or parser state machine), keep one row per review round that touched it,
  inline `/vreview` passes included: the round, how many confirmed findings landed in
  the function, and whether the fix added a clause or removed one. Two consecutive
  rows with findings stop the fix: the next step is the allow-list question, asked
  before any patch. Missed on vlang/v#31407 (adversarial round 4, 2026-11-07, 19
  confirmed): the push/pop save model added for round 1 took findings in four inline
  passes and two adversarial rounds, and each was patched with a new clause (slot
  widths, gaps, frames, stores, one-operand stores) while this rule sat unapplied two
  bullets up.
- **Advice chosen from the model's silence is part of the model (rev 105).** A message that
  offers a cheaper fix when the model saw nothing of a kind ("only `rdx` is written, so add
  `rdx`") decides from a model that sees only what it was taught: a write through an operand
  reference, or by an instruction it has no table for, reaches the cheaper branch. Give the
  cheaper advice only when the absence is proven over the whole input, or give the advice that
  is correct in every case. Such selection logic gets its own model-ledger row. Missed on
  vlang/v PR 31407: round 7 found the branch chosen from one instruction (a later `xorl %%eax`
  made it wrong); its fix chose from every modelled write, and round 8 confirmed five findings
  where `notl %[x]`, `cwtl`, `bswap`, `xchg` or `lods` changed the input, the advice compiled,
  the check accepted it, and GCC `-O2` returned the wrong value. Both rounds broke the existing
  Angle A rule "An empty result proves only what its producer can see".
- **A rerun reviews the PR, not the fix** (binds every pass since rev 147: hard rule 6). Every `/vreview` pass after a fix round fills the
  Angle K table, the Angle J mutation log and the variation table for the whole PR diff, not
  for the clauses the fix added. Keep the inventory in a file (one probe per vocabulary entry
  and shape, one mutant per added condition, each with its expected result) and re-run all of
  it every pass against base and head; add the fix's rows to it, never replace it with them.
  "Unchanged from last pass" is allowed only for a row whose code the fix did not touch, and
  names the run that produced it. A table with only the fix's rows is a GAP. Missed on
  vlang/v#31407 (adversarial round 6, 2026-11-08, 11 confirmed): three reruns listed one to
  three rows each, all about the newest clause ("this round only makes the check stay
  silent"). Rules for the neutral `call` forms, spelling gates, lists built from the source,
  and mutating every added condition all existed; none was re-run on clauses from earlier
  rounds, so `call .+5`, `call *%rcx`, a quoted `call "l%="`, `cwtd`, and the untested
  `pusha` and frame-adjacency clauses all passed.
- **The PR's own premise is a vocabulary entry.** The rule the diff exists to enforce is a
  prediction about the next stage like any other, so it gets an Angle K row that reads what
  that stage really does, even when the issue, the maintainer or an earlier round accepted it.
  For a clobber or constraint requirement, compile the program without the declaration and
  read what the compiler already assumes. Missed on vlang/v#31407 (adversarial round 6): the
  check rejected every flag-setting instruction without `cc`, but GCC's x86 backend adds a
  flags clobber to every asm statement, so the omission could never cause wrong code. The
  premise passed every earlier round, inline and adversarial, because the maintainer had
  accepted it.
- **A documented false positive is still a finding.** In a check that rejects input, a valid
  program the old build accepted and the new one refuses is a finding even when the docs say
  it is reported. Writing it down does not make the program invalid. Its disposition is a
  question to the user (keep the error, make it a warning, or narrow the rule), never "out of
  scope" or "documented". Missed on vlang/v#31407 (adversarial round 6): a register saved and
  restored with `mov` is unchanged at block exit, but the check reports the restoring write,
  and the docs sentence saying so was taken as the disposition.
- **Sweep the real corpus.** Run a new rejection over every real use in the tree
  (`git grep` the construct, one checker run per file) before reviewing it by hand.
- **The sibling may share the bug** (binds every pass since rev 147: hard rule 6). Sibling parity (Phase 0 step 7) reported
  "matches" for the const case because the alias path had the same defect
  before the PR. A parity match with a sibling that has never been through
  this angle is evidence of consistency, not of correctness: run the
  vocabulary list against the sibling too.
- **An exemption reaches every check its input passes, each judged by its own question (rev
  155).** When the diff stops reporting an input in one check (an instruction that cannot change
  its register is not a write), list every other check the same input goes through (the flags,
  a width, a label) and decide each one from the tool's reference, not from the first check's
  answer: a different fact may decide it. A shift by a count the CPU masks to zero leaves the
  flags alone; an add of zero, or an `or` of a register with itself, still sets them. Each
  input and check is a row of the acceptance-regression table, with a program run through both
  builds. A test row that adds a declaration only to quiet another check (a `cc` in the
  clobbers, a cast, a lock taken for the test) measures one check: give the same input a row
  without it too. `vprobe siblings` does not find this miss, as the two checks need different
  conditions, not the same call. Missed on vlang/v PR 31407 (maintainer review, 2026-12-01):
  a shift by zero or by 64 without `cc` was refused for setting the flags. Two commits taught
  the register check that such a shift changes nothing; every one of their test rows declared
  `cc`, and the one row without it used `orq` of a register with itself, which does set the
  flags, so nothing asked the flags question for a shift. The flags rule had refused it since
  2026-10-29, through every round.
- **An answer another tool or the processor gives is swept against that tool (rev 178).** When
  the change predicts what an assembler, a compiler or the processor makes of an input (the size
  of an operand, a mask, an encoding), a list of cases someone thought of is not the check.
  1. List every part of the input that can change the answer, and take the list from the tool's
     documentation and from the code's own tables: each prefix the parser strips, the suffix, the
     register, the size keyword, each way to write the number. Add each target the code serves,
     and a name the user chooses that equals a register or a keyword. A part the new code never
     reads is a row to run first.
  2. Cross all of them in one generated list, thousands of rows if need be.
  3. Let the tool encode the list in one run and read its answer back from the encoding
     (`objdump`), not from the source text. Where the processor decides, run the instruction.
  4. Run base and head over the list and compare both with the tool. A row that is right on base
     and wrong on head is a finding, however odd the spelling. Report the four counts: compared,
     refused by the tool, wrong on base, wrong on head.
  5. Read a few rows the comparison calls wrong before believing it: the script that decodes the
     tool's answer has bugs too.

  When the tool is missing on this machine, say so and look for one that has it. Missed on vlang/v
  branch `asm-intel-ptr-shift-width` (adversarial round 3, 2026-12-16): `/vreview` had run a sweep
  of 4,176 rows over registers, spellings, mnemonics and counts, with no prefix and no octal
  count, and judged it by its own idea of the width. `rex.w shr dword ptr [rdi], 32` is a 64-bit
  shift, which base accepted and head refused. A sweep of 8,852 rows judged by GNU as 2.46
  shows 205 rows that were right on base and wrong on head. The obvious fix, "`rex.w` means 64
  bits", is wrong too: a byte shift keeps its 8 bits, which only a run showed. That sweep held
  one target and no user's name, and so passed two more defects: `shr (dx), 32` with a 64-bit V
  variable named `dx`, and `rolb (rbx), 32` on i386, where `rbx` is a symbol. The blind pass of
  this rev found both.

- **A count of things the tool must keep apart is tried for every pair (rev 188).** A check that
  adds up what an input needs (registers, slots, descriptors) and refuses a total over the limit
  claims, for each two kinds of item it adds, that they never share one. List the kinds the code
  adds (each counter and each set it fills is one), write every pair, a kind with itself included,
  and build for each pair a block that is one over the limit and fits only if the two share.
  Give the two the same variable first, then two variables, then one constant, always of one
  width. Two variables alone settle nothing: they hold different values. Fill the smallest class
  the check knows, not the largest: with all 15 general registers in use GCC refuses a pair that
  it lets share among the four of `Q` (`output_sharing.txt`). Run each with every
  implementation of the tool and at every optimization level, `-O0` to `-O3`, `-Og`, `-Os` and
  `-Oz`: the check may refuse only what all of them refuse. A pair that shares in one build and
  that the code adds up is a false rejection. An allowance the code already has for one pair (a
  literal may equal a fixed input) is a reason to run the others, not a sign that they were
  considered. The rows go into the acceptance-regression table, one per pair.
  Missed on vlang/v PR 35178 (adversarial round 1, 2026-12-18, reported by 3 finders): the
  register check let a literal share with a fixed input and with an in-out output, and added the
  last two to each other. GCC and clang give four `"+Q"` outputs and the input `"a" (a)` of the
  first one's variable four registers from `-O1` up, so working code was refused
  (`output_sharing.txt`). A fixture had that pair with another variable as the input, which both
  compilers refuse, and so it looked settled.

- **A tool that says it behaves as another program models that program, also when it refuses
  nothing (rev 218).** A help text, comment, brief or commit that names a program as the model
  ("as GNU timeout does", "like make") makes it the reference for every behaviour the two share,
  not only the ones the sentence lists. Take from the reference's source and manual each thing it
  does with its input and its surroundings: each option; each signal it catches, passes on or
  resets; a stopped child; a setting inherited from its caller (an ignored SIGCHLD); a file it
  cannot start the plain way (no `#!` line, a missing interpreter); a copy of itself nested
  inside. Cross the options with those cases and run each cell on the reference, base and head.
  A cell where head differs from the reference and no decision of the user names it is a finding,
  also when base differs too. These cells are one class in the class ledger: two rounds of it is
  the design question, whether to copy the reference's structure instead of patching cells.
  Missed on `v timeout` branch `claude/zealous-gates-360e5e` (adversarial round 1, 2026-12-24, 5
  of 10 findings, 3 of 3 refuters each): with `--foreground` a signal sent to the tool was not
  passed on; a script without a `#!` line failed where GNU runs it; an outer limit did not wait
  for an inner command that ignored SIGTERM; a stopped command never got SIGCONT; an ignored
  SIGCHLD lost the exit code. The brief named GNU for exit codes and `--foreground` only, every
  pass compared head with base, and the angle was marked N/A as the diff refused nothing. One
  pass later the design question replaced the start with the tool's own fork and exec.

**A call added inside public functions is run through every reader of their bodies (rev 221).**
When the change adds a call, an attribute or a construct inside functions that programs already
use, the compiler backend is only one reader of those bodies. List the others from the tool: the
compile-time evaluator, the verifier, the ownership checker, each other backend, and the C
optimizer of every caller. For each, a program that base accepts and that reaches the changed
function goes through base and head: the Readers of bodies table, one row per reader. For the
optimizer, count the conditional jumps of each caller on the path of the secret, on base and on
head, at the optimization levels that ship, and compile an expression for a target without
conditional moves before a comment calls it branch-free. A condition on a C compiler's name is a
preprocessor test: list the compilers that define the macro.
The compile for a target without conditional moves needs no cross toolchain: copy the generated
C of the function into a file, beside a loop as the control that must show a jump, and run
`clang --target=i386-linux-gnu -march=i486 -O2 -ffreestanding -S` on it. A reader this host
lacks (the verifier's solver, another C compiler, another disassembler) is run on a host that
has it, over SSH or in a container, before its row says not run. Missed on vlang branch
`subtle-value-barrier` (adversarial rounds 1 to 6, eight confirmed). A barrier written in inline
assembly could not be evaluated at compile time in a release build. Its replacement, a call,
cost evaluation steps and one call level, gave the verifier a value it knows nothing about, and
tipped the ownership checker on programs that base builds. It also stopped the vectorizing of a
caller in another module, whose source branch then became a jump on a secret. A mask written
without the barrier became a jump on a target without conditional moves, and a guard on the MSVC
name dropped the barrier for a Clang that defines the MSVC macro.

**Artifact: acceptance-regression table.** One row per vocabulary entry, never
several entries in a row: `entry — where the old code accepts it (file:line) — valid
program exercising it — old build result — new build result — disposition (pass /
false positive / out of scope, with reason)`. A result cell not produced by running
the program this review is a GAP. State "no new or widened rejection in this diff"
explicitly when the angle does not apply; a diagnostic-adding diff with this
table marked N/A is itself a GAP.

---

## Phase 2 — Triage (inline, no sub-agents)

Dedup near-duplicates (same defect, same location → keep one).

For each remaining candidate:
- **CONFIRMED** — you can construct the triggering input/state/timing from the code
- **PLAUSIBLE** — realistic race, nil on error path, or boundary the code doesn't
  exclude; do not refute for being "speculative"
- **REFUTED** — factually impossible: quote the line that prevents it, or show the
  type/constant/invariant that makes it unreachable

Drop REFUTED. Keep **every** CONFIRMED and PLAUSIBLE candidate — do not cap
this list. A hard cap at triage silently discards real findings past the Nth,
throwing away work Phase 1's fresh-eyes pass and A–I angles just did
specifically to surface everything; a candidate dropped here for being
past a count limit fails exactly the same way as one "silently dropped for
being half-believed" (Phase 1's own dominant-cause-of-misses warning) — the
mechanism differs, the lost finding doesn't. Rank most-severe first.

If the **final report** needs to be shortened for readability (e.g. an
unusually large PR), truncate the *presentation* only — state the true total
count and how many were omitted from the list shown, never truncate
silently. Findings past the presented cutoff are still findings; note them,
don't discard them.

**PLAUSIBLE by default** for: concurrency races, nil/zero on reachable error paths,
off-by-one on boundaries the code doesn't explicitly exclude, protocol edge cases
the server is permitted (but unlikely) to exercise.

---

## Phase 3 — Optional sub-agent verification

Only if the effort level is `max` AND sub-agent session limits are not exhausted:
spawn one verification agent per CONFIRMED finding to independently confirm.
If agents hit session limits, skip Phase 3 and mark those findings "unverified —
verify manually before acting."

---

## Phase R — Reproduce a Codex (or human) miss, then close the gap

**STOP. Complete Phase R in full BEFORE applying any code fix.** The chosen
remediation must reproduce against the buggy code. If you fix the code
first, the reproduction step (step 4) cannot distinguish a working check
from a broken one. The order is: pick the remediation → reproduce on buggy
code → fix the code → confirm the check clears. Applying the fix first
collapses steps 4 and 5 into a single unverifiable check and defeats the
regression purpose entirely.

Run this whenever an external reviewer finds a bug this review missed. The point
is not just to fix the bug — it is to prove the *review* would now catch it, and
to leave a permanent regression behind. Treat every miss as a failing test for
the review.

1. **Record** the miss: the commit the reviewer reviewed, `file:line`, and the
   bug class (lenient-parse, error-scope, sibling-arm, flag-contract, …).
2. **Diagnose the flaw — present-but-not-run vs missing, with evidence, not
   a default.** This corpus's own history shows the answer is
   present-but-not-run most of the time — that is useful context, not
   license to assume it. Concluding present-but-not-run without naming the
   rule is exactly the kind of unevidenced claim Phase 2 would REFUTE if a
   code candidate made it this loosely. Produce three fields:
   - **Existing rule that should have caught it** — name it precisely: the
     angle letter + bullet name, the detector script, or the matrix row.
     If you cannot name one, the honest answer is "none" — that is the
     *missing* branch, not a softer version of present-but-not-run; do not
     round up to present-but-not-run just because it is usually the
     answer.
   - **Why it failed** — the actual mechanism, evidenced by what you did
     or didn't do THIS review: never run at all? run but eyeballed instead
     of executed to a real pass/fail? the rule/detector has a structural
     blind spot for this exact input shape (confirm this by Phase-R'ing
     the detector against the shape, don't assume it)? the rule's stated
     scope is narrower than this instance (quote the rule's wording next
     to the defect to show the gap)?
   - **New enforcement mechanism** — which Phase R step 3 remediation type
     closes THIS specific failure mode. "Run it next time" is not a
     mechanism; it is the prose reminder this whole phase exists to
     replace.
   If the answer to the first field is "none," the angle/bullet/matrix
   row/artifact is missing — go straight to adding one; this is a
   different outcome from present-but-not-run, not a fallback phrasing of
   it.
3. **Pick the remediation that actually fits the defect — a detector is the
   default, not the only option.** Forcing every miss into "write a grep
   script" produces high-false-positive detectors nobody trusts, or worse,
   no detector at all because the defect genuinely can't be expressed that
   way. Choose from:
   - **Detector** (default) — a grep or small script that exits non-zero on
     the defect (see `detect_lenient_parse.v`). Use when the defect has a
     stable syntactic signature a script can find without dataflow
     analysis.
   - **Conformance matrix row** — when the miss is an absent MUST from a
     spec Angle E already tracks (H2/QUIC). Add a GAP row citing the buggy
     commit as evidence, close it (fix + test), flip to CONFORMS.
   - **Regression test** — when the defect needs runtime or dataflow
     evidence a static grep can't see (a leak, a race, a wrong value only
     visible at runtime). The test itself is the check: it must fail
     against the buggy code and pass after the fix, same discipline as a
     detector, just executed by `v test` instead of a shell script.
   - **Required artifact/table** — when the miss reveals an existing
     REQUIRED artifact's schema is missing the column or row-type that
     would have surfaced this exact finding (the sibling parity table
     gaining a "sibling caller guards" column after a caller-guard miss is
     the precedent). The fix changes the review PROCESS artifact, not the
     code under review.
   - **Checklist rule** — when the defect needs semantic judgment no
     script can make (does this design choice match the file's own
     precedent?). A new, concrete prose bullet in the relevant angle, with
     the historical miss written in as its worked example — most of Angle
     F's existing bullets are exactly this shape.
   - **Documented detector limitation** — when an existing detector
     genuinely CANNOT be extended to this shape, confirmed rather than
     assumed (re-aliasing before a free, 2+ levels of struct nesting, a
     re-aliased local — patterns with no syntactic signature to grep for).
     State the limitation explicitly in the detector's own output/comment
     and in the corpus row, so a future reviewer knows not to trust it for
     that shape instead of re-discovering the gap by hand.
   Detector, matrix row, and regression test are mechanical — they are the
   ones that survive "I forgot to think about it," and are still the right
   default whenever the defect has a checkable signature. Reach for
   checklist rule or documented limitation only when it genuinely doesn't;
   using either to skip the work of a real mechanical check is exactly the
   prose-reminder failure this step exists to prevent, not a loophole
   around it.
4. **Reproduce against the reviewed commit (the diagnostic test) — adapt to
   the chosen remediation:**
   - *Detector / regression test:* run it against the code *as the
     reviewer saw it* — `bash "${CLAUDE_PLUGIN_ROOT}"/skills/code-review/<detector>.sh
     <file> <reviewed-commit>`, or the test against a checkout/stash of
     that commit. It MUST surface the finding (non-zero / failing test).
     If it does not, the fix is insufficient — iterate on step 3. For a
     regression test, also run it against the most plausible WRONG fix (the
     old key, the looser predicate, the other branch), not only against the
     code with the fix removed; see Angle J.
   - *Conformance matrix row:* confirm the row, filed as GAP, correctly
     cites the buggy commit/`file:line` as the evidence the requirement
     went unmet.
   - *Required artifact/table:* confirm the OLD schema, applied to the PR
     that introduced this miss, would not have surfaced the finding —
     name the specific column/row-type that was missing.
   - *Checklist rule / documented limitation:* confirm the commit this
     rule or limitation is written about is cited as the worked example,
     with enough concrete detail that a future reviewer applying it by
     hand would actually catch the same class again.
5. **Confirm the fix clears it — adapt to the chosen remediation:**
   - *Detector / regression test:* run it against the working tree; it
     must pass. (A green detector with the bug still present means the
     detector, not the code, is wrong — e.g. an upstream-only guard the
     local check can't see; fix at the parse/use site so the invariant
     holds locally.)
   - *Conformance matrix row:* flip GAP → CONFORMS, citing the fix commit.
   - *Required artifact/table:* confirm the NEW schema, applied to this
     same diff, surfaces the finding that the old schema missed.
6. **Log it** in `${CLAUDE_PLUGIN_ROOT}/reference/code-review-misses.md` with the reproduction command (or
   matrix row / artifact-schema change / rule citation) AND step 2's three
   fields verbatim (existing rule / why it failed / new enforcement
   mechanism), so the corpus of past misses becomes a standing regression
   set to replay — and so a later reader can audit whether "present-but-
   not-run" was actually evidenced for this row or just assumed.
   The row goes in both corpus copies (`code-review-misses.md` and
   `code-review-misses-data.js`), four columns: Class | Angle | What was missed
   (with "Existing rule" and "Why it failed") | Detector / check (the "New:"
   enforcement). A new rule is a rev: page subtitle, changelog entry, angle card
   and panel, in the same commit. Recipe: `${CLAUDE_PLUGIN_ROOT}/CONTRIBUTING.md`;
   check with `v "${CLAUDE_PLUGIN_ROOT}"/hooks/check_reference.vsh <checkout> <rev>`.
7. **A draft rule that a blind rerun does not apply is not kept (rev 130).** When a blind
   `/vreview` of the state that missed a defect, run with a draft rule or detector in place, still
   does not find it, do not add more rule text: drop the draft, log the row with "None new", and
   put the hard rule 3 design question to the user (a change that removes the class). A finding
   of an adversarial round is the exception: hard rule 3 says what is done with it (rev 164).
   Missed on
   vlang/v#31407 (adversarial round 139, 2026-11-22): a draft advice ledger was retested blind
   twice, the second time with a detector that listed every fixture printing each fix text, and
   neither review applied the advice to a fixture; removing the advice from the diagnostic ended
   the class.

---

## Output format

```
### Findings

**[CONFIRMED|PLAUSIBLE]** `path/to/file.v:line` — One-sentence summary
> Scenario: concrete inputs/state → wrong output or hang

(repeat for each finding, ranked most-severe first)

### Artifacts

Diff scope: <files changed>
Review mode: <Lite/Standard/High-risk/Regression — files/domains that justify it>
Full-file read: <yes/no — which files>
Angles run: A B C D E F G H I J K [+ Phase 3 if applicable]

Per-file contracts:
<file> — <one-paragraph contract>
(repeat per file read in full — Phase 0 step 4)

Repeat-offender list:
<function — file:line — prior commits — pass/fail> (or "none")

New type/function contract list:
<type/function — file:line — one-paragraph contract> (or "none")

Sibling parity table (columns: new path | sibling | sibling caller guards | matched behavior | intentional divergence | unresolved divergence):
<one row per new type/function/branch checked> (or "no new code requiring a sibling check")

Detector run log:
<command run — output/exit summary> (or "not run — <reason>")

Matrix rows checked:
<row — file:line/commit — status> (or "N/A — no H2/QUIC changes")

Concurrency matrices (Angle F):
Matrix 1 (shared field — readers — writers — lock): <rows> (or "none")
Matrix 2 (wait predicate — all mutators — wake/broadcast path): <rows> (or "none")
Matrix 3 (action sized under lock — committed under same protection?): <rows> (or "none")
Matrix 3 read rows (rev 107): <read of shared state — what may change it before the action — what the action then does> (or "none")
Matrix 3 parties (rev 108): <per read row, the writers of that object found by grep (command and hits), the program's own first; the pause run for each identity-taken-once and look-then-act row> (or "none")
Race detector run (Angle F, rev 95): <command — where it ran — exit code — races reported> (or "N/A — no concurrent code in this diff", or "not run — reason")
Re-entry table (Angle F, rev 192): <each entry point the diff adds or changes that the system
  can run in the middle of other code (a signal handler, an atfork handler, a thread-exit
  destructor, a callback) — every wait and lock reachable from it through its callees, with the
  command that listed them — the guard that keeps a re-entered call from waiting there — the real
  re-entering party run with that guard removed — the test that failed, or SURVIVED, or
  "simulated" (= open finding)> (or "the diff adds no such entry point")

Negative evidence / skipped areas:
<what was excluded and why> (or "none — full scope covered")

Absence-search checklist:
<requirement/check/path — present (file:line) or GAP — fixed/logged> (or "none applicable to this diff")

Rows by hand (Angles I, J and K, rev 188). All seven lines are required. Each starts with its
list; "none" says what was searched. SURVIVED, GAP and "false" are findings:
1. sentences: <each sentence that says a kind of item is or is not treated some way: n. Per pair
   that covers one input: both sentences quoted — that input — its run — which one is false for it>
2. "another tool does not": <every sentence of the diff that says so, one row each, quoted; a row
   for one sentence does not cover the next one — the control that shows the effect — levels run —
   a small and a large value, both sides of one width — result>
3. pairs of properties: <each `if`/`else if` chain and nested `if` that reads them, its conditions
   copied here — the properties — every pair that can hold at once — the test line that sends it, or
   GAP — per chain, each later condition planted ahead of the one before it; per nested `if`, open
   to one case — the test that failed, or SURVIVED>
4. defaults: <each value filled in for a missing part — the neighbour planted — the test that
   failed, or SURVIVED>
5. several names: <every function called in a condition the diff adds or changes, its body read: the
   spellings it accepts; per one that takes several: the test line that sends another name through
   this call, or GAP — one name planted at the call: the test that failed, or SURVIVED>
6. index beside a filtered list: <each position used for a lookup — the kept list's length planted —
   the test that failed, or SURVIVED>
7. pairs counted: <the kinds the check adds up — every pair, a kind with itself included — same
   variable, two variables, one constant: shared in any build? — still added up (= finding)>. The
   same-variable build is run for every pair that can be written so, in the smallest class. No
   reason replaces it, "that kind is not counted" included: a pair without it is a GAP

Build-only branches (Angle J, rev 192): <the output of
  `git diff <base> -- '*.h' '*.c' | grep -nE '^\+\s*#\s*(if|ifdef|ifndef|elif|else|define)'`
  pasted whole — per line: the builds that compile it — the change planted there — the test that
  failed, or SURVIVED (= finding)> (or "the command printed nothing"). Not a digest, not a sample.

Memory modes (Angle J, rev 193): <for a diff that wipes, releases or reuses memory: one row per
  new test file x each memory mode (V: default, `-gc none`, `-autofree`, `-ownership`, `-prealloc`)
  — the command — pass, fail (with the cause: code or test) or skipped (with the reason in the
  test) — the positive control's result in that mode — the number of runs and of failures, each
  failure read for a leftover the block held when allocated (rev 196)>, one row per secret pattern
  — the form of the value it matches (raw, clamped, reduced, swapped) — the planted heap copy that
  makes its bit fail (rev 196)>, one row per pattern registered after the call — the planted
  release without a wipe that fails it (rev 196)> and one row per `free` x handle (original
  after a copy is freed, copy after the original is freed, both freed, an `-autofree` scoped copy)
  — what the other handle did — the doc sentence that states it, or a finding> (or "N/A — the diff
  changes no memory lifetime").

Exits and secrets (Angle G, rev 213): <for a diff that holds or wipes a secret: one row per exit of
  each function that holds one (`file:line`) x each memory mode — the secrets created before it —
  what wipes each there — the input that forces the exit and the patterns searched, or why no
  input can — found or not> (or "N/A — the diff holds no secret").

Lines for one mode (Angle J, rev 213): <the output of both searches (mode conditions, comments that
  name a mode) — per line: the change planted there — the test that fails in a default run, or the
  CI job that runs the mode, or GAP> (or "the searches printed nothing").

Copies per mode (Angle J, rev 219): <for each statement the diff adds, changes, splits or joins that
  takes a slice or assigns an array or a string: one row per value x memory mode — view or copy in
  the generated C on base — on head — what frees the copy — the reason for a difference, or a
  finding> (or "N/A — no such statement").

Generated-code tests (Angle J, rev 221): <for each test that reads generated C or a listing by
  patterns: the property in one sentence — one row per plant (left, right, line before, line
  after, another form, earlier return, inside the argument) — the test that fails, or GAP; for
  each saved-text comparison, the reach: one row per function that feeds or calls a compared one,
  per build a compile-time condition names, per attribute, per flag of the test — the plant and
  the test that fails, or the sentence of the docs that states the limit> (or "N/A — no test
  reads generated code").

Test sentences (Angle I, rev 221): <one row per sentence that says what a test checks, in a
  README, a source comment, the commit message or a test comment: the sentence — the test — kept
  in the test's comment, made a pointer, or matched both ways with the run> (or "none").

Readers of bodies (Angle K, rev 221): <for each public function that gained a call, an attribute
  or a construct, one row per reader (compile-time evaluator, verifier, ownership checker, other
  backends, the C optimizer of each caller): the program — base — head; for the optimizer the
  conditional jumps of each caller on base and on head> (or "N/A — no public function gained
  one").

Secret slices (Angle G, rev 203): <for a diff that wipes a secret, or whose docs say one is wiped:
  the types and fixed arrays the secret passes through; the non-test files read whole; one row per
  slice of such a fixed array and one per method of each type — file:line, function — the secret
  it can hold for any caller — the generated C there — who wipes the copy, "no slice", or a
  finding at that line> (or "N/A — no secret is wiped").

Chosen values (Angle J, rev 185):
<file:line — the expression that picks one entry — each list it is drawn from, before any filter —
that list's first entry planted as the result, and where the result is passed on — the test that
fails, or SURVIVED (= finding)> (or "no changed line picks one entry out of several")

Inputs tried (rev 205), one row each, with the command that ran it; lines listed, rows:
doc sentences <n>, <n>; list places <n>, <n>; states <n>, <n>:
<E: earlier version — its valid first message — error the specification names — error got>
<E: two checks with different errors — the input that fails both — error asked for —
error got>
<G16: the property — what the code compares — the input that only looks like it — result>
<I: the sentence about an input — the input — reaches the line? ; the promise —
field or form — smallest, largest, one beyond each — result per cell>
<J: the check — state 1: test, state 2: test or GAP ; the value stored — test with a second one>
<J: the list — the test whose result needs the second entry, or GAP — first-entry mutant>
(per kind "none — why" where the diff has none)
Loops in parts (Angle J, rev 216): <for each loop over partial reads or writes that holds a
changed line or calls a changed function, even when no line of the loop changed: each of the
four hand mutants (offset not advanced, deadline restarted, timed path for an untimed call, bound
removed) — the test that fails, or SURVIVED (= finding)> (or "the diff reaches no such loop").
New results (Angle C, rev 216): <each result a changed call can now return that it did not
before — every branch of its callers that handles it — each limit of that branch (for a
descriptor: one numbered at or past FD_SETSIZE, made with dup2 or by opening that many files
first) — base and head output> (or "no call returns anything new").
Pinned numbers (Angle J, rev 210):
<file:line — the constant, enum member or wire number — the specification's number, with the
section and its words — the test line that writes that literal — the planted change of the
value — the test that fails, or SURVIVED (= finding)> (or "the diff adds no such value").
Planted by hand where `vprobe mutate` does not change the kind of value.

Order claims (Angle J, rev 210):
<the claim, quoted — the whole input holding every fault the claim crosses — the planted
order — the test that fails and the words of its failure message; a fixture cut short or a
failure for another reason is SURVIVED (= finding)> (or "no order claim in the brief, message,
comments or test names")

Order pairs (Angle D, rev 210):
<the pair of checks, across functions too — the input holding both triggers — the code or alert
on base and on head — listed in the commit message: yes, or NO (= finding)> (or "no check moves")

Error exits (Angle J, rev 210):
<the search and its count — per exit: file:line — the test line that reads its code — the planted
other code — the test that fails, or SURVIVED (= finding)> (or "the diff adds no error exit")

Value classes (Angle J, rev 210):
<file:line of the guard — the field — rows at its first, a middle and its last value — the mutant
that narrows the guard to the sample — the test that fails, or SURVIVED (= finding)> (or "no
changed guard on a field")

Lookups by id (Angle J, rev 210):
<file:line of the lookup — the two ids, one the start of the other — the test line that runs the
pair — the mutant that makes the equality a prefix or contains test — the test that fails, or
SURVIVED (= finding); "correct by reading" is not a cell> (or "no lookup by id")

Equivalent mutants (Angle J, rev 210):
<the mutant — the input that should tell it from the original — the output and exit of the
original and of the mutant — DIFFERS (= not equivalent, a finding) or SAME on every input tried,
with the inputs> (or "no survivor filed as equivalent"); "equivalent by reading" is not a cell

Check order swaps (Angle J, rev 217):
<file:line of the function — the two checks, in order — the swap planted — the test that fails
and
the words of its message, or SURVIVED (= finding); a pair not reached is listed as not reached>
(or "no changed function has two such checks")

Plain-error exits (Angle J, rev 217):
<file:line of the exit — the specific code planted on that exit — the test that fails on the
code,
or SURVIVED (= finding); a mutant killed on another exit is not this row> (or "no such exit")

Search bounds (Angle J, rev 217):
<file:line of the search — the list positions the tests use for the target — per bound 1, 2, 4,
8:
the prefix-bounded mutant and the test that fails, or SURVIVED (= finding)> (or "no search over a
list")

Helper stage rows (Angle J, rev 217):
<the test helper — what it returns when stage one fails — the plant that fails stage one in each
row — the test that fails, or SURVIVED (= finding)> (or "no multi-stage test helper")

Walks (Angle J, rev 212), one row per loop and node kind, never one row for the whole walk:
<file:line of the loop — node kind between its start and an item — the named item behind it in
the fixture, or GAP — the plant: this loop does not go below this kind, all else unchanged — the
test that failed, or SURVIVED (= finding)>. "No descent at all" is not one of these rows: it fails
for every kind at once. (or "the diff changes no tree walk")

Test discrimination table (Angle J):
<condition — mode/configuration reaching it — passing-side test — rejecting-side test or GAP (observables considered) — plausible-wrong mutation — result — fixture lines that failed — passes on base?> (or "no new conditions")
Ways out / Kinds / Panics (rev 172):
<scope, temporary or branch — way out or kind — test, or GAP (a probe is GAP) — finding?>
<Kinds (rev 181) — sent by a test: kind, test line — sent by a probe only: kinds (= finding) —
wrong-type mutant for one of those: edit, result of the test in the tree>
(or "no scope end acted on, no typed temporary, no made-up value and no panic added")

Class ledger (hard rule 3, rev 107):
<round — class — confirmed count — design question asked?> (or "first round")

Shared-place table (Angle G12, rev 107):
<place kind — object kind — head behavior — base behavior> (or "the diff acts on no folder other accounts may write")

Probe runs (hard rule 4, rev 107):
<probe (matrix / race / mutate) — command — exit code — flagged rows as printed — per row: finding / change the PR states / disclosed limit; rows not run and why> (or "N/A — the diff has nothing a command can run")

Probe inputs added this round (hard rule 4, rev 110):
<spec — rows added for this round's new sentences, decisions and pairs of them — each setting's own path as a `named` row — setting relations and process states run> (or "none — reason")

Sibling sites (Phase 0 step 7, rev 110):
<`vprobe siblings` command and markers — each "NOT in" row: not needed there (why, file:line) / finding; per function that takes a flag: exit path — where the flag is honoured> (or "N/A — the diff adds no check at a site of a shared situation")

Written doubts (hard rule 5, rev 113, rev 137):
<the sentence, whose it is (this session, an earlier pass, a reviewing agent) — the command run for it and its result on base and head, or the question asked> (or "none written"); then <the notes and artifact files of earlier passes that were read> (or "first pass on the branch")

Model ledger (Angle K):
<function — rounds with confirmed findings — clauses added/removed — allow-list question asked?> (or "no model of another tool in this diff")

Reference-grammar trace (Angle K, rev 101):
<reference function and full line range; branch — reference file:line — what ends the item — model file:line — adjacency probe result — nesting probe result; then the caller's line range and one leftover row per token class, rev 104> (or "no model of another tool's grammar in this diff")

Token readers (Angle A, rev 174):
<tokens the lexer adds — file:line in the lexer — after which tokens; then per changed line that
counts, compares, looks ahead or carries a pending value: program — base — head — reference build
— finding?; then per test row written for one token or member: what the code met there> (or "no
changed line reads tokens")

Comment ledger (Angle I, rev 101):
<file:line — claim — program and consumers run — result>
<comment sentences in the diff: n; rows: n; each row quotes its sentence (rev 181)>
<file:line — cited section — "the words copied from it" — who acts, on what, what decides, each
found in those words or NOT THERE (= finding)>, one section per row; sections named in the diff:
<n>, rows: <n> (rev 185)
<per RFC the commit names: the `--rfc` run on each changed file, each FLAG line and each quote
not checked, with what was done about it (rev 210), and each `not checked:` line with the check
by hand or the reason it needs none (rev 210); the same for the `--prose` run on the commit
message and PR body; and each citation the runs did not list, added by hand (rev 210)>
<per sentence that says all, every, each or never: the members read and the one that differs
(rev 210)>
(or "the diff adds or edits no comment")
<commit message and PR body — each sentence about cause, coverage or a count, quoted — the
command and what it listed; a cause: the differences between the readers and the captured state
each was run on; sentences: n, rows: n (rev 197)>

Status classification (Angle I, rev 194):
<header read and families; per code of those families: in the list / out with reason; per code
in the list: each producer (own check, peer's report, lower layer, fallback backend) — input
run — code given on each backend; per route that can meet the status (handshake, each read and
write, each transport, rev 195): what it keeps of the status, the run and the attempts counted;
per verdict a sentence names: the peers' sources read (alert tables, the specification's rule),
each alert listed, the status it arrives as; per comment about the class: one row per producer;
per "X ignores Y" sentence: readers of Y in the whole module — reached from the mode's entry?> (or
"the diff sorts no status values into a meaning and says no option is ignored")
<per sentence about what happens (README, doc, test comment, rev 201): axes (routes, moments,
inputs, each from the code or the registry) — cells: test row, run, or narrowed; per test comment
naming its coverage: rows without a sentence, named items without a row; per path that meets a
classified error: what it does with it, before any byte and after part of the response; per
added branch: the input that reaches it, or "unreachable" with the source read; per path the fix
went into: the revert planted and the test that killed it>
(or "the diff states no behaviour over routes, moments or inputs")

Default-build controls (Angle J, rev 194):
<per implementation of the checked code (default, optional): test that accepts a good input —
test that rejects a bad one — gate, if any; per check written in C: reject-all, accept-all and
wrong-item versions — tests run — killed or SURVIVED> (or "the diff's tests guard no check with
more than one implementation and no check in C")

Acceptance-regression table (Angle K):
<vocabulary entry — where the old code accepts it (file:line) — valid program — old build result — new build result — disposition> (or "no new or widened rejection in this diff"). On a rerun: the whole PR's inventory, re-run this pass from its file (rev 100), named with its path and row count

Reference program cells (Angle K, rev 218), when a text names a program as the model:
<option x case (signal, stopped child, inherited setting, file without `#!`, nested copy) —
reference result — base — head — decision of the user that names it, or finding>
(or "no text names a program the code behaves as")

Ending steps (Angle F, rev 218), for a tool that watches a child and acts on events:
<event — step it came at (before the last alive look, before the collection, before the release,
after) — how the window was held — what it reached — what the doc says>
(or "the diff acts on no event while a child ends")

Shapes table (Phase 0 step 7, rev 204), per behaviour the diff gives one shape of an input:
<behaviour — element kind — position — reference result — base — head — cause — finding?>
(or "the diff gives no behaviour to one shape of an input")

Lookup contexts (Angles A and J, rev 202):
<per call the diff adds or changes with a module, file or scope argument: who wrote each name in
the string it resolves, types and constants listed apart — the run with both places declaring
it, smaller and larger — the dotless name, plain and generic — the argument swapped for the
ambient one: test that failed and the command CI runs it with, or SURVIVED>
(or "the diff adds no lookup that takes a context")
<per helper the diff moves code into: each old caller — the empty return planted at its call —
the test that failed under a CI command, or SURVIVED>

Base-vs-head variation table (Angle J):
<rule — shape — base result — head result — same / program justifying the change / finding> (or "N/A — reason")

Operand table (Angle J, rev 164, rev 182, rev 186):
<for a change to the type, width, sign or rounding a backend computes with: generator and its path
— axes crossed (types, positions, uses, the other side's types, -1 and range ends, named constants
and every operator over constants; one line per axis of rev 186 with its spellings and row count)
— uses per operand kind the change names (`==` with its own kind, `match`, `<`, arithmetic, cast,
argument, field), each cell a run or "not run" (rev 186)
— programs of the tree whose output differs — rows run on
base, head and the reference — rows where base is right and head is not, each a finding — axes
left out and why> (or "N/A — the diff changes no computed type, width, sign or rounding")

Integration build (Phase 0 step 1, rev 161):
<PR base (`gh pr view` output) — fetched tip — build command on HEAD merged into it — exit; conflict or failure = finding>

Required checks (Angle J, rev 134):
<check — where the guide or CI requires it (file:line) — command and system — summary line — per failing file: test, assert and message on base and on head, same / finding; not run: reason and the user's answer> (or "none required — the guide and CI files read")
```

Every artifact above is required output, not optional detail — an item left
blank instead of explicitly marked "none"/"N/A"/"not run" is indistinguishable
from a step that silently never happened, which is the exact failure mode
this block exists to close (see Phase M). The Phase 0 fields (per-file
contracts, repeat-offender list, new type/function contract list, sibling
parity table, negative evidence) should already exist verbatim from the
Phase 0 checklist — copy them forward rather than re-deriving them from
memory here.

If `--fix` was passed: apply CONFIRMED fixes after the finding list.

If `--comment` was passed, the findings go to the PR given, or to the branch's own PR (Phase 0
step 1), through the posting command, never through a `gh api` call of your own (rev 190). With no
PR there is nothing to post: say so.

1. Write the findings to `<git-dir>/vreview_findings_<N>.json`, where `<git-dir>` is
   `git rev-parse --absolute-git-dir`: `{"repo": "<owner>/<name>", "number": <N>, "head": "<the
   40-character head commit reviewed>", "findings": [{"verdict": "CONFIRMED" or "PLAUSIBLE",
   "path": "<file as GitHub names it>", "line": <line in the head, 0 for none>, "summary": "<the
   one sentence>", "scenario": "<the scenario>"}]}`, one entry per finding of the list above, with
   the same text.
2. Run
   `v run "${CLAUDE_PLUGIN_ROOT}/tools/pr_comments.vsh" --findings <that file> <owner>/<name>#<N>`
   and show the user what it prints: the review it would post, nothing sent yet. Confirmed
   findings on lines GitHub shows become comments there; plausible ones, and the others, are
   listed in its summary, with the detectors' counts. With no new comment for a line nothing can
   be posted, and the command says so: tell the user the findings stay here.
3. Post only on the user's yes in chat for that review: the same command with `--post`. It
   refuses a file for another head commit, so a PR that moved after the review gets a new review,
   not old findings on new code.

---

## Phase M — record the review marker (REQUIRED, last step)

The `require_code_review` PreToolUse hook (`${CLAUDE_PLUGIN_ROOT}/hooks/require_code_review.v`,
built to `bin/require_code_review.exe` at session start and wired by the plugin's `hooks/hooks.json`)
**blocks `git commit`/`git push` until the
current working-tree diff has been reviewed.** It checks a fingerprint the review
must write. If you skip this step, every commit stays blocked.

After the review completes (findings reported AND any `--fix` edits applied), have the gate
record the fingerprint itself (rev 151), naming the checkout that was reviewed:

```
"${CLAUDE_PLUGIN_ROOT}/bin/require_code_review.exe" --mark <checkout>
```

It prints the checkout it marked and the fingerprint: read the path, since a marker in another
checkout than the one the commit lands in blocks the commit. It exits 1 and writes nothing when
the folder is in no git checkout or the diff cannot be read. It runs the same from PowerShell and
from a shell, and needs no bash. Where the binary is missing (no V on the machine, or its build
failed), Claude Code runs the command unchecked, so commits are not gated either. The pipeline
below writes the same marker, except where git is set to `color.ui=always`: there it hashes a
coloured diff, which the gate refuses.

```
git diff HEAD | sha256sum | cut -d' ' -f1 > "$(git rev-parse --absolute-git-dir)/.last_code_review"
```

`tests/require_code_review/run.vsh` holds the two to the same bytes for a diff with CR LF lines,
with no line break at its end, with bytes that are no UTF-8, with a binary file and with a file of
half a megabyte. In the pipeline use `--absolute-git-dir`, not `"$(git rev-parse --show-toplevel)/.git"` — in a
git worktree, `.git` is a FILE (a gitdir pointer), not a directory, so that path
is unwritable and every marker write silently fails there (caught 2026-07-04).
`--absolute-git-dir` resolves correctly in both a normal checkout and a worktree.

Rules:
- Write the marker only after the diff is in its final reviewed state. If you
  applied fixes during the review, those are part of the diff being blessed — run
  the command after the last edit.
- Do **not** write the marker as a shortcut to get past the gate without actually
  reviewing. The marker means "I ran the full A–I review on this exact diff."
  Phase R (a single targeted remediation for one Codex finding) is **not** a review
  and must not be used to satisfy the gate — run the whole thing.
- The marker means the Output format's Artifacts block was actually filled in
  for this diff, not just the findings list. An Artifacts block with items
  silently left blank (instead of explicitly marked "none"/"N/A"/"not run") is
  not a completed review — fill it in before writing the marker.
- If you change the code after writing the marker, the fingerprint goes stale and
  the gate re-blocks (by design) — re-review and re-write.
