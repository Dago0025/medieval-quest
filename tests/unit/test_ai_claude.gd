extends RefCounted
## IA con Claude (ADR-202, prototipo): impostazioni, direttive (pulizia, scadenza, salvataggio), effetti sull'IA del gioco
## (rivale, bersaglio delle campagne, posture, tregue, alleanze, priorita'), scelta delle fazioni, riassunto, protocollo
## dell'API e determinismo. Nessuna chiamata di rete: la rete la fa `ClaudeStrategist`, qui si provano i dati.
## Mondo di prova: ai_world.gd (ALPHA espansionista A1-A3, BETA difensiva B1-B2, GAMMA predoni G1, Papato P1, ribelli R1).

const W := preload("res://tests/unit/ai_world.gd")
const USER_CFG := "user://test_claude_utente.cfg"


func _sure_rules() -> AiRules:
	var r := W.quiet_ai_rules()
	for name in ["CATHOLIC_EXPANSIONIST", "CATHOLIC_DEFENSIVE", "BARBARIAN_RAIDER"]:
		var row: Dictionary = r.profiles[name]
		row["aggressione"] = 1.0
	return r


func _direct(s: GameState, faction_id: String, raw: Dictionary, years: int = 3) -> Dictionary:
	var d := AiDirectives.validate(s, faction_id, raw, years, "prova")
	s.faction(faction_id).ai_directives = d
	return d


func _plan(s: GameState, faction_id: String, profile: String, rules: AiRules = null) -> AiPlan:
	var ctx := W.context(s, rules if rules != null else _sure_rules())
	var p := AiPlan.create(ctx, faction_id, profile)
	AiThreat.build(p)
	return p


# --- impostazioni ----------------------------------------------------------------------------------------------------


func test_impostazioni_predefinite_spente(t: TestContext) -> void:
	var r := ClaudeRules.load_files(ClaudeRules.DEFAULT_PATH, "user://non_esiste_claude.cfg", false)
	t.assert_true(r.errors.is_empty(), str(r.errors))
	t.assert_false(r.enabled, "di norma Claude e' spento")
	t.assert_false(r.is_ready())
	t.assert_eq(r.model, "claude-sonnet-5-5")
	t.assert_true(r.prices.has("claude_haiku_5_5"))
	t.assert_eq(r.duration, 3)


func test_impostazioni_utente_prevalgono(t: TestContext) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("claude", "attiva", true)
	cfg.set_value("claude", "modello", "claude-haiku-5-5")
	cfg.set_value("claude", "max_fazioni", 3)
	cfg.set_value("api", "chiave", " sk-ant-prova ")
	cfg.save(USER_CFG)
	var r := ClaudeRules.load_files(ClaudeRules.DEFAULT_PATH, USER_CFG, false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(USER_CFG))
	t.assert_true(r.is_ready())
	t.assert_eq(r.model, "claude-haiku-5-5")
	t.assert_eq(r.max_factions, 3)
	t.assert_eq(r.api_key, "sk-ant-prova", "spazi tolti")


func test_costo_stimato(t: TestContext) -> void:
	var r := ClaudeRules.load_files(ClaudeRules.DEFAULT_PATH, "", false)
	var usage := {"input_tokens": 4000, "output_tokens": 500, "cache_read_input_tokens": 5000}
	t.assert_true(is_equal_approx(r.cost_usd(usage, "claude-sonnet-5-5"), 0.0135), str(r.cost_usd(usage, "claude-sonnet-5-5")))
	t.assert_true(is_equal_approx(r.cost_usd(usage, "claude-haiku-5-5"), 0.0007), str(r.cost_usd(usage, "claude-haiku-5-5")))
	t.assert_eq(r.cost_usd(usage, "modello-sconosciuto"), 0.0)


# --- direttive --------------------------------------------------------------------------------------------------------


