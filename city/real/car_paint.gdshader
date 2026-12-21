shader_type spatial;
// Car body: clear-coated paint, with arches, sills, shut lines and grille
// drawn in object space (length = X, metres).
uniform vec3 paint : source_color = vec3(0.6);
uniform vec3 band : source_color = vec3(0.05, 0.12, 0.4);
uniform float band_on = 0.0;
varying vec3 p;
varying vec3 on;

void vertex() { p = VERTEX; on = NORMAL; }

float line(float d, float w) { float a = fwidth(d) + 0.0005; return 1.0 - smoothstep(w, w + a, abs(d)); }

void fragment() {
	vec3 c = paint;
	float black = 0.0;
	float side = step(0.6, abs(on.z));
	float rw = length(vec2(abs(p.x) - 1.42, p.y - 0.34));
	black = max(black, side * (1.0 - smoothstep(0.405, 0.415, rw)));
	black = max(black, 1.0 - smoothstep(0.30, 0.31, p.y));
	black = max(black, step(0.55, on.x) * step(abs(p.z), 0.44) * step(0.33, p.y) * step(p.y, 0.47));
	float door = side * step(0.36, p.y);
	float seam = door * max(line(p.x - 0.92, 0.007), max(line(p.x + 0.12, 0.007), line(p.x + 1.02, 0.007)));
	seam = max(seam, step(0.6, on.y) * max(line(p.x - 1.18, 0.008), line(p.x + 1.62, 0.008)));
	float handle = door * step(abs(p.y - 0.80), 0.014) * max(step(abs(p.x - 0.02), 0.09), step(abs(p.x + 0.90), 0.08));
	c = mix(c, band, band_on * side * step(0.60, p.y) * step(p.y, 0.72));
	c = mix(c, vec3(0.015), max(black, max(seam, handle) * 0.9));
	ALBEDO = c;
	METALLIC = 0.25 * (1.0 - black);
	ROUGHNESS = mix(0.34, 0.7, black);
	CLEARCOAT = 1.0 - black;
	CLEARCOAT_ROUGHNESS = 0.04;
}
