shader_type spatial;
// Raised access floor: 0.6 m laminate tiles on a steel grid, perforated
// airflow tiles in the rack aisles, trolley scuffs, painted safety lanes.
varying vec3 wp;
uniform float wet = 0.0; // black coolant spreading over the tiles once the core is breached
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = wp.xz / 0.6;
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float px = max(fwidth(g.x), fwidth(g.y));
	float n = h21(cell);
	float d = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float seam = (1.0 - smoothstep(0.002, 0.005 + px * 0.8, d)) * (1.0 - smoothstep(0.15, 0.6, px)) ;
	float big = vn(wp.xz * 0.35);
	float speck = mix(vn(wp.xz * 190.0), 0.5, smoothstep(0.02, 0.10, px));
	vec3 c = vec3(0.125, 0.135, 0.150) * (0.90 + 0.12 * n) * (0.86 + 0.24 * big) * (0.90 + 0.20 * speck);
	float r = 0.085 + 0.05 * n + 0.10 * big;
	// Airflow tiles run down the cold aisles between rack rows.
	float ax = abs(wp.x);
	float aisle = step(12.0, ax) * step(ax, 13.8) + step(17.4, ax) * step(ax, 19.2);
	float vent = clamp(aisle, 0.0, 1.0) * step(0.45, h21(cell + 7.0)) * step(abs(wp.z), 42.0);
	vec2 hf = fract(f * 22.0) - 0.5;
	float hole = 1.0 - smoothstep(0.26, 0.30 + px * 22.0, length(hf));
	hole = mix(hole, 0.24, smoothstep(0.015, 0.05, px)) * step(0.06, d) * vent;
	c = mix(c, vec3(0.012), hole);
	r = mix(r, 0.7, hole);
	// Rubber scuffs and trolley tracks.
	float sc = smoothstep(0.70, 0.95, vn(vec2(wp.x * 16.0, wp.z * 0.35))) * smoothstep(0.45, 0.7, big);
	c *= 1.0 - 0.22 * sc;
	r += 0.16 * sc;
	// Worn yellow walkway edge at the nave.
	float lane = 1.0 - smoothstep(0.07, 0.07 + fwidth(wp.x), abs(ax - 5.7));
	lane *= step(-40.0, wp.z) * smoothstep(0.24, 0.40, vn(wp.xz * 3.0) * 0.6 + vn(wp.xz * 21.0) * 0.4);
	c = mix(c, vec3(0.62, 0.42, 0.04), lane);
	r = mix(r, 0.5, lane);
	c = mix(c, vec3(0.06), seam * 0.6);
	float pool = vn(wp.xz * 0.16 + 4.0) * 0.62 + vn(wp.xz * 0.7) * 0.28 + vn(wp.xz * 3.1) * 0.10;
	float soak = wet * smoothstep(0.40, 0.52, pool);
	pool = wet * smoothstep(0.50, 0.56, pool);
	c *= mix(vec3(1.0), vec3(0.34, 0.26, 0.26), soak);
	r = mix(r, 0.13, soak);
	c = mix(c, vec3(0.010, 0.003, 0.003), pool * 0.9);
	r = mix(r, 0.045, pool);
	seam *= 1.0 - pool;
	ALBEDO = c;
	ROUGHNESS = clamp(r + seam * 0.4, 0.07, 0.95);
	SPECULAR = 0.75;
	vec2 e = vec2(smoothstep(0.03, 0.0, f.x) - smoothstep(0.97, 1.0, f.x), smoothstep(0.03, 0.0, f.y) - smoothstep(0.97, 1.0, f.y)) * (1.0 - smoothstep(0.02, 0.08, px));
	// Every tile sits a hair off level, so reflections break at the seams.
	vec2 tilt = (vec2(n, h21(cell + 3.0)) - 0.5) * 0.012;
	e *= 1.0 - pool;
	vec2 rip = vec2(vn(wp.xz * 2.2 + TIME * 0.5), vn(wp.xz * 2.2 - TIME * 0.45 + 9.0)) - 0.5;
	tilt = mix(tilt, rip * 0.035 * (1.0 - smoothstep(0.05, 0.3, px)), pool);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-e.x * 0.25 + tilt.x, 1.0, -e.y * 0.25 + tilt.y)), 0.0)).xyz);
}
