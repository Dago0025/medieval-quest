extends SceneTree
## Fluidita' della mappa (ADR-243, issue #1): tempi a mappa ferma, spostando, con la rotella e col mouse. Non e' un test.
## Uso: godot [--headless] --script res://tests/bench/bench_fluidita.gd -- [n=60] [gpu=1] [salva=<nome>] [esito=<file>]
## Senza finestra misura il processore; con la finestra anche la scheda video.
var m: Node
func _initialize() -> void: _run()
func arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with(k + "="): return str(a).substr(k.length() + 1)
	return d
var _out := ""
func say(a, b = "", c = "", d = "", e = "", f = "", g = "", h = "") -> void:
	var line := "%s%s%s%s%s%s%s%s" % [a, b, c, d, e, f, g, h]
	print(line)
	_out += line + "\n"
	if arg("esito", "") != "":
		FileAccess.open(arg("esito", ""), FileAccess.WRITE).store_string(_out)
func frames(label: String, n: int, step: Callable) -> void:
	var worst := 0.0; var sum := 0.0; var gw := 0.0; var gm := 0.0; var cr := 0.0
	var wrid: RID = m.get("_world").get_viewport_rid()
	var over := 0
	for i in n:
		var t0 := Time.get_ticks_usec()
		step.call(i)
		await process_frame
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		sum += ms; worst = maxf(worst, ms)
		if ms > 16.6: over += 1
		gw += RenderingServer.viewport_get_measured_render_time_gpu(wrid)
		gm += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		cr += RenderingServer.viewport_get_measured_render_time_cpu(wrid)
	say("%-34s medio %8.1f ms  peggiore %8.1f  >16ms %d/%d | gpu mappa %8.1f  gpu schermo %7.1f  cpu mappa %6.2f" % [label, sum / n, worst, over, n, gw / n, gm / n, cr / n])
func _run() -> void:
	Engine.max_fps = 0
	Scenario.set_auror(arg("salva", "") != "")
	GameLaunch.new_game("FN_FRENCH", "", 12345)
	if arg("salva", "") != "": GameLaunch.load_game(arg("salva", ""))
	m = load("res://scenes/campaign_map.tscn").instantiate()
	root.add_child(m)
	var w := 0
	while (m.get("_state") == null or m.get("_province_modal") == null or not m.get("_ready_to_navigate")) and w < 5000:
		await process_frame
		w += 1
	for i in 10: await process_frame
	RenderingServer.viewport_set_measure_render_time(m.get("_world").get_viewport_rid(), true)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var n := int(arg("n", "60"))
	say("video ", RenderingServer.get_video_adapter_name())
	say("vista mappa ", m.get("_world").size, " schermo ", root.get_visible_rect().size, " zoom ", m.get("_zoom"), " update_mode ", m.get("_world").render_target_update_mode)
	for i in 4: await process_frame
	await frames("ferma", n, func(_i): pass)
	if arg("gpu", "") != "":
		for nm in ["_aged_layer", "_decor_layer", "_border_layer", "_name_layer", "_route_layer"]:
			var l = m.get(nm)
			if l == null: continue
			l.visible = false; var sh = l.get("shown"); if sh != null: l.set("shown", false)
			for i in 3: await process_frame
			await frames("ferma senza " + nm, n, func(_i): pass)
			l.visible = true; if sh != null: l.set("shown", sh)
		m.get("_world").render_target_update_mode = SubViewport.UPDATE_DISABLED
		for i in 3: await process_frame
		await frames("ferma, vista non ridisegnata", n, func(_i): pass)
		m.get("_world").render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var v: Vector2 = root.get_visible_rect().size
	await frames("spostamento", n, func(i): m.call("_pan_screen", v / 2, v / 2 + Vector2(12 if i % 40 < 20 else -12, 4)))
	await frames("zoom avanti", 14, func(_i): m.call("_zoom_at", v / 2, m.get("_zoom") * 1.15))
	await frames("zoom indietro", 28, func(_i): m.call("_zoom_at", v / 2, m.get("_zoom") / 1.15))
	await frames("zoom avanti (2)", 20, func(_i): m.call("_zoom_at", v / 2, m.get("_zoom") * 1.15))
	await frames("mouse sulla mappa", n, func(i): m.call("_update_hover", Vector2(300 + i * 17, 300 + (i * 37) % 500)))
	quit()
