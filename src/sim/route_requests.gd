class_name RouteRequests
extends RefCounted
## Carovanieri e fiducia dei mercanti (richiesta di Federico del 18/12/2026, doc di progetto
## specifiche/rotte_vive_pellegrinaggi_nomi.md §2). Quando una banda di predoni compare su una rotta (RouteBands), i
## carovanieri chiedono aiuto al padrone della tappa e al giocatore, se ha una tappa sulla rotta. Quattro risposte:
## 0 caccia (patto: sconfiggere la banda entro `caccia_anni`, premio e fiducia), 1 scorta (patto: tenere un esercito sulla
## tappa per `scorta_anni`, transito +`scorta_bonus` e fiducia ogni anno), 2 pedaggio (denari subito, fiducia giu', i
## mercanti deviano: valore della rotta ridotto per qualche anno), 3 rifiuto (fiducia giu').
##
## Fiducia dei mercanti: 0-100 per fazione e rotta (`GameState.route_trust`, chiave "FAZIONE|rotta", 50 se assente), torna
## verso il valore iniziale di `ritorno_annuo` l'anno; moltiplica il transito della fazione su quella rotta tra
## `fattore_minimo` e `fattore_massimo`. Con fiducia alta puo' arrivare una «carovana d'oro».
##
## Stato: `GameState.route_requests` (richieste in attesa del giocatore), `route_pacts` (patti in corso), `route_trust`,
## `route_detours` (rotta -> anno di fine della deviazione). Regole in rotte.cfg [carovanieri] (Config), PROVVISORIE.

const HUNT := 0
const ESCORT := 1
const TOLL := 2
const REFUSE := 3


class Config:
	var on := false
	var trust_start := 50
	var factor_min := 0.75
	var factor_max := 1.25
	var drift := 1
	var hunt_years := 2
	var hunt_reward := 3.0          ## x valore annuo della rotta
	var hunt_trust := 20
	var hunt_fail := -15
	var escort_years := 2
	var escort_bonus := 0.2
	var escort_trust := 5
	var escort_break := -10
	var toll := 1.0                 ## x valore annuo della rotta
	var toll_trust := -10
	var detour := 0.1
	var detour_years := 3
	var refuse_trust := -5
	var gold_trust := 80
	var gold_chance := 0.1
	var gold_value := 1.5

	static func parse(cfg: ConfigFile) -> Config:
		var c := Config.new()
		var s := "carovanieri"
		c.on = bool(cfg.get_value(s, "attiva", false))
		c.trust_start = int(cfg.get_value(s, "fiducia_iniziale", c.trust_start))
		c.factor_min = float(cfg.get_value(s, "fattore_minimo", c.factor_min))
		c.factor_max = float(cfg.get_value(s, "fattore_massimo", c.factor_max))
		c.drift = int(cfg.get_value(s, "ritorno_annuo", c.drift))
		c.hunt_years = int(cfg.get_value(s, "caccia_anni", c.hunt_years))
		c.hunt_reward = float(cfg.get_value(s, "caccia_premio", c.hunt_reward))
		c.hunt_trust = int(cfg.get_value(s, "caccia_fiducia", c.hunt_trust))
		c.hunt_fail = int(cfg.get_value(s, "caccia_fallita", c.hunt_fail))
		c.escort_years = int(cfg.get_value(s, "scorta_anni", c.escort_years))
		c.escort_bonus = float(cfg.get_value(s, "scorta_bonus", c.escort_bonus))
		c.escort_trust = int(cfg.get_value(s, "scorta_fiducia", c.escort_trust))
		c.escort_break = int(cfg.get_value(s, "scorta_rotta", c.escort_break))
		c.toll = float(cfg.get_value(s, "pedaggio", c.toll))
		c.toll_trust = int(cfg.get_value(s, "pedaggio_fiducia", c.toll_trust))
		c.detour = float(cfg.get_value(s, "deviazione", c.detour))
		c.detour_years = int(cfg.get_value(s, "deviazione_anni", c.detour_years))
		c.refuse_trust = int(cfg.get_value(s, "rifiuto_fiducia", c.refuse_trust))
		c.gold_trust = int(cfg.get_value(s, "carovana_oro_soglia", c.gold_trust))
		c.gold_chance = float(cfg.get_value(s, "carovana_oro_probabilita", c.gold_chance))
		c.gold_value = float(cfg.get_value(s, "carovana_oro_valore", c.gold_value))
		return c


static func cfg(state: GameState) -> Config:
	return state.rules.routes.requests


# --- fiducia -------------------------------------------------------------------------------------------------------------


