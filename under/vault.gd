extends Node3D
## Where the rest of them are. One room, dug in a night: twenty thousand beds, and
## there really are twenty thousand of them in it. He crosses it on a bridge.

const Beds = preload("res://under/beds.gd")
const LONG: float = 128.0 ## how far across it is
const WIDE: float = 46.0 ## from the bridge to either wall
const DEEP: float = 26.0 ## from the bridge to the floor
const HIGH: float = 40.0
const HOW_MANY: int = 20000
const LIGHTS: String = """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, blend_add, depth_draw_never;
uniform float wave = 0.0;
varying float lit;
varying vec2 q;
void vertex() {
	float n = INSTANCE_CUSTOM.y;
	float on = smoothstep(0.0, 4.0, wave - INSTANCE_CUSTOM.x - 7.0 * n);
	lit = on * (0.72 + 0.28 * sin(TIME * (0.9 + 0.3 * n) + n * 40.0)); // each of them breathing
	vec3 c = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
	float s = 0.10 + 0.0016 * length(c); // from far off it is still a light
	POSITION = PROJECTION_MATRIX * vec4(c + vec3(VERTEX.xy * s * 2.0, 0.05), 1.0);
	q = VERTEX.xy * 2.0;
}
void fragment() {
	float d = dot(q, q);
	ALBEDO = vec3(1.0, 0.56, 0.20) * lit * (exp(-d * 5.0) * 1.6 + exp(-d * 40.0) * 3.0) * smoothstep(1.0, 0.7, d);
}"""
const BUNK: String = """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform float wave = 0.0;
varying float on;
varying float n;
varying vec3 p;
varying vec3 nrm;
varying float skin;
void vertex() {
	n = INSTANCE_CUSTOM.y;
	skin = UV.x;
	VERTEX.y += UV.y * 0.03 * sin(TIME * (0.9 + 0.3 * n) + n * 40.0); // asleep, and no two of them together
	on = smoothstep(0.0, 4.0, wave - INSTANCE_CUSTOM.x - 7.0 * n);
	p = VERTEX; nrm = NORMAL;
}
void fragment() {
	// A sheet, lit by the band at the head of it, and a dark frame under.
	float sheet = step(-0.02, p.y);
	float glow = exp(-(p.z + 1.0) * 1.7);
	float away = exp(-length((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD) * 0.010);
	vec3 c = mix(vec3(0.010, 0.013, 0.016), vec3(0.050, 0.058, 0.062) * (0.7 + 0.5 * n), sheet) * (0.55 + 0.45 * nrm.y);
	// A head on it: hair at the back, and a face, up.
	vec3 face = mix(vec3(0.020, 0.013, 0.009), mix(vec3(0.030, 0.016, 0.010), vec3(0.105, 0.070, 0.052), fract(n * 7.3)), step(-0.80, p.z) * step(0.20, p.y));
	c = mix(c, face * (0.45 + 0.55 * nrm.y), step(0.5, skin));
	c += vec3(1.0, 0.52, 0.18) * glow * on * sheet * 0.34 * (0.55 + 0.45 * nrm.y);
	ALBEDO = c * mix(0.35, 1.0, away);
}"""

var _light: ShaderMaterial
var _bunk: ShaderMaterial
var _near: Array[Node3D] = []
var beds: int = 0


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20
	_light = _shader(LIGHTS)
	_bunk = _shader(BUNK)
	var at: Array[Transform3D] = []
	# Both walls, all the way up them, heads out into the room.
	for s: float in [-1.0, 1.0]:
		for y in 52:
			for z in 116:
				at.append(Transform3D(Basis(Vector3.UP, s * PI * 0.5), Vector3(s * (WIDE + 0.2), -DEEP + 0.6 + 1.24 * float(y), -1.6 - 1.08 * float(z))))
	# The far end of it.
	for y in 46:
		for x in 74:
			var px: float = (float(x) - 36.5) * 1.14
			if absf(px) < 3.4 and y > 17 and y < 26:
				continue # where the bridge goes out
			at.append(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, PI), Vector3(px, -DEEP + 0.6 + 1.24 * float(y), -LONG - 0.4)))
	# And the floor of it, in blocks, three high, for as many as there are left.
	var left: int = HOW_MANY - at.size()
	var rows: int = 0
	for z in 52:
		for x in 60:
			for t in 3:
				if left <= 0:
					break
				var px: float = (float(x) - 29.5) * 1.18
				px += signf(px) * (3.0 * floorf(absf(px) / 11.8) + 1.0)
				at.append(Transform3D(Basis.IDENTITY, Vector3(px, -DEEP + 0.4 + 0.95 * float(t), -3.0 - 2.42 * float(z))))
				left -= 1
	beds = at.size()
	_lay(at, rng)
	_shell()
	_bridge()


