extends RefCounted
## Test dei ruoli in combattimento (CombatRoles, ADR-234) sul mondo piccolo tests/fixtures/sim_*.txt con unita' aggiunte.
## Valori attesi calcolati a mano con i parametri predefiniti di CombatRoles.Config (uguali a scontri.cfg [ruoli]):
##   cavalleria 100 uomini carica 8, mischia 0, difesa 0, armatura 0: base 100 x 1,4 = 140; urto 1 + 0,25 + 0,15 x 8 = 2,45 -> 343
##   contro un esercito di sole lance: parte in piu' 1,45 x (1 - min(0,5; 1 x 1)) = 0,725 -> 1,725 -> 241,5
##   in assalto: 140 x 1 = 140
##   arcieri 100 uomini (SBOW): uccidono 100 x 0,15 = 15 uomini; 15 su 200 nemici = 0,075 della forza e delle perdite
##   catapulta 10 uomini: uccide 10 x 2 = 20; paura in campo 0,04, in assalto 0,04; breccia 0,06 per pila

const STARTPOS := "res://tests/fixtures/sim_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"
const EPS := 1.0e-6


func _world(roles_on: bool = true) -> GameState:
	var campaign := StartposLoader.load_file(STARTPOS)
	var units := UnitProdLoader.load_file(UNITS)
	var buildings := BuildingProdLoader.load_file(BUILDINGS)
	var rules := Rules.new()
	rules.combat.roles.on = roles_on
	var s := GameSetup.new_game(campaign, units, buildings, rules, 1)
	_unit(s, "Fanti", UnitType.INFANTRY, 100, 0, 0, 0, 0, "NONE", ["DEFENDER"])
	_unit(s, "Lance", UnitType.INFANTRY, 100, 0, 0, 0, 0, "NONE", ["DEFENDER", "SPEAR"])
	_unit(s, "Cavalieri", UnitType.CAVALRY, 100, 8, 0, 0, 0, "NONE", ["ATTACKER", "CAVALRY"])
	_unit(s, "Arcieri", UnitType.INFANTRY, 100, 0, 0, 0, 0, "SBOW", ["MISSILE"])
	_unit(s, "Balestre", UnitType.INFANTRY, 100, 0, 0, 0, 0, "XBOW", ["MISSILE"])
	_unit(s, "Catapulta", UnitType.ARTILLERY, 10, 0, 0, 0, 0, "CATAPULT", ["MISSILE", "CASTLE_DEFENDER"])
	_unit(s, "Bombarda", UnitType.ARTILLERY, 10, 0, 0, 0, 0, "BOMBARDIER", ["MISSILE", "CASTLE_DEFENDER"])
	return s


func _unit(s: GameState, id: String, type_name: String, men: int, charge: int, melee: int, defence: int, armour: int, projectile: String,
		classes: Array) -> UnitType:
	var u := UnitType.new(id)
	u.type_name = type_name
	u.men = men
	u.charge_bonus = charge
	u.melee_bonus = melee
	u.defence_bonus = defence
	u.armour_level = armour
	u.projectile = projectile
	u.unit_classes = PackedStringArray(classes)
	s.units.add(u)
	return u


func _army(s: GameState, faction_id: String, stacks: Array) -> Army:
	var a := s.create_army(faction_id, "ID_MEZZA", false)
	for st in stacks:
		a.stacks.append(UnitStack.new(str(st[0]), int(st[1]), 0))
	return a


func _list(a: Army) -> Array[Army]:
	var out: Array[Army] = [a]
	return out


func _near(t: TestContext, actual: float, expected: float, message: String) -> void:
	t.assert_true(absf(actual - expected) < EPS, "%s: atteso %s, ottenuto %s" % [message, str(expected), str(actual)])


func test_ruoli_spenti_forze_di_sempre(t: TestContext) -> void:
	var s := _world(false)
	var a := _army(s, "FN_ALPHA", [["Cavalieri", 100], ["Arcieri", 100], ["Catapulta", 10]])
	var d := _army(s, "FN_BETA", [["Fanti", 200]])
	var f := CombatRoles.forces(s, _list(a), _list(d), BattleResult.KIND_FIELD, 1.15)
	_near(t, f["attaccante"], Combat.side_strength(s, _list(a)), "attaccante come side_strength")
	_near(t, f["difensore"], 200.0 * 1.15, "difensore con il bonus")
	_near(t, f["tiro_difensore"], 0.0, "niente tiro")


