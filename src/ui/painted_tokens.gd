class_name PaintedTokens
extends RefCounted
## Segnalini dipinti della mappa (ADR-203, proposta approvata da Federico l'11/12/2026, tavole «Medieval Quest · Segnalini e
## castelli moderni»): prendono il posto di castelli, porti e pedine dell'originale quando ci sono le immagini di
## data/segnalini (tools/segnalini/prepara_segnalini.py).
##
## - Castello: sigillo con il dipinto del grado (card_intere/buildings, stile della cultura) nella cornice di filigrana
##   d'oro, filo sottile nel colore del padrone, perle del grado in cima, distintivo del porto, stemma appeso sotto.
## - Armata: stendardo tinto dal basso per le unita' che contiene (Army.banner_fill), ritratto del comandante nella cornice
##   ad arco, stemma, stelle del comando in colonna sul lato (solo le nostre), targhetta con gli uomini.
## - Flotta: nave dipinta nella cima di corda sottile con il filo del colore, fiamma sull'asta tinta da sinistra per le
##   navi, ancora appesa sotto con lo stemma, stelle dell'ammiraglio, targhetta con le navi.
## - Agente: ritratto nell'ovale dorato con il filo del colore e sotto l'oggetto del mestiere.
## - In marcia: basetta nel colore della fazione sotto la targhetta (nessuna deformazione).
## Le immagini composte (stoffa tinta, dipinti ritagliati nelle cornici) si fanno una volta e restano in memoria; numeri,
## stelle, fili colorati, basette e selezione si disegnano a ogni fotogramma, nitidi a ogni zoom.
## Misure: frazioni della misura di riferimento di ogni segnalino (`size`), come nelle tavole (tools/segnalini).

const DIR := "res://data/segnalini/"
const CFG := DIR + "segnalini.cfg"
const FILL_STEPS := 20
const GOLD := Color8(0xd9, 0xb3, 0x54)
const GOLD_LINE := Color8(0xc9, 0xa3, 0x5c)
const GOLD_DARK := Color8(0x6e, 0x52, 0x1e)
const GOLD_LIGHT := Color8(0xff, 0xee, 0xb4)
const PLATE_FILL := Color8(0x16, 0x10, 0x0a)
const PLATE_TEXT := Color8(0xff, 0xf3, 0xd6)
const STAR_FILL := Color8(0xf5, 0xd3, 0x6c)
const STAR_EDGE := Color8(0x8a, 0x62, 0x1c)
const SELECTED := Color(1.0, 0.88, 0.25)
## Misure di riferimento a scala 1 delle strutture (ArmyLayer.structure_scale): ricavate dalle tavole (zoom medio,
## vicino e lontano danno le stesse a meno del 5%).
const CASTLE_SIZE := 17.5   # 11/12/2026: un po' piu' grandi (era 15,2)
const BANNER_SIZE := 26.0
const FLEET_SIZE := 15.3
const AGENT_SIZE := 8.8
## Sotto questa altezza lo stendardo non porta il ritratto (zoom lontano), solo lo stemma.
const PORTRAIT_MIN_HEIGHT := 64.0
const OBJECTS := {"EMISSARY": "emissario", "SPY": "spia", "ASSASSIN": "assassino", "BISHOP": "vescovo",
		"PRINCESS": "principessa", "INQUISITOR": "inquisitore"}


class Token:
	var kind := ""                    ## "castello", "armata", "flotta", "agente"
	var body: Texture2D = null        ## sigillo, stendardo tinto, disco della nave, ovale dell'agente
	var portrait: Texture2D = null    ## ritratto nella cornice ad arco (armate)
	var pennant: Texture2D = null     ## fiamma tinta (flotte)
	var shield: Texture2D = null      ## stemma della fazione
	var emblem: Texture2D = null      ## oggetto del mestiere (agenti)
	var color := Color.WHITE          ## stoffa (FactionStyle.banner_color: gli Auror neri)
	var ring_color := Color.WHITE     ## filo dei sigilli, della cima e dell'ovale (colore del padrone sulla mappa)
	var flag: Texture2D = null        ## castello con armate dentro: stendardo tinto sopra il sigillo
	var king := false                 ## armata guidata dal capo della fazione: corona sopra lo stendardo (12/12/2026)
	var label := ""
	var stars := 0
	var moving := false
	var tier := 0
	var port := false


static var _images := {}
## Riquadro delle targhette e delle colonne di stelle: uno solo, riusato (le misure si cambiano prima di ogni disegno).
static var _plate_box := StyleBoxFlat.new()
static var _cache := {}
static var _cfg: ConfigFile = null
static var _checked := false
static var _present := false


## Valore in memoria per `key`, calcolato una volta da `f` (dipinti, stemmi, carte, ritratti: cercarli sul disco a ogni
## ricostruzione dei segnalini rallentava il gioco).
static func memo(key: String, f: Callable) -> Variant:
	var k := "memo|" + key
	if not _cache.has(k):
		_cache[k] = f.call()
	return _cache[k]


## Toglie i valori di `memo` (ritratti e carte legati agli id di una partita): da chiamare all'apertura di una mappa.
static func forget_memo() -> void:
	for k in _cache.keys():
		if str(k).begins_with("memo|"):
			_cache.erase(k)


static func reset() -> void:
	_images.clear()
	_cache.clear()
	_cfg = null
	_conf_cache.clear()
	_checked = false


## Vero se le immagini dei segnalini dipinti ci sono (altrimenti restano le pedine dell'originale).
static func available() -> bool:
	if not _checked:
		_checked = true
		_present = FileAccess.file_exists(CFG) and FileAccess.file_exists(DIR + "stendardo.webp")
	return _present


