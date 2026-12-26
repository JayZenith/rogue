extends Node3D
## Which city it is: a white pyramid, a round-topped tower, a red bridge in front of
## the last of the sun, painted houses, a mast on a hill, and a cable car.

const Visuals = preload("res://city/city_visuals.gd")

## Far things, over the haze: their own colour, and less of it the further they are.
const FAR: String = """
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
uniform vec3 tint = vec3(0.5, 0.1, 0.05);
uniform vec3 air = vec3(0.30, 0.26, 0.42);
uniform float haze = 0.35;
uniform float night = 0.0;
varying vec3 n;
void vertex() { n = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
void fragment() {
	float lit = 0.62 + 0.38 * clamp(dot(n, normalize(vec3(0.5, 0.45, 0.75))), 0.0, 1.0);
	ALBEDO = mix(tint * lit, air, haze) * mix(1.0, 0.62, night);
}
"""

const BAY: String = """
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
uniform vec3 air = vec3(0.30, 0.26, 0.42);
uniform float night = 0.0;
uniform float sun = 1.0;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	// Narrow, broken, and brightest straight under where it went down.
	float far = clamp(0.5 - at.z / 620.0, 0.0, 1.0);
	float wave = sin(at.z * 0.55 + 2.0 * sin(at.x * 0.06) + TIME * 0.7) * sin(at.z * 0.23 - TIME * 0.4 + at.x * 0.03);
	float path = exp(-pow(at.x / mix(38.0, 90.0, far), 2.0));
	vec3 sea = mix(vec3(0.10, 0.13, 0.24), mix(vec3(0.20, 0.24, 0.40), vec3(0.52, 0.34, 0.33), sun), far);
	vec3 c = sea + vec3(1.30, 0.62, 0.28) * path * sun * (0.40 + 0.45 * wave);
	ALBEDO = mix(max(c, vec3(0.03)), air, 0.18 * far) * mix(1.0, 0.72, night);
}
"""

## White stone and thin windows, closer together the higher it goes.
const PYRAMID: String = """
shader_type spatial;
uniform float power = 1.0;
varying vec3 at;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() { at = VERTEX; }
void fragment() {
	float side = abs(NORMAL.x) > 2.0 ? 0.0 : 1.0;
	float along = abs(at.x) > abs(at.z) ? at.z : at.x;
	float fl = at.y / 4.2;
	float px = fwidth(fl);
	float row = smoothstep(0.30, 0.42, fract(fl)) * (1.0 - smoothstep(0.80, 0.92, fract(fl)));
	row = mix(row, 0.5, smoothstep(0.4, 1.2, px));
	float col = along / 2.6;
	float pier = smoothstep(0.16, 0.26, abs(fract(col) - 0.5) * 2.0);
	pier = mix(pier, 0.8, smoothstep(0.4, 1.2, fwidth(col)));
	float cap = step(178.0, at.y);
	float w = row * pier * (1.0 - cap);
	float on = step(0.62, h(floor(vec2(col, fl)) + 3.0));
	on = mix(on, 0.38, smoothstep(0.5, 1.4, px));
	ALBEDO = mix(vec3(0.80, 0.79, 0.77), vec3(0.06, 0.08, 0.11), w);
	METALLIC = 0.4 * w;
	ROUGHNESS = mix(0.8, 0.2, w);
	EMISSION = (vec3(1.0, 0.74, 0.42) * w * on * 0.9 + vec3(0.75, 0.85, 1.0) * smoothstep(196.0, 214.0, at.y) * 1.2) * power;
}
"""

var _live: Array[ShaderMaterial] = [] ## has a `power`
var _far: Array[ShaderMaterial] = []
var _lamps: Array[StandardMaterial3D] = []
var _names: Array[Label3D] = []
var _car: Node3D
var _car_t: float = 0.0
var _drag: float = 1.0
var _on: bool = true


func build() -> void:
	name = "SanFrancisco"
	_pyramid(Vector3(34, 0, -176))
	_bridge(Vector3(-196, 0, -226), true)
	_bridge(Vector3(214, 0, -204), false)
	_oakland(Vector3(338, 0, -322))
	_mast(Vector3(-292, 0, -70))
	_bay()
	for k in 5:
		_house(Vector3(-37.0 + 7.3 * float(k), 0, 71.4), k)
	for k in 4:
		_house(Vector3(20.0 + 7.3 * float(k), 0, 71.4), k + 5)
	_cable_car()
	_signs()
	_weld()


