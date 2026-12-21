extends CharacterBody3D
## Giant boss robot that rises out of the datacenter core once the core has
## been shot enough times. Built procedurally with shared meshes/materials.
## Bullets hit this CharacterBody3D (layer 1) and call `hit()`.
##
## Fluidity notes (inspired by player/player.gd's approach):
## - The root yaw, planar velocity, firing aim and recoil are all critically
##   damped, so the boss eases into turns, starts, stops and shots.
## - The whole body is driven by one procedural gait controller with real
##   joint pivots (hip -> knee -> ankle, shoulder -> elbow) and a floating
##   head pivot. Every joint channel is a critically damped spring tracking a
##   gait target, so there are no abrupt pose snaps between states.
## - Stride phase advances from the *actual* measured ground speed (scaled by
##   stride length) and gait amplitude blends smoothly with speed, so it never
##   moonwalks when blocked or twitches when stopping.
## - Rig bob/sway, torso counter-rotation, head tracking and forward lean are
##   all layered on top for weight and momentum.

signal died()

enum State {
	DORMANT,
	EMERGING,
	ACTIVE,
	DEAD,
}

enum J {
	HIP_L,
	HIP_R,
	KNEE_L,
	KNEE_R,
	ANKLE_L,
	ANKLE_R,
	SHOULDER_L_X,
	SHOULDER_R_X,
	SHOULDER_L_Z,
	SHOULDER_R_Z,
	ELBOW_L,
	ELBOW_R,
	TORSO_PITCH,
	TORSO_ROLL,
	TORSO_YAW,
	TORSO_Y,
	HEAD_YAW,
	HEAD_PITCH,
	RIG_Y,
	RIG_X,
	RIG_ROLL,
	RIG_PITCH,
	COUNT,
}

const BulletScene: PackedScene = preload("res://player/bullet/bullet.tscn")
const BlastEffectScript: Script = preload("res://datacenter/boss_blast_effect.gd")
const LaserEffectScript: Script = preload("res://datacenter/boss_laser.gd")
const FxHelpers = preload("res://datacenter/fx_helpers.gd")
const BossVisuals = preload("res://datacenter/boss_visuals.gd")
const HITS_TO_KILL: int = 34
const HEALTH_BAR_SEGMENTS: int = 10

const RISE_TIME: float = 2.8
const RISE_HOLD: float = 0.5
const STEP_OUT_TIME: float = 2.3
const STEP_OUT_DISTANCE: float = 16.0
const RIG_SCALE: float = 1.6
const BODY_RADIUS: float = 4.3
const RISE_DEPTH: float = 18.0 * RIG_SCALE

const CHASE_SPEED: float = 5.5
const CHASE_MIN_DISTANCE: float = 16.0
const BACKSTEP_SPEED: float = 7.0
const BACKSTEP_TRIGGER_DIST: float = 14.6
const BACKSTEP_CLOSING_MIN: float = 0.8
const SHOOT_INTERVAL: float = 1.45
const BULLET_SPEED: float = 14.0
const BULLET_VISUAL_SCALE: float = 2.4
const BOSS_LEAD_FACTOR: float = 0.10
const STEP_OUT_CLEAR_RADIUS: float = BODY_RADIUS + 1.0
const OBSTACLE_SHOOT_INTERVAL: float = 0.85

# Huge periodic AOE blast.
const BLAST_RADIUS: float = 23.0
const BLAST_COOLDOWN: float = 7.5
const BLAST_FIRST_DELAY: float = 2.6
const BLAST_TELEGRAPH_TIME: float = 0.85
const BLAST_DAMAGE: float = 42.0
const BLAST_OBSTACLE_DAMAGE: float = 8.0
const BLAST_KNOCKBACK: float = 22.0

# Sweeping low laser attack (independent timer from the blast).
const LASER_COOLDOWN_MIN: float = 8.0
const LASER_COOLDOWN_MAX: float = 10.5
const LASER_FIRST_DELAY: float = 3.5
const LASER_DAMAGE: float = 24.0
const LASER_FLOOR_Y: float = 0.0
# Emitter mount in boss-local space (boss forward is +Z, boss-left is +X).
const LASER_EMITTER_LOCAL: Vector3 = Vector3(2.55, 0.85, 2.55)

# Boss voice-over pacing. `*_LEN` are conservative spoken lengths used as a
# local "mouth busy" timer so lines never talk over each other.
const VOICE_LEN_SPAWN: float = 5.8
const VOICE_LEN_LASER: float = 2.8
const VOICE_LEN_BLAST: float = 1.7
const VOICE_LEN_HURT: float = 4.0
const VOICE_LEN_RAGE: float = 2.5
const VOICE_LEN_DEATH: float = 4.5
const VOICE_LASER_MIN_GAP: float = 18.0
const VOICE_BLAST_MIN_GAP: float = 10.0
const VOICE_HURT_THRESHOLD: int = 20 # ~60% of HITS_TO_KILL
const VOICE_RAGE_THRESHOLD: int = 9 # ~25% of HITS_TO_KILL

# Motion tuning.
const YAW_SMOOTH_TIME: float = 0.30
const VELOCITY_SMOOTH_TIME: float = 0.38
const VELOCITY_MAX_SPEED: float = 9.0
const PHASE_PER_METER: float = 1.5 # gait radians per metre travelled
const AIM_LEAD_TIME: float = 0.28
const LASER_RECOVERY_DELAY: float = 0.32
const LEG_LENGTH: float = 8.3

# Per-joint-channel damping times (seconds); see enum J.
const JOINT_SMOOTH_TIMES: Array[float] = [
	0.13, 0.13, 0.12, 0.12, 0.13, 0.13, # hips, knees, ankles
	0.18, 0.18, 0.22, 0.22, 0.16, 0.16, # shoulders, elbows
	0.24, 0.22, 0.22, 0.20, # torso pitch/roll/yaw/y
	0.26, 0.26, # head yaw/pitch
	0.12, 0.22, 0.24, 0.30, # rig y, x, roll, pitch
]

var state: State = State.DORMANT
var health: int = HITS_TO_KILL
var player: Node3D = null
var projectile_parent: Node = null

var _dead: bool = false
var _t: float = 0.0
var _emerge_t: float = 0.0
var _emerge_origin: Vector3 = Vector3.ZERO
var _shoot_cd: float = 1.5
var _fire_count: int = 0
var _muzzle_t: float = 0.0
var _fire_left: bool = false
var _hit_flash: float = 0.0
var _find_player_cd: float = 0.0

# Blast state (also readable for tests/debugging).
var blast_count: int = 0
var obstacle_shots: int = 0
var blocking_obstacle: Node3D = null
var _blast_cd: float = 0.0
var _blast_charging: bool = false
var _blast_charge_t: float = 0.0
var _blast_visual_charge: float = 0.0
var _blast_kick: float = 0.0
var _forward_blocker_hard: bool = false

# Sweeping laser state (readable for tests/debugging).
var laser_count: int = 0
var _laser_cd: float = 0.0
var _laser_dir_z: float = 1.0
var _active_laser: Node3D = null

# Root / locomotion smoothing state.
var _yaw: float = 0.0
var _yaw_vel: float = 0.0
var _vx_vel: float = 0.0
var _vz_vel: float = 0.0
var _last_anim_pos: Vector3 = Vector3.ZERO
var _actual_speed: float = 0.0
var _pose_blend: float = 0.0
var _phase: float = 0.0
var _anim_initialized: bool = false

# Firing pose smoothing state.
var _aim_l: float = 0.0
var _aim_r: float = 0.0
var _aim_l_vel: float = 0.0
var _aim_r_vel: float = 0.0
var _recoil_l: float = 0.0
var _recoil_r: float = 0.0
var _recoil_l_vel: float = 0.0
var _recoil_r_vel: float = 0.0

# Secondary motion springs (hit flinch, footstep weight, laser brace) and the
# smooth hand-over of the glow profile when emergence becomes combat.
var _flinch: float = 0.0
var _flinch_vel: float = 0.0
var _step_impact: float = 0.0
var _step_impact_vel: float = 0.0
var _laser_pose: float = 0.0
var _laser_pose_vel: float = 0.0
var _active_blend: float = 0.0
var _lunge_z: float = 0.0
var _lunge_z_vel: float = 0.0
var _backstep_blend: float = 0.0
var _turn_stomp_accum: float = 0.0

# Boss voice-over trigger state.
var _vo_spawn_done: bool = false
var _vo_hurt_done: bool = false
var _vo_rage_done: bool = false
var _vo_death_done: bool = false
var _voice_busy_t: float = 0.0
var _voice_laser_last_t: float = -1000.0
var _voice_blast_last_t: float = -1000.0
var _voice_pending: StringName = &""
var _voice_pending_len: float = 0.0
var _voice_pending_ttl: float = 0.0
var _voice_pending_pri: int = 0

# Cached query resources / scratch arrays (avoid per-frame allocations).
var _self_exclude: Array[RID] = []
var _los_query: PhysicsRayQueryParameters3D
var _game_audio: Node

# Joint spring state.
var _j_cur: PackedFloat32Array = PackedFloat32Array()
var _j_vel: PackedFloat32Array = PackedFloat32Array()
var _j_target: PackedFloat32Array = PackedFloat32Array()

# Head look targets.
var _head_yaw_target: float = 0.0
var _head_pitch_target: float = 0.14

# Emergence-only wobble layers (0 while active).
var _emerge_roll: float = 0.0
var _emerge_rig_y: float = 0.0
var _emerge_torso_bias: float = 0.0

# Node references.
var _rig: Node3D
var _torso: Node3D
var _head: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _knee_l: Node3D
var _knee_r: Node3D
var _ankle_l: Node3D
var _ankle_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _elbow_l: Node3D
var _elbow_r: Node3D
var _tip_l: Marker3D
var _tip_r: Marker3D
var _health_bar: Node3D
var _health_segments: Array[MeshInstance3D] = []
var _eye_light: OmniLight3D
var _muzzle_light: OmniLight3D
var _charge_orb: MeshInstance3D
var _charge_orb_mat: StandardMaterial3D
var _blast_light: OmniLight3D
var _blast_ring: MeshInstance3D
var _blast_ring_mat: StandardMaterial3D
var _hit_light: OmniLight3D
var _foot_dust: GPUParticles3D
var _hit_sparks: GPUParticles3D
var _last_step_index: int = 0
var _step_audio: AudioStreamPlayer3D
var _blocker_shape: SphereShape3D
var _blocker_query: PhysicsShapeQueryParameters3D

var _body_mat: ShaderMaterial
var _armor_mat: ShaderMaterial
var _joint_mat: ShaderMaterial
var _cannon_mat: ShaderMaterial
var _chrome_mat: ShaderMaterial
var _vent_mat: StandardMaterial3D
var _armor_mats: Array[ShaderMaterial] = []
var _eye_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _bar_on_mat: StandardMaterial3D
var _bar_off_mat: StandardMaterial3D

var _shoot_audio: AudioStreamPlayer3D
var _death_audio: AudioStreamPlayer3D
var _hit_audio: AudioStreamPlayer3D
var _blast_charge_audio: AudioStreamPlayer3D
var _blast_fire_audio: AudioStreamPlayer3D


func _ready() -> void:
	_reset_joint_state(true, false)
	_build()
	_after_build_pose()
	_set_dormant()


func _reset_joint_state(folded: bool, apply: bool = true) -> void:
	_j_cur.resize(J.COUNT)
	_j_vel.resize(J.COUNT)
	_j_target.resize(J.COUNT)
	for j in J.COUNT:
		_j_cur[j] = 0.0
		_j_vel[j] = 0.0
		_j_target[j] = 0.0
	if folded:
		# Dormant "powered down" posture inside the core; the springs ease it
		# upright during emergence instead of snapping.
		_j_cur[J.TORSO_PITCH] = 0.34
		_j_cur[J.HEAD_PITCH] = 0.30
		_j_cur[J.SHOULDER_L_X] = -0.22
		_j_cur[J.SHOULDER_R_X] = -0.22
		_j_cur[J.ELBOW_L] = 0.34
		_j_cur[J.ELBOW_R] = 0.34
	if apply:
		_apply_pose()


func _after_build_pose() -> void:
	_apply_pose()
	_last_anim_pos = global_position
	_anim_initialized = false


