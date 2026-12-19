; =============================================================================
; Strumenti, forzieri, massi, pozioni e zaino
;
; Strumenti (wTools): li regalano i centri di alcuni castelli, insieme
; all'oggetto del terreno (terrain.asm). Nessuno serve per finire il gioco:
; aprono solo scorciatoie e tesori.
;   lanterna  di notte la luce arriva piu' lontano
;   piccone   A davanti a un masso lo rompe
; Forzieri: in circa una stanza su quattro, in un vicolo cieco; a volte un
; masso chiude il passaggio. Chi e' stato aperto e' nella RAM della
; cartuccia (un bit per stanza). Dentro c'e' una pozione: con SELECT si apre
; lo zaino, e li' A ne beve una (cuori pieni).
; =============================================================================

SECTION "Items", ROM0

DEF TAG_CHEST    EQU $EB
DEF SHRINE_P     EQU 10         ; su 256: stanze con una pietra sacra
DEF TELE_P       EQU 7          ; su 256: stanze con una pietra del teletrasporto
DEF CHEST_P      EQU 64         ; su 256: stanze con un forziere
; lo "speciale" della stanza (wShrine)
DEF SP_CHEST     EQU 0
DEF SP_SHRINE    EQU 1
DEF SP_TELE      EQU 2
DEF MAX_POTIONS  EQU 9
DEF TOAST_TIME   EQU 100
DEF NO_POS       EQU $FF

; Chiave del castello n (in ordine) -> strumento in regalo
ToolTab:
    db 0, TOOLB_LANTERN     ; (indice del castello)
    db 2, TOOLB_PICK
    db $FF

; b, c -> hl = &wBGBuf[c * 32 + b]. Usa a.
BufAddr:
    ld l, c
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, l
    add b
    ld l, a                     ; (b < 32: niente riporto)
    push de
    ld de, wBGBuf
    add hl, de
    pop de
    ret

; b, c = posizione in pixel di uno sprite 8x8 -> a = OAMF_PRI se copre una
; tile di pavimento con la chioma dell'albero sotto (che deve coprirlo),
; altrimenti 0: cosi' i dettagli chiari dei pavimenti non coprono gli sprite.
; Conserva bc, de.
SpritePri:
    push bc
    push de
    ld a, b
    rrca
    rrca
    rrca
    and 31
    ld d, a                     ; x0
    ld a, b
    add 7
    rrca
    rrca
    rrca
    and 31
    ld e, a                     ; x1
    ld a, c
    rrca
    rrca
    rrca
    and 31
    ld b, a                     ; y0
    ld a, c
    add 7
    rrca
    rrca
    rrca
    and 31
    ld c, a                     ; y1
    push bc
    ld c, b
    ld b, d
    call .ov
    jr c, .yes
    ld b, e
    call .ov
    pop bc
    jr c, .yes2
    push bc
    ld b, d
    call .ov
    jr c, .yes
    ld b, e
    call .ov
    jr c, .yes
    pop bc
    xor a
    jr .done
.yes
    pop bc
.yes2
    ld a, OAMF_PRI
.done
    pop de
    pop bc
    ret
; b, c -> carry se la tile e' un pavimento con la chioma sotto
.ov
    call BufAddr
    ld a, [hl]
    cp T_BFLOOR_OV
    ccf
    ret nc
    cp T_BWALL
    ret

; b, c -> a = classe della tile
ClsAt:
    call BufAddr
    ld a, [hl]
    jp TileClass

; b, c -> a = tile calpestabili attorno (0..4); wPassX/Y = l'ultima trovata
CountWalk:
    xor a
    ld [wCnt], a
    dec b
    call .try
    inc b
    inc b
    call .try
    dec b
    dec c
    call .try
    inc c
    inc c
    call .try
    dec c
    ld a, [wCnt]
    ret
.try
    call ClsAt
    cp TC_WALL
    jr c, .walk
    cp TC_GATE                  ; anche un cancello chiuso e' un passaggio
    ret nz
.walk
    ld a, b
    ld [wPassX], a
    ld a, c
    ld [wPassY], a
    ld hl, wCnt
    inc [hl]
    ret

; -----------------------------------------------------------------------------
; Generazione (alla fine di RenderScreen)
; -----------------------------------------------------------------------------
PlaceChest:
    xor a
    ld [wShrineLit], a
    ld a, NO_POS
    ld [wChestX], a
    ld [wBoulderX], a
    ld a, [wGX]
    ld b, a
    ld a, [wGY]
    or b
    ret z                       ; stanza di partenza
    call CurCellMask
    and a
    ret nz                      ; castelli
    ld a, [wGX]
    ld c, a
    ld a, [wGY]
    ld d, a
    ld b, TAG_CHEST
    call SeedRng
    call Rand
    ld b, SP_SHRINE
    cp SHRINE_P
    jr c, .kind
    ld b, SP_TELE
    cp SHRINE_P + TELE_P
    jr c, .kind
    ld b, SP_CHEST
    cp SHRINE_P + TELE_P + CHEST_P
    ret nc
