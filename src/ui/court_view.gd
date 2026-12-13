class_name CourtView
extends RefCounted
## Corte della veste moderna (ADR-174), fedele alle tavole «Consiglio», «Dinastia» e «Generali» della proposta del 30/11/2026:
## testata con le tre schede, sala del consiglio dipinta con il trono e i seggi a mezzaluna e il pannello del seggio scelto,
## linea di successione e principesse, tabella dei comandanti con filtri e ordinamento. Solo costruzione di nodi: i dati
## vengono da CampaignUiCourt, i comandi passano dai Callable del dizionario `act` (campaign_map):
## "tab"(key), "chiudi"(), "personaggio"(id), "seggio"(edificio), "concedi"(ancora, edificio, sede), "nomina"(id, edificio),
## "revoca"(id), "esercito"(id), "regione"(id), "agente"(id), "filtro"(key), "ordina"(key), "icona_edificio"(edificio) -> Texture2D.

const SIZE := Vector2(1840, 950)
const HEAD_H := 77.0
const SIDE_W := 380.0
const HALL_IMAGE := "res://assets/ui/corte/sala_consiglio.webp"
const BIRTH_IMAGE := "res://assets/eventi/nascita/01.webp"

## Sala del consiglio (tavola, 30/11/2026; da bordo a bordo, senza margine): seggi larghi 132 px con il ritratto 132x180; il piu' vicino al trono ha il centro a
## 210 px dal centro della sala, gli altri si allontanano di 172 px e scendono (250, 310, 380 px dall'alto). Il trono e' alto 190.
const SEAT_W := 132.0
const SEAT_PIC := Vector2(132, 180)
const SEAT_FIRST_OFFSET := 210.0
const SEAT_STEP := 172.0
const SEAT_TOPS := [250.0, 310.0, 380.0]
const SEAT_TOP_STEP := 65.0
const THRONE_TOP := 190.0
const THRONE_PIC := Vector2(200, 286)

const INK := Color("efe3c4")
const INK_SOFT := Color("bfae88")
const KICK := Color("bfae88")
const BLUE := Color("f0b870")   # ambra chiara al posto del blu (09/12/2026)
const GOLD := Color("c9a35c")
const GOLD_LIGHT := Color("e3c06f")
const BRASS := Color("a9843f")
const CREAM := Color("f0dca8")
const CREAM_SOFT := Color("cdbb94")
const WOOD := Color("3a2a1a")
const RUBY := Color("8c1830")
const RUBY_HOVER := Color("b0243f")
const RUBY_EDGE := Color("e0b866")
const LINE := Color(0.79, 0.64, 0.36, 0.4)
const LINE_SOFT := Color(0.79, 0.64, 0.36, 0.22)
const AMBER_BG := Color("f6e3b4")
const AMBER_EDGE := Color("b07a1f")
const AMBER_INK := Color("5a3a08")


# --- finestra ----------------------------------------------------------------------------------------------------------

## La finestra intera: testata e scheda aperta. `opts`: "tab", "seggio", "filtro", "ordina".
static func build(state: GameState, faction_id: String, opts: Dictionary, act: Dictionary) -> Control:
	var col := vbox(0)
	col.custom_minimum_size = SIZE
	var tab := str(opts.get("tab", CampaignUiCourt.TAB_COUNCIL))
	var hall := CampaignUiCourt.council(state, faction_id)
	var family := CampaignUiCourt.dynasty(state, faction_id)
	var roster := CampaignUiCourt.generals(state, faction_id, str(opts.get("filtro", "tutti")), str(opts.get("ordina", CampaignUiCourt.DEFAULT_SORT)))
	var counts := {CampaignUiCourt.TAB_COUNCIL: int(hall["totale"]),
		CampaignUiCourt.TAB_DYNASTY: (1 if family["capo"] != null else 0) + int(family["figli"]) + int(family["figlie"]),
		CampaignUiCourt.TAB_GENERALS: int((roster["conteggi"] as Dictionary)["tutti"])}
	var kick := ""
	match tab:
		CampaignUiCourt.TAB_DYNASTY:
			kick = Lang.t("A.D. %d · %d principi, %d principesse") % [state.year, int(family["figli"]), int(family["figlie"])]
		CampaignUiCourt.TAB_GENERALS:
			kick = Lang.t("A.D. %d · %d comandanti") % [state.year, int((roster["conteggi"] as Dictionary)["tutti"])]
		_:
			kick = Lang.t("A.D. %d · %d cariche assegnate su %d") % [state.year, int(hall["assegnate"]), int(hall["totale"])]
	col.add_child(header(faction_id, kick, tab, counts, act))
	var body_h := SIZE.y - HEAD_H
	match tab:
		CampaignUiCourt.TAB_DYNASTY:
			col.add_child(dynasty_page(state, family, body_h, act))
		CampaignUiCourt.TAB_GENERALS:
			col.add_child(generals_page(state, roster, str(opts.get("filtro", "tutti")), str(opts.get("ordina", CampaignUiCourt.DEFAULT_SORT)), body_h, act))
		_:
			col.add_child(council_page(state, faction_id, hall, str(opts.get("seggio", "")), body_h, act))
	return col


## Testata (tavola): stemma, sopratitolo e «Corte degli …», le tre schede con il conteggio, la chiusura; filo sotto.
static func header(faction_id: String, kick: String, tab: String, counts: Dictionary, act: Dictionary) -> Control:
	var wrap := vbox(0)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 12)
	wrap.add_child(pad)
	var row := hbox(16)
	row.custom_minimum_size.y = HEAD_H - 13.0
	pad.add_child(row)
	var shield := UiTheme.shield(faction_id, Vector2(44, 52))
	shield.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(shield)
	var titles := vbox(2)
	titles.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(titles)
	titles.add_child(kicker(kick))
	titles.add_child(title(Lang.t("Corte %s") % CampaignUiText.fprep("di", faction_id, "of"), 30))
	var gap := Control.new()
	gap.custom_minimum_size.x = 28
	row.add_child(gap)
	var tabs := hbox(4)
	tabs.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(tabs)
	for pair in CampaignUiCourt.TABS:
		var key := str(pair[0])
		tabs.add_child(tab_button(Lang.t(str(pair[1])), int(counts.get(key, 0)), key == tab, func() -> void:
			if act.has("tab"):
				act["tab"].call(key)))
	row.add_child(spacer())
	var close := UiTheme.close_x(func() -> void:
		if act.has("chiudi"):
			act["chiudi"].call())
	close.custom_minimum_size = Vector2(32, 32)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(close)
	wrap.add_child(rule(LINE))
	return wrap


## Scheda della testata: nome e pallino col conteggio; quella aperta in grassetto con il filo d'oro sotto.
static func tab_button(text: String, count: int, on: bool, action: Callable) -> Control:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.custom_minimum_size.y = 46
	var styles := []
	for hover in [false, true]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1.0, 0.925, 0.745, 0.04) if hover and not on else Color(0, 0, 0, 0)
		sb.border_color = GOLD if on else (Color(GOLD, 0.45) if hover else Color(0, 0, 0, 0))
		sb.border_width_bottom = 3
		sb.corner_radius_top_left = 6
		sb.corner_radius_top_right = 6
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		styles.append(sb)
	p.add_theme_stylebox_override("panel", styles[0])
	p.mouse_entered.connect(func() -> void: p.add_theme_stylebox_override("panel", styles[1]))
	p.mouse_exited.connect(func() -> void: p.add_theme_stylebox_override("panel", styles[0]))
	var row := hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(row)
	var l := label(text, 16, INK if on else INK_SOFT, on)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	var badge := PanelContainer.new()
	var bs := StyleBoxFlat.new()
	bs.bg_color = WOOD if on else Color(0.79, 0.64, 0.36, 0.18)
	bs.set_corner_radius_all(10)
	bs.content_margin_left = 6
	bs.content_margin_right = 6
	bs.content_margin_top = 0
	bs.content_margin_bottom = 1
	badge.add_theme_stylebox_override("panel", bs)
	badge.custom_minimum_size = Vector2(22, 20)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bl := label(str(count), 12, CREAM if on else Color("e0b866"))
	bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_child(bl)
	row.add_child(badge)
	p.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			action.call())
	return p


