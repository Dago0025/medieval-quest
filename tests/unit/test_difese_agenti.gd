extends RefCounted
## Difese contro spie e assassini (ADR-215, AgentDefenses) e longevita' degli agenti Auror. Mondo di prova di agent_world.gd.

const W := preload("res://tests/unit/agent_world.gd")


func _general_with_army(s: GameState, men_stacks: int) -> Character:
	var a := s.create_army(W.B, W.MEZZA, false)
	for i in men_stacks:
		a.stacks.append(UnitStack.new("Spearmen", 100, 0))
	var c := s.create_character(W.B)
	c.role = Character.ROLE_GENERAL
	c.birth_year = 960
	c.forename = "Scortato"
	c.army = a.id
	return c


func test_la_scorta_protegge_re_e_generali(t: TestContext) -> void:
	var s := W.world()
	var alone := _general_with_army(s, 1)
	var escorted := _general_with_army(s, 12)
	var t_alone := {"tipo": AgentMissions.TARGET_CHARACTER, "id": alone.id}
	var t_esc := {"tipo": AgentMissions.TARGET_CHARACTER, "id": escorted.id}
	t.assert_eq(AgentDefenses.protection_steps(s, t_alone), 0, "100 uomini: nessun gradino")
	t.assert_eq(AgentDefenses.protection_steps(s, t_esc), s.rules.agents.guard_men_max, "1.200 uomini: scorta al massimo")
	t.assert_true(AgentMissions.kill_step(s, 6, t_esc) < AgentMissions.kill_step(s, 6, t_alone), "con la scorta il colpo e' piu' difficile")


func test_il_castello_protegge_solo_chi_e_al_riparo(t: TestContext) -> void:
	var s := W.world()
	var c := _general_with_army(s, 1)
	s.province(W.MEZZA).set_level(s.rules.combat.castle_family, 8)
	var target := {"tipo": AgentMissions.TARGET_CHARACTER, "id": c.id}
	t.assert_eq(int(AgentDefenses.assassination(s, target)["castello"]), 0, "esercito in campo aperto: niente mura")
	s.army(c.army).in_castle = true
	t.assert_eq(int(AgentDefenses.assassination(s, target)["castello"]), 8)
	t.assert_eq(AgentDefenses.protection_steps(s, target), 2, "castello 8: due gradini")
	var envoy := W.add_agent(s, W.B, W.MEZZA, AgentState.EMISSARY, 2)
	t.assert_eq(AgentDefenses.protection_steps(s, {"tipo": AgentMissions.TARGET_AGENT, "id": envoy.id}), 2, "agente in casa sua: le mura")
	var abroad := W.add_agent(s, W.B, W.ALTA, AgentState.EMISSARY, 2)
	t.assert_eq(AgentDefenses.protection_steps(s, {"tipo": AgentMissions.TARGET_AGENT, "id": abroad.id}), 0, "agente all'estero: nessuna")


func test_le_difese_frenano_le_spie(t: TestContext) -> void:
	var s := W.world()
	var base := AgentMissions.spy_chance(s, AgentMissions.SABOTAGE, 5)
	var free := AgentMissions.spy_chance(s, AgentMissions.SABOTAGE, 5, W.MEZZA)
	s.province(W.MEZZA).set_level(s.rules.combat.castle_family, 10)
	s.province(W.MEZZA).set_level(s.rules.agents.border_fort_family, 2)
	var walled := AgentMissions.spy_chance(s, AgentMissions.SABOTAGE, 5, W.MEZZA)
	t.assert_true(free <= base)
	t.assert_true(walled < free, "castello e torri abbassano la probabilita'")
	t.assert_true(walled >= minf(base, s.rules.agents.spy_p_min))
	t.assert_true(AgentDefenses.describe(s, AgentMissions.SABOTAGE, W.MEZZA).contains(Lang.t("castello liv. %d") % 10))


func test_gli_agenti_auror_vivono_molto_piu_a_lungo(t: TestContext) -> void:
	var s := W.world()
	var a := W.add_agent(s, AurorUnits.faction(), W.ALTA, AgentState.SPY, 3)
	var b := W.add_agent(s, W.B, W.ALTA, AgentState.SPY, 3)
	var was := Scenario.auror
	Scenario.set_auror(true)
	var t_auror := AgentAging.threshold(s, a)
	Scenario.set_auror(false)
	var t_plain := AgentAging.threshold(s, a)
	Scenario.set_auror(was)
	t.assert_true(t_auror - t_plain == s.rules.agents.auror_extra_years, "anni in piu' agli Auror")
	Scenario.set_auror(true)
	t.assert_true(AgentAging.threshold(s, b) < t_auror, "le altre fazioni no")
	Scenario.set_auror(was)


## ADR-216: gli ammiragli invecchiano; chi muore lascia la flotta a un successore con un altro nome e la carica vacante.
func test_gli_ammiragli_invecchiano_e_vengono_sostituiti(t: TestContext) -> void:
	var s := W.world()
	var f := s.create_army(W.A, W.NORD, true)
	if f.admiral.is_empty():
		f.admiral = Admirals.new_admiral(s, f)
	var age := Admirals.age_of(s, f)
	t.assert_true(age >= s.rules.agents.recruit_age_min and age <= s.rules.agents.recruit_age_max + 5, "ammiraglio adulto: %d" % age)
	var old_name := str(f.admiral["nome"])
	f.admiral["nascita"] = s.year - 95
	f.admiral["stelle"] = 6
	s.rules.agents.old_age_divisor = 1.0
	Admirals.old_age(s)
	t.assert_true(str(f.admiral["nome"]) != old_name, "un successore con un altro nome")
	t.assert_true(int(f.admiral["stelle"]) < 6, "il successore riparte dalle stelle iniziali")
	t.assert_true(Admirals.age_of(s, f) < 60)
	t.assert_eq(W.events_of(s, GameState.EV_AGENT_OLD_AGE).size(), 1)
