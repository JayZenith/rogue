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
	"jump": ["CROSS", "Y", "A"], "step": ["CIRCLE", "A", "B"], "lock": ["TRIANGLE", "X", "Y"],
	"yes": ["CROSS", "A", "A"], "back": ["CIRCLE", "B", "B"],
	"left": ["L1", "ZL", "LB"], "right": ["R1", "ZR", "RB"],
	"power": ["L2 + R2", "L + R", "LT + RT"], "charge": ["L2 / R2", "L / R", "LT / RT"],
	"reload": ["SQUARE", "B", "X"],
	"glide": ["L3", "LEFT STICK IN", "LEFT STICK IN"],
}
## Nintendo prints A where the others print B. The buttons stay where they are,
## with Y for jump, and only yes and no go by name. Its triggers shoot and its
## shoulders hold the big shots; the others have it the other way round.
const NINTENDO: Dictionary = {
	&"jump": [JOY_BUTTON_X], &"reload": [JOY_BUTTON_A], &"ui_accept": [JOY_BUTTON_B], &"ui_select": [JOY_BUTTON_B], &"ui_cancel": [JOY_BUTTON_A],
	&"charge": [JOY_BUTTON_LEFT_SHOULDER], &"charge_right": [JOY_BUTTON_RIGHT_SHOULDER],
}
const NINTENDO_TRIGGERS: Dictionary = {&"shoot_left": JOY_AXIS_TRIGGER_LEFT, &"shoot": JOY_AXIS_TRIGGER_RIGHT}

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
	_set_up(_make_of(device))


static func _set_up(now: int) -> void:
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
	for action: StringName in NINTENDO_TRIGGERS:
		var e := InputEventJoypadMotion.new()
		e.device = -1
		e.axis = NINTENDO_TRIGGERS[action]
		e.axis_value = 1.0
		_give(action, [e], true)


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
