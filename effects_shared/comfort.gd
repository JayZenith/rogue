extends RefCounted
## What the player has asked for: how much the camera moves by itself, how fast
## it turns, and which thing is in their hands. Kept in the settings file.

static var shake: float = 1.0 ## 0 not at all, 1 all of it
static var look: float = 1.0 ## times the usual speed
static var invert_y: bool = false
static var pad: bool = false ## the last thing touched was a controller
static var make: int = Make.PLAYSTATION ## whose names are printed on it

static var device: int = 0 ## the controller he last touched

enum Make { PLAYSTATION, NINTENDO, XBOX }
## What a prompt asks for, and the button that does it: PlayStation, Nintendo, Xbox.
const NAMES: Dictionary = {
	"jump": ["CROSS", "B", "A"], "step": ["CIRCLE", "A", "B"], "lock": ["TRIANGLE", "X", "Y"],
	"yes": ["CROSS", "B", "A"], "back": ["CIRCLE", "A", "B"],
	"left": ["L1", "L", "LB"], "right": ["R1", "R", "RB"],
	"power": ["L2 + R2", "ZL + ZR", "LT + RT"], "charge": ["L2 / R2", "ZL / ZR", "LT / RT"],
	"reload": ["SQUARE", "Y", "X"],
	"glide": ["L3", "LEFT STICK IN", "LEFT STICK IN"],
}
## Every pad is held the same: each button does what the one in that place does on a
## PlayStation pad. Only what is printed on them changes.


static func named(what: String) -> String:
	return NAMES[what][make]


static func _make_of(device: int) -> int:
	var n: String = Input.get_joy_name(device).to_lower()
	if "nintendo" in n or "switch" in n or "joy-con" in n:
		return Make.NINTENDO
	return Make.XBOX if "xbox" in n or "x-box" in n or "xinput" in n else Make.PLAYSTATION


## Learns whose names to print for the controller in their hands.
static func holding(which: int) -> void:
	device = which
	make = _make_of(which)


## It kicks in his hands. Only ever because he has been hit.
static func rumble(hard: float) -> void:
	if not pad or not Input.get_connected_joypads().has(device):
		return
	var k: float = clampf(hard, 0.0, 1.0)
	Input.start_joy_vibration(device, lerpf(0.35, 1.0, k), lerpf(0.25, 1.0, k), lerpf(0.16, 0.45, k))


## Whatever was touched last is what the prompts talk about, everywhere.
static func touched(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		pad = true
		holding(e.device)
	elif e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and e.screen_relative.length() > 3.0):
		pad = false
