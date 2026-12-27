class_name Player
extends CharacterBody3D


enum Animations {
	JUMP_UP,
	JUMP_DOWN,
	STRAFE,
	WALK,
}

const Difficulty = preload("res://player/difficulty.gd")
const MOTION_INTERPOLATE_SPEED: float = 10.0
const MOTION_BRAKE_RESPONSE: float = 15.0
const MOTION_REVERSE_RESPONSE: float = 24.0
const ROTATION_INTERPOLATE_SPEED: float = 10.0
const TURN_MOST: float = 15.0 ## radians a second
const BODY_LEAN_PITCH_MAX: float = 0.17
const BODY_LEAN_ROLL_MAX: float = 0.20
const BODY_LEAN_PULL: float = 130.0
const BODY_LEAN_DRAG: float = 15.0 ## a little under critical: he settles past the middle and back

const MIN_AIRBORNE_TIME: float = 0.1
const JUMP_SPEED: float = 12.8
const RISE_GRAVITY_MULT: float = 1.75
const FALL_GRAVITY_MULT: float = 2.0
const JUMP_BUFFER_TIME: float = 0.12
const COYOTE_TIME: float = 0.11
# Hold-to-charge high jump: releasing jump before JUMP_TAP_WINDOW fires the
# normal tap jump; holding past it charges over JUMP_CHARGE_TIME to a launch
# that scales smoothly from 1.0x to JUMP_CHARGE_MAX_MULT x JUMP_SPEED.
const JUMP_TAP_WINDOW: float = 0.10
const JUMP_CHARGE_TIME: float = 0.65
const JUMP_CHARGE_MAX_MULT: float = 1.80 ## fifteen metres: up onto the rack walls
const JUMP_CHARGE_DIP: float = 0.075
# Directional charged jump: held movement input turns the high jump into a
# rocket-assisted flight in that direction (full charge launch speed + thrust).
const JUMP_CHARGE_FLIGHT_SPEED: float = 15.0
const STUCK_RECOVERY_TIME: float = 0.6
const AIR_CONTROL_SPEED: float = 7.2
const AIR_CONTROL_RESPONSE: float = 7.0
const STEP_INTERVAL: float = 0.25
const STROLL_CYCLE: float = 1.25 ## seconds
const STROLL_GROUND: float = 0.804 ## the size the skeleton is drawn at
const STROLL_PER_MOTION: float = 2.84 ## how fast to play it to cover the ground asked for
const FIRE_INTERVAL: float = 0.22 ## the right arm, held down
const FIRE_LEFT: float = 0.22
const FIRE_APART: float = 0.11 ## both held, they take turns
const CHARGE_COSTS: int = 6 ## out of the right gun
const TOO_FAST: float = 8.6 ## quicker than he can run: nothing fired from there is held steady
const LAND_RING_TIME: float = 0.38
const GUN_RAISE_RATE: float = 42.0
const GUN_LOWER_RATE: float = 6.0
const GUN_LINGER_TIME: float = 0.5
const MANTLE_MAX_RISE: float = 1.15
const MANTLE_MIN_RISE: float = 0.03
const MANTLE_PROBE_DIST: float = 1.05
const MANTLE_FORWARD_PAST: float = 0.38
const MANTLE_DURATION: float = 0.20
# Hip-fire cone half-angle (radians): wider than aimed fire, still tight enough to hit what you point at.
const HIP_FIRE_SPREAD: float = 0.022
# Two triggers. SHOOT held: one weak shot after another. CHARGE held: the big
# one fills over CHARGE_TIME to CHARGE_MAX_HITS, and goes when it is let go.
const TAP_WINDOW: float = 0.12
const CHARGE_TIME: float = 1.0
const CHARGE_MIN_HITS: int = 2
const CHARGE_MAX_HITS: int = 6
const TAP_BUFFER_TIME: float = 0.25 ## a little over the time between two shots
const CHARGE_RELEASE_BUFFER: float = 0.35
const CHARGE_RELEASE_RING_TIME: float = 0.24
const FxHelpers = preload("res://datacenter/fx_helpers.gd")
const EnergyFx = preload("res://effects_shared/energy_fx.gd")
const Impact = preload("res://effects_shared/impact.gd")
const BulletScene: PackedScene = preload("res://player/bullet/bullet.tscn")
const Bite = preload("res://effects_shared/bite.gd")
const Comfort = preload("res://effects_shared/comfort.gd")
const HipFireReticle = preload("res://player/hip_fire_reticle.gd")
const LockOnReticle = preload("res://player/lock_on_reticle.gd")
const ChargeHud = preload("res://player/charge_hud.gd")
const Magazine = preload("res://player/magazine.gd")
const MagazineHud = preload("res://player/magazine_hud.gd")
const Reload = preload("res://player/reload.gd")
const Ward = preload("res://effects_shared/ward.gd")
const GunSteam = preload("res://player/gun_steam.gd")
const BossHealthHud = preload("res://player/boss_health_hud.gd")
const HullHud = preload("res://player/hull_hud.gd")
const JumpChargeHud = preload("res://player/jump_charge_hud.gd")
const RightArmModifier = preload("res://player/right_arm_modifier.gd")
const SoftParticleTexture = preload("res://player/particle_soft_texture.gd")

enum ChargeState {
	IDLE,
	PRESSED,
	CHARGING,
	FULL,
}

enum JumpChargeState {
	IDLE,
	PRESSED,
	CHARGING,
	FULL,
}

# Lightweight damage model (server-authoritative simulation, local HUD).
const MAX_HEALTH: float = 100.0
const REGULAR_HIT_DAMAGE: float = 9.0
const RESPAWN_INVULNERABILITY: float = 1.5
const KNOCKBACK_DAMPING: float = 5.0
const HEALTH_BAR_WIDTH: float = 368.0
const DEATH_MENU_DELAY: float = 2.1
const LOW_HEALTH_FRACTION: float = 0.32
const HURT_RESPONSE_COOLDOWN: float = 1.25

var airborne_time: float = 100.0
var health: float = MAX_HEALTH
var max_health: float = MAX_HEALTH
var deaths: int = 0
var _knockback_velocity := Vector3.ZERO
var _damage_flash: float = 0.0
var _invulnerability: float = 0.0
var _dead: bool = false
var _death_timer: float = 0.0
var _landed_with := Vector3.ZERO ## the speed he touched down with, running out
var _menu_return_requested: bool = false
var _hud_layer: CanvasLayer
var _damage_overlay: ColorRect
var _damage_vignette: TextureRect
var _health_fill: ColorRect
var _health_label: Label
var _hull_hud: Control
var _hurt_hud: Control
var _edge_all: float = 1.0 ## how much of the last hit goes all round the screen
var _death_root: Control
var _death_label: Label

# Movement/combat feel state.
var _jump_buffer_t: float = 0.0
var _body_lean: Vector2 = Vector2.ZERO
var _body_lean_v: Vector2 = Vector2.ZERO
var _lean_prev_local_vel: Vector3 = Vector3.ZERO
var _lean_prev_yaw: float = 0.0
var _lean_yaw_ready: bool = false
var _coyote_t: float = 0.0
var _land_squash: float = 0.0
var _step_timer: float = 0.0
var _foot_dust: GPUParticles3D
var _land_dust: GPUParticles3D
var _land_ring: MeshInstance3D
var _land_ring_mat: ShaderMaterial
var _jump_burst: GPUParticles3D
var _jump_ring: MeshInstance3D
var _jump_ring_mat: ShaderMaterial
var _jump_ring_t: float = 0.0
var _land_ring_t: float = 0.0
var _muzzle_light: OmniLight3D
var _muzzle_light_t: float = 0.0
var _muzzle: Node3D
var arm_recoil: float = 0.0 ## the right arm, driven back by its own shot
var _body_mats: Array[ShaderMaterial] = []
var _eye_mat: StandardMaterial3D
var _eye_rest: float = 3.6
var _guns: SkeletonModifier3D
var _fall: SkeletonModifier3D
var _hit_way := Vector3.FORWARD ## the last blow, as he stands: where it pushed him
var _sting: float = 0.0 ## just hit: 1, and gone in a fifth of a second
var _sputter: float = 2.0
var _hitmarker_root: Control
var _hitmarker_bars: Array[ColorRect] = []
var _hitmarker_t: float = 0.0
var _last_shot_ratio: float = 0.0
var _hip_reticle: Control
var _lock_reticle: Control

# Hip-fire arm raise blend (walk blendspace y axis "gun": 0 lowered, 1 raised).
var _gun_raise: float = 0.0
var _gun_linger_t: float = 0.0
var _hip_aim_weight: float = 0.0
var _hurt_voice_cd: float = 0.0
var _low_health_spoken: bool = false
var _hip_fire_buffer_t: float = 0.0

# Hold-to-charge shooting state (server-authoritative; HUD/FX read these).
var charge_state: ChargeState = ChargeState.IDLE
var charge_ratio: float = 0.0
var charge_latched: bool = false
var _charge_hold_t: float = 0.0
var _pending_tap_t: float = 0.0
var _pending_charge_t: float = 0.0
var _pending_charge_ratio: float = 0.0
# Hold-to-charge high jump state (server-authoritative; HUD/FX read these).
var jump_charge_state: JumpChargeState = JumpChargeState.IDLE
var jump_charge_ratio: float = 0.0
var jump_charge_latched: bool = false
var _jump_hold_t: float = 0.0
var _jump_charge_dir: Vector3 = Vector3.ZERO
var _jump_flight_t: float = 0.0
var _jump_flight_speed: float = 0.0
var _jump_flame_particles: GPUParticles3D
var _jump_trail_particles: GPUParticles3D
var _jump_flame_light: OmniLight3D
var _jump_brace: float = 0.0
var _air_jump_power: float = 0.0
var _stuck_anchor: Vector3 = Vector3.ZERO
var _stuck_t: float = 0.0
var _stuck_has_anchor: bool = false
var _stuck_overlap_cd: float = 0.0
var _stuck_overlap_t: float = 0.0
var _jump_ring_dur: float = 0.3
var _jump_ring_power: float = 0.0
var _jump_ring_start: float = 0.2
var _land_ring_scale: float = 2.6
var _jump_base_db: float = 0.0
var _land_base_db: float = 0.0
var _jump_charge_hud: Control
var _jump_charge_ring: MeshInstance3D
var _jump_charge_ring_mat: ShaderMaterial
var _jump_charge_particles: GPUParticles3D
var _jump_charge_light: OmniLight3D
var _charge_hud: Control
var nova: Node3D
var gait: SkeletonModifier3D
var glide: Node3D
var left_gun: Node3D
var hit_from := Vector3.INF ## where the next plain hit comes from, if whoever fires it says
var left_mag := Magazine.new()
var right_mag := Magazine.new()
var reload := Reload.new() ## both guns at once, and it takes both arms
var _unfired: float = 9.0 ## since the last shot
var _steam: Array[GunSteam] = []
var _glide_vel := Vector3.ZERO
var _coasts: bool = false ## just off a glide, its speed still running out
var _knock_was := Vector3.ZERO ## the part of his speed that is a blow and not his own
var _boss_health_hud: Control
var _charge_orb: MeshInstance3D
var _charge_orb_mat: StandardMaterial3D
var _charge_ring: MeshInstance3D
var _charge_ring_mat: StandardMaterial3D
var _charge_release_ring: MeshInstance3D
var _charge_release_mat: StandardMaterial3D
var _charge_release_t: float = 0.0
var _charge_release_power: float = 0.0
var _charge_particles: GPUParticles3D
var _charge_light: OmniLight3D

# Ledge/mantle assist state while airborne.
var _mantle_support: StaticBody3D
var _mantle_active: bool = false
var _mantle_t: float = 0.0
var _mantle_duration: float = MANTLE_DURATION
var _mantle_start: Vector3 = Vector3.ZERO
var _mantle_end: Vector3 = Vector3.ZERO

var orientation := Transform3D()
var root_motion := Transform3D()
var motion := Vector2()

@onready var initial_position: Vector3 = transform.origin
var _last_safe_position: Vector3 = Vector3.ZERO
var _last_safe_valid: bool = false

@onready var player_input: PlayerInputSynchronizer = $InputSynchronizer
@onready var animation_tree: AnimationTree = $AnimationTree
@onready var player_model: Node3D = $PlayerModel
@onready var shoot_from: Marker3D = player_model.get_node(^"Robot_Skeleton/Skeleton3D/GunBone/ShootFrom")
@onready var crosshair: TextureRect = $Crosshair
@onready var fire_cooldown: Timer = $FireCooldown

@onready var sound_effects: Node = $SoundEffects
@onready var sound_effect_jump: AudioStreamPlayer = sound_effects.get_node(^"Jump")
@onready var sound_effect_land: AudioStreamPlayer = sound_effects.get_node(^"Land")
@onready var sound_effect_shoot: AudioStreamPlayer = sound_effects.get_node(^"Shoot")
@onready var sound_effect_step: AudioStreamPlayer = sound_effects.get_node_or_null(^"Step")

@export var player_id: int = 1:
	set(value):
		player_id = value
		$InputSynchronizer.set_multiplayer_authority(value)

var _strolls: bool = false
var _stroll_t: float = 0.0
var _stroll_pace: float = 1.0
@export var current_animation := Animations.WALK


func _ready() -> void:
	if player_id == multiplayer.get_unique_id():
		add_to_group(&"local_player")
	# Pre-initialize orientation transform.
	orientation = player_model.global_transform
	orientation.origin = Vector3()
	var skeleton: Skeleton3D = player_model.get_node(^"Robot_Skeleton/Skeleton3D")
	_style_robot(skeleton)
	var body: Node = preload("res://player/android_body.gd").build(skeleton)
	for i in 2:
		var bm := (body as MeshInstance3D).get_surface_override_material(i) as ShaderMaterial
		bm.set_shader_parameter(&"fill", [0.11, 0.30][i])
		_body_mats.append(bm)
	_eye_mat = (body as MeshInstance3D).get_surface_override_material(2) as StandardMaterial3D
	if _eye_mat != null:
		_eye_rest = _eye_mat.emission_energy_multiplier
	if not multiplayer.is_server():
		set_process(false)
	# Fresh player instance always starts alive and at full hull.
	_dead = false
	_death_timer = 0.0
	_menu_return_requested = false
	health = max_health
	_invulnerability = 0.0
	_jump_buffer_t = 0.0
	_coyote_t = 0.0
	_land_squash = 0.0
	_step_timer = 0.08
	_land_ring_t = 0.0
	_muzzle_light_t = 0.0
	_hitmarker_t = 0.0
	_body_lean = Vector2.ZERO
	_lean_prev_local_vel = Vector3.ZERO
	_lean_prev_yaw = 0.0
	_lean_yaw_ready = false
	_gun_raise = 0.0
	_gun_linger_t = 0.0
	_hip_aim_weight = 0.0
	_hurt_voice_cd = 0.0
	_low_health_spoken = false
	_hip_fire_buffer_t = 0.0
	# Fresh player always starts uncharged and unlocked.
	charge_state = ChargeState.IDLE
	charge_ratio = 0.0
	charge_latched = false
	_charge_hold_t = 0.0
	_pending_tap_t = 0.0
	_pending_charge_t = 0.0
	_pending_charge_ratio = 0.0
	_charge_release_t = 0.0
	_charge_release_power = 0.0
	# Fresh player always starts with no high-jump charge in progress.
	jump_charge_state = JumpChargeState.IDLE
	jump_charge_ratio = 0.0
	jump_charge_latched = false
	_jump_hold_t = 0.0
	_jump_charge_dir = Vector3.ZERO
	_jump_flight_t = 0.0
	_jump_flight_speed = 0.0
	_last_safe_position = initial_position
	_last_safe_valid = true
	_stuck_t = 0.0
	_stuck_has_anchor = false
	_jump_brace = 0.0
	_air_jump_power = 0.0
	_jump_ring_dur = 0.3
	_jump_ring_power = 0.0
	_jump_ring_start = 0.2
	_land_ring_scale = 2.6
	_jump_base_db = sound_effect_jump.volume_db if sound_effect_jump != null else 0.0
	_land_base_db = sound_effect_land.volume_db if sound_effect_land != null else 0.0
	gait = preload("res://player/gait.gd").new()
	gait.name = "Gait"
	skeleton.add_child(gait)
	gait.call(&"setup", skeleton)
	gait.connect(&"stepped", _on_foot_down)
	_reel = (load("res://player/reel.gd") as GDScript).new()
	_reel.name = "Reel"
	_reel.active = false
	_reel.call(&"setup", gait)
	skeleton.add_child.call_deferred(_reel) # after everything that moves his arms
	_setup_right_arm_modifier(skeleton)
	_mantle_active = false
	_mantle_t = 0.0
	# Smoother floor traversal across rack tops/seams while preserving walls.
	floor_snap_length = 0.3
	wall_min_slide_angle = 0.0 # straight at a wall he still goes along it
	floor_max_angle = deg_to_rad(52.0)
	if player_input.has_method(&"clear_lock_on"):
		player_input.clear_lock_on()
	if fire_cooldown != null:
		fire_cooldown.wait_time = FIRE_INTERVAL
	if sound_effect_shoot != null:
		sound_effect_shoot.max_polyphony = 4 # one does not cut the last one off
	reload.setup(self)
	_build_health_hud()
	_build_combat_hud()
	_build_hip_reticle()
	_build_lock_on_reticle()
	_build_charge_hud()
	_build_jump_charge_hud()
	_build_boss_health_hud()
	nova = preload("res://player/nova.gd").new()
	nova.name = "Nova"
	add_child(nova)
	nova.setup(self, skeleton, _hud_layer)
	left_gun = preload("res://player/left_gun.gd").new()
	left_gun.name = "LeftGun"
	add_child(left_gun)
	left_gun.call(&"setup", self, skeleton)
	glide = preload("res://player/glide.gd").new()
	glide.name = "Glide"
	add_child(glide)
	glide.call(&"setup", self, skeleton)
	_guns = skeleton.get_node_or_null(^"Guns") as SkeletonModifier3D
	if _guns != null:
		skeleton.move_child(_guns, -1) # after everything that moves his arms
	(load("res://effects_shared/warm_fx.gd") as Script).call(&"draw", self)
	_build_movement_fx()
	_build_charge_fx()
	_build_jump_charge_fx()
	_build_jump_flight_fx()
	_update_health_hud()
	_find_poise()


func _exit_tree() -> void:
	if player_input != null and is_instance_valid(player_input) and player_input.has_method(&"clear_lock_on"):
		player_input.clear_lock_on()


