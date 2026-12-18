class_name CombatRoles
extends RefCounted
## Ruoli in combattimento nella risoluzione automatica (richiesta di Federico del 18/12/2026, ADR-234). PROVVISORIA come
## tutta la formula degli scontri; parametri in data/regole/scontri.cfg [ruoli] (Config, letta da CombatRules.load_file).
## Con `attiva = false` (o con Rules.new() dei mondi di prova) le forze sono quelle di sempre (Combat.side_strength).
##
##   urto       la cavalleria in campo e nelle sortite vale x (1 + urto_base + urto_carica x carica), meno la parte tolta
##              dalle lance nemiche (quota di pile nemiche con classe SPEAR x lance_contro_urto, al massimo
##              lance_tetto della parte in piu'); negli assalti vale x cavalleria_assalto (come sulla tavola)
##   tiro       prima della mischia tiratori (classe MISSILE o un proiettile) e macchine colpiscono: uccisi = uomini x
##              tiro_per_uomo (macchine: tiro_macchine) x moltiplicatore del proiettile x (1 + peso del valore x valore);
##              negli assalti chi difende tira dalle mura (x tiro_dalle_mura), chi assalta x tiro_assalto. La quota uccisa
##              (al massimo tiro_massimo) toglie forza nella mischia e si somma alle perdite di quella parte, anche se vince
##   paura      ogni pila di macchine d'assedio toglie al nemico paura_campo (in campo e nelle sortite) o paura_assalto
##              (assalto) della forza, x paura_polvere per i pezzi a polvere da sparo, al massimo paura_massima;
##              le macchine di chi assalta aprono anche brecce: la parte del moltiplicatore del castello oltre 1 cala di
##              breccia per pila, al massimo breccia_massima
##
## Nessun numero casuale: l'ordine dei sorteggi della battaglia resta quello di Combat.resolve.
## Taratura (18/12/2026): i valori seguono la tavola di guerra (tests/bench/taratura_ruoli.gd, 400 battaglie in campo e 400
## assalti giocate sulla tavola): con questi la risoluzione automatica resta allineata alla tavola come prima dei ruoli.

const ROLE_INFANTRY := "fanteria"
const ROLE_MISSILE := "tiro"
const ROLE_CAVALRY := "cavalleria"
const ROLE_ENGINE := "macchine"
const ROLES := [ROLE_INFANTRY, ROLE_MISSILE, ROLE_CAVALRY, ROLE_ENGINE]


class Config:
	var on := false
	var shock_base := 0.25
	var shock_charge := 0.15
	var spear_counter := 1.0
	var spear_cap := 0.5
	var cavalry_assault := 1.0
	var volley_per_man := 0.15
	var engine_per_man := 2.0
	var volley_max := 0.2
	var volley_walls := 2.0
	var volley_assault := 0.25
	var projectiles := {"LONG": 1.3, "XBOW": 1.2, "ARBALEST": 1.3, "ARQB": 1.3, "HGUN": 1.4, "JAV": 0.7, "DART": 0.7,
		"NINJ": 0.7, "HEAVY_SPEAR": 0.6}
	var fear_field := 0.04
	var fear_assault := 0.04
	var fear_max := 0.25
	var gunpowder := PackedStringArray(["BOMBARDIER", "CULVERIN", "DEMI_CANNON", "DEMI_CULVERIN", "MORTAR", "ORGAN_GUN",
		"SERPENTINE", "SIEGE_CANNON"])
	var gunpowder_fear := 1.5
	var breach := 0.06
	var breach_max := 0.5

	static func parse(cfg: ConfigFile) -> Config:
		var c := Config.new()
		const S := "ruoli"
		var on: Variant = cfg.get_value(S, "attiva", c.on)
		if typeof(on) == TYPE_BOOL:
			c.on = on
		c.shock_base = float(cfg.get_value(S, "urto_base", c.shock_base))
		c.shock_charge = float(cfg.get_value(S, "urto_carica", c.shock_charge))
		c.spear_counter = float(cfg.get_value(S, "lance_contro_urto", c.spear_counter))
		c.spear_cap = float(cfg.get_value(S, "lance_tetto", c.spear_cap))
		c.cavalry_assault = float(cfg.get_value(S, "cavalleria_assalto", c.cavalry_assault))
		c.volley_per_man = float(cfg.get_value(S, "tiro_per_uomo", c.volley_per_man))
		c.engine_per_man = float(cfg.get_value(S, "tiro_macchine", c.engine_per_man))
		c.volley_max = float(cfg.get_value(S, "tiro_massimo", c.volley_max))
		c.volley_walls = float(cfg.get_value(S, "tiro_dalle_mura", c.volley_walls))
		c.volley_assault = float(cfg.get_value(S, "tiro_assalto", c.volley_assault))
		var pr: Variant = cfg.get_value(S, "proiettili", null) if cfg.has_section_key(S, "proiettili") else null
		if typeof(pr) == TYPE_DICTIONARY:
			c.projectiles = {}
			for k in pr:
				c.projectiles[str(k).strip_edges().to_upper()] = float(pr[k])
		c.fear_field = float(cfg.get_value(S, "paura_campo", c.fear_field))
		c.fear_assault = float(cfg.get_value(S, "paura_assalto", c.fear_assault))
		c.fear_max = float(cfg.get_value(S, "paura_massima", c.fear_max))
		var gp: Variant = cfg.get_value(S, "polvere", null) if cfg.has_section_key(S, "polvere") else null
		if typeof(gp) == TYPE_ARRAY or typeof(gp) == TYPE_PACKED_STRING_ARRAY:
			c.gunpowder = PackedStringArray()
			for k in gp:
				c.gunpowder.append(str(k).strip_edges().to_upper())
		c.gunpowder_fear = float(cfg.get_value(S, "paura_polvere", c.gunpowder_fear))
		c.breach = float(cfg.get_value(S, "breccia", c.breach))
		c.breach_max = float(cfg.get_value(S, "breccia_massima", c.breach_max))
		return c


