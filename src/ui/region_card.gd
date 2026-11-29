class_name RegionCard
extends PanelContainer
## Scheda rapida della regione scelta (veste moderna, ADR-162; tavola «Variante B — selezione» approvata da Federico il
## 29/11/2026): compare accanto alla regione sulla mappa, con l'icona del castello, il nome, rendita, commercio e lealta',
## il rischio di rivolta a parole e colori, la costruzione e l'arruolamento in corso e i comandi Costruisci, Arruola,
## Dettagli (la pergamena completa) e le frecce per le province. Solo disegno: i comandi escono come segnali.

signal build_pressed
signal train_pressed
signal details_pressed
signal cycle(step: int)
signal close_pressed

const WIDTH := 400.0
const POINTER := 9.0            ## punta verso la regione, sul lato sinistro
const GAP := 26.0               ## distanza dal punto della regione

var anchor_region := ""         ## regione mostrata (la mappa la tiene accanto al suo punto)
var _box: VBoxContainer
var _pointer_left := true


func _init() -> void:
	name = "SchedaRegione"
	custom_minimum_size = Vector2(WIDTH, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiTheme.PAPER
	sb.border_color = UiTheme.PANEL_EDGE
	sb.set_border_width_all(UiTheme.PANEL_EDGE_WIDTH)
	sb.set_corner_radius_all(12)
	sb.shadow_color = Color(0, 0, 0, 0.42)
	sb.shadow_size = 0   # niente ombre portate (richiesta di Federico, 29/11/2026: «troppe ombreggiature»)
	sb.shadow_offset = Vector2(0, 5)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	sb.anti_aliasing = true
	add_theme_stylebox_override("panel", sb)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	add_child(_box)
	draw.connect(_draw_pointer)


## `d`: {"regione", "nome", "sottotitolo", "icona" (Texture2D), "stemma" (Texture2D), "dati": [[etichetta, valore]],
## "rischio": {"testo", "nota", "colore"}, "in_corso": [{"icona", "testo"}], "righe": PackedStringArray,
## "comandi": bool (Costruisci e Arruola), "frecce": bool, "suggerimento_costruisci", "suggerimento_arruola"}.
func show_for(d: Dictionary) -> void:
	anchor_region = str(d.get("regione", ""))
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	# intestazione: icona, nome e sottotitolo, frecce e chiusura
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_box.add_child(head)
	var icon: Texture2D = d.get("icona")
	if icon != null:
		var pic := UiTheme.picture(icon, Vector2(68, 50))
		head.add_child(pic)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	names.add_child(title_row)
	var shield: Texture2D = d.get("stemma")
	if shield != null:
		var sh := UiTheme.picture(shield, Vector2(20, 24))
		sh.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_row.add_child(sh)
	var title := Label.new()
	title.text = str(d.get("nome", ""))
	title.theme_type_variation = "Title"
	title.add_theme_font_size_override("font_size", 27)
	title.add_theme_color_override("font_color", UiTheme.INK)
	title.clip_text = true
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(title)
	var sub := Label.new()
	sub.text = str(d.get("sottotitolo", ""))
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", UiTheme.INK_FAINT)
	sub.visible = sub.text != ""
	names.add_child(sub)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 4)
	tools.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(tools)
	if bool(d.get("frecce", false)):
		tools.add_child(_round_button("‹", Lang.t("Provincia precedente (,)"), func() -> void: cycle.emit(-1)))
		tools.add_child(_round_button("›", Lang.t("Provincia successiva (.)"), func() -> void: cycle.emit(1)))
	tools.add_child(_round_button("×", Lang.t("Chiudi (Esc)"), func() -> void: close_pressed.emit()))
	# tre numeri
	var stats: Array = d.get("dati", [])
	if not stats.is_empty():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_box.add_child(row)
		for pair in stats:
			row.add_child(_stat(str(pair[0]), str(pair[1]), str(pair[2]) if pair.size() > 2 else ""))
	# rischio di rivolta
	var risk: Dictionary = d.get("rischio", {})
	if not risk.is_empty():
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 3)
		_box.add_child(col)
		var pill := Label.new()
		pill.text = str(risk.get("testo", ""))
		var ps := StyleBoxFlat.new()
		ps.bg_color = risk.get("colore", UiTheme.INK_GOOD)
		ps.set_corner_radius_all(10)
		ps.content_margin_left = 10
		ps.content_margin_right = 10
		ps.content_margin_top = 1
		ps.content_margin_bottom = 2
		pill.add_theme_stylebox_override("normal", ps)
		pill.add_theme_color_override("font_color", Color.WHITE)
		pill.add_theme_font_size_override("font_size", 14)
		if UiTheme.bold_font() != null:
			pill.add_theme_font_override("font", UiTheme.bold_font())
		pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		col.add_child(pill)
		var note := Label.new()
		note.text = str(risk.get("nota", ""))
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_font_size_override("font_size", 14)
		note.add_theme_color_override("font_color", UiTheme.INK_FAINT)
		note.visible = note.text != ""
		col.add_child(note)
	# costruzione e arruolamento in corso
	for job in d.get("in_corso", []):
		var line := PanelContainer.new()
		var ls := StyleBoxFlat.new()
		ls.bg_color = Color(1.0, 0.98, 0.92, 0.55)
		ls.border_color = Color(UiTheme.LEATHER, 0.35)
		ls.set_border_width_all(1)
		ls.set_corner_radius_all(8)
		ls.set_content_margin_all(6)
		line.add_theme_stylebox_override("panel", ls)
		_box.add_child(line)
		var lr := HBoxContainer.new()
		lr.add_theme_constant_override("separation", 10)
		line.add_child(lr)
		var jt: Texture2D = job.get("icona")
		if jt != null:
			lr.add_child(UiTheme.picture(jt, Vector2(48, 36)))
		var jl := Label.new()
		jl.text = str(job.get("testo", ""))
		jl.add_theme_font_size_override("font_size", 14)
		jl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		jl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		jl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lr.add_child(jl)
	# righe libere (zona di mare, provincia fuori vista, rapporti)
	var lines: PackedStringArray = d.get("righe", PackedStringArray())
	if not lines.is_empty():
		var text := Label.new()
		text.text = "\n".join(lines)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_theme_font_size_override("font_size", 15)
		_box.add_child(text)
	# comandi
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	_box.add_child(buttons)
	if bool(d.get("comandi", false)):
		var b1 := _action(Lang.t("Costruisci"), str(d.get("suggerimento_costruisci", "")), true)
		b1.pressed.connect(func() -> void: build_pressed.emit())
		buttons.add_child(b1)
		var b2 := _action(Lang.t("Arruola"), str(d.get("suggerimento_arruola", "")), false)
		b2.pressed.connect(func() -> void: train_pressed.emit())
		buttons.add_child(b2)
	var b3 := _action(Lang.t("Dettagli"), Lang.t("La pergamena completa della provincia (doppio clic o clic destro sulla provincia)"), false)
	b3.pressed.connect(func() -> void: details_pressed.emit())
	buttons.add_child(b3)
	visible = true
	reset_size()


