class_name IllustratedModal
extends PanelContainer
## Finestra con l'immagine come sfondo (richiesta di Federico del 2026-11-20: «tutti gli eventi con l'immagine come sfondo
## della modale»). Dentro la cornice dei pannelli: l'immagine copre tutta la superficie (ritagliata al centro), una sfumatura
## scura in alto regge la categoria e il titolo in chiaro, in basso una piastra di pergamena semitrasparente contiene il resto
## (`body`, inchiostri soliti). Senza immagine resta un fondo di cuoio scuro, cosi' i testi chiari si leggono comunque.
## La usano gli eventi storici, gli avvisi (CampaignUiAlerts), le notizie, i prigionieri e le proposte.

const RATIO := 9.0 / 16.0
const CATEGORY_GOOD := Color("a9d98f")
const CATEGORY_BAD := Color("ffab94")
const CATEGORY_NONE := Color("ecd29a")
const TITLE_COLOR := Color("f6ecd2")
const PLATE_ALPHA := 0.9
const FRAME_INSET := 12                   ## spessore visibile della cornice (tools/genera_pannello.py: FRAME)

var body: VBoxContainer
var _stage: MarginContainer
var _backdrop: ColorRect
var _picture: TextureRect
var _shade: TextureRect
var _category: Label
var _title: Label
var _width := 760.0
var _header: Panel                      ## veste Galleria: l'immagine incorniciata in testa, il testo sotto
var _ribbon: PanelContainer             ## veste Galleria: nastro d'oro del titolo
var _sheet: GalleriaBox                 ## veste Galleria: pannello (gli si mette sotto l'immagine sfocata)
const HEADER_RATIO := 0.46              ## altezza dell'immagine rispetto alla sua larghezza (tavola: 1000x520)
const SIDE := 40                        ## margine del testo sotto l'immagine (l'immagine invece arriva al bordo)
const RIBBON_BITE := 30                 ## quanto il nastro del titolo morde l'immagine


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	if UiTheme.modern:
		_build_modern()
		return
	add_theme_stylebox_override("panel", frame_box())
	_stage = MarginContainer.new()
	_stage.clip_contents = true
	for side in ["left", "right", "top", "bottom"]:
		_stage.add_theme_constant_override("margin_" + side, 0)
	add_child(_stage)
	_backdrop = ColorRect.new()
	_backdrop.color = Color("2a1d12")
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_backdrop)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_picture)
	_shade = TextureRect.new()
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.texture = shade_texture()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_shade)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 22)
	pad.add_theme_constant_override("margin_right", 22)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 18)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(pad)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(column)
	_category = Label.new()
	_category.add_theme_font_size_override("font_size", 15)
	_category.add_theme_color_override("font_outline_color", UiTheme.MAP_OUTLINE)
	_category.add_theme_constant_override("outline_size", 5)
	column.add_child(_category)
	_title = Label.new()
	_title.theme_type_variation = "Title"
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_font_size_override("font_size", 28)
	_title.add_theme_color_override("font_color", TITLE_COLOR)
	_title.add_theme_color_override("font_outline_color", UiTheme.MAP_OUTLINE)
	_title.add_theme_constant_override("outline_size", 7)
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	column.add_child(_title)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.custom_minimum_size = Vector2(0, 24)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", plate_box())
	column.add_child(plate)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	plate.add_child(body)
	set_width(_width)


## Veste moderna (ADR-162, tavola «Esito della battaglia» approvata): in testa l'immagine con una sfumatura scura e, sopra,
## categoria e titolo in chiaro; sotto, su carta piena, il resto (`body`). Senza immagine la testata resta di cuoio scuro.
func _build_modern() -> void:
	# veste Galleria (tavola «4 · Avviso illustrato», ADR-194): pannello scuro con le rose dei venti, l'immagine in testa
	# a filo con il bordo (Federico, 08/12/2026: niente margini attorno alle immagini), il titolo su un nastro d'oro che
	# morde il bordo basso dell'immagine, testo al centro
	_sheet = GalleriaBox.make(0, false)
	add_theme_stylebox_override("panel", _sheet)
	clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW   # l'immagine segue gli angoli stondati del pannello
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	_header = Panel.new()
	var back := StyleBoxFlat.new()
	back.bg_color = Color("120d08")
	_header.add_theme_stylebox_override("panel", back)
	_header.clip_contents = true
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_header)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_header.add_child(_picture)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	g.colors = PackedColorArray([Color(0.07, 0.05, 0.03, 0.0), Color(0.07, 0.05, 0.03, 0.0), Color(0.07, 0.05, 0.03, 0.55)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	_shade = TextureRect.new()
	_shade.texture = gt
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_header.add_child(_shade)
	# nastro d'oro del titolo, 30 px sopra il bordo basso dell'immagine
	var ribbon_row := MarginContainer.new()
	ribbon_row.add_theme_constant_override("margin_top", -RIBBON_BITE)
	ribbon_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ribbon_row)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon_row.add_child(center)
	_ribbon = PanelContainer.new()
	var gold := UiTheme._gold_box(Color("e3c06f"), Color("b08a3e"))
	gold.content_margin_left = 40
	gold.content_margin_right = 40
	gold.content_margin_top = 6
	gold.content_margin_bottom = 8
	_ribbon.add_theme_stylebox_override("panel", gold)
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_ribbon)
	_title = Label.new()
	_title.theme_type_variation = "Title"
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_color_override("font_color", Color("1d140b"))
	_ribbon.add_child(_title)
	_ribbon.visible = false   # senza titolo niente nastro vuoto: compare con set_title
	_category = Label.new()
	_category.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_category.add_theme_font_size_override("font_size", 13)
	var cat_pad := MarginContainer.new()
	cat_pad.add_theme_constant_override("margin_top", 8)
	cat_pad.add_child(_category)
	root.add_child(cat_pad)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", SIDE)
	pad.add_theme_constant_override("margin_right", SIDE)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 26)
	root.add_child(pad)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	pad.add_child(body)
	# filo d'oro e rose dei venti sopra l'immagine (i figli ritagliati coprirebbero il bordo del pannello)
	var rim := Panel.new()
	rim.name = "Filo"
	rim.add_theme_stylebox_override("panel", GalleriaBox.rim())
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rim)
	set_width(_width)


