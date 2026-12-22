class_name BorderLayer
extends Node2D
## Livello dei confini vettoriali della mappa della campagna: ogni polilinea di BorderExtractor con spessore costante in
## pixel dello schermo (lo spessore nel mondo e' px / zoom, ricalcolato quando cambia lo zoom).
##
## Sulla mappa del mondo (ADR-077) le polilinee sono circa 10.000 con quasi 600.000 punti: ridisegnarle tutte a ogni scatto
## della rotella rendeva lo zoom stentato (segnalazione di Federico del 16/11/2026). Per questo:
## - le polilinee sono spezzate in pezzi e divise in riquadri (un CanvasItem ciascuno). Dal 22/12/2026 (scatti segnalati
##   sulla issue #1 di GitHub) ogni riquadro e' una mesh sola per versione, costruita una volta nei thread di lavoro: prima
##   erano oltre 10.000 `draw_polyline` separate, ripetute a ogni fotogramma (10-20 ms di processore anche a mappa ferma) e
##   ricostruite a ogni scatto della rotella. Lo spessore lo applicano gli shader border_line e band_clip (`unit`);
## - ogni pezzo ha versioni semplificate (punti a distanza minima 2, 6, 18 pixel della mappa): con la mappa lontana si
##   disegna quella che a schermo non perde dettaglio (circa 2,5 pixel dello schermo tra un punto e l'altro);
## - la provincia scelta si evidenzia in un nodo a parte, sopra i riquadri.

const LAND_COLOR := Color(0.07, 0.04, 0.02, 0.85)      ## confine terra-terra
const COAST_COLOR := Color(0.04, 0.10, 0.20, 0.95)     ## costa (terra-mare, terra-nessuna regione)
const SEA_COLOR := Color(0.12, 0.25, 0.45, 0.28)       ## confine marino tenue
const HIGHLIGHT_COLOR := Color(1.0, 0.88, 0.25, 1.0)   ## provincia selezionata
const LAND_WIDTH := 1.5
const COAST_WIDTH := 1.8
const SEA_WIDTH := 1.0
const HIGHLIGHT_WIDTH := 3.5

const TILE := 1024.0                          ## lato di un riquadro in pixel della mappa
const PIECE_POINTS := 256                     ## punti massimi di un pezzo di polilinea
const LOD_STEPS := [0.0, 2.0, 6.0, 18.0]      ## distanza minima tra i punti di ogni versione (0 = tutti i punti)
const SCREEN_STEP := 2.5                      ## distanza a schermo sotto cui i punti in piu' non si notano
const BAND_STEP := 5.0                        ## come SCREEN_STEP per le fasce, larghe: segmenti piu' lunghi, meno pixel ridipinti
const VIEW_MARGIN := 0.15                     ## margine della vista (frazione) entro cui i riquadri si tengono aggiornati
## Fasce del colore del proprietario lungo i confini tra regni diversi (ADR-168, richiesta di Federico del 29/11/2026:
## «serve un modo piu' fluido e meno pixelato per i confini colorati degli imperi»): prima le disegnava lo shader dalla
## bitmap delle regioni, a scalini visibili da vicino; ora sono polilinee spostate di mezza fascia verso l'interno di
## ciascuna regione, levigate e con l'antialiasing, di spessore costante a schermo come i confini.
##
## 13/12/2026 (Federico: «i confini degli imperi sono tutti frammentati come fossero sbavati, serve un metodo diverso per
## tracciarli ben definiti e continui»): con i confini realistici, frastagliati, le polilinee spostate si accavallavano e i
## pezzi semitrasparenti sovrapposti facevano macchie. Ora ogni pezzo si disegna centrato sul confine, largo due fasce e
## pieno, dentro un CanvasGroup che mette la trasparenza una volta sola; lo shader band_clip tiene solo la meta' nelle
## regioni del proprietario (bitmap degli indici + `band_table`), con il bordo interpolato. Niente spostamenti, niente
## sovrapposizioni visibili: la fascia segue il confine continua.
const BAND_PX := 9.0
const BAND_ALPHA := 0.62
const BAND_SHADER := preload("res://src/map/band_clip.gdshader")
const LINE_SHADER := preload("res://src/map/border_line.gdshader")
const MITER_LIMIT := 2.0                      ## allungamento massimo della normale negli angoli
const FULL_AHEAD := 0.8                       ## zoom oltre cui si prepara la versione completa dei riquadri in vista
const MAX_TASKS := 3                          ## mesh costruite insieme nei thread di lavoro
const BAND_TABLE_SIZE := 4096