func test_ruoli_di_ogni_unita(t: TestContext) -> void:
	var s := _world()
	t.assert_eq(CombatRoles.role_of(s.units.get_unit("Fanti")), CombatRoles.ROLE_INFANTRY, "fanti")
	t.assert_eq(CombatRoles.role_of(s.units.get_unit("Cavalieri")), CombatRoles.ROLE_CAVALRY, "cavalleria")
	t.assert_eq(CombatRoles.role_of(s.units.get_unit("Arcieri")), CombatRoles.ROLE_MISSILE, "tiro")
	t.assert_eq(CombatRoles.role_of(s.units.get_unit("Catapulta")), CombatRoles.ROLE_ENGINE, "macchine")


func test_urto_della_cavalleria_in_campo(t: TestContext) -> void:
	var s := _world()
	var a := _army(s, "FN_ALPHA", [["Cavalieri", 100]])
	var d := _army(s, "FN_BETA", [["Fanti", 100]])
	var f := CombatRoles.forces(s, _list(a), _list(d), BattleResult.KIND_FIELD, 1.0)
	_near(t, f["attaccante"], 343.0, "140 x 2,45")
	_near(t, f["difensore"], 100.0, "fanti senza ruolo")


func test_le_lance_frenano_l_urto(t: TestContext) -> void:
	var s := _world()
	var a := _army(s, "FN_ALPHA", [["Cavalieri", 100]])
	var d := _army(s, "FN_BETA", [["Lance", 100]])
	var f := CombatRoles.forces(s, _list(a), _list(d), BattleResult.KIND_FIELD, 1.0)
	_near(t, f["attaccante"], 241.5, "140 x 1,725")


func test_cavalleria_sotto_le_mura(t: TestContext) -> void:
	var s := _world()
	var a := _army(s, "FN_ALPHA", [["Cavalieri", 100]])
	var d := _army(s, "FN_BETA", [["Fanti", 100]])
	var f := CombatRoles.forces(s, _list(a), _list(d), BattleResult.KIND_ASSAULT, 1.0)
	_near(t, f["attaccante"], 140.0, "140 x 1")


func test_il_tiro_colpisce_prima_della_mischia(t: TestContext) -> void:
	var s := _world()
	var a := _army(s, "FN_ALPHA", [["Arcieri", 100]])
	var d := _army(s, "FN_BETA", [["Fanti", 200]])
	var f := CombatRoles.forces(s, _list(a), _list(d), BattleResult.KIND_FIELD, 1.0)
	_near(t, f["tiro_difensore"], 0.075, "15 uccisi su 200")
	_near(t, f["difensore"], 185.0, "forza del difensore x 0,925")
	_near(t, f["attaccante"], 100.0, "gli arcieri non subiscono tiro")
	var x := _army(s, "FN_ALPHA", [["Balestre", 100]])
	var g := CombatRoles.forces(s, _list(x), _list(d), BattleResult.KIND_FIELD, 1.0)
	_near(t, g["tiro_difensore"], 0.09, "balestre x 1,2")


func test_tiro_dalle_mura_e_tetto(t: TestContext) -> void:
	var s := _world()
	var a := _army(s, "FN_ALPHA", [["Fanti", 400]])
	var d := _army(s, "FN_BETA", [["Arcieri", 100]])
	var f := CombatRoles.forces(s, _list(a), _list(d), BattleResult.KIND_ASSAULT, 2.0)
	_near(t, f["tiro_attaccante"], 0.075, "15 x 2 su 400")
	var e := _army(s, "FN_BETA", [["Arcieri", 100], ["Arcieri", 100], ["Arcieri", 100], ["Arcieri", 100]])
	var few := _army(s, "FN_ALPHA", [["Fanti", 200]])
	var g := CombatRoles.forces(s, _list(few), _list(e), BattleResult.KIND_FIELD, 1.0)
	_near(t, g["tiro_attaccante"], 0.2, "60 su 200 = 0,3, tetto 0,2")


