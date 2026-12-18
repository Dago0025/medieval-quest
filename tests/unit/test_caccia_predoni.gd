extends RefCounted
## Caccia ai predoni senza guerra (ADR-236). Mondo di prova sim_startpos.txt: ALTA (ALPHA) - BASSA (ALPHA) - MEZZA (BETA) -
## SOLA (ribelli); la banda sta a MEZZA, provincia dei BETA, e l'esercito degli ALPHA parte da BASSA.

const STARTPOS := "res://tests/fixtures/sim_startpos.txt"
const UNITS := "res://tests/fixtures/sim_unit_prod.txt"
const BUILDINGS := "res://tests/fixtures/sim_build_prod.txt"
const A := "FN_ALPHA"
const B := "FN_BETA"


func _world() -> GameState:
	var campaign := StartposLoader.load_file(STARTPOS)
	var s := GameSetup.new_game(campaign, UnitProdLoader.load_file(UNITS), BuildingProdLoader.load_file(BUILDINGS), Rules.new(), 1)
	var rt := TradeRoutes.Route.new()
	rt.id = "prova"
	rt.name_it = "Rotta di prova"
	rt.regions = PackedStringArray(["ID_ALTA", "ID_BASSA", "ID_MEZZA"])
	s.rules.routes.routes = [rt]
	for a in s.armies.duplicate():
		s.remove_army(a)
	return s


func _band(s: GameState) -> Army:
	var band := RouteBands.spawn_raiders(s, "prova", "ID_MEZZA")
	band.stacks = [UnitStack.new("Spearmen", 40, 0)] as Array[UnitStack]
	return band


func _hunter(s: GameState, men: int = 2000) -> Army:
	var a := s.create_army(A, "ID_BASSA", false)
	a.stacks.append(UnitStack.new("Spearmen", men, 0))
	return a


func test_ordine_di_caccia_senza_guerra(t: TestContext) -> void:
	var s := _world()
	var band := _band(s)
	var a := _hunter(s)
	t.assert_false(s.at_war(A, B), "in pace con i BETA")
	var r := GameCommands.order_band_hunt(s, A, a.id, band.id)
	t.assert_true(bool(r["ok"]), "ordine accettato: %s" % str(r))
	t.assert_eq(a.path, PackedStringArray(["ID_MEZZA"]), "va dove sta la banda")
	t.assert_eq(int(a.hunt["banda"]), band.id)
	t.assert_eq(str(a.hunt["casa"]), "ID_BASSA")
	var res := TurnProcessor.end_year(s)
	t.assert_true(bool(res["ok"]), "fine anno senza errori: %s" % str(res))
	t.assert_false(s.at_war(A, B), "nessuna guerra ai BETA")
	t.assert_eq(s.province("ID_MEZZA").owner, B, "la provincia resta dei BETA")
	t.assert_true(s.army(band.id) == null or s.army(band.id).stacks.is_empty() or s.army(band.id).region != "ID_MEZZA", "la banda e' battuta")
	t.assert_eq(a.region, "ID_BASSA", "l'esercito torna a casa")
	t.assert_true(a.hunt.is_empty(), "l'ordine si chiude")
	var battles := s.events.filter(func(e: Dictionary) -> bool: return str(e.get("tipo", "")) == GameState.EV_BATTLE)
	t.assert_true(not battles.is_empty(), "c'e' stata la battaglia")
	for e in battles:
		t.assert_true(str(e.get("difensore", "")) == GameState.REBEL or str(e.get("attaccante", "")) == GameState.REBEL, "solo contro i ribelli")


func test_casi_rifiutati(t: TestContext) -> void:
	var s := _world()
	var band := _band(s)
	var far := s.create_army(A, "ID_ALTA", false)
	far.stacks.append(UnitStack.new("Spearmen", 500, 0))
	t.assert_false(bool(GameCommands.order_band_hunt(s, A, far.id, band.id)["ok"]), "troppo lontano")
	var a := _hunter(s)
	var other := s.create_army(B, "ID_MEZZA", false)
	other.stacks.append(UnitStack.new("Spearmen", 50, 0))
	t.assert_false(bool(GameCommands.order_band_hunt(s, A, a.id, other.id)["ok"]), "un esercito che non e' una banda")
	t.assert_false(bool(GameCommands.order_band_hunt(s, B, a.id, band.id)["ok"]), "esercito di un'altra fazione")
	s.declare_war(A, B)
	t.assert_false(bool(GameCommands.order_band_hunt(s, A, a.id, band.id)["ok"]), "in guerra si attacca normalmente")
	t.assert_true(GameCommands.huntable_band(s, A, a.id, "ID_MEZZA") == null, "e l'interfaccia non propone la caccia")


func test_un_movimento_normale_toglie_la_caccia(t: TestContext) -> void:
	var s := _world()
	var band := _band(s)
	var a := _hunter(s)
	t.assert_true(GameCommands.huntable_band(s, A, a.id, "ID_MEZZA") == band, "l'interfaccia trova la banda")
	GameCommands.order_band_hunt(s, A, a.id, band.id)
	GameCommands.order_move(s, A, a.id, PackedStringArray(["ID_ALTA"]))
	t.assert_true(a.hunt.is_empty(), "ordine cambiato: niente caccia")


func test_la_caccia_si_salva(t: TestContext) -> void:
	var s := _world()
	var band := _band(s)
	var a := _hunter(s)
	GameCommands.order_band_hunt(s, A, a.id, band.id)
	var copy := Army.from_dict(a.to_dict())
	t.assert_eq(int(copy.hunt["banda"]), band.id)
	t.assert_eq(str(copy.hunt["casa"]), "ID_BASSA")
	t.assert_false(Army.from_dict(band.to_dict()).hunt.size() > 0, "chi non caccia non ha il campo")


func test_l_ia_va_a_caccia_con_il_patto(t: TestContext) -> void:
	var s := _world()
	var band := _band(s)
	var a := _hunter(s)
	s.route_pacts.append({"tipo": "caccia", "fazione": A, "rotta": "prova", "banda": band.id, "regione": "ID_MEZZA",
		"fino_a": s.year + 2, "premio": 100})
	var ctx := AiContext.build(s, AiRules.load_file(AiRules.DEFAULT_PATH), "")
	var plan := AiPlan.create(ctx, A, AiProfiles.effective(ctx, A))
	AiThreat.build(plan)
	AiBands.plan(plan)
	t.assert_false(a.hunt.is_empty(), "l'esercito va a caccia: %s" % str(ctx.rejections))
	t.assert_false(s.at_war(A, B), "senza guerra")