.kind
    ld a, b
    ld [wShrine], a
    ; si prova ogni cella (9x8) a partire da una a caso
    ld b, L2_W * L2_H
    call RandMod
    ld [wRandK], a
    ld b, L2_W
    call DivB                   ; a = riga
    ld [wCellY], a
    ld e, a
    add a
    add a
    add a
    add e                       ; riga * 9
    ld b, a
    ld a, [wRandK]
    sub b
    ld [wCellX], a
    ld a, L2_W * L2_H
    ld [wCnt2], a
.try
    ld a, [wCellX]
    add a
    inc a
    ld b, a
    ld a, [wCellY]
    add a
    inc a
    ld c, a
    call TryChestAt
    ret c
    ; cella successiva
    ld a, [wCellX]
    inc a
    cp L2_W
    jr c, .nx
    ld a, [wCellY]
    inc a
    cp L2_H
    jr c, .ny
    xor a
.ny
    ld [wCellY], a
    xor a
.nx
    ld [wCellX], a
    ld hl, wCnt2
    dec [hl]
    jr nz, .try
    ret

; b, c = cella: carry se il forziere e' stato messo
TryChestAt:
    call ClsAt
    and a                       ; TC_FLOOR
    ret nz
    ld a, [hl]
    cp T_BRIDGE_H
    ret z
    cp T_BRIDGE_V
    ret z
    call CountWalk
    cp 1
    ret nz                      ; non e' un vicolo cieco
    ; il passaggio non deve stare sul bordo (sarebbe l'uscita della stanza)
    ld a, [wPassX]
    and a
    ret z
    cp MAZE_TW - 1
    ret z
    ld a, [wPassY]
    and a
    ret z
    cp MAZE_TH - 1
    ret z
    ; forziere
    ld a, b
    ld [wChestX], a
    ld a, c
    ld [wChestY], a
    push bc
    call IsChestOpened          ; (lo stesso bit: aperto o pregata)
    pop bc
    ld a, [wShrine]
    jr z, .closed
    and a
    ld a, T_CHEST_OPEN
    jr z, .putUsed
    ld a, [wShrine]
    cp SP_TELE
    ld a, T_SHRINE_USED
    jr nz, .putUsed
    ld a, 1
    ld [wShrineLit], a          ; la pietra del teletrasporto attiva brilla
    ld a, T_TELE_ON
.putUsed
    ld e, a                     ; (BufAddr sporca a, preserva de)
    call BufAddr
    ld [hl], e
    scf
    ret
.closed
    and a
    jr z, .chest
    cp SP_TELE
    ld a, T_TELE
    jr z, .putUsed
    call BufAddr
    ld [hl], T_SHRINE
    ld a, 1
    ld [wShrineLit], a          ; di notte la pietra non usata brilla
    scf
    ret
.chest
    call BufAddr
    ld [hl], T_CHEST
    ; a volte un masso nel passaggio (solo se collega due tile)
    call Rand
    and 1
    jr z, .done
    ld a, [wPassX]
    ld b, a
    ld a, [wPassY]
    ld c, a
    call CountWalk              ; (il forziere non conta: e' solido)
    cp 1
    jr nz, .done
    ld a, b
    ld [wBoulderX], a
    ld a, c
    ld [wBoulderY], a
    call BufAddr
    ld a, [hl]
    ld [wBoulderT], a
    ld [hl], T_BOULDER
.done
    scf
    ret

; -----------------------------------------------------------------------------
; In gioco
; -----------------------------------------------------------------------------
; L'omino urta il forziere in (wNTX, wNTY)
OpenChest:
    ld a, SFX_ITEM
    call PlaySfx
    call MarkChestOpened
    ld a, [wNTX]
    ld b, a
    ld a, [wNTY]
    ld c, a
    call BufAddr
    ld [hl], T_CHEST_OPEN
    ld a, T_CHEST_OPEN
    call Enqueue
    ld a, [wPotions]
    cp MAX_POTIONS
    jr nc, .full
    inc a
    ld [wPotions], a
.full
    call SaveGame
    call DrawHUD
    ld hl, strGotPotion
    call ShowToast
    ld a, T_ICON_POTION
    ld [de], a
    ret

; A: davanti a un masso col piccone lo rompe, altrimenti fendente
PressA:
    ld a, [wSteps]
    and a
    jp nz, StartSword
    ld a, [wTools]
    bit TOOLB_PICK, a
    jp z, StartSword
    call FacingTile
    ld a, b
    cp MAZE_TW
    jp nc, StartSword
    ld a, c
    cp MAZE_TH
    jp nc, StartSword
    call BufAddr
    ld a, [hl]
    cp T_BOULDER
    jp nz, StartSword
    ld a, [wBoulderT]
    ld [hl], a
    call Enqueue
    ld a, SFX_CRUSH
    call PlaySfx
    ld a, NO_POS
    ld [wBoulderX], a
    ret

; L'omino urta la pietra sacra in (wNTX, wNTY): si sceglie una benedizione
Pray:
    ld hl, strPray
    call ShowToast
    xor a
    ld [wToast], a              ; resta finche' non si sceglie
.wait
    call WaitVBlank
    call FlushHUD
    call FlushVQ
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_A, a
    jr nz, .heart
    bit PADB_B, a
    jr z, .wait
    ld a, [wSwordDmg]
    cp MAX_DMG
    jr nc, .wait
    inc a
    ld [wSwordDmg], a
    ld hl, strAttackUp
    jr .done
.heart
    ld a, [wMaxHP]
    cp MAX_HP_CAP
    jr nc, .wait
    inc a
    ld [wMaxHP], a
    ld [wHearts], a             ; e cuori pieni
    ld hl, strHeartUp
.done
    push hl
    ld a, SFX_PRAY
    call PlaySfx
    call MarkChestOpened
    ld a, [wNTX]
    ld b, a
    ld a, [wNTY]
    ld c, a
    call BufAddr
    ld [hl], T_SHRINE_USED
    ld a, T_SHRINE_USED
    call Enqueue
    call SaveGame
    call DrawHUD
    pop hl
    jp ShowToast

; -> b, c = tile davanti all'omino
FacingTile:
    call PlayerTile
    ld a, [wFacing]
    and a
    jr nz, .up
    inc c
    ret
.up
    dec a
    jr nz, .right
    dec c
    ret
.right
    dec a
    jr nz, .left
    inc b
    ret
.left
    dec b
    ret

; Chiave del castello a (indice in ordine) presa: forse uno strumento
GiveTool:
    ld hl, ToolTab
    ld b, a
.l
    ld a, [hl+]
    cp $FF
    ret z
    cp b
    ld a, [hl+]
    jr nz, .l
    ld c, a                     ; bit
    ld a, 1
    inc c
.sh
    dec c
    jr z, .got
    add a
    jr .sh
.got
    ld b, a
    ld a, [wTools]
    or b
    ld [wTools], a
    push bc
    call RadiusChanged
    pop bc
    ; messaggio
    ld a, b
    ld hl, strGotLantern
    cp 1 << TOOLB_LANTERN
    jr z, QueueToast
    ld hl, strGotPick
    ; fall-through

; hl = messaggio da mostrare quando finisce quello di adesso
QueueToast:
    ld a, l
    ld [wToastNext], a
    ld a, h
    ld [wToastNext+1], a
    ret

; hl = messaggio nella riga dell'HUD per un po'. -> de = dopo il testo
ShowToast:
    push hl
    ld hl, wBGBuf + HUD_ROW * BUF_W
    ld bc, 20
    ld a, T_BLACK
    call Memset
    pop hl
    ld a, FONT_INV
    ld [wFontOfs], a
    ld de, wBGBuf + HUD_ROW * BUF_W + 1
    call PrintStr
    xor a
    ld [wFontOfs], a
    ld a, TOAST_TIME
    ld [wToast], a
    ld a, 1
    ld [wHudDirty], a
    ret

; Ogni frame: a tempo scaduto torna l'HUD normale
TickToast:
    ld a, [wToast]
    and a
    ret z
    dec a
    ld [wToast], a
    ret nz
    ld hl, wToastNext
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    or h
    jp z, DrawHUD
    xor a
    ld [wToastNext], a
    ld [wToastNext+1], a
    jp ShowToast

; Pozioni nell'HUD (colonne 9-10)
DrawPotionsHUD:
    ld a, [wPotions]
    and a
    ret z
    ld de, wBGBuf + HUD_ROW * BUF_W + 9
    ld a, T_ICON_POTION
    ld [de], a
    inc de
    ld a, FONT_INV
    ld [wFontOfs], a
    ld a, [wPotions]
    call PutDigit
    xor a
    ld [wFontOfs], a
    ret

; -----------------------------------------------------------------------------
; Zaino (SELECT)
; -----------------------------------------------------------------------------
ShowBackpack:
    call LCDOff
    call SetDayPalette
    call LoadTextTiles
    call ClearBGMap
    call HideSprites
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    ld hl, strBackpack
    ld de, _SCRN0 + 1 * 32 + 6
    call PrintStr
    call .items
    ld de, _SCRN0 + 12 * 32 + 4
    ld hl, strLantern
    ld b, TOOLB_LANTERN
    call .tool
    ld de, _SCRN0 + 13 * 32 + 4
    ld hl, strPick
    ld b, TOOLB_PICK
    call .tool
    ld hl, strPotions
    ld de, _SCRN0 + 14 * 32 + 4
    call PrintStr
    call .potions
    ld hl, strDay
    ld de, _SCRN0 + 15 * 32 + 4
    call PrintStr
    ld a, [wClock+1]
    inc a
    call PutNum3
    call Season
    add a
    ld hl, SeasonNames
    call AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ld de, _SCRN0 + 15 * 32 + 12
    call PrintStr
    ld hl, strBpHint1
    ld de, _SCRN0 + 17 * 32 + 1
    call PrintStr
    call LCDOn
.loop
    call WaitVBlank
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_A, a
    jr nz, .drink
    and PADF_B | PADF_SELECT | PADF_START
    jr z, .loop
    call DrawHUD
    call ShowGameScreen
    jp GameLoop
.drink
    ld a, [wPotions]
    and a
    jr z, .loop
    ld a, [wMaxHP]
    ld b, a
    ld a, [wHearts]
    cp b
    jr nc, .loop
    ld a, b
    ld [wHearts], a
    ld hl, wPotions
    dec [hl]
    ld a, SFX_DRINK
    call PlaySfx
    call .potions               ; siamo ancora nel VBlank: 2 tile
    jr .loop
.potions
    ld de, _SCRN0 + 14 * 32 + 14
    ld a, [wPotions]
    jp PutDigit
; gli oggetti dei terreni, nell'ordine dei castelli, con la loro icona
.items
    ld c, 0
.it
    ld a, c
    add 3
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, _SCRN0 + 4
    add hl, de
    ld d, h
    ld e, l
    ld a, [wKeys]
    cp c
    jr z, .none
    jr c, .none
    ld hl, wTerrOrd
    ld a, c
    call AddAToHL
    ld a, [hl]
    push af
    call ItemName
    push bc
    call PrintStr
    pop bc
    pop af
    ; icona: sprite c, alla colonna 2 della riga 3 + c
    add T_ITEM
    ld b, a
    ld a, c
    add a
    add a
    ld hl, wShadowOAM
    call AddAToHL
    ld a, c
    add 3
    add a
    add a
    add a
    add 16
    ld [hl+], a
    ld a, 2 * 8 + 8
    ld [hl+], a
    ld a, b
    ld [hl+], a
    ld [hl], 0
    jr .itn
.none
    ld hl, strNone
    push bc
    call PrintStr
    pop bc
.itn
    inc c
    ld a, c
    cp NUM_TERR
    jr nz, .it
    ret
; b = bit, hl = nome, de = dove
.tool
    ld a, [wTools]
    inc b
.sh
    dec b
    jr z, .bit
    rrca
    jr .sh
.bit
    bit 0, a
    jp nz, PrintStr
    ld hl, strNone
    jp PrintStr

strGotLantern: db "GOT LANTERN", 0
strGotPick:    db "GOT PICK", 0
strGotPotion:  db "+1 ", 0
strPray:       db "A HEART  B ATTACK", 0
strHeartUp:    db "HEART UP", 0
strAttackUp:   db "ATTACK UP", 0
strBackpack:   db "BACKPACK", 0
strLantern:    db "LANTERN", 0
strPick:       db "PICK", 0
strNone:       db "-------", 0
strPotions:    db "POTIONS", 0
strDay:        db "DAY ", 0
SeasonNames:   dw strSpring, strSummer, strAutumn, strWinter
strSpring:     db "SPRING", 0
strSummer:     db "SUMMER", 0
strAutumn:     db "AUTUMN", 0
strWinter:     db "WINTER", 0
strBpHint1:    db "A:DRINK  B:BACK", 0

SECTION "Item vars", WRAM0
wChestX:   ds 1
wChestY:   ds 1
wBoulderX: ds 1
wBoulderY: ds 1
wBoulderT: ds 1
wPassX:    ds 1
wPassY:    ds 1
wCnt:      ds 1
wCnt2:     ds 1
wCellX:    ds 1
wCellY:    ds 1
wRandK:    ds 1
wToast:    ds 1
wToastNext: ds 2
wShrine:   ds 1                 ; 1 se lo speciale della stanza e' una pietra sacra
wShrineLit: ds 1
