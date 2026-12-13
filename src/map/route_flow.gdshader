shader_type canvas_item;
// Linea di una rotta commerciale (13/12/2026): colore pieno con un flusso di trattini chiari che scorre lungo la linea.
// UV.x cresce di 1 ogni "larghezza" della linea (Line2D in modo TILE con una texture quadrata), quindi i trattini restano
// della stessa misura sullo schermo; UV.y va da un bordo all'altro (bordi sfumati).

uniform vec4 base_color : source_color = vec4(0.89, 0.65, 0.24, 1.0);
uniform vec4 flow_color : source_color = vec4(1.0, 0.96, 0.84, 1.0);
uniform float period = 6.0;      // lunghezza di un trattino piu' il vuoto, in larghezze
uniform float duty = 0.3;        // parte del periodo occupata dal trattino
uniform float speed = 0.5;       // periodi al secondo
uniform float running = 1.0;     // 0 = linea ferma e tratteggiata (rotta interrotta)

void fragment() {
	float edge = smoothstep(0.0, 0.22, UV.y) * smoothstep(1.0, 0.78, UV.y);
	float u = fract(UV.x / period - TIME * speed * running);
	float soft = 0.06;
	float dash = smoothstep(0.0, soft, u) * (1.0 - smoothstep(duty, duty + soft, u));
	vec4 c = base_color;
	if (running > 0.5) {
		c = mix(base_color, flow_color, dash);
	} else {
		// interrotta: tratteggio fermo, meta' periodo pieno e meta' vuoto
		float gap = step(0.5, fract(UV.x / (period * 0.6)));
		c.a *= 1.0 - gap;
	}
	COLOR = vec4(c.rgb, c.a * edge * COLOR.a);
}
