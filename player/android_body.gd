extends RefCounted
## Seven's body: a boxy steel head with a dark glass visor and two round white
## lights, a broad plated chest, round shoulders with flat caps, copper ribs, a
## thin dark waist. Hung rigidly on the rig that was already there, so every
## clip, reach and aim goes on working. The Copy, the rival and the crowd wear
## the same body in their own colours.
##
## One skinned mesh, three surfaces: plate, joints, eyes. `high` cuts it finer
## and adds what a small screen would never show.

const Kit = preload("res://effects_shared/android_kit.gd")
const Steel = preload("res://effects_shared/steel.gd")
const View = preload("res://effects_shared/view_quality.gd")
const BLUE := Color(0.2, 0.5, 1.0) ## the glow that is his
const GUNS: Array[String] = ["gun.L", "gun.R"] ## bones we add: the barrels slide on them
const STOWED: float = 0.27 ## how far a barrel is drawn in
const EYE_AT := Vector3(0.0, 0.203, 0.128) ## from the bone "head.001": up, and out of the face

const READY: String = "res://player/model/seven_plain.res"

static var _baked: Dictionary = {} ## fine or not -> ArrayMesh


## `livery` may override plate / suit / joint / glow / eyes colours (rogue swarm).
static func build(skel: Skeleton3D, livery: Dictionary = {}) -> Node3D:
	for mi in skel.find_children("*", "MeshInstance3D", false, false):
		if (mi as MeshInstance3D).skin != null or mi.name.begins_with("Robot") or mi.name.begins_with("00Robot"):
			mi.visible = false
	var glow: Color = livery.get("glow", BLUE)
	var his: bool = glow.is_equal_approx(BLUE) ## whoever has his light has his eyes
	var plate := Kit.material(livery.get("plate", Color(0.60, 0.615, 0.64)), Color(0.040, 0.043, 0.050), glow, 3.0, 0.36, 0.62)
	var accent := Kit.material(livery.get("joint", Color(0.17, 0.175, 0.185)), Color(0.046, 0.049, 0.056), glow, 3.0, 0.42, 0.65)
	plate.set_shader_parameter("clearcoat_amount", 0.18)
	plate.set_shader_parameter("wear", 0.5)
	accent.set_shader_parameter("clearcoat_amount", 0.08)
	plate.set_shader_parameter("rim_energy", 0.22)
	accent.set_shader_parameter("rim_energy", 0.12)
	var light: Color = livery.get("eyes", Kit.EYE_WHITE if his else glow)
	for m in [plate, accent]:
		m.set_shader_parameter("baked", true)
		m.set_shader_parameter("strips", 0.6)
		for k: String in ["strip_l", "strip_r", "strip_hull"]:
			m.set_shader_parameter(k, glow)
		m.set_shader_parameter("halo", light * (0.15 if his else 0.12))
		if his:
			m.set_shader_parameter("copper", 0.85)
			m.set_shader_parameter("steel", 1.0)
		else:
			m.set_shader_parameter("glass_color", Color(glow.r * 0.03 + 0.006, glow.g * 0.03 + 0.006, glow.b * 0.03 + 0.008))
	var eye: StandardMaterial3D = Kit.eye_material(light, Kit.EYE_ENERGY if his else 9.0)
	add_bones(skel)
	for i in 2:
		var k: String = ["L", "R"][i]
		var hand: Transform3D = skel.get_bone_global_rest(skel.find_bone("hand." + k))
		var where := func(n: String) -> Vector3: return skel.get_bone_global_rest(skel.find_bone(n)).origin
		skel.set_meta(&"bore_" + str(i), hand.basis.inverse() * (_back_of_hand(k, where, hand) * 0.058))
	var fine: bool = View.high
	if not _baked.has(fine):
		# The plain one comes ready made; it takes a third of a second to cut.
		# Change the body and make it again: tools/film/seven_bake.gd.
		_baked[fine] = load(READY) if not fine and ResourceLoader.exists(READY) else _bake(skel, fine)
	# Vertices live in bone space, so every bind pose is identity.
	var skin := Skin.new()
	for i in skel.get_bone_count():
		skin.add_bind(i, Transform3D.IDENTITY)
	var body := MeshInstance3D.new()
	body.name = "AndroidBody"
	body.mesh = _baked[fine]
	for i in 3:
		body.set_surface_override_material(i, [plate, accent, eye][i])
	skel.add_child(body)
	body.skin = skin
	body.skeleton = NodePath("..")
	body.custom_aabb = AABB(Vector3(-1.6, -0.6, -1.6), Vector3(3.2, 3.4, 3.2))
	return body


## The barrels can slide by themselves. At rest they lie where the hand has them.
static func add_bones(skel: Skeleton3D) -> void:
	for n: String in GUNS:
		if skel.find_bone(n) < 0:
			var i: int = skel.add_bone(n)
			skel.set_bone_parent(i, skel.find_bone("hand." + n.right(1)))
			skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, Vector3.UP * -STOWED)) # drawn in
			skel.reset_bone_pose(i)
	if skel.get_node_or_null(^"Guns") == null:
		var g := Guns.new()
		g.name = "Guns"
		skel.add_child(g)


## Hand down, the barrel is drawn into its housing. Hand folded back to shoot, it
## runs out and locks. Nobody has to ask it to.
class Guns extends SkeletonModifier3D:
	var kick: Array[float] = [0.0, 0.0] ## left, right: driven back by a shot, 0..1
	var fill: Array[float] = [1.0, 1.0] ## under 1 it is reloading: drawn half in, turning
	var out: Array[float] = [0.0, 0.0]
	var _v: Array[float] = [0.0, 0.0]
	var _b: Array = []

	func _process_modification_with_delta(delta: float) -> void:
		var s: Skeleton3D = get_skeleton()
		if _b.is_empty():
			for k: String in ["L", "R"]:
				_b.append([s.find_bone("gun." + k), s.find_bone("hand." + k), s.find_bone("forearm." + k + ".003")])
		for i in 2:
			var h: Transform3D = s.get_bone_global_pose(_b[i][1])
			var along: float = h.basis.y.normalized().dot((h.origin - s.get_bone_global_pose(_b[i][2]).origin).normalized())
			var want: float = 1.0 if along > 0.2 else 0.0
			var turn: float = 0.0
			if fill[i] < 1.0:
				# Back at once, round while it fills, home with a knock at the end.
				want = minf(want, 0.42 if fill[i] < 0.86 else 1.0)
				turn = TAU * smoothstep(0.08, 0.80, fill[i])
			var d: float = minf(delta, 0.033)
			_v[i] += ((want - out[i]) * 900.0 - _v[i] * 42.0) * d
			out[i] = clampf(out[i] + _v[i] * d, 0.0, 1.06)
			s.set_bone_pose_position(_b[i][0], Vector3.UP * (-STOWED * (1.0 - out[i]) - 0.075 * kick[i]))
			s.set_bone_pose_rotation(_b[i][0], Quaternion.IDENTITY)
			if turn > 0.0:
				# About its own bore, which lies beside the bone.
				var ax: Vector3 = s.get_meta(&"bore_" + str(i), Vector3.ZERO)
				var q := Quaternion(Vector3.UP, turn)
				s.set_bone_pose_rotation(_b[i][0], q)
				s.set_bone_pose_position(_b[i][0], s.get_bone_pose_position(_b[i][0]) + ax - q * ax)


