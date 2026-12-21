extends Control
## Screen-space boss health bar shown during the Giant Robot encounter.
## Sits top-center (logical 1920-wide canvas, clear of the top-left objective
## panel and the bottom-left hull panel). Finds the boss dynamically, shows
## while it is emerging/active, smoothly tracks health, flashes on damage, and
## hides on death, dormant state, player death or menu return. Local player
## only; no per-frame node churn.

const BOSS_NAME: StringName = &"GiantRobot"
const FIND_INTERVAL: float = 0.25
const BAR_WIDTH: float = 520.0
const BAR_HEIGHT: float = 18.0
const TOP_OFFSET: float = 34.0
const SEGMENTS: int = 20
const SHOW_STATE_EMERGING: int = 1
const SHOW_STATE_ACTIVE: int = 2

const COL_BG := Color(0.02, 0.03, 0.055, 0.82)
const COL_PANEL_EDGE := Color(0.95, 0.22, 0.12, 0.75)
const COL_TRACK := Color(0.09, 0.10, 0.13, 0.95)
const COL_FILL_LOW := Color(0.95, 0.16, 0.08, 1.0)
const COL_FILL_HIGH := Color(1.0, 0.48, 0.16, 1.0)
const COL_TITLE := Color(0.96, 0.92, 0.88, 1.0)
const COL_VALUE := Color(1.0, 0.78, 0.58, 1.0)
const COL_FLASH := Color(1.0, 0.98, 0.9, 1.0)

var _player: Node = null
var _boss: Node = null
var _hidden_for_peer: bool = false
var _max_health: float = 40.0
var _shown_ratio: float = 1.0
var _target_ratio: float = 1.0
var _alpha: float = 0.0
var _hit_flash: float = 0.0
var _t: float = 0.0
var _find_cd: float = 0.0
var _last_health: float = -1.0
var _last_value_text: String = ""
var _dirty: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	visible = false
	modulate.a = 0.0
	# Parent is the player's HUD CanvasLayer; the Player body is its parent.
	var hud_parent: Node = get_parent()
	if hud_parent != null and hud_parent.get_parent() != null:
		_player = hud_parent.get_parent()
	if _player != null:
		var inp: Node = _player.get_node_or_null(^"InputSynchronizer")
		if inp != null and inp.get_multiplayer_authority() != multiplayer.get_unique_id():
			_hidden_for_peer = true
			set_process(false)
	if _hidden_for_peer:
		return
	_find_boss()


func _find_boss() -> void:
	_boss = null
	if not is_inside_tree():
		return
	var found: Node = get_tree().root.find_child(String(BOSS_NAME), true, false)
	if found != null and is_instance_valid(found):
		_boss = found
		_max_health = _resolve_max_health(found)
		var h_val: Variant = found.get("health")
		if h_val is int or h_val is float:
			_last_health = float(h_val)
			_target_ratio = clampf(float(h_val) / maxf(_max_health, 1.0), 0.0, 1.0)


func _resolve_max_health(boss_node: Node) -> float:
	var s: Variant = boss_node.get_script()
	if s is Script:
		var consts: Dictionary = (s as Script).get_script_constant_map()
		if consts.has("HITS_TO_KILL"):
			return maxf(float(consts["HITS_TO_KILL"]), 1.0)
	var hp_val: Variant = boss_node.get("max_health")
	if hp_val is int or hp_val is float:
		return maxf(float(hp_val), 1.0)
	return 40.0


func _process(delta: float) -> void:
	if _hidden_for_peer:
		return
	# Instant hide on player death / menu (never draw over the death overlay).
	if _player != null and is_instance_valid(_player):
		var dead_val: Variant = _player.get("_dead")
		var menu_val: Variant = _player.get("_menu_return_requested")
		if (dead_val is bool and dead_val) or (menu_val is bool and menu_val):
			_hide_now()
			return
	_find_cd -= delta
	if _boss == null or not is_instance_valid(_boss):
		_boss = null
		_hide_now()
		if _find_cd <= 0.0:
			_find_cd = FIND_INTERVAL
			_find_boss()
		return
	if not _boss.is_inside_tree() or _boss.is_queued_for_deletion():
		_boss = null
		_hide_now()
		return

	var state_val: Variant = _boss.get("state")
	var state: int = int(state_val) if (state_val is int or state_val is float) else -1
	var visible_val: Variant = _boss.get("visible")
	var boss_visible: bool = true if not (visible_val is bool) else bool(visible_val)
	var alive_val: Variant = _boss.get("health")
	var health: float = float(alive_val) if (alive_val is int or alive_val is float) else 0.0
	var show: bool = boss_visible and health > 0.0 and (state == SHOW_STATE_EMERGING or state == SHOW_STATE_ACTIVE or state < 0)
	if not show:
		_hide_now()
		return

	# Detect damage for the flash/pulse feedback.
	if _last_health >= 0.0 and health < _last_health - 0.001:
		_hit_flash = 1.0
	_last_health = health
	_target_ratio = clampf(health / maxf(_max_health, 1.0), 0.0, 1.0)
	_shown_ratio = lerpf(_shown_ratio, _target_ratio, 1.0 - exp(-10.0 * delta))
	if absf(_shown_ratio - _target_ratio) < 0.0015:
		_shown_ratio = _target_ratio
	_alpha = move_toward(_alpha, 1.0, delta * 5.5)
	_hit_flash = maxf(0.0, _hit_flash - delta * 5.0)
	_t += delta
	if not visible:
		visible = true
	modulate.a = _alpha
	queue_redraw()


