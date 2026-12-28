extends Control
## Sci-fi charge ring drawn around the screen-center reticle while the player
## holds the shooting button. Fills blue -> white around the hip-fire
## reticle / aimed crosshair / lock-on view, pulses when fully charged, and
## briefly shatters (fizzle) when taking damage cancels the charge. Hidden
## whenever the player is not charging or is dead.
##
## The left arm has its own: the same ring, and outside the right one's when both are building.
##
## Purely local feedback: reads the Player's server-side charge state each frame.
## No per-frame allocations or node churn; only redraws while visible.

const STATE_CHARGING: int = 2  # matches Player.ChargeState.CHARGING
const STATE_FULL: int = 3      # matches Player.ChargeState.FULL
const RING_RADIUS: float = 38.0
const CANCEL_TIME: float = 0.42
const COL_BLUE := Color(0.30, 0.62, 1.0)
const COL_ICE := Color(0.58, 0.84, 1.0)
const COL_WHITE := Color(0.96, 0.99, 1.0)
const COL_CANCEL := Color(1.0, 0.36, 0.24)

# Public state (readable for tests/debugging).
var charge_progress: float = 0.0
var is_full: bool = false
var canceling: bool = false

var _left: float = 0.0
var _left_t: float = 0.0
var _cancel_t: float = 0.0
var _cancel_from: float = 0.5
var _active: bool = false
var _hidden_for_peer: bool = false
var _player: Node = null
var _label: Label = null
var _t: float = 0.0
var _label_state: int = -1
var _label_pct: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_top = 0.5
	anchor_right = 0.5
	anchor_bottom = 0.5
	offset_left = -110.0
	offset_top = -110.0
	offset_right = 110.0
	offset_bottom = 110.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	visible = false
	# Parent is the player's HUD CanvasLayer; the Player body is its parent.
	var hud_parent: Node = get_parent()
	if hud_parent != null and hud_parent.get_parent() != null:
		_player = hud_parent.get_parent()
	# Only the local authority player draws the charge ring.
	if _player != null:
		var inp: Node = _player.get_node_or_null(^"InputSynchronizer")
		if inp != null and inp.get_multiplayer_authority() != multiplayer.get_unique_id():
			_hidden_for_peer = true
			set_process(false)
			set_process_unhandled_input(false)
	if _hidden_for_peer:
		return
	_label = Label.new()
	_label.self_modulate.a = 0.0 # the ring says it
	_label.name = "ChargeLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.position = Vector2(0.0, 164.0)
	_label.size = Vector2(220.0, 24.0)
	_label.add_theme_font_size_override(&"font_size", 17)
	_label.add_theme_color_override(&"font_outline_color", Color(0.01, 0.02, 0.04, 0.92))
	_label.add_theme_constant_override(&"outline_size", 5)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.visible = false
	_label.visible = false
	add_child(_label)
	_label = null


func _process(delta: float) -> void:
	if _hidden_for_peer:
		return
	if _player == null or not is_instance_valid(_player):
		_hide_all()
		return
	var dead_val: Variant = _player.get("_dead")
	var menu_val: Variant = _player.get("_menu_return_requested")
	var dead: bool = (dead_val is bool and dead_val) or (menu_val is bool and menu_val)
	if dead:
		# Death overlay owns the screen: never draw the charge ring over it.
		canceling = false
		_cancel_t = 0.0
		_active = false
		_hide_all()
		return
	var arm: Node = _player.get("left_gun")
	_left = float(arm.get(&"ch")) if arm != null and arm.get(&"charging") == true else -1.0
	var st_val: Variant = _player.get("charge_state")
	var ratio_val: Variant = _player.get("charge_ratio")
	var st: int = int(st_val) if (st_val is int or st_val is float) else 0
	var ratio: float = clampf(float(ratio_val), 0.0, 1.0) if (ratio_val is int or ratio_val is float) else 0.0
	var active: bool = st == STATE_CHARGING or st == STATE_FULL
	if active:
		_active = true
		canceling = false
		_cancel_t = 0.0
		is_full = st == STATE_FULL
		charge_progress = 1.0 if is_full else ratio
		_t += delta
		if not visible:
			visible = true
		if _label != null and not _label.visible:
			_label.visible = true
		_update_label()
		queue_redraw()
		return
	_active = false
	if _left >= 0.0 and _cancel_t <= 0.0:
		_t += delta
		visible = true
		queue_redraw()
		return
	if _cancel_t > 0.0:
		_cancel_t = maxf(0.0, _cancel_t - delta)
		if _cancel_t > 0.0:
			canceling = true
			charge_progress = 0.0
			is_full = false
			_t += delta
			if not visible:
				visible = true
			if _label != null and not _label.visible:
				_label.visible = true
			_update_label()
			queue_redraw()
			return
		canceling = false
		_hide_all()
		return
	charge_progress = 0.0
	is_full = false
	canceling = false
	_hide_all()


## Called by the player when real damage interrupts an active charge.
func on_charge_canceled(from_ratio: float = 0.5) -> void:
	if _hidden_for_peer:
		return
	_cancel_from = clampf(from_ratio, 0.15, 1.0)
	_cancel_t = CANCEL_TIME
	canceling = true
	is_full = false
	charge_progress = 0.0
	_t += 0.05
	if _player != null and is_instance_valid(_player) and bool(_player.get("_dead")):
		return
	visible = true
	if _label != null:
		_label.visible = true
		_apply_label_style(2)
		_label.text = "CHARGE INTERRUPTED"
		_label.modulate = Color(1.0, 1.0, 1.0, 0.95)
	queue_redraw()


func _hide_all() -> void:
	if _label != null and _label.visible:
		_label.visible = false
	if visible:
		visible = false


