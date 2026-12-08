class_name DecorLayer
extends Node2D
## Decorazioni tardo medievali della mappa del mondo (richiesta di Federico del 04/12/2026: «abbellisci la mappa di gioco con
## rose dei venti e decorazioni tipiche delle mappe tardo medievali»): rose dei venti con le 32 linee dei portolani, navi,
## mostri marini, sirena, teste di vento e il cartiglio del titolo, tutti sull'acqua.
##
## Posizioni e linee vengono da `data/mappa_mondo/decorazioni.json` (tools/mondo/decorazioni.py, da decorazioni.cfg); le
## immagini sono in `assets/rifatti/mappa/decorazioni/` (dipinte con AI Playground, scontornate da
## tools/mondo/prepara_decorazioni.py). Sta subito sopra la plancia, sotto confini, nomi e pedine; non riceve clic.
## Le linee hanno uno spessore di circa un pixel dello schermo da lontano e di LINE_MIN_MAP pixel della mappa da vicino.

const DATA_FILE := "res://data/mappa_mondo/decorazioni.json"
const IMAGE_DIR := "res://assets/rifatti/mappa/decorazioni/"
const LINE_COLORS := [Color(0.16, 0.12, 0.09), Color(0.15, 0.36, 0.20), Color(0.66, 0.16, 0.12)]   ## vento, mezzo vento, quarta
const LINE_ALPHA := 0.168   ## Federico, 04/12/2026: «linee troppo evidenti, riduci del 40% l'opacita'» (era 0.28)
const ITEM_ALPHA := 0.372   ## Federico, 04/12/2026: opacita' delle decorazioni -40% (era 0.62)
const LINE_SCREEN_PX := 1.1
const LINE_MIN_MAP := 2.2
const TITLE_COLOR := Color(0.27, 0.16, 0.07, 0.51)   ## scritta del cartiglio, -40% con le decorazioni (era 0.85)

var camera: Camera2D
var shown := true
var _items: Array[Dictionary] = []    ## {texture, rect: Rect2, flip: bool, alpha: float, text: String}
var _lines := PackedVector2Array()     ## coppie di punti
var _line_colors := PackedColorArray()  ## un colore per pezzo
var _font: Font
var _zoom := -1.0
var _width := -1.0


## Legge decorazioni e linee per la mappa normale o con Atlantide. Falso se i dati mancano (nessuna decorazione).
func load_decorations(auror: bool) -> bool:
	_items.clear()
	_lines.clear()
	_line_colors.clear()
	var data := read_data()
	if data.is_empty():
		queue_redraw()
		return false
	for d in data.get("decorazioni", []):
		var path: String = IMAGE_DIR + str(d.get("immagine", "")) + ".webp"
		var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
		if tex == null:
			push_warning("Decorazione della mappa senza immagine: %s" % path)
			continue
		var size := Vector2(float(d.get("w", 0)), float(d.get("h", 0)))
		var center := Vector2(float(d.get("x", 0)), float(d.get("y", 0)))
		_items.append({"texture": tex, "rect": Rect2(center - size / 2.0, size), "flip": bool(d.get("specchia", false)),
			"alpha": float(d.get("alfa", ITEM_ALPHA)), "text": Lang.t(str(d.get("testo", ""))) if d.has("testo") else ""})
	for s in data.get("rotte_auror" if auror else "rotte", []):
		var seg: Array = s
		if seg.size() < 6:
			continue
		var c: Color = LINE_COLORS[clampi(int(seg[4]), 0, 2)]
		c.a = LINE_ALPHA * clampf(float(seg[5]), 0.0, 1.0)
		if c.a <= 0.01:
			continue
		_lines.append(Vector2(float(seg[0]), float(seg[1])))
		_lines.append(Vector2(float(seg[2]), float(seg[3])))
		_line_colors.append(c)
	if _font == null:
		_font = UiTheme.crisp_font(UiTheme.FONT_TITLE_CRISP)
	queue_redraw()
	return true


## Contenuto di decorazioni.json ({} se manca o non si legge).
static func read_data() -> Dictionary:
	if not FileAccess.file_exists(DATA_FILE):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_FILE))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func item_count() -> int:
	return _items.size()


func line_count() -> int:
	return _line_colors.size()


func set_shown(on: bool) -> void:
	shown = on
	visible = on


func _process(_delta: float) -> void:
	if camera == null or not shown:
		return
	var z := camera.zoom.x
	if absf(z - _zoom) > maxf(_zoom, 0.0001) * 0.05:
		_zoom = z
		var w := maxf(LINE_MIN_MAP, LINE_SCREEN_PX / maxf(z, 0.0001))
		if absf(w - _width) > _width * 0.05:
			_width = w
			queue_redraw()


func _draw() -> void:
	if not shown:
		return
	var w := _width if _width > 0.0 else LINE_MIN_MAP
	for i in _line_colors.size():
		draw_line(_lines[2 * i], _lines[2 * i + 1], _line_colors[i], w, true)
	for it in _items:
		var rect: Rect2 = it["rect"]
		var tint := Color(1, 1, 1, float(it["alpha"]))
		if it["flip"]:
			# specchiata attorno al proprio centro. Non con la larghezza negativa: Godot gira l'immagine ma non riporta
			# indietro il rettangolo, che finiva spostato di tutta la larghezza (cocca sull'Australia, Federico 04/12/2026)
			draw_set_transform(Vector2(2.0 * rect.get_center().x, 0.0), 0.0, Vector2(-1.0, 1.0))
			draw_texture_rect(it["texture"], rect, false, tint)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_texture_rect(it["texture"], rect, false, tint)
		var text: String = it["text"]
		if text != "" and _font != null:
			_draw_title(rect, text)


## Scritta del cartiglio: centrata nella parte piana del rotolo (tra i due rulli), corpo in proporzione all'altezza.
func _draw_title(rect: Rect2, text: String) -> void:
	var size := int(rect.size.y * 0.24)
	var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var max_w := rect.size.x * 0.66
	if width > max_w:
		size = int(size * max_w / width)
		width = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := rect.get_center() + Vector2(-width / 2.0, size * 0.35)
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, TITLE_COLOR)
