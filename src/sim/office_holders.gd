class_name OfficeHolders
extends RefCounted
## Cariche di corte a ammiragli e agenti (richiesta di Federico del 13/12/2026, ADR-213): «i ruoli ecclesiastici e di
## ammiraglio dovrebbero prendere in primo luogo da veri ammiragli o da agenti ecclesiastici, in assenza da generali;
## il ciambellano o comunque il ruolo amministrativo dagli ambasciatori e in assenza dai generali».
##
## Le cariche di personaggi.cfg [cariche_titolari] hanno un titolare preferito: `ammiraglio` (ammiragliato), `religioso`
## (cattedrale, grande moschea, monumento pagano: vescovi, cardinali, preti, imam...), `emissario` (palazzo reale,
## cancelleria). Il titolare resta al suo posto (scelta di Federico): l'ammiraglio comanda la sua flotta, l'agente fa il
## suo lavoro, e la carica e' un titolo che vale nel suo ruolo: l'ammiraglio ha le stelle di comando della carica in piu'
## (almeno `bonus_ammiraglio_min`, fino al massimo), l'agente `bonus_agente` di valore (tolto quando la perde). La carica
## sta sul titolare: `AgentState.office` e la chiave "carica" del dizionario `Army.admiral`; se l'agente muore o la flotta
## affonda la carica resta vacante. Le cariche militari (connestabile, maresciallo) restano ai generali, e i generali
## possono sempre ricevere anche le altre: il selettore mette prima i titolari preferiti, l'IA li sceglie per primi e passa
## ai generali solo se non ce ne sono.

const KIND_ADMIRAL := "ammiraglio"
const KIND_CLERIC := "religioso"
const KIND_ENVOY := "emissario"
const HOLDER_AGENT := "agente"
const HOLDER_ADMIRAL := "ammiraglio"


## Titolare preferito della carica legata all'edificio: KIND_ADMIRAL, KIND_CLERIC, KIND_ENVOY o "" (solo personaggi).
static func preferred_kind(state: GameState, building: String) -> String:
	if state == null or state.rules == null:
		return ""
	var b := building.strip_edges().to_lower()
	var dr := state.rules.dynasty
	if dr.office_admiral.has(b):
		return KIND_ADMIRAL
	if dr.office_cleric.has(b):
		return KIND_CLERIC
	if dr.office_envoy.has(b):
		return KIND_ENVOY
	return ""


## Nome del tipo di titolare al plurale, per il selettore: «Ammiragli», «Ecclesiastici», «Ambasciatori».
static func kind_label(kind: String) -> String:
	match kind:
		KIND_ADMIRAL:
			return Lang.t("Ammiragli")
		KIND_CLERIC:
			return Lang.t("Ecclesiastici")
		KIND_ENVOY:
			return Lang.t("Ambasciatori")
	return ""


static func _fits(kind: String, agent: AgentState) -> bool:
	if kind == KIND_CLERIC:
		return agent.is_religious()
	if kind == KIND_ENVOY:
		return agent.type_name == AgentState.EMISSARY
	return false


## Titolare ammiraglio o agente della carica: {"tipo" (HOLDER_AGENT, HOLDER_ADMIRAL), "id" (agente o flotta), "nome",
## "regione", "valore" (valore dell'agente o stelle dell'ammiraglio con la carica)}; {} se la carica e' vacante o di un
## personaggio.
static func holder(state: GameState, faction_id: String, building: String) -> Dictionary:
	var key := SimUtil.norm(faction_id)
	var b := building.strip_edges().to_lower()
	if b == "":
		return {}
	for a in state.agents:
		if a.faction == key and a.office == b:
			return _agent_entry(state, a)
	for f in state.armies:
		if f.is_fleet and f.faction == key and str(f.admiral.get("carica", "")) == b:
			return _admiral_entry(state, f)
	return {}


