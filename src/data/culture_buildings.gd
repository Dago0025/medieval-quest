class_name CultureBuildings
extends RefCounted
## Edifici per cultura delle fazioni del mondo (richiesta di Federico del 28/11/2026, data/edifici_culture.cfg, specifica
## specifiche/edifici_culture.md): stile delle icone (cartella di BuildingArt) e famiglie o livelli che lo stile non
## costruisce. Le esclusioni finiscono in BuildingType.Level.excluded, quindi valgono ovunque si usi allows_faction
## (giocatore, IA, coda di costruzione).

const FILE := "res://data/edifici_culture.cfg"

static var _cfg: ConfigFile = null


static func _ensure() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		if FileAccess.file_exists(FILE) and _cfg.load(FILE) != OK:
			push_warning("Edifici per cultura non leggibili: %s" % FILE)
	return _cfg


static func reset() -> void:
	_cfg = null


## Cartella dello stile degli edifici della fazione ("japanese", "mongol"...), "" se non ne ha uno.
static func style_of(faction_id: String) -> String:
	return str(_ensure().get_value("fazioni", faction_id.strip_edges().to_upper(), "")).strip_edges().to_lower()


## Tutti gli stili, senza doppioni (per BuildingArt: cartelle da non usare mai come ripiego).
static func styles() -> PackedStringArray:
	var out := PackedStringArray()
	var c := _ensure()
	if c.has_section("fazioni"):
		for k in c.get_section_keys("fazioni"):
			var s := style_of(k)
			if s != "" and not out.has(s):
				out.append(s)
	return out


## Famiglie escluse per la fazione (stile + eccezioni della fazione), in maiuscolo.
static func excluded_families(faction_id: String) -> PackedStringArray:
	var fid := faction_id.strip_edges().to_upper()
	var out := PackedStringArray()
	var style := style_of(fid)
	var lists := []
	if style != "":
		lists.append(_ensure().get_value("esclusi", style, []))
	lists.append(_ensure().get_value("esclusi_fazione", fid, []))
	for l in lists:
		for f in l:
			var k := str(f).strip_edges().to_upper()
			if k != "" and not out.has(k):
				out.append(k)
	return out


## Livello massimo della famiglia per la fazione, 0 = nessun limite.
static func max_level(faction_id: String, family_id: String) -> int:
	var style := style_of(faction_id)
	if style == "":
		return 0
	var d = _ensure().get_value("livelli_max", style, {})
	if not (d is Dictionary):
		return 0
	return int((d as Dictionary).get(family_id.strip_edges().to_upper(), 0))


## Scrive le esclusioni nei livelli della tabella per tutte le fazioni del file.
static func apply(table: BuildingProdLoader.BuildingTable) -> void:
	if table == null or not _ensure().has_section("fazioni"):
		return
	for k in _ensure().get_section_keys("fazioni"):
		var fid := str(k).strip_edges().to_upper()
		var excluded := excluded_families(fid)
		for fam in table.families:
			var cap := max_level(fid, fam.id)
			for lv in fam.levels:
				if (excluded.has(fam.id) or (cap > 0 and lv.level > cap)) and not lv.excluded.has(fid):
					lv.excluded.append(fid)
