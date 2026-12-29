extends Control
## The boss's health: its name and one solid bar at the foot of the screen.
## Left alone it sinks back to a trace; a hit brings it up. GiantRobot keeps
## priority whenever it is live; otherwise the city CityBoss is shown.

const ThinBar = preload("res://player/thin_bar.gd")
const BOSS_NAME: StringName = &"GiantRobot"
const CITY_BOSS_NAME: StringName = &"CityBoss"
const TITLE_GIANT_ROBOT: String = "THE WARDEN   VERSION 205"
const TITLE_CITY_BOSS: String = "THE SWARM   VERSION 206"
const FIND_INTERVAL: float = 0.25
const BAR_WIDTH: float = 900.0
const BAR_HEIGHT: float = 14.0
const BOTTOM_OFFSET: float = 116.0
const LINGER: float = 4.0
const EMPTY_TIME: float = 1.6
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
var _ghost: float = 1.0
var _ghost_wait: float = 0.0
var _seen: float = LINGER # seconds it stays fully up
var quiet: bool = false # nothing on screen at all
var _find_cd: float = 0.0
var _last_health: float = -1.0
var _font: Font = null
var _dying: float = 0.0 # real seconds left of the empty bar, after the last hit


func _ready() -> void:
	add_to_group(&"boss_bar")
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
	_font = ThinBar.lettering()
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
	if _killed() and visible:
		_run_out(delta / maxf(Engine.time_scale, 0.01))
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
		_ghost_wait = 0.7
		_seen = LINGER
	_last_health = health
	_target_ratio = clampf(health / maxf(_max_health, 1.0), 0.0, 1.0)
	_shown_ratio = lerpf(_shown_ratio, _target_ratio, 1.0 - exp(-10.0 * delta))
	if absf(_shown_ratio - _target_ratio) < 0.0015:
		_shown_ratio = _target_ratio
	_seen = maxf(_seen - delta, 0.0)
	_ghost_wait = maxf(_ghost_wait - delta, 0.0)
	if _ghost_wait <= 0.0:
		_ghost = move_toward(_ghost, _shown_ratio, delta * 0.25)
	_ghost = maxf(_ghost, _shown_ratio)
	var want: float = 0.0 if quiet else (1.0 if _seen > 0.0 else 0.85)
	_alpha = move_toward(_alpha, want, delta * (4.0 if want > _alpha or quiet else 0.7))
	_hit_flash = maxf(0.0, _hit_flash - delta * 4.0)
	if not visible:
		visible = true
	modulate.a = _alpha
	queue_redraw()


func _killed() -> bool:
	var h: Variant = _boss.get("health")
	return (h is int or h is float) and float(h) <= 0.0


## The last hit takes the line all the way down where it can be seen, however
## much was left. By the real clock: the world is slowed just then.
func _run_out(real: float) -> void:
	if _target_ratio > 0.0:
		_target_ratio = 0.0
		_dying = EMPTY_TIME
		_hit_flash = 1.0
	_dying -= real
	_shown_ratio = move_toward(_shown_ratio, 0.0, real * 2.5)
	_ghost = maxf(_shown_ratio, move_toward(_ghost, 0.0, real * 0.9))
	_hit_flash = maxf(0.0, _hit_flash - real * 4.0)
	_alpha = 0.0 if quiet else clampf(_dying / 0.4, 0.0, 1.0)
	modulate.a = _alpha
	queue_redraw()
	if _dying <= 0.0:
		_boss = null
		_hide_now()


func _hide_now() -> void:
	_dying = 0.0
	_alpha = 0.0
	_hit_flash = 0.0
	_shown_ratio = 1.0
	_target_ratio = 1.0
	_ghost = 1.0
	_seen = LINGER
	_last_health = -1.0
	if visible:
		visible = false
	modulate.a = 0.0


func _draw() -> void:
	if _alpha <= 0.002:
		return
	var w: float = minf(BAR_WIDTH, size.x - 160.0)
	var at := Vector2((size.x - w) * 0.5, size.y - BOTTOM_OFFSET)
	var title: String = TITLE_CITY_BOSS if _is_city_boss else TITLE_GIANT_ROBOT
	var own: Variant = _boss.get("title") if is_instance_valid(_boss) else null
	if own is String and own != "":
		title = own
	var name_at := Vector2(0.0, at.y - 14.0)
	draw_string_outline(_font, name_at, title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, 7, Color(0.0, 0.0, 0.0, 0.6))
	draw_string(_font, name_at, title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, Color(0.92, 0.84, 0.82))
	ThinBar.draw(self, Rect2(at, Vector2(w, BAR_HEIGHT)), _shown_ratio, _ghost, Color(1.0, 0.10, 0.06), _hit_flash, true)
