class_name AiCampaign
extends RefCounted
## Campagne militari dell'IA (specifica di progetto «IA competitiva» §3.1-3.4, PROVVISORIA, sezione [campagne] di ia.cfg).
## Prima l'IA attaccava solo le province confinanti con gli eserciti che vi erano accanto, un anno alla volta: contro una
## guarnigione robusta (ribelli forti, castelli) non accumulava mai abbastanza forze. Una campagna dura piu' anni e si salva
## (`FactionState.ai_campaigns`):
## 1. scelta del bersaglio: una provincia confinante attaccabile (`AiPolicy.attackable`) che le forze libere entro
##    `raggio_raccolta` passi possono battere (almeno `quota_disponibile` del necessario); valore della provincia x
##    fattibilita', piu' alto per il rivale (coalizione o rancore, `AiStrategy`) e per le province vicine all'ultima
##    conquista. I profili prudenti scelgono tra i neutrali solo il rivale;
## 2. raccolta: gli eserciti liberi (`AiWar.spare`, che rispetta presidi e capitale) marciano verso la provincia di raccolta,
##    una propria confinante col bersaglio, su percorsi di piu' anni; il reclutamento le da' la precedenza;
## 3. attacco: quando le forze alla raccolta e nelle province proprie confinanti superano la forza dei difensori x soglia
##    del bersaglio x `fattore_soglia`, partono tutte insieme. La campagna finisce con la conquista, quando il bersaglio non
##    e' piu' attaccabile o dopo `durata_max` anni.
## Ogni ordine passa da `GameCommands`. Quante campagne insieme lo dice la difficolta' (`campagne` di [difficolta_*]).


static func plan(p: AiPlan) -> void:
	var c: Dictionary = p.rules.campaign
	var f := p.faction
	if not bool(c.get("attiva", true)) or p.target_level <= 0:
		f.ai_campaigns.clear()
		return
	var kept: Array[Dictionary] = []
	for camp in f.ai_campaigns:
		if _valid(p, camp):
			kept.append(camp)
	f.ai_campaigns = kept
	var wanted := int(p.ctx.diff.get("campagne", 1))
	var guard := 0
	while f.ai_campaigns.size() < wanted and guard < 3:
		guard += 1
		var fresh := _choose(p)
		if fresh.is_empty():
			break
		f.ai_campaigns.append(fresh)
	for camp in f.ai_campaigns:
		_execute(p, camp)


## Province di raccolta delle campagne in corso della fazione (per la precedenza nel reclutamento).
static func staging_regions(f: FactionState) -> Dictionary:
	var out := {}
	for camp in f.ai_campaigns:
		out[str(camp.get("raccolta", ""))] = true
	if not f.ai_overseas.is_empty():
		out[str(f.ai_overseas.get("porto", ""))] = true   # porto della spedizione oltremare (AiOverseas)
	return out


static func _valid(p: AiPlan, camp: Dictionary) -> bool:
	var target := str(camp.get("bersaglio", ""))
	var staging := str(camp.get("raccolta", ""))
	if p.ctx.owner_of(staging) != p.id or p.state.is_besieged(staging):
		return false
	var owner_id := p.ctx.owner_of(target)
	if owner_id == p.id or owner_id == "":
		return false
	if p.state.year - int(camp.get("dal", p.state.year)) > int(p.rules.campaign.get("durata_max", 10)):
		return false
	var kind := AiPolicy.attackable(p, owner_id)
	if kind == "":
		return false
	camp["tipo"] = kind
	return true


## Forza libera delle province proprie entro `radius` passi (sul territorio proprio) dalla provincia `start`, compresa, piu'
## gli eserciti propri gia' in marcia verso `start`.
static func _available(p: AiPlan, start: String, radius: int) -> float:
	var total := float(p.incoming.get(start, 0.0))   # rinforzi gia' in marcia verso la raccolta
	for a in AiWar.spare(p, start):
		total += p.ctx.force(a)
	var search := AiWar.own_bfs(p, start, radius)
	for region_id in search["ordine"]:
		for a in AiWar.spare(p, region_id):
			total += p.ctx.force(a)
	return total


