class_name BattleTableView
extends Control
## Tavola di guerra (ADR-177), fedele alle bozze del canvas «Tavola di guerra»: «2 · Schieramento», «3 · Svolgimento»,
## «4 · Assedio» e «5 · Ritirata». Scena sul tavolo dipinto: targa in alto, foglio sinistro (comandante, armate, vassoio
## delle carte o preparazione dell'assalto; durante lo svolgimento i comandanti e i rinforzi), il campo con la griglia
## (ali e centro, terreno, carte con scudo attacco-difesa, uomini e pennant dell'armata), foglio destro (forza stimata con
## battaglie simulate, consigli del generale; durante lo svolgimento tenuta delle armate e cronaca) e i pulsanti.
## Lo svolgimento avanza un passo di `TacticalBattle.step` alla volta, cosi' tra un passo e l'altro si puo' suonare la
## ritirata (finestra con costi, retroguardia e probabilita' se si continua). Alla fine emette `finished` con la
## battaglia gia' combattuta, che il chiamante applica con `WarProcessor.resolve_pending`.
## Misure della bozza a 1600x900, scalate a `_s` secondo la finestra.

signal finished(battle: TacticalBattle)
signal auto_requested()
signal withdraw_requested()

const IMG_DIR := "res://assets/ui/tavola/"
const PLAYER_COLOR := Color("2a4f9a")
const ENEMY_COLOR := Color("2f6b3a")
const PLAYER_TEXT := Color("9cc0ec")   ## testi della propria parte sui pannelli scuri
const ENEMY_TEXT := Color("a3d48c")
const DESIGN := Vector2(1600, 900)
const STEP_SECONDS := 1.1
const SCOUT_STARS := 4          ## stelle del comandante per vedere anche la riserva nemica
const SAMPLES := 40             ## battaglie simulate per la forza stimata
const WING := 2                 ## colonne di ogni ala
## Veste Galleria (richiesta di Federico del 10/12/2026, canvas «Tavola di guerra in veste Galleria»): i fogli di pergamena
## diventano pannelli scuri con il filo d'oro e il fondo sfocato del tavolo; gli inchiostri sono chiari. Sul campo dipinto
## (pergamena) restano gli inchiostri scuri FIELD_*.
const INK := Color("efe3c4")
const FAINT := Color("bfae88")
const PAPER := Color("1d150e")
const PAPER_LIGHT := Color("f6ead0")
const PAPER_LINE := Color(0.79, 0.64, 0.36, 0.28)
const NOTE_BG := Color(1.0, 0.925, 0.745, 0.05)
const VEIL := Color(1.0, 0.925, 0.745, 0.06)       ## fondo velato di riquadri e righe (.box della Galleria)
const VEIL_LINE := Color(0.79, 0.64, 0.36, 0.35)
const CARD_BG := Color("1a130c")
const CARD_EDGE := Color("c9a35c")
const FIELD_INK := Color("2e2013")
const FIELD_FAINT := Color("6b5638")
const BRASS := Color("a9843f")
const EDGE := Color("4a2f17")
const GOLD := Color("e3c06f")
const GOLD_TEXT := Color("f0dca8")
const DARK := Color("3a2a1a")
const RED := Color("e8826c")
const BADGE_RED := Color("b5533f")
const WINE := Color("5c1a10")
const STAR := Color("e3c06f")
const GREEN_GOOD := Color("2f5d23")
const OCHRE := Color("a5781f")
const PLAQUE_FAINT := Color("c3b08a")
const CASTLE_NAMES := ["Forte", "Mastio", "Castello", "Cittadella", "Fortezza"]
const TRAY_ROWS := 2            ## file di tessere che il vassoio chiede da solo; le altre scorrono
const SCROLL_BAR := 12          ## larghezza lasciata alla barra di scorrimento del vassoio

var _state: GameState
var _pending: PendingBattle
var _battle: TacticalBattle
var _player := ""
var _enemy := ""
var _side := 0                  ## lato del giocatore nella battaglia (0 attaccante, 1 difensore)
var _placement := {}            ## chiave -> [fila, colonna] per le unita' del giocatore
var _selected := ""             ## chiave della carta scelta
var _tab := 1                   ## armata mostrata nel vassoio (numero)
var _left_tab := 0              ## assalto: 0 = truppe, 1 = preparazione
var _scout := false
var _playing := false
var _ended := false
var _paused := false
var _stop_each_phase := false
var _speed := 1.0
var _estimate := -1.0
var _tick := 0
var _group: Array = []          ## eventi dell'ultimo passo
var _routed_at := {}            ## chiave -> passo in cui e' andata in rotta (si vede ancora quel passo, poi lascia la tavola)
var _entered_at := {}           ## chiave -> passo in cui e' entrata come rinforzo
var _flanked: Dictionary = {}   ## chiavi che hanno colpito di fianco nell'ultimo passo
var _flank_told := {}
var _clash_cols := {}
var _phase := ""
var _turn := 0
var _log: Array = []            ## [fase, testo]
var _wall_men0 := [0, 0, 0]
var _losses := {}               ## chiave -> uomini persi nell'ultimo passo (lampo rosso e numero sulla carta, 02/12/2026)
var _rear_on := false
var _rear_key := ""
var _modal_odds := 0.5

var _s := 1.0
var _cell := Vector2(70, 64)
var _caps_font: FontVariation
var _timer: Timer
var _est_timer: Timer
var _bg: TextureRect
var _frame: Control
var _plaque: PanelContainer
var _left_sheet: PanelContainer
var _board_holder: PanelContainer
var _siege_field_w := 0.0
var _siege_field_h := 0.0
var _right_sheet: PanelContainer
var _footer: HBoxContainer
var _modal: Control


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(_on_tick)
	add_child(_timer)
	_est_timer = Timer.new()
	_est_timer.one_shot = true
	_est_timer.timeout.connect(_on_estimate)
	add_child(_est_timer)


## Apre la tavola per la battaglia `battle` (gia' schierata in automatico da entrambe le parti, `WarProcessor.prepare_table`).
func open(state: GameState, player_id: String, pending: PendingBattle, battle: TacticalBattle) -> void:
	_state = state
	_pending = pending
	_battle = battle
	_player = SimUtil.norm(player_id)
	_side = 0 if _player == pending.attacker_faction else 1
	_enemy = pending.defender_faction if _side == 0 else pending.attacker_faction
	_placement = battle.placement_of(_side)
	_selected = ""
	_tab = 1
	_left_tab = 0
	_playing = false
	_ended = false
	_paused = false
	_speed = 1.0
	_tick = 0
	_group = []
	_routed_at.clear()
	_entered_at.clear()
	_flanked.clear()
	_flank_told.clear()
	_clash_cols.clear()
	_log.clear()
	_phase = ""
	_stop_each_phase = true   # bozza 3: «la battaglia si ferma a ogni fase»
	_scout = false
	for a in pending.armies_of(_player):
		if Combat.command_stars(state, a) >= SCOUT_STARS:
			_scout = true
	_build()
	visible = true
	_refresh()
	_schedule_estimate()


func is_playing() -> bool:
	return _playing


## Vero durante un assalto (mura sulla tavola).
func _is_siege() -> bool:
	return _battle != null and _battle.siege


# --- costruzione --------------------------------------------------------------------------------


func _build() -> void:
	for c in get_children():
		if c != _timer and c != _est_timer:
			remove_child(c)
			c.queue_free()
	_modal = null
	var vp := get_viewport_rect().size if is_inside_tree() else DESIGN
	_s = clampf(minf(vp.x / DESIGN.x, vp.y / DESIGN.y), 0.6, 2.0)
	_caps_font = FontVariation.new()
	_caps_font.base_font = get_theme_font("font", "Label")
	_caps_font.spacing_glyph = 1
	_bg = TextureRect.new()
	_bg.texture = _img("tavolo")
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	var vignette := TextureRect.new()   # radial-gradient della bozza: bordi scuri
	var g := GradientTexture2D.new()
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(1.0, 1.0)
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0))
	grad.set_color(1, Color(0, 0, 0, 0.7))
	grad.set_offset(0, 0.45)
	g.gradient = grad
	vignette.texture = g
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", _p(24))
	margin.add_theme_constant_override("margin_right", _p(24))
	margin.add_theme_constant_override("margin_top", _p(18))
	margin.add_theme_constant_override("margin_bottom", _p(18))
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", _p(14))
	margin.add_child(root)
	_plaque = PanelContainer.new()
	_plaque.add_theme_stylebox_override("panel", _galleria(0, false))
	root.add_child(_plaque)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", _p(18))
	root.add_child(body)
	_left_sheet = _sheet()
	body.add_child(_left_sheet)
	_board_holder = PanelContainer.new()
	_board_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_holder.add_theme_stylebox_override("panel", _board_frame(10))
	body.add_child(_board_holder)
	_right_sheet = _sheet()
	body.add_child(_right_sheet)
	_footer = HBoxContainer.new()
	_footer.add_theme_constant_override("separation", _p(12))
	root.add_child(_footer)


func _refresh() -> void:
	if _battle == null:
		return
	_cell = _cell_size()
	_refresh_plaque()
	_refresh_left()
	_refresh_board()
	_refresh_right()
	_refresh_footer()


## Caselle: 9 colonne 86x70, 11 colonne 70x64, 13 colonne 58x56 (bozza: 11 colonne, 64 di altezza); l'assalto 58 di altezza.
func _cell_size() -> Vector2:
	var c := _battle.columns
	var size := Vector2(86, 70) if c <= 9 else (Vector2(70, 64) if c <= 11 else Vector2(58, 56))
	if _is_siege():
		size.y = 56
	return Vector2(_p(size.x), _p(size.y))


# --- targa --------------------------------------------------------------------------------------


