extends RefCounted
## What one arm has left. Each arm has its own: run one dry and the other still shoots.

const SHOTS: int = 12
const RELOAD: float = 1.3
const RESTS: float = 0.9 ## left alone this long, it starts filling by itself

var left: int = SHOTS
var reload: float = 0.0 ## seconds still to go
var flash: float = 0.0 ## just came back
var _idle: float = 0.0


func can() -> bool:
	return reload <= 0.0 and left > 0


## One shot gone. True if that was the last one.
func use() -> bool:
	left = maxi(0, left - 1)
	_idle = 0.0
	if left > 0:
		return false
	reload = RELOAD
	return true


func fill() -> void:
	left = SHOTS
	reload = 0.0


## How full it looks, 0 to 1.
func part() -> float:
	return 1.0 - reload / RELOAD if reload > 0.0 else float(left) / float(SHOTS)


## True on the moment an empty one is ready again.
func tick(delta: float) -> bool:
	flash = maxf(0.0, flash - delta * 3.0)
	if reload > 0.0:
		reload -= delta
		if reload <= 0.0:
			fill()
			flash = 1.0
			return true
	elif left < SHOTS:
		_idle += delta
		if _idle > RESTS:
			_idle -= 0.06
			left += 1
	return false
