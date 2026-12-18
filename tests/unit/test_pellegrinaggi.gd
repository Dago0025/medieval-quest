extends RefCounted
## Vie di pellegrinaggio (PilgrimRoutes, 18/12/2026). Mondo di prova sim_startpos.txt: ALTA e BASSA di ALPHA (cattolici),
## MEZZA di BETA (musulmani); via di prova ALTA-BASSA-MEZZA con meta MEZZA.

const STARTPOS := "res://tests/fixtures/sim_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"
const A := "FN_ALPHA"
const B := "FN_BETA"


func _world(faith: String = PilgrimRoutes.CHRISTIANS) -> GameState:
	var campaign := StartposLoader.load_file(STARTPOS)
	var s := GameSetup.new_game(campaign, UnitProdLoader.load_file(UNITS), BuildingProdLoader.load_file(BUILDINGS), Rules.new(), 1)
	var rt := TradeRoutes.Route.new()
	rt.id = "via_prova"
	rt.name_it = "Via di prova"
	rt.pilgrimage = faith
	rt.regions = PackedStringArray(["ID_ALTA", "ID_BASSA", "ID_MEZZA"])
	s.rules.routes.routes = [rt]
	s.rules.routes.pilgrims.on = true
	for fam in ["CHURCH", "MOSQUE"]:
		for lv in s.buildings.get_family(fam).levels:
			lv.faith = 1.0   # nel file di prova le chiese non convertono: qui fanno da ospizio
	return s


func _leader(s: GameState, faction_id: String) -> Character:
	var c := s.leader_of(faction_id)
	if c == null:
		c = s.create_character(faction_id)   # il mondo di prova non ha capi
		c.role = Character.ROLE_LEADER
		c.forename = "Capo"
		s.invalidate_commanders()
	return c


func _rt(s: GameState) -> TradeRoutes.Route:
	return s.rules.routes.routes[0]


func test_i_dati_hanno_le_due_vie(t: TestContext) -> void:
	var cfg := TradeRoutes.load_file()
	var ids := {}
	for rt in cfg.routes:
		if rt.pilgrimage != "":
			ids[rt.id] = rt
	t.assert_true(ids.has("via_pellegrini") and ids.has("via_hajj"), str(ids.keys()))
	t.assert_eq((ids["via_pellegrini"] as TradeRoutes.Route).regions[-1], "ID_JERUSALEM")
	t.assert_eq((ids["via_hajj"] as TradeRoutes.Route).regions[-1], "ID_ARABIA")
	t.assert_eq((ids["via_pellegrini"] as TradeRoutes.Route).pilgrimage, PilgrimRoutes.CHRISTIANS)
	t.assert_true(cfg.pilgrims.on)


func test_ospizio_della_stessa_fede_o_pedaggio(t: TestContext) -> void:
	var s := _world()
	var bassa := s.province("ID_BASSA")
	var mezza := s.province("ID_MEZZA")
	bassa.buildings.erase("CHURCH")
	t.assert_eq(PilgrimRoutes.stage_share(s, bassa, _rt(s)), 0.0, "cattolici senza chiesa: niente")
	bassa.set_level("CHURCH", 1)
	t.assert_eq(PilgrimRoutes.stage_share(s, bassa, _rt(s)), s.rules.routes.pilgrims.share)
	t.assert_eq(PilgrimRoutes.stage_share(s, mezza, _rt(s)), s.rules.routes.pilgrims.toll_share, "musulmani: pedaggio")
	t.assert_true(TradeRoutes.transit_of(s, bassa) > 0, "incassa anche senza mercato")


func test_la_meta_e_la_storia_cambiano_il_flusso(t: TestContext) -> void:
	var s := _world()
	var c := s.rules.routes.pilgrims
	s.year = 1100
	t.assert_eq(PilgrimRoutes.flow_factor(s, _rt(s)), c.goal_other, "meta musulmana")
	s.province("ID_MEZZA").owner = A
	t.assert_eq(PilgrimRoutes.flow_factor(s, _rt(s)), c.goal_faith, "meta cristiana")
	s.year = c.great_year
	t.assert_eq(PilgrimRoutes.flow_factor(s, _rt(s)), c.goal_faith * c.great_factor, "grande pellegrinaggio")
	s.province("ID_MEZZA").owner = B
	s.year = 1015
	t.assert_eq(PilgrimRoutes.flow_factor(s, _rt(s)), 0.0, "Santo Sepolcro distrutto")


