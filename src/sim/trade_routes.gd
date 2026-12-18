class_name TradeRoutes
extends RefCounted
## Rotte commerciali della mappa del mondo (13/12/2026, richiesta di Federico): 7 rotte di terra e 2 rotte oceaniche,
## dal castello della regione di partenza al castello della regione d'arrivo. Dati in `data/mappa_mondo/rotte.json`
## (tools/mondo/rotte.py), regole in `data/regole/rotte.cfg` (`Rules.routes`; vuote con `Rules.new()`).
##
## - Una rotta di terra e' aperta negli anni storici `da`-`a`; un'oceanica si apre quando due popoli dei suoi due continenti
##   entrano in contatto (`update_contacts`): una fazione possiede una regione dell'altro continente o confina via terra con
##   una fazione che viene da li'. Ribelli e, in modalita' Auror, gli Auror non contano.
## - Tappe = regioni attraversate in ordine. Niente interrompe una rotta aperta (Federico, 13/12/2026: «in caso di guerre o
##   ribelli devono solo calare i profitti per via dell'aumento di rischi lungo il tragitto»): ogni tappa ribelle o senza
##   padrone, ogni tappa contesa e ogni passaggio tra padroni in guerra e' un punto di rischio, e il transito di tutta la
##   rotta cala di `rischio_punto` per punto, fino a `rischio_minimo`.
## - Transito (PROVVISORIO): ogni tappa raggiunta con un edificio commerciale incassa valore della rotta x quota x livello
##   dell'edificio, x apogeo negli anni dell'apogeo e x monopolio se la stessa fazione tiene `tappe_monopolio` tappe di fila,
##   x il fattore di rischio, fino al tetto per provincia. Valore della rotta = merci dei due capolinea x scala annua. Le
##   oceaniche vogliono anche il porto e usano `quota_oceanica`.

const DEFAULT_PATH := "res://data/regole/rotte.cfg"


class Route:
	var id := ""
	var name_it := ""
	var name_en := ""
	var kind := "terra"            ## terra, mista (anche fiume o mare) o mare (oceanica)
	var year_from := 1000
	var year_to := 1700
	var peak := Vector2i.ZERO        ## anni dell'apogeo (0, 0 = nessuno)
	var goods := PackedStringArray()   ## merci della scheda (testo)
	var regions := PackedStringArray()   ## tappe in ordine, dal capolinea di partenza a quello d'arrivo
	var pilgrimage := ""             ## via di pellegrinaggio: "cristiani" o "musulmani" (PilgrimRoutes, 18/12/2026); "" = commerciale
	var contact: Array = []          ## oceaniche: [continenti da una parte, continenti dall'altra]
	var pieces: Array = []           ## [{"punti": PackedVector2Array, "tappe": PackedInt32Array}] in pixel della bitmap

	func is_ocean() -> bool:
		return not contact.is_empty()

	func label() -> String:
		return Lang.pick(name_it, name_en)


class Config:
	var routes: Array[Route] = []
	var transit_share := 0.5
	var ocean_share := 1.5
	var peak_factor := 1.5
	var monopoly_factor := 1.25
	var monopoly_stages := 3
	var province_cap := 250
	var risk_step := 0.15             ## transito in meno per ogni punto di rischio lungo la rotta
	var risk_floor := 0.25            ## transito minimo rispetto a una rotta sicura
	var ai_rebel_stake := 1.8         ## IA: valore di una provincia ribelle su una rotta dove la fazione ha gia' una tappa
	var ai_rebel_route := 1.3         ## IA: valore di una provincia ribelle su una rotta qualsiasi aperta
	var always_open := true           ## 13/12/2026 (Federico): rotte di terra aperte per tutta la partita; gli anni danno solo l'apogeo
	var zoom_show := 0.3
	var zoom_full := 0.5
	var bands := RouteBands.Config.new()   ## predoni e pirati, sezioni [predoni] e [pirati] (18/12/2026)
	var pilgrims := PilgrimRoutes.Config.new()   ## vie di pellegrinaggio, sezione [pellegrinaggi] (18/12/2026)
	var requests := RouteRequests.Config.new()   ## carovanieri e fiducia dei mercanti, sezione [carovanieri] (18/12/2026)
	var continents := {}             ## per i test: regione -> continente (vuoto = data/mappa_mondo/continenti.cfg)
	var errors := PackedStringArray()

	func continent_of(region_id: String) -> String:
		if not continents.is_empty():
			return str(continents.get(SimUtil.norm(region_id), ""))
		return AiOverseas.continent_of(region_id)


