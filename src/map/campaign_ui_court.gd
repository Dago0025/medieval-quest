class_name CampaignUiCourt
extends RefCounted
## Dati della Corte nella veste moderna (ADR-174, tavole «Consiglio», «Dinastia» e «Generali» della proposta del
## 30/11/2026): seggi del consiglio e candidati, linea di successione e principesse, tabella dei comandanti con filtri e
## ordinamento. Solo dati: le viste sono in CourtView.

const TAB_COUNCIL := "consiglio"
const TAB_DYNASTY := "dinastia"
const TAB_GENERALS := "generali"
const TABS := [[TAB_COUNCIL, "Consiglio"], [TAB_DYNASTY, "Dinastia"], [TAB_GENERALS, "Generali"]]

## Filtri della tabella dei generali: chiave e nome.
const FILTERS := [["tutti", "Tutti"], ["comando", "Al comando"], ["governatori", "Governatori"], ["carica", "Con carica"],
	["liberi", "Senza incarico"]]
## Colonne ordinabili: chiave, titolo, verso (true = dal piu' alto).
const SORTS := [["nome", "Personaggio", false], ["incarico", "Titolo o carica", false], ["comando", "Comando", true],
	["acume", "Acume", true], ["pieta", "Pietà", true], ["terrore", "Terrore", true], ["eta", "Età", false],
	["dove", "Dove", false], ["vinte", "Vinte · perse", true]]
const DEFAULT_SORT := "acume"


# --- consiglio -------------------------------------------------------------------------------------------------------

## Sala del consiglio: {"capo": id, "sinistra": [...], "destra": [...] (CampaignUiText.council_seats), "voci": office_rows,
## "assegnate", "totale", "vacanti", "da_sbloccare"}.
static func council(state: GameState, faction_id: String) -> Dictionary:
	var hall := CampaignUiText.council_seats(state, faction_id)
	var rows := CampaignUiText.office_rows(state, faction_id)
	var assigned := 0
	var vacant := 0
	var locked := 0
	for r in rows:
		if int(r["titolare"]) > 0 or not (r.get("titolare_altro", {}) as Dictionary).is_empty():
			assigned += 1
		elif str(r["provincia"]) != "":
			vacant += 1
		else:
			locked += 1
	hall["voci"] = rows
	hall["assegnate"] = assigned
	hall["totale"] = rows.size()
	hall["vacanti"] = vacant
	hall["da_sbloccare"] = locked
	return hall


## Seggio scelto all'apertura: quello richiesto se esiste, altrimenti il primo con una sede (il piu' alto), altrimenti il primo.
static func pick_seat(rows: Array, wanted: String) -> String:
	for r in rows:
		if str(r["edificio"]) == wanted:
			return wanted
	for r in rows:
		if str(r["provincia"]) != "":
			return str(r["edificio"])
	return str(rows[0]["edificio"]) if not rows.is_empty() else ""


static func seat_row(rows: Array, building: String) -> Dictionary:
	for r in rows:
		if str(r["edificio"]) == building:
			return r
	return {}


## Candidati a una carica (stesso ordine del selettore, CampaignUiText.office_choices): {"qui": [...], "altrove": [...]}; ogni
## voce {"personaggio", "meta" (eta' e dove), "stats" (acume e terrore), "nota" (in blu: carica da lasciare o titolo che
## resta), "titolato"}.
static func candidates(state: GameState, faction_id: String, building: String, seat_region: String) -> Dictionary:
	var here: Array[Dictionary] = []
	var away: Array[Dictionary] = []
	for item in CampaignUiText.office_choices(state, faction_id, building, seat_region):
		var c: Character = item["personaggio"]
		var note := ""
		if c.office != "":
			note = Lang.t("lascerebbe: %s") % CampaignUiText.office_name(state, c)
		elif c.title != "":
			note = Lang.t("ha già un titolo: lo conserva")
		var entry := {"personaggio": c, "meta": "%s · %s" % [Lang.t("%d anni") % c.age(state.year), whereabouts(state, c, true)],
			"stats": Lang.t("acume %d · terrore %d") % [attr(state, c, Character.ATTR_ACUMEN), attr(state, c, Character.ATTR_DREAD)],
			"nota": note, "titolato": c.office != "" or c.title != ""}
		if bool(item["qui"]):
			here.append(entry)
		else:
			away.append(entry)
	# ADR-213: prima ammiragli, ecclesiastici o ambasciatori, se la carica li preferisce
	var preferred: Array[Dictionary] = []
	for e in OfficeHolders.candidates(state, faction_id, building):
		var note := Lang.t("lascerebbe: %s") % DynastyProcessor.office_label(state, faction_id, str(e["carica"])) if str(e["carica"]) != "" else ""
		preferred.append({"altro": e, "meta": CampaignUiText.region_name(state, str(e["regione"])), "stats": CampaignUiText.holder_value_text(e),
			"nota": note, "titolato": note != ""})
	return {"qui": here, "altrove": away, "preferiti": preferred,
		"gruppo_preferiti": OfficeHolders.kind_label(OfficeHolders.preferred_kind(state, building))}


