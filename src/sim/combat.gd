class_name Combat
extends RefCounted
## Risoluzione automatica degli scontri (spec. fase 3 §4, ADR-009). TUTTE le formule sono
## PROVVISORIE (catalogo r.105: la formula di MTW non e' documentata); i parametri stanno in
## data/regole/scontri.cfg e si leggono da `state.rules.combat` (CombatRules).
##
##   forza pila (terra)  = uomini x (1 + a x (carica + mischia + difesa + armi) + b x (armatura + livello armatura)
##                                     + c x valore + d x morale)            (minimo: fattore_minimo)
##   (armi e livello armatura: potenziamenti della pila dagli edifici, TroopUpgrades, da 0 a 4)
##   forza pila (nave)   = uomini x (1 + e x attacco navale + e' x difesa navale + e'' x velocita')   (10/12/2026)
##   forza esercito      = somma delle pile x (1 + f x stelle del capo)
##   forza del difensore = forza x (1 + g) in campo, x moltiplicatore del castello negli assalti
##   attaccante vince con probabilita' Fa^2 / (Fa^2 + Fd^2), un numero di state.rng
##   perdente perde      = perdita_min + (perdita_max - perdita_min) x Fv / (Fv + Fp)
##   vincitore perde     = quella frazione x (Fp / Fv) x fattore_vincitore, al massimo perdita_max
##   vincitore: ogni pila sopravvissuta guadagna +1 valore con probabilita' prob_valore (max 9)
##
## Ordine dei numeri casuali di una battaglia: prima il tiro dell'esito, poi un tiro per ogni pila
## sopravvissuta del vincitore (eserciti in ordine di id, pile nell'ordine dell'esercito).
## Le ritirate e le conquiste non sono qui: le gestisce `WarProcessor`.


# --- forza -----------------------------------------------------------------------------


## Stelle di comando del comandante dell'esercito (fase 4a: comando efficace con titolo, carica, vizi e virtu';
## 9 per gli Auror, comando fisso). Senza comandante (mondi senza personaggi, flotte nuove) valgono le stelle
## dei parametri: solo le fazioni con `comando_fisso` (Auror) ne hanno, le altre 0.
static func command_stars(state: GameState, army: Army) -> int:
	if army.is_fleet:
		var admiral := Admirals.stars(state, army)   # ADR-056: la flotta combatte con le stelle del suo ammiraglio
		if admiral >= 0:
			return admiral
	var commander := state.commander_of(army.id)
	if commander != null:
		return commander.stars(state.rules, state.campaign)
	return state.rules.combat.command_stars(army.faction)


## Forza di una pila. Un tipo di unita' sconosciuto vale uomini x 1.
static func stack_strength(state: GameState, stack: UnitStack) -> float:
	var c := state.rules.combat
	var unit: UnitType = state.units.get_unit(stack.unit_id)
	if unit == null:
		return float(stack.men)
	var factor := 1.0
	if unit.is_ship():
		factor += c.naval_weight * float(unit.ship_attack)
		factor += c.naval_defence_weight * float(unit.ship_defence)   # 10/12/2026: anche difesa e velocita' contano
		factor += c.naval_speed_weight * float(unit.ship_speed)
	else:
		factor += c.attack_weight * float(unit.charge_bonus + unit.melee_bonus + unit.defence_bonus)
		factor += c.armour_weight * float(unit.armour_level + stack.armour)   # armatura del tipo + livello dagli edifici
		factor += c.attack_weight * float(stack.weapon)                     # ogni livello di armi: un punto di attacco
		factor += c.valour_weight * float(stack.value)
		factor += c.morale_weight * float(unit.moral_bonus)
	return float(stack.men) * maxf(factor, c.min_factor) * unit.strength_multiplier   # ADR-074: unita' esclusive degli Auror


## Forza di un esercito o di una flotta, con le stelle del capo.
static func army_strength(state: GameState, army: Army) -> float:
	var total := 0.0
	var traits := state.rules.traits
	for s in army.stacks:
		var f := traits.strength_factor(army.faction, state.units.get_unit(s.unit_id)) if state.units != null else 1.0   # ADR-089
		total += stack_strength(state, s) * f
	return total * (1.0 + state.rules.combat.star_weight * float(command_stars(state, army)))


