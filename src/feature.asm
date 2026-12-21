; =============================================================================
; feature.asm - elementi grandi: laghi (acqua o lava), radure, alberi giganti
; =============================================================================
;
; Laghi e radure sono macchie definite sulle coordinate GLOBALI delle tile,
; come i biomi: una macchia che attraversa il bordo fra due stanze esce
; uguale da entrambe le parti.
;
; Il mondo e' diviso in celle di 2x2 stanze (38x34 tile). Ogni cella, con
; probabilita' FEAT_P/256, ha una macchia: un'unione di due dischi di raggio
; casuale, con il bordo reso irregolare da un hash delle coordinate globali.
; Una macchia e' una radura (i muri spariscono) o un lago (tutto diventa
; acqua; lava nel bioma vulcano). Dove due macchie si sovrappongono vince il
; lago: la regola non dipende dall'ordine, quindi e' la stessa in ogni stanza.
;
; Connettivita'. Il labirinto di partenza e' connesso; le radure aggiungono
; solo passaggi. I laghi invece possono spezzarlo, quindi dopo averli disegnati
; RepairBridges cerca le parti della stanza non raggiungibili e le ricollega
; con il ponte piu' corto attraverso l'acqua (una visita in ampiezza).
; Restano sempre fuori dalle macchie:
;   - le stanze di castello e il bordo verso un castello (cancelli intatti);
;   - le tile d'angolo;
;   - i varchi sul bordo: restano pavimento, e i ponti li raggiungono.
; I ponti non si costruiscono mai sul bordo della stanza: li' l'acqua deve
; essere uguale nelle due stanze vicine.
;
; Gli alberi giganti (2x2 tile) stanno nelle radure; ognuno si tiene solo se
; la stanza resta connessa.

DEF TAG_FEAT    EQU $C7
DEF TAG_TREE    EQU $D9
DEF FCELL_W     EQU 2 * MAZE_TW     ; 38
DEF FCELL_H     EQU 2 * MAZE_TH     ; 34
DEF FCELLS      EQU 50              ; celle per lato
DEF FEAT_P      EQU 100
DEF F_NONE      EQU 0
DEF F_CLEAR     EQU 1
DEF F_LAKE      EQU 2
DEF FOFS        EQU 32              ; offset delle coordinate relative
DEF FREACH      EQU 11              ; distanza massima di una tile dal centro
DEF MAX_BLOBS   EQU 4
DEF BLOB_SIZE   EQU 7               ; tipo, c1x, c1y, r1^2, c2x, c2y, r2^2
DEF BIOME_FUNGHI  EQU 6
DEF BIOME_VULCANO EQU 7
DEF TREE_TRIES  EQU 4
DEF GRID_N      EQU BUF_W * BUF_ROWS ; 576
DEF DISC_EXT    EQU 6               ; raggio massimo di un disco, rumore compreso

; Misurata: in gioco (generazione delle stanze, boss, menu) la pila non scende
; sotto i 100 byte; 256 lasciano margine.
SECTION "Stack", WRAMX[$DF00]
    ds $100                 ; pila del gioco (sp = $E000) e dei test

SECTION "Feature work", WRAMX
wFeat::     ds 19 * 32              ; macchie, con un bordo di una tile attorno
wClsPre:    ds 32                   ; classi delle tile (TC_*) con righe di guardia
wCls:       ds GRID_N
wClsPost:   ds 32
wVis::      ds GRID_N
wQueue:     ds 2 * GRID_N

SECTION "Feature vars", WRAM0
wBlobs:     ds MAX_BLOBS * BLOB_SIZE
wBlobN:     ds 1
wX0:        ds 2                    ; origine globale della stanza, in tile
wY0:        ds 2
wFCX:       ds 1
wFCY:       ds 1
wFCX0:      ds 1
wFCX1:      ds 1
wFCY1:      ds 1
wFType:     ds 1
wFR:        ds 6                    ; ox, oy, r1, d2x, d2y, r2
wFSide:     ds 1                    ; lati verso un castello (N=1 E=2 S=4 W=8)
wFVal:      ds 1
wFH:        ds 1
wQHead:     ds 2
wQTail:     ds 2
wBTries:    ds 1
wBTrees:    ds 1
wBSave:     ds 4
wDCX:       ds 1
wDCY:       ds 1
wDR2:       ds 1
wDX0:       ds 1
wDX1:       ds 1
wDY1:       ds 1
wDDY2:      ds 1
wNoise:     ds 19 * 32
wFound:     ds 1
wMark:      ds 1
wHasLake:   ds 1
wHasClear:  ds 1
wTarget:    ds 2

SECTION "Feature code", ROMX, BANK[2]
; Nel banco 2 con la musica (Far2 in main.asm): queste routine chiamano solo
; ROM0, e nessuna che rimetta il banco 1 (niente grafica dal banco 3).

; Prima passata, sul labirinto grezzo: macchie della stanza e loro pittura
FeaturesRaw::
    call FindFeatures
    jp ApplyFeatures

