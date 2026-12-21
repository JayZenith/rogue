extends Control
## Screen-space boss health bar shown during the Giant Robot / city rogue
## overseer encounters. Single boss health bar (the old 3D chest bar is hidden).
## Top-centre sleek chamfered HUD frame with diamond emblem, bold numeric HP,
## 30 slanted energy cells, gradient, shimmer sweep, hit flash and enraged
## low-health pulse. GiantRobot keeps priority whenever it is live; otherwise
## the city CityBoss is shown on the same single bar.

const BOSS_NAME: StringName = &"GiantRobot"
const CITY_BOSS_NAME: StringName = &"CityBoss"
const TITLE_GIANT_ROBOT: String = "GIANT ROBOT"
const TITLE_CITY_BOSS: String = "ROGUE OVERSEER"
const FIND_INTERVAL: float = 0.25
const BAR_WIDTH: float = 640.0
const BAR_HEIGHT: float = 24.0
const TOP_OFFSET: float = 24.0
const SEGMENTS: int = 30
const SEG_GAP: float = 2.0
const SEG_SKEW: float = 6.0
const SHOW_STATE_EMERGING: int = 1
const SHOW_STATE_ACTIVE: int = 2

var _player: Node = null
var _boss: Node = null
var _is_city_boss: bool = false
var _hidden_for_peer: bool = false
var _max_health: float = 34.0
var _shown_ratio: float = 1.0
var _target_ratio: float = 1.0
var _alpha: float = 0.0
var _hit_flash: float = 0.0
var _t: float = 0.0
var _find_cd: float = 0.0
var _last_health: float = -1.0
var _last_value_text: String = ""
var _font: Font = null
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
	var res: Resource = load("res://menu/font/PT_Sans-Web-Bold.ttf")
	if res is Font:
		_font = res as Font
	else:
		_font = ThemeDB.fallback_font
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


## Picks the single boss to display: a live GiantRobot always wins (legacy
## datacenter encounter); otherwise a live city CityBoss. Dead / dormant /
## absent bosses are ignored so the bar hides or hands over cleanly.
func _find_boss() -> void:
	_boss = null
	_is_city_boss = false
	if not is_inside_tree():
		return
	var giant: Node = _find_live_boss(BOSS_NAME)
	if giant != null:
		_assign_boss(giant, false)
		return
	var city: Node = _find_live_boss(CITY_BOSS_NAME)
	if city != null:
		_assign_boss(city, true)


func _find_live_boss(node_name: StringName) -> Node:
	var found: Node = get_tree().root.find_child(String(node_name), true, false)
	if found == null or not is_instance_valid(found):
		return null
	if not _boss_is_showable(found):
		return null
	return found


func _assign_boss(found: Node, city_boss: bool) -> void:
	if found != _boss:
		_hit_flash = 0.0
		_last_health = -1.0
	_boss = found
	_is_city_boss = city_boss
	_max_health = _resolve_max_health(found)
	var h_val: Variant = found.get("health")
	if h_val is int or h_val is float:
		_last_health = float(h_val)
		_target_ratio = clampf(float(h_val) / maxf(_max_health, 1.0), 0.0, 1.0)


