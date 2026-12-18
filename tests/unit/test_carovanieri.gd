extends RefCounted
## Carovanieri e fiducia dei mercanti (RouteRequests, 18/12/2026). Mondo di prova sim_startpos.txt: ALTA (ALPHA, Merchant2)
## - BASSA (ALPHA) - MEZZA (BETA) - SOLA (ribelli), rotta di prova ALTA-BASSA-MEZZA.

const STARTPOS := "res://tests/fixtures/sim_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"
const A := "FN_ALPHA"
const B := "FN_BETA"


func _world() -> GameState:
	var campaign := StartposLoader.load_file(STARTPOS)
	var s := GameSetup.new_game(campaign, UnitProdLoader.load_file(UNITS), BuildingProdLoader.load_file(BUILDINGS), Rules.new(), 1)
	var rt := TradeRoutes.Route.new()
	rt.id = "prova"
	rt.name_it = "Rotta di prova"
	rt.regions = PackedStringArray(["ID_ALTA", "ID_BASSA", "ID_MEZZA"])
	s.rules.routes.routes = [rt]
	s.rules.routes.requests.on = true
	return s


func _events(s: GameState, kind: String) -> Array:
	return s.events.filter(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == kind)


func _band(s: GameState, region: String = "ID_BASSA") -> Army:
	return RouteBands.spawn_raiders(s, "prova", region)


func _clear(s: GameState, region: String) -> void:
	for a in s.armies_in(region).duplicate():
		if not RouteBands.is_band(s, a):
			s.remove_army(a)


func test_i_dati_accendono_i_carovanieri(t: TestContext) -> void:
	var c := TradeRoutes.load_file().requests
	t.assert_true(c.on)
	t.assert_eq(c.trust_start, 50)
	t.assert_false(Rules.new().routes.requests.on)


func test_la_fiducia_cambia_il_transito(t: TestContext) -> void:
	var s := _world()
	var alta := s.province("ID_ALTA")
	var base: float = TradeRoutes.transit_parts(s, alta)[0]["valore"]
	RouteRequests.add_trust(s, A, "prova", 50)
	var high: float = TradeRoutes.transit_parts(s, alta)[0]["valore"]
	t.assert_true(high > base, "%f > %f" % [high, base])
	RouteRequests.add_trust(s, A, "prova", -100)
	t.assert_true(TradeRoutes.transit_parts(s, alta)[0]["valore"] < base)
	t.assert_eq(RouteRequests.trust(s, A, "prova"), 0)


func test_il_giocatore_riceve_la_richiesta_l_ia_decide(t: TestContext) -> void:
	var s := _world()
	s.faction(A).is_player = true
	_band(s, "ID_MEZZA")
	RouteRequests.process_year(s)
	t.assert_eq(RouteRequests.requests_for(s, A).size(), 1, "ALPHA ha tappe sulla rotta")
	t.assert_true(RouteRequests.requests_for(s, B).is_empty(), "BETA (IA) ha gia' risposto")
	t.assert_eq(_events(s, GameState.EV_CARAVAN_REQUEST).size(), 1)


func test_caccia_riuscita_paga_il_premio(t: TestContext) -> void:
	var s := _world()
	var band := _band(s)
	var req := {"id": 1, "fazione": A, "rotta": "prova", "banda": band.id, "regione": band.region, "anno": s.year}
	RouteRequests.apply(s, req, RouteRequests.HUNT)
	var prize := int(s.route_pacts[0]["premio"])
	t.assert_true(prize > 0)
	var treasury := s.faction(A).treasury
	s.events.clear()
	s.add_event(GameState.EV_BAND_DEFEATED, {"fazione": A, "banda": str(band.id)})
	RouteRequests._pacts(s)
	t.assert_eq(s.faction(A).treasury, treasury + prize)
	t.assert_eq(RouteRequests.trust(s, A, "prova"), 50 + s.rules.routes.requests.hunt_trust)
	t.assert_true(s.route_pacts.is_empty())


func test_caccia_scaduta_toglie_fiducia(t: TestContext) -> void:
	var s := _world()
	var band := _band(s)
	RouteRequests.apply(s, {"id": 1, "fazione": A, "rotta": "prova", "banda": band.id, "regione": band.region, "anno": s.year}, RouteRequests.HUNT)
	s.year += s.rules.routes.requests.hunt_years
	s.events.clear()
	RouteRequests._pacts(s)
	t.assert_eq(RouteRequests.trust(s, A, "prova"), 50 + s.rules.routes.requests.hunt_fail)


