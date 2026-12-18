extends RefCounted
## Rotte commerciali della mappa del mondo (13/12/2026, richiesta di Federico): 7 di terra e 2 oceaniche dal castello di
## partenza al castello d'arrivo, transito alle tappe con un edificio commerciale, rotta spezzata da ribelli e guerre,
## oceaniche aperte solo dal contatto tra due continenti (Auror e ribelli esclusi). Mondo di prova sim_startpos.txt:
## ALTA (ALPHA, Merchant2, porto) - BASSA (ALPHA) - MEZZA (BETA, porto) - SOLA (ribelli).

const STARTPOS := "res://tests/fixtures/sim_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"


func _world() -> GameState:
	var campaign := StartposLoader.load_file(STARTPOS)
	var s := GameSetup.new_game(campaign, UnitProdLoader.load_file(UNITS), BuildingProdLoader.load_file(BUILDINGS), Rules.new(), 1)
	return s


func _route(regions: Array, ocean: bool = false) -> TradeRoutes.Route:
	var rt := TradeRoutes.Route.new()
	rt.id = "prova_mare" if ocean else "prova"
	rt.name_it = "Rotta di prova"
	rt.kind = "mare" if ocean else "terra"
	rt.regions = PackedStringArray(regions)
	if ocean:
		rt.contact = [["europa"], ["americhe"]]
	return rt


func test_i_dati_hanno_sette_rotte_di_terra_e_due_oceaniche(t: TestContext) -> void:
	var cfg := TradeRoutes.load_file()
	t.assert_true(cfg.errors.is_empty(), ", ".join(cfg.errors))
	t.assert_eq(cfg.routes.size(), 11, "7 di terra, 2 oceaniche e, dal 18/12/2026, 2 vie di pellegrinaggio")
	var ocean := 0
	var pilgrims := 0
	for rt in cfg.routes:
		if rt.is_ocean():
			ocean += 1
			t.assert_eq(rt.regions.size(), 2, "%s: due porti" % rt.id)
		if rt.pilgrimage != "":
			pilgrims += 1
		t.assert_false(rt.pieces.is_empty(), "%s ha una linea" % rt.id)
		for piece in rt.pieces:
			t.assert_eq((piece["punti"] as PackedVector2Array).size(), (piece["tappe"] as PackedInt32Array).size(), rt.id)
	t.assert_eq(ocean, 2)
	t.assert_eq(pilgrims, 2)
	t.assert_true(cfg.zoom_show > 0.0 and cfg.zoom_full > cfg.zoom_show, "soglie di zoom")


func test_la_rotta_parte_e_arriva_ai_castelli(t: TestContext) -> void:
	# il primo e l'ultimo punto di ogni rotta sono i castelli della regione di partenza e d'arrivo (startpos del mondo)
	var path := "res://data/mappa_mondo/startpos_mondo.txt"
	if not FileAccess.file_exists(path):
		t.skip("startpos del mondo assente")
		return
	var castles := {}
	for line in FileAccess.get_file_as_string(path).split("\n"):
		if line.begins_with("SetCastle::"):
			var parts := line.split("\t", false)
			if parts.size() >= 4:
				castles[parts[1].strip_edges()] = Vector2(float(parts[2]) / 16.0, float(parts[3]) / 16.0)
	for rt in TradeRoutes.load_file().routes:
		var first: Vector2 = (rt.pieces[0]["punti"] as PackedVector2Array)[0]
		var last_piece: PackedVector2Array = rt.pieces[-1]["punti"]
		var last: Vector2 = last_piece[last_piece.size() - 1]
		t.assert_true(castles.has(rt.regions[0]) and first.distance_to(castles[rt.regions[0]]) < 1.0, "%s parte dal castello" % rt.id)
		t.assert_true(castles.has(rt.regions[-1]) and last.distance_to(castles[rt.regions[-1]]) < 1.0, "%s arriva al castello" % rt.id)


func test_transito_solo_con_l_edificio_commerciale(t: TestContext) -> void:
	var s := _world()
	s.rules.routes.routes = [_route(["ID_ALTA", "ID_BASSA", "ID_MEZZA"])]
	var alta := s.province("ID_ALTA")
	var bassa := s.province("ID_BASSA")
	t.assert_true(TradeRoutes.transit_of(s, alta) > 0, "ALTA ha Merchant2")
	t.assert_eq(TradeRoutes.transit_of(s, bassa), 0, "BASSA senza edificio commerciale")
	bassa.set_level("MERCHANT", 1)
	t.assert_true(TradeRoutes.transit_of(s, bassa) > 0)
	var parts := Economy.trade_breakdown(s, bassa, s.campaign.region("ID_BASSA"))
	t.assert_eq(int(parts["terrestre"]), TradeRoutes.transit_of(s, bassa), "voce terrestre del commercio")
	t.assert_true(int(Economy.province_income(s, bassa)["commercio_terrestre"]) > 0)


