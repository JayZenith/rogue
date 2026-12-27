extends Control
## The player's health: one solid bar, top left. It stays up for as long as there is anybody to fight.

const ThinBar = preload("res://player/thin_bar.gd")
const SIZE := Vector2(360.0, 14.0)
const LINGER: float = 4.0

var _player: Node = null
var _ratio: float = 1.0
var _shown: float = 1.0
var _ghost: float = 1.0
var _ghost_wait: float = 0.0
var _hurt: float = 0.0
var _lost: float = 0.0 ## how big the last hit was
var _seen: float = 0.0 # seconds it stays up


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
		_ghost_wait = 0.9
		_lost = clampf((was - _ratio) / 0.2, 0.3, 1.0)
		modulate.a = 1.0
	if _ratio != was:
		_seen = LINGER
	_seen = maxf(_seen - delta, 0.0)
	_hurt = maxf(_hurt - delta * 1.6, 0.0)
	_ghost_wait = maxf(_ghost_wait - delta, 0.0)
	_shown = lerpf(_shown, _ratio, 1.0 - exp(-16.0 * delta))
	if _ghost_wait <= 0.0:
		_ghost = move_toward(_ghost, _shown, delta * 0.45)
	_ghost = maxf(_ghost, _shown)
	var want: float = 0.0
	if _seen > 0.0:
		want = 1.0
	elif _ratio < 0.3:
		want = 0.95
	elif _ratio < 0.999:
		want = 0.85
	if want < 1.0 and _fighting():
		want = 1.0
	modulate.a = move_toward(modulate.a, want, delta * (6.0 if want > modulate.a else 0.8))
	if modulate.a > 0.0:
		queue_redraw()


func _fighting() -> bool:
	var bar: Variant = _player.get(&"_boss_health_hud")
	return bar is Control and (bar as Control).visible


func _draw() -> void:
	var color: Color = Color(1.0, 0.10, 0.06).lerp(Color(1.0, 0.60, 0.14), smoothstep(0.22, 0.45, _shown)).lerp(Color(0.36, 0.72, 1.0), smoothstep(0.5, 0.75, _shown))
	# It swells when he is hit, and jumps with it.
	var fat: float = 9.0 * _lost * _hurt
	var r := Rect2(Vector2(9.0 * _lost * _hurt * _hurt * sin(_hurt * 26.0), -fat * 0.5), SIZE + Vector2(0.0, fat))
	ThinBar.draw(self, r, _shown, _ghost, color, _hurt, false)
