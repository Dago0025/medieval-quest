class_name AiEconomy
extends RefCounted
## Economia dell'IA (fase 7a): tasse, costruzioni, reclutamento. Tutto passa dai comandi di `GameCommands`
## (`set_tax`, `can_queue_building`/`queue_building`, `can_queue_unit`/`queue_unit`) e se ne controlla l'esito.
## Regole PROVVISORIE (parametri in `data/regole/ia.cfg`); i PESI per profilo vengono dai file del gioco.

## Cache delle unita' reclutabili in una provincia: chiave (tabella, fazione, provincia, epoca, edifici) -> elenco di UnitType.
## Funzione pura della chiave, quindi valida anche tra partite diverse.
static var _option_cache := {}
static var _family_cache := {}   ## 12/12/2026: famiglie di edifici che sbloccano truppe (unit_families)
static var _agent_need_cache := {}   ## 13/12/2026: famiglie che sbloccano un tipo di agente che la fazione non puo' arruolare


## Ordine di preferenza: punteggio ("score") decrescente, a parita' "k" crescente (deterministico).
static func before(x: Dictionary, y: Dictionary) -> bool:
	var sx := float(x["score"])
	var sy := float(y["score"])
	return sx > sy or (sx == sy and int(x["k"]) < int(y["k"]))


# --- tasse -----------------------------------------------------------------------------------------------


## Tassa di ogni provincia: normale; alta (fino a `tassa_max` del profilo) se la lealta' prevista resta di `margine_alta` punti
## sopra la soglia di rivolta; bassa o minima nelle province vicine alla rivolta; una fazione ricca la abbassa di un livello
## (migliora la lealta' e spende il tesoro in eccesso). Il livello previsto usa l'ultimo calcolo della lealta'
## (`ProvinceState.last_loyalty`): somma senza il termine della tassa piu' il termine del livello.
static func plan_taxes(plan: AiPlan) -> void:
	var state := plan.state
	var pr := state.rules.province
	var normal := state.rules.default_tax
	var max_level := clampi(roundi(plan.num("tassa_max")), 0, state.rules.tax_multipliers.size() - 1)
	var cap := AiLoyalty.tax_cap(plan)   # 14/12/2026: generali scontenti, niente tasse alte
	if cap >= 0:
		max_level = mini(max_level, cap)
	var threshold := pr.revolt_threshold
	var rich := is_rich(plan)
	var very_rich := rich and float(plan.faction.treasury) > float(plan.reserve) + 2.0 * plan.rules.rich_years * float(plan.income)
	for p in plan.provinces:
		var terms: Dictionary = p.last_loyalty
		if terms.is_empty():
			continue
		var base_sum := int(terms.get("somma", 0)) - int(terms.get("tassa", 0))
		var level := normal
		var current := p.loyalty
		var low_margin := threshold + plan.rules.tax_margin_low
		var high_margin := threshold + plan.rules.tax_margin_high
		if current < low_margin or _predicted(pr, base_sum, normal) < low_margin:
			level = normal - 1
			if current < threshold - 15 or _predicted(pr, base_sum, normal - 1) < threshold:
				level = normal - 2
		else:
			for candidate in range(state.rules.tax_multipliers.size() - 1, normal, -1):
				if candidate <= max_level and current >= low_margin and _predicted(pr, base_sum, candidate) >= high_margin:
					level = candidate
					break
		if rich and level > normal - 1:
			level -= 1
			if very_rich and level > normal - 2:
				level -= 1   # 12/12/2026: con un tesoro enorme la fazione rinuncia a meta' delle tasse (lealta' e crescita)
		level = clampi(mini(level, max_level), 0, state.rules.tax_multipliers.size() - 1)
		if level != p.tax_level:
			plan.record(GameCommands.set_tax(state, plan.id, p.id, level), "tassa %s %d" % [p.id, level])


static func _predicted(pr: ProvinceRules, base_sum: int, level: int) -> int:
	return clampi(base_sum + pr.tax_term(clampi(level, 0, pr.tax_terms.size() - 1)), 0, pr.max_loyalty)


## Fazione ricca: tesoro oltre la riserva piu' `anni_tesoro_alto` anni di reddito.
static func is_rich(plan: AiPlan) -> bool:
	return plan.income > 0 and float(plan.faction.treasury) > float(plan.reserve) + plan.rules.rich_years * float(plan.income)


# --- costruzioni -----------------------------------------------------------------------------------------


