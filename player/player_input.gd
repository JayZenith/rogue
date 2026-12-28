class_name PlayerInputSynchronizer
extends MultiplayerSynchronizer

const Comfort = preload("res://effects_shared/comfort.gd")

const CAMERA_CONTROLLER_ROTATION_SPEED: float = 3.0
const CAMERA_MOUSE_ROTATION_SPEED: float = 0.001
# A minimum angle lower than or equal to -90 breaks movement if the player is looking upward.
const CAMERA_X_ROT_MIN: float = deg_to_rad(-89.9)
const CAMERA_X_ROT_MAX: float = deg_to_rad(70.0)

const CAMERA_BOB_SPEED: float = 9.0
const CAMERA_BOB_HEIGHT: float = 0.010

# Lock-on tuning.
const LOCK_MAX_RANGE: float = 70.0
const LOCK_BREAK_RANGE: float = 92.0
const LOCK_LOS_GRACE: float = 0.75
const LOCK_CAMERA_SMOOTH_TIME: float = 0.16
const LOCK_MANUAL_YAW_LIMIT: float = 0.95
const LOCK_STICK: float = 0.34 ## of what the stick does when nothing is held
const LOCK_MOUSE: float = 0.65
const LOCK_SOFT: float = 0.10 ## the mark throws itself about; the aim does not
const LOCK_MANUAL_PITCH_LIMIT: float = 0.85
const LOCK_MANUAL_DECAY: float = 1.1
const LOCK_MANUAL_HOLD: float = 2.0 ## seconds with no hand on it and no shot fired before it eases back
const LOCK_BACK: float = 0.45 ## the same, when what he is pointing at is not it: shooting or not, it comes back
const LOCK_OWN_AIM: float = 0.022 ## past this the shots go where he points, and not at the mark
const SPRINT_FOV_KICK: float = 3.0 ## wider when he runs
const SPRINT_FOV_MIN_SPEED: float = 3.2
const SPRINT_FOV_REF_SPEED: float = 6.6

# Scroll input (wheel, touchpad pan/drag) accumulated in _input and applied in _process
# so it works regardless of the current aim state or event timing.
var _shoulder_ray := PhysicsRayQueryParameters3D.new()
var _aim_ray := PhysicsRayQueryParameters3D.new()
var _lock_los_ray := PhysicsRayQueryParameters3D.new()
var _lock_los_exclude: Array[RID] = []
var _pending_scroll := Vector2.ZERO
var _mouse_look := Vector2.ZERO ## the mouse, while locked on
var _wheel_pressed_mask: int = 0

# Lightweight camera game-feel offsets layered on top of the animation player.
var _base_fov: float = 75.0
var _bob_phase: float = 0.0
var _bob_offset: float = 0.0
var _land_dip: float = 0.0
var _charge_dip: float = 0.0
var _charge_dip_target: float = 0.0
var _fov_kick: float = 0.0
var _arm_out: float = 2.4 ## how far back the camera really is
var _sprint_fov: float = 0.0
const LAG_MAX: float = 0.20 ## metres; the ray he is held on starts inside him, so no wall can be that near
var _lag := Vector3.ZERO ## the camera has weight as well: it is late, and then it is there
var _lag_vel := Vector3.ZERO
var nova_held: bool = false ## R, or R2
var left_shooting: bool = false ## L1, held: the other arm
var charging: bool = false ## L2, held: the left arm's big one
var charging_right: bool = false ## R2: the right arm's. Both together: nova
var glide_held: bool = false ## the left stick, pressed in
var glide_pull: float = 0.0
var grand: float = 0.0 ## 1: what is in front of you is as high as a building, so see more of it
var _grand: float = 0.0
var looming: float = 0.0 ## 1: it is right over you. Keep him and the floor in the picture, and let its head go out of the top
var _loom: float = 0.0
var shoot_asked: float = 0.0 ## a press of either gun, so that the quickest tap still counts
var left_asked: float = 0.0
var step_asked: float = 0.0 ## seconds left of having pressed for a quick step
var reload_asked: float = 0.0 ## the same, for loading
var nova_pull: float = 0.0 ## room for the globe in front of him

# Lock-on state (readable by player.gd and lock_on_reticle.gd).
var lock_target: Node3D = null
var locked_on: bool = false
var lock_point: Vector3 = Vector3.ZERO
var _lock_soft := Vector3.ZERO ## the mark with the jerks taken out: what the view and the aim follow
var _lock_yaw_vel: float = 0.0
var _lock_pitch_vel: float = 0.0
var _lock_los_lost_t: float = 0.0
var _lock_manual_offset: Vector2 = Vector2.ZERO
var _lock_hand_t: float = 0.0 ## since he last moved it himself
var _on_it: bool = false ## he has pulled it off the middle, but onto another part of the same one
var _lead_was := Vector3.INF
var _lead_who: Node3D
var _lead := Vector3.ZERO ## how fast the mark is going
var _hand_still: float = 0.0 ## the same, whatever he is shooting
var _lock_next_t: float = 0.0
var _cam_zero_forward: Vector3 = Vector3(0.0, 0.0, -1.0)

# Synchronized controls
@export var aiming: bool = false
@export var shoot_target := Vector3()
@export var motion := Vector2()
@export var shooting: bool = false
# This is handled via RPC for now
@export var jumping: bool = false
# Hold state for the tap-vs-charge high jump (synced like `shooting`).
@export var jump_held: bool = false

# Cinematic control: walk by `scripted_motion` while the view tracks `lock_point`.
var scripted: bool = false
var scripted_motion := Vector2.ZERO
var free_look: bool = false ## scripted, but you may still glance about
var at_ease: bool = false ## nobody to point a gun at: he just stands there

