class_name ClaudeProtocol
extends RefCounted
## Richieste e risposte dell'API Messages di Anthropic per l'IA con Claude (ADR-202, prototipo). Solo dati: la rete la fa
## `ClaudeStrategist`. Una richiesta per fazione: istruzioni fisse (in cache, uguali per tutte le fazioni), il riassunto della
## situazione in JSON (`ClaudeBrief`) e l'uscita strutturata (`output_config.format` con lo schema delle direttive): la risposta
## e' un blocco di testo con il JSON, che diventa le direttive (`AiDirectives.validate`). I modelli 5.5 non accettano
## `tool_choice` di tipo "tool" o "any" (prova dell'11/12/2026: HTTP 400), quindi niente strumento obbligatorio.

const SYSTEM_PROMPT := """Sei il consiglio di corte di una fazione in una campagna strategica medievale a turni annuali, sul modello di Medieval: Total War (anni 1000-1700). Decidi soltanto la strategia di lungo periodo della tua fazione: un sistema automatico esegue le tue direttive ogni anno (recluta truppe, costruisce, muove gli eserciti, assedia, manda emissari). Rispondi solo con l'oggetto JSON delle direttive, secondo lo schema richiesto.

Regole del gioco che contano per le tue scelte:
- Vince chi possiede la quota di province indicata in «dominio» (l'85% del totale). Quando una fazione arriva al 70% di quella soglia diventa il «capo da fermare»: le altre fazioni tendono a coalizzarsi contro di lei.
- Attaccare una fazione neutrale le dichiara guerra; attaccare un alleato rompe l'alleanza (tradimento) e peggiora la reputazione. Le tregue non si possono rompere finche' durano.
- Tregue e alleanze si propongono con emissari e principesse: l'altra fazione puo' rifiutare. Chi perde province e' meno disposto ad accettare.
- Fazioni cattoliche: attaccare un'altra fazione cattolica dopo un avvertimento del Papa porta alla scomunica. Il Papato non si attacca da cattolici.
- I numeri di «forza» sono stime della potenza militare (uomini pesati per qualita', comandanti, armi e armature). Per conquistare una provincia serve una forza almeno pari a «serve» nel suo elenco dei bersagli (difensori moltiplicati per la prudenza della fazione); «disponibile» e' la forza libera che il sistema puo' radunare entro cinque province senza sguarnire i confini minacciati. Un bersaglio con disponibile molto sotto serve richiede anni di preparazione.
- I castelli moltiplicano la difesa; le province ricche (reddito alto) valgono di piu'. Il mantenimento delle truppe consuma il reddito: un tesoro che cala ogni anno porta al disastro.
- I ribelli occupano province indipendenti: sono bersagli senza conseguenze diplomatiche.
- Il giocatore umano guida una delle fazioni (segnata con «giocatore»). Trattalo come qualunque altra fazione: per i suoi confini, la sua forza e il suo comportamento.

Cosa decidi:
- rivale: una fazione da indebolire nei prossimi anni (id dall'elenco delle fazioni), oppure stringa vuota.
- bersaglio: l'id di una provincia dell'elenco «bersagli» da conquistare per prima, oppure stringa vuota per consolidare.
- posture verso le fazioni che contano: «guerra» (la si attacca anche se oggi e' neutrale o alleata, e non si chiede tregua finche' la guerra non va male), «pace» (niente guerre nuove contro di lei; se c'e' gia' una guerra si cerca la tregua), «alleanza» (si cerca l'alleanza), «neutrale» (decide il sistema). Elenca al massimo 6 fazioni, solo quelle per cui hai un'intenzione chiara: «guerra» significa attaccarle davvero (per difendersi da chi ti attacca non serve, il sistema difende comunque i confini); «pace» toglie al sistema la possibilita' di attaccarle, quindi usala solo per chiudere una guerra o per evitarne una che non vuoi, non come scelta predefinita verso tutti i vicini. Il motivo deve dire le stesse cose delle posture (se nel motivo cerchi un'alleanza, la postura e' «alleanza»).
- priorita della spesa: «esercito», «economia» o «equilibrio».
- anni: per quanti anni valgono le direttive (da 1 a 3) se non arrivano direttive nuove.
- motivo: al massimo 40 parole in italiano, nella voce di un consigliere di corte, che spiegano la scelta.

Come giocare bene:
- Gioca per vincere, ma in modo credibile per la storia, la religione e la posizione della tua fazione.
- Evita le guerre su piu' fronti: chi combatte tutti perde. Chiudi con una tregua le guerre che vanno male e concentrati su un nemico alla volta.
- Scegli bersagli raggiungibili (disponibile vicino a serve o superiore) e possibilmente vicini all'ultima conquista, per un fronte compatto.
- Tieni conto dei rancori: chi ti ha tolto province e' il rivale naturale, a meno che sia troppo forte.
- Se qualcuno si avvicina alla vittoria, contenerlo e' piu' importante che espandersi.
- Non restare passivo davanti alla fazione piu' forte, giocatore compreso: la pace perpetua con chi cresce ti condanna. Lega a te con alleanze gli altri vicini che la temono, scegline la fazione come rivale e colpisci quando e' impegnata in altre guerre («in_guerra_con») o quando una sua provincia di confine e' alla tua portata (bersagli con disponibile vicino a serve). Tieni la pace con lei solo per riprendere fiato dopo una sconfitta o finche' non hai alleati.
- Resta coerente con le direttive precedenti, salvo un cambiamento chiaro della situazione.
- Usa soltanto id presenti nei dati della situazione."""

