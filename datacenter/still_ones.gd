extends Node3D
## The ones that stand in the hall, one for every version, oldest by the door.
## Those have his grey and his blue eyes. The further in, the taller and the
## thinner and the less like him. Switched off, backs to the door. Nobody ever sees one move: a change waits until that one is out of
## sight, or until the lamps are out. No sound, nothing to hit, nothing to lock
## on to; the player walks round them. Two draw calls for the lot.

const Flesh = preload("res://city/swarm_body.gd")
const Body = preload("res://player/android_body.gd")
const Vaults = preload("res://datacenter/vaults.gd")
const NEAR: float = 13.0 ## closer than this they get the real body
const NEAR_MAX: int = 4
const EYES: float = 0.30
const EYES_NEAR: float = 0.75 ## the real body's are smaller
const CLEAR: float = 3.2 ## none of them ever comes nearer than this
## Switched off: everything hangs straight down. Bone -> [the next one, which way].
const HANGS: Dictionary = {
	"neck": ["head.001", Vector3(0, 1, 0.02)],
	"upper_arm.L": ["forearm.L", Vector3(0.13, -1, 0)], "forearm.L": ["hand.L", Vector3(0.02, -1, 0.05)],
	"upper_arm.R": ["forearm.R", Vector3(-0.13, -1, 0)], "forearm.R": ["hand.R", Vector3(-0.02, -1, 0.05)],
	"thigh.L": ["knee.L", Vector3(0.05, -1, 0.02)], "knee.L": ["foot.L", Vector3(0.02, -1, -0.03)],
	"thigh.R": ["knee.R", Vector3(-0.05, -1, 0.02)], "knee.R": ["foot.R", Vector3(-0.02, -1, -0.03)]}
## Where they stand. The first is the one by the door that nobody can miss; the
## next two wait between the baffles; the rest line the long walk to the core.
const PLACES: Array[Vector2] = [
	Vector2(-2.3, 45.5),
	Vector2(-4.6, 24.5), Vector2(6.0, 20.5),
	Vector2(6.7, -1.0), Vector2(-6.6, -4.5), Vector2(6.5, -16.5), Vector2(-6.9, -18.0),
	Vector2(-6.4, -26.5), Vector2(6.9, -27.5), Vector2(-7.4, -33.5), Vector2(7.4, -34.5),
	Vector2(3.7, 41.0), Vector2(-4.4, 39.6), # the way in is lined with them: "those"
]


class One:
	var at: Vector3
	var yaw: float = 0.0 ## of the body; 0 looks down the hall at the core
	var turn: float = 0.0 ## of the head, on top of that
	var tilt: float = 0.0
	var tall: float = 1.0
	var here: bool = true
	var seen: float = 0.0 ## seconds in view, ever
	var unseen: float = 0.0 ## seconds out of view, just now
	var age: float = 0.0 ## 0 is nearly him, 1 is this morning's
	var solid: StaticBody3D


var ones: Array[One] = []
var turning: float = 0.0 ## how far round, 0 to 1, one may have come while nobody looked
var closing: bool = false ## they gather: each time you look away, a step
var _near: MultiMesh
var _far: MultiMesh
var _stale: bool = true
var _neck: float = 1.44
var _was: Vector3 = Vector3.INF


func _ready() -> void:
	Flesh.bake()
	var pose: Texture2D = _pose()
	_near = _batch(Flesh.near_mesh, NEAR_MAX, pose)
	_far = _batch(Flesh.far_mesh, PLACES.size(), pose)
	for i in PLACES.size():
		var o := One.new()
		o.at = Vector3(PLACES[i].x, 0.0, PLACES[i].y)
		o.yaw = [0.0, 0.10, -0.08, 0.05, -0.06][i % 5]
		o.age = clampf(inverse_lerp(41.0, -30.0, o.at.z), 0.0, 1.0)
		o.tall = [1.0, 0.98, 1.02, 1.0][i % 4]
		o.solid = StaticBody3D.new()
		o.solid.collision_layer = 4 # him and nothing else: shots go through
		o.solid.collision_mask = 0
		var c := CollisionShape3D.new()
		var pill := CapsuleShape3D.new()
		pill.radius = 0.34
		pill.height = 1.8
		c.shape = pill
		c.position.y = 0.9
		o.solid.add_child(c)
		o.solid.position = o.at
		add_child(o.solid)
		ones.append(o)


