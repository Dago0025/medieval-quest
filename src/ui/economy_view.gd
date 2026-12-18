class_name EconomyView
extends RefCounted
## Veste moderna della finestra Economia (ADR-168, tavola «Economia»): scheda Riepilogo con quattro riquadri (entrate, uscite,
## saldo, tesoro), da dove arrivano e dove vanno i denari, saldo degli ultimi anni, province piu' redditizie e commercio
## marittimo; schede Commercio (tutti i porti e le parti del commercio di ogni provincia) e Tasse (tassa e lealta' per
## provincia, con il selettore). La scheda Province resta la tabella di sempre (campaign_map). Solo costruzione di nodi: i
## dati vengono da CampaignUiEconomy.report, i comandi passano dai Callable.

const TABS := [["riepilogo", "Riepilogo"], ["province", "Province"], ["commercio", "Commercio"], ["tasse", "Tasse"]]
## Una serie, un colore (dataviz): oro per le entrate, rosso per le uscite, blu per il mare.
const BAR_IN := Color("a5781f")
const BAR_OUT := Color("8f2219")
const BAR_SEA := Color("2f5f94")
const PAPER := Color("2a1f15")
const KICKER := Color("bfae88")
const LINE := Color(0.79, 0.64, 0.36, 0.22)
## Colore della pillola della lealta' per stato (CampaignUiText.LOYALTY_*), sempre con la parola scritta.
const LOYALTY_PILL := {"fedele": Color("2f6b2a"), "tranquilla": Color("2f5f94"), "scontenta": Color("7a5a12"), "rivolta": Color("8f2219")}
const TOP_PROVINCES := 6
const TOP_PORTS := 5


# --- mattoni -------------------------------------------------------------------------------------------------------------

static func card(pad_v: int = 12) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.925, 0.745, 0.05)
	sb.border_color = Color(UiTheme.LEATHER, 0.4)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.anti_aliasing = true
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v + 2
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return p


