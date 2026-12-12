class_name ClaudeStrategist
extends Node
## IA con Claude (ADR-202, prototipo): chiede a Claude le direttive strategiche delle fazioni scelte (`ClaudeBrief.choose`),
## una richiesta per fazione, al massimo `richieste_insieme` alla volta, e le scrive nelle fazioni (`AiDirectives`). Poi l'anno
## procede come sempre (`YearRunner`): l'IA del gioco esegue leggendo le direttive dallo stato.
##
## La mappa la avvia all'inizio del turno del giocatore, mentre lui gioca (l'attesa non si vede); al fine anno aspetta solo se
## non ha ancora finito. Se Claude non risponde (niente rete, chiave sbagliata, tempo scaduto, risposta strana) la fazione tiene
## le direttive di prima finche' valgono, poi decide l'IA del gioco: la partita non si blocca mai. Limiti di frequenza e
## sovraccarico (HTTP 429, 529, 5xx) si riprovano fino a `tentativi` volte. Oltre il tetto di spesa (`tetto_usd`, somma in
## user://claude_spesa.cfg) Claude non si chiama piu'. Registro di ogni chiamata in user://claude_registro.jsonl.

signal deliberation_finished(report: Dictionary)

const SPEND_PATH := "user://claude_spesa.cfg"
const LOG_PATH := "user://claude_registro.jsonl"
const DEADLINE_MS := 300000   ## tetto di sicurezza di una deliberazione intera

var rules: ClaudeRules = null
var busy := false
var last_report := {}

var _queue: Array[String] = []
var _active := 0
var _waiting := 0
var _attempts := {}
var _answers := {}
var _briefs := {}
var _payloads := {}


func _ready() -> void:
	if rules == null:
		reload()


func reload() -> void:
	rules = ClaudeRules.load_files()
	for e in rules.errors:
		push_warning(e)


## Spesa stimata finora (dollari), dal file della spesa.
static func spent_usd(path: String = SPEND_PATH) -> float:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return 0.0
	return float(cfg.get_value("spesa", "totale_usd", 0.0))


