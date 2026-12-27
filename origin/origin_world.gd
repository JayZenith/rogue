extends Node3D
## Where the training runs. Nothing is here until something thinks of it: white,
## with no far end. As it gets better at thinking there is more: a city comes
## up out of the floor, and in the end the ground itself is bent up and over
## until the streets hang overhead.
##
## One multimesh of boxes and one sheet of ground, all of it moved in the
## vertex shader, so the whole place is two draw calls.

const ViewQuality = preload("res://effects_shared/view_quality.gd")
const GRAIN = preload("res://city/real/tex/concrete_wall_008_diff.jpg")
const HERE := Vector3(0.0, 0.0, -3000.0)
const RADIUS: float = 34.0
const FLAT: float = 40.0 ## where the ground starts to bend
const NIGHT := Color(0.030, 0.037, 0.058)
const SHAFT_TOP: float = 190.0
const SHAFT_END: float = 62.0

const FOLD: String = """
shader_type spatial;
render_mode cull_%s;
uniform float grow = 0.0;   // how much of it has been thought of
uniform float fold = 0.0;   // 0 flat, 1 closed overhead
uniform float dark = 0.0;   // 0 white and empty, 1 night
uniform float lights = 0.0; // windows
uniform float clock = 0.0;
uniform float twist = 0.0;  // the far streets turned against the near ones
uniform float people = 0.0; // lamps that are not its own
uniform float hush = 0.0;   // 1: the sky keeps out of the way of what is in front of you
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap;
uniform vec3 mist = vec3(0.030, 0.037, 0.058); // what the distance fades to, and what the floor gives back of it
uniform vec3 home; // NODE_POSITION_WORLD is the instance itself in a multimesh
varying vec3 lp;
varying vec3 ln;
varying vec4 id;
varying float far;
varying vec2 rp;
varying vec2 rs;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
vec3 bend(vec3 p, inout vec3 n) {
	float r = length(p.xz);
	vec2 d = r > 0.001 ? p.xz / r : vec2(1.0, 0.0);
	if (fold < 0.002 || r < %.1f) { return p; }
	float R = 74.0 / fold;
	float a = (r - %.1f) / R;
	vec2 up = vec2(-sin(a), cos(a));
	vec2 at = vec2(%.1f + R * sin(a), R * (1.0 - cos(a))) + up * p.y;
	float nr = dot(n.xz, d);
	vec2 side = n.xz - d * nr;
	vec2 m = vec2(nr * cos(a) - n.y * sin(a), nr * sin(a) + n.y * cos(a));
	n = vec3(d.x * m.x + side.x, m.y, d.y * m.x + side.y);
	float w = twist * (r - %.1f) / 230.0;
	mat2 turn = mat2(vec2(cos(w), sin(w)), vec2(-sin(w), cos(w)));
	n.xz = turn * n.xz;
	return vec3(turn * (d * at.x), at.y).xzy;
}
"""
const BLOCK: String = """
void vertex() {
	id = INSTANCE_CUSTOM;
	vec3 at = MODEL_MATRIX[3].xyz - home;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	float up = smoothstep(id.x * 0.75, id.x * 0.75 + 0.25, grow);
	size.y *= up * (1.0 + 0.10 * sin(clock * (0.6 + id.y) + id.z * 40.0) * (1.0 - dark));
	lp = (VERTEX + vec3(0.0, 0.5, 0.0)) * size;
	ln = NORMAL;
	vec3 n = NORMAL;
	vec3 p = bend(vec3(at.x + VERTEX.x * size.x, lp.y - 0.03, at.z + VERTEX.z * size.z), n);
	if (up < 0.004) { p = vec3(0.0, -50.0, 0.0); }
	far = length(at.xz);
	rp = VERTEX.xz;
	rs = size.xz;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p + home, 1.0)).xyz;
	NORMAL = normalize(transpose(mat3(MODEL_MATRIX)) * n);
}
void fragment() {
	float foot = smoothstep(0.0, 9.0, lp.y);
	float wall = 1.0 - step(0.5, abs(ln.y));
	float across = abs(ln.x) > 0.5 ? lp.z : lp.x;
	// No two of them are built the same: how wide a window is, how high a floor.
	vec2 cell = vec2(mix(1.0, 2.6, id.w), mix(2.1, 3.3, fract(id.y * 7.3)));
	float ribbon = step(0.70, id.z);
	vec2 w = vec2(across, lp.y) / cell;
	vec2 c = floor(w);
	vec2 f = fract(w);
	vec2 fw = fwidth(w);
	float vis = 1.0 - smoothstep(0.35, 1.0, max(fw.x, fw.y));
	float jamb = mix(0.16, 0.03, ribbon);
	float pane = smoothstep(jamb, jamb + fw.x + 0.02, f.x) * smoothstep(1.0 - jamb, 1.0 - jamb - fw.x - 0.02, f.x) * smoothstep(0.26, 0.26 + fw.y + 0.02, f.y) * smoothstep(0.82, 0.82 - fw.y - 0.02, f.y);
	float slab = 1.0 - smoothstep(0.05, 0.06 + fw.y, f.y);
	float g = texture(grain, vec2(across, lp.y) / 9.0 + id.zw).g;
	vec3 white = vec3(mix(0.42, 0.74, foot)) * (0.84 + 0.16 * id.y) * mix(0.82, 1.14, g);
	white *= 1.0 - wall * vis * (0.42 * pane + 0.16 * slab);
	ALBEDO = mix(white, vec3(0.020, 0.021, 0.025) * mix(0.6, 1.4, g), dark);
	ROUGHNESS = mix(mix(0.85, 0.30, wall * pane * vis), mix(0.20, 0.42, g), dark);
	METALLIC = 0.0;
	SPECULAR = mix(0.3, 0.6, dark);
	// Some work late, some have gone, and here and there a whole floor is up.
	float r = h21(mix(c, vec2(floor(c.x / 5.0), c.y), ribbon) + id.zw * 91.0);
	float busy = mix(0.05, 0.42, id.w * id.w);
	float whole = step(0.90, h21(vec2(c.y, id.z * 57.0))) * step(0.2, r);
	float on = max(step(1.0 - busy, r), whole);
	float how = h21(c + 13.7);
	how = 0.16 + 1.7 * how * how * how * how;
	float glass = on * pane * how * (0.35 + 0.35 * f.y + 0.9 * smoothstep(0.70, 0.76, f.y)) * mix(0.55, 1.0, step(0.34 + 0.22 * h21(c * 3.0 + floor(f.x * 5.0)), f.y));
	// A front of light, walking outwards and up over your head.
	float reached = smoothstep(0.0, 18.0, lights * 330.0 - far);
	float alarm = step(0.86, fract(id.y * 13.0)) * step(0.80, h21(c + 5.1));
	vec3 col = mix(mix(vec3(0.62, 0.78, 1.0), vec3(1.0, 0.76, 0.50), smoothstep(0.35, 0.65, id.y)), vec3(1.6, 0.13, 0.05), alarm);
	float lit = mix(busy * 0.16, glass, vis);
	float front = exp(-abs(lights * 330.0 - far) * 0.09) * step(0.01, lights) * step(lights, 0.99);
	// From the ground you see the roofs of what hangs over you: edges, and a lamp or two.
	vec2 e = (0.5 - abs(rp)) * rs;
	float rim = 1.0 - smoothstep(0.10, 0.22 + fwidth(e.x) + fwidth(e.y), min(e.x, e.y));
	float lamp = smoothstep(1.1, 0.3, length(rp * rs - (id.zw - 0.5) * rs * 0.7));
	vec3 roof = (col * rim * 0.07 + (id.z > 0.6 ? vec3(1.0, 0.09, 0.04) : vec3(1.0, 0.86, 0.66)) * lamp * 2.2) * (1.0 - wall);
	EMISSION = (wall * col * lit * (0.75 + front * 5.0) + roof) * reached * dark * mix(1.0, 0.16, hush);
	// The street throws a little of itself up the walls.
	EMISSION += vec3(0.60, 0.085, 0.035) * wall * exp(-lp.y * 0.24) * 0.10 * mix(0.6, 1.3, g) * reached * dark * mix(1.0, 0.4, hush);
	// Somebody at a window with a lamp they made.
	float here = smoothstep(id.y * 0.8, id.y * 0.8 + 0.2, people);
	float mine = step(0.86, h21(c + id.yx * 57.0)) * (0.8 + 0.2 * sin(clock * 2.0 + r * 40.0));
	float held = smoothstep(1.5, 0.2, length(rp * rs - (id.wz - 0.5) * rs * 0.7));
	EMISSION += vec3(1.0, 0.56, 0.17) * here * (wall * mix(0.10, mine * pane, vis) * 1.7 + (1.0 - wall) * held * 2.6) * max(dark, 0.25) * mix(1.0, 0.09, hush);
}
"""
const GROUND: String = """
void vertex() {
	lp = VERTEX;
	vec3 n = vec3(0.0, 1.0, 0.0);
	VERTEX = bend(VERTEX, n);
	NORMAL = n;
	far = length(lp.xz);
}
void fragment() {
	vec2 g = abs(fract(lp.xz / 12.0 + 0.5) - 0.5) * 12.0;
	float road = smoothstep(3.0, 2.6, min(g.x, g.y)) * smoothstep(38.0, 44.0, far);
	float line = (1.0 - smoothstep(0.05, 0.05 + fwidth(g.x) * 1.5, g.x) + 1.0 - smoothstep(0.05, 0.05 + fwidth(g.y) * 1.5, g.y)) * smoothstep(38.0, 44.0, far);
	// Poured in slabs, and walked on. It is only white because of the light.
	float g1 = texture(grain, lp.xz / 5.0).g;
	float g2 = texture(grain, lp.zx / 23.0 + 0.37).g;
	vec2 q = abs(fract(lp.xz / 3.0) - 0.5) * 3.0;
	vec2 fq = fwidth(lp.xz);
	vec2 jo = (1.0 - smoothstep(vec2(0.008), vec2(0.012) + fq, 1.5 - q)) * (0.02 / (0.02 + fq));
	float joint = max(jo.x, jo.y);
	// Darker where something stands on it.
	vec2 b = abs(fract(lp.xz / 12.0) - 0.5) * 12.0;
	float under = smoothstep(6.0, 2.8, max(b.x, b.y)) * smoothstep(44.0, 50.0, far) * smoothstep(0.0, 0.3, grow);
	ALBEDO = mix(vec3(0.40, 0.405, 0.415), vec3(0.30, 0.31, 0.34), dark) * mix(0.80, 1.18, g1 * 0.5 + g2 * 0.5) * (1.0 - joint * 0.45) * (1.0 - under * 0.45);
	ROUGHNESS = mix(mix(0.12, 0.30, g2), mix(0.05, 0.24, smoothstep(0.35, 0.75, g1 * 0.4 + g2 * 0.6)), dark) + joint * 0.3;
	SPECULAR = 0.5;
	METALLIC = dark; // black glass
	float reached = smoothstep(0.0, 18.0, lights * 330.0 - far);
	// Traffic, of a kind.
	float along = min(g.x, g.y) == g.x ? lp.z : lp.x;
	float car = smoothstep(0.90, 0.99, fract(along * 0.03 + clock * 0.35 + floor(lp.x / 12.0 + 0.5) * 0.37));
	EMISSION = vec3(1.0, 0.07, 0.03) * line * (0.18 + 3.0 * car) * reached * dark * grow * mix(1.0, 0.25, hush);
	// Night, but there is a floor: slabs with wear on them, going off into the mist. It is what you judge distance by.
	float worn = mix(0.45, 1.35, smoothstep(0.25, 0.80, g1 * 0.45 + g2 * 0.55)) * (1.0 - joint * 0.75);
	EMISSION += mist * dark * worn * (0.95 * exp(-far * far / 900.0) + 0.55 * smoothstep(60.0, 20.0, far));
}
"""
## Everybody. Down every street, all the way up the sides and over the top: each of
## them a sheet with a person cut out of it, one draw call for the lot.
const SEA: String = """
render_mode unshaded, shadows_disabled, fog_disabled;
uniform float shot = -1.0; // metres out, and going: he fired, and they felt it
uniform float hard = 0.0;
varying float mine; varying vec2 q; varying float tall;
void vertex() {
	id = INSTANCE_CUSTOM;
	vec3 at = MODEL_MATRIX[3].xyz - home;
	far = length(at.xz);
	float here = smoothstep(far - 14.0, far, people * 300.0);
	vec3 n = vec3(0.0, 1.0, 0.0);
	vec3 p = bend(at, n) + home;
	vec3 to = CAMERA_POSITION_WORLD - p;
	float d = length(to);
	vec3 side = normalize(cross(n, to));
	// Never less than a couple of pixels of anybody.
	float big = max(1.0, d * 0.0090) * (0.86 + 0.24 * id.x);
	q = vec2(VERTEX.x, VERTEX.y + 0.5);
	tall = d;
	float front = exp(-pow((far - shot) / 7.0, 2.0)) * hard;
	mine = here * (0.75 + 0.25 * sin(clock * (0.8 + id.y) + id.x * 40.0) + front * 2.6);
	mine *= mix(1.0, 0.42, hush);
	vec3 w = p + (side * VERTEX.x * 0.95 + n * (VERTEX.y + 0.5) * 1.95) * big + n * 0.25 * front;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(here > 0.01 && d > 6.0 ? w : vec3(0.0, -90.0, 0.0), 1.0)).xyz;
}
void fragment() {
	// Head, shoulders, legs; and what they are holding up.
	float x = abs(q.x) * 0.95; float y = q.y * 1.95;
	float head = smoothstep(0.13, 0.09, length(vec2(x, (y - 1.62) * 0.85)));
	float body = smoothstep(0.24, 0.19, x + 0.20 * smoothstep(1.2, 1.5, y) + 0.10 * smoothstep(0.9, 0.0, y)) * smoothstep(1.46, 1.38, y) * smoothstep(0.0, 0.25, y);
	float lamp = exp(-dot(vec2(x, y - 1.10), vec2(x, y - 1.10)) * 60.0);
	float in_ = max(head, body);
	// Solid, so that a thousand of them are a thousand and not a glare.
	if (max(in_, step(length(vec2(x, y - 1.10)), 0.10)) < 0.5) { discard; }
	float glow = exp(-dot(vec2(x, y - 1.10), vec2(x, y - 1.10)) * 7.0);
	float rim = 1.0 - smoothstep(0.5, 1.0, in_);
	float away = mix(1.0, 0.62, smoothstep(30.0, 150.0, tall));
	ALBEDO = vec3(1.0, 0.52, 0.16) * ((0.035 + 0.20 * glow + 0.16 * rim) * smoothstep(-0.2, 0.9, y) + lamp * 2.3 * away + 0.22 * (1.0 - away)) * mine;
}
"""
const SKY: String = """
shader_type sky;
uniform vec3 haze = vec3(0.8);
uniform vec3 high = vec3(1.0);
void sky() { COLOR = mix(haze, high, smoothstep(0.0, 0.55, EYEDIR.y)); }
"""
const SHAFT: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform float open = 0.0; // white at the bottom, getting nearer
varying vec3 lp;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void vertex() { lp = VERTEX; }
void fragment() {
	float a = atan(lp.z, lp.x) / TAU + 0.5;
	vec2 rack = vec2(a * 22.0, lp.y / 4.4);
	vec2 rc = floor(rack); vec2 rf = fract(rack);
	float frame = max(smoothstep(0.06, 0.03, min(rf.x, 1.0 - rf.x)), smoothstep(0.045, 0.02, min(rf.y, 1.0 - rf.y)));
	vec2 led = vec2(rf.x * 9.0, rf.y * 34.0);
	float r = h21(floor(led) + rc * 57.0);
	vec2 lf = abs(fract(led) - 0.5);
	float dot_ = step(0.80, r) * step(lf.x, 0.22) * step(lf.y, 0.16) * step(0.5, fract(r * 17.0 + TIME * (0.5 + r)));
	float ring = smoothstep(0.10, 0.02, abs(fract(lp.y / 13.2) - 0.5));
	float down = smoothstep(130.0, 0.0, lp.y + 64.0);
	vec3 c = vec3(0.012, 0.012, 0.015) * (1.0 - frame) + vec3(0.03) * frame;
	c += vec3(1.0, 0.06, 0.025) * dot_ * 1.5 * (1.0 - frame);
	c += mix(vec3(1.0, 0.06, 0.03), vec3(1.0), pow(down, 3.0)) * ring * 1.6;
	c += vec3(0.9, 0.95, 1.0) * pow(down, 5.0) * (0.25 + open * 2.0);
	ALBEDO = c;
}
"""

var environment: Environment
var shaft: MeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _shaft_mat: ShaderMaterial
var _sun: DirectionalLight3D
var _key: SpotLight3D
var _back: SpotLight3D
var _clock: float = 0.0
var _sky: ShaderMaterial
var grow: float = 0.0
var fold: float = 0.0
var dark: float = 0.0
var lights: float = 0.0
var twist: float = 0.0
var people: float = 0.0
var hush: float = 0.0
var mist := NIGHT ## the colour of the distance. Every fight here has its own
var _sea: ShaderMaterial
var _shot: float = 999.0
var _crowd: MultiMeshInstance3D
var _turn: Tween
var dawn: float = 0.0 ## the light that comes at the end


func build() -> void:
	position = HERE
	_make_environment()
	_make_ground()
	_make_blocks()
	_make_sea()
	_make_shaft()
	_make_walls()
	set_look()


func enter() -> void:
	ViewQuality.begin(get_window(), 0.62, self)


func _exit_tree() -> void:
	ViewQuality.end(get_window(), self)


func _process(delta: float) -> void:
	_clock += delta
	for m in _mats:
		m.set_shader_parameter(&"clock", _clock)
	if _shot < 320.0:
		_shot += delta * (60.0 + _shot * 1.4)
		_sea.set_shader_parameter(&"shot", _shot)


## The place turns another colour, all the way out.
func mood(c: Color, secs: float) -> void:
	if _turn != null:
		_turn.kill()
	var was: Color = mist
	_turn = create_tween()
	_turn.tween_method(func(f: float) -> void:
		mist = was.lerp(c, f)
		set_look(), 0.0, 1.0, secs).set_trans(Tween.TRANS_SINE)


## He fired, and it was theirs: it goes out through all of them.
func felt(hard: float) -> void:
	if _shot < 90.0 and hard < 1.0:
		return
	_shot = 12.0
	_sea.set_shader_parameter(&"hard", hard)


## Push the four numbers out to everything that reads them.
func set_look() -> void:
	for m in _mats:
		m.set_shader_parameter(&"grow", grow)
		m.set_shader_parameter(&"fold", fold)
		m.set_shader_parameter(&"dark", dark)
		m.set_shader_parameter(&"lights", lights)
		m.set_shader_parameter(&"twist", twist)
		m.set_shader_parameter(&"people", people)
		m.set_shader_parameter(&"hush", hush)
		m.set_shader_parameter(&"mist", Vector3(mist.r, mist.g, mist.b))
	_crowd.visible = people > 0.001 and dawn < 0.5
	var e: Environment = environment
	var air := Color(0.80, 0.83, 0.88).lerp(Color(0.66, 0.49, 0.42), dawn)
	var top := Color(1.06, 1.07, 1.10).lerp(Color(0.74, 0.66, 0.68), dawn)
	# At night the distance is a colour, not a hole: every street further is paler.
	var night: Color = mist
	var low: Color = air.lerp(night, dark)
	var up: Color = top.lerp(Color(mist.r * 0.33, mist.g * 0.33, mist.b * 0.34), dark)
	# The sun is behind the towers, so the sky is brighter than the air in front of them.
	var edge: Color = low.lerp(Color(1.25, 0.84, 0.54), dawn * (1.0 - dark))
	_sky.set_shader_parameter(&"haze", Vector3(edge.r, edge.g, edge.b))
	_sky.set_shader_parameter(&"high", Vector3(up.r, up.g, up.b))
	_sun.light_color = Color(1, 1, 1).lerp(Color(1.0, 0.72, 0.46), dawn)
	e.ambient_light_energy = lerpf(0.40, 0.34, dark)
	e.fog_light_color = low
	e.fog_density = lerpf(0.0060, 0.0050, dark)
	e.glow_intensity = lerpf(0.14, 0.38, dark)
	e.tonemap_white = lerpf(1.6, 3.0, dark)
	_sun.light_energy = lerpf(1.7, 0.0, dark)
	_sun.visible = dark < 0.98


func lamps(key: float, back: float) -> void:
	_key.light_energy = key
	_back.light_energy = back
	_key.visible = key > 0.01
	_back.visible = back > 0.01


## A cold light over one shoulder, so there is a lit side and a dark one, and one behind for the edge.
func light_on(at: Vector3, from: Vector3) -> void:
	var side: Vector3 = Vector3.UP.cross(from)
	_key.look_at_from_position(HERE + at + side * 2.7 + Vector3.UP * 4.7 + from * 2.1, HERE + at + Vector3.UP * 0.95)
	_back.look_at_from_position(HERE + at - side * 2.6 + Vector3.UP * 4.0 - from * 4.3, HERE + at + Vector3.UP * 1.1)


func _make_environment() -> void:
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.94, 0.96, 1.0)
	# Bright above, and a paler grey where the floor runs out: somewhere, not nowhere.
	_sky = ShaderMaterial.new()
	_sky.shader = Shader.new()
	_sky.shader.code = SKY
	e.sky = Sky.new()
	e.sky.sky_material = _sky
	e.sky.radiance_size = Sky.RADIANCE_SIZE_64
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_white = 1.6
	e.fog_enabled = true
	e.fog_light_energy = 1.0
	e.fog_sky_affect = 0.0
	e.ssr_enabled = true # the floor holds on to whoever is standing on it
	e.ssao_enabled = true
	e.ssao_radius = 1.2
	e.ssao_intensity = 2.6
	e.ssr_max_steps = 28
	e.ssr_fade_in = 0.1
	e.ssr_fade_out = 1.5
	e.glow_enabled = true
	e.glow_hdr_threshold = 1.05
	(load("res://effects_shared/look.gd") as Script).call(&"dress", e, &"origin")
	e.glow_bloom = 0.0
	environment = e
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-62, 28, 0)
	_sun.light_angular_distance = 0.6
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.0
	_sun.shadow_opacity = 0.9
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 34.0
	add_child(_sun)
	_key = SpotLight3D.new()
	_key.light_color = Color(0.92, 0.96, 1.0)
	_key.spot_range = 14.0
	_key.spot_angle = 24.0
	_key.spot_angle_attenuation = 1.6
	_key.shadow_enabled = true
	_key.light_cull_mask = 1 # black glass would only show the lamp itself
	add_child(_key)
	_back = SpotLight3D.new()
	_back.light_color = Color(0.62, 0.78, 1.0)
	_back.spot_range = 14.0
	_back.spot_angle = 30.0
	_back.light_cull_mask = 1
	add_child(_back)
	lamps(0.0, 0.0)


func _shader(cull: String, body: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = (FOLD % [cull, FLAT, FLAT, FLAT, FLAT]) + body
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter(&"home", HERE)
	m.set_shader_parameter(&"grain", GRAIN)
	_mats.append(m)
	return m


func _make_ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[float] = [0.0, 10.0, 20.0, 30.0, FLAT]
	for i in 40:
		rings.append(FLAT + 6.0 * float(i + 1))
	for i in rings.size() - 1:
		for k in 72:
			var a: float = TAU * float(k) / 72.0
			var b: float = TAU * float(k + 1) / 72.0
			var p: Array[Vector3] = [Vector3(cos(a), 0, sin(a)) * rings[i], Vector3(cos(b), 0, sin(b)) * rings[i], Vector3(cos(b), 0, sin(b)) * rings[i + 1], Vector3(cos(a), 0, sin(a)) * rings[i + 1]]
			for q in [0, 2, 1, 0, 3, 2]:
				st.set_normal(Vector3.UP)
				st.add_vertex(p[q])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _shader("disabled", GROUND)
	mi.layers = 2 # the edge light leaves no glare on it
	mi.custom_aabb = AABB(Vector3(-300, -10, -300), Vector3(600, 260, 600))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _make_blocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var at: Array = []
	for x in range(-23, 24):
		for z in range(-23, 24):
			var c := Vector3(float(x) * 12.0 + 6.0, 0, float(z) * 12.0 + 6.0)
			var r: float = c.length()
			if r < FLAT + 6.0 or r > FLAT + 226.0:
				continue
			var tall: float = rng.randf_range(7.0, 17.0) + (rng.randf_range(12.0, 30.0) if rng.randf() < 0.16 else 0.0)
			# The ones that will hang overhead reach further down.
			tall *= 1.0 + 1.5 * smoothstep(110.0, 220.0, r)
			var w: float = rng.randf_range(5.2, 7.6)
			var d: float = rng.randf_range(5.2, 7.6)
			var id := Color((r - FLAT) / 230.0 * 0.6 + rng.randf() * 0.4, rng.randf(), rng.randf(), rng.randf())
			at.append([Transform3D(Basis.from_scale(Vector3(w, tall, d)), c), id])
			if rng.randf() < 0.4:
				at.append([Transform3D(Basis.from_scale(Vector3(w * 0.62, tall + rng.randf_range(3.0, 9.0), d * 0.62)), c + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8))), id])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i][0])
		mm.set_instance_custom_data(i, at[i][1])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _shader("back", BLOCK)
	mi.custom_aabb = AABB(Vector3(-300, -10, -300), Vector3(600, 260, 600))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _make_sea() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2000000
	var n: int = 60000 if ViewQuality.high else 14000
	var near: int = n / (7 if ViewQuality.high else 3)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var one := QuadMesh.new()
	mm.mesh = one
	mm.instance_count = n
	for i in n:
		var p := Vector2.ZERO
		if i < near:
			# On the edge of the floor, shoulder to shoulder.
			p = Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf_range(pow(RADIUS + 1.6, 2.0), 47.0 * 47.0))
		else:
			# In the streets: along one of them, somewhere across it. Nobody inside a building.
			p = Vector2.from_angle(rng.randf() * TAU) * lerpf(44.0, 268.0, pow(rng.randf(), 0.72))
			var line: float = rng.randf_range(-2.6, 2.6)
			if rng.randf() < 0.5:
				p.x = roundf(p.x / 12.0) * 12.0 + line
			else:
				p.y = roundf(p.y / 12.0) * 12.0 + line
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, 0.0, p.y)))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	_sea = _shader("disabled", SEA)
	_crowd = MultiMeshInstance3D.new()
	_crowd.multimesh = mm
	_crowd.material_override = _sea
	_crowd.custom_aabb = AABB(Vector3(-300, -10, -300), Vector3(600, 260, 600))
	_crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crowd.visible = false
	add_child(_crowd)


func _make_shaft() -> void:
	var c := CylinderMesh.new()
	c.top_radius = 7.0
	c.bottom_radius = 7.0
	c.height = SHAFT_TOP - SHAFT_END + 40.0
	c.radial_segments = 48
	_shaft_mat = ShaderMaterial.new()
	_shaft_mat.shader = Shader.new()
	_shaft_mat.shader.code = SHAFT
	c.material = _shaft_mat
	shaft = MeshInstance3D.new()
	shaft.mesh = c
	shaft.position = Vector3(0, SHAFT_END + c.height * 0.5, 0)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shaft)


func shaft_open(k: float) -> void:
	_shaft_mat.set_shader_parameter(&"open", k)


func _make_walls() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var floor_ := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(160, 4, 160)
	floor_.shape = b
	floor_.position.y = -2.0
	body.add_child(floor_)
	# There is nothing there to see, so it only stops him, and not the view behind him.
	var edge := StaticBody3D.new()
	edge.collision_layer = 4
	edge.collision_mask = 0
	add_child(edge)
	for k in 24:
		var a: float = TAU * float(k) / 24.0
		var w := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = Vector3(10.0, 40.0, 1.0)
		w.shape = s
		w.position = Vector3(sin(a) * RADIUS, 20.0, cos(a) * RADIUS)
		w.rotation.y = a
		edge.add_child(w)
