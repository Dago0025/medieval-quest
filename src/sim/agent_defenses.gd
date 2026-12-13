class_name AgentDefenses
extends RefCounted
## Difese contro spie e assassini (richiesta di Federico del 13/12/2026, ADR-215: «per gli assassini e le spie considera lo
## sviluppo delle difese della regione e le armate che accompagnano re e generali per bilanciare la riuscita delle
## missioni»). PROVVISORIA, parametri in agenti.cfg [difese].
##
## Assassinio: la tabella a 16 gradini scende di `protection_steps` gradini (al massimo `gradini_protezione_max`):
##   - castello: 1 gradino ogni `livelli_castello_per_gradino` livelli (al massimo `gradini_castello_max`), se il bersaglio
##     e' al riparo del castello della sua fazione: un generale con l'esercito barricato, un personaggio senza esercito o un
##     agente in una provincia della sua fazione. Un esercito in campo aperto non ha mura;
##   - scorta: 1 gradino ogni `uomini_scorta_per_gradino` uomini dell'esercito che il re o il generale comanda (al massimo
##     `gradini_scorta_max`); chi non comanda un esercito conta la guarnigione della sua fazione nella provincia per
##     `quota_guarnigione`.
## Spie: la probabilita' cala di castello (`spia_per_livello_castello` a livello), torri di guardia (`spia_per_livello_forte`)
## e uomini del difensore nella regione (o dell'esercito spiato: `spia_per_mille_uomini` ogni mille, al massimo
## `spia_uomini_max`), in tutto al massimo `spia_difesa_max`, senza scendere sotto `spia_p_min`.


## Elementi della difesa contro un assassinio: {"castello" (livello che protegge, 0 se nessuno), "uomini" (scorta o
## guarnigione contata), "gradini"}.
static func assassination(state: GameState, target: Dictionary) -> Dictionary:
	var ar := state.rules.agents
	var castle := 0
	var men := 0
	if str(target.get("tipo", "")) == AgentMissions.TARGET_CHARACTER:
		var c := state.character(int(target.get("id", 0)))
		if c == null:
			return {"castello": 0, "uomini": 0, "gradini": 0}
		var army := state.army(c.army) if c.army > 0 else null
		if army != null:
			men = army.men_total()
			if army.in_castle:
				castle = _own_castle(state, army.region, c.faction)
		else:
			var region := state.character_region(c)
			castle = _own_castle(state, region, c.faction)
			if castle > 0:
				men = roundi(float(_men_of(state, region, c.faction)) * ar.guard_garrison_share)
	else:
		var other := state.agent(int(target.get("id", 0)))
		if other == null:
			return {"castello": 0, "uomini": 0, "gradini": 0}
		castle = _own_castle(state, other.region, other.faction)
	var steps := 0
	if ar.guard_castle_levels > 0:
		steps += mini(castle / ar.guard_castle_levels, ar.guard_castle_max)
	if ar.guard_men_per_step > 0:
		steps += mini(men / ar.guard_men_per_step, ar.guard_men_max)
	return {"castello": castle, "uomini": men, "gradini": mini(steps, ar.guard_max)}


static func protection_steps(state: GameState, target: Dictionary) -> int:
	return int(assassination(state, target)["gradini"])


## Elementi della difesa contro una missione di spia: {"castello", "torri", "uomini", "malus"} (malus da togliere alla
## probabilita'). `target`: la provincia (id o {"tipo": "provincia", "id"}) o {"tipo": "esercito", "id"}.
static func spying(state: GameState, kind: String, target: Variant) -> Dictionary:
	var ar := state.rules.agents
	var region := ""
	var defender := ""
	var men := 0
	var castle := 0
	var army: Army = null
	if kind == AgentMissions.SPY_ON and typeof(target) == TYPE_DICTIONARY and str((target as Dictionary).get("tipo", "")) == AgentMissions.TARGET_ARMY:
		army = state.army(int((target as Dictionary).get("id", 0)))
		if army == null:
			return {"castello": 0, "torri": 0, "uomini": 0, "malus": 0.0}
		region = army.region
		defender = army.faction
		men = army.men_total()
	else:
		region = str((target as Dictionary).get("id", "")) if typeof(target) == TYPE_DICTIONARY else str(target)
		var p := state.province(region)
		if p == null:
			return {"castello": 0, "torri": 0, "uomini": 0, "malus": 0.0}
		defender = p.owner
		men = _men_of(state, region, defender)
	if army == null or army.in_castle:
		castle = _own_castle(state, region, defender)
	var p2 := state.province(region)
	var towers := p2.level_of(ar.border_fort_family) if p2 != null and p2.owner == defender else 0
	var malus := ar.spy_castle_k * float(castle) + ar.spy_tower_k * float(towers) + minf(ar.spy_men_max, ar.spy_men_k * float(men) / 1000.0)
	return {"castello": castle, "torri": towers, "uomini": men, "malus": minf(malus, ar.spy_defense_max)}


## Probabilita' di una missione di spia dopo le difese: base - malus, non sotto `spia_p_min` (salvo una base gia' piu' bassa).
static func spy_chance_after(state: GameState, base: float, kind: String, target: Variant) -> float:
	if target == null:
		return base
	var malus := float(spying(state, kind, target)["malus"])
	if malus <= 0.0:
		return base
	return maxf(minf(base, state.rules.agents.spy_p_min), base - malus)


## Riga per il menu delle missioni: «Difese: castello liv. 6, scorta di 1.200 uomini (-3 gradini)»; "" se non ce ne sono.
static func describe(state: GameState, kind: String, target: Variant) -> String:
	var parts := PackedStringArray()
	if kind == AgentMissions.ASSASSINATE and typeof(target) == TYPE_DICTIONARY:
		var d := assassination(state, target)
		if int(d["castello"]) > 0:
			parts.append(Lang.t("castello liv. %d") % int(d["castello"]))
		if int(d["uomini"]) > 0:
			parts.append(Lang.t("scorta di %d uomini") % int(d["uomini"]))
		if parts.is_empty():
			return Lang.t("Difese: nessuna (bersaglio senza mura né scorta).")
		return Lang.t("Difese: %s (-%d gradini sulla tabella dell'assassino).") % [", ".join(parts), int(d["gradini"])]
	if kind == AgentMissions.SPY_ON or kind == AgentMissions.UNREST or kind == AgentMissions.SABOTAGE or kind == AgentMissions.GATES:
		var s := spying(state, kind, target)
		if int(s["castello"]) > 0:
			parts.append(Lang.t("castello liv. %d") % int(s["castello"]))
		if int(s["torri"]) > 0:
			parts.append(Lang.t("torri di guardia liv. %d") % int(s["torri"]))
		if int(s["uomini"]) > 0:
			parts.append(Lang.t("%d uomini") % int(s["uomini"]))
		if parts.is_empty():
			return Lang.t("Difese: nessuna.")
		return Lang.t("Difese: %s (-%d%%).") % [", ".join(parts), roundi(float(s["malus"]) * 100.0)]
	return ""


## Livello del castello della regione se la provincia e' di `faction_id` (0 altrimenti).
static func _own_castle(state: GameState, region_id: String, faction_id: String) -> int:
	var p := state.province(region_id)
	if p == null or p.owner != faction_id:
		return 0
	return Combat.castle_level(state, region_id)


## Uomini degli eserciti di terra della fazione nella regione.
static func _men_of(state: GameState, region_id: String, faction_id: String) -> int:
	var men := 0
	for a in state.armies_in(region_id):
		if a.faction == faction_id and not a.is_fleet:
			men += a.men_total()
	return men
