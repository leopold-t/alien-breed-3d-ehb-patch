; Alien Breed 3D (AGA) -> EHB display for OCS/ECS + 68020
; This code is appended to hunk 0 of the game executable by abpatch.py.
; Assembled twice with different ORG/H1 values so the patcher can find the
; relocations (all absolute references are 32-bit).
;
; ORG  = load address of this code (H0 base + original hunk 0 length)
; H0LEN= original hunk 0 length
; H1   = hunk 1 base
	machine	68020

G	equ	ORG-H0LEN		; hunk 0 base

; --- game addresses (hunk 0 offsets / hunk 1 offsets) ---
G_BUF0	equ	G+$5dd40		; chunky buffer pointers
SPRL	equ	H1+$8e50		; SPRxPT moves in the game copper list
PANL	equ	H1+$97f2		; BPL2PTH.. moves (panel)
PAN1	equ	H1+$983e		; BPL1PTH move (panel)
MENUL	equ	H1+$9984
TITLEL	equ	H1+$4fd4

LINEB	equ	240			; 6 interleaved planes x 40 bytes
SCRSZ	equ	LINEB*256
COPSZ	equ	512
PANY	equ	168			; first panel line on screen
PANSTEP	equ	22			; panel lines checked per frame
SPRSTEP	equ	40			; frame lines checked per frame (per side)
PANH	equ	88
SPRY	equ	8			; first frame-sprite line
SPRH	equ	160
TCOPSZ	equ	5120			; title copper list
CHIPSZ	equ	SCRSZ*2+COPSZ*2+TCOPSZ+16+16

; fast memory layout
T01	equ	0
T23	equ	T01+16384
T45	equ	T23+16384
SPREAD	equ	T45+16384		; 256 x 8
RPAN	equ	SPREAD+2048		; 256 x 8
RSPR	equ	RPAN+2048		; 16 x 8
SHPAN	equ	RSPR+128		; panel shadow 88 x 320
SHSPR	equ	SHPAN+PANH*320		; sprite shadow 2 sides x 160 lines x 36
RTIT	equ	SHSPR+2*SPRH*36		; title picture map 128 x 8
PIC	equ	RTIT+1024		; title picture as EHB (interleaved, no text)
PICSUM	equ	PIC+SCRSZ		; checksum per picture line
SHTXT	equ	PICSUM+256*4		; text sprite shadow 256 x 80
KMW	equ	SHTXT+256*80		; k-means: weights 128 x 4
KMACC	equ	KMW+128*4		; accumulators 32 x 16
RPEN	equ	KMACC+32*16		; pen -> R table, 64 x 8 (big view)
BIGL	equ	RPEN+64*8		; big view: two pen lines of 288
BIGP	equ	BIGL+2*288		; big view: two planar lines (6 x 36)
FASTSZ	equ	BIGP+2*6*36

	org	ORG

;------------------------------------------------------------------
; entry points (called from patched game code)
;------------------------------------------------------------------
	jmp	hook_init		; +0  replaces move.l #2,d1 before 1st chunky AllocMem
	jmp	hook_show		; +6  replaces move.l d0,$dff084 (buffer swap)
	jmp	hook_game		; +12 replaces move.l #$8dac,$dff080
	jmp	hook_menu		; +18 replaces move.l #$9984,$dff080
	jmp	hook_title		; +24 replaces move.l #$4fd4,$dff080
	jmp	hook_entry		; +30 replaces move.w (a0)+,$2a14 at program start
	jmp	hook_kbd		; +36 replaces lea $6434,a0 in the keyboard server
	jmp	hook_menuin		; +42 replaces btst #1,$dff00c in the menu input routine
	jmp	hook_serwait		; +48 replaces btst #6,$18(a6) (2-player link: wait for a byte)

;------------------------------------------------------------------
hook_init:
	movem.l	d0/d2-d7/a0-a6,-(sp)
	tst.b	ok
	bne.s	.done
	bsr	ehb_init
