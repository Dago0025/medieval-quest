extends SceneTree
## Banco degli agenti dell'IA (13/12/2026, domande di Federico: «le IA non smettano di creare agenti perche' muoiono di
## vecchiaia» e «non ho mai incontrato spie o assassini di altre fazioni: le IA li usano?»). Non e' un test: misura.
## Partita giocata tutta dall'IA. Ogni `passo` anni: agenti vivi per tipo e fazioni che ne hanno; in fondo gli eventi
## degli agenti di tutta la partita (reclutati per tipo, missioni di spie e assassini, catture, morti di vecchiaia) e quelli
## contro la fazione `contro` (quella che giocheresti).
##   godot --headless --script res://tests/bench/bench_agenti.gd -- seme=20261213 anni=120 passo=20 contro=FN_BYZANTINE

const TIME_LIMIT_MS := 165000
const KINDS := ["agente_reclutato", "assassinio", "assassinio_fallito", "spionaggio", "malcontento", "sabotaggio", "porte_aperte",
	"corruzione", "agente_catturato", "missione_fallita", "agente_morto_vecchiaia"]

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
	var hit := {}
	var recruited := {}
	var started := Time.get_ticks_msec()
	var played := 0
	_print(s)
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
			if not KINDS.has(k):
				continue
			totals[k] = int(totals.get(k, 0)) + 1
			if k == "agente_reclutato":
				var t := str(e.get("tipo_agente", ""))
				recruited[t] = int(recruited.get(t, 0)) + 1
			var victim := str(e.get("con", e.get("bersaglio_fazione", "")))
			var region := str(e.get("regione", ""))
			var p := s.province(region)
			if k != "agente_reclutato" and k != "agente_morto_vecchiaia" and str(e.get("fazione", "")) != against and (victim == against or (p != null and p.owner == against)):
				hit[k] = int(hit.get(k, 0)) + 1
		if played % step == 0:
			_print(s)
		if Time.get_ticks_msec() - started > TIME_LIMIT_MS:
			print("INTERROTTA al limite di tempo dopo %d anni" % played)
			break
	print("RIEPILOGO %d anni in %.1f s" % [played, float(Time.get_ticks_msec() - started) / 1000.0])
	print("EVENTI %s" % str(totals))
	print("RECLUTATI %s" % str(recruited))
	print("CONTRO %s (nelle sue terre o sui suoi personaggi): %s" % [against, str(hit)])
	quit(0)


func _print(s: GameState) -> void:
	var by_type := {}
	var factions := {}
	for a in s.agents:
		by_type[a.type_name] = int(by_type.get(a.type_name, 0)) + 1
		(factions.get_or_add(a.type_name, {}) as Dictionary)[a.faction] = true
	var parts := PackedStringArray()
	for t in by_type:
		parts.append("%s %d (%d fazioni)" % [t, by_type[t], (factions[t] as Dictionary).size()])
	var old := 0
	for a in s.agents:
		var age := AgentAging.age_of(s, a)
		if age >= s.rules.agents.old_age:
			old += 1
	print("== anno %d · agenti %d · oltre la soglia %d · %s" % [s.year, s.agents.size(), old, ", ".join(parts)])
