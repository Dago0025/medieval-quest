extends RefCounted
## Cariche di corte ad ammiragli e agenti (ADR-213, OfficeHolders): l'ammiragliato preferisce un vero ammiraglio, la
## cattedrale un religioso, palazzo reale e cancelleria un emissario; in loro assenza i generali. Il titolare resta al suo
## posto: stelle in piu' all'ammiraglio, valore in piu' all'agente. Mondo di prova di test_sim_characters (ALPHA: ID_ALTA
## con porto e ID_BASSA, mare ID_MARE_NORD).

const STARTPOS := "res://tests/fixtures/dynasty_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"


func _world() -> GameState:
	return GameSetup.new_game(StartposLoader.load_file(STARTPOS), UnitProdLoader.load_file(UNITS), BuildingProdLoader.load_file(BUILDINGS), Rules.new(), 7)


func _office(s: GameState, building: String, warcraft: int = 0) -> void:
	var o := CampaignData.OfficeDef.new()
	o.faction = "FN_ALPHA"
	o.building = building
	o.display_name = "Carica " + building
	o.loyalty = 1
	o.warcraft = warcraft
	s.campaign.offices.append(o)
	s.province("ID_ALTA").set_level(building.to_upper(), 1)


func _fleet(s: GameState) -> Army:
	var f := s.create_army("FN_ALPHA", "ID_MARE_NORD", true)
	if f.admiral.is_empty():
		f.admiral = Admirals.new_admiral(s, f)
	f.admiral["stelle"] = 2
	return f


func _agent(s: GameState, unit_id: String, kind: String, valour: int) -> AgentState:
	var a := s.create_agent("FN_ALPHA", "ID_BASSA", unit_id, kind, 970)
	a.valour = valour
	a.name = "Prova"
	return a


func _general(s: GameState) -> Character:
	var c := s.create_character("FN_ALPHA")
	c.role = Character.ROLE_GENERAL
	c.forename = "Generale"
	c.birth_year = 960
	c.loyalty = 6
	c.region = "ID_ALTA"
	return c


func test_titolari_preferiti(t: TestContext) -> void:
	var s := _world()
	t.assert_eq(OfficeHolders.preferred_kind(s, "admiralty"), OfficeHolders.KIND_ADMIRAL)
	t.assert_eq(OfficeHolders.preferred_kind(s, "CATHEDRAL"), OfficeHolders.KIND_CLERIC)
	t.assert_eq(OfficeHolders.preferred_kind(s, "grand_mosque"), OfficeHolders.KIND_CLERIC)
	t.assert_eq(OfficeHolders.preferred_kind(s, "royal_palace"), OfficeHolders.KIND_ENVOY)
	t.assert_eq(OfficeHolders.preferred_kind(s, "chancellery"), OfficeHolders.KIND_ENVOY)
	t.assert_eq(OfficeHolders.preferred_kind(s, "marshals_palace"), "", "le cariche militari restano ai generali")
	var cfg := DynastyRules.load_file()
	t.assert_true(cfg.office_admiral.has("admiralty") and cfg.office_envoy.has("chancellery") and cfg.office_cleric.has("cathedral"), "personaggi.cfg")


func test_l_ammiragliato_va_prima_a_un_vero_ammiraglio(t: TestContext) -> void:
	var s := _world()
	var f := _fleet(s)
	_general(s)
	_office(s, "admiralty", 2)
	DynastyProcessor.assign_initial_titles(s, s.year)
	var h := OfficeHolders.holder(s, "FN_ALPHA", "admiralty")
	t.assert_eq(str(h.get("tipo", "")), OfficeHolders.HOLDER_ADMIRAL)
	t.assert_eq(int(h.get("id", 0)), f.id)
	t.assert_true(DynastyProcessor.office_holder(s, "FN_ALPHA", "admiralty") == null, "nessun generale")
	t.assert_eq(Admirals.stars(s, f), 4, "2 stelle + il comando della carica")


func test_senza_ammiragli_la_carica_va_a_un_generale(t: TestContext) -> void:
	var s := _world()
	for a in s.armies.duplicate():
		if a.is_fleet:
			s.armies.erase(a)
	_general(s)
	_office(s, "admiralty", 2)
	DynastyProcessor.assign_initial_titles(s, s.year)
	t.assert_true(OfficeHolders.holder(s, "FN_ALPHA", "admiralty").is_empty())
	t.assert_true(DynastyProcessor.office_holder(s, "FN_ALPHA", "admiralty") != null, "un generale")


