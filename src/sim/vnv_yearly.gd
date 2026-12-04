class_name VnvYearly
extends RefCounted
## Contatori annuali dei vizi e delle virtu' (richiesta di Federico del 04/12/2026: «piu' vizi e virtu', anche legate a
## intelligenza, sviluppo e religione», ADR-189). Ogni fine anno, dopo le regole della dinastia (tassa, influenza), per ogni
## uomo adulto vivo e libero di una fazione: guarda la sua "provincia di casa" (quella che governa, altrimenti quella in cui
## si trova se e' della sua fazione) e alza i contatori delle catene di data/regole/vizi_virtu.cfg; poi
## `DynastyProcessor.check_vnv` assegna i livelli raggiunti. Parametri in [annuali]. Vale per tutte le fazioni (IA compresa).
##
## Le probabilita' non consumano numeri casuali della partita: `_roll` usa l'hash di personaggio, contatore e anno, cosi'
## aggiungere vizi e virtu' non cambia battaglie, eventi e scelte dell'IA.
##
## Gli effetti sulle province (agricoltura, commercio, felicita) stanno in `province_value`: catene del governatore per la
## provincia che governa, catene `solo_capo` del capo per tutte le province della sua fazione.


static func process_year(state: GameState) -> void:
	if state.characters.is_empty() or state.rules == null:
		return
	var v := state.rules.vnv
	if v.order.is_empty():
		return
	var built_in := {}       # provincia -> edifici completati nell'anno
	var built_by := {}       # fazione -> edifici completati nell'anno
	var conquests := {}      # fazione -> province conquistate nell'anno
	var targeted := {}       # id personaggio -> vero se bersaglio di un assassinio
	for e in state.events:
		var kind := str(e.get("tipo", ""))
		if kind == GameState.EV_BUILT:
			var prov := str(e.get("provincia", ""))
			built_in[prov] = int(built_in.get(prov, 0)) + 1
			var fac := str(e.get("fazione", ""))
			built_by[fac] = int(built_by.get(fac, 0)) + 1
		elif kind == GameState.EV_PROVINCE_CAPTURED:
			var fac := str(e.get("fazione", ""))
			conquests[fac] = int(conquests.get(fac, 0)) + 1
		elif kind == GameState.EV_ASSASSINATION or kind == GameState.EV_ASSASSINATION_FAILED:
			if str(e.get("bersaglio_tipo", "")) == AgentMissions.TARGET_CHARACTER:
				targeted[int(e.get("bersaglio", 0))] = true
	var new_year := state.year + 1
	var realm_cache := {}
	for c in state.characters:
		if not _eligible(state, c, new_year):
			continue
		var bumps := yearly_bumps(state, c, built_in, built_by, conquests, targeted, realm_cache)
		if bumps.is_empty():
			continue
		for key in bumps:
			c.counters[key] = int(c.counters.get(key, 0)) + int(bumps[key])
		DynastyProcessor.check_vnv(state, c, bumps)


## Vero per gli uomini adulti, vivi, liberi, di una fazione viva (non i ribelli).
static func _eligible(state: GameState, c: Character, at_year: int) -> bool:
	if not c.alive or not c.male or c.role == Character.ROLE_PRINCESS:
		return false
	if c.faction == "" or c.faction == GameState.REBEL or PrisonerProcessor.is_captive(c):
		return false
	var f := state.faction(c.faction)
	if f == null or not f.alive:
		return false
	return c.is_adult(state.rules.dynasty, at_year)


## Provincia di casa: quella che governa (se e' ancora della sua fazione), altrimenti quella in cui si trova se e' sua.
static func home_province(state: GameState, c: Character) -> ProvinceState:
	if c.title != "":
		var g := state.province(c.title)
		if g != null and g.owner == c.faction:
			return g
	var where := c.region
	if c.army > 0:
		var a := state.army(c.army)
		if a != null:
			where = a.region
	var p := state.province(where)
	if p != null and p.owner == c.faction:
		return p
	return null


## Provincia governata (null senza titolo o se non e' piu' della sua fazione).
static func governed_province(state: GameState, c: Character) -> ProvinceState:
	if c.title == "":
		return null
	var g := state.province(c.title)
	return g if g != null and g.owner == c.faction else null


