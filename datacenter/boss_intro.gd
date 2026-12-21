extends Node3D
## The Warden's entrance: the hall goes black, it hauls itself out of the core,
## its eyes open, it roars and walks out. Then the view drops to the player, who
## backs away as it walks up to them. Owns the cinematic camera and drives
## `dark` (0 = normal alarm lighting, 1 = blackout), which the datacenter reads.
## Jump, shoot or Escape skips the camera; the boss carries on regardless.

const BossScript = preload("res://datacenter/datacenter_boss.gd")
const BACK_AWAY: float = BossScript.RISE_TIME + BossScript.RISE_HOLD
const HANDBACK: float = BACK_AWAY + BossScript.STEP_OUT_TIME - 0.15
## Where the fight opens: this far from where it stops, looking up at it.
const FACE_OFF: float = 18.5
const BACK_UP: float = 7.5
const SKIP_AFTER: float = 1.0

var dark: float = 0.0
var flare: float = 0.0
var active: bool = false

var _boss: Node3D
var _player: Node3D
var _origin: Vector3
var _cam: Camera3D
var _prev_cam: Camera3D
var _bars: Array[ColorRect] = []
var _bar_layer: CanvasLayer
var _hidden: Array[CanvasLayer] = []
var _player_mode: ProcessMode = PROCESS_MODE_INHERIT
var _watching: bool = false
var _t: float = 0.0
var _shake: float = 0.0
var _beats: Array = []
var _pit: OmniLight3D
var _steam: GPUParticles3D
var _debris: Node
var _backing: bool = false
var _placed: bool = false


func start(boss: Node3D, player: Node3D, origin: Vector3, debris: Node) -> void:
	_boss = boss
	_player = player
	_origin = origin
	_debris = debris
	active = true
	boss.connect(&"stomped", _on_stomped)
	_pit = OmniLight3D.new()
	_pit.light_color = Color(1.0, 0.10, 0.04)
	_pit.light_energy = 0.0
	_pit.omni_range = 34.0
	_pit.position = origin + Vector3(0, 2.0, 0)
	add_child(_pit)
	_build_steam()
	_beats = [
		[0.0, func() -> void: _sound("sfx/core_destroy.wav", -9.0, 0.7)],
		[BossScript.BLACKOUT_TIME, func() -> void: _heave(0.5)],
		[BossScript.BLACKOUT_TIME + 1.4, func() -> void: _heave(0.6)],
		[BossScript.BLACKOUT_TIME + 2.8, func() -> void: _heave(0.75)],
		[BossScript.EYES_TIME, func() -> void: _sound("sfx/warden_croak2.wav", 6.0, 0.8)],
		[BossScript.ROAR_TIME, _roar],
	]
	if DisplayServer.get_name() != "headless" and player != null and get_viewport().get_camera_3d() != null:
		_begin_camera()


func _begin_camera() -> void:
	_watching = true
	_prev_cam = get_viewport().get_camera_3d()
	_cam = Camera3D.new()
	_cam.far = 400.0
	add_child(_cam)
	_cam.make_current()
	_player_mode = _player.process_mode
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var layer := n as CanvasLayer
		if layer.visible and layer.name != &"OverclockFX":
			layer.visible = false
			_hidden.append(layer)
	_bar_layer = CanvasLayer.new()
	_bar_layer.layer = 90
	add_child(_bar_layer)
	for i in 2:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = float(i)
		bar.anchor_bottom = float(i)
		_bar_layer.add_child(bar)
		_bars.append(bar)


## Hands view and controls back. Safe to call twice, and on teardown.
func _end_camera() -> void:
	if not _watching:
		return
	_watching = false
	if not _backing:
		_place_player(FACE_OFF)
		_to_player_view()
	_backing = false
	if is_instance_valid(_player):
		_pad().set(&"scripted", false)
	for layer in _hidden:
		if is_instance_valid(layer):
			layer.visible = true
	_hidden.clear()
	_bar_layer.queue_free()


func _pad() -> Node:
	return _player.get(&"player_input")


