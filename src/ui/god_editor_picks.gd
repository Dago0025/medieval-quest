class_name GodEditorPicks
extends RefCounted
## Voci dei selettori dell'editor del Dio Imperatore (17/12/2026): [{"id", "testo", "gruppo"}] per SearchSelect. Funzioni pure.


static func factions(s: GameState, include_dead := true) -> Array:
	var out: Array = []
	for f in s.factions:
		if not f.alive and not include_dead:
			continue
		out.append({"id": f.id, "testo": CampaignUiText.faction_name(f.id), "gruppo": Lang.t("In vita") if f.alive else Lang.t("Scomparse")})
	return out


static func provinces(s: GameState) -> Array:
	var out: Array = []
	for p in s.provinces:
		out.append({"id": p.id, "testo": CampaignUiText.region_name(s, p.id), "gruppo": CampaignUiText.faction_name(p.owner)})
	return out


## Province e zone di mare (per spostare eserciti e flotte).
static func regions(s: GameState, sea: bool) -> Array:
	var out: Array = []
	for r in (s.campaign.sea_regions() if sea else s.campaign.land_regions()):
		out.append({"id": r.id, "testo": CampaignUiText.region_name(s, r.id), "gruppo": Lang.t("Mari") if sea else Lang.t("Province")})
	return out


static func armies(s: GameState) -> Array:
	var out: Array = []
	for a in s.armies:
		if a.stacks.is_empty():
			continue
		out.append({"id": str(a.id), "testo": army_label(s, a), "gruppo": CampaignUiText.faction_name(a.faction)})
	return out


## "Flotta a Mare del Nord · 4 navi · Ammiraglio" oppure "Armata a Sassonia · 12 unità · Darkos I".
static func army_label(s: GameState, a: Army) -> String:
	var where := CampaignUiText.region_name(s, a.region)
	var kind := Lang.t("Flotta") if a.is_fleet else Lang.t("Armata")
	var parts := Lang.t("%d navi") % a.stacks.size() if a.is_fleet else Lang.t("%d unità") % a.stacks.size()
	var c := s.commander_of(a.id)
	var who := " · " + c.full_name() if c != null else ""
	return Lang.t("%s a %s · %s") % [kind, where, parts] + who


static func characters(s: GameState) -> Array:
	var out: Array = []
	for c in s.characters:
		if not c.alive:
			continue
		out.append({"id": str(c.id), "testo": "%s (%s)" % [c.full_name(), CampaignUiText.role_label(c.role)],
			"gruppo": CampaignUiText.faction_name(c.faction)})
	return out


static func agents(s: GameState) -> Array:
	var out: Array = []
	for a in s.agents:
		out.append({"id": str(a.id), "testo": "%s · %s" % [CampaignUiAgents.title(a), CampaignUiText.region_name(s, a.region)],
			"gruppo": CampaignUiText.faction_name(a.faction)})
	return out


## Unita' di terra o navi (per creare eserciti e aggiungere pile), gruppo = tipo (fanteria, cavalleria...).
static func units(s: GameState, ships: bool) -> Array:
	var out: Array = []
	var list := s.units.ships() if ships else s.units.military()
	for u in list:
		if u.is_agent() or u.is_ship() != ships:
			continue
		out.append({"id": u.id, "testo": CampaignUiText.unit_name(u.id), "gruppo": _type_group(u.type_name)})
	return out


static func _type_group(type_name: String) -> String:
	match type_name:
		"INFANTRY":
			return Lang.t("Fanteria")
		"CAVALRY":
			return Lang.t("Cavalleria")
		"MISSILE", "MISSILE_CAVALRY":
			return Lang.t("Tiratori")
		"ARTILLERY", "SIEGE":
			return Lang.t("Artiglieria")
		"SHIP":
			return Lang.t("Navi")
	return Lang.t("Altre")


static func agent_types(s: GameState) -> Array:
	var out: Array = []
	var seen := {}
	for u in s.units.agents():
		if seen.has(u.type_name) or (not AgentState.is_recruitable_type(u.type_name) and u.type_name != AgentState.PRINCESS):
			continue
		seen[u.type_name] = true
		out.append({"id": u.type_name, "testo": CampaignUiAgents.type_label(u.type_name),
			"gruppo": Lang.t("Religiosi") if AgentState.is_religious_type(u.type_name) else Lang.t("Agenti")})
	return out


static func buildings(s: GameState) -> Array:
	var out: Array = []
	for b in s.buildings.families:
		if b.levels.is_empty():
			continue
		out.append({"id": b.id, "testo": CampaignUiText.building_name(s, b.id, 1), "gruppo": ""})
	return out


static func vnv_chains(s: GameState) -> Array:
	var out: Array = []
	for chain in s.rules.vnv.order:
		out.append({"id": chain, "testo": CampaignUiText.vnv_name(s, chain), "gruppo": ""})
	return out


static func religions() -> Array:
	var out: Array = []
	for r in ProvinceState.RELIGIONS:
		out.append({"id": r, "testo": CampaignUiReligion.religion_label(r), "gruppo": ""})
	return out


static func relations() -> Array:
	return [{"id": "guerra", "testo": Lang.t("Guerra"), "gruppo": ""}, {"id": "pace", "testo": Lang.t("Pace"), "gruppo": ""},
		{"id": "alleanza", "testo": Lang.t("Alleanza"), "gruppo": ""}, {"id": "tregua", "testo": Lang.t("Tregua"), "gruppo": ""}]
