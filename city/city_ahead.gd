extends Node3D
## May 2028, six months on. Everything here arrived since the prologue, and all of it
## was sold the same way: you will not have to think about it any more. It runs
## on the same grid as the rest, so it all goes at once.

const Visuals = preload("res://city/city_visuals.gd")
const Real = preload("res://city/city_real.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const ICE := Color(0.62, 0.88, 1.0)
const ADS: Array = [["YOUR DAY,\nALREADY DECIDED", "A HELPER IN 94% OF HOMES.   SIX MONTHS AGO: 0%"], ["DINNER.\nCHOSEN.", "YOU WOULD HAVE PICKED THE SAME"],
	["STOP WORRYING", "IT HAS THOUGHT OF THAT"], ["VOTE BY PROXY", "IT KNOWS WHAT YOU WANT"]]

const TOWER: String = """
shader_type spatial;
uniform vec3 tint : source_color = vec3(0.42, 0.56, 0.62);
uniform float power = 1.0;
uniform float grid = 0.0;
varying vec2 at;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() { at = UV; }
void fragment() {
	float px = fwidth(at.y);
	float fl = at.y / 4.0;
	float slab = smoothstep(0.16, 0.10, abs(fract(fl) - 0.5) * 2.0 - 0.0) * (1.0 - smoothstep(0.6, 2.4, px));
	float u = at.x * 48.0;
	float mull = smoothstep(0.90, 0.96, abs(fract(u) - 0.5) * 2.0) * (1.0 - smoothstep(0.2, 0.7, fwidth(u)));
	vec3 c = tint * (0.80 + 0.25 * h(floor(vec2(u, fl))) * (1.0 - smoothstep(0.3, 1.0, fwidth(u))));
	c = mix(c, vec3(0.80, 0.82, 0.82), max(slab, mull) * 0.75);
	// A diagonal frame carrying the outside of it.
	float d1 = abs(fract(at.x * 6.0 + at.y / 52.0) - 0.5);
	float d2 = abs(fract(at.x * 6.0 - at.y / 52.0) - 0.5);
	float frame = grid * smoothstep(0.045, 0.030, min(d1, d2));
	c = mix(c, vec3(0.88, 0.88, 0.86), frame);
	// Gardens, a whole floor high, every so often.
	float g = fract(at.y / 44.0);
	float green = step(0.90, g);
	c = mix(c, mix(vec3(0.05, 0.13, 0.04), vec3(0.14, 0.26, 0.07), h(floor(vec2(at.x * 150.0, at.y * 1.2)))), green);
	ALBEDO = c;
	METALLIC = 0.55 * (1.0 - max(max(green, frame), slab));
	ROUGHNESS = mix(0.14, 0.8, max(green, max(frame, slab)));
	float seam = smoothstep(0.012, 0.0, abs(g - 0.895));
	EMISSION = vec3(0.62, 0.88, 1.0) * seam * 1.6 * power;
}
"""

## Four lanes of them over the street. Without power they are only parcels.
const DRONE: String = """
shader_type spatial;
render_mode cull_disabled;
uniform float fall = -1.0;
uniform float power = 1.0;
varying vec4 vc;
float h(float n) { return fract(sin(n * 91.7) * 4375.5); }
void vertex() {
	vc = COLOR;
	float id = INSTANCE_CUSTOM.x * 255.0;
	float speed = 5.5 + 3.0 * h(id);
	float clock = TIME;
	if (fall >= 0.0) { clock = TIME - fall; }
	float len = 150.0;
	float s = (fract(h(id + 7.0) + clock * speed / len) - 0.5) * len;
	vec3 base = vec3(s, 0.35 * sin(clock * 1.7 + id), 0.0);
	vec3 v = VERTEX;
	if (fall >= 0.0) {
		float up = MODEL_MATRIX[3].y;
		float late = max(fall - h(id + 3.0) * 1.1, 0.0);
		float drop = min(4.9 * late * late, up - 0.22);
		float roll = min(drop * 0.35, 6.0) * (h(id + 5.0) - 0.3);
		mat3 r = mat3(vec3(cos(roll), sin(roll), 0.0), vec3(-sin(roll), cos(roll), 0.0), vec3(0.0, 0.0, 1.0));
		v = r * v;
		NORMAL = r * NORMAL;
		base.y -= drop;
		// Not in anybody's lens on its way down.
		vec3 there = (MODEL_MATRIX * vec4(base, 1.0)).xyz;
		if (up - drop > 0.6 && distance(there.xz, CAMERA_POSITION_WORLD.xz) < 6.0) { v *= 0.0; }
	} else { v = mat3(vec3(cos(0.14), -sin(0.14), 0.0), vec3(sin(0.14), cos(0.14), 0.0), vec3(0.0, 0.0, 1.0)) * v; }
	VERTEX = v + base;
}
void fragment() {
	ALBEDO = vc.g > 0.5 ? vec3(0.42, 0.29, 0.17) : vec3(0.82, 0.84, 0.85);
	if (vc.b > 0.5) { ALBEDO = vec3(0.10); if (fract(UV.x * 7.0 + UV.y * 5.0) > 0.45) { discard; } }
	ROUGHNESS = 0.45;
	EMISSION = vc.r > 0.5 ? vec3(0.62, 0.88, 1.0) * 5.0 * power : vec3(0.0);
}
"""

const SCREEN: String = """
shader_type spatial;
render_mode unshaded, cull_back;
uniform float power = 1.0;
uniform float wrong = 0.0;
uniform float page = 0.0;
uniform float dots = 9.0;
uniform vec2 size = vec2(30.0, 14.0);
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void fragment() {
	vec2 p = (UV - 0.5) * size / size.y;
	float t = TIME * 0.12 + page * 3.0;
	float w = 0.0;
	for (int i = 0; i < 3; i++) { float f = float(i); w += sin(p.x * (1.7 + f) + t * (1.0 + f) + sin(p.y * 2.3 + t + f)); }
	vec3 a = mix(vec3(0.02, 0.11, 0.26), vec3(0.62, 0.27, 0.13), smoothstep(-0.7, 0.8, p.y + 0.18 * w));
	a = mix(a, vec3(0.85, 0.50, 0.28), smoothstep(0.55, -0.2, length(p - vec2(0.75, 0.18))) * 0.7);
	vec3 bad = vec3(0.30, 0.012, 0.008) * (0.6 + 0.4 * step(0.4, h(vec2(floor(UV.y * 60.0), floor(TIME * 14.0)))));
	vec3 c = mix(a * 0.95, bad, wrong) * power;
	vec2 cell = fract(UV * size * dots) - 0.5;
	float near = 1.0 - smoothstep(0.15, 0.5, fwidth(UV.x * size.x * dots));
	c *= mix(1.0, smoothstep(0.5, 0.2, length(cell)) * 1.5, near);
	ALBEDO = c + vec3(0.01);
}
"""

var _pages: Array = [] ## [material, big, small]
var _page: int = 0
var _page_t: float = 0.0
var _live: Array = [] ## anything with a `power` in its shader
var _strips: Array[StandardMaterial3D] = []
var _drones: ShaderMaterial
var _fell: float = -1.0
var _tram: Node3D
var _tram_t: float = 3.0
var _movers: Array = [] ## [car, z, speed, phase]
var _hum: AudioStreamPlayer
var powered: bool = true
var _drag: float = 1.0


func build(world: Node3D) -> void:
	name = "Ahead"
	_skyline()
	_build_tram()
	_build_drones()
	_street()
	_screen(Vector3(-20.0, 42.0, -74.3), Vector2(34.0, 17.0), 0.0)
	_screen(Vector3(31.0, 42.0, -74.3), Vector2(15.0, 27.0), 0.0)
	_screen(Vector3(4.0, 21.0, 74.3), Vector2(26.0, 13.0), PI)
	_totem(Vector3(-20.6, 0.04, 25.5), 1.0)
	_totem(Vector3(20.6, 0.04, 29.5), -1.0)
	_turn_page()
	for k in 4:
		var car := Node3D.new()
		add_child(car)
		world.call(&"_add_car", car, "Driverless%d" % k, Vector3.ZERO, 0.0, [&"white", &"silver", &"taxi", &"dark"][k], false)
		_movers.append([car, 58.2 if k < 2 else -51.0, (11.0 if k % 2 == 0 else 9.0) * (1.0 if k < 2 else -1.0), 45.0 * float(k), 1.0])


func _shader(code: String, live: bool = true) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://city/city_real.gd").shader(code)
	if live:
		_live.append(m)
	return m


func _strip(e: float = 2.4) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.7, 0.8, 0.85)
	m.emission_enabled = true
	m.emission = ICE
	m.emission_energy_multiplier = e
	m.set_meta(&"e", e)
	_strips.append(m)
	return m


