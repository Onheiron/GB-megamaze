; =============================================================================
; maze.asm - PRNG deterministico, algoritmo di Eller, gerarchia a 3 livelli
; =============================================================================
;
; Formato cella (1 byte): un bit a 1 = passaggio APERTO in quella direzione.
DEF DIR_N EQU %0001     ; bit 0
DEF DIR_E EQU %0010     ; bit 1
DEF DIR_S EQU %0100     ; bit 2
DEF DIR_W EQU %1000     ; bit 3

; Tag per separare i flussi casuali dei vari oggetti generati.
DEF TAG_L0  EQU $11     ; labirinto mondo (livello 0)
DEF TAG_L1  EQU $23     ; labirinto regione (livello 1)
DEF TAG_L2  EQU $35     ; labirinto schermata (livello 2)
DEF TAG_E1E EQU $47     ; posizione apertura su lato E tra due regioni
DEF TAG_E1S EQU $59     ; posizione apertura su lato S tra due regioni
DEF TAG_E2E EQU $6B     ; posizione apertura su lato E tra due schermate
DEF TAG_E2S EQU $7D     ; posizione apertura su lato S tra due schermate

DEF L0_W EQU 10
DEF L0_H EQU 10
DEF L1_W EQU 10
DEF L1_H EQU 10
DEF L2_W EQU 9          ; 9x8 celle -> 19x17 tile, sta in 20x18
DEF L2_H EQU 8

SECTION "Maze vars", WRAM0
wWorldSeed:: ds 2
wRng:        ds 2
wL0::        ds L0_W * L0_H      ; mondo
wL1::        ds L1_W * L1_H      ; regione corrente
wL2::        ds L2_W * L2_H      ; schermata corrente
; parametri di GenEller / OpenBorders
wMW:         ds 1
wMH:         ds 1
wMazePtr:    ds 2
wRowPtr:     ds 2
wRowsLeft:   ds 1
wLast:       ds 1
wNextSet:    ds 1
wSets:       ds 10
wDown:       ds 10
wPBits:      ds 1   ; bit della cella "genitore"
wEX:         ds 1   ; coordinate della cella genitore nella griglia globale
wEY:         ds 1
wETagE:      ds 1
wETagS:      ds 1
; posizione del giocatore
wRegX::      ds 1   ; cella del livello 0 (0..9)
wRegY::      ds 1
wScrX::      ds 1   ; cella del livello 1 dentro la regione (0..9)
wScrY::      ds 1
wGX::        ds 1   ; coordinate globali livello 1 (0..99)
wGY::        ds 1
wLoadedRegX: ds 1
wLoadedRegY: ds 1

SECTION "Maze code", ROM0

; -----------------------------------------------------------------------------
; Xorshift16 (7,9,8). hl = stato (non nullo) -> hl nuovo stato. Usa a.
; -----------------------------------------------------------------------------
Xorshift:
    ld a, h
    rra
    ld a, l
    rra
    xor h
    ld h, a
    ld a, l
    rra
    ld a, h
    rra
    xor l
    ld l, a
    xor h
    ld h, a
    ret

; Rand: a = byte casuale. Preserva bc, de, hl.
Rand:
    push hl
    ld a, [wRng]
    ld l, a
    ld a, [wRng+1]
    ld h, a
    call Xorshift
    ld a, l
    ld [wRng], a
    ld a, h
    ld [wRng+1], a
    xor l
    pop hl
    ret

; RandMod: b = n (>0) -> a in 0..n-1
RandMod:
    call Rand
.loop
    cp b
    ret c
    sub b
    jr .loop

; SeedRng: inizializza il PRNG come hash di (seme mondo, b=tag, c=x, d=y).
; Lo stesso input da' sempre la stessa sequenza: e' cio' che rende
; il mondo coerente senza doverlo memorizzare. Usa a, hl.
SeedRng:
    ld a, [wWorldSeed]
    ld l, a
    ld a, [wWorldSeed+1]
    ld h, a
    ld a, h
    add b
    ld h, a
    call Xorshift
    ld a, l
    add c
    ld l, a
    call Xorshift
    ld a, h
    add d
    ld h, a
    call Xorshift
    call Xorshift
    ld a, l
    add b
    ld l, a
    call Xorshift
    call Xorshift
    ld a, h
    or l
    jr nz, .ok
    inc l
