class_name CampaignUiDetails
extends RefCounted
## Dati delle finestre di dettaglio della veste moderna (tavole del 29/11/2026: «Dettaglio della provincia», «Diplomazia»,
## «Corsa al dominio»). Funzioni pure che leggono lo stato e restituiscono dizionari; la costruzione dei nodi e' in
## src/ui/detail_views.gd, i comandi passano da campaign_map. Nessuna regola e' ricalcolata qui.

## Zone culturali (stile degli edifici della regione, o religione della sua cultura in Europa) -> nome mostrato.
const AREA_NAMES := {
	"japanese": "Giappone", "chinese": "Cina", "mongol": "Steppe dell'Asia", "indian": "India", "khmer": "Sud-est asiatico",
	"aztec": "Mesoamerica", "inca": "Ande", "mississippian": "Nord America", "kanem": "Africa", "arab": "Mondo arabo",
	"turkic": "Mondo turco", "auror": "Atlantide", "CATHOLIC": "Cristianità latina", "ORTHODOX": "Mondo ortodosso",
	"MUSLIM": "Mondo islamico", "PAGAN": "Terre pagane", "DHARMA": "Asia del Dharma",
}
## Clima di SetAttributes -> chiave del paesaggio quando la zona non ne ha uno proprio.
const CLIMATE_KEYS := {"TEMPERATE": "temperato", "LUSH": "fertile", "ARID": "arido", "SAND_DESERT": "deserto", "ROCK_DESERT": "deserto_roccioso"}
## Tipi di svolta dei rapporti -> {nome, colore} (colore: chiave di tono per la vista).
const RELATION_KINDS := {
	"guerra": ["Guerra", "guerra"], "alleanza": ["Alleanza", "alleato"], "alleanza_rotta": ["Alleanza rotta", "rotta"],
	"tregua": ["Tregua", "tregua"], "tregua_rotta": ["Tregua rotta", "rotta"], "tregua_scaduta": ["Tregua scaduta", "neutrale"],
	"nozze": ["Nozze", "tregua"],
}
const DIPLOMACY_GROUPS := [["guerra", "In guerra con voi"], ["alleanza", "Alleati"], ["tregua", "Tregua"], ["neutrale", "Neutrali"]]
const STANDINGS_SHOWN := 7
const CHART_FACTIONS := 4


# --- provincia ---------------------------------------------------------------------------------------------------------

## Zona culturale della regione: chiave di AREA_NAMES ("" se ignota).
static func area_key(state: GameState, region_id: String) -> String:
	if RegionStyle.is_auror_home(state, region_id):
		return "auror"
	var style := CultureBuildings.style_of(RegionStyle.castle_faction(state, region_id))
	if style != "":
		return style
	return RegionStyle.native_religion(state, region_id)


## Chiavi del paesaggio della testata, dalla piu' specifica: zona culturale, poi clima.
static func landscape_keys(state: GameState, region_id: String) -> PackedStringArray:
	var out := PackedStringArray()
	var area := area_key(state, region_id)
	if area != "":
		out.append(area.to_lower())
	var r := state.campaign.region(region_id) if state.campaign != null else null
	if r != null and CLIMATE_KEYS.has(r.climate):
		out.append(str(CLIMATE_KEYS[r.climate]))
	return out


## Vero se la regione tocca il mare (porto o una zona di mare confinante).
static func is_coastal(state: GameState, region_id: String) -> bool:
	var r := state.campaign.region(region_id)
	if r == null:
		return false
	if r.has_port:
		return true
	for n in r.neighbours:
		var nr := state.campaign.region(n)
		if nr != null and nr.is_sea:
			return true
	return false


