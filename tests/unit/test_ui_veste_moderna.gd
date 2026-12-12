extends RefCounted
## Veste moderna (ADR-161, variante B scelta da Federico il 29/11/2026): pochi elementi fissi. Gruppo in alto a sinistra con
## minimappa, tesoro, anno e comandi; fine anno in basso a destra; striscia della selezione solo quando c'e' una scelta.


func _hud() -> OriginalHud:
	OriginalHud.moderna = true
	var hud := OriginalHud.new()
	hud._ready()
	hud.layout(Vector2(1600, 900))
	return hud


func test_tre_blocchi_e_mappa_libera(t: TestContext) -> void:
	var hud := _hud()
	hud.set_status(1200, 1000, "", "", false, "")
	t.assert_true(hud._bar == null, "niente barra in basso")
	t.assert_true(hud.covers(Vector2(40, 40)), "il gruppo in alto a sinistra")
	t.assert_true(hud.covers(Vector2(1580, 880)), "fine anno in basso a destra")
	t.assert_false(hud.covers(Vector2(800, 860)), "senza una scelta la striscia non c'e': la mappa e' libera")
	t.assert_false(hud.covers(Vector2(800, 400)), "il centro e' della mappa")
	t.assert_true(hud.bar_height() > 0.0, "i pannelli restano sopra la zona della striscia")
	t.assert_eq(hud._end_label.text, Lang.t("Fine anno"))
	hud.free()


func test_la_striscia_compare_con_una_scelta(t: TestContext) -> void:
	var hud := _hud()
	hud.show_review("Atlantide · Auror", [], PackedStringArray(["Nessun edificio."]), true)
	t.assert_true(hud._strip.visible, "provincia scelta: la striscia c'e'")
	var middle: Vector2 = hud._strip.position + hud._strip_size * hud.ui_scale / 2.0
	t.assert_true(hud.covers(middle), "e copre il fondo al centro")
	t.assert_true(hud._strip_size.y < OriginalHud.MOD_STRIP.y, "una riga di testo: la striscia e' bassa (prende l'altezza del contenuto)")
	t.assert_false(hud._summary.visible, "le righe di stato non si ripetono nel gruppo")
	hud.show_review("", [], PackedStringArray(["In pace", "Province 5/284"]), false)
	t.assert_false(hud._strip.visible, "niente di scelto: la striscia sparisce")
	t.assert_true(hud._summary.visible and hud._summary.text.contains("Province 5/284"), "le righe vanno sotto il gruppo")
	hud.free()


func test_regnanti_menu_e_comandi_dal_gruppo(t: TestContext) -> void:
	var hud := _hud()
	var hits := {}
	for sig in ["rulers_pressed", "menu_pressed", "help_pressed", "report_pressed"]:
		hud.connect(sig, func() -> void: hits[sig] = int(hits.get(sig, 0)) + 1)
	var steps := []
	hud.cycle_province.connect(func(step: int) -> void: steps.append(step))
	var infos := []
	hud.info_pressed.connect(func(i: int) -> void: infos.append(i))
	for b in hud._cluster.find_children("*", "Button", true, false) + hud._side.find_children("*", "Button", true, false):
		(b as Button).pressed.emit()
	for b in hud._info_buttons:
		b.pressed.emit()
	t.assert_eq(int(hits.get("rulers_pressed", 0)), 1, "regnanti")
	t.assert_eq(int(hits.get("menu_pressed", 0)), 1, "menu")
	t.assert_eq(int(hits.get("help_pressed", 0)), 1, "aiuto")
	t.assert_eq(steps, [-1, 1], "frecce delle province (nascoste: stanno nella scheda della regione)")
	t.assert_eq(int(hits.get("report_pressed", 0)), 1, "la campana senza proposte riapre il resoconto dell'anno (29/11/2026)")
	t.assert_eq(infos, [0, 1, 2, 3, 4], "i cinque medaglioni (il quarto apre solo gli agenti)")
	hud.free()


## ADR-162: tavola approvata. Saldo sotto il tesoro, campana con il numero delle proposte, suggerimento che sparisce alla
## prima scelta, comandante nella striscia di legno.
func test_saldo_campana_suggerimento_e_comandante(t: TestContext) -> void:
	var hud := _hud()
	hud.set_balance(18420)
	t.assert_true(hud._balance.visible and hud._balance.text.contains("18"), "saldo sotto il tesoro")
	hud.set_balance(0, false)
	t.assert_false(hud._balance.visible, "primo anno: niente saldo")
	hud.set_proposals(3)
	t.assert_true(hud._bell_badge.visible and hud._bell_badge.text == "3", "numero delle proposte sulla campana")
	var asked := [0]
	hud.proposals_pressed.connect(func() -> void: asked[0] += 1)
	hud._bell.pressed.emit()
	t.assert_eq(asked[0], 1, "con proposte la campana apre le proposte")
	t.assert_true(hud._hint.visible, "suggerimento in basso finche' non si sceglie")
	hud.show_review("Esercito 1", [], PackedStringArray(["riga"]), true)
	t.assert_false(hud._hint.visible, "sparisce alla prima scelta")
	var img := Image.create(30, 44, false, Image.FORMAT_RGBA8)
	hud.set_commander({"ritratto": ImageTexture.create_from_image(img), "nome": "Darkos I", "stelle": 10, "righe": PackedStringArray(["20/20 unità"])})
	t.assert_true(hud._cmd_box.visible and hud._cmd_name.text == "Darkos I" and hud._cmd_stars.text.length() == 10, "comandante nella striscia")
	hud.set_commander({})
	t.assert_false(hud._cmd_box.visible)
	t.assert_true(hud.blocked_rects().size() >= 2, "gruppo, striscia e fine anno da evitare per la scheda della regione")
	hud.free()


