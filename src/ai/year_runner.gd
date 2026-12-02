class_name YearRunner
extends RefCounted
## Un anno di campagna che si ferma sulle battaglie del giocatore (tavola di guerra, ADR-177). Fa le stesse cose di
## `CampaignTurn.advance` (ordini dell'IA, poi fine anno) ma tra le due parti del fine anno scorre le battaglie una alla
## volta: quelle che riguardano il giocatore, secondo la politica scelta, restano in `pending` finche' l'interfaccia non
## chiama `decide`; le altre si risolvono subito in automatico. Con la politica "mai" il risultato e' identico a
## `CampaignTurn.advance` (stesso ordine e stesse estrazioni casuali). Non si salva a meta': l'interfaccia blocca il gioco
## finche' l'anno non e' finito.

var state: GameState = null
var player_id := ""
var policy := TableRules.POLICY_ALWAYS
var rules: TableRules = null
## Battaglia in attesa della scelta del giocatore, null se non ce n'e'.
var pending: PendingBattle = null
## Esiti delle battaglie decise dal giocatore in quest'anno (BattleResult), per l'interfaccia.
var decided: Array[BattleResult] = []
## Risposta di `TurnProcessor.end_year`, valida quando `done` e' vero.
var result := {}
var done := false

var _ctx := {}
var _cursor: FieldBattleCursor = null
var _sieges: Array[SiegeState] = []
var _siege_index := -1


## Avvia l'anno: ordini dell'IA, prima parte del fine anno e battaglie fino alla prima scelta (o fino alla fine).
static func start(game: GameState, player: String, battle_policy: String = "", difficulty: String = "", ai_rules: AiRules = null,
		table_rules: TableRules = null) -> YearRunner:
	var r := YearRunner.new()
	r.state = game
	r.player_id = SimUtil.norm(player)
	r.rules = table_rules if table_rules != null else TableRules.load_default()
	r.policy = TableRules.valid_policy(battle_policy) if battle_policy != "" else r.rules.default_policy
	if game.is_game_over():
		r.result = TurnProcessor.end_year(game)
		r.done = true
		return r
	AiController.plan_year(game, difficulty, ai_rules)
	r._ctx = TurnProcessor.begin_year(game)
	if not bool(r._ctx["ok"]):
		r.result = r._ctx["risposta"]
		r.done = true
		return r
	r._cursor = FieldBattleCursor.start(game)
	r._advance()
	return r


## Risolve la battaglia in attesa con la scelta del giocatore ({"modo": "auto" | "ritirata" | "tavola", ...}) e prosegue.
func decide(choice: Dictionary) -> BattleResult:
	if pending == null or done:
		return null
	var r := WarProcessor.resolve_pending(state, pending, choice)
	decided.append(r)
	pending = null
	_advance()
	return r


## Risolve in automatico questa e tutte le battaglie successive dell'anno (pulsante «risolvi in automatico le restanti»).
func auto_rest() -> void:
	policy = TableRules.POLICY_NEVER
	if pending != null:
		decide({"modo": PendingBattle.MODE_AUTO})


func _advance() -> void:
	while _siege_index < 0:
		var p := _cursor.next(state)
		if p == null:
			break
		if rules.asks(state, p, player_id, policy):
			pending = p
			return
		WarProcessor.resolve_pending(state, p, {})
	# poi gli assedi (ADR-177): assalti e sortite che riguardano il giocatore si fermano come le battaglie
	if _siege_index < 0:
		_sieges = WarProcessor.siege_queue(state)
		_siege_index = 0
	while _siege_index < _sieges.size():
		var siege := _sieges[_siege_index]
		_siege_index += 1
		if state.siege_in(siege.region) != siege:
			continue
		var sp := WarProcessor.prepare_siege_battle(state, siege)
		if sp == null:
			continue
		if rules.asks(state, sp, player_id, policy):
			pending = sp
			return
		WarProcessor.resolve_pending(state, sp, {})
	result = TurnProcessor.rest_of_year(state, _ctx)
	state.ai_orders_horde = false
	done = true
