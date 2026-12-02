class_name TacticalBattle
extends RefCounted
## Battaglia sulla tavola di guerra (ADR-177, specifica nel doc di progetto specifiche/battaglie_tavola.md). Griglia di
## `columns` colonne e 3 file per parte; fasi: tiro, carica, mischia (piu' turni) e inseguimento dei vinti. Tutti i
## parametri in TableRules ([tattica] di tavola.cfg), PROVVISORI. Deterministica: un solo generatore, con il seme dato.
##
## Modello: ogni unita' ha la forza della risoluzione automatica (Combat.stack_strength x tratti x stelle del comandante della
## sua armata, x bonus del difensore); in ogni scontro chi colpisce toglie al bersaglio ritmo x forza / forza per uomo del
## bersaglio (legge del quadrato), con i moltiplicatori di fianco, carica, lance, tiratori e terreno. La fortuna della
## giornata (fattore logistico sui colpi dell'attaccante) fa si' che a schieramenti neutri la probabilita' di vittoria sia
## quella dell'automatico; lo schieramento la sposta.

const PHASE_SHOT := "tiro"
const PHASE_CHARGE := "carica"
const PHASE_MELEE := "mischia"
const PHASE_PURSUIT := "inseguimento"
const TERRAIN_HILL := "collina"
const TERRAIN_WOOD := "bosco"
const TERRAIN_DUNE := "dune"
const TERRAIN_FORD := "guado"
const WING_COLUMNS := 2
const WINGS := ["sinistra", "centro", "destra"]
const ORDER_HOLD := "tieni"
const ORDER_ADVANCE := "avanza"
const ORDER_FLANK := "aggira"
const ORDER_SUPPORT := "rinforza"
const ORDER_WITHDRAW := "ripiega"

var rules: TableRules = null
var region_id := ""
var columns := 9
var units: Array[TacticalUnit] = []
## Terreno delle caselle di prima linea: "lato:colonna" -> TERRAIN_*.
var terrain := {}
var events: Array[Dictionary] = []   ## registro per la riproduzione animata
var luck := 1.0                     ## fattore sui colpi dell'attaccante
var winner_side := -1
var finished := false
var rounds_fought := 0
var retreated_side := -1           ## parte che ha suonato la ritirata (-1 nessuna)
var siege := false                 ## assalto: mura, macchine e cavalleria impacciata
## Preparazione dell'assalto (bozza 4): bersaglio delle macchine 0 = muro ovest, 1 = porta, 2 = muro est; scale, ariete, mina.
var siege_target := 1
var ladders := true
var ram := true
var mine := false
## Ordini tra le fasi (bozza 3): per parte, ala ("sinistra", "centro", "destra" nelle colonne della tavola) -> ordine.
var orders := [{}, {}]
var command_stars := [0, 0]        ## stelle del comandante supremo di ogni parte (quanti ordini per passo)
var _orders_used := [0, 0]

var _rng := RandomNumberGenerator.new()
var _power0 := [0.0, 0.0]
var _stage := 0
var _volley := 0


## Battaglia tra le parti di una PendingBattle (eserciti nell'ordine dato, pile nell'ordine dell'esercito).
## Seme della battaglia: dipende dallo stato del generatore della campagna senza farlo avanzare (aprire la tavola e poi
## scegliere l'automatico non cambia nulla).
static func seed_for(state: GameState, pending: PendingBattle) -> int:
	return absi(hash([state.rng.state, state.year, pending.region_id(), pending.attacker_faction, pending.defender_faction]))


