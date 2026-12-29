extends CanvasLayer
## Who is talking, and what they said. One line at the foot of the screen, the
## name in that voice's own colour, gone when the voice is.

const INK: Dictionary = {
	"PACE": Color(0.42, 0.80, 1.0), "ADA": Color(1.0, 0.80, 0.46), "ALAN": Color(1.0, 0.72, 0.40), "GRACE": Color(0.95, 0.78, 0.62),
	"NEWS": Color(0.72, 0.76, 0.80), "ME": Color(0.93, 0.90, 0.84), "THE COPY": Color(1.0, 0.30, 0.34),
	"PACE (YOU)": Color(0.42, 0.80, 1.0), "THE VOICE ON THE SPEAKERS": Color(1.0, 0.42, 0.34), "ADA'S VOICE": Color(1.0, 0.80, 0.46),
	"THE HELPER, IN PACE'S VOICE": Color(0.42, 0.80, 1.0), "PACE'S VOICE, ON THE SPEAKERS": Color(0.42, 0.80, 1.0), "OUTSIDE": Color(1.0, 0.86, 0.62)}

static var _one: CanvasLayer
static var _lines: Dictionary = {}

var _voice: AudioStreamPlayer
var _owner: Node
var _parts: Array = [] # [text, share of the time]
var _starts: Array[float] = [] ## when each of them begins, in seconds
var _name: Label
var _text: Label
var _row: HBoxContainer
var _a: float = 0.0
var _cap: String = ""


static func tell(from: Node, line: StringName, voice: AudioStreamPlayer) -> void:
	if _lines.is_empty():
		_lines = JSON.parse_string(FileAccess.get_file_as_string("res://audio/lines.json"))
	if not is_instance_valid(_one):
		_one = load("res://audio/caption.gd").new()
		from.get_tree().root.add_child(_one)
	_one.call(&"_say", line, voice)


func _init() -> void:
	name = &"Captions" # films leave this one alone
	layer = 96
	_row = HBoxContainer.new()
	_row.anchor_left = 0.5
	_row.anchor_right = 0.5
	_row.anchor_top = 1.0
	_row.anchor_bottom = 1.0
	_row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_row.offset_bottom = -52.0
	_row.add_theme_constant_override(&"separation", 14)
	_row.modulate.a = 0.0
	add_child(_row)
	_name = _label(19)
	_text = _label(25)


func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override(&"outline_size", 7)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_row.add_child(l)
	return l


func _say(line: StringName, voice: AudioStreamPlayer) -> void:
	_parts.clear()
	if not _lines.has(String(line)) or (String(line).begins_with("poem_") and not String(line) in ["poem_9", "poem_10"]): # the rest of it is on the screen as he says it
		return
	_voice = voice
	var who: String = _lines[String(line)][0]
	_name.text = who
	_name.visible = who != "ME" # a thought needs no name on it
	_name.add_theme_color_override(&"font_color", INK.get(who, Color.WHITE))
	# A breath in the line is a new caption, so nobody reads ahead of the voice.
	var all: float = 0.0
	# Heard, when it is known: the second each breath begins (tools/sound/breaths.py).
	var heard: Array = _lines[String(line)][2] if (_lines[String(line)] as Array).size() > 2 else []
	var n: int = 0
	var from: int = 0
	_starts.clear()
	for turn: String in _lines[String(line)][1]:
		var held: String = ""
		for bit: String in turn.split(" ... "):
			if held == "":
				from = n
			n += 1
			held = bit if held == "" else held + " " + bit
			if held.length() < 26 and bit != turn.split(" ... ")[-1]:
				continue
			_parts.append([held, float(held.length()) + 7.0])
			if from < heard.size():
				_starts.append(float(heard[from]))
			all += float(held.length()) + 7.0
			held = ""
	for p: Array in _parts:
		p[1] /= all
	if _starts.size() != _parts.size():
		_starts.clear()


## Hands full. What is said then is heard, and nothing is written over it.
func _fighting() -> bool:
	for f: Node in get_tree().get_nodes_in_group(&"fights"):
		if f.call(&"in_fight") and is_instance_valid(f.get(&"player")) and (f.get(&"player").get(&"player_input").get(&"scripted") != true or f.get(&"_grab_t") is float and f.get(&"_grab_t") > 0.0):
			return true
	for bar: Node in get_tree().get_nodes_in_group(&"boss_bar"):
		if (bar as Control).visible and is_instance_valid(bar.get(&"_player")):
			var pad: Node = bar.get(&"_player").get(&"player_input")
			if pad != null and pad.get(&"scripted") != true:
				return true
	return false


func _process(delta: float) -> void:
	var on: bool = is_instance_valid(_voice) and _voice.playing and not _parts.is_empty()
	_row.visible = not _fighting()
	if on:
		var f: float = _voice.get_playback_position() / maxf(_voice.stream.get_length(), 0.1)
		var i: int = 0
		if not _starts.is_empty():
			while i < _parts.size() - 1 and _voice.get_playback_position() >= _starts[i + 1] - 0.05:
				i += 1
		while _starts.is_empty() and i < _parts.size() - 1 and f > float(_parts[i][1]):
			f -= float(_parts[i][1])
			i += 1
		_text.text = _parts[i][0]
	if not is_instance_valid(_voice):
		_a = 0.0 # whoever was talking went with the place they were in
	_a = move_toward(_a, 1.0 if on else 0.0, delta * (9.0 if on else 4.0))
	_row.modulate.a = _a
