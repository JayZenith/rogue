extends RefCounted
## Goes past a film that starts in the middle of play. A jump or a quick step
## still in the thumbs is not somebody asking for that: it has to be held.

const HOLD: float = 0.8

var _for: float = -1.0 ## how long it has been down


## The press, if it was one. The film swallows it.
func pressed(event: InputEvent) -> bool:
	if not event.is_action_pressed(&"ui_cancel"):
		return false
	_for = 0.0
	return true


## Asked every frame: held for long enough?
func done(delta: float) -> bool:
	if _for < 0.0:
		return false
	if not Input.is_action_pressed(&"ui_cancel"):
		_for = -1.0
		return false
	_for += delta / maxf(Engine.time_scale, 0.05)
	if _for < HOLD:
		return false
	_for = -1.0
	return true
