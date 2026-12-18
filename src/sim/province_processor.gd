class_name ProvinceProcessor
extends RefCounted
## Province e lealta' (spec. fase 4 §4b). `TurnProcessor.end_year` chiama `process_year` dopo gli scontri e le
## regole annuali della dinastia, prima dell'economia. Come `DynastyProcessor`, nei mondi senza personaggi (dati di
## prova senza `SetStartLeader`) non succede nulla e non si estrae nessun numero casuale.
##
## Ordine fisso di ogni anno (province e fazioni in ordine di dichiarazione, personaggi in ordine di id; tutti i
## sorteggi passano da `state.rng`, uno per ogni probabilita' maggiore di zero e solo se l'effetto e' possibile):
##   1. lealta': cambi di proprietario, avvicinamento all'obiettivo, EV_LOYALTY_LOW
##   2. rivolte (un sorteggio per provincia sotto la soglia)  3. propagazione alle province confinanti
##   4. lealta' dei generali (nessun sorteggio)  5. guerre civili (un sorteggio per fazione con l'innesco)
##   6. riemersione delle fazioni estinte (un sorteggio per fazione con una provincia adatta).
##   7. insurrezioni lealiste delle fazioni estinte (ADR-114: un sorteggio per fazione nella finestra di anni, se c'e' un luogo).
## Prima del passo 1 (ADR-070, nessun sorteggio): le province prese dai ribelli lealisti passano alla fazione a cui sono
## fedeli (o la fanno riemergere se era estinta).
##
## Lealta' obiettivo di una provincia (catalogo "Province e lealta'", confidenza Media, parametri in province.cfg):
##   base + termine della tassa + guarnigione (+16 ogni 100 uomini del proprietario) + edifici (colonna "felicita'"
##   del file edifici, valore del livello costruito) - ribellione regionale - religione diversa dalla fazione
##   - distanza dal capo + terrore del governatore - occupazione (ADR-070: provincia tolta al padrone originario).
## Le province dei ribelli non hanno tassa, religione, distanza ne' governatore.
## Rivolta: sotto la soglia, probabilita' annua proporzionale ai punti mancanti (fase 5b: doppia se gli eretici superano
## `soglia_rivolta_eretica`; in quel caso i ribelli sono «eretici» e si aggiunge EV_HERETIC_REVOLT). Nasce un esercito ribelle (fazione
## `GameState.REBEL`, in guerra con tutti) nella provincia: da quel momento valgono le regole di guerra esistenti
## (battaglie, assedi, conquista) e la provincia, contesa, non produce reddito (`Economy.is_contested`).
## Guerra civile: i generali sleali, i loro eserciti e le province che governano passano ai ribelli; i generali
## escono dal gioco (PROVVISORIA, spec. 4b: la divisione completa con scelta del lato arriva piu' avanti).

const REBEL_PEASANTS := "contadini"
const REBEL_LOYALISTS := "lealisti"
const REBEL_BANDITS := "banditi"
const REBEL_HERETICS := "eretici"
const REBEL_MUSLIMS := "musulmani"
const REBEL_CATHOLICS := "cattolici"
const REBEL_ORTHODOX := "ortodossi"

## ADR-070, in `ProvinceState.counters`: anno in cui il proprietario attuale ha preso la provincia (assente = la possiede
## dall'inizio o dal salvataggio: nessuna penalita' di occupazione) e ultima fazione che la possedeva prima di lui.
const OWNER_YEAR_KEY := "anno_proprietario"
const PRIOR_OWNER_KEY := "proprietario_precedente"

## Contatore di pressione sulla lealta' di un generale e sconfitte gia' contate (in `Character.counters`).
const PRESSURE_KEY := "pressione_lealta"
const DEFEATS_SEEN_KEY := "sconfitte_viste"


# --- passo annuale -------------------------------------------------------------------------------


static func process_year(state: GameState) -> void:
	if state.characters.is_empty():
		return
	var new_year := state.year + 1
	var distances := _distance_tables(state)
	_loyalist_handover(state, new_year)
	_update_loyalty(state, distances)
	var revolted := _rebellions(state)
	_propagation(state, revolted)
	_general_loyalty(state)
	_civil_wars(state, new_year)
	_reemergence(state, new_year)
	_loyalist_uprisings(state, new_year)
	_destroy_empty_factions(state, new_year)


## Una fazione che con la guerra civile o le rivolte resta senza province ne' eserciti e' distrutta come dopo una
## conquista (EV_FACTION_DESTROYED); i suoi personaggi escono di scena subito, come fa la dinastia a inizio anno.
static func _destroy_empty_factions(state: GameState, new_year: int) -> void:
	WarProcessor.destroyed_factions(state)
	for c in state.characters:
		if not c.alive:
			continue
		var f := state.faction(c.faction)
		if f == null or not f.alive:
			DynastyProcessor.kill(state, c, new_year, "fazione_distrutta", false)


## Imposta la lealta' di ogni provincia al suo obiettivo (partita nuova, salvataggi vecchi). Nessun sorteggio.
static func init_loyalty(state: GameState) -> void:
	var distances := _distance_tables(state)
	for p in state.provinces:
		var terms := loyalty_terms(state, p, distances)
		p.loyalty = int(terms["obiettivo"])
		p.loyalty_owner = p.owner
		terms["corrente"] = p.loyalty
		terms[CALC_OWNER_KEY] = p.owner
		p.last_loyalty = terms


# --- 1. lealta' -------------------------------------------------------------------------------------


## Dettaglio dell'obiettivo di lealta' di una provincia (senza modificare lo stato): "base", "tassa", "guarnigione",
## "edifici", "ribellione_regionale" (<= 0), "acume" (governatore, ADR-150), "religione" (<= 0, fase 5b: proporzionale alla quota della religione del
## proprietario), "distanza" (<= 0), "terrore", "spie" (fase 5a), "inquisitori" (<= 0, fase 5b), "scomunica" (<= 0, fase 5c), "somma" (senza limiti),
## "obiettivo" (somma limitata a 0..massimo), piu' "uomini" (guarnigione) e "passi" (distanza dal capo).
## `distances` e' la tabella annuale (fazione -> regione -> passi); vuota = si calcola qui.
static func loyalty_terms(state: GameState, p: ProvinceState, distances: Dictionary = {}) -> Dictionary:
	var pr := state.rules.province
	var is_rebel := p.owner == GameState.REBEL
	var quick := immediate_terms(state, p)
	var men := int(quick["uomini"])
	var garrison := int(quick["guarnigione"])
	var tax := int(quick["tassa"])
	var terror := int(quick["terrore"])
	var acumen := int(quick["acume"])
	var religion := 0
	var distance := 0
	var steps := 0
	if not is_rebel:
		religion = ReligionProcessor.loyalty_term(state, p)
		steps = _distance_steps(state, p, distances)
		distance = -steps * pr.distance_step
	var buildings := _buildings_term(state, p)
	var regional := -pr.regional_penalty(p.id)
	var spies := spies_term(state, p)
	var inquisitors := ReligionProcessor.inquisitor_term(state, p)
	var excommunication := PapacyProcessor.loyalty_term(state, p)
	var occupation := -occupation_term(state, p)
	var traits := 0 if is_rebel else state.rules.traits.loyalty_bonus(p.owner)   # ADR-089: tratti della fazione
	var sites := 0 if is_rebel else LegendarySites.region_int(state, p.id, "lealta") + LegendarySiteProcessor.temp_loyalty(state, p.id)   # luoghi leggendari
	var vnv := 0 if is_rebel else VnvYearly.province_value(state, p, "felicita")   # ADR-189: vizi e virtu' di governatore e capo
	var events := 0 if is_rebel else EventModifiers.region_int(state, p.id, "lealta")   # effetti durevoli degli eventi storici
	var total := pr.base + tax + garrison + buildings + regional + religion + distance + terror + acumen + spies + inquisitors + excommunication + occupation + traits + sites + vnv + events
	return {
		"base": pr.base,
		"tassa": tax,
		"guarnigione": garrison,
		"edifici": buildings,
		"ribellione_regionale": regional,
		"religione": religion,
		"distanza": distance,
		"terrore": terror,
		"acume": acumen,
		"spie": spies,
		"inquisitori": inquisitors,
		"scomunica": excommunication,
		"occupazione": occupation,
		"fazione": traits,
		"luogo": sites,
		"vizi_virtu": vnv,
		"eventi": events,
		"somma": total,
		"obiettivo": clampi(total, 0, pr.max_loyalty),
		"uomini": men,
		"passi": steps,
	}


## Proprietario della provincia all'inizio della campagna (dallo startpos; "" se non si conosce).
static func origin_owner(state: GameState, p: ProvinceState) -> String:
	if state.campaign == null:
		return ""
	var region := state.campaign.region(p.id)
	if region == null:
		return ""
	return region.owner.strip_edges().to_upper()


