extends RefCounted
## Generale legato alla sua unita' (02/12/2026, Federico: «i generali non sono legati alla loro unita', ma dovrebbero, come
## Darkos ad Ankalagon») e guardia forte per erede e principi. Mondo del Papato (tests/fixtures/papacy_*.txt): il capo di
## ALPHA comanda l'esercito di NORD1.

const W := preload("res://tests/unit/papacy_world.gd")


## Esercito del capo di ALPHA con due lancieri e i cavalieri (la sua unita'), in quest'ordine.
func _led(s: GameState) -> Army:
	var king := s.leader_of(W.A)
	var army := s.army(king.army)
	army.stacks.clear()
	army.stacks.append(s.new_stack(W.A, "Spearmen", 100))
	army.stacks.append(s.new_stack(W.A, "Spearmen", 100))
	army.stacks.append(s.new_stack(W.A, "Chevaliers", 40))
	return army


func test_l_unita_del_comandante_e_la_cavalleria(t: TestContext) -> void:
	var s := W.world()
	var army := _led(s)
	t.assert_eq(CommanderUnit.index(s, army), 2, "il capo combatte con i cavalieri")
	t.assert_true(CommanderUnit.is_bound(s, army, army.stacks[2]))
	t.assert_false(CommanderUnit.is_bound(s, army, army.stacks[0]))


func test_separata_la_sua_unita_il_generale_la_segue(t: TestContext) -> void:
	var s := W.world()
	var king := s.leader_of(W.A)
	var army := _led(s)
	var r := GameCommands.split_army(s, W.A, army.id, PackedInt32Array([2]))
	t.assert_true(bool(r["ok"]), str(r.get("errore", "")))
	t.assert_eq(king.army, int(r["esercito"]), "il capo va con i suoi cavalieri")
	t.assert_true(s.commander_of(army.id) == null, "i lancieri restano senza comandante")


func test_separate_le_altre_il_generale_resta(t: TestContext) -> void:
	var s := W.world()
	var king := s.leader_of(W.A)
	var army := _led(s)
	var r := GameCommands.split_army(s, W.A, army.id, PackedInt32Array([0, 1]))
	t.assert_true(bool(r["ok"]), str(r.get("errore", "")))
	t.assert_eq(king.army, army.id, "il capo resta con i cavalieri")


func test_non_passa_in_un_esercito_che_ha_gia_un_comandante(t: TestContext) -> void:
	var s := W.world()
	var king := s.leader_of(W.A)
	var army := _led(s)
	var other := s.create_army(W.A, army.region, false)
	other.stacks.append(s.new_stack(W.A, "Spearmen", 100))
	var r := GameCommands.transfer_stacks(s, W.A, army.id, other.id, PackedInt32Array([2]))
	t.assert_true(bool(r["ok"]), "senza comandante: " + str(r.get("errore", "")))
	t.assert_eq(king.army, other.id, "il capo segue i suoi cavalieri")
	var third := s.create_army(W.A, army.region, false)
	third.stacks.append(s.new_stack(W.A, "Spearmen", 100))
	third.stacks.append(s.new_stack(W.A, "Spearmen", 100))
	var g := s.create_character(W.A)
	g.role = Character.ROLE_GENERAL
	g.birth_year = s.year - 30
	g.old_age = 500
	g.army = third.id
	var lead_i := CommanderUnit.index(s, other)
	var refused := GameCommands.transfer_stacks(s, W.A, other.id, third.id, PackedInt32Array([lead_i]))
	t.assert_false(bool(refused["ok"]), "l'altro esercito ha gia' un comandante")
	t.assert_true(str(refused["errore"]).contains("non si separa"), str(refused["errore"]))


func test_l_unita_del_comandante_non_si_congeda(t: TestContext) -> void:
	var s := W.world()
	var army := _led(s)
	var r := GameCommands.disband_stacks(s, W.A, army.id, PackedInt32Array([2]))
	t.assert_false(bool(r["ok"]))
	t.assert_true(str(r["errore"]).contains("guardia"), str(r["errore"]))
	t.assert_true(bool(GameCommands.disband_stacks(s, W.A, army.id, PackedInt32Array([0]))["ok"]), "le altre si congedano")


func test_fraziona_lascia_l_unita_al_comandante(t: TestContext) -> void:
	var s := W.world()
	var army := _led(s)
	army.stacks.append(s.new_stack(W.A, "Spearmen", 100))
	var go := GameCommands.halve_indices(s, army)
	t.assert_false(go.has(CommanderUnit.index(s, army)), "i cavalieri del capo non si staccano")


func test_erede_e_principi_hanno_una_cavalleria_forte(t: TestContext) -> void:
	var s := W.world()
	s.rules.history.guard_enabled = true
	s.rules.history.guard_roles = PackedStringArray(["capo", "erede", "principe"])
	var army := s.create_army(W.A, W.NORD2, false)
	army.stacks.append(s.new_stack(W.A, "Spearmen", 100))
	var heir := s.create_character(W.A)
	heir.role = Character.ROLE_HEIR
	heir.male = true
	heir.birth_year = s.year - 25
	heir.old_age = 500
	heir.army = army.id
	RoyalGuard.ensure(s)
	t.assert_true(RoyalGuard.has_guard(s, army, true), "l'erede riceve la guardia a cavallo")
	var guard := RoyalGuard.guard_unit(s, W.A, true)
	t.assert_true(RoyalGuard.has_guard(s, army, true, int(guard.cost * 0.75)), "all'altezza della guardia")
	t.assert_false(RoyalGuard.has_guard(s, army, true, guard.cost + 1), "soglia sopra la guardia: nessuna")
