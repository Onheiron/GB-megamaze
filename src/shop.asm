; =============================================================================
; shop.asm - run, profilo, negozio degli artefatti
; =============================================================================
;
; Una run e' una partita: finisce quando si abbandona (alla morte o dalla
; pagina delle statistiche) o si prende la stella. Allora si calcolano le
; relic coin e si aggiungono al profilo, che sta nella RAM della cartuccia
; per conto suo ($A680) e sopravvive a ogni nuova run. Gli artefatti comprati
; nel negozio (dalla home) valgono dalla run successiva: alla NEW RUN si
; copiano in wRunArt, salvato con la run.
;
; Alla morte: rinascere costa 5, 10, 15... anime (si azzera a ogni run),
; oppure si abbandona. Phoenix Feather: la prima morte di ogni run e' gratis.

DEF PROF_MAGIC  EQU _SRAM + $680
DEF PROF_DATA   EQU PROF_MAGIC + 4      ; monete (2), artefatti (2)
DEF PROF_SUM    EQU PROF_DATA + 4
    ASSERT SAVE_TELE + 1 + TELE_MAX * 4 <= PROF_MAGIC
    ASSERT PROF_SUM < NAV_P0
DEF MAX_COINS   EQU 9999

; artefatti (bit di wRunArt / wProfOwn)
DEF ART_TEARS   EQU 0       ; +cuori +regen
DEF ART_EYE     EQU 1       ; +percezione
DEF ART_FANG    EQU 2       ; +velocita' d'attacco +perforazione
DEF ART_BRACERS EQU 3       ; +attacco +portata
DEF ART_SCALE   EQU 4       ; +difesa
DEF ART_BOOTS   EQU 5       ; +velocita' +stamina
DEF ART_LIGHT   EQU 6       ; +visione
DEF ART_BELT    EQU 7       ; +stazza
DEF ART_CHARM   EQU 8       ; +fortuna
DEF NUM_BASE    EQU 9
DEF ART_TOME    EQU 9       ; una magia a caso
DEF ART_THIRD   EQU 10      ; via la nebbia anche alle stanze accanto
DEF ART_LEECH   EQU 11      ; mezzo cuore ogni 2 di danno inflitto
DEF ART_PHOENIX EQU 12      ; prima morte gratis
DEF ART_MAGNET  EQU 13      ; anime da piu' lontano e piu' a lungo
DEF ART_BLADE   EQU 14      ; un'arma da mischia in piu'
DEF NUM_ARTS    EQU 15
DEF PRICE_BASE  EQU 15
DEF PRICE_ADV   EQU 40
DEF SHOP_LINES  EQU 7       ; voci visibili nella lista del negozio

SECTION "Run vars", WRAM0
; salvati con la run (save.asm)
wRunVars::
wRunArt::   ds 2                ; artefatti attivi in questa run
wDeaths::   ds 1                ; morti pagate (prezzo della prossima)
wSoulsTot:: ds 2                ; anime raccolte in tutto
wPhoenix::  ds 1                ; 1 = la piuma e' gia' stata usata
wRunVarsEnd::
; profilo (copia di quello in SRAM)
wProfCoins: ds 2
wProfOwn:   ds 2
; stato
wLeechAcc:: ds 1
wShopSel:   ds 1
wShopTop:   ds 1
wShopOld:   ds 1            ; la cima della lista gia' scritta
wShopRedo:  ds 1            ; 0 = nomi gia' sullo schermo
wCost:      ds 2
wGain:      ds 1
wWonRun:    ds 1

SECTION "Run code 0", ROM0

; a = artefatto -> nz se attivo nella run. Preserva bc, de, hl.
HasArt::
    push hl
    push bc
    ld hl, wRunArt
    cp 8
    jr c, .lo
    inc hl
    sub 8
.lo
    ld b, a
    inc b
    ld a, 1
.s
    dec b
    jr z, .t
    add a
    jr .s
.t
    and [hl]
    pop bc
    pop hl
    ret

