# Changing review-tools

Every change to a skill's rules is a **rev**. A rev is one commit that holds the rule, its entry
on the reference page, and its corpus rows in both copies. The commit gate
(`hooks/require_code_review.v`) blocks a commit or push in this repo that leaves any of them
out, including one made with `cd ~/repo/review-tools && git commit` or `git -C` from another
checkout. Run the same check by hand first:

```sh
v hooks/check_reference.vsh . <rev>
```

It prints one line per problem and exits 1, or prints nothing and exits 0.

A script in this repository is a V script (`.vsh`), a probe script too, whatever language the
scratch script it comes from was in: [AGENTS.md](AGENTS.md).

## 1. Pick the rev number

Take the next number after the page subtitle (`Generated DATE, rev N` in
`reference/code-review-reference.html`) on `origin/main`; fetch first. Several machines and
sessions add revs: when another PR takes the number first, rebase and renumber the page, the rule
text and the title. The check fails on the rebased branch until you have.

A change that alters no rule takes no number: docs, tools, tests, wording, and corpus rows that
name no new rule (those still go in both copies, section 4). When it touches `skills/` or
`detectors/`, the gate still wants the page changed: add a changelog line marked `no rule change`.
Taking a rule back is a rule change and takes the next number; the page's rev never goes down.
The check only prints a notice when a `SKILL.md` changed and the rev did not, so a new rule
without its rev is for the reviewer to see.

## 2. The rule: `skills/<skill>/SKILL.md`

Put each bullet under the angle the corpus row will name, not at the end of the file. Name the
miss that motivated it (PR or branch, round, date).

Never write a `$` followed by a digit in a `SKILL.md`: Claude Code replaces `$4` with the
fourth word of the skill's arguments when it loads, so `ret $4` reached the reader as `ret rev`
(rev 105). Say it in words (`a ret with a byte count`). `$ARGUMENTS` is meant and is fine. The
check script flags the pattern.

A line you add to `skills/<name>/SKILL.md` has at most 100 characters; the check script flags a
longer one among the lines git tracks. Lines already longer are left as they are (rev 164).

### Claims about V or another tool

A rev whose "Missed on" text or corpus rows state values or types (what an expression gives on a
backend, which type the checker makes) commits its probes in `reference/probes/rev<N>/`: the
programs, the output of each build or machine they ran on, a `claims.md` table of each claim,
where it stands and the output line behind it, and a `not_claims.txt` for the code spans and numbers
that state no value (the token, a tab, the reason). A script among the programs is a `.vsh`;
`.sh`, `.ps1`, `.bat` and `.py` files fail the PR check ([AGENTS.md](AGENTS.md)). Then run

```sh
v hooks/check_claims.vsh . <base> reference/probes/rev<N>
```

with `<base>` the commit the branch starts from. It lists each code span with a digit, a call or
an operator, and each number of three or more digits, that the change adds to the skills, the
corpus table or the page and that no file directly in the outputs folder holds, matched as text.
How it reads a skill, and what it does not count, are in the header of `hooks/check_claims.vsh`,
each item with the test that shows it; that list holds some of the differences from
GitHub's reading that reviews found, and others exist. It does not see a claim written without code or digits,
and it does not check that an output came from the right build: the claims table and the review
do. A rev that states no values or types needs neither.

## 3. The page: `reference/code-review-reference.html`

All four parts, every rev:

1. **Subtitle:** `Generated YYYY-MM-DD, rev N`.
2. **Changelog:** a `<div class="changelog-body"><strong>rev N</strong> (DATE) &mdash; ...</div>`
   inserted *before* the previous rev's entry: what was missed, why, and the new rules.
3. **Angle card:** for each new bullet, a
   `<div class="check-item"><span class="check-bullet">&bull;</span>... (rev N)</div>`
   appended inside that angle's `angle-checks` div. It must end with `(rev N)`.
4. **Angle panel:** for each new bullet, an entry in that angle's `checks:` array in `angleData`,
   `'<strong>Title (rev N).</strong> Body.'`. Single-quoted JS strings: write `'` as `&rsquo;`
   and `"` as `&ldquo;`/`&rdquo;` or `&quot;`. Every entry ends with a comma, the last one too, so
   that two branches that each append one still join into a valid list.

A rule about the process rather than an angle (Phase R, logging, the gate) gets an `<li>` in
the Phase R panel ending `(rev N)` in place of 3 and 4.

