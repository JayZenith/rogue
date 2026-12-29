extends Node3D
## The last sled out of the station. The others have gone on ahead, one of them
## to a cradle. Half a minute in a tunnel with nothing to shoot, and
## Ada on the radio. Then daylight.
## The tunnel is what moves; the sled stays where it is.

signal arrived()

const Film = preload("res://city/swarm_film.gd")
const Talk = preload("res://audio/talk.gd")
const Gen = preload("res://origin/gen_body.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const Look = preload("res://effects_shared/look.gd")
const RED := Color(1.0, 0.10, 0.04)
const WARM := Color(1.0, 0.66, 0.34)
const LONG: float = 260.0
const GAP: float = 13.0 ## between one ring of lamps and the next

const TUNNEL: String = """
shader_type spatial;
render_mode cull_front, shadows_disabled;
uniform float along = 0.0;
uniform float open = 0.0;
varying vec3 lp;
varying vec3 eye;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() { lp = VERTEX; eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz; }
// The next tunnel over, where the wall between is only pillars: the ones who left
// before him, sled after sled of them standing in rows.
vec3 others(vec3 from, vec3 dir) {
	float t = (sign(dir.x) * 9.5 - from.x) / dir.x;
	vec3 p = from + dir * t;
	float up = -p.z + 1.7; // the tube lies on its back: -z of it is up
	float s = p.y + TIME * 5.0; // a little faster than he is
	float car = floor(s / 7.0);
	float in_car = s - car * 7.0;
	// A wall behind them with their light on it: they are what is dark in front.
	float beat = 0.6 + 0.4 * sin(s * 0.9);
	vec3 c = mix(vec3(0.02, 0.012, 0.012), vec3(0.46, 0.065, 0.032), exp(-pow((up - 1.25) * 0.85, 2.0)) * beat);
	c += vec3(1.0, 0.60, 0.30) * 1.6 * smoothstep(0.06, 0.02, abs(up - 3.0)) * step(0.35, fract(p.y / 9.0 + 0.0));
	float here = step(0.6, in_car);
	c += vec3(1.0, 0.07, 0.03) * here * exp(-pow((up - 0.42) * 16.0, 2.0)) * 2.4;
	c += vec3(1.0, 0.07, 0.03) * exp(-abs(up - 0.5) * 1.1) * 0.13;
	float k = fract(in_car / 0.8) - 0.5;
	float who = h(vec2(car, floor(in_car / 0.8)));
	float b = up - 0.55 - who * 0.10;
	float x = abs(k) * 0.8;
	float body = step(x, mix(0.12, 0.21, smoothstep(0.95, 1.4, b))) * step(0.85, b) * step(b, 1.47);
	body = max(body, step(abs(x - 0.10), 0.065) * step(0.0, b) * step(b, 0.9)); // legs, and the light between them
	body = max(body, step(abs(x - 0.285), 0.045) * step(0.62, b) * step(b, 1.44));
	body = max(body, step(max(x - 0.115, abs(b - 1.70) - 0.10), 0.0)); // the same head he has
	body = max(body, step(x, 0.05) * step(1.4, b) * step(b, 1.65));
	c = mix(c, vec3(0.02, 0.004, 0.003), body * here);
	c += here * vec3(1.0, 0.10, 0.05) * 5.0 * step(abs(b - 1.74), 0.022) * step(abs(abs(k * 0.8) - 0.055), 0.028);
	c += here * vec3(1.0, 0.10, 0.05) * 2.0 * step(abs(b - 1.12), 0.03) * step(abs(k * 0.8), 0.04);
	return c;
}
void fragment() {
	float z = lp.y - along; // +y of the tube is behind him: the walls go back past him
	float a = atan(lp.x, lp.z) / 6.2832 + 0.5;
	vec2 cell = floor(vec2(a * 18.0, z / 3.25));
	vec2 f = fract(vec2(a * 18.0, z / 3.25));
	float seam = 1.0 - smoothstep(0.0, 0.05, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y) * 1.6));
	float rib = 1.0 - smoothstep(0.30, 0.36, abs(mod(z, 13.0) - 6.5));
	float t = h(cell);
	ALBEDO = vec3(0.12, 0.13, 0.15) * (0.55 + 0.7 * t) * (1.0 - 0.75 * seam) + rib * 0.02;
	ROUGHNESS = 0.32 + 0.4 * t;
	METALLIC = 0.55;
	// A ring of lamps on every rib, most of them out, and three red lines.
	float n = floor(z / 13.0);
	float lit = step(0.30, h(vec2(n, floor(a * 18.0))));
	float lamp = rib * lit * step(0.32, f.x) * step(f.x, 0.68) * step(0.18, abs(a - 0.5));
	float road = exp(-pow((abs(fract(a * 3.0 + 0.5) - 0.5)) * 90.0, 2.0)) * (0.55 + 0.45 * sin(z * 0.35 + TIME * 3.0));
	float near = exp(-pow(abs(mod(z, 13.0) - 6.5) / 2.4, 1.4)) * step(0.18, abs(a - 0.5));
	EMISSION = vec3(1.0, 0.60, 0.28) * near * (0.09 + 0.11 * t) * (1.0 - 0.8 * seam) + vec3(1.0, 0.66, 0.34) * lamp * 5.0 + vec3(1.0, 0.07, 0.03) * road * 2.2;
	// Going by this fast the pillars are a haze and what is behind them is not.
	float height = -lp.z;
	float gap = open * smoothstep(-1.9, -1.7, height) * (1.0 - smoothstep(1.5, 1.7, height)) * smoothstep(3.0, 3.4, abs(lp.x));
	if (gap > 0.0) {
		float pillar = smoothstep(0.55, 1.0, abs(mod(z, 13.0) - 6.5) / 6.5) * 0.35 + 0.18;
		vec3 there = others(eye, normalize(lp - eye));
		ALBEDO *= 1.0 - gap * 0.9;
		EMISSION = mix(EMISSION, there * (1.0 - pillar) + EMISSION * pillar, gap);
		SPECULAR = 0.5 * (1.0 - gap);
	}
	// It has rained up there, and it comes down here: the floor carries every lamp as a streak.
	float floor_ = smoothstep(-1.5, -2.6, height);
	float wetz = exp(-pow(abs(mod(z - 2.0, 13.0) - 6.5) / 4.6, 2.0));
	EMISSION += vec3(1.0, 0.55, 0.25) * floor_ * wetz * 0.30 * smoothstep(0.25, 0.7, h(vec2(floor(lp.x * 9.0), 3.0)));
	ROUGHNESS = mix(ROUGHNESS, 0.14, floor_);
}
"""

var _film: Film
var _talk: Talk
var _seven: Gen
var _sled: Node3D
var _mat: ShaderMaterial
var _lamp: OmniLight3D
var _sparks: GPUParticles3D
var _end: MeshInstance3D
var _end_mat: StandardMaterial3D
var _along: float = 0.0
var _speed: float = 26.0
var _t: float = 0.0
var _day: float = 18.4 ## when it runs out of tunnel
var _shut: float = 13.2 ## when the wall is a wall again
var _beats: Array = []
var _player: Node3D
var _we: WorldEnvironment
var _was: Environment
var _done: bool = false
var _rings: int = 0


# ---------------------------------------------------------------- the sled
static func _steel(c: Color, rough: float, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = 0.6
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


static func _box(to: Node3D, size: Vector3, at: Vector3, m: Material, turn: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	mi.rotation = turn
	to.add_child(mi)
	return mi


## Forward is -Z; the deck is at 0.34.
static func sled() -> Node3D:
	var s := Node3D.new()
	var hull := _steel(Color(0.10, 0.105, 0.115), 0.45)
	var pale := _steel(Color(0.42, 0.43, 0.44), 0.5)
	var tread := _steel(Color(0.045, 0.047, 0.052), 0.85)
	var red := _steel(RED, 0.5, 5.0)
	_box(s, Vector3(2.5, 0.20, 4.8), Vector3(0, 0.22, 0), hull)
	_box(s, Vector3(2.1, 0.03, 4.3), Vector3(0, 0.335, 0), tread)
	_box(s, Vector3(2.5, 0.42, 0.16), Vector3(0, 0.36, -2.46), pale, Vector3(0.5, 0, 0))
	_box(s, Vector3(1.9, 0.05, 0.05), Vector3(0, 0.44, -2.56), red)
	for x: float in [-1.0, 1.0]:
		_box(s, Vector3(0.24, 0.26, 5.1), Vector3(x * 1.22, 0.16, 0), pale)
		_box(s, Vector3(0.03, 0.045, 4.6), Vector3(x * 1.35, 0.20, 0), red)
		# The rail in front of whoever is riding.
		_box(s, Vector3(0.07, 1.0, 0.07), Vector3(x * 0.72, 0.84, -1.55), pale)
		# Cradles, for things the size of a person. Nothing in them.
		for k in 2:
			_box(s, Vector3(0.09, 1.25, 0.12), Vector3(x * 1.05, 0.95, 0.75 + 0.95 * float(k)), hull, Vector3(0, 0, -0.10 * x))
			_box(s, Vector3(0.30, 0.07, 0.10), Vector3(x * 0.92, 1.35, 0.75 + 0.95 * float(k)), pale, Vector3(0, 0, 0.3 * x))
	_box(s, Vector3(1.52, 0.07, 0.07), Vector3(0, 1.34, -1.55), pale)
	_box(s, Vector3(2.3, 0.9, 0.12), Vector3(0, 0.78, 2.28), hull)
	_box(s, Vector3(1.7, 0.05, 0.03), Vector3(0, 1.12, 2.35), red)
	var l := Label3D.new()
	l.text = "CITY"
	l.font = ThinBar.lettering()
	l.font_size = 64
	l.pixel_size = 0.0045
	l.outline_size = 0
	l.modulate = Color(0.85, 0.87, 0.9)
	l.position = Vector3(0, 0.83, 2.35)
	s.add_child(l)
	return s


## His right hand, closed on the rail in front of him.
class Grip extends SkeletonModifier3D:
	var on: Node3D ## the sled

	func _process_modification_with_delta(_delta: float) -> void:
		if on == null or not on.is_inside_tree():
			return
		var s: Skeleton3D = get_skeleton()
		var into: Transform3D = s.global_transform.affine_inverse() * on.global_transform
		var arm: int = s.find_bone(&"upper_arm.R")
		var fore: int = s.find_bone(&"forearm.R")
		var hand: int = s.find_bone(&"hand.R")
		var from: Vector3 = s.get_bone_global_pose(arm).origin
		var bend: Vector3 = s.get_bone_global_pose(fore).origin
		var wrist: Vector3 = s.get_bone_global_pose(hand).origin
		var a: float = from.distance_to(bend)
		var b: float = bend.distance_to(wrist)
		var to: Vector3 = into * Vector3(0.36, 1.43, -1.44) - from
		var d: float = clampf(to.length(), absf(a - b) + 0.01, a + b - 0.005)
		var way: Vector3 = to.normalized()
		# The elbow hangs down and out.
		var side: Vector3 = (into.basis * Vector3(0.55, -1.0, 0.3)).slide(way).normalized()
		var along: float = (a * a - b * b + d * d) / (2.0 * d)
		var elbow: Vector3 = from + way * along + side * sqrt(maxf(a * a - along * along, 0.0))
		_swing(s, arm, bend - from, elbow - from)
		_swing(s, fore, s.get_bone_global_pose(hand).origin - s.get_bone_global_pose(fore).origin, from + way * d - elbow)
		# Palm down over the bar, the thumb's side towards him.
		var x: Transform3D = s.get_bone_global_pose(hand)
		var tip: Vector3 = s.get_bone_global_pose(s.find_bone(&"f_middle.01.R")).origin - x.origin
		var wide: Vector3 = s.get_bone_global_pose(s.find_bone(&"f_index.01.R")).origin - s.get_bone_global_pose(s.find_bone(&"f_ring.01.R")).origin
		var left: Vector3 = (into.basis * Vector3(-1, 0, 0)).normalized()
		x.basis = _frame(into.basis * Vector3(0, -0.12, -1.0), left) * _frame(tip, wide).inverse() * x.basis
		s.set_bone_global_pose(hand, x)
		for f: String in ["index", "middle", "ring"]:
			for k in 3:
				var i: int = s.find_bone("f_%s.0%d.R" % [f, k + 1])
				var q: Transform3D = s.get_bone_global_pose(i)
				q.basis = Basis(left, 0.62) * q.basis
				s.set_bone_global_pose(i, q)

	func _swing(s: Skeleton3D, i: int, now: Vector3, to: Vector3) -> void:
		var x: Transform3D = s.get_bone_global_pose(i)
		x.basis = Basis(Quaternion(now.normalized(), to.normalized())) * x.basis
		s.set_bone_global_pose(i, x)

	func _frame(way: Vector3, wide: Vector3) -> Basis:
		var z: Vector3 = way.normalized()
		var w: Vector3 = wide.slide(z).normalized()
		return Basis(w, z.cross(w), z)


## Him, stood at the front of it and holding on.
static func board(sled_: Node3D, him: Gen) -> void:
	sled_.add_child(him)
	var look: Dictionary = ((load("res://origin/origin_encounter.gd") as Script).get(&"LOOKS")[2] as Dictionary).duplicate()
	look["eye"] = 1.3 # it is dark in there: any brighter and his whole face is a glare
	him.build(look)
	him.position = Vector3(0, 0.35, -1.06)
	him.rotation.y = PI
	him.bend.turn = {&"spine1": Vector3(0.12, -0.08, 0), &"neck": Vector3(-0.09, 0.08, 0)}
	var g := Grip.new()
	g.on = sled_
	him.skel.add_child(g)


# ---------------------------------------------------------------- the ride
func go(player: Node3D, we: WorldEnvironment) -> void:
	_player = player
	_we = we
	_was = we.environment
	_build_tunnel()
	_talk = Talk.new()
	add_child(_talk)
	_film = Film.new()
	add_child(_film)
	_film.begin(player)
	we.environment = _air()
	_play("ride_tunnel", -2.5)
	# As long as they have things to say to each other.
	var answer: float = maxf(6.0, 1.0 + _len(&"radio_city") + 0.4)
	var fake: float = answer + _len(&"unit07_orb_city") + 0.8
	var asks: float = fake + _len(&"radio_city2") + 0.6
	_shut = asks - 0.8
	var hers: float = asks + _len(&"unit07_ride_face") + 0.6
	_day = hers + _len(&"radio_nora") + 2.4
	var again: float = 11.6
	while again < _day - 1.0:
		get_tree().create_timer(again, false).timeout.connect(func() -> void:
			if not _done:
				_play("ride_tunnel", -3.5, 6.4))
		again += 5.2
	_beats = [
		# Behind his shoulder, facing the way he got on, and the camera never crosses to the other side of that.
		[0.0, func() -> void: _film.cut(Vector3(1.25, 2.15, 3.4), Vector3(0.0, 1.55, -9.0), 60.0, answer - 0.6, Vector3(0.75, 1.95, 1.7), Vector3(0.0, 1.6, -9.0))],
		[1.0, func() -> void: _talk.say([&"radio_city"])],
		# Alongside: the wall going by behind him, right to left the whole time.
		[answer - 0.6, func() -> void: _film.cut(Vector3(2.5, 1.55, -0.2), Vector3(-0.2, 1.62, -1.5), 40.0, fake - answer, Vector3(2.35, 1.62, -0.9), Vector3(-0.2, 1.66, -1.7))],
		[answer, func() -> void: _talk.say([&"unit07_orb_city"])],
		[fake - 0.4, func() -> void:
			_film.cut(Vector3(-0.62, 1.95, 0.75), Vector3(0.15, 1.80, -12.0), 46.0, 0.55 * (asks - fake) + 0.4, Vector3(-0.5, 1.92, 0.35))
			_talk.say([&"radio_city2"], 0.4)],
		# Him, being told that there are two of him.
		[fake + 0.55 * (asks - fake), func() -> void: _film.cut(Vector3(0.55, 1.75, -3.05), Vector3(0.0, 1.86, -1.1), 34.0, hers - fake, Vector3(0.48, 1.82, -2.85))],
		[asks, func() -> void: _talk.say([&"unit07_ride_face"], 0.1)],
		# And somebody up there who has got somewhere.
		[hers, func() -> void:
			_film.cut(Vector3(2.5, 1.55, -0.2), Vector3(-0.2, 1.62, -1.5), 40.0, _day - hers, Vector3(2.35, 1.62, -0.9), Vector3(-0.2, 1.66, -1.7))
			_talk.say([&"radio_nora"])],
		[_day - 2.7, func() -> void:
			_end.visible = true
			_film.cut(Vector3(0.75, 2.25, 3.1), Vector3(0.0, 1.75, -14.0), 58.0, 3.2, Vector3(0.35, 2.1, 1.5))],
		[_day, _out],
	]
	# The first of them now, or there is one frame from nowhere.
	(_beats.pop_front()[1] as Callable).call()


func _len(line: StringName) -> float:
	var f: String = "res://audio/voice/%s.wav" % line
	return (load(f) as AudioStream).get_length() if ResourceLoader.exists(f) else 3.0


func _air() -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.004, 0.005, 0.008)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.45, 0.55, 0.75)
	e.ambient_light_energy = 1.7
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.2
	e.glow_enabled = true
	e.glow_intensity = 0.28
	e.glow_hdr_threshold = 1.1
	e.fog_enabled = true
	e.fog_light_color = Color(0.075, 0.050, 0.040)
	e.fog_density = 0.007
	Look.dress(e, &"station")
	return e


func _build_tunnel() -> void:
	var tube := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 4.6
	c.bottom_radius = 4.6
	c.height = LONG
	c.radial_segments = 28
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	tube.mesh = c
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = TUNNEL
	tube.material_override = _mat
	tube.rotation.x = PI * 0.5
	tube.position = Vector3(0, 2.0, 0)
	add_child(tube)
	for x: float in [-1.22, 1.22]:
		_box(self, Vector3(0.16, 0.10, LONG), Vector3(x, -0.05, 0), _steel(Color(0.3, 0.3, 0.31), 0.3))
	_sled = sled()
	add_child(_sled)
	_seven = Gen.new()
	board(_sled, _seven)
	_seven.give_voice()
	_lamp = OmniLight3D.new()
	_lamp.light_color = WARM
	_lamp.omni_range = 12.0
	add_child(_lamp)
	var glow := OmniLight3D.new()
	glow.light_color = RED
	glow.light_energy = 1.6
	glow.omni_range = 4.5
	glow.position = Vector3(0, 0.5, -3.0)
	_sled.add_child(glow)
	_sparks = GPUParticles3D.new()
	_sparks.amount = 46
	_sparks.lifetime = 0.5
	_sparks.visibility_aabb = AABB(Vector3(-3, -1, -4), Vector3(6, 4, 22))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.25, 0.02, 2.2)
	pm.direction = Vector3(0, 0.22, 1)
	pm.spread = 9.0
	pm.initial_velocity_min = 16.0
	pm.initial_velocity_max = 30.0
	pm.gravity = Vector3(0, -7, 0)
	_sparks.process_material = pm
	var q := BoxMesh.new()
	q.size = Vector3(0.012, 0.012, 0.42)
	q.material = _steel(Color(1.0, 0.55, 0.2), 0.5, 7.0)
	_sparks.draw_pass_1 = q
	add_child(_sparks)
	_end = MeshInstance3D.new()
	var d := QuadMesh.new()
	d.size = Vector2(9.2, 9.2)
	_end.mesh = d
	_end_mat = StandardMaterial3D.new()
	_end_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_end_mat.disable_fog = true
	_end_mat.albedo_color = Color(2.2, 2.4, 2.7)
	_end.material_override = _end_mat
	_end.visible = false
	add_child(_end)


