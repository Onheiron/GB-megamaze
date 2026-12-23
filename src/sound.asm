; =============================================================================
; Musica ed effetti sonori
;
; Il motore gira sull'interruzione del timer (64 Hz), non sul VBlank: cosi'
; la musica continua anche a LCD spento, mentre si genera una stanza.
; I dati (brani, effetti, tabelle) stanno nel banco 2. Il resto del gioco
; tiene sempre mappato il banco 1: solo questa interruzione passa al banco 2
; per leggere la musica e rimette il banco 1 prima di uscire. Nessun altro
; codice cambia banco, quindi non serve ricordare quello di prima.
;
; Per non rubare tempo al VBlank (quando il gioco scrive in VRAM), un tick
; che cade fra la riga 120 e la fine del VBlank si rifa' 4 ms dopo, appena
; finito il VBlank, e quello seguente torna sulla griglia: le righe durano
; sempre un numero intero di tick (wSongTempo), e il tempo resta regolare.
; L'interruzione riabilita subito le altre, cosi' il cambio di palette
; dell'HUD (STAT, riga 136) resta puntuale.
;
; Canali: 1 accompagnamento (e effetti), 2 melodia, 3 basso (onda),
; 4 percussioni (e effetti). Un effetto sul canale 1 o 4 zittisce la musica
; di quel canale finche' dura.
;
; Flusso di un canale (byte):
;   $00        pausa
;   $01..$7F   nota (indice di NoteTab, + trasposizione)
;   $80..$9F   durata delle note seguenti: (b & $1F) + 1 righe (sedicesimi)
;   $A0..$BF   strumento (b & $1F)
;   $F0 w      chiama una sequenza (un livello), $F1 ritorna
;   $F2 w      salta (il brano si ripete)
;   $F3 t      trasposizione del canale (con segno)
; Sul canale 4 le note sono percussioni: 1 charleston, 2 cassa, 3 rullante.
;
; Il brano si adatta al gioco (UpdateMood):
;   livello -> dal 6 un tick in meno per riga, un semitono piu' su ogni
;              3 livelli, percussioni via via piu' ricche
;   notte   -> un tick in piu' per riga, piu' piano, niente percussioni
; =============================================================================

DEF SND_DEFER_LY EQU 120     ; un tick finisce prima del VBlank
DEF CH_SIZE     EQU 8
DEF SONG_NONE   EQU $FE        ; silenzio

SECTION "Timer vector", ROM0[$50]
    jp SoundISR

SECTION "Sound engine", ROM0

; Da chiamare a interruzioni spente, all'avvio
SoundInit::
    ld a, $80
    ldh [rNR52], a          ; audio acceso
    ld a, $77
    ldh [rNR50], a
    ld a, $FF
    ldh [rNR51], a
    xor a
    ldh [rNR30], a
    ld hl, WaveTab
    ld c, LOW(_AUD3WAVERAM)
.wave
    ld a, [hl+]
    ldh [c], a
    inc c
    ld a, c
    cp LOW(_AUD3WAVERAM) + 16
    jr nz, .wave
    ld a, $80
    ldh [rNR30], a
    ld a, SONG_NONE
    ld [wCurSong], a
    inc a
    ld [wMusReq], a         ; parte in silenzio
    ld a, 3
    ld [wDrumMax], a
    ; timer: 4096 Hz / 64 = 64 Hz
    ld a, 256 - 64
    ldh [rTMA], a
    ldh [rTIMA], a
    ld a, %100
    ldh [rTAC], a
    ret

; a = brano (SONG_*): riparte solo se cambia
PlayMusic::
    ld hl, wCurSong
    cp [hl]
    ret z
    ld [hl], a
    inc a
    ld [wMusReq], a
    ret


; Umore della musica dal livello e dall'ora (ogni frame: costa poco)
UpdateMood::
    ldh a, [hLevel]             ; 1..10
    dec a
    ld c, a
    ld b, 3
    call DivB
    ld [wGTrans], a             ; (L - 1) / 3
    ld a, c
    cp 5
    ld a, 0
    adc a                       ; (c se L < 6)
    xor 1                       ; dal livello 6: un tick in meno per riga
    ld [wTempoAdd], a
    ; percussioni
    ldh a, [hLevel]
    ld c, 1
    cp 2
    jr c, .d
    inc c
    cp 4
    jr c, .d
    inc c
.d
    ld a, [wCurSong]
    cp SONG_CASTLE          ; castelli e boss: sempre tutte
    jr c, .notBig
    ld c, 3
.notBig
    xor a
    ldh [hNight], a
    ldh a, [hPhase]
    cp PH_NIGHT
    jr nz, .day
    ld a, [wCurSong]
    cp SONG_CASTLE
    jr nc, .day             ; il combattimento non si addormenta
    ld a, 1
    ldh [hNight], a
    ld c, 0
