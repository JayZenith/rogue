extends RefCounted
## What one gun has left. Six, and every one of them counts.
## Nothing fills by itself: see reload.gd.

const SHOTS: int = 6

var left: int = SHOTS
var flash: float = 0.0 ## just went home
var spent: float = 0.0 ## just fired: the notch that went is still hot


func can() -> bool:
	return left > 0


## One gone, or two for a big one. True if that was the last.
func use(n: int = 1) -> bool:
	left = maxi(0, left - n)
	spent = 1.0
	return left == 0


func fill() -> void:
	left = SHOTS


func part() -> float:
	return float(left) / float(SHOTS)


func full() -> bool:
	return left >= SHOTS


func tick(delta: float) -> void:
	flash = maxf(0.0, flash - delta * 3.0)
	spent = maxf(0.0, spent - delta * 4.0)
