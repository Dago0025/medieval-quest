class_name OriginalHud
extends Control
## Interfaccia della campagna come nell'originale (richiesta di Federico, 2026-11-09). Misure dalle schermate a 800x600:
## barra in basso alta 115, larga 800 e centrata (anche a risoluzioni maggiori l'originale la lascia di 800 al centro):
## - a sinistra `campmap/info_panel.BIF` (240x115): cinque pulsanti informativi nella fascia in alto (militare, alleanze,
##   economia, spie, famiglia reale; centrati e accostati: le immagini hanno il fondo di pietra), la carta di costruzione e
##   quella di addestramento (`button_build`/`button_trainunit`, 80x61, a misura) ai lati dello scudo della fazione posato
##   sullo scudo con le spade incrociate, e nella colonna di destra le frecce per scorrere le province (`button_ipprev`
##   20x58 sopra, `button_ipnext` 20x57 sotto: insieme formano la colonna, 58 + 57 = 115). Misure dei riquadri ricavate dai
##   pixel di info_panel (fascia alta x 6-219, y 3-36; fascia bassa y 38-111; scudo 95-129 x 60-99);
## - al centro il pannello di rassegna su pergamena (edifici della provincia, unita' dell'esercito, messaggi);
## - a destra `campmap/status_panel.BIF` (115x115): tesoreria, anno e il pulsante di fine anno (`buttons/button_season.BIF`).
## In alto a sinistra la minimappa con il trapezio rosso della visuale (manuale p11). Tutto e' disegnato a 800x600 e scalato
## di `ui_scale` (altezza dello schermo / 720, tra 1 e 2), con filtro lineare. Solo disegno: i comandi escono come segnali.

signal end_year_pressed
signal info_pressed(index: int)          ## 0 militare, 1 alleanze, 2 economia, 3 spie, 4 famiglia reale
signal build_pressed
signal train_pressed
signal cycle_province(step: int)
signal minimap_pressed(world: Vector2)
signal card_pressed(index: int)          ## clic (senza trascinare) su una voce del pannello di rassegna
signal card_info(index: int)             ## clic destro su una voce: la scheda
## Trascinamento di una carta dal pannello di rassegna (richiesta di Federico, 2026-11-10: separare truppe e navi sulla
## mappa): inizio, movimento e rilascio; la posizione la legge chi ascolta (mouse nel viewport).
signal card_drag_started(index: int)
signal card_drag_moved(index: int)
signal card_drag_released(index: int)
const REVIEW_CARD_GROUP := "mq_carte_rassegna"   ## voci del pannello di rassegna (review_card_at)

const CARD_DRAG_THRESHOLD := 6.0
signal details_pressed
signal action_pressed(id: String)        ## comando dell'esercito scelto, dalla riga dei pulsanti del pannello di rassegna (ADR-035)
signal dismiss_pressed                   ## «Congeda»: sciogliere le unita' scelte nel pannello di rassegna (ADR-031)
signal proposals_pressed
signal shield_pressed                    ## clic sullo stemma della fazione: il menu delle opzioni della mappa
signal sites_pressed                     ## clic sulla bussola della minimappa: i medaglioni di tutti i luoghi scoperti
signal help_pressed                      ## clic su «H: comandi e tasti» sotto le carte: la finestra dei comandi
signal rulers_pressed                    ## veste moderna: la sala dei regnanti (prima pulsante in alto a destra)
signal menu_pressed                      ## veste moderna: il menu di gioco (prima pulsante in alto a destra)
signal news_pressed(index: int)           ## veste moderna: clic su una carta delle «Novità del turno» (ADR-168)
signal news_dismissed(index: int)         ## × su una carta delle novità
signal news_cleared                       ## «Segna come lette»
signal report_pressed                     ## veste moderna: campanella senza proposte, l'ultimo resoconto dell'anno

const BAR_W := 800.0
const BAR_H := 115.0
const LEFT_W := 240.0
const RIGHT_W := 115.0
const MINI_W_EUROPE := 176.0
const MINI_H_EUROPE := 134.0
## Dimensioni della minimappa: 176x134 sulla mappa d'Europa, larga e bassa sulla mappa del mondo (ADR-077).
static var MINI_W := MINI_W_EUROPE
static var MINI_H := MINI_H_EUROPE


## Proporzioni della minimappa: `aspect` = larghezza / altezza della mappa (0 = mappa d'Europa, 176x134).
## Colore di una zona di mare nella minimappa: scuro se non vista, schiarito se vista, azzurrato con flotte proprie.
static func sea_color(seen: bool, own_fleet: bool) -> Color:
	if own_fleet:
		return SEA_OWN_FLEET
	return SEA.lightened(0.12) if seen else SEA


## Zone di mare (id maiuscolo -> true) dove la fazione ha almeno una flotta con navi.
static func own_fleet_seas(state: GameState, faction_id: String) -> Dictionary:
	var out := {}
	if state == null:
		return out
	var me := SimUtil.norm(faction_id)
	for a in state.armies:
		if a.is_fleet and a.faction == me and not a.stacks.is_empty():
			out[a.region] = true
	return out


static func set_minimap_aspect(aspect: float) -> void:
	if aspect <= 0.0:
		MINI_W = MINI_W_EUROPE
		MINI_H = MINI_H_EUROPE
	else:
		MINI_W = 256.0
		MINI_H = roundf(256.0 / aspect)
const MINI_FRAME := 6.0
const INFO_X := 6.0 + (213.0 - 5.0 * 35.0) / 2.0   ## primo pulsante informativo: i cinque centrati nella fascia alta (213)
## Con la veste nuova i cinque medaglioni non si toccano: tra l'uno e l'altro c'e' questo spazio (richiesta di Federico
## dell'11/11); restano centrati nella fascia alta. Nella barra dell'originale stanno accostati, negli incavi della pietra.
const INFO_GAP_NEW := 6.0
const BUILD_POS := Vector2(6, 44)                 ## carta di costruzione 80x61 nella fascia bassa, a sinistra dello scudo
const TRAIN_POS := Vector2(139, 44)               ## carta di addestramento, a destra dello scudo
const CARD_SIZE := Vector2(80, 61)
const CARD_INNER := Rect2(12, 3, 55, 52)          ## riquadro della carta (nero nell'originale), dove va l'icona della prima voce in coda
const SHIELD_RECT := Rect2(95, 60, 34, 38)        ## lo scudo di metallo di info_panel, su cui si posa quello della fazione
const MINI_SIDE := 18.0                   ## la barra verticale a destra della minimappa (pulsante del menu automatico)
const INFO_BUTTONS := ["military", "alliance", "economy", "spy", "heirs"]
const INFO_TIPS := ["Militare: classifica delle fazioni, province e forze (G)", "Alleanze e diplomazia (D)",
	"Economia: proventi delle province nel dettaglio (F1)", "Spie e messaggi: registro degli eventi dell'anno", "Famiglia reale: la corte (C)"]
const INK := Color("2e2013")
const PLATE_TEXT := Color("2e2013")
const SEA := Color("27343c")
const LAND := Color("5a5d5f")
## Mare con flotte del giocatore nella minimappa: un poco piu' azzurro del mare visto (richiesta di Federico del 18/11/2026).
const SEA_OWN_FLEET := Color("2f5266")
const VIEW := Color(0.95, 0.12, 0.1)
## Veste nuova (richiesta di Federico, 2026-11-11, ADR-027): legno scuro, ottone e pergamena disegnati a codice al posto
## della pietra grigia di info_panel/status_panel. Stessa geometria e stessi comandi; restano dell'originale le carte di
## costruzione e addestramento, lo stemma e tutte le immagini del pannello di rassegna. Medaglioni dei pulsanti
## informativi, disegni delle due carte, frecce e pennacchi dei comandanti sono dipinti (ADR-038 e 040,
## `painted_texture`); se i file mancano tornano quelli dell'originale.
## La barra e' piu' grande (scala = altezza / 600 invece di / 720). `veste_nuova = false` riporta la barra dell'originale.
static var veste_nuova := true
## Veste moderna (ADR-161, variante B scelta da Federico il 29/11/2026): meno elementi fissi possibile. Restano fissi solo
## il gruppo in alto a sinistra (minimappa, tesoro e anno, medaglioni, regnanti, menu, carte di costruzione e
## addestramento, frecce delle province) e il pulsante di fine anno in basso a destra; il pannello di rassegna diventa una
## striscia in basso al centro che compare solo quando c'e' qualcosa di scelto. Stessi segnali, stessi metodi, stessi
## comandi: la plancia, le pedine e il trascinamento non cambiano. false = barra in basso della veste nuova.
static var moderna := true
const MOD_CLUSTER_W := 232.0             ## larghezza del gruppo in alto a sinistra (unita' della barra, scalate)
const MOD_NEWS_MAX := 5                   ## carte delle «Novità del turno» mostrate sotto il gruppo (le altre: «+N»)
const MOD_NEWS_THUMB := Vector2(40, 29)   ## miniatura dell'evento nella carta
const MOD_NEWS_ROSE := 44.0               ## rosa dei venti in basso a sinistra dell'ultima carta delle novita' (09/12/2026)
const NEWS_VEIL := 0.8                    ## marrone sopra l'immagine sfocata delle carte delle novita' (prova del 09/12/2026)
const NEWS_VEIL_HOVER := 0.86
const MOD_NEWS_GAP := 5.0                 ## spazio tra il gruppo e le novità
const MOD_MINI_W := 220.0                ## larghezza della minimappa dentro il gruppo
const MOD_MINI_ROSE := 60.0             ## lato della rosa dei venti nell'angolo del pannello della minimappa (veste Galleria, 08/12/2026)
const MOD_MINI_RADIUS := 5               ## angoli della minimappa, in sintonia con il legno del gruppo (raggio 7, 08/12/2026)
const MOD_STRIP := Vector2(684, 174)     ## striscia della selezione in basso al centro: larghezza e altezza massima
const MOD_UNIT_CARD := Vector2(52, 68)   ## carta di un'unita' nella striscia, chiara (ADR-165: 94x122 a 1080 righe)
const MOD_CARD_OVERLAP := 7.0            ## le carte di una fila si sovrappongono un poco: 10 per fila, 2 file
const MOD_STRIP_BODY_MAX := 142.0        ## altezza massima delle carte (due file), oltre si scorre
const MOD_ACTIONS_W := 74.0              ## colonna dei comandi a destra della striscia
const MOD_ACTIONS_ROWS := 6               ## comandi per colonna: oltre si apre un'altra colonna (04/12/2026, uscivano dalla finestra)
const MOD_STRIP_ROSE := 44.0             ## rosa dei venti nell'angolo in basso a destra della striscia (10/12/2026)
const END_ROSE := 30.0                   ## rosa dei venti nell'angolo in basso a destra di «Fine anno» (08/12/2026)
const MOD_END := Vector2(131, 31)        ## pulsante di fine anno in basso a destra (236x56 a 1080 righe, come la tavola)
const MOD_MARGIN := 9.0                  ## distanza dai bordi della finestra
const MOD_ICON := Vector2(24, 24)        ## pulsanti quadrati del gruppo (44x44 a 1080 righe)
const MOD_BAR_ICON := Vector2(34, 34)    ## pulsanti a icona piena della barra laterale (12/12/2026: in colonna, piu' grandi)
const MOD_SIDE_GAP := 5.0                ## spazio tra la barra laterale e il gruppo della minimappa
const SIDE_STATE_FILE := "user://interfaccia.cfg"   ## barra laterale aperta o chiusa, ricordata tra una partita e l'altra
const MOD_MEDAL := Vector2(21, 20)       ## medaglione dipinto dentro il pulsante quadrato (38x36)
const MOD_GLYPH := 12.5                  ## icone disegnate (corona, campana, menu) dentro il pulsante (20x20)
const MOD_ZOOM := Vector2(18, 18)        ## pulsanti + e - sulla minimappa (32x32)
const SCALE_BASE_NEW := 600.0
const SCALE_BASE_ORIGINAL := 720.0
const WOOD_TOP := Color("5a3e26")
const WOOD_BOTTOM := Color("2e1e12")
const WOOD_DARK := Color("2a1b10")
const BRASS := Color("d9b354")
const BRASS_DARK := Color("8a6a2a")
const IRON := Color("3a3a38")
const OUTLINE := Color("120b06")
const SEAL_RED := Color("7a1e16")
const SEAL_RED_HOVER := Color("96281d")
const COMPASS_NORTH := Color("b3352a")
const HELP_HINT_FONT := 7                   ## «H: comandi e tasti» sotto le carte (a misura 800x115)
const HELP_HINT_LIGHT := Color("e8d6a0")    ## pergamena chiara sul legno della veste nuova
## Bussola dei luoghi leggendari nell'angolo in basso a sinistra della minimappa (richiesta di Federico del 26/11/2026).
const COMPASS := Vector2(26, 26)   ## bussola dei luoghi senza anello (28/11/2026): piu' grande, prima 20
## Texture ripetibili della veste nuova (facoltative): `legno.webp` e `pergamena.webp`. Se mancano restano le tinte piatte.
## Si rigenerano con tools/genera_texture_base.py o si sostituiscono con tools/prepara_texture.py (immagini dipinte).
const SKIN_DIR := "res://assets/ui/veste/"
## Cornice della barra nella veste nuova (richiesta di Federico dell'11/11): il legno sporge di BAR_PAD attorno ai
## controlli (che restano alla geometria dell'originale), ha gli angoli stondati e sta staccato dal fondo di BAR_GAP.
const BAR_PAD := 7.0
const BAR_GAP := 8.0
const BAR_RADIUS := 10
const BADGE_SIZE := Vector2(11, 24)      ## pennacchio del comandante sulle carte (originale 14x31)
const UPGRADE_ICON_SIZE := Vector2(12, 12)   ## scudo e spada dei potenziamenti sulle carte (assets/icone, SVG nitidi)
const UPGRADE_EMBLEM_SIZE := Vector2(16, 16)  ## emblema unico dei potenziamenti: bordo dello scudo = armatura, spada = armi
const UPGRADE_EMBLEM_SWORD_DOWN := true        ## spada con la punta in basso (false: punta in alto)
const SMALL_BUTTON_FONT := 8                 ## comandi dell'esercito, «Congeda», «Dettagli», «Proposte» (10 prima)
const UNIT_NUMBER_SIZE := 9                  ## numero dei soldati sulle carte delle unita' (11 prima: un 20% piu' piccolo)
const SIDE_ICON := Vector2(76, 57)       ## icona a fianco della rassegna (le icone degli edifici sono 4:3)
const BADGE_SIZE_NEW := Vector2(14, 31)  ## pennacchio dipinto (veste nuova): alla misura dell'originale, lo stendardo e' piu' corto
const ARROW_HEAD := Vector2(13, 42)      ## punta di freccia dipinta dentro il tassello di legno 20x58 (veste nuova)
const NEW_CARD_WELL := Rect2(9, 2, 62, 57)   ## riquadro con la cornice d'ottone dentro la carta 80x61 (veste nuova)

var ui_scale := 1.0
var _bar: Control
var _minimap: Control
var _help_hint: Label
var _compass: Control
var _compass_on := false
var _compass_hover := false
var _mini_rect: TextureRect
var _mini_quad := PackedVector2Array()
var _mini_overlay: Control
var _map_size := Vector2(2048, 1536)
var _treasury: Label
var _year: Label
var _end_button: TextureButton
var _end_label: Label
var _shield: TextureRect
var _build_card: TextureRect            ## icona della prima voce in coda (nel riquadro nero della carta)
var _train_card: TextureRect
var _build_frame: TextureRect           ## la carta dell'originale (button_build / button_trainunit) a misura
var _train_frame: TextureRect
var _review_title: Label
var _review_flow: Container            ## gruppo di immagini in costruzione (l'ultimo aperto)
var _review_side_flow: HFlowContainer   ## fila dei gruppi affiancati (le armate nel castello), creata al primo gruppo
const SIDE_GROUP_ROW := 8               ## voci per riga in un gruppo affiancato, oltre va a capo
## Carte del castello scelto (accanto alla sua icona) e delle armate nel pannello di rassegna, a griglia di
## ARMY_COLUMNS colonne. Commenti ricostruiti il 25/11/2026 dalla build esportata: gli originali sono andati persi.
const CASTLE_CARD := Vector2(30, 30)
## Carte delle armate: piu' piccole delle 56x41 di prima, in una griglia di colonne fisse cosi' le righe restano
## allineate.
const ARMY_COLUMNS := 10
const ARMY_CARD := Vector2(38, 38)
var _review_box: VBoxContainer          ## i gruppi del pannello di rassegna, uno sotto l'altro
var _review_scroll: ScrollContainer
var _review_text: Label
var _details_button: Button
var _dismiss_button: Button
var _actions_box: Container             ## comandi dell'esercito scelto, prima di «Congeda» (griglia nella veste moderna)
var _actions_extra := 0.0               ## larghezza in piu' della striscia per le colonne di comandi oltre la prima
var _strip_panel: Control                ## pannello della striscia (veste moderna): misura secondo il contenuto
var _strip_size := MOD_STRIP
var _strip_hint: Label                   ## «Esc per chiudere · trascina...» nell'intestazione della striscia
var _group_chips: HBoxContainer          ## pillole dei gruppi (armata, guarnigione...) di un castello scelto
var _group_grids: Array = []
var _group_pick := 0
var _group_title := ""
var _cmd_status: Label
var _strip_compact := false              ## striscia senza carte (agente, castello vuoto): larga quanto il contenuto
var _side_frame: PanelContainer         ## cornice dell'icona a fianco della rassegna (il castello scelto)
var _side_icon: TextureRect
var _side_head: HBoxContainer           ## nome in grassetto e nota, sopra le voci
var _side_name: Label
var _side_note: Label
var _proposals_button: Button
var _info_buttons: Array[TextureButton] = []
var _card_press := -1                    ## voce premuta col tasto sinistro (-1 = nessuna)
var _card_press_pos := Vector2.ZERO
var _card_dragging := false
## Veste moderna
var _cluster: Control                    ## gruppo in alto a sinistra (scalato)
var _side: Control                       ## barra laterale a sinistra con i pulsanti a icona (scalata, 12/12/2026)
var _side_box: VBoxContainer             ## pannello dei pulsanti e linguetta per chiudere/aprire
var _side_panel: PanelContainer
var _side_close: Button
var _side_open_tab: Button
var _cluster_panel: PanelContainer
var _news: VBoxContainer                 ## veste moderna: «Novità del turno» sotto il gruppo (ADR-168)
var _mini_slot: Control
var _summary: Label                      ## stato della guerra e della vittoria quando non c'e' niente di scelto
var _proposals_cluster: Button
var _strip: Control                      ## striscia della selezione (scalata), visibile solo con una scelta
var _end_root: Control                   ## fine anno in basso a destra (scalato)
var _balance: Label                      ## saldo dell'anno sotto il tesoro
var _treasury_unit: Label                ## «denari», piu' piccolo accanto alla cifra (tavola approvata)
var _hint_row: HBoxContainer
var _bell: Button                        ## notifiche e proposte, con il numero
var _bell_badge: Label
var _bell_count := 0
var _hint: Button                        ## «Clic su una pedina o una regione...»: sparisce alla prima scelta
var _cmd_box: HBoxContainer              ## comandante dell'armata scelta nella striscia (ritratto, nome, stelle)
var _cmd_portrait: Control
var _cmd_name: Label
var _cmd_stars: Label
var _cmd_lines: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	if moderna:
		_build_modern()
		return
	_build_bar()
	_build_minimap()


