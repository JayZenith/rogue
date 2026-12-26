extends Control
## Small always-on hip-fire reticle drawn at screen center while not aiming.
## Independent of the aim camera animation / Crosshair fade; fades out while
## aiming so only the existing aimed crosshair is shown.

const AIM_FADE_SPEED: float = 12.0
const PULSE_DECAY: float = 7.5

var _alpha: float = 1.0
var _pulse: float = 0.0
var _dirty: bool = true
var _off := Vector2.ZERO
var _hidden_for_peer: bool = false
var _player: Node = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_top = 0.5
	anchor_right = 0.5
	anchor_bottom = 0.5
	offset_left = -32.0
	offset_top = -32.0
	offset_right = 32.0
	offset_bottom = 32.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	_alpha = 1.0
	modulate = Color(1.0, 1.0, 1.0, 1.0)
	visible = true
	# Parent is the player's HUD CanvasLayer; the Player body is its parent.
	var hud_parent: Node = get_parent()
	if hud_parent != null and hud_parent.get_parent() != null:
		_player = hud_parent.get_parent()
	# Only the local authority player draws a reticle (avoids remote copies).
	var p: Node = _player
	var inp: Node = p.get_node_or_null(^"InputSynchronizer") if p != null else null
	if inp != null and inp.get_multiplayer_authority() != multiplayer.get_unique_id():
		_hidden_for_peer = true
		visible = false
		set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	if _hidden_for_peer:
		return
	var p: Node = _player
	if p == null or not is_instance_valid(p):
		return
	var aiming_now: bool = false
	var inp: Variant = p.get("player_input")
	if inp != null:
		var aim_val: Variant = inp.get("aiming")
		if aim_val is bool:
			aiming_now = aim_val
		# Locked on, it is wherever he is really pointing.
		var off: Vector2 = inp.call(&"aim_spot") - get_viewport_rect().size * 0.5 if inp.camera_camera.is_inside_tree() else Vector2.ZERO
		if not off.is_equal_approx(_off):
			_off = off
			offset_left = -32.0 + off.x
			offset_right = 32.0 + off.x
			offset_top = -32.0 + off.y
			offset_bottom = 32.0 + off.y
	var dead_val: Variant = p.get("_dead")
	var menu_val: Variant = p.get("_menu_return_requested")
	var dead: bool = (dead_val is bool and dead_val) or (menu_val is bool and menu_val)
	var not_his: bool = inp != null and inp.get("scripted") == true # nothing to aim while somebody else has the camera
	var target_alpha: float = 0.0 if (aiming_now or dead or not_his) else 1.0
	var prev_alpha: float = _alpha
	var prev_pulse: float = _pulse
	_alpha = move_toward(_alpha, target_alpha, delta * AIM_FADE_SPEED)
	_pulse = maxf(0.0, _pulse - delta * PULSE_DECAY)
	if not is_equal_approx(_alpha, prev_alpha) or not is_equal_approx(_pulse, prev_pulse):
		_dirty = true
	if _alpha <= 0.001:
		if visible:
			visible = false
		return
	if not visible:
		visible = true
		_dirty = true
	modulate.a = _alpha
	if _dirty:
		_dirty = false
		queue_redraw()


## Brief expanding pulse when a shot is fired.
func pulse(strength: float = 1.0) -> void:
	_pulse = clampf(maxf(_pulse, strength), 0.0, 1.5)
	_dirty = true


func _draw() -> void:
	# A point and four short marks that open when he fires. Dark under light, so it reads on snow and on black.
	var c: Vector2 = size * 0.5
	var gap: float = 6.0 + _pulse * 6.0
	var tick: float = 4.5
	for i in 4:
		var d := Vector2.RIGHT.rotated(float(i) * PI * 0.5)
		draw_line(c + d * (gap - 1.0), c + d * (gap + tick + 1.0), Color(0.0, 0.01, 0.03, 0.55), 3.6, true)
		draw_line(c + d * gap, c + d * (gap + tick), Color(0.88, 0.96, 1.0, 0.95), 1.6, true)
	draw_circle(c, 2.6, Color(0.0, 0.01, 0.03, 0.55))
	draw_circle(c, 1.5, Color(1.0, 1.0, 1.0, 1.0))