static func trust(state: GameState, faction_id: String, route_id: String) -> int:
	return int(state.route_trust.get("%s|%s" % [SimUtil.norm(faction_id), route_id], cfg(state).trust_start))


static func add_trust(state: GameState, faction_id: String, route_id: String, delta: int) -> int:
	var v := clampi(trust(state, faction_id, route_id) + delta, 0, 100)
	var key := "%s|%s" % [SimUtil.norm(faction_id), route_id]
	if v == cfg(state).trust_start:
		state.route_trust.erase(key)
	else:
		state.route_trust[key] = v
	return v


## Fattore del transito della fazione sulla rotta: fiducia (tra minimo e massimo) x scorta in corso.
static func transit_factor(state: GameState, faction_id: String, route_id: String) -> float:
	var c := cfg(state)
	if not c.on:
		return 1.0
	var t := float(trust(state, faction_id, route_id)) / 100.0
	var f := lerpf(c.factor_min, c.factor_max, t)
	for p in state.route_pacts:
		if str(p["tipo"]) == "scorta" and str(p["fazione"]) == SimUtil.norm(faction_id) and str(p["rotta"]) == route_id:
			f *= 1.0 + c.escort_bonus
			break
	return f


## Fattore del valore della rotta per la deviazione dei mercanti dopo un pedaggio.
static func detour_factor(state: GameState, route_id: String) -> float:
	return 1.0 - cfg(state).detour if int(state.route_detours.get(route_id, 0)) > state.year else 1.0


# --- richieste -----------------------------------------------------------------------------------------------------------


