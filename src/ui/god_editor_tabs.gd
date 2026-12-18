class_name GodEditorTabs
extends RefCounted
## Schede Eserciti, Personaggi e Agenti dell'editor del Dio Imperatore (17/12/2026); i mattoni (pulsanti, selettori,
## conferme) sono quelli della finestra GodEditorWindow.


# --- Eserciti ------------------------------------------------------------------------------------------------------------


static func armies(w: GodEditorWindow) -> VBoxContainer:
	var s := w.state
	var box := w.vbox()
	var top := w.hbox()
	box.add_child(top)
	var pick := w.picker(GodEditorPicks.armies(s), str(w.army_id), func(id: String) -> void:
		w.army_id = int(id)
		var c := s.commander_of(w.army_id)
		if c != null:
			w.character_id = c.id
		w.rebuild())
	pick.custom_minimum_size.x = 520
	top.add_child(pick)
	var a := s.army(w.army_id)
	if a != null and not a.stacks.is_empty():
		top.add_child(w.button(Lang.t("Centra sulla mappa"), func() -> void: w.focus_region.emit(a.region)))
		_army_detail(w, box, a)
	else:
		box.add_child(w.label(Lang.t("Scegli un esercito o una flotta, oppure selezionane uno sulla mappa."), true))
	_new_army(w, box)
	return box


static func _army_detail(w: GodEditorWindow, box: VBoxContainer, a: Army) -> void:
	var s := w.state
	box.add_child(w.label(Lang.t("%s di %s, %d uomini.") % [GodEditorPicks.army_label(s, a), CampaignUiText.faction_name(a.faction), a.men_total()], true))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	for head in [Lang.t("Unità"), Lang.t("Uomini"), Lang.t("Esperienza"), Lang.t("Armi"), Lang.t("Armatura"), ""]:
		grid.add_child(w.label(head, true))
	var rows: Array = []
	for i in a.stacks.size():
		var st := a.stacks[i]
		grid.add_child(w.label(CampaignUiText.unit_name(st.unit_id)))
		var men := w.spin(1, maxi(1, StackMerge.full_men(s, st)) * 4, st.men)
		var val := w.spin(0, s.rules.combat.valour_max, st.value)
		var wpn := w.spin(0, GodEditorForces.MAX_WEAPON, st.weapon)
		var arm := w.spin(0, GodEditorForces.MAX_ARMOUR, st.armour)
		for sb in [men, val, wpn, arm]:
			grid.add_child(sb)
		var idx := i
		grid.add_child(w.button(Lang.t("Togli"), func() -> void: w.apply(GodEditorForces.remove_stack(s, a.id, idx))))
		rows.append([men, val, wpn, arm])
	var acts := w.hbox()
	box.add_child(acts)
	acts.add_child(w.button(Lang.t("Applica le modifiche"), func() -> void:
		for i in rows.size():
			var r: Array = rows[i]
			GodEditorForces.edit_stack(s, a.id, i, int(r[0].value), int(r[1].value), int(r[2].value), int(r[3].value))
		w.apply(GodEditor.ok(Lang.t("Unità aggiornate.")))))
	acts.add_child(w.button(Lang.t("Potenzia al massimo"), func() -> void: w.apply(GodEditorForces.empower_army(s, a.id))))
	acts.add_child(w.armed_button("dissolvi", Lang.t("Dissolvi"), func() -> void:
		w.apply(GodEditorForces.remove_army(s, a.id))))
	var add := w.hbox()
	box.add_child(add)
	var unit_pick := w.picker(GodEditorPicks.units(s, a.is_fleet), str(w.pending.get("aggiungi", "")), func(id: String) -> void: w.pending["aggiungi"] = id)
	add.add_child(unit_pick)
	var count := w.spin(1, s.rules.max_stacks, 1)
	add.add_child(count)
	add.add_child(w.button(Lang.t("Aggiungi unità"), func() -> void:
		w.apply(GodEditorForces.add_stacks(s, a.id, unit_pick.selected_id, int(count.value)))))
	box.add_child(w.section(Lang.t("Posizione e bandiera")))
	var move := w.hbox()
	box.add_child(move)
	var where := w.picker(GodEditorPicks.regions(s, a.is_fleet), a.region, func(_id: String) -> void: pass)
	move.add_child(where)
	move.add_child(w.button(Lang.t("Trasporta qui"), func() -> void: w.apply(GodEditorForces.teleport_army(s, a.id, where.selected_id))))
	var flag := w.picker(GodEditorPicks.factions(s), a.faction, func(_id: String) -> void: pass, [Lang.t("In vita"), Lang.t("Scomparse")])
	move.add_child(flag)
	move.add_child(w.button(Lang.t("Cambia bandiera"), func() -> void: w.apply(GodEditorForces.set_army_owner(s, a.id, flag.selected_id))))


