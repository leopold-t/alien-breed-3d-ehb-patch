; Title / menu screen (AGA: 7-plane picture + menu text in five 64px sprites
; with a per-line colour gradient) -> EHB.
;   picture: 128 colours -> 28 EHB base colours (+ half-brite), k-means at runtime
;   text:    drawn into the bitplanes with pens 1..3; their colours follow the
;            game's per-line gradient through our own copper list
; Static work is done when the game switches to the title copper list; a
; vertical-blank server keeps text, gradient, fades and blanking in sync.

TBRIGHT	equ	G+$49006		; game's fade level (0..256)
TPALSRC	equ	H1+$4dd4		; 128 x $00RRGGBB target palette
TBPLC0	equ	H1+$4ff2		; BPLCON0 value in the game's title list
TSPRL	equ	H1+$4ffc		; SPRxPT moves (5 text sprites)
TBPLL	equ	H1+$556c		; BPLxPT moves (7 planes, L/H order)
TLINEL	equ	H1+$55a8		; per-line colour blocks

;------------------------------------------------------------------
vbl_install:
	lea	vblint(pc),a1
	move.b	#2,8(a1)		; NT_INTERRUPT
	move.b	#-60,9(a1)
	lea	vblname(pc),a0
	move.l	a0,10(a1)
	lea	vbl_server(pc),a0
	move.l	a0,18(a1)
	moveq	#4,d0			; INTB_COPER (our lists kick it every frame)
	move.l	4.w,a6
	jsr	-168(a6)		; AddIntServer
	rts

;------------------------------------------------------------------
hook_title:
	movem.l	d0-d7/a0-a6,-(sp)
	sf	ingame
	sf	intitle
	tst.b	ok
	bne.s	.go
	bsr	ehb_init
	tst.b	ok
	beq	.orig
.go	bsr	t_mkcop
	move.w	#-1,tlastbr
	move.l	#-1,tplane		; force a full refresh from the VBL server
	move.w	#1,tstate
	bsr	t_sync
	move.l	tcop(pc),a0
	move.w	#$0200,TC_BPL0(a0)	; blank until the picture is converted
	move.l	a0,$dff080
	st	intitle
	movem.l	(sp)+,d0-d7/a0-a6
	rts
.orig	move.l	#TITLEL,$dff080
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; picture plane 0 address -> d0
t_planeptr:
	lea	TBPLL,a0
	move.w	6(a0),d0		; BPL1PTH value
	swap	d0
	move.w	2(a0),d0		; BPL1PTL value
	rts

; checksum of the 128 target colours -> d0
t_palsum:
	lea	TPALSRC,a0
	moveq	#0,d0
	moveq	#127,d1
.l	add.l	(a0)+,d0
	rol.l	#5,d0
	dbf	d1,.l
	rts

;------------------------------------------------------------------
; gather 8 pixel indices: a0 = column, a3 = plane offsets (long), d7 = planes-1
; a5 = SPREAD ; out d2 = pixels 0..3 (bytes 3..0), d3 = pixels 4..7
gidx:	moveq	#0,d2
	moveq	#0,d3
	moveq	#0,d6
	move.l	a3,a1
	move.w	d7,d5
.pl	move.l	(a1)+,d4
	moveq	#0,d0
	move.b	(a0,d4.l),d0
	move.l	(a5,d0.w*8),d1
	lsl.l	d6,d1
	or.l	d1,d2
	move.l	4(a5,d0.w*8),d1
	lsl.l	d6,d1
	or.l	d1,d3
	addq.w	#1,d6
	dbf	d5,.pl
	rts

;------------------------------------------------------------------
; refresh state machine, one step per vertical blank:
; 1 clear histogram, 2 histogram (16 sampled lines/step), 3 initial bases,
; 4 k-means iterations, 5 final map, 6 convert picture (16 lines/step)
t_step:
	move.w	tstate(pc),d0
	cmp.w	#1,d0
	bne.s	.s2
	move.l	fast(pc),a4
	lea	KMW(a4),a0
	moveq	#127,d0