func _update_label() -> void:
	if _label == null:
		return
	if canceling:
		var fade: float = clampf(_cancel_t / CANCEL_TIME, 0.0, 1.0)
		_apply_label_style(2)
		_label.text = "CHARGE INTERRUPTED"
		_label.modulate = Color(1.0, 1.0, 1.0, 0.45 + 0.5 * fade)
		return
	if is_full:
		var pulse: float = 0.5 + 0.5 * sin(_t * 11.0)
		_apply_label_style(1)
		_label.text = "MAX CHARGE"
		_label.modulate = Color(1.0, 1.0, 1.0, 0.8 + 0.2 * pulse)
		return
	var pct: int = clampi(int(round(charge_progress * 100.0)), 0, 100)
	if _label_state != 0 or _label_pct != pct:
		_apply_label_style(0)
		_label.text = "CHARGE %d%%" % pct
		_label_pct = pct
	_label.modulate = Color(1.0, 1.0, 1.0, 0.88)


func _apply_label_style(style: int) -> void:
	if _label == null or _label_state == style:
		return
	_label_state = style
	_label_pct = -1
	if style == 2:
		_label.add_theme_color_override(&"font_color", Color(1.0, 0.7, 0.55, 1.0))
	elif style == 1:
		_label.add_theme_color_override(&"font_color", Color(1.0, 0.95, 0.82, 1.0))
	else:
		_label.add_theme_color_override(&"font_color", Color(0.8, 0.94, 1.0, 1.0))


func _charge_color(p: float) -> Color:
	if p < 0.75:
		return COL_BLUE.lerp(COL_ICE, p / 0.75)
	return COL_ICE.lerp(COL_WHITE, clampf((p - 0.75) / 0.25, 0.0, 1.0))


func _draw() -> void:
	var c: Vector2 = size * 0.5
	if canceling:
		_draw_cancel(c)
		return
	if _left >= 0.0:
		_ring(c, _left, _left >= 1.0, 17.0 if _active else 0.0)
	if _active:
		_ring(c, clampf(charge_progress, 0.0, 1.0), is_full, 0.0)


func _ring(c: Vector2, p: float, full: bool, out: float) -> void:
	var col: Color = _charge_color(p)
	# It closes in as it fills. Full, it is one clean ring and a quiet breath.
	var breath: float = 0.5 + 0.5 * sin(_t * 5.0) if full else 0.0
	var r: float = lerpf(RING_RADIUS + 9.0, RING_RADIUS - 6.0, 1.0 - pow(1.0 - p, 2.0)) + out
	draw_arc(c, r, 0.0, TAU, 64, Color(0.0, 0.01, 0.03, 0.42), 5.0, true)
	draw_arc(c, r, 0.0, TAU, 64, Color(0.7, 0.85, 1.0, 0.20), 1.2, true)
	if p > 0.001:
		var start_a: float = -PI * 0.5
		var end_a: float = start_a + TAU * p
		draw_arc(c, r, start_a, end_a, 72, Color(col, 0.20 + 0.10 * breath), 7.0, true)
		draw_arc(c, r, start_a, end_a, 72, Color(col, 0.98), 2.4, true)
	# One notch for each extra hit it will land.
	for i in 4:
		var a: float = -PI * 0.5 + TAU * float(i) / 4.0
		var on: bool = p >= float(i) / 4.0 + 0.001
		var d := Vector2.from_angle(a)
		draw_line(c + d * (r + 5.0), c + d * (r + (10.0 if on else 7.5)), Color(col, 0.95) if on else Color(0.7, 0.85, 1.0, 0.25), 1.8, true)
	if full:
		draw_arc(c, r + 5.0 + 2.0 * breath, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.16 + 0.12 * breath), 1.2, true)


func _draw_cancel(c: Vector2) -> void:
	var k: float = 1.0 - clampf(_cancel_t / CANCEL_TIME, 0.0, 1.0)
	var fade: float = clampf(1.0 - k, 0.0, 1.0)
	# Shatter starts from a clearly visible ring no matter how early the charge
	# was interrupted, so the feedback never collapses into a tiny cluster.
	var base_r: float = RING_RADIUS * (0.62 + 0.38 * _cancel_from)
	# Initial red burst ring flashing outward.
	if k < 0.5:
		var fk: float = k / 0.5
		draw_arc(c, base_r + 12.0 * fk, 0.0, TAU, 56, Color(COL_CANCEL.r, COL_CANCEL.g, COL_CANCEL.b, 0.55 * (1.0 - fk)), 3.6, true)
	# Shattered ring pieces flying outward and fading.
	for i in 14:
		var a0: float = -PI * 0.5 + TAU * float(i) / 14.0 + k * 0.55
		var span: float = TAU / 14.0 * 0.58
		var rr: float = base_r + (22.0 + 11.0 * float(i % 3)) * k
		draw_arc(c, rr, a0, a0 + span, 10, Color(0.0, 0.01, 0.02, 0.5 * fade), 6.0, true)
		draw_arc(c, rr, a0, a0 + span, 10, Color(COL_CANCEL.r, COL_CANCEL.g, COL_CANCEL.b, 0.95 * fade), 3.0 + 1.6 * (1.0 - fade), true)
	# Fizzling sparks flying outward.
	for j in 14:
		var ang: float = TAU * (float(j) * 0.6180339 + 0.13)
		var dir := Vector2(cos(ang), sin(ang))
		var d0: float = base_r * 0.75 + k * (30.0 + 20.0 * float(j % 4))
		var len_j: float = (5.0 + 5.0 * float((j * 7) % 3)) * fade
		draw_line(c + dir * d0, c + dir * (d0 + len_j), Color(1.0, 0.72, 0.4, 0.9 * fade), 2.4, true)