func test_scheda_rapida_della_regione(t: TestContext) -> void:
	var card := RegionCard.new()
	var hits := {}
	for sig in ["build_pressed", "train_pressed", "details_pressed", "close_pressed"]:
		card.connect(sig, func() -> void: hits[sig] = true)
	card.show_for({"regione": "ID_X", "nome": "Norvegia", "sottotitolo": "Fortezza · Auror",
		"dati": [["Rendita", "3240", ""], ["Commercio", "1480", ""], ["Lealtà", "82%", ""]],
		"rischio": {"testo": "Fedele · nessun rischio di rivolta", "nota": "Tendenza: stabile", "colore": UiTheme.INK_GOOD},
		"comandi": true, "frecce": true})
	t.assert_true(card.visible and card.anchor_region == "ID_X")
	for b in card.find_children("*", "Button", true, false):
		(b as Button).pressed.emit()
	for sig in ["build_pressed", "train_pressed", "details_pressed", "close_pressed"]:
		t.assert_true(hits.has(sig), sig)
	card.place_near(Vector2(1800, 500), Vector2(1920, 1080))
	t.assert_true(card.position.x + card.size.x <= 1920.0 and card.position.x >= 0.0, "resta dentro lo schermo (va a sinistra del punto)")
	card.show_for({"regione": "ID_MARE", "nome": "Mare del Nord", "sottotitolo": "Zona di mare"})
	t.assert_eq(card.find_children("*", "Button", true, false).size(), 2, "zona di mare: solo Dettagli e chiudi")
	card.free()


func test_carte_di_costruzione_e_proposte_nel_gruppo(t: TestContext) -> void:
	var hud := _hud()
	var img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(img)
	hud.set_cards(tex, "In coda: Armaiolo", null, "Addestramento")
	t.assert_eq(hud._build_card.texture, tex, "icona della prima voce in coda")
	t.assert_eq(hud._build_card.tooltip_text, "In coda: Armaiolo")
	var builds := [0]
	hud.build_pressed.connect(func() -> void: builds[0] += 1)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	hud._build_card.gui_input.emit(click)
	t.assert_eq(builds[0], 1, "il clic apre la costruzione")
	hud.set_proposals(2)
	t.assert_true(hud._proposals_cluster.visible and hud._proposals_cluster.text.contains("2"), "proposte nel gruppo, visibili anche senza scelta")
	hud.set_proposals(0)
	t.assert_false(hud._proposals_cluster.visible)
	hud.free()


func test_tema_moderno(t: TestContext) -> void:
	var theme := UiTheme.build(false)
	t.assert_eq(theme.get_type_variation_base("HudButton"), &"Button")
	t.assert_eq(theme.get_type_variation_base("Wood"), &"PanelContainer")
	# veste Galleria (08/12/2026, ADR-194): pannello scuro a nove parti con il bordo d'oro doppio e le rose dei venti
	var panel := theme.get_stylebox("panel", "PanelContainer") as GalleriaBox
	t.assert_true(panel != null and panel.base != null, "pannello Galleria")
	t.assert_eq(UiTheme.PANEL_RADIUS, 20, "angoli di 20 come nelle tavole")
	var tab := theme.get_stylebox("tab_selected", "TabContainer") as StyleBoxFlat
	t.assert_eq(tab.border_width_bottom, 2, "scheda aperta sottolineata d'oro (2 px)")
	t.assert_eq(tab.border_color, UiTheme.FRAME_GOLD)
	t.assert_true(theme.default_font is FontFile and (theme.default_font as FontFile).multichannel_signed_distance_field, "carattere nitido (MSDF)")


