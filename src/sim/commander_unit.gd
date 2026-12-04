class_name CommanderUnit
extends RefCounted
## Unita' del comandante (02/12/2026, Federico: «i generali non sono legati alla loro unita', ma dovrebbero, come Darkos ad
## Ankalagon»). Dal 04/12/2026 il legame e' nei dati (`UnitStack.general`, GeneralUnits): ogni generale ha la sua pila, la
## segue ovunque e in un esercito ne possono stare piu' d'uno; qui restano la pila del comandante e il punteggio di adatta.


## Pila in cui combatte il comandante dell'esercito, -1 se non ha comandante o pile. Dal 04/12/2026 e' la pila legata a
## lui (`UnitStack.general`, GeneralUnits); senza legame (prima di GeneralUnits.sync) la piu' adatta secondo `score`.
static func index(state: GameState, army: Army) -> int:
	if army == null or army.stacks.is_empty() or army.is_fleet:
		return -1
	var lead := state.commander_of(army.id)
	if lead == null:
		return -1
	var own := GeneralUnits.stack_of(army, lead)
	if own >= 0:
		return own
	var best := -1
	var best_score := -1
	for i in army.stacks.size():
		var value := score(state, army.stacks[i])
		if army.stacks[i].general > 0:
			value -= 1000000000   # l'unita' di un altro generale solo se non c'e' altro
		if value > best_score:
			best_score = value
			best = i
	return best


## Quanto una pila e' adatta a un generale: unita' indicata per i generali (colonna 9: PREFERRED, poi OK, poi le altre), a
## parita' la piu' costosa. Le unita' a cavallo prima di tutte (ADR-114: il capo combatte con la guardia a cavallo), l'unita'
## unica (Ankalagon) per prima.
static func score(state: GameState, stack: UnitStack) -> int:
	var unit := state.units.get_unit(stack.unit_id) if state.units != null else null
	var rank := 1
	var cost := 0
	if unit != null:
		cost = unit.cost
		match unit.general_candidate:
			"PREFERRED":
				rank = 3
			"OK":
				rank = 2
			"DISCOURAGED":
				rank = 0
	if unit != null and HistoricalLimits.is_mounted(unit):
		rank += 10
	if unit != null and unit.unique:
		rank += 100   # Ankalagon: la carta di Darkos e' il suo drago
	return rank * 1000000 + mini(cost, 999999)


## Vero se la pila e' l'unita' del comandante dell'esercito (resta con lui in «Fraziona», barricata parziale, presidio
## dell'IA) o la guardia unica del re (Ankalagon).
static func is_bound(state: GameState, army: Army, stack: UnitStack) -> bool:
	if AurorUnits.is_bound_to_king(state, army, stack):
		return true
	var i := index(state, army)
	return i >= 0 and army.stacks[i] == stack