## Forza di una parte (somma degli eserciti), senza bonus del difensore.
static func side_strength(state: GameState, armies: Array[Army]) -> float:
	var total := 0.0
	for a in armies:
		total += army_strength(state, a)
	return total


static func men_of(armies: Array[Army]) -> int:
	var total := 0
	for a in armies:
		total += a.men_total()
	return total


## Probabilita' che vinca l'attaccante: Fa^2 / (Fa^2 + Fd^2); 0,5 se entrambe le forze sono zero.
static func win_probability(attacker_strength: float, defender_strength: float) -> float:
	var fa := attacker_strength * attacker_strength
	var fd := defender_strength * defender_strength
	if fa + fd <= 0.0:
		return 0.5
	return fa / (fa + fd)


## Frazioni di perdita {"perdente", "vincitore"} dato il rapporto di forze (Fv forza del vincitore,
## Fp del perdente, bonus compresi).
static func loss_fractions(winner_strength: float, loser_strength: float, rules: CombatRules) -> Dictionary:
	var total := winner_strength + loser_strength
	var share := 0.5
	if total > 0.0:
		share = winner_strength / total
	var loser := rules.loss_min + (rules.loss_max - rules.loss_min) * share
	var winner := 0.0
	if winner_strength > 0.0:
		winner = minf(loser * (loser_strength / winner_strength) * rules.winner_loss_factor, rules.loss_max)
	return {"perdente": loser, "vincitore": winner}


## Moltiplicatore della forza del difensore: bonus del difensore (campo, sortita e mare) o
## moltiplicatore del castello (assalto, a seconda del livello del castello).
static func defender_multiplier(state: GameState, kind: String, level_of_castle: int) -> float:
	var c := state.rules.combat
	if kind == BattleResult.KIND_ASSAULT:
		return c.castle_multiplier(level_of_castle)
	if kind == BattleResult.KIND_NAVAL:
		return 1.0 + c.sea_defender_bonus
	return 1.0 + c.defender_bonus


# --- guarnigioni e castelli --------------------------------------------------------------


## Zone di mare che la flotta percorre in un anno (CombatRules: raggio minore tra le navi, bonus della bussola). 1 per gli
## eserciti di terra.
static func fleet_range(state: GameState, army: Army) -> int:
	if not army.is_fleet:
		return 1
	if GameCommands.sails_anywhere(state, army):
		return maxi(1, state.campaign.regions.size())   # Fregate del Drago: tutta la mappa in un anno
	var c := state.rules.combat
	var best := -1
	for st in army.stacks:
		var unit := state.units.get_unit(st.unit_id) if state.units != null else null
		var r := unit.ship_range if unit != null and unit.is_ship_data else c.fleet_min_range
		best = r if best < 0 else mini(best, r)
	var out := maxi(c.fleet_min_range, best)
	if c.compass_bonus != 0 and compass_known(state):
		out += c.compass_bonus
	return out


## Profondita' di una zona di mare (distanza dalla costa, 18/11/2026): 1 se confina con una regione di terra, 2 se confina
## con una zona di profondita' 1, 3 oltre. Calcolata una volta per mappa. 0 per le regioni di terra o sconosciute.
static var _depths := {}
static var _depths_owner := 0

static func sea_depth(campaign: CampaignData, zone_id: String) -> int:
	if campaign == null:
		return 0
	if _depths_owner != campaign.get_instance_id():
		_depths = _compute_depths(campaign)
		_depths_owner = campaign.get_instance_id()
	return int(_depths.get(SimUtil.norm(zone_id), 0))


static func _compute_depths(campaign: CampaignData) -> Dictionary:
	var out := {}
	var seas: Array = []
	for r in campaign.regions:
		if r.is_sea:
			seas.append(r)
	for r in seas:
		for n in r.neighbours:
			var other := campaign.region(n)
			if other != null and not other.is_sea:
				out[r.id] = 1
				break
	for r in seas:
		if out.has(r.id):
			continue
		for n in r.neighbours:
			if int(out.get(SimUtil.norm(n), 0)) == 1:
				out[r.id] = 2
				break
	for r in seas:
		if not out.has(r.id):
			out[r.id] = 3
	return out