.cw	clr.l	(a0)+
	dbf	d0,.cw
	clr.w	tsy
	move.w	#2,tstate
	rts
.s2	cmp.w	#2,d0
	bne.s	.s3
	bsr	t_hist
	add.w	#32,tsy
	cmp.w	#256,tsy
	bne	.r
	move.w	#3,tstate
.r	rts
.s3	cmp.w	#3,d0
	bne.s	.s4
	bsr	km_init
	move.w	#6,tit
	move.w	#4,tstate
	rts
.s4	cmp.w	#4,d0
	bne.s	.s5
	bsr	km_pens
	bsr	km_step
	subq.w	#1,tit
	bne	.r
	move.w	#5,tstate
	rts
.s5	cmp.w	#5,d0
	bne.s	.s6
	bsr	km_final
	clr.w	tsy
	move.w	#-1,tlastbr		; reload colours
	move.w	#6,tstate
	rts
.s6	move.w	tsy(pc),d6
	moveq	#15,d7
.pl	move.w	d7,-(sp)
	bsr	t_picline
	bsr	t_compose
	move.w	(sp)+,d7
	addq.w	#1,d6
	dbf	d7,.pl
	move.w	d6,tsy
	cmp.w	#256,d6
	bne	.r
	clr.w	tstate
	rts

; histogram of picture lines tsy..tsy+31, every 2nd line
t_hist:
	move.l	fast(pc),a5
	add.l	#SPREAD,a5
	lea	titoffs(pc),a3
	moveq	#6,d7
	move.l	tplane(pc),a2
	move.w	tsy(pc),d0
	mulu.w	#40,d0
	add.l	d0,a2
	moveq	#15,d0
	move.l	d0,a6			; line counter
.hl	moveq	#39,d0
	move.l	a2,a0
.hc	move.w	d0,-(sp)
	move.l	a0,-(sp)
	bsr	gidx
	move.l	(sp)+,a0
	move.l	fast(pc),a4
	lea	KMW(a4),a4
	moveq	#3,d0
	moveq	#0,d1
.h1	rol.l	#8,d2
	move.b	d2,d1
	and.b	#127,d1
	addq.l	#1,(a4,d1.w*4)
	rol.l	#8,d3
	move.b	d3,d1
	and.b	#127,d1
	addq.l	#1,(a4,d1.w*4)
	dbf	d0,.h1
	move.w	(sp)+,d0
	addq.l	#1,a0
	dbf	d0,.hc
	lea	80(a2),a2
	subq.l	#1,a6
	move.l	a6,d0
	bpl.s	.hl
	rts

; initial bases: the 28 heaviest colours
km_init:
	move.l	fast(pc),a4
	lea	SHTXT(a4),a1		; scratch copy of weights
	lea	KMW(a4),a0
	moveq	#127,d0
.cp	move.l	(a0)+,(a1)+
	dbf	d0,.cp
	lea	tbase(pc),a2
	clr.l	(a2)			; pens 0..3 black (1..3 are text pens)
	clr.l	4(a2)
	moveq	#4,d7
.ib	move.l	fast(pc),a4
	lea	SHTXT(a4),a1
	moveq	#-1,d3
	moveq	#0,d4			; best index
	moveq	#0,d0
.f	move.l	(a1,d0.w*4),d1
	cmp.l	d3,d1
	bgt.s	.take
.nf	addq.w	#1,d0
	cmp.w	#128,d0
	bne.s	.f
	bra.s	.got
.take	move.l	d1,d3
	move.w	d0,d4
	bra.s	.nf
