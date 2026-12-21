extends CharacterBody3D
## Rogue swarm agent for the city encounter (base class for CityBoss).
##
## A player-scale rogue android built from the player's robot rig (re-skinned
## with corrupted obsidian / role-coloured armour + glowing core + fresnel rim)
## that plays in-place skeletal animations and fights as part of a coordinated
## 1v5 squad. All squad-level fairness (fire tokens, staggered pressure,
## regroup, slot/flank assignment, cover/LOS checks) is requested from the
## encounter director (res://city/city_encounter.gd).
##
## Contract surface: hit() @rpc(call_local), health, state, is_alive(),
## get_lock_point(), global_position, is_alive (lock-on candidate).

const BulletScene: PackedScene = preload("res://player/bullet/bullet.tscn")
const ModelScene: PackedScene = preload("res://player/model/player.glb")
const CityFx = preload("res://city/city_combat_fx.gd")

const STATE_EMERGING: int = 1
const STATE_ACTIVE: int = 2
const STATE_DEAD: int = 3

# Swarm-maneuver overrides driven by the encounter's swarm director. While a
# mode is active the normal slot/volley AI is bypassed (no tokens requested).
const SWARM_NONE: int = 0
const SWARM_HOLD: int = 1           # rooted channel/hold (pincer, crossfire, grid, wave, seekers)
const SWARM_POUNCE_READY: int = 2   # crouched charge before a rusher launch
const SWARM_POUNCE_AIR: int = 3     # ballistic dash toward the marked landing point
const SWARM_POUNCE_RECOVER: int = 4 # vulnerable recovery after landing

const GRAVITY: float = 24.0
const CORPSE_LINGER: float = 4.0
const BOSS_CORPSE_LINGER: float = 5.0
const HIT_FLASH_TIME: float = 0.17

const ANIM_IDLE: StringName = &"Idlecombat"
const ANIM_WALK: StringName = &"walking_gun"
const ANIM_RUN: StringName = &"running_gun"
const ANIM_STRAFE_L: StringName = &"strafe_left"
const ANIM_STRAFE_R: StringName = &"strafe_right"
const ANIM_STRAFE_B: StringName = &"strafe_back"
const ANIM_FIRE: StringName = &"ARMCANNON-noexp"
const ANIM_FLINCH: StringName = &"flinch1"
const ANIM_CHARGE: StringName = &"Cannon_Charge"
const NEUTRAL_ANIMS: Array = [
	&"Idlecombat", &"walking_gun", &"running_gun", &"strafe_left", &"strafe_right",
	&"strafe_back", &"ARMCANNON-noexp", &"flinch1", &"Cannon_Charge",
]

const RIM_SHADER_CODE: String = """
shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled;
uniform vec3 rim_color : source_color = vec3(1.0, 0.22, 0.1);
uniform float rim_energy = 0.9;
uniform float hit = 0.0;
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float scan = 0.75 + 0.25 * sin(TIME * 3.5);
	vec3 c = mix(rim_color, vec3(1.0, 0.95, 0.85), hit);
	ALBEDO = c * f * rim_energy * scan;
}
"""

static var _rim_shader: Shader = null
static var _neutral_anim_cache: Dictionary = {}

# --- Identity / contract fields -------------------------------------------
var encounter: Node = null
var player: Node3D = null
var role: StringName = &"vanguard"
var state: int = STATE_EMERGING
var health: int = 1
var max_health: int = 1
var is_boss: bool = false

# --- Config (loaded from the role dictionary) -----------------------------
var visual_scale: float = 0.84
var capsule_radius: float = 0.37
var capsule_height: float = 1.68
var lock_height: float = 1.0
var core_height: float = 0.94
var muzzle_side: float = 0.25
var muzzle_height: float = 1.06
var muzzle_forward: float = 0.67
var core_size: float = 0.095
var move_speed: float = 5.4
var strafe_speed: float = 4.0
var accel: float = 24.0
var slot_angle: float = 60.0
var slot_radius: float = 10.0
var orbit_amp: float = 9.0
var orbit_period: float = 4.2
var orbit_phase: float = 0.0
var lead: float = 0.2
var cutoff_lead: float = 0.0
var max_attack_range: float = 20.0
var min_attack_range: float = 2.6
var telegraph_time: float = 0.56
var burst_count: int = 1
var burst_gap: float = 0.3
var fire_interval_min: float = 2.0
var fire_interval_max: float = 2.6
var bullet_speed: float = 18.0
var aim_jitter_deg: float = 1.3
var retreat_health_frac: float = 0.4
var retreat_time: float = 3.0
var bullet_scale: float = 1.0
var armor_tint: Color = Color(0.4, 0.2, 0.1)
var glow_tint: Color = Color(1.0, 0.45, 0.1)
var emitter_color: Color = Color(1.0, 0.45, 0.1)
var rim_energy: float = 0.95
var idle_light_energy: float = 0.8

# --- Nodes -----------------------------------------------------------------
var _pending_xf: Transform3D = Transform3D.IDENTITY
var _preplaced: bool = false
var _visual: Node3D = null
var _model_root: Node3D = null
var _anim: AnimationPlayer = null
var _col_shape: CollisionShape3D = null
var _rim_mat: ShaderMaterial = null
var _armor_mats: Array[StandardMaterial3D] = []
var _emitter_mats: Array[StandardMaterial3D] = []
var _core: MeshInstance3D = null
var _core_mat: StandardMaterial3D = null
var _light: OmniLight3D = null
var _orb: MeshInstance3D = null
var _orb_mat: StandardMaterial3D = null
var _halo: MeshInstance3D = null
var _halo_mat: StandardMaterial3D = null

# --- Runtime AI state ------------------------------------------------------
var _phase: int = 0  # 0 idle/move, 1 token-stagger wait, 2 telegraph, 3 burst, 4 recover
var _t_left: float = 0.0
var _next_shot_in: float = 0.0
var _burst_left: int = 0
var _cur_kind: StringName = &"normal"
var _cur_telegraph: float = 0.6
var _cur_burst_gap: float = 0.3
var _cur_bullet_speed: float = 18.0
var _tokens_held: int = 0
var _sync_mode: bool = false
var _telegraph_fx_on: bool = false
var _muzzle_flash_t: float = 0.0
var _attack_cd: float = 1.0
var _token_retry_t: float = 0.0
var _retreat_t: float = 0.0
var _retreat_cd: float = 0.0
var _retreat_target: Vector3 = Vector3.ZERO
var _slot_target: Vector3 = Vector3.ZERO
var _think_t: float = 0.0
var _slot_phase: float = 0.0
var _orbit_t: float = 0.0
var _orbit_sign: float = 1.0
var _stuck_t: float = 0.0
var _unstuck_t: float = 0.0
var _unstuck_dir: Vector3 = Vector3.ZERO
var _face_yaw: float = 0.0
var _aim_yaw: float = 0.0
var _desired_hvel: Vector3 = Vector3.ZERO
var _hvel: Vector3 = Vector3.ZERO
var _dash_vel: Vector3 = Vector3.ZERO
var _hit_flash_t: float = 0.0
var _flinch_cd: float = 0.0
var _anim_current: StringName = &""
var _anim_override: StringName = &""
var _anim_override_t: float = 0.0
var _override_speed: float = 1.0
var _fx_t: float = 0.0
var _ground_probed: bool = false
var _has_physics_floor: bool = true
var _ground_y: float = 0.0
var _dead_t: float = 0.0
var _dead_linger: float = CORPSE_LINGER
var _corpse_fall_sign: float = -1.0

# --- Swarm pattern state -----------------------------------------------------
var _swarm_mode: int = SWARM_NONE
var _swarm_t: float = 0.0
var _swarm_target: Vector3 = Vector3.ZERO
var _swarm_air_vel: Vector3 = Vector3.ZERO
var _swarm_pounce_cb: Callable = Callable()
var _swarm_player_exc: bool = false
var _pounce_flight: float = 0.6
var _pounce_recover: float = 1.2
var _order_move_t: float = 0.0
var _order_pos: Vector3 = Vector3.ZERO
var _order_speed: float = 1.0
var _swarm_moves: int = 0
var _swarm_pounces: int = 0