## Per ogni provincia con la coda di costruzione vuota, il prossimo livello col punteggio piu' alto:
##   (peso della colonna 9 per il profilo + influenze della colonna 10 + bisogni) x (1 + rumore) / (1 + costo / scala + anni / scala)
## Un edificio con peso zero per il profilo non si costruisce mai (le influenze non lo resuscitano); i bisogni sono il castello
## nelle province minacciate o capitali, la felicita' nelle province vicine alla rivolta, la rendita, il commercio nei porti e,
## per i profili navali, porto e cantiere. Si spende al massimo `quota_costruzioni` del tesoro oltre la riserva, al massimo
## `max_per_anno` costruzioni (o `per_provincia` x province, se di piu'), scegliendo prima il punteggio migliore. Una
## fazione ricca (12/12/2026, Federico: niente oro accumulato senza uso) costruisce in ogni provincia con la coda vuota e
## si accontenta di `punteggio_min_ricco`.
static func plan_buildings(plan: AiPlan) -> void:
	var state := plan.state
	var budget_scale := float(plan.ctx.diff.get("budget", 1.0))
	var available := int(float(plan.faction.treasury - plan.reserve) * clampf(plan.num("quota_costruzioni") * budget_scale, 0.0, 1.0))
	if available <= 0:
		return
	var rich := is_rich(plan)
	var limit := maxi(plan.rules.build_max_per_year, ceili(plan.rules.build_per_province * float(plan.provinces.size())))
	if rich:
		limit = maxi(limit, plan.provinces.size())
	var min_score := minf(plan.rules.build_min_score, plan.rules.build_min_score_rich) if rich else plan.rules.build_min_score
	var candidates: Array[Dictionary] = []
	for i in plan.provinces.size():
		var p := plan.provinces[i]
		if not p.building_queue.is_empty():
			continue
		var option := _best_building(plan, p, available, min_score)
		if not option.is_empty():
			option["i"] = i
			option["k"] = i
			candidates.append(option)
	candidates.sort_custom(before)
	var built := 0
	for c in candidates:
		if built >= limit:
			break
		var cost := int(c["costo"])
		if cost > available:
			continue
		var p2: ProvinceState = plan.provinces[int(c["i"])]
		var family_id := str(c["famiglia"])
		if plan.record(GameCommands.queue_building(state, plan.id, p2.id, family_id), "costruzione %s %s" % [p2.id, family_id]):
			available -= cost
			built += 1


## Migliore costruzione ammessa di una provincia entro `available` denari: {"famiglia", "costo", "score"} oppure {}.
static func _best_building(plan: AiPlan, p: ProvinceState, available: int, min_score: float = -1.0) -> Dictionary:
	var state := plan.state
	var region := state.campaign.region(p.id)
	if region == null:
		return {}
	var scored: Array[Dictionary] = []
	for k in state.buildings.families.size():
		var family: BuildingType = state.buildings.families[k]
		var lv := family.get_level(p.level_of(family.id) + 1)
		if lv == null or not lv.allows_faction(plan.id):
			continue
		var price := state.rules.traits.building_cost(plan.id, lv)   # ADR-089: tratti della fazione
		if price > available:
			continue
		var score := building_score(plan, p, region, family, lv)
		if score >= (plan.rules.build_min_score if min_score < 0.0 else min_score):
			scored.append({"famiglia": family.id, "score": score, "k": k, "costo": price})
	if scored.is_empty():
		return {}
	scored.sort_custom(before)
	# 12/12/2026: si provano tutte (prima solo le 6 migliori: i livelli col punteggio piu' alto erano spesso quelli coi
	# requisiti mancanti, e le province restavano senza costruzioni mentre il tesoro cresceva senza fine). Un livello bloccato
	# da un requisito passa `quota_requisiti` del suo punteggio al primo gradino mancante che si puo' costruire.
	var best: Dictionary = {}
	var buildable := {}
	for s in scored:
		var fam := str(s["famiglia"])
		if not buildable.has(fam):
			buildable[fam] = bool(GameCommands.can_queue_building(state, plan.id, p.id, fam)["ok"])
		if bool(buildable[fam]):
			if best.is_empty() or float(s["score"]) > float(best["score"]):
				best = s
			continue
		if plan.rules.prereq_share <= 0.0:
			continue
		var family: BuildingType = state.buildings.get_family(fam)
		var lv := family.get_level(p.level_of(fam) + 1) if family != null else null
		if lv == null or lv.requires.is_empty():
			continue
		for token in lv.requires[0]:
			var need := state.buildings.resolve(token)
			if need == null or p.level_of(need.family) >= need.level:
				continue
			var step_family: BuildingType = state.buildings.get_family(need.family)
			var step := step_family.get_level(p.level_of(need.family) + 1) if step_family != null else null
			if step == null:
				continue
			if not buildable.has(need.family):
				buildable[need.family] = bool(GameCommands.can_queue_building(state, plan.id, p.id, need.family)["ok"])
			if not bool(buildable[need.family]):
				continue
			var price := state.rules.traits.building_cost(plan.id, step)
			if price > available:
				continue
			var score := float(s["score"]) * plan.rules.prereq_share
			if best.is_empty() or score > float(best["score"]):
				best = {"famiglia": need.family, "score": score, "k": int(s["k"]), "costo": price}
			break
	return best


