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
wTry:       ds 2
wCand:      ds 2
wGateSide:  ds 1

SECTION "Castle code", ROM0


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
    ldh [hPK], a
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
    rst RstRandMod
    add 3
    ld [wCand], a
    ld b, WORLD_H - 6
    rst RstRandMod
    add 3
    ld [wCand+1], a
    ldh a, [hPK]
    and a
    jr z, .ok               ; il primo: dovunque
    ; distanza dal precedente (per i primi 256 tentativi)
    ld a, [wTry+1]
    and a
    jr nz, .noPrev
    ldh a, [hPK]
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
    ldh a, [hPK]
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
    ldh a, [hPK]
    add a
    ld hl, wCastleG
    rst AddAToHL
    ld a, [wCand]
    ld [hl+], a
    ld a, [wCand+1]
    ld [hl], a
    ldh a, [hPK]
    inc a
    ldh [hPK], a
    cp NUM_CASTLES
    jp nz, .castle
    ret

; a = castello -> a = distanza di Manhattan fra il suo centro e wCand. Usa b, hl.
CandDist:
    add a
    ld hl, wCastleG
    rst AddAToHL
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
    ld hl, wCastleG + 2         ; (il primo e' solo la partenza)
    ld d, 1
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
    ld a, 1                     ; (il primo e' solo la partenza)
    ldh [hPK], a
.k
    ld b, TAG_CASTLE2
    ld c, a
    ld d, 0
    call SeedRng
    ld a, CASTLE_SIDE
    ldh [hMW], a
    ldh [hMH], a
    ld hl, wL2
    call SetMazePtr
    call GenEller
    ldh a, [hPK]
    add a
    ld hl, wCastleG
    rst AddAToHL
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
    rst RstRand
    and 3
    ld [wGateSide], a
    call OpenGate
    ld b, 3
    rst RstRandMod
    inc a
    ld b, a
    ld a, [wGateSide]
    add b
    and 3
    call OpenGate
    call RamOff
    ldh a, [hPK]
    inc a
    ldh [hPK], a
    cp NUM_CASTLES
    jp nz, .k
    ret

; a = lato (0 N, 1 E, 2 S, 3 W): apre un passaggio fra il castello
; (wCastleCX, wCastleCY) e l'esterno in una posizione casuale del lato.
OpenGate:
    push af
    ld b, CASTLE_SIDE - 2
    rst RstRandMod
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
    ldh a, [hCurCastle]
    ret

; carry se il castello della stanza corrente e' chiuso per il giocatore
IsCastleClosed:
    call CastleIndex
    ld b, a
    ldh a, [hKeys]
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
    ld a, ITEM_STAR
    ret z
    xor a
    ret

; -----------------------------------------------------------------------------
; Stanze degli oggetti per i terreni
; -----------------------------------------------------------------------------
; L'oggetto k (1..9) apre il terreno del castello k. Sta in una stanza esterna
; vicina al castello k (a 3..12 stanze dal centro) e del suo livello (k + 1),
; dal seme; compare solo dopo il boss del castello k-1 (il primo subito).
DEF TAG_ITEMR    EQU $4D
DEF ITEMR_SPAN   EQU 25         ; quadrato di ricerca attorno al castello
DEF ITEMR_TRIES  EQU 64         ; poi va bene qualunque livello
DEF NUM_ITEMS    EQU NUM_CASTLES - 1

SECTION "Item room vars", WRAM0
wItemRm::   ds NUM_ITEMS * 2    ; gx, gy della stanza dell'oggetto k (da 1)
wItemTX::   ds 1                ; tile dell'oggetto nella stanza corrente
wItemTY::   ds 1
wIRTry:     ds 1
wIRSave:    ds 4

SECTION "Item room code", ROM0

; Dopo PlaceCastles. Usa hGX/hGY/hLevel/hCurCastle, rimessi come erano.
PlaceItemRooms::
    ldh a, [hGX]
    ld [wIRSave], a
    ldh a, [hGY]
    ld [wIRSave+1], a
    ldh a, [hLevel]
    ld [wIRSave+2], a
    ldh a, [hCurCastle]
    ld [wIRSave+3], a
    ld a, $FF
    ldh [hCurCastle], a
    ld a, 1
    ldh [hPK], a                ; k
.item
    ld b, TAG_ITEMR
    ldh a, [hPK]
    ld c, a
    ld d, 0
    call SeedRng
    xor a
    ld [wIRTry], a
.try
    ld hl, wIRTry
    inc [hl]
    jr z, .item                 ; (non succede: dopo ITEMR_TRIES basta)
    ldh a, [hPK]
    dec a                       ; attorno al castello precedente
    call CastleCenterBC
    ld b, ITEMR_SPAN
    rst RstRandMod
    sub ITEMR_SPAN / 2
    ld d, a                     ; dx
    ld b, ITEMR_SPAN
    rst RstRandMod
    sub ITEMR_SPAN / 2
    ld e, a                     ; dy
    ; almeno 3 stanze dal centro (fuori dal castello e dai suoi ingressi)
    ld a, d
    call AbsA
    cp CASTLE_R + 1
    jr nc, .far
    ld a, e
    call AbsA
    cp CASTLE_R + 1
    jr c, .try
.far
    ldh a, [hPK]
    dec a
    call CastleCenterBC
    ld a, b
    add d
    cp WORLD_W
    jr nc, .try                 ; (anche i negativi)
    ld b, a
    ld a, c
    add e
    cp WORLD_H
    jr nc, .try
    ld c, a
    call CastleAt
    inc a
    jr nz, .try
    ld a, b
    or c
    jr z, .try
    ld a, b
    ldh [hGX], a
    ld a, c
    ldh [hGY], a
    ld a, [wIRTry]
    cp ITEMR_TRIES
    jr nc, .ok
    push bc
    call ComputeLevel
    pop bc
    ldh a, [hPK]
    inc a
    ld d, a
    ldh a, [hLevel]
    cp d
    jr nz, .try
.ok
    ldh a, [hPK]
    dec a
    add a
    ld hl, wItemRm
    rst AddAToHL
    ld [hl], b
    inc hl
    ld [hl], c
    ldh a, [hPK]
    inc a
    ldh [hPK], a
    cp NUM_ITEMS + 1
    jp nz, .item
    ld a, [wIRSave]
    ldh [hGX], a
    ld a, [wIRSave+1]
    ldh [hGY], a
    ld a, [wIRSave+2]
    ldh [hLevel], a
    ld a, [wIRSave+3]
    ldh [hCurCastle], a
    ret

; a -> |a| (con segno)
AbsA::
    bit 7, a
    ret z
    cpl
    inc a
    ret

; nz se il prossimo oggetto (hKeys + 1) e' gia' in giro: il primo subito,
; gli altri dopo il boss del castello hKeys
ItemAvailable::
    ldh a, [hKeys]
    cp NUM_ITEMS
    jr nc, .no
    and a
    jr z, .yes
    call BossBit
    and [hl]
    ret
.yes
    or 1
    ret
.no
    xor a
    ret

; hKeys < NUM_ITEMS -> b, c = stanza del prossimo oggetto
NextItemRoom::
    ldh a, [hKeys]
    add a
    ld hl, wItemRm
    rst AddAToHL
    ld b, [hl]
    inc hl
    ld c, [hl]
    ret

; z se nella stanza corrente c'e' il prossimo oggetto da prendere
IsItemRoomHere::
    call ItemAvailable
    jr z, .no
    call NextItemRoom
    ldh a, [hGX]
    cp b
    ret nz
    ldh a, [hGY]
    cp c
    ret
.no
    or 1
    ret

; a = castello -> nz se conquistato (il primo lo e' sempre). Usa hl, b.
CastleWon::
    and a
    jr z, .yes
    call BossBit
    and [hl]
    ret
.yes
    or 1
    ret

; Sulle mappe, con percezione >= 1: nz e b, c = stanza del prossimo oggetto
KeyMarker::
    ld a, [wStat + ST_PER]
    and a
    ret z
    call ItemAvailable
    ret z
    call NextItemRoom
    or 1
    ret
