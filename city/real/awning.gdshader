shader_type spatial;
render_mode cull_disabled;
uniform vec3 a : source_color = vec3(0.4, 0.05, 0.05);
uniform vec3 b : source_color = vec3(0.85, 0.82, 0.75);
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float s = smoothstep(0.48, 0.52, abs(fract(p.x * 1.6) - 0.5) * 2.0);
	float weave = 0.94 + 0.06 * sin(p.x * 400.0) * sin(p.y * 400.0 + p.z * 400.0) * (1.0 - smoothstep(0.002, 0.006, fwidth(p.x)));
	vec3 c = mix(a, b, s) * weave * mix(0.72, 1.0, fract(sin(floor(p.x * 1.6) * 12.9) * 437.5));
	ALBEDO = c;
	ROUGHNESS = 0.92;
	BACKLIGHT = c * 0.5;
}
