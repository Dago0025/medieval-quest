class_name GeneralUnits
extends RefCounted
## Generale legato alla sua unita' (04/12/2026, Federico: «ogni unita' che diventa generale d'armata sviluppa un generale
## costituito dalla sua unita': se la tiro via da un esercito non deve cambiare unita' o ruolo»). Supera la parte di ADR-181
## che ricavava l'unita' del comandante ogni volta.
##
## - Ogni personaggio in un esercito di terra ha la sua pila: `UnitStack.general` = id del personaggio. La pila e' lui: dove
##   va la pila (separata, passata in un altro esercito, unita) va il personaggio (`move_with`).
## - In un esercito possono stare piu' generali, ciascuno con la sua unita'; comanda quello con la precedenza piu' alta
##   (`precedence`): il capo, poi chi e' stato scelto per il comando (`Army.leader_pick`), l'erede, poi le stelle.
## - `sync` rimette d'accordo pile e personaggi dopo ogni passaggio che sposta qualcuno senza passare di qui (successione,
##   prigionia, guardie, salvataggi di prima): toglie i legami non piu' validi e da' un'unita' a chi non ce l'ha, la piu'
##   adatta tra le pile libere dell'esercito (`CommanderUnit.score`). Le unita' uniche (Ankalagon) vanno solo al capo.


## Precedenza nel comando di `c` dentro l'esercito `army`: piu' alta comanda. A parita', l'id minore (ordine dei personaggi).
static func precedence(state: GameState, c: Character, army: Army) -> int:
	var rank := 0
	if c.role == Character.ROLE_LEADER:
		rank = 4000
	elif army != null and army.leader_pick == c.id:
		rank = 3000
	elif c.role == Character.ROLE_HEIR:
		rank = 2000
	var stars := state.stars_of(c) if state != null else 0
	rank += clampi(stars, 0, 99) * 10
	if c.royal_blood:
		rank += 5
	return rank * 100000 - mini(c.id, 99999)


## Indice della pila del personaggio nell'esercito, -1 se non ne ha una.
static func stack_of(army: Army, c: Character) -> int:
	if army == null or c == null:
		return -1
	for i in army.stacks.size():
		if army.stacks[i].general == c.id:
			return i
	return -1


## Personaggio della pila (vivo, della fazione dell'esercito), null se la pila non e' l'unita' di un generale.
static func general_of(state: GameState, army: Army, stack: UnitStack) -> Character:
	if state == null or army == null or stack == null or stack.general <= 0:
		return null
	var c := state.character(stack.general)
	if c == null or not c.alive or c.army != army.id:
		return null
	return c


## Le pile `stacks` sono passate nell'esercito `target`: i loro generali le seguono.
static func move_with(state: GameState, stacks: Array, target: Army) -> void:
	if state == null or target == null:
		return
	for item in stacks:
		var st: UnitStack = item
		if st.general <= 0:
			continue
		var c := state.character(st.general)
		if c == null or not c.alive:
			st.general = 0
			continue
		c.army = target.id
		c.region = target.region


## Riallinea pile e personaggi (vedi in testa). Deterministico: eserciti e personaggi nel loro ordine.
static func sync(state: GameState) -> void:
	if state == null:
		return
	_sync(state, state.armies, true)


## Come `sync`, solo per gli eserciti dati (dopo un comando che sposta pile tra due eserciti: costa poco anche all'IA).
static func sync_armies(state: GameState, armies: Array) -> void:
	if state == null:
		return
	var list: Array[Army] = []
	for item in armies:
		if item != null and state.armies.has(item):
			list.append(item)
	_sync(state, list, false)


static func _sync(state: GameState, armies: Array[Army], everyone: bool) -> void:
	var seen := {}
	for a in armies:
		for st in a.stacks:
			if st.general <= 0:
				continue
			var c := state.character(st.general)
			if a.is_fleet or c == null or not c.alive or c.faction != a.faction or c.army != a.id or seen.has(c.id) \
					or PrisonerProcessor.is_captive(c):
				st.general = 0
				continue
			seen[c.id] = true
	# chi e' in un esercito di terra senza unita' propria prende la pila libera piu' adatta: prima il capo, poi l'erede, gli altri
	var waiting: Array = []
	if everyone:
		for c in state.characters:
			if c.alive and c.army > 0 and not seen.has(c.id):
				var a := state.army(c.army)
				if a != null and not a.is_fleet and a.faction == c.faction:
					waiting.append([precedence(state, c, a), c, a])
	else:
		for a in armies:
			if a.is_fleet:
				continue
			for c in state.characters_in(a.id):
				if not seen.has(c.id) and c.faction == a.faction:
					waiting.append([precedence(state, c, a), c, a])
	if waiting.is_empty():
		return
	waiting.sort_custom(func(x: Array, y: Array) -> bool: return int(x[0]) > int(y[0]))
	for item in waiting:
		var c: Character = item[1]
		var a: Army = item[2]
		var i := best_free(state, a, c)
		if i >= 0:
			a.stacks[i].general = c.id


## Pila libera (senza generale) piu' adatta a `c` nell'esercito, -1 se tutte hanno gia' il loro generale. Le unita' uniche
## (Ankalagon) solo al capo.
static func best_free(state: GameState, army: Army, c: Character) -> int:
	var best := -1
	var best_score := -1
	for i in army.stacks.size():
		var st := army.stacks[i]
		if st.general > 0:
			continue
		var unit := state.units.get_unit(st.unit_id) if state.units != null else null
		if unit != null and unit.unique and c.role != Character.ROLE_LEADER:
			continue
		var score := CommanderUnit.score(state, st)
		if score > best_score:
			best_score = score
			best = i
	return best


## Lega `stack` a `c` (la sua unita' nuova, per esempio la guardia appena ricevuta): la pila che aveva prima torna libera.
static func bind(army: Army, stack: UnitStack, c: Character) -> void:
	if army == null or stack == null or c == null:
		return
	for st in army.stacks:
		if st.general == c.id:
			st.general = 0
	stack.general = c.id


## Toglie al personaggio la sua unita' (resta senza esercito: prigioniero, morto, congedato).
static func release(state: GameState, c: Character) -> void:
	if state == null or c == null:
		return
	for a in state.armies:
		for st in a.stacks:
			if st.general == c.id:
				st.general = 0
