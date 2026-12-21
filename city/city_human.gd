extends Node3D
## Procedural articulated downtown pedestrian for the quarantined city block.
##
## Purely ambient: plain Node3D (no physics body, no enemy/lock-on groups, no
## hit()/health) so player lock-on and robot combat ignore them. Before the
## boss shows up they stroll looping waypoint routes around the plaza, road
## and data-center forecourt with a procedural walk cycle (limb swing, body
## bob, sway, short pauses). When CityWorld.notify_boss_arrived() calls
## panic(), they spin around and sprint for the open quarantine checkpoint
## gate with a frantic flailing run, leave the block, then shrink/sink away
## and free themselves.

const Visuals = preload("res://city/city_visuals.gd")

const STATE_WALK: int = 0
const STATE_FLEE: int = 1
const STATE_GONE: int = 2

const SKIN_TONES: Array[Color] = [
	Color(0.96, 0.82, 0.72), Color(0.87, 0.69, 0.55), Color(0.7, 0.5, 0.36),
	Color(0.48, 0.33, 0.23), Color(0.99, 0.87, 0.78), Color(0.78, 0.6, 0.46),
]
const HAIR_TONES: Array[Color] = [
	Color(0.08, 0.06, 0.05), Color(0.24, 0.15, 0.08), Color(0.44, 0.3, 0.15),
	Color(0.64, 0.54, 0.4), Color(0.58, 0.22, 0.1), Color(0.74, 0.74, 0.74),
	Color(0.12, 0.1, 0.14),
]
const TOP_TONES: Array[Color] = [
	Color(0.82, 0.22, 0.22), Color(0.16, 0.36, 0.68), Color(0.92, 0.8, 0.28),
	Color(0.2, 0.55, 0.36), Color(0.86, 0.86, 0.84), Color(0.52, 0.3, 0.68),
	Color(0.9, 0.48, 0.2), Color(0.22, 0.24, 0.28), Color(0.45, 0.62, 0.78),
	Color(0.75, 0.45, 0.55), Color(0.1, 0.42, 0.46), Color(0.62, 0.56, 0.44),
]
const BOTTOM_TONES: Array[Color] = [
	Color(0.12, 0.14, 0.2), Color(0.2, 0.24, 0.32), Color(0.36, 0.32, 0.28),
	Color(0.5, 0.47, 0.42), Color(0.1, 0.1, 0.11), Color(0.25, 0.33, 0.45),
	Color(0.38, 0.42, 0.48),
]
const SHOE_TONES: Array[Color] = [
	Color(0.06, 0.06, 0.07), Color(0.22, 0.15, 0.1), Color(0.82, 0.82, 0.8),
	Color(0.55, 0.16, 0.14), Color(0.18, 0.26, 0.42),
]

# --- Identity / route state ------------------------------------------------
var human_index: int = 0
var route: PackedVector2Array = PackedVector2Array()
var route_index: int = 0
var walk_speed: float = 1.3
var state: int = STATE_WALK
var fleeing: bool = false
var escaped: bool = false
var world_origin: Vector3 = Vector3.ZERO

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _phase: float = 0.0
var _pause_t: float = 0.0
var _yaw: float = 0.0
var _bob_t: float = 0.0
var _step_sign: float = 1.0

# --- Flee state ------------------------------------------------------------
var _flee_points: PackedVector2Array = PackedVector2Array()
var _flee_index: int = 0
var _flee_speed: float = 5.8
var _flee_omega: float = 16.5
var _escaped_t: float = -1.0
var _arm_flail_phase: float = 0.0

# --- Skeleton nodes (all under this Node3D; origin = feet on the ground) ----
var _rig: Node3D = null
var _body_pivot: Node3D = null
var _torso_pivot: Node3D = null
var _head_pivot: Node3D = null
var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _fore_l: Node3D = null
var _fore_r: Node3D = null
var _shin_l: Node3D = null
var _shin_r: Node3D = null
var _panic_style: int = 0
var _height_scale: float = 1.0


