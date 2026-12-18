class_name GodEditorForces
extends RefCounted
## Editor del Dio Imperatore (17/12/2026), seconda parte: eserciti, flotte, personaggi e agenti. Stesse regole di
## GodEditor: solo in modalita' Auror, comandi {"ok", "errore", "messaggio"}, solo stato dinamico.

const MAX_WEAPON := 4
const MAX_ARMOUR := 4
const IMMORTAL_AGE := 999


static func _guard(s: GameState) -> String:
	return "" if GodEditor.available(s) else Lang.t("L'editor del Dio Imperatore esiste solo nella modalità Auror.")


static func _fail(text: String) -> Dictionary:
	return GameCommands.failure(text)


static func _army(s: GameState, army_id: int) -> Army:
	return s.army(army_id) if s != null else null


static func _is_sea(s: GameState, region_id: String) -> bool:
	var r := s.campaign.region(SimUtil.norm(region_id))
	return r != null and r.is_sea


# --- eserciti e flotte ---------------------------------------------------------------------------------------------------


## Nuovo esercito (unita' di terra, in una provincia) o nuova flotta (navi, in una zona di mare) con `count` pile del tipo
## scelto, a organico pieno e alla esperienza indicata. Restituisce "esercito" (id).
static func spawn_army(s: GameState, faction_id: String, region_id: String, unit_id: String, count: int = 1, valour: int = 0) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var f := s.faction(SimUtil.norm(faction_id))
	if f == null:
		return _fail(Lang.t("Fazione sconosciuta: %s") % faction_id)
	var unit := s.units.get_unit(unit_id) if s.units != null else null
	if unit == null or unit.is_agent():
		return _fail(Lang.t("Unità sconosciuta: %s") % unit_id)
	var region := s.campaign.region(SimUtil.norm(region_id))
	if region == null:
		return _fail(Lang.t("Regione sconosciuta: %s") % region_id)
	var fleet := unit.is_ship()
	if fleet != region.is_sea:
		return _fail(Lang.t("Le navi stanno in mare, le truppe a terra."))
	var a := s.create_army(f.id, region.id, fleet)
	var n := clampi(count, 1, s.rules.max_stacks)
	for i in n:
		a.stacks.append(s.new_stack(f.id, unit.id, unit.men, clampi(valour, 0, s.rules.combat.valour_max)))
	f.alive = true
	GeneralUnits.sync_armies(s, [a])
	WarProcessor.refresh_sieges(s)
	return GodEditor.ok(Lang.t("%s: %d × %s a %s.") % [SimUtil.faction_label(f.id), n, CampaignUiText.unit_name(unit.id),
		WarProcessor.region_label(s, region.id)], {"esercito": a.id})


## Aggiunge pile a un esercito (fino al limite di pile per esercito).
static func add_stacks(s: GameState, army_id: int, unit_id: String, count: int = 1, valour: int = 0) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var a := _army(s, army_id)
	if a == null:
		return _fail(Lang.t("Esercito sconosciuto."))
	var unit := s.units.get_unit(unit_id)
	if unit == null or unit.is_agent() or unit.is_ship() != a.is_fleet:
		return _fail(Lang.t("Unità non adatta a questo esercito."))
	var room := s.rules.max_stacks - a.stacks.size()
	if room <= 0:
		return _fail(Lang.t("L'esercito ha già %d unità.") % s.rules.max_stacks)
	var n := clampi(count, 1, room)
	for i in n:
		a.stacks.append(s.new_stack(a.faction, unit.id, unit.men, clampi(valour, 0, s.rules.combat.valour_max)))
	GeneralUnits.sync_armies(s, [a])
	return GodEditor.ok(Lang.t("Aggiunte %d unità (%s).") % [n, CampaignUiText.unit_name(unit.id)])