# --- consiglio ---------------------------------------------------------------------------------------------------------

static func council_page(state: GameState, faction_id: String, hall: Dictionary, wanted_seat: String, body_h: float, act: Dictionary) -> Control:
	var rows: Array = hall["voci"]
	var seat := CampaignUiCourt.pick_seat(rows, wanted_seat)
	var page := hbox(0)
	page.custom_minimum_size = Vector2(SIZE.x, body_h)
	# la sala riempie il suo riquadro da bordo a bordo (Federico, 30/11/2026): niente margine, angolo vivo tranne quello in
	# basso a sinistra, che segue la finestra
	page.add_child(council_stage(state, faction_id, hall, seat, Vector2(SIZE.x - SIDE_W, body_h), act))
	page.add_child(seat_panel(state, faction_id, CampaignUiCourt.seat_row(rows, seat), Vector2(SIDE_W, body_h), act))
	return page


## La sala: dipinto con gli angoli stondati, trono al centro, seggi a mezzaluna, legenda in basso.
static func council_stage(state: GameState, faction_id: String, hall: Dictionary, selected: String, size: Vector2, act: Dictionary) -> Control:
	var stage := Control.new()
	stage.name = "SalaDelConsiglio"
	stage.custom_minimum_size = size
	stage.mouse_filter = Control.MOUSE_FILTER_PASS
	var back := ColorRect.new()
	back.color = Color("1c150e")
	back.position = Vector2.ZERO
	back.size = size
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.material = rounded_box(Vector2.ZERO, size, Vector4(0, 0, 0, UiTheme.PANEL_RADIUS))
	stage.add_child(back)
	if ResourceLoader.exists(HALL_IMAGE):
		var img := TextureRect.new()
		img.name = "Dipinto"
		img.texture = load(HALL_IMAGE) as Texture2D
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		img.position = Vector2.ZERO
		img.size = size
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		img.material = back.material
		stage.add_child(img)
	var shade := gradient([[0.0, 0.05], [1.0, 0.3]], false)
	shade.position = Vector2.ZERO
	shade.size = size
	shade.material = back.material
	stage.add_child(shade)
	var center := size.x / 2.0
	var king := state.character(int(hall["capo"])) if int(hall["capo"]) > 0 else null
	if king != null:
		stage.add_child(throne(state, king, Vector2(center - THRONE_PIC.x / 2.0, THRONE_TOP), act))
	var left: Array = hall["sinistra"]
	var right: Array = hall["destra"]
	var per_side := maxi(left.size(), right.size())
	var step := SEAT_STEP
	if per_side > 1:
		step = minf(SEAT_STEP, (center - SEAT_W / 2.0 - 16.0 - SEAT_FIRST_OFFSET) / float(per_side - 1))
	for side in [[left, -1.0], [right, 1.0]]:
		var seats: Array = side[0]
		for s in seats:
			var d: Dictionary = s
			var k := int(d["vicinanza"]) - 1
			var cx := center + float(side[1]) * (SEAT_FIRST_OFFSET + step * k)
			var top := float(SEAT_TOPS[k]) if k < SEAT_TOPS.size() else float(SEAT_TOPS[-1]) + SEAT_TOP_STEP * (k - SEAT_TOPS.size() + 1)
			var column := seat(state, d, str(d["edificio"]) == selected, act)
			column.position = Vector2(roundf(cx - SEAT_W / 2.0), top)
			stage.add_child(column)
	var legend := council_legend(size.x - 40.0)
	legend.position = Vector2(20, size.y - 16.0 - 46.0)
	stage.add_child(legend)
	return stage


## Il trono: ritratto grande con il filo d'oro e l'alone, la targa sotto (titolo, nome, «Immortale · N anni»).
static func throne(state: GameState, king: Character, at: Vector2, act: Dictionary) -> Control:
	var box := Control.new()
	box.position = at
	box.size = Vector2(THRONE_PIC.x, THRONE_PIC.y + 90.0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glow := Panel.new()
	var gs := StyleBoxFlat.new()
	gs.bg_color = Color(0, 0, 0, 0)
	gs.border_color = GOLD_LIGHT
	gs.set_border_width_all(3)
	gs.set_corner_radius_all(11)
	gs.shadow_color = Color(GOLD_LIGHT, 0.45)
	gs.shadow_size = 22
	gs.anti_aliasing = true
	glow.add_theme_stylebox_override("panel", gs)
	glow.position = Vector2(-3, -3)
	glow.size = THRONE_PIC + Vector2(6, 6)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(glow)
	var pic := UiTheme.portrait(portrait_of(state, king), THRONE_PIC)
	pic.position = Vector2.ZERO
	pic.size = THRONE_PIC
	box.add_child(pic)
	clickable(pic, Lang.t("%s\nClic: la sua scheda") % king.full_name(), func() -> void: call_act(act, "personaggio", [king.id]))
	var plate := plate_box(8, 8)
	plate.position = Vector2(-25, THRONE_PIC.y - 18.0)
	plate.custom_minimum_size = Vector2(250, 0)
	plate.size = Vector2(250, 0)
	box.add_child(plate)
	var col := vbox(1)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	plate.add_child(col)
	var rank := CampaignUiText.leader_rank(state, king.faction)
	var kick := hbox(5)
	kick.alignment = BoxContainer.ALIGNMENT_CENTER
	kick.add_child(icon("corona", Vector2(13, 13), Color("d9b354")))
	var kl := label(rank.to_upper(), 12, Color("d9b354"))
	kick.add_child(kl)
	col.add_child(kick)
	var name := title(king.full_name(), 28)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(name)
	var sub := PackedStringArray()
	if state.rules.dynasty.is_king_immortal(king.faction):
		sub.append(Lang.t("Immortale"))
	sub.append(Lang.t("%d anni") % king.age(state.year))
	var sl := label(" · ".join(sub), 13, INK_SOFT)
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sl)
	return box


