extends CanvasLayer
## Everything holds still. Words on the left, the same as the front page.

const MONO := preload("res://desk/mono.ttf")
const INK := Color(0.96, 0.96, 0.94)
const DIM := Color(0.82, 0.82, 0.8)

signal leave

var _was: float = 1.0
var _held: Array[Node] = [] ## sounds that would have gone on without us
var _mouse: int = Input.MOUSE_MODE_CAPTURED
var _going: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 2000 # after anybody else who sets the clock
	layer = 90
	_mouse = Input.mouse_mode
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	# A frozen frame of a hit is not a speed to come back to.
	_was = Engine.time_scale if Engine.time_scale > 0.2 and Engine.time_scale < 0.95 else 1.0
	Engine.time_scale = 0.0
	get_tree().paused = true
	for n: Node in get_tree().root.find_children("*", "AudioStreamPlayer", true, false):
		if n.can_process() and n.get(&"playing") == true and n.get(&"stream_paused") == false:
			n.set(&"stream_paused", true)
			_held.append(n)
	var back := ColorRect.new()
	back.color = Color(0.0, 0.0, 0.0, 0.66)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	# Darker behind the words, whatever the scene is doing.
	var fade := Gradient.new()
	fade.set_color(0, Color(0.0, 0.0, 0.0, 0.94))
	fade.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	fade.set_offset(0, 0.45)
	var shade := GradientTexture2D.new()
	shade.gradient = fade
	var side := TextureRect.new()
	side.texture = shade
	side.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	side.anchor_right = 0.6
	side.anchor_bottom = 1.0
	add_child(side)
	var list := VBoxContainer.new()
	list.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	list.grow_vertical = Control.GROW_DIRECTION_BOTH
	list.offset_left = 100.0
	list.add_theme_constant_override(&"separation", 10)
	add_child(list)
	var head := Label.new()
	head.text = "PAUSED"
	head.add_theme_font_override(&"font", MONO)
	head.add_theme_font_size_override(&"font_size", 40)
	head.add_theme_color_override(&"font_color", INK)
	list.add_child(head)
	var gap := Control.new()
	gap.custom_minimum_size.y = 16.0
	list.add_child(gap)
	var first: Button = _word(list, "RESUME", 24)
	first.pressed.connect(resume)
	for o: Array in Settings.comforts():
		var b: Button = _word(list, (o[0] as Callable).call(), 18)
		b.pressed.connect(func() -> void:
			(o[1] as Callable).call()
			b.text = (o[0] as Callable).call())
	_word(list, "MAIN MENU", 24).pressed.connect(func() -> void:
		if _going:
			return
		_let_go()
		leave.emit())
	first.grab_focus()


static func _word(into: Node, says: String, size: int) -> Button:
	var b := Button.new()
	b.text = says
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for st: StringName in [&"normal", &"hover", &"pressed", &"focus", &"hover_pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.add_theme_font_override(&"font", MONO)
	b.add_theme_font_size_override(&"font_size", size)
	b.add_theme_color_override(&"font_color", DIM)
	for c: StringName in [&"font_focus_color", &"font_hover_color", &"font_pressed_color"]:
		b.add_theme_color_override(c, Color(0.93, 0.52, 0.34))
	b.mouse_entered.connect(b.grab_focus)
	into.add_child(b)
	return b


func _process(_delta: float) -> void:
	if not _going:
		Engine.time_scale = 0.0


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"quit") or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		resume()


func resume() -> void:
	if _going:
		return
	visible = false
	# So that the press that chose this is not also a jump.
	await get_tree().process_frame
	await get_tree().process_frame
	if _going:
		return
	_let_go()
	Input.set_mouse_mode(_mouse)
	queue_free()


func _let_go() -> void:
	_going = true
	Engine.time_scale = _was
	get_tree().paused = false
	for n: Variant in _held:
		if is_instance_valid(n):
			(n as Node).set(&"stream_paused", false)
	_held.clear()


func _exit_tree() -> void:
	if not _going:
		_let_go()
