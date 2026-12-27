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
## - Feet are planted in world space and stepped to where the body is heading;
##   two-bone IK solves the legs, so soles never slide while walking,
##   retreating or turning.
## - Rig bob/sway, torso counter-rotation, head tracking and forward lean are
##   all layered on top for weight and momentum.

signal died()
## A foot has just taken the weight. The intro camera shakes on it.
signal stomped(at: Vector3, strength: float)

enum State {
	DORMANT,
	EMERGING,
	ACTIVE,
	DEAD,
}

enum J {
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

const Bite = preload("res://effects_shared/bite.gd")
const BlastEffectScript: Script = preload("res://datacenter/boss_blast_effect.gd")
const LaserEffectScript: Script = preload("res://datacenter/boss_laser.gd")
const Comfort = preload("res://effects_shared/comfort.gd")
const Difficulty = preload("res://player/difficulty.gd")
const FxHelpers = preload("res://datacenter/fx_helpers.gd")
const BossVisuals = preload("res://datacenter/boss_visuals.gd")
const Kit = preload("res://effects_shared/android_kit.gd")
const Sculpt = preload("res://datacenter/boss_sculpt.gd")
const Vaults = preload("res://datacenter/vaults.gd")
const Hide = preload("res://datacenter/boss_hide.gd")
const CityFx = preload("res://city/city_swarm_fx.gd")
const Club = preload("res://datacenter/boss_club.gd")
const Fall = preload("res://datacenter/boss_fall.gd")
const Impact = preload("res://datacenter/boss_impact.gd")
const DreadScript = preload("res://datacenter/boss_dread.gd")
const Ward = preload("res://effects_shared/ward.gd")
const Melee = preload("res://datacenter/boss_melee.gd")
const Room = preload("res://datacenter/boss_room.gd")
const HITS_TO_KILL: int = 34
const HEALTH_BAR_SEGMENTS: int = 10
const HIDE: float = 0.21 ## what a shot is worth in the hall. Any more and it was dead before it had done half of what it does

# Entrance: blackout, three heaves up out of the core, eyes, roar, walk out.
# The entrance, in seconds from the core opening.
const CLAW_TIME: float = 3.6 # first hand over the rim, the other a second later
const HAUL_TIME: float = 5.6
const RISE_TIME: float = 8.4 # it is out, on all fours
const LOOK_TIME: float = 8.8 # the head comes round
const GONE_TIME: float = 10.0 # the lamp fails; when it is back, nothing is there
const EYES_TIME: float = 14.3 # it is on the wall
const DROP_TIME: float = 15.4
const ROAR_TIME: float = 16.0
const ACTIVE_TIME: float = 18.6
const CRAWL_DEPTH: float = 20.0
const CRAWL_OUT: float = 5.0
const STEP_OUT_DISTANCE: float = 16.0
const RIG_SCALE: float = 1.75
const BODY_RADIUS: float = 4.3
const POST_ROOM: float = 6.2 ## how much it leaves between the middle of itself and a pillar
const RISE_DEPTH: float = 20.5 * RIG_SCALE

const CHASE_SPEED: float = 5.5
const CHASE_MIN_DISTANCE: float = 10.5
const BACKSTEP_SPEED: float = 7.0
const BACKSTEP_TRIGGER_DIST: float = 8.5
const BACKSTEP_CLOSING_MIN: float = 0.8
const STEP_OUT_CLEAR_RADIUS: float = BODY_RADIUS + 1.0
# Walking through things: legs take racks and crates, shoulders take pillars.
const LEG_REACH: float = BODY_RADIUS + 0.35
const SHOULDER_REACH: float = 6.4
const SHOULDER_Y: float = 19.0

# Huge periodic AOE blast.
const BLAST_RADIUS: float = 17.0
const SWEEP_COOLDOWN: float = 3.4
const BLAST_COOLDOWN: float = 5.4
const BLAST_FIRST_DELAY: float = 2.6
const BLAST_TELEGRAPH_TIME: float = 0.85
const BLAST_DAMAGE: float = 42.0
const BLAST_OBSTACLE_DAMAGE: float = 8.0
const BLAST_KNOCKBACK: float = 22.0

# Sweeping low laser attack (independent timer from the blast).
const LASER_COOLDOWN_MIN: float = 3.5
const LASER_COOLDOWN_MAX: float = 5.5
const LASER_FIRST_DELAY: float = 3.5
const LASER_DAMAGE: float = 30.0
const LASER_FLOOR_Y: float = 0.0
# It lays one arm out along the floor and drags the beam round with the hand.
const LASER_HAND: int = 1 # boss-left, +X
const LASER_REACH: float = 5.5

# Walls. The floor is treated as if it carried on, unrolled, past the foot of
# each side wall: x beyond WALL_X is height up the wall. Feet and hands are
# planted on that unrolled sheet and folded into the hall, so it climbs through
# the corner with some limbs on each surface.
const WALL_X: float = 40.4
const WALL_SPEED: float = 26.0
const LEAP_TIME: float = 0.62
const LAND_DAMAGE: float = 32.0

## How long a line keeps its mouth busy, so that lines never talk over each other.
static func _long(line: StringName) -> float:
	var f: String = "res://audio/voice/%s.wav" % line
	return (load(f) as AudioStream).get_length() + 0.1 if ResourceLoader.exists(f) else 3.5


const VOICE_LASER_MIN_GAP: float = 26.0
const VOICE_BLAST_MIN_GAP: float = 24.0
const VOICE_HURT_THRESHOLD: int = 20 # ~60% of HITS_TO_KILL
const VOICE_RAGE_THRESHOLD: int = 9 # ~25% of HITS_TO_KILL

# Motion tuning.
const YAW_SMOOTH_TIME: float = 0.46 # the head gets there first
const VELOCITY_SMOOTH_TIME: float = 0.38
const VELOCITY_MAX_SPEED: float = 9.0
# Legs, in rig units: hip height, thigh, shin, and ankle height above the sole.
const LEG_K: float = 1.22 # long-legged and long-armed on purpose
const ARM_K: float = 1.2
const THIGH: float = 3.75 * LEG_K
const SHIN: float = 3.65 * LEG_K
const HIP_Y: float = 0.9 + THIGH + SHIN
const TORSO_Y: float = HIP_Y + 0.7
const UPPER_ARM: float = 3.3 * ARM_K
const FOREARM: float = 3.35 * ARM_K # elbow to knuckles
const ANKLE_H: float = 0.9
const SHO := Vector3(2.30, 3.00, -0.05) ## its shoulders, on its chest. Narrow, and they slope
const STANCE_X: float = 2.2 # metres from centre line to each foot

# Per-joint-channel damping times (seconds); see enum J.
const JOINT_SMOOTH_TIMES: Array[float] = [
	0.18, 0.18, 0.22, 0.22, 0.16, 0.16, # shoulders, elbows
	0.24, 0.22, 0.22, 0.20, # torso pitch/roll/yaw/y
	0.26, 0.26, # head yaw/pitch
	0.12, 0.22, 0.24, 0.30, # rig y, x, roll, pitch
]

var state: State = State.DORMANT
var health: int = HITS_TO_KILL
var _chip: float = 0.0 # the part of a hit that is less than one
var ward: Ward ## shut, when all you do is hold the triggers
var player: Node3D = null
var projectile_parent: Node = null

var _dead: bool = false
## Out of its hall: no racks, no walls, a round floor. It is fought again at the end.
const OUT_THERE: float = 24.0
var open: bool = false
var middle := Vector3.ZERO
var _t: float = 0.0
var _emerge_t: float = 0.0
var _emerge_origin: Vector3 = Vector3.ZERO
var _hit_flash: float = 0.0
var _find_player_cd: float = 0.0

# Blast state (also readable for tests/debugging).
var blast_count: int = 0
var _hunted: bool = false
var _hunt_owed: float = 0.0 ## how long that has been coming
var _melee: Melee ## the arm along the floor, and the jump
var smashed: int = 0
var _blast_cd: float = 0.0
var _blast_charging: bool = false
var _blast_charge_t: float = 0.0
var _blast_visual_charge: float = 0.0
var _blast_kick: float = 0.0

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

# Feet live in world space. A planted foot does not move until it is lifted.
class Foot:
	var pos := Vector3.ZERO
	var yaw := 0.0
	var from := Vector3.ZERO
	var from_yaw := 0.0
	var to := Vector3.ZERO
	var t := 1.0 # 0..1 while swinging, 1 = planted
	var since := 1.0 # seconds since it landed
	var h := 0.0 # how high what it stands on is
	var h0 := 0.0
	var over := 0.0 # what it has to be lifted over on the way
	var strain := 0.0 # past 1 it cannot reach where it is planted
	var swing := 0.0 # which way the elbow or the knee is turned
	var push := Vector3.ZERO
	var palm := 2.3
	var tuck := 0.0 # the shoulder pulled in
	var was := Vector3.ZERO
var _feet: Array[Foot] = [Foot.new(), Foot.new()]
var _last_foot: int = 1
var _double_support: float = 0.0
var _planar_vel := Vector2.ZERO
var _step_weight: float = 0.0
var _bow: float = 0.0
var _roar: float = 0.0
var _tilt: float = 0.0
var _tilt_vel: float = 0.0
var _tilt_target: float = 0.0
var _tilt_cd: float = 4.0
var _gaze: SpotLight3D
var _dread: DreadScript
var _club: Club
const HEAD_REST := Vector3(0.0, 5.95, 0.95) ## on its chest
const NECK: int = 9
var _hide := Hide.new() ## behind a rack wall, looking
var _crane := Vector3.ZERO ## how far its head is from where it belongs
var _neck: Array[Node3D] = []
var _shine: float = 0.0 ## his lamp in its eyes
var _room := Room.new() ## what is in the way, and how to get past it
var _arch: float = 0.0 ## extra height in a jump, for what is under it
var _hid: float = 0.0 ## how long there has been a pillar between you
var _owed: float = 0.0 ## how long it has been waiting to get at a pillar
var _plates_off: int = 0
var _bare: Array[MeshInstance3D] = [] ## what came off, to go back on
var _crouch: float = 0.0
var _j_show: PackedFloat32Array = PackedFloat32Array() # the pose on screen
var _show_cd: float = 0.0
var _gaze_yaw: float = 0.0 # where the head points, in the world
var _gaze_pitch: float = 0.2
var _spin_left: float = 0.0
var _tilt_max: float = 0.7
var _hands: Array[Foot] = [Foot.new(), Foot.new()]
var _crawl: float = 0.0
var _limp: float = 0.0
var _sculpt: Sculpt
var _mats: Dictionary = {}
var _bone_mat: ShaderMaterial
var _fingers: Array = [[], []] # per hand: [base, middle, tip] joints, thumb last
var _finger_kick: PackedFloat32Array = PackedFloat32Array()
var _jaw: Node3D
var _mandibles: Array[Node3D] = []
var _jaw_open: float = 0.0
var _danglers: Array[Node3D] = []
var _dangle := Vector3.ZERO
var _twist: float = 0.0
var _mount: Node3D # carries the rig; tilts it onto the wall
var _col: CollisionShape3D
var _col_chest: CollisionShape3D
var _walled: bool = false # position is `_flat`, moved by hand
var _airborne: bool = false
var _flat := Vector3.ZERO
var _frame := Transform3D.IDENTITY
var _wall_phase: int = 0 # 0 none, 1 climbing, 2 perched, 3 leaping
var _wall_t: float = 0.0
var _wall_side: float = 1.0
var _wall_to := Vector3.ZERO
var _wall_runs: int = 0
var _wall_hits: int = 0
var _knocked: bool = false
var _hitch_t: float = 0.0
var _leap_from := Transform3D.IDENTITY
var _lean: float = 0.0
var _grab_t: float = 0.0
var _skull_mat: ShaderMaterial
var _perched_top: bool = false
var _perch_t: float = 0.0
var _lift: float = 0.0 # how far it is up on the rack walls
const FACE_SHOT: float = 0.55
var _face_t: float = -1.0 # -1 = not running
var _face_cam: Camera3D
var _face_light: OmniLight3D
var _claw_db: float = 0.0
var _gouges: Array[Decal] = []
var _gouge_i: int = 0
static var _gouge_tex: Array[Texture2D] = []
var _neck_cd: float = 0.0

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
var _rear: float = 0.0 ## nose up, in the shaft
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
var _health_bar: Node3D
var _health_segments: Array[MeshInstance3D] = []
var _eye_light: OmniLight3D
var _charge_orb: MeshInstance3D
var _charge_orb_mat: StandardMaterial3D
var _blast_light: OmniLight3D
var _blast_ring: MeshInstance3D
var _blast_ring_mat: StandardMaterial3D
var _hit_light: OmniLight3D
var _hit_sparks: GPUParticles3D
var _step_audio: AudioStreamPlayer3D
var _claw_audio: AudioStreamPlayer3D
var _smash_query: PhysicsShapeQueryParameters3D

var _body_mat: ShaderMaterial
var _armor_mat: ShaderMaterial
var _joint_mat: ShaderMaterial
var _vent_mat: StandardMaterial3D
var _armor_mats: Array[ShaderMaterial] = []
var _chest: Node3D
var _chest_off: Node3D
var _spine := Vector3.ZERO
var _spine_vel := Vector3.ZERO
var _joint_plain: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _bar_on_mat: StandardMaterial3D
var _bar_off_mat: StandardMaterial3D

var _death_audio: AudioStreamPlayer3D
var _hit_audio: AudioStreamPlayer3D
var _blast_charge_audio: AudioStreamPlayer3D
var _blast_fire_audio: AudioStreamPlayer3D


func _ready() -> void:
	_room.b = self
	_hide.b = self
	_dread = DreadScript.new()
	_dread.name = "Dread"
	add_child(_dread)
	_club = Club.new()
	_club.name = "Club"
	_club.b = self
	_club.top_level = true
	add_child(_club)
	_melee = Melee.new()
	_melee.name = "Melee"
	add_to_group(&"fights")
	add_to_group(&"aimed_at")
	_melee.b = self
	_melee.top_level = true
	add_child(_melee)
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
	_j_show = _j_cur.duplicate()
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
	capsule.height = 17.0 * RIG_SCALE
	col.shape = capsule
	_col = col
	col.position = Vector3.UP * capsule.height * 0.5
	add_child(col)
	# On all fours the chest and head are well out in front of the hips.
	_col_chest = CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 4.0
	_col_chest.shape = ball
	_col_chest.disabled = true
	add_child(_col_chest)

	# The same dead skin as its face, all the way down. Cable where there were tendons, and wrapping.
	_body_mat = Kit.material(Color(0.030, 0.028, 0.027), Color(0.022, 0.020, 0.019), Color(0.10, 0.025, 0.012), 0.5, 0.80, 0.0)
	_joint_mat = Kit.material(Color(0.050, 0.046, 0.043), Color(0.036, 0.032, 0.029), Color(0.10, 0.025, 0.012), 0.4, 0.78, 0.0)
	_bone_mat = ShaderMaterial.new()
	_bone_mat.shader = preload("res://datacenter/skull.gdshader")
	_bone_mat.set_shader_parameter(&"grain", 0.62)
	_bone_mat.set_shader_parameter(&"tone", 1.12)
	_bone_mat.set_shader_parameter(&"wet", 0.2)
	_bone_mat.set_shader_parameter(&"rim_gain", 0.035)
	var nail := ShaderMaterial.new()
	nail.shader = _bone_mat.shader
	nail.set_shader_parameter(&"tone", 0.42)
	nail.set_shader_parameter(&"wet", 0.4)
	_armor_mat = ShaderMaterial.new()
	_armor_mat.shader = preload("res://datacenter/wrap.gdshader")
	_joint_plain = _make_mat(Color(0.026, 0.023, 0.021), 0.0, 0.9)
	_armor_mats = [_body_mat, _armor_mat, _joint_mat, _bone_mat, nail]
	_mats = {"bone": _bone_mat, "sinew": _joint_mat, "vein": _body_mat, "plate": _armor_mat, "nail": nail}
	_sculpt = Sculpt.new()
	for m in _armor_mats:
		m.set_shader_parameter("rim_color", Color(0.4, 0.55, 0.8))
		m.set_shader_parameter("rim_energy", 0.12)
		m.set_shader_parameter("clearcoat_amount", 0.0)
		m.set_shader_parameter("wear", 0.95)
	_vent_mat = _make_glow_mat(Color(1.0, 0.32, 0.08), 2.5)
	_eye_mat = _make_glow_mat(Color(1.0, 0.18, 0.08), 0.05)
	_core_mat = _make_glow_mat(Color(1.0, 0.45, 0.1), 0.05)
	_bar_on_mat = _make_glow_mat(Color(1.0, 0.2, 0.08), 4.0)
	_bar_off_mat = _make_mat(Color(0.05, 0.05, 0.06), 0.2, 0.8)

	_rig = Node3D.new()
	_rig.name = "Rig"
	_rig.scale = Vector3.ONE * RIG_SCALE
	_mount = Node3D.new()
	_mount.name = "Mount"
	add_child(_mount)
	_mount.add_child(_rig)

	# ---- Legs (hip -> knee -> ankle pivots, origin of the boss is at its feet) ----
	_leg_l = _build_leg(-1.05, "LegL")
	_leg_r = _build_leg(1.05, "LegR")

	# ---- Pelvis ----
	_sculpt.add(Kit.loft([Kit.ring(-1.7, 0.35, 0.30), Kit.ring(-1.2, 0.95, 0.62), Kit.ring(-0.5, 1.28, 0.78), Kit.ring(0.1, 1.20, 0.74), Kit.ring(0.6, 0.90, 0.60)], 20), _armor_mat, _rig, Transform3D(Basis.IDENTITY, Vector3(0, TORSO_Y, 0)))

	# ---- Torso pivot ----
	_torso = Node3D.new()
	_torso.name = "Torso"
	_torso.position = Vector3(0.0, TORSO_Y, 0.0)
	_rig.add_child(_torso)
	_chest = Node3D.new()
	_chest.name = "Chest"
	_chest.position = Vector3(0.0, 1.4, 0.0)
	_torso.add_child(_chest)
	_chest_off = Node3D.new()
	_chest_off.position = Vector3(0.0, -1.4, 0.0)
	_chest.add_child(_chest_off)
	_build_ribcage()

	# ---- Head (own pivot so it can track the player smoothly) ----
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = HEAD_REST
	_head.scale = Vector3.ONE * 1.3
	_chest_off.add_child(_head)
	_build_neck()
	_skull_mat = ShaderMaterial.new()
	_skull_mat.shader = preload("res://datacenter/skull.gdshader")
	_armor_mats.append(_skull_mat)
	# A long bare skull with hardly any face at the bottom of it.
	var rings: Array = [
		Kit.ring(0.10, 0.20, 0.30, 0.34), Kit.ring(0.26, 0.31, 0.40, 0.34), Kit.ring(0.46, 0.38, 0.50, 0.27), Kit.ring(0.68, 0.46, 0.60, 0.17),
		Kit.ring(0.88, 0.47, 0.64, 0.12), Kit.ring(1.06, 0.55, 0.74, 0.07), Kit.ring(1.35, 0.63, 0.83, -0.02), Kit.ring(1.70, 0.67, 0.86, -0.10),
		Kit.ring(2.05, 0.62, 0.79, -0.18), Kit.ring(2.34, 0.48, 0.61, -0.24), Kit.ring(2.53, 0.29, 0.37, -0.28), Kit.ring(2.61, 0.08, 0.10, -0.30)]
	_loft(rings, _skull_mat, _head, Vector3.ZERO, Vector3.UP)
	var pitch := StandardMaterial3D.new()
	pitch.albedo_color = Color(0.004, 0.003, 0.003)
	pitch.roughness = 1.0
	pitch.metallic_specular = 0.05
	for side in [-1.0, 1.0]:
		# Eyes much too small for the holes they are in, and lids it cannot be bothered to lift.
		var at := Vector3(0.235 * side, 0.82 + 0.025 * side, 0.63)
		var socket := _add_sphere(0.215, at + Vector3(0, 0, -0.01), pitch, _head)
		socket.scale = Vector3(1.0, 1.05, 0.72)
		socket.rotation.z = 0.25 * side
		var pupil := _add_sphere(0.085 if side < 0.0 else 0.072, at + Vector3(0, -0.035, 0.105), _eye_mat, _head)
		pupil.scale.z = 0.7
		_add_sphere(0.020, at + Vector3(0.008 * side, -0.050, 0.168), pitch, _head)
		var lid := MeshInstance3D.new()
		var cap := SphereMesh.new()
		cap.radius = 0.150
		cap.height = 0.150
		cap.is_hemisphere = true
		cap.radial_segments = 24
		cap.rings = 8
		lid.mesh = cap
		lid.material_override = _skull_mat
		lid.position = at + Vector3(0, -0.012 if side < 0.0 else -0.040, 0.045)
		lid.rotation = Vector3(0.30, 0.0, -0.30 * side)
		_head.add_child(lid)
		# Heavy brow, sagging outwards, and the bag under the eye.
		_sculpt.path([Vector3(0.05 * side, 1.03, 0.80), Vector3(0.22 * side, 1.10, 0.82), Vector3(0.42 * side, 0.96, 0.66), Vector3(0.50 * side, 0.74, 0.46)], 0.075, 0.035, _skull_mat, _head, 1.0, 0.0, 0.15)
		_sculpt.path([Vector3(0.10 * side, 0.66, 0.79), Vector3(0.25 * side, 0.60, 0.80), Vector3(0.41 * side, 0.70, 0.66)], 0.040, 0.02, _skull_mat, _head, 1.0, 0.0, 0.2)
		# The second pair, shut a long time.
		_sculpt.path([Vector3(0.14 * side, 1.40, 0.79), Vector3(0.25 * side, 1.37, 0.77), Vector3(0.35 * side, 1.42, 0.69)], 0.022, 0.012, _joint_plain, _head)
		# Skin over the cheekbone, and nothing under it.
		var hollow := _add_sphere(0.20, Vector3(0.40 * side, 0.36, 0.38), pitch, _head)
		hollow.scale = Vector3(0.45, 1.25, 0.95)
		_sculpt.path([Vector3(0.52 * side, 0.74, 0.18), Vector3(0.47 * side, 0.60, 0.50), Vector3(0.20 * side, 0.50, 0.80)], 0.075, 0.035, _skull_mat, _head, 1.0, 0.0, 0.2)
		_sculpt.path([Vector3(0.055 * side, 0.66, 0.81), Vector3(0.035 * side, 0.48, 0.83)], 0.040, 0.018, _joint_plain, _head)
		# Side mandible, folded in against the jaw.
		var hinge := Node3D.new()
		hinge.position = Vector3(0.40 * side, 0.38, 0.28)
		_head.add_child(hinge)
		_mandibles.append(hinge)
		_sculpt.path([Vector3.ZERO, Vector3(0.07 * side, -0.30, 0.17), Vector3(0.01 * side, -0.56, 0.33), Vector3(-0.09 * side, -0.70, 0.44)], 0.070, 0.010, _skull_mat, hinge, 1.0, 0.0, 0.2)
	# A hole where the lower face should be, and the teeth it still has.
	var pit := StandardMaterial3D.new()
	pit.albedo_color = Color(0.006, 0.002, 0.002)
	pit.roughness = 0.9
	pit.metallic_specular = 0.1
	var maw := _add_sphere(0.30, Vector3(0.0, 0.10, 0.52), pit, _head)
	maw.scale = Vector3(0.95, 1.15, 0.90)
	_sculpt.path([Vector3(-0.31, 0.27, 0.50), Vector3(-0.19, 0.34, 0.76), Vector3(0, 0.36, 0.85), Vector3(0.19, 0.34, 0.76), Vector3(0.31, 0.27, 0.50)], 0.060, 0.060, _skull_mat, _head, 1.0, 0.0, 0.2)
	for k in 11:
		var tx: float = (float(k) - 5.0) * 0.050
		var long: float = 0.21 + 0.10 * sin(float(k) * 2.4) - 0.20 * absf(tx)
		var tz: float = 0.86 - 2.4 * tx * tx
		if k == 3 or k == 8:
			continue
		_blade(long, 0.026, 0.024, 0.0, _bone_mat, _head, Vector3(tx, 0.35 - 0.5 * tx * tx, tz), Vector3(tx * 1.08, 0.35 - long, tz + 0.03))
	_jaw = Node3D.new()
	_jaw.position = Vector3(0.0, 0.30, 0.12)
	_head.add_child(_jaw)
	# Small, and hung on wrong.
	_sculpt.path([Vector3(-0.36, 0.08, 0.05), Vector3(-0.29, -0.30, 0.38), Vector3(0.02, -0.46, 0.64), Vector3(0.29, -0.28, 0.38), Vector3(0.36, 0.08, 0.05)], 0.085, 0.085, _skull_mat, _jaw, 1.0, 0.0, 0.1)
	_sculpt.path([Vector3(-0.16, -0.42, 0.58), Vector3(0.02, -0.56, 0.66), Vector3(0.18, -0.41, 0.58)], 0.07, 0.07, _skull_mat, _jaw, 1.0, 0.0, 0.1)
	for k in 10:
		var tx: float = (float(k) - 4.5) * 0.052
		var long: float = 0.20 + 0.08 * sin(float(k) * 3.1 + 1.0) - 0.25 * absf(tx)
		if k == 6:
			continue
		var root := Vector3(tx, -0.40 + 0.55 * absf(tx), 0.65 - 1.0 * absf(tx))
		_blade(long, 0.024, 0.022, 0.0, _bone_mat, _jaw, root, root + Vector3(tx * 0.05, long, 0.03))
	# The furnace seen down its throat.
	var throat := _add_sphere(0.16, Vector3(0.0, 0.12, 0.30), _vent_mat, _head)
	throat.scale = Vector3(1.0, 1.0, 0.7)
	_build_strands()
	_build_drapes()

