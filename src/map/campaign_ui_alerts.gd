class_name CampaignUiAlerts
extends RefCounted
## Avvisi degli eventi importanti dell'anno (richiesta di Federico del 2026-11-20): ogni avvenimento che conta per il giocatore
## ha una finestra illustrata propria, con l'immagine come sfondo, invece di restare una riga del resoconto. Le battaglie (di
## terra, navali, assalti e sortite) e gli altri eventi con un luogo portano la mappa su quel punto prima di aprirsi.
##
## Funzioni pure: leggono il registro degli eventi e producono finestre nella stessa forma di CampaignUiEvents.historical_window,
## con in piu' "categoria" (riga piccola sopra il titolo), "tema" (cartella di assets/eventi o tema di illustrazioni.cfg, vedi
## EventArt.theme_texture), "luogo" (provincia o zona di mare, "" se l'evento non ne ha) ed "esito" (ESITO_*: colore della
## categoria). Il resoconto di fine anno resta com'e': le finestre si aggiungono, non lo sostituiscono.

const ESITO_GOOD := "buono"
const ESITO_BAD := "cattivo"
const ESITO_NONE := ""

## Temi usati dagli avvisi: ognuno ha una serie propria in assets/eventi/<tema>/ o una voce in illustrazioni.cfg [temi]
## (test_ui_avvisi lo controlla).
const THEMES := [
	"battaglia_vittoria", "battaglia_sconfitta", "battaglia_navale_vittoria", "battaglia_navale_sconfitta",
	"assalto_vittoria", "assalto_sconfitta", "sortita", "assedio", "conquista", "provincia_persa", "guerra", "alleanza",
	"alleanza_rotta", "tregua", "matrimonio", "nascita", "morte", "incoronazione", "assassinio", "rivolta", "scomunica",
	"scomunica_revocata", "fazione_distrutta", "fazione_riemersa", "tradimento", "commercio", "inondazione", "carestia", "terremoto", "tempesta", "peste", "peste_nera", "orda",
	# rotte vive (18/12/2026): predoni, pirati, carovanieri e pellegrinaggi
	"predoni", "pellegrini_assaliti", "hajj", "pirati", "bottino", "carovanieri", "carovana_oro", "sepolcro_distrutto",
	"grande_peregrinazione",
]

## Ruoli della famiglia la cui morte merita una finestra (i generali restano nel resoconto).
const FAMILY_ROLES := [Character.ROLE_LEADER, Character.ROLE_HEIR, Character.ROLE_PRINCE, Character.ROLE_PRINCESS]


