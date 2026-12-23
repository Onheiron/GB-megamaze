; =============================================================================
; stats.asm - livello, esperienza e statistiche del giocatore
; =============================================================================
;
; Si parte dal livello 1 con statistiche molto basse. I mostri uccisi danno
; esperienza (XP) secondo il tipo e il livello della stanza: XPL(L) * base,
; con XPL(L) = L(L+1)/2, quindi una stanza di livello 10 vale 55 volte una
; di livello 1. Per passare dal livello n al successivo servono 8 + 3n^2 XP
; (11 al primo, 2531 all'ultimo); il massimo e' il livello 30.
; Ogni livello da' un punto, che si spende nello zaino (SELECT nello zaino:
; pagina delle statistiche). Finche' ci sono punti da spendere l'HUD mostra
; "+" al posto di "P" davanti al livello.
;
; Statistiche (punti spesi, ognuna con un massimo):
;   cuori      +1 mezzo cuore (si parte con 2 cuori, al massimo 7)
;   attacco    danno della spada = 1 + punti
;   difesa     toglie punti dal danno ricevuto (almeno mezzo cuore)
;   portata    lunghezza del colpo: 6 + 3 px a punto davanti all'omino
;   visione    raggio della luce di notte (2 + punti, +2 con la lanterna)
;   velocita'  passo: WALK_BASE + 6 sessantaquattresimi di pixel a frame a
;              punto; la corsa (B) lo raddoppia
;   stamina    30 + 15 a punto. Correre costa 2 a tile, i terreni speciali 3;
;              si recupera camminando piano o stando fermi. A zero, ogni
;              passo che costa toglie mezzo cuore.
;   perforare  toglie punti all'armatura dei nemici
;   fortuna    nelle stanze mai visitate, probabilita' di un forziere in piu'
;   stazza     spinta data ai nemici e resistenza a quella ricevuta
;   cadenza    frame fra un fendente e l'altro: 20 - 3 a punto
;   percezione che cosa mostrano le mappe: 1 gli oggetti per i terreni,
;              2 le pietre del teletrasporto, 3 i forzieri, 4 la freccia
;              verso il prossimo obiettivo in ogni stanza (nav.asm)
;   rigenerazione  mezzo cuore ogni RegenTab[punti] * 8 frame, se non si
;              hanno i cuori pieni (RegenTick in main.asm)
; La razza, scelta all'inizio, parte con un punto in tre statistiche.
; Gli altari, con le anime, aggiungono un cuore intero (wAltarHP, in mezzi
; cuori) o un punto di attacco (wAltarAtk): vedi Pray in items.asm.

DEF NUM_STATS   EQU 13
DEF ST_HP       EQU 0
DEF ST_ATK      EQU 1
DEF ST_DEF      EQU 2
DEF ST_RNG      EQU 3
DEF ST_VIS      EQU 4
DEF ST_SPD      EQU 5
DEF ST_STA      EQU 6
DEF ST_PRC      EQU 7
DEF ST_LCK      EQU 8
DEF ST_MAS      EQU 9
DEF ST_ASP      EQU 10
DEF ST_PER      EQU 11
DEF ST_REG      EQU 12
DEF NUM_RACES   EQU 4
DEF MAX_PLEVEL  EQU 30
DEF BASE_HP     EQU 4           ; mezzi cuori all'inizio
DEF WALK_BASE   EQU 32          ; mezzo pixel a frame, corsa 1 pixel
DEF STA_IDLE_T  EQU 10          ; frame da fermi per un punto di stamina
DEF RUN_COST    EQU 2
DEF TERR_COST   EQU 3
DEF LUCK_STEP   EQU 12          ; su 256 per punto di fortuna
DEF TAG_LUCK    EQU $6B
DEF T_BAR       EQU 76          ; 5 tile della barra della stamina (0..4 quarti)
DEF HUD_STA     EQU 7           ; colonna della barra (3 tile)
DEF STATS_ROW   EQU 4           ; prima riga della pagina

