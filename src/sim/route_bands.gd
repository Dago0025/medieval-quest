class_name RouteBands
extends RefCounted
## Predoni e pirati (richiesta di Federico del 18/12/2026, doc di progetto specifiche/rotte_vive_pellegrinaggi_nomi.md §1):
## sono forze dei ribelli, ma con un compito proprio. Le **bande di predoni** nascono sulle tappe delle rotte di terra, piu'
## spesso dove la rotta e' gia' a rischio, nel deserto e nella steppa e accanto alle province ribelli; le **flotte dei
## pirati** (ogni flotta ribelle e' «pirati») nascono nei mari con molti porti e poche flotte.
##
## Una banda e' un esercito ribelle iscritto in `GameState.bands` (id esercito -> {"tipo", "rotta", "bottino", "anno",
## "crescita"}): non assedia castelli, non conquista province, non rende la provincia «contesa» e l'IA dei ribelli non la
## usa per le razzie; vale `rischio` punti di rischio in piu' sulla sua tappa (TradeRoutes.risk_points). Ogni anno saccheggia
## (`saccheggio` del valore della rotta, i pirati `bottino_porto` dal tesoro dei padroni dei porti vicini) e accumula il
## bottino; ogni `anni_crescita` anni senza essere battuta cresce di una pila e la banda di predoni puo' passare alla tappa
## vicina. Chi la sconfigge in battaglia incassa il bottino. Se la sua provincia passa ai ribelli, la banda si scioglie
## nella guarnigione ribelle.
##
## Regole in data/regole/rotte.cfg [predoni] e [pirati] (Config, letta da TradeRoutes.load_file), PROVVISORIE. Sorteggi con
## un generatore proprio (seme della partita e anno), per non spostare i numeri casuali del resto del turno.

const RAIDERS := "predoni"
const PIRATES := "pirati"


class Config:
	var raiders_on := false            ## spento con Rules.new(): i mondi di prova restano quieti
	var pirates_on := false
	var grace_years := 10              ## anni iniziali senza nuove bande
	var raider_chance := 0.04          ## per tappa e anno
	var raider_risk_factor := 0.5      ## probabilita' x (1 + fattore x punti di rischio della tappa)
	var wild_routes := PackedStringArray(["via_seta", "transahariana", "via_incenso"])
	var wild_factor := 1.5
	var rebel_near_factor := 1.5       ## una provincia ribelle confina con la tappa
	var guarded_factor := 0.5          ## il padrone ha un esercito sulla tappa
	var castle_step := 0.08            ## probabilita' x (1 - passo x livello del castello)
	var raiders_per_route := 3
	var raider_stacks := 2
	var raider_stacks_max := 6
	var raider_men_share := 0.6        ## uomini di una pila nuova rispetto all'organico pieno
	var risk := 1                      ## punti di rischio in piu' sulla tappa (la banda vale 1 + questi)
	var plunder := 0.2                 ## bottino annuo: quota del valore della rotta
	var pirate_chance := 0.03          ## per zona di mare con almeno `pirate_ports` porti e anno
	var pirate_ports := 2
	var pirates_max := 6
	var pirate_ships := 2
	var pirate_ships_max := 5
	var pirate_take := 40              ## denari tolti ogni anno al padrone di ogni porto vicino
	var pirate_life := 20              ## anni dopo i quali una flotta di pirati si disperde da sola
	var grow_years := 2

	static func parse(cfg: ConfigFile) -> Config:
		var c := Config.new()
		c.raiders_on = bool(cfg.get_value("predoni", "attiva", false))
		c.grace_years = int(cfg.get_value("predoni", "anni_tregua_iniziale", c.grace_years))
		c.raider_chance = float(cfg.get_value("predoni", "probabilita", c.raider_chance))
		c.raider_risk_factor = float(cfg.get_value("predoni", "fattore_rischio", c.raider_risk_factor))
		c.wild_routes = PackedStringArray(cfg.get_value("predoni", "rotte_selvagge", Array(c.wild_routes)))
		c.wild_factor = float(cfg.get_value("predoni", "fattore_selvaggio", c.wild_factor))
		c.rebel_near_factor = float(cfg.get_value("predoni", "fattore_ribelli_vicini", c.rebel_near_factor))
		c.guarded_factor = float(cfg.get_value("predoni", "fattore_presidio", c.guarded_factor))
		c.castle_step = float(cfg.get_value("predoni", "passo_castello", c.castle_step))
		c.raiders_per_route = int(cfg.get_value("predoni", "massimo_per_rotta", c.raiders_per_route))
		c.raider_stacks = int(cfg.get_value("predoni", "pile_iniziali", c.raider_stacks))
		c.raider_stacks_max = int(cfg.get_value("predoni", "pile_massime", c.raider_stacks_max))
		c.raider_men_share = float(cfg.get_value("predoni", "quota_uomini", c.raider_men_share))
		c.risk = int(cfg.get_value("predoni", "rischio", c.risk))
		c.plunder = float(cfg.get_value("predoni", "saccheggio", c.plunder))
		c.grow_years = int(cfg.get_value("predoni", "anni_crescita", c.grow_years))
		c.pirates_on = bool(cfg.get_value("pirati", "attiva", false))
		c.pirate_chance = float(cfg.get_value("pirati", "probabilita", c.pirate_chance))
		c.pirate_ports = int(cfg.get_value("pirati", "porti_minimi", c.pirate_ports))
		c.pirates_max = int(cfg.get_value("pirati", "massimo", c.pirates_max))
		c.pirate_ships = int(cfg.get_value("pirati", "navi_iniziali", c.pirate_ships))
		c.pirate_ships_max = int(cfg.get_value("pirati", "navi_massime", c.pirate_ships_max))
		c.pirate_take = int(cfg.get_value("pirati", "bottino_porto", c.pirate_take))
		c.pirate_life = int(cfg.get_value("pirati", "anni_vita", c.pirate_life))
		return c


