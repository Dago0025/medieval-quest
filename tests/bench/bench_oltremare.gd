extends SceneTree
## Banco dell'espansione oltremare (10/12/2026, richiesta di Federico: europei poco espansionisti fuori dall'Europa, popoli
## degli altri continenti troppo espansionisti). Non e' un test: misura. Partita sulla mappa del mondo, scenario storico,
## tutte le fazioni all'IA. Ogni `passo` anni stampa: province degli europei fuori dall'Europa (regioni che lo startpos
## d'Europa non dichiara), province delle fazioni scelte per l'oltremare, delle fazioni dei continenti nuovi, flotte delle
## scelte, sbarchi oltremare e bersagli in corso.
##
## Uso: godot --headless --script res://tests/bench/bench_oltremare.gd -- seme=20261210 anni=150 passo=25 oltremare=si
## `oltremare=no`: spegne AiOverseas e la frenata dei continenti nuovi (confronto con prima).
## A tappe (14/12/2026, la VM ferma i processi oltre ~3 minuti): `salva=nome` salva partita e contatori a fine tappa,
## `riprendi=nome` riparte da li', `secondi=N` chiude la tappa dopo N secondi.

const EUROPE_STARTPOS := "res://data/campagna/EARLY_XL.TXT"

var _europe := {}
var _european_factions := {}
var _landings := 0
var _ships := 0


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var parts := str(a).split("=", true, 1)
		if parts.size() == 2:
			args[parts[0]] = parts[1]
	var seed_value := int(args.get("seme", "20261210"))
	var years := int(args.get("anni", "150"))
	var step := int(args.get("passo", "25"))
	Scenario.set_auror(false)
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
	var resume := str(args.get("riprendi", ""))
	if resume != "":
		var r := SaveGame.load_file(resume, data, units, buildings, rules, heroes)
		if not bool(r["ok"]):
			print("errore: ", r["errore"])
			quit(1)
			return
		s = r["stato"]
		for f in s.factions:
			f.is_player = false
		var counters: Variant = JSON.parse_string(FileAccess.get_file_as_string(_counters_path(resume)))
		if typeof(counters) == TYPE_DICTIONARY:
			_landings = int((counters as Dictionary).get("sbarchi", 0))
			_ships = int((counters as Dictionary).get("navi", 0))
	var budget_ms := int(args.get("secondi", "0")) * 1000
	var ai_rules := AiRules.load_file(AiRules.DEFAULT_PATH)
	if str(args.get("oltremare", "si")) == "no":
		ai_rules.overseas["attiva"] = false
		ai_rules.overseas["fattore_soglia_mondo"] = 1.0
		ai_rules.overseas["fattore_aggressione_mondo"] = 1.0
	var text := FileAccess.get_file_as_string(EUROPE_STARTPOS)
	for line in text.split("\n"):
		var l := line.strip_edges()
		if l.begins_with("DeclareLandRegion"):
			var parts := l.replace("\t", " ").replace("\"", "").split(" ", false)
			for part in parts:
				if part.to_upper().begins_with("ID_"):
					_europe[part.to_upper()] = true
					break
		if l.begins_with("SetBehaviour"):
			var parts2 := l.replace("\t", " ").split(" ", false)
			if parts2.size() >= 2:
				_european_factions[parts2[1].to_upper()] = true
	_european_factions.erase(GameState.REBEL)
	print("banco oltremare: mondo %s, province %d (d'Europa %d), seme %d, oltremare %s" % [str(WorldMap.available()), s.provinces.size(), _europe.size(), seed_value, str(ai_rules.overseas["attiva"])])
	print("   " + _line(s, ai_rules))
	var follow := str(args.get("segui", "")).to_upper()
	var every := int(args.get("ogni", "5"))
	var from_year := int(args.get("da", "0"))
	var started := Time.get_ticks_msec()
	var played := 0
	while played < years and not s.is_game_over() and (budget_ms <= 0 or Time.get_ticks_msec() - started < budget_ms):
		var report := AiController.plan_year(s, "", ai_rules, true)
		for item in report["registro"]:
			var entry := str(item)
			if entry.contains("oltremare: sbarco"):
				_landings += 1
			elif entry.contains("oltremare: nave"):
				_ships += 1
		var fleets_before := {}
		for a in s.armies:
			if a.is_fleet and a.faction == follow and not a.stacks.is_empty():
				fleets_before[a.id] = "%s %d navi" % [a.region, a.stacks.size()]
		var res := TurnProcessor.end_year(s)
		s.ai_orders_horde = false
		for id in fleets_before:
			var still := s.army(int(id))
			if still == null or still.stacks.is_empty():
				var why := PackedStringArray()
				for e in s.events:
					for k in e:
						if str(e[k]) == str(id) or (typeof(e[k]) == TYPE_ARRAY and (e[k] as Array).has(int(id))):
							why.append("%s %s" % [str(e.get("tipo", "")), str(e.get("testo", "")).substr(0, 120)])
							break
				print("         persa %d (%s) nel %d: %s" % [int(id), str(fleets_before[id]), s.year, " | ".join(why)])
		if follow != "" and s.year >= from_year:
			for e in s.events:
				var txt := str(e.get("testo", ""))
				if str(e.get("fazione", "")) == follow and (txt.to_lower().contains("flott") or txt.to_lower().contains("nav")):
					print("         ev %d %s: %s" % [s.year, str(e.get("tipo", "")), txt.substr(0, 160)])
		if not bool(res["ok"]):
			print("errore all'anno %d: %s" % [s.year, str(res["errori"])])
			break
		played += 1
		if follow != "" and played % every == 0 and s.year >= from_year:
			_trace(s, follow, report["registro"])
		if played % step == 0:
			print("   " + _line(s, ai_rules))
	print("RIEPILOGO anni %d in %.1f s, anno %d" % [played, float(Time.get_ticks_msec() - started) / 1000.0, s.year])
	print("   " + _line(s, ai_rules))
	var save_name := str(args.get("salva", ""))
	if save_name != "":
		var w := SaveGame.save_file(s, save_name)
		var fc := FileAccess.open(_counters_path(save_name), FileAccess.WRITE)
		fc.store_string(JSON.stringify({"sbarchi": _landings, "navi": _ships}))
		fc.close()
		print("salvato %s: %s" % [save_name, str(w["ok"])])
	quit(0)