func _init() -> void:
	_apply_cfg(_default_cfg())


## Vanguard defaults (also used when an agent is instantiated bare in tests).
func _default_cfg() -> Dictionary:
	return {
		"role": &"vanguard", "health": 6, "visual_scale": 0.84,
		"capsule_radius": 0.37, "capsule_height": 1.68, "lock_height": 1.0,
		"core_height": 0.94, "muzzle_side": 0.25, "muzzle_height": 1.06, "muzzle_forward": 0.67,
		"core_size": 0.095, "move_speed": 5.9, "strafe_speed": 4.3, "accel": 24.0,
		"slot_angle": 72.0, "slot_radius": 8.2, "orbit_amp": 13.0, "orbit_period": 3.6,
		"orbit_phase": 0.4, "lead": 0.12, "cutoff_lead": 0.0, "max_attack_range": 17.0,
		"min_attack_range": 2.4, "telegraph_time": 0.52, "burst_count": 2, "burst_gap": 0.30,
		"fire_interval_min": 2.3, "fire_interval_max": 2.9, "bullet_speed": 17.5,
		"aim_jitter_deg": 1.6, "retreat_health_frac": 0.4, "retreat_time": 3.0, "bullet_scale": 1.0,
		"armor_tint": Color(0.44, 0.2, 0.1), "glow_tint": Color(1.0, 0.42, 0.08),
		"emitter_color": Color(1.0, 0.45, 0.1), "rim_energy": 0.95, "idle_light_energy": 0.75,
		"orbit_sign": 1.0,
	}


func _apply_cfg(cfg: Dictionary) -> void:
	role = cfg.get("role", role)
	health = int(cfg.get("health", health))
	max_health = int(cfg.get("health", max_health))
	visual_scale = float(cfg.get("visual_scale", visual_scale))
	capsule_radius = float(cfg.get("capsule_radius", capsule_radius))
	capsule_height = float(cfg.get("capsule_height", capsule_height))
	lock_height = float(cfg.get("lock_height", lock_height))
	core_height = float(cfg.get("core_height", core_height))
	muzzle_side = float(cfg.get("muzzle_side", muzzle_side))
	muzzle_height = float(cfg.get("muzzle_height", muzzle_height))
	muzzle_forward = float(cfg.get("muzzle_forward", muzzle_forward))
	core_size = float(cfg.get("core_size", core_size))
	move_speed = float(cfg.get("move_speed", move_speed))
	strafe_speed = float(cfg.get("strafe_speed", strafe_speed))
	accel = float(cfg.get("accel", accel))
	slot_angle = float(cfg.get("slot_angle", slot_angle))
	slot_radius = float(cfg.get("slot_radius", slot_radius))
	orbit_amp = float(cfg.get("orbit_amp", orbit_amp))
	orbit_period = float(cfg.get("orbit_period", orbit_period))
	orbit_phase = float(cfg.get("orbit_phase", orbit_phase))
	lead = float(cfg.get("lead", lead))
	cutoff_lead = float(cfg.get("cutoff_lead", cutoff_lead))
	max_attack_range = float(cfg.get("max_attack_range", max_attack_range))
	min_attack_range = float(cfg.get("min_attack_range", min_attack_range))
	telegraph_time = float(cfg.get("telegraph_time", telegraph_time))
	burst_count = int(cfg.get("burst_count", burst_count))
	burst_gap = float(cfg.get("burst_gap", burst_gap))
	fire_interval_min = float(cfg.get("fire_interval_min", fire_interval_min))
	fire_interval_max = float(cfg.get("fire_interval_max", fire_interval_max))
	bullet_speed = float(cfg.get("bullet_speed", bullet_speed))
	aim_jitter_deg = float(cfg.get("aim_jitter_deg", aim_jitter_deg))
	retreat_health_frac = float(cfg.get("retreat_health_frac", retreat_health_frac))
	retreat_time = float(cfg.get("retreat_time", retreat_time))
	bullet_scale = float(cfg.get("bullet_scale", bullet_scale))
	armor_tint = cfg.get("armor_tint", armor_tint)
	glow_tint = cfg.get("glow_tint", glow_tint)
	emitter_color = cfg.get("emitter_color", emitter_color)
	rim_energy = float(cfg.get("rim_energy", rim_energy))
	idle_light_energy = float(cfg.get("idle_light_energy", idle_light_energy))
	_orbit_sign = float(cfg.get("orbit_sign", _orbit_sign))
	# Unified rogue livery: every swarm unit is gloss black with red glow; roles
	# stay readable by silhouette / size and a slight shift in the red.
	var red: Color = emitter_color
	var hue_red: Color = Color(1.0, clampf(red.g * 0.35, 0.04, 0.2), clampf(red.b * 0.35, 0.04, 0.16))
	armor_tint = Color(0.055, 0.055, 0.065)
	glow_tint = hue_red
	emitter_color = hue_red


## Called by the encounter before add_child().
func configure(p_encounter: Node, p_player: Node3D, spawn_xf: Transform3D, cfg: Dictionary) -> void:
	encounter = p_encounter
	player = p_player
	_pending_xf = spawn_xf
	if not cfg.is_empty():
		_apply_cfg(cfg)


## Called by the encounter right before add_child(): positions the body in the
## parent's local space while outside the tree, so it enters the physics world
## already standing at its verified spawn point.
func preplace(local_xf: Transform3D) -> void:
	transform = local_xf
	_preplaced = true


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------
func _ready() -> void:
	add_to_group(&"city_squad")
	# Layer 1: player bullets (mask 3) and lock-on rays hit the squad body.
	# Mask 3: collide with the world (layer 1) AND the player pawn (layer 2) so
	# bodies never pass through or bulldoze the player.
	collision_layer = 1
	collision_mask = 3
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	up_direction = Vector3.UP
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.4
	_build_collision()
	_build_visual()
	# The encounter pre-places each body (local transform) before add_child so
	# the physics server never sees two squad bodies stacked at the same spot
	# on their first physics tick. Standalone instances snap to _pending_xf.
	if not _preplaced:
		var origin: Vector3 = _pending_xf.origin
		var yaw: float = _pending_xf.basis.get_euler().y
		global_transform = Transform3D(Basis(Vector3.UP, yaw), origin)
	var face_yaw_now: float = global_transform.basis.get_euler().y
	_face_yaw = face_yaw_now
	_aim_yaw = face_yaw_now
	_orbit_t = orbit_phase
	_think_t = 0.0
	_slot_phase = randf() * 0.08
	_slot_target = global_position
	_retreat_target = global_position
	_attack_cd = randf_range(fire_interval_min, fire_interval_max) * 0.55
	if _anim != null:
		_play_anim(ANIM_CHARGE if is_boss else ANIM_IDLE, 0.0)
	_update_fx(0.0)


func _build_collision() -> void:
	var cap := CapsuleShape3D.new()
	cap.radius = capsule_radius
	cap.height = maxf(capsule_height, capsule_radius * 2.0 + 0.1)
	_col_shape = CollisionShape3D.new()
	_col_shape.name = "BodyShape"
	_col_shape.shape = cap
	_col_shape.position = Vector3(0.0, cap.height * 0.5, 0.0)
	add_child(_col_shape)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_model_root = ModelScene.instantiate() as Node3D
	if _model_root == null:
		return
	_visual.add_child(_model_root)
	var rs: Node3D = _model_root.get_node_or_null(^"Robot_Skeleton") as Node3D
	if rs != null:
		rs.scale = Vector3.ONE * visual_scale
	_anim = _model_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		_setup_anim_library(_anim)
	_style_model()
	_build_addons()


## Builds a private animation library holding copies of the rig's clips with
## the root-motion bone track pinned (in-place playback; combat movement is
## driven by the CharacterBody3D instead).
func _setup_anim_library(ap: AnimationPlayer) -> void:
	var lib := AnimationLibrary.new()
	for n in NEUTRAL_ANIMS:
		var key: StringName = n as StringName
		var anim: Animation = _get_neutral_anim(ap, key)
		if anim != null:
			lib.add_animation(key, anim)
	if lib.get_animation_list().size() > 0:
		ap.add_animation_library(&"city", lib)