static func from_pending(state: GameState, pending: PendingBattle, seed_value: int, table_rules: TableRules = null) -> TacticalBattle:
	var b := TacticalBattle.new()
	b.rules = table_rules if table_rules != null else TableRules.load_default()
	b.region_id = pending.region_id()
	b._rng.seed = seed_value
	var sides := [pending.attackers, pending.defenders]
	for side_index in 2:
		var armies: Array = sides[side_index]
		for n in armies.size():
			var a: Army = armies[n]
			var stars := Combat.command_stars(state, a)
			b.command_stars[side_index] = maxi(b.command_stars[side_index], stars)
			var factor := 1.0 + state.rules.combat.star_weight * float(stars)
			if side_index == 1:
				factor *= pending.defender_mult
			for i in a.stacks.size():
				b.units.append(TacticalUnit.create(state, a, n + 1, i, side_index, factor))
	var most := maxi(b.side_units(0).size(), b.side_units(1).size())
	b.columns = b.rules.columns_for(most)
	for u in b.units:
		if u.kind == TacticalUnit.KIND_MISSILE or u.kind == TacticalUnit.KIND_ARTILLERY:
			u.shots = b.rules.volleys if u.kind == TacticalUnit.KIND_MISSILE else 1
	b.terrain = make_terrain(state, b.region_id, b.columns)
	b._roll_luck()
	return b


## Assalto sulla tavola: mura, macchine, scale e cavalleria impacciata. Le regole proprie dell'assalto (nessuna carica,
## cavalleria a meta', fanti sulle scale) pesano gia' sull'assediante, quindi la forza del difensore si scala di
## `siege_wall_scale` per restare in pari con la risoluzione automatica, dove le mura contano solo come moltiplicatore.
func set_siege(on: bool) -> void:
	if on == siege:
		return
	siege = on
	var k := rules.siege_wall_scale if on else 1.0 / maxf(0.0001, rules.siege_wall_scale)
	for u in units:
		if u.side == 1:
			u.power_per_man *= k
	_power0 = [0.0, 0.0]


## Fortuna della giornata: fattore logistico sui colpi dell'attaccante (vedi l'intestazione).
func _roll_luck() -> void:
	var z := _rng.randf_range(0.0005, 0.9995)
	var cap := rules.luck_cap
	luck = exp(clampf(rules.luck * log(z / (1.0 - z)), -cap, cap))


## Copia indipendente della battaglia nello stato attuale, con un altro seme: per le stime della tavola (forza stimata
## dello schieramento, «se continuate») senza toccare la battaglia vera.
func clone(seed_value: int) -> TacticalBattle:
	var b := TacticalBattle.new()
	b.rules = rules
	b.region_id = region_id
	b.columns = columns
	b.terrain = terrain
	b.luck = luck
	b.winner_side = winner_side
	b.finished = finished
	b.rounds_fought = rounds_fought
	b.retreated_side = retreated_side
	b.siege = siege
	b.siege_target = siege_target
	b.ladders = ladders
	b.ram = ram
	b.mine = mine
	b.orders = [(orders[0] as Dictionary).duplicate(), (orders[1] as Dictionary).duplicate()]
	b.command_stars = command_stars.duplicate()
	b._power0 = _power0.duplicate()
	b._stage = _stage
	b._volley = _volley
	b._rng.seed = seed_value
	for u in units:
		b.units.append(u.copy())
	return b


## Probabilita' di vittoria della parte `side` stimata con `samples` battaglie simulate. Con `placement` (prima dello
## scontro) la parte usa quello schieramento; senza, si continua dallo stato attuale. La fortuna si ritira a ogni prova.
func win_chance(side: int, samples: int, placement: Variant = null) -> float:
	var wins := 0
	for i in samples:
		var b := clone(absi(hash([region_id, i, side])) + 1)
		if placement is Dictionary:
			b.deploy_from(side, placement)
		b._roll_luck()   # la fortuna della giornata non si conosce: ogni prova la ritira
		b.run()
		if b.winner_side == side:
			wins += 1
	return float(wins) / float(maxi(1, samples))


