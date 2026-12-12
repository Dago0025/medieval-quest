class_name AiStrategy
extends RefCounted
## Scelte di lungo periodo dell'IA (specifica di progetto «IA competitiva» §3.1, §3.6, PROVVISORIA):
## - rivale: il capo da fermare (coalizione, `Rivalry.coalition_leader`) se la fazione gli confina; altrimenti la fazione
##   confinante verso cui ha piu' rancore, se il rancore supera `rancore_rivale` di [campagne]. I profili prudenti attaccano
##   i neutrali solo se sono il rivale (`AiCampaign`);
## - ultima conquista: la provincia presa per ultima (le campagne seguenti preferiscono i dintorni, fronte continuo).


## Rivale della fazione del piano ("" se nessuno). Calcolato una volta per piano.
static func rival(p: AiPlan) -> String:
	if p.rival_ready:
		return p.rival
	p.rival_ready = true
	p.rival = ""
	var directed := AiDirectives.rival(p.faction, p.state)   # ADR-202: il rivale scelto da Claude prevale
	if directed != "":
		p.rival = directed
		return p.rival
	var leader := p.ctx.coalition_leader
	var neighbours := _neighbour_factions(p)
	if leader != "" and leader != p.id and neighbours.has(leader):
		p.rival = leader
		return p.rival
	var best := ""
	var best_g := float(p.rules.campaign.get("rancore_rivale", 20.0))
	for other in neighbours:
		var g := float(p.faction.grudges.get(other, 0.0))
		if g >= best_g:
			best_g = g
			best = str(other)
	p.rival = best
	return p.rival


## Fazioni (non ribelli) che possiedono province confinanti con quelle della fazione.
static func _neighbour_factions(p: AiPlan) -> Dictionary:
	var out := {}
	for q in p.provinces:
		for n in p.ctx.land_neighbours.get(q.id, PackedStringArray()):
			var o := p.ctx.owner_of(n)
			if o != "" and o != p.id and o != GameState.REBEL:
				out[o] = true
	return out


## Ultima provincia conquistata dalla fazione negli ultimi anni ("" se nessuna), dallo storico dei passaggi di mano.
static func last_conquest(p: AiPlan) -> String:
	var log := p.state.owner_log
	for i in range(log.size() - 1, -1, -1):
		var e: Dictionary = log[i]
		if int(e.get("anno", 0)) < p.state.year - 3:
			break
		if str(e.get("a", "")) == p.id and p.ctx.owner_of(str(e.get("provincia", ""))) == p.id:
			return str(e.get("provincia", ""))
	return ""
