; =============================================================================
; Boss
;
; Stanno nella stanza centrale dei castelli 1..9, al posto dell'oggetto (o
; della stella): l'oggetto compare quando il boss e' sconfitto. La stanza e'
; sempre un'arena senza muri interni. Un boss e' 16x16 (quattro sprite); la
; sua grafica (due fotogrammi e il proiettile) si carica entrando.
; Il boss ha il tema del terreno del suo castello; salute e forza crescono
; con il castello (salute 14 + 6k mezzi cuori, forza 1 + k/3).
;   acqua     kraken      si immerge e riemerge vicino; spara bolle
;   lava      demone      evoca diavoletti; palle di fuoco
;   ghiaccio  golem       lento, ma scatta come su una lastra di ghiaccio
;   voragine  arpia       vola veloce, picchiate; piume
;   sabbia    verme       si insabbia e sbuca accanto al giocatore
;   fulmini   cavaliere   scudo davanti (di fronte para); scintille
;   ombra     ombra       stanza buia: si vede e si ferisce solo nella
;                         luce; sparisce e ricompare lontano
;   rovi      albero      lentissimo, spara semi spesso
;   palude    rospo       salta; evoca melme; sconfitto si divide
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
DEF BT_MINI     EQU 16          ; primo tipo di mini boss (16 + MT_*);
                                ; 1..9: il boss del castello k
; abilita' dei boss
DEF AB_NONE     EQU 0
DEF AB_DEVIL    EQU 1           ; evoca un diavoletto
DEF AB_SLIME    EQU 2           ; evoca una melma
DEF AB_SHOOT    EQU 3           ; proiettile verso il giocatore
DEF AB_DASH     EQU 4           ; scatto
DEF AB_FAR      EQU 5           ; sparisce e ricompare lontano
DEF AB_BURROW   EQU 6           ; sparisce e ricompare vicino
DEF MINI_MIN_LEVEL EQU 4
DEF MINI_P      EQU 160         ; su 256: radure con un guardiano
DEF MINI_HP_MAX EQU 60
DEF TAG_MINI    EQU $E3

SECTION "Boss code", ROMX, BANK[1]

; per tema (terreno): maschera dei frame in cui si muove, abilita' 1 e suo
; periodo, abilita' 2 e suo periodo (0 = nessuna)
BossThTab:
    db 1, AB_BURROW, 160, AB_SHOOT, 70     ; kraken
    db 1, AB_DEVIL, 200, AB_SHOOT, 90      ; demone
    db 1, AB_DASH, 110, AB_NONE, 0         ; golem
    db 0, AB_DASH, 140, AB_SHOOT, 100      ; arpia
    db 1, AB_BURROW, 120, AB_NONE, 0       ; verme
    db 1, AB_NONE, 0, AB_SHOOT, 80         ; cavaliere
    db 0, AB_FAR, 170, AB_NONE, 0          ; ombra
    db 3, AB_SHOOT, 50, AB_NONE, 0         ; albero
    db 1, AB_DASH, 90, AB_SLIME, 220       ; rospo

; brano del combattimento per tema (0..2 dopo SONG_KING)
BossSongTab::
    db 1, 0, 1, 0, 0, 1, 2, 2, 2

; MiniBoss: tile per tipo, maschera di movimento
MiniTab:
    db T_BDEVIL, 1
    db T_BBAT, 0
    db T_BSLIME, 1
    db T_BSKEL, 1

; -> a = boss della stanza corrente (0 nessuno), anche se gia' sconfitto:
; il centro del castello k ha il boss k (il primo castello non ne ha)
BossRoomType::
    call CurCellMask
    and a
    ret z
    call AtCastleCenter
    jr nz, .no
    jp CastleIndex
.no
    xor a
    ret

; a = castello -> hl = byte di wBosses, a = suo bit
BossBit:
    ld hl, wBosses
    cp 8
    jr c, .lo
    inc hl
.lo
    and 7
    ld b, a
    ld a, 1
    inc b
.sh
    dec b
    ret z
    add a
    jr .sh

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
    ld a, $FF
    ld [wBossTh], a
    ld a, T_BONE
    ld [wProjTile], a
    call BossRoomType
    and a
    jp z, PrepareMini
    ld [wBossK], a
    call BossBit
    and [hl]
    ret nz                      ; gia' sconfitto
    ld a, [wBossK]
    ld [wBossT], a
    call CastleTerr
    ld [wBossTh], a
    cp TERR_SHADOW
    jr nz, .lit
    ld a, 1
    ld [wDarkRoom], a           ; l'ombra: sempre buio
