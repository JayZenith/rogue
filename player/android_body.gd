extends RefCounted
## Replaces the boxy robot meshes with a sleek, athletic humanoid android
## built from lofted anatomy (android_kit.gd), rigidly attached to the
## existing skeleton so every animation, IK and aim modifier keeps working.

const Kit = preload("res://effects_shared/android_kit.gd")


static var _baked: ArrayMesh = null


## `livery` may override plate / suit / joint / glow colours (rogue swarm).
static func build(skel: Skeleton3D, livery: Dictionary = {}) -> Node3D:
	for mi in skel.find_children("*", "MeshInstance3D", false, false):
		if (mi as MeshInstance3D).skin != null or mi.name.begins_with("Robot") or mi.name.begins_with("00Robot"):
			mi.visible = false
	var glow: Color = livery.get("glow", Color(0.2, 0.5, 1.0))
	var plate := Kit.material(livery.get("plate", Color(0.60, 0.62, 0.66)), Color(0.03, 0.032, 0.036), glow, 3.0, 0.34, 0.5)
	var accent := Kit.material(livery.get("joint", Color(0.17, 0.175, 0.185)), Color(0.05, 0.052, 0.058), glow, 3.0, 0.42, 0.65)
	plate.set_shader_parameter("clearcoat_amount", 0.55)
	plate.set_shader_parameter("wear", 0.42)
	accent.set_shader_parameter("clearcoat_amount", 0.08)
	plate.set_shader_parameter("rim_energy", 0.22)
	accent.set_shader_parameter("rim_energy", 0.12)
	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color(0.02, 0.05, 0.08)
	eye.emission_enabled = true
	eye.emission = glow
	eye.emission_energy_multiplier = 9.0
	for m in [plate, accent]:
		m.set_shader_parameter("baked", true)
	if _baked == null:
		_baked = _bake(skel, plate, accent, eye)
	# One skinned mesh, three surfaces. Vertices live in bone space, so every
	# bind pose is identity.
	var skin := Skin.new()
	for i in skel.get_bone_count():
		skin.add_bind(i, Transform3D.IDENTITY)
	var body := MeshInstance3D.new()
	body.name = "AndroidBody"
	body.mesh = _baked
	for i in 3:
		body.set_surface_override_material(i, [plate, accent, eye][i])
	skel.add_child(body)
	body.skin = skin
	body.skeleton = NodePath("..")
	body.custom_aabb = AABB(Vector3(-1.6, -0.6, -1.6), Vector3(3.2, 3.4, 3.2))
	return body


