extends RefCounted
## Corte della veste moderna (ADR-174, tavole «Consiglio», «Dinastia», «Generali» del 30/11/2026): dati di CampaignUiCourt
## (conteggi del consiglio, seggio scelto, candidati divisi tra sede e altrove, linea di successione, principesse, tabella dei
## comandanti con filtri e ordinamento) e costruzione delle tre schede di CourtView. Mondo di prova: tests/fixtures/dynasty_*
## (ALPHA ha la carica del Castello con sede in ID_ALTA).

const STARTPOS := "res://tests/fixtures/dynasty_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"
const HEROES := "res://tests/fixtures/dynasty_heroes.txt"


func _world() -> GameState:
	return GameSetup.new_game(StartposLoader.load_file(STARTPOS), UnitProdLoader.load_file(UNITS), BuildingProdLoader.load_file(BUILDINGS), Rules.new(), 7, HeroesLoader.load_file(HEROES))


func _office(s: GameState, building: String) -> void:
	var o := CampaignData.OfficeDef.new()
	o.faction = "FN_ALPHA"
	o.building = building
	o.display_name = building
	s.campaign.offices.append(o)


func _person(s: GameState, role: String, forename: String, birth: int, region: String = "ID_ALTA") -> Character:
	var c := s.create_character("FN_ALPHA")
	c.role = role
	c.forename = forename
	c.birth_year = birth
	c.male = role != Character.ROLE_PRINCESS
	c.loyalty = 6
	c.region = region
	return c


func test_conteggi_e_seggio_del_consiglio(t: TestContext) -> void:
	var s := _world()
	_office(s, "admiralty")
	var hall := CampaignUiCourt.council(s, "FN_ALPHA")
	t.assert_eq(int(hall["totale"]), 2)
	t.assert_eq(int(hall["assegnate"]), 1, "la carica del castello ha il titolare iniziale")
	t.assert_eq(int(hall["da_sbloccare"]), 1, "l'ammiragliato e' da costruire")
	t.assert_eq(int(hall["vacanti"]), 0)
	var rows: Array = hall["voci"]
	t.assert_eq(CampaignUiCourt.pick_seat(rows, ""), "castle", "senza scelta: il primo seggio con una sede")
	t.assert_eq(CampaignUiCourt.pick_seat(rows, "admiralty"), "admiralty", "il seggio scelto resta")
	t.assert_eq(CampaignUiCourt.pick_seat(rows, "nessuno"), "castle")
	t.assert_eq(CampaignUiCourt.pick_seat([], "castle"), "")
	t.assert_eq(str(CampaignUiCourt.seat_row(rows, "admiralty")["serve"]), "Ammiragliato")
	GameCommands.revoke_office(s, "FN_ALPHA", DynastyProcessor.office_holder(s, "FN_ALPHA", "castle").id)
	hall = CampaignUiCourt.council(s, "FN_ALPHA")
	t.assert_eq(int(hall["vacanti"]), 1, "revocata: il seggio resta vacante")


func test_candidati_prima_nella_sede(t: TestContext) -> void:
	var s := _world()
	var here := _person(s, Character.ROLE_GENERAL, "Presente", 960, "ID_ALTA")
	var busy := _person(s, Character.ROLE_GENERAL, "Occupato", 960, "ID_BASSA")
	busy.office = "admiralty"
	var cands := CampaignUiCourt.candidates(s, "FN_ALPHA", "castle", "ID_ALTA")
	var near: Array = cands["qui"]
	var far: Array = cands["altrove"]
	var near_ids := near.map(func(e: Dictionary) -> int: return (e["personaggio"] as Character).id)
	var far_ids := far.map(func(e: Dictionary) -> int: return (e["personaggio"] as Character).id)
	t.assert_true(near_ids.has(here.id), "chi e' nella sede sta nel primo gruppo")
	t.assert_true(far_ids.has(busy.id), "chi sta altrove nel secondo")
	var busy_entry: Dictionary = far[far_ids.find(busy.id)]
	t.assert_true(bool(busy_entry["titolato"]))
	t.assert_true(str(busy_entry["nota"]).begins_with("lascerebbe:"), str(busy_entry["nota"]))
	t.assert_true(str(near[near_ids.find(here.id)]["stats"]).begins_with("acume"))


