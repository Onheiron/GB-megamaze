; =============================================================================
; monsters.asm - diavoletti e colpi di spada
; =============================================================================
;
; Fino a MON_N diavoletti per schermata (uno in piu' nelle stanze di castello).
; Si muovono di tile in tile come l'omino, a un quarto della sua velocita': a ogni
; incrocio scelgono spesso la direzione verso il giocatore, altrimenti una a
; caso (evitando di tornare indietro).
; Ogni slot e' una struttura di MON_SIZE byte: per lavorarci la si copia in
; hCur*, si aggiorna con indirizzi fissi e la si ricopia nello slot.

DEF MON_N         EQU 4         ; fino a 3 + 1 nelle stanze di castello
DEF MON_SIZE      EQU 16
DEF MON_OAM       EQU 3         ; primo sprite OAM dei mostri
DEF SPAWN_DELAY   EQU 40        ; frame fra la comparsa di un mostro e l'altro
DEF RESPAWN_TIME  EQU 240       ; frame prima che uno sconfitto ricompaia
DEF POOF_TIME     EQU 16
DEF STUN_TIME     EQU 20
DEF SWORD_TIME    EQU 10
DEF INVULN_TIME   EQU 90
DEF START_HP      EQU 6         ; in mezzi cuori (3 cuori)
DEF MAX_HP_CAP    EQU 14        ; 7 cuori: quanti ne stanno nell'HUD
DEF START_DMG     EQU 2         ; danno della spada in mezzi cuori
DEF MAX_DMG       EQU 12        ; abbatte in un colpo anche i mostri di livello 100

; tipi
DEF MT_DEVIL EQU 0          ; insegue di tile in tile
DEF MT_BAT   EQU 1          ; vola sopra muri e acqua, in diagonale
DEF MT_SLIME EQU 2          ; lenta; la grande colpita a morte si divide in due
DEF MT_SKEL  EQU 3          ; allineato col giocatore si ferma e lancia un osso
DEF SKEL_COOLDOWN EQU 100
DEF SKEL_MIN_LEVEL EQU 8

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
wMonHP:     ds 1                ; salute dei mostri (mezzi cuori)
wSwordDmg:: ds 1                ; danno della spada (mezzi cuori)
wMonDmg:    ds 1                ; mezzi cuori tolti a ogni contatto
wDead::     ds 1
wSwordX:    ds 1
wSwordY:    ds 1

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

; Inizia un fendente (se non ce n'e' gia' uno)
StartSword:
    ldh a, [hSword]
    and a
    ret nz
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

; Posizione e sprite della spada (sprite 1)
UpdateSword:
    ldh a, [hSword]
    and a
    jr nz, .on
    ld [wShadowOAM + 4], a
    ret
.on
    dec a
    ldh [hSword], a
    ldh a, [hFacing]
    add a
    add a                   ; 4 byte per orientamento
    ld hl, SwordTable
    rst AddAToHL
    ldh a, [hPX]
    add [hl]
    ld [wSwordX], a
    inc hl
    ldh a, [hPY]
    add [hl]
    ld [wSwordY], a
    inc hl
    ld de, wShadowOAM + 4
    ld a, [wSwordY]
    add 16
    ld [de], a
    inc de
    ld a, [wSwordX]
    add 8 + 4
    ld [de], a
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

; Toglie un cuore; a zero segnala la morte (gestita dal loop di gioco)
HurtPlayer:
    ld a, [wMonDmg]
    ; fall-through
; a = mezzi cuori tolti
HurtBy:
    ld b, a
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

; Mostri in base al livello della stanza (hLevel, 1..100):
;   numero     = 1 + (L >= 30) + (L >= 65) + 1 nelle stanze di castello
;   resistenza = 1 + L/20 colpi           (1..6)
;   forza      = 1 + L/34 mezzi cuori     (1..3)
SetupMonsters:
    call CurCellMask
    ld c, a
    inc c
    ldh a, [hLevel]
    cp 30
    jr c, .n
    inc c
    cp 65
    jr c, .n
    inc c
.n
    ldh a, [hLevel]
    ld b, 20
    call DivB
    inc a
    add a                   ; in mezzi cuori: 1 + L/20 colpi della spada base
    ld [wMonHP], a
    ldh a, [hLevel]
    ld b, 34
    call DivB
    inc a
    ld [wMonDmg], a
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
    swap a                  ; * 16 = MON_SIZE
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
    ldh a, [hCAux]               ; attesa del lancio (scheletro)
    and a
    jr z, .noAux
    ld b, a
    ldh a, [hCType]
    cp MT_SKEL
    jr nz, .noAux
    dec b
    ld a, b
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
    cp MT_BAT
    jr nz, .walker
    call MonMove
    call AtTarget
    jr nz, .checks
    ld a, 1
    ldh [hCSpd], a
    call BatTarget
    jr .checks
.walker
    cp MT_SLIME
    jr nz, .move
    ldh a, [hCSpd]
    dec a
    jr nz, .move                ; spinta: veloce
    ldh a, [hFrame]
    and 2
    jr nz, .arrived            ; meta' dei passi di un diavoletto
.move
    call MonMove
.arrived
    ; arrivato alla destinazione?
    ldh a, [hCX]
    ld b, a
    ldh a, [hCTX]
    cp b
    jr nz, .checks
    ldh a, [hCY]
    ld b, a
    ldh a, [hCTY]
    cp b
    jr nz, .checks
    ldh a, [hCX]
    ldh [hCPX], a
    ldh a, [hCY]
    ldh [hCPY], a
    ld a, 1
    ldh [hCSpd], a
    ldh a, [hCStun]
    and a
    jr nz, .checks
    ldh a, [hCType]
    cp MT_SKEL
    call z, SkelThrow           ; nc: ha lanciato (resta fermo)
    call c, MonChooseDir
.checks
    call MonSwordCheck
    ldh a, [hCState]
    cp MS_ALIVE
    ret nz
    ; contatto con il giocatore
    ldh a, [hInvuln]
    and a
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
    jp HurtPlayer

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

; Avvicina (hCX, hCY) a (hCTX, hCTY) di hCSpd pixel
MonMove:
    ldh a, [hCSpd]
    ld c, a
    ; a velocita' normale si muovono un frame si' e uno no (1/4 dell'omino)
    dec a
    jr nz, .go
    ldh a, [hFrame]
    and 1
    ret nz
.go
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
    rst RstRand
    cp 160                  ; ~60%: insegue
    jr nc, .random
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
    ldh a, [hSword]
    and a
    ret z
    ldh a, [hCHit]
    and a
    ret nz
    ld a, [wSwordX]
    ld b, a
    ldh a, [hCX]
    sub b
    call Abs
    cp 9
    ret nc
    ld a, [wSwordY]
    ld b, a
    ldh a, [hCY]
    sub b
    call Abs
    cp 9
    ret nc
    ; colpito
    ld a, 1
    ldh [hCHit], a
    ld a, [wSwordDmg]
    ld b, a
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
    ld a, SFX_POOF
    rst PlaySfx
    ld a, MS_POOF
    ldh [hCState], a
    ld a, POOF_TIME
    ldh [hCTimer], a
    ret
.knock
    ; Spinta: il mostro va (veloce) verso la tile piu' lontana dal giocatore
    ; lungo la direzione del colpo, fra quella di partenza e quella di arrivo.
    ; Se e' fermo su una tile, prova a spostarlo di una tile.
    ld a, STUN_TIME
    ldh [hCStun], a
    ld a, 2
    ldh [hCSpd], a
    ldh a, [hCType]
    cp MT_BAT
    jp z, BatKnock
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
    ldh a, [hFacing]
    ld hl, FacingToDir
    rst AddAToHL
    ld a, [hl]
    jp TryDirAny
.moving
    ldh a, [hFacing]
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
    ld a, 1
    ldh [hCSpd], a
    xor a
    ldh [hCHit], a
    ldh [hCAux], a
    ldh [hCTimer], a
    call PickType
    ldh [hCType], a
    add SFX_CRY_DEVIL           ; il verso del mostro (MT_* nello stesso ordine)
    rst PlaySfx
    ldh a, [hCType]
    ld b, a
    ld a, [wMonHP]
    ld c, a
    ld a, b
    cp MT_BAT                   ; i pipistrelli hanno meta' salute
    jr nz, .hp
    srl c
    jr nz, .hp
    inc c
.hp
    ld a, c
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
    ldh a, [hCType]              ; melma piccola: due tile piu' avanti
    cp MT_SLIME
    jr nz, .notSmall
    ldh a, [hCAux]
    and a
    jr z, .notSmall
    inc b
    inc b
.notSmall
    pop hl
.tile
    ldh a, [hCY]
    add 16
    ld [hl+], a
    ldh a, [hCX]
    add 8 + 4
    ld [hl+], a
    ld a, b
    ld [hl+], a
    ldh a, [hCType]
    cp MT_BAT
    ld a, 0                     ; i pipistrelli volano sopra
    jr z, .attr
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
