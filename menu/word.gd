extends Node3D
## What the menu happens in. A sheet of still water at first light, and the
## word, in iron, hung over it on cables. Somebody small stands under it and
## looks up. Now and then a cable gives a hand's breadth, and the water shows
## how much that was. PLAY lets go of all of it.

const View = preload("res://effects_shared/view_quality.gd")
const Body = preload("res://player/android_body.gd")
const Poise = preload("res://effects_shared/poise.gd")
const Soft = preload("res://player/particle_soft_texture.gd")

const H: float = 9.0 ## how tall a letter is
const DEEP: float = 3.0
const GAP: float = 0.13
const G: float = 17.0
const STAND := Vector3(0.0, 0.0, 0.55) ## from under the middle of the W
## Letters, as outlines one high: how wide, then the points, against the clock.
const LETTERS: Array = [
	[1.28, [0.0, 1.0, 0.20, 0.0, 0.47, 0.0, 0.64, 0.50, 0.81, 0.0, 1.08, 0.0, 1.28, 1.0, 1.0, 1.0, 0.895, 0.36, 0.75, 0.92, 0.53, 0.92, 0.385, 0.36, 0.28, 1.0]],
	[0.70, [0.0, 0.0, 0.70, 0.0, 0.70, 0.23, 0.27, 0.23, 0.27, 0.39, 0.62, 0.39, 0.62, 0.61, 0.27, 0.61, 0.27, 0.77, 0.70, 0.77, 0.70, 1.0, 0.0, 1.0]],
	[0.28, [0.0, 0.0, 0.28, 0.0, 0.28, 1.0, 0.0, 1.0]],
	[0.86, [0.86, 0.66, 0.86, 0.82, 0.68, 1.0, 0.18, 1.0, 0.0, 0.82, 0.0, 0.18, 0.18, 0.0, 0.68, 0.0, 0.86, 0.18, 0.86, 0.55, 0.44, 0.55, 0.44, 0.35, 0.59, 0.35, 0.59, 0.30, 0.51, 0.22, 0.35, 0.22, 0.27, 0.30, 0.27, 0.70, 0.35, 0.78, 0.51, 0.78, 0.59, 0.70, 0.59, 0.66]],
	[0.84, [0.0, 0.0, 0.27, 0.0, 0.27, 0.39, 0.57, 0.39, 0.57, 0.0, 0.84, 0.0, 0.84, 1.0, 0.57, 1.0, 0.57, 0.62, 0.27, 0.62, 0.27, 1.0, 0.0, 1.0]],
	[0.80, [0.265, 0.0, 0.535, 0.0, 0.535, 0.77, 0.80, 0.77, 0.80, 1.0, 0.0, 1.0, 0.0, 0.77, 0.265, 0.77]],
]
## How far he has got: how low it hangs, how many cables have gone, where the
## light is and what colour. [hang, gone, sun, horizon, overhead, how high the sun]
const DAYS: Array = [
	[3.5, 0, Color(1.0, 0.74, 0.46), Color(0.36, 0.55, 0.72), Color(0.022, 0.075, 0.19), 0.20],
	[3.3, 2, Color(1.0, 0.70, 0.40), Color(0.44, 0.53, 0.66), Color(0.028, 0.070, 0.18), 0.21],
	[3.1, 4, Color(1.0, 0.62, 0.32), Color(0.56, 0.50, 0.56), Color(0.040, 0.062, 0.17), 0.19],
	[2.9, 6, Color(1.0, 0.52, 0.25), Color(0.64, 0.44, 0.42), Color(0.048, 0.050, 0.14), 0.17],
	[2.7, 9, Color(1.0, 0.43, 0.19), Color(0.70, 0.37, 0.29), Color(0.052, 0.040, 0.12), 0.15],
]

