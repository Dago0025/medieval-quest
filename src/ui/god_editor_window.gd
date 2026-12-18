class_name GodEditorWindow
extends PanelContainer
## Finestra dell'editor del Dio Imperatore (richiesta di Federico del 17/12/2026, sul modello della console god di ENDLESS
## STAR): nella modalita' Auror si apre con F10 o dal Menu e cambia quasi tutto della partita. Sei schede: Regni, Province,
## Eserciti, Personaggi, Agenti, Diplomazia. Segue la selezione della mappa (provincia, esercito, comandante, agente) e ogni
## modifica passa dai comandi di GodEditor / GodEditorForces. Le schede delle forze sono in GodEditorTabs.

signal changed()                      ## lo stato e' cambiato: la mappa va ridisegnata
signal focus_region(region_id: String)
signal closed()

const AUROR_FACTION := "FN_DANISH"
const TAB_NAMES := ["Regni", "Province", "Eserciti", "Personaggi", "Agenti", "Diplomazia"]

var state: GameState
var player_id := ""
var province_id := ""
var army_id := 0
var character_id := 0
var agent_id := 0
var realm_id := ""
var other_id := ""
## Scelte dei riquadri «nuovo» (fazione, regione, unita'...), tenute tra un ridisegno e l'altro.
var pending := {}
var _tab := 0
var _status := ""
var _status_ok := true
var _armed := ""                      ## azione irreversibile in attesa del secondo clic
var _tabs: TabContainer = null


## Apre l'editor. `context`: "provincia", "esercito", "personaggio", "agente" dalla selezione della mappa.
func open(s: GameState, player: String, context: Dictionary = {}) -> void:
	state = s
	player_id = player
	if realm_id == "":
		realm_id = player
	if other_id == "" or other_id == player:
		for f in s.factions:
			if f.id != player and f.alive:
				other_id = f.id
				break
	set_context(context, false)
	if province_id == "" or s.province(province_id) == null:
		var own := s.provinces_of(player)
		province_id = own[0].id if not own.is_empty() else (s.provinces[0].id if not s.provinces.is_empty() else "")
	if character_id == 0 or GodEditorForces._character(s, character_id) == null:
		var leader := s.leader_of(player)
		character_id = leader.id if leader != null else 0
	_status = ""
	_armed = ""
	rebuild()


## Aggiorna il contesto dalla selezione della mappa (solo le voci presenti).
func set_context(context: Dictionary, redraw := true) -> void:
	if context.has("provincia") and str(context["provincia"]) != "" and state.province(str(context["provincia"])) != null:
		province_id = str(context["provincia"])
	if int(context.get("esercito", 0)) != 0 and state.army(int(context["esercito"])) != null:
		army_id = int(context["esercito"])
		var c := state.commander_of(army_id)
		if c != null:
			character_id = c.id
	if int(context.get("agente", 0)) != 0 and state.agent(int(context["agente"])) != null:
		agent_id = int(context["agente"])
	if int(context.get("personaggio", 0)) != 0:
		character_id = int(context["personaggio"])
	if redraw and visible:
		rebuild()


func rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if state == null:
		return
	var view := get_viewport_rect().size if is_inside_tree() else Vector2(1920, 1080)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)
	root.add_child(_header())
	if _status != "":
		var st := label(_status)
		st.name = "StatoEditor"
		st.add_theme_color_override("font_color", UiTheme.INK_GOOD if _status_ok else UiTheme.INK_BAD)
		root.add_child(st)
	root.add_child(UiTheme.divider())
	_tabs = TabContainer.new()
	_tabs.name = "SchedeEditor"
	_tabs.custom_minimum_size = Vector2(minf(1180.0, view.x - 120.0), minf(720.0, view.y - 220.0))
	root.add_child(_tabs)
	_tabs.add_child(_scroll(TAB_NAMES[0], _tab_realms()))
	_tabs.add_child(_scroll(TAB_NAMES[1], _tab_province()))
	_tabs.add_child(_scroll(TAB_NAMES[2], GodEditorTabs.armies(self)))
	_tabs.add_child(_scroll(TAB_NAMES[3], GodEditorTabs.characters(self)))
	_tabs.add_child(_scroll(TAB_NAMES[4], GodEditorTabs.agents(self)))
	_tabs.add_child(_scroll(TAB_NAMES[5], _tab_diplomacy()))
	# il TabContainer registra le schede dopo l'aggiunta dei figli: la scheda corrente si fissa al frame dopo
	var wanted := clampi(_tab, 0, _tabs.get_child_count() - 1)
	_tabs.set_deferred("current_tab", wanted)
	_tabs.tab_changed.connect(func(i: int) -> void:
		if i != _tab:
			_armed = ""
		_tab = i)


