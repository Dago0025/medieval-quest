class_name FactionState
extends RefCounted
## Stato dinamico di una fazione.

const SPEND_BUILDINGS := "costruzioni"
const SPEND_RECRUITS := "arruolamenti"
const SPEND_RETRAIN := "riaddestramento"
const SPEND_MERCENARIES := "mercenari"
const SPEND_BRIBES := "corruzione"

var id := ""
var treasury := 0
var alive := true
var is_player := false
## Dettaglio dell'ultimo fine anno: agricoltura, miniere, commercio, mantenimento, netto.
var last_income := {}
## Reddito netto degli ultimi anni (al massimo `HISTORY_YEARS`), dal piu' vecchio: [{"anno", "netto"}]. Serve al grafico
## del saldo nella finestra Economia (veste moderna, ADR-168); i salvataggi precedenti partono vuoti.
var income_history: Array[Dictionary] = []
const HISTORY_YEARS := 10
## Spese dell'anno in corso per voce, in denari (i rimborsi tolgono): "costruzioni", "arruolamenti", "riaddestramento",
## "mercenari", "corruzione" (segnalazione di Federico, 2026-11-13: il tesoro scendeva con il reddito netto in attivo, perche'
## il reddito non conta le spese, per esempio le code ripetute). A fine anno vanno in `last_income["spese"]`.
var spent := {}
## Tesoro alla chiusura dell'ultimo fine anno (-1 = non noto, salvataggi precedenti): la differenza con il tesoro alla chiusura
## seguente e' il saldo reale dell'anno (`last_income["saldo"]`).
var treasury_mark := -1
## Fase 5c: scomunica papale (`PapacyProcessor`). Solo una fazione cattolica puo' essere scomunicata; l'anno e' quello
## dell'evento (0 = mai) e `excommunication_leader` l'id del capo al momento (0 = nessuno): la scomunica cade alla morte
## del capo scomunicato o del Papa.
var excommunicated := false
## ADR-114: anni consecutivi da fazione estinta (insurrezione lealista nella finestra di province.cfg [insurrezioni]) e
## insurrezioni gia' tentate (l'armata seguente e' piu' grande). Zero per le fazioni vive.
var dead_years := 0
var uprisings := 0
## Anno dell'ultima guerra civile (10/12/2026: fra una e l'altra almeno `anni_tra_guerre`; -1 = mai).
var last_civil_war := -1
## Anno in cui e' cominciato il malcontento dei generali (11/12/2026: preavviso della guerra civile; -1 = nessuno).
var civil_unrest := -1
## Orda della steppa (12/12/2026, `SteppeHorde`): ultimo anno della modalita' Orda (0 = non attiva). Salvato «orda_steppa».
var steppe_horde_until := 0
var excommunication_year := 0
var excommunication_leader := 0
## Piano del commercio navale dell'IA (ADR-053, `AiTrade`): zone di mare da presidiare con una nave ciascuna e anno in cui
## e' stato fatto (-1 = mai). La simulazione non lo legge; si salva perche' l'IA ripianifica solo ogni qualche anno.
var ai_trade_zones := PackedStringArray()
var ai_trade_year := -1
## Spedizione oltremare dell'IA (10/12/2026, `AiOverseas`): {"bersaglio", "porto", "rotta" (zone di mare), "dal"} o {}.
## La simulazione non la legge; si salva perche' il ponte di navi si costruisce in piu' anni.
var ai_overseas := {}
## Informazioni delle spie (missione «spiare», 18/11/2026): "P:<provincia>" o "A:<id esercito>" -> ultimo anno valido.
var intel := {}
## Rancori (specifica «IA competitiva» §3.6, `Rivalry`): id fazione -> punti, crescono con le province perse e calano ogni anno.
var grudges := {}
## Campagne militari dell'IA in corso (`AiCampaign`): [{"bersaglio", "raccolta", "dal", "tipo"}]. La simulazione non le legge;
## si salvano perche' una campagna dura piu' anni.
var ai_campaigns: Array[Dictionary] = []
## Direttive strategiche dell'IA (ADR-202, `AiDirectives`): le scrive Claude prima del fine anno, l'IA del gioco le legge.
## La simulazione non le legge; si salvano perche' valgono piu' anni e rendono ripetibili gli ordini dopo un caricamento.
var ai_directives := {}


func _init(faction_id: String = "", start_treasury: int = 0, is_alive: bool = true) -> void:
	id = faction_id
	treasury = start_treasury
	treasury_mark = start_treasury   # partita nuova: il primo saldo parte dal tesoro iniziale (from_dict lo sovrascrive)
	alive = is_alive


## Spesa: toglie dal tesoro e la registra sotto `category` (vedi `spent`).
func spend(amount: int, category: String) -> void:
	treasury -= amount
	spent[category] = int(spent.get(category, 0)) + amount


## Rimborso di una spesa: torna nel tesoro e si toglie dalla voce `category`.
func refund(amount: int, category: String) -> void:
	treasury += amount
	spent[category] = int(spent.get(category, 0)) - amount


## Registra il reddito netto di un fine anno nello storico (tiene gli ultimi `HISTORY_YEARS`).
func record_income(year: int, net: int) -> void:
	income_history.append({"anno": year, "netto": net})
	while income_history.size() > HISTORY_YEARS:
		income_history.pop_front()


