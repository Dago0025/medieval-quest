extends RefCounted
## Informazioni al passaggio del mouse (CampaignUiHover, richiesta di Federico del 2026-11-13) sul mondo piccolo
## tests/fixtures/sim_*.txt: esercito 1 = ALPHA in ALTA, 2 = flotta ALPHA in ID_MARE_NORD, 4 = BETA in MEZZA, 5 = ribelli in SOLA.

const STARTPOS := "res://tests/fixtures/sim_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"


func _world() -> GameState:
	var campaign := StartposLoader.load_file(STARTPOS)
	var units := UnitProdLoader.load_file(UNITS)
	var buildings := BuildingProdLoader.load_file(BUILDINGS)
	return GameSetup.new_game(campaign, units, buildings, Rules.new(), 1)


func _fleet(s: GameState, faction_id: String, zone: String) -> Army:
	var a := s.create_army(faction_id, zone, true)
	a.stacks.append(UnitStack.new("Galley", 4, 0))
	return a


func test_pedine_vostre_nemiche_alleate_neutrali(t: TestContext) -> void:
	var s := _world()
	t.assert_true(CampaignUiHover.army_text(s, "FN_ALPHA", s.army(1)).contains("Vostro"), "esercito proprio")
	t.assert_true(CampaignUiHover.army_text(s, "FN_ALPHA", s.army(2)).contains("Vostra"), "flotta propria")
	var beta := CampaignUiHover.army_text(s, "FN_ALPHA", s.army(4))
	t.assert_true(beta.begins_with("Esercito") and beta.contains("Neutrali"), beta)
	t.assert_true(CampaignUiHover.army_text(s, "FN_ALPHA", s.army(5)).contains("Ribelli"), "ribelli")
	s.declare_war("FN_ALPHA", "FN_BETA")
	t.assert_true(CampaignUiHover.army_text(s, "FN_ALPHA", s.army(4)).contains("In guerra con voi"))
	s.end_war("FN_ALPHA", "FN_BETA")
	s.form_alliance("FN_ALPHA", "FN_BETA")
	t.assert_true(CampaignUiHover.army_text(s, "FN_ALPHA", s.army(4)).contains("Alleati"))
	var other := _fleet(s, "FN_GAMMA", "ID_MARE_SUD")
	var text := CampaignUiHover.army_text(s, "FN_ALPHA", other)
	t.assert_true(text.begins_with("Flotta") and text.contains("1 unità"), text)


func test_acque_neutrali_vostre_nemiche_e_blocco(t: TestContext) -> void:
	var s := _world()
	var empty := CampaignUiHover.region_text(s, "FN_ALPHA", "ID_MARE_SUD")
	t.assert_true(empty.contains("Acque neutrali"), empty)
	var own := CampaignUiHover.region_text(s, "FN_ALPHA", "ID_MARE_NORD")
	t.assert_true(own.contains("Acque vostre"), own)
	var beta := _fleet(s, "FN_BETA", "ID_MARE_NORD")
	s.rules.combat.neutral_blockade = true
	var mine := s.army(2).stacks.size()
	if mine >= 1:
		var even := CampaignUiHover.region_text(s, "FN_ALPHA", "ID_MARE_NORD")
		if mine == 1:
			t.assert_true(even.contains("Nessun blocco navale") and not even.contains("Blocco navale"), "navi pari: nessun blocco\n" + even)
	while beta.stacks.size() <= mine:
		beta.stacks.append(UnitStack.new(beta.stacks[0].unit_id, 4, 0))   # Beta ha piu' navi: blocco (22/11/2026)
	var blocked := CampaignUiHover.region_text(s, "FN_ALPHA", "ID_MARE_NORD")
	t.assert_true(blocked.contains("Blocco navale") and blocked.contains("Beta"), blocked)
	s.declare_war("FN_ALPHA", "FN_BETA")
	var hostile := CampaignUiHover.region_text(s, "FN_ALPHA", "ID_MARE_NORD")
	t.assert_true(hostile.contains("Acque nemiche") and hostile.contains("Blocco navale"), hostile)
	t.assert_true(CampaignUiHover.region_text(s, "FN_ALPHA", "ID_MARE_SUD", {"ID_ALTA": true}).contains("non osservate"), "nebbia")


