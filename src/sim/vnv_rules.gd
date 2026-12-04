class_name VnvRules
extends RefCounted
## Vizi e virtu' (VnV), fase 4a (ADR-004), allargati il 04/12/2026 (ADR-189): catene dell'originale (battaglia, tasse,
## istruzione, religione, sviluppo, vizi dell'ozio) piu' sei nuove, lette da data/regole/vizi_virtu.cfg; i contatori annuali
## li aggiorna VnvYearly (src/sim/vnv_yearly.gd) con i parametri della sezione [annuali].
##
## NOMI: gli id e i livelli vengono dai testi del gioco, Loc/Italian/Events.txt, sezione
## "Vice and virtue text" (voci <id><livello>title e <id><livello>desc, in inglese). Gli stessi id
## compaiono nei re famosi e negli eroi (campo `vnv` del file dei nomi). Una "catena" e' l'id senza
## il livello finale: `fearsome3` = catena `fearsome`, livello 3. Il prefisso `secret_` (vizio
## segreto, rivelato dalla spia) si riconosce ma non e' modellato.
##
## Tutte le catene dei file (defender3, educated1...) si conservano sul personaggio; hanno effetto
## solo quelle elencate in `chains`. I valori predefiniti qui sotto sono uguali a quelli del file
## (un test lo verifica). Effetti, contatori e soglie sono PROVVISORI (catalogo "Vizi, virtu' e titoli").

const DEFAULT_PATH := "res://data/regole/vizi_virtu.cfg"

## Attributi su cui una catena puo' avere effetto, con la chiave usata nel file.
const EFFECT_KEYS := {
	"command": "comando",
	"dread": "terrore",
	"piety": "pieta",
	"acumen": "acume",
	"loyalty": "lealta",
	"influence": "influenza",
}

## Effetti sulla provincia governata (o su tutte le province della fazione per le catene `solo_capo`), 04/12/2026:
## agricoltura e commercio in % sul reddito, felicita in punti di lealta' della provincia.
const PROVINCE_KEYS := ["agricoltura", "commercio", "felicita"]

