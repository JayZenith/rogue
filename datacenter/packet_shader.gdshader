shader_type spatial;
render_mode unshaded;
// Cable-tray light strip: data packets stream toward the Warden.
global uniform vec4 rk_boss;
global uniform vec4 rk_wave;
global uniform vec4 rk_wave_col;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float h(float n) { return fract(sin(n * 78.233) * 43758.5453); }
void fragment() {
	float awake = step(0.0, rk_boss.w);
	float lane = floor(wp.x * 0.5);
	float dir = awake > 0.5 ? sign(rk_boss.z - wp.z + 1e-3) : -1.0;
	float spd = 9.0 + 10.0 * h(lane) + 14.0 * max(rk_boss.w, 0.0);
	float z = wp.z * dir - TIME * spd;
	float cell = floor(z / 2.6);
	float f = fract(z / 2.6);
	float pkt = step(0.45, h(cell + lane * 13.0)) * smoothstep(0.0, 0.08, f) * (1.0 - smoothstep(0.08, 0.35, f));
	float rage = awake * exp(-distance(wp.xz, rk_boss.xz) / 14.0) * (0.4 + max(rk_boss.w, 0.0));
	float band = 0.0;
	if (rk_wave.w >= 0.0) {
		float d = distance(wp, rk_wave.xyz);
		band = exp(-pow((d - rk_wave.w * 34.0) / 2.5, 2.0)) * exp(-rk_wave.w * 0.55) * rk_wave_col.a;
	}
	vec3 base = mix(vec3(0.1, 0.6, 0.95), vec3(1.0, 0.12, 0.04), clamp(rage, 0.0, 1.0));
	base = mix(base, rk_wave_col.rgb, clamp(band, 0.0, 1.0));
	ALBEDO = base * (0.9 + 6.0 * pkt + 8.0 * band);
}
