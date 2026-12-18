class_name UiTheme
extends RefCounted
## Tema dell'interfaccia (fase 8): pergamene e cornici dell'originale (AssetLibrary, ADR-007), caratteri liberi scelti da
## Federico (Fondamento per titoli, sezioni e pulsanti, Alegreya per il testo, licenza OFL in assets/fonts) e colori d'inchiostro. Costruito a codice per
## tenere in un posto solo colori, margini e stati dei controlli. Se l'esportazione delle immagini manca, gli stessi controlli
## usano stili disegnati (StyleBoxFlat) con gli stessi colori: l'interfaccia resta leggibile.
##
## Varianti (theme_type_variation): "Title" e "Subtitle" (Label, Fondamento), "MapLabel" (Label sopra la mappa: chiaro con
## contorno), "TopBar" (PanelContainer: striscia di pergamena), "Section" (Button piatto per le intestazioni richiudibili),
## "Card" (PanelContainer della carta di un'unita'), "Tile" (Button di pergamena con immagine e didascalia).
## I pulsanti comuni sono rosso scuro con testo bianco (richiesta di Federico del 2026-11-09).

## Nome del gioco (scelto da Federico l'11/11/2026). Il nome del progetto in project.godot resta «MTW Remake»: da quello
## dipende la cartella dei dati dell'utente (salvataggi, impostazioni), che cambiando nome andrebbe persa.
const GAME_NAME := "Medieval Quest"
const FONT_TITLE := "res://assets/fonts/Fondamento-Regular.ttf"
const FONT_TEXT := "res://assets/fonts/Alegreya-VF.ttf"
const SHARPEN_SHADER := "res://src/ui/sharpen.gdshader"
## La nitidezza vale solo per le immagini piccole dell'originale (carte 50x50, ritratti 96x142): sulle immagini rifatte,
## grandi e gia' nitide, il filtro scuriva le figure (segnalazione di Federico del 15/11 sulla scheda delle unita').
const SHARPEN_MAX_SOURCE := 160

## Veste Galleria (scelta di Federico dell'08/12/2026, tavole «Medieval Quest — Galleria»; ADR-194): i pannelli sono scuri
## con le righe d'oro e la rosa dei venti negli angoli, quindi gli «inchiostri» sono chiari. I nomi restano quelli della
## carta (INK, PAPER, LEATHER...) perche' li usa tutta l'interfaccia: cambia il colore, non il ruolo.
## Contrasto sul fondo #1d150e: INK 13,4:1, INK_FAINT 7,6:1, INK_TITLE 10,2:1, INK_BAD 5,6:1, INK_GOOD 9,6:1, INK_BLUE (ambra) 9,9:1.
const INK := Color("efe3c4")
const INK_FAINT := Color("bfae88")
const INK_TITLE := Color("e8cd8a")
const INK_BAD := Color("e8826c")
const INK_GOOD := Color("a3d48c")
const INK_BLUE := Color("f0b870")   ## «blu» solo di nome: ambra chiara, il blu non si leggeva sul fondo bruno (09/12/2026)
## Fondi: pannello, riquadri un po' piu' chiari, incavi piu' scuri; il «cuoio» dei fili e dei separatori e' l'oro.
const PAPER := Color("1d150e")
const PAPER_LIGHT := Color("2a1f15")
const PAPER_DARK := Color("120d08")
const LEATHER := Color("c9a35c")
const PANEL_BORDER := Color("b8914a")     ## bordo dei pannelli: filo d'oro di un pixel (veste Galleria)
const PANEL_EDGE := Color("b8914a")
const PANEL_EDGE_WIDTH := 1
const PANEL_RADIUS := 20
## Fondi pieni delle pillole e delle barre (testo bianco sopra): gli inchiostri chiari non vanno bene come fondo.
const FILL_GOOD := Color("2f6b2a")
const FILL_BAD := Color("8f2219")
const FILL_BLUE := Color("2f5f94")
const FILL_AMBER := Color("8a5a10")
## Titoli grandi delle finestre (classe .t delle tavole) e riquadri velati (.box: fondo appena dorato, filo d'oro).
const TITLE_GOLD := Color("f6e2b0")
const BOX_BG := Color(1.0, 0.925, 0.745, 0.045)
const BOX_BORDER := Color(0.79, 0.64, 0.36, 0.3)
const FRAME_GOLD := Color("c9a35c")
const FRAME_EDGE := 16                    ## margine della cornice a nove parti (tools/genera_pannello.py: MARGIN)
const FRAME_PADDING := 8                  ## spazio in piu' tra la cornice e il contenuto rispetto al pannello piatto
## Pulsanti (richiesta di Federico: piu' contrasto): rosso scuro con testo bianco. Contrasto del testo bianco sul fondo
## normale 11,9:1, al passaggio del mouse 9,1:1, sul premuto 15:1 (WCAG AA chiede 4,5:1).
## Veste moderna (ADR-161, scelta di Federico del 29/11/2026): noce scuro con filo d'ottone e testo color oro chiaro.
## Contrasto del testo sul fondo normale 11,2:1, al passaggio del mouse 9,4:1, spento 4,6:1 (WCAG AA 4,5:1).
const BUTTON_BG := Color("3a2a1a")
const BUTTON_BG_HOVER := Color("4f3a23")
const BUTTON_BG_PRESSED := Color("261a10")
const BUTTON_BG_DISABLED := Color("6b5d4b")
const BUTTON_BORDER := Color("a9843f")
const BUTTON_BORDER_HOVER := Color("e3c06f")
const BUTTON_TEXT := Color("f3e3b8")
const BUTTON_TEXT_DISABLED := Color("e9dfca")
## Legno scuro dei blocchi sopra la mappa (gruppo in alto a sinistra, striscia della selezione, fine anno).
const WOOD := Color(0.13, 0.09, 0.055, 0.95)
const WOOD_BORDER := Color(0.79, 0.64, 0.36, 0.6)
const WOOD_TEXT := Color("ead9b0")
const WOOD_TEXT_FAINT := Color("c3b08a")
const GOLD := Color("f0dca8")
const GOLD_DEEP := Color("c9a35c")   ## veste Galleria: oro delle righe e delle stelle (prima a5781f, troppo scuro sul fondo nero)
## Veste moderna: pannelli color carta con filo d'ottone, caratteri nitidi ovunque, schede sottolineate. false = veste
## dell'11/11 (cornice di legno a nove parti, pulsanti rossi in Fondamento).
static var modern := true
## Testo sopra la mappa.
const MAP_TEXT := Color("f4ead2")
const MAP_OUTLINE := Color("1b120a")

const TEXT_SIZE := 17
const TITLE_SIZE := 24
const SUBTITLE_SIZE := 18
const BUTTON_SIZE := 15