func _build() -> void:
	collision_layer = 0
	collision_mask = 0
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)

	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS
	capsule.height = 15.5 * RIG_SCALE
	col.shape = capsule
	col.position = Vector3.UP * capsule.height * 0.5
	add_child(col)

	_body_mat = BossVisuals.armor_material(Color(0.13, 0.145, 0.18), 0.6, 0.38, {
		"panel_scale": 0.75, "seam_energy": 1.6, "rim_energy": 0.45})
	_armor_mat = BossVisuals.armor_material(Color(0.55, 0.075, 0.05), 0.35, 0.32, {
		"panel_scale": 0.55, "edge_color": Color(0.78, 0.74, 0.7), "rim_energy": 0.3})
	_joint_mat = BossVisuals.armor_material(Color(0.045, 0.05, 0.065), 0.75, 0.3, {
		"panel_scale": 1.6, "edge_wear": 0.5, "grime": 0.8, "seam_energy": 0.8, "rim_energy": 0.25})
	_cannon_mat = BossVisuals.armor_material(Color(0.22, 0.23, 0.26), 0.8, 0.28, {
		"panel_scale": 1.2, "stripe_amount": 0.0, "rim_energy": 0.4})
	_chrome_mat = BossVisuals.armor_material(Color(0.7, 0.72, 0.76), 1.0, 0.12, {
		"panel_scale": 0.01, "edge_wear": 0.0, "grime": 0.2, "rim_energy": 0.2})
	_armor_mats = [_body_mat, _armor_mat, _joint_mat, _cannon_mat, _chrome_mat]
	_vent_mat = _make_glow_mat(Color(1.0, 0.32, 0.08), 2.5)
	_eye_mat = _make_glow_mat(Color(1.0, 0.18, 0.08), 0.05)
	_core_mat = _make_glow_mat(Color(1.0, 0.45, 0.1), 0.05)
	_bar_on_mat = _make_glow_mat(Color(1.0, 0.2, 0.08), 4.0)
	_bar_off_mat = _make_mat(Color(0.05, 0.05, 0.06), 0.2, 0.8)

	_rig = Node3D.new()
	_rig.name = "Rig"
	_rig.scale = Vector3.ONE * RIG_SCALE
	add_child(_rig)

	# ---- Legs (hip -> knee -> ankle pivots, origin of the boss is at its feet) ----
	_leg_l = _build_leg(-2.05, "LegL")
	_leg_r = _build_leg(2.05, "LegR")

	# ---- Pelvis ----
	_add_box(Vector3(4.0, 1.3, 2.6), Vector3(0.0, 8.55, 0.0), _joint_mat)
	_add_box(Vector3(2.2, 1.0, 2.8), Vector3(0.0, 8.9, 0.95), _armor_mat)

	# ---- Torso pivot ----
	_torso = Node3D.new()
	_torso.name = "Torso"
	_torso.position = Vector3(0.0, 9.0, 0.0)
	_rig.add_child(_torso)

	_add_box(Vector3(5.4, 4.4, 3.3), Vector3(0.0, 1.9, 0.0), _body_mat, _torso)
	_add_box(Vector3(4.4, 1.0, 3.5), Vector3(0.0, 3.9, 0.0), _joint_mat, _torso)
	# Chest armor plates.
	for side in [-1.0, 1.0]:
		_add_box(Vector3(1.85, 2.4, 0.55), Vector3(1.8 * side, 2.55, 1.65), _armor_mat, _torso).rotation.z = -0.18 * side
		_add_box(Vector3(1.28, 0.13, 0.15), Vector3(1.85 * side, 2.86, 1.98), _core_mat, _torso).rotation.z = -0.18 * side
	# Chest reactor core (front = +Z).
	_add_cylinder(1.25, 1.25, 0.55, Vector3(0.0, 2.1, 1.7), _joint_mat, _torso, Vector3(PI * 0.5, 0.0, 0.0))
	_add_cylinder(0.95, 0.95, 0.2, Vector3(0.0, 2.1, 2.02), _core_mat, _torso, Vector3(PI * 0.5, 0.0, 0.0))
	_add_sphere(0.55, Vector3(0.0, 2.1, 2.15), _eye_mat, _torso)
	# Back vents.
	for side in [-1.4, 0.0, 1.4]:
		_add_box(Vector3(0.8, 2.6, 0.5), Vector3(side, 2.0, -1.75), _joint_mat, _torso)
	# Waist / abdomen.
	_add_cylinder(1.25, 1.5, 0.9, Vector3(0.0, 4.45, 0.0), _joint_mat, _torso)
	# Shoulder pads.
	for side in [-1.0, 1.0]:
		_add_box(Vector3(3.15, 1.95, 3.1), Vector3(3.8 * side, 4.35, 0.0), _armor_mat, _torso).rotation.z = -0.24 * side
		_add_box(Vector3(2.75, 0.38, 0.4), Vector3(3.85 * side, 4.68, 1.5), _cannon_mat, _torso).rotation.z = -0.24 * side

	# ---- Head (own pivot so it can track the player smoothly) ----
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0.0, 5.35, 0.3)
	_torso.add_child(_head)
	_add_cylinder(0.75, 0.85, 0.55, Vector3(0.0, -0.15, 0.0), _joint_mat, _head)
	_add_box(Vector3(2.5, 1.85, 1.9), Vector3(0.0, 0.22, 0.0), _body_mat, _head)
	_add_box(Vector3(2.75, 0.4, 1.6), Vector3(0.0, 0.82, 0.05), _armor_mat, _head)
	_add_box(Vector3(0.5, 2.0, 0.5), Vector3(1.15, 0.25, 0.95), _cannon_mat, _head)
	_add_box(Vector3(0.5, 2.0, 0.5), Vector3(-1.15, 0.25, 0.95), _cannon_mat, _head)
	for side in [-1.0, 1.0]:
		_add_box(Vector3(0.78, 0.34, 0.2), Vector3(0.64 * side, 0.27, 1.14), _eye_mat, _head)
	_add_box(Vector3(1.4, 0.28, 0.25), Vector3(0.0, -0.15, 1.14), _joint_mat, _head)
	# Antenna.
	_add_cylinder(0.1, 0.14, 2.2, Vector3(0.9, 1.75, -0.6), _cannon_mat, _head)
	_add_sphere(0.22, Vector3(0.9, 2.9, -0.6), _eye_mat, _head)

	_build_hull_details()

	# ---- Arms with cannons (shoulder -> elbow pivots) ----
	_arm_l = _build_arm(-4.35, "ArmL")
	_arm_r = _build_arm(4.35, "ArmR")

	# ---- Health bar floating above the head ----
	_health_bar = Node3D.new()
	_health_bar.name = "HealthBar"
	# Float the bar across the lower chest / abdomen just under the reactor
	# core instead of at the very top of the 25 m chassis: the old spot above
	# the head sat outside the default camera frame during combat, while the
	# collar height covered the boss's face in wide shots.
	_health_bar.position = Vector3(0.0, 9.6, 2.5)
	_rig.add_child(_health_bar)
	var seg_mesh := BoxMesh.new()
	seg_mesh.size = Vector3(0.5, 0.22, 0.12)
	for i in HEALTH_BAR_SEGMENTS:
		var seg := MeshInstance3D.new()
		seg.mesh = seg_mesh
		seg.material_override = _bar_on_mat
		seg.position = Vector3((float(i) - float(HEALTH_BAR_SEGMENTS - 1) * 0.5) * 0.62, 0.0, 0.0)
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_health_bar.add_child(seg)
		_health_segments.append(seg)

	_eye_light = OmniLight3D.new()
	_eye_light.position = Vector3(0.0, 14.8, 2.4)
	_eye_light.light_color = Color(1.0, 0.25, 0.12)
	_eye_light.light_energy = 0.0
	_eye_light.omni_range = 24.0
	_eye_light.omni_attenuation = 1.4
	_eye_light.shadow_enabled = false
	_rig.add_child(_eye_light)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.position = Vector3(0.0, 7.2, 6.0)
	_muzzle_light.light_color = Color(1.0, 0.55, 0.25)
	_muzzle_light.light_energy = 0.0
	_muzzle_light.omni_range = 28.0
	_muzzle_light.omni_attenuation = 1.3
	_muzzle_light.shadow_enabled = false
	add_child(_muzzle_light)

	# Blast telegraph: growing energy orb at the chest reactor + charge light.
	_charge_orb_mat = StandardMaterial3D.new()
	_charge_orb_mat.albedo_color = Color(1.0, 0.62, 0.28, 0.38)
	_charge_orb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_charge_orb_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_charge_orb_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_charge_orb_mat.emission_enabled = true
	_charge_orb_mat.emission = Color(1.0, 0.55, 0.18)
	_charge_orb_mat.emission_energy_multiplier = 6.0
	_charge_orb_mat.roughness = 0.4
	_charge_orb_mat.disable_receive_shadows = true
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 1.0
	orb_mesh.height = 2.0
	orb_mesh.radial_segments = 28
	orb_mesh.rings = 14
	orb_mesh.material = _charge_orb_mat
	_charge_orb = MeshInstance3D.new()
	_charge_orb.name = "ChargeOrb"
	_charge_orb.mesh = orb_mesh
	_charge_orb.position = Vector3(0.0, 2.3, 2.35)
	_charge_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_orb.visible = false
	_torso.add_child(_charge_orb)

	_blast_light = OmniLight3D.new()
	_blast_light.name = "BlastChargeLight"
	_blast_light.position = Vector3(0.0, 2.8, 3.6)
	_blast_light.light_color = Color(1.0, 0.6, 0.22)
	_blast_light.light_energy = 0.0
	_blast_light.omni_range = 22.0
	_blast_light.omni_attenuation = 1.0
	_blast_light.shadow_enabled = false
	_torso.add_child(_blast_light)

	_shoot_audio = _make_audio("res://enemies/red_robot/audio/shoot.wav", 30.0)
	_death_audio = _make_audio("res://enemies/red_robot/audio/explosion.wav", 40.0)
	_hit_audio = _make_audio("res://enemies/red_robot/audio/hit.wav", 22.0)
	_blast_charge_audio = _make_audio("res://enemies/red_robot/audio/charge.wav", 50.0)
	_blast_fire_audio = _make_audio("res://enemies/red_robot/audio/explosion.wav", 60.0)
	_step_audio = _make_audio("res://enemies/red_robot/audio/hit.wav", 34.0)

	# Reusable FX nodes (persistent, restarted on events) for frame pacing.
	_foot_dust = FxHelpers.make_dust(28, 1.0, Color(0.66, 0.78, 0.94), 0.85, 1.0, 3.6)
	_foot_dust.name = "BossFootDust"
	# Giant feet need a much wider dust bloom than the base particle sizes.
	_foot_dust.scale = Vector3.ONE * (RIG_SCALE * 1.75)
	_foot_dust.speed_scale = 1.35
	add_child(_foot_dust)
	_hit_sparks = FxHelpers.make_sparks(36, 0.55, Color(1.0, 0.58, 0.22), 1.1, 7.0, 20.0)
	_hit_sparks.scale = Vector3.ONE * (RIG_SCALE * 1.15)
	_hit_sparks.name = "BossHitSparks"
	add_child(_hit_sparks)

	_hit_light = OmniLight3D.new()
	_hit_light.name = "BossHitLight"
	_hit_light.position = Vector3(0.0, 2.6, 2.5)
	_hit_light.light_color = Color(1.0, 0.78, 0.55)
	_hit_light.light_energy = 0.0
	_hit_light.omni_range = 20.0
	_hit_light.omni_attenuation = 1.2
	_hit_light.shadow_enabled = false
	_torso.add_child(_hit_light)

	_blast_ring_mat = StandardMaterial3D.new()
	_blast_ring_mat.albedo_color = Color(1.0, 0.48, 0.16, 0.0)
	_blast_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blast_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_blast_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_blast_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blast_ring_mat.emission_enabled = true
	_blast_ring_mat.emission = Color(1.0, 0.5, 0.18)
	_blast_ring_mat.emission_energy_multiplier = 6.0
	_blast_ring_mat.disable_receive_shadows = true
	var blast_torus := TorusMesh.new()
	blast_torus.inner_radius = 0.92
	blast_torus.outer_radius = 1.0
	blast_torus.rings = 64
	blast_torus.ring_segments = 8
	blast_torus.material = _blast_ring_mat
	_blast_ring = MeshInstance3D.new()
	_blast_ring.name = "BlastChargeRing"
	_blast_ring.mesh = blast_torus
	_blast_ring.position = Vector3(0.0, 0.09, 0.0)
	_blast_ring.visible = false
	_blast_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_blast_ring)

	_blocker_shape = SphereShape3D.new()
	_blocker_shape.radius = BODY_RADIUS - 0.3
	_blocker_query = PhysicsShapeQueryParameters3D.new()
	_blocker_query.shape = _blocker_shape
	_blocker_query.collision_mask = 1
	_self_exclude.clear()
	_self_exclude.append(get_rid())
	_blocker_query.exclude = _self_exclude


## Overclock director (time/FX + the adaptive brain), owned by the datacenter.
var _director: Node = null
var _phase2: bool = false
var _burst_left: int = 0


func _dir() -> Node:
	if _director == null or not is_instance_valid(_director):
		var host: Node = get_parent()
		_director = host.get(&"director") as Node if host != null else null
	return _director


func _blast_radius() -> float:
	var d: Node = _dir()
	return BLAST_RADIUS * (1.18 if d != null and d.has(&"wide_blast") else 1.0)


func _blast_telegraph() -> float:
	var d: Node = _dir()
	var t: float = BLAST_TELEGRAPH_TIME
	if d != null and d.has(&"wide_blast"):
		t -= 0.12
	return t * (0.85 if _phase2 else 1.0)


