class_name AgedLayer
extends Node2D
## Velo anticato su tutta la mappa (richiesta di Federico del 04/12/2026: «un layer overlay anticato su tutta la mappa,
## decorazioni incluse»; poi «meno imperfezioni e un leggero effetto seppia»): un rettangolo grande come la mappa con lo
## shader `aged_overlay.gdshader`, che legge i colori sotto, li vira al seppia e li moltiplica per una pergamena appena segnata. Sta sopra plancia e decorazioni,
## sotto confini, nomi e pedine; non riceve clic. Procedurale: nessuna immagine, aspetto fisso sulla mappa.

const SHADER_PATH := "res://src/map/aged_overlay.gdshader"

var shown := true
var _size := Vector2.ZERO


func _init() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER_PATH) as Shader
	material = mat


## Dimensioni della mappa in pixel della bitmap (il rettangolo parte dall'origine, come la plancia).
func set_map_size(size: Vector2) -> void:
	_size = size
	(material as ShaderMaterial).set_shader_parameter("map_size", size)
	queue_redraw()


func map_size() -> Vector2:
	return _size


func set_shown(on: bool) -> void:
	shown = on
	visible = on


func _draw() -> void:
	if _size.x > 0.0 and _size.y > 0.0:
		draw_rect(Rect2(Vector2.ZERO, _size), Color.WHITE)