.day
    ld a, c
    ld [wDrumMax], a
    ret

; LoadScreen: il brano della stanza (boss, guardiano, castello o bioma)
SelectMusic::
    ldh a, [hBossT]
    and a
    jr z, .noBoss
    cp BT_MINI
    ld b, SONG_GUARDIAN
    jr nc, .play
    ldh a, [hBossTh]             ; boss: il brano dipende dal tema
    ld hl, BossSongTab
    rst AddAToHL
    ld a, [hl]
    add SONG_KING
    jp PlayMusic
.noBoss
    call CurCellMask
    and a
    ld b, SONG_CASTLE
    jr nz, .play
    call RoomBiome
    add SONG_BIOME0
    jp PlayMusic
.play
    ld a, b
    jp PlayMusic

; Titolo e menu: umore neutro
NeutralMood::
    xor a
    ld [wTempoAdd], a
    ld [wGTrans], a
    ldh [hNight], a
    ld a, 3
    ld [wDrumMax], a
    ret

SoundISR:
    push af
    ld a, [wSndBusy]
    and a
    jr nz, .skip                ; (un tick ancora in corso: si salta)
    ldh a, [rLCDC]
    bit 7, a
    jr z, .run
    ldh a, [rLY]
    cp SND_DEFER_LY
    jr c, .run
    ; vicino al VBlank: si riprova fra 4 ms (16 conteggi a 4096 Hz), appena
    ; dopo il VBlank. Il ritardo e' piccolo e non si accumula.
    ld a, 256 - 16
    ldh [rTIMA], a
    ld a, 1
    ld [wSndLate], a
.skip
    pop af
    reti
.run
    ld a, [wSndLate]
    and a
    jr z, .onTime
    ; il tick dopo torna sulla griglia: 64 - 16 conteggi da adesso
    xor a
    ld [wSndLate], a
    ld a, 256 - 48
    ldh [rTIMA], a
.onTime
    ld a, 1
    ld [wSndBusy], a
    push bc
    push de
    push hl
    ld a, BANK("Music data")
    ld [rROMB0], a
    ei
    call SoundTick
    ldh a, [hCurBank]       ; il banco di prima (di solito il 1)
    ld [rROMB0], a
    pop hl
    pop de
    pop bc
    xor a
    ld [wSndBusy], a
    pop af
    reti

SoundTick:
    ld hl, wMusReq
    ld a, [hl]
    ld [hl], 0
    and a
    call nz, StartSong
    ld hl, wSfxReq
    ld a, [hl]
    ld [hl], 0
    and a
    call nz, StartSfx
    call Sfx1Step
    call Sfx4Step
    ; tempo: una riga ogni wSongTempo tick (sempre un numero intero, cosi'
    ; le note uguali durano uguale); dal livello 6 un tick in meno, di
    ; notte uno in piu'
    ld hl, wTempoAcc
    dec [hl]
    ret nz
    ld a, [wTempoAdd]
    cpl
    inc a
    ld b, a
    ld a, [wSongTempo]
    add b
    ld b, a
    ldh a, [hNight]
    add b
    ld [hl], a
    xor a
.ch
    ld [wScCh], a
    call ChanRow
    ld a, [wScCh]
    inc a
    cp 4
    jr nz, .ch
    ret

; hl = struttura del canale wScCh
ChanPtr:
    ld a, [wScCh]
    add a
    add a
    add a
    ld hl, wChans
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ret

ChanRow:
    call ChanPtr
    push hl
    ld de, 4                    ; attesa
    add hl, de
    dec [hl]
    pop hl
    ret nz                      ; quasi sempre: niente da fare
    push hl
    ld de, wSc
    call Copy8
    call ChanRun
    pop de
    ld hl, wSc
    ; fall-through

; hl -> de, 8 byte
Copy8:
    REPT CH_SIZE
    ld a, [hl+]
    ld [de], a
    inc de
    ENDR
    ret

ChanRun:
    ld a, [wScPtr]
    ld e, a
    ld a, [wScPtr + 1]
    ld d, a
.next
    ld a, [de]
    inc de
    cp $80
    jr c, .note
    cp $A0
    jr c, .len
    cp $C0
    jr c, .inst
    cp $F0
    jr z, .call
    cp $F1
    jr z, .ret
    cp $F2
    jr z, .jump
    ; $F3: trasposizione
    ld a, [de]
    inc de
    ld [wScTrans], a
    jr .next
.len
    and $1F
    inc a
    ld [wScLen], a
    jr .next
.inst
    and $1F
    ld [wScInst], a
    jr .next