; b = danno inflitto: Leech Pendant, mezzo cuore ogni 2. Preserva bc, de, hl.
LeechHeal::
    ld a, ART_LEECH
    call HasArt
    ret z
    push bc
    push de
    ld a, [wLeechAcc]
    add b
    ld c, a
    ldh a, [hMaxHP]
    ld d, a
    ldh a, [hHearts]
    ld e, a
.l
    ld a, c
    cp 2
    jr c, .done
    sub 2
    ld c, a
    ld a, e
    cp d
    jr nc, .l
    inc e
    jr .l
.done
    ld a, c
    ld [wLeechAcc], a
    ldh a, [hHearts]
    cp e
    jr z, .same
    ld a, e
    ldh [hHearts], a
    ldh a, [hToast]
    and a
    jr nz, .same
    push hl
    call DrawHUD
    pop hl
.same
    pop de
    pop bc
    ret

; Third Eye: via la nebbia anche alle 4 stanze accanto (dopo MarkSeen)
MarkNear::
    ld a, ART_THIRD
    call HasArt
    ret z
    ldh a, [hGX]
    ld b, a
    ldh a, [hGY]
    ld c, a
    dec b
    call .one
    inc b
    inc b
    call .one
    dec b
    dec c
    call .one
    inc c
    inc c
.one
    ld a, b
    cp WORLD_W
    ret nc                      ; (anche -1)
    ld a, c
    cp WORLD_H
    ret nc
    push bc
    ld de, SAVE_SEEN
    call GridBit
    ld b, a
    call RamOn
    ld a, [hl]
    or b
    ld [hl], a
    call RamOff
    pop bc
    ret

SECTION "Run code", ROMX, BANK[1]

; --- Profilo -------------------------------------------------------------------

; SRAM -> wProfCoins/wProfOwn (azzerati se non valido)
LoadProfile:
    call RamOn
    ld hl, ProfMagic
    ld de, PROF_MAGIC
    ld b, 4
.m
    ld a, [de]
    cp [hl]
    jr nz, .bad
    inc hl
    inc de
    dec b
    jr nz, .m
    call ProfSum
    ld b, a
    ld a, [PROF_SUM]
    cp b
    jr nz, .bad
    ld hl, PROF_DATA
    ld de, wProfCoins
    ld bc, 4
    call Memcpy
    jp RamOff
.bad
    call RamOff
    xor a
    ld hl, wProfCoins
    ld [hl+], a
    ld [hl+], a
    ld [hl+], a
    ld [hl], a
    ret

SaveProfile:
    call RamOn
    ld hl, ProfMagic
    ld de, PROF_MAGIC
    ld bc, 4
    call Memcpy
    ld hl, wProfCoins
    ld de, PROF_DATA
    ld bc, 4
    call Memcpy
    call ProfSum
    ld [PROF_SUM], a
    jp RamOff

; a = checksum dei 4 byte del profilo in SRAM (RAM abilitata)
ProfSum:
    ld hl, PROF_DATA
    ld b, 4
    ld a, $A5
.s
    rlca
    add [hl]
    inc hl
    dec b
    jr nz, .s
    ret

ProfMagic:
    db "MP01"

; a = artefatto -> nz se nel profilo. Preserva bc, de.
OwnsArt:
    ld hl, wProfOwn
    cp 8
    jr c, .lo
    inc hl
    sub 8
.lo
    push bc
    ld b, a
    inc b
    ld a, 1
.s
    dec b
    jr z, .t
    add a
    jr .s
.t
    pop bc
    and [hl]
    ret

; --- Home ----------------------------------------------------------------------

; Menu del titolo (logo gia' disegnato, LCD spento): CONTINUE (se c'e' una
; run), NEW RUN, SHOP. -> a = 0 continua, 1 nuova run, 2 negozio
TitleMenu::
    call CheckSave
    ld a, 0
    rla
    ld [wNoSave], a             ; 1 = nessuna run in corso
    ld [wMenu], a
    ; finestra sotto il logo: CONTINUE alla riga 13, NEW RUN 14, SHOP 15
    ld e, a
    add 12
    ld c, a
    ld a, 5
    sub e
    ld e, a
    ld b, 4
    ld d, 12
    call DrawBox
    ld a, [wNoSave]
    and a
    jr nz, .noCont
    TEXT strContinue, 7, 13