func test_fuori_dagli_anni_la_rotta_e_chiusa(t: TestContext) -> void:
	var s := _world()
	var rt := _route(["ID_ALTA", "ID_BASSA", "ID_MEZZA"])
	rt.year_from = s.year + 5
	s.rules.routes.routes = [rt]
	t.assert_true(s.rules.routes.always_open, "13/12/2026: rotte di terra sempre aperte per impostazione")
	t.assert_true(TradeRoutes.is_open(s, rt))
	s.rules.routes.always_open = false
	t.assert_false(TradeRoutes.is_open(s, rt))
	t.assert_eq(TradeRoutes.transit_of(s, s.province("ID_ALTA")), 0)


func test_ribelli_e_guerre_riducono_il_transito_senza_interrompere(t: TestContext) -> void:
	# Federico, 13/12/2026: niente interrompe una rotta, guerre e ribelli fanno solo calare i profitti
	var s := _world()
	var rt := _route(["ID_ALTA", "ID_BASSA", "ID_MEZZA", "ID_SOLA"])
	s.rules.routes.routes = [rt]
	s.rules.routes.risk_step = 0.2
	s.rules.routes.risk_floor = 0.3
	var mezza := s.province("ID_MEZZA")
	mezza.set_level("MERCHANT", 1)
	# SOLA e' dei ribelli: un punto di rischio
	t.assert_eq(TradeRoutes.risk_points(s, rt), PackedInt32Array([0, 0, 0, 1]))
	t.assert_true(absf(TradeRoutes.risk_factor(s, rt) - 0.8) < 0.001, "un punto: -20%% (%s)" % TradeRoutes.risk_factor(s, rt))
	var with_rebels := TradeRoutes.transit_of(s, mezza)
	t.assert_true(with_rebels > 0, "la rotta passa anche accanto ai ribelli")
	s.declare_war("FN_ALPHA", "FN_BETA")
	t.assert_eq(TradeRoutes.risk_points(s, rt), PackedInt32Array([0, 1, 0, 1]), "guerra tra BASSA e MEZZA")
	var at_war := TradeRoutes.transit_of(s, mezza)
	t.assert_true(at_war > 0 and at_war < with_rebels, "in guerra rende meno ma rende")
	t.assert_eq(TradeRoutes.risky_stages(s, rt), [false, true, true, true] as Array[bool])
	s.rules.routes.risk_step = 0.6
	t.assert_true(absf(TradeRoutes.risk_factor(s, rt) - 0.3) < 0.001, "mai sotto il minimo (%s)" % TradeRoutes.risk_factor(s, rt))
	s.end_war("FN_ALPHA", "FN_BETA")
	s.province("ID_SOLA").owner = "FN_GAMMA"
	for a in s.armies_in("ID_SOLA").duplicate():
		s.remove_army(a)
	t.assert_eq(TradeRoutes.risk_points(s, rt), PackedInt32Array([0, 0, 0, 0]), "rotta sicura")
	t.assert_true(TradeRoutes.transit_of(s, mezza) > with_rebels)


func test_monopolio_e_tetto(t: TestContext) -> void:
	var s := _world()
	s.rules.routes.routes = [_route(["ID_ALTA", "ID_BASSA", "ID_MEZZA"])]
	var alta := s.province("ID_ALTA")
	var two := TradeRoutes.transit_of(s, alta)
	s.province("ID_MEZZA").owner = "FN_ALPHA"
	t.assert_true(TradeRoutes.transit_of(s, alta) > two, "tre tappe di fila: monopolio")
	s.rules.routes.province_cap = 3
	t.assert_eq(TradeRoutes.transit_of(s, alta), 3, "tetto per provincia")


func test_oceanica_solo_dopo_il_contatto(t: TestContext) -> void:
	var s := _world()
	var rt := _route(["ID_ALTA", "ID_MEZZA"], true)
	s.rules.routes.routes = [rt]
	s.rules.routes.continents = {"ID_ALTA": "europa", "ID_BASSA": "europa", "ID_MEZZA": "europa", "ID_SOLA": "americhe"}
	s.campaign.faction("FN_ALPHA").leader_region = "ID_ALTA"
	s.campaign.faction("FN_BETA").leader_region = "ID_MEZZA"
	TradeRoutes.update_contacts(s)
	t.assert_false(TradeRoutes.is_open(s, rt), "tutti europei: nessun contatto")
	t.assert_eq(TradeRoutes.transit_of(s, s.province("ID_ALTA")), 0)
	# SOLA nelle Americhe: i ribelli non contano
	t.assert_true(TradeRoutes.update_contacts(s).is_empty(), "ribelli esclusi")
	# BETA viene dalle Americhe e confina con ALPHA: contatto, la rotta si apre con un avviso
	s.rules.routes.continents["ID_MEZZA"] = "americhe"
	var opened := TradeRoutes.update_contacts(s)
	t.assert_eq(opened, PackedStringArray(["prova_mare"]))
	t.assert_true(TradeRoutes.is_open(s, rt))
	t.assert_true(s.continent_contacts.has(TradeRoutes.pair_key("europa", "americhe")))
	var ev_found := false
	for e in s.events:
		if str(e.get("tipo", "")) == GameState.EV_TRADE_ROUTE:
			ev_found = true
	t.assert_true(ev_found, "evento della rotta aperta")
	t.assert_true(TradeRoutes.transit_of(s, s.province("ID_ALTA")) > 0, "porto e mercante ad ALTA, porto a MEZZA")
	t.assert_true(TradeRoutes.update_contacts(s).is_empty(), "si apre una volta sola")


