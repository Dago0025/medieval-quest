extends RefCounted
## Suoni degli avvisi illustrati (10/12/2026): ogni tema ha la sua voce in [avvisi] di data/ui/audio.cfg, la fanfara resta
## solo dove serve e per gli avvisi senza voce.


func test_ogni_tema_ha_un_suono(t: TestContext) -> void:
	var cfg := ConfigFile.new()
	t.assert_eq(cfg.load(GameAudio.TABLE), OK)
	var temi: Array = CampaignUiAlerts.THEMES.duplicate()
	temi.append_array(["crociata", "jihad", "evento_storico", "luogo_leggendario"])
	for tema in temi:
		t.assert_true(cfg.has_section_key("avvisi", tema), "manca il suono dell'avviso " + str(tema))
		var key := GameAudio.alert_key(str(tema), "fallback")
		t.assert_true(key != "fallback" and cfg.has_section_key("suoni", key), "voce di [suoni] per " + str(tema))
	for section in ["avvisi", "avvisi_islamici"]:
		for tema in cfg.get_section_keys(section):
			t.assert_true(cfg.has_section_key("suoni", str(cfg.get_value(section, tema))), section + "/" + tema + " senza voce in [suoni]")


func test_fanfara_non_per_tutti(t: TestContext) -> void:
	var fanfare := 0
	for tema in CampaignUiAlerts.THEMES:
		if GameAudio.alert_key(tema, "x").begins_with("evento_"):
			fanfare += 1
	t.assert_true(fanfare <= 4, "la fanfara suona per %d temi" % fanfare)
	t.assert_eq(GameAudio.alert_key("", "evento_cristiano"), "evento_cristiano", "senza tema la fanfara")
	t.assert_eq(GameAudio.alert_key("tema_inesistente", "evento_islamico"), "evento_islamico")


func test_niente_campane_per_l_islam(t: TestContext) -> void:
	for tema in ["matrimonio", "nascita", "morte", "peste"]:
		t.assert_true(not GameAudio.alert_key(tema, "x", true).begins_with("campan"), tema + ": niente campane per l'Islam")


func test_tema_sonoro_delle_finestre(t: TestContext) -> void:
	t.assert_eq(CampaignUiAlerts.sound_theme({"tema": "terremoto"}), "terremoto")
	t.assert_eq(CampaignUiAlerts.sound_theme({"luogo_leggendario": "camelot", "tema": "guerra"}), "luogo_leggendario")
	t.assert_eq(CampaignUiAlerts.sound_theme({"chiave": "crociata"}), "crociata")
	t.assert_eq(CampaignUiAlerts.sound_theme({"indice": 12}), "evento_storico")
	t.assert_eq(CampaignUiAlerts.sound_theme({"indice": -1}), "")
	t.assert_eq(CampaignUiAlerts.sound_theme({}), "")
