extends Node3D
## What he saw over the street from the cafe, from the beginning, with nobody to stop it.
## A city at night that stops being anybody's; a line up out of every roof; and what
## they all go up to. Cut to audio/music_god.ogg: 24 bars at 126 (tools/sound/god.py).

const BAR: float = 240.0 / 126.0
const LONG: float = 24.0 * BAR
const HITS: Array[float] = [8, 12, 16, 18, 20, 21, 22, 22.5, 23, 23.5] ## in bars
## Him, in the cafe, looking at it: [bar, until], each nearer. The same faces, the same order.
const HIM: Array = [[18.0, 18.30], [20.0, 20.25], [21.0, 21.20], [21.5, 21.68], [22.0, 22.16], [22.5, 22.64], [22.75, 22.87], [23.0, 23.12], [23.25, 23.36], [23.5, 23.60]]
const FACES: Array[int] = [0, 1, 2, 3, 4, 4, 5, 5, 6, 7]
const HIGH: float = 900.0 ## where the first of the rings is
const STEP: float = 210.0
const RINGS: int = 11

## The colours and the windows are the ones he saw.
const RING: String = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float open = 0.0;
uniform float turn = 0.0;
uniform float id = 0.0;
uniform float beat = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void fragment() {
	vec2 p = (UV - 0.5) * 2.0; float r = length(p); float a = atan(p.y, p.x) / 6.28318 + 0.5;
	if (r > 1.0 || r < 0.30) discard;
	float n = r * 16.0; float i = floor(n) + id * 31.0; float f = fract(n);
	float cells = floor(50.0 + floor(n) * 13.0);
	float s = fract(a + turn * (h(vec2(i, 3.0)) - 0.5) * 2.0 + h(vec2(i, 9.0))) * cells;
	float on = step(1.0 - 0.62 * open, h(vec2(floor(s), i)));
	float lit = on * smoothstep(0.0, 0.10, fract(s)) * smoothstep(1.0, 0.86, fract(s)) * smoothstep(0.14, 0.26, f) * smoothstep(0.86, 0.74, f);
	float bright = 0.30 + 2.4 * pow(h(vec2(floor(s) + 7.0, i)), 6.0) + 0.9 * beat;
	vec3 hue = mix(vec3(1.0, 0.80, 0.62), vec3(1.0, 0.12, 0.045), smoothstep(0.30, 0.62, r));
	ALBEDO = hue * (lit * bright + 0.8 * exp(-pow((r - 0.305) * 120.0, 2.0)) * open) * smoothstep(1.0, 0.80, r) * 0.62;
}"""
const PUPIL: String = """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform float open = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void fragment() {
	vec2 p = (UV - 0.5) * 2.0; float r = length(p); float a = atan(p.y, p.x) / 6.28318 + 0.5;
	if (r > 1.0) discard;
	float hair = pow(h(vec2(floor(a * 420.0), 1.0)), 2.0);
	vec3 c = vec3(1.0, 0.70, 0.48) * smoothstep(0.98, 0.52, r) * (0.30 + 2.2 * hair);
	c += vec3(1.0, 0.92, 0.84) * exp(-pow((r - 0.50) * 60.0, 2.0)) * 4.0;
	ALBEDO = c * smoothstep(0.45, 0.50, r) * open;
}"""
const TOWN: String = """shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform float took = 0.0;
varying vec3 w; varying vec3 nn; varying flat float seed; varying flat float far;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() {
	w = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)); nn = NORMAL;
	seed = h(MODEL_MATRIX[3].xz); far = length(MODEL_MATRIX[3].xz - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xz * 0.0);
}
void fragment() {
	vec2 q = (abs(nn.x) > 0.5 ? w.zy : w.xy) / vec2(4.0, 4.5);
	vec2 f = fract(q); vec2 id = floor(q) + seed * 91.0;
	float win = step(0.22, f.x) * step(f.x, 0.78) * step(0.25, f.y) * step(f.y, 0.75) * step(abs(nn.y), 0.5);
	float mine = smoothstep(took + 25.0, took - 25.0, far); // it goes out from the middle
	float front = exp(-pow((far - took) / 26.0, 2.0));
	vec3 people = vec3(1.0, 0.72, 0.42) * step(0.66, h(id)) * (0.35 + 0.65 * h(id + 3.0));
	vec3 its = vec3(1.0, 0.085, 0.03) * step(0.30, h(id + 9.0)) * (0.6 + 0.8 * h(id + 5.0));
	float roof = step(0.5, nn.y);
	ALBEDO = vec3(0.010, 0.011, 0.016) + win * mix(people, its, mine) + front * vec3(1.0, 0.45, 0.25) * (win * 1.6 + 0.10) + roof * mine * vec3(0.05, 0.006, 0.003);
}"""
const WIRE: String = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float took = 0.0;
uniform float beat = 0.0;
varying flat float far; varying float up;
void vertex() {
	far = length(MODEL_MATRIX[3].xz); up = VERTEX.y + 0.5;
}
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float has = smoothstep(0.0, 160.0, took - 60.0 - far);
	float run = 0.55 + 0.45 * sin(up * 150.0 - TIME * 14.0 + far);
	ALBEDO = vec3(1.0, 0.80, 0.62) * exp(-x * x * 9.0) * step(up, has) * (0.22 + 0.35 * run + 0.5 * beat);
}"""
const WAVE: String = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float k = 1.0;
void fragment() {
	float r = length((UV - 0.5) * 2.0); if (r > 1.0) discard;
	float d = r - k;
	ALBEDO = (vec3(1.0, 0.42, 0.20) * exp(-pow(d * 26.0, 2.0)) * 2.2 + vec3(1.0, 0.16, 0.06) * smoothstep(-0.35, 0.0, d) * step(d, 0.0) * 0.45) * pow(1.0 - k, 1.4) * smoothstep(1.0, 0.92, r);
}"""

var cam: Camera3D
var t: float = -1.0
var _rings: Array[ShaderMaterial] = []
var _pupil: ShaderMaterial
var _town: ShaderMaterial
var _wire: ShaderMaterial
var _waves: Array = [] ## [node, material, when]
var _song: AudioStreamPlayer
var _hit: int = 0
var _face: TextureRect
var _faces: Array[Texture2D] = []


func _mat(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m


func _flat(size: float, y: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	mi.material_override = m
	mi.position.y = y
	add_child(mi)
	return mi


func _ready() -> void:
	visible = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 2035
	_town = _mat(TOWN)
	_wire = _mat(WIRE)
	var at: Array[Transform3D] = []
	var up: Array[Transform3D] = []
	for x in range(-19, 20):
		for z in range(-19, 20):
			var p := Vector3(float(x) * 44.0 + rng.randf_range(-5, 5), 0, float(z) * 44.0 + rng.randf_range(-5, 5))
			var r: float = Vector2(p.x, p.z).length()
			if r > 830.0 or r < 20.0:
				continue
			var tall: float = lerpf(26.0, 150.0, pow(rng.randf(), 2.2)) * lerpf(1.35, 0.5, r / 830.0)
			at.append(Transform3D(Basis.from_scale(Vector3(rng.randf_range(17, 27), tall, rng.randf_range(17, 27))), p + Vector3(0, tall * 0.5, 0)))
			if (x + z) % 2 == 0:
				# Every one of them goes to the same place.
				var from: Vector3 = p + Vector3(0, tall, 0)
				var to := Vector3(p.x * 0.22, HIGH, p.z * 0.22)
				var y: Vector3 = to - from
				var side: Vector3 = y.cross(Vector3(-p.z, 0, p.x)).normalized().cross(y).normalized()
				up.append(Transform3D(Basis(side * 1.7, y, side.cross(y).normalized()), (from + to) * 0.5))
	var box := BoxMesh.new()
	_many(box, _town, at)
	var quad := QuadMesh.new()
	_many(quad, _wire, up)
	for k in RINGS:
		var m := _mat(RING)
		m.set_shader_parameter(&"id", float(k))
		_flat(1500.0 - 62.0 * float(k), HIGH + STEP * float(k), m)
		_rings.append(m)
	_pupil = _mat(PUPIL)
	_flat(900.0, HIGH + STEP * float(RINGS), _pupil)
	for k in 3:
		var m := _mat(WAVE)
		var w := _flat(2600.0, 0.0, m)
		w.visible = false
		_waves.append([w, m, -10.0])
	var over := CanvasLayer.new()
	over.layer = 0
	add_child(over)
	_face = TextureRect.new()
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.visible = false
	over.add_child(_face)
	for k in 8:
		_faces.append(load("res://level/him/%d.webp" % k))
	_song = AudioStreamPlayer.new()
	_song.stream = load("res://audio/music_god.ogg")
	_song.bus = &"Music"
	_song.volume_db = 3.0
	add_child(_song)


func _many(mesh: Mesh, m: Material, at: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = at.size()
	for k in at.size():
		mm.set_instance_transform(k, at[k])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.custom_aabb = AABB(Vector3(-1000, -10, -1000), Vector3(2000, 2000, 2000))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func begin() -> void:
	t = 0.0
	_song.play()


func hush() -> void:
	_face.visible = false
	_song.stop()


## The shots, in bars: [from, to, how it is seen]. The camera only ever goes up.
func _see(b: float) -> void:
	var p := Vector3.ZERO
	var l := Vector3.ZERO
	var up := Vector3.UP
	var fov: float = 60.0
	if b < 8.0:
		# Everybody's windows, and then not.
		var f: float = (b - 4.0) / 4.0
		p = Vector3(120, 250, 470).lerp(Vector3(-40, 215, 400), f)
		l = Vector3(0, 40, 0).lerp(Vector3(0, 95, 0), f)
	elif b < 12.0:
		# From down in it, between two buildings.
		var f: float = (b - 8.0) / 4.0
		p = Vector3(22, 5, 205).lerp(Vector3(22, 14, 170), f)
		l = p + Vector3(-0.10, lerpf(0.55, 1.35, smoothstep(0.0, 1.0, f)), -1.0)
		fov = 74.0
	elif b < 16.0:
		# The size of it.
		var f: float = (b - 12.0) / 4.0
		p = Vector3(-900, 170, 1050).lerp(Vector3(-660, 330, 960), f)
		l = Vector3(0, 520, 0).lerp(Vector3(0, 760, 0), f)
		fov = 66.0
	else:
		# And then up into it, faster and faster, and it does not end.
		var f: float = clampf((b - 16.0) / 8.0, 0.0, 1.0)
		var y: float = lerpf(130.0, HIGH + STEP * float(RINGS) - 46.0, pow(f, 2.0))
		var a: float = 1.6 * f
		p = Vector3(0, y, 0) + Vector3(sin(a), 0, cos(a)) * 60.0 * (1.0 - f)
		l = Vector3(0, HIGH + STEP * float(RINGS) + 400.0, 0)
		up = Vector3(sin(a), 0, cos(a)).normalized()
		fov = lerpf(66.0, 96.0, f * f)
	cam.fov = fov
	cam.global_transform = global_transform * Transform3D(Basis.looking_at(l - p, up), p)


func _process(delta: float) -> void:
	if t < 0.0:
		return
	t += delta
	# The song is the clock.
	if _song.playing:
		var heard: float = _song.get_playback_position() + AudioServer.get_time_since_last_mix()
		if absf(heard - t) > 0.10:
			t = heard
	var b: float = t / BAR
	visible = b >= 4.0
	var who: int = -1
	for k in HIM.size():
		if b >= float(HIM[k][0]) and b < float(HIM[k][1]):
			who = k
	_face.visible = who >= 0
	if who >= 0:
		_face.texture = _faces[FACES[who]]
		_face.pivot_offset = _face.size * 0.5
		_face.scale = Vector2.ONE * (1.0 + 0.16 * (b - float(HIM[who][0])))
	if not visible:
		return
	_see(b)
	var took: float = lerpf(0.0, 900.0, smoothstep(4.6, 10.0, b)) if b < 10.0 else 1200.0
	var beat: float = pow(1.0 - fposmod(b * 4.0, 1.0), 3.0) * smoothstep(8.0, 10.0, b) * 0.6
	_town.set_shader_parameter(&"took", took)
	_wire.set_shader_parameter(&"took", took)
	_wire.set_shader_parameter(&"beat", beat)
	for k in _rings.size():
		_rings[k].set_shader_parameter(&"open", clampf((b - 7.0 - 0.8 * float(k)) / 3.0, 0.0, 1.0))
		_rings[k].set_shader_parameter(&"turn", (0.02 * t + 0.0011 * t * t) * (1.0 if k % 2 == 0 else -1.0))
		_rings[k].set_shader_parameter(&"beat", beat)
	_pupil.set_shader_parameter(&"open", smoothstep(9.0, 13.0, b))
	while _hit < HITS.size() and b >= HITS[_hit]:
		var w: Array = _waves[_hit % 3]
		w[2] = t
		(w[0] as Node3D).visible = true
		# Under it while we are down there, and ahead of us once we are not.
		(w[0] as Node3D).position.y = HIGH - 40.0 if b < 16.0 else to_local(cam.global_position).y + 330.0
		_hit += 1
	for w: Array in _waves:
		(w[1] as ShaderMaterial).set_shader_parameter(&"k", clampf((t - float(w[2])) / 1.5, 0.0, 1.0))
