extends SceneTree
## Rotte commerciali sulla partita reale del mondo (13/12/2026): transito per rotta e per fazione all'inizio, confrontato
## con il commercio marittimo e il reddito totale. Uso: godot --headless --script res://tests/bench/bench_rotte.gd [-- auror=si]

func _initialize() -> void:
	var auror := "auror=si" in OS.get_cmdline_user_args()
	Scenario.set_auror(auror)
	var data := Scenario.load_startpos()
	var units := Scenario.load_units(GameFiles.prod_file(data.unit_prod_file))
	var buildings := Scenario.load_buildings(GameFiles.prod_file(data.building_prod_file))
	var rules := Rules.load_file()
	Scenario.apply_rules(rules)
	var s := GameSetup.new_game(data, units, buildings, rules, 1)
	print("anno ", s.year, " rotte valide ", TradeRoutes.routes_of(s).size(), " errori ", rules.routes.errors)
	for rt in TradeRoutes.routes_of(s):
		var owners := PackedStringArray()
		var tot := 0
		for reg in rt.regions:
			var p := s.province(reg)
			owners.append("%s(%s,%d)" % [reg.trim_prefix("ID_"), p.owner.trim_prefix("FN_"), p.level_of("MERCHANT")])
			tot += TradeRoutes.transit_of(s, p)
		print("%-16s aperta=%s valore=%.0f transito=%d raggiunte=%s\n   %s" % [rt.id, TradeRoutes.is_open(s, rt), TradeRoutes.value_of(s, rt), tot, TradeRoutes.reached(s, rt), " ".join(owners)])
	var rows := []
	for f in s.factions:
		var inc := 0
		var sea := 0
		var land := 0
		for p in s.provinces_of(f.id):
			var r := Economy.province_income(s, p)
			inc += int(r["totale"])
			sea += int(r.get("commercio_marittimo", 0))
			land += int(r.get("commercio_terrestre", 0))
		if land > 0:
			rows.append("%-20s reddito %6d  mare %5d  terra %5d" % [f.id, inc, sea, land])
	for r in rows:
		print(r)
	print("contatti ", s.continent_contacts, " rotte aperte ", s.trade_routes_opened)
	quit(0)
