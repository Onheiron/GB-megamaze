; =============================================================================
; Strumenti, forzieri, massi, pozioni e zaino
;
; Strumenti (hTools): li regalano i centri di alcuni castelli, insieme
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
DEF BLESS_COST   EQU 10         ; anime: la k-esima benedizione ne costa 10 k
DEF BLESS_ATK_MAX EQU 20
DEF NO_POS       EQU $FF

; Boss del castello n sconfitto -> strumento in regalo
ToolTab:
    db 1, TOOLB_LANTERN     ; (castello, dal boss)
    db 3, TOOLB_PICK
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
    rst RstBufAddr
    ld a, [hl]
    cp T_BFLOOR_OV
    ccf
    ret nc
    cp T_BWALL
    ret

; b, c -> a = classe della tile
ClsAt:
    rst RstBufAddr
    ld a, [hl]
    jp TileClass

; b, c -> a = tile calpestabili attorno (0..4); wPassX/Y = l'ultima trovata
CountWalk:
    xor a
    ldh [hCnt], a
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
    ldh a, [hCnt]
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
    ld hl, hCnt
    inc [hl]
    ret

; -----------------------------------------------------------------------------
; Generazione (alla fine di RenderScreen)
; -----------------------------------------------------------------------------
PlaceChest:
    xor a
    ld [wShrineLit], a
    ld [wRoomSp], a
    ld a, NO_POS
    ld [wChestX], a
    ld [wBoulderX], a
    ldh a, [hGX]
    ld b, a
    ldh a, [hGY]
    or b
    ret z                       ; stanza di partenza
    call CurCellMask
    and a
    ret nz                      ; castelli
    ldh a, [hGX]
    ld c, a
    ldh a, [hGY]
    ld d, a
    ld b, TAG_CHEST
    call SeedRng
    ldh a, [hGX]
    ld b, a
    ldh a, [hGY]
    ld c, a
    call IsStartRoom
    ld b, SP_TELE               ; partenza: sempre la pietra del teletrasporto
    jr z, .seeded
    rst RstRand
    ld b, SP_SHRINE
    cp SHRINE_P
    jr c, .kind
    ld b, SP_TELE
    cp SHRINE_P + TELE_P
    jr c, .kind
    ld b, SP_CHEST
    cp SHRINE_P + TELE_P + CHEST_P
    jr c, .seeded
    ; nessuno speciale dal seme: forse un forziere della fortuna, che
    ; conta come uno del seme; altrimenti forse un guardiano (il bit della
    ; stanza e' suo, PrepareMini)
    ldh a, [hGX]
    ld b, a
    ldh a, [hGY]
    ld c, a
    call LuckRoll               ; stats.asm
    ret z
    ld b, SP_CHEST              ; (allora niente guardiano: wRoomSp)
.seeded
    ld a, 1
    ld [wRoomSp], a
.kind
    ld a, b
    ld [wShrine], a
    ; si prova ogni cella (9x8) a partire da una a caso
    ld b, L2_W * L2_H
    rst RstRandMod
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
    rst RstBufAddr
    ld [hl], e
    scf
    ret
.closed
    and a
    jr z, .chest
    cp SP_TELE
    ld a, T_TELE
    jr z, .putUsed
    rst RstBufAddr
    ld [hl], T_SHRINE
    ld a, 1
    ld [wShrineLit], a          ; di notte la pietra non usata brilla
    scf
    ret
.chest
    rst RstBufAddr
    ld [hl], T_CHEST
    ; a volte un masso nel passaggio (solo se collega due tile)
    rst RstRand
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
    rst RstBufAddr
    ld a, [hl]
    ld [wBoulderT], a
    ld [hl], T_BOULDER
.done
    scf
    ret

; -----------------------------------------------------------------------------
; In gioco
; -----------------------------------------------------------------------------
; L'omino urta il forziere in (hNTX, hNTY)
OpenChest:
    ld a, SFX_ITEM
    rst PlaySfx
    call MarkChestOpened
    ldh a, [hNTX]
    ld b, a
    ldh a, [hNTY]
    ld c, a
    rst RstBufAddr
    ld [hl], T_CHEST_OPEN
    ld a, T_CHEST_OPEN
    call Enqueue
    call ChestWeapon            ; un'arma? (weapons.asm)
    and a
    jr z, .potion
    push af
    call GainWeapon
    call SaveGame
    call DrawHUD
    ld hl, strGot
    call ShowToast
    pop af
    call WeaponName
    ld a, FONT_INV
    ldh [hFontOfs], a
    rst RstPrintStr
    xor a
    ldh [hFontOfs], a
    ret
.potion
    ldh a, [hPotions]
    cp MAX_POTIONS
    jr nc, .full
    inc a
    ldh [hPotions], a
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
    ldh a, [hSteps]
    and a
    jp nz, StartSword
    ldh a, [hTools]
    bit TOOLB_PICK, a
    jp z, StartSword
    call FacingTile
    ld a, b
    cp MAZE_TW
    jp nc, StartSword
    ld a, c
    cp MAZE_TH
    jp nc, StartSword
    rst RstBufAddr
    ld a, [hl]
    cp T_BOULDER
    jp nz, StartSword
    ld a, [wBoulderT]
    ld [hl], a
    call Enqueue
    ld a, SFX_CRUSH
    rst PlaySfx
    ld a, NO_POS
    ld [wBoulderX], a
    ret

; L'omino urta la pietra sacra: con le anime si compra una benedizione.
; A: un cuore in piu' (fino a MAX_HP_CAP), B: un punto di attacco (fino a
; BLESS_ATK_MAX). Il costo e' BLESS_COST anime per ogni benedizione gia'
; presa, piu' BLESS_COST; cuori pieni dopo ogni benedizione. Le frecce,
; START o SELECT lasciano perdere. Pagata la benedizione l'altare si
; consuma (stesso bit dei forzieri); senza pagare resta com'e'.
Pray:
    ; n = benedizioni prese = cuori dell'altare / 2 + attacco dell'altare
    ld a, [wAltarHP]
    srl a
    ld b, a
    ld a, [wAltarAtk]
    add b
    inc a
    ld l, a
    ld h, 0
    add hl, hl
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl
    add hl, de                  ; (n + 1) * BLESS_COST
    ASSERT BLESS_COST == 10
    ld a, l
    ld [wPrayCost], a
    ld a, h
    ld [wPrayCost+1], a
    push hl
    ld hl, strPray
    call ShowToast
    pop hl
    ld a, FONT_INV
    ldh [hFontOfs], a
    ld de, wBGBuf + HUD_ROW * BUF_W + 15
    call PutNum4
    xor a
    ldh [hFontOfs], a
    ldh [hToast], a              ; resta finche' non si sceglie
