class_name SteppeHorde
extends RefCounted
## Orda della steppa (12/12/2026, richiesta di Federico): come la crociata e il jihad si arruola dalla coda di una provincia,
## ma solo dai popoli delle steppe (`data/regole/orda_steppa.cfg [orda] fazioni`). Alla fine della coda nasce un'armata delle
## migliori cavallerie della fazione e la fazione entra in modalita' Orda per `durata` anni (`FactionState.steppe_horde_until`,
## salvato «orda_steppa»): la cavalleria e' piu' forte e meno cara, gli edifici piu' cari e piu' lenti. I bonus passano dai
## tratti temporanei di `FactionTraits` (`apply_traits`, al caricamento e a ogni cambio). Una alla volta, anche per l'IA
## (`AiCrusades.plan_horde`). PROVVISORIO.

const PATH := "res://data/regole/orda_steppa.cfg"
const UNIT_ID := "SteppeHorde"
const TYPE := "STEPPE_HORDE"
const KIND := "orda"
const TRAIT_KEYS := ["forza_cavalleria", "costo_cavalleria", "costo_edifici", "anni_edifici"]

static var _cfg: ConfigFile = null


static func reset() -> void:
	_cfg = null


static func _ensure() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)
	return _cfg


static func value(key: String, fallback: Variant) -> Variant:
	return _ensure().get_value("orda", key, fallback)


static func factions() -> PackedStringArray:
	var out := PackedStringArray()
	for f in value("fazioni", []):
		out.append(str(f).strip_edges().to_upper())
	return out


static func is_steppe(faction_id: String) -> bool:
	return factions().has(faction_id.strip_edges().to_upper())


static func is_unit(unit: UnitType) -> bool:
	return unit != null and unit.type_name == TYPE


## Testi dell'unita' (nome, singolare, descrizione) nella lingua del gioco; "" per ogni altra unita'.
static func text(unit_id: String, key: String) -> String:
	if unit_id.to_lower() != UNIT_ID.to_lower():
		return ""
	if Lang.is_english():
		var en := str(value(key + "_en", ""))
		if en != "":
			return en
	return str(value(key, ""))


## Aggiunge l'unita' «SteppeHorde» alla tabella, dalla riga del modello (la crociata).
static func append_to(table: UnitProdLoader.UnitTable) -> void:
	if table == null or table.has_unit(UNIT_ID) or factions().is_empty():
		return
	var model := table.get_unit(str(value("modello", "Crusade")))
	if model == null:
		table.errors.append("Orda della steppa: modello %s non trovato" % value("modello", "Crusade"))
		return
	var joined := ", ".join(factions())
	var cells := {
		UnitProdLoader.COL_NAME: UNIT_ID,
		UnitProdLoader.COL_TYPE: TYPE,
		UnitProdLoader.COL_COST: str(int(value("costo", 1500))),
		UnitProdLoader.COL_SUPPORT: "0",
		UnitProdLoader.COL_TIME: str(int(value("anni", 2))),
		UnitProdLoader.COL_REQUIRES: "",
		UnitProdLoader.COL_PERIODS: UnitType.ALL_PERIODS,
		UnitProdLoader.COL_FACTIONS: joined,
		UnitProdLoader.COL_REGIONS: "",
		UnitProdLoader.COL_CULTURES: "",
		51: joined,
	}
	var u := UnitProdLoader.build_row(ScenarioFilter.patch_row(model.raw, cells), table.units.size(), table)
	if u != null:
		table.add(u)


## Vero se la fazione e' in modalita' Orda.
static func active(state: GameState, faction_id: String) -> bool:
	var f := state.faction(faction_id) if state != null else null
	return f != null and f.steppe_horde_until > 0


## Perche' la fazione non puo' chiamare l'Orda ("" se puo').
static func launch_problem(state: GameState, faction_id: String, check_queue: bool = true) -> String:
	var f := state.faction(faction_id)
	if f == null or not f.alive:
		return Lang.t("Fazione sconosciuta o non attiva: %s") % faction_id
	if not is_steppe(f.id):
		return Lang.t("L'Orda e' solo dei popoli delle steppe: %s non lo e'") % SimUtil.faction_label(f.id)
	if f.steppe_horde_until > 0:
		return Lang.t("%s ha gia' un'Orda attiva (fino al %d)") % [SimUtil.faction_label(f.id), f.steppe_horde_until]
	if check_queue and state.units != null:
		for p in state.provinces_of(f.id):
			for item in p.unit_queue:
				if is_unit(state.units.get_unit(item.key)):
					return Lang.t("%s ha gia' un'Orda in coda a %s") % [SimUtil.faction_label(f.id), p.id]
	return ""


