; =============================================================================
; weapons.asm - armi, frecce e monete
; =============================================================================
;
; Armi: la spada c'e' dall'inizio, le altre si trovano nei forzieri (dal seme
; della stanza: OpenChest). Si sceglie quale impugnare nello zaino. Ogni arma
; e' una riga di WeaponTab che si somma alle statistiche (ApplyStats):
;   danno       + all'attacco (almeno 1)
;   pen.        + alla perforazione
;   ricarica    + alla pausa fra due colpi (in frame)
;   spinta      + tile di spinta (KnockGiven)
;   forma       WS_FRONT  davanti all'omino, fino al primo muro (la spada)
;               WS_SIDES  davanti e ai lati, larga tre tile
;               WS_AROUND tutto attorno, una tile
;               WS_SHOOT  una freccia che vola fino a "portata" pixel, si
;                         ferma al primo muro o al primo nemico, e costa
;                         stamina
;   livello     livello minimo della stanza per trovarla in un forziere
; La grafica dell'arma impugnata (gfx/armi) si copia nelle tile sprite della
; spada (LoadWeaponGfx).
;
; Il colpo e' un riquadro (wSwX0..wSwY1, attivo con wBoxOn) che mostri, boss e
; proiettili controllano con InSwordBox: per le armi da mischia e' quello del
; fendente, per gli archi quello della freccia in volo.
;
; Anime: ogni mostro ucciso lascia la sua (valore = livello della stanza),
; che resta per qualche secondo; ci si passa sopra per prenderla (wSouls,
; salvate). Servono per pregare agli altari (Pray, items.asm).
; =============================================================================

DEF WP_SWORD     EQU 0
DEF WP_DAGGER    EQU 1
DEF WP_LONGSWORD EQU 2
DEF WP_MACE      EQU 3
DEF WP_AXE       EQU 4
DEF WP_HAMMER    EQU 5
DEF WP_BOW       EQU 6
DEF WP_LONGBOW   EQU 7
DEF WP_CROSSBOW  EQU 8
DEF NUM_WEAPONS  EQU 9
DEF NUM_ARMS     EQU NUM_WEAPONS + NUM_SPELLS   ; armi e incantesimi (magic.asm)

DEF WS_FRONT  EQU 0
DEF WS_SIDES  EQU 1
DEF WS_AROUND EQU 2
DEF WS_SHOOT  EQU 3
DEF WS_SPELL  EQU 4             ; incantesimo (magic.asm)

DEF WT_DMG   EQU 0
DEF WT_PRC   EQU 1
DEF WT_CD    EQU 2
DEF WT_KNOCK EQU 3
DEF WT_SHAPE EQU 4
DEF WT_RANGE EQU 5
DEF WT_COST  EQU 6
DEF WT_LEVEL EQU 7
DEF WT_SIZE  EQU 8

DEF WEAPON_P   EQU 64           ; su 256: forzieri con un'arma (se la si puo' avere)
DEF TAG_WEAPON EQU $A7
DEF ARROW_SPD  EQU 3            ; pixel a frame
DEF ARROW_OAM  EQU 15
DEF T_SHOT     EQU 115          ; sprite: freccia orizzontale, poi verticale
DEF T_SOUL     EQU 117          ; sprite: anima (2 fotogrammi)

DEF LOOT_N     EQU 3
DEF LOOT_OAM   EQU 16
DEF LOOT_TIME  EQU 360          ; frame prima che sparisca (6 s)
DEF LOOT_BLINK EQU 90           ; lampeggia negli ultimi frame
DEF MAX_SOULS  EQU 9999

SECTION "Weapon vars", WRAM0
wWShape::   ds 1                ; forma del colpo dell'arma impugnata
wWPrc::     ds 1
wWKnock::   ds 1
wWRange:    ds 1
wWCost:     ds 1
wBoxOn::    ds 1                ; il riquadro del colpo e' attivo
wAtkFace::  ds 1                ; verso del colpo (hFacing al momento del colpo)
wKFace::    ds 1                ; verso della spinta data
wArrOn:     ds 1
wArrX:      ds 1
wArrY:      ds 1
wArrDir:    ds 1
wArrLeft:   ds 1                ; pixel che restano da volare
wLoot:      ds LOOT_N * 4       ; timer (2), x, y (pixel)
wLootV:     ds LOOT_N           ; valore
wLootI:     ds 1