## Larghezza della finestra: l'immagine resta in 16:9 (l'altezza cresce solo se il testo non ci sta).
func set_width(width: float) -> void:
	_width = width
	if _header != null:
		_header.custom_minimum_size = Vector2(width, roundf(width * HEADER_RATIO))
		body.custom_minimum_size.x = width - 2.0 * SIDE
		_fit_title()
		reset_size()
		return
	_stage.custom_minimum_size = Vector2(width, roundf(width * RATIO))
	reset_size()


func get_width() -> float:
	return _width


## Altezza della testata (veste moderna) o della scena con l'immagine (veste classica) data da `set_width`.
func full_header_height() -> float:
	return roundf(_width * (HEADER_RATIO if _header != null else RATIO))


## Accorcia la testata, per le finestre con molto contenuto (finestra di battaglia con molte armate, 04/12/2026);
## `set_width` la riporta all'altezza piena. L'immagine resta ritagliata al centro.
func set_header_height(height: float) -> void:
	var h := clampf(height, 0.0, full_header_height())
	if _header != null:
		_header.custom_minimum_size.y = h
	else:
		_stage.custom_minimum_size.y = h
	reset_size()


## Immagine di sfondo (null = fondo di cuoio).
func set_picture(tex: Texture2D) -> void:
	_picture.texture = tex
	_picture.visible = tex != null
	if _sheet != null:
		UiTheme.window_backdrop(self, tex)   # prova: fondo con l'immagine sfocata sotto il marrone


func has_picture() -> bool:
	return _picture.texture != null


## Riga piccola sopra il titolo; `outcome` e' un CampaignUiAlerts.ESITO_* e ne sceglie il colore.
func set_category(text: String, outcome: String = "") -> void:
	_category.text = text
	_category.visible = text != ""
	var color := CATEGORY_NONE
	if outcome == CampaignUiAlerts.ESITO_GOOD:
		color = CATEGORY_GOOD
	elif outcome == CampaignUiAlerts.ESITO_BAD:
		color = CATEGORY_BAD
	_category.add_theme_color_override("font_color", color)


func set_title(text: String) -> void:
	_title.text = text
	_title.visible = text != ""
	if _ribbon != null:
		_ribbon.visible = text != ""
		_fit_title()


## Larghezza del titolo sul nastro d'oro: quella della riga intera, al massimo tre quarti dell'immagine (i titoli lunghi
## vanno a capo). Un'etichetta che va a capo, dentro un contenitore che centra, altrimenti si stringerebbe a una lettera.
func _fit_title() -> void:
	if _ribbon == null:
		return
	var font := _title.get_theme_font("font")
	if font == null:
		font = ThemeDB.fallback_font
	var w := font.get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	_title.custom_minimum_size.x = ceilf(minf(w + 4.0, _width * 0.7))


func category_text() -> String:
	return _category.text


func title_text() -> String:
	return _title.text


## Cornice dei pannelli senza il giro di pergamena interno (richiesta di Federico del 2026-11-20: «togliere quel bordo
## intorno alle tavole, per farle aderire alle cornici»): l'immagine parte dal filo d'ottone.
static func frame_box() -> StyleBox:
	var box := UiTheme._panel_box(UiTheme.PANEL_RADIUS, 0)
	box.set_content_margin_all(FRAME_INSET if box is StyleBoxTexture else 2)
	return box


## Sfumatura verticale: scura in alto (titolo), chiara al centro (l'immagine), un po' scura in basso (piastra).
static func shade_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0.72), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.45)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(0, 1)
	t.width = 4
	t.height = 128
	return t


## Piastra di pergamena semitrasparente sotto il testo.
static func plate_box() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UiTheme.PAPER, PLATE_ALPHA)
	box.border_color = Color(UiTheme.LEATHER, 0.7)
	box.set_border_width_all(1)
	box.set_corner_radius_all(10)
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 0 if UiTheme.modern else 6   # veste moderna: niente ombre portate (29/11/2026)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	return box
