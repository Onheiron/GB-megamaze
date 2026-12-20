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
; l'ingresso) e si allarga di qua e di la':
;   - ghiaccio: la cella del varco diventa il centro di un corridoio lungo il
;     bordo, perpendicolare all'uscita e chiuso verso l'interno, con tre celle
;     di ghiaccio (fuori e dentro il castello). Scivolando ci si passa sopra
;     senza fermarsi mai davanti al varco, quindi senza ramponi non si entra.
;     Il ghiaccio resta una fila corta: una zona di ghiaccio ramificata puo'
;     chiudere in trappola chi scivola.
;   - gli altri, fuori: si tolgono le celle che servono per andare fra le
;     altre uscite della stanza (si potano le foglie finche' resta lo scheletro
;     che le unisce) e il terreno si allarga dal varco sulle celle potate, al
;     massimo OUT_CAP celle piu' le sacche che resterebbero staccate. Non chiude
;     mai una strada che non porti al castello.
;   - gli altri, dentro: una fila dritta dal varco verso l'interno, chiusa in
;     fondo; il resto della stanza si riattacca di lato.
; Le altre stanze del castello k hanno chiazze dei terreni dei castelli 1..k
; (se ne ha gia' l'oggetto).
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
DEF OUT_CAP     EQU 18      ; celle del terreno fuori (sacche escluse)

SECTION "Terrain vars", WRAM0
wTerrOrd::  ds NUM_TERR     ; terreno del castello k+1
wHasT::     ds NUM_TERR     ; 1 se si ha l'oggetto del terreno
wTerrCell:  ds TCELLS       ; terreno + 1 della cella (0 nessuno), | TF_FORCE
wReach:     ds TCELLS
wTBack:     ds 1
wTBits:     ds 1
wTDir:      ds 1
wTCls:      ds 1
wTGog:      ds 1
wTFn:       ds 2            ; ForNbrs: routine per ogni vicino
wTCF:       ds 2            ; ForCells: routine per ogni cella
wTFound:    ds 1
wTMask:     ds 1
wTQH:       ds 1            ; PruneLeaves: testa e coda della coda (byte)
wTQT:       ds 1
wTLine:     ds 1            ; RepairMaze: non riaprire i capi della fila di ghiaccio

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
    rst RstRandMod                ; j in 0..i
    ld hl, wTerrOrd
    rst AddAToHL
    ld d, [hl]
    push hl
    ld hl, wTerrOrd
    ld a, c
    rst AddAToHL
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
    ldh a, [hKeys]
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
    rst AddAToHL
    ld [hl], 1
    dec c
    jr nz, .l
    ret

; a = terreno -> nz (a = 1) se se ne ha l'oggetto. Preserva bc, de, hl.
HasTerr::
    push hl
    ld hl, wHasT
    rst AddAToHL
    ld a, [hl]
    pop hl
    and a
    ret

; a = castello (1..9) -> a = il suo terreno. Preserva bc, de, hl.
CastleTerr::
    push hl
    dec a
    ld hl, wTerrOrd
    rst AddAToHL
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
    rst AddAToHL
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

; b, c: segna la cella con hTT (una cella "forzata" resta com'e').
; Preserva bc, de.
MarkCell:
    push hl
    call CellIdx
    ld hl, wTerrCell
    rst AddAToHL
    bit 7, [hl]
    jr nz, .keep
    ldh a, [hTT]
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

; hTSide -> carry se sul lato c'e' un passaggio verso una stanza di un'altra
; parte (castello o fuori); a = castello della stanza vicina ($FF fuori)
SideToOther:
    ldh a, [hTSide]
    call MaskOf
    ld b, a
    ldh a, [hPBits]
    and b
    ret z
    ldh a, [hTSide]
    add a
    ld hl, SideDXY
    rst AddAToHL
    ldh a, [hGX]
    add [hl]
    ld b, a
    inc hl
    ldh a, [hGY]
    add [hl]
    ld c, a
    call CastleAt
    ld b, a
    ldh a, [hCurCastle]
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
    ldh a, [hCurCastle]
    cp $FF
    jr z, .outside
    and a
    ret z                       ; il primo castello e' libero
    call AtCastleCenter
    ret z                       ; l'arena
    xor a
    ldh [hTN], a
    ldh [hTSide], a
