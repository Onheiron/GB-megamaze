; =============================================================================
; Boss
;
; Stanno nella stanza centrale di tre castelli, al posto della chiave (o della
; stella): la chiave compare quando il boss e' sconfitto. La stanza e' sempre
; un'arena senza muri interni. Un boss e' 16x16 (quattro sprite).
;   1 Re diavolo       castello 10  insegue; ogni tanto evoca un diavoletto
;   2 Cavaliere        castello 50  ha uno scudo davanti: colpito di fronte
;                                   para; si gira verso il giocatore ogni tanto
;   3 Ombra            castello 100 la stanza e' sempre buia; si vede e si
;                                   ferisce solo dove c'e' luce; ogni tanto
;                                   sparisce e ricompare altrove
; I boss sconfitti sono bit di wBosses (salvato). Morendo nella stanza il
; boss ricomincia con la salute piena.
;
; Mini boss (tipi 4..7): nelle radure, dal livello MINI_MIN_LEVEL, puo'
; esserci un guardiano: la variante grande (16x16) del nemico tipico del
; bioma. Si muove come un nemico normale ma solo dove ci sta tutto (resta
; nelle zone larghe), tranne il pipistrello che vola.
;   4 diavolo grande    ogni tanto scatta a velocita' doppia
;   5 pipistrello gr.   vola sopra i muri, veloce
;   6 melma grande      lenta; sconfitta si divide in due melme
;   7 scheletro grande  lancia ossi verso il giocatore
; Salute 4x quella dei nemici (max 60), un mezzo cuore di forza in piu'.
; Sconfitto da' una pozione e non torna (un bit per stanza in SRAM).
; =============================================================================

DEF BOSS_OAM    EQU 9           ; 9..12 corpo, 13 scudo
DEF BOSS_INV    EQU 24
DEF BOSS_DIE    EQU 40
DEF BOSS_MAXX   EQU (MAZE_TW - 3) * 8   ; 128: resta nelle tile 1..17
DEF BOSS_MAXY   EQU (MAZE_TH - 3) * 8   ; 112
DEF BOSS1_CASTLE EQU 2          ; castelli dei tre boss (indici)
DEF BOSS2_CASTLE EQU 5
DEF BT_MINI     EQU 4           ; primo tipo di mini boss (4 + MT_*)
DEF MINI_MIN_LEVEL EQU 4
DEF MINI_P      EQU 160         ; su 256: radure con un guardiano
DEF MINI_HP_MAX EQU 60
DEF TAG_MINI    EQU $E3

SECTION "Boss code", ROMX, BANK[1]

; per tipo (1..3): salute (mezzi cuori), danno, passo della barra, maschera
; dei frame in cui si muove
BossTab:
    db 20, 2, 2, 1
    db 40, 3, 4, 1
    db 50, 4, 5, 0

; MiniBoss: tile per tipo, maschera di movimento
MiniTab:
    db T_BDEVIL, 1
    db T_BBAT, 0
    db T_BSLIME, 1
    db T_BSKEL, 1

; -> a = boss della stanza corrente (0 nessuno), anche se gia' sconfitto
BossRoomType::
    call CurCellMask
    and a
    ret z
    call AtCastleCenter
    jr nz, .no
    call CastleIndex
    cp BOSS1_CASTLE
    ld b, 1
    jr z, .yes
    cp BOSS2_CASTLE
    ld b, 2
    jr z, .yes
    cp LAST_CASTLE
    ld b, 3
    jr z, .yes
.no
    xor a
    ret
.yes
    ld a, b
    ret

; RenderScreen, dopo lo scavo: nelle stanze dei boss niente muri interni
BossArena:
    call BossRoomType
    and a
    ret z
    ld hl, wBGBuf + BUF_W + 1
    ld b, MAZE_TH - 2
.row
    push hl
    ld c, MAZE_TW - 2
.col
    ld [hl], T_FLOOR
    inc hl
    dec c
    jr nz, .col
    pop hl
    ld de, BUF_W
    add hl, de
    dec b
    jr nz, .row
    ret

; LoadScreen, dopo l'oggetto: c'e' un boss da combattere?
PrepareBoss:
    xor a
    ld [wBossT], a
    ld [wDarkRoom], a
    call BossRoomType
    and a
    jp z, PrepareMini
    ld b, a
    ld c, a
    ld a, 1
.sh
    dec c
    jr z, .bit
    add a
    jr .sh