func _physics_process(delta: float) -> void:
	# Damage timers / HUD feedback run on every peer (server + clients).
	_update_damage_overlays(delta)
	_jump_flight_t = maxf(0.0, _jump_flight_t - delta)
	arm_recoil *= exp(-8.5 * delta)
	if _land_squash > 0.0:
		_land_squash = maxf(0.0, _land_squash - delta * 8.0)
	elif _land_squash < 0.0:
		_land_squash = minf(0.0, _land_squash + delta * 9.0)
	# Smooth hip-fire arm raise: quick ~0.15 s rise on firing/trigger, lingers
	# ~0.5 s after release, then eases back down.
	var shooting_now: bool = (player_input.shooting or player_input.charging_right) and right_mag.can() and not reload.on(1)
	if shooting_now:
		_gun_linger_t = GUN_LINGER_TIME
		_hip_fire_buffer_t = 0.16
	else:
		_gun_linger_t = maxf(0.0, _gun_linger_t - delta)
		_hip_fire_buffer_t = maxf(0.0, _hip_fire_buffer_t - delta)
	var gun_target: float = 1.0 if (shooting_now or _gun_linger_t > 0.0) else 0.0
	var gun_rate: float = GUN_RAISE_RATE if gun_target > _gun_raise else GUN_LOWER_RATE
	_gun_raise = lerpf(_gun_raise, gun_target, 1.0 - exp(-gun_rate * delta))
	if absf(_gun_raise - gun_target) < 0.002:
		_gun_raise = gun_target
	# Procedural omnidirectional weight: ramps up quickly while hip-firing
	# (ground or air, any movement direction) and stays engaged while holding
	# F aim so the right arm/gun accurately follows the reticle in all pitch
	# quadrants; eases out smoothly on release.
	var aim_ik_active: bool = bool(player_input.get("aiming")) and not _dead
	var hip_aim_target: float = 1.0 if aim_ik_active else (_gun_raise if not _dead else 0.0)
	var hip_aim_rate: float = 30.0 if hip_aim_target > _hip_aim_weight else 12.0
	_hip_aim_weight = lerpf(_hip_aim_weight, hip_aim_target, 1.0 - exp(-hip_aim_rate * delta))
	if absf(_hip_aim_weight - hip_aim_target) < 0.002:
		_hip_aim_weight = hip_aim_target
	# Keep the walk blendspace value tracking every state (including airborne)
	# so firing mid-jump/pre-landing already has the gun raised with no snap.
	if animation_tree != null:
		animation_tree["parameters/walk/blend_position"] = Vector2(clampf(motion.length(), 0.0, 1.0), clampf(_gun_raise, 0.0, 1.0))
	if multiplayer.is_server():
		apply_input(delta)
	else:
		animate(current_animation, delta)


func _process(delta: float) -> void:
	if _hitmarker_root != null:
		if _hitmarker_t > 0.0:
			_hitmarker_t = maxf(0.0, _hitmarker_t - delta)
			_hitmarker_root.visible = true
			_hitmarker_root.modulate.a = clampf(_hitmarker_t / 0.13, 0.0, 1.0)
			# Snaps in wide and closes.
			var hs: float = 0.85 + 0.75 * pow(_hitmarker_t / 0.22, 3.0)
			_hitmarker_root.scale = Vector2(hs, hs)
		elif _hitmarker_root.visible:
			_hitmarker_root.visible = false
	if _muzzle_light != null and _muzzle_light_t > 0.0:
		_muzzle_light_t = maxf(0.0, _muzzle_light_t - delta * 11.0)
		_muzzle_light.light_energy = _muzzle_light_t * 3.4
		for bm: ShaderMaterial in _body_mats:
			bm.set_shader_parameter(&"flash", _muzzle_light_t * 0.5)
	if _land_ring != null and _land_ring.visible:
		_land_ring_t = maxf(0.0, _land_ring_t - delta)
		var k: float = clampf(1.0 - _land_ring_t / LAND_RING_TIME, 0.0, 1.0)
		_land_ring.scale = Vector3.ONE * _land_ring_scale
		_land_ring_mat.set_shader_parameter(&"ring_pos", 0.15 + 0.8 * (1.0 - pow(1.0 - k, 2.5)))
		_land_ring_mat.set_shader_parameter(&"fade", pow(1.0 - k, 1.5))
		if _land_ring_t <= 0.0:
			_land_ring.visible = false
	if _jump_ring != null and _jump_ring.visible:
		_jump_ring_t = maxf(0.0, _jump_ring_t - delta)
		var jk: float = clampf(1.0 - _jump_ring_t / maxf(_jump_ring_dur, 0.01), 0.0, 1.0)
		_jump_ring.scale = Vector3.ONE * (1.6 + 0.75 * _jump_ring_power)
		_jump_ring_mat.set_shader_parameter(&"ring_pos", _jump_ring_start + 0.75 * jk)
		_jump_ring_mat.set_shader_parameter(&"fade", 1.0 - jk)
		if _jump_ring_t <= 0.0:
			_jump_ring.visible = false
	_show_state(delta)
	_update_charge_fx(delta)
	_update_jump_flight_fx(delta)
	_update_jump_charge_fx(delta)


var _hurt_k: float = 0.5 ## the last blow: 0.5 a knock, 1 a bad one
var _hurt_c := Vector3(1.0, 0.6, 0.14)
var _rim_was := Color(0.35, 0.65, 1.0)
const SHOT_BLUE := Color(0.25, 0.60, 1.0)
const DRY := Color(1.0, 0.36, 0.08)


## He wears it: what is left in each arm along that arm, his health up his spine.
func _show_state(delta: float) -> void:
	_sting = maxf(0.0, _sting - delta * 2.8)
	var part: float = clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	var bad: bool = part < LOW_HEALTH_FRACTION and not _dead
	var back: Color = SHOT_BLUE.lerp(Color(1.0, 0.50, 0.10), smoothstep(0.75, 0.45, part)).lerp(Color(1.0, 0.07, 0.03), smoothstep(0.42, 0.30, part))
	if bad:
		back *= 1.1 # steady: it is there to be read
	back = back.lerp(Bite.color(_hurt_k) * 2.2, _sting)
	for m: ShaderMaterial in _body_mats:
		m.set_shader_parameter(&"load_l", left_mag.part())
		m.set_shader_parameter(&"load_r", right_mag.part())
		m.set_shader_parameter(&"strip_l", DRY if not reload.home[0] else SHOT_BLUE.lerp(Color(1.6, 1.8, 2.0), left_mag.flash))
		m.set_shader_parameter(&"strip_r", DRY if not reload.home[1] else SHOT_BLUE.lerp(Color(1.6, 1.8, 2.0), right_mag.flash))
		m.set_shader_parameter(&"hull", part)
		m.set_shader_parameter(&"strip_hull", back)
		# All of him, in the colour of how much it was. Nothing that missed does this.
		m.set_shader_parameter(&"hit_flash", 0.75 * _sting * _sting)
		m.set_shader_parameter(&"hit_color", _hurt_c)
		m.set_shader_parameter(&"rim_color", _rim_was.lerp(back, smoothstep(0.75, 0.3, part)))
	if _guns != null:
		_guns.kick[0] = float(left_gun.recoil)
		_guns.kick[1] = arm_recoil
		_guns.fill[0] = 1.0 if reload.home[0] and left_mag.can() else 0.05
		_guns.fill[1] = 1.0 if reload.home[1] and right_mag.can() else 0.05
	# Badly hurt, something in him keeps shorting.
	if bad and not player_input.scripted:
		_sputter -= delta
		if _sputter <= 0.0:
			_sputter = randf_range(1.1, 2.6)
			var way := Vector3(randf_range(-1.0, 1.0), 0.5, randf_range(-1.0, 1.0)).normalized()
			Impact.land(get_parent(), global_position + Vector3.UP * randf_range(0.8, 1.35) + way * 0.2, way, 0.0, Color(1.0, 0.55, 0.25), self)


var _state_age: float = 1.0 ## since the pose last changed
const SETTLES: float = 0.21


func animate(anim: int, _delta: float) -> void:
	# Going back before the last change has blended in snaps his arms across. A hop is not worth a pose.
	_state_age += _delta
	if anim != current_animation:
		if _state_age < SETTLES and (anim == Animations.WALK or anim == Animations.JUMP_DOWN):
			anim = current_animation
		else:
			_state_age = 0.0
	current_animation = anim as Animations
	if anim != Animations.WALK:
		_strolls = false
		_state_fade(0.2)

	if anim == Animations.JUMP_UP:
		animation_tree["parameters/state/transition_request"] = "jump_up"

	elif anim == Animations.JUMP_DOWN:
		animation_tree["parameters/state/transition_request"] = "jump_down"

	elif anim == Animations.STRAFE:
		animation_tree["parameters/state/transition_request"] = "strafe"
		# Change aim according to camera rotation.
		animation_tree["parameters/aim/add_amount"] = player_input.get_aim_rotation()
		# The animation's forward/backward axis is reversed.
		animation_tree["parameters/strafe/blend_position"] = Vector2(motion.x, -motion.y)

	elif anim == Animations.WALK:
		# Aim to zero (no aiming while walking).
		animation_tree["parameters/aim/add_amount"] = 0
		# Change state to walk. In a film he has a real walk, not a slow run.
		var stroll: bool = _strolling()
		if stroll != _strolls:
			_strolls = stroll
			_stroll_t = 0.0
			_state_fade(0.45)
		if stroll:
			_stroll_pace = clampf(player_input.motion.length() * STROLL_PER_MOTION, 0.6, 1.3)
			animation_tree["parameters/stroll_speed/scale"] = _stroll_pace
			animation_tree["parameters/state/transition_request"] = "stroll"
			return
		animation_tree["parameters/state/transition_request"] = "walk"
		# Walk blendspace: x = speed (Idle -> running), y = "gun" raise.
		# Firing drives y -> 1 smoothly: idle firing = Idlecombat (0,1),
		# moving firing = running_gun (1,1); lowered back to Idle/running_nogun
		# when not firing after the linger finishes.
		var speed: float = clampf(motion.length(), 0.0, 1.0) * (0.0 if glide != null and glide.on else 1.0)
		animation_tree["parameters/walk/blend_position"] = Vector2(speed, clampf(_gun_raise, 0.0, 1.0))


func _state_fade(secs: float) -> void:
	((animation_tree.tree_root as AnimationNodeBlendTree).get_node(&"state") as AnimationNodeTransition).xfade_time = secs


## Somebody else has the camera and he is in no hurry.
func _strolling() -> bool:
	var m: float = player_input.motion.length()
	if player_input.scripted:
		return player_input.at_ease and m > 0.05 and m < 0.5
	# In your hands as well: half the stick is a walk.
	return m > 0.05 and m < (0.62 if _strolls else 0.52) and _gun_raise < 0.05 and float(left_gun.weight) < 0.05 and not glide.on


var _reel: SkeletonModifier3D
var _reel_t: float = -1.0 ## struck hard, this long ago; until it is over he is not his own
var _reel_v := Vector3.ZERO
var _reel_sparks: int = 0
var _reel_jump: float = 0.0
const HEAVY: float = 24.0 ## a blow of this and up sends him skidding
const REEL_FREE: float = 0.26 ## from here a dodge or a jump gets him out
const REEL_SECS: float = 0.50


const SQUARE_RATE: float = 1.905 ## his sidestep, at the speed of his run
@onready var _strafe_rate: float = animation_tree["parameters/strafe_speed/scale"]


func _squared_up() -> bool:
	return player_input.is_locked_on() and not player_input.scripted and not player_input.aiming


var _backing: bool = false

## Shooting at something behind him or well to the side, not locked on: he turns
## to it and gives ground, and does not run with his chest on backwards.
func _backs_off() -> bool:
	if player_input.scripted or player_input.aiming or not guns_up():
		_backing = false
		return false
	var off: float
	if player_input.motion.length() > 0.1:
		off = absf(atan2(player_input.motion.x, -player_input.motion.y))
	else:
		off = absf(angle_difference(orientation.basis.get_euler().y, player_input.get_camera_base_quaternion().get_euler().y))
	_backing = off > (0.95 if _backing else 1.25)
	return _backing


## Round toward that, `k` of the way, and no faster than a body can be thrown round.
func _turned(to: Quaternion, k: float, delta: float) -> Quaternion:
	var from: Quaternion = orientation.basis.get_rotation_quaternion()
	var far: float = from.angle_to(to)
	return from.slerp(to, minf(k, TURN_MOST * delta / maxf(far, 0.001)))


## Him turned to what he is locked on to. The model faces +Z.
func _to_mark() -> Quaternion:
	var way: Vector3 = (player_input.lock_point - global_position) * Vector3(1, 0, 1)
	if way.length() < 0.4:
		return orientation.basis.get_rotation_quaternion()
	return Basis.looking_at(-way.normalized()).get_rotation_quaternion()


func is_reeling() -> bool:
	return _reel_t >= 0.0


## Hit by something the size of a truck. He keeps his feet: they skid.
func stagger(push: Vector3) -> void:
	if _dead or _menu_return_requested or health <= 0.0:
		return
	_reel_t = 0.0
	_reel_sparks = 0
	_cancel_charge(false)
	_cancel_jump_charge()
	left_gun.call(&"drop")
	_mantle_active = false
	_jump_flight_t = 0.0
	_knockback_velocity = Vector3.ZERO
	_reel_v = (push * Vector3(1, 0, 1)).limit_length(15.0)
	velocity = Vector3(0.0, minf(velocity.y, 0.0), 0.0)
	motion = Vector2.ZERO
	glide.on = false
	var way: Vector3 = orientation.basis.inverse() * _reel_v
	way.y = 0.0
	_reel.call(&"go", way if way.length() > 0.1 else Vector3.FORWARD, 1.0, true)
	for k: StringName in [&"walk", &"run", &"glide", &"tall", &"air"]:
		gait.set(k, 0.0)
	_body_lean = Vector2.ZERO
	_body_lean_v = Vector2.ZERO
	_invulnerability = maxf(_invulnerability, 0.95)
	add_camera_shake_trauma(0.5)


func _while_reeling(delta: float) -> void:
	_reel_t += delta
	_gun_raise = 0.0
	glide.k = move_toward(float(glide.k), 0.0, delta * 8.0)
	charge_latched = player_input.charging_right
	_reel_v *= exp(-(3.0 if _reel_t < 0.12 else 8.5) * delta)
	velocity = Vector3(_reel_v.x, velocity.y - 24.0 * delta, _reel_v.z)
	move_and_slide()
	if is_on_wall():
		_reel_v = _reel_v.slide(get_wall_normal())
	if is_on_floor() and _reel_v.length() > 1.6 and _reel_t > 0.10 + 0.07 * _reel_sparks and _reel_sparks < 4:
		# His feet have found the floor.
		if _reel_sparks == 0:
			sound_effect_land.pitch_scale = 0.8
			sound_effect_land.volume_db = _land_base_db + 4.0
			sound_effect_land.play()
		var way: Vector3 = _reel_v.normalized()
		var side: Vector3 = way.cross(Vector3.UP) * (0.2 if _reel_sparks % 2 == 0 else -0.2)
		Impact.skid(get_parent(), global_position + side + way * 0.3 + Vector3.UP * 0.04, way)
		_reel_sparks += 1
	_apply_model_visual_basis(delta)
	gait.ground = false
	_reel_jump = maxf(0.0, _reel_jump - delta)
	if _reel_t > REEL_SECS or (_reel_t > REEL_FREE and (player_input.step_asked > 0.0 or player_input.jumping or _reel_jump > 0.0)):
		_reel_t = -1.0
		if _reel_jump > 0.0:
			player_input.jumping = true # pressed while he was still being thrown
			_reel_jump = 0.0
		_stuck_t = 0.0
		_stuck_has_anchor = false
	else:
		if player_input.jumping:
			_reel_jump = 0.22
		player_input.jumping = false


