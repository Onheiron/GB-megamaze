; Strumenti (bit di hTools)
DEF TOOLB_LANTERN EQU 0     ; lanterna: di notte la luce arriva piu' lontano
DEF TOOLB_RAFT    EQU 1     ; zattera: si cammina sull'acqua
DEF TOOLB_PICK    EQU 2     ; piccone: rompe i massi

; =============================================================================
; save.asm - salvataggio nella RAM a batteria della cartuccia (MBC1, 8 KB)
; =============================================================================
;
; Il mondo si rigenera dal seme, quindi si salva pochissimo:
;   $A000  "MZ10"                       firma (cambia se cambia il formato)
;   $A004  campi di SaveFields, in ordine
;   $A0FF  checksum dei campi
;   $A100  1250 byte: un bit per stanza. Con uno speciale dal seme: forziere
;          aperto, pietra usata; senza, con un guardiano: sconfitto;
;          altrimenti: c'e' il forziere della fortuna
;   $A600  pietre del teletrasporto attive
;   $A700  1250 byte: mappa delle direzioni, bit 0 (nav.asm): non si salva
;   $AC00, $B100  labirinto del mondo (maze.asm): si rigenera, non si salva
;   $B600  1250 byte: un bit per stanza (gia' visitata: fuori dalla nebbia)
;   $BB00  1250 byte: mappa delle direzioni, bit 1 (nav.asm): non si salva
;
; La RAM della cartuccia si abilita solo per il tempo dell'accesso, come
; vuole l'MBC1: cosi' un reset o lo spegnimento a meta' gioco non la sporca.

DEF SAVE_MAGIC   EQU _SRAM
DEF SAVE_DATA    EQU _SRAM + 4
DEF SAVE_SUM     EQU _SRAM + $FF
DEF SAVE_CHESTS  EQU _SRAM + $100
DEF CHEST_BYTES  EQU WORLD_BYTES                       ; 1250
DEF SAVE_TELE    EQU _SRAM + $600   ; n, poi n voci (gx, gy, livello, bioma)
DEF NAV_P0       EQU _SRAM + $700   ; direzioni verso il bersaglio, bit 0
    ASSERT NAV_P0 + CHEST_BYTES <= MAZE_EPLANE
DEF SAVE_SEEN    EQU _SRAM + $1600  ; un bit per stanza: visitata
    ASSERT MAZE_SPLANE + WORLD_BYTES <= SAVE_SEEN
DEF NAV_P1       EQU _SRAM + $1B00  ; bit 1
    ASSERT SAVE_SEEN + CHEST_BYTES <= NAV_P1
    ASSERT NAV_P1 + CHEST_BYTES <= _SRAM + $2000
DEF TELE_MAX     EQU 14
    ASSERT SAVE_CHESTS + CHEST_BYTES <= SAVE_TELE

SECTION "Save code", ROM0

; (indirizzo, numero di byte) di ogni campo salvato; 0 = fine
SaveFields:
    dw wWorldSeed
    db 2
    dw wNavMode                 ; bersaglio della freccia (modo, stanza)
    db 3
    dw wSpawnX                  ; dove si rinasce (ultima pietra toccata)
    db 2
    dw hGX
    db 1
    dw hGY
    db 1
    dw wEntryPX
    db 1
    dw wEntryPY
    db 1
    dw hKeys
    db 1
    dw hHearts
    db 1
    dw hTools
    db 1
    dw hPotions
    db 1
    dw wBItem
    db 1
    dw wClock
    db 2
    dw wBosses
    db 2
    dw wPStats
    db wPStatsEnd - wPStats
    dw 0

SaveMagic:
    db "MZ11"

RamOn:
    ld a, CART_RAM_ON
    ld [rRAMG], a
    ret

RamOff:
    ld a, CART_RAM_OFF
    ld [rRAMG], a
    ret

; Scrive lo stato. Preserva bc, de, hl.
SaveGame:
    push bc
    push de
    push hl
    call RamOn
    ld hl, SaveMagic
    ld de, SAVE_MAGIC
    ld bc, 4
    call Memcpy
    ld de, SAVE_DATA
    ld hl, SaveFields
.field
    call NextField          ; hl' = campo, b = byte; z = fine
    jr z, .done
    push hl
    ld a, [wSvPtr]
    ld l, a
    ld a, [wSvPtr+1]
    ld h, a
.c
    ld a, [hl+]
    ld [de], a
    inc de
    dec b
    jr nz, .c
    pop hl
    jr .field
.done
    call SumFields
    ld [SAVE_SUM], a
    call RamOff
    pop hl
    pop de
    pop bc
    ret

; Ripristina lo stato salvato (va verificato prima con CheckSave)
LoadGame:
    call RamOn
    ld de, SAVE_DATA
    ld hl, SaveFields
.field
    call NextField
    jr z, .done
    push hl
    ld a, [wSvPtr]
    ld l, a
    ld a, [wSvPtr+1]
    ld h, a
.c
    ld a, [de]
    inc de
    ld [hl+], a
    dec b
    jr nz, .c
    pop hl
    jr .field
.done
    jp RamOff

; hl = voce della tabella -> wSvPtr = indirizzo del campo, b = byte,
; hl = voce successiva; z se la tabella e' finita
NextField:
    ld a, [hl+]
    ld [wSvPtr], a
    ld b, a
    ld a, [hl+]
    ld [wSvPtr+1], a
    or b
    ret z
    ld a, [hl+]
    ld b, a
    ret                     ; nz: b > 0

; a = checksum dei dati in SRAM (RAM gia' abilitata)
SumFields:
    ld hl, SaveFields
    ld c, 0                 ; lunghezza totale
.len
    call NextField
    jr z, .sum
    ld a, c
    add b
    ld c, a
    jr .len
.sum
    ld hl, SAVE_DATA
    ld b, $5A
.s
    ld a, b
    rlca
    add [hl]
    ld b, a
    inc hl
    dec c
    jr nz, .s
    ld a, b
    ret

; nc se c'e' un salvataggio valido
CheckSave:
    call RamOn
    ld hl, SaveMagic
    ld de, SAVE_MAGIC
    ld b, 4
.m
    ld a, [de]
    cp [hl]
    jr nz, .bad
    inc hl
    inc de
    dec b
    jr nz, .m
    call SumFields
    ld b, a
    ld a, [SAVE_SUM]
    cp b
    jr nz, .bad
    call RamOff
    and a
    ret
.bad
    call RamOff
    scf
    ret

; Nuova partita: nessun forziere aperto
ClearChests:
    call RamOn
    ld hl, SAVE_CHESTS
    ld bc, CHEST_BYTES
    xor a
    call Memset
    ld hl, SAVE_SEEN
    ld bc, CHEST_BYTES
    xor a
    call Memset
    xor a
    ld [SAVE_TELE], a           ; nessuna pietra del teletrasporto attiva
    jp RamOff

; Bit della stanza corrente nel registro dei forzieri:
; hl = byte in SRAM, a = maschera. Stanza = gy * 100 + gx.
ChestBit:
    ld de, SAVE_CHESTS
; de = base del registro -> hl = byte in SRAM, a = maschera della stanza
RoomBit::
    ldh a, [hGX]
    ld b, a
    ldh a, [hGY]
    ld c, a
    jp GridBit

; nz se il forziere della stanza corrente e' gia' stato aperto
IsChestOpened:
    ld a, [wLuckRm]
    and a
    jr z, .bit
    xor a                       ; z: quello della fortuna e' chiuso finche' c'e'
    ret
.bit
    call ChestBit
    ld b, a
    call RamOn
    ld a, [hl]
    and b
    push af
    call RamOff
    pop af
    ret

; La stanza corrente non e' piu' nella nebbia della mappa
MarkSeen:
    ld de, SAVE_SEEN
    call RoomBit
    ld b, a
    call RamOn
    ld a, [hl]
    or b
    ld [hl], a
    jp RamOff

MarkChestOpened:
    call ChestBit
    ld b, a
    call RamOn
    ld a, [wLuckRm]
    and a
    ld a, [hl]
    jr nz, .luck
    or b
    jr .put
.luck
    cpl                         ; quello della fortuna: non c'e' piu'
    or b
    cpl
.put
    ld [hl], a
    jp RamOff

SECTION "Save vars", WRAM0
wSvPtr:   ds 2
wBItem::  ds 1      ; oggetto assegnato a B (ITEM_B_*)
wClock::  ds 2      ; ora del giorno (vedi daynight.asm)