.bit
    ld c, a
    ld a, [wBosses]
    and c
    ret nz                      ; gia' sconfitto
    ld a, b
    ld [wBossT], a
    cp 3
    jr nz, .lit
    ld a, 1
    ld [wDarkRoom], a           ; l'Ombra: sempre buio
.lit
    xor a
    ld [wItem], a
    ret

InitBoss:
    ld a, [wBossT]
    cp BT_MINI
    jr c, .big
    call InitMini
    jr .common
.big
    dec a
    add a
    add a
    ld hl, BossTab
    call AddAToHL
    ld a, [hl+]
    ld [wBossHP], a
    ld a, [hl+]
    ld [wBossDmg], a
    ld a, [hl+]
    ld [wBossStep], a
    ld a, [hl]
    ld [wBossMask], a
    ld a, 8 * 8
    ld [wBossX], a
    ld a, 3 * 8
    ld [wBossY], a
    ld a, SFX_ROAR
    call PlaySfx
    jr .roared
.common
    ld a, SFX_ROAR_SMALL
    call PlaySfx
.roared
    xor a
    ld [wBossDash], a
    ld a, 60                    ; un attimo di respiro
    ld [wBossInv], a
    ld a, 150
    ld [wBossTimer], a
    xor a
    ld [wBossDie], a
    ld [wBossHide], a
    ld [wBossHit], a
    ld [wBossTurn], a
    ld a, 2                     ; guarda in basso
    ld [wBossFace], a
    jp DrawHUD

; Ogni frame
UpdateBoss:
    ld a, [wBossT]
    and a
    ret z
    ld a, [wBossDie]
    and a
    jr z, .alive
    dec a
    ld [wBossDie], a
    jp z, BossFinish
    jp DrawBoss
.alive
    ld a, [wBossInv]
    and a
    jr z, .noInv
    dec a
    ld [wBossInv], a
.noInv
    ld a, [wBossHide]
    and a
    jr z, .shown
    dec a
    ld [wBossHide], a
    jp DrawBoss
.shown
    call BossAbility
    call BossMoveStep
    call BossContact
    call BossSword
    jp DrawBoss

BossAbility:
    ld a, [wBossT]
    cp BT_MINI
    jp nc, MiniAbility
    cp 2
    jr z, .knight
    ld hl, wBossTimer
    dec [hl]
    ret nz
    cp 3
    jr z, .shadow
    ; Re: evoca un diavoletto
    ld [hl], 200
    jp SummonDevil
.shadow
    ld [hl], 170
    jp ShadowTeleport
.knight
    ld hl, wBossTurn
    ld a, [hl]
    and a
    jr z, .turn
    dec [hl]
    ret
.turn
    ld [hl], 45
    call BossDelta              ; d = |dx|, e = |dy|, wMsx/wMsy = versi
    ld a, d
    cp e
    jr c, .vert
    ld a, [wMsx]
    and a
    ld a, 1                     ; E
    jr z, .face
    ld a, 3                     ; W
    jr .face
.vert
    ld a, [wMsy]
    and a
    ld a, 2                     ; S
    jr z, .face
    xor a                       ; N
.face
    ld [wBossFace], a
    ret

; d = |dx|, e = |dy| fra il centro del boss e il giocatore;
; wMsx/wMsy = $FF se il giocatore sta a sinistra/in alto
BossDelta:
    ld a, [wBossX]
    add 4
    ld b, a
    ld a, [wPX]
    call DiffAbs
    ld d, a
    sbc a
    ld [wMsx], a
    ld a, [wBossY]
    add 4
    ld b, a
    ld a, [wPY]
    call DiffAbs
    ld e, a
    sbc a
    ld [wMsy], a
    ret

BossMoveStep:
    ld a, [wBossDash]
    and a
    jr z, .noDash
    dec a
    ld [wBossDash], a
    call .once                  ; scatto: due passi a frame
    jr .once
.noDash
    ld a, [wBossMask]
    ld b, a
    ld a, [wFrame]
    and b
    ret nz
.once
    ld a, [wBossT]
    cp BT_MINI
    jr c, .free
    cp BT_MINI + MT_BAT
    jp nz, MiniWalk
.free
    ld a, [wPX]
    add 16 - 4
    ld c, BOSS_MAXX
    call ClampPix
    ld b, a
    ld a, [wBossX]
    ld c, 1
    call Approach
    ld [wBossX], a
    ld a, [wPY]
    add 16 - 4
    ld c, BOSS_MAXY
    call ClampPix
    ld b, a
    ld a, [wBossY]
    ld c, 1
    call Approach
    ld [wBossY], a
    ret