# Camera and effects
@export var camera_animation: AnimationPlayer
@export var crosshair: TextureRect
@export var camera_base: Node3D
@export var camera_rot: Node3D
@export var camera_camera: Camera3D
@export var color_rect: ColorRect


func _ready() -> void:
	_shoulder_ray.collision_mask = 1
	_aim_ray.collision_mask = 0b11
	_lock_los_ray.collision_mask = 1
	_lock_los_exclude.resize(2)
	_lock_los_ray.exclude = _lock_los_exclude
	var pawn := get_parent() as CollisionObject3D
	if pawn != null:
		_aim_ray.exclude = [pawn.get_rid()]
		_shoulder_ray.exclude = _aim_ray.exclude
	if camera_camera != null:
		_base_fov = camera_camera.fov
		var arm: Node = camera_camera.get_parent()
		if arm is Node3D:
			var zero_fwd: Vector3 = (arm as Node3D).transform.basis.orthonormalized() * Vector3(0.0, 0.0, -1.0)
			if zero_fwd.length_squared() > 0.0001:
				_cam_zero_forward = zero_fwd.normalized()
	if get_multiplayer_authority() == multiplayer.get_unique_id():
		camera_camera.make_current()
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	else:
		set_process(false)
		set_process_input(false)
		color_rect.hide()


func _process(delta: float) -> void:
	if scripted:
		motion = scripted_motion
		aiming = not at_ease
		shooting = false
		jumping = false
		jump_held = false
		nova_held = false
		left_shooting = false
		charging = false
		charging_right = false
		glide_held = false
		shoot_asked = 0.0
		left_asked = 0.0
		step_asked = 0.0
		reload_asked = 0.0
		if free_look:
			_glance(_asked(_pending_scroll) + _asked(Input.get_vector(&"view_left", &"view_right", &"view_up", &"view_down")) * delta * CAMERA_CONTROLLER_ROTATION_SPEED, delta)
		_pending_scroll = Vector2.ZERO
		shoot_target = lock_point
		_track_lock_camera(delta)
		_update_camera_feel(delta)
		return
	motion = Vector2(
			Input.get_action_strength(&"move_right") - Input.get_action_strength(&"move_left"),
			Input.get_action_strength(&"move_back") - Input.get_action_strength(&"move_forward")).limit_length(1.0)
	if Input.is_action_just_pressed(&"lock_on"):
		if _is_lock_active():
			clear_lock_on()
		else:
			_try_acquire_lock_target()
	_update_lock_state(delta)
	var locked_now: bool = locked_on and _is_lock_active()

	# Positive camera_rot.rotation.x pitches the view DOWN in this rig, so
	# view_up must produce a NEGATIVE y move and view_down a positive one.
	var camera_move := Vector2(
			Input.get_action_strength(&"view_right") - Input.get_action_strength(&"view_left"),
			Input.get_action_strength(&"view_down") - Input.get_action_strength(&"view_up"))
	camera_move = _asked(camera_move)
	var camera_speed_this_frame: float = delta * CAMERA_CONTROLLER_ROTATION_SPEED
	if locked_now:
		# Lock-on: critically-damped tracking keeps target centered; manual
		# scroll/arrow/mouse look adds a small bounded offset that eases back.
		# Small pushes are fine ones. It gets stiffer the further off the mark he is, and never lets go by itself.
		var push: float = minf(camera_move.length(), 1.0)
		var manual_look: Vector2 = _asked(_pending_scroll) * LOCK_MOUSE + camera_move * push * camera_speed_this_frame * LOCK_STICK + _mouse_look * LOCK_MOUSE
		if manual_look.x * _lock_manual_offset.x > 0.0:
			manual_look.x *= 1.0 - 0.75 * smoothstep(0.45, 1.0, absf(_lock_manual_offset.x) / LOCK_MANUAL_YAW_LIMIT)
		if manual_look.y * _lock_manual_offset.y > 0.0:
			manual_look.y *= 1.0 - 0.75 * smoothstep(0.45, 1.0, absf(_lock_manual_offset.y) / LOCK_MANUAL_PITCH_LIMIT)
		_pending_scroll = Vector2.ZERO
		_lock_soft = _lock_soft.lerp(lock_point, 1.0 - exp(-delta / LOCK_SOFT))
		_glance(manual_look, delta)
		_lock_follow_hand(delta)
		_track_lock_camera(delta)
	else:
		_lock_manual_offset = Vector2.ZERO
		_lock_hand_t = 0.0
		if _pending_scroll != Vector2.ZERO:
			rotate_camera(_asked(_pending_scroll))
			_pending_scroll = Vector2.ZERO
		rotate_camera(camera_move * camera_speed_this_frame)
	_mouse_look = Vector2.ZERO

	if aiming: # only a scene holds the gun up; locking on is how the player aims
		aiming = false # the view is where it was: nothing to move back

	left_shooting = Input.is_action_pressed(&"shoot_left")
	charging = Input.is_action_pressed(&"charge")
	charging_right = Input.is_action_pressed(&"charge_right")
	# Both at once is the biggest one, when he has it. When he has not, it is one from each arm.
	nova_held = Input.is_action_pressed(&"nova") or charging and charging_right and (get_parent().nova.busy() or get_parent().nova.ready_to_go())
	glide_held = Input.is_action_pressed(&"glide")
	shoot_asked = 0.1 if Input.is_action_just_pressed(&"shoot") else maxf(0.0, shoot_asked - delta)
	left_asked = 0.1 if Input.is_action_just_pressed(&"shoot_left") else maxf(0.0, left_asked - delta)
	step_asked = 0.22 if Input.is_action_just_pressed(&"sidestep") else maxf(0.0, step_asked - delta)
	reload_asked = 0.3 if Input.is_action_just_pressed(&"reload") else maxf(0.0, reload_asked - delta)
	jump_held = Input.is_action_pressed("jump")
	if Input.is_action_just_pressed("jump"):
		jump.rpc()

	shooting = Input.is_action_pressed("shoot")
	if locked_now and _is_lock_active() and not own_aim():
		# Left alone, the shots go to the mark: where it will be when they get there.
		_on_it = true
		shoot_target = _led(delta)
	else:
		# Persistent center-reticle aim point: always tracked so omnidirectional
		# hip-fire arm aiming, aiming shots and lingering gun poses all converge
		# on what the reticle is actually pointing at.
		var ch_pos: Vector2 = camera_camera.get_viewport().get_visible_rect().size * 0.5
		var ray_from = camera_camera.project_ray_origin(ch_pos)
		var ray_dir = camera_camera.project_ray_normal(ch_pos)
		if locked_now and _is_lock_active():
			ray_from = camera_camera.global_position
			ray_dir = aim_way()

		var end: Vector3 = ray_from + ray_dir * 1000.0
		# From beside him, not from the lens: what stands behind his shoulder is not what he means.
		ray_from += ray_dir * maxf(0.0, (get_parent().global_position + Vector3.UP * 1.2 - ray_from).dot(ray_dir))
		_aim_ray.from = ray_from
		_aim_ray.to = end
		var col := camera_camera.get_world_3d().direct_space_state.intersect_ray(_aim_ray)
		if col.is_empty():
			shoot_target = end
		else:
			shoot_target = col.position
		_on_it = locked_now and not col.is_empty() and col.collider == lock_target
		for n: Node in get_tree().get_nodes_in_group(&"aimed_at"):
			var soft: Vector3 = n.call(&"aim_at", ray_from, shoot_target)
			if soft != Vector3.INF:
				shoot_target = soft
				_on_it = true

	# Fade out to black if falling out of the map. -17 is lower than
	# the lowest valid position checked the map (which is a bit under -16).
	# At 15 units below -17 (so -32), the screen turns fully black.
	var player_transform: Transform3D = get_parent().global_transform
	if player_transform.origin.y < -17.0:
		color_rect.modulate.a = minf((-17.0 - player_transform.origin.y) / 15.0, 1.0)
	else:
		# Fade out the black ColorRect progressively after being teleported back.
		color_rect.modulate.a *= 1.0 - delta * 4.0
	_update_camera_feel(delta)