## Id delle catene attive, nell'ordine di valutazione.
## --- valori predefiniti (tools/vnv_predefiniti.py) ---
var order := PackedStringArray(["fearsome", "tyrant", "vaccilator", "killer", "butcher", "educated", "philosopher", "pious", "zealot", "heretic", "charity", "builder", "builderking", "farmer", "farmerking", "trader", "traderking", "lawman", "loyal", "moneygrabber", "avarice", "corruption", "gluttony", "drunk", "lust", "sloth", "envy", "pride", "paranoida", "art_lover", "merciful", "mecenate", "pellegrino", "asceta", "bigotto", "superstizioso", "cospiratore"])
## Catena -> Dictionary {"nome", "contatore", "soglie" (Array di int), "scala", "solo_capo",
## "effetti": attributo o effetto sulla provincia -> Array di int (uno per livello)}.
var chains := {
	"fearsome": {
		"nome": "Leadership", "contatore": "vittorie", "soglie": [3, 7, 12, 20], "scala": 1, "solo_capo": false,
		"effetti": {"command": [1, 2, 3, 3], "loyalty": [1, 2, 3, 3]},
	},
	"tyrant": {
		"nome": "Dread", "contatore": "anni_tassa_alta", "soglie": [5, 10, 15, 20], "scala": 1, "solo_capo": true,
		"effetti": {"dread": [1, 2, 3, 4]},
	},
	"vaccilator": {
		"nome": "Vacillator", "contatore": "ritirate", "soglie": [3, 6, 10], "scala": 1, "solo_capo": false,
		"effetti": {"command": [0, -1, -2], "loyalty": [-1, -2, -3]},
	},
	"killer": {
		"nome": "Killer Instinct", "contatore": "uccisioni", "soglie": [40, 160], "scala": 10, "solo_capo": false,
		"effetti": {"dread": [1, 2]},
	},
	"butcher": {
		"nome": "Butcher", "contatore": "prigionieri", "soglie": [1000], "scala": 1, "solo_capo": false,
		"effetti": {"dread": [2]},
	},
	"educated": {
		"nome": "Education", "contatore": "anni_studio", "soglie": [4, 10, 18], "scala": 1, "solo_capo": false,
		"effetti": {"command": [0, 1, 1], "piety": [0, 0, -1], "acumen": [1, 1, 1]},
	},
	"philosopher": {
		"nome": "Philosopher", "contatore": "anni_pensiero", "soglie": [3, 7, 12], "scala": 1, "solo_capo": false,
		"effetti": {"piety": [0, -1, -1], "acumen": [1, 2, 2], "agricoltura": [-5, -10, -20], "commercio": [-5, -10, -20]},
	},
	"pious": {
		"nome": "Piety", "contatore": "anni_fede", "soglie": [4, 9, 15, 22], "scala": 1, "solo_capo": false,
		"effetti": {"piety": [1, 2, 3, 4]},
	},
	"zealot": {
		"nome": "Zealot", "contatore": "anni_zelo", "soglie": [3, 6, 10, 15], "scala": 1, "solo_capo": false,
		"effetti": {"dread": [0, 0, 0, 1], "piety": [1, 1, 2, 2]},
	},
	"heretic": {
		"nome": "Heresy", "contatore": "anni_dubbio", "soglie": [4], "scala": 1, "solo_capo": false,
		"effetti": {"piety": [-5]},
	},
	"charity": {
		"nome": "Charity", "contatore": "anni_carita", "soglie": [4, 8, 13], "scala": 1, "solo_capo": false,
		"effetti": {"piety": [0, 1, 1], "felicita": [10, 10, 15]},
	},
	"builder": {
		"nome": "Builder", "contatore": "edifici_casa", "soglie": [4, 9, 16], "scala": 1, "solo_capo": false,
		"effetti": {"loyalty": [0, 1, 1], "felicita": [10, 10, 15]},
	},
	"builderking": {
		"nome": "Builder King", "contatore": "edifici_regno", "soglie": [20, 50, 100], "scala": 1, "solo_capo": true,
		"effetti": {"influence": [0, 1, 1], "felicita": [5, 10, 10]},
	},
	"farmer": {
		"nome": "Farmer", "contatore": "anni_campi", "soglie": [4, 9, 15], "scala": 1, "solo_capo": false,
		"effetti": {"agricoltura": [10, 20, 30]},
	},
	"farmerking": {
		"nome": "Farmer King", "contatore": "anni_campi_regno", "soglie": [5, 11, 18], "scala": 1, "solo_capo": true,
		"effetti": {"agricoltura": [10, 20, 30]},
	},
	"trader": {
		"nome": "Trader", "contatore": "anni_mercati", "soglie": [5, 10, 16], "scala": 1, "solo_capo": false,
		"effetti": {"commercio": [10, 20, 30]},
	},
	"traderking": {
		"nome": "Merchant King", "contatore": "anni_mercati_regno", "soglie": [5, 11, 18], "scala": 1, "solo_capo": true,
		"effetti": {"commercio": [10, 20, 30]},
	},
	"lawman": {
		"nome": "Lawman", "contatore": "anni_ordine", "soglie": [5, 10, 16], "scala": 1, "solo_capo": false,
		"effetti": {"dread": [0, 1, 1], "loyalty": [1, 1, 2], "felicita": [5, 5, 10]},
	},
	"loyal": {
		"nome": "Loyalty", "contatore": "anni_servizio", "soglie": [6, 12, 20], "scala": 1, "solo_capo": false,
		"effetti": {"dread": [0, 0, 1], "loyalty": [1, 2, 3]},
	},
	"moneygrabber": {
		"nome": "Greed", "contatore": "anni_tentazione", "soglie": [3, 6, 10], "scala": 1, "solo_capo": false,
		"effetti": {"loyalty": [-1, -1, -2]},
	},
	"avarice": {
		"nome": "Avarice", "contatore": "anni_tesoro", "soglie": [3, 6, 10], "scala": 1, "solo_capo": true,
		"effetti": {"acumen": [1, 1, 2], "felicita": [0, -5, -10]},
	},
	"corruption": {
		"nome": "Corruption", "contatore": "anni_corruzione", "soglie": [3, 6, 10], "scala": 1, "solo_capo": false,
		"effetti": {"agricoltura": [-10, -15, -20], "commercio": [-10, -15, -20]},
	},
	"gluttony": {
		"nome": "Gluttony", "contatore": "anni_ozio_gola", "soglie": [3, 6, 10], "scala": 1, "solo_capo": false,
		"effetti": {"command": [0, -1, -2]},
	},
	"drunk": {
		"nome": "Drunkenness", "contatore": "anni_ozio_vino", "soglie": [2, 5, 9, 14], "scala": 1, "solo_capo": false,
		"effetti": {"command": [-1, -1, -2, -3], "dread": [0, 0, 0, 1], "acumen": [0, -1, -1, -2]},
	},
	"lust": {
		"nome": "Lust", "contatore": "anni_ozio_lussuria", "soglie": [3, 7], "scala": 1, "solo_capo": false,
		"effetti": {"piety": [-2, -4]},
	},
	"sloth": {
		"nome": "Sloth", "contatore": "anni_ozio_pigrizia", "soglie": [4, 9], "scala": 1, "solo_capo": false,
		"effetti": {"command": [-1, -2], "acumen": [-1, -2]},
	},
	"envy": {
		"nome": "Envy", "contatore": "anni_ambizione", "soglie": [4], "scala": 1, "solo_capo": false,
		"effetti": {"dread": [1], "loyalty": [-1]},
	},
	"pride": {
		"nome": "Pride", "contatore": "conquiste", "soglie": [8], "scala": 1, "solo_capo": true,
		"effetti": {"influence": [1], "felicita": [-10]},
	},
	"paranoida": {
		"nome": "Paranoia", "contatore": "anni_paranoia", "soglie": [2, 5, 9, 14], "scala": 1, "solo_capo": true,
		"effetti": {"dread": [0, 0, 0, 2], "acumen": [0, 1, 2, 2]},
	},
	"art_lover": {
		"nome": "Love of the Arts", "contatore": "anni_arte", "soglie": [3, 7, 12], "scala": 1, "solo_capo": false,
		"effetti": {"influence": [0, 1, 1], "agricoltura": [-5, -10, -20], "commercio": [-5, -10, -20], "felicita": [5, 10, 10]},
	},
	"merciful": {
		"nome": "Mercy", "contatore": "prigionieri_liberati", "soglie": [1, 3, 6, 10], "scala": 1, "solo_capo": true,
		"effetti": {"dread": [0, -1, -2, -3], "felicita": [10, 20, 20, 20]},
	},
	"mecenate": {
		"nome": "Patron of Learning", "contatore": "anni_mecenate", "soglie": [4, 10], "scala": 1, "solo_capo": true,
		"effetti": {"acumen": [1, 1], "influence": [1, 2]},
	},
	"pellegrino": {
		"nome": "Pilgrim", "contatore": "anni_pellegrino", "soglie": [1, 3, 6], "scala": 1, "solo_capo": false,
		"effetti": {"piety": [1, 2, 2], "loyalty": [0, 0, 1]},
	},
	"asceta": {
		"nome": "Ascetic", "contatore": "anni_ascesi", "soglie": [3, 7], "scala": 1, "solo_capo": false,
		"effetti": {"command": [-1, -1], "piety": [2, 3]},
	},
	"bigotto": {
		"nome": "Bigot", "contatore": "anni_bigotto", "soglie": [3, 7], "scala": 1, "solo_capo": false,
		"effetti": {"dread": [1, 2], "felicita": [-10, -20]},
	},
	"superstizioso": {
		"nome": "Superstition", "contatore": "anni_superstizione", "soglie": [3, 6], "scala": 1, "solo_capo": false,
		"effetti": {"piety": [1, 1], "acumen": [-1, -2]},
	},
	"cospiratore": {
		"nome": "Conspirator", "contatore": "anni_complotto", "soglie": [3, 6], "scala": 1, "solo_capo": false,
		"effetti": {"acumen": [1, 1], "loyalty": [-2, -3]},
	},
}
## Parametri dei contatori annuali ([annuali], VnvYearly).
var yearly := {
	"edifici_studio": ["UNIVERSITY", "COLLEGE_OF_SURGEONS", "MILITARY_ACADEMY"],
	"edifici_fede": ["CHURCH", "CATHEDRAL", "MONASTERY", "RELIQUARY", "MOSQUE", "GRAND_MOSQUE", "RIBAT", "PAGAN_SHRINE", "PAGAN_MONUMENT", "CHAPTER_HOUSE", "DHARMA_TEMPLE", "DHARMA_MONASTERY", "DHARMA_STUPA", "DHARMA_PAGODA"],
	"edifici_ascesi": ["MONASTERY", "RIBAT", "DHARMA_MONASTERY"],
	"edifici_arte": ["CATHEDRAL", "GRAND_MOSQUE", "ROYAL_PALACE", "ROYAL_COURT", "PAGAN_MONUMENT"],
	"edifici_vino": ["TAVERN", "INN", "NEW_TAVERN"],
	"edifici_lussuria": ["BROTHEL", "NEW_BROTHEL"],
	"eta_filosofo": 35,
	"prob_filosofo": 35,
	"livello_fede": 2,
	"quota_eretici": 20,
	"prob_zelo": 50,
	"prob_dubbio": 2,
	"prob_dubbio_eretici": 15,
	"livello_campi": 2,
	"livello_mercato": 3,
	"quota_regno": 40,
	"lealta_ordine": 120,
	"prob_servizio": 15,
	"prob_tentazione": 30,
	"tesoro_avaro": 60000,
	"prob_avaro": 25,
	"lealta_corrotto": 4,
	"prob_corruzione": 30,
	"prob_gola": 7,
	"prob_vino": 7,
	"prob_lussuria": 4,
	"prob_pigrizia": 12,
	"eta_pigrizia": 40,
	"per_livello_vizio": 5,
	"prob_ambizione": 15,
	"guerre_paranoia": 3,
	"acume_arte": 3,
	"prob_arte": 15,
	"universita_mecenate": 2,
	"luoghi_sacri": ["roma", "athos", "sepolcro", "mecca", "santiago", "lindisfarne", "uppsala", "prete_gianni", "bodh_gaya", "picco_adamo", "borobudur", "uluru"],
	"prob_ascesi": 20,
	"pieta_bigotto": 6,
	"prob_bigotto": 35,
	"prob_superstizione": 30,
	"acume_superstizioso": 2,
	"prob_superstizioso_ignorante": 2,
	"lealta_cospiratore": 3,
	"prob_complotto": 15,
}
## --- fine dei valori predefiniti ---

