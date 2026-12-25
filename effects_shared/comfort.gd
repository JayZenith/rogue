extends RefCounted
## What the player has asked for: how much the camera moves by itself, how fast
## it turns, and which thing is in their hands. Kept in the settings file.

static var shake: float = 1.0 ## 0 not at all, 1 all of it
static var look: float = 1.0 ## times the usual speed
static var invert_y: bool = false
static var pad: bool = false ## the last thing touched was a controller
static var make: int = Make.PLAYSTATION ## whose names are printed on it

enum Make { PLAYSTATION, NINTENDO, XBOX }
## What a prompt asks for, and the button that does it: PlayStation, Nintendo, Xbox.
const NAMES: Dictionary = {
	"jump": ["CROSS", "Y", "A"], "step": ["CIRCLE", "A", "B"], "power": ["TRIANGLE", "X", "Y"],
	"yes": ["CROSS", "A", "A"], "back": ["CIRCLE", "B", "B"],
	"left": ["L1", "L", "LB"], "right": ["R1", "R", "RB"], "charge": ["R2", "B", "RT"],
	"lock": ["L2", "ZL / ZR", "LT"], "glide": ["L3", "LEFT STICK IN", "LEFT STICK IN"],
}
## Nintendo prints A where the others print B, so there the buttons go by name:
## A steps and says yes, Y jumps, B charges, and both triggers lock on.
const NINTENDO: Dictionary = {
	&"jump": [JOY_BUTTON_X], &"sidestep": [JOY_BUTTON_B], &"nova": [JOY_BUTTON_Y], &"charge": [JOY_BUTTON_A],
	&"ui_accept": [JOY_BUTTON_B], &"ui_select": [JOY_BUTTON_B], &"ui_cancel": [JOY_BUTTON_A],
}

static var _usual: Dictionary = {} ## what the actions above had before


static func named(what: String) -> String:
	return NAMES[what][make]


static func _make_of(device: int) -> int:
	var n: String = Input.get_joy_name(device).to_lower()
	if "nintendo" in n or "switch" in n or "joy-con" in n:
		return Make.NINTENDO
	return Make.XBOX if "xbox" in n or "x-box" in n or "xinput" in n else Make.PLAYSTATION


## Sets the buttons up for the controller in their hands.
static func holding(device: int) -> void:
	var now: int = _make_of(device)
	if now == make:
		return
	make = now
	for action: StringName in _usual:
		_give(action, _usual[action])
	_usual.clear()
	if make != Make.NINTENDO:
		return
	for action: StringName in NINTENDO:
		_give(action, (NINTENDO[action] as Array).map(_button), true)
	var other := InputEventJoypadMotion.new()
	other.device = -1
	other.axis = JOY_AXIS_TRIGGER_RIGHT
	other.axis_value = 1.0
	_give(&"lock_on", _on_pad(&"lock_on") + [other], true)


static func _button(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = -1
	e.button_index = b
	return e


static func _on_pad(action: StringName) -> Array:
	return InputMap.action_get_events(action).filter(func(e: InputEvent) -> bool:
		return e is InputEventJoypadButton or e is InputEventJoypadMotion)


## The pad's half of an action is now these. The keys stay.
static func _give(action: StringName, events: Array, keep: bool = false) -> void:
	var had: Array = _on_pad(action)
	if keep:
		_usual[action] = had
	for e: InputEvent in had:
		InputMap.action_erase_event(action, e)
	for e: InputEvent in events:
		InputMap.action_add_event(action, e)


## Whatever was touched last is what the prompts talk about, everywhere.
static func touched(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		pad = true
		holding(e.device)
	elif e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and e.screen_relative.length() > 3.0):
		pad = false
