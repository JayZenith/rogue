extends Node3D
## The other arm. Held, it keeps shooting, at the same time as the right one.
## Its own clock, its own light.

const EnergyFx = preload("res://effects_shared/energy_fx.gd")
const Magazine = preload("res://player/magazine.gd")
const BulletScene: PackedScene = preload("res://player/bullet/bullet.tscn")

var weight: float = 0.0 ## how much of the arm this owns
var _cool: float = 0.0
var _linger: float = 0.0
var _tap: float = 0.0 ## a shot asked for, not yet fired
var _heavy_ratio: float = 0.0
var _flash_t: float = 0.0
var _player: Player
var _tip: Node3D
var _flash: MeshInstance3D
var _flash_fx: ShaderMaterial
var _light: OmniLight3D
var _muzzle: Node3D
var recoil: float = 0.0
var ch: float = 0.0 ## how built the big one is, 0..1
var charging: bool = false
var _ch_t: float = -1.0 ## how long it has been held
var _ch_shut: bool = false ## let go of it first
var _ch_full: bool = false
var _ch_go: float = 0.0 ## let go: it leaves as soon as the arm is up
var _ch_was: float = 0.0


func setup(p: Player, skel: Skeleton3D) -> void:
	_player = p
	var hand := BoneAttachment3D.new()
	hand.name = "LeftGunBone"
	hand.bone_name = "hand.L"
	skel.add_child(hand)
	_tip = Node3D.new()
	_tip.position = Vector3(0, 0.4, 0)
	hand.add_child(_tip)
	_flash_fx = EnergyFx.material(&"orb", {"intensity": 1.8, "charge": 1.0, "color_b": Color(0.50, 0.78, 1.0)})
	_flash = _ball(_flash_fx)
	_muzzle = (load("res://player/muzzle.gd") as Script).new()
	_tip.add_child(_muzzle)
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


## Its arm is up.
func busy() -> bool:
	return _linger > 0.12


## The other one has just gone: this one waits its turn.
func hold_off(secs: float) -> void:
	_cool = maxf(_cool, secs)


func drop() -> void:
	_tap = 0.0
	_ch_go = 0.0
	_let_go()
	_ch_shut = _player.player_input.charging


func _let_go() -> void:
	ch = 0.0
	charging = false
	_ch_t = -1.0
	_ch_full = false


## The same as the other arm's: held, it builds; let go, it goes.
func _build(delta: float, able: bool) -> void:
	var held: bool = _player.player_input.charging and not _player.player_input.scripted
	if not held:
		_ch_shut = false
		if charging:
			_ch_was = ch
			_ch_go = Player.CHARGE_RELEASE_BUFFER
		elif _ch_t >= 0.0 and able:
			_tap = Player.TAP_BUFFER_TIME
		_let_go()
		return
	if _ch_shut or not able:
		_let_go()
		return
	_ch_t = maxf(_ch_t, 0.0) + delta
	if _ch_t < Player.TAP_WINDOW:
		return
	if not charging:
		charging = true
		_player._begin_charge_feedback()
	ch = minf(1.0, ch + delta / maxf(Player.CHARGE_TIME, 0.01))
	if ch >= 1.0 and not _ch_full:
		_ch_full = true
		_player._on_charge_reached_full()


func tick(delta: float) -> void:
	var held: bool = _player.player_input.left_shooting and not _player.player_input.scripted
	_cool = maxf(0.0, _cool - delta)
	_tap = maxf(0.0, _tap - delta)
	# Whatever the right arm is doing, this one reloads and fires by itself.
	var mag: Magazine = _player.left_mag
	var able: bool = mag.can() and not _player.reload.on(0)
	_build(delta, able)
	_ch_go = maxf(0.0, _ch_go - delta)
	var asked: bool = _player.player_input.left_asked > 0.0
	_player.player_input.left_asked = 0.0
	if (asked or held and _cool <= 0.0) and able and not charging and _ch_go <= 0.0:
		_tap = Player.TAP_BUFFER_TIME
	if not able:
		_tap = 0.0
	if held and able or _tap > 0.0 or charging or _ch_go > 0.0:
		_linger = Player.GUN_LINGER_TIME
	else:
		_linger = maxf(0.0, (minf(_linger, 0.1) if _player.reload.on(0) else _linger) - delta)
	weight = move_toward(lerpf(weight, 1.0 if _linger > 0.0 else 0.0, 1.0 - exp(-(30.0 if _linger > 0.0 else 9.0) * delta)), 1.0 if _linger > 0.0 else 0.0, delta * 0.4)
	if _cool <= 0.0 and weight > 0.96:
		if _ch_go > 0.0 and able:
			_ch_go = 0.0
			_tap = 0.0
			_fire(_ch_was, _player.get_charged_hits(_ch_was))
			_player._take(mag, Player.CHARGE_COSTS)
		elif _tap > 0.0 and not charging:
			_tap = 0.0
			_fire(0.0, 1)
			_player._take(mag, 1)


