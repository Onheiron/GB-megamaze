; =============================================================================
; Pietre del teletrasporto
;
; In circa una stanza su 36 (fuori dai castelli), in un vicolo cieco come i
; forzieri. Urtandola la prima volta la si attiva (si accende, e di notte
; brilla); poi si apre la lista delle pietre attive, con bioma e livello
; della loro stanza: scegliendone una ci si va, davanti alla pietra.
; La lista e' nella RAM della cartuccia (SAVE_TELE): al massimo TELE_MAX
; pietre, oltre si dimentica la piu' vecchia.
; =============================================================================

SECTION "Teleport", ROMX

; L'omino urta la pietra in (wNTX, wNTY)
TeleTouch:
    ld a, [wNTX]
    ld b, a
    ld a, [wNTY]
    ld c, a
    call BufAddr
    ld a, [hl]
    cp T_TELE_ON
    jr z, .open
    ld [hl], T_TELE_ON
    ld a, T_TELE_ON
    call Enqueue
    call MarkChestOpened
    ld a, SFX_STONE
    call PlaySfx
    call TeleAdd
    call SaveGame
.open
    ld a, 1
    ld [wTeleReq], a            ; il menu si apre dal loop di gioco
    ret

; Aggiunge la stanza corrente in fondo alla lista
TeleAdd:
    call RoomBiome
    ld [wTmp], a
    call RamOn
    ld a, [SAVE_TELE]
    cp TELE_MAX
    jr c, .room
    ; piena: si fa scorrere via la prima
    ld hl, SAVE_TELE + 1 + 4
    ld de, SAVE_TELE + 1
    ld bc, (TELE_MAX - 1) * 4
    call Memcpy
    ld a, TELE_MAX - 1
.room
    ld b, a
    inc a
    ld [SAVE_TELE], a
    ld a, b
    add a
    add a
    ld hl, SAVE_TELE + 1
    call AddAToHL
    ld a, [wGX]
    ld [hl+], a
    ld a, [wGY]
    ld [hl+], a
    ld a, [wLevel]
    ld [hl+], a
    ld a, [wTmp]
    ld [hl], a
    jp RamOff

; -> a = bioma piu' frequente nella stanza (una colonna si' e una no)
RoomBiome:
    ld hl, wHist
    ld bc, NUM_BIOMES
    xor a
    call Memset
    ld hl, wBiome
    ld c, MAZE_TH
.row
    ld b, (MAZE_TW + 1) / 2
    push hl
.col
    ld a, [hl+]
    inc hl
    cp NUM_BIOMES
    jr nc, .skip
    push hl
    ld hl, wHist
    call AddAToHL
    inc [hl]
    pop hl
.skip
    dec b
    jr nz, .col
    pop hl
    ld de, 32
    add hl, de
    dec c
    jr nz, .row
    ; massimo
    ld hl, wHist
    ld bc, 0                    ; b = migliore, c = indice
    ld e, 0                     ; conteggio migliore
.max
    ld a, [hl+]
    cp e
    jr c, .nm
    jr z, .nm
    ld e, a
    ld b, c
.nm
    inc c
    ld a, c
    cp NUM_BIOMES
    jr nz, .max
    ld a, b
    ret

; Lista delle pietre (dal loop di gioco)
ShowTeleMenu:
    xor a
    ld [wTeleReq], a
    ; copia della lista
    call RamOn
    ld hl, SAVE_TELE
    ld de, wTeleList
    ld bc, 1 + TELE_MAX * 4
    call Memcpy
    call RamOff
    ld a, [wTeleList]
    cp TELE_MAX + 1
    jr c, .nOk
    xor a                       ; RAM non valida
    ld [wTeleList], a
.nOk
    call LCDOff
    call SetDayPalette
    call LoadTextTiles
    call ClearBGMap
    call HideSprites
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    ld [wTeleSel], a
    ld hl, strTeleport
    ld de, _SCRN0 + 0 * 32 + 6
    call PrintStr
    ld hl, strTeleHint
    ld de, _SCRN0 + 17 * 32 + 1
    call PrintStr
    ; righe
    xor a
    ld [wCnt], a
.line
    ld a, [wTeleList]
    ld b, a
    ld a, [wCnt]
    cp b
    jr nc, .lines
    call .entry                 ; hl = voce
    push hl
    ld a, [wCnt]
    call .rowAddr
    ld a, e
    add 2
    ld e, a
    inc hl
    inc hl
    inc hl
    ld a, [hl]                  ; bioma
    cp NUM_BIOMES
    jr c, .bOk
    xor a
