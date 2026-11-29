#!/usr/bin/env -S v

// install_answer_rules puts the standing answer rules of global/answer-rules.md into the user's
// global Claude Code instructions, on a machine that does not have them yet.
//
// Usage: v run tools/install_answer_rules.vsh [target]
//   [target]  the instructions file; default: .claude/CLAUDE.md in the home folder
//
// What it does, by what the target holds. Each prints its own first word:
//   the rules already                 nothing ("already there")
//   no file                           creates it: a title, the Answer Format block, the rules
//                                     ("created")
//   a heading "Answer Format"         inserts the rules at the end of that section, the first one
//   (any level, any letter case)      if there are several ("added")
//   no such heading, but the words    appends the rules alone: the format is there under another
//   "skeptical review"                heading and is left as it is ("appended the rules")
//   neither                           appends the Answer Format block and the rules ("appended
//                                     the format and the rules")
// A section ends at the next heading of its own level or above; a `#` line inside a ``` fence is
// not a heading. A changed file is first copied to <target>.bak-answer-rules, replacing an
// earlier backup. Run it again any time: it changes nothing once the rules are there. It does
// not update rules that are already there; for that, delete the old section from the target by
// hand and run it again. The lines it adds end in LF, also in a file whose own lines end in
// CRLF.
//
// A target that is a link: on Linux and macOS a link of this account's own stays one, and the
// file behind it is changed; a link that another account made is refused. On Windows every link
// is refused, since the account that made it cannot be read there. A file this account cannot
// read or write is refused too, before any backup is made. Each refusal exits 1.
//
// After that, in every case above, the write-time section of global/write-time-rules.md
// ("Before writing code: design brief, then the V write-time sheet") is appended at the end of
// the target when no line of the target holds its heading. A file this run created gets it in
// the same write; for any other file a second output line says "added the write-time section",
// and the backup still holds the file as it was before the run. Like the rules, the section is
// not updated once it is there.
//
// It is the V form of tools/install_answer_rules.sh, which it replaced. Every write builds the
// whole target from the file as it was and writes it once.
import os

const root = os.real_path(os.join_path(@DIR, '..'))
const mark = '### A weakness you list is work to do, not a disclosure'
const write_mark = '# Before writing code: design brief, then the V write-time sheet'

// refuse prints `why` on stderr and ends the run with `code`.
@[noreturn]
fn refuse(code int, why string) {
	eprintln('install_answer_rules: ${why}')
	exit(code)
}

// source reads a file of global/, or ends the run with exit 2 when it is missing.
fn source(name string) string {
	path := os.join_path(root, 'global', name).replace('\\', '/')
	if !os.is_file(path) {
		refuse(2, 'missing ${path}')
	}
	return os.read_file(path) or { refuse(2, 'missing ${path}') }
}

// lines_of returns the lines of `text` without their LF; a last line with no LF counts as one.
fn lines_of(text string) []string {
	if text == '' {
		return []string{}
	}
	mut lines := text.split('\n')
	if text.ends_with('\n') {
		lines.pop()
	}
	return lines
}

// heading_level returns how many `#` a heading line starts with, 0 for any other line. A heading
// has a space after its `#`s.
fn heading_level(line string) int {
	mut n := 0
	for n < line.len && line[n] == `#` {
		n++
	}
	if n >= line.len || line[n] != ` ` {
		return 0
	}
	return n
}

// is_format_heading reports whether `line` is a heading that starts with the words "answer
// format", in any letter case.
fn is_format_heading(line string) bool {
	level := heading_level(line)
	if level == 0 {
		return false
	}
	mut i := level
	for i < line.len && line[i] == ` ` {
		i++
	}
	return line[i..].to_lower().starts_with('answer format')
}

// has_format_section reports whether `text` has an Answer Format heading outside every ```
// fence.
fn has_format_section(text string) bool {
	mut fence := false
	for line in lines_of(text) {
		if line.starts_with('```') {
			fence = !fence
			continue
		}
		if !fence && is_format_heading(line) {
			return true
		}
	}
	return false
}