static func _get_neutral_anim(ap: AnimationPlayer, key: StringName) -> Animation:
	if _neutral_anim_cache.has(key):
		return _neutral_anim_cache[key] as Animation
	if not ap.has_animation(key):
		_neutral_anim_cache[key] = null
		return null
	var src: Animation = ap.get_animation(key)
	var anim: Animation = src.duplicate() as Animation
	for ti in anim.get_track_count():
		var path: String = String(anim.track_get_path(ti))
		if not path.ends_with(":root"):
			continue
		var ttype: int = anim.track_get_type(ti)
		if ttype == Animation.TYPE_POSITION_3D and anim.track_get_key_count(ti) > 0:
			var p0: Vector3 = anim.track_get_key_value(ti, 0)
			for ki in anim.track_get_key_count(ti):
				anim.track_set_key_value(ti, ki, p0)
		elif ttype == Animation.TYPE_ROTATION_3D and anim.track_get_key_count(ti) > 0:
			var r0: Quaternion = anim.track_get_key_value(ti, 0)
			for ki in anim.track_get_key_count(ti):
				anim.track_set_key_value(ti, ki, r0)
	_neutral_anim_cache[key] = anim
	return anim


func _style_model() -> void:
	if _rim_shader == null:
		_rim_shader = Shader.new()
		_rim_shader.code = RIM_SHADER_CODE
	_rim_mat = ShaderMaterial.new()
	_rim_mat.shader = _rim_shader
	_rim_mat.set_shader_parameter(&"rim_color", glow_tint)
	_rim_mat.set_shader_parameter(&"rim_energy", rim_energy)
	_rim_mat.set_shader_parameter(&"hit", 0.0)
	if _model_root == null:
		return
	for node in _model_root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(i)
			if src == null:
				src = mi.get_active_material(i)
			if not (src is StandardMaterial3D):
				continue
			var base_mat: StandardMaterial3D = src as StandardMaterial3D
			var mat: StandardMaterial3D = base_mat.duplicate() as StandardMaterial3D
			var is_emitter_surface: bool = base_mat.resource_name == "robotemitter" or base_mat.emission_energy_multiplier >= 2.0
			if is_emitter_surface:
				mat.albedo_color = Color(emitter_color.r, emitter_color.g, emitter_color.b, 1.0)
				mat.emission_enabled = true
				mat.emission = emitter_color
				mat.emission_energy_multiplier = 6.4
				_emitter_mats.append(mat)
			else:
				# Corrupted armour: tint the albedo texture dark (obsidian/crimson
				# for the leader, role-coloured elsewhere) with a glowing trim.
				mat.albedo_color = armor_tint
				mat.emission_enabled = true
				mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				mat.emission = glow_tint
				mat.emission_energy_multiplier = 1.4
				mat.roughness = 0.32
				mat.clearcoat_enabled = true
				mat.clearcoat = 0.8
				mat.clearcoat_roughness = 0.16
				mat.metallic = clampf(mat.metallic + 0.12, 0.0, 1.0)
				mat.next_pass = _rim_mat
				_armor_mats.append(mat)
			mi.set_surface_override_material(i, mat)


func _make_additive(color: Color, alpha: float, brightness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mat.disable_ambient_light = true
	mat.albedo_color = Color(color.r * brightness, color.g * brightness, color.b * brightness, alpha)
	return mat


func _build_addons() -> void:
	# Glowing chest core (reads as the rogue robot's power core / weak point).
	var core_pos := Vector3(0.0, core_height, 0.15 + 0.16 * visual_scale)
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 1.0
	core_mesh.height = 2.0
	core_mesh.radial_segments = 14
	core_mesh.rings = 7
	_core_mat = _make_additive(emitter_color, 0.95, 2.6)
	_core_mat.emission_enabled = true
	_core_mat.emission = emitter_color
	_core_mat.emission_energy_multiplier = 4.5
	core_mesh.material = _core_mat
	_core = MeshInstance3D.new()
	_core.name = "Core"
	_core.mesh = core_mesh
	_core.scale = Vector3.ONE * core_size
	_core.position = core_pos
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core)

	# Soft role-coloured body light.
	_light = OmniLight3D.new()
	_light.name = "CoreLight"
	_light.light_color = emitter_color
	_light.light_energy = idle_light_energy
	_light.omni_range = 4.4 if is_boss else 2.9
	_light.omni_attenuation = 1.7
	_light.shadow_enabled = false
	_light.position = core_pos + Vector3(0.0, 0.12, 0.22)
	add_child(_light)

	# Muzzle telegraph / flash orb (no text - pure light cue before every volley).
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 1.0
	orb_mesh.height = 2.0
	orb_mesh.radial_segments = 14
	orb_mesh.rings = 7
	_orb_mat = _make_additive(emitter_color.lerp(Color(1.0, 0.95, 0.8), 0.2), 0.8, 3.2)
	orb_mesh.material = _orb_mat
	_orb = MeshInstance3D.new()
	_orb.name = "TelegraphOrb"
	_orb.mesh = orb_mesh
	_orb.position = Vector3(-muzzle_side, muzzle_height, muzzle_forward)
	_orb.scale = Vector3.ONE * core_size
	_orb.visible = false
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_orb)

	if is_boss:
		# Command halo: a crimson ring behind the shoulders marks the leader as
		# the apex "superior being" of the swarm without any text/nameplate.
		var torus := TorusMesh.new()
		torus.inner_radius = 0.33
		torus.outer_radius = 0.4
		torus.rings = 32
		torus.ring_segments = 8
		_halo_mat = _make_additive(emitter_color, 0.75, 2.8)
		torus.material = _halo_mat
		_halo = MeshInstance3D.new()
		_halo.name = "CommandHalo"
		_halo.mesh = torus
		_halo.position = Vector3(0.0, lock_height + 0.42, -0.27)
		_halo.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		_halo.scale = Vector3(1.08, 1.0, 1.28)
		_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_halo)


# ---------------------------------------------------------------------------
# Public contract / helpers
# ---------------------------------------------------------------------------
func is_alive() -> bool:
	return state != STATE_DEAD and health > 0


func get_lock_point() -> Vector3:
	return global_position + Vector3(0.0, lock_height, 0.0)


func get_role() -> StringName:
	return role


func get_phase() -> int:
	return _phase


func get_slot_target() -> Vector3:
	return _slot_target


func is_retreating() -> bool:
	return _retreat_t > 0.0


func is_volley_active() -> bool:
	return _phase >= 1 and _phase <= 3


## Seconds until this enemy's current telegraph + remaining shots are done
## (used by the director to stagger the next shooter behind this volley).
func get_token_busy_time() -> float:
	match _phase:
		1:
			return _t_left + _cur_telegraph + float(maxi(_burst_left - 1, 0)) * _cur_burst_gap + 0.1
		2:
			return maxf(_t_left, 0.0) + float(maxi(_burst_left - 1, 0)) * _cur_burst_gap + 0.1
		3:
			if _burst_left <= 0:
				return maxf(_t_left, 0.0) + 0.06
			return maxf(_next_shot_in, 0.0) + float(maxi(_burst_left - 1, 0)) * _cur_burst_gap + 0.1
		_:
			return 0.0


func set_active() -> void:
	if state == STATE_EMERGING and health > 0:
		state = STATE_ACTIVE
		_attack_cd = randf_range(fire_interval_min, fire_interval_max) * 0.5
		_token_retry_t = randf() * 0.25
		_anim_override = &""
		_anim_override_t = 0.0


func can_accept_sync() -> bool:
	return is_alive() and state == STATE_ACTIVE and _phase == 0 and _tokens_held <= 0 and _retreat_t <= 0.0 and _swarm_mode == SWARM_NONE


# --- Swarm maneuver API (called by the encounter swarm director) -----------
func is_in_swarm_mode() -> bool:
	return _swarm_mode != SWARM_NONE


func get_swarm_mode() -> int:
	return _swarm_mode


