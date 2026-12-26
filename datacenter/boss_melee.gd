extends Node3D
## Two ways it gets to you, in place of the two that kept you away.
##  SWEEP   you are near: an arm goes back along the floor and comes all the way
##          round. Jump it, or be out of its reach. Hurt, it brings it back again.
##  POUNCE  you are far: it folds up, dead still, and then it is where you were.
##          The hand comes down straight after.
## It says so itself: the arm goes back and tears the floor, or its shadow is already on you.

const Vaults = preload("res://datacenter/vaults.gd")
const CityFx = preload("res://city/city_swarm_fx.gd")
const Difficulty = preload("res://player/difficulty.gd")
const RED := Color(1.0, 0.12, 0.05)

const REACH: float = 16.0 ## how far out the hand gets you
const HAND: float = 12.5 ## where the hand itself goes round
const WIDE: float = 1.45 ## radians either side of straight ahead
const HIGH: float = 1.7 ## over this you have jumped it
const BACK: float = 0.88 ## arm going back
const CROSS: float = 0.44 ## and round
const AGAIN: float = 0.80 ## between one way and the other
const SWEPT: float = 34.0
const SWAT_BACK: float = 0.56 ## the short one, when you are right there: hardly any arm, and straight across
const SWAT_CROSS: float = 0.24
const SWAT_WIDE: float = 1.0
const SWAT: float = 22.0
const FOLD: float = 0.95 ## before it leaves the floor
const AIMS: float = 0.45 ## how much of that it is still following you
const FISTS: float = 7.6 ## how far in front of it both hands come down
const DARK_FOLD: float = 0.55 ## out of the dark, once its eyes are open
const CROUCH: float = 0.9

var b: Node3D ## the Warden
var t: float = -1.0 ## the sweep
var hand: int = 0
var fold: float = -1.0 ## the pounce
var unlit: bool = false ## out of the dark
var mark := Vector3.ZERO
var sweeps: int = 0
var pounces: int = 0
var hits: int = 0
var aim := Vector3.ZERO ## what the pounce is meant for
var _out: float = HAND ## how far out the hand goes round: as far as you are, if it can
var _line: Array = [] ## where the forearm was last tick
var _side: float = 1.0
var _left: int = 0
var _from := Vector3.ZERO
var _yaw: float = 0.0
var _was: float = 0.0
var _hurt: bool = false
var _chew: float = 0.0
var short: bool = false ## this one is the short one
var swats: int = 0
var _drag: float = 0.0


func on() -> bool:
	return t >= 0.0 or fold >= 0.0


## Its feet are planted and it has stopped turning.
func set_in() -> bool:
	return t >= _back() * 0.55 or fold >= 0.0


func _back() -> float:
	return (SWAT_BACK if short else BACK) * Difficulty.warn()


func _cross() -> float:
	return SWAT_CROSS if short else CROSS


func _wide() -> float:
	return SWAT_WIDE if short else WIDE


## You are in its face. It does not need to wind up for that.
func swat() -> void:
	sweep(true)


func sweep(quick: bool = false) -> void:
	short = quick
	var right: Vector3 = Basis(Vector3.UP, b._yaw).x
	# From the side you are not on, so it has all the way round to come.
	hand = 0 if (b.player.global_position - b.global_position).dot(right) > 0.0 else 1
	_left = 0 if quick else int(Difficulty.pick(0, 1 if b._phase2 else 0, 1))
	sweeps += 1
	b._dread.spent += 1
	swats += int(quick)
	_wind()
	b._play_sfx(&"warden_inhale", 3.0, 1.45 if quick else 0.85)


func _wind() -> void:
	t = 0.0
	_side = 1.0 if hand == 1 else -1.0
	_from = b._hands[hand].pos
	_hurt = false
	_chew = 0.0
	_was = _wide()
	_drag = 0.0
	_line = []
	_measure()


func _measure() -> void:
	_out = clampf(((b.player.global_position - b.global_position) * Vector3(1, 0, 1)).length(), 7.0, 13.0)


func _folding() -> float:
	return DARK_FOLD if unlit else FOLD * Difficulty.warn()


func pounce(from_dark: bool = false) -> void:
	fold = 0.0
	unlit = from_dark
	pounces += 1
	b._dread.spent += 1
	mark = _where()
	b._play_sfx(&"dread_groan", 4.0, 1.15)


## Where it has to land for its hands to come down where you will be.
func _where() -> Vector3:
	var v: Vector3 = b.player.get(&"velocity")
	var to: Vector3 = b.player.global_position + (v * Vector3(1, 0, 1)).limit_length(11.0) * float(Difficulty.pick(0.15, 0.35, 0.5))
	aim = to
	var off: Vector3 = (to - b.global_position) * Vector3(1, 0, 1)
	var p: Vector3 = b.global_position + off.normalized() * maxf(off.length() - FISTS, 2.0)
	return Vaults.off_posts(b._inside(p, 34.0, -60.0, 60.0), b.POST_ROOM - 0.5) * Vector3(1, 0, 1) if not b.open else b._inside(p, 34.0, -60.0, 60.0) * Vector3(1, 0, 1)


func tick(delta: float, you_live: bool) -> void:
	if on() and not you_live:
		let_go()
		return
	if fold >= 0.0:
		_folded(delta)
	elif t >= 0.0:
		_swept(delta)