## Quanto lontano dalla costa puo' andare la flotta: il raggio minore delle sue navi (senza la bussola), almeno
## `fleet_min_range`. Senza navi (o non flotta) nessun limite.
static func fleet_depth(state: GameState, army: Army) -> int:
	if army == null or not army.is_fleet or army.stacks.is_empty():
		return 99
	var c := state.rules.combat
	var best := 99
	for st in army.stacks:
		var unit := state.units.get_unit(st.unit_id) if state.units != null else null
		var r := unit.ship_range if unit != null and unit.is_ship_data else c.fleet_min_range
		best = mini(best, r)
	return maxi(c.fleet_min_range, best)


## Vero se la flotta puo' entrare nella zona di mare (limite dalla costa, `limite_costa` di scontri.cfg).
static func can_enter(state: GameState, army: Army, zone_id: String) -> bool:
	if army == null or not army.is_fleet:
		return true
	if ocean_problem(state, army, zone_id) != "":
		return false
	if not state.rules.combat.coast_limit:
		return true
	return sea_depth(state.campaign, zone_id) <= fleet_depth(state, army)


## Perche' la flotta non puo' entrare nell'oceano `zone_id` ("" se puo' o non e' un oceano): prima dell'evento delle traversate
## oceaniche (`[flotte] evento_oceani`, Gil Eanes doppia Capo Bojador) nessuna flotta, dopo solo con navi di raggio almeno
## `raggio_oceani` (richiesta di Federico del 10/12/2026). Le Fregate del Drago navigano ovunque.
static func ocean_problem(state: GameState, army: Army, zone_id: String) -> String:
	var c := state.rules.combat
	if army == null or not army.is_fleet or not c.oceans.has(SimUtil.norm(zone_id)) or GameCommands.sails_anywhere(state, army):
		return ""
	if not ocean_open(state):
		return Lang.t("le traversate oceaniche non sono ancora possibili")
	if fleet_depth(state, army) < c.ocean_range:
		return Lang.t("servono navi d'altura (raggio %d) per l'oceano") % c.ocean_range
	return ""


## Zona di mare in cui nasce una nave `unit_id` costruita nel porto di `region_id`: la prima confinante in cui una flotta di
## quella nave puo' stare per la regola degli oceani (ocean_problem); "" se il porto da' solo su oceani ancora chiusi a quella
## nave. 14/12/2026: le navi del porto di Groenlandia nascevano nel mar di Groenlandia (oceano) prima del 1434 e da li'
## passavano al Nord Atlantico, collegando le Americhe all'Europa senza traversata.
static func launch_zone(state: GameState, faction_id: String, region_id: String, unit_id: String) -> String:
	var region := state.campaign.region(region_id) if state.campaign != null else null
	if region == null:
		return ""
	var probe := Army.new(0, SimUtil.norm(faction_id), region_id, true)
	probe.stacks.append(UnitStack.new(unit_id, 1, 0))
	for n in region.neighbours:
		var other := state.campaign.region(n)
		if other != null and other.is_sea and ocean_problem(state, probe, other.id) == "":
			return other.id
	return ""


## Vero se l'evento storico che apre gli oceani e' gia' accaduto (o se la regola non ne chiede uno).
static func ocean_open(state: GameState) -> bool:
	var key := state.rules.combat.ocean_event.to_upper()
	if key == "":
		return true
	for e in state.rules.events.history:
		if e.key.to_upper() == key:
			return state.historical_done.has(e.index)
	return true   # tabella senza l'evento (mondi di prova): nessun limite


## Vero se l'evento storico della bussola e' gia' accaduto.
static func compass_known(state: GameState) -> bool:
	var key := state.rules.combat.compass_event.to_upper()
	if key == "":
		return false
	for e in state.rules.events.history:
		if e.key.to_upper() == key:
			return state.historical_done.has(e.index)
	return false


## Livello del castello della provincia (0 = nessun castello).
static func castle_level(state: GameState, region_id: String) -> int:
	var p := state.province(region_id)
	if p == null:
		return 0
	return p.level_of(state.rules.combat.castle_family)


## Vero se il castello della regione e' una fortezza (dal grado `fortress_tier`): ci entra un'intera armata.
static func is_fortress(state: GameState, region_id: String) -> bool:
	var c := state.rules.combat
	return c.castle_tier(castle_level(state, region_id)) >= c.fortress_tier


