; =============================================================================
; creatures.asm - i mostri nuovi e gli stati alterati
;
;   chiocciola     lentissima, armatura alta, l'omino non ci passa attraverso.
;                  Se l'omino la guarda si chiude e si ferma (e non morde); se
;                  si gira a meno di 4 tile gli sputa acido, che passa la difesa.
;   palla chiodata rotola piano; allineata con l'omino (riga o colonna, senza
;                  muri in mezzo) carica velocissima fino al muro, passandogli
;                  attraverso; contro il muro resta stordita, ferma e innocua.
;   scorpione      la puntura avvelena, indebolisce o da' la nausea
;   ragno          come lo scorpione, piu' veloce e meno forte: frenesia,
;                  cecita' o confusione
;   mago           si teletrasporta e lancia incantesimi: fuoco, ghiaccio
;                  (rallenta), silenzio, confusione, cecita', teletrasporto
;   strega         da vicino lancia pozioni (nausea, debolezza, frenesia,
;                  veleno, silenzio); ferita, a volte beve e si cura
;   vampiro        vola come il pipistrello; vicino all'omino diventa uomo,
;                  lo morde e recupera meta' del danno
;
; Stati alterati (secondi in wAfl, uno per stato; ricevuto di nuovo riparte):
;   frenesia    si corre sempre (e si paga la stamina)
;   debolezza   attacco della spada dimezzato
;   veleno      mezzo cuore ogni POISON_EVERY secondi (non uccide: lascia
;               almeno mezzo cuore)
;   cecita'     la stanza e' buia come di notte
;   silenzio    niente incantesimi
;   nausea      niente pozioni
;   confusione  le mappe sono tutte nebbia, senza segnalini
;   lentezza    (scheggia di ghiaccio) passo dimezzato
; Ricevuto uno stato, il nome compare nell'HUD; finche' dura, la sua
; iniziale sta nell'ultima colonna dell'HUD.
; =============================================================================

DEF AF_HASTE   EQU 0
DEF AF_WEAK    EQU 1
DEF AF_POISON  EQU 2
DEF AF_BLIND   EQU 3
DEF AF_MUTE    EQU 4
DEF AF_NAUSEA  EQU 5
DEF AF_CONFUSE EQU 6
DEF AF_SLOW    EQU 7
DEF NUM_AF     EQU 8
DEF POISON_EVERY EQU 3

DEF SPIT_R     EQU 33           ; la chiocciola sputa entro 4 tile
DEF SNAIL_CD   EQU 100
DEF CHARGE_SPD EQU 144          ; carica: 2-3 pixel a frame
DEF DAZE_TIME  EQU 100
DEF SPIKE_R    EQU 80           ; la palla vede fino a 10 tile
DEF MAGE_CD    EQU 80
DEF MAGE_R     EQU 72
DEF WITCH_CD   EQU 90
DEF BREW_R     EQU 41
DEF VAMP_R     EQU 24

SECTION "Creature vars", WRAMX
wAfl::       ds NUM_AF
wAflF:       ds 1                ; frame del secondo
wAflP:       ds 1                ; secondi dall'ultimo morso del veleno
wLastDmg::  ds 1                ; mezzi cuori dell'ultimo colpo subito

SECTION "Creature code", ROM0

; -----------------------------------------------------------------------------
; Stati alterati
; -----------------------------------------------------------------------------
FxClear::
    ld hl, wAfl
    ld bc, NUM_AF + 2
    xor a
    jp Memset

; Ogni frame di gioco
FxTick:
    ld hl, wAflF
    inc [hl]
    ld a, [hl]
    cp 60
    ret c
    ld [hl], 0
    ; veleno
    ld a, [wAfl + AF_POISON]
    and a
    jr z, .np
    ld hl, wAflP
    inc [hl]
    ld a, [hl]
    cp POISON_EVERY
    jr c, .np
    ld [hl], 0
    ldh a, [hHearts]
    cp 2
    jr c, .np
    dec a
    ldh [hHearts], a
    ld a, SFX_HURT
    rst PlaySfx
    ldh a, [hToast]
    and a
    call z, DrawHUD
.np
    ld hl, wAfl
    ld c, 0
