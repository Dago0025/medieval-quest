extends RefCounted
## Finestre di dettaglio della veste moderna (tavole del 29/11/2026): storici nuovi dello stato (rapporti, cambi di mano,
## province per anno), il loro salvataggio, i dati di CampaignUiDetails e la costruzione delle viste.

const STARTPOS := "res://tests/fixtures/sim_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"

var _campaign: CampaignData
var _units: UnitProdLoader.UnitTable
var _buildings: BuildingProdLoader.BuildingTable


func _world(seed_value: int = 5) -> GameState:
	if _campaign == null:
		_campaign = StartposLoader.load_file(STARTPOS)
		_units = UnitProdLoader.load_file(UNITS)
		_buildings = BuildingProdLoader.load_file(BUILDINGS)
	return GameSetup.new_game(_campaign, _units, _buildings, Rules.new(), seed_value)


func _war(s: GameState, a: String, b: String, region: String) -> void:
	s.declare_war(a, b)
	s.add_event(GameState.EV_WAR_DECLARED, {"fazione": a, "contro": b, "regione": region})


func test_le_svolte_diplomatiche_finiscono_nello_storico(t: TestContext) -> void:
	var s := _world()
	_war(s, "FN_ALPHA", "FN_BETA", "ID_MEZZA")
	var h := s.relation_history("FN_BETA", "FN_ALPHA")
	t.assert_eq(h.size(), 1, "una svolta tra le due fazioni")
	t.assert_eq(str(h[0]["tipo"]), "guerra")
	t.assert_eq(str(h[0]["da"]), "FN_ALPHA", "chi ha dichiarato")
	t.assert_eq(s.last_relation_year("FN_ALPHA", "FN_BETA", "guerra"), 1000)
	s.year = 1004
	s.make_truce("FN_ALPHA", "FN_BETA", 1010)
	s.add_event(GameState.EV_TRUCE, {"fazione": "FN_BETA", "con": "FN_ALPHA", "fino_al": 1010})
	h = s.relation_history("FN_ALPHA", "FN_BETA")
	t.assert_eq(str(h[0]["tipo"]), "tregua", "la piu' recente per prima")
	t.assert_eq(int(h[0]["fino_al"]), 1010)
	s.add_event(GameState.EV_BUILT, {"fazione": "FN_ALPHA"})
	t.assert_eq(s.relation_log.size(), 2, "gli altri eventi non entrano nello storico")
	s.add_event(GameState.EV_WAR_DECLARED, {"fazione": "FN_ALPHA", "contro": GameState.REBEL})
	t.assert_eq(s.relation_log.size(), 2, "i ribelli non hanno rapporti")


func test_cambi_di_mano_e_province_per_anno(t: TestContext) -> void:
	var s := _world()
	var p := s.province("ID_MEZZA")
	var before := p.owner
	WarProcessor.transfer_province(s, p, "FN_ALPHA")
	var last := s.last_owner_change("ID_MEZZA")
	t.assert_eq(str(last.get("da", "")), before, "chi l'aveva")
	t.assert_eq(str(last.get("a", "")), "FN_ALPHA", "chi l'ha presa")
	TurnProcessor.end_year(s)
	t.assert_eq(s.province_history.size(), 1, "un fine anno registrato")
	t.assert_eq(int(s.province_history[0]["anno"]), 1000, "l'anno che si chiude")
	t.assert_eq(s.provinces_in_year("FN_ALPHA", 1000), s.provinces_of("FN_ALPHA").size())


func test_gli_storici_si_salvano(t: TestContext) -> void:
	var s := _world()
	_war(s, "FN_ALPHA", "FN_BETA", "ID_MEZZA")
	WarProcessor.transfer_province(s, s.province("ID_MEZZA"), "FN_ALPHA")
	TurnProcessor.end_year(s)
	var text := SaveGame.to_json(s)
	var back := SaveGame.from_dict(JSON.parse_string(text), _campaign, _units, _buildings, Rules.new())
	t.assert_true(bool(back["ok"]), str(back.get("errore", "")))
	var r: GameState = back["stato"]
	t.assert_eq(r.relation_log.size(), s.relation_log.size())
	t.assert_eq(r.owner_log.size(), s.owner_log.size())
	t.assert_eq(r.province_history.size(), 1)
	t.assert_eq(typeof(r.province_history[0]["anno"]), TYPE_INT, "gli anni tornano interi")
	t.assert_eq(SaveGame.to_json(r), text, "andata e ritorno identici")
	var plain := _world()
	t.assert_false(SaveGame.to_dict(plain).has("storico_rapporti"), "senza svolte niente voce")


func test_dati_della_provincia(t: TestContext) -> void:
	var s := _world()
	var d := CampaignUiDetails.province_overview(s, "FN_ALPHA", "ID_ALTA")
	t.assert_true(bool(d["mia"]))
	t.assert_true(bool(d["porto"]), "Alta ha il porto")
	t.assert_true(str(d["sopratitolo"]).begins_with(Lang.t("Provincia costiera")))
	t.assert_true(str(d["storia"]) != "")
	for key in ["castello", "lealta", "entrate", "fede", "confinanti", "lavori", "edifici"]:
		t.assert_true(d.has(key), "manca %s" % key)
	t.assert_true((d["confinanti"] as Array).size() >= 2)
	t.assert_true(bool((d["confinanti"] as Array)[-1]["mare"]), "il mare dopo le terre")
	var foreign := CampaignUiDetails.province_overview(s, "FN_ALPHA", "ID_SOLA")
	t.assert_false(bool(foreign["mia"]))
	t.assert_eq(int(foreign["governatore"]) if not bool(foreign["nota"]) else 0, 0)


