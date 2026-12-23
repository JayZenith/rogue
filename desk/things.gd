extends RefCounted
## What is in the rooms: scanned furniture and surfaces (Poly Haven, CC0), and
## the few things that are only his.

const Room = preload("res://effects_shared/room.gd")
const DIR: String = "res://desk/things/"

static var _mats: Dictionary = {}


## A real surface, laid on by position so any box can wear it.
static func skin(name: String, tint: Color, metres: float, bump: float = 1.0, rough: float = 1.0) -> StandardMaterial3D:
	var id: String = "%s %s %s" % [name, tint, metres]
	if _mats.has(id):
		return _mats[id]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(DIR + "tex/%s_diff.jpg" % name)
	m.albedo_color = tint
	m.roughness_texture = load(DIR + "tex/%s_rough.jpg" % name)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.roughness = rough
	m.normal_enabled = true
	m.normal_texture = load(DIR + "tex/%s_nor.jpg" % name)
	m.normal_scale = bump
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE / metres
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[id] = m
	return m


static func put(to: Node3D, name: String, at: Vector3, yaw: float = 0.0, size: Vector3 = Vector3.ONE, tint: Color = Color.WHITE) -> Node3D:
	var n := (load(DIR + "%s/%s.gltf" % [name, name]) as PackedScene).instantiate() as Node3D
	n.position = at
	n.rotation.y = yaw
	n.scale = size
	to.add_child(n)
	if tint != Color.WHITE:
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var m := (mi.mesh.surface_get_material(i) as BaseMaterial3D).duplicate() as BaseMaterial3D
				m.albedo_color = tint
				mi.set_surface_override_material(i, m)
	return n


## Cloth over something: a sheet with folds in it, falling at the edges.
static func cloth(to: Node3D, size: Vector2, at: Vector3, m: Material, fold: float, drop: float, seed_: int) -> MeshInstance3D:
	var no := FastNoiseLite.new()
	no.seed = seed_
	no.frequency = 1.3
	no.domain_warp_enabled = true
	no.domain_warp_amplitude = 0.35
	no.domain_warp_frequency = 1.1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 64
	for j in n + 1:
		for i in n + 1:
			var u := Vector2(float(i) / n, float(j) / n) * 2.0 - Vector2.ONE
			var p := Vector2(u.x * size.x, u.y * size.y) * 0.5
			var ridge: float = 1.0 - absf(no.get_noise_2d(p.x * 1.6, p.y * 1.6)) * 2.2
			var y: float = fold * (pow(maxf(ridge, 0.0), 3.0) + 0.5 * no.get_noise_2d(p.x * 0.7 + 9.0, p.y * 0.7))
			var e: float = maxf(smoothstep(0.86, 1.0, absf(u.x)), smoothstep(0.92, 1.0, absf(u.y)))
			y -= drop * e * e
			st.set_uv(Vector2(i, j) / float(n))
			st.set_smooth_group(0)
			st.add_vertex(Vector3(p.x + 0.012 * sin(p.y * 21.0) * e, y, p.y + 0.012 * sin(p.x * 19.0) * e))
	for j in n:
		for i in n:
			var a: int = j * (n + 1) + i
			for k: int in [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]:
				st.add_index(k)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.position = at
	to.add_child(mi)
	return mi


