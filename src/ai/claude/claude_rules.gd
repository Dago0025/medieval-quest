class_name ClaudeRules
extends RefCounted
## Impostazioni dell'IA con Claude (ADR-202, prototipo). Predefiniti in data/regole/ia_claude.cfg; le impostazioni personali
## in user://claude.cfg (sezione [claude] con le stesse chiavi, sezione [api] con la chiave) prevalgono. La chiave puo' venire
## anche dalla variabile d'ambiente ANTHROPIC_API_KEY. La chiave non si scrive mai nel progetto ne' nei salvataggi.

const DEFAULT_PATH := "res://data/regole/ia_claude.cfg"
const USER_PATH := "user://claude.cfg"
const ENV_KEY := "ANTHROPIC_API_KEY"

var enabled := false
var model := "claude-sonnet-5-5"
var url := "https://api.anthropic.com/v1/messages"
var api_version := "2023-06-01"
var max_factions := 6
var every_years := 1
var duration := 3
var max_tokens := 700
var timeout_s := 60.0
var budget_usd := 20.0
var provinces_max := 25
var factions_max := 14
var targets_max := 12
var log_briefs := true
var parallel := 8      ## richieste insieme (limiti di frequenza dell'API)
var retries := 2       ## nuovi tentativi dopo 429, 529 o 5xx
var api_key := ""
## modello (con «_» al posto di «-») -> [ingresso, uscita, scrittura cache, lettura cache] in dollari per milione di token
var prices := {
	"claude_haiku_5_5": [0.10, 0.50, 0.125, 0.01],
	"claude_sonnet_5_5": [2.0, 10.0, 2.5, 0.10],
	"claude_opus_5_5": [4.0, 20.0, 5.0, 0.20],
}
var errors: Array[String] = []


static func load_files(path: String = DEFAULT_PATH, user_path: String = USER_PATH, use_env: bool = true) -> ClaudeRules:
	var r := ClaudeRules.new()
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err == OK:
		r._read(cfg)
		if cfg.has_section("prezzi"):
			for key in cfg.get_section_keys("prezzi"):
				var row: Variant = cfg.get_value("prezzi", key, [])
				if typeof(row) == TYPE_ARRAY and (row as Array).size() >= 4:
					r.prices[key] = row
	else:
		r.errors.append("Impostazioni di Claude non lette da %s (errore %d): uso i valori predefiniti" % [path, err])
	var user := ConfigFile.new()
	if user_path != "" and FileAccess.file_exists(user_path) and user.load(user_path) == OK:
		r._read(user)
		r.api_key = str(user.get_value("api", "chiave", "")).strip_edges()
	if r.api_key == "" and use_env:
		r.api_key = OS.get_environment(ENV_KEY).strip_edges()
	return r


func _read(cfg: ConfigFile) -> void:
	enabled = bool(cfg.get_value("claude", "attiva", enabled))
	model = str(cfg.get_value("claude", "modello", model))
	url = str(cfg.get_value("claude", "url", url))
	api_version = str(cfg.get_value("claude", "versione_api", api_version))
	max_factions = int(cfg.get_value("claude", "max_fazioni", max_factions))
	every_years = maxi(1, int(cfg.get_value("claude", "ogni_anni", every_years)))
	duration = maxi(1, int(cfg.get_value("claude", "durata_direttive", duration)))
	max_tokens = int(cfg.get_value("claude", "max_tokens", max_tokens))
	timeout_s = float(cfg.get_value("claude", "timeout_s", timeout_s))
	budget_usd = float(cfg.get_value("claude", "tetto_usd", budget_usd))
	provinces_max = int(cfg.get_value("claude", "province_max", provinces_max))
	factions_max = int(cfg.get_value("claude", "fazioni_max", factions_max))
	targets_max = int(cfg.get_value("claude", "bersagli_max", targets_max))
	log_briefs = bool(cfg.get_value("claude", "registro_riassunti", log_briefs))
	parallel = maxi(1, int(cfg.get_value("claude", "richieste_insieme", parallel)))
	retries = maxi(0, int(cfg.get_value("claude", "tentativi", retries)))


## Pronto a chiamare Claude: acceso e con una chiave.
func is_ready() -> bool:
	return enabled and api_key != ""


static func price_key(model_name: String) -> String:
	return model_name.replace("-", "_").replace(".", "_")


## Costo stimato in dollari di una risposta dall'oggetto «usage» dell'API (input_tokens, output_tokens,
## cache_creation_input_tokens, cache_read_input_tokens). 0 se il modello non ha prezzi.
func cost_usd(usage: Dictionary, model_name: String = "") -> float:
	var row: Variant = prices.get(price_key(model_name if model_name != "" else model), [])
	if typeof(row) != TYPE_ARRAY or (row as Array).size() < 4:
		return 0.0
	var p: Array = row
	var total := float(usage.get("input_tokens", 0)) * float(p[0])
	total += float(usage.get("output_tokens", 0)) * float(p[1])
	total += float(usage.get("cache_creation_input_tokens", 0)) * float(p[2])
	total += float(usage.get("cache_read_input_tokens", 0)) * float(p[3])
	return total / 1000000.0