.lit
    ; la grafica del boss (l'LCD qui e' spento)
    ld a, [wBossTh]
    ld h, a
    ld l, 0                     ; * 256
    swap a
    ld e, a
    and $0F
    ld d, a
    ld a, e
    and $F0
    ld e, a                     ; * 16
    add hl, de                  ; * 272 = BOSS_TILES * 16
    ld de, BossGfx
    add hl, de
    ld de, _VRAM + T_BOSS * 16
    ld bc, BOSS_TILES * 16
    call MemcpyBank3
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
    ld a, [wBossK]
    ld b, a
    add a
    add b
    add a                       ; 6k
    add 14
    ld [wBossHP], a
    add 9
    ld b, 10
    call DivB
    ld [wBossStep], a
    ld a, [wBossK]
    ld b, 3
    call DivB
    inc a
    ld [wBossDmg], a
    ld a, [wBossTh]
    ld b, a
    add a
    add a
    add b
    ld hl, BossThTab
    call AddAToHL
    ld a, [hl+]
    ld [wBossMask], a
    ld a, [hl+]
    ld [wBossAb1], a
    ld a, [hl+]
    ld [wBossP1], a
    ld a, [hl+]
    ld [wBossAb2], a
    ld a, [hl]
    ld [wBossP2], a
    ld a, 100
    ld [wBossTimer2], a
    ld a, T_BOSS + BOSS_TILES - 1
    ld [wProjTile], a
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
    ld a, [wBossTh]
    cp TERR_BOLT
    call z, KnightTurn
    ld hl, wBossTimer
    dec [hl]
    jr nz, .t2
    ld a, [wBossP1]
    ld [hl], a
    ld a, [wBossAb1]
    call DoAbility
.t2
    ld a, [wBossP2]
    and a
    ret z
    ld hl, wBossTimer2
    dec [hl]
    ret nz
    ld [hl], a
    ld a, [wBossAb2]
    ; fall-through

; a = abilita' (AB_*)
DoAbility:
    dec a
    jp z, SummonDevil
    dec a
    jr z, .slime
    dec a
    jp z, BossShoot
    dec a
    jr z, .dash
    dec a
    jp z, ShadowTeleport
    dec a
    jp z, Burrow
    ret
.slime
    ld a, MT_SLIME
    jp SummonMon
.dash
    ld a, 24
    ld [wBossDash], a
    ret

; Sparisce e ricompare a 18..33 px dal giocatore (verme, kraken)
Burrow:
    ld a, 40
    ld [wBossHide], a
    ld a, [wPX]
    call .near
    ld c, BOSS_MAXX
    call ClampPix
    ld [wBossX], a
    ld a, [wPY]
    call .near
    ld c, BOSS_MAXY
    call ClampPix
    ld [wBossY], a
    ret
; a = coordinata del giocatore -> a + 16 +- (18..33), per ClampPix
.near
    add 16 - 4
    ld c, a
    call Rand
    and 15
    add 18
    ld b, a
    call Rand
    rrca
    ld a, c
    jr c, .neg
    add b
    ret nc
    ld a, $FF
    ret
.neg
    sub b
    ret nc
    xor a
    ret

; Cavaliere: ogni tanto si gira verso il giocatore
KnightTurn:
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
    ld a, [wBossTh]
    cp TERR_SHADOW
    jr nz, .notShadow
    call BossLit
    ret nz                      ; nel buio la spada la attraversa
    jr .hit
.notShadow
    cp TERR_BOLT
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
    ld a, [wBossTh]
    cp TERR_SHADOW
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
    ld a, [wFrame]
    and 16
    rrca
    rrca                        ; guardiani: 0 o 4 (due fotogrammi)
    jr .anim
.bigT
    ld b, T_BOSS
    ld a, [wFrame]
    and 48
    rrca
    rrca                        ; boss: 0, 4, 8 o 12 (quattro fotogrammi)
.anim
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
    ld a, [wBossTh]
    cp TERR_BOLT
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
    call BossBit
    or [hl]
    ld [hl], a
    ld a, [wBossTh]
    cp TERR_SWAMP
    jr nz, .noSplit             ; il rospo si divide in due melme
    ld a, MT_SLIME
    call SummonMon
    ld a, MT_SLIME
    call SummonMon
.noSplit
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
wBosses::   ds 2                ; boss sconfitti: bit k (salvato)
wBossK:     ds 1                ; castello del boss
wBossTh:    ds 1                ; tema (terreno), $FF per i mini boss
wBossAb1:   ds 1
wBossP1:    ds 1
wBossAb2:   ds 1
wBossP2:    ds 1
wBossTimer2: ds 1
wProjTile:: ds 1                ; tile dei proiettili (ossa o del boss)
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
    ; fall-through

; Proiettile verso il giocatore, nella direzione principale
BossShoot:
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
