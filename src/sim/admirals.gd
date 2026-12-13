class_name Admirals
extends RefCounted
## Ammiragli al comando delle flotte (richiesta di Federico del 2026-11-13, ADR-056). Dall'originale (Loc/Italian/ToolTip.txt,
## Events.txt, names.txt): ogni flotta «la comanda un ammiraglio»; «gli ammiragli salgono di rango vincendo le battaglie» e
## «aumentano la capacita' di combattimento della flotta: piu' alto e' il rango, maggiore l'incremento»; la scheda mostra le
## battaglie navali vinte e perse e il nome si legge «Ammiraglio X con N navi».
##
## Nel remake l'ammiraglio e' un dato della flotta (`Army.admiral`, salvato come «ammiraglio»), non un personaggio della
## dinastia: {"nome", "stelle", "vinte", "perse"}. Nasce con la flotta (`GameState.create_army`) a `stelle_iniziali`; ogni
## `vittorie_per_stella` battaglie navali vinte guadagna una stella, fino a `stelle_max` (regola deterministica, PROVVISORIA:
## l'originale non dice quante vittorie servono). Le stelle valgono come quelle di comando di un generale (`Combat.command_stars`,
## stesso peso `star_weight` di scontri.cfg). Unendo due flotte resta l'ammiraglio migliore. Gli ammiragli delle fazioni con
## `ammiragli_al_massimo` (auror.cfg: gli Auror) hanno sempre `stelle_max`. Parametri in scontri.cfg [ammiragli].


## Ammiraglio nuovo per la flotta `army`: nome dalla lista della fazione (scelto con l'id, nessun sorteggio), stelle iniziali
## o il massimo per le fazioni con `ammiragli_al_massimo`.
static func new_admiral(state: GameState, army: Army, generation: int = 0) -> Dictionary:
	var stars := 0
	if state.rules != null:
		stars = maxi(state.rules.combat.admiral_start_stars, floor_of(state, army.faction))
	var d := {"nome": admiral_name(state, army, generation), "stelle": stars, "vinte": 0, "perse": 0}
	if generation > 0:
		d["generazione"] = generation
	if state.rules != null:
		d["nascita"] = state.year - start_age(state, army, generation)   # ADR-216: gli ammiragli invecchiano
	return d


## Nome dell'ammiraglio: un nome e un cognome delle liste della fazione, scelti con l'id della flotta e, per i successori,
## con la generazione (il successore non si chiama come chi l'ha preceduto).
static func admiral_name(state: GameState, army: Army, generation: int = 0) -> String:
	var forenames := CharacterFactory.forenames_of(state, army.faction)
	var surnames := CharacterFactory.surnames_of(state, army.faction)
	var name := forenames[posmod(army.id * 7 + 3 + generation * 13, forenames.size())] if not forenames.is_empty() else Lang.t("Senza nome")
	if not surnames.is_empty():
		name += " " + surnames[posmod(army.id * 11 + 5 + generation * 17, surnames.size())]
	return name


# --- vecchiaia (ADR-216, richiesta di Federico del 13/12/2026: «anche gli ammiragli come i generali invecchino e poi
# vengano sostituiti») -------------------------------------------------------------------------------------------------
# Stesse regole degli agenti (agenti.cfg [vecchiaia], PROVVISORIE): eta' iniziale fra eta_arruolamento_min e max, soglia
# + scarto (+ anni_in_piu_auror per gli Auror), probabilita' annua (eta' - soglia + k) / divisore. Alla morte la flotta
# riceve subito un nuovo ammiraglio (stelle iniziali, nessuna battaglia) e l'eventuale carica di corte resta vacante.


## Eta' iniziale dell'ammiraglio, deterministica con la flotta e la generazione.
static func start_age(state: GameState, army: Army, generation: int = 0) -> int:
	var ar := state.rules.agents
	var span := maxi(0, ar.recruit_age_max - ar.recruit_age_min)
	return ar.recruit_age_min + 5 + posmod(army.id * 104729 + generation * 31 + army.faction.hash(), span + 1)


## Eta' dell'ammiraglio in `at_year` (l'anno corrente se 0); -1 senza ammiraglio.
static func age_of(state: GameState, army: Army, at_year: int = 0) -> int:
	if army == null or not army.is_fleet or army.admiral.is_empty() or not army.admiral.has("nascita"):
		return -1
	return (at_year if at_year > 0 else state.year) - int(army.admiral["nascita"])


static func threshold(state: GameState, army: Army) -> int:
	var ar := state.rules.agents
	var extra := ar.auror_extra_years if Scenario.auror and army.faction == AurorUnits.faction() else 0
	return ar.old_age + extra + posmod(army.id * 37 + int(army.admiral.get("generazione", 0)) * 5, maxi(0, ar.old_age_spread) + 1)


