extends RefCounted
## Traversate oceaniche (richiesta di Federico del 10/12/2026: «le navi per traversate oceaniche non dovrebbero averle troppo
## presto»): negli oceani si entra solo dopo l'evento delle traversate e con navi d'altura.

const W := preload("res://tests/unit/agent_world.gd")


func _world() -> GameState:
	var s := W.world()
	s.units = UnitProdLoader.load_file(GameFiles.prod_file("MTW_XL_EARLY_UNIT_PROD11.TXT"))   # galea 1, cocca 2
	s.rules.combat.coast_limit = false
	s.rules.combat.oceans = {W.SUD: true}
	var e := EventRules.HistoricalEvent.new()
	e.index = 69
	e.key = "gil_eanes"
	e.year_from = 1434
	e.year_to = 1434
	s.rules.events.history.append(e)
	return s


func _fleet(s: GameState, unit_id: String) -> Army:
	var fleet := W.fleet(s, W.A, W.NORD)
	fleet.stacks.clear()
	fleet.stacks.append(UnitStack.new(unit_id, 1, 0))
	return fleet


func test_prima_dell_evento_nessuna_flotta_entra_nell_oceano(t: TestContext) -> void:
	var s := _world()
	var cog := _fleet(s, "Cog")
	t.assert_false(Combat.ocean_open(s))
	t.assert_false(Combat.can_enter(s, cog, W.SUD), "oceano chiuso")
	t.assert_true(Combat.can_enter(s, cog, W.NORD), "i mari restano aperti")
	var r := GameCommands.order_move(s, W.A, cog.id, PackedStringArray([W.SUD]))
	t.assert_false(bool(r["ok"]), "l'ordine e' rifiutato")
	t.assert_true(GameCommands.fleet_path(s, cog.id, W.SUD).is_empty())


func test_dopo_l_evento_solo_navi_d_altura(t: TestContext) -> void:
	var s := _world()
	s.historical_done[69] = 1434
	var cog := _fleet(s, "Cog")
	var galley := _fleet(s, "Galley")
	t.assert_true(Combat.ocean_open(s))
	t.assert_true(Combat.can_enter(s, cog, W.SUD), "cocca (raggio 2)")
	t.assert_false(Combat.can_enter(s, galley, W.SUD), "galea (raggio 1) no")
	t.assert_true(bool(GameCommands.order_move(s, W.A, cog.id, PackedStringArray([W.SUD]))["ok"]))


func test_senza_evento_nella_tabella_o_con_la_regola_spenta(t: TestContext) -> void:
	var s := _world()
	s.rules.combat.ocean_event = ""
	t.assert_true(Combat.can_enter(s, _fleet(s, "Cog"), W.SUD), "regola spenta")
	var s2 := W.world()
	s2.rules.combat.oceans = {W.SUD: true}
	t.assert_true(Combat.ocean_open(s2), "mondi senza l'evento: nessun limite")
