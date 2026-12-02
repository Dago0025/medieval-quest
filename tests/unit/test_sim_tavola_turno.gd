extends RefCounted
## Tavola di guerra, passo 1 (ADR-177): fine anno a due tempi, battaglie una alla volta, scelta del giocatore, ritirata
## prima dello scontro. Mondo piccolo di tests/fixtures (vedi test_sim_war.gd): ALPHA invade MEZZA (BETA, castello).

const STARTPOS := "res://tests/fixtures/sim_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"


func _world(seed_value: int) -> GameState:
	var rules := Rules.new()
	rules.combat.capture_share = 0.0
	return GameSetup.new_game(StartposLoader.load_file(STARTPOS), UnitProdLoader.load_file(UNITS), BuildingProdLoader.load_file(BUILDINGS), rules, seed_value)


func _invade(s: GameState, army: Army, to_region: String) -> void:
	army.from_region = army.region
	army.region = to_region
	army.arrived_year = s.year


## ALPHA (eserciti 1 e 3) entra in MEZZA, difesa da BETA (esercito 4). ALPHA e BETA non ricevono ordini dall'IA.
func _scenario(seed_value: int) -> GameState:
	var s := _world(seed_value)
	s.faction("FN_ALPHA").is_player = true
	s.faction("FN_BETA").is_player = true
	s.declare_war("FN_ALPHA", "FN_BETA")
	_invade(s, s.army(3), "ID_MEZZA")
	_invade(s, s.army(1), "ID_MEZZA")
	return s


func _count(s: GameState, kind: String) -> int:
	var n := 0
	for e in s.events:
		if str(e["tipo"]) == kind:
			n += 1
	return n


func test_fine_anno_a_due_tempi_uguale_al_fine_anno_intero(t: TestContext) -> void:
	var a := _scenario(31)
	var b := _scenario(31)
	for i in 3:
		TurnProcessor.end_year(a)
		var ctx := TurnProcessor.begin_year(b)
		WarProcessor.field_battles(b)
		TurnProcessor.finish_year(b, ctx)
	t.assert_eq(SaveGame.to_json(a), SaveGame.to_json(b), "stesso stato con il fine anno spezzato")


func test_politica_mai_uguale_al_turno_di_sempre(t: TestContext) -> void:
	var a := _scenario(7)
	var b := _scenario(7)
	for i in 3:
		CampaignTurn.advance(a)
		var r := YearRunner.start(b, "FN_BETA", TableRules.POLICY_NEVER)
		t.assert_true(r.done and r.pending == null, "con «mai» non si ferma")
		t.assert_eq(r.result["anno"], a.year)
	t.assert_eq(SaveGame.to_json(a), SaveGame.to_json(b), "stessa partita del turno di sempre")


func test_si_ferma_sulla_battaglia_del_giocatore_e_auto_da_lo_stesso_esito(t: TestContext) -> void:
	var a := _scenario(11)
	var b := _scenario(11)
	CampaignTurn.advance(a)
	var r := YearRunner.start(b, "FN_BETA", TableRules.POLICY_ALWAYS)
	t.assert_false(r.done, "l'anno resta aperto")
	t.assert_true(r.pending != null, "battaglia in attesa")
	if r.pending == null:
		return
	t.assert_eq(r.pending.region_id(), "ID_MEZZA")
	t.assert_eq(r.pending.attacker_faction, "FN_ALPHA")
	t.assert_eq(r.pending.defender_faction, "FN_BETA")
	t.assert_eq(r.pending.attackers.size(), 2, "tutte le armate di ALPHA nella regione combattono insieme")
	var p := r.pending.win_probability_for(b, "FN_BETA")
	t.assert_true(p > 0.0 and p < 1.0, "probabilita' in automatico per il difensore")
	t.assert_eq(b.year, 1000, "a meta' anno il calendario non avanza")
	r.decide({"modo": PendingBattle.MODE_AUTO})
	t.assert_true(r.done, "nessun'altra battaglia: l'anno si chiude")
	t.assert_eq(r.decided.size(), 1)
	t.assert_eq(SaveGame.to_json(a), SaveGame.to_json(b), "scegliere «automatico» non cambia nulla")


func test_battaglia_che_non_riguarda_il_giocatore_resta_automatica(t: TestContext) -> void:
	var s := _scenario(11)
	var r := YearRunner.start(s, "FN_GAMMA", TableRules.POLICY_ALWAYS)
	t.assert_true(r.done, "GAMMA non combatte: nessuna scelta")
	t.assert_true(_count(s, GameState.EV_BATTLE) >= 1, "la battaglia di MEZZA si e' risolta da sola")