## Immagini dell'originale (percorsi del gioco). Dal 2026-11-10 i pannelli non usano piu' la pergamena (PANEL_PARCHMENT,
## BAR_PARCHMENT, DIVIDER restano per chi le vuole riprendere con _texture_box).
const PANEL_PARCHMENT := "frontend_files/wide_parchment_crop.BIF"     ## 600x560, bordi bruciati
const BAR_PARCHMENT := "campmap/TOOLTIP_BACK.BIF"                     ## 200x65, striscia
const DIVIDER := "campmap/parchments/divider region info.BIF"         ## fregio tra le sezioni
const FRAME := "frontend_files/mappic border.BIF"                     ## cornice di pietra per le immagini


## Tema completo. `use_assets` = false forza gli stili disegnati (test, o esportazione assente).
static func build(use_assets: bool = true) -> Theme:
	var t := Theme.new()
	var text_font := _font(FONT_TEXT, 500)
	var title_font := _font(FONT_TITLE, 0)
	if modern:
		# caratteri a campo di distanza (MSDF) ovunque: definiti a ogni misura e scala, senza puntini (ADR-033)
		var crisp_text := crisp_font(FONT_TEXT_CRISP)
		var crisp_title := crisp_font(FONT_TITLE_CRISP)
		if crisp_text != null:
			text_font = crisp_text
		if crisp_title != null:
			title_font = crisp_title
	if text_font != null:
		t.default_font = text_font
	t.default_font_size = TEXT_SIZE
	var assets := use_assets and AssetLibrary.is_available()

	# testo
	t.set_color("font_color", "Label", INK)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0))
	t.set_type_variation("Title", "Label")
	t.set_color("font_color", "Title", INK_TITLE)
	t.set_font_size("font_size", "Title", TITLE_SIZE)
	t.set_type_variation("Subtitle", "Label")
	t.set_color("font_color", "Subtitle", INK_TITLE)
	t.set_font_size("font_size", "Subtitle", SUBTITLE_SIZE)
	if title_font != null:
		t.set_font("font", "Title", title_font)
		t.set_font("font", "Subtitle", title_font)
	t.set_type_variation("MapLabel", "Label")
	t.set_color("font_color", "MapLabel", MAP_TEXT)
	t.set_color("font_outline_color", "MapLabel", MAP_OUTLINE)
	t.set_constant("outline_size", "MapLabel", 5)

	# pannelli (richiesta di Federico, 2026-11-10): niente pergamena bruciata, un pannello color carta ben rifinito, con gli
	# angoli stondati, un bordo di cuoio e un'ombra morbida sulla mappa
	var panel := _panel_box(PANEL_RADIUS, 18)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_type_variation("TopBar", "PanelContainer")
	t.set_stylebox("panel", "TopBar", _panel_box(8, 8))
	var sep_line := StyleBoxLine.new()
	sep_line.color = Color(LEATHER, 0.35)
	sep_line.thickness = 1
	sep_line.grow_begin = -4
	sep_line.grow_end = -4
	t.set_stylebox("separator", "HSeparator", sep_line)
	t.set_constant("separation", "HSeparator", 14)
	t.set_type_variation("Card", "PanelContainer")
	var card := _flat(PAPER_DARK, LEATHER, 1, 2, 2)
	t.set_stylebox("panel", "Card", card)

	# pulsanti: rosso scuro e testo bianco (anche le tendine, che sono pulsanti)
	for type_name in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type_name, _flat(BUTTON_BG, BUTTON_BORDER, 1, 3, 8, 4))
		t.set_stylebox("hover", type_name, _flat(BUTTON_BG_HOVER, BUTTON_BORDER_HOVER, 1, 3, 8, 4))
		t.set_stylebox("pressed", type_name, _flat(BUTTON_BG_PRESSED, BUTTON_BORDER_HOVER, 1, 3, 8, 4))
		t.set_stylebox("hover_pressed", type_name, _flat(BUTTON_BG_PRESSED, BUTTON_BORDER_HOVER, 1, 3, 8, 4))
		t.set_stylebox("disabled", type_name, _flat(BUTTON_BG_DISABLED, BUTTON_BORDER, 1, 3, 8, 4))
		t.set_stylebox("focus", type_name, StyleBoxEmpty.new())
		for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			t.set_color(color_name, type_name, BUTTON_TEXT)
		t.set_color("font_disabled_color", type_name, BUTTON_TEXT_DISABLED)
		t.set_color("icon_normal_color", type_name, BUTTON_TEXT)
		t.set_color("icon_hover_color", type_name, BUTTON_TEXT)
		t.set_color("icon_pressed_color", type_name, BUTTON_TEXT)
		t.set_font_size("font_size", type_name, BUTTON_SIZE)
		if title_font != null:
			t.set_font("font", type_name, title_font)
	# tessere con un'immagine (edifici e unita' nella finestra della provincia): restano di pergamena, perche' la
	# didascalia sotto l'immagine e' un'etichetta d'inchiostro
	t.set_type_variation("Tile", "Button")
	t.set_stylebox("normal", "Tile", _flat(PAPER_LIGHT, LEATHER, 1, 3, 6, 3))
	t.set_stylebox("hover", "Tile", _flat(Color("fbf6e8"), INK_TITLE, 2, 3, 6, 3))
	t.set_stylebox("pressed", "Tile", _flat(PAPER_DARK, INK_TITLE, 2, 3, 6, 3))
	t.set_stylebox("hover_pressed", "Tile", _flat(PAPER_DARK, INK_TITLE, 2, 3, 6, 3))
	t.set_stylebox("disabled", "Tile", _flat(Color("e3d8bd"), Color("a89272"), 1, 3, 6, 3))
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(color_name, "Tile", INK)
	t.set_type_variation("Section", "Button")
	for state in ["normal", "hover", "pressed", "disabled"]:
		t.set_stylebox(state, "Section", _flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 2, 2))
	t.set_stylebox("hover_pressed", "Section", _flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 2, 2))
	t.set_color("font_color", "Section", INK_TITLE)
	t.set_color("font_hover_color", "Section", INK_BAD)
	t.set_color("font_pressed_color", "Section", INK_BAD)
	t.set_color("font_hover_pressed_color", "Section", INK_BAD)
	t.set_color("font_focus_color", "Section", INK_TITLE)
	t.set_color("font_disabled_color", "Section", INK_FAINT)
	t.set_font_size("font_size", "Section", SUBTITLE_SIZE)

	# caselle
	t.set_color("font_color", "CheckBox", INK)
	t.set_color("font_hover_color", "CheckBox", INK_TITLE)
	t.set_color("font_pressed_color", "CheckBox", INK)
	t.set_icon("unchecked", "CheckBox", _check_icon(false))
	t.set_icon("checked", "CheckBox", _check_icon(true))
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(state, "CheckBox", StyleBoxEmpty.new())

	# menu a tendina, suggerimenti, separatori, barre di scorrimento
	t.set_stylebox("panel", "PopupMenu", _flat(PAPER, LEATHER, 1, 2, 6))
	t.set_stylebox("hover", "PopupMenu", _flat(PAPER_DARK, PAPER_DARK, 0, 0, 2))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK_TITLE)
	t.set_stylebox("panel", "TooltipPanel", _flat(PAPER_LIGHT, LEATHER, 1, 2, 8))
	t.set_color("font_color", "TooltipLabel", INK)
	var line := StyleBoxLine.new()
	line.color = Color(LEATHER, 0.55)
	line.thickness = 1
	t.set_stylebox("separator", "HSeparator", line)
	t.set_constant("separation", "HSeparator", 10)
	var grabber := _flat(Color(LEATHER, 0.7), Color(LEATHER, 0.7), 0, 3, 0)
	t.set_stylebox("grabber", "VScrollBar", grabber)
	t.set_stylebox("grabber_highlight", "VScrollBar", _flat(INK_TITLE, INK_TITLE, 0, 3, 0))
	t.set_stylebox("grabber_pressed", "VScrollBar", _flat(INK_TITLE, INK_TITLE, 0, 3, 0))
	var track := _flat(Color(LEATHER, 0.12), Color(LEATHER, 0.12), 0, 3, 0)
	track.content_margin_left = 4
	track.content_margin_right = 4
	t.set_stylebox("scroll", "VScrollBar", track)

	# elenchi (scelta della fazione, salvataggi) e campi di testo
	t.set_stylebox("panel", "ItemList", _flat(Color(PAPER_LIGHT, 0.85), LEATHER, 1, 3, 6))
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("selected", "ItemList", _flat(Color(0.86, 0.74, 0.42, 0.55), Color(0.72, 0.53, 0.12), 1, 2, 2))
	t.set_stylebox("selected_focus", "ItemList", _flat(Color(0.86, 0.74, 0.42, 0.55), Color(0.72, 0.53, 0.12), 1, 2, 2))
	t.set_stylebox("hovered", "ItemList", _flat(Color(PAPER_DARK, 0.6), Color(0, 0, 0, 0), 0, 2, 2))
	t.set_color("font_color", "ItemList", INK)
	t.set_color("font_selected_color", "ItemList", INK_TITLE)
	t.set_color("font_hovered_color", "ItemList", INK_TITLE)
	t.set_color("guide_color", "ItemList", Color(LEATHER, 0.18))
	t.set_constant("v_separation", "ItemList", 6)
	# schede (finestra della provincia)
	t.set_stylebox("panel", "TabContainer", _flat(Color(PAPER_LIGHT, 0.9), LEATHER, 1, 3, 8))
	t.set_stylebox("tab_selected", "TabContainer", _flat(PAPER_LIGHT, LEATHER, 1, 3, 10, 4))
	t.set_stylebox("tab_unselected", "TabContainer", _flat(Color(PAPER_DARK, 0.85), Color(LEATHER, 0.6), 1, 3, 10, 4))
	t.set_stylebox("tab_hovered", "TabContainer", _flat(Color(PAPER_LIGHT, 0.8), LEATHER, 1, 3, 10, 4))
	t.set_color("font_selected_color", "TabContainer", INK_TITLE)
	t.set_color("font_unselected_color", "TabContainer", INK)
	t.set_color("font_hovered_color", "TabContainer", INK_TITLE)
	t.set_stylebox("normal", "LineEdit", _flat(PAPER_LIGHT, LEATHER, 1, 3, 6, 3))
	t.set_stylebox("focus", "LineEdit", _flat(Color("fbf6e8"), INK_TITLE, 1, 3, 6, 3))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", INK_TITLE)
	t.set_color("selection_color", "LineEdit", Color(0.86, 0.74, 0.42, 0.6))
	if modern:
		_modern_overrides(t, text_font, title_font)
	return t