## Ruolo di un'unita' di terra: macchine (ARTILLERY), cavalleria (anche gli arcieri a cavallo), tiro (fanti che tirano),
## fanteria. "" per navi e agenti.
static func role_of(unit: UnitType) -> String:
	if unit == null or unit.is_ship() or not unit.is_military():
		return ""
	if unit.is_artillery():
		return ROLE_ENGINE
	if unit.is_cavalry():
		return ROLE_CAVALRY
	if FactionTraits.is_missile(unit):
		return ROLE_MISSILE
	return ROLE_INFANTRY


static func _projectile_factor(c: Config, unit: UnitType) -> float:
	return float(c.projectiles.get(unit.projectile.strip_edges().to_upper(), 1.0))


static func _is_gunpowder(c: Config, unit: UnitType) -> bool:
	return c.gunpowder.has(unit.projectile.strip_edges().to_upper())


static func _is_spear(unit: UnitType) -> bool:
	for k in unit.unit_classes:
		if str(k).strip_edges().to_upper() == "SPEAR":
			return true
	return false


## Moltiplicatore dell'urto di una pila di cavalleria contro un nemico con `spear_share` di pile di lance (campo e sortita).
static func shock_factor(c: Config, unit: UnitType, spear_share: float) -> float:
	var extra := maxf(0.0, c.shock_base + c.shock_charge * float(unit.charge_bonus))
	extra *= 1.0 - minf(c.spear_cap, spear_share * c.spear_counter)
	return 1.0 + extra


## Uomini che una pila uccide prima della mischia (0 se non tira).
static func volley_kills(state: GameState, c: Config, stack: UnitStack) -> float:
	var unit: UnitType = state.units.get_unit(stack.unit_id) if state.units != null else null
	if unit == null or stack.men <= 0:
		return 0.0
	var rate := 0.0
	if unit.is_artillery():
		rate = c.engine_per_man
	elif FactionTraits.is_missile(unit):
		rate = c.volley_per_man
	else:
		return 0.0
	return float(stack.men) * rate * _projectile_factor(c, unit) * (1.0 + state.rules.combat.valour_weight * float(stack.value))