.wait
    call WaitVBlank
    call FlushHUD
    call FlushVQ
    call ReadJoypad
    ldh a, [hJoyPressed]
    and PADF_UP | PADF_DOWN | PADF_LEFT | PADF_RIGHT | PADF_START | PADF_SELECT
    jp nz, DrawHUD
    ldh a, [hJoyPressed]
    bit PADB_A, a
    jr nz, .heart
    bit PADB_B, a
    jr z, .wait
    ld a, [wAltarAtk]
    cp BLESS_ATK_MAX
    jr nc, .maxed
    ld hl, wAltarAtk
    ld de, strAttackUp
    ld c, 1
    jr .bless
.heart
    ldh a, [hMaxHP]
    cp MAX_HP_CAP
    jr nc, .maxed
    ld hl, wAltarHP
    ld de, strHeartUp
    ld c, 2                     ; un cuore intero
.bless
    push hl
    push de
    ld hl, wPrayCost
    ld a, [wSouls]
    sub [hl]
    ld e, a
    inc hl
    ld a, [wSouls+1]
    sbc [hl]
    jr c, .poor
    ld [wSouls+1], a
    ld a, e
    ld [wSouls], a
    pop de
    pop hl
    ld a, [hl]
    add c
    ld [hl], a
    push de
    call ApplyStats
    ldh a, [hMaxHP]
    ldh [hHearts], a             ; e cuori pieni
    ld a, SFX_PRAY
    rst PlaySfx
    call MarkChestOpened
    ldh a, [hNTX]
    ld b, a
    ldh a, [hNTY]
    ld c, a
    rst RstBufAddr
    ld [hl], T_SHRINE_USED
    ld a, T_SHRINE_USED
    call Enqueue
    call SaveGame
    call DrawHUD
    pop hl
    jp ShowToast