## Builds the procedural body + assigns the pedestrian's loop route.
## `p_route` is a closed polyline in city-local XZ metres; this node is
## parented under CityWorld, so `p_route` points map straight to local X/Z.
func build(p_index: int, p_route: PackedVector2Array, p_speed: float, p_start_route_index: int, p_lateral_offset: float = 0.0) -> void:
	human_index = p_index
	route = p_route
	route_index = p_start_route_index % maxi(route.size(), 1)
	walk_speed = maxf(p_speed, 0.4)
	state = STATE_WALK
	fleeing = false
	escaped = false
	_rng.seed = 5011 + p_index * 7919
	_phase = _rng.randf_range(0.0, TAU)
	_pause_t = 0.0  # all pedestrians start strolling right away
	_bob_t = 0.0
	_step_sign = 1.0
	_height_scale = _rng.randf_range(0.93, 1.07)
	_arm_flail_phase = _rng.randf_range(0.0, TAU)
	_build_body()
	if route.size() > 0:
		var start: Vector2 = route[route_index]
		_apply_lateral(start, p_lateral_offset)
		# Face the next waypoint initially.
		var next_pt: Vector2 = route[(route_index + 1) % route.size()]
		var d: Vector2 = next_pt - start
		_yaw = atan2(d.x, d.y) if d.length_squared() > 0.0001 else 0.0
		rotation.y = _yaw
	position.y = 0.02
	set_process(true)


var _lateral: float = 0.0

func _apply_lateral(pt: Vector2, _unused: float = 0.0) -> void:
	position.x = pt.x
	position.z = pt.y


