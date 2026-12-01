; ATTICBEN: mide el tiempo medio por acceso a la RAM attic del MEGA65
; ($8000000) y, como referencia, a la chip RAM ($40000), con varios
; patrones de acceso. 16384 accesos por prueba, cronometrados con el
; temporizador A de la CIA 2 (~1 us por cuenta). Resultado en ns por
; acceso, bucle incluido: la diferencia con la chip RAM es lo que cuesta
; la attic.
!cpu m65
!to "atticben.prg", cbm
* = $2001
        !word bas_end, 10
        !byte $9e
        !text "8205"
        !byte 0
bas_end !word 0
        ; $200d
start   lda #$47                ; VIC-IV visible
        sta $d02f
        lda #$53
        sta $d02f
        lda #65                 ; CPU a 40 MHz
        sta $00
        ; cuentas de CIA -> ns: PAL 1015 ns (x63/1024 por acceso), NTSC 978 (x61)
        lda #63
        bit $d06f
        bpl +
        lda #61
+       sta factor
        ; cabecera
        ldx #<msg_title
        ldy #>msg_title
        jsr print
        ; identificador del controlador (attic + bit 26 = $C000000)
        jsr basepage
        lda #0
        sta <ptr
        sta <ptr+1
        sta <ptr+2
        lda #$0c
        sta <ptr+3
        ldz #0
-       lda [ptr],z
        pha
        tza
        tax
        pla
        sta idbuf,x
        inz
        cpz #5
        bne -
        jsr nobase
        ldx #<msg_ctrl
        ldy #>msg_ctrl
        jsr print
        ldy #0
-       lda idbuf,y
        cmp #$20
        bcc +
        cmp #$5b
        bcs +
        cmp #$41
        bcc ++
        ora #$80                ; letra: mayuscula en el juego minusculas
        bra ++
+       lda #'?'
++      jsr $ffd2
        iny
        cpy #5
        bne -
        lda #13
        jsr $ffd2
        jsr $ffd2
        ldx #<msg_head
        ldy #>msg_head
        jsr print

        ; ---- pruebas: fila = (texto, rutina, paso)
        lda #0
        sta vrow
nextrow lda vrow
        asl
        tax
        lda rowtxt,x
        ldy rowtxt+1,x
        tax
        jsr print
        ; chip RAM
        lda vrow
        cmp #4                  ; escritura: sin referencia (no pisar BASIC)
        beq nochip
        jsr setchip
        jsr runrow
        jsr printns
        bra doattic
nochip  ldx #<msg_dash
        ldy #>msg_dash
        jsr print
doattic jsr setattic
        jsr runrow
        jsr printns
        lda #13
        jsr $ffd2
        inc vrow
        lda vrow
        cmp #5
        bne nextrow

        ldx #<msg_foot
        ldy #>msg_foot
        jsr print
        rts

; ---- ejecuta la prueba de la fila 'vrow' con vmask/vbase/ptr ya puestos
runrow  sei
        jsr basepage
        lda vrow
        beq r_seq
        cmp #1
        beq r_8
        cmp #2
        beq r_64
        cmp #3
        beq r_rnd
        lda #1
        sta <stride
        jsr t_write
        bra r_end
r_seq   lda #1
        bra r_st
r_8     lda #8
        bra r_st
r_64    lda #64
r_st    sta <stride
        jsr t_read
        bra r_end
r_rnd   jsr t_rand
r_end   jsr nobase
        cli
        rts

setchip lda #$01                ; $40000-$5FFFF
        sta vmask
        lda #$04
        sta vbase
        lda #$00
        sta vbase3
        rts
setattic lda #$3f               ; $8000000-$83FFFFF
        sta vmask
        lda #$00
        sta vbase
        lda #$08
        sta vbase3
        rts

; vbase page propia (zp) con vmask/vbase copiados
basepage lda vmask
        ldx vbase
        ldy vbase3
        pha
        lda #>zp
        tab
        pla
        sta <mskz
        stx <basz
        lda #0
        sta <ptr
        sta <ptr+1
        stx <ptr+2
        sty <ptr+3
        lda #$ac
        sta <lfsr
        lda #$e1
        sta <lfsr+1
        lda #$00
        sta <cnt
        lda #$40                ; 16384 accesos
        sta <cnt+1
        rts
nobase  lda #0
        tab
        rts

; ---- temporizador: CIA2 A (sin NMI: no se toca $DD0D), de $FFFF abajo
tstart  lda #$ff
        sta $dd04
        sta $dd05
        lda #%00010001          ; cargar y arrancar, continuo, cuenta phi2
        sta $dd0e
        rts
tstop   lda #0
        sta $dd0e
        lda #$ff
        sec
        sbc $dd04
        sta tick
        lda #$ff
        sbc $dd05
        sta tick+1
        rts

