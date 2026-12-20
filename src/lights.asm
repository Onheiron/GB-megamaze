; =============================================================================
; Luci fisse: lampioni, fuochi da campo, pietre sacre, lava
;
; Di notte illuminano un cerchio attorno a se'. Alla fine di RenderScreen si
; piazzano e si dipinge la mappa della luce fissa (wSLit, 32 colonne: 0
; illuminata, 1 penombra, 2 buio); DClass prende il minimo fra questa e il
; cerchio dell'omino. wSLit riusa wVis, che serve solo durante RenderScreen.
;   lampioni  sulla fila in alto della stanza (muro con pavimento sotto):
;             2 in ogni stanza di castello, 1 in circa una stanza su tre
;   fuochi    in ogni radura dove c'e' posto, su una tile con le 8 vicine tutte pavimento
;             (cosi' non chiude mai un passaggio)
;   pietre    quelle non ancora usate brillano un poco
;   lava      la lava si vede sempre, con la penombra attorno
; Lampioni e fuochi tremolano: ogni 16 frame si copia nel VBlank l'altro
; fotogramma sopra la tile in VRAM (16 byte ciascuno).
; =============================================================================

SECTION "Lights", ROM0

DEF TAG_LAMP    EQU $F1
DEF LAMP_P      EQU 85          ; su 256: stanze esterne con un lampione
DEF MAX_LIGHTS  EQU 8
DEF L_LAMP      EQU 0
DEF L_FIRE      EQU 1
DEF L_SHRINE    EQU 2
DEF wSLit EQUS "wVis"

; raggio^2 illuminato, raggio^2 della penombra (al massimo 25: SqTab)
LightRadTab:
    db 5, 10                    ; lampione
    db 10, 18                   ; fuoco
    db 2, 5                     ; pietra sacra

; b, c, a = tipo -> nella lista
AddLight:
    ld e, a
    ld a, [wLightN]
    cp MAX_LIGHTS
    ret nc
    ld d, a
    inc a
    ld [wLightN], a
    ld a, d
    add a
    add d
    ld hl, wLights
    rst AddAToHL
    ld [hl], b
    inc hl
    ld [hl], c
    inc hl
    ld [hl], e
    ret

PlaceLights:
    xor a
    ld [wLightN], a
    ; pietra sacra
    ld a, [wShrineLit]
    and a
    jr z, .noShrine
    ld a, [wChestX]
    ld b, a
    ld a, [wChestY]
    ld c, a
    ld a, L_SHRINE
    call AddLight
.noShrine
    ldh a, [hGX]
    ld c, a
    ldh a, [hGY]
    ld d, a
    ld b, TAG_LAMP
    call SeedRng
    ; lampioni
    call CurCellMask
    and a
    ld a, 2
    jr nz, .want
    rst RstRand
    cp LAMP_P
    ld a, 0
    jr nc, .want
    inc a
.want
    ld [wLampWant], a
    ld a, 12
    ld [wTries], a
.lamp
    ld a, [wLampWant]
    and a
    jr z, .fire
    ld b, MAZE_TW - 4
    rst RstRandMod
    add 2
    ld b, a
    ld c, 0
    call TryLamp
    ld hl, wTries
    dec [hl]
    jr nz, .lamp
.fire
    ; arena dell'Ombra: due fuochi da usare per vederla
    call BossRoomType
    cp 3
    jr nz, .noArena
    ld bc, (5 << 8) | 11
    call TryFire
    ld bc, (13 << 8) | 11
    call TryFire
    jr .paint
.noArena
    ld a, [wHasClear]
    and a
    jr z, .paint
    ld a, 20
    ld [wTries], a
.fireTry
    ld b, MAZE_TW - 4
    rst RstRandMod
    add 2
    ld [wFireX], a
    ld b, MAZE_TH - 4
    rst RstRandMod
    add 2
    ld c, a
    ld a, [wFireX]
    ld b, a
    call TryFire
    jr c, .paint
    ld hl, wTries
    dec [hl]
    jr nz, .fireTry
.paint
    jp BuildStaticLight

; b, c (fila 0): lampione se c'e' un muro con pavimento sotto
TryLamp:
    call ClsAt
    cp TC_WALL
    ret nz
    ld a, [hl]
    cp T_LAMP
    ret z
    dec hl
    ld a, [hl+]
    cp T_LAMP
    ret z
    inc hl
    ld a, [hl-]
    cp T_LAMP
    ret z
    inc c
    call ClsAt
    dec c
    and a                       ; TC_FLOOR
    ret nz
    rst RstBufAddr
    ld [hl], T_LAMP
    ld a, L_LAMP
    call AddLight
    ld hl, wLampWant
    dec [hl]
    ret

; b, c: fuoco se la tile e le 8 vicine sono pavimento. Carry se messo.
TryFire:
    rst RstBufAddr
    ld a, [hl]
    cp T_BRIDGE_H
    ret z                       ; (z: carry spento)
    cp T_BRIDGE_V
    ret z
    push bc
    dec b
    dec c
    ld d, 3
.row
    ld e, 3
.col
    call ClsAt
    and a                       ; TC_FLOOR
    jr nz, .no
    inc b
    dec e
    jr nz, .col
    ld a, b
    sub 3
    ld b, a
    inc c
    dec d
    jr nz, .row
    pop bc
    rst RstBufAddr
    ld [hl], T_FIRE
    ld a, L_FIRE
    call AddLight
    scf
    ret
.no
    pop bc
    and a
    ret

BuildStaticLight:
    ld hl, wSLit
    ld bc, GRID_N
    ld a, 2
    call Memset
    ld a, [wLightN]
    and a
    jr z, .lava
    ldh [hCnt], a
    ld hl, wLights
.light
    ld a, [hl+]
    ld [wLSX], a
    ld a, [hl+]
    ld [wLSY], a
    ld a, [hl+]
    push hl
    add a
    ld hl, LightRadTab
    rst AddAToHL
    ld a, [hl+]
    ld [wLSLit], a
    ld a, [hl]
    ld [wLSPen], a
    call PaintLight
    pop hl
    ld hl, hCnt
    dec [hl]
    ldh a, [hCnt]
    and a
    jr z, .lava
    ; (hl e' stato riusato: lo si ricalcola)
    ld a, [wLightN]
    sub [hl]                    ; luci gia' fatte
    ld d, a
    add a
    add d
    ld hl, wLights
    rst AddAToHL
    jr .light
.lava
    ld a, [wHasLake]
    and a
    ret z
    ld c, 0
.lrow
    ld b, 0
.lcol
    call ClsAt
    cp TC_LAVA
    jr nz, .lnext
    ld a, 0
    call .set
    ld a, 1
    dec b
    call .setIn
    inc b
    inc b
    call .setIn
    dec b
    dec c
    call .setIn
    inc c
    inc c
    call .setIn
    dec c
.lnext
    inc b
    ld a, b
    cp MAZE_TW
    jr nz, .lcol
    inc c
    ld a, c
    cp MAZE_TH
    jr nz, .lrow
    ret
; a = classe per (b, c) se dentro la stanza
.setIn
    push af
    ld a, b
    cp MAZE_TW
    jr nc, .out
    ld a, c
    cp MAZE_TH
    jr nc, .out
    pop af
.set
    ld e, a
    call SLitAddr
    ld a, e
    cp [hl]
    ret nc
    ld [hl], a
    ret
.out
    pop af
    ret

; b, c -> hl = &wSLit[c * 32 + b]. Usa a.
SLitAddr:
    ld l, c
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, l
    add b
    ld l, a
    push de
    ld de, wSLit
    add hl, de
    pop de
    ret

; Dipinge una luce (wLSX/Y, soglie wLSLit/Pen) in wSLit
PaintLight:
    ld a, [wLSY]
    sub 5
    jr nc, .y0
    xor a
.y0
    ld c, a
.row
    ld a, [wLSX]
    sub 5
    jr nc, .x0
    xor a
.x0
    ld b, a
.col
    ; d^2
    ld a, [wLSX]
    sub b
    jr nc, .dx
    cpl
    inc a
.dx
    ld hl, SqTab
    rst AddAToHL
    ld e, [hl]
    ld a, [wLSY]
    sub c
    jr nc, .dy
    cpl
    inc a
.dy
    ld hl, SqTab
    rst AddAToHL
    ld a, [hl]
    add e
    ld e, a
    ld a, [wLSLit]
    cp e
    ld a, 0
    jr nc, .put
    ld a, [wLSPen]
    cp e
    ld a, 1
    jr nc, .put
    ld a, 2
.put
    ld e, a
    call SLitAddr
    ld a, e
    cp [hl]
    jr nc, .skip
    ld [hl], a
.skip
    ; colonna successiva: fino a x + 5, dentro la stanza
    ld a, [wLSX]
    add 5
    cp b
    jr z, .rowEnd
    inc b
    ld a, b
    cp MAZE_TW
    jr c, .col
.rowEnd
    ld a, [wLSY]
    add 5
    cp c
    ret z
    inc c
    ld a, c
    cp MAZE_TH
    jr c, .row
    ret

; Nel VBlank: ogni 16 frame il fotogramma dell'altro tipo di fiamma
AnimLights:
    ld hl, wAnim
    inc [hl]
    ld a, [hl]
    and 15
    jr z, .lights
    cp 8
    ret nz
    ; a meta' strada: la tempesta di sabbia (terrain.asm) cambia fotogramma
    ld a, [hl]
    and 16
    ld hl, GameTilesB + (T_THAZE - T_GAME_B) * 16
    jr z, .haze
    ld hl, GameTilesB + (T_THAZEB - T_GAME_B) * 16
.haze
    ld de, _BGLO + T_THAZE * 16
    jr .copy
.lights
    ld a, [hl]
    and 16                      ; 0 o 16: primo o secondo fotogramma
    push af
    ld hl, GameTilesB + (T_LAMP - T_GAME_B) * 16
    rst AddAToHL
    ld de, _BGLO + T_LAMP * 16
    call .copy
    pop af
    ld hl, GameTilesB + (T_FIRE - T_GAME_B) * 16
    rst AddAToHL
    ld de, _BGLO + T_FIRE * 16
.copy
    ld bc, 1 << 8
    jp CopyTilesB3              ; (la grafica sta nel banco 3)

SECTION "Light vars", WRAM0
wLights:   ds MAX_LIGHTS * 3
wLightN:   ds 1
wLampWant: ds 1
wTries:    ds 1
wFireX:    ds 1
wLSX:      ds 1
wLSY:      ds 1
wLSLit:    ds 1
wLSPen:    ds 1
wAnim:     ds 1
