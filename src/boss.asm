; =============================================================================
; Boss
;
; Stanno nella stanza centrale dei castelli 1..9, al posto dell'oggetto (o
; della stella): l'oggetto compare quando il boss e' sconfitto. La stanza e'
; sempre un'arena senza muri interni. Un boss e' 16x16 (quattro sprite); la
; sua grafica (due fotogrammi e il proiettile) si carica entrando.
; Il boss ha il tema del terreno del suo castello; salute, forza e armatura
; crescono con il castello k (salute 20 + 12k, forza 1 + 2k/3 mezzi cuori,
; armatura k/3). Sconfitto da' 20 * XPL(livello) di esperienza.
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
; bioma. Aspetta al centro della sua piazzetta finche' il giocatore non esce
; allo scoperto (una tile con le 3x3 attorno libere, vicino alla piazzetta);
; allora attacca, muovendosi solo dove ci sta tutto (il pipistrello vola).
; Se il giocatore torna nei corridoi, o se resta incastrato, salta indietro
; al centro della piazzetta (sopra i muri) e aspetta di nuovo.
;   4 diavolo grande    scatta a velocita' doppia verso il giocatore
;   5 pipistrello gr.   vola sopra i muri; ogni tanto picchia (scatto)
;   6 melma grande      salta addosso al giocatore; sconfitta si divide
;   7 scheletro grande  lancia ossi verso il giocatore
; Salute 4x quella del nemico (max 200), forza, armatura e stazza in piu'.
; Le pause fra gli attacchi si accorciano con il livello. Sconfitto da'
; una pozione, 8 * XPL(livello) di esperienza, e non torna (bit in SRAM).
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
DEF MINI_MIN_LEVEL EQU 2
DEF MINI_P      EQU 160         ; su 256: radure con un guardiano
DEF MINI_HP_MAX EQU 200
DEF JUMP_T      EQU 32          ; frame di un salto
DEF MI_HOME     EQU 0           ; stati del guardiano (wMiniSt)
DEF MI_FIGHT    EQU 1
DEF MI_JUMP     EQU 2
DEF MINI_LOST   EQU 40          ; frame col giocatore nei corridoi
DEF MINI_STUCK  EQU 60          ; frame fermo lontano dal giocatore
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
    ldh [hBossT], a
    ld [wDarkRoom], a
    ld a, $FF
    ldh [hBossTh], a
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
    ldh [hBossT], a
    call CastleTerr
    ldh [hBossTh], a
    cp TERR_SHADOW
    jr nz, .lit
    ld a, 1
    ld [wDarkRoom], a           ; l'ombra: sempre buio
.lit
    ; la grafica del boss (l'LCD qui e' spento)
    ldh a, [hBossTh]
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
    ldh [hItem], a
    ret

InitBoss:
    ldh a, [hBossT]
    cp BT_MINI
    jr c, .big
    call InitMini
    jr .common
.big
    ld a, [wBossK]
    ld b, a
    add a
    add b
    add a
    add a                       ; 12k
    add 20
    ldh [hBossHP], a
    add 9
    ld b, 10
    call DivB
    ld [wBossStep], a
    ld a, [wBossK]
    ld b, 3
    call DivB
    ld [wBossArm], a
    add 2
    ld [wBossMass], a
    ld a, [wBossK]
    add a
    ld b, 3
    call DivB
    inc a
    ld [wBossDmg], a
    ld [wProjDmg], a
    ldh a, [hBossTh]
    ld b, a
    add a
    add a
    add b
    ld hl, BossThTab
    rst AddAToHL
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
    ldh [hBossX], a
    ld a, 3 * 8
    ldh [hBossY], a
    ld a, SFX_ROAR
    rst PlaySfx
    jr .roared
.common
    ld a, SFX_ROAR_SMALL
    rst PlaySfx
