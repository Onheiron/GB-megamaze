; =============================================================================
; magic.asm - tomi e incantesimi
; =============================================================================
;
; Gli incantesimi si imparano leggendo i tomi: rarissimi, uno ogni ~85
; stanze (dal seme, fuori dai castelli), per terra vicino al centro della
; stanza; ci si passa sopra. Il tomo contiene un incantesimo scelto fra
; quelli del livello della stanza o piu' facili, e c'e' solo finche' non lo
; si conosce. Nello zaino gli incantesimi si scelgono come le armi (righe
; NUM_WEAPONS.. di WeaponTab) e A li lancia; costano stamina.
;
;   palla di fuoco  proiettile lento; piu' strada fa, piu' danni (da vicino
;                   quasi nulla); ignora l'armatura
;   scheggia di gh. velocissima; rallenta il bersaglio per 3 secondi
;   passo d'ombra   un cursore: ci si teletrasporta su una tile libera entro
;                   3 passi (non su terreni che non si attraversano). Non
;                   nei castelli e nelle stanze accanto (si salterebbero i
;                   varchi dei terreni)
;   fulmine         colpisce il nemico piu' vicino (entro ~3 tile), poi
;                   salta a uno entro 2 tile da lui con meta' forza, e
;                   ancora una volta
;   sfera di luce   veloce, rimbalza sui muri e segue le curve; colpisce
;                   ogni nemico una volta, dura un po'
;   lupo            un lupo per 8 secondi: corre dal nemico piu' vicino e
;                   lo morde
;   rovi sanguisuga tutti i nemici entro 3 tile prendono danno, e meta' del
;                   danno torna all'omino come cuori
;
; Fulmine, rovi e lupo non passano dal riquadro del colpo: segnano il danno
; nel mostro (hCZap), che lo prende al suo prossimo aggiornamento
; (MonSwordCheck); per il boss c'e' wBossZap (BossSword).
; =============================================================================

DEF SP_FIRE   EQU 0
DEF SP_ICE    EQU 1
DEF SP_SHADOW EQU 2
DEF SP_ZAP    EQU 3
DEF SP_LIGHT  EQU 4
DEF SP_WOLF   EQU 5
DEF SP_LEECH  EQU 6
DEF NUM_SPELLS EQU 7

; tipi di proiettile (wArrKind)
DEF PK_ARROW EQU 0
DEF PK_FIRE  EQU 1
DEF PK_ICE   EQU 2
DEF PK_LIGHT EQU 3

DEF T_FIREBALL EQU 68           ; 3 misure
DEF T_SHARD    EQU 71           ; orizzontale, verticale
DEF T_LIGHTB   EQU 73           ; 2 fotogrammi
DEF T_SPARK    EQU 75           ; 2 fotogrammi
DEF T_THORNS   EQU 77
DEF T_WOLF     EQU 78           ; 2 fotogrammi
DEF T_TOME     EQU 80

DEF TOME_P     EQU 3            ; su 256: stanze con un tomo
DEF TAG_TOME   EQU $5C
DEF TOME_OAM   EQU 19
DEF WOLF_OAM   EQU 20
DEF CURSOR_OAM EQU 21
DEF FX_OAM     EQU 22
DEF FX_N       EQU 3            ; (25..34: i cuori del boss)
DEF FX_TIME    EQU 24
DEF SLOW_TIME  EQU 180
DEF WOLF_TIME  EQU 120          ; in quarti di... gruppi di 4 frame: 8 s
DEF WOLF_CD    EQU 40
DEF SHADOW_R   EQU 3

SECTION "Magic vars", WRAMX
wArrKind::  ds 1
wDmgOvr::   ds 1                ; danno del proiettile magico (0: quello normale)
wBossZap::  ds 1
wTomeOn:    ds 1
wTomeX:     ds 1                ; pixel
wTomeY:     ds 1
wTomeSp:    ds 1
wWolfT:     ds 1                ; gruppi di 4 frame che restano (0: niente lupo)
wWolfX:     ds 1
wWolfY:     ds 1
wWolfCD:    ds 1
wWolfF:     ds 1                ; attributi dello sprite (specchiato)
wWolfMv:    ds 1
wFx:        ds FX_N * 4         ; timer, x, y, tile
wZapMask:   ds 1
wZapDmg:    ds 1
wHeal:      ds 1
wShX:      ds 1
wShY:      ds 1
wOrgX:      ds 1
wOrgY:      ds 1
wMgTmp:     ds 1
wNearS:     ds 1
wNearD:     ds 1
wMonX:      ds 1
wMonY:      ds 1

