extends RefCounted
## Vizi e virtu' di istruzione, religione, sviluppo e ozio (ADR-189, richiesta di Federico del 04/12/2026): contatori
## annuali di VnvYearly, livelli assegnati da DynastyProcessor.check_vnv ed effetti sulle province (agricoltura,
## commercio, felicita'). Mondo di prova delle dinastie (tests/fixtures/dynasty_*.txt).

const STARTPOS := "res://tests/fixtures/dynasty_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"
const HEROES := "res://tests/fixtures/dynasty_heroes.txt"


func _world() -> GameState:
	var rules := Rules.new()
	rules.province.calm()
	var s := GameSetup.new_game(StartposLoader.load_file(STARTPOS), UnitProdLoader.load_file(UNITS),
		BuildingProdLoader.load_file(BUILDINGS), rules, 7, HeroesLoader.load_file(HEROES))
	s.rules.dynasty.birth_chance = 0.0
	for c in s.characters:
		c.old_age = 500
	return s


func _governor(s: GameState) -> Character:
	var g := s.governor_of("ID_BASSA")
	g.vnv = {}
	g.counters = {}
	return g


func test_le_catene_nuove_sono_attive_e_con_nomi(t: TestContext) -> void:
	var v := VnvRules.load_file()
	t.assert_eq(v.errors, PackedStringArray())
	for chain in ["educated", "philosopher", "pious", "zealot", "heretic", "charity", "builder", "builderking", "farmer",
			"farmerking", "trader", "traderking", "lawman", "loyal", "moneygrabber", "avarice", "corruption", "gluttony",
			"drunk", "lust", "sloth", "envy", "pride", "paranoida", "art_lover", "merciful", "mecenate", "pellegrino",
			"asceta", "bigotto", "superstizioso", "cospiratore"]:
		t.assert_true(v.has_chain(chain), "catena attiva: %s" % chain)
		t.assert_true(v.counter_of(chain) != "", "contatore di %s" % chain)
		var name := CampaignUiText.vnv_name(null, chain)
		t.assert_true(name != "" and name != chain.capitalize(), "nome italiano di %s" % chain)
		t.assert_true(CampaignUiText.vnv_label(null, chain, 1).find("livello") < 0, "titolo del primo livello di %s" % chain)
	t.assert_true(v.order.size() >= 37, "37 catene almeno")


func test_studio_e_fede_nella_provincia_governata(t: TestContext) -> void:
	var s := _world()
	var g := _governor(s)
	var p := s.province("ID_BASSA")
	p.set_level("UNIVERSITY", 1)
	p.set_level("CHURCH", 2)
	var bumps := VnvYearly.yearly_bumps(s, g)
	t.assert_eq(int(bumps.get("anni_studio", 0)), 1, "un anno di studio")
	t.assert_eq(int(bumps.get("anni_fede", 0)), 1, "chiesa di livello 2: un anno di fede")
	p.set_level("COLLEGE_OF_SURGEONS", 2)
	t.assert_eq(int(VnvYearly.yearly_bumps(s, g).get("anni_studio", 0)), 2, "livello totale 3: due anni")
	g.counters = {"anni_studio": 9}
	g.counters["anni_studio"] += 1
	DynastyProcessor.check_vnv(s, g)
	t.assert_eq(int(g.vnv.get("educated", 0)), 2, "10 anni di studio: Ben istruito")
	t.assert_eq(s.rules.vnv.delta("educated", 2, Character.ATTR_ACUMEN), 1)
	t.assert_eq(s.rules.vnv.delta("educated", 2, Character.ATTR_COMMAND), 1)


func test_campi_e_mercati_alzano_il_reddito_del_governatore(t: TestContext) -> void:
	var s := _world()
	var g := _governor(s)
	var p := s.province("ID_BASSA")
	var before := Economy.province_income(s, p)
	g.vnv = {"farmer": 2, "trader": 1}
	t.assert_eq(VnvYearly.province_value(s, p, "agricoltura"), 20)
	t.assert_eq(VnvYearly.province_value(s, p, "commercio"), 10)
	var after := Economy.province_income(s, p)
	if int(before["agricoltura"]) > 0:
		t.assert_true(int(after["agricoltura"]) > int(before["agricoltura"]), "agricoltura +20%")
	var table := Economy.acumen_table(s)
	t.assert_eq(int(table["vnv"][p.id]["agricoltura"]), 20, "la tabella dell'anno ha gli stessi effetti")
	t.assert_eq(Economy.province_income(s, p, table)["agricoltura"], after["agricoltura"])