; ---- lectura con paso <stride
t_read  jsr tstart
        ldz #0
-       lda [ptr],z
        clc
        lda <ptr
        adc <stride
        sta <ptr
        lda <ptr+1
        adc #0
        sta <ptr+1
        lda <ptr+2
        adc #0
        and <mskz
        ora <basz
        sta <ptr+2
        dec <cnt
        bne -
        dec <cnt+1
        bne -
        jmp tstop

; ---- escritura con paso <stride
t_write jsr tstart
        ldz #0
-       sta [ptr],z
        clc
        lda <ptr
        adc <stride
        sta <ptr
        lda <ptr+1
        adc #0
        sta <ptr+1
        lda <ptr+2
        adc #0
        and <mskz
        ora <basz
        sta <ptr+2
        dec <cnt
        bne -
        dec <cnt+1
        bne -
        jmp tstop

; ---- lectura aleatoria: bloque de 64 bytes elegido por un LFSR de 16 bits
t_rand  jsr tstart
        ldz #0
-       lda [ptr],z
        lsr <lfsr+1
        ror <lfsr
        bcc +
        lda <lfsr+1
        eor #$b4
        sta <lfsr+1
+       lda <lfsr
        lsr
        lsr
        sta <tmp
        lda <lfsr+1
        asl
        asl
        asl
        asl
        asl
        asl
        ora <tmp
        sta <ptr+1
        lda <lfsr
        asl
        asl
        asl
        asl
        asl
        asl
        sta <ptr
        lda <lfsr+1
        lsr
        lsr
        and <mskz
        ora <basz
        sta <ptr+2
        dec <cnt
        bne -
        dec <cnt+1
        bne -
        jmp tstop

; ---- imprime tick*factor/1024 (ns por acceso) en 7 columnas
printns lda #0
        sta prod
        sta prod+1
        sta prod+2
        ldx factor
-       clc
        lda prod
        adc tick
        sta prod
        lda prod+1
        adc tick+1
        sta prod+1
        lda prod+2
        adc #0
        sta prod+2
        dex
        bne -
        ; >> 10: (prod+2:prod+1) >> 2
        lda prod+2
        lsr
        ror prod+1
        lsr
        ror prod+1
        sta num+1
        lda prod+1
        sta num
        ; decimal, 7 columnas
        lda #' '
        jsr $ffd2
        lda #' '
        jsr $ffd2
        ldy #0
        sty lead
dloop   ldx #'0'
-       lda num
        sec
        sbc pow10lo,y
        pha
        lda num+1
        sbc pow10hi,y
        bcc +
        sta num+1
        pla
        sta num
        inx
        bra -
+       pla
        cpy #4
        beq dout
        cpx #'0'
        bne dout
        lda lead
        bne dout
        lda #' '
        jsr $ffd2
        bra dnext
dout    lda #1
        sta lead
        txa
        jsr $ffd2
dnext   iny
        cpy #5
        bne dloop
        rts

pow10lo !byte <10000, <1000, <100, <10, <1
pow10hi !byte >10000, >1000, >100, >10, >1

; imprime cadena (x=lo, y=hi), terminada en 0
print   stx pp+1
        sty pp+2
        ldy #0
pp      lda $ffff,y
        beq +
        jsr $ffd2
        iny
        bne pp
+       rts

msg_title !pet 147, 14, "ATTICBEN - LATENCIA DE LA ATTIC RAM", 13, 13, 0
msg_ctrl  !pet "CONTROLADOR: ", 0
msg_head  !pet "NS/ACCESO          CHIP  ATTIC", 13, 0
msg_dash  !pet "      -", 0
msg_foot  !pet 13, "16384 ACCESOS POR PRUEBA, BUCLE INCLUIDO.", 13
          !pet "LA ATTIC CUESTA LA DIFERENCIA CON", 13
          !pet "LA CHIP RAM.", 13, 0
rt0     !pet "LECTURA SEGUIDA ", 0
rt1     !pet "CADA 8 BYTES    ", 0
rt2     !pet "CADA 64 BYTES   ", 0
rt3     !pet "ALEATORIA 4 MB  ", 0
rt4     !pet "ESCRITURA       ", 0
rowtxt  !word rt0, rt1, rt2, rt3, rt4

factor  !byte 0
vrow     !byte 0
vmask    !byte 0
vbase    !byte 0
vbase3   !byte 0
tick    !word 0
prod    !byte 0, 0, 0
num     !word 0
lead    !byte 0
idbuf   !fill 8, 0

        !align 255, 0
zp
ptr     = 0
cnt     = 4
mskz    = 6
basz    = 7
lfsr    = 8
tmp     = 10
stride  = 11
        !fill 256, 0