SECTION "Magic", ROMX, BANK[1]

SpellNames::
    dw strFireball, strIceShard, strShadowWalk, strZap, strLightBall
    dw strWolf, strLeech

; a = incantesimo -> hl = nome
SpellName::
    add a
    ld hl, SpellNames
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ret

; Lancio (AttackStart, arma = incantesimo): nz se e' partito. La stamina
; si paga solo se parte.
CastSpell::
    ld a, [wAfl + AF_MUTE]       ; silenzio (creatures.asm)
    and a
    jr nz, .mute
    ld a, [wWCost]
    ld b, a
    ld a, [wStamina]
    cp b
    jr c, .no
    ld a, [wWeapon]
    sub NUM_WEAPONS
    add a
    ld hl, .tab
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    call .jump
    ret z
    ld a, [wWCost]
    ld b, a
    ld a, [wStamina]
    sub b
    ld [wStamina], a
    call DrawStaHUD
    or 1
    ret
.mute
    ld a, SFX_BLIP
    rst PlaySfx
.no
    xor a
    ret
.jump
    jp hl
.tab
    dw CastFire, CastIce, CastShadow, CastZap, CastLight, CastWolf, CastLeech

CastFire:
    ld a, PK_FIRE
    jr CastProj
CastIce:
    ld a, PK_ICE
    jr CastProj
CastLight:
    ld a, PK_LIGHT
CastProj:
    call StartProj
    ret z
    ld a, SFX_MAGIC
    rst PlaySfx
    or 1
    ret

; --- fulmine -----------------------------------------------------------------
CastZap:
    xor a
    ld [wZapMask], a
    ld a, [wAtk]
    add 2
    ld [wZapDmg], a
    ld a, SFX_ZAP
    rst PlaySfx
    ; il boss, se e' vicino, prende il primo colpo
    ld d, 28
    call BossNear
    jr nc, .mon
    ld a, [wZapDmg]
    ld [wBossZap], a
.mon
    ldh a, [hPX]
    ld b, a
    ldh a, [hPY]
    ld c, a
    ld d, 28
    ld a, 3
    ld [wMgTmp], a
.chain
    call NearestMon
    cp $FF
    jr z, .done
    ; segnato: danno, scintilla, e da li' il prossimo salto
    push af
    call MonField               ; hl = slot
    ld a, [wZapDmg]
    call AddZap
    pop af
    ld b, a
    ld a, 1
    inc b
.bit
    dec b
    jr z, .bset
    add a
    jr .bit
.bset
    ld hl, wZapMask
    or [hl]
    ld [hl], a
    ld a, [wMonX]
    ld b, a
    ld a, [wMonY]
    ld c, a
    ld a, T_SPARK
    call FxAdd
    ld a, [wMonX]
    ld b, a
    ld a, [wMonY]
    ld c, a
    ld a, [wZapDmg]
    srl a
    jr nz, .d
    inc a
.d
    ld [wZapDmg], a
    ld d, 16
    ld hl, wMgTmp
    dec [hl]
    jr nz, .chain
.done
    or 1
    ret

; --- rovi sanguisuga ---------------------------------------------------------
CastLeech:
    xor a
    ld [wHeal], a
    ld a, SFX_ZAP
    rst PlaySfx
    ld d, 28
    call BossNear
    jr nc, .mon
    ld a, [wAtk]
    ld [wBossZap], a
    call .heal
.mon
    ld c, 0
.l
    push bc
    ld a, c
    call MonField
    ld a, [hl]                  ; stato
    cp MS_ALIVE
    jr nz, .next
    ld a, [wMonX]
    ld b, a
    ldh a, [hPX]
    call Dist
    cp 25
    jr nc, .next
    ld a, [wMonY]
    ld b, a
    ldh a, [hPY]
    call Dist
    cp 25
    jr nc, .next
    ld a, [wAtk]
    call AddZap
    call .heal
    ld a, [wMonX]
    ld b, a
    ld a, [wMonY]
    ld c, a
    ld a, T_THORNS
    call FxAdd
