	.file	"reduce_once.c"
	.text
	.globl	reduce_once                     # -- Begin function reduce_once
	.p2align	4
	.type	reduce_once,@function
reduce_once:                            # @reduce_once
# %bb.0:
	movl	4(%esp), %eax
	leal	-8380417(%eax), %ecx
	movl	%eax, %edx
	notl	%edx
	testl	%edx, %ecx
	js	.LBB0_2
# %bb.1:
	movl	%ecx, %eax
.LBB0_2:
	retl
.Lfunc_end0:
	.size	reduce_once, .Lfunc_end0-reduce_once
                                        # -- End function
	.globl	control_loop                    # -- Begin function control_loop
	.p2align	4
	.type	control_loop,@function
control_loop:                           # @control_loop
# %bb.0:
	pushl	%esi
	movl	8(%esp), %ecx
	testl	%ecx, %ecx
	je	.LBB1_1
# %bb.3:
	xorl	%edx, %edx
	xorl	%eax, %eax
	.p2align	4
.LBB1_4:                                # =>This Inner Loop Header: Depth=1
	movl	%edx, %esi
	xorl	%ecx, %esi
	addl	%esi, %eax
	incl	%edx
	cmpl	%edx, %ecx
	jne	.LBB1_4
# %bb.2:
	popl	%esi
	retl
.LBB1_1:
	xorl	%eax, %eax
	popl	%esi
	retl
.Lfunc_end1:
	.size	control_loop, .Lfunc_end1-control_loop
                                        # -- End function
	.globl	control_flat                    # -- Begin function control_flat
	.p2align	4
	.type	control_flat,@function
control_flat:                           # @control_flat
# %bb.0:
	movl	4(%esp), %eax
	xorl	$5, %eax
	retl
.Lfunc_end2:
	.size	control_flat, .Lfunc_end2-control_flat
                                        # -- End function
	.ident	"Apple clang version 21.0.0 (clang-2100.4.1.1)"
	.section	".note.GNU-stack","",@progbits
	.addrsig
