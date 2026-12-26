extends Node3D
## The Warden's entrance. The last lamps drop out one bank at a time. The
## player's own lamp catches, on the open shaft. Hands come over the rim. It
## hauls itself out, stops, and its head comes round into the light; the lamp
## fails. When it is back the floor is empty, and the player has to look for it.
## It is on the wall. Then it is not on the wall.
## Drives `dark` (hall lights), `lamp` (the player's lamp) and the bank of lamps
## still burning (`HallScares.cut`), all read by the datacenter.
## Holding back or Escape skips the camera; the boss carries on regardless.

const Comfort = preload("res://effects_shared/comfort.gd")
const BossScript = preload("res://datacenter/datacenter_boss.gd")
const HANDBACK: float = BossScript.ACTIVE_TIME - 0.1
const LAMP_ON: float = 2.5
const LAMP_BACK: float = BossScript.GONE_TIME + 1.1
## Where the fight opens: this far from where it stops, looking up at it.
const FACE_OFF: float = 18.5
const BACK_UP: float = 7.5
const FAR_OFF: float = 30.0 ## further than this and there is nothing to see
const NAVE: float = 5.5 ## the open middle: no pillar between you and it
const SKIP_AFTER: float = 1.5
const HoldSkip = preload("res://effects_shared/hold_skip.gd")

var dark: float = 0.0
var flare: float = 0.0
var lamp: float = 0.0
var active: bool = false