## Tratti temporanei di tutte le fazioni in modalita' Orda (e via quelli delle altre).
static func apply_traits(state: GameState) -> void:
	if state == null or state.rules == null or state.rules.traits == null:
		return
	var traits := state.rules.traits
	for f in state.factions:
		if f.steppe_horde_until > 0:
			var bonus := {}
			for key in TRAIT_KEYS:
				var v: Variant = value(key, 0)
				bonus[key] = int(v) if FactionTraits.INT_KEYS.has(key) else float(v)
			traits.temporary[f.id] = bonus
		else:
			traits.temporary.erase(f.id)


## Cavallerie per l'armata dell'Orda: le reclutabili dalla fazione nella provincia (fazione, epoca, regione, cultura), dalla
## piu' cara; se non ce ne sono, le cavallerie della fazione in qualunque provincia.
static func horde_units(state: GameState, faction_id: String, province_id: String, count: int = 3) -> Array[UnitType]:
	var region := state.campaign.region(province_id)
	var found: Array[UnitType] = []
	for strict in [true, false]:
		for u in state.units.military():
			if not u.is_cavalry() or u.unique or u.elite or not u.recruitable_by(faction_id) or not u.available_in_period(state.era):
				continue
			if strict and region != null and (not u.allows_region(region.id) or not u.allows_culture(GameCommands.culture_key(region.culture))):
				continue
			if not found.has(u):
				found.append(u)
		if not found.is_empty():
			break
	found.sort_custom(func(a: UnitType, b: UnitType) -> bool: return a.cost > b.cost if a.cost != b.cost else a.id < b.id)
	return found.slice(0, count)


## Fine della coda: modalita' Orda per `durata` anni e un'armata di cavalieri nella provincia.
static func start(state: GameState, province: ProvinceState, unit: UnitType, errors: Array[String]) -> void:
	var f := state.faction(province.owner)
	if f == null:
		errors.append("Orda in %s: fazione sconosciuta" % province.id)
		return
	var years := maxi(1, int(value("durata", 10)))
	f.steppe_horde_until = state.year + years
	apply_traits(state)
	var units := horde_units(state, f.id, province.id)
	var army_id := 0
	var stacks := 0
	if not units.is_empty():
		var army := state.create_army(f.id, province.id, false)
		var pattern := [0, 0, 1, 0, 0, 2]
		stacks = clampi(int(value("pile", 12)), 1, maxi(1, state.rules.max_stacks))
		for i in stacks:
			var u: UnitType = units[mini(int(pattern[i % pattern.size()]), units.size() - 1)]
			var st := state.new_stack(f.id, u.id, u.men)
			TroopUpgrades.equip_recruit(state, st, province)
			army.stacks.append(st)
		army_id = army.id
	state.add_event(GameState.EV_STEPPE_HORDE, {
		"fazione": f.id, "provincia": province.id, "regione": province.id, "esercito": army_id, "pile": stacks, "fino_a": f.steppe_horde_until,
		"testo": Lang.t("%s chiama l'Orda a %s: %d pile di cavalieri in sella. Fino al %d la cavalleria e' piu' forte e meno cara, gli edifici piu' cari e lenti.") % [
			SimUtil.faction_label(f.id), WarProcessor.region_label(state, province.id), stacks, f.steppe_horde_until],
	})


## Fine anno, dopo il reclutamento: le Orde scadute finiscono (e le fazioni estinte la perdono).
static func process_year(state: GameState) -> void:
	var changed := false
	for f in state.factions:
		if f.steppe_horde_until <= 0:
			continue
		if not f.alive or state.year >= f.steppe_horde_until:
			f.steppe_horde_until = 0
			changed = true
			if f.alive:
				state.add_event(GameState.EV_STEPPE_HORDE_END, {"fazione": f.id,
					"testo": Lang.t("L'Orda di %s si scioglie: i clan tornano ai pascoli.") % SimUtil.faction_label(f.id)})
	if changed:
		apply_traits(state)