## Lofts every body part once and merges them into a rigidly weighted mesh.
static func _bake(skel: Skeleton3D, plate: Material, accent: Material, eye: Material) -> ArrayMesh:
	var mats: Array = [plate, accent, eye]
	var buckets: Array = []
	for i in 3:
		buckets.append({"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "u": PackedVector2Array(),
			"p": PackedFloat32Array(), "b": PackedInt32Array(), "w": PackedFloat32Array(), "i": PackedInt32Array()})

	var fwd := Vector3(0, 0, 1)
	var P := func(n: String) -> Vector3:
		return skel.get_bone_global_pose(skel.find_bone(n)).origin

	var attach := func(bone: String, mesh: Mesh, mat: Material, seg: Transform3D) -> void:
		var bi: int = skel.find_bone(bone)
		if bi < 0:
			return
		var xf: Transform3D = skel.get_bone_global_pose(bi).affine_inverse() * seg
		var nb: Basis = xf.basis.inverse().transposed()
		var k: Dictionary = buckets[mats.find(mat)]
		for sf in mesh.get_surface_count():
			var arr: Array = mesh.surface_get_arrays(sf)
			var base: int = k.v.size()
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for q in vs.size():
				var p: Vector3 = xf * vs[q]
				k.v.append(p)
				k.n.append((nb * ns[q]).normalized())
				k.p.append_array([p.x, p.y, p.z])
				k.b.append_array([bi, 0, 0, 0])
				k.w.append_array([1.0, 0.0, 0.0, 0.0])
			k.c.append_array(arr[Mesh.ARRAY_COLOR])
			k.u.append_array(arr[Mesh.ARRAY_TEX_UV])
			if arr[Mesh.ARRAY_INDEX] == null:
				for q in vs.size():
					k.i.append(base + q)
			else:
				for q in arr[Mesh.ARRAY_INDEX]:
					k.i.append(base + q)

	var limb := func(a: String, b: String, r0: float, rm: float, mt: float, r1: float, mat: Material, back: float = 0.0, flat: float = 0.9, extend: float = 0.0) -> void:
		var pa: Vector3 = P.call(a)
		var pb: Vector3 = P.call(b)
		var d: Vector3 = pb - pa
		var start: Vector3 = pa - d.normalized() * extend
		var length: float = d.length() + extend * 2.0
		attach.call(a, Kit.loft(Kit.limb(length, r0, rm, mt, r1, flat, 1.0, back, false), 20), mat, Kit.along(start, start + d, fwd))

	var blob := func(bone: String, centre: Vector3, up: Vector3, rx: float, ry: float, rz: float, mat: Material) -> void:
		var rings: Array = []
		for i in 9:
			var t: float = float(i) / 8.0
			var s: float = sin(t * PI)
			rings.append(Kit.ring((t - 0.5) * 2.0 * ry, rx * maxf(s, 0.05), rz * maxf(s, 0.05), 0.0, 1.0 if absf(t - 0.5) < 0.3 else 0.0))
		attach.call(bone, Kit.loft(rings, 18), mat, Kit.along(centre, centre + up, fwd))

	var up_spine: Vector3 = (P.call("neck") - P.call("spine1")).normalized()
	var shellp := func(bone: String, rings: Array, arc: float, mat: Material, seg: Transform3D) -> void:
		attach.call(bone, Kit.shell(rings, arc, 0.01), mat, seg)
	var scaled := func(rings: Array, k: float, y0: float = 0.0, y1: float = 1e9) -> Array:
		var out: Array = []
		for r in rings:
			if r[0] >= y0 and r[0] <= y1:
				out.append([r[0], r[1] * k, r[2] * k, r[3] * k, 1.0, r[5], 1.0])
		return out

	# ---- Core: armoured trunk ----
	var hips: Vector3 = P.call("hips")
	var pelvis: Array = Kit.pelvis_rings(0.22, 0.28, 0.165)
	var pframe: Transform3D = Kit.along(hips - up_spine * 0.18, hips + up_spine, fwd)
	attach.call("hips", Kit.loft(pelvis, 24), accent, pframe)
	shellp.call("hips", scaled.call(pelvis, 1.07, 0.04, 0.22), 4.4, plate, pframe)
	var s1: Vector3 = P.call("spine1")
	var nk: Vector3 = P.call("neck")
	var chest_h: float = s1.distance_to(nk) + 0.06
	var torso: Array = Kit.torso_rings(0.27, chest_h, 0.18)
	var tframe: Transform3D = Kit.along(s1 - up_spine * 0.03, s1 + up_spine, fwd)
	attach.call("chest", Kit.loft(torso, 28), accent, tframe)
	# Chest plate wraps the rib cage front; back plate behind.
	shellp.call("chest", scaled.call(torso, 1.07, chest_h * 0.38, chest_h * 0.93), 3.5, plate, tframe)
	shellp.call("chest", scaled.call(torso, 1.06, chest_h * 0.42, chest_h * 0.9), 2.2, plate, tframe * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
	# Segmented ab plates.
	for k in 3:
		var y0: float = chest_h * (0.1 + 0.095 * k)
		shellp.call("chest", scaled.call([Kit.ring(y0, 0.15, 0.125, 0.012), Kit.ring(y0 + chest_h * 0.08, 0.16, 0.13, 0.014)], 1.0), 1.7 - 0.12 * k, plate, tframe)
	limb.call("spine1", "chest", 0.161, 0.172, 0.5, 0.184, accent, 0.0, 0.75)
	# The waist: without it there is daylight between hips and ribs when he leans.
	limb.call("hips", "spine1", 0.15, 0.142, 0.5, 0.146, accent, 0.0, 0.78, 0.02)
	blob.call("spine1", s1, up_spine, 0.15, 0.13, 0.118, accent)
	blob.call("spine2", P.call("spine2"), up_spine, 0.155, 0.12, 0.12, accent)
	# Jetpack with twin glowing thrusters.
	var chest: Vector3 = P.call("chest")
	var pack: Vector3 = chest + up_spine * 0.04 - fwd * 0.2
	attach.call("chest", Kit.loft(Kit.limb(0.34, 0.13, 0.15, 0.5, 0.11, 0.42, 1.0, 0.0, true, 10), 18), plate, Kit.along(pack, pack + up_spine, fwd))
	for side in [-1.0, 1.0]:
		var pod: Vector3 = pack + Vector3(side * 0.085, 0.02, -0.05)
		var nozzle: Array = [Kit.ring(0.0, 0.035, 0.035, 0.0, 0.0), Kit.ring(0.04, 0.045, 0.045, 0.0, 1.0), Kit.ring(0.2, 0.045, 0.045, 0.0, 1.0),
			Kit.ring(0.24, 0.05, 0.05, 0.0, 1.0, 1.0), Kit.ring(0.27, 0.04, 0.04, 0.0, 0.0, 1.0)]
		attach.call("chest", Kit.loft(nozzle, 14), accent, Kit.along(pod + up_spine * 0.18, pod - up_spine, fwd))
	# ---- Neck, collar, helmet ----
	limb.call("neck", "neck.001", 0.081, 0.074, 0.5, 0.067, accent, 0.0, 1.0, 0.0)
	attach.call("chest", Kit.loft([Kit.ring(0.0, 0.13, 0.11, -0.01, 1.0), Kit.ring(0.03, 0.12, 0.1, -0.01, 1.0, 1.0), Kit.ring(0.05, 0.09, 0.08, -0.01, 0.0)], 22), plate, Kit.along(nk - up_spine * 0.03, nk + up_spine, fwd))
	var hd: Vector3 = P.call("head.001")
	var hup: Vector3 = (P.call("headcore") - hd).normalized()
	var hframe: Transform3D = Kit.along(hd - hup * 0.06, hd + hup, fwd)
	# Barrel helmet (menu robot's signature), scaled to human proportions:
	# a sideways cylinder with bevelled rims and two vertical blue eye slits.
	var hc: Vector3 = hd + hup * 0.085 + fwd * 0.02
	var right: Vector3 = hup.cross(fwd).normalized()
	var hw: float = 0.17
	var barrel_head: Array = [
		Kit.ring(-hw, 0.103, 0.117, 0.0, 0.0), Kit.ring(-hw + 0.012, 0.136, 0.152, 0.0, 0.0),
		Kit.ring(-hw + 0.022, 0.144, 0.163, 0.0, 1.0), Kit.ring(-hw + 0.03, 0.138, 0.158, 0.0, 1.0),
		Kit.ring(-hw + 0.04, 0.146, 0.166, 0.0, 1.0), Kit.ring(hw - 0.04, 0.146, 0.166, 0.0, 1.0),
		Kit.ring(hw - 0.03, 0.138, 0.158, 0.0, 1.0), Kit.ring(hw - 0.022, 0.144, 0.163, 0.0, 1.0),
		Kit.ring(hw - 0.012, 0.136, 0.152, 0.0, 0.0), Kit.ring(hw, 0.103, 0.117, 0.0, 0.0)]
	var hb_frame: Transform3D = Kit.along(hc - right * 0.0, hc + right, fwd)
	attach.call("head.001", Kit.loft(barrel_head, 30), plate, hb_frame)
	# Dark face recess.
	attach.call("head.001", Kit.shell([Kit.ring(-0.105, 0.15, 0.168, 0.0, 0.0), Kit.ring(0.105, 0.15, 0.168, 0.0, 0.0)], 1.5, 0.004), accent, hb_frame)
	for side in [-1.0, 1.0]:
		var slit: Array = [Kit.ring(0.0, 0.0, 0.0), Kit.ring(0.005, 0.013, 0.005), Kit.ring(0.07, 0.013, 0.005), Kit.ring(0.075, 0.0, 0.0)]
		var ep: Vector3 = hc + right * side * 0.05 - hup * 0.045 + fwd * 0.172
		attach.call("head.001", Kit.loft(slit, 8), eye, Kit.along(ep, ep + hup, fwd))
	# Antenna nub.
	attach.call("head.001", Kit.loft(Kit.limb(0.04, 0.02, 0.022, 0.5, 0.016, 1.0, 1.0, 0.0, false, 6), 10), accent, Kit.along(hc + hup * 0.12 - fwd * 0.03, hc + hup, fwd))
	# Chest emblem: inverted blue triangle light.
	var em: Vector3 = P.call("chest") + up_spine * 0.09 + fwd * 0.19
	attach.call("chest", Kit.loft([Kit.ring(0.0, 0.0, 0.0), Kit.ring(0.002, 0.03, 0.03), Kit.ring(0.012, 0.03, 0.03), Kit.ring(0.014, 0.0, 0.0)], 3), eye, Kit.along(em, em + fwd, -up_spine))
	# ---- Arms ----
	for s in ["L", "R"]:
		var ua: Vector3 = P.call("upper_arm." + s)
		var fa: Vector3 = P.call("forearm." + s)
		var arm_dir: Vector3 = (fa - ua).normalized()
		blob.call("upper_arm." + s, ua + up_spine * 0.015, up_spine, 0.115, 0.1, 0.11, accent)
		# Big pauldron shell capping the shoulder.
		var pad: Array = []
		for i in 7:
			var t: float = float(i) / 6.0
			pad.append(Kit.ring(t * 0.17, 0.165 * sin(t * PI * 0.5 + 0.5), 0.16 * sin(t * PI * 0.5 + 0.5), 0.0, 1.0, 1.0 if i == 4 else 0.0))
		var outward: Vector3 = (ua - P.call("chest")) ; outward.y = 0.0
		shellp.call("upper_arm." + s, pad, 3.6, plate, Kit.along(ua + up_spine * 0.07, ua - up_spine, outward.normalized()))
		limb.call("upper_arm." + s, "forearm." + s, 0.094, 0.11, 0.35, 0.081, plate, 0.0, 0.92, 0.02)
		limb.call("forearm." + s, "forearm." + s + ".003", 0.083, 0.094, 0.6, 0.081, plate, 0.0, 0.85, 0.015)
	for s in ["L", "R"]:
		var f3: Vector3 = P.call("forearm." + s + ".003")
		var hn: Vector3 = P.call("hand." + s)
		limb.call("forearm." + s + ".003", "hand." + s, 0.074, 0.078, 0.3, 0.055, accent, 0.0, 0.85)
		# Gauntlet shell over the forearm.
		var g: Array = Kit.limb(f3.distance_to(hn) + 0.04, 0.1, 0.108, 0.3, 0.088, 0.88, 1.0, 0.0, false, 8)
		for r in g:
			r[4] = 1.0
		shellp.call("forearm." + s + ".003", g, 5.4, plate, Kit.along(f3 - (hn - f3).normalized() * 0.04, hn, fwd))
	# ---- Hands: palm + articulated fingers/thumb on the real finger bones ----
	for s in ["L", "R"]:
		var hand: Vector3 = P.call("hand." + s)
		var ki: Vector3 = P.call("f_index.01." + s)
		var km: Vector3 = P.call("f_middle.01." + s)
		var kr: Vector3 = P.call("f_ring.01." + s)
		var knuckles: Vector3 = (ki + km + kr) / 3.0
		var across: Vector3 = (ki - kr).normalized()
		var palm_n: Vector3 = across.cross((knuckles - hand).normalized()).normalized()
		# Palm: wide, flat, slightly cupped.
		var pl: float = hand.distance_to(knuckles) + 0.025
		var palm: Array = [Kit.ring(0.0, 0.05, 0.034, 0.0, 0.0), Kit.ring(0.02, 0.06, 0.036, 0.0, 1.0),
			Kit.ring(pl * 0.6, 0.068, 0.036, 0.0, 1.0), Kit.ring(pl * 0.9, 0.066, 0.03, 0.0, 1.0), Kit.ring(pl, 0.04, 0.02, 0.0, 0.0)]
		var pframe2: Transform3D = Kit.along(hand - (knuckles - hand).normalized() * 0.01, knuckles, palm_n)
		# Rotate so the loft's wide axis (x) lies across the knuckles.
		attach.call("hand." + s, Kit.loft(palm, 18), plate, pframe2)
		# Wrist joint.
		blob.call("hand." + s, hand, (knuckles - hand).normalized(), 0.058, 0.04, 0.05, accent)
		for f in ["f_index", "f_middle", "f_ring", "thumb"]:
			var f1: Vector3 = P.call(f + ".01." + s)
			var f2: Vector3 = P.call(f + ".02." + s)
			var f3: Vector3 = P.call(f + ".03." + s)
			var tip: Vector3 = f3 + (f3 - f2) * 1.1
			var r: float = 0.026 if f == "thumb" else 0.023
			var segs3: Array = [[f + ".01." + s, f1, f2, r], [f + ".02." + s, f2, f3, r * 0.9], [f + ".03." + s, f3, tip, r * 0.8]]
			for sg in segs3:
				var a0: Vector3 = sg[1]
				var a1: Vector3 = sg[2]
				var d0: Vector3 = (a1 - a0).normalized()
				var rr: float = sg[3]
				attach.call(sg[0], Kit.loft(Kit.limb(a0.distance_to(a1) + rr, rr, rr * 1.12, 0.5, rr * 0.9, 0.85, 1.0, 0.0, false, 6), 10),
					plate if sg[0].contains(".01.") else accent, Kit.along(a0 - d0 * rr * 0.5, a1, palm_n))
	# Elbow joints so the arm reads as one continuous limb.
	for s in ["L", "R"]:
		var el: Vector3 = P.call("forearm." + s)
		blob.call("forearm." + s, el, (P.call("forearm." + s + ".003") - el).normalized(), 0.07, 0.06, 0.068, accent)
	# A blaster on each arm, along the back of the forearm and hand, muzzle at
	# hand +Y 0.4 so shots still leave the barrel.
	for s in ["L", "R"]:
		var hb: int = skel.find_bone("hand." + s)
		var hg: Transform3D = skel.get_bone_global_pose(hb)
		var bdir: Vector3 = hg.basis.y.normalized()
		var rki: Vector3 = P.call("f_index.01." + s)
		var rkr: Vector3 = P.call("f_ring.01." + s)
		var rn: Vector3 = (rki - rkr).normalized().cross(bdir).normalized()
		var back: Vector3 = -rn * 0.06
		var b0: Vector3 = hg.origin - bdir * 0.16 + back
		var barrel: Array = [
			Kit.ring(0.0, 0.04, 0.045, 0.0, 0.0), Kit.ring(0.04, 0.05, 0.056, 0.0, 1.0), Kit.ring(0.3, 0.048, 0.054, 0.0, 1.0),
			Kit.ring(0.32, 0.04, 0.045, 0.0, 1.0, 1.0), Kit.ring(0.46, 0.036, 0.04, 0.0, 1.0), Kit.ring(0.52, 0.03, 0.032, 0.0, 0.0, 1.0),
			Kit.ring(0.55, 0.022, 0.024, 0.0, 0.0, 1.0)]
		attach.call("hand." + s, Kit.loft(barrel, 20), accent, Kit.along(b0, b0 + bdir, rn))
	# ---- Legs ----
	for s in ["L", "R"]:
		var th: Vector3 = P.call("thigh." + s)
		var kn: Vector3 = P.call("knee." + s)
		var shn: Vector3 = P.call("shin." + s)
		var ft: Vector3 = P.call("foot." + s)
		limb.call("thigh." + s, "knee." + s, 0.14, 0.159, 0.3, 0.098, accent, 0.12, 0.92, 0.04)
		var tg: Array = Kit.limb(th.distance_to(kn) * 0.8, 0.152, 0.168, 0.35, 0.11, 0.9, 1.0, 0.1, false, 8)
		for r in tg:
			r[4] = 1.0
		shellp.call("thigh." + s, tg, 5.4, plate, Kit.along(th + (kn - th) * 0.08, kn, fwd))
		blob.call("knee." + s, kn + fwd * 0.055, (kn - th).normalized(), 0.078, 0.075, 0.065, plate)
		limb.call("shin." + s, "foot." + s, 0.099, 0.113, 0.25, 0.069, accent, 0.28, 0.92, 0.04)
		var sg: Array = Kit.limb(shn.distance_to(ft) * 0.85, 0.108, 0.122, 0.25, 0.085, 0.9, 1.0, 0.0, false, 8)
		for r in sg:
			r[4] = 1.0
		shellp.call("shin." + s, sg, 5.2, plate, Kit.along(shn, ft, fwd))
		var to: Vector3 = P.call("toe." + s)
		var fdir: Vector3 = (to - ft).normalized()
		var sh: Vector3 = (ft - shn).normalized()
		var heel: Vector3 = ft - fdir * 0.07 + sh * 0.02
		attach.call("foot." + s, Kit.loft(Kit.foot_rings(ft.distance_to(to) + 0.19, 0.075, 0.08), 18), plate, Kit.along(heel, heel + fdir, -sh))
		# Ankle cuff.
		attach.call("shin." + s, Kit.loft([Kit.ring(0.0, 0.07, 0.07, 0.0, 1.0), Kit.ring(0.03, 0.078, 0.078, 0.0, 1.0, 1.0), Kit.ring(0.06, 0.068, 0.068, 0.0, 1.0)], 18), accent, Kit.along(ft - sh * 0.06, ft - sh, fwd))
	var out := ArrayMesh.new()
	for k in buckets:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = k.v
		arr[Mesh.ARRAY_NORMAL] = k.n
		arr[Mesh.ARRAY_COLOR] = k.c
		arr[Mesh.ARRAY_TEX_UV] = k.u
		arr[Mesh.ARRAY_CUSTOM0] = k.p
		arr[Mesh.ARRAY_BONES] = k.b
		arr[Mesh.ARRAY_WEIGHTS] = k.w
		arr[Mesh.ARRAY_INDEX] = k.i
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return out
