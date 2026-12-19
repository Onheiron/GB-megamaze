; =============================================================================
; castle.asm - castelli: aree "circolari" di raggio 2 chiuse da cancelli
; =============================================================================
;
; Ogni regione (cella del livello 0) contiene esattamente un castello: le
; stanze a distanza di Manhattan <= 2 da un centro (cx, cy). Il centro sta fra
; 3 e 6, quindi il castello non tocca mai il bordo della regione: i passaggi
; fra regioni non entrano mai in un castello.
;
; Il labirinto di Eller e' un albero: chiudere il castello taglierebbe il
; mondo. Dopo la generazione della regione si etichettano le componenti
; connesse separatamente FUORI e DENTRO il castello (senza attraversare il
; confine), poi si aprono muri casuali fra componenti diverse finche' ognuna
; delle due parti e' connessa. I passaggi rimasti sul confine sono i cancelli.
;
; Ordine: a serpentina sulle regioni (riga 0 da sinistra, riga 1 da destra...),
; cosi' il castello successivo e' sempre in una regione adiacente.

DEF TAG_CASTLE  EQU $91
DEF NUM_CASTLES EQU L0_W * L0_H
DEF LAST_CASTLE EQU NUM_CASTLES - 1

SECTION "Castle vars", WRAM0
wCastleCX:: ds 1
wCastleCY:: ds 1
wCMask::    ds L1_W * L1_H      ; 1 = stanza del castello
wLab:       ds L1_W * L1_H      ; etichette delle componenti connesse
wPass:      ds 1
wAny:       ds 1
wKeys::     ds 1                ; chiavi raccolte = castelli apribili - 1

SECTION "Castle code", ROM0

AddAToHL:
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ret

; Dopo GenRegion: sceglie il castello e ripara la connettivita' di wL1.
GenCastle:
    ld a, [wRegX]
    ld c, a
    ld a, [wRegY]
    ld d, a
    call CastleCenter       ; level.asm
    ld a, b
    ld [wCastleCX], a
    ld a, c
    ld [wCastleCY], a

    ; maschera del rombo
    ld hl, wCMask
    ld d, 0
.maskY
    ld e, 0
.maskX
    ld a, [wCastleCX]
    sub e
    jr nc, .ax
    cpl
    inc a
.ax
    ld b, a
    ld a, [wCastleCY]
    sub d
    jr nc, .ay
    cpl
    inc a
.ay
    add b
    cp 3
    ld a, 0
    jr nc, .out
    inc a
.out
    ld [hl+], a
    inc e
    ld a, e
    cp L1_W
    jr nz, .maskX
    inc d
    ld a, d
    cp L1_H
    jr nz, .maskY

    ; etichette iniziali: ogni cella e' una componente
    ld hl, wLab
    xor a
.initLab
    ld [hl+], a
    inc a
    cp L1_W * L1_H
    jr nz, .initLab

    ; fase 1: unisci lungo i passaggi gia' aperti che non attraversano il confine
    ld hl, wL1
    ld c, 0                 ; c = indice cella
    ld d, 0                 ; d = y
.p1y
    ld e, 0                 ; e = x
.p1x
    ld a, e
    cp L1_W - 1
    jr z, .p1s
    bit 1, [hl]
    jr z, .p1s
    ld b, c
    inc b
    call SameMask
    jr nz, .p1s
    call LabMerge
.p1s
    ld a, d
    cp L1_H - 1
    jr z, .p1n
    bit 2, [hl]
    jr z, .p1n
    ld a, c
    add L1_W
    ld b, a
    call SameMask
    jr nz, .p1n
    call LabMerge
.p1n
    inc hl
    inc c
    inc e
    ld a, e
    cp L1_W
    jr nz, .p1x
    inc d
    ld a, d
    cp L1_H
    jr nz, .p1y

    ; fase 2: aperture alternative fra componenti diverse
    xor a
    ld [wPass], a
.pass
    xor a
    ld [wAny], a
    ld hl, wL1
    ld c, 0
    ld d, 0
.p2y
    ld e, 0
