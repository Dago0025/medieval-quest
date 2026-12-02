class_name SiegeCastleArt
extends RefCounted
## Castello visto dall'alto per l'assalto sulla tavola di guerra (ADR-177): quale disegno usare (stile della fazione che
## difende, piccolo per Forte e Mastio, grande da Castello in su), dove si taglia e dove stanno le tre file del
## difensore (data/regole/castelli_tavola.cfg), e il campo dipinto per il clima della provincia.

const FILE := "res://data/regole/castelli_tavola.cfg"
const IMG_DIR := "res://assets/ui/tavola/castelli/"
const COMMON := "comune"
const LARGE_FROM_TIER := 2           ## dal Castello (grado 3 di 5) il disegno grande
const DEFAULTS := {"taglio": 0.25, "mura": 0.74, "seconda": 0.58, "riserva": 0.42}
## Campo dipinto per clima della provincia (nome del file in assets/ui/tavola/).
const FIELDS := {"TEMPERATE": "campo_t", "LUSH": "campo_rigoglioso", "ARID": "campo_d", "ROCK_DESERT": "campo_roccioso", "SAND_DESERT": "campo_sabbia"}

static var _entries := {}
static var _loaded := false


static func reset() -> void:
	_entries.clear()
	_loaded = false


## Disegno per lo stile e il grado (tier 0-4 di CombatRules.castle_tier): "<stile>_<piccolo|grande>"; lo stile comune e
## gli stili senza disegno usano "comune".
static func key_for(style: String, tier: int) -> String:
	var size := "grande" if tier >= LARGE_FROM_TIER else "piccolo"
	var s := style.strip_edges().to_lower()
	if s == "" or not has_key("%s_%s" % [s, size]):
		s = COMMON
	return "%s_%s" % [s, size]


## Disegno per l'assalto in corso: stile della fazione che difende il castello, grado del castello della regione.
static func key_for_pending(state: GameState, pending: PendingBattle) -> String:
	var tier := state.rules.combat.castle_tier(pending.castle_level)
	return key_for(CastleStyle.style_of(pending.defender_faction), tier)


static func has_key(key: String) -> bool:
	_ensure()
	return _entries.has(key)


## Misure del disegno: {"taglio", "mura", "seconda", "riserva"} in frazioni dell'altezza; DEFAULTS se manca.
static func entry(key: String) -> Dictionary:
	_ensure()
	var e: Dictionary = DEFAULTS.duplicate()
	var d: Dictionary = _entries.get(key, {})
	for k in d:
		e[k] = d[k]
	return e


static func keys() -> Array[String]:
	_ensure()
	var out: Array[String] = []
	for k in _entries:
		out.append(str(k))
	out.sort()
	return out


static func texture(key: String) -> Texture2D:
	var path := IMG_DIR + key + ".webp"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Nome del campo dipinto per il clima ("campo_t" se il clima non ha un campo suo).
static func field_for_climate(climate: String) -> String:
	return str(FIELDS.get(climate.strip_edges().to_upper(), "campo_t"))


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(FILE) != OK:
		return
	for section in cfg.get_sections():
		var e := {}
		for k in DEFAULTS:
			e[k] = clampf(float(cfg.get_value(section, k, DEFAULTS[k])), 0.0, 1.0)
		_entries[section] = e