## Altezza in pixel dello schermo occupata dalla barra (per spostare sopra di essa pannelli e scritte).
func bar_height() -> float:
	if moderna:
		return (MOD_STRIP.y + 2.0 * MOD_MARGIN) * ui_scale   # i pannelli restano sopra la zona della striscia (altezza massima)
	return (BAR_H + 2.0 * _pad() + _gap()) * ui_scale


func _pad() -> float:
	return BAR_PAD if veste_nuova else 0.0


func _gap() -> float:
	return BAR_GAP if veste_nuova else 0.0


func layout(view: Vector2) -> void:
	ui_scale = scale_for(view.y)
	if moderna:
		_layout_modern(view)
		return
	if _bar != null:
		_bar.scale = Vector2(ui_scale, ui_scale)
		_bar.position = Vector2(roundf((view.x - BAR_W * ui_scale) / 2.0), view.y - (BAR_H + _pad() + _gap()) * ui_scale)
	if _minimap != null:
		_minimap.scale = Vector2(ui_scale, ui_scale)
		_minimap.position = Vector2.ZERO


## Scala della barra per un'altezza di schermo: la veste nuova e' disegnata piu' grande (a 1600x900 la barra e' 1200x172).
static func scale_for(view_height: float) -> float:
	if veste_nuova:
		return clampf(view_height / SCALE_BASE_NEW, 1.0, 2.2)
	return clampf(view_height / SCALE_BASE_ORIGINAL, 1.0, 2.0)


# --- dati dal gioco --------------------------------------------------------------------------------------------------


func set_status(treasury: int, year: int, treasury_tip: String, year_tip: String, game_over: bool, end_tip: String) -> void:
	_treasury.text = (CampaignUiText.thousands(treasury) if moderna else Lang.t("%d denari") % treasury)
	var money_ink := PLATE_TEXT
	if moderna:
		money_ink = Color("ff9c8a") if treasury < 0 else UiTheme.GOLD
	elif treasury < 0:
		money_ink = Color("8a1c12")
	_treasury.add_theme_color_override("font_color", money_ink)
	_treasury.tooltip_text = treasury_tip
	_year.text = (Lang.t("A.D. %d") if moderna else Lang.t("AD %d")) % year
	_year.tooltip_text = year_tip
	_end_button.disabled = game_over
	_end_button.tooltip_text = end_tip
	_end_label.modulate = Color(1, 1, 1, 0.45) if game_over else Color.WHITE


func set_shield(tex: Texture2D) -> void:
	_shield.texture = tex


## Carte della barra: `build_tex`/`train_tex` = icona della prima voce in coda, oppure null (o l'immagine stessa della carta)
## per la carta dell'originale con il suo disegno.
func set_cards(build_tex: Texture2D, build_tip: String, train_tex: Texture2D, train_tip: String) -> void:
	_set_card(_build_card, _build_frame, build_tex, build_tip)
	_set_card(_train_card, _train_frame, train_tex, train_tip)


func _set_card(icon: TextureRect, frame: TextureRect, tex: Texture2D, tip: String) -> void:
	var well := icon.get_parent() as Control
	if veste_nuova:
		# cornice d'ottone al posto della pietra: dentro c'e' il disegno dell'originale (ritagliato dalla sua carta) oppure
		# l'icona della prima voce in coda
		var original: Texture2D = frame.get_meta("carta", null) if frame != null else null
		var art: Texture2D = frame.get_meta("disegno", null) if frame != null else null
		var own := tex == null or tex == original
		icon.texture = art if own else tex
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if own else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		well.visible = true
		icon.tooltip_text = tip
		if frame != null:
			frame.tooltip_text = tip
		return
	var no_frame := frame == null or frame.texture == null
	var own := tex == null or (not no_frame and tex == frame.texture)
	icon.texture = tex if no_frame or not own else null
	well.visible = no_frame or not own
	icon.tooltip_text = tip
	if frame != null:
		frame.tooltip_text = tip


func set_proposals(count: int) -> void:
	_proposals_button.visible = count > 0 and not moderna
	_proposals_button.text = Lang.t("Proposte (%d)") % count
	if _proposals_cluster != null:
		_proposals_cluster.visible = count > 0
		_proposals_cluster.text = Lang.t("Proposte (%d)") % count
	_bell_count = count
	if _bell_badge != null:
		_bell_badge.text = str(count)
		_bell_badge.visible = count > 0
		_bell.tooltip_text = (Lang.t("Proposte (%d)") % count + " · " if count > 0 else "") + (Lang.t("Notifiche: le proposte delle altre fazioni e il resoconto dell'anno") if moderna else Lang.t("Notifiche: le proposte delle altre fazioni e i messaggi dell'anno"))


## Pannello di rassegna: titolo, immagini (Texture2D, con suggerimento e didascalia) o, senza immagini, righe di testo.
## `details` mostra il pulsante che apre la pergamena informativa. Una voce {"intestazione": testo} apre un gruppo nuovo, su
## una riga sua, con l'etichetta a sinistra; con "evidenzia" il gruppo ha un fondo scuro (la coda di produzione, separata
## dagli edifici costruiti: richiesta di Federico del 2026-11-10). Gli indici dei clic restano quelli di `items`.
## `side` (richiesta di Federico dell'11/11/2026, il castello scelto): {"immagine", "nome", "nota", "suggerimento"} mette
## l'icona a sinistra, il nome in grassetto e la nota sopra le voci, che cosi' stanno accanto all'icona.
## `columns` > 0: la prima fila di voci e' una griglia di `columns` colonne invece di andare a capo da sola.
func show_review(title: String, items: Array, lines: PackedStringArray, details: bool, side: Dictionary = {}, columns: int = 0) -> void:
	_review_title.text = title
	_review_title.visible = title != ""
	var side_tex: Texture2D = side.get("immagine")
	_side_icon.texture = side_tex
	_side_icon.visible = side_tex != null
	_side_frame.visible = side_tex != null
	_side_frame.tooltip_text = str(side.get("suggerimento", ""))
	_side_head.visible = not side.is_empty()
	_side_name.text = str(side.get("nome", ""))
	_side_name.tooltip_text = str(side.get("suggerimento", ""))
	_side_note.text = str(side.get("nota", ""))
	_side_note.tooltip_text = str(side.get("suggerimento_nota", ""))
	for c in _review_box.get_children():
		_review_box.remove_child(c)   # subito: la misura della striscia non deve contare le voci di prima
		c.queue_free()
	_review_side_flow = null
	if moderna:
		_reset_group_chips(title)
	_review_flow = _review_group("", false, "", columns)
	var first_flow := _review_flow
	for i in items.size():
		var item: Dictionary = items[i]
		if item.has("intestazione"):
			if moderna and bool(item.get("affianca", false)):
				_review_flow = _strip_group(str(item["intestazione"]), str(item.get("suggerimento", "")), i, items)
				continue
			if bool(item.get("affianca", false)):
				# quante voci ha il gruppo (fino alla prossima intestazione) e quanto sono larghe: serve per mandarlo a capo
				var count := 0
				var width := 38.0
				for j in range(i + 1, items.size()):
					var next: Dictionary = items[j]
					if next.has("intestazione"):
						break
					var next_size: Vector2 = next.get("misura", Vector2(56, 41))
					width = next_size.x
					count += 1
				_review_flow = _review_side_group(str(item["intestazione"]), str(item.get("suggerimento", "")), count, width)
			else:
				_review_flow = _review_group(str(item["intestazione"]), bool(item.get("evidenzia", false)), str(item.get("suggerimento", "")))
			continue
		_review_flow.add_child(_review_item(item, i))
	# senza voci nella prima fila (solo gruppi con intestazione) la fila vuota non occupa spazio
	first_flow.get_parent().visible = first_flow.get_child_count() > 0 or items.is_empty()
	_review_scroll.visible = not items.is_empty()
	_review_scroll.scroll_vertical = 0
	_review_text.text = "\n".join(lines)
	_review_text.visible = items.is_empty() and not lines.is_empty()
	_details_button.visible = details
	if moderna:
		_fit_actions()
		# niente di scelto: la striscia sparisce e le righe (guerre, vittoria, avvisi) vanno sotto il gruppo in alto
		var chosen := title != "" or not items.is_empty() or not side.is_empty()
		_strip.visible = chosen
		if chosen and _hint != null:
			_hint.visible = false   # il suggerimento serve finche' non si e' scelto qualcosa
		_summary.text = "" if chosen else "\n".join(lines)
		_summary.visible = _summary.text != ""
		_finish_group_chips()
		_strip_compact = true
		for it in items:
			if (it as Dictionary).has("armi") or (it as Dictionary).has("armatura"):
				_strip_compact = false
				break
		_fit_strip()


## Comandi dell'esercito scelto, in fila prima di «Congeda» (ADR-035: la pergamena dell'esercito non c'e' piu', i suoi
## comandi stanno qui): ogni voce {"id", "testo", "suggerimento", "attivo"}; il clic emette `action_pressed(id)`.
func set_actions(actions: Array) -> void:
	for c in _actions_box.get_children():
		if c == _dismiss_button or c == _details_button:
			continue   # veste moderna: «Congeda» e «Dettagli» stanno nella stessa griglia, in fondo
		_actions_box.remove_child(c)
		c.queue_free()
	for item in actions:
		var a: Dictionary = item
		var b := _action_button(str(a.get("testo", "")), str(a.get("id", ""))) if moderna else _small_button(str(a.get("testo", "")))
		b.tooltip_text = str(a.get("suggerimento", ""))
		b.disabled = not bool(a.get("attivo", true))
		b.mouse_default_cursor_shape = Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
		b.pressed.connect(func() -> void: action_pressed.emit(str(a.get("id", ""))))
		_actions_box.add_child(b)
	if moderna:
		_fit_actions()
		_fit_strip()


## Veste moderna: i comandi stanno in colonne di al piu' MOD_ACTIONS_ROWS, «Congeda» e «Dettagli» in fondo; ogni colonna
## in piu' allarga la striscia, cosi' con poche carte e molti comandi nulla esce dalla finestra.
func _fit_actions() -> void:
	var grid := _actions_box as GridContainer
	if grid == null:
		return
	for b in [_dismiss_button, _details_button]:
		if b != null and b.get_parent() == grid:
			grid.move_child(b, grid.get_child_count() - 1)
	var shown := 0
	for c in grid.get_children():
		if (c as Control).visible:
			shown += 1
	grid.columns = maxi(1, ceili(float(shown) / float(MOD_ACTIONS_ROWS)))
	_actions_extra = float(grid.columns - 1) * (MOD_ACTIONS_W + 3.0)


## Numero di colonne dei comandi (veste moderna), per i test.
func action_columns() -> int:
	var grid := _actions_box as GridContainer
	return grid.columns if grid != null else 1


## Pulsante «Congeda» accanto a «Dettagli»: visibile per un esercito o una flotta propri, acceso con delle unita' scelte.
func set_dismiss(shown: bool, enabled: bool = false, text: String = Lang.t("Congeda"), tip: String = "") -> void:
	if _strip_hint != null:
		_strip_hint.text = Lang.t("Esc per chiudere · trascina una carta sulla mappa per separarla") if shown else Lang.t("Esc per chiudere")
	_dismiss_button.visible = shown
	_dismiss_button.disabled = not enabled
	_dismiss_button.text = text
	_dismiss_button.tooltip_text = tip
	_dismiss_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	var icon := _dismiss_button.get_node_or_null("Icona") as Control
	if icon != null:
		icon.queue_redraw()
	if moderna:
		_fit_actions()
		_fit_strip()


func set_minimap(img: Image, map_size: Vector2) -> void:
	_map_size = map_size
	_mini_rect.texture = ImageTexture.create_from_image(img)
	_cluster_backdrop(_mini_rect.texture)


## Fondo del pannello della minimappa (Federico, 11/12/2026): il legno di prima, velato sopra l'immagine sfocata della
## minimappa come le carte delle novita' e le finestre (UiTheme.window_blur).
func _cluster_backdrop(tex: Texture2D) -> void:
	if not moderna or _cluster_panel == null:
		return
	var flat := UiTheme.wood_box(7, 5)
	if tex == null or not UiTheme.window_blur:
		_cluster_panel.add_theme_stylebox_override("panel", flat)
		return
	flat.bg_color.a = NEWS_VEIL
	var g := GalleriaBox.new()
	g.corners = false
	g.base = flat
	g.backdrop = UiTheme.blurred(tex)
	g.backdrop_zoom = 1.3
	g.backdrop_radius = 7.0
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		g.set_content_margin(side, flat.get_content_margin(side))
	_cluster_panel.add_theme_stylebox_override("panel", g)


## Trapezio della visuale in coordinate della mappa (pixel della bitmap).
func set_view_quad(world_points: PackedVector2Array) -> void:
	_mini_quad = PackedVector2Array()
	for p in world_points:
		_mini_quad.append(Vector2(p.x / _map_size.x * MINI_W, p.y / _map_size.y * MINI_H))
	if _mini_overlay != null:
		_mini_overlay.queue_redraw()


# --- costruzione -------------------------------------------------------------------------------------------------


## Bordo sinistro del pulsante informativo `index` (0-4) nelle coordinate della barra, secondo la veste.
static func info_x(index: int) -> float:
	var gap := INFO_GAP_NEW if veste_nuova else 0.0
	return 6.0 + (213.0 - 5.0 * 35.0 - 4.0 * gap) / 2.0 + (35.0 + gap) * float(index)


func _tex(path: String, frame: int = 1) -> Texture2D:
	return AssetLibrary.texture(path, frame) if AssetLibrary.is_available() else null


## Il solo medaglione rotondo di un pulsante informativo: fuori dal cerchio trasparente, cosi' la pietra di info_panel
## resta continua tra un pulsante e l'altro (le immagini hanno un fondo scuro rettangolare che non combacia).
static func _round(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null or img.is_empty():
		return tex
	img = img.duplicate()
	img.convert(Image.FORMAT_RGBA8)
	var center := Vector2(img.get_width() / 2.0, img.get_height() / 2.0 - 0.5)
	var radius := minf(img.get_width(), img.get_height()) / 2.0
	for y in img.get_height():
		for x in img.get_width():
			var d := Vector2(x + 0.5, y + 0.5).distance_to(center)
			if d > radius:
				var c := img.get_pixel(x, y)
				c.a = clampf(radius + 1.0 - d, 0.0, 1.0) * c.a
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _build_bar() -> void:
	_bar = Control.new()
	_bar.theme = UiTheme.crisp_theme()   # la barra e' scalata: caratteri nitidi a ogni misura
	_bar.size = Vector2(BAR_W, BAR_H)
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_bar.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # immagini dipinte e rifatte piu' grandi della misura
	add_child(_bar)
	if veste_nuova:
		# corpo di legno piu' largo dei controlli, stondato (i figli sono ritagliati sulla sua forma). Senza ombra (Federico,
		# 28/11/2026): il ritaglio dei figli segue anche l'alfa dell'ombra, e il legno vi compariva come un margine
		# semitrasparente e ombreggiato attorno all'orlo
		var outer := Vector2(BAR_W, BAR_H) + Vector2(BAR_PAD, BAR_PAD) * 2.0
		var body := Panel.new()
		body.position = -Vector2(BAR_PAD, BAR_PAD)
		body.size = outer
		body.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		body.mouse_filter = Control.MOUSE_FILTER_STOP
		var body_style := StyleBoxFlat.new()
		body_style.bg_color = WOOD_DARK
		body_style.set_corner_radius_all(BAR_RADIUS)
		body.add_theme_stylebox_override("panel", body_style)
		_bar.add_child(body)
		body.add_child(_wood(outer))
		var chrome := Control.new()
		chrome.size = outer
		chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chrome.draw.connect(_draw_bar_chrome.bind(chrome))
		body.add_child(chrome)
		var rim := Panel.new()   # orlo d'ottone stondato sopra il legno
		rim.position = body.position
		rim.size = outer
		rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rim_style := StyleBoxFlat.new()
		rim_style.draw_center = false
		rim_style.border_color = BRASS
		rim_style.set_border_width_all(1)   # orlo sottile (Federico, 11/11)
		rim_style.set_corner_radius_all(BAR_RADIUS)
		rim.add_theme_stylebox_override("panel", rim_style)
		_bar.add_child(rim)
	# --- sinistra: info_panel ---
	var left := TextureRect.new()
	left.texture = null if veste_nuova else _tex("campmap/info_panel.BIF")
	left.size = Vector2(LEFT_W, BAR_H)
	left.stretch_mode = TextureRect.STRETCH_SCALE
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(left)
	if left.texture == null and not veste_nuova:
		left.add_child(_flat_panel(Vector2(LEFT_W, BAR_H)))
	for i in INFO_BUTTONS.size():
		var b := TextureButton.new()
		var name := str(INFO_BUTTONS[i])
		var painted := medallion_texture(name) if veste_nuova else null
		if painted != null:
			b.texture_normal = painted
			b.texture_hover = medallion_texture(name, "_sopra")
			b.texture_pressed = medallion_texture(name, "_premuto")
			b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		else:
			b.texture_normal = _round(_tex("campmap/buttons/button_%s.BIF" % name, 1))
			b.texture_pressed = _round(_tex("campmap/buttons/button_%s.BIF" % name, 2))
			b.texture_hover = b.texture_pressed
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_SCALE
		b.position = Vector2(info_x(i), 3.0)
		b.size = Vector2(35, 33)
		b.tooltip_text = Lang.t(str(INFO_TIPS[i]))
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(func() -> void: info_pressed.emit(i))
		_bar.add_child(b)
		_info_buttons.append(b)
	_build_card = _card(BUILD_POS, "campmap/buttons/button_build.BIF", Lang.t("Costruzione: apre la pergamena di costruzione della provincia scelta"))
	_build_card.gui_input.connect(_on_card_input.bind("build"))
	_train_card = _card(TRAIN_POS, "campmap/buttons/button_trainunit.BIF", Lang.t("Addestramento: apre la pergamena di addestramento della provincia scelta"))
	_train_card.gui_input.connect(_on_card_input.bind("train"))
	# «H: comandi e tasti» in piccolo sotto le due carte (richiesta di Federico del 27/11/2026); il clic apre la finestra
	_help_hint = Label.new()
	_help_hint.text = Lang.t("H: comandi e tasti")
	_help_hint.position = Vector2(BUILD_POS.x, BUILD_POS.y + CARD_SIZE.y)
	_help_hint.size = Vector2(TRAIN_POS.x + CARD_SIZE.x - BUILD_POS.x, BAR_H - BUILD_POS.y - CARD_SIZE.y)
	_help_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_help_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_help_hint.add_theme_font_size_override("font_size", HELP_HINT_FONT)
	_help_hint.add_theme_color_override("font_color", HELP_HINT_LIGHT if veste_nuova else PLATE_TEXT)
	_help_hint.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_hint.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_help_hint.tooltip_text = Lang.t("Tutti i comandi del mouse e i tasti (H)")
	_help_hint.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			help_pressed.emit())
	_bar.add_child(_help_hint)
	# centrata nella fascia di 10 punti sotto le carte (la riga del carattere nitido e' piu' alta della fascia)
	var band := BAR_H - BUILD_POS.y - CARD_SIZE.y
	_help_hint.size.y = _help_hint.get_combined_minimum_size().y
	_help_hint.position.y = BUILD_POS.y + CARD_SIZE.y + band / 2.0 - _help_hint.size.y / 2.0
	_arrow(Vector2(LEFT_W - 20.0, 0), Vector2(20, 58), "campmap/buttons/button_ipprev.BIF", -1)
	_arrow(Vector2(LEFT_W - 20.0, 58), Vector2(20, 57), "campmap/buttons/button_ipnext.BIF", 1)
	_shield = TextureRect.new()
	_shield.position = SHIELD_RECT.position
	_shield.size = SHIELD_RECT.size
	_shield.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_shield.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # stemma proprio a 136x160: nitido a ogni scala
	_shield.mouse_filter = Control.MOUSE_FILTER_STOP
	_shield.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_shield.tooltip_text = Lang.t("Opzioni della mappa: confini, tinta, prospettiva")
	_shield.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			shield_pressed.emit())
	_bar.add_child(_shield)
	# --- centro: pannello di rassegna ---
	_build_review_panel(_bar, Vector2(LEFT_W + 3.0, 0), Vector2(BAR_W - LEFT_W - RIGHT_W - 6.0, BAR_H))
	# --- destra: status_panel ---
	var right := TextureRect.new()
	right.texture = null if veste_nuova else _tex("campmap/status_panel.BIF")
	right.position = Vector2(BAR_W - RIGHT_W, 0)
	right.size = Vector2(RIGHT_W, BAR_H)
	right.stretch_mode = TextureRect.STRETCH_SCALE
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(right)
	if right.texture == null and not veste_nuova:
		right.add_child(_flat_panel(Vector2(RIGHT_W, BAR_H)))
	_treasury = _plate_label(Vector2(BAR_W - RIGHT_W + 12, 7), Vector2(91, 19))
	_year = _plate_label(Vector2(BAR_W - RIGHT_W + 12, 33), Vector2(91, 19))
	_end_button = TextureButton.new()
	if not veste_nuova:
		_end_button.texture_normal = _tex("campmap/buttons/button_season.BIF", 1)
		_end_button.texture_pressed = _tex("campmap/buttons/button_season.BIF", 2)
	_end_button.ignore_texture_size = true
	_end_button.stretch_mode = TextureButton.STRETCH_SCALE
	_end_button.position = Vector2(BAR_W - RIGHT_W + 6, 62)
	_end_button.size = Vector2(103, 46)
	_end_button.focus_mode = Control.FOCUS_NONE
	_end_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_end_button.pressed.connect(func() -> void: end_year_pressed.emit())
	_bar.add_child(_end_button)
	if veste_nuova:
		_end_button.add_child(_seal_plate(_end_button))
	_end_label = Label.new()
	_end_label.text = Lang.t("Fine\nanno")
	_end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_end_label.add_theme_font_size_override("font_size", 14)
	_end_label.add_theme_constant_override("line_spacing", -5)
	_end_label.add_theme_color_override("font_color", Color.WHITE if veste_nuova else Color("2a2622"))
	_end_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55) if veste_nuova else Color(1, 1, 1, 0.35))
	_end_label.add_theme_constant_override("shadow_offset_y", 1)
	_end_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_button.add_child(_end_label)