.roared
    xor a
    ld [wBossDash], a
    ld [wMiniSt], a
    ld [wJumpT], a
    ld [wMiniLost], a
    ld [wMiniStuck], a
    ld a, 60                    ; un attimo di respiro
    ldh [hBossInv], a
    ld a, 150
    ld [wBossTimer], a
    xor a
    ldh [hBossDie], a
    ldh [hBossHide], a
    ld [wBossHit], a
    ld [wBossTurn], a
    ld a, 2                     ; guarda in basso
    ld [wBossFace], a
    jp DrawHUD

; Ogni frame
UpdateBoss:
    ldh a, [hBossT]
    and a
    ret z
    ldh a, [hBossDie]
    and a
    jr z, .alive
    dec a
    ldh [hBossDie], a
    jp z, BossFinish
    jp DrawBoss
.alive
    ldh a, [hBossInv]
    and a
    jr z, .noInv
    dec a
    ldh [hBossInv], a
.noInv
    ldh a, [hBossHide]
    and a
    jr z, .shown
    dec a
    ldh [hBossHide], a
    jp DrawBoss
.shown
    ldh a, [hBossT]
    cp BT_MINI
    jr c, .big
    call MiniThink
    jr .acts
.big
    call BossAbility
    call BossMoveStep
.acts
    call BossContact
    call BossSword
    ; in volo si disegna piu' in alto
    ld a, [wMiniSt]
    cp MI_JUMP
    jp nz, DrawBoss
    call JumpZ
    ld b, a
    ldh a, [hBossY]
    push af
    sub b
    jr nc, .zy
    xor a
.zy
    ldh [hBossY], a
    call DrawBoss
    pop af
    ldh [hBossY], a
    ret

BossAbility:
    ldh a, [hBossTh]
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
    ldh [hBossHide], a
    ldh a, [hPX]
    call .near
    ld c, BOSS_MAXX
    call ClampPix
    ldh [hBossX], a
    ldh a, [hPY]
    call .near
    ld c, BOSS_MAXY
    call ClampPix
    ldh [hBossY], a
    ret
; a = coordinata del giocatore -> a + 16 +- (18..33), per ClampPix
.near
    add 16 - 4
    ld c, a
    rst RstRand
    and 15
    add 18
    ld b, a
    rst RstRand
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
    call BossDelta              ; d = |dx|, e = |dy|, hMsx/hMsy = versi
    ld a, d
    cp e
    jr c, .vert
    ldh a, [hMsx]
    and a
    ld a, 1                     ; E
    jr z, .face
    ld a, 3                     ; W
    jr .face
.vert
    ldh a, [hMsy]
    and a
    ld a, 2                     ; S
    jr z, .face
    xor a                       ; N
.face
    ld [wBossFace], a
    ret

; d = |dx|, e = |dy| fra il centro del boss e il giocatore;
; hMsx/hMsy = $FF se il giocatore sta a sinistra/in alto
BossDelta:
    ldh a, [hBossX]
    add 4
    ld b, a
    ldh a, [hPX]
    call DiffAbs
    ld d, a
    sbc a
    ldh [hMsx], a
    ldh a, [hBossY]
    add 4
    ld b, a
    ldh a, [hPY]
    call DiffAbs
    ld e, a
    sbc a
    ldh [hMsy], a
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
    ldh a, [hFrame]
    and b
    ret nz
.once
    ldh a, [hBossT]
    cp BT_MINI
    jr c, .free
    cp BT_MINI + MT_BAT
    jp nz, MiniWalk
.free
    ldh a, [hPX]
    add 16 - 4
    ld c, BOSS_MAXX
    call ClampPix
    ld b, a
    ldh a, [hBossX]
    ld c, 1
    call Approach
    ldh [hBossX], a
    ldh a, [hPY]
    add 16 - 4
    ld c, BOSS_MAXY
    call ClampPix
    ld b, a
    ldh a, [hBossY]
    ld c, 1
    call Approach
    ldh [hBossY], a
    ret