## Penalita' di occupazione (ADR-070, PROVVISORIA, [occupazione] di province.cfg), in punti da togliere (>= 0): solo se il
## proprietario ha preso la provincia durante la partita e non e' quello originario (le province ribelli all'inizio non
## contano). `penalita` - `calo_annuo` x anni di possesso (minimo 0), piu' `padrone_vivo` se la fazione originaria esiste.
static func occupation_term(state: GameState, p: ProvinceState) -> int:
	if p.owner == GameState.REBEL or not p.counters.has(OWNER_YEAR_KEY):
		return 0
	var origin := origin_owner(state, p)
	if origin == "" or origin == GameState.REBEL or origin == p.owner:
		return 0
	var pr := state.rules.province
	var years := maxi(0, state.year - int(p.counters[OWNER_YEAR_KEY]))
	var points := maxi(0, roundi(float(pr.occupation_base) - pr.occupation_decay * float(years)))
	var f := state.faction(origin)
	if f != null and f.alive:
		points += pr.occupation_legit
	return points


## Fazione a cui sarebbero fedeli i ribelli della provincia (ADR-070): il proprietario precedente, altrimenti quello
## originario, purche' diverso dal proprietario attuale e vivo, oppure estinto ma in grado di riemergere (non il
## giocatore, con una dinastia). "" = ribelli comuni (anche con `lealisti` spento).
static func loyalist_faction(state: GameState, p: ProvinceState) -> String:
	if not state.rules.province.loyalists or p.owner == GameState.REBEL:
		return ""
	for candidate in [str(p.counters.get(PRIOR_OWNER_KEY, "")), origin_owner(state, p)]:
		if candidate == "" or candidate == GameState.REBEL or candidate == p.owner:
			continue
		var f := state.faction(candidate)
		if f == null:
			continue
		if f.id == GameState.PAPAL and not f.alive:
			continue   # il Papato distrutto ricompare con la sua regola (ADR-072), non con le rivolte comuni
		if f.alive or (not f.is_player and state.has_dynasty(f.id)):
			return candidate
	return ""


## Termine delle spie (fase 5a, PROVVISORIA, parametri in agenti.cfg): +`bonus_lealta_spia` se il proprietario ha una spia
## nella provincia (una sola conta), -`malus_lealta_spia` se c'e' una spia di una fazione non alleata del proprietario
## (anche qui basta una). Le province dei ribelli non hanno il termine.
static func spies_term(state: GameState, p: ProvinceState) -> int:
	if p.owner == GameState.REBEL or state.agents.is_empty():
		return 0
	var ar := state.rules.agents
	var own := false
	var foreign := false
	for a in state.agents:
		if a.type_name != AgentState.SPY or a.region != p.id:
			continue
		if a.faction == p.owner:
			own = true
		elif not state.is_allied(a.faction, p.owner):
			foreign = true
	var term := 0
	if own:
		term += ar.spy_loyalty_bonus
	if foreign:
		term -= ar.spy_loyalty_malus
	# malcontento fomentato da una spia (missione del 18/11/2026), finche' dura
	if int(p.counters.get("malcontento_fino", 0)) >= state.year:
		term -= int(p.counters.get("malcontento", 0))
	return term


## Uomini degli eserciti di terra del proprietario nella provincia (anche nel castello).
static func garrison_men(state: GameState, p: ProvinceState) -> int:
	var total := 0
	for a in state.armies:
		if a.region == p.id and a.faction == p.owner and not a.is_fleet:
			total += a.men_total()
	return total


## Vero se la cultura della regione ha una religione diversa da quella della fazione proprietaria.
static func religion_differs(state: GameState, p: ProvinceState) -> bool:
	var region := state.campaign.region(p.id)
	var faction := state.campaign.faction(p.owner)
	if region == null or faction == null:
		return false
	var region_religion := state.rules.province.religion_of_culture(region.culture)
	var faction_religion := faction.religion.strip_edges().to_upper()
	if region_religion == "" or faction_religion == "":
		return false
	# il Culto Imperiale degli Auror nasce dal cattolicesimo: le terre di cultura cattolica non gli sono estranee
	return GameCommands.religion_base(GameCommands.religion_key(region_religion)) != GameCommands.religion_base(GameCommands.religion_key(faction_religion))


## Somma dei punti di felicita' (colonna 23 del file edifici) del livello costruito di ogni famiglia della provincia.
static func _buildings_term(state: GameState, p: ProvinceState) -> int:
	var total := 0
	for family_id in p.buildings:
		var family: BuildingType = state.buildings.get_family(str(family_id))
		if family == null:
			continue
		var level: BuildingType.Level = family.get_level(int(p.buildings[family_id]))
		if level != null:
			total += level.happiness
	return total


static func _distance_steps(state: GameState, p: ProvinceState, distances: Dictionary) -> int:
	var pr := state.rules.province
	var leader := state.leader_of(p.owner)
	if leader == null:
		return 0
	var table: Dictionary
	if distances.has(p.owner):
		table = distances[p.owner]
	else:
		table = _bfs(state.campaign, state.character_region(leader))
	return mini(int(table.get(p.id, pr.distance_max)), pr.distance_max)


## Passi sulla mappa di terra dalla regione del capo di ogni fazione viva (fazione -> regione -> passi).
static func _distance_tables(state: GameState) -> Dictionary:
	var out := {}
	for f in state.factions:
		if not f.alive or f.id == GameState.REBEL:
			continue
		var leader := state.leader_of(f.id)
		if leader == null:
			continue
		var region_id := state.character_region(leader)
		if region_id != "":
			out[f.id] = _bfs(state.campaign, region_id)
	return out


## Ricerca in ampiezza sulle regioni di terra a partire da `start` (che puo' essere di mare: passo 0).
static func _bfs(campaign: CampaignData, start: String) -> Dictionary:
	var dist := {start: 0}
	var queue: Array[String] = [start]
	var head := 0
	while head < queue.size():
		var current := queue[head]
		head += 1
		var region := campaign.region(current)
		if region == null:
			continue
		for n in region.neighbours:
			var key := SimUtil.norm(n)
			if dist.has(key):
				continue
			var other := campaign.region(key)
			if other == null or other.is_sea:
				continue
			dist[key] = int(dist[current]) + 1
			queue.append(key)
	return dist


## Termini della lealta' che il giocatore muove con i suoi ordini e che agiscono subito sulla lealta' corrente (ADR-150,
## richiesta di Federico del 27/11/2026: alzando le tasse o nominando un governatore capace l'effetto si vede subito,
## come nell'originale). Tutto il resto (religione, distanza, edifici, occupazione...) continua ad avvicinarsi piano.
const IMMEDIATE_TERMS := ["tassa", "guarnigione", "terrore", "acume"]
## Proprietario per cui e' stato fatto l'ultimo calcolo (in `last_loyalty`): dopo un cambio di mano la differenza non vale.
const CALC_OWNER_KEY := "proprietario"


## Termini immediati di una provincia (ADR-150), piu' "uomini" della guarnigione: calcolo leggero, senza distanze.
static func immediate_terms(state: GameState, p: ProvinceState) -> Dictionary:
	var pr := state.rules.province
	var men := garrison_men(state, p)
	var out := {"tassa": 0, "guarnigione": mini(floori(float(men) * float(pr.garrison_per_100) / 100.0), pr.garrison_max),
		"terrore": 0, "acume": 0, "uomini": men}
	if p.owner == GameState.REBEL:
		return out
	out["tassa"] = pr.tax_term(p.tax_level)
	var governor := state.governor_of(p.id)
	if governor != null and governor.faction == p.owner:
		out["terrore"] = governor.effective(Character.ATTR_DREAD, state.rules, state.campaign) * pr.dread_per_point
		out["acume"] = governor.effective(Character.ATTR_ACUMEN, state.rules, state.campaign) * pr.acumen_per_point
	return out


## Somma dei termini immediati di un dettaglio della lealta'.
static func immediate_sum(terms: Dictionary) -> int:
	var total := 0
	for key in IMMEDIATE_TERMS:
		total += int(terms.get(key, 0))
	return total


## Lealta' di adesso (senza modificare lo stato): il dettaglio di `loyalty_terms` con "corrente" = lealta' salvata piu' la
## variazione dei termini immediati rispetto all'ultimo calcolo ("variazione_immediata"), entro 0..massimo. Senza un calcolo
## precedente, se intanto la provincia ha cambiato padrone o se e' dei ribelli (non danno ordini: la loro lealta' resta
## lenta) la variazione e' zero. Nessun sorteggio.
static func live_loyalty(state: GameState, p: ProvinceState, distances: Dictionary = {}) -> Dictionary:
	var terms := loyalty_terms(state, p, distances)
	var delta := 0
	var last: Dictionary = p.last_loyalty if typeof(p.last_loyalty) == TYPE_DICTIONARY else {}
	if not last.is_empty() and p.owner != GameState.REBEL and p.owner == p.loyalty_owner and str(last.get(CALC_OWNER_KEY, p.owner)) == p.owner:
		delta = immediate_sum(terms) - immediate_sum(last)
	terms["variazione_immediata"] = delta
	terms["corrente"] = clampi(p.loyalty + delta, 0, state.rules.province.max_loyalty)
	return terms


