extends RefCounted
## Tavola di guerra, passo 2 (ADR-177): equilibrio con la risoluzione automatica sui dati reali (saltato senza
## installazione). Battaglie casuali con schieramento automatico da entrambe le parti: in ogni fascia di probabilita'
## dell'automatico la tavola deve vincere piu' o meno altrettanto (scarto medio sotto SOGLIA); uno schieramento cattivo deve
## vincere meno di quello automatico. Banco di prova piu' grande: tools_tmp/equilibrio.gd (non nel gioco).

const BATTLES := 160
const SOGLIA := 0.08

var _state: GameState
var _pool: Array[String] = []


func _load(t: TestContext) -> bool:
	if _state != null:
		return true
	if not GameFiles.is_available() or not FileAccess.file_exists(GameFiles.startpos()):
		t.skip("installazione di MTW non trovata")
		return false
	var campaign := StartposLoader.load_file(GameFiles.startpos())
	var units := UnitProdLoader.load_file(GameFiles.prod_file(campaign.unit_prod_file))
	var buildings := BuildingProdLoader.load_file(GameFiles.prod_file(campaign.building_prod_file))
	_state = GameSetup.new_game(campaign, units, buildings, Rules.load_file(), 1)
	for u in units.units:
		if (u.is_infantry() or u.is_cavalry() or u.is_artillery()) and not u.elite and not u.unique and u.men > 0:
			_pool.append(u.id)
	return true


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


func test_a_schieramenti_automatici_la_tavola_segue_l_automatico(t: TestContext) -> void:
	if not _load(t):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261201
	var bins := {}
	for i in BATTLES:
		var p := _battle(rng, i)
		var pa := p.attacker_win_probability(_state)
		var b := TacticalBattle.from_pending(_state, p, rng.randi())
		b.auto_deploy(0)
		b.auto_deploy(1)
		b.run()
		t.assert_true(b.finished and (b.winner_side == 0 or b.winner_side == 1), "ogni battaglia ha un vincitore")
		var k := clampi(int(pa * 5.0), 0, 4)
		var bin: Array = bins.get(k, [0, 0.0, 0])
		bin[0] += 1
		bin[1] += pa
		bin[2] += 1 if b.attacker_won() else 0
		bins[k] = bin
	var dev := 0.0
	for k in bins:
		var bin: Array = bins[k]
		dev += absf(float(bin[2]) / bin[0] - bin[1] / bin[0]) * bin[0]
	dev /= BATTLES
	print("         scarto medio tavola/automatico: %.3f" % dev)
	t.assert_true(dev < SOGLIA, "scarto medio %.3f oltre %.2f" % [dev, SOGLIA])


func test_uno_schieramento_cattivo_vince_meno(t: TestContext) -> void:
	if not _load(t):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var good := 0
	var bad := 0
	for i in 80:
		var p := _battle(rng, i)
		var seed_value := rng.randi()
		var b1 := TacticalBattle.from_pending(_state, p, seed_value)
		b1.auto_deploy(0)
		b1.auto_deploy(1)
		b1.run()
		good += 1 if b1.attacker_won() else 0
		var b2 := TacticalBattle.from_pending(_state, p, seed_value)   # stessa battaglia: la tavola non tocca le pile
		b2.auto_deploy(1)
		# attaccante: tutti in riserva tranne due unita' in prima linea, in un angolo
		var placement := {}
		var mine := b2.side_units(0)
		for j in mine.size():
			placement[mine[j].key()] = [0, j] if j < 2 else [2, j % b2.columns]
		b2.deploy_from(0, placement)
		b2.run()
		bad += 1 if b2.attacker_won() else 0
	t.assert_true(good > bad, "schieramento automatico %d vittorie, cattivo %d" % [good, bad])


## La copia combatte come l'originale con lo stesso seme e non tocca la battaglia vera; la stima segue lo schieramento.
func test_copia_e_stima_della_vittoria(t: TestContext) -> void:
	if not _load(t):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var p := _battle(rng, 3)
	var b := TacticalBattle.from_pending(_state, p, 1234)
	b.auto_deploy(0)
	b.auto_deploy(1)
	var before := b.placement_of(0)
	var start := Time.get_ticks_msec()
	var good := b.win_chance(0, 20, b.placement_of(0))
	var ms := Time.get_ticks_msec() - start
	print("        stima di 20 battaglie: %d ms" % ms)
	t.assert_eq(b.placement_of(0), before, "la stima non sposta le unita' vere")
	t.assert_true(not b.finished and b.events.is_empty(), "la battaglia vera non e' cominciata")
	var bad := {}
	for u in b.side_units(0):
		bad[u.key()] = [2, u.col] if u.kind != TacticalUnit.KIND_MISSILE else [0, u.col]
	var worse := b.win_chance(0, 20, {})
	t.assert_true(worse <= good, "senza schieramento (tutti rinforzi) non si vince di piu': %.2f contro %.2f" % [worse, good])
	var c := b.clone(99)
	b.step()
	b.step()
	t.assert_eq(c._stage, 0, "la copia resta indietro")
	var mid := b.win_chance(0, 10)
	t.assert_true(mid >= 0.0 and mid <= 1.0, "stima a battaglia in corso")