## Uomini, esperienza, armi e armatura di una pila (i valori -1 restano come sono).
static func edit_stack(s: GameState, army_id: int, index: int, men: int = -1, valour: int = -1, weapon: int = -1, armour: int = -1) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var a := _army(s, army_id)
	if a == null or index < 0 or index >= a.stacks.size():
		return _fail(Lang.t("Unità sconosciuta."))
	var st := a.stacks[index]
	if men >= 0:
		st.men = clampi(men, 1, maxi(1, StackMerge.full_men(s, st)) * 4)
	if valour >= 0:
		st.value = clampi(valour, 0, s.rules.combat.valour_max)
	if weapon >= 0:
		st.weapon = clampi(weapon, 0, MAX_WEAPON)
	if armour >= 0:
		st.armour = clampi(armour, 0, MAX_ARMOUR)
	return GodEditor.ok(Lang.t("%s aggiornata.") % CampaignUiText.unit_name(st.unit_id))


static func remove_stack(s: GameState, army_id: int, index: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var a := _army(s, army_id)
	if a == null or index < 0 or index >= a.stacks.size():
		return _fail(Lang.t("Unità sconosciuta."))
	if a.stacks.size() == 1:
		return remove_army(s, army_id)
	var st := a.stacks[index]
	if st.general != 0:
		var c := s.character(st.general)
		if c != null and c.army == a.id:
			return _fail(Lang.t("È l'unità del generale: togli l'intero esercito o cambia comandante."))
	a.stacks.remove_at(index)
	GeneralUnits.sync_armies(s, [a])
	return GodEditor.ok(Lang.t("Unità tolta."))


## Tutte le pile a organico pieno, esperienza massima, armi e armatura d'oro.
static func empower_army(s: GameState, army_id: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var a := _army(s, army_id)
	if a == null:
		return _fail(Lang.t("Esercito sconosciuto."))
	for st in a.stacks:
		st.men = maxi(st.men, StackMerge.full_men(s, st))
		st.value = s.rules.combat.valour_max
		st.weapon = MAX_WEAPON
		st.armour = MAX_ARMOUR
	return GodEditor.ok(Lang.t("Esercito al massimo della forza."))


## L'esercito scompare (i generali restano liberi nella regione).
static func remove_army(s: GameState, army_id: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var a := _army(s, army_id)
	if a == null:
		return _fail(Lang.t("Esercito sconosciuto."))
	GodEditor._drop_army(s, a)
	WarProcessor.refresh_sieges(s)
	return GodEditor.ok(Lang.t("Esercito dissolto."))


## Sposta subito l'esercito (terra -> provincia, flotta -> zona di mare), senza percorso ne' battaglie: le battaglie, se ci
## sono nemici, si combattono a fine anno come sempre.
static func teleport_army(s: GameState, army_id: int, region_id: String) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var a := _army(s, army_id)
	var region := s.campaign.region(SimUtil.norm(region_id))
	if a == null or region == null:
		return _fail(Lang.t("Esercito o regione sconosciuti."))
	if region.is_sea != a.is_fleet:
		return _fail(Lang.t("Le flotte vanno in mare, gli eserciti a terra."))
	a.region = region.id
	a.path = PackedStringArray()
	a.sea_route = PackedStringArray()
	a.in_castle = false
	a.assault_ordered = false
	a.map_spot = Vector2.INF
	a.map_spot_region = ""
	for c in s.characters_in(a.id):
		c.region = region.id
	WarProcessor.refresh_sieges(s)
	return GodEditor.ok(Lang.t("Esercito trasportato a %s.") % WarProcessor.region_label(s, region.id))


## L'esercito passa a un'altra fazione con il suo comandante (come una corruzione riuscita, senza la provincia).
static func set_army_owner(s: GameState, army_id: int, faction_id: String) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var a := _army(s, army_id)
	var f := s.faction(SimUtil.norm(faction_id))
	if a == null or f == null:
		return _fail(Lang.t("Esercito o fazione sconosciuti."))
	var commander := s.commander_of(a.id)
	if commander != null and commander.role == Character.ROLE_LEADER:
		return _fail(Lang.t("Il sovrano non cambia bandiera."))
	a.in_castle = false
	AgentProcessor.transfer_army(s, a, f.id)
	f.alive = true
	s.invalidate_commanders()
	return GodEditor.ok(Lang.t("L'esercito ora serve %s.") % SimUtil.faction_label(f.id))


# --- personaggi ----------------------------------------------------------------------------------------------------------


static func _character(s: GameState, character_id: int) -> Character:
	var c := s.character(character_id) if s != null else null
	return c if c != null and c.alive else null


## Attributo di base (command, dread, piety, acumen, loyalty, influence) entro il massimo delle regole.
static func set_attribute(s: GameState, character_id: int, attr: String, value: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var c := _character(s, character_id)
	if c == null:
		return _fail(Lang.t("Personaggio sconosciuto."))
	if not [Character.ATTR_COMMAND, Character.ATTR_DREAD, Character.ATTR_PIETY, Character.ATTR_ACUMEN,
			Character.ATTR_LOYALTY, Character.ATTR_INFLUENCE].has(attr):
		return _fail(Lang.t("Attributo sconosciuto: %s") % attr)
	c.set_base_value(attr, CharacterFactory.clamp_attr(s, value))
	s.invalidate_commanders()
	return GodEditor.ok(Lang.t("%s aggiornato.") % c.full_name())


## Tutti gli attributi al massimo.
static func max_character(s: GameState, character_id: int) -> Dictionary:
	var c := _character(s, character_id)
	if c == null:
		return _fail(_guard(s) if _guard(s) != "" else Lang.t("Personaggio sconosciuto."))
	for attr in [Character.ATTR_COMMAND, Character.ATTR_PIETY, Character.ATTR_ACUMEN, Character.ATTR_LOYALTY, Character.ATTR_INFLUENCE]:
		var r := set_attribute(s, character_id, attr, s.rules.dynasty.max_attribute)
		if not bool(r["ok"]):
			return r
	return GodEditor.ok(Lang.t("%s al massimo in ogni dote.") % c.full_name())


static func set_age(s: GameState, character_id: int, age: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var c := _character(s, character_id)
	if c == null:
		return _fail(Lang.t("Personaggio sconosciuto."))
	c.birth_year = s.year - clampi(age, 0, 150)
	return GodEditor.ok(Lang.t("%s ha ora %d anni.") % [c.full_name(), c.age(s.year)])


## Immortale = non muore mai di vecchiaia (soglia di vecchiaia IMMORTAL_AGE); falso = soglia ricalcolata con le regole.
static func set_immortal(s: GameState, character_id: int, on: bool) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var c := _character(s, character_id)
	if c == null:
		return _fail(Lang.t("Personaggio sconosciuto."))
	c.old_age = IMMORTAL_AGE if on else CharacterFactory.roll_old_age(s, c.royal_blood, s.rng)
	return GodEditor.ok(Lang.t("%s non morirà di vecchiaia.") % c.full_name() if on else Lang.t("%s torna mortale.") % c.full_name())


static func is_immortal(c: Character) -> bool:
	return c != null and c.old_age >= IMMORTAL_AGE


static func rename_character(s: GameState, character_id: int, forename: String, surname: String = "") -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var c := _character(s, character_id)
	var clean := forename.strip_edges().substr(0, 40)
	if c == null or clean == "":
		return _fail(Lang.t("Nome non valido."))
	c.forename = clean
	c.surname = surname.strip_edges().substr(0, 40)
	return GodEditor.ok(Lang.t("Ora si chiama %s.") % c.full_name())


## Vizio o virtu': `level` 0 la toglie, altrimenti la fissa a quel livello (entro i livelli della catena).
static func set_vnv(s: GameState, character_id: int, chain: String, level: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var c := _character(s, character_id)
	if c == null:
		return _fail(Lang.t("Personaggio sconosciuto."))
	var key := chain.strip_edges().to_lower()
	if not s.rules.vnv.has_chain(key):
		return _fail(Lang.t("Vizio o virtù sconosciuto: %s") % chain)
	var lv := clampi(level, 0, s.rules.vnv.level_count(key))
	if lv == 0:
		c.vnv.erase(key)
	else:
		c.vnv[key] = lv
	s.invalidate_commanders()
	return GodEditor.ok(Lang.t("%s: %s.") % [c.full_name(), CampaignUiText.vnv_name(s, key)])


## Nuovo generale nella provincia, libero (senza esercito). Restituisce "personaggio".
static func spawn_general(s: GameState, faction_id: String, region_id: String) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var f := s.faction(SimUtil.norm(faction_id))
	var region := s.campaign.region(SimUtil.norm(region_id))
	if f == null or region == null or region.is_sea:
		return _fail(Lang.t("Serve una fazione e una provincia di terra."))
	var c := CharacterFactory.make_general(s, f.id, region.id, s.year, s.rng)
	if c == null:
		return _fail(Lang.t("Generale non creato."))
	c.region = region.id
	return GodEditor.ok(Lang.t("%s entra al servizio di %s.") % [c.full_name(), SimUtil.faction_label(f.id)], {"personaggio": c.id})


## Il personaggio muore. Il sovrano no: la successione ha regole sue e si fa a fine anno.
static func kill_character(s: GameState, character_id: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var c := _character(s, character_id)
	if c == null:
		return _fail(Lang.t("Personaggio sconosciuto."))
	if c.role == Character.ROLE_LEADER:
		return _fail(Lang.t("Il sovrano non si tocca da qui."))
	DynastyProcessor.release_title(s, c, "perso", false)
	c.office = ""
	c.alive = false
	c.death_year = s.year
	c.death_cause = "volonta_divina"
	var army := s.army(c.army)
	c.army = 0
	if army != null:
		for st in army.stacks:
			if st.general == c.id:
				st.general = 0
	s.invalidate_commanders()
	return GodEditor.ok(Lang.t("%s non c'è più.") % c.full_name())


# --- agenti --------------------------------------------------------------------------------------------------------------


## Nuovo agente del tipo (EMISSARY, SPY, ASSASSIN, BISHOP...) nella regione, adulto, al valore indicato. Restituisce "agente".
static func spawn_agent(s: GameState, faction_id: String, region_id: String, type_name: String, valour: int = -1) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var f := s.faction(SimUtil.norm(faction_id))
	var region := s.campaign.region(SimUtil.norm(region_id))
	if f == null or region == null or region.is_sea:
		return _fail(Lang.t("Serve una fazione e una provincia di terra."))
	var unit: UnitType = null
	for u in s.units.agents():
		if u.type_name == type_name.to_upper():
			unit = u
			break
	if unit == null:
		return _fail(Lang.t("Tipo di agente sconosciuto: %s") % type_name)
	var a := s.create_agent(f.id, region.id, unit.id, unit.type_name, s.year)
	a.birth_year = s.year - AgentAging.start_age(s, a)
	var max_v := s.rules.agents.max_valour
	a.valour = clampi(valour if valour >= 0 else max_v, 0, max_v)
	a.name = AgentProcessor.agent_name(s, a)
	return GodEditor.ok(Lang.t("%s (%s) a %s.") % [a.name, CampaignUiText.unit_name(unit.id), WarProcessor.region_label(s, region.id)],
		{"agente": a.id})


static func set_agent_valour(s: GameState, agent_id: int, valour: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var a := s.agent(agent_id)
	if a == null:
		return _fail(Lang.t("Agente sconosciuto."))
	a.valour = clampi(valour, 0, s.rules.agents.max_valour)
	return GodEditor.ok(Lang.t("%s: valore %d.") % [a.name, a.valour])


static func teleport_agent(s: GameState, agent_id: int, region_id: String) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var a := s.agent(agent_id)
	var region := s.campaign.region(SimUtil.norm(region_id))
	if a == null or region == null or region.is_sea:
		return _fail(Lang.t("Agente o provincia sconosciuti."))
	a.region = region.id
	a.path = PackedStringArray()
	a.sea_route = PackedStringArray()
	a.destination = ""
	a.mission = {}
	a.map_spot = Vector2.INF
	a.map_spot_region = ""
	return GodEditor.ok(Lang.t("%s è a %s.") % [a.name, WarProcessor.region_label(s, region.id)])


static func remove_agent(s: GameState, agent_id: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return _fail(g)
	var a := s.agent(agent_id)
	if a == null:
		return _fail(Lang.t("Agente sconosciuto."))
	s.remove_agent(a)
	return GodEditor.ok(Lang.t("%s congedato per sempre.") % a.name)