## Punteggio di un livello di edificio per la fazione (0 se il profilo non lo vuole). Estratto per i test.
static func building_score(plan: AiPlan, p: ProvinceState, region: CampaignData.Region, family: BuildingType, lv: BuildingType.Level) -> float:
	var r := plan.rules
	var weight := lv.ai_weight(plan.profile, -1.0)
	if weight < 0.0:
		weight = r.neutral_weight
	var pr := plan.state.rules.province
	var numerator := 0.0
	if weight > 0.0:
		numerator = weight
		for inf in lv.ai_influences:
			if p.level_of(str(inf["family"])) >= int(inf["level"]):
				numerator += float(inf["bonus"])
	var t: Dictionary = plan.threat.get(p.id, {})
	if family.id == plan.state.rules.combat.castle_family:
		if float(t.get("nemica", 0.0)) > 0.0:
			numerator += r.need_castle
		elif bool(t.get("fronte", false)):
			numerator += r.need_castle * 0.4
		if bool(t.get("capitale", false)):
			numerator += r.need_castle * 0.3
	if lv.happiness > 0 and p.loyalty < pr.revolt_threshold + 15:
		numerator += r.need_loyalty * float(lv.happiness)
	if lv.income > 0:
		numerator += r.need_income * float(lv.income)
	var has_goods := not region.trade_goods.is_empty() or not p.extra_goods.is_empty()
	var goods_factor := r.trade_building_priority if has_goods else 1.0   # ADR-053: costa con merci = rotte che rendono
	if plan.state.rules.trade_families.has(family.id) and region.has_port and p.level_of(plan.state.rules.port_family) > 0:
		numerator += r.need_trade * goods_factor
	if has_goods and region.has_port and family.id == plan.state.rules.port_family and plan.state.rules.sea_trade:
		numerator += r.need_trade * (goods_factor - 1.0)   # PROVVISORIA (ADR-053): il porto apre il commercio marittimo
	if plan.flag("navale") and region.has_port and (family.id == plan.state.rules.port_family or family.has_type("SHIP_PRODUCER")):
		numerator += r.need_port
	if r.need_barracks > 0.0 and unit_families(plan).has(family.id) and recruit_options(plan, p, false).size() < 3:
		numerator += r.need_barracks   # 12/12/2026: provincia che arruola poco o niente: prima le caserme
	if r.need_barracks > 0.0 and role_families(plan).has(family.id) and not missing_roles(plan).is_empty():
		# ADR-235: edifici che sbloccano un ruolo sotto quota (arcieri, scuderie, macchine) dove ancora non si arruola
		var missing := missing_roles(plan)
		for role in (role_families(plan)[family.id] as Dictionary):
			if missing.has(role) and not _province_has_role(plan, p, str(role)):
				numerator += r.need_barracks * float(r.composition.get("bisogno_ruolo", 0.6))
				break
	if r.need_agents > 0.0 and missing_agent_families(plan).has(family.id):
		numerator += r.need_agents   # 13/12/2026: senza bordello o taverna l'IA non aveva mai spie ne' assassini
	if numerator <= 0.0:
		return 0.0
	var noise := 1.0 + (plan.rng.randf() * 2.0 - 1.0) * r.build_noise
	var divisor := 1.0 + float(lv.cost) / r.build_cost_scale + float(maxi(1, lv.build_time)) / r.build_time_scale
	return numerator * noise / divisor


# --- congedo ---------------------------------------------------------------------------------------------


## Congedo (PROVVISORIO, `[congedo]` di ia.cfg; ADR-031): solo con il tesoro sotto zero e il mantenimento oltre il reddito.
## Scioglie con `GameCommands.disband_stacks` al massimo `max_per_anno` pile di terra, finche' il mantenimento rientra nel
## reddito: prima i mercenari, poi le piu' care da mantenere. Restano fuori gli eserciti non liberi (in marcia, assediati,
## assedianti, crociati), le province minacciate e l'ultima pila della fazione in una provincia. Restituisce le pile congedate.
static func plan_disband(plan: AiPlan) -> int:
	var state := plan.state
	if plan.rules.disband_per_year <= 0 or plan.faction.treasury >= 0 or plan.upkeep <= plan.income:
		return 0
	var factor := state.rules.upkeep_multiplier
	var merc_factor := state.rules.mercenaries.upkeep_factor
	var done := 0
	while done < plan.rules.disband_per_year and plan.upkeep > plan.income:
		var left := {}   # provincia -> pile di terra della fazione
		for item in plan.ctx.land_armies_of(plan.id):
			var mine: Army = item
			if state.army(mine.id) != null:
				left[mine.region] = int(left.get(mine.region, 0)) + mine.stacks.size()
		var best := {}
		for item in plan.ctx.land_armies_of(plan.id):
			var a: Army = item
			if state.army(a.id) == null or not plan.is_free(a) or int(left.get(a.region, 0)) <= 1:
				continue
			var t: Dictionary = plan.threat.get(a.region, {})
			if t.is_empty() or float(t.get("nemica", 0.0)) > 0.0 or bool(t.get("assedio", false)):
				continue   # fuori dalle proprie province o sotto minaccia: non si scioglie nulla
			for i in a.stacks.size():
				var st := a.stacks[i]
				var unit := state.units.get_unit(st.unit_id)
				var cost := float(unit.support_cost) if unit != null else 0.0
				if st.mercenary:
					cost *= merc_factor
				var score := cost + (1000000.0 if st.mercenary else 0.0)
				var entry := {"score": score, "k": a.id * 100 + i, "esercito": a.id, "pila": i, "costo": cost}
				if best.is_empty() or before(entry, best):
					best = entry
		if best.is_empty():
			break
		var r := GameCommands.disband_stacks(state, plan.id, int(best["esercito"]), PackedInt32Array([int(best["pila"])]))
		if not plan.record(r, "congeda %d/%d" % [int(best["esercito"]), int(best["pila"])]):
			break
		plan.upkeep -= roundi(float(best["costo"]) * factor)
		done += 1
	return done


# --- reclutamento ----------------------------------------------------------------------------------------


