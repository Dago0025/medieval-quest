class_name AiRebels
extends RefCounted
## IA dei ribelli (specifica di progetto «IA competitiva» §4, PROVVISORIA, sezione [ribelli_ia] di ia.cfg). Prima i ribelli non
## ricevevano ordini e restavano fermi nelle loro province. Ora, come un giocatore, mandano solo comandi (`GameCommands`):
## - razzie («via di mezzo», scelta di Federico): una provincia ribelle con la guarnigione quasi piena stacca un reparto
##   (`GameCommands.split_army`) che lascia a casa `quota_presidio` della guarnigione obiettivo e attacca una provincia
##   confinante di una fazione se la stima della forza lo favorisce; i banditi scelgono la piu' ricca, i lealisti
##   (`Army.loyal_to`) preferiscono le terre d'inizio della loro fazione. Poche razzie all'anno (una ogni ~30 province ribelli),
##   nessuna nei primi `anni_tregua_iniziale` anni;
## - barricata: nelle province con castello minacciate da forze molto superiori i ribelli si chiudono nel castello e
##   costringono all'assedio.
## Casualita' da un generatore proprio per anno (`AiContext.rng_for`), mai `state.rng`.


static func plan(ctx: AiContext) -> void:
	var state := ctx.state
	# la fazione ribelle e' «non attiva» nello startpos (alive falso): riceve comunque gli ordini di questa IA
	if state.faction(GameState.REBEL) == null or state.campaign == null:
		return
	var c: Dictionary = ctx.rules.rebel_ai
	var rng := ctx.rng_for(GameState.REBEL)
	if bool(c.get("razzie", true)):
		_raids(ctx, c, rng)
	_barricade(ctx, c)


static func _record(ctx: AiContext, result: Dictionary, label: String) -> bool:
	if bool(result.get("ok", false)):
		ctx.orders += 1
		if ctx.keep_log:
			ctx.log.append("%d %s %s" % [ctx.state.year, GameState.REBEL, label])
		return true
	ctx.rejected += 1
	if ctx.rejections.size() < 40:
		ctx.rejections.append("%d %s %s: %s" % [ctx.state.year, GameState.REBEL, label, str(result.get("errore", ""))])
	return false


static func _free_armies(ctx: AiContext, region_id: String) -> Array[Army]:
	var out: Array[Army] = []
	for item in ctx.armies_at(region_id):
		var a: Army = item
		if a.faction != GameState.REBEL or a.is_fleet or a.stacks.is_empty() or not a.path.is_empty() or ctx.busy.has(a.id) or RouteBands.is_band(ctx.state, a):
			continue
		if a.in_castle and ctx.state.is_besieged(region_id):
			continue
		out.append(a)
	return out


