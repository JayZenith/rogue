extends Node3D
## The city, asleep. Shelves of people in the running tunnel, three high, every
## blanket the same, every one of them with a thin band on. The bands are the
## only light most of it has. `wave` runs down the tunnel and turns them up.

const SLEEPERS: String = "res://under/sleepers.res" ## heads and shoulders, eyes shut. tools/film/bake_sleepers.gd
const LONG: float = 2.08 ## one bed to the next
const SHELF: Array[float] = [0.42, 1.10, 1.78]
const BLANKET: String = """
shader_type spatial;
uniform float wave = -1.0;
uniform float zero = 0.0;
varying float on;
varying vec3 lp;
varying float n;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
// In whole numbers, or two squares side by side do not agree about the corner they share.
float hi(ivec2 q) { uint k = uint(q.x) * 1597334677u ^ uint(q.y) * 3812015801u; k = (k ^ (k >> 16u)) * 2654435769u; k ^= k >> 15u; return float(k & 0xffffffu) / 16777215.0; }
float n2(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	ivec2 q = ivec2(i);
	return mix(mix(hi(q), hi(q + ivec2(1, 0)), f.x), mix(hi(q + ivec2(0, 1)), hi(q + ivec2(1, 1)), f.x), f.y); }
void vertex() {
	n = h(MODEL_MATRIX[3].xz + float(INSTANCE_ID));
	// Asleep: it goes up and down, and no two of them together.
	VERTEX.y += 0.012 * sin(TIME * (1.0 + 0.25 * n) + n * 40.0) * smoothstep(0.9, 0.35, VERTEX.z) * smoothstep(0.0, 0.1, VERTEX.y);
	lp = VERTEX;
	on = smoothstep(0.0, 1.6, wave - (zero - MODEL_MATRIX[3].z) + 5.0 * n);
}
void fragment() {
	float fold = n2(lp.xz * vec2(9.0, 3.5) + n * 30.0);
	float weave = 0.92 + 0.08 * n2(lp.xz * 190.0);
	ALBEDO = vec3(0.20, 0.225, 0.235) * (0.55 + 0.6 * fold) * weave * (0.85 + 0.25 * n);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	EMISSION = vec3(1.0, 0.56, 0.20) * (0.05 + 0.75 * on) * exp(-lp.z * 2.6) * (0.5 + 0.6 * fold) * 0.55; // off the band, onto the sheet
}"""
const BAND: String = """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform float low = 0.45;
uniform float high = 5.0;
uniform float wave = -1.0; // metres of them that are awake, from the near end
varying float lit;
float h(float p) { return fract(sin(p * 127.1) * 43758.5); }
void vertex() {
	float at = INSTANCE_CUSTOM.x - 5.0 * INSTANCE_CUSTOM.y; // not in step
	float on = smoothstep(0.0, 1.2, wave - at);
	lit = mix(low * (0.8 + 0.2 * sin(TIME * 1.1 + INSTANCE_CUSTOM.y * 40.0)), high, on) + 5.0 * on * (1.0 - smoothstep(0.0, 7.0, wave - at));
	// From far off it is still a light, not a hair.
	float away = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	VERTEX *= 1.0 + clamp((away - 9.0) * 0.030, 0.0, 4.0);
}
void fragment() { ALBEDO = vec3(1.0, 0.62, 0.24) * lit; }"""

var _band: ShaderMaterial
var _frames: StandardMaterial3D
var _cover: ShaderMaterial
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 11
	_band = _shader(BAND)
	_cover = _shader(BLANKET)
	_frames = StandardMaterial3D.new()
	_frames.albedo_color = Color(0.13, 0.135, 0.145)
	_frames.metallic = 0.6
	_frames.roughness = 0.45


## How far down they have woken, metres from `from`.
func wave(m: float) -> void:
	_band.set_shader_parameter(&"wave", m)
	_cover.set_shader_parameter(&"wave", m)


## Something for it to be inside of, where there is nothing: dark, round, and going on.
func bore(wide: float, long: float) -> void:
	var c := CylinderMesh.new()
	c.top_radius = wide
	c.bottom_radius = wide
	c.height = long
	c.radial_segments = 40
	c.rings = 1
	c.cap_top = false
	c.flip_faces = true
	c.material = _shader("""
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
uniform float wave = -1.0;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float ring = smoothstep(0.42, 0.48, abs(fract(p.y / 4.0) - 0.5));
	float away = length(VERTEX);
	ALBEDO = vec3(0.012, 0.016, 0.022) * (1.0 - 0.6 * ring) * exp(-away * 0.02);
}""")
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.rotation.x = PI * 0.5
	mi.position = Vector3(0, 0.9, 6.0 - long * 0.5)
	add_child(mi)
	var fl := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(wide * 2.0, long)
	q.material = _shader("shader_type spatial;\nrender_mode unshaded, fog_disabled, shadows_disabled;\nvoid fragment() { ALBEDO = vec3(0.010, 0.013, 0.017) * exp(-length(VERTEX) * 0.02); }")
	fl.mesh = q
	fl.position = Vector3(0, -0.02, 6.0 - long * 0.5)
	add_child(fl)


## Shelves along one side of something, from one z down to another. `x` is the middle of them.
func racks(x: float, from: float, to: float, y: float = 0.0, tiers: int = 3) -> void:
	var n: int = int((from - to) / LONG)
	var beds: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	for k in n:
		var z: float = from - LONG * (float(k) + 0.5)
		for t in tiers:
			var at := Vector3(x, y + SHELF[t], z)
			beds.append(Transform3D(Basis.IDENTITY, at))
			posts.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.80, 0.045, LONG - 0.05)), at - Vector3(0, 0.022, 0)))
		for s: float in [-0.39, 0.39]:
			posts.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.045, SHELF[tiers - 1] + 0.42, 0.045)), Vector3(x + s, y + (SHELF[tiers - 1] + 0.42) * 0.5, z + LONG * 0.5)))
	if is_inside_tree():
		_cover.set_shader_parameter(&"zero", global_position.z + from)
	var box := BoxMesh.new()
	box.material = _frames
	_many(box, posts)
	lay(beds, from)