## Everything round: [height, half width, front, back] and how square it is.
static func _round(prof: Array, square: float = 2.4) -> Callable:
	return func(s: Vector2) -> Vector3:
		var i: int = 0
		while i < prof.size() - 2 and s.y > prof[i + 1][0]:
			i += 1
		var f: float = clampf(inverse_lerp(prof[i][0], prof[i + 1][0], s.y), -0.2, 1.2)
		var g: float = f if f < 0.0 or f > 1.0 else lerpf(f, f * f * (3.0 - 2.0 * f), 0.5)
		var x: float = sin(s.x)
		var z: float = cos(s.x)
		var k: int = 2 if z >= 0.0 else 3
		return Vector3(signf(x) * pow(absf(x), 2.0 / square) * lerpf(prof[i][1], prof[i + 1][1], g), s.y,
			signf(z) * pow(absf(z), 2.0 / square) * lerpf(prof[i][k], prof[i + 1][k], g))


static func _bake(skel: Skeleton3D, fine: bool) -> ArrayMesh:
	# Always from the rest pose, whatever he is doing.
	var rest: Array[Transform3D] = []
	for i in skel.get_bone_count():
		rest.append(skel.get_bone_global_rest(i))
	for n: String in GUNS: # drawn as it is when it has run out
		rest[skel.find_bone(n)] = rest[skel.find_bone("hand." + n.right(1))]
	var fwd := Vector3.BACK
	var P := func(n: String) -> Vector3: return rest[skel.find_bone(n)].origin
	var parts: Dictionary = {} ## bone -> [plate, joint]
	var on := func(bone: String, which: int) -> Steel:
		if not parts.has(bone):
			parts[bone] = [Steel.new(), Steel.new()]
		return parts[bone][which]
	var R: int = 24 if fine else 14 ## round things
	var S: int = 14 if fine else 8 ## small round things
	var N: int = 2 if fine else 1 ## plates are cut this much finer

	_trunk(P, on, R, S, N, fine)
	_head(P, on, R, S, fine)
	for s: String in ["L", "R"]:
		_arm(s, P, on, rest[(skel.find_bone("hand." + s))], R, S, N, fine)
		_leg(s, P, on, R, S, N, fine)
	var eyes := Steel.new()
	var h: Transform3D = _head_frame(P)
	for x: float in [-1.0, 1.0]:
		var n: int = 20 if fine else 12
		for j in n:
			var a: float = TAU * float(j) / n
			var b: float = TAU * float(j + 1) / n
			var c: Vector3 = EYE_AT + Vector3(Kit.EYE_X * x, 0, 0)
			eyes.tri(h * (c + Vector3(0, 0, 0.004)), h * (c + Vector3(sin(a) * Kit.EYE_R.x, cos(a) * Kit.EYE_R.y, 0)), h * (c + Vector3(sin(b) * Kit.EYE_R.x, cos(b) * Kit.EYE_R.y, 0)), Color.WHITE)

	var out := ArrayMesh.new()
	for surf in 3:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var c := PackedColorArray()
		var u := PackedVector2Array()
		var ix := PackedInt32Array()
		var bones := PackedInt32Array()
		for bone: String in (parts.keys() if surf < 2 else ["head.001"]):
			var got: Array = (parts[bone][surf] if surf < 2 else eyes).arrays()
			var bi: int = skel.find_bone(bone)
			var inv: Transform3D = rest[bi].affine_inverse()
			var nb: Basis = inv.basis.inverse().transposed()
			var base: int = v.size()
			for p: Vector3 in got[0]:
				v.append(inv * p)
				bones.append_array([bi, 0, 0, 0])
			for q: Vector3 in got[1]:
				n.append((nb * q).normalized())
			c.append_array(got[2])
			u.append_array(got[3])
			for i: int in got[4]:
				ix.append(base + i)
		var w := PackedFloat32Array()
		w.resize(v.size() * 4)
		for i in v.size():
			w[i * 4] = 1.0
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = u
		arr[Mesh.ARRAY_CUSTOM0] = v.to_byte_array().to_float32_array()
		arr[Mesh.ARRAY_BONES] = bones
		arr[Mesh.ARRAY_WEIGHTS] = w
		arr[Mesh.ARRAY_INDEX] = ix
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return out


## Up his back from the bottom of his ribs; +Z is the front of him.
static func _spine_frame(P: Callable) -> Transform3D:
	var s1: Vector3 = P.call("spine1")
	return Kit.along(s1, P.call("neck"), Vector3.BACK)