func test_province(t: TestContext) -> void:
	var s := _world()
	t.assert_true(CampaignUiHover.region_text(s, "FN_ALPHA", "ID_ALTA").contains("Vostra provincia"))
	var beta := CampaignUiHover.region_text(s, "FN_ALPHA", "ID_MEZZA")
	t.assert_true(beta.contains("Neutrali"), beta)


func test_colori_del_rapporto(t: TestContext) -> void:
	var s := _world()
	t.assert_eq(CampaignUiHover.relation_kind(s, "FN_ALPHA", "FN_ALPHA"), "")
	t.assert_eq(CampaignUiHover.relation_kind(s, "FN_ALPHA", "FN_BETA"), "neutrale")
	t.assert_eq(CampaignUiHover.relation_kind(s, "FN_ALPHA", "FN_REBEL"), "nemico")
	var neutral := CampaignUiHover.army_text(s, "FN_ALPHA", s.army(4), true)
	t.assert_true(neutral.contains("[color=#%s]" % CampaignUiHover.COLOR_NEUTRAL), "neutrali in blu: " + neutral)
	s.declare_war("FN_ALPHA", "FN_BETA")
	t.assert_true(CampaignUiHover.army_text(s, "FN_ALPHA", s.army(4), true).contains("[color=#%s]" % CampaignUiHover.COLOR_ENEMY), "nemici in rosso")
	s.end_war("FN_ALPHA", "FN_BETA")
	s.form_alliance("FN_ALPHA", "FN_BETA")
	t.assert_true(CampaignUiHover.army_text(s, "FN_ALPHA", s.army(4), true).contains("[color=#%s]" % CampaignUiHover.COLOR_ALLY), "alleati in verde")
	t.assert_false(CampaignUiHover.army_text(s, "FN_ALPHA", s.army(4)).contains("[color"), "senza rich nessun codice")
	t.assert_false(CampaignUiHover.army_text(s, "FN_ALPHA", s.army(1), true).contains("[color"), "la propria fazione senza colore")


func test_striscia_della_zona_di_mare(t: TestContext) -> void:
	var s := _world()
	var own := CampaignUiHover.sea_strip(s, "FN_ALPHA", "ID_MARE_NORD")
	var text := "\n".join(own["righe"])
	t.assert_true(str(own["titolo"]).contains("Zona di mare"), str(own["titolo"]))
	t.assert_true(text.contains("Acque vostre") and text.contains("Vostre flotte: 1"), text)
	t.assert_true(text.contains("le rotte dei vostri porti passano di qui"), text)
	t.assert_true(text.contains("Coste: 1 province · porti costruiti: 1"), text)
	t.assert_false(text.contains("C'è una vostra flotta"), "niente doppione delle vostre flotte")
	var south := "\n".join(CampaignUiHover.sea_strip(s, "FN_ALPHA", "ID_MARE_SUD")["righe"])
	t.assert_true(south.contains("Acque neutrali") and south.contains("passerebbero") and south.contains("Coste: 1 province · porti costruiti: 1"), south)
	s.declare_war("FN_ALPHA", "FN_BETA")
	_fleet(s, "FN_BETA", "ID_MARE_NORD")
	var closed := "\n".join(CampaignUiHover.sea_strip(s, "FN_ALPHA", "ID_MARE_NORD")["righe"])
	t.assert_true(closed.contains("Acque nemiche") and closed.contains("rotte chiuse"), closed)
	var fog := CampaignUiHover.sea_strip(s, "FN_ALPHA", "ID_MARE_SUD", {"ID_ALTA": true})
	t.assert_true("\n".join(fog["righe"]).contains("non osservate"), "nebbia")
	t.assert_true(CampaignUiHover.sea_strip(s, "FN_ALPHA", "ID_ALTA")["righe"].is_empty(), "una provincia non e' un mare")


## 13/12/2026: in pace niente blocco navale; il riquadro non parla piu' di navi in meno ma della pace.
func test_in_pace_niente_blocco_navale(t: TestContext) -> void:
	var s := _world()
	s.rules.combat.neutral_blockade = false
	var beta := _fleet(s, "FN_BETA", "ID_MARE_NORD")
	for i in 6:
		beta.stacks.append(UnitStack.new(beta.stacks[0].unit_id, 4, 0))
	var text := CampaignUiHover.region_text(s, "FN_ALPHA", "ID_MARE_NORD")
	t.assert_false(text.contains("Blocco navale:"), text)
	t.assert_true(text.contains("in pace con voi"), text)
	t.assert_false(text.contains("non hanno più navi"), text)