## Elenchi di [annuali] gia' letti (yearly_list li chiede per ogni personaggio e anno).
var _lists := {}

## Errori di lettura del file (chiave con tipo sbagliato e simili).
var errors := PackedStringArray()


## Regole dal file `path`; le catene mancanti nel file restano quelle predefinite. Se il file non
## c'e' o non si legge: valori predefiniti e un errore in `errors`.
static func load_file(path: String = DEFAULT_PATH) -> VnvRules:
	var r := VnvRules.new()
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK:
		r.errors.append("Vizi e virtu' non letti da %s (errore %d): uso i valori predefiniti" % [path, err])
		return r
	if cfg.has_section("annuali"):
		for key in cfg.get_section_keys("annuali"):
			r.yearly[key] = cfg.get_value("annuali", key)
	var listed: Variant = cfg.get_value("gruppo", "catene") if cfg.has_section_key("gruppo", "catene") else null
	if typeof(listed) != TYPE_ARRAY:
		return r
	var ids := PackedStringArray()
	var items: Array = listed
	for item in items:
		ids.append(str(item).strip_edges().to_lower())
	var loaded := {}
	for chain_id in ids:
		if not cfg.has_section(chain_id):
			r.errors.append("Catena %s elencata ma senza sezione in %s" % [chain_id, path])
			continue
		loaded[chain_id] = r._read_chain(cfg, chain_id)
	if not loaded.is_empty():
		r.order = PackedStringArray(loaded.keys())
		r.chains = loaded
	return r


