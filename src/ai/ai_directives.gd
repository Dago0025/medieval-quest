class_name AiDirectives
extends RefCounted
## Direttive strategiche di una fazione dell'IA (ADR-202, prototipo «IA con Claude», PROVVISORIO). Le scrive chi decide la
## strategia fuori dalla simulazione (oggi Claude, con `ClaudeStrategist`), una volta ogni qualche anno; si salvano nella
## fazione (`FactionState.ai_directives`, salvataggio «direttive_ia») e l'IA del gioco le legge come ogni altro dato dello stato
## (ADR-012: l'IA resta un giocatore che manda solo comandi; stesso stato = stessi ordini, anche dopo un caricamento).
##
## Forma salvata: {"anno", "fino_a" (ultimo anno valido), "rivale" (id fazione o ""), "bersaglio" (id provincia o ""),
## "posture" {id fazione: "guerra" | "pace" | "alleanza"}, "priorita" ("esercito" | "economia" | "equilibrio"), "motivo",
## "modello"}. Una postura «neutrale» non si salva: decide l'IA del gioco.
##
## Effetti (sezione [effetti] di data/regole/ia_claude.cfg):
## - rivale: sostituisce quello di `AiStrategy.rival`;
## - bersaglio: la campagna militare lo preferisce (`AiCampaign`, valore x `bonus_bersaglio`, fattibilita' minima
##   `quota_bersaglio`), anche per i profili prudenti;
## - «guerra»: la fazione si puo' attaccare anche se neutrale (o alleata: tradimento) con qualunque profilo; niente tregue
##   finche' la guerra non va male;
## - «pace»: niente guerre nuove contro di lei; se gia' in guerra si cerca la tregua;
## - «alleanza»: niente guerre nuove, si cerca l'alleanza anche senza confine ne' nemico comune;
## - priorita': moltiplica `quota_truppe` e `quota_costruzioni` del profilo (`AiPlan.create`).

const WAR := "guerra"
const PEACE := "pace"
const ALLIANCE := "alleanza"
const NEUTRAL := "neutrale"
const POSTURES := [WAR, PEACE, ALLIANCE, NEUTRAL]
const ARMY := "esercito"
const ECONOMY := "economia"
const BALANCE := "equilibrio"
const PRIORITIES := [ARMY, ECONOMY, BALANCE]
const PATH := "res://data/regole/ia_claude.cfg"
const MOTIVE_MAX := 400
const POSTURES_MAX := 24

const DEFAULT_EFFECTS := {
	"bonus_bersaglio": 4.0,
	"quota_bersaglio": 0.5,
	"esercito_truppe": 1.4,
	"esercito_costruzioni": 0.6,
	"economia_truppe": 0.7,
	"economia_costruzioni": 1.5,
}

## Parametri degli effetti (sostituibili nei test); null = da leggere da `PATH`.
static var _effects: Variant = null


static func effects() -> Dictionary:
	if _effects == null:
		var out := DEFAULT_EFFECTS.duplicate()
		var cfg := ConfigFile.new()
		if cfg.load(PATH) == OK:
			for key in out:
				out[key] = float(cfg.get_value("effetti", key, out[key]))
		_effects = out
	return _effects


static func effect(key: String) -> float:
	return float(effects().get(key, DEFAULT_EFFECTS.get(key, 1.0)))


## Direttive in vigore della fazione nell'anno della partita ({} se non ce ne sono o sono scadute).
static func active(f: FactionState, state: GameState) -> Dictionary:
	if f == null or f.ai_directives.is_empty() or state == null:
		return {}
	var d := f.ai_directives
	if state.year < int(d.get("anno", 0)) or state.year > int(d.get("fino_a", -1)):
		return {}
	return d


## Rivale indicato dalle direttive, se e' una fazione viva diversa da se' e dai ribelli ("" altrimenti).
static func rival(f: FactionState, state: GameState) -> String:
	var r := str(active(f, state).get("rivale", ""))
	return r if _valid_faction(state, f.id, r) else ""


## Provincia bersaglio delle direttive, se esiste e non e' della fazione ("" altrimenti).
static func target(f: FactionState, state: GameState) -> String:
	var t := str(active(f, state).get("bersaglio", ""))
	if t == "" or state.province(t) == null or state.province(t).owner == f.id:
		return ""
	return t