// with_rules_in_section returns `text` with `rules` put at the end of its first Answer Format
// section: before the next heading of that section's level or above, or at the end of the text.
// Every line of the result ends in LF.
fn with_rules_in_section(text string, rules string) string {
	rule_lines := lines_of(rules)
	mut out := []string{}
	mut fence := false
	mut in_format := false
	mut done := false
	mut format_level := 0
	for line in lines_of(text) {
		if line.starts_with('```') {
			fence = !fence
			out << line
			continue
		}
		if fence {
			out << line
			continue
		}
		level := heading_level(line)
		if !done && !in_format && is_format_heading(line) {
			in_format = true
			format_level = level
			out << line
			continue
		}
		if in_format && level > 0 && level <= format_level {
			out << rule_lines
			out << ''
			in_format = false
			done = true
		}
		out << line
	}
	if in_format {
		out << ''
		out << rule_lines
	}
	if out.len == 0 {
		return ''
	}
	return out.join('\n') + '\n'
}

// section_for returns what a write must end with for a target that held `before`: a blank line
// and the write-time section when no line of `before` holds its heading, else nothing.
fn section_for(before string, write_rules string) string {
	if before.contains(write_mark) {
		return ''
	}
	return '\n' + write_rules
}

// write_all writes `text` as the whole of `target`, or ends the run with exit 1.
fn write_all(target string, text string) {
	os.write_file(target, text) or { refuse(1, 'cannot write ${target}: ${err}') }
}

// back_up copies `target` to its backup and returns the backup's path, or ends the run with
// exit 1.
fn back_up(target string) string {
	backup := target + '.bak-answer-rules'
	os.cp(target, backup) or { refuse(1, 'cannot write the backup ${backup}: ${err}') }
	return backup
}

// install brings `target` up to date from the three texts of global/, says what it did, and
// ends the run with exit 1 when the target is refused or cannot be written.
fn install(target string, rules string, format string, write_rules string) {
	// A folder or other non-file at the target is refused before anything is written.
	if os.exists(target) {
		kind := os.stat(target) or { refuse(1, 'cannot look at ${target}: ${err}') }
		if kind.get_filetype() != .regular {
			refuse(1, '${target} is not a regular file')
		}
	}

	// A link another account made is refused before anything follows it, a new file included: a
	// dangling link would otherwise make the file wherever it points.
	if os.is_link(target) {
		$if windows {
			refuse(1, '${target} is a link, and on Windows the account that made it cannot be read; not followed. Name the file it leads to.')
		} $else {
			own := os.lstat(target) or { refuse(1, 'cannot look at the link ${target}: ${err}') }
			if own.uid != u32(os.getuid()) {
				refuse(1, '${target} is a link that another account made; not followed')
			}
		}
	}

	if !os.exists(target) {
		os.mkdir_all(os.dir(target)) or { refuse(1, 'cannot make ${os.dir(target)}: ${err}') }
		write_all(target, '# Global Preferences\n\n' + format + '\n' + rules + '\n' + write_rules)
		println('created: ${target}')
		exit(0)
	}

	before := os.read_file(target) or { refuse(1, '${target} cannot be read by this account') }
	adds_section := !before.contains(write_mark)

	if before.contains(mark) {
		println('already there: ${target}')
		if adds_section {
			// Nothing is written, a backup included, when the result could not be.
			if !os.is_writable(target) {
				refuse(1, '${target} cannot be written by this account')
			}
			back_up(target)
			write_all(target, before + section_for(before, write_rules))
			println('added the write-time section to ${target}')
		}
		exit(0)
	}

	// Nothing is written, a backup included, when the result could not be.
	if !os.is_writable(target) {
		refuse(1, '${target} cannot be written by this account')
	}
	backup := back_up(target)
	tail := section_for(before, write_rules)
	if has_format_section(before) {
		write_all(target, with_rules_in_section(before, rules) + tail)
		println('added to the Answer Format section of ${target} (backup: ${backup})')
	} else if before.to_lower().contains('skeptical review') {
		write_all(target, before + '\n' + rules + tail)
		println('appended the rules to ${target}, which has the format under another heading (backup: ${backup})')
	} else {
		write_all(target, before + '\n' + format + '\n' + rules + tail)
		println('appended the format and the rules to ${target} (backup: ${backup})')
	}
	if adds_section {
		println('added the write-time section to ${target}')
	}
}

// default_target returns the instructions file of this account.
fn default_target() string {
	return os.join_path(os.home_dir(), '.claude', 'CLAUDE.md')
}

rules := source('answer-rules.md')
format := source('answer-format.md')
write_rules := source('write-time-rules.md')
install(if os.args.len > 1 && os.args[1] != '' { os.args[1] } else { default_target() },
	rules, format, write_rules)