## Reclutamento di terra: budget annuo = `quota_truppe` x reddito (piu' un quarto dell'eccesso se la fazione e' ricca) entro il
## tesoro oltre meta' della riserva (nessuna riserva in difesa disperata); mantenimento totale (con le reclute in coda) entro
## `tetto_mantenimento` x reddito. Le province minacciate vengono prima (minaccia / forza propria), poi la capitale se ha
## meno uomini del minimo, poi le province di frontiera, poi le altre. Unita' scelte con i pesi della colonna 14 per il profilo
## tra quelle reclutabili nella provincia (edifici richiesti, cultura, regione, epoca), con un po' di rumore.
## Restituisce i denari spesi.
static func plan_recruitment(plan: AiPlan) -> int:
	var state := plan.state
	var quota := plan.num("quota_truppe")
	if quota <= 0.0 or plan.income <= 0:
		return 0
	var budget := quota * float(plan.income) * float(plan.ctx.diff.get("budget", 1.0))
	var cap_ratio := plan.num("tetto_mantenimento")
	if is_rich(plan):
		var excess := float(plan.faction.treasury) - float(plan.reserve) - plan.rules.rich_years * float(plan.income)
		budget += plan.rules.rich_spend * excess
		cap_ratio = maxf(cap_ratio, plan.rules.rich_upkeep_cap)
	var floor_reserve := 0.0 if plan.profile == AiProfiles.DESPERATE else float(plan.reserve) * 0.5
	budget = minf(budget, float(plan.faction.treasury) - floor_reserve)
	var support_room := cap_ratio * float(plan.income) - float(plan.upkeep)
	# tetto delle pile di terra (PROVVISORIA, ia.cfg): eserciti e reclute gia' in coda
	var stack_cap := float(plan.rules.stacks_base) + plan.rules.stacks_per_province * float(plan.provinces.size())
	if is_rich(plan):
		stack_cap *= plan.rules.rich_stacks_factor   # 12/12/2026: la ricca spende l'eccesso anche in eserciti piu' grandi
	var stack_room := roundi(stack_cap) - _land_stacks(plan) \
			+ WorldFactions.extra_stacks(plan.id)   # fazioni del mondo con pile in piu' (l'orda dei Mongoli, 02/12/2026)
	# prima delle reclute nuove: le pile decimate tornano all'organico pieno (costo dentro lo stesso budget)
	var spent := plan_retraining(plan, budget)
	# 12/12/2026: una fazione ricca al tetto delle pile sostituisce le pile piu' deboli con truppe migliori
	if stack_room <= 0 and is_rich(plan):
		spent += plan_renewal(plan, budget - float(spent))
	# fase 8d: nelle province minacciate i mercenari arrivano subito (costano di piu', dentro lo stesso budget)
	var hired := plan_mercenaries(plan, budget - float(spent), support_room, stack_room)
	spent += int(hired["costo"])
	support_room -= float(hired["mantenimento"])
	stack_room -= int(hired["pile"])
	var order: Array[Dictionary] = []
	for i in plan.provinces.size():
		var p := plan.provinces[i]
		if p.unit_queue.size() >= plan.rules.recruit_queue_max:
			continue
		order.append({"i": i, "k": i, "score": _recruit_priority(plan, p)})
	order.sort_custom(before)
	var multiplier := state.rules.upkeep_multiplier
	for entry in order:
		var province: ProvinceState = plan.provinces[int(entry["i"])]
		var added := 0
		while added < plan.rules.recruit_per_province and budget - float(spent) > 0.0 and support_room > 0.0 and stack_room > 0:
			var unit := pick_unit(plan, province, budget - float(spent), support_room, false)
			if unit == null:
				break
			if not bool(GameCommands.can_queue_unit(state, plan.id, province.id, unit.id)["ok"]):
				break
			if not plan.record(GameCommands.queue_unit(state, plan.id, province.id, unit.id), "recluta %s %s" % [province.id, unit.id]):
				break
			spent += state.rules.traits.unit_cost(plan.id, unit)   # ADR-089
			count_role(plan, unit)
			var unit_upkeep := float(unit.support_cost) * multiplier * state.rules.traits.upkeep_factor(plan.id, unit)
			support_room -= unit_upkeep
			plan.upkeep += roundi(unit_upkeep)
			if not unit.is_ship():
				stack_room -= 1
			added += 1
	return spent


