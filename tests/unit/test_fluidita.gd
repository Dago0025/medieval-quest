extends RefCounted
## Fluidita' della mappa (22/12/2026, «Gioco va a scatti», issue #1 su GitHub): la vista si ridisegna solo quando cambia, i
## confini sono mesh costruite una volta, il tetto dei fotogrammi segue la frequenza dello schermo.

const MapScript := preload("res://scenes/campaign_map.gd")


func _piece(points: PackedVector2Array, kind: int = BorderExtractor.KIND_LAND_LAND) -> BorderLayer.Piece:
	var p := BorderLayer.Piece.new()
	p.kind = kind
	p.group_a = 300
	p.group_b = 5
	p.lods.append(points)
	return p


func test_mappa_ferma_non_si_ridisegna(t: TestContext) -> void:
	t.assert_true(not MapScript.world_needs_drawing(false, 0, false, 1, 0.016), "ferma: niente da ridisegnare")
	t.assert_true(MapScript.world_needs_drawing(true, 0, false, 1, 0.016), "vista spostata")
	t.assert_true(MapScript.world_needs_drawing(false, 1, false, 1, 0.016), "tinta o selezione cambiata")
	t.assert_true(MapScript.world_needs_drawing(false, 0, false, 9, MapScript.WORLD_HEARTBEAT), "ridisegno di sicurezza")
	t.assert_true(not MapScript.world_needs_drawing(false, 0, true, 1, 0.016), "rotte: non a ogni fotogramma")
	t.assert_true(MapScript.world_needs_drawing(false, 0, true, MapScript.WORLD_ROUTES_EVERY, 0.032), "rotte: il flusso scorre")


func test_mesh_dei_confini(t: TestContext) -> void:
	var pieces: Array[BorderLayer.Piece] = [_piece(PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)])),
		_piece(PackedVector2Array([Vector2(50, 0), Vector2(60, 0)]), BorderExtractor.KIND_COAST)]
	var a := BorderLayer.line_arrays(pieces, 0)
	var normals: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	t.assert_eq((a[Mesh.ARRAY_VERTEX] as PackedVector2Array).size(), 10, "due vertici per punto")
	t.assert_eq((a[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), 18, "due triangoli per segmento, nessuno tra pezzi diversi")
	t.assert_true(normals[0].is_equal_approx(Vector2(0, 1)), "normale del primo punto")
	t.assert_true(normals[2].is_equal_approx(Vector2(-1, 1)), "angolo retto: normale allungata, spessore costante: %s" % normals[2])
	t.assert_eq((a[Mesh.ARRAY_COLOR] as PackedColorArray)[6].r8, 1, "tipo: costa")
	t.assert_eq(BorderLayer.line_arrays([] as Array[BorderLayer.Piece], 0).size(), 0)


func test_mesh_delle_fasce(t: TestContext) -> void:
	var pieces: Array[BorderLayer.Piece] = [_piece(PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)]))]
	var a := BorderLayer.band_arrays(pieces, 0)
	t.assert_eq((a[Mesh.ARRAY_VERTEX] as PackedVector2Array).size(), 8, "un rettangolo per segmento")
	var c: Color = (a[Mesh.ARRAY_COLOR] as PackedColorArray)[3]
	t.assert_eq(c.r8 + (c.g8 & 15) * 256, 300, "primo gruppo")
	t.assert_eq(c.b8 + ((c.g8 >> 4) & 15) * 256, 5, "secondo gruppo")
	t.assert_eq(c.a8, 3, "angolo: estremo finale, secondo lato")


func test_lo_zoom_non_ricostruisce_le_mesh(t: TestContext) -> void:
	var b := BorderExtractor.Border.new()
	for i in 200:
		b.points.append(Vector2(i * 3, sin(i) * 5.0))
	b.kind = BorderExtractor.KIND_LAND_LAND
	b.group_a = 1
	b.group_b = 2
	var layer := BorderLayer.new()
	layer.set_borders([b] as Array[BorderExtractor.Border])
	var tile: BorderLayer.MeshTile = layer._tiles.values()[0]
	var before: Variant = tile.meshes[1]
	for z in [0.2, 0.5, 0.3, 0.9, 1.1]:
		layer.set_zoom(z)
	t.assert_true(tile.meshes[1] == before, "stessa mesh dopo cinque zoom")
	t.assert_eq(tile.shown, 1)
	layer.set_zoom(4.0)
	t.assert_true(tile.shown == 1, "da vicino, finche' la versione completa non e' pronta, resta la semplificata")
	layer._process(0.0)
	layer._finish_tasks()
	layer.free()


func test_tetto_dei_fotogrammi(t: TestContext) -> void:
	for pair in [[60.0, 60], [59.94, 60], [75.0, 75], [120.0, 60], [144.0, 72], [165.0, 83], [240.0, 60], [-1.0, 60], [0.0, 60]]:
		t.assert_eq(UserSettings.frame_cap(pair[0]), pair[1], "schermo a %s Hz" % pair[0])
