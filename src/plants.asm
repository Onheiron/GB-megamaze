; =============================================================================
; plants.asm - piante e funghi: una grafica per stagione, due fotogrammi
; =============================================================================
;
; Le tile delle piante (i muri dei biomi foresta, pineta, deserto, palude,
; neve e funghi, con le loro tile "cima del muro sotto", e l'albero e il
; fungo giganti) stanno nella ROM in tutte e quattro le stagioni, due
; fotogrammi ciascuna (PlantGfx, da gfx/plants.png e gfx/giants.png). In
; VRAM c'e' solo la stagione corrente.
;
; Ogni 32 frame cambia fotogramma, un gruppo per frame (le tre tile di una
; pianta, o le quattro di un gigante) nei frame in cui lampioni e tempesta
; (AnimLights) non scrivono, e solo se la riga corrente lascia il tempo di
; finire nel VBlank. Il cambio di stagione arriva da solo al giro dopo.

DEF PLANT_GROUPS EQU NUM_PLANTS + 2
DEF PLANT_LATE_LY EQU 149   ; dopo questa riga la copia piu' lunga non sta nel VBlank

SECTION "Plant vars", WRAM0
wPlantG:    ds 1
wPlantS:    ds 1            ; stagione (si ricalcola fuori dai frame di copia)
wPlantF:    ds 1            ; fotogramma (0/1)
wPlantN:    ds 1            ; prossimo gruppo da copiare

SECTION "Plant code", ROMX, BANK[1]

; Nel VBlank, dopo AnimLights (che ha gia' fatto avanzare wAnim). Ogni 32
; frame si passa all'altro fotogramma; poi un gruppo per frame, ma solo se
; c'e' ancora tempo nel VBlank (altrimenti si riprova al frame dopo), e mai
; nei frame di lampioni e tempesta.
AnimPlants::
    ld a, [wAnim]
    and 31
    jr nz, .work
    ld a, [wPlantF]
    xor 1
    ld [wPlantF], a
    xor a
    ld [wPlantN], a
    ret
.work
    and 7
    ret z                       ; frame di AnimLights
    ld a, [wPlantN]
    cp PLANT_GROUPS
    jr nc, .idle
    ldh a, [rLY]
    cp 144
    ret c
    cp PLANT_LATE_LY
    ret nc                      ; troppo tardi: al prossimo frame
    ld a, [wPlantF]
    ld c, a
    ld hl, wPlantN
    ld a, [hl]
    inc [hl]
    jr PlantGroup
.idle
    ret nz                      ; stagione gia' ricalcolata
    inc a
    ld [wPlantN], a
    call Season                 ; per il prossimo giro (qui niente VRAM)
    ld [wPlantS], a
    ret

; A LCD spento (LoadGameTiles): tutte le piante della stagione corrente
PlantsAll::
    call Season
    ld [wPlantS], a
    xor a
.l
    push af
    ld a, [wPlantF]
    ld c, a
    pop af
    push af
    call PlantGroup
    pop af
    inc a
    cp PLANT_GROUPS
    jr nz, .l
    ret

; a = gruppo, c = fotogramma (0/1): copia in VRAM le sue tile della stagione
; wPlantS (VRAM: nel VBlank o a LCD spento)
PlantGroup:
    ld [wPlantG], a
    ld a, [wPlantS]
    add a
    add c                       ; stagione * 2 + fotogramma
    add a
    ld hl, PlantSets
    call AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ld a, [wPlantG]
    cp NUM_PLANTS
    jr nc, .giant
    ld e, a
    add a
    add e
    swap a                      ; * 48: tre tile
    call AddAToHL
    ld a, [wPlantG]
    ld de, PlantBiomes
    add e
    ld e, a
    adc d
    sub e
    ld d, a
    ld a, [de]
    swap a                      ; bioma * 16
    add LOW(_VRAM + T_BFLOOR_OV * 16)
    ld e, a
    ld d, HIGH(_VRAM + T_BFLOOR_OV * 16)
    ASSERT LOW(_VRAM + T_BFLOOR_OV * 16) + (NUM_BIOMES - 1) * 16 < 256
    call .copy                  ; pavimento + cima
    call .next
    call .copy                  ; muro
    call .next
    jr .copy                    ; muro + cima
.next
    ld a, e
    add 10 * 16 - 16            ; lo stesso bioma nel gruppo di tile dopo
    ld e, a
    ret nc
    inc d
    ret
.giant
    sub NUM_PLANTS
    swap a
    add a
    add a                       ; * 64
    ld e, a
    ld d, 0
    add hl, de
    ld de, NUM_PLANTS * 48
    add hl, de
    ld de, _BGLO + T_BIGTREE * 16
    ld a, [wPlantG]
    cp NUM_PLANTS
    jr z, .four
    ld de, _BGLO + T_BIGSHROOM * 16
.four
    call .copy
    call .copy
    call .copy
.copy
    REPT 16
    ld a, [hl+]
    ld [de], a
    inc e                       ; dentro una tile: niente riporto
    ENDR
    ld a, e
    and a
    ret nz
    inc d                       ; fine pagina
    ret

PlantSets:
    FOR S, 8
        dw PlantGfx + S * PLANT_SET
    ENDR