static func _new_army(w: GodEditorWindow, box: VBoxContainer) -> void:
	var s := w.state
	box.add_child(w.section(Lang.t("Nuovo esercito o flotta")))
	var fleet := bool(w.pending.get("flotta", false))
	var row := w.hbox()
	box.add_child(row)
	var kind := OptionButton.new()
	kind.add_item(Lang.t("Esercito"), 0)
	kind.add_item(Lang.t("Flotta"), 1)
	kind.selected = 1 if fleet else 0
	kind.item_selected.connect(func(i: int) -> void:
		w.pending["flotta"] = i == 1
		w.pending.erase("unita")
		w.pending.erase("regione_nuova")
		w.rebuild())
	row.add_child(kind)
	var fac := w.picker(GodEditorPicks.factions(s), str(w.pending.get("fazione", w.player_id)), func(id: String) -> void: w.pending["fazione"] = id,
		[Lang.t("In vita"), Lang.t("Scomparse")])
	row.add_child(fac)
	var where_default := str(w.pending.get("regione_nuova", "" if fleet else w.province_id))
	var where := w.picker(GodEditorPicks.regions(s, fleet), where_default, func(id: String) -> void: w.pending["regione_nuova"] = id)
	row.add_child(where)
	var row2 := w.hbox()
	box.add_child(row2)
	var unit := w.picker(GodEditorPicks.units(s, fleet), str(w.pending.get("unita", "")), func(id: String) -> void: w.pending["unita"] = id)
	row2.add_child(unit)
	row2.add_child(w.label(Lang.t("Quante")))
	var count := w.spin(1, s.rules.max_stacks, 4)
	row2.add_child(count)
	row2.add_child(w.label(Lang.t("Esperienza")))
	var val := w.spin(0, s.rules.combat.valour_max, 0)
	row2.add_child(val)
	row2.add_child(w.button(Lang.t("Crea"), func() -> void:
		var r := GodEditorForces.spawn_army(s, fac.selected_id, where.selected_id, unit.selected_id, int(count.value), int(val.value))
		if bool(r.get("ok", false)):
			w.army_id = int(r["esercito"])
		w.apply(r)))


# --- Personaggi ----------------------------------------------------------------------------------------------------------


static func characters(w: GodEditorWindow) -> VBoxContainer:
	var s := w.state
	var box := w.vbox()
	var top := w.hbox()
	box.add_child(top)
	top.add_child(w.picker(GodEditorPicks.characters(s), str(w.character_id), func(id: String) -> void: w.character_id = int(id); w.rebuild()))
	var c := GodEditorForces._character(s, w.character_id)
	if c != null:
		top.add_child(w.button(Lang.t("Centra sulla mappa"), func() -> void: w.focus_region.emit(s.character_region(c))))
		_character_detail(w, box, c)
	_new_general(w, box)
	return box


