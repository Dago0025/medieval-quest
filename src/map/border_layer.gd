class_name BorderLayer
extends Node2D
## Livello dei confini vettoriali della mappa della campagna: ogni polilinea di BorderExtractor con spessore costante in
## pixel dello schermo (lo spessore nel mondo e' px / zoom, ricalcolato quando cambia lo zoom).
##
## Sulla mappa del mondo (ADR-077) le polilinee sono circa 10.000 con quasi 600.000 punti: ridisegnarle tutte a ogni scatto
## della rotella rendeva lo zoom stentato (segnalazione di Federico del 16/11/2026). Per questo:
## - le polilinee sono spezzate in pezzi e divise in riquadri (BorderTile, un CanvasItem ciascuno); quando cambia lo zoom
##   si ridisegnano subito solo i riquadri nella vista, gli altri quando entrano nella vista (`set_view`);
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
const BAND_TABLE_SIZE := 4096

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


## Pezzo di confine terra-terra per le fasce: i due gruppi e da che lato (sinistro rispetto al verso) sta group_a.
class BandPiece:
	var group_a := 0
	var group_b := 0
	var a_left := true
	var lods: Array[PackedVector2Array] = []


## Riquadro delle fasce: per ogni pezzo tra proprietari diversi, una striscia del colore di ciascuno dal suo lato.
class BandTile extends Node2D:
	var layer: BorderLayer
	var pieces: Array = []
	var bounds := Rect2()
	var drawn_zoom := -1.0
	var draw_zoom := 1.0

	func refresh(z: float) -> void:
		if z != drawn_zoom:
			draw_zoom = z
			drawn_zoom = z
			queue_redraw()

	func _draw() -> void:
		if layer == null or not layer.bands_on:
			return
		var band := BorderLayer.BAND_PX / draw_zoom
		var lod := BorderLayer.lod_for(draw_zoom)
		for p: BorderLayer.BandPiece in pieces:
			var ca := BorderLayer.band_color(layer.owner_colors.get(p.group_a, Color(0, 0, 0, 0)))
			var cb := BorderLayer.band_color(layer.owner_colors.get(p.group_b, Color(0, 0, 0, 0)))
			if ca.a <= 0.0 and cb.a <= 0.0 or ca.is_equal_approx(cb):
				continue
			var pts: PackedVector2Array = p.lods[mini(lod, p.lods.size() - 1)]
			if pts.size() < 2:
				continue
			# centrata sul confine e larga due fasce: band_clip tiene la meta' dalla parte del proprietario
			if ca.a > 0.0:
				draw_polyline(pts, ca, band * 2.0, true)
			if cb.a > 0.0:
				draw_polyline(pts, cb, band * 2.0, true)


## Pezzo di polilinea con le sue versioni semplificate.
class Piece:
	var kind := 0
	var lods: Array[PackedVector2Array] = []


## Riquadro: disegna i suoi pezzi con lo spessore e la versione adatti allo zoom ricevuto.
class BorderTile extends Node2D:
	var pieces: Array = []
	var bounds := Rect2()
	var drawn_zoom := -1.0
	var draw_zoom := 1.0

	func refresh(z: float) -> void:
		if z != drawn_zoom:
			draw_zoom = z
			drawn_zoom = z
			queue_redraw()

	func _draw() -> void:
		var unit := 1.0 / draw_zoom
		var lod := BorderLayer.lod_for(draw_zoom)
		for p: BorderLayer.Piece in pieces:
			var pts: PackedVector2Array = p.lods[mini(lod, p.lods.size() - 1)]
			if pts.size() < 2:
				continue
			draw_polyline(pts, BorderLayer.color_for(p.kind), BorderLayer.width_for(p.kind) * unit, true)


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
	_highlight = Highlight.new()
	_highlight.name = "Highlight"
	(_highlight as Highlight).layer = self
	_highlight.z_index = 1
	add_child(_highlight)


static func color_for(kind: int) -> Color:
	match kind:
		BorderExtractor.KIND_COAST, BorderExtractor.KIND_LAND_NONE:
			return COAST_COLOR
		BorderExtractor.KIND_SEA_SEA, BorderExtractor.KIND_SEA_NONE:
			return SEA_COLOR
	return LAND_COLOR


static func width_for(kind: int) -> float:
	match kind:
		BorderExtractor.KIND_COAST, BorderExtractor.KIND_LAND_NONE:
			return COAST_WIDTH
		BorderExtractor.KIND_SEA_SEA, BorderExtractor.KIND_SEA_NONE:
			return SEA_WIDTH
	return LAND_WIDTH


## Colore pieno di una fascia, ridotto a 8 bit per canale come in `band_table` (lo shader confronta i due colori).
static func band_color(c: Color) -> Color:
	if c.a <= 0.0:
		return Color(0, 0, 0, 0)
	return Color8(c.r8, c.g8, c.b8, 255)


## Bitmap degli indici delle regioni (la stessa dello shader della mappa): serve a band_clip per tagliare le fasce.
func set_index_texture(tex: Texture2D) -> void:
	_band_material.set_shader_parameter("index_tex", tex)


## Polilinea spostata di `d` lungo la normale sinistra (-dy, dx) di ogni vertice (media dei due segmenti vicini).
static func offset_line(points: PackedVector2Array, d: float) -> PackedVector2Array:
	var n := points.size()
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var prev := points[maxi(i - 1, 0)]
		var next := points[mini(i + 1, n - 1)]
		var dir := (next - prev)
		if dir.length_squared() < 1e-8:
			out[i] = points[i]
			continue
		dir = dir.normalized()
		out[i] = points[i] + Vector2(-dir.y, dir.x) * d
	return out


