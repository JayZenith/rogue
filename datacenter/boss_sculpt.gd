extends RefCounted
## Builds the Warden's body out of bone, tendon and torn plate. Pieces are
## collected per joint and material, then merged, so hundreds of shards cost
## one draw each joint.

const Kit = preload("res://effects_shared/android_kit.gd")

const LONG: float = 1.24 ## its fingers

var rng := RandomNumberGenerator.new()
var _tools: Dictionary = {}
var _parents: Dictionary = {}


func _init() -> void:
	rng.seed = 6071


func add(mesh: ArrayMesh, mat: Material, parent: Node3D, xf: Transform3D = Transform3D.IDENTITY) -> void:
	var key := "%d:%d" % [parent.get_instance_id(), mat.get_instance_id()]
	if not _tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
		_parents[key] = [parent, mat]
	(_tools[key] as SurfaceTool).append_from(mesh, 0, xf)


func flush() -> void:
	for key in _tools:
		Kit.part(_parents[key][0], (_tools[key] as SurfaceTool).commit(), _parents[key][1])
	_tools.clear()
	_parents.clear()


## Straight tapered spike; `curve` bends the tip along +Z of its frame.
func blade(length: float, w: float, d: float, curve: float, mat: Material, parent: Node3D, from: Vector3, to: Vector3) -> void:
	var rings: Array = [Kit.ring(0.0, 0.0, 0.0, 0.0, 0.0)]
	for i in 8:
		var t: float = float(i) / 7.0
		var k: float = maxf(1.0 - pow(t, 1.5), 0.02)
		rings.append(Kit.ring(maxf(t, 0.004) * length, w * k, d * k, curve * t * t, 1.0))
	var fwd: Vector3 = Vector3(0, 0, 1) if absf((to - from).normalized().z) < 0.95 else Vector3.UP
	add(Kit.loft(rings, 8), mat, parent, Kit.along(from, to, fwd))


## Round tube through `points`, r0 at the start to r1 at the end, with optional
## knuckle swellings. plate 1 = bone / plate finish, 0 = sinew, glow 1 = vein.
func path(points: Array, r0: float, r1: float, mat: Material, parent: Node3D, plate: float = 1.0, glow: float = 0.0, knots: float = 0.0, sides: int = 7) -> void:
	var curve := Curve3D.new()
	for i in points.size():
		var tan: Vector3 = ((points[mini(i + 1, points.size() - 1)] as Vector3) - (points[maxi(i - 1, 0)] as Vector3)) / 6.0
		curve.add_point(points[i], -tan, tan)
	var length: float = curve.get_baked_length()
	var n: int = maxi(points.size() * 4, 6)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var side := Vector3.ZERO
	for i in n + 1:
		var t: float = float(i) / float(n)
		var at: Vector3 = curve.sample_baked(t * length, true)
		var dir: Vector3 = (curve.sample_baked(minf(t + 0.02, 1.0) * length, true) - curve.sample_baked(maxf(t - 0.02, 0.0) * length, true)).normalized()
		if side == Vector3.ZERO:
			side = dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		side = (side - dir * side.dot(dir)).normalized()
		var up: Vector3 = side.cross(dir)
		var r: float = lerpf(r0, r1, t) * (1.0 + knots * (0.5 + 0.5 * cos(t * TAU * 4.0)))
		if i == 0:
			r *= 0.3
		for j in sides + 1:
			var th: float = TAU * float(j) / float(sides)
			var nrm: Vector3 = side * cos(th) + up * sin(th)
			verts.append(at + nrm * r)
			norms.append(nrm)
			cols.append(Color(plate, glow, 1.0))
			uvs.append(Vector2(float(j) / float(sides), t))
	var w: int = sides + 1
	for i in n:
		for j in sides:
			var a: int = i * w + j
			idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	add(mesh, mat, parent)