## Regole e rotte da `path` (rotte.cfg), con il file delle rotte che vi e' indicato.
static func load_file(path: String = DEFAULT_PATH) -> Config:
	var r := Config.new()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		r.errors.append("Rotte commerciali non lette da %s" % path)
		return r
	r.transit_share = float(cfg.get_value("transito", "quota", r.transit_share))
	r.ocean_share = float(cfg.get_value("transito", "quota_oceanica", r.ocean_share))
	r.peak_factor = float(cfg.get_value("transito", "apogeo", r.peak_factor))
	r.monopoly_factor = float(cfg.get_value("transito", "monopolio", r.monopoly_factor))
	r.monopoly_stages = int(cfg.get_value("transito", "tappe_monopolio", r.monopoly_stages))
	r.province_cap = int(cfg.get_value("transito", "tetto_provincia", r.province_cap))
	r.risk_step = float(cfg.get_value("rischio", "per_punto", r.risk_step))
	r.risk_floor = float(cfg.get_value("rischio", "minimo", r.risk_floor))
	r.ai_rebel_stake = float(cfg.get_value("ia", "ribelli_su_rotta_propria", r.ai_rebel_stake))
	r.ai_rebel_route = float(cfg.get_value("ia", "ribelli_su_rotta", r.ai_rebel_route))
	r.always_open = bool(cfg.get_value("rotte", "sempre_aperte", r.always_open))
	r.zoom_show = float(cfg.get_value("mappa", "zoom_comparsa", r.zoom_show))
	r.zoom_full = float(cfg.get_value("mappa", "zoom_piena", r.zoom_full))
	r.bands = RouteBands.Config.parse(cfg)
	r.requests = RouteRequests.Config.parse(cfg)
	r.pilgrims = PilgrimRoutes.Config.parse(cfg)
	var file := str(cfg.get_value("rotte", "file", "res://data/mappa_mondo/rotte.json"))
	r.routes = parse_routes(FileAccess.get_file_as_string(file) if FileAccess.file_exists(file) else "")
	if r.routes.is_empty():
		r.errors.append("Nessuna rotta commerciale in %s" % file)
	return r


static func parse_routes(text: String) -> Array[Route]:
	var out: Array[Route] = []
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	if typeof(parsed) != TYPE_DICTIONARY:
		return out
	for d in (parsed as Dictionary).get("rotte", []):
		var rt := Route.new()
		rt.id = str(d.get("id", ""))
		rt.name_it = str(d.get("nome", rt.id))
		rt.name_en = str(d.get("nome_en", rt.name_it))
		rt.kind = str(d.get("tipo", "terra"))
		rt.year_from = int(d.get("da", 1000))
		rt.year_to = int(d.get("a", 1700))
		var peak: Array = d.get("apogeo", [0, 0])
		if peak.size() == 2:
			rt.peak = Vector2i(int(peak[0]), int(peak[1]))
		for g in d.get("merci", []):
			rt.goods.append(str(g))
		for reg in d.get("regioni", []):
			rt.regions.append(SimUtil.norm(str(reg)))
		rt.contact = d.get("contatto", [])
		rt.pilgrimage = str(d.get("pellegrinaggio", ""))
		for t in d.get("tratti", []):
			var pts := PackedVector2Array()
			for p in t.get("punti", []):
				pts.append(Vector2(float(p[0]), float(p[1])))
			var st := PackedInt32Array()
			for k in t.get("tappe", []):
				st.append(int(k))
			rt.pieces.append({"punti": pts, "tappe": st})
		if rt.id != "" and rt.regions.size() >= 2:
			out.append(rt)
	return out