## Eligible to be pulled into a coordinated swarm pattern right now.
func can_join_swarm() -> bool:
	return is_alive() and state == STATE_ACTIVE and _swarm_mode == SWARM_NONE and _retreat_t <= 0.0


## Root the agent in a telegraphed hold/channel (charge orb + pose, no shots).
func begin_swarm_hold(telegraph: float = 0.0, charge_anim: bool = true) -> bool:
	if not is_alive() or state != STATE_ACTIVE:
		return false
	_cancel_attack(0.0, true)
	_swarm_mode = SWARM_HOLD
	_swarm_t = maxf(telegraph, 0.0)
	_order_move_t = 0.0
	_telegraph_fx_on = telegraph > 0.0
	_phase = 2 if telegraph > 0.0 else 0
	_cur_telegraph = maxf(telegraph, 0.05)
	_t_left = maxf(telegraph, 0.0)
	_anim_override = &""
	_anim_override_t = 0.0
	if charge_anim and telegraph > 0.0:
		_anim_override = ANIM_CHARGE
		_override_speed = 1.0
		_anim_override_t = telegraph + 0.1
	return true


## Order a reposition during a hold (e.g. sliding into an encircle flank slot).
func order_swarm_move(target: Vector3, duration: float, speed_mult: float = 1.4) -> void:
	_order_pos = target
	_order_move_t = maxf(duration, 0.0)
	_order_speed = maxf(speed_mult, 0.3)


## Rusher pounce: charge in place (`telegraph`), launch on a ballistic arc to
## `target` (`flight`), then stay vulnerable for `recover`. `on_land(agent,pos)`
## fires once on touchdown (the director drops the telegraphed blast there).
func start_swarm_pounce(target: Vector3, telegraph: float, flight: float, recover: float, on_land: Callable = Callable()) -> bool:
	if not is_alive() or state != STATE_ACTIVE:
		return false
	_cancel_attack(0.0, true)
	_swarm_mode = SWARM_POUNCE_READY
	_swarm_t = maxf(telegraph, 0.05)
	_swarm_target = target
	_pounce_flight = maxf(flight, 0.25)
	_pounce_recover = maxf(recover, 0.2)
	_swarm_pounce_cb = on_land
	_order_move_t = 0.0
	_telegraph_fx_on = true
	_phase = 2
	_cur_telegraph = _swarm_t
	_t_left = _swarm_t
	_anim_override = ANIM_CHARGE
	_override_speed = 1.0
	_anim_override_t = _swarm_t + 0.08
	_swarm_moves += 1
	return true


## Cancel a pattern's claim on this agent. Holds/charges abort immediately; an
## already-airborne pounce drops its landing callback (no blast) and finishes
## its arc normally so it never freezes mid-air.
func cancel_swarm_mode() -> void:
	if _swarm_mode == SWARM_POUNCE_AIR:
		_swarm_pounce_cb = Callable()
		_pounce_recover = minf(_pounce_recover, 0.35)
		return
	end_swarm_mode()


func end_swarm_mode() -> void:
	_swarm_mode = SWARM_NONE
	_swarm_t = 0.0
	_order_move_t = 0.0
	_swarm_pounce_cb = Callable()
	_telegraph_fx_on = false
	if _phase == 2 and _tokens_held <= 0:
		_phase = 0
	_t_left = 0.0
	_cur_telegraph = 0.05
	_anim_override = &""
	_anim_override_t = 0.0
	if _swarm_player_exc and player != null and is_instance_valid(player) and player is CollisionObject3D:
		remove_collision_exception_with(player as CollisionObject3D)
	_swarm_player_exc = false
	_token_retry_t = maxf(_token_retry_t, 0.45)
	_attack_cd = maxf(_attack_cd, 0.35)


## Leader-ordered synchronized shot: fire exactly one extra aimed shot after
## `delay` seconds without taking a normal token (the leader's special reserved
## the squad's fire budget for this window).
func order_sync_shot(delay: float) -> bool:
	if not can_accept_sync() or is_boss:
		return false
	if encounter == null or not encounter.is_player_targetable():
		return false
	_cancel_attack(0.0, false)
	_setup_attack(&"sync", 1, 0.56, 0.0, bullet_speed)
	_sync_mode = true
	_phase = 1
	_t_left = maxf(delay, 0.05)
	return true


## Fall back toward cover and hold fire (ally died, leader barked a regroup, or
## this agent is hurt). Revoked tokens are returned to the director.
func order_regroup(duration: float) -> void:
	if is_boss or state == STATE_DEAD:
		return
	if _swarm_mode != SWARM_NONE:
		cancel_swarm_mode()
	if _phase > 0 or _tokens_held > 0:
		_cancel_attack(0.7)
	_retreat_t = maxf(_retreat_t, duration)
	_think_t = 0.0


## Called by the director when it revokes tokens for a regroup (without the
## enemy itself asking for it).
func on_tokens_revoked() -> void:
	_tokens_held = 0
	if _swarm_mode != SWARM_NONE:
		return  # the swarm director owns phase/fx while a pattern is active
	if _sync_mode or _phase == 0:
		return
	_tokens_held = 0
	_phase = 0
	_t_left = 0.0
	_next_shot_in = 0.0
	_burst_left = 0
	_telegraph_fx_on = false
	_sync_mode = false
	_token_retry_t = 0.65


@rpc("call_local")
func hit() -> void:
	if state == STATE_DEAD or health <= 0:
		return
	health -= 1
	if health < 0:
		health = 0
	_hit_flash_t = HIT_FLASH_TIME
	if _flinch_cd <= 0.0 and state == STATE_ACTIVE and _visual != null:
		_flinch_cd = 0.36
		_anim_override = ANIM_FLINCH
		_override_speed = 1.2
		_anim_override_t = 0.3
	_on_damaged()
	if encounter != null and encounter.has_method(&"on_enemy_damaged"):
		encounter.on_enemy_damaged(self)
	if health <= 0:
		_die()


# ---------------------------------------------------------------------------
# Physics / AI frame
# ---------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if state == STATE_DEAD:
		_tick_dead(delta)
		return
	if not _ground_probed:
		_probe_ground()
	_hit_flash_t = maxf(0.0, _hit_flash_t - delta)
	_flinch_cd = maxf(0.0, _flinch_cd - delta)
	_muzzle_flash_t = maxf(0.0, _muzzle_flash_t - delta)
	_fx_t += delta
	if _anim_override_t > 0.0:
		_anim_override_t -= delta
		if _anim_override_t <= 0.0:
			_anim_override = &""
	if _visual == null:
		return

	if state == STATE_EMERGING:
		_desired_hvel = Vector3.ZERO
		_hvel = Vector3.ZERO
		if encounter != null and player != null and is_instance_valid(player):
			var to_p: Vector3 = encounter.get_player_pos() - global_position
			to_p.y = 0.0
			if to_p.length_squared() > 0.04:
				_aim_yaw = atan2(to_p.x, to_p.z)
		_apply_facing(delta)
		_apply_movement(delta)
		_update_fx(delta)
		_update_anim(delta)
		return

	if encounter == null or player == null or not is_instance_valid(player):
		_desired_hvel = Vector3.ZERO
		_apply_facing(delta)
		_apply_movement(delta)
		_update_fx(delta)
		_update_anim(delta)
		return

	_ai_update(delta)
	_apply_facing(delta)
	_apply_movement(delta)
	_update_fx(delta)
	_update_anim(delta)