BossContact:
    ldh a, [hInvuln]
    and a
    ret nz
    ld a, [wMiniSt]
    cp MI_JUMP
    ret z                       ; in volo
    call BossDelta
    ld a, d
    cp 11
    ret nc
    ld a, e
    cp 11
    ret nc
    ldh a, [hBossX]
    add 4
    ld b, a
    ldh a, [hBossY]
    add 4
    ld c, a
    ld a, [wBossMass]
    call SetKnock
    ld a, [wBossDmg]
    jp HurtBy

BossSword:
    ld a, [wBossZap]            ; danno magico in sospeso (magic.asm)
    and a
    jr z, .noZap
    ld b, a
    xor a
    ld [wBossZap], a
    ldh a, [hBossInv]
    and a
    ret nz
    jp .dmg
.noZap
    ld a, [wBossHit]
    and a
    ret nz
    ld a, [wMiniSt]
    cp MI_JUMP
    ret z                       ; in volo
    ldh a, [hBossX]
    add 2
    ld b, a
    ldh a, [hBossY]
    add 2
    ld c, a
    ld d, 12
    call InSwordBox
    ret nc
    ld a, 1
    ld [wBossHit], a
    call ArrowHit
    ldh a, [hBossInv]
    and a
    ret nz
    ldh a, [hBossTh]
    cp TERR_SHADOW
    jr nz, .notShadow
    call BossLit
    ret nz                      ; nel buio la spada la attraversa
    jr .hit
.notShadow
    cp TERR_BOLT
    jr nz, .hit
    ; Cavaliere: di fronte para
    ld a, [wAtkFace]
    ld hl, FacingToDir
    rst AddAToHL
    ld a, [wBossFace]
    xor 2
    cp [hl]
    jr nz, .hit
    ld a, 12
    ldh [hBossInv], a
    ld a, SFX_GATE              ; clang sullo scudo
    jp PlaySfx
.hit
    ld a, [wBossArm]
    call SwordDamage
    ld b, a
.dmg
    call LeechHeal              ; (Leech Pendant, shop.asm)
    ldh a, [hBossHP]
    sub b
    jr z, .dead
    jr c, .dead
    ldh [hBossHP], a
    ld a, SFX_HIT
    rst PlaySfx
    ld a, BOSS_INV
    ldh [hBossInv], a
    jp DrawHUD
.dead
    xor a
    ldh [hBossHP], a
    ld a, BOSS_DIE
    ldh [hBossDie], a
    jp DrawHUD

; z se il centro del boss e' illuminato
BossLit:
    ldh a, [hBossX]
    add 8
    rrca
    rrca
    rrca
    and 31
    ld b, a
    ldh a, [hBossY]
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
    ldh [hMtmp], a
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
    ldh a, [hBossX]
    add 4
    and $F8
    ld b, a
    ldh a, [hBossY]
    add 4
    and $F8
    ld c, a
    ld [hl], MS_ALIVE
    inc hl
    ld [hl], b                  ; hCX
    inc hl
    ld [hl], c                  ; hCY
    inc hl
    ld [hl], b                  ; hCTX
    inc hl
    ld [hl], c                  ; hCTY
    inc hl
    ld [hl], b                  ; hCPX
    inc hl
    ld [hl], c                  ; hCPY
    inc hl
    push hl
    ldh a, [hMtmp]
    call MonStatPtr
    ld a, [hl]                  ; MS_HP
    ld c, a
    ld a, MS_SPD
    rst AddAToHL
    ld a, [hl]
    pop hl
    ld [hl+], a                 ; hCSpd
    ld a, c
    ld [hl+], a                 ; hCHP
    ld [hl], 20                 ; hCStun
    ASSERT hCStun - hCur == 9
    ld de, hCType - hCStun
    add hl, de
    ldh a, [hMtmp]
    ld [hl], a
    ret