# --- domande ---------------------------------------------------------------------------------------------------------


static func cfg(state: GameState) -> Config:
	return state.rules.routes.bands


## Vero se l'esercito e' una banda di predoni o una flotta di pirati iscritta.
static func is_band(state: GameState, a: Army) -> bool:
	return state != null and a != null and state.bands.has(str(a.id))


## Vero per le bande di predoni (eserciti di terra).
static func is_raider(state: GameState, a: Army) -> bool:
	return is_band(state, a) and not a.is_fleet


## Pirati: ogni flotta dei ribelli.
static func is_pirate(a: Army) -> bool:
	return a != null and a.is_fleet and a.faction == GameState.REBEL


static func info(state: GameState, a: Army) -> Dictionary:
	return state.bands.get(str(a.id), {}) if a != null else {}


## Bande di predoni nella regione.
static func raiders_in(state: GameState, region_id: String) -> Array[Army]:
	var out: Array[Army] = []
	for a in state.armies_in(region_id):
		if is_raider(state, a) and not a.stacks.is_empty():
			out.append(a)
	return out


## Punti di rischio in piu' di una tappa per le bande che ci stanno (TradeRoutes.risk_points).
static func stage_risk(state: GameState, region_id: String) -> int:
	if state.bands.is_empty():
		return 0
	var n := raiders_in(state, region_id).size()
	return 0 if n == 0 else 1 + cfg(state).risk


# --- passo annuale ---------------------------------------------------------------------------------------------------


## Fine anno, dopo la leva dei ribelli: bottino a chi ha battuto una banda, saccheggi, crescita, bande nuove.
static func process_year(state: GameState) -> void:
	_settle(state)
	var c := cfg(state)
	if not c.raiders_on and not c.pirates_on and state.bands.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d|%d|bande" % [state.seed_value, state.year])
	_plunder(state)
	_grow(state, rng)
	if state.year >= state.campaign.start_year + c.grace_years:
		if c.raiders_on:
			_spawn_raiders(state, rng)
		if c.pirates_on:
			_spawn_pirates(state, rng)