static func _trunk(P: Callable, on: Callable, R: int, S: int, N: int, fine: bool) -> void:
	var T: Transform3D = _spine_frame(P)
	var hull: Steel = on.call("chest", 0)
	var core: Steel = on.call("chest", 1)
	var chest: Callable = _round([[0.13, 0.135, 0.105, 0.105], [0.20, 0.180, 0.145, 0.130], [0.28, 0.212, 0.176, 0.148], [0.37, 0.232, 0.196, 0.160],
		[0.45, 0.230, 0.182, 0.158], [0.515, 0.190, 0.140, 0.140], [0.565, 0.125, 0.098, 0.108], [0.60, 0.085, 0.074, 0.086]], 2.7)
	# What the plates are bolted to.
	var loops: Array = []
	for h: float in [0.13, 0.20, 0.28, 0.37, 0.45, 0.515, 0.565, 0.60]:
		var l := PackedVector3Array()
		for j in R:
			var p: Vector3 = chest.call(Vector2(TAU * float(j) / R, h))
			l.append(T * Vector3(p.x * 0.96, p.y, p.z * 0.96))
		loops.append(l)
	core.loft(loops, [Steel.DARK])
	for s: float in [-1.0, 1.0]:
		var q := func(a: float, b: float, c: float, d: float, e: float, f: float, g: float, h: float) -> Array:
			return [Vector2(a * s, b), Vector2(c * s, d), Vector2(e * s, f), Vector2(g * s, h)]
		# Front: one long plate each side of the breastbone, the breast itself, the lip under it.
		hull.plate(chest, q.call(0.205, 0.312, 1.08, 0.330, 0.80, 0.522, 0.245, 0.538), 4 * N, 3 * N, 0.022, 0.006, Steel.PLATE, T)
		hull.plate(chest, q.call(0.018, 0.240, 0.68, 0.230, 0.78, 0.300, 0.018, 0.303), 4 * N, N, 0.020, 0.005, Steel.PLATE, T)
		# Collarbone, up to the neck.
		hull.plate(chest, q.call(0.34, 0.545, 1.02, 0.532, 1.20, 0.580, 0.42, 0.592), 3, 1, 0.012, 0.004, Steel.PLATE, T)
		# Louvres at the side, where the heat goes.
		for k in 3:
			hull.plate(chest, q.call(0.80 + 0.02 * k, 0.240 + 0.027 * k, 1.30, 0.246 + 0.027 * k, 1.30, 0.262 + 0.027 * k, 0.80 + 0.02 * k, 0.257 + 0.027 * k), 2, 1, 0.012, 0.004, Steel.PLATE if k == 2 else Steel.COPPER, T)
		# Ribs, folded round him. They catch whatever is burning.
		hull.plate(chest, q.call(0.05, 0.172, 0.94, 0.156, 0.88, 0.219, 0.05, 0.230), 3 * N, N, 0.014, 0.005, Steel.COPPER, T)
		hull.plate(chest, q.call(1.00, 0.158, 2.10, 0.170, 2.10, 0.226, 0.94, 0.220), 3 * N, N, 0.014, 0.005, Steel.COPPER, T)
		hull.plate(chest, q.call(1.42, 0.242, 2.22, 0.246, 2.14, 0.318, 1.42, 0.312), 3 * N, N, 0.014, 0.005, Steel.COPPER, T)
		# Back: the shoulder blade, cut away round the spine, and the plate below it.
		hull.plate(chest, q.call(2.92, 0.352, 2.16, 0.334, 2.40, 0.512, 2.86, 0.532), 4 * N, 3 * N, 0.024, 0.006, Steel.PLATE, T)
		hull.plate(chest, q.call(2.90, 0.252, 2.32, 0.246, 2.26, 0.322, 2.90, 0.338), 3 * N, N, 0.017, 0.005, Steel.PLATE, T)
		hull.plate(chest, q.call(2.90, 0.172, 2.22, 0.172, 2.20, 0.230, 2.90, 0.238), 3 * N, N, 0.014, 0.005, Steel.COPPER, T)
		# A steel arch over the joint.
		var c: Vector3 = T.affine_inverse() * (P.call("upper_arm." + ("L" if s > 0.0 else "R")) as Vector3)
		var arch: Array = []
		var n: int = 14 if fine else 9
		for i in n + 1:
			var a: float = lerpf(-1.75, 1.95, float(i) / n)
			var way := Vector3(0, cos(a), -sin(a))
			var x: float = c.x - s * 0.052
			var o := Vector3(x, c.y, c.z)
			var tail: float = smoothstep(0.0, 0.22, minf(float(i), n - i) / n)
			var r1: float = 0.160 + 0.024 * tail
			var l := PackedVector3Array()
			for e: Vector2 in [Vector2(-0.050, 0.138), Vector2(-0.056, r1 - 0.012), Vector2(-0.044, r1), Vector2(0.022, r1 - 0.004), Vector2(0.034, r1 - 0.016), Vector2(0.034, 0.138)]:
				l.append(T * (o + way * e.y + Vector3(s * e.x * lerpf(0.6, 1.0, tail), 0, 0)))
			arch.append(l)
		hull.loft(arch, [Steel.PLATE])
		# Two thrusters, close in under the shoulder blades.
		var pod: Transform3D = T * Transform3D(Basis(Vector3.RIGHT, PI - 0.16) * Basis(Vector3.BACK, 0.10 * s), Vector3(0.082 * s, 0.440, -0.196))
		hull.turned(pod, [[0.0, 0.018, Steel.EDGE], [0.012, 0.034, Steel.PLATE], [0.100, 0.042, Steel.EDGE], [0.106, 0.036, Steel.DARK], [0.120, 0.036, Steel.EDGE], [0.126, 0.044, Steel.PLATE], [0.190, 0.047, Steel.EDGE], [0.198, 0.041, Steel.DARK], [0.175, 0.030]], S + 4)
		core.turned(pod * Transform3D(Basis.IDENTITY, Vector3(0, 0.170, 0)), [[0.0, 0.026, Steel.GLOW], [0.016, 0.022]], S)
		if fine:
			for b: Vector2 in [Vector2(0.36, 0.345), Vector2(0.36, 0.508), Vector2(0.74, 0.500), Vector2(0.96, 0.350), Vector2(2.80, 0.372), Vector2(2.80, 0.505), Vector2(2.30, 0.356)]:
				var at: Vector3 = chest.call(Vector2(b.x * s, b.y))
				var nrm: Vector3 = Vector3(at.x, 0, at.z * 1.2).normalized()
				hull.turned(T * Kit.along(at + nrm * 0.019, at + nrm, Vector3.UP), [[0.0, 0.0065, Steel.EDGE], [0.004, 0.0065, Steel.EDGE], [0.0055, 0.004]], 6)
			# What feeds the arm.
			for k in 3:
				var y: float = 0.36 + 0.035 * k
				core.hose([T * Vector3(s * 0.15, y - 0.05, 0.09), T * Vector3(s * 0.215, y - 0.01, 0.105 - 0.02 * k), T * Vector3(s * 0.245, y + 0.03, 0.045 - 0.02 * k)], 0.010, 7, Steel.DARK)
	# The breastbone.
	hull.plate(chest, [Vector2(-0.175, 0.312), Vector2(0.175, 0.312), Vector2(0.215, 0.538), Vector2(-0.215, 0.538)], 2 * N, 3 * N, 0.025, 0.006, Steel.PLATE, T)
	# His spine, outside him, with five lights in it.
	for k in 5:
		var y: float = 0.176 + 0.072 * k
		var back: float = (chest.call(Vector2(PI, y + 0.03)) as Vector3).z
		core.box(T * Transform3D(Basis(Vector3.RIGHT, 0.06 * (2 - k)), Vector3(0, y, back - 0.004)), 0.033 - 0.002 * absf(k - 2.0), 0.020, 0.0, 0.060, 0.007, Steel.PLATE)
		var z: float = back - 0.0255
		var a: Vector3 = T * Vector3(0.0125, y + 0.012, z)
		var b: Vector3 = T * Vector3(-0.0125, y + 0.012, z)
		var c: Vector3 = T * Vector3(-0.0125, y + 0.049, z)
		var d: Vector3 = T * Vector3(0.0125, y + 0.049, z)
		core.tri(a, d, c, Steel.SPINE, Vector2(0, k / 5.0 + 0.001), Vector2(0, (k + 1) / 5.0 - 0.001), Vector2(1, (k + 1) / 5.0 - 0.001))
		core.tri(a, c, b, Steel.SPINE, Vector2(0, k / 5.0 + 0.001), Vector2(1, (k + 1) / 5.0 - 0.001), Vector2(1, k / 5.0 + 0.001))
	# The ring his neck comes out of.
	hull.turned(T * Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0, 0.572, -0.004)), [[0.0, 0.112, Steel.PLATE], [0.018, 0.104, Steel.EDGE], [0.026, 0.092, Steel.DARK], [0.012, 0.074]], R)

	# The waist: dark strands, one turn for each joint so it can bend.
	var hips: Vector3 = P.call("hips")
	var up: Vector3 = T.basis.y
	for w: Array in [["spine2", -0.028, 0.155, 0.104, 0.098], ["spine1", -0.105, 0.105, 0.098, 0.094], ["hips", -0.02, 0.13, 0.112, 0.102]]:
		var o: Vector3 = P.call(w[0])
		var at := Transform3D(Basis(T.basis.x * 1.0, T.basis.y, T.basis.z * 0.80), o)
		(on.call(w[0], 1) as Steel).turned(at, [[w[1], w[3] * 0.72, Steel.DARK], [w[1] + 0.03, w[3], Steel.DARK], [(w[1] + w[2]) * 0.5, w[4], Steel.DARK], [w[2] - 0.03, w[3], Steel.DARK], [w[2], w[3] * 0.72]], 44 if fine else 24, 0.17)
	var belly: Callable = _round([[-0.10, 0.104, 0.084, 0.084], [0.12, 0.102, 0.082, 0.082]], 2.2)
	for k: Array in [["spine1", -0.055, 0.0], ["spine2", 0.005, 0.0]]:
		var o := Transform3D(T.basis, P.call(k[0]))
		var st: Steel = on.call(k[0], 1)
		# A small guard at the front, one behind.
		st.plate(belly, [Vector2(-0.50, k[1]), Vector2(0.50, k[1]), Vector2(0.56, k[1] + 0.052), Vector2(-0.56, k[1] + 0.052)], 2 * N, 1, 0.012, 0.005, Steel.PLATE, o)
		st.plate(belly, [Vector2(PI - 0.36, k[1]), Vector2(PI + 0.36, k[1]), Vector2(PI + 0.32, k[1] + 0.052), Vector2(PI - 0.32, k[1] + 0.052)], 2 * N, 1, 0.014, 0.005, Steel.PLATE, o)

	# Hips.
	var H := Transform3D(T.basis, hips)
	var pel: Callable = _round([[-0.15, 0.055, 0.060, 0.066], [-0.09, 0.120, 0.098, 0.112], [-0.01, 0.158, 0.116, 0.128], [0.055, 0.156, 0.112, 0.120], [0.085, 0.140, 0.104, 0.110]], 2.6)
	loops = []
	for h: float in [-0.15, -0.09, -0.01, 0.055, 0.085]:
		var l := PackedVector3Array()
		for j in R:
			var p: Vector3 = pel.call(Vector2(TAU * float(j) / R, h))
			l.append(H * Vector3(p.x * 0.95, p.y, p.z * 0.95))
		loops.append(l)
	(on.call("hips", 1) as Steel).loft(loops, [Steel.DARK])
	var hp: Steel = on.call("hips", 0)
	hp.plate(pel, [Vector2(-0.20, -0.128), Vector2(0.20, -0.128), Vector2(0.52, 0.030), Vector2(-0.52, 0.030)], 2 * N, 2 * N, 0.016, 0.005, Steel.PLATE, H)
	hp.plate(pel, [Vector2(PI - 0.24, -0.112), Vector2(PI + 0.24, -0.112), Vector2(PI + 0.40, 0.030), Vector2(PI - 0.40, 0.030)], 2 * N, 2 * N, 0.016, 0.005, Steel.PLATE, H)
	for s: float in [-1.0, 1.0]:
		hp.plate(pel, [Vector2(0.62 * s, 0.000), Vector2(2.62 * s, 0.000), Vector2(2.62 * s, 0.066), Vector2(0.62 * s, 0.066)], 4 * N, 1, 0.016, 0.005, Steel.PLATE, H)
		hp.plate(pel, [Vector2(2.02 * s, -0.080), Vector2(2.80 * s, -0.100), Vector2(2.62 * s, -0.012), Vector2(1.90 * s, -0.012)], 2 * N, N, 0.014, 0.005, Steel.PLATE, H)