SECTION "Weapons", ROM0

; per arma: danno, pen., ricarica, spinta, forma, portata, stamina, livello
WeaponTab:
    db  0, 0,  0, 0, WS_FRONT,    0, 0, 0     ; spada
    db -1, 0, -8, 0, WS_FRONT,    0, 0, 1     ; pugnale: meno danno, piu' veloce
    db  2, 0, 10, 0, WS_FRONT,    0, 0, 4     ; spada lunga: piu' danno, piu' lenta
    db  0, 0,  8, 2, WS_FRONT,    0, 0, 2     ; mazza: piu' lenta, piu' spinta
    db  0, 0,  8, 0, WS_SIDES,    0, 0, 3     ; ascia: piu' lenta, anche ai lati
    db  1, 2, 24, 0, WS_AROUND,   0, 0, 6     ; martello: tutto attorno, lentissimo
    db -1, 1,  4, 0, WS_SHOOT,   80, 6, 2     ; arco: meta' stanza
    db -1, 1,  8, 0, WS_SHOOT,  160, 6, 5     ; arco lungo: tutta la stanza
    db -1, 3, 14, 0, WS_SHOOT,  160, 8, 7     ; balestra: piu' lenta, piu' pen.
    ; incantesimi (magic.asm): ricarica, portata, stamina e livello dei tomi
    db  0, 0, 24, 0, WS_SPELL,  160, 12, 3    ; palla di fuoco
    db  0, 0,  8, 0, WS_SPELL,  160, 8, 3     ; scheggia di ghiaccio
    db  0, 0, 30, 0, WS_SPELL,    0, 16, 6    ; passo d'ombra
    db  0, 0, 20, 0, WS_SPELL,    0, 10, 4    ; fulmine
    db  0, 0, 30, 0, WS_SPELL,  240, 12, 5    ; sfera di luce
    db  0, 0, 60, 0, WS_SPELL,    0, 24, 8    ; lupo
    db  0, 0, 40, 0, WS_SPELL,    0, 14, 2    ; rovi sanguisuga
    ASSERT @ - WeaponTab == NUM_ARMS * WT_SIZE

WeaponNames::
    dw strSword, strDagger, strLongsword, strMace, strAxe, strHammer
    dw strBow, strLongbow, strCrossbow
    dw strFireball, strIceShard, strShadowWalk, strZap, strLightBall
    dw strWolf, strLeech

; a = arma -> hl = la sua riga
WeaponRow:
    add a
    add a
    add a
    ld hl, WeaponTab
    jp AddAToHL

; a = arma -> hl = nome
WeaponName::
    add a
    ld hl, WeaponNames
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ret

; a = arma o incantesimo -> nz se la si ha (la spada sempre)
HasWeapon::
    and a
    jr z, .yes
    cp NUM_WEAPONS
    jr c, .arm
    sub NUM_WEAPONS - 1
    ld b, a
    ld a, [wSpells]
    jr .sh
.arm
    ld b, a
    ld a, [wWOwn]
.sh
    rrca
    dec b
    jr nz, .sh
    and $80                     ; (bit arma-1 ruotato in cima)
    ret
.yes
    or 1
    ret

; Forziere aperto: -> a = arma che contiene (0 = nessuna, c'e' la pozione).
; Dal seme della stanza: un forziere su 4 ha un'arma, scelta fra quelle del
; livello della stanza o piu' facili; se la si ha gia', e' una pozione.
ChestWeapon::
    ldh a, [hGX]
    ld c, a
    ldh a, [hGY]
    ld d, a
    ld b, TAG_WEAPON
    call SeedRng
    rst RstRand
    cp WEAPON_P
    jr nc, .none
    call .count
    ld a, e
    and a
    jr z, .none
    ld b, a
    rst RstRandMod
    inc a
    ld e, a                     ; la e-esima arma possibile
    ld c, 0
.find
    inc c
    call .ok
    jr c, .find
    dec e
    jr nz, .find
    ld a, c
    push bc
    call HasWeapon
    pop bc
    jr nz, .none
    ld a, c
    ret
.none
    xor a
    ret
; -> e = quante armi (1..8) si trovano a questo livello
.count
    ld e, 0
    ld c, 0
.cl
    inc c
    ld a, c
    cp NUM_WEAPONS
    ret nc
    call .ok
    jr c, .cl
    inc e
    jr .cl