## Hundreds of small parts, one piece for each thing they are made of.
func _weld() -> void:
	var by: Dictionary = {}
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if _car.is_ancestor_of(mi):
			continue
		var x: Transform3D = mi.transform
		var up: Node = mi.get_parent()
		while up != self:
			x = (up as Node3D).transform * x
			up = up.get_parent()
		var key: Material = mi.material_override
		if not by.has(key):
			by[key] = []
		by[key].append([mi, x])
	for key: Material in by:
		# The big ones are drawn in their own space.
		if by[key].size() < 2 or (key is ShaderMaterial and key in _live):
			continue
		var st := SurfaceTool.new()
		for q: Array in by[key]:
			var parts := SurfaceTool.new()
			parts.create_from((q[0] as MeshInstance3D).mesh, 0)
			parts.deindex()
			st.append_from(parts.commit(), 0, q[1])
			(q[0] as Node).queue_free()
		_put(self, st.commit(), Vector3.ZERO, key)


func _mat(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://city/city_real.gd").shader(code)
	return m


func _far_mat(c: Color, haze: float) -> ShaderMaterial:
	var m := _mat(FAR)
	m.set_shader_parameter(&"tint", Vector3(c.r, c.g, c.b))
	m.set_shader_parameter(&"haze", haze)
	_far.append(m)
	return m


func _put(to: Node3D, mesh: Mesh, at: Vector3, m: Material, turn: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.rotation = turn
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(mi)
	return mi


func _box(to: Node3D, size: Vector3, at: Vector3, m: Material, turn: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _put(to, b, at, m, turn)


func _lamp(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	m.disable_fog = true
	m.set_meta(&"e", e)
	_lamps.append(m)
	return m


func _pyramid(at: Vector3) -> void:
	const HIGH: float = 216.0
	const HALF: float = 24.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for k in 4:
		var a: float = PI * 0.5 * float(k)
		var b := Basis(Vector3.UP, a)
		for v: Vector3 in [Vector3(-HALF, 0, HALF), Vector3(0, HIGH, 0), Vector3(HALF, 0, HALF)]:
			st.add_vertex(b * v)
	st.generate_normals()
	var m := _mat(PYRAMID)
	_live.append(m)
	_put(self, st.commit(), at, m)
	# The two wings of it, up the sides.
	for s: float in [-1.0, 1.0]:
		var w := PrismMesh.new()
		w.size = Vector3(5.0, 74.0, 7.0)
		_put(self, w, at + Vector3(s * 8.0, 150.0, 0), Visuals.col(Color(0.74, 0.73, 0.71), 0.0, 0.8))


## Two towers and what hangs between them, side on to the street.
func _bridge(at: Vector3, golden: bool) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = at
	root.rotation.y = atan2(-at.x, -at.z)
	root.scale = Vector3.ONE * 1.45
	var red := _far_mat(Color(0.62, 0.13, 0.06) if golden else Color(0.40, 0.43, 0.48), 0.16 if golden else 0.24)
	var lamp := _lamp(Color(1.0, 0.72, 0.38) if golden else Color(0.92, 0.96, 1.0), 2.4 if golden else 3.2)
	var beacon := _lamp(Color(1.0, 0.10, 0.05), 5.0)
	const APART: float = 74.0
	const HIGH: float = 128.0
	const DECK: float = 46.0
	for s: float in [-1.0, 1.0]:
		for z: float in [-5.0, 5.0]:
			# Thinner in steps, on the way up.
			for q: Array in [[0.0, 46.0, 6.6], [46.0, 74.0, 5.6], [74.0, 102.0, 4.8], [102.0, HIGH, 4.0]]:
				_box(root, Vector3(q[2], q[1] - q[0], 3.4), Vector3(s * APART, (q[0] + q[1]) * 0.5, z), red)
		if not golden:
			# Crossed all the way up, and a second road under the first.
			for y: float in [16.0, 62.0, 84.0, 106.0]:
				for t: float in [-1.0, 1.0]:
					_box(root, Vector3(2.0, 24.0, 1.4), Vector3(s * APART, y, 0), red, Vector3(t * 0.42, 0, 0))
		for y: float in [72.0, 99.0, 125.0] if golden else [50.0, 125.0]:
			_box(root, Vector3(3.6, 6.0, 12.0), Vector3(s * APART, y, 0), red)
		var b := SphereMesh.new()
		b.radius = 1.0
		b.height = 2.0
		_put(root, b, Vector3(s * APART, HIGH + 1.4, 0), beacon)
	_box(root, Vector3(430.0, 3.4, 9.0), Vector3(0, DECK, 0), red)
	if not golden:
		_box(root, Vector3(430.0, 1.6, 9.0), Vector3(0, DECK - 6.5, 0), red)
		for k in 54:
			_box(root, Vector3(0.5, 7.4, 0.5), Vector3(-212.0 + 8.0 * float(k), DECK - 3.2, 4.6), red, Vector3(0, 0, 0.6 if k % 2 else -0.6))
	# The cable and everything it holds, in one mesh.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bar := func(a: Vector3, b: Vector3, thick: float) -> void:
		var up: Vector3 = (b - a).normalized().cross(Vector3.BACK) * thick
		for v: Vector3 in [a - up, b - up, b + up, a - up, b + up, a + up]:
			st.set_normal(Vector3.BACK)
			st.add_vertex(v)
	var hang := func(x: float) -> float:
		var u: float = absf(x)
		if u <= APART:
			return lerpf(DECK + 5.0, HIGH, pow(u / APART, 2.0))
		return lerpf(HIGH, DECK, pow(clampf((u - APART) / 110.0, 0.0, 1.0), 0.8))
	for z: float in [-5.0, 5.0]:
		var x: float = -184.0
		while x < 184.0:
			bar.call(Vector3(x, hang.call(x), z), Vector3(x + 4.0, hang.call(x + 4.0), z), 0.75)
			if not golden and z > 0.0 and int(x + 184.0) % 8 == 0:
				# Lit all the way down, every night.
				var high: float = hang.call(x)
				for n in 5:
					_box(root, Vector3.ONE * 0.62, Vector3(x, lerpf(DECK + 1.0, high, float(n) / 4.0), z + 0.6), lamp)
			if int(x + 184.0) % 8 == 0:
				bar.call(Vector3(x, DECK, z), Vector3(x, hang.call(x), z), 0.17)
			x += 4.0
	_put(root, st.commit(), Vector3.ZERO, red)
	for k in 25:
		_box(root, Vector3(0.9, 0.9, 0.9), Vector3(-192.0 + 16.0 * float(k), DECK + 4.6, 6.0), lamp)


## The water under it, with the last of the sun lying on it, and the land on the other side.
func _bay() -> void:
	var m := _mat(BAY)
	_far.append(m)
	var p := PlaneMesh.new()
	p.size = Vector2(620.0, 620.0)
	var mi := _put(self, p, Vector3(-352.0, 0.35, -405.0), m)
	mi.rotation.y = atan2(196.0, 226.0)
	# The other side has no sun on it.
	var n := _mat(BAY)
	n.set_shader_parameter(&"sun", 0.0)
	_far.append(n)
	_put(self, p, Vector3(372.0, 0.35, -354.0), n).rotation.y = atan2(-214.0, 204.0)
	var land := _far_mat(Color(0.10, 0.11, 0.16), 0.55)
	for q: Array in [[-150.0, 170.0, 42.0], [40.0, 220.0, 58.0], [230.0, 180.0, 36.0], [-330.0, 200.0, 50.0]]:
		var s := SphereMesh.new()
		s.radius = q[1]
		s.height = float(q[2]) * 2.0
		_put(self, s, mi.transform * Vector3(q[0], 0, -330.0), land)


## Across the water: the towers, the clock, the hills with everybody's lights on, and the cranes.
func _oakland(at: Vector3) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = at
	root.rotation.y = atan2(-at.x, -at.z) # +z is this way
	root.scale = Vector3.ONE * 1.45
	var rng := RandomNumberGenerator.new()
	rng.seed = 510
	var hill := _far_mat(Color(0.09, 0.11, 0.14), 0.46)
	for q: Array in [[-190.0, 190.0, 74.0], [20.0, 230.0, 92.0], [230.0, 180.0, 68.0]]:
		var s := SphereMesh.new()
		s.radius = q[1]
		s.height = float(q[2]) * 2.0
		_put(root, s, Vector3(q[0], 0, -230.0), hill)
	var tall := _far_mat(Color(0.24, 0.26, 0.31), 0.34)
	var xf: Array[Transform3D] = []
	for k in 200:
		xf.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, 0.9, 1.2)), Vector3(rng.randf_range(-260, 260), rng.randf_range(14, 62), -20.0 - rng.randf_range(0, 6))))
	for k in 17:
		var w: float = rng.randf_range(13, 24)
		var high: float = rng.randf_range(34, 92) * (1.0 - 0.35 * absf(float(k) - 8.0) / 8.0)
		var x: float = -118.0 + 14.5 * float(k)
		_box(root, Vector3(w, high, 16.0), Vector3(x, high * 0.5, 0), tall)
		for n in int(high * 0.5):
			xf.append(Transform3D(Basis.IDENTITY.scaled(Vector3(rng.randf_range(1.0, 3.2), 1.1, 0.3)), Vector3(x + rng.randf_range(-0.42, 0.42) * w, snappedf(rng.randf_range(4, high - 3), 3.6), 8.2)))
	# The old paper's tower, with its green roof and its name in red.
	_box(root, Vector3(12.0, 96.0, 12.0), Vector3(14.0, 48.0, 14.0), _far_mat(Color(0.42, 0.33, 0.25), 0.24))
	var top := PrismMesh.new()
	top.size = Vector3(13.0, 17.0, 13.0)
	_put(root, top, Vector3(14.0, 104.5, 14.0), _far_mat(Color(0.14, 0.34, 0.27), 0.22))
	var l := Label3D.new()
	l.font = preload("res://player/thin_bar.gd").lettering()
	l.text = "O\nA\nK\nL\nA\nN\nD"
	l.font_size = 96
	l.line_spacing = -34.0
	l.pixel_size = 0.105
	l.outline_size = 0
	l.modulate = Color(2.4, 0.30, 0.18)
	l.position = Vector3(14.0, 52.0, 20.6)
	root.add_child(l)
	_names.append(l)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = xf.size()
	for k in xf.size():
		mm.set_instance_transform(k, xf[k])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _lamp(Color(1.0, 0.78, 0.50), 1.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	# At the water's edge, heads up.
	var white := _far_mat(Color(0.78, 0.80, 0.84), 0.12)
	var red := _lamp(Color(1.0, 0.10, 0.05), 5.0)
	for k in 6:
		var c := Node3D.new()
		root.add_child(c)
		c.position = Vector3(-150.0 + 31.0 * float(k) + (74.0 if k > 2 else 0.0), 0, 62.0)
		c.scale = Vector3.ONE * 1.25
		for x: float in [-7.0, 7.0]:
			_box(c, Vector3(1.5, 32.0, 1.5), Vector3(x, 16.0, 0), white)
			_box(c, Vector3(1.2, 19.0, 1.2), Vector3(x * 0.5, 40.0, 0), white, Vector3(0, 0, 0.38 * signf(x)))
		_box(c, Vector3(15.4, 1.5, 1.4), Vector3(0, 18.0, 0), white)
		_box(c, Vector3(34.0, 2.2, 1.8), Vector3(-6.0, 32.0, 0), white)
		# Up, when there is no ship: most of them.
		var up: bool = k % 3 != 1
		_box(c, Vector3(34.0, 1.7, 1.6), Vector3(16.0, 45.0, 0) if up else Vector3(24.0, 32.0, 0), white, Vector3(0, 0, 0.95 if up else 0.0))
		_box(c, Vector3.ONE * 1.5, Vector3(26.0, 59.5, 0) if up else Vector3(41.0, 33.5, 0), red)


## Three legs, red and white, on top of a hill with the lights of houses on it.
func _mast(at: Vector3) -> void:
	var hill := _far_mat(Color(0.10, 0.12, 0.15), 0.42)
	for q: Array in [[Vector3.ZERO, 120.0, 74.0], [Vector3(-40, 0, 110), 105.0, 56.0], [Vector3(30, 0, -96), 90.0, 48.0]]:
		var s := SphereMesh.new()
		s.radius = q[1]
		s.height = float(q[2]) * 2.0
		_put(self, s, at + q[0], hill)
	var a := _far_mat(Color(0.62, 0.16, 0.10), 0.30)
	var b := _far_mat(Color(0.72, 0.71, 0.72), 0.30)
	for k in 3:
		var t: float = TAU * float(k) / 3.0 + 0.5
		var last := Vector3.ZERO
		for i in 9:
			var y: float = 70.0 + 13.0 * float(i)
			# In to the waist, and out again.
			var r: float = [13.0, 10.5, 8.4, 7.0, 6.2, 6.6, 7.6, 7.6, 7.6][i]
			var p := at + Vector3(cos(t) * r, y, sin(t) * r)
			if i > 0:
				var c := CylinderMesh.new()
				c.top_radius = 1.0 if i < 7 else 0.5
				c.bottom_radius = 1.0 if i < 7 else 0.5
				c.height = p.distance_to(last)
				c.radial_segments = 6
				var mi := _put(self, c, (p + last) * 0.5, a if i % 2 else b)
				mi.basis = Basis(Quaternion(Vector3.UP, (p - last).normalized()))
			last = p
		var l := SphereMesh.new()
		l.radius = 1.1
		l.height = 2.2
		_put(self, l, last + Vector3.UP, _lamp(Color(1.0, 0.10, 0.05), 5.0))
	for y: float in [96.0, 122.0, 148.0]:
		var ring := CylinderMesh.new()
		ring.top_radius = 8.0
		ring.bottom_radius = 8.0
		ring.height = 1.6
		ring.radial_segments = 3
		_put(self, ring, at + Vector3(0, y, 0), a)
	var dots := MultiMesh.new()
	dots.transform_format = MultiMesh.TRANSFORM_3D
	var d := BoxMesh.new()
	d.size = Vector3(1.0, 0.9, 1.0)
	dots.mesh = d
	dots.instance_count = 160
	var rng := RandomNumberGenerator.new()
	rng.seed = 415
	for k in 160:
		var u: float = rng.randf_range(-0.9, 0.9)
		var v: float = rng.randf_range(0.06, 0.62)
		var n := Vector3(cos(asin(v)) * cos(u), v, cos(asin(v)) * sin(u))
		dots.set_instance_transform(k, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.6, 1.2)), at + n * Vector3(120.6, 74.6, 120.6)))
	var mm := MultiMeshInstance3D.new()
	mm.multimesh = dots
	mm.material_override = _lamp(Color(1.0, 0.75, 0.45), 1.5)
	mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mm)