static var _conf_cache := {}


static func _conf(section: String, key: String, fallback: Variant) -> Variant:
	var k := section + "/" + key
	if _conf_cache.has(k):
		return _conf_cache[k]
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(CFG)
	var v: Variant = _cfg.get_value(section, key, fallback)
	_conf_cache[k] = v
	return v


static func image(name: String) -> Image:
	if _images.has(name):
		return _images[name]
	var img: Image = null
	var path := DIR + name + ".webp"
	if FileAccess.file_exists(path):
		img = Image.new()
		if img.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) != OK or img.is_empty():
			img = null
		else:
			img.convert(Image.FORMAT_RGBA8)
	_images[name] = img
	return img


static func _texture_of(img: Image) -> Texture2D:
	if img == null:
		return null
	var copy := img.duplicate() as Image
	copy.generate_mipmaps()
	return ImageTexture.create_from_image(copy)


## Immagine fissa come texture (cornici, perla, porto, ancora, oggetti, ombra).
static func texture(name: String) -> Texture2D:
	var key := "img|" + name
	if not _cache.has(key):
		_cache[key] = _texture_of(image(name))
	return _cache[key]


static func _rgba(tex: Texture2D) -> Image:
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null or img.is_empty():
		return null
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	if img.has_mipmaps():
		img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	return img


# ---------- stoffa tinta ----------

## Strato di tinta moltiplicato per il colore: R = ombra (x1,15), G = lucido, alfa = stoffa. Stoffe scure un po' piu'
## chiare (come nelle tavole).
static func _dyed(layer: String, color: Color) -> Image:
	var key := "tinta|%s|%s" % [layer, color.to_html(false)]
	if _cache.has(key):
		return _cache[key]
	var src := image(layer)
	if src == null:
		return null
	var data := src.get_data()
	var out := PackedByteArray()
	out.resize(data.size())
	var dark := (color.r + color.g + color.b) / 3.0 < 70.0 / 255.0
	var cr := color.r * 255.0
	var cg := color.g * 255.0
	var cb := color.b * 255.0
	var i := 0
	var n := data.size()
	while i < n:
		var a := data[i + 3]
		if a > 0:
			var shade := data[i] / 255.0 * 1.15
			var spec := data[i + 1] / 255.0 * 70.0
			var r := cr * shade + spec
			var g := cg * shade + spec
			var b := cb * shade + spec
			if dark:
				r = r * 1.35 + 18.0 * shade
				g = g * 1.35 + 18.0 * shade
				b = b * 1.35 + 18.0 * shade
			out[i] = clampi(int(r), 0, 255)
			out[i + 1] = clampi(int(g), 0, 255)
			out[i + 2] = clampi(int(b), 0, 255)
			out[i + 3] = a
		i += 4
	var img := Image.create_from_data(src.get_width(), src.get_height(), false, Image.FORMAT_RGBA8, out)
	_cache[key] = img
	return img


## Colore della stoffa dal colore della fazione sulla mappa: un poco meno saturo e piu' caldo, come la seta dipinta delle
## tavole.
static func cloth_color(c: Color) -> Color:
	var g := (c.r + c.g + c.b) / 3.0
	return Color(c.r * 0.82 + g * 0.08 + 20.0 / 255.0 * 0.10, c.g * 0.82 + g * 0.08 + 12.0 / 255.0 * 0.10, c.b * 0.82 + g * 0.08 + 6.0 / 255.0 * 0.10, 1.0)


## Gradino del riempimento (0..FILL_STEPS).
static func fill_step(fill: float) -> int:
	return clampi(roundi(clampf(fill, 0.0, 1.0) * FILL_STEPS), 0, FILL_STEPS)


## Stendardo pallido tinto dal basso per `fill` (Army.banner_fill), con la cucitura d'oro sul livello.
static func banner(color: Color, fill: float) -> Texture2D:
	var step := fill_step(fill)
	var key := "stendardo|%s|%d" % [color.to_html(false), step]
	if _cache.has(key):
		return _cache[key]
	var base := image("stendardo")
	var dyed := _dyed("stendardo_tinta", color)
	if base == null or dyed == null:
		return null
	var img := base.duplicate() as Image
	var h := img.get_height()
	var w := img.get_width()
	var top := float(_conf("stendardo", "stoffa_alto", 0.06)) * h
	var bottom := float(_conf("stendardo", "stoffa_basso", 0.93)) * h
	var level := int(round(bottom - (bottom - top) * float(step) / FILL_STEPS))
	if step > 0:
		img.blend_rect(dyed, Rect2i(0, level, w, h - level), Vector2i(0, level))
	if step > 0 and step < FILL_STEPS:
		var tint := image("stendardo_tinta")
		for y in range(maxi(0, level - 2), mini(h, level + 2)):
			var k := 1.0 - absf(float(y - level) + 0.5) / 2.2
			for x in w:
				var cov := tint.get_pixel(x, y).a
				if cov > 0.05:
					var p := img.get_pixel(x, y)
					img.set_pixel(x, y, Color(p.lerp(GOLD, k * cov), p.a))
	var tex := _texture_of(img)
	_cache[key] = tex
	return tex