## Applica subito alla lealta' corrente la variazione dei termini immediati (tassa, guarnigione, governatore) e aggiorna il
## dettaglio (termini, somma, obiettivo): si chiama dopo gli ordini che li cambiano (ADR-150), anche quelli dell'IA, quindi
## ricalcola solo i termini immediati. Le province appena passate di mano aspettano il fine anno; senza un dettaglio
## precedente lo si calcola per intero, senza variazione.
static func sync_loyalty(state: GameState, p: ProvinceState) -> void:
	if p == null or p.owner != p.loyalty_owner or p.owner == GameState.REBEL:
		return
	var pr := state.rules.province
	var last: Dictionary = p.last_loyalty if typeof(p.last_loyalty) == TYPE_DICTIONARY else {}
	if last.is_empty() or not last.has("somma") or str(last.get(CALC_OWNER_KEY, p.owner)) != p.owner:
		var full := loyalty_terms(state, p)
		full["corrente"] = p.loyalty
		full[CALC_OWNER_KEY] = p.owner
		p.last_loyalty = full
		return
	var now := immediate_terms(state, p)
	var delta := immediate_sum(now) - immediate_sum(last)
	var terms := last.duplicate()
	for key in now:
		terms[key] = now[key]
	p.loyalty = clampi(p.loyalty + delta, 0, pr.max_loyalty)
	terms["somma"] = int(last["somma"]) + delta
	terms["obiettivo"] = clampi(int(terms["somma"]), 0, pr.max_loyalty)
	terms["corrente"] = p.loyalty
	terms[CALC_OWNER_KEY] = p.owner
	p.last_loyalty = terms



## Un anno di avvicinamento all'obiettivo: si colma la frazione `deriva` del divario, almeno un punto, senza superarlo.
static func approach(current: int, target: int, drift: float) -> int:
	var gap := target - current
	if gap == 0:
		return current
	var step := mini(maxi(1, roundi(absf(float(gap)) * drift)), absi(gap))
	if gap > 0:
		return current + step
	return current - step


static func _update_loyalty(state: GameState, distances: Dictionary) -> void:
	var pr := state.rules.province
	for p in state.provinces:
		_handle_owner_change(state, p)
		var terms := live_loyalty(state, p, distances)   # ADR-150: prima le leve immediate, poi la deriva del resto
		var target := int(terms["obiettivo"])
		p.loyalty = clampi(approach(int(terms["corrente"]), target, pr.drift), 0, pr.max_loyalty)
		terms["corrente"] = p.loyalty
		terms.erase("variazione_immediata")
		terms[CALC_OWNER_KEY] = p.owner
		p.last_loyalty = terms
		if p.owner == GameState.REBEL:
			p.counters["anni_sotto_soglia"] = 0
			continue
		if p.loyalty >= pr.revolt_threshold:
			p.counters["anni_sotto_soglia"] = 0
			continue
		var years := int(p.counters.get("anni_sotto_soglia", 0)) + 1
		p.counters["anni_sotto_soglia"] = years
		if years == 1:
			state.add_event(GameState.EV_LOYALTY_LOW, {
				"fazione": p.owner,
				"regione": p.id,
				"provincia": p.id,
				"lealta": p.loyalty,
				"obiettivo": target,
				"soglia": pr.revolt_threshold,
				"testo": Lang.t("La lealta' di %s (%s) scende al %d%%, sotto la soglia di rivolta (%d%%).") % [
					WarProcessor.region_label(state, p.id), SimUtil.faction_label(p.owner), p.loyalty, pr.revolt_threshold],
			})


## Un cambio di proprietario avvenuto durante l'anno (conquista, estinzione, rivolta): ai ribelli si ricorda l'ultimo
## proprietario vero; a una fazione la lealta' parte al massimo da `lealta_conquista`.
static func _handle_owner_change(state: GameState, p: ProvinceState) -> void:
	if p.owner == p.loyalty_owner:
		return
	var previous := p.loyalty_owner
	p.loyalty_owner = p.owner
	p.counters["anni_sotto_soglia"] = 0
	if previous != "" and previous != GameState.REBEL and previous != p.owner:
		p.counters[PRIOR_OWNER_KEY] = previous
	if str(p.counters.get(PRIOR_OWNER_KEY, "")) == p.owner:
		p.counters.erase(PRIOR_OWNER_KEY)
	if p.owner == GameState.REBEL:
		p.counters.erase(OWNER_YEAR_KEY)
		if previous != "" and previous != GameState.REBEL:
			p.former_owner = previous
		return
	p.former_owner = ""
	p.counters[OWNER_YEAR_KEY] = state.year
	p.loyalty = mini(p.loyalty, state.rules.province.conquest_loyalty)


# --- 2-3. rivolte e propagazione ------------------------------------------------------------------


## Truppa dei ribelli: la fanteria piu' economica tra quelle disponibili alla fazione dei ribelli (e alla cultura della
## regione); in mancanza, la fanteria piu' economica della tabella. A parita' di costo vince la prima del file. Null se
## la tabella non ha fanteria.
static func rebel_unit(state: GameState, region: CampaignData.Region) -> UnitType:
	if state.units == null or region == null:
		return null
	var culture_key := region.culture.strip_edges().to_upper().trim_suffix("_CULTURE")
	var best: UnitType = null
	var fallback: UnitType = null
	for u in state.units.units:
		if u.type_name != UnitType.INFANTRY or u.men <= 0:
			continue
		if not u.all_factions and u.factions.is_empty():
			continue    # non reclutabile da nessuno (nelle tabelle di prova e' un segnaposto)
		if fallback == null or u.cost < fallback.cost:
			fallback = u
		if not u.factions.has(GameState.REBEL):
			continue
		if not u.cultures.is_empty() and not u.cultures.has(culture_key):
			continue
		if best == null or u.cost < best.cost:
			best = u
	if best != null:
		return best
	return fallback


## Truppe dei ribelli lealisti (ADR-070, PROVVISORIA; manuale p23: «abbastanza versati nel combattimento, una buona
## combinazione di truppe»): per fanteria, tiratori (unita' con proiettili) e cavalleria la piu' economica tra quelle che
## la fazione `faction_id` puo' avere nel periodo, nella sua cultura e nella regione; per la fanteria la seconda piu'
## economica, se c'e' (la prima sono di solito i contadini). Niente ordini militari, crociati, artiglieria o navi. In
## ordine: fanteria, tiratori, cavalleria; vuoto se nessuna e' adatta (allora si usa la truppa dei ribelli).
static func loyalist_units(state: GameState, faction_id: String, region: CampaignData.Region) -> Array[UnitType]:
	var out: Array[UnitType] = []
	if state.units == null or region == null:
		return out
	var culture := region.culture
	var cf := state.campaign.faction(faction_id)
	if cf != null and cf.culture != "":
		culture = cf.culture
	var culture_key := GameCommands.culture_key(culture)
	var order_building := state.rules.papacy.order_building
	var groups := {"fanteria": [], "tiratori": [], "cavalleria": []}
	for u in state.units.military():
		if u.men <= 0 or not (u.is_infantry() or u.is_cavalry()):
			continue
		if not u.allows_faction(faction_id) or not u.allows_culture(culture_key) or not u.available_in_period(state.era):
			continue
		if not u.allows_region(region.id) or u.required_tokens().has(order_building):
			continue
		if not HistoricalLimits.unit_allowed(state, faction_id, u, region.id):
			continue   # ADR-114: niente armi da fuoco prima della polvere da sparo, niente cavalli nelle Americhe prima degli europei
		var key := "fanteria"
		if u.is_cavalry():
			key = "cavalleria"
		elif u.projectile != "" and u.projectile.to_upper() != "NONE":
			key = "tiratori"
		(groups[key] as Array).append(u)
	for key in ["fanteria", "tiratori", "cavalleria"]:
		var list: Array = groups[key]
		if list.is_empty():
			continue
		list.sort_custom(func(a: UnitType, b: UnitType) -> bool: return a.cost < b.cost or (a.cost == b.cost and a.index < b.index))
		out.append(list[1] if key == "fanteria" and list.size() > 1 else list[0])
	return out


## Vero se nella provincia puo' scoppiare una rivolta: di una fazione viva, non gia' contesa o in rivolta, con una
## truppa ribelle disponibile.
## Probabilita' annua che la provincia si ribelli con la lealta' `loyalty` (-1 = quella di adesso): quella delle regole sotto
## la soglia, doppia con gli eretici oltre la soglia (fase 5b), zero se la provincia non puo' ribellarsi (`can_rebel`). E' il
## valore che usa il sorteggio di fine anno; l'interfaccia lo mostra con la lealta' prevista a fine anno.
static func revolt_risk(state: GameState, p: ProvinceState, loyalty: int = -1) -> float:
	var chance := state.rules.province.revolt_chance(p.loyalty if loyalty < 0 else loyalty)
	if chance > 0.0 and ReligionProcessor.heretic_revolt(state, p):
		chance = minf(1.0, chance * state.rules.religion.heretic_revolt_factor)    # fase 5b: rivolta eretica
	if chance <= 0.0 or not can_rebel(state, p):
		return 0.0
	return chance


static func can_rebel(state: GameState, p: ProvinceState) -> bool:
	if p.owner == GameState.REBEL:
		return false
	var f := state.faction(p.owner)
	if f == null or not f.alive:
		return false
	if Economy.is_contested(state, p):
		return false
	return rebel_unit(state, state.campaign.region(p.id)) != null


