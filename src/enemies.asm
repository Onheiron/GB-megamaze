; =============================================================================
; Tipi di nemici: pipistrello, melma, scheletro (e le ossa che lancia)
;
; Il diavoletto e' in monsters.asm; qui ci sono solo le parti che cambiano.
;   pipistrello  vola verso un punto vicino al giocatore (anche sopra muri e
;                acqua); arrivato ne sceglie un altro. Meta' della salute.
;   melma        si muove a meta' velocita'. La grande, colpita a morte, si
;                divide in due piccole (che poi muoiono davvero).
;   scheletro    quando e' allineato col giocatore (stessa riga o colonna, a
;                meno di 9 tile) si ferma e lancia un osso. Gli ossi passano
;                sopra acqua e lava, si fermano sui muri, e la spada li rompe.
; Il tipo si sceglie quando il mostro compare, dal bioma della sua tile.
; =============================================================================

INCLUDE "enemies.inc"

DEF PROJ_N   EQU 2
DEF PROJ_OAM EQU 7
DEF PROJ_SPD EQU 2
DEF PROJ_SIZE EQU 8             ; tipo, x, y, dx, dy, vita, danno, effetto
; tipi di proiettile (0 = slot vuoto)
DEF PJ_BONE  EQU 1              ; osso o proiettile del boss (wProjTile)
DEF PJ_ACID  EQU 2
DEF PJ_FIRE  EQU 3
DEF PJ_ICE   EQU 4
DEF PJ_CURSE EQU 5
DEF PJ_BREW  EQU 6
; effetto: 0 niente, 1 + FX_* stato alterato, PFX_WARP teletrasporto;
; PFX_PIERCE: il danno passa la difesa
DEF PFX_WARP   EQU $40
DEF PFX_PIERCE EQU $80

SECTION "Enemy code", ROMX, BANK[1]

; z se il mostro corrente e' arrivato a destinazione
AtTarget:
    ldh a, [hCX]
    ld b, a
    ldh a, [hCTX]
    cp b
    ret nz
    ldh a, [hCY]
    ld b, a
    ldh a, [hCTY]
    cp b
    ret

; a = coordinata + 16 (0..) -> a - 16 dentro [8, c]
ClampPix:
    cp 24
    jr nc, .lo
    ld a, 8
    ret
.lo
    sub 16
    cp c
    ret c
    ld a, c
    ret

; Pipistrello: se sente il giocatore (entro l'aggro, in linea d'aria) un
; punto vicino a lui, altrimenti un punto a caso della stanza
BatTarget:
    ldh a, [hCType]              ; (anche il vampiro)
    call MonStatPtr
    ld a, MS_AGG
    rst AddAToHL
    ld a, [hl]
    add a
    add a
    add a
    jr nc, .r
    ld a, $FF
.r
    ld e, a                     ; raggio in pixel
    ldh a, [hCX]
    ld b, a
    ldh a, [hPX]
    call DiffAbs
    cp e
    jr nc, .wander
    ldh a, [hCY]
    ld b, a
    ldh a, [hPY]
    call DiffAbs
    cp e
    jr c, .near
.wander
    ld b, (MAZE_TW - 3) * 8
    rst RstRandMod
    add 8
    ldh [hCTX], a
    ld b, (MAZE_TH - 3) * 8
    rst RstRandMod
    add 8
    ldh [hCTY], a
    ret
.near
    ld b, 32
    rst RstRandMod
    ld b, a
    ldh a, [hPX]
    add b
    ld c, (MAZE_TW - 2) * 8
    call ClampPix
    ldh [hCTX], a
    ld b, 32
    rst RstRandMod
    ld b, a
    ldh a, [hPY]
    add b
    ld c, (MAZE_TH - 2) * 8
    call ClampPix
    ldh [hCTY], a
    ret

; Pipistrello colpito: vola via di due tile nella direzione del colpo
BatKnock:
    ld a, [wKFace]
    ld hl, KnockTab
    add a
    rst AddAToHL
    ldh a, [hCX]
    add 16
    add [hl]
    ld c, (MAZE_TW - 2) * 8
    call ClampPix
    ldh [hCTX], a
    inc hl
    ldh a, [hCY]
    add 16
    add [hl]
    ld c, (MAZE_TH - 2) * 8
    call ClampPix
    ldh [hCTY], a
    ret

