shader_type spatial;
render_mode cull_disabled;
// A torn length of cable, moving as if there were water round it. `clock` is what
// it goes by: stop that and it stops, all of it, in the middle of whatever it was doing.
uniform float clock = 0.0;
uniform float phase = 0.0;
uniform float len = 3.0;
uniform float wide = 0.04;
uniform float flatness = 0.0;
uniform float sway = 0.30;
uniform vec3 dir = vec3(0.0, 1.0, 0.0);
uniform vec3 pull = vec3(0.0);
uniform vec3 sheath : source_color = vec3(0.34, 0.33, 0.30);
uniform vec3 core : source_color = vec3(0.72, 0.36, 0.17);
varying float along;

vec3 at(float t) {
	float s = t * len;
	vec3 side = normalize(cross(dir, abs(dir.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 up = cross(side, dir);
	float w = 6.0 / len;
	float a = sin(s * w * 1.25 - clock * 0.95 + phase) * 0.62 + sin(s * w * 0.55 - clock * 0.41 + phase * 2.3) * 0.75;
	float b = sin(s * w * 1.05 - clock * 0.73 + phase * 1.7 + 1.3) * 0.55 + sin(s * w * 0.4 - clock * 0.33 + phase) * 0.7;
	return dir * s * (1.0 - 0.15 * t) + (side * a + up * b) * smoothstep(0.0, 0.45, t) * (0.4 + 0.6 * t) * len * sway + pull * t * t * len;
}

void vertex() {
	float t = UV.y;
	along = t;
	vec3 c = at(t);
	vec3 d = normalize(at(t + 0.03) - at(max(t - 0.03, 0.0)));
	vec3 x = normalize(cross(d, abs(d.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)));
	vec3 y = cross(x, d);
	float th = UV.x * TAU;
	// Bare wire past where the sheath gave out.
	float r = wide * mix(1.0, 0.55, t) * mix(1.0, 0.34, smoothstep(0.76, 0.79, t)) * (1.0 - smoothstep(0.97, 1.0, t) * 0.8);
	r *= 1.0 + 0.16 * sin(t * 71.0 + phase) * sin(t * 23.0);
	vec3 o = x * cos(th) * mix(1.0, 4.2, flatness) + y * sin(th) * mix(1.0, 0.3, flatness);
	VERTEX = c + o * r;
	NORMAL = normalize(x * cos(th) * mix(1.0, 0.2, flatness) + y * sin(th));
}

void fragment() {
	float bare = smoothstep(0.76, 0.79, along);
	float worn = 0.7 + 0.3 * sin(along * 90.0 + phase * 5.0) * sin(along * 37.0);
	ALBEDO = mix(sheath * worn, core, bare);
	METALLIC = bare * 0.7;
	ROUGHNESS = mix(0.62, 0.35, bare);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
