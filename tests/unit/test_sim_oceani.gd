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


## L'IA dell'oltremare non sceglie rotte che partono o passano per un oceano chiuso (14/12/2026, porto di Groenlandia).
func test_rotte_dell_oltremare_senza_oceani_chiusi(t: TestContext) -> void:
	var s := _world()
	t.assert_false(AiOverseas.sea_open(s, W.SUD, Combat.ocean_open(s)), "oceano chiuso prima dell'evento")
	t.assert_true(AiOverseas.sea_open(s, W.NORD, Combat.ocean_open(s)), "i mari restano aperti")
	s.historical_done[69] = 1434
	t.assert_true(AiOverseas.sea_open(s, W.SUD, Combat.ocean_open(s)), "dopo l'evento")


## Le navi nascono in una zona che possono tenere: mai in un oceano chiuso (14/12/2026, porto di Groenlandia sul mar di
## Groenlandia). Se il porto da' solo sull'oceano, la nave non si arruola finche' non puo' prendere il largo.
func test_le_navi_nuove_non_nascono_in_un_oceano_chiuso(t: TestContext) -> void:
	var s := _world()
	t.assert_eq(Combat.launch_zone(s, W.A, W.ALTA, "Cog"), W.NORD, "porto su un mare")
	t.assert_eq(Combat.launch_zone(s, W.A, W.MEZZA, "Cog"), "", "porto solo sull'oceano chiuso")
	s.historical_done[69] = 1434
	t.assert_eq(Combat.launch_zone(s, W.A, W.MEZZA, "Cog"), W.SUD, "dopo l'evento la cocca prende il largo")
	t.assert_eq(Combat.launch_zone(s, W.A, W.MEZZA, "Galley"), "", "la galea no")


## Ogni fazione europea che costruisce navi ha almeno una nave d'altura (raggio >= raggio_oceani), da usare dopo l'apertura
## degli oceani (richiesta di Federico del 14/12/2026: Bizantini, Veneziani, Genovesi, Siciliani e Papato avevano solo galee).
func test_ogni_fazione_navale_europea_ha_navi_d_altura(t: TestContext) -> void:
	var data := StartposLoader.load_file(GameFiles.prod_file("EARLY_XL.TXT"))
	var units := UnitProdLoader.load_file(GameFiles.prod_file("MTW_XL_EARLY_UNIT_PROD11.TXT"))
	var reach := Rules.load_file().combat.ocean_range
	var naval := 0
	for f in data.factions:
		var any := false
		var deep := false
		for u in units.units:
			if u.is_ship() and u.allows_faction(f.id):
				any = true
				deep = deep or u.ship_range >= reach
		if any:
			naval += 1
			t.assert_true(deep, "%s ha navi ma nessuna d'altura" % f.id)
	t.assert_true(naval >= 25, "fazioni navali contate: %d" % naval)