.done	movem.l	(sp)+,d0/d2-d7/a0-a6
	moveq	#0,d1			; chunky buffers: any memory (fast if present)
	rts

ehb_init:
	move.l	4.w,a6
	move.l	#CHIPSZ,d0
	move.l	#$10002,d1		; MEMF_CHIP|MEMF_CLEAR
	jsr	-198(a6)
	tst.l	d0
	beq	.fail
	move.l	d0,chipraw
	add.l	#7,d0
	and.b	#$f8,d0
	move.l	d0,scr
	add.l	#SCRSZ,d0
	move.l	d0,scr+4
	add.l	#SCRSZ,d0
	move.l	d0,cop
	add.l	#COPSZ,d0
	move.l	d0,cop+4
	add.l	#COPSZ,d0
	move.l	d0,tcop
	add.l	#TCOPSZ,d0
	move.l	d0,blank		; empty sprite (chip, cleared)
	move.l	#FASTSZ,d0
	move.l	#$10000,d1		; MEMF_ANY|MEMF_CLEAR
	jsr	-198(a6)
	tst.l	d0
	beq	.fail
	move.l	d0,fast

	bsr	mk_c2ptab
	bsr	mk_spread
	lea	panmap(pc),a0
	move.l	fast(pc),a1
	add.l	#RPAN,a1
	move.w	#255,d7
	bsr	mk_rtab
	lea	sprmap(pc),a0
	move.l	fast(pc),a1
	add.l	#RSPR,a1
	moveq	#15,d7
	bsr	mk_rtab
	move.l	scr(pc),a0
	move.l	cop(pc),a1
	bsr	mk_cop
	move.l	scr+4(pc),a0
	move.l	cop+4(pc),a1
	bsr	mk_cop
	lea	identmap(pc),a0
	move.l	fast(pc),a1
	add.l	#RPEN,a1
	moveq	#63,d7
	bsr	mk_rtab
	bsr	vbl_install
	st	ok
.fail	rts

; c2p tables: T01[c] = (a0 b0)<<16 | (a1 b1), T23, T45   (pair a,b = pens)
mk_c2ptab:
	lea	pairtab(pc),a0
	move.l	fast(pc),a1		; T0123
	lea	T45(a1),a3
	move.w	#4095,d7
.l	moveq	#0,d0
	moveq	#0,d1
	move.b	(a0)+,d0		; a
	move.b	(a0)+,d1		; b
	moveq	#0,d2
	moveq	#0,d6			; plane
.p	lsl.l	#8,d2
	btst	d6,d0
	beq.s	.1
	addq.l	#2,d2
.1	btst	d6,d1
	beq.s	.2
	addq.l	#1,d2
.2	addq.w	#1,d6
	cmp.w	#4,d6
	bne.s	.p
	move.l	d2,(a1)+
	moveq	#0,d2
	btst	#4,d0
	beq.s	.3
	bset	#17,d2
.3	btst	#4,d1
	beq.s	.4
	bset	#16,d2
.4	btst	#5,d0
	beq.s	.5
	bset	#1,d2
.5	btst	#5,d1
	beq.s	.6
	bset	#0,d2
.6	move.l	d2,(a3)+
	dbf	d7,.l
	rts

; SPREAD[b]: hi long bytes3..0 = bits 7..4 of b, lo long = bits 3..0
mk_spread:
	move.l	fast(pc),a1
	add.l	#SPREAD,a1
	moveq	#0,d0
.l	moveq	#0,d2
	moveq	#7,d3
.b	lsl.l	#8,d2
	btst	d3,d0
	beq.s	.z
	addq.l	#1,d2
.z	cmp.w	#4,d3
	bne.s	.n
	move.l	d2,(a1)+
	moveq	#0,d2
.n	dbf	d3,.b
	move.l	d2,(a1)+
	addq.w	#1,d0
	cmp.w	#256,d0
	bne.s	.l
	rts

