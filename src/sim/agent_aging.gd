class_name AgentAging
extends RefCounted
## Vecchiaia degli agenti (richiesta di Federico del 13/12/2026, ADR-214: «ma gli agenti muoiono per eta' avanzata?» -
## «ok procedi»). L'originale non ha messaggi di vecchiaia per gli agenti (Events.txt: solo generali ed eredi) e non da'
## numeri: regola PROVVISORIA come quella dei generali, parametri in agenti.cfg [vecchiaia].
##
## Eta' = anno - `AgentState.birth_year`. Gli emissari dello startpos hanno l'anno di nascita della MakeUnit; gli altri
## agenti (e quelli dei salvataggi di prima, nati «all'arruolamento») ricevono un'eta' fra `eta_arruolamento_min` e
## `eta_arruolamento_max`, scelta con l'id (nessun sorteggio). Dalla soglia (`soglia` + 0..`scarto` anni, con l'id) ogni
## fine anno muore con probabilita' (eta' - soglia + k) / divisore. Chi muore lascia l'eventuale carica di corte
## (EV_OFFICE_CHANGED «perso») e l'evento EV_AGENT_OLD_AGE. Le principesse invecchiano con il loro personaggio; crociate e
## jihad non sono persone.


## Vero per gli agenti che invecchiano da se' (non le principesse legate a un personaggio, non crociate e jihad).
static func ages(a: AgentState) -> bool:
	if a == null or a.character_id != 0:
		return false
	return a.type_name != AgentState.CRUSADE and a.type_name != AgentState.JIHAD and a.type_name != AgentState.PRINCESS


## Eta' all'arruolamento (o alla partenza), deterministica con l'id e la fazione.
static func start_age(state: GameState, a: AgentState) -> int:
	var ar := state.rules.agents
	var span := maxi(0, ar.recruit_age_max - ar.recruit_age_min)
	return ar.recruit_age_min + posmod(a.id * 7919 + a.faction.hash(), span + 1)


## Assegna un anno di nascita plausibile a chi non ne ha uno (eta' fuori da `eta_minima`..100 anni).
static func ensure_birth(state: GameState, a: AgentState) -> void:
	if not ages(a):
		return
	var age := state.year - a.birth_year
	if a.birth_year <= 0 or age < state.rules.agents.min_plausible_age or age > 100 + (state.rules.agents.auror_extra_years if Scenario.auror and a.faction == AurorUnits.faction() else 0):
		a.birth_year = state.year - start_age(state, a)


static func ensure_all(state: GameState) -> void:
	for a in state.agents:
		ensure_birth(state, a)


## Eta' dell'agente in `at_year` (l'anno corrente se 0); -1 per chi non invecchia da se'.
static func age_of(state: GameState, a: AgentState, at_year: int = 0) -> int:
	if not ages(a) or a.birth_year <= 0:
		return -1
	return (at_year if at_year > 0 else state.year) - a.birth_year


## Soglia di vecchiaia dell'agente: `soglia` + 0..`scarto` anni, con l'id.
static func threshold(state: GameState, a: AgentState) -> int:
	var ar := state.rules.agents
	var extra := ar.auror_extra_years if Scenario.auror and a.faction == AurorUnits.faction() else 0   # Auror longevi
	return ar.old_age + extra + posmod(a.id * 31 + 7, maxi(0, ar.old_age_spread) + 1)


## Probabilita' di morire di vecchiaia nell'anno in cui ha `age` anni.
static func death_chance(state: GameState, a: AgentState, age: int) -> float:
	var ar := state.rules.agents
	var over := age - threshold(state, a)
	if over < 0 or ar.old_age_divisor <= 0.0:
		return 0.0
	return clampf((float(over) + ar.old_age_k) / ar.old_age_divisor, 0.0, 1.0)


## Fine anno (AgentProcessor.sync_year): gli agenti oltre la soglia possono morire di vecchiaia, in ordine di id. Il
## sorteggio avviene solo per chi ha raggiunto la soglia.
static func process(state: GameState) -> void:
	var new_year := state.year + 1
	var dead: Array[AgentState] = []
	for a in state.agents:
		ensure_birth(state, a)
		var age := age_of(state, a, new_year)
		if age < 0 or age < threshold(state, a):
			continue
		if state.rng.randf() < death_chance(state, a, age):
			dead.append(a)
	for a in dead:
		var age := age_of(state, a, new_year)
		if a.office != "":
			OfficeHolders.release(state, a.faction, a.office, "perso")
		var who := ("%s %s" % [CampaignUiAgents.agent_label(a), a.name]).strip_edges()
		state.add_event(GameState.EV_AGENT_OLD_AGE, {
			"fazione": a.faction,
			"regione": a.region,
			"agente": a.id,
			"tipo_agente": a.type_name,
			"nome": who,
			"eta": age,
			"testo": Lang.t("%s di %s muore di vecchiaia a %d anni.") % [who, SimUtil.faction_label(a.faction), age],
		})
		AgentProcessor.remove_agent(state, a, "vecchiaia")
