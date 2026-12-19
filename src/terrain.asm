; =============================================================================
; terrain.asm - i nove terreni che proteggono i castelli
; =============================================================================
;
; Ogni castello k (1..9) e' protetto da un terreno: l'ordine dei nove
; terreni e' una permutazione che dipende dal seme (wTerrOrd[k-1]). Il
; centro del castello k-1 da' l'oggetto per il terreno del castello k:
;   acqua      pinne               lava       trampoli di ghisa
;   ghiaccio   ramponi da neve     voragine   palloncino
;   sabbia     occhiali protettivi fulmini    stivali di gomma
;   ombra      effige sacra        rovi       machete
;   palude     maschera anti-gas
; Con l'oggetto il terreno e' pavimento. Senza:
;   - acqua, lava, voragine, sabbia, fulmini, rovi, palude non si attraversano
;     (lava, fulmini, rovi e palude feriscono a toccarli); la tempesta di
;     sabbia copre anche i muri vicini, e non si vede il percorso;
;   - sul ghiaccio si scivola fino a un muro o a una tile che non e' ghiaccio;
;   - l'ombra trascina all'ingresso della stanza.
;
; Il terreno sta sul varco fra il castello e la stanza esterna (sbarra
; l'ingresso), continua nel castello con una fila di celle dritta verso
; l'interno e fuori lungo il corridoio che porta al varco, finche' questo non
; ha bivi (lungo un corridoio senza bivi non chiude altre strade). La fila
; interna finisce in un vicolo cieco e il resto della stanza si attacca solo
; di lato: chi scivola sul ghiaccio non si ferma mai sulle celle con le
; uscite laterali, va fino in fondo e poi torna fuori. Le altre stanze del
; castello k hanno chiazze dei terreni dei castelli 1..k (se ne ha gia'
; l'oggetto).
;
; Classe di tile = TC_WATER + terreno.

DEF TERR_WATER  EQU 0
DEF TERR_LAVA   EQU 1
DEF TERR_ICE    EQU 2
DEF TERR_CHASM  EQU 3
DEF TERR_SAND   EQU 4
DEF TERR_BOLT   EQU 5
DEF TERR_SHADOW EQU 6
DEF TERR_THORN  EQU 7
DEF TERR_SWAMP  EQU 8
DEF NUM_TERR    EQU 9
DEF TAG_TORD    EQU $C7
DEF TAG_TPATCH  EQU $D5
DEF TCELLS      EQU L2_W * L2_H
DEF TF_FORCE    EQU $80     ; nelle celle: si dipinge anche sopra il resto

SECTION "Terrain vars", WRAM0
wTerrOrd::  ds NUM_TERR     ; terreno del castello k+1
wHasT::     ds NUM_TERR     ; 1 se si ha l'oggetto del terreno
wTerrCell:  ds TCELLS       ; terreno + 1 della cella (0 nessuno), | TF_FORCE
wReach:     ds TCELLS
wTSide:     ds 1
wTT:        ds 1            ; valore da segnare / dipingere
wTPX:       ds 1            ; fondo della fila nel castello
wTPY:       ds 1
wTBack:     ds 1
wTN:        ds 1
wTChg:      ds 1
wTBits:     ds 1
wTDir:      ds 1
wTCls:      ds 1
wTGog:      ds 1
wSlideB::   ds 1            ; ultima direzione tentata (per scivolare)
wSlideC::   ds 1

SECTION "Terrain code", ROMX, BANK[1]

; Ordine dei terreni dal seme (mescolamento di Fisher-Yates)
MakeTerrOrder::
    ld b, TAG_TORD
    ld c, 0
    ld d, 0
    call SeedRng
    ld hl, wTerrOrd
    xor a
.init
    ld [hl+], a
    inc a
    cp NUM_TERR
    jr nz, .init
    ld c, NUM_TERR - 1
.shuf
    ld a, c
    inc a
    ld b, a
    call RandMod                ; j in 0..i
    ld hl, wTerrOrd
    call AddAToHL
    ld d, [hl]
    push hl
    ld hl, wTerrOrd
    ld a, c
    call AddAToHL
    ld a, [hl]
    ld [hl], d
    pop hl
    ld [hl], a
    dec c
    jr nz, .shuf
    ; fall-through

; wHasT dagli oggetti presi (uno per castello conquistato)
UpdateTerrTools::
    ld hl, wHasT
    ld bc, NUM_TERR
    xor a
    call Memset
    ld a, [wKeys]
    cp NUM_TERR + 1
    jr c, .n
    ld a, NUM_TERR
.n
    and a
    ret z
    ld c, a
    ld de, wTerrOrd
.l
    ld a, [de]
    inc de
    ld hl, wHasT
    call AddAToHL
    ld [hl], 1
    dec c
    jr nz, .l
    ret

; a = terreno -> nz (a = 1) se se ne ha l'oggetto. Preserva bc, de, hl.
HasTerr::
    push hl
    ld hl, wHasT
    call AddAToHL
    ld a, [hl]
    pop hl
    and a
    ret

; a = castello (1..9) -> a = il suo terreno. Preserva bc, de, hl.
CastleTerr::
    push hl
    dec a
    ld hl, wTerrOrd
    call AddAToHL
    ld a, [hl]
    pop hl
    ret

; --- celle della stanza (wL2) ------------------------------------------------

; b = x, c = y -> a = indice della cella
CellIdx:
    ld a, c
    add a
    add a
    add a
    add c
    add b
    ret

; b, c -> hl = &wL2[cella]. Usa a.
CellPtr:
    call CellIdx
    ld hl, wL2
    jp AddAToHL

; b, c -> hl = &wReach[cella]. Usa a.
ReachPtr:
    call CellIdx
    ld hl, wReach
    jp AddAToHL

; a = direzione (0 N, 1 E, 2 S, 3 W) -> a = suo bit. Preserva il resto.
MaskOf:
    push hl
    ld hl, DirBits
    call AddAToHL
    ld a, [hl]
    pop hl
    ret

DirBits: db DIR_N, DIR_E, DIR_S, DIR_W

; b, c = cella, d = direzione -> b, c = cella vicina; carry se fuori dalla
; stanza (b, c invariati). Usa a.
StepXY:
    ld a, d
    and a
    jr z, .n
    dec a
    jr z, .e
    dec a
    jr z, .s
    ld a, b
    and a
    scf
    ret z
    dec b
    and a
    ret
.n
    ld a, c
    and a
    scf
    ret z
    dec c
    and a
    ret
.e
    ld a, b
    cp L2_W - 1
    scf
    ret z
    inc b
    and a
    ret
.s
    ld a, c
    cp L2_H - 1
    scf
    ret z
    inc c
    and a
    ret

; Come StepXY, ma sulle tile dell'area del labirinto (MAZE_TW x MAZE_TH)
StepTile:
    ld a, d
    and a
    jr z, .n
    dec a
    jr z, .e
    dec a
    jr z, .s
    ld a, b
    and a
    scf
    ret z
    dec b
    and a
    ret
.n
    ld a, c
    and a
    scf
    ret z
    dec c
    and a
    ret
.e
    ld a, b
    cp MAZE_TW - 1
    scf
    ret z
    inc b
    and a
    ret
.s
    ld a, c
    cp MAZE_TH - 1
    scf
    ret z
    inc c
    and a
    ret

; b, c = cella, d = direzione: apre il passaggio da entrambi i lati.
; Il vicino deve stare nella stanza. Preserva bc, de.
OpenEdge:
    push bc
    call CellPtr
    ld a, d
    call MaskOf
    or [hl]
    ld [hl], a
    call StepXY
    call CellPtr
    ld a, d
    xor 2
    call MaskOf
    or [hl]
    ld [hl], a
    pop bc
    ret

; b, c = cella, d = direzione: chiude il passaggio (se c'e') da entrambi i
; lati. Preserva bc, de.
CloseEdge:
    push bc
    push de
    call CellPtr
    ld a, d
    call MaskOf
    ld e, a
    and [hl]
    jr z, .done
    ld a, e
    cpl
    and [hl]
    ld [hl], a
    call StepXY
    jr c, .done
    call CellPtr
    ld a, d
    xor 2
    call MaskOf
    cpl
    and [hl]
    ld [hl], a
.done
    pop de
    pop bc
    ret

; b, c -> a = aperture della cella che escono dalla stanza (z se nessuna).
; Usa e, hl.
OutBits:
    call CellPtr
    ld e, 0
    ld a, c
    and a
    jr nz, .1
    set 0, e
.1
    ld a, b
    cp L2_W - 1
    jr nz, .2
    set 1, e
.2
    ld a, c
    cp L2_H - 1
    jr nz, .3
    set 2, e
.3
    ld a, b
    and a
    jr nz, .4
    set 3, e
.4
    ld a, [hl]
    and e
    ret

; a = lato -> b, c = la cella di bordo con il varco su quel lato
FindGapCell:
    ld d, a
    call MaskOf
    ld e, a
    ld b, 0
    ld c, 0
    ld a, d
    and a
    jr z, .row
    cp 2
    jr nz, .vert
    ld c, L2_H - 1
.row
    call CellPtr
    ld a, [hl]
    and e
    ret nz
    inc b
    ld a, b
    cp L2_W
    jr nz, .row
    ret
.vert
    cp 1
    jr nz, .col
    ld b, L2_W - 1
.col
    call CellPtr
    ld a, [hl]
    and e
    ret nz
    inc c
    ld a, c
    cp L2_H
    jr nz, .col
    ret

; b, c: segna la cella con wTT (una cella "forzata" resta com'e').
; Preserva bc, de.
MarkCell:
    push hl
    call CellIdx
    ld hl, wTerrCell
    call AddAToHL
    bit 7, [hl]
    jr nz, .keep
    ld a, [wTT]
    ld [hl], a
.keep
    pop hl
    ret

; a = bit di 4 -> numero di bit a 1. Usa e.
PopCount4:
    and $0F
    ld e, 0
.l
    and a
    jr z, .d
    srl a
    jr nc, .l
    inc e
    jr .l
.d
    ld a, e
    ret

; a = un solo bit -> a = la sua direzione. Usa e.
BitToDir:
    ld e, 0
.l
    rrca
    jr c, .d
    inc e
    jr .l
.d
    ld a, e
    ret

SideDXY: db 0, -1, 1, 0, 0, 1, -1, 0

; wTSide -> carry se sul lato c'e' un passaggio verso una stanza di un'altra
; parte (castello o fuori); a = castello della stanza vicina ($FF fuori)
SideToOther:
    ld a, [wTSide]
    call MaskOf
    ld b, a
    ld a, [wPBits]
    and b
    ret z
    ld a, [wTSide]
    add a
    ld hl, SideDXY
    call AddAToHL
    ld a, [wGX]
    add [hl]
    ld b, a
    inc hl
    ld a, [wGY]
    add [hl]
    ld c, a
    call CastleAt
    ld b, a
    ld a, [wCurCastle]
    cp b
    ret z
    ld a, b
    scf
    ret

; GenScreen, a labirinto della stanza pronto: segna le celle con un terreno
; (e nelle stanze d'ingresso dei castelli modifica il labirinto)
SetupTerrain::
    ld hl, wTerrCell
    ld bc, TCELLS
    xor a
    call Memset
    ld a, [wCurCastle]
    cp $FF
    jr z, .outside
    and a
    ret z                       ; il primo castello e' libero
    call AtCastleCenter
    ret z                       ; l'arena
    xor a
    ld [wTN], a
    ld [wTSide], a
.cs
    call SideToOther
    jr nc, .cn
    ld a, [wCurCastle]
    call CastleTerr
    inc a
    or TF_FORCE
    ld [wTT], a
    call BarrierLine
    ld hl, wTN
    inc [hl]
.cn
    ld hl, wTSide
    inc [hl]
    ld a, [hl]
    cp 4
    jr nz, .cs
    ld a, [wTN]
    and a
    ret nz
    jp InteriorPatches
.outside
    xor a
    ld [wTSide], a
.os
    call SideToOther
    jr nc, .on
    and a
    jr z, .on                   ; il primo castello: niente
    call CastleTerr
    inc a
    ld [wTT], a
    call OutsideTrail
.on
    ld hl, wTSide
    inc [hl]
    ld a, [hl]
    cp 4
    jr nz, .os
    ret

; Nel castello, lato wTSide verso fuori: fila dritta dal varco verso
; l'interno, fino alla prima cella che non e' di bordo, che diventa un
; vicolo cieco. Poi si ricollega il resto della stanza.
BarrierLine:
    ld a, [wTSide]
    call FindGapCell
    call MarkCell
    ld a, [wTSide]
    xor 2
    ld d, a                     ; verso l'interno
.next
    call OpenEdge
    call StepXY
    call MarkCell
    push de
    call OutBits
    pop de
    jr nz, .next                ; cella di bordo: si va avanti
    ld a, b
    ld [wTPX], a
    ld a, c
    ld [wTPY], a
    ld a, d
    xor 2
    ld e, a                     ; dietro
    ld d, 0
.close
    ld a, d
    cp e
    call nz, CloseEdge
    inc d
    ld a, d
    cp 4
    jr nz, .close
    ; fall-through

; Riattacca al resto le parti staccate (mai attraverso il fondo della fila)
RepairMaze:
.again
    ld hl, wReach
    ld bc, TCELLS
    xor a
    call Memset
    ld a, [wTPX]
    ld b, a
    ld a, [wTPY]
    ld c, a
    call ReachPtr
    ld [hl], 1
.sweep
    xor a
    ld [wTChg], a
    ld c, 0
.sy
    ld b, 0
.sx
    call ReachPtr
    ld a, [hl]
    and a
    jr z, .sn
    call CellPtr
    ld a, [hl]
    ld [wTBits], a
    ld d, 0
.sd
    ld a, d
    call MaskOf
    ld e, a
    ld a, [wTBits]
    and e
    jr z, .sdn
    push bc
    call StepXY
    jr c, .sdp
    call ReachPtr
    ld a, [hl]
    and a
    jr nz, .sdp
    ld [hl], 1
    ld a, 1
    ld [wTChg], a
.sdp
    pop bc
.sdn
    inc d
    ld a, d
    cp 4
    jr nz, .sd
.sn
    inc b
    ld a, b
    cp L2_W
    jr nz, .sx
    inc c
    ld a, c
    cp L2_H
    jr nz, .sy
    ld a, [wTChg]
    and a
    jr nz, .sweep
    ; una cella staccata accanto a una raggiunta (che non sia il fondo)
    ld c, 0
.jy
    ld b, 0
.jx
    call ReachPtr
    ld a, [hl]
    and a
    jr nz, .jn
    ld d, 0
.jd
    push bc
    call StepXY
    jr c, .jdp
    ld a, [wTPX]
    cp b
    jr nz, .notP
    ld a, [wTPY]
    cp c
    jr z, .jdp
.notP
    call ReachPtr
    ld a, [hl]
    and a
    jr z, .jdp
    pop bc
    call OpenEdge
    jp .again
.jdp
    pop bc
    inc d
    ld a, d
    cp 4
    jr nz, .jd
.jn
    inc b
    ld a, b
    cp L2_W
    jr nz, .jx
    inc c
    ld a, c
    cp L2_H
    jr nz, .jy
    ret

; Fuori, lato wTSide verso un castello: il terreno risale il corridoio che
; porta al varco finche' non trova un bivio (al massimo 4 celle)
OutsideTrail:
    ld a, [wTSide]
    call FindGapCell
    ld a, [wTSide]
    ld [wTBack], a
    ld a, 4
    ld [wTN], a
.step
    push bc
    call OutBits
    pop bc
    ld e, a
    ld a, [wTN]
    cp 4
    jr nz, .inner
    ld a, [wTBack]
    call MaskOf
    cp e                        ; la prima: solo il varco esce
    ret nz
    jr .deg
.inner
    ld a, e
    and a
    ret nz
.deg
    call CellPtr
    ld a, [hl]
    ld [wTBits], a
    call PopCount4
    cp 2
    ret nz                      ; bivio (o vicolo cieco): basta
    call MarkCell
    ld a, [wTBack]
    call MaskOf
    cpl
    ld e, a
    ld a, [wTBits]
    and e
    call BitToDir
    ld d, a
    call StepXY
    ret c
    ld a, d
    xor 2
    ld [wTBack], a
    ld hl, wTN
    dec [hl]
    jr nz, .step
    ret

; Stanze del castello k senza varchi: una o due chiazze dei terreni 1..k
InteriorPatches:
    ld b, TAG_TPATCH
    ld a, [wGX]
    ld c, a
    ld a, [wGY]
    ld d, a
    call SeedRng
    call Rand
    and 1
    inc a
    ld [wTN], a
.patch
    ld a, [wCurCastle]
    ld b, a
    call RandMod
    ld hl, wTerrOrd
    call AddAToHL
    ld a, [hl]
    inc a
    ld [wTT], a
    ld b, L2_W
    call RandMod
    push af
    ld b, L2_H
    call RandMod
    ld c, a
    pop af
    ld b, a
    call Rand
    and 3
    add 3
    ld [wTBack], a              ; celle della chiazza
.walk
    call MarkCell
    call Rand
    and 3
    ld d, a
    ld e, 4
.try
    push de
    call CellPtr
    ld a, d
    call MaskOf
    and [hl]
    pop de
    jr z, .tn
    push bc
    call StepXY
    jr nc, .moved
    pop bc
.tn
    ld a, d
    inc a
    and 3
    ld d, a
    dec e
    jr nz, .try
    jr .pdone
.moved
    add sp, 2
    ld hl, wTBack
    dec [hl]
    jr nz, .walk
.pdone
    ld hl, wTN
    dec [hl]
    jr nz, .patch
    ret

; --- disegno (RenderScreen) --------------------------------------------------

; tile di ogni terreno (acqua e lava: grezze, poi con le rive)
TerrTile:
    db RAW_TWATER, RAW_TLAVA, T_TICE, T_TCHASM, T_TSAND
    db T_TBOLT, T_TSHADOW, T_TTHORN, T_TSWAMP

; d = tile x, e = tile y: dipinge il terreno wTT (se non e' forzato, solo
; sul pavimento). Preserva bc, de.
PaintAt:
    push bc
    push de
    ld b, d
    ld c, e
    call BufAddr
    ld a, [wTT]
    bit 7, a
    jr nz, .force
    ld a, [hl]
    call TileClass
    and a
    jr nz, .done
.force
    ld a, [wTT]
    and $7F
    dec a
    push hl
    ld hl, TerrTile
    call AddAToHL
    ld a, [hl]
    pop hl
    ld [hl], a
.done
    pop de
    pop bc
    ret

PaintTerrain::
    ld c, 0
.y
    ld b, 0
.x
    call CellIdx
    ld hl, wTerrCell
    call AddAToHL
    ld a, [hl]
    and a
    jr z, .n
    ld [wTT], a
    ld a, b
    add a
    inc a
    ld d, a
    ld a, c
    add a
    inc a
    ld e, a
    call PaintAt
    ld a, 1
    call .pass
    ld a, 2
    call .pass
.n
    inc b
    ld a, b
    cp L2_W
    jr nz, .x
    inc c
    ld a, c
    cp L2_H
    jr nz, .y
    call PaintGaps
    jp FinishTerrain

; a = direzione (E o S): passaggio verso un vicino segnato anche lui.
; b, c = cella, d, e = sua tile. Preserva bc, de.
.pass
    push bc
    push de
    ld [wTDir], a
    call CellPtr
    ld a, [wTDir]
    call MaskOf
    and [hl]
    jr z, .pdone
    ld a, [wTDir]
    ld d, a
    call StepXY
    jr c, .pdone
    call CellIdx
    ld hl, wTerrCell
    call AddAToHL
    ld a, [hl]
    and a
    jr z, .pdone
    pop de
    push de
    ld a, [wTDir]
    cp 1
    jr nz, .ps
    inc d
    jr .pp
.ps
    inc e
.pp
    call PaintAt
.pdone
    pop de
    pop bc
    ret

; Il varco sul confine di un castello (dal secondo in poi): sempre terreno
PaintGaps:
    xor a
    ld [wTSide], a
.s
    call SideToOther
    jr nc, .n
    ld b, a
    ld a, [wCurCastle]
    cp $FF
    jr nz, .mine
    ld a, b
.mine
    and a
    jr z, .n
    call CastleTerr
    inc a
    or TF_FORCE
    ld [wTT], a
    ld a, [wTSide]
    call FindGapCell
    ld a, [wTSide]
    add a
    ld hl, SideDXY
    call AddAToHL
    ld a, b
    add a
    inc a
    add [hl]
    ld d, a
    inc hl
    ld a, c
    add a
    inc a
    add [hl]
    ld e, a
    call PaintAt
.n
    ld hl, wTSide
    inc [hl]
    ld a, [hl]
    cp 4
    jr nz, .s
    ret

; Rive di acqua e lava; tempesta di sabbia se non si hanno gli occhiali
FinishTerrain:
    ld a, TERR_SAND
    call HasTerr
    ld [wTGog], a
    ld c, 0
.y
    ld b, 0
.x
    call BufAddr
    ld a, [hl]
    cp RAW_TWATER
    jr z, .liq
    cp RAW_TLAVA
    jr z, .liq
    cp T_TSAND
    jr nz, .n
    ld a, [wTGog]
    and a
    jr nz, .n
    call Haze
    jr .n
.liq
    call LiquidTile
.n
    inc b
    ld a, b
    cp MAZE_TW
    jr nz, .x
    inc c
    ld a, c
    cp MAZE_TH
    jr nz, .y
    ret

; hl = tile di sabbia in (b, c): diventa tempesta, e con lei i muri attorno.
; Preserva bc.
Haze:
    ld [hl], T_THAZE
    ld e, -1
.hy
    ld d, -1
.hx
    ld a, b
    add d
    cp MAZE_TW
    jr nc, .hn
    push bc
    ld b, a
    ld a, c
    add e
    cp MAZE_TH
    jr nc, .hp
    ld c, a
    call BufAddr
    ld a, [hl]
    call TileClass
    cp TC_WALL
    jr z, .hz
    cp TC_SOLID
    jr nz, .hp
.hz
    ld [hl], T_THAZE
.hp
    pop bc
.hn
    inc d
    ld a, d
    cp 2
    jr nz, .hx
    inc e
    ld a, e
    cp 2
    jr nz, .hy
    ret

; hl = acqua o lava grezza in (b, c): la tile con le rive giuste.
; Preserva bc.
LiquidTile:
    ld a, [hl]
    push af
    call TileClass
    ld [wTCls], a
    ld e, 0
    ld d, 0
.d
    push bc
    push de
    call StepTile
    jr c, .shore
    call BufAddr
    ld a, [hl]
    call TileClass
    ld h, a
    ld a, [wTCls]
    cp h
    jr z, .same
.shore
    pop de
    ld a, d
    call MaskOf
    or e
    ld e, a
    jr .nx
.same
    pop de
.nx
    pop bc
    inc d
    ld a, d
    cp 4
    jr nz, .d
    call BufAddr
    pop af
    cp RAW_TWATER
    ld a, T_WATER
    jr z, .w
    ld a, T_LAVA
.w
    add e
    ld [hl], a
    ret

; --- movimento ---------------------------------------------------------------

; a = terreno della tile in cui si vuole entrare -> carry se non si passa
; (e forse ferisce). Preserva bc.
TerrPass::
    ld e, a
    call HasTerr
    ret nz
    ld a, e
    cp TERR_ICE
    ret z
    cp TERR_SHADOW
    ret z
    push bc
    cp TERR_LAVA
    jr z, .hurt
    cp TERR_BOLT
    jr z, .hurt
    cp TERR_THORN
    jr z, .hurt
    cp TERR_SWAMP
    jr nz, .msg
.hurt
    ld a, [wInvuln]
    and a
    jr nz, .msg
    push de
    ld a, 1
    call HurtBy
    pop de
.msg
    ld a, [wToast]
    and a
    jr nz, .done
    ld a, e
    ld hl, strNeed
    call ToastItem
.done
    pop bc
    scf
    ret

; -> a = classe della tile sotto l'omino. Preserva bc.
PlayerClass:
    push bc
    ld a, [wPX]
    srl a
    srl a
    srl a
    ld b, a
    ld a, [wPY]
    srl a
    srl a
    srl a
    ld c, a
    call BufAddr
    ld a, [hl]
    call TileClass
    pop bc
    ret

; nz se l'omino sta sul ghiaccio senza ramponi. Preserva bc.
OnSlipIce::
    call PlayerClass
    cp TC_ICE
    jr nz, .no
    ld a, TERR_ICE
    call HasTerr
    jr nz, .no
    inc a
    ret
.no
    xor a
    ret

; Fine di un passo: oggetto, e l'ombra che trascina via
Landed::
    call CheckItem
    call PlayerClass
    cp TC_SHADOW
    ret nz
    ld a, TERR_SHADOW
    call HasTerr
    ret nz
    xor a
    ld [wSlideB], a
    ld [wSlideC], a
    ld a, [wInvuln]
    and a
    ld a, 1
    call z, HurtBy
    ld a, [wEntryPX]
    ld [wPX], a
    ld a, [wEntryPY]
    ld [wPY], a
    call LoadScreen
    ld hl, strDragged
    jp ShowToast

; --- nomi --------------------------------------------------------------------

; a = oggetto (= terreno), hl = prefisso: messaggio nell'HUD
ToastItem::
    push af
    call ShowToast
    pop af
    call ItemName
    ld a, FONT_INV
    ld [wFontOfs], a
    call PrintStr
    xor a
    ld [wFontOfs], a
    ret

; a = oggetto -> hl = nome. Preserva bc, de.
ItemName::
    add a
    ld hl, ItemNames
    call AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ret

ItemNames:
    dw strFlippers, strStilts, strCrampons, strBalloon, strGoggles
    dw strBoots, strEffigy, strMachete, strMask
strFlippers: db "FLIPPERS", 0
strStilts:   db "IRON STILTS", 0
strCrampons: db "CRAMPONS", 0
strBalloon:  db "BALLOON", 0
strGoggles:  db "GOGGLES", 0
strBoots:    db "RUBBER BOOTS", 0
strEffigy:   db "HOLY EFFIGY", 0
strMachete:  db "MACHETE", 0
strMask:     db "GAS MASK", 0
strNeed:     db "NEED ", 0
strGot:      db "GOT ", 0
strDragged:  db "DRAGGED BACK", 0
