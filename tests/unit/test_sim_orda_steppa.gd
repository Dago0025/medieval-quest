extends RefCounted
## Orda della steppa (12/12/2026, richiesta di Federico): si arruola come la crociata dai popoli delle steppe, fa nascere
## un'armata di cavalieri e per `durata` anni da' bonus alla cavalleria e malus alle costruzioni (SteppeHorde), sui dati reali.

var _campaign: CampaignData
var _units: UnitProdLoader.UnitTable
var _buildings: BuildingProdLoader.BuildingTable

const STEPPE := "FN_CUMANS"


func _load(t: TestContext) -> bool:
	if _campaign != null:
		return true
	if not GameFiles.is_available() or not FileAccess.file_exists(GameFiles.startpos()):
		t.skip("installazione di MTW non trovata")
		return false
	_campaign = StartposLoader.load_file(GameFiles.startpos())
	_units = UnitProdLoader.load_file(GameFiles.prod_file(_campaign.unit_prod_file))
	SteppeHorde.append_to(_units)
	_buildings = BuildingProdLoader.load_file(GameFiles.prod_file(_campaign.building_prod_file))
	return true


func _game() -> GameState:
	var s := GameSetup.new_game(_campaign, _units, _buildings, Rules.load_file(), 5)
	for f in s.factions:
		f.is_player = false
	return s


func _cavalry_unit(s: GameState) -> UnitType:
	for u in s.units.military():
		if u.is_cavalry() and not u.elite:
			return u
	return null


func test_l_orda_e_dei_popoli_delle_steppe(t: TestContext) -> void:
	if not _load(t):
		return
	var s := _game()
	var unit := s.units.get_unit(SteppeHorde.UNIT_ID)
	t.assert_true(unit != null, "unita' aggiunta dal modello della crociata")
	t.assert_eq(unit.type_name, SteppeHorde.TYPE)
	t.assert_false(unit.is_military(), "non e' una truppa")
	var province := s.provinces_of(STEPPE)[0]
	s.faction(STEPPE).treasury = 50000
	t.assert_true(bool(GameCommands.can_queue_unit(s, STEPPE, province.id, unit.id)["ok"]), "i Cumani la chiamano")
	var french := s.provinces_of("FN_FRENCH")[0]
	s.faction("FN_FRENCH").treasury = 50000
	t.assert_false(bool(GameCommands.can_queue_unit(s, "FN_FRENCH", french.id, unit.id)["ok"]), "i Francesi no")
	t.assert_eq(UnitTexts.plural_name(unit.id), "Orda")


func test_armata_bonus_malus_e_fine(t: TestContext) -> void:
	if not _load(t):
		return
	var s := _game()
	var province := s.provinces_of(STEPPE)[0]
	var f := s.faction(STEPPE)
	f.treasury = 50000
	var cav := _cavalry_unit(s)
	var castle := s.buildings.get_family(s.rules.combat.castle_family).get_level(1)
	var cav_cost := s.rules.traits.unit_cost(STEPPE, cav)
	var build_cost := s.rules.traits.building_cost(STEPPE, castle)
	var build_years := s.rules.traits.building_years(STEPPE, castle)
	var strength := s.rules.traits.strength_factor(STEPPE, cav)
	var armies_before := s.armies_of(STEPPE).size()
	t.assert_true(bool(GameCommands.queue_unit(s, STEPPE, province.id, SteppeHorde.UNIT_ID)["ok"]))
	t.assert_true(SteppeHorde.launch_problem(s, STEPPE) != "", "una sola in coda")
	var errors: Array[String] = []
	SteppeHorde.start(s, province, s.units.get_unit(SteppeHorde.UNIT_ID), errors)
	t.assert_true(errors.is_empty(), str(errors))
	t.assert_true(SteppeHorde.active(s, STEPPE))
	t.assert_eq(f.steppe_horde_until, s.year + int(SteppeHorde.value("durata", 10)))
	t.assert_eq(s.armies_of(STEPPE).size(), armies_before + 1, "nasce un'armata")
	var horde_army: Army = s.armies_of(STEPPE)[-1]
	t.assert_eq(horde_army.stacks.size(), mini(int(SteppeHorde.value("pile", 12)), s.rules.max_stacks))
	for st in horde_army.stacks:
		t.assert_true(s.units.get_unit(st.unit_id).is_cavalry(), "solo cavalleria: %s" % st.unit_id)
	t.assert_true(s.rules.traits.strength_factor(STEPPE, cav) > strength, "cavalleria piu' forte")
	t.assert_true(s.rules.traits.unit_cost(STEPPE, cav) < cav_cost, "cavalleria meno cara")
	t.assert_true(s.rules.traits.building_cost(STEPPE, castle) > build_cost, "edifici piu' cari")
	t.assert_eq(s.rules.traits.building_years(STEPPE, castle), build_years + 1, "edifici piu' lenti")
	t.assert_eq(s.rules.traits.unit_cost("FN_FRENCH", cav), cav.cost, "le altre fazioni non cambiano")
	t.assert_true(SteppeHorde.launch_problem(s, STEPPE, false).contains("attiva"), "una alla volta")
	# salvataggio e caricamento: la modalita' Orda e i suoi tratti restano
	var r := SaveGame.from_dict(SaveGame.to_dict(s), _campaign, _units, _buildings, Rules.load_file())
	t.assert_true(bool(r["ok"]), str(r.get("errore", "")))
	var back: GameState = r["stato"]
	t.assert_eq(back.faction(STEPPE).steppe_horde_until, f.steppe_horde_until)
	t.assert_true(back.rules.traits.strength_factor(STEPPE, cav) > strength, "bonus ripristinato al caricamento")
	# fine: l'anno di scadenza la modalita' finisce e i tratti tornano normali
	s.year = f.steppe_horde_until
	SteppeHorde.process_year(s)
	t.assert_false(SteppeHorde.active(s, STEPPE))
	t.assert_true(is_equal_approx(s.rules.traits.strength_factor(STEPPE, cav), strength), "bonus tolto")
	t.assert_eq(s.rules.traits.building_cost(STEPPE, castle), build_cost, "malus tolto")
	var ended := s.events.filter(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == GameState.EV_STEPPE_HORDE_END)
	t.assert_eq(ended.size(), 1)


func test_l_ia_chiama_l_orda_in_guerra(t: TestContext) -> void:
	if not _load(t):
		return
	var s := _game()
	var f := s.faction(STEPPE)
	f.treasury = 100000
	s.declare_war(STEPPE, "FN_HUNGARIAN")
	var ai_rules := AiRules.load_file(AiRules.DEFAULT_PATH)
	var queued := false
	for i in 12:
		var ctx := AiContext.build(s, ai_rules, "")
		var plan := AiPlan.create(ctx, STEPPE, AiProfiles.effective(ctx, STEPPE))
		AiCrusades.plan_horde(plan)
		for p in s.provinces_of(STEPPE):
			for q in p.unit_queue:
				if q.key == SteppeHorde.UNIT_ID:
					queued = true
		if queued:
			break
	t.assert_true(queued, "in guerra e col tesoro pieno l'IA la chiama")
