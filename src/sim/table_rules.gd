class_name TableRules
extends RefCounted
## Regole della tavola di guerra (ADR-177) da data/regole/tavola.cfg. I valori predefiniti sono uguali al file.

const PATH := "res://data/regole/tavola.cfg"
const POLICY_ALWAYS := "sempre"
const POLICY_BIG := "grandi"
const POLICY_NEVER := "mai"
const POLICIES := [POLICY_ALWAYS, POLICY_BIG, POLICY_NEVER]

var default_policy := POLICY_ALWAYS
var big_men := 1500
var naval := false
# [tattica] (vedi tavola.cfg)
var columns: Array[int] = [9, 11, 13]
var rows := 3
var luck := 1.0
var luck_cap := 3.0
var volleys := 2
var shot_rate := 0.04
var melee_rate := 0.1
var melee_rounds := 10
var flank := 1.5
var charge_per_point := 0.06
var spear_vs_cavalry := 1.5
var charge_vs_spear := 0.5
var cavalry_vs_missile := 1.5
var hill := 0.8
var hindered_cavalry := 0.8
var shot_in_wood := 0.5
var ford := 1.2
var unit_rout := 0.3
var side_rout := 0.5
var pursuit := 0.2
var pursuit_per_cavalry := 0.03
var pursuit_max := 0.5
var retreat_shot := 0.05
var retreat_charge := 0.08
var retreat_melee := 0.10
var retreat_late := 0.15
var retreat_per_cavalry := 0.02
var retreat_max := 0.25
var siege_artillery := 2.0
var siege_cavalry := 0.5
var siege_extra_years := 1
var siege_ladders := 0.8        ## fanti dell'assediante con le scale (preparazione dell'assalto)
var siege_no_ladders := 0.5     ## fanti dell'assediante senza scale
var siege_ram := 1.3            ## contro chi difende la porta, con l'ariete
var siege_mine := 1.5           ## nel tratto della mina
var order_base := 1              ## ordini per passo del comandante supremo, piu' uno ogni `order_stars` stelle
var order_stars := 4
var order_advance_deal := 1.15     ## «Avanza»: colpi dati e subiti dall'ala
var order_advance_take := 1.10
var order_withdraw_deal := 0.70    ## «Ripiega»
var order_withdraw_take := 0.75
var order_flank := 1.30            ## «Aggira»: la cavalleria dell'ala colpisce di fianco
var order_support_take := 0.85     ## «Rinforza» (centro): danni subiti dalla prima linea
var ai_retreat_hold := 0.70        ## l'IA valuta la ritirata sotto questa quota della forza iniziale
var ai_retreat_chance := 0.25      ## e la suona se la vittoria stimata scende sotto questa probabilita'
var ai_retreat_samples := 12
var siege_wall_scale := 0.82    ## forza del difensore sulla tavola d'assalto (pari con l'automatico, vedi TacticalBattle.set_siege)

static var _cached: TableRules = null


static func load_default() -> TableRules:
	if _cached == null:
		_cached = from_file(PATH)
	return _cached