## Un seggio: ritratto (o cornice vacante, o edificio da costruire), targa con carica, bonus e titolare, comandi sotto.
static func seat(state: GameState, d: Dictionary, selected: bool, act: Dictionary) -> Control:
	var holder := state.character(int(d["titolare"])) if int(d["titolare"]) > 0 else null
	var building := str(d["edificio"])
	var where := str(d["provincia"])
	var office := str(d["nome"])
	var col := vbox(8)
	col.custom_minimum_size = Vector2(SEAT_W, 0)
	col.size = Vector2(SEAT_W, 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic_holder := Control.new()
	pic_holder.custom_minimum_size = SEAT_PIC
	pic_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(pic_holder)
	if selected:
		var glow := Panel.new()
		var gs := StyleBoxFlat.new()
		gs.bg_color = Color(0, 0, 0, 0)
		gs.border_color = Color(GOLD_LIGHT, 0.8)
		gs.set_border_width_all(4)
		gs.set_corner_radius_all(12)
		gs.shadow_color = Color(GOLD_LIGHT, 0.55)
		gs.shadow_size = 16
		gs.anti_aliasing = true
		glow.add_theme_stylebox_override("panel", gs)
		glow.position = Vector2(-4, -4)
		glow.size = SEAT_PIC + Vector2(8, 8)
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic_holder.add_child(glow)
	var tip := office + ((" (%s)" % str(d["bonus"])) if str(d["bonus"]) != "" else "")
	var pick := func() -> void: call_act(act, "seggio", [building])
	var other: Dictionary = d.get("titolare_altro", {})
	if holder == null and not other.is_empty():   # ADR-213: ammiraglio o agente
		var opic := UiTheme.portrait(holder_picture(state, other), SEAT_PIC)
		pic_holder.add_child(opic)
		clickable(opic, tip + Lang.t("\n%s\nClic: scegli il seggio") % str(other["nome"]), pick)
	elif holder != null:
		var pic := UiTheme.portrait(portrait_of(state, holder), SEAT_PIC)
		pic_holder.add_child(pic)
		clickable(pic, tip + Lang.t("\n%s\nClic: scegli il seggio") % holder.full_name(), pick)
	elif where != "":
		var empty := dashed_frame(SEAT_PIC, Lang.t("Vacante"))
		pic_holder.add_child(empty)
		clickable(empty, tip + Lang.t("\nVacante: clic per scegliere chi la riceve (sede: %s)") % CampaignUiText.region_name(state, where), pick)
	else:
		var locked := PanelContainer.new()
		var ls := StyleBoxFlat.new()
		ls.bg_color = Color(0.08, 0.05, 0.02, 0.7)
		ls.border_color = Color(0.79, 0.64, 0.36, 0.45)
		ls.set_border_width_all(2)
		ls.set_corner_radius_all(10)
		ls.anti_aliasing = true
		locked.add_theme_stylebox_override("panel", ls)
		locked.custom_minimum_size = SEAT_PIC
		locked.size = SEAT_PIC
		var inner := vbox(10)
		inner.alignment = BoxContainer.ALIGNMENT_CENTER
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		locked.add_child(inner)
		var tex: Texture2D = act["icona_edificio"].call(building) if act.has("icona_edificio") else null
		if tex != null:
			var ic := UiTheme.picture(tex, Vector2(108, 80))
			ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			inner.add_child(ic)
		var lock := icon("lucchetto", Vector2(16, 16), CREAM_SOFT)
		lock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		inner.add_child(lock)
		pic_holder.add_child(locked)
		clickable(locked, tip + Lang.t("\nSi sblocca costruendo: %s") % str(d["serve"]), pick)
		col.modulate = Color(1, 1, 1, 0.6)
	var plate := plate_box(5, 6)
	col.add_child(plate)
	var pc := vbox(2)
	plate.add_child(pc)
	var on := label(office, 13, INK, true)
	on.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	on.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	on.custom_minimum_size.x = SEAT_W - 14.0
	pc.add_child(on)
	if str(d["bonus"]) != "":
		var bl := label(str(d["bonus"]), 12, INK_SOFT)
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bl.custom_minimum_size.x = SEAT_W - 14.0
		pc.add_child(bl)
	var who: Label
	if holder != null:
		who = label(holder.full_name(), 13, INK, true)
	elif not other.is_empty():
		who = label(str(other["nome"]), 13, INK, true)
	elif where != "":
		who = label(Lang.t("Nessun titolare"), 13, Color("e8826c"), true)
	else:
		who = label(Lang.t("Da costruire: %s") % str(d["serve"]), 12, INK_SOFT)
	who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	who.custom_minimum_size.x = SEAT_W - 14.0
	pc.add_child(who)
	if where == "":
		return col
	if holder != null:
		var buttons := hbox(8)
		buttons.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(buttons)
		var change := ruby_button("cambia", Lang.t("Cambia titolare"), Callable())
		change.pressed.connect(func() -> void: call_act(act, "concedi", [change, building, where]))
		buttons.add_child(change)
		var holder_id := holder.id
		buttons.add_child(ruby_button("revoca", Lang.t("Revoca la carica"), func() -> void: call_act(act, "revoca", [holder_id])))
	elif not other.is_empty():
		var obuttons := hbox(8)
		obuttons.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_child(obuttons)
		var ochange := ruby_button("cambia", Lang.t("Cambia titolare"), Callable())
		ochange.pressed.connect(func() -> void: call_act(act, "concedi", [ochange, building, where]))
		obuttons.add_child(ochange)
		obuttons.add_child(ruby_button("revoca", Lang.t("Revoca la carica"), func() -> void: call_act(act, "revoca_altro", [building])))
	else:
		var grant := mini_button(Lang.t("Concedi"), Callable(), true)
		grant.custom_minimum_size.x = SEAT_W
		grant.pressed.connect(func() -> void: call_act(act, "concedi", [grant, building, where]))
		col.add_child(grant)
	return col


## Legenda in basso nella sala: seggio assegnato, vacante, da sbloccare; a destra la regola dei posti.
static func council_legend(width: float) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.05, 0.02, 0.78)
	sb.border_color = Color(0.79, 0.64, 0.36, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.anti_aliasing = true
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(width, 46)
	p.size = Vector2(width, 46)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := hbox(18)
	p.add_child(row)
	var cream := Color("ead9b0")
	for item in [["pieno", Lang.t("Seggio assegnato")], ["tratteggio", Lang.t("Vacante: clic per concederla")], ["lucchetto", Lang.t("Da sbloccare costruendo l'edificio")]]:
		var it := hbox(8)
		var mark := icon(str(item[0]), Vector2(16, 16), GOLD_LIGHT if str(item[0]) != "lucchetto" else cream)
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		it.add_child(mark)
		it.add_child(label(str(item[1]), 14, cream))
		if str(item[0]) == "lucchetto":
			it.modulate = Color(1, 1, 1, 0.75)
		row.add_child(it)
	row.add_child(spacer())
	row.add_child(label(Lang.t("Le cariche più alte siedono accanto al trono"), 14, CREAM_SOFT))
	return p


## Pannello del seggio scelto: carica, sede e bonus, titolare, candidati con «Nomina».
static func seat_panel(state: GameState, faction_id: String, d: Dictionary, size: Vector2, act: Dictionary) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.925, 0.745, 0.04)
	sb.border_color = LINE
	sb.border_width_left = 1
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	sb.corner_radius_bottom_right = UiTheme.PANEL_RADIUS
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = size
	var col := vbox(12)
	p.add_child(col)
	if d.is_empty():
		col.add_child(label(Lang.t("Questa fazione non ha cariche di corte."), 15, INK_SOFT))
		return p
	var building := str(d["edificio"])
	var where := str(d["provincia"])
	col.add_child(kicker(Lang.t("Seggio selezionato")))
	var name := title(str(d["nome"]), 26)
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name.custom_minimum_size.x = size.x - 40.0
	col.add_child(name)
	var pills := flow(6)
	col.add_child(pills)
	if where != "":
		pills.add_child(chip(Lang.t("Sede: %s · %s") % [str(d["serve"]), CampaignUiText.region_name(state, where)], "segnaposto"))
	else:
		pills.add_child(chip(Lang.t("Da costruire: %s") % str(d["serve"]), "lucchetto"))
	if str(d["bonus"]) != "":
		for part in str(d["bonus"]).split(" · "):
			pills.add_child(gold_pill(part))
	var holder := state.character(int(d["titolare"])) if int(d["titolare"]) > 0 else null
	var other: Dictionary = d.get("titolare_altro", {})
	if holder != null:
		col.add_child(holder_card(state, holder, act))
	elif not other.is_empty():
		col.add_child(other_holder_card(state, other, building, act))
	elif where == "":
		var note := label(Lang.t("La carica si sblocca costruendo %s: allora potrai concederla.") % str(d["serve"]), 14, INK_SOFT)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = size.x - 40.0
		col.add_child(note)
		return p
	var cands := CampaignUiCourt.candidates(state, faction_id, building, where)
	var here: Array = cands["qui"]
	var away: Array = cands["altrove"]
	var preferred: Array = cands.get("preferiti", [])
	var head := hbox(8)
	col.add_child(head)
	head.add_child(kicker(Lang.t("Candidati · %d") % (here.size() + away.size() + preferred.size())))
	head.add_child(spacer())
	head.add_child(label(Lang.t("chi è nella sede per primo"), 12, INK_SOFT))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	var list := vbox(0)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	if here.is_empty() and away.is_empty() and preferred.is_empty():
		list.add_child(label(Lang.t("Nessun personaggio può riceverla ora."), 14, INK_SOFT))
	if not preferred.is_empty():   # ADR-213: ammiragli, ecclesiastici o ambasciatori prima dei generali
		list.add_child(group_label(str(cands.get("gruppo_preferiti", ""))))
		for e in preferred:
			list.add_child(other_candidate_row(state, e, building, act))
		if not here.is_empty() or not away.is_empty():
			var gg := group_label(Lang.t("Generali e personaggi della corte (in mancanza)"))
			gg.add_theme_constant_override("margin_top", 8)
			list.add_child(gg)
	if not here.is_empty():
		list.add_child(group_label(Lang.t("Nella sede · %s") % CampaignUiText.region_name(state, where)))
		for e in here:
			list.add_child(candidate_row(state, e, building, act))
	if not away.is_empty():
		var g := group_label(Lang.t("Altrove"))
		if not here.is_empty():
			g.add_theme_constant_override("margin_top", 8)
		list.add_child(g)
		for e in away:
			list.add_child(candidate_row(state, e, building, act))
	var foot := label(Lang.t("Una sola carica a testa: chi la detiene la perde quando la concedi a un altro."), 12, INK_SOFT)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.custom_minimum_size.x = size.x - 40.0
	col.add_child(foot)
	return p