static func _head_frame(P: Callable) -> Transform3D:
	var hd: Vector3 = P.call("head.001")
	return Kit.along(hd, P.call("headcore") * Vector3(1, 1, 0) + Vector3(0, 0, hd.z + 0.02), Vector3.BACK)


## x to his left, y up, z out of his face, from the bone in the middle of his jaw.
static func _head(P: Callable, on: Callable, R: int, S: int, fine: bool) -> void:
	var H: Transform3D = _head_frame(P)
	var st: Steel = on.call("head.001", 0)
	var dk: Steel = on.call("head.001", 1)
	var k: int = 4 if fine else 2
	var ring := func(top: float, bottom: float, y0: float, y1: float, r: float, z: float) -> PackedVector3Array:
		var l: PackedVector3Array = Steel.trap(top, bottom, y0, y1, r, k, z)
		return H * l
	# The box his eyes are in: wider below than above, framed in steel, glass set back in it.
	st.loft([ring.call(0.070, 0.084, 0.142, 0.246, 0.024, -0.152), ring.call(0.094, 0.110, 0.122, 0.268, 0.028, -0.138), ring.call(0.104, 0.121, 0.116, 0.276, 0.026, -0.105),
		ring.call(0.107, 0.125, 0.116, 0.279, 0.022, 0.020), ring.call(0.107, 0.125, 0.116, 0.279, 0.022, 0.070)], [Steel.EDGE, Steel.PLATE, Steel.PLATE, Steel.PLATE], true, false)
	st.loft([ring.call(0.107, 0.125, 0.116, 0.279, 0.022, 0.070), ring.call(0.103, 0.121, 0.120, 0.275, 0.020, 0.074), ring.call(0.103, 0.121, 0.120, 0.275, 0.020, 0.080), ring.call(0.110, 0.130, 0.112, 0.283, 0.022, 0.086),
		ring.call(0.112, 0.132, 0.110, 0.285, 0.022, 0.132), ring.call(0.106, 0.126, 0.116, 0.279, 0.020, 0.140), ring.call(0.096, 0.114, 0.132, 0.264, 0.018, 0.140), ring.call(0.092, 0.109, 0.136, 0.260, 0.018, 0.134), ring.call(0.090, 0.107, 0.138, 0.258, 0.018, 0.112)],
		[Steel.DARK, Steel.DARK, Steel.EDGE, Steel.PLATE, Steel.EDGE, Steel.PLATE, Steel.EDGE, Steel.DARK], false, false)
	# The glass, a little rounder than flat.
	var gx: int = 8 if fine else 4
	var gy: int = 5 if fine else 2
	var pane := func(i: int, j: int) -> Vector3:
		var x: float = float(i) / gx * 2.0 - 1.0
		var y: float = float(j) / gy
		return H * Vector3(x * lerpf(0.1075, 0.0905, y), lerpf(0.137, 0.259, y), 0.112 + 0.013 * (1.0 - x * x) * (0.5 + 0.5 * sin(y * PI)))
	for i in gx:
		for j in gy:
			var a := Vector2(float(i) / gx, float(j) / gy)
			var b := Vector2(float(i + 1) / gx, float(j + 1) / gy)
			# Wound to look out of his face.
			dk.tri(pane.call(i, j), pane.call(i, j + 1), pane.call(i + 1, j + 1), Steel.GLASS, a, Vector2(a.x, b.y), b)
			dk.tri(pane.call(i, j), pane.call(i + 1, j + 1), pane.call(i + 1, j), Steel.GLASS, a, b, Vector2(b.x, a.y))
	# Under it, set back: the face plate, the vent he has for a nose.
	st.loft([ring.call(0.098, 0.090, 0.030, 0.118, 0.012, -0.110), ring.call(0.116, 0.108, 0.040, 0.118, 0.010, -0.060), ring.call(0.118, 0.110, 0.042, 0.118, 0.010, 0.040), ring.call(0.108, 0.096, 0.044, 0.118, 0.010, 0.104), ring.call(0.098, 0.084, 0.050, 0.114, 0.008, 0.112)],
		[Steel.PLATE, Steel.PLATE, Steel.PLATE, Steel.EDGE])
	st.loft([ring.call(0.037, 0.030, 0.064, 0.106, 0.004, 0.105), ring.call(0.037, 0.030, 0.064, 0.106, 0.004, 0.124), ring.call(0.034, 0.027, 0.067, 0.103, 0.004, 0.127)], [Steel.PLATE, Steel.EDGE])
	for i in 3:
		var y: float = 0.073 + 0.011 * i
		var z: float = 0.1275
		dk.quad(H * Vector3(-0.021 - 0.001 * i, y, z), H * Vector3(0.021 + 0.001 * i, y, z), H * Vector3(0.021 + 0.001 * i, y + 0.0055, z), H * Vector3(-0.021 - 0.001 * i, y + 0.0055, z), Steel.DARK)
	# Jaw: two folded sides that come forward and meet in a chin.
	# Between them it is open, down to the neck, and dark.
	for s: float in [-1.0, 1.0]:
		var jaw: Array = []
		for p: Array in [[0.122, -0.072, 0.028, 0.092], [0.128, -0.030, 0.010, 0.090], [0.126, 0.034, -0.018, 0.076], [0.110, 0.092, -0.052, 0.056], [0.088, 0.112, -0.064, 0.047], [0.066, 0.121, -0.052, 0.046], [0.060, 0.116, -0.046, 0.046]]:
			var o := Vector3(p[0] * s, 0, p[1] - 0.01)
			var in_: Vector3 = -Vector3(p[0] * s, 0, p[1]).normalized()
			var l := PackedVector3Array()
			for e: Vector2 in [Vector2(0.018, p[2] + 0.004), Vector2(0.005, p[2]), Vector2(0.0, p[2] + 0.006), Vector2(0.004, p[3] - 0.004), Vector2(0.008, p[3]), Vector2(0.018, p[3])]:
				l.append(H * (o + in_ * e.x + Vector3.UP * e.y))
			jaw.append(l)
		st.loft(jaw, [Steel.PLATE])
	for i in 3:
		dk.box(H * Transform3D(Basis.IDENTITY, Vector3(0, 0.022 - 0.022 * i, 0.088 - 0.006 * i)), 0.062, 0.010, 0.0, 0.012, 0.003, Steel.DARK)
	# Nothing behind the teeth but works.
	dk.loft([_oval(H, 0.070, 0.074, -0.038, -0.004, S + 4), _oval(H, 0.104, 0.098, 0.0, -0.002, S + 4), _oval(H, 0.106, 0.100, 0.125, -0.004, S + 4)], [Steel.DARK])
	# Ears.
	for s: float in [-1.0, 1.0]:
		var at: Transform3D = H * Kit.along(Vector3(0.112 * s, 0.112, -0.022), Vector3(0.3 * s, 0.112, -0.022), Vector3.BACK)
		st.turned(at, [[0.0, 0.043, Steel.PLATE], [0.026, 0.043, Steel.EDGE], [0.032, 0.037, Steel.DARK], [0.028, 0.030, Steel.DARK], [0.028, 0.024, Steel.EDGE], [0.034, 0.021, Steel.PLATE]], R)
	# The back of it: a cover with a seam, and where the neck plugs in.
	st.box(H * Transform3D(Basis.IDENTITY, Vector3(0, 0.0, -0.106)), 0.054, 0.020, 0.036, 0.126, 0.007, Steel.PLATE, 1.15)
	for i in 3:
		var y: float = 0.176 + 0.020 * i
		dk.box(H * Transform3D(Basis.IDENTITY, Vector3(0, y, -0.150)), 0.046, 0.006, 0.0, 0.009, 0.002, Steel.DARK)

	# Neck: a dark column of cable, two hoses at the front of it.
	var n0: Vector3 = P.call("neck")
	var n1: Vector3 = H * Vector3(0, 0.02, -0.014)
	var nk: Steel = on.call("neck", 1)
	var N0: Transform3D = Kit.along(n0, n1, Vector3.BACK)
	var ln: float = n0.distance_to(n1)
	nk.turned(N0, [[-0.06, 0.056, Steel.DARK], [0.0, 0.066, Steel.DARK], [ln * 0.5, 0.058, Steel.DARK], [ln, 0.064, Steel.DARK], [ln + 0.02, 0.050]], 32 if fine else 18, 0.17)
	for s: float in [-1.0, 1.0]:
		nk.hose([N0 * Vector3(0.060 * s, -0.05, 0.030), N0 * Vector3(0.072 * s, ln * 0.35, 0.044), N0 * Vector3(0.058 * s, ln * 0.75, 0.054), N0 * Vector3(0.045 * s, ln + 0.02, 0.040)], 0.0115, 6 if fine else 5, Steel.PLATE)
		if fine:
			nk.hose([N0 * Vector3(0.036 * s, -0.05, -0.056), N0 * Vector3(0.046 * s, ln * 0.4, -0.070), N0 * Vector3(0.034 * s, ln, -0.056)], 0.012, 7, Steel.DARK)
	for y: float in [0.30, 0.62]:
		nk.turned(N0, [[ln * y - 0.007, 0.060, Steel.PLATE], [ln * y - 0.004, 0.068, Steel.PLATE], [ln * y + 0.004, 0.068, Steel.PLATE], [ln * y + 0.007, 0.060]], R)