func test_pulizia_delle_direttive(t: TestContext) -> void:
	var s := W.world()
	var raw := {"rivale": "fn_beta", "bersaglio": "ID_B1", "priorita": "boh", "anni": 9, "motivo": "x".repeat(900),
		"posture": [{"fazione": "FN_BETA", "postura": "guerra"}, {"fazione": "FN_NESSUNO", "postura": "pace"},
			{"fazione": "FN_ALPHA", "postura": "pace"}, {"fazione": "FN_GAMMA", "postura": "neutrale"},
			{"fazione": "FN_REBEL", "postura": "guerra"}, {"fazione": "FN_PAPIST", "postura": "strana"}]}
	var d := AiDirectives.validate(s, W.A, raw, 3, "claude-sonnet-5-5")
	t.assert_eq(d["rivale"], W.B, "id normalizzato in maiuscolo")
	t.assert_eq(d["bersaglio"], W.B1)
	t.assert_eq(d["posture"], {W.B: AiDirectives.WAR}, "solo fazioni valide, diverse da se' e dai ribelli, postura nota e non neutrale")
	t.assert_eq(d["priorita"], AiDirectives.BALANCE)
	t.assert_eq(int(d["fino_a"]), s.year + 2, "al massimo 3 anni")
	t.assert_eq(str(d["motivo"]).length(), AiDirectives.MOTIVE_MAX)
	t.assert_eq(d["modello"], "claude-sonnet-5-5")


func test_bersaglio_proprio_o_inesistente_scartato(t: TestContext) -> void:
	var s := W.world()
	t.assert_eq(AiDirectives.validate(s, W.A, {"bersaglio": W.A1})["bersaglio"], "")
	t.assert_eq(AiDirectives.validate(s, W.A, {"bersaglio": "ID_NESSUNA"})["bersaglio"], "")
	t.assert_eq(AiDirectives.validate(s, W.A, {"rivale": W.A})["rivale"], "", "mai se stessa")


func test_posture_anche_come_dizionario(t: TestContext) -> void:
	var s := W.world()
	var d := AiDirectives.validate(s, W.A, {"posture": {"FN_BETA": "alleanza"}})
	t.assert_eq(d["posture"], {W.B: AiDirectives.ALLIANCE})


func test_direttive_scadono(t: TestContext) -> void:
	var s := W.world()
	_direct(s, W.A, {"rivale": W.B, "anni": 2})
	var f := s.faction(W.A)
	t.assert_eq(AiDirectives.rival(f, s), W.B)
	s.year += 1
	t.assert_eq(AiDirectives.rival(f, s), W.B, "secondo anno ancora valida")
	s.year += 1
	t.assert_true(AiDirectives.active(f, s).is_empty(), "terzo anno scaduta")
	t.assert_eq(AiDirectives.rival(f, s), "")
	t.assert_eq(AiDirectives.posture(f, s, W.B), AiDirectives.NEUTRAL)


func test_direttive_nel_salvataggio(t: TestContext) -> void:
	var s := W.world()
	var d := _direct(s, W.A, {"rivale": W.B, "bersaglio": W.B1, "posture": [{"fazione": W.G, "postura": "alleanza"}],
		"priorita": "esercito", "anni": 2, "motivo": "I Beta tremeranno."})
	var back := FactionState.from_dict(s.faction(W.A).to_dict())
	t.assert_eq(back.ai_directives, d)
	var empty := FactionState.from_dict(s.faction(W.B).to_dict())
	t.assert_true(empty.ai_directives.is_empty(), "senza direttive niente voce")
	t.assert_false(s.faction(W.B).to_dict().has("direttive_ia"))


# --- effetti sull'IA del gioco ---------------------------------------------------------------------------------------


func test_rivale_dalle_direttive(t: TestContext) -> void:
	var s := W.world()
	t.assert_eq(AiStrategy.rival(_plan(s, W.A, "CATHOLIC_EXPANSIONIST")), "", "senza rancori nessun rivale")
	_direct(s, W.A, {"rivale": W.G})
	t.assert_eq(AiStrategy.rival(_plan(s, W.A, "CATHOLIC_EXPANSIONIST")), W.G, "anche una fazione non confinante")