## Veste moderna (ADR-161): pulsanti di noce con filo d'ottone e testo in grassetto, schede sottolineate, suggerimenti e
## menu color carta stondati, barre di scorrimento sottili. Le varianti "Wood" (PanelContainer) e "HudButton" (Button)
## servono ai blocchi scuri sopra la mappa.
static func _modern_overrides(t: Theme, text_font: Font, title_font: Font) -> void:
	var bold := crisp_font(FONT_BOLD_CRISP)
	# pulsanti (veste Galleria, classe .sb delle tavole): velo dorato appena accennato, filo d'ottone, testo oro chiaro,
	# angoli di 12. Il pulsante principale di una finestra usa la variante "Primary" (classe .pb: oro pieno).
	for type_name in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type_name, _flat(Color(1.0, 0.925, 0.745, 0.06), BUTTON_BORDER, 1, 12, 18, 7))
		t.set_stylebox("hover", type_name, _flat(Color(1.0, 0.925, 0.745, 0.14), BUTTON_BORDER_HOVER, 1, 12, 18, 7))
		t.set_stylebox("pressed", type_name, _flat(Color(0.89, 0.75, 0.44, 0.24), BUTTON_BORDER_HOVER, 1, 12, 18, 7))
		t.set_stylebox("hover_pressed", type_name, _flat(Color(0.89, 0.75, 0.44, 0.24), BUTTON_BORDER_HOVER, 1, 12, 18, 7))
		t.set_stylebox("disabled", type_name, _flat(Color(1.0, 0.925, 0.745, 0.02), Color(BUTTON_BORDER, 0.4), 1, 12, 18, 7))
		var focus := _flat(Color(0, 0, 0, 0), BUTTON_BORDER_HOVER, 2, 12, 18, 7)
		focus.draw_center = false
		t.set_stylebox("focus", type_name, focus)
		for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
			t.set_color(color_name, type_name, GOLD)
		t.set_color("font_disabled_color", type_name, Color(GOLD, 0.4))
		t.set_font_size("font_size", type_name, 16)
		if bold != null:
			t.set_font("font", type_name, bold)
	t.set_type_variation("Primary", "Button")
	t.set_stylebox("normal", "Primary", _gold_box(Color("e3c06f"), Color("b08a3e")))
	t.set_stylebox("hover", "Primary", _gold_box(Color("efd08a"), Color("c29a4a")))
	t.set_stylebox("pressed", "Primary", _gold_box(Color("c9a35c"), Color("9c7832")))
	t.set_stylebox("hover_pressed", "Primary", _gold_box(Color("c9a35c"), Color("9c7832")))
	t.set_stylebox("disabled", "Primary", _flat(Color(0.79, 0.64, 0.36, 0.25), Color(0.94, 0.86, 0.66, 0.3), 1, 12, 18, 7))
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		t.set_color(color_name, "Primary", Color("1d140b"))
	t.set_color("font_disabled_color", "Primary", Color(0.11, 0.08, 0.04, 0.55))
	# pulsanti chiari sui blocchi di legno sopra la mappa
	t.set_type_variation("HudButton", "Button")
	t.set_stylebox("normal", "HudButton", _flat(Color(1.0, 0.93, 0.75, 0.06), Color(WOOD_BORDER, 0.55), 1, 9, 10, 4))
	t.set_stylebox("hover", "HudButton", _flat(Color(1.0, 0.93, 0.75, 0.16), BUTTON_BORDER_HOVER, 1, 9, 10, 4))
	t.set_stylebox("pressed", "HudButton", _flat(Color(0.89, 0.75, 0.44, 0.24), BUTTON_BORDER_HOVER, 1, 9, 10, 4))
	t.set_stylebox("hover_pressed", "HudButton", _flat(Color(0.89, 0.75, 0.44, 0.24), BUTTON_BORDER_HOVER, 1, 9, 10, 4))
	t.set_stylebox("disabled", "HudButton", _flat(Color(1.0, 0.93, 0.75, 0.03), Color(WOOD_BORDER, 0.25), 1, 9, 10, 4))
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		t.set_color(color_name, "HudButton", WOOD_TEXT)
	t.set_color("font_disabled_color", "HudButton", Color(WOOD_TEXT, 0.45))
	t.set_type_variation("Wood", "PanelContainer")
	t.set_stylebox("panel", "Wood", wood_box(14, 10))
	# pannelli: il pannello Galleria con le rose dei venti; la striscia in alto e i riquadri restano senza ornamenti
	t.set_stylebox("panel", "PanelContainer", _panel_box(PANEL_RADIUS, 18))
	t.set_stylebox("panel", "Panel", _panel_box(PANEL_RADIUS, 18))
	t.set_stylebox("panel", "TopBar", GalleriaBox.make(10, false))
	t.set_type_variation("Box", "PanelContainer")
	t.set_stylebox("panel", "Box", box_style())
	# tessere con immagine (edifici, unita'): riquadro velato come .box, filo d'oro pieno col puntatore sopra
	t.set_stylebox("normal", "Tile", _flat(BOX_BG, BOX_BORDER, 1, 14, 6, 4))
	t.set_stylebox("hover", "Tile", _flat(Color(1.0, 0.925, 0.745, 0.1), FRAME_GOLD, 1, 14, 6, 4))
	t.set_stylebox("pressed", "Tile", _flat(Color(0.89, 0.75, 0.44, 0.18), BUTTON_BORDER_HOVER, 1, 14, 6, 4))
	t.set_stylebox("hover_pressed", "Tile", _flat(Color(0.89, 0.75, 0.44, 0.18), BUTTON_BORDER_HOVER, 1, 14, 6, 4))
	t.set_stylebox("disabled", "Tile", _flat(Color(0, 0, 0, 0.25), Color(BOX_BORDER, 0.15), 1, 14, 6, 4))
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(color_name, "Tile", INK)
	t.set_color("font_disabled_color", "Tile", Color(INK, 0.45))
	if bold != null:
		t.set_font("font", "Tile", bold)
	t.set_font_size("font_size", "Tile", 14)
	t.set_stylebox("panel", "Card", _flat(BOX_BG, BOX_BORDER, 1, 14, 4))
	# schede sottolineate (classe .tab): la scelta ha un filo d'oro di 2 px sotto, le altre sono testo semplice
	var tab_on := _flat(Color(0, 0, 0, 0), FRAME_GOLD, 0, 0, 18, 10)
	tab_on.border_width_bottom = 2
	var tab_off := _flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 18, 10)
	tab_off.border_width_bottom = 2
	var tab_hover := _flat(Color(1.0, 0.925, 0.745, 0.05), Color(FRAME_GOLD, 0.45), 0, 0, 18, 10)
	tab_hover.border_width_bottom = 2
	t.set_stylebox("tab_selected", "TabContainer", tab_on)
	t.set_stylebox("tab_unselected", "TabContainer", tab_off)
	t.set_stylebox("tab_hovered", "TabContainer", tab_hover)
	t.set_stylebox("tabbar_background", "TabContainer", StyleBoxEmpty.new())
	var tab_panel := _flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 4)
	tab_panel.border_color = Color(BOX_BORDER, 0.6)
	tab_panel.border_width_top = 1
	tab_panel.content_margin_top = 14
	t.set_stylebox("panel", "TabContainer", tab_panel)
	t.set_color("font_selected_color", "TabContainer", Color("f6ead0"))
	t.set_color("font_unselected_color", "TabContainer", INK_FAINT)
	t.set_color("font_hovered_color", "TabContainer", INK)
	t.set_font_size("font_size", "TabContainer", 16)
	if bold != null:
		t.set_font("font", "TabContainer", bold)
	for tb_state in ["tab_selected", "tab_unselected", "tab_hovered"]:
		t.set_stylebox(tb_state, "TabBar", t.get_stylebox(tb_state, "TabContainer"))
	t.set_color("font_selected_color", "TabBar", Color("f6ead0"))
	t.set_color("font_unselected_color", "TabBar", INK_FAINT)
	t.set_color("font_hovered_color", "TabBar", INK)
	# suggerimenti, menu a tendina, elenchi, campi di testo: scuri con il filo d'oro
	t.set_stylebox("panel", "TooltipPanel", _flat(Color("1d150e"), PANEL_BORDER, 1, 10, 12, 8))
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_stylebox("panel", "PopupMenu", _flat(Color("1d150e"), PANEL_BORDER, 1, 12, 6))
	t.set_stylebox("hover", "PopupMenu", _flat(Color(0.89, 0.75, 0.44, 0.2), Color(0, 0, 0, 0), 0, 6, 4))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", TITLE_GOLD)
	t.set_color("font_disabled_color", "PopupMenu", Color(INK, 0.4))
	t.set_stylebox("panel", "ItemList", _flat(BOX_BG, BOX_BORDER, 1, 14, 6))
	var sel := _flat(Color(0.89, 0.75, 0.44, 0.22), FRAME_GOLD, 1, 8, 4)
	t.set_stylebox("selected", "ItemList", sel)
	t.set_stylebox("selected_focus", "ItemList", sel)
	t.set_stylebox("hovered", "ItemList", _flat(Color(1.0, 0.925, 0.745, 0.07), Color(0, 0, 0, 0), 0, 8, 4))
	t.set_color("font_selected_color", "ItemList", TITLE_GOLD)
	t.set_color("font_hovered_color", "ItemList", TITLE_GOLD)
	t.set_stylebox("normal", "LineEdit", _flat(Color(0, 0, 0, 0.3), Color(FRAME_GOLD, 0.45), 1, 10, 12, 6))
	t.set_stylebox("focus", "LineEdit", _flat(Color(0, 0, 0, 0.35), BUTTON_BORDER_HOVER, 1, 10, 12, 6))
	t.set_color("selection_color", "LineEdit", Color(0.89, 0.75, 0.44, 0.35))
	t.set_color("caret_color", "LineEdit", TITLE_GOLD)
	# barre di scorrimento sottili d'oro
	for bar in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("grabber", bar, _flat(Color(FRAME_GOLD, 0.45), Color(0, 0, 0, 0), 0, 4, 3))
		t.set_stylebox("grabber_highlight", bar, _flat(FRAME_GOLD, Color(0, 0, 0, 0), 0, 4, 3))
		t.set_stylebox("grabber_pressed", bar, _flat(BUTTON_BORDER_HOVER, Color(0, 0, 0, 0), 0, 4, 3))
		t.set_stylebox("scroll", bar, _flat(Color(1.0, 0.925, 0.745, 0.05), Color(0, 0, 0, 0), 0, 4, 3))
	# cursori (impostazioni): binario velato, parte piena d'oro
	var rail := _flat(Color(1.0, 0.925, 0.745, 0.12), Color(0, 0, 0, 0), 0, 3, 0)
	rail.content_margin_top = 3
	rail.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", rail)
	var filled := _flat(FRAME_GOLD, Color(0, 0, 0, 0), 0, 3, 0)
	filled.content_margin_top = 3
	filled.content_margin_bottom = 3
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	t.set_color("font_color", "CheckButton", INK)
	t.set_color("font_color", "Label", INK)
	t.set_color("font_color", "Title", TITLE_GOLD)
	t.set_constant("line_spacing", "Label", 2)
	if title_font != null:
		t.set_font("font", "Section", title_font)