## ADR-165: carte delle unita' chiare, piu' grandi, accavallate un poco: 20 carte in due file da 10 dentro la striscia.
func test_carte_delle_unita_chiare_e_accavallate(t: TestContext) -> void:
	var hud := _hud()
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(img)
	var items: Array = []
	for i in 20:
		items.append({"immagine": tex, "misura": OriginalHud.ARMY_CARD, "didascalia": "60", "armi": 2, "armatura": 1, "scelta": i == 3, "suggerimento": "Unità %d" % i})
	hud.show_review("Esercito 1", items, PackedStringArray(), false, {}, OriginalHud.ARMY_COLUMNS)
	var cards := hud._review_box.find_children("*", "Control", true, false).filter(func(n: Node) -> bool: return n.is_in_group(OriginalHud.REVIEW_CARD_GROUP))
	t.assert_eq(cards.size(), 20)
	var first := cards[0] as Control
	t.assert_eq(first.custom_minimum_size, OriginalHud.MOD_UNIT_CARD, "carte piu' grandi")
	var panel := first.get_node("Carta") as Panel
	var sb := panel.get_theme_stylebox("panel") as StyleBoxFlat
	t.assert_true(sb.bg_color.get_luminance() > 0.8, "fondo chiaro: sul legno scuro si distinguono")
	var grid := first.get_parent() as GridContainer
	t.assert_eq(grid.columns, 10, "10 per fila")
	t.assert_true(grid.get_theme_constant("h_separation") < 0, "le carte di una fila si accavallano")
	var row_w := 10.0 * OriginalHud.MOD_UNIT_CARD.x - 9.0 * OriginalHud.MOD_CARD_OVERLAP
	t.assert_true(row_w <= OriginalHud.MOD_STRIP.x - 2.0 * OriginalHud.MOD_ACTIONS_W - 70.0, "la fila entra nella striscia accanto a comandante e comandi")
	t.assert_true(hud._strip_size.y <= OriginalHud.MOD_STRIP.y, "due file entrano nell'altezza della striscia")
	t.assert_eq(((cards[0] as Control).get_node("Potenziamenti") if (cards[0] as Control).has_node("Potenziamenti") else (cards[0] as Control).find_child("Potenziamenti", true, false)).get_child(1).text, "2·1", "scudo con armi·armatura")
	var chosen := ((cards[3] as Control).get_node("Carta") as Panel).get_theme_stylebox("panel") as StyleBoxFlat
	t.assert_eq(chosen.border_width_left, 2, "carta scelta: filo piu' spesso")
	hud.free()


## Poche carte e molti comandi (04/12/2026, Federico: «i pulsanti finiscono fuori finestra»): i comandi vanno in colonne di al
## piu' MOD_ACTIONS_ROWS, la striscia si allarga e la sua altezza resta dentro MOD_STRIP.y, «Congeda» e «Dettagli» compresi.
func test_molti_comandi_in_colonne(t: TestContext) -> void:
	var hud := _hud()
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(img)
	var items: Array = []
	for i in 2:
		items.append({"immagine": tex, "misura": OriginalHud.ARMY_CARD, "didascalia": "54", "armi": 4, "armatura": 4, "suggerimento": "Unità %d" % i})
	hud.show_review("Esercito 3399", items, PackedStringArray(), true, {}, OriginalHud.ARMY_COLUMNS)
	var actions: Array = []
	for id in ["annulla_ordini", "castello", "bersaglio", "ripristina", "riaddestra", "serra_ranghi", "fraziona", "comandante"]:
		actions.append({"id": id, "testo": id, "suggerimento": "", "attivo": true})
	hud.set_actions(actions)
	hud.set_dismiss(true, true)
	t.assert_eq(hud.action_columns(), 2, "otto comandi più Congeda e Dettagli: due colonne")
	var grid := hud._actions_box as GridContainer
	t.assert_true(grid.get_combined_minimum_size().y <= 6.0 * 20.0, "al massimo sei comandi in altezza")
	t.assert_true(grid.get_child(grid.get_child_count() - 1) == hud._details_button, "Dettagli in fondo")
	t.assert_true(hud._strip_size.y <= OriginalHud.MOD_STRIP.y, "la striscia resta nella sua altezza")
	t.assert_true(hud._strip_size.x > OriginalHud.MOD_STRIP.x, "la striscia si allarga per la seconda colonna")
	hud.set_actions([])
	hud.set_dismiss(false)
	t.assert_eq(hud.action_columns(), 1, "senza comandi torna una colonna")
	hud.free()


## Barra laterale (12/12/2026): i pulsanti a icona in colonna sotto la minimappa, richiudibile; le novita' a destra.
func test_barra_laterale_richiudibile(t: TestContext) -> void:
	var hud := _hud()
	t.assert_true(hud._side != null and hud._side.find_children("*", "TextureButton", true, false).size() == OriginalHud.INFO_BUTTONS.size(), "i cinque medaglioni stanno nella barra")
	hud._set_side_open(true, false)
	hud._layout_modern(Vector2(1920, 1080))
	var group := hud.blocked_rects()[0] as Rect2
	t.assert_true(hud.side_rect().position.y >= group.end.y - 0.5, "la barra sta sotto la minimappa")
	t.assert_true(absf(hud.side_rect().position.x - group.position.x) < 1.0, "a filo del bordo sinistro del gruppo")
	t.assert_true(hud.covers(hud.side_rect().get_center()), "la barra copre la mappa sotto")
	var open_news: float = hud._news.position.x
	hud._set_side_open(false, false)
	hud._layout_modern(Vector2(1920, 1080))
	t.assert_false(hud.side_open())
	t.assert_true(hud._news.position.x < open_news, "chiusa: le novita' scorrono a sinistra")
	hud.free()
