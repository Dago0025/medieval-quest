extends RefCounted
## Edifici per cultura delle fazioni del mondo (richiesta di Federico del 28/11/2026, data/edifici_culture.cfg): stile delle
## icone per popolo e famiglie tolte (niente taverne e bordelli nelle Americhe, niente fonderia ai Mongoli...).

const STYLES := ["japanese", "chinese", "indian", "khmer", "mongol", "aztec", "inca", "mississippian", "kanem"]
const ICONS := "res://assets/rifatti/campmap/review_panel/buildings/"


func test_stile_per_fazione(t: TestContext) -> void:
	CultureBuildings.reset()
	t.assert_eq(CultureBuildings.style_of("FN_JAPANESE"), "japanese")
	t.assert_eq(CultureBuildings.style_of("FN_KOREANS"), "chinese", "Coreani come i Cinesi")
	t.assert_eq(CultureBuildings.style_of("FN_MAYA"), "aztec", "Maya in stile azteco (decisione 4)")
	t.assert_eq(CultureBuildings.style_of("FN_ZIMBABWE"), "kanem", "Zimbabwe come il Kanem (decisione 3)")
	t.assert_eq(CultureBuildings.style_of("FN_PUEBLO"), "mississippian")
	t.assert_eq(CultureBuildings.style_of("fn_mongols"), "mongol", "stile nomade (decisione 2), id senza distinzione di maiuscole")
	t.assert_eq(CultureBuildings.style_of("FN_ENGLISH"), "", "le fazioni europee non cambiano")
	for s in STYLES:
		t.assert_true(CultureBuildings.styles().has(s), "stile %s nel file" % s)


func test_famiglie_tolte(t: TestContext) -> void:
	for fid in ["FN_AZTECS", "FN_MAYA", "FN_INCA", "FN_MISSISSIPPIANS", "FN_PUEBLO"]:
		var ex := CultureBuildings.excluded_families(fid)
		for fam in ["TAVERN", "BROTHEL"]:
			t.assert_true(ex.has(fam), "%s senza %s (decisione 1: nessun sostituto)" % [fid, fam])
	t.assert_true(CultureBuildings.excluded_families("FN_MONGOLS").has("FOUNDRY"))
	t.assert_true(CultureBuildings.excluded_families("FN_GHANA").has("FOUNDRY"), "eccezione della fazione")
	t.assert_true(CultureBuildings.excluded_families("FN_GHANA").has("SIEGE_ENGINEER"), "piu' quelle dello stile")
	t.assert_false(CultureBuildings.excluded_families("FN_KANEM").has("FOUNDRY"), "il Kanem tiene la fonderia")
	t.assert_true(CultureBuildings.excluded_families("FN_ENGLISH").is_empty())
	t.assert_eq(CultureBuildings.max_level("FN_KHMER", "FOUNDRY"), 2)
	t.assert_eq(CultureBuildings.max_level("FN_KHMER", "ARMOURER"), 0, "0 = nessun limite")
	t.assert_eq(CultureBuildings.max_level("FN_ENGLISH", "SHIPYARD"), 0)


func test_esclusioni_nei_livelli(t: TestContext) -> void:
	var table := BuildingProdLoader.BuildingTable.new()
	var brothel := BuildingType.new("BROTHEL")
	var foundry := BuildingType.new("FOUNDRY")
	for fam in [brothel, foundry]:
		for n in 3:
			var lv := BuildingType.Level.new()
			lv.level = n + 1
			fam.levels.append(lv)
		table.families.append(fam)
	CultureBuildings.apply(table)
	CultureBuildings.apply(table)   # idempotente: nessun doppione
	t.assert_false(brothel.levels[0].allows_faction("FN_AZTECS"))
	t.assert_true(brothel.levels[0].allows_faction("FN_ENGLISH"), "aperto a tutti gli altri")
	t.assert_true(brothel.levels[0].allows_faction("FN_JAPANESE"))
	t.assert_true(foundry.levels[1].allows_faction("FN_KHMER"), "fonderia khmer fino al livello 2")
	t.assert_false(foundry.levels[2].allows_faction("FN_KHMER"), "livello 3 tolto")
	t.assert_false(foundry.levels[0].allows_faction("FN_MONGOLS"))
	t.assert_eq(Array(brothel.levels[0].excluded).count("FN_AZTECS"), 1)


func test_icone_degli_stili(t: TestContext) -> void:
	for s in STYLES:
		var d := DirAccess.open(ICONS + s)
		t.assert_true(d != null, "cartella delle icone %s" % s)
		if d == null:
			continue
		var n := 0
		for f in d.get_files():
			if f.ends_with(".webp"):
				n += 1
		t.assert_true(n >= 60, "icone %s: %d" % [s, n])
	BuildingArt.reset()
	var p := BuildingArt.icon_path("Armourers Workshop", "ARMOURER", "CATHOLIC", "japanese")
	t.assert_true(p.to_lower().contains("/japanese/"), "stile giapponese prima della religione: %s" % p)
	var plain := BuildingArt.icon_path("Armourers Workshop", "ARMOURER", "CATHOLIC")
	for s in STYLES:
		t.assert_false(plain.to_lower().contains("/%s/" % s), "senza stile non si pesca da %s: %s" % [s, plain])


## Arabi e Turchi (29/11/2026): castelli e edifici propri al posto di quelli in comune con gli Europei.
func test_arabi_e_turchi(t: TestContext) -> void:
	CultureBuildings.reset()
	CastleStyle.reset()
	for fid in ["FN_EGYPTIAN", "FN_ALMOHAD"]:
		t.assert_eq(CultureBuildings.style_of(fid), "arab", "%s: edifici arabi" % fid)
		t.assert_eq(CastleStyle.style_of(fid), "arab", "%s: castelli arabi" % fid)
		t.assert_true(CultureBuildings.excluded_families(fid).is_empty(), "%s: nessuna famiglia tolta" % fid)
	for fid in ["FN_TURKISH", "FN_KARAKHANIDS"]:
		t.assert_eq(CultureBuildings.style_of(fid), "turkic", "%s: edifici turchi" % fid)
		t.assert_eq(CastleStyle.style_of(fid), "turkic", "%s: castelli turchi" % fid)
	for s in ["arab", "turkic"]:
		var d := DirAccess.open(ICONS + s)
		t.assert_true(d != null, "cartella delle icone %s" % s)
		for tier in ["fort", "keep", "castle", "fortress", "citadel"]:
			t.assert_true(FileAccess.file_exists("res://assets/rifatti/campmap/review_panel/buildings/%s/%s.webp" % [s, tier]), "icona del castello %s %s" % [s, tier])
			t.assert_true(FileAccess.file_exists("res://assets/rifatti/campmap/pieces/buildings/%s/%s.webp" % [s, tier]), "pedina del castello %s %s" % [s, tier])
	BuildingArt.reset()
	var workshop := BuildingArt.icon_path("Armourers Workshop", "ARMOURER", "MUSLIM", "arab")
	t.assert_true(workshop.to_lower().contains("/arab/"), "bottega araba al posto di quella europea: %s" % workshop)
	var merchant := BuildingArt.icon_path("Merchant", "MERCHANT", "MUSLIM", "arab")
	t.assert_true(merchant.to_lower().contains("/muslim/"), "gli Arabi tengono il mercante musulmano dell'originale: %s" % merchant)
	var turkish := BuildingArt.icon_path("Merchant", "MERCHANT", "MUSLIM", "turkic")
	t.assert_true(turkish.to_lower().contains("/turkic/"), "i Turchi hanno il mercante selgiuchide: %s" % turkish)