.cs
    call SideToOther
    jr nc, .cn
    ldh a, [hCurCastle]
    call CastleTerr
    inc a
    or TF_FORCE
    ldh [hTT], a
    cp (TERR_ICE + 1) | TF_FORCE
    jr nz, .line
    call IceGate
    jr .counted
.line
    call BarrierLine
.counted
    ld hl, hTN
    inc [hl]
.cn
    ld hl, hTSide
    inc [hl]
    ld a, [hl]
    cp 4
    jr nz, .cs
    ldh a, [hTN]
    and a
    ret nz
    jp InteriorPatches
.outside
    xor a
    ldh [hTSide], a
.os
    call SideToOther
    jr nc, .on
    and a
    jr z, .on                   ; il primo castello: niente
    call CastleTerr
    inc a
    ldh [hTT], a
    cp TERR_ICE + 1
    call z, IceGate             ; gli altri: OutsideRegion, in PaintTerrain
.on
    ld hl, hTSide
    inc [hl]
    ld a, [hl]
    cp 4
    jr nz, .os
    ret

; Nel castello, lato hTSide verso fuori: fila dritta dal varco verso
; l'interno, fino alla prima cella che non e' di bordo, che diventa un
; vicolo cieco. Poi si ricollega il resto della stanza.
BarrierLine:
    ldh a, [hTSide]
    call FindGapCell
    call MarkCell
    ldh a, [hTSide]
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
    ldh [hTPX], a
    ld a, c
    ldh [hTPY], a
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
    ldh a, [hTPX]
    ld b, a
    ldh a, [hTPY]
    ld c, a
    call ReachPtr
    ld [hl], 1
.sweep
    xor a
    ldh [hTChg], a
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
    ldh [hTChg], a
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
    ldh a, [hTChg]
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
    ld a, [wTLine]
    and a
    jr z, .notL
    ldh a, [hTSide]
    xor d
    and 1
    jr z, .notL                 ; non lungo la fila
    ldh a, [hTSide]
    and 1
    jr nz, .lv
    ldh a, [hTPY]
    cp c
    jr nz, .notL
    ldh a, [hTPX]
    sub b
    jr .near
.lv
    ldh a, [hTPX]
    cp b
    jr nz, .notL
    ldh a, [hTPY]
    sub c
.near
    inc a
    cp 3
    jr c, .jdp                  ; un capo della fila: mai lungo il bordo
.notL
    ldh a, [hTPX]
    cp b
    jr nz, .notP
    ldh a, [hTPY]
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

; Lato hTSide, ghiaccio: la cella del varco al centro di un corridoio lungo
; il bordo, chiusa verso l'interno; il resto si riattacca senza passare di li'.
; Segna la cella del varco (forzata) e le due accanto (con hTT).
IceGate:
    ldh a, [hTSide]
    call FindGapCell
    ld a, b
    ldh [hTPX], a
    ld a, c
    ldh [hTPY], a
    ldh a, [hTSide]
    inc a
    and 3
    ld d, a
    call OpenEdge               ; i vicini ci sono: il varco non e' in un angolo
    ld a, d
    xor 2
    ld d, a
    call OpenEdge
    ldh a, [hTSide]
    xor 2
    ld d, a
    call CloseEdge
    ; la fila e' di tre celle, chiusa ai capi: ci si ferma sempre su un capo
    ; (e da li' si va verso l'interno), mai sulla cella del varco
    ldh a, [hTSide]
    inc a
    and 3
    ld d, a
    push bc
    call StepXY
    call CloseEdge              ; in un angolo non c'e' niente da chiudere
    pop bc
    ld a, d
    xor 2
    ld d, a
    push bc
    call StepXY
    call CloseEdge
    pop bc
    ld a, 1
    ld [wTLine], a
    call RepairMaze
    xor a
    ld [wTLine], a
    ldh a, [hTSide]
    call FindGapCell
    ldh a, [hTT]
    push af
    or TF_FORCE
    ldh [hTT], a
    call MarkCell
    pop af
    ldh [hTT], a
    ldh a, [hTSide]
    inc a
    and 3
    ld d, a
    push bc
    call StepXY
    call MarkCell
    pop bc
    ld a, d
    xor 2
    ld d, a
    call StepXY
    jp MarkCell

