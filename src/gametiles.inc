; Generato da tools/gen_gametiles.py (da gfx/*.png): non modificare a mano
DEF T_PEN          EQU 10
DEF T_CHEST        EQU 11
DEF T_CHEST_OPEN   EQU 12
DEF T_BOULDER      EQU 13
DEF T_BRIDGE_H     EQU 14
DEF T_BRIDGE_V     EQU 15
DEF T_WATER        EQU 16
DEF T_LAVA         EQU 32
DEF T_BIGTREE      EQU 48
DEF T_BIGSHROOM    EQU 52
DEF T_ICON_PICK    EQU 56
DEF T_ICON_POTION  EQU 57
DEF T_ICON_NONE    EQU 58
DEF T_SHRINE       EQU 59
DEF T_SHRINE_USED  EQU 60
DEF T_LAMP         EQU 61
DEF T_FIRE         EQU 63
DEF T_TELE         EQU 65
DEF T_TELE_ON      EQU 66
DEF T_TICE         EQU 67
DEF T_TCHASM       EQU 68
DEF T_TSAND        EQU 69
DEF T_THAZE        EQU 70
DEF T_TBOLT        EQU 71
DEF T_TSHADOW      EQU 72
DEF T_TTHORN       EQU 73
DEF T_TSWAMP       EQU 74
DEF T_THAZEB       EQU 75

DEF T_GAME_B         EQU 56
SECTION "Game tiles", ROMX, BANK[3]
GameTilesGfx:
    ; PEN
    dw `33333333
    dw `30333033
    dw `33333333
    dw `33303330
    dw `33333333
    dw `30333033
    dw `33333333
    dw `33303330
    ; CHEST
    dw `00000000
    dw `03333330
    dw `32222223
    dw `33333333
    dw `32211223
    dw `32213223
    dw `32222223
    dw `33333330
    ; CHEST_OPEN
    dw `03333330
    dw `31111113
    dw `33333333
    dw `32000023
    dw `32000023
    dw `32222223
    dw `32222223
    dw `33333330
    ; BOULDER
    dw `00333300
    dw `03211230
    dw `32112223
    dw `32122223
    dw `32222223
    dw `32222233
    dw `03222330
    dw `00333300
    ; BRIDGE_H
    dw `33333333
    dw `02020202
    dw `02020202
    dw `02020202
    dw `02020202
    dw `02020202
    dw `02020202
    dw `33333333
    ; BRIDGE_V
    dw `30000003
    dw `32222223
    dw `30000003
    dw `30000003
    dw `32222223
    dw `30000003
    dw `30000003
    dw `32222223
.end
WaterBase:
    ; acqua
    dw `22222222
    dw `22222222
    dw `21112222
    dw `22222222
    dw `22222222
    dw `22221112
    dw `22222222
    dw `22222222
LavaBase:
    ; lava
    dw `33333333
    dw `33333333
    dw `33133333
    dw `33333113
    dw `31333333
    dw `33333133
    dw `33333333
    dw `33333333
GameTilesB:
    ; ICON_PICK
    dw `33333333
    dw `31111133
    dw `33331133
    dw `33313133
    dw `33133133
    dw `31333133
    dw `13333333
    dw `33333333
    ; ICON_POTION
    dw `33311333
    dw `33322333
    dw `33311333
    dw `33111133
    dw `31122113
    dw `31222213
    dw `33111133
    dw `33333333
    ; ICON_NONE
    dw `33333333
    dw `33333333
    dw `33333333
    dw `33333333
    dw `33333333
    dw `33333333
    dw `33333333
    dw `33333333
    ; SHRINE
    dw `00333300
    dw `03222230
    dw `32211223
    dw `32122123
    dw `32211223
    dw `32222223
    dw `33222233
    dw `03333330
    ; SHRINE_USED
    dw `00333300
    dw `03222230
    dw `32233223
    dw `32322323
    dw `32233223
    dw `32222223
    dw `33222233
    dw `03333330
    ; LAMP_0
    dw `00333300
    dw `03111130
    dw `03121130
    dw `03111130
    dw `00333300
    dw `00032000
    dw `00032000
    dw `00333300
    ; LAMP_1
    dw `00333300
    dw `03111130
    dw `03112130
    dw `03111130
    dw `00333300
    dw `00032000
    dw `00032000
    dw `00333300
    ; FIRE_0
    dw `00010000
    dw `00121000
    dw `01212100
    dw `01222110
    dw `12212210
    dw `33121233
    dw `03333330
    dw `30300303
    ; FIRE_1
    dw `00001000
    dw `00012100
    dw `00121210
    dw `01122210
    dw `01221221
    dw `33212133
    dw `03333330
    dw `30300303
    ; TELE
    dw `00033000
    dw `00322300
    dw `03211230
    dw `03212130
    dw `03231230
    dw `03211230
    dw `32222223
    dw `33333333
    ; TELE_ON
    dw `00033000
    dw `00311300
    dw `03111130
    dw `03121130
    dw `03111130
    dw `03111130
    dw `32222223
    dw `33333333
    ; TICE
    dw `11111111
    dw `11101111
    dw `11011101
    dw `10111011
    dw `11110111
    dw `11101111
    dw `11011110
    dw `11111101
    ; TCHASM
    dw `33333333
    dw `33323333
    dw `32333332
    dw `33333333
    dw `33333233
    dw `23333333
    dw `33323333
    dw `33333323
    ; TSAND
    dw `00000000
    dw `02000020
    dw `00000000
    dw `00020000
    dw `00000000
    dw `20000200
    dw `00000000
    dw `00002000
    ; THAZE
    dw `12121012
    dw `21012121
    dw `12121210
    dw `01212121
    dw `12101212
    dw `21212101
    dw `10121212
    dw `21210121
    ; TBOLT
    dw `22221222
    dw `22212222
    dw `22122222
    dw `21111122
    dw `22222122
    dw `22221222
    dw `22212222
    dw `22122222
    ; TSHADOW
    dw `33333333
    dw `32333233
    dw `32333233
    dw `22332233
    dw `23323323
    dw `33333333
    dw `33233323
    dw `33233323
    ; TTHORN
    dw `30030030
    dw `03303303
    dw `00300300
    dw `33033033
    dw `03003000
    dw `30330330
    dw `00300003
    dw `03033030
    ; TSWAMP
    dw `22222222
    dw `22122222
    dw `21312222
    dw `22122212
    dw `22222131
    dw `22222212
    dw `22122222
    dw `22222222
    ; THAZEB
    dw `12121012
    dw `21012121
    dw `12101212
    dw `21212101
    dw `10121212
    dw `21210121
    dw `12121210
    dw `01212121
.end
