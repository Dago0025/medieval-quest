extends RefCounted
## Fregate del Drago ovunque in un anno (richiesta di Federico del 01/12/2026, auror.cfg `navi_ovunque`): una flotta fatta solo
## della nave della regola arriva in qualunque zona di mare, come l'armata di Darkos. Mondo del trasporto
## (tests/fixtures/transport_startpos.txt): flotta 2 di ALPHA in MARE_UNO, MARE_QUATTRO a due zone.

const STARTPOS := "res://tests/fixtures/transport_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"
const SHIP := "AurorDragonFrigate"


func _world(rule: bool) -> GameState:
	var s := GameSetup.new_game(StartposLoader.load_file(STARTPOS), UnitProdLoader.load_file(UNITS), BuildingProdLoader.load_file(BUILDINGS), Rules.new(), 1)
	s.faction("FN_ALPHA").is_player = true
	s.rules.dynasty.fixed.erase("FN_ALPHA")
	if rule:
		s.rules.dynasty.fixed["FN_ALPHA"] = {"ships_anywhere": SHIP}
	return s


func _frigates(s: GameState) -> Army:
	var fleet := s.army(2)
	fleet.stacks.clear()
	fleet.stacks.append(UnitStack.new(SHIP, 5, 0))
	return fleet


func test_le_fregate_arrivano_ovunque_in_un_anno(t: TestContext) -> void:
	var s := _world(true)
	var fleet := _frigates(s)
	t.assert_true(GameCommands.sails_anywhere(s, fleet), "flotta di sole fregate")
	t.assert_false(s.campaign.region(fleet.region).neighbours.has("ID_MARE_QUATTRO"), "MARE_QUATTRO non confina")
	var r := GameCommands.order_move(s, "FN_ALPHA", fleet.id, PackedStringArray(["ID_MARE_QUATTRO"]))
	t.assert_true(bool(r["ok"]), "ordine accettato: %s" % str(r.get("errore", "")))
	t.assert_eq(fleet.path.size(), 1, "un solo passo")
	t.assert_true(CampaignUiMoves.army_reach(s, fleet).has("ID_MARE_QUATTRO"), "sulla mappa tutto il mare e' raggiungibile")
	TurnProcessor.end_year(s)
	t.assert_eq(s.army(fleet.id).region, "ID_MARE_QUATTRO", "in un anno e' arrivata")


func test_anche_con_il_percorso_disegnato_dall_interfaccia(t: TestContext) -> void:
	var s := _world(true)
	var fleet := _frigates(s)
	var route := GameCommands.fleet_path(s, fleet.id, "ID_MARE_QUATTRO")
	var r := GameCommands.order_move(s, "FN_ALPHA", fleet.id, route)
	t.assert_true(bool(r["ok"]))
	t.assert_eq(Array(fleet.path), ["ID_MARE_QUATTRO"], "va dritta all'ultima zona")


func test_flotta_mista_o_senza_regola_resta_limitata(t: TestContext) -> void:
	var s := _world(true)
	var fleet := _frigates(s)
	fleet.stacks.append(UnitStack.new("Galley", 1, 0))
	t.assert_false(GameCommands.sails_anywhere(s, fleet), "con una galea naviga come tutte")
	var s2 := _world(false)
	var f2 := _frigates(s2)
	t.assert_false(GameCommands.sails_anywhere(s2, f2), "senza la regola le fregate sono navi come le altre")
	var r := GameCommands.order_move(s2, "FN_ALPHA", f2.id, PackedStringArray(["ID_MARE_QUATTRO"]))
	t.assert_false(bool(r["ok"]), "MARE_QUATTRO non confina: ordine rifiutato")


func test_regola_letta_da_auror_cfg(t: TestContext) -> void:
	var rules := DynastyRules.new()
	t.assert_eq(rules.ships_anywhere("FN_DANISH"), SHIP, "di serie le Fregate del Drago")
	t.assert_eq(rules.ships_anywhere("FN_FRENCH"), "", "le altre fazioni no")
