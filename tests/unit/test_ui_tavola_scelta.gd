extends RefCounted
## Finestra di scelta prima dello scontro (tavola di guerra, ADR-177): dati della finestra e vista senza immagini.

const STARTPOS := "res://tests/fixtures/sim_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"


func _scenario() -> GameState:
	var rules := Rules.new()
	var s := GameSetup.new_game(StartposLoader.load_file(STARTPOS), UnitProdLoader.load_file(UNITS), BuildingProdLoader.load_file(BUILDINGS), rules, 11)
	s.faction("FN_ALPHA").is_player = true
	s.faction("FN_BETA").is_player = true
	s.declare_war("FN_ALPHA", "FN_BETA")
	for id in [3, 1]:
		var a := s.army(id)
		a.from_region = a.region
		a.region = "ID_MEZZA"
		a.arrived_year = s.year
	return s


func test_dati_della_finestra_per_il_difensore(t: TestContext) -> void:
	var s := _scenario()
	var r := YearRunner.start(s, "FN_BETA", TableRules.POLICY_ALWAYS)
	if r.pending == null:
		t.assert_true(false, "battaglia attesa")
		return
	var w := CampaignUiBattle.window(s, "FN_BETA", r.pending)
	var sides: Array = w["lati"]
	t.assert_eq(sides.size(), 2)
	t.assert_eq(str((sides[0] as Dictionary)["fazione"]), "FN_BETA", "prima la parte del giocatore")
	t.assert_eq(((sides[1] as Dictionary)["armate"] as Array).size(), 2, "le due armate di ALPHA")
	t.assert_eq(str(w["ritirata"]), "Chiuditi nel castello", "il difensore puo' chiudersi nel castello")
	var p := float(w["probabilita"])
	t.assert_true(p > 0.0 and p < 1.0)
	var commanders := 0
	for row in (sides[1] as Dictionary)["armate"]:
		if bool((row as Dictionary)["comanda"]):
			commanders += 1
	t.assert_eq(commanders, 1, "una sola armata comanda la battaglia")
	var view := BattleChoiceView.new()
	view.set_width(900.0)
	view.show_window(s, w, TableRules.POLICY_BIG)
	t.assert_true(view.get_child_count() > 0, "la vista si costruisce anche senza immagini")
	view.free()


func test_l_attaccante_non_ha_la_ritirata(t: TestContext) -> void:
	var s := _scenario()
	var r := YearRunner.start(s, "FN_ALPHA", TableRules.POLICY_ALWAYS)
	if r.pending == null:
		t.assert_true(false, "battaglia attesa")
		return
	var w := CampaignUiBattle.window(s, "FN_ALPHA", r.pending)
	t.assert_eq(str(w["ritirata"]), "", "chi attacca non si ritira prima dello scontro")
	t.assert_true(str(w["titolo"]).begins_with("Attaccate"), "titolo dell'attacco")


func test_impostazione_delle_battaglie(t: TestContext) -> void:
	UserSettings.path = "user://test_impostazioni_tavola.cfg"
	UserSettings.reset()
	t.assert_eq(UserSettings.battle_policy(), TableRules.load_default().default_policy, "predefinita dal file")
	UserSettings.set_value("battaglie", TableRules.POLICY_NEVER)
	t.assert_eq(UserSettings.battle_policy(), TableRules.POLICY_NEVER)
	UserSettings.set_value("battaglie", "sconosciuta")
	t.assert_eq(UserSettings.battle_policy(), TableRules.load_default().default_policy, "valore non valido: predefinita")
	UserSettings.path = UserSettings.PATH
	UserSettings.reset()


func test_tavola_schieramento_e_svolgimento(t: TestContext) -> void:
	var s := _scenario()
	var r := YearRunner.start(s, "FN_BETA", TableRules.POLICY_ALWAYS)
	if r.pending == null:
		t.assert_true(false, "battaglia attesa")
		return
	var view := BattleTableView.new()
	var battle := WarProcessor.prepare_table(s, r.pending)
	view.open(s, "FN_BETA", r.pending, battle)
	t.assert_true(view.visible)
	view._on_clear()
	t.assert_eq(view._placement.size(), 0, "riprese tutte le carte")
	view._on_auto_deploy()
	t.assert_true(view._placement.size() > 0, "schieramento automatico")
	var got: Array = []
	view.finished.connect(func(b: TacticalBattle) -> void: got.append(b))
	view._on_start()
	t.assert_true(view.is_playing(), "parte lo svolgimento")
	view._on_skip()
	t.assert_eq(got.size(), 1, "a fine battaglia emette finished")
	t.assert_true(battle.finished, "battaglia combattuta")
	r.decide({"modo": PendingBattle.MODE_TABLE, "battaglia": battle})
	t.assert_true(r.done, "l'anno si chiude con l'esito della tavola")
	view.free()