static func from_file(path: String) -> TableRules:
	var r := TableRules.new()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return r
	var p := str(cfg.get_value("scelta", "predefinita", r.default_policy))
	if POLICIES.has(p):
		r.default_policy = p
	r.big_men = int(cfg.get_value("scelta", "soglia_uomini", r.big_men))
	r.naval = bool(cfg.get_value("scelta", "navali", r.naval))
	var cols: Variant = cfg.get_value("tattica", "colonne", r.columns)
	if cols is Array and not (cols as Array).is_empty():
		r.columns.clear()
		for v in cols:
			r.columns.append(int(v))
	r.rows = int(cfg.get_value("tattica", "file", r.rows))
	r.luck = float(cfg.get_value("tattica", "fortuna", r.luck))
	r.luck_cap = float(cfg.get_value("tattica", "limite_fortuna", r.luck_cap))
	r.volleys = int(cfg.get_value("tattica", "salve", r.volleys))
	r.shot_rate = float(cfg.get_value("tattica", "ritmo_tiro", r.shot_rate))
	r.melee_rate = float(cfg.get_value("tattica", "ritmo_mischia", r.melee_rate))
	r.melee_rounds = int(cfg.get_value("tattica", "turni_mischia", r.melee_rounds))
	r.flank = float(cfg.get_value("tattica", "fianco", r.flank))
	r.charge_per_point = float(cfg.get_value("tattica", "carica_per_punto", r.charge_per_point))
	r.spear_vs_cavalry = float(cfg.get_value("tattica", "lance_contro_cavalleria", r.spear_vs_cavalry))
	r.charge_vs_spear = float(cfg.get_value("tattica", "carica_contro_lance", r.charge_vs_spear))
	r.cavalry_vs_missile = float(cfg.get_value("tattica", "cavalleria_contro_tiratori", r.cavalry_vs_missile))
	r.hill = float(cfg.get_value("tattica", "collina", r.hill))
	r.hindered_cavalry = float(cfg.get_value("tattica", "cavalleria_impacciata", r.hindered_cavalry))
	r.shot_in_wood = float(cfg.get_value("tattica", "tiro_nel_bosco", r.shot_in_wood))
	r.ford = float(cfg.get_value("tattica", "guado", r.ford))
	r.unit_rout = float(cfg.get_value("tattica", "rotta_unita", r.unit_rout))
	r.side_rout = float(cfg.get_value("tattica", "rotta_parte", r.side_rout))
	r.pursuit = float(cfg.get_value("tattica", "inseguimento", r.pursuit))
	r.pursuit_per_cavalry = float(cfg.get_value("tattica", "inseguimento_cavalleria", r.pursuit_per_cavalry))
	r.pursuit_max = float(cfg.get_value("tattica", "inseguimento_max", r.pursuit_max))
	r.retreat_shot = float(cfg.get_value("tattica", "ritirata_tiro", r.retreat_shot))
	r.retreat_charge = float(cfg.get_value("tattica", "ritirata_carica", r.retreat_charge))
	r.retreat_melee = float(cfg.get_value("tattica", "ritirata_mischia", r.retreat_melee))
	r.retreat_late = float(cfg.get_value("tattica", "ritirata_tardi", r.retreat_late))
	r.retreat_per_cavalry = float(cfg.get_value("tattica", "ritirata_cavalleria", r.retreat_per_cavalry))
	r.retreat_max = float(cfg.get_value("tattica", "ritirata_max", r.retreat_max))
	r.siege_artillery = float(cfg.get_value("tattica", "macchine_contro_mura", r.siege_artillery))
	r.siege_cavalry = float(cfg.get_value("tattica", "cavalleria_contro_mura", r.siege_cavalry))
	r.siege_extra_years = int(cfg.get_value("tattica", "anni_assalto_interrotto", r.siege_extra_years))
	r.siege_ladders = float(cfg.get_value("tattica", "scale", r.siege_ladders))
	r.siege_no_ladders = float(cfg.get_value("tattica", "senza_scale", r.siege_no_ladders))
	r.siege_ram = float(cfg.get_value("tattica", "ariete", r.siege_ram))
	r.siege_mine = float(cfg.get_value("tattica", "mina", r.siege_mine))
	r.siege_wall_scale = float(cfg.get_value("tattica", "difensore_in_assalto", r.siege_wall_scale))
	r.order_base = int(cfg.get_value("ordini", "ordini_base", r.order_base))
	r.order_stars = maxi(1, int(cfg.get_value("ordini", "stelle_per_ordine", r.order_stars)))
	r.order_advance_deal = float(cfg.get_value("ordini", "avanza_colpi", r.order_advance_deal))
	r.order_advance_take = float(cfg.get_value("ordini", "avanza_subiti", r.order_advance_take))
	r.order_withdraw_deal = float(cfg.get_value("ordini", "ripiega_colpi", r.order_withdraw_deal))
	r.order_withdraw_take = float(cfg.get_value("ordini", "ripiega_subiti", r.order_withdraw_take))
	r.order_flank = float(cfg.get_value("ordini", "aggira", r.order_flank))
	r.order_support_take = float(cfg.get_value("ordini", "rinforza_subiti", r.order_support_take))
	r.ai_retreat_hold = float(cfg.get_value("ordini", "ia_ritirata_tenuta", r.ai_retreat_hold))
	r.ai_retreat_chance = float(cfg.get_value("ordini", "ia_ritirata_probabilita", r.ai_retreat_chance))
	r.ai_retreat_samples = int(cfg.get_value("ordini", "ia_ritirata_prove", r.ai_retreat_samples))
	return r


## Colonne della griglia per una parte con `units` unita' (l'ultima misura se sono di piu': le altre restano rinforzi).
func columns_for(units: int) -> int:
	for c in columns:
		if units <= c * rows:
			return c
	return columns[columns.size() - 1]


static func valid_policy(policy: String) -> String:
	return policy if POLICIES.has(policy) else load_default().default_policy


## Vero se la battaglia va proposta al giocatore `player_id` con la politica indicata.
func asks(state: GameState, pending: PendingBattle, player_id: String, policy: String) -> bool:
	if not pending.involves(player_id):
		return false
	if pending.kind == BattleResult.KIND_NAVAL and not naval:
		return false
	match policy:
		POLICY_NEVER:
			return false
		POLICY_BIG:
			return pending.men_total() >= big_men or pending.has_royal(state)
	return true