func _refresh_plaque() -> void:
	_clear(_plaque)
	var place := WarProcessor.region_label(_state, _pending.region_id())
	if _playing:
		_plaque.size_flags_horizontal = Control.SIZE_FILL
		var row := _hbox(26)
		_plaque.add_child(_pad(row, 24, 10))
		var title := Lang.t("Assalto a %s") % place if _is_siege() else Lang.t("Battaglia a %s") % place
		row.add_child(_text(title, 28, PAPER_LIGHT, "title"))
		var phases := _hbox(8)
		phases.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(phases)
		var names := [Lang.t("Tiro"), Lang.t("Carica"), Lang.t("Mischia"), Lang.t("Aggiramento"), Lang.t("Inseguimento")]
		var now := _phase_index()
		for i in names.size():
			var box := _vbox(5)
			box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var bar := Panel.new()
			bar.custom_minimum_size.y = _p(6)
			var col := BRASS if i < now else (GOLD if i == now else Color(0.94, 0.86, 0.66, 0.2))
			bar.add_theme_stylebox_override("panel", _sb(col, Color(0, 0, 0, 0), 0, 3))
			box.add_child(bar)
			box.add_child(_text("%d · %s" % [i + 1, names[i]], 14, PAPER_LIGHT if i == now else PLAQUE_FAINT, "bold" if i == now else ""))
			phases.add_child(box)
		row.add_child(_text(_status_text(), 14, PLAQUE_FAINT))
		return
	if _is_siege():
		_plaque.size_flags_horizontal = Control.SIZE_FILL
		var row := _hbox(20)
		_plaque.add_child(_pad(row, 24, 10))
		var heads := _vbox(0)
		heads.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heads.add_child(_text(Lang.t("Assalto al castello di %s") % place, 28, PAPER_LIGHT, "title"))
		heads.add_child(_text(_subtitle(), 13, PLAQUE_FAINT))
		row.add_child(heads)
		var tier := clampi(_state.rules.combat.castle_tier(_pending.castle_level), 0, CASTLE_NAMES.size() - 1)
		var left := _starve_left()
		var stats := [[Lang.t(CASTLE_NAMES[tier]), Lang.t("grado %d di %d") % [tier + 1, CASTLE_NAMES.size()]],
			["×%s" % _num(_pending.defender_mult), Lang.t("difesa sulle mura")],
			[Lang.t("1 anno") if left == 1 else Lang.t("%d anni") % left, Lang.t("alla resa per fame")]]
		for st in stats:
			var line := _hbox(6)
			var big := _text(str(st[0]), 20, PAPER_LIGHT, "bold")
			line.add_child(big)
			var small := _text(str(st[1]), 13, PLAQUE_FAINT)
			small.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.add_child(small)
			row.add_child(line)
		return
	_plaque.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var row := _hbox(22)
	_plaque.add_child(_pad(row, 26, 8))
	row.add_child(_shield(_player))
	var heads := _vbox(0)
	var title := _text(Lang.t("Schierate l'esercito"), 28, PAPER_LIGHT, "title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heads.add_child(title)
	var sub := _text(_subtitle(), 13, PLAQUE_FAINT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heads.add_child(sub)
	row.add_child(heads)
	row.add_child(_shield(_enemy))


func _subtitle() -> String:
	var mine := _pending.armies_of(_player).size()
	var theirs := _pending.enemies_of(_player).size()
	var parts := PackedStringArray([WarProcessor.region_label(_state, _pending.region_id()), "AD %d" % _state.year,
		"%s: %s" % [FactionStyle.name_of(_player), _armies_text(mine)], "%s: %s" % [FactionStyle.name_of(_enemy), _armies_text(theirs)]])
	if _is_siege():
		var years := _pending.siege.years if _pending.siege != null else 0
		parts.append(Lang.t("primo anno di assedio") if years <= 0 else Lang.t("assedio da %d anni") % years if years > 1 else Lang.t("assedio da un anno"))
	else:
		parts.append(Lang.t("colonne: %d") % _battle.columns)
	return " · ".join(parts)


static func _armies_text(n: int) -> String:
	return Lang.t("1 armata") if n == 1 else Lang.t("%d armate") % n


func _starve_left() -> int:
	if _pending.siege == null:
		return 0
	var total := _state.rules.combat.starve_after(_pending.castle_level) + LegendarySites.region_int(_state, _pending.region_id(), "anni_assedio")
	return maxi(1, total - _pending.siege.years)


## Fase della targa: 0 tiro, 1 carica, 2 mischia, 3 aggiramento (colpi di fianco nel passo), 4 inseguimento (o fine).
func _phase_index() -> int:
	if _ended or _phase == TacticalBattle.PHASE_PURSUIT:
		return 4
	match _phase:
		TacticalBattle.PHASE_CHARGE:
			return 1
		TacticalBattle.PHASE_MELEE:
			return 3 if not _flanked.is_empty() else 2
	return 0


func _status_text() -> String:
	if _ended:
		if _battle.retreated_side == _side:
			return Lang.t("Ritirata")
		return Lang.t("Vittoria") if _battle.winner_side == _side else Lang.t("Sconfitta")
	if _phase == "":
		return Lang.t("Le armate si schierano")
	return _phase_name(_phase, _turn)


# --- foglio sinistro ----------------------------------------------------------------------------


func _refresh_left() -> void:
	_clear(_left_sheet)
	_left_sheet.custom_minimum_size.x = _p(290 if not _playing else 270)
	var box := _vbox(10)
	_left_sheet.add_child(_scrolled(box))
	if _playing:
		_left_play(box)
		return
	box.add_child(_commander_header())
	if _is_siege() and _side == 0:
		var seg := GridContainer.new()
		seg.columns = 2
		seg.add_theme_constant_override("h_separation", _p(6))
		seg.add_child(_chip(Lang.t("Truppe"), _left_tab == 0, func() -> void:
			_left_tab = 0
			_refresh_left(), 38, 14))
		seg.add_child(_chip(Lang.t("Preparazione"), _left_tab == 1, func() -> void:
			_left_tab = 1
			_refresh_left(), 38, 14))
		box.add_child(seg)
		if _left_tab == 1:
			_left_siege_prep(box)
			return
	var tabs := GridContainer.new()
	tabs.columns = 2
	tabs.add_theme_constant_override("h_separation", _p(6))
	tabs.add_theme_constant_override("v_separation", _p(6))
	var armies := _pending.armies_of(_player)
	for n in armies.size():
		var left := 0
		for u in _battle.side_units(_side):
			if u.army_number == n + 1 and not _placement.has(u.key()):
				left += 1
		var who := _state.commander_of(armies[n].id)
		var name := who.full_name() if who != null else CampaignUiText.army_title(armies[n])
		var number := n + 1
		var tab := _chip("%s · %s\n%s" % [CampaignUiBattle.roman(number), name, Lang.t("%d da schierare") % left], _tab == number, func() -> void:
			_tab = number
			_selected = ""
			_refresh(), 52, 13)
		tab.clip_text = true
		tabs.add_child(tab)
	box.add_child(tabs)
	box.add_child(_text(Lang.t("Scegliete una tessera, poi una casella delle vostre tre file. Clic su una tessera schierata per riprenderla. Ogni generale rafforza solo la propria armata."), 13, FAINT, "", true))
	var tray := GridContainer.new()
	tray.columns = 4
	tray.add_theme_constant_override("h_separation", _p(7))
	tray.add_theme_constant_override("v_separation", _p(7))
	# spazio per la barra di scorrimento: con un'armata piena il vassoio scorre (04/12/2026, «spinge in basso i pulsanti»)
	var card_w := (_p(290) - 2 * _p(14) - 3 * _p(7) - _p(SCROLL_BAR)) / 4
	var in_tray := 0
	for u in _battle.side_units(_side):
		if u.army_number != _tab or _placement.has(u.key()):
			continue
		var key := u.key()
		var card := _card(u, PLAYER_COLOR, Vector2(card_w, _p(60)), {"selected": key == _selected, "click": func() -> void:
			_selected = "" if _selected == key else key
			_refresh()})
		card.tooltip_text = _unit_label(u)
		tray.add_child(card)
		in_tray += 1
	# il vassoio prende lo spazio libero del foglio e scorre se le tessere non ci stanno; da solo ne chiede al massimo
	# TRAY_ROWS file, cosi' il foglio non allunga piu' la pagina oltre lo schermo
	var tray_scroll := _scrolled(tray)
	tray_scroll.name = "Vassoio"
	var rows := ceili(in_tray / 4.0)
	var shown_rows := mini(rows, TRAY_ROWS)
	tray_scroll.custom_minimum_size.y = shown_rows * _p(60) + maxi(0, shown_rows - 1) * _p(7)
	box.add_child(tray_scroll)
	var chosen := _unit_by_key(_selected)
	box.add_child(_text(Lang.t("Scelta: %s") % _unit_label(chosen) if chosen != null else "", 14, GOLD, "bold", true))
	var total := _battle.rules.rows * _battle.columns
	box.add_child(_note(Lang.t("Fino a %d tessere per parte su %d colonne. Le unità in più restano [b]rinforzi[/b] ed entrano dalla fase di mischia nelle caselle libere della riserva.") % [total, _battle.columns]))


func _commander_header() -> Control:
	var row := _hbox(10)
	var armies := _pending.armies_of(_player)
	var best: Army = null
	var best_stars := -1
	for a in armies:
		var st := Combat.command_stars(_state, a)
		if st > best_stars:
			best_stars = st
			best = a
	var who: Character = _state.commander_of(best.id) if best != null else null
	row.add_child(_portrait(who, Vector2(66, 92)))
	var col := _vbox(0)
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_child(_caps(Lang.t("Comanda la battaglia")))
	col.add_child(_text(who.full_name() if who != null else FactionStyle.name_of(_player), 20, Color("f6e2b0"), "title", true))
	col.add_child(_text(CampaignUiBattle.stars_text(maxi(0, best_stars)), 15, STAR))
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	return row


func _left_siege_prep(box: VBoxContainer) -> void:
	box.add_child(_caps(Lang.t("Preparazione dell'assalto")))
	box.add_child(_text(Lang.t("Bersaglio delle macchine"), 15, INK, "bold"))
	var targets := GridContainer.new()
	targets.columns = 3
	targets.add_theme_constant_override("h_separation", _p(6))
	var names := [Lang.t("Muro ovest"), Lang.t("Porta"), Lang.t("Muro est")]
	for i in 3:
		var idx := i
		targets.add_child(_chip(names[i], _battle.siege_target == i, func() -> void:
			_battle.siege_target = idx
			_after_siege_option(), 38, 13))
	box.add_child(targets)
	var machines := 0
	for u in _battle.side_units(0):
		if u.kind == TacticalUnit.KIND_ARTILLERY:
			machines += 1
	if machines > 0:
		box.add_child(_text(Lang.t("Le vostre %d macchine tirano sul tratto scelto con forza ×%s: chi lo difende cade prima.") % [machines, _num(_battle.rules.siege_artillery)], 13, FAINT, "", true))
	else:
		box.add_child(_text(Lang.t("Non avete macchine d'assedio: le mura si prendono con le scale e con l'ariete."), 13, FAINT, "", true))
	box.add_child(_rule())
	box.add_child(_text(Lang.t("Come si sale"), 15, INK, "bold"))
	var years := _pending.siege.years if _pending.siege != null else 0
	box.add_child(_check(Lang.t("Scale"), Lang.t("Tutti salgono subito, ma al %d%% della forza; senza scale si combatte al %d%%.") % [int(roundf(_battle.rules.siege_ladders * 100.0)), int(roundf(_battle.rules.siege_no_ladders * 100.0))], _battle.ladders, true, func(on: bool) -> void:
		_battle.ladders = on
		_after_siege_option()))
	box.add_child(_check(Lang.t("Ariete alla porta"), Lang.t("+%d%% contro chi difende la porta.") % int(roundf((_battle.rules.siege_ram - 1.0) * 100.0)), _battle.ram, true, func(on: bool) -> void:
		_battle.ram = on
		_after_siege_option()))
	box.add_child(_check(Lang.t("Mina sotto il muro"), Lang.t("Dopo un anno di assedio: +%d%% nel tratto scelto, ma salta la prima salva.") % int(roundf((_battle.rules.siege_mine - 1.0) * 100.0)) if years >= 1 else Lang.t("Serve almeno un anno di assedio per scavarla."), _battle.mine and years >= 1, years >= 1, func(on: bool) -> void:
		_battle.mine = on
		_after_siege_option()))
	box.add_child(_spacer())
	box.add_child(_text(Lang.t("La cavalleria non carica le mura e all'assalto combatte a ×%s: tenetela in riserva.") % _num(_battle.rules.siege_cavalry), 13, FAINT, "", true))


func _after_siege_option() -> void:
	_refresh()
	_schedule_estimate()


func _left_play(box: VBoxContainer) -> void:
	box.add_child(_caps(Lang.t("Ordini tra le fasi")))
	var who := _supreme_commander()
	var name := who.forename if who != null and who.forename != "" else FactionStyle.name_of(_player)
	var budget := _battle.order_budget(_side)
	var left := _battle.orders_left(_side)
	box.add_child(_rich(Lang.t("Facoltativi: valgono dalla prossima mischia finché non li cambiate. %s (%d stelle) dà %d ordini per passo; [b]ne restano %d[/b].") % [name, _battle.command_stars[_side], budget, left], 13))
	var labels := {TacticalBattle.ORDER_HOLD: Lang.t("Tieni"), TacticalBattle.ORDER_ADVANCE: Lang.t("Avanza"), TacticalBattle.ORDER_FLANK: Lang.t("Aggira"),
		TacticalBattle.ORDER_SUPPORT: Lang.t("Rinforza"), TacticalBattle.ORDER_WITHDRAW: Lang.t("Ripiega")}
	var wing_names := {"sinistra": Lang.t("Ala sinistra"), "centro": Lang.t("Centro"), "destra": Lang.t("Ala destra")}
	for wing in TacticalBattle.WINGS:
		var group := _vbox(6)
		group.add_child(_text(str(wing_names[wing]), 15, INK, "bold"))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", _p(6))
		grid.add_theme_constant_override("v_separation", _p(6))
		var current := _battle.order_of_wing(_side, wing)
		for order in TacticalBattle.orders_for(wing):
			if _is_siege() and order == TacticalBattle.ORDER_FLANK:
				continue   # sotto le mura la cavalleria non aggira (TacticalBattle._melee)
			var w: String = wing
			var o: String = order
			var chip := _chip(str(labels[order]), order == current, func() -> void: _on_order(w, o), 34, 13)
			chip.disabled = _ended or (order != current and left <= 0)
			grid.add_child(chip)
		group.add_child(grid)
		box.add_child(group)
	box.add_child(_check(Lang.t("Fermati a ogni fase"), Lang.t("La battaglia si ferma quando cambia fase: potete dare ordini o suonare la ritirata."), _stop_each_phase, true, func(on: bool) -> void:
		_stop_each_phase = on))
	box.add_child(_spacer())
	box.add_child(_note(_reinforcement_note()))


func _supreme_commander() -> Character:
	var best: Character = null
	var best_stars := -1
	for a in _pending.armies_of(_player):
		var st := Combat.command_stars(_state, a)
		if st > best_stars:
			best_stars = st
			best = _state.commander_of(a.id)
	return best


func _on_order(wing: String, order: String) -> void:
	if not _playing or _ended:
		return
	var before := _battle.order_of_wing(_side, wing)
	if before == order:
		return
	if _battle.give_order(_side, wing, order):
		_log.append([Lang.t("Ordine"), Lang.t("%s: %s.") % [_wing_label(wing), _order_label(order).to_lower()]])
	_refresh_left()
	_refresh_right()


func _wing_label(wing: String) -> String:
	match wing:
		"sinistra":
			return Lang.t("Ala sinistra")
		"destra":
			return Lang.t("Ala destra")
	return Lang.t("Centro")


func _order_label(order: String) -> String:
	match order:
		TacticalBattle.ORDER_ADVANCE:
			return Lang.t("Avanza")
		TacticalBattle.ORDER_FLANK:
			return Lang.t("Aggira")
		TacticalBattle.ORDER_SUPPORT:
			return Lang.t("Rinforza")
		TacticalBattle.ORDER_WITHDRAW:
			return Lang.t("Ripiega")
	return Lang.t("Tieni")


func _reinforcement_note() -> String:
	var arrived := [0, 0]
	for e in _group:
		if (e as Dictionary).has("rinforzo"):
			arrived[int(e["lato"])] += 1
	if arrived[1 - _side] > 0:
		return Lang.t("[b]Rinforzi %s[/b]: %d tessere entrano ora in riserva.") % [FactionStyle.name_of(_enemy), arrived[1 - _side]]
	if arrived[_side] > 0:
		return Lang.t("[b]I vostri rinforzi[/b]: %d tessere entrano ora in riserva.") % arrived[_side]
	var waiting := [0, 0]
	for u in _battle.units:
		if u.row < 0 and not u.routed and u.men > 0:
			waiting[u.side] += 1
	if waiting[0] + waiting[1] == 0:
		return Lang.t("Tutte le unità sono sulla tavola: nessun rinforzo in attesa.")
	return Lang.t("[b]Rinforzi in attesa[/b]: %d vostre tessere e %d nemiche entrano dalla mischia nelle caselle libere della riserva.") % [waiting[_side], waiting[1 - _side]]


# --- tavola -------------------------------------------------------------------------------------


func _refresh_board() -> void:
	_clear(_board_holder)
	# nell'assedio il campo va a filo della cornice d'ottone, cosi' il castello tocca il bordo alto della plancia
	var frame := _board_frame(1 if _is_siege() else 10)
	_board_holder.add_theme_stylebox_override("panel", frame)
	if _is_siege():
		_siege_board()
	else:
		_field_board()
	_losses.clear()   # il lampo dei colpi si vede una volta sola, non a ogni ridisegno (ordini, pausa)


func _field_board() -> void:
	var field := PanelContainer.new()
	var tex := StyleBoxTexture.new()
	var region := _state.campaign.region(_pending.region_id())
	tex.texture = _field_texture()
	tex.set_content_margin_all(_p(10))
	tex.content_margin_top = _p(8)
	field.add_theme_stylebox_override("panel", tex)
	_board_holder.add_child(field)
	var center := CenterContainer.new()
	field.add_child(center)
	var col := _vbox(4)
	center.add_child(col)
	var gap := _p(4)
	var label_w := _p(60) if not _playing else 0
	if not _playing:   # ali e centro
		var head := _hbox(4)
		var lead := Control.new()
		lead.custom_minimum_size.x = label_w
		head.add_child(lead)
		var groups := [[Lang.t("Ala sinistra"), WING], [Lang.t("Centro"), _battle.columns - 2 * WING], [Lang.t("Ala destra"), WING]]
		for gdef in groups:
			var n: int = gdef[1]
			var g := _vbox(1)
			g.custom_minimum_size.x = n * _cell.x + (n - 1) * gap
			var l := _caps(str(gdef[0]))
			l.add_theme_color_override("font_color", FIELD_INK)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			g.add_child(l)
			var line := ColorRect.new()
			line.color = FIELD_FAINT
			line.custom_minimum_size.y = 1
			g.add_child(line)
			head.add_child(g)
		col.add_child(head)
	var labels := [Lang.t("Riserva"), Lang.t("Seconda linea"), Lang.t("Prima linea"), Lang.t("Terra di nessuno"), "", Lang.t("Prima linea"), Lang.t("Seconda linea"), Lang.t("Riserva")]
	var engaged := _playing and _phase != "" and _phase != TacticalBattle.PHASE_SHOT
	var occ := _occupancy()
	for r in 8:
		if r == 3 or r == 5:
			var sp := Control.new()
			sp.custom_minimum_size.y = _p(0)
			col.add_child(sp)
		var row := _hbox(4)
		if r == 3 or r == 5:
			row.add_theme_constant_override("separation", gap)
		if not _playing:
			var l := _text(labels[r], 12, ENEMY_COLOR if r < 3 else (Color("1f3f6b") if r > 4 else FIELD_FAINT), "bold", true)
			l.custom_minimum_size = Vector2(label_w, 0)
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(l)
		var logical := _field_logical(r, engaged)
		for c in _battle.columns:
			var terrain := ""
			if r == 2 or r == 3:
				terrain = str(_battle.terrain.get("%d:%d" % [1 - _side, c], ""))
			elif r == 4 or r == 5:
				terrain = str(_battle.terrain.get("%d:%d" % [_side, c], ""))
			var side: int = logical[0]
			var lrow: int = logical[1]
			row.add_child(_unit_cell(side, lrow, c, terrain, occ, r == 3))
		col.add_child(row)
		if r == 2 or r == 4:
			var sp2 := Control.new()
			sp2.custom_minimum_size.y = _p(4)
			col.add_child(sp2)


## Fila logica (lato, fila) mostrata nella riga `r` della tavola in campo: le prime linee avanzano nella terra di nessuno
## quando comincia la carica.
func _field_logical(r: int, engaged: bool) -> Array:
	var es := 1 - _side
	match r:
		0:
			return [es, 2]
		1:
			return [es, 1]
		2:
			return [-1, -1] if engaged else [es, 0]
		3:
			return [es, 0] if engaged else [-1, -1]
		4:
			return [_side, 0] if engaged else [-1, -1]
		5:
			return [-1, -1] if engaged else [_side, 0]
		6:
			return [_side, 1]
	return [_side, 2]


## Chi sta dove: "lato:fila:colonna" -> TacticalUnit (schieramento: le scelte del giocatore e le posizioni nemiche;
## svolgimento: le unita' in campo, quelle in rotta solo nel passo in cui cedono).
func _occupancy() -> Dictionary:
	var out := {}
	for u in _battle.units:
		var r := u.row
		var c := u.col
		if not _playing and u.side == _side:
			var cell: Variant = _placement.get(u.key())
			if cell == null:
				continue
			r = int(cell[0])
			c = int(cell[1])
		if r < 0:
			continue
		if _playing and (u.men <= 0 or (u.routed and int(_routed_at.get(u.key(), _tick)) < _tick)):
			continue
		out["%d:%d:%d" % [u.side, r, c]] = u
	return out


func _unit_cell(side: int, row: int, col: int, terrain: String, occ: Dictionary, clash_spot := false) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = _cell
	if terrain != "":
		var t := TextureRect.new()
		t.texture = _img(terrain)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(t)
		holder.tooltip_text = _terrain_hint(terrain)
	var line := Panel.new()
	line.add_theme_stylebox_override("panel", _sb(Color(0, 0, 0, 0), Color(0.18, 0.12, 0.07, 0.28), 1, 4))
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(line)
	if terrain != "":
		var tl := _text(_terrain_name(terrain), 10, PAPER_LIGHT, "italic")
		tl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		tl.add_theme_constant_override("shadow_offset_y", 1)
		tl.position = Vector2(_p(3), _p(1))
		tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(tl)
	if side < 0:
		return holder
	var u: TacticalUnit = occ.get("%d:%d:%d" % [side, row, col])
	var color := PLAYER_COLOR if side == _side else ENEMY_COLOR
	if u != null:
		var veiled := not _playing and side != _side and row == 2 and not _scout
		var opts := {"veiled": veiled}
		if side == _side and not _playing:
			var key := u.key()
			opts["click"] = func() -> void:
				_placement.erase(key)
				_refresh()
				_schedule_estimate()
		if _playing:
			opts["live"] = true
			opts["dim"] = u.routed
		var card := _card(u, color, _cell, opts)
		card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		card.tooltip_text = Lang.t("Unità nemica nascosta") if veiled else _unit_label(u)
		holder.add_child(card)
		if _playing:
			var tag := ""
			var tag_color := RED
			if u.routed:
				tag = Lang.t("in rotta")
			elif _flanked.has(u.key()):
				tag = Lang.t("aggira")
				tag_color = Color("1f3f6b")
			elif int(_entered_at.get(u.key(), -1)) == _tick:
				tag = Lang.t("rinforzo")
				tag_color = Color("1f4d2a")
			if tag != "":
				holder.add_child(_tag(tag, tag_color))
			if clash_spot and _clash_cols.has(col):
				holder.add_child(_clash_marker())
	elif side == _side and not _playing:
		var drop := Button.new()
		drop.flat = true
		drop.focus_mode = Control.FOCUS_NONE
		drop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var empty := _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 4)
		var ring := _sb(Color(0.94, 0.86, 0.66, 0.12), GOLD_TEXT, 2, 4)
		for st in ["normal", "hover", "pressed", "focus"]:
			drop.add_theme_stylebox_override(st, ring if _selected != "" else empty)
		drop.pressed.connect(func() -> void:
			if _selected == "":
				return
			_placement[_selected] = [row, col]
			_selected = ""
			_refresh()
			_schedule_estimate())
		holder.add_child(drop)
	return holder


## Campo dipinto del clima della provincia (SiegeCastleArt.FIELDS), quello temperato se manca.
func _field_texture() -> Texture2D:
	var region := _state.campaign.region(_pending.region_id()) if _state.campaign != null else null
	var tex := _img(SiegeCastleArt.field_for_climate(region.climate if region != null else ""))
	return tex if tex != null else _img("campo_t")


## Assalto (bozze «6 · Assedio con il castello visto dall'alto» e «7»): il campo del clima, il fronte del castello visto
## dall'alto (disegno dello stile di chi difende, tagliato sotto le mura di fondo), le tre file del difensore sul cammino
## di ronda e nel cortile allineate alle colonne degli assedianti, la tenuta dei tre tratti sul muro, scale, ariete e
## mina dipinti sulla spianata, le macerie dove si apre la breccia, poi le tre file dell'assediante.
func _siege_board() -> void:
	var field := PanelContainer.new()
	var tex := StyleBoxTexture.new()
	tex.texture = _field_texture()
	tex.set_content_margin_all(_p(8))
	tex.content_margin_top = 0   # come nella bozza: il castello parte dal bordo alto, tagliato sotto le mura di fondo
	field.add_theme_stylebox_override("panel", tex)
	field.clip_contents = true
	_board_holder.add_child(field)
	# la larghezza vera del campo si sa solo dopo l'impaginazione: se cambia, la tavola si ricostruisce una volta
	field.resized.connect(func() -> void:
		if not is_instance_valid(field) or field.size.x <= 0:
			return
		if absf(field.size.x - _siege_field_w) > 2.0 or absf(field.size.y - _siege_field_h) > 2.0:
			_siege_field_w = field.size.x
			_siege_field_h = field.size.y
			_refresh_board.call_deferred())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	field.add_child(column)
	var occ := _occupancy()
	var gap := _p(4)
	var label_w := _p(78)
	var cols := _battle.columns
	var grid_w := cols * _cell.x + (cols - 1) * gap
	var rows_h := 3 * _cell.y + 2 * gap
	var plain_h := _p(46)
	var stage_h := maxi(_p(664), int(_siege_field_h) - _p(20))   # tutta l'altezza della plancia
	var stage := Control.new()
	# l'altezza minima resta fissa: se dipendesse dalla plancia, plancia e tavola si inseguirebbero all'infinito
	stage.custom_minimum_size = Vector2(label_w + gap + grid_w, _p(664))
	stage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(stage)
	var x0 := float(label_w + gap)
	# il castello: largo quasi tutto il campo e centrato sulla griglia, attaccato al bordo alto; si taglia di piu' se non c'e'
	# posto per le file degli assedianti sotto
	var key := SiegeCastleArt.key_for_pending(_state, _pending)
	var spec := SiegeCastleArt.entry(key)
	var full := SiegeCastleArt.texture(key)
	# largo quanto tutto il campo (come nella bozza): il campo e' centrato sullo stage
	var stage_w := float(label_w + gap + grid_w)
	var field_w := _siege_field_w if _siege_field_w > 0.0 else stage_w + _p(220)
	var castle_w := maxf(stage_w, field_w)
	var castle_x := stage_w * 0.5 - castle_w * 0.5
	var castle_avail := float(stage_h - rows_h - plain_h + _p(18))
	var top := float(spec["taglio"])
	var castle_h := castle_avail
	if full != null:
		var aspect := float(full.get_height()) / float(full.get_width())
		# se avanza altezza, il castello si ingrandisce (fino a 1,3 volte il campo) e i fianchi escono dalla plancia
		var fill_w := castle_avail / (aspect * (1.0 - top))
		if fill_w > castle_w:
			castle_w = minf(fill_w, field_w * 1.3)
			castle_x = stage_w * 0.5 - castle_w * 0.5
		var shown := minf(1.0 - top, castle_avail / (castle_w * aspect))
		top = 1.0 - shown
		castle_h = castle_w * aspect * shown
		var at := AtlasTexture.new()
		at.atlas = full
		at.region = Rect2(0, full.get_height() * top, full.get_width(), full.get_height() * shown)
		var shadow := TextureRect.new()
		shadow.texture = at
		shadow.modulate = Color(0.16, 0.11, 0.06, 0.45)
		shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shadow.stretch_mode = TextureRect.STRETCH_SCALE
		shadow.position = Vector2(castle_x + _p(12), 0)
		shadow.size = Vector2(castle_w, castle_h + _p(14))
		shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(shadow)
		var img := TextureRect.new()
		img.texture = at
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_SCALE
		img.position = Vector2(castle_x, 0)
		img.size = Vector2(castle_w, castle_h)
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stage.add_child(img)
	var castle_top := 0.0
	var fy_to_y := func(fy: float) -> float:
		return castle_top + clampf((fy - top) / maxf(0.01, 1.0 - top), 0.06, 1.0) * castle_h
	var row_fy := [float(spec["mura"]), float(spec["seconda"]), float(spec["riserva"])]
	var row_names := [Lang.t("Sulle mura"), Lang.t("Seconda linea"), Lang.t("Cortile")]
	var show_empty := _side == 1 and not _playing
	for r in 3:
		var cy: float = fy_to_y.call(row_fy[r])
		var label := _text(row_names[r], 12, PAPER_LIGHT, "bold", true)
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
		label.add_theme_constant_override("shadow_offset_y", 1)
		label.add_theme_constant_override("shadow_outline_size", _p(3))
		label.position = Vector2(0, cy - _p(16))
		label.size = Vector2(label_w, _p(32))
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		stage.add_child(label)
		for c in cols:
			if not show_empty and not occ.has("1:%d:%d" % [r, c]):
				continue
			var holder := _unit_cell(1, r, c, "", occ)
			holder.position = Vector2(x0 + c * (_cell.x + gap), cy - _cell.y * 0.5)
			holder.size = _cell
			stage.add_child(holder)
	castle_avail = castle_h - _p(18)   # la spianata comincia sotto il piede delle mura
	# tenuta dei tratti sul muro e macerie dove c'e' la breccia
	var wall_face: float = fy_to_y.call(minf(0.97, float(spec["mura"]) + (1.0 - float(spec["mura"])) * 0.55))
	var names := [Lang.t("Muro ovest"), Lang.t("Porta"), Lang.t("Muro est")]
	for sec in 3:
		var v := _wall_hold(sec)
		var cx := x0 + grid_w * (float(sec) * 2.0 + 1.0) / 6.0
		if _playing and v == 0:
			var rubble := _Shape.new()
			rubble.kind = "macerie"
			rubble.color = Color("5d574c")
			rubble.size = Vector2(_p(130), _p(60))
			rubble.position = Vector2(cx - _p(65), wall_face - _p(42))
			rubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
			stage.add_child(rubble)
		var chip := _wall_chip(names[sec], v)
		chip.position = Vector2(cx - _p(70), wall_face - _p(4) + (_p(10) if sec == 1 else 0))
		stage.add_child(chip)
	# spianata con le icone di scale, ariete e mina
	var plain_y := castle_avail + gap * 0.5
	var lp := _text(Lang.t("Spianata"), 12, FIELD_INK, "bold", true)
	lp.position = Vector2(0, plain_y + plain_h * 0.5 - _p(10))
	lp.size = Vector2(label_w, _p(20))
	stage.add_child(lp)
	for c in cols:
		var tool := _siege_tool_at(c)
		if tool != "":
			var icon := _tool_icon(tool)
			icon.position = Vector2(x0 + c * (_cell.x + gap) + (_cell.x - _p(48)) * 0.5, plain_y - _p(18))
			stage.add_child(icon)
	# le tre file dell'assediante
	var rows_y := castle_avail + plain_h + gap
	var labels := [Lang.t("Assalto"), Lang.t("Tiratori"), Lang.t("Macchine e riserva")]
	for r in 3:
		var y := rows_y + r * (_cell.y + gap)
		var l := _text(labels[r], 12, Color("1f3f6b"), "bold", true)
		l.position = Vector2(0, y)
		l.size = Vector2(label_w, _cell.y)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_shadow_color", Color(0.96, 0.94, 0.86, 0.9))
		l.add_theme_constant_override("shadow_outline_size", _p(3))
		stage.add_child(l)
		for c in cols:
			var holder := _unit_cell(0, r, c, "", occ)
			holder.position = Vector2(x0 + c * (_cell.x + gap), y)
			holder.size = _cell
			stage.add_child(holder)


## Scala, ariete o mina come icona (Federico, 02/12/2026: «erano meglio come icone», i disegni dipinti sul terreno quasi non
## si vedevano): medaglione scuro con filo d'oro, il simbolo disegnato a codice (_Shape) e il nome sotto.
func _tool_icon(tool: String) -> Control:
	var names := {"scale": Lang.t("Scale"), "ariete": Lang.t("Ariete"), "mina": Lang.t("Mina")}
	var d := float(_p(44))
	var box := Control.new()
	box.size = Vector2(_p(48), _p(66))
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	var disc := Panel.new()
	var ds := _sb(Color(0.13, 0.085, 0.05, 0.94), GOLD, 2, int(d * 0.5), 0, 6, Color(0, 0, 0, 0.55))
	ds.shadow_offset = Vector2(0, _p(2))
	disc.add_theme_stylebox_override("panel", ds)
	disc.position = Vector2((box.size.x - d) * 0.5, 0)
	disc.size = Vector2(d, d)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(disc)
	var glyph := _Shape.new()
	glyph.kind = tool
	glyph.color = GOLD_TEXT
	glyph.position = Vector2(d * 0.2, d * 0.2)
	glyph.size = Vector2(d * 0.6, d * 0.6)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.add_child(glyph)
	var l := _text(str(names.get(tool, tool)), 12, PAPER_LIGHT, "bold")
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	l.add_theme_constant_override("shadow_outline_size", _p(4))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = Vector2(-_p(12), d + _p(2))
	l.size = Vector2(box.size.x + _p(24), _p(18))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(l)
	box.tooltip_text = str(names.get(tool, tool))
	return box


## Tenuta di un tratto di mura: uomini ancora in prima linea nel tratto sugli uomini di partenza (-1 se sguarnito).
func _wall_hold(section: int) -> int:
	var now := 0
	var start := 0
	for u in _battle.side_units(1):
		var r := u.row
		var c := u.col
		if not _playing and _side == 1:
			var cell: Variant = _placement.get(u.key())
			r = int(cell[0]) if cell != null else -1
			c = int(cell[1]) if cell != null else -1
		if r == 0 and _battle.wall_section(c) == section and not u.routed:
			now += u.men
	start = _wall_men0[section] if _playing else now
	if start <= 0:
		return -1
	return clampi(int(roundf(100.0 * float(now) / float(start))), 0, 100)


func _siege_tool_at(c: int) -> String:
	var third := float(_battle.columns) / 3.0
	var west := int(third / 2.0)
	var east := _battle.columns - 1 - int(third / 2.0)
	var mid := _battle.columns / 2
	var target_col := west if _battle.siege_target == 0 else (east if _battle.siege_target == 2 else mid)
	if _battle.mine and c == target_col and _battle.siege_target != 1:
		return "mina"
	if _battle.ladders and (c == west or c == east):
		return "scale"
	if _battle.ram and c == mid:
		return "ariete"
	if _battle.mine and c == target_col:
		return "mina"
	return ""


# --- foglio destro ------------------------------------------------------------------------------


func _refresh_right() -> void:
	_clear(_right_sheet)
	_right_sheet.custom_minimum_size.x = _p(300 if not _playing else 320)
	var box := _vbox(11 if not _playing else 10)
	_right_sheet.add_child(_scrolled(box))
	if _playing:
		_right_play(box)
		return
	var auto := _pending.win_probability_for(_state, _player)
	var pct := int(roundf((_estimate if _estimate >= 0.0 else auto) * 100.0))
	if _is_siege():
		box.add_child(_caps(Lang.t("Probabilità di prendere il castello") if _side == 0 else Lang.t("Probabilità di tenere il castello")))
	else:
		box.add_child(_caps(Lang.t("Forza stimata con questo schieramento")))
	box.add_child(_odds_bar(pct, 16))
	var line := _hbox(6)
	var mine_label := Lang.t("Assalto %d%%") % pct if _is_siege() and _side == 0 else (Lang.t("Difesa %d%%") % pct if _is_siege() else Lang.t("Voi %d%%") % pct)
	if _estimate < 0.0:
		mine_label = Lang.t("Voi …")
	line.add_child(_text(mine_label, 14, PLAYER_TEXT, "bold"))
	line.add_child(_spacer_h())
	line.add_child(_text(Lang.t("in automatico %d%%") % int(roundf(auto * 100.0)), 14, FAINT))
	box.add_child(line)
	if not _is_siege():
		var counters := GridContainer.new()
		counters.columns = 2
		counters.add_theme_constant_override("h_separation", _p(6))
		var seen := 0
		var foes := 0
		for u in _battle.side_units(1 - _side):
			foes += 1
			if u.row >= 0 and (u.row < 2 or _scout):
				seen += 1
		counters.add_child(_counter(Lang.t("Schierate [b]%d[/b] / %d") % [_placement.size(), _battle.side_units(_side).size()]))
		counters.add_child(_counter(Lang.t("Nemici visti [b]%d[/b] / %d") % [seen, foes]))
		box.add_child(counters)
	box.add_child(_rule())
	if _is_siege():
		box.add_child(_caps(Lang.t("Cosa fanno le mura")))
		var mults := PackedStringArray()
		var c := _state.rules.combat
		var tier := c.castle_tier(_pending.castle_level)
		for t in mini(CASTLE_NAMES.size(), c.castle_multipliers.size()):
			var txt := "%s ×%s" % [Lang.t(CASTLE_NAMES[t]), _num(float(c.castle_multipliers[t]))]
			mults.append("[b]%s[/b]" % txt if t == tier else txt)
		for t in [Lang.t("Chi difende il castello combatte con il moltiplicatore del grado: %s.") % " · ".join(mults),
				Lang.t("Le macchine dell'assediante colpiscono il tratto scelto con forza ×%s.") % _num(_battle.rules.siege_artillery),
				Lang.t("Un tratto rimasto senza difensori è una breccia: chi è di fronte colpisce di fianco il tratto più vicino."),
				Lang.t("La cavalleria all'assalto non carica e combatte a ×%s.") % _num(_battle.rules.siege_cavalry)]:
			box.add_child(_rich(t, 13))
	else:
		box.add_child(_caps(Lang.t("Consigli del generale")))
		for tip in _advice():
			box.add_child(_tip_row(str(tip[0]), tip[1], str(tip[2])))
	box.add_child(_spacer())
	if not _is_siege():
		var kinds := []
		for k in _battle.terrain.values():
			if not kinds.has(k):
				kinds.append(k)
		var legend := HFlowContainer.new()
		legend.add_theme_constant_override("h_separation", _p(8))
		legend.add_theme_constant_override("v_separation", _p(6))
		for k in kinds:
			var item := _hbox(6)
			var sw := TextureRect.new()
			sw.texture = _img(str(k))
			sw.custom_minimum_size = Vector2(_p(34), _p(30))
			sw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			sw.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			item.add_child(sw)
			var l := _text(_terrain_short(str(k)), 13, FAINT)
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			item.add_child(l)
			legend.add_child(item)
		box.add_child(legend)


func _right_play(box: VBoxContainer) -> void:
	for side in [_side, 1 - _side]:
		var faction := _player if side == _side else _enemy
		var color := PLAYER_COLOR if side == _side else ENEMY_COLOR
		var head := _hbox(6)
		var n := _text(FactionStyle.name_of(faction), 21, PLAYER_TEXT if side == _side else ENEMY_TEXT, "title")
		head.add_child(n)
		head.add_child(_spacer_h())
		var men := 0
		for u in _battle.side_units(side):
			if not u.routed:
				men += maxi(0, u.men)
		var m := _text(Lang.t("%s uomini") % _thousands(men), 14, INK)
		m.size_flags_vertical = Control.SIZE_SHRINK_END
		head.add_child(m)
		box.add_child(head)
		var armies := _pending.armies_of(faction)
		for i in armies.size():
			var who := _state.commander_of(armies[i].id)
			var short := (who.forename if who.forename != "" else who.full_name()) if who != null else Lang.t("Armata")
			var hold := _army_hold(side, i + 1)
			var row := _hbox(8)
			var l := _text("%s · %s" % [CampaignUiBattle.roman(i + 1), short], 13, FAINT)
			l.custom_minimum_size.x = _p(96)
			l.clip_text = true
			row.add_child(l)
			var bar := _progress(hold, color, 8)
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(bar)
			var pl := _text("%d%%" % hold, 13, FAINT)
			pl.custom_minimum_size.x = _p(36)
			pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(pl)
			box.add_child(row)
	box.add_child(_rule())
	box.add_child(_caps(Lang.t("Cronaca")))
	var lines := _vbox(7)
	var start := maxi(0, _log.size() - 9)
	for i in range(start, _log.size()):
		var entry: Array = _log[i]
		var row := _hbox(8)
		var f := _text(str(entry[0]), 13, FAINT, "bold")
		f.custom_minimum_size.x = _p(56)
		row.add_child(f)
		var t := _text(str(entry[1]), 13, INK, "", true)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(t)
		lines.add_child(row)
	# la cronaca scorre nello spazio che resta e mostra sempre l'ultima riga (con molte armate l'elenco sopra cresce)
	var chronicle := _scrolled(lines)
	chronicle.name = "Cronaca"
	chronicle.custom_minimum_size.y = _p(120)
	box.add_child(chronicle)
	var bar := chronicle.get_v_scroll_bar()
	bar.changed.connect(func() -> void:
		if is_instance_valid(chronicle):
			chronicle.scroll_vertical = int(bar.max_value))


## Tenuta di un'armata: uomini non in rotta sugli uomini di partenza, in percentuale.
func _army_hold(side: int, number: int) -> int:
	var now := 0
	var start := 0
	for u in _battle.side_units(side):
		if u.army_number != number:
			continue
		start += u.men0
		if not u.routed:
			now += maxi(0, u.men)
	return int(roundf(100.0 * float(now) / float(maxi(1, start))))


## Consigli del generale (bozza «2 · Schieramento»): [segno, colore, testo] secondo lo schieramento in corso.
func _advice() -> Array:
	var out: Array = []
	var cols := _battle.columns
	var mine := {}
	for u in _battle.side_units(_side):
		var cell: Variant = _placement.get(u.key())
		if cell != null:
			mine["%d:%d" % [int(cell[0]), int(cell[1])]] = u
	var foe_cav := func(columns_set: Array) -> Array:
		var names: Array = []
		for u in _battle.side_units(1 - _side):
			if u.row >= 0 and u.row <= 1 and columns_set.has(u.col) and u.kind == TacticalUnit.KIND_CAVALRY:
				var nm := _unit_label(u)
				if not names.has(nm):
					names.append(nm)
		return names
	var wings := [[Lang.t("ala sinistra"), Lang.t("Ala sinistra"), range(0, WING)], [Lang.t("ala destra"), Lang.t("Ala destra"), range(cols - WING, cols)]]
	for w in wings:
		var set: Array = w[2]
		var cav := false
		var spear := false
		var front := false
		for c in set:
			for r in [0, 1]:
				var u: TacticalUnit = mine.get("%d:%d" % [r, c])
				if u != null and u.kind == TacticalUnit.KIND_CAVALRY:
					cav = true
			var f: TacticalUnit = mine.get("0:%d" % c)
			if f != null:
				front = true
				if f.kind == TacticalUnit.KIND_SPEAR:
					spear = true
		var foes: Array = foe_cav.call(set)
		if cav:
			out.append(["+", GREEN_GOOD, Lang.t("Cavalleria sull'%s: può aggirare la linea nemica.") % str(w[0])])
		elif spear and not foes.is_empty():
			out.append(["+", GREEN_GOOD, Lang.t("Lance sull'%s: reggono la carica di %s.") % [str(w[0]), ", ".join(foes)]])
		elif not front:
			if foes.is_empty():
				out.append(["!", OCHRE, Lang.t("%s scoperta: chi la attacca colpirà di fianco.") % str(w[1])])
			else:
				out.append(["!", RED, Lang.t("%s scoperta: %s vi prenderanno sul fianco.") % [str(w[1]), ", ".join(foes)]])
	var missiles := 0
	var exposed := 0
	var holes := 0
	var hill := ""
	var bogged := ""
	for key in mine:
		var u: TacticalUnit = mine[key]
		var r := int(str(key).get_slice(":", 0))
		if u.kind == TacticalUnit.KIND_MISSILE:
			if r == 1:
				missiles += 1
			elif r == 0:
				exposed += 1
		if r == 0:
			var tr := str(_battle.terrain.get("%d:%d" % [_side, u.col], ""))
			if tr == TacticalBattle.TERRAIN_HILL and hill == "":
				hill = _unit_label(u)
			if (tr == TacticalBattle.TERRAIN_WOOD or tr == TacticalBattle.TERRAIN_DUNE) and u.kind == TacticalUnit.KIND_CAVALRY and bogged == "":
				bogged = _unit_label(u)
	for c in range(WING, cols - WING):
		if not mine.has("0:%d" % c):
			for e in _battle.side_units(1 - _side):
				if e.row == 0 and e.col == c:
					holes += 1
					break
	if missiles > 0:
		out.append(["+", GREEN_GOOD, Lang.t("%d tiratori in seconda linea: %d salve prima del contatto.") % [missiles, _battle.rules.volleys]])
	if exposed > 0:
		out.append(["!", RED, Lang.t("%d tiratori in prima linea: la cavalleria nemica li travolge.") % exposed])
	if holes > 0:
		out.append(["!", RED, Lang.t("%d varchi al centro davanti a nemici schierati: vi colpiranno di fianco.") % holes])
	if hill != "":
		out.append(["+", GREEN_GOOD, Lang.t("%s sulla collina: subiscono meno danni.") % hill])
	if bogged != "":
		out.append(["!", OCHRE, Lang.t("%s nel bosco o tra le dune: la cavalleria combatte peggio.") % bogged])
	var waiting := _battle.side_units(_side).size() - _placement.size()
	if waiting > 0:
		out.append(["!", OCHRE, Lang.t("%d unità non schierate: entrano come rinforzi solo dalla mischia.") % waiting])
	if out.is_empty():
		out.append(["+", GREEN_GOOD, Lang.t("Schieramento ordinato: ali coperte e centro compatto.")])
	return out.slice(0, 5)


# --- pulsanti -----------------------------------------------------------------------------------


func _refresh_footer() -> void:
	_clear(_footer)
	if _playing:
		var pause := _button((Lang.t("Prosegui la battaglia") if _paused else Lang.t("Pausa")), "main" if _paused and not _ended else "", _on_pause)
		pause.disabled = _ended
		if _paused and not _ended:
			_pulse(pause)
		_footer.add_child(pause)
		var speed := _button(Lang.t("Velocità ×1") if _speed > 1.0 else Lang.t("Velocità ×2"), "", _on_speed)
		speed.disabled = _ended
		_footer.add_child(speed)
		var retreat := _button(_retreat_button_text(), "danger", _on_retreat_asked)
		retreat.disabled = _ended or not _battle_can_retreat()
		_footer.add_child(retreat)
		var note := Lang.t("Esito, prigionieri e ritirate passano alla finestra delle battaglie, come in automatico")
		if _ended:
			note = _final_line()
		elif _paused:
			note = Lang.t("Battaglia in pausa: date gli ordini a sinistra, poi premete «Prosegui la battaglia»")
		var mid := _text(note, 14, GOLD if _paused and not _ended else Color("ead9b0"), "bold" if _paused and not _ended else "", true)
		mid.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		mid.add_theme_constant_override("shadow_offset_y", 1)
		mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mid.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_footer.add_child(mid)
		var go := _button(Lang.t("Vai all'esito") if _ended else Lang.t("Salta all'esito"), "main" if _ended or not _paused else "", _on_skip)
		go.custom_minimum_size.x = _p(240)
		if _ended:
			_pulse(go)
		_footer.add_child(go)
		return
	var auto := _button(Lang.t("Schieramento automatico"), "", _on_auto_deploy)
	if _placement.is_empty():
		_pulse(auto)   # tavola vuota: il primo passo e' schierare (a mano o in automatico)
	_footer.add_child(auto)
	_footer.add_child(_button(Lang.t("Riprendi tutte"), "", _on_clear))
	if _pending.can_withdraw(_state, _player):
		var label := Lang.t("Continua l'assedio") if _is_siege() else (Lang.t("Resta nelle mura") if _pending.siege != null else Lang.t("Ritirati prima dello scontro"))
		_footer.add_child(_button(label, "", func() -> void:
			visible = false
			withdraw_requested.emit()))
	var mid := Control.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer.add_child(mid)
	_footer.add_child(_button(Lang.t("Risolvi in automatico"), "", func() -> void:
		visible = false
		auto_requested.emit()))
	var main := Lang.t("Inizia la battaglia")
	if _is_siege():
		main = Lang.t("Dai l'assalto") if _side == 0 else Lang.t("Difendi le mura")
	elif _pending.siege != null:
		main = Lang.t("Tenta la sortita") if _side == 0 else Lang.t("Respingi la sortita")
	var start := _button(main, "main", _on_start)
	start.custom_minimum_size.x = _p(260)
	start.disabled = _placement.is_empty()
	if not start.disabled:
		_pulse(start)
	_footer.add_child(start)


func _retreat_button_text() -> String:
	if _is_siege():
		return Lang.t("Interrompi l'assalto") if _side == 0 else Lang.t("Abbandona le mura")
	if _pending.siege != null and _side == 0:
		return Lang.t("Rientra nelle mura")
	return Lang.t("Suona la ritirata")


## Si suona la ritirata durante l'assalto solo da assedianti; in campo e nella sortita entrambe le parti.
func _battle_can_retreat() -> bool:
	return not (_is_siege() and _side == 1)


func _final_line() -> String:
	var lost := [_battle.side_losses(0), _battle.side_losses(1)]
	return Lang.t("Perdite: voi %s, il nemico %s.") % [_thousands(lost[_side]), _thousands(lost[1 - _side])]


# --- schieramento -------------------------------------------------------------------------------


func _on_auto_deploy() -> void:
	_battle.auto_deploy(_side)
	_placement = _battle.placement_of(_side)
	_selected = ""
	_refresh()
	_schedule_estimate()


func _on_clear() -> void:
	_placement.clear()
	_selected = ""
	_refresh()
	_schedule_estimate()


func _schedule_estimate() -> void:
	_estimate = -1.0
	_est_timer.start(0.12)


func _on_estimate() -> void:
	if _battle == null or _playing:
		return
	_estimate = _battle.win_chance(_side, SAMPLES, _placement)
	_refresh_right()


# --- svolgimento --------------------------------------------------------------------------------


func _on_start() -> void:
	_est_timer.stop()
	_battle.deploy_from(_side, _placement)
	_battle.mine = _battle.mine and _is_siege() and _pending.siege != null and _pending.siege.years >= 1
	_wall_men0 = [0, 0, 0]
	if _is_siege():
		for u in _battle.side_units(1):
			if u.row == 0:
				_wall_men0[_battle.wall_section(u.col)] += u.men
	_playing = true
	_tick = 0
	_log.clear()
	_phase = ""
	_refresh()
	_timer.start(0.6 / _speed)


func _on_tick() -> void:
	if not _playing:
		return
	if _ended:
		_finish()
		return
	var before_phase := _phase
	_advance()
	if _ended:
		_timer.start(STEP_SECONDS * 1.6 / _speed)
		return
	if _stop_each_phase and before_phase != "" and _phase != before_phase:
		_paused = true
		_refresh_footer()
		return
	_timer.start(STEP_SECONDS / _speed)


## Un passo della battaglia: avanza `TacticalBattle.step`, raccoglie gli eventi nuovi, scrive la cronaca e ridisegna.
func _advance() -> void:
	var from := _battle.events.size()
	var before := {}
	for side in [0, 1]:
		for u in _battle.side_units(side):
			before[u.key()] = u.men
	var more := _sim_step()
	_losses.clear()
	for side in [0, 1]:
		for u in _battle.side_units(side):
			var lost := int(before.get(u.key(), u.men)) - u.men
			if lost > 0:
				_losses[u.key()] = lost
	_take_events(from)
	if not more:
		_ended = true
	_refresh()


## Un passo con l'IA alla pari (ADR-015): prima i suoi ordini, dopo il passo la sua eventuale ritirata.
func _sim_step() -> bool:
	_battle.ai_orders(1 - _side)
	var more := _battle.step()
	if more and _battle.ai_should_retreat(1 - _side):
		_battle.retreat(1 - _side)
		more = false
	return more


func _take_events(from: int) -> void:
	_tick += 1
	_group = _battle.events.slice(from)
	_flanked.clear()
	_clash_cols.clear()
	for item in _group:
		var e: Dictionary = item
		_phase = str(e.get("fase", _phase))
		_turn = int(e.get("turno", _turn))
		if e.has("rotta"):
			_routed_at[str(e["rotta"])] = _tick
		if e.has("rinforzo"):
			_entered_at[str(e["rinforzo"])] = _tick
		if bool(e.get("fianco", false)) and e.has("unita"):
			_flanked[str(e["unita"])] = true
		var phase := str(e.get("fase", ""))
		if (phase == TacticalBattle.PHASE_CHARGE or phase == TacticalBattle.PHASE_MELEE) and e.has("da") and e.has("a") and not bool(e.get("fianco", false)):
			var da: Array = e["da"]
			var a: Array = e["a"]
			if int(da[0]) == 0 and int(a[0]) == 0 and int(da[1]) == int(a[1]):
				_clash_cols[int(da[1])] = true
	# chi e' finito in rotta durante l'inseguimento resta visibile in questo passo
	for u in _battle.units:
		if u.routed and not _routed_at.has(u.key()):
			_routed_at[u.key()] = _tick
	_chronicle(_group)


func _chronicle(group: Array) -> void:
	if group.is_empty():
		# passo senza colpi (nessun tiratore a portata, mischia senza contatto): la cronaca lo dice comunque
		_phase = _battle.current_phase()
		_turn = _battle._volley if _phase == TacticalBattle.PHASE_SHOT else _battle.rounds_fought
		if _phase == TacticalBattle.PHASE_SHOT:
			_log.append([Lang.t("Tiro"), Lang.t("Salva %d: nessun tiratore a portata.") % _turn])
		else:
			_log.append([Lang.t("Mischia") if _phase == TacticalBattle.PHASE_MELEE else Lang.t("Carica"), Lang.t("Le linee si studiano: nessun colpo in questo passo.")])
		return
	var lost := [0, 0]
	var phase := ""
	var turn := 0
	var routs: Array[String] = []
	var flanks: Array[String] = []
	var arrived := [0, 0]
	var spear_stops := 0
	var retreat := false
	for item in group:
		var e: Dictionary = item
		phase = str(e.get("fase", phase))
		turn = int(e.get("turno", turn))
		if e.has("bersaglio") and e.has("uomini"):
			var t := _unit_by_key(str(e["bersaglio"]))
			if t != null:
				lost[t.side] += int(e["uomini"])
			if phase == TacticalBattle.PHASE_CHARGE:
				var hitter := _unit_by_key(str(e.get("unita", "")))
				if hitter != null and hitter.kind == TacticalUnit.KIND_SPEAR and t != null and t.kind == TacticalUnit.KIND_CAVALRY:
					spear_stops += 1
		if bool(e.get("ritirata", false)):
			retreat = true
		if e.has("ordine") and int(e.get("lato", -1)) != _side:
			_log.append([Lang.t("Ordine"), Lang.t("Il nemico ordina: %s, %s.") % [_wing_label(str(e["ordine"])).to_lower(), _order_label(str(e.get("valore", ""))).to_lower()]])
		if e.has("rotta"):
			var u := _unit_by_key(str(e["rotta"]))
			if u != null:
				routs.append(_unit_label(u) + (Lang.t(" (vostri)") if u.side == _side else Lang.t(" (nemici)")))
		if e.has("rinforzo"):
			arrived[int(e["lato"])] += 1
		if bool(e.get("fianco", false)) and e.has("unita") and not _flank_told.has(str(e["unita"])):
			_flank_told[str(e["unita"])] = true
			var f := _unit_by_key(str(e["unita"]))
			if f != null and flanks.size() < 2:
				flanks.append(_unit_label(f) + (Lang.t(" (vostri)") if f.side == _side else Lang.t(" (nemici)")))
	var mine: int = lost[_side]
	var theirs: int = lost[1 - _side]
	match phase:
		TacticalBattle.PHASE_SHOT:
			_log.append([Lang.t("Tiro"), Lang.t("Salva %d: cadono %d dei vostri e %d nemici prima del contatto.") % [turn, mine, theirs]])
		TacticalBattle.PHASE_CHARGE:
			if spear_stops > 0:
				_log.append([Lang.t("Carica"), Lang.t("Le lance reggono %d cariche di cavalleria.") % spear_stops])
			_log.append([Lang.t("Carica"), Lang.t("L'urto: perdete %d uomini, il nemico %d.") % [mine, theirs]])
		TacticalBattle.PHASE_MELEE:
			_log.append([Lang.t("Mischia"), Lang.t("Turno %d: perdete %d uomini, il nemico %d.") % [turn, mine, theirs]])
		TacticalBattle.PHASE_PURSUIT:
			if retreat:
				if _battle.retreated_side != _side:
					var foe := FactionStyle.full_name_of(_enemy)
					_log.append([Lang.t("Ritirata"), (Lang.t("%s suonano la ritirata.") if FactionStyle.is_plural(_enemy) else Lang.t("%s suona la ritirata.")) % foe])
				_log.append([Lang.t("Ritirata"), Lang.t("L'inseguimento costa %d uomini a chi ripiega.") % (mine if _battle.retreated_side == _side else theirs)])
			else:
				var loser_lost: int = lost[1 - _battle.winner_side]
				_log.append([Lang.t("Fine"), Lang.t("Inseguimento: i vinti perdono altri %d uomini.") % loser_lost])
	for f in flanks:
		_log.append([Lang.t("Fianco"), Lang.t("%s aggirano la linea e colpiscono di fianco.") % f])
	for r in routs.slice(0, 3):
		_log.append([Lang.t("Rotta"), Lang.t("%s vanno in rotta.") % r])
	if arrived[0] + arrived[1] > 0:
		_log.append([Lang.t("Rinforzi"), Lang.t("Entrano in riserva %d tessere vostre e %d nemiche.") % [arrived[_side], arrived[1 - _side]]])


func _finish() -> void:
	_playing = false
	_timer.stop()
	visible = false
	finished.emit(_battle)


func _on_skip() -> void:
	if not _playing:
		return
	_timer.stop()
	if not _ended:
		var from := _battle.events.size()
		while _sim_step():
			pass
		_take_events(from)
		_ended = true
	_finish()


func _on_pause() -> void:
	if _ended:
		return
	_paused = not _paused
	if _paused:
		_timer.stop()
	else:
		_timer.start(0.3)
	_refresh_footer()


func _on_speed() -> void:
	_speed = 2.0 if _speed < 2.0 else 1.0
	_refresh_footer()


func _phase_name(phase: String, turn: int) -> String:
	match phase:
		TacticalBattle.PHASE_SHOT:
			return Lang.t("Tiro, salva %d di %d") % [turn, _battle.rules.volleys]
		TacticalBattle.PHASE_CHARGE:
			return Lang.t("Carica")
		TacticalBattle.PHASE_MELEE:
			return Lang.t("Mischia, turno %d") % turn
		TacticalBattle.PHASE_PURSUIT:
			return Lang.t("Inseguimento")
	return phase


func _unit_by_key(key: String) -> TacticalUnit:
	if key == "":
		return null
	for u in _battle.units:
		if u.key() == key:
			return u
	return null


# --- ritirata (bozza «5 · Ritirata») ------------------------------------------------------------


func _on_retreat_asked() -> void:
	if not _playing or _ended:
		return
	_timer.stop()
	_paused = true
	_rear_on = false
	_rear_key = ""
	_modal_odds = _battle.win_chance(_side, 30)
	_show_retreat_modal()


func _retreat_kind() -> String:
	if _is_siege():
		return "assalto"
	if _pending.siege != null and _side == 0:
		return "sortita"
	return "campo"


func _show_retreat_modal() -> void:
	if _modal != null:
		remove_child(_modal)
		_modal.queue_free()
	_modal = Control.new()
	_modal.z_index = 10   # sopra i segni degli scontri e le etichette delle carte
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal)
	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.043, 0.024, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.add_child(center)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = _p(1080)
	card.add_theme_stylebox_override("panel", _galleria(0, true))
	card.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW   # l'immagine in testa segue gli angoli stondati
	center.add_child(card)
	var col := _vbox(0)
	card.add_child(col)
	var kind := _retreat_kind()
	var place := WarProcessor.region_label(_state, _pending.region_id())
	# immagine in testa con il titolo
	var hero := Control.new()
	hero.custom_minimum_size.y = _p(170)
	hero.clip_contents = true
	col.add_child(hero)
	var pic := TextureRect.new()
	var hero_path := "res://assets/eventi/%s/01.webp" % ("assalto_sconfitta" if kind == "assalto" else ("sortita" if kind == "sortita" else "battaglia_sconfitta"))
	pic.texture = load(hero_path) as Texture2D if ResourceLoader.exists(hero_path) else null
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hero.add_child(pic)
	var shade := TextureRect.new()
	var g := GradientTexture2D.new()
	g.fill_from = Vector2(0, 0)
	g.fill_to = Vector2(0, 1)
	var grad := Gradient.new()
	grad.set_color(0, Color(0.07, 0.043, 0.024, 0.15))
	grad.set_color(1, Color(0.07, 0.043, 0.024, 0.92))
	grad.set_offset(0, 0.2)
	g.gradient = grad
	shade.texture = g
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hero.add_child(shade)
	var heads := _vbox(2)
	heads.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	heads.offset_left = _p(30)
	heads.offset_bottom = -_p(16)
	heads.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var kicker := _text(("%s · %s" % [_status_text(), place]).to_upper(), 14, GOLD)
	kicker.add_theme_font_override("font", _caps_font)
	heads.add_child(kicker)
	var titles := {"campo": Lang.t("Suonare la ritirata?"), "assalto": Lang.t("Interrompere l'assalto?"), "sortita": Lang.t("Rientrare nelle mura?")}
	var title := _text(str(titles[kind]), 42, PAPER_LIGHT, "title")
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("shadow_offset_y", 2)
	heads.add_child(title)
	hero.add_child(heads)
	# corpo: costi a sinistra, scelta e probabilita' a destra
	var body := _hbox(24)
	col.add_child(_pad(body, 30, 20))
	var left := _vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	left.add_child(_caps(Lang.t("Cosa costa")))
	for c in _retreat_costs(kind):
		left.add_child(_cost_row(str(c[0]), c[1], str(c[2]), str(c[3])))
	var right := _vbox(12)
	right.custom_minimum_size.x = _p(330)
	body.add_child(right)
	right.add_child(_caps(_retreat_side_title(kind)))
	if kind == "campo":
		var options := OptionButton.new()
		var keys: Array[String] = []
		for u in _battle.side_units(_side):
			if u.is_active():
				keys.append(u.key())
				options.add_item("%s (%s) · %d %s" % [_unit_label(u), CampaignUiBattle.roman(u.army_number), u.men, Lang.t("uomini")])
		if _rear_key == "" and not keys.is_empty():
			_rear_key = keys[0]
		options.selected = maxi(0, keys.find(_rear_key))
		options.disabled = not _rear_on
		options.add_theme_font_size_override("font_size", _p(14))
		var ost := _sb(VEIL, Color("a9843f"), 1, 10, 0)
		ost.content_margin_left = _p(10)
		ost.content_margin_right = _p(10)
		ost.content_margin_top = _p(8)
		ost.content_margin_bottom = _p(8)
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			options.add_theme_stylebox_override(st, ost)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			options.add_theme_color_override(c, INK)
		options.add_theme_color_override("font_disabled_color", Color(INK, 0.5))
		options.item_selected.connect(func(i: int) -> void:
			_rear_key = keys[i]
			_show_retreat_modal())
		right.add_child(_check(Lang.t("Lascia una retroguardia"), Lang.t("Un'unità copre la ritirata: l'inseguimento costa la metà, ma quella unità resta sul campo fino alla fine."), _rear_on, not keys.is_empty(), func(on: bool) -> void:
			_rear_on = on
			_show_retreat_modal()))
		right.add_child(options)
	var notes := {"campo": Lang.t("La ritirata si può suonare in ogni momento dello svolgimento: durante il tiro costa poco, più si combatte più costa. Lasciano prigionieri solo gli uomini ancora a contatto."),
		"assalto": Lang.t("L'assedio non finisce: gli assedianti restano sotto le mura e la resa per fame si allontana."),
		"sortita": Lang.t("La porta copre il rientro: niente prigionieri, l'assedio continua con gli stessi tempi.")}
	right.add_child(_note(str(notes[kind])))
	var odds := int(roundf(_modal_odds * 100.0))
	var oline := _hbox(6)
	oline.add_child(_text(Lang.t("Se continuate"), 14, INK))
	oline.add_child(_spacer_h())
	oline.add_child(_text(Lang.t("%d%% di vittoria") % odds, 14, INK, "bold"))
	right.add_child(oline)
	right.add_child(_odds_bar(odds, 12))
	var buttons := _hbox(14)
	col.add_child(_pad(buttons, 30, 0, 22))
	var stay_texts := {"campo": Lang.t("Continua a combattere"), "assalto": Lang.t("Continua l'assalto"), "sortita": Lang.t("Continua la sortita")}
	var go_texts := {"campo": Lang.t("Ritirata"), "assalto": Lang.t("Interrompi l'assalto"), "sortita": Lang.t("Rientra nelle mura")}
	var stay := _button(str(stay_texts[kind]), "", _on_retreat_cancel)
	stay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stay.size_flags_stretch_ratio = 1.0
	stay.custom_minimum_size.y = _p(50)
	buttons.add_child(stay)
	var go := _button(str(go_texts[kind]), "main", _on_retreat_confirm)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.size_flags_stretch_ratio = 1.3
	go.custom_minimum_size.y = _p(50)
	buttons.add_child(go)