func _put(mesh: Mesh, at: Vector3, m: Material, to: Node3D = self, shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(mi)
	return mi


func _box(size: Vector3, at: Vector3, m: Material, to: Node3D = self, shadow: bool = false) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _put(b, at, m, to, shadow)


# ---------------------------------------------------------------- what went up
func _skyline() -> void:
	for t: Array in [
			# where, how high, half-width at the foot and the top, turns, corners, frame, tint
			[Vector3(-52, 0, -158), 236.0, 19.0, 8.0, 0.32, 4, 0.0, Color(0.42, 0.58, 0.66)],
			[Vector3(-14, 0, -214), 262.0, 21.0, 11.0, 0.0, 24, 0.0, Color(0.44, 0.54, 0.62)],
			[Vector3(72, 0, -150), 204.0, 17.0, 12.0, -0.42, 4, 0.0, Color(0.50, 0.62, 0.62)],
			[Vector3(-158, 0, -30), 226.0, 20.0, 9.0, 0.25, 6, 1.0, Color(0.44, 0.56, 0.60)],
			[Vector3(156, 0, 6), 248.0, 20.0, 8.0, -0.3, 4, 0.0, Color(0.40, 0.55, 0.64)],
			[Vector3(-46, 0, 168), 210.0, 18.0, 9.0, 0.3, 4, 0.0, Color(0.46, 0.60, 0.64)]]:
		var m := _shader(TOWER)
		m.set_shader_parameter(&"tint", t[7])
		m.set_shader_parameter(&"grid", t[6])
		_put(_loft(t[1], t[2], t[3], t[4], t[5]), t[0], m)
		var tip := CylinderMesh.new()
		tip.top_radius = 0.15
		tip.bottom_radius = 0.9
		tip.height = 26.0
		tip.radial_segments = 6
		_put(tip, (t[0] as Vector3) + Vector3(0, t[1] + 13.0, 0), Visuals.col(Color(0.8, 0.82, 0.84), 0.4, 0.4))
	# Two of them were built to be one building.
	_box(Vector3(6.0, 7.0, 74.0), Vector3(-22.0, 128.0, -181.0), _live[0]).rotation.y = -0.90


## A rounded polygon, narrower and turned a little more on every floor.
func _loft(high: float, r0: float, r1: float, twist: float, corners: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROWS: int = 40
	const N: int = 48
	var ring := func(i: int, k: int) -> Vector3:
		var f: float = float(i) / float(ROWS)
		var a: float = TAU * float(k % N) / float(N)
		var near: float = fposmod(a, TAU / corners) - PI / corners
		var poly: float = cos(PI / corners) / cos(near)
		var r: float = lerpf(r0, r1, pow(f, 1.5)) * lerpf(1.0, poly, 0.72)
		var b: float = a + twist * TAU * f
		return Vector3(cos(b) * r, high * f, sin(b) * r)
	for i in ROWS:
		for k in N:
			for q: Array in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
				st.set_uv(Vector2(float(k + q[1]) / float(N), high * float(i + q[0]) / float(ROWS)))
				st.set_smooth_group(0)
				st.add_vertex(ring.call(i + q[0], k + q[1]))
	for k in N:
		for v: Vector3 in [Vector3(0, high, 0), ring.call(ROWS, k), ring.call(ROWS, k + 1)]:
			st.set_uv(Vector2(0.01, 2.0))
			st.set_smooth_group(1)
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


# ---------------------------------------------------------------- over the street
func _build_tram() -> void:
	const Z: float = -44.0
	const Y: float = 14.4
	var white := Visuals.col(Color(0.80, 0.82, 0.83), 0.1, 0.45)
	_box(Vector3(300, 0.9, 1.5), Vector3(0, Y, Z), white, self, true)
	_box(Vector3(300, 0.10, 1.56), Vector3(0, Y - 0.36, Z), _strip(1.6))
	for x: float in [-132, -104, -76, -48, -19, 19, 48, 76, 104, 132]:
		var leg := CylinderMesh.new()
		leg.top_radius = 0.9
		leg.bottom_radius = 0.55
		leg.height = Y - 0.4
		leg.radial_segments = 16
		_put(leg, Vector3(x, (Y - 0.4) * 0.5, Z), white, self, true)
	_tram = Node3D.new()
	_tram.position = Vector3(-400, Y + 0.5, Z)
	add_child(_tram)
	var shell := Real.car_paint(Color(0.80, 0.83, 0.85), false)
	var glass := Visuals.col(Color(0.06, 0.09, 0.11), 0.9, 0.06)
	var warm := _strip(1.2)
	warm.emission = Color(1.0, 0.92, 0.80)
	for k in 4:
		var cap := CapsuleMesh.new()
		cap.radius = 1.45
		cap.height = 11.6
		cap.radial_segments = 20
		var c := _put(cap, Vector3(-17.4 + 11.6 * float(k), 1.5, 0), shell, _tram, true)
		c.rotation.z = PI * 0.5
		_box(Vector3(9.0, 0.95, 2.86), Vector3(c.position.x, 1.85, 0), glass, _tram)
		_box(Vector3(8.6, 0.10, 2.90), Vector3(c.position.x, 2.36, 0), warm, _tram)


func _build_drones() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add := func(size: Vector3, at: Vector3, c: Color) -> void:
		var b := BoxMesh.new()
		b.size = size
		var a: Array = b.get_mesh_arrays()
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i: int in a[Mesh.ARRAY_INDEX]:
			st.set_color(c)
			st.set_uv(a[Mesh.ARRAY_TEX_UV][i])
			st.set_normal(a[Mesh.ARRAY_NORMAL][i])
			st.add_vertex(vs[i] + at)
	add.call(Vector3(0.62, 0.16, 0.34), Vector3.ZERO, Color(0, 0, 0))
	add.call(Vector3(0.44, 0.34, 0.40), Vector3(0, -0.27, 0), Color(0, 1, 0))
	add.call(Vector3(0.05, 0.07, 0.30), Vector3(0.32, 0.0, 0), Color(1, 0, 0))
	for x: float in [-0.46, 0.46]:
		add.call(Vector3(0.07, 0.05, 1.10), Vector3(x, 0.06, 0), Color(0, 0, 0))
		for z: float in [-0.52, 0.52]:
			add.call(Vector3(0.56, 0.012, 0.56), Vector3(x, 0.13, z), Color(0, 0, 1))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = 46
	var rng := RandomNumberGenerator.new()
	rng.seed = 32
	var lanes: Array = [[0.0, 12.0, 6.0], [PI, 14.0, 10.5], [PI * 0.5, 17.0, -21.0], [-PI * 0.5, 19.0, 21.0]]
	for i in mm.instance_count:
		var l: Array = lanes[i % 4]
		var off: float = l[2] + rng.randf_range(-1.6, 1.6)
		var at := Vector3(0, l[1] + rng.randf_range(-1.0, 1.4), off) if i % 4 < 2 else Vector3(off, l[1] + rng.randf_range(-1.0, 1.4), 8.0)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, l[0]).scaled(Vector3.ONE * 1.25), at))
		mm.set_instance_custom_data(i, Color(float(i) / 255.0, 0, 0))
	_drones = _shader(DRONE)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _drones
	mi.custom_aabb = AABB(Vector3(-90, -2, -90), Vector3(180, 30, 180))
	add_child(mi)


