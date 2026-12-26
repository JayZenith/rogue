extends Node3D
## What they put up when all you do is hold the triggers. So many quick shots in
## a row and it closes: small ones ring off it. A charged one, half full or more,
## goes through and leaves them open. Left alone it drops by itself, and then
## they come for you. The same shell on all of them, so it only has to be learnt once.

signal broke
signal spent

const Difficulty = preload("res://player/difficulty.gd")
const EnergyFx = preload("res://effects_shared/energy_fx.gd")
const Impact = preload("res://effects_shared/impact.gd")
const COLD := Color(0.78, 0.86, 1.0)
const GOLD := Color(1.0, 0.62, 0.22)
const BREAKS: int = 4 ## hits in a charge: half of one is enough

static var now: Node3D = null ## the one that is up, for whoever draws the reticle

var n: float = 0.0 ## quick ones lately
var t: float = 0.0 ## still up for
var open: float = 0.0 ## just broken
var size: float = 1.0
var _quiet: float = 0.0
var _rest: float = 0.0
var _show: float = 0.0
var _ring: float = 0.0
var _shell: MeshInstance3D
var _mat: ShaderMaterial


func setup(radius: float) -> void:
	size = radius
	top_level = true
	_shell = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 32
	s.rings = 16
	_shell.mesh = s
	_mat = EnergyFx.material(&"shock", {"color": COLD, "intensity": 1.6, "noise_scale": 2.4, "scroll": 0.5, "edge_power": 2.2})
	_shell.material_override = _mat
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shell.visible = false
	add_child(_shell)


const SMALL: float = 0.4 ## the small ones come quickly: what one of them adds

static func most() -> float:
	return Difficulty.pick(11.0, 7.0, 6.0)


static func secs() -> float:
	return Difficulty.pick(1.5, 2.2, 2.5)


func on() -> bool:
	return t > 0.0


func clear() -> void:
	n = 0.0
	t = 0.0
	open = 0.0


## How much of a shot gets through. `power` 1 is a small one.
func take(worth: float, power: int, at: Vector3) -> float:
	if on():
		if power >= BREAKS:
			_break(at)
			return worth * 1.4
		_ring = 1.0
		_say(&"laser_hit", -3.0, 0.55)
		if is_inside_tree():
			Impact.land(get_parent(), at, (at - global_position).normalized(), 0.12, COLD, self)
		return worth * float(Difficulty.pick(0.4, 0.12, 0.08))
	if open > 0.0:
		return worth * 1.4
	if power > 1:
		n = maxf(0.0, n - 2.0)
		return worth
	n += SMALL
	_quiet = 0.0
	_close()
	return worth


## One that landed near enough to it to count.
func nudge(by: float) -> void:
	if on() or open > 0.0:
		return
	n += by * SMALL
	_quiet = 0.0
	_close()


func _close() -> void:
	if n >= most() and _rest <= 0.0:
		t = secs()
		n = 0.0
		now = self
		_ring = 1.0
		_say(&"warden_scrape", 1.0, 1.5)


func _break(at: Vector3) -> void:
	t = 0.0
	n = 0.0
	open = 1.8
	_rest = 3.0
	_say(&"core_hit", 3.0, 0.7)
	_say(&"swarm_slam", -2.0, 1.25)
	if is_inside_tree():
		Impact.land(get_parent(), at, (at - global_position).normalized(), 1.2, GOLD, self)
	broke.emit()


func tick(delta: float, at: Vector3) -> void:
	global_position = at
	_quiet += delta
	_rest = maxf(0.0, _rest - delta)
	open = maxf(0.0, open - delta)
	if _quiet > 1.0:
		n = maxf(0.0, n - delta * 2.0)
	if t > 0.0:
		t -= delta
		if t <= 0.0:
			t = 0.0
			_rest = 1.6
			spent.emit()
	_ring = maxf(0.0, _ring - delta * 4.5)
	# Up at once, away slower; broken, it flies off gold.
	_show = move_toward(_show, 1.0 if on() else 0.0, delta * (9.0 if on() else 4.0))
	_shell.visible = _show > 0.01
	if _shell.visible:
		var gone: bool = open > 0.0
		_shell.scale = Vector3.ONE * size * (0.86 + 0.14 * _show if not gone else 1.0 + 0.5 * (1.0 - _show))
		_mat.set_shader_parameter(&"color", GOLD if gone else COLD)
		_mat.set_shader_parameter(&"fade", _show * (0.75 + 0.9 * _ring))


func _say(n_: StringName, db: float, pitch: float) -> void:
	if not is_inside_tree():
		return
	var ga: Node = get_tree().root.get_node_or_null(^"GameAudio")
	if ga != null:
		ga.call(&"play_sfx", n_, db, pitch)