## Terreno delle prime linee: dipende dal clima e dalla regione (sempre lo stesso per la stessa regione).
static func make_terrain(state: GameState, region_id: String, cols: int) -> Dictionary:
	var out := {}
	var region := state.campaign.region(region_id) if state.campaign != null else null
	if region == null or region.is_sea:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(region_id.hash())
	var arid := region.climate.to_upper().contains("ARID") or region.climate.to_upper().contains("DESERT")
	var features := rng.randi_range(1, 3)
	for i in features:
		var side := rng.randi_range(0, 1)
		var col := rng.randi_range(0, cols - 1)
		var roll := rng.randf()
		var kind := TERRAIN_HILL
		if roll > 0.55:
			kind = TERRAIN_DUNE if arid else TERRAIN_WOOD
		elif roll > 0.4 and not arid:
			kind = TERRAIN_FORD
		out["%d:%d" % [side, col]] = kind
		if col + 1 < cols and kind != TERRAIN_FORD:
			out["%d:%d" % [side, col + 1]] = kind
	return out


func side_units(side: int) -> Array[TacticalUnit]:
	var out: Array[TacticalUnit] = []
	for u in units:
		if u.side == side:
			out.append(u)
	return out


func unit_at(side: int, row: int, col: int) -> TacticalUnit:
	for u in units:
		if u.side == side and u.row == row and u.col == col and not u.routed and u.men > 0:
			return u
	return null


func terrain_of(u: TacticalUnit) -> String:
	if u.row != 0:
		return ""
	return str(terrain.get("%d:%d" % [u.side, u.col], ""))


# --- schieramento -------------------------------------------------------------------------------


## Schieramento automatico di una parte (anche dell'IA): fanteria e lance al centro della prima linea, cavalleria sulle
## ali, tiratori in seconda linea, artiglieria e il resto in riserva; chi non entra resta rinforzo.
func auto_deploy(side: int) -> void:
	var own := side_units(side)
	for u in own:
		u.row = -1
		u.col = -1
	var center := _center_order()
	var wings := _wing_order()
	var front: Array[TacticalUnit] = []
	var cav: Array[TacticalUnit] = []
	var missile: Array[TacticalUnit] = []
	var rest: Array[TacticalUnit] = []
	for u in own:
		match u.kind:
			TacticalUnit.KIND_SPEAR, TacticalUnit.KIND_INFANTRY:
				front.append(u)
			TacticalUnit.KIND_CAVALRY:
				if siege and side == 0:
					rest.append(u)   # all'assalto la cavalleria aspetta in riserva (non carica le mura)
				else:
					cav.append(u)
			TacticalUnit.KIND_MISSILE:
				missile.append(u)
			_:
				rest.append(u)
	front.sort_custom(func(a: TacticalUnit, b: TacticalUnit) -> bool: return a.power() > b.power())
	cav.sort_custom(func(a: TacticalUnit, b: TacticalUnit) -> bool: return a.power() > b.power())
	var wing_cols := wings.slice(0, mini(4, columns))
	for c in wing_cols:
		if not cav.is_empty():
			_place(cav.pop_front(), 0, c)
	for c in center:
		if unit_at(side, 0, c) == null and not front.is_empty():
			_place(front.pop_front(), 0, c)
	var leftovers: Array[TacticalUnit] = []
	leftovers.append_array(front)
	leftovers.append_array(cav)
	for c in center:   # prima linea ancora vuota: chiunque sia rimasto
		if unit_at(side, 0, c) == null and not leftovers.is_empty():
			_place(leftovers.pop_front(), 0, c)
	for c in center:
		if not missile.is_empty() and unit_at(side, 1, c) == null:
			_place(missile.pop_front(), 1, c)
	leftovers.append_array(missile)
	for c in center:
		if not leftovers.is_empty() and unit_at(side, 1, c) == null:
			_place(leftovers.pop_front(), 1, c)
	leftovers.append_array(rest)
	for c in center:
		if not leftovers.is_empty() and unit_at(side, 2, c) == null:
			_place(leftovers.pop_front(), 2, c)