; Ombra: sparisce e ricompare lontano dal giocatore
ShadowTeleport:
    ld a, 24
    ldh [hBossHide], a
    ld a, 8
    ldh [hMtmp], a
.try
    ld b, BOSS_MAXX - 7
    rst RstRandMod
    add 8
    ldh [hBossX], a
    ld b, BOSS_MAXY - 7
    rst RstRandMod
    add 8
    ldh [hBossY], a
    call BossDelta
    ld a, d
    cp 40
    ret nc
    ld a, e
    cp 40
    ret nc
    ld hl, hMtmp
    dec [hl]
    jr nz, .try
    ret

DrawBoss:
    ld hl, wShadowOAM + BOSS_OAM * 4
    ; nascosto?
    ldh a, [hBossHide]
    and a
    jp nz, .hide
    ldh a, [hBossDie]
    and a
    jr nz, .show
    ldh a, [hBossInv]
    and a
    jr z, .noBlink
    ldh a, [hFrame]
    and 2
    jp nz, .hide
.noBlink
    ldh a, [hBossTh]
    cp TERR_SHADOW
    jr nz, .show
    push hl
    call BossLit
    pop hl
    jp nz, .hide
.show
    ; prima tile
    ldh a, [hBossDie]
    and a
    ld a, T_POOF
    ldh [hMtmp], a
    jr nz, .tiles
    ldh a, [hBossT]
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
    ldh a, [hFrame]
    and 16
    rrca
    rrca                        ; guardiani: 0 o 4 (due fotogrammi)
    jr .anim
.bigT
    ld b, T_BOSS
    ldh a, [hFrame]
    and 48
    rrca
    rrca                        ; boss: 0, 4, 8 o 12 (quattro fotogrammi)
.anim
    add b
    ld b, a
.still
    ld a, b
    ldh [hMtmp], a
.tiles
    ld c, 0                     ; quadrante
.q
    ld a, c
    and 2
    add a
    add a                       ; 0 o 8
    ld b, a
    ldh a, [hBossY]
    add 16
    add b
    ld [hl+], a
    ld a, c
    and 1
    add a
    add a
    add a
    ld b, a
    ldh a, [hBossX]
    add 8 + 4
    add b
    ld [hl+], a
    ldh a, [hBossDie]
    and a
    ldh a, [hMtmp]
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
    ldh a, [hBossTh]
    cp TERR_BOLT
    jr nz, .noShield
    ldh a, [hBossDie]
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
    ldh a, [hBossY]
    add 16
    add b
    ld [hl+], a
    ld a, [de]
    ld b, a
    ldh a, [hBossX]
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
    rst PlaySfx
    ldh a, [hBossT]
    cp BT_MINI
    jp nc, MiniFinish
    call BossBit
    or [hl]
    ld [hl], a
    ldh a, [hBossT]
    call GiveTool               ; alcuni castelli danno uno strumento
    ld a, 20
    call XPTimesL
    ldh a, [hBossTh]
    cp TERR_SWAMP
    jr nz, .noSplit             ; il rospo si divide in due melme
    ld a, MT_SLIME
    call SummonMon
    ld a, MT_SLIME
    call SummonMon
.noSplit
    xor a
    ldh [hBossT], a
    call DrawBossBar            ; via i cuori
    ld hl, wShadowOAM + BOSS_OAM * 4
    call DrawBoss.hide
    call SelectMusic
    call NavObjective
    call SaveGame
    call RegionItem
    ldh [hItem], a
    call ShowItemSprite
    call DrawHUD
    ld hl, strBossDown
    jp ShowToast

; Sprite dell'oggetto della stanza (slot 2)
ShowItemSprite:
    ldh a, [hItem]
    and a
    ret z
    cp ITEM_STAR
    ld b, T_STAR
    jr z, .tile
    ldh a, [hKeys]              ; l'oggetto per il prossimo terreno
    ld hl, wTerrOrd
    rst AddAToHL
    ld a, [hl]
    add T_ITEM
    ld b, a
