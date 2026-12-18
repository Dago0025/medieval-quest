class_name PilgrimRoutes
extends RefCounted
## Vie di pellegrinaggio (richiesta di Federico del 18/12/2026, doc di progetto specifiche/rotte_vive_pellegrinaggi_nomi.md
## §3): la Via dei Pellegrini verso il Santo Sepolcro (cristiani: cattolici e ortodossi) e la Via dell'Hajj verso La Mecca
## (musulmani). Sono rotte di TradeRoutes con il campo «pellegrinaggio» (data/mappa_mondo/rotte.json, tools/mondo/rotte.py
## con tools/mondo/rotte_pellegrinaggi.json); predoni, rischio, carovanieri e fiducia valgono come per le altre.
##
## - **Flusso**: valore annuo base x fattore della meta (padrone della stessa fede: x `meta_fede`, altrimenti `meta_altri`)
##   x eventi storici: Santo Sepolcro distrutto da al-Hakim (1009, flusso cristiano a zero fino al 1028 se Gerusalemme non
##   e' cristiana), grande pellegrinaggio tedesco (1065, x `fattore_grande`).
## - **Ospizi**: una tappa della stessa fede incassa `quota` del flusso se ha un edificio religioso della sua fede (anche senza
##   mercato); una tappa d'altra fede incassa solo il pedaggio (`quota_pedaggio`).
## - **Fede**: ogni anno zelo +`zelo` nelle tappe della stessa fede; ogni `pieta_anni` anni +1 pieta' al capo della fazione
##   della stessa fede che tiene la meta. I patti di caccia riusciti sulla via danno +1 pieta' al capo (RouteRequests).
## Regole in rotte.cfg [pellegrinaggi] (Config), PROVVISORIE.

const CHRISTIANS := "cristiani"
const MUSLIMS := "musulmani"
const FAITHS := {"cristiani": ["CATHOLIC", "ORTHODOX"], "musulmani": ["MUSLIM"]}
const DESTRUCTION := 1009
const DESTRUCTION_END := 1028


class Config:
	var on := false
	var base_value := 120.0
	var share := 0.5
	var toll_share := 0.25
	var goal_faith := 1.5
	var goal_other := 0.8
	var zeal := 2
	var piety_years := 10
	var favor_years := 10
	var great_year := 1065
	var great_factor := 2.0

	static func parse(cfg: ConfigFile) -> Config:
		var c := Config.new()
		var s := "pellegrinaggi"
		c.on = bool(cfg.get_value(s, "attiva", false))
		c.base_value = float(cfg.get_value(s, "valore_base", c.base_value))
		c.share = float(cfg.get_value(s, "quota", c.share))
		c.toll_share = float(cfg.get_value(s, "quota_pedaggio", c.toll_share))
		c.goal_faith = float(cfg.get_value(s, "meta_fede", c.goal_faith))
		c.goal_other = float(cfg.get_value(s, "meta_altri", c.goal_other))
		c.zeal = int(cfg.get_value(s, "zelo", c.zeal))
		c.piety_years = int(cfg.get_value(s, "pieta_anni", c.piety_years))
		c.favor_years = int(cfg.get_value(s, "favore_papa_anni", c.favor_years))
		c.great_year = int(cfg.get_value(s, "grande_pellegrinaggio", c.great_year))
		c.great_factor = float(cfg.get_value(s, "fattore_grande", c.great_factor))
		return c


static func cfg(state: GameState) -> Config:
	return state.rules.routes.pilgrims


## Vero se la religione della fazione e' quella della via.
static func same_faith(state: GameState, faction_id: String, rt: TradeRoutes.Route) -> bool:
	if rt == null or rt.pilgrimage == "":
		return false
	return (FAITHS.get(rt.pilgrimage, []) as Array).has(ReligionProcessor.faction_religion(state, faction_id))


## Fattore del flusso dei pellegrini quest'anno.
static func flow_factor(state: GameState, rt: TradeRoutes.Route) -> float:
	var c := cfg(state)
	var goal := state.province(rt.regions[-1])
	var f := c.goal_faith if goal != null and same_faith(state, goal.owner, rt) else c.goal_other
	if rt.pilgrimage == CHRISTIANS:
		if state.year >= DESTRUCTION and state.year <= DESTRUCTION_END and not (goal != null and same_faith(state, goal.owner, rt)):
			return 0.0
		if state.year == c.great_year:
			f *= c.great_factor
	return f


## Valore annuo della via (al posto delle merci dei capolinea).
static func value_of(state: GameState, rt: TradeRoutes.Route) -> float:
	return cfg(state).base_value * flow_factor(state, rt)


