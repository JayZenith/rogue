extends Node3D
## The last sled out of the station. The others have gone on ahead, one of them
## to a cradle. A quarter of a minute in a tunnel with nothing to shoot, and
## Maya on the radio. Then daylight.
## The tunnel is what moves; the sled stays where it is.

signal arrived()

const Room = preload("res://effects_shared/room.gd")
const Film = preload("res://city/swarm_film.gd")
const Talk = preload("res://audio/talk.gd")
const Gen = preload("res://origin/gen_body.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const Look = preload("res://effects_shared/look.gd")
const RED := Color(1.0, 0.10, 0.04)
const WARM := Color(1.0, 0.66, 0.34)
const LONG: float = 260.0
const GAP: float = 13.0 ## between one ring of lamps and the next
const DAY: float = 18.4 ## when it runs out of tunnel

const TUNNEL: String = """
shader_type spatial;
render_mode cull_front, shadows_disabled;
uniform float along = 0.0;
uniform float blur = 0.0; // how far things smear at this speed
varying vec3 lp;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() { lp = VERTEX; }
void fragment() {
	float z = lp.y - along; // +y of the tube is behind him: the walls go back past him
	float a = atan(lp.x, lp.z) / 6.2832 + 0.5;
	vec2 cell = floor(vec2(a * 18.0, z / 3.25));
	vec2 f = fract(vec2(a * 18.0, z / 3.25));
	float sx = 1.0 - smoothstep(0.0, 0.05, min(f.x, 1.0 - f.x));
	float sz = 1.0 - smoothstep(0.0, 0.05 + 0.12 * blur, min(f.y, 1.0 - f.y) * 1.6);
	float seam = max(sx, sz * (1.0 - 0.65 * blur));
	float rib = 1.0 - smoothstep(0.30, 0.36, abs(mod(z, 13.0) - 6.5));
	float t = h(cell);
	ALBEDO = vec3(0.070, 0.076, 0.088) * (0.55 + 0.7 * t) * (1.0 - 0.75 * seam) + rib * 0.02;
	// Damp running down from the crown, and soot along the way.
	float damp = h(vec2(floor(a * 90.0), floor(z / 13.0)));
	ALBEDO *= 0.72 + 0.5 * damp;
	ROUGHNESS = 0.32 + 0.4 * t - 0.12 * damp;
	METALLIC = 0.55;
	// Cable and pipe along both walls at shoulder height, clipped up every few metres.
	float cb = 0.0; float ch = 0.0;
	for (int i = 0; i < 4; i++) {
		float q = (abs(a - 0.5) - 0.215 - 0.0125 * float(i)) / (i == 1 ? 0.0055 : 0.0035);
		float on = step(abs(q), 1.0);
		cb = max(cb, on);
		ch = max(ch, on * smoothstep(1.0, -0.2, abs(q + 0.35)));
	}
	ALBEDO = mix(ALBEDO, vec3(0.03, 0.031, 0.035) + vec3(0.10, 0.095, 0.09) * ch, cb);
	float clip = step(abs(abs(a - 0.5) - 0.234), 0.030) * (1.0 - smoothstep(0.03, 0.05 + 0.2 * blur, abs(fract(z / 3.25 + 0.5) - 0.5) * 3.25 - 0.05));
	ALBEDO = mix(ALBEDO, vec3(0.16, 0.155, 0.15), clip * (1.0 - 0.6 * blur));
	// A ring of lamps on every rib, most of them out, and three red lines.
	float n = floor(z / 13.0);
	float lit = step(0.30, h(vec2(n, floor(a * 18.0))));
	float wide = 0.33 + 0.75 * blur;
	float lamp = (1.0 - smoothstep(wide * 0.55, wide, abs(mod(z, 13.0) - 6.5))) * mix(1.0, 0.62, blur) * lit * step(0.32, f.x) * step(f.x, 0.68) * step(0.18, abs(a - 0.5));
	float road = exp(-pow((abs(fract(a * 3.0 + 0.5) - 0.5)) * 90.0, 2.0)) * (0.55 + 0.45 * sin(z * 0.35 + TIME * 3.0));
	float near = exp(-pow(abs(mod(z, 13.0) - 6.5) / 2.4, 1.4)) * step(0.18, abs(a - 0.5));
	EMISSION = vec3(1.0, 0.60, 0.28) * near * (0.055 + 0.070 * t + 0.10 * ch) * (1.0 - 0.8 * seam) + vec3(1.0, 0.66, 0.34) * lamp * 5.0 + vec3(1.0, 0.07, 0.03) * road * 2.2;
}
"""

## What the rails are bolted to.
const BED: String = """
shader_type spatial;
render_mode shadows_disabled;
uniform float along = 0.0;
uniform float blur = 0.0;
varying vec3 lp;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() { lp = VERTEX; }
void fragment() {
	float z = lp.z - along;
	float px = fwidth(lp.z);
	float s = abs(fract(z / 0.72) - 0.5) * 0.72;
	float tie = (1.0 - smoothstep(0.13, 0.15 + px, s)) * step(abs(lp.x), 1.65);
	tie = mix(tie, 0.38 * step(abs(lp.x), 1.65), max(smoothstep(0.1, 0.5, px), 0.75 * blur));
	float grit = mix(h(floor(vec2(lp.x, z) * 16.0)), 0.5, max(smoothstep(0.01, 0.06, px), blur));
	vec3 c = vec3(0.050, 0.050, 0.053) * (0.6 + 0.8 * grit);
	c = mix(c, vec3(0.17, 0.165, 0.16), tie);
	// A wet drain down either side.
	float wet = smoothstep(0.35, 0.15, abs(abs(lp.x) - 2.7));
	c = mix(c, vec3(0.015), wet);
	ALBEDO = c;
	ROUGHNESS = mix(0.75, 0.08, wet);
	METALLIC = 0.1;
	float near = exp(-pow(abs(mod(z, 13.0) - 6.5) / (2.4 + 2.0 * blur), 1.4));
	EMISSION = vec3(1.0, 0.60, 0.28) * near * (c * 0.55 + 0.05 * wet) 
		+ vec3(1.0, 0.07, 0.03) * (exp(-pow((abs(lp.x) - 3.2) * 16.0, 2.0)) * 2.4 + 0.10 * exp(-abs(abs(lp.x) - 3.2) * 2.2)) * (0.6 + 0.4 * sin(z * 0.35 + TIME * 3.0));
}
"""

var _film: Film
var _talk: Talk
var _seven: Gen
var _sled: Node3D
var _mat: ShaderMaterial
var _bed: ShaderMaterial
var _lamp: OmniLight3D
var _sparks: GPUParticles3D
var _end: MeshInstance3D
var _end_mat: StandardMaterial3D
var _along: float = 0.0
var _speed: float = 26.0
var _t: float = 0.0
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
	elif rough < 0.9:
		Room.wear(m, 0.8)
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
	_play("ride_tunnel", 0.0)
	get_tree().create_timer(11.6).timeout.connect(func() -> void:
		if not _done:
			_play("ride_tunnel", -1.0, 6.4))
	_beats = [
		# Behind his shoulder, facing the way he got on, and the camera never crosses to the other side of that.
		[0.0, func() -> void: _film.cut(Vector3(1.25, 2.15, 3.4), Vector3(0.0, 1.55, -9.0), 60.0, 5.6, Vector3(0.75, 1.95, 1.7), Vector3(0.0, 1.6, -9.0))],
		[1.0, func() -> void: _talk.say([&"radio_city"])],
		# Alongside: the wall going by behind him, right to left the whole time.
		[5.6, func() -> void: _film.cut(Vector3(2.5, 1.55, -0.2), Vector3(-0.2, 1.62, -1.5), 40.0, 4.4, Vector3(2.35, 1.62, -0.9), Vector3(-0.2, 1.66, -1.7))],
		[6.4, func() -> void: _talk.say([&"unit07_orb_city"])],
		# From out over the nose, looking back at his face and the way he came. Same side.
		[8.1, func() -> void: _film.cut(Vector3(1.55, 1.42, -4.0), Vector3(-0.05, 1.62, -0.8), 44.0, 2.0, Vector3(1.35, 1.46, -3.5), Vector3(-0.05, 1.66, -0.8))],
		[10.0, func() -> void:
			_film.cut(Vector3(-0.62, 1.95, 0.75), Vector3(0.15, 1.80, -12.0), 46.0, 4.6, Vector3(-0.5, 1.92, 0.35))
			_talk.say([&"radio_city2"])],
		[14.0, func() -> void: _talk.say([&"unit07_ride_face"], 0.1)],
		[14.6, func() -> void:
			_end.visible = true
			_film.cut(Vector3(0.75, 2.25, 3.1), Vector3(0.0, 1.75, -14.0), 58.0, 4.2, Vector3(0.35, 2.1, 1.5))],
		[DAY, _out],
	]


func _air() -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.004, 0.005, 0.008)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.45, 0.55, 0.75)
	e.ambient_light_energy = 1.05
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.2
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_hdr_threshold = 1.1
	e.fog_enabled = true
	e.fog_light_color = Color(0.030, 0.022, 0.020)
	e.fog_density = 0.012
	Look.dress(e, &"station")
	# The sled's own lamp ahead, the tunnel's strip lights going over.
	Room.light(e, [[Vector3(0, 1, -0.2), Vector2(0.14, 1.8), Color(1.0, 0.72, 0.48), 4.5], [Vector3(-1, 0.25, 0), Vector2(1.8, 0.09), Color(1.0, 0.62, 0.36), 3.2],
		[Vector3(1, 0.25, 0), Vector2(1.8, 0.09), Color(1.0, 0.62, 0.36), 3.2], [Vector3(0, -0.8, -0.6), Vector2(0.9, 0.05), Color(1.0, 0.16, 0.08), 3.0]], 0.8)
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
	var bed := MeshInstance3D.new()
	var flat := PlaneMesh.new()
	flat.size = Vector2(8.0, LONG)
	bed.mesh = flat
	_bed = ShaderMaterial.new()
	_bed.shader = Shader.new()
	_bed.shader.code = BED
	bed.material_override = _bed
	bed.position.y = -0.12
	add_child(bed)
	for x: float in [-1.22, 1.22]:
		_box(self, Vector3(0.16, 0.10, LONG), Vector3(x, -0.05, 0), _steel(Color(0.3, 0.3, 0.31), 0.3))
	_sled = sled()
	add_child(_sled)
	_seven = Gen.new()
	_sled.add_child(_seven)
	_seven.build((load("res://origin/origin_encounter.gd") as Script).get(&"LOOKS")[2])
	_seven.give_voice()
	_seven.position = Vector3(0, 0.35, -0.85)
	_seven.rotation.y = PI
	# Weight forward, one hand on the rail.
	_seven.bend.turn = {&"spine1": Vector3(0.16, 0.10, 0), &"neck": Vector3(-0.12, -0.10, 0), &"upper_arm.L": Vector3(-0.55, 0, 0.05), &"forearm.L": Vector3(-0.35, 0, 0)}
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
	var smear: float = clampf((_speed - 20.0) / 54.0, 0.0, 1.0)
	for m: ShaderMaterial in [_mat, _bed]:
		m.set_shader_parameter(&"along", _along)
		m.set_shader_parameter(&"blur", smear)
	# The real lamp keeps up with whichever ring is going over him.
	var phase: float = fposmod(_along, GAP)
	_lamp.position = Vector3(0.6, 4.6, phase - GAP * 0.5)
	_lamp.light_energy = 3.2 + 14.0 * exp(-pow(_lamp.position.z / 3.2, 2.0))
	_sled.position = Vector3(sin(_t * 1.7) * 0.03, 0.012 * sin(_t * 37.0) + 0.02 * sin(_t * 5.3), 0)
	_sled.rotation = Vector3(0, 0, 0.012 * sin(_t * 1.3))
	# Daylight, a long way off and then all at once.
	var left: float = maxf(DAY - _t, 0.0) * 62.0
	_end.position = Vector3(0, 2.0, -maxf(left, 4.0))
	_end.scale = Vector3.ONE * (1.0 if left < 122.0 else 122.0 / left)
	if left > 122.0:
		_end.position.z = -122.0
	if _end.visible:
		_we.environment.ambient_light_energy = lerpf(1.05, 2.8, smoothstep(150.0, 0.0, left))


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
