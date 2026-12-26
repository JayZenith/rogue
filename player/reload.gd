extends RefCounted
## Loading. It takes both arms and it takes a moment, and for that long he
## cannot shoot and cannot run. The guns are thrown open, then the right goes
## home, then the left. A quick step throws it away: what is home by then stays.

const Difficulty = preload("res://player/difficulty.gd")
const Magazine = preload("res://player/magazine.gd")
const RIGHT_IN: float = 0.46 ## how far through each one goes home
const LEFT_IN: float = 0.78
const AGAIN: int = 540 ## physics frames: nine seconds

var k: float = -1.0 ## 0..1 through it, under 0 not at all
var home: Array[bool] = [true, true] ## left, right
var _p: Player
var _seen: Dictionary = {} ## who, and the physics frame they last came for it
var _open: bool = false


func setup(p: Player) -> void:
	_p = p


static func secs() -> float:
	return Difficulty.pick(1.35, 1.7, 1.7)


func on() -> bool:
	return k >= 0.0


func begin() -> void:
	if on() or _p.left_mag.full() and _p.right_mag.full():
		return
	k = 0.0
	home = [false, false]
	_open = false
	_p.guns_unlatch()


func stop() -> void:
	k = -1.0
	home = [true, true]


func tick(delta: float) -> void:
	if not on():
		return
	k += delta / secs()
	if not _open and k * secs() > 0.10:
		_open = true
		_p.guns_open()
	if not home[1] and k >= RIGHT_IN:
		_in(1, _p.right_mag)
	if not home[0] and k >= LEFT_IN:
		_in(0, _p.left_mag)
	if k >= 1.0:
		stop()


func _in(i: int, m: Magazine) -> void:
	home[i] = true
	m.fill()
	m.flash = 1.0
	_p.gun_home(i)


## They can see you doing it. True early in it, and then not again for a while:
## stepping out of the way starts it over, and that must not call the next one
## down on you. On STORY they let you.
func seen_by(who: Object) -> bool:
	var now: int = Engine.get_physics_frames()
	if not on() or k > 0.5 or Difficulty.easy or now - int(_seen.get(who.get_instance_id(), -9999)) < AGAIN:
		return false
	_seen[who.get_instance_id()] = now
	return true