.tile
    ld hl, wShadowOAM + 8
    ld a, [wItemTY]
    add a
    add a
    add a
    add 16
    ld [hl+], a
    ld a, [wItemTX]
    add a
    add a
    add a
    add 8 + 4
    ld [hl+], a
    ld a, b
    ld [hl+], a
    ld [hl], 0
    ret

; Salute del boss: 10 cuori (sprite) sopra il muro in alto della stanza,
; nelle righe 0..5 dello schermo (la testa dell'omino nella riga 1 comincia
; alla 6: niente 11 sprite sulla stessa riga). Senza boss, nascosti.
DEF BHEART_OAM EQU 25           ; 25..34
    ASSERT BHEART_OAM >= FX_OAM + FX_N && BHEART_OAM + 10 <= HEAD_OAM
DEF T_BHEART   EQU 119          ; pieno; 120 vuoto
DrawBossBar:
    ld hl, wShadowOAM + BHEART_OAM * 4
    ld b, 10
    ldh a, [hBossT]
    and a
    jr nz, .bar
.hide
    ld [hl+], a
    inc hl
    inc hl
    inc hl
    dec b
    jr nz, .hide
    ret
.bar
    ld a, [wBossStep]
    ld c, a                     ; passo
    ld d, 0                     ; soglia
    ld e, 8 + (160 - 10 * 8) / 2  ; x
.seg
    ld a, 16 - 2                ; y: il cuore e' nelle righe 2..7 della tile
    ld [hl+], a
    ld a, e
    ld [hl+], a
    add 8
    ld e, a
    ldh a, [hBossHP]
    cp d
    ld a, T_BHEART
    jr z, .empty
    jr nc, .put
.empty
    inc a
.put
    ld [hl+], a
    xor a
    ld [hl+], a
    ld a, d
    add c
    ld d, a
    dec b
    jr nz, .seg
    ret


SECTION "Boss vars", WRAM0
wBossTimer: ds 1
wBossTurn:  ds 1
wBossFace:  ds 1
wBossHit::  ds 1
wBosses::   ds 2                ; boss sconfitti: bit k (salvato)
wBossK:     ds 1                ; castello del boss
wBossAb1:   ds 1
wBossP1:    ds 1
wBossAb2:   ds 1
wBossP2:    ds 1
wBossTimer2: ds 1
wProjTile:: ds 1                ; tile dei proiettili (ossa o del boss)
wDarkRoom:: ds 1                ; stanza sempre buia
wBossDmg:   ds 1                ; mezzi cuori tolti al contatto
wBossStep:  ds 1                ; mezzi cuori per cuore della barra
wBossMask:  ds 1                ; si muove nei frame con (hFrame & mask) = 0
wBossDash:  ds 1                ; frame di scatto rimasti
wBossArm:   ds 1                ; armatura
wBossMass:  ds 1                ; tile di spinta inflitte (prima della stazza)

; =============================================================================
; Mini boss
; =============================================================================
SECTION "Mini boss code", ROMX, BANK[1]

; PrepareBoss in una stanza senza boss: un guardiano nella radura?
PrepareMini:
    call IsMiniRoom
    ret nz
    call IsMiniBeaten
    ret nz
    ; un posto 3x3 libero lontano dal giocatore
    ld a, 40
    ldh [hMtmp], a
.try
    ld b, MAZE_TW - 4
    rst RstRandMod
    add 2
    ld [wMiniTX], a
    ld b, MAZE_TH - 4
    rst RstRandMod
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
    ldh a, [hPX]
    call DiffAbs
    cp 48
    jr nc, .found
    ld a, [wMiniTY]
    add a
    add a
    add a
    ld b, a
    ldh a, [hPY]
    call DiffAbs
    cp 48
    jr nc, .found
