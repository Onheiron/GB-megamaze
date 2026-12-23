; =============================================================================
; Pietre del teletrasporto
;
; In circa una stanza su 36 (fuori dai castelli), in un vicolo cieco come i
; forzieri. Urtandola la prima volta la si attiva (si accende, e di notte
; brilla); poi si apre la mappa delle pietre attive (ui.asm), con bioma e
; livello della loro stanza: scegliendone una ci si va, davanti alla pietra.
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

; Scelta della pietra (dal loop di gioco): sulla mappa (TeleSelect, ui.asm)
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
    dec a
    cp TELE_MAX
    jr nc, .back                ; nessuna (o RAM non valida)
    ld hl, TeleSelect
    call Far2                   ; -> b
    ld a, b
    inc a
    jr z, .back
    ld a, b
    add a
    add a
    ld hl, wTeleList + 1
    rst AddAToHL
    ld a, [hl+]
    ld b, a                     ; gx
    ld c, [hl]                  ; gy
    jp TeleportTo
.back
    call DrawHUD
    call ShowGameScreen
    jp GameLoop

; a = bioma * 2 -> hl = suo nome
BiomeName::
    ld hl, BiomeNames
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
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
wTeleList:: ds 1 + TELE_MAX * 4
wHist:      ds NUM_BIOMES
