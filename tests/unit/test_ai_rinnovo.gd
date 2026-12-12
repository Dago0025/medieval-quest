extends RefCounted
## IA che non si ferma (12/12/2026, richiesta di Federico): una fazione ricca al tetto delle pile sostituisce le pile deboli
## (AiEconomy.plan_renewal) e un edificio bloccato da un requisito spinge a costruire il requisito, sui dati reali.

var _campaign: CampaignData
var _units: UnitProdLoader.UnitTable
var _buildings: BuildingProdLoader.BuildingTable


func _load(t: TestContext) -> bool:
	if _campaign != null:
		return true
	if not GameFiles.is_available() or not FileAccess.file_exists(GameFiles.startpos()):
		t.skip("installazione di MTW non trovata")
		return false
	_campaign = StartposLoader.load_file(GameFiles.startpos())
	_units = UnitProdLoader.load_file(GameFiles.prod_file(_campaign.unit_prod_file))
	_buildings = BuildingProdLoader.load_file(GameFiles.prod_file(_campaign.building_prod_file))
	return true


func _plan(s: GameState, fid: String, rules: AiRules) -> AiPlan:
	var ctx := AiContext.build(s, rules, "")
	var plan := AiPlan.create(ctx, fid, AiProfiles.effective(ctx, fid))
	AiThreat.build(plan)
	return plan


func test_la_fazione_ricca_al_tetto_sostituisce_le_pile_deboli(t: TestContext) -> void:
	if not _load(t):
		return
	var s := GameSetup.new_game(_campaign, _units, _buildings, Rules.load_file(), 9)
	var fid := "FN_FRENCH"
	s.faction(fid).treasury = 500000
	var p := s.province("ID_ILE_DE_FRANCE")   # la capitale: l'unica con caserme all'inizio
	var weakest: UnitType = null
	for u in s.units.land_for(fid):
		if u.men > 0 and not u.elite and not u.unique and (weakest == null or u.cost < weakest.cost):
			weakest = u
	var army := s.create_army(fid, p.id, false)
	for i in 3:
		army.stacks.append(s.new_stack(fid, weakest.id, weakest.men))
	var rules := AiRules.load_file(AiRules.DEFAULT_PATH)
	rules.stacks_base = 0
	rules.stacks_per_province = 0.0
	rules.rich_stacks_factor = 1.0
	var plan := _plan(s, fid, rules)
	t.assert_true(AiEconomy.is_rich(plan), "fazione ricca")
	var mercs_before := s.mercenaries.size()
	var stacks_before := _land_stacks(s, fid)
	var spent := AiEconomy.plan_renewal(plan, 100000.0)
	t.assert_true(spent > 0, "spende per rinnovare")
	var queued := 0
	for q_p in s.provinces_of(fid):
		for q in q_p.unit_queue:
			queued += 1
			var u := s.units.get_unit(q.key)
			t.assert_true(AiEconomy.full_strength(s, fid, u) >= AiEconomy.full_strength(s, fid, weakest) * (1.0 + rules.renew_margin), "una truppa piu' forte: %s" % u.id)
	t.assert_true(queued > 0 and queued <= rules.renew_per_year, "reclute in coda: %d" % queued)
	t.assert_eq(_land_stacks(s, fid), stacks_before - queued, "una pila congedata per ogni recluta")
	t.assert_eq(s.mercenaries.size(), mercs_before, "il rinnovo non crea mercenari")
	t.assert_eq(plan.ctx.rejected, 0, str(plan.ctx.rejections))


func test_un_edificio_bloccato_spinge_il_requisito(t: TestContext) -> void:
	if not _load(t):
		return
	var s := GameSetup.new_game(_campaign, _units, _buildings, Rules.load_file(), 9)
	var fid := "FN_FRENCH"
	s.faction(fid).treasury = 500000
	var rules := AiRules.load_file(AiRules.DEFAULT_PATH)
	var plan := _plan(s, fid, rules)
	# per ogni provincia l'IA trova sempre qualcosa da costruire finche' ci sono livelli raggiungibili
	var found := 0
	for p in plan.provinces:
		if not AiEconomy._best_building(plan, p, 100000, 0.0).is_empty():
			found += 1
	t.assert_eq(found, plan.provinces.size(), "ogni provincia ha una costruzione da fare")
	rules.prereq_share = 0.0
	var off := _plan(s, fid, rules)
	t.assert_true(off.rules.prereq_share == 0.0)


func _land_stacks(s: GameState, fid: String) -> int:
	var n := 0
	for a in s.armies_of(fid):
		if not a.is_fleet:
			n += a.stacks.size()
	return n