## Rotte che valgono in questa partita: tutte le loro tappe esistono nella campagna (sulla mappa d'Europa nessuna).
static func routes_of(state: GameState) -> Array[Route]:
	var out: Array[Route] = []
	if state == null or state.rules == null:
		return out
	for rt in state.rules.routes.routes:
		var ok := true
		for reg in rt.regions:
			if state.province(reg) == null:
				ok = false
				break
		if ok:
			out.append(rt)
	return out


# --- contatti tra continenti -----------------------------------------------------------------------------------------


## Fazioni che non contano per i contatti: ribelli e, in modalita' Auror, gli Auror.
static func _counts(faction_id: String) -> bool:
	if faction_id == "" or faction_id == GameState.REBEL:
		return false
	return not (Scenario.auror and faction_id == AurorUnits.faction())


## Continente d'origine della fazione: quello della regione del capo all'inizio (PlaceLeader). "" se non si sa.
static func home_continent(state: GameState, faction_id: String) -> String:
	var cf := state.campaign.faction(faction_id)
	if cf == null or cf.leader_region == "":
		return ""
	return state.rules.routes.continent_of(cf.leader_region)


static func pair_key(a: String, b: String) -> String:
	return (a + "|" + b) if a < b else (b + "|" + a)


## Fine anno (e inizio partita): registra i contatti nuovi tra continenti in `state.continent_contacts` (coppia -> anno) e
## annuncia le rotte oceaniche che si aprono. Restituisce gli id delle rotte aperte ora.
static func update_contacts(state: GameState) -> PackedStringArray:
	var opened := PackedStringArray()
	var ocean: Array[Route] = []
	for rt in routes_of(state):
		if rt.is_ocean() and not state.trade_routes_opened.has(rt.id):
			ocean.append(rt)
	if ocean.is_empty():
		return opened
	var rr: Config = state.rules.routes
	var home := {}
	for f in state.factions:
		if _counts(f.id) and not state.provinces_of(f.id).is_empty():
			var c := home_continent(state, f.id)
			if c != "":
				home[f.id] = c
	var found := {}   # coppia -> [fazione, regione]
	for p in state.provinces:
		if not home.has(p.owner):
			continue
		var mine: String = home[p.owner]
		var here := rr.continent_of(p.id)
		if here != "" and here != mine:
			var k := pair_key(mine, here)
			if not found.has(k):
				found[k] = [p.owner, p.id]
		var region := state.campaign.region(p.id)
		if region == null:
			continue
		for n in region.neighbours:
			var q := state.province(n)
			if q == null or q.owner == p.owner or not home.has(q.owner):
				continue
			var theirs: String = home[q.owner]
			if theirs != mine:
				var k2 := pair_key(mine, theirs)
				if not found.has(k2):
					found[k2] = [p.owner, p.id]
	for k in found:
		if not state.continent_contacts.has(k):
			state.continent_contacts[k] = state.year
	for rt in ocean:
		var who: Array = []
		for a in rt.contact[0]:
			for b in rt.contact[1]:
				var k3 := pair_key(str(a), str(b))
				if state.continent_contacts.has(k3):
					who = found.get(k3, [])
		if who.is_empty() and not _contact_between(state, rt):
			continue
		state.trade_routes_opened[rt.id] = state.year
		opened.append(rt.id)
		var actor := str(who[0]) if who.size() == 2 else ""
		var place := str(who[1]) if who.size() == 2 else rt.regions[0]
		state.add_event(GameState.EV_TRADE_ROUTE, {
			"rotta": rt.id, "fazione": actor, "regione": place, "provincia": place,
			"testo": Lang.t("Si apre la %s: i popoli di due continenti si sono incontrati (%s a %s). Le navi collegano %s e %s.") % [
				rt.label(), SimUtil.faction_label(actor) if actor != "" else "?", WarProcessor.region_label(state, place),
				WarProcessor.region_label(state, rt.regions[0]), WarProcessor.region_label(state, rt.regions[-1])],
		})
	return opened


