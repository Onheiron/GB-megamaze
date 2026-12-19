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

SECTION "Enemy code", ROMX, BANK[1]

; z se il mostro corrente e' arrivato a destinazione
AtTarget:
    ld a, [wCX]
    ld b, a
    ld a, [wCTX]
    cp b
    ret nz
    ld a, [wCY]
    ld b, a
    ld a, [wCTY]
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

; Pipistrello: nuovo punto vicino al giocatore
BatTarget:
    ld b, 32
    call RandMod
    ld b, a
    ld a, [wPX]
    add b
    ld c, (MAZE_TW - 2) * 8
    call ClampPix
    ld [wCTX], a
    ld b, 32
    call RandMod
    ld b, a
    ld a, [wPY]
    add b
    ld c, (MAZE_TH - 2) * 8
    call ClampPix
    ld [wCTY], a
    ret

; Pipistrello colpito: vola via di due tile nella direzione del colpo
BatKnock:
    ld a, [wFacing]
    ld hl, KnockTab
    add a
    call AddAToHL
    ld a, [wCX]
    add 16
    add [hl]
    ld c, (MAZE_TW - 2) * 8
    call ClampPix
    ld [wCTX], a
    inc hl
    ld a, [wCY]
    add 16
    add [hl]
    ld c, (MAZE_TH - 2) * 8
    call ClampPix
    ld [wCTY], a
    ret

KnockTab:                       ; per wFacing: giu', su, destra, sinistra
    db 0, 16
    db 0, -16
    db 16, 0
    db -16, 0

; Scheletro arrivato su una tile: se puo', lancia. nc se ha lanciato.
SkelThrow:
    ld a, [wCAux]
    and a
    scf
    ret nz                      ; non ancora
    ld a, [wCX]
    ld b, a
    ld a, [wPX]
    call DiffAbs
    ld d, a                     ; |dx|
    sbc a
    ld [wMsx], a                ; $FF se il giocatore sta a sinistra
    ld a, [wCY]
    ld b, a
    ld a, [wPY]
    call DiffAbs
    ld e, a                     ; |dy|
    sbc a
    ld [wMsy], a
    ld a, d
    cp 4
    jr nc, .horiz
    ld a, e
    cp 72
    ccf
    ret c                       ; troppo lontano
    ld d, 0
    ld a, [wMsy]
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
    ld a, [wMsx]
    and a
    ld d, PROJ_SPD
    jr z, .throw
    ld d, -PROJ_SPD
.throw
    ld a, [wCX]
    ld b, a
    ld a, [wCY]
    ld c, a
    call SpawnProj
    ret c                       ; nessun posto: cammina
    ld a, SKEL_COOLDOWN
    ld [wCAux], a
    ld a, 24                    ; fermo mentre lancia
    ld [wCTimer], a
    and a
    ret

; Melma grande colpita a morte: diventa piccola e ne compare un'altra
SlimeSplit:
    ld a, 1
    ld [wCAux], a
    ld a, [wMonHP]
    srl a
    jr nz, .hp
    inc a
.hp
    ld [wCHP], a
    ld [wMtmp], a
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
    ld hl, wCur
    ld bc, MON_SIZE
    call Memcpy                 ; copia della melma (gia' piccola)
    pop hl
    ld a, [wCPX]                ; ferma sull'ultima tile
    ld b, a
    ld a, [wCPY]
    ld c, a
    push hl
    ld de, wCX - wCur
    add hl, de
    ld [hl], b                  ; wCX
    inc hl
    ld [hl], c                  ; wCY
    inc hl
    ld [hl], b                  ; wCTX
    inc hl
    ld [hl], c                  ; wCTY
    pop hl
    push hl
    ld de, wCStun - wCur
    add hl, de
    ld [hl], STUN_TIME + 10
    pop hl
    ld de, wCHit - wCur
    add hl, de
    ld [hl], 1                  ; questo fendente non la colpisce piu'
    jp MonSwordCheck.knock

; Tipo del mostro che compare in (wCX, wCY) -> a
PickType:
    ld a, [wPhase]
    cp PH_NIGHT
    jr nz, .day
    call Rand
    cp 90
    ld a, MT_BAT
    ret c
.day
    ; bioma della tile
    ld a, [wCY]
    and $F8
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl                  ; (y / 8) * 32
    ld a, [wCX]
    rrca
    rrca
    rrca
    and 31
    add l
    ld l, a
    ld de, wBiome
    add hl, de
    ld a, [hl]
    ld [wMtmp], a
    call CurCellMask
    and a
    ld a, 9                     ; nei castelli: come le rovine
    jr nz, .castle
    ld a, [wMtmp]
.castle
    ld [wMtmp], a
    call Rand
    ld b, a
    ld a, [wMtmp]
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
    ld a, [wLevel]
    cp SKEL_MIN_LEVEL
    jr c, .any
    ld a, b
    cp 110
    ld a, MT_SKEL
    ret c
.any
    call Rand
    cp 20
    ld a, MT_SLIME
    ret c
    call Rand
    cp 14
    jr nc, .devil
    ld a, [wLevel]
    cp SKEL_MIN_LEVEL
    ld a, MT_SKEL
    ret nc
.devil
    xor a                       ; MT_DEVIL
    ret

; -----------------------------------------------------------------------------
; Ossi
; -----------------------------------------------------------------------------
ClearProj:
    ld hl, wProj
    ld bc, PROJ_N * 5
    xor a
    call Memset
    xor a
    ld [wShadowOAM + PROJ_OAM * 4], a
    ld [wShadowOAM + PROJ_OAM * 4 + 4], a
    ret

; b, c = posizione, d, e = velocita' -> carry se non c'e' posto
SpawnProj:
    ld hl, wProj
    ld a, [hl]
    and a
    jr z, .free
    ld hl, wProj + 5
    ld a, [hl]
    and a
    scf
    ret nz
.free
    ld [hl], 1
    inc hl
    ld [hl], b
    inc hl
    ld [hl], c
    inc hl
    ld [hl], d
    inc hl
    ld [hl], e
    and a
    ret

UpdateProj:
    xor a
    ld [wProjI], a
.loop
    ld a, [wProjI]
    ld b, a
    add a
    add a
    add b                       ; * 5
    ld hl, wProj
    call AddAToHL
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
    ld a, [wProjTile]
    ld [hl+], a
    ld a, [wFrame]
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
; -> hl = sprite OAM dell'osso wProjI
.oam
    ld a, [wProjI]
    add PROJ_OAM
    add a
    add a
    ld hl, wShadowOAM
    jp AddAToHL
; hl = osso: lo muove e controlla gli urti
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
    ld a, [wSword]
    and a
    jr z, .noSword
    ld a, [wSwordX]
    ld d, a
    ld a, b
    sub d
    call Abs
    cp 8
    jr nc, .noSword
    ld a, [wSwordY]
    ld d, a
    ld a, c
    sub d
    call Abs
    cp 8
    jr c, .kill
.noSword
    ; giocatore
    ld a, [wPX]
    ld d, a
    ld a, b
    sub d
    call Abs
    cp 6
    ret nc
    ld a, [wPY]
    ld d, a
    ld a, c
    sub d
    call Abs
    cp 6
    ret nc
    ld a, [wInvuln]
    and a
    jr nz, .kill
    push hl
    call HurtPlayer
    pop hl
.kill
    ld [hl], 0
    ret

SECTION "Enemy vars", WRAM0
wProj:   ds PROJ_N * 5          ; stato, x, y, dx, dy
wProjI:  ds 1