## Three floors, a bay up the front, a gable and somebody's idea of a colour.
func _house(at: Vector3, k: int) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = at
	var body: Material = Visuals.col([Color(0.44, 0.42, 0.36), Color(0.48, 0.36, 0.18), Color(0.40, 0.21, 0.18), Color(0.26, 0.34, 0.24), Color(0.44, 0.42, 0.37), Color(0.42, 0.24, 0.24), Color(0.46, 0.29, 0.19), Color(0.36, 0.38, 0.30), Color(0.42, 0.37, 0.26)][k % 9], 0.0, 0.85)
	var trim: Material = Visuals.col(Color(0.52, 0.51, 0.49), 0.0, 0.7)
	var roof: Material = Visuals.col(Color(0.16, 0.16, 0.18), 0.0, 0.9)
	var dark: Material = Visuals.col(Color(0.05, 0.06, 0.08), 0.5, 0.15)
	var warm := _lamp(Color(1.0, 0.72, 0.40), 1.1)
	# The street face looks north, at the station.
	const W: float = 6.9
	_box(root, Vector3(W, 11.0, 6.0), Vector3(0, 5.5, 0.4), body)
	var g := PrismMesh.new()
	g.size = Vector3(W + 0.5, 3.8, 6.4)
	_put(root, g, Vector3(0, 12.9, 0.4), roof)
	var face := PrismMesh.new()
	face.size = Vector3(W, 3.5, 0.2)
	_put(root, face, Vector3(0, 12.75, -2.86), body)
	for s: float in [-1.0, 1.0]:
		_box(root, Vector3(4.95, 0.28, 0.30), Vector3(s * W * 0.25, 12.95, -3.02), trim, Vector3(0, 0, -s * 0.795))
	_box(root, Vector3(W + 0.3, 0.34, 0.5), Vector3(0, 11.05, -2.75), trim)
	_box(root, Vector3(W + 0.1, 0.20, 0.24), Vector3(0, 4.15, -2.68), trim)
	_box(root, Vector3(1.0, 1.4, 0.16), Vector3(0, 12.5, -2.92), trim)
	_box(root, Vector3(0.7, 1.1, 0.2), Vector3(0, 12.5, -2.94), warm if k % 3 == 0 else dark)
	# The bay.
	var x: float = -1.35 if k % 2 else 1.35
	_box(root, Vector3(2.5, 10.4, 1.0), Vector3(x, 5.2, -3.0), body)
	for s: float in [-1.0, 1.0]:
		_box(root, Vector3(1.0, 10.4, 1.0), Vector3(x + s * 1.22, 5.2, -2.78), body, Vector3(0, PI * 0.25, 0))
	for f in 3:
		var y: float = 2.2 + 3.35 * float(f)
		_box(root, Vector3(3.3, 0.22, 1.35), Vector3(x, y + 1.35, -3.0), trim)
		for q: Array in [[0.0, 1.0], [-0.9, 0.42], [0.9, 0.42]]:
			_box(root, Vector3(float(q[1]) + 0.22, 2.0, 0.1), Vector3(x + q[0], y, -3.50 if q[0] == 0.0 else -3.40), trim)
			_box(root, Vector3(q[1], 1.75, 0.12), Vector3(x + q[0], y, -3.52 if q[0] == 0.0 else -3.42), warm if (k * 5 + f * 3) % 4 < 2 else dark)
		if f > 0:
			_box(root, Vector3(1.24, 2.0, 0.14), Vector3(-x * 1.35, y, -2.64), trim)
			_box(root, Vector3(1.0, 1.75, 0.18), Vector3(-x * 1.35, y, -2.66), warm if (k + f) % 3 == 0 else dark)
	# The door, and up to it.
	_box(root, Vector3(1.5, 2.7, 0.16), Vector3(-x * 1.35, 2.25, -2.66), trim)
	_box(root, Vector3(1.1, 2.3, 0.2), Vector3(-x * 1.35, 2.1, -2.68), Visuals.col(Color(0.20, 0.07, 0.06), 0.0, 0.5))
	for s in 5:
		_box(root, Vector3(1.6, 0.2 * float(5 - s), 0.32), Vector3(-x * 1.35, 0.1 * float(5 - s), -2.9 - 0.32 * float(s)), trim)