## Accanto al punto `screen` della regione, dentro `view` e fuori dai rettangoli `avoid` (gruppo in alto, striscia).
func place_near(screen: Vector2, view: Vector2, avoid: Array = []) -> void:
	var s := get_combined_minimum_size()
	size = s
	var pos := Vector2(screen.x + GAP, screen.y - s.y * 0.38)
	_pointer_left = true
	if pos.x + s.x > view.x - 12.0:
		pos.x = screen.x - GAP - s.x   # non sta a destra: va a sinistra del punto
		_pointer_left = false
	pos.x = clampf(pos.x, 12.0, maxf(12.0, view.x - s.x - 12.0))
	pos.y = clampf(pos.y, 12.0, maxf(12.0, view.y - s.y - 12.0))
	for r in avoid:
		var rect := r as Rect2
		if rect.intersects(Rect2(pos, s)):
			if rect.position.y < view.y * 0.5:
				pos.y = maxf(pos.y, rect.end.y + 10.0)   # sotto il gruppo in alto
			else:
				pos.y = minf(pos.y, rect.position.y - s.y - 10.0)   # sopra la striscia
	position = pos.round()
	set_meta("punto", screen - position)
	queue_redraw()


func _draw_pointer() -> void:
	var p: Vector2 = get_meta("punto", Vector2(-100, 30))
	var y := clampf(p.y, 18.0, size.y - 18.0)
	var x := -POINTER if _pointer_left else size.x + POINTER
	var base := 0.0 if _pointer_left else size.x
	var pts := PackedVector2Array([Vector2(base, y - POINTER), Vector2(x, y), Vector2(base, y + POINTER)])
	draw_colored_polygon(pts, UiTheme.PAPER)
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2]]), UiTheme.PANEL_EDGE, float(UiTheme.PANEL_EDGE_WIDTH), true)


func _stat(label: String, value: String, tip: String) -> Control:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(1.0, 0.98, 0.92, 0.55)
	s.border_color = Color(UiTheme.LEATHER, 0.35)
	s.set_border_width_all(1)
	s.set_corner_radius_all(8)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 5
	s.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", s)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.tooltip_text = tip
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(col)
	var l := Label.new()
	l.text = label.to_upper()
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", UiTheme.INK_FAINT)
	col.add_child(l)
	var v := Label.new()
	v.text = value
	v.add_theme_font_size_override("font_size", 18)
	if UiTheme.bold_font() != null:
		v.add_theme_font_override("font", UiTheme.bold_font())
	col.add_child(v)
	return p


func _action(text: String, tip: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 40)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if not primary:
		for state in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(1.0, 0.98, 0.92, 0.65) if state != "hover" else Color(1.0, 0.99, 0.95, 0.95)
			sb.border_color = UiTheme.PANEL_BORDER if state != "hover" else UiTheme.GOLD_DEEP
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(10)
			sb.content_margin_left = 10
			sb.content_margin_right = 10
			b.add_theme_stylebox_override(state, sb)
		for color_name in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(color_name, UiTheme.INK)
	return b


func _round_button(glyph: String, tip: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = glyph
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(32, 32)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(action)
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0) if state == "normal" else Color(UiTheme.GOLD_DEEP, 0.18)
		sb.border_color = Color(UiTheme.LEATHER, 0.45)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(8)
		b.add_theme_stylebox_override(state, sb)
	for color_name in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(color_name, UiTheme.INK)
	return b