.ok
    ld a, l
    ld [wRng], a
    ld a, h
    ld [wRng+1], a
    ret

; CellAddr: hl = base, b = y, c = x, e = larghezza -> hl = &cella. Usa a, d.
CellAddr:
    ld d, 0
    ld a, b
    and a
    jr z, .x
.y
    add hl, de
    dec a
    jr nz, .y
.x
    ld a, c
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ret

; hl -> wMazePtr
SetMazePtr:
    ld a, l
    ld [wMazePtr], a
    ld a, h
    ld [wMazePtr+1], a
    ret

; =============================================================================
; GenEller: genera un labirinto perfetto wMW x wMH in [wMazePtr]
; usando l'algoritmo di Eller (una riga alla volta, insiemi per colonna).
; Il PRNG deve essere gia' inizializzato.
; =============================================================================
GenEller:
    ; azzera il buffer (tutti muri)
    ld a, [wMazePtr]
    ld l, a
    ld a, [wMazePtr+1]
    ld h, a
    ld a, [wMH]
    ld b, a
.clrRow
    ld a, [wMW]
    ld c, a
    xor a
.clrCol
    ld [hl+], a
    dec c
    jr nz, .clrCol
    dec b
    jr nz, .clrRow

    ; riga 0: ogni cella nel proprio insieme
    xor a
    ld [wNextSet], a
    ld hl, wSets
    ld a, [wMW]
    ld c, a
.initSets
    ld a, [wNextSet]
    ld [hl+], a
    inc a
    ld [wNextSet], a
    dec c
    jr nz, .initSets

    ld a, [wMazePtr]
    ld [wRowPtr], a
    ld a, [wMazePtr+1]
    ld [wRowPtr+1], a
    ld a, [wMH]
    ld [wRowsLeft], a

.row
    ld a, [wRowsLeft]
    cp 1
    ld a, 0
    jr nz, .notLast
    inc a
.notLast
    ld [wLast], a

    call EllerJoinRow
    ld a, [wLast]
    and a
    ret nz

    call EllerDown

    ; riga successiva
    ld a, [wRowPtr]
    ld l, a
    ld a, [wRowPtr+1]
    ld h, a
    ld a, [wMW]
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, l
    ld [wRowPtr], a
    ld a, h
    ld [wRowPtr+1], a
    ld hl, wRowsLeft
    dec [hl]
    jr .row

; Unisce casualmente celle adiacenti di insiemi diversi (sull'ultima riga
; le unisce tutte, cosi' il labirinto resta connesso).
EllerJoinRow:
    ld a, [wMW]
    dec a
    ret z
    ld c, a
    ld de, wSets
    ld a, [wRowPtr]
    ld l, a
    ld a, [wRowPtr+1]
    ld h, a
.loop
    ld a, [de]
    ld b, a             ; b = set[x]
    inc de
    ld a, [de]          ; set[x+1]
    cp b
    jr z, .next
    ld a, [wLast]
    and a
    jr nz, .join
    call Rand
    and 1
    jr z, .next
.join
    set 1, [hl]         ; E della cella x
    inc hl
    set 3, [hl]         ; W della cella x+1
    dec hl
    push hl
    ld a, [de]          ; insieme vecchio
    call MergeSets
    pop hl
.next
    inc hl
    dec c
    jr nz, .loop
    ret

; a = insieme vecchio, b = insieme nuovo: rinomina in tutta la riga.
MergeSets:
    push bc
    push de
    ld d, a
    ld a, [wMW]
    ld c, a
    ld hl, wSets
.l
    ld a, [hl]
    cp d
    jr nz, .n
    ld [hl], b
.n
    inc hl
    dec c
    jr nz, .l
    pop de
    pop bc
    ret

; Connessioni verticali: ogni insieme scende almeno una volta.
EllerDown:
    ; 1) scelte casuali
    ld a, [wMW]
    ld c, a
    ld hl, wDown