signal redrawn   ## e' cambiato qualcosa da ridisegnare senza che si muova la vista (una mesh pronta, i colori)

var borders: Array[BorderExtractor.Border] = []
var zoom := 1.0
var selected_group := -1
var _by_group := {}     ## gruppo -> PackedInt32Array con gli indici delle polilinee che lo riguardano
var _tiles := {}        ## Vector2i -> BorderTile
var _view := Rect2()    ## rettangolo della mappa in vista (vuoto = sconosciuto: si ridisegna tutto)
var _highlight: Node2D
var owner_colors := {}  ## gruppo -> colore del proprietario (fasce); vuoto = nessuna fascia
var bands_on := false
var _band_tiles := {}   ## Vector2i -> BandTile
var _band_group: CanvasGroup        ## contiene le fasce: trasparenza applicata una volta sola
var _band_material: ShaderMaterial   ## band_clip, condiviso da tutti i riquadri delle fasce
var _band_table := Image.create(BAND_TABLE_SIZE, 1, false, Image.FORMAT_RGBA8)
var _band_table_tex: ImageTexture
var _group_table := Image.create(BAND_TABLE_SIZE, 1, false, Image.FORMAT_RGBA8)   ## come _band_table, per gruppo
var _group_table_tex: ImageTexture
var _line_material: ShaderMaterial    ## border_line, condiviso da tutti i riquadri dei confini
var _tasks: Array[BuildTask] = []     ## mesh in costruzione nei thread di lavoro
var _queue: Array[BuildTask] = []     ## mesh da costruire (prima quelle in vista)


## Pezzo di polilinea con le sue versioni semplificate; per le fasce anche i due gruppi che separa.
class Piece:
	var kind := 0
	var group_a := 0
	var group_b := 0
	var lods: Array[PackedVector2Array] = []


## Costruzione di una mesh (riquadro + versione) in un thread di lavoro: `run` riempie `arrays`, il resto nel thread principale.
class BuildTask:
	var tile: MeshTile
	var lod := 0
	var id := -1
	var arrays: Array = []

	func run() -> void:
		arrays = BorderLayer.band_arrays(tile.pieces, lod) if tile.bands else BorderLayer.line_arrays(tile.pieces, lod)


## Riquadro di confini (o di fasce, `bands`): una mesh per versione, costruita la prima volta che serve. Finche' la versione
## giusta non e' pronta resta la prima semplificata.
class MeshTile extends Node2D:
	var pieces: Array[Piece] = []
	var bounds := Rect2()
	var bands := false
	var meshes := {}          ## versione -> ArrayMesh (null = niente da disegnare)
	var wanted := -1           ## versione adatta allo zoom dell'ultima volta che il riquadro era in vista
	var shown := -1

	func install(lod: int, arrays: Array) -> void:
		var mesh: ArrayMesh = null
		if not arrays.is_empty():
			mesh = ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		meshes[lod] = mesh

	func show_lod(lod: int) -> void:
		if lod != shown:
			shown = lod
			queue_redraw()

	func _draw() -> void:
		var mesh: ArrayMesh = meshes.get(shown)
		if mesh != null:
			draw_mesh(mesh, null)


