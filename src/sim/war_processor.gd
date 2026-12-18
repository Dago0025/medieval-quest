class_name WarProcessor
extends RefCounted
## Guerra del fine anno (spec. fase 3 §1 e §3): battaglie in campo e scontri navali, ritirate,
## assedi, conquiste e fazioni distrutte. `TurnProcessor.end_year` la chiama dopo il movimento.
##
## Ordine fisso: regioni nell'ordine di dichiarazione, fazioni nell'ordine di dichiarazione,
## eserciti in ordine di id. Ogni estrazione casuale passa da `Combat` e da `state.rng`.
##
## Regole non documentate, tutte PROVVISORIE (catalogo r.88, r.101-r.108):
## - una ritirata verso una provincia confinante propria o verso la regione di partenza e'
##   possibile solo se li' non ci sono eserciti di una fazione in guerra con chi si ritira;
## - la ritirata al punto di partenza vale per ogni esercito che si e' mosso almeno una volta
##   (non solo per chi e' arrivato quest'anno), cosi' chi assedia e perde contro un esercito di
##   soccorso torna indietro invece di essere catturato;
## - un esercito entra nel castello per intero o per niente (peso: cavalleria doppia, max 16);
## - le flotte sconfitte tornano da dove sono venute o vanno nel primo mare confinante libero
##   (il manuale non descrive le ritirate navali); senza vie sono affondate (catturate);
## - ADR-073: chi perde e si ritira lascia prigioniera una quota dei sopravvissuti; chi e' catturato per intero, la
##   guarnigione espugnata o affamata e il comandante di un esercito annientato diventano prigionieri (PrisonerProcessor);
## - un assedio appena iniziato non conta il primo anno: la fame comincia dal fine anno seguente;
## - una guarnigione che cede per fame o perde un assalto o una sortita sparisce (nessun riscatto
##   prima della fase 5).


# --- guerra e movimento ---------------------------------------------------------------------


## Fazioni che una fazione attacca entrando in `region_id`: il proprietario della provincia (se
## altrui) e le fazioni con eserciti (flotte, per una flotta) gia' presenti. In ordine di scoperta.
## Fase 5a: gli eserciti (e le flotte) alleati gia' presenti non sono ostili (si sta nella stessa regione senza
## combattere); entrare in una provincia di un alleato o di chi ha una tregua con noi resta un attacco (nessun
## diritto di passaggio: PROVVISORIA) e rompe il trattato (`DiplomacyProcessor.break_for_attack`).
## In mare (segnalazione di Federico, 2026-11-13) le flotte di chi non e' in guerra con noi convivono nella stessa zona,
## come nell'originale: sono ostili solo le flotte delle fazioni in guerra (ribelli compresi). Per attaccare una flotta
## neutrale la si sceglie come bersaglio (GameCommands.order_naval_attack, con la conferma dell'interfaccia).
static func hostile_factions(state: GameState, faction_id: String, fleet: bool, region_id: String) -> Array[String]:
	var key := SimUtil.norm(faction_id)
	var out: Array[String] = []
	var region := state.campaign.region(region_id)
	if region == null:
		return out
	if not region.is_sea:
		var province := state.province(region.id)
		if province != null and province.owner != "" and province.owner != key:
			out.append(province.owner)
	for a in state.armies_in(region.id):
		if a.faction != key and a.is_fleet == fleet and not a.stacks.is_empty() and not out.has(a.faction) and not state.is_allied(key, a.faction):
			if region.is_sea and not state.at_war(key, a.faction):
				continue
			out.append(a.faction)
	return out


# --- battaglie in campo ------------------------------------------------------------------


## Battaglie in campo e scontri navali di tutte le regioni, nell'ordine di dichiarazione delle regioni.
static func field_battles(state: GameState) -> void:
	var cursor := FieldBattleCursor.start(state)
	var pending := cursor.next(state)
	while pending != null:
		resolve_pending(state, pending, {})
		pending = cursor.next(state)


## Regioni in cui stanno (fuori dal castello) eserciti di almeno due fazioni in guerra tra loro (per `FieldBattleCursor`).
static func contested_regions(state: GameState) -> Dictionary:
	return _contested_regions(state)


## Regioni in cui stanno (fuori dal castello) eserciti di almeno due fazioni in guerra tra loro.
static func _contested_regions(state: GameState) -> Dictionary:
	var seen := {}
	for a in state.armies:
		if a.in_castle or a.stacks.is_empty():
			continue
		if not seen.has(a.region):
			seen[a.region] = [] as Array[String]
		var list: Array = seen[a.region]
		if not list.has(a.faction):
			list.append(a.faction)
	var out := {}
	for region_id in seen:
		var factions: Array = seen[region_id]
		for i in factions.size():
			for j in range(i + 1, factions.size()):
				if state.at_war(str(factions[i]), str(factions[j])):
					out[region_id] = true
	return out


