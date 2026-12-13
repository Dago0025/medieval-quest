shader_type canvas_item;
// Fasce dei regni (13/12/2026, Federico: «i confini degli imperi sono frammentati come sbavati, servono ben definiti e
// continui»). Ogni pezzo di confine tra proprietari diversi si disegna centrato sul confine, largo il doppio della fascia,
// pieno e del colore del proprietario, dentro un CanvasGroup che applica la trasparenza una volta sola (niente macchie dove
// i pezzi si sovrappongono). Qui si tiene solo la meta' che cade nelle regioni di quel proprietario: la bitmap degli
// indici (index_tex, la stessa dello shader della mappa) dice la regione, band_table (una voce per indice) il colore del
// suo proprietario. Il bordo verso il confine e' interpolato tra i quattro pixel vicini, quindi liscio anche da vicino.

uniform sampler2D index_tex : filter_nearest, repeat_disable;
uniform sampler2D band_table : filter_nearest, repeat_disable;

varying vec2 map_pos;

void vertex() {
	map_pos = VERTEX;
}

int index_at(ivec2 p) {
	ivec2 s = textureSize(index_tex, 0);
	p = clamp(p, ivec2(0), s - ivec2(1));
	vec4 t = texelFetch(index_tex, p, 0);
	return int(t.r * 255.0 + 0.5) + int(t.g * 255.0 + 0.5) * 256;
}

float owned(ivec2 p, vec3 c) {
	ivec2 ts = textureSize(band_table, 0);
	vec4 o = texelFetch(band_table, ivec2(clamp(index_at(p), 0, ts.x - 1), 0), 0);
	return (o.a > 0.5 && distance(o.rgb, c) < 0.01) ? 1.0 : 0.0;
}

void fragment() {
	vec2 p = map_pos - vec2(0.5);
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
	float v = mix(mix(owned(i, COLOR.rgb), owned(i + ivec2(1, 0), COLOR.rgb), f.x),
		mix(owned(i + ivec2(0, 1), COLOR.rgb), owned(i + ivec2(1, 1), COLOR.rgb), f.x), f.y);
	float a = smoothstep(0.3, 0.7, v);
	if (a <= 0.0) {
		discard;
	}
	COLOR = vec4(COLOR.rgb, COLOR.a * a);
}