## Schieramento dato dal giocatore: chiave dell'unita' ("esercito:pila") -> [fila, colonna]. Le unita' senza casella
## restano rinforzi; caselle fuori griglia o gia' occupate sono ignorate.
func deploy_from(side: int, placement: Dictionary) -> void:
	for u in side_units(side):
		u.row = -1
		u.col = -1
		var cell: Variant = placement.get(u.key())
		if cell is Array and (cell as Array).size() == 2:
			var r := int(cell[0])
			var c := int(cell[1])
			if r >= 0 and r < rules.rows and c >= 0 and c < columns and unit_at(side, r, c) == null:
				_place(u, r, c)


func placement_of(side: int) -> Dictionary:
	var out := {}
	for u in side_units(side):
		if u.row >= 0:
			out[u.key()] = [u.row, u.col]
	return out


func _place(u: TacticalUnit, r: int, c: int) -> void:
	u.row = r
	u.col = c


## Colonne dal centro verso le ali.
func _center_order() -> Array[int]:
	var out: Array[int] = []
	var mid := columns / 2
	out.append(mid)
	for d in range(1, columns):
		if mid - d >= 0:
			out.append(mid - d)
		if mid + d < columns:
			out.append(mid + d)
	return out


## Colonne delle ali, dall'esterno.
func _wing_order() -> Array[int]:
	var out: Array[int] = []
	for d in range(0, columns / 2):
		out.append(d)
		out.append(columns - 1 - d)
	return out


# --- svolgimento --------------------------------------------------------------------------------


## Combatte tutta la battaglia (schieramenti gia' fatti; chi non e' schierato entra come rinforzo).
func run() -> void:
	while step():
		pass


## Un passo della battaglia (una salva, la carica o un turno di mischia); falso quando la battaglia e' finita. Tra un passo
## e l'altro il giocatore puo' suonare la ritirata (`retreat`).
func step() -> bool:
	if finished:
		return false
	_orders_used = [0, 0]
	if _stage == 0:
		for side in 2:
			_power0[side] = _side_power(side)
		_stage = 1
	if _stage == 1:
		if _volley < rules.volleys:
			_volley += 1
			_shooting(_volley)
			return _after_step()
		_stage = 2
	if _stage == 2:
		_charge()
		_stage = 3
		return _after_step()
	if rounds_fought < rules.melee_rounds:
		rounds_fought += 1
		_melee(rounds_fought)
		_refill()
		return _after_step()
	# nessuno ha ceduto: perde chi ha perso la quota maggiore della sua forza
	var left0 := _side_power(0) / maxf(_power0[0], 0.001)
	var left1 := _side_power(1) / maxf(_power0[1], 0.001)
	winner_side = 0 if left0 * luck >= left1 else 1
	_pursuit()
	return false


func _after_step() -> bool:
	if _check_break():
		_pursuit()
		return false
	return true


## Fase in corso per la ritirata: "tiro", "carica" o "mischia".
func current_phase() -> String:
	if _stage <= 1:
		return PHASE_SHOT
	if _stage == 2:
		return PHASE_CHARGE
	return PHASE_MELEE


## Quota di inseguimento se la parte `side` si ritira adesso (spec.: tiro 5%, carica 8%, mischia 10%, poi 15%; +2% per
## ogni cavalleria nemica ancora fresca; al massimo 25%); dimezzata con la retroguardia.
func retreat_share(side: int, rearguard: bool) -> float:
	var base := rules.retreat_shot
	match current_phase():
		PHASE_CHARGE:
			base = rules.retreat_charge
		PHASE_MELEE:
			base = rules.retreat_melee if rounds_fought <= 2 else rules.retreat_late
	var cav := 0
	for u in side_units(1 - side):
		if u.is_active() and u.kind == TacticalUnit.KIND_CAVALRY and u.men >= u.men0 * 0.8:
			cav += 1
	var share := minf(rules.retreat_max, base + rules.retreat_per_cavalry * float(cav))
	return share * 0.5 if rearguard else share