func _retreat_side_title(kind: String) -> String:
	if kind == "assalto":
		return Lang.t("L'assedio continua")
	if kind == "sortita":
		return Lang.t("La guarnigione torna dentro")
	var armies := _pending.armies_of(_player)
	var target := WarProcessor.retreat_route(_state, armies[0], _pending.region) if not armies.is_empty() else ""
	if target == "":
		return Lang.t("Nessuna provincia vicina libera")
	if target == _pending.region_id():
		return Lang.t("Ritirata nel castello")
	return Lang.t("Ritirata verso %s") % WarProcessor.region_label(_state, target)


## Voci di costo della ritirata: [valore, colore, titolo, spiegazione].
func _retreat_costs(kind: String) -> Array:
	var out: Array = []
	var share := _battle.retreat_share(_side, _rear_on and kind == "campo")
	var men := 0
	var cav := 0
	for u in _battle.side_units(_side):
		if not u.routed and u.men > 0:
			men += u.men
	for u in _battle.side_units(1 - _side):
		if u.is_active() and u.kind == TacticalUnit.KIND_CAVALRY and u.men >= u.men0 * 0.8:
			cav += 1
	var rear := _unit_by_key(_rear_key) if _rear_on and kind == "campo" else null
	var rear_men := rear.men if rear != null else 0
	var chased := int(roundf(float(men - rear_men) * share))
	var pct := "−%d%%" % int(roundf(share * 100.0))
	if kind == "assalto":
		out.append([pct, RED, Lang.t("Ritirata dalle mura"), Lang.t("Chi è sotto le mura perde circa %d uomini mentre ripiega.") % chased])
		var extra := _battle.rules.siege_extra_years
		out.append([Lang.t("+%d anno") % extra if extra == 1 else Lang.t("+%d anni") % extra, RED, Lang.t("Resa per fame più lontana"), Lang.t("La guarnigione, rincuorata, resiste più a lungo prima di cedere.")])
		out.append(["0", FAINT, Lang.t("Prigionieri"), Lang.t("Nessuno: l'assalto si interrompe e gli assedianti restano al campo.")])
		out.append([Lang.t("Respinto"), RED, Lang.t("Esito"), Lang.t("L'assalto fallisce, ma l'assedio resta in piedi.")])
		return out
	if kind == "sortita":
		out.append([pct, RED, Lang.t("Rientro dalla porta"), Lang.t("Chi è fuori perde circa %d uomini mentre la porta si richiude.") % chased])
		out.append(["0", FAINT, Lang.t("Prigionieri"), Lang.t("Nessuno: la porta copre la ritirata.")])
		out.append([Lang.t("invariata"), FAINT, Lang.t("Resa per fame"), Lang.t("L'assedio continua con gli stessi tempi di prima.")])
		out.append([Lang.t("Sconfitta"), RED, Lang.t("Esito"), Lang.t("Gli assedianti tengono il campo e prendono valore.")])
		return out
	var phase_names := {TacticalBattle.PHASE_SHOT: Lang.t("tiro"), TacticalBattle.PHASE_CHARGE: Lang.t("carica"), TacticalBattle.PHASE_MELEE: Lang.t("mischia")}
	var base := share / 0.5 if rear != null else share
	var desc := Lang.t("Fase di %s più %d cavallerie nemiche ancora fresche: circa %d uomini.") % [str(phase_names.get(_battle.current_phase(), "")), cav, chased]
	if rear != null:
		desc = Lang.t("Con la retroguardia l'inseguimento si dimezza (senza: %d%%): circa %d uomini.") % [int(roundf(base * 100.0)), chased]
	out.append([pct, RED, Lang.t("Inseguimento"), desc])
	var capture := _state.rules.combat.capture_share * _battle.contact_share(_side)
	var prisoners := int(floorf(float(men - rear_men - chased) * capture))
	out.append(["−%d" % prisoners, RED if prisoners > 0 else FAINT, Lang.t("Prigionieri"), Lang.t("Resta prigioniero il %d%% dei sopravvissuti: la quota di uomini ancora a contatto in prima linea.") % int(roundf(capture * 100.0))])
	if rear != null:
		out.append(["−%d" % rear_men, RED, Lang.t("Retroguardia"), Lang.t("%s (%s) restano sul campo: uccisi o catturati.") % [_unit_label(rear), CampaignUiBattle.roman(rear.army_number)]])
	else:
		out.append(["0", FAINT, Lang.t("Retroguardia"), Lang.t("Nessuna unità sacrificata.")])
	var foe := FactionStyle.full_name_of(_enemy)
	out.append([Lang.t("Sconfitta"), RED, Lang.t("Esito"), (Lang.t("%s tengono il campo e prendono valore.") if FactionStyle.is_plural(_enemy) else Lang.t("%s tiene il campo e prende valore.")) % foe])
	return out