func _folded(delta: float) -> void:
	var was: float = fold
	fold += delta
	var aims: float = _folding() * AIMS / FOLD
	if fold < aims:
		mark = _where()
	elif was < aims:
		b.shade(aim * Vector3(1, 0, 1), 4.2, _folding() - fold + b.leap_secs(mark))
		b._play_sfx(&"warden_inhale", 3.0, 1.2)
	if fold >= _folding():
		fold = -1.0
		b._flat = b.global_position * Vector3(1, 0, 1)
		b._walled = true
		b._knocked = false
		b._frame = Transform3D(Basis.IDENTITY, b.global_position + Vector3.UP * b._lift)
		b._begin_leap(mark)
		b._dread.dark = 1.0 if unlit else 0.25
		b._play_sfx(&"warden_roar", 4.0, 1.05)


## The angle the arm is at, from +WIDE (all the way back) to -WIDE (all the way round).
func _angle() -> float:
	var k: float = clampf((t - _back()) / _cross(), 0.0, 1.0)
	return lerpf(_wide(), -_wide(), k * k * (3.0 - 2.0 * k))


func _swept(delta: float) -> void:
	var back: float = _back()
	var was: float = t
	t += delta
	if t < back * 0.55:
		_measure()
	if was < back * 0.55 and t >= back * 0.55:
		_yaw = b._yaw
		# You hear it take hold of the floor, and see what comes off it: that is the side it is coming from.
		b._on_footstep(spot(_wide() + 0.2), 0.6, true)
		b._play_sfx(&"warden_scrape", -4.0, 1.5)
		b.thump(&"groan", b._hands[hand].pos + Vector3.UP * 3.0, 3.0)
	if t >= back * 0.45:
		_drag -= delta
		if _drag <= 0.0:
			_drag = 0.05
			b.scrape(b._hands[hand].pos, t > back)
	if t < back:
		return
	if was < back:
		b._play_sfx(&"whoosh", 5.0, 0.6)
		b.thump(&"swing", b._hands[hand].pos + Vector3.UP * 2.0, 5.0, 0.85)
		b._on_footstep(b._hands[hand].pos, 0.7, true)
	var now: float = _angle()
	var at: Vector3 = spot(now)
	b._touch_cd = 0.9
	_chew -= delta
	if _chew <= 0.0 and t < back + _cross():
		_chew = 0.07
		var host: Node = b._get_effect_parent()
		if host != null and host.has_method(&"destroy_obstacles_in_radius"):
			host.call(&"destroy_obstacles_in_radius", at, 3.0, b.global_position, 13.0)
	# The arm itself, where it is drawn: if that did not touch you, nothing did.
	var line: Array = b.forearm(hand)
	if not _hurt and t < back + _cross() + 0.06:
		var off: Vector3 = (b.player.global_position - b.global_position) * Vector3(1, 0, 1)
		if touches(_line if not _line.is_empty() else line, line, b.player.global_position) and not Vaults.blocked(b.global_position + Vector3.UP * 1.4, b.player.global_position + Vector3.UP * 1.4):
			_hurt = true
			hits += 1
			# It carries you the way it is going.
			var you: float = atan2(off.x, off.z)
			var to := Vector3(cos(you), 0.0, -sin(you)) * -_side
			b.strike_him(SWAT if short else SWEPT, b.player.global_position - to * 0.6, 40.0, (to + off.normalized() * 0.35).normalized() * (13.0 if short else 17.0), 5.5 if short else 7.0)
	_line = line
	_was = now
	if was < back + _cross() and t >= back + _cross():
		b._on_footstep(at, 1.2, true)
		b._play_sfx(&"warden_scrape", -1.0, 1.1)
	if t >= back + _cross() + (0.18 if short else 0.30):
		if _left > 0:
			# The other arm, back the other way.
			_left -= 1
			hand = 1 - hand
			_wind()
			t = maxf(back - AGAIN, 0.0)
			return
		t = -1.0
		b._hands[hand].t = 0.0
		b._hands[hand].from = b._hands[hand].pos


func spot(a: float) -> Vector3:
	var yaw: float = _yaw + a * _side
	return b.global_position * Vector3(1, 0, 1) + Vector3(sin(yaw), 0.0, cos(yaw)) * _out


## Where the hand is, for the arms.
func hand_at() -> Vector3:
	var back: float = _back()
	if t < back:
		if t < back * 0.55:
			_yaw = b._yaw
		var k: float = smoothstep(0.0, back * 0.75, t)
		return _from.lerp(spot(_wide() + 0.25 * k), k) + Vector3.UP * (3.5 * sin(PI * k) + 1.6 * k)
	return spot(_angle()) + Vector3.UP * 0.7


func let_go() -> void:
	t = -1.0
	fold = -1.0
	_left = 0


const PALM: float = 2.3 ## the open hand, and you
const BONE: float = 1.45 ## the forearm, and you

## Did a forearm that went from `was` to `now` (elbow, knuckles) go through someone standing at `at`?
static func touches(was: Array, now: Array, at: Vector3) -> bool:
	if at.y > maxf(now[1].y, 0.0) + HIGH:
		return false
	for i in 5:
		var k: float = float(i) / 4.0
		var elbow: Vector3 = (was[0] as Vector3).lerp(now[0], k)
		var palm: Vector3 = (was[1] as Vector3).lerp(now[1], k)
		if ((palm - at) * Vector3(1, 0, 1)).length() < PALM and palm.y < at.y + 3.0:
			return true
		var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(elbow, palm, at + Vector3.UP * 0.2, at + Vector3.UP * 1.7)
		if near[0].distance_to(near[1]) < BONE:
			return true
	return false
