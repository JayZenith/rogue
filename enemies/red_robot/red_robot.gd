extends CharacterBody3D


signal exploded()

const Difficulty = preload("res://player/difficulty.gd")

enum State {
	IDLE = 0,
	APPROACH = 1,
	AIM = 2,
	SHOOTING = 3,
}

const PLAYER_AIM_TOLERANCE_DEGREES = deg_to_rad(15.0)

const SHOOT_WAIT: float = 6.0
const AIM_TIME: float = 1.0

const AIM_PREPARE_TIME: float = 0.5
const BLEND_AIM_SPEED: float = 0.05

## Gone rogue: sees further, never loses interest, moves and fires faster, and
## its beam does real harm. Off, it is the slow patrol robot it was built as.
@export var rogue: bool = false
const ROGUE_SIGHT: float = 28.0
const ROGUE_CALL: float = 32.0 ## others this near come too
const ROGUE_SPEED: float = 1.55
const ROGUE_DAMAGE: float = 15.0

const STRIDE: float = 1.233 ## seconds between footfalls in the walk
const FIRE_AT: float = 2.05 ## into the shoot animation

@export var test_shoot: bool = false

@export var target_position := Vector3()
@export var health: int = 5
@export var state: State = State.IDLE
@export var dead: bool = false
@export var aim_preparing: float = AIM_PREPARE_TIME

var _stride: float = STRIDE
var shoot_countdown: float = SHOOT_WAIT
var aim_countdown: float = AIM_TIME

var player: Node3D = null
var orientation := Transform3D()

const CHARGE: AudioStream = preload("res://enemies/red_robot/audio/charge.wav")
const FIRE: AudioStream = preload("res://enemies/red_robot/audio/shoot.wav")

var blast_scene: PackedScene = preload("res://enemies/red_robot/laser/impact_effect/impact_effect.tscn")

@onready var animation_tree: AnimationTree = $AnimationTree
@onready var shoot_animation: AnimationPlayer = $ShootAnimation

@onready var model: Node3D = $RedRobotModel
@onready var ray_from: BoneAttachment3D = model.get_node(^"Armature/Skeleton3D/RayFrom")
@onready var ray_mesh: MeshInstance3D = ray_from.get_node(^"RayMesh")
@onready var laser_raycast: RayCast3D = ray_from.get_node(^"RayCast")
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

@onready var explosion_sound: AudioStreamPlayer3D = $SoundEffects/Explosion
@onready var hit_sound: AudioStreamPlayer3D = $SoundEffects/Hit

@onready var walk_sound: AudioStreamPlayer3D = $SoundEffects/Walk
@onready var cannon_sound: AudioStreamPlayer3D = $SoundEffects/Cannon

@onready var death: Node3D = $Death
@onready var death_shield1: RigidBody3D = death.get_node(^"PartShield1")
@onready var death_shield2: RigidBody3D = death.get_node(^"PartShield2")
@onready var death_head: RigidBody3D = death.get_node(^"PartHead")
@onready var death_detach_spark1: CPUParticles3D = death.get_node(^"DetachSpark1")
@onready var death_detach_spark2: CPUParticles3D = death.get_node(^"DetachSpark2")


func _ready() -> void:
	orientation = global_transform
	orientation.origin = Vector3()
	_mute_tracks()
	$AnimationTree.active = true
	if rogue:
		add_to_group(&"rogue_patrol")
		var sight := SphereShape3D.new()
		sight.radius = ROGUE_SIGHT
		($PlayerDetectionArea/CollisionShape3D as CollisionShape3D).shape = sight
		# Four of these hunting at once must not drown out the voices.
		for n: Array in [[^"SoundEffects/Walk", -13.0], [^"SoundEffects/Cannon", -7.0], [^"SoundEffects/Explosion", 1.0], [^"SoundEffects/Hit", -6.0]]:
			var s := get_node(n[0]) as AudioStreamPlayer3D
			s.volume_db = n[1]
			s.unit_size = 8.0
		# Stepped by hand, so its stride and its turns quicken together.
		animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		shoot_animation.speed_scale = 1.3
	if test_shoot:
		shoot_countdown = 0.0

	if dead:
		model.visible = false
		collision_shape.disabled = true
		animation_tree.active = false

	animate(0.0)


## Footsteps and cannon used to play from inside the animations. Blended there,
## their level can come out as NaN, which silences the entire game. They are
## played by hand instead (`_footsteps`, `play_shoot`).
func _mute_tracks() -> void:
	for ap: AnimationPlayer in [shoot_animation, animation_tree.get_node(animation_tree.anim_player)]:
		for n in ap.get_animation_list():
			var a: Animation = ap.get_animation(n)
			for t in a.get_track_count():
				if a.track_get_type(t) == Animation.TYPE_AUDIO:
					a.track_set_enabled(t, false)


func _footsteps(delta: float) -> void:
	if Vector2(velocity.x, velocity.z).length() < 0.4 or not is_on_floor():
		_stride = STRIDE * 0.5
		return
	_stride -= delta * (ROGUE_SPEED if rogue else 1.0)
	if _stride <= 0.0:
		_stride += STRIDE
		walk_sound.play()


