class_name DetailViews
extends RefCounted
## Finestre di dettaglio della veste moderna, fedeli alle tavole del 29/11/2026 («Dettaglio della provincia», «Diplomazia»,
## «Corsa al dominio»): testata dipinta da bordo a bordo con sfumatura, corpo su carta a riquadri. Solo costruzione di
## nodi: i dati vengono da CampaignUiDetails, i comandi passano dai Callable del dizionario `act` (campaign_map).

const DARK := Color(0.07, 0.043, 0.02)
const CREAM := Color("f0dca8")
const CREAM_FAINT := Color("e1cfa4")
const GOLD_LINE := Color("e3c06f")
## Toni delle relazioni (pillole, punti della storia): sempre con la parola scritta accanto.
const TONES := {"guerra": Color("8f2219"), "alleato": Color("2f6b2a"), "alleanza": Color("2f6b2a"), "tregua": Color("2f5f94"),
	"rotta": Color("7a5a12"), "neutrale": Color("c9b58c"), "proprio": Color("e3c06f")}
const LANDSCAPE_DIR := "res://assets/paesaggi/"
const LANDSCAPE_FALLBACK := "res://assets/ui/menu/sfondo.webp"
const STANDINGS_HEADER := "res://assets/eventi/fine/01.webp"
## Colori del grafico della corsa: uno per serie, il giocatore in inchiostro scuro e piu' spesso.
const SERIES_COLORS := [Color("2f5f94"), Color("8f2219"), Color("7a5a12"), Color("2f6b2a")]
const PLAYER_SERIES := Color("efe3c4")


# --- mattoni comuni ----------------------------------------------------------------------------------------------------

## Pannello senza margini con la cornice marrone sopra (l'immagine della testata arriva fino al bordo).
static func sheet_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	if UiTheme.modern:
		panel.add_theme_stylebox_override("panel", GalleriaBox.make(0, false))   # veste Galleria; rose e filo in add_rim
	else:
		var sb := StyleBoxFlat.new()
		sb.bg_color = UiTheme.PAPER
		sb.set_corner_radius_all(UiTheme.PANEL_RADIUS)
		sb.anti_aliasing = true
		panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	return panel


## Filo della cornice da aggiungere per ultimo al pannello (sopra il contenuto).
static func add_rim(panel: Control) -> void:
	var old := panel.get_node_or_null("Filo")
	if old != null:
		panel.remove_child(old)
		old.queue_free()
	var rim := Panel.new()
	rim.name = "Filo"
	rim.add_theme_stylebox_override("panel", GalleriaBox.rim())   # veste Galleria: filo d'oro e rose dei venti
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(rim)


## Testata dipinta: immagine che copre tutto, sfumatura scura da sinistra (e dal basso), poi i contenuti sopra.
static func header(size: Vector2, tex: Texture2D, focus_y: float = 0.5, right_fade: bool = false) -> Control:
	var h := Control.new()
	h.custom_minimum_size = size
	h.clip_contents = true
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	var back := ColorRect.new()
	back.color = Color("3a2a1a")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(back)
	if tex != null:
		var img := TextureRect.new()
		img.name = "Immagine"
		img.texture = tex
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# il punto di fuoco verticale: l'immagine si allunga oltre la testata e si sposta
		var ratio := float(tex.get_height()) / maxf(1.0, float(tex.get_width()))
		var full_h := maxf(size.y, size.x * ratio)
		img.position = Vector2(0, -(full_h - size.y) * clampf(focus_y, 0.0, 1.0))
		img.size = Vector2(size.x, full_h)
		img.material = rounded_top(-img.position, size)
		h.add_child(img)
	var stops := [[0.0, 0.92], [0.4, 0.6], [0.72, 0.05], [1.0, 0.0]]
	if right_fade:
		stops = [[0.0, 0.9], [0.45, 0.55], [1.0, 0.8]]
	h.add_child(_gradient_rect(stops, true))
	h.add_child(_gradient_rect([[0.0, 0.0], [0.55, 0.0], [1.0, 0.55]], false))
	back.material = rounded_top(Vector2.ZERO, size)
	for i in range(h.get_child_count() - 2, h.get_child_count()):
		(h.get_child(i) as CanvasItem).material = back.material
	return h


## Materiale degli angoli superiori stondati (vedi rounded_top.gdshader): `origin` e' l'angolo della testata nel nodo.
static func rounded_top(origin: Vector2, size: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/ui/rounded_top.gdshader") as Shader
	m.set_shader_parameter("origin", origin)
	m.set_shader_parameter("box", size)
	m.set_shader_parameter("radius", float(UiTheme.PANEL_RADIUS))
	return m


static func _gradient_rect(stops: Array, horizontal: bool) -> TextureRect:
	var g := Gradient.new()
	g.remove_point(1)
	g.set_offset(0, float(stops[0][0]))
	g.set_color(0, Color(DARK, float(stops[0][1])))
	for i in range(1, stops.size()):
		g.add_point(float(stops[i][0]), Color(DARK, float(stops[i][1])))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0) if horizontal else Vector2(0, 1)
	gt.width = 64 if horizontal else 4
	gt.height = 4 if horizontal else 64
	var r := TextureRect.new()
	r.texture = gt
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func label(text: String, size: int = 14, color: Color = UiTheme.INK, bold: bool = false) -> Label:
	return EconomyView.label(text, size, color, bold)


static func title_label(text: String, size: int, color: Color = UiTheme.INK) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Title"
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Sopratitolo maiuscolo spaziato (sulla testata in crema).
static func kicker(text: String, color: Color = Color("bfae88")) -> Label:
	var l := label(text.to_upper(), 13, color)
	return l


## Pillola piena colorata con la parola.
static func pill(text: String, color: Color, ink: Color = Color.WHITE, size: int = 13) -> PanelContainer:
	var p := EconomyView.pill(text, color)
	var l := p.get_child(0) as Label
	l.add_theme_color_override("font_color", ink)
	l.add_theme_font_size_override("font_size", size)
	return p