## Tutto quello che mostra la scheda Panoramica (e la testata) della finestra della provincia.
static func province_overview(state: GameState, player_id: String, region_id: String) -> Dictionary:
	var p := state.province(region_id)
	var r := state.campaign.region(region_id)
	if p == null or r == null:
		return {}
	var me := SimUtil.norm(player_id)
	var own := p.owner == me
	var known := own or SpyIntel.knows_province(state, me, region_id) or SpyIntel.watches_region(state, me, region_id)
	var d := {"regione": region_id, "nome": CampaignUiText.region_name(state, region_id), "padrone": p.owner, "mia": own, "nota": known,
		"nome_padrone": CampaignUiText.faction_name(p.owner), "porto": r.has_port}
	var area := area_key(state, region_id)
	d["sopratitolo"] = "%s · %s" % [Lang.t("Provincia costiera") if is_coastal(state, region_id) else Lang.t("Provincia interna"),
		Lang.t(str(AREA_NAMES.get(area, "Terre lontane")))]
	d["paesaggi"] = landscape_keys(state, region_id)
	d["storia"] = owner_line(state, p)
	# castello
	var c := state.rules.combat
	var level := p.level_of(c.castle_family)
	var inside := 0
	var units := 0
	for a in state.armies_in(region_id):
		if a.faction == p.owner and not a.is_fleet and a.in_castle:
			inside += 1
			units += a.stacks.size()
	d["castello"] = {"famiglia": c.castle_family, "livello": level,
		"nome": CampaignUiText.building_label(c.castle_family, level) if level > 0 else Lang.t("Senza castello"),
		"armate": inside, "unita": units}
	# lealta'
	var st := CampaignUiText.loyalty_status(state, p)
	var maximum := maxf(1.0, float(st["massimo"]))
	d["lealta"] = {"percento": roundi(100.0 * float(st["valore"]) / maximum), "soglia": roundi(100.0 * float(st["soglia"]) / maximum),
		"stato": str(st["stato"]), "titolo": str(st["titolo"]), "rischio": float(st["rischio"]), "tendenza": str(st["tendenza"]),
		"voci": st["termini"], "spiegazione": str(st["spiegazione"])}
	var risk := float(st["rischio"])
	d["lealta"]["etichetta"] = "%s · %s" % [str(st["titolo"]), Lang.t("rischio di rivolta %s") % CampaignUiText.percent_text(risk) if risk > 0.0 else Lang.t("nessun rischio di rivolta")]
	# rendita
	var income := Economy.province_income(state, p)
	d["contesa"] = bool(income.get("conteso", false))
	d["rendita"] = int(income.get("totale", 0))
	d["commercio"] = int(income.get("commercio", 0))
	d["entrate"] = [[Lang.t("Commercio"), int(income.get("commercio", 0))], [Lang.t("Agricoltura"), int(income.get("agricoltura", 0))], [Lang.t("Miniere"), int(income.get("miniere", 0))]]
	(d["entrate"] as Array).sort_custom(func(x: Array, y: Array) -> bool: return int(x[1]) > int(y[1]))
	var before := int(p.last_income.get("totale", 0)) if typeof(p.last_income) == TYPE_DICTIONARY else 0
	d["rendita_nota"] = ""
	if before > 0 and not d["contesa"]:
		var pct := roundi(100.0 * float(int(d["rendita"]) - before) / float(before))
		d["rendita_nota"] = Lang.t("come l'anno scorso") if pct == 0 else Lang.t("%s%% sull'anno scorso") % CampaignUiText.signed(pct)
		d["rendita_su"] = pct >= 0
	d["porti"] = ports_reached(state, p, income)
	d["rotte_commerciali"] = TradeRoutes.province_lines(state, p)   # 13/12/2026: rotte che attraversano la regione
	# merci, giacimenti, fede, confinanti
	d["merci"] = r.trade_goods
	d["giacimenti"] = r.resources
	var faith: Array = []
	for key in ProvinceState.RELIGIONS:
		var share := float(p.religions.get(key, 0.0))
		if share > 0.0:
			faith.append({"chiave": key, "nome": CampaignUiReligion.religion_label(key), "quota": share})
	faith.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["quota"]) > float(y["quota"]))
	d["fede"] = faith
	d["fede_nota"] = faith_note(state, p)
	var borders: Array = []
	for n in r.neighbours:
		var nr := state.campaign.region(n)
		if nr == null:
			continue
		if nr.is_sea:
			borders.append({"regione": n, "nome": CampaignUiText.region_name(state, n), "mare": true, "fazione": "", "nemico": false})
			continue
		var np := state.province(n)
		var owner := np.owner if np != null else ""
		borders.append({"regione": n, "nome": CampaignUiText.region_name(state, n), "mare": false, "fazione": owner,
			"nemico": owner != "" and owner != me and state.at_war(me, owner)})
	borders.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if bool(x["mare"]) != bool(y["mare"]):
			return not bool(x["mare"])
		return str(x["nome"]) < str(y["nome"]))
	d["confinanti"] = borders
	# governatore, lavori in corso, agenti, edifici
	var governor := state.governor_of(region_id)
	d["governatore"] = governor.id if governor != null and known else 0
	d["lavori"] = jobs(state, p) if own else []
	var agents: Array = []
	if own or known:
		for ag in CampaignUiAgents.visible_agents_in(state, region_id, me):
			if ag.faction != me and not own:
				continue
			agents.append(ag.id)
	d["agenti"] = agents
	var built: Array = []
	if own or SpyIntel.knows_province(state, me, region_id):
		var keys: Array = p.buildings.keys()
		keys.sort()
		for key in keys:
			if str(key) == c.castle_family:
				continue
			built.append([str(key), p.level_of(str(key))])
		if level > 0:
			built.push_front([c.castle_family, level])
	d["edifici"] = built
	d["edifici_noti"] = own or SpyIntel.knows_province(state, me, region_id)
	return d


