# Mappa del mondo (ADR-077) e isola di Atlantide (ADR-078)

Generano `data/mappa_mondo/`. Python 3 con numpy, scipy, pillow, shapely, numba.

Ingressi (cartella `geo`, non nel progetto): Natural Earth 10m da raw.githubusercontent.com/nvkelso/natural-earth-vector
(`ne_10m_land`, `ne_10m_lakes`, `ne_10m_rivers_lake_centerlines` in geojson), rilievo `elev_bump_4k.jpg` e colori
`2_no_clouds_4k.jpg` da raw.githubusercontent.com/turban/webgl-earth/master/images; `EARLY_XL.TXT` e la LukMap decodificata
(`tools/decode_lbm.py` -> `index.npy`) dall'installazione.

Ordine (cartella di lavoro `out`):

1. `maschere.py geo out` - terra, laghi, fiumi a piena risoluzione (Malta e Rodi ingrandite).
2. `fase1_regioni.py regioni_mondo.txt EARLY_XL.TXT geo out` - crescita delle regioni dai semi a mezza risoluzione.
3. `fase2_europa.py regioni_mondo.txt EARLY_XL.TXT index.npy out 2` - l'Europa dalla LukMap deformata sulla geografia reale.
4. `fase3_finale.py regioni_mondo.txt EARLY_XL.TXT out` - bitmap a 16 bit, isole, confinanti, castelli, porti, origini.
5. `genera_startpos.py regioni_mondo.txt EARLY_XL.TXT out/finale/mondo.json out/finale` - righe dello startpos e nomi.
6. `atlantide_dati.py out` - isola di Atlantide (variante della bitmap, startpos_atlantide.txt).
7. `dipingi.py geo out 1`, poi `alberi.py geo out` (plancia), `dipingi.py geo out 1 atlantide` e
   `alberi.py geo out plancia_auror_base.jpg plancia_auror.webp` (plancia con l'isola).
8. `confini_mondo.py out/finale/regioni.npy confini.bin` (e `regioni_auror.npy` -> `confini_auror.bin`).
   Dal 23/11/2026 accetta anche `regioni.webp` come ingresso e non usa piu' shapely (levigatura: interni 4 px, coste 1,5 px,
   Chaikin x3).
8b. `regioni_vista.py regioni.webp confini.bin regioni_vista.webp` (e `regioni_auror.webp confini_auror.bin
   regioni_vista_auror.webp`): bitmap con i confini interni allineati alle linee levigate, letta solo dallo shader della
   mappa (fasce dei proprietari, provincia scelta). Va rifatta ogni volta che cambiano la bitmap o i confini.
9. `etichette.py out` - punto del nome di ogni regione di terra (`label` in `mondo.json`, usato da NameLayer); poi
   `mondo.json` va ridotto alle chiavi id, index, sea, origin, label, pixels, auror prima di copiarlo in `data/mappa_mondo/`.

Le regioni (nomi, semi, attributi, guarnigioni) stanno in `regioni_mondo.txt`; la forma dell'isola in `atlantide.py`
(`SCALE` = 1,3: l'isola e' stata ingrandita del 30% in lineare il 16/11/2026; cambiandolo vanno rifatti i passi 6-9).
`anteprima.py` disegna un ritaglio delle etichette con i nomi per il controllo a vista.

## Regioni fuori Europa ridisegnate (28/11/2026, ADR-158)

Senza rifare le fasi 1-5: `ridisegna_terre.py` riparte dalla bitmap finale di `data/mappa_mondo` e rifa' solo i pixel
delle regioni TERRA (Europa, mari uniti e Atlantide restano identici), con confini naturali (pendenza, fiumi principali
di Natural Earth come argini, rumore frattale e domain warping che si spegne vicino ai fiumi).

1. `nuove_regioni.py`: le 100 regioni nuove (da quale regione nascono, nomi, capitale, semi, attributi), i semi nuovi di
   quelle che cedono territorio, i nomi cambiati e le regioni date alle fazioni (estensione nel 1000).
2. `aggiorna_definizioni.py regioni_mondo.txt` - scrive tutto questo in regioni_mondo.txt.
3. `ridisegna_terre.py regioni_mondo.txt <data/mappa_mondo> geo out` (geo: `ne_10m_rivers_lake_centerlines.geojson`,
   `elev_bump_4k.jpg`; scrive regioni*.png/.npy, mondo.json, startpos_mondo.txt, nomi_terra.cfg, anteprima.jpg).