## Pillola velata per la testata scura (testo crema, filo crema).
static func glass_pill(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(CREAM, 0.15)
	sb.border_color = Color(CREAM, 0.4)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.anti_aliasing = true
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(label(text, 13, CREAM, true))
	return p


## Riquadro chiaro su carta (come quelli dell'Economia).
static func box(pad: int = 12) -> PanelContainer:
	var p := EconomyView.card(pad)
	(p.get_theme_stylebox("panel") as StyleBoxFlat).content_margin_left = 14
	(p.get_theme_stylebox("panel") as StyleBoxFlat).content_margin_right = 14
	return p


static func vbox(sep: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Titolo di riquadro con la nota a destra.
static func box_head(title: String, note: String = "") -> HBoxContainer:
	return EconomyView.card_head(title, label(note, 13, UiTheme.INK_FAINT) if note != "" else null)


## Riquadro numerico: etichetta, numero grande, nota colorata.
static func kpi(title: String, value: String, note: String, note_color: Color = UiTheme.INK_FAINT) -> PanelContainer:
	var p := box(10)
	var col := vbox(0)
	p.add_child(col)
	col.add_child(EconomyView.kicker(title))
	col.add_child(label(value, 28, UiTheme.INK, true))
	if note != "":
		var n := label(note, 13, note_color)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(n)
	return p


## Pulsante principale (oro pieno) o secondario (velato, filo d'ottone) della tavola.
static func button(text: String, action: Callable, primary: bool = true, height: float = 42.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, height)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if primary:
		UiTheme.style_primary(b)   # veste Galleria: il principale e' d'oro pieno (.pb)
	else:
		UiTheme.style_secondary(b)
	if UiTheme.crisp_text_bold() != null:
		b.add_theme_font_override("font", UiTheme.crisp_text_bold())
	b.add_theme_font_size_override("font_size", 15)
	if action.is_valid():
		b.pressed.connect(action)
	return b


## Chiusura chiara su fondo scuro (testata dipinta).
static func close_on_dark(action: Callable) -> Button:
	var b := UiTheme.close_x(action, true)
	b.custom_minimum_size = Vector2(36, 36)
	var cs := b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	cs.bg_color = Color(0.086, 0.059, 0.035, 0.55)
	cs.border_color = Color(CREAM, 0.5)
	b.add_theme_stylebox_override("normal", cs)
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(key, CREAM)
	return b


## Freccia su fondo scuro (provincia precedente o seguente).
static func arrow_on_dark(text: String, tip: String, action: Callable) -> Button:
	var b := close_on_dark(action)
	b.name = "Freccia"
	b.text = text
	b.tooltip_text = tip
	b.add_theme_font_size_override("font_size", 18)
	return b


## Collegamento in rosso scuro.
static func link(text: String, action: Callable) -> Button:
	return EconomyView.link(text, action)


## Pillola chiara con icona e testo (confinanti, voci della lealta').
static func chip(text: String, color: Color = UiTheme.INK, icon: Control = null, border: Color = Color(0.79, 0.64, 0.36, 0.4)) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.925, 0.745, 0.08)
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(15)
	sb.anti_aliasing = true
	sb.content_margin_left = 4 if icon != null else 10
	sb.content_margin_right = 10
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	var row := hbox(6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(row)
	if icon != null:
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
	row.add_child(label(text, 13, color))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


static func flow(sep: int = 6) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", sep)
	f.add_theme_constant_override("v_separation", sep)
	return f


## Barra orizzontale piena per una quota (0-1), colore unico, altezza data.
static func bar(share: float, color: Color, height: float = 14.0, track: Color = Color(0.79, 0.64, 0.36, 0.18)) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(40, height)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.draw.connect(func() -> void:
		var bg := StyleBoxFlat.new()
		bg.bg_color = track
		bg.set_corner_radius_all(int(height / 2.0))
		bg.anti_aliasing = true
		c.draw_style_box(bg, Rect2(Vector2.ZERO, c.size))
		var w := c.size.x * clampf(share, 0.0, 1.0)
		if w > 0.5:
			var fg := StyleBoxFlat.new()
			fg.bg_color = color
			fg.set_corner_radius_all(int(height / 2.0))
			fg.anti_aliasing = true
			c.draw_style_box(fg, Rect2(0, 0, maxf(w, height), c.size.y)))
	return c


## Barra a segmenti (fede, rapporto di forze): [[quota, colore], ...] da sinistra, estremi stondati.
static func split_bar(parts: Array, height: float = 16.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(40, height)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.draw.connect(func() -> void:
		var total := 0.0
		var shown: Array = []
		for part in parts:
			if float(part[0]) > 0.0:
				total += float(part[0])
				shown.append(part)
		if total <= 0.0:
			var empty := StyleBoxFlat.new()
			empty.bg_color = Color(0.79, 0.64, 0.36, 0.18)
			empty.set_corner_radius_all(4)
			c.draw_style_box(empty, Rect2(Vector2.ZERO, c.size))
			return
		var x := 0.0
		for i in shown.size():
			var w := c.size.x * float(shown[i][0]) / total
			var sb := StyleBoxFlat.new()
			sb.bg_color = shown[i][1]
			sb.anti_aliasing = true
			if i == 0:
				sb.corner_radius_top_left = 4
				sb.corner_radius_bottom_left = 4
			if i == shown.size() - 1:
				sb.corner_radius_top_right = 4
				sb.corner_radius_bottom_right = 4
			c.draw_style_box(sb, Rect2(x, 0, w + 0.5, c.size.y))
			x += w)
	return c


static func religion_ink(key: String) -> Color:
	var c := StateTint.religion_color(key)
	if c.get_luminance() > 0.8:
		return Color("c9a35c")   # il Culto Imperiale e' bianco sulla mappa: sulla carta diventa oro
	return c


# --- provincia: testata ------------------------------------------------------------------------------------------------

static func landscape(keys: PackedStringArray) -> Texture2D:
	for key in keys:
		for ext in ["webp", "png", "jpg"]:
			var path := "%s%s.%s" % [LANDSCAPE_DIR, key, ext]
			if ResourceLoader.exists(path):
				return load(path) as Texture2D
	return load(LANDSCAPE_FALLBACK) as Texture2D if ResourceLoader.exists(LANDSCAPE_FALLBACK) else null


## Testata della finestra della provincia (tavola: paesaggio, stemma, nome, storia del possesso, pillole; a destra il
## castello con le armate dentro; frecce e chiusura in alto a destra).
static func province_header(d: Dictionary, width: float, castle_icon: Texture2D, act: Dictionary) -> Control:
	var h := header(Vector2(width, 250), landscape(d.get("paesaggi", PackedStringArray())), 0.55)
	var left := vbox(6)
	left.position = Vector2(28, 30)
	left.size = Vector2(width - 360, 200)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(left)
	var top := hbox(14)
	left.add_child(top)
	var sh := UiTheme.shield(str(d["padrone"]), Vector2(46, 54))
	sh.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(sh)
	var names := vbox(0)
	top.add_child(names)
	names.add_child(kicker(str(d["sopratitolo"]), CREAM_FAINT))
	names.add_child(title_label(str(d["nome"]), 46, CREAM))
	left.add_child(label(str(d["storia"]), 16, CREAM_FAINT))
	var pills := hbox(8)
	pills.add_theme_constant_override("separation", 8)
	left.add_child(pills)
	if bool(d["mia"]) or bool(d["nota"]):
		var lo: Dictionary = d["lealta"]
		var tone: Color = EconomyView.LOYALTY_PILL.get(str(lo["stato"]), EconomyView.BAR_SEA)
		var lp := pill(str(lo["etichetta"]), tone, Color.WHITE, 14)
		lp.tooltip_text = "%s\n%s" % [Lang.t("Tendenza: %s") % str(lo["tendenza"]), str(lo["spiegazione"])]
		lp.mouse_filter = Control.MOUSE_FILTER_STOP
		pills.add_child(lp)
	if bool(d["porto"]):
		pills.add_child(glass_pill(Lang.t("Porto")))
	for site_name in d.get("luoghi", []):
		pills.add_child(glass_pill(Lang.t("Luogo leggendario: %s") % str(site_name)))
	if bool(d.get("contesa", false)):
		pills.add_child(pill(Lang.t("Contesa: non rende"), TONES["guerra"]))
	# castello a destra in basso
	var castle: Dictionary = d["castello"]
	var right := hbox(14)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.alignment = BoxContainer.ALIGNMENT_END
	right.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	right.offset_left = -560
	right.offset_right = -24
	right.offset_top = -160
	right.offset_bottom = -12
	# 08/12/2026 (Federico): l'icona del castello resta ferma sul bordo destro; con nomi lunghi il testo cresce a sinistra
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	h.add_child(right)
	var words := vbox(0)
	words.alignment = BoxContainer.ALIGNMENT_END
	words.size_flags_vertical = Control.SIZE_FILL
	right.add_child(words)
	var k := kicker(Lang.t("Castello"), CREAM_FAINT)
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	words.add_child(k)
	var cn := title_label(str(castle["nome"]), 24, CREAM)
	cn.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	words.add_child(cn)
	if bool(d["mia"]) or bool(d["nota"]):
		var armies := int(castle["armate"])
		var inside := Lang.t("nessuna armata dentro") if armies == 0 else (Lang.t("1 armata dentro") if armies == 1 else Lang.t("%d armate dentro") % armies)
		if armies > 0:
			inside += " · " + (Lang.t("1 unità") if int(castle["unita"]) == 1 else Lang.t("%d unità") % int(castle["unita"]))
		var il := label(inside, 13, CREAM_FAINT)
		il.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		words.add_child(il)
	if castle_icon != null:
		var ci := UiTheme.building_picture(castle_icon, Vector2(190, 150))
		ci.size_flags_vertical = Control.SIZE_SHRINK_END
		right.add_child(ci)
	# frecce e chiusura
	var tools := hbox(6)
	tools.alignment = BoxContainer.ALIGNMENT_END   # 08/12/2026: senza le frecce (regioni altrui) la X resta a destra
	tools.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tools.offset_left = -136
	tools.offset_right = -18
	tools.offset_top = 18
	tools.offset_bottom = 54
	h.add_child(tools)
	if act.has("precedente"):
		tools.add_child(arrow_on_dark("‹", Lang.t("Provincia precedente"), act["precedente"]))
		tools.add_child(arrow_on_dark("›", Lang.t("Provincia successiva"), act["successiva"]))
	tools.add_child(close_on_dark(act["chiudi"]))
	return h


# --- provincia: panoramica ---------------------------------------------------------------------------------------------

## Corpo della scheda Panoramica (tre colonne e la fila degli edifici), come la tavola.
static func province_overview(state: GameState, d: Dictionary, act: Dictionary, icon_of: Callable, with_strip: bool = true) -> Control:
	var root := vbox(0)
	var cols := hbox(14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 12)
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_child(cols)
	root.add_child(pad)
	var known := bool(d["mia"]) or bool(d["nota"])
	# colonna 1: rendita, commercio, lealta', da dove arriva
	var c1 := vbox(12)
	c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c1.size_flags_stretch_ratio = 1.0
	cols.add_child(c1)
	var tiles := GridContainer.new()
	tiles.columns = 2
	tiles.add_theme_constant_override("h_separation", 10)
	tiles.add_theme_constant_override("v_separation", 10)
	c1.add_child(tiles)
	if known:
		var note_color := UiTheme.INK_GOOD if bool(d.get("rendita_su", true)) else UiTheme.INK_BAD
		var rt := kpi(Lang.t("Rendita annua"), Lang.t("contesa") if bool(d["contesa"]) else CampaignUiText.thousands(int(d["rendita"])),
			str(d["rendita_nota"]) if str(d["rendita_nota"]) != "" else Lang.t("denari l'anno"), note_color if str(d["rendita_nota"]) != "" else UiTheme.INK_FAINT)
		rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tiles.add_child(rt)
		var ports := int(d["porti"])
		var ct := kpi(Lang.t("Commercio"), CampaignUiText.thousands(int(d["commercio"])),
			(Lang.t("1 porto raggiunto") if ports == 1 else Lang.t("%d porti raggiunti") % ports) if bool(d["porto"]) else Lang.t("senza porto: solo commercio locale"))
		ct.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tiles.add_child(ct)
		c1.add_child(loyalty_box(d["lealta"]))
		c1.add_child(income_box(d))
	else:
		var n := label(Lang.t("Provincia fuori vista: rendita, lealtà e governo si conoscono con una spia, una provincia confinante o una flotta vicina."), 15, UiTheme.INK_FAINT)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c1.add_child(n)
	# colonna 2: merci, giacimenti, fede, confinanti
	var c2 := vbox(12)
	c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(c2)
	c2.add_child(goods_box(d))
	if not (d.get("rotte_commerciali", []) as Array).is_empty():
		c2.add_child(routes_box(d, known))
	c2.add_child(faith_box(d))
	c2.add_child(borders_box(d, act))
	# colonna 3: governatore, lavori in corso, agenti
	var c3 := vbox(12)
	c3.custom_minimum_size = Vector2(400, 0)
	cols.add_child(c3)
	if known:
		c3.add_child(governor_box(state, int(d["governatore"]), bool(d["mia"]), act))
	if bool(d["mia"]):
		c3.add_child(jobs_box(state, d, icon_of))
	if known:
		c3.add_child(agents_box(state, d["agenti"], act))
	# fila degli edifici costruiti, senza fondo (la finestra la mette fuori dallo scorrimento)
	if with_strip:
		root.add_child(buildings_strip(state, d, act, icon_of))
	return root


static func loyalty_box(lo: Dictionary) -> PanelContainer:
	var p := box(12)
	var col := vbox(8)
	p.add_child(col)
	var head := hbox()
	head.add_child(EconomyView.kicker(Lang.t("Lealtà")))
	head.add_child(spacer())
	head.add_child(label("%d%%" % int(lo["percento"]), 22, UiTheme.INK, true))
	col.add_child(head)
	var threshold := float(lo["soglia"]) / 100.0
	var value := float(lo["percento"]) / 100.0
	var scale := Control.new()
	scale.custom_minimum_size = Vector2(100, 24)
	scale.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale.tooltip_text = str(lo["spiegazione"])
	scale.mouse_filter = Control.MOUSE_FILTER_PASS
	scale.draw.connect(func() -> void:
		var y := 5.0
		var hgt := 14.0
		var w := scale.size.x
		var calm := minf(1.0, threshold + 0.25)
		var parts := [[0.0, threshold, Color("8f2219")], [threshold, calm, Color("c79a3a")], [calm, 1.0, Color("2f6b2a")]]
		for part in parts:
			scale.draw_rect(Rect2(w * float(part[0]), y, w * (float(part[1]) - float(part[0])), hgt), part[2])
		var x := clampf(w * value, 2.0, w - 2.0)
		scale.draw_rect(Rect2(x - 4.0, 0, 8.0, 24.0), UiTheme.PAPER)
		scale.draw_rect(Rect2(x - 2.0, 0, 4.0, 24.0), Color("efe3c4")))
	col.add_child(scale)
	var under := hbox()
	under.add_child(label(Lang.t("rivolta sotto il %d%%") % int(lo["soglia"]), 13, UiTheme.INK_FAINT))
	var trend := label(Lang.t("tendenza: %s") % str(lo["tendenza"]), 13, UiTheme.INK_FAINT)
	trend.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	trend.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	trend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trend.tooltip_text = str(lo["tendenza"])
	trend.mouse_filter = Control.MOUSE_FILTER_PASS
	under.add_child(trend)
	col.add_child(under)
	var chips := flow(6)
	for term in lo["voci"]:
		var v := int(term[1])
		if v == 0:
			continue
		chips.add_child(chip("%s %s" % [str(term[0]), CampaignUiText.signed(v)], UiTheme.INK_GOOD if v > 0 else UiTheme.INK))
	if chips.get_child_count() > 0:
		col.add_child(chips)
	return p


static func income_box(d: Dictionary) -> PanelContainer:
	var p := box(12)
	var col := vbox(8)
	p.add_child(col)
	col.add_child(box_head(Lang.t("Da dove arriva"), Lang.t("%s denari") % CampaignUiText.thousands(int(d["rendita"]))))
	var top := 1
	for row in d["entrate"]:
		top = maxi(top, int(row[1]))
	for row in d["entrate"]:
		col.add_child(EconomyView.bar_line(str(row[0]), int(row[1]), float(int(row[1])) / float(top), EconomyView.BAR_IN, 96.0, null, 14.0))
	return p


static func goods_box(d: Dictionary) -> PanelContainer:
	var p := box(12)
	var col := vbox(10)
	p.add_child(col)
	var goods: PackedStringArray = d["merci"]
	var ores: PackedStringArray = d["giacimenti"]
	col.add_child(box_head(Lang.t("Merci"), ("%d · %s" % [goods.size(), Lang.t("il porto le vende") if bool(d["porto"]) else Lang.t("vendute nel mercato locale")]) if not goods.is_empty() else ""))
	if goods.is_empty():
		col.add_child(label(Lang.t("Nessuna merce"), 14, UiTheme.INK_FAINT))
	else:
		col.add_child(UiIcons.pill_flow("merci", goods))
	col.add_child(box_head(Lang.t("Giacimenti"), Lang.t("servono le miniere") if not ores.is_empty() else ""))
	if ores.is_empty():
		col.add_child(label(Lang.t("Nessun giacimento"), 14, UiTheme.INK_FAINT))
	else:
		col.add_child(UiIcons.pill_flow("risorse", ores))
	return p


## Rotte commerciali che attraversano la regione (13/12/2026, richiesta di Federico): quale rotta, che tappa, com'e' messa
## e quanto porta al commercio della provincia (o perche' non porta niente). Il transito si vede solo se la provincia e' nota.
static func routes_box(d: Dictionary, known: bool) -> PanelContainer:
	var p := box(12)
	var col := vbox(8)
	p.add_child(col)
	var lines: Array = d["rotte_commerciali"]
	col.add_child(box_head(Lang.t("Rotte commerciali"), Lang.t("1 rotta") if lines.size() == 1 else Lang.t("%d rotte") % lines.size()))
	var words := {"attiva": Lang.t("attiva"), "apogeo": Lang.t("apogeo"), "chiusa": Lang.t("chiusa"), "da aprire": Lang.t("da aprire")}
	for l in lines:
		var head := hbox(8)
		head.add_child(label(str(l["nome"]), 15, UiTheme.INK_TITLE, true))
		head.add_child(spacer())
		var risky := str(l["stato"]) == "a rischio"
		var word := Lang.t("a rischio (-%d%%)") % int(l["rischio"]) if risky else str(words.get(str(l["stato"]), str(l["stato"])))
		head.add_child(label(word, 13, UiTheme.INK_BAD if risky else (UiTheme.INK_GOOD if str(l["stato"]) in ["attiva", "apogeo"] else UiTheme.INK_FAINT)))
		col.add_child(head)
		var where := label(Lang.t("Tappa %d di %d · da %s a %s") % [int(l["tappa"]), int(l["tappe"]), str(l["da"]), str(l["a"])], 13, UiTheme.INK_FAINT)
		where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(where)
		if not known:
			continue
		var effect := ""
		var ink := UiTheme.INK
		if int(l["transito"]) > 0:
			effect = Lang.t("+%d denari l'anno al commercio della provincia") % int(l["transito"])
			ink = UiTheme.INK_GOOD
			if risky:
				effect += " " + Lang.t("(già ridotti del %d%% per i rischi lungo il tragitto)") % int(l["rischio"])
		elif str(l["nota"]) != "":
			effect = str(l["nota"])
			ink = UiTheme.INK_FAINT
		if effect != "":
			var e := label(effect, 14, ink)
			e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(e)
	return p


static func faith_box(d: Dictionary) -> PanelContainer:
	var p := box(12)
	var col := vbox(8)
	p.add_child(col)
	col.add_child(box_head(Lang.t("Fede"), str(d["fede_nota"])))
	var parts: Array = []
	var legend := flow(14)
	for f in d["fede"]:
		parts.append([float(f["quota"]), religion_ink(str(f["chiave"]))])
		var item := hbox(5)
		var sw := ColorRect.new()
		sw.color = religion_ink(str(f["chiave"]))
		sw.custom_minimum_size = Vector2(10, 10)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		item.add_child(sw)
		item.add_child(label("%s %d%%" % [str(f["nome"]), roundi(float(f["quota"]))], 13, UiTheme.INK_FAINT))
		legend.add_child(item)
	col.add_child(split_bar(parts, 16.0))
	col.add_child(legend)
	return p


static func borders_box(d: Dictionary, act: Dictionary) -> PanelContainer:
	var p := box(12)
	var col := vbox(8)
	p.add_child(col)
	col.add_child(box_head(Lang.t("Confinanti")))
	var f := flow(6)
	col.add_child(f)
	for b in d["confinanti"]:
		var region := str(b["regione"])
		var c: PanelContainer
		if bool(b["mare"]):
			c = chip(str(b["nome"]), UiTheme.INK_BLUE)
		else:
			c = chip(str(b["nome"]), UiTheme.INK_BAD if bool(b["nemico"]) else UiTheme.INK, UiTheme.shield(str(b["fazione"]), Vector2(18, 21)))
			c.tooltip_text = CampaignUiText.faction_name(str(b["fazione"])) + (Lang.t(" · in guerra con voi") if bool(b["nemico"]) else "")
		c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		if act.has("provincia"):
			c.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
					act["provincia"].call(region))
		f.add_child(c)
	return p


static func governor_box(state: GameState, char_id: int, own: bool, act: Dictionary) -> PanelContainer:
	var p := box(10)
	var row := hbox(12)
	p.add_child(row)
	var c := state.character(char_id) if char_id > 0 else null
	if c == null:
		var col0 := vbox(4)
		row.add_child(col0)
		col0.add_child(EconomyView.kicker(Lang.t("Governatore")))
		col0.add_child(label(Lang.t("Nessun governatore"), 18, UiTheme.INK, true))
		if own and act.has("scheda"):
			col0.add_child(link(Lang.t("Assegna il titolo nella scheda Governo"), func() -> void: act["scheda"].call(CampaignUiText.TAB_GOVERNMENT)))
		return p
	var tex := PortraitArt.portrait(state.campaign, c) if AssetLibrary.is_available() else null
	var pic := UiTheme.portrait(tex, Vector2(78, 110))
	row.add_child(pic)
	var col := vbox(4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(EconomyView.kicker(Lang.t("Governatore")))
	var name := title_label(c.full_name(), 22)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(name)
	col.add_child(label(Lang.t("Acume"), 13, UiTheme.INK_FAINT))
	col.add_child(pips(c.effective(Character.ATTR_ACUMEN, state.rules, state.campaign), state.rules.dynasty.max_attribute))
	if act.has("personaggio"):
		var cid := c.id
		col.add_child(link(Lang.t("Scheda del personaggio"), func() -> void: act["personaggio"].call(cid)))
	return p


## Tacche a rombo (come la scheda del personaggio della tavola).
static func pips(value: int, maximum: int) -> Control:
	var c := Control.new()
	var n := clampi(maximum, 1, 10)
	c.custom_minimum_size = Vector2(n * 13 + 2, 14)
	c.tooltip_text = "%d / %d" % [value, maximum]
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	var filled := roundi(float(value) * float(n) / float(maxi(1, maximum)))
	c.draw.connect(func() -> void:
		for i in n:
			var center := Vector2(7 + i * 13, 7)
			var pts := PackedVector2Array([center + Vector2(0, -6), center + Vector2(6, 0), center + Vector2(0, 6), center + Vector2(-6, 0)])
			c.draw_colored_polygon(pts, UiTheme.GOLD_DEEP if i < filled else Color(0.79, 0.64, 0.36, 0.25)))
	return c


static func jobs_box(state: GameState, d: Dictionary, icon_of: Callable) -> PanelContainer:
	var p := box(12)
	var col := vbox(8)
	p.add_child(col)
	col.add_child(box_head(Lang.t("In corso")))
	var shown := 0
	for j in d["lavori"]:
		if shown >= 3:
			break
		shown += 1
		var row := hbox(10)
		col.add_child(row)
		var building := str(j["tipo"]) == QueueItem.KIND_BUILDING
		var tex: Texture2D = icon_of.call(str(j["tipo"]), str(j["chiave"]), int(j["livello"]))
		var pic := UiTheme.picture(tex, Vector2(56, 41) if building else Vector2(32, 41))
		pic.custom_minimum_size = Vector2(56, 41)
		row.add_child(pic)
		var info := vbox(4)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var years := int(j["anni"])
		var when := Lang.t("in attesa di fondi") if bool(j["attesa"]) else (Lang.t("ancora 1 anno") if years == 1 else Lang.t("ancora %d anni") % years)
		if int(j["posizione"]) > 1:
			when = Lang.t("%d° in coda") % int(j["posizione"]) + " · " + when
		var line := hbox(4)
		line.add_child(label(str(j["nome"]), 14, UiTheme.INK, true))
		var wl := label("· " + when, 14, UiTheme.INK)
		wl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(wl)
		info.add_child(line)
		info.add_child(bar(float(j["avanzamento"]), UiTheme.GOLD_DEEP if building else EconomyView.BAR_SEA, 8.0))
	if shown == 0:
		col.add_child(label(Lang.t("Niente in costruzione né in addestramento."), 14, UiTheme.INK_FAINT))
	elif (d["lavori"] as Array).size() > shown:
		col.add_child(label(Lang.t("e altre %d voci in coda") % ((d["lavori"] as Array).size() - shown), 13, UiTheme.INK_FAINT))
	return p


static func agents_box(state: GameState, ids: Array, act: Dictionary) -> PanelContainer:
	var p := box(12)
	var col := vbox(8)
	p.add_child(col)
	col.add_child(box_head(Lang.t("Agenti qui"), str(ids.size())))
	if ids.is_empty():
		col.add_child(label(Lang.t("Nessun agente nella provincia."), 14, UiTheme.INK_FAINT))
		return p
	var shown := 0
	for id in ids:
		if shown >= 2:
			col.add_child(label(Lang.t("e altri %d") % (ids.size() - shown), 13, UiTheme.INK_FAINT))
			break
		var a := state.agent(int(id))
		if a == null:
			continue
		shown += 1
		var row := hbox(10)
		col.add_child(row)
		row.add_child(UiTheme.portrait(PortraitArt.agent_image(state, a), Vector2(40, 56)))   # anche le principesse
		var info := vbox(0)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var who := hbox(4)
		who.add_child(label(CampaignUiAgents.type_label(a.type_name), 14, UiTheme.INK, true))
		who.add_child(label(a.name, 14))
		info.add_child(who)
		var doing := CampaignUiAgents.mission_line(state, a)
		if doing == "" and a.destination != "":
			doing = Lang.t("in viaggio verso %s") % CampaignUiText.region_name(state, a.destination)
		if doing == "":
			doing = Lang.t("in attesa")
		var dl := label(doing, 13, UiTheme.INK_FAINT)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(dl)
		if act.has("agente"):
			var aid := a.id
			row.mouse_filter = Control.MOUSE_FILTER_STOP
			row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			row.tooltip_text = Lang.t("Clic: la scheda dell'agente")
			row.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
					act["agente"].call(aid))
	return p


## Fila degli edifici costruiti: icone senza fondo con il nome sotto (richiesta di Federico del 29/11/2026).
static func buildings_strip(state: GameState, d: Dictionary, act: Dictionary, icon_of: Callable) -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	var line := ColorRect.new()
	line.color = Color(0.79, 0.64, 0.36, 0.35)
	line.custom_minimum_size = Vector2(0, 1)
	wrap.add_child(line)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 14)
	wrap.add_child(pad)
	var col := vbox(8)
	pad.add_child(col)
	var built: Array = d["edifici"]
	var head := hbox()
	head.add_child(box_head(Lang.t("Edifici costruiti")))
	head.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not built.is_empty() and act.has("scheda"):
		head.add_child(link(Lang.t("Tutti gli %d →") % built.size() if built.size() != 1 else Lang.t("Vai agli edifici →"), func() -> void: act["scheda"].call(CampaignUiText.TAB_BUILDINGS)))
	col.add_child(head)
	if not bool(d["edifici_noti"]):
		col.add_child(label(Lang.t("Edifici sconosciuti: manda una spia nella provincia per vederli."), 14, UiTheme.INK_FAINT))
		return wrap
	if built.is_empty():
		col.add_child(label(Lang.t("Nessun edificio."), 14, UiTheme.INK_FAINT))
		return wrap
	var row := hbox(12)
	row.clip_contents = true
	col.add_child(row)
	var max_items := 13
	for i in mini(built.size(), max_items):
		var fam := str(built[i][0])
		var lvl := int(built[i][1])
		var item := vbox(3)
		item.custom_minimum_size = Vector2(96, 0)
		item.mouse_filter = Control.MOUSE_FILTER_STOP
		item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var name := CampaignUiText.building_label(fam, lvl)
		item.tooltip_text = name
		var tex: Texture2D = icon_of.call(QueueItem.KIND_BUILDING, fam, lvl)
		item.add_child(UiTheme.building_picture(tex, Vector2(96, 88)))
		var nl := label(name, 12, Color("efe3c4"))
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.custom_minimum_size = Vector2(96, 0)
		nl.max_lines_visible = 2
		item.add_child(nl)
		if act.has("edificio"):
			item.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
					act["edificio"].call(fam, lvl))
		row.add_child(item)
	return wrap