## «Degli Auror dal 1027 · tolta al Sacro Romano Impero» (o «dall'inizio della campagna»).
static func owner_line(state: GameState, p: ProvinceState) -> String:
	var who := FactionStyle.full_name_of(p.owner)
	var change := state.last_owner_change(p.id)
	if change.is_empty() or str(change.get("a", "")) != p.owner:
		if p.owner == GameState.REBEL:
			return Lang.t("In mano ai ribelli")
		return Lang.t("%s · dall'inizio della campagna") % who
	var from := str(change.get("da", ""))
	var text := Lang.t("%s · dal %d") % [who, int(change.get("anno", state.year))]
	if from == GameState.REBEL:
		text += " · " + Lang.t("tolta ai ribelli")
	elif from != "":
		text += " · " + Lang.t("tolta a %s") % CampaignUiText.faction_name(from)
	return text


## Porti stranieri raggiunti dal commercio della provincia (0 senza porto).
## 18/12/2026: solo la provincia chiesta, come la sua riga del resoconto (CampaignUiEconomy.report): prima si calcolava il
## resoconto di tutte le province (~1,1 s con 67 province) a ogni apertura della scheda.
static func ports_reached(state: GameState, p: ProvinceState, income: Dictionary = {}) -> int:
	var inc := income if not income.is_empty() else Economy.province_income(state, p)
	if bool(inc.get("conteso", false)):
		return 0
	return CampaignUiEconomy.port_lines(state, p, Economy.acumen_multiplier(state, p, Economy.acumen_table(state))).size()


## Nota della fede: la religione del padrone e se cresce (zelo), «Religione del padrone in crescita».
static func faith_note(state: GameState, p: ProvinceState) -> String:
	var cf := state.campaign.faction(p.owner)
	if cf == null:
		return ""
	var key := GameCommands.religion_key(cf.religion)
	var share := int(roundf(float(p.religions.get(key, 0.0))))
	return Lang.t("%s: %d%% della popolazione") % [CampaignUiReligion.religion_label(key), share]


