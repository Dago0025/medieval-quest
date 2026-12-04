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


## 04/12/2026 (Federico: «se la tiro via da un esercito non deve cambiare unita' o ruolo»): l'unita' di un generale entra
## anche in un esercito che ha gia' un comandante; li' i due restano ciascuno con la sua unita' e comanda chi ha la precedenza.
func test_passa_anche_in_un_esercito_che_ha_gia_un_comandante(t: TestContext) -> void:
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
	GeneralUnits.sync(s)
	var g_unit := third.stacks[GeneralUnits.stack_of(third, g)]
	var moved := GameCommands.transfer_stacks(s, W.A, other.id, third.id, PackedInt32Array([CommanderUnit.index(s, other)]))
	t.assert_true(bool(moved["ok"]), str(moved.get("errore", "")))
	t.assert_eq(king.army, third.id, "il capo entra con i suoi cavalieri")
	t.assert_true(s.commander_of(third.id) == king, "il capo comanda")
	t.assert_eq(g.army, third.id, "il generale resta, in sottordine")
	t.assert_true(third.stacks[GeneralUnits.stack_of(third, g)] == g_unit, "con la sua stessa unità")
	t.assert_false(CampaignUiText.commander_badge(s, third, third.stacks.find(g_unit)).is_empty(), "pennacchio anche sulla sua carta")
	# separata di nuovo, l'unita' del generale lo porta via con il suo ruolo
	var back := GameCommands.split_army(s, W.A, third.id, PackedInt32Array([third.stacks.find(g_unit)]))
	t.assert_true(bool(back["ok"]), str(back.get("errore", "")))
	t.assert_true(s.commander_of(int(back["esercito"])) == g, "il generale comanda la sua unità separata")
	t.assert_eq(g.role, Character.ROLE_GENERAL)


## Il pennacchio non salta su un'altra carta: entra nell'esercito una cavalleria piu' adatta, il generale resta nella sua.
func test_l_unita_del_generale_non_cambia(t: TestContext) -> void:
	var s := W.world()
	var king := s.leader_of(W.A)
	var army := _led(s)
	GeneralUnits.sync(s)
	var own := army.stacks[CommanderUnit.index(s, army)]
	var other := s.create_army(W.A, army.region, false)
	other.stacks.append(s.new_stack(W.A, "Chevaliers", 60))
	other.stacks.append(s.new_stack(W.A, "Spearmen", 100))
	t.assert_true(bool(GameCommands.transfer_stacks(s, W.A, other.id, army.id, PackedInt32Array([0]))["ok"]))
	t.assert_true(army.stacks[CommanderUnit.index(s, army)] == own, "la carta del capo resta la stessa")
	var saved := UnitStack.from_dict(own.to_dict())
	t.assert_eq(saved.general, king.id, "il legame resta nei salvataggi")


## Principe al comando della sua guardia, unito a un esercito comandato (04/12/2026: «se comandano e li tolgo dall'armata
## spariscono»): resta nell'esercito con la sua unita' e, separata quella, torna a comandarla.
func test_il_principe_non_sparisce(t: TestContext) -> void:
	var s := W.world()
	var army := _led(s)
	var guard := s.create_army(W.A, army.region, false)
	guard.stacks.append(s.new_stack(W.A, "Chevaliers", 40))
	var prince := s.create_character(W.A)
	prince.role = Character.ROLE_PRINCE
	prince.royal_blood = true
	prince.male = true
	prince.birth_year = s.year - 25
	prince.old_age = 500
	prince.army = guard.id
	GeneralUnits.sync(s)
	var r := GameCommands.merge_armies(s, W.A, guard.id, army.id)
	t.assert_true(bool(r["ok"]), str(r.get("errore", "")))
	t.assert_eq(prince.army, army.id, "il principe e' nell'esercito con la sua unità")
	t.assert_true(GeneralUnits.stack_of(army, prince) >= 0)
	DynastyProcessor.ensure_commanders(s, s.rng, s.year + 1)
	t.assert_eq(prince.army, army.id, "e ci resta a fine anno")
	var r2 := GameCommands.split_army(s, W.A, army.id, PackedInt32Array([GeneralUnits.stack_of(army, prince)]))
	t.assert_true(bool(r2["ok"]), str(r2.get("errore", "")))
	t.assert_true(s.commander_of(int(r2["esercito"])) == prince, "separato, il principe comanda di nuovo la sua guardia")


## Un generale in sottordine prende il comando senza che nessuno lasci l'esercito.
func test_comando_a_un_generale_in_sottordine(t: TestContext) -> void:
	var s := W.world()
	var army := _led(s)
	var king := s.leader_of(W.A)
	var g := s.create_character(W.A)
	g.role = Character.ROLE_GENERAL
	g.birth_year = s.year - 30
	g.old_age = 500
	g.army = army.id
	GeneralUnits.sync(s)
	t.assert_true(s.commander_of(army.id) == king, "il capo ha la precedenza")
	t.assert_false(bool(GameCommands.set_commander(s, W.A, army.id, g.id)["ok"]), "il capo non si sostituisce")
	var r := GameCommands.split_army(s, W.A, army.id, PackedInt32Array([CommanderUnit.index(s, army)]))
	t.assert_true(bool(r["ok"]))
	t.assert_true(s.commander_of(army.id) == g, "partito il capo comanda il generale rimasto")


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