func resume_approach() -> void:
	state = State.APPROACH
	aim_preparing = AIM_PREPARE_TIME
	shoot_countdown = _wait()


func _wait() -> float:
	return randf_range(1.4, 2.4) * Difficulty.rest() if rogue else SHOOT_WAIT


## Start on `body`, and bring the ones nearby.
func hunt(body: Node3D, call_others: bool = true) -> void:
	if dead or player != null or body == null:
		return
	player = body
	state = State.APPROACH
	shoot_countdown = randf_range(0.9, 1.8) * Difficulty.rest()
	if call_others:
		for other in get_tree().get_nodes_in_group(&"rogue_patrol"):
			if other != self and global_position.distance_to(other.global_position) < ROGUE_CALL:
				other.hunt(body, false)


## Forget the player for a moment (they have just been put back on their feet).
func hold_fire(seconds: float) -> void:
	if state == State.APPROACH:
		shoot_countdown = maxf(shoot_countdown, seconds)


@rpc("call_local")
func hit() -> void:
	if dead:
		return
	var param = "parameters/hit" + str(randi() % 3 + 1) + "/request"
	animation_tree[param] = 1
	hit_sound.play()
	health -= 1
	if rogue and player == null:
		hunt(get_tree().get_first_node_in_group(&"local_player") as Node3D)
	if health == 0:
		dead = true
		animation_tree.active = false
		model.visible = false
		death.visible = true
		collision_shape.disabled = true

		death_detach_spark1.emitting = true
		death_detach_spark2.emitting = true

		death_shield1.explode()
		death_shield2.explode()
		death_head.explode()

		explosion_sound.play()
		exploded.emit()

		if multiplayer.is_server():
			await get_tree().create_timer(10.0).timeout
			queue_free()


func shoot() -> void:
	var gt: Transform3D = ray_from.global_transform
	var ray_origin: Vector3 = ray_from.global_transform.origin
	# The RayCast3D is rotated 90 degrees inside the BoneAttachment3D.
	var ray_dir: Vector3 = gt.basis.y
	var max_dist: float = 1000.0

	var col: Dictionary = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_dir * max_dist, 0xFFFFFFFF, [self] ))
	if not col.is_empty():
		max_dist = ray_origin.distance_to(col.position)
		if col.collider == player:
			pass # Kill.
	# Clip ray in shader.
	_clip_ray(max_dist)
	# Position laser ember particles
	var mesh_offset: float = ray_mesh.position.z
	var laser_ember: CPUParticles3D = $RedRobotModel/Armature/Skeleton3D/RayFrom/LaserEmber
	laser_ember.position = Vector3(0.0, 0.0, -max_dist / 2.0 - mesh_offset)
	laser_ember.emission_box_extents.z = (max_dist - absf(mesh_offset)) / 2.0
	if not col.is_empty():
		var blast = blast_scene.instantiate()
		get_tree().get_root().add_child(blast)
		blast.global_transform.origin = col.position
		# Stepping as it fires is stepping out of it, though it lands a moment later.
		if col.collider == player and player is Player and not (rogue and player._invulnerability > 0.0):
			await get_tree().create_timer(0.1).timeout
			if not rogue:
				player.add_camera_shake_trauma(13.0)
			elif is_instance_valid(player):
				player.apply_laser_damage(ROGUE_DAMAGE, ray_origin)


func animate(delta: float) -> void:
	if state == State.APPROACH:
		var to_player_local: Vector3 = target_position * global_transform
		# The front of the robot is +Z, and atan2 is zero at +X, so we need to use the Z for the X parameter (second one).
		var angle_to_player: float = atan2(to_player_local.x, to_player_local.z)
		if angle_to_player > PLAYER_AIM_TOLERANCE_DEGREES:
			animation_tree["parameters/state/transition_request"] = "turn_left"
		elif angle_to_player < -PLAYER_AIM_TOLERANCE_DEGREES:
			animation_tree["parameters/state/transition_request"] = "turn_right"
		elif target_position == Vector3.ZERO:
			animation_tree["parameters/state/transition_request"] = "idle"
		else:
			animation_tree["parameters/state/transition_request"] = "walk"
	else:
		animation_tree["parameters/state/transition_request"] = "idle"

	# Aiming or shooting
	if target_position != Vector3.ZERO:
		animation_tree["parameters/aiming/blend_amount"] = clamp(aim_preparing / AIM_PREPARE_TIME, 0, 1)

		var to_cannon_local: Vector3 = (target_position + Vector3.UP) * ray_mesh.global_transform
		var h_angle: float = rad_to_deg(atan2( to_cannon_local.x, -to_cannon_local.z))
		var v_angle: float = rad_to_deg(atan2( to_cannon_local.y, -to_cannon_local.z))
		var blend_pos: Vector2 = animation_tree.get("parameters/aim/blend_position")
		var h_motion: float = BLEND_AIM_SPEED * (1.7 if rogue else 1.0) * delta * -h_angle
		blend_pos.x += h_motion
		blend_pos.x = clampf(blend_pos.x, -1.0, 1.0)

		var v_motion: float = BLEND_AIM_SPEED * (1.7 if rogue else 1.0) * delta * v_angle
		blend_pos.y += v_motion
		blend_pos.y = clampf(blend_pos.y, -1.0, 1.0)

		animation_tree["parameters/aim/blend_position"] = blend_pos