# --- personaggi in comune ----------------------------------------------------------------------------------------------

static func attr(state: GameState, c: Character, key: String) -> int:
	return c.effective(key, state.rules, state.campaign)


## Dove si trova: «Esercito 3 · Frisia · 12 unità» se comanda, altrimenti la regione. `role`: per un generale senza esercito
## dice anche cosa fa («governatore di Pomerania», «generale libero»).
static func whereabouts(state: GameState, c: Character, role: bool = false) -> String:
	if c.army > 0:
		var a := state.army(c.army)
		if a != null:
			return Lang.t("%s · %s · %d unità") % [CampaignUiText.army_title(a, state), CampaignUiText.region_name(state, a.region), a.stacks.size()]
	var where := CampaignUiText.region_name(state, state.character_region(c))
	if not role:
		return where
	if c.title != "":
		return Lang.t("governatore di %s") % CampaignUiText.region_name(state, c.title)
	if c.office == "" and c.role == Character.ROLE_GENERAL:
		return Lang.t("generale libero a %s") % where
	return where


## Incarico di un personaggio: {"testo", "tipo"}: «carica» (con il titolo sotto se governa anche), «titolo», «comando»
## (guida solo un esercito: «—») o «libero» (nessun esercito, titolo o carica).
static func duty(state: GameState, c: Character) -> Dictionary:
	var lines := PackedStringArray()
	if c.office != "":
		lines.append(CampaignUiText.office_name(state, c))
	if c.title != "":
		lines.append(CampaignUiText.title_with_place(state, c.title))
	if not lines.is_empty():
		return {"testo": "\n".join(lines), "tipo": "carica" if c.office != "" else "titolo"}
	if c.army > 0:
		return {"testo": "—", "tipo": "comando"}
	return {"testo": Lang.t("Senza incarico"), "tipo": "libero"}


# --- dinastia ----------------------------------------------------------------------------------------------------------

## Linea di successione e famiglia: {"capo": Character o null, "immortale", "reggenza" (anni alla maggiore eta' del capo
## sotto reggenza, -1 = no), "eredi": [{"personaggio", "posto", "erede",
## "minorenne", "mancano" (anni alla maggiore eta')}], "principesse": [{"personaggio", "minorenne", "mancano", "agente"
## (id dell'agente, 0 = nessuno)}], "figli", "figlie", "nascita": {"anno", "personaggio"} o vuoto, "nozze": {"fra", "min",
## "max"} o vuoto}.
static func dynasty(state: GameState, faction_id: String) -> Dictionary:
	var rules := state.rules.dynasty
	var leader := state.leader_of(faction_id)
	var heirs: Array[Character] = []
	var daughters: Array[Character] = []
	for c in state.characters_of(faction_id):
		if c.role == Character.ROLE_HEIR or c.role == Character.ROLE_PRINCE:
			heirs.append(c)
		elif c.role == Character.ROLE_PRINCESS:
			daughters.append(c)
	heirs.sort_custom(func(a: Character, b: Character) -> bool:
		if (a.role == Character.ROLE_HEIR) != (b.role == Character.ROLE_HEIR):
			return a.role == Character.ROLE_HEIR
		if a.birth_year != b.birth_year:
			return a.birth_year < b.birth_year
		return a.id < b.id)
	daughters.sort_custom(func(a: Character, b: Character) -> bool:
		return a.birth_year < b.birth_year or (a.birth_year == b.birth_year and a.id < b.id))
	var line: Array[Dictionary] = []
	for i in heirs.size():
		var c := heirs[i]
		line.append({"personaggio": c, "posto": i + 1, "erede": c.role == Character.ROLE_HEIR,
			"minorenne": not c.is_adult(rules, state.year), "mancano": maxi(0, rules.prince_age - c.age(state.year))})
	var girls: Array[Dictionary] = []
	for c in daughters:
		girls.append({"personaggio": c, "minorenne": not c.is_adult(rules, state.year),
			"mancano": maxi(0, rules.princess_age - c.age(state.year)), "agente": princess_agent(state, c)})
	var youngest: Character = null
	for c in heirs + daughters:
		if youngest == null or c.birth_year > youngest.birth_year:
			youngest = c
	var wedding := {}
	var plan := rules.remarriage(faction_id)
	if leader != null and not plan.is_empty():
		var next := int(leader.counters.get(DynastyProcessor.COUNTER_NEXT_WEDDING, 0))
		if next > 0:
			wedding = {"fra": maxi(0, next - state.year), "min": int(plan["min"]), "max": int(plan["max"])}
	var regency := -1
	if leader != null and leader.in_regency():
		regency = maxi(0, rules.prince_age - leader.age(state.year))
	return {"capo": leader, "immortale": rules.is_king_immortal(faction_id), "reggenza": regency, "eredi": line, "principesse": girls,
		"figli": heirs.size(), "figlie": daughters.size(),
		"nascita": {"anno": youngest.birth_year, "personaggio": youngest} if youngest != null else {}, "nozze": wedding}


