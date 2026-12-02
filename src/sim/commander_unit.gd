class_name CommanderUnit
extends RefCounted
## Unita' del comandante (02/12/2026, Federico: «i generali non sono legati alla loro unita', ma dovrebbero, come Darkos ad
## Ankalagon»). L'originale lega il generale a un'unita' precisa; qui la si ricava dai dati (`index`) ed e' la carta con il
## pennacchio del comandante. Regole in GameCommands: separata dall'esercito porta con se' il generale, passa in un altro
## esercito solo se questo non ha comandante (e il generale la segue), non si congeda; «Fraziona» e la barricata parziale
## la lasciano con lui.


## Pila in cui combatte il comandante dell'esercito, -1 se non ha comandante o pile: la prima pila la cui unita' e' indicata
## come adatta a un generale (colonna 9: PREFERRED, poi OK, poi le altre), a parita' la piu' costosa, poi la prima. Le unita' a
## cavallo vengono prima di tutte (ADR-114: il capo combatte con la guardia a cavallo), l'unita' unica (Ankalagon) per prima.
static func index(state: GameState, army: Army) -> int:
	if army == null or army.stacks.is_empty() or army.is_fleet or state.commander_of(army.id) == null:
		return -1
	var best := -1
	var best_score := -1
	for i in army.stacks.size():
		var unit := state.units.get_unit(army.stacks[i].unit_id) if state.units != null else null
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
		var score := rank * 1000000 + mini(cost, 999999)
		if score > best_score:
			best_score = score
			best = i
	return best


## Vero se la pila non si stacca dal comandante: la sua unita' (`index`) o la guardia unica del re (Ankalagon).
static func is_bound(state: GameState, army: Army, stack: UnitStack) -> bool:
	if AurorUnits.is_bound_to_king(state, army, stack):
		return true
	var i := index(state, army)
	return i >= 0 and army.stacks[i] == stack