BossContact:
    ld a, [wInvuln]
    and a
    ret nz
    call BossDelta
    ld a, d
    cp 11
    ret nc
    ld a, e
    cp 11
    ret nc
    ld a, [wBossDmg]
    jp HurtBy

BossSword:
    ld a, [wSword]
    and a
    ret z
    ld a, [wBossHit]
    and a
    ret nz
    ld a, [wBossX]
    add 4
    ld b, a
    ld a, [wSwordX]
    call DiffAbs
    cp 12
    ret nc
    ld a, [wBossY]
    add 4
    ld b, a
    ld a, [wSwordY]
    call DiffAbs
    cp 12
    ret nc
    ld a, 1
    ld [wBossHit], a
    ld a, [wBossInv]
    and a
    ret nz
    ld a, [wBossT]
    cp 3
    jr nz, .notShadow
    call BossLit
    ret nz                      ; nel buio la spada la attraversa
    jr .hit
.notShadow
    cp 2
    jr nz, .hit
    ; Cavaliere: di fronte para
    ld a, [wFacing]
    ld hl, FacingToDir
    call AddAToHL
    ld a, [wBossFace]
    xor 2
    cp [hl]
    jr nz, .hit
    ld a, 12
    ld [wBossInv], a
    ld a, SFX_GATE              ; clang sullo scudo
    jp PlaySfx
.hit
    ld a, [wSwordDmg]
    ld b, a
    ld a, [wBossHP]
    sub b
    jr z, .dead
    jr c, .dead
    ld [wBossHP], a
    ld a, SFX_HIT
    call PlaySfx
    ld a, BOSS_INV
    ld [wBossInv], a
    jp DrawHUD
.dead
    xor a
    ld [wBossHP], a
    ld a, BOSS_DIE
    ld [wBossDie], a
    jp DrawHUD

; z se il centro del boss e' illuminato
BossLit:
    ld a, [wBossX]
    add 8
    rrca
    rrca
    rrca
    and 31
    ld b, a
    ld a, [wBossY]
    add 8
    rrca
    rrca
    rrca
    and 31
    ld c, a
    call DClass
    and a
    ret

; Re: un diavoletto in uno slot libero, sulla tile del boss
SummonDevil:
    xor a                       ; MT_DEVIL
; a = tipo: un mostro in uno slot libero, sulla tile del boss
SummonMon:
    ld [wMtmp], a
    ld hl, wMon
    ld b, MON_N
.find
    ld a, [hl]
    and a
    jr z, .found
    ld de, MON_SIZE
    add hl, de
    dec b
    jr nz, .find
    ret
.found
    push hl
    ld bc, MON_SIZE
    xor a
    call Memset
    pop hl
    ld a, [wBossX]
    add 4
    and $F8
    ld b, a
    ld a, [wBossY]
    add 4
    and $F8
    ld c, a
    ld [hl], MS_ALIVE
    inc hl
    ld [hl], b                  ; wCX
    inc hl
    ld [hl], c                  ; wCY
    inc hl
    ld [hl], b                  ; wCTX
    inc hl
    ld [hl], c                  ; wCTY
    inc hl
    ld [hl], b                  ; wCPX
    inc hl
    ld [hl], c                  ; wCPY
    inc hl
    ld [hl], 1                  ; wCSpd
    inc hl
    ld a, [wMonHP]
    ld [hl+], a                 ; wCHP
    ld [hl], 20                 ; wCStun
    ASSERT wCStun - wCur == 9
    ld de, wCType - wCStun
    add hl, de
    ld a, [wMtmp]
    ld [hl], a
    ret

; Ombra: sparisce e ricompare lontano dal giocatore
ShadowTeleport:
    ld a, 24
    ld [wBossHide], a
    ld a, 8
    ld [wMtmp], a
.try
    ld b, BOSS_MAXX - 7
    call RandMod
    add 8
    ld [wBossX], a
    ld b, BOSS_MAXY - 7
    call RandMod
    add 8
    ld [wBossY], a
    call BossDelta
    ld a, d
    cp 40
    ret nc
    ld a, e
    cp 40
    ret nc
    ld hl, wMtmp
    dec [hl]
    jr nz, .try
    ret

DrawBoss:
    ld hl, wShadowOAM + BOSS_OAM * 4
    ; nascosto?
    ld a, [wBossHide]
    and a
    jp nz, .hide
    ld a, [wBossDie]
    and a
    jr nz, .show
    ld a, [wBossInv]
    and a
    jr z, .noBlink
    ld a, [wFrame]
    and 2
    jp nz, .hide