## Forza necessaria per attaccare `target` (difensori x soglia del bersaglio x `fattore_soglia`).
static func need_for(p: AiPlan, target: String, kind: String) -> float:
	var defence := AiForce.defenders(p.ctx, target, p.id, p.betray)
	return float(defence["totale"]) * AiPolicy.threshold_for(p, kind) * float(p.rules.campaign.get("fattore_soglia", 0.9))


static func _choose(p: AiPlan) -> Dictionary:
	var ctx := p.ctx
	var state := p.state
	var c: Dictionary = p.rules.campaign
	var expansionist := AiProfiles.is_expansionist(p.profile)
	var rival := AiStrategy.rival(p)
	var taken := {}
	for camp in p.faction.ai_campaigns:
		taken[str(camp.get("bersaglio", ""))] = true
	var last := AiStrategy.last_conquest(p)
	# candidati: province confinanti attaccabili, con la propria provincia confinante piu' forte come raccolta
	var staging_of := {}
	var staging_force := {}
	var order: Array[String] = []
	for q in p.provinces:
		if state.is_besieged(q.id):
			continue
		var own := ctx.own_force_in(q.id, p.id)
		for n in ctx.land_neighbours.get(q.id, PackedStringArray()):
			if taken.has(n) or ctx.owner_of(n) == p.id:
				continue
			if not staging_of.has(n):
				order.append(n)
			if not staging_of.has(n) or own > float(staging_force[n]):
				staging_of[n] = q.id
				staging_force[n] = own
	# ADR-202: la provincia scelta da Claude si valuta per prima (non la taglia `candidati_max`)
	var directed := AiDirectives.target(p.faction, state)
	if directed != "" and order.has(directed):
		order.erase(directed)
		order.push_front(directed)
	var radius := int(c.get("raggio_raccolta", 5))
	var min_share := float(c.get("quota_disponibile", 0.8))
	var rolled := {}
	var best: Dictionary = {}
	var best_score := 0.0
	var candidates := 0
	for n in order:
		var owner_id := ctx.owner_of(n)
		var kind := AiPolicy.attackable(p, owner_id)
		if kind == "":
			continue
		# ADR-202: guerra decisa da Claude o provincia indicata da lui = niente sorteggio, anche per i profili prudenti
		var wanted := n == directed or AiDirectives.posture(p.faction, state, owner_id) == AiDirectives.WAR
		if kind == AiPolicy.KIND_NEUTRAL and not wanted:
			if not expansionist and owner_id != rival:
				continue
			if not rolled.has(owner_id):
				rolled[owner_id] = p.rng.randf() < p.aggression * (1.5 if owner_id == rival else 1.0)
			if not bool(rolled[owner_id]):
				continue
		var need := need_for(p, n, kind)
		var available := _available(p, str(staging_of[n]), radius)
		var share := minf(min_share, AiDirectives.effect("quota_bersaglio")) if n == directed else min_share
		if available < need * share:
			continue
		candidates += 1
		var region := state.campaign.region(n)
		var value := (float(region.income) + 50.0 * float(Combat.castle_level(state, n)) + 100.0) * LegendarySites.region_factor(state, n, "bersaglio_ia")
		value *= TradeRoutes.ai_target_factor(state, p.id, n)   # 13/12/2026: priorita' ai ribelli sulle rotte commerciali
		if owner_id == rival:
			value *= float(c.get("bonus_rivale", 1.5))
		if n == directed:
			value *= AiDirectives.effect("bonus_bersaglio")
		if last != "" and (n == last or ctx.land_neighbours.get(last, PackedStringArray()).has(n)):
			value *= float(c.get("bonus_continuita", 1.2))
		var score := value * minf(available / maxf(need, 1.0), 2.0)
		if score > best_score:
			best_score = score
			best = {"bersaglio": n, "raccolta": str(staging_of[n]), "dal": state.year, "tipo": kind}
		if candidates >= int(c.get("candidati_max", 12)):
			break
	return best


