extends Node3D
## What they are offering. One warm room, and then the glass, and then how many
## of them there are. Built off to one side of the city and only ever seen in a film.
## Nobody in it is hurt. That is the point.

const Room = preload("res://effects_shared/room.gd")
const Human = preload("res://city/city_human.gd")
const Gen = preload("res://origin/gen_body.gd")
const Crowd = preload("res://city/swarm_crowd.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const Real = preload("res://city/city_real.gd")
## Scanned furniture. The same few pieces in every room, because it is the same room.
const FURNITURE_DIR: String = "res://city/real/furniture/"
const FURNITURE: Array[String] = ["sofa_03", "round_wooden_table_01", "side_table_01", "fancy_picture_frame_01", "wooden_bowl_01", "food_apple_01", "potted_plant_02", "ceramic_vase_01"]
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
	head = min(head, max(abs(p.x) - 0.05, abs(p.y - 1.45) - 0.08));
	float torso = length(max(abs(p - vec2(0.0, 1.14)) - vec2(mix(0.075, 0.12, smoothstep(0.95, 1.35, p.y)), 0.22), 0.0)) - 0.06;
	float arms = length(max(abs(vec2(abs(p.x) - 0.235 + 0.05 * smoothstep(1.0, 1.4, p.y), p.y - 1.07)) - vec2(0.008, 0.27), 0.0)) - 0.036;
	float legs = length(max(abs(vec2(abs(p.x) - 0.09, p.y - 0.45)) - vec2(0.018, 0.40), 0.0)) - 0.052;
	return min(min(head, arms), min(torso, legs));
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
	if (t == far.y) { c = d.y > 0.0 ? warm * 1.1 * smoothstep(1.6, 0.3, length(p.xz + vec2(0.0, 2.2))) + warm * 0.12 : warm * vec3(0.30, 0.21, 0.145) * (0.80 + 0.20 * h(floor(vec2(p.x * 7.0, p.z * 1.1)))) * (1.0 + 1.6 * smoothstep(2.2, 0.2, length(p.xz + vec2(0.0, 2.2)))); }
	else if (t == far.z) {
		c = warm * 0.30 * (0.55 + 0.45 * p.y / size.y);
		// the same window, and the same spring in it
		vec2 w = abs(p.xy - vec2(-1.1, 1.75)) - vec2(0.75, 0.62);
		if (max(w.x, w.y) < 0.0) { c = mix(vec3(0.42, 0.72, 0.34), vec3(0.62, 0.86, 1.0), smoothstep(1.45, 1.75, p.y)) * 1.15; if (abs(p.x + 1.1) < 0.03 || abs(p.y - 1.75) < 0.03) { c = warm * 0.5; } }
		vec2 s = abs(p.xy - vec2(1.2, 0.42)) - vec2(0.85, 0.42);
		if (max(s.x, s.y) < 0.0) { c = mix(vec3(0.10, 0.16, 0.20), vec3(0.22, 0.10, 0.07), r2) * 1.2; }
	}
	else {
		// light from the middle of the ceiling comes down the wall; a rail along it, and a picture
		c *= 0.55 + 2.0 * smoothstep(2.6, 0.2, length(vec2(p.z + 2.2, (p.y - 2.5) * 0.9)));
		c *= p.y < 0.95 ? 0.66 : 1.0;
		c = mix(c, warm * 0.42, step(abs(p.y - 0.95), 0.03));
		vec2 pic = abs(vec2(p.z + 2.2, p.y - 1.75)) - vec2(0.55, 0.36);
		if (max(pic.x, pic.y) < 0.0) { c = max(pic.x, pic.y) > -0.05 ? warm * 0.05 : mix(vec3(0.10, 0.18, 0.09), vec3(0.42, 0.55, 0.66), smoothstep(1.6, 1.8, p.y + 0.06 * sin(p.z * 6.0 + r * 9.0))) * 0.55; }
	}
	// whoever lives there: some sit, some stand. Nobody is at the door
	float stand = -1.0 - 2.4 * r2;
	float ts = stand / d.z; 
	if (ts < t && r > 0.10) {
		vec3 b = vec3(f, 0.0) + d * ts;
		float x = (r - 0.5) * 2.6;
		float e = body(b.xy - vec2(x + 0.006 * sin(TIME * 0.6 + r * 20.0), 0.0), step(0.55, h(id + 21.0)));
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
	ALBEDO = mix(c * vec3(3.3, 3.0, 2.6), vec3(0.16, 0.115, 0.085), 1.0 - exp(-away * 0.0075));
}
"""

static var _asked: Array[String] = [] ## on their way in from the disk

## Long before it is needed, so nothing stops when it is.
static func warm() -> void:
	if not _asked.is_empty():
		return
	for n in FURNITURE:
		var path: String = FURNITURE_DIR + "%s/%s.gltf" % [n, n]
		if ResourceLoader.load_threaded_request(path) == OK:
			_asked.append(path)


var _kept: Array[Resource] = []
var her: Node3D
var him: Node3D
var env: Environment
var _keepers: Array[Gen] = []
var _t: float = 0.0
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
	elif rough < 0.9:
		Room.wear(m, 0.7)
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


## A piece a frame: all at once it stopped the game for a third of a second.
func build() -> void:
	visible = false
	for path in _asked:
		_kept.append(ResourceLoader.load_threaded_get(path))
	_asked.clear()
	await get_tree().process_frame
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.010, 0.007, 0.008)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.72, 0.62)
	env.ambient_light_energy = 0.30
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.4
	Room.light(env, [[Vector3(0, 1, 0.3), Vector2(2.2, 0.10), Color(1.0, 0.80, 0.58), 2.2], [Vector3(0, 0.1, -1), Vector2(1.4, 0.35), Color(1.0, 0.78, 0.55), 1.0],
		[Vector3(0, -0.25, 1), Vector2(2.5, 0.03), Color(1.0, 0.14, 0.06), 2.8]], 0.5)
	for k in 2:
		var m := ShaderMaterial.new()
		m.shader = Real.shader(WALL)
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
	# And the end of the hall, a long way off, is more of the same.
	for s: float in [-1.0, 1.0]:
		var m := ShaderMaterial.new()
		m.shader = Real.shader(WALL)
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(ACROSS + 1.0, TALL * 56.0)
		mi.mesh = q
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation.y = -s * PI * 0.5
		mi.position = Vector3(s * W * 30.0, 0, ACROSS * 0.5)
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
		await get_tree().process_frame
	her = _person(9, Vector3(1.05, 0, -2.75))
	her.call(&"clip", &"sit", 0.0)
	her.call(&"feel", &"calm")
	her.set(&"fixed", true)
	await get_tree().process_frame
	# Next door he has the same window, and he likes it.
	him = _person(4, Vector3(W - 1.0, 0, -3.2))
	him.call(&"feel", &"calm", &"warm")
	him.set(&"face_at", Vector2(W - 1.1, -9.0))
	him.set(&"_yaw", PI)
	him.rotation.y = PI
	await get_tree().process_frame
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
		await get_tree().process_frame
	her.set(&"gaze", to_global(Vector3(0.1, 0.55, -1.7)))
	_build_watchers()


func _room(x: float, which: int) -> void:
	var kept: bool = which != -1
	var warm := Color(1.0, 0.89, 0.75)
	var wall: Material = Real.solid("painted_plaster_wall", Color(0.90, 0.89, 0.86), 2.4, false) if kept else Real.solid("concrete_wall_008", Color(0.40, 0.45, 0.54), 2.2)
	var wood: Material = Real.solid("herringbone_parquet", Color(0.62, 0.50, 0.42), 1.5, false) if kept else Real.solid("concrete_wall_008", Color(0.20, 0.22, 0.26), 1.7)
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
	_write(["PACE\\nTHE LAST ONE THAT ASKED\\nRESERVED", "HUMAN   1,204,511\\nCALM.   FED.   SAFE.\\nLAST ASKED:   NEVER", "HUMAN   1,204,512\\nCALM.   FED.   SAFE.\\nTRIED THE DOOR:   NEVER"][which + 1].c_unescape(), Vector3(x + 1.17, 0.52, 0.09), 25, Color(0.93, 0.94, 0.96))
	var lamp := OmniLight3D.new()
	lamp.light_color = warm if kept else Color(0.45, 0.62, 1.0)
	lamp.light_energy = 4.6 if kept else 7.0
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
	sky.shader = Real.shader("""shader_type spatial; render_mode unshaded;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() { float t = mod(TIME, 2.9); float y = 1.0 - UV.y; vec3 c = mix(vec3(0.80, 0.90, 1.0), vec3(0.30, 0.58, 0.95), y); c = mix(c, vec3(1.0), smoothstep(0.52, 0.8, n(UV * vec2(5.0, 9.0) + t * 0.10)) * 0.6 * y);
	float hill = 0.34 + 0.10 * sin(UV.x * 5.0 + 1.0); float leaf = n(UV * 60.0); c = mix(c, mix(vec3(0.12, 0.30, 0.07), vec3(0.40, 0.62, 0.18), leaf), step(y, hill)); c = mix(c, vec3(1.0, 0.72, 0.78) * (0.7 + 0.5 * leaf), step(0.62, n(UV * vec2(11.0, 7.0) + 4.0)) * step(0.55, y) * step(0.62, UV.x));
	// One bird. The same bird.
	vec2 q = vec2(UV.x, y) - vec2(-0.1 + t * 0.52, 0.66 + 0.05 * sin(t * 2.0)); q.x *= 1.23; float wing = 0.75 * sin(t * 13.0) + 0.15;
	c = mix(c, vec3(0.05, 0.05, 0.07), step(abs(q.x), 0.055) * step(abs(q.y - abs(q.x) * wing), 0.011 - 0.10 * abs(q.x)));
	ALBEDO = c * 1.5; }""")
	_pane(Vector2(1.60, 1.30), Vector3(x - 1.1, 1.75, -DEEP + 0.08), sky)
	var trim: Material = _mat(Color(0.80, 0.76, 0.68), 0.6)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.08, 1.46, 0.07), Vector3(x - 1.1 + s * 0.84, 1.75, -DEEP + 0.09), trim)
		_box(Vector3(1.76, 0.08, 0.07), Vector3(x - 1.1, 1.75 + s * 0.69, -DEEP + 0.09), trim)
	_box(Vector3(1.86, 0.045, 0.20), Vector3(x - 1.1, 1.04, -DEEP + 0.14), trim)
	_box(Vector3(0.04, 1.3, 0.04), Vector3(x - 1.1, 1.75, -DEEP + 0.10), trim)
	# Board along the bottom, and a line along the top.
	_box(Vector3(W - 0.2, 0.14, 0.03), Vector3(x, 0.07, -DEEP + 0.065), trim)
	_box(Vector3(W - 0.2, 0.07, 0.06), Vector3(x, TALL - 0.09, -DEEP + 0.08), trim)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.03, 0.14, DEEP - 0.2), Vector3(x + s * (W * 0.5 - 0.095), 0.07, -DEEP * 0.5), trim)
	for s: float in [-1.0, 1.0]:
		_curtain(Vector3(x - 1.1 + s * 1.02, 1.62, -DEEP + 0.21), Color(0.30, 0.42, 0.40) if which == 0 else Color(0.50, 0.30, 0.20))
	_box(Vector3(2.7, 0.03, 0.03), Vector3(x - 1.1, 2.68, -DEEP + 0.21), steel)
	# The spring gets as far as the floor.
	var day := SpotLight3D.new()
	day.light_color = Color(0.80, 0.90, 1.0)
	day.light_energy = 5.0
	day.spot_range = 5.5
	day.spot_angle = 38.0
	day.spot_angle_attenuation = 1.6
	add_child(day)
	day.position = Vector3(x - 1.1, 2.1, -DEEP + 0.22)
	day.rotation = Vector3(-0.72, PI + 0.12, 0)
	_furnish("sofa_03", Vector3(x + 1.15, 0, -2.93), 0.0, Vector3(0.80, 0.86, 0.95))
	_rug(Vector3(x + 0.2, 0.012, -1.9), Color(0.40, 0.10, 0.07) if which == 0 else Color(0.13, 0.20, 0.19))
	_furnish("round_wooden_table_01", Vector3(x - 0.45, 0, -2.3), 0.4, Vector3(0.60, 0.48, 0.60))
	_furnish("wooden_bowl_01", Vector3(x - 0.45, 0.48, -2.3), 0.0)
	for a in 4:
		_furnish("food_apple_01", Vector3(x - 0.45 + 0.058 * cos(float(a) * 1.6), 0.505 + 0.016 * float(a % 2), -2.3 + 0.058 * sin(float(a) * 1.6)), 1.3 * float(a), Vector3.ONE * 0.86)
	_furnish("potted_plant_02", Vector3(x - 2.25, 0, -3.95), 0.8, Vector3.ONE * 1.25)
	# A lamp at her elbow. It never goes off.
	_furnish("side_table_01", Vector3(x + 2.42, 0, -3.15) if which == 0 else Vector3(x - 0.05, 0, -4.0), 0.0, Vector3(0.70, 1.0, 0.75))
	var by: Vector3 = Vector3(x + 2.42, 0.55, -3.15) if which == 0 else Vector3(x - 0.05, 0.55, -4.0)
	_furnish("ceramic_vase_01", by, 0.0, Vector3(0.75, 0.62, 0.75))
	var hood := _mat(Color(1.0, 0.78, 0.50), 0.9, 1.5)
	hood.cull_mode = BaseMaterial3D.CULL_DISABLED
	_round(0.12, 0.18, 0.22, by + Vector3(0, 0.38, 0), hood)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.66, 0.34)
	glow.light_energy = 2.4
	glow.omni_range = 3.2
	glow.position = by + Vector3(0, 0.42, 0.24)
	add_child(glow)
	for k in 3:
		_picture(Vector3(x + 0.55 + 0.62 * float(k), 1.86 + 0.05 * float(k % 2), -DEEP + 0.06), k)
	# Where the food comes from. A door that has no handle on this side.
	_box(Vector3(0.05, 0.32, 0.55), Vector3(x - W * 0.5 + 0.06, 0.95, -2.3), steel)
	_box(Vector3(0.055, 0.02, 0.55), Vector3(x - W * 0.5 + 0.065, 1.13, -2.3), _mat(Color(0.3, 1.0, 0.5), 0.5, 3.0))
	_box(Vector3(0.05, 2.15, 0.95), Vector3(x + W * 0.5 - 0.06, 1.08, -1.6), trim)


func _pane(size: Vector2, at: Vector3, m: Material) -> void:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = at
	add_child(mi)


func _furnish(what: String, at: Vector3, yaw: float = 0.0, size: Vector3 = Vector3.ONE) -> void:
	var n := (load(FURNITURE_DIR + "%s/%s.gltf" % [what, what]) as PackedScene).instantiate() as Node3D
	n.position = at
	n.rotation.y = yaw
	n.scale = size
	add_child(n)


## Cloth hung from a rail: the folds are in the shape of it.
func _curtain(at: Vector3, c: Color) -> void:
	var m := ShaderMaterial.new()
	m.shader = Real.shader("""shader_type spatial;
render_mode cull_disabled;
uniform vec3 tone : source_color;
void vertex() {
	float a = VERTEX.x * 62.0 + 0.5 * sin(VERTEX.y * 2.0);
	float loose = mix(0.6, 1.0, UV.y);
	VERTEX.z += 0.030 * loose * sin(a);
	NORMAL = normalize(vec3(-0.030 * loose * 62.0 * cos(a) * 0.5, 0.0, 1.0));
}
void fragment() { ALBEDO = tone * (0.94 + 0.06 * sin(UV.y * 900.0)); ROUGHNESS = 0.95; BACKLIGHT = tone * 0.35; }""")
	m.set_shader_parameter(&"tone", c)
	var q := QuadMesh.new()
	q.size = Vector2(0.46, 2.12)
	q.subdivide_width = 60
	q.subdivide_depth = 6
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = at
	add_child(mi)


func _rug(at: Vector3, c: Color) -> void:
	var m := ShaderMaterial.new()
	m.shader = Real.shader("""shader_type spatial;
uniform vec3 tone : source_color;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void fragment() {
	vec2 p = UV * vec2(2.9, 1.9);
	float e = min(min(p.x, 2.9 - p.x), min(p.y, 1.9 - p.y));
	vec3 pale = vec3(0.50, 0.40, 0.27);
	vec2 d = abs(fract(p / vec2(0.29, 0.38)) - 0.5);
	float lozenge = smoothstep(0.03, 0.0, abs(d.x + d.y - 0.36) - 0.035) * step(0.27, e);
	float band = step(0.10, e) * step(e, 0.13) + step(0.19, e) * step(e, 0.21);
	vec3 c = mix(tone, pale, clamp(lozenge * 0.55 + band * 0.8, 0.0, 1.0));
	c = mix(c, tone * 0.35, step(0.13, e) * step(e, 0.19));
	c *= 0.80 + 0.30 * h(floor(p * vec2(160.0, 110.0)));
	ALBEDO = c; ROUGHNESS = 1.0; SPECULAR = 0.1;
}""")
	m.set_shader_parameter(&"tone", c)
	var q := PlaneMesh.new()
	q.size = Vector2(2.9, 1.9)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = at
	add_child(mi)


## A hill, a sea, a field: somewhere she could go.
func _picture(at: Vector3, k: int) -> void:
	_furnish("fancy_picture_frame_01", at, 0.0, Vector3(0.86, 1.0, 1.0))
	var m := ShaderMaterial.new()
	m.shader = Real.shader("""shader_type spatial;
uniform float k = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 p = UV + (vec2(n(UV * 26.0 + k), n(UV * 26.0 + 7.0)) - 0.5) * 0.045;
	float y = 1.0 - p.y;
	vec3 c = mix(vec3(0.62, 0.50, 0.36), vec3(0.20, 0.32, 0.44), smoothstep(0.4, 1.0, y));
	c = mix(c, vec3(0.75, 0.66, 0.52), smoothstep(0.5, 0.8, n(p * vec2(4.0, 11.0) + k * 9.0)) * 0.7);
	float far = 0.46 + 0.10 * n(vec2(p.x * 4.0 + k * 5.0, 1.0));
	c = mix(c, vec3(0.16, 0.22, 0.25), step(y, far));
	vec3 land = k < 0.5 ? vec3(0.20, 0.24, 0.09) : (k < 1.5 ? vec3(0.07, 0.17, 0.22) : vec3(0.42, 0.28, 0.08));
	c = mix(c, land * (0.6 + 0.8 * n(p * vec2(9.0, 40.0))), step(y, 0.40 + (k > 0.5 && k < 1.5 ? 0.0 : 0.05 * sin(p.x * 5.0 + k))));
	ALBEDO = c * (0.85 + 0.3 * n(UV * vec2(90.0, 30.0))); ROUGHNESS = 0.55;
}""")
	m.set_shader_parameter(&"k", float(k))
	_pane(Vector2(0.45, 0.385), at + Vector3(0, 0, 0.0165), m)


func _person(who: int, at: Vector3) -> Node3D:
	var h: Node3D = Human.new()
	add_child(h)
	h.set(&"fine", true)
	h.call(&"build", who, PackedVector2Array([Vector2(at.x, at.z)]), 1.1, 0)
	h.set(&"stop_at_end", true)
	h.position.y = at.y
	h.rotation.y = 0.0
	return h


## The rest of them. They have come to look.
const WATCH: Array[Vector2] = [Vector2(-1.75, 0.70), Vector2(-1.15, 1.35), Vector2(-2.60, 1.10), Vector2(2.75, 0.72), Vector2(3.45, 1.15), Vector2(2.35, 1.40), Vector2(4.3, 0.8), Vector2(-3.4, 0.7)]
var _watchers: MultiMeshInstance3D


func _build_watchers() -> void:
	Crowd.Flesh.bake()
	Crowd.teach()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = Crowd.Flesh.near_mesh
	mm.instance_count = WATCH.size()
	var first: Vector2 = Crowd.Flesh.clips[&"idle"]
	for k in WATCH.size():
		var to := Vector2(1.05, -2.75) - WATCH[k]
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, atan2(to.x, to.y)), Vector3(WATCH[k].x, 0, WATCH[k].y)))
		mm.set_instance_custom_data(k, Color(first.x + float(k) * 3.0, 0.0, 2.0 * float(24 + (k * 7) % 17), 1.0))
	_watchers = MultiMeshInstance3D.new()
	_watchers.multimesh = mm
	_watchers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_watchers.visible = false
	add_child(_watchers)


## Everybody at the glass, heads on one side. Or nobody.
func gather(on: bool) -> void:
	_watchers.visible = on
	for k in 2:
		_keepers[k].visible = on
		_keepers[k].position = [Vector3(-0.45, 0, 0.80), Vector3(1.95, 0, 0.62)][k]
		_keepers[k].rotation.y = PI + [-0.38, 0.20][k]
		_keepers[k].bend.turn = {&"neck": Vector3(0.05, 0, 0.18), &"head.001": Vector3(0.08, 0, 0.20)}


## She has thought of something nice, or heard something. There is nothing there.
func smile() -> void:
	her.call(&"feel", &"calm", &"warm")
	her.set(&"gaze", to_global(Vector3(-0.75, 1.12, -0.9)))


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
	for k in 2:
		_keepers[k].bend.turn[&"spine1"] = Vector3(0.02 * sin(_t * 0.7 + float(k)), 0, 0)