; Seconda passata, dopo i biomi: rive, ponti, alberi giganti
FeaturesLate::
    call AutotileWater
    call RepairBridges
    jp PlaceGiantTrees


SqTable:
FOR I, DISC_EXT + 3
    db I * I
ENDR

; hl / c -> a (quoziente, < 256), per sottrazioni ripetute
DivHL8:
    ld b, 0
.l
    ld a, l
    sub c
    ld l, a
    ld a, h
    sbc 0
    ld h, a
    jr c, .done
    inc b
    jr .l
.done
    ld a, b
    ret

; -----------------------------------------------------------------------------
; Macchie che possono toccare la stanza (hGX, hGY) -> wBlobs, poi wFeat
; -----------------------------------------------------------------------------
FindFeatures::
    xor a
    ld [wBlobN], a
    ldh a, [hGX]
    ld b, MAZE_TW
    call Mul8
    ld a, l
    ld [wX0], a
    ld a, h
    ld [wX0+1], a
    ldh a, [hGY]
    ld b, MAZE_TH
    call Mul8
    ld a, l
    ld [wY0], a
    ld a, h
    ld [wY0+1], a
    ; celle in x: (X0 - FREACH) / 38 .. (X0 + 18 + FREACH) / 38
    ld a, [wX0]
    ld l, a
    ld a, [wX0+1]
    ld h, a
    push hl
    ld de, -FREACH
    add hl, de
    jr c, .x0ok             ; X0 >= FREACH
    ld hl, 0
.x0ok
    ld c, FCELL_W
    call DivHL8
    ld [wFCX0], a
    pop hl
    ld de, MAZE_TW - 1 + FREACH
    add hl, de
    ld c, FCELL_W
    call DivHL8
    cp FCELLS
    jr c, .x1ok
    ld a, FCELLS - 1
.x1ok
    ld [wFCX1], a
    ; celle in y
    ld a, [wY0]
    ld l, a
    ld a, [wY0+1]
    ld h, a
    push hl
    ld de, -FREACH
    add hl, de
    jr c, .y0ok
    ld hl, 0
.y0ok
    ld c, FCELL_H
    call DivHL8
    ld [wFCY], a
    pop hl
    ld de, MAZE_TH - 1 + FREACH
    add hl, de
    ld c, FCELL_H
    call DivHL8
    cp FCELLS
    jr c, .y1ok
    ld a, FCELLS - 1
.y1ok
    ld [wFCY1], a
.cy
    ld a, [wFCX0]
    ld [wFCX], a
.cx
    call TryBlob
    ld hl, wFCX
    ld a, [wFCX1]
    cp [hl]
    jr z, .cxEnd
    inc [hl]
    jr .cx
.cxEnd
    ld hl, wFCY
    ld a, [wFCY1]
    cp [hl]
    jp z, BuildFeatMap
    inc [hl]
    jr .cy

; Macchia della cella (wFCX, wFCY), se esiste e tocca la stanza
TryBlob:
    ld a, [wFCX]
    ld c, a
    ld a, [wFCY]
    ld d, a
    ld b, TAG_FEAT
    call SeedRng
    rst RstRand
    cp FEAT_P
    ret nc
    rst RstRand
    and 1
    inc a
    ld [wFType], a
    ld hl, wFR
    ld b, FCELL_W
    rst RstRandMod
    ld [hl+], a             ; ox
    ld b, FCELL_H
    rst RstRandMod
    ld [hl+], a             ; oy
    ld b, 4
    rst RstRandMod
    add 3
    ld [hl+], a             ; r1 = 3..6
    ld b, 9
    rst RstRandMod
    ld [hl+], a             ; d2x
    ld b, 9
    rst RstRandMod
    ld [hl+], a             ; d2y
    ld b, 4
    rst RstRandMod
    add 2
    ld [hl], a              ; r2 = 2..5
    ; relx = cx * 38 + ox - X0 + FREACH, deve stare in 0 .. 18 + 2*FREACH
    ld a, [wFCX]
    ld b, FCELL_W
    call Mul8
    ld a, [wFR]
    rst AddAToHL
    ld a, [wX0]
    ld e, a
    ld a, [wX0+1]
    ld d, a
    ld a, l
    sub e
    ld l, a
    ld a, h
    sbc d
    ld h, a
    ld de, FREACH
    add hl, de
    ld a, h
    and a
    ret nz
    ld a, l
    cp MAZE_TW + 2 * FREACH
    ret nc
    add FOFS - FREACH
    ldh [hFX], a             ; c1x + FOFS
    ; rely
    ld a, [wFCY]
    ld b, FCELL_H
    call Mul8
    ld a, [wFR+1]
    rst AddAToHL
    ld a, [wY0]
    ld e, a
    ld a, [wY0+1]
    ld d, a
    ld a, l
    sub e
    ld l, a
    ld a, h
    sbc d
    ld h, a
    ld de, FREACH
    add hl, de
    ld a, h
    and a
    ret nz
    ld a, l
    cp MAZE_TH + 2 * FREACH
    ret nc
    add FOFS - FREACH
    ldh [hFY], a
    ; salva la macchia
    ld a, [wBlobN]
    cp MAX_BLOBS
    ret nc
    ld c, a
    inc a
    ld [wBlobN], a
    ld a, c
    add a
    add a
    add a
    sub c                   ; * 7
    ld hl, wBlobs
    rst AddAToHL
    ld a, [wFType]
    ld [hl+], a
    ldh a, [hFX]
    ld [hl+], a
    ldh a, [hFY]
    ld [hl+], a
    ld a, [wFR+2]
    ld e, a
    call Square
    ld [hl+], a
    ld a, [wFR+3]
    ld b, a
    ldh a, [hFX]
    add b
    sub 4
    ld [hl+], a
    ld a, [wFR+4]
    ld b, a
    ldh a, [hFY]
    add b
    sub 4
    ld [hl+], a
    ld a, [wFR+5]
    call Square
    ld [hl], a
    ret