## Along the street behind the station, both ways, all day.
func _cable_car() -> void:
	_car = Node3D.new()
	add_child(_car)
	var red: Material = Visuals.col(Color(0.36, 0.035, 0.03), 0.1, 0.35)
	var cream: Material = Visuals.col(Color(0.80, 0.70, 0.48), 0.0, 0.5)
	var wood: Material = Visuals.col(Color(0.30, 0.16, 0.07), 0.0, 0.6)
	var dark: Material = Visuals.col(Color(0.05, 0.05, 0.06), 0.4, 0.5)
	var brass: Material = Visuals.col(Color(0.70, 0.50, 0.18), 0.9, 0.3)
	var glow := _lamp(Color(1.0, 0.78, 0.45), 1.8)
	_box(_car, Vector3(8.4, 0.34, 2.3), Vector3(0, 0.62, 0), dark)
	_box(_car, Vector3(4.2, 0.95, 2.2), Vector3(-1.9, 1.25, 0), red)
	_box(_car, Vector3(4.2, 0.10, 2.24), Vector3(-1.9, 1.76, 0), cream)
	_box(_car, Vector3(3.9, 0.85, 2.02), Vector3(-1.9, 2.24, 0), glow)
	for k in 6:
		_box(_car, Vector3(0.13, 1.0, 2.2), Vector3(-3.95 + 0.82 * float(k), 2.24, 0), cream)
	# The open half: posts, and a bench down each side.
	for x: float in [0.9, 2.3, 3.7]:
		for z: float in [-1.05, 1.05]:
			_box(_car, Vector3(0.07, 2.1, 0.07), Vector3(x, 1.75, z), brass)
	for z: float in [-0.35, 0.35]:
		_box(_car, Vector3(3.2, 0.10, 0.5), Vector3(2.2, 1.15, z), wood)
		_box(_car, Vector3(3.2, 0.6, 0.08), Vector3(2.2, 1.5, z * 0.3), wood)
	_box(_car, Vector3(0.16, 0.9, 2.1), Vector3(4.05, 1.15, 0), red)
	_box(_car, Vector3(8.7, 0.16, 2.5), Vector3(0, 2.84, 0), cream)
	_box(_car, Vector3(7.0, 0.32, 1.3), Vector3(0, 3.06, 0), red)
	_box(_car, Vector3(7.3, 0.08, 1.5), Vector3(0, 3.26, 0), cream)
	for x: float in [-4.2, 4.2]:
		_box(_car, Vector3(0.1, 0.26, 0.26), Vector3(x, 1.0, 0), glow)
	# What it runs in.
	var rail: Material = Visuals.col(Color(0.34, 0.35, 0.37), 0.8, 0.35)
	for z: float in [59.7, 60.4, 61.1]:
		_box(self, Vector3(260.0, 0.02, 0.09), Vector3(0, 0.022, z), rail)


