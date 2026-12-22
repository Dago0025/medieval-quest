shader_type canvas_item;
// Velo anticato sopra la plancia e le decorazioni (richiesta di Federico del 04/12/2026: «un layer overlay anticato su tutta
// la mappa, decorazioni incluse»; poi «sembra piu' sporca che antica: meno imperfezioni e un leggero effetto seppia»).
// Legge i colori gia' disegnati (plancia e decorazioni), li vira verso il seppia e poi li moltiplica per una pergamena
// appena segnata: tinta calda, macchie larghe e aloni leggeri, rari puntini di ruggine, pieghe, bordi appena bruniti, grana.
// Tutto procedurale e fisso sulla mappa: le coordinate sono i pixel della plancia (AgedLayer disegna un rettangolo grande come
// la mappa dall'origine), quindi niente immagini e stesso aspetto a ogni zoom.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec2 map_size = vec2(12960.0, 5396.0);
uniform float strength : hint_range(0.0, 1.5) = 1.0;
uniform vec3 paper_tint : source_color = vec3(1.0, 0.94, 0.82);
uniform vec3 stain_color : source_color = vec3(0.80, 0.66, 0.46);
uniform vec3 edge_color : source_color = vec3(0.66, 0.46, 0.30);
uniform float sepia_amount : hint_range(0.0, 1.0) = 0.32;   // viraggio seppia dei colori sotto
uniform vec3 sepia_tone : source_color = vec3(1.08, 0.95, 0.76);
uniform float tint_amount = 0.22;
uniform float mottle_amount = 0.06;
uniform float ring_amount = 0.08;
uniform float fox_amount = 0.14;
uniform float crease_amount = 0.03;
uniform float edge_px = 300.0;   // Federico, 04/12/2026: «un po' troppo marcati i bordi» (era 420)
uniform float edge_amount = 0.14;   // (era 0.42, poi 0.24)
uniform float grain_amount = 0.025;

varying vec2 map_pos;

void vertex() {
	map_pos = VERTEX;
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int k = 0; k < 5; k++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.7);
		a *= 0.5;
	}
	return v;
}

// mescola verso un colore di moltiplicazione: 0 = nessun effetto
vec3 darken(vec3 base, vec3 col, float amount) {
	return mix(base, base * col, clamp(amount, 0.0, 1.0));
}

void fragment() {
	vec2 p = map_pos;
	float px = max(fwidth(p.x), 0.0001);   // pixel della mappa per pixel dello schermo
	vec3 m = vec3(1.0);
	// tinta calda della pergamena, piu' carica dove la carta e' ingiallita (macchie larghe)
	float large = fbm(p / 1500.0);
	m = darken(m, paper_tint, tint_amount * (0.65 + 0.7 * large));
	// macchie medie
	float mid = fbm(p / 420.0 + vec2(31.0, 7.0));
	m = darken(m, stain_color, mottle_amount * smoothstep(0.45, 0.85, mid));
	// aloni d'acqua: bordo scuro di una macchia larga
	float st = fbm(p / 900.0 + vec2(5.0, 77.0));
	// I rumori che servono solo in pochi pixel (aloni, ruggine, pieghe, bordi) si calcolano solo li': stesso disegno, meno
	// della meta' del lavoro per la scheda video (22/12/2026, scatti segnalati sulla issue #1).
	float ring = smoothstep(0.035, 0.0, abs(st - 0.62));
	if (ring > 0.0) {
		ring *= smoothstep(0.55, 0.75, fbm(p / 2600.0 + vec2(3.0, 3.0)));
	}
	m = darken(m, stain_color, ring_amount * ring);
	// puntini di ruggine (foxing): pochi, sparsi a gruppi
	vec2 cell = floor(p / 46.0);
	float h = hash(cell);
	if (h >= 0.994) {
		vec2 c = (cell + 0.25 + 0.5 * vec2(hash(cell + 3.1), hash(cell + 7.7))) * 46.0;
		float r = 3.0 + 9.0 * hash(cell + 1.9);
		float dot_on = smoothstep(0.5, 0.7, fbm(p / 1800.0 + vec2(11.0, 0.0)));
		// contorno irregolare e centro piu' chiaro, come le macchie vere
		vec2 q = p - c;
		float wob = 1.0 + 0.6 * (vnoise(q / r * 1.3 + h * 97.0) - 0.5);
		float dist = length(q) * wob;
		float fox = dot_on * smoothstep(r + px, r * 0.35, dist) * (0.55 + 0.45 * smoothstep(0.0, r, dist)) * (0.6 + 0.6 * vnoise(q / 2.0));
		m = darken(m, stain_color * 0.8, fox_amount * fox);
	}
	// pieghe del foglio (un terzo e due terzi in larghezza, meta' in altezza), leggere e irregolari
	float w = 22.0 + px;
	float cr = 0.0;
	cr = max(cr, smoothstep(w, 0.0, abs(p.x - map_size.x / 3.0 + 40.0 * (vnoise(vec2(p.y / 300.0, 1.0)) - 0.5))));
	cr = max(cr, smoothstep(w, 0.0, abs(p.x - 2.0 * map_size.x / 3.0 + 40.0 * (vnoise(vec2(p.y / 300.0, 5.0)) - 0.5))));
	cr = max(cr, smoothstep(w, 0.0, abs(p.y - map_size.y / 2.0 + 40.0 * (vnoise(vec2(p.x / 300.0, 9.0)) - 0.5))));
	if (cr > 0.0) {
		m = darken(m, edge_color, crease_amount * cr * (0.6 + 0.8 * fbm(p / 200.0)));
	}
	// bordi bruniti, con il contorno consumato
	float d = min(min(p.x, map_size.x - p.x), min(p.y, map_size.y - p.y));
	if (d < edge_px * 1.3) {   // oltre, il consumo (al massimo 0,3 volte edge_px) non arriva
		float wear = (fbm(p / 160.0 + vec2(2.0, 40.0)) - 0.5) * edge_px * 0.6;
		float e = 1.0 - smoothstep(0.0, edge_px, d + wear);
		m = darken(m, edge_color, edge_amount * e * e);
	}
	// grana fine della carta, spenta da lontano (niente sfarfallio)
	if (px < 1.6) {
		float g = vnoise(p / 2.5) - 0.5;
		m *= 1.0 - grain_amount * g * clamp(1.6 - px, 0.0, 1.0);
	}
	vec3 base = texture(screen_tex, SCREEN_UV).rgb;
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	vec3 aged = mix(base, clamp(lum * sepia_tone, 0.0, 1.0), sepia_amount) * m;
	COLOR = vec4(mix(base, aged, strength), 1.0);
}