func _ai_update(delta: float) -> void:
	var ppos: Vector3 = encounter.get_player_pos()
	var to_p: Vector3 = ppos - global_position
	to_p.y = 0.0
	var dist: float = to_p.length()
	_tick_role(delta)

	if _swarm_mode != SWARM_NONE:
		_ai_update_swarm(delta, to_p, dist)
		return

	if not encounter.is_player_targetable():
		if _phase > 0 or _tokens_held > 0:
			_cancel_attack(0.8)
		_retreat_t = 0.0
		_desired_hvel = Vector3.ZERO
		if dist > 0.15:
			_aim_yaw = atan2(to_p.x, to_p.z)
		return

	if _retreat_cd > 0.0:
		_retreat_cd -= delta

	# Regroup / hurt retreat: break contact, no firing, no token requests.
	if _retreat_t > 0.0:
		_retreat_t -= delta
		if _phase > 0 or _tokens_held > 0:
			_cancel_attack(0.8)
		_think_t -= delta
		if _think_t <= 0.0:
			_think_t = 0.3
			_retreat_target = _compute_retreat_target()
		_steer_to(_retreat_target, move_speed * 1.12, delta)
		if dist > 0.2:
			_aim_yaw = atan2(to_p.x, to_p.z)
		if _retreat_t <= 0.0:
			_think_t = 0.0
			_token_retry_t = 0.25
		return

	# Refresh the flank-slot target a few times per second (throttled queries).
	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = 0.22 + _slot_phase
		_slot_target = _compute_slot_target()
	_orbit_t += delta
	if _attack_cd > 0.0:
		_attack_cd -= delta
	if _token_retry_t > 0.0:
		_token_retry_t -= delta

	match _phase:
		0:
			_steer_to(_slot_target, move_speed, delta)
			_face_player_or_move(to_p, dist)
			if _attack_cd <= 0.0 and _token_retry_t <= 0.0 and _can_start_attack(dist):
				if _has_los_to_player():
					_begin_attack_request()
		1:
			# Holding tokens, waiting for the teammate ahead to finish firing.
			_steer_to(_slot_target, strafe_speed, delta)
			if dist > 0.1:
				_aim_yaw = atan2(to_p.x, to_p.z)
			_t_left -= delta
			if _t_left <= 0.0:
				_enter_telegraph()
		2:
			# Telegraph: obvious growing muzzle orb + core flare + charge tone.
			_steer_to(_slot_target, strafe_speed * 0.55, delta)
			if dist > 0.1:
				_aim_yaw = atan2(to_p.x, to_p.z)
			_t_left -= delta
			if _t_left <= 0.0:
				_enter_burst()
		3:
			_steer_to(_slot_target, strafe_speed * 0.45, delta)
			if dist > 0.1:
				_aim_yaw = atan2(to_p.x, to_p.z)
			if _burst_left > 0:
				_next_shot_in -= delta
				if _next_shot_in <= 0.0:
					_burst_left -= 1
					if _fire_shot_now():
						_next_shot_in = _cur_burst_gap
						if _burst_left <= 0:
							_t_left = 0.07
					else:
						_burst_left = 0
						_t_left = 0.0
			else:
				_t_left -= delta
				if _t_left <= 0.0:
					_finish_burst()
		4:
			_steer_to(_slot_target, move_speed * 0.75, delta)
			_face_player_or_move(to_p, dist)
			_t_left -= delta
			if _t_left <= 0.0:
				_phase = 0


func _ai_update_swarm(delta: float, to_p: Vector3, dist: float) -> void:
	match _swarm_mode:
		SWARM_HOLD:
			if _order_move_t > 0.0:
				_order_move_t -= delta
				_steer_to(_order_pos, move_speed * _order_speed, delta)
				if _order_move_t <= 0.0:
					_desired_hvel = Vector3.ZERO
			else:
				_desired_hvel = Vector3.ZERO
			if dist > 0.1:
				_aim_yaw = atan2(to_p.x, to_p.z)
			if _telegraph_fx_on:
				_t_left = maxf(_t_left - delta, 0.0)
			_swarm_t = maxf(_swarm_t - delta, 0.0)
		SWARM_POUNCE_READY:
			_desired_hvel = Vector3.ZERO
			if dist > 0.1:
				_aim_yaw = atan2(to_p.x, to_p.z)
			_swarm_t -= delta
			_t_left = maxf(_swarm_t, 0.0)
			if _swarm_t <= 0.0:
				_launch_swarm_pounce()
		SWARM_POUNCE_AIR:
			_desired_hvel = Vector3.ZERO
			_swarm_t -= delta
		SWARM_POUNCE_RECOVER:
			_desired_hvel = Vector3.ZERO
			if dist > 0.1:
				_aim_yaw = atan2(to_p.x, to_p.z)
			_swarm_t -= delta
			if _swarm_t <= 0.0:
				end_swarm_mode()
		_:
			end_swarm_mode()


func _launch_swarm_pounce() -> void:
	if state == STATE_DEAD:
		return
	var pos: Vector3 = global_position
	var gy: float = _ground_y if _has_physics_floor else pos.y
	var d := Vector3(_swarm_target.x - pos.x, 0.0, _swarm_target.z - pos.z)
	var ft: float = maxf(_pounce_flight, 0.25)
	var target_y: float = maxf(_swarm_target.y, gy)
	var vy: float = (target_y - pos.y + 0.5 * GRAVITY * ft * ft) / ft
	_swarm_air_vel = Vector3(d.x / ft, vy, d.z / ft)
	_swarm_mode = SWARM_POUNCE_AIR
	_swarm_t = ft
	_phase = 0
	_telegraph_fx_on = false
	_t_left = 0.0
	_anim_override = ANIM_RUN
	_override_speed = 1.55
	_anim_override_t = ft + 0.1
	if d.length_squared() > 0.04:
		_aim_yaw = atan2(d.x, d.z)
	# Fly through the player's capsule instead of body-blocking the pounce.
	if player != null and is_instance_valid(player) and player is CollisionObject3D and not _swarm_player_exc:
		add_collision_exception_with(player as CollisionObject3D)
		_swarm_player_exc = true
	_hvel = Vector3.ZERO
	_dash_vel = Vector3.ZERO
	_play_sfx(&"whoosh", -8.0, 0.86 + randf_range(-0.04, 0.04))
	var host: Node = _fx_host()
	if host != null and host.is_inside_tree():
		CityFx.spawn_pulse(host, pos + Vector3(0.0, core_height, 0.0), emitter_color, 0.72, 0.22)


func _finish_swarm_landing() -> void:
	velocity = Vector3.ZERO
	_swarm_air_vel = Vector3.ZERO
	if not _has_physics_floor:
		global_position.y = maxf(_swarm_target.y, _ground_y)
	elif global_position.y < _ground_y - 0.25:
		global_position.y = _ground_y
	if _swarm_player_exc and player != null and is_instance_valid(player) and player is CollisionObject3D:
		remove_collision_exception_with(player as CollisionObject3D)
	_swarm_player_exc = false
	_swarm_mode = SWARM_POUNCE_RECOVER
	_swarm_t = _pounce_recover
	_hvel = Vector3.ZERO
	_dash_vel = Vector3.ZERO
	_desired_hvel = Vector3.ZERO
	_anim_override = &""
	_anim_override_t = 0.0
	var cb: Callable = _swarm_pounce_cb
	_swarm_pounce_cb = Callable()
	_swarm_pounces += 1
	if cb.is_valid():
		cb.call(self, global_position)


func _face_player_or_move(to_p: Vector3, dist: float) -> void:
	if dist <= max_attack_range * 1.12 and dist > 0.1:
		_aim_yaw = atan2(to_p.x, to_p.z)
	elif _hvel.length_squared() > 0.36:
		_aim_yaw = atan2(_hvel.x, _hvel.z)


func _can_start_attack(dist: float) -> bool:
	if dist > max_attack_range or dist < min_attack_range:
		return false
	return _can_start_attack_hook(dist)


func _can_start_attack_hook(_dist: float) -> bool:
	return true


func _begin_attack_request() -> void:
	var delay: float = float(encounter.request_fire_tokens(self, 1))
	if delay < 0.0:
		_token_retry_t = randf_range(0.18, 0.36)
		return
	_setup_attack(&"normal", burst_count, _adjusted_telegraph(telegraph_time), burst_gap, bullet_speed)
	if delay > 0.0:
		_phase = 1
		_t_left = delay
	else:
		_enter_telegraph()


func _setup_attack(kind: StringName, count: int, tele: float, gap: float, speed: float) -> void:
	_cur_kind = kind
	_burst_left = count
	_cur_telegraph = maxf(tele, 0.1)
	_cur_burst_gap = gap
	_cur_bullet_speed = speed
	_t_left = 0.0
	_next_shot_in = 0.0
	_sync_mode = false


