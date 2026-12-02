class_name BattleChoiceView
extends VBoxContainer
## Contenuto della finestra di scelta prima dello scontro (tavola di guerra, ADR-177; tavola «1 · Scelta» del mockup):
## le due parti con una riga per armata, la probabilita' in automatico, i pulsanti e l'impostazione per le battaglie
## successive. Va dentro il `body` di una `IllustratedModal` (immagine di battaglia in testa).

signal chosen(mode: String)
signal policy_changed(policy: String)
signal auto_rest_requested()

const PLAYER_COLOR := Color("2a4f9a")
const ENEMY_COLOR := Color("2f6b3a")

var _sides: HBoxContainer
var _odds_bar: ProgressBar
var _odds_label: Label
var _table_button: Button
var _auto_button: Button
var _withdraw_button: Button
var _policy: OptionButton
var _note: Label
var _width := 940.0


func _init() -> void:
	add_theme_constant_override("separation", 14)
	_sides = HBoxContainer.new()
	_sides.add_theme_constant_override("separation", 18)
	add_child(_sides)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	add_child(buttons)
	_table_button = _button(Lang.t("Combatti sulla tavola"), PendingBattle.MODE_TABLE, buttons)
	_table_button.tooltip_text = Lang.t("Schiera le tue armate sulla tavola e guarda la battaglia fase per fase.")
	_auto_button = _button(Lang.t("Risolvi in automatico"), PendingBattle.MODE_AUTO, buttons)
	_withdraw_button = _button(Lang.t("Ritirati"), PendingBattle.MODE_WITHDRAW, buttons)
	add_child(UiTheme.divider())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	add_child(foot)
	var label := Label.new()
	label.text = Lang.t("Per le prossime battaglie")
	foot.add_child(label)
	_policy = OptionButton.new()
	_policy.focus_mode = Control.FOCUS_NONE
	for text in CampaignUiBattle.policy_labels():
		_policy.add_item(text)
	_policy.item_selected.connect(_on_policy)
	foot.add_child(_policy)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	var rest := Button.new()
	rest.text = Lang.t("Risolvi in automatico le restanti")
	rest.focus_mode = Control.FOCUS_NONE
	rest.pressed.connect(func() -> void: auto_rest_requested.emit())
	foot.add_child(rest)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_font_size_override("font_size", 14)
	_note.add_theme_color_override("font_color", UiTheme.INK_FAINT)
	add_child(_note)


func set_width(width: float) -> void:
	_width = width
	custom_minimum_size.x = width
	_note.custom_minimum_size.x = width


## Riempie la finestra con i dati di `CampaignUiBattle.window`; `policy` = impostazione attuale (TableRules.POLICY_*).
func show_window(state: GameState, data: Dictionary, policy: String) -> void:
	# fuori subito dal contenitore: con il solo queue_free le colonne della battaglia precedente restano fino al frame
	# dopo e la finestra si allarga al doppio (si vedeva deformata dalla seconda battaglia in poi)
	for c in _sides.get_children():
		_sides.remove_child(c)
		c.queue_free()
	var sides: Array = data["lati"]
	var col_width := (_width - 170.0 - 36.0) / 2.0
	_sides.add_child(_side_column(state, sides[0], PLAYER_COLOR, col_width))
	_sides.add_child(_center(float(data["probabilita"])))
	_sides.add_child(_side_column(state, sides[1], ENEMY_COLOR, col_width))
	var withdraw := str(data.get("ritirata", ""))
	_withdraw_button.visible = withdraw != ""
	_withdraw_button.text = withdraw
	_note.text = str(data.get("nota", ""))
	_policy.select(maxi(0, TableRules.POLICIES.find(policy)))


func _button(text: String, mode: String, parent: Container) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 48
	b.pressed.connect(func() -> void: chosen.emit(mode))
	parent.add_child(b)
	return b


func _on_policy(index: int) -> void:
	if index >= 0 and index < TableRules.POLICIES.size():
		policy_changed.emit(TableRules.POLICIES[index])


func _center(probability: float) -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 170
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	var vs := Label.new()
	vs.text = Lang.t("contro")
	vs.theme_type_variation = "Title"
	vs.add_theme_font_size_override("font_size", 34)
	vs.add_theme_color_override("font_color", UiTheme.INK_TITLE)
	vs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(vs)
	_odds_bar = ProgressBar.new()
	_odds_bar.show_percentage = false
	_odds_bar.min_value = 0.0
	_odds_bar.max_value = 100.0
	_odds_bar.value = roundf(probability * 100.0)
	_odds_bar.custom_minimum_size = Vector2(150, 14)
	var fill := StyleBoxFlat.new()
	fill.bg_color = PLAYER_COLOR
	fill.set_corner_radius_all(6)
	var back := StyleBoxFlat.new()
	back.bg_color = ENEMY_COLOR
	back.border_color = UiTheme.PANEL_EDGE
	back.set_border_width_all(1)
	back.set_corner_radius_all(7)
	_odds_bar.add_theme_stylebox_override("fill", fill)
	_odds_bar.add_theme_stylebox_override("background", back)
	box.add_child(_odds_bar)
	var caption := Label.new()
	caption.text = Lang.t("In automatico")
	caption.add_theme_font_size_override("font_size", 13)
	caption.add_theme_color_override("font_color", UiTheme.INK_FAINT)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(caption)
	_odds_label = Label.new()
	_odds_label.text = Lang.t("%d%% di vittoria") % int(roundf(probability * 100.0))
	_odds_label.add_theme_font_size_override("font_size", 20)
	_odds_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_odds_label)
	return box