.noBlink
    ld a, [wBossT]
    cp 3
    jr nz, .show
    push hl
    call BossLit
    pop hl
    jp nz, .hide
.show
    ; prima tile
    ld a, [wBossDie]
    and a
    ld a, T_POOF
    ld [wMtmp], a
    jr nz, .tiles
    ld a, [wBossT]
    cp BT_MINI
    jr c, .bigT
    sub BT_MINI
    add a
    ld de, MiniTab
    add e
    ld e, a
    adc d
    sub e
    ld d, a
    ld a, [de]
    ld b, a
    jr .anim
.bigT
    dec a
    ld b, T_KING
    jr z, .anim
    dec a
    ld b, T_KNIGHT
    jr z, .still
    ld b, T_SHADOW
.anim
    ld a, [wFrame]
    and 16
    rrca
    rrca                        ; 0 o 4
    add b
    ld b, a
.still
    ld a, b
    ld [wMtmp], a
.tiles
    ld c, 0                     ; quadrante
.q
    ld a, c
    and 2
    add a
    add a                       ; 0 o 8
    ld b, a
    ld a, [wBossY]
    add 16
    add b
    ld [hl+], a
    ld a, c
    and 1
    add a
    add a
    add a
    ld b, a
    ld a, [wBossX]
    add 8 + 4
    add b
    ld [hl+], a
    ld a, [wBossDie]
    and a
    ld a, [wMtmp]
    jr nz, .same
    add c
.same
    ld [hl+], a
    ld [hl], 0
    inc hl
    inc c
    ld a, c
    cp 4
    jr nz, .q
    ; scudo del cavaliere
    ld a, [wBossT]
    cp 2
    jr nz, .noShield
    ld a, [wBossDie]
    and a
    jr nz, .noShield
    ld a, [wBossFace]
    add a
    ld de, ShieldTab
    add e
    ld e, a
    adc d
    sub e
    ld d, a
    ld a, [de]
    ld b, a
    inc de
    ld a, [wBossY]
    add 16
    add b
    ld [hl+], a
    ld a, [de]
    ld b, a
    ld a, [wBossX]
    add 8 + 4
    add b
    ld [hl+], a
    ld a, T_SHIELD
    ld [hl+], a
    ld [hl], 0
    ret
.noShield
    ld [hl], 0
    ret
.hide
    ld b, 5
.h
    ld [hl], 0
    inc hl
    inc hl
    inc hl
    inc hl
    dec b
    jr nz, .h
    ret

ShieldTab:                      ; dy, dx dello scudo per N, E, S, W
    db -4, 4
    db 4, 12
    db 12, 4
    db 4, -4

; Boss sconfitto: compare la chiave (o la stella)
BossFinish:
    ld a, SFX_BOSSDOWN
    call PlaySfx
    ld a, [wBossT]
    cp BT_MINI
    jp nc, MiniFinish
    ld c, a
    ld a, 1
.sh
    dec c
    jr z, .bit
    add a
    jr .sh
.bit
    ld b, a
    ld a, [wBosses]
    or b
    ld [wBosses], a
    xor a
    ld [wBossT], a
    ld hl, wShadowOAM + BOSS_OAM * 4
    call DrawBoss.hide
    call SelectMusic
    call SaveGame
    call RegionItem
    ld [wItem], a
    call ShowItemSprite
    call DrawHUD
    ld hl, strBossDown
    jp ShowToast

; Sprite dell'oggetto della stanza (slot 2)
ShowItemSprite:
    ld a, [wItem]
    and a
    ret z
    cp ITEM_STAR
    ld b, T_STAR
    jr z, .tile
    call CastleIndex            ; l'oggetto per il terreno del castello dopo
    ld hl, wTerrOrd
    call AddAToHL
    ld a, [hl]
    add T_ITEM
    ld b, a
.tile
    ld hl, wShadowOAM + 8
    ld a, ITEM_TY * 8 + 16
    ld [hl+], a
    ld a, ITEM_TX * 8 + 8 + 4
    ld [hl+], a
    ld a, b
    ld [hl+], a
    ld [hl], 0
    ret

; HUD durante il combattimento: "B" e una barra di 10 cuori al posto di LV e K
DrawBossBar:
    ld a, [wBossT]
    and a
    ret z
    ld a, FONT_INV
    ld [wFontOfs], a
    ld de, wBGBuf + HUD_ROW * BUF_W
    ld a, "B"
    call PutChar
    xor a
    ld [wFontOfs], a
    ld a, [wBossStep]
    ld c, a                     ; passo
    ld b, 0                     ; soglia
    ld l, 10