.p2x
    ld a, e
    cp L1_W - 1
    jr z, .p2s
    bit 1, [hl]
    jr nz, .p2s
    ld b, c
    inc b
    call SameMask
    jr nz, .p2s
    call LabSame
    jr z, .p2s
    call Accept
    jr c, .p2s
    set 1, [hl]
    inc hl
    set 3, [hl]
    dec hl
    call LabMerge
.p2s
    ld a, d
    cp L1_H - 1
    jr z, .p2n
    bit 2, [hl]
    jr nz, .p2n
    ld a, c
    add L1_W
    ld b, a
    call SameMask
    jr nz, .p2n
    call LabSame
    jr z, .p2n
    call Accept
    jr c, .p2n
    set 2, [hl]
    push hl
    ld a, L1_W
    call AddAToHL
    set 0, [hl]
    pop hl
    call LabMerge
.p2n
    inc hl
    inc c
    inc e
    ld a, e
    cp L1_W
    jr nz, .p2x
    inc d
    ld a, d
    cp L1_H
    jr nz, .p2y
    ld hl, wPass
    inc [hl]
    ld a, [wAny]
    and a
    jr nz, .pass
    ret

; Nei primi passaggi accetta un candidato su 4 (aperture sparse e casuali),
; dal quarto in poi tutti. nc = accetta, c = rimanda.
Accept:
    ld a, [wPass]
    cp 3
    ret nc
    call Rand
    and 3
    ret z
    ld a, 1
    ld [wAny], a
    scf
    ret

; c = i, b = j -> z se stessa maschera (entrambe dentro o entrambe fuori)
SameMask:
    push de
    push hl
    ld hl, wCMask
    ld a, c
    call AddAToHL
    ld d, [hl]
    ld hl, wCMask
    ld a, b
    call AddAToHL
    ld a, [hl]
    cp d
    pop hl
    pop de
    ret

; c = i, b = j -> z se stessa componente
LabSame:
    push de
    push hl
    ld hl, wLab
    ld a, c
    call AddAToHL
    ld d, [hl]
    ld hl, wLab
    ld a, b
    call AddAToHL
    ld a, [hl]
    cp d
    pop hl
    pop de
    ret

; c = i, b = j: unisce le due componenti (rinomina quella di j)
LabMerge:
    push bc
    push de
    push hl
    ld hl, wLab
    ld a, c
    call AddAToHL
    ld d, [hl]
    ld hl, wLab
    ld a, b
    call AddAToHL
    ld a, [hl]
    cp d
    jr z, .done
    ld e, a
    ld hl, wLab
    ld b, L1_W * L1_H
.l
    ld a, [hl]
    cp e
    jr nz, .n
    ld [hl], d
.n
    inc hl
    dec b
    jr nz, .l
.done
    pop hl
    pop de
    pop bc
    ret

