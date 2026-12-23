shader_type spatial;
// Any unit box scaled to size: painted steel, a transit case, or a cast column.
// It knows its own size in metres, so every edge gets a bevel and wears there.
uniform sampler2D diff : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.2);
uniform float metal = 0.5;
uniform float rough = 0.45;
uniform float wear = 0.6;
uniform float bevel = 0.03;
uniform float metres = 2.2;
uniform float mean = 0.0655; // how bright the scan is on average
uniform int kind = 0; // 0 plate, 1 transit case, 2 column, 3 hazard paint
varying vec3 p;
varying vec3 ln;
varying flat vec3 hs;
varying flat vec3 ax;
varying flat vec3 ay;
varying flat vec3 az;
varying flat vec3 seat;
float h21(vec2 q) { q = fract(q * vec2(123.34, 456.21)); q += dot(q, q + 45.32); return fract(q.x * q.y); }
void vertex() {
	hs = 0.5 * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	p = VERTEX * hs * 2.0;
	ln = NORMAL;
	ax = normalize(MODEL_MATRIX[0].xyz);
	ay = normalize(MODEL_MATRIX[1].xyz);
	az = normalize(MODEL_MATRIX[2].xyz);
	seat = MODEL_MATRIX[3].xyz;
}
void fragment() {
	vec3 an = abs(ln);
	vec2 q; vec2 h; vec3 U; vec3 V; vec3 N;
	bool side = true;
	if (an.x > 0.5) { q = p.zy; h = hs.zy; U = az; V = ay; N = ax * sign(ln.x); }
	else if (an.y > 0.5) { q = p.xz; h = hs.xz; U = ax; V = az; N = ay * sign(ln.y); side = false; }
	else { q = p.xy; h = hs.xy; U = ax; V = ay; N = az * sign(ln.z); }
	float px = max(fwidth(q.x), fwidth(q.y));
	vec2 at = q / metres + vec2(h21(seat.xz), h21(seat.zy + 3.0));
	vec3 tex = texture(diff, at).rgb;
	// The scan is only its marks and dirt; the paint is ours.
	float g = dot(tex, vec3(0.35, 0.5, 0.15)) / mean;
	float mark = texture(diff, at * 3.7 + 0.31).g / (mean * 1.3);
	vec3 c = tint * clamp(mix(1.0, g, 0.65), 0.35, 1.7);
	float r = rough + 0.14 * (1.0 - clamp(mark, 0.0, 1.6));
	float m = metal;
	vec2 d = h - abs(q);
	vec2 bend = vec2(0.0);
	if (kind == 1 && side) {
		// A moulded case: steel edging, corner caps, ribs between, two latches and a label.
		float rim = 0.13;
		float in_x = d.x - rim;
		float in_y = d.y - rim;
		float inset = min(in_x, in_y);
		float cap = step(max(d.x, d.y), 0.34);
		if (inset < 0.0 || cap > 0.5) {
			c = vec3(0.115, 0.12, 0.13) * clamp(mark, 0.5, 1.5);
			m = 0.4; r = 0.38;
			vec2 riv = mod(q, 0.22) - 0.11;
			c *= 1.0 - 0.5 * (1.0 - smoothstep(0.012, 0.018 + px, length(riv))) * (1.0 - smoothstep(0.004, 0.02, px));
		} else {
			float rib = q.y / 0.30;
			float fade = 1.0 - smoothstep(0.05, 0.16, px);
			float s = fract(rib) - 0.5;
			bend.y += (smoothstep(0.42, 0.34, abs(s)) - smoothstep(0.30, 0.22, abs(s))) * sign(s) * 0.7 * fade;
			c *= mix(1.0, 0.80 + 0.32 * smoothstep(0.36, 0.28, abs(s)), fade);
			c *= mix(0.45, 1.0, smoothstep(0.0, 0.05, inset));
			// Label, off to one side.
			vec2 lp = q - vec2(-h.x * 0.42, h.y * 0.22);
			vec2 lh = vec2(0.24, 0.15);
			if (all(lessThan(abs(lp), lh))) {
				float ink = step(0.42, h21(floor(vec2(lp.x / 0.022, 1.0)))) * step(abs(lp.y + 0.05), 0.045);
				ink = max(ink, step(abs(lp.y - 0.07), 0.022) * step(lp.x, 0.10) * step(0.25, h21(floor(vec2(lp.x / 0.03, 2.0)))));
				c = mix(vec3(0.62, 0.61, 0.56), vec3(0.04), ink * (1.0 - smoothstep(0.02, 0.06, px)) + 0.35 * smoothstep(0.02, 0.06, px)) * clamp(g, 0.6, 1.2);
				r = 0.6; bend = vec2(0.0);
			}
		}
		// Latches hang over the lid seam.
		float seam = abs(d.y - 0.42);
		if (q.y > 0.0) c *= mix(0.25, 1.0, smoothstep(0.006, 0.012 + px, seam));
		vec2 la = vec2(abs(q.x) - h.x * 0.52, h.y - 0.44 - q.y);
		if (all(lessThan(abs(la), vec2(0.07, 0.12)))) { c = vec3(0.50, 0.30, 0.03); m = 0.3; r = 0.45; bend = sign(la) * smoothstep(0.03, 0.0, vec2(0.07, 0.12) - abs(la)); }
	} else if (kind == 2 && side) {
		// Cast in lifts, with the marks of the formwork, inside steel up to twice his height.
		float up = q.y + h.y;
		float lift = abs(fract(up / 2.66) - 0.5) * 2.66;
		c *= mix(0.55, 1.0, smoothstep(0.006, 0.014 + px, 1.33 - lift));
		vec2 tie = vec2(abs(q.x) - h.x * 0.5, lift - 0.7);
		c *= 1.0 - 0.6 * (1.0 - smoothstep(0.022, 0.03 + px, length(tie)));
		c *= mix(0.80, 1.05, h21(vec2(floor(up / 2.66), seat.z)));
		if (up < 4.6) {
			float lip = 4.6 - up;
			c = vec3(0.21, 0.22, 0.24) * clamp(mix(1.0, g, 0.8), 0.4, 1.6);
			m = 0.25; r = 0.40;
			c *= mix(0.3, 1.0, smoothstep(0.0, 0.03, lip));
			vec2 bolt = vec2(d.x - 0.10, mod(up, 0.55) - 0.275);
			float bd = length(bolt);
			c *= mix(1.0, 0.45, (1.0 - smoothstep(0.030, 0.036 + px, abs(bd - 0.012))) * (1.0 - smoothstep(0.02, 0.05, px)));
		}
	} else if (kind == 3) {
		float st = (q.x + q.y) / 0.42;
		float aa = fwidth(st);
		float w = abs(fract(st) - 0.5);
		c = mix(c, vec3(0.022), smoothstep(0.25 - aa, 0.25 + aa, w));
		float chip = smoothstep(0.80, 0.62, mark);
		c = mix(c, vec3(0.13), chip * 0.7);
	}
	// Edges: rounded over, and rubbed back to metal.
	float b = min(bevel, min(h.x, h.y) * 0.45);
	float ok = 1.0 - smoothstep(b * 0.7, b * 2.5, px);
	vec2 e = smoothstep(vec2(b), vec2(0.0), d) * sign(q) * ok;
	bend += e;
	float rub = max(abs(e.x), abs(e.y)) * wear * clamp(mark * 0.8, 0.2, 1.2);
	c = mix(c, vec3(0.42, 0.43, 0.45), clamp(rub, 0.0, 0.85) * (kind == 2 ? 0.35 : 1.0));
	r = mix(r, 0.30, rub * 0.6);
	// Dirt gathers low down.
	if (side) c *= mix(0.62, 1.0, smoothstep(0.0, 0.7, (seat.y + q.y)));
	ALBEDO = c;
	METALLIC = m;
	ROUGHNESS = clamp(r, 0.12, 0.95);
	SPECULAR = 0.55;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(N + (U * bend.x + V * bend.y) * 0.75), 0.0)).xyz);
}