## Fiamma della flotta tinta da sinistra per `fill` (navi / FILL_STEPS).
static func pennant(color: Color, fill: float) -> Texture2D:
	var step := fill_step(fill)
	var key := "fiamma|%s|%d" % [color.to_html(false), step]
	if _cache.has(key):
		return _cache[key]
	var base := image("fiamma")
	var dyed := _dyed("fiamma_tinta", color)
	if base == null or dyed == null:
		return null
	var img := base.duplicate() as Image
	var x0 := float(_conf("fiamma", "stoffa_da", 0))
	var x1 := float(_conf("fiamma", "stoffa_a", img.get_width()))
	var level := int(round(x0 + (x1 - x0) * float(step) / FILL_STEPS))
	if level > 0:
		img.blend_rect(dyed, Rect2i(0, 0, level, img.get_height()), Vector2i.ZERO)
	var tex := _texture_of(img)
	_cache[key] = tex
	return tex


# ---------- dipinti nelle cornici ----------

## Ritaglia `img` (RGBA) nella forma `shape` ("disco": cerchio o ovale grande quanto l'immagine; "arco": cima tonda) con
## il bordo sfumato: per ogni riga si cancella il fuori e i due pixel di bordo prendono l'alfa della copertura.
static func _shape(img: Image, shape: String) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var clear := Color(0, 0, 0, 0)
	for y in h:
		var half := 0.0
		if shape == "arco":
			var r := float(w) / 2.0
			var dy := r - (float(y) + 0.5)
			half = r if dy <= 0.0 else r * sqrt(maxf(0.0, 1.0 - (dy / r) * (dy / r)))
		else:
			var fy := (float(y) + 0.5) / float(h) * 2.0 - 1.0
			half = float(w) / 2.0 * sqrt(maxf(0.0, 1.0 - fy * fy))
		var left := float(w) / 2.0 - half
		var right := float(w) / 2.0 + half
		var l0 := clampi(floori(left), 0, w)
		var r0 := clampi(ceili(right), 0, w)
		if l0 > 0:
			img.fill_rect(Rect2i(0, y, l0, 1), clear)
		if r0 < w:
			img.fill_rect(Rect2i(r0, y, w - r0, 1), clear)
		if half <= 0.0:
			img.fill_rect(Rect2i(0, y, w, 1), clear)
			continue
		# copertura dei pixel di bordo (anche in verticale vicino a cima e fondo, dove il bordo e' quasi orizzontale)
		for x in [l0, r0 - 1]:
			if x < 0 or x >= w:
				continue
			var cov := clampf(minf(float(x) + 1.0, right) - maxf(float(x), left), 0.0, 1.0)
			var p := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(p.r, p.g, p.b, p.a * cov))
	# righe di cima e fondo (cerchio e ovale): sfumatura verticale sui pixel dove la forma entra per meno di una riga
	if shape != "arco":
		for y in [0, h - 1]:
			for x in w:
				var fx := (float(x) + 0.5) / float(w) * 2.0 - 1.0
				var edge := float(h) / 2.0 * (1.0 - sqrt(maxf(0.0, 1.0 - fx * fx)))   # dove inizia la forma in questa colonna
				var cov := clampf(1.0 - edge, 0.0, 1.0)
				if cov < 1.0:
					var p := img.get_pixel(x, y)
					img.set_pixel(x, y, Color(p.r, p.g, p.b, p.a * cov))


## Ritaglio di `src` (gia' RGBA) della misura `size`: la parte centrale, larga `width_frac`, dal `top_frac` dell'altezza.
static func _crop(src: Image, size: Vector2i, width_frac: float, top_frac: float) -> Image:
	var ratio := float(size.y) / float(size.x)
	var cw := float(src.get_width()) * width_frac
	var ch := minf(cw * ratio, float(src.get_height()) * (1.0 - top_frac))
	cw = ch / ratio
	var x0 := int((src.get_width() - cw) / 2.0)
	var y0 := int(src.get_height() * top_frac)
	var part := src.get_region(Rect2i(x0, y0, maxi(1, int(cw)), maxi(1, int(ch))))
	part.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	return part


## Dipinto ritagliato nella forma e cornice sopra: la cornice copre il bordo della maschera.
static func _framed(key: String, art: Texture2D, frame_name: String, hole: Rect2i, shape: String, width_frac: float, top_frac: float) -> Texture2D:
	if _cache.has(key):
		return _cache[key]
	var frame := image(frame_name)
	var src := _rgba(art)
	if frame == null or src == null:
		return null
	var out := Image.create(frame.get_width(), frame.get_height(), false, Image.FORMAT_RGBA8)
	var face := _crop(src, hole.size, width_frac, top_frac)
	_shape(face, shape)
	out.blend_rect(face, Rect2i(Vector2i.ZERO, hole.size), hole.position)
	out.blend_rect(frame, Rect2i(Vector2i.ZERO, frame.get_size()), Vector2i.ZERO)
	var tex := _texture_of(out)
	_cache[key] = tex
	return tex


static func _key_of(tex: Texture2D) -> String:
	return tex.resource_path if tex.resource_path != "" else str(tex.get_instance_id())


## Ritratto del comandante nella cornice ad arco dello stendardo.
static func framed_portrait(portrait: Texture2D) -> Texture2D:
	if portrait == null:
		return null
	var r: Rect2 = _conf("cornice_ritratto", "apertura", Rect2(37, 49, 253, 431))
	var grow := 0.04
	var hole := Rect2i(int(r.position.x - r.size.x * grow), int(r.position.y - r.size.y * grow * 0.5), int(r.size.x * (1.0 + 2.0 * grow)), int(r.size.y * (1.0 + grow)))
	return _framed("ritratto|" + _key_of(portrait), portrait, "cornice_ritratto", hole, "arco", 0.80, 0.03)


