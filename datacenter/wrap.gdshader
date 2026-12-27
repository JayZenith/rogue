shader_type spatial;
// Insulation wound round and round it, a very long time ago. Each turn lies over the last.
uniform float hit_flash = 0.0;
uniform vec3 hit_color = vec3(1.0, 0.62, 0.42);
uniform float rim_energy = 0.0;
uniform float turns = 2.3;
varying vec3 op;
float h13(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vn(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h13(i), h13(i + vec3(1, 0, 0)), f.x), mix(h13(i + vec3(0, 1, 0)), h13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h13(i + vec3(0, 0, 1)), h13(i + vec3(1, 0, 1)), f.x), mix(h13(i + vec3(0, 1, 1)), h13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float lay(vec3 p) { return p.y * turns + 0.55 * p.x + 0.9 * vn(p * vec3(0.9, 0.5, 0.9)) + 0.16 * vn(p * 5.0); }
float high(vec3 p) {
	float f = fract(lay(p));
	return smoothstep(0.0, 0.10, f) * (1.0 - 0.55 * f) * 0.5 + 0.10 * vn(p * vec3(6.0, 26.0, 6.0));
}
void vertex() { op = VERTEX + vec3(20.0); }
void fragment() {
	float h = high(op);
	float e = 0.02;
	vec3 g = vec3(high(op + vec3(e, 0, 0)) - h, high(op + vec3(0, e, 0)) - h, high(op + vec3(0, 0, e)) - h) / e;
	float fade = 1.0 - smoothstep(0.03, 0.16, fwidth(op.x) + fwidth(op.y));
	vec3 n = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * g + vec3(0.00001));
	NORMAL = normalize(NORMAL - (n - NORMAL * dot(n, NORMAL)) * min(length(g) * 0.16, 0.8) * fade);
	float l = lay(op);
	float f = fract(l);
	vec3 c = mix(vec3(0.085, 0.074, 0.064), vec3(0.205, 0.188, 0.160), h13(vec3(floor(l), 3.0, 7.0)) * 0.6 + 0.4 * vn(op * 3.0));
	c *= mix(0.22, 1.0, smoothstep(0.0, 0.16, f)) * (0.6 + 0.55 * vn(op * 1.1));
	ALBEDO = c;
	ROUGHNESS = 0.88;
	SPECULAR = 0.2;
	EMISSION = hit_color * hit_flash * 0.4 + vec3(0.4, 0.55, 0.8) * rim_energy * 0.035 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
}