KnockTab:                       ; per hFacing: giu', su, destra, sinistra
    db 0, 16
    db 0, -16
    db 16, 0
    db -16, 0

; Scheletro arrivato su una tile: se puo', lancia. nc se ha lanciato.
SkelThrow:
    ldh a, [hCAux]
    and a
    scf
    ret nz                      ; non ancora
    ldh a, [hCX]
    ld b, a
    ldh a, [hPX]
    call DiffAbs
    ld d, a                     ; |dx|
    sbc a
    ldh [hMsx], a                ; $FF se il giocatore sta a sinistra
    ldh a, [hCY]
    ld b, a
    ldh a, [hPY]
    call DiffAbs
    ld e, a                     ; |dy|
    sbc a
    ldh [hMsy], a
    ld a, d
    cp 4
    jr nc, .horiz
    ld a, e
    cp 72
    ccf
    ret c                       ; troppo lontano
    ld d, 0
    ldh a, [hMsy]
    and a
    ld e, PROJ_SPD
    jr z, .throw
    ld e, -PROJ_SPD
    jr .throw
.horiz
    ld a, e
    cp 4
    ccf
    ret c                       ; non allineato
    ld a, d
    cp 72
    ccf
    ret c
    ld e, 0
    ldh a, [hMsx]
    and a
    ld d, PROJ_SPD
    jr z, .throw
    ld d, -PROJ_SPD
.throw
    ldh a, [hCX]
    ld b, a
    ldh a, [hCY]
    ld c, a
    call SpawnProj
    ret c                       ; nessun posto: cammina
    ld a, [wSkelCD]
    ldh [hCAux], a
    ld a, 24                    ; fermo mentre lancia
    ldh [hCTimer], a
    and a
    ret

; Melma: va di tile in tile a salti. Appena scelta la tile dopo, sta ferma
; (hCTimer) e poi salta a HOP_SPD; la pausa e' tale che la velocita' media
; resti MS_SPD (una tile = 512 sessantaquattresimi). La piccola si ferma un
; quarto in meno. hCSpd = MS_SPD (MonBaseSpd appena chiamata).
DEF HOP_SPD EQU 64              ; 1 px a frame: il salto dura 8 frame
SlimeHop:
    ldh a, [hCSpd]
    cp HOP_SPD
    ret nc                      ; gia' cosi' veloce: cammina
    ld e, a
    ld d, 0
    ld h, d
    ld l, d
    ld b, d
.div                            ; b = frame per una tile a MS_SPD
    inc b
    add hl, de
    ld a, h
    cp 2
    jr c, .div
    ld a, b
    sub 8 * 64 / HOP_SPD
    ld b, a
    ldh a, [hCAux]
    and a
    jr z, .big
    ld a, b
    srl a
    srl a
    cpl
    inc a
    add b
    ld b, a
.big
    ld a, b
    ldh [hCTimer], a
    ld a, HOP_SPD
    ldh [hCSpd], a
    ret

; Melma in salto -> c = pixel di cui e' sollevata (un arco sulla tile).
; Preserva b, de, hl.
SlimeArc:
    ld c, 0
    ldh a, [hCType]
    cp MT_SLIME
    ret nz
    ldh a, [hCState]
    cp MS_ALIVE
    ret nz
    ldh a, [hCSpd]
    cp HOP_SPD
    ret nz
    push hl
    ldh a, [hCTX]
    ld c, a
    ldh a, [hCX]
    sub c
    call Abs
    ld c, a
    ldh a, [hCTY]
    ld l, a
    ldh a, [hCY]
    sub l
    call Abs
    add c                       ; pixel che mancano (0..8)
    cp 9
    jr c, .in
    ld a, 8
.in
    ld hl, ArcTab
    rst AddAToHL
    ld c, [hl]
    pop hl
    ret
ArcTab:
    db 0, 2, 3, 4, 4, 4, 3, 2, 0

; Melma grande colpita a morte: diventa piccola e ne compare un'altra
SlimeSplit:
    ld a, 1
    ldh [hCAux], a
    ld a, [wMS + MT_SLIME * MS_SIZE + MS_HP]
    srl a
    jr nz, .hp
    inc a
.hp
    ldh [hCHP], a
    ldh [hMtmp], a
    ; uno slot libero per la sorella
    ld hl, wMon
    ld b, 0