func test_paura_e_brecce_delle_macchine(t: TestContext) -> void:
	var s := _world()
	var a := _army(s, "FN_ALPHA", [["Fanti", 1000], ["Catapulta", 10], ["Bombarda", 10]])
	var d := _army(s, "FN_BETA", [["Fanti", 1000]])
	var field := CombatRoles.forces(s, _list(a), _list(d), BattleResult.KIND_FIELD, 1.0)
	_near(t, field["paura_difensore"], 0.04 * 2.5, "catapulta 1 + bombarda 1,5")
	_near(t, field["tiro_difensore"], 0.04, "20 + 20 uccisi su 1000")
	_near(t, field["difensore"], 1000.0 * 0.96 * 0.9, "tiro e paura")
	var assault := CombatRoles.forces(s, _list(a), _list(d), BattleResult.KIND_ASSAULT, 3.0)
	_near(t, assault["paura_difensore"], 0.04 * 2.5, "paura dell'assalto")
	_near(t, assault["moltiplicatore"], 1.0 + 2.0 * (1.0 - 0.12), "due pile di macchine: breccia 0,12")
	var none := _army(s, "FN_ALPHA", [["Fanti", 1000]])
	var plain := CombatRoles.forces(s, _list(none), _list(d), BattleResult.KIND_ASSAULT, 3.0)
	_near(t, plain["moltiplicatore"], 3.0, "senza macchine il castello resta intero")


func test_il_tiro_uccide_anche_se_si_vince(t: TestContext) -> void:
	var s := _world()
	s.rules.combat.forced_outcome = -1   # vince il difensore
	var a := _army(s, "FN_ALPHA", [["Fanti", 100]])
	var d := _army(s, "FN_BETA", [["Arcieri", 100], ["Fanti", 900]])
	var r := Combat.resolve(s, "ID_MEZZA", _list(a), _list(d), BattleResult.KIND_FIELD, 1.0)
	t.assert_true(not r.attacker_won, "vince il difensore")
	_near(t, r.attacker_volley, 0.15, "15 su 100")
	t.assert_true(r.attacker_loss_fraction >= 0.15, "il perdente perde almeno il tiro subito")
	var d2 := _army(s, "FN_BETA", [["Fanti", 1000]])
	var a2 := _army(s, "FN_ALPHA", [["Arcieri", 100], ["Fanti", 20]])
	var r2 := Combat.resolve(s, "ID_MEZZA", _list(a2), _list(d2), BattleResult.KIND_FIELD, 1.0)
	_near(t, r2.defender_volley, 0.015, "il vincitore ha subito 15 su 1000")
	t.assert_true(r2.defender_loss_fraction >= 0.015, "il vincitore perde almeno il tiro subito")


func test_esercito_misto_batte_uno_di_soli_fanti_a_pari_costo_di_uomini(t: TestContext) -> void:
	var s := _world()
	var mixed := _army(s, "FN_ALPHA", [["Fanti", 500], ["Cavalieri", 100], ["Arcieri", 200], ["Catapulta", 10]])
	var foot := _army(s, "FN_BETA", [["Fanti", 810]])
	var f := CombatRoles.forces(s, _list(mixed), _list(foot), BattleResult.KIND_FIELD, 1.0)
	t.assert_true(float(f["attaccante"]) > float(f["difensore"]), "l'esercito misto e' piu' forte (%s contro %s)" % [f["attaccante"], f["difensore"]])
	var p := Combat.attacker_chance(s, _list(mixed), _list(foot), BattleResult.KIND_FIELD, 1.0)
	t.assert_true(p > 0.5, "e la probabilita' lo segue")


func test_valore_di_arruolamento(t: TestContext) -> void:
	var s := _world()
	var cav := CombatRoles.recruit_value(s, "FN_ALPHA", s.units.get_unit("Cavalieri"))
	t.assert_true(cav > 140.0 * 2.0, "la cavalleria vale l'urto")
	var arc := CombatRoles.recruit_value(s, "FN_ALPHA", s.units.get_unit("Arcieri"))
	t.assert_true(arc > 100.0, "gli arcieri valgono il tiro")
	var cat := CombatRoles.recruit_value(s, "FN_ALPHA", s.units.get_unit("Catapulta"))
	t.assert_true(cat > 50.0, "la catapulta vale la paura")
	s.rules.combat.roles.on = false
	_near(t, CombatRoles.recruit_value(s, "FN_ALPHA", s.units.get_unit("Catapulta")), 10.0, "ruoli spenti: uomini")


func test_lettura_dal_file(t: TestContext) -> void:
	var rules := CombatRules.load_file()
	t.assert_true(rules.roles.on, "scontri.cfg accende i ruoli")
	t.assert_true(rules.roles.projectiles.has("LONG"), "moltiplicatori dei proiettili letti")