; R table: for index i -> pen = map[i]; R0 = p0<<24|p1<<16|p2<<8|p3 ; R1 = p4<<8|p5
; a0 = map, a1 = out, d7 = count-1
mk_rtab:
.l	moveq	#0,d0
	move.b	(a0)+,d0
	bsr.s	pen2r
	move.l	d2,(a1)+
	move.l	d3,(a1)+
	dbf	d7,.l
	rts
; d0 = pen -> d2,d3 (uses d1)
pen2r:	moveq	#0,d2
	moveq	#0,d3
	moveq	#0,d1
.b	lsl.l	#8,d2
	btst	d1,d0
	beq.s	.z
	addq.l	#1,d2
.z	addq.w	#1,d1
	cmp.w	#4,d1
	bne.s	.b
	btst	#4,d0
	beq.s	.y
	move.w	#$100,d3
.y	btst	#5,d0
	beq.s	.x
	addq.w	#1,d3
.x	rts

; copper list for screen a0 at a1 (chip)
mk_cop:	lea	coptmpl(pc),a2
.c	move.l	(a2)+,d0
	cmp.l	#-1,d0
	beq.s	.cols
	move.l	d0,(a1)+
	bra.s	.c
.cols	bsr	put_sprblank
	lea	paltab(pc),a2
	move.w	#$180,d1
	moveq	#31,d7
.cl	move.w	d1,(a1)+
	move.w	(a2)+,(a1)+
	addq.w	#2,d1
	dbf	d7,.cl
	move.l	a0,d0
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
	move.l	#$1001ff00,(a1)+
	move.l	#$009c0011,(a1)+
	move.l	#$fffffffe,(a1)+
	rts

; 8 sprite pointers -> empty sprite (a1 = list position)
put_sprblank:
	move.l	blank(pc),d0
	move.w	#$120,d1
	moveq	#7,d2
.s	swap	d0
	move.w	d1,(a1)+
	move.w	d0,(a1)+
	addq.w	#2,d1
	swap	d0
	move.w	d1,(a1)+
	move.w	d0,(a1)+
	addq.w	#2,d1
	dbf	d2,.s
	rts

coptmpl:
	dc.w	$01fe,$0000
	dc.w	$009c,$8011		; same interrupt kick as the game list
	dc.w	$01fc,$0000		; FMODE (AGA only)
	dc.w	$0106,$0000		; BPLCON3
	dc.w	$010c,$0011		; BPLCON4 (AGA only)
	dc.w	$008e,$2c81
	dc.w	$0090,$2cc1
	dc.w	$0092,$0038
	dc.w	$0094,$00d0
	dc.w	$0100,$6200		; 6 planes lores = EHB
	dc.w	$0102,$0000
	dc.w	$0104,$0024
	dc.w	$0108,LINEB-40
	dc.w	$010a,LINEB-40
	dc.l	-1

;------------------------------------------------------------------
hook_game:				; game starts: our list on, redraw all
	movem.l	d0-d7/a0-a6,-(sp)
	tst.b	ok
	beq.s	.orig
	st	ingame
	sf	intitle
	bsr	reset_shadow
	bsr	clear_screens		; (title used screen 0)
	sf	bigmode
	move.w	front(pc),d0
	lea	cop(pc),a0
	move.l	(a0,d0.w),$dff080
	movem.l	(sp)+,d0-d7/a0-a6
	rts
.orig	move.l	#H1+$8dac,$dff080
	movem.l	(sp)+,d0-d7/a0-a6
	rts

hook_menu:
	sf	ingame
	sf	intitle
	move.l	#MENUL,$dff080
	rts

clear_screens:
	move.l	scr(pc),a0
	move.w	#SCRSZ*2/16-1,d0
	moveq	#0,d1
.clr	move.l	d1,(a0)+
	move.l	d1,(a0)+
	move.l	d1,(a0)+
	move.l	d1,(a0)+
	dbf	d0,.clr
	rts

