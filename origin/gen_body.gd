extends Node3D
## One generation: our own rig in a different finish and shape. The skin's bind
## poses are used to thicken, thin or take away parts, so nothing the skeleton
## does is touched; `Bend` turns joints on top of whatever clip is playing.

const Body = preload("res://player/android_body.gd")
const RIG: String = "res://player/model/player.glb"


class Bend extends SkeletonModifier3D:
	var turn: Dictionary = {} ## bone -> Vector3, radians about the body's own axes
	var k: float = 1.0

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


var skel: Skeleton3D
var anim: AnimationPlayer
var bend: Bend
var mesh: MeshInstance3D
var plate: ShaderMaterial
var joint: ShaderMaterial
var eye: StandardMaterial3D
var eye_energy: float = 9.0
var _model: Node3D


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


## Whatever was in it has moved on.
func drop(dir: float, secs: float = 0.9) -> void:
	anim.pause()
	var tw := create_tween().set_parallel()
	tw.tween_property(eye, ^"emission_energy_multiplier", 0.0, 0.15)
	tw.tween_method(func(f: float) -> void:
		plate.set_shader_parameter(&"seam_energy", 2.2 * f)
		joint.set_shader_parameter(&"seam_energy", 3.0 * f), 1.0, 0.0, 0.25)
	tw.tween_property(self, ^"rotation:x", dir * 1.5, secs).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, ^"position:y", position.y + 0.11 * scale.y, secs)
	var t: Dictionary = {&"spine1": Vector3(0.25, 0, 0.1), &"neck": Vector3(0.5, 0.3, 0), &"upper_arm.L": Vector3(-0.8, 0, 0.7), &"upper_arm.R": Vector3(-0.5, 0, -0.5), &"knee.L": Vector3(0.7, 0, 0), &"thigh.L": Vector3(-0.4, 0, 0.1)}
	var was: Dictionary = bend.turn.duplicate()
	tw.tween_method(func(f: float) -> void:
		for b: StringName in t:
			bend.turn[b] = (was.get(b, Vector3.ZERO) as Vector3).lerp(t[b], f), 0.0, 1.0, secs * 0.8)


## Already sitting: it only goes slack, back and over.
func fold() -> void:
	var tw := create_tween().set_parallel()
	tw.tween_property(eye, ^"emission_energy_multiplier", 0.0, 0.15)
	tw.tween_property(self, ^"rotation:x", -0.95, 0.8).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, ^"position:y", position.y + 0.30, 0.8).set_trans(Tween.TRANS_SINE)
	var was: Dictionary = bend.turn.duplicate()
	tw.tween_method(func(f: float) -> void:
		for b: StringName in [&"thigh.L", &"thigh.R"]:
			bend.turn[b] = (was[b] as Vector3) + Vector3(0.92 * f, 0, 0), 0.0, 1.0, 0.8)