func _fire(r: float, hits: int) -> void:
	var pad: PlayerInputSynchronizer = _player.player_input
	var from: Vector3 = _tip.global_position
	var way: Vector3 = pad.shoot_target - from
	way = way.normalized() if way.length_squared() > 0.0001 else -pad.camera_camera.global_basis.z
	var steady: float = _player.steady()
	if steady < 1.0:
		way = _player._apply_hip_fire_spread(way, 5.0)
	elif not pad.aiming and not pad.is_locked_on():
		way = _player._apply_hip_fire_spread(way, 1.0 - 0.8 * r if hits > 1 else 1.0)
	var b: CharacterBody3D = BulletScene.instantiate()
	b.set("shooter", _player)
	b.set("player_owned", true)
	b.set("held", steady)
	if hits > 1:
		b.set("charge_hits", hits)
		b.set("charge_ratio", r)
		b.set("heavy", hits >= 4)
	_player.get_parent().add_child(b, true)
	b.global_position = from
	b.look_at(from + way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT)
	b.add_collision_exception_with(_player)
	_cool = Player.FIRE_LEFT
	_player.fire_cooldown.start(maxf(_player.fire_cooldown.time_left, Player.FIRE_APART))
	_player._steam_of(0).puff(r)
	_flash_t = 0.12 + 0.12 * r
	_muzzle.call(&"fire", r)
	recoil = 1.0 + 0.35 * r if hits > 1 else 0.6
	_player.kick_body(-1.0, r)
	_heavy_ratio = r
	_player._play_sfx(&"player_shoot", 7.0 + 3.0 * r if hits > 1 else 4.0, (0.60 if hits > 1 else 0.76) + randf_range(-0.03, 0.03))
	if hits >= 4:
		_player._play_sfx(&"laser_fire", -12.0 + 5.0 * r, 0.86)
	_player._play_sfx(&"guns_home", -12.0 if hits > 1 else -16.0, 0.75)
	_player.add_camera_shake_trauma(0.12 + 0.34 * r if hits > 1 else 0.04)
	pad.camera_camera.call(&"kick", 0.010 + 0.022 * r if hits > 1 else 0.005)
	pad.add_fov_kick(-1.8 - 1.6 * r if hits > 1 else -0.8)
	if _player._hip_reticle != null and _player._hip_reticle.has_method(&"pulse"):
		_player._hip_reticle.call(&"pulse", 0.8 + 0.5 * r)


func _process(delta: float) -> void:
	if _player == null:
		return
	_flash_t = maxf(0.0, _flash_t - delta)
	recoil *= exp(-8.5 * delta)
	_flash.visible = _flash_t > 0.0 and _heavy_ratio > 0.0 or charging
	if charging:
		var beat: float = 0.02 * sin(Time.get_ticks_msec() * 0.011) if ch >= 1.0 else 0.0
		_flash.scale = Vector3.ONE * (0.07 + 0.22 * ch + beat)
		_flash_fx.set_shader_parameter(&"fade", 1.0)
	elif _flash.visible:
		_flash.scale = Vector3.ONE * (0.24 + 0.4 * _heavy_ratio)
		_flash_fx.set_shader_parameter(&"fade", clampf(_flash_t / 0.12, 0.0, 1.0))
	_light.light_energy = maxf(22.0 * _flash_t, (1.0 + 3.2 * ch) if charging else 0.0)
