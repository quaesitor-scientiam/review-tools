	.file	"reduce_once.c"
	.text
	.globl	reduce_once                     # -- Begin function reduce_once
	.p2align	4
	.type	reduce_once,@function
reduce_once:                            # @reduce_once
# %bb.0:
                                        # kill: def $edi killed $edi def $rdi
	leal	-8380417(%rdi), %eax
	movl	%edi, %ecx
	notl	%ecx
	testl	%ecx, %eax
	cmovsl	%edi, %eax
	retq
.Lfunc_end0:
	.size	reduce_once, .Lfunc_end0-reduce_once
                                        # -- End function
	.section	.rodata.cst16,"aM",@progbits,16
	.p2align	4, 0x0                          # -- Begin function control_loop
.LCPI1_0:
	.long	0                               # 0x0
	.long	1                               # 0x1
	.long	2                               # 0x2
	.long	3                               # 0x3
.LCPI1_1:
	.long	4                               # 0x4
	.long	4                               # 0x4
	.long	4                               # 0x4
	.long	4                               # 0x4
.LCPI1_2:
	.long	8                               # 0x8
	.long	8                               # 0x8
	.long	8                               # 0x8
	.long	8                               # 0x8
	.text
	.globl	control_loop
	.p2align	4
	.type	control_loop,@function
control_loop:                           # @control_loop
# %bb.0:
	testl	%edi, %edi
	je	.LBB1_1
# %bb.3:
	xorl	%ecx, %ecx
	movl	$0, %eax
	cmpl	$8, %edi
	jb	.LBB1_7
# %bb.4:
	movl	%edi, %ecx
	andl	$-8, %ecx
	movd	%edi, %xmm0
	pshufd	$0, %xmm0, %xmm1                # xmm1 = xmm0[0,0,0,0]
	pxor	%xmm0, %xmm0
	movdqa	.LCPI1_0(%rip), %xmm2           # xmm2 = [0,1,2,3]
	movdqa	.LCPI1_1(%rip), %xmm4           # xmm4 = [4,4,4,4]
	movdqa	.LCPI1_2(%rip), %xmm5           # xmm5 = [8,8,8,8]
	movl	%ecx, %eax
	pxor	%xmm3, %xmm3
	.p2align	4
.LBB1_5:                                # =>This Inner Loop Header: Depth=1
	movdqa	%xmm2, %xmm6
	paddd	%xmm4, %xmm6
	movdqa	%xmm2, %xmm7
	pxor	%xmm1, %xmm7
	paddd	%xmm7, %xmm0
	pxor	%xmm1, %xmm6
	paddd	%xmm6, %xmm3
	paddd	%xmm5, %xmm2
	addl	$-8, %eax
	jne	.LBB1_5
# %bb.6:
	paddd	%xmm0, %xmm3
	pshufd	$238, %xmm3, %xmm0              # xmm0 = xmm3[2,3,2,3]
	paddd	%xmm3, %xmm0
	pshufd	$85, %xmm0, %xmm1               # xmm1 = xmm0[1,1,1,1]
	paddd	%xmm0, %xmm1
	movd	%xmm1, %eax
	jmp	.LBB1_8
.LBB1_1:
	xorl	%eax, %eax
.LBB1_2:
	retq
.LBB1_7:
	movl	%ecx, %edx
	xorl	%edi, %edx
	addl	%edx, %eax
	incl	%ecx
.LBB1_8:
	cmpl	%ecx, %edi
	jne	.LBB1_7
	jmp	.LBB1_2
.Lfunc_end1:
	.size	control_loop, .Lfunc_end1-control_loop
                                        # -- End function
	.globl	control_flat                    # -- Begin function control_flat
	.p2align	4
	.type	control_flat,@function
control_flat:                           # @control_flat
# %bb.0:
	movl	%edi, %eax
	xorl	$5, %eax
	retq
.Lfunc_end2:
	.size	control_flat, .Lfunc_end2-control_flat
                                        # -- End function
	.ident	"Apple clang version 21.0.0 (clang-2100.4.1.1)"
	.section	".note.GNU-stack","",@progbits
	.addrsig
