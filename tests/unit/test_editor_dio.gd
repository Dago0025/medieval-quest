extends RefCounted
## Editor del Dio Imperatore (GodEditor, GodEditorForces, 17/12/2026): solo in modalita' Auror, ogni comando cambia lo stato
## come promesso e le modifiche sopravvivono al salvataggio. Mondo: agent_world.gd.

const W := preload("res://tests/unit/agent_world.gd")


func _world() -> GameState:
	Scenario.auror = true
	var s := W.world()
	s.scenario = Scenario.AUROR
	return s


func test_fuori_dalla_modalita_auror_tutto_si_rifiuta(t: TestContext) -> void:
	var s := _world()
	s.scenario = Scenario.STORICO
	t.assert_false(GodEditor.available(s))
	var r := GodEditor.set_treasury(s, W.A, 5000)
	t.assert_false(bool(r["ok"]))
	t.assert_false(bool(GodEditorForces.spawn_army(s, W.A, W.BASSA, "Spearmen", 2)["ok"]))
	t.assert_false(GodEditor.available(null))


func test_tesoro_e_scomunica(t: TestContext) -> void:
	var s := _world()
	t.assert_true(bool(GodEditor.set_treasury(s, W.B, 12345)["ok"]))
	t.assert_eq(s.faction(W.B).treasury, 12345)
	GodEditor.add_treasury(s, W.B, -345)
	t.assert_eq(s.faction(W.B).treasury, 12000)
	GodEditor.set_excommunicated(s, W.B, true)
	t.assert_true(s.faction(W.B).excommunicated)
	GodEditor.set_excommunicated(s, W.B, false)
	t.assert_false(s.faction(W.B).excommunicated)


func test_la_provincia_cambia_padrone_senza_danni_e_senza_assedio(t: TestContext) -> void:
	var s := _world()
	var p := s.province(W.MEZZA)
	var before := p.buildings.duplicate()
	var r := GodEditor.set_province_owner(s, W.MEZZA, W.A)
	t.assert_true(bool(r["ok"]), str(r))
	t.assert_eq(p.owner, W.A)
	t.assert_eq(p.buildings, before, "nessun edificio perso")
	t.assert_false(s.sieges.has(W.MEZZA))
	var beta_army := W.land_army(s, W.B, W.MEZZA)
	if beta_army != null:
		t.assert_false(beta_army.in_castle, "la guarnigione del vecchio padrone esce dal castello")


func test_una_fazione_morta_torna_in_vita_con_una_provincia(t: TestContext) -> void:
	var s := _world()
	t.assert_true(bool(GodEditor.destroy_faction(s, W.G)["ok"]))
	t.assert_false(s.faction(W.G).alive)
	t.assert_true(s.provinces_of(W.G).is_empty())
	t.assert_true(s.armies_of(W.G).is_empty())
	GodEditor.set_province_owner(s, W.SOLA, W.G)
	t.assert_true(s.faction(W.G).alive)


func test_il_giocatore_non_si_cancella(t: TestContext) -> void:
	var s := _world()
	s.faction(W.A).is_player = true
	t.assert_false(bool(GodEditor.destroy_faction(s, W.A)["ok"]))


func test_edifici_a_mano_e_tutto_il_costruibile(t: TestContext) -> void:
	var s := _world()
	var p := s.province(W.BASSA)
	var family: BuildingType = s.buildings.families[0]
	var r := GodEditor.set_building_level(s, W.BASSA, family.id, 99)
	t.assert_true(bool(r["ok"]), str(r))
	t.assert_eq(p.level_of(family.id), family.level_count(), "si ferma al massimo")
	GodEditor.set_building_level(s, W.BASSA, family.id, 0)
	t.assert_eq(p.level_of(family.id), 0)
	var treasury := s.faction(W.A).treasury
	var all := GodEditor.build_everything(s, W.BASSA)
	t.assert_true(bool(all["ok"]))
	t.assert_true(int(all["livelli"]) > 0, "qualcosa si costruisce")
	t.assert_eq(s.faction(W.A).treasury, treasury, "gratis")
	t.assert_eq(int(GodEditor.build_everything(s, W.BASSA)["livelli"]), 0, "la seconda volta non resta nulla")


func test_religione_tassa_lealta_zelo_merci(t: TestContext) -> void:
	var s := _world()
	var p := s.province(W.ALTA)
	GodEditor.set_religion(s, W.ALTA, "MUSLIM", 80.0)
	t.assert_eq(p.majority_religion(), "MUSLIM")
	t.assert_true(absf(p.religion_pct("MUSLIM") - 80.0) < 1.0, str(p.religions))
	GodEditor.set_tax(s, W.ALTA, 9)
	t.assert_eq(p.tax_level, 4)
	GodEditor.set_loyalty(s, W.ALTA, 150)
	t.assert_eq(p.loyalty, 150)
	GodEditor.set_zeal(s, W.ALTA, 77)
	t.assert_eq(p.zeal, 77)
	GodEditor.set_good(s, W.ALTA, "gold", true)
	t.assert_true(p.extra_goods.has("GOLD"))
	GodEditor.set_good(s, W.ALTA, "GOLD", false)
	t.assert_false(p.extra_goods.has("GOLD"))
	t.assert_false(bool(GodEditor.set_religion(s, W.ALTA, "NESSUNA")["ok"]))


