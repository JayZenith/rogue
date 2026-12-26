extends Node3D
## One generation: our own rig in a different finish and shape. The skin's bind
## poses are used to thicken, thin or take away parts, so nothing the skeleton
## does is touched; `Bend` turns joints on top of whatever clip is playing.

const Body = preload("res://player/android_body.gd")
const RIG: String = "res://player/model/player.glb"


class Bend extends SkeletonModifier3D:
	var turn: Dictionary = {} ## bone -> Vector3, radians about the body's own axes
	var k: float = 1.0
	var limp: float = 0.0 ## 1: whatever the clip was holding, it has let go of
	var limbs: Dictionary = {} ## bone -> [next bone, which way it lies]
	var aim: Array = [] ## [bone, the next one down], from the shoulder out
	var aim_at := Vector3.ZERO ## in the world
	var aim_k: float = 0.0
	var floor_of: Node3D ## lay this on the ground, by its lowest bone
	var floor_y: float = 0.0

	func _process_modification_with_delta(_delta: float) -> void:
		var s: Skeleton3D = get_skeleton()
		for b: StringName in turn:
			var i: int = s.find_bone(b)
			if i < 0:
				continue
			var x: Transform3D = s.get_bone_global_pose(i)
			var r: Vector3 = (turn[b] as Vector3) * k
			if r.length_squared() < 0.000001:
				continue
			x.basis = Basis(r.normalized(), r.length()) * x.basis
			s.set_bone_global_pose(i, x)
		if aim_k > 0.001:
			# An arm out straight at a place: the upper half of it, then the lower.
			for b: Array in aim:
				var i: int = s.find_bone(b[0])
				var x: Transform3D = s.get_bone_global_pose(i)
				var now: Vector3 = (s.get_bone_global_pose(s.find_bone(b[1])).origin - x.origin).normalized()
				var to: Vector3 = (s.global_transform.affine_inverse() * aim_at - x.origin).normalized()
				x.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(now, to), aim_k)) * x.basis
				s.set_bone_global_pose(i, x)
		if limp > 0.0:
			for b: String in limbs:
				var i: int = s.find_bone(b)
				var x: Transform3D = s.get_bone_global_pose(i)
				var now: Vector3 = (s.get_bone_global_pose(s.find_bone(limbs[b][0])).origin - x.origin).normalized()
				x.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(now, (limbs[b][1] as Vector3).normalized()), limp)) * x.basis
				s.set_bone_global_pose(i, x)
		if breathe > 0.0:
			# Sat still is not stopped: the chest fills, and the head is never quite in one place.
			_lung += _delta
			var t: float = _lung
			var full: float = sin(t * 1.45) * breathe
			for b: Array in [[&"spine1", Vector3(-0.028 * full, 0, 0)], [&"chest", Vector3(-0.040 * full, 0, 0)], [&"neck", Vector3(0.045 * full, 0.060 * sin(t * 0.43) * breathe, 0.025 * sin(t * 0.61 + 1.0) * breathe)]]:
				var i: int = s.find_bone(b[0])
				if i < 0:
					continue
				var x: Transform3D = s.get_bone_global_pose(i)
				x.basis = Basis.from_euler(b[1]) * x.basis
				s.set_bone_global_pose(i, x)
		if stand > 0.0:
			if root != null:
				floor_y = root.global_position.y # it may be on its way down from somewhere
			# However low it gets, its feet are on the floor.
			var h: int = s.find_bone(&"hips")
			var at: Transform3D = s.get_bone_global_pose(h)
			at.origin.y += (floor_y - _low(s, FEET)) / s.global_basis.y.length() * stand
			s.set_bone_global_pose(h, at)
		if seat > 0.0:
			_sit_down(s)
		elif dip != 0.0:
			var h: int = s.find_bone(&"hips")
			var at: Transform3D = s.get_bone_global_pose(h)
			at.origin.y += dip
			s.set_bone_global_pose(h, at)
		if floor_of != null:
			# On its back, and not propped up on a finger.
			var low: float = _low(s, ALL if dip == 0.0 else BACK)
			if dip == 0.0 and limp > 0.5 and lies:
				low = lerpf(low, _low(s, BACK), smoothstep(0.5, 1.0, limp)) # its back takes the weight as it gets there, not all at once
			floor_of.global_position.y += (floor_y - low) * (1.0 if low < floor_y else 0.5)
		if (limp > 0.5 or dip != 0.0) and lies:
			_lie_down(s)

	const ALL: Array[StringName] = []
	const BACK: Array[StringName] = [&"hips", &"spine", &"spine1", &"spine2", &"chest"]
	var lies: bool = false ## it went down by itself, on its back
	var _laid: Dictionary = {} ## joint -> how far it had to turn to lie on the floor
	const CORE: Array[StringName] = [&"hips", &"spine1"]
	const FEET: Array[StringName] = [&"foot.L", &"foot.R", &"toe.L", &"toe.R"]
	var root: Node3D ## whose feet they are
	var breathe: float = 0.0
	var _lung: float = randf() * 40.0
	var stand: float = 0.0 ## 1: bent however it is bent, standing at `floor_y`
	var body: MeshInstance3D
	var dip: float = 0.0 ## how far its hips stay down once it has gone over from sitting
	var _sank: float = 0.0
	var seat: float = 0.0 ## 1: sat on the ground at `floor_y`, whatever the pose and the size
	static var _edge: Dictionary = {} ## bone -> its outermost points

	## Where every part of the body really ends, so that it can rest on something.
	func _edges() -> void:
		var pts: Dictionary = {}
		for f in body.mesh.get_surface_count():
			var arr: Array = body.mesh.surface_get_arrays(f)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var w: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var per: int = w.size() / v.size()
			for i in v.size():
				var b: int = w[i * per]
				if not pts.has(b):
					pts[b] = PackedVector3Array()
				(pts[b] as PackedVector3Array).append(v[i])
		for b: int in pts:
			var keep: Dictionary = {}
			for x: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				for y: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
					for z: float in [-1.0, 0.0, 1.0]:
						var way := Vector3(x, y, z)
						var best: float = -INF
						var at := Vector3.ZERO
						for q: Vector3 in pts[b]:
							if q.dot(way) > best:
								best = q.dot(way)
								at = q
						keep[at] = true
			_edge[b] = PackedVector3Array(keep.keys())

	func _low(s: Skeleton3D, names: Array[StringName]) -> float:
		if _edge.is_empty():
			_edges()
		var low: float = INF
		var g: Transform3D = s.global_transform
		var which: Array = _edge.keys() if names.is_empty() else names.map(func(n: StringName) -> int: return s.find_bone(n))
		for b: int in which:
			if not _edge.has(b):
				continue
			var bind: Transform3D = body.skin.get_bind_pose(b)
			if bind.basis.x.length_squared() < 0.001:
				continue # it has lost that
			var x: Transform3D = g * s.get_bone_global_pose(b) * bind
			for q: Vector3 in _edge[b]:
				low = minf(low, (x * q).y)
		return low

	## Turn one joint until what hangs from it only just touches the floor.
	func _rest(s: Skeleton3D, joint_: StringName, parts: Array[StringName], most: float, lift_only: bool) -> void:
		if lift_only and _low(s, parts) >= floor_y:
			return
		var i: int = s.find_bone(joint_)
		var was: Transform3D = s.get_bone_global_pose(i)
		var a: float = -most
		var b: float = 0.0 if lift_only else most
		for n in 10:
			var m: float = (a + b) * 0.5
			s.set_bone_global_pose(i, Transform3D(Basis(Vector3.RIGHT, m) * was.basis, was.origin))
			if _low(s, parts) > floor_y:
				a = m
			else:
				b = m

	## Arms, legs and head, each on the floor by itself. Worked out while it falls, and then only kept.
	func _lie_down(s: Skeleton3D) -> void:
		if floor_of == null:
			for b: StringName in _laid:
				s.set_bone_global_pose(s.find_bone(b), Transform3D(Basis(Vector3.RIGHT, _laid[b]) * s.get_bone_global_pose(s.find_bone(b)).basis, s.get_bone_global_pose(s.find_bone(b)).origin))
			return
		_laid.clear()
		if limp > 0.5:
			_lay(s, &"neck", [&"neck", &"head", &"head.001"], 0.6)
		for side: String in ["L", "R"]:
			_lay(s, StringName("thigh." + side), [StringName("thigh." + side), StringName("knee." + side), StringName("foot." + side)], 0.7)
			_lay(s, StringName("upper_arm." + side), [StringName("upper_arm." + side), StringName("forearm." + side), StringName("hand." + side)], 0.9)

	func _lay(s: Skeleton3D, joint_: StringName, parts: Array[StringName], most: float) -> void:
		var i: int = s.find_bone(joint_)
		if i < 0:
			return
		var was: Basis = s.get_bone_global_pose(i).basis
		_rest(s, joint_, parts, most, false)
		var now: Basis = s.get_bone_global_pose(i).basis
		var by: Basis = now.orthonormalized() * was.orthonormalized().inverse()
		_laid[joint_] = atan2(by.y.z, by.y.y)

	func _sit_down(s: Skeleton3D) -> void:
		var i: int = s.find_bone(&"hips")
		var x: Transform3D = s.get_bone_global_pose(i)
		var up: float = s.global_basis.y.length()
		_sank = (floor_y - _low(s, CORE)) / up * seat
		x.origin.y += _sank
		s.set_bone_global_pose(i, x)
		if seat < 1.0:
			return
		for side: String in ["L", "R"]:
			_rest(s, StringName("thigh." + side), [StringName("thigh." + side), StringName("knee." + side), StringName("foot." + side)], 0.9, false)
			_rest(s, StringName("upper_arm." + side), [StringName("forearm." + side), StringName("hand." + side)], 1.2, true)



