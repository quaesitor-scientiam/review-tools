// What is left of a program path after `os.quoted_path` and `os.split_args`, the way
// `run_cmd` in vlang/v's cmd/tools/vself.v starts a program. The compiler that runs this script
// is the one that is tested.
// trace: shape=plain -> quoted "C:\tools\x.exe" -> split()[0] is C:\tools\x.exe -> kept
// controls: plain must be kept; share must be changed on Windows
// Usage: v quote_split.vsh
import os

shapes := {
	'plain':            'C:\\tools\\x.exe'
	'space':            'C:\\my tools\\x.exe'
	'apostrophe':       "C:\\o'neil\\x.exe"
	'letters':          'C:\\é日本\\x.exe'
	'share':            '\\\\server\\share\\x.exe'
	'share with space': '\\\\server\\my share\\x.exe'
	'long form':        '\\\\?\\C:\\tools\\x.exe'
	'drive root':       'C:\\'
	'forward slashes':  '//server/share/x.exe'
	'posix':            '/opt/my tools/x'
	'posix backslash':  '/opt/a\\\\b/x'
	'posix dollar':     '/opt/\$HOME/x'
}
for name, path in shapes {
	words := os.split_args('${os.quoted_path(path)} -X') or {
		println('${name}: split failed: ${err}')
		continue
	}
	state := if words.len == 2 && words[0] == path { 'kept' } else { 'CHANGED' }
	println('${name}: ${state}: ${path} -> ${words}')
}
