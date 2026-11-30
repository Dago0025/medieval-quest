shader_type canvas_item;
// Angoli superiori stondati per le testate dipinte delle finestre di dettaglio (veste moderna, 29/11/2026): sostituisce
// clip_children sul pannello, che annidato con altri ritagli (ritratti) nel renderer di compatibilita' disegna nero.
// `origin` e' l'angolo in alto a sinistra della testata nelle coordinate del nodo, `box` la sua misura.
uniform vec2 origin = vec2(0.0);
uniform vec2 box = vec2(100.0);
uniform float radius = 14.0;
varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 p = local_pos - origin;
	vec2 c = vec2(-1.0);
	if (p.y < radius) {
		if (p.x < radius) {
			c = vec2(radius, radius);
		} else if (p.x > box.x - radius) {
			c = vec2(box.x - radius, radius);
		}
	}
	if (c.x >= 0.0 && distance(p, c) > radius) {
		discard;
	}
}