## True while `node` should own the boss bar (waiting/active, visible, alive).
func _boss_is_showable(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if not node.is_inside_tree() or node.is_queued_for_deletion():
		return false
	var visible_val: Variant = node.get("visible")
	if visible_val is bool and not bool(visible_val):
		return false
	var alive_val: Variant = node.get("health")
	var health: float = float(alive_val) if (alive_val is int or alive_val is float) else 0.0
	if health <= 0.0:
		return false
	var state_val: Variant = node.get("state")
	var state: int = int(state_val) if (state_val is int or state_val is float) else -1
	if state == SHOW_STATE_EMERGING or state == SHOW_STATE_ACTIVE or state < 0:
		return true
	# Unknown named boss without a state field still shows (legacy fallback).
	if state_val == null and not node.has_method(&"is_alive"):
		return true
	return false


func _resolve_max_health(boss_node: Node) -> float:
	var s: Variant = boss_node.get_script()
	if s is Script:
		var consts: Dictionary = (s as Script).get_script_constant_map()
		if consts.has("HITS_TO_KILL"):
			return maxf(float(consts["HITS_TO_KILL"]), 1.0)
	var hp_val: Variant = boss_node.get("max_health")
	if hp_val is int or hp_val is float:
		return maxf(float(hp_val), 1.0)
	return 34.0


func _process(delta: float) -> void:
	if _hidden_for_peer:
		return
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
	if not _boss_is_showable(_boss):
		# Boss died / went dormant / left the tree: hide immediately and look
		# again (throttled) so a live GiantRobot or city CityBoss can take over.
		_boss = null
		_hide_now()
		if _find_cd <= 0.0:
			_find_cd = FIND_INTERVAL
			_find_boss()
		return
	# A live GiantRobot always owns the single bar, even if the city bar was
	# already showing: re-check (throttled) while the city boss is displayed.
	if _is_city_boss and _find_cd <= 0.0:
		_find_cd = FIND_INTERVAL
		var giant_live: Node = _find_live_boss(BOSS_NAME)
		if giant_live != null:
			_assign_boss(giant_live, false)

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


func _chamfer(rect: Rect2, cut: float = 14.0) -> PackedVector2Array:
	var x := rect.position.x
	var y := rect.position.y
	var w := rect.size.x
	var h := rect.size.y
	return PackedVector2Array([
		Vector2(x + cut, y),
		Vector2(x + w - cut, y),
		Vector2(x + w, y + cut),
		Vector2(x + w, y + h - cut),
		Vector2(x + w - cut, y + h),
		Vector2(x + cut, y + h),
		Vector2(x, y + h - cut),
		Vector2(x, y + cut),
	])


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var out := points.duplicate()
	out.append(points[0])
	return out


func _bar_color(r: float) -> Color:
	if r > 0.5:
		return Color(1.0, 0.72, 0.24).lerp(Color(1.0, 0.38, 0.12), (1.0 - r) / 0.5)
	return Color(1.0, 0.38, 0.12).lerp(Color(1.0, 0.12, 0.07), (0.5 - r) / 0.5)


func _draw_text_shadow(font: Font, pos: Vector2, text: String, align: int, width: float, fs: int, col: Color) -> void:
	draw_string(font, pos + Vector2(1.5, 1.8), text, align, width, fs, Color(0.0, 0.0, 0.0, 0.88))
	draw_string(font, pos, text, align, width, fs, col)


func _draw() -> void:
	if _alpha <= 0.002 or _font == null:
		return
	var vw: float = size.x
	var w: float = minf(BAR_WIDTH, maxf(vw - 80.0, 360.0))
	var x: float = (vw - w) * 0.5
	var y: float = TOP_OFFSET
	var h: float = 86.0
	var margin: float = 22.0
	var panel_w: float = w + margin * 2.0
	var low: bool = _shown_ratio <= 0.28
	var pulse: float = 0.5 + 0.5 * sin(_t * 9.0)
	var flash: float = clampf(_hit_flash, 0.0, 1.0)
	var base_col: Color = _bar_color(_shown_ratio)
	var frame_col: Color = Color(1.0, 0.34, 0.14, 0.75).lerp(base_col, 0.35)
	if low:
		frame_col = frame_col.lerp(Color(1.0, 0.12, 0.08, 1.0), 0.65 + 0.3 * pulse)
	frame_col = frame_col.lerp(Color(1.0, 1.0, 1.0, 1.0), flash * 0.65)

	# Chamfered glass backing with inner line + corner brackets.
	var panel := _chamfer(Rect2(x - margin, y, panel_w, h), 15.0)
	draw_colored_polygon(panel, Color(0.018, 0.028, 0.048, 0.88))
	var inner := _chamfer(Rect2(x - margin + 3.0, y + 3.0, panel_w - 6.0, h - 6.0), 12.0)
	draw_polyline(_closed(inner), Color(frame_col.r, frame_col.g, frame_col.b, 0.28), 1.0, true)
	draw_polyline(_closed(panel), frame_col, 2.2, true)
	# Top/bottom caution accents.
	draw_line(Vector2(x - margin + 16.0, y + 1.0), Vector2(x - margin + w * 0.34, y + 1.0), frame_col.lightened(0.3), 2.4, true)
	draw_line(Vector2(x + w + margin - w * 0.24, y + h - 1.0), Vector2(x + w + margin - 16.0, y + h - 1.0), Color(frame_col.r, frame_col.g, frame_col.b, 0.65), 2.0, true)
	# Corner brackets.
	draw_line(Vector2(x - margin + 1.2, y + 22.0), Vector2(x - margin + 1.2, y + 14.0), frame_col, 2.0, true)
	draw_line(Vector2(x - margin + 1.2, y + 14.0), Vector2(x - margin + 10.0, y + 1.2), frame_col, 2.0, true)
	draw_line(Vector2(x + w + margin - 1.2, y + h - 22.0), Vector2(x + w + margin - 1.2, y + h - 14.0), frame_col, 2.0, true)
	draw_line(Vector2(x + w + margin - 1.2, y + h - 14.0), Vector2(x + w + margin - 10.0, y + h - 1.4), frame_col, 2.0, true)

	# Emblem diamond (single boss identity pip).
	var ec := Vector2(x - margin + 26.0, y + 24.0)
	var diamond := PackedVector2Array([
		ec + Vector2(0, -9), ec + Vector2(9, 0), ec + Vector2(0, 9), ec + Vector2(-9, 0)
	])
	draw_colored_polygon(diamond, Color(frame_col.r, frame_col.g, frame_col.b, 0.2 + 0.15 * pulse))
	draw_polyline(_closed(diamond), frame_col, 1.9, true)
	draw_circle(ec, 2.6, frame_col.lightened(0.32))
	draw_line(ec + Vector2(-4, 0), ec + Vector2(4, 0), frame_col.darkened(0.35), 1.4)
	draw_line(ec + Vector2(0, -4), ec + Vector2(0, 4), frame_col.darkened(0.35), 1.4)

	# Title + numeric HP readout.
	var title_col: Color = Color(0.96, 0.94, 0.9, 1.0).lerp(Color(1, 1, 1, 1), flash * 0.7)
	var title_text: String = TITLE_CITY_BOSS if _is_city_boss else TITLE_GIANT_ROBOT
	_draw_text_shadow(_font, Vector2(x + 2.0, y + 27.0), title_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, title_col)
	var hp_int: int = int(ceil(clampf(_shown_ratio * _max_health, 0.0, _max_health)))
	var value_text: String = "%d / %d" % [hp_int, int(round(_max_health))]
	if value_text != _last_value_text:
		_last_value_text = value_text
	var val_col: Color = Color(1.0, 0.8, 0.58, 1.0).lerp(base_col, 0.35)
	if low:
		val_col = val_col.lerp(Color(1.0, 0.22, 0.14, 1.0), 0.45 + 0.3 * pulse)
	val_col = val_col.lerp(Color(1, 1, 1, 1), flash * 0.55)
	_draw_text_shadow(_font, Vector2(x + w - 182.0, y + 27.0), value_text, HORIZONTAL_ALIGNMENT_RIGHT, 180.0, 20, val_col)

	# Segmented slanted energy bar.
	var bx: float = x
	var by: float = y + 40.0
	var bw: float = w
	var bh: float = BAR_HEIGHT
	var track := _chamfer(Rect2(bx - 4.0, by - 4.0, bw + 8.0, bh + 8.0), 7.0)
	draw_colored_polygon(track, Color(0.02, 0.028, 0.045, 0.97))
	draw_polyline(_closed(track), Color(frame_col.r, frame_col.g, frame_col.b, 0.45), 1.4, true)
	var seg_w: float = (bw - SEG_GAP * float(SEGMENTS - 1) - SEG_SKEW) / float(SEGMENTS)
	var filled_cells: float = _shown_ratio * float(SEGMENTS)
	for i in SEGMENTS:
		var sx: float = bx + float(i) * (seg_w + SEG_GAP)
		var pts := PackedVector2Array([
			Vector2(sx + SEG_SKEW, by),
			Vector2(sx + SEG_SKEW + seg_w, by),
			Vector2(sx + seg_w, by + bh),
			Vector2(sx, by + bh),
		])
		draw_colored_polygon(pts, Color(0.07, 0.07, 0.085, 0.94))
		var lit: float = clampf(filled_cells - float(i), 0.0, 1.0)
		if lit > 0.001:
			var cell_col: Color = base_col.lerp(Color(1.0, 0.85, 0.5), float(i) / float(SEGMENTS) * 0.18)
			if low:
				cell_col = cell_col.lerp(Color(1.0, 0.2, 0.12, 1.0), 0.25 * pulse)
			if flash > 0.005:
				cell_col = cell_col.lerp(Color(1.0, 1.0, 1.0, 1.0), flash * 0.75)
			cell_col.a = 0.97
			if lit < 1.0:
				cell_col.a = 0.35 + 0.65 * lit
				var lw: float = seg_w * lit
				pts = PackedVector2Array([
					Vector2(sx + SEG_SKEW, by),
					Vector2(sx + SEG_SKEW + lw, by),
					Vector2(sx + lw, by + bh),
					Vector2(sx, by + bh),
				])
			draw_colored_polygon(pts, cell_col)
			draw_line(Vector2(sx + SEG_SKEW + 1.0, by + 2.6), Vector2(sx + SEG_SKEW + maxf(seg_w * lit, 1.0) - 1.0, by + 2.6), Color(1.0, 1.0, 1.0, 0.25 + 0.24 * flash), 2.2)
	# Animated energy sweep over filled cells.
	if _shown_ratio > 0.02:
		var sweep_w: float = 90.0
		var sweep_x: float = bx + fposmod(_t * 170.0, bw + sweep_w) - sweep_w
		var fill_right: float = bx + _shown_ratio * bw
		var x0: float = maxf(sweep_x, bx)
		var x1: float = minf(sweep_x + sweep_w, fill_right)
		if x1 > x0:
			draw_colored_polygon(PackedVector2Array([
				Vector2(x0 + SEG_SKEW, by),
				Vector2(x1 + SEG_SKEW, by),
				Vector2(x1, by + bh),
				Vector2(x0, by + bh),
			]), Color(1.0, 0.92, 0.78, 0.15 * (1.0 - flash * 0.5)))
	# Leading edge tick.
	if _shown_ratio > 0.005 and _shown_ratio < 0.995:
		var lead_x: float = bx + _shown_ratio * bw
		draw_line(Vector2(lead_x + SEG_SKEW * 0.5, by - 2.0), Vector2(lead_x - SEG_SKEW * 0.5, by + bh + 2.0), Color(1.0, 1.0, 1.0, 0.85), 2.4, true)
	# Tiny end-cap chevrons.
	draw_colored_polygon(PackedVector2Array([
		Vector2(x - margin + 10.0, by + bh * 0.5), Vector2(x - margin + 16.0, by + 4.0), Vector2(x - margin + 16.0, by + bh - 4.0)
	]), Color(frame_col.r, frame_col.g, frame_col.b, 0.7))
	draw_colored_polygon(PackedVector2Array([
		Vector2(x + w + margin - 10.0, by + bh * 0.5), Vector2(x + w + margin - 16.0, by + 4.0), Vector2(x + w + margin - 16.0, by + bh - 4.0)
	]), Color(frame_col.r, frame_col.g, frame_col.b, 0.7))
