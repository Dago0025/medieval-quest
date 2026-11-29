extends RefCounted
## Finestra Economia della veste moderna e «Novità del turno» (ADR-168): storico del netto per il grafico, voci del
## mantenimento, porti sommati per porto, schede costruite senza errori e carte delle novita' nel gruppo in alto a sinistra.
## Mondo di prova: sim_startpos.txt (come test_ui_commercio).

const STARTPOS := "res://tests/fixtures/sim_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"


func _world() -> GameState:
	var campaign := StartposLoader.load_file(STARTPOS)
	var units := UnitProdLoader.load_file(UNITS)
	var buildings := BuildingProdLoader.load_file(BUILDINGS)
	var s := GameSetup.new_game(campaign, units, buildings, Rules.new(), 1)
	var chain := s.create_army("FN_ALPHA", "ID_MARE_SUD", true)
	chain.stacks.append(UnitStack.new("Galley", 1, 0))
	return s


func test_lo_storico_tiene_gli_ultimi_dieci_anni_e_si_salva(t: TestContext) -> void:
	var f := FactionState.new("FN_ALPHA", 100, true)
	for i in 14:
		f.record_income(1000 + i, i * 10)
	t.assert_eq(f.income_history.size(), FactionState.HISTORY_YEARS, "al massimo dieci anni")
	t.assert_eq(int(f.income_history[0]["anno"]), 1004, "i piu' vecchi escono")
	var back := FactionState.from_dict(f.to_dict())
	t.assert_eq(back.income_history.size(), 10, "lo storico si salva")
	t.assert_eq(int(back.income_history[9]["netto"]), 130)
	t.assert_true(FactionState.from_dict({"id": "FN_X", "tesoro": 5}).income_history.is_empty(), "salvataggi precedenti: vuoto")


func test_il_fine_anno_registra_il_netto(t: TestContext) -> void:
	var s := _world()
	var year := s.year
	TurnProcessor.end_year(s)
	var hist := s.faction("FN_ALPHA").income_history
	t.assert_eq(hist.size(), 1, "un fine anno, una voce")
	t.assert_eq(int(hist[0]["netto"]), int(s.faction("FN_ALPHA").last_income["netto"]), "il netto dell'anno")
	t.assert_true(int(hist[0]["anno"]) >= year, "con l'anno")


func test_le_voci_del_mantenimento_sommano_al_totale(t: TestContext) -> void:
	var s := _world()
	var parts := CampaignUiEconomy.upkeep_parts(s, "FN_ALPHA")
	var total := 0
	for pair in parts:
		total += int(pair[1])
	t.assert_eq(total, Economy.faction_upkeep(s, "FN_ALPHA"), "la somma e' il mantenimento")
	var names := parts.map(func(p: Array) -> String: return str(p[0]))
	t.assert_true(names.has(Lang.t("Flotte")), "la galea della prova e' una flotta")


func test_i_porti_si_sommano_per_porto(t: TestContext) -> void:
	var s := _world()
	var r := CampaignUiEconomy.report(s, "FN_ALPHA")
	var ports := CampaignUiEconomy.ports_summary(r)
	t.assert_eq(ports.size(), 1, "MEZZA, raggiunta da ALTA")
	t.assert_eq(str(ports[0]["provincia"]), "ID_MEZZA")
	t.assert_eq(int(ports[0]["denari"]), 15)
	t.assert_eq(int(ports[0]["province"]), 1)
	var fake := {"righe": [{"porti": [{"provincia": "P", "nome": "P", "fazione": "F", "fazione_nome": "F", "denari": 3}]},
		{"porti": [{"provincia": "P", "nome": "P", "fazione": "F", "fazione_nome": "F", "denari": 4}, {"provincia": "Q", "nome": "Q", "fazione": "F", "fazione_nome": "F", "denari": 9}]}]}
	var sum := CampaignUiEconomy.ports_summary(fake)
	t.assert_eq(str(sum[0]["provincia"]), "Q", "dal piu' redditizio")
	t.assert_eq(int(sum[1]["denari"]), 7, "stesso porto da due province: si somma")
	t.assert_eq(int(sum[1]["province"]), 2)


func test_le_schede_si_costruiscono(t: TestContext) -> void:
	var s := _world()
	var f := s.faction("FN_ALPHA")
	for i in 4:
		f.record_income(s.year - 4 + i, 100 * (i + 1))
	var r := CampaignUiEconomy.report(s, "FN_ALPHA")
	var noop := func(_a: Variant = null, _b: Variant = null) -> void: pass
	var pages: Array[Control] = [EconomyView.summary(s, r, noop, noop), EconomyView.trade_tab(r, noop),
		EconomyView.tax_tab(s, r, noop, noop), EconomyView.province_tab(s, r, "ID_ALTA", noop, noop)]
	for p in pages:
		t.assert_true(p != null and p.get_child_count() > 0, "scheda non vuota")
	var labels := _texts(pages[0])
	t.assert_true(labels.has(Lang.t("Entrate").to_upper()) and labels.has(Lang.t("Uscite").to_upper()) and labels.has(Lang.t("Tesoro").to_upper()), "i quattro riquadri")
	t.assert_true(labels.has(Lang.t("Commercio marittimo")), "il riquadro del commercio marittimo")
	for p in pages:
		p.free()


func test_confronto_e_passo_della_griglia(t: TestContext) -> void:
	t.assert_eq(EconomyView.compare_note(109, 100, 1028), Lang.t("%s%% rispetto al %d") % ["+9", 1028])
	t.assert_eq(EconomyView.compare_note(100, 100, 1028), Lang.t("come nel %d") % 1028)
	t.assert_eq(EconomyView.nice_step(3300.0), 5000.0)
	t.assert_eq(EconomyView.nice_step(1500.0), 2000.0)
	t.assert_eq(EconomyView.short_number(20000), "20k")
	t.assert_eq(EconomyView.signed_thousands(-18420), "-" + CampaignUiText.thousands(18420))


func test_le_novita_compaiono_sotto_il_gruppo(t: TestContext) -> void:
	var before := OriginalHud.moderna
	OriginalHud.moderna = true
	var hud := OriginalHud.new()
	hud._ready()
	hud.layout(Vector2(1600, 900))
	t.assert_false(hud._news.visible, "senza novita' niente riquadro")
	var items := []
	for i in 7:
		items.append({"immagine": null, "categoria": "Notizia", "colore": Color.WHITE, "titolo": "Titolo %d" % i, "sottotitolo": "riga"})
	hud.set_news(items)
	t.assert_true(hud._news.visible, "le novita' compaiono")
	var cards := 0
	for c in hud._news.get_children():
		if str(c.name).begins_with("Novita"):
			cards += 1
	t.assert_eq(cards, OriginalHud.MOD_NEWS_MAX, "al massimo cinque carte, le altre in una riga")
	hud.layout(Vector2(1600, 900))
	var r := hud.news_rect()
	t.assert_true(r.position.y > hud._cluster.position.y + 20.0, "sotto il gruppo in alto a sinistra")
	t.assert_true(hud.blocked_rects().size() >= 2, "la scheda della regione resta fuori dalle novita'")
	var got := [-1]
	hud.news_dismissed.connect(func(i: int) -> void: got[0] = i)
	hud.news_dismissed.emit(2)
	t.assert_eq(got[0], 2)
	hud.set_news([])
	t.assert_false(hud._news.visible, "lette tutte: spariscono")
	hud.free()
	OriginalHud.moderna = before


func _texts(root: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for n in root.find_children("*", "Label", true, false):
		out.append((n as Label).text)
	return out
