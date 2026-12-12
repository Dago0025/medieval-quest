class_name LoadingScreen
extends CanvasLayer
## Schermata di caricamento (richiesta di Federico del 30/11/2026: avviare o caricare una partita richiede qualche secondo e
## non era chiaro se il gioco stesse partendo). Copre tutta la finestra con il nome del gioco, un anello d'oro che gira, la
## fase in corso e una barra di avanzamento. Si apre dal menu (o dalla mappa per un caricamento) e resta figlia della radice:
## sopravvive al cambio di scena, cosi' la mappa la aggiorna fase per fase (`step`) e la chiude a lavoro finito (`close`).
## Durante le fasi pesanti la finestra non si ridisegna: tra una fase e l'altra chi carica lascia passare un fotogramma
## (`await get_tree().process_frame`), cosi' testo, barra e anello avanzano.

const LAYER := 120
const BACKGROUND := Color("120c07")
const RING_RADIUS := 30.0
const BAR_SIZE := Vector2(340, 6)
const LOGO := "res://assets/ui/logo.webp"   ## logo del gioco (lo stesso del menu iniziale)
const LOGO_SIZE := 150.0

static var _instance: LoadingScreen = null

var _status: Label
var _spinner: Control
var _bar: Control
var _angle := 0.0
var _progress := 0.0
var _shown := 0.0
var _closing := false


## Apre la schermata (o la riusa se e' gia' aperta) con il testo indicato.
static func open(tree: SceneTree, text: String = "") -> void:
	if not is_open():
		_instance = LoadingScreen.new()
		tree.root.add_child(_instance)
	_instance._closing = false
	_instance.modulate_all(1.0)
	_instance.set_status(text if text != "" else Lang.t("Caricamento della partita…"), _instance._progress)


## Aggiorna la fase in corso e l'avanzamento (0..1), se la schermata e' aperta.
static func step(text: String, progress: float) -> void:
	if is_open():
		_instance.set_status(text, progress)


## Chiude la schermata con una breve dissolvenza.
static func close() -> void:
	if not is_open():
		return
	var screen := _instance
	_instance = null
	screen._closing = true
	screen.set_status(screen._status.text, 1.0)
	var tween := screen.create_tween()
	tween.tween_method(screen.modulate_all, 1.0, 0.0, 0.25)
	tween.tween_callback(screen.queue_free)


static func is_open() -> bool:
	return _instance != null and is_instance_valid(_instance) and not _instance._closing


func _init() -> void:
	layer = LAYER
	var root := Control.new()
	root.name = "Caricamento"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP   # niente clic sulla mappa sotto
	add_child(root)
	var back := ColorRect.new()
	back.color = BACKGROUND
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(back)
	# fondo: il porto del menu iniziale molto sfocato sotto un velo scuro (Federico, 11/12/2026), come le finestre
	var porto := blurred_background()
	if porto != null:
		var pic := TextureRect.new()
		pic.texture = porto
		pic.set_anchors_preset(Control.PRESET_FULL_RECT)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(pic)
		var veil := ColorRect.new()
		veil.color = Color(BACKGROUND, VEIL)
		veil.set_anchors_preset(Control.PRESET_FULL_RECT)
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)
	if ResourceLoader.exists(LOGO):
		var logo := TextureRect.new()
		logo.texture = load(LOGO) as Texture2D
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(LOGO_SIZE, LOGO_SIZE)
		logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(logo)
	var title := Label.new()
	title.text = UiTheme.GAME_NAME
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	title.add_theme_font_size_override("font_size", 44)
	var title_font := _load_font(UiTheme.FONT_TITLE)
	if title_font != null:
		title.add_theme_font_override("font", title_font)
	column.add_child(title)
	_spinner = Control.new()
	_spinner.custom_minimum_size = Vector2(RING_RADIUS * 2.0 + 12.0, RING_RADIUS * 2.0 + 12.0)
	_spinner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_spinner.draw.connect(_draw_spinner)
	column.add_child(_spinner)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_color_override("font_color", UiTheme.WOOD_TEXT)
	_status.add_theme_font_size_override("font_size", 18)
	var text_font := _load_font(UiTheme.FONT_TEXT)
	if text_font != null:
		_status.add_theme_font_override("font", text_font)
	column.add_child(_status)
	_bar = Control.new()
	_bar.custom_minimum_size = BAR_SIZE
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.draw.connect(_draw_bar)
	column.add_child(_bar)


## Sfondo del menu iniziale (il porto) sfocato: ridotto a 64 punti di larghezza e riallargato. Null senza l'immagine.
const PORT_BACKGROUND := "res://assets/ui/menu/sfondo.webp"
const VEIL := 0.55
static var _blurred_port: Texture2D = null
static func blurred_background() -> Texture2D:
	if _blurred_port != null:
		return _blurred_port
	if not ResourceLoader.exists(PORT_BACKGROUND):
		return null
	var tex := load(PORT_BACKGROUND) as Texture2D
	var img := tex.get_image() if tex != null else null
	if img == null or img.is_empty():
		return null
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var h := maxi(4, roundi(64.0 * float(img.get_height()) / maxf(1.0, float(img.get_width()))))
	img.resize(64, h, Image.INTERPOLATE_LANCZOS)
	img.resize(64 * 6, h * 6, Image.INTERPOLATE_CUBIC)
	_blurred_port = ImageTexture.create_from_image(img)
	return _blurred_port


static func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	return null


func set_status(text: String, progress: float) -> void:
	_status.text = text
	_progress = clampf(maxf(progress, _progress), 0.0, 1.0)
	_shown = maxf(_shown, _progress * 0.6)   # la barra parte subito verso il nuovo valore
	_spinner.queue_redraw()
	_bar.queue_redraw()


## Trasparenza di tutta la schermata (dissolvenza di chiusura).
func modulate_all(alpha: float) -> void:
	for child in get_children():
		if child is CanvasItem:
			(child as CanvasItem).modulate.a = alpha


func _process(delta: float) -> void:
	_angle = fmod(_angle + delta * 4.5, TAU)
	_shown = move_toward(_shown, _progress, delta * 1.5)
	_spinner.queue_redraw()
	_bar.queue_redraw()


func _draw_spinner() -> void:
	var c := _spinner.size / 2.0
	_spinner.draw_arc(c, RING_RADIUS, 0.0, TAU, 64, Color(UiTheme.GOLD_DEEP, 0.35), 3.0, true)
	_spinner.draw_arc(c, RING_RADIUS, _angle, _angle + TAU * 0.28, 32, UiTheme.GOLD, 4.0, true)
	_spinner.draw_arc(c, RING_RADIUS - 9.0, -_angle * 0.7, -_angle * 0.7 + TAU * 0.18, 24, Color(UiTheme.GOLD, 0.55), 2.0, true)


func _draw_bar() -> void:
	var rect := Rect2(Vector2.ZERO, _bar.size)
	_bar.draw_rect(rect, Color(UiTheme.GOLD_DEEP, 0.3))
	_bar.draw_rect(Rect2(Vector2.ZERO, Vector2(_bar.size.x * _shown, _bar.size.y)), UiTheme.GOLD)
