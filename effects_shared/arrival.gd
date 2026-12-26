extends "res://city/swarm_film.gd"
## The first look at a place: a few shots, then the camera settles in behind you.
## Shots are [from, look, fov, seconds, to, look to, walking(, and what happens then)].

var _plan: Array = []
var _k: int = -1
var _left: float = 0.0
var _face := Vector3.ZERO
var _black: ColorRect
var _title: Label
var _sub: Label


func play(player: Node3D, plan: Array, face: Vector3, title: String = "", sub: String = "", from_black: float = 0.0) -> void:
	_plan = plan
	_face = face
	begin(player)
	if _layer != null:
		_black = ColorRect.new()
		_black.color = Color(0, 0, 0, 1.0 if from_black > 0.0 else 0.0)
		_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_layer.add_child(_black)
		if from_black > 0.0:
			# Not before he has settled on his feet.
			var up := _black.create_tween()
			up.tween_interval(0.7)
			up.tween_property(_black, ^"color:a", 0.0, from_black)
		if title != "":
			_title = _words(title, 40, 0.71)
			_sub = _words(sub, 18, 0.775)
	_next()


func _words(s: String, size: int, y: float) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override(&"font", (load("res://player/thin_bar.gd") as Script).call(&"lettering"))
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.45))
	l.add_theme_constant_override(&"outline_size", 5)
	l.anchor_left = 0.07
	l.anchor_top = y
	l.anchor_bottom = y
	l.modulate.a = 0.0
	_layer.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(1.0)
	tw.tween_property(l, ^"modulate:a", 1.0, 0.9)
	tw.tween_interval(3.0)
	tw.tween_property(l, ^"modulate:a", 0.0, 0.9)
	return l


func _next() -> void:
	_k += 1
	if _k >= _plan.size():
		finish(_face)
		return
	var s: Array = _plan[_k]
	_left = s[3]
	cut(s[0], s[1], s[2], s[3], s[4], s[5])
	if is_instance_valid(_player):
		var pad: Node = _player.get(&"player_input")
		pad.set(&"lock_point", to_global(_face))
		pad.set(&"scripted_motion", Vector2(0, s[6]))
	if s.size() > 7:
		(s[7] as Callable).call()


func _process(delta: float) -> void:
	super(delta)
	if not on:
		return
	_left -= delta
	if skipped:
		finish(_face)
	elif _left <= 0.0:
		_next()


func finish(face: Vector3, straight: bool = false) -> void:
	if on and is_instance_valid(_player):
		_player.get(&"player_input").set(&"scripted_motion", Vector2.ZERO)
	super(face, straight)