const SKY: String = """
uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);
uniform vec3 sun_c = vec3(1.0);
uniform vec3 horizon = vec3(0.5);
uniform vec3 zenith = vec3(0.1);
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
vec3 heaven(vec3 d, float disc) {
	float e = max(d.y, 0.0);
	vec3 c = mix(zenith, horizon, exp(-e * 4.2));
	float s = max(dot(d, sun_dir), 0.0);
	vec2 u = d.xz / (e + 0.16);
	float cl = textureLod(grain, u * vec2(0.045, 0.16) + 0.3, 1.0).r * 0.65 + textureLod(grain, u * vec2(0.13, 0.42), 1.0).r * 0.35;
	cl = smoothstep(0.50, 0.78, cl) * smoothstep(0.02, 0.16, e);
	c = mix(c, horizon * 0.8 + sun_c * pow(s, 5.0) * 0.55, cl * 0.55);
	c += sun_c * (pow(s, 6.0) * 0.22 + pow(s, 48.0) * 0.42 + pow(s, 700.0) * 1.4 * disc);
	return c;
}
"""
## Which light gets through the word, from anywhere in front of it.
const HOLES: String = """
uniform sampler2D word : repeat_disable, filter_linear_mipmap;
uniform vec4 frame; // left, how wide, how tall
uniform float edge[7];
uniform float hang[6];
float iron(vec2 p, float blur) {
	float x = p.x - frame.x;
	if (x < 0.0 || x > frame.y) { return 0.0; }
	int k = x < edge[1] ? 0 : x < edge[2] ? 1 : x < edge[3] ? 2 : x < edge[4] ? 3 : x < edge[5] ? 4 : 5;
	float y = (p.y - hang[k]) / frame.z;
	if (y < 0.0 || y > 1.0) { return 0.0; }
	return textureLod(word, vec2(x / frame.y, 1.0 - y), blur).r;
}
float through(vec3 p) {
	float k = -p.z / sun_dir.z;
	if (k <= 0.0) { return 1.0; }
	return 1.0 - iron(p.xy + sun_dir.xy * k, clamp(log2(1.0 + k * 0.17), 0.0, 4.5));
}
"""
const SKY_CODE: String = "shader_type sky;\n" + SKY + """
void sky() {
	vec3 d = normalize(EYEDIR);
	COLOR = d.y < -0.004 && !AT_CUBEMAP_PASS ? zenith * 0.5 + horizon * 0.05 : heaven(d, AT_CUBEMAP_PASS ? 0.0 : 9.0);
}
"""
const HAZE_CODE: String = """
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform int steps = 14;
uniform float thick = 0.019;
""" + SKY + HOLES + """
void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }
void fragment() {
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 to = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz - eye;
	float far = min(length(to), 170.0);
	vec3 d = normalize(to);
	if (d.y < -0.0005) { far = min(far, -eye.y / d.y); }
	float n = fract(52.9829189 * fract(dot(FRAGCOORD.xy + 5.588 * mod(TIME * 60.0, 32.0), vec2(0.06711056, 0.00583715))));
	float s = max(dot(d, sun_dir), 0.0);
	vec3 lit = sun_c * (0.26 + 1.05 * pow(s, 3.0) + 1.3 * pow(s, 18.0));
	vec3 dim = horizon * 0.30;
	vec3 sum = vec3(0.0);
	float t = 1.0;
	float was = 0.0;
	for (int i = 0; i < steps; i++) {
		// Closer together near the eye.
		float a = (float(i) + n) / float(steps);
		float at = far * a * a;
		float len = far * (2.0 * float(i) + 1.0) / float(steps * steps);
		vec3 p = eye + d * at;
		float den = thick * exp(-max(p.y, 0.0) * 0.055);
		float k = 1.0 - exp(-den * len);
		sum += t * k * (dim + lit * through(p));
		t *= 1.0 - k;
	}
	float a = max(1.0 - t, 0.0001);
	ALBEDO = sum / a;
	ALPHA = a;
}
"""
const WATER_CODE: String = """
shader_type spatial;
render_mode depth_draw_always, cull_disabled, specular_disabled, ambient_light_disabled;
uniform vec4 ring[8]; // where, when it started, how hard
uniform float now = 0.0;
uniform vec3 him;
""" + SKY + HOLES + """
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
vec2 slope(vec2 p, float far) {
	vec2 g = vec2(0.0);
	float e = 0.35;
	vec2 u = p * 0.045 + vec2(now * 0.004, now * 0.0025);
	float a = texture(grain, u).r;
	g += vec2(texture(grain, u + vec2(e * 0.045, 0.0)).r - a, texture(grain, u + vec2(0.0, e * 0.045)).r - a) * 0.10;
	for (int i = 0; i < 8; i++) {
		if (ring[i].w <= 0.0) { continue; }
		vec2 d = p - ring[i].xy;
		float r = length(d) + 0.001;
		float t = now - ring[i].z;
		float front = t * 9.0;
		float b = r - front;
		// A train of them, tight in front and long behind.
		float env = smoothstep(1.2, 0.0, b) * exp(min(b, 0.0) * 0.26) * exp(-t * 0.42) / (1.0 + r * 0.045);
		g += d / r * cos(b * 3.4) * env * ring[i].w * 0.16 * smoothstep(120.0, 20.0, far);
	}
	return g;
}
void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 d = normalize(w - eye);
	float far = length(w - eye);
	vec2 g = slope(w.xz, far) / (1.0 + far * 0.012);
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
	vec3 r = reflect(d, n);
	r.y = abs(r.y);
	vec3 c = heaven(r, 2.2);
	float k = (1.5 - w.z) / r.z;
	if (k > 0.0) {
		float m = iron((w + r * k).xy, clamp(log2(1.0 + k * 0.05), 0.0, 3.0));
		vec3 face = horizon * 0.10 + sun_c * 0.012;
		c = mix(c, mix(face, horizon * 0.42, 1.0 - exp(-k * 0.011)), m);
	}
	float f = 0.30 + 0.70 * pow(1.0 - max(dot(-d, n), 0.0), 3.0);
	float sh = through(w);
	vec3 bed = zenith * 0.35 + horizon * 0.035 + sun_c * 0.05 * sh;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = vec3(0.0);
	EMISSION = c * f + bed * (1.0 - f);
	// Clear round his feet: the other one of him is down there.
	float near = 1.0 - smoothstep(1.6, 4.0, length(w.xz - him.xz));
	ALPHA = 1.0 - near * 0.62;
	EMISSION *= mix(1.0, 1.0 / ALPHA, 0.55);
}
"""
## What the water does when a wall comes down on it: up in a sheet, and back.
const SHEET_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 lit;
uniform float age = 0.0;
uniform float hard = 1.0;
varying vec2 at;
varying float seed;
void vertex() { at = VERTEX.xy; seed = NODE_POSITION_WORLD.x * 0.37 + NODE_POSITION_WORLD.z; }
void fragment() {
	float jet = texture(grain, vec2(at.x * 0.055 + seed, seed * 0.7)).r * 0.6 + texture(grain, vec2(at.x * 0.21 + seed, seed)).r * 0.4;
	float v = (3.5 + 11.0 * jet * jet) * hard;
	float h = max(v * age - 8.5 * age * age, 0.0) + 0.05;
	float k = at.y / h;
	float torn = texture(grain, vec2(at.x * 0.30 + seed, at.y * 0.11 - age * 0.55)).r * 0.6 + texture(grain, vec2(at.x * 0.95, at.y * 0.34 - age * 1.7 + seed)).r * 0.4;
	float a = smoothstep(0.42, 0.72, torn + (1.0 - k) * 0.42 - age * 0.16);
	ALBEDO = lit * (0.75 + 0.5 * clamp(k, 0.0, 1.0));
	ALPHA = clamp(a, 0.0, 1.0) * step(k, 1.0) * smoothstep(1.0, 0.75, k) * 0.85 * smoothstep(1.5, 0.7, age);
}
"""
const IRON_CODE: String = """
shader_type spatial;
render_mode cull_back;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 under : source_color = vec3(0.3);
varying vec3 l;
varying vec3 ln;
void vertex() { l = VERTEX + vec3(MODEL_MATRIX[3].x, 0.0, 0.0); ln = NORMAL; }
float three(float s) {
	vec3 a = pow(abs(ln), vec3(4.0));
	a /= a.x + a.y + a.z;
	return texture(grain, l.zy * s).r * a.x + texture(grain, l.xz * s).r * a.y + texture(grain, l.xy * s).r * a.z;
}
void fragment() {
	float big = three(0.06);
	float fine = three(0.55);
	// Poured in lifts, a metre and a half at a time.
	float lift = l.y / 1.5;
	float seam = smoothstep(0.035, 0.0, abs(fract(lift + 0.5) - 0.5) * 1.5 - 0.004) * step(abs(ln.y), 0.7);
	float run = texture(grain, vec2((l.x + l.z) * 0.21, l.y * 0.022)).r;
	float rust = smoothstep(0.50, 0.72, run * 0.65 + big * 0.42);
	vec3 c = mix(vec3(0.185, 0.195, 0.215), vec3(0.105, 0.110, 0.122), big);
	c *= 0.84 + 0.32 * fine;
	c = mix(c, vec3(0.20, 0.105, 0.062), rust * 0.55);
	c *= 1.0 - seam * 0.55;
	float worn = COLOR.r * (0.55 + 0.45 * smoothstep(0.3, 0.7, big));
	c = mix(c, vec3(0.25, 0.255, 0.27), worn * 0.5);
	ALBEDO = c;
	METALLIC = 0.55;
	ROUGHNESS = clamp(0.62 - worn * 0.14 + rust * 0.25 - (fine - 0.5) * 0.16, 0.2, 1.0);
	// The water throws some of the sky back up at it.
	EMISSION = under * (0.012 + 0.10 * smoothstep(0.0, -1.0, ln.y)) * (0.6 + 0.8 * fine);
}
"""

var day: int = 0
var cam: Camera3D
var seven: Node3D
var on_word: bool = true
var look_at_this := Vector3.INF
var falling: bool = false
var landed: int = 0

var _t: float = 0.0
var _hang: PackedFloat32Array = PackedFloat32Array([0, 0, 0, 0, 0, 0])
var _speed: PackedFloat32Array = PackedFloat32Array([0, 0, 0, 0, 0, 0])
var _rest: PackedFloat32Array = PackedFloat32Array([0, 0, 0, 0, 0, 0])
var _roll: PackedFloat32Array = PackedFloat32Array([0, 0, 0, 0, 0, 0])
var _down: Array[bool] = [false, false, false, false, false, false]
var _at: PackedFloat32Array = PackedFloat32Array() ## the left edge of each
var _wide: float = 0.0
var _letters: Array[Node3D] = []
var _mats: Array[ShaderMaterial] = [] ## those that have to know where it hangs
var _water: ShaderMaterial
var _rings: Array[Vector4] = []
var _env: Environment
var _next: float = 5.0
var _slip: int = -1
var _slip_t: float = 0.0
var _order: int = 0
var _fall_t: float = -1.0
var _boomed: bool = false
var _spray: Array[GPUParticles3D] = []
var _sheets: Array = [] ## of each letter: [the sheets, what they are drawn with, how long ago]
var _grit: GPUParticles3D
var _dark: ColorRect
var _shake: float = 0.0
var _from: Transform3D
var _to: Transform3D
var _fov := Vector2(50, 50)
var _k: float = 1.0
var _secs: float = 1.0
var _place: StringName = &"main"
var _skel: Skeleton3D
var _face := Basis.IDENTITY
var _gaze := Vector3(0, 0.5, 1)
var _noise: ImageTexture
var _x: float = 0.0 ## where the W stands, and he


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	View.begin(get_window(), 0.70, self)
	process_priority = 50
	_noise = _grain()
	for l: Array in LETTERS:
		_at.append(_wide)
		_wide += float(l[0]) * H + GAP * H
	_wide -= GAP * H
	_x = _left() + 0.64 * H
	_sky()
	_word()
	_floor()
	_him()
	_haze()
	_dust()
	cam = Camera3D.new()
	cam.near = 0.1
	cam.far = 900.0
	add_child(cam)
	cam.make_current()
	var layer := CanvasLayer.new()
	layer.layer = -1 # over the picture, under the words
	add_child(layer)
	_dark = ColorRect.new()
	_dark.color = Color(0, 0, 0, 0)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_dark)
	for i in 8:
		_rings.append(Vector4(0, 0, -100, 0))
	# It begins close to him, and draws back until it is all there.
	_put(_shot(&"first"))
	go(&"main", 2.6)


func _exit_tree() -> void:
	View.end(get_window(), self)


func _left() -> float:
	return -_wide * 0.5


# ------------------------------------------------------------------ the camera
## [from, at, how wide]
func _shot(n: StringName) -> Array:
	var s := Vector3(_x, 0, 0) + STAND
	match n:
		&"first":
			return [s + Vector3(-2.6, 1.0, 6.4), s + Vector3(2.4, 3.1, 0), 54.0]
		&"scenes":
			# Close, with one foot of the W over him, and nothing behind the words.
			return [s + Vector3(1.0, 0.95, 3.9), s + Vector3(-3.1, 2.0, 0.1), 56.0]
		&"settings":
			# Low, with the light straight behind him.
			return [s + Vector3(-2.2, 0.8, 5.4), s + Vector3(-2.9, 2.3, 0.0), 54.0]
		&"online":
			return [s + Vector3(2.0, 0.75, 4.8), s + Vector3(-1.6, 2.7, -1.0), 58.0]
		&"play":
			return [s + Vector3(-0.35, 0.85, 7.0), s + Vector3(0, 1.95, 0), 50.0]
	return [s + Vector3(-6.4, 1.2, 15.0), s + Vector3(4.4, 5.1, 0), 60.0]


func _put(s: Array) -> void:
	_to = Transform3D(Basis.IDENTITY, s[0]).looking_at(s[1])
	_from = _to
	_fov = Vector2(s[2], s[2])
	_k = 1.0
	cam.global_transform = _to
	cam.fov = s[2]


func go(place: StringName, secs: float = 1.15) -> void:
	if falling and place != &"play":
		return
	_place = place
	var s: Array = _shot(place)
	_from = cam.global_transform
	_to = Transform3D(Basis.IDENTITY, s[0]).looking_at(s[1])
	_fov = Vector2(cam.fov, s[2])
	_k = 0.0
	_secs = secs


func _film(delta: float) -> void:
	_k = minf(_k + delta / _secs, 1.0)
	var e: float = _k * _k * _k * (_k * (_k * 6.0 - 15.0) + 10.0)
	var x := Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(_to.basis.get_rotation_quaternion(), e)), _from.origin.lerp(_to.origin, e))
	# It never quite stops.
	x.origin += x.basis.x * sin(_t * 0.17) * 0.22 * (0.0 if falling else 1.0)
	_shake = maxf(_shake - delta * 2.6, 0.0)
	x.origin.y += sin(_t * 41.0) * 0.035 * _shake * _shake
	cam.global_transform = x
	cam.fov = lerpf(_fov.x, _fov.y, e)


# ------------------------------------------------------------------ the word
func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_t += delta
	if _fall_t >= 0.0:
		_let_go(delta)
	else:
		_settle(delta)
	for i in 6:
		_letters[i].position.y = _hang[i]
		_letters[i].rotation.z = _roll[i]
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter(&"hang", _hang)
	_water.set_shader_parameter(&"now", _t)
	_water.set_shader_parameter(&"ring", PackedVector4Array(_rings))
	_film(delta)
	_turn_his_head(delta)


## One of them slips, and is caught. Then, very slowly, it is taken up again.
func _settle(delta: float) -> void:
	_next -= delta
	if _next < 0.0 and _slip < 0:
		_slip = [0, 3, 1, 4, 0, 5, 2][_order % 7]
		_order += 1
		_slip_t = 0.0
		_sound("iron_let_go", -19.0, 0.98) # it gives as the letter does, HOLD later
	for i in 6:
		if i != _slip:
			_hang[i] = lerpf(_hang[i], _rest[i] + 0.05 * sin(_t * 0.21 + float(i) * 1.9), 1.0 - exp(-delta * 0.28))
			_roll[i] = lerpf(_roll[i], 0.0025 * sin(_t * 0.16 + float(i) * 2.3), 1.0 - exp(-delta * 0.5))
	if _slip < 0:
		return
	var was: float = _slip_t
	_slip_t += delta
	const HOLD: float = 0.9
	if _slip_t < HOLD:
		return
	if was < HOLD:
		_grit.position = Vector3(_mid(_slip), _hang[_slip], 0)
		_grit.restart()
	_speed[_slip] += G * delta
	_hang[_slip] -= _speed[_slip] * delta
	_roll[_slip] += delta * 0.02 * (1.0 if _slip % 2 == 0 else -1.0)
	if _hang[_slip] <= _rest[_slip] - 0.42:
		_speed[_slip] = 0.0
		_ring(_mid(_slip), 0.0, 0.8)
		_sound("iron_fall", -17.0, 0.8)
		_slip = -1
		_next = 8.0 + 3.0 * float(_order % 3)


func _mid(i: int) -> float:
	return _left() + _at[i] + float(LETTERS[i][0]) * H * 0.5


func _ring(x: float, z: float, hard: float) -> void:
	_rings.pop_front()
	_rings.append(Vector4(x, z, _t, hard))


# ------------------------------------------------------------------ PLAY
## All of it, from the far end, towards him.
func fall() -> void:
	falling = true
	_fall_t = 0.0
	landed = 0
	_slip = -1
	for i in 6:
		_speed[i] = 0.0
	on_word = true
	go(&"play", 1.25)
	_boomed = false
	_sound("iron_let_go", -5.0, 1.0)


func _let_go(delta: float) -> void:
	_fall_t += delta
	for i in 6:
		if _down[i] or _fall_t < 0.16 + 0.13 * float(5 - i) + (0.10 if i == 0 else 0.0):
			continue
		_speed[i] += (G * 1.25) * delta
		_hang[i] -= _speed[i] * delta
		if _hang[i] > 0.0:
			continue
		_hang[i] = 0.0
		_roll[i] = 0.0
		_down[i] = true
		landed += 1
		_ring(_mid(i), 0.0, 2.2 if i > 0 else 3.4)
		_spray[i].restart()
		_sheets[i][2] = 0.0
		_shake = 0.35 if i > 0 else 1.0
		if i > 0:
			_sound("iron_fall", -18.0 + 1.6 * float(5 - i), 1.0 - 0.05 * float(5 - i))
		else:
			_boom()
	for q: Array in _sheets:
		if float(q[2]) < 0.0:
			continue
		q[2] = float(q[2]) + delta
		(q[1] as ShaderMaterial).set_shader_parameter(&"age", q[2])
		for m: MeshInstance3D in q[0]:
			m.visible = float(q[2]) < 1.5
	if _fall_t > 2.05:
		_dark.color.a = minf(_dark.color.a + delta / 0.16, 1.0)


## Straight to the dark.
func skip() -> void:
	_dark.color.a = 1.0
	_fall_t = maxf(_fall_t, 2.3)
	_boom()


## The last of it on the water. Heard once, also by who did not wait for it, and
## it rings out over the dark: the menu is gone before it is.
func _boom() -> void:
	if _boomed:
		return
	_boomed = true
	_sound("iron_land", 0.0, 1.0, get_tree().root)


## It did not come to anything: back up with it.
func rise() -> void:
	falling = false
	_fall_t = -1.0
	_dark.color.a = 0.0
	for i in 6:
		_down[i] = false
		_hang[i] = _rest[i]
		_speed[i] = 0.0
		_sheets[i][2] = -1.0
		for m: MeshInstance3D in _sheets[i][0]:
			m.visible = false
	go(&"main")


# ------------------------------------------------------------------ him
func _him() -> void:
	var at := Vector3(_x, 0, 0) + STAND
	seven = (load("res://player/model/player.glb") as PackedScene).instantiate()
	seven.scale = Vector3.ONE * 0.804
	seven.position = at
	seven.rotation.y = deg_to_rad(35.0)
	add_child(seven)
	_skel = seven.find_child("Skeleton3D", true, false) as Skeleton3D
	var body := Body.build(_skel) as MeshInstance3D
	# An edge on him, against all that light.
	for i in body.mesh.get_surface_count():
		var m := body.get_active_material(i) as ShaderMaterial
		if m != null:
			m.set_shader_parameter(&"rim_energy", 0.7)
	_stand_up()
	# The other way up, in the water.
	var under := Node3D.new()
	under.scale = Vector3(1, -1, 1)
	add_child(under)
	var twin := MeshInstance3D.new()
	twin.mesh = body.mesh
	twin.skin = body.skin
	twin.custom_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in body.mesh.get_surface_count():
		twin.set_surface_override_material(i, body.get_active_material(i))
	under.add_child(twin)
	twin.global_transform = Transform3D(Basis.from_scale(Vector3(1, -1, 1))) * body.global_transform
	twin.skeleton = twin.get_path_to(_skel)
	_water.set_shader_parameter(&"him", at)


const HANGS: Dictionary = {
	"neck": ["head.001", Vector3(0, 1, 0.02)],
	"upper_arm.L": ["forearm.L", Vector3(0.20, -1, 0)], "forearm.L": ["hand.L", Vector3(0.05, -1, 0.10)],
	"upper_arm.R": ["forearm.R", Vector3(-0.20, -1, 0)], "forearm.R": ["hand.R", Vector3(-0.05, -1, 0.10)],
	"thigh.L": ["knee.L", Vector3(0.10, -1, 0.02)], "knee.L": ["foot.L", Vector3(0.04, -1, -0.03)],
	"thigh.R": ["knee.R", Vector3(-0.10, -1, 0.02)], "knee.R": ["foot.R", Vector3(-0.04, -1, -0.03)]}
var _as_was: Dictionary = {} ## bone -> how it is held when he is looking at nothing

## At his full height, both feet flat, and still. It is his head that is awake.
func _stand_up() -> void:
	var ap := seven.find_child("AnimationPlayer", true, false) as AnimationPlayer
	Poise.settle(ap)
	ap.play(&"Idle")
	ap.seek(0.0, true)
	ap.pause()
	var feet: Array[int] = [_skel.find_bone("foot.L"), _skel.find_bone("foot.R")]
	var flat: Array[Transform3D] = [_skel.get_bone_global_pose(feet[0]), _skel.get_bone_global_pose(feet[1])]
	for b: String in HANGS:
		var i: int = _skel.find_bone(b)
		var x: Transform3D = _skel.get_bone_global_pose(i)
		var now: Vector3 = (_skel.get_bone_global_pose(_skel.find_bone(HANGS[b][0])).origin - x.origin).normalized()
		x.basis = Basis(Quaternion(now, (HANGS[b][1] as Vector3).normalized())) * x.basis
		_skel.set_bone_global_pose(i, x)
	var up: float = 0.0
	for k in 2:
		var x: Transform3D = _skel.get_bone_global_pose(feet[k])
		up += (x.origin.y - flat[k].origin.y) * 0.5
		_skel.set_bone_global_pose(feet[k], Transform3D(flat[k].basis, x.origin))
	seven.position.y = -up * 0.804
	for n: String in ["chest", "neck", "head.001"]:
		var b: int = _skel.find_bone(n)
		if b >= 0:
			_as_was[b] = _skel.get_bone_pose_rotation(b)


## Up at it, or at whatever is being chosen.
func _turn_his_head(delta: float) -> void:
	if _skel == null:
		return
	var eye: Vector3 = seven.global_position + Vector3.UP * 1.45
	var want: Vector3 = Vector3(_x + 5.5, _hang[0] + 0.8, -0.4) - eye
	if not on_word and look_at_this.is_finite():
		want = look_at_this - eye
	if falling:
		want = Vector3(0.25, 0.9, 0.75) if _fall_t < 1.35 else Vector3(-0.05, 0.0, 1.0)
	want = (_skel.global_basis.orthonormalized().inverse() * want).normalized()
	# As far as a neck goes.
	var yaw: float = clampf(atan2(want.x, want.z), -1.35, 1.35)
	var pitch: float = clampf(asin(clampf(want.y, -1.0, 1.0)), -0.35, 0.80)
	want = Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	_gaze = _gaze.slerp(want, 1.0 - exp(-delta * 5.5)).normalized()
	for b: int in _as_was:
		_skel.set_bone_pose_rotation(b, _as_was[b])
	for q: Array in [["chest", 0.22], ["neck", 0.45], ["head.001", 1.0]]:
		var b: int = _skel.find_bone(q[0])
		if b < 0:
			continue
		var now: Basis = _skel.get_bone_global_pose(b).basis.orthonormalized()
		var was: Vector3 = now * (_skel.get_bone_global_rest(b).basis.orthonormalized().inverse() * Vector3(0, 0, 1))
		var turn := Quaternion.IDENTITY.slerp(Quaternion(was.normalized(), _gaze), float(q[1]))
		var up: int = _skel.get_bone_parent(b)
		var over: Basis = _skel.get_bone_global_pose(up).basis.orthonormalized() if up >= 0 else Basis.IDENTITY
		_skel.set_bone_pose_rotation(b, (over.inverse() * (Basis(turn) * now)).get_rotation_quaternion())


# ------------------------------------------------------------------ what it is made of
func _grain() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.022
	n.fractal_octaves = 5
	var im: Image = n.get_seamless_image(256, 256)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


func _shader(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code
	var m := ShaderMaterial.new()
	m.shader = s
	return m


func _paint(m: ShaderMaterial, holes: bool) -> void:
	var d: Array = DAYS[day]
	m.set_shader_parameter(&"sun_dir", _sun())
	m.set_shader_parameter(&"sun_c", _v(d[2]))
	m.set_shader_parameter(&"horizon", _v(d[3]))
	m.set_shader_parameter(&"zenith", _v(d[4]))
	m.set_shader_parameter(&"grain", _noise)
	if holes:
		m.set_shader_parameter(&"word", _mask())
		m.set_shader_parameter(&"frame", Vector4(_left(), _wide, H, 0))
		var e := PackedFloat32Array(_at)
		e.append(_wide)
		m.set_shader_parameter(&"edge", e)
		_mats.append(m)


func _v(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


func _sun() -> Vector3:
	return Vector3(0.36, float(DAYS[day][5]), -0.92).normalized()


func _sky() -> void:
	var m := _shader(SKY_CODE)
	_paint(m, false)
	var sky := Sky.new()
	sky.sky_material = m
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 1.0
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.15
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.28
	_env.adjustment_contrast = 1.06
	_env.glow_enabled = true
	_env.glow_intensity = 0.55
	_env.glow_bloom = 0.04
	_env.glow_hdr_threshold = 1.1
	var sun := DirectionalLight3D.new()
	sun.light_color = DAYS[day][2]
	sun.light_energy = 3.2
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, -_sun())
	# The open sky at our backs.
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.70, 0.80, 1.0)
	fill.light_energy = 1.0
	add_child(fill)
	fill.look_at_from_position(Vector3.ZERO, Vector3(0.75, -0.42, -0.60))


var _mask_tex: ImageTexture

## The word, flat, for the light to be stopped by.
func _mask() -> ImageTexture:
	if _mask_tex != null:
		return _mask_tex
	const HI: int = 48
	var per: float = H / float(HI)
	var w: int = ceili(_wide / per)
	var im := Image.create(w, HI, false, Image.FORMAT_L8)
	for i in 6:
		var p := _outline(i)
		for x in range(int(_at[i] / per), mini(ceili((_at[i] + float(LETTERS[i][0]) * H) / per), w)):
			for y in HI:
				if Geometry2D.is_point_in_polygon(Vector2((float(x) + 0.5) * per - _at[i], (float(y) + 0.5) * per), p):
					im.set_pixel(x, HI - 1 - y, Color.WHITE)
	im.generate_mipmaps()
	_mask_tex = ImageTexture.create_from_image(im)
	return _mask_tex


func _outline(i: int) -> PackedVector2Array:
	var p := PackedVector2Array()
	var a: Array = LETTERS[i][1]
	for k in range(0, a.size(), 2):
		p.append(Vector2(a[k], a[k + 1]) * H)
	return p


func _word() -> void:
	var iron := _shader(IRON_CODE)
	iron.set_shader_parameter(&"grain", _noise)
	iron.set_shader_parameter(&"under", DAYS[day][3])
	var rope := StandardMaterial3D.new()
	rope.albedo_color = Color(0.05, 0.052, 0.058)
	rope.metallic = 0.4
	rope.roughness = 0.55
	var lamp := _shader("""shader_type spatial;