## Incrementi dei contatori di un personaggio per l'anno: {contatore: quanto}. Pubblica per i test.
static func yearly_bumps(state: GameState, c: Character, built_in: Dictionary = {}, built_by: Dictionary = {},
		conquests: Dictionary = {}, targeted: Dictionary = {}, realm_cache: Dictionary = {}) -> Dictionary:
	var v := state.rules.vnv
	var out := {}
	var home := home_province(state, c)
	var gov := governed_province(state, c)
	var idle := c.army <= 0
	var leader := c.role == Character.ROLE_LEADER
	var age := c.age(state.year + 1)
	var attrs := {}   # valori efficaci calcolati solo se servono (costano: titolo, carica, vizi)
	var attr := func(name: String) -> int:
		if not attrs.has(name):
			attrs[name] = c.effective(name, state.rules, state.campaign)
		return int(attrs[name])
	var own_religion := ReligionProcessor.faction_religion(state, c.faction)
	var bump := func(key: String, amount: int = 1) -> void:
		out[key] = int(out.get(key, 0)) + amount

	# --- casa: studio, fede, arte, ozio -------------------------------------------------------------------------------
	if home != null:
		var study := _levels(home, v.yearly_list("edifici_studio"))
		if study > 0:
			bump.call("anni_studio", 2 if study >= 3 else 1)
			if age >= v.yearly_int("eta_filosofo", 35) and _roll(c, "anni_pensiero", state.year, v.yearly_int("prob_filosofo")):
				bump.call("anni_pensiero")
		var faith := _levels(home, v.yearly_list("edifici_fede"))
		var heretics := home.religion_pct("HERETIC")
		var majority := home.majority_religion()
		var foreign := own_religion != "" and majority != "" and not _same_faith(own_religion, majority)
		if faith >= v.yearly_int("livello_fede", 2):
			bump.call("anni_fede")
		if faith > 0 and (foreign or heretics >= v.yearly_int("quota_eretici", 20)) and _roll(c, "anni_zelo", state.year, v.yearly_int("prob_zelo")):
			bump.call("anni_zelo")
		if heretics >= v.yearly_int("quota_eretici", 20):
			if _roll(c, "anni_dubbio", state.year, v.yearly_int("prob_dubbio_eretici")):
				bump.call("anni_dubbio")
		elif faith == 0 and _roll(c, "anni_dubbio", state.year, v.yearly_int("prob_dubbio")):
			bump.call("anni_dubbio")
		if home.level_of("HOSPITAL") > 0:
			bump.call("anni_carita")
		if _levels(home, v.yearly_list("edifici_arte")) > 0 and attr.call(Character.ATTR_ACUMEN) >= v.yearly_int("acume_arte", 3) and _roll(c, "anni_arte", state.year, v.yearly_int("prob_arte")):
			bump.call("anni_arte")
		if idle and _levels(home, v.yearly_list("edifici_ascesi")) > 0 and _roll(c, "anni_ascesi", state.year, v.yearly_int("prob_ascesi")):
			bump.call("anni_ascesi")
		if _has_site(state, home.id, v.yearly_list("luoghi_sacri"), ""):
			bump.call("anni_pellegrino")
		if _has_site(state, home.id, PackedStringArray(), "mitologico") and _roll(c, "anni_superstizione", state.year, v.yearly_int("prob_superstizione")):
			bump.call("anni_superstizione")
	if not out.has("anni_superstizione") and attr.call(Character.ATTR_ACUMEN) <= v.yearly_int("acume_superstizioso", 2) and _roll(c, "anni_superstizione_ignoranza", state.year, v.yearly_int("prob_superstizioso_ignorante")):
		bump.call("anni_superstizione")

	# --- ozio: vizi di chi non comanda un esercito ---------------------------------------------------------------------
	if idle and not leader:
		var step := v.yearly_int("per_livello_vizio", 5)
		var wine := _levels(home, v.yearly_list("edifici_vino")) if home != null else 0
		var flesh := _levels(home, v.yearly_list("edifici_lussuria")) if home != null else 0
		if _roll(c, "anni_ozio_gola", state.year, v.yearly_int("prob_gola") + step * wine):
			bump.call("anni_ozio_gola")
		if _roll(c, "anni_ozio_vino", state.year, v.yearly_int("prob_vino") + step * wine):
			bump.call("anni_ozio_vino")
		if _roll(c, "anni_ozio_lussuria", state.year, v.yearly_int("prob_lussuria") + step * flesh):
			bump.call("anni_ozio_lussuria")
		if gov == null and age >= v.yearly_int("eta_pigrizia", 40) and _roll(c, "anni_ozio_pigrizia", state.year, v.yearly_int("prob_pigrizia")):
			bump.call("anni_ozio_pigrizia")
		if c.role != Character.ROLE_HEIR and attr.call(Character.ATTR_LOYALTY) <= v.yearly_int("lealta_cospiratore", 3) and _roll(c, "anni_complotto", state.year, v.yearly_int("prob_complotto")):
			bump.call("anni_complotto")

	# --- governo: sviluppo, ordine, tentazioni ------------------------------------------------------------------------
	if gov != null:
		bump.call("edifici_casa", int(built_in.get(gov.id, 0)))
		if gov.level_of("IMPROVED_FARMLAND") >= v.yearly_int("livello_campi", 2):
			bump.call("anni_campi")
		if gov.level_of("MERCHANT") >= v.yearly_int("livello_mercato", 2) or (gov.level_of("PORT") > 0 and gov.level_of("MERCHANT") > 0):
			bump.call("anni_mercati")
		if gov.loyalty >= v.yearly_int("lealta_ordine", 120) and gov.tax_level >= 2:
			bump.call("anni_ordine")
		if gov.tax_level >= 3 and gov.level_of("MERCHANT") > 0 and _roll(c, "anni_tentazione", state.year, v.yearly_int("prob_tentazione")):
			bump.call("anni_tentazione")
		if gov.tax_level >= 3 and attr.call(Character.ATTR_LOYALTY) <= v.yearly_int("lealta_corrotto", 4) and not leader and _roll(c, "anni_corruzione", state.year, v.yearly_int("prob_corruzione")):
			bump.call("anni_corruzione")
		var gov_majority := gov.majority_religion()
		if attr.call(Character.ATTR_PIETY) >= v.yearly_int("pieta_bigotto", 6) and own_religion != "" and gov_majority != "" and not _same_faith(own_religion, gov_majority) \
				and _roll(c, "anni_bigotto", state.year, v.yearly_int("prob_bigotto")):
			bump.call("anni_bigotto")

	# --- servizio e ambizione ------------------------------------------------------------------------------------------
	if not leader and _roll(c, "anni_servizio", state.year, v.yearly_int("prob_servizio")):
		bump.call("anni_servizio")
	if c.role == Character.ROLE_PRINCE and _roll(c, "anni_ambizione", state.year, v.yearly_int("prob_ambizione")):
		bump.call("anni_ambizione")

	# --- capo: il regno ------------------------------------------------------------------------------------------------
	if leader:
		var realm := _realm(state, c.faction, realm_cache)
		bump.call("edifici_regno", int(built_by.get(c.faction, 0)))
		bump.call("conquiste", int(conquests.get(c.faction, 0)))
		var share := float(v.yearly_int("quota_regno", 40)) / 100.0
		var count := maxi(1, int(realm["province"]))
		if float(realm["campi"]) / count >= share:
			bump.call("anni_campi_regno")
		if float(realm["mercati"]) / count >= share:
			bump.call("anni_mercati_regno")
		if float(realm["tassa_bassa"]) / count > 0.5:
			bump.call("anni_carita")
		if int(realm["universita"]) >= v.yearly_int("universita_mecenate", 2):
			bump.call("anni_mecenate")
		var f := state.faction(c.faction)
		if f != null and f.treasury >= v.yearly_int("tesoro_avaro", 20000) and _roll(c, "anni_tesoro", state.year, v.yearly_int("prob_avaro")):
			bump.call("anni_tesoro")
		if bool(targeted.get(c.id, false)) or _wars(state, c.faction) >= v.yearly_int("guerre_paranoia", 3):
			bump.call("anni_paranoia")
	for key in out.keys():
		if int(out[key]) <= 0:
			out.erase(key)
	return out


