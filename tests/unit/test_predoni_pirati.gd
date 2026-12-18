extends RefCounted
## Predoni e pirati (RouteBands, 18/12/2026): bande di ribelli sulle rotte e flotte ribelli chiamate pirati. Mondo di prova
## sim_startpos.txt: ALTA (ALPHA, porto su MARE_NORD) - BASSA (ALPHA) - MEZZA (BETA, porto su MARE_SUD) - SOLA (ribelli).

const STARTPOS := "res://tests/fixtures/sim_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"
const A := "FN_ALPHA"


func _world() -> GameState:
	var campaign := StartposLoader.load_file(STARTPOS)
	var s := GameSetup.new_game(campaign, UnitProdLoader.load_file(UNITS), BuildingProdLoader.load_file(BUILDINGS), Rules.new(), 1)
	var rt := TradeRoutes.Route.new()
	rt.id = "prova"
	rt.name_it = "Rotta di prova"
	rt.regions = PackedStringArray(["ID_ALTA", "ID_BASSA", "ID_MEZZA"])
	s.rules.routes.routes = [rt]
	return s


func _events(s: GameState, kind: String) -> Array:
	return s.events.filter(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == kind)


func _route(s: GameState) -> TradeRoutes.Route:
	return s.rules.routes.routes[0]


func test_i_dati_accendono_predoni_e_pirati(t: TestContext) -> void:
	var c := TradeRoutes.load_file().bands
	t.assert_true(c.raiders_on and c.pirates_on)
	t.assert_true(c.wild_routes.has("via_seta"))
	t.assert_false(Rules.new().routes.bands.raiders_on, "i mondi di prova restano quieti")


func test_la_banda_e_ribelle_alza_il_rischio_ma_non_blocca_la_provincia(t: TestContext) -> void:
	var s := _world()
	var before := TradeRoutes.risk_points(s, _route(s))[1]
	var band := RouteBands.spawn_raiders(s, "prova", "ID_BASSA")
	t.assert_true(band != null)
	t.assert_eq(band.faction, GameState.REBEL)
	t.assert_true(RouteBands.is_raider(s, band))
	t.assert_eq(TradeRoutes.risk_points(s, _route(s))[1], before + 2, "una banda vale due punti di rischio")
	t.assert_false(Economy.is_contested(s, s.province("ID_BASSA")), "la provincia rende ancora")
	t.assert_eq(_events(s, GameState.EV_RAIDERS_APPEAR).size(), 1)


func test_i_predoni_non_assediano_ne_conquistano(t: TestContext) -> void:
	var s := _world()
	for a in s.armies_in("ID_BASSA"):
		if a.faction == A:
			a.in_castle = true
	RouteBands.spawn_raiders(s, "prova", "ID_BASSA")
	WarProcessor.refresh_sieges(s)
	t.assert_false(s.is_besieged("ID_BASSA"))
	for a in s.armies_in("ID_BASSA").duplicate():
		if a.faction == A:
			s.remove_army(a)
	WarProcessor.conquests(s)
	t.assert_eq(s.province("ID_BASSA").owner, A, "la provincia resta di ALPHA")


func test_saccheggio_e_bottino_a_chi_li_sconfigge(t: TestContext) -> void:
	var s := _world()
	var band := RouteBands.spawn_raiders(s, "prova", "ID_BASSA")
	RouteBands._plunder(s)
	var loot := int(RouteBands.info(s, band)["bottino"])
	t.assert_true(loot > 0, "bottino %d" % loot)
	t.assert_eq(_events(s, GameState.EV_CARAVAN_RAIDED).size(), 1)
	var treasury := s.faction(A).treasury
	s.add_event(GameState.EV_BATTLE, {"vincitore": A, "eserciti_attaccanti": [99], "eserciti_difensori": [band.id]})
	s.remove_army(band)
	RouteBands._settle(s)
	t.assert_eq(s.faction(A).treasury, treasury + loot)
	t.assert_false(s.bands.has(str(band.id)))
	t.assert_eq(_events(s, GameState.EV_BAND_DEFEATED).size(), 1)


func test_una_banda_in_provincia_ribelle_entra_nella_guarnigione(t: TestContext) -> void:
	var s := _world()
	var band := RouteBands.spawn_raiders(s, "prova", "ID_BASSA")
	s.province("ID_BASSA").owner = GameState.REBEL
	RouteBands._settle(s)
	t.assert_false(RouteBands.is_band(s, band))
	t.assert_true(s.army(band.id) != null, "l'esercito resta, ora e' ribelle comune")