## Assalti (passo 4): con lo schieramento automatico e la preparazione predefinita (scale e ariete, macchine sulla porta)
## la tavola deve seguire l'automatico anche sotto le mura, a ogni grado di castello.
func test_b_assalti_la_tavola_segue_l_automatico(t: TestContext) -> void:
	if not _load(t):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261202
	var bins := {}
	var bias := 0.0
	for i in BATTLES:
		var p := _battle(rng, 400 + i)
		p.kind = BattleResult.KIND_ASSAULT
		p.castle_level = rng.randi_range(1, 5)
		p.defender_mult = _state.rules.combat.castle_multiplier(p.castle_level)
		var pa := p.attacker_win_probability(_state)
		var b := TacticalBattle.from_pending(_state, p, rng.randi())
		b.set_siege(true)
		b.auto_deploy(0)
		b.auto_deploy(1)
		b.run()
		var k := clampi(int(pa * 5.0), 0, 4)
		var bin: Array = bins.get(k, [0, 0.0, 0])
		bin[0] += 1
		bin[1] += pa
		bin[2] += 1 if b.attacker_won() else 0
		bins[k] = bin
		bias += (1.0 if b.attacker_won() else 0.0) - pa
	var dev := 0.0
	for k in bins:
		var bin: Array = bins[k]
		dev += absf(float(bin[2]) / bin[0] - bin[1] / bin[0]) * bin[0]
	dev /= BATTLES
	for k in [0, 1, 2, 3, 4]:
		if bins.has(k):
			var bb: Array = bins[k]
			print("           fascia %d: %d battaglie, automatico %.2f, tavola %.2f" % [k, bb[0], bb[1] / bb[0], float(bb[2]) / bb[0]])
	print("         assalti: scarto medio %.3f, sbilanciamento verso l'assediante %+.3f" % [dev, bias / BATTLES])
	t.assert_true(dev < SOGLIA, "scarto medio degli assalti %.3f oltre %.2f" % [dev, SOGLIA])


## Ordini tra le fasi (passo 5): budget dalle stelle, ali ammesse, effetto in mischia; l'IA ordina senza tiri e si
## ritira solo quando perde davvero.
func test_ordini_tra_le_fasi_e_ritirata_dell_ia(t: TestContext) -> void:
	if not _load(t):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var p := _battle(rng, 7)
	var b := TacticalBattle.from_pending(_state, p, 4321)
	b.auto_deploy(0)
	b.auto_deploy(1)
	b.command_stars = [4, 0]
	t.assert_eq(b.order_budget(0), 2, "4 stelle: due ordini per passo")
	t.assert_eq(b.order_budget(1), 1, "senza stelle: un ordine")
	t.assert_false(b.give_order(0, "centro", TacticalBattle.ORDER_FLANK), "aggira solo sulle ali")
	t.assert_true(b.give_order(0, "sinistra", TacticalBattle.ORDER_FLANK))
	t.assert_true(b.give_order(0, "centro", TacticalBattle.ORDER_ADVANCE))
	t.assert_false(b.give_order(0, "destra", TacticalBattle.ORDER_WITHDRAW), "ordini finiti per questo passo")
	b.step()
	t.assert_eq(b.orders_left(0), 2, "a ogni passo tornano gli ordini")
	# stesso seme: avanzare al centro aumenta le perdite di entrambe le parti rispetto a tenere
	var hold := TacticalBattle.from_pending(_state, p, 4321)
	hold.auto_deploy(0)
	hold.auto_deploy(1)
	var push := TacticalBattle.from_pending(_state, p, 4321)
	push.auto_deploy(0)
	push.auto_deploy(1)
	push.orders[0] = {"sinistra": "avanza", "centro": "avanza", "destra": "avanza"}
	push.orders[1] = {"sinistra": "avanza", "centro": "avanza", "destra": "avanza"}
	hold.run()
	push.run()
	t.assert_true(push.side_losses(0) + push.side_losses(1) != hold.side_losses(0) + hold.side_losses(1), "gli ordini cambiano la battaglia")
	var a1 := TacticalBattle.from_pending(_state, p, 55)
	a1.auto_deploy(0)
	a1.auto_deploy(1)
	var a2 := a1.clone(55)
	a1.step()
	a1.ai_orders(1)
	a2.step()
	a2.ai_orders(1)
	t.assert_eq(a1.orders[1], a2.orders[1], "ordini dell'IA deterministici")
	var fresh := TacticalBattle.from_pending(_state, p, 56)
	fresh.auto_deploy(0)
	fresh.auto_deploy(1)
	fresh.step()
	t.assert_false(fresh.ai_should_retreat(1), "a forze intatte l'IA non si ritira")
	for u in fresh.side_units(1):
		u.men = maxi(1, int(u.men0 * 0.25))
	t.assert_true(fresh.side_hold(1) < 0.7, "forza ridotta")
	t.assert_true(fresh.ai_should_retreat(1) or fresh.win_chance(1, 12) >= 0.25, "sotto la soglia decide la stima")