func apply_input(delta: float) -> void:
	if _reel_t >= 0.0 and not _dead and not _menu_return_requested:
		_while_reeling(delta)
		return
	if _dead or _menu_return_requested:
		# Dead: freeze control and motion until the main menu takes over.
		motion *= exp(-9.0 * delta)
		_knockback_velocity = Vector3.ZERO
		for k: StringName in [&"walk", &"run", &"glide", &"tall", &"air"]:
			gait.set(k, move_toward(float(gait.get(k)), 0.0, delta * 6.0))
		if _dead and _fall != null and (not is_on_floor() or Vector2(velocity.x, velocity.z).length() > 0.1):
			# Killed in the air, he comes down. Killed running, his legs go and the rest of him keeps on a little.
			var on: Vector3 = Vector3(velocity.x, 0.0, velocity.z) * exp(-6.5 * delta)
			velocity = Vector3(on.x, minf(velocity.y, 0.0) - 24.0 * delta, on.z)
			move_and_slide()
		else:
			velocity = Vector3.ZERO
		player_input.jumping = false
		_mantle_active = false
		_body_lean = Vector2.ZERO
		_lean_prev_local_vel = Vector3.ZERO
		_lean_yaw_ready = false
		if charge_state != ChargeState.IDLE or charge_ratio > 0.0 or _pending_tap_t > 0.0 or _pending_charge_t > 0.0:
			_cancel_charge(false)
		_cancel_jump_charge()
		_jump_brace = 0.0
		_jump_flight_t = 0.0
		_jump_charge_dir = Vector3.ZERO
		_stuck_t = 0.0
		_stuck_has_anchor = false
		if player_model != null:
			var tip := Basis.IDENTITY
			if _fall != null:
				var up: bool = not _fall.done()
				_fall.step(delta, is_on_floor())
				tip = _fall.tip()
				if up and _fall.done():
					# All of it, at once.
					_emit_landing_fx(0.0)
					sound_effect_land.pitch_scale = 0.72
					sound_effect_land.volume_db = _land_base_db + 4.0
					sound_effect_land.play()
					add_camera_shake_trauma(0.35)
				if _eye_mat != null:
					_eye_mat.emission_energy_multiplier = move_toward(_eye_mat.emission_energy_multiplier, 0.0, delta * (1.5 if up else 7.0))
			player_model.global_transform.basis = orientation.basis * tip
			player_model.position.y = move_toward(player_model.position.y, 0.0, delta * 2.0)
			player_input.glide_pull = glide.k
		return
	# Server-authoritative tap-vs-charge shooting runs every tick (walk/strafe/
	# jump/idle, aiming or hip fire, mantling included so charge timing stays
	# consistent).
	_see_to_guns(delta)
	if nova.tick(delta):
		if charge_state != ChargeState.IDLE:
			_cancel_charge(false)
		charge_latched = player_input.charging_right
		left_gun.call(&"drop")
	else:
		_try_shoot(delta)
		left_gun.call(&"tick", delta)
	var gliding: bool = glide.call(&"tick", delta)
	if _mantle_active:
		_update_mantle(delta)
		return
	# Frame-rate independent ground intent smoothing with snappier braking and
	# direction reversal for agile strafing while preserving a little weight.
	var target_input: Vector2 = player_input.motion * (0.55 if nova.busy() else gun_pace())
	var motion_response: float = MOTION_INTERPOLATE_SPEED
	if target_input.length_squared() < 0.01:
		motion_response = MOTION_BRAKE_RESPONSE
	elif motion.length_squared() > 0.001 and motion.dot(target_input) < 0.0:
		motion_response = MOTION_REVERSE_RESPONSE
	motion = motion.lerp(target_input, 1.0 - exp(-motion_response * delta))
	if motion.length_squared() < 0.0004 and target_input.length_squared() < 0.0001:
		motion = Vector2.ZERO

	var camera_basis: Basis = player_input.get_camera_rotation_basis()
	var camera_z: Vector3 = camera_basis.z
	var camera_x: Vector3 = camera_basis.x

	camera_z.y = 0
	camera_z = camera_z.normalized()
	camera_x.y = 0
	camera_x = camera_x.normalized()

	# Remember the direction held while charging a high jump so releasing it
	# launches like a rocket in that direction.
	if jump_charge_state != JumpChargeState.IDLE and player_input.motion.length_squared() > 0.003:
		var held_dir: Vector3 = -(camera_x * player_input.motion.x + camera_z * player_input.motion.y)
		held_dir.y = 0.0
		if held_dir.length_squared() > 0.0001:
			_jump_charge_dir = held_dir.normalized()

	# Jump/in-air logic: tap-vs-hold high jump on the ground, with the existing
	# jump buffering + coyote time kept for presses made in the air.
	var jump_held: bool = _is_jump_held()
	var jump_pressed: bool = bool(player_input.jumping)
	if jump_pressed:
		player_input.jumping = false
	# Latch: after a charge is interrupted (walked off a ledge, death, respawn,
	# mantle...) the held button must be released before a new charge can start.
	if jump_charge_latched and not jump_held:
		jump_charge_latched = false

	airborne_time += delta
	var was_on_floor: bool = is_on_floor()
	if was_on_floor:
		var land_power: float = _air_jump_power
		_air_jump_power = 0.0
		_jump_flight_t = 0.0
		_jump_flight_speed = 0.0
		if airborne_time > 0.5 and _jump_buffer_t <= 0.0 and jump_charge_state == JumpChargeState.IDLE:
			land.rpc(land_power)
		airborne_time = 0
		_coyote_t = COYOTE_TIME
	else:
		_coyote_t = maxf(0.0, _coyote_t - delta)

	var on_air: bool = airborne_time > MIN_AIRBORNE_TIME

	if jump_charge_state != JumpChargeState.IDLE:
		# Ground charge in progress. Never buffer a second jump while charging.
		_jump_buffer_t = 0.0
		if not was_on_floor:
			# Lost the floor mid-hold (walked off a ledge): cancel safely, no
			# auto-launch, and require a fresh press.
			_cancel_jump_charge()
		else:
			match jump_charge_state:
				JumpChargeState.PRESSED:
					if not jump_held:
						# Quick tap: fires the unchanged normal jump on release.
						_finish_jump_charge()
						_launch_jump(0.0)
						on_air = true
					else:
						_jump_hold_t += delta
						if _jump_hold_t >= JUMP_TAP_WINDOW:
							jump_charge_state = JumpChargeState.CHARGING
							jump_charge_ratio = 0.0
							_begin_jump_charge_feedback()
				JumpChargeState.CHARGING:
					if not jump_held:
						var release_ratio: float = clampf(jump_charge_ratio, 0.0, 1.0)
						var release_dir: Vector3 = _jump_charge_dir
						_finish_jump_charge()
						_launch_jump(release_ratio, release_dir)
						on_air = true
					else:
						jump_charge_ratio = minf(1.0, jump_charge_ratio + delta / maxf(JUMP_CHARGE_TIME, 0.01))
						if jump_charge_ratio >= 1.0:
							jump_charge_ratio = 1.0
							jump_charge_state = JumpChargeState.FULL
							_on_jump_charge_full()
				JumpChargeState.FULL:
					# Holding at full keeps the launch ready until release.
					if not jump_held:
						var full_dir: Vector3 = _jump_charge_dir
						_finish_jump_charge()
						_launch_jump(1.0, full_dir)
						on_air = true
	elif jump_pressed and not jump_charge_latched and was_on_floor:
		# Fresh ground press: wait for release to tell a tap from a hold.
		jump_charge_state = JumpChargeState.PRESSED
		_jump_hold_t = 0.0
		jump_charge_ratio = 0.0
		_jump_buffer_t = 0.0
		if not jump_held:
			# Press + release sampled in the same tick: resolve as a tap.
			_finish_jump_charge()
			_launch_jump(0.0)
			on_air = true
	else:
		if jump_pressed:
			# Press in the air: unchanged jump buffer (normal jump on landing
			# or within coyote time); holding in the air never charges.
			_jump_buffer_t = JUMP_BUFFER_TIME
		else:
			_jump_buffer_t = maxf(0.0, _jump_buffer_t - delta)
		if not on_air and _jump_buffer_t > 0.0 and (was_on_floor or _coyote_t > 0.0):
			_jump_buffer_t = 0.0
			_coyote_t = 0.0
			_launch_jump(0.0)
			on_air = true

	# Subtle crouch camera dip while charging (released/decays smoothly).
	if player_input.has_method(&"set_charge_dip"):
		if jump_charge_state == JumpChargeState.CHARGING or jump_charge_state == JumpChargeState.FULL:
			var vis: float = 1.0 if jump_charge_state == JumpChargeState.FULL else clampf(jump_charge_ratio, 0.0, 1.0)
			player_input.set_charge_dip(JUMP_CHARGE_DIP * (0.35 + 0.65 * vis))
		else:
			player_input.set_charge_dip(0.0)

	var squares: bool = _backs_off()
	if gliding and not player_input.aiming:
		var to_way: Vector3 = camera_x * player_input.motion.x + camera_z * player_input.motion.y
		if to_way.length() > 0.05 and not _squared_up():
			orientation.basis = Basis(_turned(Basis.looking_at(to_way).get_rotation_quaternion(), minf(1.0, delta * 9.0), delta))
		animate(Animations.WALK, delta)
		root_motion = Transform3D.IDENTITY
	elif on_air:
		if velocity.y > 0:
			animate(Animations.JUMP_UP, delta)
		else:
			animate(Animations.JUMP_DOWN, delta)
	elif (_squared_up() or squares) and not nova.busy():
		# Locked on: he faces it, whichever way his feet take him, and no slower for it.
		var to: Quaternion = _to_mark() if _squared_up() else player_input.get_camera_base_quaternion()
		orientation.basis = Basis(_turned(to, 1.0 - exp(-14.0 * delta), delta))
		var apart: float = angle_difference(player_input.get_camera_base_quaternion().get_euler().y, to.get_euler().y)
		animate(Animations.STRAFE if _squared_up() or motion.length() > 0.05 else Animations.WALK, delta)
		var legs: Vector2 = motion.rotated(apart)
		animation_tree["parameters/strafe/blend_position"] = Vector2(legs.x, -legs.y)
		animation_tree["parameters/strafe_speed/scale"] = _strafe_rate * SQUARE_RATE
		root_motion = Transform3D(animation_tree.get_root_motion_rotation(), animation_tree.get_root_motion_position())
	elif player_input.aiming or nova.busy():
		# Convert orientation to quaternions for interpolating rotation.
		var q_from: Quaternion = orientation.basis.get_rotation_quaternion()
		var q_to: Quaternion = nova.facing() if nova.busy() else player_input.get_camera_base_quaternion()
		# Interpolate current rotation with desired one.
		orientation.basis = Basis(q_from.slerp(q_to, delta * ROTATION_INTERPOLATE_SPEED))

		# Change state to strafe.
		animate(Animations.STRAFE, delta)

		root_motion = Transform3D(animation_tree.get_root_motion_rotation(), animation_tree.get_root_motion_position())

	else: # Not in air or aiming, idle.
		# Convert orientation to quaternions for interpolating rotation.
		var target: Vector3 = camera_x * motion.x + camera_z * motion.y
		if target.length() > 0.001:
			orientation.basis = Basis(_turned(Basis.looking_at(target).get_rotation_quaternion(), delta * ROTATION_INTERPOLATE_SPEED, delta))

		animate(Animations.WALK, delta)

		root_motion = Transform3D(animation_tree.get_root_motion_rotation(), animation_tree.get_root_motion_position())
		if _strolls:
			# The skeleton is drawn at this size, so this keeps his feet still.
			root_motion.origin *= STROLL_GROUND * float(gait.STRIDE)

	if nova.busy() and (on_air or (gliding and not player_input.aiming)):
		# Off the ground or skating, he still turns to what he is about to throw at.
		orientation.basis = Basis(orientation.basis.get_rotation_quaternion().slerp(nova.facing(), 1.0 - exp(-ROTATION_INTERPOLATE_SPEED * delta)))

	if _squared_up() and not nova.busy() and (on_air or gliding):
		orientation.basis = Basis(orientation.basis.get_rotation_quaternion().slerp(_to_mark(), 1.0 - exp(-12.0 * delta)))
	if current_animation != Animations.STRAFE or not (_squared_up() or squares):
		animation_tree["parameters/strafe_speed/scale"] = _strafe_rate

	# Apply root motion to orientation.
	orientation *= root_motion

	var h_velocity: Vector3 = orientation.origin / delta
	if not on_air:
		# Grounded locomotion is root-motion driven; in the air, horizontal
		# velocity persists across frames so air steering actually accumulates
		# and running jumps preserve momentum.
		velocity.x = h_velocity.x
		velocity.z = h_velocity.z
		# What he came down with goes out through his legs, not all in one tick.
		_landed_with *= exp(-13.0 * delta)
		if not _dead and _landed_with.length() > h_velocity.length() + 0.3:
			velocity.x = _landed_with.x
			velocity.z = _landed_with.z
		else:
			_landed_with = Vector3.ZERO
	elif _knockback_velocity != Vector3.ZERO:
		# His speed carries over in the air. The blow is added fresh every tick, so last tick's comes off.
		velocity.x -= _knock_was.x
		velocity.z -= _knock_was.z
	# Gentle air steering so jump arcs stay responsive without changing ground feel.
	if on_air and not _dead and player_input.motion.length_squared() > 0.003:
		# Ground WALK movement uses -target via root motion, so match that sign
		# here to keep forward air steering aligned with ground movement.
		var air_target: Vector3 = -(camera_x * player_input.motion.x + camera_z * player_input.motion.y)
		air_target.y = 0.0
		if air_target.length_squared() > 0.0001:
			if air_target.length() > 1.0:
				air_target = air_target.normalized()
			var air_speed: float = AIR_CONTROL_SPEED * gun_pace()
			var air_resp: float = AIR_CONTROL_RESPONSE
			if _jump_flight_t > 0.0:
				# Rocket flight keeps most of its launch momentum while still
				# allowing gentle mid-air steering in the held direction.
				var cur_h: float = Vector2(velocity.x, velocity.z).length()
				air_speed = maxf(AIR_CONTROL_SPEED, minf(cur_h, JUMP_CHARGE_FLIGHT_SPEED))
				air_resp *= 0.55
			var desired_air: Vector3 = air_target * air_speed
			var air_blend: float = 1.0 - exp(-air_resp * delta)
			velocity.x = lerpf(velocity.x, desired_air.x, air_blend)
			velocity.z = lerpf(velocity.z, desired_air.z, air_blend)
	if gliding:
		_coasts = true
		var way: Vector3 = -(camera_x * player_input.motion.x + camera_z * player_input.motion.y)
		_glide_vel = _glide_vel.lerp(way.limit_length(1.0) * float(glide.SPEED), 1.0 - exp(-5.5 * delta))
		velocity.x = _glide_vel.x
		velocity.z = _glide_vel.z
		if on_air:
			velocity.y = maxf(velocity.y, -float(glide.SINK))
	else:
		# Off it, the speed runs out through his feet and not all at once.
		var own := Vector3(velocity.x, 0.0, velocity.z)
		if _coasts and not on_air and _glide_vel.length() > own.length() + 0.4 and player_input.motion.length() > 0.2:
			_glide_vel = _glide_vel.lerp(own, 1.0 - exp(-6.0 * delta))
			velocity.x = _glide_vel.x
			velocity.z = _glide_vel.z
		else:
			_glide_vel = own
			_coasts = _coasts and on_air
	var quick: Vector3 = glide.call(&"step", delta, camera_x * -player_input.motion.x + camera_z * -player_input.motion.y)
	if quick != Vector3.ZERO:
		_coasts = true
		_glide_vel = quick
		velocity = Vector3(quick.x, maxf(velocity.y, 0.0), quick.z)
	if on_air:
		_landed_with = Vector3(velocity.x, 0.0, velocity.z).limit_length(8.0)
	# External knockback from blasts decays smoothly and never touches input.
	velocity.x += _knockback_velocity.x
	velocity.z += _knockback_velocity.z
	_knock_was = _knockback_velocity
	_knockback_velocity *= exp(-KNOCKBACK_DAMPING * delta)
	if _knockback_velocity.length_squared() < 0.0009:
		_knockback_velocity = Vector3.ZERO
	var g_mult: float = RISE_GRAVITY_MULT if velocity.y > 0.0 else FALL_GRAVITY_MULT
	velocity += get_gravity() * g_mult * delta
	set_velocity(velocity)
	set_up_direction(Vector3.UP)
	var meant := Vector3(velocity.x, 0.0, velocity.z)
	var stood: bool = is_on_floor() and not on_air and not _dead
	if stood:
		_step_over(meant, delta)
	var began: Vector3 = global_position
	move_and_slide()
	if stood:
		_get_round(meant, began, delta, camera_x, camera_z)
	if is_on_wall() and _knockback_velocity.dot(get_wall_normal()) < 0.0:
		# Thrown against something: it ends there.
		_knockback_velocity = _knockback_velocity.slide(get_wall_normal())
		_knock_was = _knock_was.slide(get_wall_normal())

	# Bonking a ceiling should drop cleanly instead of slowly grinding past it.
	if is_on_ceiling() and velocity.y > 0.0:
		velocity.y = 0.0

	# Remember the last real grounded spot (after move_and_slide so floor state
	# is fresh) for fall-out respawns in either world.
	if is_on_floor() and not _dead and global_position.y > -20.0:
		_last_safe_position = global_position
		_last_safe_valid = true

	_update_stuck_safety(delta)

	orientation.origin = Vector3() # Clear accumulated root motion displacement (was applied to speed).
	orientation = orientation.orthonormalized() # Orthonormalize orientation.

	_apply_model_visual_basis(delta)

	# Footstep dust + step audio while moving on the ground.
	if is_on_floor() and not on_air and not _dead and not gliding:
		var planar_speed: float = Vector2(velocity.x - _knockback_velocity.x, velocity.z - _knockback_velocity.z).length()
		if _strolls:
			# Heel down twice a cycle, starting just after the first frame.
			var was: float = _stroll_t
			_stroll_t += delta * _stroll_pace / STROLL_CYCLE
			if int(was * 2.0 + 0.9) != int(_stroll_t * 2.0 + 0.9):
				_emit_footstep(planar_speed)
	_step_timer = maxf(0.0, _step_timer - delta)

	# Airborne ledge/mantle assist when pressing toward a reachable static top.
	if not _mantle_active and not _dead and not is_on_floor():
		_try_start_mantle(camera_x, camera_z)

	# If we're below -40, respawn (teleport to the initial position).
	if transform.origin.y < -40.0:
		# Falling out of the map resets any charge (latches if still held).
		_cancel_charge(false)
		_cancel_jump_charge()
		player_input.jumping = false
		_air_jump_power = 0.0
		_jump_buffer_t = 0.0
		_jump_flight_t = 0.0
		_jump_flight_speed = 0.0
		_jump_charge_dir = Vector3.ZERO
		_stuck_t = 0.0
		_stuck_has_anchor = false
		transform.origin = _last_safe_position if _last_safe_valid else initial_position
		velocity = Vector3.ZERO
		_knockback_velocity = Vector3.ZERO
		motion = Vector2.ZERO
		_mantle_active = false
		_body_lean = Vector2.ZERO
		_lean_prev_local_vel = Vector3.ZERO
		_lean_yaw_ready = false
		health = max_health
		_invulnerability = maxf(_invulnerability, 0.6)
		_hurt_voice_cd = 0.0
		_low_health_spoken = false
		_update_health_hud()


## Applies subtle agile body lean (pitch on accel/brake, roll into strafing)
## plus landing squash-stretch to the visual model basis. Frame-rate independent.
func _apply_model_visual_basis(delta: float) -> void:
	if player_model == null:
		return
	var local_vel: Vector3 = orientation.basis.inverse() * Vector3(velocity.x, 0.0, velocity.z)
	if delta > 0.0001 and not _dead and not _menu_return_requested:
		var local_accel: Vector3 = (local_vel - _lean_prev_local_vel) / delta
		_lean_prev_local_vel = local_vel
		var curr_yaw: float = orientation.basis.get_euler().y
		var yaw_rate: float = 0.0
		if not _lean_yaw_ready:
			_lean_yaw_ready = true
		else:
			yaw_rate = angle_difference(_lean_prev_yaw, curr_yaw) / delta
		_lean_prev_yaw = curr_yaw
		# Leaning only means something with a foot on the ground.
		var footing: float = 1.0 if is_on_floor() else 0.35
		var target_roll: float = clampf(yaw_rate * 0.034 - local_vel.x * 0.018, -BODY_LEAN_ROLL_MAX, BODY_LEAN_ROLL_MAX)
		var target_lean := Vector2(
			clampf(local_accel.z * 0.0105, -BODY_LEAN_PITCH_MAX, BODY_LEAN_PITCH_MAX) * footing,
			target_roll * footing)
		_body_lean_v += ((target_lean - _body_lean) * BODY_LEAN_PULL - _body_lean_v * BODY_LEAN_DRAG) * minf(delta, 0.033)
		_body_lean += _body_lean_v * minf(delta, 0.033)
		_body_lean.x = clampf(_body_lean.x, -BODY_LEAN_PITCH_MAX, BODY_LEAN_PITCH_MAX)
		_body_lean.y = clampf(_body_lean.y, -BODY_LEAN_ROLL_MAX, BODY_LEAN_ROLL_MAX)
	# Ground crouch/brace while charging a high jump (eases out on release).
	var brace_target: float = 0.0
	if not _dead and not _menu_return_requested:
		if jump_charge_state == JumpChargeState.CHARGING or jump_charge_state == JumpChargeState.FULL:
			brace_target = 1.0 if jump_charge_state == JumpChargeState.FULL else 0.35 + 0.65 * clampf(jump_charge_ratio, 0.0, 1.0)
	if delta > 0.0001:
		_jump_brace = lerpf(_jump_brace, brace_target, 1.0 - exp(-15.0 * delta))
		if absf(_jump_brace - brace_target) < 0.002:
			_jump_brace = brace_target
	var visual_basis: Basis = orientation.basis * Basis(Vector3.RIGHT, _body_lean.x) * Basis(Vector3.BACK, _body_lean.y)
	# Off the ground he stretches a hair; landing goes through his knees (gait).
	if _land_squash < -0.002:
		var sq: float = clampf(_land_squash, -0.6, 0.0)
		visual_basis = visual_basis * Basis.from_scale(Vector3(1.0 + 0.03 * sq, 1.0 - 0.045 * sq, 1.0 + 0.03 * sq))
	player_model.global_transform.basis = visual_basis
	if delta > 0.0001 and gait != null:
		var walking: bool = current_animation == Animations.WALK and is_on_floor()
		var pace: float = Vector2(velocity.x, velocity.z).length()
		var shot: float = maxf(_gun_raise, float(left_gun.weight))
		var busy: float = 1.0 - maxf(clampf(_gun_raise, 0.0, 1.0), nova.weight)
		gait.ground = is_on_floor() and airborne_time < MIN_AIRBORNE_TIME and not _mantle_active and not _dead and float(glide.k) < 0.05
		gait.still = motion.length() < 0.05 and pace < 0.25
		gait.own += Vector3(velocity.x, 0.0, velocity.z) * delta
		gait.sink_to = 0.13 * _jump_brace
		gait.walk = move_toward(gait.walk, smoothstep(0.3, 1.0, pace) if walking and _strolls else 0.0, delta * 3.5)
		gait.run = move_toward(gait.run, smoothstep(1.2, 3.6, pace) if walking and not _strolls and not glide.on else 0.0, delta * 4.0)
		gait.tall = move_toward(gait.tall, 1.0 if is_on_floor() and not _dead and (current_animation == Animations.STRAFE or (walking and pace < 1.2 and shot > 0.3)) else 0.0, delta * 5.0)
		if gait.tall < 1.0 and walking and shot > 0.3:
			gait.tall = minf(1.0, gait.tall + delta * 14.0) # the arm comes up that fast, and the clip ducks with it
		gait.glide = glide.k
		if pace > 1.0:
			gait.glide_way = gait.glide_way.lerp(local_vel.normalized(), 1.0 - exp(-16.0 * delta))
		var up: bool = not is_on_floor() and (current_animation == Animations.JUMP_UP or current_animation == Animations.JUMP_DOWN) and not _dead
		gait.air = move_toward(gait.air, 1.0 if up else 0.0, delta * 5.0)
		gait.fall = lerpf(gait.fall, smoothstep(5.0, -7.0, velocity.y), 1.0 - exp(-10.0 * delta))
		gait.arms = busy
		gait.bank = lerpf(gait.bank, clampf(_body_lean.y * 5.0, -0.5, 0.5), 1.0 - exp(-6.0 * delta))
		player_model.position.y = (float(glide.RISE) + 0.025 * sin(Time.get_ticks_msec() * 0.0042)) * float(glide.k)
		player_input.glide_pull = glide.k


