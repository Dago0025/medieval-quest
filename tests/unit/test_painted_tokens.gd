extends RefCounted
## Test dei segnalini dipinti (ADR-203): immagini di data/segnalini, riempimento dello stendardo e della fiamma, ritagli
## con il bordo sfumato, formato dei numeri, geometria per il clic.


func _ready_or_skip(t: TestContext) -> bool:
	PaintedTokens.reset()
	if not PaintedTokens.available():
		t.skip("mancano le immagini di data/segnalini")
		return false
	return true


func _paint(size: int, color: Color) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)


func test_immagini_e_misure(t: TestContext) -> void:
	if not _ready_or_skip(t):
		return
	for name in ["stendardo", "stendardo_tinta", "fiamma", "fiamma_tinta", "cornice_castello", "cornice_agente", "cornice_ritratto",
			"cima", "ancora", "perla", "porto", "ombra", "oggetto_emissario", "oggetto_spia", "oggetto_assassino",
			"oggetto_vescovo", "oggetto_principessa", "oggetto_inquisitore"]:
		t.assert_true(PaintedTokens.image(name) != null, "manca %s" % name)
	t.assert_true(float(PaintedTokens._conf("cornice_castello", "raggio", 0.0)) > 10.0, "raggio della cornice del castello")
	var r: Rect2 = PaintedTokens._conf("cornice_ritratto", "apertura", Rect2())
	t.assert_true(r.size.x > 10.0 and r.size.y > r.size.x, "apertura ad arco piu' alta che larga")


func test_gradini_del_riempimento(t: TestContext) -> void:
	t.assert_eq(PaintedTokens.fill_step(0.0), 0)
	t.assert_eq(PaintedTokens.fill_step(0.5), 10)
	t.assert_eq(PaintedTokens.fill_step(1.7), PaintedTokens.FILL_STEPS)
	t.assert_eq(PaintedTokens.fill_step(-1.0), 0)


func test_stendardo_tinto_dal_basso(t: TestContext) -> void:
	if not _ready_or_skip(t):
		return
	var red := Color(0.8, 0.1, 0.1)
	var tex := PaintedTokens.banner(red, 0.5)
	t.assert_true(tex != null, "stendardo")
	var img := tex.get_image()
	img.clear_mipmaps()
	var w := img.get_width()
	var h := img.get_height()
	var low := img.get_pixel(int(w * 0.32), int(h * 0.70))
	var high := img.get_pixel(int(w * 0.32), int(h * 0.25))
	t.assert_true(low.r > low.b + 0.2, "in basso la stoffa e' del colore della fazione")
	t.assert_true(absf(high.r - high.b) < 0.15, "in alto la stoffa resta pallida")
	t.assert_true(PaintedTokens.banner(red, 0.5) == tex, "stessa texture dalla memoria")
	var empty := PaintedTokens.banner(red, 0.0).get_image()
	empty.clear_mipmaps()
	var e := empty.get_pixel(int(w * 0.32), int(h * 0.70))
	t.assert_true(absf(e.r - e.b) < 0.15, "stendardo vuoto tutto pallido %s" % e)


func test_fiamma_tinta_da_sinistra(t: TestContext) -> void:
	if not _ready_or_skip(t):
		return
	var blue := Color(0.1, 0.2, 0.8)
	var img := PaintedTokens.pennant(blue, 0.3).get_image()
	img.clear_mipmaps()
	var x0 := float(PaintedTokens._conf("fiamma", "stoffa_da", 0))
	var x1 := float(PaintedTokens._conf("fiamma", "stoffa_a", img.get_width()))
	var left := Color.TRANSPARENT
	var right := Color.TRANSPARENT
	var cloth := PaintedTokens.image("fiamma_tinta")
	var xa := int(x0 + (x1 - x0) * 0.12)
	var xb := int(x0 + (x1 - x0) * 0.6)
	for yy in img.get_height():
		if cloth.get_pixel(xa, yy).a > 0.97 and left.a == 0.0:
			left = img.get_pixel(xa, yy)
		if cloth.get_pixel(xb, yy).a > 0.97 and right.a == 0.0:
			right = img.get_pixel(xb, yy)
	t.assert_true(left.b > left.r + 0.2, "a sinistra del livello la fiamma e' tinta %s" % left)
	t.assert_true(right.a > 0.0 and absf(right.r - right.b) < 0.15, "a destra resta pallida %s" % right)


