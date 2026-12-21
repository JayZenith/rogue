extends Control
## Sci-fi charge ring drawn around the screen-center reticle while the player
## holds the shooting button. Fills cyan -> amber -> white around the hip-fire
## reticle / aimed crosshair / lock-on view, pulses when fully charged, and
## briefly shatters (fizzle) when taking damage cancels the charge. Hidden
## whenever the player is not charging or is dead.
##
## Purely local feedback: reads the Player's server-side charge state each frame.
## No per-frame allocations or node churn; only redraws while visible.

const STATE_CHARGING: int = 2  # matches Player.ChargeState.CHARGING
const STATE_FULL: int = 3      # matches Player.ChargeState.FULL
const RING_RADIUS: float = 38.0
const CANCEL_TIME: float = 0.42
const COL_CYAN := Color(0.35, 0.9, 1.0)
const COL_AMBER := Color(1.0, 0.7, 0.2)
const COL_WHITE := Color(1.0, 0.98, 0.9)
const COL_CANCEL := Color(1.0, 0.36, 0.24)

# Public state (readable for tests/debugging).
var charge_progress: float = 0.0
var is_full: bool = false
var canceling: bool = false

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
	if p < 0.62:
		return COL_CYAN.lerp(COL_AMBER, clampf(p / 0.62, 0.0, 1.0))
	return COL_AMBER.lerp(COL_WHITE, clampf((p - 0.62) / 0.38, 0.0, 1.0))


func _draw() -> void:
	var c: Vector2 = size * 0.5
	if canceling:
		# Dark backing plate keeps the interrupt callout legible over the robot.
		draw_rect(Rect2(15.0, 162.0, 190.0, 28.0), Color(0.07, 0.025, 0.02, 0.86), true)
		draw_rect(Rect2(15.0, 162.0, 3.0, 28.0), Color(COL_CANCEL.r, COL_CANCEL.g, COL_CANCEL.b, 0.95), true)
		draw_rect(Rect2(202.0, 162.0, 3.0, 28.0), Color(COL_CANCEL.r, COL_CANCEL.g, COL_CANCEL.b, 0.95), true)
		_draw_cancel(c)
		return
	if not _active:
		return
	var p: float = clampf(charge_progress, 0.0, 1.0)
	var full: bool = is_full
	var pulse: float = 0.0
	if full:
		pulse = 0.5 + 0.5 * sin(_t * 10.0)
	var col: Color = _charge_color(p)
	var r: float = RING_RADIUS + p * 2.0 + (2.0 + 2.5 * pulse if full else 0.0)
	# Dark backing plate under the percentage / MAX CHARGE label.
	draw_rect(Rect2(15.0, 162.0, 190.0, 28.0), Color(0.025, 0.045, 0.075, 0.84), true)
	draw_rect(Rect2(15.0, 162.0, 3.0, 28.0), Color(col.r, col.g, col.b, 0.9), true)
	draw_rect(Rect2(202.0, 162.0, 3.0, 28.0), Color(col.r, col.g, col.b, 0.9), true)
	# Dim base track.
	draw_arc(c, r, 0.0, TAU, 56, Color(0.0, 0.02, 0.05, 0.62), 6.5, true)
	draw_arc(c, r, 0.0, TAU, 56, Color(0.55, 0.72, 0.85, 0.20 + 0.10 * p), 2.2, true)
	# Filled progress arc, clockwise from the top.
	if p > 0.001:
		var start_a: float = -PI * 0.5
		var end_a: float = start_a + TAU * p
		draw_arc(c, r, start_a, end_a, 64, Color(col.r, col.g, col.b, 0.24 + 0.22 * pulse), 11.0 + 3.0 * pulse + 2.0 * p, true)
		draw_arc(c, r, start_a, end_a, 64, Color(col.r, col.g, col.b, 0.96), 4.2 + 1.2 * p, true)
		draw_arc(c, r, start_a, end_a, 64, Color(1.0, 1.0, 1.0, 0.72), 1.4, true)
		# Bright leading-edge bead.
		var lead: Vector2 = Vector2(cos(end_a), sin(end_a)) * r
		draw_circle(c + lead, 3.4 + 1.6 * pulse, Color(col.r, col.g, col.b, 0.32))
		draw_circle(c + lead, 1.9, Color(1.0, 0.98, 0.92, 0.95))
	# Twelve outer tick segments: lit ones grow with charge.
	for i in 12:
		var a: float = -PI * 0.5 + TAU * float(i) / 12.0
		var dir := Vector2(cos(a), sin(a))
		var lit: bool = full or (float(i) + 0.5) / 12.0 <= p
		var r0: float = r + 6.0
		if lit:
			var r1: float = r0 + 6.0
			draw_line(c + dir * r0, c + dir * r1, Color(col.r, col.g, col.b, 0.24), 5.0, true)
			draw_line(c + dir * r0, c + dir * r1, Color(col.r, col.g, col.b, 0.9), 2.0, true)
		else:
			draw_line(c + dir * r0, c + dir * (r0 + 3.5), Color(0.55, 0.7, 0.82, 0.3), 1.5, true)
	if full:
		# Expanding ready pulse ring.
		var pr: float = RING_RADIUS + 12.0 + 5.0 * pulse
		draw_arc(c, pr, 0.0, TAU, 56, Color(1.0, 0.95, 0.82, 0.14 + 0.24 * pulse), 2.4, true)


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
