class_name CampaignUiCivilWar
extends RefCounted
## Finestra della guerra civile del giocatore (10/12/2026, come nell'originale): quando i generali sleali si sollevano, il
## giocatore sceglie se restare con il re (il lato sleale passa ai ribelli) o guidare la rivolta (il re e i suoi fedeli
## passano ai ribelli). Logica pura, senza nodi: la scena costruisce i pulsanti da `window`.

const GOOD := "#a3d48c"
const BAD := "#e8826c"


## Id delle scelte in attesa del giocatore, in ordine.
static func queue_ids(state: GameState, player_id: String) -> Array[int]:
	var out: Array[int] = []
	if state == null:
		return out
	for c in state.civil_war_choices:
		if str(c.get("fazione", "")) == SimUtil.norm(player_id):
			out.append(int(c["id"]))
	return out


## {"categoria", "titolo", "testo", "opzioni": [{"testo", "nota", "problema", "guida"}]}; vuota se la scelta non c'e' o
## non e' del giocatore.
static func window(state: GameState, player_id: String, choice_id: int) -> Dictionary:
	var c := ProvinceProcessor.civil_choice(state, choice_id)
	if c.is_empty() or str(c.get("fazione", "")) != SimUtil.norm(player_id):
		return {}
	var faction_id := str(c["fazione"])
	var rebels := ProvinceProcessor.civil_choice_rebels(state, c)
	var side := ProvinceProcessor.rebel_side(state, faction_id, rebels)
	var rebel_armies: Array = side["eserciti"]
	var rebel_provinces: Array = side["province"]
	var rebel_men := 0
	for id in rebel_armies:
		rebel_men += state.army(int(id)).men_total()
	var all_men := 0
	var all_armies := 0
	for a in state.armies_of(faction_id):
		all_men += a.men_total()
		all_armies += 1
	var all_provinces := state.provinces_of(faction_id).size()
	var king := state.leader_of(faction_id)
	var king_name := king.full_name() if king != null else Lang.t("il re")
	var chief := ProvinceProcessor.revolt_chief(state, state.character(int(c.get("promotore", 0))), rebels)
	var chief_name := chief.full_name() if chief != null else Lang.t("i generali sleali")
	var names := PackedStringArray()
	for item in rebels:
		names.append((item as Character).full_name())
	var lines := PackedStringArray()
	lines.append(Lang.t("I generali sleali si sollevano contro %s: %s.") % [king_name, ", ".join(names)])
	lines.append(Lang.t("Con la rivolta: %d armate su %d (%d uomini su %d) e %d province su %d.") % [
		rebel_armies.size(), all_armies, rebel_men, all_men, rebel_provinces.size(), all_provinces])
	if not rebel_provinces.is_empty():
		var where := PackedStringArray()
		for pid in rebel_provinces:
			where.append(CampaignUiText.region_name(state, str(pid)))
		lines.append(Lang.t("Province della rivolta: %s.") % ", ".join(where))
	lines.append(Lang.t("Scegliete da che parte stare: la parte che lasciate diventa ribelle."))
	var can_lead := ProvinceProcessor.can_lead_revolt(state, c)
	var options: Array[Dictionary] = [
		{"testo": Lang.t("Restate fedeli a %s") % king_name,
			"nota": Lang.t("Perdete i generali sleali con le loro %d armate e %d province.") % [rebel_armies.size(), rebel_provinces.size()],
			"problema": "", "guida": false},
		{"testo": Lang.t("Guidate la rivolta con %s") % chief_name,
			"nota": Lang.t("%s diventa re; %s, la famiglia reale e i generali fedeli passano ai ribelli con %d armate e %d province.") % [
				chief_name, king_name, all_armies - rebel_armies.size(), all_provinces - rebel_provinces.size()],
			"problema": "" if can_lead else Lang.t("la rivolta non avrebbe nessuna provincia"), "guida": true},
	]
	return {"categoria": Lang.t("Guerra civile"), "titolo": Lang.t("Guerra civile alle porte"), "testo": "\n".join(lines),
		"opzioni": options, "regione": state.character_region(chief) if chief != null else ""}