static func holder_card(state: GameState, c: Character, act: Dictionary) -> Control:
	var card := card_box(10, Color(1.0, 0.925, 0.745, 0.08))
	var row := hbox(12)
	card.add_child(row)
	row.add_child(UiTheme.portrait(portrait_of(state, c), Vector2(64, 94)))
	var col := vbox(3)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(kicker(Lang.t("Titolare")))
	var n := title(c.full_name(), 21)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(n)
	var meta := label("%s · %s" % [Lang.t("%d anni") % c.age(state.year), CampaignUiCourt.whereabouts(state, c, true)], 13, INK_SOFT)
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(meta)
	for pair in [[Lang.t("Acume"), Character.ATTR_ACUMEN], [Lang.t("Terrore"), Character.ATTR_DREAD]]:
		var line := hbox(8)
		var l := label(str(pair[0]), 12, INK)
		l.custom_minimum_size.x = 44
		line.add_child(l)
		var v := CampaignUiCourt.attr(state, c, str(pair[1]))
		var pp := pips(v, 10, 9.0)
		pp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(pp)
		col.add_child(line)
	var side := vbox(6)
	side.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(side)
	var cid := c.id
	var sheet := mini_button(Lang.t("Scheda"), func() -> void: call_act(act, "personaggio", [cid]), false)
	side.add_child(sheet)
	var revoke := ruby_button("revoca", Lang.t("Revoca la carica"), func() -> void: call_act(act, "revoca", [cid]))
	revoke.size_flags_horizontal = Control.SIZE_SHRINK_END
	side.add_child(revoke)
	return card


## Immagine di un titolare ammiraglio o agente (ADR-213): il ritratto dell'agente o quello dell'ammiraglio (13/12/2026, Federico:
## «vedo l'immagine della nave, non il ritratto dell'ammiraglio»); la carta della nave solo se il ritratto manca.
static func holder_picture(state: GameState, e: Dictionary) -> Texture2D:
	if not AssetLibrary.is_available():
		return null
	if str(e.get("tipo", "")) == OfficeHolders.HOLDER_AGENT:
		var a := state.agent(int(e["id"]))
		return PortraitArt.agent_image(state, a) if a != null else null
	var f := state.army(int(e["id"]))
	if f == null or f.stacks.is_empty():
		return null
	var face := PortraitArt.admiral_portrait(state.campaign, f)
	if face != null:
		return face
	var i := maxi(0, Admirals.flagship(state, f))
	return AssetLibrary.unit_full_card(f.stacks[i].unit_id)


## Titolare ammiraglio o agente nel pannello del seggio: immagine, nome, dove, valore o stelle; «Mostra» e «Revoca».
static func other_holder_card(state: GameState, e: Dictionary, building: String, act: Dictionary) -> Control:
	var card := card_box(10, Color(1.0, 0.925, 0.745, 0.08))
	var row := hbox(12)
	card.add_child(row)
	row.add_child(UiTheme.portrait(holder_picture(state, e), Vector2(64, 94)))
	var col := vbox(3)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(kicker(Lang.t("Titolare")))
	var n := title(str(e["nome"]), 21)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(n)
	var admiral := str(e["tipo"]) == OfficeHolders.HOLDER_ADMIRAL
	var role := Lang.t("al comando della sua flotta") if admiral else Lang.t("continua il suo lavoro di agente")
	var meta := label("%s · %s · %s" % [CampaignUiText.holder_value_text(e), CampaignUiText.region_name(state, str(e["regione"])), role], 13, INK_SOFT)
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(meta)
	var side := vbox(6)
	side.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(side)
	var id := int(e["id"])
	side.add_child(mini_button(Lang.t("Mostra"), func() -> void: call_act(act, "esercito" if admiral else "agente", [id]), false))
	var revoke := ruby_button("revoca", Lang.t("Revoca la carica"), func() -> void: call_act(act, "revoca_altro", [building]))
	revoke.size_flags_horizontal = Control.SIZE_SHRINK_END
	side.add_child(revoke)
	return card


## Candidato ammiraglio o agente (ADR-213): immagine, nome, dove, valore o stelle, carica che lascerebbe; «Nomina».
static func other_candidate_row(state: GameState, e: Dictionary, building: String, act: Dictionary) -> Control:
	var o: Dictionary = e["altro"]
	var wrap := vbox(0)
	var row := hbox(10)
	row.custom_minimum_size.y = 84
	wrap.add_child(row)
	var pic := UiTheme.portrait(holder_picture(state, o), Vector2(48, 70))
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pic)
	var col := vbox(1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	for item in [[str(o["nome"]), 15, BLUE if bool(e["titolato"]) else INK, true], [str(e["meta"]), 13, INK_SOFT, false],
			[str(e["stats"]), 12, INK_SOFT, false], [str(e["nota"]), 12, BLUE, false]]:
		if str(item[0]) == "":
			continue
		var l := label(str(item[0]), int(item[1]), item[2], bool(item[3]))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 60
		col.add_child(l)
	var kind := str(o["tipo"])
	var id := int(o["id"])
	var go := mini_button(Lang.t("Nomina"), func() -> void: call_act(act, "nomina_altro", [kind, id, building]), true)
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(go)
	wrap.add_child(rule(LINE_SOFT))
	return wrap


static func candidate_row(state: GameState, e: Dictionary, building: String, act: Dictionary) -> Control:
	var c: Character = e["personaggio"]
	var wrap := vbox(0)
	var row := hbox(10)
	row.custom_minimum_size.y = 84
	wrap.add_child(row)
	var pic := UiTheme.portrait(portrait_of(state, c), Vector2(48, 70))
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pic)
	var col := vbox(1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	for item in [[c.full_name(), 15, BLUE if bool(e["titolato"]) else INK, true], [str(e["meta"]), 13, INK_SOFT, false],
			[str(e["stats"]), 12, INK_SOFT, false], [str(e["nota"]), 12, BLUE, false]]:
		if str(item[0]) == "":
			continue
		var l := label(str(item[0]), int(item[1]), item[2], bool(item[3]))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 60
		col.add_child(l)
	var cid := c.id
	var go := mini_button(Lang.t("Nomina"), func() -> void: call_act(act, "nomina", [cid, building]), true)
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(go)
	wrap.add_child(rule(LINE_SOFT))
	return wrap


static func group_label(text: String) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 2)
	m.add_theme_constant_override("margin_bottom", 2)
	m.add_child(label(text, 13, KICK, true))
	return m


# --- dinastia ----------------------------------------------------------------------------------------------------------

static func dynasty_page(state: GameState, family: Dictionary, body_h: float, act: Dictionary) -> Control:
	var page := hbox(0)
	page.custom_minimum_size = Vector2(SIZE.x, body_h)
	var left_pad := MarginContainer.new()
	left_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for pair in [["margin_left", 20], ["margin_right", 20], ["margin_top", 18], ["margin_bottom", 18]]:
		left_pad.add_theme_constant_override(str(pair[0]), int(pair[1]))
	page.add_child(left_pad)
	var left := vbox(12)
	left_pad.add_child(left)
	var head := hbox(8)
	left.add_child(head)
	head.add_child(kicker(Lang.t("Linea di successione")))
	head.add_child(spacer())
	var rule_text := Lang.t("l'erede è il principe più anziano")
	if bool(family["immortale"]):
		rule_text += Lang.t("; il capo immortale non lascia il trono")
	elif state.rules.dynasty.regency:
		rule_text += Lang.t("; senza maggiorenni regna un minore sotto reggenza")
	head.add_child(label(rule_text, 13, INK_SOFT))
	var king: Character = family["capo"]
	if king != null:
		left.add_child(leader_card(state, king, family, act))
	var heirs: Array = family["eredi"]
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	var line_box := Control.new()
	line_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(line_box)
	var list := vbox(10)
	list.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	if heirs.size() > 1:
		var thread := ColorRect.new()
		thread.color = Color(0.79, 0.64, 0.36, 0.45)
		thread.position = Vector2(25, 20)
		thread.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line_box.add_child(thread)
		list.resized.connect(func() -> void: thread.size = Vector2(2, maxf(0.0, list.size.y - 40.0)))
	line_box.add_child(list)
	list.resized.connect(func() -> void: line_box.custom_minimum_size.y = list.size.y)
	if heirs.is_empty():
		list.add_child(label(Lang.t("Nessun erede: la dinastia aspetta una nascita."), 15, INK_SOFT))
	for h in heirs:
		list.add_child(heir_row(state, h, act))
	page.add_child(princesses_aside(state, family, Vector2(600, body_h), act))
	return page