static func _agent_entry(state: GameState, a: AgentState) -> Dictionary:
	return {"tipo": HOLDER_AGENT, "id": a.id, "nome": agent_name(state, a), "regione": a.region, "valore": maxi(0, a.valour),
		"carica": a.office}


static func _admiral_entry(state: GameState, f: Army) -> Dictionary:
	return {"tipo": HOLDER_ADMIRAL, "id": f.id, "nome": Lang.t("Ammiraglio %s") % str(f.admiral.get("nome", "")),
		"regione": f.region, "valore": maxi(0, Admirals.stars(state, f)), "carica": str(f.admiral.get("carica", ""))}


## «Emissario Niceforo», «Vescovo Anselmo»: il tipo e il nome dell'agente.
static func agent_name(state: GameState, a: AgentState) -> String:
	return ("%s %s" % [CampaignUiAgents.agent_label(a), a.name]).strip_edges()


## Vero se la carica ha un titolare, personaggio, agente o ammiraglio.
static func is_held(state: GameState, faction_id: String, building: String) -> bool:
	return DynastyProcessor.office_holder(state, faction_id, building) != null or not holder(state, faction_id, building).is_empty()


## Ammiragli o agenti che possono ricevere la carica (del tipo preferito, della fazione, che non la hanno gia'), dal
## valore piu' alto, a parita' l'id minore: [{"tipo", "id", "nome", "regione", "valore", "carica" (altra carica che
## lascerebbe, "" se libero)}]. Vuoto per le cariche senza titolare preferito.
static func candidates(state: GameState, faction_id: String, building: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var key := SimUtil.norm(faction_id)
	var b := building.strip_edges().to_lower()
	var kind := preferred_kind(state, b)
	if kind == KIND_ADMIRAL:
		for f in state.armies:
			if f.is_fleet and f.faction == key and not f.admiral.is_empty() and str(f.admiral.get("carica", "")) != b:
				out.append(_admiral_entry(state, f))
	elif kind != "":
		for a in state.agents:
			if a.faction == key and a.office != b and _fits(kind, a):
				out.append(_agent_entry(state, a))
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if int(x["valore"]) != int(y["valore"]):
			return int(x["valore"]) > int(y["valore"])
		return int(x["id"]) < int(y["id"]))
	return out


## Il candidato migliore senza altre cariche, {} se non ce n'e' (allora la carica va a un generale).
static func best_free(state: GameState, faction_id: String, building: String) -> Dictionary:
	for c in candidates(state, faction_id, building):
		if str(c["carica"]) == "":
			return c
	return {}


## Assegna la carica all'agente o all'ammiraglio (`kind` HOLDER_AGENT o HOLDER_ADMIRAL, `id` dell'agente o della flotta).
## Chi la deteneva la perde (con il calo di lealta' della revoca se e' un personaggio); se il nuovo titolare aveva
## un'altra carica la lascia. Vero se fatto. Registra EV_OFFICE_CHANGED.
static func assign(state: GameState, faction_id: String, kind: String, id: int, building: String) -> bool:
	var key := SimUtil.norm(faction_id)
	var b := building.strip_edges().to_lower()
	var entry := {}
	if kind == HOLDER_AGENT:
		var a := state.agent(id)
		if a == null or a.faction != key or not _fits(preferred_kind(state, b), a):
			return false
		entry = _agent_entry(state, a)
	elif kind == HOLDER_ADMIRAL:
		var f := state.army(id)
		if f == null or not f.is_fleet or f.faction != key or f.admiral.is_empty() or preferred_kind(state, b) != KIND_ADMIRAL:
			return false
		entry = _admiral_entry(state, f)
	else:
		return false
	if str(entry["carica"]) == b:
		return false
	var previous := DynastyProcessor.office_holder(state, key, b)
	if previous != null:
		DynastyProcessor.release_office(state, previous, "revocato", true)
	release(state, key, b, "revocato")
	if str(entry["carica"]) != "":
		release(state, key, str(entry["carica"]), "ceduto")
	if kind == HOLDER_AGENT:
		var a := state.agent(id)
		var top := state.rules.agents.max_valour
		var before := maxi(0, a.valour)
		a.office = b
		a.office_bonus = clampi(state.rules.dynasty.office_agent_bonus, 0, maxi(0, top - before))
		a.valour = before + a.office_bonus
	else:
		state.army(id).admiral["carica"] = b
	var label := DynastyProcessor.office_label(state, key, b)
	var who := str(holder(state, key, b).get("nome", ""))
	_emit(state, key, b, "assegnato", Lang.t("%s riceve la carica di %s.") % [who, label], entry)
	return true


