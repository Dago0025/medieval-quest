extends RefCounted
## Espansione oltremare dell'IA (AiOverseas, richiesta di Federico del 10/12/2026).

const AW := preload("res://tests/unit/ai_world.gd")


func test_fazioni_e_anni_dell_oltremare(t: TestContext) -> void:
	var rules := AiRules.new()
	t.assert_eq(AiOverseas.tier(rules, "FN_PORTUGAL", 1000), 0, "prima dell'anno d'inizio niente")
	t.assert_eq(AiOverseas.tier(rules, "FN_PORTUGAL", 1050), 2)
	t.assert_eq(AiOverseas.tier(rules, "fn_english", 1100), 2)
	t.assert_eq(AiOverseas.tier(rules, "FN_GENOANS", 1100), 2)
	t.assert_eq(AiOverseas.tier(rules, "FN_SPANISH", 1100), 2)
	t.assert_eq(AiOverseas.tier(rules, "FN_FRENCH", 1100), 0, "le secondarie partono piu' tardi")
	t.assert_eq(AiOverseas.tier(rules, "FN_FRENCH", 1250), 1)
	t.assert_eq(AiOverseas.tier(rules, "FN_POLISH", 1500), 0)
	rules.overseas["attiva"] = false
	t.assert_eq(AiOverseas.tier(rules, "FN_PORTUGAL", 1500), 0, "spenta")


func test_regole_dal_file(t: TestContext) -> void:
	var r := AiRules.load_file()
	t.assert_eq(r.overseas, AiRules.new().overseas, "i valori predefiniti sono quelli del file")


func test_fazioni_dei_continenti_nuovi(t: TestContext) -> void:
	t.assert_true(AiOverseas.is_new_world("FN_AZTECS"))
	t.assert_true(AiOverseas.is_new_world("FN_JAPANESE"))
	t.assert_false(AiOverseas.is_new_world("FN_ENGLISH"))


func test_sulla_mappa_senza_oceani_non_fa_nulla(t: TestContext) -> void:
	var s: GameState = AW.world()
	t.assert_false(AiOverseas.world_map(s), "mondo di prova senza oceani")
