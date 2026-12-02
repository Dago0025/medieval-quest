class_name TacticalUnit
extends RefCounted
## Un'unita' sulla tavola di guerra (ADR-177): una pila di un esercito, con la sua forza (stessa base della risoluzione
## automatica), il tipo per gli scontri e la casella. Lato 0 = attaccante, 1 = difensore; fila 0 = prima linea, 1 = seconda,
## 2 = riserva; fila -1 = rinforzo non ancora entrato.

const KIND_CAVALRY := "cavalleria"
const KIND_SPEAR := "lance"
const KIND_MISSILE := "tiratori"
const KIND_ARTILLERY := "artiglieria"
const KIND_INFANTRY := "fanteria"
## Proiettili che non fanno dell'unita' un tiratore (giavellotti e dardi lanciati prima dell'urto).
const THROWN := ["", "NONE", "JAV", "DART"]

var side := 0
var army_id := 0
var army_number := 1          ## numero dell'armata nella sua parte (I, II, III...)
var stack_index := 0
var stack: UnitStack = null
var unit_id := ""
var kind := KIND_INFANTRY
var charge := 0
var men0 := 0
var men := 0
var power_per_man := 1.0
var invulnerable := false
var row := -1
var col := -1
var shots := 0
var routed := false


static func create(state: GameState, army: Army, number: int, index: int, side_index: int, army_factor: float) -> TacticalUnit:
	var u := TacticalUnit.new()
	var s: UnitStack = army.stacks[index]
	u.side = side_index
	u.army_id = army.id
	u.army_number = number
	u.stack_index = index
	u.stack = s
	u.unit_id = s.unit_id
	u.men0 = s.men
	u.men = s.men
	var t: UnitType = state.units.get_unit(s.unit_id) if state.units != null else null
	var trait_factor := state.rules.traits.strength_factor(army.faction, t) if t != null else 1.0
	var power := Combat.stack_strength(state, s) * trait_factor * army_factor
	u.power_per_man = power / float(maxi(1, s.men))
	if t != null:
		u.charge = t.charge_bonus
		u.invulnerable = t.invulnerable
		u.kind = kind_of(t)
	if u.kind == KIND_MISSILE or u.kind == KIND_ARTILLERY:
		u.shots = 1   # le salve le fissa la battaglia (TableRules.volleys)
	return u


static func kind_of(t: UnitType) -> String:
	if t.is_artillery():
		return KIND_ARTILLERY
	if t.unit_classes.has("SPEAR") or t.weapon_type == "SPEAR":
		return KIND_SPEAR if not t.is_cavalry() else KIND_CAVALRY
	if t.is_cavalry():
		return KIND_CAVALRY
	if not THROWN.has(t.projectile) and t.ammo > 0:
		return KIND_MISSILE
	return KIND_INFANTRY


func copy() -> TacticalUnit:
	var u := TacticalUnit.new()
	for f in ["side", "army_id", "army_number", "stack_index", "stack", "unit_id", "kind", "charge", "men0", "men", "power_per_man",
			"invulnerable", "row", "col", "shots", "routed"]:
		u.set(f, get(f))
	return u


## Scala delle carte: i bonus di mischia e difesa di MTW vanno da -4 a +6; sulla carta si mostrano spostati di 3 per
## restare positivi (cavalieri cavallereschi 7-8, arcieri 2-1), come nelle bozze della tavola.
const CARD_OFFSET := 3


## Attacco e difesa della carta (bozze della tavola: scudo «a-d»): mischia + armi e difesa + armatura della pila, sulla
## scala CARD_OFFSET.
func card_stats(state: GameState) -> Vector2i:
	var t: UnitType = state.units.get_unit(unit_id) if state != null and state.units != null else null
	var w := stack.weapon if stack != null else 0
	var a := stack.armour if stack != null else 0
	var melee := t.melee_bonus if t != null else 0
	var defence := t.defence_bonus if t != null else 0
	return Vector2i(maxi(0, melee + w + CARD_OFFSET), maxi(0, defence + a + CARD_OFFSET))


func power() -> float:
	return float(men) * power_per_man


func is_active() -> bool:
	return not routed and men > 0 and row >= 0


func key() -> String:
	return "%d:%d" % [army_id, stack_index]
