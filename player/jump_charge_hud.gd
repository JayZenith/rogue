extends Control
## Sci-fi bottom-center HIGH JUMP charge meter shown while the player holds the
## jump button on the ground. Segments fill cyan -> amber -> white, the label
## reads "HIGH JUMP n%" and pulses as "MAX HIGH JUMP" at full charge. Hidden
## whenever idle, dead, returning to menu, or on remote peers.
##
## Purely local feedback: reads the Player's server-side jump charge state each
## frame. No node churn; the label only re-fills when its state/percent changes.

const STATE_CHARGING: int = 2  # matches Player.JumpChargeState.CHARGING
const STATE_FULL: int = 3      # matches Player.JumpChargeState.FULL
const BAR_SEGMENTS: int = 10
const COL_CYAN := Color(0.35, 0.9, 1.0)
const COL_AMBER := Color(1.0, 0.7, 0.2)
const COL_WHITE := Color(1.0, 0.98, 0.9)

# Public state (readable for tests/debugging).
var charge_progress: float = 0.0
var is_full: bool = false

var _active: bool = false
var _hidden_for_peer: bool = false
var _player: Node = null
var _label: Label = null
var _t: float = 0.0
var _label_state: int = -1
var _label_pct: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Bottom-center strip, clear of the bottom-left hull panel, the center
	# charge-shot ring, the upper status label and the death overlay.
	anchor_left = 0.5
	anchor_top = 1.0
	anchor_right = 0.5
	anchor_bottom = 1.0
	offset_left = -130.0
	offset_right = 130.0
	offset_top = -92.0
	offset_bottom = -28.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	visible = false
	# Parent is the player's HUD CanvasLayer; the Player body is its parent.
	var hud_parent: Node = get_parent()
	if hud_parent != null and hud_parent.get_parent() != null:
		_player = hud_parent.get_parent()
	# Only the local authority player draws the high-jump meter.
	if _player != null:
		var inp: Node = _player.get_node_or_null(^"InputSynchronizer")
		if inp != null and inp.get_multiplayer_authority() != multiplayer.get_unique_id():
			_hidden_for_peer = true
			set_process(false)
			set_process_unhandled_input(false)
	if _hidden_for_peer:
		return
	_label = Label.new()
	_label.name = "JumpChargeLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.position = Vector2(0.0, 5.0)
	_label.size = Vector2(260.0, 24.0)
	_label.add_theme_font_size_override(&"font_size", 16)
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
		_active = false
		is_full = false
		charge_progress = 0.0
		_hide_all()
		return
	var st_val: Variant = _player.get("jump_charge_state")
	var ratio_val: Variant = _player.get("jump_charge_ratio")
	var st: int = int(st_val) if (st_val is int or st_val is float) else 0
	var ratio: float = clampf(float(ratio_val), 0.0, 1.0) if (ratio_val is int or ratio_val is float) else 0.0
	var active: bool = st == STATE_CHARGING or st == STATE_FULL
	if not active:
		_active = false
		is_full = false
		charge_progress = 0.0
		_hide_all()
		return
	_active = true
	is_full = st == STATE_FULL
	charge_progress = 1.0 if is_full else ratio
	_t += delta
	if not visible:
		visible = true
	if _label != null and not _label.visible:
		_label.visible = true
	_update_label()
	queue_redraw()


func _hide_all() -> void:
	if _label != null and _label.visible:
		_label.visible = false
	if visible:
		visible = false


func _update_label() -> void:
	if _label == null:
		return
	if is_full:
		var pulse: float = 0.5 + 0.5 * sin(_t * 11.0)
		_apply_label_style(1)
		if _label_state != 1 or _label_pct != 100:
			_label.text = "MAX HIGH JUMP"
			_label_pct = 100
		_label.modulate = Color(1.0, 1.0, 1.0, 0.82 + 0.18 * pulse)
		return
	var pct: int = clampi(int(round(charge_progress * 100.0)), 0, 100)
	if _label_state != 0 or _label_pct != pct:
		_apply_label_style(0)
		_label.text = "HIGH JUMP %d%%" % pct
		_label_pct = pct
	_label.modulate = Color(1.0, 1.0, 1.0, 0.9)