static func _execute(p: AiPlan, camp: Dictionary) -> void:
	var ctx := p.ctx
	var state := p.state
	var target := str(camp["bersaglio"])
	var staging := str(camp["raccolta"])
	var kind := str(camp.get("tipo", AiPolicy.KIND_WAR))
	if kind == AiPolicy.KIND_BETRAYAL:
		p.betray[ctx.owner_of(target)] = true
	var need := need_for(p, target, kind)
	# chi puo' attaccare subito: liberi alla raccolta e nelle province proprie confinanti col bersaglio
	var strike: Array[Army] = []
	for a in _strikers(p, staging, target):
		if not ctx.busy.has(a.id):
			strike.append(a)
	for n in ctx.land_neighbours.get(target, PackedStringArray()):
		if n == staging or ctx.owner_of(n) != p.id:
			continue
		for a in _strikers(p, n, target):
			if not ctx.busy.has(a.id):
				strike.append(a)
	var force := AiForce.sum_force(ctx, strike)
	if force >= need and not strike.is_empty() and not _treaty_army_present(p, target):
		var moved := 0
		for a in strike:
			if p.record(GameCommands.order_move(state, p.id, a.id, PackedStringArray([target])), "campagna: attacco %d -> %s" % [a.id, target]):
				p.commit(a, target)
				moved += 1
		if moved > 0:
			return
	# raccolta: gli eserciti liberi entro il raggio marciano verso la provincia di raccolta finche' bastano
	var gathered := force + float(p.incoming.get(staging, 0.0))
	var goal := need * float(p.rules.campaign.get("margine_raccolta", 1.2))
	if gathered >= goal:
		return
	var search := AiWar.own_bfs(p, staging, int(p.rules.campaign.get("raggio_raccolta", 5)))
	var parent: Dictionary = search["padre"]
	for region_id in search["ordine"]:
		if ctx.land_neighbours.get(target, PackedStringArray()).has(region_id):
			continue   # gia' contati tra gli attaccanti diretti
		for a in AiWar.spare(p, region_id):
			if ctx.busy.has(a.id):
				continue
			var path := AiWar.path_toward(parent, region_id, staging)
			if path.is_empty():
				continue
			if p.record(GameCommands.order_move(state, p.id, a.id, path), "campagna: raccolta %d -> %s" % [a.id, staging]):
				p.commit(a, staging)
				gathered += ctx.force(a)
			if gathered >= goal:
				return


## Eserciti che possono partire da `region_id` verso il bersaglio della campagna. Se l'unica minaccia della provincia viene dal
## bersaglio stesso (che si sta per attaccare) partono tutti gli eserciti liberi, salvo nella capitale; altrimenti solo quelli
## oltre il presidio (`AiWar.spare`). Senza questa regola l'armata radunata, fusa in un solo esercito, non partiva mai.
static func _strikers(p: AiPlan, region_id: String, target: String) -> Array[Army]:
	var t: Dictionary = p.threat.get(region_id, {})
	if bool(t.get("capitale", false)) or float(t.get("nemica", 0.0)) <= 0.0:
		return AiWar.spare(p, region_id)
	var regions := PackedStringArray([region_id])
	regions.append_array(p.ctx.land_neighbours.get(region_id, PackedStringArray()))
	for rid in regions:
		if rid == target:
			continue
		for item in p.ctx.armies_at(rid):
			var e: Army = item
			if e.faction != p.id and (p.state.at_war(p.id, e.faction) or e.faction == GameState.REBEL):
				return AiWar.spare(p, region_id)
	var out: Array[Army] = []
	for item in p.ctx.armies_at(region_id):
		var a: Army = item
		if p.is_free(a):
			out.append(a)
	return out


static func _treaty_army_present(p: AiPlan, region_id: String) -> bool:
	for item in p.ctx.armies_at(region_id):
		var a: Army = item
		if a.faction != p.id and p.state.relation(p.id, a.faction) == GameState.REL_TRUCE:
			return true
	return false