## Stands the player in the nave facing it, `gap` metres from where it will stop.
func _place_player(gap: float) -> void:
	if not is_instance_valid(_player) or _player.get(&"_dead") == true:
		return
	_player.global_position = _origin + Vector3(0.0, 0.1, BossScript.STEP_OUT_DISTANCE + gap)
	(_player as CharacterBody3D).velocity = Vector3.ZERO
	var pi: Node = _pad()
	pi.call(&"clear_lock_on")
	pi.set(&"scripted", true)
	pi.set(&"lock_point", _look_at())
	# Settle the damped camera before it is on screen.
	for i in 90:
		pi.call(&"_track_lock_camera", 1.0 / 60.0)


## High enough to have to look up at it, low enough to keep its feet in the frame.
func _look_at() -> Vector3:
	var head: Vector3 = (_boss.get(&"_head") as Node3D).global_position
	# Framed off to one side so the player does not stand in front of it.
	var aside: float = -6.0 * (1.0 - smoothstep(HANDBACK - 1.0, HANDBACK - 0.1, _t))
	return Vector3(head.x * 0.4 + aside, clampf(head.y * 0.56, 4.0, 17.0), head.z)


func _to_player_view() -> void:
	if is_instance_valid(_player):
		_player.process_mode = _player_mode
	if is_instance_valid(_prev_cam) and _prev_cam.is_inside_tree():
		_prev_cam.make_current()
	_cam.queue_free()


## Your eyes again, but your feet are already moving.
func _back_away() -> void:
	var pi: Node = _pad()
	var gap: float = _player.global_position.z - _origin.z - BossScript.STEP_OUT_DISTANCE
	pi.set(&"scripted_motion", Vector2(0.0, 0.62) if gap < FACE_OFF else Vector2.ZERO)
	pi.set(&"lock_point", _look_at())


func _exit_tree() -> void:
	_end_camera()


func _unhandled_input(event: InputEvent) -> void:
	if _watching and _t > SKIP_AFTER and (event.is_action_pressed(&"jump") or event.is_action_pressed(&"shoot") or event.is_action_pressed(&"ui_cancel")):
		get_viewport().set_input_as_handled()
		_end_camera()


func _process(delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(_boss):
		_finish()
		return
	_t = _boss.get(&"_emerge_t")
	while not _beats.is_empty() and _t >= _beats[0][0]:
		(_beats.pop_front()[1] as Callable).call()
	# Black until the roar, which slams every alarm on at once.
	dark = smoothstep(0.25, 1.1, _t) if _t < BossScript.ROAR_TIME else 0.0
	flare *= exp(-1.6 * delta)
	var climb: float = smoothstep(BossScript.BLACKOUT_TIME - 0.3, BossScript.BLACKOUT_TIME + 0.8, _t)
	_pit.light_energy = climb * (9.0 + 2.5 * sin(_t * 9.0) + 30.0 * flare) * (1.0 - smoothstep(10.0, 12.0, _t))
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"set_dread", 0.6 if _t > BossScript.ROAR_TIME else 0.0, 1.0 if _t < BossScript.ROAR_TIME else 0.0)
	if _watching and _t >= BACK_AWAY and is_instance_valid(_player):
		if not _backing:
			_backing = true
			_place_player(FACE_OFF - BACK_UP)
			_to_player_view()
		_back_away()
		if _t >= HANDBACK:
			_end_camera()
	elif _watching:
		_shoot(delta)
	if _t > 13.5 or _boss.get(&"state") != BossScript.State.EMERGING:
		_finish()


func _finish() -> void:
	active = false
	dark = 0.0
	_end_camera()
	_pit.visible = false
	_steam.emitting = false


