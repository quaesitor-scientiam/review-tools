#!/usr/bin/env -S v run

// Rev 205: shows the ten findings of adversarial round 1 on vlang/v branch
// `claude/quic-tls-server-handshake` (2026-12-18) on the code that round read. Plants the wrong versions
// its handshake test lets through, then sends the inputs no test sends.
// Usage: v run server_handshake_round1.vsh <checkout>
// The checkout is a disposable copy of that code with its compiler `v` built: files in it are changed
// and written back, and test files are added and removed. Needs OpenSSL 3 on PATH.
// trace: for the row `first version only`, the one `tls_version_1_3 !in versions` of
//   vlib/net/quic/tls13_server_handshake.v is replaced, the handshake test runs, the file is written back
// controls: the row `as it is` must pass, the row `no cipher suite check` must fail; of the inputs the
//   valid hello must be accepted, the one without our signature scheme must give 0x128, and sha1.pem
//   must be refused
import os

struct Row {
	name string
	from string
	to   string
}

const rows = [
	Row{'as it is', 'h.state = .connected', 'h.state = .connected'},
	Row{'no cipher suite check', 'if cipher_suite_tls_aes_128_gcm_sha256 !in hello.cipher_suites {', 'if false {'},
	Row{'offer of a second hello not checked', 'offer := read_client_offer(hello, h.params.alpn_protocols)!', 'offer := read_client_offer(hello, h.params.alpn_protocols) or {
		if !retried {
			return err
		}
		ClientOffer{
			alpn: h.params.alpn_protocols[0]
			groups: [h.retry_group]
			key_shares: parse_client_key_shares(require_extension(hello.extensions, ext_key_share, "key_share")!)!
		}
	}'},
	Row{'first hello kept', 'h.peer_parameters = offer.transport_parameters', 'if !retried {
		h.peer_parameters = offer.transport_parameters
	}'},
	Row{'first certificate only', 'build_certificate(h.params.credentials.chain_der)', 'build_certificate([h.params.credentials.chain_der[0]])'},
	Row{'first version only', 'if tls_version_1_3 !in versions {', 'if versions.len == 0 || versions[0] != tls_version_1_3 {'},
	Row{'client Finished not added', 'h.transcript << framed_message\n\th.state = .connected', 'h.state = .connected'},
]

const inputs = "module quic

import crypto.ecdsa
import encoding.base64
import os


const zz_dir = os.join_path(os.dir(@FILE), 'testdata', 'server_credentials')

const zz_credentials = load_server_credentials(zz_read('server.pem'), zz_read('server.key.pem')) or { panic(err) }

fn zz_read(name string) string {
	return os.read_file(os.join_path(zz_dir, name)) or { panic(err) }
}

fn zz_raw(session_id []u8, compression []u8, extensions ?[]u8) []u8 {
	mut body := [u8(3), 3]
	body << []u8{len: 32, init: 0x11}
	body << u8(session_id.len)
	body << session_id
	body << [u8(0), 2, 0x13, 0x01]
	body << u8(compression.len)
	body << compression
	if e := extensions {
		body << [u8(e.len >> 8), u8(e.len)]
		body << e
	}
	mut out := [u8(1), 0, u8(body.len >> 8), u8(body.len)]
	out << body
	return out
}

fn zz_answer(framed []u8) string {
	mut server := Tls13ServerHandshake.new(zz_params(['h3'])) or { panic(err) }
	msg, _ := parse_handshake_message(framed) or { panic(err) }
	server.process_client_hello(msg, framed) or { return '0x\${err.code():x}' }
	return 'accepted'
}

fn zz_params(alpn []string) ServerHandshakeParams {
	return ServerHandshakeParams{
		random:               []u8{len: 32, init: 0x22}
		transport_parameters: QuicTransportParameters{
			initial_source_connection_id:       []u8{len: 8, init: 0xbb}
			original_destination_connection_id: []u8{len: 8, init: 0xcc}
		}
		alpn_protocols:       alpn
		credentials:          zz_credentials
	}
}

fn zz_extensions(list []TlsExtension) []u8 {
	mut out := []u8{}
	for e in list {
		out << [u8(e.typ >> 8), u8(e.typ), u8(e.data.len >> 8), u8(e.data.len)]
		out << e.data
	}
	return out
}