# --- diplomazia --------------------------------------------------------------------------------------------------------

## Riga dell'elenco: stemma, nome, capo e province, pillola della relazione e stemmi dei suoi nemici.
static func diplomacy_row(row: Dictionary, selected: bool, on_pick: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 58)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state_name in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(10)
		sb.anti_aliasing = true
		if selected:
			sb.bg_color = Color("2a1f15")
			sb.border_color = UiTheme.GOLD_DEEP
			sb.set_border_width_all(1)
			sb.border_width_left = 4
		else:
			sb.bg_color = Color(1.0, 0.98, 0.92, 0.0 if state_name == "normal" else 0.7)
			sb.border_color = Color(0.79, 0.64, 0.36, 0.0 if state_name == "normal" else 0.35)
			sb.set_border_width_all(1)
		b.add_theme_stylebox_override(state_name, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var row_box := hbox(12)
	row_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row_box.offset_left = 12
	row_box.offset_right = -12
	row_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row_box)
	var sh := UiTheme.shield(str(row["fazione"]), Vector2(34, 40))
	sh.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row_box.add_child(sh)
	var names := vbox(0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_box.add_child(names)
	var n := label(str(row["nome"]), 16, UiTheme.INK, true)
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(n)
	var sub := ("%s · " % str(row["capo"]) if str(row["capo"]) != "" else "") + (Lang.t("1 provincia") if int(row["province"]) == 1 else Lang.t("%d province") % int(row["province"]))
	var sl := label(sub, 13, UiTheme.INK_FAINT)
	sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(sl)
	var right := vbox(4)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_box.add_child(right)
	var tone := tone_of(str(row["relazione"]))
	var pl := pill(str(row["testo"]), TONES[tone], Color("2a1c10") if tone == "neutrale" else Color.WHITE)
	pl.size_flags_horizontal = Control.SIZE_SHRINK_END
	right.add_child(pl)
	var wars := hbox(0)
	wars.alignment = BoxContainer.ALIGNMENT_END
	wars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var enemies: Array = row["guerre"]
	for i in mini(enemies.size(), 6):
		var es := UiTheme.shield(str(enemies[i]), Vector2(16, 19))
		wars.add_child(es)
	if not enemies.is_empty():
		right.add_child(wars)
		b.tooltip_text = Lang.t("In guerra con: %s") % CampaignUiText.faction_names(PackedStringArray(enemies))
	b.pressed.connect(on_pick)
	return b


static func tone_of(rel: String) -> String:
	match rel:
		GameState.REL_WAR:
			return "guerra"
		GameState.REL_ALLIANCE:
			return "alleato"
		GameState.REL_TRUCE:
			return "tregua"
	return "neutrale"


## Separatore di gruppo dell'elenco: «IN GUERRA CON VOI ———».
static func group_header(text: String) -> HBoxContainer:
	var h := hbox(8)
	var l := EconomyView.kicker(text)
	h.add_child(l)
	var line := ColorRect.new()
	line.color = Color(0.79, 0.64, 0.36, 0.3)
	line.custom_minimum_size = Vector2(0, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(line)
	return h


## Scheda della fazione scelta: testata con l'immagine della relazione e il ritratto del capo, poi i riquadri.
static func faction_detail(state: GameState, d: Dictionary, width: float, act: Dictionary) -> Control:
	var root := vbox(0)
	var themes := {GameState.REL_WAR: "guerra", GameState.REL_ALLIANCE: "alleanza", GameState.REL_TRUCE: "tregua"}
	var theme: String = str(themes.get(str(d["relazione"]), "tregua"))
	var h := header(Vector2(width, 250), EventArt.theme_texture(str(theme), str(d["fazione"])), 0.4)
	root.add_child(h)
	var leader := state.character(int(d["capo"])) if int(d["capo"]) > 0 else null
	var x0 := 24.0
	if leader != null:
		var tex := PortraitArt.portrait(state.campaign, leader) if AssetLibrary.is_available() else null
		var pic := UiTheme.portrait(tex, Vector2(150, 208))
		pic.position = Vector2(24, 24)
		pic.size = Vector2(150, 208)
		if act.has("personaggio"):
			var cid := leader.id
			pic.mouse_filter = Control.MOUSE_FILTER_STOP
			pic.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			pic.tooltip_text = Lang.t("Clic: la scheda del sovrano")
			pic.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
					act["personaggio"].call(cid))
		h.add_child(pic)
		x0 = 196.0
	var info := vbox(6)
	info.position = Vector2(x0, 34)
	info.size = Vector2(width - x0 - 24, 200)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(info)
	var top := hbox(12)
	info.add_child(top)
	var sh := UiTheme.shield(str(d["fazione"]), Vector2(44, 52))
	sh.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(sh)
	var names := vbox(0)
	top.add_child(names)
	var t := title_label(str(d["nome"]), 36, CREAM)
	names.add_child(t)
	names.add_child(label(str(d["riga_capo"]), 15, CREAM_FAINT))
	var pills := hbox(8)
	info.add_child(pills)
	var tone := tone_of(str(d["relazione"]))
	pills.add_child(pill(str(d["testo_relazione"]), TONES[tone], Color("2a1c10") if tone == "neutrale" else Color.WHITE, 14))
	pills.add_child(glass_pill(str(d["religione"])))
	pills.add_child(glass_pill(Lang.t("Scomunicati") if bool(d["scomunicata"]) else Lang.t("Non scomunicati")))
	var note := label(str(d["nota"]), 14, Color("cdbb94"))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(minf(560.0, width - x0 - 40), 0)
	info.add_child(note)
	# corpo
	var pad := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		pad.add_theme_constant_override(side, 20)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 16)
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(pad)
	var cols := hbox(14)
	pad.add_child(cols)
	var left := vbox(14)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.15
	cols.add_child(left)
	var kpis := GridContainer.new()
	kpis.columns = 3
	kpis.add_theme_constant_override("h_separation", 10)
	left.add_child(kpis)
	var k1 := kpi(Lang.t("Province"), str(int(d["province"])), Lang.t("voi %d") % int(d["mie_province"]))
	var k2 := kpi(Lang.t("Armate viste"), str(int(d["armate_viste"])),
		(Lang.t("≈ %s uomini ai confini") % CampaignUiText.thousands(int(d["uomini_visti"]))) if int(d["armate_viste"]) > 0 else Lang.t("nessuna in vista"))
	var allies: PackedStringArray = d["alleati"]
	var k3 := kpi(Lang.t("Alleati"), str(allies.size()), CampaignUiText.faction_names(allies) if not allies.is_empty() else Lang.t("nessuno"))
	for k in [k1, k2, k3]:
		(k as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kpis.add_child(k)
	left.add_child(forces_box(d))
	left.add_child(wars_box(d))
	var buttons := hbox(10)
	buttons.size_flags_vertical = Control.SIZE_SHRINK_END
	left.add_child(buttons)
	var kind := str(d["comando"])
	if kind != "" and act.has("proponi"):
		buttons.add_child(button(Lang.t("Proponi tregua…") if kind == AgentMissions.TRUCE else Lang.t("Proponi alleanza…"), func() -> void: act["proponi"].call(str(d["fazione"]), kind)))
	if act.has("mappa"):
		buttons.add_child(button(Lang.t("Mostra sulla mappa"), func() -> void: act["mappa"].call(str(d["fazione"])), false))
	if act.has("regnanti"):
		buttons.add_child(button(Lang.t("Sala dei regnanti"), act["regnanti"], false))
	var right := story_box(state, d, act)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	return root


static func forces_box(d: Dictionary) -> PanelContainer:
	var p := box(14)
	var col := vbox(10)
	p.add_child(col)
	col.add_child(box_head(Lang.t("Rapporto di forze"), Lang.t("province e uomini noti")))
	var them := CampaignUiText.faction_name(str(d["fazione"]))
	for pair in [[int(d["mie_province"]), int(d["province"]), Lang.t("prov.")], [int(d["miei_uomini"]), int(d["uomini_visti"]), Lang.t("uom.")]]:
		var row := hbox(10)
		var a := label(Lang.t("Voi"), 14, UiTheme.INK, true)
		a.custom_minimum_size = Vector2(70, 0)
		row.add_child(a)
		row.add_child(split_bar([[float(pair[0]), Color("c9a35c")], [float(pair[1]), Color("8f2219")]], 16.0))   # voi in oro, loro in rosso
		var b := label(them, 14, UiTheme.INK, true)
		b.custom_minimum_size = Vector2(110, 0)
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(b)
		col.add_child(row)
		var nums := hbox(10)
		var na := label("%s %s" % [CampaignUiText.thousands(int(pair[0])), str(pair[2])], 13, UiTheme.INK_FAINT)
		nums.add_child(na)
		nums.add_child(spacer())
		nums.add_child(label("%s %s" % [CampaignUiText.thousands(int(pair[1])), str(pair[2])], 13, UiTheme.INK_FAINT))
		col.add_child(nums)
	return p


static func wars_box(d: Dictionary) -> PanelContainer:
	var p := box(14)
	var col := vbox(10)
	p.add_child(col)
	col.add_child(box_head(Lang.t("Le sue guerre e le sue alleanze")))
	var f := flow(6)
	col.add_child(f)
	for e in d["guerre"]:
		var c := chip(CampaignUiText.faction_name(str(e)), UiTheme.INK_BAD, UiTheme.shield(str(e), Vector2(18, 21)), Color("8f2219"))
		f.add_child(c)
	for a in d["alleati"]:
		f.add_child(chip(CampaignUiText.faction_name(str(a)) + Lang.t(" · alleati"), UiTheme.INK_GOOD, UiTheme.shield(str(a), Vector2(18, 21)), Color("2f6b2a")))
	if f.get_child_count() == 0:
		col.add_child(label(Lang.t("Nessuna guerra e nessuna alleanza."), 14, UiTheme.INK_FAINT))
	return p


static func story_box(state: GameState, d: Dictionary, act: Dictionary) -> PanelContainer:
	var p := box(14)
	var col := vbox(12)
	p.add_child(col)
	col.add_child(box_head(Lang.t("Storia dei rapporti"), Lang.t("dalla più recente")))
	var story: Array = d["storia"]
	if story.is_empty():
		col.add_child(label(Lang.t("Nessun cambiamento registrato: neutrali dall'inizio della campagna."), 14, UiTheme.INK_FAINT))
	for e in story:
		var row := hbox(8)
		var y := label(str(int(e["anno"])), 14, UiTheme.INK, true)
		y.custom_minimum_size = Vector2(48, 0)
		row.add_child(y)
		var dot := Control.new()
		dot.custom_minimum_size = Vector2(16, 16)
		var dot_color: Color = TONES.get(str(e["tono"]), TONES["neutrale"])
		dot.draw.connect(func() -> void: dot.draw_circle(Vector2(6, 9), 6.0, dot_color, true, -1.0, true))
		row.add_child(dot)
		var text := RichTextLabel.new()
		text.bbcode_enabled = true
		text.fit_content = true
		text.scroll_active = false
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_color_override("default_color", UiTheme.INK)
		text.add_theme_font_size_override("normal_font_size", 14)
		text.add_theme_font_size_override("bold_font_size", 14)
		if UiTheme.bold_font() != null:
			text.add_theme_font_override("bold_font", UiTheme.bold_font())
		text.text = "[b]%s[/b]%s" % [str(e["titolo"]), (" · " + str(e["testo"])) if str(e["testo"]) != "" else ""]
		row.add_child(text)
		col.add_child(row)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(gap)
	col.add_child(pope_row(state, act))
	return p


## Riga del Papa in fondo alla storia: ritratto, nome, Stato Pontificio, province e crociate.
static func pope_row(state: GameState, act: Dictionary) -> PanelContainer:
	var info := CampaignUiDetails.papacy_info(state)
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.925, 0.745, 0.045)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	var row := hbox(12)
	p.add_child(row)
	var pope := state.character(int(info["papa"])) if int(info["papa"]) > 0 else null
	if pope != null:
		var tex := PortraitArt.portrait(state.campaign, pope) if AssetLibrary.is_available() else null
		var pic := UiTheme.portrait(tex, Vector2(46, 64))
		if act.has("personaggio"):
			var pid := pope.id
			pic.mouse_filter = Control.MOUSE_FILTER_STOP
			pic.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			pic.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
					act["personaggio"].call(pid))
		row.add_child(pic)
	var col := vbox(0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(label(str(info["titolo"]), 15, UiTheme.INK, true))
	var t := label(str(info["testo"]), 13, UiTheme.INK_FAINT)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(t)
	return p


## Scheda «Papato» della diplomazia: il Papa, lo stato del Papato, le fazioni scomunicate e le crociate in corso.
static func papacy_page(state: GameState, player_id: String, act: Dictionary) -> Control:
	var info := CampaignUiDetails.papacy_info(state)
	var col := vbox(14)
	var pad := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		pad.add_theme_constant_override(side, 20)
	pad.add_child(col)
	col.add_child(pope_row(state, act))
	var st := box(14)
	var sc := vbox(8)
	st.add_child(sc)
	sc.add_child(box_head(Lang.t("Stato del Papato")))
	sc.add_child(label(str(info["riga"]), 15))
	col.add_child(st)
	var ex := box(14)
	var ec := vbox(8)
	ex.add_child(ec)
	ec.add_child(box_head(Lang.t("Fazioni scomunicate"), str((info["scomunicate"] as PackedStringArray).size())))
	if (info["scomunicate"] as PackedStringArray).is_empty():
		ec.add_child(label(Lang.t("Nessuna fazione è scomunicata."), 14, UiTheme.INK_FAINT))
	else:
		ec.add_child(label(", ".join(info["scomunicate"]), 15))
	col.add_child(ex)
	var cr := box(14)
	var cc := vbox(8)
	cr.add_child(cc)
	cc.add_child(box_head(Lang.t("Crociate e jihad in corso")))
	var any := false
	for a in state.armies:
		if a.is_crusade():
			any = true
			cc.add_child(label(CampaignUiPapacy.army_text(state, a).get_slice("\n", 0), 14))
	if not any:
		cc.add_child(label(Lang.t("Nessuna crociata in corso."), 14, UiTheme.INK_FAINT))
	col.add_child(cr)
	var warn := CampaignUiPapacy.warning_info(state, player_id)
	if not warn.is_empty() and str(warn.get("testo", "")) != "":
		var wb := box(14)
		var wl := label(str(warn["testo"]), 14, UiTheme.INK_BAD)
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wb.add_child(wl)
		col.add_child(wb)
	return pad


# --- corsa al dominio --------------------------------------------------------------------------------------------------

## Anello del proprio dominio: province su necessarie.
static func ring(owned: int, needed: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(140, 140)
	c.tooltip_text = Lang.t("%d province su %d necessarie") % [owned, needed]
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	var share := clampf(float(owned) / float(maxi(1, needed)), 0.0, 1.0)
	c.draw.connect(func() -> void:
		var center := Vector2(70, 70)
		c.draw_arc(center, 54.0, 0.0, TAU, 96, Color(CREAM, 0.2), 12.0, true)
		if share > 0.0:
			c.draw_arc(center, 54.0, -PI / 2.0, -PI / 2.0 + TAU * share, maxi(8, roundi(96 * share)), GOLD_LINE, 12.0, true)
		var font := UiTheme.bold_font() if UiTheme.bold_font() != null else c.get_theme_default_font()
		c.draw_string(font, Vector2(0, 80), str(owned), HORIZONTAL_ALIGNMENT_CENTER, 140, 30, CREAM)
		c.draw_string(c.get_theme_default_font(), Vector2(0, 100), Lang.t("su %d") % needed, HORIZONTAL_ALIGNMENT_CENTER, 140, 13, CREAM_FAINT))
	return c


## Testata della corsa al dominio (dipinto della fine partita, regola di vittoria, anello del proprio dominio).
static func standings_header(info: Dictionary, width: float, on_close: Callable) -> Control:
	var tex := load(STANDINGS_HEADER) as Texture2D if ResourceLoader.exists(STANDINGS_HEADER) else EventArt.theme_texture("fine")
	var h := header(Vector2(width, 230), tex, 0.35, true)
	var left := vbox(6)
	left.position = Vector2(28, 30)
	left.size = Vector2(660, 190)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(left)
	left.add_child(kicker(Lang.t("A.D. %d · tasto G") % int(info.get("anno", 0)), CREAM_FAINT))
	left.add_child(title_label(Lang.t("Corsa al dominio"), 44, CREAM))
	var rule := RichTextLabel.new()
	rule.bbcode_enabled = true
	rule.fit_content = true
	rule.scroll_active = false
	rule.custom_minimum_size = Vector2(640, 0)
	rule.add_theme_color_override("default_color", CREAM_FAINT)
	rule.add_theme_font_size_override("normal_font_size", 16)
	rule.add_theme_font_size_override("bold_font_size", 16)
	if UiTheme.bold_font() != null:
		rule.add_theme_font_override("bold_font", UiTheme.bold_font())
	rule.text = Lang.t("Vince chi tiene [b][color=#f0dca8]%d province su %d[/color][/b] (%s). Altrimenti, nel %d conta la classifica per province.") % [
		int(info["necessarie"]), int(info["totale"]), CampaignUiVictory.percent_text(float(info["soglia"])), int(info.get("anno_finale", 1700))]
	left.add_child(rule)
	var pills := hbox(8)
	left.add_child(pills)
	pills.add_child(glass_pill(Lang.t("%d anni alla fine") % int(info["anni_alla_fine"])))
	var dead := int(info["distrutte"])
	pills.add_child(glass_pill(Lang.t("%d fazioni in gioco") % int(info["vive"]) + " · " + (Lang.t("1 distrutta") if dead == 1 else Lang.t("%d distrutte") % dead)))
	# riquadro del proprio dominio
	var mine := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(DARK, 0.55)
	sb.border_color = Color(CREAM, 0.35)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	mine.add_theme_stylebox_override("panel", sb)
	mine.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	mine.offset_left = -520
	mine.offset_right = -76
	mine.offset_top = 28
	mine.offset_bottom = 200
	h.add_child(mine)
	var row := hbox(18)
	mine.add_child(row)
	row.add_child(ring(int(info["mie"]), int(info["necessarie"])))
	var col := vbox(4)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	col.add_child(kicker(Lang.t("Il vostro dominio"), CREAM_FAINT))
	col.add_child(label(CampaignUiVictory.percent_text(float(info["quota"])), 34, CREAM, true))
	var place := Lang.t("%d° posto") % int(info["posizione"]) if int(info["posizione"]) > 0 else Lang.t("fuori classifica")
	col.add_child(label(("%s · %s" % [place, Lang.t("soglia raggiunta")]) if bool(info["raggiunto"]) else ("%s · %s" % [place, Lang.t("vi mancano %d province") % int(info["mancano"])]), 14, CREAM_FAINT))
	var delta := int(info["dieci_anni"])
	if delta != 0:
		col.add_child(label(Lang.t("%s province negli ultimi 10 anni") % CampaignUiText.signed(delta), 14, Color("a9d48a") if delta > 0 else Color("e8a08f")))
	var close := close_on_dark(on_close)
	close.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close.offset_left = -54
	close.offset_right = -18
	close.offset_top = 18
	close.offset_bottom = 54
	h.add_child(close)
	return h


## Medaglia della posizione: oro, argento, bronzo per i primi tre.
static func medal(rank: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(34, 28)
	var colors := {1: Color("e3c06f"), 2: Color("cfcfc8"), 3: Color("c8925a")}
	c.draw.connect(func() -> void:
		var font := UiTheme.bold_font() if UiTheme.bold_font() != null else c.get_theme_default_font()
		if colors.has(rank):
			c.draw_circle(Vector2(14, 14), 14.0, colors[rank], true, -1.0, true)
			c.draw_string(font, Vector2(0, 19), str(rank), HORIZONTAL_ALIGNMENT_CENTER, 28, 14, Color("2a1c10"))   # numero scuro sulla medaglia d'oro, d'argento o di bronzo
		else:
			c.draw_string(font, Vector2(0, 19), str(rank), HORIZONTAL_ALIGNMENT_CENTER, 28, 14, Color("bfae88")))
	return c


## Barra della quota del mondo con la soglia del dominio tratteggiata.
static func share_track(share: float, threshold: float, mine: bool) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(120, 26)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.tooltip_text = Lang.t("%s del mondo · il dominio è al %s") % [CampaignUiVictory.percent_text(share), CampaignUiVictory.percent_text(threshold)]
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.draw.connect(func() -> void:
		var y := 6.0
		var hgt := 14.0
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.79, 0.64, 0.36, 0.15)
		bg.set_corner_radius_all(7)
		bg.anti_aliasing = true
		c.draw_style_box(bg, Rect2(0, y, c.size.x, hgt))
		var w := c.size.x * clampf(share, 0.0, 1.0)
		if w > 0.0:
			var fg := StyleBoxFlat.new()
			fg.bg_color = Color("3a2a1a") if mine else UiTheme.GOLD_DEEP
			fg.set_corner_radius_all(7)
			fg.anti_aliasing = true
			c.draw_style_box(fg, Rect2(0, y, maxf(w, hgt), hgt))
		var tx := c.size.x * threshold
		var yy := 0.0
		while yy < c.size.y:
			c.draw_line(Vector2(tx, yy), Vector2(tx, minf(c.size.y, yy + 3.0)), Color("8f2219"), 2.0)
			yy += 6.0)
	return c


## Riga della classifica: medaglia, ritratto tondo, stemma e nomi, quota, province, reddito, variazione a 10 anni.
static func standings_row(state: GameState, row: Dictionary, threshold: float, header_row: bool = false) -> Control:
	var wrap := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	var mine := bool(row.get("giocatore", false))
	sb.bg_color = Color(1.0, 0.925, 0.745, 0.08) if mine else Color(0, 0, 0, 0)
	sb.border_color = UiTheme.GOLD_DEEP
	sb.set_border_width_all(1 if mine else 0)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 0 if header_row else 6
	sb.content_margin_bottom = 0 if header_row else 6
	wrap.add_theme_stylebox_override("panel", sb)
	var r := hbox(12)
	wrap.add_child(r)
	if header_row:
		var cells := [["#", 34], ["", 46], [Lang.t("Fazione"), 200], [Lang.t("Quota del mondo"), -1], [Lang.t("Prov."), 60], [Lang.t("Reddito"), 84], [Lang.t("10 anni"), 64]]
		for cell in cells:
			var l := EconomyView.kicker(str(cell[0]))
			if int(cell[1]) < 0:
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				l.text = ("%s   ┊ %s" % [str(cell[0]).to_upper(), (Lang.t("dominio %s") % CampaignUiVictory.percent_text(threshold)).to_upper()])
			else:
				l.custom_minimum_size = Vector2(int(cell[1]), 0)
				if int(cell[1]) in [60, 84, 64]:
					l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			r.add_child(l)
		return wrap
	var m := medal(int(row["posizione"]))
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(m)
	var leader := state.character(int(row.get("capo", 0))) if int(row.get("capo", 0)) > 0 else null
	var round_pic := Panel.new()
	round_pic.custom_minimum_size = Vector2(46, 46)
	var rs := StyleBoxFlat.new()
	rs.bg_color = Color("1d140c")
	rs.set_corner_radius_all(23)
	rs.anti_aliasing = true
	round_pic.add_theme_stylebox_override("panel", rs)
	round_pic.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	round_pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if leader != null and AssetLibrary.is_available():
		var tr := TextureRect.new()
		tr.texture = PortraitArt.portrait(state.campaign, leader)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.position = Vector2(0, 0)
		tr.size = Vector2(46, 68)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		round_pic.add_child(tr)
	var ring_line := Panel.new()
	var ls := StyleBoxFlat.new()
	ls.draw_center = false
	ls.border_color = Color("a9843f")
	ls.set_border_width_all(1)
	ls.set_corner_radius_all(23)
	ls.anti_aliasing = true
	ring_line.add_theme_stylebox_override("panel", ls)
	ring_line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	round_pic.add_child(ring_line)
	r.add_child(round_pic)
	var who := hbox(8)
	who.custom_minimum_size = Vector2(200, 0)
	r.add_child(who)
	var sh := UiTheme.shield(str(row["fazione"]), Vector2(24, 28))
	sh.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_child(sh)
	var names := vbox(0)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(names)
	var n := label(str(row["nome"]) + (Lang.t(" (voi)") if mine else ""), 15, UiTheme.INK, true)
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(n)
	var nl := label(str(row.get("nome_capo", "")), 13, UiTheme.INK_FAINT)
	nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(nl)
	r.add_child(share_track(float(row["quota"]), threshold, mine))
	var pv := label(str(int(row["province"])), 15, UiTheme.INK, true)
	pv.custom_minimum_size = Vector2(60, 0)
	pv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(pv)
	var inc := label(CampaignUiText.thousands(int(row["reddito"])), 15)
	inc.custom_minimum_size = Vector2(84, 0)
	inc.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	inc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(inc)
	var dv := int(row.get("dieci_anni", 0))
	var dl := label(CampaignUiText.signed(dv) if dv != 0 else "0", 15, UiTheme.INK_GOOD if dv > 0 else (UiTheme.INK_BAD if dv < 0 else Color("bfae88")), true)
	dl.custom_minimum_size = Vector2(64, 0)
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(dl)
	return wrap


## Grafico a linee delle province delle prime fazioni negli anni registrati (una scala, legenda sotto).
static func race_chart(state: GameState, chart: Dictionary) -> Control:
	var col := vbox(6)
	var years: Array = chart["anni"]
	var series: Array = chart["serie"]
	if years.size() < 2:
		var n := label(Lang.t("Il grafico si riempie anno dopo anno: servono almeno due fine anno."), 14, UiTheme.INK_FAINT)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(n)
		return col
	var top := 1
	for s in series:
		for v in s["valori"]:
			top = maxi(top, int(v))
	var step := maxi(1, int(EconomyView.nice_step(float(top) / 3.0)))
	var hi := int(ceilf(float(top) / float(step))) * step
	var c := Control.new()
	c.custom_minimum_size = Vector2(300, 220)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var colors: Array = []
	var k := 0
	for s in series:
		if bool(s["giocatore"]):
			colors.append(PLAYER_SERIES)
		else:
			colors.append(SERIES_COLORS[k % SERIES_COLORS.size()])
			k += 1
	c.draw.connect(func() -> void:
		var font := c.get_theme_default_font()
		var plot := Rect2(36, 10, c.size.x - 52, c.size.y - 36)
		var v := 0
		while v <= hi:
			var y := plot.position.y + plot.size.y * (1.0 - float(v) / float(hi))
			c.draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(0.79, 0.64, 0.36, 0.22), 1.0, true)
			c.draw_string(font, Vector2(0, y + 4), str(v), HORIZONTAL_ALIGNMENT_RIGHT, plot.position.x - 6, 11, Color("bfae88"))
			v += step
		var nyears := years.size()
		var marks := [0, (nyears - 1) / 3, 2 * (nyears - 1) / 3, nyears - 1]
		var done := {}
		for i in marks:
			if done.has(i):
				continue
			done[i] = true
			var x := plot.position.x + plot.size.x * float(i) / float(maxi(1, nyears - 1))
			c.draw_string(font, Vector2(x - 30, plot.end.y + 20), str(int(years[i])), HORIZONTAL_ALIGNMENT_CENTER, 60, 11, Color("bfae88"))
		for si in series.size():
			var vals: Array = series[si]["valori"]
			var pts := PackedVector2Array()
			for i in vals.size():
				var x := plot.position.x + plot.size.x * float(i) / float(maxi(1, nyears - 1))
				var y := plot.position.y + plot.size.y * (1.0 - float(int(vals[i])) / float(hi))
				pts.append(Vector2(x, y))
			if pts.size() >= 2:
				c.draw_polyline(pts, colors[si], 3.0 if bool(series[si]["giocatore"]) else 2.0, true)
			if not pts.is_empty():
				c.draw_circle(pts[pts.size() - 1], 5.0, Color("2a1f15"), true, -1.0, true)
				c.draw_circle(pts[pts.size() - 1], 3.5, colors[si], true, -1.0, true))
	col.add_child(c)
	var legend := flow(14)
	for si in series.size():
		var item := hbox(6)
		var sw := ColorRect.new()
		sw.color = colors[si]
		sw.custom_minimum_size = Vector2(14, 3)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		item.add_child(sw)
		var fid := str(series[si]["fazione"])
		item.add_child(label(Lang.t("Voi") if bool(series[si]["giocatore"]) else CampaignUiText.faction_name(fid), 13))
		legend.add_child(item)
	col.add_child(legend)
	return col


## Ultimi cambi di mano con la miniatura della conquista.
static func changes_box(changes: Array, on_province: Callable) -> PanelContainer:
	var p := box(12)
	var col := vbox(10)
	p.add_child(col)
	col.add_child(box_head(Lang.t("Ultimi cambi di mano")))
	if changes.is_empty():
		col.add_child(label(Lang.t("Nessuna provincia è ancora passata di mano."), 14, UiTheme.INK_FAINT))
		return p
	for ch in changes:
		var row := hbox(10)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.tooltip_text = Lang.t("Mostra la provincia")
		var thumb := Panel.new()
		thumb.custom_minimum_size = Vector2(56, 34)
		var ts := StyleBoxFlat.new()
		ts.bg_color = Color("3a2a1a")
		ts.set_corner_radius_all(5)
		thumb.add_theme_stylebox_override("panel", ts)
		thumb.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		var tex := EventArt.theme_texture("conquista", str(ch["provincia"]))
		if tex != null:
			var tr := UiTheme.picture(tex, Vector2(56, 34))
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			thumb.add_child(tr)
		thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(thumb)
		var t := RichTextLabel.new()
		t.bbcode_enabled = true
		t.fit_content = true
		t.scroll_active = false
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_theme_color_override("default_color", UiTheme.INK)
		t.add_theme_font_size_override("normal_font_size", 14)
		t.add_theme_font_size_override("bold_font_size", 14)
		if UiTheme.bold_font() != null:
			t.add_theme_font_override("bold_font", UiTheme.bold_font())
		t.text = "[b]%s[/b] · %s" % [str(ch["nome"]), str(ch["testo"])]
		row.add_child(t)
		row.add_child(label(str(int(ch["anno"])), 13, UiTheme.INK_FAINT))
		var region := str(ch["provincia"])
		row.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				on_province.call(region))
		col.add_child(row)
	return p
