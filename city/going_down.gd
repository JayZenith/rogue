extends Node3D
## Everybody else: out of every side street and down the same stairs. Real
## people, walking. Nobody is running. It asked, and they are going.
## Their walk is baked into a picture, so there can be hundreds of them. See
## tools/film/bake_walkers.gd.

const Human = preload("res://city/city_human.gd")
const WayDown = preload("res://city/way_down.gd")
const PACE_: float = 1.42
const GAP: float = 1.02 ## from one to the next in a file
const NEAR: float = 11.0
const CODE: String = """
shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D walk : filter_nearest, repeat_disable;
uniform float cloth = 1.0;
uniform float cut = 0.0;
varying float tone;
void vertex() {
	float at = fract(INSTANCE_CUSTOM.x) * 16.0;
	int a = int(at) % 16; int b = (a + 1) % 16; float k = fract(at);
	int who = int(UV2.x * float(textureSize(walk, 0).x));
	VERTEX = mix(texelFetch(walk, ivec2(who, a * 2), 0).xyz, texelFetch(walk, ivec2(who, b * 2), 0).xyz, k);
	NORMAL = normalize(mix(texelFetch(walk, ivec2(who, a * 2 + 1), 0).xyz, texelFetch(walk, ivec2(who, b * 2 + 1), 0).xyz, k));
	tone = INSTANCE_CUSTOM.y;
}
void fragment() {
	vec4 c = texture(tex, UV);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ALPHA = cut > 0.5 ? c.a : 1.0;
	float y = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
	if (cloth > 0.5) {
		ALBEDO = c.rgb * tone + vec3(0.034, 0.036, 0.042) * (1.0 - smoothstep(0.0, 0.075, y));
		ROUGHNESS = 0.86; SPECULAR = 0.3;
	} else {
		ALBEDO = mix(vec3(y), c.rgb, 0.7) * vec3(1.05, 1.08, 1.10);
		ROUGHNESS = 0.6; SPECULAR = 0.35;
	}
}"""

## Up the avenue on both sides, and in from the two side streets: where each of
## them walks, and how wide they are. At the stairs they are in eight files.
const WAYS: Array = [
	[Vector3(-6.4, 0, 6.5), Vector3(-4.6, 0, 22), Vector3(-2.2, 0, 33), Vector3(-0.68, 0, 40), Vector3(-0.68, 0, 54.6)],
	[Vector3(6.4, 0, 6.5), Vector3(4.6, 0, 22), Vector3(2.2, 0, 33), Vector3(0.68, 0, 40), Vector3(0.68, 0, 54.6)],
	[Vector3(-56, 0, 17.2), Vector3(-26, 0, 17.2), Vector3(-15.0, 0, 20.0), Vector3(-11.9, 0, 26.5), Vector3(-5.6, 0, 35.2), Vector3(-1.85, 0, 40.0), Vector3(-1.85, 0, 54.6)],
	[Vector3(56, 0, 17.2), Vector3(26, 0, 17.2), Vector3(15.0, 0, 20.0), Vector3(11.9, 0, 26.5), Vector3(5.6, 0, 35.2), Vector3(1.85, 0, 40.0), Vector3(1.85, 0, 54.6)]]
const WIDE: float = 1.6

static var _curves: Array[Curve3D] = []
static var _who: Array = []
static var _mats: Array = []

var _file: PackedInt32Array = [] ## way * 2 + side
var _at: PackedFloat32Array = []
var _out: PackedFloat32Array = [] ## how far to the side he would walk if there was room
var _kind: PackedInt32Array = []
var _look: PackedColorArray = []
var _big: PackedFloat32Array = []
var _mm: Array = [] ## per person: near, far
var _went: float = 0.0
var front: float = INF ## nobody is further along than this yet; it comes on at their pace