var _boss: Node3D
var _player: Node3D
var _origin: Vector3
var _cam: Camera3D
var _prev_cam: Camera3D
var _bars: Array[ColorRect] = []
var _bar_layer: CanvasLayer
var _hidden: Array[CanvasLayer] = []
var _hole: MeshInstance3D
var _look := Vector3.INF
var _own_view: bool = false
var _giving: float = 0.0 ## still stepping back, or only just stopped
var _side: float = 1.0 ## which side of the hall the first shot is from: not yours
var _watching: bool = false
var _hold := HoldSkip.new()
var _t: float = 0.0
var _shake: float = 0.0
var _beats: Array = []
var _pit: OmniLight3D
var _steam: GPUParticles3D
var _debris: Node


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
	_build_hole()
	_beats = [
		[0.0, func() -> void: _sound("sfx/core_destroy.wav", -9.0, 0.7)],
		[0.35, _drop_bank.bind(-14.0)],
		[0.85, _drop_bank.bind(-30.0)],
		[1.35, _drop_bank.bind(-46.0)],
		[1.95, _drop_bank.bind(-90.0)],
		[LAMP_ON, func() -> void: _sound("sfx/lamp_on.wav", 0.0, 1.0)],
		[2.9, func() -> void: _sound("sfx/warden_breath.wav", -4.0, 0.7)],
		[BossScript.CLAW_TIME + 0.2, func() -> void: _heave(0.35, false)],
		[BossScript.CLAW_TIME + 1.3, func() -> void: _heave(0.45, false)],
		[BossScript.HAUL_TIME + 0.3, func() -> void: _heave(0.5)],
		[BossScript.HAUL_TIME + 1.2, func() -> void: _heave(0.5)],
		[BossScript.HAUL_TIME + 2.1, func() -> void: _heave(0.6)],
		[BossScript.LOOK_TIME, func() -> void: _sound("sfx/dread_neck.wav", 4.0, 0.8)],
		[BossScript.GONE_TIME - 0.7, func() -> void: _sound("sfx/lamp_buzz.wav", 0.0, 1.0)],
		[BossScript.GONE_TIME - 0.05, func() -> void: _sound("sfx/warden_croak3.wav", 4.0, 0.8)],
		[BossScript.GONE_TIME + 0.25, _scuttle],
		[LAMP_BACK, func() -> void: _sound("sfx/lamp_on.wav", 0.0, 1.0)],
		[LAMP_BACK + 1.5, func() -> void: _sound("sfx/dread_click.wav", -2.0, 0.8)],
		[LAMP_BACK + 2.3, func() -> void: _sound("sfx/whisper_up.wav", 3.0, 0.9)],
		[BossScript.EYES_TIME, func() -> void: _sound("sfx/warden_croak2.wav", 7.0, 0.8)],
		[BossScript.DROP_TIME - 0.05, func() -> void: _sound("sfx/scare_hit.wav", 3.0, 0.95)],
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
	_place_player(FACE_OFF - BACK_UP)
	_side = -1.0 if _player.global_position.x > 0.0 else 1.0
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var layer := n as CanvasLayer
		if layer.visible and not layer.name in [&"OverclockFX", &"ScreenFinish", &"Captions"]:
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
	if not _own_view:
		_to_player_view()
	if is_instance_valid(_player):
		if _t < HANDBACK:
			_place_player(FACE_OFF)
		_pad().set(&"scripted", false)
		_pad().set(&"scripted_motion", Vector2.ZERO)
		_pad().set(&"free_look", false)
		_pad().set(&"at_ease", false)
	for layer in _hidden:
		if is_instance_valid(layer):
			layer.visible = true
	_hidden.clear()
	_bar_layer.queue_free()


func _pad() -> Node:
	return _player.get(&"player_input")


## Leaves the player where they were, facing it. Only somebody closer than `gap`
## metres to where it will stop, or out of sight of it, is moved.
func _place_player(gap: float) -> void:
	if not is_instance_valid(_player) or _player.get(&"_dead") == true:
		return
	var at: Vector3 = _player.global_position
	var z: float = clampf(at.z, _origin.z + BossScript.STEP_OUT_DISTANCE + gap, _origin.z + BossScript.STEP_OUT_DISTANCE + FAR_OFF)
	var x: float = clampf(at.x, -NAVE, NAVE)
	if not is_equal_approx(z, at.z) or not is_equal_approx(x, at.x) or at.y > _origin.y + 0.5:
		_player.global_position = Vector3(x, _origin.y + 0.1, z)
		_player.reset_physics_interpolation()
	(_player as CharacterBody3D).velocity = Vector3.ZERO
	var pi: Node = _pad()
	pi.call(&"clear_lock_on")
	pi.set(&"scripted", true)
	pi.set(&"at_ease", true)
	pi.set(&"free_look", true)
	pi.set(&"scripted_motion", Vector2.ZERO)
	pi.set(&"lock_point", _origin + Vector3(-3.0, 3.0, 0.0))
	# Settle the damped camera before it is on screen.
	for i in 90:
		pi.call(&"_track_lock_camera", 1.0 / 60.0)
	_face(10.0)


## Where the player, and so the lamp, is looking.
func _look_at() -> Vector3:
	var head: Vector3 = (_boss.get(&"_head") as Node3D).global_position
	var o: Vector3 = _origin
	var to: Vector3
	if _t < BossScript.GONE_TIME:
		to = Vector3(-3.0, clampf(head.y * 0.55, 1.5, 8.0), o.z + 4.0)
	elif _t < LAMP_BACK + 0.5:
		to = o + Vector3(-2.0, 2.5, 0.0)
	elif _t < LAMP_BACK + 1.45:
		# Right, along the racks. Left. Nothing. Then up.
		to = o + Vector3(19.0, 3.0, 11.0)
	elif _t < LAMP_BACK + 2.35:
		to = o + Vector3(-9.0, 2.0, 12.0)
	elif _t < BossScript.DROP_TIME:
		to = head + Vector3(-3.0, -3.0, 6.8)
	else:
		var aside: float = -6.0 * (1.0 - smoothstep(HANDBACK - 1.0, HANDBACK - 0.1, _t))
		to = Vector3(head.x * 0.4 + aside, clampf(head.y * 0.56, 4.0, 17.0), head.z)
	return to


func _to_player_view() -> void:
	_own_view = true
	if is_instance_valid(_prev_cam) and _prev_cam.is_inside_tree():
		_prev_cam.make_current()


## Your eyes and your own feet, as long as you do not walk under it. Once it
## roars they are already backing off.
func _feet() -> void:
	var pi: Node = _pad()
	var gap: float = _player.global_position.z - _origin.z - BossScript.STEP_OUT_DISTANCE
	var roared: bool = _t >= BossScript.ROAR_TIME
	pi.set(&"scripted", true) # whoever had the view last may still be letting go of it
	pi.set(&"at_ease", not roared or gap >= FACE_OFF) # gun up only while he gives ground
	_face(get_process_delta_time())
	if not _own_view:
		pi.set(&"scripted_motion", Vector2.ZERO)
		return
	var ask: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var eye: Basis = (pi.get(&"camera_camera") as Camera3D).global_basis
	var right: Vector2 = Vector2(eye.x.x, eye.x.z).normalized()
	var back := Vector2(-right.y, right.x)
	var go: Vector2 = right * ask.x + back * ask.y
	if roared and gap < FACE_OFF:
		go.y = maxf(go.y, 0.8)
	elif gap < FACE_OFF - BACK_UP + 0.6:
		go.y = maxf(go.y, 0.0)
	if absf(_player.global_position.x) > NAVE and go.x * _player.global_position.x > 0.0:
		go.x = 0.0
	var step := Vector2(go.dot(right), go.dot(back)).limit_length(1.0)
	_giving = 0.4 if step.length() > 0.05 and step.y > -0.7 else _giving - get_process_delta_time()
	if _giving > 0.0:
		# Backwards or sideways he keeps his front to it, or the lamp would shine out of the back of his head.
		pi.set(&"at_ease", false)
	pi.set(&"scripted_motion", step)


## The lamp is on his shoulder: where it points, he is turned.
func _face(delta: float) -> void:
	if _player.get(&"_dead") == true or _pad().get(&"scripted_motion") != Vector2.ZERO or _giving > 0.0:
		return
	var way: Transform3D = _player.get(&"orientation")
	var to: Quaternion = _pad().call(&"get_camera_base_quaternion")
	way.basis = Basis(way.basis.get_rotation_quaternion().slerp(to, 1.0 - exp(-9.0 * delta)))
	_player.set(&"orientation", way)


func _exit_tree() -> void:
	_end_camera()


func _unhandled_input(event: InputEvent) -> void:
	if _watching and _t > SKIP_AFTER and _hold.pressed(event):
		get_viewport().set_input_as_handled()


## To the moment its eyes open, with everything that should have happened done.
func skip() -> void:
	if _t < BossScript.EYES_TIME:
		for z: float in [-14.0, -30.0, -46.0, -90.0]:
			get_parent().call(&"drop_lamps", z)
		while not _beats.is_empty() and _beats[0][0] < BossScript.EYES_TIME:
			_beats.pop_front()
		_t = BossScript.EYES_TIME
		_boss.set(&"_emerge_t", _t)
		_steam.emitting = false
	_end_camera()


func _process(delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(_boss):
		_finish()
		return
	_t = _boss.get(&"_emerge_t")
	if _watching and _hold.done(delta):
		skip()
	while not _beats.is_empty() and _t >= _beats[0][0]:
		(_beats.pop_front()[1] as Callable).call()
	# Black until the roar, which slams every alarm on at once.
	# Not quite: the racks have to have edges, or there is nothing out there to be afraid of.
	dark = 0.80 * smoothstep(1.9, 2.1, _t) if _t < BossScript.ROAR_TIME else 0.0
	lamp = _lamp_now()
	flare *= exp(-1.6 * delta)
	var climb: float = smoothstep(BossScript.CLAW_TIME - 1.0, BossScript.HAUL_TIME, _t)
	_pit.light_energy = climb * lerpf(0.25, 1.0, smoothstep(BossScript.HAUL_TIME, BossScript.HAUL_TIME + 1.0, _t)) * (12.0 + 2.0 * sin(_t * 9.0) + 9.0 * flare) * (1.0 - smoothstep(BossScript.LOOK_TIME, BossScript.GONE_TIME, _t))
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"set_dread", 0.6 if _t > BossScript.ROAR_TIME else 0.0, 1.0 if _t < BossScript.ROAR_TIME else 0.0)
	if _watching:
		_shoot(delta)
		_pad().set(&"lock_point", _look_at())
		_feet()
		if _t >= HANDBACK:
			_end_camera()
	if _t > BossScript.ACTIVE_TIME + 1.0 or _boss.get(&"state") != BossScript.State.EMERGING:
		_finish()


func _lamp_now() -> float:
	if _t < LAMP_ON:
		return 0.0
	if _t < BossScript.GONE_TIME - 0.7:
		return smoothstep(LAMP_ON, LAMP_ON + 0.3, _t)
	if _t < BossScript.GONE_TIME:
		# One dip, back, and out. Never a strobe.
		var left: float = BossScript.GONE_TIME - _t
		return 0.3 if left < 0.55 and left > 0.35 else smoothstep(0.0, 0.2, left)
	if _t < LAMP_BACK:
		return 0.0
	if _t > BossScript.DROP_TIME and _t < BossScript.ROAR_TIME:
		# It comes down through the beam, held on it.
		return 1.6
	return 1.0


## The next bank of roof lamps goes, with everything behind it already gone.
func _drop_bank(z: float) -> void:
	get_parent().call(&"drop_lamps", z)


## Claws, off to the left, going up.
func _scuttle() -> void:
	for i in 8:
		if not is_inside_tree():
			return
		_sound("sfx/warden_claw%d.wav" % _other(&"claw", 3), -3.0 - 1.2 * float(i), randf_range(0.85, 1.1))
		await get_tree().create_timer(randf_range(0.05, 0.10), false).timeout


func _finish() -> void:
	active = false
	dark = 0.0
	_end_camera()
	_pit.visible = false
	_hole.visible = false
	get_parent().call(&"drop_lamps", 1000.0)
	_steam.emitting = false


func _shoot(delta: float) -> void:
	var h: float = get_viewport().get_visible_rect().size.y * 0.105 * smoothstep(0.0, 0.5, _t)
	_bars[0].offset_bottom = h
	_bars[1].offset_top = -h
	var o: Vector3 = _origin
	# Two film shots, and the rest is the player's own eyes.
	var film: bool = _t < LAMP_ON - 0.1 or (_t > BossScript.CLAW_TIME - 0.15 and _t < BossScript.HAUL_TIME + 0.35)
	# From where he stands the shaft is only a line, and a black line hangs in the haze.
	_hole.visible = film
	if film == _own_view:
		_own_view = not film
		if film:
			_cam.make_current()
		else:
			_to_player_view()
	if not film:
		if _t > BossScript.HAUL_TIME and _shake > 0.4:
			_player.call(&"add_camera_shake_trauma", _shake * 0.3)
			_shake = 0.0
		return
	if _t < LAMP_ON:
		# The hall dying, bank by bank, towards the core.
		var k: float = _t / LAMP_ON
		_frame(o + Vector3(2.5 * _side, 2.4, 44.0 - 5.0 * k), o + Vector3(0, 12, 0), 66.0)
	else:
		# At the rim, on the floor.
		var k: float = (_t - BossScript.CLAW_TIME) / (BossScript.HAUL_TIME - BossScript.CLAW_TIME)
		# One hand, close. Then the other.
		var s: float = -1.0 if _t < BossScript.CLAW_TIME + 1.0 else 1.0
		_frame(o + Vector3(s * (1.6 + 0.8 * k), 1.5, 17.5 - 1.0 * k), o + Vector3(s * 4.9, 2.3, 9.4), 52.0)
	_shake = maxf(_shake - delta * 0.9, 0.0)
	var a: float = _shake * _shake
	_cam.rotation += Vector3(sin(_t * 41.0), sin(_t * 33.0 + 1.0) * 0.8, sin(_t * 27.0 + 2.0) * 0.35) * 0.018 * a * Comfort.shake


func _frame(at: Vector3, target: Vector3, fov: float) -> void:
	_cam.fov = fov
	_cam.look_at_from_position(at, target, Vector3.UP)


func _heave(strength: float, voice: bool = true) -> void:
	if voice:
		_shake = maxf(_shake, strength * 0.6)
	_steam.emitting = true
	flare = maxf(flare, 0.5)
	if voice:
		_sound("sfx/warden_step.wav", 0.0, 0.6)
		_sound("sfx/w_slam%d.wav" % _other(&"slam", 3), 2.0, 0.8)
		_sound("sfx/warden_growl%d.wav" % _other(&"growl", 2), -5.0 + strength * 5.0, 0.8)
	_sound("sfx/warden_claw%d.wav" % _other(&"claw", 3), 3.0, randf_range(0.66, 0.76))
	_dust(3.6 if voice else 1.5)


func _roar() -> void:
	flare = 1.0
	_shake = 1.0
	_sound("sfx/warden_roar.wav", 7.0, 0.9)
	_dust(4.8)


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


var _was: Dictionary = {}

## One of them, and not the one before.
func _other(kind: StringName, n: int) -> int:
	_was[kind] = (int(_was.get(kind, 0)) + randi_range(1, n - 1)) % n
	return 1 + int(_was[kind])


func _sound(path: String, db: float, pitch: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://audio/" + path)
	p.volume_db = db
	p.pitch_scale = pitch
	p.bus = &"Dread"
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## The mouth of the shaft: no light comes back out of it.
func _build_hole() -> void:
	_hole = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 8.7
	disc.bottom_radius = 8.7
	disc.height = 0.02
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color.BLACK
	m.disable_fog = true
	disc.material = m
	_hole.mesh = disc
	_hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hole.position = _origin + Vector3(0.0, 0.42, 0.0)
	add_child(_hole)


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