## Forze della battaglia con i ruoli: {"attaccante", "difensore_base", "moltiplicatore", "difensore", "tiro_attaccante",
## "tiro_difensore" (quote di uomini uccise prima della mischia a quella parte), "paura_attaccante", "paura_difensore"}.
## `defender_mult` e' quello di Combat.defender_multiplier (castello compreso); negli assalti le brecce lo riducono.
static func forces(state: GameState, attackers: Array[Army], defenders: Array[Army], kind: String, defender_mult: float) -> Dictionary:
	var c: Config = state.rules.combat.roles
	var out := {"attaccante": Combat.side_strength(state, attackers), "difensore_base": Combat.side_strength(state, defenders),
		"moltiplicatore": defender_mult, "tiro_attaccante": 0.0, "tiro_difensore": 0.0, "paura_attaccante": 0.0, "paura_difensore": 0.0}
	if c == null or not c.on or kind == BattleResult.KIND_NAVAL or state.units == null:
		out["difensore"] = float(out["difensore_base"]) * defender_mult
		return out
	var assault := kind == BattleResult.KIND_ASSAULT
	var a_spears := _spear_share(state, attackers)
	var d_spears := _spear_share(state, defenders)
	var a := _side(state, c, attackers, assault, d_spears)
	var d := _side(state, c, defenders, assault, a_spears)
	var a_men := maxf(1.0, float(Combat.men_of(attackers)))
	var d_men := maxf(1.0, float(Combat.men_of(defenders)))
	var a_shoot := float(a["uccisi"]) * (c.volley_assault if assault else 1.0)
	var d_shoot := float(d["uccisi"]) * (c.volley_walls if assault else 1.0)
	var hit_d := minf(c.volley_max, a_shoot / d_men)
	var hit_a := minf(c.volley_max, d_shoot / a_men)
	var fear_step := c.fear_assault if assault else c.fear_field
	var fear_d := minf(c.fear_max, float(a["macchine"]) * fear_step)
	# chi difende le mura non spaventa con le macchine dell'assalto: le sue fanno paura come in campo
	var fear_a := minf(c.fear_max, float(d["macchine"]) * c.fear_field)
	var mult := defender_mult
	if assault and mult > 1.0:
		var breach := minf(c.breach_max, float(a["pile_macchine"]) * c.breach)
		mult = 1.0 + (mult - 1.0) * (1.0 - breach)
	var a_str := float(a["forza"]) * (1.0 - hit_a) * (1.0 - fear_a)
	var d_base := float(d["forza"]) * (1.0 - hit_d) * (1.0 - fear_d)
	out["attaccante"] = a_str
	out["difensore_base"] = d_base
	out["moltiplicatore"] = mult
	out["difensore"] = d_base * mult
	out["tiro_attaccante"] = hit_a
	out["tiro_difensore"] = hit_d
	out["paura_attaccante"] = fear_a
	out["paura_difensore"] = fear_d
	return out


## Una parte: forza con l'urto, uomini uccisi dal suo tiro, macchine (pile pesate con la polvere) e pile di macchine.
static func _side(state: GameState, c: Config, armies: Array[Army], assault: bool, enemy_spears: float) -> Dictionary:
	var traits := state.rules.traits
	var total := 0.0
	var kills := 0.0
	var engines := 0.0
	var engine_stacks := 0
	for army in armies:
		var stars := 1.0 + state.rules.combat.star_weight * float(Combat.command_stars(state, army))
		for s in army.stacks:
			var unit: UnitType = state.units.get_unit(s.unit_id)
			var f := traits.strength_factor(army.faction, unit) if unit != null else 1.0
			var value := Combat.stack_strength(state, s) * f
			if unit != null and unit.is_cavalry():
				value *= c.cavalry_assault if assault else shock_factor(c, unit, enemy_spears)
			total += value * stars
			kills += volley_kills(state, c, s)
			if unit != null and unit.is_artillery() and s.men > 0:
				engine_stacks += 1
				engines += c.gunpowder_fear if _is_gunpowder(c, unit) else 1.0
	return {"forza": total, "uccisi": kills, "macchine": engines, "pile_macchine": engine_stacks}


## Quota delle pile di terra della parte che sono lance (classe SPEAR).
static func _spear_share(state: GameState, armies: Array[Army]) -> float:
	var n := 0
	var spears := 0
	for army in armies:
		for s in army.stacks:
			var unit: UnitType = state.units.get_unit(s.unit_id)
			if unit == null or unit.is_ship():
				continue
			n += 1
			if _is_spear(unit):
				spears += 1
	return 0.0 if n == 0 else float(spears) / float(n)


## Valore di una pila piena per il reclutamento dell'IA, come conterebbe in una battaglia campale media: forza (tratti
## compresi) con l'urto contro un nemico senza lance in quota `lance_ia`, piu' il tiro tradotto in forza (uccisi x forza per
## uomo di un fante medio, `fante_medio`), piu' la paura di una pila di macchine su un esercito avversario tipico
## (`esercito_tipico`). Con i ruoli spenti e' la forza della pila piena.
static func recruit_value(state: GameState, faction_id: String, unit: UnitType, typical_enemy := 1500.0, spear_share := 0.3,
		man_strength := 1.2) -> float:
	var stack := UnitStack.new(unit.id, unit.men, 0)
	var base := Combat.stack_strength(state, stack) * state.rules.traits.strength_factor(faction_id, unit)
	var c: Config = state.rules.combat.roles
	if c == null or not c.on:
		return base
	if unit.is_cavalry():
		base *= shock_factor(c, unit, spear_share)
	base += volley_kills(state, c, stack) * man_strength * 2.0   # chi muore non combatte e la sua forza manca al nemico
	if unit.is_artillery():
		base += typical_enemy * c.fear_field * (c.gunpowder_fear if _is_gunpowder(c, unit) else 1.0)
	return base