## Slept on.
static func pillow(to: Node3D, size: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var no := FastNoiseLite.new()
	no.seed = 11
	no.frequency = 3.2
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 40
	for side: float in [1.0, -1.0]:
		for j in n + 1:
			for i in n + 1:
				var u := Vector2(float(i) / n, float(j) / n) * 2.0 - Vector2.ONE
				var full: float = pow(maxf((1.0 - pow(absf(u.x), 3.5)) * (1.0 - pow(absf(u.y), 3.5)), 0.0), 0.55)
				# Corners stick out; the middle of each edge is pulled in.
				var p := Vector2(u.x * (1.0 - 0.07 * (1.0 - u.y * u.y) * absf(u.x)), u.y * (1.0 - 0.09 * (1.0 - u.x * u.x) * absf(u.y)))
				var crease: float = absf(no.get_noise_2d(u.x * 0.9, u.y * 0.9)) * 0.22 * smoothstep(0.0, 0.5, full)
				var head: float = 0.30 * exp(-u.length_squared() * 3.5) if side > 0.0 else 0.0
				st.set_uv(Vector2(i, j) / float(n))
				st.set_smooth_group(0)
				st.add_vertex(Vector3(p.x * size.x * 0.5, side * size.y * 0.5 * (full - crease - head * full), p.y * size.z * 0.5))
	for q in 2:
		for j in n:
			for i in n:
				var a: int = q * (n + 1) * (n + 1) + j * (n + 1) + i
				var t: Array = [a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1]
				if q == 1:
					t.reverse()
				for k: int in t:
					st.add_index(k)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.position = at
	to.add_child(mi)
	return mi


## Hung up by the ribbon, the way they were on his wall.
static func medals(to: Node3D, at: Vector3, yaw: float) -> void:
	var on := Node3D.new()
	on.position = at
	on.rotation.y = yaw
	to.add_child(on)
	var tone: Array = [[Color(0.40, 0.02, 0.03), Color(0.62, 0.61, 0.58), Color(0.03, 0.06, 0.28)], [Color(0.03, 0.09, 0.36)], [Color(0.62, 0.61, 0.58), Color(0.36, 0.02, 0.03)]]
	var rod := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.006
	c.bottom_radius = 0.006
	c.height = 0.42
	rod.mesh = c
	rod.rotation.z = PI * 0.5
	rod.position.z = 0.03
	rod.material_override = _plain(Color(0.05, 0.05, 0.055), 0.4, 0.8)
	on.add_child(rod)
	for k in 3:
		var hang := Node3D.new()
		hang.position = Vector3(-0.12 + 0.12 * k, 0.0, 0.035 + 0.004 * k)
		hang.rotation.z = [0.03, -0.02, 0.045][k]
		on.add_child(hang)
		var long: float = [0.36, 0.43, 0.33][k]
		var cols: Array = tone[k]
		for s: float in [-1.0, 1.0]:
			for q in cols.size():
				var w: float = 0.030 / cols.size()
				var b := BoxMesh.new()
				b.size = Vector3(w, long, 0.0012)
				var mi := MeshInstance3D.new()
				mi.mesh = b
				mi.material_override = _plain(cols[q], 0.7, 0.0)
				mi.rotation.z = s * 0.055
				mi.position = Vector3(s * 0.011 + (q - (cols.size() - 1) * 0.5) * w, -long * 0.5, 0.002 * s)
				hang.add_child(mi)
		var d := CylinderMesh.new()
		d.top_radius = 0.031
		d.bottom_radius = 0.031
		d.height = 0.005
		var rim := TorusMesh.new()
		rim.inner_radius = 0.027
		rim.outer_radius = 0.033
		for me: Mesh in [d, rim]:
			var disc := MeshInstance3D.new()
			disc.mesh = me
			disc.rotation.x = PI * 0.5
			disc.position = Vector3(0, -long - 0.028, 0.002)
			disc.material_override = _plain([Color(0.30, 0.17, 0.08), Color(0.52, 0.53, 0.55), Color(0.58, 0.40, 0.13)][k], 0.38, 0.35)
			hang.add_child(disc)


## Something to drink out of.
static func mug(to: Node3D, at: Vector3, col: Color, yaw: float, r: float = 0.040, h: float = 0.092) -> void:
	var on := Node3D.new()
	on.position = at
	on.rotation.y = yaw
	to.add_child(on)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line: Array = [Vector2(0, 0), Vector2(r * 0.80, 0), Vector2(r * 0.95, 0.006), Vector2(r, h * 0.5), Vector2(r, h - 0.002), Vector2(r - 0.002, h), Vector2(r - 0.004, h - 0.002), Vector2(r - 0.004, h * 0.2), Vector2(0, h * 0.16)]
	for i in 33:
		var a: float = TAU * float(i) / 32.0
		for p: Vector2 in line:
			st.set_smooth_group(0)
			st.add_vertex(Vector3(sin(a) * p.x, p.y, cos(a) * p.x))
	for i in 32:
		for j in line.size() - 1:
			var a: int = i * line.size() + j
			for k: int in [a, a + 1, a + line.size(), a + 1, a + line.size() + 1, a + line.size()]:
				st.add_index(k)
	st.generate_normals()
	var cup := MeshInstance3D.new()
	cup.mesh = st.commit()
	var glaze := _plain(col, 0.22, 0.0)
	glaze.cull_mode = BaseMaterial3D.CULL_DISABLED
	cup.material_override = glaze
	on.add_child(cup)
	var t := TorusMesh.new()
	t.inner_radius = 0.018
	t.outer_radius = 0.027
	var ear := MeshInstance3D.new()
	ear.mesh = t
	ear.material_override = glaze
	ear.rotation.x = PI * 0.5
	ear.scale = Vector3(0.9, 1, 1.15)
	ear.position = Vector3(r + 0.008, h * 0.52, 0)
	on.add_child(ear)
	var c := CylinderMesh.new()
	c.top_radius = r - 0.004
	c.bottom_radius = r - 0.004
	c.height = 0.001
	var coffee := MeshInstance3D.new()
	coffee.mesh = c
	coffee.position.y = h * 0.80
	coffee.material_override = _plain(Color(0.035, 0.016, 0.008), 0.08, 0.0)
	on.add_child(coffee)


## A wire that is not straight.
static func wire(to: Node3D, from: Vector3, until: Vector3, sag: float, r: float = 0.0032) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 14
	var at := func(k: int) -> Vector3:
		var f: float = float(k) / n
		return from.lerp(until, f) - Vector3(0, sag * 4.0 * f * (1.0 - f), 0) + Vector3(0.02 * sin(f * 9.0), 0, 0.012 * sin(f * 7.0 + 1.0))
	for k in n:
		var a: Vector3 = at.call(k)
		var b: Vector3 = at.call(k + 1)
		var x: Vector3 = (b - a).cross(Vector3(0.3, 0.2, 1.0)).normalized() * r
		var y: Vector3 = (b - a).cross(x).normalized() * r
		for i in 6:
			var p: Vector3 = x * cos(TAU * i / 6.0) + y * sin(TAU * i / 6.0)
			var q: Vector3 = x * cos(TAU * (i + 1) / 6.0) + y * sin(TAU * (i + 1) / 6.0)
			for v: Array in [[a, p], [b, p], [a, q], [a, q], [b, p], [b, q]]:
				st.set_normal((v[1] as Vector3).normalized())
				st.add_vertex((v[0] as Vector3) + (v[1] as Vector3))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := _plain(Color(0.02, 0.02, 0.022), 0.55, 0.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	to.add_child(mi)


static func _plain(c: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if rough > 0.1:
		Room.wear(m, 0.30, 0.25)
	return m


## Seventy odd keys, each the width it really is.
static func keyboard(to: Node3D, at: Vector3) -> void:
	var k := Node3D.new()
	k.position = at
	to.add_child(k)
	var case := StandardMaterial3D.new()
	case.albedo_color = Color(0.055, 0.056, 0.062)
	case.roughness = 0.42
	case.metallic = 0.5
	Room.wear(case, 0.25, 0.25)
	var slab := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.374, 0.013, 0.139)
	slab.mesh = b
	slab.material_override = case
	slab.position.y = 0.0075
	k.add_child(slab)
	var caps := SurfaceTool.new()
	caps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u: float = 0.0245
	var rows: Array = [
		[["`", 1], ["1", 1], ["2", 1], ["3", 1], ["4", 1], ["5", 1], ["6", 1], ["7", 1], ["8", 1], ["9", 1], ["0", 1], ["-", 1], ["=", 1], ["", 1.6]],
		[["", 1.5], ["Q", 1], ["W", 1], ["E", 1], ["R", 1], ["T", 1], ["Y", 1], ["U", 1], ["I", 1], ["O", 1], ["P", 1], ["[", 1], ["]", 1], ["", 1.1]],
		[["", 1.8], ["A", 1], ["S", 1], ["D", 1], ["F", 1], ["G", 1], ["H", 1], ["J", 1], ["K", 1], ["L", 1], [";", 1], ["'", 1], ["", 1.8]],
		[["", 2.3], ["Z", 1], ["X", 1], ["C", 1], ["V", 1], ["B", 1], ["N", 1], ["M", 1], [",", 1], [".", 1], ["/", 1], ["", 2.3]],
		[["", 1.3], ["", 1.3], ["", 1.3], ["", 6.0], ["", 1.56], ["", 1.57], ["", 1.57]]]
	for r in 5:
		var x: float = -7.3 * u
		for key: Array in rows[r]:
			var w: float = float(key[1]) * u
			var c := Vector3(x + w * 0.5, 0.014, (float(r) - 2.0) * u)
			_keycap(caps, c, Vector2(w * 0.5 - 0.0012, u * 0.5 - 0.0012), Vector2(w * 0.5 - 0.0036, u * 0.5 - 0.0040), 0.0066)
			x += w
			if key[0] == "":
				continue
			var l := Label3D.new()
			l.text = key[0]
			l.font_size = 48
			l.pixel_size = 0.00016
			l.outline_size = 0
			l.shaded = true
			l.modulate = Color(0.72, 0.73, 0.76)
			l.rotation.x = -PI * 0.5
			l.position = c + Vector3(-0.002, 0.0069, -0.0015)
			l.visibility_range_end = 1.0
			k.add_child(l)
	caps.generate_normals()
	var worn := StandardMaterial3D.new()
	worn.albedo_color = Color(0.105, 0.107, 0.116)
	worn.roughness = 0.55
	Room.wear(worn, 0.2, 0.2)
	var mi := MeshInstance3D.new()
	mi.mesh = caps.commit()
	mi.material_override = worn
	k.add_child(mi)


static func _keycap(st: SurfaceTool, c: Vector3, low: Vector2, top: Vector2, h: float) -> void:
	var p: Array[Vector3] = []
	for e: Array in [[low, 0.0], [top, h]]:
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			p.append(c + Vector3(q.x * (e[0] as Vector2).x, float(e[1]), q.y * (e[0] as Vector2).y))
	st.set_smooth_group(-1)
	for f: Array in [[4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(p[f[i]])


## The same, for a surface that lives somewhere else.
static func surface(path: String, tint: Color, metres: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path + "_diff.jpg")
	m.albedo_color = tint
	m.roughness_texture = load(path + "_rough.jpg")
	m.normal_enabled = true
	m.normal_texture = load(path + "_nor.jpg")
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE / metres
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


## One bough of a fir, a metre long down -z, needles all round it.
static func sprig() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for k in 46:
		var f: float = float(k) / 46.0
		var root := Vector3(0, 0, -f)
		var a: float = rng.randf_range(-0.55, 0.55) + (0.0 if k % 2 == 0 else PI) + (PI * 0.5 if k % 7 == 0 else 0.0)
		var side := Vector3(cos(a), sin(a) * 0.8, 0)
		var tip: Vector3 = root + side * (0.075 * (1.0 - 0.45 * f)) + Vector3(0, 0, -0.16)
		var w: Vector3 = side.cross(Vector3.BACK).normalized() * 0.0045 + Vector3(0, 0, 0.018)
		st.set_normal((side + Vector3(0, 0.7, 0)).normalized())
		for v: Vector3 in [root - w, root + w, tip]:
			st.add_vertex(v)
	for q: Array in [[Vector3(-0.005, 0, 0), Vector3(0.005, 0, 0)], [Vector3(0, -0.005, 0), Vector3(0, 0.005, 0)]]:
		st.set_normal(Vector3.UP)
		for v: Vector3 in [q[0], q[1], Vector3(0, 0, -1)]:
			st.add_vertex(v)
	return st.commit()


## December: a trunk, and what is left of the rest.
static func bare_trees(to: Node3D, at: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for p: Vector3 in at:
		_limb(st, rng, p, Vector3(rng.randf_range(-0.05, 0.05), 1, 0).normalized(), 2.3, 0.085, 0)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.105, 0.085, 0.072)
	m.roughness = 1.0
	mi.material_override = m
	to.add_child(mi)


static func _limb(st: SurfaceTool, rng: RandomNumberGenerator, from: Vector3, way: Vector3, long: float, thick: float, deep: int) -> void:
	var to: Vector3 = from + way * long
	var u: Vector3 = way.cross(Vector3(0.3, 0.1, 1)).normalized()
	var v: Vector3 = way.cross(u)
	var n: int = 7 if deep == 0 else (5 if deep < 3 else 3)
	for i in n:
		var a: Vector3 = u * cos(TAU * i / n) + v * sin(TAU * i / n)
		var b: Vector3 = u * cos(TAU * (i + 1) / n) + v * sin(TAU * (i + 1) / n)
		for q: Vector3 in [from + a * thick, to + a * thick * 0.68, to + b * thick * 0.68, from + a * thick, to + b * thick * 0.68, from + b * thick]:
			st.add_vertex(q)
	if deep >= 5:
		return
	for k in (4 if deep == 0 else 3 if deep < 3 else 2):
		var turn: float = TAU * (float(k) / 3.0) + rng.randf() * 1.4
		var d: Vector3 = (way + (u * cos(turn) + v * sin(turn)) * rng.randf_range(0.42, 0.85) + Vector3(0, 0.12, 0)).normalized()
		_limb(st, rng, to - way * long * 0.18 * float(k % 2), d, long * rng.randf_range(0.55, 0.75), thick * 0.62, deep + 1)