.call
    ld a, [de]
    inc de
    ld l, a
    ld a, [de]
    inc de
    ld h, a
    ld a, e
    ld [wScRet], a
    ld a, d
    ld [wScRet + 1], a
    ld d, h
    ld e, l
    jr .next
.ret
    ld a, [wScRet]
    ld e, a
    ld a, [wScRet + 1]
    ld d, a
    jr .next
.jump
    ld a, [de]
    inc de
    ld l, a
    ld a, [de]
    ld d, a
    ld e, l
    jr .next
.note
    ld b, a
    ld a, e
    ld [wScPtr], a
    ld a, d
    ld [wScPtr + 1], a
    ld a, [wScLen]
    ld [wScWait], a
    ld a, b
    ; fall-through

; a = nota del canale wScCh
PlayNote:
    ld b, a
    ld a, [wScCh]
    cp 3
    jp z, .drum
    cp 2
    jr z, .wave
    and a
    jr nz, .free
    ld a, [wSfx1Ptr + 1]
    and a
    ret nz                  ; il canale 1 e' dell'effetto
.free
    ld a, [wScCh]
    and a
    ld c, LOW(rNR10) + 1    ; NR11
    jr z, .pulse
    ld c, LOW(rNR22) - 1    ; NR21
.pulse
    ld a, b
    and a
    jr z, .rest
    call NoteFreq           ; de = frequenza
    call InstPtr            ; hl = strumento
    ld a, [hl+]
    ldh [c], a              ; duty
    inc c
    ldh a, [hNight]
    and a
    ld a, [hl]
    jr z, .env
    ; di notte meta' volume
    ld b, a
    and $E0
    rrca
    ld h, a
    ld a, b
    and $0F
    or h
.env
    ldh [c], a
    inc c
    ld a, e
    ldh [c], a
    inc c
    ld a, d
    or $80
    ldh [c], a
    ret
.rest
    inc c
    xor a
    ldh [c], a              ; volume 0 (spegne il canale)
    inc c
    inc c
    ld a, $80
    ldh [c], a
    ret
.wave
    ld a, b
    and a
    jr z, .waveRest
    call NoteFreq
    call InstPtr
    inc hl
    ldh a, [hNight]
    and a
    ld a, [hl]
    jr z, .wvol
    ld a, $40               ; di notte meta' volume
.wvol
    ld b, a
    ; (sul DMG riavviare l'onda mentre suona puo' rovinarne la RAM:
    ; prima la si spegne)
    xor a
    ldh [rNR30], a
    ld a, $80
    ldh [rNR30], a
    ld a, b
    ldh [rNR32], a
    ld a, e
    ldh [rNR32 + 1], a
    ld a, d
    or $80
    ldh [rNR32 + 2], a
    ret
.waveRest
    xor a
    ldh [rNR32], a
    ret
.drum
    ld a, b
    and a
    ret z
    ld a, [wDrumMax]
    cp b
    ret c
    ld a, [wSfx4Ptr + 1]
    and a
    ret nz
    ld a, b
    dec a
    add a
    ld hl, DrumTab
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hl+]
    ldh [rNR42], a
    ld a, [hl]
    ldh [rNR42 + 1], a
    ld a, $80
    ldh [rNR44], a
    ret

; b = nota -> de = frequenza (con le trasposizioni). Conserva c.
NoteFreq:
    ld a, [wScTrans]
    add b
    ld b, a
    ld a, [wGTrans]
    add b
    add a
    ld hl, NoteTab - 2
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hl+]
    ld e, a
    ld d, [hl]
    ret

; -> hl = strumento corrente (duty, envelope). Conserva c, de.
InstPtr:
    ld a, [wScInst]
    add a
    ld hl, InstTab
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ret

; a = brano + 1
StartSong:
    dec a
    cp SONG_NONE
    jr nz, .song
    ld hl, SilentSong
    jr .load
.song
    ld l, a
    ld h, 0
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, de              ; * 9
    ld de, SongTab
    add hl, de
.load
    ld a, [hl+]
    ld [wSongTempo], a
    ld a, 1
    ld [wTempoAcc], a       ; prima riga subito
    ld de, wChans
    ld b, 4
.ch
    ld a, [hl+]
    ld [de], a              ; ptr
    inc de
    ld a, [hl+]
    ld [de], a
    inc de
    xor a
    ld [de], a              ; ritorno
    inc de
    ld [de], a
    inc de
    inc a
    ld [de], a              ; attesa
    inc de
    ld [de], a              ; durata
    inc de
    xor a
    ld [de], a              ; strumento
    inc de
    ld [de], a              ; trasposizione
    inc de
    dec b
    jr nz, .ch
    ; silenzio
    ld a, [wSfx1Ptr + 1]
    and a
    jr nz, .s2
    xor a
    ldh [rNR12], a
    ld a, $80
    ldh [rNR14], a