## Lavori in corso della provincia: [{"tipo", "chiave", "livello", "nome", "anni", "avanzamento" (0-1), "attesa", "posizione"}].
static func jobs(state: GameState, p: ProvinceState) -> Array:
	var out: Array = []
	for q in CampaignUiQueues.entries(p):
		var item := (q as Dictionary).duplicate()
		var building := str(q["tipo"]) == QueueItem.KIND_BUILDING
		var total := 1
		if building:
			item["nome"] = CampaignUiText.building_label(str(q["chiave"]), int(q["livello"]))
			var fam := state.buildings.get_family(str(q["chiave"])) if state.buildings != null else null
			var lv: BuildingType.Level = fam.get_level(int(q["livello"])) if fam != null else null
			total = state.rules.traits.building_years(p.owner, lv) if lv != null else 1
		else:
			item["nome"] = CampaignUiPapacy.queue_label(state, str(q["chiave"]))
			total = state.rules.traits.unit_years(p.owner, state.units.get_unit(str(q["chiave"])))
		var left := int(q["anni"])
		item["avanzamento"] = 0.0 if bool(q["attesa"]) or int(q["posizione"]) != 1 else clampf(float(total - left) / float(maxi(1, total)), 0.0, 1.0)
		out.append(item)
	return out


# --- diplomazia --------------------------------------------------------------------------------------------------------