## Bande sparite: se una battaglia di quest'anno le ha distrutte, il vincitore prende il bottino. Una banda finita in una
## provincia ribelle entra nella guarnigione.
static func _settle(state: GameState) -> void:
	for key in state.bands.keys():
		var a := state.army(int(key))
		var b: Dictionary = state.bands[key]
		if a != null and not a.stacks.is_empty():
			if not a.is_fleet:
				var p := state.province(a.region)
				if p != null and p.owner == GameState.REBEL:
					state.bands.erase(key)
			continue
		state.bands.erase(key)
		var winner := _winner_against(state, int(key))
		var loot := int(b.get("bottino", 0))
		if winner == "" or winner == GameState.REBEL:
			continue
		var f := state.faction(winner)
		if f == null:
			continue
		f.treasury += loot
		var pirates := str(b.get("tipo", "")) == PIRATES
		state.add_event(GameState.EV_BAND_DEFEATED, {"fazione": winner, "regione": str(b.get("regione", "")), "tipo_banda": str(b.get("tipo", "")), "banda": str(key),
			"bottino": loot, "rotta": str(b.get("rotta", "")),
			"testo": (Lang.t("%s sconfigge i pirati e recupera un bottino di %d denari.") if pirates
				else Lang.t("%s sconfigge una banda di predoni e recupera un bottino di %d denari.")) % [SimUtil.faction_label(winner), loot]})


static func _winner_against(state: GameState, army_id: int) -> String:
	for e in state.events:
		if str(e.get("tipo", "")) != GameState.EV_BATTLE:
			continue
		if (e.get("eserciti_attaccanti", []) as Array).has(army_id) or (e.get("eserciti_difensori", []) as Array).has(army_id):
			return str(e.get("vincitore", ""))
	return ""


static func _plunder(state: GameState) -> void:
	var c := cfg(state)
	var routes := {}
	for rt in TradeRoutes.routes_of(state):
		routes[rt.id] = rt
	for key in state.bands.keys():
		var a := state.army(int(key))
		var b: Dictionary = state.bands[key]
		if a == null:
			continue
		var take := 0
		var victims := PackedStringArray()
		if a.is_fleet:
			for owner in _port_owners(state, a.region):
				var f := state.faction(owner)
				if f == null:
					continue
				var t := mini(c.pirate_take, maxi(0, f.treasury))
				f.treasury -= t
				take += t
				victims.append(owner)
		else:
			var rt: TradeRoutes.Route = routes.get(str(b.get("rotta", "")))
			if rt != null and TradeRoutes.is_open(state, rt):
				take = roundi(TradeRoutes.value_of(state, rt) * c.plunder)
				for reg in rt.regions:
					var p := state.province(reg)
					if p != null and p.owner != GameState.REBEL and p.owner != "" and not victims.has(p.owner):
						victims.append(p.owner)
		if take <= 0:
			continue
		b["bottino"] = int(b.get("bottino", 0)) + take
		b["regione"] = a.region
		var text := (Lang.t("I pirati di %s depredano le navi dei porti vicini (%d denari).") if a.is_fleet
			else Lang.t("Una banda di predoni assale le carovane a %s (%d denari di bottino).")) % [WarProcessor.region_label(state, a.region), take]
		state.add_event(GameState.EV_PIRATE_RAID if a.is_fleet else GameState.EV_CARAVAN_RAIDED, {"fazione": GameState.REBEL,
			"regione": a.region, "vittime": Array(victims), "bottino": take, "rotta": str(b.get("rotta", "")), "testo": text})