## Svolgimento a passi (bozza «3 · Svolgimento»): ogni passo scrive la cronaca; la ritirata (bozza «5») mostra i costi,
## si conferma con la retroguardia e chiude la battaglia come sconfitta di chi ripiega.
func test_tavola_passi_cronaca_e_ritirata(t: TestContext) -> void:
	var s := _scenario()
	var r := YearRunner.start(s, "FN_BETA", TableRules.POLICY_ALWAYS)
	if r.pending == null:
		t.assert_true(false, "battaglia attesa")
		return
	var view := BattleTableView.new()
	var battle := WarProcessor.prepare_table(s, r.pending)
	view.open(s, "FN_BETA", r.pending, battle)
	view._on_estimate()
	t.assert_true(view._estimate >= 0.0 and view._estimate <= 1.0, "forza stimata con le battaglie simulate")
	t.assert_false(view._advice().is_empty(), "consigli del generale")
	view._on_start()
	view._timer.stop()
	view._advance()
	t.assert_true(view._tick == 1 and not view._log.is_empty(), "il primo passo scrive la cronaca")
	if battle.finished:
		view.free()
		return
	view._on_retreat_asked()
	t.assert_true(view._modal != null, "finestra della ritirata")
	view._rear_on = true
	var costs := view._retreat_costs(view._retreat_kind())
	t.assert_eq(costs.size(), 4, "inseguimento, prigionieri, retroguardia, esito")
	var got: Array = []
	view.finished.connect(func(b: TacticalBattle) -> void: got.append(b))
	view._on_retreat_confirm()
	t.assert_eq(battle.retreated_side, view._side, "chi suona la ritirata")
	t.assert_true(battle.finished and battle.winner_side == 1 - view._side, "la ritirata e' una sconfitta")
	view._timer.stop()
	view._on_tick()
	t.assert_eq(got.size(), 1, "dopo la ritirata la tavola consegna la battaglia")
	view.free()


## Ordini tra le fasi dal foglio sinistro (bozza 3): l'ordine dato va alla battaglia e nella cronaca, nel limite del passo.
func test_tavola_ordini_tra_le_fasi(t: TestContext) -> void:
	var s := _scenario()
	var r := YearRunner.start(s, "FN_BETA", TableRules.POLICY_ALWAYS)
	if r.pending == null:
		t.assert_true(false, "battaglia attesa")
		return
	var view := BattleTableView.new()
	var battle := WarProcessor.prepare_table(s, r.pending)
	view.open(s, "FN_BETA", r.pending, battle)
	t.assert_true(view._stop_each_phase, "si ferma a ogni fase come nella bozza")
	view._on_start()
	view._timer.stop()
	view._advance()
	if battle.finished:
		view.free()
		return
	var budget := battle.orders_left(view._side)
	view._on_order("centro", TacticalBattle.ORDER_ADVANCE)
	t.assert_eq(battle.order_of_wing(view._side, "centro"), TacticalBattle.ORDER_ADVANCE, "ordine alla battaglia")
	t.assert_eq(battle.orders_left(view._side), budget - 1, "un ordine speso")
	t.assert_eq(str(view._log[view._log.size() - 1][0]), Lang.t("Ordine"), "ordine nella cronaca")
	view._on_skip()
	t.assert_true(battle.finished, "la battaglia arriva in fondo con l'IA che ordina")
	view.free()


## La finestra riaperta per la battaglia successiva non tiene le colonne della precedente (finestra deformata, 01/12).
func test_finestra_riaperta_non_si_allarga(t: TestContext) -> void:
	var s := _scenario()
	var r := YearRunner.start(s, "FN_BETA", TableRules.POLICY_ALWAYS)
	if r.pending == null:
		t.assert_true(false, "battaglia attesa")
		return
	var w := CampaignUiBattle.window(s, "FN_BETA", r.pending)
	var view := BattleChoiceView.new()
	view.set_width(988.0)
	view.show_window(s, w, TableRules.POLICY_ALWAYS)
	var first := view.get_combined_minimum_size().x
	view.show_window(s, w, TableRules.POLICY_ALWAYS)
	t.assert_eq(view._sides.get_child_count(), 3, "due parti e il centro, non sei")
	t.assert_true(view.get_combined_minimum_size().x <= first + 1.0, "stessa larghezza alla seconda apertura")
	view.free()