## Righe della diplomazia (tutte le fazioni vive tranne il giocatore e i ribelli), con gruppo, testo della relazione e
## nemici: {"fazione", "nome", "capo", "province", "relazione", "testo", "guerre" (Array di id), "ordine"}.
static func diplomacy_list(state: GameState, player_id: String) -> Array[Dictionary]:
	var me := SimUtil.norm(player_id)
	var out: Array[Dictionary] = []
	for f in state.factions:
		if not f.alive or f.id == GameState.REBEL or f.id == me:
			continue
		var rel := state.relation(me, f.id)
		var leader := state.leader_of(f.id)
		out.append({"fazione": f.id, "nome": CampaignUiText.faction_name(f.id), "capo": leader.full_name() if leader != null else "",
			"province": state.provinces_of(f.id).size(), "relazione": rel, "testo": relation_label(state, me, f.id),
			"guerre": state.enemies_of(f.id)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ga := _group_rank(str(a["relazione"]))
		var gb := _group_rank(str(b["relazione"]))
		if ga != gb:
			return ga < gb
		if int(a["province"]) != int(b["province"]):
			return int(a["province"]) > int(b["province"])
		return str(a["nome"]) < str(b["nome"]))
	return out


static func _group_rank(rel: String) -> int:
	for i in DIPLOMACY_GROUPS.size():
		if str(DIPLOMACY_GROUPS[i][0]) == rel:
			return i
	return DIPLOMACY_GROUPS.size()


## Conteggi per i filtri: {"tutte", "guerra", "alleanza", "tregua", "neutrale"}.
static func diplomacy_counts(rows: Array) -> Dictionary:
	var out := {"tutte": rows.size(), "guerra": 0, "alleanza": 0, "tregua": 0, "neutrale": 0}
	for row in rows:
		var rel := str(row["relazione"])
		out[rel] = int(out.get(rel, 0)) + 1
	return out


## «In guerra dal 1027», «Tregua fino al 1034», «Alleati», «Neutrali».
static func relation_label(state: GameState, me: String, other: String) -> String:
	match state.relation(me, other):
		GameState.REL_WAR:
			var since := state.last_relation_year(me, other, "guerra")
			return Lang.t("In guerra dal %d") % since if since > 0 else Lang.t("In guerra")
		GameState.REL_ALLIANCE:
			return Lang.t("Alleati")
		GameState.REL_TRUCE:
			return Lang.t("Tregua fino al %d") % state.truce_until(me, other)
	return Lang.t("Neutrali")


## Scheda di una fazione nella diplomazia.
static func faction_detail(state: GameState, player_id: String, faction_id: String) -> Dictionary:
	var me := SimUtil.norm(player_id)
	var fid := SimUtil.norm(faction_id)
	var f := state.faction(fid)
	if f == null:
		return {}
	var leader := state.leader_of(fid)
	var d := {"fazione": fid, "nome": FactionStyle.full_name_of(fid), "relazione": state.relation(me, fid),
		"testo_relazione": relation_label(state, me, fid), "capo": leader.id if leader != null else 0}
	if leader != null:
		var title := state.rules.dynasty.leader_title(fid)
		var parts := PackedStringArray([leader.full_name() + (", " + Lang.t(title).to_lower() if title != "" else "")])
		parts.append(Lang.t("%d anni") % leader.age(state.year))
		d["riga_capo"] = " · ".join(parts)
	else:
		d["riga_capo"] = ""
	if d["relazione"] == GameState.REL_WAR:
		d["testo_relazione"] = Lang.t("In guerra con voi dal %d") % state.last_relation_year(me, fid, "guerra") if state.last_relation_year(me, fid, "guerra") > 0 else Lang.t("In guerra con voi")
	var cf := state.campaign.faction(fid)
	d["religione"] = CampaignUiAgents.religion_name(cf.religion if cf != null else "")
	d["scomunicata"] = f.excommunicated
	# confini comuni
	var shared := PackedStringArray()
	for p in state.provinces_of(me):
		var r := state.campaign.region(p.id)
		if r == null:
			continue
		for n in r.neighbours:
			var np := state.province(n)
			if np != null and np.owner == fid and not shared.has(CampaignUiText.region_name(state, p.id)):
				shared.append(CampaignUiText.region_name(state, p.id))
	d["confini"] = shared
	d["nota"] = detail_note(state, me, fid, shared)
	# forze
	var mine_p := state.provinces_of(me).size()
	var their_p := state.provinces_of(fid).size()
	var seen_armies := 0
	var seen_men := 0
	for a in state.armies_of(fid):
		if a.is_fleet:
			continue
		if SpyIntel.knows_army(state, me, a) or SpyIntel.watches_region(state, me, a.region):
			seen_armies += 1
			seen_men += a.men_total()
	var my_men := 0
	for a in state.armies_of(me):
		if not a.is_fleet:
			my_men += a.men_total()
	d["province"] = their_p
	d["mie_province"] = mine_p
	d["armate_viste"] = seen_armies
	d["uomini_visti"] = seen_men
	d["miei_uomini"] = my_men
	var allies := PackedStringArray()
	for g in state.factions:
		if g.alive and g.id != fid and state.is_allied(fid, g.id):
			allies.append(g.id)
	d["alleati"] = allies
	d["guerre"] = state.enemies_of(fid)
	d["storia"] = relation_story(state, me, fid)
	d["comando"] = proposal_kind(d["relazione"])
	return d


## Frase sotto il nome: dove confina con voi e cosa serve per cambiare i rapporti.
static func detail_note(state: GameState, me: String, fid: String, shared: PackedStringArray) -> String:
	var parts := PackedStringArray()
	if shared.is_empty():
		parts.append(Lang.t("Non confina con le vostre province."))
	elif shared.size() == 1:
		parts.append(Lang.t("Confina con voi in %s.") % shared[0])
	else:
		parts.append(Lang.t("Confina con voi in %s e %s.") % [", ".join(shared.slice(0, mini(shared.size() - 1, 3))), shared[mini(shared.size() - 1, 3)]])
	match state.relation(me, fid):
		GameState.REL_WAR:
			parts.append(Lang.t("Per la tregua serve un emissario che la proponga."))
		GameState.REL_ALLIANCE:
			parts.append(Lang.t("Attaccarla romperebbe l'alleanza."))
		GameState.REL_TRUCE:
			parts.append(Lang.t("Attaccarla romperebbe la tregua."))
		_:
			parts.append(Lang.t("Un emissario o una principessa possono proporre alleanza o nozze."))
	return " ".join(parts)


## Proposta da offrire con il comando della scheda: "tregua" con chi e' in guerra, "alleanza" con neutrali e tregue,
## "" con gli alleati.
static func proposal_kind(rel: String) -> String:
	match rel:
		GameState.REL_WAR:
			return AgentMissions.TRUCE
		GameState.REL_ALLIANCE:
			return ""
	return AgentMissions.ALLIANCE


## Storia dei rapporti con una fazione, dalla piu' recente: [{"anno", "titolo", "testo", "tono"}].
static func relation_story(state: GameState, me: String, fid: String, limit: int = 6) -> Array:
	var out: Array = []
	for e in state.relation_history(me, fid, limit):
		var kind := str(e.get("tipo", ""))
		var info: Array = RELATION_KINDS.get(kind, [kind, "neutrale"])
		var by := str(e.get("da", ""))
		var who := Lang.t("voi") if by == me else CampaignUiText.faction_name(by)
		var place := str(e.get("regione", ""))
		var text := ""
		match kind:
			"guerra":
				text = Lang.t("dichiarata da %s") % who + ((" · " + Lang.t("attacco a %s") % CampaignUiText.region_name(state, place)) if place != "" else "")
			"alleanza", "nozze":
				text = Lang.t("proposta da %s") % who
			"alleanza_rotta", "tregua_rotta":
				text = Lang.t("per l'attacco di %s") % (Lang.t("voi") if str(e.get("da", "")) != me else CampaignUiText.faction_name(fid))
			"tregua":
				text = Lang.t("fino al %d") % int(e.get("fino_al", 0)) if int(e.get("fino_al", 0)) > 0 else Lang.t("firmata")
			"tregua_scaduta":
				text = Lang.t("si torna neutrali")
		out.append({"anno": int(e.get("anno", 0)), "titolo": Lang.t(str(info[0])), "testo": text, "tono": str(info[1])})
	return out


## Riga del Papa per la diplomazia: {"papa" (id o 0), "titolo", "testo"}.
static func papacy_info(state: GameState) -> Dictionary:
	var pope := state.leader_of(GameState.PAPAL)
	var status := GameCommands.papal_status(state, GameState.PAPAL)
	var parts := PackedStringArray([CampaignUiText.faction_name(GameState.PAPAL)])
	if bool(status.get("ok", false)) and bool(status.get("papato_vivo", false)):
		parts.append(Lang.t("%d province") % state.provinces_of(GameState.PAPAL).size())
	var crusades := 0
	for a in state.armies:
		if a.is_crusade():
			crusades += 1
	parts.append(Lang.t("nessuna crociata in corso") if crusades == 0 else (Lang.t("1 crociata in corso") if crusades == 1 else Lang.t("%d crociate in corso") % crusades))
	var excommunicated := PackedStringArray()
	for f in state.factions:
		if f.alive and f.excommunicated:
			excommunicated.append(CampaignUiText.faction_name(f.id))
	return {"papa": pope.id if pope != null and pope.alive else 0, "titolo": (Lang.t("Papa %s") % pope.full_name()) if pope != null and pope.alive else CampaignUiPapacy.papacy_line(state),
		"testo": " · ".join(parts), "scomunicate": excommunicated, "riga": CampaignUiPapacy.papacy_line(state)}


# --- corsa al dominio --------------------------------------------------------------------------------------------------

## Testata e classifica della corsa al dominio.
static func standings_info(state: GameState, player_id: String) -> Dictionary:
	var me := SimUtil.norm(player_id)
	var p := VictoryProcessor.domination_progress(state, me)
	var total := int(p["totale"])
	var needed := int(p["necessarie"])
	var owned := int(p["province"])
	var rows := VictoryProcessor.standings(state)
	var rank := 0
	for row in rows:
		var fid := str(row["fazione"])
		var leader := state.leader_of(fid)
		row["capo"] = leader.id if leader != null else 0
		row["nome_capo"] = leader.full_name() if leader != null else ""
		row["nome"] = CampaignUiText.faction_name(fid)
		row["dieci_anni"] = decade_delta(state, fid)
		row["vicina"] = borders_with(state, me, fid)
		if fid == me:
			rank = int(row["posizione"])
	var alive := 0
	var dead := 0
	for f in state.factions:
		if f.id == GameState.REBEL:
			continue
		if f.alive:
			alive += 1
		elif state.campaign.faction(f.id) != null:
			dead += 1
	return {"totale": total, "necessarie": needed, "soglia": float(p["soglia"]), "mie": owned, "quota": float(p["quota"]),
		"posizione": rank, "mancano": maxi(0, needed - owned), "dieci_anni": decade_delta(state, me), "anni_alla_fine": maxi(0, state.final_year - state.year),
		"vive": alive, "distrutte": dead, "righe": rows, "raggiunto": bool(p["raggiunto"])}


## Province guadagnate (o perse) negli ultimi 10 anni registrati; 0 senza storico.
static func decade_delta(state: GameState, faction_id: String) -> int:
	if state.province_history.is_empty():
		return 0
	var then := state.provinces_in_year(faction_id, state.year - 10)
	if then < 0:
		return 0
	return state.provinces_of(faction_id).size() - then


static func borders_with(state: GameState, me: String, fid: String) -> bool:
	if me == fid:
		return true
	for p in state.provinces_of(me):
		var r := state.campaign.region(p.id)
		if r == null:
			continue
		for n in r.neighbours:
			var np := state.province(n)
			if np != null and np.owner == fid:
				return true
	return false


## Serie del grafico: le prime `CHART_FACTIONS` fazioni per province (il giocatore sempre incluso) con le province di ogni
## fine anno registrato e quelle di adesso: [{"fazione", "valori": Array[int], "giocatore"}], "anni": Array[int].
static func chart_series(state: GameState, player_id: String) -> Dictionary:
	var me := SimUtil.norm(player_id)
	var rows := VictoryProcessor.standings(state)
	var ids := PackedStringArray()
	for row in rows:
		if ids.size() >= CHART_FACTIONS:
			break
		ids.append(str(row["fazione"]))
	if not ids.has(me) and state.faction(me) != null:
		if ids.size() >= CHART_FACTIONS:
			ids.remove_at(ids.size() - 1)
		ids.append(me)
	var years: Array[int] = []
	for h in state.province_history:
		years.append(int(h.get("anno", 0)))
	var now_counts := {}
	for fid in ids:
		now_counts[fid] = state.provinces_of(fid).size()
	if years.is_empty() or years[-1] != state.year:
		years.append(state.year)
	var series: Array = []
	for fid in ids:
		var values: Array[int] = []
		for h in state.province_history:
			values.append(int((h.get("conteggi", {}) as Dictionary).get(fid, 0)))
		if values.size() < years.size():
			values.append(int(now_counts[fid]))
		series.append({"fazione": fid, "valori": values, "giocatore": fid == me})
	return {"anni": years, "serie": series}


## Ultimi cambi di mano tra fazioni (ribelli compresi), dal piu' recente: [{"anno", "provincia", "nome", "testo"}].
static func recent_changes(state: GameState, limit: int = 3) -> Array:
	var out: Array = []
	for i in range(state.owner_log.size() - 1, -1, -1):
		var e := state.owner_log[i]
		var from := str(e.get("da", ""))
		var to := str(e.get("a", ""))
		out.append({"anno": int(e.get("anno", 0)), "provincia": str(e.get("provincia", "")), "nome": CampaignUiText.region_name(state, str(e.get("provincia", ""))),
			"testo": Lang.t("da %s a %s") % [_holder_name(from), _holder_name(to)], "verso": to})
		if out.size() >= limit:
			break
	return out


static func _holder_name(fid: String) -> String:
	if fid == GameState.REBEL:
		return Lang.t("i ribelli")
	return CampaignUiText.faction_name(fid)
