extends RefCounted
## Composizione degli eserciti dell'IA (ADR-235): quote per ruolo nel reclutamento, macchine solo per le campagne contro i
## castelli, edifici che sbloccano i ruoli mancanti. Mondo: ai_world.gd.

const W := preload("res://tests/unit/ai_world.gd")


func _artillery(s: GameState) -> UnitType:
	var u := UnitType.new("ProvaCatapulta")
	u.type_name = UnitType.ARTILLERY
	u.men = 10
	u.cost = 200
	u.projectile = "CATAPULT"
	u.unit_classes = PackedStringArray(["MISSILE"])
	s.units.add(u)
	return u


## Gli arcieri del mondo di prova non hanno classe ne' proiettile: li si segna come tiratori.
func _bows(s: GameState) -> void:
	var u := s.units.get_unit("Archers")
	u.unit_classes = PackedStringArray(["MISSILE"])
	u.projectile = "SBOW"


func _only_spearmen(s: GameState) -> void:
	_bows(s)
	W.clear_armies(s)
	var a := W.put(s, W.A, W.A1, 100, "Spearmen")
	for i in 7:
		a.stacks.append(UnitStack.new("Spearmen", 100, 0))


func test_conta_le_pile_per_ruolo_con_le_reclute_in_coda(t: TestContext) -> void:
	var s := W.world()
	_bows(s)
	W.clear_armies(s)
	var a := W.put(s, W.A, W.A1, 100, "Spearmen")
	a.stacks.append(UnitStack.new("Knights", 40, 0))
	s.province(W.A2).unit_queue.append(QueueItem.new(QueueItem.KIND_UNIT, "Archers", 0, 1, 150))
	var plan := W.plan_for(s, W.A)
	var c := AiEconomy.role_counts(plan)
	t.assert_eq(int(c[CombatRoles.ROLE_INFANTRY]), 1, "fanti")
	t.assert_eq(int(c[CombatRoles.ROLE_CAVALRY]), 1, "cavalieri")
	t.assert_eq(int(c[CombatRoles.ROLE_MISSILE]), 1, "arcieri in coda")
	AiEconomy.count_role(plan, s.units.get_unit("Knights"))
	t.assert_eq(int(AiEconomy.role_counts(plan)[CombatRoles.ROLE_CAVALRY]), 2, "la recluta nuova si conta")


func test_il_ruolo_mancante_vale_di_piu(t: TestContext) -> void:
	var s := W.world()
	_only_spearmen(s)
	var plan := W.plan_for(s, W.A)
	var foot := AiEconomy.role_factor(plan, s.units.get_unit("Spearmen"))
	var bows := AiEconomy.role_factor(plan, s.units.get_unit("Archers"))
	var horse := AiEconomy.role_factor(plan, s.units.get_unit("Knights"))
	t.assert_true(foot < 1.0, "fanteria oltre quota: %s" % foot)
	t.assert_eq(bows, plan.rules.composition["fattore_max"], "tiro assente: fattore massimo")
	t.assert_eq(horse, plan.rules.composition["fattore_max"], "cavalleria assente: fattore massimo")


func test_con_solo_fanti_sceglie_un_altro_ruolo(t: TestContext) -> void:
	var s := W.world()
	_only_spearmen(s)
	var a2 := s.province(W.A2)
	a2.set_level("CASTLE", 3)
	a2.set_level("BOWYER", 1)
	var plan := W.plan_for(s, W.A, "CATHOLIC_DEFENSIVE")
	var picked := {}
	for i in 20:
		var u := AiEconomy.pick_unit(plan, a2, 100000.0, 100000.0, false)
		picked[u.id] = true
	t.assert_false(picked.has("Spearmen"), "con l'esercito pieno di lance non ne prende altre: %s" % str(picked.keys()))


func test_macchine_solo_contro_i_castelli(t: TestContext) -> void:
	var s := W.world()
	_only_spearmen(s)
	var cat := _artillery(s)
	var plan := W.plan_for(s, W.A)
	t.assert_eq(AiEconomy.role_factor(plan, cat), 0.0, "senza campagne niente macchine")
	t.assert_false(AiEconomy.missing_roles(plan).has(CombatRoles.ROLE_ENGINE), "e nessun bisogno di officine")
	s.province(W.B1).set_level(s.rules.combat.castle_family, 1)
	s.faction(W.A).ai_campaigns.append({"bersaglio": W.B1, "raccolta": W.A1, "anno": s.year})
	var plan2 := W.plan_for(s, W.A)
	t.assert_true(AiEconomy.role_factor(plan2, cat) > 1.0, "contro un castello le macchine servono")
	t.assert_true(AiEconomy.missing_roles(plan2).has(CombatRoles.ROLE_ENGINE), "e si cercano gli edifici")
	var a := s.armies_in(W.A1)[0]
	a.stacks.append(UnitStack.new(cat.id, 10, 0))
	a.stacks.append(UnitStack.new(cat.id, 10, 0))
	var plan3 := W.plan_for(s, W.A)
	t.assert_eq(AiEconomy.role_factor(plan3, cat), 0.0, "tetto: 2 pile per campagna")


func test_composizione_spenta(t: TestContext) -> void:
	var s := W.world()
	_only_spearmen(s)
	var rules := W.quiet_ai_rules()
	rules.composition["attiva"] = false
	var plan := W.plan_for(s, W.A, "", W.context(s, rules))
	t.assert_eq(AiEconomy.role_factor(plan, s.units.get_unit("Spearmen")), 1.0, "spenta: nessun effetto")
	t.assert_true(AiEconomy.missing_roles(plan).is_empty(), "spenta: nessun ruolo mancante")


func test_lettura_dal_file(t: TestContext) -> void:
	var rules := AiRules.load_file()
	t.assert_true(bool(rules.composition["attiva"]), "ia.cfg accende la composizione")
	var sum := 0.0
	for r in CombatRoles.ROLES:
		sum += float(rules.composition[r])
	t.assert_true(absf(sum - 1.0) < 0.001, "le quote fanno 1: %s" % sum)
