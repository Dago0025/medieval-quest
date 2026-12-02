extends RefCounted
## Castelli visti dall'alto per l'assalto (ADR-177): ogni stile dei castelli ha i due disegni con le misure e l'immagine,
## la scelta segue stile e grado, il campo segue il clima.


func test_ogni_stile_ha_due_disegni_con_misure_e_immagine(t: TestContext) -> void:
	SiegeCastleArt.reset()
	var cfg := ConfigFile.new()
	t.assert_eq(cfg.load(CastleStyle.FILE), OK, "castelli_cultura.cfg")
	var styles := [SiegeCastleArt.COMMON, CastleStyle.AUROR_STYLE]
	for k in cfg.get_section_keys("fazioni"):
		var s := str(cfg.get_value("fazioni", k, "")).strip_edges().to_lower()
		if s != "" and not styles.has(s):
			styles.append(s)
	for s in styles:
		for size in ["piccolo", "grande"]:
			var key := "%s_%s" % [s, size]
			t.assert_true(SiegeCastleArt.has_key(key), "misure di " + key)
			t.assert_true(ResourceLoader.exists(SiegeCastleArt.IMG_DIR + key + ".webp"), "immagine di " + key)
			var e := SiegeCastleArt.entry(key)
			t.assert_true(float(e["taglio"]) < float(e["riserva"]) and float(e["riserva"]) < float(e["seconda"]) and float(e["seconda"]) < float(e["mura"]),
				"ordine dall'alto: taglio, riserva, seconda linea, mura in " + key)


func test_scelta_del_disegno_e_del_campo(t: TestContext) -> void:
	SiegeCastleArt.reset()
	t.assert_eq(SiegeCastleArt.key_for("", 0), "comune_piccolo", "forte comune")
	t.assert_eq(SiegeCastleArt.key_for("", 2), "comune_grande", "castello comune")
	t.assert_eq(SiegeCastleArt.key_for("japanese", 1), "japanese_piccolo", "mastio giapponese")
	t.assert_eq(SiegeCastleArt.key_for("japanese", 4), "japanese_grande", "fortezza giapponese")
	t.assert_eq(SiegeCastleArt.key_for("sconosciuto", 3), "comune_grande", "stile senza disegno: quello comune")
	t.assert_eq(SiegeCastleArt.field_for_climate("LUSH"), "campo_rigoglioso")
	t.assert_eq(SiegeCastleArt.field_for_climate("ROCK_DESERT"), "campo_roccioso")
	t.assert_eq(SiegeCastleArt.field_for_climate("SAND_DESERT"), "campo_sabbia")
	t.assert_eq(SiegeCastleArt.field_for_climate("ARID"), "campo_d")
	t.assert_eq(SiegeCastleArt.field_for_climate("?"), "campo_t")
	for name in SiegeCastleArt.FIELDS.values():
		t.assert_true(ResourceLoader.exists("res://assets/ui/tavola/%s.webp" % name), "campo " + str(name))