func _process(delta: float) -> void:
	if _film == null or _done:
		return
	_t += delta
	while not _beats.is_empty() and _t >= float(_beats[0][0]):
		(_beats.pop_front()[1] as Callable).call()
	if _done:
		return
	if _film.skipped:
		_out()
		return
	_speed = lerpf(26.0, 74.0, smoothstep(0.0, 9.0, _t))
	_along += _speed * delta
	_mat.set_shader_parameter(&"along", _along)
	# The real lamp keeps up with whichever ring is going over him.
	var phase: float = fposmod(_along, GAP)
	_lamp.position = Vector3(0.6, 4.6, phase - GAP * 0.5)
	_lamp.light_energy = 2.6 + 17.0 * exp(-pow(_lamp.position.z / 3.2, 2.0))
	# Halfway, the wall stops being a wall.
	_mat.set_shader_parameter(&"open", smoothstep(5.2, 5.6, _t) * (1.0 - smoothstep(_shut, _shut + 0.6, _t)))
	_sled.position = Vector3(sin(_t * 1.7) * 0.03, 0.012 * sin(_t * 37.0) + 0.02 * sin(_t * 5.3), 0)
	_sled.rotation = Vector3(0, 0, 0.012 * sin(_t * 1.3))
	_film.shake = maxf(_film.shake, 0.22)
	# Daylight, a long way off and then all at once.
	var left: float = maxf(_day - _t, 0.0) * 62.0
	_end.position = Vector3(0, 2.0, -maxf(left, 4.0))
	_end.scale = Vector3.ONE * (1.0 if left < 122.0 else 122.0 / left)
	if left > 122.0:
		_end.position.z = -122.0
	if _end.visible:
		_we.environment.ambient_light_energy = lerpf(1.7, 3.2, smoothstep(150.0, 0.0, left))


func _out() -> void:
	if _done:
		return
	_done = true
	_talk.hush()
	arrived.emit()


## Once it is all white: hand everything back.
func leave() -> void:
	if _film.on:
		_film.finish(Vector3(0, 2, -20))
	if _we.environment != null and _we.environment != _was:
		_we.environment = _was
	queue_free()


func _play(n: String, db: float, from: float = 0.0) -> void:
	var a := AudioStreamPlayer.new()
	a.stream = load("res://audio/sfx/%s.wav" % n)
	a.volume_db = db
	a.bus = &"SFX"
	add_child(a)
	a.play(from)