static func _contact_between(state: GameState, rt: Route) -> bool:
	for a in rt.contact[0]:
		for b in rt.contact[1]:
			if state.continent_contacts.has(pair_key(str(a), str(b))):
				return true
	return false


# --- stato delle rotte e transito -------------------------------------------------------------------------------------


## Vero se la rotta esiste quest'anno: anni storici per quelle di terra, contatto avvenuto per le oceaniche.
static func is_open(state: GameState, rt: Route) -> bool:
	if rt.is_ocean():
		return state.trade_routes_opened.has(rt.id)
	if state.rules != null and state.rules.routes.always_open:
		return true   # 13/12/2026: le rotte di terra non si chiudono piu' con gli anni storici (Variaghi, Champagne, Qhapaq Nan)
	return state.year >= rt.year_from and state.year <= rt.year_to


static func in_peak(state: GameState, rt: Route) -> bool:
	return rt.peak.x > 0 and state.year >= rt.peak.x and state.year <= rt.peak.y


## Punti di rischio della rotta, una voce per tappa: 1 se la tappa e' ribelle, senza padrone o contesa, piu' 1 se il suo
## padrone e' in guerra con quello della tappa successiva. Tutto 0 se la rotta e' chiusa.
static func risk_points(state: GameState, rt: Route) -> PackedInt32Array:
	var n := rt.regions.size()
	var out := PackedInt32Array()
	out.resize(n)
	if not is_open(state, rt):
		return out
	for i in n:
		out[i] = (1 if _stage_bad(state, rt, i) else 0) + (1 if _war_link(state, rt, i) else 0) + RouteBands.stage_risk(state, rt.regions[i])
	return out


## Tappe a rischio (per disegnarle): tappa ribelle o contesa, o in guerra con la tappa prima o dopo.
static func risky_stages(state: GameState, rt: Route) -> Array[bool]:
	var n := rt.regions.size()
	var out: Array[bool] = []
	out.resize(n)
	for i in n:
		out[i] = is_open(state, rt) and (_stage_bad(state, rt, i) or _war_link(state, rt, i) or (i > 0 and _war_link(state, rt, i - 1)))
	return out


static func _stage_bad(state: GameState, rt: Route, i: int) -> bool:
	var p := state.province(rt.regions[i])
	return p == null or p.owner == "" or p.owner == GameState.REBEL or Economy.is_contested(state, p)


## Vero se i padroni della tappa `i` e della successiva sono in guerra.
static func _war_link(state: GameState, rt: Route, i: int) -> bool:
	if i < 0 or i >= rt.regions.size() - 1:
		return false
	var p := state.province(rt.regions[i])
	var q := state.province(rt.regions[i + 1])
	if p == null or q == null or p.owner == "" or q.owner == "" or p.owner == q.owner:
		return false
	if p.owner == GameState.REBEL or q.owner == GameState.REBEL:
		return false   # la tappa ribelle conta gia' da sola
	return state.at_war(p.owner, q.owner)


## Fattore del transito per i rischi lungo la rotta: 1 - rischio_punto x punti, mai sotto rischio_minimo.
static func risk_factor(state: GameState, rt: Route) -> float:
	var total := 0
	for k in risk_points(state, rt):
		total += k
	var rr: Config = state.rules.routes
	return maxf(rr.risk_floor, 1.0 - rr.risk_step * float(total))


## Valore annuo della rotta: merci dei due capolinea x scala annua x fattore del commercio.
static func value_of(state: GameState, rt: Route) -> float:
	if rt.pilgrimage != "":
		return PilgrimRoutes.value_of(state, rt) * RouteRequests.detour_factor(state, rt.id)   # flusso dei pellegrini
	var total := 0.0
	for reg in [rt.regions[0], rt.regions[-1]]:
		var p := state.province(reg)
		var region := state.campaign.region(reg)
		if p == null or region == null:
			continue
		for g in Economy.goods_of(state, p, region).values():
			total += float(g)
	return total * state.rules.annual_scale * state.rules.trade_factor * RouteRequests.detour_factor(state, rt.id)