## Rinnovo (12/12/2026, richiesta di Federico: «che le IA non restino bloccate, continuino a migliorarsi»): una fazione ricca
## al tetto delle pile congeda ogni anno fino a `rinnovo_per_anno` pile deboli (forza della pila piena) ferme in province
## proprie al sicuro e mette in coda, nella provincia che la offre e ha posto, la truppa piu' forte che puo' arruolare se
## e' almeno `rinnovo_margine` piu' forte (provincia senza nemici dentro, non assediata, minaccia vicina non superiore alle
## proprie forze). Il congedo non crea mercenari. Restano fuori crociate, eserciti in marcia, guardie
## dei generali, unita' uniche e d'elite e mercenari. Restituisce i denari spesi.
static func plan_renewal(plan: AiPlan, budget: float) -> int:
	var state := plan.state
	if plan.rules.renew_per_year <= 0 or budget <= 0.0:
		return 0
	# truppa piu' forte di ogni provincia propria non assediata (le reclute nascono anche lontano dalla pila che sostituiscono)
	var sources: Array[Dictionary] = []
	for p in plan.provinces:
		if state.is_besieged(p.id):
			continue
		var top: UnitType = null
		var top_strength := 0.0
		for u in recruit_options(plan, p, false):
			if u.unique or float(state.rules.traits.unit_cost(plan.id, u)) > budget:
				continue
			var sv := full_strength(state, plan.id, u)
			if sv > top_strength:
				top_strength = sv
				top = u
		if top != null:
			sources.append({"provincia": p.id, "unita": top, "forza": top_strength})
	if sources.is_empty():
		return 0
	sources.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["forza"]) > float(b["forza"]))
	var best_strength := float(sources[0]["forza"])
	var candidates: Array[Dictionary] = []
	var k := 0
	for item in plan.ctx.land_armies_of(plan.id):
		var a: Army = item
		if a.is_crusade() or not a.path.is_empty() or state.is_besieged(a.region):
			continue
		var p := state.province(a.region)
		var threat: Dictionary = plan.threat.get(a.region, {})
		if p == null or p.owner != plan.id or float(threat.get("qui", 0.0)) > 0.0 or bool(threat.get("assedio", false)) \
				or float(threat.get("nemica", 0.0)) > float(threat.get("propria", 0.0)):
			continue   # nemici nella provincia, assedio o minaccia piu' forte delle forze vicine: qui non si congeda
		for st in a.stacks:
			var u := state.units.get_unit(st.unit_id)
			if u == null or u.unique or u.elite or u.is_ship() or st.mercenary:
				continue
			if GeneralUnits.general_of(state, a, st) != null:
				continue   # la guardia di un generale e' lui: non si congeda
			var mine := full_strength(state, plan.id, u)
			if best_strength < mine * (1.0 + plan.rules.renew_margin):
				continue
			candidates.append({"army": a.id, "pila": st, "forza": mine, "score": best_strength - mine, "k": k})
			k += 1
	candidates.sort_custom(before)
	var spent := 0
	var done := 0
	for c in candidates:
		if done >= plan.rules.renew_per_year:
			break
		# la provincia con la truppa piu' forte che ha ancora posto in coda e la paga
		var source: Dictionary = {}
		for src in sources:
			var sp := state.province(str(src["provincia"]))
			var cost_try := state.rules.traits.unit_cost(plan.id, src["unita"])
			if sp.unit_queue.size() >= plan.rules.recruit_queue_max or float(spent + cost_try) > budget:
				continue
			if float(src["forza"]) < float(c["forza"]) * (1.0 + plan.rules.renew_margin):
				break
			source = src
			break
		if source.is_empty():
			continue
		var unit: UnitType = source["unita"]
		var province := state.province(str(source["provincia"]))
		var army := state.army(int(c["army"]))
		if army == null:
			continue
		var index := army.stacks.find(c["pila"])
		if index < 0:
			continue
		if not bool(GameCommands.can_queue_unit(state, plan.id, province.id, unit.id)["ok"]):
			continue
		if not plan.record(GameCommands.disband_stacks(state, plan.id, army.id, PackedInt32Array([index]), false), "rinnovo: congedo %s" % str((c["pila"] as UnitStack).unit_id)):
			continue
		if plan.record(GameCommands.queue_unit(state, plan.id, province.id, unit.id), "rinnovo: recluta %s %s" % [province.id, unit.id]):
			spent += state.rules.traits.unit_cost(plan.id, unit)
		done += 1
	return spent


## Famiglie di edifici che sbloccano un tipo di agente (spia, assassino, emissario) che la fazione oggi non puo' arruolare
## in nessuna provincia: bordello, taverna, palazzo reale. Banco degli agenti del 13/12/2026: in 99 anni di partita le IA
## non avevano reclutato una sola spia o un solo assassino, perche' nessuna costruiva bordelli e taverne.
static func missing_agent_families(plan: AiPlan) -> Dictionary:
	var state := plan.state
	var key := "%d|%s|%d|%d" % [state.get_instance_id(), plan.id, state.year, plan.provinces.size()]
	if _agent_need_cache.has(key):
		return _agent_need_cache[key]
	if _agent_need_cache.size() > 512:
		_agent_need_cache.clear()
	var out := {}
	for type_name in [AgentState.SPY, AgentState.ASSASSIN, AgentState.EMISSARY]:
		var families := {}
		var possible := false
		for u in plan.ctx.units_of_type(type_name):
			var unit: UnitType = u
			if not unit.allows_faction(plan.id) or not unit.available_in_period(state.era):
				continue
			for group in unit.requires:
				for token in group:
					var lv := state.buildings.resolve(token)
					if lv != null:
						families[lv.family] = true
			for p in plan.provinces:
				if GameCommands.requirements_met(unit.requires, p, state.buildings):
					possible = true
					break
		if not possible:
			out.merge(families)
	_agent_need_cache[key] = out
	return out


## Famiglie di edifici richieste da almeno una truppa di terra della fazione (caserme, scuderie, botteghe d'armi...).
static func unit_families(plan: AiPlan) -> Dictionary:
	var state := plan.state
	var key := "%d|%d|%s" % [state.units.get_instance_id(), state.buildings.get_instance_id(), plan.id]
	if _family_cache.has(key):
		return _family_cache[key]
	var out := {}
	for u in state.units.land_for(plan.id):
		for group in u.requires:
			for token in group:
				var lv := state.buildings.resolve(token)
				if lv != null:
					out[lv.family] = true
	_family_cache[key] = out
	return out


## Forza di una pila piena dell'unita' per la fazione (tratti compresi), come nelle battaglie.
static func full_strength(state: GameState, faction_id: String, u: UnitType) -> float:
	return Combat.stack_strength(state, UnitStack.new(u.id, u.men, 0)) * state.rules.traits.strength_factor(faction_id, u)