4. passi 8 e 8b sopra (confini_mondo.py, regioni_vista.py) per le due varianti; `anteprima_nomi.py` per il controllo.
5. nel progetto: SetRegionOwner in fazioni_mondo.txt, nomi in data/province.cfg, liste di regioni (religione_dharma,
   mercenari, unita_mondo, nomi_personaggi), poi `posiziona_luoghi.py`.
6. Con `EUROPA=1` (ADR-159) `ridisegna_terre.py` rifa' anche le province europee: semi di regioni_mondo.txt, capitale e polo
   della forma di prima, velocita' corrette perche' ogni provincia tenga la sua estensione; i confinanti dell'originale
   restano tutti (con le zone di mare di mari_uniti.cfg). Va lanciato sui dati gia' aggiornati di data/mappa_mondo.
7. Dopo ogni rigenerazione: `etichette_mari.py out/regioni.npy out/mondo.json` (punto del nome di ogni zona di mare, ADR-160).

## Confini terrestri realistici e Atlantide (29/11/2026, ADR-170)

`ridisegna_terre.py` (con `EUROPA=1`) ora fa crescere le regioni contro «argini» di Natural Earth presi da
raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson (pubblico dominio): `ne_10m_rivers_lake_centerlines`
(tre fasce di scalerank), `ne_10m_admin_0_boundary_lines_land` e `ne_10m_admin_1_states_provinces_lines`. Attraversarli
costa (`WALLS`, variabili W_FIUMI1/2/3, W_STATI, W_PROVINCE), cosi' i confini si posano su fiumi, confini di stati e
suddivisioni storiche; i tratti rettilinei (paralleli, meridiani, confini col righello nei deserti) si scartano dopo aver
riunito in catene i pezzi di Natural Earth. Crescita a 16 direzioni (`crescita.grow16`), rumore a grandi scale
(`NOISE_AMP` 0,6), domain warping spento (`WARP_AMP` 0), fascia di 5 px attorno ai confini rifatta a piena risoluzione
(`RIFINITURA`). Tutte le regioni (non solo quelle europee) tengono l'estensione di prima (5 giri), chi aveva un porto tiene
la costa (seme sul punto vicino al porto), i contatti persi si riprovano con un seme per parte (`GIRI_CONTATTI`); i
confinanti dello startpos restano quelli di prima (`CONFINANTI=bitmap` aggiunge i contatti nuovi).
`confini_mondo.py`: tolleranza dei confini terra-terra 2 px (`TOL_TERRA`), i mari restano a 4.
Controllo a vista: `vista_confini.py` (pixel) e `vista_vettori.py` (polilinee di confini.bin) sulla plancia.