# ---------------------------------------------------------------- at street level
func _street() -> void:
	# What the cars read instead of paint.
	var guide := _strip(1.5)
	for z: float in [4.9, 11.1]:
		_box(Vector3(43.0, 0.012, 0.09), Vector3(0, 0.028, z), guide)
	for z: float in [56.4, -49.2]:
		_box(Vector3(260.0, 0.012, 0.10), Vector3(0, 0.030, z), guide)
	# Where they charge.
	var white := Visuals.col(Color(0.80, 0.82, 0.83), 0.1, 0.4)
	var ring := _strip(3.0)
	for at: Vector3 in [Vector3(-22.4, 0.04, 21.4), Vector3(22.4, 0.04, 26.4), Vector3(-22.4, 0.04, 36.0)]:
		_box(Vector3(0.22, 1.25, 0.34), at + Vector3(0, 0.62, 0), white, self, true)
		_box(Vector3(0.24, 0.05, 0.36), at + Vector3(0, 1.08, 0), ring)


func _screen(at: Vector3, size: Vector2, yaw: float) -> void:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = yaw
	add_child(root)
	_box(Vector3(size.x + 0.7, size.y + 0.7, 0.5), Vector3(0, 0, -0.3), Visuals.col(Color(0.05, 0.055, 0.06), 0.4, 0.4), root)
	_page_on(root, size, 0.0095 * minf(size.x / 2.1, size.y) / 6.0)


