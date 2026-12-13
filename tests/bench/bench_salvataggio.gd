extends SceneTree
## Banco su un salvataggio (13/12/2026): carica il salvataggio, fa giocare a tutte le fazioni l'IA per `anni` anni e stampa ogni
## anno, per la fazione `fazione`, province, flotte (navi), eserciti, tesoro, navi in coda e ultimi ordini dell'IA.
##   godot --headless --script res://tests/bench/bench_salvataggio.gd -- salvataggio=rapido anni=10 fazione=FN_BYZANTINE

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var parts := str(a).split("=", true, 1)
		if parts.size() == 2:
			args[parts[0]] = parts[1]
	var save_name := str(args.get("salvataggio", "rapido"))
	var years := int(args.get("anni", "10"))
	var fid := str(args.get("fazione", "FN_BYZANTINE"))
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.path_of(save_name)))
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
		print("errore: ", r["errore"])
		quit(1)
		return
	var s: GameState = r["stato"]
	for f in s.factions:
		f.is_player = false
	var ai_rules := AiRules.load_file(AiRules.DEFAULT_PATH)
	_print(s, fid)
	for i in years:
		var report := AiController.plan_year(s, "", ai_rules, true)
		for line in report["registro"]:
			if str(line).contains(fid):
				print("   ", line)
		var res := TurnProcessor.end_year(s)
		s.ai_orders_horde = false
		if not bool(res["ok"]):
			print("errore all'anno %d" % s.year)
			break
		_print(s, fid)
	# diagnosi degli sbarchi: destinazioni via mare del primo esercito, proprietario, attaccabile, rapporto di forza
	var ctx := AiContext.build(s, ai_rules, "")
	var pd := AiPlan.create(ctx, fid, AiProfiles.effective(ctx, fid))
	AiThreat.build(pd)
	for a in s.armies_of(fid):
		if a.is_fleet:
			continue
		print("esercito %d in %s: imbarco '%s', liberi %d" % [a.id, a.region, GameCommands.embark_problem(s, fid, a.region), AiWar.spare(pd, a.region).size()])
		for dest in GameCommands.sea_destinations(s, fid, a.id):
			var owner := ctx.owner_of(dest)
			var defence := AiForce.defenders(ctx, dest, fid)
			print("   %s di %s: %s, rapporto %.2f (soglia %.2f)" % [dest, owner, AiPolicy.attackable(pd, owner), AiForce.ratio(AiForce.sum_force(ctx, [a]), float(defence["totale"])), AiPolicy.threshold_for(pd, AiPolicy.attackable(pd, owner)) * pd.rules.naval_factor if AiPolicy.attackable(pd, owner) != "" else 0.0])
		break
	quit(0)


func _print(s: GameState, fid: String) -> void:
	var f := s.faction(fid)
	var provs := PackedStringArray()
	var queued := 0
	for p in s.provinces_of(fid):
		provs.append(p.id)
		for q in p.unit_queue:
			var u := s.units.get_unit(q.key)
			if u != null and u.is_ship():
				queued += 1
	var fleets := PackedStringArray()
	var armies := PackedStringArray()
	for a in s.armies_of(fid):
		if a.is_fleet:
			fleets.append("%s:%d%s" % [a.region, a.stacks.size(), ("->" + ",".join(a.path)) if not a.path.is_empty() else ""])
		else:
			armies.append("%s:%d%s" % [a.region, a.stacks.size(), ("->" + ",".join(a.path)) if not a.path.is_empty() else ""])
	print("%d %s tesoro %d · province %s · flotte %s · navi in coda %d · eserciti %s" % [s.year, fid, f.treasury if f != null else 0, ",".join(provs), ",".join(fleets), queued, ",".join(armies)])