SECTION "Player stats", WRAM0
; salvato (save.asm): un blocco unico
wPStats::
wRace::     ds 1
wPLevel::   ds 1
wXP::       ds 2                ; esperienza verso il prossimo livello
wPoints::   ds 1                ; punti da spendere
wStat::     ds NUM_STATS
wAltarHP::  ds 1
wAltarAtk:: ds 1
wStamina::  ds 1
wWeapon::   ds 1                ; arma impugnata (WP_*, weapons.asm)
wWOwn::     ds 1                ; armi trovate: bit n-1 = arma n (la spada c'e' sempre)
wSouls::    ds 2
wSpells::   ds 1                ; incantesimi imparati: bit n = SP_n (magic.asm)
wPStatsEnd::
; derivati (ApplyStats)
wAtk::      ds 1
wDef::      ds 1
wSwReach::    ds 1
wWalkV::    ds 1
wMaxSta::   ds 1
wSwordCD::  ds 1
; stato
wSwordCool:: ds 1               ; frame prima del prossimo fendente
wMoveAcc::  ds 1                ; frazione di pixel del passo
wRun::      ds 1                ; passo di corsa
wMoveCls::  ds 1                ; classe della tile di arrivo
wKnockN::   ds 1                ; tile di spinta da fare
wKnockDX::  ds 1
wKnockDY::  ds 1
wKnockMv::  ds 1                ; il passo in corso e' una spinta
wStaT:      ds 1
wSwX0::     ds 1                ; riquadro colpito dalla spada
wSwX1::     ds 1
wSwY0::     ds 1
wSwY1::     ds 1
wSel:       ds 1                ; voce scelta nella pagina
wLead:      ds 1
wRegenT::   ds 1
wLvlUps:    ds 1                ; livelli presi in questo AddXP
wLvlStr::   ds 18               ; messaggio del level up
wToastLvl:: ds 1                ; il messaggio in corso e' il level up                ; blocchi di 8 frame al prossimo mezzo cuore

SECTION "Stats code", ROMX, BANK[1]

StatCap:
    db 10, 9, 5, 5, 3, 4, 8, 5, 5, 5, 5, 4, 5
    ASSERT @ - StatCap == NUM_STATS

; per il livello n (1..29): XP per passare al successivo, 8 + 3n^2
XPNeedTab:
FOR N, 1, MAX_PLEVEL
    dw 8 + 3 * N * N
ENDR

; XPL(L) = L(L+1)/2 per L = 1..10
XPLTab::
FOR LV, 1, 11
    db LV * (LV + 1) / 2
ENDR

; Partita nuova
InitStats::
    ld a, [wRace]
    push af
    ld hl, wPStats
    ld bc, wPStatsEnd - wPStats
    xor a
    call Memset
    pop af
    ld [wRace], a
    ; la razza: un punto in tre statistiche
    ld b, a
    add a
    add a
    add b
    add b                       ; 6 * razza (nome, 3 statistiche, 1 vuoto)
    ld hl, RaceTab + 2
    rst AddAToHL
    ld c, 3
.race
    ld a, [hl+]
    push hl
    ld hl, wStat
    rst AddAToHL
    ld [hl], 1
    pop hl
    dec c
    jr nz, .race
    ld a, 1
    ld [wPLevel], a
    ld a, $FF
    ld [wStamina], a            ; (ApplyStats la porta al massimo)
    ld a, MAX_HP_CAP
    ldh [hHearts], a
    ; fall-through

; Valori derivati dai punti. Taglia cuori e stamina ai nuovi massimi.
ApplyStats::
    ld a, [wStat + ST_HP]
    ld b, a
    ld a, [wAltarHP]
    add b
    add BASE_HP
    cp MAX_HP_CAP + 1
    jr c, .hp
    ld a, MAX_HP_CAP
.hp
    ldh [hMaxHP], a
    ld b, a
    ldh a, [hHearts]
    cp b
    jr c, .hok
    ld a, b
    ldh [hHearts], a
.hok
    ld a, [wStat + ST_ATK]
    ld b, a
    ld a, [wAltarAtk]
    add b
    inc a
    ld [wAtk], a
    ld a, [wStat + ST_DEF]
    ld [wDef], a
    ld a, [wStat + ST_RNG]
    ld b, a
    add a
    add b
    add 6
    ld [wSwReach], a
    ld a, [wStat + ST_SPD]
    ld b, a
    add a
    add b
    add a                       ; 6 s
    add WALK_BASE
    ld [wWalkV], a
    ld a, [wStat + ST_STA]
    ld b, a
    swap a
    sub b                       ; 15 s
    add 30
    ld [wMaxSta], a
    ld b, a
    ld a, [wStamina]
    cp b
    jr c, .sok
    ld a, b
    ld [wStamina], a
.sok
    ld a, [wStat + ST_ASP]
    ld b, a
    add a
    add b
    cpl
    inc a
    add 20                      ; 20 - 3 s (+ SWORD_TIME del fendente)
    ld [wSwordCD], a
    call WeaponApply            ; l'arma impugnata (weapons.asm)
    jp SetLightRadius