func test_hajj_favorisce_i_musulmani(t: TestContext) -> void:
	var s := _world(PilgrimRoutes.MUSLIMS)
	var mezza := s.province("ID_MEZZA")
	mezza.set_level("MOSQUE", 1)
	t.assert_true(PilgrimRoutes.same_faith(s, B, _rt(s)))
	t.assert_false(PilgrimRoutes.same_faith(s, A, _rt(s)))
	t.assert_eq(PilgrimRoutes.stage_share(s, mezza, _rt(s)), s.rules.routes.pilgrims.share)
	t.assert_eq(PilgrimRoutes.flow_factor(s, _rt(s)), s.rules.routes.pilgrims.goal_faith, "La Mecca musulmana")


func test_zelo_pieta_ed_eventi(t: TestContext) -> void:
	var s := _world()
	var alta := s.province("ID_ALTA")
	var mezza := s.province("ID_MEZZA")
	alta.zeal = 40
	mezza.zeal = 40
	mezza.owner = A
	s.year = 1010
	var leader := _leader(s, A)
	leader.piety = 2
	PilgrimRoutes.process_year(s)
	t.assert_eq(alta.zeal, 40 + s.rules.routes.pilgrims.zeal)
	t.assert_eq(leader.piety, 3, "anno multiplo di 10 con la meta: +1 pieta'")
	s.year = s.rules.routes.pilgrims.great_year
	PilgrimRoutes.process_year(s)
	t.assert_eq(s.events.filter(func(e: Dictionary) -> bool: return str(e["tipo"]) == GameState.EV_PILGRIMAGE).size(), 1)


func test_caccia_ai_predoni_sulla_via_benedetta(t: TestContext) -> void:
	var s := _world()
	s.rules.routes.requests.on = true
	var band := RouteBands.spawn_raiders(s, "via_prova", "ID_BASSA")
	RouteRequests.apply(s, {"id": 1, "fazione": A, "rotta": "via_prova", "banda": band.id, "regione": "ID_BASSA", "anno": s.year}, RouteRequests.HUNT)
	var leader := _leader(s, A)
	leader.piety = 2
	s.events.clear()
	s.add_event(GameState.EV_BAND_DEFEATED, {"fazione": A, "banda": str(band.id)})
	RouteRequests._pacts(s)
	t.assert_eq(leader.piety, 3)


func test_chi_protegge_i_pellegrini_ha_il_favore_del_papa(t: TestContext) -> void:
	var s := _world()
	s.rules.routes.requests.on = true
	_leader(s, A)
	s.faction(A).excommunicated = true
	var band := RouteBands.spawn_raiders(s, "via_prova", "ID_BASSA")
	RouteRequests.apply(s, {"id": 1, "fazione": A, "rotta": "via_prova", "banda": band.id, "regione": "ID_BASSA", "anno": s.year}, RouteRequests.HUNT)
	s.events.clear()
	s.add_event(GameState.EV_BAND_DEFEATED, {"fazione": A, "banda": str(band.id)})
	RouteRequests._pacts(s)
	t.assert_false(s.faction(A).excommunicated, "scomunica revocata")
	t.assert_true(PilgrimRoutes.has_papal_favor(s, A))
	s.year += s.rules.routes.pilgrims.favor_years + 1
	t.assert_false(PilgrimRoutes.has_papal_favor(s, A), "il favore scade")


func test_scheda_rapida_della_rotta(t: TestContext) -> void:
	var s := _world()
	s.faction(A).is_player = true
	RouteBands.spawn_raiders(s, "via_prova", "ID_BASSA")
	var d := CampaignUiRoutes.route_card(s, A, "via_prova")
	t.assert_eq(str(d["nome"]), "Via di prova")
	t.assert_true(str(d["sottotitolo"]).contains("pellegrinaggio"), str(d["sottotitolo"]))
	t.assert_eq((d["dati"] as Array).size(), 3)
	var text := "\n".join(d["righe"] as PackedStringArray)
	t.assert_true(text.contains("Predoni a:"), text)
	t.assert_true(str((d["rischio"] as Dictionary)["testo"]).contains("rischio"), "la banda mette a rischio la via")
	t.assert_true(CampaignUiRoutes.route_card(s, A, "nessuna").is_empty())


func test_ogni_rotta_ha_la_descrizione_in_due_lingue(t: TestContext) -> void:
	var cfg := ConfigFile.new()
	t.assert_eq(cfg.load(CampaignUiRoutes.DESCRIPTIONS), OK)
	for rt in TradeRoutes.load_file().routes:
		t.assert_true(str(cfg.get_value(rt.id, "it", "")) != "", "%s in italiano" % rt.id)
		t.assert_true(str(cfg.get_value(rt.id, "en", "")) != "", "%s in inglese" % rt.id)


