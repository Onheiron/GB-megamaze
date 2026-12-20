; =============================================================================
; tops.asm - la cima delle piante davanti alle tile speciali
;
; Un muro di bioma e' alto 10 px: la cima sfora di 2 px nella tile sopra, e
; per il pavimento e per un altro muro ci sono le varianti _OV. Sopra una
; pianta pero' puo' esserci una tile speciale (forziere, masso, pietra,
; acqua, ponte, terreno...): per quelle non ci sono varianti, e la cima si
; perdeva. Qui, entrando nella stanza, si compongono in VRAM le tile che
; servono (tile speciale + cima del bioma sotto), al massimo TOP_SLOTS, nelle
; tile BG TOP_BASE.. del set di gioco, libere.
;
; wBGBuf non cambia: il gioco continua a vedere la tile vera (classe, forziere
; da aprire...). Cambia solo cio' che va sullo schermo: TopXlate traduce la
; tile di una delle posizioni registrate nella sua composta (in Enqueue, in
; ApplyPhaseNow e qui). Per forziere, pietra sacra e teletrasporto si compone
; anche lo stato dopo (aperto, usata, attiva). Le piante cambiano fotogramma:
; RefreshTop (da AnimPlants, nel VBlank, uno slot per fotogramma) rifa' le
; due righe della cima.
; Le tile animate (lampioni, fuochi, tempesta, giganti) restano escluse.
; =============================================================================

DEF TOP_BASE  EQU 120
DEF TOP_SLOTS EQU 8
DEF TOP_POS   EQU 12
    ASSERT TOP_BASE >= T_BAR + 5 && TOP_BASE + TOP_SLOTS <= 128
DEF TOP_SLOT_B EQU 6            ; per slot: tile, bioma, righe 6-7 (4 byte)

SECTION "Top vars", WRAM0
wTopN:   ds 1                   ; slot usati
wTopS:   ds TOP_SLOTS * TOP_SLOT_B
wTopP:   ds 1                   ; posizioni usate
wTopXY:  ds TOP_POS * 3         ; x, y, bioma del muro sotto
wTopT:   ds 1
wTopB:   ds 1

SECTION "Top code", ROM0

; 1 per le tile del set di gioco che possono avere la cima davanti
TopOk:
    FOR I, T_GAME, T_BAR
        IF I == T_PEN || (I >= T_LAMP && I <= T_FIRE + 1) || I == T_THAZE || I == T_THAZEB || (I >= T_BIGTREE && I < T_BIGSHROOM + 4)
            db 0
        ELSE
            db 1
        ENDC
    ENDR

; A LCD spento, dopo la copia di wBGBuf in VRAM (ShowGameScreen)
SetupTops::
    xor a
    ld [wTopN], a
    ld [wTopP], a
    ld c, 0
.row
    ld b, 0
.col
    push bc
    call .cell
    pop bc
    inc b
    ld a, b
    cp MAZE_TW
    jr nz, .col
    inc c
    ld a, c
    cp MAZE_TH - 1
    jr nz, .row
    ; le tile composte
    ld a, [wTopN]
    and a
    ret z
    ld c, 0
.slot
    push bc
    call .build
    pop bc
    inc c
    ld a, [wTopN]
    cp c
    jr nz, .slot
    ; e le posizioni sullo schermo
    ld a, [wTopP]
    ld c, a
    ld hl, wTopXY
.pos
    push bc
    ld b, [hl]
    inc hl
    ld a, [hl+]
    inc hl
    push hl
    ld c, a
    rst RstBufAddr
    ld a, [hl]
    call TopXlate
    push af
    call ScrnAddr
    pop af
    ld [hl], a
    pop hl
    pop bc
    dec c
    jr nz, .pos
    ret

; b, c: se la tile ha un muro di bioma sotto ed e' una tile speciale, la
; registra (posizione e slot, anche per lo stato dopo)
.cell
    inc c
    rst RstBufAddr
    dec c
    ld a, [hl]
    sub T_BWALL
    ret c
    cp 10
    jr c, .wall
    sub T_BWALL_OV - T_BWALL
    ret c
    cp 10
    ret nc
.wall
    ld [wTopB], a
    rst RstBufAddr
    ld a, [hl]
    cp T_GAME
    ret c
    cp T_BAR
    ret nc
    ld [wTopT], a
    sub T_GAME
    ld hl, TopOk
    rst AddAToHL
    ld a, [hl]
    and a
    ret z
    ld a, [wTopP]
    cp TOP_POS
    ret nc
    inc a
    ld [wTopP], a
    dec a
    ld e, a
    add a
    add e
    ld hl, wTopXY
    rst AddAToHL
    ld [hl], b
    inc hl
    ld [hl], c
    inc hl
    ld a, [wTopB]
    ld [hl], a
    ld a, [wTopT]
    call .add
    ld a, [wTopT]
    ld e, T_CHEST_OPEN
    cp T_CHEST
    jr z, .succ
    ld e, T_SHRINE_USED
    cp T_SHRINE
    jr z, .succ
    ld e, T_TELE_ON
    cp T_TELE
    ret nz
