# MEGAMAZE

Gioco per Game Boy (DMG, il primo modello) scritto in assembly SM83 con [RGBDS](https://rgbds.gbdev.io).
Muovi un omino con la croce direzionale dentro un labirinto gerarchico generato con l'algoritmo di Eller.

## Compilare

```bash
make                      # rgbasm/rgblink/rgbfix nel PATH
make RGBDS=/percorso/rgbds/   # oppure indicando la cartella di RGBDS
```

Il risultato è `megamaze.gb` (32 KB, senza MBC), da aprire con qualsiasi emulatore (SameBoy, BGB, mGBA…) o su una flash cart.

## Comandi

| Tasto | Azione |
|---|---|
| Croce | muove l'omino (tenere premuto per camminare) |
| START | mappa della regione → mappa del mondo → di nuovo il gioco |

Si parte in alto a sinistra del mondo; il traguardo (stella) è nell'ultima cella della schermata in basso a destra della regione in basso a destra.

## Architettura

### I tre livelli

| Livello | Dimensione | Cosa rappresenta una cella |
|---|---|---|
| 0, mondo | 10×10 | una regione |
| 1, regione | 10×10 | una schermata |
| 2, schermata | 9×8 | un corridoio (19×17 tile, sta nei 20×18 del Game Boy) |

Sono 10.000 schermate in tutto. Il livello 2 è 9×8 e non 10×10 perché, con muri grandi una tile, un labirinto di N celle occupa 2N+1 tile: 10×10 richiederebbe 21×21 tile, mentre lo schermo ne ha 20×18. La riga 18 contiene l'HUD.

### Niente viene salvato: tutto si rigenera

Ogni labirinto è generato da un PRNG (xorshift16) inizializzato con un **hash di (seme del mondo, livello, coordinate)**. Lo stesso pezzo di mondo si rigenera quindi sempre identico, e in RAM stanno solo tre labirinti:

- `wL0`: il mondo, generato una volta a inizio partita;
- `wL1`: la regione corrente, rigenerata quando si cambia regione;
- `wL2`: la schermata corrente, rigenerata a ogni passaggio di schermata.

Il seme del mondo nasce dal tempo che il giocatore impiega a premere START, quindi ogni partita è diversa.

### Coerenza fra livelli: le aperture

Ogni labirinto figlio è chiuso da muri, tranne sui lati dove la cella genitore è aperta: lì il bordo ha un'apertura. Due celle vicine devono metterla **nella stessa posizione**, ma vengono generate in momenti diversi e non sanno nulla l'una dell'altra.

Per questo la posizione non dipende da nessuna delle due celle ma dal **lato condiviso**. Un lato è identificato sempre dalla cella a ovest/nord più una direzione (E o S), e la posizione dell'apertura è `hash(tag, x, y) mod lunghezza_lato`. Entrambe le celle calcolano lo stesso valore in modo indipendente (`OpenBorders` in `src/maze.asm`).

La stessa regola vale a ogni livello:
- livello 0 → 1: un lato aperto fra due regioni diventa un'apertura fra due schermate di confine;
- livello 1 → 2: un lato aperto fra due schermate (anche di regioni diverse, in coordinate globali 0..99) diventa un varco nel muro di bordo.

Poiché ogni labirinto di Eller è *perfetto* (un albero di copertura), da ogni apertura si raggiungono tutte le altre. Ne segue che l'intero mondo è connesso e che il traguardo è sempre raggiungibile.

### Grafica: alberi che si sovrappongono

Le tile di sfondo del Game Boy non possono sovrapporsi, quindi l'effetto di profondità si ottiene con varianti di tile. L'albero è pensato alto 10 px, e la chioma sfora di 2 px nella tile sopra. Dopo aver disegnato il labirinto, `RenderScreen` guarda per ogni tile quella sottostante: se è un albero usa la variante con la cima della chioma in basso. Per il pavimento la variante è `T_FLOOR_OV`. Per un altro albero è `T_TREE_OV`, dove la chioma di quello sotto copre il tronco di quello sopra, e così le colonne verticali si incastrano. L'albero più in basso sta sempre davanti.

L'omino (e la stella del traguardo) usano il bit di priorità OAM: stanno dietro ai colori 1-3 dello sfondo e davanti al colore 0. Il pavimento è colore 0, che la palette mostra come grigio chiaro. Quando l'omino passa sopra un albero, la chioma che sfora gli copre le gambe.

L'omino ha 6 tile: di fronte, di spalle e di lato, ognuna in posa ferma e in passo. Il verso sinistro e il piede alternato si ottengono specchiando lo sprite. Fuori dalla stanza lo sfondo è nero, e l'HUD usa un font invertito generato a runtime.

### Algoritmo di Eller

`GenEller` costruisce il labirinto una riga alla volta e tiene in memoria solo un identificatore di insieme per colonna (10 byte):
1. unisce a caso celle adiacenti di insiemi diversi (sull'ultima riga le unisce tutte);
2. per ogni insieme apre almeno un passaggio verso il basso;
3. le celle che non scendono ricevono un insieme nuovo nella riga successiva.

Ogni cella è un byte con un bit per lato aperto (`N=1, E=2, S=4, W=8`).

## File

- `src/main.asm`: avvio, loop di gioco, movimento, transizioni, mappe, schermate titolo e vittoria
- `src/maze.asm`: PRNG, hash dei semi, Eller, aperture, generazione dei tre livelli
- `src/gfx.asm`: tile (alberi, omino), font e tile delle mappe e font invertito (generati a runtime)
- `tools/explore.py`: test automatico con [PyBoy](https://github.com/Baekalfen/PyBoy). Gioca da solo attraversando le aperture e controlla che ogni varco corrisponda a un lato aperto del livello superiore, che i varchi combacino fra schermate vicine e che ogni schermata sia connessa.

```bash
pip install pyboy
python3 tools/explore.py 2 1500
```
