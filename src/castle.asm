; =============================================================================
; castle.asm - i 10 castelli: quadrati di 5x5 stanze
; =============================================================================
;
; Le posizioni dipendono solo dal seme. Si parte nel centro del primo
; castello, che puo' stare in qualunque punto del mondo; ogni castello dista
; dal precedente fra 28 e 60 passi e da tutti gli altri almeno 26. Il centro
; sta fra 3 e 96, cosi' attorno a ogni castello c'e' sempre almeno un giro di
; stanze esterne.
;
; Nel labirinto del mondo (GenWorld) le stanze dei castelli sono buchi: il
; mondo esterno e' un albero connesso anche con tutti i castelli chiusi.
; Ogni castello ha poi un suo labirinto 5x5 e due ingressi su due lati
; diversi, protetti dal suo terreno (terrain.asm). Si entra nel castello k
; con l'oggetto dato dal centro del castello k-1; l'ultimo custodisce la
; stella.

DEF TAG_CASTLE  EQU $91
DEF TAG_CASTLE2 EQU $93
DEF CASTLE_SIDE EQU 2 * CASTLE_R + 1

SECTION "Castle vars", WRAM0
wCastleG::  ds NUM_CASTLES * 2  ; gx, gy del centro di ogni castello, in ordine
wCastleCX:: ds 1                ; centro del castello della stanza corrente
wCastleCY:: ds 1
wCurCastle:: ds 1               ; castello della stanza corrente ($FF = fuori)
wKeys::     ds 1                ; castelli conquistati (oggetti presi)
wPK:        ds 1
wTry:       ds 2
wCand:      ds 2
wGateSide:  ds 1

SECTION "Castle code", ROM0

AddAToHL:
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ret

