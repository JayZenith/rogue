extends Control
## The player's health: one thin line, top left. Unhurt and left alone, it goes away.

const ThinBar = preload("res://player/thin_bar.gd")
const SIZE := Vector2(260.0, 4.0)
const LINGER: float = 4.0

var _player: Node = null
var _ratio: float = 1.0
var _shown: float = 1.0
var _ghost: float = 1.0
var _ghost_wait: float = 0.0
var _hurt: float = 0.0
var _seen: float = 0.0 # seconds it stays up
var _t: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(56.0, 50.0)
	size = SIZE
	modulate.a = 0.0
	var layer: Node = get_parent()
	if layer != null:
		_player = layer.get_parent()
	if _player != null:
		var inp: Node = _player.get_node_or_null(^"InputSynchronizer")
		if inp != null and inp.get_multiplayer_authority() != multiplayer.get_unique_id():
			visible = false
			set_process(false)


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var was: float = _ratio
	_ratio = clampf(float(_player.get(&"health")) / maxf(float(_player.get(&"max_health")), 1.0), 0.0, 1.0)
	if _ratio < was:
		_hurt = 1.0
		_ghost_wait = 0.7
	if _ratio != was:
		_seen = LINGER
	_t += delta
	_seen = maxf(_seen - delta, 0.0)
	_hurt = maxf(_hurt - delta * 2.5, 0.0)
	_ghost_wait = maxf(_ghost_wait - delta, 0.0)
	_shown = lerpf(_shown, _ratio, 1.0 - exp(-16.0 * delta))
	if _ghost_wait <= 0.0:
		_ghost = move_toward(_ghost, _shown, delta * 0.45)
	_ghost = maxf(_ghost, _shown)
	var want: float = 0.0
	if _seen > 0.0:
		want = 1.0
	elif _ratio < 0.3:
		want = 0.75 + 0.2 * sin(_t * 4.0)
	elif _ratio < 0.999:
		want = 0.5
	modulate.a = move_toward(modulate.a, want, delta * (6.0 if want > modulate.a else 0.8))
	if modulate.a > 0.0:
		queue_redraw()


func _draw() -> void:
	var color: Color = Color(1.0, 0.16, 0.10).lerp(Color(0.80, 0.92, 1.0), smoothstep(0.2, 0.8, _shown))
	ThinBar.draw(self, Rect2(Vector2.ZERO, SIZE), _shown, _ghost, color, _hurt, false)
