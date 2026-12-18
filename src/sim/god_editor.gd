class_name GodEditor
extends RefCounted
## Editor del Dio Imperatore (richiesta di Federico del 17/12/2026, sul modello della console god di ENDLESS STAR): nella
## modalita' Auror (triplo clic sul logo, ADR-068) il giocatore puo' cambiare quasi tutto lo stato della partita. Qui le
## operazioni sui regni, sulle province e sulla diplomazia; eserciti, personaggi e agenti in GodEditorForces. Ogni funzione
## e' un comando come quelli di GameCommands ({"ok", "errore"} piu' "messaggio" se riesce), agisce solo sullo stato
## dinamico (che i salvataggi tengono gia') e non tocca i dati dei file. Fuori dalla modalita' Auror tutto si rifiuta.
## Le modifiche ignorano di proposito costi, requisiti e limiti di epoca (salvo «Costruisci tutto il possibile», che li
## rispetta): e' la volonta' del Dio Imperatore.

const REVEAL := "svela_mappa"   ## chiave di GameState.god: vero = tutta la mappa visibile al giocatore
const TREASURY_MAX := 9_999_999
const RELATIONS := ["guerra", "pace", "alleanza", "tregua"]
const TRUCE_YEARS := 10


## Vero se l'editor e' disponibile: modalita' Auror attiva e partita non storica.
static func available(s: GameState) -> bool:
	return s != null and Scenario.auror and s.scenario != Scenario.STORICO


static func ok(message: String, extra: Dictionary = {}) -> Dictionary:
	var r := GameCommands.success(extra)
	r["messaggio"] = message
	return r


static func _guard(s: GameState) -> String:
	return "" if available(s) else Lang.t("L'editor del Dio Imperatore esiste solo nella modalità Auror.")


static func _faction(s: GameState, faction_id: String) -> FactionState:
	return s.faction(SimUtil.norm(faction_id)) if s != null else null


# --- regni ---------------------------------------------------------------------------------------------------------------