func _signs() -> void:
	var green: Material = Visuals.col(Color(0.93, 0.94, 0.95), 0.0, 0.5)
	var pole: Material = Visuals.col(Color(0.12, 0.13, 0.14), 0.6, 0.4)
	for q: Array in [[Vector3(-15.6, 0, 15.2), "MARKET ST", 0.0], [Vector3(15.6, 0, 15.2), "MARKET ST", 0.0], [Vector3(-15.6, 0, 15.2), "POWELL ST", PI * 0.5], [Vector3(15.6, 0, 15.2), "4TH ST", PI * 0.5]]:
		var root := Node3D.new()
		add_child(root)
		root.position = q[0]
		_box(root, Vector3(0.09, 3.5, 0.09), Vector3(0, 1.75, 0), pole)
		var arm := Node3D.new()
		root.add_child(arm)
		arm.position.y = 3.36 if q[2] == 0.0 else 3.02
		arm.rotation.y = q[2]
		_box(arm, Vector3(1.6, 0.30, 0.03), Vector3.ZERO, green)
		for s: float in [-1.0, 1.0]:
			var l := Label3D.new()
			l.font = preload("res://player/thin_bar.gd").lettering()
			l.text = q[1]
			l.font_size = 64
			l.pixel_size = 0.0034
			l.outline_size = 0
			l.modulate = Color(0.04, 0.05, 0.07)
			l.double_sided = false
			l.position.z = 0.022 * s
			l.rotation.y = 0.0 if s > 0.0 else PI
			arm.add_child(l)


## How far down the sun is.
func dusk(k: float) -> void:
	for m in _far:
		m.set_shader_parameter(&"night", k)
		m.set_shader_parameter(&"air", Vector3(0.62, 0.48, 0.44).lerp(Vector3(0.17, 0.17, 0.34), k))


func set_power(on: bool) -> void:
	_on = on
	for m in _live:
		m.set_shader_parameter(&"power", 1.0 if on else 0.0)
	for l in _names:
		l.visible = on
	for m in _lamps:
		m.emission_energy_multiplier = float(m.get_meta(&"e")) if on else 0.0
		m.albedo_color = m.emission * (1.0 if on else 0.12)


func _process(delta: float) -> void:
	if _car == null:
		return
	# There and back; it stops where it is when the power does.
	_drag = move_toward(_drag, 1.0 if _on else 0.0, delta * 0.45)
	_car_t += delta * 4.2 * _drag
	var u: float = fposmod(_car_t + 70.0, 400.0)
	var out: bool = u < 200.0
	_car.position = Vector3(-100.0 + u if out else 300.0 - u, 0, 60.4)
	_car.rotation.y = 0.0 if out else PI