## Molte armate (04/12/2026, sei armate Auror contro una: i pulsanti uscivano dallo schermo): righe compatte, elenco
## scorrevole accorciato da `fit_height`, pulsanti dentro l'altezza chiesta; con poche armate tutto come prima.
func test_molte_armate_righe_compatte_e_scorrimento(t: TestContext) -> void:
	var s := _scenario()
	var r := YearRunner.start(s, "FN_BETA", TableRules.POLICY_ALWAYS)
	if r.pending == null:
		t.assert_true(false, "battaglia attesa")
		return
	var w := CampaignUiBattle.window(s, "FN_BETA", r.pending)
	var view := BattleChoiceView.new()
	view.set_width(988.0)
	view.show_window(s, w, TableRules.POLICY_ALWAYS)
	var few := view.needed_height()
	view.fit_height(few + 100.0)
	t.assert_false(view.is_scrolling(), "con poche armate gli elenchi sono interi")
	var enemy: Dictionary = (w["lati"] as Array)[1]
	var one: Dictionary = (enemy["armate"] as Array)[0]
	var many: Array = []
	for i in 8:
		var row := one.duplicate()
		row["carte"] = (one["carte"] as Array) + (one["carte"] as Array) + (one["carte"] as Array)
		row["comanda"] = i == 0
		many.append(row)
	enemy["armate"] = many
	view.show_window(s, w, TableRules.POLICY_ALWAYS)
	var full := view.needed_height()
	t.assert_true(full < few + 8.0 * 90.0, "righe compatte: otto armate non occupano otto righe intere")
	view.fit_height(few + 160.0)
	t.assert_true(view.is_scrolling(), "l'elenco delle otto armate scorre")
	t.assert_true(view.needed_height() <= few + 161.0, "la vista sta nell'altezza chiesta")
	var buttons := 0
	for n in view.find_children("*", "Button", true, false):
		if (n as Button).text == Lang.t("Risolvi in automatico"):
			buttons += 1
			t.assert_false(n.get_parent() is ScrollContainer or n.get_parent().get_parent() is ScrollContainer, "pulsanti fuori dall'elenco")
	t.assert_eq(buttons, 1, "il pulsante dell'automatico c'e'")
	view.fit_height(INF)
	t.assert_false(view.is_scrolling(), "senza limite gli elenchi tornano interi")
	view.free()


## Armata piena sulla tavola (04/12/2026: «con armata piena la finestra spinge in basso i pulsanti»): il vassoio delle
## tessere e la cronaca scorrono dentro i fogli, e i fogli non chiedono piu' altezza di quella che la pagina ha.
func test_tavola_armata_piena_scorre(t: TestContext) -> void:
	var s := _scenario()
	var a := s.army(3)
	var unit_id := a.stacks[0].unit_id
	while a.stacks.size() < 20:
		a.stacks.append(s.new_stack("FN_ALPHA", unit_id, 60))
	var r := YearRunner.start(s, "FN_ALPHA", TableRules.POLICY_ALWAYS)
	if r.pending == null:
		t.assert_true(false, "battaglia attesa")
		return
	var view := BattleTableView.new()
	var battle := WarProcessor.prepare_table(s, r.pending)
	view.open(s, "FN_ALPHA", r.pending, battle)
	view._on_clear()
	view._tab = r.pending.armies_of("FN_ALPHA").find(a) + 1   # il vassoio dell'armata piena
	view._refresh()
	var tray := view._left_sheet.find_child("Vassoio", true, false) as ScrollContainer
	t.assert_true(tray != null, "vassoio scorrevole")
	if tray == null:
		view.free()
		return
	t.assert_true((tray.get_child(0) as Control).get_child_count() >= 20, "tutte le tessere dell'armata nel vassoio")
	t.assert_true(tray.custom_minimum_size.y <= 2.0 * 60.0 + 7.0 + 0.5, "il vassoio chiede al massimo due file")
	t.assert_true(view._left_sheet.get_child(0) is ScrollContainer, "il foglio sinistro scorre se serve")
	var content := (view._left_sheet.get_child(0) as ScrollContainer).get_child(0) as Control
	t.assert_true(content.get_combined_minimum_size().y < BattleTableView.DESIGN.y - 200.0, "il foglio sinistro sta nella pagina")
	view._on_start()
	view._timer.stop()
	for i in 12:
		if battle.finished:
			break
		view._advance()
	var chronicle := view._right_sheet.find_child("Cronaca", true, false)
	t.assert_true(chronicle is ScrollContainer, "la cronaca scorre")
	t.assert_true(view._right_sheet.get_child(0) is ScrollContainer, "il foglio destro scorre se serve")
	view.free()


## Assalto con il castello visto dall'alto (bozze 6 e 7): la tavola mostra il disegno del castello e le carte del
## difensore; lo svolgimento arriva in fondo.
func test_tavola_assalto_con_il_castello_dall_alto(t: TestContext) -> void:
	var s := _scenario()
	var r := YearRunner.start(s, "FN_BETA", TableRules.POLICY_ALWAYS)
	if r.pending == null:
		t.assert_true(false, "battaglia attesa")
		return
	var p := r.pending
	p.kind = BattleResult.KIND_ASSAULT
	p.castle_level = 7
	p.siege = SiegeState.new(p.region_id(), p.attacker_faction, 1)
	var view := BattleTableView.new()
	var battle := WarProcessor.prepare_table(s, p)
	t.assert_true(battle.siege, "assalto sulla tavola")
	view.open(s, "FN_BETA", p, battle)
	var castle_found := false
	for n in view.find_children("*", "TextureRect", true, false):
		var tr: TextureRect = n
		if tr.texture is AtlasTexture and (tr.texture as AtlasTexture).atlas == SiegeCastleArt.texture(SiegeCastleArt.key_for_pending(s, p)):
			castle_found = true
	t.assert_true(castle_found, "il fronte del castello disegnato sulla tavola")
	view._on_start()
	view._timer.stop()
	view._on_skip()
	t.assert_true(battle.finished, "l'assalto arriva in fondo")
	view.free()