static func _character_detail(w: GodEditorWindow, box: VBoxContainer, c: Character) -> void:
	var s := w.state
	box.add_child(w.label(Lang.t("%s · %s di %s · %d anni") % [c.full_name(), CampaignUiText.character_role_text(s, c).capitalize(),
		CampaignUiText.faction_name(c.faction), c.age(s.year)], true))
	box.add_child(w.section(Lang.t("Doti")))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 12)
	box.add_child(grid)
	var attrs := [[Character.ATTR_COMMAND, Lang.t("Comando")], [Character.ATTR_DREAD, Lang.t("Terrore")], [Character.ATTR_PIETY, Lang.t("Pietà")],
		[Character.ATTR_ACUMEN, Lang.t("Acume")], [Character.ATTR_LOYALTY, Lang.t("Lealtà")], [Character.ATTR_INFLUENCE, Lang.t("Influenza")]]
	var spins := {}
	for item in attrs:
		grid.add_child(w.label(str(item[1])))
		var sb := w.spin(0, s.rules.dynasty.max_attribute, c.base_value(str(item[0])))
		spins[str(item[0])] = sb
		grid.add_child(sb)
	var acts := w.hbox()
	box.add_child(acts)
	acts.add_child(w.button(Lang.t("Applica le doti"), func() -> void:
		for attr in spins:
			GodEditorForces.set_attribute(s, c.id, str(attr), int((spins[attr] as SpinBox).value))
		w.apply(GodEditor.ok(Lang.t("Doti di %s aggiornate.") % c.full_name()))))
	acts.add_child(w.button(Lang.t("Tutte le doti al massimo"), func() -> void: w.apply(GodEditorForces.max_character(s, c.id))))
	box.add_child(w.section(Lang.t("Vita e nome")))
	var life := w.hbox()
	box.add_child(life)
	var age := w.spin(0, 150, c.age(s.year))
	life.add_child(w.label(Lang.t("Età")))
	life.add_child(age)
	life.add_child(w.button(Lang.t("Applica l'età"), func() -> void: w.apply(GodEditorForces.set_age(s, c.id, int(age.value)))))
	life.add_child(w.check(Lang.t("Immortale"), GodEditorForces.is_immortal(c), func(on: bool) -> void: w.apply(GodEditorForces.set_immortal(s, c.id, on))))
	if c.role != Character.ROLE_LEADER:
		life.add_child(w.armed_button("muore", Lang.t("Fallo morire"), func() -> void: w.apply(GodEditorForces.kill_character(s, c.id))))
	var names := w.hbox()
	box.add_child(names)
	var fore := LineEdit.new()
	fore.text = c.forename
	fore.custom_minimum_size.x = 200
	var sur := LineEdit.new()
	sur.text = c.surname
	sur.placeholder_text = Lang.t("cognome")
	sur.custom_minimum_size.x = 200
	names.add_child(fore)
	names.add_child(sur)
	names.add_child(w.button(Lang.t("Rinomina"), func() -> void: w.apply(GodEditorForces.rename_character(s, c.id, fore.text, sur.text))))
	box.add_child(w.section(Lang.t("Vizi e virtù")))
	var vgrid := GridContainer.new()
	vgrid.columns = 4
	vgrid.add_theme_constant_override("h_separation", 12)
	box.add_child(vgrid)
	var vspins := {}
	for chain in c.vnv:
		if not s.rules.vnv.has_chain(str(chain)):
			continue
		vgrid.add_child(w.label(CampaignUiText.vnv_label(s, str(chain), int(c.vnv[chain]))))
		var sb := w.spin(0, s.rules.vnv.level_count(str(chain)), int(c.vnv[chain]))
		vspins[str(chain)] = sb
		vgrid.add_child(sb)
	if not vspins.is_empty():
		box.add_child(w.button(Lang.t("Applica vizi e virtù"), func() -> void:
			for chain in vspins:
				GodEditorForces.set_vnv(s, c.id, str(chain), int((vspins[chain] as SpinBox).value))
			w.apply(GodEditor.ok(Lang.t("Vizi e virtù di %s aggiornati.") % c.full_name()))))
	var add := w.hbox()
	box.add_child(add)
	var vpick := w.picker(GodEditorPicks.vnv_chains(s), str(w.pending.get("vnv", "")), func(id: String) -> void: w.pending["vnv"] = id)
	add.add_child(vpick)
	var vlv := w.spin(1, 9, 1)
	add.add_child(vlv)
	add.add_child(w.button(Lang.t("Aggiungi"), func() -> void: w.apply(GodEditorForces.set_vnv(s, c.id, vpick.selected_id, int(vlv.value)))))


