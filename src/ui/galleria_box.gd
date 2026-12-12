class_name GalleriaBox
extends StyleBox
## Pannello della veste Galleria (scelta di Federico dell'08/12/2026, tavole «Medieval Quest — Galleria»): fondo scuro con
## una sfumatura radiale piu' chiara in alto, bordo d'oro di un pixel e una seconda riga dorata velata sei pixel dentro
## (assets/ui/veste/pannello_galleria.webp, a nove parti, da tools/prepara_pannello_galleria.py), con la rosa dei venti
## del logo negli angoli (assets/ui/veste/angolo_rosa.webp, AIPG 02819, da tools/prepara_angolo_galleria.py).
## Gli angoli si disegnano solo sui pannelli abbastanza grandi e si rimpiccioliscono con loro: sui riquadri piccoli
## coprirebbero il contenuto.

## Lato dell'ornamento sui pannelli grandi (come nelle tavole: 92 px).
const CORNER := 92.0
## Sotto questa misura (lato minore) il pannello resta senza ornamenti.
const MIN_SIDE_FOR_CORNERS := 150.0
## Margine della cornice a nove parti (raggio 20 + le due righe).
const EDGE := 26

var base: StyleBox = null
## Seconda riga d'oro, 6 px dentro il bordo (solo nella cornice disegnata sopra le immagini: nel pannello pieno e' gia'
## nell'immagine a nove parti).
var inner: StyleBoxFlat = null
const INNER_INSET := 6.0
var corner: Texture2D = null
## false per i pannelli che non vogliono gli angoli (striscia in alto, riquadri piccoli).
var corners := true
## Fondo sfocato della finestra (prova dell'08/12/2026): l'immagine principale della finestra molto ingrandita e sfocata,
## sotto il marrone del pannello reso un po' trasparente. Null = pannello pieno.
var backdrop: Texture2D = null
var backdrop_zoom := 2.6                ## quanto si ingrandisce l'immagine (2,6 = se ne vede il 38% centrale)
var backdrop_radius := 19.0             ## raggio degli angoli del fondo sfocato (pannelli 19; carte delle novita' meno)
const BACKDROP_VEIL := 0.75             ## opacita' del marrone sopra l'immagine sfocata
## Parte dell'immagine (UV 0..1) sotto il pannello, se il fondo deve combaciare con quello che c'e' davvero dietro (menu
## iniziale, 11/12/2026: vetro smerigliato sul porto). Vuota = ritaglio centrale ingrandito di `backdrop_zoom`.
var backdrop_region := Rect2()


static func make(margin: int = 26, with_corners: bool = true) -> GalleriaBox:
	var box := GalleriaBox.new()
	box.corners = with_corners
	var tex := OriginalHud.skin_texture("pannello_galleria")
	if tex != null:
		var t := StyleBoxTexture.new()
		t.texture = tex
		t.set_texture_margin_all(EDGE)
		box.base = t
	box.corner = OriginalHud.painted_texture("angolo_rosa") if with_corners else null
	box.set_content_margin_all(margin)
	return box


## Solo la cornice (filo d'oro e rose dei venti, senza fondo), da disegnare sopra i pannelli che ritagliano un'immagine
## fino al bordo (testate dipinte, ritratti a tutta altezza): li' il fondo e le righe interne finirebbero sotto l'immagine.
static func rim(radius: int = UiTheme.PANEL_RADIUS) -> GalleriaBox:
	var box := GalleriaBox.new()
	var line := StyleBoxFlat.new()
	line.draw_center = false
	line.border_color = UiTheme.PANEL_EDGE
	line.set_border_width_all(1)
	line.set_corner_radius_all(radius)
	line.anti_aliasing = true
	box.base = line
	var second := StyleBoxFlat.new()
	second.draw_center = false
	second.border_color = Color(0.79, 0.64, 0.36, 0.6)
	second.set_border_width_all(1)
	second.set_corner_radius_all(maxi(radius - int(INNER_INSET), 4))
	second.anti_aliasing = true
	box.inner = second
	box.corner = OriginalHud.painted_texture("angolo_rosa")
	return box


