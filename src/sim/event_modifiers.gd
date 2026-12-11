class_name EventModifiers
extends RefCounted
## Effetti durevoli degli eventi storici (richiesta di Federico del 10/12/2026: «gli eventi molto raramente hanno un impatto»).
## Un evento storico, oltre all'effetto immediato del vocabolario chiuso, puo' lasciare uno o piu' modificatori a tempo
## (`durevoli` in data/eventi/eventi_storici.cfg, «chiave:valore:anni»): per esempio il Domesday Book da' +15% di agricoltura
## alle province inglesi per 15 anni. Stanno in `GameState.event_modifiers` (salvati da EventProcessor) come
## {"indice", "chiave", "valore", "fino_a", "fazione", "regioni"} e valgono fino all'anno `fino_a` compreso.
## Ambito: regioni elencate (chiunque le possieda), altrimenti le province della `fazione` (anche quelle prese dopo).
## Chiavi in percentuale (`PERCENT_KEYS`) sommate negli stessi punti dei luoghi leggendari (`LegendarySites.region_value`:
## reddito, agricoltura, miniere, commercio, difesa), `lealta` in punti come termine «eventi» della lealta' della provincia
## (`ProvinceProcessor.loyalty_terms`). Valgono per tutti, giocatore e IA (parita', ADR-015). Valori PROVVISORI.

const PERCENT_KEYS := ["agricoltura", "commercio", "miniere", "reddito", "difesa"]
const INT_KEYS := ["lealta"]
const KEYS := ["agricoltura", "commercio", "miniere", "reddito", "difesa", "lealta"]


## Somma dei modificatori attivi della chiave per la regione (0 = nessuno). I ribelli non ne godono.
static func region_value(state: GameState, region_id: String, key: String) -> float:
	if state == null or state.event_modifiers.is_empty():
		return 0.0
	var p := state.province(region_id)
	if p == null or p.owner == GameState.REBEL:
		return 0.0
	var total := 0.0
	for item in state.event_modifiers:
		var m: Dictionary = item
		if str(m.get("chiave", "")) != key or int(m.get("fino_a", 0)) < state.year:
			continue
		if _covers(m, p):
			total += float(m.get("valore", 0))
	return total


static func region_int(state: GameState, region_id: String, key: String) -> int:
	return roundi(region_value(state, region_id, key))


## Vero se il modificatore vale per la provincia.
static func _covers(m: Dictionary, p: ProvinceState) -> bool:
	var regions: Array = m.get("regioni", [])
	if not regions.is_empty():
		return regions.has(p.id)
	var faction := str(m.get("fazione", ""))
	return faction != "" and p.owner == faction


## Modificatori attivi che toccano almeno una provincia della fazione, per l'interfaccia (in ordine di scadenza).
static func active_for(state: GameState, faction_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state == null:
		return out
	var fid := SimUtil.norm(faction_id)
	for item in state.event_modifiers:
		var m: Dictionary = item
		if int(m.get("fino_a", 0)) < state.year:
			continue
		for p in state.provinces:
			if p.owner == fid and _covers(m, p):
				out.append(m)
				break
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["fino_a"]) < int(b["fino_a"]))
	return out


## Toglie i modificatori scaduti (chiamata a inizio fine anno da EventProcessor).
static func expire(state: GameState) -> void:
	if state.event_modifiers.is_empty():
		return
	var kept: Array = []
	for item in state.event_modifiers:
		var m: Dictionary = item
		if int(m.get("fino_a", 0)) >= state.year:
			kept.append(m)
	state.event_modifiers = kept


## Modificatore con i tipi giusti (dopo il JSON i numeri sono float), {} se non valido.
static func clean(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	var key := str(d.get("chiave", ""))
	if not KEYS.has(key):
		return {}
	var regions: Array = []
	var raw_regions: Variant = d.get("regioni", [])
	if typeof(raw_regions) == TYPE_ARRAY:
		for r in raw_regions:
			regions.append(str(r))
	return {
		"indice": int(d.get("indice", -1)),
		"chiave": key,
		"valore": int(d.get("valore", 0)),
		"fino_a": int(d.get("fino_a", 0)),
		"fazione": str(d.get("fazione", "")),
		"regioni": regions,
	}


## Testo di un modificatore: «commercio +20% per 15 anni» (`years` = durata; 0 = senza durata).
static func describe(key: String, value: int, years: int) -> String:
	var sign := ("+%d" % value) if value > 0 else str(value)
	var amount := sign if INT_KEYS.has(key) else "%s%%" % sign
	var label := label_of(key)
	if years <= 0:
		return "%s %s" % [label, amount]
	if years == 1:
		return Lang.t("%s %s per un anno") % [label, amount]
	return Lang.t("%s %s per %d anni") % [label, amount, years]


static func label_of(key: String) -> String:
	match key:
		"agricoltura":
			return Lang.t("agricoltura")
		"commercio":
			return Lang.t("commercio")
		"miniere":
			return Lang.t("miniere")
		"reddito":
			return Lang.t("rendita")
		"difesa":
			return Lang.t("difesa dei castelli")
		"lealta":
			return Lang.t("lealtà delle province")
	return key
