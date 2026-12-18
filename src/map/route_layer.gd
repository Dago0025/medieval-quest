class_name RouteLayer
extends Node2D
## Rotte commerciali sulla mappa del mondo (13/12/2026, richiesta di Federico): si vedono solo con il filtro delle rotte
## acceso (tasto T o opzioni della mappa) e da vicino (sotto `zoom_comparsa` di data/regole/rotte.cfg nessuna rotta,
## piena da `zoom_piena`); con il filtro acceso il flusso scorre sempre.
##
## Ogni rotta e' una Line2D con lo shader route_flow sopra un'ombra scura; spessore costante sullo schermo. Le rotte chiuse
## (fuori dagli anni storici, oceaniche prima del contatto) non si disegnano. Niente interrompe una rotta aperta: i tratti
## attorno alle tappe a rischio (ribelli, assedi, guerre) diventano rossicci e il flusso rallenta (Federico, 13/12/2026). Sta sopra confini e velo anticato, sotto nomi e segnalini; non riceve clic.

const SHADER := preload("res://src/map/route_flow.gdshader")
const LINE_PX := 2.6            ## spessore della linea sullo schermo (13/12/2026: piu' sottile, era 4,5)
const SHADOW_PX := 5.0          ## ombra sotto la linea (era 9)
const COLORS := {"terra": Color(0.89, 0.65, 0.24), "mista": Color(0.64, 0.83, 0.55), "mare": Color(0.56, 0.72, 0.91)}
const PEAK_COLOR := Color(0.96, 0.76, 0.32)
## Vie di pellegrinaggio (18/12/2026): bianco perla per i cristiani, verde per l'Hajj.
const PILGRIM_COLORS := {"cristiani": Color(0.95, 0.93, 0.86), "musulmani": Color(0.45, 0.78, 0.50)}
const RISK_COLOR := Color(0.86, 0.40, 0.28)
const SHADOW_COLOR := Color(0.10, 0.07, 0.05, 0.5)

var camera: Camera2D
var shown := true                 ## filtro delle rotte: acceso all'avvio (Federico, 13/12/2026); T lo spegne
var _routes: Array = []           ## TradeRoutes.Route della partita
var _lines: Array[Line2D] = []    ## linee (e ombre) da riallargare con lo zoom
var _shadows: Array[Line2D] = []
var _drawn := {}                  ## id delle rotte disegnate (aperte), per route_at
var _signature := ""
var _zoom := -1.0
var _zoom_show := 0.3
var _zoom_full := 0.5
var _tile: Texture2D


func _ready() -> void:
	visible = false
	var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_tile = ImageTexture.create_from_image(img)


func route_count() -> int:
	return _routes.size()


func set_shown(on: bool) -> void:
	shown = on
	_update_visibility()


## Rifa' le linee se lo stato delle rotte e' cambiato (anno, padroni, guerre, contatti).
func refresh(state: GameState) -> void:
	if state == null:
		_routes = []
		_rebuild(null)
		return
	_zoom_show = state.rules.routes.zoom_show
	_zoom_full = maxf(state.rules.routes.zoom_full, _zoom_show + 0.01)
	_routes = TradeRoutes.routes_of(state)
	var sig := PackedStringArray()
	for rt in _routes:
		sig.append("%s:%s:%s:%s" % [rt.id, TradeRoutes.is_open(state, rt), TradeRoutes.in_peak(state, rt), TradeRoutes.risky_stages(state, rt)])
	var s := ";".join(sig)
	if s == _signature:
		return
	_signature = s
	_rebuild(state)


