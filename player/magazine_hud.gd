extends Control
## What is left in each gun: two rows, top left, under the health line. One mark a
## shot. Loading, the row turns orange and fills again, and goes home white.

const Magazine = preload("res://player/magazine.gd")
const Reload = preload("res://player/reload.gd")
const LETTERS: FontFile = preload("res://menu/font/PT_Sans-Web-Bold.ttf")
const STEP: float = 11.0 ## from one to the next
const ROUND := Vector2(6.0, 15.0)
const LOW: int = 5 ## orange from here down
const BLUE := Color(0.62, 0.86, 1.0)
const DRY := Color(1.0, 0.56, 0.26)
var player: Player
var _rest: float = 0.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	position = Vector2(56.0, 124.0)
	modulate.a = 0.0


func _process(delta: float) -> void:
	if player == null:
		return
	var l: Magazine = player.left_mag
	var r: Magazine = player.right_mag
	_rest = 3.0 if not l.full() or not r.full() or player.reload.on() or l.flash > 0.0 or player.player_input.is_locked_on() else maxf(0.0, _rest - delta)
	var on: bool = not player._dead and not player.player_input.scripted and _rest > 0.0
	modulate.a = move_toward(modulate.a, 1.0 if on else 0.0, delta * (8.0 if on else 3.0))
	visible = modulate.a > 0.0
	if visible:
		queue_redraw()


func _draw() -> void:
	_row(player.left_mag, 0, "L")
	_row(player.right_mag, 1, "R")


func _row(m: Magazine, i: int, letter: String) -> void:
	var y: float = 23.0 * float(i)
	var loading: bool = not player.reload.home[i]
	var lit: float = float(m.left)
	if loading:
		lit = float(Magazine.SHOTS) * clampf(player.reload.k[i] / Reload.HOME, 0.0, 1.0)
	var c: Color = (DRY if loading or m.left <= LOW else BLUE).lerp(Color.WHITE, m.flash)
	draw_string_outline(LETTERS, Vector2(0.0, y + 12.0), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 5, Color(0, 0, 0, 0.6))
	draw_string(LETTERS, Vector2(0.0, y + 12.0), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, c)
	for j in Magazine.SHOTS:
		var r := Rect2(Vector2(18.0 + STEP * float(j), y), ROUND)
		draw_rect(r.grow(1.5), Color(0.0, 0.01, 0.03, 0.5))
		draw_rect(r, Color(c, 0.95 if float(j) + 0.5 <= lit else 0.16))