# ---------------------------------------------------------------------------
# Lock-on targeting / camera tracking / target ring
# ---------------------------------------------------------------------------

func is_locked_on() -> bool:
	return locked_on and _is_lock_active()


func _is_lock_active() -> bool:
	return lock_target != null and is_instance_valid(lock_target) and locked_on


## A small look away from what the view is held on. It eases back.
func _glance(by: Vector2, delta: float) -> void:
	var was: Vector2 = _lock_manual_offset
	var far := Vector2(LOCK_MANUAL_YAW_LIMIT, LOCK_MANUAL_PITCH_LIMIT) if not scripted else Vector2(0.22, 0.16)
	_lock_manual_offset = (was + by).clamp(-far, far)
	if not scripted: # at once, as if it were not held on anything
		rotate_camera(_lock_manual_offset - was)
	_hand_still = 0.0 if by.length() > 0.0004 else _hand_still + delta
	_lock_hand_t = 0.0 if by.length() > 0.0004 else _lock_hand_t + delta
	# It is his for as long as he is using it.
	var busy: bool = shooting or left_shooting or charging or charging_right or nova_held
	if scripted:
		_lock_manual_offset *= exp(-LOCK_MANUAL_DECAY * delta)
	elif not _on_it and _lock_hand_t > LOCK_BACK:
		# Off it altogether, that is not aiming at anything: straight back onto the mark.
		_lock_manual_offset *= exp(-6.0 * delta)
	elif not busy and _lock_hand_t > LOCK_MANUAL_HOLD:
		_lock_manual_offset *= exp(-LOCK_MANUAL_DECAY * delta)


## Which way he is pointing while locked on: at the mark, and then as far off it as
## he has pushed. The view is not always centred on the mark, so this is not the middle of the screen.
func aim_way() -> Vector3:
	var d: Vector3 = (_lock_soft - camera_camera.global_position).normalized()
	d = d.rotated(Vector3.UP, -_lock_manual_offset.x)
	var right: Vector3 = d.cross(Vector3.UP)
	if right.length() < 0.05:
		return d
	var up: float = asin(clampf(d.y, -1.0, 1.0))
	return d.rotated(right.normalized(), clampf(up - _lock_manual_offset.y, -1.5, 1.5) - up)


## Where on the screen that is.
func aim_spot() -> Vector2:
	if not is_locked_on() or scripted:
		return camera_camera.get_viewport().get_visible_rect().size * 0.5
	return camera_camera.unproject_position(camera_camera.global_position + aim_way() * 50.0)


