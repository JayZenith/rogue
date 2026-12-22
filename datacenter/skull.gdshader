shader_type spatial;
// Its face: old bone under a skin that dried on, split, and wept.
uniform float hit_flash = 0.0;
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
	float fold = 1.0 - abs(2.0 * vn(q * vec3(11.0, 3.2, 11.0)) - 1.0);
	float crack = smoothstep(0.0, 0.10, abs(vn(q * 6.5 + 3.0) - 0.5));
	return fold * 0.55 + vn(p * 34.0) * 0.18 - (1.0 - crack) * 0.75;
}
void vertex() { op = VERTEX + vec3(20.0); }
void fragment() {
	float h = skin(op);
	float e = 0.012;
	vec3 g = vec3(skin(op + vec3(e, 0, 0)) - h, skin(op + vec3(0, e, 0)) - h, skin(op + vec3(0, 0, e)) - h) / e;
	float fade = 1.0 - smoothstep(0.01, 0.05, fwidth(op.x) + fwidth(op.y));
	vec3 n = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * g);
	NORMAL = normalize(NORMAL - (n - NORMAL * dot(n, NORMAL)) * min(length(g) * 0.10, 0.85) * fade);
	float wept = smoothstep(0.52, 0.66, vn(vec3(op.x * 9.0, op.y * 0.9, op.z * 9.0)));
	vec3 c = mix(vec3(0.06, 0.045, 0.040), vec3(0.34, 0.29, 0.235), smoothstep(-0.25, 0.65, h));
	c *= 0.55 + 0.6 * vn(op * 2.7);
	c = mix(c, vec3(0.030, 0.004, 0.003), wept * 0.88);
	ALBEDO = c;
	ROUGHNESS = mix(0.62, 0.16, wept);
	SPECULAR = 0.55;
	EMISSION = vec3(1.0, 0.3, 0.2) * hit_flash * 0.5;
}