.next
    ld hl, hMtmp
    dec [hl]
    jr nz, .try
    ret
.found
    ; il tipo: quello che comparirebbe li' (dipende dal bioma)
    ld a, [wMiniTX]
    add a
    add a
    add a
    ldh [hCX], a
    ld a, [wMiniTY]
    add a
    add a
    add a
    ldh [hCY], a
    call PickType
    add BT_MINI
    ldh [hBossT], a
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

; InitBoss per un mini boss: statistiche dalla riga del suo tipo in wMS
InitMini:
    ldh a, [hBossT]
    sub BT_MINI
    call MonStatPtr
    ; salute: 4x quella del mostro, al massimo MINI_HP_MAX
    ld a, [hl+]                 ; MS_HP
    cp MINI_HP_MAX / 4 + 1
    ld b, a
    ld a, MINI_HP_MAX
    jr nc, .hp
    ld a, b
    add a
    add a
.hp
    ldh [hBossHP], a
    ld a, [hl+]                 ; MS_ARM
    inc a
    ld [wBossArm], a
    ld a, [hl+]                 ; MS_DMG
    inc a
    ld [wBossDmg], a
    ld [wProjDmg], a
    inc hl
    inc hl
    ld a, [hl]                  ; MS_MASS
    add 2
    ld [wBossMass], a
    ; passo della barra: salute / 10 arrotondato in su
    ldh a, [hBossHP]
    add 9
    jr nc, .st
    ld a, $FF
.st
    ld b, 10
    call DivB
    ld [wBossStep], a
    ldh a, [hBossT]
    sub BT_MINI
    add a
    inc a
    ld hl, MiniTab
    rst AddAToHL
    ld a, [hl]
    and a
    jr z, .mask
    ldh a, [hLevel]             ; dal livello 6 a piedi va al doppio
    cp 6
    ld a, 1
    jr c, .mask
    xor a
.mask
    ld [wBossMask], a
    ; in alto a sinistra del 3x3, centrato: e' la "casa"
    ld a, [wMiniTX]
    dec a
    add a
    add a
    add a
    add 4
    ldh [hBossX], a
    ld [wMiniHX], a
    ld a, [wMiniTY]
    dec a
    add a
    add a
    add a
    add 4
    ldh [hBossY], a
    ld [wMiniHY], a
    ld a, 90
    ld [wBossTimer], a
    ret

; pausa fra due attacchi per tipo (meno 4 per livello)
MiniPeriod:
    db 90, 110, 120, 70

; Il guardiano: a casa, in lotta o in volo
MiniThink:
    ld a, [wMiniSt]
    cp MI_JUMP
    jp z, MiniJump
    and a
    jr nz, .fight
    ; a casa: aspetta che il giocatore esca allo scoperto
    call PlayerOpen
    ret nz
    ld a, MI_FIGHT
    ld [wMiniSt], a
    xor a
    ld [wMiniLost], a
    ld [wMiniStuck], a
    ld a, 30
    ld [wBossTimer], a
    ret
.fight
    call PlayerOpen
    ld hl, wMiniLost
    jr nz, .lost
    ld [hl], 0
    jr .seen
.lost
    inc [hl]
    ld a, [hl]
    cp MINI_LOST
    jr nc, .goHome
.seen
    ; attacco
    ld hl, wBossTimer
    dec [hl]
    jr nz, .move
    ldh a, [hBossT]
    sub BT_MINI
    ld e, a
    ld hl, MiniPeriod
    rst AddAToHL
    ldh a, [hLevel]
    add a
    add a
    ld b, a
    ld a, [hl]
    sub b
    ld [wBossTimer], a
    ld a, e
    and a
    jr z, .dash                 ; MT_DEVIL
    dec a
    jr z, .dash                 ; MT_BAT: picchiata
    dec a
    jr z, .leap                 ; MT_SLIME
    call BossShoot              ; MT_SKEL
    jr .move