.rnd
    call Rand
    and 1
    ld [hl+], a
    dec c
    jr nz, .rnd

    ; 2) garantisci almeno una discesa per insieme
    ld a, [wMW]
    ld c, a
    ld de, wSets
    ld hl, wDown
.outer
    push hl
    push de
    push bc
    ld a, [de]
    ld b, a             ; insieme da verificare
    ld a, [wMW]
    ld c, a
    ld de, wSets
    ld hl, wDown
.inner
    ld a, [de]
    cp b
    jr nz, .innerNext
    ld a, [hl]
    and a
    jr nz, .found
.innerNext
    inc de
    inc hl
    dec c
    jr nz, .inner
    pop bc
    pop de
    pop hl
    ld [hl], 1          ; nessuna discesa: forzala qui
    jr .outerNext
.found
    pop bc
    pop de
    pop hl
.outerNext
    inc hl
    inc de
    dec c
    jr nz, .outer

    ; 3) apri S/N per le discese
    ld a, [wRowPtr]
    ld l, a
    ld a, [wRowPtr+1]
    ld h, a
    ld de, wDown
    ld a, [wMW]
    ld c, a
.apply
    ld a, [de]
    and a
    jr z, .applyNext
    set 2, [hl]         ; S
    push hl
    ld a, [wMW]
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    set 0, [hl]         ; N della cella sotto
    pop hl
.applyNext
    inc hl
    inc de
    dec c
    jr nz, .apply

    ; 4) chi non scende riceve un insieme nuovo
    ld hl, wSets
    ld de, wDown
    ld a, [wMW]
    ld c, a
.newSets
    ld a, [de]
    and a
    jr nz, .nsNext
    ld a, [wNextSet]
    ld [hl], a
    inc a
    ld [wNextSet], a
.nsNext
    inc hl
    inc de
    dec c
    jr nz, .newSets
    ret

; =============================================================================
; Aperture sui bordi.
; Un lato condiviso fra due celle genitore e' identificato SEMPRE dalla cella
; a ovest/nord + direzione (E oppure S). La posizione dell'apertura e' un hash
; di quel lato: le due celle vicine calcolano lo stesso valore in modo
; indipendente, quindi le aperture combaciano.
; =============================================================================

; EdgePos: b = tag, c = x, d = y, e = n -> a in 0..n-1
EdgePos:
    push de
    call SeedRng
    pop de
    ld b, e
    jp RandMod

; ChildCell: b = y, c = x -> hl = &cella in [wMazePtr] (larghezza wMW)
ChildCell:
    ld a, [wMazePtr]
    ld l, a
    ld a, [wMazePtr+1]
    ld h, a
    ld a, [wMW]
    ld e, a
    jp CellAddr

; Apre il bordo del labirinto figlio (wMW x wMH in [wMazePtr]) sui lati
; dove la cella genitore (wPBits, coordinate globali wEX/wEY) e' aperta.
OpenBorders:
    ; --- Nord: lato S della cella (x, y-1)
    ld a, [wPBits]
    bit 0, a
    jr z, .noN
    ld a, [wETagS]
    ld b, a
    ld a, [wEX]
    ld c, a
    ld a, [wEY]
    dec a
    ld d, a
    ld a, [wMW]
    ld e, a
    call EdgePos
    ld c, a
    ld b, 0
    call ChildCell
    set 0, [hl]
.noN
    ; --- Sud: lato S della cella (x, y)
    ld a, [wPBits]
    bit 2, a
    jr z, .noS
    ld a, [wETagS]
    ld b, a
    ld a, [wEX]
    ld c, a
    ld a, [wEY]
    ld d, a
    ld a, [wMW]
    ld e, a
    call EdgePos
    ld c, a
    ld a, [wMH]
    dec a
    ld b, a
    call ChildCell
    set 2, [hl]