func show_tab(index: int) -> void:
	_tab = clampi(index, 0, TAB_NAMES.size() - 1)
	if _tabs != null:
		_tabs.set_deferred("current_tab", _tab)


## Esito di un comando: messaggio in testa, mappa da ridisegnare, finestra rifatta.
func apply(result: Dictionary) -> void:
	_status_ok = bool(result.get("ok", false))
	_status = str(result.get("messaggio", "")) if _status_ok else str(result.get("errore", ""))
	_armed = ""
	if _status_ok:
		GameAudio.play_sfx("pergamena")
		changed.emit()
	rebuild()


## Pulsante irreversibile: il primo clic chiede conferma («Conferma: ...»), il secondo esegue.
func armed_button(key: String, text: String, action: Callable) -> Button:
	var b := button(Lang.t("Conferma: %s") % text if _armed == key else text, func() -> void:
		if _armed == key:
			action.call()
		else:
			_armed = key
			rebuild())
	b.add_theme_color_override("font_color", UiTheme.INK_BAD)
	return b


# --- intestazione --------------------------------------------------------------------------------------------------------


func _header() -> Control:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	var shield := AssetLibrary.faction_shield(AUROR_FACTION, false)
	if shield != null:
		head.add_child(UiTheme.picture(shield, Vector2(56, 56)))
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	var t := label(Lang.t("Editor del Dio Imperatore"))
	t.theme_type_variation = "Title"
	t.add_theme_color_override("font_color", UiTheme.TITLE_GOLD)
	titles.add_child(t)
	titles.add_child(label(Lang.t("A.D. %d · ogni modifica vale subito e resta nei salvataggi.") % state.year, true))
	var close := Button.new()
	close.text = Lang.t("Chiudi (F10)")
	close.pressed.connect(func() -> void: closed.emit())
	head.add_child(close)
	return head


# --- scheda Regni --------------------------------------------------------------------------------------------------------


func _tab_realms() -> VBoxContainer:
	var box := vbox()
	box.add_child(section(Lang.t("Regno")))
	var top := hbox()
	box.add_child(top)
	top.add_child(picker(GodEditorPicks.factions(state), realm_id, func(id: String) -> void: realm_id = id; _armed = ""; rebuild(),
		[Lang.t("In vita"), Lang.t("Scomparse")]))
	var f := state.faction(realm_id)
	if f == null:
		return box
	top.add_child(label(Lang.t("Tesoro: %d denari · province: %d · eserciti: %d · agenti: %d") % [f.treasury,
		state.provinces_of(f.id).size(), state.armies_of(f.id).size(), state.agents_of(f.id).size()], true))
	var money := hbox()
	box.add_child(money)
	var amount := spin(-GodEditor.TREASURY_MAX, GodEditor.TREASURY_MAX, f.treasury, 1000)
	money.add_child(amount)
	money.add_child(button(Lang.t("Imposta il tesoro"), func() -> void: apply(GodEditor.set_treasury(state, realm_id, int(amount.value))), true))
	money.add_child(button(Lang.t("+10.000"), func() -> void: apply(GodEditor.add_treasury(state, realm_id, 10000))))
	money.add_child(button(Lang.t("+100.000"), func() -> void: apply(GodEditor.add_treasury(state, realm_id, 100000))))
	var flags := hbox()
	box.add_child(flags)
	flags.add_child(check(Lang.t("Scomunicata"), f.excommunicated, func(on: bool) -> void: apply(GodEditor.set_excommunicated(state, realm_id, on))))
	if not f.is_player and f.id != GameState.REBEL and f.alive:
		flags.add_child(armed_button("cancella", Lang.t("Cancella %s dalla storia") % CampaignUiText.faction_name(f.id),
			func() -> void: apply(GodEditor.destroy_faction(state, realm_id))))
	box.add_child(section(Lang.t("Il mondo")))
	var world := hbox()
	box.add_child(world)
	world.add_child(check(Lang.t("Svela tutta la mappa"), GodEditor.reveals(state), func(on: bool) -> void: apply(GodEditor.set_reveal(state, on))))
	world.add_child(button(Lang.t("Pace universale"), func() -> void: apply(GodEditor.universal_peace(state))))
	box.add_child(label(Lang.t("Guerre in corso: %d · alleanze: %d · tregue: %d") % [state.wars.size(), state.alliances.size(), state.truces.size()], true))
	return box


