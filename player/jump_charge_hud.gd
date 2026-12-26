extends Control
## Sci-fi bottom-center HIGH JUMP charge meter shown while the player holds the
## jump button on the ground: one thin line, blue and then white. Hidden
## whenever idle, dead, returning to menu, or on remote peers.
##
## Purely local feedback: reads the Player's server-side jump charge state each
## frame. No node churn; the label only re-fills when its state/percent changes.

const STATE_CHARGING: int = 2  # matches Player.JumpChargeState.CHARGING
const STATE_FULL: int = 3      # matches Player.JumpChargeState.FULL
const ThinBar = preload("res://player/thin_bar.gd")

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
	_label.self_modulate.a = 0.0 # the ring says it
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


func _draw() -> void:
	if not _active:
		return
	# One thin line that opens from the middle, like the others.
	var p: float = clampf(charge_progress, 0.0, 1.0)
	var col: Color = Color(0.34, 0.66, 1.0).lerp(Color(0.96, 0.99, 1.0), smoothstep(0.5, 1.0, p))
	var bar := Rect2(size.x * 0.5 - 90.0, size.y * 0.5 - 1.5, 180.0, 3.0)
	ThinBar.draw(self, bar, p, 0.0, col, 0.35 + 0.25 * sin(_t * 5.0) if is_full else 0.0, true)