## Riquadro velato delle tavole (classe .box): fondo appena dorato, filo d'oro trasparente, angoli di 14.
static func box_style(margin: int = 12) -> StyleBoxFlat:
	var s := _flat(BOX_BG, BOX_BORDER, 1, 14, margin)
	s.anti_aliasing = true
	return s


## Pulsante principale (classe .pb): oro pieno sfumato dall'alto in basso, filo chiaro, angoli di 12. La sfumatura e' una
## piccola immagine stirata dentro una StyleBoxTexture, cosi' resta morbida a ogni altezza.
static var _gold_cache := {}
static func _gold_box(top: Color, bottom: Color) -> StyleBox:
	var key := top.to_html() + bottom.to_html()
	if not _gold_cache.has(key):
		var n := 64
		var r := 12
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		var edge := Color("f0dca8")
		for y in n:
			for x in n:
				# copertura del rettangolo stondato (con un pixel di sfumatura sul bordo)
				var cx := clampf(x + 0.5, r, n - r)
				var cy := clampf(y + 0.5, r, n - r)
				var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length()
				var a := clampf(r + 0.5 - d, 0.0, 1.0)
				if a <= 0.0:
					img.set_pixel(x, y, Color(0, 0, 0, 0))
					continue
				var c := top.lerp(bottom, float(y) / float(n - 1))
				var border := clampf(r + 0.5 - d, 0.0, 1.0) - clampf(r - 0.5 - d, 0.0, 1.0)
				if x == 0 or y == 0 or x == n - 1 or y == n - 1:
					border = 1.0
				c = c.lerp(edge, clampf(border, 0.0, 1.0))
				c.a = a
				img.set_pixel(x, y, c)
		_gold_cache[key] = ImageTexture.create_from_image(img)
	var s := StyleBoxTexture.new()
	s.texture = _gold_cache[key]
	s.set_texture_margin_all(14)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 7
	s.content_margin_bottom = 7
	return s