## In stretches, so that what is behind him is not drawn.
func _lay(at: Array[Transform3D], rng: RandomNumberGenerator) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.86, 0.16, 2.0)
	box.material = _bunk
	var asleep := _sleeper()
	var dot := QuadMesh.new()
	dot.material = _light
	var parts: Dictionary = {}
	for x: Transform3D in at:
		# Near enough to the bridge to be somebody, or only a bed with a light on it.
		var close: bool = x.origin.z > -LONG and (absf(x.origin.y) < 13.0 if absf(x.origin.x) > WIDE else absf(x.origin.x) < 21.0)
		var key := Vector3i(floori(x.origin.x / 30.0), int(close), floori(x.origin.z / 22.0))
		if not parts.has(key):
			parts[key] = []
		(parts[key] as Array).append(x)
	for key: Vector3i in parts:
		var some: Array = parts[key]
		var a := _many(asleep if key.y == 1 else box, some.size())
		var b := _many(dot, some.size())
		for k in some.size():
			var x: Transform3D = some[k]
			var c := Color(-x.origin.z, rng.randf(), 0, 0)
			a.set_instance_transform(k, x)
			a.set_instance_custom_data(k, c)
			b.set_instance_transform(k, Transform3D(Basis.IDENTITY, x * Vector3(0, 0.30, -0.98)))
			b.set_instance_custom_data(k, c)


## A bed with somebody in it, for the price of four boxes: a cover with a body under it, and a head.
func _sleeper() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var four := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, kind: Vector2) -> void:
		var out: Vector3 = (c - a).cross(b - a).normalized()
		for v: Vector3 in [a, b, c, a, c, d]:
			st.set_normal(out)
			st.set_uv(kind)
			st.add_vertex(v)
	# The bed: a top and four sides. Nobody sees under it.
	var x: float = 0.43
	var y: float = 0.08
	four.call(Vector3(-x, y, 1), Vector3(-x, y, -1), Vector3(x, y, -1), Vector3(x, y, 1), Vector2.ZERO)
	var rim: Array[Vector3] = [Vector3(-x, y, -1), Vector3(-x, y, 1), Vector3(x, y, 1), Vector3(x, y, -1)]
	for k in 4:
		var a: Vector3 = rim[k]
		var b: Vector3 = rim[(k + 1) % 4]
		four.call(a - Vector3(0, 0.16, 0), a, b, b - Vector3(0, 0.16, 0), Vector2.ZERO)
	# [along, half as wide, how high, how much of it breathes]
	var rings: Array = [[-0.60, 0.25, 0.10, 0.2], [-0.42, 0.30, 0.22, 1.0], [0.05, 0.25, 0.19, 0.6], [0.72, 0.17, 0.12, 0.0], [0.86, 0.15, 0.20, 0.0], [0.94, 0.14, 0.0, 0.0]]
	for k in rings.size() - 1:
		var p: Array = rings[k]
		var q: Array = rings[k + 1]
		var at := func(r: Array, i: int) -> Vector3:
			return Vector3([-1.0, -0.55, 0.55, 1.0][i] * float(r[1]), y + (float(r[2]) if i in [1, 2] else 0.0), r[0])
		for i in 3:
			four.call(at.call(q, i), at.call(p, i), at.call(p, i + 1), at.call(q, i + 1), Vector2(0, p[3]))
	# The head: six sides, longer than it is wide.
	var mid := Vector3(0, y + 0.13, -0.78)
	for k in 6:
		var a := Vector3(cos(TAU * float(k) / 6.0) * 0.095, 0.0, sin(TAU * float(k) / 6.0) * 0.135)
		var b := Vector3(cos(TAU * float(k + 1) / 6.0) * 0.095, 0.0, sin(TAU * float(k + 1) / 6.0) * 0.135)
		var top := Vector3(0, 0.125, 0.02)
		four.call(mid + b, mid + a, mid + a * 0.55 + top, mid + b * 0.55 + top, Vector2(1, 0))
		four.call(mid + b * 0.55 + top, mid + a * 0.55 + top, mid + top, mid + top, Vector2(1, 0))
	var m := st.commit()
	m.surface_set_material(0, _bunk)
	return m