; --- Ordine dei castelli -----------------------------------------------------
;
; I castelli formano un cammino hamiltoniano casuale sulla griglia 10x10 delle
; regioni: ogni regione compare una volta, e due castelli consecutivi stanno
; in regioni adiacenti. Il cammino parte dalla regione (0,0), dove comincia il
; giocatore.
;
; Si parte dalla serpentina e si applicano ORDER_ITERS mosse "backbite"
; sull'estremo finale: si sceglie un vicino N dell'ultima regione; se N e' in
; posizione j del cammino (e non e' la penultima), si inverte il tratto
; j+1..99. Il risultato e' ancora un cammino hamiltoniano con lo stesso inizio.
;
; Le regioni sono codificate come ry*16 + rx. Le due tabelle (indice ->
; regione e regione -> indice) sono allineate a 256 byte, cosi' l'indice e'
; direttamente il byte basso dell'indirizzo.

DEF TAG_ORDER   EQU $B5
DEF ORDER_ITERS EQU 1000

SECTION "Castle order", WRAM0, ALIGN[8]
wCastleOrd::  ds NUM_CASTLES        ; indice -> regione
SECTION "Castle rank", WRAM0, ALIGN[8]
wCastleRank:: ds 10 * 16            ; regione -> indice

SECTION "Castle order code", ROM0

; a = indice -> b = ry, c = rx nella serpentina (solo per l'ordine iniziale)
SnakeRegion:
    ld b, 0
.div
    cp L0_W
    jr c, .rem
    sub L0_W
    inc b
    jr .div
.rem
    ld c, a
    bit 0, b
    ret z
    cpl
    add L0_W
    ld c, a
    ret

; Costruisce l'ordine dei castelli. Richiede wWorldSeed.
BuildCastleOrder::
    ld hl, wCastleOrd
    xor a
.snake
    push af
    call SnakeRegion
    ld a, b
    swap a
    or c
    ld [hl+], a
    pop af
    inc a
    cp NUM_CASTLES
    jr nz, .snake
    ld hl, wCastleOrd
.rank
    ld a, [hl]
    ld e, a
    ld d, HIGH(wCastleRank)
    ld a, l
    ld [de], a
    inc l
    ld a, l
    cp NUM_CASTLES
    jr nz, .rank
    ld b, TAG_ORDER
    ld c, 0
    ld d, 0
    call SeedRng
    ld bc, ORDER_ITERS
.iter
    push bc
    call Backbite
    pop bc
    dec bc
    ld a, b
    or c
    jr nz, .iter
    ret

Backbite:
    ld a, [wCastleOrd + NUM_CASTLES - 1]
    ld e, a                 ; ultima regione
    call Rand
    and 3
    jr z, .left
    dec a
    jr z, .right
    dec a
    jr z, .up
    ld a, e                 ; giu'
    add 16
    cp 10 * 16
    ret nc
    jr .have
.up
    ld a, e
    sub 16
    ret c
    jr .have
.left
    ld a, e
    and $0F
    ret z
    ld a, e
    dec a
    jr .have
.right
    ld a, e
    and $0F
    cp L0_W - 1
    ret z
    ld a, e
    inc a
.have
    ld l, a
    ld h, HIGH(wCastleRank)
    ld a, [hl]              ; j
    cp NUM_CASTLES - 2
    ret nc                  ; e' la penultima: niente da fare
    inc a
    ld e, a                 ; lo = j + 1
    ld d, NUM_CASTLES - 1   ; hi
.rev
    ld a, e
    cp d
    ret nc
    ld h, HIGH(wCastleOrd)
    ld l, e
    ld b, [hl]
    ld l, d
    ld c, [hl]
    ld [hl], b
    ld l, e
    ld [hl], c
    ld h, HIGH(wCastleRank)
    ld l, c
    ld [hl], e
    ld l, b
    ld [hl], d
    inc e
    dec d
    jr .rev

; a = indice del castello della regione corrente. Usa bc.
CastleIndex:
    ld a, [wRegY]
    swap a
    ld c, a
    ld a, [wRegX]
    or c
    ld c, a
    ld b, HIGH(wCastleRank)
    ld a, [bc]
    ret

; a = indice -> b = riga (y), c = colonna (x) della regione del castello
CastleRegion:
    ld c, a
    ld b, HIGH(wCastleOrd)
    ld a, [bc]
    ld b, a
    and $0F
    ld c, a
    ld a, b
    swap a
    and $0F
    ld b, a
    ret

; carry se il castello della regione corrente e' chiuso per il giocatore
IsCastleClosed:
    call CastleIndex
    ld b, a
    ld a, [wKeys]
    cp b
    ret

; Oggetto nel centro del castello della regione corrente:
; a = 0 nessuno, 1 chiave (non ancora presa), 2 stella (ultimo castello)
DEF ITEM_NONE EQU 0
DEF ITEM_KEY  EQU 1
DEF ITEM_STAR EQU 2
RegionItem:
    call CastleIndex
    cp LAST_CASTLE
    jr nz, .key
    ld a, ITEM_STAR
    ret
.key
    ld b, a
    ld a, [wKeys]
    cp b
    ld a, ITEM_KEY
    ret z
    ret c
    xor a
    ret