## Server-authoritative tap-vs-charge firing; works aimed or hip-firing
## (walk/strafe/idle/jump). A quick TAP (released within TAP_WINDOW) fires the
## normal weak 1-hit shot on release. HOLDING past TAP_WINDOW starts charging;
## releasing fires a powerful shot scaled by the built-up charge (CHARGE_MIN_HITS
## up to CHARGE_MAX_HITS at full). Holding at full keeps the shot ready until
## release. Taking real damage cancels the charge and latches the button.
func _try_shoot(delta: float = 1.0 / 60.0) -> void:
	if player_input == null:
		return
	var held: bool = player_input.charging_right
	# Latch: after damage cancels a held charge, require a release + fresh press.
	if charge_latched and not held:
		charge_latched = false
	match charge_state:
		ChargeState.IDLE:
			if held and not charge_latched and not _dead and not _menu_return_requested and right_mag.can() and not reload.on(1):
				charge_state = ChargeState.PRESSED
				_charge_hold_t = 0.0
				charge_ratio = 0.0
				# A fresh press supersedes any buffered follow-up shot.
				_pending_tap_t = 0.0
				_pending_charge_t = 0.0
				_pending_charge_ratio = 0.0
		ChargeState.PRESSED:
			if not held:
				# Quick tap: weak shot fires on release (buffered until the
				# normal cooldown / hip-arm raise allow it).
				charge_state = ChargeState.IDLE
				_charge_hold_t = 0.0
				charge_ratio = 0.0
				_queue_tap_shot()
			else:
				_charge_hold_t += delta
				if _charge_hold_t >= TAP_WINDOW:
					charge_state = ChargeState.CHARGING
					charge_ratio = 0.0
					_begin_charge_feedback()
		ChargeState.CHARGING:
			if not held:
				_release_charged_shot()
			else:
				charge_ratio = minf(1.0, charge_ratio + delta / maxf(CHARGE_TIME, 0.01))
				if charge_ratio >= 1.0:
					charge_ratio = 1.0
					charge_state = ChargeState.FULL
					_on_charge_reached_full()
		ChargeState.FULL:
			if not held:
				_release_charged_shot()
	# The other trigger just keeps going, unless the arm is busy with the big one.
	# A press that comes while the last one is still going out is kept for the next.
	if player_input.shoot_asked > 0.0 and charge_state == ChargeState.IDLE and _pending_charge_t <= 0.0 and not _dead and not _menu_return_requested:
		player_input.shoot_asked = 0.0
		_queue_tap_shot()
	if player_input.shooting and charge_state == ChargeState.IDLE and _pending_charge_t <= 0.0 and fire_cooldown.time_left <= 0.0 and not _dead and not _menu_return_requested:
		_queue_tap_shot()
	# Resolve buffered releases as soon as cooldown / arm readiness allow.
	if _pending_tap_t > 0.0:
		_pending_tap_t = maxf(0.0, _pending_tap_t - delta)
		if charge_state == ChargeState.IDLE and fire_cooldown.time_left <= 0.0 and _can_fire_now():
			_pending_tap_t = 0.0
			_fire_shot(false, 0.0)
			_take(right_mag, 1)
	if _pending_charge_t > 0.0:
		_pending_charge_t = maxf(0.0, _pending_charge_t - delta)
		if charge_state == ChargeState.IDLE and not charge_latched and fire_cooldown.time_left <= 0.0 and _can_fire_now():
			var queued_ratio: float = clampf(_pending_charge_ratio, 0.0, 1.0)
			_pending_charge_t = 0.0
			_pending_charge_ratio = 0.0
			_fire_shot(true, queued_ratio)
			_take(right_mag, CHARGE_COSTS)


## Public charge-state helpers (HUD / tests / debugging).
func is_charging() -> bool:
	return charge_state == ChargeState.CHARGING or charge_state == ChargeState.FULL


func is_charge_full() -> bool:
	return charge_state == ChargeState.FULL


## Hit count for a charged release at `ratio` in 0..1 (tap = 1 hit, charged
## releases are clamped to CHARGE_MIN_HITS..CHARGE_MAX_HITS).
func get_charged_hits(ratio: float) -> int:
	var r: float = clampf(ratio, 0.0, 1.0)
	var span: float = float(CHARGE_MAX_HITS - CHARGE_MIN_HITS)
	return clampi(CHARGE_MIN_HITS + int(round(r * span)), CHARGE_MIN_HITS, CHARGE_MAX_HITS)


func _can_fire_now() -> bool:
	if _dead or _menu_return_requested:
		return false
	if player_input.aiming:
		return true
	# Never let a hip-fire round leave from a lowered arm: wait the brief
	# (~0.05 s) moment for the shooting arm to raise into its gun pose, and
	# while airborne for the skeletal arm modifier to blend in as well.
	return _is_hip_arm_ready()


func _queue_tap_shot() -> void:
	if not right_mag.can() or reload.on(1):
		return
	# Keep the shooting arm raised/lingering while the buffered tap resolves.
	_gun_linger_t = maxf(_gun_linger_t, GUN_LINGER_TIME)
	_hip_fire_buffer_t = maxf(_hip_fire_buffer_t, 0.16)
	_pending_tap_t = TAP_BUFFER_TIME


func _take(m: Magazine, n: int) -> void:
	_unfired = 0.0
	if m.use(n):
		_play_sfx(&"guns_open", -9.0, 1.5) # the slide stays back


## Who loads, and when. Dry, it starts by itself. If the other gun still has
## something in it and is being fired, that one is let finish first.
func _see_to_guns(delta: float) -> void:
	left_mag.tick(delta)
	right_mag.tick(delta)
	_unfired += delta
	var pad: PlayerInputSynchronizer = player_input
	if pad.scripted:
		reload.stop()
		left_mag.fill()
		right_mag.fill()
		return
	if nova.busy() or glide.stepping():
		reload.stop()
	else:
		var right_free: bool = charge_state == ChargeState.IDLE and _pending_charge_t <= 0.0
		if pad.reload_asked > 0.0:
			pad.reload_asked = 0.0
			if right_free and not left_gun.charging:
				reload.ask()
		# Each of them, the moment it is dry. With nobody about he tops them up himself.
		var idle: bool = _unfired > 3.0 and (Difficulty.easy or not pad.is_locked_on())
		if not left_mag.can() or idle and not left_gun.charging:
			reload.begin(0)
		if right_free and (not right_mag.can() or idle):
			reload.begin(1)
	reload.tick(delta)
	if reload.on(1):
		_gun_linger_t = 0.0
		_pending_tap_t = 0.0


## Guns up, he fights at a jog. Loading, not even that.
func gun_pace() -> float:
	if reload.both():
		return Difficulty.pick(0.72, 0.58, 0.58)
	return Difficulty.pick(0.80, 0.62, 0.60) if guns_up() else 1.0


func guns_up() -> bool:
	return _gun_linger_t > 0.12 or charge_state != ChargeState.IDLE or left_gun.busy()


## 1 as he should, less when he is still flying along off a glide: it goes wide and it does not bite.
func steady() -> float:
	return 1.0 if Vector2(velocity.x - _knockback_velocity.x, velocity.z - _knockback_velocity.z).length() < TOO_FAST else 0.45


func _steam_of(i: int) -> GunSteam:
	if _steam.is_empty():
		for b: String in ["hand.L", "hand.R"]:
			var g := GunSteam.new()
			g.bone_name = b
			(right_arm_skeleton()).add_child(g)
			_steam.append(g)
	return _steam[i]


func right_arm_skeleton() -> Skeleton3D:
	return gait.get_skeleton()


## Thrown open: what was in it comes out, and the heat with it. `i` 0 left, 1 right.
func gun_open(i: int) -> void:
	_steam_of(i).throw_open(self)
	gait.jolt_v += Vector3(0.45, 0.8 * (1.0 if i == 1 else -1.0), 0.0)


const LOADS: AudioStream = preload("res://audio/sfx/gun_load.wav")
var _load_voice: Array[AudioStreamPlayer] = []

## All of it is one sound: it lets go, it winds up, and it goes home on the beat.
func gun_unlatch(i: int, secs: float) -> void:
	if _load_voice.is_empty():
		for j in 2:
			var p := AudioStreamPlayer.new()
			p.bus = &"SFX"
			add_child(p)
			_load_voice.append(p)
	var v: AudioStreamPlayer = _load_voice[i]
	v.stream = LOADS
	v.volume_db = -3.0
	v.pitch_scale = 1.7 / secs
	v.play()


func gun_hush(i: int) -> void:
	if i < _load_voice.size():
		_load_voice[i].stop()


## Driven home.
func gun_home(i: int) -> void:
	gait.jolt_v += Vector3(-0.9, 1.6 * (1.0 if i == 1 else -1.0), 0.0)
	gait.give(0.35)
	_steam_of(i).knock()
	player_input.camera_camera.call(&"kick", 0.006)


func _begin_charge_feedback() -> void:
	# Prefer the newer &"charge" hook if GameAudio exposes it, else laser_charge.
	if not _play_sfx(&"charge", -10.0, 1.0):
		_play_sfx(&"laser_charge", -9.0, 1.0)


func _on_charge_reached_full() -> void:
	# Subtle ready tick when the meter tops out (holding keeps it stabilized).
	_play_sfx(&"hitmarker", -11.0, 0.72)


func _release_charged_shot() -> void:
	var ratio: float = clampf(charge_ratio, 0.0, 1.0)
	charge_state = ChargeState.IDLE
	_charge_hold_t = 0.0
	charge_ratio = 0.0
	_pending_tap_t = 0.0
	# Buffer the release briefly so a still-running normal fire cooldown or the
	# hip-arm raise never swallows a charged shot; it fires the moment it's ready.
	_pending_charge_ratio = ratio
	_pending_charge_t = CHARGE_RELEASE_BUFFER


## Fires one player bullet. `charged` scales it via charge_hits/charge_ratio/
## heavy; a tap (charged = false) is the existing 1-hit weak shot.
func _fire_shot(charged: bool, ratio: float) -> void:
	if fire_cooldown.time_left > 0.0 or not _can_fire_now():
		return
	var hip_fire: bool = not player_input.aiming
	var shoot_origin: Vector3 = shoot_from.global_transform.origin
	var shoot_dir: Vector3 = player_input.shoot_target - shoot_origin
	if shoot_dir.length_squared() < 0.0001:
		if player_input.camera_camera != null:
			shoot_dir = -player_input.camera_camera.global_transform.basis.z
		else:
			shoot_dir = -player_model.global_transform.basis.z
	shoot_dir = shoot_dir.normalized()
	# Lock-on shots converge on the locked point (no hip-fire cone offset).
	var locked_precision: bool = player_input.has_method(&"is_locked_on") and bool(player_input.call(&"is_locked_on"))
	var hold: float = steady()
	if hold < 1.0:
		shoot_dir = _apply_hip_fire_spread(shoot_dir, 5.0)
	elif hip_fire and not locked_precision:
		# Charged shots tighten the hip cone toward the reticle.
		shoot_dir = _apply_hip_fire_spread(shoot_dir, 1.0 - 0.8 * clampf(ratio, 0.0, 1.0) if charged else 1.0)
	var hits: int = get_charged_hits(ratio) if charged else 1
	var rel_ratio: float = clampf(ratio, 0.0, 1.0) if charged else 0.0
	var bullet: CharacterBody3D = BulletScene.instantiate()
	bullet.set("shooter", self)
	bullet.set("player_owned", true)
	bullet.set("held", hold)
	if charged:
		bullet.set("charge_hits", hits)
		bullet.set("charge_ratio", rel_ratio)
		bullet.set("heavy", hits >= 4)
	get_parent().add_child(bullet, true)
	bullet.global_transform.origin = shoot_origin
	# If we don't rotate the bullets there is no useful way to control the particles ..
	bullet.look_at(shoot_origin + shoot_dir)
	bullet.add_collision_exception_with(self)
	_hip_fire_buffer_t = 0.0
	shoot.rpc(hip_fire, rel_ratio, charged, hits)


## Immediately wipes any in-progress press/charge/held charged shot/buffered
## release without firing. Called on real damage (latches the button until it
## is released so it can't auto-recharge), death, fall respawn and menu return.
func _cancel_charge(feedback: bool = false) -> void:
	var held: bool = player_input != null and player_input.charging_right
	var was_charging: bool = charge_state == ChargeState.CHARGING or charge_state == ChargeState.FULL
	var shown_ratio: float = charge_ratio if was_charging else 0.0
	charge_latched = held
	charge_state = ChargeState.IDLE
	charge_ratio = 0.0
	_charge_hold_t = 0.0
	_pending_tap_t = 0.0
	_pending_charge_t = 0.0
	_pending_charge_ratio = 0.0
	_stop_charge_fx()
	if feedback and was_charging and not _dead:
		if _charge_hud != null and _charge_hud.has_method(&"on_charge_canceled"):
			_charge_hud.call(&"on_charge_canceled", shown_ratio)
		if not _play_sfx(&"laser_hit", -10.0, 1.35):
			_play_sfx(&"hit", -9.0, 1.3)


func _is_hip_arm_ready() -> bool:
	return _gun_raise >= 0.985 and _hip_aim_weight >= 0.97 # all the way up, or it does not come out of the barrel


func get_hip_aim_weight() -> float:
	return _hip_aim_weight * (1.0 - nova.weight)


func get_left_aim_weight() -> float:
	return float(left_gun.weight) * (1.0 - nova.weight) if left_gun != null else 0.0


func get_hip_aim_target() -> Vector3:
	if player_input != null and is_instance_valid(player_input):
		var t_val: Variant = player_input.get("shoot_target")
		if t_val is Vector3:
			var t_vec: Vector3 = t_val as Vector3
			if t_vec.length_squared() > 0.01:
				return t_vec
		var cam_val: Variant = player_input.get("camera_camera")
		if cam_val is Camera3D and (cam_val as Camera3D).is_inside_tree():
			var cam: Camera3D = cam_val as Camera3D
			return cam.global_position - cam.global_transform.basis.z * 100.0
	if player_model != null:
		return global_position - player_model.global_transform.basis.z * 100.0
	return global_position + Vector3(0.0, 1.2, -100.0)


func _apply_hip_fire_spread(dir: Vector3, spread_scale: float = 1.0) -> Vector3:
	var cone: float = HIP_FIRE_SPREAD * clampf(spread_scale, 0.0, 6.0)
	if cone <= 0.0:
		return dir
	var up_axis := Vector3.UP
	if absf(dir.dot(up_axis)) > 0.98:
		up_axis = Vector3.RIGHT
	var right := dir.cross(up_axis).normalized()
	var up := right.cross(dir).normalized()
	var angle: float = randf() * TAU
	var radius: float = sqrt(randf()) * tan(cone)
	return (dir + right * (cos(angle) * radius) + up * (sin(angle) * radius)).normalized()


## Take-off FX/sound. `power` 0..1 is the high-jump charge ratio (0 = the
## original normal jump; optional so existing jump.rpc() callers stay valid).
@rpc("call_local")
func jump(power: float = 0.0) -> void:
	var p: float = clampf(power, 0.0, 1.0)
	animate(Animations.JUMP_UP, 0.0)
	_land_squash = -0.5 - 0.22 * p
	_emit_footstep(2.5 + 2.2 * p, true)
	if _jump_burst != null:
		_jump_burst.global_position = global_position + Vector3(0.0, 0.25, 0.0)
		_jump_burst.speed_scale = 1.0 + 0.35 * p
		_jump_burst.restart()
		_jump_burst.emitting = true
	if _jump_ring != null:
		_jump_ring.global_position = global_position + Vector3(0.0, 0.06, 0.0)
		_jump_ring.visible = true
		_jump_ring_dur = 0.3 + 0.12 * p
		_jump_ring_t = _jump_ring_dur
		_jump_ring_power = p
		_jump_ring_start = 0.2 - 0.08 * p
	if _jump_ring_mat != null:
		_jump_ring_mat.set_shader_parameter(&"color", Color(0.24, 0.56, 1.0).lerp(Color(0.55, 0.82, 1.0), p))
		_jump_ring_mat.set_shader_parameter(&"intensity", 1.1 + 0.7 * p)
		_jump_ring_mat.set_shader_parameter(&"ring_width", 0.05)
	sound_effect_jump.pitch_scale = randf_range(0.96, 1.05) - 0.22 * p
	sound_effect_jump.volume_db = _jump_base_db + 1.5 * p
	sound_effect_jump.play()
	if p > 0.02:
		# Charged high jump ignites the foot thrusters and flies under power.
		_jump_flight_t = maxf(_jump_flight_t, 1.15 + 0.75 * p)
		if _jump_flame_particles != null:
			_jump_flame_particles.restart()
			_jump_flame_particles.emitting = true
		if _jump_trail_particles != null:
			_jump_trail_particles.restart()
			_jump_trail_particles.emitting = true
	if p > 0.12:
		# Heavier, sweeping booster whoosh layered over the regular jump SFX.
		_play_sfx(&"whoosh", -9.0 + 4.0 * p, lerpf(0.92, 0.7, p))
		if p > 0.85:
			_play_sfx(&"laser_fire", -14.0, 0.56)
	if p > 0.05 and player_input != null and player_input.camera_camera != null:
		player_input.camera_camera.add_trauma(0.22 * p)