## Dipinto del castello nella cornice di filigrana.
static func castle_disc(painting: Texture2D) -> Texture2D:
	if painting == null:
		return null
	var cx := float(_conf("cornice_castello", "cx", 195.0))
	var cy := float(_conf("cornice_castello", "cy", 173.0))
	var rr := float(_conf("cornice_castello", "raggio", 154.0)) * 1.02
	var hole := Rect2i(int(cx - rr), int(cy - rr), int(rr * 2.0), int(rr * 2.0))
	return _framed("castello|" + _key_of(painting), painting, "cornice_castello", hole, "disco", 0.86, 0.08)


## Ritratto dell'agente nell'ovale dorato.
static func agent_oval(portrait: Texture2D) -> Texture2D:
	if portrait == null:
		return null
	var cx := float(_conf("cornice_agente", "cx", 164.0))
	var cy := float(_conf("cornice_agente", "cy", 273.0))
	var ax := float(_conf("cornice_agente", "semiasse_x", 143.0)) * 1.02
	var ay := float(_conf("cornice_agente", "semiasse_y", 207.0)) * 1.02
	var hole := Rect2i(int(cx - ax), int(cy - ay), int(ax * 2.0), int(ay * 2.0))
	return _framed("agente|" + _key_of(portrait), portrait, "cornice_agente", hole, "disco", 0.82, 0.02)


## Rotte vive (richiesta di Federico del 18/12/2026): il capo dei predoni (data/segnalini/predoni.webp, AI Playground PP04)
## nella cornice ad arco delle bande senza comandante, e la galea dei pirati (pirati.webp, PG01) nella cima di corda delle
## flotte ribelli. Null senza le immagini: si torna allo stendardo e alla carta della nave.
static func raider_portrait() -> Texture2D:
	return texture("predoni")


static func pirate_card() -> Texture2D:
	return texture("pirati")


## Nave dipinta (carta dell'ammiraglia) nella cima di corda.
static func ship_disc(card: Texture2D) -> Texture2D:
	if card == null:
		return null
	var ring := image("cima")
	if ring == null:
		return null
	var w := float(ring.get_width())
	var rin := w / 2.0 * float(_conf("cima", "raggio_interno", 0.905))
	var c := Vector2(w / 2.0, float(ring.get_height()) / 2.0)
	var hole := Rect2i(int(c.x - rin), int(c.y - rin), int(rin * 2.0), int(rin * 2.0))
	return _framed("nave|" + _key_of(card), card, "cima", hole, "disco", 0.92, 0.16)


# ---------- segnalini ----------

static func castle_token(painting: Texture2D, ring: Color, tier: int, port: bool, shield: Texture2D, cloth: Color = Color.WHITE, garrison: float = 0.0) -> Token:
	var t := Token.new()
	t.kind = "castello"
	t.body = castle_disc(painting)
	t.ring_color = ring
	t.color = cloth
	t.flag = banner(cloth, garrison) if garrison > 0.0 else null
	t.tier = tier
	t.port = port
	t.shield = shield
	return t if t.body != null else null


static func army_token(color: Color, fill: float, portrait: Texture2D, shield: Texture2D, men: int, stars: int, moving: bool, king: bool = false) -> Token:
	var t := Token.new()
	t.kind = "armata"
	t.king = king
	t.ring_color = color
	t.body = banner(color, fill)
	t.portrait = framed_portrait(portrait)
	t.shield = shield
	t.color = color
	t.label = format_count(men)
	t.stars = clampi(stars, 0, 10)
	t.moving = moving
	return t if t.body != null else null


static func fleet_token(color: Color, ships: int, card: Texture2D, shield: Texture2D, stars: int, moving: bool, ring: Color = Color(0, 0, 0, 0)) -> Token:
	var t := Token.new()
	t.kind = "flotta"
	t.ring_color = ring if ring.a > 0.0 else color
	t.body = ship_disc(card)
	t.pennant = pennant(color, float(ships) / FILL_STEPS)
	t.shield = shield
	t.color = color
	t.label = Lang.t("%d navi") % ships if ships != 1 else Lang.t("1 nave")
	t.stars = clampi(stars, 0, 10)
	t.moving = moving
	return t if t.body != null and t.pennant != null else null


static func agent_token(color: Color, portrait: Texture2D, type_name: String, shield: Texture2D = null, moving: bool = false, ring: Color = Color(0, 0, 0, 0)) -> Token:
	var t := Token.new()
	t.kind = "agente"
	t.body = agent_oval(portrait)
	t.color = color
	t.ring_color = ring if ring.a > 0.0 else color
	t.shield = shield
	t.moving = moving
	var obj := str(OBJECTS.get(type_name.to_upper(), ""))
	t.emblem = texture("oggetto_" + obj) if obj != "" else null
	return t if t.body != null else null