## La parte `side` suona la ritirata: perde la battaglia, l'inseguimento costa `retreat_share`; con una retroguardia
## (`rearguard_key`, una sua unita') quella unita' resta sul campo e perde tutti gli uomini (uccisi o catturati).
func retreat(side: int, rearguard_key := "") -> void:
	if finished:
		return
	var rear := rearguard_key != ""
	var share := retreat_share(side, rear)
	retreated_side = side
	winner_side = 1 - side
	finished = true
	for u in side_units(side):
		if u.invulnerable or u.men <= 0:
			continue
		var lost := u.men if (rear and u.key() == rearguard_key) else int(roundf(float(u.men) * share))
		u.men -= lost
		u.routed = true
		if lost > 0:
			events.append({"fase": PHASE_PURSUIT, "turno": 1, "lato": 1 - side, "bersaglio": u.key(), "uomini": lost, "ritirata": true})


## Quota degli uomini della parte `side` ancora a contatto (in prima linea) sul totale: per i prigionieri della ritirata.
func contact_share(side: int) -> float:
	var front := 0
	var total := 0
	for u in side_units(side):
		total += maxi(0, u.men)
		if u.row == 0:
			front += maxi(0, u.men)
	return float(front) / float(maxi(1, total))


## Ala di una colonna della tavola: le prime e le ultime WING_COLUMNS colonne sono le ali.
func wing_of(col: int) -> String:
	if col < WING_COLUMNS:
		return "sinistra"
	if col >= columns - WING_COLUMNS:
		return "destra"
	return "centro"


func order_of(side: int, col: int) -> String:
	return str((orders[side] as Dictionary).get(wing_of(col), ORDER_HOLD))


## Ordini che la parte puo' ancora dare in questo passo: `order_base` piu' uno ogni `order_stars` stelle del comandante.
func order_budget(side: int) -> int:
	return rules.order_base + int(command_stars[side]) / rules.order_stars


func orders_left(side: int) -> int:
	return maxi(0, order_budget(side) - int(_orders_used[side]))


## Ordini ammessi per un'ala: aggira solo sulle ali, rinforza solo al centro.
static func orders_for(wing: String) -> Array[String]:
	if wing == "centro":
		return [ORDER_HOLD, ORDER_ADVANCE, ORDER_SUPPORT, ORDER_WITHDRAW]
	return [ORDER_HOLD, ORDER_FLANK, ORDER_ADVANCE, ORDER_WITHDRAW]


## Da' un ordine a un'ala (vale dalla prossima mischia finche' non si cambia); falso se non ammesso o senza ordini.
func give_order(side: int, wing: String, order: String) -> bool:
	if finished or not WINGS.has(wing) or not orders_for(wing).has(order):
		return false
	if str((orders[side] as Dictionary).get(wing, ORDER_HOLD)) == order:
		return true
	if orders_left(side) <= 0:
		return false
	(orders[side] as Dictionary)[wing] = order
	_orders_used[side] = int(_orders_used[side]) + 1
	events.append({"fase": current_phase(), "turno": rounds_fought, "lato": side, "ordine": wing, "valore": order})
	return true


func _order_deal(order: String) -> float:
	match order:
		ORDER_ADVANCE:
			return rules.order_advance_deal
		ORDER_WITHDRAW:
			return rules.order_withdraw_deal
	return 1.0


func _order_take(order: String) -> float:
	match order:
		ORDER_ADVANCE:
			return rules.order_advance_take
		ORDER_WITHDRAW:
			return rules.order_withdraw_take
		ORDER_SUPPORT:
			return rules.order_support_take
	return 1.0