.got	move.l	#-2,(a1,d4.w*4)
	lea	TPALSRC,a0
	move.l	(a0,d4.w*4),d0
	bsr	rgb24to12
	move.w	d0,(a2,d7.w*2)
	addq.w	#1,d7
	cmp.w	#32,d7
	bne.s	.ib
	rts

; final map -> RTIT
km_final:
	bsr	km_pens
	lea	tmap(pc),a2
	lea	TPALSRC,a3
	moveq	#0,d7
.m	move.l	(a3)+,d0
	bsr	km_near
	move.b	d3,(a2)+
	addq.w	#1,d7
	cmp.w	#128,d7
	bne.s	.m
	lea	tmap(pc),a0
	move.l	fast(pc),a1
	add.l	#RTIT,a1
	moveq	#127,d7
	bra	mk_rtab

; $00RRGGBB -> $0RGB (rounded)
rgb24to12:
	moveq	#0,d1
	moveq	#2,d2
.c	moveq	#0,d3
	move.b	d0,d3
	add.w	#8,d3
	divu.w	#17,d3
	cmp.w	#15,d3
	ble.s	.ok
	moveq	#15,d3
.ok	ror.w	#4,d1
	or.w	d3,d1
	lsr.l	#8,d0
	dbf	d2,.c
	ror.w	#8,d1			; -> $0RGB
	move.w	d1,d0
	rts

; pen colours (8 bit) of the current bases -> tpen (64 x 3 words)
km_pens:
	lea	tbase(pc),a0
	lea	tpen(pc),a1
	moveq	#0,d7
.p	move.w	(a0,d7.w*2),d0
	moveq	#2,d2
	moveq	#8,d3
.c	move.w	d0,d1
	lsr.w	d3,d1
	and.w	#15,d1
	move.w	d1,d4
	mulu.w	#17,d1
	move.w	d1,(a1)+		; full
	lsr.w	#1,d4
	mulu.w	#17,d4
	move.w	d4,32*6-2(a1)		; half (pen + 32)
	subq.w	#4,d3
	dbf	d2,.c
	addq.w	#1,d7
	cmp.w	#32,d7
	bne.s	.p
	; text pens never used for the picture
	lea	tpen(pc),a1
	move.w	#4000,d0
	moveq	#2,d1
.x	move.w	d0,6(a1)
	move.w	d0,8(a1)
	move.w	d0,10(a1)
	move.w	d0,32*6+6(a1)
	move.w	d0,32*6+8(a1)
	move.w	d0,32*6+10(a1)
	addq.l	#6,a1
	dbf	d1,.x
	rts

; d0 = $00RRGGBB -> d3 = nearest pen (uses d1,d2,d4-d6,a0,a1)
km_near:
	moveq	#0,d4
	move.b	d0,d4			; b
	lsr.l	#8,d0
	moveq	#0,d5
	move.b	d0,d5			; g
	lsr.l	#8,d0
	and.w	#$ff,d0			; r
	lea	tpen(pc),a0
	move.l	#$7fffffff,d6
	moveq	#0,d1			; pen
.l	move.w	(a0)+,d2
	sub.w	d0,d2
	muls.w	d2,d2
	move.l	d2,a1
	move.w	(a0)+,d2
	sub.w	d5,d2
	muls.w	d2,d2
	add.l	d2,a1
	move.w	(a0)+,d2
	sub.w	d4,d2
	muls.w	d2,d2
	add.l	a1,d2
	cmp.l	d6,d2
	bge.s	.n
	move.l	d2,d6
	move.w	d1,d3
.n	addq.w	#1,d1
	cmp.w	#64,d1
	bne.s	.l
	rts

; one k-means update of bases 4..31
km_step:
	move.l	fast(pc),a4
	lea	KMACC(a4),a2
	moveq	#32*4-1,d0
.cl	clr.l	(a2)+
	dbf	d0,.cl
	moveq	#0,d7