## Versione da disegnare allo zoom `z`: la piu' semplificata i cui punti distano a schermo meno di SCREEN_STEP.
static func lod_for(z: float) -> int:
	var best := 0
	for i in range(1, LOD_STEPS.size()):
		if float(LOD_STEPS[i]) * z <= SCREEN_STEP:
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
		_add_pieces(b)
	for t in _tiles.values():
		(t as BorderTile).drawn_zoom = -1.0
	_refresh_tiles()
	_highlight.queue_redraw()


func _add_pieces(b: BorderExtractor.Border) -> void:
	var n := b.points.size()
	if n < 2:
		return
	var start := 0
	while start < n - 1:
		var end := mini(start + PIECE_POINTS, n - 1)
		var pts := b.points.slice(start, end + 1)
		var p := Piece.new()
		p.kind = b.kind
		for step in LOD_STEPS:
			p.lods.append(decimate(pts, float(step)))
		var key := Vector2i(floori(pts[0].x / TILE), floori(pts[0].y / TILE))
		var tile: BorderTile = _tiles.get(key)
		if tile == null:
			tile = BorderTile.new()
			tile.name = "Tile_%d_%d" % [key.x, key.y]
			tile.bounds = Rect2(pts[0], Vector2.ZERO)
			_tiles[key] = tile
			add_child(tile)
			move_child(tile, _band_group.get_index() + 1)   # sopra le fasce, sotto l'evidenziazione
		tile.pieces.append(p)
		for q in pts:
			tile.bounds = tile.bounds.expand(q)
		start = end


## Prepara i pezzi delle fasce dai confini terra-terra; `region_map` serve a capire da che lato sta ciascun gruppo.
func build_bands(region_map: RegionMap) -> void:
	for t in _band_tiles.values():
		(t as Node).queue_free()
	_band_tiles.clear()
	if region_map == null:
		return
	for b in borders:
		if b.kind != BorderExtractor.KIND_LAND_LAND or b.points.size() < 2:
			continue
		var a_left := _a_on_left(b, region_map)
		var n := b.points.size()
		var start := 0
		while start < n - 1:
			var end := mini(start + PIECE_POINTS, n - 1)
			var pts := b.points.slice(start, end + 1)
			var p := BandPiece.new()
			p.group_a = b.group_a
			p.group_b = b.group_b
			p.a_left = a_left
			for step in LOD_STEPS:
				p.lods.append(decimate(pts, float(step)))
			var key := Vector2i(floori(pts[0].x / TILE), floori(pts[0].y / TILE))
			var tile: BandTile = _band_tiles.get(key)
			if tile == null:
				tile = BandTile.new()
				tile.name = "Band_%d_%d" % [key.x, key.y]
				tile.layer = self
				tile.material = _band_material
				tile.bounds = Rect2(pts[0], Vector2.ZERO)
				_band_tiles[key] = tile
				_band_group.add_child(tile)
			tile.pieces.append(p)
			for q in pts:
				tile.bounds = tile.bounds.expand(q)
			start = end
	_refresh_tiles()


## Vero se, percorrendo il confine, group_a sta a sinistra: si guarda la bitmap un pixel e mezzo a lato del segmento piu'
## lungo (sui confini molto corti si prova anche l'altro lato).
func _a_on_left(b: BorderExtractor.Border, region_map: RegionMap) -> bool:
	var best := 0
	var best_len := -1.0
	for i in range(b.points.size() - 1):
		var l := b.points[i].distance_squared_to(b.points[i + 1])
		if l > best_len:
			best_len = l
			best = i
	var a := b.points[best]
	var c := b.points[best + 1]
	var mid := (a + c) * 0.5
	var dir := (c - a).normalized()
	var left := Vector2(-dir.y, dir.x)
	for k in [1.5, 2.5, 4.0]:
		var gl := RegionMap.group_for_index(region_map.lbm.index_at(floori(mid.x + left.x * k), floori(mid.y + left.y * k)))
		if gl == b.group_a:
			return true
		if gl == b.group_b:
			return false
		var gr := RegionMap.group_for_index(region_map.lbm.index_at(floori(mid.x - left.x * k), floori(mid.y - left.y * k)))
		if gr == b.group_a:
			return false
		if gr == b.group_b:
			return true
	return true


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
	for t in _band_tiles.values():
		(t as BandTile).drawn_zoom = -1.0
	_refresh_tiles()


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


func _refresh_tiles() -> void:
	var view := _view.grow_individual(_view.size.x * VIEW_MARGIN, _view.size.y * VIEW_MARGIN,
		_view.size.x * VIEW_MARGIN, _view.size.y * VIEW_MARGIN)
	for t in _tiles.values():
		var tile := t as BorderTile
		if _view.has_area() and not view.intersects(tile.bounds.grow(4.0)):
			continue
		tile.refresh(zoom)
	for t in _band_tiles.values():
		var band := t as BandTile
		if _view.has_area() and not view.intersects(band.bounds.grow(16.0)):
			continue
		band.refresh(zoom)


## Riquadri (per i test): numero totale e quanti sono aggiornati allo zoom attuale.
func tile_counts() -> Vector2i:
	var fresh := 0
	for t in _tiles.values():
		if is_equal_approx((t as BorderTile).drawn_zoom, zoom):
			fresh += 1
	return Vector2i(_tiles.size(), fresh)