func _side_column(state: GameState, side: Dictionary, color: Color, width: float) -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = width
	col.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	var shield := TextureRect.new()
	shield.custom_minimum_size = Vector2(30, 36)
	shield.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shield.texture = AssetLibrary.faction_shield(str(side["fazione"]), false) if AssetLibrary.is_available() else null
	head.add_child(shield)
	var name_label := Label.new()
	name_label.text = str(side["nome"])
	name_label.theme_type_variation = "Title"
	name_label.add_theme_font_size_override("font_size", 24)
	name_label.add_theme_color_override("font_color", color)
	head.add_child(name_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var totals := Label.new()
	var armies: Array = side["armate"]
	totals.text = Lang.t("%d armate · %d unità · %d uomini") % [armies.size(), int(side["unita"]), int(side["uomini"])] if armies.size() != 1 \
		else Lang.t("%d unità · %d uomini") % [int(side["unita"]), int(side["uomini"])]
	totals.add_theme_font_size_override("font_size", 14)
	totals.add_theme_color_override("font_color", UiTheme.INK_FAINT)
	head.add_child(totals)
	col.add_child(UiTheme.divider())
	for row in armies:
		col.add_child(_army_row(state, row, color, width))
	return col


func _army_row(state: GameState, row: Dictionary, color: Color, width: float) -> Control:
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.PAPER_LIGHT
	box.border_color = UiTheme.GOLD_DEEP if bool(row["comanda"]) else UiTheme.PAPER_DARK
	box.set_border_width_all(1)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", box)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	panel.add_child(line)
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(50, 70)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var who: Variant = row.get("personaggio")
	if who != null and AssetLibrary.is_available():
		portrait.texture = PortraitArt.portrait(state.campaign, who as Character)
	line.add_child(portrait)
	var info := VBoxContainer.new()
	info.custom_minimum_size.x = 168
	info.add_theme_constant_override("separation", 0)
	line.add_child(info)
	var name_label := Label.new()
	name_label.text = "%s · %s" % [str(row["numero"]), str(row["comandante"])]
	name_label.add_theme_font_size_override("font_size", 16)
	name_label.add_theme_color_override("font_color", color)
	name_label.clip_text = true
	info.add_child(name_label)
	var stars := Label.new()
	stars.text = CampaignUiBattle.stars_text(int(row["stelle"]))
	stars.add_theme_font_size_override("font_size", 13)
	stars.add_theme_color_override("font_color", UiTheme.GOLD_DEEP)
	info.add_child(stars)
	var numbers := Label.new()
	numbers.text = Lang.t("%d unità · %d uomini") % [int(row["unita"]), int(row["uomini"])]
	numbers.add_theme_font_size_override("font_size", 13)
	numbers.add_theme_color_override("font_color", UiTheme.INK_FAINT)
	info.add_child(numbers)
	if bool(row["comanda"]):
		var lead := Label.new()
		lead.text = Lang.t("Comanda la battaglia")
		lead.add_theme_font_size_override("font_size", 12)
		lead.add_theme_color_override("font_color", UiTheme.INK_TITLE)
		info.add_child(lead)
	var cards := HFlowContainer.new()
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("h_separation", 4)
	cards.add_theme_constant_override("v_separation", 4)
	line.add_child(cards)
	for unit_id in row["carte"]:
		var card := PanelContainer.new()
		var cb := StyleBoxFlat.new()
		cb.bg_color = UiTheme.PAPER_LIGHT
		cb.border_color = UiTheme.PANEL_BORDER
		cb.set_border_width_all(1)
		cb.border_width_bottom = 2
		cb.set_corner_radius_all(4)
		card.add_theme_stylebox_override("panel", cb)
		var pic := TextureRect.new()
		pic.custom_minimum_size = Vector2(34, 34)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture = AssetLibrary.unit_card(str(unit_id)) if AssetLibrary.is_available() else null
		card.add_child(pic)
		cards.add_child(card)
	var more := int(row["altre"])
	if more > 0:
		var extra := Label.new()
		extra.text = "+%d" % more
		extra.add_theme_color_override("font_color", UiTheme.INK_FAINT)
		cards.add_child(extra)
	return panel
