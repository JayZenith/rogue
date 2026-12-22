extends "res://city/city_human.gd"
## Whoever is making this. Cap on backwards, one thing in each ear, up too late.

const BODY: Array = ["Male_Adult_04", "m006"]
const HEAD: Array = ["Male_Adult_08", "m014"]

var cap: Node3D
var pods: Array[Node3D] = []
var hands: Array = [] ## left, right
var typing: float = 0.0 ## 0 resting on the keys, 1 going
var keys: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## where each hand lives
var _k: float = 0.0


func _paint(tex: String, part: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(tex)
	m.roughness = 0.62 if part == "head" else 0.86
	m.metallic_specular = 0.32
	return m


## Only these parts of that person.
func _keep(mi: MeshInstance3D, parts: Array, mats: Dictionary) -> void:
	var from: Mesh = mi.mesh
	var to := ArrayMesh.new()
	for i in from.get_surface_count():
		var part: String = from.surface_get_material(i).resource_name.get_slice("_", 1)
		if parts.has(part):
			var a: Array = from.surface_get_arrays(i)
			if part != "body":
				a[Mesh.ARRAY_VERTEX] = _flat(a[Mesh.ARRAY_VERTEX])
			to.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			to.surface_set_material(to.get_surface_count() - 1, mats[part])
	mi.mesh = to


## Hat hair: nothing up there sticks out past the inside of the cap.
func _flat(v: PackedVector3Array) -> PackedVector3Array:
	var mid := Vector3(-0.0098, 1.7117, 0.0165)
	var tilt := Basis(Vector3.RIGHT, -0.13)
	for i in v.size():
		var d: Vector3 = tilt.inverse() * (Vector3(v[i].x, v[i].z, -v[i].y) - mid) # it was made lying on its back
		if d.y < 0.004:
			continue
		var k: float = (d / Vector3(0.0845, 0.0900, 0.1040)).length()
		if k > 1.0:
			var to: Vector3 = mid + tilt * (d / k)
			v[i] = Vector3(to.x, -to.z, to.y)
	return v


func _build_body() -> void:
	_her = 0
	_rig = (load(PEOPLE + "%s/%s.fbx" % [BODY[0], BODY[0]]) as PackedScene).instantiate() as Node3D
	add_child(_rig)
	var skel := _rig.get_node(^"Skeleton3D") as Skeleton3D
	for n in _rig.find_children("*", "MeshInstance3D", true, false):
		_keep(n, ["body"], {"body": _paint("res://desk/me_body.jpg", "body")})
	var other := (load(PEOPLE + "%s/%s.fbx" % [HEAD[0], HEAD[0]]) as PackedScene).instantiate() as Node3D
	var worn := {"head": _paint("res://desk/me_head.jpg", "head")}
	for n in other.find_children("*", "MeshInstance3D", true, false):
		_keep(n, ["head"], worn)
		n.owner = null
		n.get_parent().remove_child(n)
		skel.add_child(n)
		(n as MeshInstance3D).skeleton = ^".."
	other.free()
	_anim = _rig.get_node(^"AnimationPlayer") as AnimationPlayer
	if not _libs.has(false):
		_libs[false] = load(PEOPLE + "moves/m.res")
	_anim.add_animation_library(&"move", _libs[false])
	_bend = Bend.new()
	skel.add_child(_bend)
	for side: String in ["L", "R"]:
		var a := Arm.new()
		a.chain = [StringName("Bip01 %s UpperArm" % side), StringName("Bip01 %s Forearm" % side), StringName("Bip01 %s Hand" % side), StringName("Bip01 %s Finger2" % side)]
		skel.add_child(a)
		hands.append(a)
	_face = Face.new()
	skel.add_child(_face)
	_dress(skel)
	_pace = walk_speed


## The cap, the right way round for him. Made in the head's own upright space.
func _dress(skel: Skeleton3D) -> void:
	var on := BoneAttachment3D.new()
	on.bone_name = "Bip01 Head"
	skel.add_child(on)
	var up := Node3D.new()
	up.basis = skel.get_bone_global_rest(skel.find_bone("Bip01 Head")).basis.orthonormalized().inverse()
	on.add_child(up)
	cap = Node3D.new()
	cap.position = Vector3(0.0, 0.125, 0.012)
	cap.rotation.x = -0.13
	up.add_child(cap)
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.020, 0.020, 0.023)
	black.roughness = 1.0
	black.metallic_specular = 0.04
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N: int = 72
	var M: int = 22
	var p := func(i: int, j: int) -> Vector3:
		var a: float = TAU * float(i) / N
		var e: float = -0.10 + (PI * 0.5 + 0.10) * float(j) / M
		# Six panels: it creases a little where they are sewn.
		var seam: float = 1.0 - 0.010 * pow(absf(cos(a * 3.0)), 24.0) * cos(e)
		return Vector3(0.092 * sin(a) * cos(e), 0.098 * sin(e), (0.117 if cos(a) > 0.0 else 0.112) * cos(a) * cos(e)) * seam
	for i in N:
		for j in M:
			var a: float = wrapf(TAU * (float(i) + 0.5) / N, -PI, PI)
			var e: float = (float(j) + 0.5) / M
			# The gap over the forehead, and the strap that closes it.
			if e > 0.145 and pow(a / 0.56, 2.0) + pow((e - 0.12) / 0.38, 2.0) < 1.0:
				continue
			for q: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var v: Vector3 = p.call(i + int(q[0]), j + int(q[1]))
				st.set_normal((v / Vector3(0.0085, 0.0096, 0.0125)).normalized())
				st.add_vertex(v)
	# The brim, down the back of his neck.
	var b := func(u: float, w: float) -> Vector3:
		var a: float = PI + u * 0.92
		var out: float = 0.074 * w * sqrt(maxf(1.0 - u * u * 0.82, 0.0))
		return Vector3(0.092 * sin(a), -0.006 - 0.016 * u * u - 0.32 * out, 0.112 * cos(a) - out)
	for i in 24:
		for j in 6:
			for q: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.set_normal(Vector3(0, 1, -0.3).normalized())
				st.add_vertex(b.call(-1.0 + 2.0 * float(i + int(q[0])) / 24.0, float(j + int(q[1])) / 6.0))
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = black
	cap.add_child(m)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.86, 0.86, 0.85)
	white.roughness = 0.3
	for s: float in [-1.0, 1.0]:
		var pod := Node3D.new()
		pod.position = Vector3(0.0785 * s, 0.052, 0.016)
		pod.rotation = Vector3(-0.16, 0, 0.10 * s)
		up.add_child(pod)
		pods.append(pod)
		for k in 2:
			var c := CapsuleMesh.new()
			c.radius = 0.0075 if k == 0 else 0.0032
			c.height = 0.017 if k == 0 else 0.034
			var mi := MeshInstance3D.new()
			mi.mesh = c
			mi.material_override = white
			mi.position = Vector3(0, 0 if k == 0 else -0.017, 0 if k == 0 else 0.005)
			pod.add_child(mi)