## A starved limb hanging down -Y: thin core, tendons standing off it, a
## glowing vein, and torn plate overlapping down the front and outside.
func limb(parent: Node3D, length: float, r: float, side: float, mats: Dictionary, shards: int) -> void:
	add(Kit.loft(Kit.limb(length + 0.5, r * 0.50, r * 0.74, 0.22, r * 0.36, 0.9, 1.0, 0.1, false, 9), 12), mats.sinew, parent, Kit.along(Vector3(0, 0.25, 0), Vector3(0, -length, 0), Vector3(0, 0, 1)))
	for k in 6:
		var a: float = TAU * float(k) / 6.0 + rng.randf_range(-0.3, 0.3)
		var out := Vector3(sin(a), 0, cos(a))
		var bow: float = r * rng.randf_range(0.80, 1.05)
		var end := Vector3(sin(a + 0.5), 0, cos(a + 0.5))
		path([out * r * 0.45, out * bow + Vector3(0, -length * 0.28, 0), end * r * 0.62 + Vector3(0, -length * 0.68, 0), end * r * 0.34 + Vector3(0, -length, 0)], r * 0.13, r * 0.07, mats.bone if k == 0 else mats.sinew, parent, 1.0 if k == 0 else 0.0, 0.0, 0.0, 5)
	var va: float = side * 0.9
	path([Vector3(sin(va), -0.1, cos(va)) * r * 0.7, Vector3(sin(va + 0.5) * r * 0.92, -length * 0.4, cos(va + 0.5) * r * 0.92), Vector3(sin(va - 0.2) * r * 0.62, -length * 0.85, cos(va - 0.2) * r * 0.62)], r * 0.05, r * 0.03, mats.vein, parent, 0.0, 1.0, 0.0, 5)
	for k in shards:
		var t: float = (float(k) + 0.3) / float(shards)
		var a: float = side * rng.randf_range(-0.5, 1.9)
		var out := Vector3(sin(a), 0, cos(a))
		var from: Vector3 = out * r * lerpf(0.72, 0.48, t) + Vector3(0, -length * t * 0.86 + 0.25, 0)
		var len: float = rng.randf_range(0.30, 0.46) * length
		var to: Vector3 = from + Vector3(0, -len, 0) + out * len * rng.randf_range(0.10, 0.34)
		var rings: Array = []
		for i in 7:
			var q: float = float(i) / 6.0
			# Broad root, ragged taper.
			var wd: float = r * 0.62 * maxf(sin(clampf(q * 1.5 + 0.35, 0.0, PI)), 0.03) * rng.randf_range(0.8, 1.15) * (1.0 - 0.5 * q)
			rings.append(Kit.ring(q * len, wd, r * 0.13 * (1.05 - q), 0.10 * r * sin(q * PI), 1.0))
		add(Kit.loft(rings, 8), mats.plate if k % 3 != 2 else mats.dark, parent, Kit.along(from, to, out))


## Long four-fingered talon hand hanging from `wrist`. Returns the finger
## joints as [base, middle, tip] triples, thumb last.
func hand(parent: Node3D, wrist: Vector3, side: float, mats: Dictionary) -> Array:
	var out: Array = []
	path([wrist + Vector3(0, 0.6, 0), wrist, wrist + Vector3(0, -0.75, 0.05)], 0.42, 0.62, mats.sinew, parent, 0.0, 0.0, 0.15, 9)
	for k in 5:
		var thumb: bool = k == 4
		var spread: float = (float(k) - 1.5)
		var base := Node3D.new()
		base.position = wrist + (Vector3(-0.55 * side, -0.25, 0.25) if thumb else Vector3(spread * 0.36, -0.72 + 0.06 * absf(spread), 0.05))
		base.rotation.z = (-0.75 * side) if thumb else spread * 0.17
		parent.add_child(base)
		path([wrist + Vector3(0, 0.3, 0), base.position], 0.20, 0.17, mats.bone, parent, 1.0, 0.0, 0.0, 6)
		var chain: Array = [base]
		var lens: Array = [0.85 * LONG, 0.75 * LONG, 1.15 * LONG] if thumb else [(1.35 - 0.10 * absf(spread)) * LONG, 1.15 * LONG, 1.65 * LONG]
		for j in 3:
			var n: Node3D = chain[j]
			var l: float = lens[j]
			if j < 2:
				path([Vector3.ZERO, Vector3(0, -l * 0.5, 0.03), Vector3(0, -l, 0)], 0.165 - 0.03 * j, 0.10 - 0.015 * j, mats.bone, n, 1.0, 0.0, 0.28, 8)
				path([Vector3(0, 0, 0.17), Vector3(0, -l * 0.5, 0.21), Vector3(0, -l, 0.14)], 0.05, 0.04, mats.sinew, n, 0.0, 0.0, 0.0, 4)
				var next := Node3D.new()
				next.position = Vector3(0, -l, 0)
				n.add_child(next)
				chain.append(next)
			else:
				# Talon, hooked towards the palm side.
				path([Vector3(0, 0.05, 0), Vector3(0, -l * 0.45, -0.06), Vector3(0, -l, 0.36)], 0.14, 0.008, mats.bone, n, 1.0, 0.0, 0.0, 6)
		out.append(chain)
	return out
