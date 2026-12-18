extends SceneTree
## Banco degli agenti dell'IA (13/12/2026, domande di Federico: «le IA non smettano di creare agenti perche' muoiono di
## vecchiaia» e «non ho mai incontrato spie o assassini di altre fazioni: le IA li usano?»). Non e' un test: misura.
## Partita giocata tutta dall'IA. Ogni `passo` anni: agenti vivi per tipo e fazioni che ne hanno; in fondo gli eventi
## degli agenti di tutta la partita (reclutati per tipo, missioni di spie e assassini, catture, morti di vecchiaia) e quelli
## contro la fazione `contro` (quella che giocheresti).
##   godot --headless --script res://tests/bench/bench_agenti.gd -- seme=20261213 anni=120 passo=20 contro=FN_BYZANTINE

const TIME_LIMIT_MS := 165000
const KINDS := ["predoni_comparsi", "carovana_depredata", "pirati_comparsi", "pirati_razzia", "banda_sconfitta", "carovanieri_chiedono", "patto_carovanieri", "carovana_oro"]

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var parts := str(a).split("=", true, 1)
		if parts.size() == 2:
			args[parts[0]] = parts[1]
	var seed_value := int(args.get("seme", "20261213"))
	var years := int(args.get("anni", "120"))
	var step := int(args.get("passo", "20"))
	var against := str(args.get("contro", "FN_BYZANTINE"))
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
	var totals := {}
	var loot := 0
	var started := Time.get_ticks_msec()
	var played := 0
	while played < years and not s.is_game_over():
		AiController.plan_year(s, "", ai_rules)
		var res := TurnProcessor.end_year(s)
		s.ai_orders_horde = false
		if not bool(res["ok"]):
			print("errore all'anno %d: %s" % [s.year, str(res["errori"])])
			break
		played += 1
		for e in s.events:
			var k := str(e.get("tipo", ""))
			if KINDS.has(k):
				totals[k] = int(totals.get(k, 0)) + 1
				if k == "banda_sconfitta":
					loot += int(e.get("bottino", 0))
		if played % step == 0:
			var pred := 0
			var pir := 0
			for key in s.bands:
				if str(s.bands[key]["tipo"]) == "pirati":
					pir += 1
				else:
					pred += 1
			print("anno %d: predoni %d, pirati %d, eventi %s" % [s.year, pred, pir, str(totals)])
		if Time.get_ticks_msec() - started > TIME_LIMIT_MS:
			print("INTERROTTA dopo %d anni" % played)
			break
	print("RIEPILOGO %d anni in %.1f s, bottino recuperato %d: %s" % [played, float(Time.get_ticks_msec() - started) / 1000.0, loot, str(totals)])
	quit(0)
