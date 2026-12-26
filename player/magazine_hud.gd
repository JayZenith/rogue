extends Control
## Two arcs round the reticle: left gun on the left, right gun on the right. Six
## notches each, one a shot. Loading, the pair turn orange and are swept back up,
## and each snaps home white when its gun does.

const Magazine = preload("res://player/magazine.gd")
const Reload = preload("res://player/reload.gd")
const Ward = preload("res://effects_shared/ward.gd")
const Comfort = preload("res://effects_shared/comfort.gd")
const UI_FONT: Font = preload("res://menu/button_font.tres")
const R: float = 62.0
const SPAN: float = 0.86 ## half of one side, in radians
const BLUE := Color(0.62, 0.86, 1.0)
const DRY := Color(1.0, 0.56, 0.26)
const TIMES: int = 4 ## how often it is told what goes through one of those
static var _told: int = 0
var player: Player
var _was: bool = false
var _tell: float = 0.0
var _rest: float = 0.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	modulate.a = 0.0


func _process(delta: float) -> void:
	if player == null:
		return
	var l: Magazine = player.left_mag
	var r: Magazine = player.right_mag
	var shut: bool = is_instance_valid(Ward.now) and Ward.now.on()
	if shut and not _was:
		_told += 1
	_was = shut
	_tell = move_toward(_tell, 1.0 if shut and _told <= TIMES else 0.0, delta * 6.0)
	_rest = 1.2 if not l.full() or not r.full() or player.reload.on() or l.flash > 0.0 or shut else maxf(0.0, _rest - delta)
	var on: bool = not player._dead and not player.player_input.scripted and _rest > 0.0
	modulate.a = move_toward(modulate.a, 1.0 if on else 0.0, delta * (8.0 if on else 3.0))
	visible = modulate.a > 0.0
	if visible:
		queue_redraw()


func _draw() -> void:
	_side(player.left_mag, -1.0, 0)
	_side(player.right_mag, 1.0, 1)
	if _tell > 0.0:
		var s: String = "HOLD   " + (Comfort.named("charge") if Comfort.pad else "C")
		var w: float = UI_FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		draw_string_outline(UI_FONT, Vector2(-w * 0.5, R + 40.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 9, Color(0, 0, 0, 0.9 * _tell))
		draw_string(UI_FONT, Vector2(-w * 0.5, R + 40.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.97, 0.90, _tell))


func _side(m: Magazine, side: float, i: int) -> void:
	var loading: bool = player.reload.on() and not player.reload.home[i]
	var n: int = Magazine.SHOTS
	var step: float = SPAN * 2.0 / float(n)
	var lit: float = float(m.left)
	if loading:
		lit = float(n) * clampf(player.reload.k / (Reload.LEFT_IN if i == 0 else Reload.RIGHT_IN), 0.0, 1.0)
	for j in n:
		# From the bottom up, so it empties downwards.
		var a: float = SPAN - (float(j) + 0.5) * step
		var from: float = a - step * 0.38
		var to: float = a + step * 0.38
		if side < 0.0:
			from = PI - from
			to = PI - to
		# The last two are orange before they are gone.
		var c: Color = DRY if loading or m.left <= 2 else BLUE
		c = c.lerp(Color.WHITE, m.flash)
		var full: bool = float(j) + 0.5 <= lit
		var a_: float = 0.95 if full else 0.16
		var wide: float = 5.0 + 2.5 * m.flash
		if j == m.left and not loading and m.spent > 0.0:
			a_ = maxf(a_, m.spent)
			c = Color.WHITE
			wide += 4.0 * m.spent
		draw_arc(Vector2.ZERO, R, from, to, 6, Color(0.0, 0.01, 0.03, 0.50), wide + 3.5, true)
		draw_arc(Vector2.ZERO, R, from, to, 6, Color(c, a_), wide, true)