## Fairness cadence: a fast / airborne player draws a slightly snappier
## cadence (far harder to hit anyway), while a slow or stationary player gets
## longer telegraphs and cooldowns so hits never feel cheap.
func _player_speed01() -> float:
	if encounter == null:
		return 0.5
	return clampf(encounter.get_player_speed() / 6.6, 0.0, 1.0)


func _adjusted_telegraph(base_time: float) -> float:
	var s: float = _player_speed01()
	var t: float = base_time * lerpf(1.16, 0.9, s)
	var d: float = 99.0
	if encounter != null:
		d = global_position.distance_to(encounter.get_player_pos())
	if d < 6.0:
		t += 0.1
	return t


func _compute_cooldown() -> float:
	var s: float = _player_speed01()
	var cd: float = randf_range(fire_interval_min, fire_interval_max)
	cd *= lerpf(1.22, 0.9, s)
	cd *= _cooldown_scale_hook()
	return maxf(cd, 0.6)


func _cooldown_scale_hook() -> float:
	if encounter != null and encounter.has_method(&"is_squad_enraged"):
		var v: Variant = encounter.call(&"is_squad_enraged")
		if v is bool and bool(v):
			return 0.88
	return 1.0


func _enter_telegraph() -> void:
	_phase = 2
	_t_left = _cur_telegraph
	_telegraph_fx_on = true
	_play_sfx(&"laser_charge", -18.0 if not is_boss else -13.0, (1.32 if not is_boss else 0.82) + randf_range(-0.04, 0.04))


func _enter_burst() -> void:
	_phase = 3
	_telegraph_fx_on = false
	_next_shot_in = 0.0
	_t_left = 0.0
	_anim_override = ANIM_FIRE
	_override_speed = 0.9
	_anim_override_t = 0.85
	_on_burst_start()
	var host: Node = _fx_host()
	if host != null:
		CityFx.spawn_pulse(host, _muzzle_global(), emitter_color, core_size * (3.0 if is_boss else 2.2), 0.18)


func _finish_burst() -> void:
	var was_sync: bool = _sync_mode
	_sync_mode = false
	_telegraph_fx_on = false
	_tokens_held = 0
	if encounter != null:
		encounter.release_fire_tokens(self)
	_phase = 4
	_t_left = 0.16
	_attack_cd = _compute_cooldown()
	_cur_kind = &"normal"
	_on_burst_finished()
	# Hurt agents disengage to regroup after finishing their volley.
	if not was_sync and not is_boss and retreat_health_frac > 0.0 and _retreat_cd <= 0.0 and _retreat_t <= 0.0:
		if float(health) / float(maxi(max_health, 1)) <= retreat_health_frac:
			_retreat_t = retreat_time
			_retreat_cd = 9.0
			_think_t = 0.0


func _cancel_attack(retry_delay: float, do_release: bool = true) -> void:
	if do_release and encounter != null:
		encounter.release_fire_tokens(self)
	_tokens_held = 0
	_phase = 0
	_t_left = 0.0
	_next_shot_in = 0.0
	_burst_left = 0
	_telegraph_fx_on = false
	_sync_mode = false
	_cur_kind = &"normal"
	_token_retry_t = retry_delay


# --- Hooks overridden by the boss ------------------------------------------
func _tick_role(_delta: float) -> void:
	pass


func _slot_radius_now() -> float:
	return slot_radius


func _on_damaged() -> void:
	pass


func _on_burst_start() -> void:
	pass


func _on_burst_finished() -> void:
	pass


func _on_death_hook() -> void:
	pass


# ---------------------------------------------------------------------------
# Targeting / movement
# ---------------------------------------------------------------------------
func _orbit_offset_deg() -> float:
	return sin(_orbit_t * TAU / maxf(orbit_period, 0.5)) * orbit_amp


func _compute_slot_target() -> Vector3:
	if encounter == null:
		return global_position
	var center: Vector3 = encounter.get_slot_center(cutoff_lead)
	var ang: float = slot_angle + _orbit_offset_deg()
	return encounter.find_slot_point(center, ang, _slot_radius_now(), true)


func _compute_retreat_target() -> Vector3:
	if encounter == null:
		return global_position
	return encounter.find_retreat_point(global_position, slot_radius + 5.0)


func _eye_pos() -> Vector3:
	return global_position + Vector3(0.0, core_height + 0.32, 0.0)


func _has_los_to_player() -> bool:
	if encounter == null:
		return false
	return encounter.has_los(_eye_pos(), encounter.get_player_aim_point())


func _muzzle_global() -> Vector3:
	return global_transform * Vector3(-muzzle_side, muzzle_height, muzzle_forward)


func _fx_host() -> Node:
	if encounter != null and encounter.has_method(&"get_fx_host"):
		return encounter.get_fx_host()
	return get_parent()


func _steer_to(target: Vector3, speed: float, delta: float) -> void:
	var pos: Vector3 = global_position
	var to: Vector3 = target - pos
	to.y = 0.0
	var dist: float = to.length()
	if dist < 0.18:
		_desired_hvel = Vector3.ZERO
		return
	var dir: Vector3 = to / dist
	var want_speed: float = speed
	# Slide around the player's capsule instead of head-butting it.
	if player != null and is_instance_valid(player) and player is Node3D:
		var ppos: Vector3 = (player as Node3D).global_position
		var from_p := Vector3(pos.x - ppos.x, 0.0, pos.z - ppos.z)
		var pd: float = from_p.length()
		var avoid_d: float = capsule_radius + 1.15
		if pd > 0.001 and pd < avoid_d and dir.dot(-from_p / pd) > 0.15:
			var w: float = (avoid_d - pd) / avoid_d
			dir = (dir + (from_p / pd) * (1.4 * w)).normalized()
	if _unstuck_t > 0.0:
		_unstuck_t -= delta
		dir = _unstuck_dir
		want_speed = speed
	elif dist > 0.7:
		dir = _avoid_obstacles(pos, dir)
	else:
		want_speed = speed * clampf(dist / 0.7, 0.3, 1.0)
	# Separation steering: squad mates ease off their slot approach and slide
	# apart before their capsules touch, so flank slots never stack up.
	var sep := Vector3.ZERO
	var crowd: float = 0.0
	if encounter != null:
		for e in encounter.get_enemies():
			if e == self or e == null or not is_instance_valid(e):
				continue
			if e is Node3D:
				var ep: Vector3 = (e as Node3D).global_position
				var d: Vector3 = pos - ep
				d.y = 0.0
				var dl: float = d.length()
				var min_d: float = 2.0 + capsule_radius
				if dl > 0.001 and dl < min_d:
					var k: float = (min_d - dl) / min_d
					sep += (d / dl) * k
					crowd = maxf(crowd, k)
	_desired_hvel = dir * want_speed * (1.0 - 0.6 * clampf(crowd / 0.55, 0.0, 1.0)) + sep * 5.5


func _avoid_obstacles(pos: Vector3, dir: Vector3) -> Vector3:
	var excl: Array[RID] = []
	if encounter != null:
		excl = encounter.get_enemy_rids()
	else:
		excl.append(get_rid())
	var look: float = 1.55 + capsule_radius + 0.35 + (0.25 if is_boss else 0.0)
	var hi: Vector3 = pos + Vector3(0.0, core_height, 0.0)
	var lo: Vector3 = pos + Vector3(0.0, 0.45, 0.0)
	if not _ray_blocked(hi, hi + dir * look, excl) and not _ray_blocked(lo, lo + dir * look, excl):
		return dir
	for deg in [30.0, -30.0, 58.0, -58.0, 88.0, -88.0, 122.0, -122.0]:
		var d2: Vector3 = dir.rotated(Vector3.UP, deg_to_rad(deg) * _orbit_sign)
		if not _ray_blocked(hi, hi + d2 * look, excl):
			return d2
	return -dir