## Posti della guarnigione nel castello della regione: 16 (catalogo r.103), 20 nelle fortezze (26/11/2026).
static func garrison_capacity(state: GameState, region_id: String) -> int:
	var c := state.rules.combat
	return c.fortress_garrison_max if is_fortress(state, region_id) else c.garrison_max


## Posti occupati da una pila di cavalleria nel castello della regione: doppi, uno nelle fortezze.
static func cavalry_weight(state: GameState, region_id: String) -> int:
	return 1 if is_fortress(state, region_id) else state.rules.combat.cavalry_garrison_weight


## Peso di un esercito in guarnigione: una unita' per pila, la cavalleria conta doppio (catalogo r.103) fuori dalle
## fortezze. `region_id` vuoto = la regione dell'esercito.
static func garrison_weight(state: GameState, army: Army, region_id := "") -> int:
	var cav := cavalry_weight(state, army.region if region_id == "" else region_id)
	var total := 0
	for s in army.stacks:
		var unit: UnitType = state.units.get_unit(s.unit_id)
		if unit != null and unit.is_cavalry():
			total += cav
		else:
			total += 1
	return total


## Peso totale della guarnigione gia' nel castello della regione.
static func garrison_load(state: GameState, region_id: String) -> int:
	var total := 0
	for a in state.armies_in(region_id):
		if a.in_castle and not a.is_fleet:
			total += garrison_weight(state, a)
	return total


## Eserciti (non flotte) barricati nel castello della regione.
static func garrison_armies(state: GameState, region_id: String) -> int:
	var n := 0
	for a in state.armies_in(region_id):
		if a.in_castle and not a.is_fleet:
			n += 1
	return n


## Vero se nel castello della regione c'e' posto per un'armata in piu': al massimo `castle_max_armies` armate insieme
## (richiesta di Federico del 02/12/2026), oltre ai posti della guarnigione (`garrison_capacity`).
static func castle_has_army_slot(state: GameState, region_id: String) -> bool:
	var most := state.rules.combat.castle_max_armies
	return most <= 0 or garrison_armies(state, region_id) < most


## Anni di assedio ancora necessari prima che la guarnigione ceda per fame (0 = cede quest'anno
## o non c'e' un castello). Per l'interfaccia.
static func years_to_starve(state: GameState, siege: SiegeState) -> int:
	var limit := state.rules.combat.starve_after(castle_level(state, siege.region))
	return maxi(0, limit - siege.years)


# --- perdite -----------------------------------------------------------------------------


## Toglie dagli eserciti una frazione degli uomini, distribuita sulle pile in proporzione agli uomini
## (resto maggiore: il totale perso e' round(uomini x frazione), senza mai superare gli uomini di una
## pila). Le pile rimaste senza uomini spariscono dall'esercito; gli eserciti vuoti restano nella lista
## (li toglie il chiamante). Restituisce gli uomini persi. Con `units` le pile di unita' invulnerabili (Ankalagon,
## AurorUnits `invulnerabile`) non perdono nessuno e non contano nel totale.
static func apply_losses(armies: Array[Army], fraction: float, units: UnitProdLoader.UnitTable = null) -> int:
	var frac := clampf(fraction, 0.0, 1.0)
	var stacks: Array[UnitStack] = []
	var total := 0
	for a in armies:
		for s in a.stacks:
			if units != null and is_invulnerable(units, s):
				continue
			stacks.append(s)
			total += s.men
	if total <= 0 or frac <= 0.0:
		return 0
	var loss: Array[int] = []
	var remainder: Array[float] = []
	var assigned := 0
	for s in stacks:
		var exact := float(s.men) * frac
		var whole := mini(s.men, floori(exact))
		loss.append(whole)
		remainder.append(exact - float(whole))
		assigned += whole
	var target := maxi(assigned, mini(total, roundi(float(total) * frac)))
	while assigned < target:
		var best := -1
		var best_remainder := -1.0
		for i in stacks.size():
			if loss[i] < stacks[i].men and remainder[i] > best_remainder:
				best = i
				best_remainder = remainder[i]
		if best < 0:
			break
		loss[best] += 1
		remainder[best] = -0.5
		assigned += 1
	for i in stacks.size():
		stacks[i].men -= loss[i]
	for a in armies:
		for i in range(a.stacks.size() - 1, -1, -1):
			if a.stacks[i].men < 1:
				a.stacks.remove_at(i)
	return assigned