reset_shadow:				; invalidate shadows -> full redraw
	st	fullchk
	move.l	fast(pc),a0
	add.l	#SHPAN,a0
	move.w	#(PANH*320+2*SPRH*36)/4-1,d0
	moveq	#-1,d1
.l	move.l	d1,(a0)+
	dbf	d0,.l
	rts

;------------------------------------------------------------------
; d0 = chunky buffer that the game wants to show
hook_show:
	movem.l	d0-d7/a0-a6,-(sp)
	tst.b	ingame
	beq	.out
	move.l	d0,a0
	move.l	a0,curbuf
	move.w	front(pc),d1
	eor.w	#4,d1
	lea	scr(pc),a4
	move.l	(a4,d1.w),a4
	tst.b	quitreq
	bne	do_quit
	cmp.w	#$0106,400(a0)		; normal view? (big view rows end in WAITs)
	sne	d2
	cmp.b	bigmode(pc),d2
	beq.s	.same
	move.b	d2,bigmode		; view changed: clear, redraw frame/panel later
	movem.l	a0/a4,-(sp)
	bsr	clear_screens
	bsr	reset_shadow
	movem.l	(sp)+,a0/a4
.same	tst.b	bigmode
	beq.s	.normal
	bsr	do_big
	bra	.flip
.normal
	ifd	TIMING
	bsr	tstamp
	move.l	d0,t_start
	endif
	bsr	do_c2p
	ifd	TIMING
	bsr	tstamp
	sub.l	t_start(pc),d0
	move.l	d0,t_c2p
	endif
	bsr	upd_panel
	bsr	upd_sprites
	ifd	TIMING
	bsr	tstamp
	sub.l	t_start(pc),d0
	move.l	d0,t_all
	endif
.flip	move.w	front(pc),d1
	eor.w	#4,d1
	move.w	d1,front
	lea	cop(pc),a0
	move.l	(a0,d1.w),$dff080
.out	movem.l	(sp)+,d0-d7/a0-a6
	rts

;------------------------------------------------------------------
; chunky (copper-move format) -> EHB, 2x2 checkerboard dither
; a0 = chunky buffer, a4 = screen
SWAPB	macro
	move.l	\1,d0
	and.l	d7,d0
	eor.l	d0,\1
	lsr.l	#1,\1
	add.l	d0,d0
	or.l	d0,\1
	endm
PIXA	macro				; pixel into the planes 0-3 (\1) and 4-5 (d3) accumulators
	move.l	(a0)+,d0
	lsl.l	#2,\1
	or.l	(a1,d0.w*4),\1
	lsl.l	#2,d3
	or.l	(a3,d0.w*4),d3
	endm
; T0123[c] = planes 0..3 as 2-bit fields (a,b) in bytes 3..0, T45[c] = planes 4/5
; in the high/low word. 4 pixels fill a byte per plane, 8 pixels a word.
do_c2p:
	lea	8(a0),a0		; chunky row k -> lines 2k,2k+1; row 79 is never shown on AGA
	addq.l	#8,a4			; x = 64
	move.l	fast(pc),a1
	lea	T45(a1),a3
	move.l	#$55555555,d7
	moveq	#79-1,d6