## Spezza un id del gioco: "secret_tyrant3" -> {"catena": "tyrant", "livello": 3, "segreto": true};
## "pride" -> {"catena": "pride", "livello": 1, "segreto": false}. Id vuoto: catena "".
static func parse_id(vnv_id: String) -> Dictionary:
	var text := vnv_id.strip_edges().to_lower()
	var secret := false
	if text.begins_with("secret_"):
		secret = true
		text = text.substr(7)
	var end := text.length()
	while end > 0 and text.unicode_at(end - 1) >= 48 and text.unicode_at(end - 1) <= 57:
		end -= 1
	var chain := text.substr(0, end)
	var level := 1
	if end < text.length():
		level = text.substr(end).to_int()
	return {"catena": chain, "livello": maxi(level, 1), "segreto": secret}


func has_chain(chain: String) -> bool:
	return chains.has(chain)


## Numero di livelli con effetto di una catena (0 se la catena non e' tra quelle attive).
func level_count(chain: String) -> int:
	if not chains.has(chain):
		return 0
	var ch: Dictionary = chains[chain]
	var thresholds: Array = ch["soglie"]
	return thresholds.size()


## Nome del contatore che fa salire la catena ("" se la catena non e' attiva).
func counter_of(chain: String) -> String:
	if not chains.has(chain):
		return ""
	var ch: Dictionary = chains[chain]
	return str(ch["contatore"])


