; =============================================================================
; maze.asm - PRNG deterministico, algoritmo di Eller, mondo e schermate
; =============================================================================
;
; Formato cella (1 byte): un bit a 1 = passaggio APERTO in quella direzione.
DEF DIR_N EQU %0001     ; bit 0
DEF DIR_E EQU %0010     ; bit 1
DEF DIR_S EQU %0100     ; bit 2
DEF DIR_W EQU %1000     ; bit 3

; Tag per separare i flussi casuali dei vari oggetti generati.
DEF TAG_L0  EQU $11     ; labirinto del mondo
DEF TAG_L2  EQU $35     ; labirinto della schermata
DEF TAG_E2E EQU $6B     ; posizione apertura su lato E tra due schermate
DEF TAG_E2S EQU $7D     ; posizione apertura su lato S tra due schermate

DEF WORLD_W EQU 100     ; il mondo: 100x100 schermate, un solo labirinto
DEF WORLD_H EQU 100
DEF WORLD_BYTES EQU WORLD_W * WORLD_H / 8       ; un bit per stanza: 1250
DEF NUM_CASTLES EQU 10  ; castelli: quadrati di 5x5 stanze (castle.asm)
DEF LAST_CASTLE EQU NUM_CASTLES - 1
DEF CASTLE_R    EQU 2   ; "raggio" del quadrato
DEF L2_W EQU 9          ; 9x8 celle -> 19x17 tile, sta in 20x18
DEF L2_H EQU 8

; Il labirinto del mondo sta nella RAM della cartuccia, in due piani di bit
; (stanza = gy * 100 + gx, bit 0 = prima stanza del byte): passaggio verso
; est e passaggio verso sud. Nord e ovest si leggono dalla stanza vicina.
; Si rigenera dal seme a ogni partita (nuova o continuata).
DEF MAZE_EPLANE EQU _SRAM + $C00
DEF MAZE_SPLANE EQU _SRAM + $1100
    ASSERT MAZE_SPLANE + WORLD_BYTES <= _SRAM + $2000

SECTION "Maze vars", WRAM0
wWorldSeed:: ds 2
wRng:        ds 2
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
wGX::        ds 1   ; stanza nel mondo (0..99)
wGY::        ds 1
; generazione del mondo
wEllY:       ds 1
wEPtr:       ds 2
wSPtr:       ds 2
wEAcc:       ds 1           ; (questi tre in fila: GenWorld)
wSAcc:       ds 1
wBitCnt:     ds 1
wWCBits:     ds 1

; Eller in O(larghezza): le celle di uno stesso insieme formano una lista
; circolare (L = precedente, R = successivo). Nella riga gli insiemi non si
; incrociano, quindi x e x+1 sono nello stesso insieme solo se R[x] = x+1.
SECTION "World HRAM", HRAM
hRBits:      ds 1           ; bit casuali ancora da usare (sopra: 1 sentinella)

SECTION "World lists", WRAM0, ALIGN[8]
wEL:         ds 128          ; L[x]
wER:         ds WORLD_W      ; R[x] (= wEL + 128)
; stanze di castello (buchi del labirinto) nella riga corrente e nella prossima
SECTION "World holes", WRAM0, ALIGN[8]
wHoleCur:    ds 128
wHoleNext:   ds WORLD_W      ; (= wHoleCur + 128)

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

; EdgePos: b = tag, c = x, d = y, e = n -> a in 1..n-2 (mai negli angoli:
; ogni varco ha una cella per parte lungo il bordo, vedi terrain.asm)
EdgePos:
    push de
    call SeedRng
    pop de
    ld a, e
    sub 2
    ld b, a
    call RandMod
    inc a
    ret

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
; Il mondo: un labirinto 100x100 generato una riga alla volta (Eller) e
; scritto nei piani di bit della SRAM. Le stanze dei castelli (wCastleG) sono
; buchi: il labirinto esterno e' un albero di tutte le altre stanze, quindi
; resta connesso qualunque castello sia chiuso. Gli interni e i cancelli dei
; castelli si aggiungono dopo (CarveCastles).
; =============================================================================
GenWorld:
    ld b, TAG_L0
    ld c, 0
    ld d, 0
    call SeedRng
    call RamOn
    ld h, HIGH(wEL)
    xor a
