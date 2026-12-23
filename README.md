# MEGAMAZE

Gioco per Game Boy (DMG, il primo modello) scritto in assembly SM83 con [RGBDS](https://rgbds.gbdev.io).
Muovi un omino con la croce direzionale dentro un labirinto di 100×100 schermate generato con l'algoritmo di Eller, fra diavoletti e 9 castelli protetti da nove terreni ostili, ognuno con il suo boss.

## Compilare

```bash
make                      # rgbasm/rgblink/rgbfix nel PATH
make RGBDS=/percorso/rgbds/   # oppure indicando la cartella di RGBDS
```

Il risultato è `megamaze.gb`: 64 KB di ROM (4 banchi da 16 KB) con un header **MBC1+RAM+BATTERY** (8 KB di RAM con batteria per il salvataggio). Il codice sta nel banco fisso e nel banco 1, che resta sempre mappato a `$4000`; la musica sta nel banco 2, e l'interruzione del timer lo mappa per leggerla, poi rimette il banco attivo (`hCurBank`). Nel banco 2 sta anche il codice delle macchie delle stanze (laghi, lava, radure, ponti, alberi giganti), chiamato da ROM0 con `Far2`. Il banco 3 contiene tutta la grafica e i testi (vedi «Banchi, RAM e velocità»). Si apre con qualsiasi emulatore (SameBoy, BGB, mGBA…), su una flash cart, o si scrive su una cartuccia MBC1 standard con RAM e batteria.

### Grafica: i PNG di `gfx/`

Tutta la grafica disegnata a mano sta in PNG nella cartella `gfx/`, da modificare con qualsiasi editor (Aseprite, GIMP, Piskel…). `make` li riconverte in `src/*.inc` quando cambiano, con gli script di `tools/` (serve Python 3 con Pillow: `pip install pillow`); i `.inc` generati sono comunque nel repository, quindi senza modifiche ai PNG basta RGBDS.

Ogni sprite o tile ha il suo PNG. Le animazioni stanno in un solo file, con i fotogrammi affiancati da sinistra a destra senza bordi: un file di 2 fotogrammi 8×8 è largo 16 e alto 8. Le dimensioni sono fisse: un file della misura sbagliata ferma la compilazione dicendo quella giusta. Non si possono aggiungere file o fotogrammi, perché gli indici delle tile sono nel codice; i nomi dei file sono elencati negli script di `tools/`. Si usano solo quattro colori:

| colore | sfondo (tile BG) | sprite |
|---|---|---|
| bianco `FFFFFF` | bianco | bianco |
| grigio chiaro `AAAAAA` | pavimento (colore 0) | — (errore) |
| grigio scuro `555555` | grigio scuro | grigio scuro |
| nero `000000` | nero | nero |
| trasparente (o magenta `FF00FF`) | — (errore) | trasparente |

Ogni pixel prende il colore più vicino, quindi una leggera sfumatura dell'editor non fa danni; un colore vietato ferma la compilazione indicando file e pixel.

| cartella | misura, tipo | file |
|---|---|---|
| `sprites/` | 8×8, sprite | `stella`, `marcatore`, `chiave`, `nuvoletta`, `freccia_orizzontale`, `freccia_verticale` (dell'arco), `castello`, `castello_conquistato`, `cursore`; con 2 fotogrammi: `cuore_boss` (pieno, vuoto: la barra del boss, con il cuore nelle righe 2..7), `anima` (la fiamma si muove), `diavoletto`, `omino_fronte`, `omino_spalle`, `omino_lato` (fermo, passo; l'omino di lato guarda a destra, a sinistra si specchia; alti 10 pixel, vedi «Personaggi alti 10 pixel») |
| `razze/<razza>/` | 8×8 o 8×10, sprite | l'omino di ogni razza (`umano`, `elfo`, `nano`, `orco`): `omino_fronte`, `omino_spalle`, `omino_lato`, come in `sprites/`. Se la cartella di una razza manca si usa l'omino di `sprites/` |
| `armi/` | 8×8, sprite | per ogni arma `<arma>_orizzontale` (verso destra) e `<arma>_verticale` (verso l'alto): `spada`, `pugnale`, `spada_lunga`, `mazza`, `ascia`, `martello`, `arco`, `arco_lungo`, `balestra`. Si vede quella impugnata |
| `magia/` | 8×8, sprite | `palla_di_fuoco` (3 misure: cresce volando), `scheggia_orizzontale`, `scheggia_verticale`, `rovi`, `tomo`; con 2 fotogrammi: `sfera_di_luce`, `scintilla` (del fulmine), `lupo` |
| `magia/icone/` | 8×8, sprite | icona di ogni incantesimo nello zaino: `palla_di_fuoco`, `scheggia_di_ghiaccio`, `passo_d_ombra`, `fulmine`, `sfera_di_luce`, `lupo`, `rovi_sanguisuga` |
| `nemici/` | 8×8 o 8×10, sprite | 2 fotogrammi: `pipistrello`, `melma`, `melmina`, `scheletro` (8×10); 1: `osso`, `scudo` (del cavaliere) |
| `nemici/` (nuovi) | 8×8, sprite | 2 fotogrammi: `chiocciola`, `palla_chiodata`, `scorpione`, `ragno`, `mago`, `strega`, `vampiro` (in volo), `vampiro_uomo`; 1: `chiocciola_chiusa`, `acido`, `maledizione` (incantesimi), `pozione_nemica`. Vanno nelle tile sprite 128.. (fino a 32), che in gioco sono libere: le stesse tile di sfondo servono solo ai segnalini delle mappe, e `LoadGameTiles` le ricarica tornando al gioco. Per ora sono segnaposto da ridisegnare |
| `guardiani/` | 16×16, sprite, 2 fotogrammi | `diavolo`, `pipistrello`, `melma`, `scheletro` |
| `boss/` | 16×16, sprite, 4 fotogrammi | `kraken` (acqua), `demone` (lava), `golem` (ghiaccio), `arpia` (voragine), `verme` (sabbia), `cavaliere` (fulmini), `ombra`, `albero` (rovi), `rospo` (palude); ognuno con `<boss>_proiettile`, 8×8 |
| `oggetti/` | 8×8, sprite | `pinne`, `trampoli`, `ramponi`, `palloncino`, `occhiali`, `stivali`, `effige`, `machete`, `maschera` |
| `tiles/` | 8×8, sfondo | `penombra`, `forziere`, `forziere_aperto`, `masso`, `ponte_orizzontale`, `ponte_verticale`, `acqua`, `lava`, `icona_piccone`, `icona_pozione`, `icona_vuota`, `pietra_sacra`, `pietra_sacra_usata`, `teletrasporto`, `teletrasporto_attivo`; 2 fotogrammi: `lampione`, `fuoco`. Acqua e lava sono la tile "in mezzo al lago": le 16 varianti con la riva si calcolano da quella |
| `tiles/terreni/` | 8×8, sfondo | `ghiaccio`, `voragine`, `sabbia`, `fulmini`, `ombra`, `rovi`, `palude`; `tempesta` ha 2 fotogrammi |
| `biomi/piante/<pianta>/` | 8×10, sfondo, 2 fotogrammi | una cartella per pianta (`foresta`, `pineta`, `deserto`, `palude`, `neve`, `funghi`) con un file per stagione: `primavera`, `estate`, `autunno`, `inverno`. Le prime due righe sforano nella tile sopra |
| `biomi/giganti/<gigante>/` | 16×16, sfondo, 2 fotogrammi | `albero`, `fungo`, con gli stessi quattro file per stagione |
| `biomi/muri/` | 8×10, sfondo | il muro dei biomi senza piante: `rocce`, `vulcano`, `cristalli`, `rovine`; le prime due righe sforano nella tile sopra |
| `biomi/pavimenti/` | 8×8, sfondo | il pavimento dei 10 biomi (quasi tutto grigio chiaro: l'omino ci passa dietro) |
| `hud/` | 8×8, sfondo | tile base 0..9: `pavimento`, `nero`, `cuore_pieno`, `cuore_vuoto`, `mezzo_cuore`, `cancello_aperto`, e `muro_grezzo`, `acqua_grezza`, `lava_grezza`, `libera` (mai mostrate) |
| `titolo.png` | 160 × multiplo di 8, sfondo | il logo del titolo (oggi 160×96, «Mi-Me Maze» con la stellina sulla i), dalla riga 0 dello schermo. Le tile uguali si mettono una volta sola; ne stanno al massimo 186 diverse (oggi 180): `tools/gen_title.py` le mette nelle tile alte 128..255 tranne la 215 e in quelle del set testo che il titolo non mostra (mappe, nebbia, 94..111, 10..15). Uscendo dal titolo il gioco rimette biomi, font invertito e tile delle mappe |
| `font.png` | 8×8, 16 per riga | i caratteri da spazio a `Z`, in un foglio unico (lettere 5×7); il font è a 1 bit: il nero è acceso, il resto spento. Si vede nero su bianco; nell'HUD la palette lo fa bianco su nero. I posti di `" * @` hanno X, Y, Z (per il font del gioco, che arriva a `W`), `(` è il segno di spunta e `# $ % & ' ; < =` sono vuoti: lì vanno le tile della cornice |
| `hud/cornice.png` | 64×8, sfondo | gli 8 pezzi della cornice delle finestre: angolo in alto a sinistra, lato in alto, angolo in alto a destra, lato sinistro, lato destro, poi i tre in basso. Interno bianco, fuori dagli angoli grigio chiaro |

### Compatibilità con l'hardware vero

Il codice segue le regole del DMG originale, non solo quelle degli emulatori:
- la VRAM si scrive solo a LCD spento o durante il VBlank. Di notte le tile che cambiano passano da una coda svuotata nel VBlank, al massimo 30 per frame;
- l'LCD si spegne solo durante il VBlank;
- la RAM della cartuccia si abilita (`$0A` in `$0000`) solo per leggerla o scriverla, e poi si disabilita subito: un reset o lo spegnimento a metà non la corrompono;
- nella zona ROM `$0000-$7FFF` si scrive solo nei registri dell'MBC (`$0000` per la RAM, `$2000` per il banco ROM);
- la RAM dell'onda (canale 3) si scrive solo a canale spento, e prima di ogni nota il canale si spegne e si riaccende (sul DMG riavviarlo mentre suona può rovinarne la RAM);
- durante la DMA degli sprite le interruzioni sono spente, perché la CPU vede solo la HRAM;
- la DMA del VBlank si salta se il ciclo del gioco non ha finito di scrivere la OAM ombra (fotogramma sforato): si vede ancora un frame la OAM precedente, intera, invece di un corpo spostato con la testa ancora nel posto vecchio;
- all'accensione si azzerano WRAM **e HRAM**: sull'hardware vero la HRAM parte con valori casuali (gli emulatori di solito la azzerano), e una variabile non inizializzata rovinava la schermata del titolo.

## Comandi

| Tasto | Azione |
|---|---|
| Croce | muove l'omino (tenere premuto per camminare) |
| B tenuto | corsa (doppia velocità, consuma stamina) |
| A | colpo dell'arma impugnata (vedi «Armi»): la spada colpisce solo davanti, fino al primo muro, respinge e stordisce; gli archi tirano una freccia; con un incantesimo impugnato lo lancia (vedi «Magia»). Davanti a un masso, col piccone, lo rompe |
| (urtando) | un forziere lo apre; una pietra sacra fa pregare con le anime: A un cuore in più, B un punto di attacco in più (vedi «Pietre sacre») |
| START | menu di pausa, in una finestra sopra la stanza: BACKPACK, HERO, MAP, SAVE+EXIT, END RUN; sotto, livello, anime (`SOULS`), giorno e stagione. Su/giù sceglie, A conferma, B o START torna al gioco. Dalle pagine aperte dal menu B torna al menu, START al gioco |
| (zaino) | anime, oggetti dei terreni (con l'icona), strumenti, pozioni, arma o incantesimo impugnato. A beve una pozione (cuori pieni), sinistra/destra cambia arma (fra quelle trovate e gli incantesimi imparati), SELECT apre la pagina delle statistiche |
| (statistiche, HERO) | razza, livello, esperienza, punti da spendere e le 13 statistiche: su/giù sceglie, A spende un punto, SELECT torna allo zaino |
| (SAVE+EXIT) | chiede conferma (YES/NO), salva e torna al titolo: CONTINUE riprende proprio da lì, sulla tile dove si stava |
| (END RUN) | chiede conferma (parte da NO), poi la run finisce come alla morte |
| SELECT | mappa dei dintorni: le frecce la scorrono, SELECT passa alla mappa del mondo, B torna al gioco |
| (pietra del teletrasporto) | la mappa dei dintorni centrata sulla pietra scelta, con le pietre attive e, sotto, bioma e livello della sua stanza: le frecce saltano alla pietra più vicina in quella direzione (la mappa la segue), SELECT passa al mondo intero e viceversa, A ci porta, B o START torna al gioco |
| (mappa del mondo) | le frecce muovono un cursore (parte dalla stanza del giocatore), A apre la mappa dei dintorni attorno al cursore, START su una stanza già vista la sceglie come destinazione della freccia e torna al gioco (su una mai vista toglie la destinazione scelta), SELECT apre la mappa attorno al giocatore, B torna al gioco |
| (titolo) | su/giù sceglie CONTINUE (se c'è una run in corso), NEW RUN o SHOP; A o START conferma |
| (negozio) | su/giù sceglie un artefatto (sotto se ne legge l'effetto), A lo compra, B torna al titolo |
| (nuova partita) | su/giù sceglie la razza, A conferma |
| (morte) | A rinasce pagando le anime (o con la Phoenix Feather), B finisce la run |

Il gioco si salva da solo a ogni cambio di schermata e quando si apre un forziere; spegnendo senza SAVE+EXIT, CONTINUE riprende dall'ingresso dell'ultima stanza. Se c'è una run in corso, il titolo propone CONTINUE, NEW RUN e SHOP (vedi «Run, relic coin e negozio»).

Una nuova partita comincia scegliendo la razza (vedi «Personaggio»). Si parte in una stanza normale, al centro di una zona di livello 1 (nessun castello, nessun anello nel labirinto), davanti a una pietra del teletrasporto già attiva: è nella lista fin dall'inizio, ed è lì che si rinasce finché non se ne tocca un'altra. Ci sono 9 castelli sparsi nel labirinto, numerati da 1 a 9 e tutti chiusi da un terreno. Gli oggetti che servono per attraversare i terreni non stanno nei castelli ma in stanze esterne (vedi «Oggetti dei terreni»); il centro dell'ultimo castello custodisce la stella finale. Il personaggio parte debolissimo: uccidendo i mostri guadagna esperienza e sale di livello (vedi «Personaggio»). I nemici tolgono cuori al contatto secondo tipo e livello della stanza. Persi tutti i cuori, si sceglie se pagare per rinascere o finire la run (vedi «Run, relic coin e negozio»); rinascendo si riparte davanti all'ultima pietra del teletrasporto toccata (attivandola, o toccandola di nuovo, o arrivandoci col teletrasporto) o, se non se n'è toccata nessuna, nella stanza di partenza; non si perde nient'altro. Il punto in cui si rinasce è salvato.

HUD: `L` e il livello della stanza, `P` e il livello del personaggio (`+` al posto di `P` se ci sono punti da spendere), la barra della stamina, pozioni (se ce ne sono), cuori (anche mezzi, fino a 7 contenitori). La mappa dei dintorni mostra 18×11 stanze; quelle mai visitate sono nella nebbia, quelle di castello sono in bianco (dentro un castello, la scritta OPEN o LOCKED). Le stanze visitate sono un bit per stanza nella RAM della cartuccia (`$B600`). Scorrendo, la finestra si ricalcola in un buffer in RAM a LCD acceso e si copia in VRAM in tre VBlank, quattro righe alla volta. La mappa del mondo mostra tutti i castelli, pieni quelli conquistati, e la stella sull'ultimo. Il prossimo castello da conquistare (il primo non ancora battuto; alla fine la stella) è disegnato con l'altra palette degli sprite, `OBP1`, a colori invertiti: bianco dove gli altri sono neri. Con il cursore sopra un castello (le sue 5×5 stanze), in alto al posto di `A:ZOOM` si legge il suo livello, `LV` e il numero (il castello k ha livello k + 1; la partenza 1). Il codice è nel banco 2 (`WorldNext`, `WorldInfo` in `src/ui.asm`). Il resto dipende dalla **percezione** (vedi «Percezione e frecce»).

### Oggetti dei terreni

`src/castle.asm` (`PlaceItemRooms`). L'oggetto per il terreno del castello k (k = 1..9) sta in una stanza esterna attorno al castello precedente (per il primo, attorno alla partenza), scelta dal seme sul bordo del quadrato di stanze a distanza k + 2 per lato da quel centro (3 stanze per il primo oggetto, 11 per l'ultimo, quindi la ricerca si allunga andando avanti): fuori da tutti i castelli e (per i primi 64 tentativi) di livello k+1, quello del castello che apre. La stanza si raggiunge senza oggetti, perché fuori dai castelli il labirinto è un albero connesso e i terreni non chiudono strade. L'oggetto compare (sprite, su una tile di pavimento vicino al centro della stanza) solo quando è il prossimo da prendere: il primo subito, gli altri dopo aver battuto il boss del castello precedente. I boss del primo e del terzo castello danno lanterna e piccone.

### Percezione e frecce

`src/nav.asm`. La percezione (0..4) decide che cosa si vede sulle mappe:

| Percezione | si vede |
|---|---|
| 0 | castelli |
| 1 | + il prossimo oggetto dei terreni (chiave, anche sulla mappa dei dintorni) |
| 2 | + le pietre del teletrasporto, anche nella nebbia |
| 3 | + i forzieri ancora chiusi (anche quelli della fortuna) |
| 4 | + in ogni stanza una freccia lampeggiante sull'uscita del percorso più breve verso il prossimo obiettivo (l'oggetto, se ce n'è uno da prendere, altrimenti il centro del prossimo castello) |

I segnalini sono 32 tile generate a runtime (16 varianti di muri × pietra/forziere, nelle tile alte `128..159`) più due sulla nebbia (`92`, `93`). Per sapere se una stanza ha una pietra o un forziere si rifà lo stesso tiro dal seme di `PlaceChest`, e i forzieri aperti si leggono dal bit della stanza.

Con qualunque percezione, START sulla mappa del mondo sceglie una stanza già vista come destinazione: la freccia porta lì e, all'arrivo, scrive ARRIVED e torna all'obiettivo automatico (se la percezione è 4).

**Il calcolo.** Fuori dai castelli il mondo è un albero, quindi "la direzione verso il bersaglio" in ogni stanza è quella verso il genitore, con la radice nel bersaglio. Si calcola una volta per bersaglio con un giro di Eulero "mano destra" su tutto l'albero (circa 20.000 passi, ~3,7 secondi, con la scritta ROUTING...), senza pile né code: la direzione verso il genitore di ogni stanza (2 bit) si scrive in due piani da 1.250 byte nella RAM della cartuccia (`$A700`, `$BB00`), e il ritorno legge quella già scritta. Durante il giro i cancelli dei castelli sono chiusi: i castelli si trattano a parte (il percorso entra dal cancello più vicino, e dentro il castello del bersaglio si fa un altro giro dal bersaglio), quindi i percorsi non usano i castelli come scorciatoie. Il calcolo si rifà solo quando cambia il bersaglio (oggetto preso, boss battuto, percezione salita a 4, destinazione scelta, partita ripresa).

### I nove terreni

`src/terrain.asm`. Ogni castello è protetto da un terreno; l'ordine dei nove terreni è una permutazione che dipende dal seme, e l'oggetto per il terreno del castello k sta in una stanza esterna lì attorno (vedi «Oggetti dei terreni»).

| Terreno | Senza l'oggetto | Oggetto |
|---|---|---|
| ghiaccio | si scivola fino a un muro o a una tile che non è ghiaccio | ramponi da neve |
| voragine | non si passa | palloncino |
| lava | non si passa, e scotta (mezzo cuore) | trampoli di ghisa |
| acqua | non si passa (anche i laghi) | pinne |
| tempesta di sabbia | la sabbia copre anche i muri attorno (non si vede il percorso) e il vento respinge | occhiali protettivi |
| fulmini | non si passa, e fulmina | stivali di gomma |
| ombra | ci si entra, ma gli artigli trascinano all'ingresso della stanza (e feriscono) | effige sacra |
| rovi | non si passa, e pungono | machete |
| palude velenosa | non si passa, e avvelena | maschera anti-gas |

Urtando un terreno senza l'oggetto l'HUD dice quale serve (`NEED GAS MASK`). Con l'oggetto il terreno è pavimento. La tile di classe `TC_WATER + terreno` si riconosce dalla tabella delle classi, quindi lo stesso controllo vale per i laghi e la lava dei biomi.

**Dove sta.** Sul varco fra il castello e la stanza esterna, che è sempre terreno: questo da solo sbarra l'ingresso. Le aperture fra le stanze non stanno mai negli angoli (la posizione lungo il lato è un hash in `1..n-2`), quindi ogni varco ha una cella per parte lungo il bordo. Poi il terreno si allarga:
- **ghiaccio, fuori e dentro**: la cella del varco diventa il centro di un corridoio di tre celle lungo il bordo, perpendicolare all'uscita, chiuso verso l'interno e ai due capi. Scivolando lungo il corridoio ci si ferma sempre su un capo, mai davanti al varco, e senza ramponi non si può girare verso l'uscita: non si entra. Dai capi si va verso l'interno, e il resto della stanza si ricollega con una visita in ampiezza che non riapre mai né la cella del varco né i capi. Il ghiaccio resta una fila corta di proposito: in una zona di ghiaccio ramificata (una T, per esempio) si possono formare giri di punti d'arresto da cui senza ramponi non si esce più;
- **gli altri terreni, fuori**: si calcola, sul disegno vero della stanza (laghi, ponti, radure e forziere già al loro posto), quali celle servono per andare fra le altre uscite: si potano le foglie finché resta lo scheletro che le unisce, e ogni cella toccata da qualcosa che non è il labirinto (radura, lago, ponte, masso, forziere) conta come un'uscita. Il terreno si allarga dal varco in ampiezza sulle celle potate (al massimo 18) e prende anche le sacche che resterebbero staccate; dipinge le 3×3 tile attorno a ogni cella, solo sul pavimento e mai sul bordo. Non chiude mai una strada che non porti al castello: nelle stanze "cieche", che portano quasi solo al castello, può coprire buona parte della stanza;
- **gli altri terreni, dentro**: una fila di celle dritta dal varco verso l'interno, che va oltre le celle di bordo e finisce nella prima cella interna, che diventa un vicolo cieco; il resto della stanza si ricollega attraverso le uscite laterali della fila.

Le altre stanze del castello k hanno una o due chiazze dei terreni dei castelli 1..k, di cui a quel punto si ha già l'oggetto. I due varchi di un castello non stanno mai negli angoli del castello, quindi stanno sempre in due stanze diverse. Il forziere (o la pietra) di una stanza si piazza prima del terreno, in un vero vicolo cieco del labirinto: piazzato dopo, poteva finire sull'unico passaggio verso il cancello.

Le tile sono nel set di gioco (`tools/gen_gametiles.py`); acqua e lava usano quelle dei laghi, con le rive calcolate dai vicini. La tempesta ha due fotogrammi che si alternano in VRAM ogni 8 frame, nel VBlank. Le icone degli oggetti sono sprite (`tools/gen_enemies.py`).

## Architettura

### Il mondo: un solo labirinto 100×100

| Livello | Dimensione | Cosa rappresenta una cella |
|---|---|---|
| mondo | 100×100 | una schermata |
| schermata | 9×8 | un corridoio (19×17 tile, sta nei 20×18 del Game Boy) |

Sono 10.000 schermate in tutto. La schermata è 9×8 e non 10×10 perché, con muri grandi una tile, un labirinto di N celle occupa 2N+1 tile: 10×10 richiederebbe 21×21 tile, mentre lo schermo ne ha 20×18. La riga 18 contiene l'HUD.

Prima c'era un livello intermedio (10×10 regioni di 10×10 schermate, un castello per regione), ma così la strada nel mondo era in pratica il percorso dei castelli. Ora il mondo è un unico labirinto e i castelli si possono mettere dove si vuole.

### Che cosa sta in memoria

Ogni labirinto è generato da un PRNG (xorshift16) inizializzato con un **hash di (seme del mondo, tag, coordinate)**, quindi si rigenera sempre identico:

- il **mondo** (100×100) è troppo grande per la RAM di lavoro: sta nella RAM della cartuccia, in due piani di un bit per stanza (passaggio a est in `$AC00`, passaggio a sud in `$B100`, 1.250 byte ciascuno; nord e ovest si leggono dalla stanza vicina). Si genera all'inizio di ogni partita, anche continuata, in circa 1,8 secondi, mentre lo schermo dice `BUILDING WORLD`;
- `wL2`: la schermata corrente, rigenerata a ogni passaggio di schermata.

Il seme del mondo nasce dal tempo che il giocatore impiega a premere START, quindi ogni partita è diversa.

### Banchi, RAM e velocità

- **Banco 2: musica e codice raro.** `Far2` (ROM0) mappa il banco 2, chiama la routine e rimette il banco 1. Ci stanno solo routine che chiamano ROM0 e nessuna che rimetta il banco 1 (niente `PrintStr`, `MemcpyBank3`...): oggi le macchie delle stanze (`FeaturesRaw`, `FeaturesLate`).
- **Banco 3: grafica e testi.** Tile base, sprite, font, set di gioco, biomi, piante (8 set), nemici, boss e tutte le stringhe stanno nel banco 3, così i banchi 0 e 1 restano al codice. Lo mappano solo routine in ROM0 (`Bank3`/`Bank1`, `MemcpyBank3`, `CopyTilesB3`, `PrintStr`), che rimettono il banco 1 prima di tornare. `hCurBank` dice all'audio quale banco rimettere dopo aver letto la musica nel banco 2. Le tabelle di puntatori ai testi restano accanto al codice che le legge.
- Le **16 varianti con la riva** di acqua e lava non stanno in ROM: `GenLiquid` le calcola a LCD spento dalla tile base, come faceva lo script.
- Il **posto del boss** negli sprite non si copia vuoto dalla ROM: lo riempie `PrepareBoss`.
- **Pila da 256 byte** (`$DF00`-`$DFFF`): misurata in gioco (stanze, menu, boss, generazione del mondo) non supera i 60 byte.
- **Variabili calde in HRAM.** Le ~55 variabili più usate (posizione dell'omino e della stanza, boss, terreno, cuori…) e il mostro corrente (`hCur`, 20 byte in un blocco unico che si copia da e verso gli slot) stanno in HRAM: `ldh` costa un byte e un ciclo in meno di `ld`.
- **Vettori RST** per le routine più chiamate: `TileClass` ($00), `AddAToHL` ($08), `RandMod` ($10), `PrintStr` ($18), `Rand` ($20), `PlaySfx` ($28), `BufAddr` ($30). `rst` è un byte invece di tre; le routine corte stanno intere nel vettore, le altre ci saltano. Il $38 resta libero (è quello che esegue il byte $FF).
- **Terreno davanti ai castelli.** La potatura dello scheletro usa una coda (gradi e coda in `wQueue`, libera mentre si dipinge il terreno) invece di ripassare tutte le celle; il risultato non dipende dall'ordine, quindi le stanze sono identiche a prima. `Featured` calcola l'indirizzo della tile una volta sola e poi si sposta ai vicini.

### Eller in O(larghezza)

Con 100 colonne il `GenEller` delle schermate (un identificatore di insieme per colonna, unioni che rinominano tutta la riga) costerebbe O(W²) per riga. `GenWorld` usa la variante a liste: le celle di uno stesso insieme formano una lista circolare (`L[x]`, `R[x]`, due tabelle allineate a 256 byte). Gli insiemi di una riga non si incrociano mai (il labirinto è planare), quindi x e x+1 sono nello stesso insieme solo se `R[x] = x+1`. Unire due insiemi e togliere una cella dal suo sono quattro scritture. Per ogni cella:
1. si unisce a caso alla cella a destra, se è di un altro insieme (sull'ultima riga sempre);
2. se non è l'unica del suo insieme, a caso non scende: si toglie dalla lista e sotto ricomincia da sola.

I bit casuali escono 7 alla volta da ogni numero del PRNG, e i bit E/S si scrivono in sequenza nei due piani.

### Coerenza fra schermate: le aperture

Ogni schermata è chiusa da muri, tranne sui lati dove la sua stanza del labirinto del mondo è aperta: lì il bordo ha un varco. Due stanze vicine devono metterlo **nella stessa posizione**, ma vengono generate in momenti diversi e non sanno nulla l'una dell'altra.

Per questo la posizione non dipende da nessuna delle due stanze ma dal **lato condiviso**. Un lato è identificato sempre dalla stanza a ovest/nord più una direzione (E o S), e la posizione del varco è `hash(tag, x, y) mod lunghezza_lato`. Entrambe le stanze calcolano lo stesso valore in modo indipendente (`OpenBorders` in `src/maze.asm`).

Poiché ogni labirinto di Eller è *perfetto* (un albero di copertura), da ogni varco si raggiungono tutti gli altri, e l'intero mondo è connesso.

### Castelli

`src/castle.asm`. Sono 9, ognuno un quadrato di 5×5 stanze (225 stanze in tutto). Le posizioni dipendono solo dal seme. Nella tabella dei centri (`wCastleG`, 10 voci) la voce 0 è la partenza, che non è un castello: niente buco nel labirinto, niente interno e niente ingressi, quindi attorno non ci sono anelli. Si scelgono a caso:
- la partenza dovunque;
- ogni altro fra 28 e 60 passi dal precedente (per i primi 256 tentativi), così il prossimo obiettivo non è né dietro l'angolo né dall'altra parte del mondo;
- almeno 26 passi da tutti gli altri (per i primi 1024 tentativi; poi basta 16, che è sempre possibile).

Il centro sta fra 3 e 96, quindi attorno a ogni castello c'è sempre almeno un giro di stanze esterne. Non c'è un percorso fisso: per arrivare al prossimo bisogna esplorare il labirinto.

**Connettività.** Un labirinto perfetto ha un solo percorso fra due stanze: chiudere un castello taglierebbe fuori tutto ciò che si raggiunge solo attraversandolo. Per questo in `GenWorld` le stanze dei castelli sono **buchi**: non si uniscono a nessuno e nessuno scende in loro, e l'albero copre le 9.775 stanze esterne (partenza compresa), connesse anche con tutti i castelli chiusi. L'unico caso delicato è una cella sopra un castello che è l'ultima del suo insieme: non può scendere, quindi si unisce per forza alla cella a destra. La catena finisce sempre alla colonna dopo il castello, che può scendere, perché i castelli sono lontani fra loro.

Poi `CarveCastles` dà a ogni castello un suo labirinto 5×5 (Eller) e due **ingressi** su due lati diversi, in posizioni casuali ma non negli angoli. Lo stato è solo un contatore (`hKeys`, castelli conquistati): si ha l'oggetto del terreno del castello *k* se `k ≤ hKeys`. `CastleAt` dice in quale castello sta una stanza confrontandola con i 9 centri (voci 1..9 di `wCastleG`).

### Livelli

Ogni stanza ha un livello da 1 a 10 (`src/level.asm`). Le stanze del castello k (1..9) hanno livello k + 1. Fuori dai castelli si parte da una media pesata con l'inverso della distanza (interpolazione di Shepard) di 10 ancore, la partenza (k = 0) e i castelli, su una scala S da 1 a 100 (ancora k: 1 + 11·k):

- d_j: passi dalla stanza al castello (al suo bordo), almeno 1;
- e_j = d_j·k_j, con k_j = 128 + 12·j: le ancore basse hanno più forza espansiva;
- w_j = (4·e1 − e_j) / e_j per le ancore con e_j < 4·e1, dove e1 è il minimo;
- S = Σw_j·L_j / Σw_j.

Il livello di base è 1 + (S + 4)/11, quindi segue il gradiente fra i castelli. Sopra ci sono le **macchie**: il mondo è diviso in celle di 7×7 stanze, e ogni cella ha, metà delle volte, una macchia in un punto casuale (dal seme, `SeedRng`), con forza 2 o 3. Una macchia alza il livello di forza − distanza (distanza di Chebyshev in stanze, si prende il massimo fra le macchie delle 9 celle vicine), quindi un rilievo a piramide di 3×3 o 5×5 stanze. Non ci sono macchie attorno alla partenza. Il massimo è 10. Fra stanze vicine il livello cambia in media di 0,2, al massimo di 3 (al bordo di una macchia). Il livello di una stanza si calcola quando la si carica.

### Biomi

Ci sono 10 biomi: foresta, pineta, deserto, palude, neve, rocce, funghi, vulcano, cristalli e rovine (`src/biome.asm`). Ognuno ha il suo albero/muro e il suo pavimento.

Il bioma è un campo continuo sulle coordinate **globali delle tile**, non delle stanze. Per questo una stanza può contenerne più d'uno, e il confine prosegue correttamente nella stanza accanto. Il campo è un Voronoi a griglia perturbata. Il mondo è diviso in celle di 3×3 stanze, e ogni cella ha un seme in una posizione casuale. Il bioma del seme viene, 3 volte su 4, da una super-cella 2×2: i confini fra celle dello stesso bioma spariscono, e le macchie risultano grandi e irregolari. Vicino ai confini, in una fascia di 6 tile, i due biomi si mescolano con un dithering deterministico (hash di Pearson sulle coordinate globali).

Per ogni stanza bastano i 9 semi delle celle attorno, scartando quelli che non possono vincere in nessuna tile. Le coordinate sono relative alla stanza, quindi stanno in un byte.

Grafica: i biomi occupano 40 tile (216..255): pavimento, pavimento con la chioma che sfora dal bioma sotto, muro, e muro sopra un muro dello stesso bioma. La tabella `TileClassTable` dice per ogni tile se è pavimento, muro o uno dei terreni. L'omino sta dietro ai colori 1-3 dello sfondo, quindi i pavimenti sono quasi tutti colore 0, con pochi dettagli piccoli, e l'omino resta visibile. Le tile sono generate da `tools/gen_biomes.py` in `src/biomes.inc`.

### Nemici

Ogni tipo di nemico ha le sue statistiche, che crescono con il livello L della stanza (`MonStats` in `src/monsters.asm`, tabella `MonTypeTab`; l = L − 1). Salute e danno sono in mezzi cuori, la velocità in 1/64 di pixel per frame (l'omino parte da 32):

| | diavoletto | pipistrello | melma | scheletro |
|---|---|---|---|---|
| salute | 2 + 2l | 1 + l | 3 + 2l | 2 + 2l |
| armatura | l/3 | l/3 | l/3 | 1 + l/3 |
| danno | 1 + 3l/4 | 1 + l/2 | 1 + l/2 | 1 + l/2 |
| velocità | 20 + 3L | 22 + 3L | 12 + 2L | 16 + 2L |
| aggressività (tile) | 5 + L | 4 + L | 3 + L | 6 + L |
| stazza | l/3 | 0 | 1 + l/3 | 1 + l/3 |
| esperienza | 2·X(L) | X(L) | X(L) | 3·X(L) |

I nuovi (`src/creatures.asm`):

| | chiocciola | palla chiodata | scorpione | ragno | mago | strega | vampiro |
|---|---|---|---|---|---|---|---|
| salute | 4 + 3l | 3 + 2l | 3 + 2l | 2 + l | 3 + 2l | 4 + 2l | 3 + 2l |
| armatura | 3 + l/3 | 2 + l/3 | 1 + l/3 | l/3 | l/3 | l/3 | 1 + l/3 |
| danno | 1 + 3l/4 | 1 + 3l/4 | 1 + l/2 | 1 + l/4 | 1 + l/2 | 1 + l/2 | 1 + 3l/4 |
| velocità | 5 + L | 8 + L (carica 144) | 16 + 2L | 24 + 3L | 14 + L | 12 + L | 22 + 3L |
| aggressività (tile) | 5 + L | 7 + L | 5 + L | 6 + L | 8 + L | 6 + L | 5 + L |
| stazza | 3 + l/3 | 2 + l/3 | 1 + l/3 | l/3 | 1 + l/3 | 1 + l/3 | 0 |
| esperienza | 3·X(L) | 3·X(L) | 3·X(L) | 2·X(L) | 4·X(L) | 4·X(L) | 4·X(L) |

X(L) = L(L+1)/2. Fra un morso e l'altro passano 50 − 3L frame, lo scheletro lancia un osso ogni 118 − 8L frame. Quanti: 1 + (L≥4) + (L≥7), +1 nei castelli, +1 di notte. A livello 10 un diavoletto ha 20 di salute e toglie 3 cuori e mezzo: con il personaggio a livello 1 la stanza non si sopravvive.

**Intelligenza** (`src/ai.asm`): una mappa delle distanze dal giocatore (BFS sulle tile di pavimento) si ricalcola a pezzi, 16 tile per frame, in due buffer che si alternano, solo quando l'omino cambia tile. I buffer sono quelli che servono solo durante la generazione della stanza, quindi non costano RAM. Arrivato su una tile, un nemico entro la sua aggressività (in passi veri, non in linea d'aria) scende lungo la mappa verso il giocatore, aggirando i muri; fuori portata vaga, e se è vicino in linea d'aria a volte prova la via diretta. Il pipistrello punta l'omino solo se è entro la sua portata, altrimenti vola verso punti a caso.

Il tipo si sceglie quando il nemico compare, dal bioma della sua tile (`src/enemies.asm`):

| Nemico | Dove | Comportamento |
|---|---|---|
| **Diavoletto** | ovunque | di tile in tile; insegue seguendo la mappa delle distanze |
| **Pipistrello** | di notte ovunque (35%), vulcano | vola in diagonale sopra muri e acqua, verso l'omino se è vicino; fragile e senza stazza |
| **Melma** | palude e funghi (50%), raro altrove | va a salti: sceglie la tile dopo, si prepara ferma e schiacciata, poi balza di una tile in 8 frame (1 px a frame) con un piccolo arco; la pausa è tale che la velocità media resti quella della tabella (circa mezzo secondo al livello 1, che si accorcia col livello), e la piccola si ferma un quarto in meno. Colpita mentre si prepara, la spinta la porta via subito. La grande, colpita a morte, si divide in due piccole |
| **Scheletro** | rocce, cristalli, rovine e castelli, dal livello 2 | allineato con l'omino (stessa riga o colonna, entro 9 tile) si ferma e lancia un osso. L'osso vola sopra acqua e lava, si ferma sui muri, e la spada lo rompe |

Poi, per i nuovi, `PickNew` (`NewSpawnTab`) prova in ordine queste righe: se bioma, ora e livello vanno bene compare quel nemico con la probabilità indicata (doppia nelle stagioni indicate), altrimenti resta quello di prima.

| Nemico | Dove | Quando | Dal livello | Probabilità | Comportamento |
|---|---|---|---|---|---|
| **Chiocciola** | foresta, palude, funghi | di giorno; doppia in primavera e autunno | 1 | 20% | lentissima, armatura alta, l'omino non ci passa attraverso. Se l'omino la guarda (cono di 90° davanti a lui) si chiude, si ferma (se era a metà passo si assesta sulla tile più vicina, così da quella accanto la spada la raggiunge) e non morde; se si gira e lei è entro 4 tile gli sputa acido, che passa la difesa |
| **Scorpione** | deserto, vulcano | sempre; doppia d'estate | 2 | 23% | la puntura dà veleno, debolezza o nausea |
| **Ragno** | foresta, pineta, funghi | di notte; doppia d'autunno | 2 | 27% | come lo scorpione, più veloce e meno forte; la puntura dà frenesia, cecità o confusione |
| **Palla chiodata** | neve, rocce, cristalli, rovine e castelli | sempre | 3 | 18% | rotola piano; allineata con l'omino (stessa riga o colonna, entro 10 tile, senza muri in mezzo) carica velocissima fino al muro, passandogli attraverso; contro il muro resta stordita per ~1,7 s, ferma e innocua |
| **Strega** | pineta, palude, funghi | di notte; doppia d'autunno | 3 | 21% | da vicino (5 tile) lancia pozioni che si rompono dopo ~5 tile: nausea, debolezza, frenesia, veleno o silenzio. Ferita, a volte beve e recupera metà della salute |
| **Vampiro** | neve, rocce, rovine e castelli | di notte; doppia in autunno e inverno | 3 | 23% | vola come il pipistrello; entro 3 tile dall'omino diventa uomo, gli va addosso e recupera metà del danno che infligge |
| **Mago** | cristalli, rovine e castelli | sempre | 4 | 16% | si teletrasporta su una tile a caso lontana dall'omino e, se l'omino è entro 9 tile, lancia un incantesimo: palla di fuoco, scheggia di ghiaccio (rallenta), silenzio, confusione, cecità o teletrasporto (l'omino finisce su una tile della stanza che raggiungerebbe a piedi) |

Acido, incantesimi e pozioni sono proiettili come l'osso (`SpawnProjK` in `src/enemies.asm`, 8 byte: tipo, posizione, velocità, vita, danno, effetto): vanno verso l'omino in 8 direzioni, si fermano sui muri e la spada li rompe.

**Stati alterati** (`wAfl`, secondi): compare il nome nell'HUD e, finché dura, l'iniziale nell'ultima colonna. Ricevuto di nuovo riparte da capo; si azzerano morendo.

| Stato | HUD | Durata | Effetto |
|---|---|---|---|
| frenesia (HASTE) | H | 10 s | si corre sempre, pagando la stamina |
| debolezza (FEEBLE) | F | 12 s | attacco della spada dimezzato (almeno 1) |
| veleno (POISONED) | P | 12 s | mezzo cuore ogni 3 s, ma non uccide: lascia almeno mezzo cuore |
| cecità (BLINDED) | B | 10 s | la stanza è buia come di notte (`DarkFlag`) |
| silenzio (MUTED) | M | 12 s | niente incantesimi |
| nausea (NAUSEA) | N | 15 s | niente pozioni |
| confusione (CONFUSED) | C | 15 s | le mappe sono tutte nebbia, senza segnalini |
| lentezza (SLUGGISH) | S | 5 s | (scheggia del mago) passo dimezzato |

Compaiono uno dopo l'altro lontano dal giocatore, e ricompaiono qualche secondo dopo essere stati sconfitti. Di notte di diavoletti, melme e pipistrelli si vedono solo gli occhi.

La spada colpisce una striscia davanti all'omino, larga quanto lui e lunga quanto la sua portata, che si ferma al primo muro (`SwordBox` in `src/stats.asm`): niente colpi dietro, di lato o attraverso i muri. Il danno è attacco − max(0, armatura − perforazione), almeno 1. Il colpo stordisce e respinge il nemico di 1 + stazza dell'omino − stazza del nemico tile (da 0 a 3); con 0 lo stordisce solo per metà del tempo. Il pipistrello vola via di due tile. Anche l'omino, colpito, è respinto di 1 + stazza del nemico − la sua stazza tile (al massimo 2), solo su tile libere.

### Mini boss: i guardiani delle radure

Nelle radure, dal livello 2, circa 6 volte su 10 c'è un guardiano: la variante grande (16×16, la grafica del nemico ingrandita 2×) del nemico che comparirebbe lì, quindi dipende dal bioma e dall'ora. Il posto è un 3×3 tutto pavimento lontano dall'ingresso, e quel posto è la sua **casa**. Il guardiano si muove solo dove il suo corpo ci sta (controlla gli angoli): non entra nei corridoi larghi una tile. Il pipistrello vola sopra i muri.

Il guardiano ha tre stati:
- **a casa**: sta fermo al centro della radura finché l'omino non esce allo scoperto (entro 8 tile da casa, su una tile dove il suo corpo ci starebbe);
- **combattimento**: insegue e attacca con il suo schema, ogni 90/110/120/70 frame (− 4 per livello);
- **salto**: se l'omino resta nei corridoi per più di mezzo secondo, o il guardiano resta incastrato per un secondo lontano da lui, fa un balzo a parabola (mezzo secondo) e torna al centro di casa. In aria non colpisce e non si colpisce.

| Guardiano | Attacco |
|---|---|
| Diavolo grande | scatto verso l'omino |
| Pipistrello grande | picchiata verso l'omino, sopra i muri |
| Melma grande | balzo sopra l'omino; sconfitta si divide in due melme normali |
| Scheletro grande | lancia un osso verso l'omino |

Salute 4 volte quella del nemico della stanza (massimo 200 mezzi cuori), armatura e danno +1, stazza +2. I nemici normali ci sono lo stesso, uno in meno. Sconfitto dà una pozione e 8·X(L) di esperienza, e non torna più: il bit della stanza in `$A100` (vedi «Salvataggio»). Il guardiano c'è solo nelle stanze senza uno speciale dal seme (forziere, pietra). Grandi e mini boss condividono il codice: salute, danno, armatura, stazza, passo della barra e velocità stanno in variabili.

### Boss

`src/boss.asm`. Stanno nella stanza centrale dei castelli, al posto dell'oggetto (o della stella), che compare quando il boss è sconfitto. Queste stanze sono sempre un'arena senza muri interni. Un boss è 16×16 (quattro sprite) e durante il combattimento la sua salute è una barra di 10 cuori sopra il muro in alto della stanza: sono sprite (25..34, `gfx/sprites/cuore_boss.png`, pieno e vuoto), nelle righe 0..5 dello schermo, così la testa dell'omino nella riga 1 non fa mai 11 sprite sulla stessa riga. Per fargli posto gli effetti degli incantesimi sono al massimo 3 per volta. L'HUD resta quello normale.

Il boss ha il tema del terreno del suo castello, quindi l'ordine dei boss cambia con il seme; la difficoltà invece segue il castello k: salute 20 + 12k mezzi cuori (32..128), danno 1 + 2k/3, armatura k/3, stazza 2 + k/3. Sconfitto dà 20·X(L) di esperienza. Ognuno è una riga di tabella (`BossThTab`): ogni quanti frame si muove, e due abilità con il loro periodo, scelte fra evocare un diavoletto o una melma, sparare verso il giocatore, scattare, sparire e ricomparire lontano o vicino.

| Terreno | Boss | Come si combatte |
|---|---|---|
| acqua | **kraken** | si immerge e riemerge accanto a te; spara bolle |
| lava | **demone** | evoca diavoletti; palle di fuoco |
| ghiaccio | **golem** | lento, ma ogni tanto scatta come su una lastra |
| voragine | **arpia** | vola veloce, picchiate e piume |
| sabbia | **verme** | si insabbia e sbuca vicino a te |
| fulmini | **cavaliere** | ha uno scudo davanti: se lo colpisci di fronte para; si gira verso di te ogni ~¾ di secondo. Lancia scintille |
| ombra | **ombra** | la stanza è sempre buia; si vede e si ferisce solo dove c'è luce. Sparisce e ricompare lontano |
| rovi | **albero** | lentissimo, ma spara semi di continuo |
| palude | **rospo** | salta; evoca melme; sconfitto si divide in due |

Nove boss da 16 tile (quattro fotogrammi, uno ogni 16 frame) più il proiettile non stanno tutti nella VRAM degli sprite: c'è un solo posto da 17 tile, e la grafica del boss si copia lì dal banco 3 entrando nell'arena, a LCD spento. I guardiani delle radure hanno tile proprie e restano a 2 fotogrammi. I brani di combattimento sono tre, assegnati ai temi.

Morendo nella stanza il boss ricomincia con la salute piena. I boss sconfitti sono bit salvati nella RAM della cartuccia (due byte).

### Grafica: alberi che si sovrappongono

Le tile di sfondo del Game Boy non possono sovrapporsi, quindi l'effetto di profondità si ottiene con varianti di tile. L'albero è pensato alto 10 px, e la chioma sfora di 2 px nella tile sopra. Dopo aver disegnato il labirinto, `RenderScreen` guarda per ogni tile quella sottostante: se è un albero usa la variante con la cima della chioma in basso. Per il pavimento la variante è `T_BFLOOR_OV` (scelta in base al bioma dell'albero sotto). Per un altro albero è `T_BWALL_OV`, dove la chioma di quello sotto copre il tronco di quello sopra, e così le colonne verticali si incastrano. L'albero più in basso sta sempre davanti. Le varianti esistono solo per due muri dello stesso bioma (per due biomi diversi servirebbero 100 tile), quindi in una colonna verticale di muri tutti prendono il bioma del muro più in basso (`RunBiome`): al confine fra due biomi la colonna intera è di un bioma solo, e la cima non si taglia mai. Quando sopra l'albero c'è una tile speciale (forziere, masso, altare, pietra, acqua, ponte, terreni) servirebbe una variante per ogni coppia tile × bioma, quindi le composte si fanno a runtime (`src/tops.asm`): a LCD spento `SetupTops` cerca le tile speciali sopra un muro e per ogni coppia (tile, bioma) usata nella stanza (con la tile che la sostituisce, es. forziere aperto) costruisce una composta in uno degli 8 slot liberi 120..127 (al massimo 12 posizioni, di solito ne bastano 6). `wBGBuf` tiene le tile vere, quindi il gioco non cambia: solo la VRAM mostra la composta, tramite `TopXlate` in `Enqueue` e in `ApplyPhaseNow`. Quando le piante cambiano fotogramma, `AnimPlants` dopo i gruppi rifà uno slot per frame (`RefreshTop`, circa 2 righe di VBlank). Restano escluse le tile animate (lampioni, fuochi, tempesta) e i giganti.

L'omino (e la stella del traguardo) usano il bit di priorità OAM: stanno dietro ai colori 1-3 dello sfondo e davanti al colore 0. Il pavimento è colore 0, che la palette mostra come grigio chiaro. Quando l'omino passa sopra un albero, la chioma che sfora gli copre le gambe.

L'omino ha 6 tile: di fronte, di spalle e di lato, ognuna in posa ferma e in passo. Il verso sinistro e il piede alternato si ottengono specchiando lo sprite. Fuori dalla stanza lo sfondo è nero, e l'HUD usa un font invertito generato a runtime.

### Elementi grandi: laghi, lava, radure, alberi giganti

`src/feature.asm`. Come i biomi, sono macchie in coordinate **globali**, quindi attraversano le stanze. Il mondo è diviso in celle di 2×2 stanze; in circa 4 celle su 10 c'è una macchia, unione di due dischi (raggi 3-6 e 2-5) con il bordo increspato da un rumore di Pearson. Una macchia è una radura (i muri spariscono) o un lago (acqua; lava nel bioma vulcano). Non ci sono macchie nei castelli, sui varchi e nelle tre file di tile lungo i lati verso un castello: una radura lì poteva aprire il lato interno del corridoio di ghiaccio davanti al cancello, e da dentro la radura si scivolava fino al cancello senza ramponi (lo ha trovato `verify.py`).

Sul bordo di una stanza ciascuna delle due tile vicine (una per stanza) vale il minimo delle due macchie, che entrambe le stanze conoscono, quindi l'esito è identico dai due lati. Sul bordo ci vanno solo i laghi, sempre d'acqua: una radura aprirebbe un varco che dall'interno potrebbe non portare da nessuna parte.

**Connettività.** Un lago può tagliare il labirinto. Dopo i laghi, `RepairBridges` visita la parte principale. Per ogni parte rimasta isolata cerca in ampiezza attraverso l'acqua la terra più vicina e ci costruisce un ponte, ripercorrendo il cammino all'indietro. Se la terra trovata è un'altra isola, le due si uniscono e si riprova. I ponti non vanno mai sul bordo della stanza.

Nelle radure, con poche prove casuali, si piantano alberi giganti 2×2, solo se la stanza resta connessa.

### Giorno e notte, stagioni

`src/daynight.asm`. L'orologio (salvato) avanza di un passo ogni 2 secondi, 256 passi al giorno: un giorno dura circa 8,5 minuti. Al tramonto la palette non aumenta il contrasto: il colore più chiaro si scurisce gradualmente, finché i dettagli dei vari grigi si confondono; all'alba il contrario.

Le stagioni durano 3 giorni ciascuna (primavera, estate, autunno, inverno) e cambiano la durata della notte: circa 2,7 minuti in primavera, 1,6 in estate, 2,9 in autunno, 4 in inverno. Il menu di pausa mostra il giorno e la stagione. Di notte la stanza è buia, tranne un cerchio attorno all'omino con la penombra sul bordo: raggio ~2 tile, ~4 con la lanterna. Il buio sostituisce le tile in VRAM, mentre il buffer della stanza resta quello vero. A ogni passo si riscrivono solo le tile che cambiano fra il cerchio vecchio e quello nuovo. Di notte i diavoletti sono uno in più, e del loro corpo nero nel buio si vedono solo gli occhi.

Le piante (`src/plants.asm`) hanno un aspetto per stagione e due fotogrammi: alberi, abeti, cactus, canne, abeti innevati, funghi e anche l'albero e il fungo giganti. In ROM ci sono 8 set (4 stagioni × 2 fotogrammi) da 416 byte. Ogni 32 frame cambia il fotogramma: le tile si copiano nel VBlank un gruppo per frame (una pianta, 48 byte, o un gigante, 64 byte), solo se il VBlank non è già troppo avanti (LY < 149), altrimenti al frame dopo; dopo l'ultimo gruppo si rifanno le cime composte (uno slot per frame, `src/tops.asm`) e poi si ricalcola la stagione. Il cambio di stagione si vede quindi entro un secondo circa.

### Strumenti, forzieri, pozioni

`src/items.asm`. I boss del primo e del terzo castello danno anche uno strumento: **lanterna** (luce più ampia di notte) e **piccone** (rompe i massi). La zattera non c'è più: sull'acqua si cammina con le pinne, sulla lava con i trampoli. Nessuno strumento serve per finire il gioco, perché i ponti tengono tutto connesso: aprono solo scorciatoie e tesori.

In circa una stanza su quattro c'è un forziere in un vicolo cieco, a volte chiuso da un masso nel passaggio. Contiene una pozione (massimo 9) oppure un'arma (vedi «Armi»). Il forziere è solido e sta in fondo a un vicolo cieco, quindi non taglia mai la stanza. Lo stato dei forzieri aperti è un bit per stanza (1.250 byte) nella RAM della cartuccia.

### Armi e anime

`src/weapons.asm`. Si parte con la spada; le altre otto stanno nei forzieri. Ogni forziere, dal seme della sua stanza, ha una probabilità su quattro di contenere un'arma, scelta fra quelle che si trovano al livello della stanza (o più facili); se la si ha già, dentro c'è la pozione. Nello zaino sinistra/destra sceglie quale impugnare; la sua grafica va nelle tile sprite della spada. Ogni arma è una riga di `WeaponTab` che si somma alle statistiche:

| arma | colpo | danno | perforazione | pausa fra i colpi | altro | dal livello |
|---|---|---|---|---|---|---|
| spada | davanti | — | — | — | | sempre |
| pugnale | davanti | −1 | — | −8 frame | | 1 |
| mazza | davanti | — | — | +8 | spinta +2 tile | 2 |
| arco | freccia, metà stanza (80 px) | −1 | +1 | +4 | 6 di stamina | 2 |
| ascia | davanti e ai lati (tre tile di larghezza, dal fianco dell'omino) | — | — | +8 | | 3 |
| spada lunga | davanti | +2 | — | +10 | | 4 |
| arco lungo | freccia, tutta la stanza (160 px) | −1 | +1 | +8 | 6 di stamina | 5 |
| martello | tutto attorno (una tile) | +1 | +2 | +24 | | 6 |
| balestra | freccia, tutta la stanza | −1 | +3 | +14 | 8 di stamina | 7 |

Il danno resta almeno 1, quindi con l'attacco al minimo il pugnale fa quanto la spada. Il colpo è un riquadro (`wSwX0..wSwY1`, attivo con `wBoxOn`) che mostri, boss, guardiani e proiettili controllano come prima: per le armi da mischia è quello del fendente, per gli archi quello della freccia in volo (3 pixel a frame, una alla volta, si ferma al primo muro o al primo bersaglio). Con il martello e l'ascia la spinta va lontano dall'omino invece che nel verso in cui guarda.

Ogni mostro ucciso lascia la sua anima, che vale il livello della stanza. Nasce nella casella più vicina in cui l'omino può stare (la stessa, una vicina o una a due passi: `LootSpot` in `src/weapons.asm`), così anche un pipistrello ucciso sopra un muro o l'acqua, o la palla chiodata dentro il muro, la lasciano dove la si può prendere. Resta 6 secondi (negli ultimi lampeggia; 12 con il Soul Magnet) e si prende passandoci sopra (entro 6 pixel, 16 con il Soul Magnet); al massimo tre per volta, e cambiando stanza si perdono. Le anime (fino a 9999) si vedono nello zaino, si salvano e si spendono alle pietre sacre.

### Magia

`src/magic.asm`. Gli incantesimi si imparano dai tomi e si usano come le armi: nello zaino sinistra/destra passa anche per quelli imparati (dopo le armi), e A lancia quello impugnato. Non c'è una barra del mana: ogni lancio costa stamina, e senza abbastanza stamina non parte. Sono righe in più di `WeaponTab` (forma `WS_SPELL`), con pausa, portata, costo e livello:

| incantesimo | effetto | pausa | stamina | dal livello |
|---|---|---|---|---|
| rovi sanguisuga | i mostri entro 3 tile (e il boss) prendono l'attacco come danno; metà del totale (arrotondata in su) torna in mezzi cuori | +40 | 14 | 2 |
| palla di fuoco | proiettile lento (1 px a frame, 160 px); il danno è metà attacco + 1 ogni 20 px percorsi, e la palla si ingrandisce | +24 | 12 | 3 |
| scheggia di ghiaccio | proiettile velocissimo (5 px a frame); danno pari all'attacco, e il mostro colpito va a metà velocità per 3 secondi | +8 | 8 | 3 |
| fulmine | colpisce il mostro più vicino entro 3,5 tile, poi salta a uno entro 2 tile da quello, poi a un terzo: ogni salto dimezza il danno (attacco + 2, almeno 1). Se il boss è vicino prende il primo colpo | +20 | 10 | 4 |
| sfera di luce | proiettile veloce (4 px a frame, 240 px) che allineato alla griglia, davanti a un muro, gira a destra o a sinistra (a caso fra le libere) o torna indietro: segue i corridoi | +30 | 12 | 5 |
| passo d'ombra | un cursore parte dalla tile dell'omino e si muove di al massimo 3 passi; A ci salta se è pavimento o un terreno che si potrebbe attraversare (con l'oggetto giusto), B annulla senza spendere stamina. Il cursore lampeggia sulle tile non valide | +30 | 16 | 6 |
| lupo | un lupo per 8 secondi: insegue il mostro più vicino (1 px a frame, non passa i muri) e lo morde con l'attacco ogni 40 frame; morde anche il boss | +60 | 24 | 8 |

Il passo d'ombra non funziona nei castelli né nelle stanze accanto a un castello (dice `NOT HERE`): servirebbe solo a saltare i cancelli e i terreni che chiudono gli ingressi. Fulmine, rovi e lupo non passano dal riquadro del colpo: il danno va in `hCZap` del mostro (o in `wBossZap`) e lo applica `MonSwordCheck` (o `BossSword`) al frame dopo. Le tre palle usano lo stesso proiettile delle frecce (uno alla volta), con il danno forzato da `wDmgOvr`.

I tomi stanno nelle stanze esterne senza oggetto del terreno: dal seme della stanza, 3 su 256 ne hanno uno, con un incantesimo del livello della stanza (o più facile) scelto a caso. Se lo si conosce già il tomo non c'è. Si prende passandoci sopra (`LEARNED <nome>`); gli incantesimi imparati sono un byte di bit (`wSpells`) nel salvataggio.

### Finestre

Tutte le scritte stanno in finestre bianche con la cornice (`DrawBox` in `src/gfx.asm`, macro `BOX` e `TEXT`), e nessuna tocca il bordo: dentro una finestra larga quanto lo schermo stanno 18 caratteri, e le scritte più lunghe sono abbreviate (`SLS`, `SEL`). Le finestre si disegnano anche a LCD acceso: `PutChar` aspetta che la VRAM sia libera (fuori dal modo 3) prima di ogni tile. Il menu di pausa (`src/ui.asm`, nel banco 2) si apre sopra la stanza: mentre è aperto la palette è quella del giorno (le finestre restano bianche anche di notte) e gli sprite sono spenti; chiudendolo, le tile coperte si rifanno una per una da `DesiredTile` (con buio e cime), così la stanza torna com'era senza rifare lo schermo. Nel gioco si vedono solo le colonne 0..18 (lo scroll è di 4 pixel), quindi le finestre sopra la stanza stanno lì e sopra l'HUD. Il codice del banco 2 chiama la ROM0 direttamente e il banco 1 con `FAR1` (`Call1`, che rimette il banco 2).

Mentre si genera il mondo lo schermo dice `BUILDING WORLD` e i puntini dopo la scritta crescono da 0 a 3 ogni 16 frame: li scrive il gestore del VBlank (`DotsTick`), perché la generazione non torna mai al ciclo principale.

**Font proporzionale.** Ogni scritta si disegna pixel per pixel con la larghezza vera di ogni lettera (`tools/gen_propfont.py`, da `gfx/font.png`), con un pixel fra le lettere; cifre, cursori e cornici restano tile del font, perché i numeri cambiano spesso e restano incolonnati. La stringa si copia prima in RAM (i testi sono nel banco 3), poi `PropRender` (banco 2, `src/ui.asm`) la disegna una tile alla volta e la scrive nelle tile scelte da un allocatore: due mappe di bit, quelle permesse e quelle in uso. Le tile sotto la scritta che viene coperta tornano subito libere; se non bastano, `PropGC` guarda quali tile sono davvero sullo schermo (la parte visibile della mappa e, in gioco, la riga dell'HUD del buffer) e libera le altre. Se non bastano ancora, la scritta usa il font normale (non succede in nessuna schermata di oggi). Quali tile si possono usare dipende dal modo (`PROP_MODE`):

| Modo | Dove | Tile |
|---|---|---|
| `PM_TEXT` | schermate di testo (lo sceglie `ClearBGMap`) | 128..255: font del gioco e biomi non servono |
| `PM_MAP` | mappe e teletrasporto | 160..255 (128..159 sono i segnalini) |
| `PM_TITLE` | titolo | il logo occupa le tile alte: le 37 del font normale che il titolo non mostra |
| `PM_GAME` | messaggi nell'HUD | le 17 lettere del font del gioco che l'HUD non scrive mai da sole (non L, P e le iniziali degli stati alterati) e le 148..159 |
| `PM_PAUSE` | menu di pausa e conferme | in più le 128..147 dei nemici nuovi, perché gli sprite sono spenti: riprendendo si ricopiano |

Aprendo il menu, un messaggio in corso lascia il posto all'HUD (finisce appena si riprende), così il menu ha tutte le tile. Tornando al gioco da una schermata di testo il font del gioco e i biomi si ricaricano, se sono stati usati. Le tile si scrivono a due byte per ogni attesa della VRAM libera (dopo il modo 3 restano almeno 20 cicli). Il negozio riscrive i nomi solo quando la lista scorre.

### Pietre del teletrasporto

In circa una stanza su 36 (fuori dai castelli) c'è una pietra del teletrasporto, in un vicolo cieco; la stanza di partenza ne ha sempre una, già attiva a inizio run, così con la prima pietra trovata si può già viaggiare. Toccandola la prima volta si attiva (si illumina, anche di notte) e si aggiunge alla lista, salvata nella RAM della cartuccia (fino a 14 pietre: oltre, si dimentica la più vecchia). Ogni volta che la si tocca si apre la mappa delle pietre attive (`src/ui.asm`, nel banco 2): si parte dalla pietra appena toccata, le frecce passano alla più vicina in quella direzione (conta la distanza lungo la freccia più il doppio di quella di lato), una finestra in basso dice il bioma prevalente e il livello della sua stanza, e SELECT alterna i dintorni e il mondo intero. Le pietre si vedono come sprite, con qualunque percezione. Con A si arriva davanti alla pietra scelta. L'ultima pietra toccata (o raggiunta col teletrasporto) è anche il punto in cui si rinasce: non basta entrare nella sua stanza.

### Personaggi alti 10 pixel

`src/heads.asm`. Come i muri, che sforano di 2 pixel nella tile sopra, anche l'omino e i nemici possono essere alti 10 pixel: basta disegnare il PNG 8×10 (`gfx/sprites/omino_*`, `gfx/nemici/*`). I generatori tengono le 8 righe in basso come corpo, nella tile di sempre, e mettono le 2 righe in alto (la testa) in fondo a una tile a parte: 81..88 per l'omino (`gen_sprites.py`), 89..95 per i nemici (`gen_enemies.py`). Aggiungono poi la coppia (corpo, testa) a `HeadPairs`, una lista in ROM0 fatta di pezzi (`SECTION FRAGMENT`) che `heads.asm` chiude. Un fotogramma con le 2 righe in alto vuote, o un PNG 8×8, non ha testa e non usa tile.

Alla fine di ogni frame `UpdateHeads` guarda lo sprite dell'omino e quelli dei quattro mostri. Se la tile del corpo ha una testa, la posa 8 pixel più su, negli sprite OAM 35..39, con gli stessi attributi del corpo ma sempre davanti allo sfondo: la chioma di un albero sotto copre solo le gambe. Davanti a un muro o all'acqua sopra il personaggio, la testa ci sporge sopra. Le collisioni non cambiano: contano solo la tile del corpo.

Il Game Boy disegna al massimo 10 sprite per riga, e uno sprite conta per tutte le sue 8 righe anche se è quasi trasparente: la testa pesa sulla riga sopra il personaggio. Le teste stanno negli ultimi sprite OAM, che sono i primi a essere saltati, quindi con troppi sprite su una riga sparisce per un attimo una testa e non un corpo. In una partita c'è una razza sola, quindi in VRAM serve solo il suo omino. In ROM (banco 3, `RaceGfx`) ci sono i 6 corpi e le 6 teste di ogni razza, 192 byte ciascuna. `LoadRaceGfx` li copia nelle tile 104..109 e 81..86 quando si entra in gioco, a LCD spento (`LoadGameTiles`, anche dopo zaino e mappe). Nella scelta della razza `RacePreview` mostra a destra dei nomi l'omino di quella scelta.

Per ora sono alti 10 pixel l'omino (tutte le razze) e lo scheletro; la melma, il pipistrello, i guardiani e i boss restano come prima.

### Priorità degli sprite

Il bit di priorità OAM (sprite dietro ai colori 1-3 dello sfondo) è acceso solo quando lo sprite sta su una tile con la chioma di un albero che sfora (`SpritePri`). Prima era sempre acceso, e i dettagli chiari dei pavimenti (per esempio le tre righette bianche di un bioma) venivano disegnati sopra l'omino.

### Musica ed effetti

`src/sound.asm` (motore) e `tools/gen_music.py`, che genera `src/music.inc`. Il motore gira sull'interruzione del timer a 64 Hz, non sul VBlank, quindi la musica continua anche a LCD spento mentre si genera una stanza. Ogni riga (un sedicesimo) dura un numero intero di tick, fissato per brano, così le note uguali durano uguale. Un tick che cade fra la riga 120 e la fine del VBlank si rifà 4 ms dopo, appena finito il VBlank, e quello seguente torna sulla griglia: non ruba tempo alle scritture in VRAM e il ritardo non si accumula. L'interruzione riabilita subito le altre, e il cambio di palette dell'HUD resta puntuale.

Canali: 1 accompagnamento ed effetti, 2 melodia, 3 basso (onda triangolare), 4 percussioni ed effetti. Un effetto sul canale 1 o 4 zittisce la musica di quel canale finché dura; ogni effetto ha una priorità (i versi dei mostri sono i meno importanti).

Ci sono 16 brani: titolo, uno per bioma, castello, tre per i boss e i guardiani. Sono scritti a mano in `gen_music.py`: per ogni battuta un accordo e la melodia nota per nota. Lo script ne ricava il basso e l'accompagnamento (arpeggio, accordi tenuti o colpi in levare) secondo lo stile del brano e le percussioni (una battuta, con un passaggio ogni 8), controlla che ogni battuta duri giusta e segnala le note della melodia fuori accordo sui tempi forti.

| Brano | Tonalità | Carattere |
|---|---|---|
| Titolo | re maggiore, 3/4 | valzer, arpa e flauto |
| Foresta | sol maggiore | pastorale |
| Pineta | re dorico | celtico, accordi tenuti |
| Deserto | mi frigio dominante | incantatore di serpenti, ritmo tribale |
| Palude | la minore | lento e sospeso |
| Neve | fa lidio | carillon, niente percussioni |
| Rocce | sol misolidio | cammino eroico |
| Funghi | do maggiore | saltellante |
| Vulcano | mi frigio | incalzante |
| Cristalli | mi maggiore | campanelle, arpeggi |
| Rovine | la minore armonica | malinconico |
| Castello | re minore | marcia epica |
| Re diavolo | re minore | il più veloce, galoppo |
| Cavaliere | mi frigio | pesante |
| Ombra | do minore | misterioso |
| Guardiani | la minore | concitato |

Il brano segue il gioco: si sceglie entrando in una stanza (boss, guardiano, castello, oppure il bioma prevalente) e riparte solo se cambia. Dal livello 6 va un po' più veloce (un tick in meno per riga), sale di un semitono ogni 3 livelli e le percussioni si arricchiscono (al livello 1 solo il charleston, dal 4 tutte). Di notte rallenta (un tick in più), si abbassa e perde le percussioni, tranne nei castelli e nei combattimenti.

Effetti: spada, freccia, anima, colpo, nemico sconfitto, ferita, morte, chiave, forziere, pozione, preghiera, pietra del teletrasporto e teletrasporto, masso rotto, scudo del cavaliere, boss sconfitto, cursore e conferma nei menu. Versi: ogni nemico ne ha uno quando compare (diavoletto, pipistrello, melma, scheletro), e i boss ruggiscono entrando in scena.

### Palette dell'HUD

Un'interruzione LYC alla riga 136 (inizio dell'HUD) rimette la palette del giorno, e il VBlank rimette quella della fase. Così cuori e scritte restano leggibili di notte e nell'arena dell'Ombra.

### Pietre sacre

In circa una stanza su 25 (fuori dai castelli) c'è una pietra sacra, in un vicolo cieco come i forzieri. Urtandola si prega: l'HUD mostra `A HEART B ATK` e il costo in anime della prossima benedizione.
- **A**: un cuore intero in più (fino a 7 cuori), e i cuori tornano pieni;
- **B**: un punto di attacco in più (al massimo 20 dagli altari).

La prima benedizione costa 10 anime, la seconda 20, la k-esima 10·k, qualunque si scelga (il conto sono i cuori dell'altare più l'attacco dell'altare, `wAltarHP` / 2 + `wAltarAtk`). Senza anime abbastanza l'altare dice `NOT ENOUGH SOULS`, al massimo `ALREADY AT MAX`; le frecce, START o SELECT lasciano perdere. Ogni pietra si usa una volta sola: pagata la benedizione si spegne (lo stato è nello stesso bit per stanza dei forzieri); se le anime non bastano, o si lascia perdere, resta attiva.

### Personaggio

`src/stats.asm`. Il personaggio ha un livello (massimo 30) e parte con 2 cuori, attacco 1 e tutto il resto al minimo. Uccidere un nemico dà esperienza secondo tipo e livello della stanza (tabella dei nemici). Per passare dal livello n al successivo servono 8 + 3n² punti, quindi pochi nemici forti valgono quanto molti deboli e si sale in fretta solo nelle stanze del proprio livello. Ogni livello dà un punto, che si accumula e si spende nella pagina delle statistiche (START, poi HERO).

**Razze**: all'inizio si sceglie fra quattro razze, ognuna con tre statistiche a tema che partono da 1 invece che da 0:

| Razza | statistiche |
|---|---|
| HUMAN | fortuna, stamina, velocità d'attacco |
| ELF | portata, velocità, percezione |
| DWARF | difesa, visione, stazza |
| ORC | attacco, cuori, perforazione |


| Statistica | per punto | massimo |
|---|---|---|
| cuori | mezzo cuore (da 2 a 7 cuori, altari compresi) | 10 |
| attacco | +1 al danno della spada | 9 |
| difesa | −1 al danno ricevuto (minimo 1) | 5 |
| portata | +3 pixel alla spada (da 6) | 5 |
| visione | +1 al raggio della luce di notte | 3 |
| velocità | +6/64 di pixel per frame (da 32, cioè mezzo pixel; la corsa raddoppia) | 4 |
| stamina | +15 (da 30) | 8 |
| perforazione | −1 all'armatura nemica | 5 |
| fortuna | +12/256 di stanze senza speciale con un forziere in più | 5 |
| stazza | respinge di più e viene respinto di meno | 5 |
| velocità d'attacco | −3 frame di attesa fra due colpi (da 20) | 5 |
| percezione | che cosa si vede sulle mappe (vedi «Percezione e frecce») | 4 |
| rigenerazione (`REGEN`) | mezzo cuore recuperato ogni 30, 20, 15, 10, 6 secondi (1..5 punti) | 5 |

**Rigenerazione**: `RegenTick` (in `src/main.asm`) conta in blocchi di 8 frame (`RegenTab`). Con i cuori pieni il conto riparte da capo, quindi il primo mezzo cuore torna sempre un intervallo intero dopo il colpo subito. Non si salva: alla ripresa riparte.

**Stamina**: correre costa 2 a passo, camminare su un terreno speciale (acqua, lava, ghiaccio, sabbia…) costa 3; un passo normale ricarica 1, e da fermi si ricarica 1 ogni 10 frame. Se finisce, ogni passo che la richiede toglie mezzo cuore. La barra è nell'HUD, anche durante il combattimento con un boss.

**Fortuna**: in una stanza senza speciale dal seme (fuori dai castelli e dalla partenza) c'è un forziere in più se un tiro dal seme della stanza (`TAG_LUCK`, `LuckRoll` in `src/stats.asm`) è sotto fortuna·12. Dipende solo dal seme e dalla fortuna attuale, quindi la mappa con percezione 3 lo mostra prima di entrare, e salendo di fortuna compaiono forzieri anche in stanze già viste. Vale come un forziere del seme: il bit della stanza in `$A100` vuol dire aperto, e la stanza non ha guardiano.

### Luci fisse

`src/lights.asm`. Di notte illuminano un cerchio attorno a sé:
- **lampioni**: sulla fila in alto della stanza, su un muro con pavimento sotto; 2 in ogni stanza di castello, 1 in circa un terzo delle altre;
- **fuochi da campo**: nelle radure, su una tile con le 8 vicine tutte pavimento, così non chiudono mai un passaggio;
- **pietre sacre** non ancora usate: brillano un poco;
- **lava**: si vede sempre, con la penombra attorno.

Alla fine di `RenderScreen` si dipinge una mappa della luce fissa per la stanza, e il buio di ogni tile è il minimo fra questa e il cerchio dell'omino. Lampioni e fuochi tremolano: ogni 16 frame si copia nel VBlank l'altro fotogramma sopra la tile in VRAM (16 byte).

### Salvataggio

`src/save.asm`. Nella RAM della cartuccia ci sono la firma, una tabella di campi (seme del mondo, posizione, chiavi, cuori, strumenti, pozioni, orologio, boss sconfitti, e il blocco del personaggio: razza, livello, esperienza, punti, statistiche, altari, stamina, arma impugnata, armi trovate, monete, incantesimi imparati, la destinazione della freccia, il punto in cui si rinasce, gli artefatti della run, le rinascite pagate, le anime raccolte), un checksum, un bit per stanza (`$A100`), la lista delle pietre del teletrasporto attive (`$A600`), il profilo con le relic coin e gli artefatti (`$A680`, a parte: vedi «Run, relic coin e negozio») e i bit delle stanze visitate (`$B600`). Il bit di `$A100` vale per due cose che non stanno mai nella stessa stanza: nelle stanze con uno speciale dal seme o con il forziere della fortuna vuol dire forziere aperto o pietra usata; senza, con un guardiano, guardiano sconfitto. I due piani delle direzioni delle frecce (`$A700`, `$BB00`) stanno nella stessa RAM ma non si salvano: si ricalcolano. La firma è `MZ15`: un salvataggio di una versione precedente viene ignorato. Tutto il resto si rigenera dal seme, compreso il labirinto del mondo (`$AC00`-`$B5E1`), che sta nella stessa RAM ma non fa parte del salvataggio.

### Run, relic coin e negozio

`src/shop.asm`. Una partita è una *run*: finisce quando si abbandona (alla morte, o con END RUN dal menu di pausa) o si prende la stella. Allora una schermata riassume la run e dà le *relic coin*:

| Voce | Monete |
|---|---|
| ogni castello raggiunto (oggetto per entrarci preso) | 3 |
| ogni castello conquistato (boss battuto) | 2 in più |
| mappa vista | 1 ogni 5% del mondo (500 stanze) |
| livello | 1 ogni 2 livelli |
| anime raccolte in tutta la run (anche quelle spese) | 1 ogni 50 |
| vittoria (la stella) | 10 |

Le monete vanno nel *profilo*, salvato nella RAM della cartuccia a parte (`$A680`: firma `MP01`, monete fino a 9999, un bit per artefatto, checksum) e la run si cancella: CONTINUE sparisce. Il profilo resta a ogni nuova run.

Alla morte si può rinascere pagando 5 anime, poi 10, 15, 20... (5 per il numero di rinascite pagate più uno; il conto si azzera solo a una nuova run), se le anime bastano; altrimenti, o premendo B, la run finisce. Spegnere e riaccendere riporta all'ingresso dell'ultima stanza (il gioco si salva entrando in ogni stanza).

Dal titolo, SHOP apre il negozio: le monete del profilo, la lista dei 15 artefatti con il prezzo (`OK` se già posseduto) e, nell'ultima riga, l'effetto di quello scelto. Ogni artefatto si compra una volta sola e vale dalla prossima NEW RUN in poi: all'inizio della run gli artefatti posseduti si copiano nella run (`wRunArt`, salvato con lei), quindi una run continuata con CONTINUE ha quelli che aveva all'inizio, e le compere non la toccano.

| Artefatto | Prezzo | Effetto |
|---|---|---|
| Tears of Alya | 15 | +1 cuori, +1 rigenerazione |
| Eye of Bemhog | 15 | +1 percezione |
| Fang of Karkz | 15 | +1 velocità d'attacco, +1 perforazione |
| Bracers of Jugo | 15 | +1 attacco, +1 portata |
| Scale of Rogka | 15 | +1 difesa |
| Boots of Haste | 15 | +1 velocità, +1 stamina |
| Light of Baeth | 15 | +1 visione |
| Belt of Hugur | 15 | +1 stazza |
| Charm of Youn | 15 | +1 fortuna |
| Archmage Tome | 40 | si parte conoscendo un incantesimo a caso |
| Third Eye | 40 | entrando in una stanza si tolgono dalla nebbia anche le 4 accanto |
| Leech Pendant | 40 | mezzo cuore ogni 2 danni inflitti (mostri, guardiani, boss, anche con la magia) |
| Phoenix Feather | 40 | la prima morte di ogni run è gratis e non alza il prezzo |
| Soul Magnet | 40 | anime prese da 16 pixel invece che da 6, e restano 12 secondi invece di 6 |
| Veteran Blade | 40 | si parte con un'arma da mischia a caso oltre la spada (pugnale, spada lunga, mazza, ascia o martello) |

I punti degli artefatti base si sommano a quelli della razza, fino al tetto della statistica.

### Algoritmo di Eller (schermate e interni dei castelli)

`GenEller` costruisce il labirinto una riga alla volta e tiene in memoria solo un identificatore di insieme per colonna (10 byte):
1. unisce a caso celle adiacenti di insiemi diversi (sull'ultima riga le unisce tutte);
2. per ogni insieme apre almeno un passaggio verso il basso;
3. le celle che non scendono ricevono un insieme nuovo nella riga successiva.

Ogni cella è un byte con un bit per lato aperto (`N=1, E=2, S=4, W=8`).

## File

- `src/main.asm`: avvio, loop di gioco, movimento, transizioni, mappe, schermate titolo e vittoria
- `src/maze.asm`: PRNG, hash dei semi, Eller, aperture, labirinto del mondo nella RAM della cartuccia, schermate
- `src/castle.asm`: posizioni dei castelli, interni, ingressi, stanze degli oggetti dei terreni
- `src/terrain.asm`: i nove terreni (ordine, barriere, chiazze, disegno, movimento), nomi degli oggetti
- `src/level.asm`: livello di ogni stanza (gradiente e macchie)
- `src/biome.asm`: campo dei biomi
- `src/monsters.asm`: nemici (statistiche, movimento, spada, comparsa), cuori
- `src/stats.asm`: personaggio (razze, livello, esperienza, statistiche e loro pagina, stamina, respinta, area della spada, fortuna)
- `src/ai.asm`: mappa delle distanze dal giocatore per l'inseguimento
- `src/gfx.asm`: caricamento delle tile, classi delle tile, tile delle mappe e font invertito (generati a runtime)
- `src/feature.asm`: laghi, lava, radure, ponti, alberi giganti
- `src/daynight.asm`: orologio, palette, buio e luce, coda di scritture in VRAM
- `src/items.asm`: strumenti, forzieri, massi, pozioni, pietre sacre, zaino
- `src/weapons.asm`: armi (tabella, forme del colpo, frecce), armi nei forzieri, anime lasciate dai mostri
- `src/magic.asm`: incantesimi (lancio, proiettili magici, fulmine, rovi, lupo, passo d'ombra), tomi
- `src/lights.asm`: lampioni, fuochi, luce fissa di notte
- `src/plants.asm`: piante animate e stagionali (copia delle tile nel VBlank)
- `src/tops.asm`: cime delle piante davanti alle tile speciali (tile composte negli slot 120..127)
- `src/heads.asm`: teste degli sprite alti 10 pixel (omino e nemici)
- `src/text.asm`: tutti i testi, nel banco 3 (si leggono con `PrintStr`)
- `src/enemies.asm`: pipistrello, melma, scheletro, ossi; `tools/gen_enemies.py` genera `src/enemies.inc` (sprite di nemici, icone degli oggetti, i nove boss)
- `src/boss.asm`: arena, i nove boss a tema, guardiani delle radure
- `src/tele.asm`: pietre del teletrasporto, il punto in cui si rinasce
- `src/ui.asm`: menu di pausa sopra la stanza, conferme, scelta della pietra sulla mappa, font proporzionale (banco 2)
- `src/nav.asm`: frecce verso l'obiettivo (giro di Eulero sull'albero del mondo, castelli a parte)
- `src/sound.asm`: motore audio (interruzione del timer); `tools/gen_music.py` genera `src/music.inc` (brani, effetti, tabelle)
- `src/save.asm`: salvataggio nella RAM della cartuccia
- `src/shop.asm`: run, morte, relic coin, profilo, negozio e artefatti, menu del titolo
- `tools/gen_gametiles.py`: genera `src/gametiles.inc` (forzieri, massi, ponti, acqua e lava con le rive, alberi giganti, icone)
- `tools/gen_sprites.py`: genera `src/sprites.inc` (tile base, sprite dell'omino e della mappa, font); `tools/gen_biomes.py` genera `src/biomes.inc`
- `tools/tiles.py`: lettura e scrittura dei PNG di `gfx/` (immagini singole, fotogrammi affiancati, il foglio del font)
- `tools/verify.py`: verifica **l'intero mondo**. Legge il labirinto 100×100 dalla RAM della cartuccia e controlla che fuori dai castelli sia un albero di tutte le 9.750 stanze esterne, che ogni castello sia un quadrato 5×5 connesso con due ingressi su lati diversi, che i castelli siano lontani fra loro e che il bordo del mondo sia chiuso. Poi chiama le routine di generazione della ROM su tutte le 10.000 schermate (circa 50 secondi) e controlla che i varchi coincidano fra schermate vicine e che sul confine di ogni castello il varco sia il terreno giusto (pavimento per il primo). Fuori dai castelli il pavimento deve restare tutto connesso anche senza oggetti (il terreno non chiude strade; dove c'è ghiaccio si contano le mosse vere, scivolate comprese). Davanti ai castelli di ghiaccio simula la scivolata senza ramponi partendo da ogni tile di pavimento: non si deve mai passare sul varco, e da ogni punto in cui ci si ferma sul ghiaccio si deve poter tornare sul pavimento. Controlla anche che l'ordine dei terreni sia una permutazione. Controlla anche che i bordi coincidano fra stanze vicine (acqua compresa) e che ogni stanza sia connessa con laghi, ponti e forzieri. Confronta inoltre livelli e biomi di ogni stanza con un modello di riferimento in Python, e salva le mappe in `build/levels.png` (con i castelli numerati) e `build/biomes.png`.
- `tools/explore.py`: test automatico con [PyBoy](https://github.com/Baekalfen/PyBoy). Gioca da solo attraversando le aperture e controlla che ogni varco corrisponda a un lato aperto della stanza nel labirinto del mondo, che i varchi combacino fra schermate vicine e che ogni schermata sia connessa. Il giocatore ha tutti gli oggetti dei terreni.

```bash
pip install pyboy
python3 tools/verify.py 1
python3 tools/explore.py 2 1500
```
