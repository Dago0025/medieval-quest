class_name CampaignUiRoutes
extends RefCounted
## Testi della finestra dei carovanieri (RouteRequests, 18/12/2026): stessa forma delle scelte dei luoghi leggendari
## (CampaignUiSites.choice_window), cosi' la mappa usa la stessa finestra illustrata. Funzioni pure.


## {"titolo", "testo", "categoria", "opzioni": [{"testo", "nota", "problema"}]}; vuoto se la richiesta non c'e'.
static func request_window(state: GameState, faction_id: String, request_id: int) -> Dictionary:
	var req := RouteRequests.request(state, request_id)
	if req.is_empty() or str(req["fazione"]) != SimUtil.norm(faction_id):
		return {}
	var c := RouteRequests.cfg(state)
	var route_id := str(req["rotta"])
	var rt := RouteRequests._route(state, route_id)
	var value := TradeRoutes.value_of(state, rt) if rt != null else 0.0
	var where := WarProcessor.region_label(state, str(req["regione"]))
	var band := state.army(int(req["banda"]))
	var men := band.men_total() if band != null else 0
	var label := rt.label() if rt != null else route_id
	var text := Lang.t("Una banda di predoni di circa %d uomini assale le carovane a %s, sulla %s. I capi carovana si presentano alla tua corte: chiedono protezione, e sono pronti a pagarla.") % [men, where, label]
	text += "\n" + Lang.t("Fiducia dei mercanti della %s verso di te: %d su 100.") % [label, RouteRequests.trust(state, faction_id, route_id)]
	var notes := [
		Lang.t("Patto: sconfiggi i predoni entro %d anni. Premio %d denari, fiducia +%d; se fallisci, fiducia %d.") % [c.hunt_years, roundi(value * c.hunt_reward), c.hunt_trust, c.hunt_fail],
		Lang.t("Patto: tieni un esercito sulla tappa per %d anni. Transito +%d%% sulla rotta e fiducia +%d l'anno; se lo sposti prima, fiducia %d.") % [c.escort_years, roundi(c.escort_bonus * 100.0), c.escort_trust, c.escort_break],
		Lang.t("Subito %d denari. Fiducia %d e i mercanti deviano per %d anni (valore della rotta -%d%%).") % [roundi(value * c.toll), c.toll_trust, c.detour_years, roundi(c.detour * 100.0)],
		Lang.t("Fiducia %d.") % c.refuse_trust,
	]
	var texts := [Lang.t("Darò la caccia ai predoni"), Lang.t("Le carovane avranno scorta"), Lang.t("Pagate un pedaggio per passare"), Lang.t("Non è affar mio")]
	var options: Array = []
	for i in 4:
		options.append({"testo": texts[i], "nota": notes[i], "problema": RouteRequests.option_problem(state, req, i)})
	return {"titolo": Lang.t("I carovanieri chiedono aiuto"), "testo": text, "categoria": Lang.t("Rotte commerciali") + " · " + label,
		"opzioni": options, "tema": caravan_theme(state, route_id)}


## Tavola dei predoni su una rotta (rotte vive, 18/12/2026, assets/eventi/<tema>): pellegrini assaliti sulla Via dei
## Pellegrini, la carovana dell'Hajj sulla via di Mecca, la carovana assalita altrove.
static func raid_theme(state: GameState, route_id: String) -> String:
	var rt := RouteRequests._route(state, route_id)
	if rt != null and rt.pilgrimage == PilgrimRoutes.CHRISTIANS:
		return "pellegrini_assaliti"
	if rt != null and rt.pilgrimage != "":
		return "hajj"
	return "predoni"


## Tavola dei carovanieri che chiedono aiuto o chiudono un patto: la carovana dell'Hajj sulla via di Mecca, altrimenti i capi
## carovana a corte.
static func caravan_theme(state: GameState, route_id: String) -> String:
	var rt := RouteRequests._route(state, route_id)
	return "hajj" if rt != null and rt.pilgrimage != "" and rt.pilgrimage != PilgrimRoutes.CHRISTIANS else "carovanieri"


# --- scheda rapida di una rotta (clic sulla linea, 18/12/2026) --------------------------------------------------------

const DESCRIPTIONS := "res://data/mappa_mondo/rotte_descrizioni.cfg"
static var _descriptions: ConfigFile = null