## Evidenziazione della provincia scelta (polilinee intere, versione completa).
class Highlight extends Node2D:
	var layer: BorderLayer

	func _draw() -> void:
		if layer == null or layer.selected_group < 0:
			return
		var ids: PackedInt32Array = layer._by_group.get(layer.selected_group, PackedInt32Array())
		for i in ids:
			draw_polyline(layer.borders[i].points, BorderLayer.HIGHLIGHT_COLOR, BorderLayer.HIGHLIGHT_WIDTH / layer.zoom, true)


func _init() -> void:
	_band_group = CanvasGroup.new()
	_band_group.name = "Bands"
	_band_group.self_modulate = Color(1, 1, 1, BAND_ALPHA)
	add_child(_band_group)
	_band_material = ShaderMaterial.new()
	_band_material.shader = BAND_SHADER
	_band_table.fill(Color(0, 0, 0, 0))
	_band_table_tex = ImageTexture.create_from_image(_band_table)
	_band_material.set_shader_parameter("band_table", _band_table_tex)
	_group_table.fill(Color(0, 0, 0, 0))
	_group_table_tex = ImageTexture.create_from_image(_group_table)
	_band_material.set_shader_parameter("group_table", _group_table_tex)
	_band_material.set_shader_parameter("half_px", BAND_PX)
	_line_material = ShaderMaterial.new()
	_line_material.shader = LINE_SHADER
	_line_material.set_shader_parameter("land_color", LAND_COLOR)
	_line_material.set_shader_parameter("coast_color", COAST_COLOR)
	_line_material.set_shader_parameter("sea_color", SEA_COLOR)
	_line_material.set_shader_parameter("widths", Vector3(LAND_WIDTH, COAST_WIDTH, SEA_WIDTH))
	_highlight = Highlight.new()
	_highlight.name = "Highlight"
	(_highlight as Highlight).layer = self
	_highlight.z_index = 1
	add_child(_highlight)


## Colore pieno di una fascia, ridotto a 8 bit per canale come in `band_table` (lo shader confronta i due colori).
static func band_color(c: Color) -> Color:
	if c.a <= 0.0:
		return Color(0, 0, 0, 0)
	return Color8(c.r8, c.g8, c.b8, 255)


## Bitmap degli indici delle regioni (la stessa dello shader della mappa): serve a band_clip per tagliare le fasce.
func set_index_texture(tex: Texture2D) -> void:
	_band_material.set_shader_parameter("index_tex", tex)


## Tipo di linea di un confine (riga di border_line.gdshader): 0 terra, 1 costa, 2 mare.
static func style_of(kind: int) -> int:
	match kind:
		BorderExtractor.KIND_COAST, BorderExtractor.KIND_LAND_NONE:
			return 1
		BorderExtractor.KIND_SEA_SEA, BorderExtractor.KIND_SEA_NONE:
			return 2
	return 0


## Mesh dei confini di un riquadro: due vertici per punto, con la normale in UV e tipo e lato nel colore. [] se vuota.
static func line_arrays(pieces: Array[Piece], lod: int) -> Array:
	var points := 0
	var segments := 0
	for p in pieces:
		var n := p.lods[mini(lod, p.lods.size() - 1)].size()
		if n >= 2:
			points += n
			segments += n - 1
	if segments == 0:
		return []
	var verts := PackedVector2Array()
	var normals := PackedVector2Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	verts.resize(points * 2)
	normals.resize(points * 2)
	colors.resize(points * 2)
	index.resize(segments * 6)
	var v := 0
	var k := 0
	for p in pieces:
		var pts := p.lods[mini(lod, p.lods.size() - 1)]
		var n := pts.size()
		if n < 2:
			continue
		var style := float(style_of(p.kind)) / 255.0
		var left := Color(style, 0.0, 0.0, 1.0)
		var right := Color(style, 1.0, 0.0, 1.0)
		var before := (pts[1] - pts[0]).normalized()
		for i in n:
			var at := pts[i]
			var after := (pts[i + 1] - at).normalized() if i < n - 1 else before
			var mid := (before + after).normalized()
			if mid == Vector2.ZERO:
				mid = after
			var normal := Vector2(-mid.y, mid.x) * minf(1.0 / maxf(mid.dot(after), 0.01), MITER_LIMIT)
			before = after
			verts[v] = at
			verts[v + 1] = at
			normals[v] = normal
			normals[v + 1] = normal
			colors[v] = left
			colors[v + 1] = right
			if i < n - 1:
				index[k] = v
				index[k + 1] = v + 1
				index[k + 2] = v + 2
				index[k + 3] = v + 1
				index[k + 4] = v + 3
				index[k + 5] = v + 2
				k += 6
			v += 2
	return _mesh_arrays(verts, normals, colors, index)


