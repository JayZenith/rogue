shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled;
// Whole flock flies on the GPU: each instance orbits with its own phase.
varying float shade;
void vertex() {
	vec4 k = INSTANCE_CUSTOM;
	float flock = floor(k.w * 2.99);
	float dir = flock == 1.0 ? -1.0 : 1.0;
	float a = TIME * (0.16 + 0.03 * flock) * dir + k.x * 0.9 + flock * 2.1;
	float r = 34.0 + flock * 19.0 + k.y * 9.0;
	vec3 c = vec3(cos(a) * r, 27.0 + flock * 8.0 + k.z * 5.0 + sin(TIME * 0.4 + k.x * 9.0) * 1.6, sin(a) * r * 0.8);
	vec3 fwd = normalize(vec3(-sin(a), 0.0, cos(a) * 0.8)) * dir;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	float glide = smoothstep(-0.2, 0.5, sin(TIME * 0.7 + k.x * 40.0));
	float flap = sin(TIME * 11.0 + k.y * 30.0) * 0.55 * glide + 0.12;
	VERTEX = c + side * VERTEX.x * 1.6 + fwd * VERTEX.z * 1.6 + vec3(0.0, abs(VERTEX.x) * flap, 0.0);
	shade = 0.05 + 0.10 * k.z;
}
void fragment() { ALBEDO = vec3(shade, shade, shade * 1.1); }