var skel: Skeleton3D
var anim: AnimationPlayer
var bend: Bend
var mesh: MeshInstance3D
var plate: ShaderMaterial
var joint: ShaderMaterial
var eye: StandardMaterial3D
var eye_energy: float = 9.0
var _model: Node3D
var _seams := Vector2(3.0, 3.0)


func build(look: Dictionary) -> void:
	_model = (load(RIG) as PackedScene).instantiate() as Node3D
	add_child(_model)
	skel = _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	(load("res://effects_shared/poise.gd") as Script).call(&"settle", anim)
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	# A clip that walks also carries him forward, and at its end it puts him back. Whoever moves him does that.
	anim.root_motion_track = ^"Robot_Skeleton/Skeleton3D:root"
	mesh = Body.build(skel, look) as MeshInstance3D
	# The rig stands a little off its own origin.
	_model.position = Vector3(-0.146, 0.0, 0.2)
	plate = mesh.get_surface_override_material(0)
	joint = mesh.get_surface_override_material(1)
	eye = mesh.get_surface_override_material(2)
	eye_energy = look.get("eye", 9.0)
	eye.emission_energy_multiplier = eye_energy
	for m: ShaderMaterial in [plate, joint]:
		for p: String in ["wear", "plate_rough", "plate_metal", "clearcoat_amount", "seam_energy", "rim_energy"]:
			if look.has(p):
				m.set_shader_parameter(p, look[p])
	_seams = Vector2.ONE * float(look.get("seam_energy", 3.0))
	bend = Bend.new()
	bend.body = mesh
	bend.root = self
	skel.add_child(bend)
	# Where the clip has a hand and where the hand is are two things, once something has bent the arm.
	for b: String in ["hand.R", "forearm.L", "chest"]:
		var ride := BoneAttachment3D.new()
		ride.bone_name = b
		skel.add_child(ride)
		_on[b] = ride
	for part: String in look.get("thick", {}):
		thicken(part, look["thick"][part])
	for part: String in look.get("gone", []):
		lose(part)
	scale = Vector3.ONE * float(look.get("size", 1.0))
	play(&"Idle", 0.0)