## Vero se la pila e' di un'unita' che non perde mai uomini (Ankalagon, 23/11/2026).
static func is_invulnerable(units: UnitProdLoader.UnitTable, stack: UnitStack) -> bool:
	if units == null or stack == null:
		return false
	var u := units.get_unit(stack.unit_id)
	return u != null and u.invulnerable


# --- battaglia ---------------------------------------------------------------------------


## Forze, moltiplicatore e probabilita' della battaglia nel risultato, con i ruoli (CombatRoles, ADR-234).
static func _set_forces(state: GameState, r: BattleResult, attackers: Array[Army], defenders: Array[Army], kind: String, defender_mult: float) -> void:
	var f := CombatRoles.forces(state, attackers, defenders, kind, defender_mult)
	r.attacker_strength = float(f["attaccante"])
	r.defender_base_strength = float(f["difensore_base"])
	r.defender_multiplier = float(f["moltiplicatore"])
	r.defender_strength = float(f["difensore"])
	r.attacker_volley = float(f["tiro_attaccante"])
	r.defender_volley = float(f["tiro_difensore"])
	r.attacker_fear = float(f["paura_attaccante"])
	r.defender_fear = float(f["paura_difensore"])
	r.attacker_win_probability = win_probability(r.attacker_strength, r.defender_strength)


## Frazione di perdite con il tiro subito prima della mischia: tiro + resto x frazione della battaglia (annientamento = 1).
static func _with_volley(fraction: float, volley: float) -> float:
	if volley <= 0.0 or fraction >= 1.0:
		return fraction
	return minf(1.0, volley + (1.0 - volley) * fraction)


## Probabilita' che vinca l'attaccante con forze, ruoli e moltiplicatore del difensore (quella del sorteggio di `resolve`).
static func attacker_chance(state: GameState, attackers: Array[Army], defenders: Array[Army], kind: String, defender_mult: float) -> float:
	var f := CombatRoles.forces(state, attackers, defenders, kind, defender_mult)
	return win_probability(float(f["attaccante"]), float(f["difensore"]))


