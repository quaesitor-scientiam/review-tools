#!/usr/bin/env -S v

// build_trace builds the plugin's two hook programs, hooks/require_trace.v and
// hooks/require_code_review.v, into bin/require_trace.exe and bin/require_code_review.exe (those
// names on every system), and hooks/check_reference.vsh, which the commit gate starts for a commit
// in the review-tools repository itself, into bin/check_reference.exe. Each is built, and none is
// run (-skip-running: V runs a .vsh it is told to build), when its binary is missing or was built
// from other source
// text: the SHA-256 of the source it was built from is kept beside it, in bin/<name>.src.sha256.
// (A modification time counts whole seconds, and a checkout can give older text an older time.)
// hooks.json runs it at session start, with `v` started directly, so the PreToolUse hooks that run
// the binaries find current ones. It prints nothing when a binary is current or was built, and a
// warning when a build fails: Claude Code cannot start a missing hook binary, so until a build
// succeeds that hook checks nothing (scratchpad scripts are written unchecked; commits and pushes
// are not gated). It always exits 0, so a failed build never stops a session.
//
// It builds into a temporary file and then moves that into place, so a hook never runs a
// half-written binary.

import crypto.sha256
import os

const root = os.real_path(os.join_path(@DIR, '..'))

// build builds hooks/<file> into bin/<name>.exe, <name> being <file> without its extension, when
// that is missing or stale. `what` names the program in a warning, and `unchecked` says what
// follows while it has no binary.
fn build(file string, what string, unchecked string) {
	name := file.all_before_last('.')
	src := os.join_path(root, 'hooks', file)
	bin := os.join_path(root, 'bin', name + '.exe')
	stamp := os.join_path(root, 'bin', name + '.src.sha256')
	source := os.read_file(src) or {
		println('review-tools: cannot read ${src}: ${err}; ${unchecked}')
		return
	}
	want := sha256.hexhash(source)
	if os.is_file(bin) && (os.read_file(stamp) or { '' }).trim_space() == want {
		return
	}
	os.mkdir_all(os.dir(bin)) or {
		println('review-tools: cannot make ${os.dir(bin)}: ${err}; ${unchecked}')
		return
	}
	// The name ends in .exe, as V on Windows adds .exe to an output name without it.
	tmp := os.join_path(os.dir(bin), '${name}.${os.getpid()}.tmp.exe')
	res := os.exec([@VEXE, '-skip-running', '-o', tmp, src])
	if res.exit_code != 0 || !os.is_file(tmp) {
		os.rm(tmp) or {}
		then := if os.is_file(bin) { 'the previous build of it stays in use' } else { unchecked }
		println('review-tools: building ${what} failed (exit ${res.exit_code}); ${then}:')
		println(res.output.trim_space().split_into_lines()#[..10].join('\n'))
		return
	}
	// On macOS and Linux the rename replaces the binary in one step. Where it cannot replace an
	// existing file (Windows), the old binary is removed first, and a hook that starts in between
	// finds no binary and checks nothing; a binary a running hook holds open is kept.
	os.mv(tmp, bin) or {
		if os.is_file(bin) {
			os.rm(bin) or {
				os.rm(tmp) or {}
				println('review-tools: the binary of ${what} is in use and was not replaced: ${err}')
				return
			}
		}
		os.mv(tmp, bin) or {
			os.rm(tmp) or {}
			println('review-tools: cannot move the built ${what} into place: ${err}; ${unchecked}')
			return
		}
	}
	// The stamp names the source the binary now holds; without it the next session rebuilds.
	os.write_file(stamp, want + '\n') or {}
}

build('require_trace.v', 'the trace hook', 'scratchpad scripts are not checked this session')
build('require_code_review.v', 'the commit gate', 'commits and pushes are not gated this session')
build('check_reference.vsh', 'the reference check', 'the commit gate blocks commits and pushes in the review-tools repository itself until it is built')