Atlantide: `atlantide.py` traccia tre fiumi inventati (`rivers()`, seme `RIVER_SEED` = 12) da est, ovest e nord del
territorio centrale fino al mare; a sud il confine e' il canale. `atlantide_confini.py <regioni_auror.webp> <mondo.json>
<startpos_atlantide.txt> <plancia_auror.webp> <uscita>` rifa' solo i territori dell'isola, castelli e porti dei quattro
territori esterni, origine ed etichette in mondo.json, e dipinge i fiumi sulla plancia con l'isola.
Ritocchi storici dopo la crescita (`ritocchi.py`, `RITOCCHI`): oggi Marche e Umbria dalla Toscana allo Stato della Chiesa,
che cosi' tocca Roma. Li applica ridisegna_terre; sui dati gia' generati `applica_ritocchi.py <mappa_mondo> <geo>`.
Ordine: ridisegna_terre -> atlantide_confini -> confini_mondo e regioni_vista per le due varianti -> posiziona_luoghi.

## Plancia v2 piu' dettagliata (11/12/2026, ADR-204)

Prende il posto di `dipingi.py` + `alberi.py` per la plancia (le fasi 1-9 non cambiano). Ingressi in una cartella `geo`:
`scarica_raster.py SR_HR 1080 8700` e `scarica_raster.py NE1_HR_LC 1080 8700` (righe da 72N a 55S dei raster Natural Earth 10m,
letti a strisce con richieste Range da raw.githubusercontent.com/nvkelso/natural-earth-raster, ~660 MB), e i geojson
`ne_10m_rivers_lake_centerlines`, `ne_10m_rivers_europe`, `ne_10m_lakes`, `ne_10m_lakes_europe` (natural-earth-vector).

1. `dipingi_v2.py geo <data/mappa_mondo> out mondo` -> `plancia.webp` (12960x5396, ~1,5 minuti).
2. `dipingi_v2.py geo <data/mappa_mondo> out auror` -> `plancia_auror.webp` (Atlantide: rilievo, boschi, anelli, canale e fiumi
   da `atlantide.py`).
3. `dipingi_v2.py geo <data/mappa_mondo> out dettaglio 3` -> `plancia_dettaglio.webp` (Europa e Mediterraneo, 15W-50E e
   64N-28N, a 3 volte: 7020x4971) e `dettaglio.cfg` (finestra in pixel della bitmap). Il gioco la legge nello stesso shader
   della plancia (`detail_tex`, `detail_rect`, WorldMap.detail_info). Il file `.import` accanto dice `importer="keep"`.

Le coste vengono dalla bitmap delle regioni (`regioni.webp` / `regioni_auror.webp`) levigata, quindi coincidono con i confini.
Rilievo, colori, linee d'acqua, fiumi, laghi, boschi e carta sono descritti in testa a `dipingi_v2.py`.

## Atlantide piu' realistica (11/12/2026)

`atlantide.py`: costa frastagliata (`coast`, contorno armonico + rumore frattale a due scale, `COAST_AMP`; `land_grid`
toglie isolotti sotto 30 px e laghetti), rilievo frattale («ridged») con la catena a nord, boschi e prati secchi a frattale.
Per rifare l'isola: `atlantide_costa.py <regioni_auror.webp> <mondo.json> <uscita.webp>` (nuova terra nella bitmap) ->
`atlantide_confini.py` (territori, castelli, porti, mondo.json, startpos) -> `confini_mondo.py` e `regioni_vista.py` per la
variante Auror (dal nuovo prendere solo le polilinee e i pixel dell'isola) -> `posiziona_luoghi.py` (tenere solo i luoghi
dell'isola) -> `dipingi_v2.py geo <mappa_mondo> <cartella con plancia_auror.webp> atlantide 4`, che ridipinge l'isola nella
plancia e scrive `plancia_dettaglio_auror.webp` (sezione `[dettaglio_auror]` di dettaglio.cfg; il gioco la mette nello
shader come `detail2_tex` solo nella mappa degli Auror).

## Confini realistici a mosaico e rotte commerciali (13/12/2026, ADR-210)

`confini_realistici.py <data/mappa_mondo> <geo> <uscita>` riparte dalla bitmap attuale (cambia solo pixel di terra tra regioni
di terra): suddivisioni di Natural Earth admin-1 intere dove dominano, spartiacque frattale nelle suddivisioni miste, ritocchi
`RITOCCHI` (Stato della Chiesa e Roma), contatti dello startpos garantiti. geo: `ne_10m_admin_1_states_provinces`,
`ne_10m_rivers_lake_centerlines`, `ne_10m_rivers_europe` (geojson di natural-earth-vector). Poi, per le due varianti,
`confini_mondo.py` e `regioni_vista.py`; la plancia non cambia (coste identiche). Riepilogo in `<uscita>/riepilogo.txt`.

`rotte.py <data/mappa_mondo> <rotte_storiche.json> <data/mappa_mondo/rotte.json>`: tracciati delle 9 rotte dai punti di
passaggio storici (MTW/_ia_locale/confini_rotte_2026-12-13/rotte_storiche.json), dal castello della regione di partenza al
castello di quella d'arrivo; tratti di mare a costo minimo sull'acqua; da rifare dopo ogni cambio della bitmap.

Rotte meno dritte (13/12/2026, ADR-214): `python3 rotte.py ../../data/mappa_mondo <rotte_storiche.json> ../../data/mappa_mondo/rotte.json --tieni-tappe ../../data/mappa_mondo/rotte.json` rifà le linee tenendo le tappe del transito; parametri in testa al file (RUMORE_*, CORRIDOIO*, PASSO, ADDOLCI, MEANDRO, ONDE). Serve scipy e scikit-image.
