extends Button
## Tessera con il suggerimento a scheda (richiesta di Federico dell'08/12/2026): al passaggio del puntatore, al posto del
## riquadro fisso sotto la griglia di Costruisci e Arruola, compare vicino al puntatore una piccola scheda con il nome in
## evidenza e sotto costo, tempi, effetti e requisiti (il testo di tooltip_text: prima riga = titolo, il resto = dettagli).

const TIP_WIDTH := 340.0


func _make_custom_tooltip(for_text: String) -> Object:
	if for_text.strip_edges() == "":
		return null
	var lines := for_text.split("\n", false)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var title := Label.new()
	title.theme_type_variation = "Title"
	title.add_theme_font_size_override("font_size", 20)
	title.text = lines[0]
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.x = TIP_WIDTH
	box.add_child(title)
	if lines.size() > 1:
		var body := Label.new()
		body.add_theme_font_size_override("font_size", 15)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size.x = TIP_WIDTH
		body.text = "\n".join(lines.slice(1))
		box.add_child(body)
	return box