## Fine anno: gli ammiragli oltre la soglia possono morire di vecchiaia e la flotta riceve un successore. Il sorteggio
## avviene solo per chi ha raggiunto la soglia.
static func old_age(state: GameState) -> void:
	if state.rules != null and not state.rules.combat.admirals_on:
		return
	var new_year := state.year + 1
	var ar := state.rules.agents
	for f in state.armies:
		if not f.is_fleet or f.admiral.is_empty():
			continue
		if not f.admiral.has("nascita"):
			f.admiral["nascita"] = state.year - start_age(state, f, int(f.admiral.get("generazione", 0)))
		var age := age_of(state, f, new_year)
		var over := age - threshold(state, f)
		if over < 0 or ar.old_age_divisor <= 0.0:
			continue
		if state.rng.randf() >= clampf((float(over) + ar.old_age_k) / ar.old_age_divisor, 0.0, 1.0):
			continue
		var office := str(f.admiral.get("carica", ""))
		if office != "":
			OfficeHolders.release(state, f.faction, office, "perso")
		var old_name := str(f.admiral.get("nome", ""))
		var generation := int(f.admiral.get("generazione", 0)) + 1
		f.admiral = new_admiral(state, f, generation)
		var who := Lang.t("Ammiraglio %s") % old_name
		state.add_event(GameState.EV_AGENT_OLD_AGE, {
			"fazione": f.faction,
			"regione": f.region,
			"esercito": f.id,
			"nome": who,
			"eta": age,
			"successore": str(f.admiral.get("nome", "")),
			"testo": Lang.t("%s di %s muore di vecchiaia a %d anni: la flotta passa all'ammiraglio %s.") % [who, SimUtil.faction_label(f.faction), age, str(f.admiral.get("nome", ""))],
		})


## Stelle minime della fazione: `stelle_max` per le fazioni di `ammiragli_al_massimo`, altrimenti 0.
static func floor_of(state: GameState, faction_id: String) -> int:
	if state.rules == null:
		return 0
	return state.rules.combat.admiral_max_stars if state.rules.max_admiral_factions.has(SimUtil.norm(faction_id)) else 0


## Stelle dell'ammiraglio della flotta, entro il massimo e mai sotto il minimo della fazione; -1 se la flotta non ne ha.
static func stars(state: GameState, army: Army) -> int:
	if army == null or not army.is_fleet or army.admiral.is_empty():
		return -1
	var top := state.rules.combat.admiral_max_stars if state.rules != null else 10
	var own := maxi(int(army.admiral.get("stelle", 0)), floor_of(state, army.faction))
	return clampi(own + OfficeHolders.admiral_bonus(state, army), 0, top)   # ADR-213: stelle della carica di corte


## Ogni flotta senza ammiraglio ne riceve uno, e gli Auror tornano al massimo (partita nuova, salvataggi di prima, fine anno).
static func ensure(state: GameState) -> void:
	if state.rules != null and not state.rules.combat.admirals_on:
		return
	for a in state.armies:
		if not a.is_fleet:
			continue
		if a.admiral.is_empty():
			a.admiral = new_admiral(state, a)
		else:
			var minimum := floor_of(state, a.faction)
			if int(a.admiral.get("stelle", 0)) < minimum:
				a.admiral["stelle"] = minimum


## Dopo uno scontro navale: le flotte vincitrici contano una vittoria e ogni `vittorie_per_stella` vittorie salgono di una
## stella; le perdenti contano una sconfitta. Restituisce gli ammiragli promossi: [{"esercito", "nome", "stelle"}].
static func after_battle(state: GameState, winners: Array[Army], losers: Array[Army]) -> Array[Dictionary]:
	var promoted: Array[Dictionary] = []
	var c := state.rules.combat
	for a in winners:
		if not a.is_fleet or a.admiral.is_empty():
			continue
		var won := int(a.admiral.get("vinte", 0)) + 1
		a.admiral["vinte"] = won
		var before := int(a.admiral.get("stelle", 0))
		if c.admiral_wins_per_star > 0 and won % c.admiral_wins_per_star == 0 and before < c.admiral_max_stars:
			a.admiral["stelle"] = before + 1
			promoted.append({"esercito": a.id, "nome": str(a.admiral.get("nome", "")), "stelle": before + 1})
	for a in losers:
		if a.is_fleet and not a.admiral.is_empty() and state.armies.has(a):
			a.admiral["perse"] = int(a.admiral.get("perse", 0)) + 1
	return promoted


## Nave dell'ammiraglio (richiesta di Federico del 2026-11-14, ADR-062): la nave piu' forte della flotta (attacco navale,
## prod col. 32, lo stesso di Combat.stack_strength), a parita' la piu' costosa, poi la prima; -1 se la flotta non ha
## ammiraglio. Non solo il costo: la caracca degli Auror costa 300 ma e' la nave migliore. Si ricava ogni volta (nessun dato salvato): se quella nave affonda o viene
## separata, l'ammiraglio passa alla migliore che resta, come il comandante tra le pile di un esercito.
static func flagship(state: GameState, army: Army) -> int:
	if stars(state, army) < 0 or army.stacks.is_empty():
		return -1
	var best := 0
	var best_score := Vector2i(-1, -1)
	for i in army.stacks.size():
		var unit := state.units.get_unit(army.stacks[i].unit_id) if state.units != null else null
		var score := Vector2i(unit.ship_attack, unit.cost) if unit != null else Vector2i.ZERO
		if score > best_score:
			best = i
			best_score = score
	return best


## Unione di due flotte: `target` tiene l'ammiraglio migliore (piu' stelle, a parita' piu' vittorie) tra il suo e quello di
## `source`.
static func merge_into(source: Army, target: Army) -> void:
	if not source.is_fleet or not target.is_fleet or source.admiral.is_empty():
		return
	# ADR-213: l'ammiraglio con una carica di corte resta al comando (la carica non si perde unendo le flotte)
	if str(target.admiral.get("carica", "")) != "":
		return
	if target.admiral.is_empty() or str(source.admiral.get("carica", "")) != "" or _better(source.admiral, target.admiral):
		target.admiral = source.admiral.duplicate()


static func _better(a: Dictionary, b: Dictionary) -> bool:
	if int(a.get("stelle", 0)) != int(b.get("stelle", 0)):
		return int(a.get("stelle", 0)) > int(b.get("stelle", 0))
	return int(a.get("vinte", 0)) > int(b.get("vinte", 0))
