extends Control
## Which way it came from: the edge of the screen on that side goes red, and a
## thin arc round the middle points at it. Both turn with the view until they
## have faded. A small hit is a small one. Nothing here covers the middle.

const R: float = 118.0
const LIFE: float = 1.1
const REACH: float = 0.62 ## half as wide as the red edge is, in radians

var _player: Node3D
var _hits: Array = [] ## [where in the world, seconds left, how hard 0..1]
var _warn_at := Vector3.ZERO
var _warn: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_player = get_parent().get_parent() as Node3D
	visible = false


func from(at: Vector3, hard: float = 0.6) -> void:
	_hits.append([at, LIFE, hard])
	if _hits.size() > 4:
		_hits.pop_front()
	visible = true


## Something is on its way from there, out of view. Called for as long as it is.
func warn(at: Vector3) -> void:
	_warn_at = at
	_warn = minf(_warn + get_process_delta_time() * 8.0, 1.0)
	visible = true


func _process(delta: float) -> void:
	if not visible:
		return
	for h: Array in _hits:
		h[1] -= delta
	_hits = _hits.filter(func(h: Array) -> bool: return h[1] > 0.0)
	_warn = maxf(_warn - delta * 4.0, 0.0)
	visible = not _hits.is_empty() or _warn > 0.0
	queue_redraw()


func _draw() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or _player == null:
		return
	if _warn > 0.0:
		var near: float = smoothstep(28.0, 4.0, _warn_at.distance_to(_player.global_position))
		_edge(_way(cam, _warn_at), lerpf(0.0, 0.3, near), _warn, Color(0.80, 0.90, 1.0)) # red is only ever a hit
	for h: Array in _hits:
		var a: float = _way(cam, h[0])
		var k: float = clampf(h[1] / LIFE, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		_edge(a, h[2], k)
		_arc(a, 0.38 + 0.20 * h[2], 12.0 + 16.0 * h[2], Color(1.0, 0.12, 0.07, 0.95 * k))


func _way(cam: Camera3D, at: Vector3) -> float:
	var to: Vector3 = at - _player.global_position
	var fwd: Vector3 = -cam.global_basis.z
	var right: Vector3 = cam.global_basis.x
	return atan2(Vector2(to.x, to.z).dot(Vector2(right.x, right.z)), Vector2(to.x, to.z).dot(Vector2(fwd.x, fwd.z))) - PI * 0.5


## Thick in the middle, nothing at the ends.
func _arc(a: float, wide: float, thick: float, c: Color) -> void:
	var mid: Vector2 = size * 0.5
	var pts := PackedVector2Array()
	for i in 25:
		var f: float = float(i) / 12.0 - 1.0
		pts.append(mid + Vector2.from_angle(a + wide * f) * (R + thick * (1.0 - f * f)))
	for i in range(24, -1, -1):
		var f: float = float(i) / 12.0 - 1.0
		pts.append(mid + Vector2.from_angle(a + wide * f) * (R - 1.0 - 2.0 * (1.0 - f * f)))
	draw_colored_polygon(pts, c)


## Red at the border of the screen on that side, gone a little way in.
func _edge(a: float, hard: float, k: float, c: Color = Color(0.85, 0.05, 0.03)) -> void:
	const N: int = 20
	var mid: Vector2 = size * 0.5
	var deep: float = lerpf(0.10, 0.24, hard)
	var tone: float = lerpf(0.45, 0.80, hard) * k
	var out: Array[Vector2] = []
	var inn: Array[Vector2] = []
	var col: Array[Color] = []
	for i in N + 1:
		var f: float = float(i) / float(N) * 2.0 - 1.0
		# Even steps along an oval as wide as the screen, pushed out to its border.
		var d: Vector2 = Vector2.from_angle(a + REACH * f) * mid
		var rim: Vector2 = d / maxf(maxf(absf(d.x) / mid.x, absf(d.y) / mid.y), 0.001)
		var fall: float = (1.0 - f * f) * (1.0 - f * f)
		out.append(mid + rim)
		inn.append(mid + rim * (1.0 - deep * (0.4 + 0.6 * fall)))
		col.append(Color(c, tone * fall))
	for i in N:
		var none := Color(c, 0.0)
		draw_polygon(PackedVector2Array([out[i], out[i + 1], inn[i + 1], inn[i]]), PackedColorArray([col[i], col[i + 1], none, none]))
		# The corner of the screen, when one lies between two steps.
		if absf(out[i].x - out[i + 1].x) > 1.0 and absf(out[i].y - out[i + 1].y) > 1.0:
			var corner := Vector2(size.x if out[i].x + out[i + 1].x > size.x else 0.0, size.y if out[i].y + out[i + 1].y > size.y else 0.0)
			draw_polygon(PackedVector2Array([out[i], corner, out[i + 1]]), PackedColorArray([col[i], col[i], col[i + 1]]))