.find
    ld a, [wMonSlot]
    cp b
    jr z, .next
    ld a, [hl]
    and a                       ; MS_EMPTY
    jr z, .found
.next
    ld de, MON_SIZE
    add hl, de
    inc b
    ld a, b
    cp MON_N
    jr nz, .find
    jp MonSwordCheck.knock
.found
    push hl
    ld d, h
    ld e, l
    ld hl, hCur
    ld bc, MON_SIZE
    call Memcpy                 ; copia della melma (gia' piccola)
    pop hl
    ldh a, [hCPX]                ; ferma sull'ultima tile
    ld b, a
    ldh a, [hCPY]
    ld c, a
    push hl
    ld de, hCX - hCur
    add hl, de
    ld [hl], b                  ; hCX
    inc hl
    ld [hl], c                  ; hCY
    inc hl
    ld [hl], b                  ; hCTX
    inc hl
    ld [hl], c                  ; hCTY
    pop hl
    push hl
    ld de, hCStun - hCur
    add hl, de
    ld [hl], STUN_TIME + 10
    pop hl
    ld de, hCHit - hCur
    add hl, de
    ld [hl], 1                  ; questo fendente non la colpisce piu'
    jp MonSwordCheck.knock

; Tipo del mostro che compare in (hCX, hCY) -> a
; (lascia in hMtmp il bioma, per PickNew)
PickType:
    ; bioma della tile
    ldh a, [hCY]
    and $F8
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl                  ; (y / 8) * 32
    ldh a, [hCX]
    rrca
    rrca
    rrca
    and 31
    add l
    ld l, a
    ld de, wBiome
    add hl, de
    ld a, [hl]
    ldh [hMtmp], a
    call CurCellMask
    and a
    ld a, 9                     ; nei castelli: come le rovine
    jr nz, .castle
    ldh a, [hMtmp]
.castle
    ldh [hMtmp], a
    ldh a, [hPhase]
    cp PH_NIGHT
    jr nz, .day
    rst RstRand
    cp 90
    ld a, MT_BAT
    ret c
.day
    rst RstRand
    ld b, a
    ldh a, [hMtmp]
    cp 3                        ; palude
    jr z, .slimy
    cp 6                        ; funghi
    jr z, .slimy
    cp 7                        ; vulcano
    jr z, .bats
    cp 5                        ; rocce, cristalli, rovine
    jr z, .bony
    cp 8
    jr nc, .bony
    jr .any
.slimy
    ld a, b
    cp 128
    ld a, MT_SLIME
    ret c
    jr .any
.bats
    ld a, b
    cp 70
    ld a, MT_BAT
    ret c
    jr .any
.bony
    ldh a, [hLevel]
    cp SKEL_MIN_LEVEL
    jr c, .any
    ld a, b
    cp 110
    ld a, MT_SKEL
    ret c
.any
    rst RstRand
    cp 20
    ld a, MT_SLIME
    ret c
    rst RstRand
    cp 14
    jr nc, .devil
    ldh a, [hLevel]
    cp SKEL_MIN_LEVEL
    ld a, MT_SKEL
    ret nc
.devil
    xor a                       ; MT_DEVIL
    ret

; -----------------------------------------------------------------------------
; Proiettili dei nemici: ossi, acido, incantesimi, pozioni
; -----------------------------------------------------------------------------
ClearProj:
    ld hl, wProj
    ld bc, PROJ_N * PROJ_SIZE
    xor a
    call Memset
    xor a
    ld [wShadowOAM + PROJ_OAM * 4], a
    ld [wShadowOAM + PROJ_OAM * 4 + 4], a
    ret

; b, c = posizione, d, e = velocita' -> carry se non c'e' posto. Osso (o
; proiettile del boss): danno wProjDmg, vola finche' non sbatte.
SpawnProj:
    xor a
    ld [wPkFx], a
    ld [wPkLife], a
    ld a, [wProjDmg]
    ld [wPkDmg], a
    ld a, PJ_BONE
    ; fall-through
; a = tipo (PJ_*), come SpawnProj; danno, effetto e vita (frame, 0 = finche'
; non sbatte) da wPkDmg, wPkFx, wPkLife
SpawnProjK:
    push af
    ld hl, wProj
    ld a, [hl]
    and a
    jr z, .free
    ld hl, wProj + PROJ_SIZE
    ld a, [hl]
    and a
    jr z, .free
    pop af
    scf
    ret