func test_le_catene_del_capo_valgono_in_tutto_il_regno(t: TestContext) -> void:
	var s := _world()
	var leader := s.leader_of("FN_ALPHA")
	leader.vnv = {"farmerking": 1, "builderking": 2}
	for p in s.provinces_of("FN_ALPHA"):
		t.assert_eq(VnvYearly.province_value(s, p, "agricoltura"), 10, "farmerking in %s" % p.id)
		t.assert_eq(VnvYearly.province_value(s, p, "felicita"), 10, "builderking in %s" % p.id)
		t.assert_eq(int(ProvinceProcessor.loyalty_terms(s, p)["vizi_virtu"]), 10, "voce della lealta'")


func test_edifici_completati_e_conquiste_dagli_eventi(t: TestContext) -> void:
	var s := _world()
	var g := _governor(s)
	var leader := s.leader_of("FN_ALPHA")
	leader.counters = {}
	s.events.clear()
	s.add_event(GameState.EV_BUILT, {"fazione": "FN_ALPHA", "provincia": "ID_BASSA", "edificio": "CHURCH", "livello": 1})
	s.add_event(GameState.EV_BUILT, {"fazione": "FN_ALPHA", "provincia": "ID_BASSA", "edificio": "PORT", "livello": 1})
	s.add_event(GameState.EV_PROVINCE_CAPTURED, {"fazione": "FN_ALPHA", "precedente": "FN_BETA", "provincia": "ID_X"})
	VnvYearly.process_year(s)
	t.assert_eq(int(g.counters.get("edifici_casa", 0)), 2, "due edifici nella provincia governata")
	t.assert_eq(int(leader.counters.get("edifici_regno", 0)), 2, "due edifici nel regno")
	t.assert_eq(int(leader.counters.get("conquiste", 0)), 1)


func test_i_vizi_dell_ozio_non_toccano_chi_comanda(t: TestContext) -> void:
	var s := _world()
	var g := _governor(s)
	s.rules.vnv.yearly["prob_gola"] = 100
	s.rules.vnv.yearly["prob_vino"] = 100
	if g.army > 0:
		t.assert_false(VnvYearly.yearly_bumps(s, g).has("anni_ozio_gola"), "comanda un esercito: niente gola")
		g.army = 0
	t.assert_true(VnvYearly.yearly_bumps(s, g).has("anni_ozio_gola"), "senza esercito: gola")
	t.assert_true(VnvYearly.yearly_bumps(s, g).has("anni_ozio_vino"))
	s.rules.vnv.yearly["prob_gola"] = 0
	s.rules.vnv.yearly["prob_vino"] = 0
	s.rules.vnv.yearly["per_livello_vizio"] = 0
	t.assert_false(VnvYearly.yearly_bumps(s, g).has("anni_ozio_gola"), "probabilita' 0")


func test_i_sorteggi_non_usano_il_generatore_della_partita(t: TestContext) -> void:
	var s := _world()
	var state_before := s.rng.state
	VnvYearly.process_year(s)
	t.assert_eq(s.rng.state, state_before, "il generatore della partita non si muove")
	var c := Character.new(42)
	t.assert_eq(VnvYearly._roll(c, "anni_ozio_vino", 1100, 50), VnvYearly._roll(c, "anni_ozio_vino", 1100, 50), "stesso esito")
	t.assert_false(VnvYearly._roll(c, "x", 1100, 0))
	t.assert_true(VnvYearly._roll(c, "x", 1100, 100))


func test_le_principesse_e_i_prigionieri_sono_esclusi(t: TestContext) -> void:
	var s := _world()
	for c in s.characters:
		if c.role == Character.ROLE_PRINCESS:
			t.assert_false(VnvYearly._eligible(s, c, s.year + 1), "principessa esclusa")
	var g := _governor(s)
	t.assert_true(VnvYearly._eligible(s, g, s.year + 1))
	g.counters[PrisonerProcessor.CAPTIVE_KEY] = 1
	t.assert_false(VnvYearly._eligible(s, g, s.year + 1), "prigioniero escluso")


func test_effetti_nel_suggerimento(t: TestContext) -> void:
	var s := _world()
	var text := CampaignUiText.vnv_effects(s, "farmer", 2)
	t.assert_true(text.find("20") >= 0 and text.find("agricoltura") >= 0, "farmer 2: +20%% agricoltura (%s)" % text)
	t.assert_true(CampaignUiText.vnv_effects(s, "educated", 1).find("acume") >= 0)
	t.assert_true(CampaignUiText.vnv_effects(s, "farmerking", 1).find("regno") >= 0, "catena del capo: nel regno")