.dash
    ld a, 20
    ld [wBossDash], a
    jr .move
.leap
    ; salto addosso al giocatore
    ldh a, [hPX]
    add 16 - 4
    ld c, BOSS_MAXX
    call ClampPix
    ld b, a
    ldh a, [hPY]
    add 16 - 4
    push bc
    ld c, BOSS_MAXY
    call ClampPix
    pop bc
    ld c, a
    ld a, MI_FIGHT
    jp StartJump
.move
    ldh a, [hBossX]
    ld b, a
    ldh a, [hBossY]
    ld c, a
    push bc
    call BossMoveStep
    pop bc
    ldh a, [hBossT]
    cp BT_MINI + MT_BAT
    ret z                       ; vola: non s'incastra
    ldh a, [hBossX]
    cp b
    jr nz, .moved
    ldh a, [hBossY]
    cp c
    jr nz, .moved
    call BossDelta
    ld a, d
    cp 16
    jr nc, .stuck
    ld a, e
    cp 16
    ret c                       ; fermo perche' e' gia' addosso
.stuck
    ld hl, wMiniStuck
    inc [hl]
    ld a, [hl]
    cp MINI_STUCK
    ret c
.goHome
    ld a, [wMiniHX]
    ld b, a
    ld a, [wMiniHY]
    ld c, a
    ld a, MI_HOME
    jp StartJump
.moved
    xor a
    ld [wMiniStuck], a
    ret

; b, c = dove atterrare, a = stato all'arrivo: salto (sopra i muri)
StartJump:
    ld [wJumpNext], a
    ld a, b
    ld [wJumpTX], a
    ld a, c
    ld [wJumpTY], a
    ld a, JUMP_T
    ld [wJumpT], a
    ld a, MI_JUMP
    ld [wMiniSt], a
    xor a
    ld [wBossDash], a
    ld [wMiniLost], a
    ld [wMiniStuck], a
    ld a, SFX_ROAR_SMALL
    jp PlaySfx

; Un frame di salto: ogni asse copre la distanza che resta in parti uguali
MiniJump:
    ld a, [wJumpT]
    and a
    jr nz, .fly
    ld a, [wJumpNext]
    ld [wMiniSt], a
    ld a, 20                    ; un attimo fermo dopo l'atterraggio
    ld [wBossTimer], a
    ret
.fly
    ld c, a
    ld a, [wJumpTX]
    ld b, a
    ldh a, [hBossX]
    call .axis
    ldh [hBossX], a
    ld a, [wJumpTY]
    ld b, a
    ldh a, [hBossY]
    call .axis
    ldh [hBossY], a
    ld hl, wJumpT
    dec [hl]
    ret
; a = posizione, b = arrivo, c = frame rimasti -> a. Preserva c.
.axis
    push af
    call DiffAbs
    add c
    dec a
    push bc
    ld b, c
    call DivB                   ; passo = distanza / frame, per eccesso
    pop bc
    ld e, a
    pop af
    push bc
    ld c, e
    call Approach
    pop bc
    ret