## Mesh delle fasce di un riquadro: un rettangolo per segmento (band_clip lo allarga e ne arrotonda le estremita'), UV = il
## segmento, colore = i due gruppi e l'angolo del rettangolo. [] se vuota.
static func band_arrays(pieces: Array[Piece], lod: int) -> Array:
	var segments := 0
	for p in pieces:
		segments += maxi(0, p.lods[mini(lod, p.lods.size() - 1)].size() - 1)
	if segments == 0:
		return []
	var verts := PackedVector2Array()
	var dirs := PackedVector2Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	verts.resize(segments * 4)
	dirs.resize(segments * 4)
	colors.resize(segments * 4)
	index.resize(segments * 6)
	var v := 0
	var k := 0
	for p in pieces:
		var pts := p.lods[mini(lod, p.lods.size() - 1)]
		var corners: Array[Color] = []
		for c in 4:
			corners.append(Color8(p.group_a & 255, ((p.group_a >> 8) & 15) | (((p.group_b >> 8) & 15) << 4), p.group_b & 255, c))
		for i in range(pts.size() - 1):
			var seg := pts[i + 1] - pts[i]
			for c in 4:   # bit 0 = estremo finale, bit 1 = lato
				verts[v + c] = pts[i + (c & 1)]
				dirs[v + c] = seg
				colors[v + c] = corners[c]
			index[k] = v
			index[k + 1] = v + 1
			index[k + 2] = v + 2
			index[k + 3] = v + 1
			index[k + 4] = v + 3
			index[k + 5] = v + 2
			k += 6
			v += 4
	return _mesh_arrays(verts, dirs, colors, index)


static func _mesh_arrays(verts: PackedVector2Array, uvs: PackedVector2Array, colors: PackedColorArray, index: PackedInt32Array) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = index
	return arrays


## Versione da disegnare allo zoom `z`: la piu' semplificata i cui punti distano a schermo meno di SCREEN_STEP.
static func lod_for(z: float, step: float = SCREEN_STEP) -> int:
	var best := 0
	for i in range(1, LOD_STEPS.size()):
		if float(LOD_STEPS[i]) * z <= step:
			best = i
	return best


## Punti a distanza minima `step` (il primo e l'ultimo restano sempre).
static func decimate(points: PackedVector2Array, step: float) -> PackedVector2Array:
	if step <= 0.0 or points.size() <= 2:
		return points
	var out := PackedVector2Array([points[0]])
	var last := points[0]
	var step2 := step * step
	for i in range(1, points.size() - 1):
		if points[i].distance_squared_to(last) >= step2:
			out.append(points[i])
			last = points[i]
	out.append(points[points.size() - 1])
	return out


func set_borders(list: Array[BorderExtractor.Border]) -> void:
	_finish_tasks()
	borders = list
	_by_group.clear()
	for t in _tiles.values():
		(t as Node).queue_free()
	_tiles.clear()
	for i in range(borders.size()):
		var b := borders[i]
		for g in [b.group_a, b.group_b]:
			var ids: PackedInt32Array = _by_group.get(g, PackedInt32Array())
			ids.append(i)
			_by_group[g] = ids
		_add_pieces(b, _tiles, false)
	_first_meshes(_tiles)
	_refresh_tiles()
	_highlight.queue_redraw()


