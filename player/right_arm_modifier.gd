extends SkeletonModifier3D
## Procedural omnidirectional hip-fire aim rig.
##
## Runs after the AnimationTree each frame. While the robot is hip-firing
## (E without F), it smoothly:
##  - twists the upper body (spine1 -> spine2 -> chest) toward the reticle
##    aim point / lock target, independent of which way the legs are running;
##  - solves a two-bone IK on the right shooting arm so the arm and hand point
##    at that aim point. The pose is weighted by the player's smoothly damped
##    `_hip_aim_weight`, so raising/lowering and aim changes blend cleanly with
##    the underlying locomotion animation without snaps.

var _player: Node = null
var _skeleton: Skeleton3D = null
var _spine_bones: Array[int] = []
var _spine_yaw_weights: Array[float] = [0.24, 0.34, 0.42]
var _spine_pitch_weights: Array[float] = [0.15, 0.35, 0.50]
var _upper_arm: int = -1
var _forearm: int = -1
var _hand: int = -1
var _left: Array[int] = [-1, -1, -1]
var _ready_ok: bool = false
var _yaw: float = 0.0
var _wrist: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _wrist_on: Array[bool] = [false, false]

const MAX_TORSO_YAW: float = 2.35   # ~135 degrees of upper-body swivel
const TWIST: float = 16.0 ## radians a second, at the most
const MAX_TORSO_PITCH: float = 0.62
const ARM_EXTENSION: float = 0.985  # nearly straight aiming arm


func setup(player_node: Node, skeleton_node: Skeleton3D, _animation_player: AnimationPlayer = null) -> void:
	_player = player_node
	_skeleton = skeleton_node
	_spine_bones.clear()
	_ready_ok = false
	if _skeleton == null:
		return
	for bname in ["spine1", "spine2", "chest"]:
		var bi: int = _skeleton.find_bone(bname)
		if bi >= 0:
			_spine_bones.append(bi)
	_upper_arm = _skeleton.find_bone("upper_arm.R")
	_forearm = _skeleton.find_bone("forearm.R")
	_hand = _skeleton.find_bone("hand.R")
	_left = [_skeleton.find_bone("upper_arm.L"), _skeleton.find_bone("forearm.L"), _skeleton.find_bone("hand.L")]
	_ready_ok = not _spine_bones.is_empty() and _upper_arm >= 0 and _forearm >= 0 and _hand >= 0