func _on_retreat_cancel() -> void:
	if _modal != null:
		remove_child(_modal)
		_modal.queue_free()
		_modal = null
	_paused = false
	_refresh_footer()
	_timer.start(0.3)


func _on_retreat_confirm() -> void:
	if _modal != null:
		remove_child(_modal)
		_modal.queue_free()
		_modal = null
	var from := _battle.events.size()
	_battle.retreat(_side, _rear_key if _rear_on and _retreat_kind() == "campo" else "")
	_take_events(from)
	_ended = true
	_paused = false
	_refresh()
	_timer.start(STEP_SECONDS * 1.6 / _speed)


# --- pezzi --------------------------------------------------------------------------------------


## Carta dell'unita' (bozze: tessera chiara, filo d'ottone, base del colore della parte, immagine, scudo con
## attacco-difesa, uomini, pennant con il numero dell'armata; nello svolgimento la barra di tenuta in alto).
func _card(u: TacticalUnit, color: Color, size: Vector2, opts := {}) -> Control:
	var click: Callable = opts.get("click", Callable())
	var root: Control
	if click.is_valid():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		var none := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(st, none)
		b.pressed.connect(click)
		root = b
	else:
		root = Control.new()
		root.mouse_filter = Control.MOUSE_FILTER_PASS
	root.custom_minimum_size = size
	if bool(opts.get("selected", false)):
		var ring := Panel.new()
		ring.add_theme_stylebox_override("panel", _sb(Color(0, 0, 0, 0), GOLD, 3, 10))
		ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ring.offset_left = -_p(3)
		ring.offset_top = -_p(3)
		ring.offset_right = _p(3)
		ring.offset_bottom = _p(3)
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(ring)
	var veiled := bool(opts.get("veiled", false))
	var face := Panel.new()
	# veste Galleria: carta scura con il filo d'oro, figura intera ritagliata in alto, valori su un velo scuro
	var fs := _sb(CARD_BG, Color(0.91, 0.51, 0.42, 0.6) if veiled else CARD_EDGE, 1, 8, 0, 3, Color(0, 0, 0, 0.5))
	fs.shadow_offset = Vector2(0, _p(2))
	face.add_theme_stylebox_override("panel", fs)
	face.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.offset_left = 1
	face.offset_top = 1
	face.offset_right = -1
	face.offset_bottom = -1
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.clip_contents = true
	root.add_child(face)
	if bool(opts.get("dim", false)):
		root.modulate.a = 0.5
	if veiled:
		var q := _text("?", 24, GOLD_TEXT, "bold")
		q.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		q.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(q)
		return root
	var pic := TextureRect.new()
	var full := AssetLibrary.unit_full_card(u.unit_id) if AssetLibrary.is_available() else null
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if full != null:
		pic.texture = _card_crop(full, size)
		pic.stretch_mode = TextureRect.STRETCH_SCALE
	else:
		pic.texture = AssetLibrary.unit_card(u.unit_id) if AssetLibrary.is_available() else null
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.offset_top = _p(2)
		pic.offset_bottom = -_p(17)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(pic)
	var veil := ColorRect.new()   # velo scuro sotto i valori
	veil.color = Color(0.047, 0.031, 0.016, 0.82)
	veil.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	veil.offset_top = -_p(17)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(veil)
	var live := bool(opts.get("live", false))
	if live:
		var hold := clampf((float(u.men) / float(maxi(1, u.men0)) - _battle.rules.unit_rout) / maxf(0.01, 1.0 - _battle.rules.unit_rout), 0.0, 1.0)
		var bar := ColorRect.new()
		bar.color = Color("a3d48c") if hold > 0.6 else (Color("e3c06f") if hold > 0.3 else RED)
		bar.position = Vector2(0, size.y - float(_p(17)) - maxf(2.0, float(_p(3))))
		bar.size = Vector2(maxf(1.0, size.x * hold), maxf(2.0, float(_p(3))))
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.add_child(bar)
		if _playing and not _ended and int(_losses.get(u.key(), 0)) > 0:
			_hit_flash(root, face, int(_losses[u.key()]))
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", _p(2))
	stats.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	stats.offset_left = _p(4)
	stats.offset_right = -_p(4)
	stats.offset_top = -_p(16)
	stats.offset_bottom = -_p(2)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(stats)
	if not live:
		var sh := _Shape.new()
		sh.kind = "scudo"
		sh.color = GOLD
		sh.custom_minimum_size = Vector2(_p(7), _p(9))
		sh.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		stats.add_child(sh)
	var ad := u.card_stats(_state)
	stats.add_child(_text("%d-%d" % [ad.x, ad.y], 10, PAPER_LIGHT, "bold"))
	stats.add_child(_spacer_h())
	var men_color := RED if live and u.men < u.men0 * 0.6 else PAPER_LIGHT
	stats.add_child(_text(str(u.men), 10, men_color, "bold"))
	var pen := _Shape.new()
	pen.kind = "pennant"
	pen.color = color
	var numeral := CampaignUiBattle.roman(u.army_number)
	var pw := maxf(float(_p(16)), float(_p(6)) + numeral.length() * float(_p(6)))
	pen.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	pen.offset_left = -_p(3) - pw
	pen.offset_right = -_p(3)
	pen.offset_top = 0
	pen.offset_bottom = _p(18)
	pen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nl := _text(numeral, 9, PAPER_LIGHT, "bold")
	nl.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	nl.offset_bottom = _p(14)
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pen.add_child(nl)
	face.add_child(pen)
	return root


