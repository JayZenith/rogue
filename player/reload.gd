extends RefCounted
## Loading. Each gun by itself: one can be thrown open while the other goes on
## shooting. The arm that is loading cannot shoot, and with both of them open he
## can hardly run. A quick step throws away whatever is not home yet.

const Difficulty = preload("res://player/difficulty.gd")
const Magazine = preload("res://player/magazine.gd")
const HOME: float = 0.72 ## how far through it goes home
const AGAIN: int = 540 ## physics frames: nine seconds

var k: Array[float] = [-1.0, -1.0] ## 0..1 through it, under 0 not at all. Left, right
var home: Array[bool] = [true, true]
var count: Array[int] = [0, 0]
var _p: Player
var _seen: Dictionary = {} ## who, and the physics frame they last came for it
var _open: Array[bool] = [false, false]


func setup(p: Player) -> void:
	_p = p


static func secs() -> float:
	return Difficulty.pick(1.35, 1.7, 1.7)


func on(i: int = -1) -> bool:
	return k[0] >= 0.0 or k[1] >= 0.0 if i < 0 else k[i] >= 0.0


func both() -> bool:
	return k[0] >= 0.0 and k[1] >= 0.0


func mag(i: int) -> Magazine:
	return _p.left_mag if i == 0 else _p.right_mag


func begin(i: int) -> void:
	if on(i) or mag(i).full():
		return
	k[i] = 0.0
	home[i] = false
	count[i] += 1
	_open[i] = false
	_p.gun_unlatch(i, secs())


## The emptier one that is not at it already. Asked again, the other.
func ask() -> void:
	var first: int = 0 if _p.left_mag.left <= _p.right_mag.left else 1
	for i: int in [first, 1 - first]:
		if not on(i) and not mag(i).full():
			begin(i)
			return


func stop(i: int = -1) -> void:
	for j in 2:
		if i < 0 or i == j:
			if k[j] >= 0.0 and not home[j]:
				_p.gun_hush(j)
			k[j] = -1.0
			home[j] = true


func tick(delta: float) -> void:
	for i in 2:
		if not on(i):
			continue
		k[i] += delta / secs()
		if not _open[i] and k[i] * secs() > 0.10:
			_open[i] = true
			_p.gun_open(i)
		if not home[i] and k[i] >= HOME:
			home[i] = true
			mag(i).fill()
			mag(i).flash = 1.0
			_p.gun_home(i)
		if k[i] >= 1.0:
			stop(i)


## They can see you with both of them open. True early in it, and then not again
## for a while: stepping out of the way starts it over, and that must not call the
## next one down on you. On STORY they let you.
func seen_by(who: Object) -> bool:
	var now: int = Engine.get_physics_frames()
	if not both() or maxf(k[0], k[1]) > 0.6 or Difficulty.easy or now - int(_seen.get(who.get_instance_id(), -9999)) < AGAIN:
		return false
	_seen[who.get_instance_id()] = now
	return true
