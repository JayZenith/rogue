extends Node3D
## A few seconds of borrowed camera. The player stands still and cannot be hurt
## while it runs; Jump or Escape gives it back early.

signal ended()

var on: bool = false
var skipped: bool = false
var can_skip: bool = true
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


## In headless runs there is no camera, but the timing is the same.
func begin(player: Node3D) -> void:
	_player = player
	on = true
	skipped = false
	_t = 0.0
	if is_instance_valid(player):
		player.set(&"_invulnerability", 999.0)
		var pad: Node = player.get(&"player_input")
		pad.call(&"clear_lock_on")
		pad.set(&"scripted", true)
		pad.set(&"scripted_motion", Vector2.ZERO)
	if DisplayServer.get_name() == "headless":
		return
	_prev = get_viewport().get_camera_3d()
	cam = Camera3D.new()
	cam.far = 700.0
	add_child(cam)
	cam.make_current()
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var layer := n as CanvasLayer
		if layer.visible:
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


## `face`: what the player is looking at when the view comes back.
func finish(face: Vector3) -> void:
	if not on:
		return
	on = false
	if is_instance_valid(_player):
		_player.set(&"_invulnerability", 2.0)
		var pad: Node = _player.get(&"player_input")
		pad.set(&"lock_point", to_global(face))
		for i in 90:
			pad.call(&"_track_lock_camera", 1.0 / 60.0)
		pad.set(&"scripted", false)
	for layer in _hidden:
		if is_instance_valid(layer):
			layer.visible = true
	_hidden.clear()
	if _layer != null:
		_layer.queue_free()
		_layer = null
	if is_instance_valid(_prev) and _prev.is_inside_tree():
		_prev.make_current()
	if cam != null:
		cam.queue_free()
		cam = null
	_shot = []
	ended.emit()


func _exit_tree() -> void:
	if on and is_instance_valid(_player):
		_player.set(&"_invulnerability", 0.0)
		_player.get(&"player_input").set(&"scripted", false)


func _unhandled_input(event: InputEvent) -> void:
	if on and can_skip and _t > 0.8 and (event.is_action_pressed(&"jump") or event.is_action_pressed(&"ui_cancel")):
		get_viewport().set_input_as_handled()
		skipped = true


func _process(delta: float) -> void:
	if not on:
		return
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
	cam.rotation += Vector3(sin(_t * 61.0), sin(_t * 53.0 + 1.0), sin(_t * 47.0) * 0.5) * 0.012 * shake * shake
