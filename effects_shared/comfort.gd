extends RefCounted
## What the player has asked for: how much the camera moves by itself, how fast
## it turns, and which thing is in their hands. Kept in the settings file.

static var shake: float = 1.0 ## 0 not at all, 1 all of it
static var look: float = 1.0 ## times the usual speed
static var invert_y: bool = false
static var pad: bool = false ## the last thing touched was a controller
static var make: int = Make.PLAYSTATION ## whose names are printed on it

enum Make { PLAYSTATION, NINTENDO, XBOX }
## What the prompts are written with, and what the same button is called on the others.
const NAMES: Dictionary = {
	"CROSS": ["A", "A"], "CIRCLE": ["B", "B"], "TRIANGLE": ["Y", "Y"],
	"L1": ["L", "LB"], "R1": ["R", "RB"], "L2": ["ZL", "LT"], "R2": ["ZR", "RT"],
	"L3": ["LEFT STICK IN", "LEFT STICK IN"], "R3": ["RIGHT STICK IN", "RIGHT STICK IN"],
}


## A button by the name printed on the controller in their hands.
static func named(ps: String) -> String:
	return ps if make == Make.PLAYSTATION or not ps in NAMES else NAMES[ps][make - 1]


static func _make_of(device: int) -> int:
	var n: String = Input.get_joy_name(device).to_lower()
	if "nintendo" in n or "switch" in n or "joy-con" in n:
		return Make.NINTENDO
	return Make.XBOX if "xbox" in n or "x-box" in n or "xinput" in n else Make.PLAYSTATION


## Buttons arrive by where they sit, and Nintendo prints A where the others print B.
## A is to be A whoever made it: jump and yes. So the two pairs change places.
static func holding(device: int) -> void:
	var now: int = _make_of(device)
	if (now == Make.NINTENDO) != (make == Make.NINTENDO):
		for action: StringName in InputMap.get_actions():
			var faces: Array = InputMap.action_get_events(action).filter(func(e: InputEvent) -> bool:
				return e is InputEventJoypadButton and e.button_index <= JOY_BUTTON_Y)
			for e: InputEvent in faces:
				InputMap.action_erase_event(action, e)
			for e: InputEventJoypadButton in faces:
				var other := e.duplicate() as InputEventJoypadButton
				other.button_index = (e.button_index ^ 1) as JoyButton
				InputMap.action_add_event(action, other)
	make = now


## Whatever was touched last is what the prompts talk about, everywhere.
static func touched(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		pad = true
		holding(e.device)
	elif e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and e.screen_relative.length() > 3.0):
		pad = false