.row	move.l	#$00020003,d5		; banks-1 : groups-1
.grp	move.l	(a0)+,d0
	move.l	(a1,d0.w*4),d1
	move.l	(a3,d0.w*4),d3
	PIXA	d1
	PIXA	d1
	PIXA	d1
	move.l	(a0)+,d0
	move.l	(a1,d0.w*4),d2
	lsl.l	#2,d3
	or.l	(a3,d0.w*4),d3
	PIXA	d2
	PIXA	d2
	PIXA	d2
	; d1 = P0 P1 P2 P3 (pixels 0-3), d2 = same for pixels 4-7 -> d4 = P0:P2, d2 = P1:P3
	move.l	d2,d4
	lsr.l	#8,d4
	move.l	d4,d0
	eor.l	d1,d0
	and.l	#$ff00ff00,d0
	eor.l	d0,d4
	lsl.l	#8,d1
	move.l	d2,d0
	eor.l	d1,d0
	and.l	#$ff00ff00,d0
	eor.l	d0,d2
	move.w	d4,80(a4)
	move.w	d2,120(a4)
	move.w	d3,200(a4)
	swap	d4
	swap	d2
	swap	d3
	move.w	d4,(a4)
	move.w	d2,40(a4)
	move.w	d3,160(a4)
	ifnd	NOODD
	SWAPB	d4
	SWAPB	d2
	SWAPB	d3
	move.w	d4,LINEB(a4)
	move.w	d2,LINEB+40(a4)
	move.w	d3,LINEB+160(a4)
	swap	d4
	swap	d2
	swap	d3
	move.w	d4,LINEB+80(a4)
	move.w	d2,LINEB+120(a4)
	move.w	d3,LINEB+200(a4)
	endif
	addq.l	#2,a4
	dbf	d5,.grp
	addq.l	#4,a0			; skip BPLCON3 move
	move.w	#3,d5
	swap	d5
	dbf	d5,.next
	lea	20(a0),a0
	lea	2*LINEB-24(a4),a4
	dbf	d6,.row
	rts
.next	swap	d5
	bra	.grp

;------------------------------------------------------------------
; 8 pixels from N planar bytes -> 6 EHB plane bytes
; a0 = source column, a3 = plane offsets (words), d7 = planes-1
; a5 = SPREAD, a6 = R table ; out: bytes written to a4 (plane stride 40)
; trashes d0-d6, a1
cv8:
	moveq	#0,d2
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
	moveq	#0,d4
	moveq	#0,d5
	moveq	#3,d6
.p1	rol.l	#8,d2
	moveq	#0,d0
	move.b	d2,d0
	add.l	d4,d4
	add.l	d5,d5
	or.l	(a6,d0.w*8),d4
	or.l	4(a6,d0.w*8),d5
	dbf	d6,.p1
	moveq	#3,d6
.p2	rol.l	#8,d3
	moveq	#0,d0
	move.b	d3,d0
	add.l	d4,d4
	add.l	d5,d5
	or.l	(a6,d0.w*8),d4
	or.l	4(a6,d0.w*8),d5
	dbf	d6,.p2
	move.b	d4,120(a4)
	lsr.l	#8,d4
	move.b	d4,80(a4)
	lsr.l	#8,d4
	move.b	d4,40(a4)
	lsr.l	#8,d4
	move.b	d4,(a4)
	move.b	d5,200(a4)
	lsr.w	#8,d5
	move.b	d5,160(a4)
	rts

;------------------------------------------------------------------
; bottom panel: 8 interleaved planes (320 bytes/line) -> EHB, dirty lines only
upd_panel:
	move.w	PAN1+2,d0		; BPL1PTH value
	swap	d0
	move.w	PAN1+6,d0		; BPL1PTL value
	move.l	d0,a2			; source line
	move.l	fast(pc),a5
	lea	SHPAN(a5),a1		; shadow
	add.l	#SPREAD,a5
	move.l	fast(pc),a6
	add.l	#RPAN,a6
	lea	panoffs(pc),a3
	move.l	a2,panbase
	move.l	a1,panshad
	moveq	#PANSTEP-1,d0		; lines checked per frame
	tst.b	fullchk
	beq.s	.pp
	moveq	#PANH-1,d0
.pp	move.w	d0,-(sp)
	move.w	panpos(pc),d6
.line	move.w	d6,d0
	mulu.w	#320,d0
	move.l	panbase(pc),a2
	add.l	d0,a2
	move.l	panshad(pc),a1
	add.l	d0,a1
	move.l	a2,a0
	move.l	a1,a4
	moveq	#80-1,d0
.cmp	cmpm.l	(a0)+,(a4)+
	dbne	d0,.cmp
	bne.s	.dirty