func test_ritagli_con_bordo_sfumato(t: TestContext) -> void:
	var img := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 0, 1))
	PaintedTokens._shape(img, "disco")
	t.assert_eq(img.get_pixel(20, 20).a, 1.0, "centro pieno")
	t.assert_eq(img.get_pixel(0, 0).a, 0.0, "angolo fuori dal cerchio")
	var soft := 0
	for y in 40:
		for x in 40:
			var a := img.get_pixel(x, y).a
			if a > 0.02 and a < 0.98:
				soft += 1
	t.assert_true(soft >= 40, "bordo sfumato e non a scalini (%d pixel parziali)" % soft)
	var arch := Image.create(20, 40, false, Image.FORMAT_RGBA8)
	arch.fill(Color(1, 1, 1, 1))
	PaintedTokens._shape(arch, "arco")
	t.assert_eq(arch.get_pixel(0, 39).a, 1.0, "sotto l'arco il ritaglio e' pieno fino agli angoli")
	t.assert_eq(arch.get_pixel(0, 0).a, 0.0, "in cima gli angoli sono tagliati")


func test_dipinti_nelle_cornici(t: TestContext) -> void:
	if not _ready_or_skip(t):
		return
	var art := _paint(200, Color(0.2, 0.6, 0.3))
	var disc := PaintedTokens.castle_disc(art)
	t.assert_true(disc != null, "sigillo")
	var img := disc.get_image()
	img.clear_mipmaps()
	var c := Vector2i(int(PaintedTokens._conf("cornice_castello", "cx", 0.0)), int(PaintedTokens._conf("cornice_castello", "cy", 0.0)))
	var p := img.get_pixelv(c)
	t.assert_true(p.g > 0.5 and p.a > 0.95, "il dipinto sta nel foro della cornice")
	t.assert_true(img.get_pixel(1, 1).a < 0.05, "fuori dalla cornice e' trasparente")
	t.assert_true(PaintedTokens.agent_oval(art) != null, "ovale dell'agente")
	t.assert_true(PaintedTokens.ship_disc(art) != null, "nave nella cima")
	t.assert_true(PaintedTokens.framed_portrait(art) != null, "ritratto ad arco")
	t.assert_true(PaintedTokens.castle_disc(null) == null, "senza dipinto niente sigillo")


func test_numeri_con_il_punto_delle_migliaia(t: TestContext) -> void:
	t.assert_eq(PaintedTokens.format_count(0), "0")
	t.assert_eq(PaintedTokens.format_count(820), "820")
	t.assert_eq(PaintedTokens.format_count(1061), "1.061")
	t.assert_eq(PaintedTokens.format_count(1234567), "1.234.567")


func test_segnalini_e_area_del_clic(t: TestContext) -> void:
	if not _ready_or_skip(t):
		return
	var art := _paint(64, Color(0.5, 0.5, 0.5))
	var army := PaintedTokens.army_token(Color(0.2, 0.3, 0.8), 0.6, art, art, 1061, 5, false)
	t.assert_eq(army.label, "1.061")
	t.assert_eq(army.stars, 5)
	var foot := Vector2(400, 300)
	var size := PaintedTokens.size_of(army, 4.0)
	t.assert_eq(size, PaintedTokens.BANNER_SIZE * 4.0)
	var box := PaintedTokens.bounds(army, foot, size)
	t.assert_true(box.has_point(foot - Vector2(0, size * 0.5)), "lo stendardo si clicca a meta' altezza")
	t.assert_false(box.has_point(foot + Vector2(size, 0)), "lontano a destra non si clicca")
	var moving := PaintedTokens.army_token(Color(0.2, 0.3, 0.8), 0.6, art, art, 50, 0, true)
	t.assert_true(PaintedTokens.bounds(moving, foot, size).has_point(foot - Vector2(0, 2)), "la basetta della marcia si clicca")
	var fleet := PaintedTokens.fleet_token(Color(0.8, 0.1, 0.1), 6, art, art, 3, false)
	t.assert_true(fleet != null and fleet.label != "", "flotta con la targhetta delle navi")
	t.assert_true(PaintedTokens.bounds(fleet, foot, PaintedTokens.size_of(fleet, 4.0)).has_point(foot - Vector2(0, 40)), "flotta cliccabile sopra i piedi")
	var agent := PaintedTokens.agent_token(Color(0.8, 0.1, 0.1), art, "SPY")
	t.assert_true(agent.emblem != null, "la spia ha la maschera")
	t.assert_eq(PaintedTokens.agent_token(Color.RED, art, "SCONOSCIUTO").emblem, null)
	var castle := PaintedTokens.castle_token(art, Color.RED, 2, true, art)
	t.assert_true(castle.port, "porto nel sigillo")