.l
    ld a, [hl]
    and a
    jr z, .n
    dec [hl]
    jr nz, .n
    push hl
    push bc
    ld a, c
    call FxEnded
    pop bc
    pop hl
.n
    inc hl
    inc c
    ld a, c
    cp NUM_AF
    jr nz, .l
    ret

; a = stato finito
FxEnded:
    cp AF_BLIND
    call z, BlindOff
    ldh a, [hToast]
    and a
    ret nz                      ; l'HUD si ridisegna a fine messaggio
    jp DrawHUD

; a = stato (AF_*): parte (o riparte) e lo si annuncia
FxGive::
    ld c, a
    cp AF_BLIND
    call z, BlindOn
    ld a, c
    ld hl, FxTimes
    rst AddAToHL
    ld b, [hl]
    ld a, c
    ld hl, wAfl
    rst AddAToHL
    ld [hl], b
    ld a, c
    add a
    ld hl, FxNames
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    call ShowToast
    ld a, SFX_CURSE
    rst PlaySfx
    ret

FxTimes:                        ; secondi
    db 10, 12, 12, 10, 12, 15, 15, 5
FxNames:
    dw strFxHaste, strFxWeak, strFxPoison, strFxBlind
    dw strFxMute, strFxNausea, strFxConfuse, strFxSlow
FxChars:                        ; iniziale nell'HUD
    db "HFPBMNCS"            ; (il font invertito arriva a V)

; Cecita' in arrivo (prima di scrivere il tempo): se la stanza non e' gia'
; buia scende il buio come a sera. Preserva bc.
BlindOn:
    ld a, [wAfl + AF_BLIND]
    and a
    ret nz
    call IsDark
    ret z
    push bc
    ld a, 1
    ld [wPalPend], a
    call Relight
    pop bc
    ret

BlindOff:
    call SetPalette
    call IsDark
    ret z                       ; e' notte: resta buio
    jp Relight

; nz se la stanza va mostrata buia a ogni ora (stanza dell'ombra, cecita')
DarkFlag::
    ld a, [wDarkRoom]
    and a
    ret nz
    ld a, [wAfl + AF_BLIND]
    and a
    ret

; -> a = attacco della spada (dimezzato dalla debolezza, almeno 1)
AtkNow::
    ld a, [wAfl + AF_WEAK]
    and a
    ld a, [wAtk]
    ret z
    srl a
    ret nz
    inc a
    ret

; Ultima colonna dell'HUD: l'iniziale del primo stato attivo (DrawHUD)
DrawFxChar::
    ld hl, wAfl
    ld c, 0
.l
    ld a, [hl+]
    and a
    jr nz, .got
    inc c
    ld a, c
    cp NUM_AF
    jr nz, .l
    ret
.got
    ld hl, FxChars
    ld a, c
    rst AddAToHL
    ld a, FONT_INV
    ldh [hFontOfs], a
    ld a, [hl]
    ld de, wBGBuf + HUD_ROW * BUF_W + 19
    call PutChar
    xor a
    ldh [hFontOfs], a
    ret

; Confusione: sulle mappe niente segnalini (solo il cursore, sprite 0)
ConfuseHide::
    ld a, [wAfl + AF_CONFUSE]
    and a
    ret z
    xor a
    ld [wMarkY], a
    ld hl, wShadowOAM + 4
    ld b, 39
.h
    ld [hl+], a
    inc hl
    inc hl
    inc hl
    dec b
    jr nz, .h
    ret

; L'omino colpito da un proiettile (hl = proiettile)
ProjHitPlayer::
    ld de, 6
    add hl, de
    ld a, [hl+]                 ; danno
    ld b, [hl]                  ; effetto
    push bc
    and a
    jr z, .noDmg
    bit 7, b                    ; PFX_PIERCE: si aggiunge la difesa, che
    jr z, .hit                  ; HurtBy toglie
    ld c, a
    ld a, [wDef]
    add c
.hit
    call HurtBy
.noDmg
    pop bc
    ld a, [wDead]
    and a
    ret nz
    ld a, b
    bit 6, a                    ; PFX_WARP
    jp nz, WarpPlayer
    and $3F
    ret z
    dec a
    jp FxGive

