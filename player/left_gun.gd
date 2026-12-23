extends Node3D
## The other arm. Tap for a shot, hold to charge, the same as the right one and
## at the same time as it. Its own clock, its own light.

const EnergyFx = preload("res://effects_shared/energy_fx.gd")
const BulletScene: PackedScene = preload("res://player/bullet/bullet.tscn")

enum S { IDLE, PRESSED, CHARGING }

var state: S = S.IDLE
var ratio: float = 0.0
var weight: float = 0.0 ## how much of the arm this owns
var latched: bool = false
var _hold: float = 0.0
var _cool: float = 0.0
var _linger: float = 0.0
var _tap: float = 0.0 ## a shot asked for, not yet fired
var _heavy: float = 0.0
var _heavy_ratio: float = 0.0
var _flash_t: float = 0.0
var _full: bool = false
var _player: Player
var _tip: Node3D
var _orb: MeshInstance3D
var _orb_fx: ShaderMaterial
var _flash: MeshInstance3D
var _flash_fx: ShaderMaterial
var _motes: GPUParticles3D
var _light: OmniLight3D
var _muzzle: Node3D
var recoil: float = 0.0


func setup(p: Player, skel: Skeleton3D) -> void:
	_player = p
	var hand := BoneAttachment3D.new()
	hand.name = "LeftGunBone"
	hand.bone_name = "hand.L"
	skel.add_child(hand)
	_tip = Node3D.new()
	_tip.position = Vector3(0, 0.4, 0)
	hand.add_child(_tip)
	_orb_fx = EnergyFx.material(&"orb", {"intensity": 2.4, "color_a": Color(0.20, 0.55, 1.0), "color_b": Color(0.62, 0.84, 1.0)})
	_orb = _ball(_orb_fx)
	_flash_fx = EnergyFx.material(&"orb", {"intensity": 1.8, "charge": 1.0, "color_b": Color(0.50, 0.78, 1.0)})
	_flash = _ball(_flash_fx)
	_muzzle = (load("res://player/muzzle.gd") as Script).new()
	_tip.add_child(_muzzle)
	_motes = p._make_charge_particles()
	_tip.add_child(_motes)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.42, 0.76, 1.0)
	_light.light_energy = 0.0
	_light.omni_range = 7.0
	_tip.add_child(_light)


func _ball(m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 18
	s.rings = 9
	mi.mesh = s
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	_tip.add_child(mi)
	return mi


func drop() -> void:
	latched = _player.player_input.left_shooting
	state = S.IDLE
	ratio = 0.0
	_tap = 0.0
	_heavy = 0.0
	_hush()


func tick(delta: float) -> void:
	var held: bool = _player.player_input.left_shooting and not _player.player_input.scripted
	_cool = maxf(0.0, _cool - delta)
	_tap = maxf(0.0, _tap - delta)
	_heavy = maxf(0.0, _heavy - delta)
	if latched:
		latched = held
		held = false
	match state:
		S.IDLE:
			if held:
				state = S.PRESSED
				_hold = 0.0
		S.PRESSED:
			_hold += delta
			if not held:
				state = S.IDLE
				_tap = Player.TAP_BUFFER_TIME
			elif _hold >= Player.TAP_WINDOW:
				state = S.CHARGING
				ratio = 0.0
				_full = false
				_player._begin_charge_feedback()
		S.CHARGING:
			ratio = minf(1.0, ratio + delta / Player.CHARGE_TIME)
			if ratio >= 1.0 and not _full:
				_full = true
				_player._on_charge_reached_full()
			if not held:
				state = S.IDLE
				_heavy = Player.CHARGE_RELEASE_BUFFER
				_heavy_ratio = ratio
				ratio = 0.0
				_hush()
	if state != S.IDLE or _tap > 0.0 or _heavy > 0.0:
		_linger = Player.GUN_LINGER_TIME
	else:
		_linger = maxf(0.0, _linger - delta)
	weight = move_toward(lerpf(weight, 1.0 if _linger > 0.0 else 0.0, 1.0 - exp(-(30.0 if _linger > 0.0 else 9.0) * delta)), 1.0 if _linger > 0.0 else 0.0, delta * 0.4)
	if _cool <= 0.0 and weight > 0.72:
		if _heavy > 0.0:
			_heavy = 0.0
			_fire(_heavy_ratio, _player.get_charged_hits(_heavy_ratio))
		elif _tap > 0.0:
			_tap = 0.0
			_fire(0.0, 1)


func _fire(r: float, hits: int) -> void:
	var pad: PlayerInputSynchronizer = _player.player_input
	var from: Vector3 = _tip.global_position
	var way: Vector3 = pad.shoot_target - from
	way = way.normalized() if way.length_squared() > 0.0001 else -pad.camera_camera.global_basis.z
	if not pad.aiming and not pad.is_locked_on():
		way = _player._apply_hip_fire_spread(way, 1.0 - 0.8 * r if hits > 1 else 1.0)
	var b: CharacterBody3D = BulletScene.instantiate()
	b.set("shooter", _player)
	b.set("player_owned", true)
	if hits > 1:
		b.set("charge_hits", hits)
		b.set("charge_ratio", r)
		b.set("heavy", hits >= 4)
	_player.get_parent().add_child(b, true)
	b.global_position = from
	b.look_at(from + way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT)
	b.add_collision_exception_with(_player)
	_cool = Player.FIRE_INTERVAL
	_flash_t = 0.12 + 0.12 * r
	_muzzle.call(&"fire", r)
	recoil = 0.55 + 0.45 * r
	_player.kick_body(-1.0, r)
	_heavy_ratio = r
	_player._play_sfx(&"player_shoot", 7.0 + 3.0 * r, (0.60 if hits > 1 else 0.92) + randf_range(-0.03, 0.03))
	if hits >= 4:
		_player._play_sfx(&"laser_fire", -12.0 + 5.0 * r, 0.86)
	_player.add_camera_shake_trauma(0.16 + 0.34 * r)
	pad.camera_camera.call(&"kick", 0.010 + 0.022 * r)
	pad.add_fov_kick(-1.8 - 1.6 * r)
	if _player._hip_reticle != null and _player._hip_reticle.has_method(&"pulse"):
		_player._hip_reticle.call(&"pulse", 0.8 + 0.5 * r)


func _hush() -> void:
	_orb.visible = false
	_motes.emitting = false


func _process(delta: float) -> void:
	if _player == null:
		return
	var on: bool = state == S.CHARGING and not _player._dead
	_orb.visible = on
	if _motes.emitting != on:
		_motes.emitting = on
	if on:
		_orb.scale = Vector3.ONE * (0.07 + 0.22 * ratio + (0.02 * sin(Time.get_ticks_msec() * 0.011) if _full else 0.0))
		_orb_fx.set_shader_parameter(&"charge", ratio)
		_orb_fx.set_shader_parameter(&"intensity", 1.6 + 1.0 * ratio)
	_flash_t = maxf(0.0, _flash_t - delta)
	recoil *= exp(-13.0 * delta)
	_flash.visible = _flash_t > 0.0 and _heavy_ratio > 0.0
	if _flash.visible:
		_flash.scale = Vector3.ONE * (0.24 + 0.4 * _heavy_ratio)
		_flash_fx.set_shader_parameter(&"fade", clampf(_flash_t / 0.12, 0.0, 1.0))
	_light.light_energy = (1.0 + 3.0 * ratio if on else 0.0) + 22.0 * _flash_t
