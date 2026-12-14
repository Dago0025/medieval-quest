class_name AiOverseas
extends RefCounted
## Espansione oltremare dell'IA (richiesta di Federico del 10/12/2026: «gli europei restano incastrati nei loro territori, pochi
## producono flotte e si espandono su altri continenti»; «sicuramente portoghesi, spagnoli, genovesi e inglesi»).
## Le fazioni di `[oltremare] fazioni` (dall'anno `anno_inizio`) e di `fazioni_secondarie` (da `anno_inizio_secondarie`) cercano
## una provincia costiera «d'oltremare» (a piu' di `distanza_minima` passi di terra da ogni provincia propria) che si puo'
## attaccare, preferendo i ribelli; ci arrivano con un ponte di navi (una flotta propria in ogni zona della rotta, come vuole la
## regola dei trasporti, oceani compresi: ADR-081/084), costruendo le navi che mancano nei porti e radunando un corpo di
## spedizione nel porto di partenza (precedenza nel reclutamento come la raccolta delle campagne); quando il ponte e' pronto e la
## forza basta sbarcano. Il bersaglio resta in `FactionState.ai_overseas` (salvato, la simulazione non lo legge) finche' e' valido
## o per `anni_bersaglio` anni. Tutto con i comandi pubblici di `GameCommands`, come il giocatore (ADR-012). Valori PROVVISORI
## in `data/regole/ia.cfg [oltremare]`, con la frenata delle fazioni dei continenti nuovi (`fattore_soglia_mondo`,
## `fattore_aggressione_mondo`, applicata in `AiPlan.create`).


## Peso della fazione per l'oltremare quest'anno: 2 principali, 1 secondarie, 0 nessuno o non ancora.
static func tier(rules: AiRules, faction_id: String, year: int) -> int:
	var o := rules.overseas
	if not bool(o.get("attiva", true)):
		return 0
	var fid := SimUtil.norm(faction_id)
	if _ids(str(o.get("fazioni", ""))).has(fid) and year >= int(o.get("anno_inizio", 0)):
		return 2
	if _ids(str(o.get("fazioni_secondarie", ""))).has(fid) and year >= int(o.get("anno_inizio_secondarie", 0)):
		return 1
	return 0


## Vero se la fazione e' una delle fazioni dei continenti nuovi (data/fazioni_mondo.cfg): frenata da `fattore_*_mondo`.
static func is_new_world(faction_id: String) -> bool:
	return WorldFactions.model_of(faction_id) != ""


## Solo sulla mappa del mondo (con gli oceani): sulla mappa d'Europa l'equilibrio resta quello di prima.
static func world_map(state: GameState) -> bool:
	return state.campaign != null and GameCommands.map_has_oceans(state)


const CONTINENTS_FILE := "res://data/mappa_mondo/continenti.cfg"
static var _continents := {}
static var _continents_ready := false


## Continente della regione di terra (data/mappa_mondo/continenti.cfg: europa, africa, asia, siberia, americhe, oceania; "" se
## manca, per esempio Atlantide): con `continenti_bersaglio` i bersagli d'oltremare stanno su quei continenti.
static func continent_of(region_id: String) -> String:
	if not _continents_ready:
		_continents_ready = true
		var cfg := ConfigFile.new()
		if cfg.load(CONTINENTS_FILE) == OK and cfg.has_section("continenti"):
			for key in cfg.get_section_keys("continenti"):
				_continents[str(key).to_upper()] = str(cfg.get_value("continenti", key, "")).to_lower()
	return str(_continents.get(SimUtil.norm(region_id), ""))