.free
    pop af
    ld [hl+], a
    ld [hl], b
    inc hl
    ld [hl], c
    inc hl
    ld [hl], d
    inc hl
    ld [hl], e
    inc hl
    ld a, [wPkLife]
    ld [hl+], a
    ld a, [wPkDmg]
    ld [hl+], a
    ld a, [wPkFx]
    ld [hl], a
    and a
    ret

UpdateProj:
    xor a
    ld [wProjI], a
.loop
    ld a, [wProjI]
    add a
    add a
    add a                       ; * PROJ_SIZE
    ASSERT PROJ_SIZE == 8
    ld hl, wProj
    rst AddAToHL
    ld a, [hl]
    and a
    jr z, .hide
    push hl
    call .step
    pop hl
    ld a, [hl]
    and a
    jr z, .hide
    ; disegno: gira specchiandolo
    ld e, a                     ; tipo
    inc hl
    ld b, [hl]
    inc hl
    ld c, [hl]
    call .oam
    ld a, c
    add 16
    ld [hl+], a
    ld a, b
    add 8 + 4
    ld [hl+], a
    ld a, e
    dec a
    ld a, [wProjTile]
    jr z, .t
    push hl
    ld hl, ProjTiles - 2
    ld a, e
    rst AddAToHL
    ld a, [hl]
    pop hl
.t
    ld [hl+], a
    ldh a, [hFrame]
    and %00001100
    add a
    add a
    add a                       ; bit 5-6: specchiature X e Y
    ld [hl], a
    jr .next
.hide
    call .oam
    ld [hl], 0
.next
    ld hl, wProjI
    inc [hl]
    ld a, [hl]
    cp PROJ_N
    jr nz, .loop
    ret
; -> hl = sprite OAM del proiettile wProjI
.oam
    ld a, [wProjI]
    add PROJ_OAM
    add a
    add a
    ld hl, wShadowOAM
    jp AddAToHL
; hl = proiettile: lo muove e controlla gli urti
.step
    push hl
    inc hl
    ld a, [hl+]
    ld b, a                     ; x
    ld a, [hl+]
    ld c, a                     ; y
    ld a, [hl+]
    add b
    ld b, a
    ld a, [hl]
    add c
    ld c, a
    pop hl
    push hl
    inc hl
    ld [hl], b
    inc hl
    ld [hl], c
    inc hl
    inc hl
    inc hl                      ; vita: a zero (se contata) si rompe
    ld a, [hl]
    and a
    jr z, .alive
    dec [hl]
    jr nz, .alive
    pop hl
    jr .kill
.alive
    pop hl
    ; fuori dalla stanza?
    ld a, b
    cp MAZE_TW * 8 - 4
    jr nc, .kill
    ld a, c
    cp MAZE_TH * 8 - 4
    jr nc, .kill
    ; contro un muro (acqua e lava si sorvolano)
    push hl
    push bc
    ld a, b
    add 4
    rrca
    rrca
    rrca
    and 31
    ld d, a
    ld a, c
    add 4
    rrca
    rrca
    rrca
    and 31
    ld c, a
    ld b, d
    call ClsAt
    pop bc
    pop hl
    cp TC_WALL
    jr z, .kill
    cp TC_GATE
    jr z, .kill
    cp TC_SOLID
    jr z, .kill
    ; spada
    ld d, 8
    call InSwordBox
    jr c, .kill
    ; giocatore
    ldh a, [hPX]
    ld d, a
    ld a, b
    sub d
    call Abs
    cp 6
    ret nc
    ldh a, [hPY]
    ld d, a
    ld a, c
    sub d
    call Abs
    cp 6
    ret nc
    ldh a, [hInvuln]
    and a
    jr nz, .kill
    push hl
    call ProjHitPlayer          ; creatures.asm
    pop hl
.kill
    ld [hl], 0
    ret

ProjTiles:                      ; da PJ_ACID
    db T_ACID, T_FIREBALL + 1, T_SHARD, T_CURSE, T_BREW

SECTION "Enemy vars", WRAM0
wProj:   ds PROJ_N * PROJ_SIZE
wPkDmg:  ds 1                   ; per SpawnProjK
wPkFx:   ds 1
wPkLife: ds 1
wProjI:  ds 1