## Prossima battaglia della regione (prima coppia in guerra tra le fazioni presenti fuori dal castello), senza risolverla;
## null se nella regione non c'e' piu' nessuno da combattere.
static func prepare_battle(state: GameState, region: CampaignData.Region) -> PendingBattle:
	var field := _field_armies(state, region.id)
	var pair := _first_war_pair(state, _factions_present(state, field))
	if pair.is_empty():
		return null
	var armies_a := _armies_of_faction(field, pair[0])
	var armies_b := _armies_of_faction(field, pair[1])
	var attacker_id := _pick_attacker(state, region, pair[0], pair[1], armies_a, armies_b)
	var p := PendingBattle.new()
	p.region = region
	p.attackers = armies_a
	p.defenders = armies_b
	if attacker_id == pair[1]:
		p.attackers = armies_b
		p.defenders = armies_a
	p.attacker_faction = p.attackers[0].faction
	p.defender_faction = p.defenders[0].faction
	p.kind = BattleResult.KIND_NAVAL if region.is_sea else BattleResult.KIND_FIELD
	p.defender_mult = Combat.defender_multiplier(state, p.kind, 0)
	return p


## Risolve una battaglia preparata da `prepare_battle`. `choice["modo"]`: "auto" (o assente) = risoluzione automatica
## di sempre; "ritirata" = il difensore ripiega senza combattere (se tutti i suoi eserciti hanno una via, altrimenti si
## combatte in automatico); "tavola" = battaglia sulla tavola di guerra: `choice["battaglia"]` (TacticalBattle gia'
## schierata o gia' combattuta dall'interfaccia) oppure schieramento automatico, con `choice["schieramento"]` e
## `choice["lato"]` per le caselle scelte dal giocatore. Restituisce il BattleResult (per la ritirata: senza perdite, vince l'attaccante).
static func resolve_pending(state: GameState, pending: PendingBattle, choice: Dictionary) -> BattleResult:
	var mode := str(choice.get("modo", PendingBattle.MODE_AUTO))
	var region := pending.region
	if pending.siege != null:
		return _resolve_siege_pending(state, pending, choice)
	if mode == PendingBattle.MODE_WITHDRAW and pending.can_withdraw(state, pending.defender_faction):
		return _withdraw(state, pending)
	var result: BattleResult = null
	var battle: TacticalBattle = null
	if mode == PendingBattle.MODE_TABLE:
		battle = choice.get("battaglia") as TacticalBattle
		if battle == null:
			battle = prepare_table(state, pending)
			if choice.get("schieramento") is Dictionary:
				battle.deploy_from(int(choice.get("lato", 0)), choice["schieramento"])
		if not battle.finished:
			battle.run()
		result = Combat.apply_tactical(state, region.id, pending.attackers, pending.defenders, pending.kind, pending.defender_mult, battle)
	else:
		result = Combat.resolve(state, region.id, pending.attackers, pending.defenders, pending.kind, pending.defender_mult)
	var losers := pending.defenders
	var winners := pending.attackers
	if not result.attacker_won:
		losers = pending.attackers
		winners = pending.defenders
	# ritirata suonata sulla tavola: lasciano prigionieri solo gli uomini ancora a contatto (spec. «Ritirata durante la battaglia»)
	var capture_share := state.rules.combat.capture_share
	if battle != null and battle.retreated_side >= 0:
		state.rules.combat.capture_share = capture_share * battle.contact_share(battle.retreated_side)
	for a in losers:
		if state.armies.has(a):
			_retreat(state, a, region, result)
		elif not a.is_fleet:
			PrisonerProcessor.capture_commander(state, a.id, a.faction, region.id, result.winner_faction(), PrisonerProcessor.captor_commander(state, result))
	state.rules.combat.capture_share = capture_share
	_emit_battle(state, result, region.id, {"ritirata_suonata": battle != null and battle.retreated_side >= 0})
	if pending.kind == BattleResult.KIND_NAVAL:
		for p in Admirals.after_battle(state, winners, losers):
			var fleet := state.army(int(p["esercito"]))
			state.add_event(GameState.EV_ADMIRAL_PROMOTED, {"fazione": fleet.faction if fleet != null else "", "esercito": int(p["esercito"]),
				"regione": region.id, "nome": str(p["nome"]), "stelle": int(p["stelle"]),
				"testo": Lang.t("L'ammiraglio %s sale a %d stelle dopo la vittoria in %s.") % [str(p["nome"]), int(p["stelle"]), region_label(state, region.id)]})
	return result


## Assalto o sortita con la scelta del giocatore: "ritirata" = l'assediante rinuncia all'assalto o la guarnigione resta
## nelle mura (l'assedio fa il suo anno di fame), "tavola" = sulla tavola con le mura, altrimenti in automatico.
static func _resolve_siege_pending(state: GameState, pending: PendingBattle, choice: Dictionary) -> BattleResult:
	var mode := str(choice.get("modo", PendingBattle.MODE_AUTO))
	if mode == PendingBattle.MODE_WITHDRAW:
		var besiegers := pending.attackers if pending.kind == BattleResult.KIND_ASSAULT else pending.defenders
		var garrison := pending.defenders if pending.kind == BattleResult.KIND_ASSAULT else pending.attackers
		for a in besiegers:
			a.assault_ordered = false
		_siege_year(state, pending.siege, besiegers, garrison, pending.castle_level)
		return null
	var battle: TacticalBattle = null
	var result: BattleResult = null
	if mode == PendingBattle.MODE_TABLE:
		battle = choice.get("battaglia") as TacticalBattle
		if battle == null:
			battle = prepare_table(state, pending)
		if not battle.finished:
			battle.run()
		result = Combat.apply_tactical(state, pending.region_id(), pending.attackers, pending.defenders, pending.kind, pending.defender_mult, battle)
	else:
		result = Combat.resolve(state, pending.region_id(), pending.attackers, pending.defenders, pending.kind, pending.defender_mult)
	_after_siege_battle(state, pending, result, battle)
	return result