## Chiude l'anno: saldo reale (variazione del tesoro dall'ultima chiusura, se nota) e spese per voce in `last_income`.
func close_year() -> void:
	if treasury_mark >= 0:
		last_income["saldo"] = treasury - treasury_mark
	var closed := {}
	for key in spent:
		if int(spent[key]) != 0:
			closed[key] = int(spent[key])
	last_income["spese"] = closed
	spent = {}
	treasury_mark = treasury


func to_dict() -> Dictionary:
	var d := {"id": id, "tesoro": treasury, "viva": alive, "giocatore": is_player, "ultimo_reddito": last_income.duplicate(true)}
	if not spent.is_empty():
		d["spese_anno"] = spent.duplicate()
	if treasury_mark >= 0:
		d["tesoro_chiusura"] = treasury_mark
	# fase 5c: compare solo per le fazioni scomunicate (i salvataggi precedenti non l'hanno)
	if excommunicated:
		d["scomunicata"] = true
		d["anno_scomunica"] = excommunication_year
		d["capo_scomunica"] = excommunication_leader
	if ai_trade_year >= 0:
		d["rotte_ia"] = {"anno": ai_trade_year, "zone": Array(ai_trade_zones)}
	if not ai_overseas.is_empty():
		d["oltremare_ia"] = ai_overseas.duplicate(true)
	if not intel.is_empty():
		d["spionaggio"] = intel.duplicate()
	if not income_history.is_empty():
		d["storico_redditi"] = income_history.duplicate(true)
	if dead_years > 0:
		d["anni_estinta"] = dead_years
	if uprisings > 0:
		d["insurrezioni"] = uprisings
	if last_civil_war >= 0:
		d["ultima_guerra_civile"] = last_civil_war
	if civil_unrest >= 0:
		d["malcontento"] = civil_unrest
	if steppe_horde_until > 0:
		d["orda_steppa"] = steppe_horde_until
	if not grudges.is_empty():
		d["rancori"] = grudges.duplicate()
	if not ai_campaigns.is_empty():
		d["campagne_ia"] = ai_campaigns.duplicate(true)
	if not ai_directives.is_empty():
		d["direttive_ia"] = ai_directives.duplicate(true)
	return d


static func from_dict(d: Dictionary) -> FactionState:
	var f := FactionState.new(str(d.get("id", "")), int(d.get("tesoro", 0)), bool(d.get("viva", true)))
	f.is_player = bool(d.get("giocatore", false))
	var li: Dictionary = d.get("ultimo_reddito", {})
	f.last_income = li.duplicate(true)
	var sp: Variant = d.get("spese_anno", {})
	if typeof(sp) == TYPE_DICTIONARY:
		for key in sp:
			f.spent[str(key)] = int(sp[key])
	# salvataggi precedenti: il primo saldo parte dal tesoro al caricamento (le spese da li' in poi sono registrate)
	f.treasury_mark = int(d.get("tesoro_chiusura", f.treasury))
	f.excommunicated = bool(d.get("scomunicata", false))
	f.dead_years = int(d.get("anni_estinta", 0))
	var hist: Variant = d.get("storico_redditi", [])
	if typeof(hist) == TYPE_ARRAY:
		for h in hist:
			if typeof(h) == TYPE_DICTIONARY:
				f.income_history.append({"anno": int(h.get("anno", 0)), "netto": int(h.get("netto", 0))})
	f.uprisings = int(d.get("insurrezioni", 0))
	f.last_civil_war = int(d.get("ultima_guerra_civile", -1))
	f.civil_unrest = int(d.get("malcontento", -1))
	f.steppe_horde_until = int(d.get("orda_steppa", 0))
	if f.excommunicated:
		f.excommunication_year = int(d.get("anno_scomunica", 0))
		f.excommunication_leader = int(d.get("capo_scomunica", 0))
	var routes: Variant = d.get("rotte_ia", null)
	if typeof(routes) == TYPE_DICTIONARY:
		var rd: Dictionary = routes
		f.ai_trade_year = int(rd.get("anno", -1))
		f.ai_trade_zones = SimUtil.strings_from(rd.get("zone", []))
	var overseas: Variant = d.get("oltremare_ia", null)
	if typeof(overseas) == TYPE_DICTIONARY:
		var od: Dictionary = overseas
		f.ai_overseas = {"bersaglio": str(od.get("bersaglio", "")), "porto": str(od.get("porto", "")),
			"rotta": Array(SimUtil.strings_from(od.get("rotta", []))), "dal": int(od.get("dal", 0))}
	var grudge_data: Variant = d.get("rancori", {})
	if typeof(grudge_data) == TYPE_DICTIONARY:
		for key in grudge_data:
			f.grudges[str(key)] = float(grudge_data[key])
	var campaigns: Variant = d.get("campagne_ia", [])
	if typeof(campaigns) == TYPE_ARRAY:
		for c in campaigns:
			if typeof(c) == TYPE_DICTIONARY:
				f.ai_campaigns.append({"bersaglio": str(c.get("bersaglio", "")), "raccolta": str(c.get("raccolta", "")),
					"dal": int(c.get("dal", 0)), "tipo": str(c.get("tipo", ""))})
	f.ai_directives = AiDirectives.from_save(d.get("direttive_ia", null))
	var intel_data: Variant = d.get("spionaggio", {})
	if typeof(intel_data) == TYPE_DICTIONARY:
		for key in intel_data:
			f.intel[str(key)] = int(intel_data[key])
	return f
