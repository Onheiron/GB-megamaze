; =============================================================================
; gfx.asm - grafica: tile 2bpp di gioco e font 1bpp (indice tile = codice ASCII)
; =============================================================================

DEF T_FLOOR     EQU 0   ; vuoto (sfondo delle schermate di testo, pavimento grezzo)
DEF RAW_WALL    EQU 1   ; muro "grezzo" durante il disegno della stanza
DEF T_GATE_OPEN EQU 2   ; cancello aperto (calpestabile)
DEF RAW_WATER   EQU 3   ; acqua "grezza" durante il disegno della stanza
DEF RAW_TWATER  EQU 4   ; acqua "grezza" di un terreno (terrain.asm)
DEF RAW_TLAVA   EQU 5   ; lava "grezza" di un terreno
DEF T_BLACK     EQU 6   ; sfondo fuori dalla stanza
DEF T_HEART     EQU 7   ; cuore pieno (HUD)
DEF T_HEART_E   EQU 8   ; cuore vuoto (HUD)
DEF T_HEART_H   EQU 9   ; mezzo cuore (HUD)
DEF T_GAME      EQU 10  ; prima tile del set di gioco (10..127, src/gametiles)
DEF T_MAP       EQU 16  ; 16 tile "a muri sottili" per le mappe (16 + muri)
DEF T_FONT      EQU 32  ; font da ASCII 32 (' ') a 90 ('Z')
DEF T_FOG       EQU 91  ; nebbia: stanza mai visitata (set testo)
DEF T_FSTONE    EQU 92  ; nebbia + pietra del teletrasporto (percezione)
DEF T_FCHEST    EQU 93  ; nebbia + forziere (percezione)
DEF T_MSTONE    EQU 128 ; 16 tile mappa (128 + muri) con la pietra
DEF T_MCHEST    EQU 144 ; 16 tile mappa (144 + muri) con il forziere
DEF T_STAR      EQU 96  ; --- sprite ---
DEF T_MARK      EQU 97
DEF T_KEY       EQU 98
DEF T_SWORD_H   EQU 99  ; spada verso destra (specchiata: sinistra)
DEF T_SWORD_V   EQU 100 ; spada verso l'alto (capovolta: basso)
DEF T_DEVIL     EQU 101 ; diavoletto: 101, 102 = due fotogrammi
DEF T_POOF      EQU 103 ; nuvoletta quando muore
DEF T_MAN       EQU 104 ; omino: 104..109 = giu', su, lato (ognuno: fermo, passo)
DEF T_CASTLE_S  EQU 110 ; castello sulla mappa del mondo (111: conquistato)
DEF T_CURSOR    EQU 112 ; cursore della mappa del mondo (sprite)
DEF T_MAPC      EQU 112 ; tile mappa delle stanze di castello (112 + muri)
DEF FONT_INV    EQU 128 ; offset del font del gioco (HUD, finestre): tile 160..215
DEF FONT_INV_END EQU "W"  ; (' '..'W'; X, Y, Z stanno al posto di '"', '*', '@')
; Il font e' nero (colore 3) su bianco (colore 1). Nella riga dell'HUD la
; palette scambia 1 e 3: lo stesso font e' bianco su nero, e le altre tile
; dell'HUD (cuori, barra, pozione) sono caricate gia' scambiate (HudFix).
DEF HUD_BLANK   EQU " " + FONT_INV  ; nero nell'HUD
; cornice delle finestre (DrawBox): tile nei posti di caratteri non usati
DEF CH_TL EQU "#"
DEF CH_T  EQU "$"
DEF CH_TR EQU "%"
DEF CH_L  EQU "&"
DEF CH_R  EQU "'"
DEF CH_BL EQU ";"
DEF CH_B  EQU "<"
DEF CH_BR EQU "="
DEF CH_BLANK EQU " "    ; interno bianco
DEF CH_CHECK EQU "("    ; segno di spunta (al posto della parentesi)
DEF T_BFLOOR    EQU 216 ; --- biomi (src/biomes.inc): 4 gruppi da 10 ---
DEF T_BFLOOR_OV EQU 226 ; pavimento + cima del muro (del bioma) sotto
DEF T_BWALL     EQU 236
DEF T_BWALL_OV  EQU 246 ; muro + cima del muro (stesso bioma) sotto

