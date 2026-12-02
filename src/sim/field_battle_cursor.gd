class_name FieldBattleCursor
extends RefCounted
## Scorre le battaglie in campo e gli scontri navali del fine anno una alla volta (tavola di guerra, ADR-177), nello
## stesso ordine di prima: regioni contese all'inizio del passo 2 nell'ordine di dichiarazione, poi dentro ogni regione
## una coppia in guerra dopo l'altra (al massimo 32). `next` prepara la battaglia senza risolverla; chi la risolve
## (`WarProcessor.resolve_pending`) cambia lo stato prima della chiamata successiva, esattamente come il vecchio ciclo.

const MAX_PER_REGION := 32

var _contested := {}
var _index := 0
var _guard := 0


static func start(state: GameState) -> FieldBattleCursor:
	var c := FieldBattleCursor.new()
	c._contested = WarProcessor.contested_regions(state)
	return c


## Prossima battaglia da risolvere, null quando non ce ne sono piu'.
func next(state: GameState) -> PendingBattle:
	var regions := state.campaign.regions
	while _index < regions.size():
		var region: CampaignData.Region = regions[_index]
		if not _contested.has(region.id) or _guard >= MAX_PER_REGION:
			_index += 1
			_guard = 0
			continue
		var pending := WarProcessor.prepare_battle(state, region)
		if pending == null:
			_index += 1
			_guard = 0
			continue
		_guard += 1
		return pending
	return null