## Agente della principessa in eta' da marito (0 se non e' in campo).
static func princess_agent(state: GameState, c: Character) -> int:
	for a in state.agents_of(c.faction):
		if a.character_id == c.id:
			return a.id
	return 0


# --- generali ----------------------------------------------------------------------------------------------------------

## Comandanti della fazione (generali e principi maggiorenni, non il capo): {"righe": [...], "conteggi": {filtro: n},
## "liberi": [Character]}. Ogni riga: {"personaggio", "origine", "incarico", "tipo", "comando", "acume", "pieta",
## "terrore", "eta", "dove", "esercito", "regione", "vinte", "perse"}.
static func generals(state: GameState, faction_id: String, filter: String = "tutti", sort_key: String = DEFAULT_SORT) -> Dictionary:
	var all: Array[Dictionary] = []
	var counts := {"tutti": 0, "comando": 0, "governatori": 0, "carica": 0, "liberi": 0}
	var free: Array[Character] = []
	for c in state.characters_of(faction_id):
		if c.role == Character.ROLE_LEADER or not c.can_command(state.rules.dynasty, state.year):
			continue
		var d := duty(state, c)
		var origin := ""
		if c.origin != "" and SimUtil.norm(c.origin) != SimUtil.norm(c.faction):
			origin = Lang.t("origine: %s") % SimUtil.faction_label(c.origin)
		elif c.role == Character.ROLE_HEIR:
			origin = Lang.t("Erede designato")
		else:
			origin = CampaignUiText.role_label(c.role)
		var row := {"personaggio": c, "origine": origin, "incarico": str(d["testo"]), "tipo": str(d["tipo"]),
			"comando": c.stars(state.rules, state.campaign), "acume": attr(state, c, Character.ATTR_ACUMEN),
			"pieta": attr(state, c, Character.ATTR_PIETY), "terrore": attr(state, c, Character.ATTR_DREAD),
			"eta": c.age(state.year), "dove": whereabouts(state, c), "esercito": c.army, "regione": state.character_region(c),
			"vinte": int(c.counters.get("vittorie", 0)), "perse": int(c.counters.get("sconfitte", 0))}
		all.append(row)
		counts["tutti"] += 1
		if c.army > 0:
			counts["comando"] += 1
		if c.title != "":
			counts["governatori"] += 1
		if c.office != "":
			counts["carica"] += 1
		if str(d["tipo"]) == "libero":
			counts["liberi"] += 1
			free.append(c)
	var shown: Array[Dictionary] = []
	for r in all:
		if matches(r, filter):
			shown.append(r)
	sort_rows(shown, sort_key)
	return {"righe": shown, "conteggi": counts, "liberi": free}


static func matches(row: Dictionary, filter: String) -> bool:
	var c: Character = row["personaggio"]
	match filter:
		"comando":
			return c.army > 0
		"governatori":
			return c.title != ""
		"carica":
			return c.office != ""
		"liberi":
			return str(row["tipo"]) == "libero"
	return true


## Ordina sul posto: numeri dal piu' alto (eta' dalla piu' giovane), testi in ordine alfabetico; a parita' il nome.
static func sort_rows(rows: Array[Dictionary], key: String) -> void:
	var descending := true
	for s in SORTS:
		if str(s[0]) == key:
			descending = bool(s[2])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va: Variant = _sort_value(a, key)
		var vb: Variant = _sort_value(b, key)
		if va != vb:
			return (va > vb) if descending else (va < vb)
		return (a["personaggio"] as Character).full_name() < (b["personaggio"] as Character).full_name())


static func _sort_value(row: Dictionary, key: String) -> Variant:
	match key:
		"nome":
			return (row["personaggio"] as Character).full_name()
		"incarico":
			return "~" if str(row["tipo"]) == "libero" else str(row["incarico"])
		"dove":
			return str(row["dove"])
		"vinte":
			return int(row["vinte"]) * 1000 - int(row["perse"])
	return int(row.get(key, 0))