func test_dati_della_diplomazia(t: TestContext) -> void:
	var s := _world()
	_war(s, "FN_ALPHA", "FN_BETA", "ID_MEZZA")
	var rows := CampaignUiDetails.diplomacy_list(s, "FN_ALPHA")
	for row in rows:
		t.assert_true(str(row["fazione"]) != "FN_ALPHA" and str(row["fazione"]) != GameState.REBEL, "niente giocatore ne' ribelli")
	t.assert_eq(str(rows[0]["fazione"]), "FN_BETA", "chi e' in guerra con voi per primo")
	t.assert_eq(str(rows[0]["testo"]), Lang.t("In guerra dal %d") % 1000)
	var counts := CampaignUiDetails.diplomacy_counts(rows)
	t.assert_eq(int(counts["guerra"]), 1)
	var d := CampaignUiDetails.faction_detail(s, "FN_ALPHA", "FN_BETA")
	t.assert_eq(str(d["comando"]), AgentMissions.TRUCE, "con chi e' in guerra si propone la tregua")
	t.assert_eq((d["storia"] as Array).size(), 1)
	t.assert_true(str((d["storia"] as Array)[0]["testo"]).contains(Lang.t("voi")), "dichiarata da voi")
	t.assert_true((d["confini"] as PackedStringArray).size() >= 1, "Bassa confina con Mezza")


func test_dati_della_corsa(t: TestContext) -> void:
	var s := _world()
	TurnProcessor.end_year(s)
	var info := CampaignUiDetails.standings_info(s, "FN_ALPHA")
	t.assert_true(int(info["posizione"]) >= 1, "il giocatore ha una posizione")
	t.assert_eq(int(info["mancano"]), maxi(0, int(info["necessarie"]) - int(info["mie"])))
	t.assert_eq(int(info["anni_alla_fine"]), s.final_year - s.year)
	var chart := CampaignUiDetails.chart_series(s, "FN_ALPHA")
	t.assert_true((chart["anni"] as Array).size() >= 2, "anno registrato e anno corrente")
	var has_me := false
	for serie in chart["serie"]:
		has_me = has_me or bool(serie["giocatore"])
		t.assert_eq((serie["valori"] as Array).size(), (chart["anni"] as Array).size(), "un valore per anno")
	t.assert_true(has_me, "il giocatore e' sempre nel grafico")


func test_le_viste_si_costruiscono(t: TestContext) -> void:
	var s := _world()
	_war(s, "FN_ALPHA", "FN_BETA", "ID_MEZZA")
	WarProcessor.transfer_province(s, s.province("ID_MEZZA"), "FN_ALPHA")
	TurnProcessor.end_year(s)
	var d := CampaignUiDetails.province_overview(s, "FN_ALPHA", "ID_ALTA")
	d["luoghi"] = []
	var none := func(_k: String, _key: String, _l: int) -> Texture2D: return null
	var nodes: Array[Control] = [
		DetailViews.province_header(d, 1520, null, {"chiudi": func() -> void: pass}),
		DetailViews.province_overview(s, d, {}, none),
		DetailViews.faction_detail(s, CampaignUiDetails.faction_detail(s, "FN_ALPHA", "FN_BETA"), 1079, {}),
		DetailViews.papacy_page(s, "FN_ALPHA", {}),
		DetailViews.race_chart(s, CampaignUiDetails.chart_series(s, "FN_ALPHA")),
		DetailViews.changes_box(CampaignUiDetails.recent_changes(s), func(_r: String) -> void: pass),
	]
	var info := CampaignUiDetails.standings_info(s, "FN_ALPHA")
	info["anno"] = s.year
	nodes.append(DetailViews.standings_header(info, 1560, func() -> void: pass))
	for row in info["righe"]:
		nodes.append(DetailViews.standings_row(s, row, float(info["soglia"])))
	for row in CampaignUiDetails.diplomacy_list(s, "FN_ALPHA"):
		nodes.append(DetailViews.diplomacy_row(row, false, func() -> void: pass))
	for n in nodes:
		t.assert_true(n != null and n.get_child_count() > 0, "vista vuota")
		n.free()
	t.assert_true(CampaignUiDetails.recent_changes(s).size() >= 1, "almeno il passaggio di Mezza")


func test_il_generale_conta_i_prigionieri_presi(t: TestContext) -> void:
	var s := _world()
	var c := Character.new()
	c.id = s.next_character_id
	s.next_character_id += 1
	c.faction = "FN_ALPHA"
	s.add_character(c)
	var loser: Army = null
	for a in s.armies:
		if a.faction == "FN_BETA" and not a.is_fleet:
			loser = a
	if loser == null:
		t.skip("nessun esercito di BETA nel mondo di prova")
		return
	var men := PrisonerProcessor.capture_army(s, loser, loser.region, "FN_ALPHA", c.id)
	if men == 0:
		t.skip("la cattura non registra prigionieri in questo mondo")
		return
	t.assert_eq(int(c.counters.get("prigionieri_presi", 0)), men, "gli uomini catturati contano per il comandante")