## Mercenari (PROVVISORIO, `[mercenari]` di ia.cfg): nelle province proprie minacciate da forze nemiche (le piu' minacciate prima)
## assolda le compagnie presenti con GameCommands.hire_mercenary, al massimo `max_per_anno`, finche' costo (`budget`), mantenimento
## (`support_room`) e tetto delle pile (`stack_room`) lo permettono. Restituisce {"costo", "mantenimento", "pile"}.
static func plan_mercenaries(plan: AiPlan, budget: float, support_room: float, stack_room: int) -> Dictionary:
	var state := plan.state
	var out := {"costo": 0, "mantenimento": 0.0, "pile": 0}
	if plan.rules.merc_per_year <= 0 or budget <= 0.0 or state.mercenaries.is_empty():
		return out
	var targets: Array[Dictionary] = []
	var k := 0
	for p in plan.provinces:
		if not state.mercenaries.has(p.id):
			continue
		var priority := _recruit_priority(plan, p)
		if priority < 1000.0:   # solo dove ci sono forze nemiche
			continue
		targets.append({"id": p.id, "score": priority, "k": k})
		k += 1
	targets.sort_custom(before)
	var factor := state.rules.mercenaries.upkeep_factor * state.rules.upkeep_multiplier
	var hired := 0
	for t in targets:
		var pid := str(t["id"])
		var i := 0
		while hired < plan.rules.merc_per_year and i < (state.mercenaries.get(pid, []) as Array).size():
			var company: Dictionary = state.mercenaries[pid][i]
			var unit := state.units.get_unit(str(company.get("unita", "")))
			var cost := state.rules.mercenaries.hire_cost(unit.cost) if unit != null else 0
			var upkeep := float(unit.support_cost) * factor if unit != null else 0.0
			if unit == null or float(int(out["costo"]) + cost) > budget or upkeep > support_room - float(out["mantenimento"]) or int(out["pile"]) >= stack_room:
				i += 1
				continue
			if not plan.record(GameCommands.hire_mercenary(state, plan.id, pid, i), "mercenari %s %s" % [pid, unit.id]):
				i += 1
				continue
			out["costo"] = int(out["costo"]) + cost
			out["mantenimento"] = float(out["mantenimento"]) + upkeep
			out["pile"] = int(out["pile"]) + 1
			plan.upkeep += roundi(upkeep)
			hired += 1
	return out


## Riaddestramento (PROVVISORIO, `[riaddestramento]` di ia.cfg): le pile con meno di `soglia_ia` dell'organico pieno degli eserciti
## di terra fermi nelle province della fazione (`GameCommands.retrain_options`: niente assedio, mercenari, ordini militari) si
## riaddestrano con `GameCommands.order_retrain`, nell'ordine di priorita' del reclutamento (province minacciate prima) e poi della
## pila piu' decimata, finche' il costo sta nel `budget` del reclutamento. Restituisce i denari spesi (da contare nel budget).
static func plan_retraining(plan: AiPlan, budget: float) -> int:
	var state := plan.state
	var threshold := plan.rules.retrain_threshold
	if threshold <= 0.0 or budget <= 0.0 or state.rules.retrain.max_per_province <= 0:
		return 0
	var candidates: Array[Dictionary] = []
	var k := 0
	for item in plan.ctx.land_armies_of(plan.id):
		var a: Army = item
		var options := GameCommands.retrain_options(state, plan.id, a.id)
		if not bool(options["ok"]):
			continue
		var province := state.province(a.region)
		var priority := _recruit_priority(plan, province)
		var piles: Array = options["pile"]
		for entry in piles:
			var e: Dictionary = entry
			if not bool(e["si_puo"]) or int(e["pieni"]) <= 0:
				continue
			var fraction := float(int(e["uomini"])) / float(int(e["pieni"]))
			if fraction >= threshold:
				continue
			candidates.append({"army": a.id, "indice": int(e["indice"]), "costo": int(e["costo"]), "score": priority + (1.0 - fraction), "k": k})
			k += 1
	candidates.sort_custom(before)
	var spent := 0
	for c in candidates:
		var cost := int(c["costo"])
		if float(spent + cost) > budget:
			continue
		var army: Army = state.army(int(c["army"]))
		if army == null or RetrainProcessor.orders_in(state, army.region) >= state.rules.retrain.max_per_province:
			continue
		var result := GameCommands.order_retrain(state, plan.id, army.id, PackedInt32Array([int(c["indice"])]))
		if plan.record(result, "riaddestra %s esercito %d pila %d" % [army.region, army.id, int(c["indice"])]):
			spent += int(result["costo"])
	return spent


## Pile di terra della fazione, contate in pile piene equivalenti (uomini / uomini base dell'unita'): pile decimate da
## battaglie o peste contano meno, cosi' la fazione puo' rimpiazzarle. Piu' le truppe in coda (non navi, non agenti).
static func _land_stacks(plan: AiPlan) -> int:
	var equivalent := 0.0
	for item in plan.ctx.land_armies_of(plan.id):
		var a: Army = item
		for st in a.stacks:
			var base := plan.state.units.get_unit(st.unit_id)
			var full := maxi(1, base.men if base != null else st.men)
			equivalent += minf(1.0, float(st.men) / float(full))
	var total := ceili(equivalent)
	for p in plan.provinces:
		for q in p.unit_queue:
			var u := plan.state.units.get_unit(q.key)
			if u != null and u.is_military() and not u.is_ship():
				total += 1
	return total