; Dopo il morso del mostro corrente: stati alterati, vampiro che si cura
BiteFx:
    ld a, [wDead]
    and a
    ret nz
    ldh a, [hCType]
    cp MT_VAMP
    jr z, .vamp
    ld hl, ScorpFx
    cp MT_SCORP
    jr z, .fx
    ld hl, SpiderFx
    cp MT_SPIDER
    ret nz
.fx
    ld b, 3
    rst RstRandMod
    rst AddAToHL
    ld a, [hl]
    jp FxGive
.vamp
    ld a, [wLastDmg]
    inc a
    srl a                       ; meta' del danno, per eccesso
    ld b, a
    ldh a, [hCType]
    call MonStatPtr
    ld c, [hl]                  ; MS_HP
    ldh a, [hCHP]
    add b
    cp c
    jr c, .h
    ld a, c
.h
    ldh [hCHP], a
    ret

ScorpFx:  db AF_POISON, AF_WEAK, AF_NAUSEA
SpiderFx: db AF_HASTE, AF_BLIND, AF_CONFUSE
WitchFx:  db 1 + AF_NAUSEA, 1 + AF_WEAK, 1 + AF_HASTE, 1 + AF_POISON, 1 + AF_MUTE
MageSpells:                     ; tipo di proiettile, effetto
    db PJ_FIRE, 0
    db PJ_ICE, 1 + AF_SLOW
    db PJ_CURSE, 1 + AF_MUTE
    db PJ_CURSE, 1 + AF_CONFUSE
    db PJ_CURSE, 1 + AF_BLIND
    db PJ_CURSE, PFX_WARP

; Incantesimo del mago: l'omino finisce su una tile a caso della stanza,
; fra quelle che dalla sua raggiunge a piedi (la mappa delle distanze)
WarpPlayer:
    ld a, [wFlowOK]
    and a
    ret z
    ld c, 40
.try
    ld b, MAZE_TW
    rst RstRandMod
    ld d, a
    ld b, MAZE_TH
    rst RstRandMod
    ld e, a
    ld a, [wFlowRd]
    ld l, a
    ld a, [wFlowRd+1]
    ld h, a
    push bc
    push de
    ld bc, 32
    inc e
.m
    dec e
    jr z, .row
    add hl, bc
    jr .m
.row
    pop de
    pop bc
    ld a, d
    rst AddAToHL
    ld a, [hl]
    cp 3
    jr c, .next                 ; troppo vicina
    inc a
    jr nz, .go                  ; FLOW_FAR = $FF: irraggiungibile
.next
    dec c
    jr nz, .try
    ret
.go
    ld a, d
    add a
    add a
    add a
    ldh [hPX], a
    ld a, e
    add a
    add a
    add a
    ldh [hPY], a
    xor a
    ldh [hSteps], a
    ldh [hSlideB], a
    ldh [hSlideC], a
    ld [wKnockN], a
    ld [wKnockMv], a
    ld a, SFX_TELEPORT
    rst PlaySfx
    jp Relight                  ; la luce attorno all'omino, se e' buio

; -----------------------------------------------------------------------------
; Tipo del mostro che compare: forse uno dei nuovi
; -----------------------------------------------------------------------------
; a = tipo scelto da PickType, hMtmp = bioma (lasciato da PickType) -> a.
; Le righe di NewSpawnTab si provano in ordine: bioma giusto, ora giusta,
; livello abbastanza alto -> compare con probabilita' chance/256 (doppia
; nelle stagioni indicate).
PickNew:
    ld [wTmp2], a
    call Season
    ld e, a
    ld hl, NewSpawnTab
.entry
    ld a, [hl+]
    cp $FF
    jr z, .def
    ld c, a                     ; tipo
    ldh a, [hMtmp]
    ld b, a
    ld a, [hl+]
    ld d, [hl]
    inc hl
    inc b
.sh
    dec b
    jr z, .bit
    srl d
    rra
    jr .sh
.bit
    rrca
    jr nc, .skip3               ; bioma sbagliato
    ld a, [hl+]                 ; condizioni
    ld d, a
    ldh a, [hPhase]
    cp PH_NIGHT
    ld a, d
    jr z, .night
    bit 0, a                    ; solo di notte
    jr nz, .skip2
    jr .lvl
