extends RefCounted
## Finestra dell'editor del Dio Imperatore (GodEditorWindow, GodEditorTabs, GodEditorPicks, 17/12/2026): sei schede che si
## costruiscono su ogni contesto, selettori con le voci giuste, conferma in due clic per le azioni irreversibili.

const W := preload("res://tests/unit/agent_world.gd")


func _world() -> GameState:
	Scenario.auror = true
	var s := W.world()
	s.scenario = Scenario.AUROR
	s.faction(W.A).is_player = true
	return s


func _window(s: GameState, ctx: Dictionary = {}) -> GodEditorWindow:
	var w := GodEditorWindow.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(w)   # le schede di un TabContainer contano solo nell'albero
	w.open(s, W.A, ctx)
	return w


func _tabs(w: GodEditorWindow) -> TabContainer:
	return w.find_child("SchedeEditor", true, false) as TabContainer


func test_sei_schede_con_nomi(t: TestContext) -> void:
	var s := _world()
	var w := _window(s)
	var tabs := _tabs(w)
	t.assert_true(tabs != null)
	t.assert_eq(tabs.get_tab_count(), 6)
	t.assert_eq(tabs.get_tab_title(0), "Regni")
	t.assert_eq(tabs.get_tab_title(5), "Diplomazia")
	w.free()


func test_il_contesto_della_mappa_sceglie_provincia_esercito_e_comandante(t: TestContext) -> void:
	var s := _world()
	var a := W.land_army(s, W.A, W.BASSA)
	var w := _window(s, {"provincia": W.MEZZA, "esercito": a.id})
	t.assert_eq(w.province_id, W.MEZZA)
	t.assert_eq(w.army_id, a.id)
	var c := s.commander_of(a.id)
	if c != null:
		t.assert_eq(w.character_id, c.id, "il comandante dell'esercito scelto")
	w.free()


func test_ogni_scheda_si_ricostruisce_dopo_un_comando(t: TestContext) -> void:
	var s := _world()
	var a := W.land_army(s, W.A, W.BASSA)
	var w := _window(s, {"provincia": W.BASSA, "esercito": a.id, "agente": W.agent_of(s, W.A, AgentState.EMISSARY).id})
	for i in 6:
		w.show_tab(i)
		w.apply(GodEditor.set_treasury(s, W.A, 1000 + i))
		t.assert_eq(w._tab, i, "resta sulla scheda %d" % i)
	var label := w.find_child("StatoEditor", true, false) as Label
	t.assert_true(label != null and label.text.contains("1005"), label.text if label != null else "nessun messaggio")
	w.free()


func test_l_errore_si_vede_in_testa(t: TestContext) -> void:
	var s := _world()
	var w := _window(s)
	w.apply(GodEditor.set_relation(s, W.A, W.A, "guerra"))
	var label := w.find_child("StatoEditor", true, false) as Label
	t.assert_true(label != null and label.text != "")
	w.free()


func test_selettori(t: TestContext) -> void:
	var s := _world()
	t.assert_eq(GodEditorPicks.factions(s).size(), s.factions.size())
	t.assert_eq(GodEditorPicks.provinces(s).size(), s.provinces.size())
	for item in GodEditorPicks.units(s, false):
		t.assert_false(s.units.get_unit(str(item["id"])).is_ship(), "solo truppe di terra")
	for item in GodEditorPicks.units(s, true):
		t.assert_true(s.units.get_unit(str(item["id"])).is_ship(), "solo navi")
	var types := GodEditorPicks.agent_types(s)
	var ids := []
	for item in types:
		ids.append(item["id"])
	t.assert_true(ids.has(AgentState.EMISSARY), str(ids))
	t.assert_eq(GodEditorPicks.relations().size(), 4)
	var a := W.land_army(s, W.A, W.BASSA)
	t.assert_false(GodEditorPicks.army_label(s, a).contains("%d" % a.id), "niente numeri degli eserciti: " + GodEditorPicks.army_label(s, a))


func test_le_azioni_irreversibili_chiedono_conferma(t: TestContext) -> void:
	var s := _world()
	var w := _window(s)
	var fired := [0]
	var b := w.armed_button("prova", "Cancella", func() -> void: fired[0] += 1)
	b.pressed.emit()
	t.assert_eq(fired[0], 0, "il primo clic non esegue")
	var again := w.armed_button("prova", "Cancella", func() -> void: fired[0] += 1)
	t.assert_true(again.text.begins_with("Conferma"), again.text)
	again.pressed.emit()
	t.assert_eq(fired[0], 1)
	b.free()
	again.free()
	w.free()
