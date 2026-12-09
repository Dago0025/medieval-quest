extends RefCounted
## Veste Galleria (scelta di Federico dell'08/12/2026, ADR-194): pannelli scuri con le rose dei venti, fondi pieni delle
## pillole, finestra illustrata con l'immagine incorniciata e il titolo sul nastro d'oro.


func test_le_rose_solo_sui_pannelli_grandi(t: TestContext) -> void:
	var box := GalleriaBox.make(26, true)
	t.assert_true(box.base != null, "fondo a nove parti")
	t.assert_true(box.corner != null, "rosa dei venti (angolo_rosa.webp)")
	t.assert_eq(box.corner_side(Vector2(1200, 800)), GalleriaBox.CORNER, "pannello grande: rose intere")
	t.assert_eq(box.corner_side(Vector2(600, 200)), 60.0, "pannello basso: rose ridotte col lato minore")
	t.assert_eq(box.corner_side(Vector2(400, 120)), 0.0, "riquadro piccolo: niente rose")
	t.assert_eq(GalleriaBox.make(10, false).corner_side(Vector2(1200, 800)), 0.0, "senza rose se non le vuole")


func test_la_cornice_sopra_le_testate(t: TestContext) -> void:
	var rim := GalleriaBox.rim()
	t.assert_true(rim.base is StyleBoxFlat and not (rim.base as StyleBoxFlat).draw_center, "solo il filo, senza fondo")
	t.assert_true(rim.corner != null, "con le rose dei venti")


func test_fondi_pieni_dalle_tinte_chiare(t: TestContext) -> void:
	t.assert_eq(UiTheme.fill_of(UiTheme.INK_GOOD), UiTheme.FILL_GOOD)
	t.assert_eq(UiTheme.fill_of(UiTheme.INK_BAD), UiTheme.FILL_BAD)
	t.assert_eq(UiTheme.fill_of(UiTheme.INK_BLUE), UiTheme.FILL_BLUE)
	t.assert_eq(UiTheme.fill_of(Color("8a5a10")), Color("8a5a10"), "gli altri colori restano")
	var pill := DetailViews.pill("Fedele", UiTheme.INK_GOOD)
	t.assert_eq((pill.get_theme_stylebox("panel") as StyleBoxFlat).bg_color, UiTheme.FILL_GOOD, "pillola con fondo pieno")
	pill.free()


func test_principale_d_oro(t: TestContext) -> void:
	var b := DetailViews.button("Costruisci", Callable(), true)
	t.assert_eq(b.theme_type_variation, &"Primary")
	var s := DetailViews.button("Arruola", Callable(), false)
	t.assert_eq(s.theme_type_variation, &"")
	b.free()
	s.free()


func test_avviso_col_titolo_sul_nastro(t: TestContext) -> void:
	if not UiTheme.modern:
		return
	var modal := IllustratedModal.new()
	modal.set_width(900.0)
	modal.set_title("Vittoria a Lotaringia")
	t.assert_eq(modal.title_text(), "Vittoria a Lotaringia")
	t.assert_true(modal._title.custom_minimum_size.x > 60.0, "il titolo non si stringe a una lettera per riga")
	t.assert_true(modal._title.custom_minimum_size.x <= 900.0 * 0.7 + 1.0, "al massimo il 70% della finestra")
	t.assert_eq(modal.full_header_height(), roundf(900.0 * IllustratedModal.HEADER_RATIO), "immagine a filo, larga quanto la finestra")
	modal.set_title("")
	t.assert_false(modal._ribbon.visible, "senza titolo niente nastro")
	modal.free()


func test_fondo_sfocato_della_finestra(t: TestContext) -> void:
	var img := Image.create(64, 36, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.6, 0.3, 0.1))
	var tex := ImageTexture.create_from_image(img)
	var soft := UiTheme.blurred(tex)
	t.assert_true(soft != null and soft.get_width() == 160, "immagine rimpicciolita e riallargata")
	t.assert_true(UiTheme.blurred(tex) == soft, "in cache")
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", GalleriaBox.make(20, true))
	UiTheme.window_backdrop(panel, tex)
	var box := panel.get_theme_stylebox("panel") as GalleriaBox
	if UiTheme.window_blur:
		t.assert_true(box.backdrop != null, "fondo sfocato sotto il marrone")
		t.assert_true((box.base as StyleBoxTexture).modulate_color.a < 1.0, "marrone un po' trasparente")
	UiTheme.window_backdrop(panel, null)
	t.assert_true((panel.get_theme_stylebox("panel") as GalleriaBox).backdrop == null, "senza immagine torna pieno")
	panel.free()


func test_rosa_nella_minimappa(t: TestContext) -> void:
	t.assert_true(OriginalHud.painted_texture("angolo_rosa") != null, "la rosa dei venti c'e' per l'angolo della minimappa")
	t.assert_true(OriginalHud.MOD_MINI_ROSE > 20.0 and OriginalHud.MOD_MINI_ROSE < OriginalHud.MOD_MINI_W * 0.35)


func test_righe_d_oro_sopra_le_immagini(t: TestContext) -> void:
	var rim := GalleriaBox.rim()
	t.assert_true(rim.inner != null and not rim.inner.draw_center, "seconda riga d'oro sopra ritratti e unita'")


func test_nastro_nascosto_finche_non_c_e_un_titolo(t: TestContext) -> void:
	if not UiTheme.modern:
		return
	var modal := IllustratedModal.new()
	t.assert_false(modal._ribbon.visible, "senza titolo niente nastro d'oro vuoto (eventi dei luoghi, 09/12/2026)")
	modal.set_title("Le anime dei dannati")
	t.assert_true(modal._ribbon.visible)
	modal.free()


func test_novita_con_fondo_sfocato_e_rosa(t: TestContext) -> void:
	var hud := OriginalHud.new()
	var img := Image.create(32, 18, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.4, 0.5, 0.6))
	var tex := ImageTexture.create_from_image(img)
	var card := hud._news_card({"immagine": tex, "categoria": "Disastro", "titolo": "Tempesta", "ultima": true}, 0)
	var box := card.get_theme_stylebox("panel")
	if UiTheme.window_blur:
		t.assert_true(box is GalleriaBox and (box as GalleriaBox).backdrop != null, "carta con l'immagine sfocata sotto")
	t.assert_true(card.get_node_or_null("Rosa") != null, "rosa dei venti sull'ultima carta")
	var shield := hud._news_card({"immagine": tex, "intera": true, "titolo": "Anno concluso"}, 1)
	t.assert_true(shield.get_theme_stylebox("panel") is StyleBoxFlat, "gli stemmi restano sul fondo pieno")
	t.assert_true(shield.get_node_or_null("Rosa") == null)
	card.free()
	shield.free()
	hud.free()