.poor
    pop de
    pop hl
    ld hl, strPoor
    jr .refuse
.maxed
    ld hl, strBlessMax
.refuse
    push hl
    ld a, SFX_BLIP
    rst PlaySfx
    call DrawHUD
    pop hl
    jp ShowToast

; -> b, c = tile davanti all'omino
FacingTile:
    call PlayerTile
    ldh a, [hFacing]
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

; Boss del castello a sconfitto: forse uno strumento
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
    ldh a, [hTools]
    or b
    ldh [hTools], a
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
    ; sopra al level up: questo si mostra, il level up torna dopo
    ld a, l
    xor LOW(wLvlStr)
    ld b, a
    ld a, h
    xor HIGH(wLvlStr)
    or b
    ld a, 1
    jr z, .flag                 ; e' il level up
    ld a, [wToastLvl]
    and a
    jr z, .flag
    ldh a, [hToast]
    and a
    jr z, .flag                 ; (a = 0)
    push hl
    ld hl, wLvlStr
    call QueueToast
    pop hl
    xor a
.flag
    ld [wToastLvl], a
    push hl
    ld hl, wBGBuf + HUD_ROW * BUF_W
    ld bc, 20
    ld a, T_BLACK
    call Memset
    pop hl
    ld a, FONT_INV
    ldh [hFontOfs], a
    ld de, wBGBuf + HUD_ROW * BUF_W + 1
    rst RstPrintStr
    xor a
    ldh [hFontOfs], a
    ld a, TOAST_TIME
    ldh [hToast], a
    ld a, 1
    ld [wHudDirty], a
    ret

; Ogni frame: a tempo scaduto torna l'HUD normale
TickToast:
    ldh a, [hToast]
    and a
    ret z
    dec a
    ldh [hToast], a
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

; Pozioni nell'HUD (colonne 10-11)
DrawPotionsHUD:
    ldh a, [hPotions]
    and a
    ret z
    ld de, wBGBuf + HUD_ROW * BUF_W + 10
    ld a, T_ICON_POTION
    ld [de], a
    inc de
    ld a, FONT_INV
    ldh [hFontOfs], a
    ldh a, [hPotions]
    call PutDigit
    xor a
    ldh [hFontOfs], a
    ret