## Landing FX/sound. `power` 0..1 scales the impact from the last launch
## (0 = the original normal landing; optional so land.rpc() stays valid).
@rpc("call_local")
func land(power: float = 0.0) -> void:
	var p: float = clampf(power, 0.0, 1.0)
	animate(Animations.JUMP_DOWN, 0.0)
	_land_squash = 0.0
	gait.give(2.6 + 0.8 * p)
	if player_input.has_method(&"add_landing_dip"):
		player_input.add_landing_dip(0.16 + 0.14 * p)
	_emit_landing_fx(p)
	sound_effect_land.pitch_scale = randf_range(0.92, 1.06) - 0.15 * p
	sound_effect_land.volume_db = _land_base_db + 2.5 * p
	sound_effect_land.play()
	if p > 0.2:
		_play_sfx(&"whoosh", -12.0 + 4.0 * p, lerpf(0.9, 0.68, p))
		if p > 0.45 and player_input != null and player_input.camera_camera != null:
			player_input.camera_camera.add_trauma(0.18 * p)


@rpc("call_local")
func shoot(hip_fire: bool = false, charge_ratio: float = 0.0, charged: bool = false, charge_hits: int = 1) -> void:
	_gun_linger_t = GUN_LINGER_TIME
	var ratio: float = clampf(charge_ratio, 0.0, 1.0) if charged else 0.0
	var heavy: bool = charged and charge_hits >= 4
	_last_shot_ratio = ratio
	player_input.camera_camera.call(&"kick", 0.012 + 0.030 * ratio if charged else 0.005)
	_stop_charge_fx()
	if _muzzle != null:
		_muzzle.call(&"fire", ratio)
	arm_recoil = 1.0 + 0.35 * ratio if charged else 0.6
	kick_body(1.0, ratio)
	fire_cooldown.start(FIRE_INTERVAL)
	left_gun.hold_off(FIRE_APART)
	_steam_of(1).puff(ratio)
	_muzzle_light_t = 0.85 + 0.65 * ratio
	if _muzzle_light != null:
		_muzzle_light.light_color = Color(0.42, 0.76, 1.0).lerp(Color(0.70, 0.88, 1.0), ratio)
		_muzzle_light.omni_range = 8.0 + 2.5 * ratio
	if player_input.has_method(&"add_fov_kick"):
		if not charged:
			player_input.add_fov_kick(-0.8) # they come too quickly for more
		elif hip_fire:
			player_input.add_fov_kick(-2.9 - 1.6 * ratio)
		else:
			player_input.add_fov_kick(-2.2 - 1.5 * ratio)
	if sound_effect_shoot != null:
		if charged:
			sound_effect_shoot.pitch_scale = lerpf(0.86, 0.62, ratio)
			sound_effect_shoot.volume_db = 2.0 * ratio
		else:
			sound_effect_shoot.pitch_scale = randf_range(0.80, 0.85)
			sound_effect_shoot.volume_db = -3.0
		sound_effect_shoot.play()
	if charged:
		_play_sfx(&"player_shoot", -3.5 + 2.0 * ratio, lerpf(0.9, 0.66, ratio))
		if heavy:
			_play_sfx(&"laser_fire", -12.0 + 5.0 * ratio, lerpf(0.95, 0.8, ratio))
		add_camera_shake_trauma(0.22 + 0.34 * ratio)
	else:
		_play_sfx(&"player_shoot", -3.5, randf_range(0.78, 0.85))
		_play_sfx(&"guns_home", -16.0, 0.8) # the action, under it
		add_camera_shake_trauma(0.04)
	if _hip_reticle != null and _hip_reticle.has_method(&"pulse"):
		var pulse_amt: float = (1.0 if hip_fire else 0.5) + (0.45 * ratio if charged else 0.0)
		_hip_reticle.call(&"pulse", pulse_amt)
	if charged:
		_trigger_charge_release_flash(ratio, heavy)


## A shot goes through the shoulder it was fired from. `side` 1 right, -1 left.
func kick_body(side: float, ratio: float) -> void:
	gait.jolt_v += Vector3(-1.1, -1.5 * side, 0.0) * (1.5 + 1.2 * ratio if ratio > 0.0 else 0.6)
	if ratio > 0.3:
		gait.give(0.55 * ratio)


## Called by player-owned bullets after they impact a collider.
func on_bullet_hit(collider: Object, _world_point: Vector3, lethal: bool) -> void:
	if _hitmarker_root == null:
		return
	var rang: bool = is_instance_valid(Ward.now) and Ward.now.on() # it did not get in
	_hitmarker_t = 0.30 if lethal else (0.10 if rang else 0.22)
	# It lands: heavier the more there was behind it.
	var weight: float = _last_shot_ratio if collider == null or collider.has_method(&"hit") else 0.0
	if weight > 0.3:
		add_camera_shake_trauma(0.22 * weight)
	var col: Color = Color(1.0, 0.42, 0.22, 1.0) if lethal else Color(1.0, 1.0, 1.0, 1.0)
	var k: float = Bite.heard()
	if k >= 0.0:
		col = Bite.color(k)
		_hitmarker_t = lerpf(0.16, 0.32, k) # the more it did, the bigger
	if rang:
		col = Color(0.55, 0.60, 0.68, 0.7)
	var is_core_hit: bool = collider != null and (collider.has_method(&"is_activated") or collider.has_method(&"get_damage_ratio") or String(collider.get_class()) == "StaticBody3D" and String(collider.name).to_lower().contains("core"))
	if is_core_hit:
		# Core hits get a cool cyan tick unless that hit activated/opened it.
		col = Color(1.0, 0.72, 0.25, 1.0) if lethal else Color(0.62, 0.92, 1.0, 1.0)
	for bar in _hitmarker_bars:
		bar.color = col


## Heard and seen when the foot really comes down.
func _on_foot_down(at: Vector3) -> void:
	var speed: float = Vector2(velocity.x - _knockback_velocity.x, velocity.z - _knockback_velocity.z).length()
	if _strolls or _step_timer > 0.0 or speed < 1.4 or motion.length() < 0.22:
		return
	_step_timer = STEP_INTERVAL * 0.6
	_emit_footstep(speed)
	if _foot_dust != null:
		_foot_dust.global_position = Vector3(at.x, global_position.y + 0.05, at.z)


func _emit_footstep(speed: float, small: bool = false) -> void:
	if _foot_dust != null:
		_foot_dust.global_position = global_position + Vector3(0.0, 0.06, 0.0)
		_foot_dust.amount_ratio = 0.45 if small else clampf(speed / 6.6, 0.35, 1.0)
		_foot_dust.restart()
		_foot_dust.emitting = true
	if not small and sound_effect_step != null and sound_effect_step.stream != null:
		sound_effect_step.pitch_scale = randf_range(0.88, 1.12)
		sound_effect_step.volume_db = -9.5 + randf_range(-2.0, 1.0)
		sound_effect_step.play()


func _emit_landing_fx(power: float = 0.0) -> void:
	var p: float = clampf(power, 0.0, 1.0)
	if _land_dust != null:
		_land_dust.global_position = global_position + Vector3(0.0, 0.08, 0.0)
		_land_dust.speed_scale = 1.0 + 0.8 * p
		_land_dust.restart()
		_land_dust.emitting = true
	if _land_ring != null:
		_land_ring.global_position = global_position + Vector3(0.0, 0.07, 0.0)
		_land_ring_scale = 2.6 + 0.9 * p
		_land_ring.scale = Vector3.ONE * _land_ring_scale
		_land_ring.visible = true
		_land_ring_t = LAND_RING_TIME
		_land_ring_mat.set_shader_parameter(&"fade", 1.0)
		_land_ring_mat.set_shader_parameter(&"ring_pos", 0.15)
		_land_ring_mat.set_shader_parameter(&"intensity", 0.75 + 0.7 * p)
		_land_ring_mat.set_shader_parameter(&"fill", 0.05 + 0.05 * p)
		_land_ring_mat.set_shader_parameter(&"ring_width", 0.030)
		_land_ring_mat.set_shader_parameter(&"color", Color(0.22, 0.52, 0.95).lerp(Color(0.50, 0.78, 1.0), p))


## Defensive one-shot SFX hook. Returns true if the name was accepted; never
## asks GameAudio for a sound its SFX_FILES table doesn't list (so concurrent
## audio changes can't spam unknown-sound warnings).
func _play_sfx(sfx_name: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> bool:
	if not is_inside_tree():
		return false
	var ga: Node = get_tree().root.get_node_or_null(^"GameAudio")
	if ga == null or not ga.has_method(&"play_sfx"):
		return false
	var scr: Script = ga.get_script() as Script
	if scr != null:
		var consts: Dictionary = scr.get_script_constant_map()
		if consts.has("SFX_FILES"):
			var files: Variant = consts["SFX_FILES"]
			if files is Dictionary and not (files as Dictionary).has(sfx_name):
				return false
	ga.call(&"play_sfx", sfx_name, volume_db - 10.0, pitch)
	return true


## Defensive player-robot voice hook (GameAudio may be updated concurrently).
func _play_player_response(line_name: StringName, volume_db: float = 0.0) -> void:
	if not is_inside_tree():
		return
	var ga: Node = get_tree().root.get_node_or_null(^"GameAudio")
	if ga != null and ga.has_method(&"play_player_response"):
		ga.call(&"play_player_response", line_name, volume_db)


@rpc("call_local")
func hit() -> void:
	# Regular enemy projectile hit (bullet.gd calls hit.rpc() with no args).
	var push := Vector3.ZERO
	if hit_from.is_finite():
		push = global_position - hit_from
		push.y = 0.0
		push = push.normalized() * 2.5
	hit_from = Vector3.INF
	_apply_damage(REGULAR_HIT_DAMAGE, 0.55, 0.75, push)


## Boss AOE blast damage with distance falloff, strong knockback, extra
## camera shake and a heavy red flash. Called by the boss via call_local rpc.
@rpc("call_local")
func apply_blast_damage(base_damage: float, blast_origin: Vector3, blast_radius: float, knockback_strength: float = 20.0) -> void:
	var to_self: Vector3 = global_position - blast_origin
	to_self.y = 0.0
	var dist: float = to_self.length()
	if dist > blast_radius:
		return
	var ratio: float = clampf(dist / maxf(blast_radius, 0.001), 0.0, 1.0)
	# Full damage near the center, still heavy (45%) at the edge of the ring.
	var falloff: float = lerpf(1.0, 0.45, ratio)
	var amount: float = base_damage * falloff
	var dir: Vector3
	if dist > 0.05:
		dir = to_self / dist
	else:
		# Standing right inside the blast: pick a stable arbitrary direction.
		dir = Vector3(sin(global_position.x * 12.9898 + 1.7), 0.0, cos(global_position.z * 78.233 + 0.3)).normalized()
	var knockback: Vector3 = dir * (knockback_strength * falloff)
	_apply_damage(
		amount,
		clampf(0.55 + 0.45 * falloff, 0.0, 1.0),
		1.2 + 1.8 * falloff,
		knockback,
		4.5 * falloff)


## Boss sweeping-laser hit: heavy single-hit damage, red flash, strong shake
## and knockback along the sweep. Respects respawn invulnerability.
@rpc("call_local")
func apply_laser_damage(amount: float = 24.0, origin: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0.0 or _invulnerability > 0.0 or health <= 0.0:
		return
	var dir: Vector3 = global_position - origin
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		dir = Vector3(0.0, 0.0, 1.0)
	dir = dir.normalized()
	_apply_damage(
		amount,
		1.0,
		1.65,
		dir * 16.0,
		3.2)


func _apply_damage(amount: float, flash: float, trauma: float, knockback: Vector3 = Vector3.ZERO, vertical_kick: float = 0.0) -> void:
	if amount <= 0.0 or _invulnerability > 0.0 or health <= 0.0:
		return
	# Any real damage interrupts a charge / held charged shot immediately: no
	# shot fires, the meter drops, and the button must be released + pressed
	# again before a new charge can begin.
	_cancel_charge(true)
	left_gun.call(&"drop")
	health = maxf(0.0, health - Difficulty.hurt(amount))
	# One blow at a time: two in the same instant are one.
	_invulnerability = maxf(_invulnerability, 0.25)
	_damage_flash = clampf(maxf(_damage_flash, flash), 0.0, 1.0)
	if knockback.length_squared() > 0.0001:
		_knockback_velocity += Vector3(knockback.x, 0.0, knockback.z)
	var took: float = Difficulty.hurt(amount)
	_hurt_k = lerpf(0.5, 1.0, clampf((took - 8.0) / 20.0, 0.0, 1.0))
	var c: Color = Bite.color(_hurt_k)
	_hurt_c = Vector3(c.r, c.g, c.b)
	Comfort.rumble(0.9 if health <= 0.0 else clampf(took / 32.0, 0.12, 1.0))
	_flinch(knockback, amount)
	# You hear it land, whoever else is talking.
	var hard: float = clampf(amount / 30.0, 0.0, 1.0)
	_struck(hard)
	if _hurt_hud != null and Vector2(knockback.x, knockback.z).length_squared() > 0.01:
		_hurt_hud.call(&"from", global_position - Vector3(knockback.x, 0.0, knockback.z).normalized() * 6.0, clampf(amount / 28.0, 0.25, 1.0))
		_edge_all = 0.4 # the side it came from is lit instead
	else:
		_edge_all = 1.0
	if vertical_kick > 0.0 and is_on_floor():
		velocity.y = maxf(velocity.y, vertical_kick)
	if trauma > 0.0:
		add_camera_shake_trauma(minf(trauma * 0.6, 0.7))
		if player_input.has_method(&"add_fov_kick"):
			player_input.add_fov_kick(-clampf(trauma * 1.6, 0.6, 3.0))
	if health <= 0.0:
		_handle_death()
	else:
		if amount >= HEAVY and knockback.length() > 0.5 and not player_input.scripted:
			stagger(knockback.normalized() * 12.0)
		if _hurt_voice_cd <= 0.0:
			_hurt_voice_cd = HURT_RESPONSE_COOLDOWN
		if not _low_health_spoken and health <= max_health * LOW_HEALTH_FRACTION:
			_low_health_spoken = true
	_update_health_hud()


const STRUCK: Array = [preload("res://audio/sfx/struck1.wav"), preload("res://audio/sfx/struck2.wav"), preload("res://audio/sfx/struck3.wav")]
var _struck_voice: AudioStreamPlayer
var _struck_i: int = 0

## What he was standing on has been hit: off it, that way.
func thrown_off(way: Vector3) -> void:
	if _dead:
		return
	_cancel_jump_charge()
	_mantle_active = false
	_knockback_velocity = way * 11.0
	velocity = Vector3(way.x * 3.0, 6.0, way.z * 3.0)
	airborne_time = MIN_AIRBORNE_TIME
	add_camera_shake_trauma(0.5)
	gait.give(1.0)


## The sound of him being hit. Nothing else in the game makes it, so it only ever means one thing.
func _struck(hard: float) -> void:
	if _struck_voice == null:
		_struck_voice = AudioStreamPlayer.new()
		_struck_voice.bus = &"Weight"
		add_child(_struck_voice)
	_struck_i = (_struck_i + randi_range(1, 2)) % 3
	_struck_voice.stream = STRUCK[_struck_i]
	_struck_voice.volume_db = lerpf(-9.0, 1.0, hard)
	_struck_voice.pitch_scale = lerpf(1.18, 0.94, hard) * randf_range(0.97, 1.03)
	_struck_voice.play()


## The blow turns him, away from where it came from.
func _flinch(push: Vector3, amount: float) -> void:
	var way: Vector3 = orientation.basis.inverse() * push
	way.y = 0.0
	if way.length() < 0.1:
		way = Vector3(randf_range(-0.8, 0.8), 0.0, -1.0) # a shot nobody told us the side of
	way = way.normalized()
	_hit_way = way
	var hard: float = clampf(amount / 24.0, 0.35, 1.0)
	gait.jolt_v += Vector3(way.z, way.x * 0.9, -way.x) * 7.6 * hard
	gait.give(0.75 * hard)
	# All of him goes with it, off the foot that is nearer.
	_body_lean_v += Vector2(way.z, -way.x) * 3.4 * hard
	_sting = 1.0
	if amount >= 6.0:
		_reel.call(&"go", way, hard, false)
	# Where it went in.
	var from: Vector3 = -(orientation.basis * way)
	var spot: Vector3 = global_position + Vector3.UP * 1.15 + from * 0.30
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and from.dot(-cam.global_basis.z) > 0.3:
		# On the far side of him: out at the shoulder, where he does not hide it.
		var side: Vector3 = cam.global_basis.x
		side.y = 0.0
		spot += side.normalized() * (0.34 if from.dot(side) >= 0.0 else -0.34) + Vector3.UP * 0.25
	Impact.land(get_parent(), spot, from, 0.25 + 0.6 * hard, Bite.color(_hurt_k), self)
	# What runs in him comes out the way the blow went.
	Impact.bleed(get_parent(), global_position + Vector3.UP * 1.15, -from + Vector3.UP * 0.35, hard)


func _handle_death() -> void:
	if _dead:
		return
	_dead = true
	_cancel_charge(false)
	left_gun.call(&"drop")
	_cancel_jump_charge()
	_jump_brace = 0.0
	_death_timer = DEATH_MENU_DELAY
	deaths += 1
	_low_health_spoken = false
	_hurt_voice_cd = 0.0
	health = 0.0
	velocity = Vector3(velocity.x, 0.0, velocity.z).limit_length(7.0)
	_knockback_velocity = Vector3.ZERO
	orientation.origin = Vector3.ZERO
	_mantle_active = false
	_body_lean = Vector2.ZERO
	_lean_prev_local_vel = Vector3.ZERO
	_lean_yaw_ready = false
	if player_input.has_method(&"clear_lock_on"):
		player_input.clear_lock_on()
	gait.ground = false
	_reel_t = -1.0
	_reel.call(&"stop")
	if _fall == null:
		_fall = (load("res://player/fall.gd") as GDScript).new(1.0 if _hit_way.z > -0.3 else -1.0)
		gait.get_parent().add_child(_fall)
	_damage_flash = 1.0
	if _hitmarker_root != null:
		_hitmarker_root.visible = false
	if _death_root != null:
		_death_root.visible = true
		_death_label.modulate.a = 0.0
		_death_root.modulate.a = 0.0
		var dt: Tween = _death_root.create_tween()
		dt.tween_interval(0.75) # he goes down first
		dt.tween_property(_death_root, ^"modulate:a", 1.0, 0.7)
	_update_health_hud()


@rpc("call_local")
func add_camera_shake_trauma(amount: float) -> void:
	player_input.camera_camera.add_trauma(amount)


func _build_health_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "HealthHUD"
	_hud_layer.layer = 10
	add_child(_hud_layer)

	_damage_overlay = ColorRect.new()
	_damage_overlay.name = "DamageOverlay"
	_damage_overlay.color = Color(0.9, 0.06, 0.03, 0.0)
	_damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_overlay.anchor_left = 0.0
	_damage_overlay.anchor_top = 0.0
	_damage_overlay.anchor_right = 1.0
	_damage_overlay.anchor_bottom = 1.0
	_damage_overlay.offset_left = 0.0
	_damage_overlay.offset_top = 0.0
	_damage_overlay.offset_right = 0.0
	_damage_overlay.offset_bottom = 0.0
	_hud_layer.add_child(_damage_overlay)

	# Red damage vignette (transparent center, saturated edges).
	var vignette_grad := Gradient.new()
	vignette_grad.offsets = PackedFloat32Array([0.0, 0.68, 1.0])
	vignette_grad.colors = PackedColorArray([
		Color(0.45, 0.0, 0.0, 0.0),
		Color(0.45, 0.0, 0.0, 0.0),
		Color(0.40, 0.0, 0.0, 0.55),
	])
	var vignette_tex := GradientTexture2D.new()
	vignette_tex.gradient = vignette_grad
	vignette_tex.fill = GradientTexture2D.FILL_RADIAL
	vignette_tex.fill_from = Vector2(0.5, 0.5)
	vignette_tex.fill_to = Vector2(1.0, 0.5)
	vignette_tex.width = 256
	vignette_tex.height = 256
	_damage_vignette = TextureRect.new()
	_damage_vignette.name = "DamageVignette"
	_damage_vignette.texture = vignette_tex
	_damage_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_damage_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_vignette.modulate.a = 0.0
	_damage_vignette.anchor_left = 0.0
	_damage_vignette.anchor_top = 0.0
	_damage_vignette.anchor_right = 1.0
	_damage_vignette.anchor_bottom = 1.0
	_damage_vignette.offset_left = 0.0
	_damage_vignette.offset_top = 0.0
	_damage_vignette.offset_right = 0.0
	_damage_vignette.offset_bottom = 0.0
	_hud_layer.add_child(_damage_vignette)

	_hurt_hud = (load("res://player/hurt_hud.gd") as Script).new()
	_hurt_hud.name = "HurtHUD"
	_hud_layer.add_child(_hurt_hud)

	# One thin line, top left.
	_hull_hud = HullHud.new()
	_hull_hud.name = "HealthPanel"
	_hud_layer.add_child(_hull_hud)
	_health_label = null
	_health_fill = null

	# Full-screen death overlay shown briefly before returning to the menu.
	_death_root = Control.new()
	_death_root.name = "DeathOverlay"
	_death_root.visible = false
	_death_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_root.anchor_left = 0.0
	_death_root.anchor_top = 0.0
	_death_root.anchor_right = 1.0
	_death_root.anchor_bottom = 1.0
	_death_root.offset_left = 0.0
	_death_root.offset_top = 0.0
	_death_root.offset_right = 0.0
	_death_root.offset_bottom = 0.0
	_hud_layer.add_child(_death_root)

	var death_dim := ColorRect.new()
	death_dim.name = "DeathDim"
	death_dim.color = Color(0.012, 0.004, 0.006, 0.80)
	death_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_dim.anchor_left = 0.0
	death_dim.anchor_top = 0.0
	death_dim.anchor_right = 1.0
	death_dim.anchor_bottom = 1.0
	death_dim.offset_left = 0.0
	death_dim.offset_top = 0.0
	death_dim.offset_right = 0.0
	death_dim.offset_bottom = 0.0
	_death_root.add_child(death_dim)

	_death_label = Label.new()
	_death_label.name = "DeathLabel"
	_death_label.text = "PACE OFFLINE\nRETURNING TO MENU"
	_death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_death_label.anchor_left = 0.0
	_death_label.anchor_top = 0.5
	_death_label.anchor_right = 1.0
	_death_label.anchor_bottom = 0.5
	_death_label.offset_left = 0.0
	_death_label.offset_top = -100.0
	_death_label.offset_right = 0.0
	_death_label.offset_bottom = 100.0
	_death_label.add_theme_font_override(&"font", preload("res://player/thin_bar.gd").lettering())
	_death_label.add_theme_font_size_override(&"font_size", 26)
	_death_label.add_theme_constant_override(&"line_spacing", 14)
	_death_label.add_theme_color_override(&"font_color", Color(0.90, 0.80, 0.78, 1.0))
	_death_label.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.6))
	_death_label.add_theme_constant_override(&"outline_size", 6)
	_death_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_root.add_child(_death_label)