## Ordini dell'IA (parita', ADR-015), senza tiri: avanza al centro se e' piu' forte, rinforza se e' piu' debole, aggira
## sulle ali dove ha cavalleria in prima linea e la linea nemica di fronte e' vuota.
func ai_orders(side: int) -> void:
	if finished:
		return
	var own_power := _side_power(side)
	var theirs := maxf(0.001, _side_power(1 - side))
	var ratio := own_power / theirs
	var wanted := {"centro": ORDER_ADVANCE if ratio > 1.25 else (ORDER_SUPPORT if ratio < 0.8 else ORDER_HOLD)}
	for wing in ["sinistra", "destra"]:
		var cav := false
		var open := true
		for c in columns:
			if wing_of(c) != wing:
				continue
			var u := unit_at(side, 0, c)
			if u != null and u.kind == TacticalUnit.KIND_CAVALRY:
				cav = true
			if unit_at(1 - side, 0, c) != null:
				open = false
		wanted[wing] = ORDER_FLANK if cav and open and not siege else ORDER_HOLD
	for wing in ["centro", "sinistra", "destra"]:
		if order_of_wing(side, wing) != str(wanted[wing]):
			give_order(side, wing, str(wanted[wing]))


func order_of_wing(side: int, wing: String) -> String:
	return str((orders[side] as Dictionary).get(wing, ORDER_HOLD))


## Quota della forza iniziale ancora in campo per la parte (1 prima della battaglia).
func side_hold(side: int) -> float:
	if _power0[side] <= 0.0:
		return 1.0
	return _side_power(side) / _power0[side]


## L'IA suona la ritirata (parita' con il giocatore, ADR-015): quando la sua forza scende sotto `ai_retreat_hold` e la
## vittoria stimata con `ai_retreat_samples` battaglie simulate e' sotto `ai_retreat_chance`. Chi difende le mura non
## si ritira.
func ai_should_retreat(side: int) -> bool:
	if finished or (siege and side == 1) or side_hold(side) >= rules.ai_retreat_hold:
		return false
	return win_chance(side, rules.ai_retreat_samples) < rules.ai_retreat_chance


func attacker_won() -> bool:
	return winner_side == 0


## Uomini persi da ogni pila: chiave "esercito:pila" -> uomini persi.
func losses() -> Dictionary:
	var out := {}
	for u in units:
		out[u.key()] = u.men0 - u.men
	return out


func side_losses(side: int) -> int:
	var total := 0
	for u in side_units(side):
		total += u.men0 - u.men
	return total


## Forza ancora in campo di una parte (rinforzi compresi, unita' in rotta escluse).
func _side_power(side: int) -> float:
	var total := 0.0
	for u in units:
		if u.side == side and not u.routed and u.men > 0:
			total += u.power()
	return total


func _tiro_target(u: TacticalUnit) -> TacticalUnit:
	return _nearest_front(1 - u.side, u.col)


## Unita' nemica di prima linea piu' vicina alla colonna (a pari distanza quella a sinistra); null se la prima linea e' vuota.
func _nearest_front(side: int, col: int) -> TacticalUnit:
	for d in columns:
		for c in [col - d, col + d]:
			if c < 0 or c >= columns:
				continue
			var t := unit_at(side, 0, c)
			if t != null:
				return t
	return null


## Tratto di mura di una colonna del difensore: 0 = muro ovest, 1 = porta (colonne centrali), 2 = muro est.
func wall_section(col: int) -> int:
	var third := float(columns) / 3.0
	return 0 if float(col) < third else (2 if float(col) >= columns - third else 1)


func _shooting(volley: int) -> void:
	if siege and mine and volley == 1:
		return   # la mina ritarda l'assalto: niente prima salva
	var hits: Array = []
	for u in units:
		if not u.is_active() or u.shots <= 0 or u.row > 1 and u.kind != TacticalUnit.KIND_ARTILLERY:
			continue
		if u.kind != TacticalUnit.KIND_MISSILE and u.kind != TacticalUnit.KIND_ARTILLERY:
			continue
		var t := _tiro_target(u)
		if siege and u.kind == TacticalUnit.KIND_ARTILLERY and u.side == 0:
			t = _section_target(siege_target, u.col)
		if t == null:
			continue
		u.shots -= 1
		var mult := rules.shot_rate * (3.0 if u.kind == TacticalUnit.KIND_ARTILLERY else 1.0)
		if siege and u.kind == TacticalUnit.KIND_ARTILLERY and u.side == 0:
			mult *= rules.siege_artillery   # le macchine dell'assediante aprono le mura del tratto scelto
		if terrain_of(t) == TERRAIN_WOOD:
			mult *= rules.shot_in_wood
		hits.append([u, t, mult])
	_apply(hits, PHASE_SHOT, volley)