## A shot takes a moment to get there. It does not jump about: a mark that has
## only been moved from one place to another has not gone anywhere fast.
func _led(delta: float) -> Vector3:
	if _lead_who != lock_target or _lead_was == Vector3.INF:
		_lead_who = lock_target
		_lead = Vector3.ZERO
	else:
		var v: Vector3 = (lock_point - _lead_was) / maxf(delta, 0.001)
		if v.length() < 32.0:
			_lead = _lead.lerp(v.limit_length(16.0), 1.0 - exp(-delta / 0.14))
	_lead_was = lock_point
	var far: float = (get_parent() as Node3D).global_position.distance_to(lock_point)
	return lock_point + _lead * minf(far / 44.0, 0.9) * 0.85


## He has pulled it off the mark himself.
func own_aim() -> bool:
	return is_locked_on() and not scripted and _lock_manual_offset.length() > LOCK_OWN_AIM


## He has brought it round onto another one: that is the one he means.
func _lock_follow_hand(delta: float) -> void:
	_lock_next_t = maxf(0.0, _lock_next_t - delta)
	if _lock_next_t > 0.0 or _hand_still > 0.1 or _lock_manual_offset.length() < 0.12:
		return
	_lock_next_t = 0.12 # looking for them all is not free
	var picked: Dictionary = _select_lock_candidate(lock_target)
	if not (picked.get("node") is Node3D):
		return
	var mid: Vector2 = aim_spot()
	var next: float = camera_camera.unproject_position(picked["point"]).distance_to(mid)
	if next < camera_camera.get_viewport().get_visible_rect().size.y * 0.08 and next < 0.5 * camera_camera.unproject_position(lock_point).distance_to(mid):
		_assign_lock_target(picked["node"] as Node3D, picked["point"])
		_lock_manual_offset = Vector2.ZERO
		_lock_next_t = 0.35


func clear_lock_on() -> void:
	lock_target = null
	locked_on = false
	lock_point = Vector3.ZERO
	_lock_yaw_vel = 0.0
	_lock_pitch_vel = 0.0
	_lock_los_lost_t = 0.0
	_lock_manual_offset = Vector2.ZERO
	_pending_scroll = Vector2.ZERO


func _exit_tree() -> void:
	clear_lock_on()


func _is_player_dead() -> bool:
	var p: Node = get_parent()
	if p == null:
		return true
	var dead_val: Variant = p.get("_dead")
	var menu_val: Variant = p.get("_menu_return_requested")
	return (dead_val is bool and dead_val) or (menu_val is bool and menu_val)


func _assign_lock_target(node: Node3D, point: Vector3) -> void:
	lock_target = node
	lock_point = point
	_lock_soft = point
	locked_on = true
	_lock_yaw_vel = 0.0
	_lock_pitch_vel = 0.0
	_lock_los_lost_t = 0.0


func _try_acquire_lock_target() -> bool:
	if _is_player_dead():
		return false
	var picked: Dictionary = _select_lock_candidate(null)
	var node_val: Variant = picked.get("node")
	if node_val is Node3D:
		_assign_lock_target(node_val as Node3D, picked.get("point", Vector3.ZERO))
		return true
	return false


## Public target-cycle helper (acquires if unlocked, otherwise switches to the
## next best valid candidate when one exists).
func cycle_lock_target() -> bool:
	if not _is_lock_active():
		return _try_acquire_lock_target()
	if _is_player_dead():
		return false
	var picked: Dictionary = _select_lock_candidate(lock_target)
	var node_val: Variant = picked.get("node")
	if node_val is Node3D:
		_assign_lock_target(node_val as Node3D, picked.get("point", Vector3.ZERO))
		return true
	return false


func _update_lock_state(delta: float) -> void:
	if lock_target == null and not locked_on:
		return
	if _is_player_dead():
		clear_lock_on()
		return
	if not _is_lock_active():
		clear_lock_on()
		return
	if not _is_valid_lock_target(lock_target):
		clear_lock_on()
		return
	var player_node: Node3D = get_parent() as Node3D
	if player_node == null or not player_node.is_inside_tree():
		clear_lock_on()
		return
	var lp: Vector3 = _lock_point_for(lock_target)
	var dist: float = player_node.global_position.distance_to(lp)
	if dist > LOCK_BREAK_RANGE:
		clear_lock_on()
		return
	lock_point = lp
	if _has_lock_line_of_sight(lock_target, lp):
		_lock_los_lost_t = 0.0
	else:
		_lock_los_lost_t += delta
		if _lock_los_lost_t >= LOCK_LOS_GRACE:
			clear_lock_on()


func _select_lock_candidate(exclude: Node3D) -> Dictionary:
	var result := {"node": null, "point": Vector3.ZERO}
	var player_body: Node = get_parent()
	if not (player_body is Node3D) or not is_inside_tree():
		return result
	var cam: Camera3D = camera_camera
	if cam == null or not cam.is_inside_tree():
		return result
	var vp_size: Vector2 = cam.get_viewport().get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1920.0, 1080.0)
	var center: Vector2 = vp_size * 0.5
	var vp_diag: float = maxf(vp_size.length(), 1.0)
	var best_score: float = INF
	var best_node: Node3D = null
	var best_point: Vector3 = Vector3.ZERO
	for candidate in _collect_lock_candidates():
		if candidate == exclude:
			continue
		if not _is_valid_lock_target(candidate):
			continue
		var n3: Node3D = candidate as Node3D
		var lp: Vector3 = _lock_point_for(n3)
		var dist: float = (player_body as Node3D).global_position.distance_to(lp)
		if dist > LOCK_MAX_RANGE:
			continue
		if not _has_lock_line_of_sight(n3, lp):
			continue
		var score: float = 0.0
		if cam.is_position_behind(lp) or not cam.is_position_in_frustum(lp):
			if exclude != null:
				continue
			# Out of the picture: only if there is nobody in it.
			score = 100.0 + cam.global_basis.z.angle_to(cam.global_position - lp) + dist * 0.02
		else:
			score = cam.unproject_position(lp).distance_to(center) / vp_diag + dist * 0.004
		if score < best_score:
			best_score = score
			best_node = n3
			best_point = lp
	if best_node != null:
		result["node"] = best_node
		result["point"] = best_point
	return result