static func ways() -> Array[Curve3D]:
	if _curves.is_empty():
		for w: Array in WAYS:
			var c := Curve3D.new()
			for k in w.size():
				var way: Vector3 = ((w[mini(k + 1, w.size() - 1)] as Vector3) - (w[maxi(k - 1, 0)] as Vector3)) * 0.16
				if k == w.size() - 1 or k == w.size() - 2:
					way = Vector3(0, 0, 1.4)
				c.add_point(w[k], -way, way)
			_curves.append(c)
	return _curves


## How wide one side of the way is, this far from its end.
static func _room(left: float) -> float:
	return lerpf(0.30, WIDE, smoothstep(16.0, 27.0, left))


## The nearest place to `p` that is nobody's way: [where, facing them, whether there is one].
static func aside(p: Vector2, by: float) -> Array:
	var face: float = 0.0
	for n in 10:
		var bad: bool = false
		var best: float = INF
		for c: Curve3D in ways():
			var o: float = c.get_closest_offset(Vector3(p.x, 0, p.y))
			var q: Vector3 = c.sample_baked(o)
			var off := Vector2(p.x - q.x, p.y - q.z)
			var need: float = _room(c.get_baked_length() - o) + by
			if off.length() - need < best:
				best = off.length() - need
				face = atan2(-off.x, -off.y)
			if off.length() < need - 0.01:
				bad = true
				p = Vector2(q.x, q.z) + (off.normalized() if off.length() > 0.05 else Vector2(signf(q.x), 0.0)) * need
		if not bad:
			return [p, face, true]
	return [p, face, false]


func _ready() -> void:
	_lay_out()
	if _who.is_empty():
		_who = (load("res://city/walkers.res") as Resource).get_meta(&"who")
		var looks: Array[Shader] = []
		for hair in 2:
			var sh := Shader.new()
			sh.code = CODE if hair else CODE.replace("	ALPHA_SCISSOR_THRESHOLD = 0.4;\n	ALPHA = cut > 0.5 ? c.a : 1.0;\n", "")
			if hair:
				sh.code = sh.code.replace("diffuse_lambert_wrap", "diffuse_lambert_wrap, cull_disabled")
			looks.append(sh)
		for w: Dictionary in _who:
			var its: Array = []
			for j in (w["parts"] as Array).size():
				var part: String = w["parts"][j]
				var m := ShaderMaterial.new()
				m.shader = looks[1 if part == "opacity" else 0]
				m.set_shader_parameter(&"tex", load(Human.PEOPLE + "%s/%s_%s_color.%s" % [w["name"], w["code"], part, "png" if part == "opacity" else "jpg"]))
				m.set_shader_parameter(&"walk", w["walk"])
				m.set_shader_parameter(&"cloth", 1.0 if part == "body" else 0.0)
				m.set_shader_parameter(&"cut", 1.0 if part == "opacity" else 0.0)
				(w["near"] as ArrayMesh).surface_set_material(j, m)
				(w["far"] as ArrayMesh).surface_set_material(j, m)
				its.append(m)
			_mats.append(its)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var n: int = 0
	for f in 8:
		var long: float = ways()[f / 2].get_baked_length()
		var many: int = int(long / GAP)
		for k in many:
			_file.append(f)
			_at.append((float(k) + 0.5 * float(f % 2) + rng.randf_range(-0.10, 0.10)) * long / float(many))
			_out.append(rng.randf_range(0.18, 1.0))
			_kind.append((f * 5 + k * 3 + k / 14) % _who.size()) # nobody walks beside himself
			_look.append(Color(rng.randf(), [1.0, 0.62, 0.8, 1.12][rng.randi() % 4], 0, 0))
			_big.append(rng.randf_range(0.96, 1.05))
			n += 1
	for w: Dictionary in _who:
		var pair: Array = []
		for which: String in ["near", "far"]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = w[which]
			mm.instance_count = n / _who.size() + 8
			mm.visible_instance_count = 0
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			mi.custom_aabb = AABB(Vector3(-60, -5, 0), Vector3(120, 9, 58))
			add_child(mi)
			pair.append(mm)
		_mm.append(pair)
	_process(0.0)