	# The stare: a red beam on whatever the head is tracking.
	_gaze = SpotLight3D.new()
	_gaze.name = "Gaze"
	_gaze.position = Vector3(0.0, 0.7, 1.1)
	_gaze.rotation.y = PI
	_gaze.light_color = Color(1.0, 0.06, 0.03)
	_gaze.light_energy = 0.0
	_gaze.spot_range = 70.0
	# Narrow: a line drawn through the smoke to you, never a red wall in front of it.
	_gaze.spot_angle = 4.5
	_gaze.spot_attenuation = 0.5
	_gaze.shadow_enabled = false
	_gaze.light_volumetric_fog_energy = 0.9
	_head.add_child(_gaze)

	# ---- Arms with cannons (shoulder -> elbow pivots) ----
	_arm_l = _build_arm(-SHO.x, "ArmL")
	_arm_r = _build_arm(SHO.x, "ArmR")

	# ---- Health bar floating above the head ----
	_health_bar = Node3D.new()
	_health_bar.name = "HealthBar"
	# Float the bar across the lower chest / abdomen just under the reactor
	# core instead of at the very top of the 25 m chassis: the old spot above
	# the head sat outside the default camera frame during combat, while the
	# collar height covered the boss's face in wide shots.
	_health_bar.position = Vector3(0.0, TORSO_Y + 0.6, 2.5)
	_health_bar.visible = false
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
	_eye_light.position = Vector3(0.0, 0.8, 1.6)
	_eye_light.light_color = Color(1.0, 0.25, 0.12)
	_eye_light.light_energy = 0.0
	_eye_light.omni_range = 24.0
	_eye_light.omni_attenuation = 1.4
	_eye_light.shadow_enabled = false
	_head.add_child(_eye_light)
	_build_gouges()
	_claw_db = _claw_audio.volume_db if _claw_audio != null else 0.0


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
	_chest_off.add_child(_charge_orb)

	_blast_light = OmniLight3D.new()
	_blast_light.name = "BlastChargeLight"
	_blast_light.position = Vector3(0.0, 2.8, 3.6)
	_blast_light.light_color = Color(1.0, 0.6, 0.22)
	_blast_light.light_energy = 0.0
	_blast_light.omni_range = 22.0
	_blast_light.omni_attenuation = 1.0
	_blast_light.shadow_enabled = false
	_chest_off.add_child(_blast_light)

	_sculpt.flush()
	_death_audio = _make_audio("res://audio/sfx/warden_die.wav", 40.0)
	_hit_audio = _make_audio("res://audio/sfx/boss_hit2.wav", 22.0)
	_blast_charge_audio = _make_audio("res://audio/sfx/warden_inhale.wav", 50.0)
	_blast_fire_audio = _make_audio("res://audio/sfx/warden_burst.wav", 60.0)
	_step_audio = _make_audio("res://audio/sfx/warden_step.wav", 34.0)
	_load_thumps()
	_claw_audio = _make_audio("res://audio/sfx/warden_claw1.wav", 34.0)
	var claws := AudioStreamRandomizer.new()
	for i in 3:
		claws.add_stream(i, load("res://audio/sfx/warden_claw%d.wav" % (i + 1)))
	claws.random_pitch = 1.15
	_claw_audio.stream = claws
	_claw_audio.max_polyphony = 4
	_hit_audio.max_polyphony = 3 # one hit does not cut the last one off
	for p: AudioStreamPlayer3D in [_hit_audio, _blast_fire_audio]:
		p.bus = &"Boom"
	for p: AudioStreamPlayer3D in [_death_audio, _blast_charge_audio, _step_audio, _claw_audio]:
		p.bus = &"Dread"

	# Reusable FX nodes (persistent, restarted on events) for frame pacing.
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

