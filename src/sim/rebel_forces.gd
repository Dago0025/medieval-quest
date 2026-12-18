class_name RebelForces
extends RefCounted
## Ribelli piu' forti (specifica di progetto «IA competitiva» §4, PROVVISORIA, data/regole/ribelli.cfg, `RebelRules`):
## - ogni provincia ribelle tende a una guarnigione obiettivo proporzionale alla rendita, che sale con le epoche e col
##   castello (`target_men`);
## - a fine anno, dopo il reclutamento, riceve una leva finche' non la raggiunge (`grow`, niente leva sotto assedio);
## - a inizio partita le province ribelli partono con almeno `quota_iniziale` della guarnigione obiettivo (`apply_start`):
##   regni indipendenti, non province regalate;
## - le truppe sono quelle della cultura della regione (fanteria, tiratori, cavalleria della fazione modello, scelte nella
##   lista per costo a un quantile che sale con le epoche), non la sola truppa piu' economica.
## Nessuna casualita': stesso stato, stessa leva.


static var _unit_cache := {}


## Uomini a cui tende la guarnigione ribelle della provincia `p` (0 se la regola e' spenta o la regione non si conosce).
static func target_men(state: GameState, p: ProvinceState) -> int:
	var rr: RebelRules = state.rules.rebels
	if not rr.enabled or state.campaign == null:
		return 0
	var region := state.campaign.region(p.id)
	if region == null or region.is_sea:
		return 0
	var era_f := rr.era_factor(state.era)
	var castle := Combat.castle_level(state, p.id)
	var men := float(region.income) * rr.men_per_income * era_f * (1.0 + rr.castle_factor * float(castle))
	return clampi(roundi(men), roundi(float(rr.min_men) * era_f), roundi(float(rr.max_men) * era_f))


## Uomini dei ribelli (eserciti di terra) nella regione.
static func rebel_men(state: GameState, region_id: String) -> int:
	var total := 0
	for a in state.armies:
		if a.faction == GameState.REBEL and not a.is_fleet and a.region == region_id and not RouteBands.is_band(state, a):
			total += a.men_total()
	return total


## Leva annua di tutte le province ribelli (fine anno, dopo il reclutamento).
static func grow(state: GameState) -> int:
	var rr: RebelRules = state.rules.rebels
	if not rr.enabled or state.campaign == null or state.units == null:
		return 0
	var added := 0
	var stacks_before := _rebel_stacks(state)
	var provinces := 0
	for p in state.provinces:
		if p.owner != GameState.REBEL or state.siege_in(p.id) != null:
			continue
		var target := target_men(state, p)
		var have := rebel_men(state, p.id)
		if target <= 0 or have >= target:
			continue
		var levy := mini(target - have, maxi(rr.levy_min, roundi(float(target) * rr.levy_share)))
		var n := _add_men(state, p, levy)
		added += n
		if n > 0:
			provinces += 1
	_note(state, added, _rebel_stacks(state) - stacks_before, provinces)
	return added


## Rinforzo iniziale (partita nuova): ogni provincia ribelle ha almeno `quota_iniziale` della guarnigione obiettivo.
static func apply_start(state: GameState) -> int:
	var rr: RebelRules = state.rules.rebels
	if not rr.enabled or not rr.start_topup or state.campaign == null or state.units == null:
		return 0
	var added := 0
	var stacks_before := _rebel_stacks(state)
	var provinces := 0
	for p in state.provinces:
		if p.owner != GameState.REBEL:
			continue
		var want := roundi(float(target_men(state, p)) * rr.start_share)
		var have := rebel_men(state, p.id)
		if want > have:
			added += _add_men(state, p, want - have)
			provinces += 1
	_note(state, added, _rebel_stacks(state) - stacks_before, provinces)
	return added


static func _rebel_stacks(state: GameState) -> int:
	var n := 0
	for a in state.armies:
		if a.faction == GameState.REBEL and not a.is_fleet:
			n += a.stacks.size()
	return n


## Evento EV_REBEL_LEVY dell'anno (uomini e pile creati), se la leva ha creato qualcosa.
static func _note(state: GameState, men: int, stacks: int, provinces: int) -> void:
	if men <= 0:
		return
	state.add_event(GameState.EV_REBEL_LEVY, {"fazione": GameState.REBEL, "uomini": men, "pile": stacks, "province": provinces,
		"testo": Lang.t("Le guarnigioni ribelli arruolano %d uomini in %d province.") % [men, provinces]})


## Fazione «modello» delle truppe ribelli della regione: il proprietario d'inizio se e' una fazione vera, altrimenti la fazione
## della stessa cultura con una provincia d'inizio piu' vicina (castelli della mappa): in Finlandia i Lituani, non i Mongoli,
## anche se la cultura dei dati e' la stessa. "" se non ce n'e'. Memorizzata per regione.
static var _model_cache := {}