func _update_damage_overlays(delta: float) -> void:
	_invulnerability = maxf(0.0, _invulnerability - delta)
	_hurt_voice_cd = maxf(0.0, _hurt_voice_cd - delta)
	_damage_flash = maxf(0.0, _damage_flash - delta * 1.7)
	if _robot_rim_mat != null:
		_robot_rim_mat.set_shader_parameter(&"hit", _damage_flash)
	if _damage_overlay != null:
		_damage_overlay.color.a = 0.0
	if _damage_vignette != null:
		# Only the edge, and it comes and goes slowly: nothing on this screen flashes.
		var edge: float = maxf(_damage_flash * 0.5 * _edge_all, 0.24 if health < max_health * LOW_HEALTH_FRACTION and not _dead else 0.0)
		_damage_vignette.modulate.a = lerpf(_damage_vignette.modulate.a, edge, 1.0 - exp(-(16.0 if edge > _damage_vignette.modulate.a else 5.0) * delta))
	if _dead and not _menu_return_requested:
		_death_timer = maxf(0.0, _death_timer - delta)
		if _death_label != null:
			_death_label.modulate = Color(1.0, 1.0, 1.0, move_toward(_death_label.modulate.a, 1.0, delta * 2.0))
		if _death_timer <= 0.0:
			_menu_return_requested = true
			_return_to_main_menu()


func _return_to_main_menu() -> void:
	if not is_inside_tree():
		return
	_cancel_charge(false)
	_cancel_jump_charge()
	_jump_brace = 0.0
	player_input.jumping = false
	set_physics_process(false)
	set_process_unhandled_input(false)
	var handler: Node = _find_main_menu_handler()
	if handler != null:
		handler.call_deferred(&"go_to_main_menu")


func _find_main_menu_handler() -> Node:
	var node: Node = get_parent()
	while node != null:
		if node.has_method(&"go_to_main_menu"):
			return node
		node = node.get_parent()
	if not is_inside_tree():
		return null
	var scene: Node = get_tree().current_scene
	if scene != null:
		var found: Node = _find_node_with_method(scene, &"go_to_main_menu")
		if found != null:
			return found
		var parent_node: Node = scene.get_parent()
		if parent_node != null:
			found = _find_node_with_method(parent_node, &"go_to_main_menu")
			if found != null:
				return found
	return null


func _find_node_with_method(node: Node, method: StringName) -> Node:
	if node.has_method(method):
		return node
	for child in node.get_children():
		var found: Node = _find_node_with_method(child, method)
		if found != null:
			return found
	return null


func _update_health_hud() -> void:
	var ratio: float = clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	# Reset the low-hull callout once healed/respawned above the threshold.
	if health > max_health * LOW_HEALTH_FRACTION:
		_low_health_spoken = false
	if _health_label != null:
		_health_label.text = "PACE HULL %d / %d" % [int(ceil(health)), int(max_health)]
	if _health_fill != null:
		_health_fill.size = Vector2(HEALTH_BAR_WIDTH * ratio, 18.0)
		# Green (healthy) -> amber (hurt) -> red (critical).
		var col: Color
		if ratio > 0.5:
			col = Color(1.0, 0.72, 0.18).lerp(Color(0.25, 0.9, 0.6), (ratio - 0.5) / 0.5)
		else:
			col = Color(1.0, 0.2, 0.14).lerp(Color(1.0, 0.72, 0.18), ratio / 0.5)
		_health_fill.color = col


func _build_combat_hud() -> void:
	_hitmarker_root = Control.new()
	_hitmarker_root.name = "Hitmarker"
	_hitmarker_root.visible = false
	_hitmarker_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hitmarker_root.anchor_left = 0.5
	_hitmarker_root.anchor_top = 0.5
	_hitmarker_root.anchor_right = 0.5
	_hitmarker_root.anchor_bottom = 0.5
	_hitmarker_root.offset_left = -22.0
	_hitmarker_root.offset_top = -22.0
	_hitmarker_root.offset_right = 22.0
	_hitmarker_root.offset_bottom = 22.0
	_hitmarker_root.pivot_offset = Vector2(22.0, 22.0)
	_hud_layer.add_child(_hitmarker_root)
	for i in 4:
		var bar := ColorRect.new()
		bar.name = "HitmarkerBar%d" % i
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.color = Color(1.0, 1.0, 1.0, 1.0)
		bar.size = Vector2(9.0, 2.0)
		bar.pivot_offset = Vector2(4.5, 1.0)
		var turn: float = PI * 0.25 + PI * 0.5 * float(i)
		bar.position = Vector2(22.0, 22.0) + Vector2.from_angle(turn) * 13.0 - bar.pivot_offset
		bar.rotation = turn
		_hitmarker_root.add_child(bar)
		_hitmarker_bars.append(bar)


func _setup_right_arm_modifier(skeleton: Skeleton3D) -> void:
	if skeleton == null:
		return
	var ap: AnimationPlayer = player_model.get_node_or_null(^"AnimationPlayer") as AnimationPlayer
	if ap == null:
		return
	var modifier := RightArmModifier.new()
	modifier.name = "RightArmRaiseModifier"
	skeleton.add_child(modifier)
	modifier.setup(self, skeleton, ap)


func _build_hip_reticle() -> void:
	_hip_reticle = HipFireReticle.new()
	_hip_reticle.name = "HipFireReticle"
	_hud_layer.add_child(_hip_reticle)


func _build_movement_fx() -> void:
	_foot_dust = FxHelpers.make_dust(9, 0.50, Color(0.46, 0.46, 0.48), 0.10, 0.3, 1.3)
	_foot_dust.name = "FootstepDust"
	add_child(_foot_dust)
	_soften_dust_particles(_foot_dust)

	_land_dust = FxHelpers.make_dust(26, 0.85, Color(0.50, 0.50, 0.52), 0.34, 1.0, 3.6)
	_land_dust.name = "LandingDust"
	add_child(_land_dust)
	_soften_dust_particles(_land_dust)
	for d: GPUParticles3D in [_foot_dust, _land_dust]:
		# It goes outwards along the floor and hangs, like dust.
		var dm := d.process_material as ParticleProcessMaterial
		dm.direction = Vector3(0.0, 0.25, 0.0)
		dm.spread = 88.0
		dm.gravity = Vector3(0.0, 0.15, 0.0)
		dm.damping_min = 3.0
		dm.damping_max = 5.0
		dm.scale_min = 0.6
		dm.scale_max = 1.5
		dm.color = Color(1.0, 1.0, 1.0, 0.45)

	# Landing shock: procedural cyan ground ring (energy_fx shader).
	_land_ring_mat = EnergyFx.material(&"ground_ring", {"color": Color(0.22, 0.52, 0.95), "intensity": 0.8, "ring_width": 0.03, "fill": 0.05})
	var torus := PlaneMesh.new()
	torus.size = Vector2(2.0, 2.0)
	torus.material = _land_ring_mat
	_land_ring = MeshInstance3D.new()
	_land_ring.name = "LandingRing"
	_land_ring.mesh = torus
	_land_ring.visible = false
	_land_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_land_ring)
	_land_ring.top_level = true
	_land_ring.global_position = global_position

	# Take-off: boot-thruster spark burst downward + quick ring.
	_jump_burst = FxHelpers.make_sparks(26, 0.32, Color(0.35, 0.75, 1.0), 0.18, 3.0, 9.0)
	_jump_burst.name = "JumpBurst"
	var jpm := _jump_burst.process_material as ParticleProcessMaterial
	jpm.direction = Vector3(0.0, -1.0, 0.0)
	jpm.spread = 55.0
	jpm.gravity = Vector3(0.0, -4.0, 0.0)
	jpm.particle_flag_align_y = true
	var jquad := _jump_burst.draw_pass_1 as QuadMesh
	jquad.size = Vector2(0.06, 0.55)
	(jquad.material as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	(jquad.material as StandardMaterial3D).albedo_color = Color(1.6, 2.6, 4.0, 1.0)
	add_child(_jump_burst)
	_jump_ring_mat = EnergyFx.material(&"ground_ring", {"color": Color(0.4, 0.85, 1.0), "intensity": 2.5, "ring_width": 0.12, "fill": 0.2})
	var jplane := PlaneMesh.new()
	jplane.size = Vector2(2.0, 2.0)
	jplane.material = _jump_ring_mat
	_jump_ring = MeshInstance3D.new()
	_jump_ring.name = "JumpRing"
	_jump_ring.mesh = jplane
	_jump_ring.visible = false
	_jump_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_jump_ring)
	_jump_ring.top_level = true

	if shoot_from != null:
		_muzzle = (load("res://player/muzzle.gd") as Script).new()
		shoot_from.add_child(_muzzle)
		_muzzle_light = OmniLight3D.new()
		_muzzle_light.name = "MuzzleFlashLight"
		_muzzle_light.light_color = Color(0.42, 0.76, 1.0)
		_muzzle_light.light_energy = 0.0
		_muzzle_light.omni_range = 9.0
		_muzzle_light.omni_attenuation = 1.4
		_muzzle_light.shadow_enabled = false
		shoot_from.add_child(_muzzle_light)


func _soften_dust_particles(particles: GPUParticles3D) -> void:
	if particles == null:
		return
	var quad := particles.draw_pass_1 as QuadMesh
	if quad == null:
		return
	var mat := quad.material as StandardMaterial3D
	if mat == null:
		return
	mat.albedo_texture = SoftParticleTexture.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


const ROBOT_RIM_SHADER: String = """
shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 rim_color : source_color = vec3(0.25, 0.75, 1.0);
uniform float rim_energy = 0.9;
uniform float hit = 0.0;
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float scan = 0.75 + 0.25 * sin(TIME * 3.0);
	vec3 c = mix(rim_color, vec3(1.0, 0.35, 0.2), hit);
	ALBEDO = c * f * rim_energy * scan;
}
"""

var _robot_rim_mat: ShaderMaterial


## Hero look for the player robot: darker gunmetal armour so the cyan
## emissive trim pops, a glowing fresnel rim pass, and a soft body light.
func _style_robot(skeleton: Skeleton3D) -> void:
	var rim_shader := Shader.new()
	rim_shader.code = ROBOT_RIM_SHADER
	_robot_rim_mat = ShaderMaterial.new()
	_robot_rim_mat.shader = rim_shader
	for mi in skeleton.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var src: Material = m.get_active_material(i)
			if not (src is StandardMaterial3D):
				continue
			var mat := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
			mat.albedo_color = Color(0.62, 0.66, 0.76)
			# Tint only the textured trim (multiply keeps the rest dark).
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			mat.emission = Color(0.45, 0.95, 1.0)
			mat.emission_energy_multiplier = 3.0
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.6
			mat.clearcoat_roughness = 0.15
			mat.next_pass = _robot_rim_mat
			m.set_surface_override_material(i, mat)
	var glow := OmniLight3D.new()
	glow.name = "RobotGlow"
	glow.light_color = Color(0.35, 0.8, 1.0)
	glow.light_energy = 0.0
	glow.omni_range = 3.2
	glow.omni_attenuation = 1.6
	glow.shadow_enabled = false
	glow.position = Vector3(0.0, 1.1, 0.0)
	add_child(glow)


func _build_lock_on_reticle() -> void:
	_lock_reticle = LockOnReticle.new()
	_lock_reticle.name = "LockOnReticle"
	_hud_layer.add_child(_lock_reticle)


func _build_boss_health_hud() -> void:
	_boss_health_hud = BossHealthHud.new()
	_boss_health_hud.name = "BossHealthHUD"
	_hud_layer.add_child(_boss_health_hud)


func _build_charge_hud() -> void:
	_charge_hud = ChargeHud.new()
	_charge_hud.name = "ChargeHUD"
	_hud_layer.add_child(_charge_hud)
	var mags := MagazineHud.new()
	mags.name = "MagazineHUD"
	mags.player = self
	_hud_layer.add_child(mags)


func _build_jump_charge_hud() -> void:
	_jump_charge_hud = JumpChargeHud.new()
	_jump_charge_hud.name = "JumpChargeHUD"
	_hud_layer.add_child(_jump_charge_hud)


# ---------------------------------------------------------------------------
# Hold-to-charge high jump helpers (state machine lives in apply_input)
# ---------------------------------------------------------------------------

func is_jump_charging() -> bool:
	return jump_charge_state == JumpChargeState.CHARGING or jump_charge_state == JumpChargeState.FULL


func is_jump_charge_full() -> bool:
	return jump_charge_state == JumpChargeState.FULL


## Launch speed for a charged high jump at `ratio` 0..1 (1.0 = normal jump).
func get_charged_jump_speed(ratio: float) -> float:
	return JUMP_SPEED * lerpf(1.0, JUMP_CHARGE_MAX_MULT, clampf(ratio, 0.0, 1.0))


func _is_jump_held() -> bool:
	if player_input == null:
		return false
	var held_val: Variant = player_input.get("jump_held")
	if held_val is bool:
		return held_val
	return bool(player_input.get("jumping"))


## Shared launch path for normal taps, buffered air jumps and charged high
## jumps. `power` 0..1 scales vertical speed and take-off FX/sound.
func _launch_jump(power: float = 0.0, launch_dir: Vector3 = Vector3.ZERO) -> void:
	var p: float = clampf(power, 0.0, 1.0)
	velocity.y = get_charged_jump_speed(p)
	if p > 0.02 and launch_dir.length_squared() > 0.0001:
		var d: Vector3 = Vector3(launch_dir.x, 0.0, launch_dir.z).normalized()
		var target_h: float = JUMP_CHARGE_FLIGHT_SPEED * p
		var cur_h: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
		var along: float = cur_h.dot(d)
		if along < target_h:
			velocity += d * (target_h - along)
		_jump_flight_speed = maxf(target_h, Vector2(velocity.x, velocity.z).length())
		_jump_flight_t = maxf(_jump_flight_t, 1.25 + 0.65 * p)
	# Keep airborne_time above MIN_AIRBORNE_TIME so next frame is still "in air".
	airborne_time = MIN_AIRBORNE_TIME
	_jump_buffer_t = 0.0
	_coyote_t = 0.0
	_air_jump_power = p
	jump.rpc(p)


func _finish_jump_charge() -> void:
	jump_charge_state = JumpChargeState.IDLE
	jump_charge_ratio = 0.0
	_jump_hold_t = 0.0
	_jump_charge_dir = Vector3.ZERO
	_stop_jump_charge_fx()
	if player_input != null and player_input.has_method(&"set_charge_dip"):
		player_input.set_charge_dip(0.0)