## Numero di uomini con il punto delle migliaia (1.061), come nella barra.
static func format_count(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## Misura di riferimento del segnalino sullo schermo con la scala delle strutture `scale`.
static func size_of(t: Token, scale: float) -> float:
	match t.kind:
		"castello":
			return CASTLE_SIZE * scale
		"armata":
			return BANNER_SIZE * scale
		"flotta":
			return FLEET_SIZE * scale
	return AGENT_SIZE * scale


# ---------- disegno ----------

static func _aspect(tex: Texture2D) -> float:
	return float(tex.get_height()) / float(maxi(1, tex.get_width()))


## Rettangolo del segnalino sullo schermo con i piedi in `foot` (per il clic e per scartare cio' che e' fuori vista).
static func bounds(t: Token, foot: Vector2, size: float) -> Rect2:
	match t.kind:
		"castello":
			var r := size * 0.62
			var extra := size * 0.85 if t.flag != null else 0.0
			return Rect2(foot + Vector2(-r, -size * 0.27 - r * 1.05 - extra), Vector2(r * 2.0, r * 2.0 + size * 0.2 + extra))
		"armata":
			var ground := foot.y - (size * 0.13 if t.moving else 0.0)
			var bw := size * 0.8 / _aspect(t.body)
			var crown := size * (KING_CROWN_H + 0.08) if t.king else 0.0
			return Rect2(foot.x - bw * 0.6, ground - size * 1.05 - crown, bw * 1.25, foot.y - ground + size * 1.12 + crown)
		"flotta":
			var geo := _fleet_geometry(t, foot, size)
			var top: float = geo["pennant"].position.y
			return Rect2(foot.x - size * 0.52, top, size * 1.15, foot.y - top + size * 0.05)
	var ag := _agent_geometry(t, foot, size)
	var body: Rect2 = ag["body"]
	return Rect2(body.position.x, body.position.y, body.size.x, foot.y - body.position.y)


static func _shadow(ci: CanvasItem, center: Vector2, radii: Vector2, alpha: float) -> void:
	var sh := texture("ombra")
	if sh != null:
		ci.draw_texture_rect(sh, Rect2(center - radii * 1.6, radii * 3.2), false, Color(0.06, 0.03, 0.01, alpha))


static func _ellipse(ci: CanvasItem, center: Vector2, radii: Vector2, color: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 41:
		var a := TAU * float(i) / 40.0
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	ci.draw_polyline(pts, color, width, true)


static func _filled_ellipse(ci: CanvasItem, center: Vector2, radii: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 40:
		var a := TAU * float(i) / 40.0
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	ci.draw_colored_polygon(pts, color)


## Basetta da miniatura nel colore della fazione (segnalini in marcia): piano, spessore scuro, filo d'oro.
static func _base(ci: CanvasItem, center: Vector2, radii: Vector2, color: Color, size: float, alpha: float) -> void:
	var th := radii.y * 0.55
	var lw := maxf(1.0, size * 0.012)
	_shadow(ci, center + Vector2(size * 0.012, th + size * 0.02), radii * 1.05, 0.45 * alpha)
	var side := Color(color.r * 0.45, color.g * 0.45, color.b * 0.45, alpha)
	_filled_ellipse(ci, center + Vector2(0, th), radii, side)
	ci.draw_rect(Rect2(center.x - radii.x, center.y, radii.x * 2.0, th), side)
	_ellipse(ci, center + Vector2(0, th), radii, Color(GOLD_DARK, alpha), lw)
	_filled_ellipse(ci, center, radii, Color(color, alpha))
	_filled_ellipse(ci, center + Vector2(-radii.x * 0.32, -radii.y * 0.38), radii * Vector2(0.5, 0.45), Color(1, 0.96, 0.86, 0.16 * alpha))
	_ellipse(ci, center, radii, Color(GOLD, alpha), lw)


## Targhetta piena (fondo scuro, filo d'oro, cifre chiare) centrata in `center`, alta `h`.
static func _plate(ci: CanvasItem, center: Vector2, h: float, text: String, alpha: float) -> void:
	if text == "" or h < 6.0:
		return
	var font: Font = UiTheme.bold_font()
	var fs := maxi(6, int(round(h * 0.76)))
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := tw + h * 0.95
	var rect := Rect2(center - Vector2(w, h) * 0.5, Vector2(w, h))
	var sb := _plate_box
	sb.bg_color = Color(PLATE_FILL, alpha)
	sb.border_color = Color(GOLD_LINE, alpha)
	sb.set_border_width_all(maxi(1, int(round(h * 0.09))))
	sb.set_corner_radius_all(int(h * 0.32))
	sb.anti_aliasing = true
	ci.draw_style_box(sb, rect)
	var asc := font.get_ascent(fs)
	var desc := font.get_descent(fs)
	ci.draw_string(font, Vector2(rect.position.x, center.y + (asc - desc) * 0.5), text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(PLATE_TEXT, alpha))


static func _star_points(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + float(i) * PI / 5.0
		var rr := r if i % 2 == 0 else r * 0.45
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	return pts


## Colonna verticale di stelle (fino a 10) su un nastro scuro con il filo d'oro; `pos` = angolo in alto a sinistra.
static func _stars(ci: CanvasItem, pos: Vector2, n: int, star: float, alpha: float) -> void:
	if n <= 0 or star < 2.0:
		return
	var gap := star * 1.02
	var w := star * 1.45
	var h := gap * n + star * 0.5
	var sb := _plate_box
	sb.bg_color = Color(PLATE_FILL, alpha)
	sb.border_color = Color(GOLD_LINE, alpha)
	sb.set_border_width_all(maxi(1, int(round(star * 0.1))))
	sb.set_corner_radius_all(int(w / 2.0))
	sb.anti_aliasing = true
	ci.draw_style_box(sb, Rect2(pos, Vector2(w, h)))
	for i in n:
		var c := pos + Vector2(w / 2.0, star * 0.25 + gap * (float(i) + 0.5) + star * 0.025)
		var pts := _star_points(c, star * 0.46)
		ci.draw_colored_polygon(pts, Color(STAR_FILL, alpha))
		pts.append(pts[0])
		ci.draw_polyline(pts, Color(STAR_EDGE, alpha), maxf(1.0, star * 0.06), true)


static func _stars_size(n: int, star: float) -> Vector2:
	return Vector2(star * 1.45, star * 1.02 * n + star * 0.5)


## Asta d'ottone verticale da `top` a `bottom`, larga `w`.
static func _pole(ci: CanvasItem, x: float, top: float, bottom: float, w: float, alpha: float) -> void:
	var w2 := maxf(1.5, w)
	ci.draw_rect(Rect2(x - w2 / 2.0, top, w2, bottom - top), Color(GOLD_DARK, alpha))
	ci.draw_rect(Rect2(x - w2 / 2.0 + w2 * 0.2, top, w2 * 0.4, bottom - top), Color(GOLD_LIGHT.lerp(GOLD, 0.4), alpha))


static func _fit(tex: Texture2D, w: float) -> Vector2:
	return Vector2(w, w * _aspect(tex))


## Disegna il segnalino `t` su `ci` con i piedi in `foot` e misura di riferimento `size`. Restituisce il punto piu' alto
## (per il distintivo delle crociate).
static func draw(ci: CanvasItem, t: Token, foot: Vector2, size: float, selected: bool, alpha: float = 1.0) -> Vector2:
	var mod := Color(1, 1, 1, alpha)
	match t.kind:
		"castello":
			return _draw_castle(ci, t, foot, size, mod)
		"armata":
			return _draw_army(ci, t, foot, size, selected, mod)
		"flotta":
			return _draw_fleet(ci, t, foot, size, selected, mod)
	return _draw_agent(ci, t, foot, size, selected, mod)


static func _draw_castle(ci: CanvasItem, t: Token, anchor: Vector2, d: float, mod: Color) -> Vector2:
	var r_in := d * 0.44
	var c := anchor - Vector2(0.0, r_in * 0.62)
	var frame := image("cornice_castello")
	var k := r_in / float(_conf("cornice_castello", "raggio", 154.0))
	var fc := Vector2(float(_conf("cornice_castello", "cx", 195.0)), float(_conf("cornice_castello", "cy", 173.0))) * k
	var fsize := Vector2(frame.get_width(), frame.get_height()) * k
	_shadow(ci, c + Vector2(d * 0.02, d * 0.035), Vector2(r_in, r_in) * 1.05, 0.5 * mod.a)
	ci.draw_texture_rect(t.body, Rect2(c - fc, fsize), false, mod)
	var en := maxf(1.0, d * 0.016)
	ci.draw_arc(c, r_in + en * 0.4, 0.0, TAU, 64, Color(t.ring_color, mod.a), en, true)
	var r_band := r_in * 1.125
	if t.flag != null:
		_castle_flag(ci, t, c, r_band, d, mod)
	var pearl := texture("perla")
	var n := clampi(t.tier + 1, 1, 5)
	for i in n:
		var ang := deg_to_rad(-90.0 + (float(i) - float(n - 1) / 2.0) * 12.5)
		var p := c + Vector2(cos(ang), sin(ang)) * (r_band + d * 0.012)
		var rp := d * 0.042
		ci.draw_texture_rect(pearl, Rect2(p - Vector2(rp, rp), Vector2(rp, rp) * 2.0), false, mod)
	if t.port:
		var rb := d * 0.155
		var bc := c + Vector2(r_band * 0.80, -r_band * 0.74)
		_shadow(ci, bc + Vector2(d * 0.008, d * 0.012), Vector2(rb, rb), 0.45 * mod.a)
		ci.draw_texture_rect(texture("porto"), Rect2(bc - Vector2(rb, rb), Vector2(rb, rb) * 2.0), false, mod)
	if t.shield != null:
		var sz := _fit(t.shield, d * 0.34)
		var top := c.y + r_band - sz.y * 0.42
		_shadow(ci, Vector2(c.x, top + sz.y * 0.55), sz * 0.45, 0.4 * mod.a)
		ci.draw_texture_rect(t.shield, Rect2(Vector2(c.x - sz.x / 2.0, top), sz), false, mod)
	return c - Vector2(0.0, r_band + d * 0.06)


## Stendardo (stile delle armate, tinto per la guarnigione) sull'asta sopra il sigillo di un castello con armate dentro.
static func _castle_flag(ci: CanvasItem, t: Token, c: Vector2, r_band: float, d: float, mod: Color) -> void:
	var fh := d * 0.62
	var fw := fh / _aspect(t.flag)
	var top := c.y - r_band - d * 0.06 - fh * 1.18
	var pw := maxf(1.5, d * 0.022)
	_pole(ci, c.x, top, c.y - r_band + d * 0.02, pw, mod.a)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(c.x - pw * 1.3, top + 1.0), Vector2(c.x + pw * 1.3, top + 1.0), Vector2(c.x, top - d * 0.06)]), Color(GOLD, mod.a))
	var rect := Rect2(c.x - fw / 2.0, top + fh * 0.04, fw, fh)
	_shadow(ci, rect.get_center() + Vector2(d * 0.02, d * 0.02), rect.size * 0.5, 0.35 * mod.a)
	ci.draw_texture_rect(t.flag, rect, false, mod)
	if t.shield != null:
		var sz := _fit(t.shield, fw * 0.5)
		ci.draw_texture_rect(t.shield, Rect2(Vector2(c.x - sz.x / 2.0, rect.position.y + fh * 0.2), sz), false, mod)


static func _draw_army(ci: CanvasItem, t: Token, foot: Vector2, h: float, selected: bool, mod: Color) -> Vector2:
	var ground := foot.y - (h * 0.13 if t.moving else 0.0)
	var bh := h * 0.80
	var bw := bh / _aspect(t.body)
	var by := ground - h * 0.98
	var x := foot.x
	var ew := Vector2(h * 0.20, h * 0.045)
	if t.moving:
		_base(ci, Vector2(x, foot.y - h * 0.02), Vector2(h * 0.26, h * 0.065), t.color, h, mod.a)
	else:
		_shadow(ci, Vector2(x, ground), ew, 0.55 * mod.a)
	if selected:
		var c := Vector2(x, foot.y)
		_ellipse(ci, c, Vector2(h * 0.32, h * 0.085) if t.moving else ew * 1.3, Color(SELECTED, 0.95 * mod.a), maxf(2.0, h * 0.014))
	_pole(ci, x, by, foot.y, h * 0.022, mod.a)
	var pw := maxf(1.5, h * 0.022)
	var tip := PackedVector2Array([Vector2(x - pw * 1.2, by + 2.0), Vector2(x + pw * 1.2, by + 2.0), Vector2(x, by - h * 0.06)])
	ci.draw_colored_polygon(tip, Color(GOLD, mod.a))
	_shadow(ci, Vector2(x + h * 0.035, by + bh * 0.55), Vector2(bw * 0.5, bh * 0.5), 0.35 * mod.a)
	ci.draw_texture_rect(t.body, Rect2(x - bw / 2.0, by, bw, bh), false, mod)
	var clo_top := by + bh * 0.13
	var clo_w := bw * 0.62
	var st_w := clo_w * 0.8
	var st_y := clo_top + bh * 0.08
	if t.portrait != null and h >= PORTRAIT_MIN_HEIGHT:
		var fp := _fit(t.portrait, clo_w * 0.86)
		ci.draw_texture_rect(t.portrait, Rect2(Vector2(x - fp.x / 2.0, clo_top), fp), false, mod)
		st_w = clo_w * 0.44
		st_y = clo_top + fp.y * 0.90
	if t.shield != null:
		var sz := _fit(t.shield, st_w)
		ci.draw_texture_rect(t.shield, Rect2(Vector2(x - sz.x / 2.0, st_y), sz), false, mod)
	if t.stars > 0:
		var star := h * 0.052
		var col := _stars_size(t.stars, star)
		_stars(ci, Vector2(x - bw / 2.0 + bw * 0.93 - col.x * 0.5, by + bh * 0.10), t.stars, star, mod.a)
	_plate(ci, Vector2(x, ground - h * 0.12), h * 0.17, t.label, mod.a)
	if t.king:
		return _king_crown(ci, x, by, bw, h, mod)
	return Vector2(x, by - h * 0.06)


## Corona del re (Federico, 12/12/2026: «il segnalino del re va reso piu' riconoscibile»): la corona dipinta di
## data/segnalini/corona.webp (corona d'oro coi gigli scelta da Federico, AI Playground media/corona/c1.png ritagliata dal
## fondo scuro) sopra lo stendardo, oltre la punta dell'asta e senza
## sovrapporsi alla stoffa (Federico: «sopra la parte alta dello stendardo, non sovrapposto»), con un'ombra morbida. Restituisce il punto sopra la corona (distintivi delle crociate).
const KING_CROWN_H := 0.26   ## altezza della corona in frazioni dell'altezza del segnalino
static func _king_crown(ci: CanvasItem, x: float, by: float, bw: float, h: float, mod: Color) -> Vector2:
	var tex := texture("corona")
	if tex == null:
		return Vector2(x, by - h * 0.06)
	var ch := h * KING_CROWN_H
	var cw := minf(ch / _aspect(tex), bw * 1.05)
	ch = cw * _aspect(tex)
	var rect := Rect2(x - cw / 2.0, by - h * 0.075 - ch, cw, ch)   # sopra la punta dell'asta, staccata dallo stendardo
	_shadow(ci, rect.get_center() + Vector2(h * 0.012, h * 0.02), rect.size * 0.48, 0.45 * mod.a)
	ci.draw_texture_rect(tex, rect, false, mod)
	return Vector2(x, rect.position.y - h * 0.01)


static func _fleet_geometry(t: Token, foot: Vector2, s: float) -> Dictionary:
	var ring := image("cima")
	var rw := s * 0.92
	var r_ring := rw / 2.0
	var ah := s * 0.39
	var ph := s * 0.17 * 1.5
	var below := (s * 0.16 if t.moving else s * 0.02) + (ph + s * 0.07 if t.label != "" else s * 0.02)
	var a_bot := foot.y - below
	var cy := a_bot - ah * 0.75 - r_ring
	var c := Vector2(foot.x, cy)
	var body := Rect2(c - Vector2(rw, rw * float(ring.get_height()) / float(ring.get_width())) / 2.0, Vector2(rw, rw * float(ring.get_height()) / float(ring.get_width())))
	var pen := _fit(t.pennant, s * 1.15)
	var pole_x := float(_conf("fiamma", "asta_x", 14.0)) * pen.x / float(t.pennant.get_width())
	var ring_top := cy - r_ring
	var pen_rect := Rect2(Vector2(c.x - pole_x, ring_top - s * 0.10 - pen.y), pen)
	return {"c": c, "r_ring": r_ring, "body": body, "pennant": pen_rect, "a_bot": a_bot, "ah": ah, "ph": ph}


static func _draw_fleet(ci: CanvasItem, t: Token, foot: Vector2, s: float, selected: bool, mod: Color) -> Vector2:
	var g := _fleet_geometry(t, foot, s)
	var c: Vector2 = g["c"]
	var r_ring: float = g["r_ring"]
	var pen: Rect2 = g["pennant"]
	var a_bot: float = g["a_bot"]
	var ah: float = g["ah"]
	if t.moving:
		_base(ci, Vector2(c.x, foot.y - s * 0.05), Vector2(s * 0.36, s * 0.09), t.color, s, mod.a)
	else:
		_shadow(ci, Vector2(c.x, foot.y - s * 0.02), Vector2(s * 0.4, s * 0.07), 0.45 * mod.a)
	if selected:
		_ellipse(ci, Vector2(c.x, foot.y - s * 0.02), Vector2(s * 0.55, s * 0.14), Color(SELECTED, 0.95 * mod.a), maxf(2.0, s * 0.02))
	var ring_top := c.y - r_ring
	_pole(ci, c.x, pen.position.y + pen.size.y - 2.0, ring_top + s * 0.03, s * 0.026, mod.a)
	ci.draw_texture_rect(t.pennant, pen, false, mod)
	_shadow(ci, c + Vector2(s * 0.03, s * 0.03), Vector2(r_ring, r_ring), 0.5 * mod.a)
	ci.draw_texture_rect(t.body, g["body"], false, mod)
	var en := maxf(1.0, s * 0.016)
	var rin := r_ring * float(_conf("cima", "raggio_interno", 0.905))
	ci.draw_arc(c, rin + en * 0.4, 0.0, TAU, 64, Color(t.ring_color, mod.a), en, true)
	var anchor_tex := texture("ancora")
	var asz := Vector2(ah / _aspect(anchor_tex), ah)
	var atop := a_bot - ah
	_shadow(ci, Vector2(c.x + s * 0.01, atop + ah * 0.55), asz * 0.5, 0.4 * mod.a)
	ci.draw_texture_rect(anchor_tex, Rect2(Vector2(c.x - asz.x / 2.0, atop), asz), false, mod)
	if t.shield != null:
		var sz := _fit(t.shield, s * 0.19)
		ci.draw_texture_rect(t.shield, Rect2(Vector2(c.x - sz.x / 2.0, atop + ah * 0.36), sz), false, mod)
	if t.stars > 0:
		var star := s * 0.07
		var col := _stars_size(t.stars, star)
		_stars(ci, Vector2(c.x + r_ring - col.x * 0.35, c.y - col.y / 2.0), t.stars, star, mod.a)
	if t.label != "":
		var ph: float = g["ph"]
		_plate(ci, Vector2(c.x, a_bot + s * 0.07 + ph / 2.0), ph, t.label, mod.a)
	return Vector2(c.x, pen.position.y)


static func _agent_geometry(t: Token, foot: Vector2, s: float) -> Dictionary:
	var frame := image("cornice_agente")
	var k := s * 0.42 / float(_conf("cornice_agente", "semiasse_x", 143.0))
	var ay := float(_conf("cornice_agente", "semiasse_y", 207.0)) * k
	var em := Vector2.ZERO
	if t.emblem != null:
		var kk := minf(s * 1.05 / float(t.emblem.get_width()), s * 0.52 / float(t.emblem.get_height()))
		em = Vector2(t.emblem.get_width(), t.emblem.get_height()) * kk
	var sh := _fit(t.shield, s * 0.34) if t.shield != null else Vector2.ZERO
	# dal basso: basetta (in marcia), stemma, oggetto, ovale
	var ground := foot.y - (s * 0.22 if t.moving else 0.0)
	var shield_top := ground - sh.y
	var em_bottom := shield_top + sh.y * 0.28 if t.shield != null else ground
	var em_top := em_bottom - em.y
	var cy := em_top - ay * 1.08 + em.y * 0.45
	var fc := Vector2(float(_conf("cornice_agente", "cx", 164.0)), float(_conf("cornice_agente", "cy", 273.0))) * k
	var c := Vector2(foot.x, cy)
	return {"c": c, "k": k, "ay": ay, "em": em, "em_top": em_top, "sh": sh, "shield_top": shield_top, "ground": ground,
		"body": Rect2(c - fc, Vector2(frame.get_width(), frame.get_height()) * k)}


static func _draw_agent(ci: CanvasItem, t: Token, foot: Vector2, s: float, selected: bool, mod: Color) -> Vector2:
	var g := _agent_geometry(t, foot, s)
	var c: Vector2 = g["c"]
	var ay: float = g["ay"]
	var em: Vector2 = g["em"]
	var ax := s * 0.42
	if t.moving:
		_base(ci, Vector2(c.x, foot.y - s * 0.06), Vector2(s * 0.38, s * 0.095), t.color, s, mod.a)
	_shadow(ci, c + Vector2(s * 0.03, s * 0.04), Vector2(ax, ay), 0.5 * mod.a)
	if selected:
		_ellipse(ci, c, Vector2(ax, ay) * 1.22, Color(SELECTED, 0.95 * mod.a), maxf(2.0, s * 0.03))
	ci.draw_texture_rect(t.body, g["body"], false, mod)
	_ellipse(ci, c, Vector2(ax, ay), Color(t.ring_color, mod.a), maxf(1.0, s * 0.018))
	if t.emblem != null:
		var top: float = g["em_top"]
		_shadow(ci, Vector2(c.x, top + em.y * 0.6), em * 0.45, 0.45 * mod.a)
		ci.draw_texture_rect(t.emblem, Rect2(Vector2(c.x - em.x / 2.0, top), em), false, mod)
	if t.shield != null:
		var sh: Vector2 = g["sh"]
		var st: float = g["shield_top"]
		_shadow(ci, Vector2(c.x, st + sh.y * 0.55), sh * 0.45, 0.4 * mod.a)
		ci.draw_texture_rect(t.shield, Rect2(Vector2(c.x - sh.x / 2.0, st), sh), false, mod)
	return Vector2(c.x, c.y - ay * 1.2)