func _rebuild(state: GameState) -> void:
	for c in get_children():
		c.queue_free()
	_lines.clear()
	_shadows.clear()
	_drawn.clear()
	if state == null:
		return
	for rt in _routes:
		if not TradeRoutes.is_open(state, rt):
			continue
		_drawn[rt.id] = true
		var risky := TradeRoutes.risky_stages(state, rt)
		var peak := TradeRoutes.in_peak(state, rt)
		var base: Color = PEAK_COLOR if peak else COLORS.get(rt.kind, COLORS["terra"])
		if rt.pilgrimage != "":
			base = PILGRIM_COLORS.get(rt.pilgrimage, base)
		for piece in rt.pieces:
			var pts: PackedVector2Array = piece["punti"]
			var st: PackedInt32Array = piece["tappe"]
			# pezzi consecutivi con lo stesso stato (sicuro o a rischio)
			var start := 0
			while start < pts.size() - 1:
				var danger := _seg_risky(risky, st, start)
				var end := start + 1
				while end < pts.size() - 1 and _seg_risky(risky, st, end) == danger:
					end += 1
				_add_line(pts.slice(start, end + 1), RISK_COLOR if danger else base, danger, peak, rt.kind == "mare")
				start = end
	_zoom = -1.0


## Rotta disegnata piu' vicina al punto `world` (coordinate della plancia) entro `tolerance`, "" se nessuna (18/12/2026:
## clic su una rotta per la sua scheda rapida). Solo con le rotte visibili.
func route_at(world: Vector2, tolerance: float) -> String:
	if not visible or modulate.a < 0.2:
		return ""
	var best := ""
	var best_d := tolerance
	for rt in _routes:
		if not _drawn.has(rt.id):
			continue
		for piece in rt.pieces:
			var pts: PackedVector2Array = piece["punti"]
			for i in range(pts.size() - 1):
				var q := Geometry2D.get_closest_point_to_segment(world, pts[i], pts[i + 1])
				var dist := q.distance_to(world)
				if dist < best_d:
					best_d = dist
					best = rt.id
	return best


func _seg_risky(risky: Array[bool], st: PackedInt32Array, i: int) -> bool:
	var a := clampi(st[i], 0, risky.size() - 1)
	var b := clampi(st[i + 1], 0, risky.size() - 1)
	return risky[a] or risky[b]


func _add_line(pts: PackedVector2Array, color: Color, danger: bool, peak: bool, sea: bool) -> void:
	if pts.size() < 2:
		return
	var shadow := Line2D.new()
	shadow.points = pts
	shadow.default_color = SHADOW_COLOR
	shadow.joint_mode = Line2D.LINE_JOINT_ROUND
	shadow.begin_cap_mode = Line2D.LINE_CAP_ROUND
	shadow.end_cap_mode = Line2D.LINE_CAP_ROUND
	shadow.antialiased = true
	add_child(shadow)
	_shadows.append(shadow)
	var line := Line2D.new()
	line.points = pts
	line.default_color = Color.WHITE
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.texture = _tile
	line.texture_mode = Line2D.LINE_TEXTURE_TILE
	line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("running", 1.0)
	mat.set_shader_parameter("speed", (0.9 if peak else 0.5) * (0.6 if sea else 1.0) * (0.5 if danger else 1.0))
	mat.set_shader_parameter("period", 15.0 if sea else 10.0)   # in larghezze di linea: trattini lunghi come prima
	mat.set_shader_parameter("duty", 0.35 if peak else 0.28)
	line.material = mat
	add_child(line)
	_lines.append(line)


func _update_visibility() -> void:
	if camera == null:
		visible = false
		return
	var z := camera.zoom.x
	var a := clampf((z - _zoom_show) / (_zoom_full - _zoom_show), 0.0, 1.0)
	visible = shown and a > 0.0 and not _lines.is_empty()
	modulate.a = a


func _process(_delta: float) -> void:
	if camera == null:
		return
	_update_visibility()
	if not visible:
		return
	var z := camera.zoom.x
	if absf(z - _zoom) > maxf(_zoom, 0.0001) * 0.03:
		_zoom = z
		var w := LINE_PX / maxf(z, 0.0001)
		for l in _lines:
			l.width = w
		for s in _shadows:
			s.width = SHADOW_PX / maxf(z, 0.0001)