.seg
    ld a, [wBossHP]
    cp b
    jr z, .empty
    jr c, .empty
    ld a, T_HEART
    jr .put
.empty
    ld a, T_HEART_E
.put
    ld [de], a
    inc de
    ld a, b
    add c
    ld b, a
    dec l
    jr nz, .seg
    ret

strBossDown: db "BOSS DEFEATED", 0

SECTION "Boss vars", WRAM0
wBossT::    ds 1                ; boss in corso (0 nessuno)
wBossX:     ds 1
wBossY:     ds 1
wBossHP:    ds 1
wBossInv:   ds 1
wBossTimer: ds 1
wBossTurn:  ds 1
wBossFace:  ds 1
wBossHit::  ds 1
wBossDie:   ds 1
wBossHide:  ds 1
wBosses::   ds 1                ; boss sconfitti (salvato)
wDarkRoom:: ds 1                ; stanza sempre buia
wBossDmg:   ds 1                ; mezzi cuori tolti al contatto
wBossStep:  ds 1                ; mezzi cuori per cuore della barra
wBossMask:  ds 1                ; si muove nei frame con (wFrame & mask) = 0
wBossDash:  ds 1                ; frame di scatto rimasti

; =============================================================================
; Mini boss
; =============================================================================
SECTION "Mini boss code", ROMX, BANK[1]

; PrepareBoss in una stanza senza boss: un guardiano nella radura?
PrepareMini:
    ld a, [wHasClear]
    and a
    ret z
    ld a, [wLevel]
    cp MINI_MIN_LEVEL
    ret c
    call IsMiniBeaten
    ret nz
    ld a, [wGX]
    ld c, a
    ld a, [wGY]
    ld d, a
    ld b, TAG_MINI
    call SeedRng
    call Rand
    cp MINI_P
    ret nc
    ; un posto 3x3 libero lontano dal giocatore
    ld a, 40
    ld [wMtmp], a
.try
    ld b, MAZE_TW - 4
    call RandMod
    add 2
    ld [wMiniTX], a
    ld b, MAZE_TH - 4
    call RandMod
    add 2
    ld [wMiniTY], a
    call Fits3
    jr nz, .next
    ; lontano dall'ingresso
    ld a, [wMiniTX]
    add a
    add a
    add a
    ld b, a
    ld a, [wPX]
    call DiffAbs
    cp 48
    jr nc, .found
    ld a, [wMiniTY]
    add a
    add a
    add a
    ld b, a
    ld a, [wPY]
    call DiffAbs
    cp 48
    jr nc, .found
.next
    ld hl, wMtmp
    dec [hl]
    jr nz, .try
    ret
.found
    ; il tipo: quello che comparirebbe li' (dipende dal bioma)
    ld a, [wMiniTX]
    add a
    add a
    add a
    ld [wCX], a
    ld a, [wMiniTY]
    add a
    add a
    add a
    ld [wCY], a
    call PickType
    add BT_MINI
    ld [wBossT], a
    ret

; nz se una delle 3x3 tile attorno a (wMiniTX, wMiniTY) non e' pavimento
Fits3:
    ld a, [wMiniTY]
    dec a
    ld c, a
    ld e, 3
.row
    ld a, [wMiniTX]
    dec a
    ld b, a
    ld d, 3
.col
    push de
    call ClsAt
    pop de
    and a                       ; TC_FLOOR
    ret nz
    inc b
    dec d
    jr nz, .col
    inc c
    dec e
    jr nz, .row
    xor a
    ret

; InitBoss per un mini boss
InitMini:
    ; salute: 4x quella dei mostri, al massimo MINI_HP_MAX
    ld a, [wMonHP]
    add a
    add a
    cp MINI_HP_MAX
    jr c, .hp
    ld a, MINI_HP_MAX
.hp
    ld [wBossHP], a
    ; passo della barra: salute / 10 arrotondato in su
    add 9
    ld b, 10
    call DivB
    ld [wBossStep], a
    ld a, [wMonDmg]
    inc a
    ld [wBossDmg], a
    ld a, [wBossT]
    sub BT_MINI
    add a
    inc a
    ld hl, MiniTab
    call AddAToHL
    ld a, [hl]
    ld [wBossMask], a
    ; in alto a sinistra del 3x3, centrato
    ld a, [wMiniTX]
    dec a
    add a
    add a
    add a
    add 4
    ld [wBossX], a
    ld a, [wMiniTY]
    dec a
    add a
    add a
    add a
    add 4
    ld [wBossY], a
    ld a, 90
    ld [wBossTimer], a
    ret