func test_ritirata_prima_dello_scontro(t: TestContext) -> void:
	var s := _scenario(11)
	var men_before := s.army(4).men_total()
	var r := YearRunner.start(s, "FN_BETA", TableRules.POLICY_ALWAYS)
	t.assert_true(r.pending != null)
	if r.pending == null:
		return
	t.assert_true(r.pending.can_withdraw(s, "FN_BETA"), "il difensore nel suo castello puo' ritirarsi")
	t.assert_false(r.pending.can_withdraw(s, "FN_ALPHA"), "chi attacca non si ritira prima dello scontro")
	t.assert_eq(r.pending.withdraw_target(s), "ID_MEZZA", "si chiude nel castello")
	var res := r.decide({"modo": PendingBattle.MODE_WITHDRAW})
	t.assert_true(res.attacker_won, "il campo resta all'attaccante")
	t.assert_eq(res.attacker_losses + res.defender_losses, 0, "nessuna perdita")
	t.assert_true(s.army(4) != null and s.army(4).in_castle, "l'esercito di BETA e' nel castello")
	t.assert_eq(s.army(4).men_total(), men_before, "nessun uomo perso")
	t.assert_eq(_count(s, GameState.EV_WITHDRAWAL), 1, "evento della ritirata senza battaglia")
	t.assert_eq(_count(s, GameState.EV_BATTLE), 0, "nessuna battaglia in campo")
	t.assert_true(r.done)


func test_ritirata_verso_una_provincia_amica(t: TestContext) -> void:
	var s := _scenario(11)
	s.remove_army(s.army(5))
	s.province("ID_SOLA").owner = "FN_BETA"
	s.province("ID_MEZZA").buildings.clear()   # nessun castello: si ripiega nella provincia confinante
	var r := YearRunner.start(s, "FN_BETA", TableRules.POLICY_ALWAYS)
	if r.pending == null:
		t.assert_true(false, "battaglia attesa")
		return
	t.assert_eq(r.pending.withdraw_target(s), "ID_SOLA")
	r.decide({"modo": PendingBattle.MODE_WITHDRAW})
	t.assert_eq(s.army(4).region, "ID_SOLA")
	t.assert_false(s.army(4).in_castle)


func test_politica_solo_scontri_grandi(t: TestContext) -> void:
	var s := _scenario(11)
	var rules := TableRules.new()
	rules.big_men = 1000000
	var r := YearRunner.start(s, "FN_BETA", TableRules.POLICY_BIG, "", null, rules)
	t.assert_true(r.done, "scontro piccolo senza capi: automatico")
	var s2 := _scenario(11)
	var rules2 := TableRules.new()
	rules2.big_men = 10
	var r2 := YearRunner.start(s2, "FN_BETA", TableRules.POLICY_BIG, "", null, rules2)
	t.assert_true(r2.pending != null, "oltre la soglia si chiede")


func test_risolvi_le_restanti_in_automatico(t: TestContext) -> void:
	var s := _scenario(11)
	var r := YearRunner.start(s, "FN_BETA", TableRules.POLICY_ALWAYS)
	r.auto_rest()
	t.assert_true(r.done and r.pending == null)
	t.assert_eq(r.policy, TableRules.POLICY_NEVER)


func test_regole_della_tavola_dal_file(t: TestContext) -> void:
	var r := TableRules.from_file(TableRules.PATH)
	var d := TableRules.new()
	t.assert_eq(r.default_policy, d.default_policy, "predefiniti uguali al file")
	t.assert_eq(r.big_men, d.big_men)
	t.assert_eq(r.naval, d.naval)
	t.assert_eq(TableRules.valid_policy("boh"), r.default_policy)


func test_battaglia_sulla_tavola_deterministica_e_applicata(t: TestContext) -> void:
	var a := _scenario(11)
	var b := _scenario(11)
	var ra := YearRunner.start(a, "FN_BETA", TableRules.POLICY_ALWAYS)
	var rb := YearRunner.start(b, "FN_BETA", TableRules.POLICY_ALWAYS)
	if ra.pending == null or rb.pending == null:
		t.assert_true(false, "battaglie attese")
		return
	var res := ra.decide({"modo": PendingBattle.MODE_TABLE})
	rb.decide({"modo": PendingBattle.MODE_TABLE})
	t.assert_eq(SaveGame.to_json(a), SaveGame.to_json(b), "stessa tavola, stesso esito")
	t.assert_true(res.attacker_losses + res.defender_losses > 0, "la battaglia costa uomini")
	t.assert_eq(res.roll, -1.0, "nessun sorteggio: decide la tavola")
	var battles := 0
	for e in a.events:
		if str(e["tipo"]) == GameState.EV_BATTLE:
			battles += 1
	t.assert_eq(battles, 1, "una battaglia nel registro")