func _many(mesh: Mesh, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mm


## Rock, and the dark up there.
func _shell() -> void:
	var m := _shader("""
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, cull_disabled;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() { float r = fract(sin(dot(floor(p.xz * 0.5) + floor(p.y * 0.5), vec2(12.9, 78.2))) * 43758.5); ALBEDO = vec3(0.006, 0.008, 0.010) * (0.8 + 0.4 * r); }""")
	var mid := Vector3(0, (HIGH - DEEP) * 0.5, -LONG * 0.5)
	for b: Array in [[Vector3(1, DEEP + HIGH, LONG + 6), Vector3(-WIDE - 1.8, mid.y, mid.z)], [Vector3(1, DEEP + HIGH, LONG + 6), Vector3(WIDE + 1.8, mid.y, mid.z)],
		[Vector3(WIDE * 2 + 4, 1, LONG + 6), Vector3(0, -DEEP - 0.5, mid.z)], [Vector3(WIDE * 2 + 4, 1, LONG + 6), Vector3(0, HIGH, mid.z)],
		[Vector3(WIDE - 1.0, DEEP + HIGH, 1), Vector3(-WIDE * 0.5 - 2.2, mid.y, -0.5)], [Vector3(WIDE - 1.0, DEEP + HIGH, 1), Vector3(WIDE * 0.5 + 2.2, mid.y, -0.5)], [Vector3(6, HIGH - 4.2, 1), Vector3(0, HIGH * 0.5 + 2.1, -0.5)]]:
		_box(b[0], b[1], m)


## Steel, two and a half metres wide, with a rail he cannot fall over.
func _bridge() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.16, 0.165, 0.175)
	steel.metallic = 0.6
	steel.roughness = 0.5
	var warm := StandardMaterial3D.new()
	warm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	warm.albedo_color = Color(1.0, 0.56, 0.20) * 0.9
	_box(Vector3(2.8, 0.16, LONG + 2.0), Vector3(0, -0.08, -LONG * 0.5), steel)
	_solid(Vector3(2.8, 0.6, LONG + 2.0), Vector3(0, -0.3, -LONG * 0.5))
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.05, 0.05, LONG), Vector3(s * 1.36, 1.02, -LONG * 0.5), steel)
		_box(Vector3(0.03, 0.03, LONG), Vector3(s * 1.36, 0.55, -LONG * 0.5), steel)
		_box(Vector3(0.03, 0.02, LONG), Vector3(s * 1.30, 0.012, -LONG * 0.5), warm)
		_solid(Vector3(0.3, 8.0, LONG + 2.0), Vector3(s * 1.55, 4.0, -LONG * 0.5))
		for k in int(LONG / 4.0):
			_box(Vector3(0.05, 1.04, 0.05), Vector3(s * 1.36, 0.52, -4.0 * float(k) - 2.0), steel)
	# What it hangs from.
	for k in int(LONG / 16.0):
		for s: float in [-1.0, 1.0]:
			_box(Vector3(0.04, HIGH, 0.04), Vector3(s * 1.36, HIGH * 0.5, -16.0 * float(k) - 10.0), steel)
	# The far door: light, like the one he came to.
	var out := StandardMaterial3D.new()
	out.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	out.albedo_color = Color(1.0, 0.86, 0.78) * 3.0
	_box(Vector3(2.8, 3.8, 0.1), Vector3(0, 1.9, -LONG - 0.9), out)
	_solid(Vector3(3.4, 5.0, 0.6), Vector3(0, 2.5, -LONG - 1.2))
	# Enough to see him by, and it goes with him.
	lamp = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.66, 0.36)
	lamp.light_energy = 1.6
	lamp.omni_range = 9.0
	lamp.position = Vector3(0, 3.0, 0)
	add_child(lamp)


var lamp: OmniLight3D

## How far across they have been switched on, in metres.
func wave(m: float) -> void:
	_light.set_shader_parameter(&"wave", m)
	_bunk.set_shader_parameter(&"wave", m)


func _box(size: Vector3, at: Vector3, m: Material) -> void:
	var b := BoxMesh.new()
	b.size = size
	b.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _solid(size: Vector3, at: Vector3) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = at
	add_child(b)


func _shader(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m