; a = a * a (a < 16)
Square:
    ld b, a
    ld c, a
    xor a
.l
    add c
    dec b
    jr nz, .l
    ret

; wFeat[(y+1)*32 + x+1] per x = -1..19, y = -1..17. Ogni disco si dipinge solo
; nel suo riquadro (raggio massimo 6, rumore compreso).
DEF PX_LO EQU FOFS - 1              ; coordinata della prima colonna/riga
DEF PX_HI EQU FOFS + MAZE_TW        ; ultima colonna (x = 19)
DEF PY_HI EQU FOFS + MAZE_TH        ; ultima riga (y = 17)

BuildFeatMap:
    ld hl, wFeat
    ld bc, 19 * 32
    xor a
    call Memset
    ld a, [wBlobN]
    and a
    ret z
    ; rumore del bordo: hash delle coordinate globali basse, per ogni tile
    ld de, wNoise
    xor a
    ldh [hFY], a
.nrow
    xor a
    ldh [hFX], a
.ncol
    ld a, [wX0]
    ld b, a
    ldh a, [hFX]
    add b
    dec a
    ld l, a
    ld h, HIGH(PermTable)
    ld b, [hl]
    ld a, [wY0]
    ld c, a
    ldh a, [hFY]
    add c
    dec a
    add b
    ld l, a
    ld a, [hl]
    and 3
    ld [de], a
    inc de
    ld hl, hFX
    inc [hl]
    ld a, [hl]
    cp MAZE_TW + 2
    jr nz, .ncol
    ld a, e
    add 32 - (MAZE_TW + 2)
    ld e, a
    jr nc, .nnc
    inc d
.nnc
    ld hl, hFY
    inc [hl]
    ld a, [hl]
    cp MAZE_TH + 2
    jr nz, .nrow
    ; dischi
    ld hl, wBlobs
    ld a, [wBlobN]
.blob
    push af
    ld a, [hl+]
    ld [wFType], a
    call PaintDisc
    call PaintDisc
    pop af
    dec a
    jr nz, .blob
    ret

; hl -> (cx, cy, r^2): dipinge il disco in wFeat (max con wFType). hl += 3
PaintDisc:
    ld a, [hl+]
    ld [wDCX], a
    ld a, [hl+]
    ld [wDCY], a
    ld a, [hl+]
    ld [wDR2], a
    push hl
    ; colonne: max(cx - 6, PX_LO) .. min(cx + 6, PX_HI)
    ld a, [wDCX]
    sub DISC_EXT
    cp PX_LO
    jr nc, .x0
    ld a, PX_LO
.x0
    ld [wDX0], a
    ld a, [wDCX]
    add DISC_EXT
    cp PX_HI + 1
    jr c, .x1
    ld a, PX_HI
.x1
    ld [wDX1], a
    ld a, [wDX0]
    ld b, a
    ld a, [wDX1]
    cp b
    jp c, .out
    ; righe
    ld a, [wDCY]
    sub DISC_EXT
    cp PX_LO
    jr nc, .y0
    ld a, PX_LO
.y0
    ldh [hFY], a
    ld a, [wDCY]
    add DISC_EXT
    cp PY_HI + 1
    jr c, .y1
    ld a, PY_HI
.y1
    ld [wDY1], a
    ld b, a
    ldh a, [hFY]
    cp b
    jr z, .row
    jr nc, .out
.row
    ; dy^2
    ldh a, [hFY]
    ld hl, wDCY
    sub [hl]
    jr nc, .dyp
    cpl
    inc a
.dyp
    ld hl, SqTable
    rst AddAToHL
    ld a, [hl]
    ld [wDDY2], a
    ; puntatori in wFeat e wNoise per (wDX0, hFY)
    ldh a, [hFY]
    sub PX_LO
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, [wDX0]
    sub PX_LO
    rst AddAToHL
    ld d, h
    ld e, l
    ld bc, wNoise
    add hl, bc
    push hl
    ld hl, wFeat
    add hl, de
    pop de                  ; de = rumore, hl = macchia
    ld a, [wDX0]
    ld c, a