const Gait = preload("res://player/gait.gd")
## How fast the floor goes by under each clip, at its own speed and full size.
const PACE: Dictionary = {&"strafe_left": 1.80, &"strafe_right": 1.80, &"strafe_front": 1.80, &"strafe_back": 1.80, &"running_gun": 3.6}
var feet: Gait ## the same that Pace has: a foot that is down stays down
var _hips: Lead
var _step: StringName = &""
var _at_was := Vector3.INF
var _going := Vector3.ZERO


## The legs go where it is going, and what is above them goes on looking at you.
class Lead extends SkeletonModifier3D:
	var yaw: float = 0.0

	func _process_modification_with_delta(_delta: float) -> void:
		if absf(yaw) < 0.005:
			return
		var s: Skeleton3D = get_skeleton()
		for b: Array in [[&"hips", yaw], [&"spine1", -yaw]]:
			var i: int = s.find_bone(b[0])
			var x: Transform3D = s.get_bone_global_pose(i)
			s.set_bone_global_pose(i, Transform3D(Basis(Vector3.UP, b[1]) * x.basis, x.origin))


## Wherever it has been moved to since last time, it got there by its own legs, if there is a floor under it.
func stride(floor_: bool, delta: float) -> void:
	if feet == null:
		_hips = Lead.new()
		skel.add_child(_hips)
		skel.move_child(_hips, bend.get_index())
		feet = Gait.new()
		skel.add_child(feet)
		feet.setup(skel)
	var by: Vector3 = (global_position - _at_was) * Vector3(1, 0, 1) if _at_was != Vector3.INF else Vector3.ZERO
	_at_was = global_position
	feet.own += by
	var now: Vector3 = by / maxf(delta, 0.001)
	if now.length() < 60.0: # further than that it was put there
		_going = _going.lerp(now, 1.0 - exp(-16.0 * delta))
	var speed: float = _going.length()
	var way: Vector3 = global_basis.orthonormalized().inverse() * _going
	var clip: StringName = &"Idle"
	var lead: float = 0.0
	if not floor_:
		clip = &"jump_3_midair"
	elif _held == &"" and speed > 0.6:
		# Not from one to another and back while it goes slantwise.
		var side: bool = absf(way.x) > absf(way.z) * (0.75 if _step in [&"strafe_left", &"strafe_right"] else 1.35)
		if side:
			clip = &"strafe_left" if way.x > 0.0 else &"strafe_right"
			lead = clampf(angle_difference(signf(way.x) * PI * 0.5, atan2(way.x, way.z)), -0.8, 0.8)
		elif way.z > 0.0:
			clip = &"running_gun" if speed > (3.2 if _step == &"running_gun" else 4.2) else &"strafe_front"
			lead = clampf(atan2(way.x, way.z), -0.8, 0.8)
		else:
			clip = &"strafe_back"
			lead = clampf(angle_difference(PI, atan2(way.x, way.z)), -0.8, 0.8)
	if clip != _step:
		_step = clip
		play(clip, 0.18)
	anim.speed_scale = clampf(speed / (float(PACE[clip]) * scale.y), 0.7, 3.2) if PACE.has(clip) else 1.0
	_hips.yaw = lerp_angle(_hips.yaw, lead, 1.0 - exp(-10.0 * delta))
	feet.ground = floor_ and speed < 9.0 and bend.seat <= 0.0 and not bend.lies
	feet.still = speed < 0.3
	feet.tall = move_toward(feet.tall, 0.6 if floor_ and _held == &"" else 0.0, delta * 5.0)