.noCont
    TEXT strNewGame, 7, 14
    TEXT strShop, 7, 15
    call .cursor
    call NeutralMood
    ld a, SONG_TITLE
    call PlayMusic
    call LCDOn
.wait
    call WaitVBlank
    ld hl, wCounter             ; (seme del mondo)
    inc [hl]
    jr nz, .nc
    inc hl
    inc [hl]
.nc
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_UP, a
    jr nz, .up
    and PADF_DOWN | PADF_SELECT
    jr nz, .down
    ldh a, [hJoyPressed]
    and PADF_START | PADF_A
    jr z, .wait
    ld a, [wMenu]
    ret
.up
    call .noCursor
    ld a, [wNoSave]
    ld b, a
    ld a, [wMenu]
    cp b
    jr nz, .u
    ld a, 3
.u
    dec a
    jr .set
.down
    call .noCursor
    ld a, [wMenu]
    inc a
    cp 3
    jr c, .set
    ld a, [wNoSave]
.set
    ld [wMenu], a
    call .cursor
    ld a, SFX_BLIP
    rst PlaySfx
    jr .wait
.cursor
    ld b, ">"
    jr .put
.noCursor
    ld b, " "
.put
    ld a, [wMenu]
    swap a
    add a                       ; * 32: una riga
    ld l, a
    ld h, 0
    ld de, _SCRN0 + 13 * 32 + 5
    add hl, de
    ld [hl], b
    ret

; --- Nuova run ------------------------------------------------------------------

; Dopo InitStats: gli artefatti del profilo valgono per questa run
RunStart::
    call LoadProfile
    ld hl, wProfOwn
    ld de, wRunArt
    ld a, [hl+]
    ld [de], a
    inc de
    ld a, [hl]
    ld [de], a
    xor a
    ld [wDeaths], a
    ld [wSoulsTot], a
    ld [wSoulsTot+1], a
    ld [wPhoenix], a
    ld [wLeechAcc], a
    ; artefatti base: +1 alle loro statistiche (fino al tetto)
    ld c, 0
.base
    ld a, c
    call HasArt
    jr z, .nb
    ld a, c
    add a
    ld hl, ArtStats
    rst AddAToHL
    ld a, [hl+]
    push hl
    call StatUp
    pop hl
    ld a, [hl]
    call StatUp
.nb
    inc c
    ld a, c
    cp NUM_BASE
    jr nz, .base
    ; Archmage Tome: una magia a caso
    ld a, ART_TOME
    call HasArt
    jr z, .noTome
    ld b, NUM_SPELLS
    rst RstRandMod
    inc a
    ld b, a
    ld a, $80
.sp
    rlca
    dec b
    jr nz, .sp
    ld hl, wSpells
    or [hl]
    ld [hl], a
.noTome
    ; Veteran Blade: un'arma da mischia oltre la spada
    ld a, ART_BLADE
    call HasArt
    jr z, .noBlade
    ld b, WP_HAMMER
    rst RstRandMod              ; 0..4 = arma 1..5, bit n-1
    inc a
    ld b, a
    ld a, $80
.wp
    rlca
    dec b
    jr nz, .wp
    ld hl, wWOwn
    or [hl]
    ld [hl], a
.noBlade
    ld a, MAX_HP_CAP
    ldh [hHearts], a
    ld a, $FF
    ld [wStamina], a
    jp ApplyStats

; a = statistica ($FF nessuna): +1 se sotto il tetto
StatUp:
    cp $FF
    ret z
    ld e, a
    ld hl, StatCap
    rst AddAToHL
    ld b, [hl]
    ld hl, wStat
    ld a, e
    rst AddAToHL
    ld a, [hl]
    cp b
    ret nc
    inc [hl]
    ret

