shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// Wrapping that came loose and hangs: whatever the body does, it goes straight down,
// a long way, and moves late. UV2 is how long it is and where in its sway, COLOR.r how wide.
uniform float clock = 0.0;
uniform float ground = 0.0;
uniform vec3 pull = vec3(0.0);
uniform vec3 knee_l = vec3(0.0);
uniform vec3 knee_r = vec3(0.0);
uniform vec3 ahead = vec3(0.0, 0.0, 1.0);
uniform float hips = 0.0;
uniform float upright = 0.0;
uniform float hit_flash = 0.0;
uniform vec3 hit_color = vec3(1.0, 0.3, 0.2);
varying float along;
varying float seed;
varying float len;

float h1(float n) { return fract(sin(n * 127.1) * 43758.5); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float a = i.x + i.y * 57.0;
	return mix(mix(h1(a), h1(a + 1.0), f.x), mix(h1(a + 57.0), h1(a + 58.0), f.x), f.y);
}
// Over a knee that comes forward, not through it.
float over(vec3 p, vec3 knee) {
	vec3 d = p - knee;
	float aside = abs(dot(d, vec3(ahead.z, 0.0, -ahead.x)));
	float down = clamp((hips - p.y) / max(hips - knee.y, 1.0), 0.0, 1.0);
	return max(0.95 - dot(d, ahead), 0.0) * (1.0 - smoothstep(1.2, 3.4, aside)) * down;
}
vec3 at(vec3 root, vec3 side, float t, float l, float ph, float front) {
	float s = t * l;
	vec3 face = vec3(-side.z, 0.0, side.x);
	vec3 p = root - vec3(0.0, s, 0.0);
	p += side * (sin(s * 0.21 - clock * 0.62 + ph) + 0.5 * sin(s * 0.47 - clock * 0.93 + ph * 2.1)) * t * l * 0.022;
	p += face * (sin(s * 0.26 - clock * 0.50 + ph * 1.7) + 0.4 * sin(s * 0.6 - clock * 1.1 + ph)) * t * l * 0.030;
	p += pull * t * t * l;
	p += ahead * max(over(p, knee_l), over(p, knee_r)) * upright * front;
	// What is left of it lies on the floor and is dragged.
	float under = max(ground + 0.10 + 0.08 * h1(ph) - p.y, 0.0);
	vec2 back = pull.xz + vec2(cos(ph * 5.0), sin(ph * 5.0)) * 0.12;
	p.xz += back / max(length(back), 0.05) * under * 0.40;
	p.y += under;
	return p;
}

void vertex() {
	float t = UV.y;
	along = t;
	len = UV2.x;
	seed = UV2.y;
	vec3 side = normalize(vec3(NORMAL.x, 0.0, NORMAL.z) + vec3(0.001, 0.0, 0.0));
	vec3 c = at(VERTEX, side, t, len, seed, COLOR.g);
	vec3 d = normalize(at(VERTEX, side, t + 0.02, len, seed, COLOR.g) - at(VERTEX, side, t - 0.02, len, seed, COLOR.g) + vec3(0.0, -0.0001, 0.0));
	float turn = (0.9 * sin(seed * 3.0 + t * len * 0.22)) * t;
	vec3 x = normalize(side * cos(turn) + cross(side, d) * sin(turn));
	x = normalize(x - d * dot(x, d));
	vec3 z = cross(x, d);
	float u = UV.x * 2.0 - 1.0;
	float w = COLOR.r * mix(1.0, 0.62, t) * mix(0.35, 1.0, smoothstep(0.0, 0.10, t)) * (0.86 + 0.28 * n2(vec2(t * 7.0, seed * 9.0)));
	// Folded along its length, not a flat tape.
	VERTEX = c + x * u * w + z * (u * u - 0.4) * w * 0.55;
	NORMAL = normalize(z - x * u * 1.1);
}

void fragment() {
	float s = along * len;
	float u = UV.x * 2.0 - 1.0;
	float fray = n2(vec2(s * 2.6, seed * 31.0 + sign(u) * 9.0)) * 0.22 + n2(vec2(s * 11.0, seed * 17.0 + sign(u) * 5.0)) * 0.10;
	float torn = along + 0.16 * n2(vec2(u * 4.0, seed * 13.0)) + 0.05 * n2(vec2(u * 17.0, seed));
	if (abs(u) > 1.0 - fray || torn > 1.0) { discard; }
	float hole = n2(vec2(u * 2.2 + seed * 7.0, s * 0.9));
	if (hole > 0.90 - 0.10 * along) { discard; }
	// Never a sheet of it across his eyes: up close it thins out.
	if (smoothstep(3.0, 7.5, length(VERTEX)) < fract(52.9829 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711, 0.00584))))) { discard; }
	float thread = 0.72 + 0.28 * n2(vec2(u * 26.0 + seed, s * 1.3));
	float stain = n2(vec2(u * 1.2 + seed * 3.0, s * 0.35));
	vec3 c = mix(vec3(0.080, 0.070, 0.061), vec3(0.215, 0.197, 0.168), smoothstep(0.2, 0.8, stain)) * thread;
	c *= mix(1.0, 0.55, smoothstep(0.35, 1.0, along)) * mix(0.8, 1.1, h1(seed));
	ALBEDO = c;
	ROUGHNESS = 0.88;
	SPECULAR = 0.2;
	EMISSION = hit_color * hit_flash * 0.25;
	if (dot(NORMAL, VIEW) < 0.0) { NORMAL = -NORMAL; }
}