; Classi di tile per collisioni e test (TileClassTable)
DEF TC_FLOOR     EQU 0
DEF TC_GATE_OPEN EQU 1
DEF TC_WALL      EQU 2
DEF TC_GATE      EQU 3
DEF TC_SOLID     EQU 4
DEF TC_WATER     EQU 5   ; terreni (terrain.asm): classe = TC_WATER + terreno
DEF TC_LAVA      EQU 6
DEF TC_ICE       EQU 7
DEF TC_CHASM     EQU 8
DEF TC_SAND      EQU 9
DEF TC_BOLT      EQU 10
DEF TC_SHADOW    EQU 11
DEF TC_THORN     EQU 12
DEF TC_SWAMP     EQU 13

; I muri dei biomi sono pensati alti 10 px: la cima sfora di 2 px nella tile
; sopra. Le varianti _OV sono composte cosi': il muro piu' in basso sta davanti.
; RenderScreen sceglie la variante guardando la tile sottostante.

; Dal codice del banco 2: routine del banco 1 (Call1, main.asm)
MACRO FAR1
    push af
    ld a, LOW(\1)
    ld [wFarJp + 1], a
    ld a, HIGH(\1)
    ld [wFarJp + 2], a
    pop af
    call Call1
ENDM

; Font proporzionale (PropRender, ui.asm): quali tile puo' usare. ClearBGMap
; sceglie PM_TEXT da se', LoadGameTiles PM_GAME
DEF PM_TEXT  EQU 1             ; tile 128..255
DEF PM_MAP   EQU 2              ; 160..255 (128..159: segnalini)
DEF PM_TITLE EQU 3              ; le lettere del font che il titolo non usa
DEF PM_GAME  EQU 4              ; lettere libere del font del gioco, 148..159
DEF PM_PAUSE EQU 5              ; e, senza sprite, 128..147
MACRO PROP_MODE
    ld a, \1
    call PropMode
ENDM

; Finestra (DrawBox): colonna, riga, larghezza, altezza
MACRO BOX
    ld bc, (\1) << 8 | (\2)
    ld de, (\3) << 8 | (\4)
    call DrawBox
ENDM
; Stringa del banco 3 a (colonna, riga) della mappa dello schermo
MACRO TEXT
    ld hl, \1
    ld de, _SCRN0 + (\3) * 32 + (\2)
    rst RstPrintStr
ENDM

INCLUDE "title.inc"     ; logo del titolo: da gfx/titolo.png (tools/gen_title.py)

SECTION "Graphics vars", WRAM0
wBoxW:    ds 1
wBoxH:    ds 1
wMapFill: ds 1
wLqCol:   ds 1

SECTION "Map marker pattern", WRAM0, ALIGN[3]
wMapPat:  ds 8                  ; disegno sovrapposto a GenMapTiles (riga per riga)

SECTION "Graphics", ROM0

; Genera a runtime le tile delle mappe: indice = base + maschera dei MURI
; (bit0 N, bit1 E, bit2 S, bit3 W), disegnati come linee sui bordi.
; de = destinazione, a = piano basso dell'interno ($00 = vuoto, $FF = bianco)
GenMapTiles:
    ld [wMapFill], a
    ld c, 0
.tile
    ld b, 0
.row
    ld h, 0
    ld a, b
    and a
    jr nz, .notTop
    bit 0, c
    jr z, .notTop
    ld h, $FF
.notTop
    ld a, b
    cp 7
    jr nz, .notBot
    bit 2, c
    jr z, .notBot
    ld h, $FF
.notBot
    bit 3, c
    jr z, .noW
    ld a, h
    or $80
    ld h, a
.noW
    bit 1, c
    jr z, .noE
    ld a, h
    or $01
    ld h, a
.noE
    ld a, b
    add LOW(wMapPat)            ; allineato: niente riporto
    push de
    ld e, a
    ld d, HIGH(wMapPat)
    ld a, [de]
    pop de
    or h
    ld h, a
    ld a, [wMapFill]
    or h
    ld [de], a
    inc de
    ld a, h
    ld [de], a
    inc de
    inc b
    ld a, b
    cp 8
    jr nz, .row
    inc c
    ld a, c
    cp 16
    jr nz, .tile
    ret

