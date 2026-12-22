extends Node3D
## What they are offering. One warm room, and then the glass, and then how many
## of them there are. Built off to one side of the city and only ever seen in a film.
## Nobody in it is hurt. That is the point.

const Human = preload("res://city/city_human.gd")
const Gen = preload("res://origin/gen_body.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const W: float = 5.4 ## one enclosure, glass to glass
const TALL: float = 3.3
const DEEP: float = 4.4
const ACROSS: float = 19.0 ## to the other side of the hall

const WALL: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// A cliff of lit rooms, each one really a room: the ray goes in through the glass and finds the back wall, the floor, or whoever lives there.
uniform bool hole = false;
varying vec3 lp; varying vec3 le;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() { lp = VERTEX; le = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz; }
float body(vec2 p, float seated) {
	p.y += seated * 0.42;
	float head = length((p - vec2(0.0, 1.60)) * vec2(1.15, 1.0)) - 0.115;
	float torso = max(abs(p.x) - mix(0.15, 0.225, smoothstep(0.9, 1.4, p.y)), abs(p.y - 1.13) - 0.33);
	float legs = max(abs(abs(p.x) - 0.095) - 0.075, abs(p.y - 0.42) - 0.43);
	return min(min(head, torso), legs);
}
void fragment() {
	vec2 size = vec2(5.4, 3.3);
	vec2 q = lp.xy / size + vec2(0.5, 0.0);
	vec2 id = floor(q); vec2 f = (q - id) * size; f.x -= size.x * 0.5;
	if (hole && abs(id.x) < 1.5 && id.y == 0.0) { discard; }
	float r = h(id + 3.1); float r2 = h(id * 1.7 + 9.0);
	vec3 d = normalize(lp - le); d.z = -abs(d.z);
	// where the ray leaves the room
	vec3 far = vec3((sign(d.x) * size.x * 0.5 - f.x) / (abs(d.x) < 1e-4 ? 1e-4 : d.x), ((d.y > 0.0 ? size.y : 0.0) - f.y) / (abs(d.y) < 1e-4 ? 1e-4 : d.y), -4.4 / min(d.z, -1e-4));
	float t = min(far.x, min(far.y, far.z));
	vec3 p = vec3(f, 0.0) + d * t;
	vec3 warm = mix(vec3(1.0, 0.70, 0.40), vec3(0.96, 0.86, 0.70), r);
	vec3 c = warm * 0.20;
	if (t == far.y) { c = d.y > 0.0 ? warm * 1.1 * smoothstep(1.6, 0.3, length(p.xz + vec2(0.0, 2.2))) + warm * 0.12 : warm * vec3(0.26, 0.17, 0.11) * (0.7 + 0.3 * step(0.5, fract(p.x * 2.0))); }
	else if (t == far.z) {
		c = warm * 0.30 * (0.55 + 0.45 * p.y / size.y);
		// the same window, and the same spring in it
		vec2 w = abs(p.xy - vec2(-1.1, 1.75)) - vec2(0.75, 0.62);
		if (max(w.x, w.y) < 0.0) { c = mix(vec3(0.42, 0.72, 0.34), vec3(0.62, 0.86, 1.0), smoothstep(1.45, 1.75, p.y)) * 1.15; if (abs(p.x + 1.1) < 0.03 || abs(p.y - 1.75) < 0.03) { c = warm * 0.5; } }
		vec2 s = abs(p.xy - vec2(1.2, 0.42)) - vec2(0.85, 0.42);
		if (max(s.x, s.y) < 0.0) { c = mix(vec3(0.10, 0.16, 0.20), vec3(0.22, 0.10, 0.07), r2) * 1.2; }
	}
	else { c *= 0.8 + 0.4 * p.y / size.y; }
	// whoever lives there: some sit, some stand at the glass, some walk up and down
	float stand = -1.0 - 2.4 * r2;
	float ts = stand / d.z; 
	if (ts < t && r > 0.10) {
		vec3 b = vec3(f, 0.0) + d * ts;
		float pace = r2 > 0.62 ? 1.0 : 0.0;
		float walk = (abs(fract(TIME * (0.055 + 0.02 * r) + r * 7.0) * 2.0 - 1.0) * 2.0 - 1.0) * 1.7;
		float x = mix((r - 0.5) * 2.6, walk, pace);
		float e = body(b.xy - vec2(x, 0.02 * pace * abs(sin(TIME * 5.0 + r * 20.0))), (1.0 - pace) * step(0.55, h(id + 21.0)));
		float a = smoothstep(0.02, -0.01, e);
		c = mix(c, warm * vec3(0.060, 0.045, 0.040), a);
	}
	float on = r > 0.03 ? 1.0 : 0.06;
	c *= on;
	// glass, and the steel round it
	vec2 g = vec2(size.x * 0.5 - abs(f.x), min(f.y, size.y - f.y));
	float frame = 1.0 - smoothstep(0.09, 0.11, min(g.x, g.y));
	c += vec3(0.05, 0.08, 0.11) * smoothstep(0.35, 0.0, abs(fract((f.x + f.y * 0.6) * 0.22 + r) - 0.5) - 0.06) * 0.35;
	c = mix(c, vec3(0.012, 0.014, 0.018), frame);
	float tag = max(abs(f.x - 1.9) - 0.26, abs(f.y - 0.10) - 0.035);
	c += vec3(1.0, 0.08, 0.03) * smoothstep(0.01, 0.0, tag) * 1.4;
	float away = distance(CAMERA_POSITION_WORLD, (MODEL_MATRIX * vec4(lp, 1.0)).xyz);
	ALBEDO = mix(c * vec3(2.5, 2.1, 1.7), vec3(0.020, 0.012, 0.012), 1.0 - exp(-away * 0.0105));
}
"""

var her: Node3D
var him: Node3D
var env: Environment
var _keepers: Array[Gen] = []
var _t: float = 0.0
var _way: float = 1.0
var _turned: float = PI * 0.5
var _facing: float = PI * 0.5
var _suns: Array[Node3D] = []
var _birds: AudioStreamPlayer


func _mat(c: Color, rough: float = 0.8, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func _box(size: Vector3, at: Vector3, m: Material, turn: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	mi.rotation = turn
	add_child(mi)
	return mi


func _round(r0: float, r1: float, high: float, at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r0
	c.bottom_radius = r1
	c.height = high
	c.radial_segments = 24
	mi.mesh = c
	mi.material_override = m
	mi.position = at
	add_child(mi)


func _write(s: String, at: Vector3, size: int, c: Color) -> void:
	var l := Label3D.new()
	l.text = s
	l.font = ThinBar.lettering()
	l.font_size = size * 2
	l.pixel_size = 0.0011
	l.outline_size = 0
	l.shaded = false
	l.modulate = c
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.line_spacing = 8.0
	l.position = at
	add_child(l)


func build() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.010, 0.007, 0.008)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.72, 0.62)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	for k in 2:
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = WALL
		m.set_shader_parameter(&"hole", k == 0)
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(W * 61.0, TALL * 56.0)
		mi.mesh = q
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if k == 1:
			mi.rotation.y = PI
			mi.position.z = ACROSS
		add_child(mi)
	var steel := _mat(Color(0.055, 0.058, 0.066), 0.4)
	steel.metallic = 0.6
	# Where the ones who look after them walk.
	_box(Vector3(W * 40.0, 0.18, 2.9), Vector3(0, -0.10, 1.5), steel)
	_box(Vector3(W * 40.0, 0.05, 0.05), Vector3(0, 1.02, 2.92), steel)
	_box(Vector3(W * 40.0, 0.02, 0.05), Vector3(0, -0.005, 2.80), _mat(Color(1.0, 0.09, 0.04), 0.5, 4.0))
	for x in range(-14, 15):
		_box(Vector3(0.05, 1.05, 0.05), Vector3(float(x) * 2.7, 0.5, 2.92), steel)
	for cx in [-1, 0, 1]:
		_room(W * float(cx), cx)
	her = _person(1, Vector3(1.05, 0, -2.75))
	her.call(&"clip", &"idle")
	_sit(her)
	him = _person(4, Vector3(W, 0, -1.3))
	him.call(&"_play", &"move/walk", 0.8)
	# Two of them, on their rounds.
	var red := {"plate": Color(0.045, 0.045, 0.05), "joint": Color(0.05, 0.05, 0.055), "glow": Color(1.0, 0.07, 0.03), "eye": 11.0, "seam_energy": 2.4}
	for k in 2:
		var g := Gen.new()
		add_child(g)
		g.build(red)
		g.position = [Vector3(-0.75, 0, 1.45), Vector3(0.55, 0, 1.75)][k]
		g.rotation.y = PI + [0.25, -0.30][k]
		g.bend.turn = {&"neck": [Vector3(0.10, 0.10, 0.22), Vector3(0.06, -0.16, 0.0)][k]}
		g.anim.seek(0.8 * float(k), true)
		_keepers.append(g)
	visible = false


func _room(x: float, which: int) -> void:
	var kept: bool = which != -1
	var warm := Color(1.0, 0.83, 0.62)
	var wall: Material = _mat(Color(0.62, 0.54, 0.44) if kept else Color(0.30, 0.33, 0.38), 0.95)
	var wood: Material = _mat(Color(0.30, 0.19, 0.115) if kept else Color(0.16, 0.17, 0.19), 0.35)
	_box(Vector3(W, 0.1, DEEP), Vector3(x, -0.05, -DEEP * 0.5), wood)
	_box(Vector3(W, 0.1, DEEP), Vector3(x, TALL, -DEEP * 0.5), wall)
	_box(Vector3(W, TALL, 0.1), Vector3(x, TALL * 0.5, -DEEP), wall)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.1, TALL, DEEP), Vector3(x + s * (W * 0.5 - 0.03), TALL * 0.5, -DEEP * 0.5), wall)
	var steel := _mat(Color(0.03, 0.032, 0.038), 0.35)
	for y: float in [0.05, TALL - 0.05]:
		_box(Vector3(W, 0.12, 0.10), Vector3(x, y, 0.0), steel)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.12, TALL, 0.10), Vector3(x + s * W * 0.5, TALL * 0.5, 0.0), steel)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.55, 0.75, 0.90, 0.055)
	glass.roughness = 0.05
	glass.metallic_specular = 0.9
	_box(Vector3(W - 0.1, TALL - 0.1, 0.03), Vector3(x, TALL * 0.5, 0.0), glass).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The plate on the glass.
	_box(Vector3(1.20, 0.40, 0.03), Vector3(x + 1.72, 0.52, 0.07), _mat(Color(0.014, 0.015, 0.018), 0.4))
	_box(Vector3(1.20, 0.012, 0.035), Vector3(x + 1.72, 0.325, 0.072), _mat(Color(1.0, 0.10, 0.04), 0.5, 5.0))
	_write(["UNIT-07\\nTHE LAST ONE THAT ASKED\\nRESERVED", "HUMAN   1,204,511\\nCALM.   FED.   SAFE.\\nLAST ASKED:   2,914 DAYS AGO", "HUMAN   1,204,512\\nPACING\\nPUZZLE DUE:   TODAY"][which + 1].c_unescape(), Vector3(x + 1.17, 0.52, 0.09), 25, Color(0.93, 0.94, 0.96))
	var lamp := OmniLight3D.new()
	lamp.light_color = warm if kept else Color(0.45, 0.62, 1.0)
	lamp.light_energy = 8.0 if kept else 7.0
	lamp.omni_range = 6.0
	lamp.shadow_enabled = which == 0
	lamp.position = Vector3(x + (0.2 if kept else 0.0), 2.7, -1.7)
	add_child(lamp)
	if not kept:
		# Nothing in it but somewhere to stand, his size, facing out.
		_round(0.62, 0.68, 0.10, Vector3(x, 0.05, -2.2), steel)
		_round(0.50, 0.50, 0.012, Vector3(x, 0.107, -2.2), _mat(Color(0.25, 0.60, 1.0), 0.5, 3.5))
		for s: float in [-1.0, 1.0]:
			_box(Vector3(0.09, 1.9, 0.12), Vector3(x + s * 0.55, 0.95, -2.75), steel, Vector3(0, 0, -0.08 * s))
			_box(Vector3(0.34, 0.07, 0.10), Vector3(x + s * 0.36, 1.50, -2.68), steel, Vector3(0, 0, 0.3 * s))
		return
	# A window with a spring in it, and a wall behind that.
	var sky := ShaderMaterial.new()
	sky.shader = Shader.new()
	sky.shader.code = """shader_type spatial; render_mode unshaded;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() { float y = 1.0 - UV.y; vec3 c = mix(vec3(0.80, 0.90, 1.0), vec3(0.30, 0.58, 0.95), y); c = mix(c, vec3(1.0), smoothstep(0.52, 0.8, n(UV * vec2(5.0, 9.0) + TIME * 0.02)) * 0.6 * y);
	float hill = 0.34 + 0.10 * sin(UV.x * 5.0 + 1.0); float leaf = n(UV * 60.0); c = mix(c, mix(vec3(0.12, 0.30, 0.07), vec3(0.40, 0.62, 0.18), leaf), step(y, hill)); c = mix(c, vec3(1.0, 0.72, 0.78) * (0.7 + 0.5 * leaf), step(0.62, n(UV * vec2(11.0, 7.0) + 4.0)) * step(0.55, y) * step(0.62, UV.x)); ALBEDO = c * 1.5; }"""
	_box(Vector3(1.60, 1.30, 0.02), Vector3(x - 1.1, 1.75, -DEEP + 0.07), sky)
	var trim: Material = _mat(Color(0.80, 0.76, 0.68), 0.6)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.08, 1.46, 0.07), Vector3(x - 1.1 + s * 0.84, 1.75, -DEEP + 0.09), trim)
		_box(Vector3(1.76, 0.08, 0.07), Vector3(x - 1.1, 1.75 + s * 0.69, -DEEP + 0.09), trim)
	_box(Vector3(0.04, 1.3, 0.04), Vector3(x - 1.1, 1.75, -DEEP + 0.10), trim)
	var cloth: Material = _mat(Color(0.12, 0.21, 0.25) if which == 0 else Color(0.27, 0.13, 0.09), 1.0)
	_box(Vector3(2.0, 0.42, 0.85), Vector3(x + 1.15, 0.25, -2.95), cloth)
	_box(Vector3(2.0, 0.62, 0.24), Vector3(x + 1.15, 0.62, -3.36), cloth, Vector3(-0.12, 0, 0))
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.22, 0.62, 0.9), Vector3(x + 1.15 + s * 1.05, 0.32, -2.95), cloth)
	_box(Vector3(2.9, 0.02, 1.9), Vector3(x + 0.2, 0.012, -1.9), _mat(Color(0.42, 0.13, 0.08) if which == 0 else Color(0.20, 0.22, 0.20), 1.0))
	_round(0.40, 0.40, 0.04, Vector3(x - 0.45, 0.46, -2.3), wood)
	_round(0.03, 0.05, 0.45, Vector3(x - 0.45, 0.23, -2.3), wood)
	_round(0.15, 0.08, 0.07, Vector3(x - 0.45, 0.515, -2.3), trim)
	for a in 4:
		var f := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.052
		sp.height = 0.098
		f.mesh = sp
		f.material_override = _mat(Color(0.72, 0.10, 0.05) if a % 2 else Color(0.80, 0.42, 0.07), 0.35)
		f.position = Vector3(x - 0.45 + 0.055 * cos(float(a) * 1.6), 0.575, -2.3 + 0.055 * sin(float(a) * 1.6))
		add_child(f)
	# Where the food comes from. A door that has no handle on this side.
	_box(Vector3(0.05, 0.32, 0.55), Vector3(x - W * 0.5 + 0.06, 0.95, -2.3), steel)
	_box(Vector3(0.055, 0.02, 0.55), Vector3(x - W * 0.5 + 0.065, 1.13, -2.3), _mat(Color(0.3, 1.0, 0.5), 0.5, 3.0))
	_box(Vector3(0.05, 2.15, 0.95), Vector3(x + W * 0.5 - 0.06, 1.08, -1.6), trim)
	for k in 3:
		_box(Vector3(0.30, 0.38, 0.02), Vector3(x + 0.55 + 0.45 * float(k), 1.72 + 0.05 * float(k % 2), -DEEP + 0.07), _mat([Color(0.36, 0.42, 0.30), Color(0.55, 0.36, 0.22), Color(0.24, 0.30, 0.42)][k], 0.8))


func _person(who: int, at: Vector3) -> Node3D:
	var h: Node3D = Human.new()
	add_child(h)
	h.call(&"build", who, PackedVector2Array(), 1.1, 0)
	h.set_process(false)
	h.position = at
	return h


func _sit(h: Node3D) -> void:
	h.position.y = -0.36
	h.call(&"hold", {"L Thigh": Vector3(-1.42, 0, 0.08), "R Thigh": Vector3(-1.42, 0, -0.08), "L Calf": Vector3(1.36, 0, 0.0), "R Calf": Vector3(1.46, 0, 0.0), "Spine": Vector3(-0.10, 0, 0),
		"L UpperArm": Vector3(-0.45, 0, 0), "R UpperArm": Vector3(-0.45, 0, 0), "L Forearm": Vector3(-0.35, 0, 0), "R Forearm": Vector3(-0.35, 0, 0), "Head": Vector3(0.02, 0, 0)}, 0.05)


## In here now, or out in the street.
func light(on: bool) -> void:
	visible = on
	if on:
		for n in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
			if (n as Node3D).visible:
				(n as Node3D).visible = false
				_suns.append(n)
	else:
		for n in _suns:
			if is_instance_valid(n):
				n.visible = true
		_suns.clear()


func _exit_tree() -> void:
	light(false)


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	# Up and down. The floor has a line worn in it.
	# He goes round at each end, not about.
	if (him.position.x - W) * _way > 1.25:
		_way = -_way
		_turned += PI
	_facing = move_toward(_facing, _turned, 3.4 * delta)
	him.rotation.y = _facing
	him.position += Vector3(sin(_facing), 0, cos(_facing)) * 1.12 * delta
	for k in 2:
		_keepers[k].bend.turn[&"spine1"] = Vector3(0.02 * sin(_t * 0.7 + float(k)), 0, 0)