## Pannello di rassegna (edifici della provincia, unita' dell'esercito, messaggi) dentro `parent`: nella barra in basso
## dell'originale e della veste nuova sta al centro; nella veste moderna (ADR-161) e' la striscia della selezione.
func _build_review_panel(parent: Control, pos: Vector2, panel_size: Vector2) -> Control:
	if moderna:
		return _build_review_modern(parent)
	var center := Panel.new()
	center.position = pos
	center.size = panel_size
	center.add_theme_stylebox_override("panel", _review_style())
	center.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(center)
	var paper_tex := skin_texture("pergamena") if veste_nuova and not moderna else null
	if paper_tex != null:
		# grana della pergamena dentro il bordo del pannello
		var grain := TextureRect.new()
		grain.texture = paper_tex
		grain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE   # prima della misura: altrimenti l'altezza minima e' quella della texture
		grain.stretch_mode = TextureRect.STRETCH_TILE
		grain.position = Vector2(2, 2)
		grain.size = center.size - Vector2(4, 4)
		grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.add_child(grain)
	var box := VBoxContainer.new()
	box.position = Vector2(14, 8)
	box.size = center.size - Vector2(28, 14)
	box.add_theme_constant_override("separation", 1)
	center.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_review_title = Label.new()
	_review_title.add_theme_font_size_override("font_size", 11)
	_review_title.add_theme_color_override("font_color", UiTheme.GOLD if moderna else Color("5c1a10"))
	_review_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_review_title.clip_text = true
	head.add_child(_review_title)
	_proposals_button = _small_button(Lang.t("Proposte"))
	_proposals_button.visible = false
	_proposals_button.pressed.connect(func() -> void: proposals_pressed.emit())
	head.add_child(_proposals_button)
	_actions_box = HBoxContainer.new()
	_actions_box.add_theme_constant_override("separation", 3)
	_actions_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_actions_box)
	_dismiss_button = _small_button(Lang.t("Congeda"))
	_dismiss_button.visible = false
	_dismiss_button.pressed.connect(func() -> void: dismiss_pressed.emit())
	head.add_child(_dismiss_button)
	_details_button = _small_button(Lang.t("Dettagli"))
	_details_button.tooltip_text = Lang.t("Apre la pergamena informativa (doppio clic sulla pedina o clic destro sulla provincia)")
	_details_button.visible = false
	_details_button.pressed.connect(func() -> void: details_pressed.emit())
	head.add_child(_details_button)
	# corpo: a sinistra, quando serve, l'icona di cio' che si guarda (il castello); a destra nome, nota e voci
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	_side_frame = PanelContainer.new()
	# richiesta di Federico (2026-11-15): niente riquadro scuro dietro l'icona, le icone dipinte sono gia' scontornate
	_side_frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_side_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_side_frame.visible = false
	body.add_child(_side_frame)
	_side_icon = TextureRect.new()
	_side_icon.custom_minimum_size = SIDE_ICON
	_side_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_side_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_side_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # icona rifatta piu' grande del riquadro
	_side_icon.visible = false
	_side_frame.add_child(_side_icon)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 1)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(content)
	_side_head = HBoxContainer.new()
	_side_head.add_theme_constant_override("separation", 8)
	_side_head.visible = false
	content.add_child(_side_head)
	_side_name = Label.new()
	_side_name.add_theme_font_size_override("font_size", 13)
	_side_name.add_theme_color_override("font_color", UiTheme.GOLD if moderna else INK)
	if UiTheme.crisp_text_bold() != null:
		_side_name.add_theme_font_override("font", UiTheme.crisp_text_bold())
	_side_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_name.clip_text = true
	_side_name.mouse_filter = Control.MOUSE_FILTER_PASS
	_side_head.add_child(_side_name)
	_side_note = Label.new()
	_side_note.add_theme_font_size_override("font_size", 11)
	_side_note.add_theme_color_override("font_color", UiTheme.WOOD_TEXT_FAINT if moderna else Color("5c1a10"))
	_side_note.mouse_filter = Control.MOUSE_FILTER_PASS
	_side_head.add_child(_side_note)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	_review_scroll = scroll
	_review_box = VBoxContainer.new()
	_review_box.add_theme_constant_override("separation", 3)
	_review_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_review_box)
	_review_flow = _review_group("", false)
	_review_text = Label.new()
	_review_text.add_theme_color_override("font_color", UiTheme.WOOD_TEXT if moderna else INK)
	_review_text.add_theme_font_size_override("font_size", 13)
	_review_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_review_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_review_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_review_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_review_text)
	return center


# --- striscia della selezione, veste moderna (ADR-163: tavola «Variante B, selezione») -------------------------------


## Striscia di legno in basso: intestazione (icona, titolo, pillole dei gruppi, suggerimento), poi comandante, carte delle
## unita' e colonna dei comandi. Stessi campi del pannello di rassegna di sempre, quindi stessi metodi e segnali.
func _build_review_modern(parent: Control) -> Control:
	var center := PanelContainer.new()
	center.name = "Pannello"
	var sb := UiTheme.wood_box(7, 0)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 5
	sb.content_margin_bottom = 6
	sb.border_color = UiTheme.PANEL_EDGE   # filo d'oro pieno su tutto il perimetro (Federico, 10/12/2026)
	center.add_theme_stylebox_override("panel", sb)
	center.mouse_filter = Control.MOUSE_FILTER_STOP
	center.custom_minimum_size = Vector2(MOD_STRIP.x, 0)
	parent.add_child(center)
	_strip_panel = center
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	center.add_child(box)
	_strip_frame(center, sb)
	# intestazione
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 5)
	box.add_child(head)
	_side_frame = PanelContainer.new()
	_side_frame.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_side_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_side_frame.visible = false
	head.add_child(_side_frame)
	_side_icon = TextureRect.new()
	_side_icon.custom_minimum_size = Vector2(22, 16)
	_side_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_side_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_side_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_side_icon.visible = false
	_side_frame.add_child(_side_icon)
	_review_title = _strip_label(9, UiTheme.GOLD, true)
	head.add_child(_review_title)
	_side_head = HBoxContainer.new()
	_side_head.add_theme_constant_override("separation", 5)
	_side_head.visible = false
	head.add_child(_side_head)
	_side_name = _strip_label(8, UiTheme.GOLD, true)
	_side_name.mouse_filter = Control.MOUSE_FILTER_PASS
	_side_head.add_child(_side_name)
	_side_note = _strip_label(7, UiTheme.WOOD_TEXT_FAINT)
	_side_note.mouse_filter = Control.MOUSE_FILTER_PASS
	_side_head.add_child(_side_note)
	_group_chips = HBoxContainer.new()
	_group_chips.add_theme_constant_override("separation", 4)
	_group_chips.visible = false
	head.add_child(_group_chips)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(spacer)
	_strip_hint = _strip_label(7, UiTheme.WOOD_TEXT_FAINT)
	_strip_hint.text = Lang.t("Esc per chiudere")
	head.add_child(_strip_hint)
	_proposals_button = _action_button(Lang.t("Proposte"), "campana")
	_proposals_button.visible = false
	_proposals_button.pressed.connect(func() -> void: proposals_pressed.emit())
	head.add_child(_proposals_button)
	# corpo: comandante, carte, comandi
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 7)
	box.add_child(body)
	_cmd_box = HBoxContainer.new()
	_cmd_box.add_theme_constant_override("separation", 6)
	_cmd_box.custom_minimum_size = Vector2(120, 0)
	_cmd_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_cmd_box.visible = false
	body.add_child(_cmd_box)
	var cmd_col := VBoxContainer.new()
	cmd_col.add_theme_constant_override("separation", 1)
	cmd_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cmd_box.add_child(cmd_col)
	_cmd_name = _strip_label(10, UiTheme.GOLD)
	_cmd_name.theme_type_variation = "Title"
	_cmd_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cmd_name.custom_minimum_size = Vector2(80, 0)
	cmd_col.add_child(_cmd_name)
	_cmd_stars = _strip_label(6, Color("d8b25a"))
	cmd_col.add_child(_cmd_stars)
	_cmd_lines = _strip_label(7, Color("cdbb94"))
	_cmd_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cmd_lines.custom_minimum_size = Vector2(80, 0)
	cmd_col.add_child(_cmd_lines)
	_cmd_status = _strip_label(7, Color("a9d48a"))
	_cmd_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cmd_status.custom_minimum_size = Vector2(80, 0)
	_cmd_status.visible = false
	cmd_col.add_child(_cmd_status)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 2)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(content)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	_review_scroll = scroll
	_review_box = VBoxContainer.new()
	_review_box.add_theme_constant_override("separation", 3)
	_review_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_review_box)
	_review_text = _strip_label(8, UiTheme.WOOD_TEXT)
	_review_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_review_text.custom_minimum_size = Vector2(MOD_STRIP.x - 2.0 * MOD_ACTIONS_W - 40.0, 0)   # misura giusta anche prima del primo ordinamento
	_review_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	content.add_child(_review_text)
	var actions := GridContainer.new()
	actions.columns = 1
	actions.add_theme_constant_override("h_separation", 3)
	actions.add_theme_constant_override("v_separation", 3)
	actions.custom_minimum_size = Vector2(MOD_ACTIONS_W, 0)
	actions.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(actions)
	_actions_box = actions
	_dismiss_button = _action_button(Lang.t("Congeda"), "congeda")
	_dismiss_button.visible = false
	_dismiss_button.pressed.connect(func() -> void: dismiss_pressed.emit())
	actions.add_child(_dismiss_button)
	_details_button = _action_button(Lang.t("Dettagli"), "dettagli")
	_details_button.tooltip_text = Lang.t("Apre la pergamena informativa (doppio clic sulla pedina o clic destro sulla provincia)")
	_details_button.visible = false
	_details_button.pressed.connect(func() -> void: details_pressed.emit())
	actions.add_child(_details_button)
	_review_flow = _review_group("", false)
	return center


func _strip_label(font_size: int, color: Color, bold: bool = false) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if bold and UiTheme.crisp_text_bold() != null:
		l.add_theme_font_override("font", UiTheme.crisp_text_bold())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## La striscia prende l'altezza del suo contenuto (una o due file di carte, i comandi), fino a MOD_STRIP.y.
func _fit_strip() -> void:
	if _strip_panel == null:
		return
	var body_h := _review_box.get_combined_minimum_size().y
	_review_scroll.custom_minimum_size.y = minf(body_h, MOD_STRIP_BODY_MAX)
	# senza carte la striscia e' larga quanto serve (agente: ritratto, nome e «Dettagli»)
	_fit_actions()
	var wide := MOD_STRIP.x + _actions_extra
	_strip_panel.custom_minimum_size.x = 0.0 if _strip_compact else wide
	_review_text.custom_minimum_size.x = 260.0 if _strip_compact else MOD_STRIP.x - 2.0 * MOD_ACTIONS_W - 40.0
	_strip_panel.reset_size()
	var min_size := _strip_panel.get_combined_minimum_size()
	_strip_size = Vector2(minf(min_size.x, wide) if _strip_compact else wide, minf(min_size.y, MOD_STRIP.y))
	_strip_panel.size = _strip_size
	if is_inside_tree() and _strip != null:
		_layout_modern(get_viewport().get_visible_rect().size)


## Gruppi di un castello (l'armata dentro, la guarnigione...): una pillola per gruppo nell'intestazione e, sotto, le
## carte del gruppo scelto (tavola approvata). L'indice di ogni carta resta quello di sempre.
func _reset_group_chips(title: String) -> void:
	if title != _group_title:
		_group_title = title
		_group_pick = 0
	for c in _group_chips.get_children():
		_group_chips.remove_child(c)
		c.queue_free()
	_group_grids.clear()


func _strip_group(label: String, tip: String, at: int, items: Array) -> Container:
	var count := 0
	for j in range(at + 1, items.size()):
		if (items[j] as Dictionary).has("intestazione"):
			break
		count += 1
	var index := _group_grids.size()
	var chip := Button.new()
	chip.text = "%s · %d" % [label, count]
	chip.tooltip_text = tip
	chip.focus_mode = Control.FOCUS_NONE
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.add_theme_font_size_override("font_size", 7)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.pressed.connect(_select_group.bind(index))
	_group_chips.add_child(chip)
	var grid := GridContainer.new()
	grid.columns = ARMY_COLUMNS
	grid.add_theme_constant_override("h_separation", -int(MOD_CARD_OVERLAP))
	grid.add_theme_constant_override("v_separation", 3)
	_review_box.add_child(grid)
	_group_grids.append(grid)
	return grid


func _finish_group_chips() -> void:
	if _group_chips == null:
		return
	_group_chips.visible = not _group_grids.is_empty()
	if _group_grids.is_empty():
		return
	_group_pick = clampi(_group_pick, 0, _group_grids.size() - 1)
	for i in _group_grids.size():
		(_group_grids[i] as Control).visible = i == _group_pick
		_style_chip(_group_chips.get_child(i) as Button, i == _group_pick)


func _select_group(index: int) -> void:
	_group_pick = index
	_finish_group_chips()
	_fit_strip()


static func _style_chip(b: Button, on: bool) -> void:
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.89, 0.75, 0.44, 0.18) if on else Color(1.0, 0.93, 0.75, 0.13 if state == "hover" else 0.05)
		sb.border_color = Color("e3c06f") if on else Color(0.79, 0.64, 0.36, 0.30)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		sb.content_margin_top = 1
		sb.content_margin_bottom = 2
		b.add_theme_stylebox_override(state, sb)
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(key, Color("f6e6bd") if on else Color("cdbb94"))
	if on and UiTheme.crisp_text_bold() != null:
		b.add_theme_font_override("font", UiTheme.crisp_text_bold())
	else:
		b.remove_theme_font_override("font")


## Carta di un'unita' (ADR-165, richiesta di Federico del 29/11/2026: «su fondo scuro si perdono»): una scheda chiara con
## il filo marrone, la figura dipinta, il pennacchio del comandante in alto a sinistra e, in basso, lo scudo d'oro con
## armi·armatura e il numero degli uomini. Le carte di una fila si accavallano di MOD_CARD_OVERLAP (la parte coperta e' il
## lato destro, vuoto); col puntatore sopra la carta passa davanti. Scelta: filo d'oro piu' spesso e fondo dorato.
func _unit_card_modern(item: Dictionary, index: int) -> Control:
	var size := MOD_UNIT_CARD
	var chosen := bool(item.get("scelta", false))
	var holder := Control.new()
	holder.custom_minimum_size = size
	holder.tooltip_text = str(item.get("suggerimento", ""))
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var card := Panel.new()
	card.name = "Carta"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("f1e2bd") if chosen else Color("f6edd6")
	sb.border_color = Color("b07d12") if chosen else Color("5a3d20")
	sb.set_border_width_all(2 if chosen else 1)
	sb.set_corner_radius_all(5)
	sb.anti_aliasing = true
	card.add_theme_stylebox_override("panel", sb)
	card.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(card)
	var full := AssetLibrary.is_full_card(item.get("immagine"))   # prova 06/12/2026: figura intera con fondo dipinto
	if not full:
		var glow := TextureRect.new()
		glow.texture = _card_glow()
		glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glow.stretch_mode = TextureRect.STRETCH_SCALE
		glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.modulate = Color(1, 0.93, 0.7) if chosen else Color.WHITE
		card.add_child(glow)
	var pic := TextureRect.new()
	pic.name = "Figura"
	pic.texture = item.get("immagine")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.position = Vector2(2, 2)
	pic.size = Vector2(size.x - 2.0 - MOD_CARD_OVERLAP * 0.5, roundf(size.y * 0.78))
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if full:
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.position = Vector2.ZERO
		pic.size = size
	card.add_child(pic)
	if full:
		card.add_child(_full_card_shade(size))
	var rim := Panel.new()   # il filo sopra la figura (i figli ritagliati coprirebbero il bordo)
	var rim_sb := sb.duplicate() as StyleBoxFlat
	rim_sb.draw_center = false
	rim.add_theme_stylebox_override("panel", rim_sb)
	rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(rim)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 1)
	foot.position = Vector2(3.0, size.y - 12.5)
	foot.size = Vector2(size.x - 3.0 - MOD_CARD_OVERLAP - 1.0, 11.0)   # fuori dalla parte che la carta dopo copre
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(foot)
	var mark := HBoxContainer.new()
	mark.name = "Potenziamenti"
	mark.add_theme_constant_override("separation", 1)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(mark)
	var shield := Control.new()
	shield.custom_minimum_size = Vector2(10, 10)
	shield.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shield.draw.connect(func() -> void: _draw_unit_shield(shield))
	mark.add_child(shield)
	var values := _strip_label(8, Color("f3dfa6") if full else Color("5a3d10"), true)
	values.text = "%d·%d" % [int(item.get("armi", 0)), int(item.get("armatura", 0))]
	values.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	mark.add_child(values)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(gap)
	var men := _strip_label(8, Color("f6edd6") if full else Color("2a1c10"), true)
	men.name = "Uomini"
	men.text = str(item.get("didascalia", ""))
	men.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	foot.add_child(men)
	var badge: Texture2D = item.get("distintivo")
	if badge != null:
		var flag := TextureRect.new()
		flag.name = "Distintivo"
		flag.texture = badge
		flag.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		flag.size = Vector2(11, 25)
		flag.position = Vector2(1.5, -3.0)   # in alto a sinistra: il lato destro lo copre la carta dopo
		flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(flag)
	holder.mouse_entered.connect(func() -> void: holder.z_index = 2)
	holder.mouse_exited.connect(func() -> void: holder.z_index = 0)
	holder.gui_input.connect(_on_card_gui_input.bind(index))
	holder.set_meta("voce", index)
	holder.add_to_group(REVIEW_CARD_GROUP)
	return holder


