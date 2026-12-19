#!/usr/bin/env -S v run

// Rev 185: plants the wrong versions that adversarial round 2 on vlang/v branch
// `claude/quic-tls-server-handshake` found (commit 4e445b2cc3) and runs the branch's three new test
// files against each, then runs the inputs no test sends against the code as it is.
// Usage: v run server_handshake_round2.vsh <checkout>
// The checkout is a disposable copy of that commit with its compiler `v` built: files in it are
// changed and written back.
// trace: for the row `server's first protocol`, file = vlib/net/quic/tls13_server_handshake.v, whose
//   one `common[0]` becomes `alpn_protocols[0]`; the three tests run; the file is written back
// controls: the row `as it is` must pass all three tests, the row `always hq-interop` must fail one
import os

const tests = ['client_hello_parse', 'server_credentials', 'server_handshake']

struct Row {
	name string
	file string
	from string
	to   string
}

const rows = [
	Row{'as it is', 'handshake', 'common[0]', 'common[0]'},
	Row{'always hq-interop', 'handshake', 'common[0]', "'hq-interop'"},
	Row{"server's first protocol", 'handshake', 'common[0]', 'alpn_protocols[0]'},
	Row{"server's first protocol in EncryptedExtensions", 'handshake', 'build_encrypted_extensions(h.negotiated_alpn', 'build_encrypted_extensions(h.params.alpn_protocols[0]'},
	Row{'random of 33 bytes taken', 'handshake', 'params.random.len != 32', 'params.random.len < 32'},
	Row{'one byte after a certificate taken', 'credentials', 'der[..der.len - 1]', 'der[..der.len - 2]'},
]

const handshake_inputs = "

fn test_zz_inputs() {
	key := new_test_key()!
	defer {
		key.private.free()
	}
	hello := framed_hello(0x1301, valid_extensions(key.public_bytes))
	if _ := Tls13ServerHandshake.new(ServerHandshakeParams{ ...server_test_params(), random: []u8{len: 33, init: 1} }) {
		println('input: random of 33 bytes: taken')
	} else {
		println('input: random of 33 bytes: refused')
	}
	only2 := with_extension(valid_extensions(key.public_bytes), 16, encode_alpn_extension_data('hq-interop'))
	mut s2 := Tls13ServerHandshake.new(server_test_params())!
	expect_flight(process(mut s2, framed_hello(0x1301, only2))!)!
	println('input: client offers hq-interop only: negotiated ' + s2.negotiated_alpn()?)
	mut gone := load_test_credentials()
	gone.free()
	mut s3 := Tls13ServerHandshake.new(ServerHandshakeParams{ ...server_test_params(), credentials: gone })!
	println('input: freed credentials: new() takes them')
	process(mut s3, hello) or { println('input: freed credentials: error 0x' + err.code().hex() + ' ' + err.msg()) }
	mut s4 := Tls13ServerHandshake.new(ServerHandshakeParams{ ...server_test_params(), credentials: unsafe { nil } })!
	println('input: nil credentials: new() takes them')
	process(mut s4, hello) or { println('input: nil credentials: error ' + err.msg()) }
	println('input: nil credentials: the program goes on')
}
"

const loader_inputs = "module quic

import crypto.pem
import os

fn test_zz_loader() {
	dir := os.join_path(os.dir(@FILE), 'testdata', 'server_credentials')
	key := os.read_file(os.join_path(dir, 'server.key.pem'))!
	first, _ := pem.decode(os.read_file(os.join_path(dir, 'server.pem'))!) or { panic('no block') }
	for extra in [[]u8{}, [u8(0)], [u8(0x30)]] {
		mut der := first.data.clone()
		der << extra
		block := pem.Block{
			block_type: 'CERTIFICATE'
			data: der
		}
		mut c := load_server_credentials(block.encode()!, key) or {
			println('input: certificate and \${extra.len} bytes: refused: ' + err.msg())
			continue
		}
		println('input: certificate and \${extra.len} bytes: loaded')
		c.free()
	}
}
"

fn main() {
	root := os.real_path(os.args[1] or { '.' })
	dir := os.join_path(root, 'vlib', 'net', 'quic')
	vexe := os.join_path(root, $if windows { 'v.exe' } $else { 'v' })
	for row in rows {
		file := os.join_path(dir, 'tls13_server_${row.file}.v')
		original := os.read_file(file) or { panic(err) }
		if original.count(row.from) != 1 {
			eprintln('`${row.from}` is not in ${file} exactly once')
			exit(2)
		}
		os.write_file(file, original.replace(row.from, row.to)) or { panic(err) }
		mut seen := []string{}
		for name in tests {
			res := os.exec([vexe, os.join_path(dir, 'tls13_${name}_test.v')])
			seen << if res.exit_code == 0 { '${name} passes' } else { '${name} FAILS' }
		}
		os.write_file(file, original) or { panic(err) }
		println('planted: ${row.name}: `${row.from}` -> `${row.to}`: ${seen.join(', ')}')
	}
	handshake_test := os.read_file(os.join_path(dir, 'tls13_server_handshake_test.v')) or {
		panic(err)
	}
	for text in [loader_inputs, handshake_test + handshake_inputs] {
		file := os.join_path(dir, 'zz_rev185_test.v')
		os.write_file(file, text) or { panic(err) }
		res := os.exec([vexe, file])
		os.rm(file) or { panic(err) }
		for line in res.output.split_into_lines() {
			if line.starts_with('input: ') || line.contains('signal 11') || line.contains('error:') {
				println(line)
			}
		}
		println('exit ${res.exit_code}')
	}
}