func test_pace_e_alleanza_vietano_guerre_nuove(t: TestContext) -> void:
	var s := W.world()
	t.assert_eq(AiPolicy.attackable(_plan(s, W.A, "CATHOLIC_EXPANSIONIST"), W.B), AiPolicy.KIND_NEUTRAL, "di norma Beta si attacca")
	_direct(s, W.A, {"posture": [{"fazione": W.B, "postura": "pace"}]})
	t.assert_eq(AiPolicy.attackable(_plan(s, W.A, "CATHOLIC_EXPANSIONIST"), W.B), "", "pace: niente guerra nuova")
	_direct(s, W.A, {"posture": [{"fazione": W.B, "postura": "alleanza"}]})
	t.assert_eq(AiPolicy.attackable(_plan(s, W.A, "CATHOLIC_EXPANSIONIST"), W.B), "", "alleanza: niente guerra nuova")
	s.declare_war(W.A, W.B)
	_direct(s, W.A, {"posture": [{"fazione": W.B, "postura": "pace"}]})
	t.assert_eq(AiPolicy.attackable(_plan(s, W.A, "CATHOLIC_EXPANSIONIST"), W.B), AiPolicy.KIND_WAR, "la guerra in corso continua")


func test_guerra_contro_un_alleato_e_tradimento(t: TestContext) -> void:
	var s := W.world()
	s.form_alliance(W.A, W.B)
	t.assert_eq(AiPolicy.attackable(_plan(s, W.A, "CATHOLIC_DEFENSIVE"), W.B), "", "l'alleato non si attacca")
	_direct(s, W.A, {"posture": [{"fazione": W.B, "postura": "guerra"}]})
	var p := _plan(s, W.A, "CATHOLIC_DEFENSIVE")
	t.assert_eq(AiPolicy.attackable(p, W.B), AiPolicy.KIND_BETRAYAL, "guerra decisa: tradimento anche per un difensivo")
	t.assert_true(p.betray.has(W.B))


func test_bersaglio_scelto_nella_campagna(t: TestContext) -> void:
	for target in [W.B1, W.R1]:
		var s := W.world()
		W.clear_armies(s)
		W.put(s, W.A, W.A3, 600)
		W.put(s, W.A, W.A2, 300)
		W.put(s, W.A, W.A1, 200)
		W.put(s, W.B, W.B1, 40)
		W.put(s, W.B, W.B2, 40)
		W.put(s, GameState.REBEL, W.R1, 30)
		_direct(s, W.A, {"bersaglio": target})
		var p := _plan(s, W.A, "CATHOLIC_EXPANSIONIST")
		var camp := AiCampaign._choose(p)
		t.assert_eq(str(camp.get("bersaglio", "")), target, "la campagna va dove dice Claude (%s)" % target)


func test_difensivo_in_guerra_per_direttiva(t: TestContext) -> void:
	var s := W.world()
	W.clear_armies(s)
	W.put(s, W.B, W.B1, 800)
	W.put(s, W.B, W.B2, 300)
	W.put(s, W.A, W.A3, 30)
	W.put(s, W.A, W.A1, 100)
	t.assert_true(AiCampaign._choose(_plan(s, W.B, "CATHOLIC_DEFENSIVE")).is_empty(), "il difensivo non attacca un neutrale")
	_direct(s, W.B, {"posture": [{"fazione": W.A, "postura": "guerra"}]})
	var camp := AiCampaign._choose(_plan(s, W.B, "CATHOLIC_DEFENSIVE"))
	t.assert_eq(str(camp.get("bersaglio", "")), W.A3, "con la guerra decisa si muove")