## Wipes any ground high-jump charge without launching (walked off a ledge,
## death, fall respawn, menu return, mantle). Latches while the button is still
## held so a new charge needs a release + fresh press.
func _cancel_jump_charge() -> void:
	if player_input == null:
		return
	jump_charge_latched = _is_jump_held()
	jump_charge_state = JumpChargeState.IDLE
	jump_charge_ratio = 0.0
	_jump_hold_t = 0.0
	_jump_charge_dir = Vector3.ZERO
	_stop_jump_charge_fx()
	if player_input.has_method(&"set_charge_dip"):
		player_input.set_charge_dip(0.0)


func _begin_jump_charge_feedback() -> void:
	# Prefer the newer &"charge" hook if GameAudio exposes it, else laser_charge
	# (pitched up + quieter so it reads as a distinct ground charge).
	if not _play_sfx(&"charge", -15.0, 1.35):
		_play_sfx(&"laser_charge", -13.0, 1.45)


func _on_jump_charge_full() -> void:
	# Soft ready tick when the high jump tops out (holding keeps it ready).
	_play_sfx(&"hitmarker", -10.0, 0.6)


## Persistent charge VFX anchored to the right-arm muzzle (ShootFrom), so it
## follows the procedural IK/aim in hip fire, F-aim, lock-on and mid-jump.
## Built once and reused via visibility/scale/energy updates (no node churn).
var _charge_orb_fx: ShaderMaterial
var _charge_flash_fx: ShaderMaterial
var _charge_flash: MeshInstance3D
var _charge_crackle: GPUParticles3D


func _build_charge_fx() -> void:
	if shoot_from == null:
		return
	# Plasma orb that grows/swells at the muzzle while charging.
	_charge_orb_mat = StandardMaterial3D.new()
	_charge_orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_orb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_charge_orb_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_charge_orb_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_charge_orb_mat.albedo_color = Color(0.45, 0.85, 1.0, 0.8)
	_charge_orb_mat.emission_enabled = true
	_charge_orb_mat.emission = Color(0.45, 0.85, 1.0)
	_charge_orb_mat.emission_energy_multiplier = 4.5
	_charge_orb_mat.disable_receive_shadows = true
	_charge_orb_mat.disable_ambient_light = true
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.5
	orb_mesh.height = 1.0
	orb_mesh.radial_segments = 16
	orb_mesh.rings = 8
	orb_mesh.material = _charge_orb_mat
	_charge_orb = MeshInstance3D.new()
	_charge_orb.name = "ChargeOrb"
	_charge_orb.mesh = orb_mesh
	_charge_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_orb.visible = false
	shoot_from.add_child(_charge_orb)
	# Swirling plasma look (energy_fx orb shader) replaces the flat sphere.
	_charge_orb_fx = EnergyFx.material(&"orb", {"intensity": 2.4, "color_a": Color(0.20, 0.55, 1.0), "color_b": Color(0.62, 0.84, 1.0)})
	_charge_orb.material_override = _charge_orb_fx
	# Crackling sparks that spit off the orb once it nears full charge.
	_charge_crackle = FxHelpers.make_sparks(14, 0.22, Color(0.5, 0.9, 1.0), 0.06, 2.5, 6.0)
	_charge_crackle.one_shot = false
	_charge_crackle.explosiveness = 0.0
	(_charge_crackle.process_material as ParticleProcessMaterial).spread = 180.0
	(_charge_crackle.process_material as ParticleProcessMaterial).gravity = Vector3.ZERO
	(_charge_crackle.process_material as ParticleProcessMaterial).particle_flag_align_y = true
	var cq := _charge_crackle.draw_pass_1 as QuadMesh
	cq.size = Vector2(0.025, 0.22)
	(cq.material as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	(cq.material as StandardMaterial3D).albedo_color = Color(2.0, 3.0, 4.0, 1.0)
	shoot_from.add_child(_charge_crackle)
	# Muzzle release flash: a quick swelling plasma burst.
	_charge_flash_fx = EnergyFx.material(&"orb", {"intensity": 1.8, "charge": 1.0, "color_b": Color(0.50, 0.78, 1.0)})
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.5
	flash_mesh.height = 1.0
	flash_mesh.radial_segments = 20
	flash_mesh.rings = 10
	_charge_flash = MeshInstance3D.new()
	_charge_flash.name = "ChargeReleaseFlash"
	_charge_flash.mesh = flash_mesh
	_charge_flash.material_override = _charge_flash_fx
	_charge_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_flash.visible = false
	shoot_from.add_child(_charge_flash)

	# Shrinking containment ring hugging the orb while it builds.
	_charge_ring_mat = StandardMaterial3D.new()
	_charge_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_charge_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_charge_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_charge_ring_mat.albedo_color = Color(0.45, 0.85, 1.0, 0.7)
	_charge_ring_mat.emission_enabled = true
	_charge_ring_mat.emission = Color(0.45, 0.85, 1.0)
	_charge_ring_mat.emission_energy_multiplier = 3.5
	_charge_ring_mat.disable_receive_shadows = true
	var charge_ring_mesh := TorusMesh.new()
	charge_ring_mesh.inner_radius = 0.955
	charge_ring_mesh.outer_radius = 1.0
	charge_ring_mesh.rings = 28
	charge_ring_mesh.ring_segments = 6
	charge_ring_mesh.material = _charge_ring_mat
	_charge_ring = MeshInstance3D.new()
	_charge_ring.name = "ChargeRing"
	_charge_ring.mesh = charge_ring_mesh
	_charge_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_ring.visible = false
	shoot_from.add_child(_charge_ring)

	# One-shot expanding shock ring on charged release (reused every shot).
	_charge_release_mat = StandardMaterial3D.new()
	_charge_release_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_charge_release_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_charge_release_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_charge_release_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_charge_release_mat.albedo_color = Color(0.55, 0.80, 1.0, 0.55)
	_charge_release_mat.emission_enabled = true
	_charge_release_mat.emission = Color(0.55, 0.80, 1.0)
	_charge_release_mat.emission_energy_multiplier = 2.6
	_charge_release_mat.disable_receive_shadows = true
	var release_mesh := TorusMesh.new()
	release_mesh.inner_radius = 0.93
	release_mesh.outer_radius = 1.0
	release_mesh.rings = 32
	release_mesh.ring_segments = 6
	release_mesh.material = _charge_release_mat
	_charge_release_ring = MeshInstance3D.new()
	_charge_release_ring.name = "ChargeReleaseRing"
	_charge_release_ring.mesh = release_mesh
	_charge_release_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_release_ring.visible = false
	shoot_from.add_child(_charge_release_ring)

	# Converging energy motes pulled into the muzzle while charging.
	_charge_particles = _make_charge_particles()
	_charge_particles.name = "ChargeConvergeParticles"
	shoot_from.add_child(_charge_particles)

	# Local muzzle glow while charging (energy driven from _update_charge_fx).
	_charge_light = OmniLight3D.new()
	_charge_light.name = "ChargeMuzzleLight"
	_charge_light.light_color = Color(0.45, 0.82, 1.0)
	_charge_light.light_energy = 0.0
	_charge_light.omni_range = 5.0
	_charge_light.omni_attenuation = 1.4
	_charge_light.shadow_enabled = false
	shoot_from.add_child(_charge_light)


func _make_charge_particles() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 22
	p.lifetime = 0.4
	p.one_shot = false
	p.emitting = false
	p.local_coords = true
	p.randomness = 0.5
	p.fixed_fps = 0
	p.preprocess = 0.4
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.85
	pm.direction = Vector3(0.0, 0.0, -1.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.radial_accel_min = -6.0
	pm.radial_accel_max = -6.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.35
	pm.scale_max = 0.9
	pm.color = Color(0.55, 0.88, 1.0, 0.9)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.8, 1.0])
	grad.colors = PackedColorArray([
		Color(0.4, 0.75, 1.0, 0.0),
		Color(0.55, 0.9, 1.0, 0.85),
		Color(1.0, 0.95, 0.85, 0.9),
		Color(1.0, 0.95, 0.85, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.12)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.7, 0.92, 1.0, 0.8)
	mat.albedo_texture = SoftParticleTexture.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.disable_receive_shadows = true
	quad.material = mat
	p.draw_pass_1 = quad
	return p


func _charge_color_for(p: float) -> Color:
	# He is blue. Hotter blue, and at the very end white.
	var blue := Color(0.18, 0.52, 1.0)
	var ice := Color(0.45, 0.78, 1.0)
	if p < 0.75:
		return blue.lerp(ice, p / 0.75)
	return ice.lerp(Color(0.92, 0.97, 1.0), clampf((p - 0.75) / 0.25, 0.0, 1.0))


func _stop_charge_fx() -> void:
	if _charge_orb != null and _charge_orb.visible:
		_charge_orb.visible = false
	if _charge_ring != null and _charge_ring.visible:
		_charge_ring.visible = false
	if _charge_light != null and _charge_light.light_energy > 0.0:
		_charge_light.light_energy = 0.0
	if _charge_particles != null and _charge_particles.emitting:
		_charge_particles.emitting = false


func _trigger_charge_release_flash(ratio: float, _heavy: bool) -> void:
	_charge_release_power = clampf(ratio, 0.0, 1.0)
	_charge_release_t = CHARGE_RELEASE_RING_TIME
	if _charge_release_ring != null:
		_charge_release_ring.scale = Vector3.ONE * 0.14
		_charge_release_ring.visible = true


func _update_charge_fx(delta: float) -> void:
	# Charged-release shock ring decays independently of the charge state.
	if _charge_release_t > 0.0:
		_charge_release_t = maxf(0.0, _charge_release_t - delta)
		var rk: float = 1.0 - clampf(_charge_release_t / CHARGE_RELEASE_RING_TIME, 0.0, 1.0)
		if _charge_release_ring != null:
			var rs: float = 0.14 + (0.22 + 0.34 * _charge_release_power) * rk
			_charge_release_ring.scale = Vector3(rs, rs, rs)
			_charge_release_ring.visible = true
		if _charge_release_mat != null:
			_charge_release_mat.albedo_color = Color(0.55, 0.80, 1.0, (1.0 - rk) * 0.55)
			_charge_release_mat.emission_energy_multiplier = (2.2 + 1.8 * _charge_release_power) * (1.0 - rk)
		if _charge_flash != null:
			_charge_flash.visible = _charge_release_t > 0.0
			var fs: float = (0.22 + 0.40 * _charge_release_power) * (0.55 + 0.45 * rk)
			_charge_flash.scale = Vector3.ONE * fs
			_charge_flash_fx.set_shader_parameter(&"fade", pow(1.0 - rk, 1.5))
			_charge_flash_fx.set_shader_parameter(&"charge", _charge_release_power)
		if _charge_release_t <= 0.0 and _charge_release_ring != null:
			_charge_release_ring.visible = false
	var active: bool = (charge_state == ChargeState.CHARGING or charge_state == ChargeState.FULL) and not _dead and not _menu_return_requested
	if not active:
		if _charge_orb != null and _charge_orb.visible:
			_charge_orb.visible = false
		if _charge_ring != null and _charge_ring.visible:
			_charge_ring.visible = false
		if _charge_light != null and _charge_light.light_energy > 0.0:
			_charge_light.light_energy = 0.0
		if _charge_particles != null and _charge_particles.emitting:
			_charge_particles.emitting = false
		if _charge_crackle != null and _charge_crackle.emitting:
			_charge_crackle.emitting = false
		return
	var p: float = clampf(charge_ratio, 0.0, 1.0)
	var full: bool = charge_state == ChargeState.FULL
	var now_ms: int = Time.get_ticks_msec()
	var pulse: float = 0.5 + 0.5 * sin(now_ms * 0.011) if full else 0.0
	var col: Color = _charge_color_for(p)
	if _charge_orb != null:
		if not _charge_orb.visible:
			_charge_orb.visible = true
		var os: float = 0.07 + 0.22 * p + 0.02 * pulse
		_charge_orb.scale = Vector3(os, os, os)
	if _charge_orb_mat != null:
		_charge_orb_mat.albedo_color = Color(col.r, col.g, col.b, 0.72 + 0.22 * pulse)
		_charge_orb_mat.emission = col
		_charge_orb_mat.emission_energy_multiplier = 4.0 + 4.0 * p + 3.0 * pulse
	if _charge_orb_fx != null:
		_charge_orb_fx.set_shader_parameter(&"charge", p)
		_charge_orb_fx.set_shader_parameter(&"intensity", 1.6 + 1.0 * p + 0.4 * pulse)
	if _charge_crackle != null:
		var crackle_on: bool = p > 0.55
		if _charge_crackle.emitting != crackle_on:
			_charge_crackle.emitting = crackle_on
		_charge_crackle.amount_ratio = clampf((p - 0.55) / 0.45 + 0.3 * pulse, 0.2, 1.0)
		var cpm := _charge_crackle.process_material as ParticleProcessMaterial
		cpm.color = col
	if _charge_ring != null:
		if not _charge_ring.visible:
			_charge_ring.visible = true
		var crs: float = lerpf(0.42, 0.16, p) + 0.02 * pulse
		_charge_ring.scale = Vector3(crs, crs, crs)
		_charge_ring.rotation = Vector3(0.35 * p, float(now_ms) * 0.0045 * (1.0 + p), 0.0)
	if _charge_ring_mat != null:
		_charge_ring_mat.albedo_color = Color(col.r, col.g, col.b, 0.55 + 0.25 * pulse)
		_charge_ring_mat.emission = col
		_charge_ring_mat.emission_energy_multiplier = 3.0 + 3.0 * p + 2.0 * pulse
	if _charge_light != null:
		_charge_light.light_color = col
		_charge_light.light_energy = (1.0 + 3.2 * p) * (0.9 + 0.1 * pulse)
		_charge_light.omni_range = 4.5 + 4.0 * p
	if _charge_particles != null:
		if not _charge_particles.emitting:
			_charge_particles.restart()
			_charge_particles.emitting = true
		_charge_particles.amount_ratio = clampf(0.35 + 0.65 * p + 0.1 * pulse, 0.0, 1.0)
		_charge_particles.speed_scale = 0.8 + 1.5 * p + 0.3 * pulse


# ---------------------------------------------------------------------------
# High-jump charge VFX: persistent nodes anchored under the player's feet.
# ---------------------------------------------------------------------------

func _build_jump_charge_fx() -> void:
	# Ground energy ring that tightens and brightens as the jump charges.
	_jump_charge_ring_mat = EnergyFx.material(&"ground_ring", {
		"color": Color(0.35, 0.9, 1.0),
		"intensity": 2.0,
		"ring_width": 0.08,
		"fill": 0.2,
		"ring_pos": 0.85,
		"fade": 0.0,
	})
	var ring_plane := PlaneMesh.new()
	ring_plane.size = Vector2(2.2, 2.2)
	ring_plane.material = _jump_charge_ring_mat
	_jump_charge_ring = MeshInstance3D.new()
	_jump_charge_ring.name = "JumpChargeRing"
	_jump_charge_ring.mesh = ring_plane
	_jump_charge_ring.visible = false
	_jump_charge_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_jump_charge_ring)
	_jump_charge_ring.top_level = true
	_jump_charge_ring.global_position = global_position

	# Rising energy motes around the feet while charging.
	_jump_charge_particles = _make_jump_charge_particles()
	_jump_charge_particles.name = "JumpChargeParticles"
	_jump_charge_particles.position = Vector3(0.0, 0.08, 0.0)
	add_child(_jump_charge_particles)

	# Local glow growing around the feet.
	_jump_charge_light = OmniLight3D.new()
	_jump_charge_light.name = "JumpChargeLight"
	_jump_charge_light.light_color = Color(0.35, 0.9, 1.0)
	_jump_charge_light.light_energy = 0.0
	_jump_charge_light.omni_range = 5.0
	_jump_charge_light.omni_attenuation = 1.5
	_jump_charge_light.shadow_enabled = false
	_jump_charge_light.position = Vector3(0.0, 0.45, 0.0)
	add_child(_jump_charge_light)