## Province del regno con campi, mercati, tassa bassa e universita' (una volta per fazione e anno).
static func _realm(state: GameState, faction_id: String, cache: Dictionary) -> Dictionary:
	if cache.has(faction_id):
		return cache[faction_id]
	var v := state.rules.vnv
	var r := {"province": 0, "campi": 0, "mercati": 0, "tassa_bassa": 0, "universita": 0}
	for p in state.provinces_of(faction_id):
		r["province"] += 1
		if p.level_of("IMPROVED_FARMLAND") >= v.yearly_int("livello_campi", 2):
			r["campi"] += 1
		if p.level_of("MERCHANT") >= v.yearly_int("livello_mercato", 2):
			r["mercati"] += 1
		if p.tax_level <= 1:
			r["tassa_bassa"] += 1
		if p.level_of("UNIVERSITY") > 0:
			r["universita"] += 1
	cache[faction_id] = r
	return r


## Fazioni (non ribelli) in guerra con questa.
static func _wars(state: GameState, faction_id: String) -> int:
	var n := 0
	for f in state.factions:
		if f.alive and f.id != faction_id and f.id != GameState.REBEL and state.at_war(faction_id, f.id):
			n += 1
	return n


## Somma dei livelli delle famiglie di edifici elencate.
static func _levels(p: ProvinceState, families: PackedStringArray) -> int:
	var total := 0
	for fam in families:
		total += p.level_of(fam)
	return total