.col
    ; d^2 = dx^2 + dy^2 < r^2 + rumore ?
    ld a, c
    ld b, a
    ld a, [wDCX]
    sub b
    jr nc, .dxp
    cpl
    inc a
.dxp
    push hl
    ld hl, SqTable
    rst AddAToHL
    ld a, [wDDY2]
    add [hl]
    ld b, a                 ; d^2
    ld a, [wDR2]
    ld h, d
    ld l, e
    add [hl]                ; soglia
    pop hl
    cp b
    jr c, .no
    jr z, .no
    ld a, [wFType]
    cp [hl]
    jr c, .no
    ld [hl], a
.no
    inc hl
    inc de
    ld a, [wDX1]
    cp c
    jr z, .rowEnd
    inc c
    jr .col
.rowEnd
    ld a, [wDY1]
    ld b, a
    ldh a, [hFY]
    cp b
    jr z, .out
    inc a
    ldh [hFY], a
    jr .row
.out
    pop hl
    ret

; -----------------------------------------------------------------------------
; Applica le macchie al labirinto grezzo (RAW_WALL / T_FLOOR) in wBGBuf
; -----------------------------------------------------------------------------
ApplyFeatures::
    xor a
    ld [wHasLake], a
    ld [wHasClear], a
    ; niente macchie nei castelli (si parte nel primo: la stanza (0,0) non
    ; ha niente di speciale, e le sue macchie devono combaciare coi vicini)
    call CurCellMask
    and a
    jr z, .notCastle
    ld hl, wFeat
    ld bc, 19 * 32
    xor a
    jp Memset
.notCastle
    ; lati verso stanze di castello
    ldh a, [hGX]
    ld b, a
    ldh a, [hGY]
    ld c, a
    ld e, 0                 ; bit dei lati
    dec c
    call CastleAt
    inc c
    inc a
    jr z, .noN
    set 0, e
.noN
    inc b
    call CastleAt
    dec b
    inc a
    jr z, .noE
    set 1, e
.noE
    inc c
    call CastleAt
    dec c
    inc a
    jr z, .noS
    set 2, e
.noS
    dec b
    call CastleAt
    inc b
    inc a
    jr z, .noW
    set 3, e
.noW
    ld a, e
    ld [wFSide], a
    ; tile per tile
    ld hl, wBGBuf
    ld de, wFeat + 32 + 1
    xor a
    ldh [hFY], a
.row
    xor a
    ldh [hFX], a
.col
    ld a, [de]
    and a
    jr z, .next
    ld [wFVal], a
    call BorderSide         ; a = lati del bordo su cui sta la tile
    and a
    jr nz, .border
    ; vicino a un lato verso un castello niente macchie: il corridoio di
    ; ghiaccio davanti al cancello deve restare chiuso verso l'interno
    call NearSide
    ld b, a
    ld a, [wFSide]
    and b
    jr z, .apply
    jr .next
.border
    ; bordo: mai negli angoli, mai verso un castello, mai sui varchi
    ld b, a
    and b
    dec a
    and b
    jr nz, .next            ; due lati: angolo
    ld a, [wFSide]
    and b
    jr nz, .next
    ld a, [hl]
    cp T_FLOOR
    jr z, .next
    ; la tile gemella oltre il bordo (nella stanza vicina) ha lo stesso esito:
    ; vale il minimo delle due macchie, che entrambe le stanze conoscono
    push hl
    ld h, d
    ld l, e
    bit 0, b
    jr z, .notN
    ld bc, -32
    jr .twin
.notN
    bit 2, b
    jr z, .notS
    ld bc, 32
    jr .twin
.notS
    bit 3, b
    jr z, .notW
    ld bc, -1
    jr .twin
.notW
    ld bc, 1
.twin
    add hl, bc
    ld a, [wFVal]
    cp [hl]
    jr c, .minOk
    ld a, [hl]
.minOk
    pop hl
    ; sul bordo solo i laghi: una radura aprirebbe un varco che dall'interno
    ; potrebbe non portare da nessuna parte
    cp F_LAKE
    jr nz, .next
    ld [wFVal], a
.apply
    ld a, 1
    ld b, a
    ld a, [wFVal]
    cp F_CLEAR
    jr nz, .lake
    ld a, b
    ld [wHasClear], a
    ld a, T_FLOOR
    jr .put
.lake
    ld a, b
    ld [wHasLake], a
    ld a, RAW_WATER
.put
    ld [hl], a
.next
    inc hl
    inc de
    ldh a, [hFX]
    inc a
    ldh [hFX], a
    cp MAZE_TW
    jr nz, .col
    ld a, l
    add BUF_W - MAZE_TW
    ld l, a
    jr nc, .nc1
    inc h
.nc1
    ld a, e
    add 32 - MAZE_TW
    ld e, a
    jr nc, .nc2
    inc d