## Aggiunge al file della spesa una chiamata con il suo «usage» e costo.
static func add_spending(usage: Dictionary, usd: float, path: String = SPEND_PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("spesa", "totale_usd", float(cfg.get_value("spesa", "totale_usd", 0.0)) + usd)
	cfg.set_value("spesa", "chiamate", int(cfg.get_value("spesa", "chiamate", 0)) + 1)
	for key in ["input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"]:
		cfg.set_value("spesa", key, int(cfg.get_value("spesa", key, 0)) + int(usage.get(key, 0)))
	cfg.save(path)


static func append_log(entry: Dictionary, path: String = LOG_PATH) -> void:
	var file: FileAccess = null
	if FileAccess.file_exists(path):
		file = FileAccess.open(path, FileAccess.READ_WRITE)
		if file != null:
			file.seek_end()
	else:
		file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_line(JSON.stringify(entry))
	file.close()


## Secondi da aspettare prima di riprovare: intestazione retry-after se c'e' (tra 1 e 20), altrimenti 2 x tentativo.
static func retry_wait(headers: PackedStringArray, attempt: int) -> float:
	for h in headers:
		var parts := h.split(":", true, 1)
		if parts.size() == 2 and parts[0].strip_edges().to_lower() == "retry-after" and parts[1].strip_edges().is_valid_float():
			return clampf(parts[1].strip_edges().to_float(), 1.0, 20.0)
	return 2.0 * float(attempt)


## Vero per le risposte da riprovare: limite di frequenza (429), sovraccarico (529) ed errori del server (5xx).
static func retryable(result: int, code: int) -> bool:
	return result == 0 and (code == 429 or code >= 500)


## Fazioni da chiedere a Claude quest'anno (vuoto se spento, senza chiave, oltre il tetto o nessuna da aggiornare).
func wanted(state: GameState, player_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	if rules == null or not rules.is_ready() or state == null:
		return out
	if rules.budget_usd > 0.0 and spent_usd() >= rules.budget_usd:
		return out
	for id in ClaudeBrief.choose(state, player_id, rules):
		if ClaudeBrief.needs_refresh(state, id, rules):
			out.append(id)
	return out


## Chiede le direttive e le scrive nello stato. Si puo' chiamare con `await` (fine anno) o lasciare andare (inizio turno: chi
## vuole il risultato aspetta `deliberation_finished`). Rapporto: "anno", "fazioni", "ok", "errori" (testi), "usd" (spesa di
## questa deliberazione), "totale_usd", "ms", "motivi" (id fazione -> motivo).
func deliberate(state: GameState, player_id: String, difficulty: String = "") -> Dictionary:
	var started := Time.get_ticks_msec()
	var report := {"anno": state.year, "fazioni": 0, "ok": 0, "errori": [], "usd": 0.0, "totale_usd": spent_usd(), "ms": 0, "motivi": {}}
	if busy:
		return report
	var ids := wanted(state, player_id)
	report["fazioni"] = ids.size()
	if ids.is_empty():
		return report
	busy = true
	_queue.clear()
	_active = 0
	_waiting = 0
	_attempts.clear()
	_answers.clear()
	_briefs.clear()
	_payloads.clear()
	var ctx := AiContext.build(state, AiRules.default_rules(), difficulty)
	var year := state.year
	for id in ids:
		var brief := ClaudeBrief.build(ctx, id, rules)
		_briefs[id] = brief
		_payloads[id] = JSON.stringify(ClaudeProtocol.body(rules, brief))
		_queue.append(id)
	_pump()
	var deadline := Time.get_ticks_msec() + DEADLINE_MS
	while (not _queue.is_empty() or _active > 0 or _waiting > 0) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_queue.clear()
	for id in ids:
		if not _answers.has(id):
			(report["errori"] as Array).append("%s: tempo scaduto" % id)
			continue
		var answer: Dictionary = _answers[id]
		var usage: Dictionary = answer.get("usage", {})
		var usd := rules.cost_usd(usage)
		if not usage.is_empty():
			add_spending(usage, usd)
			report["usd"] = float(report["usd"]) + usd
		var entry := {"anno": year, "fazione": id, "modello": rules.model, "usage": usage, "usd": snappedf(usd, 0.00001),
			"tentativi": int(_attempts.get(id, 0)) + 1}
		if rules.log_briefs:
			entry["riassunto"] = _briefs.get(id, {})
		var f := state.faction(id)
		if bool(answer.get("ok", false)) and f != null and f.alive and state.year == year:
			f.ai_directives = AiDirectives.validate(state, id, answer["input"], rules.duration, rules.model)
			report["ok"] = int(report["ok"]) + 1
			(report["motivi"] as Dictionary)[id] = str(f.ai_directives.get("motivo", ""))
			entry["risposta"] = answer["input"]
			entry["direttive"] = f.ai_directives
		else:
			var why := str(answer.get("errore", "risposta scartata"))
			if state.year != year:
				why = "anno gia' passato"
			(report["errori"] as Array).append("%s: %s" % [id, why])
			entry["errore"] = why
		append_log(entry)
	report["totale_usd"] = spent_usd()
	report["ms"] = Time.get_ticks_msec() - started
	busy = false
	last_report = report
	print("[Claude] anno %d: %d/%d fazioni, %.4f $ (totale %.2f $), %d ms" % [year, int(report["ok"]), ids.size(),
		float(report["usd"]), float(report["totale_usd"]), int(report["ms"])])
	for e in report["errori"]:
		push_warning("[Claude] " + str(e))
	deliberation_finished.emit(report)
	return report


## Fa partire richieste finche' ce ne sono in coda e c'e' posto (`richieste_insieme`).
func _pump() -> void:
	while _active < maxi(1, rules.parallel) and not _queue.is_empty():
		_send(_queue.pop_front())


func _send(faction_id: String) -> void:
	var http := HTTPRequest.new()
	http.timeout = rules.timeout_s
	http.use_threads = true
	add_child(http)
	http.request_completed.connect(_on_completed.bind(faction_id, http))
	var err := http.request(rules.url, ClaudeProtocol.headers(rules), HTTPClient.METHOD_POST, str(_payloads[faction_id]))
	if err != OK:
		_answers[faction_id] = {"ok": false, "input": {}, "usage": {}, "errore": "richiesta non partita (%d)" % err}
		http.queue_free()
		return
	_active += 1


func _on_completed(result: int, code: int, headers: PackedStringArray, body: PackedByteArray, faction_id: String, http: HTTPRequest) -> void:
	_active -= 1
	http.queue_free()
	var attempt := int(_attempts.get(faction_id, 0))
	if retryable(result, code) and attempt < rules.retries:
		_attempts[faction_id] = attempt + 1
		_waiting += 1
		get_tree().create_timer(retry_wait(headers, attempt + 1)).timeout.connect(_retry.bind(faction_id))
	else:
		_answers[faction_id] = ClaudeProtocol.parse(result, code, body.get_string_from_utf8())
	_pump()


func _retry(faction_id: String) -> void:
	_waiting -= 1
	if busy:
		_queue.push_front(faction_id)
		_pump()
