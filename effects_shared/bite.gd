extends RefCounted
## One language for every hit in the game, theirs and his: the colour it goes is
## how much it did. Blue, hardly anything. Amber, a proper hit. Red, that hurt.

const LITTLE := Color(0.10, 0.36, 1.0)
const SOLID := Color(1.0, 0.60, 0.14)
const DEEP := Color(1.0, 0.09, 0.05)

static var _k: float = 0.5
static var _when: int = -1000


## 0 hardly anything, 0.5 a proper hit, 1 a weak spot.
static func color(k: float) -> Color:
	return LITTLE.lerp(SOLID, clampf(k * 2.0, 0.0, 1.0)) if k < 0.5 else SOLID.lerp(DEEP, clampf(k * 2.0 - 1.0, 0.0, 1.0))


## Whoever has just been shot says how much it was.
static func say(k: float) -> void:
	_k = k
	_when = Time.get_ticks_msec()


## The same, for whoever draws it. -1: nobody said.
static func heard() -> float:
	return _k if Time.get_ticks_msec() - _when < 40 else -1.0