func _process_modification() -> void:
	if not _ready_ok or _player == null or not is_instance_valid(_player):
		return
	if not _skeleton.is_inside_tree():
		return
	var weight: float = 0.0
	if _player.has_method(&"get_hip_aim_weight"):
		weight = clampf(float(_player.call(&"get_hip_aim_weight")), 0.0, 1.0)
	var right: float = weight
	var left: float = float(_player.call(&"get_left_aim_weight")) if _player.has_method(&"get_left_aim_weight") else 0.0
	# Aiming, the animation already has his back turned the right way.
	if not (_player.get(&"player_input") as Node).get(&"aiming"):
		weight = maxf(right, left)
	if maxf(weight, left) <= 0.003:
		_reload()
		return
	var target_world := Vector3.ZERO
	if _player.has_method(&"get_hip_aim_target"):
		var val: Variant = _player.call(&"get_hip_aim_target")
		if val is Vector3:
			target_world = val as Vector3
	var sk_xf: Transform3D = _skeleton.global_transform
	var inv_xf: Transform3D = sk_xf.affine_inverse()
	var target_local: Vector3 = inv_xf * target_world

	# ------------------------------------------------------------------
	# 1) Upper-body swivel toward the aim point (independent of leg facing)
	# ------------------------------------------------------------------
	if not _spine_bones.is_empty():
		var chest_idx: int = _spine_bones[_spine_bones.size() - 1]
		var chest_pose: Transform3D = _skeleton.get_bone_global_pose(chest_idx)
		var chest_origin: Vector3 = chest_pose.origin
		var to_target: Vector3 = target_local - chest_origin
		if to_target.length_squared() > 0.0001:
			to_target = to_target.normalized()
			var horiz: float = sqrt(to_target.x * to_target.x + to_target.z * to_target.z)
			var yaw_total: float = 0.0
			if horiz > 0.0001:
				# Imported robot model faces +Z in skeleton-local space.
				yaw_total = wrapf(atan2(to_target.x, to_target.z), -PI, PI)
			# Dead behind him, right and left are the same: he keeps to the side he was on.
			if absf(yaw_total) > MAX_TORSO_YAW and yaw_total * _yaw < 0.0:
				yaw_total = -yaw_total
			yaw_total = clampf(yaw_total, -MAX_TORSO_YAW, MAX_TORSO_YAW)
			_yaw = move_toward(_yaw, yaw_total, TWIST * get_physics_process_delta_time()) if weight > 0.05 else yaw_total
			yaw_total = _yaw
			var pitch_total: float = clampf(-atan2(to_target.y, maxf(horiz, 0.0001)), -MAX_TORSO_PITCH, MAX_TORSO_PITCH)
			for i in _spine_bones.size():
				var bi: int = _spine_bones[i]
				var yw: float = _spine_yaw_weights[mini(i, _spine_yaw_weights.size() - 1)]
				var pw: float = _spine_pitch_weights[mini(i, _spine_pitch_weights.size() - 1)]
				var yaw_a: float = yaw_total * yw * weight
				var pitch_a: float = pitch_total * pw * weight
				if absf(yaw_a) < 0.00005 and absf(pitch_a) < 0.00005:
					if i < _spine_bones.size() - 1:
						_skeleton.force_update_all_bone_transforms()
					continue
				var delta_basis: Basis = Basis(Quaternion(Vector3.UP, yaw_a) * Quaternion(Vector3.RIGHT, pitch_a))
				var gpose: Transform3D = _skeleton.get_bone_global_pose(bi)
				var new_basis: Basis = (delta_basis * gpose.basis).orthonormalized()
				_skeleton.set_bone_global_pose(bi, Transform3D(new_basis, gpose.origin))
				_skeleton.force_update_all_bone_transforms()

	var gun: Variant = _player.get(&"left_gun")
	_point(_upper_arm, _forearm, _hand, target_local, right, false, float(_player.get(&"arm_recoil")))
	_point(_left[0], _left[1], _left[2], target_local, left, true, float((gun as Node).get(&"recoil")) if gun != null else 0.0)
	_fold(0, target_local - _skeleton.get_bone_global_pose(_left[2]).origin, left)
	_reload()


## The clips fold his right hand back when he shoots, so the barrel is what is in
## front. The left never learned that: here it does. `i` 0 left, 1 right.
func _fold(i: int, way: Vector3, w: float) -> void:
	var hand: int = _left[2] if i == 0 else _hand
	if w <= 0.003 or hand < 0:
		if _in[i] <= 0.0:
			_wrist_on[i] = false
		return
	var g: Transform3D = _skeleton.get_bone_global_pose(hand)
	way = way.normalized()
	var arm: Vector3 = (g.origin - _skeleton.get_bone_global_pose(_left[1] if i == 0 else _forearm).origin).normalized()
	if way.dot(arm) < 0.3:
		way = arm
	# The gun lies on top, a little to the outside.
	var top := Vector3(0.45 if i == 0 else -0.45, 1.0, 0.0) if absf(way.y) < 0.75 else Vector3(0.7 if i == 0 else -0.7, 0.0, -1.0)
	top = (top - way * top.dot(way)).normalized()
	var bore: Vector3 = _skeleton.get_meta(&"bore_" + str(i), Vector3.BACK)
	bore = (bore - Vector3.UP * bore.y).normalized()
	var to := Basis(way.cross(top).normalized(), way, top) * Basis(Vector3.UP.cross(bore).normalized(), Vector3.UP, bore).inverse()
	var q: Quaternion = g.basis.get_rotation_quaternion().slerp(to.get_rotation_quaternion(), smoothstep(0.0, 0.85, w))
	# Halfway between open and folded either way round is as near: no flipping over in one frame.
	var fore: Quaternion = _skeleton.get_bone_global_pose(_left[1] if i == 0 else _forearm).basis.get_rotation_quaternion()
	var was: Quaternion = fore * _wrist[i] if _wrist_on[i] else g.basis.get_rotation_quaternion()
	q = was.slerp(q, minf(1.0, 0.62 / maxf(was.angle_to(q), 0.001)))
	_wrist[i] = fore.inverse() * q
	_wrist_on[i] = true
	_skeleton.set_bone_global_pose(hand, Transform3D(Basis(q).scaled_local(g.basis.get_scale()), g.origin))


