extends Node3D
## A few seconds of borrowed camera. The player stands still and cannot be hurt
## while it runs; Jump or Escape gives it back early.

signal ended()

const HoldSkip = preload("res://effects_shared/hold_skip.gd")
const Comfort = preload("res://effects_shared/comfort.gd")
const Pace = preload("res://effects_shared/pace.gd")
var on: bool = false
var skipped: bool = false
var can_skip: bool = true
var _hold := HoldSkip.new()
var cam: Camera3D
var _player: Node3D
var _prev: Camera3D
var _hidden: Array[CanvasLayer] = []
var _layer: CanvasLayer
var _bars: Array[ColorRect] = []
var _t: float = 0.0
var _shot: Array = [] ## [from, to, look from, look to, fov, seconds]
var _st: float = 0.0
var shake: float = 0.0
var _lens: CameraAttributesPractical
var _home: float = -1.0 ## on its way back to the player's own camera
var _home_from: Transform3D
var _home_fov: float = 60.0
const HOME: float = 0.85
var _home_secs: float = HOME
var _home_round: bool = false ## he stands in the way: round him, not through him
var _home_turn: float = 0.0


## In headless runs there is no camera, but the timing is the same.
## People close to, in the one place nobody needs sixty frames.
func _sharp() -> void:
	var w: Window = get_window()
	if w != null and DisplayServer.get_name() != "headless":
		w.scaling_3d_scale = maxf(w.scaling_3d_scale, 0.70)


func begin(player: Node3D) -> void:
	_drop_cam()
	_player = player
	on = true
	Pace.film = true
	_sharp()
	skipped = false
	_t = 0.0
	if is_instance_valid(player):
		player.set(&"_invulnerability", 999.0)
		var pad: Node = player.get(&"player_input")
		pad.call(&"clear_lock_on")
		pad.set(&"scripted", true)
		pad.set(&"at_ease", true)
		pad.set(&"scripted_motion", Vector2.ZERO)
		player.set(&"_gun_linger_t", 0.0)
	if DisplayServer.get_name() == "headless":
		return
	# Always his own camera: one film may start while the last is still handing back.
	_prev = get_viewport().get_camera_3d()
	if is_instance_valid(player):
		var own: Variant = player.get(&"player_input").get(&"camera_camera")
		if own is Camera3D:
			_prev = own
	cam = Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # a cut is a cut
	cam.far = 700.0 if _prev == null else maxf(_prev.far, 60.0)
	# What it is looking at is sharp. What is behind that is not.
	_lens = CameraAttributesPractical.new()
	_lens.dof_blur_far_enabled = true
	_lens.dof_blur_amount = 0.035
	cam.attributes = _lens
	add_child(cam)
	cam.make_current()
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var layer := n as CanvasLayer
		if layer.visible and not layer.name in [&"ScreenFinish", &"Captions", &"SceneFade"]:
			layer.visible = false
			_hidden.append(layer)
	_layer = CanvasLayer.new()
	_layer.layer = 90
	add_child(_layer)
	_bars.clear()
	for i in 2:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = float(i)
		bar.anchor_bottom = float(i)
		_layer.add_child(bar)
		_bars.append(bar)


func cut(from: Vector3, look: Vector3, fov: float, secs: float = 3.0, to: Vector3 = Vector3.INF, look_to: Vector3 = Vector3.INF) -> void:
	_shot = [from, from if to == Vector3.INF else to, look, look if look_to == Vector3.INF else look_to, fov, secs]
	_st = 0.0
	_aim()
	if cam != null:
		cam.reset_physics_interpolation()


## `face`: what the player is looking at when the view comes back. `straight`: a
## cut, where there is no room to swing round.
func finish(face: Vector3, straight: bool = false) -> void:
	if not on:
		return
	on = false
	Pace.film = false
	if is_instance_valid(_player):
		_player.set(&"_invulnerability", 2.0)
		var pad: Node = _player.get(&"player_input")
		pad.set(&"lock_point", to_global(face))
		for i in 90:
			pad.call(&"_track_lock_camera", 1.0 / 60.0)
		pad.set(&"scripted", false)
		pad.set(&"at_ease", false)
	for layer in _hidden:
		if is_instance_valid(layer):
			layer.visible = true
	_hidden.clear()
	if _layer != null:
		_layer.queue_free()
		_layer = null
	# Close enough, and it swings in behind you; otherwise it is a cut.
	if not straight and cam != null and is_instance_valid(_prev) and _prev.is_inside_tree() and cam.global_position.distance_to(_prev.global_position) < 16.0:
		_home = 0.0
		_home_from = cam.global_transform
		_home_fov = cam.fov
		_lens.dof_blur_far_enabled = false
		var a: Vector3 = _home_from.origin - _chest()
		var b: Vector3 = _prev.global_position - _chest()
		var near := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, Vector2(a.x, a.z), Vector2(b.x, b.z))
		_home_round = is_instance_valid(_player) and near.length() < 0.9
		_home_turn = angle_difference(atan2(a.x, a.z), atan2(b.x, b.z))
		_home_secs = HOME + (0.45 * absf(_home_turn) / PI if _home_round else 0.0)
	else:
		_drop_cam()
	_shot = []
	ended.emit()


