shader_type spatial;
// Cast concrete up to 8 m, insulated ribbed cladding above.
uniform sampler2D diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wet = 0.0; // something dark running down from the roof
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
varying vec3 wp;
varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	bool xf = abs(wn.x) > 0.5;
	vec2 m = vec2(xf ? wp.z : wp.x, wp.y);
	vec3 t = texture(diff, vec2(m.x, -m.y) / 4.0).rgb;
	vec2 tn = texture(nor, vec2(m.x, -m.y) / 4.0).xy * 2.0 - 1.0;
	vec3 T = xf ? vec3(0, 0, 1) : vec3(1, 0, 0);
	vec3 c = vec3(dot(t, vec3(0.33))) * vec3(0.98, 1.0, 1.04);
	float r = 0.8;
	float bend = tn.x * 0.8;
	// Formwork joints and tie holes.
	vec2 pf = fract(m / vec2(2.4, 2.66));
	float px = fwidth(m.x);
	float joint = 1.0 - smoothstep(0.004, 0.008 + px, min(min(pf.x, 1.0 - pf.x), min(pf.y, 1.0 - pf.y)));
	vec2 th = (abs(pf - 0.5) - vec2(0.3)) * vec2(2.4, 2.66);
	float tie = 1.0 - smoothstep(0.025, 0.03 + px, length(th));
	c *= 1.0 - 0.45 * max(joint, tie);
	// No two pours the same grey; rust under the ties, damp down from the joints.
	c *= 0.80 + 0.34 * h21(floor(m / vec2(2.4, 2.66)) + 3.0);
	float weep = smoothstep(0.55, 0.85, vn(vec2(m.x * 2.6, m.y * 0.10))) * smoothstep(0.0, 1.8, fract(m.y / 2.66) * 2.66);
	c *= mix(vec3(1.0), vec3(0.62, 0.58, 0.54), weep * 0.7);
	r = mix(r, 0.55, weep * 0.5);
	// Paint up to shoulder height and a bit, worn off where trolleys have been.
	float paint = step(m.y, 2.66) * smoothstep(0.30, 0.42, vn(m * vec2(1.1, 3.0)) * 0.6 + vn(m * 9.0) * 0.4 + 0.25 * step(1.0, m.y));
	c = mix(c, vec3(0.055, 0.105, 0.150) * (0.7 + 1.2 * t.r), paint * 0.88);
	c = mix(c, vec3(0.55, 0.36, 0.04), paint * step(2.50, m.y));
	r = mix(r, 0.48, paint);
	if (m.y > 8.0) {
		float k = m.x / 0.3;
		float w = sin(k * TAU);
		float fade = 1.0 - smoothstep(0.25, 0.7, fwidth(k));
		bend = cos(k * TAU) * 0.55 * fade;
		c = vec3(0.40, 0.42, 0.45) * (0.92 + 0.10 * w * fade) * (0.86 + 0.28 * t.r);
		float lap = 1.0 - smoothstep(0.01, 0.02 + px, abs(fract(m.y / 6.0) - 0.5) * 6.0);
		c *= 1.0 - 0.5 * lap;
		r = 0.46;
	}
	c *= mix(0.6, 1.0, smoothstep(0.0, 1.6, m.y));
	c *= mix(0.45, 1.0, smoothstep(0.0, 0.12, abs(m.y - 8.0)));
	if (wet > 0.0) {
		float run = vn(vec2(m.x * 0.35, m.y * 0.03 + 5.0)) * 0.55 + vn(vec2(m.x * 1.9, m.y * 0.06)) * 0.30 + vn(vec2(m.x * 6.5 + 0.3 * sin(m.y * 1.3), m.y * 0.12 + TIME * 0.02)) * 0.15;
		run = smoothstep(0.50, 0.60, run) * wet;
		c *= mix(vec3(1.0), vec3(0.20, 0.13, 0.13), run);
		r = mix(r, 0.12, run);
		bend *= 1.0 - 0.5 * run;
	}
	ALBEDO = c;
	ROUGHNESS = r;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn + T * bend + vec3(0, 1, 0) * (m.y > 8.0 ? 0.0 : tn.y * 0.8), 0.0)).xyz);
}