static func model_faction(state: GameState, region: CampaignData.Region) -> String:
	var origin := region.owner.strip_edges().to_upper()
	if origin != "" and origin != GameState.REBEL and state.campaign.faction(origin) != null:
		return origin
	var cache_key := "%d|%s" % [state.campaign.get_instance_id(), region.id]
	if _model_cache.has(cache_key):
		return str(_model_cache[cache_key])
	var key := GameCommands.culture_key(region.culture)
	var same := {}
	for cf in state.campaign.factions:
		if cf.id != GameState.REBEL and cf.culture != "" and GameCommands.culture_key(cf.culture) == key:
			same[cf.id] = true
	var best := ""
	var best_d := INF
	for r in state.campaign.regions:
		if r.is_sea or not same.has(r.owner.strip_edges().to_upper()):
			continue
		var d := Vector2(r.castle_pos).distance_squared_to(Vector2(region.castle_pos))
		if d < best_d:
			best_d = d
			best = r.owner.strip_edges().to_upper()
	_model_cache[cache_key] = best
	return best


## Truppe della leva ribelle nella regione, in ordine fanteria, tiratori, cavalleria (quelle che esistono); come ripiego la
## truppa ribelle di `ProvinceProcessor.rebel_unit`. Memorizzate per tabella, regione ed epoca.
static func units_for(state: GameState, region: CampaignData.Region) -> Array[UnitType]:
	var key := "%d|%s|%s" % [state.units.get_instance_id(), region.id, state.era]
	if _unit_cache.has(key):
		var cached: Array[UnitType] = []
		for u in _unit_cache[key]:
			cached.append(u)
		return cached
	var out: Array[UnitType] = []
	var model := model_faction(state, region)
	if model != "":
		var culture := region.culture
		var cf := state.campaign.faction(model)
		if cf != null and cf.culture != "":
			culture = cf.culture
		var culture_key := GameCommands.culture_key(culture)
		var order_building := state.rules.papacy.order_building
		var groups := {"fanteria": [], "tiratori": [], "cavalleria": []}
		for u in state.units.military():
			if u.men <= 0 or u.is_ship() or not (u.is_infantry() or u.is_cavalry()):
				continue
			if not u.allows_faction(model) or not u.allows_culture(culture_key) or not u.available_in_period(state.era):
				continue
			if not u.allows_region(region.id) or u.required_tokens().has(order_building) or u.strength_multiplier > 1.0:
				continue
			if not HistoricalLimits.unit_allowed(state, model, u, region.id):
				continue
			var group := "fanteria"
			if u.is_cavalry():
				group = "cavalleria"
			elif u.projectile != "" and u.projectile.to_upper() != "NONE":
				group = "tiratori"
			(groups[group] as Array).append(u)
		var q := (state.rules.rebels as RebelRules).quantile(state.era)
		for group in ["fanteria", "tiratori", "cavalleria"]:
			var list: Array = groups[group]
			if list.is_empty():
				continue
			list.sort_custom(func(a: UnitType, b: UnitType) -> bool: return a.cost < b.cost or (a.cost == b.cost and a.index < b.index))
			out.append(list[clampi(roundi(q * float(list.size() - 1)), 0, list.size() - 1)])
	if out.is_empty():
		var fallback := ProvinceProcessor.rebel_unit(state, region)
		if fallback != null:
			out.append(fallback)
	if _unit_cache.size() > 4000:
		_unit_cache.clear()
	_unit_cache[key] = out
	var copy: Array[UnitType] = []
	copy.append_array(out)
	return copy


## Aggiunge circa `men` uomini ribelli nella provincia (pile intere, l'ultima puo' essere ridotta ma non sotto un terzo),
## negli eserciti ribelli gia' presenti finche' hanno posto, poi in eserciti nuovi. Ruota fanteria, fanteria, tiratori,
## cavalleria. Restituisce gli uomini aggiunti.
static func _add_men(state: GameState, p: ProvinceState, men: int) -> int:
	var region := state.campaign.region(p.id)
	if region == null or men <= 0:
		return 0
	var units := units_for(state, region)
	if units.is_empty():
		return 0
	var rotation: Array[UnitType] = []
	rotation.append(units[0])
	rotation.append(units[0])
	for i in range(1, units.size()):
		rotation.append(units[i])
	var max_stacks := state.rules.max_stacks
	var army: Army = null
	var index := 0
	for a in state.armies:
		if a.faction == GameState.REBEL and not a.is_fleet and a.region == p.id and not RouteBands.is_band(state, a):
			index += a.stacks.size()
			if army == null and a.stacks.size() < max_stacks and not a.in_castle:
				army = a
	var added := 0
	var guard := 0
	while men > 0 and guard < 60:
		guard += 1
		var u: UnitType = rotation[index % rotation.size()]
		index += 1
		var n := mini(u.men, men)
		if n * 3 < u.men and added > 0:
			break
		if army == null or army.stacks.size() >= max_stacks:
			army = state.create_army(GameState.REBEL, p.id, false)
		army.stacks.append(state.new_stack(GameState.REBEL, u.id, n))
		men -= n
		added += n
	return added