static func label(text: String, size: int = 14, color: Color = UiTheme.INK, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold and UiTheme.bold_font() != null:
		l.add_theme_font_override("font", UiTheme.bold_font())
	return l


static func kicker(text: String) -> Label:
	return label(text.to_upper(), 12, KICKER)


## Intestazione di un riquadro: titolo a sinistra (carattere dei titoli), nota o collegamento a destra.
static func card_head(title: String, right: Control = null) -> HBoxContainer:
	var head := HBoxContainer.new()
	var t := label(title, 20, UiTheme.INK)
	t.theme_type_variation = "Subtitle"
	t.add_theme_font_size_override("font_size", 20)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	if right != null:
		right.size_flags_vertical = Control.SIZE_SHRINK_END
		head.add_child(right)
	return head


static func link(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color("e8826c"))
	b.add_theme_color_override("font_hover_color", UiTheme.INK_BAD)
	b.add_theme_color_override("font_pressed_color", UiTheme.INK_BAD)
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxEmpty.new()
		b.add_theme_stylebox_override(state, sb)
	if action.is_valid():
		b.pressed.connect(action)
	return b


## Nome di una provincia cliccabile (porta la mappa sulla provincia).
static func province_link(text: String, region_id: String, on_province: Callable, width: float, size: int = 15) -> Button:
	var b := link(text, func() -> void: on_province.call(region_id))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.custom_minimum_size = Vector2(width, 0)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", UiTheme.INK)
	if UiTheme.bold_font() != null:
		b.add_theme_font_override("font", UiTheme.bold_font())
	b.tooltip_text = Lang.t("Mostra la provincia")
	return b


## Pillola colorata con la parola (mai solo il colore).
static func pill(text: String, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = UiTheme.fill_of(color)   # veste Galleria: inchiostri chiari -> fondi pieni
	sb.set_corner_radius_all(10)
	sb.anti_aliasing = true
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 1
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(label(text, 13, Color.WHITE, true))
	return p


static func loyalty_pill(state: GameState, province: ProvinceState) -> PanelContainer:
	var st := CampaignUiText.loyalty_status(state, province)
	var p := pill(str(st["titolo"]), LOYALTY_PILL.get(str(st["stato"]), BAR_SEA))
	p.tooltip_text = "%s\n%s" % [str(st["rischio_testo"]), Lang.t("Tendenza: %s") % str(st["tendenza"])]
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


## Riga a colonne fisse con un filo sotto (le tabelle della tavola).
static func table_row(cells: Array, widths: Array, header: bool = false) -> VBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size.y = 26 if header else 34
	wrap.add_child(row)
	for i in cells.size():
		var c: Control = cells[i]
		if c is PanelContainer:
			# le pillole restano larghe quanto la parola: la colonna e' il loro contenitore
			var holder := HBoxContainer.new()
			holder.add_child(c)
			c = holder
		var w := float(widths[i])
		if w < 0.0:
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			c.custom_minimum_size.x = w
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(c)
	var line := ColorRect.new()
	line.color = Color(0.79, 0.64, 0.36, 0.45) if header else LINE
	line.custom_minimum_size = Vector2(0, 2 if header else 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(line)
	return wrap


static func num(value: int, bold: bool = false, size: int = 15) -> Label:
	var l := label(CampaignUiText.thousands(value) if value >= 0 else "-" + CampaignUiText.thousands(-value), size, UiTheme.INK, bold)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return l


static func head_cell(text: String, right: bool = false) -> Label:
	var l := kicker(text)
	if right:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return l


## Riquadro numerico in testa: etichetta maiuscola, numero grande, nota colorata.
static func tile(title: String, value: String, note: String, note_color: Color) -> PanelContainer:
	var p := card()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	p.add_child(col)
	col.add_child(kicker(title))
	col.add_child(label(value, 30, UiTheme.INK, true))
	var n := label(note, 13, note_color)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(n)
	return p


## Barre orizzontali di una sola serie, valore a fianco, niente legenda (il titolo dice cosa sono).
static func bars(title: String, total: String, rows: Array, color: Color, name_width: float = 130.0) -> PanelContainer:
	var p := card(14)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	p.add_child(col)
	col.add_child(card_head(title, label(total, 13, UiTheme.INK_FAINT)))
	var top := 1
	for row in rows:
		top = maxi(top, absi(int(row[1])))
	if rows.is_empty():
		col.add_child(label(Lang.t("Niente da mostrare quest'anno."), 14, UiTheme.INK_FAINT))
	for row in rows:
		col.add_child(bar_line(str(row[0]), int(row[1]), float(absi(int(row[1]))) / float(top), color, name_width))
	return p


static func bar_line(name: String, value: int, share: float, color: Color, name_width: float, icon: Control = null, height: float = 18.0) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	if icon != null:
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(icon)
	var n := label(name, 14)
	n.custom_minimum_size = Vector2(name_width, 0)
	n.clip_text = true
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(n)
	var track := Control.new()
	track.custom_minimum_size = Vector2(120, height)
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	track.tooltip_text = "%s: %s %s" % [name, CampaignUiText.thousands(value), Lang.t("denari")]
	track.draw.connect(func() -> void:
		var w := maxf(2.0, track.size.x * clampf(share, 0.0, 1.0))
		var bar := StyleBoxFlat.new()
		bar.bg_color = color
		bar.corner_radius_top_right = 4
		bar.corner_radius_bottom_right = 4
		bar.anti_aliasing = true
		track.draw_style_box(bar, Rect2(0, 0, w, track.size.y)))
	line.add_child(track)
	var v := num(value, true, 14)
	v.custom_minimum_size = Vector2(74, 0)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(v)
	return line


# --- scheda Riepilogo ----------------------------------------------------------------------------------------------------

static func summary(state: GameState, r: Dictionary, on_province: Callable, on_tab: Callable) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.add_child(tiles(state, r))
	var charts := HBoxContainer.new()
	charts.add_theme_constant_override("separation", 12)
	box.add_child(charts)
	var income_total := int(r["totale"])
	var incoming := [[Lang.t("Agricoltura"), int(r["agricoltura"])], [Lang.t("Commercio"), int(r["commercio"])], [Lang.t("Miniere"), int(r["miniere"])]]
	incoming.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	charts.add_child(bars(Lang.t("Da dove arrivano"), Lang.t("%s denari") % CampaignUiText.thousands(income_total), incoming, BAR_IN))
	var outgoing := outgoing_rows(r)
	var out_total := 0
	for row in outgoing:
		out_total += int(row[1])
	charts.add_child(bars(Lang.t("Dove vanno"), Lang.t("%s denari") % CampaignUiText.thousands(out_total), outgoing, BAR_OUT))
	charts.add_child(balance_card(state, r))
	for c in charts.get_children():
		(c as Control).size_flags_stretch_ratio = 1.0
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	box.add_child(bottom)
	var top := top_provinces(state, r, on_province, on_tab)
	top.size_flags_stretch_ratio = 1.3
	bottom.add_child(top)
	bottom.add_child(sea_trade(r, on_tab))
	return box


## Uscite: le voci del mantenimento previsto e le spese di quest'anno finora, dalla piu' grande.
static func outgoing_rows(r: Dictionary) -> Array:
	var rows: Array = []
	for pair in r.get("mantenimento_voci", []):
		rows.append([str(pair[0]), int(pair[1])])
	var spent: Dictionary = r.get("spese_anno", {})
	for pair in CampaignUiText.SPEND_NAMES:
		var v := int(spent.get(pair[0], 0))
		if v > 0:
			rows.append([Lang.t(str(pair[1])), v])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	return rows


static func tiles(state: GameState, r: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var last: Dictionary = r["anno_scorso"]
	var prev_year := state.year - 1
	var income := int(r["totale"])
	var upkeep := int(r["mantenimento"])
	var in_note := Lang.t("primo anno: nessun confronto")
	var out_note := Lang.t("eserciti, flotte e luoghi")
	var in_color := UiTheme.INK_FAINT
	if last.has("agricoltura"):
		var last_in := int(last.get("agricoltura", 0)) + int(last.get("miniere", 0)) + int(last.get("commercio", 0))
		in_note = compare_note(income, last_in, prev_year)
		in_color = UiTheme.INK_GOOD if income >= last_in else UiTheme.INK_BAD
		if last.has("mantenimento"):
			out_note = compare_note(upkeep, int(last["mantenimento"]), prev_year)
	var spent_now := 0
	for v in (r.get("spese_anno", {}) as Dictionary).values():
		spent_now += maxi(0, int(v))
	if spent_now > 0:
		out_note += " · " + Lang.t("%s già spesi quest'anno") % CampaignUiText.thousands(spent_now)
	var saldo := int(r["saldo"])
	row.add_child(tile(Lang.t("Entrate"), CampaignUiText.thousands(income), in_note, in_color))
	row.add_child(tile(Lang.t("Uscite"), CampaignUiText.thousands(upkeep), out_note, UiTheme.INK_FAINT))
	row.add_child(tile(Lang.t("Saldo previsto"), signed_thousands(saldo), balance_note(r), UiTheme.INK_GOOD if saldo >= 0 else UiTheme.INK_BAD))
	row.add_child(tile(Lang.t("Tesoro"), CampaignUiText.thousands(int(r["tesoro"])), Lang.t("denari disponibili"), UiTheme.INK_FAINT))
	return row


static func signed_thousands(v: int) -> String:
	return ("+" if v > 0 else ("-" if v < 0 else "")) + CampaignUiText.thousands(absi(v))


## «+9% rispetto al 1028» (o «come nel 1028»).
static func compare_note(now: int, before: int, year: int) -> String:
	if before == 0:
		return Lang.t("nessun confronto con il %d") % year
	var pct := roundi(100.0 * float(now - before) / float(absi(before)))
	if pct == 0:
		return Lang.t("come nel %d") % year
	return Lang.t("%s%% rispetto al %d") % [CampaignUiText.signed(pct), year]


static func balance_note(r: Dictionary) -> String:
	var hist: Array = r.get("storico", [])
	var saldo := int(r["saldo"])
	if hist.size() >= 2:
		var best := -(1 << 40)
		for h in hist:
			best = maxi(best, int(h["netto"]))
		if saldo > best:
			return Lang.t("il migliore degli ultimi %d anni") % (hist.size() + 1)
	var last: Dictionary = r["anno_scorso"]
	if last.has("saldo"):
		return Lang.t("saldo reale dell'anno scorso %s") % signed_thousands(int(last["saldo"]))
	if last.has("netto"):
		return Lang.t("netto dell'anno scorso %s") % signed_thousands(int(last["netto"]))
	return Lang.t("primo anno: nessun confronto")


static func balance_card(state: GameState, r: Dictionary) -> PanelContainer:
	var p := card(14)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	p.add_child(col)
	var hist: Array = r.get("storico", [])
	col.add_child(card_head(Lang.t("Saldo, ultimi %d anni") % maxi(hist.size(), 1) if hist.size() > 1 else Lang.t("Saldo degli ultimi anni"),
		label(Lang.t("denari l'anno"), 13, UiTheme.INK_FAINT)))
	if hist.size() < 2:
		var n := label(Lang.t("Il grafico si riempie anno dopo anno: servono almeno due fine anno."), 14, UiTheme.INK_FAINT)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(n)
		if hist.size() == 1:
			col.add_child(label(Lang.t("%d: %s denari") % [int(hist[0]["anno"]), signed_thousands(int(hist[0]["netto"]))], 15, UiTheme.INK, true))
		return p
	col.add_child(line_chart(hist))
	return p


## Grafico a linea del netto annuo (una serie, una scala): griglia leggera, punti, ultimo valore scritto; al passaggio del
## mouse il mirino verticale e il valore dell'anno nel suggerimento.
static func line_chart(hist: Array) -> Control:
	var chart := Control.new()
	chart.custom_minimum_size = Vector2(300, 176)
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart.mouse_filter = Control.MOUSE_FILTER_STOP
	var values: Array[int] = []
	var years: Array[int] = []
	for h in hist:
		values.append(int(h["netto"]))
		years.append(int(h["anno"]))
	var lo := mini(0, int(values.min()))
	var hi := maxi(1, int(values.max()))
	var step := nice_step(float(hi - lo) / 3.0)
	lo = int(floorf(float(lo) / step) * step)
	hi = int(ceilf(float(hi) / step) * step)
	var hover := [-1]
	var plot := func() -> Rect2:
		return Rect2(44, 10, maxf(10.0, chart.size.x - 56), maxf(10.0, chart.size.y - 34))
	var point_at := func(i: int) -> Vector2:
		var r2: Rect2 = plot.call()
		var x := r2.position.x + r2.size.x * (float(i) / float(maxi(1, values.size() - 1)))
		var y := r2.position.y + r2.size.y * (1.0 - float(values[i] - lo) / float(maxi(1, hi - lo)))
		return Vector2(x, y)
	chart.draw.connect(func() -> void:
		var font := chart.get_theme_default_font()
		var r2: Rect2 = plot.call()
		var v := float(lo)
		while v <= float(hi) + 0.5:
			var y := r2.position.y + r2.size.y * (1.0 - (v - float(lo)) / float(maxi(1, hi - lo)))
			chart.draw_line(Vector2(r2.position.x, y), Vector2(r2.end.x, y), Color(0.79, 0.64, 0.36, 0.5 if absf(v) < 0.5 else 0.22), 1.0, true)
			chart.draw_string(font, Vector2(0, y + 4), short_number(int(v)), HORIZONTAL_ALIGNMENT_RIGHT, r2.position.x - 6, 11, KICKER)
			v += step
		var idx := [0, (values.size() - 1) / 3, 2 * (values.size() - 1) / 3, values.size() - 1]
		var done := {}
		for i in idx:
			if done.has(i):
				continue
			done[i] = true
			var px: Vector2 = point_at.call(i)
			chart.draw_string(font, Vector2(px.x - 30, r2.end.y + 18), str(years[i]), HORIZONTAL_ALIGNMENT_CENTER, 60, 11, KICKER)
		if hover[0] >= 0:
			var hp: Vector2 = point_at.call(hover[0])
			chart.draw_line(Vector2(hp.x, r2.position.y), Vector2(hp.x, r2.end.y), Color(0.36, 0.26, 0.14, 0.45), 1.0, true)
		var pts := PackedVector2Array()
		for i in values.size():
			pts.append(point_at.call(i))
		chart.draw_polyline(pts, BAR_IN, 2.0, true)
		for i in values.size():
			var big: bool = i == int(hover[0])
			chart.draw_circle(pts[i], 6.0 if big else 5.0, PAPER, true, -1.0, true)
			chart.draw_circle(pts[i], 4.0 if big else 3.0, BAR_IN, true, -1.0, true)
		var last := pts[pts.size() - 1]
		var bold := UiTheme.bold_font() if UiTheme.bold_font() != null else font
		chart.draw_string(bold, Vector2(last.x - 120, maxf(r2.position.y + 10, last.y - 10)), signed_thousands(values[values.size() - 1]),
			HORIZONTAL_ALIGNMENT_RIGHT, 114, 13, UiTheme.INK))
	chart.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseMotion:
			var best := -1
			var best_d := 1e9
			for i in values.size():
				var d := absf((point_at.call(i) as Vector2).x - (ev as InputEventMouseMotion).position.x)
				if d < best_d:
					best_d = d
					best = i
			if best != hover[0]:
				hover[0] = best
				chart.tooltip_text = Lang.t("%d: %s denari") % [years[best], signed_thousands(values[best])]
				chart.queue_redraw())
	chart.mouse_exited.connect(func() -> void:
		hover[0] = -1
		chart.queue_redraw())
	chart.resized.connect(chart.queue_redraw)
	return chart


## Passo «tondo» della griglia (1, 2, 5 per potenze di dieci).
static func nice_step(raw: float) -> float:
	if raw <= 0.0:
		return 1.0
	var mag := pow(10.0, floorf(log(raw) / log(10.0)))
	for f in [1.0, 2.0, 5.0, 10.0]:
		if raw <= f * mag:
			return f * mag
	return 10.0 * mag


## 12000 → «12k», 950 → «950».
static func short_number(v: int) -> String:
	if absi(v) >= 1000 and v % 1000 == 0:
		return "%dk" % (v / 1000)
	if absi(v) >= 1000:
		return ("%.1fk" % (float(v) / 1000.0)).replace(".", Lang.pick(",", "."))
	return str(v)


static func top_provinces(state: GameState, r: Dictionary, on_province: Callable, on_tab: Callable) -> PanelContainer:
	var p := card(14)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	p.add_child(col)
	var rows: Array = r["righe"]
	col.add_child(card_head(Lang.t("Province più redditizie"), link(Lang.t("Tutte e %d") % rows.size(), func() -> void: on_tab.call("province"))))
	var widths := [26, -1, 90, 100, 150]
	col.add_child(table_row([head_cell("#"), head_cell(Lang.t("Provincia")), head_cell(Lang.t("Rendita") + " ▾", true),
		head_cell(Lang.t("Commercio"), true), head_cell(Lang.t("Lealtà"))], widths, true))
	for i in mini(TOP_PROVINCES, rows.size()):
		var d: Dictionary = rows[i]
		var province := state.province(str(d["provincia"]))
		var risk: Control = loyalty_pill(state, province) if province != null else Control.new()
		if str(d["nota"]) != "":
			risk = pill(str(d["nota"]), BAR_OUT)
		col.add_child(table_row([label(str(i + 1), 15, KICKER), province_link(str(d["nome"]), str(d["provincia"]), on_province, 120),
			num(int(d["totale"])), num(int(d["commercio"])), risk], widths))
	if rows.is_empty():
		col.add_child(label(Lang.t("Nessuna provincia."), 14, UiTheme.INK_FAINT))
	return p


static func sea_trade(r: Dictionary, on_tab: Callable) -> PanelContainer:
	var p := card(14)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	p.add_child(col)
	var ports := CampaignUiEconomy.ports_summary(r)
	col.add_child(card_head(Lang.t("Commercio marittimo"), label(Lang.t("%d porti raggiunti") % ports.size(), 13, UiTheme.INK_FAINT)))
	if ports.is_empty():
		var n := label(Lang.t("Nessun porto straniero raggiunto: servono un porto e una flotta che tenga aperte le rotte."), 14, UiTheme.INK_FAINT)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(n)
		return p
	var top := maxi(1, int(ports[0]["denari"]))
	for i in mini(TOP_PORTS, ports.size()):
		var port: Dictionary = ports[i]
		var shield := UiTheme.shield(str(port["fazione"]), Vector2(20, 24))
		shield.tooltip_text = str(port["fazione_nome"])
		col.add_child(bar_line(str(port["nome"]), int(port["denari"]), float(port["denari"]) / float(top), BAR_SEA, 130, shield, 12))
	var foot := HBoxContainer.new()
	var n2 := label(Lang.t("Ogni porto vale secondo la ricchezza della sua regione."), 13, UiTheme.INK_FAINT)
	foot.add_child(n2)
	foot.add_child(link(Lang.t("Vedi tutti i porti"), func() -> void: on_tab.call("commercio")))
	col.add_child(foot)
	return p


# --- scheda Commercio ----------------------------------------------------------------------------------------------------

static func trade_tab(r: Dictionary, on_province: Callable) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var ports := CampaignUiEconomy.ports_summary(r)
	var left := card(14)
	var lcol := VBoxContainer.new()
	lcol.add_theme_constant_override("separation", 8)
	left.add_child(lcol)
	lcol.add_child(card_head(Lang.t("Porti stranieri raggiunti"), label(Lang.t("%d porti") % ports.size(), 13, UiTheme.INK_FAINT)))
	if ports.is_empty():
		lcol.add_child(label(Lang.t("Nessun porto straniero raggiunto."), 14, UiTheme.INK_FAINT))
	var top := maxi(1, int(ports[0]["denari"])) if not ports.is_empty() else 1
	for port in ports:
		var shield := UiTheme.shield(str(port["fazione"]), Vector2(20, 24))
		shield.tooltip_text = str(port["fazione_nome"])
		var line := bar_line(str(port["nome"]), int(port["denari"]), float(port["denari"]) / float(top), BAR_SEA, 150, shield, 12)
		var who := label(Lang.t("da %d prov.") % int(port["province"]) if int(port["province"]) != 1 else Lang.t("da 1 prov."), 13, UiTheme.INK_FAINT)
		who.custom_minimum_size.x = 80
		who.tooltip_text = Lang.t("Quante tue province raggiungono questo porto")
		line.add_child(who)
		lcol.add_child(line)
	box.add_child(left)
	var right := card(14)
	right.size_flags_stretch_ratio = 1.1
	var rcol := VBoxContainer.new()
	rcol.add_theme_constant_override("separation", 2)
	right.add_child(rcol)
	rcol.add_child(card_head(Lang.t("Commercio per provincia"), label(Lang.t("denari l'anno"), 13, UiTheme.INK_FAINT)))
	var widths := [-1, 70, 70, 70, 100, 80]
	rcol.add_child(table_row([head_cell(Lang.t("Provincia")), head_cell(Lang.t("Locale"), true), head_cell(Lang.t("Via mare"), true),
		head_cell(Lang.t("Via terra"), true), head_cell(Lang.t("Importazioni"), true), head_cell(Lang.t("Totale"), true)], widths, true))
	var rows: Array = (r["righe"] as Array).duplicate()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["commercio"]) > int(b["commercio"]))
	for d in rows:
		rcol.add_child(table_row([province_link(str(d["nome"]), str(d["provincia"]), on_province, 120),
			num(int(d["commercio_locale"])), num(int(d["commercio_marittimo"])), num(int(d.get("commercio_terrestre", 0))),
			num(int(d["importazioni"])), num(int(d["commercio"]), true)], widths))
	# 13/12/2026: rotte commerciali che toccano le proprie province
	var trade_routes: Array = r.get("rotte_commerciali", [])
	if not trade_routes.is_empty():
		rcol.add_child(card_head(Lang.t("Rotte commerciali"), label(Lang.t("transito l'anno"), 13, UiTheme.INK_FAINT)))
		var words := {"attiva": Lang.t("attiva"), "apogeo": Lang.t("apogeo"), "chiusa": Lang.t("chiusa")}
		for tr in trade_routes:
			var risky := str(tr["stato"]) == "a rischio"
			var word := Lang.t("a rischio (-%d%%)") % int(tr.get("rischio", 0)) if risky else str(words.get(str(tr["stato"]), str(tr["stato"])))
			rcol.add_child(label(Lang.t("%s · tappe tue %d su %d · %s · %d") % [str(tr["nome"]), int(tr["tappe_proprie"]), int(tr["tappe"]),
				word, int(tr["transito"])], 14, UiTheme.INK_BAD if risky else UiTheme.INK))
			# 18/12/2026: fiducia dei mercanti e patti con i carovanieri (RouteRequests)
			var extra := Lang.t("fiducia dei mercanti %d su 100") % int(tr.get("fiducia", 50))
			for pact in tr.get("patti", []):
				extra += " · " + ((Lang.t("caccia ai predoni fino al %d") if str(pact["tipo"]) == "caccia" else Lang.t("scorta fino al %d")) % int(pact["fino_a"]))
			rcol.add_child(label("    " + extra, 13, UiTheme.INK_FAINT))
	box.add_child(right)
	return box


# --- scheda Tasse --------------------------------------------------------------------------------------------------------

static func tax_tab(state: GameState, r: Dictionary, on_province: Callable, on_tax: Callable) -> Control:
	var p := card(14)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	p.add_child(col)
	col.add_child(card_head(Lang.t("Tasse e lealtà"), label(Lang.t("la tassa pesa sull'agricoltura e, subito, sulla lealtà"), 13, UiTheme.INK_FAINT)))
	var widths := [-1, 330, 110, 170, 220]
	col.add_child(table_row([head_cell(Lang.t("Provincia")), head_cell(Lang.t("Tassa")), head_cell(Lang.t("Agricoltura"), true),
		head_cell(Lang.t("Lealtà")), head_cell(Lang.t("Rivolta a fine anno"))], widths, true))
	var rows: Array = (r["righe"] as Array).duplicate()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["nome"]) < str(b["nome"]))
	for d in rows:
		var province := state.province(str(d["provincia"]))
		if province == null:
			continue
		var options := OptionButton.new()
		options.focus_mode = Control.FOCUS_NONE
		options.tooltip_text = Lang.t("Il livello di tassa modifica il reddito agricolo della provincia e, subito, la sua lealtà.")
		for level in range(state.rules.tax_multipliers.size()):
			options.add_item(CampaignUiText.tax_option_text(state, level), level)
		options.select(clampi(province.tax_level, 0, options.item_count - 1))
		var rid := str(d["provincia"])
		options.item_selected.connect(func(index: int) -> void: on_tax.call(rid, index))
		var st := CampaignUiText.loyalty_status(state, province)
		var risk := label(CampaignUiText.percent_text(float(st["rischio"])) if float(st["rischio"]) > 0.0 else Lang.t("nessun rischio"), 14,
			UiTheme.INK_BAD if float(st["rischio"]) > 0.0 else UiTheme.INK_FAINT)
		risk.tooltip_text = str(st["tendenza"])
		col.add_child(table_row([province_link(str(d["nome"]), rid, on_province, 120), options, num(int(d["agricoltura"])),
			loyalty_pill(state, province), risk], widths))
	return p