.next
    pop bc
    inc c
    ld a, c
    cp MON_N
    jr nz, .l
    ; meta' del danno torna come mezzi cuori
    ld a, [wHeal]
    inc a
    srl a
    ld b, a
    ldh a, [hHearts]
    add b
    ld b, a
    ldh a, [hMaxHP]
    cp b
    jr c, .cap
    ld a, b
.cap
    ldh [hHearts], a
    call DrawHUD
    or 1
    ret
.heal
    ld a, [wAtk]
    ld b, a
    ld a, [wHeal]
    add b
    ld [wHeal], a
    ret

; --- lupo --------------------------------------------------------------------
CastWolf:
    ld a, WOLF_TIME
    ld [wWolfT], a
    ldh a, [hPX]
    ld [wWolfX], a
    ldh a, [hPY]
    ld [wWolfY], a
    xor a
    ld [wWolfCD], a
    ld a, SFX_WOLF
    rst PlaySfx
    or 1
    ret

; --- passo d'ombra -----------------------------------------------------------
CastShadow:
    call ShadowAllowed
    jr z, .ok
    ld hl, strNotHere
    call ShowToast
    xor a
    ret
.ok
    ldh a, [hPY]                ; l'omino resta visibile (niente lampeggio)
    add 16
    ld [wShadowOAM], a
    call PlayerTile
    ld a, b
    ld [wOrgX], a
    ld [wShX], a
    ld a, c
    ld [wOrgY], a
    ld [wShY], a
.loop
    call WaitVBlank
    call FlushHUD
    call FlushVQ
    ld hl, hFrame
    inc [hl]
    call .draw
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_B, a
    jr nz, .cancel
    bit PADB_A, a
    jr nz, .go
    ld bc, 0
    bit PADB_RIGHT, a
    jr z, .nr
    inc b
.nr
    bit PADB_LEFT, a
    jr z, .nl
    dec b
.nl
    bit PADB_DOWN, a
    jr z, .nd
    inc c
.nd
    bit PADB_UP, a
    jr z, .nu
    dec c
.nu
    ld a, b
    or c
    jr z, .loop
    ld a, [wShX]
    add b
    cp MAZE_TW
    jr nc, .loop
    ld d, a
    ld a, [wShY]
    add c
    cp MAZE_TH
    jr nc, .loop
    ld e, a
    ; al massimo SHADOW_R passi dall'omino
    ld a, [wOrgX]
    ld b, d
    call Dist
    ld c, a
    ld a, [wOrgY]
    ld b, e
    call Dist
    add c
    cp SHADOW_R + 1
    jr nc, .loop
    ld a, d
    ld [wShX], a
    ld a, e
    ld [wShY], a
    ld a, SFX_BLIP
    rst PlaySfx
    jr .loop
.cancel
    xor a
    ld [wShadowOAM + CURSOR_OAM * 4], a
    ret                         ; (z: niente stamina)
.go
    call .valid
    jr nz, .loop
    ld a, [wShX]
    ld b, a
    ld a, [wOrgX]
    cp b
    jr nz, .jump
    ld a, [wShY]
    ld b, a
    ld a, [wOrgY]
    cp b
    jp z, .loop                 ; e' dove si e' gia'
.jump
    xor a
    ld [wShadowOAM + CURSOR_OAM * 4], a
    ldh [hSteps], a
    ldh [hSlideB], a
    ldh [hSlideC], a
    ld [wKnockN], a
    ld [wKnockMv], a
    ld a, [wShX]
    add a
    add a
    add a
    ldh [hPX], a
    ld a, [wShY]
    add a
    add a
    add a
    ldh [hPY], a
    ld a, SFX_TELEPORT
    rst PlaySfx
    call ApplyPhaseNowLCD
    call Landed
    or 1
    ret
; cursore (lampeggia se la tile non va bene)
.draw
    ld hl, wShadowOAM + CURSOR_OAM * 4
    call .valid
    jr z, .show
    ldh a, [hFrame]
    and 8
    jr z, .show
    ld [hl], 0
    ret
.show
    ld a, [wShY]
    add a
    add a
    add a
    add 16
    ld [hl+], a
    ld a, [wShX]
    add a
    add a
    add a
    add 8 + 4
    ld [hl+], a
    ld a, T_CURSOR
    ld [hl+], a
    ld [hl], 0
    ret