render_mode unshaded, shadows_disabled;
void fragment() { ALBEDO = vec3(1.0, 0.16, 0.06) * (0.35 + 7.0 * smoothstep(0.55, 1.0, sin(TIME * 1.5 + NODE_POSITION_WORLD.x * 0.11))); }""")
	var bulb := SphereMesh.new()
	bulb.radius = 0.11
	bulb.height = 0.22
	bulb.radial_segments = 8
	bulb.rings = 4
	bulb.material = lamp
	var gone: int = DAYS[day][1]
	for i in 6:
		var n := Node3D.new()
		n.position = Vector3(_left() + _at[i], 0, 0)
		add_child(n)
		_letters.append(n)
		_rest[i] = float(DAYS[day][0]) + [0.0, 0.16, -0.12, 0.10, -0.05, 0.14][i]
		_hang[i] = _rest[i]
		var m := MeshInstance3D.new()
		m.mesh = _solid(_outline(i), DEEP * 0.5, 0.17)
		m.material_override = iron
		n.add_child(m)
		var w: float = float(LETTERS[i][0]) * H
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var loose := SurfaceTool.new()
		loose.begin(Mesh.PRIMITIVE_TRIANGLES)
		var any: bool = false
		for c in 4:
			var x: float = lerpf(1.1, w - 1.1, float(c % 2)) if w > 3.0 else w * (0.3 + 0.4 * float(c % 2))
			var z: float = -0.85 if c < 2 else 0.85
			if (c * 6 + i * 5) % 24 < gone and c > 0:
				# This one has gone. The end of it hangs there.
				any = true
				var end: float = H + 6.5 + float((i * 7 + c * 5) % 6)
				_rope(loose, Vector3(x, 90, z), Vector3(x + 0.35, end + 3.0, z + 0.25))
				_rope(loose, Vector3(x + 0.35, end + 3.0, z + 0.25), Vector3(x + 0.75, end, z + 0.5))
				_rope(st, Vector3(x, H - 0.1, z), Vector3(x + 0.35, H + 0.9, z))
			else:
				_rope(st, Vector3(x, H - 0.1, z), Vector3(x, 90, z))
		var r := MeshInstance3D.new()
		r.mesh = st.commit()
		r.material_override = rope
		n.add_child(r)
		if any:
			var o := MeshInstance3D.new()
			o.mesh = loose.commit()
			o.material_override = rope
			o.position = Vector3(_left() + _at[i], _rest[i], 0)
			add_child(o)
		var b := MeshInstance3D.new()
		b.mesh = bulb
		b.position = Vector3(w * 0.5 if i != 0 else 0.4, H * (0.92 if i == 0 else 1.0) + 0.12, DEEP * 0.4)
		if i == 0:
			b.position.y = H + 0.12
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(b)


func _rope(st: SurfaceTool, a: Vector3, b: Vector3) -> void:
	const R: float = 0.075
	for k in 6:
		var p := Vector3(cos(TAU * k / 6.0), 0, sin(TAU * k / 6.0))
		var q := Vector3(cos(TAU * (k + 1) / 6.0), 0, sin(TAU * (k + 1) / 6.0))
		for v: Array in [[p, a], [q, b], [p, b], [p, a], [q, a], [q, b]]:
			st.set_normal(v[0])
			st.add_vertex(v[1] + (v[0] as Vector3) * R)


## An outline made as thick as it is meant to be, with its edges taken off.
func _solid(p: PackedVector2Array, half: float, cut: float) -> ArrayMesh:
	if Geometry2D.is_polygon_clockwise(p):
		p.reverse()
	var n: int = p.size()
	var inn := PackedVector2Array()
	for i in n:
		var a: Vector2 = (p[i] - p[(i + n - 1) % n]).normalized()
		var b: Vector2 = (p[(i + 1) % n] - p[i]).normalized()
		var na := Vector2(-a.y, a.x)
		var nb := Vector2(-b.y, b.x)
		var m: Vector2 = na + nb
		inn.append(p[i] + m * (cut / maxf(m.dot(na), 0.35)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri: PackedInt32Array = Geometry2D.triangulate_polygon(inn)
	for side: float in [1.0, -1.0]:
		for t in range(0, tri.size(), 3):
			var v: Array[Vector3] = []
			for k in 3:
				var q: Vector2 = inn[tri[t + k]]
				v.append(Vector3(q.x, q.y, side * half))
			_tri(st, v[0], v[1], v[2], Vector3(0, 0, side), 0.0)
		for i in n:
			var j: int = (i + 1) % n
			var d: Vector2 = (p[j] - p[i]).normalized()
			var o := Vector3(d.y, -d.x, 0)
			var a0 := Vector3(inn[i].x, inn[i].y, side * half)
			var b0 := Vector3(inn[j].x, inn[j].y, side * half)
			var a1 := Vector3(p[i].x, p[i].y, side * (half - cut))
			var b1 := Vector3(p[j].x, p[j].y, side * (half - cut))
			var nn: Vector3 = (o + Vector3(0, 0, side)).normalized()
			_tri(st, a0, b0, b1, nn, 1.0)
			_tri(st, a0, b1, a1, nn, 1.0)
	for i in n:
		var j: int = (i + 1) % n
		var d: Vector2 = (p[j] - p[i]).normalized()
		var o := Vector3(d.y, -d.x, 0)
		var z: float = half - cut
		_tri(st, Vector3(p[i].x, p[i].y, z), Vector3(p[j].x, p[j].y, z), Vector3(p[j].x, p[j].y, -z), o, 0.0)
		_tri(st, Vector3(p[i].x, p[i].y, z), Vector3(p[j].x, p[j].y, -z), Vector3(p[i].x, p[i].y, -z), o, 0.0)
	return st.commit()


## The right way round whichever way it was given.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, worn: float) -> void:
	var q: Array[Vector3] = [a, b, c]
	if (b - a).cross(c - a).dot(n) > 0.0:
		q = [a, c, b]
	for v: Vector3 in q:
		st.set_normal(n)
		st.set_color(Color(worn, 0, 0))
		st.add_vertex(v)


func _floor() -> void:
	_water = _shader(WATER_CODE)
	_paint(_water, true)
	_water.render_priority = -5
	var q := PlaneMesh.new()
	q.size = Vector2(1400, 1400)
	q.material = _water
	var f := MeshInstance3D.new()
	f.mesh = q
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(f)


func _haze() -> void:
	var m := _shader(HAZE_CODE)
	_paint(m, true)
	m.set_shader_parameter(&"steps", 40 if View.high else 16)
	m.render_priority = 20
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	q.material = m
	var f := MeshInstance3D.new()
	f.mesh = q
	f.extra_cull_margin = 16384.0
	f.custom_aabb = AABB(Vector3.ONE * -800.0, Vector3.ONE * 1600.0)
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(f)


func _dust() -> void:
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.billboard_keep_scale = true
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = Soft.get_texture()
	sm.proximity_fade_enabled = true
	sm.proximity_fade_distance = 0.8
	for i in 6:
		var w: float = float(LETTERS[i][0]) * H
		var p := _puff(sm, 170 if View.high else 70, 1.5, Vector3(w * 0.5, 0.1, 0.35), Vector2(0.03, 0.11), Vector2(2.0, 10.0), 34.0, Vector3(0, -9.0, 0))
		p.position = Vector3(_mid(i), 0.0, DEEP * 0.5 + 0.35)
		_spray.append(p)
		var sheet := _shader(SHEET_CODE)
		var c: Color = (DAYS[day][3] as Color).lerp(DAYS[day][2], 0.4)
		sheet.set_shader_parameter(&"grain", _noise)
		sheet.set_shader_parameter(&"lit", _v(c) * 1.05)
		sheet.set_shader_parameter(&"hard", 1.0 if i == 0 else 0.85)
		var q := QuadMesh.new()
		q.size = Vector2(w + 1.6, 7.0)
		q.center_offset = Vector3(0, 3.5, 0)
		q.material = sheet
		var two: Array[MeshInstance3D] = []
		for k in 2:
			var m := MeshInstance3D.new()
			m.mesh = q
			m.position = Vector3(_mid(i), 0.0, DEEP * 0.5 + 0.15 + 0.6 * k)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.visible = false
			add_child(m)
			two.append(m)
		_sheets.append([two, sheet, -1.0])
	_grit = _puff(sm, 60 if View.high else 28, 2.4, Vector3(1.8, 0.1, 1.3), Vector2(0.05, 0.13), Vector2(0.0, 0.5), 180.0, Vector3(0, -7.0, 0))


func _puff(mat: Material, n: int, life: float, box: Vector3, size: Vector2, speed: Vector2, spread: float, pull: Vector3) -> GPUParticles3D:
	var c: Color = (DAYS[day][3] as Color).lerp(DAYS[day][2], 0.45) * 1.5
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.direction = Vector3.UP
	pm.spread = spread
	pm.initial_velocity_min = speed.x
	pm.initial_velocity_max = speed.y
	pm.gravity = pull
	pm.scale_min = size.x
	pm.scale_max = size.y
	pm.color = Color(c.r, c.g, c.b, 0.55)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.08, 1.0])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	var p := GPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.94
	p.emitting = false
	p.process_material = pm
	var q := QuadMesh.new()
	q.material = mat
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-15, -8, -15), Vector3(30, 25, 30))
	add_child(p)
	return p


func _sound(n: String, db: float, pitch: float, over: Node = self) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = load("res://audio/sfx/%s.wav" % n)
	a.bus = &"SFX"
	a.volume_db = db
	a.pitch_scale = pitch
	over.add_child(a)
	a.finished.connect(a.queue_free)
	a.play()
	return a
