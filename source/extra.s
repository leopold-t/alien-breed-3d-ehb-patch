; Extras: big 3x3 view, Amiga+Return = keypad Enter, Amiga+Q = quit to Workbench

KEYTAB	equ	G+$6434			; game's key table, $ff = pressed, by raw code
DOSBASE	equ	G+$2a10

;------------------------------------------------------------------
; program start: remember the DOS stack and the OS interrupt/DMA state
hook_entry:
	movem.l	d0-d7/a0-a6,-(sp)
	lea	64(sp),a1		; the stack as DOS gave it to the program
	move.l	a1,entrysp
	move.w	$dff01c,savint
	move.w	$dff002,savdma
	bsr	mt_install
	movem.l	(sp)+,d0-d7/a0-a6
	move.w	(a0)+,G+$2a14		; the replaced instruction
	rts

;------------------------------------------------------------------
; memory tracking: AllocMem/FreeMem calls made by the game's task are
; recorded, so that quitting can give everything back. The wrapper is copied
; to its own memory block, so it can stay harmless (pass-through) in the rare
; case that another program patched AllocMem/FreeMem after us.
TABN	equ	1024
W_ALLOC	equ	w_alloc-wrap_start
W_FREE	equ	w_free-wrap_start
W_TASK	equ	w_task-wrap_start
W_OALLOC equ	w_oalloc-wrap_start
W_OFREE	equ	w_ofree-wrap_start
W_TAB	equ	w_tab-wrap_start
WRAPSZ	equ	wrap_end-wrap_start

mt_install:
	move.l	4.w,a6
	move.l	#WRAPSZ,d0
	moveq	#1,d1			; MEMF_PUBLIC
	jsr	-198(a6)
	tst.l	d0
	beq	.x
	move.l	d0,a2
	move.l	#TABN*8,d0
	move.l	#$10001,d1
	jsr	-198(a6)
	tst.l	d0
	bne.s	.ok
	move.l	a2,a1
	move.l	#WRAPSZ,d0
	jmp	-210(a6)
.ok	move.l	d0,d7
	lea	wrap_start(pc),a0
	move.l	a2,a1
	move.w	#WRAPSZ/2-1,d0
.c	move.w	(a0)+,(a1)+
	dbf	d0,.c
	move.l	d7,W_TAB(a2)
	clr.l	W_TASK(a2)
	cmp.w	#37,20(a6)
	blo.s	.nocc
	jsr	-636(a6)		; CacheClearU
.nocc	jsr	-132(a6)		; Forbid
	move.l	a6,a1
	move.w	#-198,a0
	lea	W_ALLOC(a2),a3
	move.l	a3,d0
	jsr	-420(a6)		; SetFunction
	move.l	d0,W_OALLOC(a2)
	move.l	a6,a1
	move.w	#-210,a0
	lea	W_FREE(a2),a3
	move.l	a3,d0
	jsr	-420(a6)
	move.l	d0,W_OFREE(a2)
	move.l	276(a6),W_TASK(a2)	; ThisTask
	jsr	-138(a6)		; Permit
	move.l	a2,mtwrap
.x	rts

; free everything the game still holds, then unhook
mt_quit:
	move.l	mtwrap(pc),d0
	beq	.x
	move.l	d0,a2
	move.l	4.w,a6
	clr.l	W_TASK(a2)		; stop tracking
	move.l	W_TAB(a2),a3
	move.w	#TABN-1,d7
.l	move.l	(a3),d0
	beq.s	.n
	clr.l	(a3)
	move.l	d0,a1
	move.l	4(a3),d0
	move.l	W_OFREE(a2),a0
	jsr	(a0)			; original FreeMem
.n	addq.l	#8,a3
	dbf	d7,.l
	jsr	-132(a6)		; Forbid
	moveq	#0,d6			; vectors restored
	lea	W_ALLOC(a2),a3
	cmp.l	-196(a6),a3		; still our wrapper in the AllocMem jump?
	bne.s	.na
	move.l	a6,a1
	move.w	#-198,a0
	move.l	W_OALLOC(a2),d0
	jsr	-420(a6)
	addq.w	#1,d6
.na	lea	W_FREE(a2),a3
	cmp.l	-208(a6),a3
	bne.s	.nf
	move.l	a6,a1
	move.w	#-210,a0
	move.l	W_OFREE(a2),d0
	jsr	-420(a6)
	addq.w	#1,d6
.nf	jsr	-138(a6)		; Permit
	move.l	W_TAB(a2),a1
	move.l	#TABN*8,d0
	jsr	-210(a6)
	cmp.w	#2,d6
	bne.s	.x			; someone patched over us: leave the (inactive) wrapper
	move.l	a2,a1
	move.l	#WRAPSZ,d0
	jsr	-210(a6)
.x	clr.l	mtwrap
	rts

	cnop	0,4
