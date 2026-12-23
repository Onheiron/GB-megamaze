; =============================================================================
; monsters.asm - diavoletti e colpi di spada
; =============================================================================
;
; Fino a MON_N mostri per schermata. Si muovono di tile in tile come l'omino.
; Le loro statistiche (salute, armatura, danno, velocita', raggio d'aggro,
; stazza, esperienza) dipendono dal tipo e dal livello della stanza: le
; calcola SetupMonsters in wMS, una riga per tipo.
; A ogni incrocio un mostro che "sente" il giocatore (distanza di cammino
; entro il suo raggio, dalla mappa delle distanze di ai.asm) scende lungo la
; mappa verso di lui; gli altri girano a caso (evitando di tornare indietro).
; Ogni slot e' una struttura di MON_SIZE byte: per lavorarci la si copia in
; hCur*, si aggiorna con indirizzi fissi e la si ricopia nello slot.

DEF MON_N         EQU 4         ; fino a 3 + 1 nelle stanze di castello
DEF MON_SIZE      EQU 20
DEF MON_OAM       EQU 3         ; primo sprite OAM dei mostri
DEF SPAWN_DELAY   EQU 40        ; frame fra la comparsa di un mostro e l'altro
DEF RESPAWN_TIME  EQU 240       ; frame prima che uno sconfitto ricompaia
DEF POOF_TIME     EQU 16
DEF STUN_TIME     EQU 20
DEF SWORD_TIME    EQU 10
DEF INVULN_TIME   EQU 45
DEF MAX_HP_CAP    EQU 14        ; 7 cuori: quanti ne stanno nell'HUD
DEF KNOCK_SPD     EQU 128       ; velocita' della spinta (2 px a frame)
DEF SPAWN_COOL    EQU 30        ; appena comparso non morde subito

; tipi
DEF MT_DEVIL EQU 0          ; insegue di tile in tile
DEF MT_BAT   EQU 1          ; vola sopra muri e acqua, in diagonale
DEF MT_SLIME EQU 2          ; lenta; la grande colpita a morte si divide in due
DEF MT_SKEL  EQU 3          ; allineato col giocatore si ferma e lancia un osso
DEF SKEL_MIN_LEVEL EQU 2
; i nuovi (creatures.asm)
DEF MT_SNAIL  EQU 4         ; lentissima; guardata si chiude, girati sputa acido
DEF MT_SPIKE  EQU 5         ; rotola; allineata carica fino al muro, poi stordita
DEF MT_SCORP  EQU 6         ; la puntura da' uno stato alterato
DEF MT_SPIDER EQU 7         ; come lo scorpione, piu' veloce e piu' debole
DEF MT_MAGE   EQU 8         ; si teletrasporta e lancia incantesimi
DEF MT_WITCH  EQU 9         ; lancia pozioni da vicino, si cura bevendo
DEF MT_VAMP   EQU 10        ; vola come il pipistrello; vicino diventa uomo e morde
DEF NUM_MT   EQU 11
; per tipo (MonFlags)
DEF MFB_FLY  EQU 0          ; vola (sopra muri, acqua e alberi)
DEF MFB_AUX  EQU 1          ; hCAux e' un conto alla rovescia (pausa fra i lanci)

