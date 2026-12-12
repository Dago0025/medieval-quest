extends SceneTree
## Banco dell'economia dell'IA (12/12/2026, richiesta di Federico: «verificare sviluppo edifici e non accumulo oro senza
## utilizzo da parte delle IA»). Non e' un test: misura. Partita giocata tutta dall'IA (nessun giocatore), scenario
## storico. Ogni `passo` anni stampa per fazione viva: tesoro, reddito netto dell'ultimo anno, spese dell'ultimo anno per
## voce, livelli di edifici costruiti, edifici in coda, province. In fondo: fazioni che accumulano (tesoro > soglia e in
## crescita senza spese).
##   godot --headless --script res://tests/bench/bench_economia_ia.gd -- seme=20261212 anni=60 passo=20 soglia=20000

const TIME_LIMIT_MS := 170000

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var parts := str(a).split("=", true, 1)
		if parts.size() == 2:
			args[parts[0]] = parts[1]
	var seed_value := int(args.get("seme", "20261212"))
	var years := int(args.get("anni", "60"))
	var step := int(args.get("passo", "20"))
	var threshold := int(args.get("soglia", "20000"))
	Scenario.set_auror(str(args.get("auror", "no")) == "si")
	var data := Scenario.load_startpos()
	var units := Scenario.load_units(GameFiles.prod_file(data.unit_prod_file))
	var buildings := Scenario.load_buildings(GameFiles.prod_file(data.building_prod_file))
	var rules := Rules.load_file()
	Scenario.apply_rules(rules)
	var names_file := data.name_data_basename()
	if names_file == "":
		names_file = HeroesLoader.DEFAULT_FILE
	var heroes := Scenario.load_heroes(GameFiles.heroes_file(names_file))
	var s := GameSetup.new_game(data, units, buildings, rules, seed_value, heroes)
	for f in s.factions:
		f.is_player = false
	var ai_rules := AiRules.load_file(AiRules.DEFAULT_PATH)
	var history := {}
	var started := Time.get_ticks_msec()
	var played := 0
	_print(s, history)
	while played < years and not s.is_game_over():
		AiController.plan_year(s, "", ai_rules)
		var res := TurnProcessor.end_year(s)
		s.ai_orders_horde = false
		if not bool(res["ok"]):
			print("errore all'anno %d: %s" % [s.year, str(res["errori"])])
			break
		played += 1
		for f in s.factions:
			if f.alive:
				(history.get_or_add(f.id, []) as Array).append(f.treasury)
		if played % step == 0:
			_print(s, history)
		if Time.get_ticks_msec() - started > TIME_LIMIT_MS:
			print("INTERROTTA al limite di tempo dopo %d anni" % played)
			break
	print("RIEPILOGO %d anni in %.1f s" % [played, float(Time.get_ticks_msec() - started) / 1000.0])
	var hoarders := PackedStringArray()
	for fid in history:
		var h: Array = history[fid]
		if h.size() >= 10 and int(h[-1]) > threshold and int(h[-1]) > int(h[-10]):
			hoarders.append("%s %d (10 anni fa %d)" % [fid, int(h[-1]), int(h[-10])])
	print("ACCUMULANO (tesoro > %d e in crescita negli ultimi 10 anni): %s" % [threshold, ", ".join(hoarders) if not hoarders.is_empty() else "nessuna"])
	quit(0)


func _print(s: GameState, _history: Dictionary) -> void:
	print("== anno %d" % s.year)
	var rows := []
	for f in s.factions:
		if not f.alive or f.id == GameState.REBEL:
			continue
		var levels := 0
		var queued := 0
		var provs := s.provinces_of(f.id)
		for p in provs:
			for k in p.buildings:
				levels += int(p.buildings[k])
			queued += p.building_queue.size()
		var spese: Dictionary = f.last_income.get("spese", {})
		rows.append([f.treasury, "%-18s tesoro %7d saldo %6d  prov %3d  edifici %4d (%.1f/prov) in coda %3d  spese %s" % [
			f.id, f.treasury, int(f.last_income.get("saldo", 0)), provs.size(), levels, float(levels) / maxf(1.0, float(provs.size())), queued, str(spese)]])
	rows.sort_custom(func(a, b): return int(a[0]) > int(b[0]))
	for r in rows:
		print("  " + str(r[1]))