func test_diplomazia_imposta_e_pace_universale(t: TestContext) -> void:
	var s := _world()
	GodEditor.set_relation(s, W.A, W.B, "guerra")
	t.assert_true(s.at_war(W.A, W.B))
	GodEditor.set_relation(s, W.A, W.B, "alleanza")
	t.assert_false(s.at_war(W.A, W.B))
	t.assert_true(s.is_allied(W.A, W.B))
	GodEditor.set_relation(s, W.A, W.B, "tregua")
	t.assert_false(s.is_allied(W.A, W.B))
	t.assert_eq(s.truce_until(W.A, W.B), s.year + GodEditor.TRUCE_YEARS)
	GodEditor.set_relation(s, W.A, W.G, "guerra")
	GodEditor.set_relation(s, W.B, W.G, "guerra")
	GodEditor.universal_peace(s)
	t.assert_true(s.wars.is_empty())
	t.assert_false(bool(GodEditor.set_relation(s, W.A, W.A, "guerra")["ok"]))


func test_nuovo_esercito_e_nuova_flotta_al_posto_giusto(t: TestContext) -> void:
	var s := _world()
	var r := GodEditorForces.spawn_army(s, W.B, W.SOLA, "Spearmen", 3, 2)
	t.assert_true(bool(r["ok"]), str(r))
	var a := s.army(int(r["esercito"]))
	t.assert_eq(a.stacks.size(), 3)
	t.assert_eq(a.region, W.SOLA)
	t.assert_true(a.stacks[0].value >= 2)
	t.assert_false(bool(GodEditorForces.spawn_army(s, W.B, W.NORD, "Spearmen")["ok"]), "fanti in mare no")
	var ship := ""
	for u in s.units.ships():
		ship = u.id
		break
	if ship != "":
		var f := GodEditorForces.spawn_army(s, W.B, W.NORD, ship, 2)
		t.assert_true(bool(f["ok"]), str(f))
		t.assert_true(s.army(int(f["esercito"])).is_fleet)
		t.assert_false(bool(GodEditorForces.spawn_army(s, W.B, W.BASSA, ship)["ok"]), "navi a terra no")


func test_pile_modificate_potenziate_e_tolte(t: TestContext) -> void:
	var s := _world()
	var a := s.army(int(GodEditorForces.spawn_army(s, W.A, W.BASSA, "Spearmen", 2)["esercito"]))
	GodEditorForces.add_stacks(s, a.id, "Spearmen", 99)
	t.assert_eq(a.stacks.size(), s.rules.max_stacks, "fino al limite di pile")
	GodEditorForces.edit_stack(s, a.id, 0, 10, 3, 2, 1)
	t.assert_eq(a.stacks[0].men, 10)
	t.assert_eq(a.stacks[0].value, 3)
	t.assert_eq(a.stacks[0].weapon, 2)
	t.assert_eq(a.stacks[0].armour, 1)
	GodEditorForces.empower_army(s, a.id)
	t.assert_eq(a.stacks[0].value, s.rules.combat.valour_max)
	t.assert_eq(a.stacks[0].weapon, GodEditorForces.MAX_WEAPON)
	t.assert_true(a.stacks[0].men >= StackMerge.full_men(s, a.stacks[0]))
	var n := a.stacks.size()
	GodEditorForces.remove_stack(s, a.id, 1)
	t.assert_eq(a.stacks.size(), n - 1)


func test_teletrasporto_cambio_bandiera_e_scioglimento(t: TestContext) -> void:
	var s := _world()
	var a := s.army(int(GodEditorForces.spawn_army(s, W.A, W.BASSA, "Spearmen", 2)["esercito"]))
	t.assert_true(bool(GodEditorForces.teleport_army(s, a.id, W.ORTO)["ok"]))
	t.assert_eq(a.region, W.ORTO)
	t.assert_false(bool(GodEditorForces.teleport_army(s, a.id, W.NORD)["ok"]), "un esercito non va in mare")
	GodEditorForces.set_army_owner(s, a.id, W.G)
	t.assert_eq(a.faction, W.G)
	GodEditorForces.remove_army(s, a.id)
	t.assert_true(s.army(a.id) == null)


func test_il_generale_resta_libero_se_l_esercito_sparisce(t: TestContext) -> void:
	var s := _world()
	var a := W.land_army(s, W.A, W.BASSA)
	var c := s.commander_of(a.id)
	GodEditorForces.remove_army(s, a.id)
	if c != null:
		t.assert_eq(c.army, 0)
		t.assert_eq(c.region, W.BASSA)
		t.assert_true(c.alive)