static var _glow_tex: GradientTexture2D


## Velo scuro in basso sulle carte a figura intera, perche' scudo, valori e uomini si leggano sul fondo dipinto.
static func _full_card_shade(size: Vector2) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.05, 0.035, 0.02, 0.0))
	g.set_color(1, Color(0.05, 0.035, 0.02, 0.85))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	tex.width = 4
	tex.height = 32
	var shade := TextureRect.new()
	shade.name = "Velo"
	shade.texture = tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.position = Vector2(0, roundf(size.y * 0.62))
	shade.size = Vector2(size.x, size.y - roundf(size.y * 0.62))
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return shade


## Luce al centro delle carte (radiale, da carta chiara a carta appena ambrata).
static func _card_glow() -> GradientTexture2D:
	if _glow_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color("fcf6e6"))   # carta chiara: piu' luminosa al centro, appena ambrata ai bordi
		g.set_color(1, Color("eadbb4"))
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = g
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.35)
		_glow_tex.fill_to = Vector2(1.1, 0.35)
		_glow_tex.width = 64
		_glow_tex.height = 80
	return _glow_tex


## Scudo d'oro con la croce (riquadro 24x24 della tavola, scalato sul controllo).
static func _draw_unit_shield(c: Control) -> void:
	var u := minf(c.size.x, c.size.y) / 24.0
	var o := (c.size - Vector2(24, 24) * u) / 2.0
	var raw := [Vector2(12, 2), Vector2(20, 5), Vector2(20, 11), Vector2(18.8, 15.2), Vector2(16, 18.8), Vector2(12, 22),
		Vector2(8, 18.8), Vector2(5.2, 15.2), Vector2(4, 11), Vector2(4, 5)]
	var pts := PackedVector2Array()
	for p in raw:
		pts.append(o + (p as Vector2) * u)
	c.draw_colored_polygon(pts, Color("d8b25a"))
	pts.append(pts[0])
	c.draw_polyline(pts, Color("2a1c10"), maxf(0.6, 1.5 * u), true)
	c.draw_line(o + Vector2(12, 6) * u, o + Vector2(12, 17) * u, Color("2a1c10"), maxf(0.7, 1.8 * u), true)
	c.draw_line(o + Vector2(9, 9) * u, o + Vector2(15, 9) * u, Color("2a1c10"), maxf(0.7, 1.8 * u), true)


## Pulsante della colonna dei comandi (tavola approvata): legno chiaro velato, filo d'ottone, icona a sinistra.
func _action_button(text: String, kind: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.custom_minimum_size = Vector2(MOD_ACTIONS_W, 17)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 8)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.93, 0.75, 0.14 if state == "hover" else (0.03 if state == "disabled" else 0.06))
		sb.border_color = Color(0.89, 0.75, 0.44, 0.8) if state == "hover" else Color(0.79, 0.64, 0.36, 0.2 if state == "disabled" else 0.4)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 14
		sb.content_margin_right = 4
		sb.content_margin_top = 1
		sb.content_margin_bottom = 2
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", UiTheme.WOOD_TEXT)
	b.add_theme_color_override("font_hover_color", Color("f6e6bd"))
	b.add_theme_color_override("font_pressed_color", Color("f6e6bd"))
	b.add_theme_color_override("font_disabled_color", Color(UiTheme.WOOD_TEXT, 0.4))
	var glyph := Control.new()
	glyph.name = "Icona"
	glyph.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	glyph.offset_left = 3
	glyph.offset_right = 11
	glyph.offset_top = -4
	glyph.offset_bottom = 4
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.draw.connect(func() -> void: _draw_action_glyph(glyph, kind, b.disabled))
	b.add_child(glyph)
	return b


static func _draw_action_glyph(c: Control, kind: String, off: bool) -> void:
	var u := minf(c.size.x, c.size.y) / 24.0
	var ink := Color(UiTheme.WOOD_TEXT, 0.4 if off else 1.0)
	var w := maxf(0.7, 1.8 * u)
	var line := func(pts: Array) -> void:
		var p := PackedVector2Array()
		for q in pts:
			p.append((q as Vector2) * u)
		c.draw_polyline(p, ink, w, true)
	match kind:
		"congeda":
			line.call([Vector2(4, 7), Vector2(20, 7)])
			line.call([Vector2(9, 7), Vector2(9, 4), Vector2(15, 4), Vector2(15, 7)])
			line.call([Vector2(6, 7), Vector2(7, 20), Vector2(17, 20), Vector2(18, 7)])
		"dettagli":
			line.call([Vector2(5, 12), Vector2(19, 12)])
			line.call([Vector2(13, 6), Vector2(19, 12), Vector2(13, 18)])
		"annulla_ordini":
			line.call([Vector2(6, 6), Vector2(18, 18)])
			line.call([Vector2(18, 6), Vector2(6, 18)])
		"assalto":
			line.call([Vector2(5, 5), Vector2(19, 19)])
			line.call([Vector2(19, 5), Vector2(5, 19)])
			line.call([Vector2(4, 15), Vector2(9, 20)])
			line.call([Vector2(20, 15), Vector2(15, 20)])
		"castello":
			line.call([Vector2(6, 21), Vector2(6, 8), Vector2(8, 8), Vector2(8, 5), Vector2(10, 5), Vector2(10, 8), Vector2(14, 8),
				Vector2(14, 5), Vector2(16, 5), Vector2(16, 8), Vector2(18, 8), Vector2(18, 21), Vector2(6, 21)])
			line.call([Vector2(10, 21), Vector2(10, 16), Vector2(14, 16), Vector2(14, 21)])
		"bersaglio":
			c.draw_arc(Vector2(12, 12) * u, 8.0 * u, 0.0, TAU, 24, ink, w, true)
			c.draw_arc(Vector2(12, 12) * u, 4.0 * u, 0.0, TAU, 16, ink, w, true)
			c.draw_circle(Vector2(12, 12) * u, 1.2 * u, ink)
		"ripristina":
			c.draw_arc(Vector2(12, 12) * u, 7.0 * u, -PI * 0.35, PI * 1.35, 20, ink, w, true)
			line.call([Vector2(15, 3), Vector2(18, 6.5), Vector2(14, 8.5)])
		"riaddestra", "annulla_riaddestramento":
			c.draw_arc(Vector2(12, 12) * u, 8.0 * u, 0.0, TAU, 24, ink, w, true)
			line.call([Vector2(8, 12), Vector2(16, 12)])
			if kind == "riaddestra":
				line.call([Vector2(12, 8), Vector2(12, 16)])
		"comandante":
			line.call([Vector2(5, 17), Vector2(4, 8), Vector2(8, 12), Vector2(12, 6), Vector2(16, 12), Vector2(20, 8), Vector2(19, 17), Vector2(5, 17)])
		"serra_ranghi":
			# tre file che si stringono verso il centro
			for y in [6.0, 12.0, 18.0]:
				line.call([Vector2(3, y), Vector2(8, y)])
				line.call([Vector2(16, y), Vector2(21, y)])
			line.call([Vector2(9, 9), Vector2(12, 12), Vector2(9, 15)])
			line.call([Vector2(15, 9), Vector2(12, 12), Vector2(15, 15)])
		"fraziona":
			# una colonna che si apre in due frecce
			line.call([Vector2(12, 21), Vector2(12, 13)])
			line.call([Vector2(12, 13), Vector2(6, 5)])
			line.call([Vector2(12, 13), Vector2(18, 5)])
			line.call([Vector2(5, 9), Vector2(6, 5), Vector2(10, 5.5)])
			line.call([Vector2(19, 9), Vector2(18, 5), Vector2(14, 5.5)])
		"campana":
			c.draw_arc(Vector2(12, 11) * u, 5.5 * u, PI, TAU, 16, ink, w, true)
			line.call([Vector2(6.5, 11), Vector2(6.5, 16)])
			line.call([Vector2(17.5, 11), Vector2(17.5, 16)])
			line.call([Vector2(4.5, 16.5), Vector2(19.5, 16.5)])
		_:
			c.draw_circle(Vector2(12, 12) * u, 2.5 * u, ink)


# --- veste moderna (ADR-161): gruppo in alto a sinistra, striscia della selezione, fine anno ------------------------


func _build_modern() -> void:
	var crisp := UiTheme.crisp_theme()
	# --- gruppo in alto a sinistra ---
	_cluster = Control.new()
	_cluster.name = "Gruppo"
	_cluster.theme = crisp
	_cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cluster.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_cluster)
	_cluster_panel = PanelContainer.new()
	_cluster_panel.add_theme_stylebox_override("panel", UiTheme.wood_box(7, 5))   # con la minimappa: fondo sfocato (set_minimap)
	_cluster_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_cluster_panel.custom_minimum_size = Vector2(MOD_CLUSTER_W, 0)
	_cluster.add_child(_cluster_panel)
	# veste Galleria (richiesta di Federico dell'08/12/2026): la rosa dei venti delle finestre nell'angolo in alto a sinistra
	# del pannello che contiene la minimappa, sopra il legno
	var rose_tex := painted_texture("angolo_rosa")
	if rose_tex != null:
		# ombra morbida sotto la rosa (Federico, 08/12/2026: sul legno e sulla mappa chiara si perdeva)
		var shade := TextureRect.new()
		shade.name = "OmbraRosa"
		shade.texture = soft_shadow(rose_tex)
		shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shade.stretch_mode = TextureRect.STRETCH_SCALE
		shade.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		shade.modulate = Color(0, 0, 0, 0.375)   # attenuata del 50% (Federico, 08/12/2026)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shade.position = Vector2(0, 1.5)
		shade.size = Vector2(MOD_MINI_ROSE, MOD_MINI_ROSE)
		_cluster.add_child(shade)
		var rose := TextureRect.new()
		rose.name = "Rosa"
		rose.texture = rose_tex
		rose.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rose.stretch_mode = TextureRect.STRETCH_SCALE
		rose.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rose.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rose.position = Vector2(-1, -1)
		rose.size = Vector2(MOD_MINI_ROSE, MOD_MINI_ROSE)
		_cluster.add_child(rose)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	_cluster_panel.add_child(col)
	_build_minimap()
	remove_child(_minimap)
	# angoli stondati come il riquadro di legno che la contiene (richiesta di Federico dell'08/12/2026): la casella fa da
	# maschera (CLIP_CHILDREN_ONLY, non si disegna) e un filo d'ottone stondato ridisegna il bordo sopra la mappa
	var slot := Panel.new()
	var mask := StyleBoxFlat.new()
	mask.bg_color = Color.WHITE
	mask.set_corner_radius_all(MOD_MINI_RADIUS)
	mask.anti_aliasing = true
	slot.add_theme_stylebox_override("panel", mask)
	slot.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_mini_slot = slot
	_mini_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_mini_slot)
	_mini_slot.add_child(_minimap)
	for ch in _minimap.get_children():   # il filo squadrato della cornice lascia il posto a quello stondato
		if ch is Panel:
			var plain := StyleBoxFlat.new()
			plain.bg_color = Color("3a2718")
			(ch as Panel).add_theme_stylebox_override("panel", plain)
			break
	var mini_rim := Panel.new()
	mini_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rim_sb := StyleBoxFlat.new()
	rim_sb.draw_center = false
	rim_sb.border_color = BRASS_DARK
	rim_sb.set_border_width_all(1)
	rim_sb.set_corner_radius_all(MOD_MINI_RADIUS)
	rim_sb.anti_aliasing = true
	mini_rim.add_theme_stylebox_override("panel", rim_sb)
	_mini_slot.add_child(mini_rim)
	mini_rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # niente + e - sulla minimappa (Federico, 02/12/2026): lo zoom e' la rotella
	_fit_minimap_slot()
	# tesoro e anno, con lo stemma della fazione (clic: opzioni della mappa)
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 6)
	# l'ultima cifra dell'anno finisce sul bordo interno della minimappa (richiesta di Federico del 29/11/2026): la riga e'
	# larga quanto la minimappa meno il filo della cornice
	var status_box := MarginContainer.new()
	status_box.add_theme_constant_override("margin_right", int(MOD_CLUSTER_W - 10.0 - MOD_MINI_W) )
	status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_box.add_child(status)
	col.add_child(status_box)
	_shield = TextureRect.new()
	_shield.custom_minimum_size = Vector2(15, 18)
	_shield.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_shield.mouse_filter = Control.MOUSE_FILTER_STOP
	_shield.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_shield.tooltip_text = Lang.t("Opzioni della mappa: confini, tinta, prospettiva")
	_shield.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			shield_pressed.emit())
	status.add_child(_shield)
	_treasury = Label.new()
	_treasury.add_theme_font_size_override("font_size", 11)
	_treasury.add_theme_color_override("font_color", UiTheme.GOLD)
	if UiTheme.crisp_text_bold() != null:
		_treasury.add_theme_font_override("font", UiTheme.crisp_text_bold())
	_treasury.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_treasury.mouse_filter = Control.MOUSE_FILTER_STOP
	_treasury.add_theme_font_size_override("font_size", 10)
	var money := VBoxContainer.new()
	money.add_theme_constant_override("separation", -2)
	money.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.add_child(money)
	var money_row := HBoxContainer.new()
	money_row.add_theme_constant_override("separation", 3)
	money.add_child(money_row)
	money_row.add_child(_treasury)
	_treasury_unit = Label.new()
	_treasury_unit.text = Lang.t("denari")
	_treasury_unit.add_theme_font_size_override("font_size", 7)
	_treasury_unit.add_theme_color_override("font_color", Color("bfae88"))
	_treasury_unit.size_flags_vertical = Control.SIZE_SHRINK_END
	_treasury_unit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	money_row.add_child(_treasury_unit)
	_balance = Label.new()
	_balance.add_theme_font_size_override("font_size", 7)
	_balance.add_theme_color_override("font_color", Color("a9d48a"))
	_balance.visible = false
	_balance.mouse_filter = Control.MOUSE_FILTER_PASS
	money.add_child(_balance)
	_year = Label.new()
	_year.theme_type_variation = "Title"
	_year.add_theme_font_size_override("font_size", 8)
	_year.add_theme_color_override("font_color", UiTheme.GOLD)
	_year.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_year.mouse_filter = Control.MOUSE_FILTER_STOP
	status.add_child(_year)
	# medaglioni (militare, alleanze, economia, spie, famiglia reale), regnanti e menu: dal 12/12/2026 (Federico) in
	# colonna in una barra laterale flottante a sinistra, richiudibile, con le icone piu' grandi
	var row := _build_side_bar()
	for i in INFO_BUTTONS.size():
		var b := TextureButton.new()
		var name := str(INFO_BUTTONS[i])
		# icona a immagine piena (11/12/2026) se c'e'; se no solo il simbolo dipinto, senza l'anello d'ottone (ADR-164)
		var full := button_icon(str(BUTTON_ICONS.get(name, "")))
		var painted := full if full != null else painted_texture("simbolo_" + name)
		if painted == null:
			painted = medallion_texture(name)
		if painted != null:
			b.texture_normal = painted
			b.texture_hover = painted
			b.texture_pressed = painted
		else:
			b.texture_normal = _round(_tex("campmap/buttons/button_%s.BIF" % name, 1))
			b.texture_pressed = _round(_tex("campmap/buttons/button_%s.BIF" % name, 2))
			b.texture_hover = b.texture_pressed
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.custom_minimum_size = MOD_MEDAL if full == null else MOD_BAR_ICON - Vector2(2, 2)
		if full != null:
			b.stretch_mode = TextureButton.STRETCH_SCALE
			b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.tooltip_text = Lang.t("Agenti: dove sono e cosa fanno") if i == 3 else Lang.t(str(INFO_TIPS[i]))
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.pressed.connect(func() -> void: info_pressed.emit(i))
		# medaglione dipinto dentro un pulsante quadrato velato (tavola approvata)
		var sq := PanelContainer.new()
		sq.custom_minimum_size = MOD_BAR_ICON if full != null else MOD_ICON
		var tight := full != null
		sq.add_theme_stylebox_override("panel", square_box(false, tight))
		sq.mouse_filter = Control.MOUSE_FILTER_PASS
		b.mouse_entered.connect(func() -> void: sq.add_theme_stylebox_override("panel", square_box(true, tight)))
		b.mouse_exited.connect(func() -> void: sq.add_theme_stylebox_override("panel", square_box(false, tight)))
		sq.add_child(b)
		row.add_child(sq)
		_info_buttons.append(b)
	var divider := ColorRect.new()
	divider.color = Color(0.79, 0.64, 0.36, 0.35)
	divider.custom_minimum_size = Vector2(MOD_BAR_ICON.x * 0.6, 1)
	divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var div_box := MarginContainer.new()
	div_box.add_theme_constant_override("margin_top", 1)
	div_box.add_theme_constant_override("margin_bottom", 1)
	div_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	div_box.add_child(divider)
	row.add_child(div_box)
	var bar := MOD_BAR_ICON if button_icon("sovrani") != null else MOD_ICON
	row.add_child(_icon_button("corona", Lang.t("La sala dei regnanti: i sovrani in carica di tutte le fazioni (K)"), func() -> void: rulers_pressed.emit(), bar))
	_bell = _icon_button("campana", Lang.t("Notifiche: le proposte delle altre fazioni e il resoconto dell'anno"), _on_bell, bar)
	row.add_child(_bell)
	_bell_badge = Label.new()
	_bell_badge.add_theme_font_size_override("font_size", 6)
	if UiTheme.crisp_text_bold() != null:
		_bell_badge.add_theme_font_override("font", UiTheme.crisp_text_bold())
	_bell_badge.add_theme_color_override("font_color", Color.WHITE)
	_bell_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bell_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var badge_style := StyleBoxFlat.new()
	badge_style.bg_color = Color("9b2a1f")
	badge_style.border_color = Color("e0b866")
	badge_style.set_border_width_all(1)
	badge_style.set_corner_radius_all(5)
	badge_style.content_margin_left = 2
	badge_style.content_margin_right = 2
	_bell_badge.add_theme_stylebox_override("normal", badge_style)
	_bell_badge.position = Vector2(bar.x - 6.7, -3.3)
	_bell_badge.custom_minimum_size = Vector2(10, 10)
	_bell_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bell_badge.visible = false
	_bell.add_child(_bell_badge)
	row.add_child(_icon_button("menu", Lang.t("Salvare, caricare, tornare al menu iniziale o uscire dal gioco (Esc)"), func() -> void: menu_pressed.emit(), bar))
	_set_side_open(_load_side_open(), false)
	# carte di costruzione e addestramento, frecce delle province, proposte, aiuto
	# carte, frecce, proposte e aiuto della barra: nella tavola approvata stanno nella scheda della regione (Costruisci,
	# Arruola, frecce), nella campana (proposte) e nel suggerimento in basso (aiuto). Restano qui nascosti perche' i
	# metodi di sempre (set_cards, set_proposals) li aggiornano.
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 3)
	row2.visible = false
	col.add_child(row2)
	_build_card = _modern_card(row2, "carta_build", "campmap/buttons/button_build.BIF", Lang.t("Costruzione: apre la pergamena di costruzione della provincia scelta"))
	_build_card.gui_input.connect(_on_card_input.bind("build"))
	_train_card = _modern_card(row2, "carta_trainunit", "campmap/buttons/button_trainunit.BIF", Lang.t("Addestramento: apre la pergamena di addestramento della provincia scelta"))
	_train_card.gui_input.connect(_on_card_input.bind("train"))
	var keys := Lang.t(" (tasti , e .; con Maiusc solo quelle con qualcosa in coda)")
	row2.add_child(_icon_button("prec", Lang.t("Provincia precedente") + keys, func() -> void: cycle_province.emit(-1), Vector2(15, MOD_ICON.y)))
	row2.add_child(_icon_button("succ", Lang.t("Provincia successiva") + keys, func() -> void: cycle_province.emit(1), Vector2(15, MOD_ICON.y)))
	_proposals_cluster = Button.new()
	_proposals_cluster.theme_type_variation = "HudButton"
	_proposals_cluster.text = Lang.t("Proposte")
	_proposals_cluster.add_theme_font_size_override("font_size", 8)
	_proposals_cluster.focus_mode = Control.FOCUS_NONE
	_proposals_cluster.visible = false
	_proposals_cluster.pressed.connect(func() -> void: proposals_pressed.emit())
	row2.add_child(_proposals_cluster)
	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row2.add_child(spacer2)
	var help := _icon_button("aiuto", Lang.t("Tutti i comandi del mouse e i tasti (H)"), func() -> void: help_pressed.emit())
	row2.add_child(help)
	_help_hint = Label.new()   # resta per chi lo cerca (help_hint): e' la scritta del pulsante d'aiuto
	_help_hint.text = Lang.t("H: comandi e tasti")
	_help_hint.visible = false
	help.add_child(_help_hint)
	# righe di stato senza una scelta (guerre, vittoria, avvisi)
	_summary = Label.new()
	_summary.add_theme_font_size_override("font_size", 8)
	_summary.add_theme_color_override("font_color", UiTheme.WOOD_TEXT_FAINT)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.custom_minimum_size = Vector2(MOD_MINI_W, 0)
	_summary.visible = false
	_summary.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(_summary)
	# suggerimento in basso a sinistra: sparisce alla prima scelta (il clic apre i comandi e tasti)
	_hint = Button.new()
	for state in ["normal", "hover", "pressed"]:
		var hs := StyleBoxFlat.new()   # pillola della tavola: fondo scuro velato, filo d'ottone tenue
		hs.bg_color = Color(0.086, 0.059, 0.035, 0.72)
		hs.border_color = Color(0.79, 0.64, 0.36, 0.35 if state == "normal" else 0.7)
		hs.set_border_width_all(1)
		hs.set_corner_radius_all(20)
		hs.anti_aliasing = true
		hs.content_margin_left = 6.6
		hs.content_margin_right = 6.6
		hs.content_margin_top = 3.3
		hs.content_margin_bottom = 3.3
		_hint.add_theme_stylebox_override(state, hs)
	_hint.text = ""
	_hint.focus_mode = Control.FOCUS_NONE
	var hint_row := HBoxContainer.new()
	hint_row.add_theme_constant_override("separation", 3)
	hint_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hint_row.offset_left = 6.6
	hint_row.offset_right = -6.6
	hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_child(hint_row)
	for part in [Lang.t("Clic su una pedina o una regione per i comandi ·"), "H", Lang.t("tasti")]:
		if part == "H":
			hint_row.add_child(key_cap("H", Color("bfae88"), Color(0, 0, 0, 0), Color(0.79, 0.64, 0.36, 0.45)))
			continue
		var hl := Label.new()
		hl.text = part
		hl.add_theme_font_size_override("font_size", 7)
		hl.add_theme_color_override("font_color", Color("cdbb94"))
		hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint_row.add_child(hl)
	_hint_row = hint_row
	_hint.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_hint.theme = crisp
	_hint.pressed.connect(func() -> void: help_pressed.emit())
	add_child(_hint)
	# --- novita' del turno, sotto il gruppo (ADR-168) ---
	_news = VBoxContainer.new()
	_news.name = "Novita"
	_news.add_theme_constant_override("separation", 3)
	_news.custom_minimum_size = Vector2(MOD_CLUSTER_W, 0)
	_news.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_news.visible = false
	_cluster.add_child(_news)
	# --- striscia della selezione ---
	_strip = Control.new()
	_strip.name = "Striscia"
	_strip.theme = crisp
	_strip.size = MOD_STRIP
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_strip.visible = false
	add_child(_strip)
	_build_review_panel(_strip, Vector2.ZERO, MOD_STRIP)
	# --- fine anno in basso a destra ---
	_end_root = Control.new()
	_end_root.name = "FineAnno"
	_end_root.theme = crisp
	_end_root.size = MOD_END
	_end_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_end_root)
	_end_button = TextureButton.new()
	_end_button.ignore_texture_size = true
	_end_button.size = MOD_END
	_end_button.focus_mode = Control.FOCUS_NONE
	_end_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_end_button.pressed.connect(func() -> void: end_year_pressed.emit())
	_end_root.add_child(_end_button)
	_end_button.add_child(_end_plate(_end_button))
	var end_row := VBoxContainer.new()   # titolo al centro
	end_row.alignment = BoxContainer.ALIGNMENT_CENTER
	end_row.add_theme_constant_override("separation", -1)
	end_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	end_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_button.add_child(end_row)
	_end_label = Label.new()
	_end_label.text = Lang.t("Fine anno")
	_end_label.theme_type_variation = "Title"
	_end_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_end_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_label.add_theme_font_size_override("font_size", 15)
	_end_label.add_theme_color_override("font_color", Color("fff3d6"))
	_end_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_row.add_child(_end_label)
	# niente piu' «Invio» sotto il titolo (Federico, 08/12/2026): il tasto resta nel suggerimento


