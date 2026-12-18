class_name AiBands
extends RefCounted
## Caccia ai predoni dell'IA (ADR-236, parita' col giocatore): per ogni patto di caccia dei carovanieri della fazione
## (`GameState.route_pacts`, tipo "caccia"), un esercito libero in una regione confinante con la banda, abbastanza forte
## (forza >= banda x `[caccia] soglia` di ia.cfg) e non minacciato, va a caccia con `GameCommands.order_band_hunt`: niente
## guerra al padrone della provincia, a fine anno torna a casa. PROVVISORIO.

const DEFAULT_THRESHOLD := 1.5


static func plan(p: AiPlan) -> void:
	var state := p.state
	var threshold := float(p.rules.hunt.get("soglia", DEFAULT_THRESHOLD))
	var done := {}
	for pact in state.route_pacts:
		if str(pact.get("tipo", "")) != "caccia" or str(pact.get("fazione", "")) != p.id:
			continue
		var band := state.army(int(pact.get("banda", 0)))
		if band == null or band.stacks.is_empty() or done.has(band.id) or not RouteBands.is_raider(state, band):
			continue
		var band_force := Combat.army_strength(state, band)
		var need := band_force * threshold
		var region := state.campaign.region(band.region)
		if region == null:
			continue
		var best: Army = null
		var best_force := 0.0
		for n in region.neighbours:
			var t: Dictionary = p.threat.get(str(n), {})
			if float(t.get("nemica", 0.0)) > band_force * 1.01:
				continue   # minacciata da altri oltre la banda: chi la difende resta dov'e'
			for item in p.ctx.armies_at(str(n)):
				var a: Army = item
				if not p.is_free(a) or a.in_castle:
					continue
				var force := p.ctx.force(a)
				if force >= need and force > best_force and GameCommands.hunt_problem(state, p.id, a, band) == "":
					best = a
					best_force = force
		if best == null:
			continue
		if p.record(GameCommands.order_band_hunt(state, p.id, best.id, band.id), "caccia ai predoni %s" % band.region):
			p.commit(best, band.region)
			done[band.id] = true