; c = arma -> nc se si trova nelle stanze di questo livello
.ok
    ld a, c
    call WeaponRow
    ld a, WT_LEVEL
    rst AddAToHL
    ldh a, [hLevel]
    cp [hl]                     ; carry se livello < minimo
    ret

; a = arma (1..8) -> la si aggiunge a quelle possedute
GainWeapon:
    ld b, a
    ld a, 1
.sh
    dec b
    jr z, .got
    add a
    jr .sh
.got
    ld b, a
    ld a, [wWOwn]
    or b
    ld [wWOwn], a
    ret

; Da ApplyStats, dopo attacco e ricarica: le modifiche dell'arma
WeaponApply::
    ld a, [wWeapon]
    cp NUM_ARMS
    jr c, .ok
    xor a
    ld [wWeapon], a
.ok
    call WeaponRow
    ld a, [wAtk]
    add [hl]                    ; (con segno)
    bit 7, a
    jr nz, .one
    and a
    jr nz, .atk
.one
    ld a, 1
.atk
    ld [wAtk], a
    inc hl
    ld a, [hl+]
    ld [wWPrc], a
    ld a, [wSwordCD]
    add [hl]
    bit 7, a
    jr z, .cd
    xor a
.cd
    ld [wSwordCD], a
    inc hl
    ld a, [hl+]
    ld [wWKnock], a
    ld a, [hl+]
    ld [wWShape], a
    ld a, [hl+]
    ld [wWRange], a
    ld a, [hl]
    ld [wWCost], a
    ret

; Grafica dell'arma impugnata nelle tile sprite 99-100 (LCD spento o VBlank)
LoadWeaponGfx::
    ld a, [wWeapon]
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                  ; 32 byte per arma
    ld de, WeaponGfx
    add hl, de
    ld de, _VRAM + T_SWORD_H * 16
    ld bc, $0200                ; 2 tile, niente da saltare
    jp CopyTilesB3

