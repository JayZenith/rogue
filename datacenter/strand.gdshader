shader_type spatial;
render_mode cull_disabled;
// A long strand of its hair, moving as if there were water round it. `clock` is what
// it goes by: stop that and it stops, all of it, in the middle of whatever it was doing.
uniform float clock = 0.0;
uniform float phase = 0.0;
uniform float len = 3.0;
uniform float wide = 0.04;
uniform float flatness = 0.0;
uniform float sway = 0.30;
uniform vec3 dir = vec3(0.0, 1.0, 0.0);
uniform vec3 pull = vec3(0.0);
uniform vec3 tip = vec3(0.0); // the end of it, later than the rest
uniform vec3 sheath : source_color = vec3(0.60, 0.57, 0.50);
uniform vec3 core : source_color = vec3(0.72, 0.36, 0.17);
varying float along;

vec3 at(float t) {
	float s = t * len;
	vec3 side = normalize(cross(dir, abs(dir.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 up = cross(side, dir);
	// Waves going out along it, tightening toward the end, and a slow wander of the whole length.
	float q = t * (1.0 + 0.35 * t);
	float a = sin(q * 6.6 - clock * 1.75 + phase) * 0.50 + sin(q * 3.1 - clock * 0.80 + phase * 2.3) * 0.85 + sin(q * 12.0 - clock * 2.6 + phase * 0.7) * 0.14 * t;
	float b = sin(q * 5.7 - clock * 1.45 + phase * 1.7 + 1.3) * 0.46 + sin(q * 2.6 - clock * 0.62 + phase) * 0.80;
	vec3 late = mix(pull, tip, smoothstep(0.35, 1.0, t));
	return dir * s * (1.0 - 0.22 * t) + (side * a + up * b) * smoothstep(0.0, 0.26, t) * (0.45 + 0.55 * t) * len * sway + late * t * t * len;
}

void vertex() {
	float t = UV.y;
	along = t;
	vec3 c = at(t);
	vec3 d = normalize(at(t + 0.03) - at(max(t - 0.03, 0.0)));
	vec3 x = normalize(cross(d, abs(d.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)));
	vec3 y = cross(x, d);
	float th = UV.x * TAU;
	float r = wide * mix(1.0, 0.24, pow(t, 0.8));
	r *= 1.0 + 0.16 * sin(t * 71.0 + phase) * sin(t * 23.0);
	vec3 o = x * cos(th) * mix(1.0, 4.2, flatness) + y * sin(th) * mix(1.0, 0.3, flatness);
	VERTEX = c + o * r;
	NORMAL = normalize(x * cos(th) * mix(1.0, 0.2, flatness) + y * sin(th));
}

void fragment() {
	float bare = smoothstep(0.55, 1.0, along) * 0.25;
	float worn = 0.7 + 0.3 * sin(along * 90.0 + phase * 5.0) * sin(along * 37.0);
	ALBEDO = mix(sheath * worn, core, bare);
	METALLIC = 0.0;
	ROUGHNESS = mix(0.62, 0.35, bare);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