## Vero se la provincia ha un edificio religioso della fede della via (ospizio dei pellegrini).
static func has_hostel(state: GameState, p: ProvinceState, rt: TradeRoutes.Route) -> bool:
	var faiths: Array = FAITHS.get(rt.pilgrimage, [])
	for key in p.buildings:
		var family: BuildingType = state.buildings.get_family(str(key))
		if family == null:
			continue
		var level := family.get_level(p.level_of(str(key)))
		if level == null or level.faith <= 0.0:
			continue
		for r in family.religions:
			if faiths.has(ReligionRules.religion_key(r)):
				return true
	return false


## Quota del transito della provincia sulla via: `quota` per ospizi della stessa fede, `quota_pedaggio` per le altre fedi,
## 0 senza ospizio.
static func stage_share(state: GameState, p: ProvinceState, rt: TradeRoutes.Route) -> float:
	var c := cfg(state)
	if same_faith(state, p.owner, rt):
		return c.share if has_hostel(state, p, rt) else 0.0
	return c.toll_share


# --- passo annuale -------------------------------------------------------------------------------------------------------


## Fine anno: zelo nelle tappe della stessa fede, pieta' al capo che tiene la meta, eventi storici della Via dei Pellegrini.
static func process_year(state: GameState) -> void:
	var c := cfg(state)
	if not c.on:
		return
	for rt in TradeRoutes.routes_of(state):
		if rt.pilgrimage == "":
			continue
		for reg in rt.regions:
			var p := state.province(reg)
			if p != null and same_faith(state, p.owner, rt):
				p.zeal = clampi(p.zeal + c.zeal, 0, 100)
		var goal := state.province(rt.regions[-1])
		if goal != null and same_faith(state, goal.owner, rt) and c.piety_years > 0 and state.year % c.piety_years == 0:
			var leader := state.leader_of(goal.owner)
			if leader != null:
				leader.piety = CharacterFactory.clamp_attr(state, leader.piety + 1)
		if rt.pilgrimage == CHRISTIANS and (state.year == DESTRUCTION or state.year == c.great_year):
			_history(state, rt)


static func _history(state: GameState, rt: TradeRoutes.Route) -> void:
	var destroyed := state.year == DESTRUCTION
	var text := Lang.t("Il califfo al-Hakim fa abbattere la chiesa del Santo Sepolcro: per anni i pellegrini cristiani non partono più per Gerusalemme.") if destroyed \
		else Lang.t("Migliaia di pellegrini tedeschi, guidati da vescovi e signori, partono insieme per Gerusalemme: la Via dei Pellegrini non è mai stata così affollata, e così esposta ai predoni.")
	state.add_event(GameState.EV_PILGRIMAGE, {"fazione": "", "regione": rt.regions[-1], "rotta": rt.id,
		"titolo": Lang.t("Il Santo Sepolcro distrutto") if destroyed else Lang.t("La grande peregrinazione"), "testo": text,
		"tema": "sepolcro_distrutto" if destroyed else "grande_peregrinazione"})


## Vero se la fazione ha il favore del Papa per la protezione dei pellegrini.
static func has_papal_favor(state: GameState, faction_id: String) -> bool:
	return int(state.papal_favor.get(SimUtil.norm(faction_id), 0)) >= state.year


## Ricompensa di chi protegge i pellegrini della propria fede (patto di caccia riuscito o scorta compiuta sulla via):
## i cattolici hanno il favore del Papa per `favore_papa_anni` anni (niente nuovi ammonimenti; se scomunicati, la scomunica
## e' revocata), ortodossi e musulmani +1 influenza al capo. Restituisce la riga da mostrare ("" se nulla).
static func protector_reward(state: GameState, faction_id: String, rt: TradeRoutes.Route) -> String:
	if rt == null or not same_faith(state, faction_id, rt):
		return ""
	var fid := SimUtil.norm(faction_id)
	if ReligionProcessor.faction_religion(state, fid) == ProvinceState.CATHOLIC:
		state.papal_favor[fid] = state.year + cfg(state).favor_years
		if PapacyProcessor.lift_excommunication(state, fid, "protezione_dei_pellegrini"):
			return Lang.t("Il Papa perdona chi protegge i pellegrini: la scomunica è revocata.")
		return Lang.t("Il Papa accorda il suo favore fino al %d.") % (state.year + cfg(state).favor_years)
	var leader := state.leader_of(fid)
	if leader == null:
		return ""
	leader.influence = CharacterFactory.clamp_attr(state, leader.influence + 1)
	return Lang.t("La protezione dei pellegrini accresce il prestigio di %s: +1 influenza.") % leader.full_name()


## Righe in piu' per un patto di caccia riuscito su una via di pellegrinaggio della propria fede: +1 pieta' al capo.
static func hunt_blessing(state: GameState, faction_id: String, rt: TradeRoutes.Route) -> String:
	if rt == null or not same_faith(state, faction_id, rt):
		return ""
	var leader := state.leader_of(faction_id)
	if leader == null:
		return ""
	leader.piety = CharacterFactory.clamp_attr(state, leader.piety + 1)
	return Lang.t("I pellegrini benedicono %s: +1 pietà.") % leader.full_name()