## Priorita' di una provincia nel reclutamento: minacciata (1000 + minaccia / forza propria), capitale scoperta (800), fronte (300),
## altre (100).
static func _recruit_priority(plan: AiPlan, p: ProvinceState) -> float:
	var t: Dictionary = plan.threat.get(p.id, {})
	var enemy := float(t.get("nemica", 0.0))
	if enemy > 0.0:
		return 1000.0 + 10.0 * enemy / (float(t.get("propria", 0.0)) + 1.0)
	if AiCampaign.staging_regions(plan.faction).has(p.id):
		return float(plan.rules.campaign.get("priorita_raccolta", 900.0))   # «IA competitiva»: raccolta di una campagna
	if bool(t.get("capitale", false)) and _men_in(plan, p.id) < plan.rules.capital_min_men:
		return 800.0
	if bool(t.get("fronte", false)):
		return 300.0
	return 100.0


static func _men_in(plan: AiPlan, region_id: String) -> int:
	var total := 0
	for item in plan.ctx.armies_at(region_id):
		var a: Army = item
		if a.faction == plan.id:
			total += a.men_total()
	return total


## Unita' scelta per la provincia: quella col punteggio piu' alto (peso x rumore) tra le reclutabili entro budget e mantenimento;
## null se non ce n'e'. `ships` sceglie tra le navi invece che tra le truppe di terra.
static func pick_unit(plan: AiPlan, p: ProvinceState, budget: float, support_room: float, ships: bool) -> UnitType:
	var best: UnitType = null
	var best_score := 0.0
	var multiplier := plan.state.rules.upkeep_multiplier
	var traits := plan.state.rules.traits   # ADR-089
	# «IA competitiva» §3.5: il peso dei file (gusto del periodo) si combina con la forza per denaro (costo + 4 anni di
	# mantenimento): punteggio = (peso / peso massimo)^(1 - e) x (efficienza / efficienza massima)^e, e = peso_efficienza
	var e := clampf(float(plan.rules.campaign.get("peso_efficienza", 0.5)), 0.0, 1.0)
	var rows: Array[Dictionary] = []
	var max_w := 0.0
	var max_eff := 0.0
	for u in recruit_options(plan, p, ships):
		if float(traits.unit_cost(plan.id, u)) > budget or float(u.support_cost) * multiplier * traits.upkeep_factor(plan.id, u) > support_room:
			continue
		var w := u.ai_weight(plan.profile, -1.0)
		if w < 0.0:
			w = plan.rules.neutral_weight
		if w <= 0.0:
			continue
		var eff := unit_efficiency(plan.state, plan.id, u)
		rows.append({"u": u, "w": w, "eff": eff})
		max_w = maxf(max_w, w)
		max_eff = maxf(max_eff, eff)
	for row in rows:
		var u: UnitType = row["u"]
		var base := pow(float(row["w"]) / maxf(max_w, 0.0001), 1.0 - e) * pow(float(row["eff"]) / maxf(max_eff, 0.0001), e)
		var score := base * (1.0 + (plan.rng.randf() * 2.0 - 1.0) * plan.rules.recruit_noise)
		if not ships:
			score *= role_factor(plan, u)   # ADR-235: quote di fanteria, tiro, cavalleria e macchine
		if score > best_score:
			best_score = score
			best = u
	return best


static var _efficiency_cache := {}


## Forza per denaro di un'unita' per la fazione: forza della pila piena (formula di `Combat`, tratti compresi) / (costo +
## 4 anni di mantenimento). Memorizzata per tabella, fazione e unita'.
static func unit_efficiency(state: GameState, faction_id: String, u: UnitType) -> float:
	var key := "%d|%s|%s|%s" % [state.units.get_instance_id(), faction_id, u.id, state.rules.combat.roles.on]
	if _efficiency_cache.has(key):
		return float(_efficiency_cache[key])
	var strength := CombatRoles.recruit_value(state, faction_id, u)   # ADR-235: urto, tiro e paura contano come in battaglia
	var cost := float(state.rules.traits.unit_cost(faction_id, u)) + 4.0 * float(u.support_cost) * state.rules.upkeep_multiplier
	var eff := strength / maxf(1.0, cost)
	if _efficiency_cache.size() > 20000:
		_efficiency_cache.clear()
	_efficiency_cache[key] = eff
	return eff


## Unita' (truppe di terra o navi) che la fazione puo' reclutare nella provincia, senza guardare costo e mantenimento:
## fazione, epoca, regione, cultura, edifici richiesti, uomini. In ordine del file. Memorizzate (funzione di tabella, fazione,
## provincia, epoca ed edifici).
static func recruit_options(plan: AiPlan, p: ProvinceState, ships: bool) -> Array[UnitType]:
	var state := plan.state
	var key := "%d|%s|%s|%s|%s|%s" % [state.units.get_instance_id(), plan.id, p.id, state.era, "N" if ships else "T", str(p.buildings)]
	if _option_cache.has(key):
		var cached: Array = _option_cache[key]
		var again: Array[UnitType] = []
		for item in cached:
			again.append(item)
		return again
	var region := state.campaign.region(p.id)
	var out: Array[UnitType] = []
	if region != null and (not ships or region.has_port):
		var culture := GameCommands.culture_key(region.culture)
		var pool: Array[UnitType] = state.units.ships_for(plan.id) if ships else state.units.land_for(plan.id)
		for u in pool:
			if u.men <= 0 or not u.available_in_period(state.era) or not u.allows_region(region.id) or not u.allows_culture(culture):
				continue
			if GameCommands.requirements_met(u.requires, p, state.buildings):
				out.append(u)
	if _option_cache.size() > 6000:
		_option_cache.clear()
	_option_cache[key] = out
	return out