## Due religioni sono la stessa fede (il Culto Imperiale conta come cattolico, ADR-082).
static func _same_faith(a: String, b: String) -> bool:
	if a == b:
		return true
	var base_a: String = GameCommands.RELIGION_BASE.get(a, a)
	var base_b: String = GameCommands.RELIGION_BASE.get(b, b)
	return base_a == base_b


## Vero se nella regione c'e' un luogo leggendario attivo tra `ids` (o, con `category`, di quella categoria).
static func _has_site(state: GameState, region_id: String, ids: PackedStringArray, category: String) -> bool:
	for item in state.rules.sites.in_region(region_id):
		var s: LegendarySites.Site = item
		if not LegendarySites.is_active(state, s):
			continue
		if category != "" and s.category == category:
			return true
		if ids.has(s.id):
			return true
	return false


## Sorteggio senza il generatore della partita: vero con probabilita' `pct` % (stabile per personaggio, chiave e anno).
static func _roll(c: Character, key: String, year: int, pct: int) -> bool:
	if pct <= 0:
		return false
	if pct >= 100:
		return true
	return posmod(hash("%d|%s|%d" % [c.id, key, year]), 100) < pct


# --- effetti sulle province ----------------------------------------------------------------------------------------


## Somma degli effetti dei vizi e delle virtu' sulla provincia (`agricoltura`, `commercio` in %, `felicita` in punti):
## catene non `solo_capo` del governatore della provincia (se e' della fazione proprietaria) piu' catene `solo_capo` del
## capo della fazione proprietaria.
static func province_value(state: GameState, p: ProvinceState, key: String) -> int:
	if state == null or p == null or state.characters.is_empty() or p.owner == "" or p.owner == GameState.REBEL:
		return 0
	return value_with(state, p, state.governor_of(p.id), state.leader_of(p.owner), key)


## Come `province_value`, con governatore e capo gia' trovati (tabella annuale di Economy.acumen_table).
static func value_with(state: GameState, p: ProvinceState, g: Character, k: Character, key: String) -> int:
	if p == null or p.owner == "" or p.owner == GameState.REBEL:
		return 0
	var v := state.rules.vnv
	var total := 0
	if g != null and g.alive and g.faction == p.owner:
		total += _sum(v, g, key, false)
	if k != null and k.alive and k.faction == p.owner:
		total += _sum(v, k, key, true)
	return total


## Fattore moltiplicativo da un effetto in % (1,0 = nessun effetto; mai sotto 0,1).
static func province_factor(state: GameState, p: ProvinceState, key: String) -> float:
	var pct := province_value(state, p, key)
	return 1.0 if pct == 0 else maxf(0.1, 1.0 + float(pct) / 100.0)


static func _sum(v: VnvRules, c: Character, key: String, leader_chains: bool) -> int:
	var total := 0
	for chain in c.vnv:
		var id := str(chain)
		if not v.has_chain(id) or v.leader_only(id) != leader_chains:
			continue
		total += v.delta(id, int(c.vnv[chain]), key)
	return total