func _apply_label_style(style: int) -> void:
	if _label == null or _label_state == style:
		return
	_label_state = style
	_label_pct = -1
	if style == 1:
		_label.add_theme_color_override(&"font_color", Color(1.0, 0.95, 0.82, 1.0))
	else:
		_label.add_theme_color_override(&"font_color", Color(0.8, 0.94, 1.0, 1.0))


func _charge_color(p: float) -> Color:
	if p < 0.62:
		return COL_CYAN.lerp(COL_AMBER, clampf(p / 0.62, 0.0, 1.0))
	return COL_AMBER.lerp(COL_WHITE, clampf((p - 0.62) / 0.38, 0.0, 1.0))


func _draw() -> void:
	if not _active:
		return
	var w: float = size.x
	var p: float = clampf(charge_progress, 0.0, 1.0)
	var full: bool = is_full
	var pulse: float = 0.5 + 0.5 * sin(_t * 11.0) if full else 0.0
	var col: Color = _charge_color(p)
	var h: float = size.y
	# Full dark backing plate so the label + bar stay readable over bright
	# world FX (the feet charge ring sits behind this spot on screen).
	draw_rect(Rect2(0.0, 0.0, w, h), Color(0.025, 0.045, 0.075, 0.88), true)
	draw_rect(Rect2(0.0, 0.0, 3.0, h), Color(col.r, col.g, col.b, 0.9), true)
	draw_rect(Rect2(w - 3.0, 0.0, 3.0, h), Color(col.r, col.g, col.b, 0.9), true)
	draw_rect(Rect2(0.0, 0.0, w, 2.0), Color(col.r, col.g, col.b, 0.65 + 0.35 * pulse), true)
	draw_rect(Rect2(0.0, h - 2.0, w, 2.0), Color(col.r, col.g, col.b, 0.35 + 0.3 * pulse), true)
	var bar_x: float = 12.0
	var bar_y: float = 33.0
	var bar_h: float = 20.0
	var bar_w: float = w - 24.0
	draw_rect(Rect2(bar_x - 3.0, bar_y - 3.0, bar_w + 6.0, bar_h + 6.0), Color(0.02, 0.035, 0.055, 0.96), true)
	# Segmented fill.
	var gap: float = 3.0
	var seg_w: float = (bar_w - gap * float(BAR_SEGMENTS - 1)) / float(BAR_SEGMENTS)
	var hot: Color = col.lerp(Color(1.0, 1.0, 1.0), 0.3 * pulse if full else 0.0)
	for i in BAR_SEGMENTS:
		var x0: float = bar_x + float(i) * (seg_w + gap)
		var rect := Rect2(x0, bar_y, seg_w, bar_h)
		draw_rect(rect, Color(0.075, 0.125, 0.185, 0.95), true)
		var fill: float = clampf(p * float(BAR_SEGMENTS) - float(i), 0.0, 1.0)
		if fill > 0.001:
			draw_rect(Rect2(rect.position, Vector2(rect.size.x * fill, rect.size.y)), Color(hot.r, hot.g, hot.b, 0.26 + 0.26 * pulse), true)
			draw_rect(Rect2(rect.position + Vector2(0.0, 3.0), Vector2(rect.size.x * fill, rect.size.y - 6.0)), hot, true)
	# Bright leading-edge bead while filling.
	if p > 0.001 and not full:
		var lx: float = bar_x + bar_w * p
		draw_line(Vector2(lx, bar_y - 2.0), Vector2(lx, bar_y + bar_h + 2.0), Color(1.0, 1.0, 1.0, 0.92), 2.0, true)
		draw_circle(Vector2(lx, bar_y - 2.0), 3.0, Color(1.0, 0.98, 0.92, 0.95))
	# Ready pulse frame at full charge.
	if full:
		draw_rect(Rect2(5.0, 3.0, w - 10.0, h - 6.0), Color(1.0, 0.95, 0.82, 0.2 + 0.4 * pulse), false, 2.0)