.succ
    ld a, e
    ; fall-through
; a = tile, wTopB = bioma: nuovo slot se non c'e' gia' (e se c'e' posto)
.add
    ld e, a
    ld a, [wTopB]
    ld d, a
    call TopFind
    ret nc
    ld a, [wTopN]
    cp TOP_SLOTS
    ret nc
    inc a
    ld [wTopN], a
    dec a
    ld l, a
    add a
    add l
    add a                       ; * 6
    ld hl, wTopS
    rst AddAToHL
    ld [hl], e
    inc hl
    ld [hl], d
    ret

; c = slot: copia la tile vera nello slot, ne tiene le righe 6-7, compone
.build
    ld a, c
    add a
    add c
    add a
    ld hl, wTopS
    rst AddAToHL
    push hl
    ld a, [hl]                  ; tile vera
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, _BGLO
    add hl, de
    push hl
    ld a, c
    add TOP_BASE
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, de
    ld d, h
    ld e, l
    pop hl
    push bc
    ld bc, 16
    call Memcpy                 ; hl = tile vera + 16
    pop bc
    ld de, -4
    add hl, de
    ld d, h
    ld e, l                     ; de = righe 6-7 della tile vera
    pop hl
    inc hl
    inc hl                      ; hl = le 4 byte dello slot
    REPT 4
    ld a, [de]
    inc de
    ld [hl+], a
    ENDR
    jp TopMerge

; e = tile, d = bioma -> carry se non c'e' uno slot, altrimenti a = slot
TopFind:
    ld a, [wTopN]
    and a
    scf
    ret z
    push bc
    push hl
    ld b, a
    ld c, 0
    ld hl, wTopS
.l
    ld a, [hl+]
    cp e
    jr nz, .n
    ld a, [hl]
    cp d
    jr z, .found
.n
    ld a, TOP_SLOT_B - 1
    rst AddAToHL
    inc c
    dec b
    jr nz, .l
    pop hl
    pop bc
    scf
    ret
.found
    ld a, c
    pop hl
    pop bc
    and a
    ret

; c = slot (VRAM accessibile): righe 6-7 = tile vera + cima del bioma sotto
; (presa dalla tile "pavimento + cima" del bioma, gia' del fotogramma giusto)
TopMerge:
    ld a, c
    add a
    add c
    add a
    ld hl, wTopS + 1
    rst AddAToHL
    ld a, [hl+]                 ; bioma
    push hl                     ; righe salvate
    add T_BFLOOR_OV
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, _VRAM + 12
    add hl, de
    ld d, h
    ld e, l                     ; de = righe 6-7 della cima
    ld a, c
    add TOP_BASE
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld bc, _BGLO + 12
    add hl, bc                  ; hl = righe 6-7 dello slot
    pop bc                      ; bc = righe salvate
    REPT 2
    ld a, [de]                  ; cima: piano basso
    ldh [hTmp], a
    inc de
    ld a, [de]                  ; piano alto
    dec de
    push de
    ld d, a
    ldh a, [hTmp]
    ld e, a
    or d
    cpl
    ldh [hTmp], a               ; ~maschera della cima
    ld a, [bc]
    inc bc
    push hl
    ld hl, hTmp
    and [hl]
    pop hl
    or e
    ld [hl+], a
    ld a, [bc]
    inc bc
    push hl
    ld hl, hTmp
    and [hl]
    pop hl
    or d
    ld [hl+], a
    pop de
    inc de
    inc de
    ENDR
    ret

; Nel VBlank (AnimPlants, dopo aver copiato le piante): ricompone le cime
RefreshTop::                    ; a = slot (uno per fotogramma: ~2 righe)
    ld c, a
    ld a, [wTopN]
    cp c
    ret z                       ; slot non usato
    ret c
    jr TopMerge

; a = tile da mettere in (b, c) -> a = la sua composta, se c'e'.
; Conserva bc, de, hl.
TopXlate::
    push hl
    ld l, a
    ld a, [wTopP]
    and a
    jr z, .no
    push de
    push bc
    ld e, a
    ld a, l
    push af
    ld hl, wTopXY
.l
    ld a, [hl+]
    cp b
    jr nz, .n2
    ld a, [hl]
    cp c
    jr z, .pos
.n2
    inc hl
    inc hl
    dec e
    jr nz, .l
    pop af
    pop bc
    pop de
    pop hl
    ret
.pos
    inc hl
    ld d, [hl]                  ; bioma
    pop af
    ld e, a
    call TopFind
    jr c, .keep
    add TOP_BASE
    pop bc
    pop de
    pop hl
    ret
.keep
    ld a, e
    pop bc
    pop de
    pop hl
    ret
.no
    ld a, l
    pop hl
    ret
