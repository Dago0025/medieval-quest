extends SceneTree
## Taratura dei ruoli (ADR-234) sulla tavola: battaglie casuali come test_sim_tavola_equilibrio, giocate una volta sulla
## tavola; poi si cercano i parametri di CombatRoles che avvicinano l'automatico alla tavola (discesa per coordinate).
## Uso: godot --headless --script res://tests/bench/taratura_ruoli.gd -- n=200            (cerca)
##      godot --headless --script res://tests/bench/taratura_ruoli.gd -- n=200 shock_base=0.3   (valuta una combinazione; nomi delle variabili di CombatRoles.Config)

var _state: GameState
var _pool: Array[String] = []
var _field: Array = []
var _assault: Array = []

func _initialize() -> void:
	var n := 240
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("n="):
			n = int(str(a).substr(2))
	var campaign := StartposLoader.load_file(GameFiles.startpos())
	var units := UnitProdLoader.load_file(GameFiles.prod_file(campaign.unit_prod_file))
	var buildings := BuildingProdLoader.load_file(GameFiles.prod_file(campaign.building_prod_file))
	_state = GameSetup.new_game(campaign, units, buildings, Rules.load_file(), 1)
	for u in units.units:
		if (u.is_infantry() or u.is_cavalry() or u.is_artillery()) and not u.elite and not u.unique and u.men > 0:
			_pool.append(u.id)
	var t0 := Time.get_ticks_msec()
	for rep in 2:
		var rng := RandomNumberGenerator.new()
		rng.seed = 20261201 + rep * 77
		for i in n:
			var p := _battle(rng, rep * 10000 + i)
			var b := TacticalBattle.from_pending(_state, p, rng.randi())
			b.auto_deploy(0); b.auto_deploy(1); b.run()
			_field.append([p, b.attacker_won()])
		rng.seed = 20261202 + rep * 77
		for i in n:
			var p := _battle(rng, 50000 + rep * 10000 + i)
			p.kind = BattleResult.KIND_ASSAULT
			p.castle_level = rng.randi_range(1, 5)
			p.defender_mult = _state.rules.combat.castle_multiplier(p.castle_level)
			var b := TacticalBattle.from_pending(_state, p, rng.randi())
			b.set_siege(true)
			b.auto_deploy(0); b.auto_deploy(1); b.run()
			_assault.append([p, b.attacker_won()])
	print("battaglie giocate in %d ms" % (Time.get_ticks_msec() - t0))
	var c: CombatRoles.Config = _state.rules.combat.roles
	var fixed := false
	for a in OS.get_cmdline_user_args():
		var kv := str(a).split("=", true, 1)
		if kv.size() == 2 and kv[0] != "n":
			c.set(kv[0], float(kv[1]))
			fixed = true
	if fixed:
		print("set: %s" % _score_text())
		var f160 := _dev(_field.slice(0, 160))
		var a160 := _dev(_assault.slice(0, 160))
		print("come il test: campo %.3f, assalti %.3f" % [f160[0], a160[0]])
		quit(0)
		return
	c.on = false
	print("ruoli spenti: %s" % _score_text())
	c.on = true
	print("ruoli attuali: %s" % _score_text())
	var grid := {
		"shock_base": [0.0, 0.25, 0.5, 0.75, 1.0], "shock_charge": [0.0, 0.05, 0.1, 0.15, 0.2],
		"spear_counter": [0.0, 0.3, 0.6, 1.0], "cavalry_assault": [0.4, 0.5, 0.6, 0.8, 1.0],
		"volley_per_man": [0.0, 0.1, 0.2, 0.3, 0.4, 0.6], "volley_max": [0.1, 0.2, 0.3, 0.4],
		"engine_per_man": [0.0, 1.0, 2.0, 4.0], "fear_field": [0.0, 0.02, 0.04, 0.06],
		"fear_assault": [0.0, 0.03, 0.06, 0.1], "volley_walls": [0.75, 1.0, 1.5, 2.0], "volley_assault": [0.25, 0.5, 0.75, 1.0],
		"breach": [0.0, 0.06, 0.12, 0.2], "breach_max": [0.3, 0.5, 0.7]}
	for round in 3:
		for key in grid:
			var best_v: Variant = c.get(key)
			var best_s := _score()
			for v in grid[key]:
				c.set(key, v)
				var sc := _score()
				if sc < best_s - 0.0005:
					best_s = sc
					best_v = v
			c.set(key, best_v)
		print("giro %d: %s" % [round, _score_text()])
		var parts := PackedStringArray()
		for key in grid:
			parts.append("%s=%s" % [key, str(c.get(key))])
		print("   " + ", ".join(parts))
	quit(0)

func _battle(rng: RandomNumberGenerator, index: int) -> PendingBattle:
	var p := PendingBattle.new()
	p.region = _state.campaign.regions[0]
	p.kind = BattleResult.KIND_FIELD
	p.defender_mult = 1.0 + _state.rules.combat.defender_bonus
	p.attacker_faction = "FN_FRENCH"
	p.defender_faction = "FN_ENGLISH"
	for side in 2:
		var a := Army.new()
		a.id = 900000 + index * 2 + side
		a.faction = p.attacker_faction if side == 0 else p.defender_faction
		for k in rng.randi_range(4, 20):
			var t: UnitType = _state.units.get_unit(_pool[rng.randi_range(0, _pool.size() - 1)])
			a.stacks.append(UnitStack.new(t.id, t.men, rng.randi_range(0, 2)))
		if side == 0:
			p.attackers = [a] as Array[Army]
		else:
			p.defenders = [a] as Array[Army]
	return p

func _dev(rows: Array) -> Array:
	var bins := {}
	var brier := 0.0
	for r in rows:
		var p: PendingBattle = r[0]
		var pa := p.attacker_win_probability(_state)
		var won := 1.0 if r[1] else 0.0
		brier += (pa - won) * (pa - won)
		var k := clampi(int(pa * 5.0), 0, 4)
		var bin: Array = bins.get(k, [0, 0.0, 0.0])
		bin[0] += 1; bin[1] += pa; bin[2] += won
		bins[k] = bin
	var dev := 0.0
	for k in bins:
		var bin: Array = bins[k]
		dev += absf(bin[2] / bin[0] - bin[1] / bin[0]) * bin[0]
	return [dev / rows.size(), brier / rows.size()]

func _score() -> float:
	var f := _dev(_field)
	var a := _dev(_assault)
	return f[1] + a[1] + 0.5 * (f[0] + a[0])

func _score_text() -> String:
	var f := _dev(_field)
	var a := _dev(_assault)
	return "campo scarto %.3f brier %.3f | assalti scarto %.3f brier %.3f | punteggio %.4f" % [f[0], f[1], a[0], a[1], _score()]