.c	move.l	fast(pc),a4
	lea	KMW(a4),a2
	move.l	(a2,d7.w*4),d6		; weight
	beq	.nx
	lea	TPALSRC,a2
	move.l	(a2,d7.w*4),d0
	move.l	d6,-(sp)
	bsr	km_near
	move.l	(sp)+,d6
	lea	TPALSRC,a2
	move.l	(a2,d7.w*4),d0
	moveq	#0,d4
	move.b	d0,d4			; b
	lsr.l	#8,d0
	moveq	#0,d5
	move.b	d0,d5			; g
	lsr.l	#8,d0
	and.l	#$ff,d0			; r
	move.w	d3,d1
	and.w	#31,d1
	cmp.w	#4,d1
	blt.s	.nx			; black / text pens: fixed
	cmp.w	#32,d3
	blt.s	.full
	add.l	d0,d0
	add.l	d5,d5
	add.l	d4,d4
.full	move.l	fast(pc),a4
	lea	KMACC(a4),a2
	lsl.w	#4,d1
	add.w	d1,a2
	mulu.l	d6,d0
	add.l	d0,(a2)+
	mulu.l	d6,d5
	add.l	d5,(a2)+
	mulu.l	d6,d4
	add.l	d4,(a2)+
	add.l	d6,(a2)
.nx	addq.w	#1,d7
	cmp.w	#128,d7
	bne	.c
	; new bases
	move.l	fast(pc),a4
	lea	KMACC+4*16(a4),a2
	lea	tbase+8(pc),a3
	moveq	#4,d7
.b	move.l	12(a2),d6
	beq.s	.keep
	moveq	#0,d1
	moveq	#2,d2
.cc	move.l	(a2)+,d0
	divu.l	d6,d0
	add.l	#8,d0
	divu.l	#17,d0
	cmp.l	#15,d0
	ble.s	.ok
	moveq	#15,d0
.ok	lsl.w	#4,d1
	or.w	d0,d1
	dbf	d2,.cc
	move.w	d1,(a3)
	addq.l	#4,a2
	bra.s	.nb
.keep	lea	16(a2),a2
.nb	addq.l	#2,a3
	addq.w	#1,d7
	cmp.w	#32,d7
	bne.s	.b
	rts

;------------------------------------------------------------------
; picture -> PIC (EHB pens, interleaved) + line checksums
t_picture:
	moveq	#0,d6
.l	move.w	d6,-(sp)
	bsr	t_picline
	move.w	(sp)+,d6
	addq.w	#1,d6
	cmp.w	#256,d6
	bne.s	.l
	rts

; d6 = line ; converts one picture line and stores its checksum
t_picline:
	movem.l	d6-d7,-(sp)
	move.w	d6,d0
	bsr	t_linesum
	move.l	fast(pc),a4
	lea	PICSUM(a4),a4
	move.l	d1,(a4,d6.w*4)
	move.l	tplane(pc),a0
	move.w	d6,d0
	mulu.w	#40,d0
	add.l	d0,a0
	move.l	fast(pc),a4
	add.l	#PIC,a4
	move.w	d6,d0
	mulu.w	#LINEB,d0
	add.l	d0,a4
	move.l	fast(pc),a5
	add.l	#SPREAD,a5
	move.l	fast(pc),a6
	add.l	#RTIT,a6
	lea	titoffs(pc),a3
	moveq	#6,d7
	moveq	#39,d0
.c	move.w	d0,-(sp)
	bsr	cv8
	move.w	(sp)+,d0
	addq.l	#1,a0
	addq.l	#1,a4
	dbf	d0,.c
	movem.l	(sp)+,d6-d7
	rts

; d0 = line -> d1 = checksum of the 7 source planes (uses d2,a0,a1)
t_linesum:
	move.l	tplane(pc),a0
	mulu.w	#40,d0
	add.l	d0,a0
	moveq	#0,d1
	moveq	#6,d2
