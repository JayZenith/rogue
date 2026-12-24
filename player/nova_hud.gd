extends Control
## A small globe by the health line: the button for the power shot, and when it is back.

const Comfort = preload("res://effects_shared/comfort.gd")
const R: float = 17.0
const LETTERS: FontFile = preload("res://menu/font/PT_Sans-Web-Bold.ttf")
var nova: Node3D
var _pop: float = 0.0
var _was: bool = true


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	position = Vector2(74.0, 92.0)
	modulate.a = 0.0


## Whatever was touched last is what the prompts talk about, here and elsewhere.
func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		Comfort.pad = true
	elif e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and e.screen_relative.length() > 3.0):
		Comfort.pad = false


func _process(delta: float) -> void:
	if nova == null or nova._player == null:
		return
	var p: Player = nova._player
	var now: bool = nova.rest <= 0.0
	if now and not _was:
		_pop = 1.0
	_was = now
	_pop = maxf(0.0, _pop - delta * 2.0)
	# Only when there is somebody to throw it at.
	var want: float = 0.0
	if not p.player_input.scripted and not p._dead and (nova.busy() or not now or _pop > 0.0 or p.player_input.locked_on or p.charge_state != 0 or p.fire_cooldown.time_left > 0.0):
		want = 1.0
		_stay = 5.0
	else:
		_stay = 0.0 if p.player_input.scripted else maxf(0.0, _stay - delta)
		want = 1.0 if _stay > 0.0 else 0.0
	modulate.a = move_toward(modulate.a, want, delta * 3.0)
	if modulate.a > 0.0:
		queue_redraw()

var _stay: float = 0.0


func _draw() -> void:
	var full: float = 1.0 - nova.rest / nova.REST
	if nova.state == nova.S.BUILD:
		full = nova.k
	var on: bool = nova.rest <= 0.0
	var c := Color(0.45, 0.78, 1.0) if on else Color(0.55, 0.62, 0.7)
	draw_circle(Vector2.ZERO, R, Color(0.01, 0.03, 0.06, 0.6))
	if on:
		draw_circle(Vector2.ZERO, R * 0.78, Color(0.12, 0.36, 0.8, 0.35 + 0.3 * _pop))
	draw_arc(Vector2.ZERO, R, 0.0, TAU, 40, Color(c, 0.25), 2.0, true)
	draw_arc(Vector2.ZERO, R, -PI * 0.5, -PI * 0.5 + TAU * full, 40, c, 2.5, true)
	if _pop > 0.0:
		draw_arc(Vector2.ZERO, R + 14.0 * (1.0 - _pop), 0.0, TAU, 40, Color(c, _pop), 2.0, true)
	if Comfort.pad:
		var f1: Font = LETTERS
		var ink := Color(1, 1, 1, 0.95 if on else 0.45)
		draw_string(f1, Vector2(26, 5), "TRIANGLE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
	else:
		var f: Font = LETTERS
		draw_string(f, Vector2(-12, 6), "R", HORIZONTAL_ALIGNMENT_CENTER, 24.0, 17, Color(1, 1, 1, 0.95 if on else 0.45))