func test_clic_sulla_linea_della_rotta(t: TestContext) -> void:
	var rt := TradeRoutes.Route.new()
	rt.id = "linea"
	rt.pieces = [{"punti": PackedVector2Array([Vector2(0, 0), Vector2(100, 0)]), "tappe": PackedInt32Array([0, 0])}]
	var layer := RouteLayer.new()
	layer._routes = [rt]
	layer._drawn = {"linea": true}
	layer.visible = true
	t.assert_eq(layer.route_at(Vector2(50, 3), 5.0), "linea")
	t.assert_eq(layer.route_at(Vector2(50, 9), 5.0), "", "troppo lontano")
	layer.visible = false
	t.assert_eq(layer.route_at(Vector2(50, 0), 5.0), "", "rotte nascoste: niente clic")
	layer.free()


func _themes(ws: Array[Dictionary]) -> Array:
	return ws.map(func(w: Dictionary) -> String: return str(w["tema"]))


## Rotte vive (18/12/2026): finestre illustrate degli eventi delle rotte con le tavole RV01-RV09 (assets/eventi/<tema>).
func test_avvisi_illustrati_delle_rotte(t: TestContext) -> void:
	var s := _world()
	s.events.clear()
	RouteBands.spawn_raiders(s, "via_prova", "ID_BASSA")
	var ws := CampaignUiAlerts.windows(s, A)
	t.assert_eq(_themes(ws), ["pellegrini_assaliti"], "predoni sulla tappa di chi la tiene")
	t.assert_eq(str(ws[0]["luogo"]), "ID_BASSA")
	t.assert_eq(str(ws[0]["esito"]), CampaignUiAlerts.ESITO_BAD)
	t.assert_true(CampaignUiAlerts.windows(s, B).is_empty(), "gli altri non la vedono")
	s.events.clear()
	s.year = s.rules.routes.pilgrims.great_year
	PilgrimRoutes.process_year(s)
	t.assert_true(_themes(CampaignUiAlerts.windows(s, B)).has("grande_peregrinazione"), "l'evento storico lo vedono tutti")
	s.events.clear()
	s.add_event(GameState.EV_BAND_DEFEATED, {"fazione": A, "regione": "ID_BASSA", "bottino": 50, "testo": "x"})
	s.add_event(GameState.EV_BAND_DEFEATED, {"fazione": "", "regione": "ID_BASSA", "bottino": 0, "testo": "pirati dispersi"})
	s.add_event(GameState.EV_GOLDEN_CARAVAN, {"fazione": A, "regione": "ID_BASSA", "rotta": "via_prova", "testo": "x"})
	s.add_event(GameState.EV_CARAVAN_PACT, {"fazione": A, "regione": "ID_BASSA", "rotta": "via_prova", "riuscito": false, "testo": "x"})
	ws = CampaignUiAlerts.windows(s, A)
	t.assert_eq(_themes(ws), ["bottino", "carovana_oro", "carovanieri"])
	t.assert_eq(str(ws[2]["esito"]), CampaignUiAlerts.ESITO_BAD, "patto mancato")
	for theme in ["predoni", "pellegrini_assaliti", "hajj", "pirati", "bottino", "carovanieri", "carovana_oro", "sepolcro_distrutto", "grande_peregrinazione"]:
		t.assert_true(CampaignUiAlerts.THEMES.has(theme), theme)
		t.assert_true(EventArt.theme_texture(theme, "prova") != null, "tavola di " + theme)


func test_tavola_secondo_la_via(t: TestContext) -> void:
	var s := _world()
	t.assert_eq(CampaignUiRoutes.raid_theme(s, "via_prova"), "pellegrini_assaliti")
	t.assert_eq(CampaignUiRoutes.caravan_theme(s, "via_prova"), "carovanieri")
	_rt(s).pilgrimage = "musulmani"
	t.assert_eq(CampaignUiRoutes.raid_theme(s, "via_prova"), "hajj")
	t.assert_eq(CampaignUiRoutes.caravan_theme(s, "via_prova"), "hajj")
	_rt(s).pilgrimage = ""
	t.assert_eq(CampaignUiRoutes.raid_theme(s, "via_prova"), "predoni")
	s.events.clear()
	s.add_event(GameState.EV_PIRATES_APPEAR, {"fazione": GameState.REBEL, "regione": "ID_MARE", "vittime": [A], "testo": "x"})
	t.assert_eq(_themes(CampaignUiAlerts.windows(s, A)), ["pirati"])
	t.assert_true(CampaignUiAlerts.windows(s, B).is_empty(), "pirati lontani dai propri porti")
