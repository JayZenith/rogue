extends ColorRect
## His eye, from as near as it goes, with what he is looking at in it.
## Nothing round it is lit, so there is only the eye. Each time it is nearer,
## and in the end his pupil is the same picture as the thing's.

const LOOK: String = """shader_type canvas_item;
uniform float near = 0.0;
uniform float wide = 0.0;
uniform float t = 0.0;
uniform float aspect = 1.7778;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float n1(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
float fib(float a, float r, float k) { return n1(vec2(a * k, r * 3.0)) * 0.6 + n1(vec2(a * k * 2.3 + 9.0, r * 5.0)) * 0.4; }
void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float R = mix(0.30, 1.75, near * near); // of the iris, in heights of the picture
	vec2 c = vec2(0.0, -0.02) * (1.0 - near) + vec2(sin(t * 11.0), cos(t * 13.0)) * 0.0012;
	vec2 q = p - c;
	float r = length(q) / R;
	float a = atan(q.y, q.x);
	float P = mix(0.34, 0.60, wide);
	float soft = 0.010 + 0.004 / R;
	// The white is not white in here. Red comes down onto it from above.
	float ball = length(q) / (R * 2.25);
	vec3 col = vec3(0.115, 0.050, 0.043) * (1.15 - ball) * (0.55 + 0.45 * smoothstep(0.7, -0.7, q.y / R));
	float vein = smoothstep(0.035, 0.0, abs(n1(q / R * vec2(3.0, 9.0) + 4.0) - 0.5)) * smoothstep(1.2, 2.1, r);
	col += vec3(0.050, 0.0, 0.0) * vein;
	// Brown, in threads, a paler ruff where it meets the pupil, dark at the rim.
	float f = fib(a + 3.2, r, 22.0);
	float f2 = fib(a + 3.2, r * 0.5, 60.0);
	vec3 iris = mix(vec3(0.014, 0.006, 0.003), vec3(0.105, 0.042, 0.016), f * f2 * 1.9);
	iris += vec3(0.080, 0.032, 0.011) * exp(-pow((r - P - 0.10) * 9.0, 2.0)) * f;
	iris *= 0.55 + 0.75 * smoothstep(-0.9, 0.7, q.y / R); // light goes in at the top and lands at the bottom
	iris *= smoothstep(1.02, 0.80, r) * 0.85 + 0.15;
	col = mix(col, iris, smoothstep(1.0 + soft * 3.0, 1.0 - soft * 3.0, r));
	float edge = P * (1.0 + 0.012 * sin(a * 9.0) + 0.010 * sin(a * 23.0));
	float in_ = smoothstep(edge + soft, edge - soft, r);
	col = mix(col, vec3(0.001), in_);
	// In it, the thing he sees: ring inside ring, and the light in the middle.
	float s = r / edge;
	float band = s * 11.0;
	float id = floor(band);
	float cells = floor(26.0 + id * 9.0);
	float at = fract(a / 6.28318 + 0.5 + t * 0.05 * (h(vec2(id, 3.0)) - 0.5)) * cells;
	float on = step(0.42, h(vec2(floor(at), id)));
	float lit = on * smoothstep(0.0, 0.14, fract(at)) * smoothstep(1.0, 0.84, fract(at)) * smoothstep(0.12, 0.30, fract(band)) * smoothstep(0.90, 0.70, fract(band));
	vec3 its = mix(vec3(1.0, 0.76, 0.56), vec3(1.0, 0.11, 0.04), smoothstep(0.25, 0.65, s)) * lit * smoothstep(0.96, 0.60, s) * step(0.24, s);
	its += vec3(1.0, 0.80, 0.62) * exp(-pow((s - 0.24) * 26.0, 2.0)) * 1.3;
	col += its * in_ * mix(0.55, 0.95, near);
	// And the shine of it on the wet of the eye.
	vec2 g = (q / R - vec2(-0.30, -0.46)) * vec2(1.0, 1.9);
	col += vec3(1.0, 0.42, 0.26) * smoothstep(0.17, 0.08, length(g)) * 0.42;
	// The lids: over the top of the iris, just under the bottom of it. They are only shadow.
	float x = q.x / (R * 2.3);
	float arch = max(1.0 - x * x, 0.0);
	float top = -R * (0.92 * pow(arch, 0.62) - 0.06 * x);
	float low = R * (0.98 * pow(arch, 0.80) + 0.05 * x);
	col *= smoothstep(top - 0.01, top + 0.42 * R, q.y) * 0.85 + 0.15;
	float skin = max(smoothstep(top + 0.006, top - 0.006, q.y), smoothstep(low - 0.006, low + 0.006, q.y));
	vec3 lid = vec3(0.024, 0.0085, 0.0065) * (0.7 + 0.6 * n1(q * 60.0 / R * 0.4));
	lid += vec3(0.110, 0.030, 0.020) * exp(-pow((q.y - low - 0.035 * R) / (0.030 * R), 2.0)) * arch; // the wet edge
	lid *= smoothstep(1.9 * R, 0.6 * R, abs(q.y)) * smoothstep(1.35, 0.75, abs(x));
	col = mix(col, lid, skin);
	// Lashes, down from the top one.
	for (int k = 0; k < 34; k++) {
		float u = (float(k) + 0.5 * h(vec2(float(k), 1.0))) / 34.0 * 2.0 - 1.0;
		float ar = max(1.0 - u * u, 0.0);
		vec2 root = vec2(u * R * 2.3, -R * (0.92 * pow(ar, 0.62) - 0.06 * u));
		float len = R * (0.30 + 0.16 * h(vec2(float(k), 5.0)));
		float v = clamp((q.y - root.y) / len + 0.25, 0.0, 1.0);
		float lx = root.x + u * len * 0.9 * v * v + len * 0.16 * (h(vec2(float(k), 8.0)) - 0.5) * v;
		float w = 0.017 * R * (1.0 - v);
		float hit = smoothstep(w + 0.0025, w * 0.4, abs(q.x - lx)) * step(root.y - len * 0.25, q.y) * step(q.y, root.y + len * 0.75);
		col = mix(col, vec3(0.002, 0.001, 0.001), hit * 0.94);
	}
	col *= smoothstep(1.25, 0.35, length(p));
	col += (h(UV * 900.0 + fract(t) * 7.0) - 0.5) * 0.012;
	COLOR = vec4(pow(max(col, 0.0), vec3(0.4545)) * 0.96, 1.0);
}"""

var _m := ShaderMaterial.new()
var _t: float = 0.0
var _from: float = 0.0
var _in: float = 0.0
var _secs: float = 1.0
var _n: float = 0.0


func _init() -> void:
	_m.shader = Shader.new()
	_m.shader.code = LOOK
	material = _m
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## near: 0 the whole eye, 1 nothing but the pupil. It keeps coming while it is up.
func look(near: float, secs: float) -> void:
	_n = near
	_in = 0.0
	_secs = maxf(secs, 0.05)
	visible = true
	_process(0.0)


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_in += delta
	var f: float = clampf(_in / _secs, 0.0, 1.0)
	_m.set_shader_parameter(&"near", clampf(_n + 0.05 * f, 0.0, 1.0))
	_m.set_shader_parameter(&"wide", clampf(_n * 0.8 + 0.25 * smoothstep(0.0, 0.7, f), 0.0, 1.0))
	_m.set_shader_parameter(&"t", _t)
	_m.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))