static func leader_card(state: GameState, king: Character, family: Dictionary, act: Dictionary) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("1d140c")
	sb.border_color = GOLD
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.anti_aliasing = true
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	var row := hbox(16)
	p.add_child(row)
	var pic := UiTheme.portrait(portrait_of(state, king), Vector2(64, 92))
	row.add_child(pic)
	clickable(pic, Lang.t("%s\nClic: la sua scheda") % king.full_name(), func() -> void: call_act(act, "personaggio", [king.id]))
	var col := vbox(2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	var kick := hbox(5)
	kick.add_child(icon("corona", Vector2(13, 13), CREAM_SOFT))
	kick.add_child(label((CampaignUiText.leader_rank(state, king.faction) + " · " + Lang.t("sul trono")).to_upper(), 12, CREAM_SOFT))
	col.add_child(kick)
	col.add_child(title(king.full_name(), 28, CREAM))
	var parts := PackedStringArray()
	if bool(family["immortale"]):
		parts.append(Lang.t("Immortale"))
	parts.append(Lang.t("%d anni") % king.age(state.year))
	var regency := int(family.get("reggenza", -1))
	if regency >= 0:
		parts.append(Lang.t("Sotto reggenza: maggiorenne fra 1 anno") if regency <= 1 else Lang.t("Sotto reggenza: maggiorenne fra %d anni") % regency)
	parts.append(Lang.t("%d figli, %d figlie") % [int(family["figli"]), int(family["figlie"])])
	col.add_child(label(" · ".join(parts), 14, Color("ead9b0")))
	var wedding: Dictionary = family["nozze"]
	if not wedding.is_empty():
		var sep := ColorRect.new()
		sep.color = Color(0.79, 0.64, 0.36, 0.35)
		sep.custom_minimum_size = Vector2(1, 0)
		row.add_child(sep)
		var w := vbox(4)
		w.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(w)
		var wk := hbox(6)
		wk.alignment = BoxContainer.ALIGNMENT_END
		wk.add_child(icon("anelli", Vector2(14, 14), CREAM_SOFT))
		wk.add_child(label(Lang.t("Nozze imperiali"), 13, CREAM_SOFT))
		w.add_child(wk)
		var years := int(wedding["fra"])
		var when := label(Lang.t("quest'anno") if years <= 0 else (Lang.t("fra 1 anno") if years == 1 else Lang.t("fra %d anni") % years), 18, CREAM, true)
		when.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		w.add_child(when)
		var how := label(Lang.t("una nobildonna straniera, ogni %d–%d anni") % [int(wedding["min"]), int(wedding["max"])], 12, Color("bfae88"))
		how.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		w.add_child(how)
	return p


static func heir_row(state: GameState, h: Dictionary, act: Dictionary) -> Control:
	var c: Character = h["personaggio"]
	var first := int(h["posto"]) == 1
	var minor := bool(h["minorenne"])
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.925, 0.745, 0.08)
	sb.border_color = GOLD if first else Color(0.79, 0.64, 0.36, 0.45)
	sb.set_border_width_all(2 if first else 1)
	sb.set_corner_radius_all(12)
	sb.anti_aliasing = true
	if first:
		sb.shadow_color = Color(GOLD, 0.25)
		sb.shadow_size = 3
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", sb)
	if minor:
		p.modulate = Color(1, 1, 1, 0.8)
	var row := hbox(14)
	p.add_child(row)
	var num_box := CenterContainer.new()
	num_box.custom_minimum_size.x = 52
	row.add_child(num_box)
	num_box.add_child(number_disc(int(h["posto"]), first))
	var pic := UiTheme.portrait(portrait_of(state, c), Vector2(84, 120))
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pic)
	var col := vbox(3)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	var role := Lang.t("Erede designato") if first else (Lang.t("Erede") if bool(h["erede"]) else Lang.t("Principe"))
	if minor:
		role += " · " + Lang.t("minorenne")
	col.add_child(kicker(role))
	col.add_child(title(c.full_name(), 24))
	var meta := Lang.t("%d anni") % c.age(state.year)
	if first:
		meta += " · " + Lang.t("primo nella successione")
	elif minor:
		var left := int(h["mancano"])
		meta += " · " + (Lang.t("potrà comandare fra 1 anno") if left == 1 else Lang.t("potrà comandare fra %d anni") % left)
	col.add_child(label(meta, 14, INK_SOFT))
	var place := hbox(6)
	var pin := icon("segnaposto", Vector2(14, 14), Color("efe3c4"))
	pin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	place.add_child(pin)
	place.add_child(label(prince_place(state, c, minor), 13, Color("efe3c4")))
	col.add_child(place)
	if first:
		col.add_child(dark_pill(Lang.t("Erede"), true))
	elif not minor and c.army == 0 and c.title == "" and c.office == "":
		col.add_child(amber_pill(Lang.t("Libero: dagli un'armata o un governo")))
	var stats := vbox(3)
	stats.custom_minimum_size.x = 250
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(stats)
	for pair in [[Lang.t("Comando"), -1], [Lang.t("Acume"), Character.ATTR_ACUMEN], [Lang.t("Pietà"), Character.ATTR_PIETY]]:
		var v := 0
		if typeof(pair[1]) == TYPE_INT:
			v = c.stars(state.rules, state.campaign)
		else:
			v = CampaignUiCourt.attr(state, c, str(pair[1]))
		stats.add_child(stat_line(str(pair[0]), v, 58, 10.0))
	var buttons := vbox(6)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(buttons)
	var cid := c.id
	buttons.add_child(mini_button(Lang.t("Scheda"), func() -> void: call_act(act, "personaggio", [cid]), false))
	if not minor:
		buttons.add_child(go_button(state, c, act))
	return p


## Dove sta un principe e cosa fa: «Governatore di Scania», «Danimarca · Sommo Sacerdote», «Danimarca · a corte».
static func prince_place(state: GameState, c: Character, minor: bool) -> String:
	if c.army > 0:
		return CampaignUiCourt.whereabouts(state, c)
	var where := CampaignUiText.region_name(state, state.character_region(c))
	if c.title != "":
		return CampaignUiText.title_with_place(state, c.title)
	if c.office != "":
		return "%s · %s" % [where, CampaignUiText.office_name(state, c)]
	return "%s · %s" % [where, Lang.t("a corte") if minor else Lang.t("senza incarico")]