fn test_zz_inputs() {
	pub_key, private := zz_key()
	group := [u8(0), 23]
	mut entry := group.clone()
	entry << [u8(0), 65]
	entry << pub_key
	mut one := [u8(0), 69]
	one << entry
	mut two := [u8(0), 138]
	two << entry
	two << entry
	base := fn [one] () []TlsExtension {
		return [TlsExtension{43, [u8(2), 3, 4]}, TlsExtension{13, [u8(0), 2, 4, 3]},
			TlsExtension{10, [u8(0), 2, 0, 23]}, TlsExtension{51, one},
			TlsExtension{16, [u8(0), 3, 2, `h`, `3`]},
			TlsExtension{0x39, encode_transport_parameters(QuicTransportParameters{
				initial_source_connection_id: []u8{len: 8, init: 0xaa}
			}) or { panic(err) }}]
	}
	valid := zz_extensions(base())
	mut no_alg := base()
	no_alg[1] = TlsExtension{13, [u8(0), 2, 8, 4]}
	mut twice := base()
	twice[3] = TlsExtension{51, two}
	println('input: control valid: \${zz_answer(zz_raw([], [u8(0)], valid))}')
	println('input: control suite: \${zz_answer(zz_raw([], [u8(0)], zz_extensions(no_alg)))}')
	println('input: A1 no extensions field: \${zz_answer(zz_raw([], [u8(0)], none))}')
	println('input: A1 old client, compression [0,1]: \${zz_answer(zz_raw([], [u8(0), 1], zz_extensions([]TlsExtension{})))}')
	println('input: S4 old client, 32-byte session ID: \${zz_answer(zz_raw([]u8{len: 32, init: 5}, [u8(0)], zz_extensions([]TlsExtension{})))}')
	println('input: A3 two shares for one group: \${zz_answer(zz_raw([], [u8(0)], zz_extensions(twice)))}')
	private.free()
	for name in ['h3', '', 'x'.repeat(255), 'x'.repeat(256)] {
		mut answer := 'accepted'
		Tls13ServerHandshake.new(zz_params([name])) or { answer = 'refused' }
		println('input: S1 ALPN name of \${name.len} bytes: \${answer}')
	}
	for name in ['sha1.pem', 'same_name.pem'] {
		mut answer := 'accepted'
		load_server_credentials(zz_read(name), zz_read('server.key.pem')) or { answer = 'refused: \${err.msg()}' }
		println('input: A2 \${name}: \${answer}')
	}
	mut der := certificates_from_pem(zz_read('server.pem'))![0].clone()
	der << certificates_from_pem(zz_read('ca.pem'))![0]
	pem := '-----BEGIN CERTIFICATE-----\\n\${base64.encode(der)}\\n-----END CERTIFICATE-----\\n'
	mut answer := 'refused'
	if c := load_server_credentials(pem, zz_read('server.key.pem')) {
		answer = 'accepted, entries \${c.chain_der.len}'
	}
	println('input: S2 two certificates in one block: \${answer}')
}

fn zz_key() ([]u8, ecdsa.PrivateKey) {
	p, k := ecdsa.generate_key(nid: .prime256v1) or { panic(err) }
	bytes := p.uncompressed_bytes() or { panic(err) }
	p.free()
	return bytes, k
}
"

// openssl runs the OpenSSL command with `args` and stops the probe when it fails.
fn openssl(args ...string) {
	mut cmd := ['openssl']
	cmd << args
	res := os.exec(cmd)
	if res.exit_code != 0 {
		eprintln('${cmd}: ${res.output}')
		exit(2)
	}
}

// make_same_name writes same_name.pem to `dir`: a SHA-1 certificate for server.key.pem whose subject
// and issuer are both CN=same, signed by another key.
fn make_same_name(dir string) {
	ca := os.join_path(dir, 'zz_ca')
	csr := os.join_path(dir, 'zz.csr')
	ext := os.join_path(dir, 'zz.ext')
	os.write_file(ext, 'subjectAltName=DNS:localhost\nkeyUsage=digitalSignature\nextendedKeyUsage=serverAuth\n') or {
		panic(err)
	}
	openssl('req', '-x509', '-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:P-256', '-nodes', '-keyout',
		ca + '.key', '-out', ca + '.pem', '-subj', '/CN=same', '-days', '30')
	openssl('req', '-new', '-key', os.join_path(dir, 'server.key.pem'), '-subj', '/CN=same', '-out',
		csr)
	openssl('x509', '-req', '-in', csr, '-CA', ca + '.pem', '-CAkey', ca + '.key', '-CAcreateserial',
		'-days', '30', '-sha1', '-extfile', ext, '-out', os.join_path(dir, 'same_name.pem'))
	for file in [ca + '.key', ca + '.pem', ca + '.srl', csr, ext] {
		os.rm(file) or {}
	}
}

fn main() {
	root := os.real_path(os.args[1] or { '.' })
	dir := os.join_path(root, 'vlib', 'net', 'quic')
	vexe := os.join_path(root, $if windows { 'v.exe' } $else { 'v' })
	file := os.join_path(dir, 'tls13_server_handshake.v')
	original := os.read_file(file) or { panic(err) }
	for row in rows {
		if original.count(row.from) != 1 {
			eprintln('`${row.from}` is not in ${file} exactly once')
			exit(2)
		}
		os.write_file(file, original.replace(row.from, row.to)) or { panic(err) }
		res := os.exec([vexe, os.join_path(dir, 'tls13_server_handshake_test.v')])
		os.write_file(file, original) or { panic(err) }
		verdict := if res.output.contains('error:') {
			'DOES NOT BUILD'
		} else if res.exit_code == 0 {
			'the handshake test passes'
		} else {
			'the handshake test FAILS'
		}
		println('planted: ${row.name}: ${verdict}')
	}
	certificates := os.join_path(dir, 'testdata', 'server_credentials')
	make_same_name(certificates)
	test := os.join_path(dir, 'zz_rev205_test.v')
	os.write_file(test, inputs) or { panic(err) }
	res := os.exec([vexe, test])
	os.rm(test) or { panic(err) }
	os.rm(os.join_path(certificates, 'same_name.pem')) or { panic(err) }
	for line in res.output.split_into_lines() {
		if line.starts_with('input: ') || line.contains('error:') || line.contains('panic') {
			println(line)
		}
	}
	println('exit ${res.exit_code}')
}
