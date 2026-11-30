extends RefCounted
## Specifica di progetto «IA competitiva» (30/11/2026): campagne militari, ribelli piu' forti e mobili, rancori, coalizione,
## reclute per forza per denaro, vantaggi economici dichiarati delle difficolta' alte. Mondo di prova di ai_world.gd:
##   ID_A1 (ALPHA, porto) - ID_A2 - ID_A3 - ID_B1 (BETA) - ID_B2; ID_R1 (ribelli) confina con A3.

const W := preload("res://tests/unit/ai_world.gd")


func _rules_on(s: GameState) -> void:
	s.rules.rebels = RebelRules.new()
	s.rules.rebels.enabled = true
	s.rules.rebels.min_men = 400   # piu' pile: il reparto di razzia si stacca lasciando il resto a casa
	s.rules.rebels.max_men = 2000
	s.rules.rebels.men_per_income = 1.0


func _rebels_in(s: GameState, region_id: String) -> int:
	return RebelForces.rebel_men(s, region_id)


# --- campagne ----------------------------------------------------------------------------------------------


func test_la_campagna_raduna_gli_eserciti_e_poi_attacca(t: TestContext) -> void:
	var s := W.world()
	W.clear_armies(s)
	W.put(s, GameState.REBEL, W.R1, 300)
	W.put(s, W.A, W.A1, 300)   # la capitale tiene il suo esercito
	W.put(s, W.A, W.A2, 500)
	W.put(s, W.A, W.A3, 60)
	var r := W.quiet_ai_rules()
	var plan := W.plan_for(s, W.A, "CATHOLIC_ISOLATIONIST", W.context(s, r))
	AiWar.plan(plan)
	var f := s.faction(W.A)
	t.assert_eq(f.ai_campaigns.size(), 1, "una campagna in corso")
	if f.ai_campaigns.is_empty():
		return
	t.assert_eq(str(f.ai_campaigns[0]["bersaglio"]), W.R1, "bersaglio: la provincia ribelle")
	t.assert_eq(str(f.ai_campaigns[0]["raccolta"]), W.A3, "raccolta nella provincia propria confinante")
	var a3 := W.land_army(s, W.A, W.A3)
	t.assert_true(a3.path.is_empty(), "da sola la guarnigione di A3 non attacca: non basta")
	var gathering := 0
	for a in s.armies_of(W.A):
		if not a.path.is_empty() and a.path[a.path.size() - 1] == W.A3:
			gathering += 1
	t.assert_true(gathering >= 1, "gli eserciti liberi marciano verso la raccolta (%d)" % gathering)
	# l'anno dopo le forze sono alla raccolta: si attacca tutti insieme
	W.clear_armies(s)
	W.put(s, GameState.REBEL, W.R1, 300)
	W.put(s, W.A, W.A1, 30)
	W.put(s, W.A, W.A3, 900)
	var plan2 := W.plan_for(s, W.A, "CATHOLIC_ISOLATIONIST", W.context(s, r))
	AiWar.plan(plan2)
	var striker := W.land_army(s, W.A, W.A3)
	t.assert_true(not striker.path.is_empty() and striker.path[0] == W.R1, "con le forze radunate la campagna attacca R1")


func test_la_campagna_si_salva_e_finisce_con_la_conquista(t: TestContext) -> void:
	var f := FactionState.new("FN_X", 100)
	f.ai_campaigns.append({"bersaglio": "ID_R1", "raccolta": "ID_A3", "dal": 1010, "tipo": "ribelle"})
	f.grudges["FN_Y"] = 25.0
	var back := FactionState.from_dict(f.to_dict())
	t.assert_eq(back.ai_campaigns.size(), 1, "campagna salvata")
	t.assert_eq(str(back.ai_campaigns[0]["raccolta"]), "ID_A3", "raccolta salvata")
	t.assert_true(absf(float(back.grudges.get("FN_Y", 0.0)) - 25.0) < 0.001, "rancore salvato")
	var s := W.world()
	s.faction(W.A).ai_campaigns.append({"bersaglio": W.R1, "raccolta": W.A3, "dal": s.year, "tipo": "ribelle"})
	s.province(W.R1).owner = W.A
	var plan := W.plan_for(s, W.A, "CATHOLIC_ISOLATIONIST", W.context(s, W.quiet_ai_rules()))
	AiCampaign.plan(plan)
	for camp in s.faction(W.A).ai_campaigns:
		t.assert_true(str(camp["bersaglio"]) != W.R1, "la campagna su una provincia gia' presa finisce")