static func princesses_aside(state: GameState, family: Dictionary, size: Vector2, act: Dictionary) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.925, 0.745, 0.04)
	sb.border_color = LINE
	sb.border_width_left = 1
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	sb.corner_radius_bottom_right = UiTheme.PANEL_RADIUS
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = size
	var col := vbox(12)
	p.add_child(col)
	var birth: Dictionary = family["nascita"]
	if not birth.is_empty():
		col.add_child(birth_banner(state, birth, size.x - 40.0))
	var girls: Array = family["principesse"]
	var head := hbox(8)
	col.add_child(head)
	head.add_child(kicker(Lang.t("Principesse · %d") % girls.size()))
	head.add_child(spacer())
	head.add_child(label(Lang.t("le nozze legano le dinastie"), 13, INK_SOFT))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	var list := vbox(12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	if girls.is_empty():
		list.add_child(label(Lang.t("Nessuna principessa a corte."), 15, INK_SOFT))
	for g in girls:
		list.add_child(princess_card(state, g, act))
	return p


static func birth_banner(state: GameState, birth: Dictionary, width: float) -> Control:
	var c: Character = birth["personaggio"]
	var h := Control.new()
	h.custom_minimum_size = Vector2(width, 190)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var size := Vector2(width, 190)
	var back := ColorRect.new()
	back.color = Color("3a2a1a")
	back.size = size
	back.material = rounded_box(Vector2.ZERO, size, Vector4(12, 12, 12, 12))
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(back)
	if ResourceLoader.exists(BIRTH_IMAGE):
		var img := TextureRect.new()
		img.texture = load(BIRTH_IMAGE) as Texture2D
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		img.size = size
		img.material = back.material
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(img)
	var shade := gradient([[0.0, 0.0], [0.45, 0.0], [1.0, 0.9]], false)
	shade.size = size
	shade.material = back.material
	h.add_child(shade)
	var rim := Panel.new()
	var rs := StyleBoxFlat.new()
	rs.draw_center = false
	rs.border_color = BRASS
	rs.set_border_width_all(1)
	rs.set_corner_radius_all(12)
	rs.anti_aliasing = true
	rim.add_theme_stylebox_override("panel", rs)
	rim.size = size
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(rim)
	var text := vbox(2)
	text.position = Vector2(16, size.y - 66.0)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(text)
	text.add_child(kicker(Lang.t("Ultima nascita · A.D. %d") % int(birth["anno"]), CREAM_SOFT))
	var what := Lang.t("È nato il principe %s") % c.full_name() if c.male else Lang.t("È nata la principessa %s") % c.full_name()
	text.add_child(title(what, 22, CREAM))
	return h


static func princess_card(state: GameState, g: Dictionary, act: Dictionary) -> Control:
	var c: Character = g["personaggio"]
	var minor := bool(g["minorenne"])
	var agent_id := int(g["agente"])
	var card := card_box(10, Color(1.0, 0.925, 0.745, 0.08))
	var row := hbox(12)
	card.add_child(row)
	row.add_child(UiTheme.portrait(portrait_of(state, c), Vector2(78, 112)))
	var col := vbox(4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(title(c.full_name(), 22))
	var left := int(g["mancano"])
	col.add_child(label(Lang.t("%d anni") % c.age(state.year) + ("" if minor else " · " + Lang.t("in età da marito")), 14, INK_SOFT))
	var where := ""
	if agent_id > 0 and state.agent(agent_id) != null:
		where = Lang.t("Agente a %s") % CampaignUiText.region_name(state, state.agent(agent_id).region)
	else:
		where = Lang.t("A corte, %s") % CampaignUiText.region_name(state, state.character_region(c))
	col.add_child(label(where, 13, INK))
	if minor:
		col.add_child(soft_pill(Lang.t("In età da marito fra 1 anno") if left == 1 else Lang.t("In età da marito fra %d anni") % left))
	else:
		col.add_child(gold_pill(Lang.t("Nubile")))
	var side := vbox(6)
	side.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_child(side)
	var cid := c.id
	var sheet := mini_button(Lang.t("Scheda"), func() -> void: call_act(act, "personaggio", [cid]), false)
	sheet.size_flags_horizontal = Control.SIZE_SHRINK_END
	side.add_child(sheet)
	if not minor and agent_id > 0:
		var wed := mini_button(Lang.t("Combina nozze"), func() -> void: call_act(act, "agente", [agent_id]), true)
		wed.tooltip_text = Lang.t("Seleziona la principessa sulla mappa: trascinala su un generale per le nozze, o su un'altra fazione per proporle.")
		side.add_child(wed)
	return card


# --- generali ----------------------------------------------------------------------------------------------------------

## Colonne della tabella (tavola): personaggio, titolo o carica, quattro qualita', eta', dove, battaglie, comandi.
const GEN_COLUMNS := [["nome", 300], ["incarico", 250], ["comando", 120], ["acume", 120], ["pieta", 120], ["terrore", 120],
	["eta", 50], ["dove", 0], ["vinte", 70], ["azioni", 150]]


static func generals_page(state: GameState, roster: Dictionary, filter: String, sort_key: String, body_h: float, act: Dictionary) -> Control:
	var page := vbox(0)
	page.custom_minimum_size = Vector2(SIZE.x, body_h)
	var counts: Dictionary = roster["conteggi"]
	var filters := MarginContainer.new()
	for pair in [["margin_left", 20], ["margin_right", 20], ["margin_top", 14], ["margin_bottom", 10]]:
		filters.add_theme_constant_override(str(pair[0]), int(pair[1]))
	page.add_child(filters)
	var frow := hbox(8)
	filters.add_child(frow)
	for pair in CampaignUiCourt.FILTERS:
		var key := str(pair[0])
		var b := Button.new()
		b.text = "%s · %d" % [Lang.t(str(pair[1])), int(counts.get(key, 0))]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 36
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_size_override("font_size", 14)
		UiTheme.style_filter_chip(b, key == filter)
		b.pressed.connect(func() -> void: call_act(act, "filtro", [key]))
		frow.add_child(b)
	frow.add_child(spacer())
	frow.add_child(label(Lang.t("Principi maggiorenni compresi, il capo no"), 13, INK_SOFT))
	var table_pad := MarginContainer.new()
	table_pad.add_theme_constant_override("margin_left", 20)
	table_pad.add_theme_constant_override("margin_right", 20)
	table_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(table_pad)
	var table := vbox(0)
	table_pad.add_child(table)
	table.add_child(gen_header(sort_key, act))
	table.add_child(rule(LINE))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table.add_child(scroll)
	var list := vbox(0)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var rows: Array = roster["righe"]
	if rows.is_empty():
		var none := label(Lang.t("Nessun comandante in questo gruppo."), 15, INK_SOFT)
		none.custom_minimum_size.y = 60
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		list.add_child(none)
	for r in rows:
		list.add_child(gen_row(state, r, act))
	page.add_child(rule(LINE))
	var foot_pad := MarginContainer.new()
	for pair in [["margin_left", 20], ["margin_right", 20], ["margin_top", 10], ["margin_bottom", 10]]:
		foot_pad.add_theme_constant_override(str(pair[0]), int(pair[1]))
	page.add_child(foot_pad)
	var foot := hbox(16)
	foot_pad.add_child(foot)
	var free: Array = roster["liberi"]
	if not free.is_empty():
		foot.add_child(amber_pill(Lang.t("1 senza incarico") if free.size() == 1 else Lang.t("%d senza incarico") % free.size()))
		var first: Character = free[0]
		var msg := Lang.t("%s aspetta a %s: affidagli un'armata o un governo.") % [first.full_name(), CampaignUiText.region_name(state, state.character_region(first))]
		var ml := label(msg, 14, Color("efe3c4"))
		ml.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		foot.add_child(ml)
	foot.add_child(spacer())
	var blue := label(Lang.t("In blu: ha già un titolo o una carica"), 14, BLUE)
	blue.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(blue)
	var hint := label(Lang.t("· clic su un'intestazione per ordinare"), 14, INK_SOFT)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(hint)
	return page


static func gen_row_box() -> HBoxContainer:
	var row := hbox(12)
	return row


static func gen_cell(row: HBoxContainer, width: float, content: Control) -> void:
	if width <= 0.0:
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.custom_minimum_size.x = 120
	else:
		content.custom_minimum_size.x = width
	row.add_child(content)


static func gen_header(sort_key: String, act: Dictionary) -> Control:
	var pad := MarginContainer.new()
	for pair in [["margin_left", 12], ["margin_right", 12], ["margin_top", 4], ["margin_bottom", 6]]:
		pad.add_theme_constant_override(str(pair[0]), int(pair[1]))
	var row := gen_row_box()
	pad.add_child(row)
	for col in GEN_COLUMNS:
		var key := str(col[0])
		var title_text := ""
		for s in CampaignUiCourt.SORTS:
			if str(s[0]) == key:
				title_text = Lang.t(str(s[1]))
		if key == "azioni":
			var l := label(Lang.t("Azioni").to_upper(), 12, KICK)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			gen_cell(row, float(col[1]), l)
			continue
		var on := key == sort_key
		var b := hbox(4)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.tooltip_text = Lang.t("Ordina per %s") % title_text.to_lower()
		var l2 := label(title_text.to_upper(), 12, INK if on else KICK, on)
		l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(l2)
		if on:
			var arrow := icon("freccia_giu", Vector2(12, 12), INK)
			arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b.add_child(arrow)
		b.gui_input.connect(func(ev: InputEvent) -> void:
			var mb := ev as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				call_act(act, "ordina", [key]))
		gen_cell(row, float(col[1]), b)
	return pad


static func gen_row(state: GameState, r: Dictionary, act: Dictionary) -> Control:
	var c: Character = r["personaggio"]
	var wrap := vbox(0)
	var pad := MarginContainer.new()
	for pair in [["margin_left", 12], ["margin_right", 12], ["margin_top", 6], ["margin_bottom", 6]]:
		pad.add_theme_constant_override(str(pair[0]), int(pair[1]))
	wrap.add_child(pad)
	var row := gen_row_box()
	pad.add_child(row)
	# personaggio
	var who := hbox(10)
	who.add_child(UiTheme.portrait(portrait_of(state, c), Vector2(40, 56)))
	var names := vbox(0)
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	who.add_child(names)
	var nrow := hbox(6)
	if c.role == Character.ROLE_HEIR:
		var crown := icon("corona", Vector2(14, 14), GOLD)
		crown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nrow.add_child(crown)
	nrow.add_child(label(c.full_name(), 16, INK, true))
	names.add_child(nrow)
	names.add_child(label(str(r["origine"]), 13, INK_SOFT))
	gen_cell(row, 300, who)
	# titolo o carica
	var kind := str(r["tipo"])
	var duty_box := HBoxContainer.new()
	if kind == "libero":
		duty_box.add_child(amber_pill(str(r["incarico"])))
	elif kind == "comando":
		duty_box.add_child(label("—", 14, Color("8a7458")))
	else:
		var dl := label(str(r["incarico"]), 14, BLUE)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size.x = 250
		duty_box.add_child(dl)
	duty_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	gen_cell(row, 250, duty_box)
	for key in ["comando", "acume", "pieta", "terrore"]:
		gen_cell(row, 120, stat_cell(int(r[key])))
	gen_cell(row, 50, label(str(int(r["eta"])), 15, INK))
	var where := hbox(6)
	var army := int(r["esercito"]) > 0
	var mark := icon("bandiera" if army else "segnaposto", Vector2(14, 14), INK)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	where.add_child(mark)
	var wl := label(str(r["dove"]), 14, INK)
	wl.clip_text = true
	wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	where.add_child(wl)
	gen_cell(row, 0, where)
	gen_cell(row, 70, label("%d · %d" % [int(r["vinte"]), int(r["perse"])], 14, INK))
	var actions := hbox(6)
	actions.alignment = BoxContainer.ALIGNMENT_END
	var cid := c.id
	var sheet := mini_button(Lang.t("Scheda"), func() -> void: call_act(act, "personaggio", [cid]), false)
	sheet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(sheet)
	var go := go_button(state, c, act)
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(go)
	gen_cell(row, 150, actions)
	wrap.add_child(rule(LINE_SOFT))
	return wrap


static func stat_cell(v: int) -> Control:
	var h := hbox(6)
	var pp := pips(v, 10, 8.0)
	pp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(pp)
	h.add_child(label(str(v), 14, INK, true))
	return h


## «Vai»: all'esercito che comanda, altrimenti alla regione dove si trova.
static func go_button(state: GameState, c: Character, act: Dictionary) -> Button:
	var army_id := c.army
	var region := state.character_region(c)
	var b := mini_button(Lang.t("Vai"), func() -> void:
		if army_id > 0:
			call_act(act, "esercito", [army_id])
		else:
			call_act(act, "regione", [region]), true)
	b.tooltip_text = Lang.t("Chiude la corte e porta la mappa sul suo esercito.") if army_id > 0 else Lang.t("Chiude la corte e porta la mappa dove si trova.")
	return b


# --- mattoni -----------------------------------------------------------------------------------------------------------

static func call_act(act: Dictionary, key: String, args: Array) -> void:
	if act.has(key):
		(act[key] as Callable).callv(args)


static func portrait_of(state: GameState, c: Character) -> Texture2D:
	return PortraitArt.portrait(state.campaign, c) if AssetLibrary.is_available() else null


static func label(text: String, size: int = 14, color: Color = INK, bold: bool = false) -> Label:
	return EconomyView.label(text, size, color, bold)


static func title(text: String, size: int, color: Color = INK) -> Label:
	return DetailViews.title_label(text, size, color)


static func kicker(text: String, color: Color = KICK) -> Label:
	var l := label(text.to_upper(), 12, color)
	return l


static func vbox(sep: int) -> VBoxContainer:
	return DetailViews.vbox(sep)


static func hbox(sep: int) -> HBoxContainer:
	return DetailViews.hbox(sep)


static func spacer() -> Control:
	return DetailViews.spacer()


static func flow(sep: int) -> HFlowContainer:
	return DetailViews.flow(sep)


static func rule(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func gradient(stops: Array, horizontal: bool) -> TextureRect:
	var r := DetailViews._gradient_rect(stops, horizontal)
	r.set_anchors_preset(Control.PRESET_TOP_LEFT)
	return r


## Materiale degli angoli stondati (rounded_box.gdshader): raggi in alto a sinistra, in alto a destra, in basso a destra e in basso
## a sinistra.
static func rounded_box(origin: Vector2, size: Vector2, radii: Vector4) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/ui/rounded_box.gdshader") as Shader
	m.set_shader_parameter("origin", origin)
	m.set_shader_parameter("box", size)
	m.set_shader_parameter("radii", radii)
	return m


static func card_box(pad: int, bg: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.79, 0.64, 0.36, 0.4)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.anti_aliasing = true
	sb.set_content_margin_all(pad)
	p.add_theme_stylebox_override("panel", sb)
	return p


## Targa di pergamena sotto i ritratti della sala.
static func plate_box(pad_v: int, pad_h: int) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.047, 0.024, 0.88)   # veste Galleria: targa scura col filo d'ottone
	sb.border_color = BRASS
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.anti_aliasing = true
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v + 1
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## Pulsante piccolo (32 px): scuro di noce (principale) o chiaro velato.
static func mini_button(text: String, action: Callable, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 32)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 14)
	if UiTheme.crisp_text_bold() != null:
		b.add_theme_font_override("font", UiTheme.crisp_text_bold())
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		if primary:
			sb.bg_color = WOOD if state == "normal" else (Color("4f3a23") if state == "hover" else Color("261a10"))
		else:
			sb.bg_color = Color(1.0, 0.925, 0.745, 0.06 if state == "normal" else 0.14)
		if state == "disabled":
			sb.bg_color = Color(sb.bg_color, 0.45)
		sb.border_color = GOLD_LIGHT if state == "hover" and primary else BRASS
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(8)
		sb.anti_aliasing = true
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 2
		sb.content_margin_bottom = 4
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for key in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(key, CREAM if primary else INK)
	if action.is_valid():
		b.pressed.connect(action)
	return b


## Pulsante a icona rosso rubino per cambiare o revocare una carica (scritta al passaggio del mouse).
static func ruby_button(kind: String, tip: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = "Rubino_" + kind
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(40, 32)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = RUBY if state == "normal" else (RUBY_HOVER if state == "hover" else RUBY.darkened(0.2))
		sb.border_color = RUBY_EDGE
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(8)
		sb.anti_aliasing = true
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var ic := icon(kind, Vector2(18, 18), Color("fff3d6"))
	ic.position = Vector2(11, 7)   # al centro del pulsante 40x32
	b.add_child(ic)
	if action.is_valid():
		b.pressed.connect(action)
	return b


## Cornice tratteggiata del seggio vacante con il «+» e la parola.
static func dashed_frame(size: Vector2, text: String) -> Control:
	var c := Control.new()
	c.custom_minimum_size = size
	c.size = size
	c.draw.connect(func() -> void:
		c.draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), Color(0.08, 0.05, 0.02, 0.55))
		var dash := 7.0
		var gap := 5.0
		var r := Rect2(Vector2(1, 1), size - Vector2(2, 2))
		var edges := [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.end.x, r.position.y), r.end],
			[r.end, Vector2(r.position.x, r.end.y)], [Vector2(r.position.x, r.end.y), r.position]]
		for e in edges:
			var a: Vector2 = e[0]
			var b: Vector2 = e[1]
			var length := a.distance_to(b)
			var dir := (b - a) / length
			var t := 0.0
			while t < length:
				c.draw_line(a + dir * t, a + dir * minf(t + dash, length), GOLD_LIGHT, 2.0)
				t += dash + gap
		var mid := size / 2.0 + Vector2(0, -12)
		c.draw_line(mid + Vector2(-10, 0), mid + Vector2(10, 0), CREAM, 1.6)
		c.draw_line(mid + Vector2(0, -10), mid + Vector2(0, 10), CREAM, 1.6))
	var l := label(text, 15, CREAM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = Vector2(0, size.y / 2.0 + 4.0)
	l.size = Vector2(size.x, 22)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(l)
	return c


static func clickable(c: Control, tip: String, action: Callable) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.tooltip_text = tip
	c.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			action.call())