## Risolve uno scontro tra due parti (ognuna di una sola fazione). `kind` e' una BattleResult.KIND_*.
## `defender_mult` e' il moltiplicatore della forza del difensore (vedi `defender_multiplier`).
## Modifica lo stato: perdite, valore dei vincitori, eserciti rimasti senza pile tolti da `state.armies`.
## Non muove nessuno: le ritirate sono compito del chiamante.
## Nell'assalto (difensore = guarnigione) e nella sortita (attaccante = guarnigione) una guarnigione
## sconfitta e' annientata: perde il 100% (manuale p31; per l'assalto vedi `assalto_annienta`).
static func resolve(state: GameState, region_id: String, attackers: Array[Army], defenders: Array[Army], kind: String, defender_mult: float) -> BattleResult:
	var c := state.rules.combat
	var r := BattleResult.new()
	r.kind = kind
	r.region = SimUtil.norm(region_id)
	if not attackers.is_empty():
		r.attacker_faction = attackers[0].faction
	if not defenders.is_empty():
		r.defender_faction = defenders[0].faction
	for a in attackers:
		r.attacker_army_ids.append(a.id)
	for a in defenders:
		r.defender_army_ids.append(a.id)
	r.attacker_men_before = men_of(attackers)
	r.defender_men_before = men_of(defenders)
	_set_forces(state, r, attackers, defenders, kind, defender_mult)
	r.roll = state.rng.randf()
	r.attacker_won = r.roll < r.attacker_win_probability
	if c.forced_outcome > 0:
		r.attacker_won = true
	elif c.forced_outcome < 0:
		r.attacker_won = false
	var winner_strength := r.defender_strength
	var loser_strength := r.attacker_strength
	if r.attacker_won:
		winner_strength = r.attacker_strength
		loser_strength = r.defender_strength
	var fractions := loss_fractions(winner_strength, loser_strength, c)
	var loser_fraction: float = fractions["perdente"]
	var winner_fraction: float = fractions["vincitore"]
	var garrison_lost := (kind == BattleResult.KIND_ASSAULT and r.attacker_won) or (kind == BattleResult.KIND_SALLY and not r.attacker_won)
	if garrison_lost and (kind == BattleResult.KIND_SALLY or c.assault_annihilates):
		loser_fraction = 1.0
	var winners := defenders
	var losers := attackers
	if r.attacker_won:
		winners = attackers
		losers = defenders
		r.attacker_loss_fraction = winner_fraction
		r.defender_loss_fraction = loser_fraction
	else:
		r.attacker_loss_fraction = loser_fraction
		r.defender_loss_fraction = winner_fraction
	# ADR-234: chi e' stato colpito dal tiro prima della mischia perde quegli uomini anche se vince
	r.attacker_loss_fraction = _with_volley(r.attacker_loss_fraction, r.attacker_volley)
	r.defender_loss_fraction = _with_volley(r.defender_loss_fraction, r.defender_volley)
	r.attacker_losses = apply_losses(attackers, r.attacker_loss_fraction, state.units)
	r.defender_losses = apply_losses(defenders, r.defender_loss_fraction, state.units)
	# valore: un tiro per ogni pila sopravvissuta del vincitore, sempre (anche al massimo)
	for a in winners:
		for s in a.stacks:
			var gain := state.rng.randf() < c.valour_chance
			if gain and s.value < c.valour_max:
				s.value += 1
	if state.rules.merge_after_battle:
		# ADR-146: dopo la battaglia le pile uguali che hanno perso uomini si accorpano (come nell'originale)
		for a in attackers + defenders:
			StackMerge.consolidate(state, a)
	for a in losers:
		if a.stacks.is_empty():
			state.remove_army(a)
	for a in winners:
		if a.stacks.is_empty():
			state.remove_army(a)
	return r


## Applica l'esito di una battaglia sulla tavola di guerra (ADR-177): uomini di ogni pila come alla fine della battaglia,
## valore ai vincitori, accorpamento e pile vuote tolte come in `resolve`. Le ritirate restano al chiamante. Il risultato
## porta anche forze e probabilita' dell'automatico, per i resoconti.
static func apply_tactical(state: GameState, region_id: String, attackers: Array[Army], defenders: Array[Army], kind: String, defender_mult: float,
		battle: TacticalBattle) -> BattleResult:
	var c := state.rules.combat
	var r := BattleResult.new()
	r.kind = kind
	r.region = SimUtil.norm(region_id)
	r.attacker_faction = attackers[0].faction if not attackers.is_empty() else ""
	r.defender_faction = defenders[0].faction if not defenders.is_empty() else ""
	for a in attackers:
		r.attacker_army_ids.append(a.id)
	for a in defenders:
		r.defender_army_ids.append(a.id)
	r.attacker_men_before = men_of(attackers)
	r.defender_men_before = men_of(defenders)
	_set_forces(state, r, attackers, defenders, kind, defender_mult)
	r.attacker_won = battle.attacker_won()
	r.roll = -1.0   # nessun sorteggio: ha deciso la tavola
	for u in battle.units:
		u.stack.men = maxi(0, u.men)
	for a in attackers + defenders:
		var kept: Array[UnitStack] = []
		for s in a.stacks:
			if s.men > 0:
				kept.append(s)
		a.stacks = kept
	r.attacker_losses = battle.side_losses(0)
	r.defender_losses = battle.side_losses(1)
	r.attacker_loss_fraction = float(r.attacker_losses) / float(maxi(1, r.attacker_men_before))
	r.defender_loss_fraction = float(r.defender_losses) / float(maxi(1, r.defender_men_before))
	var winners := attackers if r.attacker_won else defenders
	var losers := defenders if r.attacker_won else attackers
	for a in winners:
		for s in a.stacks:
			if state.rng.randf() < c.valour_chance and s.value < c.valour_max:
				s.value += 1
	if state.rules.merge_after_battle:
		for a in attackers + defenders:
			StackMerge.consolidate(state, a)
	for a in losers + winners:
		if a.stacks.is_empty():
			state.remove_army(a)
	return r

