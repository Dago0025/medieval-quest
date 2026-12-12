class_name ClaudeBrief
extends RefCounted
## Riassunto della situazione di una fazione per Claude (ADR-202, prototipo) e scelta delle fazioni da affidargli. Legge lo
## stato con gli stessi strumenti dell'IA del gioco (`AiContext`, `AiPlan`, `AiThreat`, `AiCampaign.need_for`) e non lo
## modifica. Vede quello che vede l'IA del gioco (ADR-017: l'IA non e' limitata dalla nebbia, PROVVISORIO).


## Fazioni da far guidare a Claude quest'anno: vive, non del giocatore, non ribelli ne' Papato, senza direttive ancora valide
## per meno di `every_years` anni; prima le confinanti col giocatore (piu' confini in comune prima), poi le piu' grandi.
## Al massimo `rules.max_factions`; 0 (o meno) = tutte.
static func choose(state: GameState, player_id: String, rules: ClaudeRules) -> PackedStringArray:
	var out := PackedStringArray()
	if state == null or state.campaign == null or state.is_game_over():
		return out
	var borders := {}
	for q in state.provinces_of(player_id):
		var region := state.campaign.region(q.id)
		if region == null:
			continue
		for n in region.neighbours:
			var owner := state.province(n).owner if state.province(n) != null else ""
			if owner != "" and owner != player_id:
				borders[owner] = int(borders.get(owner, 0)) + 1
	var rows: Array[Dictionary] = []
	var k := 0
	for f in state.factions:
		k += 1
		if not f.alive or f.is_player or f.id == player_id or f.id == GameState.REBEL or f.id == GameState.PAPAL:
			continue
		var size := state.provinces_of(f.id).size()
		if size == 0:
			continue
		rows.append({"id": f.id, "confini": int(borders.get(f.id, 0)), "province": size, "k": k})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["confini"]) != int(b["confini"]):
			return int(a["confini"]) > int(b["confini"])
		if int(a["province"]) != int(b["province"]):
			return int(a["province"]) > int(b["province"])
		return int(a["k"]) < int(b["k"]))
	for row in rows:
		if rules.max_factions > 0 and out.size() >= rules.max_factions:
			break
		out.append(str(row["id"]))
	return out


## Vero se la fazione ha bisogno di direttive nuove quest'anno (nessuna, scadute, o vecchie di `every_years` anni).
static func needs_refresh(state: GameState, faction_id: String, rules: ClaudeRules) -> bool:
	var f := state.faction(faction_id)
	if f == null:
		return false
	var d := AiDirectives.active(f, state)
	if d.is_empty():
		return true
	return state.year - int(d.get("anno", 0)) >= rules.every_years


## Riassunto della situazione di `faction_id` (Dictionary pronto per JSON). `ctx` e' la fotografia dell'anno dell'IA.
static func build(ctx: AiContext, faction_id: String, rules: ClaudeRules) -> Dictionary:
	var state := ctx.state
	var f := state.faction(faction_id)
	var profile := AiProfiles.effective(ctx, faction_id)
	var p := AiPlan.create(ctx, faction_id, profile)
	AiThreat.build(p)
	var progress := VictoryProcessor.domination_progress(state, faction_id)
	var men := 0
	var force := 0.0
	for item in ctx.land_armies_of(faction_id):
		var a: Army = item
		men += a.men_total()
		force += ctx.force(a)
	var me := {
		"id": faction_id,
		"nome": FactionStyle.name_of(faction_id),
		"religione": ReligionProcessor.faction_religion(state, faction_id),
		"profilo": AiProfiles.base(ctx, faction_id),
		"tesoro": f.treasury,
		"reddito": p.income,
		"mantenimento": p.upkeep,
		"province": p.provinces.size(),
		"uomini": men,
		"forza": int(round(force)),
		"capitale": ctx.capital_of(faction_id),
	}
	if f.excommunicated:
		me["scomunicata"] = true
	var brief := {
		"anno": state.year,
		"epoca": state.era,
		"tu": me,
		"dominio": {"totale": progress["totale"], "necessarie": progress["necessarie"], "tue": progress["province"],
			"capo_da_fermare": ctx.coalition_leader},
		"province": _provinces(p, rules),
		"fazioni": _factions(p, rules),
		"bersagli": _targets(p, rules),
	}
	var campaigns: Array = []
	for camp in f.ai_campaigns:
		campaigns.append({"bersaglio": camp.get("bersaglio", ""), "raccolta": camp.get("raccolta", ""), "dal": camp.get("dal", 0)})
	if not campaigns.is_empty():
		brief["campagne_in_corso"] = campaigns
	var last := AiStrategy.last_conquest(p)
	if last != "":
		brief["ultima_conquista"] = last
	if not f.ai_directives.is_empty():
		var old := f.ai_directives
		brief["direttive_precedenti"] = {"anno": old.get("anno", 0), "rivale": old.get("rivale", ""),
			"bersaglio": old.get("bersaglio", ""), "posture": old.get("posture", {}), "priorita": old.get("priorita", ""),
			"motivo": old.get("motivo", "")}
	return brief