static func _oval(at: Transform3D, rx: float, rz: float, y: float, z: float, n: int) -> PackedVector3Array:
	var l := PackedVector3Array()
	for j in n:
		var a: float = TAU * float(j) / n
		l.append(at * Vector3(sin(a) * rx, y, cos(a) * rz + z))
	return l


static func _arm(s: String, P: Callable, on: Callable, hand: Transform3D, R: int, S: int, N: int, fine: bool) -> void:
	var T: Transform3D = _spine_frame(P)
	var x: float = 1.0 if s == "L" else -1.0
	var ua: Vector3 = P.call("upper_arm." + s)
	var fa: Vector3 = P.call("forearm." + s)
	var wr: Vector3 = P.call("hand." + s)
	var out: Vector3 = T.basis.x * x
	# The shoulder: a drum on its side with a flat lid. It stays where it is and the arm turns in it.
	var drum: Transform3D = Kit.along(ua, ua + out + T.basis.y * 0.10, T.basis.y)
	(on.call("shoulder." + s, 0) as Steel).turned(drum, [[-0.060, 0.090, Steel.DARK], [-0.030, 0.122, Steel.DARK], [-0.018, 0.122, Steel.EDGE], [-0.012, 0.132, Steel.PLATE], [0.050, 0.137, Steel.EDGE], [0.056, 0.129, Steel.DARK], [0.064, 0.129, Steel.EDGE],
		[0.070, 0.136, Steel.PLATE], [0.122, 0.129, Steel.EDGE], [0.132, 0.118, Steel.DARK], [0.127, 0.111, Steel.EDGE], [0.136, 0.106, Steel.PLATE], [0.143, 0.066, Steel.PLATE], [0.145, 0.020]], R + 4)
	var up: Steel = on.call("upper_arm." + s, 0)
	var uj: Steel = on.call("upper_arm." + s, 1)
	var U: Transform3D = Kit.along(ua, fa, out)
	var l1: float = ua.distance_to(fa)
	# So there is still a shoulder when somebody has only the arm.
	uj.turned(U, [[-0.080, 0.030, Steel.DARK], [-0.056, 0.070, Steel.DARK], [0.0, 0.086, Steel.DARK], [0.050, 0.074, Steel.DARK], [l1, 0.056]], S + 4)
	up.turned(U, [[0.062, 0.074, Steel.EDGE], [0.068, 0.084, Steel.PLATE], [0.120, 0.090, Steel.PLATE], [0.165, 0.086, Steel.EDGE], [0.171, 0.079, Steel.DARK], [0.180, 0.079, Steel.EDGE], [0.186, 0.085, Steel.COPPER], [l1 - 0.022, 0.078, Steel.EDGE], [l1 - 0.016, 0.066]], R)
	# Elbow: a hinge you can see.
	var f3: Vector3 = P.call("forearm." + s + ".003")
	var fd: Vector3 = (wr - f3).normalized()
	var hinge: Vector3 = (fa - ua).normalized().cross(fd)
	hinge = hinge.normalized() if hinge.length() > 0.05 else out
	if hinge.dot(out) < 0.0:
		hinge = -hinge
	(on.call("forearm." + s, 1) as Steel).turned(Kit.along(fa - hinge * 0.066, fa + hinge, fd), [[0.0, 0.040, Steel.PLATE], [0.006, 0.050, Steel.PLATE], [0.020, 0.050, Steel.DARK], [0.024, 0.062, Steel.DARK], [0.108, 0.062, Steel.DARK], [0.112, 0.050, Steel.PLATE], [0.126, 0.050, Steel.PLATE], [0.132, 0.040]], S + 4)
	(on.call("forearm." + s, 1) as Steel).turned(Kit.along(fa, f3, fwd_of(fd)), [[0.0, 0.058, Steel.DARK], [fa.distance_to(f3) + 0.03, 0.060]], S + 4)

	# Forearm: a dark bone in three folded plates, open along the seams.
	var back: Vector3 = _back_of_hand(s, P, hand)
	var F: Transform3D = Kit.along(f3 - fd * 0.075, wr, back)
	var l2: float = f3.distance_to(wr) + 0.075
	var sh: Callable = _round([[0.0, 0.066, 0.068, 0.068], [0.09, 0.086, 0.088, 0.086], [0.20, 0.084, 0.084, 0.082], [l2 - 0.05, 0.062, 0.064, 0.060], [l2, 0.056, 0.058, 0.054]], 2.7)
	var fp: Steel = on.call("forearm." + s + ".003", 0)
	(on.call("forearm." + s + ".003", 1) as Steel).turned(F, [[0.0, 0.056, Steel.DARK], [0.09, 0.076, Steel.DARK], [0.20, 0.074, Steel.DARK], [l2 - 0.05, 0.054, Steel.DARK], [l2 - 0.012, 0.048, Steel.PLATE], [l2, 0.044]], S + 4)
	var low: float = l2 * 0.60
	for k in 3:
		var a: float = TAU * k / 3.0
		fp.plate(sh, [Vector2(a - 0.98, 0.012 if k != 0 else 0.0), Vector2(a + 0.98, 0.012 if k != 0 else 0.0), Vector2(a + 0.98, low - 0.02), Vector2(a - 0.98, low - 0.02)], 3 * N, 3 * N, 0.012, 0.005, Steel.PLATE, F)
	for k in 2:
		var a: float = PI * k + PI * 0.5
		fp.plate(sh, [Vector2(a - 1.42, low), Vector2(a + 1.42, low), Vector2(a + 1.42, l2 - 0.030), Vector2(a - 1.42, l2 - 0.030)], 4 * N, 2 * N, 0.010, 0.005, Steel.PLATE, F)

	# Hand: a narrow palm, three fingers and a thumb, every joint of them.
	var ki: Vector3 = P.call("f_index.01." + s)
	var km: Vector3 = P.call("f_middle.01." + s)
	var kr: Vector3 = P.call("f_ring.01." + s)
	var kn: Vector3 = (ki + km + kr) / 3.0
	var across: Vector3 = (ki - kr).normalized()
	var pn: Vector3 = across.cross((kn - wr).normalized()).normalized()
	var hp: Steel = on.call("hand." + s, 0)
	var hj: Steel = on.call("hand." + s, 1)
	hj.turned(Kit.along(wr - fd * 0.022, wr + fd, back), [[0.0, 0.032, Steel.DARK], [0.012, 0.042, Steel.DARK], [0.036, 0.042, Steel.DARK], [0.048, 0.030]], S)
	var pl: float = wr.distance_to(kn)
	var pf: Transform3D = Kit.along(wr + (kn - wr) * 0.12, kn, pn)
	hj.box(pf, 0.054, 0.020, 0.0, pl * 0.94, 0.008, Steel.DARK, 1.08)
	hp.box(pf * Transform3D(Basis.IDENTITY, Vector3(0, 0, -signf(pn.dot(back)) * -0.014)), 0.050, 0.016, 0.012, pl * 0.80, 0.006, Steel.PLATE, 1.05)
	for f: String in ["f_index", "f_middle", "f_ring", "thumb"]:
		var a: Vector3 = P.call(f + ".01." + s)
		var b: Vector3 = P.call(f + ".02." + s)
		var c: Vector3 = P.call(f + ".03." + s)
		var r: float = 0.0175 if f == "thumb" else 0.0155
		var i: int = 0
		for g: Array in [[a, b], [b, c], [c, c + (c - b) * 0.95]]:
			var bone: String = "%s.0%d.%s" % [f, i + 1, s]
			var L: Transform3D = Kit.along(g[0], g[1], pn)
			var d: float = (g[0] as Vector3).distance_to(g[1])
			(on.call(bone, 0) as Steel).box(L, r, r * 1.05, 0.010, d - 0.003, 0.004, Steel.PLATE, 0.90)
			if fine or i == 0:
				(on.call(bone, 1) as Steel).turned(Kit.along((g[0] as Vector3) - across * r * 0.95, (g[0] as Vector3) + across, pn), [[0.0, r * 0.86, Steel.DARK], [r * 1.9, r * 0.86]], 8 if fine else 6)
			else:
				(on.call(bone, 1) as Steel).box(L, r * 0.7, r * 0.75, -0.012, 0.016, 0.002, Steel.DARK)
			i += 1

	# The gun, along the back of the forearm and the hand: a housing with six lights
	# on it, and a barrel that slides. It ends at hand +Y 0.4, where the shots do.
	var bd: Vector3 = hand.basis.y.normalized()
	var G: Transform3D = Kit.along(wr + back * 0.058, wr + back * 0.058 + bd, back)
	hp.loft([_eight(G, 0.030, 0.026, -0.175), _eight(G, 0.042, 0.036, -0.155), _eight(G, 0.046, 0.040, -0.02), _eight(G, 0.046, 0.040, 0.085), _eight(G, 0.040, 0.034, 0.100)], [Steel.EDGE, Steel.PLATE, Steel.PLATE, Steel.EDGE])
	hj.turned(G, [[0.09, 0.034, Steel.DARK], [0.128, 0.034, Steel.DARK]], S)
	var code: Color = Steel.MAG_L if s == "L" else Steel.MAG_R
	for side: Array in [[Vector3(0, 0, 1), Vector3(1, 0, 0), 0.0412, 0.013], [Vector3(1, 0, 0), Vector3(0, 0, -1), 0.0472, 0.010], [Vector3(-1, 0, 0), Vector3(0, 0, 1), 0.0472, 0.010]]:
		var o: Vector3 = side[0] * side[2]
		var w: Vector3 = side[1] * side[3]
		var a: Vector3 = o - w + Vector3.UP * -0.125
		var b: Vector3 = o + w + Vector3.UP * -0.125
		var h := Vector3.UP * 0.200
		var fr: int = hj.v.size()
		hj.quad(G * a, G * b, G * (b + h), G * (a + h), code)
		if (G.basis * side[0]).dot((hj.v[fr + 2] - hj.v[fr]).cross(hj.v[fr + 1] - hj.v[fr])) < 0.0:
			hj._flip(fr)
	var gb: Steel = on.call("gun." + s, 0)
	var gj: Steel = on.call("gun." + s, 1)
	gb.turned(G, [[0.112, 0.030, Steel.EDGE], [0.118, 0.040, Steel.PLATE], [0.200, 0.040, Steel.EDGE], [0.206, 0.034, Steel.DARK], [0.216, 0.034, Steel.EDGE], [0.222, 0.039, Steel.PLATE], [0.262, 0.037, Steel.EDGE], [0.268, 0.030, Steel.DARK], [0.276, 0.030]], S + 4)
	gj.turned(G, [[0.10, 0.026, Steel.DARK], [0.335, 0.026, Steel.PLATE], [0.340, 0.035, Steel.PLATE], [0.366, 0.036, Steel.GLOW], [0.374, 0.036, Steel.PLATE], [0.394, 0.033, Steel.DARK], [0.396, 0.022, Steel.DARK], [0.360, 0.020, Steel.GLOW], [0.358, 0.004]], S + 4)
	if fine:
		for k in 3:
			var a: float = TAU * k / 3.0
			gj.hose([G * Vector3(sin(a) * 0.034, 0.27, cos(a) * 0.034), G * Vector3(sin(a) * 0.034, 0.345, cos(a) * 0.034)], 0.0055, 6, Steel.PLATE)