.s2
    xor a
    ldh [rNR22], a
    ldh [rNR32], a
    ld a, $80
    ldh [rNR24], a
    ld a, [wSfx4Ptr + 1]
    and a
    ret nz
    xor a
    ldh [rNR42], a
    ld a, $80
    ldh [rNR44], a
    ret

; a = effetto + 1
StartSfx:
    dec a
    add a
    ld hl, SfxTab
    add l
    ld l, a
    adc h
    sub l
    ld h, a
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ld a, [hl+]             ; canale (bit 0) e priorita' (bit 4..7)
    ld b, a
    and $F0
    ld c, a
    bit 0, b
    jr nz, .ch4
    ld a, [wSfx1Ptr + 1]
    and a
    jr z, .go1
    ld a, [wSfx1Pri]
    cp c
    jr c, .go1
    ret nz                  ; ne suona gia' uno piu' importante
.go1
    ld a, c
    ld [wSfx1Pri], a
    ld a, l
    ld [wSfx1Ptr], a
    ld a, h
    ld [wSfx1Ptr + 1], a
    ld a, 1
    ld [wSfx1Wait], a
    ret
.ch4
    ld a, [wSfx4Ptr + 1]
    and a
    jr z, .go4
    ld a, [wSfx4Pri]
    cp c
    jr c, .go4
    ret nz
.go4
    ld a, c
    ld [wSfx4Pri], a
    ld a, l
    ld [wSfx4Ptr], a
    ld a, h
    ld [wSfx4Ptr + 1], a
    ld a, 1
    ld [wSfx4Wait], a
    ret

; passo: durata, NR10, NR11, NR12, NR13, NR14 (durata 0 = fine)
Sfx1Step:
    ld a, [wSfx1Ptr + 1]
    and a
    ret z
    ld hl, wSfx1Wait
    dec [hl]
    ret nz
    ld h, a
    ld a, [wSfx1Ptr]
    ld l, a
    ld a, [hl+]
    and a
    jr z, .end
    ld [wSfx1Wait], a
    ld c, LOW(rNR10)
    ld b, 5
.r
    ld a, [hl+]
    ldh [c], a
    inc c
    dec b
    jr nz, .r
    ld a, l
    ld [wSfx1Ptr], a
    ld a, h
    ld [wSfx1Ptr + 1], a
    ret
.end
    xor a
    ld [wSfx1Ptr + 1], a
    ldh [rNR10], a
    ldh [rNR12], a
    ld a, $80
    ldh [rNR14], a
    ret

; passo: durata, NR42, NR43, NR44 (durata 0 = fine)
Sfx4Step:
    ld a, [wSfx4Ptr + 1]
    and a
    ret z
    ld hl, wSfx4Wait
    dec [hl]
    ret nz
    ld h, a
    ld a, [wSfx4Ptr]
    ld l, a
    ld a, [hl+]
    and a
    jr z, .end
    ld [wSfx4Wait], a
    ld a, [hl+]
    ldh [rNR42], a
    ld a, [hl+]
    ldh [rNR42 + 1], a
    ld a, [hl+]
    ldh [rNR44], a
    ld a, l
    ld [wSfx4Ptr], a
    ld a, h
    ld [wSfx4Ptr + 1], a
    ret
.end
    xor a
    ld [wSfx4Ptr + 1], a
    ldh [rNR42], a
    ld a, $80
    ldh [rNR44], a
    ret

; forma d'onda del basso: un triangolo morbido
WaveTab:
    db $01, $23, $45, $67, $89, $AB, $CD, $EF
    db $FE, $DC, $BA, $98, $76, $54, $32, $10

INCLUDE "music.inc"

SECTION "Sound vars", WRAM0
wSndBusy:   ds 1
wSndLate:   ds 1
wMusReq:    ds 1            ; brano + 1 da far partire (0 nessuna richiesta)
wSfxReq:    ds 1            ; effetto + 1
wCurSong::  ds 1
wSongTempo: ds 1
wTempoAcc:  ds 1
wTempoAdd:  ds 1
wGTrans:    ds 1
wDrumMax:   ds 1
wChans:     ds 4 * CH_SIZE
wSc:                        ; canale corrente (copia)
wScPtr:     ds 2
wScRet:     ds 2
wScWait:    ds 1
wScLen:     ds 1
wScInst:    ds 1
wScTrans:   ds 1
wScCh:      ds 1
wSfx1Ptr:   ds 2
wSfx1Wait:  ds 1
wSfx1Pri:   ds 1
wSfx4Ptr:   ds 2
wSfx4Wait:  ds 1
wSfx4Pri:   ds 1
