module layers

import os
import vtl
import vtl.autograd

// Probe of rev 211: prints what VTL's attention layer gives for f32 input, to compare three trees:
// base (vlang-science/vtl 18169e8, sums in f64), the reviewed commit (cad85ae, f32 BLAS products)
// and the fix (2141faf). Copy it to nn/layers/ of a tree and run `v test` on it, with VR_OUT naming
// the output file and VR_TREE the label of the tree.
// trace: case 'overflow', tree = base, VR_TREE = base_18169e8: probe_layer([1e20, 2e20, 0.1, 0.2], 2,
//        [1, 0, 0, -1]) builds a [1, 2, 2] input, identity w_q, w_v, w_o and w_k = diag(1, -1), one
//        head; the scores are [[-3e40, -3e19], [-3e19, -0.03]] / sqrt(2), so both rows attend to
//        token 1 and output[0, 0, 0] is 0.1. The line 'base_18169e8 overflow out=[0.1, 0.2, 0.1, 0.2]'
//        is appended to the file named by VR_OUT.
// controls: 'plain' must print the same line in all three trees (pass); 'overflow' must print nan in
//           the cad85ae tree and 0.1 in the base tree and the fix tree (fail row).
fn probe_layer(values []f32, embed int, w_k_values []f32) !&autograd.Variable[f32] {
	seq := values.len / embed
	ctx := autograd.ctx[f32]()
	mut identity := []f32{len: embed * embed}
	for i in 0 .. embed {
		identity[i * embed + i] = 1.0
	}
	input := ctx.variable(vtl.from_array(values, [1, seq, embed])!, requires_grad: true)
	w_q := ctx.variable(vtl.from_array(identity, [embed, embed])!, requires_grad: true)
	w_k := ctx.variable(vtl.from_array(w_k_values, [embed, embed])!, requires_grad: true)
	w_v := ctx.variable(vtl.from_array(identity, [embed, embed])!, requires_grad: true)
	w_o := ctx.variable(vtl.from_array(identity, [embed, embed])!, requires_grad: true)
	layer := &MultiHeadAttentionLayer[f32]{
		embed_dim: embed
		num_heads: 1
		head_dim:  embed
		w_q:       w_q
		w_k:       w_k
		w_v:       w_v
		w_o:       w_o
	}
	return layer.forward(input)!
}

fn emit(line string) {
	mut f := os.open_append(os.getenv('VR_OUT')) or { panic(err) }
	f.writeln(line) or { panic(err) }
	f.close()
}

fn test_probe() ! {
	tree := os.getenv('VR_TREE')
	// plain: ordinary values.
	plain := probe_layer([f32(0.5), -0.25, 0.75, 1.0], 2, [f32(1.0), 0.0, 0.0, 1.0])!
	emit('${tree} plain out=${plain.value.to_array()}')
	// overflow: products of opposite sign beyond the f32 range.
	over := probe_layer([f32(1e20), 2e20, 0.1, 0.2], 2, [f32(1.0), 0.0, 0.0, -1.0])!
	emit('${tree} overflow out=${over.value.to_array()}')
	// cancel: score (0, 0) is 9e14 + 1 - 9e14: 1 in f64, 0 when summed in f32 in that order.
	// output[0, 0, 3] is the weight row 0 gives to token 1.
	cancel := probe_layer([f32(3e7), 1.0, 3e7, 0.0, 0.0, 0.0, 0.0, 1.0], 4, [f32(1.0), 0.0, 0.0,
		0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, 1.0])!
	emit('${tree} cancel weight01=${cancel.value.get([0, 0, 3])}')
}