## Fondo pieno per una pillola o una barra a partire da un inchiostro (INK_GOOD -> FILL_GOOD...): con la veste Galleria
## gli inchiostri sono chiari e il testo bianco sopra non si leggerebbe. Gli altri colori restano quelli.
static func fill_of(c: Color) -> Color:
	if c.is_equal_approx(INK_GOOD):
		return FILL_GOOD
	if c.is_equal_approx(INK_BAD):
		return FILL_BAD
	if c.is_equal_approx(INK_BLUE):
		return FILL_BLUE
	if c.is_equal_approx(INK_TITLE) or c.is_equal_approx(INK):
		return Color("6b5438")
	return c


## Prova dell'08/12/2026 (Federico): fondo delle finestre con l'immagine principale molto ingrandita e sfocata sotto il
## marrone del pannello. false = pannelli pieni.
static var window_blur := true
static var _blur_cache := {}


## Immagine molto sfocata (rimpicciolita a 40 px e riallargata con interpolazione cubica), in cache per texture.
static func blurred(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var key := tex.get_instance_id()
	if _blur_cache.has(key):
		return _blur_cache[key]
	var img := tex.get_image()
	if img == null or img.is_empty():
		return null
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var w := 40
	var h := maxi(4, roundi(40.0 * float(img.get_height()) / maxf(1.0, float(img.get_width()))))
	img.resize(w, h, Image.INTERPOLATE_LANCZOS)
	img.resize(w * 4, h * 4, Image.INTERPOLATE_CUBIC)
	var out := ImageTexture.create_from_image(img)
	_blur_cache[key] = out
	return out


## Mette sotto il pannello di `panel` (se e' un pannello Galleria) l'immagine `tex` sfocata e molto ingrandita.
static func window_backdrop(panel: Control, tex: Texture2D) -> void:
	if not modern or not window_blur or panel == null:
		return
	var current := panel.get_theme_stylebox("panel")
	if not current is GalleriaBox:
		return
	var plain := current as GalleriaBox
	if plain.backdrop != null and plain.has_meta("pieno"):
		plain = plain.get_meta("pieno") as GalleriaBox
	if tex == null:
		panel.remove_meta("fondo")
		panel.add_theme_stylebox_override("panel", plain)
		return
	# 18/12/2026: stesso fondo di prima = niente da rifare (ogni rinfresco della finestra della provincia ricreava lo stile)
	if panel.has_meta("fondo") and int(panel.get_meta("fondo")) == tex.get_instance_id() and current != plain:
		return
	panel.set_meta("fondo", tex.get_instance_id())
	var box := plain.with_backdrop(blurred(tex))
	box.set_meta("pieno", plain)
	panel.add_theme_stylebox_override("panel", box)


## Pulsante principale della finestra (Costruisci, Prosegui, Attacca...): oro pieno, come .pb nelle tavole.
static func style_primary(b: Button) -> void:
	b.theme_type_variation = "Primary"


## Blocco scuro sopra la mappa (veste moderna): legno quasi opaco, filo d'ottone sottile, angoli stondati, ombra morbida.
static func wood_box(radius: int = 14, margin: int = 10) -> StyleBoxFlat:
	var s := _flat(WOOD, WOOD_BORDER, 1, radius, margin)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 0   # niente ombre portate (richiesta di Federico, 29/11/2026: «troppe ombreggiature»)
	s.shadow_offset = Vector2(0, 5)
	s.anti_aliasing = true
	return s


## Applica il tema a tutta l'applicazione: lo fonde nel tema predefinito di Godot, che vale anche per i controlli sotto un
## CanvasLayer e per le finestre a comparsa (menu a tendina, suggerimenti). Si puo' chiamare piu' volte.
static func install(use_assets: bool = true) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.title = GAME_NAME   # titolo della finestra
	var t := build(use_assets)
	var target := ThemeDB.get_default_theme()
	target.merge_with(t)
	if t.default_font != null:
		target.default_font = t.default_font
		ThemeDB.fallback_font = t.default_font
	target.default_font_size = t.default_font_size
	ThemeDB.fallback_font_size = t.default_font_size


static var _bold: Font = null


## Carattere del testo in grassetto (Alegreya, asse wght 760): nomi delle tessere e numeri delle carte.
static func bold_font() -> Font:
	if _bold == null:
		_bold = _font(FONT_TEXT, 760)
	return _bold


static var _italic: Font = null


## Corsivo del testo: Alegreya inclinato (il progetto non ha il file corsivo), per le frasi dell'originale nei resoconti.
static func italic_font() -> Font:
	if _italic == null:
		var base := _font(FONT_TEXT, 500)
		if base == null:
			return null
		var v := FontVariation.new()
		v.base_font = base
		v.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(0.2, 1.0), Vector2.ZERO)
		_italic = v
	return _italic


