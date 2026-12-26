shader_type sky;
// After the rain, late in the day: a low sun in a gap between the towers, torn cloud
// lit from underneath, clean blue where it has cleared. Drawn once into the radiance
// map, and otherwise three reads of one small texture.
uniform sampler2D macro : filter_linear_mipmap, repeat_enable;
uniform vec3 sun = vec3(-0.6, 0.35, -0.7);
uniform vec3 street = vec3(0.13, 0.13, 0.145);
uniform float dusk = 0.0; // 1: it has just gone down, and what is left is blue

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 where = normalize(sun - vec3(0.0, 0.42 * dusk, 0.0));
	float to_sun = max(dot(d, where), 0.0);
	float side = clamp(0.5 + 0.5 * dot(d.xz, normalize(sun.xz)) / max(length(d.xz), 0.02), 0.0, 1.0);
	vec3 low = mix(vec3(0.50, 0.56, 0.72), vec3(1.55, 0.92, 0.52), pow(side, 2.2));
	vec3 mid = mix(vec3(0.24, 0.36, 0.60), vec3(0.62, 0.60, 0.62), pow(side, 3.0));
	vec3 high = vec3(0.075, 0.15, 0.34);
	low = mix(low, mix(vec3(0.20, 0.31, 0.62), vec3(2.3, 0.95, 0.40), pow(side, 2.2)), dusk);
	mid = mix(mid, mix(vec3(0.11, 0.20, 0.50), vec3(0.75, 0.44, 0.50), pow(side, 2.6)), dusk);
	high = mix(high, vec3(0.035, 0.085, 0.27), dusk);
	vec3 c = mix(low, mid, smoothstep(0.0, 0.26, up));
	c = mix(c, high, smoothstep(0.16, 0.85, up));
	// Cloud, on a flat ceiling a long way up.
	vec2 at = d.xz / (up + 0.11);
	float n = texture(macro, at * vec2(0.050, 0.085) + 0.13).r * 0.62 + texture(macro, at * vec2(0.17, 0.27) + 0.41).r * 0.28 + texture(macro, at * vec2(0.55, 0.80)).r * 0.10;
	float cover = smoothstep(0.47, 0.66, n) * smoothstep(0.015, 0.14, up);
	float thick = smoothstep(0.54, 0.78, n);
	vec3 lit = mix(vec3(0.62, 0.62, 0.74), vec3(2.1, 1.22, 0.70), pow(side, 1.6)) * (0.75 + 1.3 * pow(to_sun, 6.0));
	vec3 belly = mix(vec3(0.24, 0.28, 0.40), vec3(0.42, 0.33, 0.38), side);
	lit = mix(lit, mix(vec3(0.20, 0.27, 0.52), vec3(1.9, 0.80, 0.52), pow(side, 2.0)), dusk);
	belly = mix(belly, mix(vec3(0.08, 0.13, 0.30), vec3(0.20, 0.17, 0.34), side), dusk);
	c = mix(c, mix(lit, belly, thick), cover * mix(0.90, 0.75, dusk));
	c += vec3(1.0, 0.60, 0.28) * (pow(to_sun, 7.0) * 0.55 + pow(to_sun, 60.0) * 1.6) * (1.0 - 0.45 * cover * thick) * (1.0 - 0.55 * dusk);
	if (!AT_CUBEMAP_PASS) {
		c += vec3(26.0, 17.0, 9.0) * smoothstep(0.99955, 0.99985, dot(d, sun)) * (1.0 - smoothstep(0.0, 0.35, dusk));
	}
	c = mix(c, street, smoothstep(0.01, -0.06, d.y));
	COLOR = min(max(c, vec3(0.0)), vec3(AT_CUBEMAP_PASS ? 6.0 : 40.0));
}