static func _eight(at: Transform3D, hx: float, hz: float, y: float) -> PackedVector3Array:
	var b: float = minf(hx, hz) * 0.42
	var l := PackedVector3Array()
	for p: Vector2 in [Vector2(hx - b, hz), Vector2(hx, hz - b), Vector2(hx, b - hz), Vector2(hx - b, -hz), Vector2(b - hx, -hz), Vector2(-hx, b - hz), Vector2(-hx, hz - b), Vector2(b - hx, hz)]:
		l.append(at * Vector3(p.x, y, p.y))
	return l


static func fwd_of(d: Vector3) -> Vector3:
	return Vector3.BACK if absf(d.z) < 0.9 else Vector3.UP


## Which way the back of the hand looks: where the gun lies.
static func _back_of_hand(s: String, P: Callable, hand: Transform3D) -> Vector3:
	var a: Vector3 = ((P.call("f_index.01." + s) as Vector3) - (P.call("f_ring.01." + s) as Vector3)).normalized()
	return -(a.cross(hand.basis.y.normalized()).normalized())


static func _leg(s: String, P: Callable, on: Callable, R: int, S: int, N: int, fine: bool) -> void:
	var x: float = 1.0 if s == "L" else -1.0
	var side: Vector3 = _spine_frame(P).basis.x * x
	var th: Vector3 = P.call("thigh." + s)
	var kn: Vector3 = P.call("knee." + s)
	var shn: Vector3 = P.call("shin." + s)
	var ft: Vector3 = P.call("foot." + s)
	var toe: Vector3 = P.call("toe." + s)
	# Hip: a disc at the side of him, dark inside.
	(on.call("thigh." + s, 1) as Steel).turned(Kit.along(th - side * 0.030, th + side, Vector3.BACK), [[0.0, 0.070, Steel.DARK], [0.030, 0.088, Steel.DARK], [0.076, 0.080, Steel.DARK], [0.080, 0.066, Steel.PLATE], [0.094, 0.064, Steel.PLATE], [0.100, 0.052, Steel.DARK], [0.096, 0.040, Steel.PLATE], [0.100, 0.034]], R)
	var T: Transform3D = Kit.along(th, kn, Vector3.BACK)
	var l1: float = th.distance_to(kn)
	(on.call("thigh." + s, 1) as Steel).turned(T, [[0.0, 0.074, Steel.DARK], [0.08, 0.094, Steel.DARK], [0.20, 0.086, Steel.DARK], [l1, 0.058]], 26 if fine else 16, 0.07)
	var tp: Steel = on.call("thigh." + s, 0)
	var on_t: Callable = _round([[0.03, 0.100, 0.104, 0.108], [0.11, 0.112, 0.118, 0.116], [0.22, 0.100, 0.106, 0.098], [l1 - 0.03, 0.076, 0.082, 0.074]], 2.6)
	var o: float = 1.0 if T.basis.x.dot(side) > 0.0 else -1.0 ## which way round is outwards
	tp.plate(on_t, [Vector2(-0.80, 0.075), Vector2(0.80, 0.075), Vector2(0.72, l1 - 0.045), Vector2(-0.72, l1 - 0.045)], 3 * N, 4 * N, 0.014, 0.006, Steel.PLATE, T)
	tp.plate(on_t, [Vector2(0.94 * o, 0.110), Vector2(2.18 * o, 0.110), Vector2(2.10 * o, 0.215), Vector2(0.92 * o, 0.215)], 3 * N, 2 * N, 0.013, 0.006, Steel.PLATE, T)
	tp.plate(on_t, [Vector2(0.92 * o, 0.228), Vector2(2.10 * o, 0.228), Vector2(2.04 * o, l1 - 0.050), Vector2(0.90 * o, l1 - 0.050)], 3 * N, N, 0.012, 0.005, Steel.COPPER, T)
	tp.plate(on_t, [Vector2(2.34 * o, 0.105), Vector2(5.30 * o, 0.120), Vector2(5.30 * o, l1 - 0.090), Vector2(2.28 * o, l1 - 0.090)], 5 * N, 3 * N, 0.013, 0.006, Steel.PLATE, T)
	# Knee.
	var kj: Steel = on.call("knee." + s, 1)
	kj.turned(Kit.along(kn - side * 0.068, kn + side, Vector3.BACK), [[0.0, 0.044, Steel.PLATE], [0.008, 0.054, Steel.PLATE], [0.020, 0.054, Steel.DARK], [0.024, 0.064, Steel.DARK], [0.112, 0.064, Steel.DARK], [0.116, 0.054, Steel.PLATE], [0.128, 0.054, Steel.PLATE], [0.136, 0.044]], S + 6)
	kj.turned(Kit.along(kn, shn, Vector3.BACK), [[0.0, 0.056, Steel.DARK], [kn.distance_to(shn) + 0.04, 0.062]], S + 4)
	var kt: Transform3D = Kit.along(kn, shn, Vector3.BACK)
	var cap: Callable = _round([[-0.055, 0.050, 0.066, 0.05], [0.0, 0.066, 0.082, 0.05], [0.075, 0.056, 0.072, 0.05]], 3.2)
	(on.call("knee." + s, 0) as Steel).plate(cap, [Vector2(-0.85, -0.050), Vector2(0.85, -0.050), Vector2(0.75, 0.072), Vector2(-0.75, 0.072)], 2 * N, 3 * N, 0.012, 0.006, Steel.PLATE, kt)
	# Shin: a keel at the front, the calf behind it.
	var A: Transform3D = Kit.along(shn, ft, Vector3.BACK)
	var l2: float = shn.distance_to(ft)
	(on.call("shin." + s, 1) as Steel).turned(A, [[-0.04, 0.056, Steel.DARK], [0.06, 0.070, Steel.DARK], [0.20, 0.062, Steel.DARK], [l2 - 0.06, 0.044, Steel.DARK], [l2, 0.046]], 22 if fine else 14, 0.07)
	var on_s: Callable = _round([[0.0, 0.074, 0.080, 0.080], [0.09, 0.086, 0.090, 0.104], [0.20, 0.076, 0.080, 0.090], [l2 - 0.05, 0.054, 0.060, 0.058]], 2.6)
	var sp: Steel = on.call("shin." + s, 0)
	sp.plate(on_s, [Vector2(-1.10, 0.000), Vector2(1.10, 0.000), Vector2(0.95, l2 - 0.075), Vector2(-0.95, l2 - 0.075)], 4 * N, 4 * N, 0.014, 0.006, Steel.PLATE, A)
	sp.plate(on_s, [Vector2(PI - 1.45, 0.030), Vector2(PI + 1.45, 0.030), Vector2(PI + 1.35, 0.205), Vector2(PI - 1.35, 0.205)], 4 * N, 3 * N, 0.013, 0.006, Steel.PLATE, A)
	sp.plate(on_s, [Vector2(PI - 1.35, 0.220), Vector2(PI + 1.35, 0.220), Vector2(PI + 1.20, l2 - 0.120), Vector2(PI - 1.20, l2 - 0.120)], 4 * N, N, 0.011, 0.005, Steel.COPPER, A)
	# Foot: flat on the ground when the ankle is as high as it stands, and bent at the toe.
	var d: Vector3 = (toe - ft).normalized()
	var ax: Vector3 = d.cross(Vector3.UP).normalized()
	var f: Vector3 = d.rotated(ax, 0.571)
	var u: Vector3 = ax.cross(f).normalized()
	var fr := Transform3D(Basis(u.cross(f).normalized(), u, f), ft)
	var fp: Steel = on.call("foot." + s, 0)
	var fj: Steel = on.call("foot." + s, 1)
	fj.turned(Kit.along(ft - side * 0.052, ft + side, f), [[0.0, 0.036, Steel.PLATE], [0.008, 0.044, Steel.PLATE], [0.018, 0.044, Steel.DARK], [0.022, 0.050, Steel.DARK], [0.082, 0.050, Steel.DARK], [0.086, 0.044, Steel.PLATE], [0.096, 0.044, Steel.PLATE], [0.104, 0.036]], S + 4)
	var k: int = 2 if fine else 1
	var sole := func(w1: float, w0: float, y1: float, z: float) -> PackedVector3Array:
		return fr * Steel.trap(w1, w0, -0.143, y1, 0.012, k, z)
	fp.loft([sole.call(0.030, 0.040, -0.075, -0.092), sole.call(0.036, 0.048, -0.055, -0.082), sole.call(0.040, 0.054, -0.020, -0.035), sole.call(0.040, 0.058, -0.030, 0.045), sole.call(0.048, 0.064, -0.064, 0.120), sole.call(0.050, 0.066, -0.084, 0.180), sole.call(0.046, 0.062, -0.090, 0.186)],
		[Steel.EDGE, Steel.PLATE, Steel.PLATE, Steel.PLATE, Steel.PLATE, Steel.EDGE])
	fj.box(fr * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.190)), 0.050, 0.016, -0.138, -0.094, 0.004, Steel.DARK)
	(on.call("toe." + s, 0) as Steel).loft([sole.call(0.046, 0.062, -0.090, 0.196), sole.call(0.050, 0.066, -0.088, 0.202), sole.call(0.048, 0.064, -0.096, 0.250), sole.call(0.038, 0.052, -0.110, 0.286), sole.call(0.028, 0.040, -0.120, 0.296)],
		[Steel.EDGE, Steel.PLATE, Steel.PLATE, Steel.EDGE])
