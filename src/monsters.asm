; =============================================================================
; monsters.asm - diavoletti e colpi di spada
; =============================================================================
;
; Fino a MON_N diavoletti per schermata (uno in piu' nelle stanze di castello).
; Si muovono di tile in tile come l'omino, a un quarto della sua velocita': a ogni
; incrocio scelgono spesso la direzione verso il giocatore, altrimenti una a
; caso (evitando di tornare indietro).
; Ogni slot e' una struttura di MON_SIZE byte: per lavorarci la si copia in
; wCur*, si aggiorna con indirizzi fissi e la si ricopia nello slot.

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
wCur:                           ; mostro corrente (copia dello slot)
wCState:    ds 1
wCX:        ds 1                ; posizione in pixel (come wPX)
wCY:        ds 1
wCTX:       ds 1                ; destinazione
wCTY:       ds 1
wCPX:       ds 1                ; ultima tile allineata
wCPY:       ds 1
wCSpd:      ds 1
wCHP:       ds 1
wCStun:     ds 1
wCTimer:    ds 1
wCDir:      ds 1
wCHit:      ds 1                ; gia' colpito dal fendente corrente
wCType:     ds 1                ; MT_*
wCAux:      ds 1                ; melma: 1 = piccola; scheletro: attesa del lancio
wCPad:      ds MON_SIZE - 15
wMonSlot:   ds 1
wMonMax:    ds 1
wMdx:       ds 1
wMdy:       ds 1
wMsx:       ds 1
wMsy:       ds 1
wMtmp:      ds 1
; giocatore
wHearts::   ds 1                ; salute in mezzi cuori
wMonHP:     ds 1                ; salute dei mostri (mezzi cuori)
wMaxHP::    ds 1                ; cuori massimi del giocatore (mezzi cuori)
wSwordDmg:: ds 1                ; danno della spada (mezzi cuori)
wMonDmg:    ds 1                ; mezzi cuori tolti a ogni contatto
wInvuln::   ds 1
wDead::     ds 1
wSword::    ds 1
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
    ld hl, wMon + (wCTimer - wCur)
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
    ld a, [wSword]
    and a
    ret nz
    ld a, SWORD_TIME
    ld [wSword], a
    ld a, SFX_SWORD
    call PlaySfx
    xor a
    ld [wBossHit], a
    ld hl, wMon + (wCHit - wCur)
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
    ld a, [wSword]
    and a
    jr nz, .on
    ld [wShadowOAM + 4], a
    ret
.on
    dec a
    ld [wSword], a
    ld a, [wFacing]
    add a
    add a                   ; 4 byte per orientamento
    ld hl, SwordTable
    call AddAToHL
    ld a, [wPX]
    add [hl]
    ld [wSwordX], a
    inc hl
    ld a, [wPY]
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

; per wFacing (giu', su, destra, sinistra): dx, dy, tile, attributi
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
    ld [wInvuln], a
    ld a, [wHearts]
    sub b
    jr z, .dead
    jr c, .dead
    ld [wHearts], a
    ld a, SFX_HURT
    call PlaySfx
    jp DrawHUD
.dead
    ld a, SFX_DEATH
    call PlaySfx
    xor a
    ld [wHearts], a
    inc a
    ld [wDead], a
    jp DrawHUD

; Mostri in base al livello della stanza (wLevel, 1..100):
;   numero     = 1 + (L >= 30) + (L >= 65) + 1 nelle stanze di castello
;   resistenza = 1 + L/20 colpi           (1..6)
;   forza      = 1 + L/34 mezzi cuori     (1..3)
SetupMonsters:
    call CurCellMask
    ld c, a
    inc c
    ld a, [wLevel]
    cp 30
    jr c, .n
    inc c
    cp 65
    jr c, .n
    inc c
.n
    ld a, [wLevel]
    ld b, 20
    call DivB
    inc a
    add a                   ; in mezzi cuori: 1 + L/20 colpi della spada base
    ld [wMonHP], a
    ld a, [wLevel]
    ld b, 34
    call DivB
    inc a
    ld [wMonDmg], a
    ; di notte uno in piu'
    ld a, [wPhase]
    cp PH_NIGHT
    jr nz, .day
    ld a, c
    cp MON_N
    jr nc, .day
    inc c
.day
    ld a, [wBossT]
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
    ld de, wCur
    ld bc, MON_SIZE
    call Memcpy
    call UpdateMonster
    pop de
    ld hl, wCur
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
    ld a, [wCState]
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
    ld hl, wCTimer
    dec [hl]
    ret nz
    jp MonSpawn
.poof
    ld hl, wCTimer
    dec [hl]
    ret nz
    xor a
    ld [wCState], a
    ld a, RESPAWN_TIME
    ld [wCTimer], a
    ret
.alive
    ld a, [wCStun]
    and a
    jr z, .notStunned
    dec a
    ld [wCStun], a
.notStunned
    ld a, [wCAux]               ; attesa del lancio (scheletro)
    and a
    jr z, .noAux
    ld b, a
    ld a, [wCType]
    cp MT_SKEL
    jr nz, .noAux
    dec b
    ld a, b
    ld [wCAux], a
.noAux
    ld a, [wCTimer]             ; fermo (scheletro che lancia)
    and a
    jr z, .free
    dec a
    ld [wCTimer], a
    jr .checks
.free
    ld a, [wCType]
    cp MT_BAT
    jr nz, .walker
    call MonMove
    call AtTarget
    jr nz, .checks
    ld a, 1
    ld [wCSpd], a
    call BatTarget
    jr .checks
.walker
    cp MT_SLIME
    jr nz, .move
    ld a, [wCSpd]
    dec a
    jr nz, .move                ; spinta: veloce
    ld a, [wFrame]
    and 2
    jr nz, .arrived            ; meta' dei passi di un diavoletto
.move
    call MonMove
.arrived
    ; arrivato alla destinazione?
    ld a, [wCX]
    ld b, a
    ld a, [wCTX]
    cp b
    jr nz, .checks
    ld a, [wCY]
    ld b, a
    ld a, [wCTY]
    cp b
    jr nz, .checks
    ld a, [wCX]
    ld [wCPX], a
    ld a, [wCY]
    ld [wCPY], a
    ld a, 1
    ld [wCSpd], a
    ld a, [wCStun]
    and a
    jr nz, .checks
    ld a, [wCType]
    cp MT_SKEL
    call z, SkelThrow           ; nc: ha lanciato (resta fermo)
    call c, MonChooseDir
.checks
    call MonSwordCheck
    ld a, [wCState]
    cp MS_ALIVE
    ret nz
    ; contatto con il giocatore
    ld a, [wInvuln]
    and a
    ret nz
    ld a, [wCX]
    ld b, a
    ld a, [wPX]
    sub b
    call Abs
    cp 6
    ret nc
    ld a, [wCY]
    ld b, a
    ld a, [wPY]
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

; Avvicina (wCX, wCY) a (wCTX, wCTY) di wCSpd pixel
MonMove:
    ld a, [wCSpd]
    ld c, a
    ; a velocita' normale si muovono un frame si' e uno no (1/4 dell'omino)
    dec a
    jr nz, .go
    ld a, [wFrame]
    and 1
    ret nz
.go
    ld a, [wCTX]
    ld b, a
    ld a, [wCX]
    call Approach
    ld [wCX], a
    ld a, [wCTY]
    ld b, a
    ld a, [wCY]
    call Approach
    ld [wCY], a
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
; da un mostro (fuori schermo, muro, cancello). Imposta wNTX/wNTY.
MonCanGo:
    push bc
    push de
    push hl
    ld hl, DirTable
    add a
    call AddAToHL
    ld a, [wCX]
    srl a
    srl a
    srl a
    add [hl]
    ld [wNTX], a
    cp MAZE_TW
    jr nc, .blocked
    inc hl
    ld a, [wCY]
    srl a
    srl a
    srl a
    add [hl]
    ld [wNTY], a
    cp MAZE_TH
    jr nc, .blocked
    call TileAtNT
    call TileClass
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
    ld a, [wCDir]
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
    ld [wCDir], a
    ld a, [wNTX]
    add a
    add a
    add a
    ld [wCTX], a
    ld a, [wNTY]
    add a
    add a
    add a
    ld [wCTY], a
    and a                   ; nc
    ret

MonChooseDir:
    call Rand
    cp 160                  ; ~60%: insegue
    jr nc, .random
    ; distanze assolute e versi (le differenze possono superare 127)
    ld a, [wCX]
    ld b, a
    ld a, [wPX]
    call DiffAbs
    ld [wMdx], a
    sbc a                   ; $FF se il giocatore sta a sinistra
    ld [wMsx], a
    ld a, [wCY]
    ld b, a
    ld a, [wPY]
    call DiffAbs
    ld [wMdy], a
    sbc a
    ld [wMsy], a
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
    call Rand
    and 3
    ld [wMtmp], a
    ld c, 4
.rl
    ld a, [wMtmp]
    call TryDir
    ret nc
    ld a, [wMtmp]
    inc a
    and 3
    ld [wMtmp], a
    dec c
    jr nz, .rl
    ld a, [wCDir]           ; vicolo cieco: torna indietro
    xor 2
    jp TryDirAny
.tryH
    ld a, [wMdx]
    and a
    scf
    ret z
    ld a, [wMsx]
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
    ld a, [wMsy]
    and a
    ld a, 2                 ; S
    jp z, TryDir
    ld a, 0                 ; N
    jp TryDir

; Colpito dalla spada?
MonSwordCheck:
    ld a, [wSword]
    and a
    ret z
    ld a, [wCHit]
    and a
    ret nz
    ld a, [wSwordX]
    ld b, a
    ld a, [wCX]
    sub b
    call Abs
    cp 9
    ret nc
    ld a, [wSwordY]
    ld b, a
    ld a, [wCY]
    sub b
    call Abs
    cp 9
    ret nc
    ; colpito
    ld a, 1
    ld [wCHit], a
    ld a, [wSwordDmg]
    ld b, a
    ld hl, wCHP
    ld a, [hl]
    sub b
    jr z, .slain
    jr c, .slain
    ld [hl], a
    ld a, SFX_HIT
    call PlaySfx
    jr .knock
.slain
    ld a, [wCType]
    cp MT_SLIME
    jr nz, .poof
    ld a, [wCAux]
    and a
    jr nz, .poof
    ld a, SFX_HIT
    call PlaySfx
    jp SlimeSplit
.poof
    ld a, SFX_POOF
    call PlaySfx
    ld a, MS_POOF
    ld [wCState], a
    ld a, POOF_TIME
    ld [wCTimer], a
    ret
.knock
    ; Spinta: il mostro va (veloce) verso la tile piu' lontana dal giocatore
    ; lungo la direzione del colpo, fra quella di partenza e quella di arrivo.
    ; Se e' fermo su una tile, prova a spostarlo di una tile.
    ld a, STUN_TIME
    ld [wCStun], a
    ld a, 2
    ld [wCSpd], a
    ld a, [wCType]
    cp MT_BAT
    jp z, BatKnock
    ld a, [wCX]
    ld b, a
    ld a, [wCTX]
    cp b
    jr nz, .moving
    ld a, [wCY]
    ld b, a
    ld a, [wCTY]
    cp b
    jr nz, .moving
    ld a, [wFacing]
    ld hl, FacingToDir
    call AddAToHL
    ld a, [hl]
    jp TryDirAny
.moving
    ld a, [wFacing]
    and a
    jr z, .down
    dec a
    jr z, .up
    dec a
    jr z, .right
    ; sinistra: tiene la destinazione solo se sta piu' a sinistra
    ld a, [wCPX]
    ld b, a
    ld a, [wCTX]
    cp b
    ret c
    jr .usePrev
.right
    ld a, [wCTX]
    ld b, a
    ld a, [wCPX]
    cp b
    ret c
    jr .usePrev
.up
    ld a, [wCPY]
    ld b, a
    ld a, [wCTY]
    cp b
    ret c
    jr .usePrev
.down
    ld a, [wCTY]
    ld b, a
    ld a, [wCPY]
    cp b
    ret c
.usePrev
    ld a, [wCPX]
    ld [wCTX], a
    ld a, [wCPY]
    ld [wCTY], a
    ld a, [wCDir]
    xor 2
    ld [wCDir], a
    ret

FacingToDir:                ; giu', su, destra, sinistra -> S, N, E, W
    db 2, 0, 1, 3

; Compare in una cella a caso lontana dal giocatore
MonSpawn:
    ld c, 8                 ; tentativi
.try
    ld b, L2_W
    call RandMod
    swap a                  ; *16
    add 8                   ; centro cella: (2x+1)*8
    ld [wCX], a
    ld b, L2_H
    call RandMod
    swap a
    add 8
    ld [wCY], a
    ld a, [wCX]
    ld b, a
    ld a, [wPX]
    sub b
    call Abs
    cp 48
    jr nc, .ok
    ld a, [wCY]
    ld b, a
    ld a, [wPY]
    sub b
    call Abs
    cp 48
    jr nc, .ok
    dec c
    jr nz, .try
    ld a, SPAWN_DELAY       ; riprova piu' tardi
    ld [wCTimer], a
    ret
.ok
    ld a, [wCX]
    ld [wCTX], a
    ld [wCPX], a
    ld a, [wCY]
    ld [wCTY], a
    ld [wCPY], a
    ld a, MS_ALIVE
    ld [wCState], a
    ld a, 1
    ld [wCSpd], a
    xor a
    ld [wCHit], a
    ld [wCAux], a
    ld [wCTimer], a
    call PickType
    ld [wCType], a
    add SFX_CRY_DEVIL           ; il verso del mostro (MT_* nello stesso ordine)
    call PlaySfx
    ld a, [wCType]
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
    ld [wCHP], a
    ld a, 12                ; appena comparso resta fermo un attimo
    ld [wCStun], a
    call Rand
    and 3
    ld [wCDir], a
    ret

; Sprite del mostro corrente (slot wMonSlot)
DrawMonster:
    ld a, [wMonSlot]
    add MON_OAM
    add a
    add a
    ld hl, wShadowOAM
    call AddAToHL
    ld a, [wCState]
    and a
    jr nz, .visible
    ld [hl], a
    ret
.visible
    cp MS_POOF
    ld b, T_POOF
    jr z, .tile
    ; lampeggia mentre e' stordito
    ld a, [wCStun]
    and a
    jr z, .anim
    ld a, [wFrame]
    and 2
    jr z, .anim
    xor a
    ld [hl], a
    ret
.anim
    push hl
    ld a, [wCType]
    add a
    ld hl, MonTileTab
    call AddAToHL
    ld a, [wFrame]
    and [hl]                    ; bit del fotogramma
    jr z, .f0
    ld a, 1
.f0
    inc hl
    add [hl]
    ld b, a
    ld a, [wCType]              ; melma piccola: due tile piu' avanti
    cp MT_SLIME
    jr nz, .notSmall
    ld a, [wCAux]
    and a
    jr z, .notSmall
    inc b
    inc b
.notSmall
    pop hl
.tile
    ld a, [wCY]
    add 16
    ld [hl+], a
    ld a, [wCX]
    add 8 + 4
    ld [hl+], a
    ld a, b
    ld [hl+], a
    ld a, [wCType]
    cp MT_BAT
    ld a, 0                     ; i pipistrelli volano sopra
    jr z, .attr
    push bc
    ld a, [wCX]
    ld b, a
    ld a, [wCY]
    ld c, a
    push hl
    call SpritePri              ; dietro alle chiome degli alberi
    pop hl
    pop bc
.attr
    ld [hl], a
    ret

; per tipo: bit di wFrame che alterna i fotogrammi, prima tile
MonTileTab:
    db 8, T_DEVIL
    db 4, T_BAT
    db 16, T_SLIME
    db 8, T_SKEL