; La grafica sta nel banco 3: queste routine (ROM0) lo mappano finche' copiano.
LoadGraphics:
    call Bank3
    ; tile BG di base (0..9), comuni ai due set
    ld hl, BGTilesGfx
    ld de, _BGLO
    ld bc, BGTilesGfx.end - BGTilesGfx
    call Memcpy
    ld de, _BGLO + T_HEART * 16 ; (solo nell'HUD)
    ld b, 3 * 8
    ASSERT T_HEART_E == T_HEART + 1 && T_HEART_H == T_HEART + 2
    call HudFix
    ; sprite: regione $8000-$87FF, separata dalle tile BG basse
    ld hl, SpriteGfx
    ld de, _VRAM + T_STAR * 16
    ld bc, SpriteGfx.end - SpriteGfx
    call Memcpy
    ASSERT SpriteGfx.end - SpriteGfx == (T_ARROW - T_STAR) * 16
    ld hl, ArrowGfx             ; (nav.asm, ROM0)
    ld bc, ArrowGfx.end - ArrowGfx
    call Memcpy
    call Bank3
    ld hl, Sprite2Gfx           ; freccia dell'arco e anima (weapons.asm)
    ld bc, Sprite2Gfx.end - Sprite2Gfx
    call Memcpy
    ASSERT T_ARROW + 2 == T_SHOT
    ld hl, MagicGfx             ; incantesimi e tomo (magic.asm)
    ld de, _VRAM + T_FIREBALL * 16
    ld bc, MagicGfx.end - MagicGfx
    call Memcpy
    ASSERT T_FIREBALL == ENEMY_TILES
    ; teste degli sprite alti 10 pixel (heads.asm)
    ; (i generatori scrivono sempre tutte le 15 tile, anche vuote)
    ld hl, HeadGfx
    ld de, _VRAM + T_HEAD * 16
    ld bc, (T_EHEAD - T_HEAD) * 16
    call Memcpy
    ld hl, EnemyHeadGfx
    ld bc, (T_SPRITES_END - T_EHEAD) * 16
    call Memcpy
    ; nemici: sprite 0.. (il posto del boss lo riempie PrepareBoss)
    ld hl, EnemyGfx
    ld de, _VRAM
    ld bc, EnemyGfx.end - EnemyGfx
    call Memcpy
    ld hl, EnemyGfx2
    ld de, _VRAM + (T_BOSS + BOSS_TILES) * 16
    ld bc, EnemyGfx2.end - EnemyGfx2
    call Memcpy
    call LoadHighTiles
    ; fall-through

; Tile alte (128..255), condivise: font invertito dell'HUD e biomi. Le
; copre il logo del titolo, che le rimette uscendo. LCD spento; torna col
; banco 1.
LoadHighTiles:
    call Bank3
    ld hl, BiomeTiles
    ld de, _VRAM + T_BFLOOR * 16
    ld bc, BiomeTiles.end - BiomeTiles
    call Memcpy
    ld hl, Font
    ld de, _VRAM + (T_FONT + FONT_INV) * 16
    ld bc, (FONT_INV_END - " " + 1) * 8
    call LoadFont
    jp Bank1

; Logo del titolo (src/title.inc) dalla riga 0 dello schermo, nei posti
; liberi del titolo (TitleRuns). LCD spento. Uscendo dal titolo
; LoadHighTiles e LoadTextTiles rimettono biomi, font invertito e mappe.
LoadTitleLogo:
    call Bank3
    ld hl, TitleRuns
    ld de, TitleGfx
.run
    ld a, [hl+]                 ; prima tile (0 = fine)
    and a
    jr z, .map
    ld c, [hl]                  ; quante
    inc hl
    push hl
    ld l, a                     ; indirizzo: $9000 + t*16 (t < 128), $8000 + t*16
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    bit 7, a
    ld a, HIGH(_VRAM)
    jr nz, .hi
    ld a, HIGH(_BGLO)
.hi
    add h
    ld h, a
.tile
    REPT 16
    ld a, [de]
    ld [hl+], a
    inc de
    ENDR
    dec c
    jr nz, .tile
    pop hl
    jr .run
.map
    ld h, d
    ld l, e
    ASSERT TitleGfx.end == TitleMap
    ld de, _SCRN0
    ld b, TITLE_H
.row
    ld c, 20
.col
    ld a, [hl+]
    ld [de], a
    inc de
    dec c
    jr nz, .col
    ld a, e
    add 32 - 20
    ld e, a
    jr nc, .nc
    inc d
.nc
    dec b
    jr nz, .row
    jp Bank1

; Set "testo" nelle tile BG 10..127: tile delle mappe e font. Per titolo,
; mappe, vittoria. Da chiamare a LCD spento.
LoadTextTiles:
    ld a, DAY_BGP               ; schermate di testo: la riga 17 come le altre
    ldh [hHudBGP], a
    call Bank3
    ld hl, wMapPat
    ld bc, 8
    xor a
    call Memset
    ld de, _BGLO + T_MAP * 16
    xor a
    call GenMapTiles
    ld de, _BGLO + T_MAPC * 16
    ld a, $FF               ; stanze di castello: interno bianco
    call GenMapTiles
    ld hl, FogTile
    ld de, _BGLO + T_FOG * 16
    ld bc, 16
    call Memcpy
    ; segnalini della percezione (pietre, forzieri) su mappa e nebbia
    ld hl, MarkStone
    ld de, _VRAM + T_MSTONE * 16
    call .marks
    ld de, _BGLO + T_FSTONE * 16
    call .fog
    ld hl, MarkChest
    ld de, _VRAM + T_MCHEST * 16
    call .marks
    ld de, _BGLO + T_FCHEST * 16
    call .fog
    ld hl, Font
    ld de, _BGLO + T_FONT * 16
    ld bc, Font.end - Font
    call LoadFont
    jp Bank1

; hl = disegno, de = destinazione: 16 varianti di muri con il segnalino
.marks
    push de
    push hl
    ld de, wMapPat
    ld bc, 8
    call Memcpy
    pop hl
    pop de
    push hl
    xor a
    call GenMapTiles
    pop hl
    ret

; de = destinazione: la nebbia con il segnalino (wMapPat) in bianco
.fog
    ld hl, wMapPat
    ld b, 0
.f
    ld a, [hl+]
    cpl
    ld c, a
    bit 0, b
    ld a, $55               ; righe della nebbia: 2323.. / 3232..
    jr z, .e
    ld a, $AA
.e
    and c
    ld [de], a
    inc de
    ld a, c
    ld [de], a
    inc de
    inc b
    ld a, b
    cp 8
    jr nz, .f
    ret

MarkStone:
    db $00, $10, $38, $7C, $38, $10, $00, $00
MarkChest:
    db $00, $00, $3C, $7E, $66, $7E, $00, $00

FogTile:
    REPT 4
    dw `23232323
    dw `32323232
    ENDR

; Set "gioco" nelle tile BG 10..127 (acqua, ponti, forzieri...). LCD spento.
LoadGameTiles:
    ld hl, PropGame             ; font del gioco a posto, se serve
    call Call2
    call Bank3
    ld hl, GameTilesGfx
    ld de, _BGLO + T_GAME * 16
    ld bc, GameTilesGfx.end - GameTilesGfx
    call Memcpy
    ld hl, GameTilesB
    ld de, _BGLO + T_GAME_B * 16
    ld bc, GameTilesB.end - GameTilesB
    call Memcpy
    ld de, _BGLO + T_ICON_POTION * 16   ; (solo nell'HUD)
    ld b, 8
    call HudFix
    ld hl, EnemyGfx3            ; i nemici nuovi (tile sprite 128..)
    ld de, _VRAM + T_SNAIL * 16
    ld bc, EnemyGfx3.end - EnemyGfx3
    call Memcpy
    ld hl, WaterBase
    ld de, _BGLO + T_WATER * 16
    ld b, 3                     ; riva nera
    call GenLiquid
    ld hl, LavaBase
    ld de, _BGLO + T_LAVA * 16
    ld b, 2                     ; riva grigio scuro
    call GenLiquid
    ld a, [wRace]
    call LoadRaceGfx            ; l'omino della razza (heads.asm)
    call LoadWeaponGfx          ; l'arma impugnata (weapons.asm; torna col banco 1)
    call GenBarTiles            ; barra della stamina (stats.asm)
    ld de, _BGLO + T_BAR * 16
    ld b, 5 * 8
    call HudFix
    jp PlantsAll                ; piante e giganti della stagione

; Le 16 varianti di un liquido (indice = lati con la riva: N=1 E=2 S=4 W=8),
; come in tools/gen_gametiles.py: la riva e' una riga o colonna del colore b,
; e negli angoli fra due rive il pixel d'angolo torna pavimento e quello
; dentro prende la riva. hl = tile base, de = destinazione in VRAM, b = colore.
; LCD spento (si rilegge la VRAM).
MACRO LQCORNER   ; lati, y e maschera del pixel d'angolo, y e maschera di quello dentro
    ld a, e
    and \1
    cp \1
    jr nz, .skip\@
    ld b, 0
    ld a, \2
    ld c, \3
    call LqPix
    ld a, [wLqCol]
    ld b, a
    ld a, \4
    ld c, \5
    call LqPix
.skip\@
ENDM

GenLiquid:
    ld a, b
    ld [wLqCol], a
    push de
    ld c, 16
.dup
    push hl
    push bc
    ld bc, 16
    call Memcpy
    pop bc
    pop hl
    dec c
    jr nz, .dup
    pop hl                      ; hl = variante 0
    ld e, 0                     ; e = lati
.var
    ld a, [wLqCol]
    ld b, a
    bit 0, e
    jr z, .noN
    xor a
    ld c, $FF
    call LqPix
.noN
    bit 2, e
    jr z, .noS
    ld a, 7
    ld c, $FF
    call LqPix
.noS
    bit 3, e
    ld c, $80
    call nz, LqCol
    bit 1, e
    ld c, $01
    call nz, LqCol
    LQCORNER 9, 0, $80, 1, $40      ; N W
    LQCORNER 3, 0, $01, 1, $02      ; N E
    LQCORNER 12, 7, $80, 6, $40     ; S W
    LQCORNER 6, 7, $01, 6, $02      ; S E
    ld a, 16
    rst AddAToHL
    inc e
    ld a, e
    cp 16
    jp nz, .var
    ret

; tutta la colonna c (maschera) del colore b
LqCol:
    xor a
.l
    push af
    call LqPix
    pop af
    inc a
    cp 8
    jr nz, .l
    ret

; pixel della riga a, colonne della maschera c, colore b, nella tile hl.
; Tiene hl, b, c, e; usa a, d.
LqPix:
    push hl
    add a
    rst AddAToHL
    ld a, c
    cpl
    ld d, a
    ld a, [hl]
    and d
    bit 0, b
    jr z, .lo
    or c
.lo
    ld [hl+], a
    ld a, [hl]
    and d
    bit 1, b
    jr z, .hi
    or c
.hi
    ld [hl], a
    pop hl
    ret

; Finestra con la cornice: b = colonna, c = riga, d = larghezza, e = altezza
; (cornice compresa, almeno 3x3), interno bianco. Nel set di tile scelto da
; hFontOfs; anche a LCD acceso (PutChar aspetta la VRAM libera).
DrawBox::
    ld a, d
    ld [wBoxW], a
    ld a, e
    ld [wBoxH], a
    call ScrnAddr
    ld d, h
    ld e, l
    ld bc, CH_TL << 8 | CH_T
    ld a, CH_TR
    call .row
    ld a, [wBoxH]
    sub 2
.mid
    push af
    ld bc, CH_L << 8 | CH_BLANK
    ld a, CH_R
    call .row
    pop af
    dec a
    jr nz, .mid
    ld bc, CH_BL << 8 | CH_B
    ld a, CH_BR
.row
    push af
    ld a, [wBoxW]
    sub 2
    ld l, a
    ld a, b
    call PutChar
.f
    ld a, c
    call PutChar
    dec l
    jr nz, .f
    pop af
    call PutChar
    ld a, [wBoxW]               ; riga dopo: de += 32 - larghezza
    cpl
    add 33
    add e
    ld e, a
    ret nc
    inc d
    ret

; de = posizione sullo schermo: spazi fino alla colonna c (esclusa).
; Preserva bc, hl.
PadTo::
    ld a, e
    and 31
    cp c
    ret nc
    ld a, " "
    call PutChar
    jr PadTo

; Font a 1 bit (banco 3 mappato, LCD spento): hl = sorgente, de = tile di
; ' ', bc = byte. Nero (3) su bianco (1); poi la cornice nei suoi posti.
LoadFont:
    push de
.l
    ld a, $FF
    ld [de], a
    inc de
    ld a, [hl+]
    ld [de], a
    inc de
    dec bc
    ld a, b
    or c
    jr nz, .l
    pop hl
    ld de, (CH_TL - " ") * 16
    add hl, de
    ld d, h
    ld e, l
    ld hl, BoxGfx
    ld bc, 5 * 16
    call Memcpy
    ASSERT CH_T == CH_TL + 1 && CH_TR == CH_TL + 2 && CH_L == CH_TL + 3 && CH_R == CH_TL + 4
    push hl
    ld hl, (CH_BL - CH_R - 1) * 16
    add hl, de
    ld d, h
    ld e, l
    pop hl
    ld bc, 3 * 16
    ASSERT CH_B == CH_BL + 1 && CH_BR == CH_BL + 2
    jp Memcpy

; Tile dell'HUD (LCD spento): de = tile, b = righe (8 per tile). Scambia i
; colori 1 e 3, come fa la palette dell'HUD: si vedono come di giorno.
HudFix::
    ld a, [de]
    inc de
    ld c, a
    ld a, [de]
    xor c
    ld [de], a
    inc de
    dec b
    jr nz, HudFix
    ret

INCLUDE "biomes.inc"

INCLUDE "gametiles.inc"
    ASSERT GameTilesGfx.end > GameTilesGfx   ; Memcpy con bc = 0 copierebbe 64 KB

; coppie (tile del corpo, tile della testa): i generatori aggiungono i loro
; pezzi, heads.asm chiude la lista
SECTION FRAGMENT "Heads", ROM0
HeadPairs:

INCLUDE "sprites.inc"   ; tile base, sprite e font: da gfx/*.png (tools/gen_sprites.py)

; Classe di ogni tile (indice = tile)
SECTION "Tile classes", ROM0, ALIGN[8]
TileClassTable:
FOR I, 256
    IF I == T_GATE_OPEN
        db TC_GATE_OPEN
    ELIF I == T_FLOOR || I == T_BRIDGE_H || I == T_BRIDGE_V || (I >= T_BFLOOR && I < T_BWALL)
        db TC_FLOOR
    ELIF I >= T_BWALL || I == T_BOULDER || I == T_CHEST || I == T_CHEST_OPEN || (I >= T_BIGTREE && I < T_BIGSHROOM + 4) || (I >= T_SHRINE && I <= T_TELE_ON)
        db TC_WALL
    ELIF I == RAW_WATER || I == RAW_TWATER || (I >= T_WATER && I < T_WATER + 16)
        db TC_WATER
    ELIF I == RAW_TLAVA || (I >= T_LAVA && I < T_LAVA + 16)
        db TC_LAVA
    ELIF I == T_TICE
        db TC_ICE
    ELIF I == T_TCHASM
        db TC_CHASM
    ELIF I == T_TSAND || I == T_THAZE
        db TC_SAND
    ELIF I == T_TBOLT
        db TC_BOLT
    ELIF I == T_TSHADOW
        db TC_SHADOW
    ELIF I == T_TTHORN
        db TC_THORN
    ELIF I == T_TSWAMP
        db TC_SWAMP
    ELSE
        db TC_SOLID
    ENDC
ENDR

; Vettori RST: le routine chiamate piu' spesso. "rst" e' un byte invece dei
; tre di "call"; quelle corte stanno tutte nel vettore, le altre ci saltano.
; Il $38 resta libero: e' quello che esegue il byte $FF.
SECTION "RST 00", ROM0[$00]
; a = tile -> a = classe (TC_*)
TileClass:
    push hl
    ld h, HIGH(TileClassTable)
    ld l, a
    ld a, [hl]
    pop hl
    ret

SECTION "RST 08", ROM0[$08]
; hl += a. Usa a.
AddAToHL:
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ret

SECTION "RST 10", ROM0[$10]
RstRandMod:
    jp RandMod

SECTION "RST 18", ROM0[$18]
RstPrintStr:
    jp PrintStr

SECTION "RST 20", ROM0[$20]
RstRand:
    jp Rand

SECTION "RST 28", ROM0[$28]
; a = effetto (SFX_*)
PlaySfx::
    inc a
    ld [wSfxReq], a
    ret

SECTION "RST 30", ROM0[$30]
RstBufAddr:
    jp BufAddr