## Postura verso `other_id` (WAR, PEACE, ALLIANCE o NEUTRAL).
static func posture(f: FactionState, state: GameState, other_id: String) -> String:
	var postures: Variant = active(f, state).get("posture", {})
	if typeof(postures) != TYPE_DICTIONARY:
		return NEUTRAL
	var p := str((postures as Dictionary).get(other_id, NEUTRAL))
	return p if POSTURES.has(p) else NEUTRAL


static func priority(f: FactionState, state: GameState) -> String:
	var p := str(active(f, state).get("priorita", BALANCE))
	return p if PRIORITIES.has(p) else BALANCE


## Applica la priorita' di spesa ai parametri del piano (chiamata da `AiPlan.create`).
static func apply_priority(p: AiPlan) -> void:
	var prio := priority(p.faction, p.state)
	if prio == BALANCE:
		return
	p.params = p.params.duplicate()
	p.params["quota_truppe"] = float(p.params.get("quota_truppe", 0.0)) * effect(prio + "_truppe")
	p.params["quota_costruzioni"] = float(p.params.get("quota_costruzioni", 0.0)) * effect(prio + "_costruzioni")


## Pulisce le direttive proposte (`raw`, il JSON della risposta di Claude) per la fazione: id inesistenti, propri o dei
## ribelli tolti, priorita' sconosciuta = equilibrio, anni tra 1 e `max_years`, motivo accorciato. Restituisce la forma salvata.
static func validate(state: GameState, faction_id: String, raw: Dictionary, max_years: int = 3, model: String = "") -> Dictionary:
	var years := clampi(int(raw.get("anni", 1)), 1, maxi(1, max_years))
	var rival_id := SimUtil.norm(str(raw.get("rivale", "")))
	if not _valid_faction(state, faction_id, rival_id):
		rival_id = ""
	var target_id := SimUtil.norm(str(raw.get("bersaglio", "")))
	if target_id != "" and (state.province(target_id) == null or state.province(target_id).owner == faction_id):
		target_id = ""
	var postures := {}
	var list: Variant = raw.get("posture", [])
	if typeof(list) == TYPE_DICTIONARY:
		var as_list: Array = []
		for key in list:
			as_list.append({"fazione": key, "postura": list[key]})
		list = as_list
	if typeof(list) == TYPE_ARRAY:
		for item in list:
			if typeof(item) != TYPE_DICTIONARY or postures.size() >= POSTURES_MAX:
				continue
			var other := SimUtil.norm(str((item as Dictionary).get("fazione", "")))
			var stance := str((item as Dictionary).get("postura", "")).to_lower()
			if not _valid_faction(state, faction_id, other) or not POSTURES.has(stance) or stance == NEUTRAL:
				continue
			postures[other] = stance
	var prio := str(raw.get("priorita", BALANCE)).to_lower()
	if not PRIORITIES.has(prio):
		prio = BALANCE
	var motive := str(raw.get("motivo", "")).strip_edges()
	if motive.length() > MOTIVE_MAX:
		motive = motive.substr(0, MOTIVE_MAX)
	return {
		"anno": state.year,
		"fino_a": state.year + years - 1,
		"rivale": rival_id,
		"bersaglio": target_id,
		"posture": postures,
		"priorita": prio,
		"motivo": motive,
		"modello": model,
	}


## Copia pulita di direttive lette da un salvataggio ({} se non sono un Dictionary).
static func from_save(data: Variant) -> Dictionary:
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = data
	var postures := {}
	var raw_postures: Variant = d.get("posture", {})
	if typeof(raw_postures) == TYPE_DICTIONARY:
		for key in raw_postures:
			var stance := str(raw_postures[key])
			if POSTURES.has(stance) and stance != NEUTRAL:
				postures[str(key)] = stance
	return {
		"anno": int(d.get("anno", 0)),
		"fino_a": int(d.get("fino_a", -1)),
		"rivale": str(d.get("rivale", "")),
		"bersaglio": str(d.get("bersaglio", "")),
		"posture": postures,
		"priorita": str(d.get("priorita", BALANCE)),
		"motivo": str(d.get("motivo", "")),
		"modello": str(d.get("modello", "")),
	}


static func _valid_faction(state: GameState, self_id: String, other_id: String) -> bool:
	if other_id == "" or other_id == self_id or other_id == GameState.REBEL:
		return false
	var other := state.faction(other_id)
	return other != null and other.alive