.nc2
    ldh a, [hFY]
    inc a
    ldh [hFY], a
    cp MAZE_TH
    jp nz, .row
    ret

; (hFX, hFY) -> a = lati della stanza su cui sta la tile (N=1 E=2 S=4 W=8)
; -> a = lati (N=1 E=2 S=4 W=8) a meno di 3 tile dalla tile (hFX, hFY)
NearSide:
    ld b, 0
    ldh a, [hFY]
    cp 3
    jr nc, .s
    set 0, b
.s
    cp MAZE_TH - 3
    jr c, .w
    set 2, b
.w
    ldh a, [hFX]
    cp 3
    jr nc, .e
    set 3, b
.e
    cp MAZE_TW - 3
    jr c, .done
    set 1, b
.done
    ld a, b
    ret

BorderSide:
    ld b, 0
    ldh a, [hFY]
    and a
    jr nz, .s
    set 0, b
.s
    cp MAZE_TH - 1
    jr nz, .w
    set 2, b
.w
    ldh a, [hFX]
    and a
    jr nz, .e
    set 3, b
.e
    cp MAZE_TW - 1
    jr nz, .done
    set 1, b
.done
    ld a, b
    ret

; -----------------------------------------------------------------------------
; Acqua grezza -> tile d'acqua (o lava) con la riva sui lati giusti.
; Dopo la conversione dei biomi (serve wBiome).
; -----------------------------------------------------------------------------
AutotileWater::
    ld hl, wBGBuf
    xor a
    ldh [hFY], a
.row
    xor a
    ldh [hFX], a
.col
    ld a, [hl]
    cp RAW_WATER
    jp nz, .next
    ld c, 0                 ; lati con la riva
    ; N
    push hl
    ldh a, [hFY]
    and a
    jr z, .nOut
    ld de, -BUF_W
    add hl, de
    call IsWaterTile
    jr .nDone
.nOut
    ldh a, [hFX]
    inc a                   ; wFeat riga 0 (y = -1), colonna x+1
    ld e, a
    ld d, 0
    call FeatIsLake
.nDone
    pop hl
    jr c, .n1
    set 0, c
.n1
    ; S
    push hl
    ldh a, [hFY]
    cp MAZE_TH - 1
    jr z, .sOut
    ld de, BUF_W
    add hl, de
    call IsWaterTile
    jr .sDone
.sOut
    ldh a, [hFX]
    inc a
    ld e, a
    ld d, MAZE_TH + 1
    call FeatIsLake
.sDone
    pop hl
    jr c, .s1
    set 2, c
.s1
    ; W
    push hl
    ldh a, [hFX]
    and a
    jr z, .wOut
    dec hl
    call IsWaterTile
    jr .wDone
.wOut
    ld e, 0
    ldh a, [hFY]
    inc a
    ld d, a
    call FeatIsLake
.wDone
    pop hl
    jr c, .w1
    set 3, c
.w1
    ; E
    push hl
    ldh a, [hFX]
    cp MAZE_TW - 1
    jr z, .eOut
    inc hl
    call IsWaterTile
    jr .eDone
.eOut
    ld e, MAZE_TW + 1
    ldh a, [hFY]
    inc a
    ld d, a
    call FeatIsLake
.eDone
    pop hl
    jr c, .e1
    set 1, c
.e1
    ; acqua o lava, secondo il bioma della tile
    push hl
    ld de, wBGBuf
    ld a, l
    sub e
    ld e, a
    ld a, h
    sbc d
    ld d, a                 ; de = indice nel buffer
    ld hl, wBiome
    add hl, de
    ld a, [hl]
    pop hl
    cp BIOME_VULCANO
    ld a, T_WATER
    jr nz, .wt
    ; lava, tranne sul bordo: la tile gemella nella stanza vicina puo' stare
    ; in un altro bioma, e le due devono essere uguali
    ldh a, [hFX]
    and a
    jr z, .border
    cp MAZE_TW - 1
    jr z, .border
    ldh a, [hFY]
    and a
    jr z, .border
    cp MAZE_TH - 1
    jr z, .border
    ld a, T_LAVA
    jr .wt
.border
    ld a, T_WATER
.wt
    add c
    ld [hl], a
.next
    inc hl
    ldh a, [hFX]
    inc a
    ldh [hFX], a
    cp MAZE_TW
    jp nz, .col
    ld a, l
    add BUF_W - MAZE_TW
    ld l, a
    jr nc, .nc
    inc h
.nc
    ldh a, [hFY]
    inc a
    ldh [hFY], a
    cp MAZE_TH
    jp nz, .row
    ret

; carry se [hl] e' acqua o lava (grezza o gia' convertita)
IsWaterTile:
    ld a, [hl]
    rst TileClass
    cp TC_WATER
    ccf
    ret

; e = colonna, d = riga in wFeat -> carry se e' lago
FeatIsLake:
    push hl
    ld l, d
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld d, 0
    add hl, de
    ld de, wFeat
    add hl, de
    ld a, [hl]
    pop hl
    cp F_LAKE
    ccf
    ret

