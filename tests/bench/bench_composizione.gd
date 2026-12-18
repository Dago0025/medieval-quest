extends SceneTree
## Banco della composizione degli eserciti dell'IA (ADR-234/235). Non e' un test: misura.
## Uso: godot --headless --script res://tests/bench/bench_composizione.gd -- anni=30 ruoli=si composizione=si seme=7
## Stampa le quote di pile per ruolo (eserciti di terra delle fazioni, ribelli e crociate esclusi) e le battaglie vinte
## dagli eserciti con cavalleria/tiro/macchine.

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var parts := str(a).split("=", true, 1)
		if parts.size() == 2:
			args[parts[0]] = parts[1]
	var years := int(args.get("anni", "30"))
	var seed_value := int(args.get("seme", "7"))
	Scenario.set_auror(false)
	var data := Scenario.load_startpos()
	var units := Scenario.load_units(GameFiles.prod_file(data.unit_prod_file))
	var buildings := Scenario.load_buildings(GameFiles.prod_file(data.building_prod_file))
	var rules := Rules.load_file()
	Scenario.apply_rules(rules)
	rules.combat.roles.on = str(args.get("ruoli", "si")) == "si"
	var names_file := data.name_data_basename()
	if names_file == "":
		names_file = HeroesLoader.DEFAULT_FILE
	var heroes := Scenario.load_heroes(GameFiles.heroes_file(names_file))
	var s := GameSetup.new_game(data, units, buildings, rules, seed_value, heroes)
	for f in s.factions:
		f.is_player = false
	var ai_rules := AiRules.load_file(AiRules.DEFAULT_PATH)
	ai_rules.composition["attiva"] = str(args.get("composizione", "si")) == "si"
	var started := Time.get_ticks_msec()
	print("composizione: ruoli %s, quote %s, seme %d" % [rules.combat.roles.on, ai_rules.composition["attiva"], seed_value])
	print("   " + _line(s))
	var played := 0
	while played < years and not s.is_game_over():
		AiController.plan_year(s, "", ai_rules)
		var res := TurnProcessor.end_year(s)
		s.ai_orders_horde = false
		if not bool(res["ok"]):
			break
		played += 1
		if played % 10 == 0:
			print("   " + _line(s))
		if Time.get_ticks_msec() - started > 160000:
			print("   INTERROTTA")
			break
	quit(0)


func _line(s: GameState) -> String:
	var counts := {}
	for r in CombatRoles.ROLES:
		counts[r] = 0
	var total := 0
	for a in s.armies:
		if a.is_fleet or a.faction == GameState.REBEL or a.is_crusade():
			continue
		for st in a.stacks:
			var role := CombatRoles.role_of(s.units.get_unit(st.unit_id))
			if counts.has(role):
				counts[role] += 1
				total += 1
	var parts := PackedStringArray()
	for r in CombatRoles.ROLES:
		parts.append("%s %.0f%%" % [r, 100.0 * float(counts[r]) / maxf(1.0, float(total))])
	var camps := 0
	var castle_camps := 0
	for f in s.factions:
		for c in f.ai_campaigns:
			camps += 1
			if Combat.castle_level(s, str(c.get("bersaglio", ""))) > 0:
				castle_camps += 1
	var can_engines := 0
	for p in s.provinces:
		if p.owner == "" or p.owner == GameState.REBEL:
			continue
		for u in s.units.land_for(p.owner):
			if u.is_artillery() and u.available_in_period(s.era) and GameCommands.requirements_met(u.requires, p, s.buildings):
				can_engines += 1
				break
	return "anno %d: pile %d | %s | macchine %d, campagne %d (contro castelli %d), province che arruolano macchine %d, assedi %d" % [s.year, total, ", ".join(parts), counts["macchine"], camps, castle_camps, can_engines, s.sieges.size()]