A new required artifact also gets a `recipe-step` div next to the related ones (for example
"Mutation log (rev 94)", "Model ledger (rev 97)").

## 4. The corpus: both copies, same rows

`reference/code-review-misses.md`: the current table has **four columns**.

```text
| Class | Angle | What was missed | Detector / check |
```

- **Class:** a short name for the kind of miss.
- **Angle:** the angle letter (`J`), `Phase R` or `Hard rule N`.
- **What was missed:** the source (PR, round, date, confirmed count), the shapes it missed,
  `Existing rule: ...` and `Why it failed: ...`.
- **Detector / check:** the new enforcement: `New: the Angle J bullet "..."`, a detector, a
  matrix row, or `None new: disclosed limits.` Never put `New:` text in the third column.

Escape a pipe inside a cell, code included, as `\|` (`x \|\| y`), or it splits the cell.

`reference/code-review-misses-data.js`: one entry in `MISS_ROWS` per Markdown row, appended
before the closing `];`, as a JSON string (`json.dumps(..., ensure_ascii=False)`) followed by a
comma, the last entry too, of:

```html
<tr>
      <td><span class="class-label">CLASS</span></td>
      <td><span class="angle-ref">ANGLE</span></td>
      <td>WHAT WAS MISSED</td>
      <td>DETECTOR / CHECK</td>
    </tr>
```

Convert Markdown to HTML in the cells: `&` `<` `>` as entities first, then `` `x` `` as
`<code>x</code>`. The file is one line per row with literal `\n` escapes inside each string.

## 5. Branch, commit and PR

Every change goes through a PR; nothing is committed or pushed to `main`. Work in a worktree of
its own. The main checkout stays on `main`, clean, and is only pulled: Claude Code loads the plugin
from it live, so a branch checked out there changes the rules of every session on the machine.

```sh
git fetch origin
git worktree add -b <branch> ../<folder> origin/main
```

One commit: `vreview: rev N - <short summary>`. The gate reads the rev from that subject. If it
blocks, its message lists each missing part. Then push with `git push origin HEAD` and no `-u`: the
branch keeps `origin/main` as its upstream, which the corpus comparison of the gate needs.

The title of a rev's PR is the commit subject (`vreview: rev N - ...`); other PRs have a title of
their own. `.github/workflows/check.yml` runs on every PR: the rev against `main`
(`hooks/check_pr_rev.vsh`), the scripts' language (`hooks/check_scripts.vsh`),
`hooks/check_reference.vsh`, the test cases of the rev, script, reference and claims checks
(`tests/check_pr_rev`, `tests/check_scripts`, `tests/check_reference`, `tests/check_claims`), the
cases of the pull request comments (`tests/pr_comments`), the cases of the leak detector's graphify
mode (`tests/leak_graph`), the cases of the add-on plugin reload (`tests/reload_plugins`), the
detector fixtures (the runner smoke checks
also as root and as a user id above 2^31) and the probe
self-test (`tests/vprobe/run.vsh`, then its root mode as root) with a pinned V. A second job runs
the cases of the commit gate, the reference check, the leak detector's graphify mode, the
fixture suite and the add-on plugin reload on Windows. The workflow runs neither `hooks/check_claims.vsh` on the PR's rev, nor
anything on macOS; run those, and any other case on Windows, by hand where they apply.

Merge one PR at a time, with a squash whose subject is the PR title. When `main` moved, rebase
first (`git fetch origin && git rebase origin/main`), renumber if needed, and push with
`--force-with-lease`. Keep both sides' rows and changelog entries in a conflict. After the merge,
`git worktree remove` the folder, delete the branch, and `git pull` in each machine's main checkout.

A PR this repo learned from is a source, not something it fixes. Never let `fix`, `fixes`,
`close`, `resolves` or another closing keyword come right before a PR or issue reference, even
across a line break: GitHub closes that PR when the commit reaches `main`. A subject ending
"per-register fixes" over a body starting "vlang/v#31407 ..." closed vlang/v#31407 twice. Write
"From vlang/v#31407 ..." instead. The gate blocks the pair in a commit command and, at push
time on a branch with an upstream, in every unpushed commit (including a message given with
`-F <file>`, which the commit check cannot see). Nothing checks a PR's title and body, where GitHub
reads the same keywords: look at them before opening or merging.

The `S:\Code Review` mirror (`/Volumes/SSData/Code Review/` on the Mac) holds copies of the three
`reference/` files. Whoever syncs it copies them after checking the mirror still matches the
previous commit's version.
