extends SceneTree
## Banco di prova dell'IA (specifica di progetto «IA competitiva», §5). Non e' un test: misura.
##
## Una partita sui dati del gioco (mappa del mondo se c'e', scenario storico) giocata dall'IA, con una fazione affidata a un
## «giocatore fantoccio» che gioca come un umano prudente: difende i confini, si espande sulle province ribelli, recluta le
## truppe piu' efficienti e non dichiara guerra alle fazioni. Il fantoccio usa solo `GameCommands`, la formula di `Combat` e
## qualche aiuto di `AiEconomy` per tasse e costruzioni: le sue scelte di guerra non dipendono dall'IA che si sta misurando.
##
## Uso (dalla cartella del progetto):
##   godot --headless --script res://tests/bench/bench_ia.gd -- seme=20261130 anni=200 giocatore=FN_FRENCH difficolta=normale
## Stampa una riga di metriche ogni `passo` anni (predefinito 25) e un riepilogo finale.

const TIME_LIMIT_MS := 170000

var _args := {}
var _player := "FN_FRENCH"
var _rebel_start := {}
var _owner_start := {}
var _first_attack := 0
var _attacks_received := 0
var _player_lost := 0
var _player_taken_rebels := 0
var _player_taken_factions := 0
var _from_rebels := 0
var _from_factions := 0
var _rebel_uprisings := 0
var _rebel_raids := 0
var _rebel_years := {}
var _rebel_capture_years: Array[int] = []
var _lost_to := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var parts := str(a).split("=", true, 1)
		if parts.size() == 2:
			_args[parts[0]] = parts[1]
	_player = str(_args.get("giocatore", "FN_FRENCH")).to_upper()
	var seed_value := int(_args.get("seme", "20261130"))
	var years := int(_args.get("anni", "200"))
	var step := int(_args.get("passo", "25"))
	var difficulty := str(_args.get("difficolta", ""))
	Scenario.set_auror(str(_args.get("auror", "no")) == "si")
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
	var s := GameSetup.new_game(data, units, buildings, rules, seed_value, heroes)
	if s.faction(_player) == null:
		print("fazione del fantoccio sconosciuta: %s" % _player)
		quit(2)
		return
	for f in s.factions:
		f.is_player = f.id == _player
	var ai_rules := AiRules.load_file(AiRules.DEFAULT_PATH)
	for p in s.provinces:
		_owner_start[p.id] = p.owner
		if p.owner == GameState.REBEL:
			_rebel_start[p.id] = true
	print("banco IA: mappa %s, seme %d, fantoccio %s, difficolta %s, province %d (ribelli %d)" % [
		"mondo" if WorldMap.available() else "europa", seed_value, _player, difficulty if difficulty != "" else ai_rules.difficulty,
		s.provinces.size(), _rebel_start.size()])
	print("   " + _line(s))
	var started := Time.get_ticks_msec()
	var ai_ms := 0.0
	var ai_max := 0.0
	var played := 0
	var rejected := 0
	while played < years and not s.is_game_over():
		var before := {}
		for p in s.provinces:
			before[p.id] = p.owner
		BenchHuman.plan(s, _player, ai_rules)
		var report := AiController.plan_year(s, difficulty, ai_rules)
		rejected += int(report["rifiutati"])
		ai_ms += float(report["ms"])
		ai_max = maxf(ai_max, float(report["ms"]))
		_count_attacks(s)
		var res := TurnProcessor.end_year(s)
		s.ai_orders_horde = false
		if not bool(res["ok"]):
			print("errore all'anno %d: %s" % [s.year, str(res["errori"])])
			break
		played += 1
		_count_changes(s, before)
		_count_events(s)
		if played % step == 0:
			print("   " + _line(s))
		if Time.get_ticks_msec() - started > TIME_LIMIT_MS:
			print("   INTERROTTA al limite di tempo")
			break
	var rebels_left := 0
	for p in s.provinces:
		if p.owner == GameState.REBEL:
			rebels_left += 1
	var mean_capture := 0.0
	for y in _rebel_capture_years:
		mean_capture += float(y)
	mean_capture = mean_capture / maxf(1.0, float(_rebel_capture_years.size()))
	print("RIEPILOGO anni %d in %.1f s; IA media %.1f ms, massimo %.1f ms; comandi rifiutati %d" % [
		played, float(Time.get_ticks_msec() - started) / 1000.0, ai_ms / maxf(1.0, float(played)), ai_max, rejected])
	print("RIEPILOGO conquiste: da ribelli %d, da fazioni %d; rivolte %d, razzie ribelli %d; province ribelli d'inizio rimaste %d su %d; anni medi per prenderle %.1f" % [
		_from_rebels, _from_factions, _rebel_uprisings, _rebel_raids, _count_start_rebels(s), _rebel_start.size(), mean_capture])
	print("RIEPILOGO fantoccio %s: province %d (inizio %d), prese ai ribelli %d, prese a fazioni %d, perse %d, anni attaccato %d, primo attacco %s" % [
		_player, s.provinces_of(_player).size(), _start_count(_player), _player_taken_rebels, _player_taken_factions, _player_lost,
		_attacks_received, str(_first_attack) if _first_attack > 0 else "mai"])
	print("RIEPILOGO province del fantoccio perse a favore di: %s" % str(_lost_to))
	quit(0)