; -----------------------------------------------------------------------------
; Esperienza
; -----------------------------------------------------------------------------
; a = XP (8 bit)
AddXP8::
    ld e, a
    ld d, 0
; de = XP guadagnata. Puo' far salire di piu' livelli.
AddXP::
    xor a
    ld [wLvlUps], a
    ld a, [wPLevel]
    cp MAX_PLEVEL
    ret nc
    ld hl, wXP
    ld a, [hl]
    add e
    ld [hl+], a
    ld a, [hl]
    adc d
    ld [hl], a
    jr nc, .check
    ld a, $FF
    ld [hl-], a
    ld [hl], a
.check
    ld a, [wPLevel]
    cp MAX_PLEVEL
    jr nc, .maxed
    dec a
    add a
    ld hl, XPNeedTab
    rst AddAToHL
    ld a, [hl+]
    ld e, a
    ld d, [hl]
    ld hl, wXP
    ld a, [hl+]
    sub e
    ld c, a
    ld a, [hl]
    sbc d
    jr c, .done                 ; non basta
    ld [hl-], a
    ld [hl], c
    ld hl, wPLevel
    inc [hl]
    ld hl, wPoints
    inc [hl]
    ld hl, wLvlUps
    inc [hl]
    jr .check
.maxed
    xor a
    ld [wXP], a
    ld [wXP+1], a
.done
    ld a, [wLvlUps]
    and a
    ret z
    ld a, SFX_KEY
    rst PlaySfx
    call DrawHUD
    ; "LEVEL UP! LV n" o "+k LEVELS! LV n", in RAM
    ld de, wLvlStr
    ld a, [wLvlUps]
    cp 2
    ld hl, LvTxt1
    jr c, .txt
    ld b, a
    ld a, "+"
    ld [de], a
    inc de
    ld a, b
    add "0"
    ld [de], a
    inc de
    ld hl, LvTxtN
.txt
    ld a, [hl+]
    and a
    jr z, .num
    ld [de], a
    inc de
    jr .txt
.num
    ld a, [wPLevel]
    ld b, "0"
.tens
    cp 10
    jr c, .unit
    sub 10
    inc b
    jr .tens
.unit
    ld c, a
    ld a, b
    cp "0"
    jr z, .one
    ld [de], a
    inc de
.one
    ld a, c
    add "0"
    ld [de], a
    inc de
    xor a
    ld [de], a
    ld hl, wLvlStr
    jp ShowToast                ; (gli altri messaggi non lo cancellano)
LvTxt1: db "LEVEL UP! LV ", 0
LvTxtN: db " LEVELS! LV ", 0

; a = tipo del mostro (MT_*) ucciso: esperienza dalla tabella della stanza
MonsterXP::
    call MonStatPtr
    ld a, MS_XP
    rst AddAToHL
    ld a, [hl]
    jp AddXP8

; a = moltiplicatore: a * XPL(livello della stanza) XP. Usa tutto.
XPTimesL::
    ld b, a
    ldh a, [hLevel]
    dec a
    ld hl, XPLTab
    rst AddAToHL
    ld a, [hl]
    call Mul8                   ; hl = a * b
    ld d, h
    ld e, l
    jp AddXP

