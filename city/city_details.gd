extends RefCounted
## Everyday-city dressing: shopfronts, fire escapes, rooftop plant, traffic
## signals, kerbside clutter, litter, steam, distant smoke and birds. Purely
## visual (no colliders). Parts on destructible towers hang off the tier's
## visual root, so they come down with it.

const Visuals = preload("res://city/city_visuals.gd")
const Real = preload("res://city/city_real.gd")
const SHOPS: Array[Array] = [
	["CORNER DELI", Color(0.05, 0.22, 0.10)], ["MADE BY HAND", Color(0.16, 0.09, 0.05)], ["LAUNDROMAT", Color(0.05, 0.12, 0.32)],
	["SLICE HOUSE", Color(0.42, 0.04, 0.03)], ["PAPER BOOKS", Color(0.09, 0.09, 0.10)], ["GENE PHARMACY", Color(0.03, 0.25, 0.22)],
	["HARDWARE", Color(0.42, 0.17, 0.02)], ["NOODLE BAR", Color(0.30, 0.03, 0.07)], ["OPTICIAN", Color(0.12, 0.12, 0.16)],
	["FLOWERS", Color(0.20, 0.08, 0.22)], ["BAKERY", Color(0.36, 0.22, 0.08)], ["ROBOT REPAIR", Color(0.04, 0.14, 0.24)]]

static var _shop_i: int = 0


## Merges many boxes / tubes into one mesh per material (one draw call each).
class Batch:
	var tools: Dictionary = {}
	func add(mesh: Mesh, mat: Material, xf: Transform3D) -> void:
		if not tools.has(mat):
			tools[mat] = SurfaceTool.new()
			(tools[mat] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
		(tools[mat] as SurfaceTool).append_from(mesh, 0, xf)
	func box(size: Vector3, mat: Material, xf: Transform3D) -> void:
		var b := BoxMesh.new()
		b.size = size
		add(b, mat, xf)
	func tube(r0: float, r1: float, h: float, mat: Material, xf: Transform3D, segs: int = 10) -> void:
		var c := CylinderMesh.new()
		c.bottom_radius = r0
		c.top_radius = r1
		c.height = h
		c.radial_segments = segs
		c.rings = 1
		add(c, mat, xf)
	func flush(parent: Node3D, node_name: String, shadow: bool) -> void:
		for mat in tools:
			var mi := MeshInstance3D.new()
			mi.name = node_name
			mi.mesh = (tools[mat] as SurfaceTool).commit()
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)


static func _at(b: Basis, p: Vector3) -> Transform3D:
	return Transform3D(b, p)