wrap_start:
w_alloc:				; d0 = size, d1 = flags
	move.l	276(a6),a0
	cmp.l	w_task(pc),a0
	bne.s	.pass
	move.l	d0,-(sp)
	move.l	w_oalloc(pc),a0
	jsr	(a0)
	move.l	(sp)+,d1
	tst.l	d0
	beq.s	.r
	move.l	w_tab(pc),a0
	move.l	d2,-(sp)
	move.w	#TABN-1,d2
.f	tst.l	(a0)
	beq.s	.put
	addq.l	#8,a0
	dbf	d2,.f
	bra.s	.full
.put	move.l	d0,(a0)+
	move.l	d1,(a0)
.full	move.l	(sp)+,d2
.r	rts
.pass	move.l	w_oalloc(pc),-(sp)
	rts
w_free:					; a1 = block, d0 = size
	move.l	276(a6),a0
	cmp.l	w_task(pc),a0
	bne.s	.pass
	move.l	w_tab(pc),a0
	move.l	d2,-(sp)
	move.w	#TABN-1,d2
.f	cmp.l	(a0),a1
	beq.s	.hit
	addq.l	#8,a0
	dbf	d2,.f
	bra.s	.done
.hit	clr.l	(a0)
.done	move.l	(sp)+,d2
.pass	move.l	w_ofree(pc),-(sp)
	rts
w_task	dc.l	0
w_oalloc dc.l	0
w_ofree	dc.l	0
w_tab	dc.l	0
wrap_end:
mtwrap	dc.l	0

;------------------------------------------------------------------
; keyboard server: d0 = raw key code, bit 7 = released
hook_kbd:
	lea	KEYTAB,a0
	move.l	d1,-(sp)
	move.b	d0,d1
	and.b	#$7f,d1
	cmp.b	#$44,d1			; Return
	bne.s	.notret
	tst.b	d0
	bmi.s	.retup
	bsr.s	.amiga
	beq.s	.out
	st	kremap
	move.b	#$43,d0			; -> keypad Enter (big view toggle)
	bra.s	.out
.retup	tst.b	kremap
	beq.s	.out
	sf	kremap
	move.b	#$c3,d0
	bra.s	.out
.notret	cmp.b	#$10,d1			; Q
	bne.s	.out
	tst.b	d0
	bmi.s	.out
	bsr.s	.amiga
	beq.s	.out
	st	quitreq
.out	move.l	(sp)+,d1
	rts
.amiga	tst.b	$66(a0)			; left Amiga
	bne.s	.yes
	tst.b	$67(a0)			; right Amiga
	rts
.yes	moveq	#1,d1			; Z clear
	rts

;------------------------------------------------------------------
; menu input routine (task context): quit request?
hook_menuin:
	tst.b	quitreq
	bne.s	do_quit
	btst	#1,$dff00c		; the replaced instruction
	rts

; 2-player link waiting for the other Amiga (task context)
hook_serwait:
	tst.b	quitreq
	bne.s	do_quit
	btst	#6,$18(a6)		; the replaced instruction
	rts

