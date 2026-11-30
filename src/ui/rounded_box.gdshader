shader_type canvas_item;
// Angoli stondati, uno per uno, per un riquadro dipinto (sala del consiglio della Corte, ADR-174): come rounded_top.gdshader,
// senza clip_children, che annidato con i ritratti nel renderer di compatibilita' disegna nero. `origin` e' l'angolo in alto a
// sinistra del riquadro nelle coordinate del nodo, `box` la sua misura, `radii` i raggi in alto a sinistra, in alto a destra,
// in basso a destra e in basso a sinistra (0 = angolo vivo).
uniform vec2 origin = vec2(0.0);
uniform vec2 box = vec2(100.0);
uniform vec4 radii = vec4(12.0);
varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 p = local_pos - origin;
	bool top = p.y < box.y * 0.5;
	bool left = p.x < box.x * 0.5;
	float r = top ? (left ? radii.x : radii.y) : (left ? radii.w : radii.z);
	if (r > 0.0) {
		vec2 c = vec2(left ? r : box.x - r, top ? r : box.y - r);
		bool in_corner = (left ? p.x < r : p.x > box.x - r) && (top ? p.y < r : p.y > box.y - r);
		if (in_corner && distance(p, c) > r) {
			discard;
		}
	}
}