; statistiche per tipo nella stanza (wMS)
DEF MS_HP    EQU 0          ; salute (la melma grande; la piccola ne ha meta')
DEF MS_ARM   EQU 1          ; armatura: si toglie dal danno della spada
DEF MS_DMG   EQU 2          ; mezzi cuori a ogni morso
DEF MS_SPD   EQU 3          ; velocita' in 1/64 di pixel a frame
DEF MS_AGG   EQU 4          ; raggio d'aggro in tile (di cammino)
DEF MS_MASS  EQU 5          ; stazza: resiste alla spinta, spinge l'omino
DEF MS_XP    EQU 6
DEF MS_COOL  EQU 7          ; frame fra un morso e l'altro
DEF MS_SIZE  EQU 8

DEF MS_EMPTY EQU 0
DEF MS_ALIVE EQU 1
DEF MS_POOF  EQU 2

; direzioni dei mostri: 0 N, 1 E, 2 S, 3 W (opposta = xor 2)

SECTION "Monster vars", WRAM0
wMon:       ds MON_N * MON_SIZE
wMonSlot:   ds 1
wMonMax:    ds 1
wMdx:       ds 1
wMdy:       ds 1
; giocatore
wProjDmg::  ds 1                ; danno di ossi e proiettili
wSkelCD:    ds 1                ; frame fra due lanci dello scheletro
wDead::     ds 1

SECTION "Monster stats", WRAMX
wMS::       ds NUM_MT * MS_SIZE

SECTION "Monster code", ROMX, BANK[1]

; Svuota gli slot e programma le comparse (a = numero di mostri)
InitMonsters:
    ld [wMonMax], a
    call ClearProj
    ld hl, wMon
    ld bc, MON_N * MON_SIZE
    xor a
    call Memset
    ; comparse scaglionate: SPAWN_DELAY, 2*SPAWN_DELAY, ...
    ld hl, wMon + (hCTimer - hCur)
    ld de, MON_SIZE
    ld a, SPAWN_DELAY
    ld b, MON_N
.t
    ld [hl], a
    add hl, de
    add SPAWN_DELAY
    dec b
    jr nz, .t
    ret

; Inizia un fendente (se e' passata la pausa dal precedente: cadenza)
StartSword:
    ld a, [wSwordCool]
    and a
    ret nz
    call AttackStart            ; (archi: freccia e stamina)
    ret z
    ld a, [wSwordCD]
    add SWORD_TIME
    ld [wSwordCool], a
    ld a, SWORD_TIME
    ldh [hSword], a
    ld a, SFX_SWORD
    rst PlaySfx
    xor a
    ld [wBossHit], a
    ld hl, wMon + (hCHit - hCur)
    ld de, MON_SIZE
    ld b, MON_N
    xor a
.c
    ld [hl], a
    add hl, de
    dec b
    jr nz, .c
    ret

; Riquadro colpito e sprite della spada (sprite 1)
UpdateSword:
    ld a, [wSwordCool]
    and a
    jr z, .cool
    dec a
    ld [wSwordCool], a
.cool
    call AttackTick             ; riquadro del colpo (weapons.asm)
    jr nz, .on
    xor a
    ld [wShadowOAM + 4], a
    ret
.on
    ld a, [wAtkFace]
    add a
    add a                   ; 4 byte per orientamento
    ld hl, SwordTable
    rst AddAToHL
    ld de, wShadowOAM + 4
    inc hl
    ldh a, [hPY]
    add [hl]
    add 16
    ld [de], a
    inc de
    dec hl
    ldh a, [hPX]
    add [hl]
    add 8 + 4
    ld [de], a
    inc hl
    inc hl
    inc de
    ld a, [hl+]
    ld [de], a
    inc de
    ld a, [hl]
    ld [de], a
    ret

; per hFacing (giu', su, destra, sinistra): dx, dy, tile, attributi
SwordTable:
    db 0, 8, T_SWORD_V, $40
    db 0, -8, T_SWORD_V, 0
    db 8, 0, T_SWORD_H, 0
    db -8, 0, T_SWORD_H, $20

; Morso del mostro corrente: danno e spinta dalla sua riga di wMS
HurtPlayer:
    ldh a, [hCType]
    call MonStatPtr
    inc hl
    inc hl
    ld a, [hl+]             ; MS_DMG
    push af
    inc hl
    inc hl
    ld a, [hl]              ; MS_MASS
    inc a
    ld d, a
    ldh a, [hCX]
    ld b, a
    ldh a, [hCY]
    ld c, a
    ld a, d
    call SetKnock
    pop af
    call HurtBy
    jp BiteFx                   ; veleni, vampiro (creatures.asm)
; a = mezzi cuori tolti, meno la difesa (almeno uno); a zero segnala la
; morte (gestita dal loop di gioco)
HurtBy:
    ld b, a
    ld a, [wDef]
    ld c, a
    ld a, b
    sub c
    jr z, .min
    jr nc, .dmg
.min
    ld a, 1
.dmg
    ld b, a
    ld [wLastDmg], a
    ld a, INVULN_TIME
    ldh [hInvuln], a
    ldh a, [hHearts]
    sub b
    jr z, .dead
    jr c, .dead
    ldh [hHearts], a
    ld a, SFX_HURT
    rst PlaySfx
    jp DrawHUD
.dead
    ld a, SFX_DEATH
    rst PlaySfx
    xor a
    ldh [hHearts], a
    inc a
    ld [wDead], a
    jp DrawHUD

; Mostri in base al livello della stanza L (hLevel, 1..10):
;   numero = 1 + (L >= 4) + (L >= 7) + 1 nelle stanze di castello (+1 di notte)
; e la tabella wMS delle statistiche di ogni tipo (vedi MonTypeTab).
SetupMonsters:
    call CurCellMask
    ld c, a
    inc c
    ldh a, [hLevel]
    cp 4
    jr c, .n
    inc c
    cp 7
    jr c, .n
    inc c
.n
    push bc
    call MonStats
    call FlowReset              ; ai.asm: mappa delle distanze da rifare
    pop bc
    ; di notte uno in piu'
    ldh a, [hPhase]
    cp PH_NIGHT
    jr nz, .day
    ld a, c
    cp MON_N
    jr nc, .day
    inc c
.day
    ldh a, [hBossT]
    and a
    jr z, .normal
    cp BT_MINI
    jr c, .arena
    ; guardiano: un mostro in meno attorno
    dec c
    ld a, c
    call InitMonsters
    jp InitBoss
.arena
    xor a                   ; nell'arena solo il boss (e chi evoca)
    call InitMonsters
    jp InitBoss
.normal
    ld a, c
    jp InitMonsters

; per tipo: salute base e crescita a livello, armatura base, crescita del
; danno (in quarti a livello), velocita' base e crescita, aggro base,
; stazza base, esperienza base. Con l = L - 1 (0..9):
;   salute = hp + hpG * l        armatura = arm + l / 3
;   danno  = 1 + dmgG * l / 4    velocita' = spd + spdG * L
;   aggro  = agg + L             stazza = mass + l / 3 ($80: sempre 0)
;   XP     = xp * L(L+1)/2       pausa fra i morsi = 50 - 3L
MonTypeTab:
    ;  hp hpG arm dmgG spd spdG agg mass xp
    db 2, 2,  0,  3,   20, 3,   5,  0,   2     ; diavoletto
    db 1, 1,  0,  2,   22, 3,   4,  $80, 1     ; pipistrello
    db 3, 2,  0,  2,   12, 2,   3,  1,   1     ; melma
    db 2, 2,  1,  2,   16, 2,   6,  1,   3     ; scheletro
    db 4, 3,  3,  3,   5,  1,   5,  3,   3     ; chiocciola
    db 3, 2,  2,  3,   8,  1,   7,  2,   3     ; palla chiodata
    db 3, 2,  1,  2,   16, 2,   5,  1,   3     ; scorpione
    db 2, 1,  0,  1,   24, 3,   6,  0,   2     ; ragno
    db 3, 2,  0,  2,   14, 1,   8,  1,   4     ; mago
    db 4, 2,  0,  2,   12, 1,   6,  1,   4     ; strega
    db 3, 2,  1,  3,   22, 3,   5,  $80, 4     ; vampiro
DEF MTT_SIZE EQU 9

; a = tipo -> hl = sua riga di wMS. Preserva bc, de.
MonStatPtr::
    add a
    add a
    add a
    ld hl, wMS
    jp AddAToHL

; Tabella wMS per il livello della stanza
MonStats:
    ld hl, MonTypeTab
    ld de, wMS
    ld c, NUM_MT
.type
    ldh a, [hLevel]
    dec a
    ld b, a                     ; l
    ; salute
    ld a, [hl+]
    ld [wTmp2], a
    ld a, [hl+]                 ; crescita
    push hl
    ld h, a
    ld a, [wTmp2]
    inc b
    jr .hpm
.hpl
    add h
.hpm
    dec b
    jr nz, .hpl
    pop hl
    ld [de], a                  ; MS_HP
    inc de
    ldh a, [hLevel]
    dec a
    ld b, a
    push bc
    ld a, b
    ld b, 3
    push de
    call DivB
    pop de
    pop bc
    ld [wTmp3], a               ; l / 3
    add [hl]
    inc hl
    ld [de], a                  ; MS_ARM
    inc de
    ; danno = 1 + dmgG * l / 4
    ld a, [hl+]
    push hl
    ld h, a
    xor a
    inc b
    jr .dm
.dl
    add h
.dm
    dec b
    jr nz, .dl
    pop hl
    srl a
    srl a
    inc a
    ld [de], a                  ; MS_DMG
    inc de
    ; velocita'
    ld a, [hl+]
    ld [wTmp2], a
    ld a, [hl+]
    push hl
    ld h, a
    ldh a, [hLevel]
    ld b, a
    ld a, [wTmp2]
.sl
    add h
    dec b
    jr nz, .sl
    pop hl
    ld [de], a                  ; MS_SPD
    inc de
    ldh a, [hLevel]
    add [hl]
    inc hl
    ld [de], a                  ; MS_AGG
    inc de
    ld a, [hl+]
    bit 7, a
    jr z, .massG
    xor a                       ; chi vola non ha stazza
    jr .mass
.massG
    ld b, a
    ld a, [wTmp3]
    add b
.mass
    ld [de], a                  ; MS_MASS
    inc de
    ; XP
    ld a, [hl+]
    push hl
    push de
    push bc
    ld b, a
    ldh a, [hLevel]
    dec a
    ld hl, XPLTab
    rst AddAToHL
    ld a, [hl]
    call Mul8
    ld a, h
    and a
    ld a, l
    jr z, .xp
    ld a, $FF
.xp
    pop bc
    pop de
    pop hl
    ld [de], a                  ; MS_XP
    inc de
    ; pausa fra i morsi
    ldh a, [hLevel]
    ld b, a
    add a
    add b
    cpl
    inc a
    add 50
    ld [de], a                  ; MS_COOL
    inc de
    dec c
    jp nz, .type
    ; ossi: il danno dello scheletro; lanci piu' fitti ai livelli alti
    ld a, [wMS + MT_SKEL * MS_SIZE + MS_DMG]
    ld [wProjDmg], a
    ldh a, [hLevel]
    add a
    add a
    add a
    cpl
    inc a
    add 118                     ; 110..30
    ld [wSkelCD], a
    ret

; a / b -> a (usa d)
DivB:
    ld d, 0
.l
    cp b
    jr c, .d
    sub b
    inc d
    jr .l
.d
    ld a, d
    ret

; -----------------------------------------------------------------------------
UpdateMonsters:
    xor a
    ld [wMonSlot], a
.loop
    call MonPtr
    push hl
    ld de, hCur
    ld bc, MON_SIZE
    call Memcpy
    call UpdateMonster
    pop de
    ld hl, hCur
    ld bc, MON_SIZE
    call Memcpy
    call DrawMonster
    ld hl, wMonSlot
    inc [hl]
    ld a, [hl]
    cp MON_N
    jr nz, .loop
    jp UpdateProj

MonPtr:
    ld a, [wMonSlot]
    ld b, a
    add a
    add a
    add b
    add a
    add a                   ; * 20 = MON_SIZE
    ASSERT MON_SIZE == 20
    ld hl, wMon
    jp AddAToHL

UpdateMonster:
    ldh a, [hCState]
    cp MS_ALIVE
    jr z, .alive
    cp MS_POOF
    jr z, .poof
    ; vuoto: aspetta il turno di comparsa (solo gli slot attivi)
    ld a, [wMonMax]
    ld b, a
    ld a, [wMonSlot]
    cp b
    ret nc
    ld hl, hCTimer
    dec [hl]
    ret nz
    jp MonSpawn
.poof
    ld hl, hCTimer
    dec [hl]
    ret nz
    xor a
    ldh [hCState], a
    ld a, RESPAWN_TIME
    ldh [hCTimer], a
    ret
.alive
    ldh a, [hCStun]
    and a
    jr z, .notStunned
    dec a
    ldh [hCStun], a
.notStunned
    ldh a, [hCCool]
    and a
    jr z, .noCool
    dec a
    ldh [hCCool], a
.noCool
    ldh a, [hCType]              ; attesa del lancio (scheletro, ...)
    call MonFlag
    bit MFB_AUX, a
    jr z, .noAux
    ldh a, [hCAux]
    and a
    jr z, .noAux
    dec a
    ldh [hCAux], a
.noAux
    ldh a, [hCTimer]             ; fermo (scheletro che lancia)
    and a
    jr z, .free
    dec a
    ldh [hCTimer], a
    jr .checks
.free
    ldh a, [hCType]
    cp MT_SNAIL
    jr nz, .notSnail
    call SnailTick              ; c: guardata, chiusa e ferma
    jr c, .checks
.notSnail
    ldh a, [hCType]
    call MonFlag
    bit MFB_FLY, a
    jr z, .walker
    call MonMove
    call VampNear               ; c: vampiro vicino, punta dritto all'omino
    jr c, .checks
    call AtTarget
    jr nz, .checks
    call MonBaseSpd
    call BatTarget
    jr .checks
.walker
    call MonMove
    ; arrivato alla destinazione?
    call AtTarget
    jr nz, .checks
    ldh a, [hCX]
    ldh [hCPX], a
    ldh a, [hCY]
    ldh [hCPY], a
    ; spinta ancora da fare: un'altra tile nella stessa direzione
    ldh a, [hCKnock]
    and a
    jr z, .noKnock
    dec a
    ldh [hCKnock], a
    ldh a, [hCDir]
    call TryDirAny
    jr nc, .checks
    xor a
    ldh [hCKnock], a
.noKnock
    call SpikeStep              ; nc: palla in carica (o appena schiantata)
    jr nc, .checks
    call MonBaseSpd
    ldh a, [hCStun]
    and a
    jr nz, .checks
    call MonAct                 ; nc: ha lanciato, caricato... (creatures.asm)
    call c, MonChooseDir
    ldh a, [hCType]
    cp MT_SLIME
    call z, SlimeHop            ; enemies.asm: pausa, poi il salto
.checks
    call MonSwordCheck
    ldh a, [hCState]
    cp MS_ALIVE
    ret nz
    ; morso: se e' passata la pausa dall'ultimo
    ldh a, [hInvuln]
    and a
    ret nz
    ldh a, [hCCool]
    and a
    ret nz
    call NoBite                 ; nz: palla stordita, chiocciola chiusa
    ret nz
    ldh a, [hCX]
    ld b, a
    ldh a, [hPX]
    sub b
    call Abs
    cp 6
    ret nc
    ldh a, [hCY]
    ld b, a
    ldh a, [hPY]
    sub b
    call Abs
    cp 6
    ret nc
    ldh a, [hCType]
    call MonStatPtr
    ld a, MS_COOL
    rst AddAToHL
    ld a, [hl]
    ldh [hCCool], a
    jp HurtPlayer

; Velocita' normale del mostro corrente (finita la spinta)
MonBaseSpd:
    ldh a, [hCType]
    call MonStatPtr
    ld a, MS_SPD
    rst AddAToHL
    ld a, [hl]
    ldh [hCSpd], a
    ret

; a, b -> a = |a - b| senza segno; carry se a < b
DiffAbs:
    sub b
    ret nc
    cpl
    inc a
    scf
    ret

Abs:
    bit 7, a
    ret z
    cpl
    inc a
    ret

; Avvicina (hCX, hCY) a (hCTX, hCTY): hCSpd sessantaquattresimi di pixel
; a frame (la frazione si accumula in hCAcc)
MonMove:
    ldh a, [hCSlow]             ; rallentato (scheggia di ghiaccio): un frame si', uno no
    and a
    jr z, .fast
    dec a
    ldh [hCSlow], a
    ldh a, [hFrame]
    rrca
    ret c
.fast
    ldh a, [hCSpd]
    ld b, a
    ldh a, [hCAcc]
    add b
    ld b, a
    jr nc, .nc
    ld b, $FF                   ; (non succede: spd <= 128)
.nc
    and 63
    ldh [hCAcc], a
    ld a, b
    rlca
    rlca
    and 3
    ret z
    ld c, a
    ldh a, [hCTX]
    ld b, a
    ldh a, [hCX]
    call Approach
    ldh [hCX], a
    ldh a, [hCTY]
    ld b, a
    ldh a, [hCY]
    call Approach
    ldh [hCY], a
    ret

; a = valore, b = destinazione, c = passo -> a. Usa d.
Approach:
    cp b
    ret z
    jr c, .less
    sub b                   ; distanza
    cp c
    jr c, .snap
    jr z, .snap
    sub c
    add b
    ret
.less
    ld d, a
    ld a, b
    sub d
    cp c
    jr c, .snap
    jr z, .snap
    ld a, d
    add c
    ret
.snap
    ld a, b
    ret

; a = direzione -> carry se la tile in quella direzione non e' percorribile
; da un mostro (fuori schermo, muro, cancello). Imposta hNTX/hNTY.
MonCanGo:
    push bc
    push de
    push hl
    ld hl, DirTable
    add a
    rst AddAToHL
    ldh a, [hCX]
    srl a
    srl a
    srl a
    add [hl]
    ldh [hNTX], a
    cp MAZE_TW
    jr nc, .blocked
    inc hl
    ldh a, [hCY]
    srl a
    srl a
    srl a
    add [hl]
    ldh [hNTY], a
    cp MAZE_TH
    jr nc, .blocked
    call TileAtNT
    rst TileClass
    cp TC_GATE_OPEN         ; solo pavimento (niente cancelli)
    ccf
    jr .done
.blocked
    scf
.done
    pop hl
    pop de
    pop bc
    ret

DirTable:                   ; dx, dy per N, E, S, W
    db 0, -1
    db 1, 0
    db 0, 1
    db -1, 0

; a = direzione: come TryDirAny ma rifiuta l'inversione di marcia
TryDir:
    ld b, a
    ldh a, [hCDir]
    xor 2
    cp b
    scf
    ret z
    ld a, b
    ; fall-through

; a = direzione -> nc se presa (destinazione impostata), c se bloccata
TryDirAny:
    ld b, a
    call MonCanGo
    ret c
    ld a, b
    ldh [hCDir], a
    ldh a, [hNTX]
    add a
    add a
    add a
    ldh [hCTX], a
    ldh a, [hNTY]
    add a
    add a
    add a
    ldh [hCTY], a
    and a                   ; nc
    ret

MonChooseDir:
    ; sente il giocatore? scende lungo la mappa delle distanze
    call FlowDir
    ret nc
    ; vicinissimo (sulla stessa tile) o mappa non pronta: a volte insegue
    ; in linea d'aria, altrimenti gira a caso
    rst RstRand
    cp 64
    jr nc, .random
    ld a, [wFlowNear]
    and a
    jr z, .random
    ; distanze assolute e versi (le differenze possono superare 127)
    ldh a, [hCX]
    ld b, a
    ldh a, [hPX]
    call DiffAbs
    ld [wMdx], a
    sbc a                   ; $FF se il giocatore sta a sinistra
    ldh [hMsx], a
    ldh a, [hCY]
    ld b, a
    ldh a, [hPY]
    call DiffAbs
    ld [wMdy], a
    sbc a
    ldh [hMsy], a
    ld a, [wMdx]
    ld b, a
    ld a, [wMdy]
    cp b
    jr nc, .vFirst
    call .tryH
    ret nc
    call .tryV
    ret nc
    jr .random
.vFirst
    call .tryV
    ret nc
    call .tryH
    ret nc
.random
    rst RstRand
    and 3
    ldh [hMtmp], a
    ld c, 4
.rl
    ldh a, [hMtmp]
    call TryDir
    ret nc
    ldh a, [hMtmp]
    inc a
    and 3
    ldh [hMtmp], a
    dec c
    jr nz, .rl
    ldh a, [hCDir]           ; vicolo cieco: torna indietro
    xor 2
    jp TryDirAny
.tryH
    ld a, [wMdx]
    and a
    scf
    ret z
    ldh a, [hMsx]
    and a
    ld a, 1                 ; E
    jp z, TryDir
    ld a, 3                 ; W
    jp TryDir
.tryV
    ld a, [wMdy]
    and a
    scf
    ret z
    ldh a, [hMsy]
    and a
    ld a, 2                 ; S
    jp z, TryDir
    ld a, 0                 ; N
    jp TryDir

; Colpito dalla spada?
MonSwordCheck:
    ; danno magico in sospeso (fulmine, rovi, lupo: magic.asm), senza armatura
    ldh a, [hCZap]
    and a
    jr z, .noZap
    ld b, a
    xor a
    ldh [hCZap], a
    call LeechHeal              ; (Leech Pendant, shop.asm)
    ld hl, hCHP
    ld a, [hl]
    sub b
    jr z, .slain
    jr c, .slain
    ld [hl], a
    ld a, SFX_HIT
    rst PlaySfx
    ld a, STUN_TIME / 2
    ldh [hCStun], a
    ret
.noZap
    ldh a, [hCHit]
    and a
    ret nz
    ldh a, [hCX]
    ld b, a
    ldh a, [hCY]
    ld c, a
    ld d, 8
    call InSwordBox
    ret nc
    ; colpito
    ld a, 1
    ldh [hCHit], a
    call ProjHitMon             ; (la scheggia di ghiaccio rallenta)
    call ArrowHit               ; la freccia si ferma qui
    ldh a, [hCType]
    call MonStatPtr
    inc hl
    ld a, [hl]                  ; MS_ARM
    call SwordDamage
    ld b, a
    call LeechHeal
    ld hl, hCHP
    ld a, [hl]
    sub b
    jr z, .slain
    jr c, .slain
    ld [hl], a
    ld a, SFX_HIT
    rst PlaySfx
    jr .knock
.slain
    ldh a, [hCType]
    cp MT_SLIME
    jr nz, .poof
    ldh a, [hCAux]
    and a
    jr nz, .poof
    ld a, SFX_HIT
    rst PlaySfx
    jp SlimeSplit
.poof
    ldh a, [hCX]
    ld b, a
    ldh a, [hCY]
    ld c, a
    call DropLoot               ; forse monete (weapons.asm)
    ld a, SFX_POOF
    rst PlaySfx
    ld a, MS_POOF
    ldh [hCState], a
    ld a, POOF_TIME
    ldh [hCTimer], a
    ldh a, [hCType]
    jp MonsterXP
.knock
    ; Spinta: il mostro va (veloce) verso la tile piu' lontana dal giocatore
    ; lungo la direzione del colpo, fra quella di partenza e quella di arrivo;
    ; se e' fermo su una tile, prova a spostarlo di una tile. Le tile in piu'
    ; (stazza dell'omino contro quella del mostro) le fa arrivato (hCKnock).
    ldh a, [hCX]
    ld b, a
    ldh a, [hCY]
    ld c, a
    call KnockFace              ; verso della spinta -> wKFace
    ld a, STUN_TIME
    ldh [hCStun], a
    ldh a, [hCType]
    call MonStatPtr
    ld a, MS_MASS
    rst AddAToHL
    ld a, [hl]
    call KnockGiven
    and a
    jr nz, .push
    ld a, STUN_TIME / 2         ; troppo pesante: solo un attimo fermo
    ldh [hCStun], a
    ret
.push
    dec a
    ldh [hCKnock], a
    ld a, KNOCK_SPD
    ldh [hCSpd], a
    ldh a, [hCType]
    cp MT_SLIME
    jr nz, .notSlime
    xor a                       ; la melma colpita mentre si prepara: via subito
    ldh [hCTimer], a
.notSlime
    ldh a, [hCType]
    call MonFlag
    bit MFB_FLY, a
    jp nz, BatKnock
    ldh a, [hCX]
    ld b, a
    ldh a, [hCTX]
    cp b
    jr nz, .moving
    ldh a, [hCY]
    ld b, a
    ldh a, [hCTY]
    cp b
    jr nz, .moving
    ld a, [wKFace]
    ld hl, FacingToDir
    rst AddAToHL
    ld a, [hl]
    jp TryDirAny
.moving
    ld a, [wKFace]
    and a
    jr z, .down
    dec a
    jr z, .up
    dec a
    jr z, .right
    ; sinistra: tiene la destinazione solo se sta piu' a sinistra
    ldh a, [hCPX]
    ld b, a
    ldh a, [hCTX]
    cp b
    ret c
    jr .usePrev
.right
    ldh a, [hCTX]
    ld b, a
    ldh a, [hCPX]
    cp b
    ret c
    jr .usePrev
.up
    ldh a, [hCPY]
    ld b, a
    ldh a, [hCTY]
    cp b
    ret c
    jr .usePrev
.down
    ldh a, [hCTY]
    ld b, a
    ldh a, [hCPY]
    cp b
    ret c
.usePrev
    ldh a, [hCPX]
    ldh [hCTX], a
    ldh a, [hCPY]
    ldh [hCTY], a
    ldh a, [hCDir]
    xor 2
    ldh [hCDir], a
    ret

FacingToDir:                ; giu', su, destra, sinistra -> S, N, E, W
    db 2, 0, 1, 3

; Compare in una cella a caso lontana dal giocatore
MonSpawn:
    ld c, 8                 ; tentativi
.try
    ld b, L2_W
    rst RstRandMod
    swap a                  ; *16
    add 8                   ; centro cella: (2x+1)*8
    ldh [hCX], a
    ld b, L2_H
    rst RstRandMod
    swap a
    add 8
    ldh [hCY], a
    ldh a, [hCX]
    ld b, a
    ldh a, [hPX]
    sub b
    call Abs
    cp 48
    jr nc, .ok
    ldh a, [hCY]
    ld b, a
    ldh a, [hPY]
    sub b
    call Abs
    cp 48
    jr nc, .ok
    dec c
    jr nz, .try
    ld a, SPAWN_DELAY       ; riprova piu' tardi
    ldh [hCTimer], a
    ret
.ok
    ldh a, [hCX]
    ldh [hCTX], a
    ldh [hCPX], a
    ldh a, [hCY]
    ldh [hCTY], a
    ldh [hCPY], a
    ld a, MS_ALIVE
    ldh [hCState], a
    xor a
    ldh [hCHit], a
    ldh [hCAux], a
    ldh [hCTimer], a
    ldh [hCAcc], a
    ldh [hCKnock], a
    ld a, SPAWN_COOL
    ldh [hCCool], a
    call PickType
    call PickNew                ; i nuovi, per bioma e ora (creatures.asm)
    ldh [hCType], a
    add SFX_CRY_DEVIL           ; il verso del mostro (MT_* nello stesso ordine)
    rst PlaySfx
    call MonBaseSpd
    ldh a, [hCType]
    call MonStatPtr
    ld a, [hl]                  ; MS_HP
    ldh [hCHP], a
    ld a, 12                ; appena comparso resta fermo un attimo
    ldh [hCStun], a
    rst RstRand
    and 3
    ldh [hCDir], a
    ret

; Sprite del mostro corrente (slot wMonSlot)
DrawMonster:
    ld a, [wMonSlot]
    add MON_OAM
    add a
    add a
    ld hl, wShadowOAM
    rst AddAToHL
    ldh a, [hCState]
    and a
    jr nz, .visible
    ld [hl], a
    ret
.visible
    cp MS_POOF
    ld b, T_POOF
    jr z, .tile
    ; lampeggia mentre e' stordito
    ldh a, [hCStun]
    and a
    jr z, .anim
    ldh a, [hFrame]
    and 2
    jr z, .anim
    xor a
    ld [hl], a
    ret
.anim
    push hl
    ldh a, [hCType]
    add a
    ld hl, MonTileTab
    rst AddAToHL
    ldh a, [hFrame]
    and [hl]                    ; bit del fotogramma
    jr z, .f0
    ld a, 1
.f0
    inc hl
    add [hl]
    ld b, a
    ldh a, [hCType]              ; melma: schiacciata mentre si prepara,
    cp MT_SLIME                 ; alta in salto; la piccola due tile avanti
    jr nz, .notSmall
    ldh a, [hCTimer]
    and a
    ld b, T_SLIME
    jr z, .tall
    inc b
.tall
    ldh a, [hCAux]
    and a
    jr z, .notSmall
    inc b
    inc b
.notSmall
    call MonTileFix             ; chiocciola chiusa, vampiro uomo, ...
    pop hl
.tile
    call SlimeArc               ; c = quanto e' sollevata (enemies.asm)
    ldh a, [hCY]
    add 16
    sub c
    ld [hl+], a
    ldh a, [hCX]
    add 8 + 4
    ld [hl+], a
    ld a, b
    ld [hl+], a
    ldh a, [hCType]
    push hl
    call MonFlag
    pop hl
    rrca                        ; MFB_FLY
    ld a, 0                     ; chi vola sta sopra
    jr c, .attr
    push bc
    ldh a, [hCX]
    ld b, a
    ldh a, [hCY]
    ld c, a
    push hl
    call SpritePri              ; dietro alle chiome degli alberi
    pop hl
    pop bc
.attr
    ld [hl], a
    ret

; per tipo: bit di hFrame che alterna i fotogrammi, prima tile
MonTileTab:
    db 8, T_DEVIL
    db 4, T_BAT
    db 16, T_SLIME
    db 8, T_SKEL
    db 16, T_SNAIL
    db 8, T_SPIKE
    db 8, T_SCORP
    db 4, T_SPIDER
    db 16, T_MAGE
    db 16, T_WITCH
    db 4, T_VAMP
    ASSERT @ - MonTileTab == NUM_MT * 2

; a = tipo -> a = MonFlags. Usa hl.
MonFlag:
    ld hl, MonFlags
    rst AddAToHL
    ld a, [hl]
    ret
MonFlags:
    db 0, 1 << MFB_FLY, 0, 1 << MFB_AUX
    db 1 << MFB_AUX, 0, 0, 0, 1 << MFB_AUX, 1 << MFB_AUX, 1 << MFB_FLY
    ASSERT @ - MonFlags == NUM_MT
