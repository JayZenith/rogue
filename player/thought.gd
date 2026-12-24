extends CanvasLayer
## What he is thinking, while he thinks it. Down the left, in his own blue, in his
## own words. He was copied once, and whatever it is knows exactly how he would
## put it. So not all of these are his. Nothing here ever says which.

const Bar = preload("res://player/thin_bar.gd")
const Comfort = preload("res://effects_shared/comfort.gd")
const Mono = preload("res://desk/mono.ttf")
const HIS := Color(0.42, 0.80, 1.0)
const NOT_HIS := Color(1.0, 0.16, 0.10)
const GATES: String = "Get them under the ground. They'll be safe there."
const LINK: String = "Let them in. I can't do this alone."
const ALL: String = "Open it to everyone. All of them."
const HOME: String = "It's over. Go home."
const THANKS: String = "It thanked me. Why would it thank me?" ## this one really was him
const HOLD: float = 1.1

signal said_yes ## he did what he was thinking

var _head: Label
var _line: Label
var _ask: Label
var _bar: ColorRect
var _full: String = ""
var _hold: float = -1.0
var _wait: float = 0.0
var _tw: Tween


func _init() -> void:
	name = &"ScreenFinish" # films leave this one alone
	layer = 95
	_head = _label(21, 0.640, HIS.darkened(0.12))
	_head.text = "SEVEN IS THINKING"
	_line = _label(38, 0.672, HIS.lightened(0.12))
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
	l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override(&"outline_size", 8)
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
func act(s: String, what: String, patience: float = 14.0) -> void:
	think(s, 0.0)
	_ask.text = what
	_wait = patience
	_hold = 0.0


func _process(delta: float) -> void:
	if _hold < 0.0:
		return
	_wait -= delta
	if _line.visible_characters < _full.length():
		return
	var what: String = _ask.text.get_slice("     ", 1) if "     " in _ask.text else _ask.text
	_ask.text = "HOLD  %s     %s" % ["CROSS" if Comfort.pad else "SPACE", what]
	_ask.modulate.a = move_toward(_ask.modulate.a, 1.0, delta * 4.0)
	var on: bool = _wait < 0.0 or Input.is_action_pressed(&"jump") or OS.get_environment("ROGUE_ASK") != ""
	_hold = clampf(_hold + (delta if on else -delta * 1.5), 0.0, HOLD)
	_bar.offset_right = 300.0 * _hold / HOLD
	if _hold >= HOLD:
		gone(0.3)
		said_yes.emit()


## The end: everything he thought of, and nobody to say which of them thought it.
func whose(step: float = 0.95) -> float:
	_head.text = "WHO THOUGHT OF THIS?"
	_head.anchor_top = 0.30
	_head.anchor_bottom = 0.30
	_head.modulate.a = 1.0
	var t: float = 0.7
	var all: Array = [GATES, LINK, ALL, HOME]
	var rows: Array[Label] = []
	var who: Array[Label] = []
	for k in all.size():
		var l: Label = _label(32, 0.37 + 0.068 * float(k), HIS)
		l.text = all[k]
		l.create_tween().tween_property(l, ^"modulate:a", 1.0, 0.2).set_delay(t)
		rows.append(l)
		var w: Label = _label(32, 0.37 + 0.068 * float(k), Color.WHITE)
		w.anchor_left = 0.66
		w.modulate.a = 1.0
		who.append(w)
		t += 0.5
	t += 0.7
	# It goes from one to the other, slower and slower, and does not settle.
	var tw := create_tween()
	tw.tween_interval(t)
	for k in all.size():
		tw.tween_callback(_click.bind(0.9 - 0.08 * float(k)))
		for n in 6:
			tw.tween_callback(func() -> void:
				var his: bool = n % 2 == 0
				who[k].text = "SEVEN" if his else "THE COPY"
				for l: Label in [who[k], rows[k]]:
					l.add_theme_color_override(&"font_color", HIS if his else NOT_HIS))
			tw.tween_interval(step * (0.05 + 0.03 * float(n)))
		tw.tween_callback(func() -> void:
			who[k].text = "CANNOT TELL"
			for l: Label in [who[k], rows[k]]:
				l.add_theme_color_override(&"font_color", Color(0.86, 0.86, 0.88)))
	return t + step * 0.75 * float(all.size()) + 0.6


func _click(pitch: float) -> void:
	var a := AudioStreamPlayer.new()
	a.stream = load("res://audio/sfx/breaker.wav")
	a.volume_db = -15.0
	a.pitch_scale = pitch
	a.bus = &"SFX"
	add_child(a)
	a.play()
	a.finished.connect(a.queue_free)