func _start_count(faction_id: String) -> int:
	var n := 0
	for k in _owner_start:
		if str(_owner_start[k]) == faction_id:
			n += 1
	return n


func _count_start_rebels(s: GameState) -> int:
	var n := 0
	for p in s.provinces:
		if _rebel_start.has(p.id) and p.owner == GameState.REBEL:
			n += 1
	return n


## Anni in cui eserciti di fazioni in guerra col fantoccio (o ribelli venuti da fuori) entrano nelle sue province.
func _count_attacks(s: GameState) -> void:
	var hit := false
	for a in s.armies:
		if a.faction == GameState.REBEL and not a.is_fleet and not a.path.is_empty():
			var q := s.province(a.path[a.path.size() - 1])
			if q != null and q.owner != GameState.REBEL:
				_rebel_raids += 1
	for a in s.armies:
		if a.faction == _player or a.is_fleet or a.path.is_empty():
			continue
		var dest: String = a.path[a.path.size() - 1]
		var p := s.province(dest)
		if p != null and p.owner == _player and not s.is_allied(a.faction, _player):
			hit = true
			break
	if hit:
		_attacks_received += 1
		if _first_attack == 0:
			_first_attack = s.year


func _count_changes(s: GameState, before: Dictionary) -> void:
	for p in s.provinces:
		var old := str(before.get(p.id, ""))
		if old == p.owner:
			continue
		if old == GameState.REBEL:
			_from_rebels += 1
			if _rebel_start.has(p.id) and not _rebel_years.has(p.id):
				_rebel_years[p.id] = true
				_rebel_capture_years.append(s.year - 1000)
			if p.owner == _player:
				_player_taken_rebels += 1
		elif p.owner != GameState.REBEL:
			_from_factions += 1
			if p.owner == _player:
				_player_taken_factions += 1
		if old == _player:
			_player_lost += 1
			_lost_to[p.owner] = int(_lost_to.get(p.owner, 0)) + 1


func _count_events(s: GameState) -> void:
	for e in s.events:
		var kind := str(e["tipo"])
		if kind == GameState.EV_REBELLION or kind == GameState.EV_REBELLION_SPREAD:
			_rebel_uprisings += 1


func _line(s: GameState) -> String:
	var counts := {}
	for p in s.provinces:
		counts[p.owner] = int(counts.get(p.owner, 0)) + 1
	var ranking: Array = []
	for k in counts:
		if str(k) != GameState.REBEL:
			ranking.append([int(counts[k]), str(k)])
	ranking.sort()
	ranking.reverse()
	var top := PackedStringArray()
	for i in mini(5, ranking.size()):
		top.append("%s=%d" % [str(ranking[i][1]).trim_prefix("FN_"), int(ranking[i][0])])
	var rebel_men := 0
	var men := 0
	for a in s.armies:
		if a.is_fleet:
			continue
		if a.faction == GameState.REBEL:
			rebel_men += a.men_total()
		else:
			men += a.men_total()
	var pmen := 0
	for a in s.armies:
		if a.faction == _player and not a.is_fleet:
			pmen += a.men_total()
	return "%d: ribelli %d prov (%d uomini), guerre %d, alleanze %d, conquiste da ribelli %d / da fazioni %d, uomini fazioni %d | fantoccio %d prov, %d uomini, perse %d | prime: %s" % [
		s.year, int(counts.get(GameState.REBEL, 0)), rebel_men, s.wars.size(), s.alliances.size(), _from_rebels, _from_factions, men,
		int(counts.get(_player, 0)), pmen, _player_lost, ", ".join(top)]