## Fazioni a cui i carovanieri chiedono aiuto per la banda: il padrone della tappa e il giocatore, se ha una tappa sulla rotta.
static func askers(state: GameState, rt: TradeRoutes.Route, region_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	var p := state.province(region_id)
	if p != null and p.owner != "" and p.owner != GameState.REBEL:
		out.append(p.owner)
	for reg in rt.regions:
		var q := state.province(reg)
		if q == null or out.has(q.owner):
			continue
		var f := state.faction(q.owner)
		if f != null and f.is_player:
			out.append(f.id)
	return out


## Fine anno, dopo RouteBands.process_year: richieste per le bande nuove, patti, fiducia, carovane d'oro.
static func process_year(state: GameState) -> void:
	var c := cfg(state)
	if not c.on:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%d|carovanieri" % [state.seed_value, state.year])
	_settle_overdue(state)
	_pacts(state)
	for e in state.events.duplicate():
		if str(e.get("tipo", "")) != GameState.EV_RAIDERS_APPEAR:
			continue
		var rt := _route(state, str(e.get("rotta", "")))
		var band := _band_at(state, str(e.get("regione", "")), rt.id if rt != null else "")
		if rt == null or band == null:
			continue
		for faction_id in askers(state, rt, band.region):
			ask(state, faction_id, rt.id, band.id)
	_drift(state)
	_golden_caravans(state, rng)


## Chiede aiuto alla fazione: il giocatore riceve una richiesta in attesa, l'IA decide subito.
static func ask(state: GameState, faction_id: String, route_id: String, band_id: int) -> void:
	var f := state.faction(faction_id)
	var band := state.army(band_id)
	if f == null or band == null:
		return
	var req := {"id": state.next_route_request_id, "tipo": "carovanieri", "fazione": f.id, "rotta": route_id, "banda": band_id,
		"regione": band.region, "anno": state.year}
	state.next_route_request_id += 1
	if f.is_player:
		state.route_requests.append(req)
		state.add_event(GameState.EV_CARAVAN_REQUEST, {"fazione": f.id, "regione": band.region, "rotta": route_id, "richiesta": int(req["id"]),
			"testo": Lang.t("I carovanieri della %s chiedono aiuto contro i predoni di %s.") % [_label(state, route_id), WarProcessor.region_label(state, band.region)]})
	else:
		apply(state, req, ai_option(state, req))


static func requests_for(state: GameState, faction_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in state.route_requests:
		if str(r["fazione"]) == SimUtil.norm(faction_id):
			out.append(r)
	return out


static func request(state: GameState, request_id: int) -> Dictionary:
	for r in state.route_requests:
		if int(r["id"]) == request_id:
			return r
	return {}


## Perche' l'opzione non si puo' scegliere ("" = si puo'): la scorta vuole un esercito proprio sulla tappa o accanto.
static func option_problem(state: GameState, req: Dictionary, index: int) -> String:
	if index < HUNT or index > REFUSE:
		return Lang.t("Opzione non valida")
	if index == ESCORT and not _has_army_near(state, str(req["fazione"]), str(req["regione"])):
		return Lang.t("Serve un tuo esercito sulla tappa o in una provincia vicina")
	if (index == HUNT or index == ESCORT) and state.army(int(req["banda"])) == null:
		return Lang.t("I predoni non ci sono più")
	return ""


## Scelta del giocatore (come GameCommands): applica e toglie la richiesta.
static func choose(state: GameState, faction_id: String, request_id: int, index: int) -> Dictionary:
	var req := request(state, request_id)
	if req.is_empty():
		return GameCommands.failure(Lang.t("Richiesta inesistente: %d") % request_id)
	if str(req["fazione"]) != SimUtil.norm(faction_id):
		return GameCommands.failure(Lang.t("La richiesta non spetta a questa fazione"))
	var problem := option_problem(state, req, index)
	if problem != "":
		return GameCommands.failure(problem)
	state.route_requests.erase(req)
	return GameCommands.success({"righe": apply(state, req, index)})


## Esito di una risposta. Restituisce le righe da mostrare.
static func apply(state: GameState, req: Dictionary, index: int) -> PackedStringArray:
	var c := cfg(state)
	var fid := str(req["fazione"])
	var route_id := str(req["rotta"])
	var rt := _route(state, route_id)
	var value := TradeRoutes.value_of(state, rt) if rt != null else 0.0
	var lines := PackedStringArray()
	match index:
		HUNT:
			var reward := roundi(value * c.hunt_reward)
			state.route_pacts.append({"tipo": "caccia", "fazione": fid, "rotta": route_id, "banda": int(req["banda"]), "regione": str(req["regione"]),
				"fino_a": state.year + c.hunt_years, "premio": reward})
			lines.append(Lang.t("Patto: sconfiggi i predoni entro il %d. Premio: %d denari.") % [state.year + c.hunt_years, reward])
		ESCORT:
			state.route_pacts.append({"tipo": "scorta", "fazione": fid, "rotta": route_id, "banda": int(req["banda"]), "regione": str(req["regione"]),
				"fino_a": state.year + c.escort_years, "premio": 0})
			lines.append(Lang.t("Patto: tieni un esercito a %s fino al %d. Transito +%d%% sulla rotta.") % [
				WarProcessor.region_label(state, str(req["regione"])), state.year + c.escort_years, roundi(c.escort_bonus * 100.0)])
		TOLL:
			var gain := roundi(value * c.toll)
			var f := state.faction(fid)
			if f != null:
				f.treasury += gain
			add_trust(state, fid, route_id, c.toll_trust)
			state.route_detours[route_id] = state.year + c.detour_years
			lines.append(Lang.t("Incassi %d denari di pedaggio. I mercanti si fidano meno e in parte deviano.") % gain)
		_:
			add_trust(state, fid, route_id, c.refuse_trust)
			lines.append(Lang.t("I carovanieri se ne vanno delusi."))
	return lines


## Risposta dell'IA: caccia se ha forze sulla tappa o accanto, altrimenti pedaggio se il tesoro e' basso, altrimenti rifiuto.
static func ai_option(state: GameState, req: Dictionary) -> int:
	var fid := str(req["fazione"])
	if _has_army_near(state, fid, str(req["regione"])):
		return HUNT
	var f := state.faction(fid)
	if f != null and f.treasury < 500:
		return TOLL
	return REFUSE


# --- passo annuale -------------------------------------------------------------------------------------------------------


## Richieste del giocatore lasciate in sospeso dagli anni passati: scelta dell'IA.
static func _settle_overdue(state: GameState) -> void:
	for req in state.route_requests.duplicate():
		if int(req["anno"]) < state.year:
			state.route_requests.erase(req)
			var index := ai_option(state, req)
			if option_problem(state, req, index) != "":
				index = REFUSE
			apply(state, req, index)


static func _pacts(state: GameState) -> void:
	var c := cfg(state)
	var defeated := {}
	for e in state.events:
		if str(e.get("tipo", "")) == GameState.EV_BAND_DEFEATED:
			defeated[str(e.get("banda", ""))] = str(e.get("fazione", ""))
	for p in state.route_pacts.duplicate():
		var fid := str(p["fazione"])
		var route_id := str(p["rotta"])
		var band_key := str(int(p["banda"]))
		if str(p["tipo"]) == "caccia":
			if defeated.has(band_key):
				state.route_pacts.erase(p)
				if str(defeated[band_key]) == fid:
					var f := state.faction(fid)
					if f != null:
						f.treasury += int(p["premio"])
					add_trust(state, fid, route_id, c.hunt_trust)
					var text := Lang.t("I carovanieri della %s pagano %d denari: i predoni sono stati sconfitti.") % [_label(state, route_id), int(p["premio"])]
					for extra in [PilgrimRoutes.hunt_blessing(state, fid, _route(state, route_id)), PilgrimRoutes.protector_reward(state, fid, _route(state, route_id))]:
						if str(extra) != "":
							text += " " + str(extra)
					_pact_event(state, p, true, text)
			elif state.army(int(p["banda"])) == null:
				state.route_pacts.erase(p)   # sparita in altro modo (ribelli, altri): patto sciolto senza conseguenze
			elif state.year >= int(p["fino_a"]):
				state.route_pacts.erase(p)
				add_trust(state, fid, route_id, c.hunt_fail)
				_pact_event(state, p, false, Lang.t("Il patto con i carovanieri della %s è scaduto: i predoni sono ancora lì.") % _label(state, route_id))
		else:
			if not _has_army_at(state, fid, str(p["regione"])):
				state.route_pacts.erase(p)
				add_trust(state, fid, route_id, c.escort_break)
				_pact_event(state, p, false, Lang.t("La scorta ha lasciato %s: i carovanieri della %s non si fidano più.") % [WarProcessor.region_label(state, str(p["regione"])), _label(state, route_id)])
				continue
			add_trust(state, fid, route_id, c.escort_trust)
			if state.year >= int(p["fino_a"]):
				state.route_pacts.erase(p)
				var done := Lang.t("La scorta sulla %s è compiuta: i carovanieri ringraziano.") % _label(state, route_id)
				var reward := PilgrimRoutes.protector_reward(state, fid, _route(state, route_id))
				_pact_event(state, p, true, done if reward == "" else "%s %s" % [done, reward])


static func _pact_event(state: GameState, p: Dictionary, ok: bool, text: String) -> void:
	state.add_event(GameState.EV_CARAVAN_PACT, {"fazione": str(p["fazione"]), "regione": str(p["regione"]), "rotta": str(p["rotta"]),
		"riuscito": ok, "testo": text})


static func _drift(state: GameState) -> void:
	var c := cfg(state)
	for key in state.route_trust.keys():
		var v := int(state.route_trust[key])
		var nv := v - signi(v - c.trust_start) * mini(c.drift, absi(v - c.trust_start))
		if nv == c.trust_start:
			state.route_trust.erase(key)
		else:
			state.route_trust[key] = nv


static func _golden_caravans(state: GameState, rng: RandomNumberGenerator) -> void:
	var c := cfg(state)
	for rt in TradeRoutes.routes_of(state):
		if not TradeRoutes.is_open(state, rt):
			continue
		var seen := {}
		for reg in rt.regions:
			var p := state.province(reg)
			if p == null or seen.has(p.owner) or p.owner == "" or p.owner == GameState.REBEL:
				continue
			seen[p.owner] = true
			if trust(state, p.owner, rt.id) < c.gold_trust or rng.randf() >= c.gold_chance:
				continue
			var gain := roundi(TradeRoutes.value_of(state, rt) * c.gold_value)
			var f := state.faction(p.owner)
			f.treasury += gain
			state.add_event(GameState.EV_GOLDEN_CARAVAN, {"fazione": f.id, "regione": reg, "rotta": rt.id, "denari": gain,
				"testo": Lang.t("Una carovana d'oro attraversa la %s e lascia %d denari ai mercanti di %s.") % [rt.label(), gain, SimUtil.faction_label(f.id)]})


# --- aiuti ---------------------------------------------------------------------------------------------------------------


static func _route(state: GameState, route_id: String) -> TradeRoutes.Route:
	for rt in TradeRoutes.routes_of(state):
		if rt.id == route_id:
			return rt
	return null


static func _label(state: GameState, route_id: String) -> String:
	var rt := _route(state, route_id)
	return rt.label() if rt != null else route_id


static func _band_at(state: GameState, region_id: String, route_id: String) -> Army:
	for a in RouteBands.raiders_in(state, region_id):
		if str(RouteBands.info(state, a).get("rotta", "")) == route_id:
			return a
	return null


static func _has_army_at(state: GameState, faction_id: String, region_id: String) -> bool:
	for a in state.armies_in(region_id):
		if a.faction == SimUtil.norm(faction_id) and not a.is_fleet and not a.stacks.is_empty():
			return true
	return false


static func _has_army_near(state: GameState, faction_id: String, region_id: String) -> bool:
	if _has_army_at(state, faction_id, region_id):
		return true
	var region := state.campaign.region(region_id)
	if region == null:
		return false
	for n in region.neighbours:
		if _has_army_at(state, faction_id, n):
			return true
	return false