ArtStats:
    db ST_HP, ST_REG
    db ST_PER, $FF
    db ST_ASP, ST_PRC
    db ST_ATK, ST_RNG
    db ST_DEF, $FF
    db ST_SPD, ST_STA
    db ST_VIS, $FF
    db ST_MAS, $FF
    db ST_LCK, $FF
    ASSERT @ - ArtStats == NUM_BASE * 2

; --- Morte -----------------------------------------------------------------------

; Cuori finiti: rinascere (anime o piuma) o finire la run. Torna se si rinasce.
DeathChoice::
    call LCDOff
    call LoadTextTiles          ; (ShowGameScreen rimette quelle del gioco)
    call ClearBGMap
    call HideSprites
    call SetDayPalette
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    ldh [hToast], a
    ldh [hFontOfs], a
    BOX 0, 2, 20, 14
    TEXT strDied, 6, 4
    ; costo: 5 * (morti + 1)
    ld a, [wDeaths]
    inc a
    ld b, 5
    call Mul8
    ld a, l
    ld [wCost], a
    ld a, h
    ld [wCost+1], a
    xor a
    ld [wGain], a               ; 1 = si puo' rinascere
    ld a, [wPhoenix]
    and a
    jr nz, .noFree
    ld a, ART_PHOENIX
    call HasArt
    jr z, .noFree
    TEXT strReviveFree, 1, 7
    ld a, 2
    ld [wGain], a
    jr .end
.noFree
    TEXT strRevive, 1, 7
    ld a, [wCost]
    ld l, a
    ld a, [wCost+1]
    ld h, a
    push hl
    call PutNum4
    ld hl, strSoulsW
    rst RstPrintStr
    pop bc
    ld a, [wSouls]
    sub c
    ld a, [wSouls+1]
    sbc b
    jr c, .poor
    ld a, 1
    ld [wGain], a
    jr .end
.poor
    TEXT strNoSouls, 2, 9
.end
    TEXT strEndRun, 2, 11
    TEXT strSoulsHave, 2, 13
    ld a, [wSouls]
    ld l, a
    ld a, [wSouls+1]
    ld h, a
    call PutNum4
    call LCDOn
.wait
    call WaitVBlank
    call ReadJoypad
    ldh a, [hJoyPressed]
    bit PADB_B, a
    jr nz, .quit
    and PADF_A | PADF_START
    jr z, .wait
    ld a, [wGain]
    and a
    jr nz, .revive
    ld a, SFX_BLIP
    rst PlaySfx
    jr .wait
.quit
    xor a
    jp EndRun
.revive
    cp 2
    jr z, .feather
    ld hl, wCost
    ld a, [wSouls]
    sub [hl]
    ld [wSouls], a
    inc hl
    ld a, [wSouls+1]
    sbc [hl]
    ld [wSouls+1], a
    ld hl, wDeaths
    inc [hl]
    jr .ok
.feather
    ld a, 1
    ld [wPhoenix], a
.ok
    ld a, SFX_PRAY
    rst PlaySfx
    jp LCDOff                   ; (la stanza si ridisegna)

; --- Fine della run ---------------------------------------------------------------

; a = 1 vittoria, 0 abbandono: relic coin nel profilo, la run si cancella
EndRun::
    ld [wWonRun], a
    call LCDOff
    call SetDayPalette
    call LoadTextTiles
    call ClearBGMap
    call HideSprites
    xor a
    ldh [rSCX], a
    ldh [rSCY], a
    ld [wGain], a
    ldh [hFontOfs], a
    BOX 0, 0, 20, 18
    ld a, [wWonRun]
    and a
    ld hl, strRunOver
    jr z, .t
    ld hl, strWin
    ld a, 10                    ; la stella
    ld [wGain], a
.t
    ld de, _SCRN0 + 2 * 32 + 5
    rst RstPrintStr
    ; castelli: 3 per ognuno raggiunto (oggetto preso), 2 in piu' se battuto
    ld hl, strRCastles
    ld de, _SCRN0 + 5 * 32 + 2
    rst RstPrintStr
    ldh a, [hKeys]
    call PutNum2S
    ld c, 1