# --- reclute -------------------------------------------------------------------------------------------------


func test_le_reclute_pesano_la_forza_per_denaro(t: TestContext) -> void:
	var s := W.world()
	var a2 := s.province(W.A2)
	a2.set_level("CASTLE", 3)
	a2.set_level("BOWYER", 1)
	var r := W.quiet_ai_rules()
	r.campaign["peso_efficienza"] = 1.0
	var plan := W.plan_for(s, W.A, "CATHOLIC_EXPANSIONIST", W.context(s, r))
	var best: UnitType = null
	var best_eff := 0.0
	for u in AiEconomy.recruit_options(plan, a2, false):
		if u.ai_weight(plan.profile, 0.0) <= 0.0:
			continue
		var eff := AiEconomy.unit_efficiency(s, W.A, u)
		if eff > best_eff:
			best_eff = eff
			best = u
	var picked := AiEconomy.pick_unit(plan, a2, 100000.0, 100000.0, false)
	t.assert_true(best != null and picked != null and picked.id == best.id, "con peso_efficienza 1 vince la forza per denaro (%s)" % (best.id if best else "?"))


# --- ribelli -------------------------------------------------------------------------------------------------


func test_la_guarnigione_ribelle_cresce_fino_all_obiettivo(t: TestContext) -> void:
	var s := W.world()
	_rules_on(s)
	W.clear_armies(s)
	var p := s.province(W.R1)
	var target := RebelForces.target_men(s, p)
	t.assert_true(target >= roundi(400.0 * s.rules.rebels.era_factor(s.era)), "obiettivo almeno il minimo dell'epoca: %d" % target)
	var added := RebelForces.grow(s)
	t.assert_true(added > 0 and _rebels_in(s, W.R1) > 0, "prima leva: %d uomini" % added)
	for i in 40:
		RebelForces.grow(s)
	var men := _rebels_in(s, W.R1)
	t.assert_true(men >= target and men <= target + 200, "arriva all'obiettivo senza superarlo di molto: %d su %d" % [men, target])
	s.era = "LATE"
	t.assert_true(RebelForces.target_men(s, p) > target, "con le epoche l'obiettivo sale")
	var off := W.world()
	W.clear_armies(off)
	t.assert_eq(RebelForces.grow(off), 0, "con la regola spenta (predefiniti del codice) nessuna leva")


func test_regni_indipendenti_a_inizio_partita(t: TestContext) -> void:
	var s := W.world()
	_rules_on(s)
	W.clear_armies(s)
	RebelForces.apply_start(s)
	var target := RebelForces.target_men(s, s.province(W.R1))
	t.assert_true(_rebels_in(s, W.R1) >= roundi(float(target) * s.rules.rebels.start_share) - 1, "guarnigione iniziale ad almeno la quota prevista")


func test_i_ribelli_razziano_una_provincia_debole_e_lasciano_un_presidio(t: TestContext) -> void:
	var s := W.world()
	_rules_on(s)
	W.clear_armies(s)
	for i in 40:
		RebelForces.grow(s)
	W.put(s, W.A, W.A3, 5)
	var r := W.quiet_ai_rules()
	r.rebel_ai["prob_razzia"] = 1.0
	r.rebel_ai["anni_tregua_iniziale"] = 0
	var ctx := W.context(s, r)
	AiRebels.plan(ctx)
	var raiders := 0
	for a in s.armies_of(GameState.REBEL):
		if not a.path.is_empty() and a.path[0] == W.A3:
			raiders += 1
	t.assert_eq(raiders, 1, "un reparto ribelle parte verso A3 (rifiuti: %s)" % str(ctx.rejections))
	var home := 0
	for a in s.armies_of(GameState.REBEL):
		if a.region == W.R1 and a.path.is_empty():
			home += a.men_total()
	var keep := roundi(float(RebelForces.target_men(s, s.province(W.R1))) * float(r.rebel_ai["quota_presidio"]))
	t.assert_true(home >= keep, "a casa resta il presidio: %d (minimo %d)" % [home, keep])


