extends Node3D
## After the swarm. What it learned drains across the street and goes down the stairs. Also the link itself: a thin gold band people wear.

const Trail = preload("res://effects_shared/weight_trail.gd")

const HOLE := Vector3(0.0, 0.09, 9.5)

## The way down: this many steps, this deep, this high, from here.
const STEPS: int = 19
const RUN: float = 0.30
const RISE: float = 0.17
const STAIRS_Z: float = 49.30
const STAIRS_X: float = 2.58

## How far under the street the stairs are here. 0 anywhere else.
static func down(x: float, z: float) -> float:
	if z <= STAIRS_Z or absf(x) > STAIRS_X + 0.2:
		return 0.0
	return minf((z - STAIRS_Z) / RUN, float(STEPS)) * RISE


static var _gear_mats: Array = []


func setup() -> void:
	position = HOLE


## What it learned here runs across the plaza and down the stairs.
func drain(secs: float) -> void:
	var mouth := Vector3(0, 0, 53.0) - HOLE
	for k in 11:
		var x: float = (float(k) - 5.0) * 3.4
		var far := Vector3(x * 1.3, 0, -8.0 + 9.0 * absf(sin(float(k) * 2.4))) - Vector3(HOLE.x, 0, HOLE.z)
		var into: float = (float(k) - 5.0) * 0.40
		var path := PackedVector3Array([far, Vector3(far.x, 0, 16.0 - HOLE.z + 1.1 * float(k % 4)), Vector3(into * 2.6, 0, 36.0 - HOLE.z), Vector3(into, 0, 47.0 - HOLE.z), Vector3(into, 0, mouth.z)])
		var line := Trail.build(path, 0.5, 0.0, float(k) * 0.31)
		add_child(line)
		var tw := create_tween()
		tw.tween_method(func(f: float) -> void: Trail.light(line, f), 0.0, 70.0, secs)
		tw.tween_interval(4.0)
		tw.tween_method(func(f: float) -> void: Trail.light(line, 70.0, f), 1.0, 0.22, 2.0)


## The link: a band round the head and a small light at the temple.
static func wear(h: Node3D, kit: int) -> void:
	var skel := h.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	if _gear_mats.is_empty():
		var band := StandardMaterial3D.new()
		band.albedo_color = Color(0.05, 0.05, 0.055)
		band.metallic = 0.7
		band.roughness = 0.3
		var lit := StandardMaterial3D.new()
		lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lit.albedo_color = Color(1.0, 0.68, 0.30) * 2.4
		_gear_mats = [band, lit]
	var c: Vector3 = _at(skel, "Head") + Vector3(0.0, 0.146, 0.004)
	for k in 2:
		var hoop := TorusMesh.new()
		hoop.inner_radius = 0.0905 if k == 0 else 0.0965
		hoop.outer_radius = 0.0975 if k == 0 else 0.0992
		hoop.rings = 40
		hoop.ring_segments = 8
		var tilt := Basis(Vector3.RIGHT, -0.05)
		_fix(skel, "Head", hoop, k, Transform3D(tilt.scaled_local(Vector3(0.90, 2.6 if k == 0 else 1.0, 1.20)), c))
	var side: float = 1.0 if kit % 2 == 0 else -1.0
	var dot := SphereMesh.new()
	dot.radius = 0.011
	dot.height = 0.022
	_fix(skel, "Head", dot, 1, Transform3D(Basis.IDENTITY, c + Vector3(0.088 * side, 0.0, 0.03)))


static func _at(skel: Skeleton3D, bone: String) -> Vector3:
	return skel.get_bone_global_rest(skel.find_bone("Bip01 " + bone)).origin


## Part of the body, the way the hair is. Hung on the bone instead, one or two of them were drawn yards from their heads.
static func _fix(skel: Skeleton3D, bone: String, mesh: Mesh, mat: int, xf: Transform3D) -> void:
	var a: Array = mesh.surface_get_arrays(0)
	var v: PackedVector3Array = xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var turn: Basis = xf.basis.inverse().transposed()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var id: int = skel.find_bone("Bip01 " + bone)
	for k in v.size():
		n[k] = (turn * n[k]).normalized()
		bones.append_array([id, 0, 0, 0])
		weights.append_array([1.0, 0.0, 0.0, 0.0])
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
	out[Mesh.ARRAY_BONES] = bones
	out[Mesh.ARRAY_WEIGHTS] = weights
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = _gear_mats[mat]
	skel.add_child(mi)
	mi.skin = skel.create_skin_from_rest_transforms()
	mi.skeleton = ^".."
