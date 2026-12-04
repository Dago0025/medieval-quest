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
var _header: Panel                      ## veste moderna: l'immagine in testa, il testo sotto su carta piena
const HEADER_RATIO := 0.36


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
	var sheet := StyleBoxFlat.new()
	sheet.bg_color = UiTheme.PAPER
	sheet.border_color = UiTheme.PANEL_EDGE
	sheet.set_border_width_all(UiTheme.PANEL_EDGE_WIDTH)
	sheet.set_corner_radius_all(14)
	sheet.shadow_color = Color(0, 0, 0, 0.45)
	sheet.shadow_size = 0   # niente ombre portate (richiesta di Federico, 29/11/2026: «troppe ombreggiature»)
	sheet.shadow_offset = Vector2(0, 6)
	sheet.anti_aliasing = true
	sheet.set_content_margin_all(frame_box().get_content_margin(SIDE_LEFT))   # l'immagine aderisce alla cornice
	add_theme_stylebox_override("panel", sheet)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	_header = Panel.new()
	var top := StyleBoxFlat.new()
	top.bg_color = Color("2a1d12")
	top.corner_radius_top_left = 13
	top.corner_radius_top_right = 13
	top.anti_aliasing = true
	_header.add_theme_stylebox_override("panel", top)
	_header.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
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
	g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	g.colors = PackedColorArray([Color(0.08, 0.05, 0.02, 0.15), Color(0.08, 0.05, 0.02, 0.0), Color(0.08, 0.05, 0.02, 0.88)])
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
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 2)
	words.alignment = BoxContainer.ALIGNMENT_END
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.offset_left = 26
	words.offset_right = -26
	words.offset_bottom = -18
	_header.add_child(words)
	_category = Label.new()
	_category.add_theme_font_size_override("font_size", 14)
	_category.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_category.add_theme_constant_override("outline_size", 3)
	words.add_child(_category)
	_title = Label.new()
	_title.theme_type_variation = "Title"
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.add_theme_font_size_override("font_size", 38)
	_title.add_theme_color_override("font_color", TITLE_COLOR)
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_title.add_theme_constant_override("shadow_offset_y", 2)
	words.add_child(_title)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 26)
	pad.add_theme_constant_override("margin_right", 26)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 20)
	root.add_child(pad)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	pad.add_child(body)
	set_width(_width)


## Larghezza della finestra: l'immagine resta in 16:9 (l'altezza cresce solo se il testo non ci sta).
func set_width(width: float) -> void:
	_width = width
	if _header != null:
		_header.custom_minimum_size = Vector2(width, roundf(width * HEADER_RATIO))
		body.custom_minimum_size.x = width - 52.0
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