.init
    ld l, a
    ld [hl], a
    set 7, l
    ld [hl], a
    inc a
    cp WORLD_W
    jr nz, .init
    ld a, LOW(MAZE_EPLANE)
    ld [wEPtr], a
    ld a, HIGH(MAZE_EPLANE)
    ld [wEPtr+1], a
    ld a, LOW(MAZE_SPLANE)
    ld [wSPtr], a
    ld a, HIGH(MAZE_SPLANE)
    ld [wSPtr+1], a
    ld a, 8
    ld [wBitCnt], a
    xor a
    ldh [hRBits], a
    ld [wEllY], a
    call MarkHolesNext
.row
    ld hl, wHoleNext
    ld de, wHoleCur
    ld c, WORLD_W
.copy
    ld a, [hl+]
    ld [de], a
    inc e
    dec c
    jr nz, .copy
    ld a, [wEllY]
    inc a
    call MarkHolesNext
    ld a, [wEllY]
    sub WORLD_H - 1
    ld d, a                 ; d = 0 solo nell'ultima riga
    ld e, 0                 ; e = x
.cell
    ld c, 0                 ; bit 0 = passaggio E, bit 1 = passaggio S
    ld h, HIGH(wHoleCur)
    ld l, e
    ld a, [hl]
    and a
    jr nz, .emit            ; stanza di castello: qui tutto chiuso
    ; --- unione con la cella a destra
    ld a, e
    cp WORLD_W - 1
    jr z, .down
    inc l
    ld a, [hl]
    and a
    jr nz, .down            ; a destra c'e' un castello
    ld h, HIGH(wER)
    ld a, e
    or $80
    ld l, a
    ld a, [hl]              ; R[x]
    dec a
    cp e
    jr z, .down             ; stesso insieme
    ld a, d
    and a
    jr z, .join             ; ultima riga: si unisce tutto
    ldh a, [hRBits]         ; bit casuale (7 per ogni Rand)
    srl a
    jr nz, .rb1
    call Rand
    scf
    rra
.rb1
    ldh [hRBits], a
    jr nc, .down
.join
    call EllJoin
    set 0, c
