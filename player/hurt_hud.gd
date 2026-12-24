extends Control
## Which way it came from: a thin red arc round the middle of the screen, on the
## side of whatever hit him. Turns with the view until it has faded.

const R: float = 118.0
const LIFE: float = 1.1

var _player: Node3D
var _hits: Array = [] ## [where in the world, seconds left]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_player = get_parent().get_parent() as Node3D
	visible = false


func from(at: Vector3) -> void:
	_hits.append([at, LIFE])
	if _hits.size() > 4:
		_hits.pop_front()
	visible = true


func _process(delta: float) -> void:
	if _hits.is_empty():
		return
	for h: Array in _hits:
		h[1] -= delta
	_hits = _hits.filter(func(h: Array) -> bool: return h[1] > 0.0)
	visible = not _hits.is_empty()
	queue_redraw()


func _draw() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or _player == null:
		return
	var c: Vector2 = size * 0.5
	for h: Array in _hits:
		var to: Vector3 = (h[0] as Vector3) - _player.global_position
		var fwd: Vector3 = -cam.global_basis.z
		var right: Vector3 = cam.global_basis.x
		var a: float = atan2(Vector2(to.x, to.z).dot(Vector2(right.x, right.z)), Vector2(to.x, to.z).dot(Vector2(fwd.x, fwd.z))) - PI * 0.5
		var k: float = clampf(h[1] / LIFE, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		# Thick in the middle, nothing at the ends.
		var pts := PackedVector2Array()
		for i in 25:
			var f: float = float(i) / 12.0 - 1.0 if i < 25 else 1.0
			pts.append(c + Vector2.from_angle(a + 0.42 * f) * (R + 13.0 * (1.0 - f * f)))
		for i in range(24, -1, -1):
			var f: float = float(i) / 12.0 - 1.0
			pts.append(c + Vector2.from_angle(a + 0.42 * f) * (R - 1.0 - 2.0 * (1.0 - f * f)))
		draw_colored_polygon(pts, Color(0.95, 0.16, 0.10, 0.85 * k))