## Finestre degli avvisi per `player` nell'ordine del registro; `year` e' l'anno giocato (per la riga della categoria).
## Una provincia presa con un assalto o una battaglia del giocatore non apre una seconda finestra: la conquista si aggiunge
## all'esito della battaglia.
static func windows(state: GameState, player: String, year: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var key := SimUtil.norm(player)
	if state == null or key == "":
		return out
	var battle_at := {}   # regione -> indice in `out` dell'ultima battaglia del giocatore li'
	for e in state.events:
		var kind := str(e.get("tipo", ""))
		var y := CampaignUiText.int_of(e.get("anno"), year if year >= 0 else state.year)
		var w := {}
		if kind == GameState.EV_BATTLE:
			w = _battle(state, e, key)
			if not w.is_empty():
				battle_at[str(w["luogo"])] = out.size()
		elif kind == GameState.EV_PROVINCE_CAPTURED:
			var region := CampaignUiText.text_of(e.get("regione"))
			var conqueror := SimUtil.norm(CampaignUiText.text_of(e.get("fazione")))
			var previous := SimUtil.norm(CampaignUiText.text_of(e.get("precedente")))
			if conqueror != key and previous != key:
				continue
			if CampaignUiText.text_of(e.get("modo")) == ConquestDamage.MEANS_BRIBE:
				continue   # guarnigione corrotta: la provincia sta nella finestra della corruzione (EV_BRIBE, subito dopo)
			if battle_at.has(region):
				var merged: Dictionary = out[int(battle_at[region])]
				merged["effetto"] = "%s %s" % [str(merged["effetto"]), Lang.t("La provincia passa a voi.") if conqueror == key else Lang.t("La provincia è perduta.")]
				continue
			w = _capture(state, e, key, conqueror == key)
		else:
			w = _other(state, kind, e, key)
		if w.is_empty():
			continue
		w["anno"] = y
		w["tipo"] = kind
		w["indice"] = -1
		w["chiave"] = str(w["tema"])
		w["originale"] = false
		w["provvisoria"] = false
		out.append(w)
	return out


## Vero se la finestra porta la mappa su un luogo.
## Tema sonoro di una finestra illustrata (10/12/2026, `GameAudio.alert_key`): luogo leggendario, tema dell'avviso, crociata o
## jihad delle notizie, evento storico; "" se non si sa (suona la fanfara).
static func sound_theme(w: Dictionary) -> String:
	if str(w.get("luogo_leggendario", "")) != "":
		return "luogo_leggendario"
	var theme := str(w.get("tema", ""))
	if theme != "":
		return theme
	var key := str(w.get("chiave", ""))
	if key == "crociata" or key == "jihad":
		return key
	if int(w.get("indice", -1)) >= 0:
		return "evento_storico"
	return ""


static func has_place(w: Dictionary) -> bool:
	return str(w.get("luogo", "")) != ""


# --- battaglie e conquiste ---------------------------------------------------------------------------------------------


static func _battle(state: GameState, e: Dictionary, key: String) -> Dictionary:
	var attacker := SimUtil.norm(CampaignUiText.text_of(e.get("attaccante")))
	var defender := SimUtil.norm(CampaignUiText.text_of(e.get("difensore")))
	if attacker != key and defender != key:
		return {}
	var region := CampaignUiText.text_of(e.get("regione"))
	var place := CampaignUiText.region_name(state, region)
	var kind := CampaignUiText.text_of(e.get("scontro"))
	var won := SimUtil.norm(CampaignUiText.text_of(e.get("vincitore"))) == key
	var we_attack := attacker == key
	var theme := "battaglia"
	var category := Lang.t("Battaglia")
	var title := Lang.t("Battaglia di %s") % place
	if kind == BattleResult.KIND_NAVAL:
		theme = "battaglia_navale"
		category = Lang.t("Battaglia navale")
		title = Lang.t("Battaglia navale: %s") % place
	elif kind == BattleResult.KIND_ASSAULT:
		theme = "assalto"
		category = Lang.t("Assalto")
		title = Lang.t("Assalto al castello di %s") % place
	elif kind == BattleResult.KIND_SALLY:
		category = Lang.t("Sortita")
		title = Lang.t("Sortita dal castello di %s") % place
	if kind == BattleResult.KIND_SALLY:
		theme = "sortita"
	else:
		theme += "_vittoria" if (won if kind != BattleResult.KIND_ASSAULT else (we_attack == won)) else "_sconfitta"
	# nell'assalto il tema racconta il castello: preso (vittoria degli assalitori) o tenuto, chiunque sia il giocatore
	var ours_before := CampaignUiText.int_of(e.get("uomini_attaccante" if we_attack else "uomini_difensore"))
	var theirs_before := CampaignUiText.int_of(e.get("uomini_difensore" if we_attack else "uomini_attaccante"))
	var ours_lost := CampaignUiText.int_of(e.get("perdite_attaccante" if we_attack else "perdite_difensore"))
	var theirs_lost := CampaignUiText.int_of(e.get("perdite_difensore" if we_attack else "perdite_attaccante"))
	var enemy := defender if we_attack else attacker
	var effect := Lang.t("Perdite: voi %d uomini su %d, %s %d su %d.") % [ours_lost, ours_before, CampaignUiText.fart(enemy), theirs_lost, theirs_before]
	var captured := 0
	for c in CampaignUiText.list_of(e.get("catture")):
		if c is Dictionary:
			captured += CampaignUiText.int_of((c as Dictionary).get("uomini"))
	if captured > 0:
		effect += " " + (Lang.t("Catturati %d nemici.") % captured if won else Lang.t("%d dei vostri sono stati catturati.") % captured)
	return {
		"categoria": "%s · %s" % [category, Lang.t("Vittoria") if won else Lang.t("Sconfitta")],
		"titolo": title,
		"testo": CampaignUiText.battle_text(state, e),
		"effetto": effect,
		"tema": theme,
		"luogo": region,
		"esito": ESITO_GOOD if won else ESITO_BAD,
	}


static func _capture(state: GameState, e: Dictionary, key: String, ours: bool) -> Dictionary:
	var region := CampaignUiText.text_of(e.get("regione"))
	var place := CampaignUiText.region_name(state, region)
	return {
		"categoria": Lang.t("Conquista") if ours else Lang.t("Provincia perduta"),
		"titolo": Lang.t("Conquista di %s") % place if ours else Lang.t("Perdita di %s") % place,
		"testo": CampaignUiText.format_event(state, e),
		"effetto": Lang.t("La provincia è ora vostra.") if ours else Lang.t("La provincia passa al nemico."),
		"tema": "conquista" if ours else "provincia_persa",
		"luogo": region,
		"esito": ESITO_GOOD if ours else ESITO_BAD,
	}


# --- tutti gli altri ---------------------------------------------------------------------------------------------------


static func _other(state: GameState, kind: String, e: Dictionary, key: String) -> Dictionary:
	var actor := SimUtil.norm(CampaignUiText.text_of(e.get("fazione")))
	var region := CampaignUiText.text_of(CampaignUiText.prop(e, ["regione", "provincia"]))
	var mentions := CampaignUiText.event_mentions(e, key)
	var other := _other_faction(state, e, key)
	var text := CampaignUiText.format_event(state, e)
	if kind == GameState.EV_SITE_DISCOVERED or kind == GameState.EV_SITE_EVENT or kind == GameState.EV_SITE_TRANSIT:
		return CampaignUiSites.alert_window(state, kind, e, key)   # luoghi leggendari (26/11/2026)
	match kind:
		GameState.EV_SIEGE_STARTED:
			if SimUtil.norm(CampaignUiText.text_of(e.get("assediata"))) != key:
				return {}
			return _w(Lang.t("Assedio"), Lang.t("Assedio di %s") % CampaignUiText.region_name(state, region), text,
				Lang.t("Senza soccorsi la guarnigione resiste finché bastano le scorte."), "assedio", region, ESITO_BAD)
		GameState.EV_STARVED:
			if not mentions:
				return {}
			var ours := actor != key
			return _w(Lang.t("Assedio"), Lang.t("Resa per fame a %s") % CampaignUiText.region_name(state, region), text, "",
				"assedio", region, ESITO_BAD if ours else ESITO_GOOD)
		GameState.EV_WAR_DECLARED:
			if not mentions or other == "":
				return {}
			var by_us := actor == key
			return _w(Lang.t("Guerra"), Lang.t("Guerra %s") % CampaignUiText.fprep("con", other, "with"), text,
				Lang.t("Siete in guerra: le loro armate e flotte vi attaccheranno.") if not by_us else Lang.t("Avete aperto le ostilità."),
				"guerra", region, ESITO_NONE if by_us else ESITO_BAD)
		GameState.EV_ALLIANCE_FORMED:
			if not mentions or other == "":
				return {}
			return _w(Lang.t("Diplomazia"), Lang.t("Alleanza %s") % CampaignUiText.fprep("con", other, "with"), text, "", "alleanza", "", ESITO_GOOD)
		GameState.EV_ALLIANCE_BROKEN:
			if not mentions or other == "":
				return {}
			return _w(Lang.t("Diplomazia"), Lang.t("Alleanza rotta %s") % CampaignUiText.fprep("con", other, "with"), text, "", "alleanza_rotta", "", ESITO_BAD)
		GameState.EV_TRUCE:
			if not mentions or other == "":
				return {}
			return _w(Lang.t("Diplomazia"), Lang.t("Tregua %s") % CampaignUiText.fprep("con", other, "with"), text, "", "tregua", "", ESITO_GOOD)
		GameState.EV_TRUCE_BROKEN:
			if not mentions or other == "":
				return {}
			return _w(Lang.t("Diplomazia"), Lang.t("Tregua rotta %s") % CampaignUiText.fprep("con", other, "with"), text, "", "guerra", "", ESITO_BAD)
		GameState.EV_MARRIAGE:
			if not mentions:
				return {}
			var with_whom := Lang.t("Nozze %s") % CampaignUiText.fprep("con", other, "with") if other != "" else Lang.t("Nozze reali")
			return _w(Lang.t("Corte"), with_whom, text, "", "matrimonio", "", ESITO_GOOD)
		GameState.EV_BIRTH:
			if actor != key:
				return {}
			return _w(Lang.t("Corte"), Lang.t("Nasce %s") % CampaignUiText.text_of(e.get("nome")), text, "", "nascita", "", ESITO_GOOD)
		GameState.EV_DEATH:
			if actor != key or not FAMILY_ROLES.has(CampaignUiText.text_of(e.get("ruolo"))):
				return {}
			return _w(Lang.t("Corte"), Lang.t("Morte di %s") % CampaignUiText.text_of(e.get("nome")), text, "", "morte", "", ESITO_BAD)
		GameState.EV_SUCCESSION:
			if actor != key or bool(e.get("guerra_civile", false)):
				return {}   # dopo la rivolta guidata dal giocatore basta la finestra della guerra civile
			return _w(Lang.t("Corte"), Lang.t("Un nuovo sovrano: %s") % CampaignUiText.text_of(e.get("nome")), text, "", "incoronazione", "", ESITO_NONE)
		GameState.EV_ASSASSINATION:
			if not mentions:
				return {}
			return _w(Lang.t("Intrighi"), Lang.t("Assassinio"), text, "", "assassinio", region, ESITO_GOOD if actor == key else ESITO_BAD)
		GameState.EV_BRIBE:
			return _bribe(state, e, key, actor, region, text)
		GameState.EV_CIVIL_WAR_THREAT:
			return {}   # la scelta del lato ha la sua finestra con i pulsanti (CampaignUiCivilWar)
		GameState.EV_CIVIL_WAR_OMEN:
			return _unrest(state, e, key, actor, region)
		GameState.EV_REBELLION, GameState.EV_HERETIC_REVOLT, GameState.EV_CIVIL_WAR:
			if not _owned_or_ours(state, region, actor, key):
				return {}
			var title := Lang.t("Rivolta a %s") % CampaignUiText.region_name(state, region)
			if kind == GameState.EV_HERETIC_REVOLT:
				title = Lang.t("Rivolta degli eretici a %s") % CampaignUiText.region_name(state, region)
			elif kind == GameState.EV_CIVIL_WAR:
				title = Lang.t("Guerra civile")
				if str(e.get("lato", "")) == "rivolta" and actor == key:
					return _w(Lang.t("Guerra civile"), Lang.t("La rivolta vince: %s sale al trono") % CampaignUiText.character_label(state, e.get("promotore")),
						text, "", "rivolta", region, ESITO_GOOD)
			return _w(Lang.t("Province"), title, text, "", "rivolta", region, ESITO_BAD)
		GameState.EV_EXCOMMUNICATION:
			if actor != key:
				return {}
			return _w(Lang.t("Papato"), Lang.t("Scomunica"), text, "", "scomunica", "", ESITO_BAD)
		GameState.EV_EXCOMMUNICATION_LIFTED:
			if actor != key:
				return {}
			return _w(Lang.t("Papato"), Lang.t("Scomunica revocata"), text, "", "scomunica_revocata", "", ESITO_GOOD)
		GameState.EV_FACTION_DESTROYED:
			if actor == key or actor == "":
				return {}
			return _w(Lang.t("Notizia"), Lang.t("Caduta %s") % CampaignUiText.fprep("di", actor, "of"), text, "", "fazione_distrutta", "", ESITO_NONE)
		GameState.EV_FACTION_REEMERGED, GameState.EV_PAPACY_REEMERGED:
			# ADR-114: il ritorno di una fazione sconfitta (o del Papato) si annuncia come la sua caduta
			if actor == key or actor == "":
				return {}
			return _w(Lang.t("Notizia"), Lang.t("Ritorno %s") % CampaignUiText.fprep("di", actor, "of"), text, "", "fazione_riemersa", region, ESITO_NONE)
		GameState.EV_AMERICAS_CONTACT:
			return _w(Lang.t("Notizia"), Lang.t("Il Nuovo Mondo"), text, "", "commercio", region, ESITO_NONE)
		GameState.EV_TRADE_ROUTE:
			return _w(Lang.t("Notizia"), Lang.t("Nuova rotta commerciale"), text, "", "commercio", region, ESITO_NONE)
		GameState.EV_FLOOD, GameState.EV_FAMINE, GameState.EV_QUAKE, GameState.EV_PLAGUE:
			if not _owned_or_ours(state, region, SimUtil.norm(CampaignUiText.text_of(e.get("proprietario"))), key):
				return {}
			var theme := kind
			var label := {GameState.EV_FLOOD: Lang.t("Inondazione a %s"), GameState.EV_FAMINE: Lang.t("Carestia a %s"),
				GameState.EV_QUAKE: Lang.t("Terremoto a %s"), GameState.EV_PLAGUE: Lang.t("Peste a %s")}[kind] as String
			if kind == GameState.EV_PLAGUE and bool(e.get("peste_nera", false)):
				theme = "peste_nera"
				label = Lang.t("Peste Nera a %s")
			return _w(Lang.t("Disastro"), label % CampaignUiText.region_name(state, region), text, "", theme, region, ESITO_BAD)
		GameState.EV_STORM:
			# anche le navi altrui affondate in un mare dove siete voi (02/12/2026)
			if actor != key and not CampaignUiText.storm_seen_by(state, e, key):
				return {}
			return _w(Lang.t("Disastro"), Lang.t("Tempesta: %s") % CampaignUiText.region_name(state, region), text, "", "tempesta", region, ESITO_BAD)
		GameState.EV_BLACK_DEATH:
			var first := ""
			var origin := CampaignUiText.list_of(e.get("regioni"))
			if not origin.is_empty():
				first = str(origin[0])
			return _w(Lang.t("Disastro"), Lang.t("La Peste Nera"), text, "", "peste_nera", first, ESITO_BAD)
		GameState.EV_HORDE_ARRIVES:
			return _w(Lang.t("Notizia"), Lang.t("L'Orda d'Oro"), text, "", "orda", region, ESITO_BAD)
		GameState.EV_STEPPE_HORDE:
			# 12/12/2026: la propria Orda o quella di una fazione in guerra con voi (le altre restano nel resoconto)
			if actor == key:
				return _w(Lang.t("Corte"), Lang.t("L'Orda è in sella"), text, "", "orda", region, ESITO_GOOD)
			if state.at_war(key, actor):
				return _w(Lang.t("Notizia"), Lang.t("%s chiama l'Orda") % CampaignUiText.faction_name(actor), text, "", "orda", region, ESITO_BAD)
			return {}
		GameState.EV_STEPPE_HORDE_END:
			if actor != key:
				return {}
			return _w(Lang.t("Corte"), Lang.t("L'Orda si scioglie"), text, "", "orda", "", ESITO_NONE)
		GameState.EV_RAIDERS_APPEAR, GameState.EV_PIRATES_APPEAR, GameState.EV_BAND_DEFEATED, GameState.EV_CARAVAN_PACT, \
				GameState.EV_GOLDEN_CARAVAN, GameState.EV_PILGRIMAGE:
			return _route_window(state, kind, e, key, actor, region, text)
	return {}


## Rotte vive (richiesta di Federico del 18/12/2026, tavole RV01-RV09): predoni comparsi su una tappa del giocatore, pirati
## davanti ai suoi porti, bottino recuperato, patti con i carovanieri, carovana d'oro e i due eventi storici della Via dei
## Pellegrini (per tutti). Le razzie di ogni anno restano nel resoconto, per non riaprire una finestra a ogni turno; la richiesta
## d'aiuto ha la sua finestra con le scelte (CampaignUiRoutes.request_window).
static func _route_window(state: GameState, kind: String, e: Dictionary, key: String, actor: String, region: String, text: String) -> Dictionary:
	var route_id := CampaignUiText.text_of(e.get("rotta"))
	var routes := Lang.t("Rotte commerciali")
	match kind:
		GameState.EV_RAIDERS_APPEAR:
			if SimUtil.norm(CampaignUiText.text_of(e.get("padrone"))) != key:
				return {}
			var theme := CampaignUiRoutes.raid_theme(state, route_id)
			return _w(Lang.t("Pellegrinaggi") if theme != "predoni" else routes, Lang.t("Predoni a %s") % CampaignUiText.region_name(state, region), text,
				Lang.t("Finché la banda resta sulla tappa le carovane perdono parte del bottino e la rotta rende meno."), theme, region, ESITO_BAD)
		GameState.EV_PIRATES_APPEAR:
			if not _names(e.get("vittime"), key):
				return {}
			return _w(routes, Lang.t("Pirati: %s") % CampaignUiText.region_name(state, region), text,
				Lang.t("Ogni anno depredano le navi dei porti vicini, finché una flotta non li caccia."), "pirati", region, ESITO_BAD)
		GameState.EV_BAND_DEFEATED:
			if actor != key or CampaignUiText.int_of(e.get("bottino")) <= 0:
				return {}
			return _w(routes, Lang.t("Bottino recuperato"), text, "", "bottino", region, ESITO_GOOD)
		GameState.EV_CARAVAN_PACT:
			if actor != key:
				return {}
			var ok := bool(e.get("riuscito", false))
			return _w(routes, Lang.t("Patto con i carovanieri") if ok else Lang.t("Patto mancato"), text, "",
				CampaignUiRoutes.caravan_theme(state, route_id), region, ESITO_GOOD if ok else ESITO_BAD)
		GameState.EV_GOLDEN_CARAVAN:
			if actor != key:
				return {}
			return _w(routes, Lang.t("La carovana d'oro"), text, "", "carovana_oro", region, ESITO_GOOD)
		GameState.EV_PILGRIMAGE:
			var title := CampaignUiText.text_of(e.get("titolo"))
			return _w(Lang.t("Pellegrinaggi"), title if title != "" else Lang.t("Pellegrinaggio"), text, "",
				CampaignUiText.text_of(e.get("tema")), region, ESITO_NONE)
	return {}


## Vero se la lista di fazioni `v` contiene il giocatore.
static func _names(v: Variant, key: String) -> bool:
	for id in CampaignUiText.list_of(v):
		if SimUtil.norm(str(id)) == key:
			return true
	return false


## Corruzione (richiesta di Federico del 09/12/2026): un'armata o una flotta del giocatore comprata da un'altra fazione apre
## una finestra rossa con la mappa sul luogo, perche' da quel momento e' una forza straniera accanto alle sue (nemica se le due
## fazioni sono in guerra); con la guarnigione di un castello passa anche la provincia. Le corruzioni riuscite dei suoi emissari
## aprono la finestra opposta. Le altre corruzioni restano nel resoconto.
static func _bribe(state: GameState, e: Dictionary, key: String, actor: String, region: String, text: String) -> Dictionary:
	var victim := SimUtil.norm(CampaignUiText.text_of(e.get("con")))
	if victim != key and actor != key:
		return {}
	var army := state.army(CampaignUiText.int_of(e.get("esercito")))
	var fleet := army != null and army.is_fleet
	var province := CampaignUiText.text_of(e.get("provincia", ""))
	var place := CampaignUiText.region_name(state, region)
	if victim == key:
		var title := (Lang.t("Una vostra flotta tradisce a %s") if fleet else Lang.t("Una vostra armata tradisce a %s")) % place
		var effect := Lang.t("Passa %s con il comandante.") % CampaignUiText.fprep("a", actor, "to")
		if state.at_war(key, actor):
			effect += " " + (Lang.t("Ora combatte contro di voi.") if not fleet else Lang.t("Ora naviga contro di voi."))
		if province != "":
			effect += " " + Lang.t("Con la guarnigione perdete %s.") % CampaignUiText.region_name(state, province)
		return _w(Lang.t("Tradimento"), title, text, effect, "tradimento", region, ESITO_BAD)
	var gain := (Lang.t("Flotta comprata a %s") if fleet else Lang.t("Armata comprata a %s")) % place
	var bonus := Lang.t("Con la guarnigione la provincia passa a voi.") if province != "" else Lang.t("Le truppe e il loro comandante ora combattono per voi.")
	return _w(Lang.t("Intrighi"), gain, text, bonus, "tradimento", region, ESITO_GOOD)


## Malcontento dei generali (11/12/2026, richiesta di Federico): la guerra civile si annuncia `anni_preavviso` anni prima,
## con i generali poco fedeli uno per uno, perche' il giocatore possa togliere loro il comando o farli assassinare. Finestra
## il primo anno e l'ultimo prima che possa scoppiare; negli altri anni solo il resoconto.
static func _unrest(state: GameState, e: Dictionary, key: String, actor: String, region: String) -> Dictionary:
	var years := CampaignUiText.int_of(e.get("anni"), 0)
	if actor != key or (not bool(e.get("primo", false)) and years != 1):
		return {}
	var lines: Array[String] = []
	for id in CampaignUiText.list_of(e.get("generali")):
		var c := state.character(int(id))
		if c == null or not c.alive:
			continue
		var line := "• %s, %s %d" % [c.full_name(), Lang.t("lealtà"), c.effective(Character.ATTR_LOYALTY, state.rules, state.campaign)]
		var a := state.army(c.army) if c.army > 0 else null
		if a != null and a.faction == c.faction:
			line += " · " + Lang.t("%d uomini a %s") % [a.men_total(), CampaignUiText.region_name(state, a.region)]
		if c.title != "":
			line += " · " + Lang.t("governa %s") % CampaignUiText.region_name(state, c.title)
		lines.append(line)
	var head := Lang.t("Nel regno cresce il malcontento: molti generali sono poco fedeli e comandano il %d%% delle truppe.") % roundi(float(e.get("forza", 0.0)) * 100.0)
	var text := head + ("\n" + "\n".join(lines) if not lines.is_empty() else "")
	var when := Lang.t("Tra %d anni potrebbe scoppiare la guerra civile.") % years if years > 1 else Lang.t("Dal prossimo anno potrebbe scoppiare la guerra civile.")
	var effect := when + " " + Lang.t("Togliete il comando ai più pericolosi, fateli assassinare o rafforzate l'influenza del re.")
	var title := Lang.t("Malcontento dei generali") if bool(e.get("primo", false)) else Lang.t("Il malcontento non si placa")
	return _w(Lang.t("Guerra civile"), title, text, effect, "tradimento", region, ESITO_BAD)


static func _w(category: String, title: String, text: String, effect: String, theme: String, place: String, outcome: String) -> Dictionary:
	return {"categoria": category, "titolo": title, "testo": text, "effetto": effect, "tema": theme, "luogo": place, "esito": outcome}


## Vero se la provincia e' del giocatore (o l'evento nomina il giocatore come proprietario).
static func _owned_or_ours(state: GameState, region: String, owner: String, key: String) -> bool:
	if owner == key:
		return true
	var p := state.province(region) if region != "" else null
	return p != null and p.owner == key


## La prima fazione diversa dal giocatore nominata dall'evento ("" se nessuna).
static func _other_faction(state: GameState, e: Dictionary, key: String) -> String:
	for k in ["fazione", "con", "contro", "destinatario", "a", "da", "bersaglio", "vittima_fazione", "fazione_vittima"]:
		var id := SimUtil.norm(CampaignUiText.text_of(e.get(k)))
		if id != "" and id != key and state.faction(id) != null:
			return id
	return ""
