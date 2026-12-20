; =============================================================================
; level.asm - livello di ogni stanza
; =============================================================================
;
; Il castello k ha livello 1 + 11k (1..100: si parte nel castello 0), e le
; sue stanze hanno esattamente quel livello. Fuori dai castelli il livello e'
; una media dei castelli pesata con l'inverso della distanza (interpolazione
; di Shepard):
;
; d_j = passi dalla stanza al bordo del castello j, almeno 1
; e_j = d_j * k_j, con k_j = 128 + 12*j: i livelli bassi pesano di piu'
; e1  = min e_j,   lim = 4 * e1
; w_j = (lim - e_j) / e_j  per e_j < lim, altrimenti 0
; L   = sum(w_j * L_j) / sum(w_j)
;
; Fra due castelli soli w_j e' proporzionale a 1/e_j, quindi lungo il tratto
; che li separa il livello e' una progressione lineare fra i due. Il taglio
; a 4 * e1 rende i pesi locali e continui: un castello entra nella media con
; peso zero, senza salti.
;
; Questo valore S (1..100) da' il livello di base della stanza, 1..10:
; base = 1 + (S + 4) / 11, cioe' il castello k ha livello k + 1. Sopra al
; gradiente ci sono le "macchie": il mondo e' diviso in celle di 7x7 stanze
; e ogni cella ha (con probabilita' 1/2, da un hash del seme) un centro di
; pericolo di forza 2 o 3. Una stanza a distanza di Chebyshev d da un centro
; riceve max(0, forza - d) livelli in piu' (vale il centro piu' forte), fino
; a 10. Niente macchie a meno di SPOT_SAFE stanze dal castello di partenza.

DEF LCUT_SHIFT EQU 2     ; taglio: contano le ancore con e_j < 4 * e1
DEF NUM_ANCH   EQU NUM_CASTLES
DEF TAG_SPOT   EQU $B7
DEF SPOT_CELL  EQU 7
DEF SPOT_SAFE  EQU CASTLE_R + 4  ; distanza minima del centro dal castello 0
DEF MAX_RLEVEL EQU 10

SECTION "Level vars", WRAM0
wE1:        ds 2
wSW:        ds 3
wSWL:       ds 3
wLim:       ds 2
wDvd:       ds 3
wEBuf:      ds NUM_ANCH * 2
wSpotB:     ds 1            ; bonus delle macchie
wSpotC:     ds 2            ; cella in esame
wRngSave:   ds 2

SECTION "Level code", ROM0

; a = castello k -> a = 1 + 11k. Usa b.
CastleLevel:
    ld b, a
    add a
    add a
    add a                   ; 8k
    add b
    add b
    add b                   ; 11k
    inc a
    ret

; hl = a * b (senza segno). Usa de.
Mul8:
    ld hl, 0
    ld d, 0
    ld e, b
.l
    and a
    ret z
    srl a
    jr nc, .s
    add hl, de
.s
    sla e
    rl d
    jr .l

; a = d_j, c = j: e_j = max(1, d_j) * k_j in wEBuf, aggiorna e1.
; Preserva bc, hl.
StoreE:
    and a
    jr nz, .d
    inc a
.d
    push hl
    push bc
    ld b, a
    ld a, c
    add a
    add a
    ld e, a                 ; 4j
    add a
    add e                   ; 12j
    add 128                 ; k
    call Mul8               ; hl = e
    pop bc
    push bc
    push hl
    ld hl, wEBuf
    ld a, c
    add a
    rst AddAToHL
    pop de
    ld a, e
    ld [hl+], a
    ld [hl], d
    ld a, [wE1]
    ld l, a
    ld a, [wE1+1]
    ld h, a
    ld a, e
    sub l
    ld a, d
    sbc h
    jr nc, .keep
    ld a, e
    ld [wE1], a
    ld a, d
    ld [wE1+1], a
.keep
    pop bc
    pop hl
    ret

; Livello della stanza (hGX, hGY) -> hLevel. Richiede hCurCastle.
ComputeLevel:
    ldh a, [hCurCastle]
    cp $FF
    jr z, .field
    inc a
    ldh [hLevel], a
    ret