## One row of bones, the way the crowd's own are kept, standing straight.
func _pose() -> Texture2D:
	var model: Node3D = (load("res://player/model/player.glb") as PackedScene).instantiate()
	add_child(model)
	var skel := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var body := Body.build(skel, {"plate": Color.BLACK, "joint": Color.BLACK, "glow": Color.BLACK}) as MeshInstance3D
	# Numbered in the order the body first uses them, as swarm_body.gd does.
	var slot: Dictionary = {}
	for s in 3:
		var a: Array = body.mesh.surface_get_arrays(s)
		var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var per: int = bo.size() / (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for i in range(0, bo.size(), per):
			if not slot.has(bo[i]):
				slot[bo[i]] = slot.size()
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	ap.play(&"Idle")
	ap.seek(0.0, true)
	var stand: Transform3D = model.global_transform.affine_inverse() * skel.global_transform
	var feet: Array[int] = [skel.find_bone("foot.L"), skel.find_bone("foot.R")]
	var flat: Array[Transform3D] = [skel.get_bone_global_pose(feet[0]), skel.get_bone_global_pose(feet[1])]
	for b: String in HANGS:
		var i: int = skel.find_bone(b)
		var x: Transform3D = skel.get_bone_global_pose(i)
		var now: Vector3 = (skel.get_bone_global_pose(skel.find_bone(HANGS[b][0])).origin - x.origin).normalized()
		x.basis = Basis(Quaternion(now, (HANGS[b][1] as Vector3).normalized())) * x.basis
		skel.set_bone_global_pose(i, x)
	var rise: float = 0.0
	for k in 2:
		# Soles flat on the floor, wherever straight legs have put them.
		var x: Transform3D = skel.get_bone_global_pose(feet[k])
		rise = minf(rise, (stand * x).origin.y - (stand * flat[k]).origin.y) if k > 0 else (stand * x).origin.y - (stand * flat[k]).origin.y
		skel.set_bone_global_pose(feet[k], Transform3D(flat[k].basis, x.origin))
	_neck = (stand * skel.get_bone_global_pose(skel.find_bone("neck"))).origin.y - rise
	var row := PackedFloat32Array()
	row.resize(slot.size() * 12)
	for b: int in slot:
		var x: Transform3D = stand * skel.get_bone_global_pose(b)
		x.origin.y -= rise
		var o: int = int(slot[b]) * 12
		for r in 3:
			row[o + r * 4] = x.basis.x[r]
			row[o + r * 4 + 1] = x.basis.y[r]
			row[o + r * 4 + 2] = x.basis.z[r]
			row[o + r * 4 + 3] = x.origin[r]
	var two := row.duplicate() # the shader reads a row and the one after it
	two.append_array(row)
	model.queue_free()
	return ImageTexture.create_from_image(Image.create_from_data(slot.size() * 3, 2, false, Image.FORMAT_RGBAF, two.to_byte_array()))


func _batch(mesh: ArrayMesh, count: int, pose: Texture2D) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-42, 0, -70), Vector3(84, 3, 140))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _skin(mesh.surface_get_material(0) as ShaderMaterial, pose)
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	return mm