## Ritaglio della carta a figura intera per una casella `size`: tutta la larghezza, dall'alto (testa e busto), con le
## proporzioni della casella; in cache per texture e proporzione.
var _crop_cache := {}
func _card_crop(tex: Texture2D, size: Vector2) -> Texture2D:
	var ratio := size.y / maxf(1.0, size.x)
	var key := "%d:%.3f" % [tex.get_instance_id(), ratio]
	if _crop_cache.has(key):
		return _crop_cache[key]
	var w := float(tex.get_width())
	var h := float(tex.get_height())
	var cw := w
	var ch := minf(h, cw * ratio)
	if ch < cw * ratio:   # casella piu' alta della carta: si stringe la larghezza
		cw = ch / ratio
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	atlas.region = Rect2((w - cw) / 2.0, minf(h * 0.03, h - ch), cw, ch)
	_crop_cache[key] = atlas
	return atlas


## Pannello della Galleria con il fondo sfocato del tavolo (gli effetti delle finestre della mappa, UiTheme.window_blur).
func _galleria(margin: int, corners: bool) -> StyleBox:
	var box := GalleriaBox.make(_p(margin), corners)
	if UiTheme.window_blur and _bg != null and _bg.texture != null:
		var blur := box.with_backdrop(UiTheme.blurred(_bg.texture))
		blur.backdrop_zoom = 1.25
		return blur
	return box


