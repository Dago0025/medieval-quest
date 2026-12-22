shader_type canvas_item;
// Confini della mappa a spessore costante sullo schermo (22/12/2026, scatti segnalati sulla issue #1). Le mesh dei riquadri
// (BorderLayer.line_arrays) si costruiscono una volta sola: ogni vertice sta sul confine, UV = normale (allungata negli
// angoli), COLOR.r = tipo di confine (0 terra, 1 costa, 2 mare; in 255esimi), COLOR.g = lato (0 o 1). Lo spessore si applica
// qui con `unit` (pixel della mappa per pixel della vista): lo zoom cambia un parametro e non ricostruisce niente.

uniform float unit = 1.0;
uniform vec4 land_color = vec4(0.07, 0.04, 0.02, 0.85);
uniform vec4 coast_color = vec4(0.04, 0.10, 0.20, 0.95);
uniform vec4 sea_color = vec4(0.12, 0.25, 0.45, 0.28);
uniform vec3 widths = vec3(1.5, 1.8, 1.0);

const float FEATHER = 1.0;   // sfumatura dei bordi in pixel della vista, a cavallo del bordo della linea

varying flat vec4 line_color;
varying flat float half_width;
varying float across;

void vertex() {
	int kind = int(COLOR.r * 255.0 + 0.5);
	line_color = kind == 0 ? land_color : (kind == 1 ? coast_color : sea_color);
	half_width = 0.5 * (kind == 0 ? widths.x : (kind == 1 ? widths.y : widths.z));
	float side = COLOR.g > 0.5 ? 1.0 : -1.0;
	across = side * (half_width + 0.5 * FEATHER);
	VERTEX += UV * across * unit;
}

void fragment() {
	float a = 1.0 - clamp((abs(across) - half_width) / FEATHER + 0.5, 0.0, 1.0);
	COLOR = vec4(line_color.rgb, line_color.a * a);
}