.night
    bit 1, a                    ; solo di giorno
    jr nz, .skip2
.lvl
    ldh a, [hLevel]
    cp [hl]
    jr c, .skip2
    inc hl
    ld a, d
    swap a
    ld b, e
    inc b
.ss
    dec b
    jr z, .sb
    rrca
    jr .ss
.sb
    ld b, [hl]                  ; probabilita'
    inc hl
    rrca
    jr nc, .roll
    sla b                       ; stagione buona: doppia
.roll
    rst RstRand
    cp b
    jr nc, .entry
    ld a, c
    ret
.skip3
    inc hl
.skip2
    inc hl
    inc hl
    jr .entry
.def
    ld a, [wTmp2]
    ret

; Biomi: 0 foresta, 1 pineta, 2 deserto, 3 palude, 4 neve, 5 rocce,
; 6 funghi, 7 vulcano, 8 cristalli, 9 rovine (e castelli)
DEF SP_NIGHT EQU 1
DEF SP_DAY   EQU 2
DEF SP_SPRING EQU $10
DEF SP_SUMMER EQU $20
DEF SP_AUTUMN EQU $40
DEF SP_WINTER EQU $80
MACRO SPAWN     ; tipo, maschera dei biomi, condizioni, livello minimo, chance
    db \1, LOW(\2), HIGH(\2), \3, \4, \5
ENDM
NewSpawnTab:
    SPAWN MT_SNAIL,  %0001001001, SP_DAY | SP_SPRING | SP_AUTUMN, 1, 50
    SPAWN MT_SCORP,  %0010000100, SP_SUMMER, 2, 60
    SPAWN MT_SPIDER, %0001000011, SP_NIGHT | SP_AUTUMN, 2, 70
    SPAWN MT_SPIKE,  %1100110000, 0, 3, 45
    SPAWN MT_WITCH,  %0001001010, SP_NIGHT | SP_AUTUMN, 3, 55
    SPAWN MT_VAMP,   %1000110000, SP_NIGHT | SP_AUTUMN | SP_WINTER, 3, 60
    SPAWN MT_MAGE,   %1100000000, 0, 4, 40
    db $FF

; -----------------------------------------------------------------------------
; Comportamenti
; -----------------------------------------------------------------------------
; -> d = |dx|, e = |dy| fra il mostro corrente e l'omino; hMsx (hMsy) = $FF
; se l'omino sta a sinistra (sopra)
MonDelta:
    ldh a, [hCX]
    ld b, a
    ldh a, [hPX]
    call DiffAbs
    ld d, a
    sbc a
    ldh [hMsx], a
    ldh a, [hCY]
    ld b, a
    ldh a, [hPY]
    call DiffAbs
    ld e, a
    sbc a
    ldh [hMsy], a
    ret

; Dopo MonDelta -> d, e = velocita' verso l'omino in 8 direzioni. Usa b.
AimVel:
    ld a, d
    add a
    jr c, .xOn
    cp e
    jr c, .x0                   ; quasi verticale
.xOn
    ldh a, [hMsx]
    and a
    ld b, PROJ_SPD
    jr z, .y
    ld b, -PROJ_SPD
    jr .y
.x0
    ld b, 0
.y
    ld a, e
    add a
    jr c, .yOn
    cp d
    jr c, .y0
.yOn
    ldh a, [hMsy]
    and a
    ld e, PROJ_SPD
    jr z, .done
    ld e, -PROJ_SPD
    jr .done
.y0
    ld e, 0
.done
    ld d, b
    ret

; c se l'omino guarda verso il mostro (dopo MonDelta: un cono di 90 gradi
; davanti a lui). Usa b.
FacingMon:
    ldh a, [hFacing]            ; 0 giu', 1 su, 2 destra, 3 sinistra
    cp 2
    jr nc, .h
    ld b, a
    ld a, e
    cp d
    ccf
    ret nc                      ; piu' di lato che davanti
    ldh a, [hMsy]
    inc a                       ; 0: l'omino sta sopra, 1: sotto
    cp b
    scf
    ret z
    and a
    ret