## Cornice del campo: filo d'oro sottile e fondo scuro, come le immagini incorniciate della Galleria.
func _board_frame(margin: int) -> StyleBoxFlat:
	var st := _sb(Color("120d08"), CARD_EDGE, 1, 16, margin, 18, Color(0, 0, 0, 0.6))
	st.set_content_margin_all(margin if margin <= 1 else _p(margin))
	return st


## Carta colpita nell'ultimo passo (02/12/2026, Federico: «un minimo di animazione per far capire meglio»): lampo rosso
## che sfuma e gli uomini persi che salgono e svaniscono sopra la carta.
func _hit_flash(root: Control, face: Control, lost: int) -> void:
	var flash := ColorRect.new()
	flash.color = Color(0.75, 0.08, 0.04, 0.55)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(flash)
	var num := _text("-%d" % lost, 15, Color("ff5a3c"), "bold")
	num.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	num.add_theme_constant_override("shadow_outline_size", _p(4))
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	num.offset_top = -_p(6)
	num.offset_bottom = _p(14)
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	num.z_index = 5
	root.add_child(num)
	root.tree_entered.connect(func() -> void:
		var tw := root.create_tween().set_parallel(true)
		tw.tween_property(flash, "color:a", 0.0, 0.8 / _speed).set_ease(Tween.EASE_OUT)
		tw.tween_property(num, "offset_top", float(-_p(30)), 1.0 / _speed).set_ease(Tween.EASE_OUT)
		tw.tween_property(num, "offset_bottom", float(-_p(10)), 1.0 / _speed).set_ease(Tween.EASE_OUT)
		tw.tween_property(num, "modulate:a", 0.0, 0.5 / _speed).set_delay(0.6 / _speed), CONNECT_ONE_SHOT)