## Vero se la catena e' riservata al capo.
func leader_only(chain: String) -> bool:
	if not chains.has(chain):
		return false
	var ch: Dictionary = chains[chain]
	return bool(ch["solo_capo"])


## Valore del contatore (nell'unita' del contatore) da raggiungere per il livello (1..n); -1 se non esiste.
func threshold(chain: String, level: int) -> int:
	if not chains.has(chain):
		return -1
	var ch: Dictionary = chains[chain]
	var thresholds: Array = ch["soglie"]
	if level < 1 or level > thresholds.size():
		return -1
	return int(thresholds[level - 1]) * int(ch["scala"])


## Livello massimo raggiunto da un contatore (0 = nessuno).
func level_for_count(chain: String, count: int) -> int:
	var best := 0
	for level in range(1, level_count(chain) + 1):
		if count >= threshold(chain, level):
			best = level
	return best


## Variazione di un attributo dovuta alla catena al livello dato (livello oltre l'ultimo = ultimo).
func delta(chain: String, level: int, attr: String) -> int:
	if level < 1 or not chains.has(chain):
		return 0
	var ch: Dictionary = chains[chain]
	var effects: Dictionary = ch["effetti"]
	if not effects.has(attr):
		return 0
	var values: Array = effects[attr]
	if values.is_empty():
		return 0
	return int(values[mini(level, values.size()) - 1])


## Nome leggibile della catena (per i testi degli eventi).
func chain_name(chain: String) -> String:
	if not chains.has(chain):
		return chain
	var ch: Dictionary = chains[chain]
	return str(ch["nome"])


## Tutti i parametri in un Dictionary (per confronti nei test e per i rapporti).
func to_dict() -> Dictionary:
	return {"order": Array(order), "chains": chains.duplicate(true), "yearly": yearly.duplicate(true)}


## Parametro intero dei contatori annuali (`fallback` se manca).
func yearly_int(key: String, fallback: int = 0) -> int:
	return int(yearly.get(key, fallback))


## Elenco di parametri dei contatori annuali (id in maiuscolo per gli edifici, come nel file).
func yearly_list(key: String) -> PackedStringArray:
	if _lists.has(key):
		return _lists[key]
	var out := PackedStringArray()
	var raw: Variant = yearly.get(key, [])
	if typeof(raw) == TYPE_ARRAY or typeof(raw) == TYPE_PACKED_STRING_ARRAY:
		for item in raw:
			out.append(str(item))
	_lists[key] = out
	return out


## Vero se la catena ha effetti sulle province (agricoltura, commercio, felicita).
func has_province_effects(chain: String) -> bool:
	if not chains.has(chain):
		return false
	var effects: Dictionary = chains[chain]["effetti"]
	for key in PROVINCE_KEYS:
		if effects.has(key):
			return true
	return false


func _read_chain(cfg: ConfigFile, chain_id: String) -> Dictionary:
	var thresholds: Array = []
	var raw: Variant = cfg.get_value(chain_id, "soglie") if cfg.has_section_key(chain_id, "soglie") else null
	if typeof(raw) == TYPE_ARRAY:
		var raw_items: Array = raw
		for item in raw_items:
			thresholds.append(int(item))
	var effects := {}
	var keys := EFFECT_KEYS.duplicate()
	for key in PROVINCE_KEYS:
		keys[key] = key
	for attr in keys:
		var key: String = keys[attr]
		if not cfg.has_section_key(chain_id, key):
			continue
		var values: Variant = cfg.get_value(chain_id, key)
		if typeof(values) == TYPE_ARRAY:
			var list: Array = []
			var value_items: Array = values
			for item in value_items:
				list.append(int(item))
			effects[attr] = list
	return {
		"nome": str(cfg.get_value(chain_id, "nome", chain_id)),
		"contatore": str(cfg.get_value(chain_id, "contatore", "")),
		"soglie": thresholds,
		"scala": maxi(1, int(cfg.get_value(chain_id, "scala", 1))),
		"solo_capo": bool(cfg.get_value(chain_id, "solo_capo", false)),
		"effetti": effects,
	}
