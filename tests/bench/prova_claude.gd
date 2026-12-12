extends SceneTree
## Prova dal vivo dell'IA con Claude (ADR-202). Non e' un test: chiama davvero l'API (costa qualche centesimo).
##
## Una partita sui dati del gioco (come il banco dell'IA: mappa del mondo se c'e', scenario storico), un giocatore indicato,
## per ogni anno: direttive chieste a Claude per le fazioni scelte, stampa delle direttive, poi l'anno con `CampaignTurn`.
##
## Uso (dalla cartella del progetto):
##   godot --headless --script res://tests/bench/prova_claude.gd -- cfg=<percorso di claude.cfg> giocatore=FN_FRENCH anni=1
## `cfg`: file con [api] chiave (e [claude] attiva=true); senza, user://claude.cfg. Altri: seme, max_fazioni, modello.
## La spesa di questa prova va nel file della spesa di chi esegue (user://claude_spesa.cfg).

var _args := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		var parts := str(a).split("=", true, 1)
		if parts.size() == 2:
			_args[parts[0]] = parts[1]
	var player := str(_args.get("giocatore", "FN_FRENCH")).to_upper()
	var years := int(_args.get("anni", "1"))
	var data := Scenario.load_startpos()
	if data == null:
		print("startpos non trovato")
		quit(2)
		return
	var units := Scenario.load_units(GameFiles.prod_file(data.unit_prod_file))
	var buildings := Scenario.load_buildings(GameFiles.prod_file(data.building_prod_file))
	var rules := Rules.load_file()
	Scenario.apply_rules(rules)
	var names_file := data.name_data_basename()
	if names_file == "":
		names_file = HeroesLoader.DEFAULT_FILE
	var heroes := Scenario.load_heroes(GameFiles.heroes_file(names_file))
	var s := GameSetup.new_game(data, units, buildings, rules, int(_args.get("seme", "20261211")), heroes)
	if s.faction(player) == null:
		print("fazione sconosciuta: %s" % player)
		quit(2)
		return
	for f in s.factions:
		f.is_player = f.id == player
	var strategist := ClaudeStrategist.new()
	strategist.rules = ClaudeRules.load_files(ClaudeRules.DEFAULT_PATH, str(_args.get("cfg", ClaudeRules.USER_PATH)))
	strategist.rules.enabled = true
	if _args.has("max_fazioni"):
		strategist.rules.max_factions = int(_args["max_fazioni"])
	if _args.has("url"):
		strategist.rules.url = str(_args["url"])   # solo prove: relay locale quando Godot non puo' usare il proxy
	if _args.has("modello"):
		strategist.rules.model = str(_args["modello"])
	root.add_child(strategist)
	print("prova Claude: mappa %s, giocatore %s, modello %s, chiave %s, fazioni %s" % ["mondo" if WorldMap.available() else "europa",
		player, strategist.rules.model, "presente" if strategist.rules.api_key != "" else "MANCANTE",
		str(ClaudeBrief.choose(s, player, strategist.rules))])
	if strategist.rules.api_key == "":
		quit(2)
		return
	for i in years:
		var report: Dictionary = await strategist.deliberate(s, player, "")
		print("anno %d: %d/%d fazioni, %.4f $ (totale %.4f $), %d ms" % [int(report["anno"]), int(report["ok"]), int(report["fazioni"]),
			float(report["usd"]), float(report["totale_usd"]), int(report["ms"])])
		for e in report["errori"]:
			print("   ERRORE " + str(e))
		for f in s.factions:
			var d := AiDirectives.active(f, s)
			if d.is_empty() or int(d.get("anno", 0)) != s.year:
				continue
			var target := str(d.get("bersaglio", ""))
			print("   %s: rivale %s · bersaglio %s · priorita' %s · fino al %d" % [FactionStyle.name_of(f.id),
				FactionStyle.name_of(str(d.get("rivale", ""))) if str(d.get("rivale", "")) != "" else "-",
				ClaudeBrief._region_name(s, target) if target != "" else "-", str(d.get("priorita", "")), int(d.get("fino_a", 0))])
			var postures: Dictionary = d.get("posture", {})
			if not postures.is_empty():
				var parts: Array[String] = []
				for key in postures:
					parts.append("%s=%s" % [FactionStyle.name_of(str(key)), str(postures[key])])
				print("      posture: " + ", ".join(parts))
			print("      «%s»" % str(d.get("motivo", "")))
		var plan := AiController.plan_year(s, "", null, false)
		print("   IA del gioco: %d ordini, %d rifiutati, %.0f ms" % [int(plan["ordini"]), int(plan["rifiutati"]), float(plan["ms"])])
		TurnProcessor.end_year(s)
		s.ai_orders_horde = false
	quit(0)