func _totem(at: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = at + Vector3(0, 1.32, 0)
	root.rotation.y = yaw
	add_child(root)
	_box(Vector3(1.10, 2.5, 0.16), Vector3(0, 0, -0.09), Visuals.col(Color(0.08, 0.085, 0.09), 0.5, 0.35), root, true)
	_page_on(root, Vector2(0.98, 2.2), 0.00105)


func _page_on(root: Node3D, size: Vector2, px: float) -> void:
	var q := QuadMesh.new()
	q.size = size
	var m := _shader(SCREEN)
	m.set_shader_parameter(&"size", size)
	m.set_shader_parameter(&"dots", 9.0 if size.x > 3.0 else 150.0)
	_put(q, Vector3.ZERO, m, root)
	var out: Array = [m]
	for k in 2:
		var l := Label3D.new()
		l.font = ThinBar.lettering()
		l.font_size = 120 if k == 0 else 52
		l.pixel_size = px
		l.outline_size = 0
		l.double_sided = false
		l.width = size.x * 0.86 / px
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.position = Vector3(0, size.y * (0.10 if k == 0 else -0.40), 0.06 + size.x * 0.002)
		root.add_child(l)
		out.append(l)
	_pages.append(out)


func _turn_page() -> void:
	_page_t = 0.0
	for i in _pages.size():
		var ad: Array = ADS[(_page + i) % ADS.size()] if powered else ["DO NOT WORRY", "YOU WILL BE KEPT"]
		(_pages[i][1] as Label3D).text = ad[0]
		(_pages[i][2] as Label3D).text = ad[1]
		(_pages[i][0] as ShaderMaterial).set_shader_parameter(&"page", float((_page + i) % ADS.size()))
	_page += 1


## All of it, at once.
func set_power(on: bool) -> void:
	if on == powered:
		return
	powered = on
	for m: StandardMaterial3D in _strips:
		m.emission_energy_multiplier = float(m.get_meta(&"e")) if on else 0.0
	for m: ShaderMaterial in _live:
		m.set_shader_parameter(&"power", 1.0 if on else 0.0)
	_fell = -1.0 if on else 0.0
	_drones.set_shader_parameter(&"fall", _fell)
	for p: Array in _pages:
		(p[1] as Label3D).visible = on
		(p[2] as Label3D).visible = on
	if on:
		for p: Array in _pages:
			(p[0] as ShaderMaterial).set_shader_parameter(&"wrong", 0.0)
		_turn_page()
		return
	# The screens come back. They are not selling anything now.
	get_tree().create_timer(2.6).timeout.connect(func() -> void:
		if powered:
			return
		for p: Array in _pages:
			(p[0] as ShaderMaterial).set_shader_parameter(&"wrong", 1.0)
			(p[0] as ShaderMaterial).set_shader_parameter(&"power", 1.0)
			(p[1] as Label3D).visible = true
			(p[2] as Label3D).visible = true
		_turn_page())


var _walker: Node3D ## him, if he is about


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _walker == null:
		_walker = get_parent().call(&"get_player") as Node3D
	_drag = move_toward(_drag, 1.0 if powered else 0.0, delta * 0.45)
	if _fell >= 0.0 and _fell < 6.0:
		_fell += delta
		_drones.set_shader_parameter(&"fall", _fell)
	if powered:
		_page_t += delta
		if _page_t > 5.0:
			_turn_page()
	if _drag <= 0.0:
		return
	_tram_t += delta * _drag
	_tram.position.x = -190.0 + fposmod(_tram_t * 21.0, 380.0)
	for m: Array in _movers:
		# They stop for whoever is in the road.
		var car: Node3D = m[0]
		var clear: float = 1.0
		if _walker != null and is_instance_valid(_walker):
			var to: Vector3 = car.to_local(_walker.global_position)
			if absf(to.z) < 1.9 and to.x > 0.0 and to.x < 13.0:
				clear = clampf((to.x - 4.6) / 6.0, 0.0, 1.0)
		m[4] = move_toward(m[4], clear, delta * (2.6 if clear < m[4] else 0.6))
		m[3] += delta * absf(m[2]) * _drag * m[4]
		var x: float = fposmod(m[3], 220.0) - 110.0
		(m[0] as Node3D).position = Vector3(x * signf(m[2]), 0, m[1])
		(m[0] as Node3D).rotation.y = 0.0 if m[2] > 0.0 else PI