## Province proprie: prima quelle di fronte e minacciate, poi le piu' ricche.
static func _provinces(p: AiPlan, rules: ClaudeRules) -> Array:
	var state := p.state
	var rows: Array[Dictionary] = []
	var k := 0
	for q in p.provinces:
		k += 1
		var t: Dictionary = p.threat.get(q.id, {})
		var region := state.campaign.region(q.id)
		var row := {
			"id": q.id,
			"nome": _region_name(state, q.id),
			"reddito": region.income if region != null else 0,
			"castello": Combat.castle_level(state, q.id),
			"forza": int(round(p.ctx.own_force_in(q.id, p.id))),
		}
		var enemy := int(round(float(t.get("nemica", 0.0))))
		if enemy > 0:
			row["minaccia"] = enemy
		if bool(t.get("fronte", false)):
			row["fronte"] = true
		if state.is_besieged(q.id):
			row["assediata"] = true
		rows.append({"row": row, "s": (2 if row.has("assediata") else 0) + (1 if row.has("minaccia") else 0) + (1 if row.has("fronte") else 0),
			"r": int(row["reddito"]), "k": k})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["s"]) != int(b["s"]):
			return int(a["s"]) > int(b["s"])
		if int(a["r"]) != int(b["r"]):
			return int(a["r"]) > int(b["r"])
		return int(a["k"]) < int(b["k"]))
	var out: Array = []
	for item in rows:
		if out.size() >= rules.provinces_max:
			break
		out.append(item["row"])
	return out


## Fazioni che contano: confinanti, in guerra, alleate o in tregua, il giocatore, il capo da fermare, poi le piu' grandi.
static func _factions(p: AiPlan, rules: ClaudeRules) -> Array:
	var state := p.state
	var ctx := p.ctx
	var borders := {}
	for q in p.provinces:
		for n in ctx.land_neighbours.get(q.id, PackedStringArray()):
			var o := ctx.owner_of(n)
			if o != "" and o != p.id and o != GameState.REBEL:
				borders[o] = true
	var rows: Array[Dictionary] = []
	var k := 0
	for f in state.factions:
		k += 1
		if f.id == p.id or not f.alive or f.id == GameState.REBEL:
			continue
		var size := state.provinces_of(f.id).size()
		var rel := state.relation(p.id, f.id)
		var score := 0
		if borders.has(f.id):
			score += 4
		if rel != GameState.REL_NEUTRAL:
			score += 3
		if f.is_player:
			score += 2
		if f.id == ctx.coalition_leader:
			score += 2
		if score == 0 and size == 0:
			continue
		rows.append({"f": f, "rel": rel, "size": size, "s": score, "k": k, "confina": borders.has(f.id)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["s"]) != int(b["s"]):
			return int(a["s"]) > int(b["s"])
		if int(a["size"]) != int(b["size"]):
			return int(a["size"]) > int(b["size"])
		return int(a["k"]) < int(b["k"]))
	var out: Array = []
	for item in rows:
		if out.size() >= rules.factions_max:
			break
		var other: FactionState = item["f"]
		var force := 0.0
		for a in ctx.land_armies_of(other.id):
			force += ctx.force(a)
		var row := {
			"id": other.id,
			"nome": FactionStyle.name_of(other.id),
			"rapporto": item["rel"],
			"province": item["size"],
			"forza": int(round(force)),
			"religione": ReligionProcessor.faction_religion(state, other.id),
		}
		if bool(item["confina"]):
			row["confina"] = true
		if other.is_player:
			row["giocatore"] = true
		var wars := PackedStringArray()   # 11/12/2026: chi e' impegnato altrove (per colpire il piu' forte al momento giusto)
		for enemy_id in state.enemies_of(other.id):
			if enemy_id != GameState.REBEL and wars.size() < 6:
				wars.append(enemy_id)
		if not wars.is_empty():
			row["in_guerra_con"] = Array(wars)
		var mine := int(round(float(p.faction.grudges.get(other.id, 0.0))))
		if mine > 0:
			row["tuo_rancore"] = mine
		var theirs := int(round(float(other.grudges.get(p.id, 0.0))))
		if theirs > 0:
			row["suo_rancore"] = theirs
		out.append(row)
	return out


