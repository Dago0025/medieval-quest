extends SceneTree
## Rifa' l'arrivo dell'Orda d'Oro in un salvataggio con le regole attuali (09/12/2026: tre armate complete invece di 8 pile).
## Uso: godot --headless --script res://tools/rifai_orda.gd -- <nome del salvataggio> [<nome di uscita>]
## Toglie gli eserciti dell'Orda, ripete `EventProcessor._horde_arrives` come nell'anno d'arrivo e salva.


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("manca il nome del salvataggio")
		quit(1)
		return
	var save_name := args[0]
	var out_name := args[1] if args.size() > 1 else save_name
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.path_of(save_name)))
	if typeof(raw) != TYPE_DICTIONARY:
		push_error("salvataggio illeggibile: %s" % SaveGame.path_of(save_name))
		quit(1)
		return
	Scenario.set_from_id(SaveGame.scenario_of(raw))
	var data := Scenario.load_startpos()
	var units := Scenario.load_units(GameFiles.prod_file(data.unit_prod_file))
	var buildings := Scenario.load_buildings(GameFiles.prod_file(data.building_prod_file))
	var rules := Rules.load_file()
	Scenario.apply_rules(rules)
	var names_file := data.name_data_basename()
	if names_file == "":
		names_file = HeroesLoader.DEFAULT_FILE
	var heroes := Scenario.load_heroes(GameFiles.heroes_file(names_file))
	var r := SaveGame.load_file(save_name, data, units, buildings, rules, heroes)
	if not bool(r["ok"]):
		push_error(str(r["errore"]))
		quit(1)
		return
	var state: GameState = r["stato"]
	var ev := state.rules.events
	var f := state.faction(ev.horde_faction)
	var old_men := 0
	var removed := 0
	for a in state.armies_of(f.id):
		old_men += a.men_total()
		state.remove_army(a)
		removed += 1
	print("tolti %d eserciti dell'Orda (%d uomini); anno %d, arrivo %s" % [removed, old_men, state.year, str(state.horde.get("arrivo", "?"))])
	var year := state.year
	var arrival := int(state.horde.get("arrivo", ev.horde_year))
	var kept_events := state.events.duplicate()
	state.year = arrival
	state.events.clear()
	EventProcessor._horde_arrives(state, ev, f)
	var new_events := state.events.duplicate()
	state.year = year
	for a in state.armies_of(f.id):
		a.arrived_year = year   # possono muovere quest'anno, come le pile di prima
	state.events = kept_events
	for e in new_events:
		if str(e.get("tipo", "")) == GameState.EV_WAR_DECLARED:
			state.events.append(e)
		print("   ", str(e.get("testo", "")))
	var men := 0
	for a in state.armies_of(f.id):
		men += a.men_total()
		var kinds := {}
		for st in a.stacks:
			kinds[st.unit_id] = int(kinds.get(st.unit_id, 0)) + 1
		print("   armata %d in %s: %d pile %s" % [a.id, a.region, a.stacks.size(), str(kinds)])
	print("Orda ora: %d armate, %d uomini; guerre: %s" % [state.armies_of(f.id).size(), men, str(state.wars_of(f.id) if state.has_method("wars_of") else "")])
	var w := SaveGame.save_file(state, out_name)
	print("salvato: ", w)
	quit(0 if bool(w["ok"]) else 1)