; Fuori, lato hTSide verso un castello (terreno che non sia ghiaccio).
; wReach: 0 scheletro fra le altre uscite, 1 potata, 2 bordo dell'onda,
; 3 nuova, 4 nel terreno, 5 potata ma raggiungibile senza il terreno,
; 6 uscita (o cella con un elemento attorno): resta sempre.
OutsideRegion:
    ldh a, [hTSide]
    call FindGapCell
    ld a, b
    ldh [hTPX], a
    ld a, c
    ldh [hTPY], a
    ld hl, wReach
    ld bc, TCELLS
    xor a
    call Memset
    ld hl, FixPass
    call ForCells
    call PruneLeaves
    ldh a, [hTPX]
    ld b, a
    ldh a, [hTPY]
    ld c, a
    call ReachPtr
    ld a, [hl]
    cp 1
    ret nz                      ; il varco sta sullo scheletro: solo il varco
    ld [hl], 2
    call MarkCell
    ld a, 1
    ldh [hTN], a
.grow
    ld hl, GrowPass
    call ForCells
    xor a
    ldh [hTChg], a
    ld hl, Promote
    call ForCells
    ldh a, [hTChg]
    and a
    jr nz, .grow
    ld hl, FloodPass
    call RepeatCells
    ld hl, PocketPass
    jp ForCells

; hl = routine: ForCells finche' la routine segna hTChg
RepeatCells:
    push hl
    xor a
    ldh [hTChg], a
    call ForCells
    pop hl
    ldh a, [hTChg]
    and a
    jr nz, RepeatCells
    ret