## Tavola di guerra pronta per la battaglia (ADR-177): unita' create e schierate in automatico da entrambe le parti
## (l'interfaccia poi rischiera quelle del giocatore). Non cambia lo stato della partita.
static func prepare_table(state: GameState, pending: PendingBattle) -> TacticalBattle:
	var battle := TacticalBattle.from_pending(state, pending, TacticalBattle.seed_for(state, pending))
	battle.set_siege(pending.kind == BattleResult.KIND_ASSAULT)
	battle.auto_deploy(0)
	battle.auto_deploy(1)
	return battle


## Ritirata prima dello scontro (tavola di guerra, ADR-177): gli eserciti del difensore ripiegano come dopo una sconfitta
## (castello, provincia amica, ritorno) ma senza perdite ne' prigionieri; il campo resta all'attaccante, che non prende valore.
static func _withdraw(state: GameState, pending: PendingBattle) -> BattleResult:
	var r := BattleResult.new()
	r.kind = pending.kind
	r.region = pending.region_id()
	r.attacker_faction = pending.attacker_faction
	r.defender_faction = pending.defender_faction
	for a in pending.attackers:
		r.attacker_army_ids.append(a.id)
	for a in pending.defenders:
		r.defender_army_ids.append(a.id)
	r.attacker_men_before = Combat.men_of(pending.attackers)
	r.defender_men_before = Combat.men_of(pending.defenders)
	r.attacker_won = true
	for a in pending.defenders:
		var to := retreat_route(state, a, pending.region)
		var case_name := "castello" if to == pending.region.id else "ritirata_volontaria"
		if case_name == "castello":
			a.in_castle = true
		_record_retreat(state, a, pending.region.id, to, case_name, r)
	state.add_event(GameState.EV_WITHDRAWAL, {"fazione": pending.defender_faction, "nemico": pending.attacker_faction, "regione": r.region,
		"eserciti": r.defender_army_ids.duplicate(), "uomini": r.defender_men_before,
		"testo": Lang.t("%s si ritira da %s senza combattere davanti a %s.") % [SimUtil.faction_label(pending.defender_faction),
			region_label(state, r.region), SimUtil.faction_label(pending.attacker_faction)]})
	for item in r.retreats:
		var e: Dictionary = (item as Dictionary).duplicate()
		e["regione"] = r.region
		state.add_event(GameState.EV_RETREAT, e)
	return r


## Eserciti (o flotte) della regione fuori dal castello, in ordine di id.
static func _field_armies(state: GameState, region_id: String) -> Array[Army]:
	var out: Array[Army] = []
	for a in state.armies:
		if a.region == region_id and not a.in_castle and not a.stacks.is_empty():
			out.append(a)
	return out


## Fazioni presenti, nell'ordine di dichiarazione delle fazioni.
static func _factions_present(state: GameState, armies: Array[Army]) -> Array[String]:
	var out: Array[String] = []
	for f in state.factions:
		for a in armies:
			if a.faction == f.id:
				out.append(f.id)
				break
	for a in armies:
		if not out.has(a.faction):
			out.append(a.faction)
	return out


