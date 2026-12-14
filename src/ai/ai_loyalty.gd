class_name AiLoyalty
extends RefCounted
## Fedelta' dei generali curata dall'IA (14/12/2026, richiesta di Federico: le guerre civili distruggevano Spagna, Francia e
## Inghilterra perche' l'IA non faceva nulla per i generali scontenti). Fa cio' che il manuale consiglia al giocatore (p33, p53):
## titoli di governatore e cariche di Stato ai generali a rischio (danno subito lealta'), tasse non alte quando i generali sono
## scontenti, nozze con le principesse e, durante il malcontento, l'assassino contro il promotore. Ogni ordine passa da
## GameCommands come per il giocatore (ADR-012); le regole del gioco restano le stesse per tutti (ADR-015). Parametri in
## ia.cfg [fedelta], PROVVISORI.


## A rischio: lealta' efficace entro `lealta_rischio` (non il capo, maggiorenne, generale o principe).
static func at_risk(plan: AiPlan, c: Character) -> bool:
	if not bool(plan.rules.loyalty.get("attiva", true)) or c == null or not c.alive:
		return false
	if c.role != Character.ROLE_GENERAL and c.role != Character.ROLE_PRINCE:
		return false
	if not c.can_command(plan.state.rules.dynasty, plan.state.year):
		return false
	return c.effective(Character.ATTR_LOYALTY, plan.state.rules, plan.state.campaign) <= int(plan.rules.loyalty.get("lealta_rischio", 5))


## Pericolo di un generale a rischio: piu' e' sleale, piu' stelle ha e piu' uomini comanda, piu' e' pericoloso (il promotore
## della guerra civile e' un generale forte e sleale, manuale p33).
static func danger(plan: AiPlan, c: Character) -> float:
	var state := plan.state
	var loyalty := c.effective(Character.ATTR_LOYALTY, state.rules, state.campaign)
	var gap := float(int(plan.rules.loyalty.get("lealta_rischio", 5)) + 1 - loyalty)
	var men := 0
	var a := state.army(c.army) if c.army > 0 else null
	if a != null and a.faction == c.faction:
		men = a.men_total()
	return gap * (1.0 + float(c.stars(state.rules, state.campaign))) * (1.0 + float(men) / 1000.0)


## Crisi di fedelta': malcontento in corso (preavviso della guerra civile) o condizioni gia' presenti. Calcolata una volta per anno.
static func crisis(plan: AiPlan) -> bool:
	if plan.loyalty_crisis < 0:
		var on := false
		if bool(plan.rules.loyalty.get("attiva", true)):
			on = plan.faction.civil_unrest >= 0 \
				or str(ProvinceProcessor.civil_war_trigger(plan.state, plan.id, plan.state.year)["motivo"]) != ""
		plan.loyalty_crisis = 1 if on else 0
	return plan.loyalty_crisis == 1


## Generali a rischio della fazione, dal piu' pericoloso.
static func risky(plan: AiPlan, chars: Array) -> Array[Character]:
	var rows: Array[Dictionary] = []
	for item in chars:
		var c: Character = item
		if c.faction == plan.id and at_risk(plan, c):
			rows.append({"c": c, "score": danger(plan, c), "k": c.id})
	rows.sort_custom(AiEconomy.before)
	var out: Array[Character] = []
	for r in rows:
		out.append(r["c"])
	return out


## Tassa massima in crisi di fedelta': la normale (le tasse alte logorano i generali senza titolo, province.cfg). -1 = nessun tetto.
static func tax_cap(plan: AiPlan) -> int:
	if not bool(plan.rules.loyalty.get("tasse_in_crisi", true)) or not crisis(plan):
		return -1
	return plan.state.rules.default_tax


## Rotazione dei titoli in crisi: se il generale a rischio piu' pericoloso non ha titolo e non ci sono province libere, lo riceve
## la provincia del governatore piu' leale (almeno `lealta_rotazione`), che lo perde (calo di lealta' della revoca). Al massimo
## `rotazioni_per_anno` titoli e `rotazioni_per_anno` cariche.
static func rotate(plan: AiPlan, chars: Array) -> void:
	var state := plan.state
	var limit := int(plan.rules.loyalty.get("rotazioni_per_anno", 1))
	if limit <= 0 or not crisis(plan):
		return
	var min_holder := int(plan.rules.loyalty.get("lealta_rotazione", 8))
	var titles := 0
	var offices := 0
	for c in risky(plan, chars):
		if titles < limit and c.title == "":
			var holder := _most_loyal(plan, chars, min_holder, true)
			if holder != null and plan.record(GameCommands.assign_title(state, plan.id, c.id, holder.title), "fedelta': titolo %s %d -> %d" % [holder.title, holder.id, c.id]):
				plan.ctx.governors[c.title] = c
				titles += 1
				continue
		if offices < limit and c.office == "":
			var holder2 := _most_loyal(plan, chars, min_holder, false)
			if holder2 != null:
				var building := holder2.office
				if plan.record(GameCommands.assign_office(state, plan.id, c.id, building), "fedelta': carica %s %d -> %d" % [building, holder2.id, c.id]):
					offices += 1
		if titles >= limit and offices >= limit:
			return


## Il titolare (di un titolo o di una carica) piu' leale, non a rischio, con lealta' almeno `min_loyalty`; null se nessuno.
static func _most_loyal(plan: AiPlan, chars: Array, min_loyalty: int, title: bool) -> Character:
	var state := plan.state
	var best: Character = null
	var best_loyalty := min_loyalty - 1
	for item in chars:
		var c: Character = item
		if not c.alive or c.faction != plan.id or c.role == Character.ROLE_LEADER:
			continue
		if (title and c.title == "") or (not title and c.office == ""):
			continue
		var loyalty := c.effective(Character.ATTR_LOYALTY, state.rules, state.campaign)
		if loyalty > best_loyalty or (loyalty == best_loyalty and best != null and c.id < best.id):
			best = c
			best_loyalty = loyalty
	return best


## Probabilita' che una principessa libera sposi un generale poco leale: in crisi `prob_nozze_crisi` (e prima delle alleanze).
static func bride_chance(plan: AiPlan) -> float:
	if crisis(plan):
		return float(plan.rules.loyalty.get("prob_nozze_crisi", 1.0))
	return plan.rules.marriage_prob