# --- scheda Province -----------------------------------------------------------------------------------------------------


func _tab_province() -> VBoxContainer:
	var box := vbox()
	var top := hbox()
	box.add_child(top)
	top.add_child(picker(GodEditorPicks.provinces(state), province_id, func(id: String) -> void: province_id = id; rebuild()))
	var p := state.province(province_id)
	if p == null:
		return box
	top.add_child(button(Lang.t("Centra sulla mappa"), func() -> void: focus_region.emit(province_id)))
	box.add_child(section(Lang.t("Padrone e governo")))
	var own := hbox()
	box.add_child(own)
	own.add_child(label(Lang.t("Padrone: %s") % CampaignUiText.faction_name(p.owner)))
	var owner_pick := picker(GodEditorPicks.factions(state), p.owner, func(_id: String) -> void: pass, [Lang.t("In vita"), Lang.t("Scomparse")])
	own.add_child(owner_pick)
	own.add_child(button(Lang.t("Assegna la provincia"), func() -> void: apply(GodEditor.set_province_owner(state, province_id, owner_pick.selected_id)), true))
	var gov := hbox()
	box.add_child(gov)
	var tax := OptionButton.new()
	for lv in 5:
		tax.add_item(CampaignUiText.tax_name(lv), lv)
	tax.selected = p.tax_level
	tax.item_selected.connect(func(i: int) -> void: apply(GodEditor.set_tax(state, province_id, i)))
	gov.add_child(label(Lang.t("Tassa")))
	gov.add_child(tax)
	var loyal := spin(0, 200, p.loyalty)
	var zeal := spin(0, 100, p.zeal)
	gov.add_child(label(Lang.t("Lealtà")))
	gov.add_child(loyal)
	gov.add_child(label(Lang.t("Zelo")))
	gov.add_child(zeal)
	gov.add_child(button(Lang.t("Applica"), func() -> void:
		GodEditor.set_zeal(state, province_id, int(zeal.value))
		apply(GodEditor.set_loyalty(state, province_id, int(loyal.value)))))
	if state.is_besieged(p.id):
		gov.add_child(button(Lang.t("Togli l'assedio"), func() -> void: apply(GodEditor.lift_siege(state, province_id))))
	box.add_child(section(Lang.t("Fede")))
	var faith := hbox()
	box.add_child(faith)
	faith.add_child(label(Lang.t("Oggi: %s %d%%") % [CampaignUiReligion.religion_label(p.majority_religion()), roundi(p.religion_pct(p.majority_religion()))], true))
	var rel_pick := picker(GodEditorPicks.religions(), p.majority_religion(), func(_id: String) -> void: pass)
	faith.add_child(rel_pick)
	var pct := spin(0, 100, 100)
	faith.add_child(pct)
	faith.add_child(button(Lang.t("Converti"), func() -> void: apply(GodEditor.set_religion(state, province_id, rel_pick.selected_id, pct.value))))
	box.add_child(section(Lang.t("Merci e giacimenti")))
	var goods := hbox()
	box.add_child(goods)
	var region := state.campaign.region(p.id)
	if region != null and not region.resources.is_empty():
		goods.add_child(label(Lang.t("Della regione: %s") % ", ".join(region.resources), true))
	for good in p.extra_goods:
		var g := str(good)
		goods.add_child(button("%s  ×" % g, func() -> void: apply(GodEditor.set_good(state, province_id, g, false))))
	var good_edit := LineEdit.new()
	good_edit.placeholder_text = Lang.t("es. GOLD, SILK, IRON")
	good_edit.custom_minimum_size.x = 200
	goods.add_child(good_edit)
	goods.add_child(button(Lang.t("Aggiungi"), func() -> void: apply(GodEditor.set_good(state, province_id, good_edit.text, true))))
	box.add_child(section(Lang.t("Edifici")))
	box.add_child(button(Lang.t("Costruisci gratis tutto il costruibile"), func() -> void: apply(GodEditor.build_everything(state, province_id)), true))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	var spins := {}
	for family in state.buildings.families:
		var lv := p.level_of(family.id)
		if lv <= 0:
			continue
		grid.add_child(label(CampaignUiText.building_name(state, family.id, lv)))
		var sb := spin(0, family.level_count(), lv)
		spins[family.id] = sb
		grid.add_child(sb)
	if not spins.is_empty():
		box.add_child(button(Lang.t("Applica i livelli"), func() -> void:
			var last := {}
			for fam in spins:
				if int((spins[fam] as SpinBox).value) != p.level_of(str(fam)):
					last = GodEditor.set_building_level(state, province_id, str(fam), int((spins[fam] as SpinBox).value))
			apply(last if not last.is_empty() else GodEditor.ok(Lang.t("Nessun livello cambiato.")))))
	var add := hbox()
	box.add_child(add)
	var fam_pick := picker(GodEditorPicks.buildings(state), str(pending.get("edificio", "")), func(id: String) -> void: pending["edificio"] = id)
	add.add_child(fam_pick)
	var fam_lv := spin(1, 9, 1)
	add.add_child(fam_lv)
	add.add_child(button(Lang.t("Aggiungi l'edificio"), func() -> void: apply(GodEditor.set_building_level(state, province_id, fam_pick.selected_id, int(fam_lv.value)))))
	return box