## Ritocchi dell'11/12/2026: filo nel colore del padrone e stoffa a parte (Auror: filo bianco, stoffa nera), stendardo della
## guarnigione sopra il sigillo, agenti con lo stemma e la basetta in marcia, memo dei dipinti.
func test_filo_stoffa_guarnigione_e_agenti(t: TestContext) -> void:
	if not _ready_or_skip(t):
		return
	var art := _paint(64, Color(0.5, 0.5, 0.5))
	var empty := PaintedTokens.castle_token(art, Color.WHITE, 1, false, art, Color.BLACK, 0.0)
	t.assert_eq(empty.ring_color, Color.WHITE)
	t.assert_eq(empty.flag, null, "castello vuoto senza stendardo")
	var full := PaintedTokens.castle_token(art, Color.WHITE, 1, false, art, Color.BLACK, 0.5)
	t.assert_true(full.flag != null, "castello con armate: stendardo sopra il sigillo")
	var foot := Vector2(400, 300)
	var s := PaintedTokens.size_of(full, 4.0)
	t.assert_true(PaintedTokens.bounds(full, foot, s).position.y < PaintedTokens.bounds(empty, foot, s).position.y, "lo stendardo alza l'area del castello")
	var fleet := PaintedTokens.fleet_token(Color.BLACK, 2, art, art, 10, false, Color.WHITE)
	t.assert_eq(fleet.ring_color, Color.WHITE)
	t.assert_eq(fleet.color, Color.BLACK)
	var still := PaintedTokens.agent_token(Color.BLACK, art, "SPY", art, false, Color.WHITE)
	var walking := PaintedTokens.agent_token(Color.BLACK, art, "SPY", art, true, Color.WHITE)
	t.assert_true(still.shield != null and walking.moving, "stemma sotto l'agente, basetta in marcia")
	var a := PaintedTokens.size_of(still, 4.0)
	t.assert_eq(a, PaintedTokens.AGENT_SIZE * 4.0)
	t.assert_true(PaintedTokens.bounds(walking, foot, a).has_point(foot - Vector2(0, 2)), "la basetta dell'agente si clicca")
	var calls := [0]
	var f := func() -> int:
		calls[0] += 1
		return 7
	t.assert_eq(PaintedTokens.memo("prova|x", f), 7)
	t.assert_eq(PaintedTokens.memo("prova|x", f), 7)
	t.assert_eq(calls[0], 1, "memo calcola una volta sola")
	PaintedTokens.forget_memo()
	PaintedTokens.memo("prova|x", f)
	t.assert_eq(calls[0], 2, "forget_memo dimentica")


## 13/12/2026: le navi delle fazioni nuove con la carta presa in prestito (`carta` in unita_mondo.cfg) hanno la carta intera,
## quindi il segnalino dipinto della flotta e non la vecchia pedina.
func test_le_navi_con_carta_in_prestito_hanno_la_carta_intera(t: TestContext) -> void:
	for id in ["MayCanoa", "MayGrandeCanoa", "PueTomol", "PueGrandeTomol", "GhaPiroga", "GhaCanoa", "ZimPiroga", "ZimDau"]:
		var card := AssetLibrary.unit_full_card(id)
		t.assert_true(card != null, "%s senza carta intera" % id)
	t.assert_true(AssetLibrary.unit_full_card("MayCanoa").resource_path.ends_with("aztacalli.webp"), "i Maya usano le canoe azteche")
	t.assert_true(AssetLibrary.unit_full_card("") == null)


## Rotte vive (18/12/2026): capo dei predoni nella cornice ad arco e galea dei pirati nella cima di corda.
func test_predoni_e_pirati_hanno_la_loro_immagine(t: TestContext) -> void:
	var face := PaintedTokens.raider_portrait()
	var ship := PaintedTokens.pirate_card()
	t.assert_true(face != null and ship != null, "immagini in data/segnalini")
	t.assert_true(face.get_height() > face.get_width(), "ritratto verticale come quelli dei comandanti")
	var army := PaintedTokens.army_token(Color.GRAY, 1.0, face, null, 300, 0, false)
	t.assert_true(army.portrait != null, "il ritratto entra nella cornice ad arco")
	var fleet := PaintedTokens.fleet_token(Color.GRAY, 2, ship, null, 0, false)
	t.assert_true(fleet.body != null, "la galea entra nella cima di corda")
