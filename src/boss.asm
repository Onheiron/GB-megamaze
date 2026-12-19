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
; =============================================================================

DEF BOSS_OAM    EQU 9           ; 9..12 corpo, 13 scudo
DEF BOSS_INV    EQU 24
DEF BOSS_DIE    EQU 40
DEF BOSS_MAXX   EQU (MAZE_TW - 3) * 8   ; 128: resta nelle tile 1..17
DEF BOSS_MAXY   EQU (MAZE_TH - 3) * 8   ; 112

SECTION "Boss code", ROMX

; per tipo (1..3): salute (mezzi cuori), danno, passo della barra, maschera
; dei frame in cui si muove
BossTab:
    db 20, 2, 2, 1
    db 40, 3, 4, 1
    db 50, 4, 5, 0

; hl = riga di BossTab del boss corrente
BossRow:
    ld a, [wBossT]
    dec a
    add a
    add a
    ld hl, BossTab
    jp AddAToHL

; -> a = boss della stanza corrente (0 nessuno), anche se gia' sconfitto
BossRoomType::
    call CurCellMask
    and a
    ret z
    ld a, [wCastleCX]
    ld b, a
    ld a, [wScrX]
    cp b
    jr nz, .no
    ld a, [wCastleCY]
    ld b, a
    ld a, [wScrY]
    cp b
    jr nz, .no
    call CastleIndex
    cp 9
    ld b, 1
    jr z, .yes
    cp 49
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
    ret z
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
    call BossRow
    ld a, [hl]
    ld [wBossHP], a
    ld a, 8 * 8
    ld [wBossX], a
    ld a, 3 * 8
    ld [wBossY], a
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
    call BossRow
    inc hl
    inc hl
    inc hl
    ld a, [wFrame]
    and [hl]
    ret nz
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
    call BossRow
    inc hl
    ld a, [hl]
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
    ret
.hit
    ld a, [wSwordDmg]
    ld b, a
    ld a, [wBossHP]
    sub b
    jr z, .dead
    jr c, .dead
    ld [wBossHP], a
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
    ld a, [wBossT]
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
    ld b, T_KEY
.tile
    ld hl, wShadowOAM + 8
    ld a, ITEM_TY * 8 + 16
    ld [hl+], a
    ld a, ITEM_TX * 8 + 8 + 4
    ld [hl+], a
    ld a, b
    ld [hl+], a
    ld [hl], OAMF_PRI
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
    call BossRow
    inc hl
    inc hl
    ld c, [hl]                  ; passo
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