## Lato dell'ornamento per un pannello di questa misura (0 = niente ornamenti).
func corner_side(rect_size: Vector2) -> float:
	if not corners or corner == null:
		return 0.0
	var side := minf(rect_size.x, rect_size.y)
	if side < MIN_SIDE_FOR_CORNERS:
		return 0.0
	return minf(CORNER, roundf(side * 0.3))


## Copia di questo pannello con il fondo sfocato `tex` (gia' sfocata: UiTheme.blurred) sotto il marrone velato.
func with_backdrop(tex: Texture2D) -> GalleriaBox:
	var box := GalleriaBox.new()
	box.corners = corners
	box.corner = corner
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_content_margin(side, get_content_margin(side))
	if base != null:
		box.base = base.duplicate() as StyleBox
		if tex != null and box.base is StyleBoxTexture:
			(box.base as StyleBoxTexture).modulate_color = Color(1, 1, 1, BACKDROP_VEIL)
	box.backdrop = tex
	return box


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if backdrop != null:
		_draw_backdrop(to_canvas_item, rect)
	if base != null:
		base.draw(to_canvas_item, rect)
	else:
		RenderingServer.canvas_item_add_rect(to_canvas_item, rect, UiTheme.PAPER)
	if inner != null:
		inner.draw(to_canvas_item, rect.grow(-INNER_INSET))
	var s := corner_side(rect.size)
	if s <= 0.0:
		return
	var rid := corner.get_rid()
	var p := rect.position - Vector2.ONE
	var e := rect.end + Vector2.ONE
	var square := Rect2(Vector2.ZERO, Vector2(s, s))
	# un solo ornamento specchiato per i quattro angoli
	var places: Array[Transform2D] = [
		Transform2D(Vector2(1, 0), Vector2(0, 1), p),
		Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(e.x, p.y)),
		Transform2D(Vector2(1, 0), Vector2(0, -1), Vector2(p.x, e.y)),
		Transform2D(Vector2(-1, 0), Vector2(0, -1), e),
	]
	for place in places:
		RenderingServer.canvas_item_add_set_transform(to_canvas_item, place)
		RenderingServer.canvas_item_add_texture_rect(to_canvas_item, square, rid)
	RenderingServer.canvas_item_add_set_transform(to_canvas_item, Transform2D.IDENTITY)


## Immagine sfocata nel rettangolo stondato del pannello (raggio 19, dentro il filo), ritagliata al centro come «cover» e
## ingrandita di `backdrop_zoom`.
func _draw_backdrop(to_canvas_item: RID, rect: Rect2) -> void:
	var r := rect.grow(-1.0)
	var radius := minf(backdrop_radius, minf(r.size.x, r.size.y) * 0.5)
	var pts := PackedVector2Array()
	var centers := [Vector2(r.end.x - radius, r.position.y + radius), Vector2(r.end.x - radius, r.end.y - radius),
		Vector2(r.position.x + radius, r.end.y - radius), Vector2(r.position.x + radius, r.position.y + radius)]
	var steps := 6
	for k in 4:
		var start := -PI / 2.0 + float(k) * PI / 2.0
		for i in steps + 1:
			var a := start + float(i) / float(steps) * PI / 2.0
			pts.append(centers[k] + Vector2(cos(a), sin(a)) * radius)
	var ts := backdrop.get_size()
	var ta := ts.x / maxf(1.0, ts.y)
	var ra := r.size.x / maxf(1.0, r.size.y)
	var region := Vector2(1.0, ta / ra) if ra > ta else Vector2(ra / ta, 1.0)
	region /= backdrop_zoom
	var origin := Vector2(0.5, 0.45) - region * 0.5
	if backdrop_region.size.x > 0.0 and backdrop_region.size.y > 0.0:
		origin = backdrop_region.position
		region = backdrop_region.size
	var uvs := PackedVector2Array()
	for p in pts:
		uvs.append(origin + (p - r.position) / r.size * region)
	var colors := PackedColorArray([Color.WHITE])
	RenderingServer.canvas_item_add_polygon(to_canvas_item, pts, colors, uvs, backdrop.get_rid())
