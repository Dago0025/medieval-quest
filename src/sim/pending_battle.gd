class_name PendingBattle
extends RefCounted
## Battaglia in campo (o scontro navale) pronta ma non ancora risolta (tavola di guerra, ADR-177). La produce
## `FieldBattleCursor.next`; la risolve `WarProcessor.resolve_pending` con la scelta del giocatore: risoluzione
## automatica (come prima), ritirata prima dello scontro o, piu' avanti, l'esito della tavola.

const MODE_AUTO := "auto"
const MODE_WITHDRAW := "ritirata"
const MODE_TABLE := "tavola"

var region: CampaignData.Region = null
var kind := BattleResult.KIND_FIELD
var attackers: Array[Army] = []
var defenders: Array[Army] = []
var defender_mult := 1.0
var attacker_faction := ""
var defender_faction := ""
## Assalto o sortita (ADR-177): l'assedio e il livello del castello; null per le battaglie in campo.
var siege: SiegeState = null
var castle_level := 0


func region_id() -> String:
	return region.id if region != null else ""


func involves(faction_id: String) -> bool:
	var key := SimUtil.norm(faction_id)
	return key != "" and (attacker_faction == key or defender_faction == key)


func armies_of(faction_id: String) -> Array[Army]:
	return attackers if SimUtil.norm(faction_id) == attacker_faction else defenders


func enemies_of(faction_id: String) -> Array[Army]:
	return defenders if SimUtil.norm(faction_id) == attacker_faction else attackers


## Uomini in campo delle due parti.
func men_total() -> int:
	return Combat.men_of(attackers) + Combat.men_of(defenders)


## Probabilita' di vittoria dell'attaccante con la risoluzione automatica (stessa formula di `Combat.resolve`).
func attacker_win_probability(state: GameState) -> float:
	return Combat.win_probability(Combat.side_strength(state, attackers), Combat.side_strength(state, defenders) * defender_mult)


## Probabilita' di vittoria in automatico per la fazione indicata.
func win_probability_for(state: GameState, faction_id: String) -> float:
	var p := attacker_win_probability(state)
	return p if SimUtil.norm(faction_id) == attacker_faction else 1.0 - p


## Vero se in battaglia c'e' il capo o l'erede di una delle due fazioni (per l'impostazione «solo scontri grandi o con il re»).
func has_royal(state: GameState) -> bool:
	for a in attackers + defenders:
		var c := state.commander_of(a.id)
		if c != null and (c.role == Character.ROLE_LEADER or c.role == Character.ROLE_HEIR):
			return true
	return false


## Vero se il difensore `faction_id` puo' ritirarsi prima dello scontro con tutti i suoi eserciti.
func can_withdraw(state: GameState, faction_id: String) -> bool:
	if siege != null:
		# assalto: l'assediante puo' rinunciare; sortita: la guarnigione puo' restare nelle mura
		return SimUtil.norm(faction_id) == attacker_faction
	if region == null or region.is_sea or SimUtil.norm(faction_id) != defender_faction or defenders.is_empty():
		return false
	for a in defenders:
		if WarProcessor.retreat_route(state, a, region) == "":
			return false
	return true


## Regione verso cui ripiega il primo esercito del difensore ("" se non puo' ritirarsi).
func withdraw_target(state: GameState) -> String:
	if not can_withdraw(state, defender_faction):
		return ""
	return WarProcessor.retreat_route(state, defenders[0], region)
