extends RefCounted
## IA che cura la fedelta' dei generali (AiLoyalty, richiesta di Federico del 14/12/2026): titoli e cariche ai generali a rischio,
## rotazione dei titoli in crisi, tasse non alte durante il malcontento.

const W := preload("res://tests/unit/ai_world.gd")


func _governors(s: GameState) -> Array[Character]:
	var out: Array[Character] = []
	for id in [W.A1, W.A2, W.A3]:
		var g := W.add_general(s, W.A, id, 2, 9)
		DynastyProcessor.assign_title(s, g, id)
		out.append(g)
	return out


func test_titoli_prima_ai_generali_a_rischio(t: TestContext) -> void:
	var s := W.world()
	W.clear_armies(s)
	for c in s.characters:
		if c.faction == W.A:
			c.loyalty = 10
	var loyal := W.add_general(s, W.A, W.A2, 3, 9)
	var risky := W.add_general(s, W.A, W.A3, 5, 2)
	var plan := W.plan_for(s, W.A, "CATHOLIC_EXPANSIONIST")
	plan.rules.titles_per_year = 1
	AiStaff.plan(plan)
	t.assert_true(risky.title != "", "il generale a rischio riceve il titolo per primo")
	t.assert_eq(loyal.title, "", "un solo titolo nell'anno")
	t.assert_eq(plan.ctx.rejected, 0, str(plan.ctx.rejections))


func test_in_crisi_il_titolo_passa_dal_piu_leale_al_generale_a_rischio(t: TestContext) -> void:
	var s := W.world()
	W.clear_armies(s)
	var held := _governors(s)
	var risky := W.add_general(s, W.A, W.A2, 6, 1)
	s.faction(W.A).civil_unrest = s.year
	var plan := W.plan_for(s, W.A, "CATHOLIC_EXPANSIONIST")
	t.assert_true(AiLoyalty.crisis(plan), "malcontento in corso")
	AiLoyalty.rotate(plan, plan.ctx.chars_by_faction.get(W.A, []))
	t.assert_true(risky.title != "", "il generale a rischio governa ora una provincia")
	var left := 0
	for g in held:
		if g.title == "":
			left += 1
	t.assert_eq(left, 1, "un solo governatore leale perde il titolo")
	t.assert_eq(plan.ctx.rejected, 0, str(plan.ctx.rejections))


func test_senza_crisi_nessuna_rotazione(t: TestContext) -> void:
	var s := W.world()
	W.clear_armies(s)
	_governors(s)
	var risky := W.add_general(s, W.A, W.A2, 1, 4)
	var plan := W.plan_for(s, W.A, "CATHOLIC_EXPANSIONIST")
	t.assert_false(AiLoyalty.crisis(plan))
	AiLoyalty.rotate(plan, plan.ctx.chars_by_faction.get(W.A, []))
	t.assert_eq(risky.title, "", "fuori dalla crisi i titoli restano dove sono")


func test_in_crisi_niente_tasse_alte(t: TestContext) -> void:
	var s := W.world()
	var p := s.province(W.A2)
	p.last_loyalty = {"somma": 400, "tassa": 0}
	p.loyalty = 400
	var plan := W.plan_for(s, W.A, "CATHOLIC_EXPANSIONIST")
	plan.faction.treasury = 0
	AiEconomy.plan_taxes(plan)
	var high := p.tax_level
	s.faction(W.A).civil_unrest = s.year
	var plan2 := W.plan_for(s, W.A, "CATHOLIC_EXPANSIONIST")
	plan2.faction.treasury = 0
	AiEconomy.plan_taxes(plan2)
	t.assert_true(high > s.rules.default_tax, "con lealta' alta la tassa sale (%d)" % high)
	t.assert_true(p.tax_level <= s.rules.default_tax, "in crisi non oltre la normale (%d)" % p.tax_level)


func test_regole_dal_file(t: TestContext) -> void:
	t.assert_eq(AiRules.load_file().loyalty, AiRules.new().loyalty, "i valori predefiniti sono quelli del file")
	var r := AiRules.new()
	r.loyalty["attiva"] = false
	var s := W.world()
	var c := W.add_general(s, W.A, W.A2, 5, 0)
	var plan := W.plan_for(s, W.A, "CATHOLIC_EXPANSIONIST")
	plan.rules = r
	t.assert_false(AiLoyalty.at_risk(plan, c), "spenta")