MiniAbility:
    ld hl, wBossTimer
    dec [hl]
    ret nz
    cp BT_MINI + MT_DEVIL
    jr z, .dash
    cp BT_MINI + MT_SKEL
    jr z, .throw
    ld [hl], 200
    ret
.dash
    ld [hl], 120
    ld a, 20
    ld [wBossDash], a
    ret
.throw
    ld [hl], 80
    call BossDelta              ; d = |dx|, e = |dy|
    ld a, d
    cp e
    jr c, .vert
    ld e, 0
    ld a, [wMsx]
    and a
    ld d, PROJ_SPD
    jr z, .go
    ld d, -PROJ_SPD
    jr .go
.vert
    ld d, 0
    ld a, [wMsy]
    and a
    ld e, PROJ_SPD
    jr z, .go
    ld e, -PROJ_SPD
.go
    ld a, [wBossX]
    add 4
    ld b, a
    ld a, [wBossY]
    add 4
    ld c, a
    jp SpawnProj

; Un passo verso il giocatore, solo dove il corpo (16x16) ci sta
MiniWalk:
    ld a, [wPX]
    add 16 - 4
    ld c, BOSS_MAXX
    call ClampPix
    ld b, a
    ld a, [wBossX]
    ld c, 1
    call Approach
    ld b, a
    ld a, [wBossY]
    ld c, a
    push bc
    call BodyFits
    pop bc
    jr nz, .noX
    ld a, b
    ld [wBossX], a
.noX
    ld a, [wPY]
    add 16 - 4
    ld c, BOSS_MAXY
    call ClampPix
    ld b, a
    ld a, [wBossY]
    ld c, 1
    call Approach
    ld c, a
    ld a, [wBossX]
    ld b, a
    push bc
    call BodyFits
    pop bc
    ret nz
    ld a, c
    ld [wBossY], a
    ret

; b, c = posizione in pixel del corpo -> z se gli angoli stanno sul pavimento
; (un po' di margine: la testa puo' sporgere sui muri)
BodyFits:
    ld a, b
    add 2
    ld [wMiniL], a
    add 11
    ld [wMiniR], a
    ld a, c
    add 6
    call .rowAt
    ret nz
    ld a, c
    add 15
.rowAt
    rrca
    rrca
    rrca
    and 31
    ld e, a                     ; tile y
    ld a, [wMiniL]
    call .at
    ret nz
    ld a, [wMiniR]
.at
    push bc
    rrca
    rrca
    rrca
    and 31
    ld b, a
    ld c, e
    push de
    call ClsAt
    pop de
    pop bc
    and a                       ; TC_FLOOR
    ret z
    cp TC_GATE_OPEN
    ret

; Mini boss sconfitto: pozione, bit in SRAM, la melma si divide
MiniFinish:
    ld a, SFX_BOSSDOWN
    call PlaySfx
    ld a, [wBossT]
    cp BT_MINI + MT_SLIME
    jr nz, .noSplit
    ld a, MT_SLIME
    call SummonMon
    ld a, [wBossX]
    add 8
    ld [wBossX], a
    ld a, MT_SLIME
    call SummonMon
.noSplit
    xor a
    ld [wBossT], a
    ld hl, wShadowOAM + BOSS_OAM * 4
    call DrawBoss.hide
    call SelectMusic
    call MiniBit
    ld b, a
    call RamOn
    ld a, [hl]
    or b
    ld [hl], a
    call RamOff
    ld a, [wPotions]
    cp MAX_POTIONS
    jr nc, .full
    inc a
    ld [wPotions], a
.full
    call SaveGame
    call DrawHUD
    ld hl, strMiniDown
    jp ShowToast

; nz se il guardiano di questa stanza e' gia' stato sconfitto
IsMiniBeaten:
    call MiniBit
    ld b, a
    call RamOn
    ld a, [hl]
    and b
    push af
    call RamOff
    pop af
    ret

MiniBit:
    ld de, SAVE_MINI
    jp RoomBit

strMiniDown: db "GUARDIAN BEATEN", 0

SECTION "Mini boss vars", WRAM0
wMiniTX:    ds 1
wMiniTY:    ds 1
wMiniL:     ds 1
wMiniR:     ds 1