# ---------------------------------------------------------------------------
# Body construction (shared primitive meshes + cached materials)
# ---------------------------------------------------------------------------
func _make_part(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, pos: Vector3, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_body() -> void:
	var skin: Color = SKIN_TONES[_rng.randi() % SKIN_TONES.size()]
	var hair_col: Color = HAIR_TONES[_rng.randi() % HAIR_TONES.size()]
	var top_col: Color = TOP_TONES[_rng.randi() % TOP_TONES.size()]
	var bottom_col: Color = BOTTOM_TONES[_rng.randi() % BOTTOM_TONES.size()]
	var shoe_col: Color = SHOE_TONES[_rng.randi() % SHOE_TONES.size()]
	# Keep trousers/jackets from matching exactly for silhouette variety.
	if top_col.is_equal_approx(bottom_col):
		bottom_col = BOTTOM_TONES[(_rng.randi() + 1) % BOTTOM_TONES.size()]
	var skin_mat: Material = Visuals.col(skin, 0.0, 0.72)
	var hair_mat: Material = Visuals.col(hair_col, 0.0, 0.82)
	var top_mat: Material = Visuals.col(top_col, 0.0, 0.86)
	var bottom_mat: Material = Visuals.col(bottom_col, 0.0, 0.9)
	var shoe_mat: Material = Visuals.col(shoe_col, 0.05, 0.7)

	_rig = Node3D.new()
	_rig.name = "Rig"
	_rig.scale = Vector3(_height_scale, _height_scale, _height_scale)
	add_child(_rig)

	# Hips pivot sits at ~0.95 m above the ground; bob animates its Y.
	_body_pivot = Node3D.new()
	_body_pivot.name = "Body"
	_body_pivot.position = Vector3(0.0, 0.95, 0.0)
	_rig.add_child(_body_pivot)

	# Torso + pelvis.
	var torso_pivot := Node3D.new()
	torso_pivot.name = "Torso"
	_body_pivot.add_child(torso_pivot)
	_torso_pivot = torso_pivot
	var style: int = human_index % 4  # 0 tee, 1 jacket, 2 long coat, 3 hoodie/backpack
	var torso_radius: float = 0.185 if style != 1 else 0.2
	var torso_cap := CapsuleMesh.new()
	torso_cap.radius = torso_radius
	torso_cap.height = 0.64
	torso_cap.radial_segments = 12
	torso_cap.rings = 4
	var torso: MeshInstance3D = _make_part(torso_pivot, "TorsoMesh", torso_cap, top_mat, Vector3(0.0, 0.33, 0.0))
	torso.scale = Vector3(1.04, 1.0, 0.72)
	var pe_cap := CapsuleMesh.new()
	pe_cap.radius = 0.15
	pe_cap.height = 0.26
	pe_cap.radial_segments = 10
	pe_cap.rings = 3
	var pelvis: MeshInstance3D = _make_part(torso_pivot, "Pelvis", pe_cap, bottom_mat, Vector3(0.0, 0.02, 0.0))
	pelvis.scale = Vector3(1.12, 0.8, 0.78)

	# Style extras: coat skirt, skirt, backpack, hood.
	if style == 2:
		var coat_mesh := CylinderMesh.new()
		coat_mesh.top_radius = 0.205
		coat_mesh.bottom_radius = 0.27
		coat_mesh.height = 0.46
		coat_mesh.radial_segments = 12
		coat_mesh.rings = 1
		var coat: MeshInstance3D = _make_part(_body_pivot, "CoatSkirt", coat_mesh, top_mat, Vector3(0.0, -0.05, 0.0))
		coat.scale = Vector3(1.0, 1.0, 0.74)
	elif style == 0 and human_index % 3 == 0:
		var skirt_mesh := CylinderMesh.new()
		skirt_mesh.top_radius = 0.165
		skirt_mesh.bottom_radius = 0.27
		skirt_mesh.height = 0.36
		skirt_mesh.radial_segments = 12
		skirt_mesh.rings = 1
		var skirt: MeshInstance3D = _make_part(_body_pivot, "Skirt", skirt_mesh, bottom_mat, Vector3(0.0, -0.07, 0.0))
		skirt.scale = Vector3(1.0, 1.0, 0.8)
	if style == 3:
		var pack_mat: Material = Visuals.col(Color(0.16, 0.17, 0.2) if human_index % 2 == 0 else Color(0.42, 0.26, 0.16), 0.05, 0.8)
		var pack_mesh := BoxMesh.new()
		pack_mesh.size = Vector3(0.28, 0.34, 0.16)
		_make_part(torso_pivot, "Backpack", pack_mesh, pack_mat, Vector3(0.0, 0.36, -0.2), false)

	# Head + hair (+ hats on some).
	_head_pivot = Node3D.new()
	_head_pivot.name = "HeadPivot"
	_head_pivot.position = Vector3(0.0, 0.66, 0.0)
	torso_pivot.add_child(_head_pivot)
	var neck_mesh := CylinderMesh.new()
	neck_mesh.top_radius = 0.055
	neck_mesh.bottom_radius = 0.065
	neck_mesh.height = 0.1
	neck_mesh.radial_segments = 8
	neck_mesh.rings = 1
	_make_part(_head_pivot, "Neck", neck_mesh, skin_mat, Vector3(0.0, 0.02, 0.0), false)
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.135
	head_mesh.height = 0.29
	head_mesh.radial_segments = 14
	head_mesh.rings = 7
	var head: MeshInstance3D = _make_part(_head_pivot, "Head", head_mesh, skin_mat, Vector3(0.0, 0.2, 0.01))
	head.scale = Vector3(0.94, 1.04, 1.0)
	var hair_mesh := SphereMesh.new()
	hair_mesh.radius = 0.143
	hair_mesh.height = 0.245
	hair_mesh.radial_segments = 12
	hair_mesh.rings = 5
	hair_mesh.is_hemisphere = true
	var hair: MeshInstance3D = _make_part(_head_pivot, "Hair", hair_mesh, hair_mat, Vector3(0.0, 0.255, -0.015), false)
	hair.scale = Vector3(1.0, 1.05, 1.02)
	if human_index % 5 == 1:
		# Bun / ponytail knob at the back.
		var bun_mesh := SphereMesh.new()
		bun_mesh.radius = 0.07
		bun_mesh.height = 0.14
		bun_mesh.radial_segments = 8
		bun_mesh.rings = 4
		_make_part(_head_pivot, "HairBun", bun_mesh, hair_mat, Vector3(0.0, 0.27, -0.14), false)
	elif human_index % 5 == 3:
		# Cap: brim + crown.
		var cap_mat: Material = Visuals.col(TOP_TONES[(human_index * 3) % TOP_TONES.size()].darkened(0.1), 0.0, 0.8)
		var crown_mesh := CylinderMesh.new()
		crown_mesh.top_radius = 0.135
		crown_mesh.bottom_radius = 0.145
		crown_mesh.height = 0.11
		crown_mesh.radial_segments = 12
		crown_mesh.rings = 1
		_make_part(_head_pivot, "CapCrown", crown_mesh, cap_mat, Vector3(0.0, 0.3, 0.0), false)
		var brim_mesh := BoxMesh.new()
		brim_mesh.size = Vector3(0.2, 0.025, 0.17)
		_make_part(_head_pivot, "CapBrim", brim_mesh, cap_mat, Vector3(0.0, 0.27, 0.17), false)

	# Face: eyes + brows so heads read as people, not pins.
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.018
	eye_mesh.height = 0.036
	eye_mesh.radial_segments = 6
	eye_mesh.rings = 3
	var eye_mat: Material = Visuals.col(Color(0.06, 0.05, 0.05), 0.0, 0.3)
	for ex in [-0.047, 0.047]:
		_make_part(_head_pivot, "Eye", eye_mesh, eye_mat, Vector3(ex, 0.215, 0.122), false)
	var brow_mesh := BoxMesh.new()
	brow_mesh.size = Vector3(0.045, 0.012, 0.012)
	for ex in [-0.047, 0.047]:
		_make_part(_head_pivot, "Brow", brow_mesh, hair_mat, Vector3(ex, 0.252, 0.124), false)
	var nose_mesh := BoxMesh.new()
	nose_mesh.size = Vector3(0.026, 0.045, 0.03)
	_make_part(_head_pivot, "Nose", nose_mesh, skin_mat, Vector3(0.0, 0.185, 0.135), false)

	# Arms: shoulder -> upper arm -> elbow -> forearm + hand.
	var upper_mesh := CapsuleMesh.new()
	upper_mesh.radius = 0.06
	upper_mesh.height = 0.34
	upper_mesh.radial_segments = 8
	upper_mesh.rings = 2
	var fore_mesh := CapsuleMesh.new()
	fore_mesh.radius = 0.052
	fore_mesh.height = 0.32
	fore_mesh.radial_segments = 8
	fore_mesh.rings = 2
	var hand_mesh := SphereMesh.new()
	hand_mesh.radius = 0.055
	hand_mesh.height = 0.11
	hand_mesh.radial_segments = 8
	hand_mesh.rings = 4
	var fore_mat: Material = skin_mat if style == 0 else top_mat
	_arm_l = Node3D.new()
	_arm_l.name = "ArmL"
	_arm_l.position = Vector3(-0.235, 0.53, 0.0)
	torso_pivot.add_child(_arm_l)
	_make_part(_arm_l, "UpperL", upper_mesh, top_mat, Vector3(0.0, -0.15, 0.0), false)
	_fore_l = Node3D.new()
	_fore_l.position = Vector3(0.0, -0.3, 0.0)
	_arm_l.add_child(_fore_l)
	_make_part(_fore_l, "ForeL", fore_mesh, fore_mat, Vector3(0.0, -0.13, 0.0), false)
	_make_part(_fore_l, "HandL", hand_mesh, skin_mat, Vector3(0.0, -0.29, 0.0), false)
	_arm_r = Node3D.new()
	_arm_r.name = "ArmR"
	_arm_r.position = Vector3(0.235, 0.53, 0.0)
	torso_pivot.add_child(_arm_r)
	_make_part(_arm_r, "UpperR", upper_mesh, top_mat, Vector3(0.0, -0.15, 0.0), false)
	_fore_r = Node3D.new()
	_fore_r.position = Vector3(0.0, -0.3, 0.0)
	_arm_r.add_child(_fore_r)
	_make_part(_fore_r, "ForeR", fore_mesh, fore_mat, Vector3(0.0, -0.13, 0.0), false)
	_make_part(_fore_r, "HandR", hand_mesh, skin_mat, Vector3(0.0, -0.29, 0.0), false)
	_arm_l.rotation.z = -0.1
	_arm_r.rotation.z = 0.1
	# Shoulders: rounded caps so the arms join the torso.
	var sh_mesh := SphereMesh.new()
	sh_mesh.radius = 0.072
	sh_mesh.height = 0.144
	sh_mesh.radial_segments = 8
	sh_mesh.rings = 4
	_make_part(torso_pivot, "ShoulderL", sh_mesh, top_mat, Vector3(-0.22, 0.53, 0.0), false)
	_make_part(torso_pivot, "ShoulderR", sh_mesh, top_mat, Vector3(0.22, 0.53, 0.0), false)

	# Legs: hip -> thigh -> knee -> shin + shoe.
	var thigh_mesh := CapsuleMesh.new()
	thigh_mesh.radius = 0.088
	thigh_mesh.height = 0.5
	thigh_mesh.radial_segments = 8
	thigh_mesh.rings = 2
	var shin_mesh := CapsuleMesh.new()
	shin_mesh.radius = 0.07
	shin_mesh.height = 0.48
	shin_mesh.radial_segments = 8
	shin_mesh.rings = 2
	var shoe_mesh := BoxMesh.new()
	shoe_mesh.size = Vector3(0.13, 0.08, 0.26)
	_leg_l = Node3D.new()
	_leg_l.name = "LegL"
	_leg_l.position = Vector3(-0.095, 0.0, 0.0)
	_body_pivot.add_child(_leg_l)
	_make_part(_leg_l, "ThighL", thigh_mesh, bottom_mat, Vector3(0.0, -0.22, 0.0))
	_shin_l = Node3D.new()
	_shin_l.position = Vector3(0.0, -0.45, 0.0)
	_leg_l.add_child(_shin_l)
	_make_part(_shin_l, "ShinL", shin_mesh, bottom_mat, Vector3(0.0, -0.2, 0.0))
	_make_part(_shin_l, "ShoeL", shoe_mesh, shoe_mat, Vector3(0.0, -0.45, 0.06), false)
	_leg_r = Node3D.new()
	_leg_r.name = "LegR"
	_leg_r.position = Vector3(0.095, 0.0, 0.0)
	_body_pivot.add_child(_leg_r)
	_make_part(_leg_r, "ThighR", thigh_mesh, bottom_mat, Vector3(0.0, -0.22, 0.0))
	_shin_r = Node3D.new()
	_shin_r.position = Vector3(0.0, -0.45, 0.0)
	_leg_r.add_child(_shin_r)
	_make_part(_shin_r, "ShinR", shin_mesh, bottom_mat, Vector3(0.0, -0.2, 0.0))
	_make_part(_shin_r, "ShoeR", shoe_mesh, shoe_mat, Vector3(0.0, -0.45, 0.06), false)
	_panic_style = human_index % 3


## Two-bone limb pose. Hip/shoulder: negative x = forward. Knee: positive =
## shin folds back. Elbow: negative = forearm forward.
func _pose_legs(p: float, hip_amp: float, knee_base: float, knee_amp: float, lean: float) -> void:
	for i in 2:
		var ph: float = p + PI * float(i)
		var hip: float = -hip_amp * sin(ph) - lean
		var knee: float = knee_base + knee_amp * pow(maxf(0.0, cos(ph)), 1.4)
		# Slight extra bend on the planted leg to absorb the landing.
		knee += 0.12 * knee_amp * maxf(0.0, -sin(ph + 0.6))
		var leg: Node3D = _leg_l if i == 0 else _leg_r
		var shin: Node3D = _shin_l if i == 0 else _shin_r
		leg.rotation.x = hip
		shin.rotation.x = knee


func _pose_arms(p: float, sh_amp: float, elbow: float, elbow_amp: float) -> void:
	_arm_l.rotation.x = sh_amp * sin(p)
	_arm_r.rotation.x = -sh_amp * sin(p)
	_fore_l.rotation.x = -elbow - elbow_amp * maxf(0.0, -sin(p))
	_fore_r.rotation.x = -elbow - elbow_amp * maxf(0.0, sin(p))


# ---------------------------------------------------------------------------
# Public queries
# ---------------------------------------------------------------------------
func is_walking() -> bool:
	return state == STATE_WALK


func is_fleeing() -> bool:
	return state == STATE_FLEE and not escaped


func has_escaped() -> bool:
	return escaped


func get_state() -> int:
	return state


func get_human_index() -> int:
	return human_index


func get_flee_speed() -> float:
	return _flee_speed


func get_flee_points() -> PackedVector2Array:
	return _flee_points


# ---------------------------------------------------------------------------
# Panic / flee plan
# ---------------------------------------------------------------------------
## Called by CityWorld.notify_boss_arrived(): flee away from the arena toward
## the open checkpoint gate and out onto the south street.
func panic(p_world_origin: Vector3, p_lane_bias: float = 0.0) -> void:
	if state == STATE_GONE or fleeing:
		return
	fleeing = true
	state = STATE_FLEE
	_pause_t = 0.0
	_escaped_t = -1.0
	var local_pos := Vector2(global_position.x - p_world_origin.x, global_position.z - p_world_origin.z)
	_flee_speed = _rng.randf_range(5.1, 6.9)
	_flee_omega = _rng.randf_range(15.2, 18.6)
	_arm_flail_phase = _rng.randf_range(0.0, TAU)
	_flee_points = _plan_flee(local_pos, p_lane_bias)
	_flee_index = 0
	_phase = _rng.randf_range(0.0, TAU)


func _plan_flee(p: Vector2, bias: float) -> PackedVector2Array:
	var pts: Array[Vector2] = []
	if p.y > 15.5:
		# Already on the south plaza: straight for the checkpoint gate.
		pts.append(Vector2(clampf(bias * 1.6, -2.8, 2.8), 42.0))
		pts.append(Vector2(bias * 2.4 + (2.4 if bias >= 0.0 else -2.4), 50.6))
	else:
		# Road / forecourt / flanks / north lane: swing around to the plaza's
		# north edge first, then stream out through the gate.
		var side: float = 1.0 if p.x >= 0.0 else -1.0
		pts.append(Vector2(side * 8.5 + bias * 0.4, 19.6))
		pts.append(Vector2(clampf(bias * 1.4, -2.6, 2.6), 42.0))
		pts.append(Vector2(bias * 2.2 + (2.2 if bias >= 0.0 else -2.2), 50.8))
	return PackedVector2Array(pts)


# ---------------------------------------------------------------------------
# Per-frame simulation + procedural animation
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	if _rig == null:
		return
	if state == STATE_GONE:
		_animate_idle_decay(delta)
		return
	if state == STATE_FLEE:
		_update_flee(delta)
	else:
		_update_walk(delta)


func _face_toward(dir: Vector2, delta: float, rate: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	# Local forward is +Z; yaw rotates +Z onto (sin(yaw), cos(yaw)).
	var target_yaw: float = atan2(dir.x, dir.y)
	_yaw = lerp_angle(_yaw, target_yaw, 1.0 - exp(-rate * delta))
	rotation.y = _yaw


func _update_walk(delta: float) -> void:
	if route.is_empty():
		_animate_stand(delta)
		return
	var pos2 := Vector2(position.x, position.z)
	if _pause_t > 0.0:
		_pause_t -= delta
		_animate_stand(delta)
		return
	var target: Vector2 = route[route_index]
	var to_target: Vector2 = target - pos2
	var dist: float = to_target.length()
	if dist < 0.22:
		route_index = (route_index + 1) % route.size()
		# Occasional idle beat while "looking around" the evacuated block.
		if _rng.randf() < 0.26:
			_pause_t = _rng.randf_range(0.5, 1.7)
		return
	var dir: Vector2 = to_target / dist
	pos2 += dir * walk_speed * delta
	position.x = pos2.x
	position.z = pos2.y
	_face_toward(dir, delta, 7.5)

	# Walk cycle: heel-strike gait with knee flex in swing, loose elbows,
	# double-bounce bob, hip sway and counter-rotating shoulders.
	_phase += delta * (3.6 + walk_speed * 3.1)
	var swing: float = sin(_phase)
	_pose_legs(_phase, 0.42, 0.06, 0.62, 0.0)
	_pose_arms(_phase, 0.36, 0.22, 0.25)
	_arm_l.rotation.z = -0.1
	_arm_r.rotation.z = 0.1
	_body_pivot.position.y = 0.95 - 0.035 + absf(cos(_phase)) * 0.045
	_body_pivot.rotation.z = swing * 0.03
	_body_pivot.rotation.x = 0.04
	_body_pivot.rotation.y = -swing * 0.08
	_torso_pivot.rotation.y = swing * 0.16
	_head_pivot.rotation.x = 0.0
	_head_pivot.rotation.y = -swing * 0.1 + sin(_bob_t * 0.9 + float(human_index)) * 0.1
	_bob_t += delta


func _animate_stand(delta: float) -> void:
	_bob_t += delta
	var relax: float = 1.0 - exp(-7.0 * delta)
	_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, relax)
	_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, relax)
	_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.03, relax)
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.03, relax)
	_arm_l.rotation.z = lerpf(_arm_l.rotation.z, -0.1, relax)
	_arm_r.rotation.z = lerpf(_arm_r.rotation.z, 0.1, relax)
	_fore_l.rotation.x = lerpf(_fore_l.rotation.x, -0.15, relax)
	_fore_r.rotation.x = lerpf(_fore_r.rotation.x, -0.15, relax)
	_shin_l.rotation.x = lerpf(_shin_l.rotation.x, 0.03, relax)
	_shin_r.rotation.x = lerpf(_shin_r.rotation.x, 0.03, relax)
	_body_pivot.rotation.y = lerpf(_body_pivot.rotation.y, 0.0, relax)
	_body_pivot.position.y = lerpf(_body_pivot.position.y, 0.95 + sin(_bob_t * 1.6 + float(human_index)) * 0.008, relax)
	_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, sin(_bob_t * 0.8 + float(human_index)) * 0.015, relax)
	_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, 0.0, relax)
	_torso_pivot.rotation.y = lerpf(_torso_pivot.rotation.y, 0.0, relax)
	_head_pivot.rotation.y = sin(_bob_t * 0.7 + float(human_index) * 1.3) * 0.24