static var _crisp: Font = null
static var _crisp_cache := {}
static var _crisp_theme: Theme = null

## Alegreya a peso fisso (500 e 760) senza contorni sovrapposti, ricavati dal carattere variabile con fontTools
## (instancer, OverlapMode.REMOVE): il campo di distanza del carattere variabile lasciava puntini accanto alle lettere.
const FONT_TEXT_CRISP := "res://assets/fonts/Alegreya-500-nitido.ttf"
const FONT_BOLD_CRISP := "res://assets/fonts/Alegreya-760-nitido.ttf"
## Fondamento senza contorni sovrapposti (fontTools removeOverlaps), con un altro nome interno come chiede la sua licenza
## OFL per le versioni modificate: col campo di distanza l'originale lasciava macchie su alcune lettere (g, a finale).
const FONT_TITLE_CRISP := "res://assets/fonts/Titoli-nitido.ttf"


## Carattere a campo di distanza a piu' canali (MSDF) per le parti scalate dell'interfaccia: la barra in basso cresce con
## la finestra (a 1920x1080 e' scalata 1,8 volte) e i caratteri normali, disegnati alla loro misura e poi ingranditi col
## nodo, uscivano sgranati (segnalazione di Federico dell'11/11/2026). Il campo di distanza resta definito a ogni scala e
## in ogni posizione. Provato e scartato il sovracampionamento per carattere: nitido solo a certe scale.
static func crisp_font(path: String) -> Font:
	if _crisp_cache.has(path):
		return _crisp_cache[path]
	var base := load(path) as FontFile
	if base == null:
		return null
	var msdf := base.duplicate() as FontFile
	msdf.multichannel_signed_distance_field = true
	msdf.msdf_pixel_range = 8
	msdf.msdf_size = 48
	_crisp_cache[path] = msdf
	return msdf


## Grassetto del testo, nitido a ogni scala (per le parti scalate dell'interfaccia).
static func crisp_text_bold() -> Font:
	return crisp_font(FONT_BOLD_CRISP)


## Tema da dare alla radice di una parte scalata dell'interfaccia (barra in basso): stessi caratteri del tema generale,
## in versione nitida. Tutto il resto (colori, misure, riquadri) viene dal tema generale.
static func crisp_theme() -> Theme:
	if _crisp_theme != null:
		return _crisp_theme
	var t := Theme.new()
	var text := crisp_font(FONT_TEXT_CRISP)
	var title := crisp_font(FONT_TITLE_CRISP)
	if text != null:
		t.default_font = text
	if title != null:
		for type_name in ["Button", "Title", "Subtitle"]:
			t.set_font("font", type_name, title)
	_crisp_theme = t
	return _crisp_theme


## Grassetto nitido anche quando l'interfaccia e' scalata (la barra in basso cresce con la finestra): campo di distanza a piu'
## canali (MSDF), che resta definito a ogni ingrandimento, con margine per il contorno. Per i numeri delle truppe sulle carte.
static func crisp_bold_font() -> Font:
	if _crisp != null:
		return _crisp
	var base := load(FONT_TEXT) as FontFile
	if base == null:
		return null
	var msdf := base.duplicate() as FontFile
	msdf.multichannel_signed_distance_field = true
	msdf.msdf_pixel_range = 14
	msdf.msdf_size = 48
	var v := FontVariation.new()
	v.base_font = msdf
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
	_crisp = v
	return _crisp


## Separatore tra due sezioni: una linea sottile color cuoio (il fregio dell'originale stava male sul pannello rifinito e
## nei pannelli stretti si sovrapponeva al testo; richiesta di Federico del 2026-11-10).
## Riquadro dei messaggi brevi in alto sulla mappa (richiesta di Federico del 2026-11-13): stessa cornice di menu e
## finestre, angoli stondati, margini piu' stretti perche' di solito e' una riga sola.
static func toast_box() -> StyleBox:
	if modern:
		var wood := wood_box(12, 10)   # notifica scura sopra la mappa, come il gruppo in alto (ADR-162)
		wood.content_margin_left = 18
		wood.content_margin_right = 18
		return wood
	var box := _panel_box(10, 8)
	if box is StyleBoxTexture:
		box.content_margin_left = FRAME_EDGE + 10
		box.content_margin_right = FRAME_EDGE + 10
		box.content_margin_top = FRAME_EDGE - 2
		box.content_margin_bottom = FRAME_EDGE - 2
	return box


static func divider() -> Control:
	var sep := HSeparator.new()
	sep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sep