.h
    sub 2
    ld b, a
    ld a, d
    cp e
    ccf
    ret nc
    ldh a, [hMsx]
    inc a                       ; 0: l'omino sta a sinistra
    cp b
    scf
    ret z
    and a
    ret

; a = MS_DMG del mostro corrente. Usa hl.
MonDmg:
    ldh a, [hCType]
    call MonStatPtr
    inc hl
    inc hl
    ld a, [hl]
    ret

; a = tipo, d, e = velocita': proiettile dal mostro corrente
SpawnFromMon:
    push af
    ldh a, [hCX]
    ld b, a
    ldh a, [hCY]
    ld c, a
    pop af
    jp SpawnProjK

; nz se il mostro corrente ora non morde
NoBite:
    ldh a, [hCType]
    cp MT_SPIKE
    jr nz, .ns
    ldh a, [hCTimer]            ; stordita
    and a
    ret
.ns
    cp MT_SNAIL
    jr nz, .ok
    call MonDelta
    call FacingMon
    sbc a                       ; chiusa
    ret
.ok
    xor a
    ret

; Arrivato su una tile, prima della scelta della direzione: c per sceglierla
; come gli altri, nc se ha gia' fatto qualcosa
MonAct:
    ldh a, [hCType]
    cp MT_SKEL
    jp z, SkelThrow
    cp MT_SPIKE
    jp z, SpikeLook
    cp MT_MAGE
    jp z, MageAct
    cp MT_WITCH
    jp z, WitchAct
    scf
    ret

; Chiocciola, ogni frame: c se guardata (chiusa, ferma). Altrimenti, se
; l'omino e' vicino, a volte sputa.
SnailTick:
    call MonDelta
    call FacingMon
    jr c, SnailShut
    ldh a, [hCAux]
    and a
    ret nz
    ld a, d
    cp SPIT_R
    ret nc
    ld a, e
    cp SPIT_R
    ret nc
    call AimVel
    call MonDmg
    ld [wPkDmg], a
    ld a, PFX_PIERCE
    ld [wPkFx], a
    ld a, 24
    ld [wPkLife], a
    ld a, PJ_ACID
    call SpawnFromMon
    ld a, SNAIL_CD
    ldh [hCAux], a
    ld a, SFX_SHOOT
    rst PlaySfx
    and a
    ret

; Chiocciola che si chiude: se era a meta' passo si assesta sulla tile piu'
; vicina, cosi' occupa (e sbarra) una tile sola e da quella accanto la spada
; la raggiunge. -> c
SnailShut:
    ldh a, [hCX]
    add 4
    and $F8
    ldh [hCX], a
    ldh [hCTX], a
    ldh [hCPX], a
    ldh a, [hCY]
    add 4
    and $F8
    ldh [hCY], a
    ldh [hCTY], a
    ldh [hCPY], a
    xor a
    ldh [hCAcc], a
    scf
    ret

; Palla chiodata arrivata su una tile: in carica va avanti finche' puo'
; (nc); contro il muro si schianta e resta stordita (nc). Gli altri: c.
SpikeStep:
    ldh a, [hCType]
    cp MT_SPIKE
    scf
    ret nz
    ldh a, [hCSpd]
    cp CHARGE_SPD
    scf
    ret nz
    ldh a, [hCDir]
    call TryDirAny
    ret nc
    ld a, SFX_CRUSH
    rst PlaySfx
    ld a, DAZE_TIME
    ldh [hCTimer], a
    call MonBaseSpd
    and a
    ret

; Palla chiodata: allineata con l'omino e senza muri in mezzo, carica (nc)
SpikeLook:
    call MonDelta
    ld a, d
    cp 4
    jr nc, .h
    ld a, e                     ; stessa colonna
    cp 8
    ret c
    cp SPIKE_R
    ccf
    ret c
    ldh a, [hMsy]
    and a
    ld a, 2                     ; S
    jr z, .go
    xor a                       ; N
    jr .go
.h
    ld a, e
    cp 4
    ccf
    ret c                       ; non allineata
    ld a, d
    cp SPIKE_R
    ccf
    ret c
    ldh a, [hMsx]
    and a
    ld a, 1                     ; E
    jr z, .go
    ld a, 3                     ; W