func _process(delta: float) -> void:
	if not visible:
		return
	_went += delta * PACE_
	front += delta * PACE_
	var cam: Camera3D = get_viewport().get_camera_3d()
	var eye: Vector3 = to_local(cam.global_position) if cam != null else Vector3.ZERO
	var had := PackedInt32Array()
	had.resize(_who.size() * 2)
	for i in _file.size():
		var x: Transform3D = place(i)
		if x.origin.z > front:
			continue
		var q: int = 1 if x.origin.distance_squared_to(eye) > NEAR * NEAR else 0
		var k: int = _kind[i]
		var mm: MultiMesh = _mm[k][q]
		var slot: int = had[k * 2 + q]
		if slot >= mm.instance_count:
			continue
		mm.set_instance_transform(slot, x)
		# His feet go as far as he does: nobody's pace is anybody else's.
		var look: Color = _look[i]
		look.r = fposmod(look.r + (_went + _ahead(i)) / (float(_who[k]["stride"]) * _big[i]), 1.0)
		mm.set_instance_custom_data(slot, look)
		had[k * 2 + q] = slot + 1
	for k in _who.size():
		for q in 2:
			(_mm[k][q] as MultiMesh).visible_instance_count = had[k * 2 + q]


func place(i: int) -> Transform3D:
	var f: int = _file[i]
	var long: float = _long[f / 2]
	var at: float = fposmod(_at[i] + _went + _ahead(i), long)
	var p: Vector3 = _stood(at, long, i)
	var way: Vector3 = (_stood(at + 0.35, long, i) - p) if at < long - 0.4 else (p - _stood(at - 0.35, long, i))
	p.y = 0.02 - WayDown.down(p.x, p.z)
	# Nobody is square to the street. And down the stairs they watch their feet.
	var turn: float = 0.13 * sin(_went * 0.5 + _look[i].r * 40.0) * smoothstep(5.0, 14.0, long - at)
	return Transform3D(Basis(Vector3.UP, atan2(way.x, way.z) + turn).scaled(Vector3.ONE * _big[i]), p)


## Ahead of where he would be, or behind it: he hangs back, sees a gap and takes it.
func _ahead(i: int) -> float:
	var a: float = _look[i].r * 57.0
	return 0.17 * sin(_went * 0.62 + a) + 0.08 * sin(_went * 1.27 + a * 2.3)


## The four ways, a point every STEP and which way is out from there. A curve is slow to ask five hundred people about.
const STEP: float = 0.2
static var _pts: Array[PackedVector3Array] = []
static var _side: Array[PackedVector3Array] = []
static var _long: PackedFloat32Array = []

static func _lay_out() -> void:
	if not _pts.is_empty():
		return
	for c: Curve3D in ways():
		var long: float = c.get_baked_length()
		var p := PackedVector3Array()
		var s := PackedVector3Array()
		for k in int(long / STEP) + 3:
			var at: float = minf(float(k) * STEP, long)
			p.append(c.sample_baked(at))
			s.append((c.sample_baked(minf(at + 0.4, long)) - c.sample_baked(maxf(at - 0.4, 0.0))).normalized().cross(Vector3.UP))
		_pts.append(p)
		_side.append(s)
		_long.append(long)


## Wide in the street, and one behind the other at the stairs.
func _stood(at: float, long: float, i: int) -> Vector3:
	var f: int = _file[i]
	var k: int = int(at / STEP)
	var part: float = at / STEP - float(k)
	var tight: float = smoothstep(27.0, 16.0, long - at)
	var off: float = lerpf(WIDE, 0.30, tight) * (lerpf(_out[i], 1.0, tight) + 0.10 * sin(_went * 0.35 + _look[i].r * 91.0) * (1.0 - tight))
	return _pts[f / 2][k].lerp(_pts[f / 2][k + 1], part) + _side[f / 2][k].lerp(_side[f / 2][k + 1], part) * (off if f % 2 else -off)
