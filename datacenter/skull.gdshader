shader_type spatial;
// Its face: old bone under a skin that dried on, split, and wept.
uniform float hit_flash = 0.0;
uniform vec3 hit_color = vec3(1.0, 0.62, 0.42);
uniform float grain = 1.0; // finer on the face than on the rest of it
uniform float tone = 1.0;
uniform float rim_energy = 0.0;
uniform float rim_gain = 0.0;
uniform float wet = 1.0;
varying vec3 op;
float h13(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vn(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h13(i), h13(i + vec3(1, 0, 0)), f.x), mix(h13(i + vec3(0, 1, 0)), h13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h13(i + vec3(0, 0, 1)), h13(i + vec3(1, 0, 1)), f.x), mix(h13(i + vec3(0, 1, 1)), h13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
// Height: folds hanging downwards, with cracks cut into them.
float skin(vec3 p) {
	vec3 q = p + 0.12 * vec3(vn(p * 5.0), vn(p * 5.0 + 7.0), vn(p * 5.0 + 13.0));
	float fold = 1.0 - abs(2.0 * vn(q * vec3(21.0, 3.6, 21.0)) - 1.0);
	float crack = smoothstep(0.0, 0.055, abs(vn(q * vec3(9.0, 3.4, 9.0) + 3.0) - 0.5));
	return fold * 0.34 + vn(p * 38.0) * 0.16 - (1.0 - crack) * 0.30;
}
void vertex() { op = VERTEX * grain + vec3(20.0); }
void fragment() {
	float h = skin(op);
	float e = 0.012;
	vec3 g = vec3(skin(op + vec3(e, 0, 0)) - h, skin(op + vec3(0, e, 0)) - h, skin(op + vec3(0, 0, e)) - h) / e;
	float fade = 1.0 - smoothstep(0.01, 0.05, fwidth(op.x) + fwidth(op.y));
	vec3 n = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * g);
	NORMAL = normalize(NORMAL - (n - NORMAL * dot(n, NORMAL)) * min(length(g) * 0.10, 0.85) * fade);
	float wept = smoothstep(0.56, 0.74, vn(vec3(op.x * 12.0, op.y * 0.7, op.z * 12.0)));
	vec3 c = mix(vec3(0.050, 0.042, 0.038), vec3(0.215, 0.195, 0.165), smoothstep(-0.25, 0.55, h));
	c *= 0.45 + 0.75 * vn(op * 2.7);
	c = mix(c, vec3(0.018, 0.010, 0.008), wept * 0.75);
	ALBEDO = c * tone;
	ROUGHNESS = mix(mix(0.85, 0.66, wet), 0.30, wept * wet);
	SPECULAR = mix(0.18, 0.38, wet);
	EMISSION = hit_color * hit_flash * 0.5 + vec3(0.4, 0.55, 0.8) * rim_energy * rim_gain * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
}