func _collect_lock_candidates() -> Array:
	var out: Array = []
	if is_inside_tree():
		var player_body: Node = get_parent()
		_collect_lock_candidates_recursive(get_tree().root, out, player_body)
	return out


func _collect_lock_candidates_recursive(node: Node, out: Array, player_body: Node) -> void:
	if node == null or node == player_body:
		return
	if _looks_like_lock_candidate(node):
		out.append(node)
		return
	for child in node.get_children():
		_collect_lock_candidates_recursive(child, out, player_body)


func _looks_like_lock_candidate(node: Node) -> bool:
	if not (node is Node3D):
		return false
	if node is Player:
		return false
	var nname: String = String(node.name).to_lower()
	if nname.contains("core"):
		return false
	if node.has_method(&"is_alive") or node.has_method(&"get_lock_point"):
		return true
	if node.is_in_group(&"lock_on_targets") or node.is_in_group(&"enemies"):
		return true
	if node.has_method(&"hit") and node is CharacterBody3D and node.get("health") != null:
		return true
	return false


func _is_valid_lock_target(node: Object) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if not (node is Node3D):
		return false
	var n3: Node3D = node as Node3D
	if not n3.is_inside_tree():
		return false
	if not _looks_like_lock_candidate(n3):
		return false
	if n3.has_method(&"is_alive"):
		var alive_val: Variant = n3.call(&"is_alive")
		if alive_val is bool and not alive_val:
			return false
	var dead_val: Variant = n3.get("dead")
	if dead_val is bool and dead_val:
		return false
	var hp_val: Variant = n3.get("health")
	if (hp_val is int or hp_val is float) and float(hp_val) <= 0.0:
		return false
	if not n3.is_visible_in_tree():
		return false
	if n3.has_method(&"unseen") and n3.call(&"unseen"):
		return false
	return true


func _lock_point_for(node: Node3D) -> Vector3:
	if node == null or not is_instance_valid(node):
		return Vector3.ZERO
	if node.has_method(&"get_lock_point"):
		var p_val: Variant = node.call(&"get_lock_point")
		if p_val is Vector3:
			return p_val as Vector3
	return node.global_position + Vector3(0.0, _lock_local_height(node), 0.0)


func _lock_local_height(node: Node3D) -> float:
	for child in node.get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape != null:
			var cs: CollisionShape3D = child as CollisionShape3D
			var shape: Shape3D = cs.shape
			var h: float = 0.0
			if shape is CapsuleShape3D:
				h = (shape as CapsuleShape3D).height
			elif shape is CylinderShape3D:
				h = (shape as CylinderShape3D).height
			elif shape is BoxShape3D:
				h = (shape as BoxShape3D).size.y
			if h > 0.0:
				return cs.position.y + h * 0.16
	# Giant boss fallback without collision lookup.
	if node.has_method(&"is_alive") or String(node.name).to_lower().contains("giantrobot"):
		return 9.5
	return 1.3


func _has_lock_line_of_sight(target: Node3D, point: Vector3) -> bool:
	var player_body: Node = get_parent()
	if target.get(&"through") == true:
		return true
	if not (player_body is Node3D) or not player_body.is_inside_tree():
		return false
	var world: World3D = (player_body as Node3D).get_world_3d()
	if world == null:
		return false
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	if space == null:
		return false
	var from: Vector3 = (player_body as Node3D).global_position + Vector3(0.0, 1.5, 0.0)
	# Reuse cached query/exclude array (no per-frame query allocation while locked).
	_lock_los_exclude[0] = (player_body as CollisionObject3D).get_rid() if player_body is CollisionObject3D else RID()
	_lock_los_exclude[1] = (target as CollisionObject3D).get_rid() if target is CollisionObject3D else RID()
	_lock_los_ray.from = from
	_lock_los_ray.to = point
	_lock_los_ray.exclude = _lock_los_exclude
	var hit: Dictionary = space.intersect_ray(_lock_los_ray)
	if hit.is_empty():
		return true
	var collider: Variant = hit.get("collider")
	if collider == target:
		return true
	if collider is Node and target is Node:
		var cnode: Node = collider as Node
		if cnode.is_ancestor_of(target) or target.is_ancestor_of(cnode):
			return true
	return false

## At once, on that. Only for when he could not see it happen.
func turn_to(who: Node3D, at: Vector3) -> void:
	_assign_lock_target(who, at)
	_track_lock_camera(0.05, 0.001)
	_lock_yaw_vel = 0.0
	_lock_pitch_vel = 0.0