static func set_treasury(s: GameState, faction_id: String, amount: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var f := _faction(s, faction_id)
	if f == null:
		return GameCommands.failure(Lang.t("Fazione sconosciuta: %s") % faction_id)
	f.treasury = clampi(amount, -TREASURY_MAX, TREASURY_MAX)
	return ok(Lang.t("Tesoro di %s: %d denari.") % [SimUtil.faction_label(f.id), f.treasury])


static func add_treasury(s: GameState, faction_id: String, delta: int) -> Dictionary:
	var f := _faction(s, faction_id)
	if f == null:
		return set_treasury(s, faction_id, 0)
	return set_treasury(s, f.id, f.treasury + delta)


static func set_excommunicated(s: GameState, faction_id: String, on: bool) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var f := _faction(s, faction_id)
	if f == null:
		return GameCommands.failure(Lang.t("Fazione sconosciuta: %s") % faction_id)
	f.excommunicated = on
	if on:
		f.excommunication_year = s.year
	return ok(Lang.t("%s scomunicata.") % SimUtil.faction_label(f.id) if on else Lang.t("Scomunica di %s tolta.") % SimUtil.faction_label(f.id))


## Mostra (o nasconde di nuovo) tutta la mappa al giocatore: eserciti, flotte e agenti di tutti (Visibility).
static func set_reveal(s: GameState, on: bool) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	if on:
		s.god[REVEAL] = true
	else:
		s.god.erase(REVEAL)
	return ok(Lang.t("Tutta la mappa è visibile.") if on else Lang.t("Nebbia di guerra ripristinata."))


static func reveals(s: GameState) -> bool:
	return s != null and bool(s.god.get(REVEAL, false)) and available(s)


## La fazione sparisce: le sue province vanno ai ribelli, eserciti, flotte e agenti si sciolgono, i personaggi muoiono.
## Il giocatore non si cancella.
static func destroy_faction(s: GameState, faction_id: String) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var f := _faction(s, faction_id)
	if f == null or f.id == GameState.REBEL:
		return GameCommands.failure(Lang.t("Questa fazione non si può cancellare."))
	if f.is_player:
		return GameCommands.failure(Lang.t("Non puoi cancellare la tua fazione."))
	for p in s.provinces_of(f.id):
		_give_province(s, p, GameState.REBEL)
	for a in s.armies_of(f.id):
		_drop_army(s, a)
	for ag in s.agents_of(f.id):
		s.remove_agent(ag)
	for c in s.characters_of(f.id):
		c.alive = false
		c.death_year = s.year
		c.death_cause = "volonta_divina"
		c.army = 0
	for other in s.factions:
		if other.id != f.id:
			_clear_relation(s, f.id, other.id)
	f.alive = false
	s.invalidate_commanders()
	WarProcessor.refresh_sieges(s)
	return ok(Lang.t("%s è stata cancellata dalla storia.") % SimUtil.faction_label(f.id))


# --- province ------------------------------------------------------------------------------------------------------------


static func _province(s: GameState, province_id: String) -> ProvinceState:
	return s.province(SimUtil.norm(province_id)) if s != null else null


## Cambia il proprietario della provincia senza conquista: niente danni agli edifici, assedio tolto, code svuotate, le
## guarnigioni del vecchio proprietario escono dal castello. Una fazione morta torna in vita.
static func set_province_owner(s: GameState, province_id: String, faction_id: String) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var p := _province(s, province_id)
	var f := _faction(s, faction_id)
	if p == null:
		return GameCommands.failure(Lang.t("Provincia sconosciuta: %s") % province_id)
	if f == null:
		return GameCommands.failure(Lang.t("Fazione sconosciuta: %s") % faction_id)
	if p.owner == f.id:
		return ok(Lang.t("%s è già di %s.") % [_region_label(s, p.id), SimUtil.faction_label(f.id)])
	_give_province(s, p, f.id)
	WarProcessor.refresh_sieges(s)
	WarProcessor.destroyed_factions(s)
	return ok(Lang.t("%s passa a %s.") % [_region_label(s, p.id), SimUtil.faction_label(f.id)])


static func _give_province(s: GameState, p: ProvinceState, owner_id: String) -> void:
	var previous := p.owner
	p.owner = owner_id
	s.note_owner_change(p.id, previous, owner_id)
	p.building_queue.clear()
	p.unit_queue.clear()
	p.loyalty_owner = owner_id
	s.sieges.erase(p.id)
	for a in s.armies:
		if a.region == p.id and not a.is_fleet and a.faction != owner_id:
			a.in_castle = false
			a.assault_ordered = false
	var f := s.faction(owner_id)
	if f != null:
		f.alive = true
		f.dead_years = 0


## Livello di una famiglia di edifici (0 = demolito), senza costi ne' requisiti. Il livello si ferma al massimo della famiglia.
static func set_building_level(s: GameState, province_id: String, family_id: String, level: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var p := _province(s, province_id)
	if p == null:
		return GameCommands.failure(Lang.t("Provincia sconosciuta: %s") % province_id)
	var family := s.buildings.get_family(family_id) if s.buildings != null else null
	if family == null:
		return GameCommands.failure(Lang.t("Edificio sconosciuto: %s") % family_id)
	var lv := clampi(level, 0, family.level_count())
	p.set_level(family.id, lv)
	for i in range(p.building_queue.size() - 1, -1, -1):
		if p.building_queue[i].key == family.id:
			p.building_queue.remove_at(i)
	if lv == 0:
		return ok(Lang.t("%s demolito a %s.") % [family.id, _region_label(s, p.id)])
	return ok(Lang.t("%s al livello %d a %s.") % [family.get_level(lv).token, lv, _region_label(s, p.id)])


## Costruisce subito, gratis, tutto quello che il proprietario potrebbe mettere in coda, un livello dopo l'altro (con i
## requisiti, la religione, le risorse e le invenzioni delle regole normali). Restituisce anche "livelli" costruiti.
static func build_everything(s: GameState, province_id: String) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var p := _province(s, province_id)
	if p == null:
		return GameCommands.failure(Lang.t("Provincia sconosciuta: %s") % province_id)
	var f := s.faction(p.owner)
	if f == null:
		return GameCommands.failure(Lang.t("Provincia senza proprietario."))
	var treasury := f.treasury
	var queue := p.building_queue.duplicate()
	p.building_queue.clear()
	f.treasury = TREASURY_MAX
	var built := 0
	var grew := true
	while grew:
		grew = false
		for family in s.buildings.families:
			if bool(GameCommands.can_queue_building(s, f.id, p.id, family.id)["ok"]):
				p.set_level(family.id, p.level_of(family.id) + 1)
				built += 1
				grew = true
	f.treasury = treasury
	for item in queue:
		if s.buildings.get_family(item.key) != null and s.buildings.get_family(item.key).get_level(p.level_of(item.key) + 1) != null:
			p.building_queue.append(item)
	return ok(Lang.t("Costruiti %d livelli a %s.") % [built, _region_label(s, p.id)], {"livelli": built})


static func set_tax(s: GameState, province_id: String, level: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var p := _province(s, province_id)
	if p == null:
		return GameCommands.failure(Lang.t("Provincia sconosciuta: %s") % province_id)
	p.tax_level = clampi(level, 0, 4)
	return ok(Lang.t("Tassa di %s: %s.") % [_region_label(s, p.id), CampaignUiText.tax_name(p.tax_level)])


## Lealta' mostrata della provincia (0-200); il fine anno la ricalcola con le regole.
static func set_loyalty(s: GameState, province_id: String, value: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var p := _province(s, province_id)
	if p == null:
		return GameCommands.failure(Lang.t("Provincia sconosciuta: %s") % province_id)
	p.loyalty = clampi(value, 0, 200)
	return ok(Lang.t("Lealtà di %s: %d.") % [_region_label(s, p.id), p.loyalty])


## Converte la provincia: `percent` della religione scelta, il resto diviso tra le altre in proporzione.
static func set_religion(s: GameState, province_id: String, religion: String, percent: float = 100.0) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var p := _province(s, province_id)
	if p == null:
		return GameCommands.failure(Lang.t("Provincia sconosciuta: %s") % province_id)
	var rel := religion.to_upper()
	if not ProvinceState.RELIGIONS.has(rel):
		return GameCommands.failure(Lang.t("Religione sconosciuta: %s") % religion)
	var pct := clampf(percent, 0.0, 100.0)
	var others := 0.0
	for key in p.religions:
		if key != rel:
			others += float(p.religions[key])
	var values := {}
	for key in ProvinceState.RELIGIONS:
		if key == rel:
			values[key] = pct
		elif others > 0.0:
			values[key] = float(p.religions.get(key, 0.0)) / others * (100.0 - pct)
		else:
			values[key] = 0.0
	p.religions = ProvinceState.normalize_religions(values)
	return ok(Lang.t("%s: %d%% %s.") % [_region_label(s, p.id), roundi(pct), CampaignUiReligion.religion_label(rel)])


static func set_zeal(s: GameState, province_id: String, value: int) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var p := _province(s, province_id)
	if p == null:
		return GameCommands.failure(Lang.t("Provincia sconosciuta: %s") % province_id)
	p.zeal = clampi(value, 0, 100)
	return ok(Lang.t("Zelo di %s: %d.") % [_region_label(s, p.id), p.zeal])


## Aggiunge (o toglie, con `on` falso) una merce o un giacimento alla provincia (ProvinceState.extra_goods).
static func set_good(s: GameState, province_id: String, good: String, on: bool) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var p := _province(s, province_id)
	if p == null:
		return GameCommands.failure(Lang.t("Provincia sconosciuta: %s") % province_id)
	var key := good.strip_edges().to_upper()
	if key == "":
		return GameCommands.failure(Lang.t("Merce non valida."))
	var goods := PackedStringArray(p.extra_goods)
	if on and not goods.has(key):
		goods.append(key)
	elif not on:
		var i := goods.find(key)
		if i >= 0:
			goods.remove_at(i)
	p.extra_goods = goods
	return ok(Lang.t("Merci di %s aggiornate.") % _region_label(s, p.id))


## Toglie l'assedio della provincia (gli assedianti restano in campo; il fine anno puo' ricominciarlo).
static func lift_siege(s: GameState, province_id: String) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var p := _province(s, province_id)
	if p == null or not s.sieges.has(p.id):
		return GameCommands.failure(Lang.t("Nessun assedio da togliere."))
	s.sieges.erase(p.id)
	for a in s.armies:
		if a.region == p.id:
			a.assault_ordered = false
	return ok(Lang.t("Assedio di %s tolto.") % _region_label(s, p.id))


# --- diplomazia ----------------------------------------------------------------------------------------------------------


## Impone tra due fazioni guerra, pace, alleanza o tregua (TRUCE_YEARS anni), qualunque sia il rapporto di prima.
static func set_relation(s: GameState, faction_a: String, faction_b: String, kind: String) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var a := _faction(s, faction_a)
	var b := _faction(s, faction_b)
	if a == null or b == null or a.id == b.id:
		return GameCommands.failure(Lang.t("Scegli due fazioni diverse."))
	if not RELATIONS.has(kind):
		return GameCommands.failure(Lang.t("Rapporto sconosciuto: %s") % kind)
	_clear_relation(s, a.id, b.id)
	match kind:
		"guerra":
			s.declare_war(a.id, b.id)
		"alleanza":
			s.form_alliance(a.id, b.id)
		"tregua":
			s.make_truce(a.id, b.id, s.year + TRUCE_YEARS)
	return ok(Lang.t("%s e %s: %s.") % [SimUtil.faction_label(a.id), SimUtil.faction_label(b.id), Lang.t(kind)])


## Pace tra tutte le fazioni (alleanze e tregue restano).
static func universal_peace(s: GameState) -> Dictionary:
	var g := _guard(s)
	if g != "":
		return GameCommands.failure(g)
	var n := s.wars.size()
	for key in s.wars.keys():
		var pair := GameState.pair_of(str(key))
		if pair.size() == 2:
			s.end_war(pair[0], pair[1])
	return ok(Lang.t("Pace universale: %d guerre concluse.") % n)


static func _clear_relation(s: GameState, a: String, b: String) -> void:
	s.end_war(a, b)
	s.break_alliance(a, b)
	s.break_truce(a, b)


# --- aiuti ---------------------------------------------------------------------------------------------------------------


static func _region_label(s: GameState, region_id: String) -> String:
	return WarProcessor.region_label(s, region_id)


## Scioglie un esercito o una flotta: i suoi personaggi restano liberi nella regione (come il congedo).
static func _drop_army(s: GameState, a: Army) -> void:
	for c in s.characters_in(a.id):
		c.army = 0
		c.region = a.region
	s.remove_army(a)
	s.invalidate_commanders()