## Toglie la carica all'agente o all'ammiraglio che la detiene (se c'e'). `reason`: "revocato", "ceduto" o "perso".
## L'agente perde il valore che la carica gli aveva dato. Vero se c'era un titolare.
static func release(state: GameState, faction_id: String, building: String, reason: String) -> bool:
	var key := SimUtil.norm(faction_id)
	var b := building.strip_edges().to_lower()
	var entry := holder(state, key, b)
	if entry.is_empty():
		return false
	if str(entry["tipo"]) == HOLDER_AGENT:
		var a := state.agent(int(entry["id"]))
		a.valour = maxi(0, a.valour - a.office_bonus)
		a.office = ""
		a.office_bonus = 0
	else:
		state.army(int(entry["id"])).admiral.erase("carica")
	var label := DynastyProcessor.office_label(state, key, b)
	var who := str(entry["nome"])
	var text := Lang.t("%s perde la carica di %s.") % [who, label]
	if reason == "revocato":
		text = Lang.t("La carica di %s e' revocata a %s.") % [label, who]
	elif reason == "ceduto":
		text = Lang.t("%s lascia la carica di %s.") % [who, label]
	_emit(state, key, b, reason, text, entry)
	return true


## Le cariche di agenti e ammiragli il cui edificio la fazione non ha piu' restano senza titolare (come per i personaggi).
static func clean(state: GameState) -> void:
	var lost: Array[Array] = []
	for a in state.agents:
		if a.office != "" and (state.campaign.office_for(a.faction, a.office) == null or DynastyProcessor.office_seat(state, a.faction, a.office) == ""):
			lost.append([a.faction, a.office])
	for f in state.armies:
		var b := str(f.admiral.get("carica", "")) if f.is_fleet else ""
		if b != "" and (state.campaign.office_for(f.faction, b) == null or DynastyProcessor.office_seat(state, f.faction, b) == ""):
			lost.append([f.faction, b])
	for pair in lost:
		release(state, str(pair[0]), str(pair[1]), "perso")


## Stelle in piu' dell'ammiraglio che ha una carica: il comando (warcraft) della carica, almeno `bonus_ammiraglio_min`.
static func admiral_bonus(state: GameState, army: Army) -> int:
	if army == null or not army.is_fleet:
		return 0
	var b := str(army.admiral.get("carica", ""))
	if b == "" or state.campaign == null:
		return 0
	var def := state.campaign.office_for(army.faction, b)
	var warcraft := def.warcraft if def != null else 0
	return maxi(warcraft, state.rules.dynasty.office_admiral_min) if state.rules != null else warcraft


static func _emit(state: GameState, faction_id: String, building: String, action: String, text: String, entry: Dictionary) -> void:
	state.add_event(GameState.EV_OFFICE_CHANGED, {
		"fazione": faction_id,
		"regione": str(entry.get("regione", "")),
		"personaggio": 0,
		"titolare": str(entry.get("tipo", "")),
		"titolare_id": int(entry.get("id", 0)),
		"nome": str(entry.get("nome", "")),
		"testo": text,
		"azione": action,
		"edificio": building,
		"carica": DynastyProcessor.office_label(state, faction_id, building),
	})