func test_scorta_serve_un_esercito_e_alza_il_transito(t: TestContext) -> void:
	var s := _world()
	var band := _band(s)
	var req := {"id": 1, "fazione": A, "rotta": "prova", "banda": band.id, "regione": "ID_BASSA", "anno": s.year}
	for r in ["ID_ALTA", "ID_BASSA", "ID_MEZZA"]:
		for a in s.armies_in(r).duplicate():
			if a.faction == A:
				s.remove_army(a)
	t.assert_true(RouteRequests.option_problem(s, req, RouteRequests.ESCORT) != "", "senza eserciti niente scorta")
	s.create_army(A, "ID_BASSA", false).stacks.append(UnitStack.new("Spearmen", 60, 0))
	t.assert_eq(RouteRequests.option_problem(s, req, RouteRequests.ESCORT), "")
	var before := RouteRequests.transit_factor(s, A, "prova")
	RouteRequests.apply(s, req, RouteRequests.ESCORT)
	t.assert_true(RouteRequests.transit_factor(s, A, "prova") > before)
	RouteRequests._pacts(s)
	t.assert_eq(RouteRequests.trust(s, A, "prova"), 50 + s.rules.routes.requests.escort_trust, "un anno di scorta")
	_clear(s, "ID_BASSA")
	RouteRequests._pacts(s)
	t.assert_true(s.route_pacts.is_empty(), "esercito andato via: patto rotto")


func test_pedaggio_e_deviazione(t: TestContext) -> void:
	var s := _world()
	var band := _band(s)
	var value := TradeRoutes.value_of(s, s.rules.routes.routes[0])
	var treasury := s.faction(A).treasury
	RouteRequests.apply(s, {"id": 1, "fazione": A, "rotta": "prova", "banda": band.id, "regione": band.region, "anno": s.year}, RouteRequests.TOLL)
	t.assert_eq(s.faction(A).treasury, treasury + roundi(value * s.rules.routes.requests.toll))
	t.assert_true(TradeRoutes.value_of(s, s.rules.routes.routes[0]) < value, "i mercanti deviano")
	t.assert_eq(RouteRequests.trust(s, A, "prova"), 50 + s.rules.routes.requests.toll_trust)


func test_scelta_del_giocatore_e_richiesta_scaduta(t: TestContext) -> void:
	var s := _world()
	s.faction(A).is_player = true
	_band(s)
	RouteRequests.process_year(s)
	var req: Dictionary = RouteRequests.requests_for(s, A)[0]
	t.assert_false(bool(RouteRequests.choose(s, B, int(req["id"]), 3)["ok"]), "non tocca a BETA")
	var r := RouteRequests.choose(s, A, int(req["id"]), RouteRequests.REFUSE)
	t.assert_true(bool(r["ok"]))
	t.assert_true(RouteRequests.requests_for(s, A).is_empty())
	s.events.clear()   # a ogni fine anno il registro degli eventi riparte vuoto
	_band(s, "ID_MEZZA")
	RouteRequests.process_year(s)
	t.assert_eq(RouteRequests.requests_for(s, A).size(), 1)
	s.year += 1
	s.events.clear()
	RouteRequests.process_year(s)
	t.assert_true(RouteRequests.requests_for(s, A).is_empty(), "lasciata in sospeso: decide l'IA")


func test_la_fiducia_torna_verso_il_centro_e_la_carovana_d_oro(t: TestContext) -> void:
	var s := _world()
	RouteRequests.add_trust(s, A, "prova", 40)
	RouteRequests._drift(s)
	t.assert_eq(RouteRequests.trust(s, A, "prova"), 89)
	s.rules.routes.requests.gold_chance = 1.0
	var treasury := s.faction(A).treasury
	var rng := RandomNumberGenerator.new()
	RouteRequests._golden_caravans(s, rng)
	t.assert_true(s.faction(A).treasury > treasury)
	t.assert_eq(_events(s, GameState.EV_GOLDEN_CARAVAN).size(), 1, "solo ALPHA ha fiducia alta")


func test_finestra_della_richiesta(t: TestContext) -> void:
	var s := _world()
	s.faction(A).is_player = true
	_band(s)
	RouteRequests.process_year(s)
	var req: Dictionary = RouteRequests.requests_for(s, A)[0]
	var w := CampaignUiRoutes.request_window(s, A, int(req["id"]))
	t.assert_eq((w["opzioni"] as Array).size(), 4)
	t.assert_true(str(w["testo"]).contains("Rotta di prova"), str(w["testo"]))
	t.assert_true(CampaignUiRoutes.request_window(s, B, int(req["id"])).is_empty())


func test_carovanieri_nel_salvataggio(t: TestContext) -> void:
	var s := _world()
	RouteRequests.add_trust(s, A, "prova", 10)
	var d := SaveGame.to_dict(s)
	t.assert_true(d.has("carovanieri"))
	t.assert_eq(int((d["carovanieri"]["fiducia"] as Dictionary)["%s|prova" % A]), 60)


func test_l_ia_navale_vede_i_pirati_sui_suoi_porti(t: TestContext) -> void:
	var s := _world()
	RouteBands.spawn_pirates(s, "ID_MARE_NORD")
	var plan := AiPlan.new()
	plan.state = s
	plan.id = A
	t.assert_true(AiNavy.pirate_zones(plan).has("ID_MARE_NORD"), "ALTA si affaccia sul Mare del Nord")
	plan.id = B
	t.assert_false(AiNavy.pirate_zones(plan).has("ID_MARE_NORD"))