; -----------------------------------------------------------------------------
; Visite in ampiezza sulla griglia della stanza (indici 0..575, passo 32)
; -----------------------------------------------------------------------------

; wCls = tipo di ogni tile per le visite: K_WALK (pavimento, ponte, cancello
; aperto o chiuso), K_WATER (acqua o lava), K_BLOCK (il resto). L'acqua sul
; bordo della stanza conta come bloccata: li' non si costruiscono ponti.
DEF K_WALK  EQU 0
DEF K_WATER EQU 1
DEF K_BLOCK EQU 2
; In wVis: 0 libera, 1 parte principale, 2..5 acqua (codice di provenienza),
; 6 parte isolata che si sta ricollegando, 7 parte irraggiungibile.
DEF V_MAIN  EQU 1
DEF V_ISLE  EQU 6
DEF V_LOST  EQU 7

DEF VOFS EQUS "(wVis - wCls)"
DEF BOFS EQUS "(wBGBuf - wCls)"

BuildCls:
    ld hl, wClsPre
    ld bc, 32
    ld a, K_BLOCK
    call Memset
    ld hl, wCls + MAZE_TH * BUF_W
    ld bc, (BUF_ROWS - MAZE_TH) * BUF_W + 32
    ld a, K_BLOCK
    call Memset
    ld hl, wBGBuf
    ld de, wCls
    ld b, MAZE_TH * BUF_W / 4
.l
    REPT 4
    ld a, [hl+]
    push hl
    ld h, HIGH(TileKindTable)
    ld l, a
    ld a, [hl]
    pop hl
    ld [de], a
    inc de
    ENDR
    dec b
    jr nz, .l
    ; bordi: acqua -> bloccata
    ld hl, wCls
    ld de, 1
    ld b, MAZE_TW
    call .line
    ld hl, wCls + (MAZE_TH - 1) * BUF_W
    ld b, MAZE_TW
    call .line
    ld hl, wCls
    ld de, BUF_W
    ld b, MAZE_TH
    call .line
    ld hl, wCls + MAZE_TW - 1
    ld b, MAZE_TH
.line
    ld a, [hl]
    cp K_WATER
    jr nz, .ok
    ld [hl], K_BLOCK
.ok
    add hl, de
    dec b
    jr nz, .line
    ret

ClearVis:
    ld hl, wVis
    ld bc, GRID_N
    xor a
    jp Memset

QReset:
    ld a, LOW(wQueue)
    ld [wQHead], a
    ld [wQTail], a
    ld a, HIGH(wQueue)
    ld [wQHead+1], a
    ld [wQTail+1], a
    ret

; hl -> in coda. Usa a, bc.
QPush:
    ld a, [wQTail]
    ld c, a
    ld a, [wQTail+1]
    ld b, a
    ld a, l
    ld [bc], a
    inc bc
    ld a, h
    ld [bc], a
    inc bc
    ld a, c
    ld [wQTail], a
    ld a, b
    ld [wQTail+1], a
    ret

; -> de; z se la coda e' vuota. Usa a, hl.
QPop:
    ld a, [wQHead]
    ld l, a
    ld a, [wQHead+1]
    ld h, a
    ld a, [wQTail]
    cp l
    jr nz, .ok
    ld a, [wQTail+1]
    cp h
    ret z
.ok
    ld a, [hl+]
    ld e, a
    ld a, [hl+]
    ld d, a
    ld a, l
    ld [wQHead], a
    ld a, h
    ld [wQHead+1], a
    or 1
    ret

; Visita da de (puntatore in wCls): wVis = wMark sulle tile calpestabili
; ancora libere raggiungibili. Non azzera wVis; le tile visitate restano
; in coda (da wQueue in poi).
Flood:
    call QReset
    ld h, d
    ld l, e
    call FloodVisit
.pop
    call QPop
    ret z
    ld h, d
    ld l, e
    dec hl
    call FloodTry
    ld h, d
    ld l, e
    inc hl
    call FloodTry
    ld hl, -BUF_W
    add hl, de
    call FloodTry
    ld hl, BUF_W
    add hl, de
    call FloodTry
    jr .pop

; hl = &wCls[n]: se calpestabile e libera la visita
FloodTry:
    ld a, [hl]
    and a                   ; K_WALK
    ret nz
    push hl
    ld bc, VOFS
    add hl, bc
    ld a, [hl]
    and a
    jr nz, .no
    ld a, [wMark]
    ld [hl], a
    pop hl
    jp QPush
.no
    pop hl
    ret

FloodVisit:
    push hl
    ld bc, VOFS
    add hl, bc
    ld a, [wMark]
    ld [hl], a
    pop hl
    jp QPush

; de = puntatore alla prima tile calpestabile (carry se non ce ne sono)
FirstWalk:
    ld de, wCls
.l
    ld a, [de]
    and a
    ret z
    inc de
    ld a, e
    cp LOW(wCls + GRID_N)
    jr nz, .l
    ld a, d
    cp HIGH(wCls + GRID_N)
    jr nz, .l
    scf
    ret