## Etichetta del tipo di ribelli (manuale p24): religione della regione se diversa da quella del proprietario
## (musulmani, cattolici, ortodossi; eretici per gli altri culti), banditi se la lealta' e' molto bassa, altrimenti contadini.
## Fase 5b: con piu' eretici della soglia (`ReligionProcessor.heretic_revolt`) i ribelli sono sempre «eretici».
static func rebel_type(state: GameState, p: ProvinceState) -> String:
	var pr := state.rules.province
	if ReligionProcessor.heretic_revolt(state, p):
		return REBEL_HERETICS
	if loyalist_faction(state, p) != "":
		return REBEL_LOYALISTS
	if religion_differs(state, p):
		var region := state.campaign.region(p.id)
		var region_religion := pr.religion_of_culture(region.culture)
		if region_religion == "REL_ISLAMIC":
			return REBEL_MUSLIMS
		if region_religion == "REL_CATHOLIC":
			return REBEL_CATHOLICS
		if region_religion == "REL_ORTHODOX":
			return REBEL_ORTHODOX
		return REBEL_HERETICS
	if p.loyalty < pr.bandit_threshold:
		return REBEL_BANDITS
	return REBEL_PEASANTS


static func _rebellions(state: GameState) -> Array[String]:
	var revolted: Array[String] = []
	var pr := state.rules.province
	for p in state.provinces:
		if p.owner == GameState.REBEL:
			continue
		var chance := revolt_risk(state, p)
		if chance <= 0.0:
			continue
		if state.rng.randf() >= chance:
			continue
		if spawn_revolt(state, p, ""):
			revolted.append(p.id)
	return revolted


static func _propagation(state: GameState, revolted: Array[String]) -> void:
	var pr := state.rules.province
	if pr.spread_chance <= 0.0:
		return
	for origin in revolted:
		var region := state.campaign.region(origin)
		if region == null:
			continue
		for n in region.neighbours:
			var q := state.province(n)
			if q == null or q.owner == GameState.REBEL or q.loyalty >= pr.spread_threshold:
				continue
			if not can_rebel(state, q):
				continue
			if state.rng.randf() >= pr.spread_chance:
				continue
			spawn_revolt(state, q, origin)


## Fa nascere l'esercito ribelle nella provincia (uomini proporzionati alla rendita della regione, in pile della
## truppa ribelle) e registra EV_REBELLION, o EV_REBELLION_SPREAD se `origin` e' la provincia da cui la rivolta si e'
## estesa. Nessun sorteggio. Falso se non c'e' una truppa ribelle.
static func spawn_revolt(state: GameState, p: ProvinceState, origin: String) -> bool:
	var pr := state.rules.province
	var region := state.campaign.region(p.id)
	var unit := rebel_unit(state, region)
	if unit == null:
		return false
	var kind := rebel_type(state, p)
	var loyal_to := loyalist_faction(state, p) if kind == REBEL_LOYALISTS else ""
	var mix: Array[UnitType] = [unit]
	if loyal_to != "":
		var picked := loyalist_units(state, loyal_to, region)
		if not picked.is_empty():
			mix = picked
	var avg_men := 0.0
	for u in mix:
		avg_men += float(u.men)
	avg_men /= float(mix.size())
	var wanted := clampf(float(region.income) * pr.rebels_per_income, float(pr.rebels_min), float(pr.rebels_max))
	var count := clampi(roundi(wanted / avg_men), 1, maxi(1, state.rules.max_stacks))
	var army := state.create_army(GameState.REBEL, p.id, false)
	army.loyal_to = loyal_to
	for i in count:
		var u: UnitType = mix[i % mix.size()]
		army.stacks.append(state.new_stack(GameState.REBEL, u.id, u.men))
	var men := army.men_total()
	p.counters["rivolte"] = int(p.counters.get("rivolte", 0)) + 1
	var kind_text := Lang.t(kind)
	if loyal_to != "":
		kind_text = Lang.t("lealisti di %s") % SimUtil.faction_label(loyal_to)
	var place := WarProcessor.region_label(state, p.id)
	var data := {
		"fazione": p.owner,
		"regione": p.id,
		"provincia": p.id,
		"lealta": p.loyalty,
		"tipo_ribelli": kind,
		"esercito": army.id,
		"uomini": men,
	}
	if army.loyal_to != "":
		data["lealisti_di"] = army.loyal_to
	if origin == "":
		data["testo"] = Lang.t("Rivolta a %s (%s, lealta' %d%%): %d ribelli (%s).") % [place, SimUtil.faction_label(p.owner), p.loyalty, men, kind_text]
		state.add_event(GameState.EV_REBELLION, data)
	else:
		data["origine"] = origin
		data["testo"] = Lang.t("La rivolta di %s si estende a %s (%s, lealta' %d%%): %d ribelli (%s).") % [
			WarProcessor.region_label(state, origin), place, SimUtil.faction_label(p.owner), p.loyalty, men, kind_text]
		state.add_event(GameState.EV_REBELLION_SPREAD, data)
	if ReligionProcessor.heretic_revolt(state, p):
		state.add_event(GameState.EV_HERETIC_REVOLT, {
			"fazione": p.owner,
			"regione": p.id,
			"provincia": p.id,
			"eretici": p.religion_pct(ProvinceState.HERETIC),
			"esercito": army.id,
			"uomini": men,
			"testo": Lang.t("Gli eretici di %s (%s, %s%% della popolazione) si ribellano: %d ribelli.") % [
				place, SimUtil.faction_label(p.owner), str(p.religion_pct(ProvinceState.HERETIC)), men],
		})
	return true


# --- 4. lealta' dei generali -----------------------------------------------------------------------


## Pressione annua sulla lealta' di generali e principi (PROVVISORIA): + se governano una provincia, - se il reame ha
## piu' della meta' delle province a tassa alta, - per ogni sconfitta dell'anno, + o - per l'influenza del capo alta o
## bassa. Ogni `pressione_per_punto` punti la lealta' (0-10) cambia di uno. I valori fissi (Auror) non cambiano.
static func _general_loyalty(state: GameState) -> void:
	var pr := state.rules.province
	var d := state.rules.dynasty
	var high_tax := _high_tax_factions(state)
	for c in state.characters:
		if not c.alive or (c.role != Character.ROLE_GENERAL and c.role != Character.ROLE_PRINCE):
			continue
		var f := state.faction(c.faction)
		if f == null or not f.alive or f.id == GameState.REBEL:
			continue
		if d.fixed_value(c.faction, Character.ATTR_LOYALTY) >= 0:
			continue
		var pressure := int(c.counters.get(PRESSURE_KEY, 0))
		if c.title != "":
			pressure += pr.general_title
		if bool(high_tax.get(c.faction, false)):
			pressure -= pr.general_tax
		var defeats := int(c.counters.get("sconfitte", 0))
		var seen := int(c.counters.get(DEFEATS_SEEN_KEY, 0))
		if defeats > seen:
			pressure -= pr.general_defeat * (defeats - seen)
		c.counters[DEFEATS_SEEN_KEY] = defeats
		var leader := state.leader_of(c.faction)
		if leader != null:
			var influence := leader.effective(Character.ATTR_INFLUENCE, state.rules, state.campaign)
			if influence >= pr.influence_high:
				pressure += pr.general_influence
			elif influence <= pr.influence_low:
				pressure -= pr.general_influence
			# 10/12/2026 (Federico: l'influenza del re pesa «forte»): agli estremi conta doppio
			if influence >= pr.influence_very_high:
				pressure += pr.general_influence
			elif influence <= pr.influence_very_low:
				pressure -= pr.general_influence
		while pressure >= pr.general_step:
			pressure -= pr.general_step
			if c.loyalty < d.max_attribute:
				c.loyalty += 1
			else:
				pressure = 0
		while pressure <= -pr.general_step:
			pressure += pr.general_step
			if c.loyalty > 0:
				c.loyalty -= 1
			else:
				pressure = 0
		c.counters[PRESSURE_KEY] = pressure


## Fazioni vive con piu' di `quota_province_tassa_alta` delle province a tassa alta (come la catena Dread).
static func _high_tax_factions(state: GameState) -> Dictionary:
	var d := state.rules.dynasty
	var out := {}
	for f in state.factions:
		if not f.alive or f.id == GameState.REBEL:
			continue
		var owned := state.provinces_of(f.id)
		if owned.is_empty():
			continue
		var high := 0
		for p in owned:
			if p.tax_level >= d.high_tax_level:
				high += 1
		out[f.id] = float(high) / float(owned.size()) > d.high_tax_share
	return out


# --- 5. guerra civile -------------------------------------------------------------------------------