.go
    ld [wTmp2], a
    call LineClear
    ret c
    ld a, CHARGE_SPD
    ldh [hCSpd], a
    ld a, [wTmp2]
    call TryDirAny
    jr c, .no
    ld a, SFX_SHOOT
    rst PlaySfx
    and a
    ret
.no
    call MonBaseSpd
    scf
    ret

; a = direzione: c se fra il mostro e l'omino, in quella direzione, c'e'
; una tile dove i mostri non passano
LineClear:
    ld hl, DirTable
    add a
    rst AddAToHL
    ld a, [hl+]
    ld d, a
    ld e, [hl]
    ldh a, [hPX]
    add 4
    rrca
    rrca
    rrca
    and 31
    ldh [hMsx], a
    ldh a, [hPY]
    add 4
    rrca
    rrca
    rrca
    and 31
    ldh [hMsy], a
    ldh a, [hCX]
    rrca
    rrca
    rrca
    and 31
    ld b, a
    ldh a, [hCY]
    rrca
    rrca
    rrca
    and 31
    ld c, a
    ld a, 12
    ldh [hMtmp], a
.l
    ld a, b
    add d
    ld b, a
    ld a, c
    add e
    ld c, a
    ldh a, [hMsx]
    cp b
    jr nz, .chk
    ldh a, [hMsy]
    cp c
    jr z, .clear
.chk
    push bc
    push de
    call ClsAt
    pop de
    pop bc
    cp TC_GATE_OPEN
    ccf
    ret c
    ldh a, [hMtmp]
    dec a
    ldh [hMtmp], a
    jr nz, .l
.clear
    and a
    ret

; Mago arrivato su una tile, a pausa finita: incantesimo o teletrasporto
MageAct:
    ldh a, [hCAux]
    and a
    scf
    ret nz
    call MonDelta
    ld a, d
    cp MAGE_R
    jr nc, .tele
    ld a, e
    cp MAGE_R
    jr nc, .tele
    rst RstRand
    cp 70
    jr c, .tele
    call AimVel
    ld b, 6
    rst RstRandMod
    add a
    ld hl, MageSpells
    rst AddAToHL
    ld a, [hl+]
    ld b, [hl]
    ld c, a
    ld a, b
    ld [wPkFx], a
    xor a
    ld [wPkLife], a
    ld [wPkDmg], a
    ld a, c
    cp PJ_CURSE
    jr z, .nd
    call MonDmg
    ld [wPkDmg], a
.nd
    ld a, c
    call SpawnFromMon
    ld a, SFX_MAGIC
    rst PlaySfx
    ld a, 20
    ldh [hCTimer], a
    ld a, MAGE_CD
    jr .cd
.tele
    call MonTeleport
    ld a, 40
.cd
    ldh [hCAux], a
    and a
    ret

; Il mostro corrente ricompare su una tile di pavimento a caso, ad almeno
; 3 tile dall'omino
MonTeleport:
    ld c, 12
.try
    ld b, MAZE_TW - 2
    rst RstRandMod
    inc a
    ld d, a
    ld b, MAZE_TH - 2
    rst RstRandMod
    inc a
    ld e, a
    push bc
    push de
    ld b, d
    ld c, e
    call ClsAt
    pop de
    pop bc
    cp TC_GATE_OPEN
    jr nc, .next
    ld a, d
    add a
    add a
    add a
    ld h, a
    ld b, a
    ldh a, [hPX]
    call DiffAbs
    cp 24
    jr nc, .ok
    ld a, e
    add a
    add a
    add a
    ld b, a
    ldh a, [hPY]
    call DiffAbs
    cp 24
    jr nc, .ok
.next
    dec c
    jr nz, .try
    ret
.ok
    ld a, h
    ldh [hCX], a
    ldh [hCTX], a
    ldh [hCPX], a
    ld a, e
    add a
    add a
    add a
    ldh [hCY], a
    ldh [hCTY], a
    ldh [hCPY], a
    xor a
    ldh [hCAcc], a
    ld a, SFX_POOF
    rst PlaySfx
    ret