const Reload = preload("res://player/reload.gd")
# Which way the upper arm and the forearm lie. x is outwards, z is ahead of him.
const THROWN: Array[Vector3] = [Vector3(0.66, -0.74, 0.02), Vector3(0.62, -0.38, 0.69)] ## open, away from him
const REACH: Array[Vector3] = [Vector3(0.36, -0.62, 0.70), Vector3(0.10, -0.12, 0.98)] ## out in front, before it
const PULLED: Array[Vector3] = [Vector3(0.42, -0.16, -0.89), Vector3(0.20, -0.10, 0.97)] ## the elbow driven back: home
const LEVEL: Array[Vector3] = [Vector3(0.34, -0.84, -0.42), Vector3(0.10, 0.02, 0.99)] ## at the hip, ready
var _in: Array[float] = [0.0, 0.0] ## how much of each arm is loading


## The arm is thrown down and out, and its gun comes open. Then the elbow is
## driven back past his ribs and the gun goes home against it, and his shoulders
## go round with it. The other arm has its own business.
func _reload() -> void:
	var delta: float = get_process_delta_time()
	var r: Reload = _player.get(&"reload")
	var free: float = 1.0 - float((_player.get(&"nova") as Node).get(&"weight"))
	var ws: Array[float] = [0.0, 0.0]
	for i in 2:
		var on: bool = r != null and r.on(i) and not bool(_player.get(&"_dead"))
		_in[i] = move_toward(_in[i], 1.0 if on and r.k[i] < 0.93 else 0.0, delta * (9.0 if on else 7.0))
		ws[i] = smoothstep(0.0, 1.0, _in[i]) * free
	var w: float = maxf(ws[0], ws[1])
	if w < 0.003:
		return
	var turn: float = 0.0
	var way: Array = []
	for i in 2:
		var k: float = r.k[i] if r.on(i) else 1.0
		var s: float = (k - Reload.HOME) * Reload.secs() # seconds to it
		var reach: float = smoothstep(-0.34, -0.12, s)
		var pull: float = smoothstep(-0.075, 0.0, s)
		var rest: float = smoothstep(0.13, 0.36, s)
		var both: Array = []
		for j in 2:
			both.append(THROWN[j].lerp(REACH[j], reach).lerp(PULLED[j], pull).lerp(LEVEL[j], rest))
		way.append(both)
		turn += (0.20 * reach * (1.0 - pull) - 0.42 * pull * (1.0 - rest)) * (1.0 if i == 1 else -1.0) * ws[i]
	for bi: int in _spine_bones:
		var g: Transform3D = _skeleton.get_bone_global_pose(bi)
		_skeleton.set_bone_global_pose(bi, Transform3D((Basis(Quaternion(Vector3.UP, turn / 3.0) * Quaternion(Vector3.RIGHT, 0.14 * w / 3.0)) * g.basis).orthonormalized(), g.origin))
	for i in 2:
		w = ws[i]
		if w < 0.003:
			continue
		var x: float = 1.0 if i == 0 else -1.0
		var a: Array = _left if i == 0 else [_upper_arm, _forearm, _hand]
		var round_ := Basis(Vector3.UP, turn)
		var side := Vector3(x, 1.0, 1.0)
		_lay(a[0], a[1], round_ * ((way[i][0] as Vector3) * side), w)
		_lay(a[1], a[2], round_ * ((way[i][1] as Vector3) * side), w)
		_fold(i, round_ * ((way[i][1] as Vector3) * side), w)


func _lay(bone: int, next: int, way: Vector3, w: float) -> void:
	var g: Transform3D = _skeleton.get_bone_global_pose(bone)
	var now: Vector3 = (_skeleton.get_bone_global_pose(next).origin - g.origin).normalized()
	_skeleton.set_bone_global_pose(bone, Transform3D(Basis(Quaternion.IDENTITY.slerp(Quaternion(now, way.normalized()), w)) * g.basis, g.origin))


