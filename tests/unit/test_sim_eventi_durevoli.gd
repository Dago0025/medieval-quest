extends RefCounted
## Effetti durevoli degli eventi storici (EventModifiers, richiesta di Federico del 10/12/2026: «gli eventi molto raramente
## hanno un impatto»).

const E := preload("res://tests/unit/event_world.gd")


func _lasting(e: EventRules.HistoricalEvent, key: String, value: int, years: int) -> void:
	e.lasting.append({"chiave": key, "valore": value, "anni": years})


func test_effetto_durevole_sulle_regioni_e_scadenza(t: TestContext) -> void:
	var s := E.world()
	var e := E.add_history(s, 1, 1000, 1000, EventRules.EFFECT_NONE, 0, "", ["ID_NORD1"])
	_lasting(e, "commercio", 20, 3)
	_lasting(e, "lealta", 10, 3)
	E.run_year(s)
	t.assert_eq(s.event_modifiers.size(), 2)
	t.assert_eq(LegendarySites.region_factor(s, "ID_NORD1", "commercio"), 1.2, "commercio +20%")
	t.assert_eq(LegendarySites.region_factor(s, "ID_NORD2", "commercio"), 1.0, "solo la regione citata")
	t.assert_eq(int(ProvinceProcessor.loyalty_terms(s, s.province("ID_NORD1"))["eventi"]), 10, "termine «eventi» della lealta'")
	t.assert_eq(LegendarySites.region_int(s, "ID_NORD1", "lealta"), 0, "la lealta' non passa dai luoghi (niente doppio conto)")
	var found := E.events_of(s, GameState.EV_HISTORICAL)
	var lasting: Array = found[0]["durevoli"]
	t.assert_eq(lasting.size(), 2)
	t.assert_eq(str((lasting[0] as Dictionary)["chiave"]), "commercio")
	t.assert_true(CampaignUiEvents.effect_line(s, found[0]).contains("commercio +20% per 3 anni"), CampaignUiEvents.effect_line(s, found[0]))
	s.year = 1003
	E.run_year(s)
	t.assert_eq(LegendarySites.region_factor(s, "ID_NORD1", "commercio"), 1.2, "vale fino all'anno 1003 compreso")
	s.year = 1004
	E.run_year(s)
	t.assert_true(s.event_modifiers.is_empty(), "scaduti")
	t.assert_eq(LegendarySites.region_factor(s, "ID_NORD1", "commercio"), 1.0)


func test_effetto_durevole_della_fazione_segue_le_sue_province(t: TestContext) -> void:
	var s := E.world()
	var e := E.add_history(s, 1, 1000, 1000, EventRules.EFFECT_NONE, 0, "FN_DELTA")
	_lasting(e, "reddito", 10, 10)
	E.run_year(s)
	t.assert_eq(LegendarySites.region_factor(s, "ID_DELTA1", "reddito"), 1.1)
	t.assert_eq(LegendarySites.region_factor(s, "ID_ROMA", "reddito"), 1.0, "altre fazioni no")
	s.province("ID_ROMA").owner = "FN_DELTA"
	t.assert_eq(LegendarySites.region_factor(s, "ID_ROMA", "reddito"), 1.1, "anche le province prese dopo")
	s.province("ID_DELTA1").owner = GameState.REBEL
	t.assert_eq(LegendarySites.region_factor(s, "ID_DELTA1", "reddito"), 1.0, "i ribelli non ne godono")


func test_gli_effetti_durevoli_si_salvano(t: TestContext) -> void:
	var s := E.world()
	var e := E.add_history(s, 1, 1000, 1000, EventRules.EFFECT_NONE, 0, "", ["ID_NORD1", "ID_NORD2"])
	_lasting(e, "agricoltura", -15, 5)
	E.run_year(s)
	var data: Dictionary = JSON.parse_string(JSON.stringify(EventProcessor.save_data(s)))
	var back := E.world()
	EventProcessor.load_data(back, data)
	t.assert_eq(back.event_modifiers, s.event_modifiers, "andata e ritorno")
	t.assert_eq(typeof((back.event_modifiers[0] as Dictionary)["fino_a"]), TYPE_INT)
	EventProcessor.load_data(back, {"accaduti": {}})
	t.assert_true(back.event_modifiers.is_empty(), "salvataggi vecchi: nessun effetto durevole")


func test_regole_leggono_durevoli_e_scartano_quelli_sbagliati(t: TestContext) -> void:
	var r := EventRules.new()
	var path := "user://prova_durevoli.cfg"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("[evento_00]\nindice=0\nanno_da=1100\neffetto=\"nessuno\"\ndurevoli=[\"commercio:20:15\", \"volare:1:1\", \"lealta:x:3\"]\n")
	f.close()
	var problems := r.load_history(path)
	t.assert_eq(r.historical(0).lasting.size(), 1)
	t.assert_eq(r.historical(0).lasting[0], {"chiave": "commercio", "valore": 20, "anni": 15})
	t.assert_eq(problems.size(), 2, "due voci non valide segnalate")


func test_ogni_evento_reale_ha_un_impatto(t: TestContext) -> void:
	var r := EventRules.load_file()
	t.assert_true(r.history.size() > 0)
	for e in r.history:
		if e.index == r.black_death_event:
			continue   # la Peste Nera ha il suo effetto
		t.assert_true(e.effect != EventRules.EFFECT_NONE or not e.lasting.is_empty(), "l'evento %d (%s) ha un effetto" % [e.index, e.key])
		t.assert_false(e.lasting.is_empty(), "l'evento %d (%s) ha un effetto durevole" % [e.index, e.key])