; Strega arrivata su una tile, a pausa finita: ferita a volte beve (si cura
; di meta' della salute); altrimenti, se l'omino e' vicino, gli lancia una
; pozione
WitchAct:
    ldh a, [hCAux]
    and a
    scf
    ret nz
    ldh a, [hCType]
    call MonStatPtr
    ld b, [hl]                  ; MS_HP
    ldh a, [hCHP]
    cp b
    jr nc, .throw
    rst RstRand
    rrca
    jr c, .throw
    ld c, b
    srl b
    jr nz, .h
    inc b
.h
    ldh a, [hCHP]
    add b
    cp c
    jr c, .s
    ld a, c
.s
    ldh [hCHP], a
    ld a, SFX_DRINK
    rst PlaySfx
    ld a, 30
    ldh [hCTimer], a
    jr .cd
.throw
    call MonDelta
    ld a, d
    cp BREW_R
    ccf
    ret c
    ld a, e
    cp BREW_R
    ccf
    ret c
    call AimVel
    ld b, 5
    rst RstRandMod
    ld hl, WitchFx
    rst AddAToHL
    ld a, [hl]
    ld [wPkFx], a
    xor a
    ld [wPkDmg], a
    ld a, 22
    ld [wPkLife], a
    ld a, PJ_BREW
    call SpawnFromMon
    ld a, SFX_SHOOT
    rst PlaySfx
    ld a, 16
    ldh [hCTimer], a
.cd
    ld a, WITCH_CD
    ldh [hCAux], a
    and a
    ret

; Vampiro vicino all'omino (forma umana): punta dritto su di lui (c)
VampNear:
    ldh a, [hCType]
    cp MT_VAMP
    jr nz, .no
    call VampClose
    ret nc
    ldh a, [hPX]
    ldh [hCTX], a
    ldh a, [hPY]
    ldh [hCTY], a
    scf
    ret
.no
    and a
    ret

; c se l'omino e' entro VAMP_R pixel (in entrambe le direzioni)
VampClose:
    call MonDelta
    ld a, d
    cp VAMP_R
    ret nc
    ld a, e
    cp VAMP_R
    ret

; DrawMonster: b = tile scelta -> b (chiocciola chiusa, vampiro uomo,
; palla in carica o stordita)
MonTileFix:
    ldh a, [hCState]
    cp MS_ALIVE
    ret nz
    ldh a, [hCType]
    cp MT_SNAIL
    jr z, .snail
    cp MT_VAMP
    jr z, .vamp
    cp MT_SPIKE
    ret nz
    ldh a, [hCTimer]
    and a
    jr nz, .still
    ldh a, [hCSpd]
    cp CHARGE_SPD
    ret nz
    ldh a, [hFrame]
    and 2
    jr z, .still
    ld b, T_SPIKE + 1
    ret
.still
    ld b, T_SPIKE
    ret
.snail
    push bc
    call MonDelta
    call FacingMon
    pop bc
    ret nc
    ld b, T_SNAIL_SHUT
    ret
.vamp
    push bc
    call VampClose
    pop bc
    ret nc
    ld a, b
    add T_VAMPM - T_VAMP
    ld b, a
    ret

; La tile (hNTX, hNTY) dove l'omino vuole andare e' occupata da una
; chiocciola? -> c
SnailBlocks::
    ldh a, [hNTX]
    add a
    add a
    add a
    ld d, a
    ldh a, [hNTY]
    add a
    add a
    add a
    ld e, a
    ld hl, wMon
    ld c, MON_N
.l
    push hl
    ld a, [hl]                  ; stato
    cp MS_ALIVE
    jr nz, .n
    push hl
    ld a, hCType - hCur
    rst AddAToHL
    ld a, [hl]
    pop hl
    cp MT_SNAIL
    jr nz, .n
    inc hl
    ld b, d
    ld a, [hl+]                 ; x
    call DiffAbs
    cp 8
    jr nc, .n
    ld b, e
    ld a, [hl]                  ; y
    call DiffAbs
    cp 8
    jr nc, .n
    pop hl
    scf
    ret
.n
    pop hl
    ld a, MON_SIZE
    rst AddAToHL
    dec c
    jr nz, .l
    and a
    ret