.k
    ldh a, [hKeys]
    cp c
    jr c, .kd
    ld a, 3
    call .add
    ld a, c
    push bc
    call CastleWon
    pop bc
    ld a, 2
    call nz, .add
    inc c
    ld a, c
    cp NUM_CASTLES
    jr nz, .k
.kd
    ; mappa: 1 ogni 5% (500 stanze viste)
    call CountSeen              ; hl = stanze viste
    push hl
    ld bc, -500
    ld e, 0
.m5
    add hl, bc
    jr nc, .m5d
    inc e
    jr .m5
.m5d
    ld a, e
    call .add
    ld hl, strRMap
    ld de, _SCRN0 + 7 * 32 + 2
    rst RstPrintStr
    pop hl
    ld bc, -100
    ld a, $FF
.pc
    inc a
    add hl, bc
    jr c, .pc
    call PutNum2S
    ld hl, strPer100
    rst RstPrintStr
    ; livello: 1 ogni 2
    ld hl, strRLevel
    ld de, _SCRN0 + 9 * 32 + 2
    rst RstPrintStr
    ld a, [wPLevel]
    push af
    call PutNum2S
    pop af
    srl a
    call .add
    ; anime raccolte: 1 ogni 50
    ld hl, strRSouls
    ld de, _SCRN0 + 11 * 32 + 2
    rst RstPrintStr
    ld a, [wSoulsTot]
    ld l, a
    ld a, [wSoulsTot+1]
    ld h, a
    push hl
    call PutNum4
    pop hl
    ld bc, -50
    ld e, 0
.s50
    add hl, bc
    jr nc, .s50d
    inc e
    jr .s50
.s50d
    ld a, e
    call .add
    ; totale
    ld hl, strRCoins
    ld de, _SCRN0 + 14 * 32 + 2
    rst RstPrintStr
    ld a, [wGain]
    call PutNum2S
    ; nel profilo; la run non c'e' piu'
    call LoadProfile
    ld a, [wGain]
    ld hl, wProfCoins
    add [hl]
    ld [hl+], a
    ld a, [hl]
    adc 0
    ld [hl-], a
    ld a, [hl+]
    sub LOW(MAX_COINS + 1)
    ld a, [hl]
    sbc HIGH(MAX_COINS + 1)
    jr c, .cok
    ld a, HIGH(MAX_COINS)
    ld [hl-], a
    ld [hl], LOW(MAX_COINS)
.cok
    call SaveProfile
    call RamOn
    xor a
    ld [SAVE_MAGIC], a          ; nessuna run da continuare
    call RamOff
    TEXT strStart, 4, 16
    call LCDOn
    call WaitStart
    jp Title
; a = monete in piu' (wGain, fino a 255)
.add
    push hl
    ld hl, wGain
    add [hl]
    jr nc, .an
    ld a, $FF
.an
    ld [hl], a
    pop hl
    ret

; -> hl = stanze fuori dalla nebbia
CountSeen:
    call RamOn
    ld hl, SAVE_SEEN
    ld bc, WORLD_BYTES
    ld de, 0
.b
    ld a, [hl+]