## Minimappa dentro il gruppo: larga MOD_MINI_W, con le proporzioni della mappa (Europa o mondo).
func _fit_minimap_slot() -> void:
	if _minimap == null or _mini_slot == null:
		return
	var f := MOD_MINI_W / maxf(1.0, _minimap.size.x)
	_minimap.scale = Vector2(f, f)
	_mini_slot.custom_minimum_size = Vector2(MOD_MINI_W, roundf(_minimap.size.y * f))
	var inset := 3.3   # 6 px dal bordo, come i pulsanti della tavola
	if _compass != null:
		# bussola dei luoghi: stessa misura dei pulsanti + e -, nell'angolo in basso a sinistra
		_compass.size = MOD_ZOOM / f
		_compass.position = Vector2(inset / f, _minimap.size.y - (MOD_ZOOM.y + inset) / f)


func _layout_modern(view: Vector2) -> void:
	var k := ui_scale
	_fit_minimap_slot()
	_cluster.scale = Vector2(k, k)
	_cluster.position = Vector2(roundf(MOD_MARGIN * k), roundf(MOD_MARGIN * k))
	var group_h := _cluster_panel.size.max(_cluster_panel.get_combined_minimum_size()).y
	var side_w := 0.0
	if _side != null:
		# barra laterale sotto la minimappa, a filo del bordo sinistro (Federico, 12/12/2026); le novita' le stanno a destra
		_side.scale = Vector2(k, k)
		_side.position = Vector2(roundf(MOD_MARGIN * k), roundf((MOD_MARGIN + group_h + MOD_SIDE_GAP) * k))
		_side_box.reset_size()
		side_w = _side_size().x + MOD_SIDE_GAP
	if _news != null:
		_news.position = Vector2(side_w, group_h + MOD_NEWS_GAP)
	_strip.scale = Vector2(k, k)
	_strip.size = _strip_size
	_strip.position = Vector2(roundf((view.x - _strip_size.x * k) / 2.0), roundf(view.y - (_strip_size.y + MOD_MARGIN) * k))
	_end_root.scale = Vector2(k, k)
	_end_root.position = Vector2(roundf(view.x - (MOD_END.x + MOD_MARGIN) * k), roundf(view.y - (MOD_END.y + MOD_MARGIN) * k))
	if _hint != null:
		_hint.scale = Vector2(k, k)
		if _hint_row != null:
			_hint.custom_minimum_size = _hint_row.get_combined_minimum_size() + Vector2(13.2, 6.6)
		_hint.reset_size()
		_hint.position = Vector2(roundf(MOD_MARGIN * k), roundf(view.y - (_hint.get_combined_minimum_size().y + MOD_MARGIN) * k))


## Rettangolo dello schermo delle «Novità del turno».
func news_rect() -> Rect2:
	if _news == null:
		return Rect2()
	return Rect2(_cluster.position + _news.position * ui_scale, _news.size.max(_news.get_combined_minimum_size()) * ui_scale)


## «Novità del turno» sotto il gruppo in alto a sinistra (veste moderna, ADR-168; immagine di riferimento di Federico del
## 29/11/2026): intestazione con «Segna come lette», poi una carta per novita' con miniatura, categoria colorata in maiuscolo,
## titolo, sottotitolo e ×. `items`: [{"immagine": Texture2D o null, "intera" (vero: l'immagine si vede tutta, per gli
## stemmi), "categoria", "colore": Color, "titolo", "sottotitolo", "suggerimento"}]. Vuoto: le novita' spariscono.
func set_news(items: Array) -> void:
	if _news == null:
		return
	for c in _news.get_children():
		c.queue_free()
	_news.visible = not items.is_empty()
	if items.is_empty():
		return
	var head_panel := PanelContainer.new()
	head_panel.add_theme_stylebox_override("panel", _news_box(false))
	head_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_news.add_child(head_panel)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	head_panel.add_child(head)
	var title := Label.new()
	title.text = Lang.t("Novità del turno") + ("  · %d" % items.size() if items.size() > 1 else "")
	title.add_theme_font_size_override("font_size", 8)
	title.add_theme_color_override("font_color", Color("f0dca8"))
	if UiTheme.crisp_text_bold() != null:
		title.add_theme_font_override("font", UiTheme.crisp_text_bold())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	var clear := Button.new()
	clear.flat = true
	clear.text = Lang.t("Segna come lette")
	clear.focus_mode = Control.FOCUS_NONE
	clear.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clear.add_theme_font_size_override("font_size", 6)
	clear.add_theme_color_override("font_color", Color("e3c06f"))
	clear.add_theme_color_override("font_hover_color", Color("f6e6bd"))
	for st in ["normal", "hover", "pressed", "focus"]:
		clear.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	clear.pressed.connect(func() -> void: news_cleared.emit())
	head.add_child(clear)
	var shown := mini(MOD_NEWS_MAX, items.size())
	for i in shown:
		var it: Dictionary = items[i]
		if i == shown - 1:
			it = it.duplicate()
			it["ultima"] = true   # la rosa dei venti chiude la colonna in basso a sinistra
		_news.add_child(_news_card(it, i))
	if items.size() > MOD_NEWS_MAX:
		var more := Label.new()
		more.text = Lang.t("+%d altre: chiudi quelle lette per vederle") % (items.size() - MOD_NEWS_MAX)
		more.add_theme_font_size_override("font_size", 6)
		more.add_theme_color_override("font_color", Color("ead9b0"))
		more.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.02, 0.9))
		more.add_theme_constant_override("outline_size", 2)
		more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_news.add_child(more)
	if is_inside_tree():
		_layout_modern(get_viewport().get_visible_rect().size)


func _news_box(hover: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.2, 0.14, 0.08, 0.96) if hover else Color(0.13, 0.09, 0.05, 0.94)
	sb.border_color = Color(0.89, 0.75, 0.44, 0.75) if hover else Color(0.79, 0.64, 0.36, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.anti_aliasing = true
	sb.content_margin_left = 5
	sb.content_margin_right = 4
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


func _news_card(item: Dictionary, index: int) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "Novita%d" % index
	var tex: Texture2D = item.get("immagine", null)
	var normal := _news_style(false, tex, bool(item.get("intera", false)))
	var over := _news_style(true, tex, bool(item.get("intera", false)))
	card.add_theme_stylebox_override("panel", normal)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.tooltip_text = str(item.get("suggerimento", ""))
	card.mouse_entered.connect(func() -> void: card.add_theme_stylebox_override("panel", over))
	card.mouse_exited.connect(func() -> void: card.add_theme_stylebox_override("panel", normal))
	card.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			news_pressed.emit(index)
			card.accept_event())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var frame := Panel.new()
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color("1d140c")
	fs.set_corner_radius_all(4)
	fs.anti_aliasing = true
	frame.add_theme_stylebox_override("panel", fs)
	frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	frame.custom_minimum_size = MOD_NEWS_THUMB
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(frame)
	if tex != null:
		var thumb := TextureRect.new()
		thumb.texture = tex
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if bool(item.get("intera", false)) else TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumb.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		thumb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3 if bool(item.get("intera", false)) else 0)
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(thumb)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	var cat := Label.new()
	cat.text = str(item.get("categoria", "")).to_upper()
	cat.add_theme_font_size_override("font_size", 5)
	cat.add_theme_color_override("font_color", item.get("colore", Color("e3c06f")))
	if UiTheme.crisp_text_bold() != null:
		cat.add_theme_font_override("font", UiTheme.crisp_text_bold())
	cat.clip_text = true
	cat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(cat)
	var t := Label.new()
	t.text = str(item.get("titolo", ""))
	t.add_theme_font_size_override("font_size", 7)
	t.add_theme_color_override("font_color", Color("f6e6bd"))
	if UiTheme.crisp_text_bold() != null:
		t.add_theme_font_override("font", UiTheme.crisp_text_bold())
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(t)
	var sub := Label.new()
	sub.text = str(item.get("sottotitolo", ""))
	sub.add_theme_font_size_override("font_size", 6)
	sub.add_theme_color_override("font_color", Color("bfae88"))
	sub.clip_text = true
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.visible = sub.text != ""
	text.add_child(sub)
	var x := Button.new()
	x.flat = true
	x.text = "×"
	x.tooltip_text = Lang.t("Segna come letta")
	x.focus_mode = Control.FOCUS_NONE
	x.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	x.add_theme_font_size_override("font_size", 11)
	x.add_theme_color_override("font_color", Color("cdbb94"))
	x.add_theme_color_override("font_hover_color", Color("f6e6bd"))
	for st in ["normal", "hover", "pressed", "focus"]:
		var e := StyleBoxEmpty.new()
		e.content_margin_left = 2
		e.content_margin_right = 2
		x.add_theme_stylebox_override(st, e)
	x.pressed.connect(func() -> void: news_dismissed.emit(index))
	row.add_child(x)
	if bool(item.get("ultima", false)):
		_news_rose(card)
	return card


## Prova del 09/12/2026 (Federico): la carta della novita' con il fondo sfocato della sua immagine sotto il marrone, come
## le finestre. Gli stemmi (immagine «intera») restano sul fondo pieno: sfocati sarebbero solo una macchia.
func _news_style(hover: bool, tex: Texture2D, whole: bool) -> StyleBox:
	var flat := _news_box(hover)
	if tex == null or whole or not UiTheme.window_blur:
		return flat
	flat.bg_color.a = NEWS_VEIL_HOVER if hover else NEWS_VEIL
	var g := GalleriaBox.new()
	g.corners = false
	g.base = flat
	g.backdrop = UiTheme.blurred(tex)
	g.backdrop_zoom = 1.6
	g.backdrop_radius = 6.0
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		g.set_content_margin(side, flat.get_content_margin(side))
	return g


## Rosa dei venti nell'angolo in basso a sinistra dell'ultima carta delle novita' (Federico, 09/12/2026), con l'ombra
## morbida come quella della minimappa. Un Control vuoto prende il rettangolo del contenuto della carta; la rosa esce di
## quanto sono i margini, fino all'angolo esterno.
func _news_rose(card: PanelContainer) -> void:
	var rose_tex := painted_texture("angolo_rosa")
	if rose_tex == null:
		return
	var holder := Control.new()
	holder.name = "Rosa"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(holder)
	var box := card.get_theme_stylebox("panel")
	var ml := box.get_content_margin(SIDE_LEFT) if box != null else 0.0
	var mb := box.get_content_margin(SIDE_BOTTOM) if box != null else 0.0
	var shade_tex := soft_shadow(rose_tex)
	for k in 2:
		var r := TextureRect.new()
		r.texture = shade_tex if k == 0 else rose_tex
		r.flip_v = true
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_SCALE
		r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if k == 0:
			r.modulate = Color(0, 0, 0, 0.375)
		r.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		r.offset_left = -ml - 0.5
		r.offset_right = -ml - 0.5 + MOD_NEWS_ROSE
		r.offset_top = mb + 0.5 - MOD_NEWS_ROSE + (0.75 if k == 0 else 0.0)
		r.offset_bottom = mb + 0.5 + (0.75 if k == 0 else 0.0)
		holder.add_child(r)