; de = una tile calpestabile libera (nz se trovata)
FindUnvisited:
    ld hl, wCls
    ld de, wVis
.l
    ld a, [hl+]
    and a
    jr nz, .n
    ld a, [de]
    and a
    jr nz, .n
    dec hl
    ld d, h
    ld e, l
    or 1
    ret
.n
    inc de
    ld a, l
    cp LOW(wCls + GRID_N)
    jr nz, .l
    ld a, h
    cp HIGH(wCls + GRID_N)
    jr nz, .l
    xor a
    ret

; nz se la stanza (secondo wCls) e' tutta connessa
CheckConnected:
    call ClearVis
    call FirstWalk
    jr c, .yes
    ld a, V_MAIN
    ld [wMark], a
    call Flood
    call FindUnvisited
    jr nz, .no
.yes
    or 1
    ret
.no
    xor a
    ret

; Ricollega la stanza con ponti sull'acqua. Lascia wCls aggiornato.
RepairBridges::
    ld a, [wHasLake]
    and a
    ret z                   ; senza laghi la stanza e' quella di Eller: connessa
    call BuildCls
    call ClearVis
    call FirstWalk
    ret c
    ld a, V_MAIN
    ld [wMark], a
    call Flood
    ld a, 32                ; al massimo 32 ponti
.again
    push af
    call FindUnvisited
    jr z, .done
    call BridgeOnce
    pop af
    dec a
    jr nz, .again
    ret
.done
    pop af
    ret

; de = una tile della parte isolata. La visita (V_ISLE), poi cerca in ampiezza
; attraverso l'acqua la parte principale e costruisce il ponte.
BridgeOnce:
    ld a, V_ISLE
    ld [wMark], a
    call Flood              ; in coda restano le tile della parte isolata
    ld a, LOW(wQueue)
    ld [wQHead], a
    ld a, HIGH(wQueue)
    ld [wQHead+1], a
    xor a
    ld [wFound], a
.pop
    call QPop
    jr z, .lost
    ld h, d
    ld l, e
    dec hl
    ld a, 2
    call WaterTry
    ld h, d
    ld l, e
    inc hl
    ld a, 3
    call WaterTry
    ld hl, -BUF_W
    add hl, de
    ld a, 4
    call WaterTry
    ld hl, BUF_W
    add hl, de
    ld a, 5
    call WaterTry
    ld a, [wFound]
    and a
    jr z, .pop
    call Backtrack          ; de = ultima tile del cammino
    ; unita alla principale -> V_MAIN; unita a un'altra isola -> di nuovo
    ; libera, cosi' la prossima visita le prende insieme
    ld a, [wFound]
    dec a
    ld b, V_MAIN
    jr z, Relabel
    ld b, 0
    jr Relabel
.lost
    ld b, V_LOST            ; non dovrebbe succedere: la si lascia stare
    ; fall-through

; wVis: V_ISLE -> b, codici dell'acqua -> 0
Relabel:
    ld hl, wVis
.l
    ld a, [hl]
    cp V_ISLE
    jr nz, .w
    ld [hl], b
    jr .n
.w
    cp 2
    jr c, .n
    cp V_ISLE
    jr nc, .n
    ld [hl], 0
.n
    inc hl
    ld a, l
    cp LOW(wVis + GRID_N)
    jr nz, .l
    ld a, h
    cp HIGH(wVis + GRID_N)
    jr nz, .l
    ret

; hl = &wCls[n], a = codice di provenienza (2..5), de = tile corrente
WaterTry:
    ld b, a
    ld a, [wFound]
    and a
    ret nz
    ld a, [hl]
    ld c, a                 ; tipo
    ld a, l
    add LOW(VOFS)
    ld l, a
    ld a, h
    adc HIGH(VOFS)
    ld h, a                 ; hl = &wVis[n]
    ld a, c
    cp K_WATER
    jr nz, .land
    ld a, [hl]
    and a
    ret nz
    ld [hl], b              ; acqua libera: visita col codice di provenienza
    ld a, l
    sub LOW(VOFS)
    ld l, a
    ld a, h
    sbc HIGH(VOFS)
    ld h, a
    jp QPush
.land
    and a                   ; K_WALK?
    ret nz
    ld a, [hl]
    cp V_MAIN
    jr z, .found            ; raggiunta la parte principale (wFound = 1)
    and a
    ret nz                  ; la stessa parte, o una gia' persa
    ld a, 2                 ; un'altra parte isolata: le si unisce
.found
    ld [wFound], a
    ret

; de = ultima tile del cammino: ponte all'indietro fino alla parte isolata
Backtrack:
    ld hl, VOFS
    add hl, de
    ld a, [hl]
    cp 2
    ret c
    cp V_ISLE
    ret nc
    ld [hl], V_ISLE         ; il ponte entra nella parte che si ricollega
    ld b, a
    ld hl, BOFS
    add hl, de
    cp 4
    ld a, T_BRIDGE_H
    jr c, .put
    ld a, T_BRIDGE_V
