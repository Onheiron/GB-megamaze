; =============================================================================
; text.asm - i testi del gioco, nel banco 3
; =============================================================================
; Si leggono solo con PrintStr, che mappa il banco 3 mentre copia. Le tabelle
; di puntatori (nomi di stagioni, biomi, oggetti) restano accanto al codice
; che le usa, perche' il codice le legge direttamente.

SECTION "Text", ROMX, BANK[3]

; main.asm
strStart:      db "PRESS START", 0
strContinue:   db "CONTINUE", 0
strNewGame:    db "NEW RUN", 0
strLv:         db "LV", 0
strCastle:     db "CASTLE ", 0
strOpen:       db " OPEN", 0
strLocked:     db " LOCKED", 0
strMapT:       db "MAP", 0
strWorld:      db "WORLD", 0
strHintL:      db "SEL:WORLD   B:BACK", 0
strHintW:      db "START:GO    B:BACK", 0
strAZoom:      db "A:ZOOM", 0
strWin:        db "YOU WIN!", 0
; ui.asm: menu di pausa
strHero:       db "HERO", 0
strSaveExit:   db "SAVE+EXIT", 0
strEndRunM:    db "END RUN", 0
strYes:        db "YES", 0
strNo:         db "NO", 0
strSaveQ1:     db "SAVE AND GO BACK", 0
strSaveQ2:     db "TO THE TITLE?", 0
strEndQ:       db "END THIS RUN?", 0
strBuilding:   db "BUILDING WORLD", 0

; creatures.asm: stati alterati
strFxHaste:    db "HASTE!", 0
strFxWeak:     db "FEEBLE!", 0
strFxPoison:   db "POISONED!", 0
strFxBlind:    db "BLINDED!", 0
strFxMute:     db "MUTED!", 0
strFxNausea:   db "NAUSEA!", 0
strFxConfuse:  db "CONFUSED!", 0
strFxSlow:     db "SLUGGISH!", 0

; items.asm
strGotLantern: db "GOT LANTERN", 0
strGotPick:    db "GOT PICK", 0
strGotPotion:  db "+1 ", 0
strPray:       db "A HEART B ATK", 0
strPoor:       db "NOT ENOUGH SOULS", 0
strBlessMax:   db "ALREADY AT MAX", 0
strHeartUp:    db "HEART UP", 0
strAttackUp:   db "ATTACK UP", 0
strBackpack:   db "BACKPACK", 0
strLantern:    db "LANTERN", 0
strPick:       db "PICK", 0
strNone:       db "-------", 0
strPotions:    db "POTIONS", 0
strDay:        db "DAY ", 0
strSpring:     db "SPRING", 0
strSummer:     db "SUMMER", 0
strAutumn:     db "AUTUMN", 0
strWinter:     db "WINTER", 0
strBpHint:     db "A:DRINK L/R:WEAPON", 0
strSouls:      db "SOULS", 0
; weapons.asm
strSword:      db "SWORD", 0
strDagger:     db "DAGGER", 0
strLongsword:  db "LONGSWORD", 0
strMace:       db "MACE", 0
strAxe:        db "AXE", 0
strHammer:     db "HAMMER", 0
strBow:        db "BOW", 0
strLongbow:    db "LONGBOW", 0
strCrossbow:   db "CROSSBOW", 0
; magic.asm
strFireball:   db "FIREBALL", 0
strIceShard:   db "ICE SHARD", 0
strShadowWalk: db "SHADOW WALK", 0
strZap:        db "ZAP", 0
strLightBall:  db "LIGHT BALL", 0
strWolf:       db "WOLF GUARDIAN", 0
strLeech:      db "LEECH THORNS", 0
strLearned:    db "LEARNED ", 0
strNotHere:    db "NOT HERE", 0

; stats.asm
strStLv:       db "LV ", 0
strStXP:       db " XP ", 0
strStPts:      db "POINTS ", 0
strStPlus:     db "A:+1", 0
strBack:       db "B:BACK", 0
strStHP:       db "HEARTS", 0
strStAtk:      db "ATTACK", 0
strStDef:      db "DEFENSE", 0
strStRng:      db "REACH", 0
strStVis:      db "VISION", 0
strStSpd:      db "SPEED", 0
strStSta:      db "STAMINA", 0
strStPrc:      db "PIERCE", 0
strStLck:      db "LUCK", 0
strStMas:      db "MASS", 0
strStAsp:      db "ATK SPEED", 0
strStPer:      db "PERCEPTION", 0
strStReg:      db "REGEN", 0
strRace:       db "CHOOSE YOUR RACE", 0
strHuman:      db "HUMAN", 0
strElf:        db "ELF", 0
strDwarf:      db "DWARF", 0
strOrc:        db "ORC", 0
strRouting:    db "ROUTING...", 0
strArrived:    db "ARRIVED", 0

; boss.asm
strBossDown:   db "BOSS DEFEATED", 0
strMiniDown:   db "GUARDIAN BEATEN", 0

; tele.asm
strB0:         db "FOREST", 0
strB1:         db "PINES", 0
strB2:         db "DESERT", 0
strB3:         db "SWAMP", 0
strB4:         db "SNOW", 0
strB5:         db "ROCKS", 0
strB6:         db "SHROOMS", 0
strB7:         db "VOLCANO", 0
strB8:         db "CRYSTALS", 0
strB9:         db "RUINS", 0
strTeleport:   db "TELEPORT", 0
strAGo:        db "A:GO", 0
strSelAll:     db "SEL:ALL", 0
strSelZoom:    db "SEL:ZOOM", 0
strTeleDone:   db "TELEPORTED", 0

; terrain.asm
strFlippers:   db "FLIPPERS", 0
strStilts:     db "IRON STILTS", 0
strCrampons:   db "CRAMPONS", 0
strBalloon:    db "BALLOON", 0
strGoggles:    db "GOGGLES", 0
strBoots:      db "RUBBER BOOTS", 0
strEffigy:     db "HOLY EFFIGY", 0
strMachete:    db "MACHETE", 0
strMask:       db "GAS MASK", 0
strNeed:       db "NEED ", 0
strGot:        db "GOT ", 0
strDragged:    db "DRAGGED BACK", 0