## Il comando da usare adesso pulsa con un alone d'oro (02/12/2026: «a volte bisogna mandare avanti il turno ma non e'
## chiaro»): schierare, dare l'assalto, proseguire dopo la pausa di fine fase, andare all'esito.
func _pulse(b: Control) -> void:
	var halo := Panel.new()
	halo.add_theme_stylebox_override("panel", _sb(Color(0, 0, 0, 0), GOLD, 3, 11))
	halo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	halo.offset_left = -_p(4)
	halo.offset_top = -_p(4)
	halo.offset_right = _p(4)
	halo.offset_bottom = _p(4)
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(halo)
	b.tree_entered.connect(func() -> void:
		var tw := b.create_tween().set_loops()
		tw.tween_property(halo, "modulate:a", 0.15, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(b, "modulate", Color(1.18, 1.12, 1.0), 0.7).set_trans(Tween.TRANS_SINE)
		tw.tween_property(halo, "modulate:a", 1.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.parallel().tween_property(b, "modulate", Color(1, 1, 1), 0.7).set_trans(Tween.TRANS_SINE), CONNECT_ONE_SHOT)


func _tag(text: String, color: Color) -> Control:
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.offset_bottom = -_p(6)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.z_index = 3
	var l := _text(text, 11, PAPER_LIGHT, "bold")
	var st := _sb(color, Color(0, 0, 0, 0), 0, 99, 0, 3, Color(0, 0, 0, 0.5))
	st.content_margin_left = _p(8)
	st.content_margin_right = _p(8)
	st.content_margin_top = _p(1)
	st.content_margin_bottom = _p(2)
	l.add_theme_stylebox_override("normal", st)
	c.add_child(l)
	return c


func _clash_marker() -> Control:
	var m := _Shape.new()
	m.kind = "scontro"
	m.color = WINE
	m.z_index = 4
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.anchor_left = 0.5
	m.anchor_right = 0.5
	m.anchor_top = 1.0
	m.anchor_bottom = 1.0
	m.offset_left = -_p(12)
	m.offset_right = _p(12)
	m.offset_top = -_p(9)
	m.offset_bottom = _p(15)
	return m


func _wall_chip(name: String, value: int) -> Control:
	var p := PanelContainer.new()
	var st := _sb(Color(0.07, 0.043, 0.024, 0.82), BRASS, 1, 99)
	st.content_margin_left = _p(9)
	st.content_margin_right = _p(9)
	st.content_margin_top = _p(3)
	st.content_margin_bottom = _p(3)
	p.add_theme_stylebox_override("panel", st)
	p.custom_minimum_size.x = _p(140)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _hbox(6)
	p.add_child(row)
	row.add_child(_text(name, 12, GOLD_TEXT, "bold"))
	if value < 0:
		row.add_child(_text(Lang.t("sguarnito"), 12, GOLD_TEXT))
		return p
	var col := Color("8fa36a") if value > 60 else (Color("d0a341") if value > 30 else Color("c4462f"))
	var bar := _progress(value, col, 6, Color("4d483f"))
	bar.custom_minimum_size.x = _p(46)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	row.add_child(_text(Lang.t("breccia") if value == 0 else "%d%%" % value, 12, GOLD_TEXT, "bold"))
	p.tooltip_text = Lang.t("Tenuta del tratto: uomini ancora a difenderlo")
	return p


func _odds_bar(pct: int, height: int) -> Control:
	var back := Panel.new()
	back.custom_minimum_size.y = _p(height)
	back.add_theme_stylebox_override("panel", _sb(ENEMY_COLOR, EDGE, 1, height / 2))
	back.clip_contents = true
	var fill := Panel.new()
	fill.add_theme_stylebox_override("panel", _sb(PLAYER_COLOR, Color(0, 0, 0, 0), 0, 0))
	fill.anchor_bottom = 1.0
	fill.anchor_right = clampf(float(pct) / 100.0, 0.0, 1.0)
	fill.offset_left = 1
	fill.offset_top = 1
	fill.offset_bottom = -1
	back.add_child(fill)
	return back


func _progress(pct: int, color: Color, height: int, back_color := PAPER_LINE) -> Control:
	var back := Panel.new()
	back.custom_minimum_size.y = _p(height)
	back.add_theme_stylebox_override("panel", _sb(back_color, Color(0, 0, 0, 0), 0, height / 2))
	back.clip_contents = true
	var fill := Panel.new()
	fill.add_theme_stylebox_override("panel", _sb(color, Color(0, 0, 0, 0), 0, height / 2))
	fill.anchor_bottom = 1.0
	fill.anchor_right = clampf(float(pct) / 100.0, 0.0, 1.0)
	back.add_child(fill)
	return back


func _counter(bbcode: String) -> Control:
	var p := PanelContainer.new()
	var st := _sb(VEIL, VEIL_LINE, 1, 10)
	st.content_margin_left = _p(8)
	st.content_margin_right = _p(8)
	st.content_margin_top = _p(6)
	st.content_margin_bottom = _p(6)
	p.add_theme_stylebox_override("panel", st)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(_rich(bbcode, 13))
	return p


func _tip_row(sign: String, color: Color, text: String) -> Control:
	var row := _hbox(8)
	var badge := PanelContainer.new()
	var badge_bg := BADGE_RED if color == RED else (Color("2f6b2a") if color == GREEN_GOOD else color)
	badge.add_theme_stylebox_override("panel", _sb(badge_bg, Color(0, 0, 0, 0), 0, 9))
	badge.custom_minimum_size = Vector2(_p(18), _p(18))
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var l := _text(sign, 12, PAPER_LIGHT, "bold")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(l)
	row.add_child(badge)
	var t := _text(text, 14, INK, "", true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	return row


func _cost_row(value: String, color: Color, title: String, desc: String) -> Control:
	var p := PanelContainer.new()
	var st := _sb(VEIL, VEIL_LINE, 1, 12)
	st.content_margin_left = _p(12)
	st.content_margin_right = _p(12)
	st.content_margin_top = _p(10)
	st.content_margin_bottom = _p(10)
	p.add_theme_stylebox_override("panel", st)
	var row := _hbox(12)
	p.add_child(row)
	var v := _text(value, 19, color, "bold")
	v.custom_minimum_size.x = _p(84)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(v)
	var t := _rich("[b]%s[/b]\n[color=#bfae88]%s[/color]" % [title, desc], 14)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	return p


func _check(title: String, desc: String, on: bool, enabled: bool, cb: Callable) -> Control:
	var row := _hbox(10)
	var box := CheckBox.new()
	box.button_pressed = on
	box.disabled = not enabled
	box.focus_mode = Control.FOCUS_NONE
	box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.toggled.connect(cb)
	row.add_child(box)
	var t := _rich("[b]%s[/b]\n[color=#bfae88]%s[/color]" % [title, desc], 14)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not enabled:
		t.modulate.a = 0.55
	row.add_child(t)
	return row


func _chip(text: String, on: bool, cb: Callable, height: int, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = _p(height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := _sb(Color("c9a35c") if on else VEIL, Color("f0dca8") if on else Color("a9843f"), 1, 12, 4)
	var hv := _sb(Color("e3c06f") if on else Color(1.0, 0.925, 0.745, 0.12), Color("f0dca8") if on else GOLD, 1, 12, 4)
	for s in ["normal", "focus", "disabled"]:
		b.add_theme_stylebox_override(s, st)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	var fg := Color("1d140b") if on else Color("f0dca8")
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, fg)
	b.add_theme_font_override("font", UiTheme.bold_font())
	b.add_theme_font_size_override("font_size", _p(size))
	b.pressed.connect(cb)
	return b


func _button(text: String, kind: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = _p(48)
	# veste Galleria: .sb velato con il filo d'oro, il principale oro pieno (.pb)
	var bg := Color(0.11, 0.08, 0.05, 0.86)
	var border := Color("a9843f")
	var fg := Color("f0dca8")
	var hover_bg := Color(0.2, 0.15, 0.09, 0.92)
	if kind == "main":
		bg = Color("c9a35c")
		border = Color("f0dca8")
		fg = Color("1d140b")
		hover_bg = Color("e3c06f")
	elif kind == "danger":
		border = Color("b5533f")
		fg = Color("f3b3a2")
	var st := _sb(bg, border, 1, 12)
	st.content_margin_left = _p(20)
	st.content_margin_right = _p(20)
	var hv := st.duplicate() as StyleBoxFlat
	hv.bg_color = hover_bg
	var dis := st.duplicate() as StyleBoxFlat
	dis.bg_color = bg.darkened(0.15)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("focus", st)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.add_theme_stylebox_override("disabled", dis)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, fg)
	b.add_theme_color_override("font_disabled_color", Color(fg, 0.45))
	b.add_theme_font_override("font", UiTheme.bold_font())
	b.add_theme_font_size_override("font_size", _p(16))
	b.pressed.connect(cb)
	return b


func _shield(faction: String) -> Control:
	var t := TextureRect.new()
	t.custom_minimum_size = Vector2(_p(32), _p(38))
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture = AssetLibrary.faction_shield(faction, false) if AssetLibrary.is_available() else null
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return t


func _portrait(who: Character, size: Vector2) -> Control:
	var p := PanelContainer.new()
	var st := _sb(CARD_BG, CARD_EDGE, 1, 12)
	p.add_theme_stylebox_override("panel", st)
	p.custom_minimum_size = Vector2(_p(size.x), _p(size.y))
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if who != null:
		t.texture = PortraitArt.portrait(_state.campaign, who)
	p.add_child(t)
	return p


func _sheet() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _galleria(18, true))
	return p


func _note(bbcode: String) -> Control:
	var p := PanelContainer.new()
	var st := _sb(NOTE_BG, VEIL_LINE, 1, 12)
	st.content_margin_left = _p(10)
	st.content_margin_right = _p(10)
	st.content_margin_top = _p(8)
	st.content_margin_bottom = _p(8)
	p.add_theme_stylebox_override("panel", st)
	p.add_child(_rich(bbcode, 13))
	return p


func _rule() -> Control:
	var r := ColorRect.new()
	r.color = PAPER_LINE
	r.custom_minimum_size.y = 1
	return r


func _caps(text: String) -> Label:
	var l := _text(text.to_upper(), 12, FAINT)
	l.add_theme_font_override("font", _caps_font)
	return l


func _text(text: String, size: float, color: Color, style := "", wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", _p(size))
	l.add_theme_color_override("font_color", color)
	match style:
		"title":
			l.theme_type_variation = "Title"
			l.add_theme_font_size_override("font_size", _p(size))
		"bold":
			l.add_theme_font_override("font", UiTheme.bold_font())
		"italic":
			l.add_theme_font_override("font", UiTheme.italic_font())
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 1
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _rich(bbcode: String, size: float) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.text = bbcode
	r.add_theme_font_size_override("normal_font_size", _p(size))
	r.add_theme_font_size_override("bold_font_size", _p(size))
	r.add_theme_font_override("bold_font", UiTheme.bold_font())
	r.add_theme_color_override("default_color", INK)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _hbox(sep: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", _p(sep))
	return h


func _vbox(sep: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _p(sep))
	return v


func _pad(child: Control, horizontal: int, top: int, bottom := -1) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", _p(horizontal))
	m.add_theme_constant_override("margin_right", _p(horizontal))
	m.add_theme_constant_override("margin_top", _p(top))
	m.add_theme_constant_override("margin_bottom", _p(top if bottom < 0 else bottom))
	m.add_child(child)
	return m


## Contenitore che scorre in verticale: riempie lo spazio del genitore (gli spaziatori di `content` funzionano come
## prima) e, se il contenuto e' piu' alto, scorre invece di allungare la pagina oltre lo schermo.
func _scrolled(content: Control) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(content)
	return sc


func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


func _spacer_h() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


func _sb(bg: Color, border := Color(0, 0, 0, 0), width := 0, radius := 0, margin := 0, shadow := 0, shadow_color := Color(0, 0, 0, 0.5)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(0 if width <= 0 else maxi(1, _p(width)) if width > 1 else 1)
	s.set_corner_radius_all(_p(radius))
	s.set_content_margin_all(_p(margin))
	if shadow > 0:
		s.shadow_size = _p(shadow)
		s.shadow_color = shadow_color
	s.anti_aliasing = true
	return s


func _p(v: float) -> int:
	return int(roundf(v * _s))


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _unit_label(u: TacticalUnit) -> String:
	return UnitTexts.plural_name(u.unit_id) if u != null else ""


func _terrain_name(terrain: String) -> String:
	match terrain:
		TacticalBattle.TERRAIN_HILL:
			return Lang.t("collina")
		TacticalBattle.TERRAIN_WOOD:
			return Lang.t("bosco")
		TacticalBattle.TERRAIN_DUNE:
			return Lang.t("dune")
		TacticalBattle.TERRAIN_FORD:
			return Lang.t("guado")
	return terrain


func _terrain_short(terrain: String) -> String:
	match terrain:
		TacticalBattle.TERRAIN_HILL:
			return Lang.t("Collina: meno danni")
		TacticalBattle.TERRAIN_WOOD:
			return Lang.t("Bosco: frena la cavalleria")
		TacticalBattle.TERRAIN_DUNE:
			return Lang.t("Dune: frenano la cavalleria")
		TacticalBattle.TERRAIN_FORD:
			return Lang.t("Guado: più danni")
	return terrain


func _terrain_hint(terrain: String) -> String:
	match terrain:
		TacticalBattle.TERRAIN_HILL:
			return Lang.t("Collina: chi la tiene subisce meno danni")
		TacticalBattle.TERRAIN_WOOD:
			return Lang.t("Bosco: la cavalleria combatte peggio, i tiratori colpiscono meno")
		TacticalBattle.TERRAIN_DUNE:
			return Lang.t("Dune: la cavalleria combatte peggio")
		TacticalBattle.TERRAIN_FORD:
			return Lang.t("Guado: chi ci sta subisce più danni")
	return ""


static func _num(v: float) -> String:
	var s := ("%.1f" % v).trim_suffix(".0")
	return s.replace(".", ",")


static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


static func _img(name: String) -> Texture2D:
	var path := IMG_DIR + name + ".webp"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Forme disegnate delle bozze: scudo delle statistiche, pennant dell'armata, segno dello scontro, icone d'assedio.
class _Shape extends Control:
	var kind := ""
	var color := Color.WHITE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		match kind:
			"scudo", "pennant":
				var k := 0.58 if kind == "scudo" else 0.72
				draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * k), Vector2(w * 0.5, h), Vector2(0, h * k)]), color)
			"scontro":
				var c := Vector2(w, h) * 0.5
				var r := minf(w, h) * 0.5
				draw_circle(c, r, color, true, -1.0, true)
				draw_arc(c, r - 0.5, 0, TAU, 32, Color("f0dca8"), 1.0, true)
				var d := r * 0.42
				draw_line(c + Vector2(-d, -d), c + Vector2(d, d), Color("f0dca8"), maxf(1.5, r * 0.18), true)
				draw_line(c + Vector2(d, -d), c + Vector2(-d, d), Color("f0dca8"), maxf(1.5, r * 0.18), true)
			"scale":
				var lw := maxf(1.2, w * 0.08)
				draw_line(Vector2(w * 0.33, h * 0.1), Vector2(w * 0.25, h * 0.9), color, lw, true)
				draw_line(Vector2(w * 0.67, h * 0.1), Vector2(w * 0.75, h * 0.9), color, lw, true)
				for f in [0.3, 0.5, 0.7]:
					draw_line(Vector2(w * 0.3, h * f), Vector2(w * 0.7, h * f), color, lw, true)
			"ariete":
				var lw2 := maxf(1.2, w * 0.08)
				draw_line(Vector2(w * 0.1, h * 0.55), Vector2(w * 0.75, h * 0.55), color, lw2 * 1.6, true)
				draw_colored_polygon(PackedVector2Array([Vector2(w * 0.75, h * 0.4), Vector2(w * 0.92, h * 0.55), Vector2(w * 0.75, h * 0.7)]), color)
				draw_line(Vector2(w * 0.25, h * 0.55), Vector2(w * 0.25, h * 0.85), color, lw2, true)
				draw_line(Vector2(w * 0.6, h * 0.55), Vector2(w * 0.6, h * 0.85), color, lw2, true)
			"macerie":
				var stones := PackedVector2Array([Vector2(w * 0.05, h), Vector2(w * 0.15, h * 0.3), Vector2(w * 0.27, h * 0.5), Vector2(w * 0.37, h * 0.1),
					Vector2(w * 0.48, h * 0.42), Vector2(w * 0.58, h * 0.15), Vector2(w * 0.7, h * 0.47), Vector2(w * 0.82, h * 0.22), Vector2(w * 0.95, h)])
				draw_colored_polygon(stones, color)
				draw_polyline(stones, Color("2e2013"), maxf(1.5, h * 0.03), true)
				for p in [Vector2(0.25, 0.8), Vector2(0.52, 0.74), Vector2(0.78, 0.82), Vector2(0.4, 0.6), Vector2(0.65, 0.6)]:
					draw_circle(Vector2(w * p.x, h * p.y), h * 0.08, Color("857b6a"), true, -1.0, true)
			"mina":
				# piccone sopra la galleria (02/12/2026: piu' leggibile nel medaglione)
				var lw3 := maxf(1.2, w * 0.09)
				draw_line(Vector2(w * 0.05, h * 0.92), Vector2(w * 0.95, h * 0.92), color, lw3, true)
				draw_line(Vector2(w * 0.22, h * 0.78), Vector2(w * 0.68, h * 0.18), color, lw3 * 1.2, true)
				draw_polyline(PackedVector2Array([Vector2(w * 0.38, h * 0.06), Vector2(w * 0.68, h * 0.18), Vector2(w * 0.9, h * 0.46)]), color, lw3 * 1.4, true)