## Two bones, straight at it.
func _point(upper: int, fore: int, hand: int, target_local: Vector3, weight: float, flip: bool, recoil: float = 0.0) -> void:
	if weight <= 0.003 or hand < 0:
		return
	_skeleton.force_update_all_bone_transforms()
	var upper_pose: Transform3D = _skeleton.get_bone_global_pose(upper)
	var fore_pose: Transform3D = _skeleton.get_bone_global_pose(fore)
	var hand_pose: Transform3D = _skeleton.get_bone_global_pose(hand)
	var s_pos: Vector3 = upper_pose.origin
	var e_pos: Vector3 = fore_pose.origin
	var h_pos: Vector3 = hand_pose.origin
	var l1: float = s_pos.distance_to(e_pos)
	var l2: float = e_pos.distance_to(h_pos)
	if l1 < 0.0001 or l2 < 0.0001:
		return
	var aim_vec: Vector3 = target_local - s_pos
	var aim_dist: float = aim_vec.length()
	if aim_dist < 0.0001:
		return
	var aim_dir: Vector3 = aim_vec / aim_dist
	# Aim nearly fully extended along the target line; if the aim point is
	# closer than arm's reach, stop the hand at the actual target distance.
	var min_reach: float = absf(l1 - l2) + 0.01
	var max_reach: float = (l1 + l2) * ARM_EXTENSION
	# The shot drives the hand back and up, and the elbow takes it.
	aim_dir = (aim_dir + Vector3.UP * 0.20 * recoil).normalized()
	var reach: float = clampf(aim_dist, min_reach, max_reach) * (1.0 - 0.26 * recoil)
	reach = maxf(reach, min_reach)
	var end_target: Vector3 = s_pos + aim_dir * reach

	# Solve desired elbow using a stable down/out/back pole so the elbow
	# doesn't flip as the aim direction sweeps around the robot.
	var pole: Vector3 = Vector3(-0.65 if flip else 0.65, -1.0, 0.25)
	var pole_proj: Vector3 = pole - aim_dir * pole.dot(aim_dir)
	if pole_proj.length_squared() < 0.0001:
		pole_proj = Vector3.DOWN - aim_dir * aim_dir.dot(Vector3.DOWN)
		if pole_proj.length_squared() < 0.0001:
			pole_proj = Vector3.RIGHT
	pole_proj = pole_proj.normalized()
	var d: float = clampf(end_target.distance_to(s_pos), min_reach, l1 + l2 - 0.001)
	var a: float = (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h_sq: float = maxf(0.0, l1 * l1 - a * a)
	var h_len: float = sqrt(h_sq)
	var mid: Vector3 = s_pos + aim_dir * a
	var e_des: Vector3 = mid + pole_proj * h_len

	# Rotate upper arm toward the desired elbow, weighted for smooth blending.
	var cur_upper: Vector3 = (e_pos - s_pos).normalized()
	var des_upper: Vector3 = (e_des - s_pos).normalized()
	var q_upper: Quaternion = Quaternion(cur_upper, des_upper)
	var q_upper_w: Quaternion = Quaternion.IDENTITY.slerp(q_upper, weight)
	var g_upper: Transform3D = _skeleton.get_bone_global_pose(upper)
	var basis_upper: Basis = (Basis(q_upper_w) * g_upper.basis).orthonormalized()
	_skeleton.set_bone_global_pose(upper, Transform3D(basis_upper, g_upper.origin))
	_skeleton.force_update_all_bone_transforms()

	# Rotate lower arm so hand points at the aim point, weighted likewise.
	var e_new: Vector3 = _skeleton.get_bone_global_pose(fore).origin
	var h_new: Vector3 = _skeleton.get_bone_global_pose(hand).origin
	var cur_lower: Vector3 = h_new - e_new
	if cur_lower.length_squared() < 0.000001:
		return
	cur_lower = cur_lower.normalized()
	var des_lower: Vector3 = end_target - e_new
	if des_lower.length_squared() < 0.000001:
		des_lower = aim_dir
	else:
		des_lower = des_lower.normalized()
	var q_lower: Quaternion = Quaternion(cur_lower, des_lower)
	var q_lower_w: Quaternion = Quaternion.IDENTITY.slerp(q_lower, weight)
	var g_fore: Transform3D = _skeleton.get_bone_global_pose(fore)
	var basis_fore: Basis = (Basis(q_lower_w) * g_fore.basis).orthonormalized()
	_skeleton.set_bone_global_pose(fore, Transform3D(basis_fore, g_fore.origin))
	_skeleton.force_update_all_bone_transforms()
