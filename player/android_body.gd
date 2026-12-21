extends RefCounted
## Replaces the boxy robot meshes with a sleek, athletic humanoid android
## built from lofted anatomy (android_kit.gd), rigidly attached to the
## existing skeleton so every animation, IK and aim modifier keeps working.

const Kit = preload("res://effects_shared/android_kit.gd")


static func build(skel: Skeleton3D) -> Node3D:
	for mi in skel.find_children("*", "MeshInstance3D", false, false):
		if (mi as MeshInstance3D).skin != null or mi.name.begins_with("Robot") or mi.name.begins_with("00Robot"):
			mi.visible = false
	var plate := Kit.material(Color(0.82, 0.83, 0.85), Color(0.02, 0.022, 0.028), Color(0.2, 0.85, 1.0), 2.4)
	var accent := Kit.material(Color(0.1, 0.11, 0.13), Color(0.02, 0.022, 0.03), Color(0.2, 0.85, 1.0), 4.0, 0.2, 0.7)
	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color(0.02, 0.05, 0.08)
	eye.emission_enabled = true
	eye.emission = Color(0.35, 0.95, 1.0)
	eye.emission_energy_multiplier = 9.0

	var root := Node3D.new()
	root.name = "AndroidBody"
	skel.add_child(root)
	var fwd := Vector3(0, 0, 1)
	var P := func(n: String) -> Vector3:
		return skel.get_bone_global_pose(skel.find_bone(n)).origin

	var attach := func(bone: String, mesh: Mesh, mat: Material, seg: Transform3D) -> void:
		var bi: int = skel.find_bone(bone)
		if bi < 0:
			return
		var ba := BoneAttachment3D.new()
		ba.bone_name = bone
		skel.add_child(ba)
		Kit.part(ba, mesh, mat, skel.get_bone_global_pose(bi).affine_inverse() * seg)

	var limb := func(a: String, b: String, r0: float, rm: float, mt: float, r1: float, mat: Material, back: float = 0.0, flat: float = 0.9, extend: float = 0.0) -> void:
		var pa: Vector3 = P.call(a)
		var pb: Vector3 = P.call(b)
		var d: Vector3 = pb - pa
		var start: Vector3 = pa - d.normalized() * extend
		var length: float = d.length() + extend * 2.0
		attach.call(a, Kit.loft(Kit.limb(length, r0, rm, mt, r1, flat, 1.0, back), 20), mat, Kit.along(start, start + d, fwd))

	var blob := func(bone: String, centre: Vector3, up: Vector3, rx: float, ry: float, rz: float, mat: Material) -> void:
		var rings: Array = []
		for i in 9:
			var t: float = float(i) / 8.0
			var s: float = sin(t * PI)
			rings.append(Kit.ring((t - 0.5) * 2.0 * ry, rx * maxf(s, 0.05), rz * maxf(s, 0.05), 0.0, 1.0 if absf(t - 0.5) < 0.3 else 0.0))
		attach.call(bone, Kit.loft(rings, 18), mat, Kit.along(centre, centre + up, fwd))

	var up_spine: Vector3 = (P.call("neck") - P.call("spine1")).normalized()
	# ---- Core ----
	var hips: Vector3 = P.call("hips")
	attach.call("hips", Kit.loft(Kit.pelvis_rings(0.17, 0.26, 0.13), 24), plate, Kit.along(hips - up_spine * 0.17, hips + up_spine, fwd))
	var s1: Vector3 = P.call("spine1")
	var nk: Vector3 = P.call("neck")
	var chest_h: float = s1.distance_to(nk) + 0.05
	attach.call("chest", Kit.loft(Kit.torso_rings(0.2, chest_h, 0.135), 28), plate, Kit.along(s1 - up_spine * 0.03, s1 + up_spine, fwd))
	limb.call("spine1", "chest", 0.11, 0.12, 0.5, 0.13, accent, 0.0, 0.75)
	# Spine ridge / backpack thruster pods.
	for side in [-1.0, 1.0]:
		var pod: Vector3 = P.call("chest") + up_spine * 0.16 - fwd * 0.13 + Vector3(side * 0.07, 0, 0)
		attach.call("chest", Kit.loft(Kit.limb(0.2, 0.03, 0.036, 0.4, 0.022, 1.0, 1.0, 0.0, true, 8), 12), accent, Kit.along(pod, pod - up_spine, fwd))
	# ---- Neck + head ----
	limb.call("neck", "neck.001", 0.055, 0.05, 0.5, 0.045, accent, 0.0, 1.0, 0.02)
	var hd: Vector3 = P.call("head.001")
	var hup: Vector3 = (P.call("headcore") - hd).normalized()
	var hframe: Transform3D = Kit.along(hd - hup * 0.06, hd + hup, fwd)
	attach.call("head.001", Kit.loft(Kit.head_rings(1.05), 26), plate, hframe)
	# Visor band and eyes.
	var visor: Array = [Kit.ring(0.112, 0.074, 0.042, 0.076, 0.0), Kit.ring(0.122, 0.088, 0.052, 0.074, 0.0, 1.0), Kit.ring(0.142, 0.088, 0.052, 0.074, 0.0, 1.0), Kit.ring(0.152, 0.074, 0.042, 0.076, 0.0)]
	attach.call("head.001", Kit.loft(visor, 22), accent, hframe)
	for side in [-1.0, 1.0]:
		var e: Array = [Kit.ring(-0.006, 0.0, 0.0), Kit.ring(0.0, 0.018, 0.006), Kit.ring(0.006, 0.0, 0.0)]
		attach.call("head.001", Kit.loft(e, 10), eye, hframe * Transform3D(Basis.IDENTITY, Vector3(side * 0.037, 0.133, 0.123)))
	# ---- Arms ----
	for s in ["L", "R"]:
		var ua: Vector3 = P.call("upper_arm." + s)
		blob.call("upper_arm." + s, ua + up_spine * 0.015, up_spine, 0.085, 0.075, 0.08, plate)
		limb.call("upper_arm." + s, "forearm." + s, 0.058, 0.066, 0.35, 0.048, plate, 0.0, 0.92, 0.02)
		limb.call("forearm." + s, "forearm." + s + ".003", 0.05, 0.058, 0.6, 0.05, plate, 0.0, 0.85, 0.015)
	limb.call("forearm.L.003", "hand.L", 0.05, 0.05, 0.3, 0.036, plate, 0.0, 0.85)
	limb.call("forearm.R.003", "hand.R", 0.05, 0.054, 0.4, 0.042, plate, 0.0, 0.9)
	# Left hand: palm + articulated fingers.
	# Left hand: a closed, armoured gauntlet (reads cleanly at gameplay range).
	limb.call("hand.L", "f_middle.02.L", 0.036, 0.048, 0.45, 0.03, accent, 0.0, 0.55, 0.01)
	# Right hand: integrated arm blaster firing along hand.R +Y (ShootFrom).
	var hb: int = skel.find_bone("hand.R")
	var hg: Transform3D = skel.get_bone_global_pose(hb)
	var bdir: Vector3 = hg.basis.y.normalized()
	var b0: Vector3 = hg.origin - bdir * 0.05
	var barrel: Array = [
		Kit.ring(0.0, 0.045, 0.05, 0.0, 0.0), Kit.ring(0.05, 0.055, 0.06, 0.0, 1.0), Kit.ring(0.2, 0.05, 0.055, 0.0, 1.0),
		Kit.ring(0.22, 0.04, 0.045, 0.0, 1.0, 1.0), Kit.ring(0.3, 0.038, 0.042, 0.0, 1.0), Kit.ring(0.34, 0.03, 0.032, 0.0, 0.0, 1.0),
		Kit.ring(0.36, 0.022, 0.024, 0.0, 0.0, 1.0)]
	attach.call("hand.R", Kit.loft(barrel, 20), accent, Kit.along(b0, b0 + bdir, hg.basis.z))
	# ---- Legs ----
	for s in ["L", "R"]:
		limb.call("thigh." + s, "knee." + s, 0.088, 0.1, 0.3, 0.062, plate, 0.12, 0.92, 0.04)
		blob.call("knee." + s, P.call("knee." + s) + fwd * 0.03, (P.call("knee." + s) - P.call("thigh." + s)).normalized(), 0.05, 0.05, 0.045, plate)
		limb.call("shin." + s, "foot." + s, 0.062, 0.07, 0.25, 0.04, plate, 0.28, 0.92, 0.04)
		var ft: Vector3 = P.call("foot." + s)
		var to: Vector3 = P.call("toe." + s)
		var fdir: Vector3 = (to - ft).normalized()
		var sh: Vector3 = (ft - P.call("shin." + s)).normalized()
		var heel: Vector3 = ft - fdir * 0.06 + sh * 0.02
		attach.call("foot." + s, Kit.loft(Kit.foot_rings(ft.distance_to(to) + 0.14, 0.05, 0.055), 18), plate, Kit.along(heel, heel + fdir, -sh))
	return root