func _ray_blocked(from: Vector3, to: Vector3, excl: Array[RID]) -> bool:
	if not is_inside_tree():
		return false
	var world: World3D = get_world_3d()
	if world == null:
		return false
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	if space == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, excl)
	return not space.intersect_ray(q).is_empty()


func _apply_facing(delta: float) -> void:
	var turn_rate: float = 10.0 if (_phase >= 1 and _phase <= 3) else 6.5
	_face_yaw = lerp_angle(_face_yaw, _aim_yaw, 1.0 - exp(-turn_rate * delta))
	rotation.y = _face_yaw


func _apply_movement(delta: float) -> void:
	if _swarm_mode == SWARM_POUNCE_AIR:
		_apply_pounce_air_movement(delta)
		return
	_hvel = _hvel.move_toward(_desired_hvel, accel * delta)
	if _dash_vel.length_squared() > 0.01:
		_dash_vel *= exp(-8.5 * delta)
		if _dash_vel.length_squared() < 0.04:
			_dash_vel = Vector3.ZERO
	else:
		_dash_vel = Vector3.ZERO

	# Arena safety: never get pushed outside the playable block.
	if encounter != null:
		var c: Vector3 = encounter.get_arena_center()
		var max_r: float = encounter.get_arena_radius() + 2.0
		var off := Vector3(global_position.x - c.x, 0.0, global_position.z - c.z)
		if off.length() > max_r:
			var back: Vector3 = -off.normalized() * 3.0
			_hvel = _hvel.lerp(back, 0.35)

	velocity.x = _hvel.x + _dash_vel.x
	velocity.z = _hvel.z + _dash_vel.z
	if _has_physics_floor:
		if is_on_floor():
			velocity.y = -0.5
		else:
			velocity.y = maxf(velocity.y - GRAVITY * delta, -32.0)
	else:
		velocity.y = 0.0

	var prev: Vector3 = global_position
	move_and_slide()
	if not _has_physics_floor:
		global_position.y = _ground_y
		velocity.y = 0.0

	# Stuck detection while trying to move: flip orbit side and sidestep.
	var want: float = _desired_hvel.length()
	if want > 1.2 and _unstuck_t <= 0.0:
		var moved := Vector3(global_position.x - prev.x, 0.0, global_position.z - prev.z).length()
		if moved < want * delta * 0.3:
			_stuck_t += delta
			if _stuck_t > 0.5:
				_stuck_t = 0.0
				_orbit_sign = -_orbit_sign
				_unstuck_t = 0.75
				var perp := Vector3(_desired_hvel.z, 0.0, -_desired_hvel.x)
				if perp.length_squared() > 0.001:
					perp = perp.normalized() * _orbit_sign
					_unstuck_dir = _avoid_obstacles(global_position, perp)
				else:
					_unstuck_dir = perp
				_think_t = 0.0
		else:
			_stuck_t = maxf(0.0, _stuck_t - delta * 0.5)
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta)


## Ballistic pounce flight: no floor snap, gravity on the arc, lands when the
## floor is reached / flight time runs out (or a wall stops the arc).
func _apply_pounce_air_movement(delta: float) -> void:
	_hvel = Vector3.ZERO
	_dash_vel = Vector3.ZERO
	velocity = _swarm_air_vel
	move_and_slide()
	_swarm_air_vel = velocity
	_swarm_air_vel.y -= GRAVITY * delta
	var grounded: bool = is_on_floor() and _swarm_air_vel.y <= 0.0
	var reached_floor: bool = _has_physics_floor and global_position.y <= _ground_y + 0.06 and _swarm_air_vel.y <= 0.0
	if grounded or reached_floor or _swarm_t <= 0.0:
		_finish_swarm_landing()


func _probe_ground() -> void:
	_ground_probed = true
	var pos: Vector3 = global_position
	var fallback_y: float = pos.y
	if encounter != null:
		fallback_y = encounter.get_ground_y()
	_has_physics_floor = false
	_ground_y = fallback_y
	if is_inside_tree() and get_world_3d() != null:
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		if space != null:
			var excl: Array[RID] = []
			if encounter != null:
				excl = encounter.get_enemy_rids()
			else:
				excl.append(get_rid())
			var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 2.2, 0.0), pos + Vector3(0.0, -4.0, 0.0), 1, excl)
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty():
				var hy: float = (hit.get("position", pos) as Vector3).y
				if absf(hy - fallback_y) < 3.5 or fallback_y == pos.y:
					_ground_y = hy
					_has_physics_floor = true
				else:
					_ground_y = fallback_y
	global_position.y = _ground_y + 0.02
	velocity.y = 0.0


# ---------------------------------------------------------------------------
# Firing
# ---------------------------------------------------------------------------
func _fire_shot_now() -> bool:
	if encounter == null or not encounter.is_player_targetable():
		return false
	var aim_pos: Vector3 = encounter.get_player_aim_point()
	var muzzle: Vector3 = _muzzle_global()
	var chest: Vector3 = global_position + Vector3(0.0, core_height + 0.3, 0.0)
	if encounter.is_segment_blocked(chest, muzzle):
		return false
	if not encounter.has_los(muzzle, aim_pos):
		return false
	var pvel: Vector3 = encounter.get_player_velocity()
	var to_target: Vector3 = aim_pos - muzzle
	var dist: float = to_target.length()
	if dist < 0.2:
		return false
	var flight_t: float = dist / maxf(_cur_bullet_speed, 1.0)
	var lead_vec: Vector3 = pvel * (flight_t * lead)
	lead_vec.y = clampf(lead_vec.y, -1.0, 1.5)
	var max_lead: float = 3.2 if is_boss else 2.6
	if lead_vec.length() > max_lead:
		lead_vec = lead_vec.normalized() * max_lead
	var target: Vector3 = aim_pos + lead_vec * (0.55 if _sync_mode else 1.0)
	var dir: Vector3 = (target - muzzle).normalized()
	var jitter: float = deg_to_rad(aim_jitter_deg)
	dir = dir.rotated(Vector3.UP, randf_range(-jitter, jitter))
	var right_axis: Vector3 = dir.cross(Vector3.UP)
	if right_axis.length_squared() > 0.001:
		dir = dir.rotated(right_axis.normalized(), randf_range(-jitter, jitter) * 0.6).normalized()

	var host: Node = encounter.get_projectile_host()
	if host == null or not is_instance_valid(host):
		return false
	var bullet: CharacterBody3D = BulletScene.instantiate() as CharacterBody3D
	if bullet == null:
		return false
	bullet.set("shooter", self)
	bullet.set("player_owned", false)
	bullet.set("bullet_speed", _cur_bullet_speed)
	bullet.set("time_alive", 4.5)
	host.add_child(bullet, true)
	bullet.global_transform.origin = muzzle
	var look_target: Vector3 = muzzle + dir * 25.0
	var up: Vector3 = Vector3.UP if absf(dir.y) < 0.96 else Vector3(0.0, 0.0, 1.0)
	bullet.look_at(look_target, up)
	if not is_equal_approx(bullet_scale, 1.0):
		bullet.scale = Vector3.ONE * bullet_scale
	# Squad projectiles never hurt squad mates (bullets pass through allies).
	for e in encounter.get_enemies():
		if e != null and is_instance_valid(e) and e is CollisionObject3D:
			bullet.add_collision_exception_with(e as CollisionObject3D)
	encounter.notify_shot_fired(self, bullet)

	_muzzle_flash_t = 0.1
	_play_sfx(&"boss_shoot", (-6.0 if is_boss else -9.0), (0.9 if is_boss else 1.24) + randf_range(-0.05, 0.05))
	var fx: Node = _fx_host()
	if fx != null:
		CityFx.spawn_pulse(fx, muzzle, emitter_color, core_size * (2.4 if is_boss else 1.8), 0.14)
	return true