## Province confinanti di altri (ribelli compresi), con la forza che serve e quella radunabile; prima le piu' convenienti.
static func _targets(p: AiPlan, rules: ClaudeRules) -> Array:
	var state := p.state
	var ctx := p.ctx
	var staging := {}
	var order: Array[String] = []
	for q in p.provinces:
		if state.is_besieged(q.id):
			continue
		for n in ctx.land_neighbours.get(q.id, PackedStringArray()):
			var o := ctx.owner_of(n)
			if o == "" or o == p.id:
				continue
			if not staging.has(n):
				order.append(n)
				staging[n] = q.id
			elif ctx.own_force_in(q.id, p.id) > ctx.own_force_in(str(staging[n]), p.id):
				staging[n] = q.id
	var radius := int(p.rules.campaign.get("raggio_raccolta", 5))
	var rows: Array[Dictionary] = []
	var k := 0
	for n in order:
		k += 1
		var o := ctx.owner_of(n)
		var kind := AiPolicy.target_kind(state, p.id, o)
		if kind == "":
			kind = AiPolicy.KIND_NEUTRAL   # alleati e tregue: stima come un neutrale (si vedono, ma attaccarli costa caro)
		var need := AiCampaign.need_for(p, n, kind)
		var available := _available(p, str(staging[n]), radius)
		var region := state.campaign.region(n)
		var value := float(region.income if region != null else 0) + 50.0 * float(Combat.castle_level(state, n)) + 100.0
		var row := {
			"id": n,
			"nome": _region_name(state, n),
			"di": o,
			"rapporto": state.relation(p.id, o) if o != GameState.REBEL else "ribelli",
			"reddito": region.income if region != null else 0,
			"castello": Combat.castle_level(state, n),
			"serve": int(round(need)),
			"disponibile": int(round(available)),
		}
		if o != GameState.REBEL and AiPolicy.papal_blocks(state, p.id, o, p.profile):
			row["veto_papale"] = true
		rows.append({"row": row, "s": value * minf(available / maxf(need, 1.0), 2.0), "k": k})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["s"]), float(b["s"])):
			return float(a["s"]) > float(b["s"])
		return int(a["k"]) < int(b["k"]))
	var out: Array = []
	for item in rows:
		if out.size() >= rules.targets_max:
			break
		out.append(item["row"])
	return out


## Forza libera entro `radius` passi da `start` (come `AiCampaign`, senza ordini).
static func _available(p: AiPlan, start: String, radius: int) -> float:
	var total := 0.0
	for a in AiWar.spare(p, start):
		total += p.ctx.force(a)
	var search := AiWar.own_bfs(p, start, radius)
	for region_id in search["ordine"]:
		for a in AiWar.spare(p, region_id):
			total += p.ctx.force(a)
	return total


static func _region_name(state: GameState, region_id: String) -> String:
	var italian := RegionNames.italian(region_id)
	if italian != "":
		return italian
	var r := state.campaign.region(region_id)
	if r != null and r.display_name != "":
		return r.display_name
	return region_id