.bit
    and a
    jr z, .next
    inc de
    ld [wCost], a               ; (a & (a - 1): toglie il bit piu' basso)
    dec a
    push hl
    ld hl, wCost
    and [hl]
    pop hl
    jr .bit
.next
    dec bc
    ld a, b
    or c
    jr nz, .b
    call RamOff
    ld h, d
    ld l, e
    ret

; --- Negozio ----------------------------------------------------------------------

Shop::
    call LoadProfile
    xor a
    ld [wShopSel], a
    ld [wShopTop], a
    ldh [hFontOfs], a
    dec a
    ld [wShopOld], a            ; i nomi sono da scrivere
    call LCDOff
    call ClearBGMap
    call HideSprites
    BOX 0, 0, 20, 4             ; monete e tasti
    BOX 0, 4, 20, 9             ; la lista (SHOP_LINES voci per volta)
    BOX 0, 13, 20, 5            ; la voce scelta: effetto e prezzo
    TEXT strCoins, 1, 1
    TEXT strShopHint, 1, 2
    call .coins
    call .list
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
    jr nz, .buy
    and PADF_B | PADF_START
    jr z, .loop
    jp Title
.up
    ld a, [wShopSel]
    and a
    jr nz, .u
    ld a, NUM_ARTS
.u
    dec a
    jr .set
.down
    ld a, [wShopSel]
    inc a
    cp NUM_ARTS
    jr c, .set
    xor a
.set
    ld [wShopSel], a
    ld a, SFX_BLIP
    rst PlaySfx
    call .list
    jr .loop
.buy
    ld a, [wShopSel]
    call OwnsArt
    jr nz, .no
    ld a, [wShopSel]
    call ArtPrice
    ld b, a
    ld a, [wProfCoins]
    sub b
    ld c, a
    ld a, [wProfCoins+1]
    sbc 0
    jr c, .no
    ld [wProfCoins+1], a
    ld a, c
    ld [wProfCoins], a
    ld a, [wShopSel]
    ld hl, wProfOwn
    cp 8
    jr c, .lo
    inc hl
    sub 8
.lo
    ld b, a
    inc b
    ld a, $80
.sh
    rlca
    dec b
    jr nz, .sh
    or [hl]
    ld [hl], a
    call SaveProfile
    ld a, SFX_KEY
    rst PlaySfx
    call .coins
    call .list
    jp .loop
.no
    ld a, SFX_BLIP
    rst PlaySfx
    jp .loop
; monete, allineate a destra
.coins
    ld de, _SCRN0 + 1 * 32 + 15
    ld a, [wProfCoins]
    ld l, a
    ld a, [wProfCoins+1]
    ld h, a
    jp PutNum4
; le voci visibili (la scelta sempre dentro), poi effetto e prezzo
.list
    ld hl, wShopTop
    ld a, [wShopSel]
    cp [hl]
    jr nc, .t1
    ld [hl], a
.t1
    sub [hl]
    cp SHOP_LINES
    jr c, .t2
    ld a, [wShopSel]
    sub SHOP_LINES - 1
    ld [hl], a
.t2
    ld a, [wShopTop]            ; i nomi si riscrivono solo se la lista scorre
    ld hl, wShopOld
    sub [hl]
    ld [wShopRedo], a
    ld a, [wShopTop]
    ld [hl], a
    ld c, 0
.line
    push bc
    ld a, c
    add 5
    ld c, a
    ld b, 1
    call ScrnAddr
    ld d, h
    ld e, l
    pop bc
    push bc
    ld a, [wShopTop]
    add c
    ld c, a                     ; voce
    ld hl, wShopSel
    cp [hl]
    ld a, ">"
    jr z, .cur
    ld a, " "
.cur
    call PutChar
    ld a, [wShopRedo]
    and a
    jr nz, .name
    ld a, e
    add 16                      ; (stessa riga: niente riporto)
    ld e, a
    jr .named
.name
    ld a, c
    ld hl, ArtNames
    call .str
    ld c, 18
    call PadTo
.named
    pop bc
    push bc
    ld a, [wShopTop]
    add c
    call OwnsArt
    ld a, CH_CHECK              ; gia' comprato
    jr nz, .mark
    ld a, " "
.mark
    call PutChar
    pop bc
    inc c
    ld a, c
    cp SHOP_LINES
    jr nz, .line
    ; effetto (due righe) e prezzo
    ld de, _SCRN0 + 14 * 32 + 1
    ld a, [wShopSel]
    ld hl, ArtDescs
    call .str
    ld c, 19
    call PadTo
    ld de, _SCRN0 + 15 * 32 + 1
    ld a, [wShopSel]
    ld hl, ArtDescs2
    call .str
    ld c, 19
    call PadTo
    ld de, _SCRN0 + 16 * 32 + 1
    ld a, [wShopSel]
    call OwnsArt
    ld hl, strOwned
    jr nz, .price
    ld hl, strPrice
    rst RstPrintStr
    ld a, [wShopSel]
    call ArtPrice
    call PutNum2S
    ld hl, strEmpty
.price
    rst RstPrintStr
    ld c, 19
    jp PadTo
; a = voce, hl = tabella di puntatori: stampa la sua stringa. Preserva c.
.str
    add a
    rst AddAToHL
    ld a, [hl+]
    ld h, [hl]
    ld l, a
    rst RstPrintStr
    ret

; a = voce -> a = prezzo
ArtPrice:
    cp NUM_BASE
    ld a, PRICE_BASE
    ret c
    ld a, PRICE_ADV
    ret

ArtNames:
    dw strA0, strA1, strA2, strA3, strA4, strA5, strA6, strA7
    dw strA8, strA9, strA10, strA11, strA12, strA13, strA14
ArtDescs:                       ; effetto: prima riga
    dw strD0, strD1, strD2, strD3, strD4, strD5, strD6, strD7
    dw strD8, strD9, strD10, strD11, strD12, strD13, strD14
ArtDescs2:                      ; seconda riga
    dw strE0, strEmpty, strE2, strE3, strEmpty, strE5, strEmpty, strEmpty
    dw strEmpty, strE9, strEmpty, strEmpty, strE12, strEmpty, strE14

SECTION "Run text", ROMX, BANK[3]
strShop:       db "SHOP", 0
strPer100:     db "/100", 0
strOwned:      db "OWNED", 0
strPrice:      db "PRICE ", 0
strEmpty:      db 0
strCoins:      db "RELIC COINS", 0
strShopHint:   db "A:BUY       B:BACK", 0
strDied:       db "YOU DIED", 0
strRevive:     db "A:REVIVE", 0
strReviveFree: db "A:REVIVE - FEATHER", 0
strSoulsW:     db " SOULS", 0
strNoSouls:    db "NOT ENOUGH SOULS", 0
strEndRun:     db "B:END THE RUN", 0
strSoulsHave:  db "YOUR SOULS ", 0
strRunOver:    db "RUN OVER", 0
strRCastles:   db "CASTLES   ", 0
strRMap:       db "MAP       ", 0
strRLevel:     db "LEVEL     ", 0
strRSouls:     db "SOULS   ", 0
strRCoins:     db "RELIC COINS +", 0
strA0:  db "TEARS OF ALYA", 0
strA1:  db "EYE OF BEMHOG", 0
strA2:  db "FANG OF KARKZ", 0
strA3:  db "BRACERS OF JUGO", 0
strA4:  db "SCALE OF ROGKA", 0
strA5:  db "BOOTS OF HASTE", 0
strA6:  db "LIGHT OF BAETH", 0
strA7:  db "BELT OF HUGUR", 0
strA8:  db "CHARM OF YOUN", 0
strA9:  db "ARCHMAGE TOME", 0
strA10: db "THIRD EYE", 0
strA11: db "LEECH PENDANT", 0
strA12: db "PHOENIX FEATHER", 0
strA13: db "SOUL MAGNET", 0
strA14: db "VETERAN BLADE", 0
strD0:  db "+1 HEARTS", 0
strE0:  db "+1 REGEN", 0
strD1:  db "+1 PERCEPTION", 0
strD2:  db "+1 ATK SPEED", 0
strE2:  db "+1 PIERCE", 0
strD3:  db "+1 ATTACK", 0
strE3:  db "+1 REACH", 0
strD4:  db "+1 DEFENSE", 0
strD5:  db "+1 SPEED", 0
strE5:  db "+1 STAMINA", 0
strD6:  db "+1 VISION", 0
strD7:  db "+1 MASS", 0
strD8:  db "+1 LUCK", 0
strD9:  db "START WITH A", 0
strE9:  db "RANDOM SPELL", 0
strD10: db "SEE NEARBY ROOMS", 0
strD11: db "HEAL WHEN HITTING", 0
strD12: db "THE FIRST DEATH", 0
strE12: db "IS FREE", 0
strD13: db "SOULS: RANGE, TIME", 0
strD14: db "START WITH AN", 0
strE14: db "EXTRA WEAPON", 0