## Fazioni (non ribelli) con un porto sulle coste della zona di mare.
static func _port_owners(state: GameState, sea_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	var sea := state.campaign.region(sea_id)
	if sea == null:
		return out
	for n in sea.neighbours:
		var land := state.campaign.region(n)
		var p := state.province(n)
		if land == null or p == null or land.is_sea or not land.has_port:
			continue
		if p.owner != "" and p.owner != GameState.REBEL and not out.has(p.owner):
			out.append(p.owner)
	return out


static func _grow(state: GameState, rng: RandomNumberGenerator) -> void:
	var c := cfg(state)
	for key in state.bands.keys():
		var a := state.army(int(key))
		var b: Dictionary = state.bands[key]
		if a == null:
			continue
		if a.is_fleet and c.pirate_life > 0 and state.year - int(b.get("anno", state.year)) >= c.pirate_life:
			# 18/12/2026: le IA cacciano poco i pirati; dopo `anni_vita` anni la flotta si disperde da sola
			state.bands.erase(key)
			state.add_event(GameState.EV_BAND_DEFEATED, {"fazione": "", "regione": a.region, "tipo_banda": PIRATES, "banda": str(key), "bottino": 0,
				"testo": Lang.t("I pirati di %s si disperdono.") % WarProcessor.region_label(state, a.region)})
			state.remove_army(a)
			continue
		if state.year - int(b.get("crescita", b.get("anno", state.year))) < c.grow_years:
			continue
		b["crescita"] = state.year
		var cap := c.pirate_ships_max if a.is_fleet else c.raider_stacks_max
		if a.stacks.size() < cap:
			_add_stacks(state, a, 1)
		if not a.is_fleet and rng.randf() < 0.5:
			_drift(state, a, str(b.get("rotta", "")))


## La banda passa a una tappa vicina della sua rotta (non ribelle e senza altre bande).
static func _drift(state: GameState, a: Army, route_id: String) -> void:
	for rt in TradeRoutes.routes_of(state):
		if rt.id != route_id:
			continue
		var i := rt.regions.find(a.region)
		for j in [i + 1, i - 1]:
			if j < 0 or j >= rt.regions.size():
				continue
			var p := state.province(rt.regions[j])
			if p == null or p.owner == GameState.REBEL or not raiders_in(state, p.id).is_empty():
				continue
			a.region = p.id
			a.map_spot = Vector2.INF
			a.map_spot_region = ""
			return


static func _spawn_raiders(state: GameState, rng: RandomNumberGenerator) -> void:
	var c := cfg(state)
	for rt in TradeRoutes.routes_of(state):
		if rt.is_ocean() or not TradeRoutes.is_open(state, rt):
			continue
		var on_route := 0
		for key in state.bands:
			if str((state.bands[key] as Dictionary).get("rotta", "")) == rt.id:
				on_route += 1
		if on_route >= c.raiders_per_route:
			continue
		var risk := TradeRoutes.risk_points(state, rt)
		for i in rt.regions.size():
			var p := state.province(rt.regions[i])
			if p == null or p.owner == "" or p.owner == GameState.REBEL or not raiders_in(state, p.id).is_empty():
				continue
			if rng.randf() < raider_chance(state, rt, i, risk[i]):
				spawn_raiders(state, rt.id, p.id)
				break   # al massimo una banda nuova per rotta all'anno


## Probabilita' che una banda nasca sulla tappa `i` della rotta quest'anno.
static func raider_chance(state: GameState, rt: TradeRoutes.Route, i: int, risk_points: int) -> float:
	var c := cfg(state)
	var p := state.province(rt.regions[i])
	var region := state.campaign.region(rt.regions[i])
	if p == null or region == null:
		return 0.0
	var chance := c.raider_chance * (1.0 + c.raider_risk_factor * float(risk_points))
	if c.wild_routes.has(rt.id):
		chance *= c.wild_factor
	for n in region.neighbours:
		var q := state.province(n)
		if q != null and q.owner == GameState.REBEL:
			chance *= c.rebel_near_factor
			break
	for a in state.armies_in(p.id):
		if a.faction == p.owner and not a.is_fleet and not a.stacks.is_empty():
			chance *= c.guarded_factor
			break
	chance *= maxf(0.0, 1.0 - c.castle_step * float(Combat.castle_level(state, p.id)))
	return clampf(chance, 0.0, 1.0)


## Crea una banda di predoni sulla tappa (truppe della cultura della regione, come la leva dei ribelli). Restituisce l'esercito.
static func spawn_raiders(state: GameState, route_id: String, region_id: String) -> Army:
	var a := state.create_army(GameState.REBEL, region_id, false)
	state.bands[str(a.id)] = {"tipo": RAIDERS, "rotta": route_id, "bottino": 0, "anno": state.year, "crescita": state.year, "regione": region_id}
	_add_stacks(state, a, cfg(state).raider_stacks)
	if a.stacks.is_empty():
		state.bands.erase(str(a.id))
		state.remove_army(a)
		return null
	state.add_event(GameState.EV_RAIDERS_APPEAR, {"fazione": GameState.REBEL, "regione": region_id, "rotta": route_id,
		"padrone": state.province(region_id).owner if state.province(region_id) != null else "",
		"testo": Lang.t("Una banda di predoni infesta %s, sulla %s.") % [WarProcessor.region_label(state, region_id), _route_label(state, route_id)]})
	return a


static func _spawn_pirates(state: GameState, rng: RandomNumberGenerator) -> void:
	var c := cfg(state)
	var count := 0
	for a in state.armies:
		if is_pirate(a) and not a.stacks.is_empty():
			count += 1
	if count >= c.pirates_max:
		return
	for sea in state.campaign.sea_regions():
		if _ports_on(state, sea.id) < c.pirate_ports:
			continue
		var busy := false
		for a in state.armies_in(sea.id):
			if a.is_fleet and not a.stacks.is_empty():
				busy = true
				break
		if busy:
			continue
		if rng.randf() < c.pirate_chance:
			spawn_pirates(state, sea.id)
			return   # una flotta nuova all'anno


static func _ports_on(state: GameState, sea_id: String) -> int:
	var n := 0
	var sea := state.campaign.region(sea_id)
	if sea == null:
		return 0
	for r in sea.neighbours:
		var land := state.campaign.region(r)
		var p := state.province(r)
		if land != null and not land.is_sea and land.has_port and p != null and p.owner != "" and p.owner != GameState.REBEL:
			n += 1
	return n


## Crea una flotta di pirati nella zona di mare. Restituisce la flotta.
static func spawn_pirates(state: GameState, sea_id: String) -> Army:
	var a := state.create_army(GameState.REBEL, sea_id, true)
	state.bands[str(a.id)] = {"tipo": PIRATES, "rotta": "", "bottino": 0, "anno": state.year, "crescita": state.year, "regione": sea_id}
	_add_stacks(state, a, cfg(state).pirate_ships)
	if a.stacks.is_empty():
		state.bands.erase(str(a.id))
		state.remove_army(a)
		return null
	state.add_event(GameState.EV_PIRATES_APPEAR, {"fazione": GameState.REBEL, "regione": sea_id, "vittime": Array(_port_owners(state, sea_id)),
		"testo": Lang.t("I pirati infestano %s.") % WarProcessor.region_label(state, sea_id)})
	return a


static func _add_stacks(state: GameState, a: Army, n: int) -> void:
	var units: Array[UnitType] = []
	if a.is_fleet:
		var ship := pirate_ship(state)
		if ship != null:
			units.append(ship)
	else:
		var region := state.campaign.region(a.region)
		if region != null:
			units = RebelForces.units_for(state, region)
	if units.is_empty():
		return
	for k in n:
		var u: UnitType = units[(a.stacks.size() + k) % units.size()]
		var men := u.men if a.is_fleet else maxi(1, roundi(float(u.men) * cfg(state).raider_men_share))
		a.stacks.append(state.new_stack(GameState.REBEL, u.id, men))


## Nave dei pirati: la piu' economica disponibile nell'epoca.
static func pirate_ship(state: GameState) -> UnitType:
	var best: UnitType = null
	for u in state.units.ships():
		if u.men <= 0 or not u.available_in_period(state.era):
			continue
		if best == null or u.cost < best.cost or (u.cost == best.cost and u.index < best.index):
			best = u
	return best


static func _route_label(state: GameState, route_id: String) -> String:
	for rt in TradeRoutes.routes_of(state):
		if rt.id == route_id:
			return rt.label()
	return route_id