; z se sulla tile del cursore si puo' stare. Preserva hl.
.valid
    push hl
    ld a, [wShX]
    ld b, a
    ld a, [wShY]
    ld c, a
    rst RstBufAddr
    ld a, [hl]
    pop hl
    rst TileClass
    cp TC_WALL
    jr c, .yes
    cp TC_WATER
    jr c, .nope
    sub TC_WATER
    cp TERR_ICE
    jr z, .yes
    call HasTerr
    jr z, .nope
.yes
    xor a
    ret
.nope
    or 1
    ret

; z se il passo d'ombra si puo' usare qui: fuori dai castelli e dalle
; stanze che li toccano
ShadowAllowed:
    ldh a, [hCurCastle]
    inc a
    ret nz
    ldh a, [hGX]
    ld b, a
    ldh a, [hGY]
    ld c, a
    dec b
    call .at
    ret nz
    inc b
    inc b
    call .at
    ret nz
    dec b
    dec c
    call .at
    ret nz
    inc c
    inc c
.at
    ld a, b
    cp WORLD_W
    jr nc, .out
    ld a, c
    cp WORLD_H
    jr nc, .out
    push bc
    call CastleAt
    pop bc
    inc a                       ; $FF (nessun castello) -> z
    ret
.out
    xor a
    ret

; --- aiuti -------------------------------------------------------------------
; a, b -> a = |a - b|
Dist:
    sub b
    ret nc
    cpl
    inc a
    ret

; a = slot -> hl = slot in wMon, wMonX / wMonY = sua posizione
MonField:
    ld b, a
    add a
    add a
    add b                       ; 5
    add a
    add a                       ; 20
    ASSERT MON_SIZE == 20
    ld hl, wMon
    rst AddAToHL
    push hl
    ld a, hCX - hCur
    rst AddAToHL
    ld a, [hl+]
    ld [wMonX], a
    ld a, [hl]
    ld [wMonY], a
    pop hl
    ret

; hl = slot, a = danno magico da aggiungere (hCZap)
AddZap:
    ld b, a
    ld a, hCZap - hCur
    rst AddAToHL
    ld a, [hl]
    add b
    jr nc, .ok
    ld a, $FF
.ok
    ld [hl], a
    ret

; b, c = punto, d = distanza massima (per asse) -> a = slot del mostro vivo
; piu' vicino non ancora in wZapMask, $FF se nessuno; wMonX / wMonY = la
; sua posizione. Usa tutto.
NearestMon:
    ld a, $FF
    ld [wNearS], a
    ld a, d
    inc a
    ld [wNearD], a
    ld e, 0
.l
    push bc
    push de
    ld a, e
    call MonField
    ld a, [hl]
    cp MS_ALIVE
    jr nz, .next
    ; nella maschera?
    ld a, e
    inc a
    ld b, a
    ld a, $80
.m
    rlca
    dec b
    jr nz, .m
    ld hl, wZapMask
    and [hl]
    jr nz, .next
    pop de
    pop bc
    push bc
    push de
    ld a, [wMonX]
    call Dist                   ; |mx - b|
    ld d, a
    ld a, [wMonY]
    ld b, c
    call Dist
    cp d
    jr c, .m2
    ld d, a                     ; d = max(|dx|, |dy|)
.m2
    ld a, [wNearD]
    ld b, a
    ld a, d
    cp b
    jr nc, .next
    ld [wNearD], a
    pop de
    ld a, e
    ld [wNearS], a
    push de
.next
    pop de
    pop bc
    inc e
    ld a, e
    cp MON_N
    jr nz, .l
    ld a, [wNearS]
    cp $FF
    ret z
    push af
    call MonField               ; wMonX / wMonY di quello scelto
    pop af
    ret

; d = distanza -> carry se c'e' un boss attivo con il centro entro d
; dall'omino (per asse)
BossNear:
    ldh a, [hBossT]
    and a
    ret z
    ldh a, [hBossDie]
    and a
    ret nz
    ldh a, [hBossHide]
    and a
    ret nz
    ldh a, [hBossX]
    add 4
    ld b, a
    ldh a, [hPX]
    call Dist
    cp d
    ret nc
    ldh a, [hBossY]
    add 4
    ld b, a
    ldh a, [hPY]
    call Dist
    cp d
    ret

; b, c = posizione, a = tile: un effetto per un attimo
FxAdd:
    ld e, a
    ld hl, wFx
    ld d, FX_N
.l
    ld a, [hl]
    and a
    jr z, .free
    inc hl
    inc hl
    inc hl
    inc hl
    dec d
    jr nz, .l
    ret
