extends Control
## Two arcs round the reticle: left arm on the left, right arm on the right.
## Each empties a notch a shot, and sweeps back up while that arm reloads.

const Magazine = preload("res://player/magazine.gd")
const R: float = 62.0
const SPAN: float = 0.95 ## half of one side, in radians
const BLUE := Color(0.58, 0.84, 1.0)
const DRY := Color(1.0, 0.56, 0.26)
var player: Player


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	modulate.a = 0.0


func _process(delta: float) -> void:
	if player == null:
		return
	var l: Magazine = player.left_mag
	var r: Magazine = player.right_mag
	var on: bool = not player._dead and not player.player_input.scripted \
		and (l.left < Magazine.SHOTS or r.left < Magazine.SHOTS or l.flash > 0.0 or r.flash > 0.0)
	modulate.a = move_toward(modulate.a, 1.0 if on else 0.0, delta * (8.0 if on else 3.0))
	visible = modulate.a > 0.0
	if visible:
		queue_redraw()


func _draw() -> void:
	_side(player.left_mag, -1.0)
	_side(player.right_mag, 1.0)


func _side(m: Magazine, side: float) -> void:
	var dry: bool = m.reload > 0.0
	var n: int = Magazine.SHOTS
	var step: float = SPAN * 2.0 / float(n)
	var lit: float = m.part() * float(n)
	for i in n:
		# From the bottom up, so it empties downwards.
		var a: float = SPAN - (float(i) + 0.5) * step
		var from: float = a - step * 0.36
		var to: float = a + step * 0.36
		if side < 0.0:
			from = PI - from
			to = PI - to
		var c: Color = DRY if dry else BLUE.lerp(Color.WHITE, m.flash)
		var full: bool = float(i) + 0.5 <= lit
		draw_arc(Vector2.ZERO, R, from, to, 5, Color(0.0, 0.01, 0.03, 0.45), 6.0, true)
		draw_arc(Vector2.ZERO, R, from, to, 5, Color(c, 0.95 if full else 0.18), 3.0 + 1.5 * m.flash, true)
