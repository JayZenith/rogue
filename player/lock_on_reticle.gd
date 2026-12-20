extends Control
## Lock-on target marker: smoothly tracks the locked target's projected
## screen position and fades in/out. Hidden while target is behind camera,
## released, or when the player is dead. Purely cosmetic; never blocks input.

const FADE_SPEED: float = 11.0
const PULSE_SPEED: float = 5.2

var _player: Node = null
var _hidden_for_peer: bool = false
var _alpha: float = 0.0
var _pulse_t: float = 0.0
var _screen_pos: Vector2 = Vector2.ZERO
var _target_name: String = ""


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
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	visible = false
	modulate.a = 0.0
	# Parent is the player's HUD CanvasLayer; the Player body is its parent.
	var hud_parent: Node = get_parent()
	if hud_parent != null and hud_parent.get_parent() != null:
		_player = hud_parent.get_parent()
	var p: Node = _player
	var inp: Node = p.get_node_or_null(^"InputSynchronizer") if p != null else null
	if inp != null and inp.get_multiplayer_authority() != multiplayer.get_unique_id():
		_hidden_for_peer = true
		set_process(false)


func _process(delta: float) -> void:
	if _hidden_for_peer:
		return
	var p: Node = _player
	if p == null or not is_instance_valid(p):
		return
	var inp: Node = p.get_node_or_null(^"InputSynchronizer")
	var valid: bool = false
	if inp != null:
		var locked_val: Variant = inp.get("locked_on")
		var target_val: Variant = inp.get("lock_target")
		var cam_val: Variant = inp.get("camera_camera")
		var dead_val: Variant = p.get("_dead")
		var menu_val: Variant = p.get("_menu_return_requested")
		var dead: bool = (dead_val is bool and dead_val) or (menu_val is bool and menu_val)
		if not dead and locked_val is bool and locked_val and target_val != null and is_instance_valid(target_val) and cam_val is Camera3D:
			var target_node: Node3D = target_val as Node3D
			var cam: Camera3D = cam_val as Camera3D
			var point_val: Variant = inp.get("lock_point")
			if target_node != null and point_val is Vector3:
				var point: Vector3 = point_val as Vector3
				if not cam.is_position_behind(point):
					_screen_pos = cam.unproject_position(point)
					_target_name = String(target_node.name)
					valid = true
	var target_alpha: float = 1.0 if valid else 0.0
	_alpha = move_toward(_alpha, target_alpha, delta * FADE_SPEED)
	_pulse_t += delta
	if _alpha <= 0.001:
		if visible:
			visible = false
		# Never keep a stale mid-fade alpha on the hidden control.
		modulate.a = 0.0
		return
	visible = true
	modulate.a = _alpha
	queue_redraw()


func _draw() -> void:
	if _alpha <= 0.001:
		return
	var c: Vector2 = _screen_pos
	var pulse: float = 0.5 + 0.5 * sin(_pulse_t * PULSE_SPEED)
	var radius: float = 25.0 + pulse * 3.0
	var shadow := Color(0.02, 0.01, 0.0, 0.72)
	var gold := Color(1.0, 0.66, 0.22, 0.96)
	var bright := Color(1.0, 0.92, 0.72, 0.98)

	# Outer diamond brackets (classic lock-on target frame).
	var diamond := PackedVector2Array([
		c + Vector2(0.0, -radius),
		c + Vector2(radius, 0.0),
		c + Vector2(0.0, radius),
		c + Vector2(-radius, 0.0),
		c + Vector2(0.0, -radius),
	])
	draw_polyline(diamond, shadow, 5.0, true)
	draw_polyline(diamond, gold, 2.0, true)

	# Four pulsing corner arcs around the diamond.
	for i in 4:
		var ang: float = PI * 0.25 + float(i) * PI * 0.5
		draw_arc(c, radius + 8.0 + pulse * 2.0, ang - 0.34, ang + 0.34, 10, shadow, 5.0, true)
		draw_arc(c, radius + 8.0 + pulse * 2.0, ang - 0.34, ang + 0.34, 10, gold, 2.2, true)

	# Center pip.
	draw_circle(c, 5.0, shadow)
	draw_circle(c, 2.4 + pulse * 0.8, bright)