func _charge() -> void:
	var hits: Array = []
	for u in units:
		if not u.is_active() or u.row != 0 or u.kind != TacticalUnit.KIND_CAVALRY or siege:   # sotto le mura nessuno carica
			continue
		var t := unit_at(1 - u.side, 0, u.col)
		var flank := false
		if t == null:
			t = _nearest_front(1 - u.side, u.col)
			flank = true
		if t == null:
			continue
		var mult := rules.melee_rate * (1.0 + rules.charge_per_point * float(maxi(0, u.charge)))
		if t.kind == TacticalUnit.KIND_SPEAR and not flank:
			mult *= rules.charge_vs_spear
			hits.append([t, u, rules.melee_rate * rules.spear_vs_cavalry])   # le lance rispondono alla carica
		if flank:
			mult *= rules.flank
		var tr := terrain_of(u)
		if tr == TERRAIN_WOOD or tr == TERRAIN_DUNE:
			mult *= rules.hindered_cavalry
		hits.append([u, t, mult])
	_apply(hits, PHASE_CHARGE, 1)


func _melee(round_no: int) -> void:
	var hits: Array = []
	for u in units:
		if not u.is_active() or u.row != 0:
			continue
		var t := unit_at(1 - u.side, 0, u.col)
		var mult := rules.melee_rate
		var flank := false
		if t == null:
			t = _nearest_front(1 - u.side, u.col)
			if t == null:
				continue
			mult *= rules.flank
			flank = true
		if u.kind == TacticalUnit.KIND_SPEAR and t.kind == TacticalUnit.KIND_CAVALRY:
			mult *= rules.spear_vs_cavalry
		if u.kind == TacticalUnit.KIND_CAVALRY and t.kind == TacticalUnit.KIND_MISSILE:
			mult *= rules.cavalry_vs_missile
		if siege and u.side == 0 and u.kind == TacticalUnit.KIND_CAVALRY:
			mult *= rules.siege_cavalry   # a cavallo contro le mura si combatte male
		if siege and u.side == 0 and u.kind != TacticalUnit.KIND_CAVALRY:
			mult *= rules.siege_ladders if ladders else rules.siege_no_ladders   # con le scale si sale tutti, ma peggio
		if siege and u.side == 0 and ram and wall_section(t.col) == 1:
			mult *= rules.siege_ram   # l'ariete alla porta
		if siege and u.side == 0 and mine and wall_section(t.col) == siege_target:
			mult *= rules.siege_mine   # breccia aperta dalla mina
		var tr := terrain_of(u)
		if u.kind == TacticalUnit.KIND_CAVALRY and (tr == TERRAIN_WOOD or tr == TERRAIN_DUNE):
			mult *= rules.hindered_cavalry
		var own := order_of(u.side, u.col)
		if own == ORDER_FLANK and u.kind == TacticalUnit.KIND_CAVALRY and not siege:
			mult *= rules.order_flank   # la cavalleria dell'ala gira sul fianco
			flank = true
		mult *= _order_deal(own) * _order_take(order_of(t.side, t.col))
		hits.append([u, t, mult, flank])
	# i tiratori in seconda linea con frecce rimaste tirano ancora sopra le teste dei compagni
	for u in units:
		if u.is_active() and u.row == 1 and u.kind == TacticalUnit.KIND_MISSILE and u.shots > 0:
			var t := _tiro_target(u)
			if t != null:
				u.shots -= 1
				hits.append([u, t, rules.shot_rate])
	_apply(hits, PHASE_MELEE, round_no)