; -> a = altezza del salto (parabola, 16 px a meta')
JumpZ:
    ld a, [wJumpT]
    ld b, a
    ld a, JUMP_T
    sub b
    call Mul8                   ; hl = t * (T - t)
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    srl h
    rr l
    ld a, l
    ret

; z se il giocatore e' allo scoperto: vicino alla casa del guardiano, su una
; tile con le 3x3 attorno libere (dove il guardiano lo puo' raggiungere)
PlayerOpen:
    ld a, [wMiniHX]
    ld b, a
    ldh a, [hPX]
    call DiffAbs
    cp 64
    jr nc, .no
    ld a, [wMiniHY]
    ld b, a
    ldh a, [hPY]
    call DiffAbs
    cp 64
    jr nc, .no
    call PlayerTile
    ld a, b
    ld [wMiniTX], a
    ld a, c
    ld [wMiniTY], a
    jp Fits3
.no
    or 1
    ret

; Proiettile verso il giocatore, nella direzione principale
BossShoot:
    call BossDelta              ; d = |dx|, e = |dy|
    ld a, d
    cp e
    jr c, .vert
    ld e, 0
    ldh a, [hMsx]
    and a
    ld d, PROJ_SPD
    jr z, .go
    ld d, -PROJ_SPD
    jr .go
.vert
    ld d, 0
    ldh a, [hMsy]
    and a
    ld e, PROJ_SPD
    jr z, .go
    ld e, -PROJ_SPD
.go
    ldh a, [hBossX]
    add 4
    ld b, a
    ldh a, [hBossY]
    add 4
    ld c, a
    jp SpawnProj

; Un passo verso il giocatore, solo dove il corpo (16x16) ci sta
MiniWalk:
    ldh a, [hPX]
    add 16 - 4
    ld c, BOSS_MAXX
    call ClampPix
    ld b, a
    ldh a, [hBossX]
    ld c, 1
    call Approach
    ld b, a
    ldh a, [hBossY]
    ld c, a
    push bc
    call BodyFits
    pop bc
    jr nz, .noX
    ld a, b
    ldh [hBossX], a
.noX
    ldh a, [hPY]
    add 16 - 4
    ld c, BOSS_MAXY
    call ClampPix
    ld b, a
    ldh a, [hBossY]
    ld c, 1
    call Approach
    ld c, a
    ldh a, [hBossX]
    ld b, a
    push bc
    call BodyFits
    pop bc
    ret nz
    ld a, c
    ldh [hBossY], a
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

; Mini boss sconfitto: pozione, esperienza, bit in SRAM, la melma si divide
MiniFinish:
    ld a, SFX_BOSSDOWN
    rst PlaySfx
    ld a, 8
    call XPTimesL
    ldh a, [hBossT]
    cp BT_MINI + MT_SLIME
    jr nz, .noSplit
    ld a, MT_SLIME
    call SummonMon
    ldh a, [hBossX]
    add 8
    ldh [hBossX], a
    ld a, MT_SLIME
    call SummonMon
.noSplit
    xor a
    ldh [hBossT], a
    call DrawBossBar            ; via i cuori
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
    ldh a, [hPotions]
    cp MAX_POTIONS
    jr nc, .full
    inc a
    ldh [hPotions], a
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
    jp ChestBit                 ; (le stanze dei guardiani non hanno speciali)

; z se nella stanza (gia' generata, dopo PlaceChest) ci puo' essere un
; guardiano: una radura, livello >= MINI_MIN_LEVEL, nessuno speciale dal seme
; e il tiro del seme. Lascia il PRNG dopo il tiro (PrepareMini continua).
IsMiniRoom::
    ld a, [wRoomSp]
    and a
    jr nz, .no
    ld a, [wHasClear]
    and a
    jr z, .no
    ldh a, [hLevel]
    cp MINI_MIN_LEVEL
    jr c, .no
    ldh a, [hGX]
    ld c, a
    ldh a, [hGY]
    ld d, a
    ld b, TAG_MINI
    call SeedRng
    rst RstRand
    cp MINI_P
    jr nc, .no
    xor a
    ret
.no
    or 1
    ret


SECTION "Mini boss vars", WRAM0
wMiniTX:    ds 1
wMiniTY:    ds 1
wMiniHX:    ds 1                ; casa: centro della piazzetta
wMiniHY:    ds 1
wMiniSt:    ds 1                ; MI_*
wMiniLost:  ds 1
wMiniStuck: ds 1
wJumpT:     ds 1
wJumpTX:    ds 1
wJumpTY:    ds 1
wJumpNext:  ds 1
wMiniL:     ds 1
wMiniR:     ds 1