# --- scheda Diplomazia ---------------------------------------------------------------------------------------------------


func _tab_diplomacy() -> VBoxContainer:
	var box := vbox()
	box.add_child(section(Lang.t("Rapporti tra due fazioni")))
	var pair := hbox()
	box.add_child(pair)
	pair.add_child(picker(GodEditorPicks.factions(state, false), realm_id, func(id: String) -> void: realm_id = id; rebuild()))
	pair.add_child(label(Lang.t("e")))
	pair.add_child(picker(GodEditorPicks.factions(state, false), other_id, func(id: String) -> void: other_id = id; rebuild()))
	if state.faction(realm_id) != null and state.faction(other_id) != null and realm_id != other_id:
		box.add_child(label(Lang.t("Oggi: %s") % _relation_text(realm_id, other_id), true))
	var acts := hbox()
	box.add_child(acts)
	for item in GodEditorPicks.relations():
		var kind := str(item["id"])
		acts.add_child(button(str(item["testo"]), func() -> void: apply(GodEditor.set_relation(state, realm_id, other_id, kind)), kind == "pace"))
	box.add_child(section(Lang.t("Guerre in corso")))
	var any := false
	for key in state.wars:
		var p := GameState.pair_of(str(key))
		if p.size() != 2:
			continue
		any = true
		var row := hbox()
		box.add_child(row)
		row.add_child(label("%s — %s" % [CampaignUiText.faction_name(p[0]), CampaignUiText.faction_name(p[1])]))
		var a := p[0]
		var b := p[1]
		row.add_child(button(Lang.t("Pace"), func() -> void: apply(GodEditor.set_relation(state, a, b, "pace"))))
	if not any:
		box.add_child(label(Lang.t("Nessuna guerra: il mondo è in pace."), true))
	return box


func _relation_text(a: String, b: String) -> String:
	if state.at_war(a, b):
		return Lang.t("Guerra")
	if state.is_allied(a, b):
		return Lang.t("Alleanza")
	if state.truce_until(a, b) > state.year:
		return Lang.t("Tregua fino al %d") % state.truce_until(a, b)
	return Lang.t("Pace")


# --- mattoni comuni (usati anche da GodEditorTabs) -----------------------------------------------------------------------


func _scroll(title: String, content: Control) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.name = Lang.t(title)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(content)
	return sc


func vbox() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	return v


func hbox() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	return h


func label(text: String, faint := false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	if faint:
		l.add_theme_color_override("font_color", UiTheme.INK_FAINT)
	return l


func section(text: String) -> Label:
	var l := label(text)
	l.add_theme_color_override("font_color", UiTheme.INK_TITLE)
	l.add_theme_font_size_override("font_size", UiTheme.SUBTITLE_SIZE)
	return l


func button(text: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN   # un pulsante da solo in colonna non si allarga a tutta la scheda
	if primary:
		UiTheme.style_primary(b)
	return b


func spin(lo: int, hi: int, value: int, arrow_step := 1) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 1
	s.custom_arrow_step = arrow_step   # le frecce saltano di arrow_step, il valore resta libero (es. 99.999 denari)
	s.value = value
	s.rounded = true
	s.custom_minimum_size.x = 96
	return s


func check(text: String, on: bool, action: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.toggled.connect(action)
	return c


func picker(items: Array, current: String, on_pick: Callable, groups: Array[String] = []) -> SearchSelect:
	var p := SearchSelect.new()
	p.setup(items, current, groups)
	p.item_chosen.connect(on_pick)
	return p