func test_gli_auror_non_contano_per_il_contatto(t: TestContext) -> void:
	var before := Scenario.auror
	Scenario.auror = true
	t.assert_false(TradeRoutes._counts(AurorUnits.faction()), "Auror esclusi in modalita' Auror")
	t.assert_false(TradeRoutes._counts(GameState.REBEL))
	t.assert_true(TradeRoutes._counts("FN_ALPHA"))
	Scenario.auror = false
	t.assert_true(TradeRoutes._counts(AurorUnits.faction()), "nello scenario storico i Danesi contano")
	Scenario.auror = before


func test_contatti_e_rotte_aperte_nel_salvataggio(t: TestContext) -> void:
	var s := _world()
	s.continent_contacts = {"americhe|europa": 1492}
	s.trade_routes_opened = {"atlantico": 1492}
	var d := SaveGame.to_dict(s)
	var back := SaveGame.from_dict(d, s.campaign, s.units, s.buildings, s.rules)
	var s2: GameState = back.get("stato", back.get("state", null))
	t.assert_true(s2 != null, "salvataggio riletto")
	if s2 != null:
		t.assert_eq(int(s2.continent_contacts.get("americhe|europa", 0)), 1492)
		t.assert_eq(int(s2.trade_routes_opened.get("atlantico", 0)), 1492)


func test_l_ia_preferisce_liberare_le_rotte_dai_ribelli(t: TestContext) -> void:
	var s := _world()
	var rt := _route(["ID_ALTA", "ID_BASSA", "ID_MEZZA", "ID_SOLA"])
	s.rules.routes.routes = [rt]
	t.assert_true(is_equal_approx(TradeRoutes.ai_target_factor(s, "FN_ALPHA", "ID_SOLA"), s.rules.routes.ai_rebel_stake), "SOLA ribelle sulla rotta di ALPHA")
	t.assert_true(is_equal_approx(TradeRoutes.ai_target_factor(s, "FN_GAMMA", "ID_SOLA"), s.rules.routes.ai_rebel_route), "GAMMA non ha tappe")
	t.assert_true(is_equal_approx(TradeRoutes.ai_target_factor(s, "FN_ALPHA", "ID_MEZZA"), 1.0), "MEZZA non e' ribelle")
	s.rules.routes.routes = [_route(["ID_ALTA", "ID_BASSA"])]
	t.assert_true(is_equal_approx(TradeRoutes.ai_target_factor(s, "FN_ALPHA", "ID_SOLA"), 1.0), "SOLA fuori dalle rotte")


func test_la_scheda_della_provincia_dice_rotte_e_impatto(t: TestContext) -> void:
	var s := _world()
	var rt := _route(["ID_ALTA", "ID_BASSA", "ID_MEZZA", "ID_SOLA"])
	s.rules.routes.routes = [rt]
	var lines := TradeRoutes.province_lines(s, s.province("ID_ALTA"))
	t.assert_eq(lines.size(), 1)
	var l: Dictionary = lines[0]
	t.assert_eq(int(l["tappa"]), 1)
	t.assert_eq(int(l["tappe"]), 4)
	t.assert_eq(str(l["stato"]), "a rischio", "SOLA ribelle")
	t.assert_true(int(l["rischio"]) > 0)
	t.assert_true(int(l["transito"]) > 0 and str(l["nota"]) == "", "ALTA ha il mercante")
	var bassa: Dictionary = TradeRoutes.province_lines(s, s.province("ID_BASSA"))[0]
	t.assert_eq(int(bassa["transito"]), 0)
	t.assert_true(str(bassa["nota"]) != "", "BASSA senza mercante: si dice perche'")
	var d := CampaignUiDetails.province_overview(s, "FN_ALPHA", "ID_ALTA")
	t.assert_eq((d.get("rotte_commerciali", []) as Array).size(), 1, "dati della scheda")