## Whatever it was doing with its legs, it is not any more.
func stand() -> void:
	_step = &""
	_at_was = Vector3.INF
	_going = Vector3.ZERO
	if feet != null:
		feet.ground = false
		feet.tall = 0.0
		_hips.yaw = 0.0


## This one is him: he lights up when he speaks.
func give_voice() -> void:
	var v: Node = (load("res://player/voice_light.gd") as Script).new()
	add_child(v)
	v.call(&"setup", mesh)


func play(clip: StringName, blend: float = 0.3, rate: float = 1.0) -> void:
	anim.play(clip, blend, rate)


func _under(bone: String) -> Array[int]:
	var from: int = skel.find_bone(bone)
	var out: Array[int] = []
	for i in skel.get_bone_count():
		var j: int = i
		while j >= 0 and j != from:
			j = skel.get_bone_parent(j)
		if j == from:
			out.append(i)
	return out


## Everything from this bone outwards is not there.
func lose(bone: String) -> void:
	for i in _under(bone):
		mesh.skin.set_bind_pose(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


func regrow(bone: String, k: float) -> void:
	for i in _under(bone):
		mesh.skin.set_bind_pose(i, Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3.ZERO))


## Only this bone and what hangs from it.
func only(bone: String) -> void:
	var keep: Array[int] = _under(bone)
	for i in skel.get_bone_count():
		if not keep.has(i):
			mesh.skin.set_bind_pose(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


func thicken(part: String, k: Vector3) -> void:
	for i in skel.get_bone_count():
		var n: String = skel.get_bone_name(i)
		if n == part or n.begins_with(part + ".") or part == "*":
			mesh.skin.set_bind_pose(i, Transform3D(Basis.from_scale(k), Vector3.ZERO))


var _on: Dictionary = {} ## bone -> what rides on it, after everything that bends it

func at_bone(bone: String) -> Vector3:
	if _on.has(bone):
		return skel.global_transform * (_on[bone] as Node3D).position
	return skel.global_transform * skel.get_bone_global_pose(skel.find_bone(bone)).origin


## Flat out: how each limb lies when nothing is holding it. No two the same.
static func sprawl(k: float) -> Dictionary:
	var a: float = sin(k * 12.9) * 0.5 + 0.5
	var c: float = sin(k * 7.3 + 2.0) * 0.5 + 0.5
	return {"spine1": ["spine2", Vector3(0.10 * a - 0.05, 1, 0.02)], "chest": ["neck", Vector3(0.12 * c - 0.06, 1, 0.0)], "neck": ["head.001", Vector3(0.30 * a - 0.15, 1, 0.06)],
		"upper_arm.L": ["forearm.L", Vector3(1.0, 0.5 * a - 0.55, -0.12)], "forearm.L": ["hand.L", Vector3(0.7, 1.1 * a - 0.2, 0.0)],
		"upper_arm.R": ["forearm.R", Vector3(-0.75, -0.55 - 0.4 * c, -0.12)], "forearm.R": ["hand.R", Vector3(-0.9 + c, -0.8, 0.0)],
		"thigh.L": ["knee.L", Vector3(0.22 + 0.25 * c, -1, 0.0)], "knee.L": ["foot.L", Vector3(0.05 - 0.45 * c, -1, -0.02)],
		"thigh.R": ["knee.R", Vector3(-0.30 - 0.25 * a, -1, 0.10 * a)], "knee.R": ["foot.R", Vector3(-0.10 + 0.4 * a, -1, -0.12 * a)]}


## Whatever was in it has moved on. The knees go first, then all of it, and it
## stays where it lands.
func drop(dir: float, secs: float = 0.9, sitting: bool = false) -> void:
	secs = maxf(secs, 0.45)
	stand()
	_let_go()
	bend.stand = 0.0
	bend.breathe = 0.0
	anim.play(&"Idle", 0.2, 0.3)
	bend.limbs = sprawl(randf() * 9.0)
	bend.lies = true
	bend.floor_y = global_position.y
	var tw := create_tween().set_parallel()
	_drop = tw
	tw.tween_property(eye, ^"emission_energy_multiplier", 0.0, 0.15)
	tw.tween_method(func(f: float) -> void:
		plate.set_shader_parameter(&"seam_energy", 2.2 * f)
		joint.set_shader_parameter(&"seam_energy", 3.0 * f), 1.0, 0.0, 0.25)
	_held = &""
	var was: Dictionary = bend.turn.duplicate()
	var buckle: Dictionary = {&"thigh.L": Vector3(-0.85, 0, 0.1), &"thigh.R": Vector3(-0.6, 0, -0.1), &"knee.L": Vector3(1.5, 0, 0), &"knee.R": Vector3(1.2, 0, 0), &"spine1": Vector3(0.3, 0, 0.1), &"neck": Vector3(0.5, 0.2, 0)}
	var yaw: float = rotation.y
	bend.floor_of = self
	var sat: float = bend.seat
	if sitting:
		# From where it sits: it does not get up to fall over.
		buckle = {}
		bend.dip = bend._sank
		bend.seat = 0.0
		sat = 0.0
	tw.tween_method(func(f: float) -> void:
		var down: float = smoothstep(0.0, 0.42, f)
		var over: float = smoothstep(0.0 if sitting else 0.30, 1.0, f)
		if sitting:
			down = over
		over *= over
		for b: StringName in buckle.keys() + was.keys():
			bend.turn[b] = (was.get(b, Vector3.ZERO) as Vector3).lerp(buckle.get(b, Vector3.ZERO), down) * (1.0 - over)
		bend.limp = over
		bend.seat = minf(sat * (1.0 - down), 0.999)
		rotation = Vector3(dir * PI * 0.5 * over, yaw + 0.25 * over, 0.0), 0.0, 1.0, secs)
	get_tree().create_timer(secs + 0.6).timeout.connect(func() -> void:
		if is_instance_valid(self) and _drop == tw: # it may have been needed again since
			bend.floor_of = null
			anim.pause())


## Already sitting: over on its back.
func fold() -> void:
	drop(-1.0, 0.8, true)


## On the floor, properly: its weight on it, and nothing of it through it.
func sit(turn: Dictionary) -> void:
	stand()
	play(&"Idle", 0.0, 0.0)
	anim.seek(0.0, true)
	bend.turn = turn.duplicate()
	bend.floor_y = global_position.y
	bend.dip = 0.0
	bend.seat = 1.0
	bend.breathe = 1.0


## On its feet again, as it was before anything happened to it.
func wake() -> void:
	stand()
	_let_go()
	_drop = null
	bend.breathe = 0.0
	anim.speed_scale = 1.0
	_held = &""
	bend.turn = {}
	bend.limp = 0.0
	bend.lies = false
	bend.floor_of = null
	bend.seat = 0.0
	bend.dip = 0.0
	bend.stand = 0.0
	rotation.x = 0.0
	rotation.z = 0.0
	eye.emission_energy_multiplier = eye_energy
	plate.set_shader_parameter(&"seam_energy", _seams.x)
	joint.set_shader_parameter(&"seam_energy", _seams.y)
	play(&"Idle", 0.0)


## How it holds itself in a fight. Turns on top of an idle, the way he is built: -X is forwards for a limb.
const POSES: Dictionary = {
	&"": {},
	# Low, side on, everything it has behind it.
	&"coil": {&"hips": Vector3(0.30, -0.55, 0), &"spine1": Vector3(0.30, -0.35, 0), &"neck": Vector3(-0.42, 0.75, 0), &"thigh.L": Vector3(-1.05, 0, 0.10), &"knee.L": Vector3(0.75, 0, 0), &"thigh.R": Vector3(0.30, 0, -0.18), &"knee.R": Vector3(0.75, 0, 0),
		&"upper_arm.R": Vector3(0.95, 0, -0.35), &"forearm.R": Vector3(0.55, 0, 0), &"upper_arm.L": Vector3(-0.85, 0, 0.30), &"forearm.L": Vector3(-1.15, 0, 0)},
	# All of it, gone through you.
	&"strike": {&"hips": Vector3(0.35, 0.55, 0), &"spine1": Vector3(0.35, 0.45, 0), &"neck": Vector3(-0.50, -0.70, 0), &"thigh.L": Vector3(-1.25, 0, 0.05), &"knee.L": Vector3(0.55, 0, 0), &"thigh.R": Vector3(0.75, 0, -0.08), &"knee.R": Vector3(0.70, 0, 0),
		&"upper_arm.R": Vector3(-1.75, 0, 0.25), &"forearm.R": Vector3(-1.45, 0, 0.55), &"upper_arm.L": Vector3(0.95, 0, 0.30), &"forearm.L": Vector3(0.50, 0, 0)},
	# Too far. One knee, one hand on the floor, and its back is open.
	&"spent": {&"hips": Vector3(0.45, 0, 0), &"spine1": Vector3(0.50, 0.12, 0), &"neck": Vector3(-0.20, 0.30, 0), &"thigh.L": Vector3(-1.95, 0, 0.18), &"knee.L": Vector3(1.50, 0, 0), &"thigh.R": Vector3(-0.25, 0, -0.12), &"knee.R": Vector3(1.32, 0, 0),
		&"upper_arm.R": Vector3(-0.55, 0, -0.30), &"forearm.R": Vector3(-0.15, 0, 0), &"upper_arm.L": Vector3(-0.60, 0, 0.35), &"forearm.L": Vector3(-1.20, 0, -0.45)},
	# Its gun, in your face.
	&"aim": {&"spine1": Vector3(0.05, -0.20, 0), &"neck": Vector3(0.04, 0.20, 0), &"thigh.L": Vector3(-0.28, 0, 0.10), &"knee.L": Vector3(0.22, 0, 0), &"thigh.R": Vector3(0.20, 0, -0.12), &"knee.R": Vector3(0.20, 0, 0), &"upper_arm.R": Vector3(-1.50, 0, 0.10), &"forearm.R": Vector3(-1.50, 0, 0.04), &"upper_arm.L": Vector3(0.20, 0, 0.18)}}
var _held: StringName = &""
var _hold: Tween


var _drop: Tween
var bends: Array[Tween] = [] ## whatever else is moving it


func _let_go() -> void:
	for tw: Tween in bends + ([_hold, _drop] as Array[Tween]):
		if tw != null and tw.is_valid():
			tw.kill()
	bends.clear()


## Out of whatever it was in the middle of, and stood up straight.
func settle(secs: float) -> void:
	if bend.lies or bend.seat > 0.0:
		return
	_let_go()
	_held = &"?"
	hold(&"", secs)


## Into it in `secs`, and it stays there until it is told something else.
func hold(pose: StringName, secs: float) -> void:
	if pose == _held or bend.lies: # what is lying there stays lying there
		return
	_held = pose
	if _hold != null:
		_hold.kill()
	var to: Dictionary = POSES[pose]
	var was: Dictionary = bend.turn.duplicate()
	var stood: float = bend.stand
	bend.floor_y = global_position.y
	_hold = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_hold.tween_method(func(f: float) -> void:
		var all: Dictionary = {}
		for b: StringName in was.keys() + to.keys():
			all[b] = (was.get(b, Vector3.ZERO) as Vector3).lerp(to.get(b, Vector3.ZERO), f)
		bend.turn = all
		bend.stand = lerpf(stood, 0.0 if to.is_empty() else 1.0, f), 0.0, 1.0, maxf(secs, 0.02))


func held() -> StringName:
	return _held