## The crowd's own material, holding still, with a neck.
func _skin(from: ShaderMaterial, pose: Texture2D) -> ShaderMaterial:
	var m := from.duplicate() as ShaderMaterial
	m.shader = Shader.new()
	m.shader.code = from.shader.code.replace("INSTANCE_CUSTOM.z > 0.01", "false").replace("\t// Never a body across the lens.", """	{
		float up = smoothstep(%f, %f, VERTEX.y);
		float ty = INSTANCE_CUSTOM.z * up; float tz = INSTANCE_CUSTOM.y * up;
		mat3 ry = mat3(vec3(cos(ty), 0.0, -sin(ty)), vec3(0.0, 1.0, 0.0), vec3(sin(ty), 0.0, cos(ty)));
		mat3 rz = mat3(vec3(cos(tz), sin(tz), 0.0), vec3(-sin(tz), cos(tz), 0.0), vec3(0.0, 0.0, 1.0));
		vec3 neck = vec3(0.0, %f, 0.0);
		VERTEX = neck + ry * rz * (VERTEX - neck);
		NORMAL = ry * rz * NORMAL;
		glow *= up; // nothing lit on it but the eyes
	}
	// Never a body across the lens.""" % [_neck - 0.01, _neck + 0.07, _neck])
	# Nobody moves, so the frame is free to say how far along it was.
	m.shader.code = m.shader.code.replace("INSTANCE_CUSTOM.x", "0.0").replace("varying float glow;", "varying float glow;\nvarying float age;") \
		.replace("glow = INSTANCE_CUSTOM.w;", "glow = INSTANCE_CUSTOM.w; age = INSTANCE_CUSTOM.x;") \
		.replace("(seam_color *", "(mix(vec3(0.16, 0.48, 1.0), seam_color, smoothstep(0.30, 0.62, age)) *") \
		.replace("mix(suit, plate_color, plate)", "mix(suit, mix(vec3(0.34, 0.34, 0.33), plate_color, smoothstep(0.0, 0.7, age)), plate)") \
		.replace("+ rim_color *", "+ smoothstep(0.30, 0.62, age) * rim_color *")
	if not m.shader.code.contains("plate_color"):
		m.shader.code = m.shader.code.replace("\tEMISSION =", "\tALBEDO = mix(mix(vec3(0.04), vec3(0.34, 0.34, 0.33), step(0.5, vc.r)), ALBEDO, smoothstep(0.0, 0.7, age));\n\tEMISSION =")
	# A shade paler than the Swarm, so the lamp has something to find.
	m.shader.code = m.shader.code.replace("mix(vec3(0.016), vec3(0.035, 0.034, 0.037)", "mix(vec3(0.03), vec3(0.11, 0.11, 0.115)")
	m.set_shader_parameter(&"plate_color", Color(0.11, 0.11, 0.115))
	m.set_shader_parameter(&"suit_color", Color(0.03, 0.03, 0.034))
	m.set_shader_parameter(&"seam_energy", 0.0)
	m.set_shader_parameter(&"bones", pose)
	return m


