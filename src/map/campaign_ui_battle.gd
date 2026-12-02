class_name CampaignUiBattle
extends RefCounted
## Dati della finestra di scelta prima dello scontro (tavola di guerra, ADR-177): le due parti con le loro armate
## (comandante, stelle, unita', uomini, carte), la probabilita' in automatico e le scelte possibili. Senza nodi: la vista
## e' `BattleChoiceView`.

const MAX_CARDS := 8


static func window(state: GameState, player_id: String, pending: PendingBattle) -> Dictionary:
	var me := SimUtil.norm(player_id)
	var enemy := pending.defender_faction if me == pending.attacker_faction else pending.attacker_faction
	var place := WarProcessor.region_label(state, pending.region_id())
	var title := ""
	var count := pending.enemies_of(me).size()
	var foe := FactionStyle.full_name_of(enemy)
	if me == pending.defender_faction:
		if FactionStyle.is_plural(enemy):
			title = Lang.t("%s vi attaccano") % foe if count <= 1 else Lang.t("%s vi attaccano con %d armate") % [foe, count]
		else:
			title = Lang.t("%s vi attacca") % foe if count <= 1 else Lang.t("%s vi attacca con %d armate") % [foe, count]
	else:
		title = Lang.t("Attaccate %s") % FactionStyle.with_article(enemy)
	var target := pending.withdraw_target(state) if me == pending.defender_faction else ""
	var withdraw_label := ""
	if target != "":
		withdraw_label = Lang.t("Chiuditi nel castello") if target == pending.region_id() else Lang.t("Ritirati verso %s") % WarProcessor.region_label(state, target)
	var category := Lang.t("Battaglia · %s · AD %d") % [place, state.year]
	if pending.siege != null:
		# assalto e sortita (tavola di guerra, passo 4): titoli e scelta senza battaglia propri dell'assedio
		var assault := pending.kind == BattleResult.KIND_ASSAULT
		category = (Lang.t("Assalto · %s · AD %d") if assault else Lang.t("Sortita · %s · AD %d")) % [place, state.year]
		if assault:
			if me == pending.attacker_faction:
				title = Lang.t("Assalto al castello di %s") % place
			else:
				title = (Lang.t("%s assaltano il castello di %s") if FactionStyle.is_plural(enemy) else Lang.t("%s assalta il castello di %s")) % [foe, place]
		else:
			if me == pending.attacker_faction:
				title = Lang.t("Sortita dal castello di %s") % place
			else:
				title = (Lang.t("La guarnigione di %s esce contro di voi") % place)
		withdraw_label = ""
		if pending.can_withdraw(state, me):
			withdraw_label = Lang.t("Rinuncia all'assalto") if assault else Lang.t("Resta nelle mura")
	return {
		"categoria": category,
		"titolo": title,
		"lati": [side(state, pending, me), side(state, pending, enemy)],
		"probabilita": pending.win_probability_for(state, me),
		"ritirata": withdraw_label,
		"nota": Lang.t("Tutte le armate presenti nella regione combattono. Le battaglie tra fazioni del computer restano automatiche."),
	}


## Una parte: {"fazione", "nome", "armate": [...], "unita", "uomini", "ruolo"} con le armate in ordine di id e la prima
## segnata come «comanda la battaglia» se ha piu' stelle delle altre (a parita' la prima).
static func side(state: GameState, pending: PendingBattle, faction_id: String) -> Dictionary:
	var armies := pending.armies_of(faction_id)
	var rows: Array[Dictionary] = []
	var best := -1
	var best_stars := -1
	var units := 0
	var men := 0
	for i in armies.size():
		var a := armies[i]
		var stars := Combat.command_stars(state, a)
		if stars > best_stars:
			best_stars = stars
			best = i
		var commander := state.commander_of(a.id)
		var cards: Array[String] = []
		for s in a.stacks:
			if cards.size() < MAX_CARDS:
				cards.append(s.unit_id)
		units += a.stacks.size()
		men += a.men_total()
		rows.append({"esercito": a.id, "numero": roman(i + 1), "comandante": commander.full_name() if commander != null else Lang.t("Esercito %d") % a.id,
			"personaggio": commander, "stelle": stars, "unita": a.stacks.size(), "uomini": a.men_total(), "carte": cards,
			"altre": maxi(0, a.stacks.size() - MAX_CARDS), "comanda": false})
	if best >= 0:
		rows[best]["comanda"] = true
	var role := Lang.t("attacca") if SimUtil.norm(faction_id) == pending.attacker_faction else Lang.t("difende")
	return {"fazione": SimUtil.norm(faction_id), "nome": FactionStyle.name_of(faction_id), "armate": rows, "unita": units, "uomini": men, "ruolo": role}


static func roman(n: int) -> String:
	var names := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
	return names[n - 1] if n >= 1 and n <= names.size() else str(n)


## Stelle come nella scheda dei generali: piene fino al valore, su 10 al massimo.
static func stars_text(stars: int) -> String:
	var n := clampi(stars, 0, 10)
	return "★".repeat(n) + "☆".repeat(maxi(0, 6 - n)) if n <= 6 else "★".repeat(n)


static func policy_labels() -> Array[String]:
	return [Lang.t("Chiedi sempre"), Lang.t("Chiedi solo per scontri grandi o con il re"), Lang.t("Risolvi sempre in automatico")]