## Transito annuo della provincia (denari, prima di acume e tratti, come le altre voci del commercio): somma sulle rotte
## che la attraversano, fino al tetto. 0 senza edificio commerciale.
static func transit_of(state: GameState, province: ProvinceState, factor: float = 1.0) -> int:
	var total := 0.0
	for part in transit_parts(state, province):
		total += float(part["valore"])
	return mini(roundi(total * factor), state.rules.routes.province_cap)


## Transito della provincia rotta per rotta, prima del tetto: [{"rotta": Route, "valore": float}]. Vuoto senza edificio
## commerciale, senza padrone o per i ribelli.
static func transit_parts(state: GameState, province: ProvinceState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if province == null or province.owner == "" or province.owner == GameState.REBEL:
		return out
	var rules := state.rules
	var rr: Config = rules.routes
	if rr.routes.is_empty():
		return out
	var level := 0
	for family_id in rules.trade_families:
		level = maxi(level, province.level_of(family_id))
	for rt in routes_of(state):
		var idx := rt.regions.find(province.id)
		if idx < 0 or not is_open(state, rt):
			continue
		if rt.pilgrimage != "":
			# vie di pellegrinaggio (18/12/2026): ospizi della stessa fede o pedaggio, niente mercato richiesto
			var pshare := PilgrimRoutes.stage_share(state, province, rt)
			if pshare <= 0.0:
				continue
			var pv := value_of(state, rt) * pshare * RouteRequests.transit_factor(state, province.owner, rt.id)
			out.append({"rotta": rt, "valore": pv * risk_factor(state, rt)})
			continue
		if level <= 0:
			continue
		if rt.is_ocean():
			var region := state.campaign.region(province.id)
			if region == null or not region.has_port or province.level_of(rules.port_family) <= 0:
				continue
		var share := rr.ocean_share if rt.is_ocean() else rr.transit_share
		var v := value_of(state, rt) * share * rules.trade_multiplier(level)
		if in_peak(state, rt):
			v *= rr.peak_factor
		if _run_length(state, rt, idx) >= rr.monopoly_stages:
			v *= rr.monopoly_factor
		v *= RouteRequests.transit_factor(state, province.owner, rt.id)   # fiducia dei mercanti e scorte (18/12/2026)
		out.append({"rotta": rt, "valore": v * risk_factor(state, rt)})
	return out


## Rotte che attraversano la regione, per la scheda della provincia: [{"rotta" (id), "nome", "tipo", "stato" (attiva, apogeo,
## a rischio, chiusa, da aprire), "tappa", "tappe", "da", "a" (nomi dei capolinea), "anni", "rischio" (percentuale persa),
## "transito" (denari l'anno al proprietario, prima del tetto), "nota" (perche' non rende, "" se rende)}].
static func province_lines(state: GameState, province: ProvinceState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if province == null:
		return out
	var parts := {}
	for part in transit_parts(state, province):
		parts[(part["rotta"] as Route).id] = float(part["valore"])
	var has_trade := false
	for family_id in state.rules.trade_families:
		has_trade = has_trade or province.level_of(family_id) > 0
	for rt in routes_of(state):
		var idx := rt.regions.find(province.id)
		if idx < 0:
			continue
		var status := "chiusa"
		var risk := 0
		if is_open(state, rt):
			status = "apogeo" if in_peak(state, rt) else "attiva"
			risk = roundi((1.0 - risk_factor(state, rt)) * 100.0)
			if risk > 0:
				status = "a rischio"
		elif rt.is_ocean():
			status = "da aprire"
		var note := ""
		if not is_open(state, rt):
			note = Lang.t("si apre al contatto tra i due continenti") if rt.is_ocean() else Lang.t("attiva dal %d al %d") % [rt.year_from, rt.year_to]
		elif province.owner == "" or province.owner == GameState.REBEL:
			note = Lang.t("in mano ai ribelli: niente transito e la rotta e' piu' rischiosa")
		elif rt.pilgrimage != "" and not parts.has(rt.id):
			note = Lang.t("serve un edificio religioso della fede dei pellegrini (ospizio)")
		elif not has_trade and rt.pilgrimage == "":
			note = Lang.t("serve un edificio commerciale per incassare il transito")
		elif not parts.has(rt.id):
			note = Lang.t("serve il porto per la rotta oceanica")
		out.append({"rotta": rt.id, "nome": rt.label(), "tipo": rt.kind, "stato": status, "tappa": idx + 1, "tappe": rt.regions.size(),
			"da": WarProcessor.region_label(state, rt.regions[0]), "a": WarProcessor.region_label(state, rt.regions[-1]),
			"anni": "%d-%d" % [rt.year_from, rt.year_to] if not rt.is_ocean() else "", "rischio": risk,
			"transito": roundi(float(parts.get(rt.id, 0.0))), "nota": note})
	return out


## IA (13/12/2026, Federico: «per gli imperi e' prioritario liberare dai ribelli le regioni attraversate dalle rotte»):
## moltiplicatore del valore di una provincia bersaglio. Ribelle (o senza padrone) su una rotta aperta: `ai_rebel_stake` se
## la fazione ha gia' una tappa di quella rotta, altrimenti `ai_rebel_route`; 1 negli altri casi.
static func ai_target_factor(state: GameState, faction_id: String, region_id: String) -> float:
	var p := state.province(region_id)
	if p == null or (p.owner != "" and p.owner != GameState.REBEL):
		return 1.0
	var rr: Config = state.rules.routes
	var best := 1.0
	for rt in routes_of(state):
		if not rt.regions.has(region_id) or not is_open(state, rt):
			continue
		var stake := false
		for reg in rt.regions:
			var q := state.province(reg)
			if q != null and q.owner == faction_id:
				stake = true
				break
		best = maxf(best, rr.ai_rebel_stake if stake else rr.ai_rebel_route)
	return best


## Tappe di fila della stessa fazione attorno alla tappa `idx` (compresa).
static func _run_length(state: GameState, rt: Route, idx: int) -> int:
	var owner := state.province(rt.regions[idx]).owner
	var n := 1
	var i := idx - 1
	while i >= 0 and state.province(rt.regions[i]).owner == owner:
		n += 1
		i -= 1
	i = idx + 1
	while i < rt.regions.size() and state.province(rt.regions[i]).owner == owner:
		n += 1
		i += 1
	return n


## Righe per la finestra Economia e le schede: [{"rotta", "nome", "tappe_proprie", "tappe", "stato", "rischio" (percentuale
## di transito persa), "transito"}] per le rotte che toccano le province della fazione.
static func faction_lines(state: GameState, faction_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rt in routes_of(state):
		var mine := 0
		var transit := 0
		for reg in rt.regions:
			var p := state.province(reg)
			if p != null and p.owner == faction_id:
				mine += 1
		if mine == 0:
			continue
		var status := "chiusa"
		var risk := 0
		if is_open(state, rt):
			status = "apogeo" if in_peak(state, rt) else "attiva"
			risk = roundi((1.0 - risk_factor(state, rt)) * 100.0)
			if risk > 0:
				status = "a rischio"
		for reg in rt.regions:
			var p := state.province(reg)
			if p != null and p.owner == faction_id:
				transit += transit_of(state, p)
		var pacts: Array = []
		for p in state.route_pacts:
			if str(p["rotta"]) == rt.id and str(p["fazione"]) == SimUtil.norm(faction_id):
				pacts.append({"tipo": str(p["tipo"]), "fino_a": int(p["fino_a"])})
		out.append({"rotta": rt.id, "nome": rt.label(), "tappe_proprie": mine, "tappe": rt.regions.size(),
			"stato": status, "rischio": risk, "transito": transit,
			"fiducia": RouteRequests.trust(state, faction_id, rt.id), "patti": pacts, "pellegrinaggio": rt.pilgrimage})
	return out