; -----------------------------------------------------------------------------
; Zaino (SELECT)
; -----------------------------------------------------------------------------
ShowBackpack::
    call ArrowEnd               ; (cambiando arma, niente proiettili a meta')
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
    rst RstPrintStr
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
    rst RstPrintStr
    call .potions
    ld hl, strDay
    ld de, _SCRN0 + 15 * 32 + 4
    rst RstPrintStr
    ld a, [wClock+1]
    inc a
    call PutNum3
    call Season
    add a
    ld hl, SeasonNames
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ld de, _SCRN0 + 15 * 32 + 12
    rst RstPrintStr
    ld hl, strBpHint1
    ld de, _SCRN0 + 17 * 32 + 0
    rst RstPrintStr
    ld hl, strBpHint0
    ld de, _SCRN0 + 0 * 32 + 1
    rst RstPrintStr
    ld hl, strSouls
    ld de, _SCRN0 + 2 * 32 + 4
    rst RstPrintStr
    inc de
    ld hl, wSouls
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    call PutNum4
    call .weapon
    call LCDOn
.loop
    call WaitVBlank
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_A, a
    jr nz, .drink
    bit PADB_RIGHT, a
    jr nz, .next
    bit PADB_LEFT, a
    jr nz, .prev
    bit PADB_SELECT, a
    jp nz, ShowStats
    and PADF_B | PADF_START
    jr z, .loop
    call DrawHUD
    call ShowGameScreen
    jp GameLoop
.drink
    ldh a, [hPotions]
    and a
    jr z, .loop
    ld a, [wAfl + AF_NAUSEA]     ; nausea: non si beve
    and a
    jr nz, .nope
    ldh a, [hMaxHP]
    ld b, a
    ldh a, [hHearts]
    cp b
    jr nc, .loop
    ld a, b
    ldh [hHearts], a
    ld hl, hPotions
    dec [hl]
    ld a, SFX_DRINK
    rst PlaySfx
    call .potions               ; siamo ancora nel VBlank: 2 tile
    jr .loop
.nope
    ld a, SFX_BLIP
    rst PlaySfx
    jr .loop
.potions
    ld de, _SCRN0 + 14 * 32 + 14
    ldh a, [hPotions]
    jp PutDigit
; arma impugnata: la successiva (o precedente) fra quelle trovate
.next
    ld c, 1
    jr .cycle
.prev
    ld c, NUM_ARMS - 1
.cycle
    ld a, [wWeapon]
.try
    add c
    cp NUM_ARMS
    jr c, .in
    sub NUM_ARMS
.in
    ld b, a
    push bc
    call HasWeapon
    pop bc
    ld a, b
    jr z, .try                  ; (la spada c'e' sempre: si arriva)
    ld hl, wWeapon
    cp [hl]
    jp z, .loop
    ld [hl], a
    call ApplyStats
    ld a, SFX_BLIP
    rst PlaySfx
    call WaitVBlank
    call LoadWeaponGfx          ; (nel VBlank: 2 tile)
    call .weapon
    jp .loop
; riga 16: icona (sprite 10) e nome dell'arma impugnata
.weapon
    ld hl, wShadowOAM + 10 * 4
    ld a, 16 * 8 + 16
    ld [hl+], a
    ld a, 2 * 8 + 8
    ld [hl+], a
    ld a, T_SWORD_H
    ld [hl+], a
    ld [hl], 0
    ld hl, _SCRN0 + 16 * 32 + 4
    ld b, 14
    ld a, " "
.clr
    ld [hl+], a                 ; (nel VBlank, o a LCD spento)
    dec b
    jr nz, .clr
    ld a, [wWeapon]
    call WeaponName
    ld de, _SCRN0 + 16 * 32 + 4
    jp PrintStr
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
    ldh a, [hKeys]
    cp c
    jr z, .none
    jr c, .none
    ld hl, wTerrOrd
    ld a, c
    rst AddAToHL
    ld a, [hl]
    push af
    call ItemName
    push bc
    rst RstPrintStr
    pop bc
    pop af
    ; icona: sprite c, alla colonna 2 della riga 3 + c
    add T_ITEM
    ld b, a
    ld a, c
    add a
    add a
    ld hl, wShadowOAM
    rst AddAToHL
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
    rst RstPrintStr
    pop bc
.itn
    inc c
    ld a, c
    cp NUM_TERR
    jr nz, .it
    ret
; b = bit, hl = nome, de = dove
.tool
    ldh a, [hTools]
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

SeasonNames:   dw strSpring, strSummer, strAutumn, strWinter

SECTION "Item vars", WRAM0
wPrayCost:  ds 2                 ; anime che costa la prossima benedizione
wChestX:   ds 1
wChestY:   ds 1
wBoulderX: ds 1
wBoulderY: ds 1
wBoulderT: ds 1
wPassX:    ds 1
wPassY:    ds 1
wCnt2:     ds 1
wCellX:    ds 1
wCellY:    ds 1
wRandK:    ds 1
wToastNext: ds 2
wRoomSp::  ds 1                 ; 1 se la stanza ha uno speciale dal seme
wShrine:   ds 1                 ; 1 se lo speciale della stanza e' una pietra sacra
wShrineLit: ds 1

SECTION "Item spot code", ROMX, BANK[1]
; Posto dell'oggetto per il terreno nella stanza: la prima cella di
; pavimento (non il forziere) a partire da quella centrale -> wItemTX/TY,
; carry se non c'e'.
FindItemSpot::
    ld a, L2_W / 2
    ld [wCellX], a
    ld a, L2_H / 2
    ld [wCellY], a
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
    call ClsAt
    and a
    jr nz, .next
    ld a, [wChestX]
    cp b
    jr nz, .ok
    ld a, [wChestY]
    cp c
    jr z, .next
.ok
    ld a, b
    ld [wItemTX], a
    ld a, c
    ld [wItemTY], a
    and a
    ret
.next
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
    scf
    ret
