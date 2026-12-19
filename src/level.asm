; =============================================================================
; level.asm - livello di ogni stanza
; =============================================================================
;
; Il castello i ha livello i+1 (1..100). Ogni castello "si espande" con una
; portata che decresce col livello: 2 stanze di portata per il castello 1,
; 1 per il castello 100. Distanza pesata: e = d * k, con k = 128 + i*5/4
; (portata = 256 / k), d = distanza ottagonale in stanze.
;
; Ogni stanza appartiene al castello con e minimo (un Voronoi pesato). Vicino
; ai confini il livello sfuma: e1 = minimo degli e_i, e ogni castello con
; e_i - e1 < LBAND pesa w_i = (LBAND - (e_i - e1)) / 8. Il livello e' la media
; pesata  L = sum(w_i * L_i) / sum(w_i), arrotondata. Lontano dai confini
; resta il solo castello piu' vicino; sul confine esatto fra due e' la media.
; I pesi variano con continuita', quindi anche dove i confini di tre aree si
; incontrano il livello passa da una stanza all'altra senza salti.
; Le stanze di un castello hanno esattamente il livello del castello.
;
; Le posizioni dei 100 castelli si calcolano a inizio partita (wCastleG).

DEF LBAND EQU 1024

SECTION "Level vars", WRAM0
wCastleG::  ds NUM_CASTLES * 2  ; gx, gy del centro di ogni castello, in ordine
wLevel::    ds 1
wE1:        ds 2
wSW:        ds 2
wSWL:       ds 3
wEBuf:      ds NUM_CASTLES * 2
wLTmp:      ds 2

SECTION "Level code", ROM0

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

; c = rx, d = ry -> b = cx, c = cy del castello della regione.
; Lascia il PRNG pronto per il resto di GenCastle.
CastleCenter:
    ld b, TAG_CASTLE
    call SeedRng
    ld b, 4
    call RandMod
    add 3
    ld e, a
    ld b, 4
    call RandMod
    add 3
    ld c, a
    ld b, e
    ret

; Riempie wCastleG
BuildCastleTable:
    ld hl, wCastleG
    xor a
.l
    ld [wLTmp], a
    push hl
    call CastleRegion       ; b = ry, c = rx
    ld a, c
    ld [wLTmp+1], a
    ld d, b
    push de
    call CastleCenter       ; b = cx, c = cy
    pop de                  ; d = ry
    push bc
    ld a, [wLTmp+1]
    call Mul10
    pop bc
    add b
    pop hl
    ld [hl+], a             ; gx
    push hl
    push bc
    ld a, d
    call Mul10
    pop bc
    add c
    pop hl
    ld [hl+], a             ; gy
    ld a, [wLTmp]
    inc a
    cp NUM_CASTLES
    jr nz, .l
    ret

; Livello della stanza (wGX, wGY) -> wLevel. Richiede wCMask della regione.
ComputeLevel:
    call CurCellMask
    and a
    jr z, .field
    call CastleIndex
    inc a
    ld [wLevel], a
    ret
.field
    ; passo 1: e_i di ogni castello in wEBuf, e1 = minimo
    ld a, $FF
    ld [wE1], a
    ld [wE1+1], a
    ld hl, wCastleG
    ld c, 0                 ; i
.loop
    ld a, [hl+]
    ld b, a
    ld a, [wGX]
    sub b
    jr nc, .dx
    cpl
    inc a
.dx
    ld d, a
    ld a, [hl+]
    ld b, a
    ld a, [wGY]
    sub b
    jr nc, .dy
    cpl
    inc a
.dy
    ld b, d
    call OctDist            ; a = d (<= 148)
    push hl
    push bc
    ld b, a
    ld a, c
    srl a
    srl a
    add c
    add 128                 ; k
    call Mul8               ; hl = e
    pop bc
    ; wEBuf[i] = e
    push hl
    ld hl, wEBuf
    ld a, c
    add a
    ld e, a
    ld d, 0
    add hl, de
    pop de
    ld a, e
    ld [hl+], a
    ld [hl], d
    ; e < e1 ?
    ld a, [wE1]
    ld l, a
    ld a, [wE1+1]
    ld h, a
    ld a, e
    sub l
    ld a, d
    sbc h
    jr nc, .next
    ld a, e
    ld [wE1], a
    ld a, d
    ld [wE1+1], a
.next
    pop hl
    inc c
    ld a, c
    cp NUM_CASTLES
    jr nz, .loop

    ; passo 2: w_i = (LBAND - (e_i - e1)) / 8 se positivo;
    ; sw = somma w_i (16 bit), swl = somma w_i * L_i (24 bit)
    xor a
    ld [wSW], a
    ld [wSW+1], a
    ld [wSWL], a
    ld [wSWL+1], a
    ld [wSWL+2], a
    ld hl, wEBuf
    ld c, 0
.acc
    ; de = e_i - e1
    ld a, [wE1]
    ld b, a
    ld a, [hl+]
    sub b
    ld e, a
    ld a, [wE1+1]
    ld b, a
    ld a, [hl+]
    sbc b
    ld d, a
    cp HIGH(LBAND)
    jr nc, .skip            ; fuori fascia
    push hl
    ; w = (LBAND - diff) >> 3 (1..128)
    ld a, LOW(LBAND)
    sub e
    ld e, a
    ld a, HIGH(LBAND)
    sbc d
    ld d, a
    srl d
    rr e
    srl d
    rr e
    srl d
    rr e
    ld a, e
    and a
    jr z, .pop
    ; sw += w
    ld hl, wSW
    add [hl]
    ld [hl+], a
    jr nc, .nc1
    inc [hl]
.nc1
    ; swl += w * (i+1)
    ld a, c
    inc a
    ld b, a
    ld a, e
    push bc
    call Mul8               ; hl = w * L
    pop bc
    ld a, [wSWL]
    add l
    ld [wSWL], a
    ld a, [wSWL+1]
    adc h
    ld [wSWL+1], a
    jr nc, .pop
    ld hl, wSWL+2
    inc [hl]
.pop
    pop hl
.skip
    inc c
    ld a, c
    cp NUM_CASTLES
    jr nz, .acc

    ; L = (swl + sw/2) / sw, per sottrazioni ripetute (L <= 100)
    ld a, [wSW]
    ld e, a
    ld a, [wSW+1]
    ld d, a
    srl d
    rr e
    ld hl, wSWL
    ld a, [hl]
    add e
    ld [hl+], a
    ld a, [hl]
    adc d
    ld [hl+], a
    jr nc, .nc2
    inc [hl]
.nc2
    ld a, [wSW]
    ld e, a
    ld a, [wSW+1]
    ld d, a
    ld a, [wSWL]
    ld l, a
    ld a, [wSWL+1]
    ld h, a
    ld a, [wSWL+2]
    ld b, a                 ; b:hl = dividendo
    ld c, 0
.div
    ld a, l
    sub e
    ld l, a
    ld a, h
    sbc d
    ld h, a
    ld a, b
    sbc 0
    ld b, a
    jr c, .done
    inc c
    jr .div
.done
    ld a, c
    ld [wLevel], a
    ret