.field
    ld a, $FF
    ld [wE1], a
    ld [wE1+1], a
    ; distanza dal bordo del quadrato di ogni castello
    ld hl, wCastleG
    ld c, 0
.loop
    ld a, [hl+]
    ld b, a
    ldh a, [hGX]
    sub b
    jr nc, .dx
    cpl
    inc a
.dx
    ld d, a
    ld a, [hl+]
    ld b, a
    ldh a, [hGY]
    sub b
    jr nc, .dy
    cpl
    inc a
.dy
    add d
    sub CASTLE_R + 1
    jr nc, .dok
    xor a
.dok
    call StoreE
    inc c
    ld a, c
    cp NUM_ANCH
    jr nz, .loop

    ; limite = LCUT * e1 (saturato a $FFFF)
    ld a, [wE1]
    ld l, a
    ld a, [wE1+1]
    ld h, a
    REPT LCUT_SHIFT
    add hl, hl
    jr c, .sat
    ENDR
    jr .limok
.sat
    ld hl, $FFFF
.limok
    ld a, l
    ld [wLim], a
    ld a, h
    ld [wLim+1], a

    ; passo 2: w_i = ((lim - e_i) << 8) / e_i per e_i < lim
    xor a
    ld hl, wSW
    REPT 6
    ld [hl+], a             ; wSW (3) e wSWL (3)
    ENDR
    ld hl, wEBuf
    ld c, 0
.acc
    ld a, [hl+]
    ld e, a
    ld a, [hl+]
    ld d, a                 ; de = e_i
    push hl
    push bc
    ; lim - e_i (> 0 ?)
    ld a, [wLim]
    sub e
    ld l, a
    ld a, [wLim+1]
    sbc d
    ld h, a
    jr c, .skip
    or l
    jr z, .skip
    ; dividendo = (lim - e_i) << 8
    xor a
    ld [wDvd], a
    ld a, l
    ld [wDvd+1], a
    ld a, h
    ld [wDvd+2], a
    call DivU24             ; wDvd = w (al massimo 256 * (2^LCUT_SHIFT - 1))
    ; sw += w
    ld a, [wDvd]
    ld e, a
    ld a, [wDvd+1]
    ld d, a
    ld hl, wSW
    ld a, [hl]
    add e
    ld [hl+], a
    ld a, [hl]
    adc d
    ld [hl+], a
    jr nc, .nc1
    inc [hl]
.nc1
    ; swl += w * L_j
    pop bc
    push bc
    ld a, c
    call CastleLevel
    call Mul16x8            ; b:hl = de * a
    ld a, [wSWL]
    add l
    ld [wSWL], a
    ld a, [wSWL+1]
    adc h
    ld [wSWL+1], a
    ld a, [wSWL+2]
    adc b
    ld [wSWL+2], a
.skip
    pop bc
    pop hl
    inc c
    ld a, c
    cp NUM_ANCH
    jr nz, .acc

    ; L = (swl + sw/2) / sw, per sottrazioni ripetute (L <= 100)
    ld hl, wSW + 2
    ld a, [hl-]
    srl a
    ld b, a
    ld a, [hl-]
    rra
    ld d, a
    ld a, [hl]
    rra
    ld e, a                 ; b:d:e = sw / 2
    ld hl, wSWL
    ld a, [hl]
    add e
    ld [hl+], a
    ld a, [hl]
    adc d
    ld [hl+], a
    ld a, [hl]
    adc b
    ld [hl], a
    ld c, 0
.div
    ld hl, wSWL
    ld de, wSW
    ld a, [de]
    ld b, a
    ld a, [hl]
    sub b
    ld [hl+], a
    inc de
    ld a, [de]
    ld b, a
    ld a, [hl]
    sbc b
    ld [hl+], a
    inc de
    ld a, [de]
    ld b, a
    ld a, [hl]
    sbc b
    ld [hl], a
    jr c, .done
    inc c
    jr .div
.done
    ld a, c                 ; S
    add 4
    ld b, 11
    call DivB
    inc a                   ; base 1..10
    push af
    call SpotBonus          ; a = bonus
    pop bc
    add b
    cp MAX_RLEVEL + 1
    jr c, .lok
    ld a, MAX_RLEVEL