.p	move.l	a0,a1
	rept	10
	add.l	(a1)+,d1
	rol.l	#3,d1
	endr
	add.l	#$2800,a0
	dbf	d2,.p
	rts

;------------------------------------------------------------------
; compose line d6: picture & ~textmask | text (pens 1..3) -> screen 0
; also refreshes the text shadow. preserves d6.
t_compose:
	movem.l	d6/a2-a6,-(sp)
	move.l	fast(pc),a2
	add.l	#PIC,a2
	move.w	d6,d0
	mulu.w	#LINEB,d0
	add.l	d0,a2			; picture line
	move.l	scr(pc),a3
	add.l	d0,a3			; screen line
	move.l	fast(pc),a6
	add.l	#SHTXT,a6
	move.w	d6,d0
	mulu.w	#80,d0
	add.l	d0,a6			; shadow line
	move.w	d6,d5
	lsl.w	#4,d5			; line * 16
	lea	TSPRL,a5
	moveq	#4,d7			; sprites
.s	move.l	a5,a0
	bsr	t_sprline
	move.l	a0,a4
	move.l	(a4),(a6)+
	move.l	4(a4),(a6)+
	move.l	8(a4),(a6)+
	move.l	12(a4),(a6)+
	moveq	#1,d4
.k	move.l	(a4),d0			; A
	move.l	8(a4),d1		; B
	move.l	d0,d2
	or.l	d1,d2
	not.l	d2			; ~mask
	move.l	(a2),d3
	and.l	d2,d3
	or.l	d0,d3
	move.l	d3,(a3)
	move.l	40(a2),d3
	and.l	d2,d3
	or.l	d1,d3
	move.l	d3,40(a3)
	move.l	80(a2),d3
	and.l	d2,d3
	move.l	d3,80(a3)
	move.l	120(a2),d3
	and.l	d2,d3
	move.l	d3,120(a3)
	move.l	160(a2),d3
	and.l	d2,d3
	move.l	d3,160(a3)
	move.l	200(a2),d3
	and.l	d2,d3
	move.l	d3,200(a3)
	addq.l	#4,a4
	addq.l	#4,a2
	addq.l	#4,a3
	dbf	d4,.k
	addq.l	#8,a5
	dbf	d7,.s
	movem.l	(sp)+,d6/a2-a6
	rts

; text changed on line d6? (Z clear = changed)
t_txtdirty:
	move.l	fast(pc),a1
	add.l	#SHTXT,a1
	move.w	d6,d0
	mulu.w	#80,d0
	add.l	d0,a1
	move.w	d6,d5
	lsl.w	#4,d5
	lea	TSPRL,a2
	moveq	#4,d7
.s	move.l	a2,a0
	bsr	t_sprline
	cmpm.l	(a0)+,(a1)+
	bne.s	.d
	cmpm.l	(a0)+,(a1)+
	bne.s	.d
	cmpm.l	(a0)+,(a1)+
	bne.s	.d
	cmpm.l	(a0)+,(a1)+
	bne.s	.d
	addq.l	#8,a2
	dbf	d7,.s
.d	rts

; a0 = SPRxPT move pair in the game list, d6 = screen line
; -> a0 = 16 bytes of sprite data for that line (or zeros). uses d0-d2
t_sprline:
	tst.b	tspron
	beq.s	.none
	move.w	6(a0),d0
	swap	d0
	move.w	2(a0),d0
	move.l	d0,a0			; sprite: POS, CTL, data...
	move.w	(a0),d1
	lsr.w	#8,d1			; VSTART low
	move.w	8(a0),d0		; CTL (64 bit wide sprite: 2nd word at +8)
	btst	#2,d0
	beq.s	.v1
	bset	#8,d1
.v1	move.w	d0,d2
	lsr.w	#8,d2			; VSTOP low
	btst	#1,d0
	beq.s	.v2
	bset	#8,d2
