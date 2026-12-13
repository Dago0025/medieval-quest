extends RefCounted
## Vecchiaia degli agenti (ADR-214, AgentAging): eta' di partenza e di arruolamento, soglia, morte con evento e carica
## lasciata, principesse escluse. Mondo di prova di agent_world.gd.

const W := preload("res://tests/unit/agent_world.gd")


func test_regole_dal_file(t: TestContext) -> void:
	var r := AgentRules.load_file()
	t.assert_eq(r.old_age, 55)
	t.assert_true(r.recruit_age_min <= r.recruit_age_max)


func test_ogni_agente_ha_un_eta_adulta(t: TestContext) -> void:
	var s := W.world()
	for a in s.agents:
		var age := AgentAging.age_of(s, a)
		if a.type_name == AgentState.PRINCESS and a.character_id != 0:
			t.assert_eq(age, -1, "le principesse invecchiano col personaggio")
			continue
		t.assert_true(age >= s.rules.agents.min_plausible_age and age <= 100, "%s: %d anni" % [a.type_name, age])
	var envoy := W.add_agent(s, W.A, W.ALTA, AgentState.EMISSARY, 3)
	envoy.birth_year = s.year + 1
	AgentAging.ensure_birth(s, envoy)
	var age2 := AgentAging.age_of(s, envoy)
	t.assert_true(age2 >= s.rules.agents.recruit_age_min and age2 <= s.rules.agents.recruit_age_max, "nato all'arruolamento: eta' adulta")
	t.assert_eq(CampaignUiAgents.agent_age(s, envoy), age2, "la scheda mostra l'eta'")


func test_giovani_non_muoiono_vecchi_si(t: TestContext) -> void:
	var s := W.world()
	var young := W.add_agent(s, W.A, W.ALTA, AgentState.EMISSARY, 3)
	young.birth_year = s.year - 30
	t.assert_eq(AgentAging.death_chance(s, young, 30), 0.0)
	var old := W.add_agent(s, W.A, W.ALTA, AgentState.SPY, 3)
	old.birth_year = s.year - 90   # 90 anni: oltre ogni soglia
	t.assert_true(AgentAging.death_chance(s, old, 90) > 0.5)
	s.rules.agents.old_age_divisor = 1.0   # morte certa oltre la soglia, per la prova
	var old_id := old.id
	AgentAging.process(s)
	t.assert_true(s.agent(old_id) == null, "il vecchio muore")
	t.assert_true(s.agent(young.id) != null, "il giovane resta")
	var ev := W.events_of(s, GameState.EV_AGENT_OLD_AGE)
	t.assert_eq(ev.size(), 1)
	t.assert_eq(int(ev[0]["agente"]), old_id)
	t.assert_true(CampaignUiText.format_event(s, ev[0]).contains(Lang.t("muore di vecchiaia")))


func test_chi_muore_lascia_la_carica(t: TestContext) -> void:
	var s := W.world()
	var o := CampaignData.OfficeDef.new()
	o.faction = W.A
	o.building = "chancellery"
	o.display_name = "Cancelliere"
	s.campaign.offices.append(o)
	s.province(W.ALTA).set_level("CHANCELLERY", 1)
	var envoy := W.add_agent(s, W.A, W.ALTA, AgentState.EMISSARY, 3)
	envoy.birth_year = s.year - 90
	t.assert_true(OfficeHolders.assign(s, W.A, OfficeHolders.HOLDER_AGENT, envoy.id, "chancellery"))
	AgentAging.process(s)
	t.assert_true(OfficeHolders.holder(s, W.A, "chancellery").is_empty(), "carica vacante")
	var lost := false
	for e in W.events_of(s, GameState.EV_OFFICE_CHANGED):
		lost = lost or str(e.get("azione", "")) == "perso"
	t.assert_true(lost, "evento della carica perduta")


func test_partita_e_salvataggio_invariati(t: TestContext) -> void:
	var s := W.world()
	var a := W.add_agent(s, W.A, W.ALTA, AgentState.EMISSARY, 3)
	a.birth_year = 960
	t.assert_eq(AgentState.from_dict(a.to_dict()).birth_year, 960, "l'anno di nascita si salva")
