shader_type spatial;
// Alloy wheel drawn on the hub cap (cylinder axis = Y, radius 0.21 m).
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float r = length(p.xz) / 0.21;
	float a = atan(p.z, p.x);
	float s = abs(fract(a / TAU * 5.0) - 0.5) * 2.0;
	float spoke = smoothstep(0.42, 0.52, s + r * 0.12);
	float metal = max(max(step(0.86, r), step(r, 0.24)), spoke);
	metal *= 1.0 - step(abs(r - 0.15), 0.02);
	ALBEDO = mix(vec3(0.012), vec3(0.55, 0.56, 0.58), metal);
	METALLIC = metal * 0.9;
	ROUGHNESS = mix(0.8, 0.32, metal);
}
