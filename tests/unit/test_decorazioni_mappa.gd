extends RefCounted
## Decorazioni tardo medievali della mappa del mondo (04/12/2026): dati generati da tools/mondo/decorazioni.py, immagini
## presenti, tutto sull'acqua con e senza Atlantide, linee dei venti sull'acqua, DecorLayer che le carica.


func _data(t: TestContext) -> Dictionary:
	if not WorldMap.available():
		t.skip("dati della mappa del mondo assenti")
		return {}
	var data := DecorLayer.read_data()
	t.assert_false(data.is_empty(), "decorazioni.json leggibile")
	return data


func test_immagini_e_cartiglio(t: TestContext) -> void:
	var data := _data(t)
	if data.is_empty():
		return
	var items: Array = data.get("decorazioni", [])
	t.assert_true(items.size() >= 2, "almeno due decorazioni")
	var roses := 0
	var title := false
	for d in items:
		var path := DecorLayer.IMAGE_DIR + str(d["immagine"]) + ".webp"
		t.assert_true(ResourceLoader.exists(path), "immagine %s" % path)
		t.assert_true(float(d["w"]) > 100.0 and float(d["h"]) > 50.0, "misura di %s" % d["id"])
		if d.has("lunghezza_rotte"):
			roses += 1
		if d.has("testo"):
			title = true
	t.assert_eq(roses, 2, "due rose dei venti (Federico: «troppe rose dei venti»)")
	t.assert_true(title, "il cartiglio ha il titolo")
	for d in items:
		t.assert_false(str(d["immagine"]) in ["sirena", "vento"], "niente sirena ne' teste di vento (Federico)")


func test_decorazioni_sull_acqua(t: TestContext) -> void:
	var data := _data(t)
	if data.is_empty():
		return
	for auror in [false, true]:
		var wm := WorldMap.load_map(auror)
		t.assert_true(wm.is_valid(), wm.error)
		for d in data["decorazioni"]:
			var c := Vector2(float(d["x"]), float(d["y"]))
			var half := Vector2(float(d["w"]), float(d["h"])) / 2.0
			for p in [c, c - half, c + half, c + Vector2(half.x, -half.y), c + Vector2(-half.x, half.y)]:
				t.assert_true(wm.index_at(int(p.x), int(p.y)) >= wm.sea_first,
					"%s sull'acqua in %s (auror %s)" % [d["id"], p, auror])


func test_linee_dei_venti_sull_acqua(t: TestContext) -> void:
	var data := _data(t)
	if data.is_empty():
		return
	for key in ["rotte", "rotte_auror"]:
		var wm := WorldMap.load_map(key == "rotte_auror")
		var segs: Array = data.get(key, [])
		t.assert_true(segs.size() > 100, "linee dei venti in %s" % key)
		var bad := 0
		for i in range(0, segs.size(), 7):
			var s: Array = segs[i]
			var mid := Vector2((float(s[0]) + float(s[2])) / 2.0, (float(s[1]) + float(s[3])) / 2.0)
			if wm.index_at(int(mid.x), int(mid.y)) < wm.sea_first:
				bad += 1
		t.assert_eq(bad, 0, "pezzi di linea sulla terra in %s" % key)


func test_decor_layer_carica(t: TestContext) -> void:
	if not WorldMap.available():
		t.skip("dati della mappa del mondo assenti")
		return
	var layer := DecorLayer.new()
	t.assert_true(layer.load_decorations(false), "decorazioni caricate")
	t.assert_eq(layer.item_count(), DecorLayer.read_data()["decorazioni"].size())
	t.assert_true(layer.line_count() > 100, "linee dei venti")
	layer.set_shown(false)
	t.assert_false(layer.visible, "nascoste dal pulsante delle opzioni")
	layer.free()


## Velo anticato (04/12/2026): shader seppia grande come la mappa, nascondibile dalle opzioni.
func test_velo_anticato(t: TestContext) -> void:
	var layer := AgedLayer.new()
	var mat := layer.material as ShaderMaterial
	t.assert_true(mat != null and mat.shader != null, "shader del velo caricato")
	t.assert_true(mat.shader.code.contains("hint_screen_texture"), "legge i colori sotto per il viraggio seppia")
	t.assert_true(mat.shader.code.contains("sepia_amount : hint_range(0.0, 1.0) = 0.32"), "seppia leggero (0.32)")
	layer.set_map_size(Vector2(12960, 5396))
	t.assert_eq(layer.map_size(), Vector2(12960, 5396))
	t.assert_eq(mat.get_shader_parameter("map_size"), Vector2(12960, 5396))
	layer.set_shown(false)
	t.assert_false(layer.visible, "tolto dal pulsante delle opzioni")
	layer.free()


## La decorazione specchiata resta nel suo rettangolo (prima finiva spostata di tutta la larghezza: cocca sull'Australia).
func test_specchiata_nel_suo_posto(t: TestContext) -> void:
	var src := FileAccess.get_file_as_string("res://src/map/decor_layer.gd")
	t.assert_false(src.contains("Vector2(-rect.size.x"), "niente larghezza negativa in draw_texture_rect")
	t.assert_true(src.contains("draw_set_transform"), "specchiatura con la trasformazione attorno al centro")