## Innesco della guerra civile per una fazione: Dictionary con "motivo" ("" = nessun innesco, "promotore" o
## "quota_sleali"), "sleali" (Array di Character vivi con lealta' efficace <= `lealta_sleale`, generali e principi
## maggiorenni, in ordine di id) e "promotore" (Character o null). Il promotore e' il primo sleale con comando
## >= `comando_promotore` che si trova in una regione diversa da quella del capo; la quota e' di almeno `sleali_min`
## generali e `quota_sleali` di tutti. Nessun sorteggio.
static func civil_war_trigger(state: GameState, faction_id: String, at_year: int) -> Dictionary:
	var out := {"motivo": "", "sleali": [], "promotore": null}
	var pr := state.rules.province
	var leader := state.leader_of(faction_id)
	if leader == null:
		return out
	var eligible := 0
	var disloyal: Array = []
	for c in state.characters:
		if not c.alive or c.faction != faction_id:
			continue
		if c.role != Character.ROLE_GENERAL and c.role != Character.ROLE_PRINCE:
			continue
		if not c.can_command(state.rules.dynasty, at_year):
			continue
		eligible += 1
		if c.effective(Character.ATTR_LOYALTY, state.rules, state.campaign) <= pr.disloyal_loyalty:
			disloyal.append(c)
	if disloyal.is_empty():
		return out
	out["sleali"] = disloyal
	# quota degli uomini degli eserciti della fazione comandata dai generali sleali (10/12/2026)
	var total_men := 0
	for a in state.armies_of(faction_id):
		total_men += a.men_total()
	var disloyal_men := 0
	var counted := {}   # 14/12/2026: piu' sleali nella stessa armata la contavano piu' volte (forza oltre il 100%)
	for item in disloyal:
		var dg: Character = item
		var da := state.army(dg.army) if dg.army > 0 else null
		if da != null and da.faction == faction_id and not counted.has(da.id):
			counted[da.id] = true
			disloyal_men += da.men_total()
	out["forza"] = float(disloyal_men) / float(total_men) if total_men > 0 else 0.0
	var leader_region := state.character_region(leader)
	for item in disloyal:
		var g: Character = item
		if g.stars(state.rules, state.campaign) >= pr.promoter_command and state.character_region(g) != leader_region:
			out["promotore"] = g
			out["motivo"] = "promotore"
			return out
	if disloyal.size() >= pr.civil_min and float(disloyal.size()) >= pr.civil_share * float(eligible):
		out["motivo"] = "quota_sleali"
	elif disloyal_men > 0 and float(out["forza"]) >= pr.civil_force_share:
		out["motivo"] = "forza_sleali"   # pochi generali sleali ma con molte truppe (come nell'originale)
	return out


## Lato ribelle di una guerra civile (10/12/2026, come nell'originale: le armate seguono il loro comandante): gli eserciti
## dei generali sleali, interi; le province che governano e quelle dove stanno quei loro eserciti di terra senza altre truppe
## della fazione; mai la provincia del capo. {"eserciti": [id], "province": [id]}, in ordine.
static func rebel_side(state: GameState, faction_id: String, rebels: Array) -> Dictionary:
	var army_ids: Array = []
	var province_ids: Array = []
	var leader := state.leader_of(faction_id)
	var leader_region := state.character_region(leader) if leader != null else ""
	for item in rebels:
		var g: Character = item
		var a := state.army(g.army) if g.army > 0 else null
		if a != null and a.faction == faction_id and not army_ids.has(a.id):
			army_ids.append(a.id)
	for item in rebels:
		var g: Character = item
		if g.title == "":
			continue
		var p := state.province(g.title)
		if p != null and p.owner == faction_id and p.id != leader_region and not province_ids.has(p.id):
			province_ids.append(p.id)
	for id in army_ids:
		var a := state.army(int(id))
		if a.is_fleet:
			continue
		var p := state.province(a.region)
		if p == null or p.owner != faction_id or p.id == leader_region or province_ids.has(p.id):
			continue
		var loyal_here := false
		for o in state.armies_of(faction_id):
			if not o.is_fleet and o.region == p.id and not army_ids.has(o.id):
				loyal_here = true
				break
		if not loyal_here:
			province_ids.append(p.id)
	return {"eserciti": army_ids, "province": province_ids}


static func _civil_wars(state: GameState, new_year: int) -> void:
	var pr := state.rules.province
	_settle_civil_choices(state, new_year)
	if pr.civil_chance <= 0.0:
		return
	for f in state.factions:
		if not f.alive or f.id == GameState.REBEL:
			continue
		if not civil_choice_of(state, f.id).is_empty():
			continue
		var info := civil_war_trigger(state, f.id, new_year)
		var rebels: Array = info["sleali"]
		var ripe := str(info["motivo"]) != "" and _has_assets(state, f.id, rebels) \
			and float(info.get("forza", 0.0)) >= pr.civil_min_force   # 10/12/2026: niente guerre civili minori
		if f.last_civil_war >= 0 and new_year - f.last_civil_war < pr.civil_cooldown:
			ripe = false
		if not ripe:
			if f.civil_unrest >= 0:
				_unrest_ends(state, f, new_year)
			continue
		# 11/12/2026: prima il malcontento, la guerra civile solo dopo `anni_preavviso` anni
		if pr.civil_warning_years > 0:
			if f.civil_unrest < 0:
				f.civil_unrest = new_year
			var left := f.civil_unrest + pr.civil_warning_years - new_year
			_unrest_event(state, f, info, maxi(left, 0), new_year == f.civil_unrest)
			if left > 0:
				continue
		# 10/12/2026: l'influenza del capo pesa molto (re senza carisma molto piu' a rischio)
		var leader := state.leader_of(f.id)
		var factor := pr.civil_influence_factor(leader.effective(Character.ATTR_INFLUENCE, state.rules, state.campaign)) if leader != null else 1.0
		if state.rng.randf() >= minf(1.0, pr.civil_chance * factor):
			continue
		f.civil_unrest = -1
		if f.is_player:
			_ask_civil_side(state, f, info, new_year)   # come nell'originale: il giocatore sceglie il lato
			continue
		_split_faction(state, f, info, new_year)


## Malcontento dei generali (11/12/2026): avviso del preavviso della guerra civile, ogni anno finche' dura.
static func _unrest_event(state: GameState, f: FactionState, info: Dictionary, years_left: int, first: bool) -> void:
	var ids: Array = []
	for item in info["sleali"]:
		ids.append((item as Character).id)
	var promoter: Character = info["promotore"]
	var region := state.character_region(promoter) if promoter != null else ""
	if region == "" and not (info["sleali"] as Array).is_empty():
		region = state.character_region(info["sleali"][0])
	var share := roundi(float(info.get("forza", 0.0)) * 100.0)
	var text := Lang.t("Malcontento in %s: %d generali sono poco fedeli e comandano il %d%% delle truppe. Se nulla cambia, tra %d anni potrebbe scoppiare la guerra civile.") \
		% [SimUtil.faction_label(f.id), ids.size(), share, years_left]
	if years_left <= 0:
		text = Lang.t("Malcontento in %s: %d generali sono poco fedeli e comandano il %d%% delle truppe. La guerra civile puo' scoppiare in qualsiasi momento.") \
			% [SimUtil.faction_label(f.id), ids.size(), share]
	state.add_event(GameState.EV_CIVIL_WAR_OMEN, {
		"fazione": f.id, "regione": region, "generali": ids, "promotore": promoter.id if promoter != null else 0,
		"motivo": str(info["motivo"]), "anni": years_left, "primo": first, "forza": float(info.get("forza", 0.0)), "testo": text,
	})


static func _unrest_ends(state: GameState, f: FactionState, new_year: int) -> void:
	f.civil_unrest = -1
	state.add_event(GameState.EV_CIVIL_WAR_OMEN_END, {"fazione": f.id, "regione": "",
		"testo": Lang.t("In %s il malcontento dei generali si placa: per ora la guerra civile e' scongiurata.") % SimUtil.faction_label(f.id)})


## Scelta del lato in attesa per la fazione ({} se nessuna).
static func civil_choice_of(state: GameState, faction_id: String) -> Dictionary:
	for c in state.civil_war_choices:
		if str(c.get("fazione", "")) == faction_id:
			return c
	return {}


static func civil_choice(state: GameState, choice_id: int) -> Dictionary:
	for c in state.civil_war_choices:
		if int(c.get("id", 0)) == choice_id:
			return c
	return {}


## Guerra civile del giocatore: niente divisione subito, una scelta in attesa (EV_CIVIL_WAR_THREAT). Se resta senza risposta,
## l'anno dopo vale «con il re».
static func _ask_civil_side(state: GameState, f: FactionState, info: Dictionary, new_year: int) -> void:
	var rebels: Array = info["sleali"]
	var ids: Array = []
	for item in rebels:
		ids.append((item as Character).id)
	var promoter: Character = info["promotore"]
	var side := rebel_side(state, f.id, rebels)
	var men := 0
	for id in side["eserciti"]:
		men += state.army(int(id)).men_total()
	var choice := {"id": state.next_civil_choice_id, "fazione": f.id, "generali": ids, "promotore": promoter.id if promoter != null else 0,
		"motivo": str(info["motivo"]), "anno": new_year}
	state.next_civil_choice_id += 1
	state.civil_war_choices.append(choice)
	f.last_civil_war = new_year
	state.add_event(GameState.EV_CIVIL_WAR_THREAT, {
		"fazione": f.id,
		"regione": state.character_region(promoter) if promoter != null else state.character_region(rebels[0]),
		"scelta": int(choice["id"]),
		"promotore": int(choice["promotore"]),
		"generali": ids,
		"eserciti": side["eserciti"],
		"province": side["province"],
		"uomini": men,
		"testo": Lang.t("Guerra civile alle porte in %s: %d generali sleali con %d armate (%d uomini) e %d province sono pronti alla rivolta.") % [
			SimUtil.faction_label(f.id), ids.size(), (side["eserciti"] as Array).size(), men, (side["province"] as Array).size()],
	})