## Spezza un confine in pezzi e li mette nei riquadri di `tiles` (creati quando servono).
func _add_pieces(b: BorderExtractor.Border, tiles: Dictionary, bands: bool) -> void:
	var n := b.points.size()
	var start := 0
	while start < n - 1:
		var end := mini(start + PIECE_POINTS, n - 1)
		var pts := b.points.slice(start, end + 1)
		var p := Piece.new()
		p.kind = b.kind
		p.group_a = b.group_a
		p.group_b = b.group_b
		for step in LOD_STEPS:
			p.lods.append(decimate(pts, float(step)))
		var key := Vector2i(floori(pts[0].x / TILE), floori(pts[0].y / TILE))
		var tile: MeshTile = tiles.get(key)
		if tile == null:
			tile = MeshTile.new()
			tile.bands = bands
			tile.name = "%s_%d_%d" % ["Band" if bands else "Tile", key.x, key.y]
			tile.material = _band_material if bands else _line_material
			tile.bounds = Rect2(pts[0], Vector2.ZERO)
			tiles[key] = tile
			if bands:
				_band_group.add_child(tile)
			else:
				add_child(tile)
				move_child(tile, _band_group.get_index() + 1)   # sopra le fasce, sotto l'evidenziazione
		tile.pieces.append(p)
		for q in pts:
			tile.bounds = tile.bounds.expand(q)
		start = end


## Tutte le versioni semplificate di ogni riquadro, costruite insieme nei thread di lavoro (al caricamento della mappa, sotto
## la schermata d'attesa): spostando la vista i confini ci sono sempre. La versione completa, cinque volte piu' pesante, si
## costruisce solo dove ci si avvicina, e intanto resta la prima semplificata, che si distingue appena.
func _first_meshes(tiles: Dictionary) -> void:
	var jobs: Array[BuildTask] = []
	for t in tiles.values():
		var tile := t as MeshTile
		# lo shader allarga la mesh oltre i suoi vertici: il rettangolo di ritaglio va dichiarato piu' grande
		RenderingServer.canvas_item_set_custom_rect(tile.get_canvas_item(), true, tile.bounds.grow(256.0))
		for lod in range(1, LOD_STEPS.size()):
			var task := BuildTask.new()
			task.tile = tile
			task.lod = lod
			jobs.append(task)
	if jobs.is_empty():
		return
	var group := WorkerThreadPool.add_group_task(func(k: int) -> void: jobs[k].run(), jobs.size(), -1, true)
	WorkerThreadPool.wait_for_group_task_completion(group)
	for task in jobs:
		task.tile.install(task.lod, task.arrays)
		task.tile.show_lod(task.lod)


func _request(tile: MeshTile, lod: int, urgent: bool) -> void:
	if tile.meshes.has(lod):
		return
	for task in _tasks:
		if task.tile == tile and task.lod == lod:
			return
	for i in _queue.size():
		if _queue[i].tile == tile and _queue[i].lod == lod:
			if urgent and i > 0:
				_queue.push_front(_queue.pop_at(i))
			return
	var wanted := BuildTask.new()
	wanted.tile = tile
	wanted.lod = lod
	if urgent:
		_queue.push_front(wanted)
	else:
		_queue.append(wanted)


func _process(_delta: float) -> void:
	for i in _tasks.size():
		var task := _tasks[i]
		if not WorkerThreadPool.is_task_completed(task.id):
			continue
		WorkerThreadPool.wait_for_task_completion(task.id)
		_tasks.remove_at(i)
		task.tile.install(task.lod, task.arrays)
		if task.tile.wanted == task.lod:
			task.tile.show_lod(task.lod)
			redrawn.emit()
		break   # una mesh al fotogramma: caricarne molte insieme sarebbe uno scatto
	while _tasks.size() < MAX_TASKS and not _queue.is_empty():
		var next: BuildTask = _queue.pop_front()
		next.id = WorkerThreadPool.add_task(next.run)
		_tasks.append(next)


## Aspetta le mesh in costruzione e svuota la coda (prima di buttare i riquadri).
func _finish_tasks() -> void:
	for task in _tasks:
		WorkerThreadPool.wait_for_task_completion(task.id)
	_tasks.clear()
	_queue.clear()