## Colpi simultanei: prima si calcolano tutti, poi si tolgono gli uomini e si segnano le rotte.
func _apply(hits: Array, phase: String, round_no: int) -> void:
	var damage := {}
	for h in hits:
		var u: TacticalUnit = h[0]
		var t: TacticalUnit = h[1]
		var mult: float = h[2]
		var flanked: bool = h.size() > 3 and bool(h[3])
		var dealt := u.power() * mult * _rng.randf_range(0.9, 1.1)
		if u.side == 0:
			dealt *= luck
		var tr := terrain_of(t)
		if tr == TERRAIN_HILL:
			dealt *= rules.hill
		elif tr == TERRAIN_FORD:
			dealt *= rules.ford
		var men_lost := dealt / maxf(t.power_per_man, 0.0001)
		damage[t] = float(damage.get(t, 0.0)) + men_lost
		events.append({"fase": phase, "turno": round_no, "lato": u.side, "da": [u.row, u.col], "a": [t.row, t.col], "uomini": int(roundf(men_lost)),
			"unita": u.key(), "bersaglio": t.key(), "fianco": flanked})
	for t in damage:
		var tu: TacticalUnit = t
		if tu.invulnerable:
			continue
		tu.men = maxi(0, tu.men - int(roundf(float(damage[t]))))
	for u in units:
		if not u.routed and u.row >= 0 and float(u.men) <= rules.unit_rout * float(u.men0):
			u.routed = true
			events.append({"fase": phase, "turno": round_no, "lato": u.side, "rotta": u.key(), "da": [u.row, u.col]})


## Le caselle di prima linea rimaste vuote si riempiono dalla seconda linea, poi dalla riserva; i rinforzi entrano nelle
## caselle libere della riserva.
## Unita' del difensore nel tratto di mura scelto, la piu' vicina alla colonna; altrimenti la prima linea piu' vicina.
func _section_target(section: int, col: int) -> TacticalUnit:
	var best: TacticalUnit = null
	for u in side_units(1):
		if u.is_active() and u.row == 0 and wall_section(u.col) == section:
			if best == null or absi(u.col - col) < absi(best.col - col):
				best = u
	return best if best != null else _nearest_front(1, col)


func _refill() -> void:
	for side in 2:
		for c in columns:
			if unit_at(side, 0, c) != null:
				continue
			for r in range(1, rules.rows):
				var u := unit_at(side, r, c)
				if u != null:
					events.append({"fase": PHASE_MELEE, "turno": rounds_fought, "lato": side, "avanza": u.key(), "da": [u.row, u.col], "a": [0, c]})
					u.row = 0
					break
		for u in side_units(side):
			if u.row == -1 and not u.routed and u.men > 0:
				for c in columns:
					if unit_at(side, rules.rows - 1, c) == null:
						u.row = rules.rows - 1
						u.col = c
						events.append({"fase": PHASE_MELEE, "turno": rounds_fought, "lato": side, "rinforzo": u.key(), "a": [u.row, c]})
						break


func _check_break() -> bool:
	for side in 2:
		if _side_power(side) < (1.0 - rules.side_rout) * _power0[side]:
			winner_side = 1 - side
			return true
	return false


## Inseguimento: i vinti perdono una quota dei sopravvissuti, di piu' se il vincitore ha cavalleria ancora in campo.
func _pursuit() -> void:
	finished = true
	var loser := 1 - winner_side
	var cav := 0
	for u in side_units(winner_side):
		if u.is_active() and u.kind == TacticalUnit.KIND_CAVALRY:
			cav += 1
	var share := minf(rules.pursuit_max, rules.pursuit + rules.pursuit_per_cavalry * float(cav))
	for u in side_units(loser):
		if u.invulnerable or u.men <= 0:
			continue
		var lost := int(roundf(float(u.men) * share))
		u.men -= lost
		u.routed = true
		if lost > 0:
			events.append({"fase": PHASE_PURSUIT, "turno": 1, "lato": winner_side, "bersaglio": u.key(), "uomini": lost})