## Cornice della striscia in basso (richiesta di Federico del 10/12/2026: «un angolo decorato anche alla barra in basso,
## nell'angolo in basso a destra, con la linea continua dorata per tutto il perimetro»): sopra le carte e i comandi, cosi' nulla
## la interrompe, il filo d'oro esterno pieno, la seconda riga velata 3 px dentro (come i pannelli Galleria) e la rosa dei venti
## del logo nell'angolo in basso a destra, con l'ombra morbida della minimappa. Un Control vuoto prende il rettangolo del
## contenuto del pannello; cornice e rosa escono di quanto sono i margini, fino al bordo esterno.
func _strip_frame(panel: PanelContainer, sb: StyleBoxFlat) -> void:
	var holder := Control.new()
	holder.name = "Cornice"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(holder)
	var ml := sb.content_margin_left
	var mr := sb.content_margin_right
	var mt := sb.content_margin_top
	var mb := sb.content_margin_bottom
	for k in 2:
		var line := Panel.new()
		line.name = "Filo" if k == 0 else "Riga"
		var ls := StyleBoxFlat.new()
		ls.draw_center = false
		ls.border_color = UiTheme.PANEL_EDGE if k == 0 else Color(0.79, 0.64, 0.36, 0.55)
		ls.set_border_width_all(1)
		ls.set_corner_radius_all(7 if k == 0 else 4)
		ls.anti_aliasing = true
		line.add_theme_stylebox_override("panel", ls)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.set_anchors_preset(Control.PRESET_FULL_RECT)
		var inset := 0.0 if k == 0 else 3.0
		line.offset_left = -ml + inset
		line.offset_top = -mt + inset
		line.offset_right = mr - inset
		line.offset_bottom = mb - inset
		holder.add_child(line)
	var rose_tex := painted_texture("angolo_rosa")
	if rose_tex == null:
		return
	var shade_tex := soft_shadow(rose_tex)
	for k in 2:
		var r := TextureRect.new()
		r.name = "OmbraRosa" if k == 0 else "Rosa"
		r.texture = shade_tex if k == 0 else rose_tex
		r.flip_h = true
		r.flip_v = true
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_SCALE
		r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if k == 0:
			r.modulate = Color(0, 0, 0, 0.375)
		r.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		var drop := 0.75 if k == 0 else 0.0
		r.offset_left = mr + 0.5 - MOD_STRIP_ROSE
		r.offset_right = mr + 0.5
		r.offset_top = mb + 0.5 - MOD_STRIP_ROSE + drop
		r.offset_bottom = mb + 0.5 + drop
		holder.add_child(r)


## Rettangoli dello schermo occupati dai blocchi fissi e dalla striscia (per tenerci fuori la scheda della regione).
func blocked_rects() -> Array:
	var out: Array = []
	if not moderna:
		return out
	if _cluster_panel != null:
		out.append(Rect2(_cluster.position, _cluster_panel.size.max(_cluster_panel.get_combined_minimum_size()) * ui_scale))
	if _side != null:
		out.append(side_rect())
	if _news != null and _news.visible:
		out.append(news_rect())
	if _strip != null and _strip.visible:
		out.append(Rect2(_strip.position, _strip_size * ui_scale))
	if _end_root != null:
		out.append(Rect2(_end_root.position, MOD_END * ui_scale))
	return out


## Saldo dell'anno sotto il tesoro (veste moderna): «+18.420 l'anno», verde se positivo, rosso se negativo.
func set_balance(delta: int, known: bool = true) -> void:
	if _balance == null:
		return
	_balance.visible = known
	_balance.text = Lang.t("%s l'anno") % (("+" if delta > 0 else "") + CampaignUiText.thousands(delta))
	_balance.add_theme_color_override("font_color", Color("a9d48a") if delta >= 0 else Color("ff9c8a"))


## Comandante dell'armata scelta nella striscia: {"ritratto": Texture2D, "nome", "stelle": int, "righe": PackedStringArray};
## vuoto = nessuno (flotta senza ammiraglio, agente, provincia).
func set_commander(d: Dictionary) -> void:
	if _cmd_box == null:
		return
	_cmd_box.visible = not d.is_empty()
	if d.is_empty():
		return
	if _cmd_portrait != null:
		_cmd_box.remove_child(_cmd_portrait)
		_cmd_portrait.queue_free()
		_cmd_portrait = null
	var tex: Texture2D = d.get("ritratto")
	if tex != null:
		_cmd_portrait = UiTheme.portrait(tex, Vector2(33, 49))
		_cmd_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_cmd_box.add_child(_cmd_portrait)
		_cmd_box.move_child(_cmd_portrait, 0)
	_cmd_name.text = str(d.get("nome", ""))
	var stars := int(d.get("stelle", 0))
	_cmd_stars.text = "★".repeat(clampi(stars, 0, 10))
	_cmd_stars.visible = stars > 0
	_cmd_lines.text = "\n".join(PackedStringArray(d.get("righe", PackedStringArray())))
	if _cmd_status != null:
		_cmd_status.text = str(d.get("stato", ""))
		_cmd_status.visible = _cmd_status.text != ""
	if moderna:
		_fit_strip()


func _on_bell() -> void:
	if _bell_count > 0:
		proposals_pressed.emit()
	elif moderna:
		report_pressed.emit()   # il medaglione delle spie apre solo gli agenti: il resoconto passa dalla campanella e dalle novita'
	else:
		info_pressed.emit(3)   # spie e messaggi: il registro dell'anno


## Carta di costruzione o addestramento nel gruppo: cornice d'ottone con il disegno dipinto, o l'icona della prima voce
## in coda (set_cards). Restituisce l'icona, che riceve i clic; la carta dell'originale resta come riferimento in `meta`.
func _modern_card(parent: Control, painted: String, original: String, tip: String) -> TextureRect:
	var well := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiTheme.PAPER
	sb.border_color = BRASS
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	well.add_theme_stylebox_override("panel", sb)
	well.custom_minimum_size = MOD_ICON
	well.clip_contents = true
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(well)
	var frame := TextureRect.new()   # non si vede: tiene la carta dell'originale e il disegno, come nella barra
	frame.visible = false
	frame.set_meta("carta", _tex(original, 1))
	var art: Texture2D = painted_texture(painted)
	frame.set_meta("disegno", art if art != null else _tex(original, 1))
	well.add_child(frame)
	if painted == "carta_build":
		_build_frame = frame
	else:
		_train_frame = frame
	var r := TextureRect.new()
	r.position = Vector2(1, 1)
	r.size = MOD_ICON - Vector2(2, 2)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.texture = frame.get_meta("disegno")
	r.tooltip_text = tip
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	r.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	well.add_child(r)
	return r


## Pulsante a icona del gruppo (variante "HudButton" del tema): l'icona e' disegnata a codice, nitida a ogni scala.
## Fondo dei pulsanti quadrati del gruppo (tavola: velo chiaro al 6%, filo d'ottone al 35%, angoli di 10 px).
## Barra laterale flottante a sinistra, sotto la minimappa (Federico, 12/12/2026): i pulsanti a icona in colonna in un
## pannello di legno, e sotto una linguetta per chiuderla; chiusa resta solo la linguetta per riaprirla e le novita' del
## turno scorrono a sinistra. Lo stato si ricorda in SIDE_STATE_FILE. Restituisce la colonna dove vanno i pulsanti.
func _build_side_bar() -> VBoxContainer:
	_side = Control.new()
	_side.name = "BarraLaterale"
	_side.theme = _cluster.theme
	_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_side)
	_side_box = VBoxContainer.new()
	_side_box.add_theme_constant_override("separation", 3)
	_side_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_side.add_child(_side_box)
	_side_panel = PanelContainer.new()
	_side_panel.add_theme_stylebox_override("panel", UiTheme.wood_box(7, 5))
	_side_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_side_box.add_child(_side_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	_side_panel.add_child(col)
	var tab := Vector2(MOD_BAR_ICON.x + 10.0, 14)
	_side_close = _icon_button("prec", Lang.t("Chiudi la barra dei pulsanti"), func() -> void: _set_side_open(false), tab)
	_side_close.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_side_box.add_child(_side_close)
	_side_open_tab = _icon_button("succ", Lang.t("Apri la barra dei pulsanti (militare, alleanze, economia, agenti, famiglia, regnanti, notifiche, menu)"), func() -> void: _set_side_open(true), Vector2(14, MOD_BAR_ICON.y))
	_side_open_tab.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_side_box.add_child(_side_open_tab)
	return col


## Apre o chiude la barra laterale; `remember`: scrive lo stato in SIDE_STATE_FILE.
func _set_side_open(open: bool, remember: bool = true) -> void:
	if _side == null:
		return
	_side_panel.visible = open
	_side_close.visible = open
	_side_open_tab.visible = not open
	if remember:
		var cfg := ConfigFile.new()
		cfg.load(SIDE_STATE_FILE)
		cfg.set_value("barra_laterale", "aperta", open)
		cfg.save(SIDE_STATE_FILE)
	if is_inside_tree() and _strip != null and _end_root != null:   # durante la costruzione il resto non c'e' ancora
		_layout_modern(get_viewport().get_visible_rect().size)


static func _load_side_open() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SIDE_STATE_FILE) != OK:
		return true
	return bool(cfg.get_value("barra_laterale", "aperta", true))


## Vero se la barra laterale e' aperta.
func side_open() -> bool:
	return _side != null and _side_panel.visible


## Rettangolo dello schermo della barra laterale (pannello o linguetta).
func side_rect() -> Rect2:
	if _side == null:
		return Rect2()
	return Rect2(_side.position, _side_size() * ui_scale)


## Misura della barra (non scalata) secondo lo stato: pannello e linguetta, o la sola linguetta. Calcolata dai figli
## visibili perche' la misura minima dei contenitori si aggiorna solo al fotogramma dopo.
func _side_size() -> Vector2:
	if _side_panel.visible:
		var p := _side_panel.get_combined_minimum_size()
		var c := _side_close.get_combined_minimum_size()
		return Vector2(maxf(p.x, c.x), p.y + c.y + 3.0)
	return _side_open_tab.get_combined_minimum_size()


## Spazi uguali ed elastici tra i pulsanti della fila: il primo tocca il bordo sinistro della minimappa, l'ultimo il destro.
static func _spread_row(row: HBoxContainer) -> void:
	var kids := row.get_children()
	for i in range(kids.size() - 1, 0, -1):
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(gap)
		row.move_child(gap, i)


## `tight`: per le icone a immagine piena, margine di 1 punto (l'immagine riempie il quadrato dentro il filo).
static func square_box(hover: bool, tight: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.93, 0.75, 0.16 if hover else 0.06)
	sb.border_color = Color(0.89, 0.75, 0.44, 0.7) if hover else Color(0.79, 0.64, 0.36, 0.35)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.anti_aliasing = true
	sb.content_margin_left = 1 if tight else 1.5
	sb.content_margin_right = 1 if tight else 1.5
	sb.content_margin_top = 1 if tight else 2
	sb.content_margin_bottom = 1 if tight else 2
	return sb


## Icone a immagine piena dei pulsanti sotto la minimappa (Federico, 11/12/2026): quadrate, dipinte con l'IA locale e
## preparate da tools/prepara_icone_pulsanti.py (angoli gia' arrotondati) in assets/ui/veste/pulsanti/<nome>.webp. Lette
## come file grezzi (importer keep, come i segnalini) con le mipmap: a schermo sono 22 punti. Null se il file manca:
## allora restano il simbolo dipinto o il glifo disegnato.
const BUTTON_ICON_DIR := "res://assets/ui/veste/pulsanti/"
const BUTTON_ICONS := {"military": "militare", "alliance": "alleanze", "economy": "economia", "spy": "spie",
	"heirs": "eredi", "corona": "sovrani", "campana": "notifiche", "menu": "menu"}
static var _button_icons := {}
static func button_icon(name: String) -> Texture2D:
	if name == "":
		return null
	if _button_icons.has(name):
		return _button_icons[name]
	var tex: Texture2D = null
	var path := BUTTON_ICON_DIR + name + ".webp"
	if FileAccess.file_exists(path):
		var img := Image.new()
		if img.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) == OK and not img.is_empty():
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	_button_icons[name] = tex
	return tex


## «Fine anno» della tavola: rosso in sfumatura, doppio filo d'oro, titolo e rosa dei venti in basso a destra.
func _end_plate(button: Control) -> Control:
	var plate := Panel.new()
	plate.name = "Targa"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("8b2617")
	sb.border_color = Color("e0b866")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(7)
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 0   # niente ombre portate (richiesta di Federico, 29/11/2026: «troppe ombreggiature»)
	sb.shadow_offset = Vector2(0, 2)
	sb.anti_aliasing = true
	plate.add_theme_stylebox_override("panel", sb)
	plate.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g := Gradient.new()
	g.set_color(0, Color("a8321f"))
	g.set_color(1, Color("6e190f"))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	tex.width = 4
	tex.height = 64
	var shade := TextureRect.new()
	shade.texture = tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(shade)
	var light := ColorRect.new()
	light.color = Color(1.0, 0.86, 0.7, 0.35)
	light.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	light.offset_top = 1
	light.offset_bottom = 1.6
	light.offset_left = 4
	light.offset_right = -4
	light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(light)
	var rim := Panel.new()   # filo d'oro sopra la sfumatura (i figli ritagliati coprirebbero il bordo del pannello)
	var rim_sb := StyleBoxFlat.new()
	rim_sb.draw_center = false
	rim_sb.border_color = Color("e0b866")
	rim_sb.set_border_width_all(1)
	rim_sb.set_corner_radius_all(7)
	rim_sb.anti_aliasing = true
	rim.add_theme_stylebox_override("panel", rim_sb)
	rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(rim)
	# veste Galleria (Federico, 08/12/2026): seconda riga d'oro dentro il bordo e la rosa dei venti nell'angolo in basso a destra
	var inner := Panel.new()
	inner.name = "Riga"
	var inner_sb := StyleBoxFlat.new()
	inner_sb.draw_center = false
	inner_sb.border_color = Color(0.88, 0.72, 0.4, 0.55)
	inner_sb.set_border_width_all(1)
	inner_sb.set_corner_radius_all(4)
	inner_sb.anti_aliasing = true
	inner.add_theme_stylebox_override("panel", inner_sb)
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 2.5
	inner.offset_top = 2.5
	inner.offset_right = -2.5
	inner.offset_bottom = -2.5
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(inner)
	var rose_tex := painted_texture("angolo_rosa")
	if rose_tex != null:
		var rose := TextureRect.new()
		rose.name = "Rosa"
		rose.texture = rose_tex
		rose.flip_h = true
		rose.flip_v = true
		rose.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rose.stretch_mode = TextureRect.STRETCH_SCALE
		rose.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rose.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rose.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		rose.offset_left = -END_ROSE
		rose.offset_top = -END_ROSE
		rose.offset_right = 0.5
		rose.offset_bottom = 0.5
		plate.add_child(rose)
	button.mouse_entered.connect(func() -> void: shade.modulate = Color(1.15, 1.1, 1.05))
	button.mouse_exited.connect(func() -> void: shade.modulate = Color.WHITE)
	return plate


## Tasto da tastiera disegnato come nella tavola (filo chiaro, fondo velato).
static func key_cap(text: String, color: Color = Color("f6e2b0"), back: Color = Color(0, 0, 0, 0.25), line: Color = Color(0.96, 0.89, 0.69, 0.5)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 6)
	l.add_theme_color_override("font_color", color)
	var sb := StyleBoxFlat.new()
	sb.bg_color = back
	sb.border_color = line
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	sb.content_margin_top = 0
	sb.content_margin_bottom = 1
	l.add_theme_stylebox_override("normal", sb)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _icon_button(kind: String, tip: String, action: Callable, size: Vector2 = MOD_ICON) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(action)
	var full := button_icon(str(BUTTON_ICONS.get(kind, "")))
	for state in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, square_box(state != "normal", full != null))
	if full != null:
		# icona a immagine piena dentro il filo del pulsante (11/12/2026)
		var pic := TextureRect.new()
		pic.texture = full
		pic.set_anchors_preset(Control.PRESET_FULL_RECT)
		pic.offset_left = 1
		pic.offset_top = 1
		pic.offset_right = -1
		pic.offset_bottom = -1
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pic)
		return b
	var glyph := Control.new()
	glyph.set_anchors_preset(Control.PRESET_CENTER)
	var g := minf(MOD_GLYPH, minf(size.x, size.y) - 2.0)
	glyph.offset_left = -g / 2.0
	glyph.offset_right = g / 2.0
	glyph.offset_top = -g / 2.0
	glyph.offset_bottom = g / 2.0
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.draw.connect(func() -> void: _draw_glyph(glyph, kind))
	b.add_child(glyph)
	return b


static func _draw_glyph(c: Control, kind: String) -> void:
	var s := c.size
	var m := s / 2.0
	var ink := UiTheme.WOOD_TEXT
	var u := minf(s.x, s.y) / 24.0
	var w := maxf(0.7, 1.6 * u)
	# tracciati della tavola (riquadro 24x24, tratto 1,6)
	var path := func(pts: Array, closed: bool = false) -> void:
		var p := PackedVector2Array()
		for q in pts:
			p.append((q as Vector2) * u)
		if closed:
			p.append(p[0])
		c.draw_polyline(p, ink, w, true)
	match kind:
		"corona":
			path.call([Vector2(3, 8), Vector2(7, 12), Vector2(12, 5), Vector2(17, 12), Vector2(21, 8), Vector2(19, 19), Vector2(5, 19)], true)
		"campana":
			c.draw_arc(Vector2(12, 11) * u, 6.0 * u, PI, TAU, 18, ink, w, true)
			path.call([Vector2(6, 11), Vector2(6, 16), Vector2(4, 18), Vector2(20, 18), Vector2(18, 16), Vector2(18, 11)])
			c.draw_arc(Vector2(12, 20) * u, 2.0 * u, 0.0, PI, 10, ink, w, true)
		"menu":
			for y in [7.0, 12.0, 17.0]:
				path.call([Vector2(4, y), Vector2(20, y)])
		"meno", "piu":
			path.call([Vector2(5, 12), Vector2(19, 12)])
			if kind == "piu":
				path.call([Vector2(12, 5), Vector2(12, 19)])
		"prec", "succ":
			var d := -1.0 if kind == "prec" else 1.0
			c.draw_polyline(PackedVector2Array([m + Vector2(-2.5 * d, -6) * u, m + Vector2(3 * d, 0) * u, m + Vector2(-2.5 * d, 6) * u]), ink, w, true)
		"aiuto":
			c.draw_arc(m, 8.0 * u, 0.0, TAU, 32, ink, w, true)
			c.draw_arc(m + Vector2(0, -2.5) * u, 3.0 * u, PI * 1.05, PI * 2.25, 16, ink, w, true)
			c.draw_line(m + Vector2(0.6, 0.6) * u, m + Vector2(0, 2.6) * u, ink, w, true)
			c.draw_circle(m + Vector2(0, 5.2) * u, w * 0.7, ink)


## Cornice della minimappa: con la veste nuova un filo sottile e nessuna fascia a destra (richiesta di Federico
## dell'11/11/2026: «ridurre i bordi»); con la barra dell'originale restano le misure di prima.
func _mini_frame() -> float:
	return 1.0 if veste_nuova else MINI_FRAME


func _mini_side() -> float:
	return 0.0 if veste_nuova else MINI_SIDE