;------------------------------------------------------------------
; back to the system (called in the game's task)
do_quit:
	sf	ingame
	sf	intitle
	sf	quitreq
	move.l	mtwrap(pc),d0		; stop recording: what the OS allocates
	beq.s	.nt			; for us from now on (copper lists of the
	move.l	d0,a0			; rebuilt display...) must stay
	clr.l	W_TASK(a0)
.nt
	move.l	DOSBASE,d0		; stop HackAB3D's music: it stops when
	beq.s	.nf			; the panel graphics file is opened
	move.l	d0,a6
	move.l	#panelname,d1
	move.l	#1005,d2
	jsr	-30(a6)			; Open
	tst.l	d0
	beq.s	.nf
	move.l	d0,d1
	jsr	-36(a6)			; Close
.nf	move.l	4.w,a6
	moveq	#4,d0
	lea	G+$2ad0,a1		; game's interrupt servers
	jsr	-174(a6)		; RemIntServer
	moveq	#3,d0
	lea	G+$2ae6,a1
	jsr	-174(a6)
	moveq	#4,d0
	lea	vblint(pc),a1
	jsr	-174(a6)
	lea	$dff000,a5
	move.w	#$000f,$96(a5)		; audio off
	move.w	#$0780,$9a(a5)
	move.w	#$0780,$9c(a5)
	moveq	#0,d0
	move.w	d0,$a8(a5)
	move.w	d0,$b8(a5)
	move.w	d0,$c8(a5)
	move.w	d0,$d8(a5)
	move.w	savint(pc),d0		; interrupts the OS had enabled
	or.w	#$c000,d0
	move.w	d0,$9a(a5)
	move.w	savdma(pc),d0		; DMA the OS had enabled (not audio)
	and.w	#$07f0,d0
	or.w	#$8200,d0
	move.w	d0,$96(a5)
	lea	gfxname(pc),a1		; system copper list + display
	moveq	#0,d0
	jsr	-552(a6)		; OpenLibrary
	tst.l	d0
	beq.s	.ng
	move.l	d0,a1
	move.l	38(a1),$80(a5)		; gb_copinit
	move.w	d0,$88(a5)
	jsr	-414(a6)		; CloseLibrary
.ng	lea	intname(pc),a1
	moveq	#0,d0
	jsr	-552(a6)
	tst.l	d0
	beq.s	.ni
	move.l	d0,a6
	jsr	-384(a6)		; RemakeDisplay
	move.l	a6,a1
	move.l	4.w,a6
	jsr	-414(a6)
.ni	bsr	mt_quit			; frees the game's and the patch's memory
	move.l	4.w,a6
	sf	ok
	clr.b	$127(a6)		; the game Forbid()s for every level
	jsr	-138(a6)		; Permit
	move.l	entrysp(pc),sp
	moveq	#0,d0
	rts

panelname	dc.b	"AB3D2:includes/panelraw",0
gfxname		dc.b	"graphics.library",0
intname		dc.b	"intuition.library",0
	even

;------------------------------------------------------------------
; big view: 96x79 chunky -> 288x237 at x=16, each pixel 3x3 with the
; checkerboard dither continued (chunky row r -> lines 3r-1..3r+1)
; a0 = chunky buffer, a4 = screen
do_big:
	movem.l	d0-d7/a0-a6,-(sp)
	lea	8(a0),a0
	move.l	fast(pc),a5
	moveq	#0,d7			; row
.row	lea	pairtab(pc),a3
	lea	BIGL(a5),a1
	moveq	#2,d6
.bank	moveq	#15,d5
.pp	move.l	(a0)+,d0
	move.w	(a3,d0.w*2),d1		; a0:b0
	move.l	(a0)+,d0
	move.w	(a3,d0.w*2),d2		; a1:b1
	move.w	d1,d3
	lsr.w	#8,d3			; a0
	move.w	d2,d4
	lsr.w	#8,d4			; a1
	move.b	d1,288(a1)		; odd lines:  b0 a0 b0 a1 b1 a1
	move.b	d3,289(a1)
	move.b	d1,290(a1)
	move.b	d4,291(a1)
	move.b	d2,292(a1)
	move.b	d4,293(a1)
	move.b	d3,(a1)+		; even lines: a0 b0 a0 b1 a1 b1
	move.b	d1,(a1)+
	move.b	d3,(a1)+
	move.b	d2,(a1)+
	move.b	d4,(a1)+
	move.b	d2,(a1)+
	dbf	d5,.pp
	addq.l	#4,a0
	dbf	d6,.bank
	lea	20(a0),a0
	; pens -> planar (two lines)
	lea	BIGL(a5),a1
	lea	BIGP(a5),a2
	move.l	fast(pc),a6
	add.l	#RPEN,a6
	moveq	#0,d0
	moveq	#2*36-1,d6
.grp	moveq	#0,d4
	moveq	#0,d5
	rept	8
	move.b	(a1)+,d0
	add.l	d4,d4
	add.l	d5,d5
	or.l	(a6,d0.w*8),d4
	or.l	4(a6,d0.w*8),d5
	endr
	move.b	d4,3*36(a2)
	lsr.l	#8,d4
	move.b	d4,2*36(a2)
	lsr.l	#8,d4
	move.b	d4,36(a2)
	lsr.l	#8,d4
	move.b	d4,(a2)
	move.b	d5,5*36(a2)
	lsr.w	#8,d5
	move.b	d5,4*36(a2)
	addq.l	#1,a2
	cmp.w	#36,d6			; after the first line: next block
	bne.s	.ng
	lea	5*36(a2),a2
.ng	dbf	d6,.grp
	; copy to lines 3r-1, 3r, 3r+1 (even lines from block 0, odd from 1)
	move.w	d7,d1
	mulu.w	#3,d1
	subq.w	#1,d1			; first line
	moveq	#2,d6
.ln	tst.w	d1
	bmi.s	.nl
	lea	BIGP(a5),a1
	btst	#0,d1
	beq.s	.ev
	lea	6*36(a1),a1
.ev	move.w	d1,d2
	mulu.w	#LINEB,d2
	lea	2(a4,d2.l),a2
	moveq	#5,d3
.pl	move.l	(a1)+,(a2)
	move.l	(a1)+,4(a2)
	move.l	(a1)+,8(a2)
	move.l	(a1)+,12(a2)
	move.l	(a1)+,16(a2)
	move.l	(a1)+,20(a2)
	move.l	(a1)+,24(a2)
	move.l	(a1)+,28(a2)
	move.l	(a1)+,32(a2)
	lea	40(a2),a2
	dbf	d3,.pl
.nl	addq.w	#1,d1
	dbf	d6,.ln
	addq.w	#1,d7
	cmp.w	#79,d7
	bne	.row
	movem.l	(sp)+,d0-d7/a0-a6
	rts

identmap
N	set	0
	rept	64
	dc.b	N
N	set	N+1
	endr
	even