.free
    ld a, FX_TIME
    ld [hl+], a
    ld a, b
    ld [hl+], a
    ld a, c
    ld [hl+], a
    ld [hl], e
    ret

; Ogni frame: lupo, effetti, tomo
MagicTick::
    call WolfTick
    call TomeTick
    ; effetti
    ld hl, wFx
    ld de, wShadowOAM + FX_OAM * 4
    ld b, FX_N
.l
    ld a, [hl]
    and a
    jr z, .off
    dec a
    ld [hl+], a
    jr z, .off2
    ld a, [hl+]
    ld c, a
    ld a, [hl+]
    add 16
    ld [de], a
    inc e
    ld a, c
    add 8 + 4
    ld [de], a
    inc e
    ld a, [hl+]
    cp T_SPARK
    jr nz, .t
    ldh a, [hFrame]
    rrca
    rrca
    and 1
    add T_SPARK
.t
    ld [de], a
    inc e
    xor a
    ld [de], a
    inc e
    jr .next
.off
    inc hl
.off2
    inc hl
    inc hl
    inc hl
    xor a
    ld [de], a
    ld a, e
    add 4
    ld e, a
.next
    dec b
    jr nz, .l
    ret

; --- il lupo -----------------------------------------------------------------
WolfTick:
    ld a, [wWolfT]
    and a
    ret z
    ldh a, [hFrame]
    and 3
    jr nz, .live
    ld hl, wWolfT
    dec [hl]
    jr nz, .live
    xor a
    ld [wShadowOAM + WOLF_OAM * 4], a
    ret
.live
    ld hl, wWolfCD
    ld a, [hl]
    and a
    jr z, .cd
    dec [hl]
.cd
    xor a
    ld [wZapMask], a
    ld [wWolfMv], a
    ld a, [wWolfX]
    ld b, a
    ld a, [wWolfY]
    ld c, a
    ld d, 250
    call NearestMon
    ld [wMgTmp], a
    cp $FF
    jr nz, .hunt
    ; niente nemici: resta vicino all'omino
    ldh a, [hPX]
    ld d, a
    ldh a, [hPY]
    ld e, a
    ld a, [wWolfX]
    ld b, d
    call Dist
    cp 12
    jr nc, .go
    ld a, [wWolfY]
    ld b, e
    call Dist
    cp 12
    jr nc, .go
    jp .boss
.hunt
    ld a, [wMonX]
    ld d, a
    ld a, [wMonY]
    ld e, a
    ; vicino: morso
    ld a, [wWolfX]
    ld b, d
    call Dist
    cp 8
    jr nc, .go
    ld a, [wWolfY]
    ld b, e
    call Dist
    cp 8
    jr nc, .go
    ld a, [wWolfCD]
    and a
    jr nz, .boss
    ld a, WOLF_CD
    ld [wWolfCD], a
    ld a, [wMgTmp]
    call MonField
    ld a, [wAtk]
    call AddZap
    jr .boss
.go
    ; un pixel verso (d, e): prima in orizzontale, poi in verticale
    ld a, [wWolfX]
    cp d
    jr z, .vy
    ld b, 1
    ld c, 0
    jr c, .r
    ld b, $FF
    ld c, OAMF_XFLIP
.r
    ld a, c
    ld [wWolfF], a
    ld a, [wWolfX]
    add b
    ld b, a
    ld a, [wWolfY]
    ld c, a
    call WolfFree
    jr nz, .vy
    ld a, b
    ld [wWolfX], a
    ld a, 1
    ld [wWolfMv], a
.vy
    ld a, [wWolfY]
    cp e
    jr z, .boss
    ld b, 1
    jr c, .dn
    ld b, $FF
.dn
    add b
    ld c, a
    ld a, [wWolfX]
    ld b, a
    call WolfFree
    jr nz, .boss
    ld a, c
    ld [wWolfY], a
    ld a, 1
    ld [wWolfMv], a
.boss
    ; il boss vicino al lupo
    ld a, [wWolfCD]
    and a
    jr nz, .draw
    ldh a, [hBossT]
    and a
    jr z, .draw
    ldh a, [hBossDie]
    ld b, a
    ldh a, [hBossHide]
    or b
    jr nz, .draw
    ldh a, [hBossX]
    add 4
    ld b, a
    ld a, [wWolfX]
    call Dist
    cp 12
    jr nc, .draw
    ldh a, [hBossY]
    add 4
    ld b, a
    ld a, [wWolfY]
    call Dist
    cp 12
    jr nc, .draw
    ld a, WOLF_CD
    ld [wWolfCD], a
    ld a, [wAtk]
    ld [wBossZap], a