func _track_lock_camera(delta: float, late: float = LOCK_CAMERA_SMOOTH_TIME) -> void:
	if camera_camera == null or camera_base == null or camera_rot == null:
		return
	if not scripted and (lock_target == null or not is_instance_valid(lock_target)):
		return
	var cam_pos: Vector3 = camera_camera.global_position
	var to_target: Vector3 = (lock_point if scripted else _lock_soft) + Vector3.UP * 2.0 * _grand - cam_pos
	if to_target.length_squared() < 0.0001:
		return
	to_target = to_target.normalized()
	var owner_node: Node = get_parent()
	var root_basis: Basis = Basis.IDENTITY
	if owner_node is Node3D:
		root_basis = (owner_node as Node3D).global_transform.basis.orthonormalized()
	var d_local: Vector3 = (root_basis.inverse() * to_target).normalized()
	var f0: Vector3 = _cam_zero_forward
	var horiz: float = sqrt(d_local.x * d_local.x + d_local.z * d_local.z)
	var yaw_des: float = camera_base.rotation.y
	if horiz > 0.0001:
		if f0.z >= 0.0:
			yaw_des = atan2(d_local.x, d_local.z)
		else:
			yaw_des = atan2(-d_local.x, -d_local.z)
	# Solve camera pitch around the spring-arm's fixed local X rotation.
	var v: Vector3 = Basis(Vector3.UP, -yaw_des) * d_local
	var theta0: float = atan2(f0.y, f0.z)
	var theta_target: float = atan2(v.y, v.z)
	var pitch_des: float = wrapf(theta0 - theta_target, -PI, PI)
	# Nearly overhead, holding it dead centre would push him off the bottom of the
	# picture. It rides high in the view instead, and he stays in it.
	if not scripted:
		pitch_des += 0.34 * smoothstep(0.62, 1.15, -pitch_des)
		pitch_des = lerpf(pitch_des, maxf(pitch_des, -0.32), _loom)
	pitch_des = clampf(pitch_des, CAMERA_X_ROT_MIN, CAMERA_X_ROT_MAX)

	# Optional small manual offset while locked (scroll/arrow/mouse), decays
	# back to exact centering. Positive x = look right, positive y = look down.
	yaw_des = wrapf(yaw_des - _lock_manual_offset.x, -PI, PI)
	pitch_des = clampf(pitch_des + _lock_manual_offset.y, CAMERA_X_ROT_MIN, CAMERA_X_ROT_MAX)

	var yaw_res: Vector2 = _damp_angle(camera_base.rotation.y, yaw_des, _lock_yaw_vel, late, delta)
	camera_base.rotation.y = yaw_res.x
	_lock_yaw_vel = yaw_res.y
	camera_base.orthonormalize()
	var pitch_res: Vector2 = _damp(camera_rot.rotation.x, pitch_des, _lock_pitch_vel, late, delta)
	camera_rot.rotation.x = clampf(pitch_res.x, CAMERA_X_ROT_MIN, CAMERA_X_ROT_MAX)
	_lock_pitch_vel = pitch_res.y


func _damp(current: float, target: float, vel: float, smooth_time: float, delta: float) -> Vector2:
	var st: float = maxf(0.0001, smooth_time)
	var omega: float = 2.0 / st
	var x: float = omega * delta
	var exp_factor: float = 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change: float = current - target
	var temp: float = (vel + omega * change) * delta
	var new_vel: float = (vel - omega * temp) * exp_factor
	var new_val: float = target + (change + temp) * exp_factor
	return Vector2(new_val, new_vel)


func _damp_angle(current: float, target: float, vel: float, smooth_time: float, delta: float) -> Vector2:
	var diff: float = angle_difference(current, target)
	var res: Vector2 = _damp(0.0, diff, vel, smooth_time, delta)
	return Vector2(wrapf(current + res.x, -PI, PI), res.y)


func _update_camera_feel(delta: float) -> void:
	var target_bob: float = 0.0
	var sprint_target: float = 0.0
	var p: Node = get_parent()
	if p != null and p is CharacterBody3D:
		var body := p as CharacterBody3D
		var horizontal_speed: float = Vector2(body.velocity.x, body.velocity.z).length()
		var dead: bool = bool(body.get("_dead"))
		if body.is_on_floor() and not dead and horizontal_speed > 1.2:
			var amp: float = clampf(horizontal_speed / SPRINT_FOV_REF_SPEED, 0.0, 1.0)
			if aiming:
				amp *= 0.45
			_bob_phase += delta * CAMERA_BOB_SPEED * clampf(horizontal_speed / SPRINT_FOV_REF_SPEED, 0.35, 1.2)
			target_bob = sin(_bob_phase * 2.0) * CAMERA_BOB_HEIGHT * amp
		if body.is_on_floor() and not dead and horizontal_speed > SPRINT_FOV_MIN_SPEED:
			sprint_target = SPRINT_FOV_KICK * clampf((horizontal_speed - SPRINT_FOV_MIN_SPEED) / maxf(SPRINT_FOV_REF_SPEED - SPRINT_FOV_MIN_SPEED, 0.1), 0.0, 1.0)
			if aiming:
				sprint_target *= 0.3
	_follow(p as CharacterBody3D, delta)
	target_bob *= Comfort.shake
	_bob_offset = lerpf(_bob_offset, target_bob, 1.0 - exp(-14.0 * delta))
	_land_dip = lerpf(_land_dip, 0.0, 1.0 - exp(-8.5 * delta))
	_charge_dip = lerpf(_charge_dip, _charge_dip_target, 1.0 - exp(-11.0 * delta))
	if camera_rot != null:
		# Looking steeply up swings the arm down through the street; the rig rises to meet it.
		camera_rot.position.y = _bob_offset - _land_dip - _charge_dip + 1.0 * smoothstep(0.40, 1.10, -camera_rot.rotation.x) + 0.12 * nova_pull - 0.12 * glide_pull
		# Let the existing aim animation supply its share of the shoulder offset.
		var shoulder_x := minf(-0.95 - camera_camera.get_parent_node_3d().position.x, 0.0) if locked_on else 0.0
		if shoulder_x < -0.01:
			shoulder_x = _roomy_shoulder(shoulder_x)
		var offset := lerpf(camera_rot.position.x, shoulder_x, 1.0 - exp(-12.0 * delta))
		if absf(offset) > 0.01:
			offset = signf(offset) * minf(absf(offset), _room_beside(signf(offset), absf(offset)))
		# Close in, that far to the side he is out of the picture.
		if locked_on:
			_arm_out = lerpf(_arm_out, _arm, 1.0 - exp(-10.0 * delta))
			offset = signf(offset) * minf(absf(offset), maxf(0.24, _arm_out * 0.6))
		camera_rot.position.x = offset
		var late: Vector3 = camera_base.global_basis.inverse() * _lag
		camera_rot.position.z = late.z
		camera_rot.position.y += late.y
		# Pushed right up behind him, it looks over his head and not into it.
		_over = lerpf(_over, 0.42 * smoothstep(1.5, 0.6, _arm), 1.0 - exp(-7.0 * delta))
		camera_rot.position.y += _over
		_keep_out(p as CollisionObject3D, delta)
		_keep_him_in(p as Node3D, delta)
	_grand = lerpf(_grand, grand, 1.0 - exp(-2.5 * delta))
	_loom = lerpf(_loom, looming, 1.0 - exp(-4.0 * delta))
	_fov_kick = lerpf(_fov_kick, 0.0, 1.0 - exp(-13.0 * delta))
	_sprint_fov = lerpf(_sprint_fov, sprint_target, 1.0 - exp(-5.5 * delta))
	if camera_camera != null:
		camera_camera.fov = _base_fov + _fov_kick + _sprint_fov + 5.0 * nova_pull + 7.0 * glide_pull + 17.0 * _grand + 17.0 * _loom * (1.0 - _grand)

