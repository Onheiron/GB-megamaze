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

SECTION "Teleport", ROMX, BANK[1]

; L'omino urta la pietra in (hNTX, hNTY)
TeleTouch:
    call SetSpawn               ; toccata (o attivata): ci si rinasce
    ldh a, [hNTX]
    ld b, a
    ldh a, [hNTY]
    ld c, a
    rst RstBufAddr
    ld a, [hl]
    cp T_TELE_ON
    jr z, .open
    ld [hl], T_TELE_ON
    ld a, T_TELE_ON
    call Enqueue
    call MarkChestOpened
    ld a, SFX_STONE
    rst PlaySfx
    call TeleAdd
.open
    call SaveGame
    ld a, 1
    ld [wTeleReq], a            ; il menu si apre dal loop di gioco
    ret

; Aggiunge la stanza corrente in fondo alla lista
TeleAdd:
    call RoomBiome
    ldh [hTmp], a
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
    rst AddAToHL
    ldh a, [hGX]
    ld [hl+], a
    ldh a, [hGY]
    ld [hl+], a
    ldh a, [hLevel]
    ld [hl+], a
    ldh a, [hTmp]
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
    rst AddAToHL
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
    ldh [hTeleSel], a
    ld hl, strTeleport
    ld de, _SCRN0 + 0 * 32 + 6
    rst RstPrintStr
    ld hl, strTeleHint
    ld de, _SCRN0 + 17 * 32 + 1
    rst RstPrintStr
    ; righe
    xor a
    ldh [hCnt], a
.line
    ld a, [wTeleList]
    ld b, a
    ldh a, [hCnt]
    cp b
    jr nc, .lines
    call .entry                 ; hl = voce
    push hl
    ldh a, [hCnt]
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
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    rst RstPrintStr
    pop hl
    push hl
    ldh a, [hCnt]
    call .rowAddr
    ld a, e
    add 11
    ld e, a
    ld hl, strLv
    rst RstPrintStr
    pop hl
    inc hl
    inc hl
    ld a, [hl]
    call PutNum3
    ld hl, hCnt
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
    ldh a, [hTeleSel]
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
    ldh [hTeleSel], a
    ld a, SFX_BLIP
    rst PlaySfx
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
    ldh a, [hTeleSel]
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
    ldh a, [hTeleSel]
    call .rowAddr
    inc e
    ld a, ">"
    ld [de], a
    ret
.clearCursor
    ldh a, [hTeleSel]
    call .rowAddr
    inc e
    ld a, " "
    ld [de], a
    ret

; b = gx, c = gy: si va nella stanza, davanti alla sua pietra
TeleportTo:
    ld a, SFX_TELEPORT
    rst PlaySfx
    call GoToRoom
    jr z, .done                 ; (non dovrebbe succedere)
    call SetSpawn               ; arrivati davanti alla pietra
    call SaveGame
.done
    ld hl, strTeleDone
    call ShowToast
    jp GameLoop

; b = gx, c = gy: si va nella stanza, davanti alla sua pietra se c'e'
; (altrimenti sulla tile (1,1)). nz se c'era la pietra.
GoToRoom:
    ld a, b
    ldh [hGX], a
    ld a, c
    ldh [hGY], a
    xor a
    ldh [hSteps], a
    ldh [hSword], a
    ld a, 8
    ldh [hPX], a
    ldh [hPY], a
    call LoadScreen
    ld a, [wChestX]
    cp NO_POS
    ret z
    ld a, [wPassX]
    add a
    add a
    add a
    ldh [hPX], a
    ld [wEntryPX], a
    ld a, [wPassY]
    add a
    add a
    add a
    ldh [hPY], a
    ld [wEntryPY], a
    call ApplyPhaseNowLCD
    or 1
    ret

; La stanza corrente (con la pietra del teletrasporto appena toccata, o
; raggiunta col teletrasporto) diventa il punto in cui rinascere
SetSpawn:
    ldh a, [hGX]
    ld [wSpawnX], a
    ldh a, [hGY]
    ld [wSpawnY], a
    ret

; Come ApplyPhaseNow ma a LCD acceso: il cerchio della luce si sposta
; ridisegnando la stanza dalla coda
ApplyPhaseNowLCD:
    call PlayerTile
    ld a, b
    ldh [hLCX], a
    ld a, c
    ldh [hLCY], a
    call IsDark
    ret nz
    call VQReset
    xor a
    ldh [hRepaint], a
    ret

BiomeNames:
    dw strB0, strB1, strB2, strB3, strB4, strB5, strB6, strB7, strB8, strB9

SECTION "Teleport vars", WRAM0
wTeleReq::  ds 1
wSpawnX::   ds 1                ; stanza dove si rinasce (NO_POS: partenza)
wSpawnY::   ds 1
wTeleList:  ds 1 + TELE_MAX * 4
wHist:      ds NUM_BIOMES
