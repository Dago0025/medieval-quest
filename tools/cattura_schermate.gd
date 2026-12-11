extends SceneTree
## Screenshot per il sito medievalquest.site e il README (11/12/2026): partita nuova (MQ_FAZIONE, predefinita Bizantini, seme
## 20261211) nella lingua MQ_LINGUA, passi in MQ_PASSI separati da ';' (azione:argomento), immagini in MQ_USCITA/<nome>.png.
## MQ_SCENA carica un'altra scena (es. res://scenes/main_menu.tscn), MQ_AVVIO = ms di attesa iniziale (25000).
## Uso (Linux, senza schermo): MQ_USCITA=/tmp/foto MQ_LINGUA=en MQ_PASSI="vista:ID_HUNGARY:2.2;foto:europa" \
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --resolution 1920x1080 --script res://tools/cattura_schermate.gd
## Azioni: vista (regione:fattore di zoom), focus, castello, scheda (tab della finestra provincia), pannello (tab della scheda
## a destra), personaggio (capo|erede|generale|principessa|id, anche @FN_FAZIONE), agente (tipo), diplomazia, economia,
## dominio, regnanti, corte, luogo, evento (indice dell'evento storico), proposta (FN_ che propone l'alleanza), raduna
## (regione: unita' del giocatore in quell'armata, max 10), armata (prima|id|regione), chiama (metodo della mappa), esc,
## attendi (ms), foto (nome).

var _map: Node = null
var _frames := 0
var _steps: PackedStringArray = []
var _until := 0


func _initialize() -> void:
	var lang := OS.get_environment("MQ_LINGUA")
	if lang != "":
		UserSettings.set_value("lingua", lang)
		Lang.set_language(lang)
	GameLaunch.new_game(OS.get_environment("MQ_FAZIONE") if OS.get_environment("MQ_FAZIONE") != "" else "FN_BYZANTINE", "normale", 20261211)
	GameAudio.enabled = false
	_steps = OS.get_environment("MQ_PASSI").split(";", false)
	var scene: PackedScene = load(OS.get_environment("MQ_SCENA") if OS.get_environment("MQ_SCENA") != "" else "res://scenes/campaign_map.tscn")
	_map = scene.instantiate()
	root.add_child(_map)
	_until = Time.get_ticks_msec() + int(OS.get_environment("MQ_AVVIO") if OS.get_environment("MQ_AVVIO") != "" else "25000")


func _state() -> GameState:
	return _map.get("_state")


func _char(which: String) -> int:
	var s := _state()
	var pid: String = _map.get("_player_id")
	if which.contains("@"):
		pid = which.split("@")[1]
		which = which.split("@")[0]
	if which.is_valid_int():
		return int(which)
	for c in s.characters:
		if c.faction != pid or not c.alive:
			continue
		if which == "capo" and c.role == Character.ROLE_LEADER: return c.id
		if which == "erede" and c.role == Character.ROLE_HEIR: return c.id
		if which == "generale" and c.role == Character.ROLE_GENERAL: return c.id
		if which == "principessa" and c.role == Character.ROLE_PRINCESS: return c.id
	return -1


func _do(step: String) -> void:
	var p := step.split(":", true, 1)
	var act := p[0].strip_edges()
	var arg := p[1].strip_edges() if p.size() > 1 else ""
	_until = Time.get_ticks_msec() + 2500
	match act:
		"focus": _map.call("_focus_region_if_known", arg)
		"vista":
			var q := arg.split(":")
			var anchors: Dictionary = _map.get("_anchors")
			_map.call("_pan_to", anchors[q[0]], float(_map.get("_zoom")) * float(q[1]))
		"castello": _map.call("_select_castle", arg)
		"scheda": _map.call("_open_province_modal", int(arg))
		"pannello":
			_map.set("_province_tab", int(arg))
			_map.call("_show_province_sheet")
		"personaggio": _map.call("_show_character_info", _char(arg))
		"diplomazia": _map.call("_toggle_diplomacy")
		"economia": _map.call("_toggle_economy")
		"dominio": _map.call("_toggle_standings")
		"regnanti": _map.call("_toggle_rulers")
		"corte": _map.call("_toggle_court")
		"luogo": _map.call("_show_site_sheet", arg)
		"evento":
			var st := _state()
			EventProcessor.apply_historical(st, st.rules.events.historical(int(arg)))
			var e: Dictionary = st.events[st.events.size() - 1]
			for k in range(st.events.size() - 1, -1, -1):
				if str(st.events[k].get("tipo", "")) == GameState.EV_HISTORICAL:
					e = st.events[k]
					break
			_map.call("_show_illustrated", CampaignUiEvents.historical_window(st, e))
		"armata":
			var s := _state()
			var pid: String = _map.get("_player_id")
			for a in s.armies:
				if a.faction == pid and not a.is_fleet and not a.stacks.is_empty() and (arg == "prima" or str(a.id) == arg or a.region == arg):
					_map.call("_select_army", a.id)
					break
		"esc":
			for i in 1:
				var ev := InputEventKey.new()
				ev.keycode = KEY_ESCAPE
				ev.pressed = true
				Input.parse_input_event(ev)
				var up := ev.duplicate()
				up.pressed = false
				Input.parse_input_event(up)
		"agente":
			var s2 := _state()
			var pid2: String = _map.get("_player_id")
			for ag in s2.agents:
				if ag.faction == pid2 and ag.type_name == arg:
					_map.call("_show_agent_sheet", ag)
					break
		"proposta":
			var s3 := _state()
			var pid3: String = _map.get("_player_id")
			var agent_id := 0
			var region := ""
			for ag in s3.agents:
				if ag.faction == arg:
					agent_id = ag.id
					region = ag.region
					break
			var pr_id := s3.next_proposal_id
			s3.next_proposal_id += 1
			s3.pending_proposals.append({"id": pr_id, "da": arg, "a": pid3, "tipo": AgentMissions.ALLIANCE, "agente": agent_id,
				"regione": region, "anno": s3.year, "scadenza": s3.year + 1})
			var q3: Array[int] = [pr_id]
			_map.set("_proposal_queue", q3)
			_map.call("_show_next_proposal")
		"raduna":
			var s4 := _state()
			var pid4: String = _map.get("_player_id")
			var target: Army = null
			for a in s4.armies:
				if a.faction == pid4 and not a.is_fleet and a.region == arg:
					target = a
					break
			for a in s4.armies:
				if target == null or a == target or a.faction != pid4 or a.is_fleet:
					continue
				while not a.stacks.is_empty() and target.stacks.size() < 10:
					target.stacks.append(a.stacks.pop_back())
		"attendi": _until = Time.get_ticks_msec() + int(arg)
		"chiama": _map.call(arg)
		"foto":
			var img := root.get_viewport().get_texture().get_image()
			img.save_png(OS.get_environment("MQ_USCITA") + "/%s.png" % arg)
			print("foto ", arg)
			_until = 0
		_: print("azione sconosciuta ", act)


func _process(_delta: float) -> bool:
	_frames += 1
	if Time.get_ticks_msec() < _until or (OS.get_environment("MQ_SCENA") == "" and _map.get("_state") == null):
		return false
	if _steps.is_empty():
		quit(0)
		return false
	var step := _steps[0]
	_steps.remove_at(0)
	_do(step)
	return false
