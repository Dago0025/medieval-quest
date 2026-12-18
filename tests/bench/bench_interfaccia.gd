extends SceneTree
## Misura dei tempi dell'interfaccia della provincia (richiesta di Federico del 18/12/2026). Non e' un test.
## Uso: godot --headless --script res://tests/bench/bench_interfaccia.gd -- auror [salva=<salvataggio in user://salvataggi>]

var m: Node

func _initialize() -> void:
	_run()

func _t(label: String, c: Callable, frames: int = 2) -> void:
	var t0 := Time.get_ticks_usec()
	c.call()
	var t1 := Time.get_ticks_usec()
	for i in frames:
		await process_frame
	var t2 := Time.get_ticks_usec()
	print("%-40s chiamata %7.1f ms, con %d fotogrammi %7.1f ms" % [label, (t1 - t0) / 1000.0, frames, (t2 - t0) / 1000.0])

func _run() -> void:
	var auror := OS.get_cmdline_user_args().has("auror")
	Scenario.set_auror(auror)
	GameLaunch.new_game("FN_DANISH" if auror else "FN_FRENCH", "", 12345)
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("salva="):
			GameLaunch.load_game(str(a).substr(6))
	m = load("res://scenes/campaign_map.tscn").instantiate()
	root.add_child(m)
	var waited := 0
	while (m.get("_state") == null or m.get("_province_modal") == null) and waited < 3000:
		await process_frame
		waited += 1
	for i in 30:
		await process_frame
	var s: GameState = m.get("_state")
	var pid: String = m.get("_player_id")
	var own := s.provinces_of(pid)
	print("pronta dopo %d fotogrammi; %s, %d province" % [waited, pid, own.size()])
	var regs: Array = []
	own.sort_custom(func(x, y): return x.id < y.id)
	for p in own.slice(0, 6):
		regs.append(s.campaign.region(p.id))
	for r in regs:
		await _t("seleziona %s" % r.id, func(): m.call("_select", r))
	m.call("_select", regs[0])
	await _t("apri finestra provincia (arruola)", func(): m.call("_open_province_modal", 1))
	for i in 4:
		await _t("provincia successiva (arruola)", func(): m.call("_cycle_province", 1))
	await _t("apri finestra provincia (costruisci)", func(): m.call("_open_province_modal", 0))
	for i in 3:
		await _t("provincia successiva (costruisci)", func(): m.call("_cycle_province", 1))
	var sel = m.get("_selected")
	await _t("_apply_tint", Callable(m, "_apply_tint"), 1)
	await _t("_refresh_agent_panel", Callable(m, "_refresh_agent_panel"), 1)
	await _t("_select (stessa)", func(): m.call("_select", sel), 1)
	m.set("_province_details", true)
	await _t("_select con dettagli", func(): m.call("_select", sel), 1)
	if m.has_method("_show_province_sheet"):
		await _t("_show_province_sheet", Callable(m, "_show_province_sheet"), 1)
		var pr2: ProvinceState = s.province(sel.id)
		await _t("  owner_line", func(): CampaignUiDetails.owner_line(s, pr2), 0)
		await _t("  loyalty_status", func(): CampaignUiText.loyalty_status(s, pr2), 0)
		await _t("  Economy.province_income", func(): Economy.province_income(s, pr2), 0)
		await _t("  Economy.province_income (2a)", func(): Economy.province_income(s, pr2), 0)
		await _t("  ports_reached", func(): CampaignUiDetails.ports_reached(s, pr2), 0)
		await _t("  TradeRoutes.province_lines", func(): TradeRoutes.province_lines(s, pr2), 0)
		await _t("  faith_note", func(): CampaignUiDetails.faith_note(s, pr2), 0)
		await _t("  jobs", func(): CampaignUiDetails.jobs(s, pr2), 0)
		await _t("  visible_agents_in", func(): CampaignUiAgents.visible_agents_in(s, sel.id, pid), 0)
		await _t("  SpyIntel.knows_province", func(): SpyIntel.knows_province(s, pid, sel.id), 0)
		var d := {}
		await _t("CampaignUiDetails.province_overview", func(): d.merge(CampaignUiDetails.province_overview(s, pid, sel.id)), 1)
		var icon_of := func(kind: String, key: String, lvl: int) -> Texture2D: return null
		await _t("DetailViews.province_overview", func(): DetailViews.province_overview(s, d, {}, icon_of, false).free(), 1)
		await _t("DetailViews.buildings_strip", func(): DetailViews.buildings_strip(s, d, {}, icon_of).free(), 1)
		for tab in [1, 2, 3]:
			m.set("_province_tab", tab)
			await _t("_show_province_sheet scheda %d" % tab, Callable(m, "_show_province_sheet"), 1)
		m.set("_province_tab", 0)
	m.set("_province_details", false)
	await _t("next_province", func(): CampaignUiQueues.next_province(s, pid, sel.id, 1, false), 1)
	var prov: ProvinceState = s.province(m.get("_selected").id)
	var card: Dictionary = m.call("_region_card_data", m.get("_selected"))
	await _t("_region_card_data", func(): m.call("_region_card_data", m.get("_selected")), 1)
	await _t("_province_backdrop", func(): m.call("_province_backdrop", prov.id, card.get("icona")), 1)
	await _t("window_backdrop", func(): UiTheme.window_backdrop(m.get("_province_modal"), m.call("_province_backdrop", prov.id, card.get("icona"))), 1)
	await _t("_refresh_modal_tab_row", Callable(m, "_refresh_modal_tab_row"), 1)
	await _t("_fill_modal_tab 0", func(): m.call("_fill_modal_tab", prov, 0), 1)
	await _t("_fill_modal_tab 1", func(): m.call("_fill_modal_tab", prov, 1), 1)
	await _t("_refresh_review", Callable(m, "_refresh_review"), 1)
	for name in ["_refresh_province_panel", "_refresh_province_modal", "_refresh_court_panel", "_refresh_queues_panel", "_refresh_top_bar", "_rebuild_markers", "_refresh_army_panel"]:
		if m.has_method(name):
			await _t(name, Callable(m, name), 1)
	# arruolamento: prima unita' arruolabile
	var p: ProvinceState = s.province(m.get("_selected").id)
	var opts := []
	for u in s.units.land_for(pid):
		if bool(GameCommands.can_queue_unit(s, pid, p.id, u.id)["ok"]):
			opts.append(u.id)
	if not opts.is_empty():
		await _t("metti in coda %s" % opts[0], func(): m.call("_on_queue_unit", opts[0]), 3)
	# governatore
	var choices := CampaignUiText.governor_choices(s, p)
	print("candidati governatore: %d" % choices.size())
	for ch in choices:
		var c: Character = ch["personaggio"]
		await _t("assegna governatore", func(): m.call("_assign_governor", c.id), 3)
		break
	var anchor := Button.new()
	m.get("_ui").add_child(anchor)
	for i in 2:
		await _t("apri menu governatore", func(): m.call("_open_governor_menu", anchor), 2)
	quit(0)