func _build_minimap() -> void:
	_minimap = Control.new()
	_minimap.size = Vector2(MINI_W + _mini_frame() * 2.0 + _mini_side(), MINI_H + _mini_frame() * 2.0)
	_minimap.mouse_filter = Control.MOUSE_FILTER_STOP
	_minimap.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_minimap.gui_input.connect(_on_minimap_input)
	add_child(_minimap)
	var frame := Panel.new()
	frame.size = _minimap.size
	frame.add_theme_stylebox_override("panel", _stone_style())
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.add_child(frame)
	_mini_rect = TextureRect.new()
	_mini_rect.position = Vector2(_mini_frame(), _mini_frame())
	_mini_rect.size = Vector2(MINI_W, MINI_H)
	_mini_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mini_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_mini_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.add_child(_mini_rect)
	_mini_overlay = Control.new()
	_mini_overlay.size = _minimap.size
	_mini_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mini_overlay.draw.connect(_draw_minimap_overlay)
	_minimap.add_child(_mini_overlay)
	_compass = Control.new()
	_compass.size = COMPASS
	_compass.position = Vector2(_mini_frame() + 3.0, _mini_frame() + MINI_H - COMPASS.y - 3.0)
	_compass.mouse_filter = Control.MOUSE_FILTER_STOP
	_compass.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_compass.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # bussola dipinta a 128 px
	_compass.visible = false
	_compass.draw.connect(_draw_compass)
	_compass.gui_input.connect(_on_compass_input)
	_compass.mouse_entered.connect(_on_compass_hover.bind(true))
	_compass.mouse_exited.connect(_on_compass_hover.bind(false))
	_minimap.add_child(_compass)


## Bussola dei luoghi leggendari: `shown` la mostra (solo sulla mappa del mondo), `on` = medaglioni tutti aperti.
func set_sites_button(shown: bool, on: bool, tip: String) -> void:
	if _compass == null:
		return
	_compass.visible = shown
	_compass_on = on
	_compass.tooltip_text = tip
	_compass.queue_redraw()


func sites_button() -> Control:
	return _compass


func help_hint() -> Label:
	return _help_hint


func _on_compass_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		sites_pressed.emit()
		_compass.accept_event()


func _on_compass_hover(on: bool) -> void:
	_compass_hover = on
	_compass.queue_redraw()


## Rosa dei venti senza disco ne' anello (richiesta di Federico del 28/11/2026): un'ombra morbida la stacca dalla
## minimappa; al passaggio del mouse si schiarisce, accesa (medaglioni aperti) poggia su un alone d'ambra e resta chiara.
func _draw_compass() -> void:
	var c := _compass
	var s := c.size
	var m := s / 2.0
	var lit := _compass_on or _compass_hover
	var r := s.x / 2.0
	for i in range(6, 0, -1):
		var k := float(i) / 6.0
		if _compass_on:
			c.draw_circle(m, r * (0.55 + 0.45 * k), Color(1.0, 0.72, 0.28, 0.10 + 0.22 * (1.0 - k)))
		else:
			c.draw_circle(m, r * (0.45 + 0.5 * k), Color(0.05, 0.03, 0.02, 0.07 + 0.10 * (1.0 - k)))
	var painted := painted_texture("bussola")
	if painted != null:
		# rosa dei venti dipinta (assets/ui/veste/bussola.webp, tools/prepara_simboli_luoghi.py): piu' chiara se accesa
		var side := s.x * (1.0 if _compass_on else 0.94)
		var tint := Color(1.35, 1.25, 1.05) if _compass_on else (Color(1.2, 1.15, 1.05) if _compass_hover else Color.WHITE)
		c.draw_texture_rect(painted, Rect2(m - Vector2(side, side) / 2.0, Vector2(side, side)), false, tint)
		return
	var ink := BRASS.lightened(0.3) if lit else BRASS
	var tip_len := s.x * 0.37
	var side_len := s.x * 0.20
	var half := s.x * 0.10
	for d in [Vector2.RIGHT, Vector2.LEFT]:
		_compass_point(c, m, d, side_len, half * 0.8, ink.darkened(0.25))
	_compass_point(c, m, Vector2.DOWN, tip_len, half, ink)
	_compass_point(c, m, Vector2.UP, tip_len, half, COMPASS_NORTH.lightened(0.2) if lit else COMPASS_NORTH)
	c.draw_circle(m, 1.6, WOOD_DARK)
	c.draw_circle(m, 0.9, ink)


## Una punta della rosa dei venti: triangolo dal centro (base larga `half` per lato) fino a `length` nella direzione `d`.
func _compass_point(c: Control, m: Vector2, d: Vector2, length: float, half: float, color: Color) -> void:
	var side := Vector2(-d.y, d.x) * half
	c.draw_colored_polygon(PackedVector2Array([m + d * length, m + side, m - side]), color)


func _draw_minimap_overlay() -> void:
	if _mini_quad.size() < 3:
		return
	var pts := PackedVector2Array()
	var clip := Rect2(Vector2.ZERO, Vector2(MINI_W, MINI_H))
	for p in _mini_quad:
		pts.append(Vector2(clampf(p.x, clip.position.x, clip.end.x), clampf(p.y, clip.position.y, clip.end.y)) + Vector2(_mini_frame(), _mini_frame()))
	pts.append(pts[0])
	_mini_overlay.draw_polyline(pts, VIEW, 1.5, true)


func _on_minimap_input(event: InputEvent) -> void:
	var press := event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	var drag := event is InputEventMouseMotion and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if not press and not drag:
		return
	var local: Vector2 = (event as InputEventMouse).position - Vector2(_mini_frame(), _mini_frame())
	if local.x < 0.0 or local.y < 0.0 or local.x > MINI_W or local.y > MINI_H:
		return
	minimap_pressed.emit(Vector2(local.x / MINI_W * _map_size.x, local.y / MINI_H * _map_size.y))
	_minimap.accept_event()


func _on_card_input(event: InputEvent, which: String) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if which == "build":
			build_pressed.emit()
		else:
			train_pressed.emit()


## Carta di costruzione o addestramento: l'immagine dell'originale a misura (cliccabile) e sopra, nel suo riquadro nero,
## l'icona della prima voce in coda quando c'e'. Restituisce l'icona (riceve i clic e il suggerimento).
func _card(pos: Vector2, frame_path: String, tip: String) -> TextureRect:
	var frame := TextureRect.new()
	frame.texture = _tex(frame_path, 1)
	frame.position = pos
	frame.size = CARD_SIZE
	frame.stretch_mode = TextureRect.STRETCH_SCALE
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.tooltip_text = tip
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	frame.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_bar.add_child(frame)
	if frame_path.contains("build"):
		_build_frame = frame
	else:
		_train_frame = frame
	var well := Panel.new()   # fondo chiaro come i pannelli (richiesta di Federico, 2026-11-10: non nero)
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiTheme.PAPER
	sb.border_color = UiTheme.PANEL_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	well.add_theme_stylebox_override("panel", sb)
	well.position = pos + CARD_INNER.position
	well.size = CARD_INNER.size
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.visible = frame.texture == null
	var inset := Vector2.ZERO
	if veste_nuova:
		# la carta di pietra dell'originale non si disegna: dentro una cornice d'ottone sta il disegno dipinto (ADR-040)
		# oppure, se manca, quello dell'originale ritagliato dalla sua carta
		var art: Texture2D = painted_texture("carta_build" if frame_path.contains("build") else "carta_trainunit")
		if art == null and frame.texture != null:
			var crop := AtlasTexture.new()
			crop.atlas = frame.texture
			crop.region = Rect2(CARD_INNER.position, CARD_INNER.size - Vector2(2, 0))   # senza il filo di pietra a destra
			art = crop
		if art != null:
			if frame.texture != null:
				frame.set_meta("carta", frame.texture)
			frame.set_meta("disegno", art)
			frame.texture = null
		sb.border_color = BRASS
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		sb.shadow_color = OUTLINE
		sb.shadow_size = 1
		well.position = pos + NEW_CARD_WELL.position
		well.size = NEW_CARD_WELL.size
		well.visible = true
		inset = Vector2(1, 1)
	_bar.add_child(well)
	var r := TextureRect.new()
	r.position = inset
	r.size = well.size - inset * 2.0
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # il disegno dipinto e' 4 volte il riquadro
	r.tooltip_text = tip
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	r.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	well.add_child(r)
	frame.gui_input.connect(func(event: InputEvent) -> void: r.gui_input.emit(event))
	return r


func _arrow(pos: Vector2, size: Vector2, path: String, step: int) -> void:
	if veste_nuova:
		_wood_arrow(pos, size, step)
		return
	var b := TextureButton.new()
	b.texture_normal = _tex(path, 1)
	b.texture_pressed = _tex(path, 2)
	b.texture_hover = b.texture_pressed
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.position = pos
	b.size = size
	b.tooltip_text = (Lang.t("Provincia precedente") if step < 0 else Lang.t("Provincia successiva")) + Lang.t(" (tasti , e .; con Maiusc solo quelle con qualcosa in coda)")
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(func() -> void: cycle_province.emit(step))
	_bar.add_child(b)


func _plate_label(pos: Vector2, size: Vector2) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", PLATE_TEXT)
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	_bar.add_child(l)
	return l


func _small_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	# piu' bassi e con il carattere piu' piccolo (richiesta di Federico, 2026-11-13); nella barra scalata il carattere e'
	# quello nitido (MSDF) di UiTheme.crisp_theme, quindi resta definito anche piccolo
	b.add_theme_font_size_override("font_size", SMALL_BUTTON_FONT)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER   # non si allunga fino all'altezza del titolo della riga
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = UiTheme.BUTTON_BG_HOVER if state == "hover" else UiTheme.BUTTON_BG
		if state == "disabled":
			sb.bg_color = Color(UiTheme.BUTTON_BG, 0.35)   # spento: stesso ingombro, colore smorzato
		sb.content_margin_top = 0
		sb.content_margin_bottom = 1
		sb.content_margin_left = 4
		sb.content_margin_right = 4
		sb.set_corner_radius_all(2)
		if moderna:
			sb.border_color = UiTheme.BUTTON_BORDER_HOVER if state == "hover" else Color(UiTheme.BUTTON_BORDER, 0.8)
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(4)
			sb.content_margin_left = 6
			sb.content_margin_right = 6
		b.add_theme_stylebox_override(state, sb)
	return b


## Gruppo del pannello di rassegna: etichetta verticale a sinistra (se c'e') e le immagini; `highlight` = fondo scuro.
func _review_group(label: String, highlight: bool, tip: String = "", columns: int = 0) -> Container:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var holder: Control = row
	if highlight:
		var panel := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.93, 0.75, 0.08) if moderna else Color(0.36, 0.22, 0.10, 0.16)
		sb.border_color = Color(0.89, 0.75, 0.44, 0.45) if moderna else Color(0.36, 0.22, 0.10, 0.45)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(5)
		sb.set_content_margin_all(2)
		sb.content_margin_left = 3
		panel.add_theme_stylebox_override("panel", sb)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(row)
		holder = panel
	if label != "":
		var l := Label.new()
		l.text = label
		l.add_theme_font_size_override("font_size", 10)
		l.add_theme_color_override("font_color", UiTheme.WOOD_TEXT_FAINT if moderna else Color("5c1a10"))
		l.custom_minimum_size = Vector2(44, 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE if tip == "" else Control.MOUSE_FILTER_STOP
		l.tooltip_text = tip
		row.add_child(l)
	if columns > 0:
		var grid := GridContainer.new()
		grid.columns = columns
		grid.add_theme_constant_override("h_separation", -int(MOD_CARD_OVERLAP) if moderna else 3)
		grid.add_theme_constant_override("v_separation", 3 if moderna else 2)
		row.add_child(grid)
		_review_box.add_child(holder)
		return grid
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 3)
	flow.add_theme_constant_override("v_separation", 2)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(flow)
	_review_box.add_child(holder)
	return flow


## Gruppo affiancato agli altri (un'armata nel castello): etichetta sopra, voci sotto, in una cornice leggera. I gruppi
## stanno uno accanto all'altro e vanno a capo insieme quando non c'e' posto.
func _review_side_group(label: String, tip: String, count: int, item_width: float) -> Container:
	if _review_side_flow == null:
		_review_side_flow = HFlowContainer.new()
		_review_side_flow.add_theme_constant_override("h_separation", 5)
		_review_side_flow.add_theme_constant_override("v_separation", 3)
		_review_side_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_review_box.add_child(_review_side_flow)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.93, 0.75, 0.06) if moderna else Color(0.36, 0.22, 0.10, 0.10)
	sb.border_color = Color(0.89, 0.75, 0.44, 0.40) if moderna else Color(0.36, 0.22, 0.10, 0.40)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(1)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	panel.add_theme_stylebox_override("panel", sb)
	panel.tooltip_text = tip if tip.begins_with(label) else (label + ("\n" + tip if tip != "" else ""))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 2)
	flow.add_theme_constant_override("v_separation", 2)
	var per_row := clampi(ceili(float(count) / 2.0), 1, SIDE_GROUP_ROW)
	flow.custom_minimum_size = Vector2(float(per_row) * item_width + float(per_row - 1) * 2.0, 0)
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(flow)
	_review_side_flow.add_child(panel)
	return flow


func _review_item(item: Dictionary, index: int) -> Control:
	if moderna and item.get("immagine") != null and (item.has("armi") or item.has("armatura")):
		return _unit_card_modern(item, index)
	if bool(item.get("separatore", false)):
		# riga verticale tra le voci in coda e gli edifici costruiti
		var gap := Control.new()
		var gap_size: Vector2 = item.get("misura", Vector2(7, 40))
		gap.custom_minimum_size = gap_size
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var line := ColorRect.new()
		line.color = Color(INK, 0.45)
		line.position = Vector2(floorf(gap_size.x / 2.0), 3)
		line.size = Vector2(1, gap_size.y - 6)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gap.add_child(line)
		return gap
	var tex: Texture2D = item.get("immagine")
	var size: Vector2 = item.get("misura", Vector2(56, 41))
	var holder := Control.new()
	holder.custom_minimum_size = size
	holder.tooltip_text = str(item.get("suggerimento", ""))
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if tex != null:
		var pic := TextureRect.new()
		pic.texture = tex
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(pic)
	var badge: Texture2D = item.get("distintivo")
	if badge != null:
		# pennacchio del comandante (corona del re, insegna di erede e principi, del generale) sulla carta
		var flag := TextureRect.new()
		flag.texture = badge
		flag.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		flag.size = BADGE_SIZE_NEW if veste_nuova else BADGE_SIZE
		flag.position = Vector2(-2.0, -2.0)   # in alto a sinistra (richiesta di Federico dell'11/11/2026)
		flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flag.name = "Distintivo"
		holder.add_child(flag)
	var caption := str(item.get("didascalia", ""))
	# carta di un'unita' (ha i campi dei potenziamenti): il numero dei soldati va in basso a destra, un 20% piu' piccolo, e in
	# basso a sinistra stanno scudo e spada uno sopra l'altro (richiesta di Federico, 2026-11-13)
	var unit_card := tex != null and (item.has("armi") or item.has("armatura"))
	if caption != "" or tex == null:
		var l := Label.new()
		l.text = caption if caption != "" else str(item.get("suggerimento", "?")).get_slice("\n", 0)
		# numeri delle truppe nitidi (richiesta di Federico, 2026-11-10): grassetto MSDF, piu' grande, contorno pieno
		l.add_theme_font_size_override("font_size", UNIT_NUMBER_SIZE if unit_card else (11 if tex != null else 9))
		l.add_theme_color_override("font_color", Color.WHITE if tex != null else INK)
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 1.0))
		l.add_theme_constant_override("outline_size", (0 if unit_card else 4) if tex != null else 0)
		if unit_card and UiTheme.crisp_text_bold() != null:
			# copia nitida senza contorni sovrapposti: a corpo 9 senza contorno il carattere variabile mostra puntini spuri
			l.add_theme_font_override("font", UiTheme.crisp_text_bold())
		elif tex != null and UiTheme.crisp_bold_font() != null:
			l.add_theme_font_override("font", UiTheme.crisp_bold_font())
		# didascalia sul piede dell'immagine: posizione fissa dall'alto (con le ancore in basso finiva sotto la carta,
		# perche' il contenitore cresce dopo, fino alla sua misura minima)
		if unit_card:
			# numero piccolo nitido: niente contorno (a questa misura chiude le cifre), su una targhetta scura semitrasparente
			# larga quanto le cifre, in basso a destra
			l.add_theme_stylebox_override("normal", StyleBoxEmpty.new())   # senza i margini del tema: si misura solo il testo
			var label_size := l.get_combined_minimum_size()
			var font := UiTheme.crisp_text_bold()
			var digits_w := font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UNIT_NUMBER_SIZE).x if font != null else label_size.x
			var plate_size := Vector2(ceilf(digits_w) + 4.0, UNIT_NUMBER_SIZE + 3.0)
			var plate := Panel.new()
			var plate_sb := StyleBoxFlat.new()
			plate_sb.bg_color = Color(0.10, 0.06, 0.03, 0.72)
			plate_sb.set_corner_radius_all(2)
			plate.add_theme_stylebox_override("panel", plate_sb)
			plate.size = plate_size
			plate.position = Vector2(size.x - plate_size.x, size.y - plate_size.y).round()
			plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
			plate.name = "Targhetta"
			holder.add_child(plate)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			# il carattere nitido ha una riga alta: l'etichetta prende la sua misura minima e si centra sulla targhetta
			l.size = label_size
			l.position = (plate.position + plate_size / 2.0 - label_size / 2.0).round()
		elif tex != null:
			l.position = Vector2(1, size.y - 16)
		else:
			l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF if tex != null else TextServer.AUTOWRAP_WORD_SMART
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.name = "Uomini"
		holder.add_child(l)
	# potenziamenti dagli edifici (richiesta di Federico, 2026-11-13), in basso a sinistra al posto del numero (che sta sul
	# lato opposto). Un'icona sola che mostra i due valori (richiesta di Federico, 2026-11-26): uno scudo con il bordo nel
	# metallo dell'armatura e, sul campo scuro, una spada nel metallo delle armi (ferro, bronzo, argento, oro). A livello 0
	# il bordo e' di legno scuro e la spada non c'e'.
	if unit_card:
		var emblem := upgrade_emblem(int(item.get("armatura", 0)), int(item.get("armi", 0)))
		if emblem != null:
			var mark := _upgrade_mark(emblem, UPGRADE_EMBLEM_SIZE)
			mark.position = Vector2(1.0, size.y - UPGRADE_EMBLEM_SIZE.y - 1.0)
			mark.name = "Potenziamenti"
			holder.add_child(mark)
	if bool(item.get("scelta", false)):
		# voce scelta per essere separata: cornice dorata sotto l'immagine
		var frame := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.85, 0.3, 0.28)
		sb.border_color = Color(0.85, 0.62, 0.12)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(4)
		frame.add_theme_stylebox_override("panel", sb)
		frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.show_behind_parent = false
		holder.add_child(frame)
		holder.move_child(frame, 0)
	holder.gui_input.connect(_on_card_gui_input.bind(index))
	holder.set_meta("voce", index)
	holder.add_to_group(REVIEW_CARD_GROUP)
	return holder


## Clic, clic destro e trascinamento di una voce del pannello di rassegna. Il controllo premuto riceve anche i movimenti e
## il rilascio fuori dal suo rettangolo, quindi il trascinamento puo' finire sulla mappa.
func _on_card_gui_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			card_info.emit(index)
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_card_press = index
			_card_press_pos = mb.global_position
			_card_dragging = false
			return
		if _card_press == index:
			if _card_dragging:
				card_drag_released.emit(index)
			else:
				card_pressed.emit(index)
		_card_press = -1
		_card_dragging = false
	elif event is InputEventMouseMotion and _card_press == index:
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			return
		if not _card_dragging and mm.global_position.distance_to(_card_press_pos) > CARD_DRAG_THRESHOLD:
			_card_dragging = true
			card_drag_started.emit(index)
		if _card_dragging:
			card_drag_moved.emit(index)