.v2	move.w	d6,d0
	add.w	#$2c,d0			; beam line
	cmp.w	d1,d0
	blt.s	.none
	cmp.w	d2,d0
	bge.s	.none
	sub.w	d1,d0
	lsl.w	#4,d0
	lea	16(a0,d0.w),a0
	rts
.none	lea	zero16(pc),a0
	rts

;------------------------------------------------------------------
; our title copper list
TC_COLS	equ	(15+16)*4		; offset of the first colour move
t_mkcop:
	move.l	tcop(pc),a1
	lea	tctmpl(pc),a2
	moveq	#15-1,d0
.t	move.l	(a2)+,(a1)+
	dbf	d0,.t
	bsr	put_sprblank
	move.w	#$180,d1
	moveq	#31,d0
.c	move.w	d1,(a1)+
	clr.w	(a1)+
	addq.w	#2,d1
	dbf	d0,.c
	move.l	scr(pc),d0
	move.w	#$e0,d1
	moveq	#5,d7
.bp	swap	d0
	move.w	d1,(a1)+
	move.w	d0,(a1)+
	addq.w	#2,d1
	swap	d0
	move.w	d1,(a1)+
	move.w	d0,(a1)+
	addq.w	#2,d1
	add.l	#40,d0
	dbf	d7,.bp
	move.l	a1,tclines
	moveq	#0,d6
.ln	cmp.w	#256-$2c,d6
	bne.s	.nw
	move.l	#$ffdffffe,(a1)+
.nw	move.w	d6,d0
	add.w	#$2c,d0
	lsl.w	#8,d0
	or.w	#$07,d0
	move.w	d0,(a1)+
	move.w	#$fffe,(a1)+
	move.l	#$01820000,(a1)+
	move.l	#$01840000,(a1)+
	move.l	#$01860000,(a1)+
	addq.w	#1,d6
	cmp.w	#256,d6
	bne.s	.ln
	move.l	#$fffffffe,(a1)+
	rts

tctmpl:	dc.w	$01fe,$0000
	dc.w	$009c,$8010		; same interrupt kick as the game's title list
	dc.w	$01fc,$0000
	dc.w	$0106,$0000
	dc.w	$010c,$0011
	dc.w	$008e,$2c81
	dc.w	$0090,$2cc1
	dc.w	$0092,$0038
	dc.w	$0094,$00d0
TC_BPL0	equ	9*4+2
	dc.w	$0100,$6200
	dc.w	$0102,$0000
	dc.w	$0104,$0024
	dc.w	$0108,LINEB-40
	dc.w	$010a,LINEB-40
	dc.w	$01fe,$0000

; colours (fade level), blanking and per-line text gradient -> our list
t_sync:
	move.w	$dff002,d0
	and.w	#$0220,d0
	cmp.w	#$0220,d0
	seq	tspron
	move.l	tcop(pc),a1
	move.w	TBPLC0,d0
	and.w	#$7000,d0
	beq.s	.blank
	move.w	#$6200,TC_BPL0(a1)
	bra.s	.br
.blank	move.w	#$0200,TC_BPL0(a1)
.br	move.w	TBRIGHT,d7
	cmp.w	#256,d7
	bls.s	.b1
	move.w	#256,d7
.b1	cmp.w	tlastbr(pc),d7
	beq.s	.lines
	move.w	d7,tlastbr
	lea	tbase(pc),a0
	lea	TC_COLS+2(a1),a2
	moveq	#31,d6
.cl	move.w	(a0)+,d0
	moveq	#0,d1
	moveq	#2,d2
	moveq	#8,d3
.cc	move.w	d0,d4
	lsr.w	d3,d4
	and.w	#15,d4
	mulu.w	d7,d4
	lsr.w	#8,d4
	lsl.w	#4,d1
	or.w	d4,d1
	subq.w	#4,d3
	dbf	d2,.cc
	move.w	d1,(a2)
	addq.l	#4,a2
	dbf	d6,.cl