	_smash_query = PhysicsShapeQueryParameters3D.new()
	_smash_query.shape = CylinderShape3D.new()
	_smash_query.collision_mask = 1
	_self_exclude.clear()
	_self_exclude.append(get_rid())
	_smash_query.exclude = _self_exclude


## Overclock director (time/FX), owned by the datacenter.
var _director: Node = null
var _phase2: bool = false


func _dir() -> Node:
	if _director == null or not is_instance_valid(_director):
		var host: Node = get_parent()
		_director = host.get(&"director") as Node if host != null else null
	return _director


func _blast_radius() -> float:
	# There is nothing out there to get behind.
	return 12.5 if open else BLAST_RADIUS


func _blast_telegraph() -> float:
	var t: float = (1.25 if open else BLAST_TELEGRAPH_TIME) * (0.85 if _phase2 else 1.0)
	# Quicker than this nobody gets out of it.
	return maxf(t * Difficulty.warn(), minf(t, 0.68))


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
func _loft(rings: Array, mat: Material, parent: Node, from: Vector3, to: Vector3, fwd: Vector3 = Vector3(0, 0, 1)) -> MeshInstance3D:
	return Kit.part(parent, Kit.loft(rings, 26), mat, Kit.along(from, from + (to - from).normalized(), fwd))


func _blade(length: float, w: float, d: float, curve: float, mat: Material, parent: Node3D, from: Vector3, to: Vector3) -> void:
	_sculpt.blade(length, w, d, curve, mat, parent, from, to)


func _shell(rings: Array, arc: float, mat: Material, parent: Node, from: Vector3, to: Vector3, fwd: Vector3 = Vector3(0, 0, 1)) -> MeshInstance3D:
	for r in rings:
		r[4] = 1.0
		r[5] = 0.0
	return Kit.part(parent, Kit.shell(rings, arc, 0.08), mat, Kit.along(from, from + (to - from).normalized(), fwd))


const STRAND = preload("res://datacenter/strand.gdshader")
var _strands: Array = [] # [material, node, out along it, where that was, lag at the middle, lag at the tip]
var _strand_t: float = 0.0
var _strand_go: float = 1.0
var _drag := Vector3.ZERO

## What hair it has: three long ones and a few thin ones beside them. They stream and
## curl all the time, in no wind, as if it stood under water. When they slow, it is about to move.
func _build_strands() -> void:
	var tube: ArrayMesh = _tube()
	for q: Array in [
		[Vector3(0.05, 2.50, -0.30), Vector3(0.10, 1.0, -0.25), 6.4, 0.050], [Vector3(-0.62, 1.28, -0.12), Vector3(-1.0, 0.35, -0.20), 5.8, 0.045], [Vector3(0.62, 1.20, -0.12), Vector3(1.0, 0.22, -0.20), 5.5, 0.045],
		[Vector3(-0.10, 2.44, -0.42), Vector3(-0.45, 1.0, -0.40), 4.2, 0.030], [Vector3(0.16, 2.40, -0.40), Vector3(0.60, 0.9, -0.45), 3.8, 0.030],
		[Vector3(-0.56, 1.42, -0.30), Vector3(-1.0, 0.62, -0.45), 3.6, 0.028], [Vector3(0.56, 1.36, -0.30), Vector3(1.0, 0.55, -0.45), 3.9, 0.028]]:
		_strand(tube, _head, q[0], q[1], q[2], q[3], 0.0)


const DRAPE = preload("res://datacenter/drape.gdshader")
var _drape_mat: ShaderMaterial
var _drape_pull := Vector3.ZERO
var _drape_was := Vector3.INF
var _drape_floor: float = 0.0


## What it is hung with, from the shoulders and round the hips, down past where its legs
## would be. Standing still there is no telling what is in there.
func _build_drapes() -> void:
	_drape_mat = ShaderMaterial.new()
	_drape_mat.shader = DRAPE
	_armor_mats.append(_drape_mat)
	var rng: RandomNumberGenerator = _sculpt.rng
	var hips: Array = []
	for ring in 2:
		for k in 15:
			var a: float = TAU * (float(k) + 0.5 * float(ring)) / 15.0
			var o := Vector3(sin(a) * (1.22 - 0.10 * ring), 0.0, cos(a) * (0.80 - 0.10 * ring))
			hips.append([Vector3(o.x, TORSO_Y + 0.1 + rng.randf_range(-0.5, 0.25), o.z), Vector3(cos(a), 0, -sin(a)), rng.randf_range(8.8, 10.8) - 1.2 * ring, rng.randf_range(0.30, 0.46)])
	_drape(_rig, hips)
	var top: Array = []
	for side in [-1.0, 1.0]:
		for k in 6:
			# Along the slope of the shoulder, before and behind.
			var t: float = (float(k) + 0.5) / 6.0
			for z in [1.0, -1.0]:
				if z > 0.0 and k < 2:
					continue
				top.append([Vector3(lerpf(0.25, 2.0, t) * side, lerpf(4.20, 3.15, t), lerpf(0.66, 0.70, t) * z), Vector3(1.0, 0, -0.25 * side * z), rng.randf_range(3.5, 8.0) if z > 0.0 else rng.randf_range(8.0, 12.0), rng.randf_range(0.20, 0.36)])
	_drape(_chest_off, top)


func _drape(on: Node3D, strips: Array) -> void:
	const LONG: int = 26
	const ACROSS: int = 4
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for q: Array in strips:
		var first: int = verts.size()
		var ph: float = _sculpt.rng.randf() * 6.0
		for i in LONG + 1:
			for j in ACROSS + 1:
				verts.append(q[0])
				norms.append((q[1] as Vector3).normalized())
				uvs.append(Vector2(float(j) / float(ACROSS), float(i) / float(LONG)))
				uv2.append(Vector2(float(q[2]) * RIG_SCALE, ph))
				cols.append(Color(float(q[3]) * RIG_SCALE, 1.0 if (q[0] as Vector3).z > 0.1 else 0.0, 0))
		for i in LONG:
			for j in ACROSS:
				var a: int = first + i * (ACROSS + 1) + j
				idx.append_array([a, a + 1, a + ACROSS + 1, a + 1, a + ACROSS + 2, a + ACROSS + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = _drape_mat
	n.custom_aabb = AABB(Vector3.ONE * -16.0, Vector3.ONE * 32.0)
	on.add_child(n)


func _hang(delta: float) -> void:
	if _drape_mat == null or not is_inside_tree():
		return
	var at: Vector3 = _torso.global_position
	var went: Vector3 = (at - _drape_was) / maxf(delta, 0.001) if _drape_was != Vector3.INF and at.distance_to(_drape_was) < 6.0 else Vector3.ZERO
	_drape_was = at
	_drape_pull = _drape_pull.lerp((-went * 0.028).limit_length(0.62), 1.0 - exp(-3.0 * delta))
	var low: float = -60.0 if _room.shaft else _room.surf(at) if absf(at.x) < WALL_X else 0.0
	_drape_floor = low if absf(low - _drape_floor) > 30.0 else lerpf(_drape_floor, low, 1.0 - exp(-10.0 * delta))
	_drape_mat.set_shader_parameter(&"clock", _strand_t)
	_drape_mat.set_shader_parameter(&"ground", _drape_floor)
	_drape_mat.set_shader_parameter(&"pull", _drape_pull)
	_drape_mat.set_shader_parameter(&"knee_l", _knee_l.global_position)
	_drape_mat.set_shader_parameter(&"knee_r", _knee_r.global_position)
	_drape_mat.set_shader_parameter(&"hips", at.y)
	_drape_mat.set_shader_parameter(&"ahead", Vector3(sin(_yaw), 0.0, cos(_yaw)))
	_drape_mat.set_shader_parameter(&"upright", (1.0 - _crawl) if not _walled and not _airborne else 0.0)


func _strand(tube: ArrayMesh, on: Node3D, at: Vector3, way: Vector3, long: float, wide: float, rag: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = STRAND
	m.set_shader_parameter(&"dir", way.normalized())
	m.set_shader_parameter(&"len", long)
	m.set_shader_parameter(&"wide", wide)
	m.set_shader_parameter(&"flatness", rag)
	m.set_shader_parameter(&"sway", 0.24 if rag > 0.0 else 0.31)
	m.set_shader_parameter(&"phase", float(_strands.size()) * 1.9)
	if rag > 0.0:
		m.set_shader_parameter(&"sheath", Color(0.20, 0.185, 0.165))
	var n := MeshInstance3D.new()
	n.mesh = tube
	n.material_override = m
	n.position = at
	n.custom_aabb = AABB(Vector3.ONE * -long * 1.6, Vector3.ONE * long * 3.2)
	on.add_child(n)
	_strands.append([m, n, way.normalized() * long * 0.5, Vector3.INF, Vector3.ZERO, Vector3.ZERO])


## Round and round in UV.x, along it in UV.y. The shader puts it where it goes.
static func _tube() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in 33:
		for j in 7:
			verts.append(Vector3.ZERO)
			norms.append(Vector3.UP)
			uvs.append(Vector2(float(j) / 6.0, float(i) / 32.0))
	for i in 32:
		for j in 6:
			var a: int = i * 7 + j
			idx.append_array([a, a + 1, a + 7, a + 1, a + 8, a + 7])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _drift_strands(delta: float) -> void:
	var tight: bool = _melee != null and _melee.on() or _swipe_t >= 0.0 or _dead or _awake() and _dread.taut()
	_strand_go = move_toward(_strand_go, 0.22 if tight else 1.0, delta * (5.0 if tight else 0.8))
	_strand_t += delta * _strand_go
	_hang(delta)
	# Behind it, when it goes anywhere.
	_drag = _drag.lerp(-Vector3(_planar_vel.x, 0.0, _planar_vel.y) * 0.05 + _hide.drift(), 1.0 - exp(-2.2 * delta))
	for q: Array in _strands:
		var m: ShaderMaterial = q[0]
		var n: Node3D = q[1]
		# The root goes with the head, turns of it too. The middle is late, and the tip is later.
		var now: Vector3 = n.global_transform * (q[2] as Vector3)
		var went: Vector3 = (now - (q[3] as Vector3)) / maxf(delta, 0.001) if (q[3] as Vector3).is_finite() and now.distance_to(q[3]) < 6.0 else Vector3.ZERO
		q[3] = now
		q[4] = (q[4] as Vector3).lerp((_drag - went * 0.055).limit_length(0.8), 1.0 - exp(-4.5 * delta))
		q[5] = (q[5] as Vector3).lerp(q[4], 1.0 - exp(-2.4 * delta))
		var into: Basis = n.global_basis.orthonormalized().inverse()
		m.set_shader_parameter(&"clock", _strand_t)
		m.set_shader_parameter(&"pull", into * (q[4] as Vector3))
		m.set_shader_parameter(&"tip", into * (q[5] as Vector3))


## Not part of the head and not part of the chest: strung between them, however far apart they are.
func _build_neck() -> void:
	for i in NECK:
		var n := Node3D.new()
		_chest_off.add_child(n)
		_neck.append(n)
		var r: float = lerpf(0.30, 0.17, float(i) / float(NECK - 1))
		_sculpt.path([Vector3(-r * 0.95, 0, -0.05), Vector3(0, 0.05, 0.06), Vector3(r * 0.95, 0, -0.05)], 0.12, 0.10, _bone_mat, n, 1.0, 0.0, 0.3, 6)
		_blade(0.34, 0.07, 0.10, 0.0, _bone_mat, n, Vector3(0, 0, -0.10), Vector3(0, 0.12, -0.6))
		var cord := Node3D.new()
		n.add_child(cord)
		_sculpt.path([Vector3(0, -0.08, 0), Vector3(0, 0.5, 0.02), Vector3(0, 1.08, 0)], r * 0.86, r * 0.80, _bone_mat, cord, 1.0, 0.0, 0.0, 9)
		for k in 4:
			var a: float = TAU * float(k) / 4.0 + 0.6
			var o := Vector3(sin(a), 0, cos(a)) * r * 0.98
			_sculpt.path([o + Vector3(0, -0.06, 0), o * 0.72 + Vector3(0, 0.5, 0), o * 0.93 + Vector3(0, 1.06, 0)], 0.052, 0.046, _joint_mat, cord, 0.0, 0.0, 0.0, 4)


func _lay_neck() -> void:
	if _neck.is_empty():
		return
	var from := Vector3(0.0, 4.30, -0.15)
	var hold: Transform3D = _head.transform
	var to: Vector3 = hold * Vector3(0.0, 0.22, -0.42)
	var far: float = from.distance_to(to)
	# Up out of the collar, and into the back of the skull from behind.
	var c1: Vector3 = from + Vector3(0.0, 0.42, -0.10) * far
	var c2: Vector3 = to + (hold.basis.orthonormalized() * Vector3(0.0, -0.35, -0.75)).normalized() * far * 0.38
	for i in NECK:
		var t: float = float(i) / float(NECK - 1)
		var at: Vector3 = from.bezier_interpolate(c1, c2, to, t)
		var on: Vector3 = from.bezier_interpolate(c1, c2, to, t + 0.125) - at
		var y: Vector3 = on.normalized()
		var x: Vector3 = y.cross(Vector3(0, 0, 1) if absf(y.z) < 0.92 else Vector3.DOWN).normalized()
		_neck[i].transform = Transform3D(Basis(x, y, x.cross(y)), at)
		(_neck[i].get_child(0) as Node3D).scale = Vector3(1.0, maxf(on.length(), 0.05) if i < NECK - 1 else 0.2, 1.0)


## One long flat shape: skin over ribs, no stomach, a shawl of old wrapping from the
## neck down over the shoulders. Something is still alight in there, a long way in.
func _build_ribcage() -> void:
	for k in 11:
		var y: float = -0.7 + 0.50 * float(k)
		var host: Node3D = _torso if y < 1.2 else _chest_off
		_blade(0.42, 0.13, 0.20, 0.0, _bone_mat, host, Vector3(0, y, -0.55), Vector3(0, y + 0.12, -1.2))
	# The waist of it, wound tight.
	_sculpt.add(Kit.loft([Kit.ring(-0.5, 1.12, 0.70), Kit.ring(0.3, 0.86, 0.56), Kit.ring(1.0, 0.80, 0.52), Kit.ring(1.7, 0.98, 0.60), Kit.ring(2.2, 1.0, 0.55)], 20), _armor_mat, _torso)
	_sculpt.add(Kit.loft([Kit.ring(0.7, 0.70, 0.45), Kit.ring(1.2, 1.02, 0.62, 0.02), Kit.ring(1.9, 1.34, 0.76, 0.05), Kit.ring(2.7, 1.52, 0.84, 0.06), Kit.ring(3.3, 1.42, 0.72, 0.02), Kit.ring(3.8, 1.05, 0.56, -0.05), Kit.ring(4.5, 0.42, 0.40, -0.12), Kit.ring(4.8, 0.24, 0.24, -0.15)], 26), _bone_mat, _chest_off)
	for k in 7:
		var y: float = 3.55 - 0.36 * float(k)
		var w: float = 1.54 - 0.012 * float(k * k)
		for side in [-1.0, 1.0]:
			_sculpt.path([Vector3(w * 0.80 * side, y + 0.30, -0.46), Vector3(w * 1.0 * side, y + 0.12, 0.05), Vector3(w * 0.74 * side, y - 0.10, 0.60), Vector3((0.22 + 0.07 * float(k)) * side, y - 0.26, 0.86 - 0.02 * float(k))], 0.10, 0.055, _bone_mat, _chest_off, 1.0, 0.0, 0.12)
	# The hole, and what is left of the fire.
	var pit := _add_sphere(0.34, Vector3(0.06, 2.05, 0.82), _joint_plain, _chest_off)
	pit.scale = Vector3(0.50, 2.3, 0.30)
	var heart := _add_sphere(0.10, Vector3(0.06, 2.10, 0.895), _core_mat, _chest_off)
	heart.scale = Vector3(0.62, 2.6, 0.30)
	for side in [-1.0, 1.0]:
		# Its edges, and what somebody once tried to close it with.
		_sculpt.path([Vector3(0.06, 2.92, 0.82), Vector3(0.06 + 0.24 * side, 2.45, 0.90), Vector3(0.06 + 0.23 * side, 1.65, 0.88), Vector3(0.06, 1.20, 0.76)], 0.085, 0.07, _bone_mat, _chest_off, 1.0, 0.0, 0.3)
	for k in 4:
		var y: float = 2.62 - 0.36 * float(k)
		_sculpt.path([Vector3(-0.26, y, 0.86), Vector3(0.06, y + 0.05, 0.99), Vector3(0.38, y - 0.04, 0.86)], 0.022, 0.022, _joint_mat, _chest_off, 0.0, 0.0, 0.0, 4)
	# Sloped, from high on the neck right down to the arms.
	var shawl: Array = [Kit.ring(5.05, 0.34, 0.32, -0.12), Kit.ring(4.75, 0.40, 0.42, -0.12), Kit.ring(4.40, 0.66, 0.52, -0.10), Kit.ring(4.00, 1.18, 0.66, -0.06), Kit.ring(3.60, 1.76, 0.76, -0.04), Kit.ring(3.20, 2.26, 0.82, -0.02), Kit.ring(2.80, 2.58, 0.84, 0.0), Kit.ring(2.45, 2.62, 0.82, 0.0), Kit.ring(2.25, 2.30, 0.74, 0.0)]
	shawl.reverse()
	_sculpt.add(Kit.loft(shawl, 30), _armor_mat, _chest_off)


## Loose cable that always hangs straight down, whatever the body is doing.
func _add_dangler(parent: Node3D, at: Vector3, length: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.set_meta(&"long", length + 0.5)
	parent.add_child(n)
	var kink: float = _sculpt.rng.randf_range(-0.25, 0.25)
	_sculpt.path([Vector3.ZERO, Vector3(kink, -length * 0.4, 0.1), Vector3(-kink, -length * 0.8, -0.1), Vector3(0, -length, 0)], 0.055, 0.03, _joint_mat, n, 0.0, 0.0, 0.0, 5)
	_danglers.append(n)


## Fingers, jaw and loose cable: the parts that never quite stop moving.
func _animate_details(delta: float) -> void:
	if _finger_kick.size() != 10:
		_finger_kick.resize(10)
	var frozen: bool = _awake() and _dread.frozen
	for h in 2:
		var open: float = clampf(_blast_visual_charge + _roar + (_laser_pose if h == LASER_HAND else 0.0), 0.0, 1.0)
		for k in 5:
			var i: int = h * 5 + k
			if randf() < delta * (0.35 if not frozen else 0.9):
				_finger_kick[i] = randf_range(-0.9, 0.9)
			_finger_kick[i] *= exp(-9.0 * delta)
			var drum: float = 0.13 * sin(_t * 2.6 - float(k) * 0.75 + float(h) * 1.7) if not frozen else 0.0
			var rest := Vector3(-0.03, -0.09, -0.12) + Vector3.ONE * drum * 0.3
			rest = rest.lerp(Vector3(0.18, -0.10, -0.12), open)
			rest = rest.lerp(Vector3(-1.32, 0.42, 0.30), _crawl)
			rest = rest.lerp(Vector3(-0.55, -1.05, -0.95), _club.grip)
			var chain: Array = _fingers[h][k]
			for j in 3:
				(chain[j] as Node3D).rotation.x = lerp_angle((chain[j] as Node3D).rotation.x, rest[j] + _finger_kick[i] * (0.5 if j == 0 else 0.8), 1.0 - exp(-14.0 * delta))
	_drift_strands(delta)
	_put_fingers_down(1.0 - exp(-(40.0 if _crawl > 0.5 else 14.0) * delta))
	if not _room.shaft and state != State.DORMANT and _emerge_t > DROP_TIME:
		_shove_through()
	var gape: float = maxf(_roar, _blast_visual_charge)
	if _face_t > 0.0 or _grab_t > 0.0:
		gape = 1.0
	elif state == State.ACTIVE:
		if _dread.frozen:
			gape = maxf(gape, 0.75)
		elif _dread.speed > VELOCITY_MAX_SPEED:
			gape = 1.0
		gape = maxf(gape, 0.12 + 0.10 * absf(sin(_t * 21.0)) * step_noise(_t))
	_jaw_open = lerpf(_jaw_open, gape, 1.0 - exp(-(5.0 if frozen else 13.0) * delta))
	# Slack, and over to one side, unless it is using it.
	_jaw.rotation = Vector3(0.16 + 0.80 * _jaw_open, 0.0, 0.13 * (1.0 - _jaw_open))
	for i in 2:
		_mandibles[i].rotation = Vector3(0.25 * _jaw_open, (-0.75 if i == 0 else 0.75) * _jaw_open, 0.0)
	_dangle = _dangle.lerp(Vector3(_planar_vel.x, 0.0, _planar_vel.y) * 0.05, 1.0 - exp(-3.0 * delta))
	for i in _danglers.size():
		var ph: float = _t * 1.7 + float(i) * 1.3
		var hang := Vector3(_dangle.x + 0.07 * sin(ph), 1.0, _dangle.z + 0.07 * cos(ph * 0.8)).normalized()
		var from: Vector3 = _danglers[i].global_position
		var long: float = float(_danglers[i].get_meta(&"long", 0.0)) * RIG_SCALE
		if long > 0.0 and not _room.shaft:
			var high: float = maxf(from.y - (_room.surf(from) if from.y > Room.TOP - 0.5 else 0.0) - 0.15, 0.0)
			if high < long:
				# The end of it lies on the floor and drags.
				var side: Vector3 = Vector3(hang.x, 0.0, hang.z) - Basis(Vector3.UP, _yaw).z * -0.4
				hang = Vector3.UP * (high / long) + side.normalized() * sqrt(maxf(1.0 - high * high / (long * long), 0.0))
		_danglers[i].global_basis = Basis(Quaternion(Vector3.UP, hang)).scaled(Vector3.ONE * RIG_SCALE)


## 1 for short stretches, else 0: gates the teeth chattering.
static func step_noise(t: float) -> float:
	return 1.0 if sin(t * 0.9) + sin(t * 2.3) > 1.1 else 0.0


func _build_leg(x: float, node_name: String) -> Node3D:
	# Hip pivot (returns the hip; stores knee/ankle on the boss).
	var hip := Node3D.new()
	hip.name = node_name
	hip.position = Vector3(x, HIP_Y, 0.0)
	_rig.add_child(hip)
	_sculpt.limb(hip, THIGH, 0.72, signf(x), _mats, 0.0)

	var knee := Node3D.new()
	knee.name = node_name + "Knee"
	knee.position = Vector3(0.0, -THIGH, 0.0)
	hip.add_child(knee)
	_sculpt.limb(knee, SHIN, 0.56, signf(x), _mats, 0.75)

	var ankle := Node3D.new()
	ankle.name = node_name + "Ankle"
	ankle.position = Vector3(0.0, -SHIN, 0.0)
	knee.add_child(ankle)
	# Bird foot: three long toes and a heel spur.
	for k in 4:
		var cx: float = float(k) - 1.0
		if k == 3:
			_sculpt.path([Vector3(0, 0.1, -0.1), Vector3(0, -0.25, -0.8), Vector3(0, -0.88, -1.5)], 0.19, 0.02, _bone_mat, ankle, 1.0, 0.0, 0.15)
		else:
			_sculpt.path([Vector3(0.1 * cx, 0.1, 0.1), Vector3(0.5 * cx, 0.05, 1.1), Vector3(0.95 * cx, -0.45, 2.1 - 0.2 * absf(cx)), Vector3(1.15 * cx, -0.62, 2.7 - 0.3 * absf(cx)), Vector3(1.3 * cx, -0.90, 3.5 - 0.4 * absf(cx))], 0.22, 0.015, _bone_mat, ankle, 1.0, 0.0, 0.28)
			_sculpt.path([Vector3(0.1 * cx, 0.35, 0.0), Vector3(0.5 * cx, 0.42, 1.1), Vector3(0.95 * cx, -0.20, 2.0)], 0.05, 0.03, _joint_mat, ankle, 0.0)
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
	shoulder.position = Vector3(x, SHO.y, SHO.z)
	_chest_off.add_child(shoulder)
	var side: float = signf(x)
	_sculpt.limb(shoulder, UPPER_ARM, 0.56, side, _mats, 0.97)

	var elbow := Node3D.new()
	elbow.name = node_name + "Elbow"
	elbow.position = Vector3(0.0, -UPPER_ARM, 0.0)
	shoulder.add_child(elbow)
	_sculpt.limb(elbow, FOREARM - 0.7, 0.44, side, _mats, 0.42)
	# No gun: a hand far too long for it.
	var hand_i: int = 0 if x < 0.0 else 1
	_fingers[hand_i] = _sculpt.hand(elbow, Vector3(0, -FOREARM + 0.75, 0), side, _mats)
	_add_dangler(elbow, Vector3(0.35 * side, -FOREARM * 0.55, -0.3), 2.6)
	if x < 0.0:
		_elbow_l = elbow
	else:
		_elbow_r = elbow
	return shoulder


func _set_dormant() -> void:
	state = State.DORMANT
	visible = false
	collision_layer = 0
	collision_mask = 0
	_health_bar.visible = false
	_eye_light.light_energy = 0.0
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
	_blast_cd = BLAST_FIRST_DELAY
	_blast_charging = false
	_blast_charge_t = 0.0
	_blast_visual_charge = 0.0
	_blast_kick = 0.0
	blast_count = 0
	smashed = 0
	laser_count = 0
	_laser_cd = LASER_FIRST_DELAY
	_laser_dir_z = 1.0
	if _active_laser != null and is_instance_valid(_active_laser):
		_active_laser.queue_free()
	_active_laser = null
	_dread.reset()
	_crouch = 0.0
	_gaze_yaw = 0.0
	_gaze_pitch = 0.2
	_spin_left = 0.0
	_crawl = 1.0
	_limp = 0.0
	_twist = 0.0
	_planar_vel = Vector2.ZERO
	_step_weight = 0.0
	_bow = 1.0
	_lift = 0.0
	_perched_top = false
	_walled = false
	_airborne = false
	_wall_phase = 0
	_yaw = 0.0
	_roar = 0.0
	_tilt = 0.0
	_tilt_vel = 0.0
	_tilt_target = 0.0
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
	_plates_off = 0
	_owed = 0.0
	_hid = 0.0
	_chip = 0.0
	_dead = false
	state = State.EMERGING
	rotation = Vector3(0.0, 0.0, 0.0)
	velocity = Vector3.ZERO
	global_position = core_origin + Vector3(0.0, -CRAWL_DEPTH, 0.0)
	var host: Node = get_parent()
	if host != null and host.get(&"vault") is PhysicsBody3D:
		add_collision_exception_with(host.get(&"vault"))
	if host != null and host.has_method(&"get_destructible_obstacles"):
		# It goes round the pillars by itself. Bumping into one threw it a couple of metres.
		for o: Node in host.call(&"get_destructible_obstacles"):
			if o is PhysicsBody3D and o.get(&"kind") == &"pillar":
				add_collision_exception_with(o)
	_last_anim_pos = global_position
	visible = true
	collision_layer = 0
	collision_mask = 0
	_health_bar.visible = false
	_update_health_bar()
	_reset_joint_state(true, true)
	set_physics_process(true)


## The same thing, let loose on a bare round floor. It comes down out of the dark.
func wake_in(mid: Vector3, at: Vector3, who: Node3D) -> void:
	begin_emergence(at, who)
	open = true
	middle = mid
	state = State.ACTIVE
	_emerge_t = ACTIVE_TIME
	_bow = 0.0
	_dread.open = true
	_blast_cd = 6.0
	_laser_cd = 9.0
	var to: Vector3 = (who.global_position - at) * Vector3(1, 0, 1)
	_yaw = atan2(to.x, to.z)
	_gaze_yaw = _yaw
	global_position = at
	_frame = Transform3D(Basis.IDENTITY, at - to.normalized() * 9.0 + Vector3.UP * 27.0)
	_walled = true
	_begin_leap(at)
	_dread.dark = 0.0


## It was shot. Whoever is keeping count of it is told by the fight, not by this.
func sting(hard: float) -> void:
	_hit_flash = 1.0
	_flinch_vel = clampf(_flinch_vel - 5.0 - hard, -20.0, 0.0)
	_dread.on_hit()
	_dread.pain()
	if _walled:
		_wall_hits += int(hard)
		if _wall_hits >= 7 and _wall_phase < 3:
			_knocked = true


## How far a point is from the nearest part of it that can be shot.
func gap_to(a: Vector3, b: Vector3) -> float:
	var best: float = INF
	for part: Array in [[_chest.global_position, 3.4], [_torso.global_position, 3.0], [_head.global_position, 2.0], [get_lock_point(), 2.4], [_knee_l.global_position, 1.3], [_knee_r.global_position, 1.3]]:
		best = minf(best, Geometry3D.get_closest_point_to_segment(part[0], a, b).distance_to(part[0]) - float(part[1]))
	return best


func _inside(p: Vector3, x: float, z0: float, z1: float) -> Vector3:
	if open:
		var off: Vector3 = ((p - middle) * Vector3(1, 0, 1)).limit_length(OUT_THERE)
		return Vector3(middle.x + off.x, p.y, middle.z + off.z)
	return Vector3(clampf(p.x, -x, x), p.y, clampf(p.z, z0, z1))


func _physics_process(delta: float) -> void:
	_t += delta
	_room.look()
	_hit_flash = maxf(0.0, _hit_flash - delta * 4.0)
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
		State.DEAD:
			if _process_last(delta):
				return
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
	# Out of the shaft it faces straight down the hall (+Z).
	if _emerge_t < GONE_TIME:
		_yaw = 0.0
		rotation.y = 0.0
	_yaw_vel = 0.0
	_head_yaw_target = 0.0
	_head_pitch_target = 0.14
	velocity = Vector3.ZERO

	_bow = lerpf(_bow, 0.0 if _emerge_t > LOOK_TIME else 1.0, 1.0 - exp(-3.2 * delta))
	var roar_k: float = (_emerge_t - ROAR_TIME) / 2.0
	_roar = smoothstep(0.0, 0.06, roar_k) * (1.0 - smoothstep(0.78, 1.0, roar_k))
	_health_bar.visible = false
	_walk_safe_reset_pose_layers()
	if _emerge_t < GONE_TIME:
		# Hand over hand out of the shaft, in three hauls, face down.
		var k: float = clampf((_emerge_t - HAUL_TIME) / (RISE_TIME - HAUL_TIME), 0.0, 1.0)
		var e: float = k - 0.9 * sin(k * TAU * 3.0) / (TAU * 3.0)
		# Head up the shaft, and level once its chest is over the edge.
		global_position = _emerge_origin + Vector3(0.0, -lerpf(CRAWL_DEPTH, 13.5, smoothstep(CLAW_TIME - 0.05, CLAW_TIME + 0.35, _emerge_t)) * (1.0 - e), lerpf(2.6, CRAWL_OUT - 2.2, smoothstep(0.5, 1.0, e)))
		_rear = 1.05 * (1.0 - smoothstep(0.45, 0.95, e))
		_emerge_roll = sin(k * TAU * 1.5) * 0.10 * (1.0 - k)
		# It has seen the lamp.
		_dread.frozen = _emerge_t > LOOK_TIME + 0.1
	elif _emerge_t < DROP_TIME:
		if not _perched_top:
			_perch_for_entrance()
		# Still once it has settled up there, however it was got to: skipped to, it has only just arrived.
		_perch_t += delta
		_dread.frozen = _perch_t > 1.0
	elif _perched_top:
		_perched_top = false
		_dread.frozen = false
		_walled = true
		_begin_leap(_emerge_origin + Vector3(0.0, 0.0, STEP_OUT_DISTANCE + 2.5)) # its arms clear of the pillars
		_dread.dark = 0.0
	elif _walled:
		_wall_t += delta
		if _fly():
			_touch_down()
			_push_player_from_step_out(delta, true)
	elif _emerge_t >= ACTIVE_TIME:
		collision_layer = 1
		collision_mask = 1
		_find_player_cd = 0.0
		if not is_instance_valid(player):
			player = _find_player()
		state = State.ACTIVE
		_on_became_active()


## While the lamp was out it got up on the rack wall beside the player.
func _perch_for_entrance() -> void:
	_perched_top = true
	_perch_t = 0.0
	_dread.frozen = false
	global_position = _emerge_origin + Vector3(-13.5, 0.0, STEP_OUT_DISTANCE + 0.5)
	_yaw = PI * 0.4
	if is_instance_valid(player):
		var to: Vector3 = player.global_position - global_position
		_yaw = atan2(to.x, to.z)
	rotation.y = _yaw
	_lift = Room.RIDE
	_plant(global_position)
	_gaze_yaw = _yaw


## Awake enough to look at things: the fight, and the end of the entrance.
func _awake() -> bool:
	return _on_its_feet() or (state == State.EMERGING and _emerge_t > LOOK_TIME)


## Fighting, or in the second between the last shot and the floor.
func _on_its_feet() -> bool:
	return state == State.ACTIVE or state == State.DEAD


# ---------------------------------------------------------------------------
# Walls
# ---------------------------------------------------------------------------

## From the unrolled floor to the hall: where a point is, and which way is up there.
func _fold(p: Vector3) -> Transform3D:
	if _airborne:
		return Transform3D(_frame.basis, _frame * (p - _flat))
	if not _walled or absf(p.x) <= WALL_X:
		# Rack walls are ground too, a long way up.
		var h: float = _room.surf(p) if _on_its_feet() or _perched_top else 0.0
		return Transform3D(Basis.IDENTITY, p + Vector3.UP * h)
	var side: float = signf(p.x)
	return Transform3D(Basis(Vector3.BACK, side * PI * 0.5), Vector3(side * WALL_X, absf(p.x) - WALL_X, p.z))


func _base() -> Vector3:
	return _flat if _walled else global_position


## The body rides the average of the surfaces under it, so it leans into the corner.
func _body_frame() -> Transform3D:
	var at := Vector3.ZERO
	var up := Vector3.ZERO
	for i in 7:
		var p: Vector3 = _flat + Vector3((float(i) - 3.0) * 2.4, 0.0, 0.0)
		var f := Transform3D(Basis.IDENTITY, p)
		if absf(p.x) > WALL_X:
			f = _fold(p)
		at += f.origin / 7.0
		# Bit by bit round the corner, not a seventh of it at a time.
		var turned: float = clampf((absf(p.x) - WALL_X) / 2.4 + 0.5, 0.0, 1.0) * PI * 0.5
		up += Vector3(-signf(p.x) * sin(turned), cos(turned), 0.0)
	var ang: float = atan2(-up.x, up.y)
	return Transform3D(Basis(Vector3.BACK, ang), at + Vector3.UP * _lift * clampf(up.y / 7.0, 0.0, 1.0))


## On all fours the body rides up over a rack wall as it gets there; walking, it
## only steps over.
func _climb_over(delta: float) -> void:
	var want: float = 0.0
	if (_on_its_feet() or _perched_top) and not _hide.on:
		var v := Vector3(_planar_vel.x, 0.0, _planar_vel.y)
		want = _room.rise(_base() + v * (0.20 if _walled else 0.10), atan2(v.x, v.z) if _walled and v.length() > 4.0 else _yaw, _crawl)
	_lift = lerpf(_lift, want, 1.0 - exp(-(18.0 if _walled else 10.0) * delta))
	if _lift < 0.02:
		_lift = 0.0


func _place_mount() -> void:
	if not _airborne:
		_climb_over(get_physics_process_delta_time())
	if not _walled:
		_frame = Transform3D(Basis(Vector3.RIGHT, -_rear) if _room.shaft else Basis.IDENTITY, global_position + Vector3.UP * _lift)
	_mount.global_transform = Transform3D(_frame.basis * Basis(Vector3.UP, _yaw), _frame.origin)
	var cap := _col.shape as CapsuleShape3D
	var h: float = lerpf(17.0, 9.0, _crawl) * RIG_SCALE
	if absf(cap.height - h) > 0.25:
		cap.height = h
	_col.global_transform = Transform3D(_frame.basis, _frame * Vector3(0.0, cap.height * 0.5, 0.0))
	_col_chest.disabled = _crawl < 0.5 or collision_layer == 0
	if not _col_chest.disabled:
		var c: Vector3 = _torso.global_transform * Vector3(0.0, 3.0, 0.4)
		_col_chest.global_position = Vector3(clampf(c.x, -WALL_X + 3.4, WALL_X - 3.4), maxf(c.y, 4.8), c.z)


func _process_wall(delta: float, player_alive: bool) -> void:
	velocity = Vector3.ZERO
	_vx_vel = 0.0
	_vz_vel = 0.0
	_twist = 0.0
	_yaw_vel = 0.0
	_wall_t += delta
	if _wall_phase == 0:
		_walled = true
		_airborne = false
		_wall_phase = 1
		_wall_hits = 0
		_knocked = false
		_flat = Vector3(global_position.x, 0.0, global_position.z)
		if open:
			# Nothing to climb. It goes down on the floor and gathers itself.
			_wall_phase = 2
			_wall_t = 0.0
			_dread.perched()
			return
		# The nearer wall, unless it is already in the middle.
		_wall_side = signf(global_position.x) if absf(global_position.x) > 4.0 else (1.0 if randf() < 0.5 else -1.0)
		if is_instance_valid(player) and absf(player.global_position.x) > 15.0:
			_wall_side = signf(player.global_position.x)
		_wall_runs = randi_range(1, 2)
		_wall_to = _wall_spot()
	if (_knocked or not player_alive or not _dread.wall) and _wall_phase < 3:
		_begin_leap()
	match _wall_phase:
		1:
			_hitch_t -= delta
			if _hitch_t < -0.12:
				_hitch_t = randf_range(0.25, 0.8)
			_dread.frozen = _hitch_t < 0.0 and absf(_flat.x) > WALL_X + 6.0
			if _dread.frozen:
				return
			var to: Vector3 = _wall_to - _flat
			_turn_flat(atan2(to.x, to.z), delta * 6.5)
			var facing: float = clampf(cos(angle_difference(_yaw, atan2(to.x, to.z))), 0.15, 1.0)
			var speed: float = WALL_SPEED * (1.25 if _phase2 else 1.0) * facing
			var step: Vector3 = to.limit_length(speed * delta)
			_flat += step if absf(_flat.x) > 20.0 else Vaults.round_posts(_flat, step, POST_ROOM)
			if absf(_flat.x) < WALL_X:
				velocity = to.normalized() * speed
				_smash_through()
				velocity = Vector3.ZERO
			if to.length() < 1.0:
				_wall_runs -= 1
				_wall_t = 0.0
				if _wall_runs > 0:
					_wall_to = _wall_spot()
				else:
					_wall_phase = 2
					_dread.perched()
		2:
			# Head down, looking at you. Then not a twitch.
			var to: Vector3 = Vector3(player.global_position.x, 0.0, player.global_position.z) - _flat
			if _wall_t < 0.35:
				_turn_flat(atan2(to.x, to.z), delta * 11.0)
			else:
				_dread.frozen = true
			if _wall_t > _dread.perch_time * Difficulty.warn():
				_begin_leap()
		3:
			_dread.frozen = false
			if _fly():
				_land()
			return
	if _wall_phase == 3:
		return # it has just let go
	_frame = _body_frame()
	global_position = _frame.origin
	rotation.y = _yaw


func _turn_flat(want: float, step: float) -> void:
	_yaw = wrapf(_yaw + clampf(angle_difference(_yaw, want), -step, step), -PI, PI)


func _wall_spot() -> Vector3:
	var pz: float = player.global_position.z if is_instance_valid(player) else _flat.z
	var ahead: float = randf_range(5.0, 13.0) * (1.0 if randf() < 0.5 else -1.0)
	# From the nave the rack walls hide the bottom of the hall, so it goes higher.
	var up: float = randf_range(12.0, 19.0) if is_instance_valid(player) and absf(player.global_position.x) > 15.0 else randf_range(25.0, 31.0)
	return Vector3(_wall_side * (WALL_X + up), 0.0, clampf(pz + ahead, -56.0, 56.0))


## Off the wall. Aimed to come down in front of the player's eyes.
func _begin_leap(to := Vector3.INF) -> void:
	var land := Vector3(_wall_side * (WALL_X - 7.5), 0.0, _flat.z)
	if to != Vector3.INF:
		land = to
	elif open and _knocked:
		land = _flat
	elif not _knocked and is_instance_valid(player) and _is_player_alive():
		land = _in_view(7.5)
	var yaw_to: float = _yaw
	if is_instance_valid(player):
		var d: Vector3 = (player.global_position - land) * Vector3(1, 0, 1)
		var aimed: Vector3 = (_melee.aim if to != Vector3.INF else player.global_position) * Vector3(1, 0, 1)
		# A pillar may have moved where it stands. Not what it is reaching for.
		land = _room.landing(land)
		d = (aimed - land) * Vector3(1, 0, 1)
		yaw_to = atan2(d.x, d.z)
		_smash = land * Vector3(1, 0, 1) + d.normalized() * clampf(d.length(), 4.0, 10.0)
	_leap_from = Transform3D(_frame.basis * Basis(Vector3.UP, _yaw) * Basis(Vector3.UP, yaw_to).inverse(), _frame.origin)
	_yaw = yaw_to
	_frame.basis = _leap_from.basis
	rotation.y = _yaw
	_flat = _room.landing(land)
	_leap_secs = leap_secs(_flat)
	_bend = Vector3.ZERO
	if not open:
		# Whichever side of the pillars there is room on, decided before it lets go.
		var aside: Vector3 = ((_flat - _leap_from.origin) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)
		var most: float = 0.0
		for much: float in [0.0, 4.0, -4.0, 7.0, -7.0, 10.0, -10.0, 13.0, -13.0]:
			var room: float = 99.0
			for i in range(1, 12):
				var p: Vector3 = _leap_from.origin.lerp(_flat, float(i) / 12.0) + aside * much * sin(PI * float(i) / 12.0)
				for q in Vaults.posts:
					room = minf(room, q.distance_to(Vector2(p.x, p.z)))
			# The first with room for all of it, or else the one with the most.
			if room > most + 0.3:
				most = room
				_bend = aside * much
			if room > 6.2:
				break
	if to == Vector3.INF and not _knocked and is_instance_valid(player) and _is_player_alive():
		shade((fist(0) + fist(1)) * 0.5, 4.2, _leap_secs)
	_arch = 0.0 if open else _room.arch(_leap_from.origin, _flat, _bend)
	_lift = 0.0
	_wall_phase = 3
	_wall_t = 0.0
	_airborne = true
	# It shoves the floor away.
	thump(&"slam", global_position, 0.0, 0.85)
	thump(&"swing", global_position + Vector3.UP * 5.0, 3.0, 0.7)
	_dread.leaping()


## A long one takes longer, and you can watch it come.
func leap_secs(to: Vector3) -> float:
	return clampf(((to - global_position) * Vector3(1, 0, 1)).length() / 30.0, LEAP_TIME, 0.95)


var _smash := Vector3.ZERO

## Where both hands come down: together, in front of it.
func fist(i: int) -> Vector3:
	return _smash + Basis(Vector3.UP, _yaw).x * (-1.7 if i == 0 else 1.7)


## Elbow and knuckles, as they are drawn.
func forearm(i: int) -> Array:
	var e: Node3D = _elbow_l if i == 0 else _elbow_r
	return [e.global_position, e.global_transform * Vector3(0.0, -FOREARM, 0.0)]


## No captions over it, not even while the view is held on its face.
func in_fight() -> bool:
	return state == State.ACTIVE and not _dead and is_instance_valid(player) and _is_player_alive()


## Out there in the black: nothing for him to hold his aim on.
func unseen() -> bool:
	return _dread != null and (_dread.mode == DreadScript.Mode.HUSH or _dread.mode == DreadScript.Mode.HUNT and not _dread.placed)


var _relock: bool = false

## He had it held when the lights went. When it shows itself he has it again.
func _keep_lock() -> void:
	var eyes: Node = player.player_input
	if unseen():
		_relock = _relock or eyes.is_locked_on() and eyes.lock_target == self
	elif _dread.placed and not _dread.showing:
		# While he can see nothing at all he is turned to face it. Then the lamp comes back.
		_crouch = 0.9
		_lean = 1.0
		_crawl = 1.0
		if not eyes.scripted:
			eyes.turn_to(self, _head.global_position)
			if not _relock:
				eyes.clear_lock_on()
	elif _relock:
		_relock = false
		if not eyes.is_locked_on() and not eyes.scripted:
			eyes._assign_lock_target(self, get_lock_point())


var _leap_secs: float = LEAP_TIME
var _bend := Vector3.ZERO ## how far out the pounce swings

## One frame of the pounce. True once it is down.
func _fly() -> bool:
	var k: float = clampf(_wall_t / _leap_secs, 0.0, 1.0)
	_frame.basis = _leap_from.basis.slerp(Basis.IDENTITY, smoothstep(0.0, 0.8, k)).orthonormalized()
	_frame.origin = _leap_from.origin.lerp(_flat, k) + Vector3.UP * (13.0 if open else 5.0) * sin(PI * k) * (1.0 - k) + _bend * sin(PI * k) + Vector3.UP * _arch * 4.0 * k * (1.0 - k)
	if not open:
		# Turning over in the air it keeps its head out of the side of the hall.
		var over: float = 0.0
		for q: Vector3 in [Vector3(0.0, 6.0, 11.0), Vector3(6.5, 8.0, 5.0), Vector3(-6.5, 8.0, 5.0), Vector3(0.0, 14.0, 4.0)]:
			var x: float = (_frame * (Basis(Vector3.UP, _yaw) * q)).x
			over = x - clampf(x, -WALL_X, WALL_X) if absf(x) - WALL_X > absf(over) else over
		_frame.origin.x -= over * smoothstep(0.0, 0.15, k) * (1.0 - smoothstep(0.9, 1.0, k))
	global_position = _frame.origin
	return k >= 1.0


## Feet and hands straight to where they belong, with no steps in between.
func _plant(at: Vector3) -> void:
	_last_anim_pos = at
	_planar_vel = Vector2.ZERO
	for i in 2:
		_feet[i].pos = _foot_home(i, at, _yaw)
		_feet[i].yaw = _yaw
		_feet[i].t = 1.0
		_feet[i].h = _room.surf(_feet[i].pos) if _on_its_feet() or _perched_top else 0.0
		_hands[i].pos = _hand_home(i, at)
		_hands[i].t = 1.0
		_hands[i].h = _room.surf(_hands[i].pos) if _on_its_feet() or _perched_top else 0.0


func _touch_down() -> void:
	_walled = false
	_airborne = false
	_wall_phase = 0
	global_position = _flat
	_plant(_flat)
	_on_footstep(_flat, 1.6)
	thump(&"land", _flat, 5.0)


## Between two flashes of the lamp: `gap` metres in front of the player, wrong.
func _blink(gap: float, there: Vector3 = Vector3.INF) -> void:
	var at: Vector3 = _in_view(gap) if there == Vector3.INF else there
	at.y = global_position.y if there == Vector3.INF else 0.0
	var to: Vector3 = player.global_position - at
	_yaw = atan2(to.x, to.z)
	rotation.y = _yaw
	global_position = at
	_plant(at)
	velocity = Vector3.ZERO
	_vx_vel = 0.0
	_vz_vel = 0.0
	_gaze_yaw = _yaw
	_tilt = [-2.6, -0.8, 0.8, 2.6].pick_random()
	_tilt_target = _tilt
	_tilt_cd = 1.0
	for i in 5:
		_misfire()
	var host: Node = _get_effect_parent()
	if _room.surf(at) > 0.0:
		_lift = Room.RIDE
		reset_physics_interpolation()
	elif host != null and host.has_method(&"destroy_obstacles_in_radius"):
		host.call(&"destroy_obstacles_in_radius", at, 5.0, at, 8.0)


func _land() -> void:
	_touch_down()
	if _impact == null:
		_load_thumps()
	_impact.hit(_flat, player)
	_dread.cut_short()
	_crater(_flat, 5.0)
	var host: Node = _get_effect_parent()
	if host != null and host.has_method(&"destroy_obstacles_in_radius"):
		host.call(&"destroy_obstacles_in_radius", _flat, 7.5, _flat, 10.0)
	if _knocked:
		_dread.fell()
		return
	for i in 2:
		_hands[i].pos = fist(i)
		_hands[i].h = 0.0
	if _is_player_alive() and player.has_method(&"apply_blast_damage"):
		var out: Vector3 = (player.global_position - _flat) * Vector3(1, 0, 1)
		var near: float = ((player.global_position - _flat) * Vector3(1, 0, 1)).length() - 1.0
		for i in 2:
			near = minf(near, ((player.global_position - fist(i)) * Vector3(1, 0, 1)).length())
		if near < 2.7 and player.global_position.y < 3.0:
			# Under its hands, or under it. Anywhere else it missed.
			strike_him(LAND_DAMAGE, _flat + Vector3.UP, 60.0, (out.normalized() if out.length() > 0.2 else Basis(Vector3.UP, _yaw).z) * 14.0, 6.5)
	_shake_off()
	_dread.landed()


var _perched: float = 0.0 ## how long you have been up on top of something

## All of its weight against the rack you are on: that does not hurt, but you are not up there any more.
func _shake_off() -> void:
	if not _is_player_alive() or player.global_position.y < 6.0 or not player.is_on_floor():
		return
	var to: Vector3 = (player.global_position - _flat) * Vector3(1, 0, 1)
	if to.length() > 17.0:
		return
	# Off the side it is on.
	var way: Vector3 = Vector3.ZERO
	for r in Vaults.WALLS:
		if Vaults.gap(r, player.global_position.x, player.global_position.z) < 0.6:
			var across := Vector3(1, 0, 0) if r.size.y > r.size.x else Vector3(0, 0, 1)
			var c := Vector3(r.get_center().x, 0.0, r.get_center().y)
			way = across * (1.0 if (_flat - c).dot(across) >= 0.0 else -1.0)
	if way == Vector3.ZERO:
		way = -to.normalized() if to.length() > 0.5 else Vector3.RIGHT
	player.call(&"thrown_off", way)
	thump(&"hit", player.global_position, 3.0, 0.7)


## A blow that sends him skidding, if it was one. The push is where he goes.
func strike_him(hurt: float, from: Vector3, reach: float, push: Vector3, _lift: float) -> void:
	var had: float = player.get(&"health")
	player.rpc(&"apply_blast_damage", hurt, from, reach, 8.0)
	if float(player.get(&"health")) >= had:
		return
	thump(&"hit", player.global_position + Vector3.UP, 5.0)
	if float(player.get(&"health")) > 0.0 and player.has_method(&"stagger"):
		player.call(&"stagger", push)
	var field: Node = _debris()
	if field != null:
		field.call(&"spawn_sparks", player.global_position + Vector3.UP * 1.1, &"steel", 1.4, 0.9, push.normalized())


## The weight of it, where it happens. Its own bus: nothing turns it down, not the
## stillness, not somebody talking. Never the same one twice running.
static func _set_of(n: String, k: int) -> Array:
	var a: Array = []
	for i in k:
		a.append(load("res://audio/sfx/w_%s%d.wav" % [n, i + 1]))
	return a


## A landing is the loudest thing in the room, and a claw is not.
const HEFT: Dictionary = {&"land": -1.0, &"slam": -3.0, &"hit": -3.0, &"step": -8.0, &"swing": -10.0, &"claw": -10.0, &"groan": -15.0}
static var _weights: Dictionary = {}
var _thumps: Array[AudioStreamPlayer3D] = []
var _impact: Impact
var _thump_i: int = 0
var _thump_was: Dictionary = {}
var thumped: int = 0

## Read in while it is being built: on the first blow it would cost a frame.
func _load_thumps() -> void:
	if _weights.is_empty():
		_weights = {&"land": _set_of("land", 3), &"slam": _set_of("slam", 3), &"step": _set_of("step", 5), &"claw": _set_of("claw", 5), &"hit": _set_of("hit", 3), &"groan": _set_of("groan", 4), &"swing": _set_of("swing", 3)}
	_impact = Impact.new()
	add_child(_impact)
	for i in 10:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"Weight"
		p.unit_size = 18.0
		p.max_distance = 220.0
		p.max_db = 3.0
		p.panning_strength = 0.8
		p.attenuation_filter_cutoff_hz = 20500.0
		add_child(p)
		p.top_level = true
		_thumps.append(p)


## The least there is between two of a kind, in seconds: blows, not a rattle.
const APART: Dictionary = {&"land": 0.35, &"slam": 0.30, &"hit": 0.30, &"step": 0.34, &"claw": 0.26, &"swing": 0.50, &"groan": 4.0}
## A hand or a foot going down is not heard under one of these.
const BIG: Array[StringName] = [&"land", &"slam", &"hit"]
var _thump_ms: Dictionary = {}
var _big_ms: int = -10000


func thump(what: StringName, at: Vector3, db: float = 0.0, pitch: float = 1.0) -> void:
	if _thumps.is_empty():
		_load_thumps()
	var now: int = Time.get_ticks_msec()
	if now - int(_thump_ms.get(what, -10000)) < int(1000.0 * float(APART[what])):
		return
	if what in BIG:
		_big_ms = now
	elif what != &"swing" and now - _big_ms < 380:
		return
	_thump_ms[what] = now
	var p: AudioStreamPlayer3D = _thumps[_thump_i]
	# A step never cuts a landing short.
	for i in _thumps.size():
		var q: AudioStreamPlayer3D = _thumps[(_thump_i + i) % _thumps.size()]
		if not q.playing:
			p = q
			break
	_thump_i = (_thump_i + 1) % _thumps.size()
	var set_: Array = _weights[what]
	var k: int = randi() % set_.size()
	if k == int(_thump_was.get(what, -1)):
		k = (k + 1) % set_.size()
	_thump_was[what] = k
	p.stream = set_[k]
	p.global_position = at
	p.volume_db = db + float(HEFT[what])
	p.pitch_scale = pitch * randf_range(0.94, 1.05)
	p.play()
	thumped += 1


func _debris() -> Node:
	var host: Node = _get_effect_parent()
	return host.get(&"debris_field") if host != null and is_instance_valid(host.get(&"debris_field")) else null


## What is left where it came down: dust, bits of floor, a mark.
func _crater(at: Vector3, size: float) -> void:
	var field: Node = _debris()
	if field == null:
		return
	field.call(&"spawn_scorch", at, size * 0.8)
	for i in 3:
		var a: float = TAU * (float(i) + randf()) / 3.0
		var to := Vector3(cos(a), 0.0, sin(a))
		field.call(&"spawn_dust", at + to * size * 0.6 + Vector3.UP * 0.4, size * 0.62, Color(0.40, 0.41, 0.44, 0.42))
		field.call(&"spawn_sparks", at + to * size * 0.4 + Vector3.UP * 0.2, &"steel", 1.3, 0.6, to)


## A hand dragged over the floor.
func scrape(at: Vector3, hard: bool) -> void:
	var field: Node = _debris()
	if field == null:
		return
	var p := Vector3(at.x, 0.15, at.z)
	field.call(&"spawn_sparks", p, &"steel", 1.2 if hard else 0.8, 0.5 if hard else 0.35, Vector3.UP * 0.3)
	if hard:
		field.call(&"spawn_dust", p + Vector3.UP * 0.3, 1.5, Color(0.40, 0.41, 0.44, 0.35))


## Its shadow, where it is coming down: no edge, no colour, and darker the nearer it is.
static var _shade_mat: Shader

func shade(at: Vector3, radius: float, secs: float) -> void:
	if _shade_mat == null:
		_shade_mat = Shader.new()
		_shade_mat.code = "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
uniform float k = 0.0;
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.0);
	ALPHA = 0.88 * k * smoothstep(1.0, mix(0.1, 0.55, k), d);
}"
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2.ONE * radius * 2.6
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = _shade_mat
	mi.material_override = m
	var host: Node = _get_effect_parent()
	if host == null:
		return
	host.add_child(mi)
	mi.global_position = at * Vector3(1, 0, 1) + Vector3.UP * 0.06
	mi.reset_physics_interpolation()
	var tw := mi.create_tween()
	var dim := func(v: float) -> void: m.set_shader_parameter(&"k", v)
	tw.tween_method(dim, 0.0, 1.0, maxf(secs, 0.05)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(dim, 1.0, 0.0, 0.25)
	tw.tween_callback(mi.queue_free)


## A spot `gap` metres out along the player's line of sight, inside the hall.
func _in_view(gap: float) -> Vector3:
	var fwd := Vector3(0, 0, 1)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		fwd = -cam.global_basis.z * Vector3(1, 0, 1)
		fwd = fwd.normalized() if fwd.length() > 0.05 else Vector3(0, 0, 1)
	var best := Vector3.ZERO
	for a: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, PI]:
		best = player.global_position + fwd.rotated(Vector3.UP, a) * gap
		if best.distance_to(_inside(best, 34.0, -60.0, 60.0)) < 0.01 and not Vaults.covered(player.global_position + Vector3.UP * 2.0, best + Vector3.UP * 7.0) and Vaults.off_posts(best, POST_ROOM) == best:
			break
	return Vaults.off_posts(_inside(best, 34.0, -60.0, 60.0), POST_ROOM) * Vector3(1, 0, 1)


## The player is down and getting up again: whatever was in the air is gone.
func stand_down() -> void:
	if is_instance_valid(player):
		player.player_input.looming = 0.0
	_club.let_go()
	_melee.let_go()
	_hide.let_go()
	if is_instance_valid(_active_laser):
		_active_laser.queue_free()
	_active_laser = null
	_blast_charging = false
	_blast_charge_t = 0.0
	_blast_charge_audio.stop()
	_blast_cd = maxf(_blast_cd, 4.0)
	_laser_cd = maxf(_laser_cd, 4.0)
	_end_face_shot()
	if _grab_t > 0.0:
		_grab_t = 0.0
		_release_view(false)


## He died, so none of it counts: whole, on its feet at `at`, turned to him, and
## it gives him a moment. What it has already said it does not say again.
func begin_again(at: Vector3, who: Node3D) -> void:
	if _dead:
		return
	stand_down()
	_club.forget()
	_hunted = false
	_hunt_owed = 0.0
	var said: Array[bool] = [_vo_hurt_done, _vo_rage_done]
	begin_emergence(at, who)
	_vo_spawn_done = true
	_vo_hurt_done = said[0]
	_vo_rage_done = said[1]
	for m in _bare:
		if is_instance_valid(m):
			m.visible = true
	_bare.clear()
	_phase2 = false
	_swipe_t = -1.0
	_grab_t = 0.0
	_wall_hits = 0
	_wall_runs = 0
	_knocked = false
	_hitch_t = 0.0
	_flat = at
	_frame = Transform3D.IDENTITY
	state = State.ACTIVE
	_emerge_t = ACTIVE_TIME
	_bow = 0.0
	collision_layer = 1
	collision_mask = 1
	var to: Vector3 = (who.global_position - at) * Vector3(1, 0, 1)
	_yaw = atan2(to.x, to.z)
	_gaze_yaw = _yaw
	rotation.y = _yaw
	global_position = at
	_plant(at)
	reset_physics_interpolation()
	_dread.begin_again()
	_blast_cd = 3.4 * Difficulty.warn()
	_laser_cd = 5.0 * Difficulty.warn()


# ---------------------------------------------------------------------------
# Scares
# ---------------------------------------------------------------------------

func _scare() -> void:
	if not _is_player_alive():
		return
	player.rpc(&"add_camera_shake_trauma", 0.7)
	if player.global_position.distance_to(global_position) < 24.0:
		_grab_t = 0.95
		if _dread.big or randf() < 0.35:
			_face_shot()
		var d := _dir()
		if d != null:
			d.scare()


## Close, in front of the camera, and nothing between.
func _in_your_face() -> bool:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return true
	var off: Vector3 = (global_position - player.global_position) * Vector3(1, 0, 1)
	var fwd: Vector3 = (-cam.global_basis.z * Vector3(1, 0, 1)).normalized()
	return off.length() < 16.0 and off.normalized().dot(fwd) > 0.5 and not Vaults.covered(player.global_position + Vector3.UP * 2.0, global_position + Vector3.UP * 7.0)


## For a moment the player cannot look away from its face.
func _hold_view(delta: float) -> void:
	if _face_t > 0.0:
		_shoot_face(delta)
	if _grab_t <= 0.0:
		return
	_grab_t -= delta
	_release_view(_grab_t > 0.0 and _is_player_alive())


## Half a second with nothing on screen but its face, coming closer.
func _face_shot() -> void:
	if _face_cam == null:
		_face_cam = Camera3D.new()
		_face_cam.top_level = true
		_face_cam.near = 0.1
		add_child(_face_cam)
		_face_light = OmniLight3D.new()
		_face_light.light_color = Color(0.80, 0.90, 1.0)
		_face_light.omni_range = 13.0
		_face_light.position = Vector3(1.3, -1.5, 2.3)
		_head.add_child(_face_light)
	_face_t = FACE_SHOT
	_tilt = [-0.5, 0.5, 2.7].pick_random()
	_shoot_face(0.0)
	_face_cam.make_current()


func _shoot_face(delta: float) -> void:
	_face_t -= delta
	if _face_t <= 0.0 or not _is_player_alive():
		_end_face_shot()
		return
	var k: float = 1.0 - _face_t / FACE_SHOT
	var out: Vector3 = _head.global_basis.z.normalized()
	var at: Vector3 = _head.global_position + Vector3.UP * 0.8
	var jolt := Vector3(sin(_t * 41.0), sin(_t * 33.0 + 1.0), 0.0) * lerpf(0.04, 0.10, k) * Comfort.shake
	_face_cam.fov = lerpf(58.0, 74.0, k)
	_face_cam.look_at_from_position(at + out * lerpf(8.5, 4.9, k * k) + Vector3.DOWN * 1.3 + jolt, at + Vector3.DOWN * 0.15 + jolt * 0.6, Vector3.UP)
	_face_light.light_energy = 2.6


func _end_face_shot() -> void:
	if _face_t == -1.0:
		return
	_face_t = -1.0
	_face_light.light_energy = 0.0
	if is_instance_valid(player) and player.is_inside_tree():
		var pad: Node = player.get(&"player_input")
		if pad != null:
			(pad.get(&"camera_camera") as Camera3D).make_current()


func _release_view(held: bool) -> void:
	if not is_instance_valid(player):
		return
	var pad: Node = player.get(&"player_input")
	if pad == null:
		return
	pad.set(&"scripted", held)
	pad.set(&"scripted_motion", Vector2.ZERO)
	if held:
		# Framed off to one side, or the player's own back would hide its face.
		var see: Vector3 = (_head.global_position - player.global_position) * Vector3(1, 0, 1)
		var aside: Vector3 = see.normalized().cross(Vector3.UP) * see.length() * -0.42
		pad.set(&"lock_point", _head.global_position + aside + Vector3.DOWN * 1.5)


func _exit_tree() -> void:
	_end_face_shot()
	if _grab_t > 0.0:
		_release_view(false)


## Where the laser hand is for a beam pointing along world yaw `a`.
func laser_hand(a: float) -> Vector3:
	var from: Vector3 = global_position + Basis(Vector3.UP, _yaw) * Vector3(1.5, 0.0, 3.5)
	return from + Vector3(sin(a), 0.0, cos(a)) * LASER_REACH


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


func _process_active(delta: float) -> void:
	# Keep hold of a valid player target.
	if not is_instance_valid(player):
		player = null
		_find_player_cd -= delta
		if _find_player_cd <= 0.0:
			_find_player_cd = 0.5
			player = _find_player()

	# Gravity.
	if _lift > 0.0 or open:
		velocity.y = 0.0
		global_position.y = 0.0
	elif not is_on_floor():
		velocity.y -= 26.0 * delta
	else:
		velocity.y = -0.5

	# ---- Player liveness: a dead player ends all aggression ----
	var has_player: bool = player != null and is_instance_valid(player)
	var player_alive: bool = has_player and _is_player_alive()
	if not has_player:
		_clear_pending_voice()

	# ---- Dread: how it carries itself right now ----
	var attacking: bool = _melee.on()
	_keep_ward(delta, player_alive)
	if player_alive:
		_keep_lock()
	_dread.mouth = _head.global_position
	var host: Node = _get_effect_parent()
	_dread.in_beam = host != null and host.has_method(&"lamp_sees") and (bool(host.call(&"lamp_sees", _head.global_position, 5.0)) or host.has_method(&"lamp_faces") and bool(host.call(&"lamp_faces", _head.global_position + Vector3.UP * 1.5)) or bool(host.call(&"lamp_sees", _chest.global_position + Vector3.UP * 4.0, 7.0)) or bool(host.call(&"lamp_sees", global_position + Vector3.UP * 3.0, 8.0)) or bool(host.call(&"lamp_sees", _hands[0].pos + Vector3.UP, 3.0)) or bool(host.call(&"lamp_sees", _hands[1].pos + Vector3.UP, 3.0)))
	if player_alive:
		var gap: float = ((player.global_position - global_position) * Vector3(1, 0, 1)).length()
		player.player_input.looming = 0.0 if _club.on or _dread.placed else 1.0 - smoothstep(13.0, 20.0, gap)
	if _hunted and _dread.hunts == 0:
		_hunt_owed += delta
	if _club.on:
		_dread.let_sound_back(delta)
		_club.tick(delta, player_alive)
		_hold_view(delta)
		_dread.gloom = 1.0 - clampf(float(health) / float(HITS_TO_KILL), 0.0, 1.0)
		return
	if _phase2 and health <= 6 and _club.done == 0 and not open:
		# All it has left is the pillar: nothing else gets in the way of that, and you do not wait long for it.
		_owed += delta * 2.0
		_blast_cd = maxf(_blast_cd, 0.6)
		_laser_cd = maxf(_laser_cd, 0.6)
	# Stay behind one too long and it stops trying to get round it.
	_hid = clampf(_hid + (delta if player_alive and Vaults.post_between(global_position, player.global_position) else -0.4 * delta), 0.0, 6.0)
	if (_phase2 or _hid > 3.5) and (_dread.hunts > 0 or _hunt_owed > 12.0) and not open and player_alive and not attacking and not _walled and _swipe_t < 0.0 and _grab_t <= 0.0 and _dread.mode not in DreadScript.ALONE and _dread.mode not in [DreadScript.Mode.LOOM, DreadScript.Mode.BLACKOUT, DreadScript.Mode.WALL, DreadScript.Mode.WITHDRAW, DreadScript.Mode.PEEK]:
		_owed += delta
		if _club.want(delta):
			return
	_dread.tick(delta, self, player if player_alive else null, attacking, _player_is_watching(), _phase2)
	if _dread.wants_goal and player_alive:
		_dread.goal = _pick_goal()
		_dread.wants_goal = false
	if _dread.blink > 0.0:
		if player_alive:
			var there: Vector3 = _hide.strike(_dread.over) if _dread.from_there else Vector3.INF
			_hide.let_go()
			_blink(_dread.blink, there)
		_dread.blink = 0.0
	if _dread.scare:
		_dread.scare = false
		# It is still dark: if a rack or a corner kept it away, it is there now. The face is never a face you cannot see.
		if player_alive and not open and not (_dread.placed and _dread.from_there and global_position.distance_to(player.global_position) < 20.0) and not _in_your_face():
			_blink(12.0)
		_scare()
	_hide.swing(delta)
	if _hide.on and (not player_alive or _dread.mode != DreadScript.Mode.HUNT and _dread.mode != DreadScript.Mode.PEEK):
		_hide.let_go()
	if _hide.on:
		_hide.tick(delta)
		_dread.arm = false
		_dread.swat = false
		_dread.jump = false
		_dread.swipe = false
		_swipe_t = -1.0
		_room.hidden = false
		_room.cover_t = 0.0
		_hold_view(delta)
		_dread.gloom = 1.0 - clampf(float(health) / float(HITS_TO_KILL), 0.0, 1.0)
		return
	_room.tick(delta, player if player_alive and not _walled else null)
	if _dread.hop:
		_dread.hop = false
		if player_alive and not attacking and _wall_phase == 0 and not _melee.on():
			_melee.aim = player.global_position
			_flat = global_position * Vector3(1, 0, 1)
			_walled = true
			_frame = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * _lift)
			_begin_leap(_dread.goal)
	if _dread.leap:
		# From where it was looking at you.
		_dread.leap = false
		if player_alive and not _melee.on():
			_melee.pounce()
			_blast_cd = maxf(_blast_cd, 1.8)
			_laser_cd = maxf(_laser_cd, 3.0)
	if _room.busy():
		# Not while it is climbing. That is when you shoot it.
		_dread.arm = false
		_dread.jump = false
		if &"swat" in _dread:
			_dread.set(&"swat", false)
		if _dread.mode != DreadScript.Mode.SWIPE or _swipe_t < 0.0:
			_dread.swipe = false
		_laser_cd = maxf(_laser_cd, 0.35)
		_blast_cd = maxf(_blast_cd, 0.35)
	_swipe(delta, player_alive)
	_touch(delta, player_alive)
	_hold_view(delta)
	_dread.gloom = 1.0 - clampf(float(health) / float(HITS_TO_KILL), 0.0, 1.0)
	if _dread.wall or _wall_phase != 0:
		_process_wall(delta, player_alive)
		return
	_twist = move_toward(_twist, PI if _dread.twist and not attacking else 0.0, delta * 7.0)
	if _dread.holds_fire and not attacking:
		# Attack timers wait, and it owes the player a beat afterwards.
		var beat: float = Difficulty.pick(1.0, 0.18, 0.12)
		_laser_cd = maxf(_laser_cd, beat)
		_blast_cd = maxf(_blast_cd, beat)

	# ---- What it does to you: near, the arm; far, the jump. ----
	_melee.tick(delta, player_alive)
	if _wall_phase != 0:
		return # it has just left the floor
	var laser_busy: bool = _melee.set_in()
	_laser_cd = maxf(_laser_cd - delta, 0.0)
	if not _melee.on():
		_blast_cd = maxf(_blast_cd - delta, 0.0)

	# ---- Player-relative info ----
	var to_player := Vector3.ZERO
	var dist_player: float = 0.0
	var dir_player := Vector3.ZERO
	if has_player:
		to_player = player.global_position - global_position
		to_player.y = 0.0
		dist_player = to_player.length()
		dir_player = to_player / maxf(dist_player, 0.001)

	_perched = _perched + delta if player_alive and not open and player.global_position.y > 6.0 and player.is_on_floor() else maxf(0.0, _perched - delta * 0.6)
	if player_alive and not _dead and not _melee.on() and _swipe_t < 0.0 and not _dread.holds_fire:
		if _perched > 3.2 * Difficulty.rest() and not _club.on:
			# You are up on top of something, out of reach. It comes at what you are standing on.
			_perched = 0.0
			_melee.pounce()
			_laser_cd = maxf(_laser_cd, 2.5)
			_blast_cd = maxf(_blast_cd, 1.6)
			laser_count += 1
		elif _dread.swat:
			_melee.swat()
			_blast_cd = maxf(_blast_cd, 1.0)
			_laser_cd = maxf(_laser_cd, 1.0)
		elif dist_player < Melee.REACH + 1.0 and (_blast_cd <= 0.0 or _dread.arm):
			_melee.sweep()
			_blast_cd = SWEEP_COOLDOWN * (0.75 if _phase2 else 1.0) * Difficulty.rest()
			_laser_cd = maxf(_laser_cd, 1.8)
			blast_count += 1
			_voice_on_blast()
		elif dist_player > 13.0 and (_laser_cd <= 0.0 or _dread.jump):
			_melee.pounce()
			_laser_cd = randf_range(LASER_COOLDOWN_MIN, LASER_COOLDOWN_MAX) * (0.7 if _phase2 else 1.0) * Difficulty.rest()
			_blast_cd = maxf(_blast_cd, 1.8)
			laser_count += 1
			_voice_on_laser()

	if _dread.ambush:
		_dread.ambush = false
		if player_alive and not _dead and not _melee.on() and _swipe_t < 0.0:
			_melee.pounce(true)
			_laser_cd = maxf(_laser_cd, 3.0)
			_blast_cd = maxf(_blast_cd, 2.0)
	_dread.arm = false
	_dread.swat = false
	_dread.jump = false

	# ---- Decide facing, movement and look target ----
	var want_vx: float = 0.0
	var want_vz: float = 0.0
	var has_look_target: bool = false
	var desired_yaw: float = _yaw
	if laser_busy:
		# Plant the feet and ease the body turn to a stop so the anchored
		# jump-rope sweep stays smooth and predictable in world space. The
		# head still tracks the player so the boss feels alive.
		_yaw_vel *= exp(-7.0 * delta)
		if absf(_yaw_vel) < 0.0005:
			_yaw_vel = 0.0
		_yaw = wrapf(_yaw + _yaw_vel * delta, -PI, PI)
		rotation.y = _yaw
	elif player_alive:
		# Twisted at the waist, the legs walk backwards.
		desired_yaw = atan2(dir_player.x, dir_player.z) + _twist
		has_look_target = true
		if not _blast_charging:
			# Always steer straight at the player; `_smash_through` clears the way.
			if dir_player.length_squared() > 0.001:
				# Smooth distance falloff + facing gate; the velocity spring
				# below handles the actual acceleration/deceleration curl.
				var facing: float = clampf(1.0 - (absf(angle_difference(_yaw, desired_yaw)) - 0.12) / 1.0, 0.0, 1.0)
				var dist_factor: float = clampf((dist_player - (_dread.min_dist if _dread.min_dist > 0.0 else CHASE_MIN_DISTANCE)) / 2.5, 0.0, 1.0)
				var want_speed: float = (_dread.speed if _dread.speed > 0.0 else CHASE_SPEED) * dist_factor * facing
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
				if _dread.goal != Vector3.INF:
					# In the dark it goes round you, not at you.
					var to_goal: Vector3 = (_dread.goal - global_position) * Vector3(1, 0, 1)
					var go: Vector3 = to_goal.limit_length(1.0) * _dread.speed
					want_vx = go.x
					want_vz = go.z
				if _room.hidden and _dread.mode not in DreadScript.ALONE and _dread.mode != DreadScript.Mode.BLACKOUT and _dread.mode != DreadScript.Mode.WITHDRAW and _dread.mode != DreadScript.Mode.PEEK:
					# Something is in the way, and it deals with it.
					var past: Vector3 = _room.steer(_dread.speed if _dread.speed > 0.0 else CHASE_SPEED)
					want_vx = past.x
					want_vz = past.z
	else:
		if not _blast_charging:
			_yaw_vel = lerpf(_yaw_vel, 0.0, 1.0 - exp(-4.0 * delta))
		rotation.y = _yaw

	# Critically damped yaw toward the chosen target.
	if _dread.frozen or _dread.hold:
		want_vx = 0.0
		want_vz = 0.0
	if _dread.frozen:
		_yaw_vel = 0.0
	elif has_look_target:
		var yaw_res: Vector2 = _damp_angle(_yaw, desired_yaw, _yaw_vel, YAW_SMOOTH_TIME, delta)
		var turned: float = _room.turn(_yaw, yaw_res.x, _crawl)
		_yaw_vel = yaw_res.y if turned == yaw_res.x else 0.0
		_yaw = turned
		rotation.y = _yaw

	# Smooth planar velocity (acceleration and braking).
	var quick: bool = _dread.speed > VELOCITY_MAX_SPEED
	var ease_time: float = (0.05 if _dread.speed > 18.0 else 0.14) if quick else VELOCITY_SMOOTH_TIME
	var top: float = maxf(VELOCITY_MAX_SPEED, _dread.speed)
	var dvx: Vector2 = _damp(velocity.x, want_vx, _vx_vel, ease_time, delta)
	_vx_vel = dvx.y
	velocity.x = clampf(dvx.x, -top, top)
	var dvz: Vector2 = _damp(velocity.z, want_vz, _vz_vel, ease_time, delta)
	_vz_vel = dvz.y
	velocity.z = clampf(dvz.x, -top, top)

	if _dread.frozen:
		# Not a brake: a dead stop, one foot still in the air.
		velocity.x = 0.0
		velocity.z = 0.0
		_vx_vel = 0.0
		_vz_vel = 0.0

	if not open:
		# Racks it goes through. The pillars it goes round.
		var way: Vector3 = Vaults.round_posts(global_position, Vector3(velocity.x, 0.0, velocity.z), POST_ROOM)
		if not _dread.frozen:
			way = _room.shoulder(way, _yaw, _crawl, delta)
			for q in Vaults.posts:
				# Too near one already: out from it, at a walk.
				var from := Vector3(global_position.x - q.x, 0.0, global_position.z - q.y)
				if from.length() < POST_ROOM - 0.6 and from.length() > 0.05:
					way += from.normalized() * minf((POST_ROOM - from.length()) * 3.0, 6.0)
		velocity.x = way.x
		velocity.z = way.z
	_walk_safe_reset_pose_layers()
	if open:
		global_position = _inside(global_position + velocity * delta, 0.0, 0.0, 0.0)
		return
	_smash_through()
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
	var pos: Vector3 = _base()
	var planar_delta := Vector2(pos.x - _last_anim_pos.x, pos.z - _last_anim_pos.z)
	var instant_speed: float = planar_delta.length() / maxf(delta, 0.0001)
	_last_anim_pos = pos
	if _awake() and _dread.frozen:
		_ratchet_neck(delta)
		_point_head()
		_animate_details(delta)
		return
	_planar_vel = _planar_vel.lerp((planar_delta / maxf(delta, 0.0001)).limit_length(26.0), 1.0 - exp(-10.0 * delta))
	_actual_speed = lerpf(_actual_speed, instant_speed, 1.0 - exp(-10.0 * delta))
	var speed_ratio: float = clampf(_actual_speed / CHASE_SPEED, 0.0, 1.25)

	# Smoothly fade gait amplitude in/out around a small dead zone.
	var blend_target: float = clampf((_actual_speed - 0.12) / 1.25, 0.0, 1.0)
	_pose_blend = lerpf(_pose_blend, blend_target, 1.0 - exp(-8.0 * delta))
	if _pose_blend < 0.0005 and blend_target <= 0.0:
		_pose_blend = 0.0

	_update_feet(delta)

	var r: Vector2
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
		lunge_target = -0.12 * _blast_visual_charge + 0.22 * clampf(_blast_kick, 0.0, 1.0) - 0.10 * clampf(_flinch, 0.0, 1.0) + 0.05 * _laser_pose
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

	# Now and then the head cocks to one side, fast, and stays there.
	_tilt_cd -= delta
	if _hide.on:
		_tilt = _hide.tilt
		_tilt_vel = 0.0
		_tilt_target = _tilt
		_tilt_cd = 1.0
	if _tilt_cd <= 0.0:
		var tilted: bool = absf(_tilt_target) > 0.01
		_tilt_target = 0.0 if tilted or state != State.ACTIVE else (0.36 if randf() < 0.5 else -0.36)
		_tilt_cd = randf_range(3.5, 7.0) if tilted else randf_range(0.7, 1.4)
	r = _damp(_tilt, _tilt_target, _tilt_vel, 0.07, delta)
	_tilt = r.x
	_tilt_vel = r.y

	var crawling: bool = _emerge_t < DROP_TIME if state == State.EMERGING else state == State.ACTIVE and (_dread.crawl or _melee.on() or _swipe_t >= 0.0 or (Vaults.nearest(global_position.x, global_position.z) < 6.5 or _room.hidden and _room.walls) and not _club.on)
	if _hide.on:
		_crawl = lerpf(_crawl, _hide.low, 1.0 - exp(-5.0 * delta))
	else:
		_crawl = move_toward(lerpf(_crawl, 1.0 if crawling else 0.0, 1.0 - exp(-4.5 * delta)), 1.0 if crawling else 0.0, delta * 0.15)
	_lean = lerpf(_lean, 1.0 if _dread.lean and state == State.ACTIVE else 0.0, 1.0 - exp(-12.0 * delta))
	_limp = lerpf(_limp, 1.0 if _dread.limp and state == State.ACTIVE else 0.0, 1.0 - exp(-9.0 * delta))
	_update_hands(delta)
	_crouch = lerpf(_crouch, maxf(_dread.crouch, Melee.CROUCH if _melee.fold >= 0.0 else 0.0) if state == State.ACTIVE else 0.0, 1.0 - exp(-5.0 * delta))
	if _hide.on and _hide.spot.how == Hide.How.STANDS:
		_crouch = 0.0 # as tall as it is
	_compute_pose_targets(speed_ratio)
	for j in J.COUNT:
		var res: Vector2 = _damp(_j_cur[j], _j_target[j], _j_vel[j], JOINT_SMOOTH_TIMES[j], delta)
		_j_cur[j] = res.x
		_j_vel[j] = res.y
	if _awake():
		_ratchet_neck(delta)
		if _dread.kick:
			_misfire()
	else:
		_gaze_yaw = _yaw
		_gaze_pitch = 0.2
	# Stuttering, the upper body only updates a few times a second while the
	# legs and the ground speed stay smooth: film with frames missing.
	_show_cd -= delta
	if not _dread.stutter or _show_cd <= 0.0:
		_j_show = _j_cur.duplicate()
		_show_cd = randf_range(0.06, 0.15)
	_place_mount()
	_apply_pose()
	_animate_details(delta)


## The neck does not turn, it clicks round in stops, and it has no end stop: it
## will go all the way round. The head is aimed in world space, so the body can
## crawl, twist or thrash underneath while the face stays on the player.
func _ratchet_neck(delta: float) -> void:
	if _dread.spin:
		_dread.spin = false
		_spin_left = TAU * (1.0 if randf() < 0.5 else -1.0)
	if _spin_left != 0.0:
		var turn: float = clampf(_spin_left, -19.0 * delta, 19.0 * delta)
		_gaze_yaw += turn
		_spin_left -= turn
		return
	if _hide.on and is_instance_valid(player):
		# No clicking round. It has been looking at you the whole time.
		var you: Vector3 = player.global_position + Vector3.UP * 1.2 - _head.global_position
		_gaze_yaw = lerp_angle(_gaze_yaw, atan2(you.x, you.z), 1.0 - exp(-5.0 * delta))
		_gaze_pitch = lerpf(_gaze_pitch, -atan2(you.y, Vector2(you.x, you.z).length()), 1.0 - exp(-5.0 * delta))
		return
	_neck_cd -= delta
	if _neck_cd > 0.0:
		return
	var want_yaw: float = _yaw - _twist
	var want_pitch: float = 0.2
	if _dread.limp:
		want_pitch = 1.15
	elif is_instance_valid(player) and _is_player_alive():
		var to: Vector3 = player.global_position + Vector3.UP * 1.2 - _head.global_position
		want_yaw = atan2(to.x, to.z)
		want_pitch = -atan2(to.y, Vector2(to.x, to.z).length())
	var yaw_err: float = angle_difference(_gaze_yaw, want_yaw)
	var pitch_err: float = want_pitch - _gaze_pitch
	if absf(yaw_err) + absf(pitch_err) >= 0.05:
		# Far off target it whips round in two or three cracks.
		var far: bool = absf(yaw_err) > 0.5
		_neck_cd = randf_range(0.03, 0.06) if far else randf_range(0.05, 0.16)
		_gaze_yaw += clampf(yaw_err, -1.1, 1.1) if far else clampf(yaw_err, -0.3, 0.3)
		_gaze_pitch += clampf(pitch_err, -0.3, 0.3)
		if far:
			_dread.crack()
	if _dread.frozen and absf(yaw_err) < 0.2 and randf() < 0.4:
		# Then it tips over, sometimes until the face is upside down.
		if _tilt == 0.0 or absf(_tilt) < 0.05:
			_tilt_max = PI if randf() < 0.35 else 0.7
		_tilt = clampf(_tilt + randf_range(0.14, 0.34) * (_tilt_max / 0.9) * (1.0 if _tilt >= 0.0 else -1.0), -_tilt_max, _tilt_max)
		_tilt_target = _tilt
		_tilt_cd = 0.5
		_neck_cd = randf_range(0.06, 0.14)


func _point_head() -> void:
	var face := Basis(Vector3.UP, _gaze_yaw) * Basis(Vector3.RIGHT, _gaze_pitch) * Basis(Vector3.BACK, _tilt + (randf_range(-0.22, 0.22) if _grab_t > 0.0 else 0.0))
	_head.quaternion = (_chest_off.global_transform.basis.orthonormalized().inverse() * face).get_rotation_quaternion()
	if not _hide.on:
		_crane = _crane.lerp(Vector3.ZERO, 1.0 - exp(-7.0 * get_physics_process_delta_time()))
	_head.position = HEAD_REST + _chest_off.global_transform.basis.inverse() * _crane
	_lay_neck()


## A joint fires on its own.
func _misfire() -> void:
	var j: int = [J.SHOULDER_L_X, J.SHOULDER_R_X, J.SHOULDER_L_Z, J.SHOULDER_R_Z, J.ELBOW_L, J.ELBOW_R, J.TORSO_YAW, J.TORSO_ROLL].pick_random()
	_j_vel[j] += randf_range(5.0, 11.0) * (1.0 if randf() < 0.5 else -1.0)
	_spine_vel += Vector3(randf_range(-1.2, 1.2), randf_range(-1.8, 1.8), randf_range(-1.8, 1.8))
	if randf() < 0.4:
		_tilt_vel += randf_range(-14.0, 14.0)


func _player_is_watching() -> bool:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return true
	var to: Vector3 = (global_position + Vector3.UP * 10.0 - cam.global_position).normalized()
	return to.dot(-cam.global_transform.basis.z) > 0.25


## Where it is heading, inside the hall, for the modes that do not just walk at you.
func _pick_goal() -> Vector3:
	var away: Vector3 = ((global_position - player.global_position) * Vector3(1, 0, 1)).normalized()
	var side: float = 1.0 if randf() < 0.5 else -1.0
	var p: Vector3
	match _dread.mode:
		DreadScript.Mode.DASH:
			# Zigzags in, never closer than arm's length.
			var gap: float = ((global_position - player.global_position) * Vector3(1, 0, 1)).length()
			p = player.global_position + away.rotated(Vector3.UP, side * randf_range(0.15, 0.5)) * maxf(gap - randf_range(5.0, 8.0), DreadScript.CLOSE)
		DreadScript.Mode.CIRCLE:
			p = player.global_position + away.rotated(Vector3.UP, _dread.side * 0.7) * 15.0
		DreadScript.Mode.NONE:
			p = player.global_position + away.rotated(Vector3.UP, _dread.side * 0.5) * 12.0
		DreadScript.Mode.WITHDRAW:
			# Well off, and in the open: this is when you shoot it.
			var most: float = -99.0
			for i in 14:
				var q: Vector3 = _inside(player.global_position + away.rotated(Vector3.UP, randf_range(-1.5, 1.5)) * randf_range(24.0, 32.0), 29.0, -58.0, 58.0)
				var worth: float = minf(((q - player.global_position) * Vector3(1, 0, 1)).length(), 28.0) - 0.25 * q.distance_to(global_position) - (30.0 if Vaults.blocked(player.global_position + Vector3.UP * 1.5, q + Vector3.UP * 4.0) else 0.0)
				if worth > most:
					most = worth
					p = q
		DreadScript.Mode.HUNT:
			# Never where he is already looking: he has to turn round for it.
			var look: Vector3 = (_in_view(1.0) - player.global_position).normalized()
			for i in 12:
				p = Vaults.hiding_place(player.global_position, 12.0, 27.0)
				if p == Vector3.INF or ((p - player.global_position) * Vector3(1, 0, 1)).normalized().dot(look) < 0.25:
					break
			if p == Vector3.INF:
				p = player.global_position + (_in_view(1.0) - player.global_position).normalized().rotated(Vector3.UP, side * randf_range(1.1, 2.7)) * randf_range(17.0, 24.0)
		DreadScript.Mode.HUSH when not _dread.closing:
			# Somewhere out there, off to one side, never where it was last.
			var fwd: Vector3 = (_in_view(1.0) - player.global_position).normalized()
			p = player.global_position + fwd.rotated(Vector3.UP, side * randf_range(1.0, 2.4)) * randf_range(14.0, 21.0)
		_:
			# In the dark: right in front of your eyes, or right behind your back.
			p = _in_view(-14.0 if _dread.behind else 13.0)
	p.y = global_position.y
	p = Vaults.off_posts(_inside(p, 31.5, -60.0, 62.0), POST_ROOM)
	return p if _dread.mode in DreadScript.ALONE or _dread.mode == DreadScript.Mode.BLACKOUT else _room.landing(p)


## Is his lamp on its face, with nothing between.
func lamp_on_face() -> bool:
	var host: Node = _get_effect_parent()
	var at: Vector3 = _head.global_transform * Vector3(0.0, 0.75, 1.0)
	# A pillar in the way: he has not found anything yet.
	var out: Vector3 = _hide.out() * 1.1 if _hide.on else Vector3.ZERO
	if Vaults.covered(_hide.eye(), at + out) or Vaults.post_between(player.global_position + Vector3.UP * 1.75, at + out):
		return false
	return host != null and host.has_method(&"lamp_sees") and (bool(host.call(&"lamp_sees", at, 2.4)) or _hide.on and bool(host.call(&"lamp_sees", at + _hide.out() * 1.1, 2.0)))


## Where a foot wants to stand for a body at `base` facing `yaw`.
func _foot_home(i: int, base: Vector3, yaw: float) -> Vector3:
	return _on_top(base + Basis(Vector3.UP, yaw) * Vector3((-STANCE_X if i == 0 else STANCE_X) * (0.42 if _hide.on and _hide.spot.how == Hide.How.STANDS else 1.0 + 0.4 * _crouch + 0.75 * _crawl), 0.0, 0.3 - 1.5 * _crawl))


## Beside a rack wall there is only the wall: a hand or a foot goes on top of it.
func _on_top(p: Vector3, near: float = 2.8, talons: float = 0.0) -> Vector3:
	if _hide.on:
		return _hide.keep_out(p)
	if _airborne or not (_on_its_feet() or _perched_top) or absf(p.x) > WALL_X - 1.0 and _walled:
		return p
	if talons > 0.0:
		p = _room.span(p, Vector3(sin(_yaw), 0.0, cos(_yaw)) * talons)
	# Up on something, it plants what it can on top of it.
	return _room.hold(p, maxf(near, remap(_lift, 4.0, 10.0, near, near + 3.8)) if _lift > 4.0 else near)


## Plants, lifts and places the feet. Steps are chosen from where the body is
## going, so walking, retreating, strafing and turning on the spot all work and
## the sole never slides.
func _update_feet(delta: float) -> void:
	_room.shaft = state == State.EMERGING and _emerge_t < GONE_TIME
	_room.mouth = _emerge_origin
	var base: Vector3 = _base()
	if _airborne:
		# Legs trailing, spread.
		for i in 2:
			_feet[i].pos = _foot_home(i, base, _yaw) + Basis(Vector3.UP, _yaw) * Vector3(0.0, 2.0, -6.0)
			_feet[i].t = 1.0
		return
	if not _on_its_feet():
		for i in 2:
			_feet[i].pos = _foot_home(i, base, _yaw)
			_feet[i].yaw = _yaw
			_feet[i].t = 1.0
			_feet[i].h = _room.surf(_feet[i].pos) if _perched_top else 0.0
			if _emerge_t < GONE_TIME and state == State.EMERGING:
				_feet[i].pos = _out_of_the_shaft(i, _feet[i].pos)
		return
	var vel := Vector3(_planar_vel.x, 0.0, _planar_vel.y)
	var speed: float = vel.length()
	var quick: float = clampf((speed - 5.0) / 3.0, 0.0, 1.0)
	var dur: float = lerpf(lerpf(0.78, 0.50, quick), 0.30, clampf((speed - 8.0) / 5.0, 0.0, 1.0)) * lerpf(1.0, 0.6, clampf((speed - 14.0) / 8.0, 0.0, 1.0))
	if maxf(_feet[0].strain, _feet[1].strain) > 1.0:
		dur = minf(dur, 0.2) # one of them has been left behind: it is not dragged, it is picked up
	var pause: float = lerpf(0.15, 0.04, quick)
	var swinging: int = -1
	for i in 2:
		var f: Foot = _feet[i]
		f.since += delta
		f.pos.y = base.y
		if f.t >= 1.0:
			f.h = move_toward(f.h, _room.surf(f.pos) if absf(f.pos.x) < WALL_X else 0.0, delta * 30.0)
			continue
		swinging = i
		f.t = minf(f.t + delta / dur, 1.0)
		var ahead: float = dur * (1.0 - f.t)
		var yaw_to: float = _yaw + clampf(_yaw_vel * (ahead + 0.25), -0.5, 0.5)
		_aim_step(f, _on_top(_foot_home(i, base + vel * ahead, yaw_to) + (vel * (dur * 0.5 + pause)).limit_length(4.4)))
		# Drags off the floor, hangs, then drives down.
		var e: float = smoothstep(0.06, 0.90, f.t)
		f.pos = f.from.lerp(f.to, e)
		f.pos.y = base.y
		_carry(f, e)
		f.yaw = lerp_angle(f.from_yaw, yaw_to, e)
		_phase = (-PI * 0.5 if i == 0 else PI * 0.5) + PI * e
		if f.t >= 1.0:
			f.since = 0.0
			_last_foot = i
			_double_support = 0.0
			_on_footstep(f.pos, clampf(0.75 + speed * 0.06, 0.75, 1.15))
	_step_weight = lerpf(_step_weight, 1.0 if swinging >= 0 else 0.0, 1.0 - exp(-6.0 * delta))
	if swinging >= 0:
		return
	_double_support += delta
	if _double_support < pause and maxf(_feet[0].strain, _feet[1].strain) < 1.0:
		return
	var next: int = -1
	if speed > 0.6:
		next = 1 - _last_foot
		# Start from rest, or after a change of direction, with the trailing foot.
		var dir: Vector3 = vel / speed
		if (_feet[next].pos - _feet[1 - next].pos).dot(dir) > 1.5:
			next = 1 - next
		if _feet[1 - next].strain > maxf(_feet[next].strain, 1.0):
			next = 1 - next
	else:
		var worst: float = 1.0
		for i in 2:
			var off: float = (_feet[i].pos - _foot_home(i, base, _yaw)).length() / 0.8
			off = maxf(off, absf(angle_difference(_feet[i].yaw, _yaw)) / 0.30) + (4.0 if _feet[i].strain > 1.0 else 0.0)
			if off > worst:
				worst = off
				next = i
	if next >= 0:
		_lift_off(_feet[next], _foot_home(next, base, _yaw))
		_feet[next].from_yaw = _feet[next].yaw


const SWIPE_UP: float = 0.50
const SWIPE_AT: float = 0.88 ## when it lands
var _swipe_t: float = -1.0
var _swipe_line: Array = [] ## where that forearm was last tick
var _swiped: bool = false ## this one has had you
var _swipe_up: float = SWIPE_UP
var _swipe_at: float = SWIPE_AT
var _swipe_hand: int = 0
var _swipe_mark := Vector3.ZERO

## What the rushes were for. The nearer hand goes up, the floor lights where it is coming down, and it does.
func _swipe(delta: float, player_alive: bool) -> void:
	if _dread.swipe:
		_dread.swipe = false
		if not player_alive or _walled or _airborne:
			return
		_swipe_t = 0.0
		_swiped = false
		_swipe_line = []
		_dread.spent += 1
		# The hand may wait up there. The floor still says when, and always for as long.
		var late: float = Difficulty.pick(0.0, 0.0, [0.0, 0.0, 0.28, 0.50].pick_random())
		_swipe_up = SWIPE_UP * Difficulty.warn() + late
		_swipe_at = _swipe_up + (SWIPE_AT - SWIPE_UP) * maxf(Difficulty.warn(), 0.95)
		_stuck = _dread._again <= 1
		# The last of them goes in to the wrist. While it is getting that hand back out, it is yours.
		_dread._dur = _swipe_at + (float(Difficulty.pick(1.25, 1.0, 0.75)) if _stuck else (0.48 if not Difficulty.hard else 0.34))
		var right: Vector3 = Basis(Vector3.UP, _yaw).x
		_swipe_hand = 1 if (player.global_position - global_position).dot(right) > 0.0 else 0
		_hands[_swipe_hand].from = _hands[_swipe_hand].pos
		_swipe_mark = player.global_position
		_play_sfx(&"warden_inhale", 1.0, 1.5)
	if _swipe_t < 0.0:
		return
	var was: float = _swipe_t
	_swipe_t += delta
	if is_instance_valid(player) and _swipe_t < _swipe_up:
		# Follows you, then commits.
		var v: Vector3 = player.get(&"velocity")
		var to: Vector3 = player.global_position + Vector3(v.x, 0, v.z).limit_length(10.0) * float(Difficulty.pick(0.18, 0.30, 0.34))
		var off: Vector3 = (to - global_position) * Vector3(1, 0, 1)
		_swipe_mark = global_position + off.normalized() * clampf(off.length(), 6.0, 15.5)
		_swipe_mark.y = 0.0
		_swipe_mark = Vaults.off_posts(_swipe_mark, 1.9)
	if was < _swipe_up and _swipe_t >= _swipe_up:
		thump(&"swing", _swipe_mark + Vector3.UP * 4.0, 3.0, 0.9)
		shade(_swipe_mark, 3.6, _swipe_at - _swipe_up)
	if was < _swipe_at and _swipe_t >= _swipe_at:
		_on_footstep(_swipe_mark, 1.5, true)
		thump(&"slam", _swipe_mark, 4.0)
		_crater(_swipe_mark, 2.6)
		var host: Node = _get_effect_parent()
		if host != null and host.has_method(&"destroy_obstacles_in_radius"):
			host.call(&"destroy_obstacles_in_radius", _swipe_mark, 3.4, _swipe_mark, 9.0)
		_touch_cd = 0.9
		if _stuck:
			_dread._say(preload("res://audio/sfx/warden_scrape.wav"), 3.0, 0.8)
	if _swipe_t >= _swipe_at - 0.07:
		# The arm as it is drawn, on its way down and as it hits. Anywhere else it missed.
		var line: Array = forearm(_swipe_hand)
		if player_alive and not _swiped and _swipe_t < _swipe_at + 0.09 and Melee.touches(_swipe_line if not _swipe_line.is_empty() else line, line, player.global_position) and not Vaults.blocked(_swipe_mark + Vector3.UP * 1.2, player.global_position + Vector3.UP * 1.2):
			_swiped = true
			var out: Vector3 = (player.global_position - _swipe_mark) * Vector3(1, 0, 1)
			strike_him(32.0, _swipe_mark, 40.0, (out.normalized() if out.length() > 0.2 else Basis(Vector3.UP, _yaw).z) * 13.0, 7.5)
		_swipe_line = line
	if _swipe_t > _dread._dur - 0.05:
		_swipe_t = -1.0


const TOUCH: float = 2.4 ## how near a hand has to come to be touching you
var _touch_cd: float = 0.0
var _stuck: bool = false

## Its hand is in the floor and it cannot use it.
func is_stuck() -> bool:
	return _stuck and _swipe_t >= _swipe_at


## Its hands are things you walk round, not through. Walking, they only push you
## aside: what hurts is a blow it wound up for, and nothing else.
func _touch(delta: float, player_alive: bool) -> void:
	_touch_cd = maxf(_touch_cd - delta, 0.0)
	for i in 2:
		var h: Foot = _hands[i]
		var striking: bool = _swipe_t >= 0.0 and i == _swipe_hand
		if not player_alive or _walled or _airborne or _crawl < 0.5 and not striking or striking and _swipe_t < _swipe_at:
			continue
		var off: Vector3 = (player.global_position - h.pos) * Vector3(1, 0, 1)
		if off.length() > TOUCH or absf(player.global_position.y - h.pos.y) > 2.6:
			continue
		if player is CharacterBody3D:
			var out: Vector3 = off.normalized() if off.length() > 0.05 else Basis(Vector3.UP, _yaw).z
			(player as CharacterBody3D).move_and_collide(out * minf(TOUCH - off.length(), 14.0 * delta))


## Two-bone solve from each hip to its foot, in rig space.
func _solve_legs() -> void:
	if not is_inside_tree():
		return
	var inv: Transform3D = _rig.global_transform.affine_inverse()
	var inv_rot: Basis = _rig.global_transform.basis.orthonormalized().inverse()
	var heading := Basis(Vector3.UP, _yaw)
	for i in 2:
		var f: Foot = _feet[i]
		var lift: float = 0.0
		var pitch: float = 0.0
		if f.t < 1.0:
			lift = 1.9 * sin(PI * pow(f.t, 1.25))
			pitch = 0.62 * sin(PI * clampf(f.t / 0.62, 0.0, 1.0)) + 0.30 * (1.0 - smoothstep(0.0, 0.2, f.t)) - 0.26 * smoothstep(0.62, 0.95, f.t)
		else:
			pitch = -0.26 * exp(-f.since * 14.0)
			# The heel peels up as the body passes over the foot.
			var trail: float = -((f.pos - _base()) * heading).z
			pitch = maxf(pitch, 0.30 * smoothstep(1.4, 3.6, trail) * _pose_blend) if trail > 1.4 else pitch
		var face := Basis(Vector3.UP, f.yaw + (-0.12 if i == 0 else 0.12)) * Basis(Vector3.RIGHT, pitch)
		# Roll over the ball when the heel is up, over the heel when the toe is.
		var pivot := Vector3(0.0, -ANKLE_H, 3.2 if pitch > 0.0 else -1.4) * RIG_SCALE
		var flat_pivot: Vector3 = Basis(Vector3.UP, f.yaw) * pivot
		var ground: Transform3D = _under(f)
		if _airborne:
			ground.origin = _clear_of(f, ground.origin, 1.9)
		var ankle_w: Vector3 = ground * (Vector3.UP * (ANKLE_H * RIG_SCALE + 0.12 + lift) + flat_pivot - face * pivot)
		face = ground.basis * face
		var hip: Node3D = _leg_l if i == 0 else _leg_r
		var knee: Node3D = _knee_l if i == 0 else _knee_r
		var ankle: Node3D = _ankle_l if i == 0 else _ankle_r
		var d: Vector3 = inv * ankle_w - hip.position
		var l: float = clampf(d.length(), 2.0, (THIGH + SHIN) * 0.998)
		var side: float = Vector2(d.x, d.y).length()
		var bend: float = acos(clampf((THIGH * THIGH + l * l - SHIN * SHIN) / (2.0 * THIGH * l), -1.0, 1.0))
		var knee_in: float = acos(clampf((THIGH * THIGH + SHIN * SHIN - l * l) / (2.0 * THIGH * SHIN), -1.0, 1.0))
		hip.basis = Basis(Vector3.BACK, atan2(d.x, -d.y)) * Basis(Vector3.RIGHT, -(atan2(d.z, side) + bend))
		if _crawl > 0.001:
			# Crawling, the knees fold up and out like a spider's.
			hip.basis = Basis(d.normalized(), (0.85 if i == 0 else -0.85) * _crawl) * hip.basis
		f.strain = d.length() / ((THIGH + SHIN) * 0.998)
		# And whichever way keeps them out of what is beside it.
		var hip_w: Vector3 = _rig.global_transform * hip.position
		var knee_r: Vector3 = hip.basis * Vector3(0.0, -THIGH, 0.0)
		var along: Vector3 = d.normalized()
		var best: float = _room.swivel(hip_w, ankle_w, func(a: float) -> Vector3: return _rig.global_transform * (hip.position + knee_r.rotated(along, a)), f.swing, _club.on)
		f.swing = lerpf(f.swing, best, 1.0 - exp(-12.0 * get_physics_process_delta_time()))
		hip.basis = Basis(along, f.swing) * hip.basis
		knee.basis = Basis(Vector3.RIGHT, PI - knee_in)
		ankle.basis = (hip.basis * knee.basis).inverse() * inv_rot * face


## Braced against the side of the shaft on the way up, and then out over the edge of it, one after the other.
func _out_of_the_shaft(i: int, p: Vector3) -> Vector3:
	var off: Vector3 = (p - _emerge_origin) * Vector3(1, 0, 1)
	var wall: Vector3 = _emerge_origin + off.limit_length(6.6)
	wall.y = p.y
	var out: float = clampf((_emerge_t - (RISE_TIME - 1.25 + 0.55 * float(i))) / 0.55, 0.0, 1.0)
	if out <= 0.0:
		return wall
	var edge: Vector3 = _emerge_origin + off.normalized() * 10.6
	var up: Vector3 = wall
	up.y = lerpf(wall.y, 0.0, smoothstep(0.0, 0.55, out)) + 3.0 * sin(PI * out)
	return up.lerp(Vector3(edge.x, up.y, edge.z), smoothstep(0.35, 1.0, out))


## Where a hand wants to be planted while crawling.
func _hand_home(i: int, base: Vector3) -> Vector3:
	return _on_top(base + Basis(Vector3.UP, _yaw) * Vector3(-5.9 if i == 0 else 5.9, 0.0, 7.4), 3.6, 4.6)


## The step it is taking: up first and then across to somewhere higher, across and then down to somewhere lower.
func _carry(f: Foot, e: float) -> void:
	var h1: float = _room.surf(f.to) if absf(f.to.x) < WALL_X else 0.0
	var k: float = smoothstep(0.0, 0.42, e) if h1 > f.h0 else smoothstep(0.60, 1.0, e)
	f.h = lerpf(f.h0, h1, k) + f.over * sin(PI * e)


func _lift_off(f: Foot, to: Vector3) -> void:
	f.t = 0.0
	f.from = f.pos
	f.to = to
	f.h0 = f.h
	f.over = 0.0
	if absf(f.pos.x) > WALL_X or absf(to.x) > WALL_X:
		return
	var high: float = maxf(f.h, _room.surf(to))
	for k: float in [0.25, 0.4, 0.5, 0.6, 0.75]:
		if _room.surf(f.pos.lerp(to, k)) > high + 1.0:
			f.over = Room.TOP + 1.0 - high


## It does not change its mind half way through a step about whether it is going up on something.
func _aim_step(f: Foot, to: Vector3) -> void:
	if f.t < 0.35 or absf(_room.surf(to) - _room.surf(f.to)) < 1.0:
		f.to = to


func _under(f: Foot) -> Transform3D:
	if _airborne or absf(f.pos.x) > WALL_X:
		return _fold(f.pos)
	return Transform3D(Basis.IDENTITY, f.pos + Vector3.UP * f.h)


## The arms are front legs in the crawl: same rule as the feet, planted or moving.
func _update_hands(delta: float) -> void:
	var base: Vector3 = _base()
	if _airborne:
		# Hands first, claws open.
		for i in 2:
			_hands[i].pos = _hand_home(i, base) + Basis(Vector3.UP, _yaw) * Vector3(0.0, 6.0, 4.5)
			if _wall_phase == 3 and not _knocked:
				# And then both of them, down, on you.
				var k: float = clampf(_wall_t / _leap_secs, 0.0, 1.0)
				_hands[i].pos = _hands[i].pos.lerp(fist(i), smoothstep(0.55, 1.0, k))
			_hands[i].t = 1.0
		return
	if state == State.EMERGING and _emerge_t < RISE_TIME - 0.9:
		# Up over the rim, one and then the other, and they hold.
		for i in 2:
			var up: float = clampf((_emerge_t - CLAW_TIME - 1.1 * float(i)) / 0.28, 0.0, 1.0)
			var rim: Vector3 = _emerge_origin + Vector3(-3.7 if i == 0 else 3.7, 0.17, 8.2)
			# Up the inside of it, and then over.
			var at: Vector3 = (_emerge_origin + Vector3(-3.4 if i == 0 else 3.4, 0.0, 0.5)).lerp(rim, smoothstep(0.45, 1.0, up))
			at.y = lerpf(-14.0, 0.17, smoothstep(0.0, 0.6, up)) + 3.5 * sin(PI * up)
			_hands[i].pos = at
			_hands[i].h = 0.0
			if up >= 1.0 and _hands[i].t < 1.0:
				_on_footstep(rim, 0.9, true)
				# Whatever was stood there is not stood there now.
				var near: Node = _get_effect_parent()
				if near != null and near.has_method(&"destroy_obstacles_in_radius"):
					near.call(&"destroy_obstacles_in_radius", rim, 6.5, _emerge_origin, 9.0)
			_hands[i].t = 1.0 if up >= 1.0 or up <= 0.0 else 0.999
		return
	if _crawl < 0.25 and _swipe_t < 0.0 and _melee.t < 0.0:
		for i in 2:
			_hands[i].pos = _hand_home(i, base)
			_hands[i].t = 1.0
			_hands[i].h = _room.surf(_hands[i].pos)
		return
	var vel := Vector3(_planar_vel.x, 0.0, _planar_vel.y)
	var dur: float = lerpf(0.42, 0.15, clampf(vel.length() / 20.0, 0.0, 1.0))
	var busy: bool = false
	var laser_on: bool = is_instance_valid(_active_laser)
	for i in 2:
		var h: Foot = _hands[i]
		if _swipe_t >= 0.0 and i == _swipe_hand:
			# Up over its head, and down through where you are.
			var up: Vector3 = base + Basis(Vector3.UP, _yaw) * Vector3(-3.4 if i == 0 else 3.4, 13.0, 5.0)
			var k: float = smoothstep(0.0, SWIPE_UP * Difficulty.warn(), _swipe_t)
			var hit: float = clampf((_swipe_t - _swipe_at + 0.11) / 0.11, 0.0, 1.0)
			h.pos = h.from.lerp(up, k).lerp(_swipe_mark, hit * hit)
			h.t = 1.0
			h.h = move_toward(h.h, 0.0, delta * 40.0)
			continue
		if _melee.t >= 0.0 and i == _melee.hand:
			h.pos = _melee.hand_at()
			h.t = 1.0
			h.h = move_toward(h.h, 0.0, delta * 40.0)
			if not open:
				# An arm does not go through a pillar: it folds in, and past it.
				var arm: Vector3 = (h.pos - global_position) * Vector3(1, 0, 1)
				var far: float = arm.length()
				for a: float in [-0.24, -0.12, 0.0, 0.12, 0.24]:
					far = minf(far, Vaults.reach(global_position + Vector3.UP * 1.5, arm.normalized().rotated(Vector3.UP, a), far + 1.6) - 1.6 + 6.0 * absf(a))
				far = maxf(far, 4.5)
				h.push = h.push.lerp(arm.normalized() * (far - arm.length()), 1.0 - exp(-30.0 * delta))
				h.pos += h.push
			continue
		h.pos.y = base.y
		if h.t >= 1.0:
			h.h = move_toward(h.h, _room.surf(h.pos) if absf(h.pos.x) < WALL_X else 0.0, delta * 30.0)
			continue
		busy = true
		h.t = minf(h.t + delta / dur, 1.0)
		_aim_step(h, _on_top(_hand_home(i, base + vel * dur * (1.0 - h.t)) + (vel * dur * 0.7).limit_length(3.2), 3.6, 4.6))
		h.pos = h.from.lerp(h.to, smoothstep(0.05, 0.9, h.t))
		_carry(h, smoothstep(0.05, 0.9, h.t))
		if h.t >= 1.0:
			_on_footstep(h.pos, 0.45, true)
	var worst: float = 1.6
	var next: int = -1
	for i in 2:
		if _hide.grip(i) > 0.0 or _hands[i].t < 1.0 or busy and _hands[i].strain < 1.0 or laser_on and i == LASER_HAND or _swipe_t >= 0.0 and i == _swipe_hand or _melee.t >= 0.0 and i == _melee.hand:
			continue
		var off: float = _hands[i].pos.distance_to(_hand_home(i, base)) + (4.0 if _hands[i].strain > 1.0 else 0.0)
		if off > worst:
			worst = off
			next = i
	if next >= 0:
		_lift_off(_hands[next], _hand_home(next, base))


## Nothing to hold on to where it just stands: its arms hang.
func _grips(i: int) -> float:
	return 0.0 if _hide.on and _hide.spot.how == Hide.How.STANDS else _hide.grip(i)


static func _limb_basis(down: Vector3, fwd: Vector3) -> Basis:
	var y: Vector3 = -down.normalized()
	var x: Vector3 = y.cross(fwd).normalized()
	return Basis(x, y, x.cross(y))


## Plants the knuckles, elbows cocked out and high, guns level along the floor.
func _solve_arms() -> void:
	if _crawl < 0.01 and _club.grip < 0.01 and not _hide.on or not is_inside_tree():
		return
	var inv: Transform3D = _chest_off.global_transform.affine_inverse()
	var turn: Basis = _frame.basis * Basis(Vector3.UP, _yaw)
	var ahead: Vector3 = turn.z
	var out: Vector3 = turn.x
	for i in 2:
		var h: Foot = _hands[i]
		var arm: Node3D = _arm_l if i == 0 else _arm_r
		var elbow: Node3D = _elbow_l if i == 0 else _elbow_r
		var lift: float = 2.6 * sin(PI * h.t) if h.t < 1.0 else 0.0
		var ground: Transform3D = _under(h)
		# Up on its fingertips. Flat, when it is hitting something with it.
		var hitting: bool = h.t >= 1.0 and not _airborne and (h.pos.distance_to(h.was) > 4.0 * get_physics_process_delta_time() and (_swipe_t >= 0.0 and i == _swipe_hand or _melee.t >= 0.0 and i == _melee.hand) or i == _swipe_hand and is_stuck())
		h.was = h.pos
		h.palm = lerpf(h.palm, 0.75 if hitting and _crawl > 0.25 else Room.PALM, 1.0 - exp(-(22.0 if hitting else 7.0) * get_physics_process_delta_time()))
		var at: Vector3 = ground * (Vector3.UP * (h.palm + lift))
		if _club.grip <= 0.0:
			at = _clear_of(h, at, 0.6)
		if i == LASER_HAND and _laser_pose > 0.01 and is_instance_valid(_active_laser):
			at = at.lerp(laser_hand(_active_laser.aim_yaw) + Vector3.UP * 1.5, smoothstep(0.05, 0.75, _laser_pose))
		if _club.grip > 0.0:
			at = at.lerp(_club.hand(i), _club.grip) if _crawl > 0.01 else _club.hand(i)
		var edge: float = _grips(i)
		if edge > 0.0:
			# Up and out from behind it, and then on to it.
			at = at.lerp(_hide.palm(i), edge) + _hide.out() * 2.6 * sin(PI * edge)
		# It does not fit between the pillars square on: the shoulder on that side is pulled in.
		h.tuck = lerpf(h.tuck, _room.tight(_chest_off.global_transform * Vector3(-SHO.x if i == 0 else SHO.x, arm.position.y, arm.position.z)) * _crawl if _club.grip <= 0.0 else 0.0, 1.0 - exp(-9.0 * get_physics_process_delta_time()))
		arm.position.x = (-SHO.x if i == 0 else SHO.x) * (1.0 - 0.36 * h.tuck)
		var d: Vector3 = inv * at - arm.position
		var l: float = clampf(d.length(), 1.5, (UPPER_ARM + FOREARM) * 0.997)
		h.strain = d.length() / ((UPPER_ARM + FOREARM) * 0.997)
		var dn: Vector3 = d.normalized()
		var pole: Vector3 = inv.basis * (out * (-1.0 if i == 0 else 1.0) + _frame.basis.y * 0.7 - ahead * 0.5)
		if state == State.EMERGING and _emerge_t < RISE_TIME:
			pole = inv.basis * (Vector3.UP * 1.6 + out * (-0.12 if i == 0 else 0.12))
		if _hide.on and _hide.spot.how == Hide.How.STANDS:
			pole = inv.basis * (Vector3.DOWN + out * (-0.5 if i == 0 else 0.5))
		pole = (pole - dn * pole.dot(dn)).normalized()
		var a: float = acos(clampf((UPPER_ARM * UPPER_ARM + l * l - FOREARM * FOREARM) / (2.0 * UPPER_ARM * l), -1.0, 1.0))
		if _crawl > 0.1:
			var chest: Transform3D = _chest_off.global_transform
			var best: float = _room.swivel(chest * arm.position, at, func(q: float) -> Vector3: return chest * (arm.position + (dn * cos(a) + pole.rotated(dn, q) * sin(a)) * UPPER_ARM), h.swing, _club.on)
			h.swing = lerpf(h.swing, best, 1.0 - exp(-12.0 * get_physics_process_delta_time()))
			pole = pole.rotated(dn, h.swing)
		var upper: Vector3 = dn * cos(a) + pole * sin(a)
		var lower: Vector3 = (dn * l - upper * UPPER_ARM).normalized()
		var fwd: Vector3 = (inv.basis * ahead).normalized()
		var arm_b: Basis = _limb_basis(upper, fwd)
		if edge > 0.0:
			fwd = fwd.lerp((inv.basis * (_hide.spot.across as Vector3)).normalized(), edge)
		var elbow_b: Basis = arm_b.inverse() * _limb_basis(lower, fwd)
		var k: float = maxf(maxf(smoothstep(0.0, 0.85, _crawl), _club.grip), smoothstep(0.0, 0.4, edge))
		arm.quaternion = arm.quaternion.slerp(arm_b.get_rotation_quaternion(), k)
		elbow.quaternion = elbow.quaternion.slerp(elbow_b.get_rotation_quaternion(), k)


## Kept out of things on its way through the air, without snapping from one side of them to the other.
func _clear_of(f: Foot, at: Vector3, r: float) -> Vector3:
	var off: Vector3 = _room.clear(at, r, _club.on) - at
	f.push = f.push.lerp(off, 1.0 - exp(-24.0 * get_physics_process_delta_time())) if off.length() < 12.0 else off
	return at + f.push


## Nothing to do with them: straight down, all together.
func _let_hang(chains: Array, side: float, k: float) -> void:
	for f in chains.size():
		for j in 3:
			var n: Node3D = chains[f][j]
			var fan: float = (-0.12 * side if f == 4 else (float(f) - 1.5) * 0.02) if j == 0 else 0.0
			n.quaternion = n.quaternion.slerp(Quaternion.from_euler(Vector3(n.rotation.x, 0.0, fan)), k)


## Its talons on the ground, whatever the arm is doing, and the loose cables lying on it.
func _put_fingers_down(k: float) -> void:
	for i in 2:
		if state != State.DEAD and not _airborne and _crawl < 0.2 and _club.grip < 0.01 and _grips(i) < 0.01 and _laser_pose < 0.05:
			_let_hang(_fingers[i], 1.0 if i == 1 else -1.0, k)
			continue
		var elbow: Node3D = _elbow_l if i == 0 else _elbow_r
		var palm: Vector3 = elbow.global_transform * Vector3(0.0, -FOREARM, 0.0)
		var ground: Transform3D = _under(_hands[i]) if state != State.DEAD else Transform3D(Basis.IDENTITY, Vector3(palm.x, _room.surf(palm) if palm.y > Room.TOP - 1.0 else 0.0, palm.z))
		if _airborne:
			ground = Transform3D(Basis.IDENTITY, Vector3(palm.x, _room.surf(palm), palm.z))
		if _room.shaft and palm.y < 0.4:
			continue
		if _grips(i) > 0.15:
			_hide.curl(_fingers[i], k)
			continue
		var n: Vector3 = ground.basis.y
		var out: Vector3 = _mount.global_basis.orthonormalized().z + (palm - (_arm_l if i == 0 else _arm_r).global_position).normalized() * 0.7
		out = (out - n * out.dot(n)).normalized()
		_room.fingers(_fingers[i], out, (out + out.cross(n) * (1.0 if i == 0 else -1.0)).normalized(), ground.origin, n, k)


## Claw marks torn into whatever it climbs, still hot when they are made.
func _build_gouges() -> void:
	if _gouge_tex.is_empty():
		var cut := Image.create(96, 96, true, Image.FORMAT_RGBA8)
		var hot := Image.create(96, 96, true, Image.FORMAT_RGBA8)
		for y in 96:
			for x in 96:
				var v: float = float(y) / 95.0
				var best: float = 0.0
				for k in 4:
					var cx: float = 0.2 + 0.2 * float(k) + 0.05 * sin(v * 3.0 + float(k))
					var w: float = 0.045 * sin(PI * clampf(v * 1.15 - 0.04 * float(k % 3), 0.0, 1.0))
					best = maxf(best, 1.0 - smoothstep(w * 0.5, w + 0.004, absf(float(x) / 95.0 - cx)))
				cut.set_pixel(x, y, Color(0.008, 0.006, 0.006, best))
				hot.set_pixel(x, y, Color(best, best * 0.28, best * 0.05, best))
		cut.generate_mipmaps()
		hot.generate_mipmaps()
		_gouge_tex = [ImageTexture.create_from_image(cut), ImageTexture.create_from_image(hot)]
	for i in 28:
		var d := Decal.new()
		d.top_level = true
		d.size = Vector3(3.6, 1.6, 5.0)
		d.texture_albedo = _gouge_tex[0]
		d.visible = false
		add_child(d)
		_gouges.append(d)


func _gouge(at: Vector3) -> void:
	if _gouges.is_empty():
		return
	var d: Decal = _gouges[_gouge_i]
	_gouge_i = (_gouge_i + 1) % _gouges.size()
	var ground: Transform3D = _fold(at)
	d.global_transform = Transform3D(ground.basis * Basis(Vector3.UP, _yaw + randf_range(-0.4, 0.4)), ground.origin)
	d.visible = true
	d.emission_energy = 5.0
	d.create_tween().tween_property(d, ^"emission_energy", 0.0, 2.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


## The same marks in the side of something, still hot for `secs`.
func gouge_on(where: Transform3D, secs: float) -> void:
	if _gouges.is_empty():
		return
	var d: Decal = _gouges[_gouge_i]
	_gouge_i = (_gouge_i + 1) % _gouges.size()
	d.global_transform = where
	d.visible = true
	d.emission_energy = 1.6
	d.create_tween().tween_property(d, ^"emission_energy", 0.0, secs).set_ease(Tween.EASE_IN)


func _on_footstep(at: Vector3, strength: float = 1.0, claw: bool = false) -> void:
	# Weight settle impulse: the damped `_step_impact` spring turns this into a
	# rig dip + torso nod on each plant.
	_step_impact_vel = clampf(_step_impact_vel - 3.4 * strength, -4.5, 0.0)
	var foot_world: Vector3 = _fold(at + Basis(Vector3.UP, _yaw) * Vector3(0.0, 0.0, 0.8)) * Vector3(0.0, 0.06, 0.0)
	stomped.emit(foot_world, strength)
	if state != State.EMERGING and (claw or (_walled and not _airborne)):
		_gouge(at)
	# Every hand and every foot is heard going down, and now and then what it is hung from.
	if strength < 1.45:
		var soft: float = -9.0 * _dread.still
		if claw:
			thump(&"claw", at, lerpf(-5.0, 1.0, clampf(strength, 0.0, 1.0)) + soft)
		else:
			thump(&"step", at, -1.0 + 2.0 * strength + soft)
		if randf() < 0.10:
			thump(&"groan", global_position + Vector3.UP * 7.0, -7.0 + soft)
	if claw or _crawl > 0.5:
		_claw_audio.volume_db = lerpf(_claw_db, _claw_db - 13.0, _dread.still) - 10.0 # only the depth under the other one
		_claw_audio.play()
	if not claw and _step_audio != null and _step_audio.stream != null:
		_step_audio.pitch_scale = randf_range(0.72, 0.82)
		_step_audio.volume_db = -26.0 * _dread.still - 12.0 + 3.0 * (1.0 - strength)
		_step_audio.play()
	# Only when all of it lands. Every step would be a shake that never stops.
	if strength > 1.4 and player != null and is_instance_valid(player) and player is Node3D and player.has_method(&"add_camera_shake_trauma"):
		var dist: float = (player as Node3D).global_position.distance_to(global_position)
		if dist < 40.0:
			var amount: float = (1.0 - _dread.still) * lerpf(0.20, 0.025, clampf(dist / 40.0, 0.0, 1.0)) * strength
			player.rpc(&"add_camera_shake_trauma", amount)


func _compute_pose_targets(speed_ratio: float) -> void:
	var b: float = _pose_blend
	var s: float = sin(_phase)
	var c: float = cos(_phase)
	var breathe: float = sin(_t * 1.35)
	var idle: float = 1.0 - b

	var charge: float = _blast_visual_charge
	var kick: float = _blast_kick
	var step: float = _step_impact
	var w: float = maxf(b, _step_weight)

	# ---- Arms: they hang. Straight down, and they do not swing. ----
	var arm_l_x: float = 0.02 + 0.05 * b * s
	var arm_r_x: float = 0.02 - 0.05 * b * s
	var elbow_l: float = -0.07 + 0.04 * b * s - 0.30 * _crouch
	var elbow_r: float = -0.07 - 0.04 * b * s - 0.30 * _crouch
	arm_l_x -= 0.40 * _crouch
	arm_r_x -= 0.40 * _crouch
	elbow_l -= 0.18 * _crouch
	elbow_r -= 0.18 * _crouch
	arm_l_x -= 0.55 * _limp
	arm_r_x -= 0.55 * _limp
	elbow_l += 0.35 * _limp
	elbow_r += 0.35 * _limp
	var splay: float = 0.0 + 0.30 * _crouch

	# Blast telegraph: raise both cannons outward with a charge tremble, then
	# thrust forward on release (kick impulse).
	if charge > 0.0001 or kick > 0.0001:
		var tremble: float = sin(_t * 38.0) * 0.022 * charge
		arm_l_x += -0.52 * charge + tremble - 0.32 * kick
		arm_r_x += -0.52 * charge - tremble - 0.32 * kick
		elbow_l += 0.34 * charge - 0.16 * kick
		elbow_r += 0.34 * charge - 0.16 * kick
	# Roar: arms thrown wide, everything shaking.
	var shake: float = sin(_t * 47.0) * 0.03 * _roar
	arm_l_x += 0.42 * _roar + shake
	arm_r_x += 0.42 * _roar - shake
	elbow_l -= 0.20 * _roar
	elbow_r -= 0.20 * _roar

	var laser: float = _laser_pose

	_j_target[J.SHOULDER_L_X] = arm_l_x
	_j_target[J.SHOULDER_R_X] = arm_r_x
	_j_target[J.SHOULDER_L_Z] = -splay - 0.55 * charge - 0.62 * _roar
	_j_target[J.SHOULDER_R_Z] = splay + 0.55 * charge + 0.62 * _roar
	_j_target[J.ELBOW_L] = elbow_l
	_j_target[J.ELBOW_R] = elbow_r

	# ---- Torso: forward lean with speed, counter-rotation, turn lean ----
	var turn_lean: float = clampf(_yaw_vel * 0.035, -0.075, 0.075)
	var flinch: float = clampf(_flinch, 0.0, 1.0)
	var backstep: float = _backstep_blend
	# Under the pillar it bends back; after it, right over.
	var back: float = maxf(-_club.swing, 0.0)
	var over: float = maxf(_club.swing, 0.0)
	_j_target[J.TORSO_PITCH] = -0.42 * back + 0.72 * over + 0.07 + 0.10 * b + 0.42 * _crouch + 0.95 * _crawl + 0.22 * _lean + 0.55 * _limp + 0.22 * _bow + 0.16 * _roar + 0.028 * breathe * idle + 0.07 * b * clampf(speed_ratio, 0.0, 1.0) - 0.14 * charge + 0.10 * kick + _emerge_torso_bias - 0.10 * flinch - 0.09 * step + 0.02 * laser - 0.07 * backstep
	_j_target[J.TORSO_ROLL] = -0.10 * c * w + turn_lean + 0.12 * c * _crawl + 0.12 * _limp + 0.03 * flinch * sin(_t * 38.0) + 0.03 * laser
	_j_target[J.TORSO_YAW] = -_twist - 0.17 * s * b + 0.03 * sin(_t * 0.5) * idle + (0.55 * angle_difference(_yaw, _active_laser.aim_yaw) if is_instance_valid(_active_laser) else 0.0) * laser
	_j_target[J.TORSO_Y] = 0.018 * sin(_t * 2.7) * b - 0.14 * flinch

	# ---- Head: look toward the player, damped micro-sway at idle ----
	_j_target[J.HEAD_YAW] = _head_yaw_target + 0.018 * sin(_t * 0.7) * idle
	_j_target[J.HEAD_PITCH] = _head_pitch_target - 0.22 - 0.60 * _crouch + 0.30 * _bow - 0.12 * _roar + 0.05 * sin(_t * 51.0) * _roar + 0.02 * breathe * idle - clampf(_yaw_vel * 0.02, -0.04, 0.04) + 0.10 * charge + 0.05 * kick + 0.15 * flinch + 0.05 * laser

	# ---- Rig: weight shift over the stance leg, bob, roll ----
	# The body vaults over the planted leg and drops onto the next one.
	var bob: float = 0.42 * absf(c) * w - 0.30 * b
	_j_target[J.RIG_Y] = -0.9 * back - 2.6 * over - 0.10 - 1.0 * b - 3.6 * _crouch - 8.0 * _crawl - 1.5 * _lean - 1.6 * _limp + bob + idle * 0.05 * breathe + _emerge_rig_y - 0.55 * charge + 0.06 * kick + 0.75 * step - 0.35 * backstep - 0.55 * _roar
	_j_target[J.RIG_X] = 0.85 * c * w + 0.05 * laser
	_j_target[J.RIG_ROLL] = 0.05 * c * w + _emerge_roll + clampf(_yaw_vel * 0.014, -0.03, 0.03)
	_j_target[J.RIG_PITCH] = 0.0


func _apply_pose() -> void:
	if _torso == null:
		return
	_arm_l.rotation.x = _j_show[J.SHOULDER_L_X]
	_arm_r.rotation.x = _j_show[J.SHOULDER_R_X]
	_arm_l.rotation.z = _j_show[J.SHOULDER_L_Z]
	_arm_r.rotation.z = _j_show[J.SHOULDER_R_Z]
	_elbow_l.rotation.x = _j_show[J.ELBOW_L]
	_elbow_r.rotation.x = _j_show[J.ELBOW_R]

	_torso.rotation.x = _j_show[J.TORSO_PITCH]
	_torso.rotation.z = _j_show[J.TORSO_ROLL]
	_torso.rotation.y = _j_show[J.TORSO_YAW]
	_torso.position.y = TORSO_Y + _j_show[J.TORSO_Y]

	if _chest != null:
		var sb: float = _pose_blend
		var want := Vector3(
			0.12 + 0.22 * _crouch + 0.30 * _crawl + 0.10 * _roar + 0.05 * sin(_t * 1.35) * (1.0 - sb) + 0.06 * sb * cos(2.0 * _phase) - 0.6 * _j_show[J.TORSO_PITCH] * 0.4 + 0.18 * _blast_visual_charge - 0.12 * _blast_kick,
			-(0.12 + 0.26 * _crawl) * sin(_phase) * sb + 0.5 * clampf(_yaw_vel * 0.06, -0.12, 0.12) - 0.04 * _laser_pose,
			(0.06 + 0.16 * _crawl) * cos(_phase) * sb - 0.6 * _j_show[J.RIG_ROLL] + 0.02 * sin(_t * 0.9) * (1.0 - sb))
		var dt: float = get_physics_process_delta_time()
		_spine_vel += ((want - _spine) * 38.0 - _spine_vel * 7.5) * dt
		_spine += _spine_vel * dt
		_chest.rotation = _spine
	# Low, but never with its hips in the floor.
	var sunk: float = _j_show[J.RIG_Y] + HIP_Y - 1.7
	_rig.position = Vector3(_j_show[J.RIG_X], _j_show[J.RIG_Y] + (0.5 * (sqrt(sunk * sunk + 0.25) - sunk)), _lunge_z - 3.5 * _crawl + 2.5 * _lean)
	_rig.rotation.z = _j_show[J.RIG_ROLL] + _hide.sway()
	_rig.rotation.x = _j_show[J.RIG_PITCH]
	_rig.rotation.y = 0.10 * sin(_phase) * _pose_blend
	# Whatever they were last holding is forgotten: they hang.
	var plumb: float = (_torso.rotation.x + (_chest.rotation.x if _chest != null else 0.0)) * (1.0 - clampf(_roar + _blast_visual_charge, 0.0, 1.0))
	_arm_l.rotation = Vector3(_arm_l.rotation.x - plumb, 0.0, _arm_l.rotation.z)
	_arm_r.rotation = Vector3(_arm_r.rotation.x - plumb, 0.0, _arm_r.rotation.z)
	_elbow_l.rotation = Vector3(_elbow_l.rotation.x, 0.0, 0.0)
	_elbow_r.rotation = Vector3(_elbow_r.rotation.x, 0.0, 0.0)
	_solve_legs()
	_solve_arms()
	if _club != null and _club.on and is_inside_tree():
		_club.carry(_elbow_l.global_transform * Vector3(0.0, -FOREARM + 0.2, 0.3), _elbow_r.global_transform * Vector3(0.0, -FOREARM + 0.2, 0.3))
	if _awake():
		_point_head()
	else:
		_head.rotation = Vector3(_j_show[J.HEAD_PITCH], _j_show[J.HEAD_YAW], _tilt)
		_lay_neck()


# ---------------------------------------------------------------------------
# Glow / combat
# ---------------------------------------------------------------------------

func _update_glow() -> void:
	var charge: float = clampf(_blast_visual_charge, 0.0, 1.0)

	# Emergence power-up profile (k clamps at 1 once the rise completes).
	var em_k: float = 0.0
	if _emerge_t > EYES_TIME:
		em_k = clampf((_emerge_t - EYES_TIME) / 0.5, 0.0, 1.0) + 1.2 * _roar
	var em_flicker: float = 0.65 + 0.35 * sin(_t * 14.0)
	var em_eye: float = 11.0 * em_k * em_flicker
	var em_core: float = 0.4 + 4.0 * em_k
	var em_light: float = 2.5 * em_k * em_flicker

	# Combat profile + escalating battle-damage heat. At full integrity the
	# armor circuitry idles comparatively clean; as hits accumulate the seams,
	# vents, optics and reactor run hotter and flicker (rage below ~25% hp).
	var pulse: float = 0.5 + 0.5 * sin(_t * 6.0)
	var charge_flicker: float = 0.75 + 0.25 * sin(_t * 16.0)
	var hp_ratio: float = clampf(float(health) / float(maxi(HITS_TO_KILL, 1)), 0.0, 1.0)
	var damage_heat: float = clampf((1.0 - hp_ratio) * 1.35, 0.0, 1.0)
	var rage: float = clampf((1.0 - hp_ratio - 0.55) / 0.45, 0.0, 1.0)
	var rage_flicker: float = 1.0 + 0.10 * rage * sin(_t * 12.0)
	var ac_eye: float = (6.5 + 2.0 * pulse + _hit_flash * 5.0 + 4.5 * charge * charge_flicker + 3.6 * damage_heat) * rage_flicker
	var ac_core: float = (4.0 + 1.5 * pulse + _hit_flash * 5.0 + 7.5 * charge * charge_flicker + 5.5 * damage_heat) * rage_flicker
	var ac_light: float = (2.6 + 0.8 * pulse + _hit_flash * 3.0 + 2.0 * charge + 1.4 * damage_heat) * rage_flicker

	# Smoothly hand over from the emergence profile to combat once ACTIVE.
	var w: float = clampf(_active_blend, 0.0, 1.0)
	var eye_energy: float = lerpf(em_eye, ac_eye, w)
	var core_energy: float = lerpf(em_core, ac_core, w)
	var light_energy: float = lerpf(em_light, ac_light, w)
	var base_eye_col: Color = Color(1.0, 0.18, 0.08).lerp(Color(0.86, 0.92, 0.74), 1.0 if _hide.on else 0.0)
	var base_core_col: Color = Color(0.85, 0.24, 0.06)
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
	eye_energy *= _dread.eye
	light_energy *= _dread.eye
	core_energy *= (0.12 if ward != null and ward.on() else 1.0) * (1.0 - _dread.still) * (2.6 if is_stuck() else 1.0) # it opens up: now
	# An animal's: nothing in there, until his lamp goes in and comes straight back out at him.
	var back: float = 0.0
	if state == State.ACTIVE and not _dead and is_instance_valid(player):
		var to: Vector3 = (player.global_position + Vector3.UP * 1.75 - _head.global_position).normalized()
		back = smoothstep(0.35, 0.85, _head.global_basis.z.normalized().dot(to)) if lamp_on_face() else 0.0
	_shine = lerpf(_shine, back, 0.35)
	if _shine > 0.01:
		_eye_mat.emission = _eye_mat.emission.lerp(Color(0.80, 1.0, 0.70), _shine * (1.0 if _dread.mode in DreadScript.ALONE else 0.55))
		eye_energy = maxf(eye_energy, 9.0 * _shine)
	_eye_mat.emission_energy_multiplier = eye_energy
	_core_mat.emission_energy_multiplier = core_energy * 0.15
	_eye_light.light_energy = light_energy
	# Seen in the air more than on the walls, so it never paints the whole picture red.
	_gaze.light_energy = light_energy * 3.2
	var hf: float = clampf(_hit_flash, 0.0, 1.0) * 1.1
	var seam_base: float = 0.62 + 0.58 * damage_heat + 0.12 * rage
	var seam_k: float = lerpf(em_k, seam_base + charge * 2.2, w)
	# A cold edge all round it, so it stands off the dark. None while it is hiding.
	var edge: float = lerpf(0.35 if _emerge_t < GONE_TIME else 0.5 * minf(em_k, 1.0), 1.0, w) * (1.0 - _dread.dark) * (1.0 - _dread.still)
	# In the dark his lamp catches the outline of it, once it is really on it.
	_caught = move_toward(_caught, 1.0 if _dread.mode in DreadScript.ALONE and _dread.in_beam and _dread.lamp > 0.5 else 0.0, 0.05)
	edge = maxf(edge, 1.3 * _caught)
	for m in _armor_mats:
		m.set_shader_parameter(&"hit_flash", hf)
		m.set_shader_parameter(&"hit_color", _hit_col)
		m.set_shader_parameter(&"rim_energy", edge)
	_body_mat.set_shader_parameter(&"seam_energy", 0.95 * seam_k * (1.0 - _dread.still))
	_joint_mat.set_shader_parameter(&"seam_energy", 0.42 * seam_k * (1.0 - _dread.still))
	_vent_mat.emission_energy_multiplier = lerpf(0.6 + 2.0 * em_k, (1.55 + 0.7 * pulse + 4.2 * damage_heat + 5.2 * charge) * rage_flicker, w)
	# Chest integrity lights shift from crimson to hot amber as the chassis is
	# worn down (purely visual; the screen HUD owns the detailed readout).
	_bar_on_mat.emission = Color(1.0, 0.2, 0.08).lerp(Color(1.0, 0.46, 0.12), clampf(damage_heat * 0.7, 0.0, 1.0))
	if _hit_light != null:
		_hit_light.light_energy = clampf(_hit_flash, 0.0, 1.0) * 11.0
	_update_charge_fx(charge)


func _update_charge_fx(charge: float) -> void:
	if _charge_orb == null or _blast_light == null:
		return
	if _club.on:
		_charge_orb.visible = false
		_blast_ring.visible = false
		return
	if charge > 0.005:
		var flicker: float = 0.78 + 0.22 * sin(_t * 16.0)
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


func _keep_ward(delta: float, player_alive: bool) -> void:
	if ward == null:
		ward = Ward.new()
		add_child(ward)
		ward.setup(5.2)
		ward.spent.connect(_come_for_you)
		ward.broke.connect(func() -> void:
			# It was behind that with all of its weight.
			_flinch_vel = -20.0
			_blast_cd = maxf(_blast_cd, 2.2)
			_laser_cd = maxf(_laser_cd, 2.2)
			_play_sfx(&"dread_groan", 2.0, 0.9))
	if _torso != null:
		ward.tick(delta, _torso.global_transform * Vector3(0.0, 2.25, 0.4))
	if player_alive and not _club.on and _swipe_t < 0.0 and (player.get(&"reload") as RefCounted) != null and _blast_cd < 2.6 and (player.get(&"reload") as RefCounted).call(&"seen_by", self):
		_come_for_you()


## You stood there, one way or the other: the next big one is now. It still winds up for as long as it ever did.
func _come_for_you() -> void:
	if _melee.on() or _club.on or _dread.holds_fire or not is_instance_valid(player):
		return
	if player.global_position.distance_to(global_position) <= Melee.REACH + 1.0:
		_blast_cd = minf(_blast_cd, 0.15)
	else:
		_laser_cd = minf(_laser_cd, 0.15)


var _hit_col := Vector3(1.0, 0.62, 0.42)
var _caught: float = 0.0
const LIMB: float = 0.7
const SKULL: float = 1.5


## Where on it a shot going this way lands: 0 an arm or a leg, 0.5 the body, 1 its head,
## or its chest while that is open. Only its head is worth going out of your way for.
func where(at: Vector3, way: Vector3) -> float:
	var a: Vector3 = at - way * 3.0
	var b: Vector3 = at + way * 11.0
	var h: Vector3 = _skull()
	var on_h: Vector3 = Geometry3D.get_closest_point_to_segment(h, a, b)
	var body: float = -1.0
	for part: Array in [[_chest.global_position, 3.4], [_torso.global_position, 3.0], [_lock_spot(), 2.4], [get_lock_point(), 2.4]]:
		var q: Vector3 = Geometry3D.get_closest_point_to_segment(part[0], a, b)
		if q.distance_to(part[0]) < float(part[1]) and (body < 0.0 or a.distance_to(q) < body):
			body = a.distance_to(q)
	if on_h.distance_to(h) < 2.1 and (body < 0.0 or a.distance_to(on_h) < body + 1.5):
		return 1.0
	if body < 0.0:
		return 0.0
	return 1.0 if is_stuck() or ward != null and ward.open > 0.0 else 0.5


func _skull() -> Vector3:
	return _head.global_transform * Vector3(0.0, 1.2, 0.2)


## Hit there: how much more or less it is worth, and it goes that colour, all of it, for a moment.
func bitten(at: Vector3, way: Vector3) -> float:
	var k: float = where(at, way)
	var rang: bool = ward != null and ward.on()
	Bite.say(0.0 if rang else k)
	var c: Color = Bite.color(0.0 if rang else k)
	_hit_col = Vector3(c.r, c.g, c.b)
	_hit_flash = maxf(_hit_flash, 0.45 if rang else 0.6 + 0.4 * k)
	if _hit_light != null:
		_hit_light.light_color = c
		_hit_light.global_position = at - way * 1.5
	return [LIMB, 1.0, SKULL if _skull_hit(at, way) else 1.0][int(k * 2.0)]


func _skull_hit(at: Vector3, way: Vector3) -> bool:
	return Geometry3D.get_closest_point_to_segment(_skull(), at - way * 3.0, at + way * 11.0).distance_to(_skull()) < 2.1


## Pointing near enough to its head is pointing at its head.
func aim_at(from: Vector3, to: Vector3) -> Vector3:
	if _dead or state != State.ACTIVE or _head == null or not is_visible_in_tree():
		return Vector3.INF
	var h: Vector3 = _skull()
	if Geometry3D.get_closest_point_to_segment(h, from, from + (to - from).normalized() * 90.0).distance_to(h) > 2.4 or not open and Vaults.covered(from, h):
		return Vector3.INF
	return h


## What gets through of one of his, before it is a hit.
func shot_by(b: Node) -> float:
	var worth: float = b.call(&"worth")
	if not _dead and state == State.ACTIVE:
		worth *= bitten((b as Node3D).global_position, -(b as Node3D).global_basis.z)
	if ward == null or _dead or state != State.ACTIVE:
		return worth
	return ward.take(worth, int(b.get(&"charge_hits")), (b as Node3D).global_position)


## Called by player bullets (`collider.hit.rpc()` in bullet.gd).
@rpc("call_local")
func hit() -> void:
	if not multiplayer.is_server():
		return
	if _dead or state != State.ACTIVE:
		return
	var d: Node = _dir()
	_chip += float(d.boss_damage_mult() if d != null else 1) * Difficulty.bite() * (0.6 if _club.on and _club.ph != Club.Ph.DOWN else 1.0) * (1.6 if is_stuck() else 1.0) * (1.0 if open else HIDE * float(Difficulty.pick(0.8, 1.0, 1.0)))
	health -= int(_chip)
	_chip -= floorf(_chip)
	if not open and _club.done == 0 and _club.ph != Club.Ph.DOWN and _owed < 14.0:
		# It does not go before it has had hold of the building.
		health = maxi(health, 6)
	if not open and _hunted and _dread.hunts == 0 and _hunt_owed < 12.0:
		# Nor before the lights have gone the once.
		health = maxi(health, HITS_TO_KILL * 5 / 8)
	if d != null:
		d.register_boss_hit()
	if not open and not _hunted and health <= HITS_TO_KILL * 3 / 4:
		# Once, whatever else happens, the lights go and you have to find it.
		_hunted = true
		_dread._hunt_cd = 0.0
	if _walled:
		# It cannot die up there, but it can be shot down.
		health = maxi(health, 1)
		_wall_hits += 1
		if _wall_hits >= 4 and _wall_phase < 3:
			_knocked = true
	if not _phase2 and health <= HITS_TO_KILL / 2 and health > 0:
		_phase2 = true
		if d != null:
			d.enter_phase2()
	_shed()
	_hit_flash = 1.0
	_spine_vel += Vector3(-0.5, randf_range(-0.7, 0.7), randf_range(-0.5, 0.5))
	# Smooth flinch: velocity impulse into the damped `_flinch` spring rather
	# than a stepped pose target, so rapid hits stack without popping.
	_flinch_vel = clampf(_flinch_vel - 9.0, -20.0, 0.0)
	_flinch = clampf(_flinch - 0.04, -0.25, 1.0)
	_dread.on_hit()
	_dread.pain()
	_update_health_bar()
	if _hit_sparks != null and _torso != null:
		_hit_sparks.global_position = _hit_light.global_position if _hit_light != null else _torso.global_position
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
		_request_voice_priority(&"boss_rage", _long(&"boss_rage"), 2, 5.0)
	elif not _vo_hurt_done and health <= VOICE_HURT_THRESHOLD:
		_vo_hurt_done = true
		_request_voice_priority(&"boss_hurt", _long(&"boss_hurt"), 1, 4.0)


## Every quarter of it, a piece comes off, and what is under it is bone.
func _shed() -> void:
	var want: int = clampi(int((1.0 - float(health) / float(HITS_TO_KILL)) * 4.0), 0, 3)
	while _plates_off < want:
		var from: Node3D = [_arm_l, _arm_r, _chest_off][_plates_off]
		_plates_off += 1
		var side: float = -1.0 if from == _arm_l else 1.0
		for m in from.get_children():
			if m is MeshInstance3D and (m as MeshInstance3D).material_override == _armor_mat or m is MeshInstance3D and (m as MeshInstance3D).get_active_material(0) == _armor_mat:
				_throw_plate(m as MeshInstance3D, side)
		# The whole of it goes round with the blow.
		_spine_vel += Vector3(-3.4, 3.8 * side, 2.6 * side)
		_tilt_vel += 9.0 * side
		_step_impact_vel = -4.0
		_dread._pain_cd = 0.0
		if _dir() != null:
			_dir().pulse(global_position, Color(1.0, 0.35, 0.10), 1.0)


func _throw_plate(m: MeshInstance3D, side: float) -> void:
	var host: Node = _get_effect_parent()
	if host == null or not m.visible:
		return
	m.visible = false
	_bare.append(m)
	var r := RigidBody3D.new()
	r.collision_layer = 0
	r.collision_mask = 1
	r.mass = 60.0
	var box := AABB(m.get_aabb())
	var show := MeshInstance3D.new()
	show.mesh = m.mesh
	show.material_override = _armor_mat
	show.basis = Basis.from_scale(m.global_basis.get_scale())
	show.position = -(show.basis * box.get_center())
	r.add_child(show)
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = box.size * m.global_basis.get_scale() * Vector3(0.7, 0.7, 0.45)
	shape.shape = b
	r.add_child(shape)
	host.add_child(r)
	r.global_transform = Transform3D(m.global_basis.orthonormalized(), m.global_transform * box.get_center())
	r.reset_physics_interpolation()
	r.add_collision_exception_with(self)
	r.add_to_group(&"warden_plate")
	r.linear_velocity = global_basis.x * side * 7.0 + global_basis.z * 5.0 + Vector3.UP * 6.0
	r.angular_velocity = Vector3(randf_range(-3.0, 3.0), 2.0 * side, 3.0 * side)
	var field: Node = host.get(&"debris_field")
	if field != null:
		field.call(&"spawn_sparks", r.global_position, &"rack", 1.2, 1.0, Vector3.UP)
	var tw := r.create_tween()
	tw.tween_interval(14.0)
	tw.tween_callback(r.queue_free)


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
	if open:
		return false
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
		_speak_voice(&"boss_spawn", _long(&"boss_spawn"), true)


func _voice_on_laser() -> void:
	# Taunt on the 1st, 3rd, 5th... laser (every other sweep) and never closer
	# than VOICE_LASER_MIN_GAP; skipped silently if another line is speaking.
	if not _can_voice() or not _is_player_alive():
		return
	if (laser_count % 2) != 1:
		return
	if _t - _voice_laser_last_t < VOICE_LASER_MIN_GAP:
		return
	if _speak_voice(&"boss_laser", _long(&"boss_laser")):
		_voice_laser_last_t = _t


func _voice_on_blast() -> void:
	if not _can_voice() or not _is_player_alive():
		return
	if (_t - _voice_blast_last_t) < VOICE_BLAST_MIN_GAP:
		return
	if _speak_voice(&"boss_blast", _long(&"boss_blast")):
		_voice_blast_last_t = _t


func _voice_on_death() -> void:
	if _vo_death_done:
		return
	_vo_death_done = true
	_clear_pending_voice()
	_voice_busy_t = _long(&"boss_death")
	if not is_inside_tree():
		return
	var ga: Node = _get_game_audio()
	if ga != null and ga.has_method(&"play_boss_voice"):
		# Only the scream. What it has left to say is in boss_end.gd.
		ga.call(&"stop_boss_voice")


func _update_health_bar() -> void:
	var on_segments: int = int(ceil(float(maxi(health, 0)) / float(HITS_TO_KILL) * float(HEALTH_BAR_SEGMENTS)))
	for i in _health_segments.size():
		_health_segments[i].material_override = _bar_on_mat if i < on_segments else _bar_off_mat


func _die() -> void:
	_dead = true
	state = State.DEAD
	_grab_t = 0.0
	_release_view(false)
	_dread.reset()
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	_health_bar.visible = false
	_melee.let_go()
	if is_instance_valid(player):
		player.player_input.looming = 0.0
	_blast_charging = false
	if _active_laser != null and is_instance_valid(_active_laser):
		_active_laser.queue_free()
	_active_laser = null
	_blast_charge_t = 0.0
	_blast_visual_charge = 0.0
	_blast_kick = 0.0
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
	died.emit()
	if player != null and is_instance_valid(player) and player is Node3D and player.has_method(&"add_camera_shake_trauma"):
		player.rpc(&"add_camera_shake_trauma", 0.7)

	_club.let_go()
	_last_t = 0.0
	_dread.dark = 0.0


const LAST: float = 1.05 ## from the last shot to the knees going
var _last_t: float = -1.0

## It gets all the way up, one more time, with its chest burning. Then nothing is holding it.
func _process_last(delta: float) -> bool:
	var was: float = _last_t
	_last_t += delta
	velocity = Vector3.ZERO
	var k: float = smoothstep(0.0, 0.35, _last_t)
	_roar = k * 0.9
	_club.swing = -0.75 * k
	_hit_flash = (0.06 + 0.16 * absf(sin(_last_t * 17.0))) * k
	if was < 0.05 and _last_t >= 0.05:
		_play_sfx(&"warden_roar", 4.0, 0.72)
		_spine_vel += Vector3(-4.0, 1.5, 1.0)
		# You see all of it come down, not the back of a broken pillar.
		var rubble: Variant = _get_effect_parent().get(&"debris_field") if _get_effect_parent() != null else null
		if rubble != null and is_instance_valid(player):
			rubble.clear_between(player.global_position, global_position)
	watch_it(_chest.global_position, true)
	if _last_t < LAST:
		return false
	set_physics_process(false)
	_go_dark()
	_burst()
	# Nothing holds it up now. The rest is its own weight.
	var fall := Fall.new()
	fall.name = "Fall"
	add_child(fall)
	fall.start(self)
	return true


var _watched: bool = false

## Nobody looks away from this.
func watch_it(at: Vector3, on: bool) -> void:
	if not is_instance_valid(player) or on == _watched and not on:
		return
	var pad: Node = player.get(&"player_input")
	if pad == null:
		return
	_watched = on
	pad.set(&"scripted", on)
	pad.set(&"scripted_motion", Vector2.ZERO)
	pad.set(&"grand", 0.55 if on else 0.0)
	if on:
		var far: float = maxf(((at - player.global_position) * Vector3(1, 0, 1)).length(), 6.0)
		pad.set(&"lock_point", Vector3(at.x, minf(at.y, player.global_position.y + 1.5 + 0.5 * far), at.z))


func _go_dark() -> void:
	for m in _armor_mats:
		m.set_shader_parameter(&"hit_flash", 0.0)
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
	glow_tween.tween_property(_gaze, ^"light_energy", 0.0, 0.4)
	if _hit_light != null:
		glow_tween.tween_property(_hit_light, ^"light_energy", 0.0, 0.25)



## The furnace goes: sparks and one hard light, from inside the ribs.
func _burst() -> void:
	var host: Node = _get_effect_parent()
	var field: Node = host.get(&"debris_field") if host != null else null
	_play_sfx(&"warden_burst", 3.0, 0.7)
	if field == null:
		return
	field.call(&"spawn_flash", _chest.global_position, Color(1.0, 0.62, 0.30), 34.0, 48.0, 0.7)
	for n: Node3D in [_chest, _head, _arm_l, _knee_r]:
		field.call(&"spawn_sparks", n.global_position, &"rack", 1.4, 1.2, global_basis.z + Vector3.UP * 0.4)


# ---------------------------------------------------------------------------
# Blast + destructible obstacle handling
# ---------------------------------------------------------------------------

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
## It does not walk around cover, or stop for it. Anything destructible that the
## legs or shoulders touch while it moves is knocked down the way it is going.
func _smash_through() -> void:
	var going := Vector3(velocity.x, 0.0, velocity.z)
	if going.length() < 0.5:
		return
	var dir: Vector3 = going.normalized()
	_smash_band(lerpf(LEG_REACH, 6.0, _crawl), 2.6, 1.6, dir)
	if _crawl < 0.5:
		_smash_band(SHOULDER_REACH, 6.0, SHOULDER_Y, dir)


func _smash_band(reach: float, height: float, y: float, dir: Vector3) -> void:
	var cyl := _smash_query.shape as CylinderShape3D
	cyl.radius = reach
	cyl.height = height
	_smash_query.transform = Transform3D(Basis.IDENTITY, global_position + dir * 0.3 + Vector3.UP * (y + 0.1))
	for hit_info in get_world_3d().direct_space_state.intersect_shape(_smash_query, 12):
		var obs: Node3D = _resolve_destructible(hit_info.get("collider"))
		if obs == null or _is_destructible_destroyed(obs) or obs.get(&"kind") == &"pillar":
			continue
		var off: Vector3 = (obs.global_position - global_position) * Vector3(1, 0, 1)
		# Ignore what it is already leaving behind.
		if off.dot(dir) < -1.0:
			continue
		var push: Vector3 = (dir * 1.4 + off.normalized()).normalized()
		var contact: Vector3 = Vector3(obs.global_position.x, global_position.y + y, obs.global_position.z) - push * 0.7
		obs.call(&"destroy", contact, push, 7.0)
		smashed += 1
		_react_to_smash(off, obs.get(&"kind") == &"pillar")
		_room.bump()


## Every part of it that meets something breakable breaks it, where it meets it.
func _shove_through() -> void:
	if _room.things.is_empty() or open:
		return
	for i in 2:
		var knee: Vector3 = (_knee_l if i == 0 else _knee_r).global_position
		var foot: Vector3 = (_ankle_l if i == 0 else _ankle_r).global_position
		var elbow: Node3D = _elbow_l if i == 0 else _elbow_r
		var palm: Vector3 = elbow.global_transform * Vector3(0.0, -FOREARM - 0.6, 0.0)
		_room.shove(knee, foot, 0.5, 6.0)
		_room.shove(foot + Vector3.DOWN * 1.1, foot + Basis(Vector3.UP, _feet[i].yaw).z * 5.8 + Vector3.DOWN * 1.35, 0.4, 6.0)
		_room.shove(elbow.global_position, palm, 0.8, 7.0)
		_room.shove((_leg_l if i == 0 else _leg_r).global_position, knee, 0.8, 6.0)
	_room.shove(_torso.global_position, _chest.global_position, 2.0, 7.0)


## The hit travels through the body: it checks, twists off the shoulder that
## took it, and keeps coming.
func _react_to_smash(off: Vector3, heavy: bool) -> void:
	var k: float = 1.0 if heavy else 0.4
	thump(&"slam" if heavy else &"hit", global_position + Vector3.UP * 3.0 - off.normalized() * 3.0, 3.0 if heavy else -1.0, 0.9)
	var side: float = signf(off.dot(global_transform.basis.x))
	_spine_vel += Vector3(0.5, 1.5 * side, 0.9 * side) * k
	_step_impact_vel = clampf(_step_impact_vel - 2.2 * k, -4.5, 0.0)
	if heavy:
		velocity.x *= 0.45
		velocity.z *= 0.45
	if heavy and is_instance_valid(player) and player.has_method(&"add_camera_shake_trauma"):
		var near: float = 1.0 - clampf(player.global_position.distance_to(global_position) / 55.0, 0.0, 1.0)
		player.rpc(&"add_camera_shake_trauma", 0.45 * k * near)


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
	return not open and not _dead and (state == State.EMERGING or state == State.ACTIVE)


## World-space chest/torso target for lock-on systems: reactor core centre on
## the torso, so it follows lean, flinch, recoil and death topple.
## Returns the chest reactor core (primary lock point). On the 25 m chassis the
## chest sits high above the third-person camera's default downward pitch, so
## when the player's camera cannot see the chest yet we slide the lock point
## down the torso's centre axis to the highest point still inside the camera
## frustum. Lock-on can then acquire at practical combat ranges and the lock
## camera sweeps smoothly up to the chest as it tilts; once the chest is in
## view this returns the exact torso core transform again.
func get_lock_point() -> Vector3:
	if _dread != null and _dread.placed and not _airborne:
		return _head.global_position # out of the dark, its face
	if _hide.on and _hide.show > 0.3:
		return _head.global_transform * Vector3(0.0, 0.7, 0.2) # it is all there is
	var p: Vector3 = _lock_spot()
	if is_instance_valid(player):
		# Close to, its chest is straight up, and looking there he would lose his own feet.
		var far: float = ((p - player.global_position) * Vector3(1, 0, 1)).length()
		p.y = minf(p.y, player.global_position.y + 1.5 + (0.44 if _club.on else 0.72) * maxf(far, 6.0))
	return p


func _lock_spot() -> Vector3:
	if _torso == null or not is_instance_valid(_torso) or not _torso.is_inside_tree():
		return global_position + Vector3(0.0, (TORSO_Y + 2.25) * RIG_SCALE, 0.9 * RIG_SCALE)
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