# --- composizione degli eserciti (ADR-235) ---------------------------------------------------------------------------


## Pile di terra della fazione per ruolo (CombatRoles.ROLES): eserciti propri (crociate escluse) e reclute in coda nelle sue
## province. Calcolate una volta per piano; `count_role` le aggiorna a ogni recluta messa in coda.
static func role_counts(plan: AiPlan) -> Dictionary:
	if not plan.role_counts.is_empty():
		return plan.role_counts
	var out := {}
	for r in CombatRoles.ROLES:
		out[r] = 0
	var state := plan.state
	for a in state.armies:
		if a.faction != plan.id or a.is_fleet or a.is_crusade():
			continue
		for st in a.stacks:
			var role := CombatRoles.role_of(state.units.get_unit(st.unit_id))
			if out.has(role):
				out[role] = int(out[role]) + 1
	for p in plan.provinces:
		for item in p.unit_queue:
			var role := CombatRoles.role_of(state.units.get_unit(item.key))
			if out.has(role):
				out[role] = int(out[role]) + 1
	plan.role_counts = out
	return out


static func count_role(plan: AiPlan, unit: UnitType) -> void:
	var counts := role_counts(plan)
	var role := CombatRoles.role_of(unit)
	if counts.has(role):
		counts[role] = int(counts[role]) + 1
	plan.missing_roles_cache = null


## Vero se la fazione ha bisogno di macchine d'assedio: una campagna in corso contro una provincia con castello, o un
## assedio suo in corso.
static func wants_engines(plan: AiPlan) -> bool:
	var state := plan.state
	for camp in plan.faction.ai_campaigns:
		if Combat.castle_level(state, str(camp.get("bersaglio", ""))) > 0:
			return true
	for key in state.sieges:
		var siege: SiegeState = state.sieges[key]
		if siege.faction == plan.id:
			return true
	return false


## Quanti eserciti in campagna (o assedi) contano per il tetto delle macchine.
static func _engine_slots(plan: AiPlan) -> int:
	var n := plan.faction.ai_campaigns.size()
	for key in plan.state.sieges:
		var siege: SiegeState = plan.state.sieges[key]
		if siege.faction == plan.id:
			n += 1
	return maxi(1, n)


## Moltiplicatore del punteggio di una truppa per la composizione: (quota del ruolo / quota attuale), tra fattore_min e
## fattore_max, alla potenza `forza`. Ruolo con quota 0 = escluso. Macchine solo se servono (`wants_engines`) e non oltre
## `macchine_per_campagna` pile per campagna o assedio. Con la composizione spenta vale 1.
static func role_factor(plan: AiPlan, unit: UnitType) -> float:
	var comp: Dictionary = plan.rules.composition
	if not bool(comp.get("attiva", true)):
		return 1.0
	var role := CombatRoles.role_of(unit)
	if role == "":
		return 1.0
	var counts := role_counts(plan)
	if role == CombatRoles.ROLE_ENGINE:
		if not wants_engines(plan) or int(counts[role]) >= int(comp.get("macchine_per_campagna", 2)) * _engine_slots(plan):
			return 0.0
	var quota := float(comp.get(role, 0.0))
	if quota <= 0.0:
		return 0.0
	var total := 0
	for r in counts:
		total += int(counts[r])
	var share := float(counts[role]) / float(maxi(1, total))
	var f := clampf(quota / maxf(share, 0.01), float(comp.get("fattore_min", 0.25)), float(comp.get("fattore_max", 3.0)))
	return pow(f, float(comp.get("forza", 1.0)))


## Ruoli sotto quota (quota attuale < quota x 0,7), per gli edifici che li sbloccano. Macchine solo se servono.
static func missing_roles(plan: AiPlan) -> Dictionary:
	if plan.missing_roles_cache != null:
		return plan.missing_roles_cache
	var comp: Dictionary = plan.rules.composition
	var out := {}
	plan.missing_roles_cache = out
	if not bool(comp.get("attiva", true)):
		return out
	var counts := role_counts(plan)
	var total := 0
	for r in counts:
		total += int(counts[r])
	for r in CombatRoles.ROLES:
		var quota := float(comp.get(r, 0.0))
		if quota <= 0.0 or (r == CombatRoles.ROLE_ENGINE and not wants_engines(plan)):
			continue
		if float(counts[r]) / float(maxi(1, total)) < quota * 0.7:
			out[r] = true
	return out


static var _role_family_cache := {}


## Famiglie di edifici -> ruoli delle truppe della fazione che le richiedono.
static func role_families(plan: AiPlan) -> Dictionary:
	var state := plan.state
	var key := "%d|%d|%s" % [state.units.get_instance_id(), state.buildings.get_instance_id(), plan.id]
	if _role_family_cache.has(key):
		return _role_family_cache[key]
	var out := {}
	for u in state.units.land_for(plan.id):
		var role := CombatRoles.role_of(u)
		if role == "":
			continue
		for group in u.requires:
			for token in group:
				var lv := state.buildings.resolve(token)
				if lv != null:
					if not out.has(lv.family):
						out[lv.family] = {}
					(out[lv.family] as Dictionary)[role] = true
	_role_family_cache[key] = out
	return out


## Vero se nella provincia si arruola gia' almeno una truppa del ruolo.
static func _province_has_role(plan: AiPlan, p: ProvinceState, role: String) -> bool:
	for u in recruit_options(plan, p, false):
		if CombatRoles.role_of(u) == role:
			return true
	return false