## Indice della voce del pannello di rassegna sotto il punto `point` (viewport), -1 se non ce n'e' (ADR-147: carta lasciata
## su un'altra carta della stessa armata).
func review_card_at(point: Vector2) -> int:
	if not is_inside_tree():
		return -1
	for node in get_tree().get_nodes_in_group(REVIEW_CARD_GROUP):
		var c := node as Control
		if c == null or c.is_queued_for_deletion() or not c.is_visible_in_tree() or not is_ancestor_of(c):
			continue
		if c.get_global_rect().has_point(point):
			return int(c.get_meta("voce", -1))
	return -1


## Vero se il punto `point` (viewport) sta sulla barra in basso o sulla minimappa.
func covers(point: Vector2) -> bool:
	if moderna:
		var group := _cluster_panel.size.max(_cluster_panel.get_combined_minimum_size()) if _cluster_panel != null else Vector2.ZERO
		if _cluster_panel != null and Rect2(_cluster.position, group * ui_scale).has_point(point):
			return true
		if _side != null and side_rect().has_point(point):
			return true
		if _news != null and _news.visible and news_rect().has_point(point):
			return true
		if _end_root != null and Rect2(_end_root.position, MOD_END * ui_scale).has_point(point):
			return true
		if _hint != null and _hint.visible and Rect2(_hint.position, _hint.size * ui_scale).has_point(point):
			return true
		return _strip != null and _strip.visible and Rect2(_strip.position, _strip_size * ui_scale).has_point(point)
	var pad := Vector2(_pad(), _pad())
	if _bar != null and Rect2(_bar.position - pad * ui_scale, (Vector2(BAR_W, BAR_H) + pad * 2.0) * ui_scale).has_point(point):
		return true
	return _minimap != null and Rect2(_minimap.position, _minimap.size * ui_scale).has_point(point)


## Pergamena del pannello di rassegna dentro una cornice di pietra (TOOLTIP_BACK dell'originale a nove parti).
func _review_style() -> StyleBox:
	if moderna:
		return UiTheme.wood_box(7, 0)   # striscia di legno scuro con filo d'ottone (tavola approvata)
	if veste_nuova:
		var paper := StyleBoxFlat.new()
		paper.bg_color = UiTheme.PAPER
		paper.border_color = UiTheme.PANEL_BORDER
		paper.set_border_width_all(1)
		paper.set_corner_radius_all(6)
		return paper
	var tex := _tex("campmap/TOOLTIP_BACK.BIF")
	if tex == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = UiTheme.PAPER
		flat.border_color = Color("6c6c6c")
		flat.set_border_width_all(4)
		return flat
	var s := StyleBoxTexture.new()
	s.texture = tex
	s.texture_margin_left = 14
	s.texture_margin_right = 14
	s.texture_margin_top = 12
	s.texture_margin_bottom = 12
	s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return s


## Cornice di pietra della minimappa, presa dal bordo di info_panel (pietra grigia dell'originale).
func _stone_style() -> StyleBox:
	if veste_nuova:
		var wood := StyleBoxFlat.new()
		wood.bg_color = Color("3a2718")
		wood.border_color = BRASS_DARK
		wood.set_border_width_all(1)
		wood.corner_radius_bottom_right = 4
		return wood
	var tex := _tex("campmap/info_panel.BIF")
	if tex == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color("6f7072")
		flat.border_color = Color("3d3e40")
		flat.set_border_width_all(2)
		return flat
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = Rect2(0, 36, 100, 79)
	var s := StyleBoxTexture.new()
	s.texture = atlas
	s.texture_margin_left = 5
	s.texture_margin_right = 5
	s.texture_margin_top = 4
	s.texture_margin_bottom = 4
	return s


func _flat_panel(size: Vector2) -> Panel:
	var p := Panel.new()
	p.size = size
	var s := StyleBoxFlat.new()
	s.bg_color = Color("6f7072")
	s.border_color = Color("3d3e40")
	s.set_border_width_all(2)
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


# --- veste nuova: legno, ottone e pergamena disegnati a codice --------------------------------------------------------


## Texture della veste nuova, se c'e' ed e' importata; altrimenti null.
## Ombra morbida di un'immagine con trasparenza: la sola alfa, sfocata (rimpicciolita e riallargata) e rinforzata, da
## colorare di nero con `modulate`. Per i fregi sottili d'oro che sul legno chiaro o sulla mappa si perderebbero.
static func soft_shadow(tex: Texture2D, size: int = 64, boost: float = 2.6) -> Texture2D:
	var img := tex.get_image()
	if img == null or img.is_empty():
		return null
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(size / 3, size / 3, Image.INTERPOLATE_LANCZOS)
	img.resize(size, size, Image.INTERPOLATE_CUBIC)
	for y in size:
		for x in size:
			var a := clampf(img.get_pixel(x, y).a * boost, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


static func skin_texture(name: String) -> Texture2D:
	var path := SKIN_DIR + name + ".webp"
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## Medaglione dipinto di un pulsante informativo (ADR-038): `assets/ui/veste/medaglione_<nome><stato>.webp`, 140x132, dai
## simboli generati con l'IA locale (`tools/prepara_medaglioni.py`). Stati: "" normale, "_sopra" col puntatore sopra,
## "_premuto". Sullo schermo e' largo da 50 a 80 punti: porta le riduzioni intermedie (mipmap), altrimenti rimpicciolito
## sgrana. Null se il file manca.
static func medallion_texture(name: String, state: String = "") -> Texture2D:
	return painted_texture("medaglione_" + name + state)


## Immagine dipinta della veste nuova (`assets/ui/veste/<nome>.webp`: medaglioni, carte, freccia, pennacchi; ADR-038 e
## 040) con le riduzioni intermedie (mipmap): sono molto piu' grandi della misura a schermo e senza sgranerebbero. Chi la
## mostra usa il filtro LINEAR_WITH_MIPMAPS. Null se il file manca: allora si usa l'immagine dell'originale.
static var _painted: Dictionary = {}
static func painted_texture(name: String) -> Texture2D:
	if _painted.has(name):
		return _painted[name] as Texture2D
	var tex := skin_texture(name)
	if tex != null:
		var img := tex.get_image()
		if img != null and not img.is_empty():
			if img.is_compressed():
				img.decompress()
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	_painted[name] = tex
	return tex


## Pennacchio del comandante per il percorso dell'originale (`campmap/is_king_mon.BIF`, `is_heir_mon`, `is_noble_mon`,
## `is_merc_mon`): con la veste nuova quello dipinto (`pennacchio_king.webp` ...), altrimenti, o se manca, quello
## dell'installazione. Null se non c'e' nessuno dei due.
static func pennant_texture(original_path: String) -> Texture2D:
	if original_path == "":
		return null
	if veste_nuova:
		var kind := original_path.get_file().get_basename().trim_prefix("is_").trim_suffix("_mon")
		var painted := painted_texture("pennacchio_" + kind)
		if painted != null:
			return painted
	if original_path == CampaignUiText.ADMIRAL_PENNANT:
		original_path = "campmap/is_noble_mon.BIF"   # l'originale non ha il pennacchio dell'ammiraglio (ADR-062)
	return AssetLibrary.texture(original_path) if AssetLibrary.is_available() else null


## Fondo di legno: la texture ripetuta con un'ombra verso il basso, oppure (senza texture) la sola sfumatura dal bruno
## chiaro al bruno scuro.
func _wood(size: Vector2) -> TextureRect:
	var tex := skin_texture("legno")
	if tex == null:
		return _shade(size, WOOD_TOP, WOOD_BOTTOM)
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE   # prima della misura: altrimenti l'altezza minima e' quella della texture
	r.stretch_mode = TextureRect.STRETCH_TILE
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(_shade(size, Color(1.0, 0.9, 0.75, 0.10), Color(0, 0, 0, 0.42)))
	return r


## Rettangolo con una sfumatura verticale da `top` a `bottom`.
func _shade(size: Vector2, top: Color, bottom: Color) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, top)
	g.set_color(1, bottom)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 8
	gt.height = 64
	var r := TextureRect.new()
	r.texture = gt
	r.size = size
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Ornamenti della barra, sotto pulsanti e carte: anelli d'ottone dei medaglioni, piastra dello stemma, targhe di pergamena
## di tesoro e anno, cinghie di ferro con borchie tra i tre blocchi, filo d'ottone in alto e angolari.
func _draw_bar_chrome(c: Control) -> void:
	c.draw_set_transform(Vector2(BAR_PAD, BAR_PAD))   # si disegna nelle coordinate dei controlli (barra 800x115)
	var right_x := BAR_W - RIGHT_W
	c.draw_rect(Rect2(-BAR_PAD, 37, LEFT_W - 20.0 + BAR_PAD, 1), Color(OUTLINE, 0.7))
	c.draw_rect(Rect2(-BAR_PAD, 38, LEFT_W - 20.0 + BAR_PAD, 1), Color(BRASS_DARK, 0.6))
	for i in INFO_BUTTONS.size():
		var center := Vector2(info_x(i) + 17.5, 3.0 + 16.5)
		c.draw_circle(center, 17.4, OUTLINE)
		if medallion_texture(str(INFO_BUTTONS[i])) == null:   # il medaglione dipinto porta gia' il suo anello
			c.draw_arc(center, 16.6, 0.0, TAU, 40, BRASS, 1.4, true)
	var shield_center := SHIELD_RECT.get_center()
	c.draw_circle(shield_center, 25.0, OUTLINE)
	c.draw_circle(shield_center, 24.0, WOOD_DARK)
	c.draw_arc(shield_center, 23.5, 0.0, TAU, 48, BRASS, 1.0, true)
	var plate_style := StyleBoxFlat.new()   # targhe di pergamena stondate per tesoro e anno
	plate_style.bg_color = UiTheme.PAPER
	plate_style.border_color = UiTheme.PANEL_BORDER
	plate_style.set_border_width_all(1)
	plate_style.set_corner_radius_all(4)
	plate_style.shadow_color = OUTLINE
	plate_style.shadow_size = 1
	var plates: Array[Rect2] = [Rect2(right_x + 12, 7, 91, 19), Rect2(right_x + 12, 33, 91, 19)]
	for plate in plates:
		c.draw_style_box(plate_style, plate)
	var straps: Array[float] = [LEFT_W + 1.5, right_x - 1.5]
	for x in straps:
		c.draw_rect(Rect2(x - 3.0, -BAR_PAD, 6, BAR_H + 2.0 * BAR_PAD), OUTLINE)
		c.draw_rect(Rect2(x - 2.0, -BAR_PAD, 4, BAR_H + 2.0 * BAR_PAD), IRON)
		var rivets: Array[float] = [4.0, 40.0, 76.0, 111.0]
		for y in rivets:
			c.draw_circle(Vector2(x, y), 1.6, BRASS)


## Piastra del pulsante di fine anno: rosso scuro (ADR-013) lavorato come una targa, con cornice e filetto d'ottone,
## borchie agli angoli, losanghe ai lati della scritta e un filo di luce in alto (richiesta di Federico dell'11/11: non un
## semplice rettangolo rosso).
func _seal_plate(button: Control) -> Panel:
	var plate := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = SEAL_RED
	sb.border_color = OUTLINE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	plate.add_theme_stylebox_override("panel", sb)
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.draw.connect(_draw_seal_plate.bind(plate))
	button.mouse_entered.connect(func() -> void: sb.bg_color = SEAL_RED_HOVER)
	button.mouse_exited.connect(func() -> void: sb.bg_color = SEAL_RED)
	return plate


func _draw_seal_plate(plate: Control) -> void:
	var w := plate.size.x
	var h := plate.size.y
	plate.draw_rect(Rect2(3, 3, w - 6, h * 0.42), Color(1, 1, 1, 0.07))                     # luce sulla meta' alta
	plate.draw_rect(Rect2(3, h - 6, w - 6, 3), Color(0, 0, 0, 0.22))                        # ombra in basso
	plate.draw_rect(Rect2(1.5, 1.5, w - 3, h - 3), BRASS, false, 1.0)                       # cornice d'ottone
	plate.draw_rect(Rect2(3.5, 3.5, w - 7, h - 7), Color(OUTLINE, 0.8), false, 1.0)
	plate.draw_rect(Rect2(6.5, 6.5, w - 13, h - 13), BRASS_DARK, false, 1.0)                # filetto interno
	var corners: Array[Vector2] = [Vector2(6.5, 6.5), Vector2(w - 6.5, 6.5), Vector2(6.5, h - 6.5), Vector2(w - 6.5, h - 6.5)]
	for corner in corners:
		plate.draw_circle(corner, 3.0, OUTLINE)
		plate.draw_circle(corner, 2.2, BRASS)
	var sides: Array[float] = [16.0, w - 16.0]
	for x in sides:
		var c := Vector2(x, h / 2.0)
		plate.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -4.5), c + Vector2(3.5, 0), c + Vector2(0, 4.5), c + Vector2(-3.5, 0)]), BRASS)
		plate.draw_line(c + Vector2(0, -9), c + Vector2(0, -6), BRASS_DARK, 1.0)
		plate.draw_line(c + Vector2(0, 6), c + Vector2(0, 9), BRASS_DARK, 1.0)


## Freccia per scorrere le province: tassello di legno con il triangolo d'ottone (su = precedente, giu' = successiva).
func _wood_arrow(pos: Vector2, size: Vector2, step: int) -> void:
	var b := Button.new()
	b.position = pos
	b.size = size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.tooltip_text = (Lang.t("Provincia precedente") if step < 0 else Lang.t("Provincia successiva")) + Lang.t(" (tasti , e .; con Maiusc solo quelle con qualcosa in coda)")
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = WOOD_TOP if state == "hover" else WOOD_DARK
		sb.border_color = BRASS_DARK
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(2)
		b.add_theme_stylebox_override(state, sb)
	b.pressed.connect(func() -> void: cycle_province.emit(step))
	var painted := painted_texture("freccia")
	if painted != null:
		# punta di freccia d'ottone dipinta (ADR-040): in su per la provincia precedente, capovolta per la successiva
		var head := TextureRect.new()
		head.name = "Freccia"
		head.texture = painted
		head.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		head.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		head.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		head.size = ARROW_HEAD
		head.position = ((size - ARROW_HEAD) / 2.0).round()
		head.flip_v = step > 0
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(head)
		_bar.add_child(b)
		return
	var tri := Control.new()
	tri.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tri.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dir := -1.0 if step < 0 else 1.0
	var mid := size / 2.0
	tri.draw.connect(func() -> void:
		tri.draw_colored_polygon(PackedVector2Array([mid + Vector2(-5, -3 * dir), mid + Vector2(5, -3 * dir), mid + Vector2(0, 5 * dir)]), BRASS))
	b.add_child(tri)
	_bar.add_child(b)


## Icona di un potenziamento sulla carta, alla misura data, senza intercettare il mouse.
static func _upgrade_mark(tex: Texture2D, mark_size: Vector2) -> TextureRect:
	var mark := TextureRect.new()
	mark.texture = tex
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.size = mark_size
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return mark


## Metalli dei livelli 1-5 (ferro, bronzo, argento, oro, adamante degli Auror): chiaro, medio, scuro, come le icone in assets/icone.
const UPGRADE_METALS := [
	["#c3c8ce", "#8d949c", "#3d4248"],
	["#e9a96a", "#b06a34", "#5c3214"],
	["#ffffff", "#cfd5dd", "#6f7782"],
	["#fff1a8", "#e0a91e", "#7a5207"],
	["#e8fbff", "#5ec8f0", "#155a85"],
]
const UPGRADE_NO_METAL := ["#6b5640", "#4a3a2a", "#2a1f15"]   ## bordo dello scudo senza potenziamento dell'armatura
static var _upgrade_emblems := {}


## Emblema dei potenziamenti (richiesta di Federico, 2026-11-26): scudo col bordo nel metallo dell'armatura e spada nel
## metallo delle armi sul campo scuro. Disegnato dall'SVG in memoria (nitido a ogni scala); null se entrambi sono a 0.
static func upgrade_emblem(armour: int, weapons: int) -> Texture2D:
	armour = clampi(armour, 0, TroopUpgrades.MAX_LEVEL)
	weapons = clampi(weapons, 0, TroopUpgrades.MAX_LEVEL)
	if armour == 0 and weapons == 0:
		return null
	var key := "%d_%d" % [armour, weapons]
	if not _upgrade_emblems.has(key):
		var image := Image.new()
		if image.load_svg_from_string(upgrade_emblem_svg(armour, weapons), 1.0) == OK:
			image.generate_mipmaps()
			_upgrade_emblems[key] = ImageTexture.create_from_image(image)
		else:
			_upgrade_emblems[key] = null
	return _upgrade_emblems[key]


## Sorgente SVG 64x64 dell'emblema (vedi upgrade_emblem).
static func upgrade_emblem_svg(armour: int, weapons: int) -> String:
	var rim: Array = UPGRADE_METALS[armour - 1] if armour > 0 else UPGRADE_NO_METAL
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64"><defs>'
	svg += '<linearGradient id="a" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="%s"/><stop offset="0.55" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>' % rim
	if weapons > 0:
		svg += '<linearGradient id="w" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="%s"/><stop offset="0.5" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>' % UPGRADE_METALS[weapons - 1]
	svg += '</defs>'
	svg += '<path d="M32 3 L57 11 L57 30 C57 46 46 55 32 61 C18 55 7 46 7 30 L7 11 Z" fill="url(#a)" stroke="#120a04" stroke-width="3.5" stroke-linejoin="round"/>'
	svg += '<path d="M32 11 L49 16.5 L49 30 C49 41 42 48 32 52.5 C22 48 15 41 15 30 L15 16.5 Z" fill="#2b1a0d" stroke="#120a04" stroke-width="1.5" stroke-linejoin="round"/>'
	if weapons > 0:
		var mid: String = UPGRADE_METALS[weapons - 1][1]
		svg += '<g transform="rotate(%d 32 32)"><g stroke="#120a04" stroke-width="1.8" stroke-linejoin="round">' % (180 if UPGRADE_EMBLEM_SWORD_DOWN else 0)
		svg += '<path d="M27.5 21 L32 11.5 L36.5 21 L36.5 39 L27.5 39 Z" fill="url(#w)"/>'
		svg += '<rect x="20" y="38.5" width="24" height="6" rx="2" fill="%s"/>' % mid
		svg += '<rect x="29.5" y="44.5" width="5" height="5.5" fill="#5a3418"/>'
		svg += '<circle cx="32" cy="52.5" r="3.6" fill="%s"/></g></g>' % mid
	return svg + '</svg>'


static var _upgrade_icons := {}


## Icona del potenziamento: `kind` «armatura» (scudo) o «armi» (spada), `level` 1-5 (ferro, bronzo, argento, oro, adamante); null a 0.
static func upgrade_icon(kind: String, level: int) -> Texture2D:
	if level <= 0:
		return null
	var key := "%s_%d" % [kind, clampi(level, 1, TroopUpgrades.MAX_LEVEL)]
	if not _upgrade_icons.has(key):
		var path := "res://assets/icone/%s.svg" % key
		_upgrade_icons[key] = load(path) if ResourceLoader.exists(path) else null
	return _upgrade_icons[key]