.nextl	addq.w	#1,d6
	cmp.w	#PANH,d6
	bne.s	.nw
	moveq	#0,d6
.nw	subq.w	#1,(sp)
	bpl.s	.line
	addq.l	#2,sp
	move.w	d6,panpos
	rts
.dirty	movem.l	d6/a1-a2,-(sp)
	move.l	a2,a0			; copy line to shadow
	moveq	#80-1,d0
.cp	move.l	(a0)+,(a1)+
	dbf	d0,.cp
	move.l	scr(pc),a4
	add.w	#PANY,d6
	mulu.w	#LINEB,d6
	add.l	d6,a4
	move.l	a4,-(sp)
	move.l	a2,a0
	moveq	#7,d7
	moveq	#39,d0
.col	move.w	d0,-(sp)
	bsr	cv8
	move.w	(sp)+,d0
	addq.l	#1,a0
	addq.l	#1,a4
	dbf	d0,.col
	move.l	(sp)+,a0		; copy to 2nd screen
	move.l	a0,a1
	add.l	#SCRSZ,a1		; scr+4 = scr + SCRSZ
	moveq	#LINEB/4-1,d0
.c2	move.l	(a0)+,(a1)+
	dbf	d0,.c2
	movem.l	(sp)+,d6/a1-a2
	bra.s	.nextl

;------------------------------------------------------------------
; frame columns: AGA attached 64px sprites -> EHB, dirty lines only
; colour 15 is the per-line bar colour (COLOR15 move in the chunky row)
upd_sprites:
	moveq	#0,d0			; side 0 = sprites 0/1 (left), side 1 = 2/3
	bsr.s	upd_side
	moveq	#1,d0
	bsr.s	upd_side
	move.w	sprnext(pc),sprpos
	sf	fullchk
	rts
upd_side:
	move.w	d0,side
	lsl.w	#4,d0			; 16 bytes of moves per pair
	lea	SPRL,a0
	add.w	d0,a0
	move.w	6(a0),d1		; SPRxPTH value
	swap	d1
	move.w	2(a0),d1		; SPRxPTL value
	move.w	14(a0),d2
	swap	d2
	move.w	10(a0),d2
	sub.l	d1,d2			; odd sprite - even sprite
	lea	sproffs(pc),a3
	move.l	d2,8(a3)
	addq.l	#8,d2
	move.l	d2,12(a3)
	move.l	d1,a2
	lea	16(a2),a2		; first data line
	move.l	fast(pc),a1
	add.l	#SHSPR,a1
	tst.w	side
	beq.s	.s0
	add.w	#SPRH*36,a1
.s0	move.l	a1,sprshad
	move.l	a2,sprbase
	move.w	#SPRSTEP-1,d0
	tst.b	fullchk
	beq.s	.pp
	move.w	#SPRH-1,d0
.pp	move.w	d0,-(sp)
	move.w	sprpos(pc),d6
.line	move.w	d6,d0
	mulu.w	#36,d0
	move.l	sprshad(pc),a1
	add.l	d0,a1
	move.w	d6,d0
	lsl.w	#4,d0
	move.l	sprbase(pc),a2
	add.w	d0,a2
	; bar colour for this line
	move.l	curbuf(pc),a0
	move.w	d6,d0
	add.w	#SPRY,d0
	lsr.w	#1,d0
	cmp.w	#79,d0
	ble.s	.k
	moveq	#79,d0
.k	mulu.w	#$1a0,d0
	move.w	406(a0,d0.l),d5		; COLOR15 value of that chunky row
	and.w	#$fff,d5
	; compare 2x16 bytes + colour with shadow
	move.l	a2,a0
	move.l	a1,a4
	moveq	#3,d0
.cmp	cmpm.l	(a0)+,(a4)+
	dbne	d0,.cmp
	bne.s	.dirty
	lea	-16(a0),a0
	add.l	sproffs+8(pc),a0
	moveq	#3,d0