const ARM: float = 2.4 ## how far behind him the view is, when there is room
const BALL: float = 0.18 ## how near anything solid may come to it
var _arm: float = ARM
var _over: float = 0.0
var _ball := PhysicsShapeQueryParameters3D.new()


## Out of the walls, and never on the far side of one. Something in the way
## brings it in quickly; when that has gone it drifts back out.
func _keep_out(him: CollisionObject3D, delta: float) -> void:
	var arm: SpringArm3D = camera_camera.get_parent() as SpringArm3D
	if arm == null or him == null or not him.is_inside_tree():
		return
	if _ball.shape == null:
		var s := SphereShape3D.new()
		s.radius = BALL
		_ball.shape = s
		_ball.collision_mask = 1
		_ball.exclude = [him.get_rid()]
	var head: Vector3 = him.global_position + Vector3.UP * 1.5
	var k: float = _clear(head, camera_rot.global_position)
	if k < 0.999:
		camera_rot.global_position = head.lerp(camera_rot.global_position, k)
	var from: Vector3 = camera_rot.global_position
	var room: float = maxf(0.25, ARM * _clear(from, from + arm.global_basis.z.normalized() * ARM))
	if room < _arm: # a wall coming up is kept to; a post going by is not a cut
		_arm = maxf(room, _arm - maxf(15.0 * delta, (_arm - room) * (1.0 - exp(-26.0 * delta))))
	else:
		_arm = lerpf(_arm, room, 1.0 - exp(-4.5 * delta))
	arm.spring_length = _arm


## How much of the way from one to the other is free.
func _clear(from: Vector3, to: Vector3) -> float:
	_ball.transform = Transform3D(Basis.IDENTITY, from)
	_ball.motion = to - from
	return camera_base.get_world_3d().direct_space_state.cast_motion(_ball)[0]


const ELBOW: float = 0.32 ## the view needs this much beside it, or the arm is in the wall from the start
var _shoulder: float = -0.95


## How far out the view can go on that side before it is too near a wall.
func _room_beside(side: float, far: float) -> float:
	var origin := camera_base.global_position
	_shoulder_ray.from = origin
	_shoulder_ray.to = origin + camera_base.global_basis.x.normalized() * side * (far + ELBOW)
	var wall := camera_base.get_world_3d().direct_space_state.intersect_ray(_shoulder_ray)
	return far if wall.is_empty() else maxf(0.0, origin.distance_to(wall.position) - ELBOW)


## Over his right shoulder, unless there is a wall there or behind it. Then nearer in, or over the other one.
func _roomy_shoulder(want: float) -> float:
	var arm: SpringArm3D = camera_camera.get_parent() as SpringArm3D
	if arm == null:
		return want
	var back: Vector3 = arm.global_basis.z.normalized()
	var beside: Vector3 = camera_base.global_basis.x.normalized()
	var best: float = want
	var most: float = -INF
	for x: float in [want, want * 0.5, 0.0, want * -0.5, -want]:
		if absf(x) > 0.01 and _room_beside(signf(x), absf(x)) < absf(x) - 0.01:
			continue
		var from: Vector3 = camera_rot.global_position + beside * (x - camera_rot.position.x)
		_shoulder_ray.from = from
		_shoulder_ray.to = from + back * (ARM + 0.2)
		var hit := camera_base.get_world_3d().direct_space_state.intersect_ray(_shoulder_ray)
		var room: float = ARM if hit.is_empty() else from.distance_to(hit.position)
		# The usual side is worth a little, and so is staying where it is.
		var score: float = room - 0.45 * absf(x - want) - (0.0 if is_equal_approx(x, _shoulder) else 0.3)
		# With a wall behind him the view is close, and that far to the side he would be out of it.
		score -= maxf(0.0, absf(x) - room * 0.6) * 2.5
		if x == 0.0:
			score -= 0.5 # straight behind, he is in the way
		if score > most:
			most = score
			best = x
	_shoulder = best
	return best