func _exit_tree() -> void:
	_finish_tasks()


## Prepara i pezzi delle fasce dai confini terra-terra.
func build_bands(region_map: RegionMap) -> void:
	_finish_tasks()
	for t in _band_tiles.values():
		(t as Node).queue_free()
	_band_tiles.clear()
	if region_map == null:
		return
	for b in borders:
		if b.kind == BorderExtractor.KIND_LAND_LAND and b.points.size() >= 2:
			_add_pieces(b, _band_tiles, true)
	_first_meshes(_band_tiles)
	_refresh_tiles()


## Colori dei proprietari per gruppo (fasce); `on` = le fasce si vedono (tinta dei proprietari, confini vettoriali).
func set_owner_colors(colors: Dictionary, on: bool) -> void:
	if on == bands_on and colors.hash() == owner_colors.hash():
		return   # stessa tinta (ad esempio scegliendo una provincia): niente da ridisegnare
	owner_colors = colors
	bands_on = on
	_band_group.visible = on
	_band_table.fill(Color(0, 0, 0, 0))
	for idx in BAND_TABLE_SIZE:
		var c: Color = colors.get(RegionMap.group_for_index(idx), Color(0, 0, 0, 0))
		if c.a > 0.0:
			_band_table.set_pixel(idx, 0, band_color(c))
	_band_table_tex.update(_band_table)
	_group_table.fill(Color(0, 0, 0, 0))
	for g in colors:
		if int(g) >= 0 and int(g) < BAND_TABLE_SIZE and (colors[g] as Color).a > 0.0:
			_group_table.set_pixel(int(g), 0, band_color(colors[g]))
	_group_table_tex.update(_group_table)
	redrawn.emit()


func set_zoom(new_zoom: float) -> void:
	# Evita di ricostruire la geometria per variazioni impercettibili.
	if absf(new_zoom - zoom) > zoom * 0.002:
		zoom = new_zoom
		_refresh_tiles()
		_highlight.queue_redraw()


## Rettangolo della mappa in vista (coordinate della mappa): i riquadri che vi entrano si aggiornano allo zoom attuale.
func set_view(rect: Rect2) -> void:
	if rect.is_equal_approx(_view):
		return
	_view = rect
	_refresh_tiles()


func set_selected_group(group: int) -> void:
	if group != selected_group:
		selected_group = group
		_highlight.queue_redraw()


## Spessore allo zoom attuale (un parametro degli shader) e versione giusta per i riquadri in vista.
func _refresh_tiles() -> void:
	var unit := 1.0 / maxf(zoom, 0.0001)
	_line_material.set_shader_parameter("unit", unit)
	_band_material.set_shader_parameter("unit", unit)
	var view := _view.grow_individual(_view.size.x * VIEW_MARGIN, _view.size.y * VIEW_MARGIN,
		_view.size.x * VIEW_MARGIN, _view.size.y * VIEW_MARGIN)
	for tiles in [_tiles, _band_tiles]:
		for t in tiles.values():
			var tile := t as MeshTile
			if _view.has_area() and not view.intersects(tile.bounds.grow(16.0)):
				continue
			var lod := lod_for(zoom, BAND_STEP if tile.bands else SCREEN_STEP)
			tile.wanted = lod
			if tile.meshes.has(lod):
				tile.show_lod(lod)
			else:
				tile.show_lod(1)
				_request(tile, lod, true)
			if zoom > FULL_AHEAD:
				_request(tile, 0, false)   # ci si sta avvicinando: la versione completa si prepara prima che serva


## Riquadri dei confini (per i test): numero totale e quanti sono in vista, cioe' tenuti alla versione dello zoom attuale.
func tile_counts() -> Vector2i:
	var fresh := 0
	for t in _tiles.values():
		if (t as MeshTile).wanted == lod_for(zoom):
			fresh += 1
	return Vector2i(_tiles.size(), fresh)