.draw
    ld hl, wShadowOAM + WOLF_OAM * 4
    ld a, [wWolfT]
    cp 20
    jr nc, .vis
    ldh a, [hFrame]
    and 4
    jr z, .vis
    ld [hl], 0                  ; sta per sparire: lampeggia
    ret
.vis
    ld a, [wWolfY]
    add 16
    ld [hl+], a
    ld a, [wWolfX]
    add 8 + 4
    ld [hl+], a
    ld a, [wWolfMv]
    and a
    jr z, .still
    ldh a, [hFrame]
    rrca
    rrca
    rrca
    and 1
.still
    add T_WOLF
    ld [hl+], a
    ld a, [wWolfF]
    ld [hl], a
    ret

; b, c = posizione (pixel) -> z se il lupo ci sta (la tile del suo centro e'
; pavimento). Preserva bc, de.
WolfFree:
    push bc
    push de
    ld a, b
    add 4
    rrca
    rrca
    rrca
    and 31
    ld b, a
    ld a, c
    add 4
    rrca
    rrca
    rrca
    and 31
    ld c, a
    call ClsAt
    pop de
    pop bc
    cp TC_WALL
    jr nc, .no
    xor a
    ret
.no
    or 1
    ret

; --- tomi --------------------------------------------------------------------
; Da LoadScreen, dopo l'oggetto del terreno: forse un tomo nella stanza
PlaceTome::
    xor a
    ld [wTomeOn], a
    ld [wShadowOAM + TOME_OAM * 4], a
    ldh a, [hItem]
    and a
    ret nz                      ; c'e' gia' l'oggetto del terreno
    ldh a, [hCurCastle]
    inc a
    ret nz
    ldh a, [hGX]
    ld c, a
    ldh a, [hGY]
    ld d, a
    ld b, TAG_TOME
    call SeedRng
    rst RstRand
    cp TOME_P
    ret nc
    ; un incantesimo del livello della stanza o piu' facile
    ld e, 0
    ld c, 0
.count
    call .ok
    jr c, .cn
    inc e
.cn
    inc c
    ld a, c
    cp NUM_SPELLS
    jr nz, .count
    ld a, e
    and a
    ret z
    ld b, a
    rst RstRandMod
    inc a
    ld e, a
    ld c, $FF
.find
    inc c
    call .ok
    jr c, .find
    dec e
    jr nz, .find
    ld a, c
    ld [wTomeSp], a
    add NUM_WEAPONS
    call HasWeapon
    ret nz                      ; gia' imparato
    call FindItemSpot
    ret c
    ld a, [wItemTX]
    add a
    add a
    add a
    ld [wTomeX], a
    ld a, [wItemTY]
    add a
    add a
    add a
    ld [wTomeY], a
    ld a, 1
    ld [wTomeOn], a
    ret
; c = incantesimo -> nc se si trova a questo livello
.ok
    ld a, c
    add NUM_WEAPONS
    call WeaponRow
    ld a, WT_LEVEL
    rst AddAToHL
    ldh a, [hLevel]
    cp [hl]
    ret

; Ogni frame: sprite del tomo e lettura
TomeTick:
    ld a, [wTomeOn]
    and a
    ret z
    ld hl, wShadowOAM + TOME_OAM * 4
    ld a, [wTomeY]
    add 16
    ld [hl+], a
    ld a, [wTomeX]
    add 8 + 4
    ld [hl+], a
    ld a, T_TOME
    ld [hl+], a
    ld [hl], 0
    ld a, [wTomeX]
    ld b, a
    ldh a, [hPX]
    call Dist
    cp 6
    ret nc
    ld a, [wTomeY]
    ld b, a
    ldh a, [hPY]
    call Dist
    cp 6
    ret nc
    ; letto: si impara l'incantesimo
    xor a
    ld [wTomeOn], a
    ld [wShadowOAM + TOME_OAM * 4], a
    ld a, [wTomeSp]
    ld b, a
    inc b
    ld a, $80