func test_tregua_cercata_o_rifiutata(t: TestContext) -> void:
	var s := W.world()
	W.clear_armies(s)
	W.put(s, W.A, W.A1, 100)
	W.put(s, W.B, W.B2, 100)
	s.declare_war(W.A, W.B)
	_direct(s, W.A, {"posture": [{"fazione": W.B, "postura": "pace"}]})
	t.assert_true(AiDiplomacy.truce_wanted(_plan(s, W.A, "CATHOLIC_EXPANSIONIST"), W.B), "pace: si chiede la tregua")
	_direct(s, W.A, {"posture": [{"fazione": W.B, "postura": "guerra"}]})
	t.assert_false(AiDiplomacy.truce_wanted(_plan(s, W.A, "CATHOLIC_DEFENSIVE"), W.B), "guerra: niente tregua finche' va bene")


func test_alleanza_cercata_anche_lontano(t: TestContext) -> void:
	var s := W.world()
	var ids := func(list: Array[Dictionary]) -> Array:
		var out := []
		for c in list:
			out.append(c["id"])
		return out
	t.assert_false(ids.call(AiDiplomacy.alliance_candidates(_plan(s, W.A, "CATHOLIC_DEFENSIVE"))).has(W.G), "Gamma non confina")
	_direct(s, W.A, {"posture": [{"fazione": W.G, "postura": "alleanza"}]})
	var list: Array = ids.call(AiDiplomacy.alliance_candidates(_plan(s, W.A, "CATHOLIC_DEFENSIVE")))
	t.assert_true(list.has(W.G), "con la direttiva si cerca: %s" % str(list))
	t.assert_eq(list[0], W.G, "e viene prima")


func test_priorita_di_spesa(t: TestContext) -> void:
	var s := W.world()
	var base := _plan(s, W.A, "CATHOLIC_EXPANSIONIST")
	_direct(s, W.A, {"priorita": "esercito"})
	var army := _plan(s, W.A, "CATHOLIC_EXPANSIONIST")
	t.assert_true(is_equal_approx(army.num("quota_truppe"), base.num("quota_truppe") * AiDirectives.effect("esercito_truppe")))
	t.assert_true(is_equal_approx(army.num("quota_costruzioni"), base.num("quota_costruzioni") * AiDirectives.effect("esercito_costruzioni")))
	var other := _plan(s, W.B, "CATHOLIC_DEFENSIVE")
	t.assert_true(is_equal_approx(other.num("quota_truppe"), float(W.quiet_ai_rules().profile("CATHOLIC_DEFENSIVE").get("quota_truppe", 0.0))),
		"il profilo condiviso non cambia per le altre fazioni")


func test_stesse_direttive_stessi_ordini(t: TestContext) -> void:
	var prints := []
	for i in 2:
		var s := W.world(11)
		_direct(s, W.A, {"rivale": W.B, "bersaglio": W.B1, "priorita": "esercito", "posture": [{"fazione": W.B, "postura": "guerra"}]})
		_direct(s, W.B, {"posture": [{"fazione": W.A, "postura": "pace"}], "priorita": "economia"})
		AiController.plan_year(s)
		prints.append(W.footprint(s))
	t.assert_eq(prints[0], prints[1])


# --- scelta delle fazioni e riassunto ----------------------------------------------------------------------------------