func _make_mat(albedo: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	return mat


func _make_glow_mat(emission: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = emission.darkened(0.6)
	mat.roughness = 0.3
	mat.metallic = 0.2
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = energy
	return mat


func _make_audio(path: String, unit_size: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.unit_size = unit_size
	p.max_distance = 160.0
	if ResourceLoader.exists(path):
		p.stream = load(path)
	add_child(p)
	return p


func _add_box(size: Vector3, pos: Vector3, mat: Material, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh: ArrayMesh = BossVisuals.bevel_box(size)
	mesh.surface_set_material(0, mat)
	mi.mesh = mesh
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if parent == null:
		parent = _rig
	parent.add_child(mi)
	return mi


func _add_cylinder(top_r: float, bottom_r: float, height: float, pos: Vector3, mat: Material, parent: Node, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = 28
	mesh.rings = 1
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _add_sphere(radius: float, pos: Vector3, mat: Material, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 28
	mesh.rings = 14
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _add_torus(inner_r: float, outer_r: float, pos: Vector3, mat: Material, parent: Node, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner_r
	mesh.outer_radius = outer_r
	mesh.rings = 32
	mesh.ring_segments = 10
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Extra hull greebles that sell the scale: layered plates, vents with hot
## glowing slats, exhausts, sensor clusters and shoulder missile pods.
func _build_hull_details() -> void:
	var t := _torso
	# Segmented abdomen plates under the chest.
	for i in 3:
		var w := 2.9 - float(i) * 0.35
		_add_box(Vector3(w, 0.42, 0.7), Vector3(0.0, 0.55 - float(i) * 0.5, 1.35 - float(i) * 0.08), _joint_mat, t).rotation.x = 0.12
	# Keel ridge above the reactor and collar guard behind the head.
	_add_box(Vector3(0.7, 1.3, 0.5), Vector3(0.0, 3.45, 1.72), _armor_mat, t).rotation.x = -0.2
	_add_box(Vector3(3.6, 1.5, 0.6), Vector3(0.0, 4.75, -1.25), _armor_mat, t).rotation.x = -0.35
	# Reactor housing rings.
	_add_torus(1.0, 1.32, Vector3(0.0, 2.1, 1.98), _cannon_mat, t, Vector3(PI * 0.5, 0.0, 0.0))
	_add_torus(0.62, 0.7, Vector3(0.0, 2.1, 2.12), _core_mat, t, Vector3(PI * 0.5, 0.0, 0.0))
	for side in [-1.0, 1.0]:
		# Side vents: dark frame with glowing slats.
		_add_box(Vector3(0.4, 2.6, 2.3), Vector3(2.72 * side, 1.7, -0.1), _joint_mat, t)
		for k in 4:
			_add_box(Vector3(0.12, 0.16, 2.0), Vector3(2.93 * side, 0.85 + float(k) * 0.55, -0.1), _vent_mat, t)
		# Back exhaust stacks with glowing throats.
		_add_cylinder(0.55, 0.7, 1.6, Vector3(1.2 * side, 3.0, -2.2), _cannon_mat, t, Vector3(PI * 0.5 + 0.35, 0.0, 0.0))
		_add_cylinder(0.42, 0.42, 0.1, Vector3(1.2 * side, 3.28, -3.0), _vent_mat, t, Vector3(PI * 0.5 + 0.35, 0.0, 0.0))
		# Shoulder layered plates + missile pods.
		var pad_plate := _add_box(Vector3(2.6, 0.5, 2.6), Vector3(3.85 * side, 5.45, -0.1), _joint_mat, t)
		pad_plate.rotation.z = -0.24 * side
		var pod := _add_box(Vector3(1.5, 1.0, 1.9), Vector3(3.7 * side, 6.1, -0.35), _cannon_mat, t)
		pod.rotation.z = -0.12 * side
		for r in 2:
			for c in 2:
				_add_cylinder(0.17, 0.17, 0.08, Vector3(3.7 * side + (float(c) - 0.5) * 0.6, 6.1 + (float(r) - 0.5) * 0.45, 0.62), _vent_mat, t, Vector3(PI * 0.5, 0.0, 0.0))
		# Glowing accent strip along the shoulder pad edge.
		_add_box(Vector3(2.4, 0.1, 0.1), Vector3(3.8 * side, 3.55, 1.6), _core_mat, t).rotation.z = -0.24 * side

	var h := _head
	# Visor recess behind the eyes, angular cheek guards and a crest fin.
	_add_box(Vector3(2.3, 0.62, 0.14), Vector3(0.0, 0.27, 0.98), _joint_mat, h)
	for side in [-1.0, 1.0]:
		var cheek := _add_box(Vector3(0.35, 1.4, 1.5), Vector3(1.35 * side, 0.0, 0.35), _armor_mat, h)
		cheek.rotation.y = 0.25 * side
		# Jaw vents.
		for k in 3:
			_add_box(Vector3(0.12, 0.08, 0.1), Vector3(0.3 * side + 0.18 * float(k) * side, -0.42, 1.0), _vent_mat, h)
	_add_box(Vector3(0.28, 0.75, 2.0), Vector3(0.0, 1.25, -0.15), _armor_mat, h).rotation.x = 0.18
	_add_cylinder(0.07, 0.1, 1.3, Vector3(-0.9, 1.4, -0.6), _cannon_mat, h)
	_add_sphere(0.14, Vector3(-0.9, 2.08, -0.6), _eye_mat, h)


func _build_leg(x: float, node_name: String) -> Node3D:
	# Hip pivot (returns the hip; stores knee/ankle on the boss).
	var hip := Node3D.new()
	hip.name = node_name
	hip.position = Vector3(x, 8.3, 0.0)
	_rig.add_child(hip)
	_add_box(Vector3(1.9, 3.6, 2.1), Vector3(0.0, -1.85, 0.0), _body_mat, hip)
	_add_box(Vector3(1.5, 0.62, 2.2), Vector3(0.0, -3.72, 0.1), _armor_mat, hip)
	_add_cylinder(0.56, 0.56, 2.1, Vector3(0.0, -3.75, 0.0), _joint_mat, hip, Vector3(0.0, 0.0, PI * 0.5))
	# Hip actuator disc + front thigh hydraulics.
	_add_cylinder(0.85, 0.85, 2.3, Vector3(0.0, -0.1, 0.0), _joint_mat, hip, Vector3(0.0, 0.0, PI * 0.5))
	_add_cylinder(0.3, 0.3, 1.5, Vector3(0.0, -1.2, 1.2), _joint_mat, hip)
	_add_cylinder(0.16, 0.16, 1.6, Vector3(0.0, -2.5, 1.2), _chrome_mat, hip)
	_add_box(Vector3(0.12, 2.6, 0.12), Vector3(1.0 * signf(x), -1.85, 0.6), _core_mat, hip)

	# Knee pivot -> shin.
	var knee := Node3D.new()
	knee.name = node_name + "Knee"
	knee.position = Vector3(0.0, -3.75, 0.0)
	hip.add_child(knee)
	_add_box(Vector3(1.75, 3.55, 2.0), Vector3(0.0, -1.82, 0.0), _body_mat, knee)
	_add_box(Vector3(1.2, 2.2, 0.35), Vector3(0.0, -1.8, 1.05), _armor_mat, knee)
	_add_cylinder(0.5, 0.5, 2.0, Vector3(0.0, -3.62, 0.0), _joint_mat, knee, Vector3(0.0, 0.0, PI * 0.5))
	# Knee cap, calf pistons and shin vents.
	var cap := _add_box(Vector3(1.45, 1.4, 0.9), Vector3(0.0, -0.1, 1.15), _armor_mat, knee)
	cap.rotation.x = -0.25
	for side in [-0.55, 0.55]:
		_add_cylinder(0.24, 0.24, 1.4, Vector3(side, -1.0, -1.15), _joint_mat, knee)
		_add_cylinder(0.13, 0.13, 1.5, Vector3(side, -2.3, -1.15), _chrome_mat, knee)
	for k in 3:
		_add_box(Vector3(0.9, 0.1, 0.1), Vector3(0.0, -2.9 - float(k) * 0.22, 1.02), _vent_mat, knee)

	# Ankle pivot -> foot.
	var ankle := Node3D.new()
	ankle.name = node_name + "Ankle"
	ankle.position = Vector3(0.0, -3.65, 0.0)
	knee.add_child(ankle)
	_add_box(Vector3(2.15, 0.95, 3.15), Vector3(0.0, -0.42, 0.42), _joint_mat, ankle)
	_add_box(Vector3(2.25, 0.3, 0.8), Vector3(0.0, -0.5, 1.85), _armor_mat, ankle)
	# Clawed toes, heel spur and ankle actuator.
	for tx in [-0.75, 0.0, 0.75]:
		var toe := _add_box(Vector3(0.6, 0.55, 1.2), Vector3(tx, -0.62, 2.45), _joint_mat, ankle)
		toe.rotation.x = 0.15
		_add_box(Vector3(0.4, 0.3, 0.5), Vector3(tx, -0.75, 3.1), _cannon_mat, ankle)
	_add_box(Vector3(1.0, 0.6, 1.0), Vector3(0.0, -0.6, -1.35), _armor_mat, ankle)
	_add_cylinder(0.62, 0.62, 1.9, Vector3(0.0, 0.0, 0.0), _cannon_mat, ankle, Vector3(0.0, 0.0, PI * 0.5))

	if x < 0.0:
		_knee_l = knee
		_ankle_l = ankle
	else:
		_knee_r = knee
		_ankle_r = ankle
	return hip


func _build_arm(x: float, node_name: String) -> Node3D:
	# Shoulder pivot (returns the shoulder; stores elbow on the boss).
	var shoulder := Node3D.new()
	shoulder.name = node_name
	shoulder.position = Vector3(x, 12.9, 0.0)
	_rig.add_child(shoulder)
	_add_box(Vector3(1.7, 3.1, 2.0), Vector3(0.0, -1.55, 0.0), _body_mat, shoulder)
	_add_box(Vector3(1.95, 1.1, 2.2), Vector3(0.0, -0.35, 0.0), _armor_mat, shoulder)
	_add_cylinder(0.75, 0.75, 1.8, Vector3(0.0, -3.2, 0.0), _joint_mat, shoulder, Vector3(0.0, 0.0, PI * 0.5))
	_add_cylinder(0.95, 0.95, 2.1, Vector3(0.0, 0.0, 0.0), _cannon_mat, shoulder, Vector3(0.0, 0.0, PI * 0.5))
	_add_cylinder(0.2, 0.2, 2.0, Vector3(0.0, -1.6, -1.1), _chrome_mat, shoulder)

	# Elbow pivot -> forearm + cannon.
	var elbow := Node3D.new()
	elbow.name = node_name + "Elbow"
	elbow.position = Vector3(0.0, -3.3, 0.0)
	shoulder.add_child(elbow)
	_add_box(Vector3(1.9, 2.9, 2.4), Vector3(0.0, -1.45, 0.1), _body_mat, elbow)
	_add_box(Vector3(1.55, 1.9, 0.35), Vector3(0.0, -1.45, 1.38), _armor_mat, elbow)
	# Twin cannon barrel pointing forward (+Z) when the arm hangs straight down.
	_add_cylinder(0.68, 0.76, 3.2, Vector3(0.0, -2.7, 1.05), _cannon_mat, elbow, Vector3(PI * 0.5, 0.0, 0.0))
	_add_cylinder(0.46, 0.52, 2.8, Vector3(0.0, -2.7, 2.85), _joint_mat, elbow, Vector3(PI * 0.5, 0.0, 0.0))
	_add_cylinder(0.4, 0.4, 0.22, Vector3(0.0, -2.7, 4.22), _eye_mat, elbow, Vector3(PI * 0.5, 0.0, 0.0))
	# Cooling fins, muzzle brake, glowing heat strips and shoulder actuator.
	for k in 4:
		_add_cylinder(0.92, 0.92, 0.14, Vector3(0.0, -2.7, 0.2 + float(k) * 0.42), _joint_mat, elbow, Vector3(PI * 0.5, 0.0, 0.0))
	_add_cylinder(0.62, 0.55, 0.5, Vector3(0.0, -2.7, 4.0), _cannon_mat, elbow, Vector3(PI * 0.5, 0.0, 0.0))
	_add_torus(0.45, 0.58, Vector3(0.0, -2.7, 4.28), _vent_mat, elbow, Vector3(PI * 0.5, 0.0, 0.0))
	for side in [-1.0, 1.0]:
		_add_box(Vector3(0.1, 1.9, 0.12), Vector3(0.97 * side, -1.45, 0.9), _vent_mat, elbow)
	var tip := Marker3D.new()
	tip.name = "CannonTip"
	tip.position = Vector3(0.0, -2.7, 4.45)
	elbow.add_child(tip)
	if x < 0.0:
		_elbow_l = elbow
		_tip_l = tip
	else:
		_elbow_r = elbow
		_tip_r = tip
	return shoulder


func _set_dormant() -> void:
	state = State.DORMANT
	visible = false
	collision_layer = 0
	collision_mask = 0
	_health_bar.visible = false
	_eye_light.light_energy = 0.0
	_muzzle_light.light_energy = 0.0
	set_physics_process(false)


## Called by the datacenter once the core has been shot enough times.
func begin_emergence(core_origin: Vector3, target_player: Node3D) -> void:
	player = target_player
	_emerge_origin = core_origin
	_emerge_t = 0.0
	_t = 0.0
	_emerge_roll = 0.0
	_emerge_rig_y = 0.0
	_emerge_torso_bias = 0.0
	_head_yaw_target = 0.0
	_head_pitch_target = 0.14

	# Reset all smoothing state so nothing carries over from a previous life.
	_yaw = 0.0
	_yaw_vel = 0.0
	_vx_vel = 0.0
	_vz_vel = 0.0
	_actual_speed = 0.0
	_pose_blend = 0.0
	_phase = 0.0
	_anim_initialized = false
	_shoot_cd = 1.5
	_fire_count = 0
	_fire_left = false
	_muzzle_t = 0.0
	_blast_cd = BLAST_FIRST_DELAY
	_blast_charging = false
	_blast_charge_t = 0.0
	_blast_visual_charge = 0.0
	_blast_kick = 0.0
	blast_count = 0
	obstacle_shots = 0
	blocking_obstacle = null
	laser_count = 0
	_laser_cd = LASER_FIRST_DELAY
	_laser_dir_z = 1.0
	if _active_laser != null and is_instance_valid(_active_laser):
		_active_laser.queue_free()
	_active_laser = null
	_forward_blocker_hard = false
	_last_step_index = 0
	_hit_flash = 0.0
	if _charge_orb != null:
		_charge_orb.visible = false
	if _blast_light != null:
		_blast_light.light_energy = 0.0
	if _blast_ring != null:
		_blast_ring.visible = false
	if _hit_sparks != null:
		_hit_sparks.emitting = false
	if _hit_light != null:
		_hit_light.light_energy = 0.0
	if _health_bar != null:
		_health_bar.scale = Vector3.ONE
	_aim_l = 0.0
	_aim_r = 0.0
	_aim_l_vel = 0.0
	_aim_r_vel = 0.0
	_recoil_l = 0.0
	_recoil_r = 0.0
	_recoil_l_vel = 0.0
	_recoil_r_vel = 0.0
	_find_player_cd = 0.0
	_flinch = 0.0
	_flinch_vel = 0.0
	_step_impact = 0.0
	_step_impact_vel = 0.0
	_laser_pose = 0.0
	_laser_pose_vel = 0.0
	_active_blend = 0.0
	_lunge_z = 0.0
	_lunge_z_vel = 0.0
	_backstep_blend = 0.0
	_turn_stomp_accum = 0.0
	# Voice state: fresh one-time flags, no carry-over from a previous life.
	_vo_spawn_done = false
	_vo_hurt_done = false
	_vo_rage_done = false
	_vo_death_done = false
	_voice_busy_t = 0.0
	_voice_laser_last_t = -1000.0
	_voice_blast_last_t = -1000.0
	_voice_pending = &""
	_voice_pending_len = 0.0
	_voice_pending_ttl = 0.0
	_voice_pending_pri = 0
	health = HITS_TO_KILL
	_dead = false
	state = State.EMERGING
	rotation = Vector3(0.0, 0.0, 0.0)
	velocity = Vector3.ZERO
	global_position = core_origin + Vector3(0.0, -RISE_DEPTH, 0.0)
	_last_anim_pos = global_position
	visible = true
	collision_layer = 0
	collision_mask = 0
	_health_bar.visible = false
	_update_health_bar()
	_reset_joint_state(true, true)
	if _death_audio.stream != null:
		_death_audio.play()
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_t += delta
	_hit_flash = maxf(0.0, _hit_flash - delta * 5.0)
	_muzzle_t = maxf(0.0, _muzzle_t - delta * 5.5)
	_blast_kick *= exp(-4.5 * delta)
	if _blast_kick < 0.001:
		_blast_kick = 0.0
	var charge_target: float = 1.0 if _blast_charging else 0.0
	_blast_visual_charge = lerpf(_blast_visual_charge, charge_target, 1.0 - exp(-7.5 * delta))
	if _blast_visual_charge < 0.001 and charge_target <= 0.0:
		_blast_visual_charge = 0.0

	match state:
		State.EMERGING:
			_process_emerging(delta)
		State.ACTIVE:
			_process_active(delta)
		_:
			pass
	_update_voice(delta)
	_update_animation(delta)
	_update_glow()
	if _health_bar != null:
		# Driven by the damped flinch spring (never a stepped hit target).
		_health_bar.scale = Vector3.ONE * (1.0 + 0.20 * clampf(_flinch, 0.0, 1.0))


func _process_emerging(delta: float) -> void:
	_emerge_t += delta
	# The boss always emerges facing straight down the hall (+Z).
	_yaw = 0.0
	rotation.y = 0.0
	_yaw_vel = 0.0
	_head_yaw_target = 0.0
	_head_pitch_target = 0.14
	velocity = Vector3.ZERO

	var rise_end: float = RISE_TIME
	var hold_end: float = RISE_TIME + RISE_HOLD
	if _emerge_t < rise_end:
		# Eased rise out of the core with a gentle decaying wobble.
		var k: float = clampf(_emerge_t / RISE_TIME, 0.0, 1.0)
		var e: float = k * k * (3.0 - 2.0 * k)
		global_position = _emerge_origin + Vector3(0.0, -RISE_DEPTH + RISE_DEPTH * e, 0.0)
		_walk_safe_reset_pose_layers()
		var wobble: float = sin(k * PI)
		_emerge_roll = wobble * sin(_emerge_t * 5.8) * 0.024
		_emerge_rig_y = wobble * sin(_emerge_t * 8.2) * 0.055
		_emerge_torso_bias = wobble * 0.025
		_health_bar.visible = false
	elif _emerge_t < hold_end:
		# Stand tall in the opened core, posture settling, eyes powering up.
		global_position = _emerge_origin
		_walk_safe_reset_pose_layers()
		_health_bar.visible = true
	else:
		# Weighty eased step-out into the hall (quintic smootherstep: zero
		# velocity and acceleration at both ends, so the walk blend ramps in
		# and out with no pop).
		_health_bar.visible = true
		_walk_safe_reset_pose_layers()
		var k: float = clampf((_emerge_t - hold_end) / STEP_OUT_TIME, 0.0, 1.0)
		var k2: float = k * k
		var k3: float = k2 * k
		var e: float = k3 * (k * (k * 6.0 - 15.0) + 10.0)
		global_position = _emerge_origin + Vector3(0.0, 0.0, STEP_OUT_DISTANCE * e)
		# Shoulder the player clear of the landing spot before collisions come
		# online, so nobody is swallowed or shoved under the floor when the
		# giant finishes stepping out of the core.
		if k > 0.66:
			_push_player_from_step_out(delta, false)
		if k >= 1.0:
			global_position = _emerge_origin + Vector3(0.0, 0.0, STEP_OUT_DISTANCE)
			_push_player_from_step_out(delta, true)
			collision_layer = 1
			collision_mask = 1
			_shoot_cd = 0.9
			_find_player_cd = 0.0
			if not is_instance_valid(player):
				player = _find_player()
			state = State.ACTIVE
			_on_became_active()


func _walk_safe_reset_pose_layers() -> void:
	_emerge_roll = 0.0
	_emerge_rig_y = 0.0
	_emerge_torso_bias = 0.0


## Gently nudges a living player out of the boss's landing footprint during
## the last part of the step-out (while boss collision is still disabled).
## `snap` guarantees clearance on the activation frame.
func _push_player_from_step_out(delta: float, snap: bool) -> void:
	if player == null or not is_instance_valid(player) or not (player is Node3D):
		return
	if not _is_player_alive():
		return
	var landing := Vector3(_emerge_origin.x, 0.0, _emerge_origin.z + STEP_OUT_DISTANCE)
	var ppos: Vector3 = player.global_position
	var off := Vector2(ppos.x - landing.x, ppos.z - landing.z)
	var dist: float = off.length()
	if dist >= STEP_OUT_CLEAR_RADIUS:
		return
	var dir2: Vector2
	if dist > 0.05:
		dir2 = off / dist
	else:
		# Exactly centered: pick the boss's left (+X) as a stable shove side.
		dir2 = Vector2(1.0, 0.0)
	if snap:
		# Only fire if the player is still within the boss capsule footprint;
		# valid players already nudged out are left untouched.
		if dist >= BODY_RADIUS + 0.65:
			return
		var place_r: float = STEP_OUT_CLEAR_RADIUS + 0.05
		(player as Node3D).global_position = Vector3(landing.x + dir2.x * place_r, ppos.y, landing.z + dir2.y * place_r)
		return
	var urgency: float = clampf((STEP_OUT_CLEAR_RADIUS - dist) / STEP_OUT_CLEAR_RADIUS + 0.35, 0.0, 1.0)
	var push: float = 9.0 * urgency
	(player as Node3D).global_position = Vector3(ppos.x + dir2.x * push * delta, ppos.y, ppos.z + dir2.y * push * delta)


## Downward head pitch (radians) that keeps the giant's optics on the player
## even at close range, where a fixed small pitch would stare over their head.
func _look_down_pitch(planar_dist: float) -> float:
	var eye_dy: float = (9.0 + 5.35) * RIG_SCALE - 1.2
	return clampf(atan2(eye_dy, maxf(planar_dist, 5.0)), 0.12, 0.62)


func _process_active(delta: float) -> void:
	# Keep hold of a valid player target.
	if not is_instance_valid(player):
		player = null
		_find_player_cd -= delta
		if _find_player_cd <= 0.0:
			_find_player_cd = 0.5
			player = _find_player()

	# Gravity.
	if not is_on_floor():
		velocity.y -= 26.0 * delta
	else:
		velocity.y = -0.5

	# ---- Player liveness: a dead player ends all aggression ----
	var has_player: bool = player != null and is_instance_valid(player)
	var player_alive: bool = has_player and _is_player_alive()
	if not has_player:
		_clear_pending_voice()

	if player_alive and _dir() != null:
		_director.observe(global_position, delta)

	# ---- Laser sweep timer (never overlaps blast charge/telegraph) ----
	var laser_busy: bool = _active_laser != null and is_instance_valid(_active_laser) and not _active_laser.is_queued_for_deletion()
	_laser_cd = maxf(_laser_cd - delta, 0.0)
	if _laser_cd <= 0.0 and not laser_busy and not _blast_charging and not _dead and player_alive:
		_start_laser_sweep()
		laser_busy = _active_laser != null and is_instance_valid(_active_laser) and not _active_laser.is_queued_for_deletion()

	# ---- Blast cooldown / telegraph countdown ----
	if _blast_charging and not player_alive:
		_blast_charging = false
		_blast_charge_t = 0.0
		_blast_charge_audio.stop()
	if _blast_charging:
		_blast_charge_t += delta
		if _blast_charge_t >= _blast_telegraph():
			_release_blast()
	else:
		_blast_cd = maxf(_blast_cd - delta, 0.0)

	# ---- Player-relative info + ahead probe for blocking obstacles ----
	var to_player := Vector3.ZERO
	var dist_player: float = 0.0
	var dir_player := Vector3.ZERO
	if has_player:
		to_player = player.global_position - global_position
		to_player.y = 0.0
		dist_player = to_player.length()
		dir_player = to_player / maxf(dist_player, 0.001)

	blocking_obstacle = null
	_forward_blocker_hard = false
	if player_alive and dist_player > 0.2 and not laser_busy:
		var probe_len: float = clampf(dist_player, 3.0, 12.0)
		var front: Node3D = _shape_cast_blocker(dir_player * probe_len)
		if front != null:
			var d: Node3D = _resolve_destructible(front)
			if d != null and not _is_destructible_destroyed(d):
				blocking_obstacle = d
			else:
				_forward_blocker_hard = true
	if blocking_obstacle != null and (not is_instance_valid(blocking_obstacle) or _is_destructible_destroyed(blocking_obstacle)):
		blocking_obstacle = null

	# Start the blast once off cooldown, when the player is in reach or when a
	# destructible obstacle is in the way (so it doubles as demolition). Waits
	# for any live laser so the two big attacks never stack their telegraphs.
	if not _blast_charging and _blast_cd <= 0.0 and not laser_busy and player_alive:
		var player_in_reach: bool = dist_player <= _blast_radius() * 1.15
		if player_in_reach or blocking_obstacle != null:
			_start_blast_charge()

	# ---- Decide facing, movement and look target ----
	var want_vx: float = 0.0
	var want_vz: float = 0.0
	var has_look_target: bool = false
	var desired_yaw: float = _yaw
	var obs_live: bool = blocking_obstacle != null and is_instance_valid(blocking_obstacle) and not _is_destructible_destroyed(blocking_obstacle)
	if laser_busy:
		# Plant the feet and ease the body turn to a stop so the anchored
		# jump-rope sweep stays smooth and predictable in world space. The
		# head still tracks the player so the boss feels alive.
		if player_alive:
			_head_yaw_target = clampf(angle_difference(_yaw, atan2(dir_player.x, dir_player.z)), -0.55, 0.55)
			_head_pitch_target = _look_down_pitch(dist_player)
		else:
			_head_yaw_target = 0.0
			_head_pitch_target = 0.22
		_yaw_vel *= exp(-7.0 * delta)
		if absf(_yaw_vel) < 0.0005:
			_yaw_vel = 0.0
		_yaw = wrapf(_yaw + _yaw_vel * delta, -PI, PI)
		rotation.y = _yaw
	elif obs_live and player_alive:
		# Blocked by a destructible: stop, face it and shoot it down.
		var obs_point: Vector3 = _get_obstacle_aim_point(blocking_obstacle)
		var to_obs: Vector3 = obs_point - global_position
		to_obs.y = 0.0
		if to_obs.length_squared() > 0.01:
			desired_yaw = atan2(to_obs.x, to_obs.z)
		has_look_target = true
		_head_yaw_target = 0.0
		_head_pitch_target = 0.24
	elif player_alive:
		desired_yaw = atan2(dir_player.x, dir_player.z)
		has_look_target = true
		# Head leads into turns while the torso catches up.
		var head_dir_err: float = angle_difference(_yaw, desired_yaw)
		_head_yaw_target = clampf(head_dir_err, -0.55, 0.55)
		_head_pitch_target = _look_down_pitch(dist_player)

		if not _blast_charging:
			# Always steer straight at the player: intact layer-1 structures
			# physically stop the capsule (move_and_slide); destructibles in
			# the way are detected above and shot down before advancing.
			if dir_player.length_squared() > 0.001:
				# Smooth distance falloff + facing gate; the velocity spring
				# below handles the actual acceleration/deceleration curl.
				var facing: float = clampf(1.0 - (absf(angle_difference(_yaw, desired_yaw)) - 0.12) / 1.0, 0.0, 1.0)
				var dist_factor: float = clampf((dist_player - CHASE_MIN_DISTANCE) / 2.5, 0.0, 1.0)
				var want_speed: float = CHASE_SPEED * dist_factor * facing
				# Agile back-step: if the player crowds inside the stand-off
				# ring, yield ground smoothly instead of standing still and
				# letting them hug the legs. Stops the moment they stop pushing.
				var closing: float = 0.0
				if player is CharacterBody3D:
					closing = -(player as CharacterBody3D).velocity.dot(dir_player)
				if closing > BACKSTEP_CLOSING_MIN and dist_player < BACKSTEP_TRIGGER_DIST:
					var crowd: float = clampf((BACKSTEP_TRIGGER_DIST - dist_player) / 1.3, 0.0, 1.0)
					var retreat_speed: float = minf(BACKSTEP_SPEED, closing + 1.8) * crowd
					want_speed -= retreat_speed
				want_vx = dir_player.x * want_speed
				want_vz = dir_player.z * want_speed
	else:
		_head_yaw_target = 0.0
		_head_pitch_target = 0.22
		if not _blast_charging:
			_yaw_vel = lerpf(_yaw_vel, 0.0, 1.0 - exp(-4.0 * delta))
		rotation.y = _yaw

	# Critically damped yaw toward the chosen target.
	if has_look_target:
		var yaw_res: Vector2 = _damp_angle(_yaw, desired_yaw, _yaw_vel, YAW_SMOOTH_TIME, delta)
		_yaw = yaw_res.x
		_yaw_vel = yaw_res.y
		rotation.y = _yaw

	# ---- Regular cannon fire (paused while charging the blast, during a
	# laser, or when the player is dead) ----
	if not _blast_charging and not laser_busy and player_alive:
		_shoot_cd -= delta
		if _shoot_cd <= 0.0:
			if obs_live:
				var obs_aim: Vector3 = _get_obstacle_aim_point(blocking_obstacle)
				_fire(obs_aim)
				obstacle_shots += 1
				_shoot_cd = OBSTACLE_SHOOT_INTERVAL
			elif _has_line_of_sight():
				_fire()
				_shoot_cd = SHOOT_INTERVAL
				if _phase2:
					# Overclocked: three-round bursts at a higher cadence.
					if _burst_left <= 0:
						_burst_left = 2
					else:
						_burst_left -= 1
					_shoot_cd = 0.16 if _burst_left > 0 else SHOOT_INTERVAL * 0.6
			else:
				_shoot_cd = 0.3

	# Smooth planar velocity (acceleration and braking).
	var dvx: Vector2 = _damp(velocity.x, want_vx, _vx_vel, VELOCITY_SMOOTH_TIME, delta)
	_vx_vel = dvx.y
	velocity.x = clampf(dvx.x, -VELOCITY_MAX_SPEED, VELOCITY_MAX_SPEED)
	var dvz: Vector2 = _damp(velocity.z, want_vz, _vz_vel, VELOCITY_SMOOTH_TIME, delta)
	_vz_vel = dvz.y
	velocity.z = clampf(dvz.x, -VELOCITY_MAX_SPEED, VELOCITY_MAX_SPEED)

	_walk_safe_reset_pose_layers()
	move_and_slide()

	# Safety net: if the boss somehow falls out of the world, put it back.
	if global_position.y < -30.0:
		global_position = Vector3(0.0, 1.0, -38.0)
		velocity = Vector3.ZERO
		_last_anim_pos = global_position
		_vx_vel = 0.0
		_vz_vel = 0.0


# ---------------------------------------------------------------------------
# Procedural animation controller
# ---------------------------------------------------------------------------

## Critically damped smoothing (same shape as Unity's SmoothDamp). Returns
## Vector2(new_value, new_velocity).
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


## Angle-aware damped spring; target is wrapped to the shortest arc.
func _damp_angle(current: float, target: float, vel: float, smooth_time: float, delta: float) -> Vector2:
	var diff: float = angle_difference(current, target)
	var res: Vector2 = _damp(0.0, diff, vel, smooth_time, delta)
	return Vector2(wrapf(current + res.x, -PI, PI), res.y)


func _update_animation(delta: float) -> void:
	if not _anim_initialized:
		_last_anim_pos = global_position
		_anim_initialized = true

	# Actual measured planar ground speed drives stride cadence/amplitude.
	var pos: Vector3 = global_position
	var planar_delta := Vector2(pos.x - _last_anim_pos.x, pos.z - _last_anim_pos.z)
	var instant_speed: float = planar_delta.length() / maxf(delta, 0.0001)
	_last_anim_pos = pos
	_actual_speed = lerpf(_actual_speed, instant_speed, 1.0 - exp(-10.0 * delta))
	var speed_ratio: float = clampf(_actual_speed / CHASE_SPEED, 0.0, 1.25)

	# Smoothly fade gait amplitude in/out around a small dead zone.
	var blend_target: float = clampf((_actual_speed - 0.12) / 1.25, 0.0, 1.0)
	_pose_blend = lerpf(_pose_blend, blend_target, 1.0 - exp(-8.0 * delta))
	if _pose_blend < 0.0005 and blend_target <= 0.0:
		_pose_blend = 0.0

	# Stride rate proportional to actual travel speed (radians per metre).
	_phase += delta * minf(_actual_speed, CHASE_SPEED * 1.15) * PHASE_PER_METER
	if _phase > TAU * 1024.0:
		_phase = fmod(_phase, TAU)

	# Weighty footstep events (dust + low thud + distant rumble) each half stride.
	var step_index: int = int(floor(_phase / PI))
	if step_index != _last_step_index:
		var jump_steps: int = step_index - _last_step_index
		_last_step_index = step_index
		var steps_audible: bool = state == State.ACTIVE or (state == State.EMERGING and _emerge_t > RISE_TIME + RISE_HOLD)
		if jump_steps > 0 and jump_steps <= 2 and steps_audible and _actual_speed > 1.0 and _pose_blend > 0.28:
			_on_footstep(step_index)

	# Aim brace leads the next shot; recoil kicks on fire and springs back.
	var next_is_left: bool = ((_fire_count + 1) % 2) == 0
	var laser_busy_now: bool = _active_laser != null and is_instance_valid(_active_laser) and not _active_laser.is_queued_for_deletion()
	var bracing: bool = state == State.ACTIVE and not _blast_charging and not laser_busy_now and _is_player_alive() and _shoot_cd > 0.0 and _shoot_cd < AIM_LEAD_TIME
	var aim_l_t: float = 1.0 if (bracing and next_is_left) else 0.0
	var aim_r_t: float = 1.0 if (bracing and not next_is_left) else 0.0
	var r: Vector2 = _damp(_aim_l, aim_l_t, _aim_l_vel, 0.16, delta)
	_aim_l = r.x
	_aim_l_vel = r.y
	r = _damp(_aim_r, aim_r_t, _aim_r_vel, 0.16, delta)
	_aim_r = r.x
	_aim_r_vel = r.y
	r = _damp(_recoil_l, 0.0, _recoil_l_vel, 0.14, delta)
	_recoil_l = r.x
	_recoil_l_vel = r.y
	r = _damp(_recoil_r, 0.0, _recoil_r_vel, 0.14, delta)
	_recoil_r = r.x
	_recoil_r_vel = r.y

	# Hit flinch: a damped spring kicked by damage, never a stepped target.
	r = _damp(_flinch, 0.0, _flinch_vel, 0.24, delta)
	_flinch = clampf(r.x, -0.25, 1.0)
	_flinch_vel = r.y
	# Footstep weight settle (rig sinks slightly, then recovers).
	r = _damp(_step_impact, 0.0, _step_impact_vel, 0.30, delta)
	_step_impact = clampf(r.x, -1.0, 1.0)
	_step_impact_vel = r.y
	# Laser brace pose weight follows the live laser effect smoothly.
	var laser_alive: bool = _active_laser != null and is_instance_valid(_active_laser) and not _active_laser.is_queued_for_deletion()
	var laser_target: float = 1.0 if (laser_alive and not _dead) else 0.0
	r = _damp(_laser_pose, laser_target, _laser_pose_vel, 0.36, delta)
	_laser_pose = clampf(r.x, 0.0, 1.0)
	_laser_pose_vel = r.y
	# Glow hand-over from emergence power-up to combat glow.
	var glow_blend_target: float = 1.0 if state == State.ACTIVE else 0.0
	_active_blend = lerpf(_active_blend, glow_blend_target, 1.0 - exp(-4.0 * delta))
	if absf(_active_blend - glow_blend_target) < 0.0008:
		_active_blend = glow_blend_target

	# Whole-body weight throw: anticipation pull-back while charging the blast
	# / flinching, forward lunge on release and cannon recoil.
	var lunge_target: float = 0.0
	if state == State.ACTIVE:
		lunge_target = -0.12 * _blast_visual_charge + 0.22 * clampf(_blast_kick, 0.0, 1.0) - 0.10 * clampf(_flinch, 0.0, 1.0) + 0.05 * _laser_pose - 0.05 * (_aim_l + _aim_r)
	r = _damp(_lunge_z, lunge_target, _lunge_z_vel, 0.16, delta)
	_lunge_z = clampf(r.x, -0.3, 0.35)
	_lunge_z_vel = r.y

	# Back-step read: motion opposite the facing direction plants the mech on
	# its heels with deeper knee flex (reads as a deliberate agile retreat).
	var fwd_vec := Vector2(sin(_yaw), cos(_yaw))
	var vel_planar := Vector2(velocity.x, velocity.z)
	var backstep_target: float = 1.0 if (state == State.ACTIVE and _actual_speed > 0.7 and vel_planar.dot(fwd_vec) < -0.5) else 0.0
	_backstep_blend = lerpf(_backstep_blend, backstep_target, 1.0 - exp(-9.0 * delta))
	if _backstep_blend < 0.001 and backstep_target <= 0.0:
		_backstep_blend = 0.0

	# Pivot stomp: when turning in place (tracking a strafing player), plant a
	# heavy foot every ~65 degrees of turn so the giant never feels like it is
	# pirouetting weightlessly.
	if state == State.ACTIVE and not _dead and _pose_blend < 0.35 and absf(_yaw_vel) > 0.32:
		_turn_stomp_accum += absf(_yaw_vel) * delta
		if _turn_stomp_accum >= 1.15:
			_turn_stomp_accum = 0.0
			var turn_side: int = 1 if _yaw_vel > 0.0 else -1
			var turn_step_parity: int = 0 if turn_side > 0 else 1
			_on_footstep(turn_step_parity, 0.72)
	else:
		_turn_stomp_accum = maxf(0.0, _turn_stomp_accum - delta * 1.5)

	_compute_pose_targets(speed_ratio)
	for j in J.COUNT:
		var res: Vector2 = _damp(_j_cur[j], _j_target[j], _j_vel[j], JOINT_SMOOTH_TIMES[j], delta)
		_j_cur[j] = res.x
		_j_vel[j] = res.y
	_apply_pose()


func _on_footstep(step_index: int, strength: float = 1.0) -> void:
	var side: float = -1.0 if (step_index % 2) == 0 else 1.0
	# Weight settle impulse: the damped `_step_impact` spring turns this into a
	# soft rig dip + torso nod on each plant.
	_step_impact_vel = clampf(_step_impact_vel - 2.2 * strength, -4.5, 0.0)
	# Foot plants are authored in rig-local units, so scale to world space.
	var foot_world: Vector3 = global_transform * Vector3(2.05 * side * RIG_SCALE, 0.06, 0.35 * RIG_SCALE)
	if _foot_dust != null:
		_foot_dust.global_position = Vector3(foot_world.x, global_position.y + 0.10, foot_world.z)
		_foot_dust.restart()
		_foot_dust.emitting = true
	if _step_audio != null and _step_audio.stream != null:
		_step_audio.pitch_scale = randf_range(0.42, 0.54)
		_step_audio.volume_db = -1.0 + 3.0 * (1.0 - strength)
		_step_audio.play()
	if player != null and is_instance_valid(player) and player is Node3D and player.has_method(&"add_camera_shake_trauma"):
		var dist: float = (player as Node3D).global_position.distance_to(global_position)
		if dist < 40.0:
			var amount: float = lerpf(0.20, 0.025, clampf(dist / 40.0, 0.0, 1.0)) * strength
			player.rpc(&"add_camera_shake_trauma", amount)


func _compute_pose_targets(speed_ratio: float) -> void:
	var b: float = _pose_blend
	var s: float = sin(_phase)
	var c: float = cos(_phase)
	var breathe: float = sin(_t * 1.35)
	var idle: float = 1.0 - b

	# ---- Legs: walking gait with knee lift during swing and ankle roll ----
	var hip_amp: float = 0.36 * b
	var hip_l: float = -hip_amp * s
	var hip_r: float = hip_amp * s
	var swing_l: float = maxf(0.0, c)
	var swing_r: float = maxf(0.0, -c)
	var knee_l: float = (0.10 + 0.70 * pow(swing_l, 1.3)) * b
	var knee_r: float = (0.10 + 0.72 * pow(swing_r, 1.3)) * b
	# Ankles roughly keep the foot parallel to the floor, with a toe-off flick.
	var ankle_l: float = -(hip_l + knee_l) * 0.78 + 0.12 * maxf(0.0, -s) * b
	var ankle_r: float = -(hip_r + knee_r) * 0.78 + 0.12 * maxf(0.0, s) * b

	# Blast telegraph: plant a wide split stance and crouch slightly.
	var charge: float = _blast_visual_charge
	var kick: float = _blast_kick
	if charge > 0.0001:
		hip_l += -0.15 * charge
		hip_r += 0.15 * charge
		knee_l += 0.25 * charge
		knee_r += 0.25 * charge
		ankle_l = -(hip_l + knee_l) * 0.78
		ankle_r = -(hip_r + knee_r) * 0.78
	# Footstep weight settle: knees flex a touch as the rig sinks.
	var step: float = _step_impact
	if absf(step) > 0.0001:
		knee_l += -0.12 * step
		knee_r += -0.12 * step
		ankle_l = -(hip_l + knee_l) * 0.78
		ankle_r = -(hip_r + knee_r) * 0.78

	_j_target[J.HIP_L] = hip_l
	_j_target[J.HIP_R] = hip_r
	_j_target[J.KNEE_L] = knee_l
	_j_target[J.KNEE_R] = knee_r
	_j_target[J.ANKLE_L] = ankle_l
	_j_target[J.ANKLE_R] = ankle_r

	# ---- Arms: opposite the legs, slight outward splay, bent elbows ----
	var arm_swing: float = 0.30 * b
	var arm_l_x: float = arm_swing * s
	var arm_r_x: float = -arm_swing * s
	var elbow_l: float = 0.12 + 0.22 * b * maxf(0.0, -s)
	var elbow_r: float = 0.12 + 0.22 * b * maxf(0.0, s)
	var splay: float = 0.07 + 0.03 * b + 0.012 * breathe * idle

	# Brace toward the player when about to fire, then kick with recoil.
	arm_l_x += -0.15 * _aim_l + 0.30 * _recoil_l
	arm_r_x += -0.15 * _aim_r + 0.30 * _recoil_r
	elbow_l += 0.06 * _aim_l - 0.07 * _recoil_l
	elbow_r += 0.06 * _aim_r - 0.07 * _recoil_r
	# Blast telegraph: raise both cannons outward with a charge tremble, then
	# thrust forward on release (kick impulse).
	if charge > 0.0001 or kick > 0.0001:
		var tremble: float = sin(_t * 38.0) * 0.022 * charge
		arm_l_x += -0.52 * charge + tremble - 0.32 * kick
		arm_r_x += -0.52 * charge - tremble - 0.32 * kick
		elbow_l += 0.34 * charge - 0.16 * kick
		elbow_r += 0.34 * charge - 0.16 * kick

	# Laser telegraph/sweep: left shoulder lifts toward the emitter mount while
	# the torso and head lean slightly toward the charging beam.
	var laser: float = _laser_pose
	arm_l_x += 0.14 * laser
	elbow_l += 0.16 * laser

	_j_target[J.SHOULDER_L_X] = arm_l_x
	_j_target[J.SHOULDER_R_X] = arm_r_x
	_j_target[J.SHOULDER_L_Z] = -splay - 0.03 * _aim_l - 0.55 * charge - 0.16 * laser
	_j_target[J.SHOULDER_R_Z] = splay + 0.03 * _aim_r + 0.55 * charge
	_j_target[J.ELBOW_L] = elbow_l
	_j_target[J.ELBOW_R] = elbow_r

	# ---- Torso: forward lean with speed, counter-rotation, turn lean ----
	var turn_lean: float = clampf(_yaw_vel * 0.035, -0.075, 0.075)
	var total_recoil: float = _recoil_l + _recoil_r
	var flinch: float = clampf(_flinch, 0.0, 1.0)
	var backstep: float = _backstep_blend
	_j_target[J.TORSO_PITCH] = 0.018 + 0.028 * breathe * idle + 0.10 * b * clampf(speed_ratio, 0.0, 1.0) - 0.03 * total_recoil - 0.14 * charge + 0.10 * kick + _emerge_torso_bias - 0.10 * flinch - 0.03 * step + 0.02 * laser - 0.07 * backstep
	_j_target[J.TORSO_ROLL] = -0.055 * c * b + turn_lean + 0.03 * flinch * sin(_t * 38.0) + 0.03 * laser
	_j_target[J.TORSO_YAW] = 0.09 * s * b - 0.02 * (_recoil_l - _recoil_r) - 0.07 * laser
	_j_target[J.TORSO_Y] = 0.018 * sin(_t * 2.7) * b - 0.14 * flinch

	# ---- Head: look toward the player, damped micro-sway at idle ----
	_j_target[J.HEAD_YAW] = _head_yaw_target + 0.018 * sin(_t * 0.7) * idle
	_j_target[J.HEAD_PITCH] = _head_pitch_target + 0.02 * breathe * idle - clampf(_yaw_vel * 0.02, -0.04, 0.04) + 0.10 * charge + 0.05 * kick + 0.15 * flinch + 0.05 * laser

	# ---- Rig: weight shift over the stance leg, bob, roll ----
	# At double support both hips are at their extremes, so the pelvis sinks by
	# roughly L * (1 - cos(hip angle)); this keeps both feet near the floor.
	var bob: float = -LEG_LENGTH * (1.0 - cos(hip_amp * absf(s))) * 0.92 + 0.03 * b * cos(2.0 * _phase)
	# Back-stepping sits the chassis lower on bent knees; the crouch is added
	# to both knees/ankles so the feet stay planted.
	if backstep > 0.001:
		knee_l += 0.10 * backstep
		knee_r += 0.10 * backstep
		ankle_l = -(hip_l + knee_l) * 0.78
		ankle_r = -(hip_r + knee_r) * 0.78
		_j_target[J.KNEE_L] = knee_l
		_j_target[J.KNEE_R] = knee_r
		_j_target[J.ANKLE_L] = ankle_l
		_j_target[J.ANKLE_R] = ankle_r
	_j_target[J.RIG_Y] = bob + idle * 0.025 * breathe + _emerge_rig_y - 0.30 * charge + 0.06 * kick + 0.55 * step - 0.10 * backstep
	_j_target[J.RIG_X] = 0.22 * c * b + clampf(_yaw_vel * 0.035, -0.06, 0.06) + 0.05 * laser
	_j_target[J.RIG_ROLL] = 0.018 * c * b + _emerge_roll + clampf(_yaw_vel * 0.014, -0.03, 0.03)
	_j_target[J.RIG_PITCH] = 0.0


func _apply_pose() -> void:
	if _torso == null:
		return
	_leg_l.rotation.x = _j_cur[J.HIP_L]
	_leg_r.rotation.x = _j_cur[J.HIP_R]
	_knee_l.rotation.x = _j_cur[J.KNEE_L]
	_knee_r.rotation.x = _j_cur[J.KNEE_R]
	_ankle_l.rotation.x = _j_cur[J.ANKLE_L]
	_ankle_r.rotation.x = _j_cur[J.ANKLE_R]

	_arm_l.rotation.x = _j_cur[J.SHOULDER_L_X]
	_arm_r.rotation.x = _j_cur[J.SHOULDER_R_X]
	_arm_l.rotation.z = _j_cur[J.SHOULDER_L_Z]
	_arm_r.rotation.z = _j_cur[J.SHOULDER_R_Z]
	_elbow_l.rotation.x = _j_cur[J.ELBOW_L]
	_elbow_r.rotation.x = _j_cur[J.ELBOW_R]

	_torso.rotation.x = _j_cur[J.TORSO_PITCH]
	_torso.rotation.z = _j_cur[J.TORSO_ROLL]
	_torso.rotation.y = _j_cur[J.TORSO_YAW]
	_torso.position.y = 9.0 + _j_cur[J.TORSO_Y]

	_head.rotation.y = _j_cur[J.HEAD_YAW]
	_head.rotation.x = _j_cur[J.HEAD_PITCH]

	_rig.position = Vector3(_j_cur[J.RIG_X], _j_cur[J.RIG_Y], _lunge_z)
	_rig.rotation.z = _j_cur[J.RIG_ROLL]
	_rig.rotation.x = _j_cur[J.RIG_PITCH]


# ---------------------------------------------------------------------------
# Glow / combat
# ---------------------------------------------------------------------------

func _update_glow() -> void:
	var charge: float = clampf(_blast_visual_charge, 0.0, 1.0)

	# Emergence power-up profile (k clamps at 1 once the rise completes).
	var em_k: float = 0.0
	if _emerge_t > RISE_TIME * 0.75:
		em_k = clampf((_emerge_t - RISE_TIME * 0.75) / (RISE_TIME * 0.25 + RISE_HOLD), 0.0, 1.0)
	var em_flicker: float = 0.65 + 0.35 * sin(_t * 43.0)
	var em_eye: float = (2.0 + 5.0 * em_k) * em_flicker
	var em_core: float = 1.0 + 3.0 * em_k
	var em_light: float = 2.5 * em_k * em_flicker

	# Combat profile + escalating battle-damage heat. At full integrity the
	# armor circuitry idles comparatively clean; as hits accumulate the seams,
	# vents, optics and reactor run hotter and flicker (rage below ~25% hp).
	var pulse: float = 0.5 + 0.5 * sin(_t * 6.0)
	var charge_flicker: float = 0.75 + 0.25 * sin(_t * 36.0)
	var hp_ratio: float = clampf(float(health) / float(maxi(HITS_TO_KILL, 1)), 0.0, 1.0)
	var damage_heat: float = clampf((1.0 - hp_ratio) * 1.35, 0.0, 1.0)
	var rage: float = clampf((1.0 - hp_ratio - 0.55) / 0.45, 0.0, 1.0)
	var rage_flicker: float = 1.0 + 0.10 * rage * sin(_t * 23.0)
	var ac_eye: float = (6.5 + 2.0 * pulse + _hit_flash * 5.0 + _fight_pulse() + 4.5 * charge * charge_flicker + 3.6 * damage_heat) * rage_flicker
	var ac_core: float = (4.0 + 1.5 * pulse + _hit_flash * 5.0 + 7.5 * charge * charge_flicker + 5.5 * damage_heat) * rage_flicker
	var ac_light: float = (2.6 + 0.8 * pulse + _hit_flash * 3.0 + 2.0 * charge + 1.4 * damage_heat) * rage_flicker

	# Smoothly hand over from the emergence profile to combat once ACTIVE.
	var w: float = clampf(_active_blend, 0.0, 1.0)
	var eye_energy: float = lerpf(em_eye, ac_eye, w)
	var core_energy: float = lerpf(em_core, ac_core, w)
	var light_energy: float = lerpf(em_light, ac_light, w)
	var base_eye_col: Color = Color(1.0, 0.18, 0.08)
	var base_core_col: Color = Color(1.0, 0.45, 0.1)
	if w > 0.0001:
		var hit_t: float = clampf(_hit_flash, 0.0, 1.0)
		var eye_col: Color = base_eye_col.lerp(Color(1.0, 0.85, 0.75), hit_t)
		var core_col: Color = base_core_col.lerp(Color(1.0, 0.9, 0.8), hit_t)
		var eye_ac: Color = eye_col.lerp(Color(1.0, 0.78, 0.28), clampf(charge * 0.85, 0.0, 1.0))
		var core_ac: Color = core_col.lerp(Color(1.0, 0.86, 0.4), charge)
		# Damaged / enraged optics run hotter (gold -> white-hot); charge still
		# pushes toward the blast yellow-white.
		var heat_eye: Color = Color(1.0, 0.62, 0.22).lerp(Color(1.0, 0.94, 0.78), rage)
		var heat_core: Color = Color(1.0, 0.58, 0.16).lerp(Color(1.0, 0.88, 0.5), rage)
		eye_ac = eye_ac.lerp(heat_eye, clampf(damage_heat * 0.42, 0.0, 1.0))
		core_ac = core_ac.lerp(heat_core, clampf(damage_heat * 0.46, 0.0, 1.0))
		_eye_mat.emission = base_eye_col.lerp(eye_ac, w)
		_core_mat.emission = base_core_col.lerp(core_ac, w)
	else:
		_eye_mat.emission = base_eye_col
		_core_mat.emission = base_core_col
	_eye_mat.emission_energy_multiplier = eye_energy
	_core_mat.emission_energy_multiplier = core_energy
	_eye_light.light_energy = light_energy
	var hf: float = clampf(_hit_flash, 0.0, 1.0) * 0.6
	var seam_base: float = 0.62 + 0.58 * damage_heat + 0.12 * rage
	var seam_k: float = lerpf(em_k, seam_base + charge * 2.2, w)
	for m in _armor_mats:
		m.set_shader_parameter(&"hit_flash", hf)
	_body_mat.set_shader_parameter(&"seam_energy", 0.95 * seam_k)
	_joint_mat.set_shader_parameter(&"seam_energy", 0.42 * seam_k)
	_vent_mat.emission_energy_multiplier = lerpf(0.6 + 2.0 * em_k, (1.55 + 0.7 * pulse + 4.2 * damage_heat + 5.2 * charge) * rage_flicker, w)
	# Chest integrity lights shift from crimson to hot amber as the chassis is
	# worn down (purely visual; the screen HUD owns the detailed readout).
	_bar_on_mat.emission = Color(1.0, 0.2, 0.08).lerp(Color(1.0, 0.46, 0.12), clampf(damage_heat * 0.7, 0.0, 1.0))
	_muzzle_light.light_energy = _muzzle_t * 14.0
	if _hit_light != null:
		_hit_light.light_energy = clampf(_hit_flash, 0.0, 1.0) * 11.0
	_update_charge_fx(charge)


func _update_charge_fx(charge: float) -> void:
	if _charge_orb == null or _blast_light == null:
		return
	if charge > 0.005:
		var flicker: float = 0.78 + 0.22 * sin(_t * 36.0)
		_charge_orb.visible = true
		# Keep the growing orb readable as a hot core instead of clipping to a
		# white screen-filling blob on the 25 m chassis.
		_charge_orb.scale = Vector3.ONE * (0.3 + 1.55 * charge) * (0.9 + 0.1 * flicker)
		_charge_orb_mat.emission_energy_multiplier = 2.4 + 7.5 * charge * flicker
		_charge_orb_mat.albedo_color = Color(1.0, 0.62, 0.28, 0.30 * charge * flicker)
		_blast_light.light_energy = 11.0 * charge * charge * flicker
		_blast_light.omni_range = 22.0 + 14.0 * charge
		if _blast_ring != null:
			_blast_ring.visible = _blast_charging
			var progress := clampf(_blast_charge_t / _blast_telegraph(), 0.0, 1.0)
			# Keep the danger boundary fixed; brightness conveys time to release.
			_blast_ring.scale = Vector3(_blast_radius(), 1.0, _blast_radius())
			_blast_ring_mat.albedo_color = Color(1.0, 0.48, 0.16, 0.26 + 0.46 * progress)
			_blast_ring_mat.emission_energy_multiplier = 3.0 + 6.0 * progress
	else:
		_charge_orb.visible = false
		_blast_light.light_energy = 0.0
		if _blast_ring != null:
			_blast_ring.visible = false


func _fight_pulse() -> float:
	# Extra eye flare right before the cannons fire.
	var windup: float = clampf(1.0 - _shoot_cd / 0.5, 0.0, 1.0)
	return windup * 3.0 * (0.6 + 0.4 * sin(_t * 30.0))


func _has_line_of_sight() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	if _self_exclude.is_empty():
		_self_exclude.append(get_rid())
	var from: Vector3 = get_lock_point()
	var to: Vector3 = player.global_position + Vector3(0.0, 1.2, 0.0)
	if _los_query == null:
		_los_query = PhysicsRayQueryParameters3D.new()
		_los_query.collision_mask = 1
		_los_query.exclude = _self_exclude
	_los_query.from = from
	_los_query.to = to
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(_los_query)
	return hit.is_empty()


func _fire(target_override = null) -> void:
	var use_override: bool = target_override != null
	if not use_override and (player == null or not is_instance_valid(player)):
		return
	var parent_node: Node = _get_effect_parent()
	if parent_node == null:
		return

	_fire_count += 1
	_fire_left = (_fire_count % 2) == 0
	var tip: Marker3D = _tip_l if _fire_left else _tip_r
	var origin: Vector3 = tip.global_position
	var target_pos: Vector3
	var lead := Vector3.ZERO
	var spread: Vector3
	if use_override:
		# Aimed demolition shot at a blocking obstacle: tight spread, no lead.
		var override_vec: Vector3 = target_override
		target_pos = override_vec
		spread = Vector3(randf_range(-0.05, 0.05), randf_range(-0.04, 0.04), randf_range(-0.05, 0.05))
	else:
		target_pos = player.global_position + Vector3(0.0, 1.1, 0.0)
		var dist: float = origin.distance_to(target_pos)
		if player is CharacterBody3D:
			var lf: float = BOSS_LEAD_FACTOR
			var d: Node = _dir()
			if d != null:
				lf = d.lead_factor()
				lead += d.habit_offset(global_position)
			lead += (player as CharacterBody3D).velocity * (dist / BULLET_SPEED) * lf
			lead.y = 0.0
		spread = Vector3(randf_range(-0.9, 0.9), randf_range(-0.4, 0.5), randf_range(-0.9, 0.9))
	var aim_point: Vector3 = target_pos + lead
	var dir: Vector3 = ((aim_point + spread) - origin).normalized()
	# Never fire backwards through our own body.
	if dir.dot(global_transform.basis.z) < 0.25:
		dir = (target_pos - origin).normalized()

	var bullet: Node3D = BulletScene.instantiate()
	bullet.set("shooter", self)
	bullet.set("player_owned", false)
	# bullet.gd advances along -basis.z, which includes the root visual scale
	# (2.4x). Compensate the speed so boss rounds actually travel at
	# BULLET_SPEED in world space (matching the lead calculation and keeping
	# them dodgeable) while keeping the bigger visual / tuned hit radius.
	bullet.set("bullet_speed", BULLET_SPEED / BULLET_VISUAL_SCALE)
	parent_node.add_child(bullet)
	bullet.global_transform = Transform3D(Basis.IDENTITY, origin)
	bullet.look_at(origin + dir, Vector3.UP)
	bullet.scale = Vector3.ONE * BULLET_VISUAL_SCALE
	if bullet.has_method(&"add_collision_exception_with"):
		bullet.add_collision_exception_with(self)

	_muzzle_light.global_position = origin
	_muzzle_t = 1.0
	if _fire_left:
		_recoil_l = 1.0
		_recoil_l_vel = 0.0
	else:
		_recoil_r = 1.0
		_recoil_r_vel = 0.0
	if _shoot_audio.stream != null:
		_shoot_audio.play()
	_play_sfx(&"boss_shoot", -6.0, randf_range(0.95, 1.06))


## Called by player bullets (`collider.hit.rpc()` in bullet.gd).
@rpc("call_local")
func hit() -> void:
	if not multiplayer.is_server():
		return
	if _dead or state != State.ACTIVE:
		return
	var d: Node = _dir()
	health -= d.boss_damage_mult() if d != null else 1
	if d != null:
		d.register_boss_hit()
	if not _phase2 and health <= HITS_TO_KILL / 2 and health > 0:
		_phase2 = true
		if d != null:
			d.enter_phase2()
	_hit_flash = 1.0
	# Smooth flinch: velocity impulse into the damped `_flinch` spring rather
	# than a stepped pose target, so rapid hits stack without popping.
	_flinch_vel = clampf(_flinch_vel - 9.0, -20.0, 0.0)
	_flinch = clampf(_flinch - 0.04, -0.25, 1.0)
	_update_health_bar()
	if _hit_sparks != null and _torso != null:
		_hit_sparks.global_position = _torso.global_transform * Vector3(randf_range(-1.4, 1.4), randf_range(1.2, 3.6), 2.0)
		_hit_sparks.restart()
		_hit_sparks.emitting = true
	if _hit_audio.stream != null:
		_hit_audio.pitch_scale = randf_range(0.92, 1.08)
		_hit_audio.play()
	if health <= 0:
		# Death overrides the threshold lines: only the death line speaks.
		_die()
		return
	# One-time threshold lines. Rage (<=25%) supersedes hurt (<=60%) if both
	# thresholds are crossed on the same hit.
	if not _vo_rage_done and health <= VOICE_RAGE_THRESHOLD:
		_vo_rage_done = true
		_vo_hurt_done = true
		_request_voice_priority(&"boss_rage", VOICE_LEN_RAGE, 2, 5.0)
	elif not _vo_hurt_done and health <= VOICE_HURT_THRESHOLD:
		_vo_hurt_done = true
		_request_voice_priority(&"boss_hurt", VOICE_LEN_HURT, 1, 4.0)


func _play_sfx(sfx_name: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var ga: Node = _get_game_audio()
	if ga != null and ga.has_method(&"play_sfx"):
		ga.call(&"play_sfx", sfx_name, volume_db, pitch)


# ---------------------------------------------------------------------------
# Boss voice-over (defensive: silently no-ops when GameAudio has no boss voice)
# ---------------------------------------------------------------------------

func _get_game_audio() -> Node:
	if _game_audio != null and is_instance_valid(_game_audio) and _game_audio.is_inside_tree():
		return _game_audio
	_game_audio = null
	if not is_inside_tree():
		return null
	_game_audio = get_tree().root.get_node_or_null(^"GameAudio")
	return _game_audio


func _can_voice() -> bool:
	return is_inside_tree() and not _dead and state != State.DORMANT and state != State.DEAD


func _is_player_alive() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var dead_flag: Variant = player.get(&"_dead")
	if dead_flag is bool and (dead_flag as bool):
		return false
	if player.has_method(&"is_alive"):
		var alive_res: Variant = player.call(&"is_alive")
		if alive_res is bool and not (alive_res as bool):
			return false
	return true


## Requests a voice line from GameAudio. Returns true only if the line was
## actually handed off (so callers only start cooldowns / consume flags then).
func _speak_voice(line: StringName, est_len: float, ignore_busy: bool = false) -> bool:
	if not _can_voice():
		return false
	if not ignore_busy and _voice_busy_t > 0.0:
		return false
	var ga: Node = _get_game_audio()
	if ga == null or not ga.has_method(&"play_boss_voice"):
		return false
	ga.call(&"play_boss_voice", line)
	_voice_busy_t = maxf(est_len, 0.1)
	return true


func _clear_pending_voice() -> void:
	_voice_pending = &""
	_voice_pending_len = 0.0
	_voice_pending_ttl = 0.0
	_voice_pending_pri = 0


## Queues a priority line (hurt/rage) so it waits for the current line to end
## instead of talking over it. Higher priority replaces lower; a newer line of
## equal priority replaces the older pending one.
func _request_voice_priority(line: StringName, est_len: float, priority: int, ttl: float) -> void:
	if not _can_voice():
		return
	if _voice_busy_t <= 0.0:
		_clear_pending_voice()
		_speak_voice(line, est_len, true)
		return
	if _voice_pending != &"" and priority < _voice_pending_pri:
		return
	if _voice_pending != &"" and priority == _voice_pending_pri and _voice_pending_ttl > ttl:
		return
	_voice_pending = line
	_voice_pending_len = est_len
	_voice_pending_ttl = ttl
	_voice_pending_pri = priority


func _update_voice(delta: float) -> void:
	if _voice_busy_t > 0.0:
		_voice_busy_t = maxf(0.0, _voice_busy_t - delta)
	if _voice_pending == &"":
		return
	if not _can_voice() or not _is_player_alive():
		_clear_pending_voice()
		return
	_voice_pending_ttl = maxf(0.0, _voice_pending_ttl - delta)
	if _voice_pending_ttl <= 0.0:
		_clear_pending_voice()
		return
	if _voice_busy_t <= 0.0 and state == State.ACTIVE:
		var line: StringName = _voice_pending
		var line_len: float = _voice_pending_len
		_clear_pending_voice()
		_voice_busy_t = 0.0
		_speak_voice(line, line_len, true)


func _on_became_active() -> void:
	# Spawn line: once, on the transition out of emergence, only if the player
	# is actually alive; clears any stale pacing so it is never skipped.
	if _dir() != null:
		_director.on_fight_start()
	if not _vo_spawn_done:
		_vo_spawn_done = true
		if not _is_player_alive():
			return
		_clear_pending_voice()
		_voice_busy_t = 0.0
		_speak_voice(&"boss_spawn", VOICE_LEN_SPAWN, true)


func _voice_on_laser() -> void:
	# Taunt on the 1st, 3rd, 5th... laser (every other sweep) and never closer
	# than VOICE_LASER_MIN_GAP; skipped silently if another line is speaking.
	if not _can_voice() or not _is_player_alive():
		return
	if (laser_count % 2) != 1:
		return
	if _t - _voice_laser_last_t < VOICE_LASER_MIN_GAP:
		return
	if _speak_voice(&"boss_laser", VOICE_LEN_LASER):
		_voice_laser_last_t = _t


func _voice_on_blast() -> void:
	if not _can_voice() or not _is_player_alive():
		return
	if (_t - _voice_blast_last_t) < VOICE_BLAST_MIN_GAP:
		return
	if _speak_voice(&"boss_blast", VOICE_LEN_BLAST):
		_voice_blast_last_t = _t


func _voice_on_death() -> void:
	if _vo_death_done:
		return
	_vo_death_done = true
	_clear_pending_voice()
	_voice_busy_t = VOICE_LEN_DEATH
	if not is_inside_tree():
		return
	var ga: Node = _get_game_audio()
	if ga != null and ga.has_method(&"play_boss_voice"):
		ga.call(&"play_boss_voice", &"boss_death")


func _update_health_bar() -> void:
	var on_segments: int = int(ceil(float(maxi(health, 0)) / float(HITS_TO_KILL) * float(HEALTH_BAR_SEGMENTS)))
	for i in _health_segments.size():
		_health_segments[i].material_override = _bar_on_mat if i < on_segments else _bar_off_mat


func _die() -> void:
	_dead = true
	state = State.DEAD
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	_health_bar.visible = false
	# Cancel any pending blast telegraph / charge visuals and active laser.
	_blast_charging = false
	if _active_laser != null and is_instance_valid(_active_laser):
		_active_laser.queue_free()
	_active_laser = null
	_blast_charge_t = 0.0
	_blast_visual_charge = 0.0
	_blast_kick = 0.0
	blocking_obstacle = null
	_clear_pending_voice()
	if _charge_orb != null:
		_charge_orb.visible = false
	if _blast_light != null:
		_blast_light.light_energy = 0.0
	if _blast_ring != null:
		_blast_ring.visible = false
	if _hit_sparks != null:
		_hit_sparks.emitting = false
	# Death line once, before the collapse; it supersedes any pending line.
	_voice_on_death()
	if _death_audio.stream != null:
		_death_audio.play()
	_play_sfx(&"boss_die", 0.0, 1.0)
	died.emit()
	if player != null and is_instance_valid(player) and player is Node3D and player.has_method(&"add_camera_shake_trauma"):
		player.rpc(&"add_camera_shake_trauma", 0.7)

	# Eyes/core and lights fade out smoothly while the body topples forward.
	var glow_tween := create_tween()
	glow_tween.set_parallel(true)
	glow_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	glow_tween.tween_property(_eye_mat, ^"emission_energy_multiplier", 0.05, 0.7)
	glow_tween.tween_property(_core_mat, ^"emission_energy_multiplier", 0.05, 0.7)
	glow_tween.tween_property(_vent_mat, ^"emission_energy_multiplier", 0.0, 1.2)
	glow_tween.tween_method(func(v: float) -> void:
		_body_mat.set_shader_parameter(&"seam_energy", v)
		_joint_mat.set_shader_parameter(&"seam_energy", v * 0.5), 1.6, 0.0, 1.4)
	glow_tween.tween_property(_eye_light, ^"light_energy", 0.0, 0.6)
	glow_tween.tween_property(_muzzle_light, ^"light_energy", 0.0, 0.25)
	if _hit_light != null:
		glow_tween.tween_property(_hit_light, ^"light_energy", 0.0, 0.25)

	_chain_death_explosions()

	# Collapse away from the player so the 25 m chassis never topples over the
	# third-person camera (which used to black out the screen during the hold
	# and sink phases). If the player is behind the boss, fall forward instead;
	# near the hall end walls the lean angle eases off so limbs stay in-bounds.
	var fall_sign: float = -1.0
	if player != null and is_instance_valid(player) and player is Node3D:
		var to_p_local: Vector3 = global_transform.basis.inverse() * ((player as Node3D).global_position - global_position)
		if to_p_local.z < -0.5:
			fall_sign = 1.0
	var fwd_w: Vector3 = global_transform.basis.z
	fwd_w.y = 0.0
	fwd_w = fwd_w.normalized()
	# A full flat topple lands the chassis below the third-person silhouette (or
	# over the camera); a heavy ~45 degree back-lean keeps the collapsing torso
	# readable above the player silhouette while still settling away from them.
	var fall_angle: float = 0.78
	var fall_dz: float = fwd_w.z * fall_sign
	if absf(fall_dz) > 0.05:
		var z_bound: float = 66.0 if fall_dz > 0.0 else -66.0
		var reach_z: float = clampf((z_bound - global_position.z) / fall_dz, 5.0, 25.0)
		fall_angle = clampf(asin(clampf(reach_z / 25.0, 0.2, 1.0)), 0.4, 0.78)

	# Collapse, settle with fire/smoke, then sink into the floor and clean up.
	var tween := create_tween()
	tween.set_parallel(true)
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_rig, ^"rotation:x", fall_angle * fall_sign, 1.7)
	tween.tween_property(_rig, ^"position:y", -1.9, 1.7)
	tween.chain().tween_interval(1.55)
	tween.chain().tween_property(self, ^"position:y", position.y - RISE_DEPTH, 5.0)
	tween.chain().tween_callback(queue_free)
	set_physics_process(false)


## Staggered fireballs bursting across the chassis as it collapses, ending in
## one big reactor blast.
func _chain_death_explosions() -> void:
	var host: Node = _get_effect_parent()
	if host == null:
		return
	var points: Array[Node3D] = [_torso, _head, _arm_l, _arm_r, _knee_l]
	var tw := create_tween()
	for i in points.size():
		tw.tween_interval(randf_range(0.16, 0.27))
		var n: Node3D = points[i]
		tw.tween_callback(func() -> void:
			if not is_instance_valid(n) or not is_instance_valid(host):
				return
			# Lightweight secondary bursts: no stacked pillars/smoke, dim light
			# and fewer sparks so the collapse stays readable and keeps frame
			# pacing strong on integrated GPUs.
			var fx: Node3D = BlastEffectScript.new()
			fx.set("radius", randf_range(2.8, 4.4))
			fx.set("duration", randf_range(0.55, 0.65))
			fx.set("ground_y", global_position.y + 0.2)
			fx.set("scorch", false)
			fx.set("pillar", false)
			fx.set("smoke", false)
			fx.set("light_mult", 0.16)
			fx.set("sparks_scale", 0.32)
			host.add_child(fx)
			fx.global_position = n.global_position + Vector3(randf_range(-1.2, 1.2), randf_range(-0.8, 0.8), randf_range(-1.2, 1.2)))
	tw.tween_interval(0.22)
	tw.tween_callback(func() -> void:
		if not is_instance_valid(host) or not is_instance_valid(_torso):
			return
		var fx: Node3D = BlastEffectScript.new()
		fx.set("radius", 13.5)
		fx.set("duration", 1.25)
		fx.set("ground_y", global_position.y + 0.2)
		fx.set("scorch", false)
		fx.set("light_mult", 0.95)
		host.add_child(fx)
		fx.global_position = _torso.global_position)


# ---------------------------------------------------------------------------
# Blast + destructible obstacle handling
# ---------------------------------------------------------------------------

func _start_blast_charge() -> void:
	if _blast_charging or _dead or is_instance_valid(_active_laser):
		return
	_blast_charging = true
	_blast_charge_t = 0.0
	# Plant a heavy foot as the chassis anchors for the blast.
	if state == State.ACTIVE and _is_player_alive():
		_on_footstep(_last_step_index + 1, 0.8)
	if _blast_charge_audio.stream != null:
		_blast_charge_audio.play()
	_play_sfx(&"blast_charge", -2.0, 1.0)
	_voice_on_blast()


func _release_blast() -> void:
	if not _blast_charging:
		return
	_blast_charging = false
	_blast_charge_t = 0.0
	_blast_cd = BLAST_COOLDOWN
	_blast_kick = 1.0
	blast_count += 1
	_shoot_cd = 0.75

	# Ground-level center is used for fair distance checks against the player
	# and obstacles; the visual effect is centered on the robot's chest.
	var ground_center: Vector3 = global_position + Vector3(0.0, 1.5, 0.0)
	var radius: float = _blast_radius()
	if _dir() != null:
		_director.pulse(ground_center, Color(1.0, 0.25, 0.05), 1.5)
	var fx_center: Vector3 = _charge_orb.global_position

	var host: Node = _get_effect_parent()
	if host != null:
		var fx: Node3D = BlastEffectScript.new()
		fx.set("radius", radius)
		fx.set("ground_y", global_position.y + 0.2)
		host.add_child(fx)
		fx.global_position = fx_center

	# Heavy AOE damage to the player (player.gd computes falloff/knockback).
	if _is_player_alive() and player.has_method(&"apply_blast_damage"):
		player.rpc(&"apply_blast_damage", BLAST_DAMAGE, ground_center, radius, BLAST_KNOCKBACK)
		var pd: Vector3 = player.global_position - ground_center
		pd.y = 0.0
		var d: Node = _dir()
		if d != null and pd.length() <= radius * 1.4:
			if pd.length() > radius and pd.length() <= radius + 4.0:
				d.perfect_dodge("blast")
			else:
				d.learn_blast_result(pd.length() > radius)

	# Destroy every destructible structure inside the blast radius with a
	# radial impulse away from the blast center. Prefer the datacenter helper;
	# fall back to the legacy damage helper (lethal damage, no partial results).
	var blast_host: Node = _get_effect_parent()
	if blast_host != null and blast_host.has_method(&"destroy_obstacles_in_radius"):
		blast_host.call(&"destroy_obstacles_in_radius", ground_center, radius, ground_center, BLAST_KNOCKBACK)
	else:
		_damage_obstacles_in_blast(ground_center, radius, 100000.0)

	if _blast_fire_audio.stream != null:
		_blast_fire_audio.play()
	_play_sfx(&"blast_fire", 0.0, 1.0)


## Fires the huge anchored jump-rope laser from the boss's own emitter mount:
## starts out to its left, then sweeps through the front to its right. The
## effect node follows the boss transform, telegraphs, applies geometry-aware
## damage and destroys destructibles along the sweeping beam.
func _start_laser_sweep() -> void:
	if _dead or state != State.ACTIVE or not is_inside_tree() or _blast_charging or is_instance_valid(_active_laser):
		return
	var host: Node = _get_effect_parent()
	if host == null:
		return

	var laser: Node3D = LaserEffectScript.new()
	laser.set("boss_node", self)
	laser.set("emitter_local", LASER_EMITTER_LOCAL * RIG_SCALE)
	laser.set("host_node", get_parent())
	laser.set("floor_y", LASER_FLOOR_Y)
	laser.set("damage", LASER_DAMAGE)
	laser.set("target_player", player)
	var d: Node = _dir()
	if d != null:
		laser.set("return_sweep", d.has(&"double_dutch") or _phase2)
		laser.set("return_speed", 1.4 if d.has(&"double_dutch_fast") else 1.0)
		laser.set("sweep_speed", 1.15 if _phase2 else 1.0)
		laser.connect(&"laser_jumped", d.perfect_dodge.bind("laser"))
		laser.connect(&"laser_finished", d.learn_laser_result)
	host.add_child(laser)
	laser.global_position = Vector3.ZERO

	_active_laser = laser
	if d != null:
		d.pulse(global_position, Color(1.0, 0.45, 0.1), 0.8)
	laser.tree_exiting.connect(_on_laser_exiting.bind(laser), CONNECT_ONE_SHOT)
	laser_count += 1
	_voice_on_laser()
	_laser_dir_z = -_laser_dir_z
	_laser_cd = randf_range(LASER_COOLDOWN_MIN, LASER_COOLDOWN_MAX) * (0.7 if _phase2 else 1.0)


func _on_laser_exiting(laser: Node3D) -> void:
	if laser == _active_laser:
		_active_laser = null
		_shoot_cd = maxf(_shoot_cd, LASER_RECOVERY_DELAY)


func _damage_obstacles_in_blast(center: Vector3, radius: float, damage: float) -> void:
	var host: Node = _get_effect_parent()
	# Prefer the datacenter's helper when present; otherwise walk the group.
	if host != null and host.has_method(&"damage_obstacles_in_radius"):
		host.call(&"damage_obstacles_in_radius", center, radius, damage)
		return
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(&"destructible_obstacles"):
		if node == null or not is_instance_valid(node) or not (node is Node3D):
			continue
		if _is_destructible_destroyed(node):
			continue
		var point: Vector3 = _get_obstacle_aim_point(node as Node3D)
		var dx: float = point.x - center.x
		var dz: float = point.z - center.z
		if Vector2(dx, dz).length() <= radius:
			if node.has_method(&"take_damage"):
				node.call(&"take_damage", damage, point)
			elif node.has_method(&"hit"):
				node.call(&"hit")


func _get_effect_parent() -> Node:
	var p: Node = projectile_parent
	if p != null and is_instance_valid(p) and p.is_inside_tree():
		return p
	p = get_parent()
	if p != null and is_instance_valid(p) and p.is_inside_tree():
		return p
	if is_inside_tree():
		var scene: Node = get_tree().current_scene
		if scene != null:
			return scene
		return get_tree().root
	return null


## Sweeps a torso-sized sphere along `motion` (from the boss origin toward the
## path) and returns the first layer-1 body it would hit, or null if clear.
func _shape_cast_blocker(motion: Vector3) -> Node3D:
	if motion.length_squared() < 0.0001 or not is_inside_tree():
		return null
	var world: World3D = get_world_3d()
	if world == null:
		return null
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	if space == null:
		return null
	if _blocker_shape == null or _blocker_query == null:
		_blocker_shape = SphereShape3D.new()
		_blocker_shape.radius = BODY_RADIUS - 0.3
		_blocker_query = PhysicsShapeQueryParameters3D.new()
		_blocker_query.shape = _blocker_shape
		_blocker_query.collision_mask = 1
	var query: PhysicsShapeQueryParameters3D = _blocker_query
	if _self_exclude.is_empty():
		_self_exclude.append(get_rid())
	var start: Vector3 = global_position + Vector3.UP * (BODY_RADIUS + 0.3)
	query.transform = Transform3D(Basis.IDENTITY, start)
	query.motion = motion
	query.collision_mask = 1
	query.exclude = _self_exclude
	var fractions: PackedFloat32Array = space.cast_motion(query)
	if fractions.size() < 2 or fractions[0] >= 0.985:
		return null
	# Step just past the safe fraction into contact, because intersect_shape at
	# the exact touching fraction may report no overlap due to float precision.
	var motion_dir: Vector3 = motion.normalized()
	var probe_pos: Vector3 = start + motion * fractions[0] + motion_dir * 0.12
	query.transform = Transform3D(Basis.IDENTITY, probe_pos)
	query.motion = Vector3.ZERO
	var hits: Array = space.intersect_shape(query, 16)
	var best: Node3D = null
	var best_proj: float = INF
	for hit in hits:
		var collider: Variant = hit.get("collider")
		if collider is Node3D and collider != self:
			var c3d: Node3D = collider as Node3D
			var proj: float = (c3d.global_position - start).dot(motion_dir)
			if proj < best_proj:
				best_proj = proj
				best = c3d
	return best

func _resolve_destructible(node: Object) -> Node3D:
	if not (node is Node):
		return null
	var current: Node = node as Node
	for i in 6:
		if current == null:
			break
		if current.is_in_group(&"destructible_obstacles") and current.has_method(&"take_damage"):
			if current is Node3D:
				return current as Node3D
		current = current.get_parent()
	return null


func _is_destructible_destroyed(node: Node) -> bool:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return true
	if node.has_method(&"is_destroyed"):
		var res: Variant = node.call(&"is_destroyed")
		if res is bool:
			return res as bool
		return bool(res)
	return false


func _get_obstacle_aim_point(obs: Node3D) -> Vector3:
	if obs == null or not is_instance_valid(obs):
		return Vector3.ZERO
	if obs.has_method(&"get_aim_point"):
		var p: Variant = obs.call(&"get_aim_point")
		if p is Vector3:
			return p as Vector3
	if obs.has_method(&"get_center_world"):
		var c: Variant = obs.call(&"get_center_world")
		if c is Vector3:
			return c as Vector3
	# Prefer the center of the obstacle's collision shape (handles wrappers
	# whose origin sits at the base instead of the center).
	var shape_node: Node3D = _find_collision_shape_node(obs)
	if shape_node != null:
		return shape_node.global_position
	return obs.global_position + Vector3(0.0, 1.5, 0.0)


func _find_collision_shape_node(node: Node) -> Node3D:
	if node is CollisionShape3D and (node as CollisionShape3D).shape != null:
		return node as Node3D
	for child in node.get_children():
		var found: Node3D = _find_collision_shape_node(child)
		if found != null:
			return found
	return null


func _find_player() -> Node3D:
	var root: Node = get_tree().root
	return _find_player_recursive(root)


func _find_player_recursive(node: Node) -> Node3D:
	if node is Player:
		return node
	for child in node.get_children():
		var found: Node3D = _find_player_recursive(child)
		if found != null:
			return found
	return null


func is_alive() -> bool:
	return not _dead and (state == State.EMERGING or state == State.ACTIVE)


## World-space chest/torso target for lock-on systems: reactor core centre on
## the torso, so it follows lean, flinch, recoil and death topple.
const PLAYER_HIT_RANGE: float = 18.0


func get_player_hit_range() -> float:
	return PLAYER_HIT_RANGE


## Returns the chest reactor core (primary lock point). On the 25 m chassis the
## chest sits high above the third-person camera's default downward pitch, so
## when the player's camera cannot see the chest yet we slide the lock point
## down the torso's centre axis to the highest point still inside the camera
## frustum. Lock-on can then acquire at practical combat ranges and the lock
## camera sweeps smoothly up to the chest as it tilts; once the chest is in
## view this returns the exact torso core transform again.
func get_lock_point() -> Vector3:
	if _torso == null or not is_instance_valid(_torso) or not _torso.is_inside_tree():
		return global_position + Vector3(0.0, (9.0 + 2.25) * RIG_SCALE, 0.9 * RIG_SCALE)
	var chest: Vector3 = _torso.global_transform * Vector3(0.0, 2.25, 0.9)
	if player == null or not is_instance_valid(player) or not (player is Node3D):
		return chest
	var cam: Camera3D = null
	if player is Player:
		var pi_node: Variant = (player as Player).get("player_input")
		if pi_node != null and is_instance_valid(pi_node):
			var cam_v: Variant = pi_node.get("camera_camera")
			if cam_v is Camera3D:
				cam = cam_v as Camera3D
	elif player.has_method(&"get_lock_camera"):
		var cv: Variant = player.call(&"get_lock_camera")
		if cv is Camera3D:
			cam = cv as Camera3D
	if cam == null or not cam.is_inside_tree() or not cam.is_current():
		return chest
	if not cam.is_position_behind(chest) and cam.is_position_in_frustum(chest):
		return chest
	# Centre-mass anchor near the torso axis (follows torso lean/flinch).
	var low: Vector3 = _torso.global_transform * Vector3(0.0, -5.2, 0.9)
	if cam.is_position_behind(low) or not cam.is_position_in_frustum(low):
		return chest
	# Highest point along [low -> chest] that the camera can actually frame.
	var lo: float = 0.0
	var hi: float = 1.0
	for i in 6:
		var mid: float = (lo + hi) * 0.5
		var p: Vector3 = low.lerp(chest, mid)
		if not cam.is_position_behind(p) and cam.is_position_in_frustum(p):
			lo = mid
		else:
			hi = mid
	return low.lerp(chest, lo)