func test_cariche_amministrative_agli_ambasciatori_e_religiose_agli_ecclesiastici(t: TestContext) -> void:
	var s := _world()
	_office(s, "royal_palace")
	_office(s, "cathedral")
	var spy := _agent(s, "Spy", AgentState.SPY, 6)
	var envoy := _agent(s, "Emissary", AgentState.EMISSARY, 3)
	var bishop := _agent(s, "Bishop", "BISHOP", 5)
	var ids := []
	for e in OfficeHolders.candidates(s, "FN_ALPHA", "royal_palace"):
		ids.append(int(e["id"]))
	t.assert_true(ids.has(envoy.id) and not ids.has(spy.id) and not ids.has(bishop.id), "emissari si', spie e vescovi no")
	t.assert_false(bool(GameCommands.assign_office_holder(s, "FN_ALPHA", OfficeHolders.HOLDER_AGENT, spy.id, "royal_palace")["ok"]))
	t.assert_true(bool(GameCommands.assign_office_holder(s, "FN_ALPHA", OfficeHolders.HOLDER_AGENT, envoy.id, "royal_palace")["ok"]))
	t.assert_eq(envoy.office, "royal_palace")
	t.assert_eq(envoy.valour, 4, "valore +1 con la carica")
	t.assert_true(bool(GameCommands.assign_office_holder(s, "FN_ALPHA", OfficeHolders.HOLDER_AGENT, bishop.id, "cathedral")["ok"]))
	t.assert_eq(str(OfficeHolders.holder(s, "FN_ALPHA", "cathedral")["id"]), str(bishop.id))
	t.assert_true(bool(GameCommands.revoke_office_holder(s, "FN_ALPHA", "royal_palace")["ok"]))
	t.assert_eq(envoy.office, "")
	t.assert_eq(envoy.valour, 3, "la revoca toglie il valore della carica")


func test_un_generale_nominato_toglie_la_carica_all_agente(t: TestContext) -> void:
	var s := _world()
	_office(s, "chancellery")
	var envoy := _agent(s, "Emissary", AgentState.EMISSARY, 10)
	OfficeHolders.assign(s, "FN_ALPHA", OfficeHolders.HOLDER_AGENT, envoy.id, "chancellery")
	t.assert_eq(envoy.valour, 10, "gia' al massimo: nessun bonus")
	var g := _general(s)
	t.assert_true(bool(GameCommands.assign_office(s, "FN_ALPHA", g.id, "chancellery")["ok"]))
	t.assert_eq(envoy.office, "")
	t.assert_eq(envoy.valour, 10)
	t.assert_eq(g.office, "chancellery")
	t.assert_true(OfficeHolders.assign(s, "FN_ALPHA", OfficeHolders.HOLDER_AGENT, envoy.id, "chancellery"), "e poi torna all'emissario")
	t.assert_eq(g.office, "", "il generale la perde")


func test_carica_salvata_persa_con_l_edificio_e_tenuta_unendo_le_flotte(t: TestContext) -> void:
	var s := _world()
	_office(s, "admiralty", 1)
	_office(s, "royal_palace")
	var f := _fleet(s)
	var envoy := _agent(s, "Emissary", AgentState.EMISSARY, 2)
	OfficeHolders.assign(s, "FN_ALPHA", OfficeHolders.HOLDER_ADMIRAL, f.id, "admiralty")
	OfficeHolders.assign(s, "FN_ALPHA", OfficeHolders.HOLDER_AGENT, envoy.id, "royal_palace")
	var back := AgentState.from_dict(envoy.to_dict())
	t.assert_eq(back.office, "royal_palace")
	t.assert_eq(back.office_bonus, 1)
	t.assert_eq(str(Army.from_dict(f.to_dict()).admiral.get("carica", "")), "admiralty")
	var other := _fleet(s)
	other.admiral["stelle"] = 5
	Admirals.merge_into(other, f)
	t.assert_eq(str(f.admiral.get("carica", "")), "admiralty", "l'ammiraglio di corte resta al comando")
	s.province("ID_ALTA").set_level("ROYAL_PALACE", 0)
	OfficeHolders.clean(s)
	t.assert_eq(envoy.office, "", "palazzo perduto: carica vacante")
	t.assert_eq(envoy.valour, 2)


func test_la_corte_mostra_titolari_e_candidati(t: TestContext) -> void:
	var s := _world()
	_office(s, "admiralty", 1)
	var f := _fleet(s)
	var cands := CampaignUiCourt.candidates(s, "FN_ALPHA", "admiralty", "ID_ALTA")
	t.assert_eq((cands["preferiti"] as Array).size(), s.armies.filter(func(a: Army) -> bool: return a.is_fleet and a.faction == "FN_ALPHA").size(), "una voce per flotta")
	t.assert_eq(str(cands["gruppo_preferiti"]), Lang.t("Ammiragli"))
	OfficeHolders.assign(s, "FN_ALPHA", OfficeHolders.HOLDER_ADMIRAL, f.id, "admiralty")
	var row := CampaignUiCourt.seat_row(CampaignUiText.office_rows(s, "FN_ALPHA"), "admiralty")
	t.assert_eq(int((row["titolare_altro"] as Dictionary).get("id", 0)), f.id)
	var council := CampaignUiCourt.council(s, "FN_ALPHA")
	t.assert_true(int(council["assegnate"]) >= 1)