static func _shader_mat(file: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://city/real/" + file)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


# ---------------------------------------------------------------------------
# Destructible towers
# ---------------------------------------------------------------------------
## `world_pos` is the tier centre in world space (the facade grid is in world
## space, so window-mounted parts can line up with the drawn windows).
static func dress_tier(root: Node3D, size: Vector3, tier: int, variant: int, arena_dir: Vector3, world_pos: Vector3) -> void:
	var faces: Array[Vector3] = [Vector3(signf(arena_dir.x), 0, 0), Vector3(0, 0, signf(arena_dir.z) if absf(arena_dir.z) > 0.01 else 1.0)]
	var main_x: bool = absf(arena_dir.x) > absf(arena_dir.z)
	if tier == 0:
		for i in 2:
			_shops(root, size, faces[i], (i == 0) == main_x)
	var p: Dictionary = Visuals.FACADE_PALETTES[variant]
	if float(p.get("glassy", 0.0)) < 0.5:
		_window_units(root, size, faces, p, world_pos, tier)
	if variant != 3 and tier > 0:
		_ledge(root, size, faces)
	if variant == 3:
		_fire_escape(root, size, faces[1], float(p["floor_h"]), world_pos)


## Something growing on every setback, where there used to be gravel.
static func _ledge(root: Node3D, size: Vector3, faces: Array[Vector3]) -> void:
	for n in faces:
		var wide: float = size.x if absf(n.z) > 0.5 else size.z
		var deep: float = (size.z if absf(n.z) > 0.5 else size.x) * 0.5
		_planting(root, _at(Basis(Vector3.UP.cross(n), Vector3.UP, n), n * (deep + 0.45) + Vector3(0, -size.y * 0.5, 0)), wide * 0.92)


static func _planting(root: Node3D, at: Transform3D, wide: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Real.hedge(Vector3(3.0, 0.9, 0.7))
	mm.instance_count = maxi(int(wide / 2.8), 1)
	for k in mm.instance_count:
		var f: float = (float(k) + 0.5) / float(mm.instance_count) - 0.5
		mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(1, 0.8 + 0.5 * fposmod(float(k) * 0.618, 1.0), 1)), Vector3(f * wide, 0, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Planting"
	mi.add_to_group(&"planting")
	mi.multimesh = mm
	mi.material_override = Real.leaves(Color(1.05, 0.95, 0.85))
	mi.transform = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


## A roof that feeds the building under it.
static func living_roof(root: Node3D, size: Vector3) -> void:
	var top: float = size.y * 0.5
	for s: Array in [[Vector3(0, 0, 1), size.x, size.z], [Vector3(0, 0, -1), size.x, size.z], [Vector3(1, 0, 0), size.z, size.x], [Vector3(-1, 0, 0), size.z, size.x]]:
		var n: Vector3 = s[0]
		_planting(root, _at(Basis(Vector3.UP.cross(n), Vector3.UP, n), n * (float(s[2]) * 0.5 - 0.65) + Vector3(0, top + 0.35, 0)), float(s[1]) * 0.9)
	var cell: Material = Visuals.col(Color(0.018, 0.035, 0.085), 0.6, 0.10)
	var bt := Batch.new()
	for k in 3:
		bt.box(Vector3(size.x * 0.55, 0.07, 1.7), cell, _at(Basis(Vector3.RIGHT, 0.42), Vector3(-size.x * 0.05, top + 3.7, size.z * (-0.18 + 0.19 * float(k)))))
	bt.flush(root, "Solar", true)


static func _shops(root: Node3D, size: Vector3, n: Vector3, has_door: bool) -> void:
	var b := Basis(Vector3.UP.cross(n), Vector3.UP, n)
	var width: float = size.x if absf(n.z) > 0.5 else size.z
	var depth: float = (size.z if absf(n.z) > 0.5 else size.x) * 0.5
	var gap: float = 2.7 if has_door else 0.25
	var w: float = width * 0.5 - gap - 0.5
	var ground: float = -size.y * 0.5
	var steel: Material = Visuals.col(Color(0.10, 0.10, 0.11), 0.6, 0.45)
	var bt := Batch.new()
	for s in [-1.0, 1.0]:
		var shop: Array = SHOPS[_shop_i % SHOPS.size()]
		_shop_i += 1
		var cx: float = s * (gap + w * 0.5)
		var tint: Color = shop[1]
		var fascia: Material = Visuals.col(tint.darkened(0.25), 0.1, 0.5)
		bt.box(Vector3(w, 0.72, 0.16), fascia, _at(b, b * Vector3(cx, ground + 3.86, depth + 0.10)))
		bt.box(Vector3(w + 0.1, 0.07, 0.24), steel, _at(b, b * Vector3(cx, ground + 4.25, depth + 0.12)))
		var label := Label3D.new()
		label.text = shop[0]
		label.font_size = 96
		label.pixel_size = 0.0052
		label.outline_size = 0
		label.modulate = Color(0.95, 0.92, 0.84)
		label.shaded = true
		label.double_sided = false
		label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		label.transform = _at(b, b * Vector3(cx, ground + 3.86, depth + 0.20))
		label.visibility_range_end = 90.0
		root.add_child(label)
		if _shop_i % 3 != 0:
			var fabric := _shader_mat("awning.gdshader", {&"a": tint, &"b": Color(0.80, 0.77, 0.70) if _shop_i % 2 == 0 else tint.darkened(0.2)})
			var aw := MeshInstance3D.new()
			aw.name = "Awning"
			aw.mesh = _awning_mesh(w * 0.94)
			aw.material_override = fabric
			aw.transform = _at(b, b * Vector3(cx, ground + 3.42, depth + 0.12))
			root.add_child(aw)
		else:
			# Projecting blade sign instead.
			var at: Vector3 = b * Vector3(cx + s * w * 0.42, ground + 4.9, depth + 0.65)
			bt.box(Vector3(0.10, 0.9, 0.9), fascia, _at(b, at))
			bt.box(Vector3(0.05, 0.05, 1.2), steel, _at(b, at + Vector3(0, 0.5, 0) - n * 0.1))
	bt.flush(root, "Shopfront", true)


## Sloped canvas with a scalloped front valance; hangs from its top back edge.
static func _awning_mesh(w: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prof: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.7, -0.26), Vector2(1.35, -0.62)]
	var n: int = maxi(int(w * 3.2), 4)
	for i in n:
		var x0: float = -w * 0.5 + w * float(i) / float(n)
		var x1: float = -w * 0.5 + w * float(i + 1) / float(n)
		for k in 3:
			var a: Vector2 = prof[k]
			var c: Vector2 = prof[k + 1] if k < 2 else Vector2(1.36, -0.86 - 0.06 * float(i % 2))
			var nn := Vector3(0, c.x - a.x, a.y - c.y).normalized()
			for v in [Vector3(x0, a.y, a.x), Vector3(x1, a.y, a.x), Vector3(x1, c.y, c.x), Vector3(x0, a.y, a.x), Vector3(x1, c.y, c.x), Vector3(x0, c.y, c.x)]:
				st.set_normal(nn)
				st.add_vertex(v)
	return st.commit()


## Air-conditioners sitting in real window openings.
static func _window_units(root: Node3D, size: Vector3, faces: Array[Vector3], p: Dictionary, wp: Vector3, tier: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(wp.x * 7.0 + wp.z * 13.0)) + tier
	var shell: Material = Visuals.col(Color(0.52, 0.51, 0.47), 0.1, 0.65)
	var dark: Material = Visuals.col(Color(0.06, 0.06, 0.06), 0.2, 0.8)
	var ww: float = p["win_w"]
	var fh: float = p["floor_h"]
	var bt := Batch.new()
	for n in faces:
		var xface: bool = absf(n.x) > 0.5
		var fid: float = (1.37 if n.x > 0.0 else 2.71) if xface else (4.13 if n.z > 0.0 else 5.57)
		var half: float = (size.z if xface else size.x) * 0.5
		var depth: float = (size.x if xface else size.z) * 0.5
		var b := Basis(Vector3.UP.cross(n), Vector3.UP, n)
		var uc: float = wp.z if xface else wp.x
		var y0: float = maxf(wp.y - size.y * 0.5, 5.2)
		for fl in range(int(ceil(y0 / fh)), int((wp.y + size.y * 0.5 - 1.5) / fh)):
			for c in range(int(ceil((uc - half) / ww + fid + float(p["seed"]))), int((uc + half) / ww + fid + float(p["seed"]))):
				if rng.randf() > 0.13:
					continue
				var u: float = (float(c) + 0.31 - fid - float(p["seed"])) * ww - uc
				if absf(u) > half - 0.8:
					continue
				var pos := Vector3(0, (float(fl) + 0.24) * fh + 0.21 - wp.y, 0) + (Vector3(0, 0, u) if xface else Vector3(u, 0, 0)) + n * (depth + 0.12)
				bt.box(Vector3(0.62, 0.40, 0.5), shell, _at(b, pos))
				bt.box(Vector3(0.52, 0.30, 0.02), dark, _at(b, pos + n * 0.255))
	bt.flush(root, "WindowAC", true)


static func _fire_escape(root: Node3D, size: Vector3, n: Vector3, fh: float, wp: Vector3) -> void:
	var iron: Material = Visuals.col(Color(0.035, 0.035, 0.04), 0.5, 0.6)
	var b := Basis(Vector3.UP.cross(n), Vector3.UP, n)
	var depth: float = size.z * 0.5
	var bt := Batch.new()
	var w: float = 4.6
	for side in [-0.27, 0.27]:
		var ox: float = size.x * side
		for fl in range(int(ceil(maxf(wp.y - size.y * 0.5, 4.6) / fh)), int((wp.y + size.y * 0.5 - 0.5) / fh) + 1):
			var y: float = float(fl) * fh + 0.35 - wp.y
			for k in 7:
				bt.box(Vector3(w, 0.03, 0.10), iron, _at(b, b * Vector3(ox, y, depth + 0.14 + float(k) * 0.17)))
			for r in [0.5, 0.95]:
				bt.box(Vector3(w, 0.035, 0.035), iron, _at(b, b * Vector3(ox, y + r, depth + 1.22)))
				for e in [-0.5, 0.5]:
					bt.box(Vector3(0.035, 0.035, 1.2), iron, _at(b, b * Vector3(ox + w * e, y + r, depth + 0.62)))
			for k in 12:
				bt.box(Vector3(0.02, 0.95, 0.02), iron, _at(b, b * Vector3(ox - w * 0.5 + w * float(k) / 11.0, y + 0.47, depth + 1.22)))
			# Stair run up to the next landing.
			if y + fh < size.y * 0.5:
				var d: float = 1.0 if fl % 2 == 0 else -1.0
				var ang: float = atan2(fh, 2.9)
				for rz in [0.55, 1.05]:
					bt.box(Vector3(fh / sin(ang), 0.12, 0.03), iron, _at(b * Basis(Vector3.BACK, ang * d), b * Vector3(ox, y + fh * 0.5, depth + rz)))
				for k in 11:
					var t: float = (float(k) + 0.5) / 11.0
					bt.box(Vector3(0.22, 0.025, 0.5), iron, _at(b, b * Vector3(ox + (t - 0.5) * 2.9 * d, y + fh * t, depth + 0.8)))
	bt.flush(root, "FireEscape", true)


## Timber water tank on a steel frame, origin on the roof surface.
static func water_tank(root: Node3D, pos: Vector3, k: float) -> void:
	var wood: Material = Real.solid("bark_platanus", Color(0.62, 0.48, 0.38), 1.4)
	var steel: Material = Visuals.col(Color(0.09, 0.09, 0.10), 0.5, 0.6)
	var bt := Batch.new()
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			bt.box(Vector3(0.14, 2.4, 0.14) * k, steel, _at(Basis(), pos + Vector3(x, 1.2, z) * k))
	for a in [0.0, PI * 0.5]:
		for z in [-1.0, 1.0]:
			bt.box(Vector3(2.9, 0.07, 0.07) * k, steel, _at(Basis(Vector3.UP, a) * Basis(Vector3.BACK, 0.75), pos + Basis(Vector3.UP, a) * Vector3(0, 1.2, z) * k))
	bt.box(Vector3(2.7, 0.16, 2.7) * k, steel, _at(Basis(), pos + Vector3(0, 2.45, 0) * k))
	bt.tube(1.4 * k, 1.3 * k, 2.7 * k, wood, _at(Basis(), pos + Vector3(0, 3.9, 0) * k), 20)
	for h in [2.9, 3.5, 4.1, 4.7]:
		bt.tube(1.43 * k, 1.43 * k, 0.05 * k, steel, _at(Basis(), pos + Vector3(0, h, 0) * k), 20)
	bt.tube(1.55 * k, 0.05 * k, 0.9 * k, steel, _at(Basis(), pos + Vector3(0, 5.7, 0) * k), 20)
	bt.flush(root, "WaterTank", true)


# ---------------------------------------------------------------------------
# Street level + sky
# ---------------------------------------------------------------------------
static func build_street(world: Node3D, tree_spots: Array) -> void:
	var root := Node3D.new()
	root.name = "StreetLife"
	world.add_child(root)
	for t in [[Vector3(-22.3, 0, 14.5), -1.0, 1.0], [Vector3(22.3, 0, 14.5), -1.0, -1.0], [Vector3(-21.4, 0, 0.9), 1.0, 1.0], [Vector3(21.4, 0, 0.9), 1.0, -1.0]]:
		_traffic_signal(root, t[0], t[1], t[2])
	for m in [Vector3(-6.0, 0.0, 6.0), Vector3(9.5, 0.0, 10.2), Vector3(29.0, 0.0, 6.2), Vector3(-34.0, 0.0, 10.0), Vector3(4.0, 0.0, 50.4)]:
		Real.prop(root, "water_manhole_cover", [], Transform3D(Basis(Vector3.UP, m.x), m))
	for c in [[Vector3(21.0, 0.05, 31.6), 0.2], [Vector3(20.9, 0.05, 34.0), 1.4], [Vector3(-20.9, 0.05, 31.4), 2.4], [Vector3(-21.0, 0.05, 33.6), 0.9]]:
		Real.prop(root, "outdoor_table_chair_set_01", [], Transform3D(Basis(Vector3.UP, c[1]), c[0]))
	for g in [Vector3(-22.3, 0.05, 28.0), Vector3(-21.8, 0.05, 28.4), Vector3(-22.4, 0.05, 28.7), Vector3(14.9, 0.05, 15.7), Vector3(22.4, 0.05, 23.2)]:
		Real.prop(root, "trashbag", [], Transform3D(Basis(Vector3.UP, g.x * 9.0 + g.z), g))
	for g in [Vector3(-22.3, 0.05, 24.9), Vector3(-21.8, 0.05, 25.2), Vector3(20.6, 0.05, 38.0), Vector3(20.4, 0.05, 37.4)]:
		Real.prop(root, "cardboard_box_01", [], Transform3D(Basis(Vector3.UP, g.x * 5.0 + g.z), g))
	for g in [[Vector3(22.5, 0.05, 19.6), -PI * 0.5], [Vector3(-22.5, 0.05, 19.0), PI * 0.5]]:
		Real.prop(root, "utility_box_02", [], Transform3D(Basis(Vector3.UP, g[1]), g[0]))
	_litter(root, tree_spots)
	_birds(root)
	for s in [Vector3(-6.0, 0.1, 6.0), Vector3(29.0, 0.1, 6.2), Vector3(4.0, 0.1, 50.4)]:
		_plume(root, "ManholeSteam", s, 22, 3.6, 0.5, 2.6, 1.1, Color(0.92, 0.94, 0.97, 0.13), 0.35)
	# The wider city is under attack too: two far smoke columns.
	_plume(root, "DistantSmokeA", Vector3(-66.0, 55.0, -175.0), 60, 30.0, 14.0, 70.0, 6.0, Color(0.13, 0.125, 0.125, 0.55), 2.6)
	_plume(root, "DistantSmokeB", Vector3(120.0, 40.0, 150.0), 46, 28.0, 11.0, 54.0, 5.0, Color(0.20, 0.19, 0.19, 0.45), 2.2)


static func _traffic_signal(root: Node3D, pos: Vector3, toward: float, look: float) -> void:
	var pole: Material = Visuals.col(Color(0.10, 0.12, 0.11), 0.5, 0.5)
	var head: Material = Visuals.col(Color(0.62, 0.42, 0.03), 0.1, 0.55)
	var green: Material = Visuals.col(Color(0.01, 0.20, 0.09), 0.1, 0.5)
	var bt := Batch.new()
	bt.tube(0.20, 0.16, 0.5, pole, _at(Basis(), pos + Vector3(0, 0.25, 0)))
	bt.tube(0.10, 0.075, 6.0, pole, _at(Basis(), pos + Vector3(0, 3.0, 0)))
	bt.tube(0.07, 0.045, 5.2, pole, _at(Basis(Vector3.RIGHT, PI * 0.5 * toward), pos + Vector3(0, 5.75, 2.6 * toward)))
	var lens := SphereMesh.new()
	lens.radius = 0.1
	lens.height = 0.12
	lens.radial_segments = 12
	lens.rings = 6
	var cols: Array = [Color(1.0, 0.08, 0.04), Color(0.25, 0.14, 0.0), Color(0.0, 0.16, 0.08)]
	for z in [2.9, 4.9]:
		var c: Vector3 = pos + Vector3(0, 5.35, z * toward)
		bt.box(Vector3(0.26, 0.98, 0.34), head, _at(Basis(), c))
		bt.box(Vector3(0.02, 1.2, 0.56), Visuals.col(Color(0.02, 0.02, 0.02), 0.0, 0.8), _at(Basis(), c - Vector3(0.10 * look, 0, 0)))
		for i in 3:
			var lit: bool = i == 0
			var m: Material = Visuals.col(cols[i], 0.0, 0.3, cols[i], 7.0) if lit else Visuals.col(cols[i], 0.0, 0.3)
			var at: Vector3 = c + Vector3(0.13 * look, 0.31 - 0.31 * float(i), 0)
			bt.add(lens, m, _at(Basis(), at))
			bt.box(Vector3(0.2, 0.02, 0.25), head, _at(Basis(), at + Vector3(0.08 * look, 0.12, 0)))
	bt.box(Vector3(0.03, 0.30, 1.5), green, _at(Basis(), pos + Vector3(0, 5.35, 1.2 * toward)))
	bt.flush(root, "TrafficSignal", true)
	for s in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "MERCER ST"
		l.font_size = 64
		l.pixel_size = 0.0036
		l.outline_size = 0
		l.modulate = Color(0.92, 0.94, 0.92)
		l.double_sided = false
		l.shaded = true
		l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		l.position = pos + Vector3(0.02 * s, 5.35, 1.2 * toward)
		l.rotation.y = PI * 0.5 * s
		root.add_child(l)


static func _litter(root: Node3D, tree_spots: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	var quad := PlaneMesh.new()
	quad.size = Vector2(0.15, 0.15)
	for kind in 2:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.85
		if kind == 0:
			m.albedo_texture = Real.tex("leaf_single.png")
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.4
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = quad
		mm.instance_count = 620 if kind == 0 else 70
		for i in mm.instance_count:
			var p: Vector3
			var r: float = rng.randf()
			if r < 0.45:
				var s: Vector3 = tree_spots[rng.randi() % tree_spots.size()]
				p = Vector3(s.x + rng.randfn(0, 2.6), 0, s.z + rng.randfn(0, 2.6))
			elif r < 0.8:
				# Blown against the kerbs.
				p = Vector3(rng.randf_range(-40, 40), 0, [13.7, 2.9][rng.randi() % 2] + rng.randfn(0, 0.22))
			else:
				p = Vector3(rng.randf_range(-22, 22), 0, rng.randf_range(15, 41))
			var on_plaza: bool = absf(p.x) < 22.6 and p.z > 14.4 and p.z < 42.0
			p.y = (0.068 if on_plaza else 0.022) + rng.randf() * 0.012
			var sc: float = rng.randf_range(0.7, 1.25)
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.16, 0.16))
			b = b.scaled(Vector3.ONE * sc) if kind == 0 else b * Basis().scaled(Vector3(sc * 1.1, 1, sc * 1.5))
			mm.set_instance_transform(i, Transform3D(b, p))
			var leaf: Color = [Color(0.55, 0.38, 0.12), Color(0.48, 0.22, 0.08), Color(0.40, 0.42, 0.14), Color(0.35, 0.24, 0.12)][rng.randi() % 4]
			mm.set_instance_color(i, leaf if kind == 0 else Color(0.8, 0.79, 0.74).darkened(rng.randf() * 0.3))
		var mi := MultiMeshInstance3D.new()
		mi.name = "FallenLeaves" if kind == 0 else "PaperLitter"
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