## Schema JSON delle direttive (uscita strutturata: oggetti chiusi, niente vincoli numerici; gli anni li limita `AiDirectives`).
static func schema() -> Dictionary:
	return {
		"type": "object",
		"properties": {
			"rivale": {"type": "string", "description": "id della fazione rivale, oppure stringa vuota"},
			"bersaglio": {"type": "string", "description": "id di una provincia dell'elenco bersagli, oppure stringa vuota"},
			"posture": {
				"type": "array",
				"items": {
					"type": "object",
					"properties": {
						"fazione": {"type": "string", "description": "id della fazione"},
						"postura": {"type": "string", "enum": AiDirectives.POSTURES},
					},
					"required": ["fazione", "postura"],
					"additionalProperties": false,
				},
			},
			"priorita": {"type": "string", "enum": AiDirectives.PRIORITIES},
			"anni": {"type": "integer", "description": "da 1 a 3"},
			"motivo": {"type": "string", "description": "al massimo 40 parole in italiano"},
		},
		"required": ["rivale", "bersaglio", "posture", "priorita", "anni", "motivo"],
		"additionalProperties": false,
	}


static func headers(rules: ClaudeRules) -> PackedStringArray:
	return PackedStringArray([
		"content-type: application/json",
		"x-api-key: %s" % rules.api_key,
		"anthropic-version: %s" % rules.api_version,
	])


## Testo del messaggio dell'utente: il riassunto in JSON compatto.
static func user_text(brief: Dictionary) -> String:
	var me: Dictionary = brief.get("tu", {})
	return "Situazione della fazione %s (%s) nell'anno %d, in JSON:\n%s\nRispondi con le direttive della fazione." % [
		str(me.get("nome", "")), str(me.get("id", "")), int(brief.get("anno", 0)), JSON.stringify(brief)]


## Corpo della richiesta (Dictionary da passare a JSON.stringify). Istruzioni in cache (cache_control sul blocco di sistema,
## uguale per tutte le fazioni); uscita strutturata con lo schema delle direttive.
static func body(rules: ClaudeRules, brief: Dictionary) -> Dictionary:
	return {
		"model": rules.model,
		"max_tokens": rules.max_tokens,
		"system": [{"type": "text", "text": SYSTEM_PROMPT, "cache_control": {"type": "ephemeral"}}],
		"output_config": {"format": {"type": "json_schema", "schema": schema()}},
		"messages": [{"role": "user", "content": user_text(brief)}],
	}


## Lettura della risposta HTTP: {"ok", "input" (Dictionary delle direttive), "usage", "errore"}. `result` e' il risultato di
## HTTPRequest (0 = RESULT_SUCCESS), `code` lo stato HTTP.
static func parse(result: int, code: int, text: String) -> Dictionary:
	var out := {"ok": false, "input": {}, "usage": {}, "errore": ""}
	if result != 0:
		out["errore"] = "rete non raggiungibile o tempo scaduto (HTTPRequest %d)" % result
		return out
	var data: Variant = _json(text)
	if typeof(data) != TYPE_DICTIONARY:
		out["errore"] = "risposta non leggibile (HTTP %d)" % code
		return out
	var d: Dictionary = data
	if typeof(d.get("usage", null)) == TYPE_DICTIONARY:
		out["usage"] = d["usage"]
	if code != 200:
		var e: Variant = d.get("error", {})
		var message := str((e as Dictionary).get("message", "")) if typeof(e) == TYPE_DICTIONARY else ""
		out["errore"] = "HTTP %d: %s" % [code, message]
		return out
	var stop := str(d.get("stop_reason", ""))
	if stop == "refusal" or stop == "max_tokens":
		out["errore"] = "risposta interrotta (%s)" % stop
		return out
	var content: Variant = d.get("content", [])
	if typeof(content) == TYPE_ARRAY:
		for block in content:
			if typeof(block) != TYPE_DICTIONARY or str(block.get("type", "")) != "text":
				continue
			var parsed: Variant = _json(str(block.get("text", "")))
			if typeof(parsed) == TYPE_DICTIONARY:
				out["input"] = parsed
				out["ok"] = true
				return out
	out["errore"] = "nessuna direttiva nella risposta"
	return out


## JSON.new: niente errori nel log per i testi non validi.
static func _json(text: String) -> Variant:
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null
