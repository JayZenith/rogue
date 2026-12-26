extends CanvasLayer
## What he is thinking, while he thinks it. Down the left, in his own blue, in his
## own words. He was copied once, and whatever it is knows exactly how he would
## put it. So not all of these are his. Nothing here ever says which.

const Bar = preload("res://player/thin_bar.gd")
const Comfort = preload("res://effects_shared/comfort.gd")
const Mono = preload("res://desk/mono.ttf")
const HIS := Color(0.42, 0.80, 1.0)
const GATES: String = "Get them under the ground. They'll be safe there."
const LINK: String = "Let them in. I can't do this alone."
const ALL: String = "Ten people aren't enough. I need everyone."
const WAIT: String = "She said I don't have to wait."
const THANKS: String = "It thanked me. Why would it thank me?" ## this one really was him
const HOLD: float = 1.1

signal said_yes ## he did what he was thinking
signal let_go ## nobody did anything about it

var _head: Label
var _line: Label
var _ask: Label
var _bar: ColorRect
var _full: String = ""
var _hold: float = -1.0
var _wait: float = 0.0
var _yours: bool = false ## he will not do this one by himself
var _tw: Tween


func _init() -> void:
	name = &"ScreenFinish" # films leave this one alone
	layer = 95
	_head = _label(21, 0.640, HIS.darkened(0.12))
	_head.text = "PACE IS THINKING"
	_line = _label(38, 0.672, HIS.lightened(0.45))
	_ask = _label(27, 0.742, Color.WHITE)
	_bar = ColorRect.new()
	_bar.color = HIS
	_bar.anchor_left = 0.05
	_bar.anchor_right = 0.05
	_bar.anchor_top = 0.792
	_bar.anchor_bottom = 0.792
	_bar.offset_bottom = 3.0
	add_child(_bar)


func _label(px: int, y: float, c: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override(&"font", Mono)
	l.add_theme_font_size_override(&"font_size", px)
	l.add_theme_color_override(&"font_color", c)
	l.add_theme_color_override(&"font_outline_color", Color(0.0, 0.01, 0.03, 0.95))
	l.add_theme_constant_override(&"outline_size", 14)
	l.anchor_left = 0.05
	l.anchor_top = y
	l.anchor_bottom = y
	l.modulate.a = 0.0
	add_child(l)
	return l


func think(s: String, secs: float = 4.5) -> void:
	_full = s
	_line.text = s
	_line.visible_characters = 0
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(_head, ^"modulate:a", 1.0, 0.15)
	_tw.parallel().tween_property(_line, ^"modulate:a", 1.0, 0.05)
	_tw.parallel().tween_property(_line, ^"visible_characters", s.length(), 0.028 * float(s.length()))
	if secs > 0.0:
		_tw.tween_interval(secs)
		_tw.tween_callback(gone)


func gone(secs: float = 0.6) -> void:
	_hold = -1.0
	_bar.offset_right = 0.0
	for l: Label in [_head, _line, _ask]:
		l.create_tween().tween_property(l, ^"modulate:a", 0.0, secs)


## He thinks of something, and it is for the player to do it. `what` is on the key.
## Left alone long enough he does it anyway: it was a good idea.
func act(s: String, what: String, patience: float = 14.0, yours: bool = false) -> void:
	think(s, 0.0)
	_yours = yours
	_ask.text = what
	_wait = patience
	_hold = 0.0


func _process(delta: float) -> void:
	if _hold < 0.0:
		return
	_wait -= delta
	if _line.visible_characters < _full.length():
		return
	if _yours and _wait < 0.0 and _hold <= 0.0:
		gone(0.8)
		let_go.emit()
		return
	var what: String = _ask.text.get_slice("     ", 1) if "     " in _ask.text else _ask.text
	_ask.text = "HOLD  %s     %s" % [Comfort.named("jump") if Comfort.pad else "SPACE", what]
	_ask.modulate.a = move_toward(_ask.modulate.a, 1.0, delta * 4.0)
	var on: bool = _wait < 0.0 and not _yours or Input.is_action_pressed(&"jump") or OS.get_environment("ROGUE_ASK") != ""
	_hold = clampf(_hold + (delta if on else -delta * 1.5), 0.0, HOLD)
	_bar.offset_right = 300.0 * _hold / HOLD
	if _hold >= HOLD:
		gone(0.3)
		said_yes.emit()