func _process(delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or not is_visible_in_tree():
		return
	for o in ones:
		if not o.here:
			continue
		if in_view(cam, o.at):
			o.seen += delta
			o.unseen = 0.0
		else:
			o.unseen += delta
			if o.unseen > 0.5 and o.seen > 0.25:
				_stir(o, cam.global_position)
	if cam.global_position.distance_squared_to(_was) > 0.25:
		_was = cam.global_position
		_stale = true
	if _stale:
		_draw(_was)


## Could any of it be on the screen? Generous: a turn of the view must not catch it.
func in_view(cam: Camera3D, at: Vector3) -> bool:
	var to: Vector3 = at + Vector3.UP - cam.global_position
	var d: float = to.length()
	if d < 1.0:
		return true
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var half: float = atan(tan(deg_to_rad(cam.fov) * 0.5) * Vector2(size.x / maxf(size.y, 1.0), 1.0).length())
	if (-cam.global_basis.z).angle_to(to) > half + 0.16 + atan(1.2 / d):
		return false
	var side: Vector3 = to.cross(Vector3.UP).normalized() * 0.9
	for p: Vector3 in [at + Vector3.UP * 1.9 + side, at + Vector3.UP * 1.9 - side, at + Vector3.UP * 0.3 + side, at + Vector3.UP * 0.3 - side]:
		if not Vaults.blocked(cam.global_position, p):
			return true
	return false


## Out of sight: a little further round, or a step nearer. Then it waits to be
## looked at again.
func _stir(o: One, eye: Vector3) -> void:
	if closing:
		var to: Vector3 = (eye - o.at) * Vector3(1, 0, 1)
		if to.length() > CLEAR + 2.6:
			var next: Vector3 = o.at + to.normalized() * 1.3
			if _free(next, o):
				_move(o, next)
		face(o, eye, 1.0)
	elif turning > 0.0:
		face(o, eye, turning)
	else:
		return
	o.seen = 0.0


## Round towards `at`: the head leads, the body comes after.
func face(o: One, at: Vector3, k: float) -> void:
	var want: float = atan2(-(at.x - o.at.x), -(at.z - o.at.z))
	var off: float = angle_difference(0.0, want)
	o.yaw = off * smoothstep(0.25, 1.0, k)
	o.turn = clampf(angle_difference(o.yaw, off * k), -1.15, 1.15)
	o.tilt = 0.0
	if k >= 1.0:
		# The way you look at an animal. Not all of them the same way.
		o.tilt = [0.36, -0.30, 0.42, 0.33, -0.38][ones.find(o) % 5]
	_stale = true


func face_all(at: Vector3, k: float) -> void:
	for o in ones:
		face(o, at, k)


func _move(o: One, at: Vector3) -> void:
	o.at = Vector3(at.x, 0.0, at.z)
	o.solid.position = o.at
	_stale = true


## Room for one here, and out of the way of everyone else.
func _free(p: Vector3, me: One) -> bool:
	if absf(p.x) > 10.5 or Vaults.nearest(p.x, p.z) < 0.8:
		return false
	for z: float in get_parent().hall.PILLAR_Z:
		if Vector2(absf(p.x) - get_parent().hall.PILLAR_X, p.z - z).length() < 1.7:
			return false
	for c: Array in get_parent().hall.COVER_CRATES:
		if Vector2(p.x - c[0].x, p.z - c[0].z).length() < 2.3:
			return false
	for o in ones:
		if o != me and o.here and o.at.distance_to(p) < 1.5:
			return false
	return true


## In the dark: the next one ahead of him is beside the way, a few steps off.
func one_nearer(pl: Vector3) -> void:
	var best: One = null
	for o in ones:
		if o.here and o.at.z < pl.z - 4.0 and (best == null or o.at.z > best.at.z):
			best = o
	if best == null:
		best = ones[-1]
	for ahead: float in [6.5, 7.5, 8.5, 5.5]:
		var p := Vector3(2.9 * signf(best.at.x), 0.0, pl.z - ahead)
		if _free(p, best):
			_move(best, p)
			break
	face(best, pl, 1.0)


## In the dark: all of them, in a loose row at his back. The way on is empty.
func gather(pl: Vector3, back: Vector3) -> void:
	var across := Vector3(back.z, 0.0, -back.x)
	for o in ones:
		o.here = false
	var i: int = 0
	for spot: Vector2 in [Vector2(-1.7, 3.9), Vector2(2.2, 4.8), Vector2(3.4, 7.0), Vector2(-0.5, 8.6), Vector2(5.6, 9.4), Vector2(-5.2, 8.8), Vector2(1.9, 11.2), Vector2(-2.9, 12.0), Vector2(4.4, 13.0), Vector2(-6.2, 13.4), Vector2(7.2, 14.0)]:
		var p: Vector3 = pl + across * spot.x + back * spot.y
		var o: One = ones[i]
		if _free(p, o):
			o.here = true
			o.seen = 0.0
			_move(o, p)
			face(o, pl, 1.0)
			i += 1
	_settle()
	closing = true


## The core is open. None of them is interested in him any more.
func behold(at: Vector3, pl: Vector3) -> void:
	closing = false
	turning = 0.0
	var i: int = 0
	for spot: Vector2 in [Vector2(-4.6, -20.0), Vector2(4.9, -21.0), Vector2(-2.6, -26.5), Vector2(3.4, -27.5), Vector2(-7.4, -28.5), Vector2(7.6, -29.5), Vector2(-3.4, -35.0), Vector2(3.0, -34.5), Vector2(-6.0, -39.5), Vector2(6.4, -39.0), Vector2(0.4, -38.5)]:
		var o: One = ones[i]
		o.here = false
		var p := Vector3(spot.x, 0.0, spot.y)
		if p.distance_to(pl) > 3.0 and _free(p, o):
			o.here = true
			_move(o, p)
			face(o, at, 1.0)
			o.tilt = 0.0
			i += 1
	_settle()


func _settle() -> void:
	for o in ones:
		o.solid.collision_layer = 4 if o.here else 0
	_stale = true


func gone() -> void:
	closing = false
	for o in ones:
		o.here = false
	_settle()
	_draw(_was)
	set_process(false)


func _draw(eye: Vector3) -> void:
	_stale = false
	var order: Array[One] = ones.filter(func(o: One) -> bool: return o.here)
	order.sort_custom(func(a: One, b: One) -> bool: return a.at.distance_squared_to(eye) < b.at.distance_squared_to(eye))
	var n: int = 0
	var f: int = 0
	for o in order:
		var x := Transform3D(Basis(Vector3.UP, o.yaw + PI).scaled(Vector3(1.0 - 0.20 * o.age, 1.0 + 0.30 * o.age, 1.0 - 0.20 * o.age) * o.tall), o.at)
		var how := Color(o.age, o.tilt, o.turn, EYES)
		if n < NEAR_MAX and o.at.distance_to(eye) < NEAR:
			_near.set_instance_transform(n, x)
			_near.set_instance_custom_data(n, Color(how, EYES_NEAR))
			n += 1
		else:
			_far.set_instance_transform(f, x)
			_far.set_instance_custom_data(f, how)
			f += 1
	_near.visible_instance_count = n
	_far.visible_instance_count = f