; -----------------------------------------------------------------------------
; Stamina
; -----------------------------------------------------------------------------
; Inizio di un passo (wRun, wMoveCls gia' impostati)
StepStamina::
    ld c, 0
    ld a, [wRun]
    and a
    jr z, .nr
    ld c, RUN_COST
.nr
    ld a, [wMoveCls]
    cp TC_WATER
    jr c, .nt
    ld a, c
    add TERR_COST
    ld c, a
.nt
    ld a, c
    and a
    jr z, StaRegen
    ld a, [wStamina]
    sub c
    jr nc, .ok
    xor a
    ld [wStamina], a
    call DrawStaHUD
    ldh a, [hInvuln]
    and a
    ret nz
    ld a, 1
    jp HurtBy
.ok
    ld [wStamina], a
    jp DrawStaHUD

; +1 stamina (fino al massimo)
StaRegen:
    ld a, [wMaxSta]
    ld b, a
    ld a, [wStamina]
    cp b
    ret nc
    inc a
    ld [wStamina], a
    jp DrawStaHUD

; Ogni frame: da fermi la stamina torna
StaminaTick::
    ldh a, [hSteps]
    and a
    ret nz
    ld hl, wStaT
    inc [hl]
    ld a, [hl]
    cp STA_IDLE_T
    ret c
    ld [hl], 0
    jr StaRegen

; La barra nell'HUD, se l'HUD e' quello normale
DrawStaHUD::
    ldh a, [hToast]
    and a
    ret nz
    ldh a, [hBossT]
    and a
    ret nz
    call DrawStaBar
    ld a, 1
    ld [wHudDirty], a
    ret

; Barra (3 tile, 12 quarti) nella riga dell'HUD del buffer
DrawStaBar::
    ; f = stamina * 12 / massimo, per sottrazioni
    ld a, [wStamina]
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl                  ; 4 s
    ld d, h
    ld e, l
    add hl, hl                  ; 8 s
    add hl, de                  ; 12 s
    ld a, [wMaxSta]
    cpl
    ld e, a
    ld d, $FF
    inc de                      ; de = -massimo
    ld c, 0
.div
    add hl, de
    jr nc, .got
    inc c
    jr .div
.got
    ; arrotonda in su: una stamina non nulla mostra almeno un quarto
    ld a, [wStamina]
    and a
    jr z, .z
    ld a, c
    and a
    jr nz, .z
    inc c
.z
    ld hl, wBGBuf + HUD_ROW * BUF_W + HUD_STA
    ld b, 3
.tile
    ld a, c
    cp 4
    jr c, .part
    sub 4
    ld c, a
    ld a, 4
    jr .put
.part
    ld c, 0
.put
    add T_BAR
    ld [hl+], a
    dec b
    jr nz, .tile
    ret

; Tile della barra (a LCD spento): riga 2..5 piena per 2k pixel
GenBarTiles::
    ld de, _BGLO + T_BAR * 16
    ld c, 0                     ; k
.t
    ld b, 0
    ld a, c
    add a                       ; 2k pixel
    and a
    jr z, .m
.mk
    scf
    rr b
    dec a
    jr nz, .mk
.m
    ld h, 8
    ld l, 0                     ; riga
.r
    ld a, l
    cp 2
    jr c, .black
    cp 6
    jr nc, .black
    ld a, b                     ; bianco (colore 1) dove pieno, grigio (2) altrove
    ld [de], a
    inc de
    cpl
    ld [de], a
    inc de
    jr .nr
.black
    ld a, $FF
    ld [de], a
    inc de
    ld [de], a
    inc de
.nr
    inc l
    dec h
    jr nz, .r
    inc c
    ld a, c
    cp 5
    jr nz, .t
    ret

; -----------------------------------------------------------------------------
; Spinta ricevuta: b, c = posizione di chi colpisce, a = tile di spinta
; (prima della stazza)
; -----------------------------------------------------------------------------
SetKnock::
    ld d, a
    ld a, [wStat + ST_MAS]
    ld e, a
    ld a, d
    sub e
    ret c
    ret z
    cp 3
    jr c, .n
    ld a, 2
.n
    ld [wKnockN], a
    xor a
    ld [wKnockDX], a
    ld [wKnockDY], a
    ldh [hSlideB], a
    ldh [hSlideC], a
    ldh a, [hPX]
    call DiffAbs                ; |px - bx|, carry se px < bx
    ld d, a
    sbc a
    ld [wTmp2], a               ; $FF: spinta a sinistra
    ld a, c
    ld b, a
    ldh a, [hPY]
    call DiffAbs
    ld e, a
    sbc a
    ld [wTmp3], a
    ld a, d
    cp e
    jr c, .vert
    ld a, [wTmp2]
    or 1                        ; +1 o -1
    ld [wKnockDX], a
    ret
.vert
    ld a, [wTmp3]
    or 1
    ld [wKnockDY], a
    ret

; Con l'omino fermo: un passo di spinta (veloce, senza girarsi)
KnockStep::
    ld hl, wKnockN
    dec [hl]
    call PlayerTile
    ld a, [wKnockDX]
    add b
    ld b, a
    cp MAZE_TW
    jr nc, .cancel
    ld a, [wKnockDY]
    add c
    ld c, a
    cp MAZE_TH
    jr nc, .cancel
    push bc
    call ClsAt
    pop bc
    cp TC_WALL
    jr nc, .cancel
    ld [wMoveCls], a
    ld a, b
    ldh [hNTX], a
    ld a, c
    ldh [hNTY], a
    ld a, 8
    ldh [hSteps], a
    ld a, 4
    ld [wStepHalf], a
    ld a, [wKnockDX]
    ld [wDX], a
    ld a, [wKnockDY]
    ld [wDY], a
    ld a, 1
    ld [wKnockMv], a
    jp LightMove
.cancel
    xor a
    ld [wKnockN], a
    ret

; -> a = pixel del passo in questo frame (0..2)
StepPixels::
    ld a, [wKnockMv]
    and a
    ld a, 128
    jr nz, .v
    ld a, [wWalkV]
    ld b, a
    ld a, [wAfl + AF_SLOW]       ; ghiaccio del mago: meta' passo
    and a
    jr z, .ns
    srl b
.ns
    ld a, [wRun]
    and a
    ld a, b
    jr z, .v
    add a
.v
    ld b, a
    ld a, [wMoveAcc]
    add b
    ld b, a
    and 63
    ld [wMoveAcc], a
    ld a, b
    rlca
    rlca
    and 3
    ret

; -----------------------------------------------------------------------------
; Spada: riquadro colpito, solo davanti all'omino, fermato dal primo muro
; -----------------------------------------------------------------------------
; nz se la tile (b, c) ferma la spada (muri, cancelli chiusi, oggetti solidi).
; Preserva bc, de.
SwordStop:
    push de
    call ClsAt
    pop de
    cp TC_WALL
    jr c, .no
    cp TC_WATER
    jr nc, .no
    or a                        ; nz
    ret
.no
    xor a
    ret

SwordBox::
    ldh a, [hFacing]
    and a
    jp z, .down
    dec a
    jp z, .up
    dec a
    jr z, .right
    ; sinistra
    ldh a, [hPY]
    call .perpY
    ldh a, [hPX]
    ld [wSwX1], a
    ld b, a
    ld a, [wSwReach]
    ld c, a
    ld a, b
    sub c
    jr nc, .l0
    xor a
.l0
    ld [wSwX0], a
    ld a, [wSwX1]
    and a
    ret z
    dec a
    rrca
    rrca
    rrca
    and 31
    ld b, a                     ; tile x
    ldh a, [hPY]
    add 4
    rrca
    rrca
    rrca
    and 31
    ld c, a
.lscan
    ld a, b
    inc a
    add a
    add a
    add a                       ; bordo destro della tile
    ld d, a
    ld a, [wSwX0]
    cp d
    ret nc                      ; la tile e' fuori dal colpo
    call SwordStop
    jr nz, .lhit
    ld a, b
    and a
    ret z
    dec b
    jr .lscan
.lhit
    ld a, d
    ld [wSwX0], a
    ret
.right
    ldh a, [hPY]
    call .perpY
    ldh a, [hPX]
    add 8
    ld [wSwX0], a
    ld b, a
    ld a, [wSwReach]
    add b
    ld [wSwX1], a
    ld a, b
    rrca
    rrca
    rrca
    and 31
    ld b, a
    ldh a, [hPY]
    add 4
    rrca
    rrca
    rrca
    and 31
    ld c, a
.rscan
    ld a, b
    add a
    add a
    add a                       ; bordo sinistro della tile
    ld d, a
    ld a, [wSwX1]
    cp d
    ret c
    ret z
    ld a, b
    cp MAZE_TW
    jr nc, .rhit
    call SwordStop
    jr nz, .rhit
    inc b
    jr .rscan
.rhit
    ld a, d
    ld [wSwX1], a
    ret
.up
    ldh a, [hPX]
    call .perpX
    ldh a, [hPY]
    ld [wSwY1], a
    ld b, a
    ld a, [wSwReach]
    ld c, a
    ld a, b
    sub c
    jr nc, .u0
    xor a
.u0
    ld [wSwY0], a
    ld a, [wSwY1]
    and a
    ret z
    dec a
    rrca
    rrca
    rrca
    and 31
    ld c, a
    ldh a, [hPX]
    add 4
    rrca
    rrca
    rrca
    and 31
    ld b, a
.uscan
    ld a, c
    inc a
    add a
    add a
    add a
    ld d, a
    ld a, [wSwY0]
    cp d
    ret nc
    call SwordStop
    jr nz, .uhit
    ld a, c
    and a
    ret z
    dec c
    jr .uscan
.uhit
    ld a, d
    ld [wSwY0], a
    ret
.down
    ldh a, [hPX]
    call .perpX
    ldh a, [hPY]
    add 8
    ld [wSwY0], a
    ld b, a
    ld a, [wSwReach]
    add b
    ld [wSwY1], a
    ld a, b
    rrca
    rrca
    rrca
    and 31
    ld c, a
    ldh a, [hPX]
    add 4
    rrca
    rrca
    rrca
    and 31
    ld b, a
.dscan
    ld a, c
    add a
    add a
    add a
    ld d, a
    ld a, [wSwY1]
    cp d
    ret c
    ret z
    ld a, c
    cp MAZE_TH
    jr nc, .dhit
    call SwordStop
    jr nz, .dhit
    inc c
    jr .dscan
.dhit
    ld a, d
    ld [wSwY1], a
    ret
; la striscia e' larga quanto l'omino
.perpY
    ld [wSwY0], a
    add 8
    ld [wSwY1], a
    ret
.perpX
    ld [wSwX0], a
    add 8
    ld [wSwX1], a
    ret

; b, c = angolo di un bersaglio, d = lato -> carry se tocca il colpo.
; Preserva bc, d, hl.
InSwordBox::
    ld a, [wBoxOn]              ; fendente o freccia in volo (weapons.asm)
    and a
    ret z                       ; (nc)
    ld a, [wSwX0]
    ld e, a
    ld a, b
    add d                       ; bordo destro del bersaglio
    cp e
    jr c, .no
    jr z, .no
    ld a, [wSwX1]
    ld e, a
    ld a, b
    cp e
    ret nc
    ld a, [wSwY0]
    ld e, a
    ld a, c
    add d
    cp e
    jr c, .no
    jr z, .no
    ld a, [wSwY1]
    ld e, a
    ld a, c
    cp e
    ret                         ; carry se dentro
.no
    and a
    ret

; a = armatura del bersaglio -> a = danno della spada
SwordDamage::
    ld b, a
    ld a, [wDmgOvr]             ; proiettile magico: il suo danno, niente armatura
    and a
    ret nz
    ld a, b
    ld a, [wWPrc]
    ld c, a
    ld a, [wStat + ST_PRC]
    add c
    ld c, a
    ld a, b
    sub c
    jr nc, .arm
    xor a
.arm
    ld b, a                     ; armatura che resta
    call AtkNow                 ; (dimezzato dalla debolezza)
    sub b
    jr z, .one
    ret nc
.one
    ld a, 1
    ret

; a = stazza del bersaglio -> a = tile di spinta (0..3)
KnockGiven::
    ld b, a
    ld a, [wWKnock]
    ld c, a
    ld a, [wStat + ST_MAS]
    add c
    inc a
    sub b
    jr nc, .p
    xor a
.p
    cp 4
    ret c
    ld a, 3
    ret

; -----------------------------------------------------------------------------
; Fortuna: un forziere in piu' nelle stanze senza speciale dal seme
; -----------------------------------------------------------------------------
; b = gx, c = gy -> nz se la stanza ha il forziere della fortuna: un tiro
; dal seme della stanza sotto fortuna * LUCK_STEP. Cosi' la mappa lo sa
; prima di entrarci, e aperto vale come gli altri forzieri (bit = aperto).
; Preserva bc, de.
LuckRoll::
    ld a, [wStat + ST_LCK]
    and a
    ret z
    push bc
    push de
    ld e, a
    add a
    add e
    add a
    add a                       ; 12 * fortuna
    ASSERT LUCK_STEP == 12
    push af
    ld d, c
    ld c, b
    ld b, TAG_LUCK
    call SeedRng
    rst RstRand
    ld b, a
    pop af
    cp b                        ; soglia > tiro: c'e'
    pop de
    pop bc
    jr z, .no
    jr c, .no
    or 1
    ret
.no
    xor a
    ret

; -----------------------------------------------------------------------------
; Pagina delle statistiche (SELECT nello zaino)
; -----------------------------------------------------------------------------
StatNames:
    dw strStHP, strStAtk, strStDef, strStRng, strStVis, strStSpd
    dw strStSta, strStPrc, strStLck, strStMas, strStAsp, strStPer
    dw strStReg

; per razza: nome, le tre statistiche di partenza, un byte vuoto
RaceTab::
    dw strHuman
    db ST_LCK, ST_STA, ST_ASP, 0
    dw strElf
    db ST_RNG, ST_SPD, ST_PER, 0
    dw strDwarf
    db ST_DEF, ST_VIS, ST_MAS, 0
    dw strOrc
    db ST_ATK, ST_HP, ST_PRC, 0
    ASSERT @ - RaceTab == NUM_RACES * 6

; a = razza -> hl = nome
RaceName::
    ld b, a
    add a
    add a
    add b
    add b
    ld hl, RaceTab
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    ret

; Partita nuova: scelta della razza (wRace). Su/giu' sceglie, A o START conferma.
DEF RACE_ROW EQU 5
ChooseRace::
    call LCDOff
    call ClearBGMap
    call HideSprites
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    ld [wRace], a
    ld hl, strRace
    ld de, _SCRN0 + 2 * 32 + 2
    rst RstPrintStr
    ld c, 0
.names
    push bc
    ld a, c
    call .rowAddr
    ld a, 6
    rst AddAToHL
    ld d, h
    ld e, l
    ld a, c
    call RaceName
    rst RstPrintStr
    pop bc
    inc c
    ld a, c
    cp NUM_RACES
    jr nz, .names
    call .cursor
    call .bonus
    call RacePreview            ; heads.asm
    call LCDOn
.loop
    call WaitVBlank
    ld hl, wCounter             ; anche questo tempo entra nel seme
    inc [hl]
    call ReadJoypad
    ldh a, [hJoyPressed]
    and PADF_START | PADF_A
    ret nz
    ldh a, [hJoyPressed]
    and PADF_UP | PADF_DOWN
    jr z, .loop
    ld b, a
    ld a, " "
    call .curPut
    ld a, [wRace]
    bit PADB_UP, b
    jr z, .dn
    add NUM_RACES - 2
.dn
    inc a
    and NUM_RACES - 1
    ld [wRace], a
    call LCDOff                 ; troppe scritte per un VBlank
    call .cursor
    call .bonus
    call RacePreview            ; heads.asm
    call LCDOn
    ld a, SFX_BLIP
    rst PlaySfx
    jr .loop
; a = razza -> hl = riga in VRAM
.rowAddr
    add a
    add RACE_ROW
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, _SCRN0
    add hl, de
    ret
.cursor
    ld a, ">"
.curPut
    push af
    ld a, [wRace]
    call .rowAddr
    ld a, 4
    rst AddAToHL
    pop af
    ld [hl], a
    ret
; le tre statistiche della razza scelta, righe 14..16
.bonus
    ld hl, _SCRN0 + 14 * 32 + 4
    ld c, 3
.clr
    ld b, 12
    ld a, " "
.cl
    ld [hl+], a
    dec b
    jr nz, .cl
    ld a, 32 - 12
    rst AddAToHL
    dec c
    jr nz, .clr
    ld a, [wRace]
    ld b, a
    add a
    add a
    add b
    add b
    ld hl, RaceTab + 2
    rst AddAToHL
    ld de, _SCRN0 + 14 * 32 + 4
    ld c, 3
.bl
    push bc
    push hl
    push de
    ld a, "+"
    call PutChar
    ld a, [hl]
    add a
    ld hl, StatNames
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    rst RstPrintStr
    pop hl
    ld a, 32
    rst AddAToHL
    ld d, h
    ld e, l
    pop hl
    inc hl
    pop bc
    dec c
    jr nz, .bl
    ret

ShowStats::
    call LCDOff
    call ClearBGMap
    call HideSprites
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    ld a, [wRace]
    call RaceName
    ld de, _SCRN0 + 0 * 32 + 1
    rst RstPrintStr
    ld hl, strStats
    ld de, _SCRN0 + 0 * 32 + 14
    rst RstPrintStr
    call .head
    ld hl, strStQuit
    ld de, _SCRN0 + 2 * 32 + 11
    rst RstPrintStr
    ; nomi
    ld c, 0
.n
    push bc
    ld a, c
    call .rowAddr
    ld a, 3
    rst AddAToHL
    ld d, h
    ld e, l
    ld a, c
    add a
    ld hl, StatNames
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    rst RstPrintStr
    pop bc
    push bc
    ld a, c
    call .value
    pop bc
    inc c
    ld a, c
    cp NUM_STATS
    jr nz, .n
    ld hl, strStHint
    ld de, _SCRN0 + 17 * 32 + 0
    rst RstPrintStr
    call .cursor
    call LCDOn
.loop
    call WaitVBlank
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_UP, a
    jr nz, .up
    bit PADB_DOWN, a
    jr nz, .down
    bit PADB_A, a
    jr nz, .spend
    bit PADB_SELECT, a
    jp nz, ShowBackpack
    bit PADB_START, a
    jr nz, .quit
    and PADF_B
    jr z, .loop
.back
    call DrawHUD
    call ShowGameScreen
    jp GameLoop
.up
    call .noCursor
    ld a, [wSel]
    and a
    jr nz, .u
    ld a, NUM_STATS
.u
    dec a
    ld [wSel], a
    call .cursor
    jr .loop
.down
    call .noCursor
    ld a, [wSel]
    inc a
    cp NUM_STATS
    jr c, .d
    xor a
.d
    ld [wSel], a
    call .cursor
    jr .loop
.spend
    call SpendPoint
    jr c, .refuse
    ld a, SFX_SELECT
    rst PlaySfx
    call WaitVBlank             ; (SpendPoint salva: il VBlank e' passato)
    ld a, [wSel]
    call .value
    call .points
    jr .loop
.refuse
    ld a, SFX_BLIP
    rst PlaySfx
    jr .loop
; START: finire la run? (shop.asm)
.quit
    ld hl, strQuitAsk
    ld de, wBGBuf + HUD_ROW * BUF_W
    rst RstPrintStr
    call WaitVBlank
    ld a, 1
    ld [wHudDirty], a
    call FlushHUD
.qw
    call WaitVBlank
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_A, a
    jr nz, .qyes
    and PADF_B | PADF_START
    jr z, .qw
    ld hl, strStHint
    ld de, wBGBuf + HUD_ROW * BUF_W
    rst RstPrintStr
    ld a, " "
    call PutChar
    call WaitVBlank
    ld a, 1
    ld [wHudDirty], a
    call FlushHUD
    jp .loop
.qyes
    xor a
    jp EndRun
; a = riga -> hl = inizio della riga in VRAM
.rowAddr
    add STATS_ROW
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, _SCRN0
    add hl, de
    ret
.cursor
    ld b, ">"
    jr .curPut
.noCursor
    ld b, " "
.curPut
    ld a, [wSel]
    call .rowAddr
    inc hl
    ld [hl], b
    ret
; a = statistica: "pp/mm" alle colonne 14..18
.value
    ld c, a
    call .rowAddr
    ld a, 14
    rst AddAToHL
    ld d, h
    ld e, l
    ld hl, wStat
    ld a, c
    rst AddAToHL
    ld a, [hl]
    call PutNum2S
    ld a, "/"
    call PutChar
    ld hl, StatCap
    ld a, c
    rst AddAToHL
    ld a, [hl]
    jp PutNum2S
; livello, esperienza e punti
.head
    ld hl, strStLv
    ld de, _SCRN0 + 1 * 32 + 1
    rst RstPrintStr
    ld a, [wPLevel]
    call PutNum2S
    ld a, [wPLevel]
    cp MAX_PLEVEL
    jr nc, .points
    ld hl, strStXP
    rst RstPrintStr
    ld a, [wXP]
    ld l, a
    ld a, [wXP+1]
    ld h, a
    call PutNum4
    ld a, "/"
    call PutChar
    ld a, [wPLevel]
    dec a
    add a
    ld hl, XPNeedTab
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    call PutNum4
.points
    ld hl, strStPts
    ld de, _SCRN0 + 2 * 32 + 1
    rst RstPrintStr
    ld a, [wPoints]
    jp PutNum2S

; Spende un punto sulla statistica wSel -> carry se non si puo'
SpendPoint:
    ld a, [wPoints]
    and a
    scf
    ret z
    ld a, [wSel]
    ld c, a
    ld hl, StatCap
    rst AddAToHL
    ld b, [hl]
    ld hl, wStat
    ld a, c
    rst AddAToHL
    ld a, [hl]
    cp b
    ccf
    ret c                       ; al massimo
    ld a, c
    cp ST_HP
    jr nz, .ok
    ldh a, [hMaxHP]
    cp MAX_HP_CAP
    ccf
    ret c
    ld hl, hHearts
    inc [hl]
    ld hl, wStat + ST_HP
.ok
    inc [hl]
    ld hl, wPoints
    dec [hl]
    call ApplyStats
    call NavObjective           ; (percezione 4: la freccia)
    call SaveGame
    and a
    ret

; a = 0..99 -> due caratteri, senza zero iniziale
PutNum2S::
    cp 10
    jp nc, PutNum2
    push af
    ld a, " "
    call PutChar
    pop af
    jp PutDigit

; hl = 0..9999 -> quattro caratteri in [de], senza zeri iniziali
PutNum4::
    xor a
    ld [wLead], a
    ld bc, -1000
    call .digit
    ld bc, -100
    call .digit
    ld bc, -10
    call .digit
    ld a, l
    jp PutDigit
; hl / k (bc = -k) -> una cifra, hl = resto
.digit
    ld a, $FF
.s
    inc a
    add hl, bc
    jr c, .s
    push af
    ld a, l
    sub c
    ld l, a
    ld a, h
    sbc b
    ld h, a
    pop af
    ld c, a
    ld a, [wLead]
    or c
    ld a, " "
    jp z, PutChar
    ld a, 1
    ld [wLead], a
    ld a, c
    jp PutDigit