func _physics_process(delta: float) -> void:
	if dead:
		return

	if not multiplayer.is_server():
		animate(delta)
		return

	if test_shoot:
		shoot()
		test_shoot = false

	if not player:
		target_position = Vector3()
		animate(delta)
		set_velocity(get_gravity() * delta)
		set_up_direction(Vector3.UP)
		move_and_slide()
		return

	target_position = player.global_transform.origin

	if state == State.APPROACH:
		if aim_preparing > 0:
			aim_preparing -= delta
			if aim_preparing < 0:
				aim_preparing = 0

		var to_player_local: Vector3 = target_position * global_transform
		# The front of the robot is +Z, and atan2 is zero at +X, so we need to use the Z for the X parameter (second one).
		var angle_to_player: float = atan2(to_player_local.x, to_player_local.z)
		if angle_to_player > -PLAYER_AIM_TOLERANCE_DEGREES and angle_to_player < PLAYER_AIM_TOLERANCE_DEGREES:
			# Facing player, try to shoot.
			shoot_countdown -= delta
			if shoot_countdown < 0.0:
				# See if player can be killed because in they're sight.
				var ray_origin = ray_from.global_transform.origin
				var ray_to = player.global_transform.origin + Vector3.UP # Above middle of player.
				var col = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ray_origin, ray_to, 0xFFFFFFFF, [self]))

				if not col.is_empty() and col.collider == player:
					state = State.AIM
					aim_countdown = 0.45 * Difficulty.warn() if rogue else AIM_TIME
					aim_preparing = 0.0
				else:
					# Player not in sight, do nothing.
					shoot_countdown = 0.4 if rogue else SHOOT_WAIT

	elif state == State.AIM or state == State.SHOOTING:
		var max_dist: float = 1000.0
		if laser_raycast.is_colliding():
			max_dist = (ray_from.global_transform.origin - laser_raycast.get_collision_point()).length()
		_clip_ray(max_dist)
		if aim_preparing < AIM_PREPARE_TIME:
			aim_preparing += delta
			if aim_preparing > AIM_PREPARE_TIME:
				aim_preparing = AIM_PREPARE_TIME

		aim_countdown -= delta
		if aim_countdown < 0.0 and state == State.AIM:
			var ray_origin: Vector3 = ray_from.global_transform.origin
			var ray_to: Vector3 = target_position + Vector3.UP
			var col: Dictionary = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(ray_origin, ray_to, 0xFFFFFFFF, [self]))
			if not col.is_empty() and col.collider == player:
				state = State.SHOOTING
				shoot_countdown = _wait()
				play_shoot.rpc()
			else:
				resume_approach()

	animate(delta)
	if rogue:
		animation_tree.advance(delta * ROGUE_SPEED)
	# Apply root motion to orientation.
	orientation *= Transform3D(animation_tree.get_root_motion_rotation(), animation_tree.get_root_motion_position())

	var h_velocity: Vector3 = orientation.origin / delta
	if rogue and h_velocity.length() > 0.2 and not _ground_ahead(h_velocity.normalized()):
		h_velocity = Vector3.ZERO
	velocity.x = h_velocity.x
	velocity.z = h_velocity.z
	velocity += get_gravity() * delta
	set_velocity(velocity)
	set_up_direction(Vector3.UP)
	move_and_slide()
	_footsteps(delta)

	orientation.origin = Vector3() # Clear accumulated root motion displacement (was applied to speed).
	orientation = orientation.orthonormalized() # orthonormalize orientation.

	global_transform.basis = orientation.basis


## Eager, not stupid: it will not follow you off an edge.
func _ground_ahead(dir: Vector3) -> bool:
	var from: Vector3 = global_position + dir * 1.7 + Vector3.UP
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.2, 1, [get_rid()])
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


@rpc("call_local")
func play_shoot() -> void:
	if rogue:
		shoot_animation.speed_scale = 1.3 / Difficulty.warn()
	shoot_animation.play(&"shoot")
	cannon_sound.stream = CHARGE
	cannon_sound.play()
	await get_tree().create_timer(FIRE_AT / shoot_animation.speed_scale).timeout
	if is_inside_tree() and not dead:
		cannon_sound.stream = FIRE
		cannon_sound.play()


func shoot_check() -> void:
	test_shoot = true


func _clip_ray(length: float) -> void:
	var mesh_offset: float = ray_mesh.position.z
	if not OS.has_feature("dedicated_server"):
		ray_mesh.get_surface_override_material(0).set_shader_parameter("clip", length + mesh_offset)


func _on_area_body_entered(body: Node3D) -> void:
	if rogue:
		if body is Player:
			hunt(body)
		return
	if body is Player or body.name == "Target":
		player = body
		state = State.APPROACH


func _on_area_body_exited(body: Node3D) -> void:
	if body is Player and not rogue:
		player = null
		state = State.IDLE