func _shoot(delta: float) -> void:
	var h: float = get_viewport().get_visible_rect().size.y * 0.105 * smoothstep(0.0, 0.5, _t)
	_bars[0].offset_bottom = h
	_bars[1].offset_top = -h
	var head: Vector3 = (_boss.get(&"_head") as Node3D).global_position
	var o: Vector3 = _origin
	if _t < 2.5:
		# The hall dying, from the nave.
		var k: float = _t / 2.5
		_frame(o + Vector3(1.5, 2.2, 34.0 - 5.0 * k), o + Vector3(0, 9, 0), 62.0)
	elif _t < BossScript.RISE_TIME + 0.1:
		# At its feet, craning up as it climbs past.
		var k: float = (_t - 2.5) / (BossScript.RISE_TIME - 2.4)
		_frame(o + Vector3(3.6 - 1.4 * k, 1.1, 21.5), Vector3(o.x, clampf(head.y, 4.0, 36.0) * 0.82, o.z), 60.0)
	elif _t < BossScript.ROAR_TIME - 0.05:
		# Face. Eyes open in the dark.
		var k: float = (_t - BossScript.RISE_TIME) / 1.5
		_frame(head + Vector3(-2.6, -5.4, 11.5 - 2.5 * k), head + Vector3(0, 0.7, 0), 40.0)
	else:
		# The roar, wide and low.
		var k: float = (_t - BossScript.ROAR_TIME) / 1.6
		_frame(o + Vector3(-2.5, 1.3, 25.0 + 5.0 * k), o + Vector3(0, 18.0, 0), 76.0)
	_shake = maxf(_shake - delta * 0.9, 0.0)
	var a: float = _shake * _shake
	_cam.rotation += Vector3(sin(_t * 61.0), sin(_t * 53.0 + 1.0), sin(_t * 47.0 + 2.0)) * 0.05 * a


func _frame(at: Vector3, target: Vector3, fov: float) -> void:
	_cam.fov = fov
	_cam.look_at_from_position(at, target, Vector3.UP)


func _heave(strength: float) -> void:
	_shake = maxf(_shake, strength)
	_steam.emitting = true
	flare = maxf(flare, 0.5)
	_sound("sfx/warden_step.wav", 2.0, 0.6)
	_sound("sfx/warden_claw%d.wav" % randi_range(1, 3), 3.0, 0.7)
	_sound("sfx/warden_growl%d.wav" % randi_range(1, 2), -5.0 + strength * 5.0, 0.85)
	_dust(3.6)


func _roar() -> void:
	flare = 1.0
	_shake = 1.15
	_sound("sfx/warden_roar.wav", 7.0, 0.9)
	_dust(4.8)
	if get_parent().has_method(&"_play_core_activation_fx"):
		get_parent().call(&"_play_core_activation_fx")


func _on_stomped(at: Vector3, strength: float) -> void:
	if active:
		_shake = maxf(_shake, 0.75 * strength)
		if _debris != null and is_instance_valid(_debris) and _debris.has_method(&"spawn_dust"):
			_debris.call(&"spawn_dust", at + Vector3.UP * 0.4, 2.6, Color(0.42, 0.36, 0.36, 0.4))


func _dust(size: float) -> void:
	if _debris != null and is_instance_valid(_debris) and _debris.has_method(&"spawn_dust"):
		for a in 3:
			var ang: float = TAU * float(a) / 3.0 + _t
			_debris.call(&"spawn_dust", _origin + Vector3(cos(ang) * 6.0, 1.0, sin(ang) * 6.0), size, Color(0.40, 0.30, 0.30, 0.45))


func _sound(path: String, db: float, pitch: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://audio/" + path)
	p.volume_db = db
	p.pitch_scale = pitch
	p.bus = &"Dread"
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## Pressure venting out of the shaft around it, lit red from below.
func _build_steam() -> void:
	_steam = GPUParticles3D.new()
	_steam.amount = 60
	_steam.lifetime = 2.6
	_steam.emitting = false
	_steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_steam.visibility_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 34, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 8.5
	pm.emission_ring_inner_radius = 6.0
	pm.emission_ring_height = 0.5
	pm.direction = Vector3.UP
	pm.spread = 16.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 9.0
	pm.damping_min = 1.5
	pm.damping_max = 3.0
	pm.gravity = Vector3.ZERO
	pm.angle_max = 360.0
	pm.scale_min = 0.7
	pm.scale_max = 1.6
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = g
	pm.color_ramp = ramp
	_steam.process_material = pm
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.55, 0.13, 0.09)
	m.albedo_texture = preload("res://city/city_details.gd")._puff()
	var q := QuadMesh.new()
	q.size = Vector2(7, 7)
	q.material = m
	_steam.draw_pass_1 = q
	_steam.position = _origin
	add_child(_steam)
