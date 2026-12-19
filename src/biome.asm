; =============================================================================
; biome.asm - 10 biomi come campo continuo sulle coordinate globali delle tile
; =============================================================================
;
; Il bioma non e' una proprieta' della stanza ma di ogni tile, funzione delle
; sue coordinate globali (X = gx*19 + tx, Y = gy*17 + ty): un diagramma di
; Voronoi su una griglia di semi, una cella ogni 3x3 stanze (57x51 tile), con
; il seme in posizione casuale nella cella e un bioma casuale.
; Vicino al confine fra due biomi la scelta e' mescolata con un hash della
; tile, per bordi irregolari. Le stanze di confine contengono quindi piu'
; biomi, orientati in modo coerente con le stanze vicine, senza casi speciali.
;
; Distanza: ottagonale, max + min/2 (approssima quella euclidea).
; Coordinate relative alla stanza con offset +100: stanno tutte in un byte.

DEF NUM_BIOMES   EQU 10
DEF TAG_BIOME    EQU $A3
DEF BCELL_W      EQU 3 * (L2_W * 2 + 1)    ; 57 tile
DEF BCELL_H      EQU 3 * (L2_H * 2 + 1)    ; 51 tile
DEF BREL         EQU 100                   ; offset delle coordinate relative
DEF BBAND        EQU 6                     ; ampiezza della fascia di mescolanza
DEF NO_BIOME     EQU $FF

SECTION "Biome vars", WRAM0
wBiome::    ds 32 * 17          ; bioma di ogni tile della stanza (passo 32)
wBCC:       ds 2                ; cella del seme in costruzione
wBSeeds::   ds 9 * 3            ; 3x3 semi vicini: relx, rely, bioma
wBUsed:     ds 9 * 3            ; semi rilevanti per questa stanza
wBUsedN:    ds 1
wBCellX:    ds 1
wBCellY:    ds 1
wBOx:       ds 2                ; origine globale della stanza in tile
wBOy:       ds 2
wBR:        ds 1

SECTION "Biome HRAM", HRAM
hBX:  ds 1
hBY:  ds 1
hBD1: ds 1
hBB1: ds 1
hBD2: ds 1
hBB2: ds 1

SECTION "Biome code", ROM0

; a, b -> a = max(a,b) + min(a,b)/2 (satura a 255). Usa a.
OctDist:
    cp b
    jr c, .bMax
    srl b
    add b
    jr nc, .ok
    ld a, $FF
.ok
    ret
.bMax
    srl a
    add b
    ret nc
    ld a, $FF
    ret

; a / 3 -> a (a < 128)
Div3:
    ld b, 0
.l
    cp 3
    jr c, .d
    sub 3
    inc b
    jr .l
.d
    ld a, b
    ret