static func _ids(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for part in text.replace(",", " ").split(" ", false):
		out.append(part.strip_edges().to_upper())
	return out


static func plan(p: AiPlan) -> void:
	var state := p.state
	if not world_map(state) or p.target_level <= 0 or (tier(p.rules, p.id, state.year) == 0 and not p.flag("isolata")):
		return   # 13/12/2026: anche le fazioni chiuse dal mare (AiPlan.cut_off_by_sea), qualunque sia la lista
	if p.profile == "DESPERATE_DEFENCE" or p.profile == "POVERTY_STRICKEN":
		return
	var o := p.rules.overseas
	_ensure_ports(p)
	var goal := _current(p)
	if goal.is_empty():
		goal = _choose(p)
		p.faction.ai_overseas = goal
	if goal.is_empty():
		return
	var route := PackedStringArray(goal["rotta"])
	var missing := _staff(p, route)
	var thin := _reinforce(p, route)
	if missing > 0 or thin > 0:
		_build_ships(p, str(goal["porto"]), missing + thin)
	_gather(p, goal)
	if missing <= 1:
		_recruit(p, goal)   # prima il ponte di navi, poi le reclute nel porto (si contendono la coda)
	if p.ctx.keep_log:
		p.ctx.log.append("%d %s oltremare: stato %s, zone scoperte %d, navi mancanti %d, forza al porto %.0f su %.0f" % [state.year, p.id,
			str(goal["bersaglio"]), missing, thin, _port_force(p, str(goal["porto"])), need_for(p, str(goal["bersaglio"]))])
	if missing == 0:
		_launch(p, goal)


# --- bersaglio --------------------------------------------------------------------------------------------------------


## Bersaglio salvato se ancora valido (attaccabile, non nostro, dentro gli anni), altrimenti {} (e lo dimentica).
static func _current(p: AiPlan) -> Dictionary:
	var g: Dictionary = p.faction.ai_overseas
	if g.is_empty():
		return {}
	var target := str(g.get("bersaglio", ""))
	var port := str(g.get("porto", ""))
	var o := p.rules.overseas
	var owner_id := p.ctx.owner_of(target)
	var ok := owner_id != "" and owner_id != p.id and p.ctx.owner_of(port) == p.id
	ok = ok and p.state.year - int(g.get("dal", p.state.year)) <= int(o.get("anni_bersaglio", 25))
	ok = ok and GameCommands.embark_problem(p.state, p.id, port) == ""
	if ok:
		var kind := AiPolicy.attackable(p, owner_id)
		ok = kind != "" and kind != AiPolicy.KIND_BETRAYAL
	if ok:
		for z in g.get("rotta", []):
			if _hostile_sea(p, str(z)):
				ok = false   # nemici o corsari sulla rotta: se ne cerca un'altra (le navi mandate una alla volta affondavano)
				break
	if not ok:
		p.faction.ai_overseas = {}
		return {}
	return g


## Sceglie il bersaglio: ricerca in ampiezza sulle zone di mare (profondita' entro quella delle navi che la fazione ha o puo'
## costruire) da tutti i propri porti costruiti, fino a `rotta_max` zone; per ogni provincia costiera d'oltremare attaccabile
## punteggio = (rendita + 100) / (difensori + 50) x `peso_ribelli` (ribelli) / (1 + zone della rotta / 4). {} se nessuna.
static func _choose(p: AiPlan) -> Dictionary:
	var state := p.state
	var ctx := p.ctx
	var o := p.rules.overseas
	var max_depth := _reach_depth(p)
	var max_route := int(o.get("rotta_max", 9))
	var near := _land_near(p, int(o.get("distanza_minima", 2)))
	var wanted := str(o.get("continenti_bersaglio", "")).to_lower().replace(",", " ").split(" ", false)
	# oceani (10/12/2026): solo dopo l'evento delle traversate e con navi d'altura, come per ogni flotta (Combat.ocean_problem)
	var oceans_ok := Combat.ocean_open(state) and max_depth >= state.rules.combat.ocean_range
	var rolls := {}
	var parent := {}
	var source := {}
	var dist := {}
	var queue := PackedStringArray()
	for prov in p.provinces:
		if GameCommands.embark_problem(state, p.id, prov.id) != "" or state.is_besieged(prov.id):
			continue
		for z in ctx.sea_neighbours.get(prov.id, PackedStringArray()):
			# anche la prima zona accanto al porto rispetta gli oceani (14/12/2026: i Maya dal porto di Groenlandia, sul mar di
			# Groenlandia, puntavano all'Egitto nel 1179)
			if parent.has(z) or Combat.sea_depth(state.campaign, z) > max_depth or not sea_open(state, z, oceans_ok):
				continue
			parent[z] = ""
			source[z] = prov.id
			dist[z] = 1
			queue.append(z)
	var best := {}
	var best_score := 0.0
	var seen_targets := {}
	var head := 0
	while head < queue.size():
		var zone_id := queue[head]
		head += 1
		var zone := state.campaign.region(zone_id)
		if zone == null:
			continue
		for n in zone.neighbours:
			var r := state.campaign.region(n)
			if r == null:
				continue
			if r.is_sea:
				if not parent.has(n) and int(dist[zone_id]) < max_route and Combat.sea_depth(state.campaign, n) <= max_depth and not _hostile_sea(p, n) and sea_open(state, n, oceans_ok):
					parent[n] = zone_id
					source[n] = source[zone_id]
					dist[n] = int(dist[zone_id]) + 1
					queue.append(n)
				continue
			if near.has(n) or seen_targets.has(n) or (not wanted.is_empty() and not wanted.has(continent_of(n))):
				continue
			seen_targets[n] = true
			var owner_id := ctx.owner_of(n)
			if owner_id == "" or owner_id == p.id:
				continue
			var kind := AiPolicy.attackable(p, owner_id)
			if kind == "" or kind == AiPolicy.KIND_BETRAYAL:
				continue
			if kind == AiPolicy.KIND_NEUTRAL:
				# contro un neutrale (anche i prudenti, con la loro soglia piu' alta) una volta l'anno con la loro aggressione
				if not rolls.has(owner_id):
					rolls[owner_id] = p.rng.randf() < p.aggression
				if not bool(rolls[owner_id]):
					continue
			var defence := float(AiForce.defenders(ctx, n, p.id)["totale"])
			var score := (float(r.income) + 100.0) / (defence + 50.0) / (1.0 + float(dist[zone_id]) / 4.0)
			if kind == AiPolicy.KIND_REBEL:
				score *= float(o.get("peso_ribelli", 1.5))
			if score > best_score:
				best_score = score
				var route := PackedStringArray()
				var step := zone_id
				while step != "":
					route.insert(0, step)
					step = str(parent[step])
				best = {"bersaglio": n, "porto": str(source[zone_id]), "rotta": Array(route), "dal": state.year}
	return best


## Vero se la rotta puo' passare per la zona: i mari sempre, gli oceani solo con `oceans_ok` (evento delle traversate e navi
## d'altura, come Combat.ocean_problem per le flotte).
static func sea_open(state: GameState, zone_id: String, oceans_ok: bool) -> bool:
	return oceans_ok or not GameCommands.is_ocean(state, zone_id)


static func _path_hostile(p: AiPlan, path: PackedStringArray) -> bool:
	for z in path:
		if _hostile_sea(p, z):
			return true
	return false


## Vero se nella zona ci sono flotte di una fazione in guerra o dei ribelli (corsari): la rotta del ponte la evita.
static func _hostile_sea(p: AiPlan, zone: String) -> bool:
	for item in p.ctx.fleets_at(zone):
		var a: Army = item
		if a.stacks.is_empty() or a.faction == p.id:
			continue
		if a.faction == GameState.REBEL or p.state.at_war(p.id, a.faction):
			return true
	return false


## Province di terra entro `steps` passi di terra dalle proprie (proprie comprese): non sono «oltremare».
static func _land_near(p: AiPlan, steps: int) -> Dictionary:
	var seen := {}
	var frontier: Array = []
	for prov in p.provinces:
		seen[prov.id] = 0
		frontier.append(prov.id)
	var head := 0
	while head < frontier.size():
		var id: String = frontier[head]
		head += 1
		var d := int(seen[id])
		if d >= steps:
			continue
		for n in p.ctx.land_neighbours.get(id, PackedStringArray()):
			if not seen.has(n):
				seen[n] = d + 1
				frontier.append(n)
	return seen


## Profondita' di mare massima raggiungibile: la migliore tra le flotte proprie e le navi arruolabili nei propri porti.
static func _reach_depth(p: AiPlan) -> int:
	var best := 1
	for item in p.ctx.fleets_of(p.id):
		var a: Army = item
		best = maxi(best, Combat.fleet_depth(p.state, a))
	var ship := _best_ship(p, "")
	if ship != null:
		best = maxi(best, maxi(p.state.rules.combat.fleet_min_range, ship.ship_range))
	return best


# --- ponte di navi ------------------------------------------------------------------------------------------------------


## Una flotta propria ferma in ogni zona della rotta: tiene quelle che ci sono (impegnate per l'anno), manda le libere piu'
## vicine nelle zone scoperte. Restituisce quante zone restano scoperte (contando come coperte quelle con una flotta in arrivo).
static func _staff(p: AiPlan, route: PackedStringArray) -> int:
	var state := p.state
	var ctx := p.ctx
	_merge_in_zones(p, route)
	var covered := {}
	for z in route:
		for item in ctx.fleets_at(z):
			var a: Army = item
			if a.faction == p.id and not a.stacks.is_empty() and a.path.is_empty():
				covered[z] = true
				ctx.busy[a.id] = true
				break
	var free: Array[Army] = []
	for item in ctx.fleets_of(p.id):
		var a: Army = item
		if a.stacks.is_empty() or ctx.busy.has(a.id) or not a.path.is_empty():
			continue
		free.append(a)
	free.sort_custom(func(x: Army, y: Army) -> bool: return x.id < y.id)
	var missing := 0
	for z in route:
		if covered.has(z):
			continue
		var best: Army = null
		var best_len := 1 << 20
		for a in free:
			if ctx.busy.has(a.id) or not Combat.can_enter(state, a, z):
				continue
			var path := GameCommands.fleet_path(state, a.id, z)
			if path.is_empty() or path.size() >= best_len or _path_hostile(p, path):
				continue
			best = a
			best_len = path.size()
		if best == null:
			best = _split_ship(p, z)   # le navi nuove si uniscono alla flotta del porto: se ne stacca una
		if best == null:
			missing += 1
			continue
		var route_to := GameCommands.fleet_path(state, best.id, z)
		if p.record(GameCommands.order_move(state, p.id, best.id, route_to), "oltremare: flotta %d -> %s" % [best.id, z]):
			ctx.busy[best.id] = true
			missing += 1   # arriva negli anni prossimi: il ponte non e' ancora pronto
	return missing


## Le flotte proprie ferme nella stessa zona della rotta si uniscono in una (una flotta di piu' navi regge una tempesta e
## combatte meglio di tante flotte di una nave).
static func _merge_in_zones(p: AiPlan, route: PackedStringArray) -> void:
	var state := p.state
	for z in route:
		var anchor: Army = null
		for item in p.ctx.fleets_at(z):
			var a: Army = item
			if a.faction != p.id or a.stacks.is_empty() or not a.path.is_empty() or state.army(a.id) == null:
				continue
			if anchor == null:
				anchor = a
			elif StackMerge.size_after_join(state, anchor, a.stacks) <= state.rules.max_stacks:
				p.record(GameCommands.merge_armies(state, p.id, a.id, anchor.id), "oltremare: unione flotte %d -> %d" % [a.id, anchor.id])


## Seconda passata (nella prova del 10/12/2026 le flotte di una nave del ponte affondavano una dopo l'altra contro flotte
## nemiche e corsari): ogni zona della rotta riceve altre navi libere o staccate fino a `navi_per_zona` flotte proprie.
## Restituisce le navi che mancano ancora.
static func _reinforce(p: AiPlan, route: PackedStringArray) -> int:
	var state := p.state
	var ctx := p.ctx
	var wanted := int(p.rules.overseas.get("navi_per_zona", 2))
	var short := 0
	for z in route:
		var have := 0
		for item in ctx.fleets_of(p.id):
			var a: Army = item
			if a.stacks.is_empty():
				continue
			if a.region == z and a.path.is_empty():
				have += a.stacks.size()
			elif not a.path.is_empty() and a.path[a.path.size() - 1] == z:
				have += a.stacks.size()
		while have < wanted:
			var extra: Army = null
			for item in ctx.fleets_of(p.id):
				var a: Army = item
				if a.stacks.is_empty() or ctx.busy.has(a.id) or not a.path.is_empty() or not Combat.can_enter(state, a, z):
					continue
				if not GameCommands.fleet_path(state, a.id, z).is_empty():
					extra = a
					break
			if extra == null:
				extra = _split_ship(p, z)
			if extra == null:
				break
			if not p.record(GameCommands.order_move(state, p.id, extra.id, GameCommands.fleet_path(state, extra.id, z)), "oltremare: rinforzo %d -> %s" % [extra.id, z]):
				break
			ctx.busy[extra.id] = true
			have += extra.stacks.size()
		short += maxi(0, wanted - have)
	return short


## Almeno `porti_minimi` porti costruiti: se mancano, uno all'anno nella provincia costiera con la coda libera.
static func _ensure_ports(p: AiPlan) -> void:
	var state := p.state
	var wanted := int(p.rules.overseas.get("porti_minimi", 2))
	var have := 0
	var candidates: Array[ProvinceState] = []
	for prov in p.provinces:
		var region := state.campaign.region(prov.id)
		if region == null or not region.has_port:
			continue
		if prov.level_of(GameCommands.PORT_FAMILY) >= 1:
			have += 1
		elif prov.building_queue.is_empty():
			candidates.append(prov)
	if have >= wanted:
		_ensure_yard(p)
		return
	for prov in candidates:
		if bool(GameCommands.can_queue_building(state, p.id, prov.id, GameCommands.PORT_FAMILY)["ok"]):
			p.record(GameCommands.queue_building(state, p.id, prov.id, GameCommands.PORT_FAMILY), "oltremare: porto %s" % prov.id)
			return


## Cantiere (le navi lo richiedono: Shipyard1 galee e barche, Shipyard2 caravelle, Shipyard3 cocche): se nessun porto ha il
## livello `cantiere_minimo`, uno all'anno alza di un livello il cantiere del porto costruito con la coda libera che lo consente.
static func _ensure_yard(p: AiPlan) -> void:
	var state := p.state
	var wanted := int(p.rules.overseas.get("cantiere_minimo", 2))
	var best: ProvinceState = null
	for prov in p.provinces:
		if prov.level_of(GameCommands.PORT_FAMILY) < 1:
			continue
		if prov.level_of("SHIPYARD") >= wanted:
			return
		if best == null and prov.building_queue.is_empty() and bool(GameCommands.can_queue_building(state, p.id, prov.id, "SHIPYARD")["ok"]):
			best = prov
	if best != null:
		p.record(GameCommands.queue_building(state, p.id, best.id, "SHIPYARD"), "oltremare: cantiere %s" % best.id)


## Stacca una nave da una flotta propria ferma con almeno due navi (anche una del ponte: ne resta almeno una) in una flotta
## nuova che puo' entrare in `zone`: la nave che va piu' al largo. Restituisce la flotta nuova o null.
static func _split_ship(p: AiPlan, zone: String) -> Army:
	var state := p.state
	var depth := Combat.sea_depth(state.campaign, zone)
	for item in p.ctx.fleets_of(p.id):
		var donor: Army = item
		if donor.stacks.size() < 2 or not donor.path.is_empty() or donor.in_castle:
			continue
		var pick := -1
		var pick_range := -1
		for i in donor.stacks.size():
			var u := state.units.get_unit(donor.stacks[i].unit_id)
			var r := maxi(state.rules.combat.fleet_min_range, u.ship_range if u != null else 0)
			if r > pick_range:
				pick = i
				pick_range = r
		if pick < 0 or (state.rules.combat.coast_limit and pick_range < depth):
			continue
		var result := GameCommands.split_army(state, p.id, donor.id, PackedInt32Array([pick]))
		if not p.record(result, "oltremare: nave staccata da %d" % donor.id):
			continue
		var fresh := state.army(int(result["esercito"]))
		if fresh == null or GameCommands.fleet_path(state, fresh.id, zone).is_empty():
			return null
		return fresh
	return null


## Nave per il ponte: tra le navi arruolabili nel porto (o in un porto qualunque con `port_id` vuoto) quella che va piu' al largo,
## poi la meno cara. null se nessuna.
static func _best_ship(p: AiPlan, port_id: String) -> UnitType:
	var best: UnitType = null
	for prov in p.provinces:
		if port_id != "" and prov.id != port_id:
			continue
		for item in AiEconomy.recruit_options(p, prov, true):
			var u: UnitType = item
			if not u.is_ship():
				continue
			if best == null or u.ship_range > best.ship_range or (u.ship_range == best.ship_range and u.cost < best.cost):
				best = u
	return best


## Costruisce le navi che mancano al ponte (al massimo `navi_per_anno` in coda, le navi che vanno piu' al largo), nel porto di
## partenza o negli altri porti costruiti, con il bilancio di `_budget`.
static func _build_ships(p: AiPlan, port_id: String, missing: int) -> void:
	var state := p.state
	var o := p.rules.overseas
	var queued := 0
	for prov in p.provinces:
		for q in prov.unit_queue:
			var u := state.units.get_unit(q.key)
			if u != null and u.is_ship():
				queued += 1
	# 10/12/2026: il tetto non conta le flotte che gia' si hanno (galee e flotte del commercio non servono al ponte d'altura)
	var room := mini(missing - queued, int(o.get("navi_per_anno", 3)))
	if room <= 0:
		return
	var budget := _budget(p, "quota_tesoro_navi")
	var ports: Array[ProvinceState] = []
	var start := state.province(port_id)
	if start != null:
		ports.append(start)
	for prov in p.provinces:
		if prov.id != port_id:
			ports.append(prov)
	for prov in ports:
		if room <= 0 or budget <= 0.0:
			return
		# le navi del ponte passano davanti al tetto della coda che l'IA si da' (le reclute la riempivano sempre)
		if GameCommands.embark_problem(state, p.id, prov.id) != "" or prov.unit_queue.size() > p.rules.recruit_queue_max:
			continue
		var ship := _best_ship(p, prov.id)
		if ship == null:
			continue
		var cost := float(state.rules.traits.unit_cost(p.id, ship))
		if cost > budget or not bool(GameCommands.can_queue_unit(state, p.id, prov.id, ship.id)["ok"]):
			continue
		if p.record(GameCommands.queue_unit(state, p.id, prov.id, ship.id), "oltremare: nave %s %s" % [prov.id, ship.id]):
			budget -= cost
			room -= 1
			p.upkeep += ship.support_cost


# --- spedizione ---------------------------------------------------------------------------------------------------------


## Forza che serve per lo sbarco: difensori x soglia del tipo di bersaglio x `fattore_soglia`.
static func need_for(p: AiPlan, target: String) -> float:
	var kind := AiPolicy.attackable(p, p.ctx.owner_of(target))
	var defence := float(AiForce.defenders(p.ctx, target, p.id)["totale"])
	return maxf(1.0, defence) * AiPolicy.threshold_for(p, kind) * float(p.rules.overseas.get("fattore_soglia", 0.9))


## Denari per l'oltremare quest'anno: la quota `chiave` del tesoro oltre la riserva, ma almeno `quota_tesoro_minima` del tesoro
## intero (10/12/2026: le fazioni ricche ma vicine al tetto della riserva non costruivano mai una nave ne' un corpo di spedizione).
static func _budget(p: AiPlan, key: String) -> float:
	var o := p.rules.overseas
	var above := float(p.faction.treasury - p.reserve) * float(o.get(key, 0.5))
	return maxf(above, float(p.faction.treasury) * float(o.get("quota_tesoro_minima", 0.2)))


## Corpo di spedizione: se nel porto la forza (con quella in arrivo) non basta e la coda e' libera, arruola nel porto la truppa
## migliore che il bilancio consente (`quota_tesoro_spedizione`; mantenimento fino a `quota_mantenimento_spedizione` del reddito).
static func _recruit(p: AiPlan, goal: Dictionary) -> void:
	var state := p.state
	var port := state.province(str(goal["porto"]))
	if port == null or port.owner != p.id or port.unit_queue.size() >= p.rules.recruit_queue_max:
		return
	var need := need_for(p, str(goal["bersaglio"])) * float(p.rules.campaign.get("margine_raccolta", 1.2))
	if _port_force(p, port.id) + float(p.incoming.get(port.id, 0.0)) >= need:
		return
	var budget := _budget(p, "quota_tesoro_spedizione")
	var room := maxf(p.num("tetto_mantenimento") * float(p.income) - float(p.upkeep), float(p.income) * float(p.rules.overseas.get("quota_mantenimento_spedizione", 0.25)))
	var unit := AiEconomy.pick_unit(p, port, budget, room, false)
	if unit == null or not bool(GameCommands.can_queue_unit(state, p.id, port.id, unit.id)["ok"]):
		return
	if p.record(GameCommands.queue_unit(state, p.id, port.id, unit.id), "oltremare: spedizione %s %s" % [port.id, unit.id]):
		p.upkeep += unit.support_cost


## Forza che puo' partire dal porto: eserciti liberi, altrimenti la parte staccabile dell'unico esercito.
static func _port_force(p: AiPlan, port: String) -> float:
	var free := AiWar.spare(p, port)
	if not free.is_empty():
		return AiForce.sum_force(p.ctx, free)
	var d := AiWar.detachable(p, port)
	return float(d.get("forza", 0.0))


## Raduna nel porto di partenza gli eserciti liberi entro `raggio_raccolta` passi finche' la forza basta (con margine).
static func _gather(p: AiPlan, goal: Dictionary) -> void:
	var ctx := p.ctx
	var port := str(goal["porto"])
	var need := need_for(p, str(goal["bersaglio"])) * float(p.rules.campaign.get("margine_raccolta", 1.2))
	var gathered := _port_force(p, port) + float(p.incoming.get(port, 0.0))
	if gathered >= need:
		return
	var search := AiWar.own_bfs(p, port, int(p.rules.overseas.get("raggio_raccolta", 4)))
	var parent: Dictionary = search["padre"]
	for region_id in search["ordine"]:
		for a in AiWar.spare(p, region_id):
			if ctx.busy.has(a.id):
				continue
			var path := AiWar.path_toward(parent, region_id, port)
			if path.is_empty():
				continue
			if p.record(GameCommands.order_move(p.state, p.id, a.id, path), "oltremare: raccolta %d -> %s" % [a.id, port]):
				p.commit(a, port)
				gathered += ctx.force(a)
			if gathered >= need:
				return


## Sbarco: con il ponte pronto, gli eserciti liberi del porto (fino a 8) partono se la forza basta.
static func _launch(p: AiPlan, goal: Dictionary) -> void:
	var ctx := p.ctx
	var state := p.state
	var port := str(goal["porto"])
	var target := str(goal["bersaglio"])
	var movers: Array[Army] = []
	for a in AiWar.spare(p, port):
		if not ctx.busy.has(a.id) and movers.size() < 8:
			movers.append(a)
	var force := AiForce.sum_force(ctx, movers)
	var garrison := {}
	if movers.is_empty():
		# un solo esercito nel porto: lascia un presidio e parte con il resto (come gli sbarchi di AiNavy)
		garrison = AiWar.detachable(p, port)
		if garrison.is_empty():
			return
		movers.append(garrison["esercito"])
		force = float(garrison["forza"])
	if force < need_for(p, target):
		return
	if not GameCommands.sea_destinations(state, p.id, movers[0].id).has(target):
		return
	if not garrison.is_empty() and not AiWar.detach(p, garrison):
		return
	for a in movers:
		if p.record(GameCommands.order_move(state, p.id, a.id, PackedStringArray([target])), "oltremare: sbarco %d %s -> %s" % [a.id, port, target]):
			p.commit(a, target)
