extends RefCounted
## What the player has asked for: how much the camera moves by itself, how fast
## it turns, and which thing is in their hands. Kept in the settings file.

static var shake: float = 1.0 ## 0 not at all, 1 all of it
static var look: float = 1.0 ## times the usual speed
static var invert_y: bool = false
static var pad: bool = false ## the last thing touched was a controller