## Descrizione breve della rotta nella lingua del gioco ("" se manca).
static func description(route_id: String) -> String:
	if _descriptions == null:
		_descriptions = ConfigFile.new()
		_descriptions.load(DESCRIPTIONS)
	return str(_descriptions.get_value(route_id, "en" if Lang.is_english() else "it", ""))


## Dati per RegionCard.show_for: nome, tipo e anni, stato (pillola), valore, tappe, fiducia, descrizione, capolinea,
## merci, predoni presenti e patti del giocatore sulla rotta. Vuoto se la rotta non c'e'.
static func route_card(state: GameState, player_id: String, route_id: String) -> Dictionary:
	var rt := RouteRequests._route(state, route_id)
	if rt == null:
		return {}
	var kind := Lang.t("Via di pellegrinaggio") if rt.pilgrimage != "" else (Lang.t("Rotta oceanica") if rt.is_ocean() else Lang.t("Rotta commerciale"))
	if rt.pilgrimage == PilgrimRoutes.CHRISTIANS:
		kind += " · " + Lang.t("cristiana")
	elif rt.pilgrimage == PilgrimRoutes.MUSLIMS:
		kind += " · " + Lang.t("musulmana")
	var d := {"regione": "", "nome": rt.label(), "sottotitolo": kind, "dettagli": false}
	var open := TradeRoutes.is_open(state, rt)
	var risk := roundi((1.0 - TradeRoutes.risk_factor(state, rt)) * 100.0) if open else 0
	var status := Lang.t("Chiusa")
	var color := UiTheme.INK_FAINT
	if open:
		status = Lang.t("Apogeo") if TradeRoutes.in_peak(state, rt) else Lang.t("Attiva")
		color = UiTheme.INK_GOOD
		if risk > 0:
			status = Lang.t("A rischio: -%d%%") % risk
			color = UiTheme.INK_BAD
	var note := Lang.t("Da %s a %s, %d tappe.") % [WarProcessor.region_label(state, rt.regions[0]), WarProcessor.region_label(state, rt.regions[-1]), rt.regions.size()]
	if not open and rt.is_ocean():
		note += " " + Lang.t("Si apre al contatto tra i due continenti.")
	d["rischio"] = {"testo": status, "nota": note, "colore": color}
	var mine := 0
	var transit := 0
	for reg in rt.regions:
		var p := state.province(reg)
		if p != null and p.owner == player_id:
			mine += 1
			for part in TradeRoutes.transit_parts(state, p):
				if (part["rotta"] as TradeRoutes.Route).id == rt.id:
					transit += roundi(float(part["valore"]))
	d["dati"] = [
		[Lang.t("Valore"), str(roundi(TradeRoutes.value_of(state, rt))), Lang.t("Valore annuo della rotta in denari: merci dei capolinea, o flusso dei pellegrini")],
		[Lang.t("Tappe tue"), "%d/%d" % [mine, rt.regions.size()], Lang.t("Province della rotta che possiedi")],
		[Lang.t("Fiducia"), str(RouteRequests.trust(state, player_id, rt.id)), Lang.t("Fiducia dei mercanti verso di te (0-100): cambia il transito che incassi")],
	]
	var lines := PackedStringArray()
	var text := description(rt.id)
	if text != "":
		lines.append(text)
	if mine > 0:
		lines.append(Lang.t("Transito per te: %d denari l'anno.") % transit)
	if not rt.goods.is_empty() and not Lang.is_english():   # le merci dei dati sono scritte in italiano
		lines.append(Lang.t("Merci: %s.") % ", ".join(rt.goods))
	var bands := PackedStringArray()
	for reg in rt.regions:
		if not RouteBands.raiders_in(state, reg).is_empty():
			bands.append(WarProcessor.region_label(state, reg))
	if not bands.is_empty():
		lines.append(Lang.t("Predoni a: %s.") % ", ".join(bands))
	for pact in state.route_pacts:
		if str(pact["rotta"]) == rt.id and str(pact["fazione"]) == player_id:
			lines.append((Lang.t("Patto in corso: caccia ai predoni fino al %d.") if str(pact["tipo"]) == "caccia"
				else Lang.t("Patto in corso: scorta fino al %d.")) % int(pact["fino_a"]))
	d["righe"] = lines
	return d
