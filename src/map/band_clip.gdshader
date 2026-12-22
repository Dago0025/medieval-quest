shader_type canvas_item;
// Fasce dei regni (13/12/2026, Federico: «i confini degli imperi sono frammentati come sbavati, servono ben definiti e
// continui»). Ogni pezzo di confine tra proprietari diversi si disegna centrato sul confine, largo il doppio della fascia e
// pieno, dentro un CanvasGroup che applica la trasparenza una volta sola (niente macchie dove i pezzi si sovrappongono).
// Ogni pixel prende il colore del proprietario della regione in cui cade: la bitmap degli indici (index_tex, la stessa dello
// shader della mappa) dice la regione, band_table (una voce per indice) il colore del proprietario. Il bordo verso il
// confine e' interpolato tra i quattro pixel vicini, quindi liscio anche da vicino.
//
// Dal 22/12/2026 (scatti, issue #1) la geometria e' una mesh per riquadro costruita una volta sola
// (BorderLayer.band_arrays): un rettangolo per segmento, allargato qui di `half_px` e con le estremita' tonde. COLOR = i due
// gruppi del pezzo (12 bit ciascuno) e l'angolo del rettangolo; group_table (una voce per gruppo) da' i loro proprietari,
// e un pezzo tra due regioni dello stesso padrone sparisce. Zoom e conquiste non ricostruiscono niente.

uniform sampler2D index_tex : filter_nearest, repeat_disable;
uniform sampler2D band_table : filter_nearest, repeat_disable;
uniform sampler2D group_table : filter_nearest, repeat_disable;
uniform float unit = 1.0;      // pixel della mappa per pixel della vista
uniform float half_px = 9.0;   // mezza larghezza in pixel della vista (una fascia per lato)

varying vec2 map_pos;
varying vec2 along;              // distanza dai due estremi del segmento (pixel della vista, negativa oltre l'estremo)
varying float across;
varying flat vec3 color_a;
varying flat vec3 color_b;
varying flat vec2 has_color;

void vertex() {
	ivec4 raw = ivec4(COLOR * 255.0 + 0.5);
	int group_a = raw.r + (raw.g & 15) * 256;
	int group_b = raw.b + ((raw.g >> 4) & 15) * 256;
	vec4 ca = texelFetch(group_table, ivec2(group_a, 0), 0);
	vec4 cb = texelFetch(group_table, ivec2(group_b, 0), 0);
	color_a = ca.rgb;
	color_b = cb.rgb;
	has_color = vec2(ca.a, cb.a);
	float at_end = (raw.a & 1) == 1 ? 1.0 : 0.0;
	float side = (raw.a & 2) == 2 ? 1.0 : -1.0;
	float seg = length(UV);
	vec2 dir = UV / max(seg, 0.0001);
	float ext = half_px + 1.0;
	across = side * ext;
	float over = at_end > 0.5 ? ext : -ext;
	along = vec2(at_end * seg / unit + over, (1.0 - at_end) * seg / unit - over);
	VERTEX += (vec2(-dir.y, dir.x) * across + dir * over) * unit;
	bool same = ca.a < 0.5 && cb.a < 0.5 || ca.a > 0.5 && cb.a > 0.5 && distance(ca.rgb, cb.rgb) < 0.002;
	if (same) {
		VERTEX = vec2(-1e6);   // tutti i vertici nello stesso punto: niente da disegnare
	}
	map_pos = VERTEX;
}

vec4 owner_at(ivec2 p) {
	ivec2 s = textureSize(index_tex, 0);
	p = clamp(p, ivec2(0), s - ivec2(1));
	vec4 t = texelFetch(index_tex, p, 0);
	int idx = int(t.r * 255.0 + 0.5) + int(t.g * 255.0 + 0.5) * 256;
	ivec2 ts = textureSize(band_table, 0);
	return texelFetch(band_table, ivec2(clamp(idx, 0, ts.x - 1), 0), 0);
}

vec2 owned(ivec2 p) {
	vec4 o = owner_at(p);
	if (o.a < 0.5) {
		return vec2(0.0);
	}
	return vec2(distance(o.rgb, color_a) < 0.01 ? has_color.x : 0.0, distance(o.rgb, color_b) < 0.01 ? has_color.y : 0.0);
}

void fragment() {
	float beyond = max(0.0, max(-along.x, -along.y));
	float edge = clamp(half_px + 0.5 - length(vec2(beyond, across)), 0.0, 1.0);
	if (edge <= 0.0) {
		discard;
	}
	vec2 p = map_pos - vec2(0.5);
	ivec2 i = ivec2(floor(p));
	vec2 f = fract(p);
	vec2 v = mix(mix(owned(i), owned(i + ivec2(1, 0)), f.x), mix(owned(i + ivec2(0, 1)), owned(i + ivec2(1, 1)), f.x), f.y);
	vec2 a = smoothstep(vec2(0.3), vec2(0.7), v);
	float total = 1.0 - (1.0 - a.x) * (1.0 - a.y);
	if (total <= 0.0) {
		discard;
	}
	vec3 rgb = (color_b * a.y + color_a * a.x * (1.0 - a.y)) / total;
	COLOR = vec4(rgb, total * edge);
}