func test_aprire_la_tavola_non_cambia_l_automatico(t: TestContext) -> void:
	var a := _scenario(5)
	var b := _scenario(5)
	var ra := YearRunner.start(a, "FN_BETA", TableRules.POLICY_ALWAYS)
	var rb := YearRunner.start(b, "FN_BETA", TableRules.POLICY_ALWAYS)
	if rb.pending == null:
		t.assert_true(false, "battaglia attesa")
		return
	WarProcessor.prepare_table(b, rb.pending)   # il giocatore guarda la tavola e poi sceglie l'automatico
	ra.decide({"modo": PendingBattle.MODE_AUTO})
	rb.decide({"modo": PendingBattle.MODE_AUTO})
	t.assert_eq(SaveGame.to_json(a), SaveGame.to_json(b))


## Assedio in corso: BETA chiusa nel castello di MEZZA, ALPHA fuori (l'assedio nasce col primo fine anno).
func _siege_scenario(seed_value: int) -> GameState:
	var s := _scenario(seed_value)
	s.army(4).in_castle = true
	TurnProcessor.end_year(s)
	return s


func test_assalto_del_giocatore_si_ferma_e_si_puo_rinunciare(t: TestContext) -> void:
	var s := _siege_scenario(3)
	var siege := s.siege_in("ID_MEZZA")
	t.assert_true(siege != null, "assedio in corso")
	if siege == null:
		return
	for a in s.armies_in("ID_MEZZA"):
		if a.faction == "FN_ALPHA":
			a.assault_ordered = true
	var years := siege.years
	var r := YearRunner.start(s, "FN_ALPHA", TableRules.POLICY_ALWAYS)
	t.assert_true(r.pending != null and r.pending.kind == BattleResult.KIND_ASSAULT, "assalto in attesa della scelta")
	if r.pending == null:
		return
	t.assert_true(r.pending.can_withdraw(s, "FN_ALPHA"), "l'assediante puo' rinunciare")
	r.decide({"modo": PendingBattle.MODE_WITHDRAW})
	t.assert_true(r.done)
	t.assert_eq(_count(s, GameState.EV_ASSAULT), 0, "nessun assalto")
	var now := s.siege_in("ID_MEZZA")
	if now != null:
		t.assert_eq(now.years, years + 1, "rinunciando l'assedio fa il suo anno di fame")
	else:
		t.assert_eq(_count(s, GameState.EV_STARVED), 1, "oppure la guarnigione cede per fame (forte: un anno)")


func test_assalto_interrotto_sulla_tavola_allunga_l_assedio(t: TestContext) -> void:
	var s := _siege_scenario(3)
	for a in s.armies_in("ID_MEZZA"):
		if a.faction == "FN_ALPHA":
			a.assault_ordered = true
	var years := s.siege_in("ID_MEZZA").years
	var r := YearRunner.start(s, "FN_ALPHA", TableRules.POLICY_ALWAYS)
	if r.pending == null:
		t.assert_true(false, "assalto atteso")
		return
	var battle := WarProcessor.prepare_table(s, r.pending)
	t.assert_true(battle.siege, "tavola d'assedio")
	battle.step()
	battle.retreat(0)
	r.decide({"modo": PendingBattle.MODE_TABLE, "battaglia": battle})
	var siege := s.siege_in("ID_MEZZA")
	t.assert_true(siege != null, "l'assedio continua")
	if siege != null:
		t.assert_eq(siege.years, maxi(0, years - 1), "la resa per fame si allontana di un anno")
	var still := false
	for a in s.armies_in("ID_MEZZA"):
		if a.faction == "FN_ALPHA" and not a.in_castle:
			still = true
	t.assert_true(still, "gli assedianti restano sotto le mura")


func test_ritirata_in_campo_con_retroguardia(t: TestContext) -> void:
	var s := _scenario(11)
	var r := YearRunner.start(s, "FN_BETA", TableRules.POLICY_ALWAYS)
	if r.pending == null:
		t.assert_true(false, "battaglia attesa")
		return
	var battle := WarProcessor.prepare_table(s, r.pending)
	battle.step()
	var share := battle.retreat_share(1, false)
	t.assert_true(share >= 0.05 and share <= 0.25, "inseguimento tra 5% e 25%")
	t.assert_eq(battle.retreat_share(1, true), share * 0.5, "la retroguardia dimezza l'inseguimento")
	var rear := battle.side_units(1)[0]
	battle.retreat(1, rear.key())
	t.assert_true(battle.finished and battle.winner_side == 0, "chi si ritira perde")
	t.assert_eq(rear.men, 0, "la retroguardia resta sul campo")
	var res := r.decide({"modo": PendingBattle.MODE_TABLE, "battaglia": battle})
	t.assert_true(res.attacker_won)
	t.assert_true(r.done)