func _counters_path(save_name: String) -> String:
	return "user://banco_%s_contatori.json" % save_name


func _line(s: GameState, ai_rules: AiRules) -> String:
	var overseas_by := {}
	var by_continent := {}
	var eu_out := 0
	var chosen := 0
	var new_world := 0
	var chosen_fleets := 0
	for p in s.provinces:
		if p.owner == GameState.REBEL:
			continue
		if AiOverseas.is_new_world(p.owner):
			new_world += 1
		if AiOverseas.tier(ai_rules, p.owner, 9999) == 2:
			chosen += 1
		if _european_factions.has(p.owner) and not _europe.has(p.id):
			eu_out += 1
			overseas_by[p.owner] = int(overseas_by.get(p.owner, 0)) + 1
			var cont := AiOverseas.continent_of(p.id)
			by_continent[cont] = int(by_continent.get(cont, 0)) + 1
	for a in s.armies:
		if a.is_fleet and not a.stacks.is_empty() and AiOverseas.tier(ai_rules, a.faction, 9999) == 2:
			chosen_fleets += 1
	var rebels := 0
	for p in s.provinces:
		if p.owner == GameState.REBEL:
			rebels += 1
	var goals := PackedStringArray()
	for f in s.factions:
		if f.alive and not f.ai_overseas.is_empty():
			goals.append("%s->%s(%d zone)" % [f.id.trim_prefix("FN_"), str(f.ai_overseas["bersaglio"]).trim_prefix("ID_"), (f.ai_overseas["rotta"] as Array).size()])
	return "%d: europei fuori d'Europa %d %s per continente %s | scelte %d prov, %d flotte | continenti nuovi %d | ribelli %d | sbarchi %d, navi %d | bersagli %s" % [
		s.year, eu_out, str(overseas_by), str(by_continent), chosen, chosen_fleets, new_world, rebels, _landings, _ships, ", ".join(goals)]


## Traccia di una fazione (argomento `segui=`): bersaglio, rotta e flotte con zona, ordine e navi.
func _trace(s: GameState, faction_id: String, log: Array) -> void:
	var f := s.faction(faction_id)
	if f == null:
		return
	var fleets := PackedStringArray()
	for a in s.armies:
		if a.is_fleet and a.faction == faction_id and not a.stacks.is_empty():
			fleets.append("%d@%s%s(%d,prof %d)" % [a.id, a.region.trim_prefix("ID_"), ("->" + ",".join(a.path)) if not a.path.is_empty() else "", a.stacks.size(), Combat.fleet_depth(s, a)])
	var orders := PackedStringArray()
	for item in log:
		var e := str(item)
		if e.contains(faction_id) and (e.contains("oltremare") or e.contains("sbarco") or e.contains("flotta")):
			orders.append(e.substr(e.find(faction_id) + faction_id.length() + 1))
	var queued := 0
	for prov in s.provinces_of(faction_id):
		for q in prov.unit_queue:
			var u := s.units.get_unit(q.key)
			if u != null and u.is_ship():
				queued += 1
	print("      %d %s: tesoro %d, navi in coda %d | bersaglio %s | flotte %s | ordini %s" % [s.year, faction_id, f.treasury, queued, str(f.ai_overseas.get("bersaglio", "")), " ".join(fleets), "; ".join(orders)])