func _update_flee(delta: float) -> void:
	_bob_t += delta
	if _flee_points.is_empty():
		_begin_escape()
		return
	var pos2 := Vector2(position.x, position.z)
	var target: Vector2 = _flee_points[mini(_flee_index, _flee_points.size() - 1)]
	var to_target: Vector2 = target - pos2
	var dist: float = to_target.length()
	if dist < 0.45:
		_flee_index += 1
		if _flee_index >= _flee_points.size():
			_begin_escape()
			return
		return
	var dir: Vector2 = to_target / dist
	var step: float = _flee_speed * delta
	pos2 += dir * step
	position.x = pos2.x
	position.z = pos2.y
	_face_toward(dir, delta, 11.0)

	# Sprint: long strides with high back-kick, strong forward lean and a
	# flight phase. Three panic styles: arm-pumping sprinter, hands-over-head
	# cower-run, and a glance-back runner with one arm flung out.
	_phase += delta * _flee_omega * 0.72
	var ph: float = _phase
	var sn: float = sin(ph)
	_pose_legs(ph, 0.78, 0.25, 1.55, 0.18)
	_body_pivot.position.y = 0.95 - 0.06 + absf(sin(ph)) * 0.1
	_body_pivot.rotation.x = 0.3 + 0.03 * sin(ph * 2.0)
	_body_pivot.rotation.y = -sn * 0.12
	_body_pivot.rotation.z = sn * 0.04
	_torso_pivot.rotation.y = sn * 0.24
	match _panic_style:
		0:
			_pose_arms(ph, 0.95, 1.35, 0.35)
			_arm_l.rotation.z = -0.12
			_arm_r.rotation.z = 0.12
			_head_pivot.rotation.x = -0.2
			_head_pivot.rotation.y = -sn * 0.1
		1:
			# Hands clamped over the head, elbows out, hunched.
			var j: float = sin(ph * 2.0) * 0.06
			_arm_l.rotation.x = -2.5 + j
			_arm_r.rotation.x = -2.5 - j
			_arm_l.rotation.z = -0.75
			_arm_r.rotation.z = 0.75
			_fore_l.rotation.x = -1.9
			_fore_r.rotation.x = -1.9
			_body_pivot.rotation.x = 0.42
			_head_pivot.rotation.x = 0.15
			_head_pivot.rotation.y = 0.0
		_:
			# Looks back over the shoulder at the robot, one arm thrown back.
			_pose_arms(ph, 0.7, 1.1, 0.4)
			_arm_r.rotation.x = 0.5 + 0.25 * sn
			_arm_r.rotation.z = 0.55
			_fore_r.rotation.x = -0.3
			_arm_l.rotation.z = -0.15
			var look: float = smoothstep(0.2, 0.8, 0.5 + 0.5 * sin(_bob_t * 1.3 + _arm_flail_phase))
			_head_pivot.rotation.x = -0.1
			_head_pivot.rotation.y = lerpf(-sn * 0.1, 1.15, look)
			_torso_pivot.rotation.y += 0.25 * look


## Reached the street beyond the checkpoint: slip out of sight (shrink + sink
## over a few frames of continued running) then free this pedestrian.
func _begin_escape() -> void:
	if escaped:
		return
	escaped = true
	state = STATE_GONE
	_escaped_t = 0.0
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, ^"scale", Vector3(0.03, 0.03, 0.03), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(self, ^"position:y", position.y - 1.4, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(queue_free)


func _animate_idle_decay(delta: float) -> void:
	# Keep the sprint pose while the escape tween shrinks/sinks the body.
	_escaped_t += delta
	_phase += delta * _flee_omega
	if _leg_l != null:
		_pose_legs(_phase, 0.78, 0.25, 1.55, 0.18)
	if _body_pivot != null:
		_body_pivot.position.y = 0.95 + absf(sin(_phase)) * 0.115
