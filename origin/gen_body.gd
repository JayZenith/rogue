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
		if limp > 0.0:
			for b: String in limbs:
				var i: int = s.find_bone(b)
				var x: Transform3D = s.get_bone_global_pose(i)
				var now: Vector3 = (s.get_bone_global_pose(s.find_bone(limbs[b][0])).origin - x.origin).normalized()
				x.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(now, (limbs[b][1] as Vector3).normalized()), limp)) * x.basis
				s.set_bone_global_pose(i, x)
		if floor_of != null:
			var low: float = INF
			for b: String in ["hips", "chest", "head.001", "hand.L", "hand.R", "knee.L", "knee.R", "foot.L", "foot.R", "forearm.L", "forearm.R"]:
				low = minf(low, (s.global_transform * s.get_bone_global_pose(s.find_bone(b))).origin.y - (0.13 if b in ["hips", "chest", "head.001"] else 0.05) * pow(floor_of.scale.y, 0.6))
			floor_of.global_position.y += (floor_y - low) * 0.5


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
	skel.add_child(bend)
	for part: String in look.get("thick", {}):
		thicken(part, look["thick"][part])
	for part: String in look.get("gone", []):
		lose(part)
	scale = Vector3.ONE * float(look.get("size", 1.0))
	play(&"Idle", 0.0)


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


func at_bone(bone: String) -> Vector3:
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
func drop(dir: float, secs: float = 0.9) -> void:
	secs = maxf(secs, 0.45)
	anim.play(&"Idle", 0.2, 0.3)
	bend.limbs = sprawl(randf() * 9.0)
	bend.floor_y = global_position.y
	var tw := create_tween().set_parallel()
	tw.tween_property(eye, ^"emission_energy_multiplier", 0.0, 0.15)
	tw.tween_method(func(f: float) -> void:
		plate.set_shader_parameter(&"seam_energy", 2.2 * f)
		joint.set_shader_parameter(&"seam_energy", 3.0 * f), 1.0, 0.0, 0.25)
	var was: Dictionary = bend.turn.duplicate()
	var buckle: Dictionary = {&"thigh.L": Vector3(-0.85, 0, 0.1), &"thigh.R": Vector3(-0.6, 0, -0.1), &"knee.L": Vector3(1.5, 0, 0), &"knee.R": Vector3(1.2, 0, 0), &"spine1": Vector3(0.3, 0, 0.1), &"neck": Vector3(0.5, 0.2, 0)}
	var yaw: float = rotation.y
	bend.floor_of = self
	tw.tween_method(func(f: float) -> void:
		var down: float = smoothstep(0.0, 0.42, f)
		var over: float = smoothstep(0.30, 1.0, f)
		over *= over
		for b: StringName in buckle.keys() + was.keys():
			bend.turn[b] = (was.get(b, Vector3.ZERO) as Vector3).lerp(buckle.get(b, Vector3.ZERO), down) * (1.0 - over)
		bend.limp = over
		rotation = Vector3(dir * PI * 0.5 * over, yaw + 0.25 * over, 0.0), 0.0, 1.0, secs)
	get_tree().create_timer(secs + 0.6).timeout.connect(func() -> void:
		if is_instance_valid(self):
			bend.floor_of = null
			anim.pause())


## Already sitting: over on its back.
func fold() -> void:
	drop(-1.0, 0.8)
	bend.floor_y -= position.y # it was sat lower than it stood


## On its feet again, as it was before anything happened to it.
func wake() -> void:
	bend.turn = {}
	bend.limp = 0.0
	bend.floor_of = null
	rotation.x = 0.0
	rotation.z = 0.0
	eye.emission_energy_multiplier = eye_energy
	plate.set_shader_parameter(&"seam_energy", _seams.x)
	joint.set_shader_parameter(&"seam_energy", _seams.y)
	play(&"Idle", 0.0)