; hl = routine, chiamata con b, c = ogni cella (puo' usare tutto)
ForCells:
    ld a, l
    ld [wTCF], a
    ld a, h
    ld [wTCF + 1], a
    ld c, 0
.y
    ld b, 0
.x
    push bc
    call .call
    pop bc
    inc b
    ld a, b
    cp L2_W
    jr nz, .x
    inc c
    ld a, c
    cp L2_H
    jr nz, .y
    ret
.call
    ld a, [wTCF]
    ld l, a
    ld a, [wTCF + 1]
    ld h, a
    jp hl

; b, c = cella, hl = routine, chiamata con b, c = ogni vicino collegato
; dentro la stanza (puo' usare a, e, hl). Preserva bc, de.
ForNbrs:
    ld a, l
    ld [wTFn], a
    ld a, h
    ld [wTFn + 1], a
    push de
    push de
    call OutBits
    ld a, e
    cpl
    and [hl]
    pop de
    ld d, 0
    ASSERT DIR_N == 1 && DIR_E == 2 && DIR_S == 4 && DIR_W == 8
.l
    ; i lati aperti escono dal basso (N, E, S, W = direzioni 0..3)
    and a
    jr z, .done
    srl a
    ld [wTBits], a
    jr nc, .n
    push bc
    call StepXY
    call .call
    pop bc
.n
    inc d
    ld a, [wTBits]
    jr .l
.done
    pop de
    ret
.call
    ld a, [wTFn]
    ld l, a
    ld a, [wTFn + 1]
    ld h, a
    jp hl

; le uscite della stanza (non il varco del castello) e le celle con un
; elemento attorno: 6
FixPass:
    ldh a, [hTPX]
    cp b
    jr nz, .exit
    ldh a, [hTPY]
    cp c
    jr z, .feat                 ; il varco del castello non conta come uscita
.exit
    call OutBits
    jr nz, .fix
.feat
    call Featured
    ret z
.fix
    call ReachPtr
    ld [hl], 6
    ret

; Potatura delle foglie: una cella dello scheletro (0) con meno di due vicini
; vivi (0, o 6 che resta sempre) diventa 1, finche' ce ne sono. Il risultato
; non dipende dall'ordine, quindi basta una coda: si contano una volta i vicini
; vivi di ogni cella, e quando una cella si pota i suoi vicini ne perdono uno.
; Gradi e coda stanno in wQueue (feature.asm), libera mentre si dipinge il
; terreno: TCELLS byte di gradi, poi al piu' TCELLS coppie (b, c).
DEF TDEG EQU 0
DEF TQ   EQU TCELLS
PruneLeaves:
    xor a
    ld [wTQH], a
    ld [wTQT], a
    ld hl, .init
    call ForCells
.pop
    ld a, [wTQT]
    ld b, a
    ld a, [wTQH]
    cp b
    ret z
    ld hl, wQueue + TQ
    rst AddAToHL
    ld b, [hl]
    inc hl
    ld c, [hl]
    ld a, [wTQH]
    add 2
    ld [wTQH], a
    call ReachPtr
    ld [hl], 1
    ld hl, .dec
    call ForNbrs
    jr .pop
; grado di una cella dello scheletro; in coda se e' gia' una foglia
.init
    call ReachPtr
    ld a, [hl]
    and a
    ret nz
    ldh [hTN], a
    ld hl, .live
    call ForNbrs
    call DegPtr
    ldh a, [hTN]
    ld [hl], a
    cp 2
    ret nc
    jr PushLeaf
.live
    call ReachPtr
    ld a, [hl]
    and a
    jr z, .y
    cp 6
    ret nz
.y
    ld hl, hTN
    inc [hl]
    ret
; il vicino (dello scheletro) perde un vicino vivo: foglia se gliene resta uno
; (a zero era gia' in coda)
.dec
    call ReachPtr
    ld a, [hl]
    and a
    ret nz
    call DegPtr
    dec [hl]
    ld a, [hl]
    dec a
    ret nz
    ; fall-through

; b, c in coda. Usa a, hl.
PushLeaf:
    ld a, [wTQT]
    ld hl, wQueue + TQ
    rst AddAToHL
    ld [hl], b
    inc hl
    ld [hl], c
    ld a, [wTQT]
    add 2
    ld [wTQT], a
    ret

; b, c -> hl = &grado della cella (wQueue). Usa a.
DegPtr:
    call CellIdx
    ld hl, wQueue + TDEG
    rst AddAToHL
    ret

; b, c = cella -> nz se attorno c'e' qualcosa che non e' il labirinto (lago,
; ponte, radura, masso...): le strade vere non sono quelle delle celle, quindi
; la cella conta come un'uscita e non si chiude. Preserva bc.
Featured:
    push bc
    call CellPtr
    ld a, [hl]
    ld [wTMask], a
    ld a, b
    add a
    inc a
    ld b, a
    ld a, c
    add a
    inc a
    ld c, a
    rst RstBufAddr              ; hl = tile al centro della cella; poi si sposta
    ld a, [hl]
    rst TileClass
    and a
    jr nz, .yes
    ld bc, -BUF_W
    add hl, bc
    ld e, DIR_N
    call .pass
    jr nz, .yes
    ld bc, 2 * BUF_W
    add hl, bc
    ld e, DIR_S
    call .pass
    jr nz, .yes
    ld bc, -BUF_W - 1
    add hl, bc
    ld e, DIR_W
    call .pass
    jr nz, .yes
    inc hl
    inc hl
    ld e, DIR_E
    call .pass
    jr nz, .yes
    ld bc, -BUF_W               ; angoli: devono essere muro
    add hl, bc
    call .corner                ; NE
    jr z, .yes
    ld bc, 2 * BUF_W
    add hl, bc
    call .corner                ; SE
    jr z, .yes
    dec hl
    dec hl
    call .corner                ; SW
    jr z, .yes
    ld bc, -2 * BUF_W
    add hl, bc
    call .corner                ; NW
    jr z, .yes
    pop bc
    xor a
    ret
.yes
    pop bc
    or 1
    ret
; passaggio: pavimento solo se il lato e' aperto -> z se e' cosi'
.pass
    ld a, [hl]
    rst TileClass
    and a
    ld a, 0
    jr nz, .p1
    ld a, e
.p1
    ld d, a
    ld a, [wTMask]
    and e
    xor d
    ret
.corner
    ld a, [hl]
    rst TileClass
    and a
    ret

; b, c = tile -> a = classe (z se pavimento). Preserva bc, de.
ClassAt:
    push hl
    rst RstBufAddr
    ld a, [hl]
    pop hl
    jp TileClass

; l'onda dal varco: le celle potate accanto al bordo, finche' c'e' posto
GrowPass:
    call ReachPtr
    ld a, [hl]
    cp 2
    ret nz
    ld [hl], 4
    ld hl, .nb
    jp ForNbrs
.nb
    call ReachPtr
    ld a, [hl]
    cp 1
    ret nz
    ldh a, [hTN]
    cp OUT_CAP
    ret nc
    inc a
    ldh [hTN], a
    ld [hl], 3
    jp MarkCell

Promote:
    call ReachPtr
    ld a, [hl]
    cp 3
    ret nz
    ld [hl], 2
    ld a, 1
    ldh [hTChg], a
    ret

; potata, accanto allo scheletro o a una gia' raggiunta: raggiungibile
FloodPass:
    call ReachPtr
    ld a, [hl]
    cp 1
    ret nz
    xor a
    ld [wTFound], a
    ld hl, .nb
    call ForNbrs
    ld a, [wTFound]
    and a
    ret z
    call ReachPtr
    ld [hl], 5
    ld a, 1
    ldh [hTChg], a
    ret
.nb
    call ReachPtr
    ld a, [hl]
    and a
    jr z, .y
    cp 5
    jr z, .y
    cp 6
    ret nz
.y
    ld a, 1
    ld [wTFound], a
    ret

; potata e staccata da tutto il resto: terreno anche lei
PocketPass:
    call ReachPtr
    ld a, [hl]
    cp 1
    ret nz
    jp MarkCell

; Stanze del castello k senza varchi: una o due chiazze dei terreni 1..k
InteriorPatches:
    ld b, TAG_TPATCH
    ldh a, [hGX]
    ld c, a
    ldh a, [hGY]
    ld d, a
    call SeedRng
    rst RstRand
    and 1
    inc a
    ldh [hTN], a
.patch
    ldh a, [hCurCastle]
    ld b, a
    rst RstRandMod
    ld hl, wTerrOrd
    rst AddAToHL
    ld a, [hl]
    inc a
    ldh [hTT], a
    ld b, L2_W
    rst RstRandMod
    push af
    ld b, L2_H
    rst RstRandMod
    ld c, a
    pop af
    ld b, a
    rst RstRand
    and 3
    add 3
    ld [wTBack], a              ; celle della chiazza
.walk
    call MarkCell
    rst RstRand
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
    ld hl, hTN
    dec [hl]
    jr nz, .patch
    ret

; --- disegno (RenderScreen) --------------------------------------------------

; tile di ogni terreno (acqua e lava: grezze, poi con le rive)
TerrTile:
    db RAW_TWATER, RAW_TLAVA, T_TICE, T_TCHASM, T_TSAND
    db T_TBOLT, T_TSHADOW, T_TTHORN, T_TSWAMP

; d = tile x, e = tile y: dipinge il terreno hTT (se non e' forzato, solo
; sul pavimento). Preserva bc, de.
PaintAt:
    push bc
    push de
    ld b, d
    ld c, e
    rst RstBufAddr
    ldh a, [hTT]
    bit 7, a
    jr nz, .force
    ; non forzato: mai sul bordo della stanza (le aperture restano libere)
    ld a, d
    and a
    jr z, .done
    cp MAZE_TW - 1
    jr z, .done
    ld a, e
    and a
    jr z, .done
    cp MAZE_TH - 1
    jr z, .done
    ld a, [hl]
    rst TileClass
    and a
    jr nz, .done
.force
    ldh a, [hTT]
    and $7F
    dec a
    push hl
    ld hl, TerrTile
    rst AddAToHL
    ld a, [hl]
    pop hl
    ld [hl], a
.done
    pop de
    pop bc
    ret

PaintTerrain::
    ; fuori: le zone davanti ai cancelli (non di ghiaccio), con laghi, ponti e
    ; radure gia' al loro posto
    ldh a, [hCurCastle]
    cp $FF
    jr nz, .cells
    xor a
    ldh [hTSide], a
.os
    call SideToOther
    jr nc, .on
    and a
    jr z, .on
    call CastleTerr
    inc a
    ldh [hTT], a
    cp TERR_ICE + 1
    call nz, OutsideRegion
.on
    ld hl, hTSide
    inc [hl]
    ld a, [hl]
    cp 4
    jr nz, .os
.cells
    ld c, 0
.y
    ld b, 0
.x
    call CellIdx
    ld hl, wTerrCell
    rst AddAToHL
    ld a, [hl]
    and a
    jr z, .n
    ldh [hTT], a
    ld a, b
    add a
    inc a
    ld d, a
    ld a, c
    add a
    inc a
    ld e, a
    ldh a, [hTT]
    bit 7, a
    jr z, .soft
    call PaintAt
    ld a, 1
    call .pass
    ld a, 2
    call .pass
    jr .n
.soft
    ; le 3x3 tile attorno, dove c'e' pavimento: anche le radure, che
    ; altrimenti resterebbero sacche di pavimento chiuse dal terreno
    dec d
    dec e
    call .row
    inc e
    call .row
    inc e
    call .row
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

; d, e = prima tile di tre in fila: le dipinge. Preserva bc, de.
.row
    call PaintAt
    inc d
    call PaintAt
    inc d
    call PaintAt
    dec d
    dec d
    ret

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
    rst AddAToHL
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
    ldh [hTSide], a
.s
    call SideToOther
    jr nc, .n
    ld b, a
    ldh a, [hCurCastle]
    cp $FF
    jr nz, .mine
    ld a, b
.mine
    and a
    jr z, .n
    call CastleTerr
    inc a
    or TF_FORCE
    ldh [hTT], a
    ldh a, [hTSide]
    call FindGapCell
    ldh a, [hTSide]
    add a
    ld hl, SideDXY
    rst AddAToHL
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
    ldh a, [hTT]
    cp (TERR_ICE + 1) | TF_FORCE
    jr nz, .n
    ; ghiaccio: anche i due passaggi ai lati della cella del varco, cosi'
    ; scivolando non ci si ferma mai su di lei
    ldh a, [hTSide]
    inc a
    and 3
    add a
    ld hl, SideDXY
    rst AddAToHL
    ld a, b
    add a
    inc a
    ld b, a
    ld a, c
    add a
    inc a
    ld c, a
    ld a, b
    add [hl]
    ld d, a
    inc hl
    ld a, c
    add [hl]
    ld e, a
    call PaintAt
    ld a, b
    add a
    sub d
    ld d, a
    ld a, c
    add a
    sub e
    ld e, a
    call PaintAt
.n
    ld hl, hTSide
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
    rst RstBufAddr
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
    rst RstBufAddr
    ld a, [hl]
    rst TileClass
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
    rst TileClass
    ld [wTCls], a
    ld e, 0
    ld d, 0
.d
    push bc
    push de
    call StepTile
    jr c, .shore
    rst RstBufAddr
    ld a, [hl]
    rst TileClass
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
    rst RstBufAddr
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
    ldh a, [hInvuln]
    and a
    jr nz, .msg
    push de
    ld a, 1
    call HurtBy
    pop de
.msg
    ldh a, [hToast]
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
    ldh a, [hPX]
    srl a
    srl a
    srl a
    ld b, a
    ldh a, [hPY]
    srl a
    srl a
    srl a
    ld c, a
    rst RstBufAddr
    ld a, [hl]
    rst TileClass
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
    ldh [hSlideB], a
    ldh [hSlideC], a
    ldh a, [hInvuln]
    and a
    ld a, 1
    call z, HurtBy
    ld a, [wEntryPX]
    ldh [hPX], a
    ld a, [wEntryPY]
    ldh [hPY], a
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
    ldh [hFontOfs], a
    rst RstPrintStr
    xor a
    ldh [hFontOfs], a
    ret

; a = oggetto -> hl = nome. Preserva bc, de.
ItemName::
    add a
    ld hl, ItemNames
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ret

ItemNames:
    dw strFlippers, strStilts, strCrampons, strBalloon, strGoggles
    dw strBoots, strEffigy, strMachete, strMask