func _make_jump_charge_particles() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 28
	p.lifetime = 0.45
	p.one_shot = false
	p.emitting = false
	p.local_coords = false
	p.randomness = 0.5
	p.fixed_fps = 0
	p.preprocess = 0.3
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_height = 0.04
	pm.emission_ring_radius = 0.95
	pm.emission_ring_inner_radius = 0.4
	pm.direction = Vector3.UP
	pm.spread = 16.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3(0.0, 3.0, 0.0)
	pm.scale_min = 0.35
	pm.scale_max = 0.85
	pm.color = Color(0.55, 0.88, 1.0, 0.9)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.8, 1.0])
	grad.colors = PackedColorArray([
		Color(0.4, 0.75, 1.0, 0.0),
		Color(0.55, 0.9, 1.0, 0.85),
		Color(1.0, 0.95, 0.85, 0.9),
		Color(1.0, 0.95, 0.85, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.7, 0.92, 1.0, 0.8)
	mat.albedo_texture = SoftParticleTexture.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.disable_receive_shadows = true
	quad.material = mat
	p.draw_pass_1 = quad
	return p


func _stop_jump_charge_fx() -> void:
	if _jump_charge_ring != null and _jump_charge_ring.visible:
		_jump_charge_ring.visible = false
	if _jump_charge_light != null and _jump_charge_light.light_energy > 0.0:
		_jump_charge_light.light_energy = 0.0
	if _jump_charge_particles != null and _jump_charge_particles.emitting:
		_jump_charge_particles.emitting = false


func _update_jump_charge_fx(_delta: float) -> void:
	var active: bool = (jump_charge_state == JumpChargeState.CHARGING or jump_charge_state == JumpChargeState.FULL) and not _dead and not _menu_return_requested
	if not active:
		_stop_jump_charge_fx()
		return
	var p: float = clampf(jump_charge_ratio, 0.0, 1.0)
	var full: bool = jump_charge_state == JumpChargeState.FULL
	var now_ms: int = Time.get_ticks_msec()
	var pulse: float = 0.5 + 0.5 * sin(now_ms * 0.012) if full else 0.0
	var col: Color = _charge_color_for(p)
	if _jump_charge_ring != null:
		if not _jump_charge_ring.visible:
			_jump_charge_ring.visible = true
		_jump_charge_ring.global_position = global_position + Vector3(0.0, 0.06, 0.0)
		var rs: float = lerpf(1.0, 0.8, p) + 0.03 * sin(now_ms * 0.011) + 0.025 * pulse
		_jump_charge_ring.scale = Vector3(rs, 1.0, rs)
	if _jump_charge_ring_mat != null:
		_jump_charge_ring_mat.set_shader_parameter(&"color", col)
		_jump_charge_ring_mat.set_shader_parameter(&"ring_pos", lerpf(0.84, 0.5, p) + 0.03 * pulse)
		_jump_charge_ring_mat.set_shader_parameter(&"ring_width", lerpf(0.045, 0.085, p) + 0.02 * pulse)
		_jump_charge_ring_mat.set_shader_parameter(&"fill", 0.06 + 0.2 * p)
		_jump_charge_ring_mat.set_shader_parameter(&"fade", 0.55 + 0.35 * p + 0.2 * pulse)
		_jump_charge_ring_mat.set_shader_parameter(&"intensity", 1.4 + 1.6 * p + 0.7 * pulse)
	if _jump_charge_light != null:
		_jump_charge_light.light_color = col
		_jump_charge_light.light_energy = (0.5 + 1.3 * p) * (0.9 + 0.1 * pulse)
		_jump_charge_light.omni_range = 3.5 + 2.0 * p
	if _jump_charge_particles != null:
		if not _jump_charge_particles.emitting:
			_jump_charge_particles.restart()
			_jump_charge_particles.emitting = true
		_jump_charge_particles.amount_ratio = clampf(0.35 + 0.65 * p + 0.15 * pulse, 0.0, 1.0)
		_jump_charge_particles.speed_scale = 0.8 + 1.4 * p + 0.35 * pulse
		var jpm := _jump_charge_particles.process_material as ParticleProcessMaterial
		if jpm != null:
			jpm.color = col


const LIP: float = 0.62 ## anything lower than this he just walks up
const LOW: float = 0.95 ## and this he goes over, if he keeps walking at it
var _blocked: float = 0.0
var _round_side: float = 0.0
var _bump := KinematicCollision3D.new()


## A kerb, a cable, a fallen panel: up on it without having to jump.
func _step_over(meant: Vector3, delta: float) -> void:
	if meant.length() < 0.8:
		return
	var on: Vector3 = meant.normalized() * maxf(meant.length() * delta, 0.10)
	if not test_move(global_transform, on, _bump) or _bump.get_normal().y > 0.6:
		return
	for up: float in [0.32, LIP]:
		if test_move(global_transform, Vector3.UP * up):
			return
		var over: Transform3D = global_transform.translated(Vector3.UP * up)
		if test_move(over, on):
			continue
		over = over.translated(on)
		if not test_move(over, Vector3.DOWN * up, _bump) or _bump.get_normal().y < 0.75:
			return
		var rise: float = up - _bump.get_travel().length()
		if rise > 0.03:
			global_position += Vector3.UP * (rise + 0.01)
			player_input.add_landing_dip(rise * 0.7) # the view comes up after him
		return


## Caught on the end of something: round it. Walking at something low: over it.
## Wedged so that he cannot go any way at all: out of there.
func _get_round(meant: Vector3, began: Vector3, delta: float, camera_x: Vector3, camera_z: Vector3) -> void:
	var speed: float = meant.length()
	var went: float = ((global_position - began) * Vector3(1, 0, 1)).length()
	if speed < 1.0 or went > speed * delta * 0.35:
		_blocked = maxf(0.0, _blocked - delta * 4.0)
		if _blocked <= 0.0:
			_round_side = 0.0
		return
	_blocked += delta
	var way: Vector3 = meant / speed
	var side: Vector3 = way.cross(Vector3.UP)
	for d: float in [0.3, 0.6]:
		for s: float in ([_round_side] if _round_side != 0.0 else [1.0, -1.0]):
			if test_move(global_transform, side * s * d) or test_move(global_transform.translated(side * s * d), way * 0.5):
				continue
			_round_side = s
			move_and_collide(side * s * minf(speed * delta * 0.8, d))
			return
	_round_side = 0.0
	if _blocked > 0.3:
		_try_start_mantle(camera_x, camera_z, LOW)
	if _blocked > 0.9 and not _mantle_active:
		_blocked = 0.0
		for i in 8:
			if not test_move(global_transform, Vector3.FORWARD.rotated(Vector3.UP, TAU * float(i) / 8.0) * 0.4):
				return # it is only a wall
		_recover_from_stuck()


func _try_start_mantle(camera_x: Vector3, camera_z: Vector3, most: float = MANTLE_MAX_RISE) -> void:
	if _dead or _mantle_active or not is_inside_tree():
		return
	var input_vec: Vector2 = player_input.motion
	if input_vec.length_squared() < 0.04:
		return
	# Match actual ground movement direction (WALK root motion is -target).
	var dir: Vector3 = -(camera_x * input_vec.x + camera_z * input_vec.y)
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		return
	dir = dir.normalized()
	var world: World3D = get_world_3d()
	if world == null:
		return
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	if space == null:
		return
	var exclude: Array[RID] = [get_rid()]
	var feet_y: float = global_position.y
	# Probe for a solid wall/ledge in front at shin/knee heights.
	var wall_hit: Dictionary = {}
	for probe_h in [0.28, 0.85]:
		var from: Vector3 = global_position + Vector3(0.0, probe_h, 0.0) + dir * 0.05
		var to: Vector3 = global_position + Vector3(0.0, probe_h, 0.0) + dir * MANTLE_PROBE_DIST
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, exclude))
		if not hit.is_empty():
			var col: Variant = hit.get("collider")
			if col is StaticBody3D:
				wall_hit = hit
				break
	if wall_hit.is_empty():
		return
	var hit_pos: Variant = wall_hit.get("position", global_position)
	if not (hit_pos is Vector3):
		return
	var wall_dist: float = Vector2((hit_pos as Vector3).x - global_position.x, (hit_pos as Vector3).z - global_position.z).length()
	if wall_dist < 0.05 or wall_dist > MANTLE_PROBE_DIST:
		return
	var forward_dist: float = wall_dist + MANTLE_FORWARD_PAST
	var probe_xz: Vector3 = global_position + dir * forward_dist
	var top_from := Vector3(probe_xz.x, feet_y + MANTLE_MAX_RISE + 0.35, probe_xz.z)
	var top_to := Vector3(probe_xz.x, feet_y - 0.25, probe_xz.z)
	var top_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(top_from, top_to, 1, exclude))
	if top_hit.is_empty():
		return
	var top_col: Variant = top_hit.get("collider")
	if not (top_col is StaticBody3D):
		return
	var top_pos_val: Variant = top_hit.get("position", Vector3.ZERO)
	var top_normal_val: Variant = top_hit.get("normal", Vector3.UP)
	if not (top_pos_val is Vector3) or not (top_normal_val is Vector3):
		return
	var top_y: float = (top_pos_val as Vector3).y
	var top_normal: Vector3 = top_normal_val as Vector3
	if top_normal.y < 0.72:
		return
	var rise: float = top_y - feet_y
	if rise < MANTLE_MIN_RISE or rise > most:
		return
	# Ensure headroom above the landing spot.
	var head_from := Vector3(probe_xz.x, top_y + 0.12, probe_xz.z)
	var head_to := head_from + Vector3(0.0, 2.1, 0.0)
	var head_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(head_from, head_to, 1, exclude))
	if not head_hit.is_empty():
		return
	_mantle_support = top_col
	_mantle_active = true
	_mantle_t = 0.0
	_mantle_duration = MANTLE_DURATION
	_mantle_start = global_position
	_mantle_end = Vector3(probe_xz.x, top_y + 0.035, probe_xz.z)
	velocity = Vector3.ZERO
	_knockback_velocity = Vector3.ZERO
	player_input.jumping = false
	_jump_buffer_t = 0.0
	_air_jump_power = 0.0
	_cancel_jump_charge()
	airborne_time = 0.0


func _update_mantle(delta: float) -> void:
	if not is_instance_valid(_mantle_support) or not _mantle_support.is_inside_tree() or not _mantle_support.get_collision_layer_value(1):
		_mantle_active = false
		velocity = Vector3.ZERO
		return
	_mantle_t += delta
	var k: float = clampf(_mantle_t / maxf(_mantle_duration, 0.01), 0.0, 1.0)
	var prev: Vector3 = global_position
	var next: Vector3
	# Two-stage vault arc: rise vertically just clear of the ledge first (so
	# the capsule never clips through the rack corner), then glide forward
	# onto the top and settle. Both stages use smoothstep for zero velocity at
	# the joins, so there is no pop or overshoot.
	const LIFT_FRAC: float = 0.58
	const CLEARANCE: float = 0.065
	var y_high: float = _mantle_end.y + CLEARANCE
	if k < LIFT_FRAC:
		var k1: float = k / LIFT_FRAC
		var e1: float = k1 * k1 * (3.0 - 2.0 * k1)
		next = Vector3(_mantle_start.x, lerpf(_mantle_start.y, y_high, e1), _mantle_start.z)
		next.y += sin(k1 * PI) * 0.02
	else:
		var k2: float = (k - LIFT_FRAC) / (1.0 - LIFT_FRAC)
		var e2: float = k2 * k2 * (3.0 - 2.0 * k2)
		var xz: Vector2 = Vector2(_mantle_start.x, _mantle_start.z).lerp(Vector2(_mantle_end.x, _mantle_end.z), e2)
		next = Vector3(xz.x, lerpf(y_high, _mantle_end.y, e2), xz.y)
	global_position = next
	velocity = (next - prev) / maxf(delta, 0.0001)
	_apply_model_visual_basis(delta)
	if k >= 1.0:
		_mantle_active = false
		_mantle_t = 0.0
		global_position = _mantle_end
		velocity = Vector3.ZERO
		airborne_time = 0.0
		_coyote_t = COYOTE_TIME
		_land_squash = 0.0
		gait.give(0.8)
		_emit_footstep(1.8, true)
		if player_input.has_method(&"add_landing_dip"):
			player_input.add_landing_dip(0.06)


# ---------------------------------------------------------------------------
# Charged high-jump rocket thruster fire FX (persistent pooled nodes).
# ---------------------------------------------------------------------------

func _build_jump_flight_fx() -> void:
	var flames := GPUParticles3D.new()
	flames.name = "JumpThrusterFlames"
	flames.amount = 96
	flames.lifetime = 0.22
	flames.one_shot = false
	flames.explosiveness = 0.0
	flames.randomness = 0.35
	flames.local_coords = false
	flames.emitting = false
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flames.position = Vector3(0.0, 0.20, 0.0)
	var pm := ParticleProcessMaterial.new()
	# Ring emission around both legs/thrusters so jets read as twin rocket
	# flames from behind instead of one small puff hidden by the torso.
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_height = 0.06
	pm.emission_ring_radius = 0.20
	pm.emission_ring_inner_radius = 0.10
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.spread = 5.0
	pm.initial_velocity_min = 8.0
	pm.initial_velocity_max = 14.0
	pm.gravity = Vector3(0.0, 1.2, 0.0)
	pm.damping_min = 1.4
	pm.damping_max = 2.8
	pm.scale_min = 0.6
	pm.scale_max = 1.55
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 0.82, 1.0])
	grad.colors = PackedColorArray([
		Color(0.86, 0.96, 1.0, 0.95),
		Color(0.45, 0.78, 1.0, 0.8),
		Color(0.16, 0.46, 1.0, 0.5),
		Color(0.06, 0.18, 0.5, 0.2),
		Color(0.02, 0.06, 0.2, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	flames.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.20, 0.20)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.75, 0.90, 1.0, 0.9)
	mat.albedo_texture = SoftParticleTexture.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.disable_receive_shadows = true
	quad.material = mat
	flames.draw_pass_1 = quad
	add_child(flames)
	_jump_flame_particles = flames

	# World-space ember/smoke trail left behind along the flight path.
	var trail := GPUParticles3D.new()
	trail.name = "JumpThrusterTrail"
	trail.amount = 64
	trail.lifetime = 0.42
	trail.one_shot = false
	trail.explosiveness = 0.0
	trail.randomness = 0.6
	trail.local_coords = false
	trail.emitting = false
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.position = Vector3(0.0, 0.42, 0.0)
	var tpm := ParticleProcessMaterial.new()
	tpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	tpm.emission_sphere_radius = 0.28
	tpm.direction = Vector3(0.0, 0.2, 0.0)
	tpm.spread = 180.0
	tpm.initial_velocity_min = 0.1
	tpm.initial_velocity_max = 0.5
	tpm.gravity = Vector3(0.0, 0.55, 0.0)
	tpm.damping_min = 0.6
	tpm.damping_max = 1.2
	tpm.scale_min = 0.45
	tpm.scale_max = 1.0
	var tgrad := Gradient.new()
	tgrad.offsets = PackedFloat32Array([0.0, 0.2, 0.6, 1.0])
	tgrad.colors = PackedColorArray([
		Color(0.68, 0.88, 1.0, 0.20),
		Color(0.28, 0.58, 1.0, 0.16),
		Color(0.10, 0.30, 0.8, 0.08),
		Color(0.02, 0.08, 0.3, 0.0),
	])
	var tramp := GradientTexture1D.new()
	tramp.gradient = tgrad
	tpm.color_ramp = tramp
	trail.process_material = tpm
	var tquad := QuadMesh.new()
	tquad.size = Vector2(0.24, 0.24)
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	tmat.billboard_keep_scale = true
	tmat.vertex_color_use_as_albedo = true
	tmat.albedo_color = Color(0.6, 0.82, 1.0, 0.62)
	tmat.albedo_texture = SoftParticleTexture.get_texture()
	tmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tmat.disable_receive_shadows = true
	tquad.material = tmat
	trail.draw_pass_1 = tquad
	add_child(trail)
	_jump_trail_particles = trail

	_jump_flame_light = OmniLight3D.new()
	_jump_flame_light.name = "JumpThrusterLight"
	_jump_flame_light.light_color = Color(0.36, 0.68, 1.0)
	_jump_flame_light.light_energy = 0.0
	_jump_flame_light.omni_range = 8.5
	_jump_flame_light.omni_attenuation = 1.4
	_jump_flame_light.shadow_enabled = false
	_jump_flame_light.position = Vector3(0.0, 0.45, 0.0)
	add_child(_jump_flame_light)


func _update_jump_flight_fx(_delta: float) -> void:
	# Only while it lifts him: falling through his own fire looked wrong.
	var active: bool = _jump_flight_t > 0.0 and velocity.y > 0.5 and not _dead and not _menu_return_requested
	if _jump_flame_particles != null:
		if active:
			if not _jump_flame_particles.emitting:
				_jump_flame_particles.restart()
				_jump_flame_particles.emitting = true
			_jump_flame_particles.amount_ratio = clampf(0.55 + 0.45 * _air_jump_power, 0.3, 1.0)
		elif _jump_flame_particles.emitting:
			_jump_flame_particles.emitting = false
	if _jump_trail_particles != null:
		if active:
			if not _jump_trail_particles.emitting:
				_jump_trail_particles.restart()
				_jump_trail_particles.emitting = true
			_jump_trail_particles.amount_ratio = clampf(0.5 + 0.4 * _air_jump_power, 0.3, 1.0)
		elif _jump_trail_particles.emitting:
			_jump_trail_particles.emitting = false
	if _jump_flame_light != null:
		if active:
			_jump_flame_light.light_energy = 3.0 + 1.6 * _air_jump_power
			_jump_flame_light.omni_range = 8.4 + 3.0 * _air_jump_power
		elif _jump_flame_light.light_energy > 0.0:
			_jump_flame_light.light_energy = move_toward(_jump_flame_light.light_energy, 0.0, _delta * 18.0)


## Updates the fall-respawn point (e.g. after entering the original-world map)
## so falling out never teleports the player back to a previous world.
## Up again where you stand, without going back to the menu.
func revive(grace: float = 2.5) -> void:
	if _fall != null:
		_fall.queue_free()
		_fall = null
	if _eye_mat != null:
		_eye_mat.emission_energy_multiplier = _eye_rest
	_dead = false
	_landed_with = Vector3.ZERO
	_reel_t = -1.0
	_reel.call(&"stop")
	_death_timer = 0.0
	_damage_flash = 0.0
	velocity = Vector3.ZERO
	motion = Vector2.ZERO
	left_mag.fill()
	right_mag.fill()
	health = max_health
	_invulnerability = maxf(_invulnerability, grace)
	if _death_root != null:
		_death_root.visible = false
		_death_label.text = "PACE OFFLINE\nRETURNING TO MENU"
	_update_health_hud()


func set_respawn_position(pos: Vector3) -> void:
	initial_position = pos
	_last_safe_position = pos
	_last_safe_valid = true
	_stuck_t = 0.0
	_stuck_has_anchor = false


## Safety net for wedged/clipped jumping: if airborne and making essentially
## no progress for over a second (e.g. caught inside station geometry or a
## ceiling), gently return to the last safe ground spot in the current world.
func _update_stuck_safety(delta: float) -> void:
	if _dead or _menu_return_requested or _mantle_active:
		_stuck_t = 0.0
		_stuck_has_anchor = false
		_stuck_overlap_t = 0.0
		return
	# Deep-overlap probe (catches being wedged in walls/floors even while grounded).
	_stuck_overlap_cd -= delta
	if _stuck_overlap_cd <= 0.0:
		_stuck_overlap_cd = 0.15
		if _is_embedded_in_geometry():
			_stuck_overlap_t += 0.15
			if _stuck_overlap_t >= 0.45:
				_recover_from_stuck()
				return
		else:
			_stuck_overlap_t = 0.0
	if is_on_floor():
		_stuck_t = 0.0
		_stuck_has_anchor = false
		return
	if not _stuck_has_anchor:
		_stuck_anchor = global_position
		_stuck_has_anchor = true
		_stuck_t = 0.0
		return
	if global_position.distance_to(_stuck_anchor) > 0.35:
		_stuck_anchor = global_position
		_stuck_t = 0.0
		return
	_stuck_t += delta
	if _stuck_t >= STUCK_RECOVERY_TIME:
		_recover_from_stuck()


func _is_embedded_in_geometry() -> bool:
	if not is_inside_tree() or not is_physics_processing():
		return false
	var world: World3D = get_world_3d()
	if world == null:
		return false
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	if space == null:
		return false
	var probe := CapsuleShape3D.new()
	probe.radius = 0.28
	probe.height = 1.5
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0.0, 0.86, 0.0))
	query.collision_mask = 1
	query.exclude = [get_rid()]
	return not space.intersect_shape(query, 2).is_empty()


func _recover_from_stuck() -> void:
	_stuck_t = 0.0
	_stuck_has_anchor = false
	_stuck_overlap_t = 0.0
	_stuck_overlap_cd = 0.0
	var target: Vector3 = _last_safe_position if _last_safe_valid else initial_position
	if target.distance_to(global_position) < 0.5:
		target.y += 0.65
	_cancel_charge(false)
	_cancel_jump_charge()
	_jump_flight_t = 0.0
	_jump_flight_speed = 0.0
	_jump_charge_dir = Vector3.ZERO
	_mantle_active = false
	if player_input != null:
		player_input.jumping = false
	_jump_buffer_t = 0.0
	velocity = Vector3.ZERO
	_knockback_velocity = Vector3.ZERO
	motion = Vector2.ZERO
	global_position = target
	if has_method(&"reset_physics_interpolation"):
		reset_physics_interpolation()
	_invulnerability = maxf(_invulnerability, 0.25)


## Still when he stands, and lit when he speaks.
func _find_poise() -> void:
	var ap := player_model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null:
		(load("res://effects_shared/poise.gd") as Script).call(&"settle", ap)
	var body := player_model.find_child("AndroidBody", true, false) as MeshInstance3D
	if body != null:
		var v: Node = (load("res://player/voice_light.gd") as Script).new()
		add_child(v)
		v.call(&"setup", body)


## An edge of light on him where there is none in the room.
func set_edge(k: float) -> void:
	var body := player_model.find_child("AndroidBody", true, false) as MeshInstance3D
	if body != null:
		for i in 2:
			(body.get_surface_override_material(i) as ShaderMaterial).set_shader_parameter(&"rim_energy", k)