## Behind him when he goes, past him when he stops. Along the view and up and
## down only: sideways it would move what the reticle is on.
func _follow(body: CharacterBody3D, delta: float) -> void:
	var v: Vector3 = body.velocity if body != null and not scripted else Vector3.ZERO
	v = v.limit_length(14.0)
	v.y *= 0.6
	_lag_vel = _lag_vel.lerp(v, 1.0 - exp(-6.0 * delta))
	var want: Vector3 = ((_lag_vel - v) * 0.045).limit_length(LAG_MAX) * Comfort.shake * (0.35 if aiming or locked_on else 1.0)
	_lag = _lag.lerp(want, 1.0 - exp(-14.0 * delta))


## Looking up at something tall from close by, he would sink under the bottom
## edge. The camera nods down by just that much; what he aims at rides higher.
func _keep_him_in(him: Node3D, delta: float) -> void:
	var nod: float = 0.0
	if locked_on and not scripted and him != null:
		var at: Vector3 = camera_camera.global_transform.affine_inverse() * (him.global_position + Vector3.UP * 1.05)
		if at.z < -0.05:
			var under: float = atan2(-at.y, -at.z) - camera_camera.nod
			nod = -clampf(under - deg_to_rad(camera_camera.fov) * 0.5 * 0.86, 0.0, 0.7)
	camera_camera.nod = lerpf(camera_camera.nod, nod, 1.0 - exp(-12.0 * delta))


## Called on landing/jump feedback (player.gd).
func add_landing_dip(amount: float) -> void:
	_land_dip = clampf(_land_dip + amount, -0.1, 0.42)


## Subtle crouch/brace camera dip while charging a high jump (player.gd).
func set_charge_dip(amount: float) -> void:
	_charge_dip_target = clampf(amount, 0.0, 0.1)


## Subtle FOV punch on firing / taking damage (negative widens).
func add_fov_kick(amount: float) -> void:
	_fov_kick = clampf(_fov_kick + amount, -4.5, 2.0)


func _input(input_event: InputEvent) -> void:
	if input_event is InputEventMouseMotion:
		var camera_speed_this_frame = CAMERA_MOUSE_ROTATION_SPEED
		if aiming:
			camera_speed_this_frame *= 0.75
		var mouse_look: Vector2 = _asked(input_event.screen_relative * camera_speed_this_frame)
		if locked_on and _is_lock_active():
			_mouse_look += mouse_look
		else:
			rotate_camera(mouse_look)
	elif input_event is InputEventMouseButton:
		if input_event.button_index in [
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
			MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT,
		]:
			var bit: int = 1 << input_event.button_index
			if input_event.pressed:
				_wheel_pressed_mask |= bit
			elif _wheel_pressed_mask & bit:
				# Release paired with the press we already handled.
				_wheel_pressed_mask &= ~bit
				return
			# High-resolution touchpads send many events with a small factor.
			# Mapping: positive move.x = look right, negative move.y = look up
			# (positive camera_rot.rotation.x looks down in this camera rig).
			var factor: float = clampf(input_event.factor, 0.2, 3.0) if input_event.factor > 0.0 else 1.0
			match input_event.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					_pending_scroll += Vector2(0.0, -0.12 * factor)
				MOUSE_BUTTON_WHEEL_DOWN:
					_pending_scroll += Vector2(0.0, 0.12 * factor)
				MOUSE_BUTTON_WHEEL_LEFT:
					_pending_scroll += Vector2(-0.12 * factor, 0.0)
				MOUSE_BUTTON_WHEEL_RIGHT:
					_pending_scroll += Vector2(0.12 * factor, 0.0)
	elif input_event is InputEventPanGesture:
		# Two-finger pan delta follows swipe direction: swiping up (negative y)
		# looks up, swiping right (positive x) looks right.
		_pending_scroll += Vector2(input_event.delta.x, input_event.delta.y) * 0.2
	elif input_event is InputEventScreenDrag:
		_pending_scroll += Vector2(input_event.relative.x, input_event.relative.y) * 0.15


## As fast as they asked for, and up is whichever way they like it.
func _asked(move: Vector2) -> Vector2:
	return Vector2(move.x, -move.y if Comfort.invert_y else move.y) * Comfort.look


func rotate_camera(move: Vector2) -> void:
	camera_base.rotate_y(-move.x)
	# After relative transforms, camera needs to be renormalized.
	camera_base.orthonormalize()
	camera_rot.rotation.x = clampf(camera_rot.rotation.x + move.y, CAMERA_X_ROT_MIN, CAMERA_X_ROT_MAX)


func get_aim_rotation() -> float:
	var camera_x_rot: float = clampf(camera_rot.rotation.x, CAMERA_X_ROT_MIN, CAMERA_X_ROT_MAX)
	# Change aim according to camera rotation.
	if camera_x_rot >= 0.0: # Aim up.
		return -camera_x_rot / CAMERA_X_ROT_MAX
	else: # Aim down.
		return camera_x_rot / CAMERA_X_ROT_MIN


func get_camera_base_quaternion() -> Quaternion:
	return camera_base.global_transform.basis.get_rotation_quaternion()


func get_camera_rotation_basis() -> Basis:
	return camera_rot.global_transform.basis


@rpc("call_local")
func jump() -> void:
	jumping = true
	# Optimistically treat the press as held until a release sync arrives, so
	# a press RPC that beats the first `jump_held` sync never degrades a hold
	# into a tap jump (a real quick release still resolves as a normal tap).
	jump_held = true