.bOk
    add a
    ld hl, BiomeNames
    call AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    call PrintStr
    pop hl
    push hl
    ld a, [wCnt]
    call .rowAddr
    ld a, e
    add 11
    ld e, a
    ld hl, strLv
    call PrintStr
    pop hl
    inc hl
    inc hl
    ld a, [hl]
    call PutNum3
    ld hl, wCnt
    inc [hl]
    jr .line
.lines
    call .cursor
    call LCDOn
.loop
    call WaitVBlank
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_B, a
    jr nz, .back
    bit PADB_START, a
    jr nz, .back
    bit PADB_A, a
    jr nz, .go
    ld b, $FF
    bit PADB_UP, a
    jr nz, .move
    ld b, 1
    bit PADB_DOWN, a
    jr z, .loop
.move
    ld a, [wTeleList]
    and a
    jr z, .loop
    ld c, a
    call .clearCursor
    ld a, [wTeleSel]
    add b
    cp c
    jr c, .selOk
    ld a, b
    inc a                       ; giu' oltre l'ultima -> 0; su dalla prima -> ultima
    jr z, .last
    xor a
    jr .selOk
.last
    ld a, c
    dec a
.selOk
    ld [wTeleSel], a
    ld a, SFX_BLIP
    call PlaySfx
    call .cursor
    jr .loop
.back
    call DrawHUD
    call ShowGameScreen
    jp GameLoop
.go
    ld a, [wTeleList]
    and a
    jr z, .back
    ld a, [wTeleSel]
    call .entry
    ld a, [hl+]
    ld b, a                     ; gx
    ld c, [hl]                  ; gy
    jp TeleportTo
; a = indice -> hl = voce
.entry
    add a
    add a
    ld hl, wTeleList + 1
    jp AddAToHL
; a = riga della lista -> de = inizio riga sullo schermo (riga 2 + a)
.rowAddr
    add 2
    ld e, a
    ld d, 0
    REPT 5
    sla e
    rl d
    ENDR
    ld a, d
    add HIGH(_SCRN0)
    ld d, a
    ret
.cursor
    ld a, [wTeleList]
    and a
    ret z
    ld a, [wTeleSel]
    call .rowAddr
    inc e
    ld a, ">"
    ld [de], a
    ret
.clearCursor
    ld a, [wTeleSel]
    call .rowAddr
    inc e
    ld a, " "
    ld [de], a
    ret

; b = gx, c = gy: si va nella stanza, davanti alla sua pietra
TeleportTo:
    ld a, SFX_TELEPORT
    call PlaySfx
    ld a, b
    push bc
    ld b, L1_W
    call DivB
    pop bc
    ld [wRegX], a
    ld e, a
    add a
    add a
    add e
    add a                       ; * 10
    ld e, a
    ld a, b
    sub e
    ld [wScrX], a
    ld a, c
    ld b, L1_H
    call DivB
    ld [wRegY], a
    ld e, a
    add a
    add a
    add e
    add a
    ld e, a
    ld a, c
    sub e
    ld [wScrY], a
    xor a
    ld [wSteps], a
    ld [wSword], a
    ld a, 8
    ld [wPX], a
    ld [wPY], a
    call LoadScreen
    ld a, [wChestX]
    cp NO_POS
    jr z, .done                 ; (non dovrebbe succedere)
    ld a, [wPassX]
    add a
    add a
    add a
    ld [wPX], a
    ld [wEntryPX], a
    ld a, [wPassY]
    add a
    add a
    add a
    ld [wPY], a
    ld [wEntryPY], a
    call ApplyPhaseNowLCD
    call SaveGame
.done
    ld hl, strTeleDone
    call ShowToast
    jp GameLoop

; Come ApplyPhaseNow ma a LCD acceso: il cerchio della luce si sposta
; ridisegnando la stanza dalla coda
ApplyPhaseNowLCD:
    call PlayerTile
    ld a, b
    ld [wLCX], a
    ld a, c
    ld [wLCY], a
    call IsDark
    ret nz
    call VQReset
    xor a
    ld [wRepaint], a
    ret

BiomeNames:
    dw .b0, .b1, .b2, .b3, .b4, .b5, .b6, .b7, .b8, .b9
.b0 db "FOREST", 0
.b1 db "PINES", 0
.b2 db "DESERT", 0
.b3 db "SWAMP", 0
.b4 db "SNOW", 0
.b5 db "ROCKS", 0
.b6 db "SHROOMS", 0
.b7 db "VOLCANO", 0
.b8 db "CRYSTALS", 0
.b9 db "RUINS", 0
strTeleport: db "TELEPORT", 0
strTeleHint: db "A GO     B BACK", 0
strTeleDone: db "TELEPORTED", 0

SECTION "Teleport vars", WRAM0
wTeleReq::  ds 1
wTeleSel:   ds 1
wTeleList:  ds 1 + TELE_MAX * 4
wHist:      ds NUM_BIOMES