.lines	; parse the game's per-line blocks: WAIT ($xx01) ... WAIT ($xxdf)
	lea	TLINEL,a0
	move.l	tclines(pc),a2
	moveq	#0,d6
.blk	move.l	(a0)+,d0
	cmp.l	#$fffffffe,d0
	beq.s	.done
	swap	d0
	btst	#0,d0
	beq.s	.blk			; skip until a WAIT
	and.w	#$ff,d0
	cmp.w	#$01,d0
	bne.s	.blk
.mv	move.l	(a0)+,d0
	swap	d0
	btst	#0,d0
	bne.s	.eob
	swap	d0
	move.l	d0,d1
	swap	d1
	cmp.w	#$182,d1
	bne.s	.m2
	move.w	d0,6(a2)
	bra.s	.mv
.m2	cmp.w	#$184,d1
	bne.s	.m3
	move.w	d0,10(a2)
	bra.s	.mv
.m3	cmp.w	#$186,d1
	bne.s	.mv
	move.w	d0,14(a2)
	bra.s	.mv
.eob	lea	16(a2),a2
	cmp.w	#256-$2c-1,d6
	bne.s	.nw
	addq.l	#4,a2			; skip our $ffdf wait
.nw	addq.w	#1,d6
	cmp.w	#256,d6
	bne.s	.blk
.done	rts

;------------------------------------------------------------------
vbl_server:
	movem.l	d2-d7/a2-a6,-(sp)
	ifd	TIMING
	addq.l	#1,vblcnt
	endif
	tst.b	intitle
	beq	.out
	bsr	t_sync
	bsr	t_planeptr
	cmp.l	tplane(pc),d0
	beq.s	.pp
	move.l	d0,tplane
	move.w	#1,tstate
.pp	bsr	t_palsum
	cmp.l	tpalsum(pc),d0
	beq.s	.ps
	move.l	d0,tpalsum
	move.w	#1,tstate
.ps	tst.l	tplane
	beq.s	.blank
	tst.w	tstate
	beq.s	.run
	bsr	t_step
	tst.w	tstate
	beq.s	.out
.blank	move.l	tcop(pc),a0
	move.w	#$0200,TC_BPL0(a0)
	bra.s	.out
.run	; text: 32 lines per frame
	move.w	ttline(pc),d6
	moveq	#31,d7
.t	move.w	d7,-(sp)
	bsr	t_txtdirty
	beq.s	.tc
	bsr	t_compose
.tc	move.w	(sp)+,d7
	addq.w	#1,d6
	and.w	#255,d6
	dbf	d7,.t
	move.w	d6,ttline
	; picture: 8 lines per frame
	move.w	tpline(pc),d6
	moveq	#7,d7
.p	move.w	d7,-(sp)
	move.w	d6,d0
	bsr	t_linesum
	move.l	fast(pc),a4
	lea	PICSUM(a4),a4
	cmp.l	(a4,d6.w*4),d1
	beq.s	.pc
	move.w	#1,tstate		; picture changed: redo palette + picture
	addq.l	#2,sp
	bra.s	.out
.pc	move.w	(sp)+,d7
	addq.w	#1,d6
	and.w	#255,d6
	dbf	d7,.p
	move.w	d6,tpline
.out	movem.l	(sp)+,d2-d7/a2-a6
	moveq	#0,d0
	rts

;------------------------------------------------------------------
	cnop	0,4
vblint	ds.b	22
vblname	dc.b	"ab3d ehb",0
	even
tplane	dc.l	0
tclines	dc.l	0
tlastbr	dc.w	0
tstate	dc.w	0
tsy	dc.w	0
tit	dc.w	0
tpalsum	dc.l	0
ttline	dc.w	0
tpline	dc.w	0
tbase	ds.w	32
tpen	ds.w	64*3
tmap	ds.b	128
tspron	dc.b	0
	even