## Somebody in each of these. In stretches, so that what is far off is drawn as if it were.
func lay(beds: Array[Transform3D], from: float) -> void:
	const STRETCH: int = 24
	var who: Array = (load(SLEEPERS) as Resource).get_meta(&"who")
	for c in ceili(float(beds.size()) / STRETCH):
		var some: Array = beds.slice(c * STRETCH, (c + 1) * STRETCH)
		var each: Array = who.map(func(_q: Variant) -> Array: return [])
		var covers: Array[Transform3D] = []
		var soft: Array[Transform3D] = []
		for b: Transform3D in some:
			var turn := b * Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.05, 0.05)), Vector3(_rng.randf_range(-0.05, 0.05), 0, 0))
			(each[_rng.randi() % who.size()] as Array).append(turn * Transform3D(Basis(Vector3.BACK, _rng.randf_range(-0.10, 0.10)), Vector3(0, 0.165, -0.72)))
			covers.append(turn * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.65)))
			soft.append(turn * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.76)))
		for k in who.size():
			_many(who[k], each[k])
			_bands(each[k], from)
		_many(_blanket(), covers)
		_many(_pillow(), soft)


## Only the bands, for the part of it too far away to be anything else.
func lights(x: float, from: float, to: float, zero: float, y: float = 0.0) -> void:
	var at: Array[Transform3D] = []
	for k in int((from - to) / LONG):
		for t in 3:
			at.append(Transform3D(Basis.IDENTITY, Vector3(x, y + SHELF[t] + 0.15, from - LONG * (float(k) + 0.5) - 0.72)))
	_bands(at, zero, true)


func _bands(heads: Array, zero: float, far: bool = false) -> void:
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.0905
	hoop.outer_radius = 0.0985
	hoop.rings = 10 if far else 28
	hoop.ring_segments = 3 if far else 5
	hoop.material = _band
	# On somebody lying on their back: the top of the head is toward -Z.
	var on := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(0.92, 2.2, 1.22)), Vector3(0, 0.004, -0.146))
	var mm := _many(hoop, heads.map(func(h: Transform3D) -> Transform3D: return h * on), true)
	if mm == null:
		return
	for k in heads.size():
		mm.set_instance_custom_data(k, Color(zero - (heads[k] as Transform3D).origin.z, _rng.randf(), 0, 0))


func _many(mesh: Mesh, at: Array, own: bool = false) -> MultiMesh:
	if at.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = own
	mm.mesh = mesh
	mm.instance_count = at.size()
	for k in at.size():
		mm.set_instance_transform(k, at[k])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mm


static var _made: Dictionary = {}

## Somebody under a blanket, from the shoulders down: a chest, two legs, and feet at the end.
func _blanket() -> Mesh:
	if not _made.has(&"blanket"):
		_made[&"blanket"] = _lump(Vector2(0.78, 1.50), Vector2i(14, 20), func(u: float, v: float) -> float:
			var a: float = absf(u)
			var body: float = lerpf(0.215, 0.14, smoothstep(0.10, 0.62, v)) + 0.075 * exp(-pow((v - 0.90) / 0.05, 2.0))
			body *= 1.0 - smoothstep(0.93, 1.0, v)
			body *= 0.72 + 0.28 * smoothstep(0.0, 0.14, v)
			var wide: float = lerpf(0.74, 0.46, smoothstep(0.15, 0.6, v))
			var legs: float = 0.035 * exp(-pow(a / 0.10, 2.0)) * smoothstep(0.45, 0.6, v)
			return maxf(0.0, body * (1.0 - smoothstep(wide * 0.45, wide + 0.18, a)) - legs) + 0.010 * sin(u * 9.0 + v * 21.0) * (1.0 - a) + 0.012)
		(_made[&"blanket"] as ArrayMesh).surface_set_material(0, _cover)
	return _made[&"blanket"]


func _pillow() -> Mesh:
	if not _made.has(&"pillow"):
		var m := _lump(Vector2(0.62, 0.40), Vector2i(8, 6), func(u: float, v: float) -> float:
			var w: float = absf(v * 2.0 - 1.0)
			return 0.095 * pow(maxf(0.0, (1.0 - pow(absf(u), 4.0)) * (1.0 - pow(w, 4.0))), 0.5) - 0.03 * exp(-(u * u * 9.0 + w * w * 5.0)), 0.5)
		var c := StandardMaterial3D.new()
		c.albedo_color = Color(0.36, 0.38, 0.38)
		c.roughness = 1.0
		m.surface_set_material(0, c)
		_made[&"pillow"] = m
	return _made[&"pillow"]


## A cloth over something: how high it is, for u from -1 to 1 across and v from 0 to 1 along.
func _lump(size: Vector2, n: Vector2i, high: Callable, back: float = 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n.y + 1:
		for i in n.x + 1:
			var u: float = 2.0 * float(i) / float(n.x) - 1.0
			var v: float = float(j) / float(n.y)
			st.set_smooth_group(0)
			st.add_vertex(Vector3(u * size.x * 0.5, high.call(u, v), (v - back) * size.y))
	for j in n.y:
		for i in n.x:
			var a: int = j * (n.x + 1) + i
			for q: int in [a, a + 1, a + n.x + 1, a + 1, a + n.x + 2, a + n.x + 1]:
				st.add_index(q)
	st.generate_normals()
	return st.commit()


func _shader(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m