.lok
    ldh [hLevel], a
    ret

; Bonus delle macchie di pericolo per la stanza (hGX, hGY) -> a.
; Il PRNG (wRng) e' conservato.
SpotBonus:
    ld a, [wRng]
    ld [wRngSave], a
    ld a, [wRng+1]
    ld [wRngSave+1], a
    xor a
    ld [wSpotB], a
    ldh a, [hGY]
    ld b, SPOT_CELL
    call DivB
    dec a
    ld [wSpotC+1], a        ; cy - 1
    ld e, 3
.row
    ldh a, [hGX]
    ld b, SPOT_CELL
    call DivB
    dec a
    ld [wSpotC], a          ; cx - 1
    ld a, 3
.col
    push af
    push de
    call SpotCell
    pop de
    ld hl, wSpotC
    inc [hl]
    pop af
    dec a
    jr nz, .col
    ld hl, wSpotC+1
    inc [hl]
    dec e
    jr nz, .row
    ld a, [wRngSave]
    ld [wRng], a
    ld a, [wRngSave+1]
    ld [wRng+1], a
    ld a, [wSpotB]
    ret

; Centro della cella wSpotC (se c'e'): aggiorna wSpotB.
SpotCell:
    ld a, [wSpotC]
    cp 100 / SPOT_CELL + 1
    ret nc                  ; anche -1 = $FF
    ld c, a
    ld a, [wSpotC+1]
    cp 100 / SPOT_CELL + 1
    ret nc
    ld d, a
    ld b, TAG_SPOT
    call SeedRng
    rst RstRand
    rra
    ret nc                  ; meta' delle celle senza macchia
    and 1
    add 2
    ld e, a                 ; forza 2..3
    ld b, SPOT_CELL
    rst RstRandMod
    ld c, a
    ld a, [wSpotC]
    ld b, a
    add a
    add a
    add a
    sub b                   ; 7 * cx
    add c
    ld c, a                 ; centro x
    ld b, SPOT_CELL
    rst RstRandMod
    ld d, a
    ld a, [wSpotC+1]
    ld b, a
    add a
    add a
    add a
    sub b
    add d
    ld d, a                 ; centro y
    ; lontano dal castello di partenza
    ld a, [wCastleG]
    sub c
    jr nc, .a1
    cpl
    inc a
.a1
    cp SPOT_SAFE
    jr nc, .far
    ld a, [wCastleG+1]
    sub d
    jr nc, .a2
    cpl
    inc a
.a2
    cp SPOT_SAFE
    ret c
.far
    ; distanza di Chebyshev dalla stanza
    ldh a, [hGX]
    sub c
    jr nc, .b1
    cpl
    inc a
.b1
    ld c, a
    ldh a, [hGY]
    sub d
    jr nc, .b2
    cpl
    inc a
.b2
    cp c
    jr nc, .b3
    ld a, c
.b3
    ld c, a                 ; d
    ld a, e
    sub c
    ret c
    ret z
    ld c, a
    ld a, [wSpotB]
    cp c
    ret nc
    ld a, c
    ld [wSpotB], a
    ret

; wDvd (24 bit) / de (16 bit, > 0) -> quoziente in wDvd. Usa a, bc, hl.
DivU24:
    ld bc, 0                ; resto
    ld a, 24
.l
    push af
    ld hl, wDvd
    sla [hl]
    inc hl
    rl [hl]
    inc hl
    rl [hl]
    rl c
    rl b
    jr c, .sub              ; resto oltre 16 bit: sicuramente >= de
    ld a, c
    sub e
    ld a, b
    sbc d
    jr c, .no
.sub
    ld a, c
    sub e
    ld c, a
    ld a, b
    sbc d
    ld b, a
    ld hl, wDvd
    inc [hl]
.no
    pop af
    dec a
    jr nz, .l
    ret

; b:hl = de * a (24 bit). Usa c, de.
Mul16x8:
    ld hl, 0
    ld bc, 0
.l
    and a
    ret z
    srl a
    jr nc, .s
    add hl, de
    push af
    ld a, b
    adc c
    ld b, a
    pop af
.s
    sla e
    rl d
    rl c
    jr .l