.cmp2	cmpm.l	(a0)+,(a4)+
	dbne	d0,.cmp2
	bne.s	.dirty
	cmp.w	(a4),d5
	bne.s	.dirty
.nextl	addq.w	#1,d6
	cmp.w	#SPRH,d6
	bne.s	.nw
	moveq	#0,d6
.nw	subq.w	#1,(sp)
	bpl	.line
	addq.l	#2,sp
	move.w	d6,sprnext
	rts
.dirty	movem.l	d6/a1-a2,-(sp)
	move.l	a2,a0			; update shadow
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	lea	-16(a0),a0
	add.l	sproffs+8(pc),a0
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.l	(a0)+,(a1)+
	move.w	d5,(a1)
	; R entry for colour 15
	lea	nearpen(pc),a0
	moveq	#0,d0
	move.b	(a0,d5.w),d0
	bsr	pen2r
	move.l	fast(pc),a6
	add.l	#RSPR,a6
	move.l	d2,15*8(a6)
	move.l	d3,15*8+4(a6)
	move.l	fast(pc),a5
	add.l	#SPREAD,a5
	move.l	scr(pc),a4
	add.w	#SPRY,d6
	mulu.w	#LINEB,d6
	add.l	d6,a4
	tst.w	side
	beq.s	.l0
	lea	32(a4),a4
.l0	move.l	a4,-(sp)
	move.l	a2,a0
	moveq	#3,d7
	moveq	#7,d0
.col	move.w	d0,-(sp)
	bsr	cv8
	move.w	(sp)+,d0
	addq.l	#1,a0
	addq.l	#1,a4
	dbf	d0,.col
	move.l	(sp)+,a0
	move.l	a0,a1
	add.l	#SCRSZ,a1
	moveq	#5,d0
.c2	move.l	(a0),(a1)
	move.l	4(a0),4(a1)
	lea	40(a0),a0
	lea	40(a1),a1
	dbf	d0,.c2
	movem.l	(sp)+,d6/a1-a2
	bra	.nextl

;------------------------------------------------------------------
	cnop	0,4
scr	dc.l	0,0
cop	dc.l	0,0
fast	dc.l	0
curbuf	dc.l	0
front	dc.w	0
side	dc.w	0
panoffs	dc.l	0,40,80,120,160,200,240,280
sproffs	dc.l	0,8,0,0
titoffs	dc.l	0,$2800,$5000,$7800,$a000,$c800,$f000
tcop	dc.l	0
chipraw	dc.l	0
entrysp	dc.l	0
savint	dc.w	0
savdma	dc.w	0
bigmode	dc.b	0
quitreq	dc.b	0
kremap	dc.b	0
	even
panbase	dc.l	0
panshad	dc.l	0
sprbase	dc.l	0
sprshad	dc.l	0
panpos	dc.w	0
sprpos	dc.w	0
sprnext	dc.w	0
fullchk	dc.b	0
	even
	ifd	TIMING
t_start	dc.l	0
t_c2p	dc.l	0
t_all	dc.l	0
vblcnt	dc.l	0
; time stamp in raster lines (vbl count * 313 + vpos)
tstamp:	moveq	#0,d0			; CIA-B TOD = horizontal lines
	move.b	$bfda00,d0
	lsl.l	#8,d0
	move.b	$bfd900,d0
	lsl.l	#8,d0
	move.b	$bfd800,d0
	rts
	endif
blank	dc.l	0
zero16	dc.l	0,0,0,0
ok	dc.b	0
ingame	dc.b	0
intitle	dc.b	0
	even
	include	"title.s"
	include	"extra.s"

	cnop	0,4
paltab	incbin	"tab/pal.bin"
pairtab	incbin	"tab/pair.bin"
nearpen	incbin	"tab/near.bin"
sprmap	incbin	"tab/sprmap.bin"
panmap	incbin	"tab/panmap.bin"
	cnop	0,4
