class_name UserSettings
extends RefCounted
## Impostazioni dell'utente (fase 8c), in user://impostazioni.cfg: difficolta' predefinita dell'IA, inclinazione della
## plancia, volumi, lingua, controllo degli aggiornamenti, schermo intero o finestra. Le chiavi mancanti valgono i predefiniti; un file illeggibile si ignora.

const PATH := "user://impostazioni.cfg"
const DIFFICULTIES := ["facile", "normale", "difficile", "molto_difficile"]
const DIFFICULTY_NAMES := {"facile": "Facile", "normale": "Normale", "difficile": "Difficile", "molto_difficile": "Molto difficile"}
## ADR-205: visualizzazione del gioco; schermo intero di norma (anche in project.godot), la finestra dalle Impostazioni
const SCREEN_MODES := ["intero", "finestra"]
const SCREEN_MODE_NAMES := {"intero": "Schermo intero", "finestra": "In finestra"}

const DEFAULTS := {
	"difficolta": "normale",
	"inclinazione": 1.6,
	"volume_musica": 0.7,
	"volume_effetti": 0.8,
	"lingua": "it",          ## Lang.LANGUAGES (ADR-066): scelta nel menu iniziale, vale anche nelle sessioni successive
	"aggiornamenti": true,    ## ADR-144: controllo delle nuove versioni su GitHub all'avvio (UpdateCheck)
	"aggiornamenti_salta": "",   ## ADR-144: versione da non riproporre («Salta questa versione»)
	"schermo": "intero",      ## ADR-205: SCREEN_MODES; si applica all'avvio del menu e al salvataggio delle Impostazioni
	"battaglie": "",          ## ADR-177: quando chiedere come risolvere uno scontro (TableRules.POLICY_*; "" = predefinita di tavola.cfg)
}

static var _cfg: ConfigFile = null
static var path := PATH         ## sostituibile nei test


static func reset() -> void:
	_cfg = null


static func get_value(key: String) -> Variant:
	_ensure()
	return _cfg.get_value("utente", key, DEFAULTS.get(key))


static func set_value(key: String, value: Variant) -> void:
	_ensure()
	_cfg.set_value("utente", key, value)


static func save() -> bool:
	_ensure()
	return _cfg.save(path) == OK


static func difficulty() -> String:
	var d := str(get_value("difficolta"))
	return d if DIFFICULTIES.has(d) else str(DEFAULTS["difficolta"])


## ADR-177: politica della tavola di guerra (TableRules.POLICY_*), la predefinita di tavola.cfg se non e' stata scelta.
static func battle_policy() -> String:
	return TableRules.valid_policy(str(get_value("battaglie")))


## ADR-205: "intero" o "finestra" (un valore sconosciuto vale lo schermo intero).
static func screen_mode() -> String:
	var m := str(get_value("schermo"))
	return m if SCREEN_MODES.has(m) else str(DEFAULTS["schermo"])


## ADR-205: porta la finestra del gioco alla modalita' scelta. Schermo intero = finestra senza bordi grande quanto lo
## schermo (WINDOW_MODE_FULLSCREEN: Alt+Tab senza cambi di risoluzione); in finestra si torna alla finestra normale,
## ingrandita se la misura del progetto (1920x1080) non entra nell'area utile dello schermo. Niente senza finestra vera.
static func apply_screen_mode() -> void:
	if DisplayServer.get_name() == "headless" or Engine.is_editor_hint():
		return
	var current := DisplayServer.window_get_mode()
	if screen_mode() == "intero":
		if current != DisplayServer.WINDOW_MODE_FULLSCREEN and current != DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	if current == DisplayServer.WINDOW_MODE_WINDOWED or current == DisplayServer.WINDOW_MODE_MAXIMIZED:
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var size := DisplayServer.window_get_size()
	if size.x > usable.size.x or size.y > usable.size.y:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	else:
		DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)


## Tetto dei fotogrammi al secondo per uno schermo a `refresh` Hz (22/12/2026, issue #1): un divisore esatto della frequenza,
## mai sotto 60. Con 60 fissi su uno schermo a 144 o 165 Hz i fotogrammi restavano a video per tempi diversi e lo spostamento
## della mappa andava a scatti anche con il gioco scarico. Resta un tetto (ADR-139: serve all'audio).
static func frame_cap(refresh: float) -> int:
	if refresh <= 0.0:
		return 60
	return maxi(60, ceili(refresh / maxf(1.0, floorf((refresh + 0.5) / 60.0))))


static func apply_frame_cap() -> void:
	if DisplayServer.get_name() == "headless" or Engine.is_editor_hint():
		return
	var refresh := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
	Engine.max_fps = frame_cap(refresh)
	print("Video: %s (%s), finestra %s, schermo a %.0f Hz, tetto %d fotogrammi al secondo" % [RenderingServer.get_video_adapter_name(),
		RenderingServer.get_video_adapter_api_version(), DisplayServer.window_get_size(), refresh, Engine.max_fps])


static func tilt() -> float:
	return clampf(float(get_value("inclinazione")), MapProjection.MIN_TILT, MapProjection.MAX_TILT)


static func _ensure() -> void:
	if _cfg != null:
		return
	_cfg = ConfigFile.new()
	if FileAccess.file_exists(path) and _cfg.load(path) != OK:
		_cfg = ConfigFile.new()