func test_scelta_delle_fazioni(t: TestContext) -> void:
	var s := W.world()
	s.faction(W.A).is_player = true
	var r := ClaudeRules.load_files(ClaudeRules.DEFAULT_PATH, "", false)
	var ids := ClaudeBrief.choose(s, W.A, r)
	t.assert_eq(ids[0], W.B, "prima la confinante col giocatore")
	t.assert_false(ids.has(W.A), "mai il giocatore")
	t.assert_false(ids.has(GameState.REBEL))
	t.assert_false(ids.has(GameState.PAPAL), "il Papato agisce per regole")
	t.assert_true(ids.has(W.G))
	r.max_factions = 1
	t.assert_eq(ClaudeBrief.choose(s, W.A, r).size(), 1)
	r.max_factions = 0
	t.assert_eq(Array(ClaudeBrief.choose(s, W.A, r)), [W.B, W.G], "0 = tutte")
	r.max_factions = 1
	t.assert_true(ClaudeBrief.needs_refresh(s, W.B, r))
	_direct(s, W.B, {"anni": 3})
	t.assert_false(ClaudeBrief.needs_refresh(s, W.B, r), "appena date")
	s.year += 1
	t.assert_true(ClaudeBrief.needs_refresh(s, W.B, r), "ogni_anni = 1")
	r.every_years = 2
	t.assert_false(ClaudeBrief.needs_refresh(s, W.B, r))


func test_riassunto_della_situazione(t: TestContext) -> void:
	var s := W.world()
	s.faction(W.A).is_player = true
	var r := ClaudeRules.load_files(ClaudeRules.DEFAULT_PATH, "", false)
	var before := W.footprint(s)
	var brief := ClaudeBrief.build(W.context(s), W.B, r)
	t.assert_eq(W.footprint(s), before, "il riassunto non cambia lo stato")
	t.assert_eq(brief["tu"]["id"], W.B)
	t.assert_eq(int(brief["anno"]), s.year)
	t.assert_eq((brief["province"] as Array).size(), 2)
	var targets := []
	for row in brief["bersagli"]:
		targets.append(row["id"])
		t.assert_true(int(row["serve"]) >= 0 and int(row["disponibile"]) >= 0)
	t.assert_true(targets.has(W.A3), "A3 confina con B1: %s" % str(targets))
	t.assert_true(targets.has(W.P1))
	t.assert_false(targets.has(W.B1), "mai una provincia propria")
	var player_row := {}
	for row in brief["fazioni"]:
		if row["id"] == W.A:
			player_row = row
	t.assert_true(bool(player_row.get("giocatore", false)))
	t.assert_true(bool(player_row.get("confina", false)))
	t.assert_false(player_row.has("in_guerra_con"), "in pace con tutti")
	s.declare_war(W.A, W.G)
	for row in ClaudeBrief.build(W.context(s), W.B, r)["fazioni"]:
		if row["id"] == W.A:
			t.assert_eq(row.get("in_guerra_con", []), [W.G], "si vede che il giocatore e' impegnato altrove")
	var text := ClaudeProtocol.user_text(brief)
	t.assert_true(text.contains("\"bersagli\""))
	t.assert_true(text.length() < 12000, "riassunto compatto: %d caratteri" % text.length())


# --- protocollo dell'API ---------------------------------------------------------------------------------------------


func test_corpo_della_richiesta(t: TestContext) -> void:
	var r := ClaudeRules.load_files(ClaudeRules.DEFAULT_PATH, "", false)
	r.api_key = "sk-ant-prova"
	var body := ClaudeProtocol.body(r, {"anno": 1000, "tu": {"id": W.A, "nome": "Alpha"}})
	t.assert_eq(body["model"], r.model)
	t.assert_false(body.has("tool_choice"), "i modelli 5.5 rifiutano tool_choice tool/any")
	t.assert_eq(body["output_config"]["format"]["type"], "json_schema")
	t.assert_eq(body["output_config"]["format"]["schema"]["additionalProperties"], false, "oggetti chiusi")
	t.assert_eq(body["system"][0]["cache_control"], {"type": "ephemeral"}, "istruzioni in cache")
	t.assert_true(str(body["messages"][0]["content"]).contains("Alpha"))
	t.assert_true(JSON.stringify(body).length() > 0)
	var headers := ClaudeProtocol.headers(r)
	t.assert_true(headers.has("x-api-key: sk-ant-prova"))
	t.assert_true(headers.has("anthropic-version: 2023-06-01"))
	# le istruzioni devono superare il minimo della cache (512 token, ~4 caratteri per token)
	t.assert_true(ClaudeProtocol.SYSTEM_PROMPT.length() > 2500)