func test_linea_di_successione_e_principesse(t: TestContext) -> void:
	var s := _world()
	for c in s.characters_of("FN_ALPHA"):
		if c.role == Character.ROLE_HEIR or c.role == Character.ROLE_PRINCE or c.role == Character.ROLE_PRINCESS:
			c.alive = false
	var old := _person(s, Character.ROLE_PRINCE, "Vecchio", 970)
	var heir := _person(s, Character.ROLE_HEIR, "Erede", 975)
	var child := _person(s, Character.ROLE_HEIR, "Bambino", s.year - 5)
	var girl := _person(s, Character.ROLE_PRINCESS, "Bimba", s.year - 3)
	var d := CampaignUiCourt.dynasty(s, "FN_ALPHA")
	var line: Array = d["eredi"]
	t.assert_eq(line.size(), 3)
	t.assert_eq((line[0]["personaggio"] as Character).id, heir.id, "prima gli eredi, dal piu' anziano")
	t.assert_eq(int(line[0]["posto"]), 1)
	t.assert_eq((line[1]["personaggio"] as Character).id, child.id)
	t.assert_true(bool(line[1]["minorenne"]))
	t.assert_eq(int(line[1]["mancano"]), s.rules.dynasty.prince_age - 5)
	t.assert_eq((line[2]["personaggio"] as Character).id, old.id, "poi i principi")
	t.assert_eq(int(d["figli"]), 3)
	t.assert_eq(int(d["figlie"]), 1)
	var girls: Array = d["principesse"]
	t.assert_true(bool(girls[0]["minorenne"]))
	t.assert_eq(int(girls[0]["agente"]), 0, "una bambina non e' ancora un'agente")
	t.assert_eq((d["nascita"]["personaggio"] as Character).id, girl.id, "l'ultima nascita e' la piu' giovane")
	t.assert_true((d["nozze"] as Dictionary).is_empty(), "le nuove nozze sono solo del capo immortale")


func test_tabella_dei_generali(t: TestContext) -> void:
	var s := _world()
	var free := _person(s, Character.ROLE_GENERAL, "Libero", 960)
	free.acumen = 9
	var gov := _person(s, Character.ROLE_GENERAL, "Governatore", 960)
	gov.title = "ID_BASSA"
	gov.acumen = 1
	var boy := _person(s, Character.ROLE_PRINCE, "Bambino", s.year - 4)
	var roster := CampaignUiCourt.generals(s, "FN_ALPHA")
	var ids := (roster["righe"] as Array).map(func(r: Dictionary) -> int: return (r["personaggio"] as Character).id)
	t.assert_false(ids.has(boy.id), "i minorenni non comandano")
	t.assert_false(ids.has(s.leader_of("FN_ALPHA").id), "il capo non e' nella tabella")
	t.assert_true(ids.has(free.id) and ids.has(gov.id))
	var counts: Dictionary = roster["conteggi"]
	t.assert_eq(int(counts["tutti"]), ids.size())
	t.assert_true(int(counts["liberi"]) >= 1)
	t.assert_true((roster["liberi"] as Array).has(free))
	var acume: Array = (roster["righe"] as Array).map(func(r: Dictionary) -> int: return int(r["acume"]))
	for i in range(1, acume.size()):
		t.assert_true(acume[i - 1] >= acume[i], "ordinati per acume dal piu' alto")
	var govs := CampaignUiCourt.generals(s, "FN_ALPHA", "governatori")
	for r in govs["righe"]:
		t.assert_true((r["personaggio"] as Character).title != "", "solo i governatori")
	var free_rows := CampaignUiCourt.generals(s, "FN_ALPHA", "liberi")["righe"] as Array
	t.assert_eq(str(free_rows[0]["tipo"]), "libero")
	t.assert_eq(str(CampaignUiCourt.duty(s, gov)["tipo"]), "titolo")
	var by_age := CampaignUiCourt.generals(s, "FN_ALPHA", "tutti", "eta")["righe"] as Array
	for i in range(1, by_age.size()):
		t.assert_true(int(by_age[i - 1]["eta"]) <= int(by_age[i]["eta"]), "eta': dal piu' giovane")


func test_viste_delle_tre_schede(t: TestContext) -> void:
	var s := _world()
	_office(s, "admiralty")
	_person(s, Character.ROLE_PRINCESS, "Bimba", s.year - 3)
	var calls := []
	var act := {"tab": func(k: String) -> void: calls.append(k), "seggio": func(b: String) -> void: calls.append(b)}
	for tab in [CampaignUiCourt.TAB_COUNCIL, CampaignUiCourt.TAB_DYNASTY, CampaignUiCourt.TAB_GENERALS]:
		var view := CourtView.build(s, "FN_ALPHA", {"tab": tab}, act)
		t.assert_eq(view.custom_minimum_size, CourtView.SIZE, "misura della tavola: %s" % tab)
		view.free()
	var council := CourtView.build(s, "FN_ALPHA", {"tab": CampaignUiCourt.TAB_COUNCIL}, act)
	var stage := council.find_child("SalaDelConsiglio", true, false)
	t.assert_true(stage != null, "la sala del consiglio")
	var rubies := council.find_children("Rubino_*", "Button", true, false)
	t.assert_true(rubies.size() >= 2, "cambia e revoca come icone rosso rubino sotto il seggio assegnato")
	for b in rubies:
		t.assert_eq((b as Button).text, "", "solo icona: la scritta nel suggerimento")
		t.assert_true((b as Button).tooltip_text != "")
	council.free()