; Sceglie i centri dei castelli (wCastleG). Il primo e' la partenza, in un
; punto qualsiasi del mondo; ogni altro sta fra 28 e 60 passi dal precedente
; (per i primi 256 tentativi) e ad almeno 26 da tutti gli altri (per i primi
; 1024; poi basta 16, che e' sempre possibile).
DEF CASTLE_MIN_D  EQU 26
DEF CASTLE_MIN_D2 EQU 16
DEF CASTLE_NEAR   EQU 28
DEF CASTLE_FAR    EQU 60
PlaceCastles:
    ld b, TAG_CASTLE
    ld c, 0
    ld d, 0
    call SeedRng
    xor a
    ld [wPK], a
.castle
    xor a
    ld [wTry], a
    ld [wTry+1], a
.try
    ld hl, wTry
    inc [hl]
    jr nz, .t1
    inc hl
    inc [hl]
.t1
    ld b, WORLD_W - 6
    call RandMod
    add 3
    ld [wCand], a
    ld b, WORLD_H - 6
    call RandMod
    add 3
    ld [wCand+1], a
    ld a, [wPK]
    and a
    jr z, .ok               ; il primo: dovunque
    ; distanza dal precedente (per i primi 256 tentativi)
    ld a, [wTry+1]
    and a
    jr nz, .noPrev
    ld a, [wPK]
    dec a
    call CandDist
    cp CASTLE_NEAR
    jr c, .try
    cp CASTLE_FAR + 1
    jr nc, .try
.noPrev
    ; lontano da tutti gli altri
    ld d, CASTLE_MIN_D
    ld a, [wTry+1]
    cp 4
    jr c, .dok
    ld d, CASTLE_MIN_D2
.dok
    ld a, [wPK]
    ld c, a
.far
    dec c
    ld a, c
    call CandDist
    cp d
    jr c, .try
    ld a, c
    and a
    jr nz, .far
.ok
    ld a, [wPK]
    add a
    ld hl, wCastleG
    call AddAToHL
    ld a, [wCand]
    ld [hl+], a
    ld a, [wCand+1]
    ld [hl], a
    ld a, [wPK]
    inc a
    ld [wPK], a
    cp NUM_CASTLES
    jp nz, .castle
    ret

; a = castello -> a = distanza di Manhattan fra il suo centro e wCand. Usa b, hl.
CandDist:
    add a
    ld hl, wCastleG
    call AddAToHL
    ld a, [wCand]
    sub [hl]
    jr nc, .x
    cpl
    inc a
.x
    ld b, a
    inc hl
    ld a, [wCand+1]
    sub [hl]
    jr nc, .y
    cpl
    inc a
.y
    add b
    ret

; b = gx, c = gy -> a = castello che contiene la stanza, $FF se nessuno.
; Preserva bc, de, hl.
CastleAt::
    push de
    push hl
    ld hl, wCastleG
    ld d, 0
.l
    ld a, b
    sub [hl]
    inc hl
    add CASTLE_R
    cp CASTLE_SIDE
    jr nc, .n
    ld a, c
    sub [hl]
    add CASTLE_R
    cp CASTLE_SIDE
    jr nc, .n
    ld a, d
    jr .done
.n
    inc hl
    inc d
    ld a, d
    cp NUM_CASTLES
    jr nz, .l
    ld a, $FF
.done
    pop hl
    pop de
    ret

; Interni e ingressi dei castelli, nei piani di bit del mondo.
CarveCastles:
    xor a
    ld [wPK], a
.k
    ld b, TAG_CASTLE2
    ld c, a
    ld d, 0
    call SeedRng
    ld a, CASTLE_SIDE
    ld [wMW], a
    ld [wMH], a
    ld hl, wL2
    call SetMazePtr
    call GenEller
    ld a, [wPK]
    add a
    ld hl, wCastleG
    call AddAToHL
    ld a, [hl+]
    ld [wCastleCX], a
    ld a, [hl]
    ld [wCastleCY], a
    call RamOn
    ld hl, wL2
    ld a, [wCastleCY]
    sub CASTLE_R
    ld c, a                 ; gy
    ld e, 0                 ; riga del castello
.y
    ld a, [wCastleCX]
    sub CASTLE_R
    ld b, a                 ; gx
    ld d, 0                 ; colonna
.x
    push de
    ld a, [hl]
    push hl
    push af
    and DIR_E
    jr z, .noE
    ld de, MAZE_EPLANE
    call SetGridBit
.noE
    pop af
    and DIR_S
    jr z, .noS
    ld de, MAZE_SPLANE
    call SetGridBit
.noS
    pop hl
    pop de
    inc hl
    inc b
    inc d
    ld a, d
    cp CASTLE_SIDE
    jr nz, .x
    inc c
    inc e
    ld a, e
    cp CASTLE_SIDE
    jr nz, .y
    ; due ingressi su due lati diversi
    call Rand
    and 3
    ld [wGateSide], a
    call OpenGate
    ld b, 3
    call RandMod
    inc a
    ld b, a
    ld a, [wGateSide]
    add b
    and 3
    call OpenGate
    call RamOff
    ld a, [wPK]
    inc a
    ld [wPK], a
    cp NUM_CASTLES
    jp nz, .k
    ret

; a = lato (0 N, 1 E, 2 S, 3 W): apre un passaggio fra il castello
; (wCastleCX, wCastleCY) e l'esterno in una posizione casuale del lato.
OpenGate:
    push af
    ld b, CASTLE_SIDE - 2
    call RandMod
    sub CASTLE_R - 1
    ld e, a                 ; -1..1 lungo il lato: mai negli angoli, cosi'
                            ; i due varchi stanno in due stanze diverse
    pop af
    ld d, a
    ld a, [wCastleCX]
    ld b, a
    ld a, [wCastleCY]
    ld c, a
    ld a, d
    and 1
    jr nz, .vertical
    ; N o S: passaggio sud della stanza (cx+e, cy-3) o (cx+e, cy+2)
    ld a, b
    add e
    ld b, a
    ld a, d
    and a
    ld a, c
    jr nz, .south
    sub CASTLE_R + 1
    jr .s
.south
    add CASTLE_R
.s
    ld c, a
    ld de, MAZE_SPLANE
    jp SetGridBit
.vertical
    ; E o W: passaggio est della stanza (cx+2, cy+e) o (cx-3, cy+e)
    ld a, c
    add e
    ld c, a
    ld a, d
    cp 1
    ld a, b
    jr z, .east
    sub CASTLE_R + 1
    jr .e
.east
    add CASTLE_R
.e
    ld b, a
    ld de, MAZE_EPLANE
    jp SetGridBit

; a = castello della stanza corrente ($FF fuori)
CastleIndex:
    ld a, [wCurCastle]
    ret

; carry se il castello della stanza corrente e' chiuso per il giocatore
IsCastleClosed:
    call CastleIndex
    ld b, a
    ld a, [wKeys]
    cp b
    ret

; Oggetto nel centro del castello della stanza corrente:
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