static func number_disc(n: int, on: bool) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(38, 38)
	c.draw.connect(func() -> void:
		c.draw_circle(Vector2(19, 19), 19.0, BRASS)
		c.draw_circle(Vector2(19, 19), 18.0, WOOD if on else Color("2a1f15")))
	var l := title(str(n), 20, CREAM if on else WOOD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size = Vector2(38, 38)
	l.position = Vector2(0, -1)
	c.add_child(l)
	return c


static func stat_line(text: String, v: int, label_w: float, pip: float) -> Control:
	var line := hbox(8)
	var l := label(text, 13, INK)
	l.custom_minimum_size.x = label_w
	line.add_child(l)
	var pp := pips(v, 10, pip)
	pp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(pp)
	var n := label(str(v), 13, INK, true)
	n.custom_minimum_size.x = 18
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(n)
	return line


## Tacche a rombo di lato `s` (la scheda del personaggio usa 12 px; qui 8-10).
static func pips(value: int, maximum: int, s: float) -> Control:
	var c := Control.new()
	var n := clampi(maximum, 1, 10)
	var step := s + 2.0
	c.custom_minimum_size = Vector2(n * step, s + 2.0)
	c.tooltip_text = "%d / %d" % [value, maximum]
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.draw.connect(func() -> void:
		var h := s * 0.62
		for i in n:
			var center := Vector2(step / 2.0 + i * step, (s + 2.0) / 2.0)
			var pts := PackedVector2Array([center + Vector2(0, -h), center + Vector2(h, 0), center + Vector2(0, h), center + Vector2(-h, 0)])
			c.draw_colored_polygon(pts, GOLD if i < value else Color(0.79, 0.64, 0.36, 0.25)))
	return c


static func chip(text: String, kind: String) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.925, 0.745, 0.08)
	sb.border_color = BRASS
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.anti_aliasing = true
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	var row := hbox(6)
	p.add_child(row)
	var ic := icon(kind, Vector2(14, 14), Color("efe3c4"))
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var l := label(text, 13, Color("efe3c4"))
	row.add_child(l)
	return p


