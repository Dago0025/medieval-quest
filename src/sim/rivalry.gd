class_name Rivalry
extends RefCounted
## Rancori e coalizione contro chi domina (specifica di progetto «IA competitiva» §3.6, PROVVISORIA, diplomazia.cfg
## [rancore] e [coalizione]; scelte di Federico del 30/11/2026: coalizione dal 70% dell'obiettivo di dominio, anche contro
## gli Auror).
## - Rancore: chi perde una provincia a favore di un'altra fazione accumula punti contro di lei (`FactionState.grudges`), che
##   calano ogni anno. Abbassano l'accettazione di tregue, alleanze e nozze proposte da quella fazione e la rendono il
##   rivale naturale dell'IA (`AiCampaign`).
## - Coalizione: la fazione che possiede almeno `quota_obiettivo` x la soglia di dominio (vittoria.cfg) delle province e'
##   il «capo» da fermare: le altre fazioni rifiutano piu' spesso le sue proposte, si alleano piu' volentieri tra loro e
##   l'IA la attacca (`AiPolicy`, `AiCampaign`).
## Regole della simulazione: valgono per tutti, giocatore compreso (le proposte che riceve le decide lui).


static var _leader_cache := {}


static func _cfg(state: GameState) -> Dictionary:
	return state.rules.diplomacy.rivalry


## Registra il rancore per una provincia passata da `from_id` a `to_id` (chiamata da `GameState.note_owner_change`).
static func on_capture(state: GameState, from_id: String, to_id: String) -> void:
	var c := _cfg(state)
	if not bool(c.get("rancore", false)):
		return
	var a := SimUtil.norm(from_id)
	var b := SimUtil.norm(to_id)
	if a == "" or b == "" or a == b or a == GameState.REBEL or b == GameState.REBEL:
		return
	var loser := state.faction(a)
	if loser == null:
		return
	var points := float(loser.grudges.get(b, 0.0)) + float(c.get("punti_provincia", 10.0))
	loser.grudges[b] = snappedf(minf(points, float(c.get("rancore_max", 100.0))), 0.01)   # centesimi: salvataggi identici


## Calo annuo dei rancori (fine anno); sotto un punto il rancore sparisce.
static func decay(state: GameState) -> void:
	var c := _cfg(state)
	var keep := 1.0 - float(c.get("calo_annuo", 0.06))
	for f in state.factions:
		if f.grudges.is_empty():
			continue
		for key in f.grudges.keys():
			var v := snappedf(float(f.grudges[key]) * keep, 0.01)
			if v < 1.0:
				f.grudges.erase(key)
			else:
				f.grudges[key] = v


## Rancore di `holder` verso `against` (0 se nessuno).
static func grudge(state: GameState, holder: String, against: String) -> float:
	var f := state.faction(holder)
	if f == null:
		return 0.0
	return float(f.grudges.get(SimUtil.norm(against), 0.0))


## Fazione da fermare (coalizione) o "": la prima per province tra quelle vive con almeno `quota_obiettivo` x soglia di dominio
## delle province. Memorizzata per stato e anno.
static func coalition_leader(state: GameState) -> String:
	var c := _cfg(state)
	if not bool(c.get("coalizione", false)) or state.provinces.is_empty():
		return ""
	var key := "%d|%d" % [state.get_instance_id(), state.year]
	if _leader_cache.has(key):
		return str(_leader_cache[key])
	if _leader_cache.size() > 64:
		_leader_cache.clear()
	var counts := {}
	for p in state.provinces:
		counts[p.owner] = int(counts.get(p.owner, 0)) + 1
	var need := float(c.get("quota_obiettivo", 0.7)) * state.rules.victory.domination_threshold * float(state.provinces.size())
	var best := ""
	var best_n := 0
	for f in state.factions:
		if not f.alive or f.id == GameState.REBEL:
			continue
		var n := int(counts.get(f.id, 0))
		if float(n) >= need and n > best_n:
			best = f.id
			best_n = n
	_leader_cache[key] = best
	return best


## Termine di accettazione di una proposta (tregua, alleanza, nozze) per rancore e coalizione (<= 0 per i rancori).
static func acceptance_term(state: GameState, kind: String, proposer: String, recipient: String) -> float:
	var c := _cfg(state)
	var term := 0.0
	var g := grudge(state, recipient, proposer)
	if g > 0.0:
		term -= minf(float(c.get("malus_massimo", 0.5)), float(c.get("k_rancore", 0.01)) * g)
	var leader := coalition_leader(state)
	if leader != "":
		var p := SimUtil.norm(proposer)
		var r := SimUtil.norm(recipient)
		if p == leader and r != leader:
			term += float(c.get("malus_tregua_capo", -0.3)) if kind == DiplomacyProcessor.KIND_TRUCE else float(c.get("malus_patti_capo", -0.6))
		elif kind == DiplomacyProcessor.KIND_ALLIANCE and p != leader and r != leader:
			term += float(c.get("bonus_alleanza_coalizione", 0.2))
	return term