.put
    ld [hl], a
    xor a                   ; K_WALK
    ld [de], a
    ; genitore = de - delta[codice - 2]
    ld a, b
    sub 2
    add a
    ld hl, NbrDelta
    rst AddAToHL
    ld a, e
    sub [hl]
    ld e, a
    inc hl
    ld a, d
    sbc [hl]
    ld d, a
    jr Backtrack

NbrDelta:
    dw -1, 1, -BUF_W, BUF_W

; -----------------------------------------------------------------------------
; Alberi giganti nelle radure
; -----------------------------------------------------------------------------
PlaceGiantTrees::
    ld a, [wHasClear]
    and a
    ret z
    ld a, [wHasLake]
    and a
    call z, BuildCls        ; (con i laghi wCls e' gia' pronto)
    ldh a, [hGX]
    ld c, a
    ldh a, [hGY]
    ld d, a
    ld b, TAG_TREE
    call SeedRng
    ld a, TREE_TRIES
    ld [wBTries], a
    xor a
    ld [wBTrees], a
.try
    ld b, MAZE_TW - 3
    rst RstRandMod
    inc a
    ldh [hFX], a             ; 1..16
    ld b, MAZE_TH - 3
    rst RstRandMod
    inc a
    ldh [hFY], a             ; 1..14
    call TreeFits
    jr nz, .next
    call PutTree
    ld a, K_BLOCK
    call TreeCls
    call CheckConnected
    jr nz, .kept
    call RestoreTree
    xor a                   ; K_WALK
    call TreeCls
    jr .next
.kept
    ld hl, wBTrees
    inc [hl]
    ld a, [hl]
    cp 2
    ret z
.next
    ld hl, wBTries
    dec [hl]
    jr nz, .try
    ret

; a = classe delle 4 tile dell'albero in wCls
TreeCls:
    push af
    call TreeAddr
    ld de, -BOFS
    add hl, de
    pop af
    ld [hl+], a
    ld [hl], a
    ld de, BUF_W - 1
    add hl, de
    ld [hl+], a
    ld [hl], a
    ret

; hl = &wBGBuf[(hFX, hFY)]
TreeAddr:
    ldh a, [hFY]
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ldh a, [hFX]
    rst AddAToHL
    ld de, wBGBuf
    add hl, de
    ret

; z se le 4 tile sono pavimento di radura
TreeFits:
    call TreeAddr
    push hl
    ld de, wFeat - wBGBuf + 32 + 1   ; stessa tile in wFeat
    add hl, de
    ld d, h
    ld e, l
    pop hl
    ld b, 4
.l
    ld a, [de]
    cp F_CLEAR
    ret nz
    ld a, [hl]
    rst TileClass
    and a
    ret nz
    ; prossima: destra, poi sotto-sinistra, poi destra
    ld a, b
    cp 3
    jr z, .down
    inc hl
    inc de
    jr .c
.down
    push bc
    ld bc, BUF_W - 1
    add hl, bc
    ld a, e
    add 32 - 1
    ld e, a
    jr nc, .nc
    inc d
.nc
    pop bc
.c
    dec b
    jr nz, .l
    xor a
    ret

PutTree:
    call TreeAddr
    ld de, wBSave
    ld a, [hl+]
    ld [de], a
    inc de
    ld a, [hl]
    ld [de], a
    inc de
    push hl
    ld bc, BUF_W
    add hl, bc
    ld a, [hl-]
    ld [wBSave+3], a
    ld a, [hl]
    ld [wBSave+2], a
    pop hl
    ; tipo secondo il bioma
    push hl
    ld de, wBiome - wBGBuf
    add hl, de
    ld a, [hl]
    pop hl
    cp BIOME_FUNGHI
    ld a, T_BIGTREE
    jr nz, .t
    ld a, T_BIGSHROOM
.t
    dec hl
    ld [hl+], a
    inc a
    ld [hl], a
    inc a
    ld bc, BUF_W - 1
    add hl, bc
    ld [hl+], a
    inc a
    ld [hl], a
    ret

RestoreTree:
    call TreeAddr
    ld a, [wBSave]
    ld [hl+], a
    ld a, [wBSave+1]
    ld [hl], a
    ld bc, BUF_W - 1
    add hl, bc
    ld a, [wBSave+2]
    ld [hl+], a
    ld a, [wBSave+3]
    ld [hl], a
    ret

; Tipo di ogni tile per le visite (indice = tile)
SECTION "Tile kinds", ROM0, ALIGN[8]
TileKindTable:
FOR I, 256
    IF I == T_GATE_OPEN || I == T_FLOOR || I == T_BRIDGE_H || I == T_BRIDGE_V || (I >= T_BFLOOR && I < T_BWALL)
        db K_WALK
    ELIF I == RAW_WATER || (I >= T_WATER && I < T_LAVA + 16)
        db K_WATER
    ELSE
        db K_BLOCK
    ENDC
ENDR