## Sat here, facing this way, hands on that.
func sit_at(at: Vector3, yaw: float, left: Vector3, right: Vector3) -> void:
	transform = Transform3D(Basis(Vector3.UP, yaw), at)
	_held = {}
	_yaw = yaw
	keys = [left, right]
	set_process(false)
	clip(&"sit", 0.0)
	for k in 2:
		var a: Arm = hands[k]
		a.out = (global_basis * Vector3(0.75 if k == 0 else -0.75, -0.55, -0.35)).normalized()
		a.along = (global_basis * Vector3(-0.18 if k == 0 else 0.18, -0.30, 1.0)).normalized()
		a.reach = 1.0
		a.target = keys[k]


## Every frame: eyes, breath, fingers.
func live(delta: float) -> void:
	_look(delta)
	_k += delta
	for k in 2:
		var f: float = float(k) * 2.4
		var go := Vector3(sin(_k * 5.3 + f) * 0.022 + sin(_k * 2.1 + f) * 0.014, absf(sin(_k * 14.0 + f)) * 0.011 + 0.004, sin(_k * 3.7 + f * 2.0) * 0.010)
		(hands[k] as Arm).target = keys[k] + global_basis * go * typing


## On his back, that way up, with something held over his face.
func lie_at(at: Vector3, b: Basis, left: Vector3, right: Vector3) -> void:
	set_process(false)
	clip(&"idle", 0.0)
	transform = Transform3D(b, at)
	keys = [left, right]
	typing = 0.0
	_head = Vector2(0, -0.34)
	_held = {&"Bip01 L Thigh": Vector3(-0.5, 0, 0), &"Bip01 L Calf": Vector3(0.9, 0, 0)}
	_pose()
	_face.eyes = Vector2.ZERO
	for k in 2:
		var a: Arm = hands[k]
		a.out = b * Vector3(0.9 if k == 0 else -0.9, -0.4, 0.0)
		a.along = b * Vector3(-0.35 if k == 0 else 0.35, 0.55, 0.65).normalized()
		a.reach = 1.0
		a.target = keys[k]


## Up, and over there.
func stand_at(at: Vector3, yaw: float) -> void:
	set_process(false)
	transform = Transform3D(Basis(Vector3.UP, yaw), at)
	_yaw = yaw
	typing = 0.0
	_held = {}
	for a: Arm in hands:
		a.reach = 0.0
	clip(&"idle3", 0.0)