func test_personaggi_doti_eta_immortalita_nome_vizi(t: TestContext) -> void:
	var s := _world()
	var c := s.leader_of(W.A)
	GodEditorForces.set_attribute(s, c.id, Character.ATTR_COMMAND, 999)
	t.assert_eq(c.command, s.rules.dynasty.max_attribute)
	GodEditorForces.max_character(s, c.id)
	t.assert_eq(c.acumen, s.rules.dynasty.max_attribute)
	GodEditorForces.set_age(s, c.id, 30)
	t.assert_eq(c.age(s.year), 30)
	GodEditorForces.set_immortal(s, c.id, true)
	t.assert_true(GodEditorForces.is_immortal(c))
	GodEditorForces.rename_character(s, c.id, "Darkos")
	t.assert_eq(c.forename, "Darkos")
	var chain := s.rules.vnv.order[0]
	GodEditorForces.set_vnv(s, c.id, chain, 2)
	t.assert_eq(int(c.vnv.get(chain, 0)), 2)
	GodEditorForces.set_vnv(s, c.id, chain, 0)
	t.assert_false(c.vnv.has(chain))
	t.assert_false(bool(GodEditorForces.kill_character(s, c.id)["ok"]), "il sovrano non si uccide da qui")


func test_nuovo_generale_e_morte(t: TestContext) -> void:
	var s := _world()
	var r := GodEditorForces.spawn_general(s, W.A, W.BASSA)
	t.assert_true(bool(r["ok"]), str(r))
	var c := s.character(int(r["personaggio"]))
	t.assert_eq(c.faction, W.A)
	t.assert_true(bool(GodEditorForces.kill_character(s, c.id)["ok"]))
	t.assert_false(c.alive)


func test_agenti_creati_spostati_potenziati_e_congedati(t: TestContext) -> void:
	var s := _world()
	var r := GodEditorForces.spawn_agent(s, W.A, W.BASSA, "EMISSARY")
	t.assert_true(bool(r["ok"]), str(r))
	var ag := s.agent(int(r["agente"]))
	t.assert_eq(ag.valour, s.rules.agents.max_valour, "senza valore: il massimo")
	t.assert_true(ag.name != "")
	GodEditorForces.set_agent_valour(s, ag.id, 1)
	t.assert_eq(ag.valour, 1)
	GodEditorForces.teleport_agent(s, ag.id, W.ORTO)
	t.assert_eq(ag.region, W.ORTO)
	GodEditorForces.remove_agent(s, ag.id)
	t.assert_true(s.agent(ag.id) == null)
	t.assert_false(bool(GodEditorForces.spawn_agent(s, W.A, W.BASSA, "DRAGO")["ok"]))


func test_svela_la_mappa_solo_al_giocatore_e_resta_nel_salvataggio(t: TestContext) -> void:
	var s := _world()
	s.faction(W.A).is_player = true
	var normal := Visibility.visible_regions(s, W.A).size()
	var normal_b := Visibility.visible_regions(s, W.B).size()
	GodEditor.set_reveal(s, true)
	var all := Visibility.visible_regions(s, W.A).size()
	t.assert_true(all > normal, "%d > %d" % [all, normal])
	t.assert_eq(Visibility.visible_regions(s, W.B).size(), normal_b, "le altre fazioni non vedono di piu'")
	var d := SaveGame.to_dict(s)
	t.assert_true(d.has("dio"), "la voce del Dio Imperatore e' nel salvataggio")
	GodEditor.set_reveal(s, false)
	t.assert_eq(Visibility.visible_regions(s, W.A).size(), normal)
	t.assert_false(SaveGame.to_dict(s).has("dio"), "senza modifiche niente voce")


## 18/12/2026: con l'ombra di guerra tolta il giocatore conosce le truppe altrui ovunque (non edifici e rendite).
func test_svela_la_mappa_mostra_le_truppe_ovunque(t: TestContext) -> void:
	var s := _world()
	s.faction(W.A).is_player = true
	var far := ""
	for r in s.campaign.regions:
		if not r.is_sea and not SpyIntel.watches_region(s, W.A, r.id) and not SpyIntel.has_spy(s, W.A, r.id):
			far = r.id
			break
	t.assert_true(far != "", "una regione lontana dal giocatore")
	var r := GodEditorForces.spawn_army(s, W.B, far, "Spearmen", 1)
	t.assert_true(bool(r["ok"]), str(r))
	var army := s.army(int(r["esercito"]))
	t.assert_false(SpyIntel.knows_army(s, W.A, army), "di norma da lontano non si sa nulla")
	GodEditor.set_reveal(s, true)
	t.assert_true(SpyIntel.knows_army(s, W.A, army), "con la mappa svelata si'")
	t.assert_true(SpyIntel.watches_region(s, W.A, far), "anche le guarnigioni")
	t.assert_false(SpyIntel.god_sees(s, W.B), "le altre fazioni no")
	GodEditor.set_reveal(s, false)
	t.assert_false(SpyIntel.knows_army(s, W.A, army), "si torna alla nebbia")