func test_lettura_della_risposta(t: TestContext) -> void:
	var ok := JSON.stringify({"content": [{"type": "text", "text": JSON.stringify({"rivale": "FN_BETA", "anni": 2})}],
		"stop_reason": "end_turn", "usage": {"input_tokens": 3000, "output_tokens": 200}})
	var a := ClaudeProtocol.parse(0, 200, ok)
	t.assert_true(bool(a["ok"]), str(a["errore"]))
	t.assert_eq(a["input"]["rivale"], "FN_BETA")
	t.assert_eq(int(a["usage"]["output_tokens"]), 200)
	var cut := JSON.stringify({"content": [{"type": "text", "text": "{\"rivale\": "}], "stop_reason": "max_tokens"})
	t.assert_false(bool(ClaudeProtocol.parse(0, 200, cut)["ok"]), "risposta troncata")
	var denied := ClaudeProtocol.parse(0, 401, JSON.stringify({"type": "error", "error": {"type": "authentication_error", "message": "invalid x-api-key"}}))
	t.assert_false(bool(denied["ok"]))
	t.assert_true(str(denied["errore"]).contains("401"))
	t.assert_false(bool(ClaudeProtocol.parse(4, 0, "")["ok"]), "rete assente")
	t.assert_false(bool(ClaudeProtocol.parse(0, 200, "non json")["ok"]))
	t.assert_false(bool(ClaudeProtocol.parse(0, 200, JSON.stringify({"content": [{"type": "text", "text": "non json"}]}))["ok"]), "testo non JSON")


func test_spesa_e_registro(t: TestContext) -> void:
	var spend := "user://test_claude_spesa.cfg"
	var log_path := "user://test_claude_registro.jsonl"
	for path in [spend, log_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	t.assert_eq(ClaudeStrategist.spent_usd(spend), 0.0)
	ClaudeStrategist.add_spending({"input_tokens": 100, "output_tokens": 10}, 0.25, spend)
	ClaudeStrategist.add_spending({"input_tokens": 50}, 0.5, spend)
	t.assert_true(is_equal_approx(ClaudeStrategist.spent_usd(spend), 0.75))
	ClaudeStrategist.append_log({"anno": 1000}, log_path)
	ClaudeStrategist.append_log({"anno": 1001}, log_path)
	var lines := FileAccess.get_file_as_string(log_path).strip_edges().split("\n")
	t.assert_eq(lines.size(), 2)
	t.assert_eq(int((JSON.parse_string(lines[1]) as Dictionary)["anno"]), 1001)
	for path in [spend, log_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_nuovi_tentativi(t: TestContext) -> void:
	t.assert_true(ClaudeStrategist.retryable(0, 429), "limite di frequenza")
	t.assert_true(ClaudeStrategist.retryable(0, 529), "sovraccarico")
	t.assert_true(ClaudeStrategist.retryable(0, 500))
	t.assert_false(ClaudeStrategist.retryable(0, 400), "richiesta sbagliata: inutile riprovare")
	t.assert_false(ClaudeStrategist.retryable(0, 401))
	t.assert_false(ClaudeStrategist.retryable(2, 0), "rete assente: si rinuncia")
	t.assert_eq(ClaudeStrategist.retry_wait(PackedStringArray(["content-type: x", "Retry-After: 7"]), 1), 7.0)
	t.assert_eq(ClaudeStrategist.retry_wait(PackedStringArray(["retry-after: 90"]), 1), 20.0, "al massimo 20 s")
	t.assert_eq(ClaudeStrategist.retry_wait(PackedStringArray(), 2), 4.0)
	var r := ClaudeRules.load_files(ClaudeRules.DEFAULT_PATH, "", false)
	t.assert_eq(r.parallel, 8)
	t.assert_eq(r.retries, 2)
