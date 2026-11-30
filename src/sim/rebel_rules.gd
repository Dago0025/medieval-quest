class_name RebelRules
extends RefCounted
## Parametri dei ribelli piu' forti (specifica «IA competitiva» §4, PROVVISORI), letti da data/regole/ribelli.cfg.
## I predefiniti del codice tengono la regola SPENTA (`enabled = false`): i mondi di prova con `Rules.new()` non cambiano;
## il file la accende.

const DEFAULT_PATH := "res://data/regole/ribelli.cfg"

var enabled := false
var men_per_income := 0.7
var min_men := 120
var max_men := 1200
var castle_factor := 0.25
var era_factors := {"EARLY": 0.7, "HIGH": 1.1, "LATE": 1.4}
var levy_share := 0.03
var levy_min := 20
var start_topup := true
var start_share := 0.2
var quantiles := {"EARLY": 0.1, "HIGH": 0.45, "LATE": 0.6}

var errors := PackedStringArray()


static func load_file(path: String = DEFAULT_PATH) -> RebelRules:
	var r := RebelRules.new()
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK:
		r.errors.append("Regole dei ribelli non lette da %s (errore %d): regola spenta" % [path, err])
		return r
	r.enabled = bool(cfg.get_value("guarnigione", "attiva", r.enabled))
	r.men_per_income = float(cfg.get_value("guarnigione", "uomini_per_rendita", r.men_per_income))
	r.min_men = int(cfg.get_value("guarnigione", "uomini_min", r.min_men))
	r.max_men = int(cfg.get_value("guarnigione", "uomini_max", r.max_men))
	r.castle_factor = float(cfg.get_value("guarnigione", "fattore_castello", r.castle_factor))
	for era in ["EARLY", "HIGH", "LATE"]:
		r.era_factors[era] = float(cfg.get_value("guarnigione", "fattore_" + era.to_lower(), r.era_factors[era]))
		r.quantiles[era] = clampf(float(cfg.get_value("truppe", "quantile_" + era.to_lower(), r.quantiles[era])), 0.0, 1.0)
	r.levy_share = float(cfg.get_value("guarnigione", "quota_leva", r.levy_share))
	r.levy_min = int(cfg.get_value("guarnigione", "leva_min", r.levy_min))
	r.start_topup = bool(cfg.get_value("inizio", "rinforzo_iniziale", r.start_topup))
	r.start_share = float(cfg.get_value("inizio", "quota_iniziale", r.start_share))
	if r.min_men < 0 or r.max_men < r.min_men or r.men_per_income < 0.0 or r.levy_share < 0.0 or r.start_share < 0.0:
		r.errors.append("Regole dei ribelli incoerenti in %s: regola spenta" % path)
		r.enabled = false
	return r


func era_factor(era: String) -> float:
	return float(era_factors.get(era, 1.0))


func quantile(era: String) -> float:
	return float(quantiles.get(era, 0.25))