# --- rancori e coalizione ----------------------------------------------------------------------------------


func test_il_rancore_abbassa_l_accettazione_e_cala_col_tempo(t: TestContext) -> void:
	var s := W.world()
	s.rules.diplomacy.rivalry["rancore"] = true
	var before := DiplomacyProcessor.acceptance(s, DiplomacyProcessor.KIND_TRUCE, W.A, W.B, 0)
	s.note_owner_change(W.B1, W.B, W.A)
	t.assert_true(Rivalry.grudge(s, W.B, W.A) > 0.0, "BETA ha rancore verso ALPHA")
	var after := DiplomacyProcessor.acceptance(s, DiplomacyProcessor.KIND_TRUCE, W.A, W.B, 0)
	t.assert_true(after < before, "tregua meno accettata (%.2f -> %.2f)" % [before, after])
	var g := Rivalry.grudge(s, W.B, W.A)
	Rivalry.decay(s)
	t.assert_true(Rivalry.grudge(s, W.B, W.A) < g, "il rancore cala ogni anno")
	s.note_owner_change(W.R1, GameState.REBEL, W.A)
	t.assert_eq(Rivalry.grudge(s, GameState.REBEL, W.A), 0.0, "i ribelli non portano rancore")


func test_coalizione_contro_chi_si_avvicina_al_dominio(t: TestContext) -> void:
	var s := W.world()
	s.rules.diplomacy.rivalry["coalizione"] = true
	t.assert_eq(Rivalry.coalition_leader(s), "", "all'inizio nessuno domina")
	s.rules.victory.domination_threshold = 0.4   # nel mondo di prova ALPHA ha 3 province su 8
	s.year += 1   # la scelta si memorizza per anno
	t.assert_eq(Rivalry.coalition_leader(s), W.A, "ALPHA oltre il 70% dell'obiettivo: capo da fermare")
	s.form_alliance(W.A, W.B)   # anche un alleato entra nella coalizione
	var plan := W.plan_for(s, W.B, "CATHOLIC_DEFENSIVE", W.context(s, W.quiet_ai_rules()))
	t.assert_eq(AiPolicy.attackable(plan, W.A), AiPolicy.KIND_COALITION, "BETA puo' attaccare il capo della coalizione")
	var truce_p := DiplomacyProcessor.acceptance_terms(s, DiplomacyProcessor.KIND_TRUCE, W.A, W.B, 0)
	t.assert_true(float(truce_p["rivalita"]) < 0.0, "le proposte del capo sono accolte peggio")


# --- difficolta' ---------------------------------------------------------------------------------------------


func test_vantaggio_economico_dichiarato_delle_difficolta_alte(t: TestContext) -> void:
	var rules := Rules.load_file()
	t.assert_true(rules.difficulty_income_bonus("molto_difficile") > rules.difficulty_income_bonus("difficile"), "molto difficile > difficile")
	t.assert_eq(rules.difficulty_income_bonus("normale"), 0.0, "a normale nessun vantaggio")
	var plain := W.world()
	var hard := W.world()
	hard.difficulty = "difficile"
	hard.rules.difficulty_income["difficile"] = 0.2
	hard.faction(W.B).is_player = true
	plain.faction(W.B).is_player = true
	var t0a := plain.faction(W.A).treasury
	var t0b := hard.faction(W.A).treasury
	TurnProcessor.end_year(plain)
	TurnProcessor.end_year(hard)
	var gross := int(plain.faction(W.A).last_income["agricoltura"]) + int(plain.faction(W.A).last_income["miniere"]) + int(plain.faction(W.A).last_income["commercio"])
	t.assert_eq(int(hard.faction(W.A).last_income.get("bonus_difficolta", 0)), roundi(float(gross) * 0.2), "IA: +20% del reddito lordo")
	t.assert_eq(int(hard.faction(W.B).last_income.get("bonus_difficolta", 0)), 0, "il giocatore non ha vantaggi")
	t.assert_true(hard.faction(W.A).treasury - t0b > plain.faction(W.A).treasury - t0a, "il tesoro dell'IA cresce di piu'")