; -----------------------------------------------------------------------------
; Colpo
; -----------------------------------------------------------------------------
; Inizio di un colpo (StartSword, cadenza gia' passata): nz se si puo'.
; Per gli archi lancia la freccia, se c'e' la stamina.
AttackStart::
    ldh a, [hFacing]
    ld [wAtkFace], a
    ld a, [wWShape]
    cp WS_SPELL
    jp z, CastSpell
    cp WS_SHOOT
    jr z, .shoot
    or 1
    ret
.shoot
    ld a, [wWCost]
    ld b, a
    ld a, [wStamina]
    cp b
    jr c, .no
    ld a, PK_ARROW
    call StartProj
    ret z
    ld a, [wWCost]
    ld b, a
    ld a, [wStamina]
    sub b
    ld [wStamina], a
    call DrawStaHUD
    ld a, SFX_SHOOT
    rst PlaySfx
    or 1
    ret
.no
    xor a
    ret

; a = tipo (PK_*): parte un proiettile dall'omino, nel verso in cui guarda.
; z se ce n'e' gia' uno in volo.
StartProj::
    ld b, a
    ld a, [wArrOn]
    and a
    jr nz, .no
    ld a, b
    ld [wArrKind], a
    ld a, 1
    ld [wArrOn], a
    ldh a, [hPX]
    ld [wArrX], a
    ldh a, [hPY]
    ld [wArrY], a
    ld a, b
    cp PK_LIGHT
    jr nz, .pos
    ; la sfera parte allineata alla tile (gira solo sulle tile)
    ld a, [wArrX]
    add 4
    and $F8
    ld [wArrX], a
    ld a, [wArrY]
    add 4
    and $F8
    ld [wArrY], a
.pos
    ldh a, [hFacing]
    ld [wArrDir], a
    ld a, [wWRange]
    ld [wArrLeft], a
    or 1
    ret
.no
    xor a
    ret

; Ogni frame (UpdateSword), dopo la cadenza: riquadro del colpo.
; z se non c'e' un fendente da mostrare (sprite dell'arma).
AttackTick::
    call ArrowStep              ; proiettile in volo (frecce e magie)
    ld a, [wWShape]
    cp WS_SHOOT
    jr nc, .shoot
    ldh a, [hSword]
    and a
    jr z, .off
    dec a
    ldh [hSword], a
    ld [wBoxOn], a
    call AttackBox
    or 1
    ret
.off
    ld [wBoxOn], a
    ret
.shoot
    ld a, [wArrOn]
    ld [wBoxOn], a
    ldh a, [hSword]             ; l'arco si vede per il tempo del fendente
    and a
    ret z
    dec a
    ldh [hSword], a
    or 1
    ret

; Riquadro delle armi da mischia
AttackBox:
    ld a, [wWShape]
    cp WS_AROUND
    jr z, .around
    call SwordBox
    ld a, [wWShape]
    cp WS_SIDES
    ret nz
    ; anche ai lati: tre tile di larghezza, dal fianco dell'omino in avanti
    ldh a, [hFacing]
    cp 2
    jr nc, .horiz
    ldh a, [hPX]
    call .lo
    ld [wSwX0], a
    ldh a, [hPX]
    add 16
    ld [wSwX1], a
    ldh a, [hFacing]
    and a
    jr z, .down
    ldh a, [hPY]
    add 8
    ld [wSwY1], a
    ret
.down
    ldh a, [hPY]
    ld [wSwY0], a
    ret
.horiz
    ldh a, [hPY]
    call .lo
    ld [wSwY0], a
    ldh a, [hPY]
    add 16
    ld [wSwY1], a
    ldh a, [hFacing]
    cp 2
    jr z, .right
    ldh a, [hPX]
    add 8
    ld [wSwX1], a
    ret
.right
    ldh a, [hPX]
    ld [wSwX0], a
    ret
.around
    ldh a, [hPX]
    call .lo
    ld [wSwX0], a
    ldh a, [hPX]
    add 16
    ld [wSwX1], a
    ldh a, [hPY]
    call .lo
    ld [wSwY0], a
    ldh a, [hPY]
    add 16
    ld [wSwY1], a
    ret
.lo
    sub 8
    ret nc
    xor a
    ret

; La freccia (o il proiettile magico) avanza; si ferma ai muri, ai bordi e
; a fine portata
ProjSpd:
    db 3, 1, 5, 4                ; freccia, fuoco, ghiaccio, luce
ArrowStep:
    ld a, [wArrOn]
    and a
    ret z
    ld a, [wArrKind]
    ld hl, ProjSpd
    rst AddAToHL
    ld b, [hl]
    ld a, [wArrLeft]
    sub b
    jp c, ArrowEnd
    ld [wArrLeft], a
    ld a, [wArrKind]
    cp PK_LIGHT
    jr nz, .dir
    push bc
    call LightTurn
    pop bc
.dir
    ld a, [wArrDir]
    and a
    jr z, .down
    dec a
    jr z, .up
    dec a
    jr z, .right
    ld a, [wArrX]
    sub b
    jp c, ArrowEnd
    ld [wArrX], a
    jr .moved
.right
    ld a, [wArrX]
    add b
    cp (MAZE_TW - 1) * 8 + 1
    jp nc, ArrowEnd
    ld [wArrX], a
    jr .moved
.up
    ld a, [wArrY]
    sub b
    jp c, ArrowEnd
    ld [wArrY], a
    jr .moved
.down
    ld a, [wArrY]
    add b
    cp (MAZE_TH - 1) * 8 + 1
    jp nc, ArrowEnd
    ld [wArrY], a
.moved
    ; muro sotto la punta (il centro della freccia)
    ld a, [wArrX]
    add 4
    rrca
    rrca
    rrca
    and 31
    ld b, a
    ld a, [wArrY]
    add 4
    rrca
    rrca
    rrca
    and 31
    ld c, a
    call SwordStop
    jp nz, ArrowEnd
    call ProjDamage
    ; riquadro e sprite
    ld a, [wArrX]
    ld [wSwX0], a
    add 8
    ld [wSwX1], a
    ld a, [wArrY]
    ld [wSwY0], a
    add 8
    ld [wSwY1], a
    call ProjSprite
    ld hl, wShadowOAM + ARROW_OAM * 4
    ld d, a
    ld a, [wArrY]
    add 16
    ld [hl+], a
    ld a, [wArrX]
    add 8 + 4
    ld [hl+], a
    ld a, d
    ld [hl+], a
    ld [hl], e
    ret

; per verso (giu', su, destra, sinistra): tile, attributi
ArrowSpr:
    db T_SHOT + 1, $40
    db T_SHOT + 1, 0
    db T_SHOT, 0
    db T_SHOT, OAMF_XFLIP

; Fine della freccia (anche quando colpisce: ArrowHit)
ArrowEnd::
    xor a
    ld [wDmgOvr], a
    ld [wArrOn], a
    ld [wBoxOn], a
    ld [wShadowOAM + ARROW_OAM * 4], a
    ret

; Dopo un colpo andato a segno: la freccia si ferma sul bersaglio
ArrowHit::
    ld a, [wArrOn]
    and a
    ret z
    ld a, [wArrKind]
    cp PK_LIGHT
    ret z                       ; la sfera di luce prosegue
    jr ArrowEnd

; Nuova stanza o morte: niente colpi ne' monete in giro
ClearAttack::
    call ClearMagic
    xor a
    ldh [hSword], a
    ld hl, wLoot
    ld bc, LOOT_N * 4
    call Memset
    ld hl, wShadowOAM + LOOT_OAM * 4
    ld b, LOOT_N
.l
    ld [hl], a
    inc l
    inc l
    inc l
    inc l
    dec b
    jr nz, .l
    jr ArrowEnd

; b, c = mostro colpito (pixel) -> wKFace: verso in cui spingerlo. Per le
; armi che colpiscono ai lati o attorno, lontano dall'omino.
KnockFace::
    ld a, [wWShape]
    cp WS_SIDES
    jr z, .away
    cp WS_AROUND
    jr z, .away
    ld a, [wAtkFace]
    ld [wKFace], a
    ret
.away
    ldh a, [hPX]
    ld d, a
    ld a, b
    sub d
    ld d, 2                     ; destra
    jr nc, .px
    cpl
    inc a
    ld d, 3                     ; sinistra
.px
    ld e, a                     ; |dx|
    ldh a, [hPY]
    ld h, a
    ld a, c
    sub h
    ld h, 0                     ; giu'
    jr nc, .py
    cpl
    inc a
    ld h, 1                     ; su
.py
    cp e
    ld a, d
    jr c, .set                  ; |dy| < |dx|: orizzontale
    ld a, h
.set
    ld [wKFace], a
    ret

; -----------------------------------------------------------------------------
; Monete
; -----------------------------------------------------------------------------
; b, c = dove e' morto il mostro (pixel): la sua anima
DropLoot::
    call LootSpot               ; dove l'omino la puo' prendere
    ld hl, wLoot
    ld de, 0
.find
    ld a, [hl+]
    or [hl]
    jr z, .free
    inc hl
    inc hl
    inc hl
    inc e
    ld a, e
    cp LOOT_N
    jr nz, .find
    ret                         ; tutti occupati
.free
    dec hl
    ld a, ART_MAGNET
    call HasArt                 ; (Soul Magnet: dura il doppio)
    jr nz, .mag
    ld a, LOW(LOOT_TIME)
    ld [hl+], a
    ld a, HIGH(LOOT_TIME)
    jr .th
.mag
    ld a, LOW(LOOT_TIME * 2)
    ld [hl+], a
    ld a, HIGH(LOOT_TIME * 2)
.th
    ld [hl+], a
    ld a, b
    ld [hl+], a
    ld [hl], c
    ld hl, wLootV
    add hl, de
    ldh a, [hLevel]
    ld [hl], a
    ret

; Ogni frame: scadenza, lampeggio, sprite e raccolta
UpdateLoot::
    xor a
.l
    ld [wLootI], a
    add a
    add a
    ld e, a
    ld hl, wLoot
    rst AddAToHL                ; hl = mucchietto (cambia a)
    ld a, e
    add LOW(wShadowOAM) + LOOT_OAM * 4
    ld e, a
    ld d, HIGH(wShadowOAM)      ; (allineata a 256)
    call .one
    ld a, [wLootI]
    inc a
    cp LOOT_N
    jr nz, .l
    ret
.one
    ld a, [hl+]
    ld b, a
    ld a, [hl]
    or b
    jr z, .hide
    ld a, b
    sub 1
    ld b, a
    ld a, [hl]
    sbc 0
    ld [hl-], a
    ld [hl], b
    ld c, a                     ; c, b = frame che restano
    or b
    jr z, .hide                 ; scaduto
    inc hl
    inc hl                      ; hl = x
    ; raccolta: vicino all'omino (Soul Magnet: piu' lontano)
    push bc
    ld a, ART_MAGNET
    call HasArt
    ld b, 6
    jr z, .r
    ld b, 16
.r
    ldh a, [hPX]
    sub [hl]
    call Abs
    cp b
    jr nc, .far
    inc hl
    ldh a, [hPY]
    sub [hl]
    dec hl
    call Abs
    cp b
.far
    pop bc
    jr nc, .show
    dec hl
    xor a
    ld [hl-], a
    ld [hl], a
    push de
    call TakeLoot
    pop de
    jr .hide
.show
    ld a, c
    and a
    jr nz, .vis
    ld a, b
    cp LOOT_BLINK
    jr nc, .vis
    ldh a, [hFrame]
    and 4
    jr z, .hide
.vis
    inc hl
    ld a, [hl-]
    add 16
    ld [de], a
    inc e
    ld a, [hl]
    add 8 + 4
    ld [de], a
    inc e
    ldh a, [hFrame]
    and 16
    ld a, T_SOUL
    jr z, .t
    inc a
.t
    ld [de], a
    inc e
    xor a
    ld [de], a
    ret
.hide
    xor a
    ld [de], a
    ret

; wLootI = mucchietto preso: monete in piu' (fino a MAX_SOULS)
TakeLoot:
    ld hl, wLootV
    ld a, [wLootI]
    rst AddAToHL
    ld a, [hl]
    push af
    ld hl, wSoulsTot            ; (per le relic coin, shop.asm)
    add [hl]
    ld [hl+], a
    jr nc, .tot
    inc [hl]
    jr nz, .tot
    dec [hl]                    ; (tetto: $FFxx)
.tot
    pop af
    ld hl, wSouls
    add [hl]
    ld [hl+], a
    ld a, [hl]
    adc 0
    ld [hl-], a
    ; tetto
    ld a, [hl+]
    sub LOW(MAX_SOULS + 1)
    ld a, [hl]
    sbc HIGH(MAX_SOULS + 1)
    jr c, .ok
    ld a, HIGH(MAX_SOULS)
    ld [hl-], a
    ld [hl], LOW(MAX_SOULS)
.ok
    ld a, SFX_COIN
    rst PlaySfx
    ret

SECTION "Loot spot", ROMX, BANK[1]
; b, c = pixel dove e' morto il mostro (anche sopra un muro o l'acqua, se
; volava, o a meta' passo) -> b, c = la casella piu' vicina in cui l'omino
; puo' stare, in pixel; se intorno non ce n'e', resta dov'era
LootSpot:
    push bc
    ld a, b
    add 4
    rrca
    rrca
    rrca
    and $1F
    ld d, a
    ld a, c
    add 4
    rrca
    rrca
    rrca
    and $1F
    ld e, a                     ; d, e = la casella piu' vicina
    ld hl, LootOfs
.l
    ld a, [hl+]
    cp $80
    jr z, .none
    add d
    ld b, a
    ld a, [hl+]
    add e
    ld c, a
    ld a, b
    cp MAZE_TW                  ; (anche i negativi)
    jr nc, .l
    ld a, c
    cp MAZE_TH
    jr nc, .l
    push hl
    push de
    call LootFree
    pop de
    pop hl
    jr c, .l
    pop af                      ; (b, c di prima)
    ld a, b
    add a
    add a
    add a
    ld b, a
    ld a, c
    add a
    add a
    add a
    ld c, a
    ret
.none
    pop bc
    ret

; prima la casella stessa, poi le vicine, poi a due passi
LootOfs:
    db 0, 0,  0, -1,  0, 1,  -1, 0,  1, 0
    db -1, -1,  1, -1,  -1, 1,  1, 1
    db 0, -2,  0, 2,  -2, 0,  2, 0
    db $80

; b, c = casella -> nc se l'omino ci puo' stare (come in HandleInput, ma
; senza ferite ne' messaggi). Preserva bc.
LootFree:
    rst RstBufAddr
    ld a, [hl]
    rst TileClass
    cp TC_WALL
    jr c, .yes
    sub TC_WATER
    ret c                       ; muri, forzieri, massi...
    cp TERR_ICE
    jr z, .yes
    cp TERR_SHADOW
    jr z, .yes
    call HasTerr
    jr nz, .yes
    scf
    ret
.yes
    and a
    ret