static func _birds(root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3(0, 0, 0.22), Vector3(0.05, 0, 0), Vector3(-0.05, 0, 0), Vector3(0.05, 0, 0), Vector3(0, 0, -0.26), Vector3(-0.05, 0, 0),
			Vector3(0, 0, 0.12), Vector3(0.48, 0, -0.06), Vector3(0, 0, -0.10), Vector3(0, 0, 0.12), Vector3(-0.48, 0, -0.06), Vector3(0, 0, -0.10)]:
		st.add_vertex(v)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = 54
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in mm.instance_count:
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Birds"
	mi.multimesh = mm
	mi.material_override = _shader_mat("birds.gdshader")
	mi.custom_aabb = AABB(Vector3(-95, 15, -95), Vector3(190, 50, 190))
	root.add_child(mi)


## Soft billowing column. `size0`..`size1` is the puff diameter over its life.
static func _plume(root: Node3D, node_name: String, pos: Vector3, count: int, life: float, size0: float, size1: float, speed: float, tint: Color, spread: float) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size0 * 0.3
	pm.direction = Vector3(0.25, 1, 0.1)
	pm.spread = 9.0
	pm.initial_velocity_min = speed * 0.8
	pm.initial_velocity_max = speed * 1.2
	pm.gravity = Vector3(0.12, 0.02, 0.05) * spread
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -9.0
	pm.angular_velocity_max = 9.0
	pm.scale_min = 0.8
	pm.scale_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, size0 / size1))
	curve.add_point(Vector2(1, 1))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.12, 0.6, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1.15, 1.15, 1.15, 0.55), Color(1.3, 1.3, 1.3, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = tint
	m.albedo_texture = _puff()
	# Never a white screen, when the lens goes through it.
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 2.0
	m.distance_fade_max_distance = 8.0
	m.proximity_fade_enabled = size1 < 10.0
	m.proximity_fade_distance = 0.6
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size1
	q.material = m
	var ps := GPUParticles3D.new()
	ps.name = node_name
	ps.amount = count
	ps.lifetime = life
	ps.preprocess = life
	ps.fixed_fps = 30
	ps.process_material = pm
	ps.draw_pass_1 = q
	ps.position = pos
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ps.visibility_aabb = AABB(Vector3(-1, -0.3, -1) * size1 * 1.5, Vector3(3.0 * size1, speed * life * 1.6 + size1 * 2.0, 3.0 * size1) + Vector3.ONE * spread * life)
	root.add_child(ps)


static var _puff_tex: ImageTexture = null


## Cauliflower-edged smoke puff: radial falloff broken up by fractal noise.
static func _puff() -> ImageTexture:
	if _puff_tex != null:
		return _puff_tex
	var fn := FastNoiseLite.new()
	fn.frequency = 0.028
	fn.fractal_octaves = 4
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var d: float = Vector2(x - 63.5, y - 63.5).length() / 63.5
			var n: float = fn.get_noise_2d(x, y)
			var a: float = clampf((1.0 - d) * 1.5 + n * 0.9 * d, 0.0, 1.0) * smoothstep(1.0, 0.75, d)
			var l: float = clampf(0.86 + n * 0.5 - float(y) / 128.0 * 0.22, 0.0, 1.0)
			img.set_pixel(x, y, Color(l, l, l, a * a))
	img.generate_mipmaps()
	_puff_tex = ImageTexture.create_from_image(img)
	return _puff_tex