.sh
    rlca
    dec b
    jr nz, .sh
    ld hl, wSpells
    or [hl]
    ld [hl], a
    ld a, SFX_KEY
    rst PlaySfx
    call SaveGame
    ld hl, strLearned
    call ShowToast
    ld a, [wTomeSp]
    call SpellName
    ld a, FONT_INV
    ldh [hFontOfs], a
    rst RstPrintStr
    xor a
    ldh [hFontOfs], a
    ret

; --- proiettili magici (ArrowStep, weapons.asm) ------------------------------
; Danno del proiettile in volo -> wDmgOvr (0 per le frecce)
ProjDamage::
    ld a, [wArrKind]
    and a
    jr z, .set
    cp PK_FIRE
    jr nz, .notFire
    ; palla di fuoco: (strada fatta) / 20 + attacco / 2
    ld a, [wArrLeft]
    ld b, a
    ld a, [wWRange]
    sub b
    ld b, 20
    call DivB
    ld b, a
    ld a, [wAtk]
    srl a
    add b
    jr .min1
.notFire
    cp PK_ICE
    ld a, [wAtk]
    jr z, .min1
    dec a                       ; luce: attacco - 1
.min1
    and a
    jr nz, .set
    inc a
.set
    ld [wDmgOvr], a
    ret

; -> a = tile, e = attributi dello sprite del proiettile
ProjSprite::
    ld a, [wArrKind]
    cp PK_FIRE
    jr z, .fire
    cp PK_LIGHT
    jr z, .light
    ld b, a                     ; freccia o scheggia: per verso
    ld a, [wArrDir]
    add a
    ld hl, ArrowSpr
    rst AddAToHL
    ld a, [hl+]
    ld e, [hl]
    inc b
    dec b
    ret z                       ; freccia
    sub T_SHOT - T_SHARD        ; scheggia
    ret
.fire
    ld a, [wArrLeft]
    ld b, a
    ld a, [wWRange]
    sub b
    ld b, 48
    call DivB
    cp 3
    jr c, .f
    ld a, 2
.f
    add T_FIREBALL
    ld e, 0
    ret
.light
    ldh a, [hFrame]
    rrca
    rrca
    and 1
    add T_LIGHTB
    ld e, 0
    ret

; Sfera di luce, su una tile allineata: se davanti c'e' un muro gira
; (a destra o a sinistra, a caso, o indietro)
LightTurn::
    ld a, [wArrX]
    ld b, a
    ld a, [wArrY]
    ld c, a
    or b
    and 7
    ret nz
    srl b
    srl b
    srl b
    srl c
    srl c
    srl c
    ld a, [wArrDir]
    call DirFree
    ret z
    ; i due lati, in ordine a caso
    ld a, [wArrDir]
    xor 2                       ; (giu'/su <-> destra/sinistra)
    and 2
    ld d, a
    rst RstRand
    and 1
    xor d
    push af
    call DirFree
    jr z, .take
    pop af
    xor 1
    push af
    call DirFree
    jr z, .take
    pop af
    ld a, [wArrDir]
    xor 1                       ; indietro
    ld [wArrDir], a
    ret
.take
    pop af
    ld [wArrDir], a
    ret

; a = verso, b, c = tile -> z se la tile in quel verso e' libera.
; Preserva bc.
DirFree:
    push bc
    and a
    jr z, .d
    dec a
    jr z, .u
    dec a
    jr z, .r
    dec b
    jr .chk
.r
    inc b
    jr .chk
.u
    dec c
    jr .chk
.d
    inc c
.chk
    ld a, b
    cp MAZE_TW
    jr nc, .no
    ld a, c
    cp MAZE_TH
    jr nc, .no
    call SwordStop
    pop bc
    ret
.no
    pop bc
    or 1
    ret

; Un mostro colpito dal proiettile: la scheggia lo rallenta
ProjHitMon::
    ld a, [wArrOn]
    and a
    ret z
    ld a, [wArrKind]
    cp PK_ICE
    ret nz
    ld a, SLOW_TIME
    ldh [hCSlow], a
    ret

; Nuova stanza: niente lupo, effetti, colpi magici in sospeso
ClearMagic::
    xor a
    ld [wWolfT], a
    ld [wBossZap], a
    ld [wTomeOn], a
    ld hl, wFx
    ld bc, FX_N * 4
    call Memset
    ld hl, wShadowOAM + TOME_OAM * 4
    ld b, 3 + FX_N
.l
    ld [hl], a
    inc l
    inc l
    inc l
    inc l
    dec b
    jr nz, .l
    ret