static func _raids(ctx: AiContext, c: Dictionary, rng: RandomNumberGenerator) -> void:
	var state := ctx.state
	var rebel_provinces: Array[ProvinceState] = []
	for p in state.provinces:
		if p.owner == GameState.REBEL:
			rebel_provinces.append(p)
	if rebel_provinces.is_empty():
		return
	var limit := maxi(1, roundi(float(rebel_provinces.size()) * float(c.get("quota_razzie", 0.03))))
	# nei primi anni nessuna razzia, contro nessuno: le fazioni devono potersi assestare (taratura del 30/11/2026)
	if state.year < state.campaign.start_year + int(c.get("anni_tregua_iniziale", 25)):
		return
	var keep_share := float(c.get("quota_presidio", 0.5))
	var need := float(c.get("rapporto_razzia", 1.4))
	var prob := float(c.get("prob_razzia", 0.3))
	var loyal_bonus := float(c.get("bonus_lealisti", 2.0))
	var done := 0
	var targeted := {}
	for p in rebel_provinces:
		if done >= limit:
			break
		if state.siege_in(p.id) != null:
			continue
		var armies := _free_armies(ctx, p.id)
		if armies.is_empty():
			continue
		var target := RebelForces.target_men(state, p)
		var total := RebelForces.rebel_men(state, p.id)
		if target <= 0 or total < roundi(float(target) * float(c.get("quota_pronti", 0.8))):
			continue
		# reparto di razzia: pile dell'esercito piu' grande finche' a casa restano `quota_presidio` uomini della guarnigione
		armies.sort_custom(func(x: Army, y: Army) -> bool:
			return x.stacks.size() > y.stacks.size() if x.stacks.size() != y.stacks.size() else x.id < y.id)
		var source: Army = armies[0]
		var spare_men := total - roundi(float(target) * keep_share)
		var picks := PackedInt32Array()
		var force := 0.0
		var taken := 0
		for i in source.stacks.size():
			if picks.size() + 1 >= source.stacks.size():
				break
			var st: UnitStack = source.stacks[i]
			if taken + st.men > spare_men:
				continue
			picks.append(i)
			taken += st.men
			force += Combat.stack_strength(state, st)
		if picks.is_empty():
			continue
		var best := ""
		var best_score := 0.0
		for n in ctx.land_neighbours.get(p.id, PackedStringArray()):
			if targeted.has(n):
				continue
			var owner_id := ctx.owner_of(n)
			if owner_id == "" or owner_id == GameState.REBEL:
				continue
			var owner := state.faction(owner_id)
			if owner == null or not owner.alive:
				continue
			var r := AiForce.ratio(force, float(AiForce.defenders(ctx, n, GameState.REBEL)["totale"]))
			if r < need:
				continue
			var region := state.campaign.region(n)
			var score := (float(region.income) + 100.0) * minf(r, 3.0)
			if source.loyal_to != "" and region.owner.strip_edges().to_upper() == source.loyal_to:
				score *= loyal_bonus
			if score > best_score:
				best_score = score
				best = n
		if best == "" or rng.randf() >= prob:
			continue
		var split := GameCommands.split_army(state, GameState.REBEL, source.id, picks)
		if not _record(ctx, split, "reparto di razzia da %d" % source.id):
			continue
		var raider := state.army(int(split["esercito"]))
		raider.loyal_to = source.loyal_to
		if _record(ctx, GameCommands.order_move(state, GameState.REBEL, raider.id, PackedStringArray([best])), "razzia %d -> %s" % [raider.id, best]):
			ctx.busy[raider.id] = true
			targeted[best] = true
			done += 1


static func _barricade(ctx: AiContext, c: Dictionary) -> void:
	var state := ctx.state
	var factor := float(c.get("soglia_barricata", 1.5))
	var bonus := 1.0 + state.rules.combat.defender_bonus
	for p in state.provinces:
		if p.owner != GameState.REBEL or Combat.castle_level(state, p.id) <= 0:
			continue
		var field := 0.0
		var candidates: Array[Army] = []
		for a in _free_armies(ctx, p.id):
			if not a.in_castle:
				field += ctx.force(a)
				candidates.append(a)
		if candidates.is_empty():
			continue
		var threat := 0.0
		for n in ctx.land_neighbours.get(p.id, PackedStringArray()):
			var near := 0.0
			for item in ctx.armies_at(n):
				var e: Army = item
				if e.faction != GameState.REBEL and not e.is_fleet:
					near += ctx.force(e)
			threat = maxf(threat, near)
		if threat <= field * bonus * factor:
			continue
		candidates.sort_custom(func(x: Army, y: Army) -> bool:
			var fx := ctx.force(x)
			var fy := ctx.force(y)
			return fx > fy if fx != fy else x.id < y.id)
		for a in candidates:
			if not bool(GameCommands.can_enter_castle(state, GameState.REBEL, a.id)["ok"]):
				continue
			if _record(ctx, GameCommands.enter_castle(state, GameState.REBEL, a.id), "barricata %d in %s" % [a.id, p.id]):
				ctx.busy[a.id] = true