## Prima coppia in guerra (nell'ordine delle fazioni), vuota se non ce ne sono.
static func _first_war_pair(state: GameState, present: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for i in present.size():
		for j in range(i + 1, present.size()):
			if state.at_war(present[i], present[j]):
				out.append(present[i])
				out.append(present[j])
				return out
	return out


static func _armies_of_faction(armies: Array[Army], faction_id: String) -> Array[Army]:
	var out: Array[Army] = []
	for a in armies:
		if a.faction == faction_id:
			out.append(a)
	return out


## Attaccante = chi e' entrato quest'anno nella regione. Se sono entrati entrambi o nessuno:
## il proprietario della provincia difende; altrimenti attacca la fazione prima nell'ordine.
static func _pick_attacker(state: GameState, region: CampaignData.Region, first: String, second: String, armies_first: Array[Army], armies_second: Array[Army]) -> String:
	var first_arrived := _any_arrived(state, armies_first)
	var second_arrived := _any_arrived(state, armies_second)
	if first_arrived and not second_arrived:
		return first
	if second_arrived and not first_arrived:
		return second
	if not region.is_sea:
		var province := state.province(region.id)
		if province != null:
			if province.owner == first:
				return second
			if province.owner == second:
				return first
	return first


static func _any_arrived(state: GameState, armies: Array[Army]) -> bool:
	for a in armies:
		if a.arrived_in(state.year):
			return true
	return false


# --- ritirate -------------------------------------------------------------------------------


## Ritirata di un esercito perdente (manuale p32, cinque casi in quest'ordine). Registra l'esito
## in `result.retreats` o `result.captures`; gli eventi li crea `_emit_battle`.
static func _retreat(state: GameState, army: Army, region: CampaignData.Region, result: BattleResult) -> void:
	if army.is_fleet:
		_retreat_fleet(state, army, region, result)
		return
	var province := state.province(region.id)
	# ADR-073: prima della ritirata una parte dei sopravvissuti resta prigioniera (manuale p56); chi poi non ha vie e' catturato tutto
	if _retreat_route(state, army, region) != "":
		var taken := PrisonerProcessor.take_share(state, army, region.id, result.winner_faction(), PrisonerProcessor.captor_commander(state, result))
		if taken > 0:
			result.captures.append({"esercito": army.id, "fazione": army.faction, "uomini": taken, "caso": "ritirata",
				"testo": Lang.t("%d uomini %s sono fatti prigionieri a %s.") % [taken, CampaignUiText.force_of(army.faction, army.is_fleet, "di"), region_label(state, region.id)]})
	# 1. difensore nella propria provincia con castello e posto in guarnigione
	if province != null and province.owner == army.faction and Combat.castle_level(state, region.id) > 0:
		if Combat.garrison_load(state, region.id) + Combat.garrison_weight(state, army, region.id) <= Combat.garrison_capacity(state, region.id) \
				and Combat.castle_has_army_slot(state, region.id):   # al massimo 3 armate nel castello (02/12/2026)
			army.in_castle = true
			army.path = PackedStringArray()
			army.sea_route = PackedStringArray()
			army.assault_ordered = false
			_record_retreat(state, army, region.id, region.id, "castello", result)
			return
	# 2. una provincia confinante propria (la prima nell'ordine di SetNeighbours)
	for n in region.neighbours:
		var neighbour := state.campaign.region(n)
		if neighbour == null or neighbour.is_sea:
			continue
		var owned := state.province(neighbour.id)
		if owned != null and owned.owner == army.faction and not _hostile_present(state, neighbour.id, army.faction, false):
			_record_retreat(state, army, region.id, neighbour.id, "provincia_amica", result)
			return
	# 3. torna alla regione da cui e' partito; 4. arrivato dal mare: catturato; 5. nessuna via: catturato
	if army.from_region != "":
		var origin := state.campaign.region(army.from_region)
		if origin != null and origin.is_sea:
			_capture(state, army, region.id, "sbarco", result)
			return
		if origin != null and origin.id != region.id and not _hostile_present(state, origin.id, army.faction, false):
			_record_retreat(state, army, region.id, origin.id, "ritorno", result)
			return
	_capture(state, army, region.id, "nessuna_via", result)


## Dove si ritirerebbe l'esercito di terra sconfitto ("" = catturato): stesse regole e stesso ordine di `_retreat`.
static func _retreat_route(state: GameState, army: Army, region: CampaignData.Region) -> String:
	var province := state.province(region.id)
	if province != null and province.owner == army.faction and Combat.castle_level(state, region.id) > 0:
		if Combat.garrison_load(state, region.id) + Combat.garrison_weight(state, army, region.id) <= Combat.garrison_capacity(state, region.id) \
				and Combat.castle_has_army_slot(state, region.id):
			return region.id
	for n in region.neighbours:
		var neighbour := state.campaign.region(n)
		if neighbour == null or neighbour.is_sea:
			continue
		var owned := state.province(neighbour.id)
		if owned != null and owned.owner == army.faction and not _hostile_present(state, neighbour.id, army.faction, false):
			return neighbour.id
	if army.from_region != "":
		var origin := state.campaign.region(army.from_region)
		if origin != null and not origin.is_sea and origin.id != region.id and not _hostile_present(state, origin.id, army.faction, false):
			return origin.id
	return ""


## PROVVISORIA (catalogo r.108: ritirate navali non descritte): la flotta torna da dove e' venuta,
## altrimenti va nel primo mare confinante senza flotte nemiche, altrimenti e' affondata.
static func _retreat_fleet(state: GameState, army: Army, region: CampaignData.Region, result: BattleResult) -> void:
	if army.from_region != "":
		var origin := state.campaign.region(army.from_region)
		if origin != null and origin.is_sea and origin.id != region.id and not _hostile_present(state, origin.id, army.faction, true):
			_record_retreat(state, army, region.id, origin.id, "ritorno", result)
			return
	for n in region.neighbours:
		var neighbour := state.campaign.region(n)
		# mai in un oceano che la flotta non puo' tenere (14/12/2026): sarebbe una traversata prima del tempo
		if neighbour != null and neighbour.is_sea and not _hostile_present(state, neighbour.id, army.faction, true) and Combat.ocean_problem(state, army, neighbour.id) == "":
			_record_retreat(state, army, region.id, neighbour.id, "mare_vicino", result)
			return
	_capture(state, army, region.id, "nessuna_via", result)


## Come `_retreat_route`, per gli altri moduli (PendingBattle: ritirata prima dello scontro).
static func retreat_route(state: GameState, army: Army, region: CampaignData.Region) -> String:
	return _retreat_route(state, army, region)


## Come `_hostile_present`, per gli altri moduli (PrisonerProcessor).
static func hostile_present(state: GameState, region_id: String, faction_id: String, fleet: bool) -> bool:
	return _hostile_present(state, region_id, faction_id, fleet)


## Vero se nella regione ci sono (anche nel castello) eserciti, o flotte, di fazioni in guerra con `faction_id`.
static func _hostile_present(state: GameState, region_id: String, faction_id: String, fleet: bool) -> bool:
	for a in state.armies:
		if a.region == region_id and a.is_fleet == fleet and not a.stacks.is_empty() and state.at_war(a.faction, faction_id):
			return true
	return false


static func _record_retreat(state: GameState, army: Army, from_id: String, to_id: String, case_name: String, result: BattleResult) -> void:
	army.region = to_id
	if case_name != "castello":
		army.in_castle = false
	army.path = PackedStringArray()
	army.sea_route = PackedStringArray()
	army.assault_ordered = false
	army.from_region = ""
	army.arrived_year = 0
	var text := ""
	if case_name == "castello":
		text = Lang.t("%s si ritira nel castello di %s.") % [CampaignUiText.cap(CampaignUiText.force_of(army.faction, army.is_fleet)), region_label(state, from_id)]
	else:
		text = Lang.t("%s si ritira da %s a %s.") % [CampaignUiText.cap(CampaignUiText.force_of(army.faction, army.is_fleet)), region_label(state, from_id), region_label(state, to_id)]
	result.retreats.append({"esercito": army.id, "fazione": army.faction, "da": from_id, "a": to_id, "caso": case_name, "testo": text})


## Esercito catturato: tolto dal campo; le truppe di terra e il comandante diventano prigionieri del vincitore (ADR-073).
static func _capture(state: GameState, army: Army, region_id: String, case_name: String, result: BattleResult) -> void:
	var men := army.men_total()
	if not army.is_fleet:
		PrisonerProcessor.capture_army(state, army, region_id, result.winner_faction(), PrisonerProcessor.captor_commander(state, result))
	var text := Lang.t("%s (%d uomini) è catturata a %s.") % [CampaignUiText.cap(CampaignUiText.force_of(army.faction, false)), men, region_label(state, region_id)]
	if army.is_fleet:
		text = Lang.t("%s %s una flotta a %s (%d navi affondate).") % [CampaignUiText.fsubj(army.faction), CampaignUiText.fverb(army.faction, Lang.t("perde"), Lang.t("perdono")), region_label(state, region_id), men]
	result.captures.append({"esercito": army.id, "fazione": army.faction, "uomini": men, "caso": case_name, "testo": text})
	state.remove_army(army)


# --- eventi delle battaglie ----------------------------------------------------------------------


## Eventi di una battaglia: prima EV_BATTLE (con i dettagli), poi le ritirate e le catture.
## `extra` e' unito ai dettagli di EV_BATTLE.
static func _emit_battle(state: GameState, result: BattleResult, region_id: String, extra: Dictionary) -> void:
	var label := region_label(state, region_id)
	var intro := Lang.t("Battaglia a %s") % label
	if result.kind == BattleResult.KIND_NAVAL:
		intro = Lang.t("Battaglia navale in %s") % label
	elif result.kind == BattleResult.KIND_ASSAULT:
		intro = Lang.t("Assalto al castello di %s") % label
	elif result.kind == BattleResult.KIND_SALLY:
		intro = Lang.t("Sortita dal castello di %s") % label
	var text := Lang.t("%s: %s (%d uomini) contro %s (%d); vince %s. Perdite: %d contro %d.") % [
		intro,
		SimUtil.faction_label(result.attacker_faction), result.attacker_men_before,
		SimUtil.faction_label(result.defender_faction), result.defender_men_before,
		SimUtil.faction_label(result.winner_faction()),
		result.attacker_losses, result.defender_losses,
	]
	var data := result.to_dict()
	data["fazione"] = result.attacker_faction
	data["regione"] = region_id
	data["testo"] = text
	data.merge(extra, true)
	state.add_event(GameState.EV_BATTLE, data)
	for item in result.retreats:
		var d: Dictionary = item
		var e := d.duplicate()
		e["regione"] = region_id
		state.add_event(GameState.EV_RETREAT, e)
	for item in result.captures:
		var d: Dictionary = item
		var e := d.duplicate()
		e["regione"] = region_id
		state.add_event(GameState.EV_CAPTURED_UNITS, e)


# --- assedi ---------------------------------------------------------------------------------------


## Gestione degli assedi del fine anno: nuovi assedi (che non contano il primo anno), poi per ogni
## assedio gia' in corso assalto, sortita oppure un anno di fame.
static func process_sieges(state: GameState) -> void:
	for siege in siege_queue(state):
		if state.siege_in(siege.region) != siege:
			continue
		var pending := prepare_siege_battle(state, siege)
		if pending != null:
			resolve_pending(state, pending, {})


## Assedi da elaborare quest'anno, nell'ordine di sempre (dopo `refresh_sieges`: i nuovi non contano il primo anno).
## Prima di elaborarne uno controllare che sia ancora quello della regione (`state.siege_in`).
static func siege_queue(state: GameState) -> Array[SiegeState]:
	var fresh := refresh_sieges(state)
	var out: Array[SiegeState] = []
	for siege in state.sieges_in_order():
		if not fresh.has(siege.region):
			out.append(siege)
	return out


## Allinea gli assedi agli eserciti presenti: crea quelli nuovi (guarnigione nel castello e un
## esercito in guerra fuori), aggiorna gli eserciti assedianti, chiude quelli senza assedianti o
## senza guarnigione (e fa uscire dal castello la guarnigione). Restituisce le regioni dei nuovi assedi.
static func refresh_sieges(state: GameState) -> Dictionary:
	var created := {}
	var garrison := {}
	var field := {}
	for a in state.armies:
		if a.is_fleet or a.stacks.is_empty() or RouteBands.is_band(state, a):   # i predoni non assediano
			continue
		var bucket := field
		if a.in_castle:
			bucket = garrison
		if not bucket.has(a.region):
			bucket[a.region] = [] as Array[Army]
		var list: Array = bucket[a.region]
		list.append(a)
	for region in state.campaign.land_regions():
		var inside: Array = garrison.get(region.id, [])
		var outside: Array = field.get(region.id, [])
		var siege := state.siege_in(region.id)
		if inside.is_empty():
			if siege != null:
				_end_siege(state, siege, "guarnigione_assente")
			continue
		var first_inside: Army = inside[0]
		var garrison_faction := first_inside.faction
		var besieger := ""
		if siege != null and state.at_war(siege.faction, garrison_faction) and _has_faction(outside, siege.faction):
			besieger = siege.faction
		else:
			for item in outside:
				var candidate: Army = item
				if state.at_war(candidate.faction, garrison_faction):
					besieger = candidate.faction
					break
		if besieger == "":
			# nessun assediante: la guarnigione resta nel castello (dal 2026-11-10, richiesta di Federico: le reclute nascono
			# nel castello e ci restano finche' non le si fa uscire o muovere; prima usciva da sola a fine anno)
			if siege != null:
				_end_siege(state, siege, "tolto")
			continue
		if siege == null:
			siege = SiegeState.new(region.id, besieger, 0)
			state.sieges[region.id] = siege
			created[region.id] = true
			state.add_event(GameState.EV_SIEGE_STARTED, {
				"fazione": besieger,
				"regione": region.id,
				"assediata": garrison_faction,
				"testo": Lang.t("%s assedia il castello di %s (%s).") % [SimUtil.faction_label(besieger), region_label(state, region.id), SimUtil.faction_label(garrison_faction)],
			})
		elif siege.faction != besieger:
			siege.faction = besieger
			siege.years = 0
		siege.army_ids = PackedInt32Array()
		for item in outside:
			var besieging: Army = item
			if besieging.faction == besieger:
				siege.army_ids.append(besieging.id)
	return created


static func _has_faction(armies: Array, faction_id: String) -> bool:
	for item in armies:
		var a: Army = item
		if a.faction == faction_id:
			return true
	return false


## Un anno di un assedio in corso (tavola di guerra, ADR-177): se c'e' una battaglia (assalto ordinato dall'assediante o
## sortita della guarnigione molto piu' forte) la prepara e la restituisce senza risolverla; altrimenti fa da sola quello che
## serve (assedio tolto, anno di fame, resa) e restituisce null.
static func prepare_siege_battle(state: GameState, siege: SiegeState) -> PendingBattle:
	var c := state.rules.combat
	var region_id := siege.region
	var garrison: Array[Army] = []
	var besiegers: Array[Army] = []
	for a in state.armies:
		if a.region != region_id or a.is_fleet or a.stacks.is_empty():
			continue
		if a.in_castle:
			garrison.append(a)
		elif a.faction == siege.faction:
			besiegers.append(a)
	if besiegers.is_empty():
		_end_siege(state, siege, "tolto")
		return null
	if garrison.is_empty():
		return null   # niente da assediare: la provincia passa all'assediante nel passo delle conquiste
	var level := Combat.castle_level(state, region_id)
	var p := PendingBattle.new()
	p.region = state.campaign.region(region_id)
	p.siege = siege
	p.castle_level = level
	for a in besiegers:
		if a.assault_ordered:
			p.kind = BattleResult.KIND_ASSAULT
	if p.kind == BattleResult.KIND_ASSAULT:
		p.attackers = besiegers
		p.defenders = garrison
		p.defender_mult = Combat.defender_multiplier(state, BattleResult.KIND_ASSAULT, level) * LegendarySites.region_factor(state, region_id, "difesa")   # luoghi leggendari (Danevirke, Muraglia)
	else:
		var garrison_strength := Combat.side_strength(state, garrison)
		var besieger_strength := Combat.side_strength(state, besiegers)
		if not (besieger_strength > 0.0 and garrison_strength > c.sally_threshold * besieger_strength):
			_siege_year(state, siege, besiegers, garrison, level)
			return null
		p.kind = BattleResult.KIND_SALLY
		p.attackers = garrison
		p.defenders = besiegers
		p.defender_mult = Combat.defender_multiplier(state, BattleResult.KIND_SALLY, level)
	p.attacker_faction = p.attackers[0].faction
	p.defender_faction = p.defenders[0].faction
	return p


## Esito di un assalto o di una sortita (dopo `Combat.resolve` o `Combat.apply_tactical`): catture, ritirate, eventi.
## `battle` e' la tavola (null in automatico): un assalto interrotto con la ritirata lascia l'assedio in corso e allontana
## la resa per fame; una sortita interrotta riporta la guarnigione nel castello.
static func _after_siege_battle(state: GameState, pending: PendingBattle, result: BattleResult, battle: TacticalBattle) -> void:
	var siege := pending.siege
	var region_id := siege.region
	var region := pending.region
	if pending.kind == BattleResult.KIND_ASSAULT:
		var besiegers := pending.attackers
		var garrison := pending.defenders
		for a in besiegers:
			a.assault_ordered = false
		var interrupted := battle != null and battle.retreated_side == 0
		if result.attacker_won:
			for a in garrison:
				if state.armies.has(a):
					_capture(state, a, region_id, "castello_espugnato", result)
				else:
					PrisonerProcessor.capture_commander(state, a.id, a.faction, region_id, siege.faction, PrisonerProcessor.captor_commander(state, result))
		elif interrupted:
			# spec. «Interrompere l'assalto»: gli assedianti restano, l'assedio continua e la resa per fame si allontana
			siege.years = maxi(0, siege.years - battle.rules.siege_extra_years)
		else:
			for a in besiegers:
				if state.armies.has(a):
					_retreat(state, a, region, result)
		var outcome := Lang.t("espugnato") if result.attacker_won else (Lang.t("assalto interrotto, l'assedio continua") if interrupted else Lang.t("respinto"))
		state.add_event(GameState.EV_ASSAULT, {
			"fazione": siege.faction,
			"regione": region_id,
			"vittoria": result.attacker_won,
			"interrotto": interrupted,
			"testo": Lang.t("%s assalta il castello di %s: %s.") % [SimUtil.faction_label(siege.faction), region_label(state, region_id), outcome],
		})
		_emit_battle(state, result, region_id, {})
		return
	var garrison_s := pending.attackers
	var besiegers_s := pending.defenders
	var back_inside := battle != null and battle.retreated_side == 0
	if result.attacker_won:
		for a in besiegers_s:
			if state.armies.has(a):
				_retreat(state, a, region, result)
	elif not back_inside:
		for a in garrison_s:
			if not state.armies.has(a):
				PrisonerProcessor.capture_commander(state, a.id, a.faction, region_id, siege.faction, PrisonerProcessor.captor_commander(state, result))
	var garrison_faction := pending.attacker_faction
	var told := Lang.t("respinge gli assedianti") if result.attacker_won else (Lang.t("rientra nelle mura") if back_inside else Lang.t("e' annientata"))
	state.add_event(GameState.EV_SALLY, {
		"fazione": garrison_faction,
		"regione": region_id,
		"vittoria": result.attacker_won,
		"testo": Lang.t("La guarnigione di %s (%s) fa una sortita: %s.") % [region_label(state, region_id), SimUtil.faction_label(garrison_faction), told],
	})
	_emit_battle(state, result, region_id, {})


## Un anno di assedio senza battaglia: la fame avanza e, raggiunto il limite del grado, la guarnigione si arrende.
static func _siege_year(state: GameState, siege: SiegeState, besiegers: Array[Army], garrison: Array[Army], level: int) -> void:
	var c := state.rules.combat
	var region_id := siege.region
	siege.years += 1
	siege.army_ids = PackedInt32Array()
	for a in besiegers:
		siege.army_ids.append(a.id)
	if siege.years >= c.starve_after(level) + LegendarySites.region_int(state, region_id, "anni_assedio"):
		var men := Combat.men_of(garrison)
		var garrison_faction := garrison[0].faction
		var captor_id := 0
		for a in besiegers:
			var bc := state.commander_of(a.id)
			if bc != null:
				captor_id = bc.id
				break
		for a in garrison:
			PrisonerProcessor.capture_army(state, a, region_id, siege.faction, captor_id)   # ADR-073: la guarnigione affamata si arrende
			state.remove_army(a)
		state.add_event(GameState.EV_STARVED, {
			"fazione": garrison_faction,
			"regione": region_id,
			"assediante": siege.faction,
			"anni": siege.years,
			"uomini": men,
			"testo": Lang.t("La guarnigione di %s (%s) cede per fame dopo %d anni di assedio.") % [region_label(state, region_id), SimUtil.faction_label(garrison_faction), siege.years],
		})



## Chiude un assedio: la guarnigione rimasta esce dal castello, gli ordini d'assalto cadono.
## `reason`: tolto, guarnigione_assente, conquista.
static func _end_siege(state: GameState, siege: SiegeState, reason: String) -> void:
	state.sieges.erase(siege.region)
	for a in state.armies:
		if a.region == siege.region and not a.is_fleet:
			a.assault_ordered = false   # la guarnigione resta nel castello anche ad assedio finito (2026-11-10)
	var text := Lang.t("L'assedio di %s e' terminato (%s).") % [region_label(state, siege.region), _reason_label(reason)]
	state.add_event(GameState.EV_SIEGE_ENDED, {
		"fazione": siege.faction,
		"regione": siege.region,
		"motivo": reason,
		"anni": siege.years,
		"testo": text,
	})


static func _reason_label(reason: String) -> String:
	if reason == "tolto":
		return Lang.t("gli assedianti se ne sono andati o sono stati sconfitti")
	if reason == "guarnigione_assente":
		return Lang.t("il castello e' vuoto")
	if reason == "conquista":
		return Lang.t("la provincia e' stata conquistata")
	return reason


# --- conquiste e fazioni distrutte -------------------------------------------------------------------


## Una provincia passa all'attaccante quando non ci sono piu' eserciti del proprietario (ne' in
## campo ne' in guarnigione) e c'e' un esercito di una fazione in guerra con lui fuori dal castello.
## Code svuotate, tassa normale; alcuni edifici vanno persi (ConquestDamage, PROVVISORIA).
static func conquests(state: GameState) -> void:
	var present := {}
	for a in state.armies:
		if a.is_fleet or a.stacks.is_empty():
			continue
		if not present.has(a.region):
			present[a.region] = [] as Array[Army]
		var list: Array = present[a.region]
		list.append(a)
	for p in state.provinces:
		var here: Array = present.get(p.id, [])
		if here.is_empty():
			continue
		var owner_present := false
		for item in here:
			var a: Army = item
			if a.faction == p.owner:
				owner_present = true
		if owner_present:
			continue
		# fase 5c: un esercito crociato conquista solo il suo bersaglio, non le province che attraversa
		var capable: Array = []
		for item in here:
			var able: Army = item
			if PapacyProcessor.may_conquer(able, p.id) and not RouteBands.is_band(state, able):   # i predoni non conquistano
				capable.append(able)
		var conqueror := ""
		var siege := state.siege_in(p.id)
		if siege != null and state.at_war(siege.faction, p.owner) and _has_faction(capable, siege.faction):
			conqueror = siege.faction
		else:
			for item in capable:
				var candidate: Army = item
				if not candidate.in_castle and state.at_war(candidate.faction, p.owner):
					conqueror = candidate.faction
					break
		if conqueror != "":
			_conquer(state, p, conqueror, ConquestDamage.MEANS_SIEGE if siege != null else ConquestDamage.MEANS_FIELD)
	refresh_sieges(state)


## La provincia passa a `conqueror` fuori dal passo delle conquiste (porte aperte da una spia, guarnigione
## corrotta, fase 5a): stesse conseguenze di una conquista (assedio chiuso, code svuotate, EV_PROVINCE_CAPTURED). `means`
## e' il modo per i danni agli edifici (ConquestDamage: «porte» per la spia, «corruzione» per la guarnigione corrotta).
static func transfer_province(state: GameState, province: ProvinceState, conqueror: String, means: String = ConquestDamage.MEANS_FIELD) -> void:
	_conquer(state, province, conqueror, means)


static func _conquer(state: GameState, province: ProvinceState, conqueror: String, means: String = ConquestDamage.MEANS_FIELD) -> void:
	var previous := province.owner
	var siege := state.siege_in(province.id)
	var damage := ConquestDamage.apply(state, province, conqueror, means)   # 15/11: edifici persi nella conquista
	province.owner = conqueror
	state.note_owner_change(province.id, previous, conqueror)
	if province.first_conqueror == "" and conqueror != GameState.REBEL:
		province.first_conqueror = conqueror
	state.mark_war_turn(conqueror, previous)
	province.building_queue.clear()
	province.unit_queue.clear()
	province.tax_level = state.rules.default_tax
	if siege != null:
		_end_siege(state, siege, "conquista")
	for a in state.armies:
		if a.region == province.id and not a.is_fleet:
			a.assault_ordered = false
			a.in_castle = false
	var text := Lang.t("%s conquista %s (era di %s).") % [SimUtil.faction_label(conqueror), region_label(state, province.id), SimUtil.faction_label(previous)]
	var lost := ConquestDamage.describe(state, damage)
	state.add_event(GameState.EV_PROVINCE_CAPTURED, {
		"fazione": conqueror,
		"regione": province.id,
		"precedente": previous,
		"modo": means,
		"distrutti": Array(damage["distrutti"]),
		"danneggiati": Array(damage["danneggiati"]),
		"testo": text if lost == "" else "%s %s" % [text, lost],
	})


## Fazioni senza province e senza eserciti: distrutte. I ribelli non si distruggono mai.
static func destroyed_factions(state: GameState) -> void:
	for f in state.factions:
		if not f.alive or f.id == GameState.REBEL:
			continue
		if state.provinces_of(f.id).is_empty() and state.armies_of(f.id).is_empty():
			f.alive = false
			state.add_event(GameState.EV_FACTION_DESTROYED, {
				"fazione": f.id,
				"regione": "",
				"testo": Lang.t("%s e' stata distrutta.") % SimUtil.faction_label(f.id),
			})


## Nome leggibile della regione (come nello startpos) per i testi degli eventi.
static func region_label(state: GameState, region_id: String) -> String:
	return RegionNames.shown(state.campaign, region_id)   # fase 8: nomi italiani di data/province.cfg (in inglese i dati)