## Generali sleali ancora in gioco di una scelta in attesa (vivi, della fazione, non capi).
static func civil_choice_rebels(state: GameState, c: Dictionary) -> Array:
	var out: Array = []
	for id in c.get("generali", []):
		var g := state.character(int(id))
		if g != null and g.alive and g.faction == str(c.get("fazione", "")) and g.role != Character.ROLE_LEADER:
			out.append(g)
	return out


## Il giocatore puo' guidare la rivolta solo se il lato ribelle avrebbe almeno una provincia (senza, la fazione morirebbe).
static func can_lead_revolt(state: GameState, c: Dictionary) -> bool:
	var rebels := civil_choice_rebels(state, c)
	return not rebels.is_empty() and not (rebel_side(state, str(c.get("fazione", "")), rebels)["province"] as Array).is_empty()


## Scelte rimaste senza risposta dagli anni prima: il giocatore resta con il re.
static func _settle_civil_choices(state: GameState, new_year: int) -> void:
	for c in state.civil_war_choices.duplicate():
		if int(c.get("anno", 0)) < new_year:
			resolve_civil_choice(state, int(c["id"]), false, new_year)


## Esegue la scelta del lato (GameCommands.choose_civil_war_side): `lead` = il giocatore guida la rivolta, altrimenti resta
## con il re. Restituisce il testo dell'esito ("" se la scelta non c'e' piu').
static func resolve_civil_choice(state: GameState, choice_id: int, lead: bool, year: int) -> String:
	var c := civil_choice(state, choice_id)
	if c.is_empty():
		return ""
	state.civil_war_choices.erase(c)
	var f := state.faction(str(c["fazione"]))
	if f == null or not f.alive:
		return ""
	var rebels := civil_choice_rebels(state, c)
	if rebels.is_empty():
		return Lang.t("La rivolta si spegne da sola: i generali sleali non ci sono più.")
	var promoter := state.character(int(c.get("promotore", 0)))
	if promoter != null and not rebels.has(promoter):
		promoter = null
	var info := {"motivo": str(c.get("motivo", "")), "sleali": rebels, "promotore": promoter}
	if lead and not (rebel_side(state, f.id, rebels)["province"] as Array).is_empty():
		return _lead_revolt(state, f, info, year)
	return _split_faction(state, f, info, year)


## Chi prende il trono guidando la rivolta: il promotore, altrimenti lo sleale con piu' stelle (a pari, il piu' anziano).
static func revolt_chief(state: GameState, promoter: Character, rebels: Array) -> Character:
	if promoter != null and rebels.has(promoter):
		return promoter
	var best: Character = null
	for item in rebels:
		var g: Character = item
		var gs := g.stars(state.rules, state.campaign)
		var bs := best.stars(state.rules, state.campaign) if best != null else -1
		if best == null or gs > bs or (gs == bs and g.birth_year < best.birth_year):
			best = g
	return best


## Il giocatore guida la rivolta (come nell'originale): il promotore, o lo sleale con piu' comando, diventa il capo; il re,
## la sua famiglia e i generali fedeli escono di scena; i loro eserciti e tutte le province che non sono del lato ribelle
## passano ai ribelli. I generali della rivolta tornano fedeli (almeno `lealta_dopo_rivolta`).
static func _lead_revolt(state: GameState, f: FactionState, info: Dictionary, year: int) -> String:
	var rebels: Array = info["sleali"]
	var side := rebel_side(state, f.id, rebels)
	f.last_civil_war = year
	var keep_armies: Array = side["eserciti"]
	var keep_provinces: Array = side["province"]
	var old_leader := state.leader_of(f.id)
	var chief := revolt_chief(state, info["promotore"], rebels)
	var army_ids: Array = []
	var province_ids: Array = []
	var men := 0
	for a in state.armies_of(f.id).duplicate():
		if keep_armies.has(a.id):
			continue
		a.faction = GameState.REBEL
		a.in_castle = false
		a.path = PackedStringArray()
		a.sea_route = PackedStringArray()
		a.assault_ordered = false
		army_ids.append(a.id)
		men += a.men_total()
	for p in state.provinces_of(f.id):
		if keep_provinces.has(p.id):
			continue
		_make_rebel(state, p, f.id)
		province_ids.append(p.id)
	var loyal_ids: Array = []
	for ch in state.characters:
		if not ch.alive or ch.faction != f.id or rebels.has(ch):
			continue
		if ch.role in [Character.ROLE_LEADER, Character.ROLE_HEIR, Character.ROLE_PRINCE, Character.ROLE_GENERAL]:
			loyal_ids.append(ch.id)
			ch.army = 0
			if ch.title != "":
				ch.title = ""
			DynastyProcessor.kill(state, ch, year, "guerra_civile", false)
	var d := state.rules.dynasty
	chief.role = Character.ROLE_LEADER
	chief.royal_blood = true
	if chief.name_index >= 0:
		chief.numeral = state.next_numeral(f.id, chief.name_index)
	chief.influence = clampi(d.successor_influence, 0, d.max_attribute)
	if chief.title != "":
		DynastyProcessor.release_title(state, chief, "perso", false)
	DynastyProcessor.release_office(state, chief, "perso", false)
	for item in rebels:
		var g: Character = item
		g.loyalty = maxi(g.loyalty, state.rules.province.loyalty_after_revolt)
		g.counters[PRESSURE_KEY] = 0
	_fix_castle_flags(state)
	WarProcessor.refresh_sieges(state)
	var old_name := old_leader.full_name() if old_leader != null else SimUtil.faction_label(f.id)
	var text := Lang.t("Guerra civile in %s: %s guida la rivolta e prende il trono; %s e i suoi fedeli passano ai ribelli con %d eserciti e %d province.") % [
		SimUtil.faction_label(f.id), chief.full_name(), old_name, army_ids.size(), province_ids.size()]
	state.add_event(GameState.EV_CIVIL_WAR, {
		"fazione": f.id,
		"regione": chief.region,
		"motivo": str(info["motivo"]),
		"lato": "rivolta",
		"tipo_ribelli": REBEL_LOYALISTS,
		"promotore": chief.id,
		"generali": loyal_ids,
		"eserciti": army_ids,
		"province": province_ids,
		"uomini": men,
		"testo": text,
	})
	state.add_event(GameState.EV_SUCCESSION, {
		"fazione": f.id,
		"regione": chief.region,
		"personaggio": chief.id,
		"nome": chief.full_name(),
		"precedente": old_leader.id if old_leader != null else 0,
		"precedente_nome": old_name,
		"per_eredita": false,
		"contendenti": 0,
		"fratelli_declassati": 0,
		"guerra_civile": true,
		"testo": Lang.t("%s sale al trono di %s dopo la guerra civile contro %s.") % [chief.full_name(), SimUtil.faction_label(f.id), old_name],
	})
	return text


## Vero se almeno uno dei generali sleali ha un esercito o governa una provincia della fazione (altrimenti la guerra
## civile non cambierebbe nulla).
static func _has_assets(state: GameState, faction_id: String, rebels: Array) -> bool:
	for item in rebels:
		var g: Character = item
		if g.army > 0:
			var a := state.army(g.army)
			if a != null and a.faction == faction_id:
				return true
		if g.title != "":
			var p := state.province(g.title)
			if p != null and p.owner == faction_id:
				return true
	return false


## La guerra civile (PROVVISORIA): gli eserciti dei generali sleali e le province che governano passano ai ribelli,
## i generali escono dal gioco (causa "guerra_civile"). Gli uomini non cambiano: gli eserciti cambiano solo fazione.
static func _split_faction(state: GameState, f: FactionState, info: Dictionary, new_year: int) -> String:
	var rebels: Array = info["sleali"]
	var promoter_value: Variant = info["promotore"]
	# 10/12/2026: con i generali passano anche le province dove stanno le loro armate senza truppe fedeli
	var side := rebel_side(state, f.id, rebels)
	f.last_civil_war = new_year
	var general_ids: Array = []
	var names := PackedStringArray()
	var army_ids: Array = []
	var province_ids: Array = []
	var men := 0
	var first_region := ""
	for item in rebels:
		var g: Character = item
		general_ids.append(g.id)
		names.append(g.full_name())
		if first_region == "":
			first_region = state.character_region(g)
		if g.army > 0:
			var a := state.army(g.army)
			if a != null and a.faction == f.id:
				a.faction = GameState.REBEL
				a.in_castle = false
				a.path = PackedStringArray()
				a.sea_route = PackedStringArray()
				a.assault_ordered = false
				army_ids.append(a.id)
				men += a.men_total()
		g.title = ""
		DynastyProcessor.kill(state, g, new_year, "guerra_civile", false)
		g.army = 0
	for pid in side["province"]:
		var p := state.province(str(pid))
		if p != null and p.owner == f.id:
			_make_rebel(state, p, f.id)
			province_ids.append(p.id)
	_fix_castle_flags(state)
	WarProcessor.refresh_sieges(state)
	var promoter_id := 0
	var region_id := first_region
	if promoter_value != null:
		var promoter: Character = promoter_value
		promoter_id = promoter.id
		region_id = promoter.region
	state.add_event(GameState.EV_CIVIL_WAR, {
		"fazione": f.id,
		"regione": region_id,
		"motivo": str(info["motivo"]),
		"tipo_ribelli": REBEL_LOYALISTS,
		"promotore": promoter_id,
		"generali": general_ids,
		"eserciti": army_ids,
		"province": province_ids,
		"uomini": men,
		"testo": Lang.t("Guerra civile in %s: %d generali sleali (%s) passano ai ribelli con %d eserciti e %d province.") % [
			SimUtil.faction_label(f.id), general_ids.size(), ", ".join(names), army_ids.size(), province_ids.size()],
	})
	return Lang.t("Guerra civile in %s: %d generali sleali (%s) passano ai ribelli con %d eserciti e %d province.") % [
		SimUtil.faction_label(f.id), general_ids.size(), ", ".join(names), army_ids.size(), province_ids.size()]