# --- scheda Province -----------------------------------------------------------------------------------------------------

## Tutte le province con le voci del reddito previsto, la tassa e la lealta'; «▸ N porti» apre sotto la riga i porti
## stranieri raggiunti da quella provincia (dal piu' redditizio). In fondo la riga dei totali e la regola del calcolo.
static func province_tab(state: GameState, r: Dictionary, open_id: String, on_province: Callable, on_toggle: Callable) -> Control:
	var p := card(14)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	p.add_child(col)
	var rows: Array = r["righe"]
	col.add_child(card_head(Lang.t("Proventi delle province"), label(Lang.t("%d province · denari previsti quest'anno") % rows.size(), 13, UiTheme.INK_FAINT)))
	var widths := [-1, 100, 90, 100, 100, 110, 170, 140]
	col.add_child(table_row([head_cell(Lang.t("Provincia")), head_cell(Lang.t("Agricoltura"), true), head_cell(Lang.t("Miniere"), true),
		head_cell(Lang.t("Commercio"), true), head_cell(Lang.t("Totale") + " ▾", true), head_cell(Lang.t("Tassa")),
		head_cell(Lang.t("Lealtà")), head_cell(Lang.t("Rotte via mare"))], widths, true))
	for d in rows:
		var rid := str(d["provincia"])
		var province := state.province(rid)
		var loyal: Control = loyalty_pill(state, province) if province != null else Control.new()
		var extra: Control = Control.new()
		var ports: Array = d.get("porti", [])
		if str(d["nota"]) != "":
			loyal = pill(str(d["nota"]), BAR_OUT)
		elif not ports.is_empty():
			var open := open_id == rid
			var t := link("%s %d %s" % ["▾" if open else "▸", ports.size(), Lang.t("porto") if ports.size() == 1 else Lang.t("porti")],
				func() -> void: on_toggle.call(rid))
			t.alignment = HORIZONTAL_ALIGNMENT_LEFT
			t.add_theme_color_override("font_color", BAR_SEA)
			t.add_theme_font_size_override("font_size", 14)
			t.tooltip_text = Lang.t("Porti stranieri raggiunti dalle flotte e quanto rende ciascuno")
			extra = t
		col.add_child(table_row([province_link(str(d["nome"]), rid, on_province, 120), num(int(d["agricoltura"])), num(int(d["miniere"])),
			num(int(d["commercio"])), num(int(d["totale"]), true), label(str(d["tassa"]), 15), loyal, extra], widths))
		if open_id == rid and not ports.is_empty():
			col.add_child(ports_detail(d))
	col.add_child(table_row([label(Lang.t("Totale"), 15, UiTheme.INK, true), num(int(r["agricoltura"]), true), num(int(r["miniere"]), true),
		num(int(r["commercio"]), true), num(int(r["totale"]), true), Control.new(), Control.new(), Control.new()], widths, true))
	var hint := label(Lang.t("Il reddito si calcola a fine anno con le stesse regole: le province assediate o con eserciti nemici non rendono nulla; la tassa vale per l'agricoltura."), 13, UiTheme.INK_FAINT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hint)
	return p