.down
    ld a, d
    and a
    jr z, .emit
    ld h, HIGH(wHoleCur)
    ld a, e
    or $80
    ld l, a
    ld a, [hl]              ; sotto c'e' un castello?
    and a
    jr z, .canDown
    ; non puo' scendere: se e' l'ultima del suo insieme, lo passa a destra
    ; (la cella a destra dell'ultima colonna di un castello scende sempre)
    call EllAlone
    jr nz, .remove
    call EllJoin
    set 0, c
    jr .remove
.canDown
    ld h, HIGH(wEL)
    ld l, e
    ld a, [hl]
    cp e
    jr z, .goDown           ; unica dell'insieme: deve scendere
    ldh a, [hRBits]         ; bit casuale (7 per ogni Rand)
    srl a
    jr nz, .rb2
    call Rand
    scf
    rra
.rb2
    ldh [hRBits], a
    jr c, .goDown
.remove
    call EllUnlink
    jr .emit
.goDown
    set 1, c
.emit
    ld a, c
    rra
    ld hl, wEAcc
    rr [hl]
    rra
    inc hl
    rr [hl]
    inc hl                  ; wBitCnt
    dec [hl]
    call z, FlushBits
    inc e
    ld a, e
    cp WORLD_W
    jp nz, .cell
    ld hl, wEllY
    inc [hl]
    ld a, [hl]
    cp WORLD_H
    jp nz, .row
    jp RamOff

; e = x: unisce l'insieme di x+1 a quello di x
; L[x+1] = x, R[x] = x+1, L[R[x]] = L[x+1], R[L[x+1]] = R[x]. Usa a, b, hl.
EllJoin:
    ld h, HIGH(wEL)
    ld a, e
    inc a
    ld l, a
    ld b, [hl]              ; L[x+1]
    ld [hl], e
    ld a, e
    or $80
    ld l, a
    ld a, [hl]              ; R[x]
    inc e
    ld [hl], e
    dec e
    ld l, a
    ld [hl], b
    ld l, b
    set 7, l
    ld [hl], a
    ret

; e = x: toglie x dal suo insieme (non scende; sotto ricomincia da sola)
; L[R[x]] = L[x], R[L[x]] = R[x], L[x] = R[x] = x. Usa a, b, hl.
EllUnlink:
    ld h, HIGH(wEL)
    ld l, e
    ld b, [hl]              ; L[x]
    ld [hl], e
    set 7, l
    ld a, [hl]              ; R[x]
    ld [hl], e
    ld l, a
    ld [hl], b
    ld l, b
    set 7, l
    ld [hl], a
    ret

; e = x -> z se x e' l'unica cella del suo insieme
EllAlone:
    ld h, HIGH(wEL)
    ld l, e
    ld a, [hl]
    cp e
    ret

; 8 bit pronti (hl = wBitCnt): scrive un byte in ogni piano
FlushBits:
    ld [hl], 8
    ld hl, wEPtr
    ld a, [wEAcc]
    call .put
    ld hl, wSPtr
    ld a, [wSAcc]
.put
    push de
    ld e, [hl]
    inc hl
    ld d, [hl]
    ld [de], a
    inc de
    ld [hl], d
    dec hl
    ld [hl], e
    pop de
    ret

; a = riga -> wHoleNext[x] = 1 per le stanze di castello di quella riga
MarkHolesNext:
    ld d, a
    ld hl, wHoleNext
    ld b, WORLD_W
    xor a
.clr
    ld [hl+], a
    dec b
    jr nz, .clr
    ld hl, wCastleG
    ld b, NUM_CASTLES
.k
    ld a, [hl+]
    ld c, a                 ; cx
    ld a, d
    sub [hl]                ; riga - cy
    inc hl
    add CASTLE_R
    cp 2 * CASTLE_R + 1
    jr nc, .n
    push hl
    ld a, c
    sub CASTLE_R
    or $80
    ld l, a
    ld h, HIGH(wHoleNext)
    ld a, 1
    REPT 2 * CASTLE_R + 1
    ld [hl+], a
    ENDR
    pop hl
.n
    dec b
    jr nz, .k
    ret

; b = gx, c = gy, de = piano -> hl = byte in SRAM, a = maschera. Usa bc.
GridBit::
    ld a, b
    push af
    ld l, c
    ld h, 0
    ld b, h
    add hl, hl              ; *2
    add hl, hl              ; *4
    add hl, bc              ; *5
    add hl, hl              ; *10
    add hl, hl              ; *20
    add hl, bc
    add hl, bc
    add hl, bc
    add hl, bc
    add hl, bc              ; *25
    add hl, hl
    add hl, hl              ; *100
    pop af
    ld c, a
    add hl, bc
    ld a, l
    and 7
    ld b, a
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    add hl, de
    ld a, 1
    inc b
.sh
    dec b
    ret z
    add a
    jr .sh

; b = gx, c = gy, de = piano: apre il passaggio (RAM gia' abilitata)
SetGridBit:
    push bc
    call GridBit
    or [hl]
    ld [hl], a
    pop bc
    ret

; b = gx, c = gy, de = piano -> nz se il passaggio e' aperto (RAM abilitata)
TestGridBit:
    push bc
    call GridBit
    and [hl]
    pop bc
    ret

; b = gx, c = gy -> a = lati aperti della stanza (DIR_*). Preserva bc, de.
WorldCell::
    push bc
    push de
    call RamOn
    xor a
    ld [wWCBits], a
    ld de, MAZE_EPLANE
    call TestGridBit
    jr z, .noE
    ld hl, wWCBits
    set 1, [hl]
.noE
    ld de, MAZE_SPLANE
    call TestGridBit
    jr z, .noS
    ld hl, wWCBits
    set 2, [hl]
.noS
    ld a, b
    and a
    jr z, .noW
    dec b
    ld de, MAZE_EPLANE
    call TestGridBit
    jr z, .noW1
    ld hl, wWCBits
    set 3, [hl]
.noW1
    inc b
.noW
    ld a, c
    and a
    jr z, .noN
    dec c
    ld de, MAZE_SPLANE
    call TestGridBit
    jr z, .noN1
    ld hl, wWCBits
    set 0, [hl]
.noN1
    inc c
.noN
    call RamOff
    ld a, [wWCBits]
    pop de
    pop bc
    ret

; =============================================================================
; La schermata (wGX, wGY)
; =============================================================================
GenScreen:
    ld a, [wGX]
    ld b, a
    ld a, [wGY]
    ld c, a
    call CastleAt           ; castle.asm
    ld [wCurCastle], a
    cp $FF
    jr z, .noCastle
    add a
    ld hl, wCastleG
    call AddAToHL
    ld a, [hl+]
    ld [wCastleCX], a
    ld a, [hl]
    ld [wCastleCY], a
.noCastle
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

    ld a, [wGX]
    ld b, a
    ld [wEX], a
    ld a, [wGY]
    ld c, a
    ld [wEY], a
    call WorldCell
    ld [wPBits], a
    ld a, TAG_E2E
    ld [wETagE], a
    ld a, TAG_E2S
    ld [wETagS], a
    ; wMazePtr/wMW/wMH puntano ancora a wL2
    call OpenBorders
    call ComputeLevel       ; level.asm
    jp SetupTerrain         ; terrain.asm
