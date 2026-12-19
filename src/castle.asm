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
    ld b, TAG_CASTLE
    ld a, [wRegX]
    ld c, a
    ld a, [wRegY]
    ld d, a
    call SeedRng
    ld b, 4
    call RandMod
    add 3
    ld [wCastleCX], a
    ld b, 4
    call RandMod
    add 3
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

; a = indice del castello della regione corrente (ordine a serpentina)
CastleIndex:
    ld a, [wRegY]
    call Mul10
    ld c, a
    ld a, [wRegY]
    and 1
    ld a, [wRegX]
    jr z, .even
    cpl
    add L0_W                ; 9 - x
.even
    add c
    ret

; a = indice -> b = riga (y), c = colonna (x) della regione del castello
CastleRegion:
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