# ---------------------------------------------------------------------------
# Visual FX + animation
# ---------------------------------------------------------------------------
func _update_fx(delta: float) -> void:
	var f: float = clampf(_hit_flash_t / HIT_FLASH_TIME, 0.0, 1.0)
	var tele_p: float = 0.0
	var show_tele: bool = _telegraph_fx_on and _phase == 2
	if show_tele:
		tele_p = 1.0 - clampf(_t_left / maxf(_cur_telegraph, 0.05), 0.0, 1.0)
	if _rim_mat != null:
		_rim_mat.set_shader_parameter(&"hit", f)
	# Body trim charges up visibly during the telegraph and flashes white-hot
	# on every hit.
	var armor_e: float = 2.2 + 1.4 * tele_p + 1.3 * f
	var emit_e: float = 6.4 * (1.0 + 0.75 * tele_p + 0.55 * f)
	for m in _armor_mats:
		m.emission_energy_multiplier = armor_e
	for m in _emitter_mats:
		m.emission_energy_multiplier = emit_e
	if _core != null:
		var pulse: float = 1.0 + 0.07 * sin(_fx_t * 3.2 + orbit_phase)
		_core.scale = Vector3.ONE * core_size * (pulse + 0.55 * tele_p + 0.5 * f)
	if _light != null:
		var base_e: float = idle_light_energy + 5.5 * tele_p + 4.5 * f
		base_e += 0.12 * sin(_fx_t * 2.6)
		_light.light_energy = base_e
	if _orb != null:
		if show_tele:
			var s: float = core_size * (1.1 + 2.9 * tele_p) * (1.0 + 0.12 * sin(_fx_t * 30.0))
			_orb.scale = Vector3.ONE * s
			_orb.visible = true
			_orb_mat.albedo_color = Color(emitter_color.r * 3.4, emitter_color.g * 3.4, emitter_color.b * 3.4, 0.62 + 0.38 * tele_p)
		elif _muzzle_flash_t > 0.0:
			var k: float = _muzzle_flash_t / 0.1
			_orb.scale = Vector3.ONE * core_size * (1.4 + 3.4 * k)
			_orb.visible = true
			_orb_mat.albedo_color = Color(1.0, 0.9, 0.72, 0.95 * k)
		elif _orb.visible:
			_orb.visible = false
	if _halo != null and _halo_mat != null:
		_halo.rotate_object_local(Vector3(0.0, 1.0, 0.0), delta * 1.1)
		var hs: float = 1.0 + 0.06 * sin(_fx_t * 2.4) + 0.2 * tele_p + 0.15 * f
		_halo.scale = Vector3(1.08 * hs, 1.0, 1.28 * hs)
		_halo_mat.albedo_color = Color(emitter_color.r * 2.9, emitter_color.g * 2.9, emitter_color.b * 2.9, clampf(0.55 + 0.2 * sin(_fx_t * 2.8) + 0.25 * tele_p + 0.25 * f, 0.0, 1.0))


func _play_anim(anim_name: StringName, blend: float = 0.16, speed: float = 1.0) -> void:
	if _anim == null:
		return
	_anim.speed_scale = speed
	if _anim_current == anim_name:
		return
	_anim_current = anim_name
	var full := StringName("city/" + String(anim_name))
	if _anim.has_animation(full):
		_anim.play(full, blend)


func _update_anim(delta: float) -> void:
	if _anim == null:
		return
	if _anim_override != &"" and _anim_override_t > 0.0:
		_play_anim(_anim_override, 0.07, _override_speed)
		return
	if state == STATE_EMERGING:
		_play_anim(ANIM_CHARGE if is_boss else ANIM_IDLE, 0.2, 1.0)
		return
	var v: Vector3 = Vector3(_hvel.x + _dash_vel.x, 0.0, _hvel.z + _dash_vel.z)
	var local_v: Vector3 = global_transform.basis.inverse() * v
	var planar: float = Vector2(local_v.x, local_v.z).length()
	var want: StringName = ANIM_IDLE
	var speed: float = 1.0
	if planar > 0.35:
		var ax: float = absf(local_v.x)
		var az: float = absf(local_v.z)
		if ax > az * 0.85 and ax > 0.25:
			want = ANIM_STRAFE_L if local_v.x > 0.0 else ANIM_STRAFE_R
			speed = clampf(planar / 3.1, 0.7, 1.55)
		elif local_v.z < -0.25:
			want = ANIM_STRAFE_B
			speed = clampf(planar / 3.2, 0.7, 1.5)
		elif planar > 4.5:
			want = ANIM_RUN
			speed = clampf(planar / 4.6, 0.8, 1.55)
		else:
			want = ANIM_WALK
			speed = clampf(planar / 3.4, 0.75, 1.5)
	elif _dash_vel.length_squared() > 1.0:
		want = ANIM_RUN
		speed = 1.4
	_play_anim(want, 0.16, speed)


# ---------------------------------------------------------------------------
# Sound helper (defensive: never asks GameAudio for a name it doesn't expose)
# ---------------------------------------------------------------------------
func _play_sfx(sfx_name: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var ga: Node = get_tree().root.get_node_or_null(^"GameAudio")
	if ga == null or not ga.has_method(&"play_sfx"):
		return
	var scr: Script = ga.get_script() as Script
	if scr != null:
		var consts: Dictionary = scr.get_script_constant_map()
		if consts.has("SFX_FILES"):
			var files: Variant = consts["SFX_FILES"]
			if files is Dictionary and not (files as Dictionary).has(sfx_name):
				return
	ga.call(&"play_sfx", sfx_name, volume_db, pitch)


# ---------------------------------------------------------------------------
# Death
# ---------------------------------------------------------------------------
func _die() -> void:
	if state == STATE_DEAD:
		return
	state = STATE_DEAD
	health = 0
	_tokens_held = 0
	if encounter != null:
		encounter.release_fire_tokens(self)
	# Dropping out of a swarm pattern mid-maneuver: never leave a dangling
	# landing callback, collision exception or telegraph.
	_swarm_mode = SWARM_NONE
	_swarm_t = 0.0
	_order_move_t = 0.0
	_swarm_pounce_cb = Callable()
	if _swarm_player_exc and player != null and is_instance_valid(player) and player is CollisionObject3D:
		remove_collision_exception_with(player as CollisionObject3D)
	_swarm_player_exc = false
	_telegraph_fx_on = false
	_sync_mode = false
	_burst_left = 0
	_hvel = Vector3.ZERO
	_dash_vel = Vector3.ZERO
	_desired_hvel = Vector3.ZERO
	velocity = Vector3.ZERO
	if _orb != null:
		_orb.visible = false
	if _anim != null:
		_anim.stop()
	if _col_shape != null:
		_col_shape.set_deferred("disabled", true)
	collision_layer = 0
	collision_mask = 0
	_dead_t = 0.0
	_dead_linger = BOSS_CORPSE_LINGER if is_boss else CORPSE_LINGER
	var burst_pos: Vector3 = global_position + Vector3(0.0, core_height + 0.2, 0.0)
	var host: Node = _fx_host()
	if host != null:
		CityFx.spawn_burst(host, burst_pos, emitter_color, 0.95 if is_boss else 0.34, is_boss)
	if is_boss:
		_play_sfx(&"big_explosion", -3.0, 0.92)
		_play_sfx(&"boss_die", -2.5, 1.0)
	else:
		_play_sfx(&"explosion", -8.0, randf_range(0.95, 1.08))
		_play_sfx(&"whoosh", -15.0, 0.8)
	if _core != null:
		_core.visible = false
	if _halo != null:
		_halo.visible = false
	if _light != null:
		_light.light_energy = 0.0
	if _rim_mat != null:
		_rim_mat.set_shader_parameter(&"hit", 1.0)
	_on_death_hook()
	if encounter != null and encounter.has_method(&"on_enemy_killed"):
		encounter.on_enemy_killed(self)


func _tick_dead(delta: float) -> void:
	_dead_t += delta
	if _visual != null:
		var target_tilt: float = deg_to_rad(-82.0) * _corpse_fall_sign
		_visual.rotation.x = lerp_angle(_visual.rotation.x, target_tilt, 1.0 - exp(-8.0 * delta))
		_visual.position.y = lerpf(_visual.position.y, 0.09, 1.0 - exp(-7.0 * delta))
	if _light != null:
		_light.light_energy = maxf(0.0, _light.light_energy - delta * 6.0)
	if _dead_t >= _dead_linger:
		queue_free()
