extends Node
## Keeps the picture as sharp as this machine can hold at sixty. Laptops slow
## down when they are hot; that should cost a little sharpness, never the frame
## rate. Moves in small steps, a couple of seconds apart, so it is not seen.

const TOO_SLOW: float = 15.2 ## ms of GPU
const ROOM: float = 10.4
const STEP: float = 0.05
const TOP: float = 0.77

var base: float = 0.5
var top: float = TOP ## small still rooms can have a little more
static var film: bool = false ## nobody is steering: faces are worth more than frames
var _n: int = 0
var _sum: float = 0.0
var _t: float = 0.0
var _calm: int = 0
var _rid: RID


func _ready() -> void:
	_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid, true)


func _process(delta: float) -> void:
	_t += delta / maxf(Engine.time_scale, 0.01)
	_sum += RenderingServer.viewport_get_measured_render_time_gpu(_rid)
	_n += 1
	if _t < 0.8:
		return
	var ms: float = _sum / float(_n)
	_t = 0.0
	_n = 0
	_sum = 0.0
	var w: Window = get_window()
	var now: float = w.scaling_3d_scale
	var slow: float = 24.0 if film else TOO_SLOW
	if ms > slow:
		_calm = 0
		# Pixels are most of the cost: go straight to about the right number.
		w.scaling_3d_scale = clampf(now * clampf(sqrt((slow - 1.7) / ms), 0.8, 0.96), 0.58 if film else minf(base, 0.40), top)
	elif ms < (17.0 if film else ROOM) and now < top:
		_calm += 1
		if _calm >= (1 if film else 3):
			_calm = 0
			w.scaling_3d_scale = minf(now + STEP, top)
	else:
		_calm = 0