func _hide_now() -> void:
	_alpha = 0.0
	_hit_flash = 0.0
	_shown_ratio = 1.0
	_target_ratio = 1.0
	_last_health = -1.0
	if visible:
		visible = false
	modulate.a = 0.0
	if _dirty:
		_dirty = true


func _draw() -> void:
	if _alpha <= 0.002:
		return
	var vw: float = size.x
	var w: float = minf(BAR_WIDTH, maxf(vw - 80.0, 260.0))
	var x: float = (vw - w) * 0.5
	var y: float = TOP_OFFSET
	var panel := Rect2(x - 18.0, y - 10.0, w + 36.0, 70.0)
	# Dark backing panel + subtle red edge accents.
	draw_rect(panel, COL_BG, true)
	draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 2.0), COL_PANEL_EDGE, true)
	draw_rect(Rect2(panel.position.x, panel.end.y - 2.0, panel.size.x, 2.0), COL_PANEL_EDGE * Color(1, 1, 1, 0.45), true)
	var pulse: float = 0.5 + 0.5 * sin(_t * 8.0)
	var flash: float = clampf(_hit_flash, 0.0, 1.0)

	# Title / value row.
	var font: Font = ThemeDB.fallback_font
	var title_col: Color = COL_TITLE.lerp(COL_FLASH, flash)
	draw_string(font, Vector2(x, y + 16.0), "GIANT ROBOT", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, title_col)
	var hp_int: int = int(ceil(clampf(_shown_ratio * _max_health, 0.0, _max_health)))
	var value_text: String = "%d / %d" % [hp_int, int(round(_max_health))]
	if value_text != _last_value_text:
		_last_value_text = value_text
	var val_col: Color = COL_VALUE.lerp(COL_FLASH, flash)
	draw_string(font, Vector2(x, y + 16.0), value_text, HORIZONTAL_ALIGNMENT_RIGHT, w, 18, val_col)

	# Bar track.
	var bar_y: float = y + 30.0
	draw_rect(Rect2(x, bar_y, w, BAR_HEIGHT), COL_TRACK, true)
	draw_rect(Rect2(x - 1.0, bar_y - 1.0, w + 2.0, 1.0), Color(0.5, 0.12, 0.08, 0.55), true)
	# Smooth fill.
	var ratio: float = clampf(_shown_ratio, 0.0, 1.0)
	if ratio > 0.0:
		var fill_w: float = w * ratio
		var fill_col: Color = COL_FILL_HIGH.lerp(COL_FILL_LOW, ratio)
		if flash > 0.005:
			fill_col = fill_col.lerp(COL_FLASH, flash * 0.6)
		fill_col.a = 1.0
		draw_rect(Rect2(x, bar_y, fill_w, BAR_HEIGHT), fill_col, true)
		# Bright top highlight on the fill.
		draw_rect(Rect2(x, bar_y, fill_w, 3.0), Color(1.0, 0.82, 0.68, 0.32 + 0.2 * pulse), true)
	# Segment separators (clean 20-step read).
	for i in range(1, SEGMENTS):
		var sx: float = x + w * float(i) / float(SEGMENTS)
		draw_line(Vector2(sx, bar_y), Vector2(sx, bar_y + BAR_HEIGHT), Color(0.02, 0.02, 0.03, 0.58), 1.5)
	# Border frame.
	draw_rect(Rect2(x - 1.0, bar_y - 1.0, w + 2.0, BAR_HEIGHT + 2.0), Color(0.7, 0.2, 0.12, 0.55), false, 1.5)
	if ratio >= 0.999:
		draw_rect(Rect2(x, bar_y, w, BAR_HEIGHT), Color(1.0, 0.9, 0.8, 0.10 + 0.08 * pulse), false, 1.0)