## Versione pubblica di `_make_rebel` per chi sta fuori dal processore (fase 6a: scioglimento dell'Orda d'Oro).
static func make_rebel(state: GameState, p: ProvinceState, previous_owner: String) -> void:
	_make_rebel(state, p, previous_owner)


## Versione pubblica di `_destroy_empty_factions` (fase 6a: disastri che lasciano una fazione senza province ne' eserciti).
static func destroy_empty_factions(state: GameState, new_year: int) -> void:
	_destroy_empty_factions(state, new_year)


## La provincia passa ai ribelli: code svuotate, tassa normale, la lealta' resta com'e'.
static func _make_rebel(state: GameState, p: ProvinceState, previous_owner: String) -> void:
	state.note_owner_change(p.id, p.owner, GameState.REBEL)
	p.owner = GameState.REBEL
	p.loyalty_owner = GameState.REBEL
	p.former_owner = previous_owner
	p.building_queue.clear()
	p.unit_queue.clear()
	p.tax_level = state.rules.default_tax
	p.counters["anni_sotto_soglia"] = 0


## Un esercito di terra non puo' stare nel castello di una provincia che non e' del suo proprietario.
static func _fix_castle_flags(state: GameState) -> void:
	for a in state.armies:
		if not a.in_castle:
			continue
		var p := state.province(a.region)
		if a.is_fleet or p == null or p.owner != a.faction:
			a.in_castle = false


# --- 6. riemersione ----------------------------------------------------------------------------------


## Una fazione estinta (non del giocatore, non estinta quest'anno) puo' riemergere in una provincia ribelle che
## possedeva con lealta' sotto la soglia: la provincia torna sua con un capo nuovo (`CharacterFactory.make_new_leader`)
## e un esercito (i ribelli presenti, altrimenti `pile` pile della truppa ribelle). Un sorteggio per fazione adatta.
static func _reemergence(state: GameState, new_year: int) -> void:
	var pr := state.rules.province
	if pr.reemerge_chance <= 0.0:
		return
	var fresh := _fresh_extinctions(state)
	for f in state.factions:
		if f.alive or f.id == GameState.REBEL or f.id == GameState.PAPAL or f.is_player or fresh.has(f.id):
			continue   # il Papato ha la sua riemersione (PapacyProcessor, ADR-072)
		if not state.has_dynasty(f.id):
			continue
		var site := reemergence_site(state, f.id)
		if site == null:
			continue
		if state.rng.randf() >= pr.reemerge_chance:
			continue
		_reemerge(state, f, site, new_year)


## Prima provincia ribelle (nell'ordine delle province) con lealta' sotto la soglia di riemersione che la fazione
## possedeva all'inizio della campagna (ADR-070, le terre d'origine vengono prima) o prima che passasse ai ribelli;
## null se non ce n'e'.
static func reemergence_site(state: GameState, faction_id: String) -> ProvinceState:
	var threshold := state.rules.province.reemerge_threshold
	for p in state.provinces:
		if p.owner == GameState.REBEL and p.loyalty < threshold and origin_owner(state, p) == faction_id:
			return p
	for p in state.provinces:
		if p.owner == GameState.REBEL and p.former_owner == faction_id and p.loyalty < threshold:
			return p
	return null


## Fazioni estinte o distrutte durante questo fine anno.
static func _fresh_extinctions(state: GameState) -> Dictionary:
	var out := {}
	for e in state.events:
		var kind := str(e.get("tipo", ""))
		if kind == GameState.EV_FACTION_EXTINCT or kind == GameState.EV_FACTION_DESTROYED:
			out[str(e.get("fazione", ""))] = true
	return out


static func _reemerge(state: GameState, f: FactionState, site: ProvinceState, new_year: int) -> void:
	var pr := state.rules.province
	f.alive = true
	f.treasury = maxi(f.treasury, pr.reemerge_treasury)
	site.owner = f.id
	site.loyalty_owner = f.id
	site.former_owner = ""
	site.building_queue.clear()
	site.unit_queue.clear()
	site.tax_level = state.rules.default_tax
	site.counters["anni_sotto_soglia"] = 0
	var leader := CharacterFactory.make_new_leader(state, f.id, site.id, new_year, state.rng)
	var army_ids: Array = []
	var created := 0
	for a in state.armies:
		if a.faction == GameState.REBEL and a.region == site.id and not a.is_fleet and not a.stacks.is_empty():
			a.faction = f.id
			a.loyal_to = ""
			army_ids.append(a.id)
	if army_ids.is_empty() and pr.reemerge_armies <= 0:
		var unit := rebel_unit(state, state.campaign.region(site.id))
		if unit != null:
			var army := state.create_army(f.id, site.id, false)
			for i in pr.reemerge_stacks:
				army.stacks.append(state.new_stack(f.id, unit.id, unit.men))
			created = army.men_total()
			army_ids.append(army.id)
	created += reemergence_forces(state, f, site.id, army_ids)   # ADR-238: almeno `armate_complete` armate piene
	_fix_castle_flags(state)
	WarProcessor.refresh_sieges(state)
	state.add_event(GameState.EV_FACTION_REEMERGED, {
		"fazione": f.id,
		"regione": site.id,
		"provincia": site.id,
		"capo": leader.id,
		"nome_capo": leader.full_name(),
		"eserciti": army_ids,
		"uomini": created,
		"testo": Lang.t("%s riemerge a %s con %s e %d eserciti.") % [
			SimUtil.faction_label(f.id), WarProcessor.region_label(state, site.id), leader.full_name(), army_ids.size()],
	})


## Armate di una fazione che riemerge (ADR-238, richiesta di Federico del 18/12/2026: «le fazioni che riemergono hanno armate
## sempre troppo deboli per sopravvivere, dovrebbero avere almeno 2 o 3 armate complete»): gli eserciti gia' suoi nella
## provincia (`army_ids`, lealisti o ribelli passati a lei) si riempiono fino a `max_pile` e se ne aggiungono finche' sono
## `armate_complete`, con truppe della sua cultura (`reemergence_units`: fanteria, tiratori, fanteria, cavalleria). Il tesoro
## copre almeno `anni_mantenimento` anni del loro mantenimento. Restituisce gli uomini creati; aggiunge gli id nuovi a
## `army_ids`. Con `armate_complete` 0 non fa nulla.
static func reemergence_forces(state: GameState, f: FactionState, site_id: String, army_ids: Array) -> int:
	var pr := state.rules.province
	if pr.reemerge_armies <= 0 or state.units == null:
		return 0
	var mix := reemergence_units(state, f.id, state.campaign.region(site_id))
	if mix.is_empty():
		return 0
	var full := maxi(1, state.rules.max_stacks)
	var armies: Array[Army] = []
	for id in army_ids:
		var a := state.army(int(id))
		if a != null and not a.is_fleet and a.faction == f.id:
			armies.append(a)
	while armies.size() < pr.reemerge_armies:
		var a := state.create_army(f.id, site_id, false)
		armies.append(a)
		army_ids.append(a.id)
	var created := 0
	var upkeep := 0.0
	for k in pr.reemerge_armies:
		var a := armies[k]
		var i := a.stacks.size()
		while a.stacks.size() < full:
			var u: UnitType = mix[i % mix.size()]
			var st := state.new_stack(f.id, u.id, u.men)
			a.stacks.append(st)
			created += st.men
			i += 1
	for a in armies:
		for st in a.stacks:
			var u := state.units.get_unit(st.unit_id)
			if u != null:
				upkeep += float(u.support_cost) * state.rules.upkeep_multiplier
	f.treasury = maxi(f.treasury, roundi(upkeep * float(pr.reemerge_upkeep_years)))
	return created


## Truppe delle armate di una fazione che riemerge: per fanteria, tiratori e cavalleria della sua cultura e della sua epoca
## (stessi filtri di `loyalist_units`) quella di costo mediano, ripetute nello schema fanteria, tiratori, fanteria, cavalleria
## (i ruoli che mancano si saltano). Se non c'e' nulla, la truppa dei ribelli della regione.
static func reemergence_units(state: GameState, faction_id: String, region: CampaignData.Region) -> Array[UnitType]:
	var out: Array[UnitType] = []
	if state.units == null or region == null:
		return out
	var culture := region.culture
	var cf := state.campaign.faction(faction_id)
	if cf != null and cf.culture != "":
		culture = cf.culture
	var culture_key := GameCommands.culture_key(culture)
	var order_building := state.rules.papacy.order_building
	var groups := {"fanteria": [], "tiratori": [], "cavalleria": []}
	for u in state.units.military():
		if u.men <= 0 or not (u.is_infantry() or u.is_cavalry()) or u.mercenary or u.unique or u.elite:
			continue
		if not u.allows_faction(faction_id) or not u.allows_culture(culture_key) or not u.available_in_period(state.era):
			continue
		if not u.allows_region(region.id) or u.required_tokens().has(order_building) or not u.leader_of.is_empty():
			continue
		if not HistoricalLimits.unit_allowed(state, faction_id, u, region.id):
			continue
		var key := "fanteria"
		if u.is_cavalry():
			key = "cavalleria"
		elif u.projectile != "" and u.projectile.to_upper() != "NONE":
			key = "tiratori"
		(groups[key] as Array).append(u)
	var pick := {}
	for key in groups:
		var list: Array = groups[key]
		if list.is_empty():
			continue
		list.sort_custom(func(a: UnitType, b: UnitType) -> bool: return a.cost < b.cost or (a.cost == b.cost and a.index < b.index))
		pick[key] = list[list.size() / 2]
	for key in ["fanteria", "tiratori", "fanteria", "cavalleria"]:
		if pick.has(key):
			out.append(pick[key])
	if out.is_empty():
		var unit := rebel_unit(state, region)
		if unit != null:
			out.append(unit)
	return out


