class_name SearchSelect
extends Button
## Selezione con ricerca (ripresa da ENDLESS STAR per l'editor del Dio Imperatore, 17/12/2026): il pulsante mostra la voce
## scelta; al clic si apre un elenco con un campo di ricerca in cima, voci in ordine alfabetico divise in gruppi con
## intestazione. Invio sceglie la prima voce trovata. Voci: [{"id", "testo", "gruppo"}]; i gruppi compaiono nell'ordine di
## `group_order`, poi gli altri.

signal item_chosen(id: String)

var selected_id := ""
var group_order: Array[String] = []
var _items: Array = []
var _popup: PopupPanel = null
var _search: LineEdit = null
var _list: ItemList = null


func setup(items: Array, current_id: String, groups: Array[String] = [], sort := true) -> SearchSelect:
	_items = items.duplicate()
	if sort:
		_items.sort_custom(func(a, b): return str(a["testo"]).naturalnocasecmp_to(str(b["testo"])) < 0)
	group_order = groups
	selected_id = current_id
	text = _text_of(current_id)
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	clip_text = true
	custom_minimum_size.x = maxf(custom_minimum_size.x, 240.0)
	if not pressed.is_connected(_open):
		pressed.connect(_open)
	return self


func _text_of(id: String) -> String:
	for it in _items:
		if str(it["id"]) == id:
			return str(it["testo"]) + "  ▾"
	return Lang.t("Scegli…") + "  ▾"


func _open() -> void:
	if _popup == null:
		_popup = PopupPanel.new()
		var box := StyleBoxFlat.new()
		box.bg_color = UiTheme.PAPER
		box.border_color = UiTheme.PANEL_BORDER
		box.set_border_width_all(1)
		box.set_corner_radius_all(12)
		box.set_content_margin_all(10)
		_popup.add_theme_stylebox_override("panel", box)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		_popup.add_child(v)
		_search = LineEdit.new()
		_search.placeholder_text = Lang.t("Cerca…")
		_search.clear_button_enabled = true
		_search.text_changed.connect(func(_t: String): _fill())
		_search.text_submitted.connect(func(_t: String): _choose_first())
		v.add_child(_search)
		_list = ItemList.new()
		_list.custom_minimum_size = Vector2(340, 380)
		_list.item_activated.connect(_on_pick)
		_list.item_clicked.connect(func(idx: int, _p: Vector2, _b: int): _on_pick(idx))
		v.add_child(_list)
		add_child(_popup)
	_search.text = ""
	_fill()
	var r := get_global_rect()
	_popup.popup(Rect2i(Vector2i(r.position + Vector2(0, r.size.y + 2)), Vector2i(maxi(int(r.size.x), 360), 440)))
	_search.grab_focus()


func _fill() -> void:
	_list.clear()
	var q := _search.text.strip_edges().to_lower()
	var groups: Array[String] = group_order.duplicate()
	for it in _items:
		var g := str(it.get("gruppo", ""))
		if not groups.has(g):
			groups.append(g)
	for g in groups:
		var header_done := false
		for it in _items:
			if str(it.get("gruppo", "")) != g:
				continue
			if q != "" and not str(it["testo"]).to_lower().contains(q) and not str(it["id"]).to_lower().contains(q):
				continue
			if not header_done and g != "":
				var h := _list.add_item("— " + g + " —")
				_list.set_item_selectable(h, false)
				_list.set_item_disabled(h, true)
				_list.set_item_custom_fg_color(h, UiTheme.GOLD_DEEP)
				header_done = true
			var idx := _list.add_item("   " + str(it["testo"]))
			_list.set_item_metadata(idx, str(it["id"]))
			if str(it["id"]) == selected_id:
				_list.set_item_custom_fg_color(idx, UiTheme.TITLE_GOLD)


func _choose_first() -> void:
	for i in _list.item_count:
		if _list.get_item_metadata(i) != null:
			_on_pick(i)
			return


func _on_pick(idx: int) -> void:
	var meta: Variant = _list.get_item_metadata(idx)
	if meta == null:
		return
	selected_id = str(meta)
	text = _text_of(selected_id)
	_popup.hide()
	item_chosen.emit(selected_id)