; Calcola wBiome per la stanza wGX, wGY
ComputeBiomes:
    ld a, [wGX]
    call Div3
    ld [wBCellX], a
    ld a, [wGY]
    call Div3
    ld [wBCellY], a
    ; origine globale (solo il byte basso serve all'hash)
    ld a, [wGX]
    ld b, MAZE_TW
    call Mul8
    ld a, l
    ld [wBOx], a
    ld a, h
    ld [wBOx+1], a
    ld a, [wGY]
    ld b, MAZE_TH
    call Mul8
    ld a, l
    ld [wBOy], a
    ld a, h
    ld [wBOy+1], a

    ; --- 3x3 semi attorno alla cella della stanza
    ld hl, wBSeeds
    ld d, -1                ; dj
.sj
    ld e, -1                ; di
.si
    push de
    push hl
    ld a, [wBCellX]
    add e
    ld c, a                 ; ccx
    ld a, [wBCellY]
    add d
    ld d, a                 ; ccy
    ; fuori dal mondo (cella < 0 o > 33)?
    ld a, c
    cp (L0_W * L1_W + 2) / 3
    jr nc, .none
    ld a, d
    cp (L0_H * L1_H + 2) / 3
    jr nc, .none
    ld a, c
    ld [wBCC], a
    ld a, d
    ld [wBCC+1], a
    ld b, TAG_BIOME
    call SeedRng
    ; relx = (3*ccx - gx) * 19 + rand(57) + BREL   (tutto modulo 256)
    ld a, c
    add a
    add c
    ld b, a
    ld a, [wGX]
    cpl
    inc a
    add b                   ; m = 3*ccx - gx
    ld b, MAZE_TW
    call MulSmall           ; a = m * 19 (mod 256)
    ld [wBR], a
    ld b, BCELL_W
    call RandMod
    ld b, a
    ld a, [wBR]
    add b
    add BREL
    pop hl
    ld [hl+], a
    push hl
    ; rely
    ld a, d
    add a
    add d
    ld b, a
    ld a, [wGY]
    cpl
    inc a
    add b
    ld b, MAZE_TH
    call MulSmall
    ld [wBR], a
    ld b, BCELL_H
    call RandMod
    ld b, a
    ld a, [wBR]
    add b
    add BREL
    pop hl
    ld [hl+], a
    push hl
    ; bioma: 3 volte su 4 quello del "super-cella" 2x2 (macchie grandi e
    ; irregolari, perche' i confini fra celle dello stesso bioma spariscono),
    ; altrimenti uno proprio della cella
    call Rand
    and 3
    jr z, .own
    ld a, [wBCC]
    srl a
    ld c, a
    ld a, [wBCC+1]
    srl a
    ld d, a
    ld b, TAG_BIOME + 1
    call SeedRng
.own
    ld b, NUM_BIOMES
    call RandMod
    pop hl
    ld [hl+], a
    jr .nextSeed
.none
    pop hl
    xor a
    ld [hl+], a
    ld [hl+], a
    ld a, NO_BIOME
    ld [hl+], a
.nextSeed
    pop de
    inc e
    ld a, e
    cp 2
    jp nz, .si
    inc d
    ld a, d
    cp 2
    jp nz, .sj

    call FilterSeeds

    ; --- bioma di ogni tile
    ld hl, wBiome
    ld a, BREL
    ldh [hBY], a
.ty
    push hl
    ld a, BREL
    ldh [hBX], a
.tx
    push hl
    call NearestBiome
    pop hl
    ld [hl+], a
    ldh a, [hBX]
    inc a
    ldh [hBX], a
    cp BREL + MAZE_TW
    jr nz, .tx
    pop hl
    ld de, 32
    add hl, de
    ldh a, [hBY]
    inc a
    ldh [hBY], a
    cp BREL + MAZE_TH
    jr nz, .ty
    ret

; a = m (con segno, piccolo), b = moltiplicatore -> a = m*b mod 256
MulSmall:
    ld c, a
    xor a
.l
    add c
    dec b
    jr nz, .l
    ret

; Tiene solo i semi che possono essere il piu' vicino (o entro la fascia di
; mescolanza) per qualche tile della stanza: per una distanza convessa il
; massimo su un rettangolo sta in un angolo.
FilterSeeds:
    ; R = min sui semi della distanza massima dagli angoli
    ld a, $FF
    ld [wBR], a
    ld hl, wBSeeds
    ld c, 9
.r
    ld a, [hl+]
    ld d, a                 ; relx
    ld a, [hl+]
    ld e, a                 ; rely
    ld a, [hl+]
    cp NO_BIOME
    jr z, .rn
    push hl
    push bc
    ; distanza massima dagli angoli = oct(max |dx| agli estremi, max |dy|)
    ld a, d
    ld b, BREL
    call DiffAbsB
    ld h, a
    ld a, d
    ld b, BREL + MAZE_TW - 1
    call DiffAbsB
    cp h
    jr nc, .mx
    ld a, h
.mx
    ld h, a                 ; max |dx|
    ld a, e
    ld b, BREL
    call DiffAbsB
    ld l, a
    ld a, e
    ld b, BREL + MAZE_TH - 1
    call DiffAbsB
    cp l
    jr nc, .my
    ld a, l
.my
    ld b, h
    call OctDist
    ld b, a
    ld a, [wBR]
    cp b
    jr c, .keepR
    ld a, b
    ld [wBR], a
.keepR
    pop bc
    pop hl
.rn
    dec c
    jr nz, .r

    ; soglia = R + BBAND + 1 (margine per gli arrotondamenti)
    ld a, [wBR]
    add BBAND + 1
    jr nc, .t
    ld a, $FF
.t
    ld [wBR], a
    ; copia i semi con distanza dal rettangolo <= soglia
    xor a
    ld [wBUsedN], a
    ld hl, wBSeeds
    ld de, wBUsed
    ld c, 9
.f
    ld a, [hl+]
    ld [wTmp], a            ; relx
    ld a, [hl+]
    ld b, a                 ; rely
    ld a, [hl+]
    cp NO_BIOME
    jr z, .fn
    push hl
    push bc
    push de
    ld [wTmp2], a           ; bioma
    ld a, b
    ld [wTmp3], a
    ; distanza dal rettangolo
    ld a, [wTmp]
    ld b, BREL
    ld c, BREL + MAZE_TW - 1
    call RectGap
    ld d, a
    ld a, [wTmp3]
    ld b, BREL
    ld c, BREL + MAZE_TH - 1
    call RectGap
    ld b, d
    call OctDist
    ld b, a
    ld a, [wBR]
    cp b
    pop de
    jr c, .skip
    ld a, [wTmp]
    ld [de], a
    inc de
    ld a, [wTmp3]
    ld [de], a
    inc de
    ld a, [wTmp2]
    ld [de], a
    inc de
    ld hl, wBUsedN
    inc [hl]
.skip
    pop bc
    pop hl
.fn
    dec c
    jr nz, .f
    ret

; a, b -> |a - b| (senza segno)
DiffAbsB:
    sub b
    ret nc
    cpl
    inc a
    ret

; a = valore, [b, c] = intervallo -> distanza dall'intervallo
RectGap:
    cp b
    jr c, .below
    cp c
    jr z, .in
    jr c, .in
    sub c
    ret
.in
    xor a
    ret
.below
    ld c, a
    ld a, b
    sub c
    ret

; Bioma della tile (hBX, hBY): il seme piu' vicino, mescolato con il secondo
; (di bioma diverso) quando le distanze sono simili. -> a
NearestBiome:
    ld a, $FF
    ldh [hBD1], a
    ldh [hBD2], a
    ldh [hBB1], a
    ldh [hBB2], a
    ld hl, wBUsed
    ld a, [wBUsedN]
    ld c, a
.s
    ld a, [hl+]
    ld b, a
    ldh a, [hBX]
    sub b
    jr nc, .dx
    cpl
    inc a
.dx
    ld d, a                 ; |dx|
    ld a, [hl+]
    ld b, a
    ldh a, [hBY]
    sub b
    jr nc, .dy
    cpl
    inc a
.dy
    ld b, d
    call OctDist
    ld d, a                 ; distanza
    ld a, [hl+]
    ld e, a                 ; bioma
    ldh a, [hBD1]
    cp d
    jr c, .not1
    jr z, .not1
    ; nuovo piu' vicino
    ldh a, [hBB1]
    cp e
    jr z, .same
    ldh [hBB2], a
    ldh a, [hBD1]
    ldh [hBD2], a
.same
    ld a, d
    ldh [hBD1], a
    ld a, e
    ldh [hBB1], a
    jr .next
.not1
    ldh a, [hBB1]
    cp e
    jr z, .next
    ldh a, [hBD2]
    cp d
    jr c, .next
    jr z, .next
    ld a, d
    ldh [hBD2], a
    ld a, e
    ldh [hBB2], a
.next
    dec c
    jr nz, .s

    ; fascia di mescolanza
    ldh a, [hBD1]
    ld b, a
    ldh a, [hBD2]
    sub b
    cp BBAND
    jr nc, .first
    ld hl, BandTable
    call AddAToHL
    ld c, [hl]              ; soglia su 16
    ; hash di Pearson delle coordinate globali (byte bassi)
    ld a, [wBOx]
    ld b, a
    ldh a, [hBX]
    sub BREL
    add b
    ld l, a
    ld h, HIGH(PermTable)
    ld b, [hl]
    ld a, [wBOy]
    ld d, a
    ldh a, [hBY]
    sub BREL
    add d
    add b
    ld l, a
    ld a, [hl]
    and 15
    cp c
    jr nc, .first
    ldh a, [hBB2]
    ret
.first
    ldh a, [hBB1]
    ret

; probabilita' (su 16) di prendere il secondo bioma, per differenza 0..5
BandTable:
    db 8, 7, 5, 4, 3, 1