static func _pill(text: String, bg: Color, edge: Color, ink: Color, bold: bool = true) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1 if edge.a > 0.0 else 0)
	sb.set_corner_radius_all(12)
	sb.anti_aliasing = true
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(label(text, 13, ink, bold))
	return p


static func gold_pill(text: String) -> PanelContainer:
	return _pill(text, Color(0.79, 0.64, 0.36, 0.18), GOLD, Color("e8cd8a"))   # veste Galleria: oro velato


static func amber_pill(text: String) -> PanelContainer:
	return _pill(text, AMBER_BG, AMBER_EDGE, AMBER_INK)


static func soft_pill(text: String) -> PanelContainer:
	return _pill(text, Color(0.79, 0.64, 0.36, 0.15), Color(0.79, 0.64, 0.36, 0.4), Color("e0b866"))


static func dark_pill(text: String, crown: bool) -> PanelContainer:
	var p := _pill(text, WOOD, BRASS, CREAM)
	if crown:
		var l := p.get_child(0)
		p.remove_child(l)
		var row := hbox(5)
		var ic := icon("corona", Vector2(12, 12), CREAM)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		row.add_child(l)
		p.add_child(row)
	return p


## Icone disegnate a tratto (come quelle della tavola): corona, lucchetto, segnaposto, bandiera, anelli, cambia, revoca,
## freccia_giu, pieno (riquadro col filo) e tratteggio (riquadro tratteggiato).
static func icon(kind: String, size: Vector2, color: Color) -> Control:
	var c := Control.new()
	c.custom_minimum_size = size
	c.size = size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(_draw_icon.bind(c, kind, size, color))
	return c


static func _draw_icon(c: Control, kind: String, size: Vector2, color: Color) -> void:
	var k := size.x / 24.0
	var w := maxf(1.2, 1.7 * k)
	match kind:
		"corona":
			c.draw_polyline(PackedVector2Array([Vector2(3, 8) * k, Vector2(7, 12) * k, Vector2(12, 5) * k, Vector2(17, 12) * k, Vector2(21, 8) * k, Vector2(19, 19) * k, Vector2(5, 19) * k, Vector2(3, 8) * k]), color, w, true)
		"lucchetto":
			c.draw_rect(Rect2(Vector2(5, 11) * k, Vector2(14, 10) * k), color, false, w)
			c.draw_arc(Vector2(12, 8) * k, 4.0 * k, PI, TAU, 12, color, w, true)
			c.draw_line(Vector2(8, 8) * k, Vector2(8, 11) * k, color, w)
			c.draw_line(Vector2(16, 8) * k, Vector2(16, 11) * k, color, w)
		"segnaposto":
			c.draw_arc(Vector2(12, 9) * k, 6.5 * k, PI * 0.85, PI * 2.15, 18, color, w, true)
			c.draw_line(Vector2(6.2, 11.5) * k, Vector2(12, 21) * k, color, w, true)
			c.draw_line(Vector2(17.8, 11.5) * k, Vector2(12, 21) * k, color, w, true)
			c.draw_arc(Vector2(12, 9) * k, 2.4 * k, 0, TAU, 12, color, w, true)
		"bandiera":
			c.draw_line(Vector2(5, 21) * k, Vector2(5, 4) * k, color, w)
			c.draw_polyline(PackedVector2Array([Vector2(5, 4) * k, Vector2(16, 4) * k, Vector2(14, 8) * k, Vector2(16, 12) * k, Vector2(5, 12) * k]), color, w, true)
		"anelli":
			c.draw_arc(Vector2(9, 13) * k, 5.0 * k, 0, TAU, 18, color, w, true)
			c.draw_arc(Vector2(15, 13) * k, 5.0 * k, 0, TAU, 18, color, w, true)
		"cambia":
			c.draw_polyline(PackedVector2Array([Vector2(4, 8) * k, Vector2(17, 8) * k]), color, w, true)
			c.draw_polyline(PackedVector2Array([Vector2(14, 5) * k, Vector2(17, 8) * k, Vector2(14, 11) * k]), color, w, true)
			c.draw_polyline(PackedVector2Array([Vector2(20, 16) * k, Vector2(7, 16) * k]), color, w, true)
			c.draw_polyline(PackedVector2Array([Vector2(10, 13) * k, Vector2(7, 16) * k, Vector2(10, 19) * k]), color, w, true)
		"revoca":
			c.draw_arc(Vector2(9, 7) * k, 3.6 * k, 0, TAU, 14, color, w, true)
			c.draw_arc(Vector2(9, 20) * k, 7.0 * k, PI * 1.1, PI * 1.9, 12, color, w, true)
			c.draw_line(Vector2(15, 12) * k, Vector2(21, 18) * k, color, w, true)
			c.draw_line(Vector2(21, 12) * k, Vector2(15, 18) * k, color, w, true)
		"freccia_giu":
			c.draw_polyline(PackedVector2Array([Vector2(6, 9) * k, Vector2(12, 15) * k, Vector2(18, 9) * k]), color, maxf(1.5, 2.0 * k), true)
		"pieno":
			c.draw_rect(Rect2(Vector2(3, 3) * k, Vector2(18, 18) * k), color, false, 2.0)
		"tratteggio":
			for i in 3:
				var t := 3.0 + i * 6.5
				c.draw_line(Vector2(t, 3) * k, Vector2(t + 3.5, 3) * k, color, 2.0)
				c.draw_line(Vector2(t, 21) * k, Vector2(t + 3.5, 21) * k, color, 2.0)
				c.draw_line(Vector2(3, t) * k, Vector2(3, t + 3.5) * k, color, 2.0)
				c.draw_line(Vector2(21, t) * k, Vector2(21, t + 3.5) * k, color, 2.0)
