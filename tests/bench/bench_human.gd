class_name BenchHuman
extends RefCounted
## Giocatore fantoccio del banco di prova (tests/bench/bench_ia.gd): gioca come un umano prudente, indipendente dalle scelte
## di guerra dell'IA misurata. Tasse e costruzioni con gli aiuti di `AiEconomy`; reclutamento, difesa e attacchi propri:
## - recluta, col 40% del reddito, la truppa con piu' forza per denaro (costo + 4 anni di mantenimento), due per provincia;
## - tiene in ogni provincia di confine almeno la forza nemica vicina, e la capitale con almeno 200 uomini;
## - attacca solo province ribelli confinanti e fazioni che gli hanno gia' dichiarato guerra, con rapporto stimato >= 1,5;
## - accetta le tregue, rifiuta alleanze e nozze.

const PROFILE := "BENCH_HUMAN"
const QUOTA := 0.4
const RATIO := 1.5
const MAX_ATTACKS := 4


static func plan(state: GameState, faction_id: String, rules: AiRules) -> void:
	var f := state.faction(faction_id)
	if f == null or not f.alive:
		return
	if not rules.profiles.has(PROFILE):
		rules.profiles[PROFILE] = {"bersagli": "ribelli", "soglia": RATIO, "aggressione": 0.0, "quota_truppe": QUOTA,
			"tetto_mantenimento": 0.7, "margine_difesa": 1.2, "quota_costruzioni": 0.6, "tassa_max": 3, "navale": false}
	_answer(state, faction_id)
	var ctx := AiContext.build(state, rules, "")
	var data := AiPlan.create(ctx, faction_id, PROFILE)
	AiThreat.build(data)
	AiEconomy.plan_taxes(data)
	AiEconomy.plan_buildings(data)
	_recruit(data)
	_attack(data)


static func _answer(state: GameState, faction_id: String) -> void:
	var ids: Array[int] = []
	var accept := {}
	for p in state.pending_proposals:
		if str(p.get("a", "")) == faction_id:
			ids.append(int(p["id"]))
			accept[int(p["id"])] = str(p.get("tipo", "")) == "tregua"
	for pid in ids:
		GameCommands.answer_proposal(state, faction_id, pid, bool(accept[pid]))


static func _value(state: GameState, faction_id: String, u: UnitType) -> float:
	var st := UnitStack.new(u.id, u.men, 0)
	var strength := Combat.stack_strength(state, st) * state.rules.traits.strength_factor(faction_id, u)
	var cost := float(state.rules.traits.unit_cost(faction_id, u)) + 4.0 * float(u.support_cost) * state.rules.upkeep_multiplier
	return strength / maxf(1.0, cost)


static func _recruit(data: AiPlan) -> void:
	var state := data.state
	var budget := QUOTA * float(data.income)
	budget = minf(budget, float(data.faction.treasury) - 200.0)
	var room := 0.7 * float(data.income) - float(data.upkeep)
	var stacks := 0
	for item in data.ctx.land_armies_of(data.id):
		var a: Army = item
		stacks += a.stacks.size()
	for p in data.provinces:
		stacks += p.unit_queue.size()
	var cap := 4 + 4 * data.provinces.size()
	var order := data.provinces.duplicate()
	order.sort_custom(func(x: ProvinceState, y: ProvinceState) -> bool:
		var tx: Dictionary = data.threat.get(x.id, {})
		var ty: Dictionary = data.threat.get(y.id, {})
		var sx := float(tx.get("nemica", 0.0)) + (100.0 if bool(tx.get("fronte", false)) else 0.0)
		var sy := float(ty.get("nemica", 0.0)) + (100.0 if bool(ty.get("fronte", false)) else 0.0)
		return sx > sy if sx != sy else x.id < y.id)
	for p in order:
		var added := 0
		while added < 2 and budget > 0.0 and room > 0.0 and stacks < cap and p.unit_queue.size() < 2:
			var best: UnitType = null
			var best_v := 0.0
			for u in AiEconomy.recruit_options(data, p, false):
				var cost := float(state.rules.traits.unit_cost(data.id, u))
				var up := float(u.support_cost) * state.rules.upkeep_multiplier
				if cost > budget or up > room:
					continue
				var v := _value(state, data.id, u)
				if v > best_v:
					best_v = v
					best = u
			if best == null or not bool(GameCommands.queue_unit(state, data.id, p.id, best.id)["ok"]):
				break
			budget -= float(state.rules.traits.unit_cost(data.id, best))
			room -= float(best.support_cost) * state.rules.upkeep_multiplier
			stacks += 1
			added += 1


## Eserciti liberi di una provincia oltre il minimo da lasciare (forza nemica vicina x 1,2; capitale 200 uomini).
static func _movable(data: AiPlan, region_id: String) -> Array[Army]:
	var out: Array[Army] = []
	var t: Dictionary = data.threat.get(region_id, {})
	var keep := float(t.get("nemica", 0.0)) * 1.2
	var keep_men := 200 if bool(t.get("capitale", false)) else 0
	var list: Array[Army] = []
	for item in data.ctx.armies_at(region_id):
		var a: Army = item
		if data.is_free(a):
			list.append(a)
	list.sort_custom(func(x: Army, y: Army) -> bool: return data.ctx.force(x) > data.ctx.force(y) if data.ctx.force(x) != data.ctx.force(y) else x.id < y.id)
	var kept := 0.0
	var men := 0
	for a in list:
		if kept < keep or men < keep_men:
			kept += data.ctx.force(a)
			men += a.men_total()
		else:
			out.append(a)
	return out


static func _attack(data: AiPlan) -> void:
	var state := data.state
	var tried := {}
	var launched := 0
	while launched < MAX_ATTACKS:
		var best := ""
		var best_armies: Array[Army] = []
		var best_score := 0.0
		for p in data.provinces:
			for n in data.ctx.land_neighbours.get(p.id, PackedStringArray()):
				if tried.has(n):
					continue
				var owner_id := data.ctx.owner_of(n)
				if owner_id == data.id or owner_id == "":
					continue
				if owner_id != GameState.REBEL and not state.at_war(data.id, owner_id):
					continue
				var armies: Array[Army] = []
				for m in data.ctx.land_neighbours.get(n, PackedStringArray()):
					if data.ctx.owner_of(m) == data.id or m == p.id:
						for a in _movable(data, m):
							if not data.ctx.busy.has(a.id) and not armies.has(a):
								armies.append(a)
				if armies.is_empty():
					continue
				var r := AiForce.ratio(AiForce.sum_force(data.ctx, armies), float(AiForce.defenders(data.ctx, n, data.id)["totale"]))
				if r < RATIO:
					continue
				var score := float(state.campaign.region(n).income) + 100.0
				if score > best_score:
					best_score = score
					best = n
					best_armies = armies
		if best == "":
			return
		tried[best] = true
		var moved := false
		for a in best_armies:
			if bool(GameCommands.order_move(state, data.id, a.id, PackedStringArray([best]))["ok"]):
				data.ctx.busy[a.id] = true
				moved = true
		if moved:
			launched += 1