## Immagine piccola dell'originale mostrata piu' grande: filtro lineare e nitidezza (sharpen.gdshader), cosi' i ritratti e le
## carte 50x50 restano leggibili a 1,5-2 volte senza un ingrandimento preparato a mano.
static func picture(tex: Texture2D, size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = size
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # le immagini rifatte sono piu' grandi del riquadro
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if AssetLibrary.is_full_building(tex):   # edificio a immagine piena (07/12/2026): riempie il riquadro, ritaglio ai lati
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		return r
	if tex != null and size.x > float(tex.get_width()) * 1.2 and wants_sharpen(tex):
		var shader := load(SHARPEN_SHADER) as Shader
		if shader != null:
			var m := ShaderMaterial.new()
			m.shader = shader
			m.set_shader_parameter("strength", 0.6)
			r.material = m
	return r


## Vero per le immagini piccole dell'originale, che la nitidezza aiuta; falso per quelle rifatte (vedi SHARPEN_MAX_SOURCE).
static func wants_sharpen(tex: Texture2D) -> bool:
	return tex != null and maxi(tex.get_width(), tex.get_height()) <= SHARPEN_MAX_SOURCE


## Ritratto di un personaggio con la cornice comune (richiesta di Federico dell'11/11: i ritratti nuovi, dipinti, non
## hanno la cornice di pietra dentro l'immagine): l'immagine riempie il riquadro e sopra si disegna, a codice e quindi
## nitida a ogni misura, una cornice sottile d'ottone tra due fili scuri con una borchia per angolo. Vale per tutti i
## ritratti: a quelli dell'originale `PortraitArt.portrait` toglie prima la cornice di pietra.
const PORTRAIT_BRASS := Color("d9b354")
const PORTRAIT_BRASS_DARK := Color("8a6a2a")
const PORTRAIT_INK := Color("120b06")
static func portrait(tex: Texture2D, size: Vector2) -> Control:
	var holder: Control = Panel.new() if modern else Control.new()
	holder.name = "Ritratto"
	holder.custom_minimum_size = size
	if modern:
		# veste moderna: angoli stondati e un filo d'ottone sottile, niente cornice a borchie
		var back := StyleBoxFlat.new()
		back.bg_color = Color("120d08")
		back.set_corner_radius_all(portrait_radius(size))
		back.anti_aliasing = true
		holder.add_theme_stylebox_override("panel", back)
		holder.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		# niente seconda riga attorno: le immagini stanno a filo con il loro bordo (Federico, 08/12/2026)
	else:
		holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := picture(tex, size)
	pic.name = "Immagine"
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(pic)
	var frame := Control.new()
	frame.name = "Cornice"
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw.connect(func() -> void: draw_portrait_frame(frame))
	holder.add_child(frame)
	return holder


## Edificio a immagine piena (08/12/2026, Federico: «una cornice e meno ritaglio per mantenere l'aspetto quadrato»):
## riquadro quadrato del lato minore di `size`, immagine intera con la cornice sottile dei ritratti. Le icone ritagliate
## (stili senza immagine piena) restano come prima.
static func building_picture(tex: Texture2D, size: Vector2) -> Control:
	if not AssetLibrary.is_full_building(tex):
		return picture(tex, size)
	var side := minf(size.x, size.y)
	var holder := portrait(tex, Vector2(side, side))
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return holder


static func portrait_frame_width(size: Vector2) -> float:
	return clampf(roundf(size.x * 0.03), 2.0, 6.0)


static func portrait_radius(size: Vector2) -> int:
	return clampi(roundi(minf(size.x, size.y) * 0.1), 4, 14)


## Riga d'oro velata attorno a un'immagine incorniciata (veste Galleria): 4 px fuori, raggio dell'immagine + 4.
static func draw_picture_ring(c: Control) -> void:
	var s := c.size
	if s.x < 40.0 or s.y < 40.0:
		return
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color(0.79, 0.64, 0.36, 0.4)
	ring.set_border_width_all(1)
	var r := portrait_radius(s)
	ring.set_corner_radius_all(r + 4)
	ring.anti_aliasing = true
	c.draw_style_box(ring, Rect2(Vector2(-4, -4), s + Vector2(8, 8)))


static func draw_portrait_frame(c: Control) -> void:
	var s := c.size
	if modern:
		var line := StyleBoxFlat.new()
		line.draw_center = false
		line.border_color = FRAME_GOLD
		line.set_border_width_all(1)
		line.set_corner_radius_all(portrait_radius(s))
		line.anti_aliasing = true
		c.draw_style_box(line, Rect2(Vector2.ZERO, s))
		return
	var w := portrait_frame_width(s)
	c.draw_rect(Rect2(0.5, 0.5, s.x - 1.0, s.y - 1.0), PORTRAIT_INK, false, 1.0)                            # filo scuro esterno
	c.draw_rect(Rect2(1.0 + w / 2.0, 1.0 + w / 2.0, s.x - 2.0 - w, s.y - 2.0 - w), PORTRAIT_BRASS_DARK, false, w)  # ottone
	c.draw_rect(Rect2(1.5, 1.5, s.x - 3.0, s.y - 3.0), PORTRAIT_BRASS, false, 1.0)                           # luce sul bordo
	c.draw_rect(Rect2(1.5 + w, 1.5 + w, s.x - 3.0 - 2.0 * w, s.y - 3.0 - 2.0 * w), PORTRAIT_INK, false, 1.0)  # filo scuro interno
	var k := 1.0 + w / 2.0
	var corners: Array[Vector2] = [Vector2(k, k), Vector2(s.x - k, k), Vector2(k, s.y - k), Vector2(s.x - k, s.y - k)]
	for corner in corners:
		c.draw_circle(corner, maxf(1.0, w * 0.42), PORTRAIT_BRASS)


## Scudo della fazione come immagine (vuota se manca l'esportazione).
static func shield(faction_id: String, size: Vector2 = Vector2(34, 40)) -> TextureRect:
	var r := picture(AssetLibrary.faction_shield(faction_id, size.y > 24.0), size)
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # lo stemma proprio e' piu' grande del riquadro
	return r


# --- interni ------------------------------------------------------------------------------------------------------


## Carattere del progetto; `weight` > 0 sceglie il peso di un carattere variabile (asse wght).
static func _font(path: String, weight: int) -> Font:
	var base := load(path) as FontFile
	if base == null:
		return null
	if weight <= 0:
		return base
	var v := FontVariation.new()
	v.base_font = base
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return v


## Pannello rifinito: carta, bordo di cuoio di 2 pixel con angoli stondati, ombra morbida.
## Pannello di menu e finestre. Con la veste nuova (ADR-028, scelta di Federico dell'11/11) e' la cornice a nove parti di
## `assets/ui/veste/pannello.webp`: legno, filo d'ottone, borchie e grana leggera di pergamena, angoli stondati (centro e
## bordi si ripetono senza giunte; si rigenera con tools/genera_pannello.py). Senza la veste nuova, o se l'immagine
## manca, resta il pannello color carta di ADR-023.
static func _panel_box(radius: int, margin: int) -> StyleBox:
	if modern:
		# veste Galleria (ADR-194): fondo scuro sfumato, bordo d'oro doppio, rosa dei venti negli angoli dei pannelli grandi
		var g := GalleriaBox.make(maxi(margin, 22), true)
		if g.base != null:
			return g
		var flat := _flat(PAPER, PANEL_EDGE, PANEL_EDGE_WIDTH, maxi(radius, 10), margin)
		flat.anti_aliasing = true
		return flat
	var frame := OriginalHud.skin_texture("pannello") if OriginalHud.veste_nuova else null
	if frame != null:
		var box := StyleBoxTexture.new()
		box.texture = frame
		box.set_texture_margin_all(FRAME_EDGE)
		box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		box.set_content_margin_all(margin + FRAME_PADDING)
		return box
	var s := _flat(PAPER, PANEL_BORDER, 2, radius, margin)
	s.border_blend = false
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 0 if modern else 10   # veste moderna: niente ombre portate (29/11/2026)
	s.shadow_offset = Vector2(0, 3)
	s.anti_aliasing = true
	return s


static func _flat(bg: Color, border: Color, border_width: int, radius: int, margin: int, margin_v: int = -1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin
	s.content_margin_right = margin
	s.content_margin_top = margin if margin_v < 0 else margin_v
	s.content_margin_bottom = margin if margin_v < 0 else margin_v
	return s


## Pergamena a nove parti: i bordi (`edge` pixel dell'immagine) non si deformano, il centro si ripete. Con `clean_top` si toglie
## il nastro del titolo dal bordo alto (altrimenti nei pannelli larghi si ripeterebbe): vedi `without_ribbon`.
static func _texture_box(original: String, edge: int, content: int, clean_top: bool = false) -> StyleBoxTexture:
	var tex := AssetLibrary.texture(original)
	if tex == null:
		return null
	if clean_top:
		var img := tex.get_image()
		img.convert(Image.FORMAT_RGBA8)
		tex = ImageTexture.create_from_image(without_ribbon(img, edge + 16))
	var s := StyleBoxTexture.new()
	s.texture = tex
	s.texture_margin_left = edge
	s.texture_margin_right = edge
	s.texture_margin_top = edge
	s.texture_margin_bottom = edge
	s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	s.content_margin_left = content
	s.content_margin_right = content
	s.content_margin_top = content
	s.content_margin_bottom = content
	return s


## Bordo alto senza il nastro del titolo: tra gli angoli, le prime `band` righe si rifanno con il bordo basso capovolto
## (anch'esso bruciato), sfumando nelle ultime righe per non lasciare una cucitura.
static func without_ribbon(img: Image, band: int) -> Image:
	var out := img.duplicate() as Image
	var w := img.get_width()
	var h := img.get_height()
	var corner := mini(90, w / 4)
	var fade := 10
	var side := 30   # sfumatura verso gli angoli, che restano quelli originali
	for y in band:
		var t := clampf(float(band - 1 - y) / float(fade), 0.0, 1.0)   # 1 = tutto dal basso, verso 0 nelle ultime righe
		for x in range(corner, w - corner):
			var tx := clampf(float(x - corner) / float(side), 0.0, 1.0) * clampf(float(w - corner - x) / float(side), 0.0, 1.0)
			var below := img.get_pixel(x, h - 1 - y)
			var here := img.get_pixel(x, y)
			out.set_pixel(x, y, here.lerp(below, t * tx))
	return out


## Casella disegnata a codice: quadrato d'inchiostro, con una croce se spuntata.
static func _check_icon(checked: bool) -> ImageTexture:
	var n := 18
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i in n:
		for w in 2:
			img.set_pixel(i, w, LEATHER)
			img.set_pixel(i, n - 1 - w, LEATHER)
			img.set_pixel(w, i, LEATHER)
			img.set_pixel(n - 1 - w, i, LEATHER)
	for x in range(2, n - 2):
		for y in range(2, n - 2):
			img.set_pixel(x, y, PAPER_LIGHT)
	if checked:
		for i in range(4, n - 4):
			for d in [-1, 0, 1]:
				img.set_pixel(clampi(i + d, 0, n - 1), i, INK_TITLE)
				img.set_pixel(clampi(n - 1 - i + d, 0, n - 1), i, INK_TITLE)
	return ImageTexture.create_from_image(img)


## Chiusura a × delle finestre (tavola approvata): quadratino di 32 px con filo marrone, al posto di «Chiudi (Esc)».
static func close_x(action: Callable, dark: bool = false) -> Button:
	var b := Button.new()
	b.name = "Chiudi"
	b.text = "×"
	b.tooltip_text = Lang.t("Chiudi (Esc)")
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(36, 36)
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 22)
	# veste Galleria (classe .xb): quadratino scuro velato con filo oro chiaro, uguale su pannelli e immagini
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.07, 0.047, 0.024, 0.6) if state == "normal" else Color(0.89, 0.75, 0.44, 0.22)
		sb.border_color = Color(0.94, 0.86, 0.66, 0.5) if state == "normal" else BUTTON_BORDER_HOVER
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(10)
		sb.anti_aliasing = true
		sb.content_margin_bottom = 3
		b.add_theme_stylebox_override(state, sb)
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(key, GOLD)
	if action.is_valid():
		b.pressed.connect(action)
	return b


## Pillola di filtro su carta (tavola: «Tutti · 9»): scura con l'oro se scelta, chiara se no.
static func style_filter_chip(b: Button, on: bool) -> void:
	# veste Galleria (classe .chip): pillola velata con filo d'oro; la scelta e' oro pieno con testo scuro
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("c9a35c") if on else Color(1.0, 0.925, 0.745, 0.06 if state == "normal" else 0.14)
		sb.border_color = Color("f0dca8") if on else Color(0.79, 0.64, 0.36, 0.45)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(18)
		sb.anti_aliasing = true
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		b.add_theme_stylebox_override(state, sb)
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(key, Color("1d140b") if on else GOLD)
	if on and crisp_text_bold() != null:
		b.add_theme_font_override("font", crisp_text_bold())


## Pulsante secondario: nella veste Galleria e' il pulsante comune del tema (classe .sb), quindi si tolgono solo le
## eventuali sostituzioni di prima. Il principale della finestra usa `style_primary`.
static func style_secondary(b: Button) -> void:
	b.theme_type_variation = &""
	for state in ["normal", "hover", "pressed", "disabled"]:
		b.remove_theme_stylebox_override(state)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		b.remove_theme_color_override(key)