# --- 7. insurrezioni lealiste (ADR-114) -----------------------------------------------------------


## Le fazioni estinte tornano a farsi vedere (richiesta di Federico del 21/11/2026; regola del Papato, ADR-072, estesa a
## tutte): per ogni fazione estinta, non del giocatore e con una dinastia, gli anni da estinta crescono di uno; nella
## finestra di `[insurrezioni]` (`ProvinceRules.uprising_chance`, un sorteggio all'anno e solo se c'e' un luogo) insorge.
## Luogo (`uprising_site`): una provincia ribelle sua (d'inizio o persa ai ribelli) -> riemerge subito (`_reemerge`);
## altrimenti una sua provincia in mano ad altri -> armata di ribelli lealisti a lei fedeli (`_uprising`): se la prende,
## l'anno dopo la consegna alla fazione, che riemerge (`_loyalist_handover`). Ogni tentativo riazzera l'attesa.
static func _loyalist_uprisings(state: GameState, new_year: int) -> void:
	var pr := state.rules.province
	var fresh := {}
	var fresh_ready := false
	for f in state.factions:
		if f.alive or f.id == GameState.REBEL or f.id == GameState.PAPAL or f.is_player:
			f.dead_years = 0
			continue
		if not state.has_dynasty(f.id):
			continue
		if not fresh_ready:
			fresh = _fresh_extinctions(state)
			fresh_ready = true
		if fresh.has(f.id):
			continue
		f.dead_years += 1
		var chance := pr.uprising_chance(f.dead_years)
		if chance <= 0.0:
			continue
		var site := uprising_site(state, f.id)
		if site == null:
			continue
		if chance < 1.0 and state.rng.randf() >= chance:
			continue
		f.dead_years = 0
		if site.owner == GameState.REBEL:
			_reemerge(state, f, site, new_year)
		else:
			_uprising(state, f, site)


## Dove insorge la fazione estinta (ADR-114), nell'ordine delle province: una ribelle sua all'inizio o persa ai ribelli;
## la sua provincia d'inizio in mano a un'altra fazione viva con la lealta' piu' bassa; l'ultima provincia che ha perso
## (`proprietario_precedente`) in mano a un'altra fazione viva, con la lealta' piu' bassa. Mai una provincia dove i suoi
## lealisti sono gia' in armi. null se non ce n'e'.
static func uprising_site(state: GameState, faction_id: String) -> ProvinceState:
	for p in state.provinces:
		if p.owner == GameState.REBEL and (origin_owner(state, p) == faction_id or p.former_owner == faction_id):
			return p
	var best: ProvinceState = null
	for pass_index in 2:
		for p in state.provinces:
			if p.owner == "" or p.owner == GameState.REBEL or p.owner == faction_id:
				continue
			var owner := state.faction(p.owner)
			if owner == null or not owner.alive:
				continue
			var ours := origin_owner(state, p) == faction_id if pass_index == 0 else str(p.counters.get(PRIOR_OWNER_KEY, "")) == faction_id
			if not ours or _has_loyalists(state, p.id, faction_id):
				continue
			if best == null or p.loyalty < best.loyalty:
				best = p
		if best != null:
			return best
	return null


static func _has_loyalists(state: GameState, region_id: String, faction_id: String) -> bool:
	for a in state.armies:
		if a.faction == GameState.REBEL and a.region == region_id and a.loyal_to == faction_id and not a.stacks.is_empty():
			return true
	return false


## Armata di ribelli lealisti della fazione estinta `f` nella provincia `site` di un'altra fazione (ADR-114): truppe dei
## lealisti (`loyalist_units`, altrimenti la truppa dei ribelli), `pile` + `pile_in_piu` per ogni tentativo gia' fatto,
## entro il limite degli eserciti. EV_REBELLION con «lealisti_di» e «insurrezione» vero.
static func _uprising(state: GameState, f: FactionState, site: ProvinceState) -> void:
	var pr := state.rules.province
	var region := state.campaign.region(site.id)
	var mix := loyalist_units(state, f.id, region)
	if mix.is_empty():
		var unit := rebel_unit(state, region)
		if unit != null:
			mix.append(unit)
	if mix.is_empty():
		return
	var stacks := clampi(pr.uprising_stacks + pr.uprising_growth * f.uprisings, 1, state.rules.max_stacks)
	var army := state.create_army(GameState.REBEL, site.id, false)
	army.loyal_to = f.id
	for i in stacks:
		var u: UnitType = mix[i % mix.size()]
		army.stacks.append(state.new_stack(GameState.REBEL, u.id, u.men))
	f.uprisings += 1
	WarProcessor.refresh_sieges(state)
	state.add_event(GameState.EV_REBELLION, {
		"fazione": site.owner,
		"regione": site.id,
		"provincia": site.id,
		"lealta": site.loyalty,
		"tipo_ribelli": REBEL_LOYALISTS,
		"lealisti_di": f.id,
		"insurrezione": true,
		"esercito": army.id,
		"pile": stacks,
		"uomini": army.men_total(),
		"testo": Lang.t("I lealisti di %s insorgono a %s contro %s con un'armata di %d pile.") % [
			SimUtil.faction_label(f.id), WarProcessor.region_label(state, site.id), SimUtil.faction_label(site.owner), stacks],
	})


# --- 0. lealisti (ADR-070) ---------------------------------------------------------------------------


## Le province dei ribelli in cui c'e' un esercito ribelle lealista (in ordine di id, vale il primo) passano alla fazione a
## cui e' fedele: se e' viva prende la provincia e gli eserciti lealisti a lei fedeli (EV_LOYALISTS_RETURN); se e' estinta
## e puo' riemergere riemerge li' (`_reemerge`, con tutti gli eserciti ribelli presenti); altrimenti i lealisti tornano
## ribelli comuni. Nessun sorteggio.
static func _loyalist_handover(state: GameState, new_year: int) -> void:
	var fresh := {}
	var fresh_ready := false
	for p in state.provinces:
		if p.owner != GameState.REBEL:
			continue
		var target := ""
		for a in state.armies:
			if a.faction == GameState.REBEL and a.region == p.id and not a.is_fleet and a.loyal_to != "" and not a.stacks.is_empty():
				target = a.loyal_to
				break
		if target == "":
			continue
		var f := state.faction(target)
		if f != null and f.alive and f.id != GameState.REBEL:
			_return_to_loyal(state, p, f)
			continue
		if f != null and f.id == GameState.PAPAL:
			PapacyProcessor.reemerge_at(state, p)   # insurrezione papale riuscita (ADR-072)
			continue
		if not fresh_ready:
			fresh = _fresh_extinctions(state)
			fresh_ready = true
		if f != null and not f.is_player and state.has_dynasty(f.id) and not fresh.has(f.id):
			_reemerge(state, f, p, new_year)
			continue
		for a in state.armies:
			if a.faction == GameState.REBEL and a.region == p.id and a.loyal_to == target:
				a.loyal_to = ""


## La provincia ribelle passa alla fazione viva `f` con gli eserciti ribelli a lei fedeli (stessi uomini).
static func _return_to_loyal(state: GameState, p: ProvinceState, f: FactionState) -> void:
	state.note_owner_change(p.id, p.owner, f.id)
	p.owner = f.id
	p.former_owner = ""
	p.building_queue.clear()
	p.unit_queue.clear()
	p.tax_level = state.rules.default_tax
	var army_ids: Array = []
	var men := 0
	for a in state.armies:
		if a.faction == GameState.REBEL and a.region == p.id and not a.is_fleet and a.loyal_to == f.id:
			a.faction = f.id
			a.loyal_to = ""
			army_ids.append(a.id)
			men += a.men_total()
	TroopUpgrades.apply_faction_minimum(state)
	_fix_castle_flags(state)
	WarProcessor.refresh_sieges(state)
	state.add_event(GameState.EV_LOYALISTS_RETURN, {
		"fazione": f.id,
		"regione": p.id,
		"provincia": p.id,
		"precedente": GameState.REBEL,
		"eserciti": army_ids,
		"uomini": 0,
		"testo": Lang.t("I ribelli lealisti consegnano %s a %s: la provincia torna sua con %d uomini.") % [
			WarProcessor.region_label(state, p.id), SimUtil.faction_label(f.id), men],
	})