.noS
    ; --- Ovest: lato E della cella (x-1, y)
    ld a, [wPBits]
    bit 3, a
    jr z, .noW
    ld a, [wETagE]
    ld b, a
    ld a, [wEX]
    dec a
    ld c, a
    ld a, [wEY]
    ld d, a
    ld a, [wMH]
    ld e, a
    call EdgePos
    ld b, a
    ld c, 0
    call ChildCell
    set 3, [hl]
.noW
    ; --- Est: lato E della cella (x, y)
    ld a, [wPBits]
    bit 1, a
    jr z, .noE
    ld a, [wETagE]
    ld b, a
    ld a, [wEX]
    ld c, a
    ld a, [wEY]
    ld d, a
    ld a, [wMH]
    ld e, a
    call EdgePos
    ld b, a
    ld a, [wMW]
    dec a
    ld c, a
    call ChildCell
    set 1, [hl]
.noE
    ret

; a = a * 10 (usa b)
Mul10:
    ld b, a
    add a
    add a
    add b
    add a
    ret

; =============================================================================
; Livello 0: il mondo (bordo esterno sempre chiuso)
; =============================================================================
GenWorld:
    ld b, TAG_L0
    ld c, 0
    ld d, 0
    call SeedRng
    ld a, L0_W
    ld [wMW], a
    ld a, L0_H
    ld [wMH], a
    ld hl, wL0
    call SetMazePtr
    jp GenEller

; =============================================================================
; Livello 1: la regione (wRegX, wRegY)
; =============================================================================
GenRegion:
    ld b, TAG_L1
    ld a, [wRegX]
    ld c, a
    ld a, [wRegY]
    ld d, a
    call SeedRng
    ld a, L1_W
    ld [wMW], a
    ld a, L1_H
    ld [wMH], a
    ld hl, wL1
    call SetMazePtr
    call GenEller

    ld hl, wL0
    ld a, [wRegY]
    ld b, a
    ld a, [wRegX]
    ld c, a
    ld e, L0_W
    call CellAddr
    ld a, [hl]
    ld [wPBits], a
    ld a, [wRegX]
    ld [wEX], a
    ld a, [wRegY]
    ld [wEY], a
    ld a, TAG_E1E
    ld [wETagE], a
    ld a, TAG_E1S
    ld [wETagS], a
    call OpenBorders
    jp GenCastle            ; castello + aperture alternative (castle.asm)

; =============================================================================
; Livello 2: la schermata (wScrX, wScrY) della regione corrente
; =============================================================================
GenScreen:
    ld a, [wRegX]
    call Mul10
    ld b, a
    ld a, [wScrX]
    add b
    ld [wGX], a
    ld a, [wRegY]
    call Mul10
    ld b, a
    ld a, [wScrY]
    add b
    ld [wGY], a

    ld b, TAG_L2
    ld a, [wGX]
    ld c, a
    ld a, [wGY]
    ld d, a
    call SeedRng
    ld a, L2_W
    ld [wMW], a
    ld a, L2_H
    ld [wMH], a
    ld hl, wL2
    call SetMazePtr
    call GenEller

    ld hl, wL1
    ld a, [wScrY]
    ld b, a
    ld a, [wScrX]
    ld c, a
    ld e, L1_W
    call CellAddr
    ld a, [hl]
    ld [wPBits], a
    ld a, [wGX]
    ld [wEX], a
    ld a, [wGY]
    ld [wEY], a
    ld a, TAG_E2E
    ld [wETagE], a
    ld a, TAG_E2S
    ld [wETagS], a
    ; wMazePtr/wMW/wMH puntano ancora a wL2
    ld hl, wL2
    call SetMazePtr
    ld a, L2_W
    ld [wMW], a
    ld a, L2_H
    ld [wMH], a
    call OpenBorders
    jp ComputeLevel         ; level.asm