func _chest() -> Vector3:
	return _player.global_position + Vector3.UP * 1.4 if is_instance_valid(_player) else Vector3.ZERO


## From in front of him to behind him, on a curve with him in the middle of it.
func _round_him(k: float) -> Transform3D:
	var c: Vector3 = _chest()
	var a: Vector3 = _home_from.origin - c
	var b: Vector3 = _prev.global_position - c
	var a0: float = atan2(a.x, a.z)
	var turn: float = _home_turn + angle_difference(a0 + _home_turn, atan2(b.x, b.z))
	var out: float = maxf(lerpf(Vector2(a.x, a.z).length(), Vector2(b.x, b.z).length(), k), minf(2.2, Vector2(b.x, b.z).length()))
	var at: Vector3 = Vector3(0.0, lerpf(a.y, b.y, k), out).rotated(Vector3.UP, a0 + turn * k)
	var ray := PhysicsRayQueryParameters3D.create(c, c + at * 1.1, 1)
	if _player is CollisionObject3D:
		ray.exclude = [(_player as CollisionObject3D).get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and k > 0.05 and k < 0.95:
		at = at.limit_length(maxf(c.distance_to(hit.position) - 0.25, 0.8))
	var e0: Vector3 = _home_from.basis.get_euler()
	var e1: Vector3 = _prev.global_transform.basis.get_euler()
	var yaw: float = turn + angle_difference(e0.y + turn, e1.y)
	return Transform3D(Basis.from_euler(Vector3(lerp_angle(e0.x, e1.x, k), e0.y + yaw * k, lerp_angle(e0.z, e1.z, k))), c + at)


## Somewhere with its own air. Null: wherever it was.
func cam_look(e: Environment) -> void:
	if cam != null:
		cam.environment = e


func _drop_cam() -> void:
	_home = -1.0
	if cam == null:
		return
	if cam.current and is_instance_valid(_prev) and _prev.is_inside_tree():
		_prev.make_current()
	cam.queue_free()
	cam = null


func _exit_tree() -> void:
	Pace.film = false
	if on and is_instance_valid(_player):
		_player.set(&"_invulnerability", 0.0)
		_player.get(&"player_input").set(&"at_ease", false)
		_player.get(&"player_input").set(&"scripted", false)


func _unhandled_input(event: InputEvent) -> void:
	if on and can_skip and _t > 0.8 and _hold.pressed(event):
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _home >= 0.0 and cam != null:
		_home += delta
		if _home >= _home_secs or not is_instance_valid(_prev) or not _prev.is_inside_tree() or not cam.current:
			_drop_cam()
		else:
			var k: float = smoothstep(0.0, 1.0, _home / _home_secs)
			cam.global_transform = _round_him(k) if _home_round and is_instance_valid(_player) else _home_from.interpolate_with(_prev.global_transform, k)
			cam.fov = lerpf(_home_fov, _prev.fov, k)
	if not on:
		return
	if can_skip and _hold.done(delta):
		skipped = true
	_t += delta
	_st += delta
	shake = move_toward(shake, 0.0, delta * 1.4)
	if _layer != null:
		var h: float = get_viewport().get_visible_rect().size.y * 0.105 * smoothstep(0.0, 0.35, _t)
		_bars[0].offset_bottom = h
		_bars[1].offset_top = -h
	_aim()


func _aim() -> void:
	if cam == null or _shot.is_empty():
		return
	var f: float = clampf(_st / _shot[5], 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f) * 0.5 + f * 0.5
	cam.fov = _shot[4]
	var at: Vector3 = (_shot[0] as Vector3).lerp(_shot[1], f)
	var to: Vector3 = (_shot[2] as Vector3).lerp(_shot[3], f)
	cam.look_at_from_position(to_global(at), to_global(to), Vector3.UP)
	# Somebody is holding it.
	cam.rotation += Vector3(sin(_t * 0.83) + 0.5 * sin(_t * 1.91), sin(_t * 0.67 + 2.0) + 0.5 * sin(_t * 1.53), 0.6 * sin(_t * 0.51)) * 0.0016 * (_shot[4] / 50.0)
	if _lens != null:
		var far: float = maxf(at.distance_to(to) * 1.35, 2.2)
		# Not when it is the far things that are being looked at.
		_lens.dof_blur_far_enabled = far < 60.0
		_lens.dof_blur_far_distance = far
		_lens.dof_blur_far_transition = far * 1.6
	cam.rotation += Vector3(sin(_t * 41.0), sin(_t * 33.0 + 1.0) * 0.8, sin(_t * 27.0) * 0.35) * 0.0085 * shake * shake * Comfort.shake