## Porti di una provincia, sotto la sua riga: le tre parti del commercio e le barre dei porti (al massimo 12).
static func ports_detail(d: Dictionary) -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 24)
	m.add_theme_constant_override("margin_top", 4)
	m.add_theme_constant_override("margin_bottom", 8)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	m.add_child(col)
	col.add_child(label(Lang.t("Commercio di %s: locale %d · via mare %d · importazioni %d") % [str(d["nome"]), int(d["commercio_locale"]),
		int(d["commercio_marittimo"]), int(d["importazioni"])], 14, UiTheme.INK_FAINT))
	var ports: Array = d.get("porti", [])
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 6)
	col.add_child(grid)
	var top := maxi(1, int(ports[0]["denari"])) if not ports.is_empty() else 1
	for i in mini(12, ports.size()):
		var port: Dictionary = ports[i]
		var shield := UiTheme.shield(str(port["fazione"]), Vector2(16, 19))
		shield.tooltip_text = "%s · %s" % [str(port["fazione_nome"]), str(port["ricchezza"])]
		var line := bar_line(str(port["nome"]), int(port["denari"]), float(port["denari"]) / float(top), BAR_SEA, 130, shield, 10)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(line)
	if ports.size() > 12:
		col.add_child(label(Lang.t("e altri %d porti") % (ports.size() - 12), 13, UiTheme.INK_FAINT))
	return m
