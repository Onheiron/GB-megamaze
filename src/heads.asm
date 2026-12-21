; =============================================================================
; heads.asm - teste degli sprite alti 10 pixel
; =============================================================================
;
; Un personaggio disegnato 8x10 (gfx/sprites/omino_*, gfx/nemici/*) e' fatto di
; due sprite: il corpo (le 8 righe in basso, la tile di sempre) e la testa, una
; tile con le 2 righe in alto nelle sue ultime due righe, disegnata 8 pixel
; sopra il corpo: cosi' la testa sporge nella tile di sopra, come la chioma dei
; muri. I generatori mettono le teste nelle tile 81..95 e aggiungono le coppie
; (corpo, testa) a HeadPairs; un corpo senza coppia non ha testa.
;
; Le teste stanno negli ultimi sprite OAM: con piu' di 10 sprite su una riga
; il Game Boy salta quelli con l'indice piu' alto, quindi se manca qualcosa e'
; una testa, non un corpo.

DEF T_HEAD   EQU 81             ; teste dell'omino (gen_sprites.py)
DEF T_EHEAD  EQU 89             ; teste dei nemici (gen_enemies.py)
DEF T_SPRITES_END EQU 96       ; dopo le teste: T_STAR
    ASSERT T_SPRITES_END == T_STAR
DEF HEAD_OAM EQU 35             ; 35 omino, 36..39 mostri
    ASSERT HEAD_OAM + 1 + MON_N <= 40
    ASSERT T_FIREBALL + 13 <= T_HEAD   ; magia: 68..80

    ASSERT HeadGfx.end - HeadGfx == (T_EHEAD - T_HEAD) * 16
    ASSERT EnemyHeadGfx.end - EnemyHeadGfx == (T_SPRITES_END - T_EHEAD) * 16

SECTION FRAGMENT "Heads", ROM0
    db $FF                      ; fine di HeadPairs

SECTION "Heads code", ROM0

; Ogni frame, dopo aver posato gli sprite: le teste dell'omino e dei mostri
UpdateHeads:
    ld hl, wShadowOAM
    ld de, wShadowOAM + HEAD_OAM * 4
    call .one
    ld hl, wShadowOAM + MON_OAM * 4
    ld b, MON_N
.mon
    push bc
    call .one
    pop bc
    dec b
    jr nz, .mon
    ret
; hl = sprite del corpo, de = sprite della testa; avanzano di 4 tutti e due
.one
    push hl
    ld a, [hl+]
    and a
    jr z, .off                  ; corpo nascosto
    ld c, a
    ld a, [hl+]
    ld b, a
    ld a, [hl+]
    call HeadOf
    jr z, .off
    push af
    ld a, c
    sub 8
    ld [de], a
    inc e
    ld a, b
    ld [de], a
    inc e
    pop af
    ld [de], a
    inc e
    ld a, [hl]                  ; attributi del corpo, ma sempre davanti:
    and ~OAMF_PRI               ; la chioma che sfora copre solo le gambe
    ld [de], a
    inc e
    jr .next
.off
    xor a
    ld [de], a
    ld a, e
    add 4
    ld e, a                     ; (wShadowOAM e' allineata: niente riporto)
.next
    pop hl
    ld a, 4
    rst AddAToHL
    ret

; a = tile del corpo -> a = tile della testa e nz, oppure z. Preserva bc, de, hl.
HeadOf:
    push hl
    push bc
    ld b, a
    ld hl, HeadPairs
.l
    ld a, [hl+]
    cp $FF
    jr z, .no
    cp b
    ld a, [hl+]
    jr nz, .l
    pop bc
    pop hl
    and a
    ret
.no
    xor a
    pop bc
    pop hl
    ret

; --- omino della razza --------------------------------------------------------
; a = razza: copia i suoi 6 corpi (T_MAN..) e le 6 teste (T_HEAD..) da RaceGfx
; (gen_sprites.py). LCD spento. Torna con il banco 1.
LoadRaceGfx::
    ld hl, RaceGfx
    and a
    jr z, .got
    ld de, RACE_BYTES
.m
    add hl, de
    dec a
    jr nz, .m
.got
    call Bank3
    ld de, _VRAM + T_MAN * 16
    ld bc, 6 * 16
    call Memcpy
    ld de, _VRAM + T_HEAD * 16
    ld bc, 6 * 16
    call Memcpy
    jp Bank1

; Scelta della razza (stats.asm, a LCD spento): l'omino della razza scelta, di
; fronte, a destra dei nomi
DEF PREVIEW_X EQU 15            ; colonna
DEF PREVIEW_Y EQU 8             ; riga
RacePreview::
    ld a, [wRace]
    call LoadRaceGfx
    ld hl, wShadowOAM
    ld a, PREVIEW_Y * 8 + 16
    ld [hl+], a
    ld a, PREVIEW_X * 8 + 8
    ld [hl+], a
    ld a, T_MAN
    ld [hl+], a
    ld [hl], 0
    jp UpdateHeads
