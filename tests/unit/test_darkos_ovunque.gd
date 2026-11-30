extends RefCounted
## Armata di Darkos senza limiti di movimento (richiesta di Federico del 30/11/2026, auror.cfg `armata_del_re_ovunque`): in
## un anno arriva in qualunque provincia della mappa e dove sta vede gli eserciti delle regioni confinanti. Mondo di prova di
## ai_world.gd: ID_A1 (ALPHA) - A2 - A3 - B1 (BETA) - B2 - P1; nessuna di queste confina con A1 tranne A2.

const W := preload("res://tests/unit/ai_world.gd")


func _king_army(s: GameState, anywhere: bool) -> Army:
	if anywhere:
		s.rules.dynasty.fixed[W.A] = {"king_army_anywhere": true}
	var army := W.put(s, W.A, W.A1, 100)
	var leader := s.leader_of(W.A)
	if leader == null:
		leader = W.add_general(s, W.A, W.A1)
		leader.role = Character.ROLE_LEADER
	leader.army = army.id
	return army


func test_l_armata_del_capo_arriva_ovunque_in_un_anno(t: TestContext) -> void:
	var s := W.world()
	W.clear_armies(s)
	var army := _king_army(s, true)
	t.assert_true(GameCommands.flies_anywhere(s, army), "e' l'armata che vola")
	var far := W.B2
	t.assert_false(s.campaign.region(W.A1).neighbours.has(far), "B2 non confina con A1")
	var r := GameCommands.order_move(s, W.A, army.id, PackedStringArray([far]))
	t.assert_true(bool(r["ok"]), "ordine accettato: %s" % str(r.get("errore", "")))
	t.assert_true(CampaignUiMoves.army_reach(s, army).has(W.P1), "sulla mappa tutta la terra e' raggiungibile")
	TurnProcessor.end_year(s)
	var moved := s.army(army.id)
	t.assert_true(moved != null and moved.region == far, "in un anno e' arrivata a B2 (%s)" % (moved.region if moved else "distrutta"))


func test_un_altro_esercito_resta_limitato(t: TestContext) -> void:
	var s := W.world()
	W.clear_armies(s)
	var king := _king_army(s, false)
	t.assert_false(GameCommands.flies_anywhere(s, king), "senza la regola il capo cammina come tutti")
	var r := GameCommands.order_move(s, W.A, king.id, PackedStringArray([W.B2]))
	t.assert_false(bool(r["ok"]), "B2 non confina: ordine rifiutato")
	var s2 := W.world()
	W.clear_armies(s2)
	_king_army(s2, true)
	var other := W.put(s2, W.A, W.A1, 50)
	t.assert_false(GameCommands.flies_anywhere(s2, other), "un esercito senza il capo non vola")


func test_dove_sta_vede_le_armate_confinanti(t: TestContext) -> void:
	var s := W.world()
	W.clear_armies(s)
	var army := _king_army(s, true)
	var enemy := W.put(s, W.B, W.P1, 70)
	army.region = W.B2   # confina con P1 (lontano dalle province di ALPHA)
	t.assert_true(SpyIntel.knows_army(s, W.A, enemy), "dall'armata di Darkos si vede l'esercito confinante")
	s.rules.dynasty.fixed.erase(W.A)
	t.assert_false(SpyIntel.watches_region(s, W.A, W.P1), "senza la regola l'esercito vicino resta nascosto")