func test_la_leva_dei_ribelli_non_ingrossa_le_bande(t: TestContext) -> void:
	var s := _world()
	var band := RouteBands.spawn_raiders(s, "prova", "ID_SOLA")
	var stacks := band.stacks.size()
	RebelForces._add_men(s, s.province("ID_SOLA"), 300)
	t.assert_eq(band.stacks.size(), stacks)


func test_crescita_e_spostamento(t: TestContext) -> void:
	var s := _world()
	var band := RouteBands.spawn_raiders(s, "prova", "ID_BASSA")
	var stacks := band.stacks.size()
	s.year += s.rules.routes.bands.grow_years
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	RouteBands._grow(s, rng)
	t.assert_eq(band.stacks.size(), stacks + 1)
	t.assert_true(["ID_ALTA", "ID_BASSA", "ID_MEZZA"].has(band.region))


func test_probabilita_con_presidio_castello_e_rotte_selvagge(t: TestContext) -> void:
	var s := _world()
	s.rules.routes.bands.castle_step = 0.0
	for a in s.armies.duplicate():
		if a.region == "ID_BASSA":
			s.remove_army(a)
	var free := RouteBands.raider_chance(s, _route(s), 1, 0)
	s.create_army(A, "ID_BASSA", false).stacks.append(UnitStack.new("Spearmen", 60, 0))
	t.assert_eq(RouteBands.raider_chance(s, _route(s), 1, 0), free * s.rules.routes.bands.guarded_factor, "presidio")
	t.assert_true(RouteBands.raider_chance(s, _route(s), 1, 2) > RouteBands.raider_chance(s, _route(s), 1, 0), "rischio")
	_route(s).id = "via_seta"
	t.assert_true(RouteBands.raider_chance(s, _route(s), 1, 0) > free * s.rules.routes.bands.guarded_factor, "deserto e steppa")


func test_nessuna_banda_nei_primi_anni(t: TestContext) -> void:
	var s := _world()
	var c := s.rules.routes.bands
	c.raiders_on = true
	c.raider_chance = 1.0
	RouteBands.process_year(s)
	t.assert_true(s.bands.is_empty(), "anni di tregua")
	s.year = s.campaign.start_year + c.grace_years
	RouteBands.process_year(s)
	t.assert_eq(s.bands.size(), 1, "una banda nuova per rotta all'anno")


func test_pirati_depredano_i_porti_e_si_chiamano_pirati(t: TestContext) -> void:
	var s := _world()
	var fleet := RouteBands.spawn_pirates(s, "ID_MARE_NORD")
	t.assert_true(fleet != null and fleet.is_fleet and RouteBands.is_pirate(fleet))
	var treasury := s.faction(A).treasury
	RouteBands._plunder(s)
	t.assert_eq(s.faction(A).treasury, treasury - s.rules.routes.bands.pirate_take, "ALTA e' un porto di ALPHA")
	t.assert_eq(CampaignUiText.army_title(fleet, s), "Flotta dei pirati")
	t.assert_eq(CampaignUiText.force_of(GameState.REBEL, true), "la flotta dei pirati")


func test_nomi_delle_bande(t: TestContext) -> void:
	var s := _world()
	var band := RouteBands.spawn_raiders(s, "prova", "ID_BASSA")
	t.assert_eq(CampaignUiText.army_title(band, s), "Banda di predoni")
	t.assert_eq(CampaignUiText.force(band, s), "la banda di predoni")
	t.assert_eq(CampaignUiText.force(band, s, "di"), "della banda di predoni")


func test_le_bande_restano_nel_salvataggio(t: TestContext) -> void:
	var s := _world()
	var band := RouteBands.spawn_raiders(s, "prova", "ID_BASSA")
	var d := SaveGame.to_dict(s)
	t.assert_true(d.has("bande"))
	t.assert_true((d["bande"] as Dictionary).has(str(band.id)))


func test_i_pirati_si_disperdono_dopo_anni(t: TestContext) -> void:
	var s := _world()
	var fleet := RouteBands.spawn_pirates(s, "ID_MARE_NORD")
	s.year += s.rules.routes.bands.pirate_life
	RouteBands._grow(s, RandomNumberGenerator.new())
	t.assert_true(s.army(fleet.id) == null, "flotta sparita")
	t.assert_false(s.bands.has(str(fleet.id)))