static func _new_general(w: GodEditorWindow, box: VBoxContainer) -> void:
	var s := w.state
	box.add_child(w.section(Lang.t("Nuovo generale")))
	var row := w.hbox()
	box.add_child(row)
	var fac := w.picker(GodEditorPicks.factions(s, false), str(w.pending.get("fazione_gen", w.player_id)), func(id: String) -> void: w.pending["fazione_gen"] = id)
	row.add_child(fac)
	var where := w.picker(GodEditorPicks.provinces(s), str(w.pending.get("provincia_gen", w.province_id)), func(id: String) -> void: w.pending["provincia_gen"] = id)
	row.add_child(where)
	row.add_child(w.button(Lang.t("Crea il generale"), func() -> void:
		var r := GodEditorForces.spawn_general(s, fac.selected_id, where.selected_id)
		if bool(r.get("ok", false)):
			w.character_id = int(r["personaggio"])
		w.apply(r)))


# --- Agenti --------------------------------------------------------------------------------------------------------------


static func agents(w: GodEditorWindow) -> VBoxContainer:
	var s := w.state
	var box := w.vbox()
	var top := w.hbox()
	box.add_child(top)
	top.add_child(w.picker(GodEditorPicks.agents(s), str(w.agent_id), func(id: String) -> void: w.agent_id = int(id); w.rebuild()))
	var a := s.agent(w.agent_id)
	if a != null:
		top.add_child(w.button(Lang.t("Centra sulla mappa"), func() -> void: w.focus_region.emit(a.region)))
		box.add_child(w.label(Lang.t("%s di %s, valore %d.") % [CampaignUiAgents.title(a), CampaignUiText.faction_name(a.faction), a.valour], true))
		var row := w.hbox()
		box.add_child(row)
		var val := w.spin(0, s.rules.agents.max_valour, a.valour)
		row.add_child(w.label(Lang.t("Valore")))
		row.add_child(val)
		row.add_child(w.button(Lang.t("Applica"), func() -> void: w.apply(GodEditorForces.set_agent_valour(s, a.id, int(val.value)))))
		var where := w.picker(GodEditorPicks.provinces(s), a.region, func(_id: String) -> void: pass)
		row.add_child(where)
		row.add_child(w.button(Lang.t("Sposta qui"), func() -> void: w.apply(GodEditorForces.teleport_agent(s, a.id, where.selected_id))))
		row.add_child(w.armed_button("congeda", Lang.t("Congeda per sempre"), func() -> void: w.apply(GodEditorForces.remove_agent(s, a.id))))
	box.add_child(w.section(Lang.t("Nuovo agente")))
	var row2 := w.hbox()
	box.add_child(row2)
	var fac := w.picker(GodEditorPicks.factions(s, false), str(w.pending.get("fazione_ag", w.player_id)), func(id: String) -> void: w.pending["fazione_ag"] = id)
	row2.add_child(fac)
	var where2 := w.picker(GodEditorPicks.provinces(s), str(w.pending.get("provincia_ag", w.province_id)), func(id: String) -> void: w.pending["provincia_ag"] = id)
	row2.add_child(where2)
	var kind := w.picker(GodEditorPicks.agent_types(s), str(w.pending.get("tipo_ag", AgentState.EMISSARY)), func(id: String) -> void: w.pending["tipo_ag"] = id,
		[Lang.t("Agenti"), Lang.t("Religiosi")])
	row2.add_child(kind)
	var val2 := w.spin(0, s.rules.agents.max_valour, s.rules.agents.max_valour)
	row2.add_child(val2)
	row2.add_child(w.button(Lang.t("Crea l'agente"), func() -> void:
		var r := GodEditorForces.spawn_agent(s, fac.selected_id, where2.selected_id, kind.selected_id, int(val2.value))
		if bool(r.get("ok", false)):
			w.agent_id = int(r["agente"])
		w.apply(r)))
	return box
