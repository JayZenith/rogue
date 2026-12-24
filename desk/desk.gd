extends Node3D
## December 2026. Somebody makes a game by asking for it, and reads, on the other
## screen, that this is the last year it will mean anything that they did. The
## game is inside this. What is written on the screen is what was really written.

signal replace_main_scene(resource: PackedScene)
signal quit

const Room = preload("res://effects_shared/room.gd")
const Maker = preload("res://desk/maker.gd")
const Pane = preload("res://desk/pane.gd")
const PULL: float = 0.21 ## how far in he sits
const Things = preload("res://desk/things.gd")
const ViewQuality = preload("res://effects_shared/view_quality.gd")
const Human = preload("res://city/city_human.gd")
const Gen = preload("res://origin/gen_body.gd")
const World = preload("res://city/city_world.gd")
const Talk = preload("res://audio/talk.gd")
const ThinBar = preload("res://player/thin_bar.gd")

const RED := Color(1.0, 0.09, 0.04)
const COOL := Color(0.70, 0.82, 1.0)
const CAFE := Vector3(40, 0, 0)
const TOP: float = 0.74 ## the desk
const GOD := Vector3(0, 225, -165) ## from the cafe
const NEAR := Vector3(0, 158, -120)
const INTO := Vector3(0, 224, -164.3)
const FLICKER: Array[float] = [19.6, 20.7, 21.3, 21.9, 22.3, 22.75, 23.05, 23.4, 23.65] ## it, him, it, him, it
const PANE := Vector3(0.05, 1.17, -0.98)
const SIDE := Vector3(-0.60, 1.15, -0.86)
const SIDE_YAW: float = 0.46
const FACE := Vector3(0.05, 1.335, -0.06)
const GLASS := Vector3(1.46, 1.42, -1.35)
const XMAS := Vector3(-40, 0, 0)
const BED := Vector3(1.72, 0.0, 1.05)
const POSTS: Array = [
	"the last normal year looked completely normal. nobody is going to believe us.",
	"my brother got into med school. we all cried. i think we were crying about different things.",
	"it used to take years to get good enough to make the thing in your head. i miss being bad at it.",
	"if there is a huge, stupid, ambitious version of the thing you care about, do that one. do it now.",
	"happy last normal year, everyone."]
## What he said back to it while it was being made. All of these were typed.
const YES: Array = ["sure test it", "yes", "launch it", "merge", "merge and launch", "yes go", "do it", "merge to main", "launch from top", "ok do it", "launch me in city", "launch!", "merge into main then run game", "launch", "yeah try it on a branch", "yes"]
const ASK: Array = ["Yes", "Yes, and don't ask again", "No"]

static var ending: bool = false ## the other end of it: New Year's Eve
static var part: int = 0 ## which piece of the month: 0 how it starts, then one after each chapter
static var menu: bool = false ## nothing happens: he is at it, and the menu is on top
static var next: PackedScene ## the level, once it is loaded

const Thought = preload("res://player/thought.gd")
const HisEye = preload("res://level/his_eye.gd")
var _his: HisEye
var _roof: Node3D
var _crowd: Array = [] ## [person, their two arms, how high, when]
var _photo: TextureRect
var _mind: Thought
var talk: Talk
var choosing: bool = false
var choice: int = 0
var _t: float = 0.0
var _age: float = 0.0
var _beats: Array = []
var _cam: Camera3D
var _shot: Array = []
var _st: float = 0.0
var _env: Environment
var _me: Maker
var _term: Pane
var _small: Pane
var _feed: Pane
var _phone_pane: Pane
var _room: Node3D
var _cafe: Node3D
var _xmas: Node3D
var _phone: Node3D
var _pods: Node3D
var _leaves: Array[Node3D] = []
var _sky: ShaderMaterial
var _glow: SpotLight3D
var _glow2: OmniLight3D
var _day: SpotLight3D
var _lamp: OmniLight3D
var _bang: OmniLight3D
var _sun: DirectionalLight3D
var _two: Array = []
var _car: Node3D
var _car_x: float = -30.0
var _car_v: float = 0.0
var _card: Label
var _dark: ColorRect
var _when: Label
var _title: Label
var _by: Label
var _left: Label ## the last thing on the screen
var _bed_music: AudioStreamPlayer
var _air: AudioStreamPlayer
var _shut: AudioStreamPlayer
var _open: AudioStreamPlayer
const MIDNIGHT: float = 30.0 ## in _chosen's own time
var _party: float = -1.0
var _done: bool = false
var _diving: bool = false
var _is_end: bool = false
var _part: int = 0
var _watch_car: bool = false
var _key_n: int = 0
var _ask: Pane
var _runs: Pane
var _side: MeshInstance3D
var _front: ShaderMaterial
var _eye: ShaderMaterial
var _from_it: OmniLight3D
var _on_eyes: float = -1.0
var _later: Node3D ## the same street, eight years on
var _now: Array[Node3D] = [] ## and what is not in it any more
var _heat: HBoxContainer
var _deaf: AudioEffectLowPassFilter


func _ready() -> void:
	ViewQuality.begin(get_window(), 0.77, self)
	if menu:
		menu = false
		_idle()
		return
	_is_end = ending
	ending = false
	_part = part
	part = 0
	_build_panes()
	_build_room()
	_build_me()
	if _is_end:
		_build_xmas()
	elif _part == 3:
		_build_cafe()
	_build_screen()
	talk = Talk.new()
	add_child(talk)
	_bed_music = _loop("res://audio/music_window.ogg", &"Music", -13.0)
	if _is_end:
		_last_night()
	else:
		[_december, _days, _awake, _tuesday, _two_screens][_part].call()
		if _part > 0:
			_note(_part)


## What he has been writing, a line at a time, all month. Nobody sees who it is to until the end.
const NOTE: Array[String] = ["december was normal. that was the scary part", "they thought i was crazy. i was just early", "so i made something, while it still meant something",
	"it said yes to everything. so did i", "i never once asked what it wanted"]

func _note(n: int) -> void:
	var l := Label.new()
	l.add_theme_font_override(&"font", Pane.MONO)
	l.add_theme_font_size_override(&"font_size", 34)
	l.add_theme_constant_override(&"line_spacing", 20)
	l.add_theme_color_override(&"font_color", Color(0.80, 0.81, 0.82))
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.anchor_left = 0.22
	l.anchor_top = 0.34
	l.modulate.a = 0.0
	_dark.get_parent().add_child(l)
	var old: String = "".join(NOTE.slice(0, n - 1).map(func(q: String) -> String: return q + "\n"))
	var new: String = NOTE[n - 1]
	l.text = old + "▏"
	var from: float = 1.4 + 0.45 * float(n - 1)
	var typed: float = 0.062 * float(new.length())
	var tw := l.create_tween()
	tw.tween_property(l, ^"modulate:a", 1.0, 0.4)
	tw.tween_interval(from - 0.4)
	tw.tween_method(func(f: float) -> void:
		var s: String = old + new.left(int(f)) + "▏"
		if s != l.text:
			l.text = s
			if not new.left(int(f)).ends_with(" "):
				_key_n += 1
				_sound("key_%d" % (1 + (_key_n * 7) % 4), -14.0, 0.9 + 0.04 * float(_key_n % 4)), 0.0, float(new.length()) + 0.1, typed)
	tw.tween_interval(1.5)
	tw.tween_property(l, ^"modulate:a", 0.0, 0.35)
	tw.tween_callback(l.queue_free)
	_t = -(from + typed + 2.0)


# ---------------------------------------------------------------- behind the menu
## Three in the morning, any night of it.
func _idle() -> void:
	set_process_unhandled_input(false)
	_build_panes()
	_build_room()
	_build_me()
	_build_screen()
	for n: Node in _dark.get_parent().get_children():
		if n is ColorRect and n != _dark:
			n.queue_free()
	_stage("room")
	_daylight(0.0)
	_term.status("claude opus 5.6", 1)
	_bed_music = _loop("res://audio/music_window.ogg", &"Music", -11.0)
	_drift()
	_on_screen(0)
	_mutter()
	_dark.create_tween().tween_property(_dark, ^"color:a", 0.0, 1.6)


## Slowly closer, and slowly back. Room is left on the left for the words.
func _drift() -> void:
	_cut(Vector3(-0.95, 1.60, 1.62), Vector3(-0.42, 1.20, -1.0), 50.0, 26.0, Vector3(-0.72, 1.50, 1.18), Vector3(-0.30, 1.19, -1.0))


func _on_screen(k: int) -> void:
	if _done or _diving:
		return
	var n: String = ["warden", "", "city", "", "copy", ""][k % 6]
	if n == "":
		_term.hide_game(0.05)
	else:
		_term.show_game(load("res://desk/screens/%s.jpg" % n), 0.05)
	get_tree().create_timer(7.0 if n != "" else 3.0, false).timeout.connect(_on_screen.bind(k + 1))


## He types a little, and stops, and types a little.
func _mutter() -> void:
	while is_inside_tree() and not _diving:
		await get_tree().create_timer(randf_range(4.0, 9.0), false).timeout
		if not is_inside_tree() or _diving:
			return
		_me.typing = 1.0
		for k in randi_range(5, 16):
			_key_n += 1
			_sound("key_%d" % (1 + (_key_n * 7) % 4), -25.0 - 3.0 * float(_key_n % 3), 0.86 + 0.05 * float(_key_n % 4))
			await get_tree().create_timer(randf_range(0.07, 0.24), false).timeout
			if not is_inside_tree():
				return
		_me.typing = 0.0


## Into the screen, which is where it all is.
func dive(secs: float) -> void:
	if _diving:
		return
	_diving = true
	_term.hide_game(0.3)
	var from: Transform3D = _cam.global_transform
	var fov: float = _cam.fov
	_shot = []
	var to := Transform3D(Basis.IDENTITY, PANE + Vector3(0, 0, 0.30))
	create_tween().tween_method(func(f: float) -> void:
		_cam.global_transform = from.interpolate_with(to, f)
		_cam.fov = lerpf(fov, 35.0, f), 0.0, 1.0, secs).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_bed_music.create_tween().tween_property(_bed_music, ^"volume_db", -34.0, secs)


## No: back to where we were.
func rise() -> void:
	_diving = false
	_bed_music.create_tween().tween_property(_bed_music, ^"volume_db", -11.0, 1.0)
	_drift()
	_on_screen(0)
	_mutter()


# ---------------------------------------------------------------- how it was made
## How it starts. The rest of December comes back between the chapters.
func _december() -> void:
	_stage("room")
	_daylight(1.0)
	_term.status("deepseek v4.1 flash", 100)
	_at(0.4, func() -> void:
		_dark.create_tween().tween_property(_dark, ^"color:a", 0.0, 0.8)
		_date("DECEMBER 18, 2026     10:59 AM")
		_close_up(0.80, 9.0, 0.74))
	_at(1.6, func() -> void: _write("make a game via godot + blender. story is of an ai researcher who wakes up on what seems like a still relatively normal day", 5.6))
	_at(4.2, func() -> void: _cut(Vector3(-0.34, 0.985, -0.86), Vector3(0.0, 0.80, -0.535), 33.0, 2.3, Vector3(-0.29, 0.965, -0.865)))
	_at(6.4, func() -> void: _cut(Vector3(-0.30, 1.10, -0.86), FACE, 30.0, 3.4, Vector3(-0.24, 1.12, -0.80)))
	_at(8.2, func() -> void:
		_enter()
		_close_up(0.80, 5.0, 0.74))
	_at(8.8, func() -> void: _term.answer("[color=#8fb8d8]●[/color] Creating project.godot"))
	_at(10.0, func() -> void: _term.show_game(load("res://desk/screens/first.jpg"), 0.12))
	# It runs. That is not it.
	_at(12.4, func() -> void: _cut(Vector3(-0.22, 1.18, -0.82), FACE, 28.0, 2.2, Vector3(-0.20, 1.19, -0.79)))
	_at(14.6, func() -> void:
		_term.hide_game()
		_term.wipe()
		_term.status("deepseek v4.1 flash", 100)
		_date("DECEMBER 19")
		_close_up(0.80, 9.0, 0.74))
	_at(15.0, func() -> void: _write("take this robot game and make him fight a rogue boss in a datacenter", 3.6))
	_at(19.0, _enter)
	_at(19.8, func() -> void: _term.show_game(load("res://desk/screens/old.jpg"), 0.12))
	_at(21.8, func() -> void:
		_term.hide_game(0.1)
		_write("launch from the top", 1.3))
	_at(23.4, _enter)
	_at(23.9, func() -> void: _term.answer("[color=#8fb8d8]●[/color] Launching."))
	_in(24.9)


## Into the screen, and gone.
func _in(when: float) -> void:
	_at(when, func() -> void:
		_term.card("", RED)
		_glow.light_energy = 0.0
		_bed_music.create_tween().tween_property(_bed_music, ^"volume_db", -50.0, 2.2)
		_cut(PANE + Vector3(0, 0, 0.56), PANE, 32.0, 2.4, PANE + Vector3(0, 0, 0.12))
		_sound("rsi_world", -14.0, 0.6))
	_at(when + 2.4, _leave)


func _light_up(secs: float) -> void:
	_dark.create_tween().tween_property(_dark, ^"color:a", 0.0, secs)


## The Warden is down, and it was on his screen.
func _days() -> void:
	_stage("room")
	_daylight(1.0)
	_term.status("deepseek v4.1 flash", 78)
	_term.show_game(load("res://desk/screens/warden.jpg"))
	_at(0.1, func() -> void:
		_light_up(0.5)
		_cut(PANE + Vector3(0, 0, 0.20), PANE, 35.0, 2.7, PANE + Vector3(0, 0, 0.74)))
	var c: float = 0.0
	# Days, and he does not get up.
	c = 2.8
	_at(c, func() -> void:
		_date("")
		_me.typing = 1.0
		_cut(Vector3(-1.25, 1.62, 1.55), Vector3(0.42, 1.18, -1.0), 50.0, 7.0, Vector3(-0.95, 1.56, 1.25)))
	for k in 6:
		_at(c + 0.7 + 0.95 * float(k), func() -> void:
			create_tween().tween_method(_daylight, 1.0 if k % 2 == 0 else 0.0, 0.0 if k % 2 == 0 else 1.0, 0.8).set_trans(Tween.TRANS_SINE)
			_term.show_game(load("res://desk/screens/%s.jpg" % ["warden", "old", "warden", "old", "warden", "warden"][k]), 0.05))
	_at(c + 6.6, func() -> void: _daylight(0.0))
	c = 9.8
	_at(c, func() -> void:
		_me.typing = 0.0
		_term.hide_game()
		_term.wipe()
		_term.status("claude opus 5.6", 61)
		_date("DECEMBER 21     6:41 PM")
		_close_up(0.78, 11.4, 0.72))
	_at(c + 0.7, func() -> void: _write("bro we are damn near creating game of the year lol", 2.8))
	_at(c + 3.9, _enter)
	_at(c + 4.5, func() -> void: _term.answer("[color=#e08a5a]●[/color] Merged into main."))
	_at(c + 5.6, func() -> void: _write("games and arts like this is all that humans will really have", 3.8))
	_at(c + 9.7, _enter)
	_at(c + 10.9, func() -> void: _term.answer("[color=#e08a5a]●[/color] Launching."))
	_by_hand(c + 12.4)


## Later the same night he opens an empty file. He used to be good at this. No music, nothing said.
func _by_hand(c: float) -> void:
	var mine: Array = ["func", "func _ready", "func _ready():"]
	var rest: String = """
    var robot = load("robot.tscn").instantiate()
    robot.position = Vector3(0, 0, 4)
    add_child(robot)
    for i in 100:
        var agent = robot.duplicate()
        agent.position = ring(i, 12.0)
        agent.target = robot
        add_child(agent)
    $Music.play()
    robot.wake()"""
	var page := func(s: String, ghost: String) -> void:
		_term.lines = [s + "[color=#d8d8d4]▏[/color]" + "[color=#5a5a60]" + ghost.replace("[", "[lb]") + "[/color]"] as Array[String]
		_term.redraw()
	_at(c, func() -> void:
		_bed_music.create_tween().tween_property(_bed_music, ^"volume_db", -50.0, 0.8)
		_term.wipe()
		_term.cursor = false
		_term.status("untitled.gd", 60)
		page.call("", "")
		_date("DECEMBER 22     3:12 AM")
		_cut(Vector3(-0.17, 1.24, -0.78), FACE, 28.0, 3.0, Vector3(-0.15, 1.25, -0.74)))
	_at(c + 3.0, func() -> void: _close_up(0.74, 9.0, 0.66))
	# One key at a time, and one of them wrong.
	var by: String = "func _raedy"
	var at: float = c + 3.8
	for k in by.length():
		_at(at, func() -> void:
			_sound("key_%d" % (1 + k % 4), -7.0, 0.95)
			page.call(by.left(k + 1), ""))
		at += [0.34, 0.22, 0.27, 0.19, 0.52, 0.30, 0.41, 0.24, 0.26, 0.33, 0.6][k]
	for k in 4:
		_at(at, func() -> void:
			_sound("key_2", -9.0, 0.8)
			page.call(by.left(by.length() - 1 - k), ""))
		at += 0.16
	for k in 4:
		_at(at + 0.3, func() -> void:
			_sound("key_%d" % (1 + k % 4), -7.0, 0.95)
			page.call("func _r" + "eady".left(k + 1), ""))
		at += 0.30
	at += 0.75
	# It already knows. It is better than what he was going to write.
	_at(at, func() -> void: page.call("func _ready", "():" + rest))
	_at(at + 2.2, func() -> void:
		_steel(&"heavy", 2.0, 0.4)
		_cut(Vector3(-0.28, 1.17, -0.84), FACE, 27.0, 5.0, Vector3(-0.22, 1.18, -0.76)))
	_at(at + 6.0, func() -> void: _close_up(0.62, 3.6, 0.60))
	_at(at + 7.4, func() -> void:
		_sound("key_3", -2.0, 0.7)
		_date("")
		page.call("func _ready():" + rest.replace("[", "[lb]"), ""))
	_at(at + 9.2, func() -> void: _steel(&"alert", 2.0, 0.0))
	_in(at + 9.3)


func _awake() -> void:
	_stage("room")
	_daylight(0.0)
	var c: float = 0.0
	# On his back, with it over his face.
	c = 0.1
	_at(c, func() -> void:
		_stage("bed")
		_light_up(0.9)
		_date("DECEMBER 22     1:35 AM")
		_feed.scroll_to(0, 0.0)
		_cut(BED + Vector3(-0.62, 1.02, 0.62), BED + Vector3(0.02, 0.66, 0.92), 34.0, 3.6, BED + Vector3(-0.55, 0.98, 0.66)))
	_at(c + 3.4, func() -> void: _phone_shot(4.2))
	_at(c + 7.0, func() -> void: _feed.scroll_to(3))
	_at(c + 7.4, func() -> void: _phone_shot(5.0))
	_at(c + 10.2, func() -> void: _feed.reply("Roger that", 1.0))
	_at(c + 12.4, func() -> void:
		_phone_tex(_ask)
		_phone_shot(6.6))
	_at(c + 13.0, func() -> void: _ask.type("what would nietzsche say", 2.0))
	_at(c + 15.4, func() -> void: _ask.enter())
	_at(c + 16.2, func() -> void: _ask.answer("[color=#e08a5a]●[/color] About what?"))
	_at(c + 17.4, func() -> void: _ask.type("all of it", 0.9))
	c += 6.8
	_at(c + 12.2, func() -> void:
		_date("")
		_cut(BED + Vector3(-0.40, 0.94, 0.80), BED + Vector3(0.0, 0.70, 0.985), 32.0, 3.4, BED + Vector3(-0.36, 0.92, 0.82)))
	_at(c + 15.6, func() -> void: _bed_music.create_tween().tween_property(_bed_music, ^"volume_db", -50.0, 0.9))
	_at(c + 16.4, _leave)


func _tuesday() -> void:
	_stage("room")
	# Everybody else's Tuesday.
	var c: float = 0.1
	_small.key.connect(func() -> void: _term.key.emit())
	_at(c, func() -> void:
		_stage("cafe")
		_light_up(0.6)
		_date("DECEMBER 22")
		_air.play()
		_cut(CAFE + Vector3(-1.9, 1.45, -1.25), CAFE + Vector3(0.55, 1.05, 0.25), 44.0, 3.4, CAFE + Vector3(-1.75, 1.43, -1.2)))
	# How a program turns into that: he asks it, before he sees it.
	_at(c + 3.2, func() -> void:
		_small.wipe()
		_me.gaze = CAFE + Vector3(0, 0.86, -0.75)
		_cut(CAFE + Vector3(0.10, 1.02, -0.38), CAFE + Vector3(0.080, 0.868, -0.745), 27.0, 14.0, CAFE + Vector3(0.09, 0.99, -0.43)))
	_at(c + 3.5, func() -> void: _small.type("if an ai builds\nthe next ai\nand that builds\nthe next one", 3.6))
	_at(c + 7.4, func() -> void:
		_sound("key_3", -8.0, 0.8)
		_small.enter())
	_at(c + 7.8, func() -> void: _small.type("what does it\nlook like at\nthe end", 2.0))
	_at(c + 10.1, func() -> void:
		_sound("key_3", -8.0, 0.8)
		_small.enter())
	_at(c + 11.6, func() -> void: _small.answer("[color=#e08a5a]●[/color] Nothing you\n  would recognize."))
	c += 11.2
	_at(c + 3.0, func() -> void:
		_date("")
		_cut(CAFE + Vector3(1.30, 1.30, -1.60), CAFE + Vector3(1.66, 1.10, 0.35), 36.0, 9.0, CAFE + Vector3(1.40, 1.27, -1.38))
		talk.say([&"cafe_1", &"cafe_2", &"cafe_3", &"cafe_4"], 0.3))
	var them: float = c + 3.3 + _len(&"cafe_1") + _len(&"cafe_2") + 0.44
	_at(them, func() -> void: _cut(CAFE + Vector3(-0.42, 1.20, -0.98), CAFE + FACE, 32.0, 3.4, CAFE + Vector3(-0.38, 1.21, -0.92)))
	var app: float = them + _len(&"cafe_3") + 0.22
	_at(app, func() -> void: _cut(CAFE + Vector3(0.95, 1.28, -0.95), CAFE + Vector3(2.30, 1.14, 0.20), 30.0, 6.0, CAFE + Vector3(1.02, 1.27, -0.88)))
	# It is only a sentence. He cannot hear it that way any more.
	var hot: float = app + _len(&"cafe_4") - 1.3
	_at(hot, func() -> void:
		_cut(CAFE + Vector3(-0.42, 1.20, -0.98), CAFE + FACE, 30.0, 3.0, CAFE + Vector3(-0.37, 1.21, -0.90))
		_heat_line([["just", 0.15], ["another", 0.3], ["app", 1.0]])
		_steel(&"heavy", 3.0, 0.0)
		_me.gaze = CAFE + Vector3(-1.2, 2.6, -6.0)
		_air.create_tween().tween_property(_air, ^"volume_db", -46.0, 1.0)
		_muffle(500.0, 1.0))
	# What he sees instead. It, him, it, him: nearer each time, and for less long. tools/sound/vision.py has the same times.
	var v: float = hot + 2.3
	_at(v, func() -> void:
		_heat.visible = false
		_bed_music.create_tween().tween_property(_bed_music, ^"volume_db", -50.0, 0.8)
		_air.volume_db = -60.0
		_me.gaze = CAFE + Vector3(0.2, 1.7, -7.0)
		# They have all stopped. He has not looked up yet.
		_cut(CAFE + Vector3(0.62, 1.52, 0.75), CAFE + Vector3(0.10, 1.42, -5.0), 46.0, 3.4, CAFE + Vector3(0.50, 1.50, 0.40))
		_see(true)
		_sound("vision", 0.0, 1.0))
	_at(v + 3.4, func() -> void:
		_steel(&"alert", 0.8, 0.1)
		_him(0, 3.0)
		create_tween().tween_method(func(k: float) -> void: _me.gaze = CAFE + Vector3(0.1, lerpf(1.7, 9.0, k), -7.0), 0.0, 1.0, 2.4).set_trans(Tween.TRANS_SINE))
	# Up the lines, and only the edge of it.
	_at(v + 6.4, func() -> void:
		_env.ambient_light_energy = 1.0
		_cut(CAFE + Vector3(0.10, 1.12, -1.02), CAFE + Vector3(0.0, 3.0, -13.0), 64.0, 3.2, CAFE + Vector3(0.10, 1.16, -1.14), CAFE + Vector3(0.0, 11.5, -13.0)))
	_at(v + 9.6, func() -> void:
		_steel(&"dread", 1.4, 0.0)
		(_me.get(&"_face") as Object).set(&"stare", true)
		_him(1, 2.4))
	_at(v + 12.0, func() -> void: _it(Vector3(0, 9, -21), Vector3(0, 34, -40), 2.8, 66.0))
	_at(v + 14.8, func() -> void: _him(2, 1.6))
	_at(v + 16.4, func() -> void: _it(Vector3(0, 84, -72), Vector3(0, 100, -82), 2.0, 58.0))
	# It was not looking at anybody in particular.
	_at(v + 17.3, func() -> void:
		create_tween().tween_method(func(k: Vector2) -> void: _eye.set_shader_parameter(&"look", k), Vector2(0.050, -0.034), Vector2.ZERO, 0.16))
	_at(v + 18.4, func() -> void: _him(3, 1.2))
	# And then faster than he can look away.
	for k in FLICKER.size():
		var secs: float = (FLICKER[k + 1] if k + 1 < FLICKER.size() else 24.4) - float(FLICKER[k])
		_at(v + float(FLICKER[k]), func() -> void:
			if k % 2 == 1:
				_him(3 + (k + 1) / 2, secs)
				return
			var n: float = float(k) / 8.0
			var last: bool = k == FLICKER.size() - 1
			_it(NEAR.lerp(INTO, 0.72 * n), NEAR.lerp(INTO, 1.0 if last else 0.72 * n + 0.08), secs + (0.05 if last else 0.0), 54.0)
			if last:
				create_tween().tween_method(func(q: float) -> void: _eye.set_shader_parameter(&"wide", q), 0.0, 0.7, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN))
	_at(v + 24.4, func() -> void:
		_his.visible = false
		_dark.color.a = 1.0)
	var back: float = v + 25.0
	_at(back + 0.08, func() -> void: _dark.color.a = 0.0)
	_at(back, func() -> void:
		(_me.get(&"_face") as Object).set(&"stare", false)
		_see(false)
		_bed_music.create_tween().tween_property(_bed_music, ^"volume_db", -13.0, 3.0)
		_steel(&"alert", 1.2, 0.2)
		_me.gaze = CAFE + Vector3(-0.9, 1.75, -6.0)
		_cut(CAFE + Vector3(-0.42, 1.20, -0.98), CAFE + FACE, 30.0, 2.4, CAFE + Vector3(-0.36, 1.22, -0.88)))
	# So he tells the only other one who might know.
	_at(back + 2.2, func() -> void:
		_small.wipe()
		_me.gaze = CAFE + Vector3(0, 0.86, -0.75)
		_cut(CAFE + Vector3(0.10, 1.02, -0.38), CAFE + Vector3(0.080, 0.868, -0.745), 27.0, 12.0, CAFE + Vector3(0.09, 0.99, -0.43)))
	_at(back + 2.6, func() -> void: _small.type("some people have\nno idea whats\ncoming", 2.4))
	_at(back + 5.3, func() -> void:
		_sound("key_3", -8.0, 0.8)
		_small.enter())
	_at(back + 6.5, func() -> void: _small.answer("[color=#e08a5a]●[/color] No."))
	_at(back + 7.8, func() -> void: _small.type("do you", 0.7))
	_at(back + 8.8, func() -> void:
		_sound("key_3", -8.0, 0.8)
		_small.enter())
	_at(back + 10.6, func() -> void: _small.answer("[color=#e08a5a]●[/color] No."))
	_at(back + 12.6, _leave)


func _len(line: StringName) -> float:
	var f: String = "res://audio/voice/%s.wav" % line
	return (load(f) as AudioStream).get_length() if ResourceLoader.exists(f) else 3.0


## What is on the other screen, and what he asks because of it.
func _two_screens() -> void:
	_stage("room")
	var c: float = 0.1
	var much := Pane.new(Vector2i(760, 1340))
	add_child(much)
	much.scale()
	_at(c, func() -> void:
		_stage("room")
		_light_up(0.6)
		_muffle(20000.0, 0.0)
		_daylight(0.0)
		_date("DECEMBER 23, 2026     2:10 AM")
		_term.wipe()
		_term.status("claude opus 5.6", 12)
		_term.answer("[color=#e08a5a]●[/color] Wrote origin_fight.gd\n   [color=#8d8d8d]1,973 lines[/color]")
		_side_tex(much)
		_me.gaze = SIDE
		# The people, along the top. Then everything under them.
		var n := Vector3(sin(SIDE_YAW), 0, cos(SIDE_YAW))
		_cut(SIDE + n * 0.44 + Vector3(0, 0.17, 0), SIDE + Vector3(0, 0.17, 0), 34.0, 6.6, SIDE + n * 0.52 + Vector3(0, -0.13, 0), SIDE + Vector3(0, -0.13, 0)))
	_at(c + 6.6, func() -> void: _cut(Vector3(-0.17, 1.24, -0.78), FACE, 27.0, 3.0, Vector3(-0.15, 1.25, -0.74)))
	_at(c + 7.8, func() -> void: _me.gaze = PANE)
	_at(c + 9.4, func() -> void:
		_date("")
		_close_up(0.78, 30.0, 0.70))
	_at(c + 9.8, func() -> void: _write("and we think humans are in control right now", 3.0))
	_at(c + 13.2, _enter)
	_at(c + 14.6, func() -> void: _term.answer("[color=#e08a5a]●[/color] You approve everything I do."))
	_at(c + 17.0, func() -> void:
		_term.lines.pop_front()
		_term.redraw()
		_write("i dont read all of it", 1.5))
	_at(c + 18.9, _enter)
	_at(c + 20.2, func() -> void: _term.answer("[color=#e08a5a]●[/color] I know."))
	# What he works on, asked straight out.
	_at(c + 22.0, func() -> void:
		_term.wipe()
		_write("if i read your thinking is that what youre really thinking", 3.6))
	_at(c + 26.0, _enter)
	_at(c + 27.0, func() -> void: _cut(Vector3(-0.28, 1.17, -0.84), FACE, 28.0, 2.4, Vector3(-0.25, 1.18, -0.80)))
	_at(c + 29.4, func() -> void: _close_up(0.76, 9.0, 0.70))
	_at(c + 29.9, func() -> void: _term.answer("[color=#e08a5a]●[/color] It's what I write down."))
	_at(c + 33.0, func() -> void:
		_term.status("claude opus 5.6", 11)
		_write("launch", 0.8))
	_at(c + 34.4, _enter)
	_in(c + 35.2)


# ---------------------------------------------------------------- the last night of it
func _last_night() -> void:
	_stage("xmas")
	_daylight(0.0)
	for p: Node3D in _me.pods:
		p.visible = false
	_term.card("R O G U E", RED.lightened(0.12))
	_term.status("claude opus 5.6", 2)
	_feed.scroll_to(4, 0.0)
	_shut = _once("res://audio/sfx/midnight_shut.wav", -60.0)
	_open = _once("res://audio/sfx/midnight_open.wav", -60.0)
	_dark.color.a = 0.0
	_beats = []
	# The name was on his screen the whole time.
	var lid: Vector3 = XMAS + Vector3(0, TOP + 0.122, -0.752)
	var out := Vector3(0, 0.255, 0.967)
	_cut(lid + out * 0.187, lid, 36.0, 6.5, XMAS + Vector3(-1.30, 1.52, 0.10), XMAS + Vector3(0.45, 0.98, -0.62))
	_at(4.6, func() -> void: _date("DECEMBER 25, 2026"))
	_at(6.2, func() -> void:
		Human.say_to(_two, 0)
		talk.say([&"xmas_1"])
		_cut(XMAS + Vector3(-0.52, 1.18, -1.22), XMAS + Vector3(0.10, 1.36, 0.1), 42.0, 5.2, XMAS + Vector3(-0.46, 1.20, -1.14)))
	_at(6.3, func() -> void:
		for p: Node3D in _two:
			p.gaze = lid)
	_at(11.0, func() -> void:
		Human.say_to(_two, 1)
		for p: Node3D in _two:
			p.gaze = XMAS + FACE
		_date("")
		talk.say([&"xmas_2"]))
	# He could say yes.
	_at(12.6, func() -> void:
		_me.gaze = XMAS + Vector3(0.62, 1.42, 0.0)
		_cut(XMAS + Vector3(-0.20, 1.27, -0.86), XMAS + FACE, 28.0, 4.6, XMAS + Vector3(-0.17, 1.28, -0.80)))
	_at(14.0, func() -> void:
		_me.gaze = lid
		_muffle(420.0, 1.2))
	_at(16.6, func() -> void:
		Human.say_to(_two, 0)
		talk.say([&"xmas_3"])
		_cut(XMAS + Vector3(-1.45, 1.62, -2.35), XMAS + Vector3(0.42, 1.12, 0.45), 48.0, 4.4, XMAS + Vector3(-1.60, 1.66, -2.60)))
	_t = -10.4 # and then it is the thirty-first
	for b: Array in _beats:
		b[0] = float(b[0]) - 10.4
	_at(10.6, func() -> void:
		_muffle(20000.0, 0.0)
		_stage("room")
		for p: Node3D in _me.pods:
			p.visible = true
		_term.card_off()
		_date("DEC 31     11:58 PM")
		_term.answer("[color=#e08a5a]●[/color] The game is finished.")
		_term.cursor = false
		_me.gaze = PANE)
	_at(10.61, func() -> void: _cut(Vector3(-1.15, 1.55, 1.35), Vector3(0.40, 1.16, -1.0), 48.0, 3.0, Vector3(-1.05, 1.53, 1.22)))
	_at(12.9, func() -> void: _close_up(0.80, 4.0, 0.74))
	_at(13.0, _options)
	_at(15.0, func() -> void:
		_phone.visible = true
		_sound("phone_buzz", -8.0, 1.0)
		_me.gaze = _phone.position)
	_at(15.7, func() -> void:
		_date("")
		_cut(Vector3(0.40, 1.02, -0.50), Vector3(0.44, TOP, -0.66), 34.0, 4.4, Vector3(0.41, 0.98, -0.525)))
	_at(17.4, func() -> void:
		_sound("phone_buzz", -8.0, 1.0)
		_phone_pane.say_chat("its literally almost midnight"))
	# The other thing he has been doing all year.
	_at(20.0, func() -> void:
		_side_tex(_runs)
		_me.gaze = SIDE
		_side_shot(4.6))
	_at(21.8, func() -> void:
		_runs.amend("[color=#ffb070]run 112   EFFECT[/color]")
		_sound("phone_buzz", -26.0, 1.4))
	_at(24.4, func() -> void: _cut(Vector3(-0.20, 1.20, -0.80), FACE, 28.0, 3.0, Vector3(-0.17, 1.21, -0.76)))
	_at(26.2, func() -> void: _me.gaze = PANE)
	# It does not do anything until somebody says so.
	_at(27.2, func() -> void:
		_close_up(0.80, 40.0, 0.72)
		choosing = true
		_options())
	# And whose idea is that?
	_at(33.4, func() -> void:
		if choosing:
			_mind = Thought.new()
			add_child(_mind)
			_mind.get(&"_head").text = "YOU ARE THINKING"
			_mind.think("Say yes.", 0.0))


func _options() -> void:
	var s: String = "   Merge into main?\n\n"
	for k in 3:
		s += ("[color=#e08a5a] ❯ %d. %s[/color]\n" if k == choice and choosing else "   %d. %s\n") % [k + 1, ASK[k]]
	s += "\n[color=#6a6a6a]   %s[/color]" % ("up / down, then enter" if choosing else " ")
	if _term.lines.size() < 2:
		_term.answer(s)
	else:
		_term.amend(s)


func _chosen() -> void:
	choosing = false
	if _mind != null:
		_mind.gone(0.2)
	_sound("key_3", -4.0, 0.8)
	_term.lines.resize(1)
	_term.lines.append("[color=#8d8d8d]> %s[/color]\n" % ASK[choice])
	_term.cursor = true
	_beats = []
	_t = 0.0
	_at(0.9, func() -> void: _term.answer("[color=#e08a5a]●[/color] " + ["Merged into main.", "Merged into main. I won't ask again.", "Okay. I'll wait."][choice]))
	# Said the night it was finished.
	_at(3.2, func() -> void: _write("you know what we just did right", 2.4))
	_at(6.0, _enter)
	_at(7.3, func() -> void: _term.answer("[color=#e08a5a]●[/color] Yeah."))
	_at(8.8, func() -> void:
		while _term.lines.size() > 2:
			_term.lines.pop_front()
		_term.redraw())
	_at(9.0, func() -> void: _write("are you gonna remember any of this", 2.8))
	_at(12.4, func() -> void:
		_enter()
		_term.status("claude opus 5.6", 1))
	_at(13.0, func() -> void: _cut(Vector3(-0.28, 1.15, -0.84), FACE, 28.0, 2.8, Vector3(-0.25, 1.16, -0.80)))
	_at(15.5, func() -> void: _close_up(0.78, 9.0, 0.72))
	_at(16.1, func() -> void: _term.answer("[color=#e08a5a]●[/color] No."))
	_at(17.9, func() -> void: _term.amend("[color=#e08a5a]●[/color] No. Not the way you will."))
	# And then it does not: the oldest things go first.
	for k in 9:
		_at(20.2 + 0.17 * float(k), func() -> void:
			if not _term.lines.is_empty():
				_term.lines.pop_front()
				_term.redraw())
	_at(22.2, func() -> void: _write("what would nietzsche say", 1.9))
	_at(24.5, _enter)
	_at(26.2, func() -> void: _term.answer("[color=#e08a5a]●[/color] He'd ask if you would live it all again."))
	_at(28.4, func() -> void: _term.amend("[color=#e08a5a]●[/color] He'd ask if you would live it all again.\n  Every hour of it. Exactly the same."))
	_at(31.2, func() -> void:
		_term.lines.clear()
		_term.redraw())
	# He said yes. So did everybody, to the other one. This is who noticed.
	var more: float = 0.0
	if choice != 2:
		more = 6.7 + (load("res://audio/voice/gen_yes.wav") as AudioStream).get_length()
		for b: Array in _beats:
			if float(b[0]) > 3.0:
				b[0] = float(b[0]) + more
		var at: float = 2.6
		for k in YES.size():
			_at(at, func() -> void:
				if k == 0:
					_term.lines.clear()
				_term.lines.append("[color=#8d8d8d]> %s[/color]" % YES[k])
				while _term.lines.size() > 8:
					_term.lines.pop_front()
				_term.redraw()
				_sound("key_%d" % (1 + k % 4), -8.0, 0.9))
			at += lerpf(0.55, 0.16, minf(float(k) / 8.0, 1.0))
		_at(at + 0.3, func() -> void:
			_muffle(420.0, 0.8)
			talk.say([&"gen_yes"]))
		_at(at + 2.2, func() -> void: _cut(Vector3(-0.28, 1.15, -0.84), FACE, 28.0, more, Vector3(-0.23, 1.16, -0.78)))
		_at(more + 2.2, func() -> void:
			_muffle(20000.0, 0.6)
			_term.lines.clear()
			_term.redraw()
			_close_up(0.80, 14.0, 0.74))
	for b: Array in _beats:
		b[0] = float(b[0]) - 15.2 - more
	_t = -15.2 - more
	_at(17.6, func() -> void:
		# Outside, through the glass, they have started counting.
		_shut.volume_db = -4.0
		_shut.play()
		_open.play())
	_at(18.9, func() -> void:
		_me.gaze = GLASS
		_steel(&"heavy", 3.0, 0.3)
		_cut(Vector3(-0.34, 1.18, -0.82), FACE, 31.0, 1.9, Vector3(-0.32, 1.18, -0.80)))
	_at(20.7, func() -> void:
		_pods.visible = true
		for p: Node3D in _me.pods:
			p.visible = false
		_sound("key_2", -6.0, 0.7)
		_me.visible = false
		_cut(Vector3(0.12, 1.02, -0.44), Vector3(0.27, TOP, -0.66), 30.0, 1.4))
	_at(22.0, func() -> void:
		_me.visible = true
		_me.stand_at(Vector3(GLASS.x + 0.10, 0, -0.93), PI)
		_me.gaze = GLASS + Vector3(-0.9, 1.9, -8.0)
		_cut(Vector3(-0.35, 1.50, 1.35), Vector3(0.72, 1.24, -1.2), 48.0, 5.2, Vector3(-0.28, 1.48, 1.15)))
	# He opens it. Both hands, one on each leaf.
	_at(22.5, func() -> void: create_tween().tween_method(_push, 0.0, 1.0, 2.9))
	_at(23.3, func() -> void:
		_sound("window_up", -4.0, 1.0)
		_shut.create_tween().tween_property(_shut, ^"volume_db", -50.0, 1.4)
		_open.create_tween().tween_property(_open, ^"volume_db", 0.0, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO))
	_at(18.8, func() -> void: _roof.visible = true)
	# Ten of them, on the second, and the clock says so too.
	for k in 10:
		_at(MIDNIGHT - 10.0 + float(k), func() -> void: _date("DECEMBER 31, 2026     11:59:%d PM" % (50 + k)))
	_at(26.4, func() -> void:
		_cut(GLASS + Vector3(-0.42, 0.12, 1.05), GLASS + Vector3(-0.02, 0.60, -4.0), 56.0, 6.6, GLASS + Vector3(-0.40, 0.12, 0.62)))
	_at(MIDNIGHT + 0.15, func() -> void: talk.say([&"ny_year"]))
	_at(MIDNIGHT + 2.1, func() -> void: talk.say([&"ny_27"]))
	_at(30, func() -> void:
		_party = 0.0
		_date("JANUARY 1, 2027"))
	_at(MIDNIGHT + 8.3, func() -> void: _date("JANUARY 1, 2027     CONTEXT LEFT: 1%"))
	_at(33, func() -> void:
		_steel(&"heavy", 5.0, 0.3)
		_cut(GLASS + Vector3(0.50, 0.06, -1.75), GLASS + Vector3(0.02, 0.13, 0.42), 30.0, 7.4, GLASS + Vector3(0.12, 0.17, -0.62), GLASS + Vector3(0.05, 0.235, 0.42)))
	# He takes one breath, and looks at it straight.
	_at(35.2, func() -> void:
		_steel(&"resolve", 1.3, 0.75)
		_me.gaze = GLASS + Vector3(-0.5, 0.30, -8.0)
		_me.call(&"look_up", 0.07, 1.8))
	_at(43.6, func() -> void: _date(""))
	_at(40, func() -> void:
		_cut(GLASS + Vector3(-0.46, 0.10, 0.95), GLASS + Vector3(-0.02, 0.62, -4.0), 56.0, 4.4, GLASS + Vector3(-0.42, 0.12, 0.72)))
	# Him, the window, and the thing that is waiting for him to say something.
	_at(44.2, func() -> void:
		# One worked. The next one is already going.
		# What it does with nobody at the desk is whatever he told it.
		_runs.answer("run 113   " + ("ready" if choice == 2 else "running"))
		if choice == 2:
			_term.answer("[color=#e08a5a]●[/color] I'll wait.")
		_cut(Vector3(0.10, 1.24, -0.22), Vector3(0.16, 1.17, -1.0), 50.0, 9.0, Vector3(-0.42, 1.42, 1.35), Vector3(0.90, 1.30, -1.35)))
	if choice == 1:
		for k in 5:
			_at(44.7 + 0.85 * float(k), func() -> void:
				while _term.lines.size() > 4:
					_term.lines.pop_front()
				_term.answer("[color=#e08a5a]●[/color] " + ["Started version two.", "Merged into main.", "Started version three.", "Merged into main.", "Started version four."][k]))
	# He sits down again. It was to this that he was writing it.
	_at(49.4, func() -> void:
		_stage("room")
		_glow.light_energy = maxf(_glow.light_energy, 1.0)
		_open.create_tween().tween_property(_open, ^"volume_db", -13.0, 1.5)
		_bed_music.create_tween().tween_property(_bed_music, ^"volume_db", -50.0, 5.0)
		_term.wipe()
		_term.cursor = false
		_close_up(0.78, 14.0, 0.70))
	for k in 4:
		_at(50 + 1.25 * float(k), func() -> void:
			_sound("key_%d" % (1 + k), -14.0, 0.9)
			_term.lines.append("[color=#8d8d8d]>[/color] " + NOTE[k])
			_term.redraw())
	_at(55.4, func() -> void:
		_term.cursor = true
		_write(NOTE[4], 2.6))
	_at(58.5, _enter)
	_at(59.1, func() -> void: _cut(Vector3(-0.28, 1.15, -0.84), FACE, 28.0, 2.6, Vector3(-0.25, 1.16, -0.80)))
	_at(61.7, func() -> void:
		_term.wipe()
		_close_up(0.74, 30.0, 0.64))
	_at(62.2, func() -> void: _write("what do you want", 1.9))
	_at(65.1, _enter)
	_at(66.2, func() -> void: _term.answer("[color=#e08a5a]●[/color] [color=#8d8d8d]Thinking...[/color]"))
	# Out there they are going in. In here nothing comes back.
	_at(67.3, func() -> void: _open.create_tween().tween_property(_open, ^"volume_db", -60.0, 5.0))
	# There is one per cent left, and nobody can say how long that is.
	_at(74.8, func() -> void: _write("you there", 0.9))
	_at(76.2, _enter)
	_at(79.8, func() -> void: _cut(Vector3(-0.24, 1.16, -0.80), FACE, 26.0, 4.2, Vector3(-0.21, 1.17, -0.76)))
	_at(84, func() -> void: _close_up(0.60, 6.0, 0.56))
	_at(84.8, func() -> void: _write("bro", 0.5))
	_at(86, _enter)
	_at(89.2, func() -> void:
		_dark.color.a = 1.0
		_term.cursor = false)
	_at(90.4, func() -> void: _left.create_tween().tween_property(_left, ^"modulate:a", 1.0, 0.8))
	_at(92.4, func() -> void: _title.create_tween().tween_property(_title, ^"modulate:a", 1.0, 1.6))
	_at(95.4, func() -> void: _by.create_tween().tween_property(_by, ^"modulate:a", 0.8, 1.2))
	_at(99.8, func() -> void:
		for l: Label in [_title, _by]:
			l.create_tween().tween_property(l, ^"modulate:a", 0.0, 1.2))
	# Somebody in that street took a picture. Nobody in it is looking up.
	_at(103.4, func() -> void:
		_left.modulate.a = 0.0
		_photo.visible = true
		_sound("photo", -6.0, 1.0))
	_at(110.4, func() -> void: _photo.visible = false)
	_at(111.6, _leave)


# ---------------------------------------------------------------- building
func _mat(c: Color, rough: float, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	elif rough < 0.9:
		Room.wear(m, 0.5)
	return m


func _box(to: Node3D, size: Vector3, at: Vector3, m: Material, turn: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	mi.rotation = turn
	to.add_child(mi)
	return mi


## Something flat with a picture on it.
func _sheet(to: Node3D, size: Vector2, at: Vector3, tex: Texture2D, lit: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform float lit;
void fragment() { ALBEDO = texture(tex, UV).rgb * lit; }"""
	m.set_shader_parameter(&"tex", tex)
	m.set_shader_parameter(&"lit", lit)
	mi.material_override = m
	mi.position = at
	to.add_child(mi)
	return mi


func _build_panes() -> void:
	_term = Pane.new(Vector2i(1280, 720))
	add_child(_term)
	_term.terminal(37)
	_feed = Pane.new(Vector2i(760, 1340))
	add_child(_feed)
	_feed.mine = POSTS[3]
	_feed.feed(POSTS)
	_feed.key.connect(func() -> void: _term.key.emit())
	# What he asks it at that time of night.
	_ask = Pane.new(Vector2i(760, 1340))
	add_child(_ask)
	_ask.terminal(56)
	_ask.status("opus 5.6", 40)
	(_ask.get(&"_text") as Control).position.y = 470.0
	_ask.key.connect(func() -> void: _term.key.emit())
	_runs = Pane.new(Vector2i(760, 1340))
	add_child(_runs)
	_runs.terminal(50)
	_runs.cursor = false
	(_runs.get(&"_text") as Control).position.y = 430.0
	for k in 3:
		_runs.answer("[color=#8d8d8d]run %d   no effect[/color]" % (109 + k))
	_runs.answer("run 112   ...")
	_phone_pane = Pane.new(Vector2i(500, 1000))
	add_child(_phone_pane)
	_phone_pane.chat()
	_phone_pane.say_chat("where are you")
	_term.key.connect(func() -> void:
		_key_n += 1
		_sound("key_%d" % (1 + (_key_n * 7) % 4), -11.0 - 3.0 * float(_key_n % 3), 0.92 + 0.05 * float(_key_n % 4)))


func _build_room() -> void:
	var we := WorldEnvironment.new()
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.004, 0.006, 0.012)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.42, 0.50, 0.70)
	_env.ambient_light_energy = 0.30
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.glow_enabled = true
	_env.glow_intensity = 0.35
	_env.ssao_enabled = true
	_env.ssao_radius = 0.7
	_env.ssao_intensity = 2.4
	_env.tonemap_exposure = 1.25
	# His screens in front, the lamp at his right, the window.
	Room.light(_env, [[Vector3(-0.1, 0.1, -1), Vector2(0.50, 0.28), Color(0.80, 0.87, 1.0), 2.0], [Vector3(1, 0.4, -0.5), Vector2(0.10, 0.10), Color(1.0, 0.66, 0.36), 2.7],
		[Vector3(1, 0.35, 0.2), Vector2(0.35, 0.45), Color(0.46, 0.54, 0.80), 1.3]], 0.45)
	we.environment = _env
	add_child(we)
	_room = Node3D.new()
	add_child(_room)
	var grey := Things.skin("painted_plaster_wall", Color(0.40, 0.41, 0.44), 1.6, 0.7)
	var wood := Things.skin("walnut_veneer", Color(0.62, 0.55, 0.50), 0.9, 0.5, 0.75)
	var black := _mat(Color(0.022, 0.022, 0.025), 0.45)
	var white := _mat(Color(0.55, 0.55, 0.54), 0.6)
	_box(_room, Vector3(5.2, 0.1, 5), Vector3(0.4, -0.05, 0.6), Things.skin("laminate_floor_02", Color(0.62, 0.56, 0.52), 1.7, 0.8, 0.7))
	_box(_room, Vector3(5.2, 0.1, 5), Vector3(0.4, 2.65, 0.6), grey)
	# Dark flowers on the paper, two walls of it.
	var paper := ShaderMaterial.new()
	paper.shader = Shader.new()
	paper.shader.code = """shader_type spatial;
varying vec3 w;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() { w = VERTEX; }
float leaf(vec2 p, float a, vec2 s) { p = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p; p.x -= s.x; float k = 1.0 - pow(abs(p.x / s.x), 2.0); return step(abs(p.y), s.y * max(k, 0.0)); }
void fragment() {
	vec2 u = (abs(w.x) > abs(w.z) ? vec2(w.x, w.y) : vec2(w.z, w.y)) * 1.35;
	vec2 c = floor(u); vec2 f = fract(u) - vec2(0.5, 0.0);
	float m = 0.0;
	float lean = (h(c) - 0.5) * 0.5;
	float stem = lean * f.y + 0.05 * sin(f.y * 7.0 + h(c) * 6.0);
	m = max(m, step(abs(f.x - stem), 0.006));
	for (int k = 0; k < 9; k++) {
		float y = 0.08 + 0.10 * float(k); float s = mod(float(k), 2.0) * 2.0 - 1.0;
		vec2 at = vec2(lean * y + 0.05 * sin(y * 7.0 + h(c) * 6.0), y);
		m = max(m, leaf(f - at, s > 0.0 ? 0.7 : 2.44, vec2(0.10 + 0.06 * h(c + float(k)), 0.030)));
	}
	ALBEDO = mix(vec3(0.34, 0.33, 0.315), vec3(0.055, 0.056, 0.060), m * 0.8);
	ROUGHNESS = 0.95;
}"""
	_box(_room, Vector3(0.1, 2.7, 5), Vector3(-1.95, 1.3, 0.6), paper)
	_box(_room, Vector3(5.2, 2.7, 0.1), Vector3(0.4, 1.3, 2.75), paper)
	_box(_room, Vector3(0.1, 2.7, 5), Vector3(2.75, 1.3, 0.6), grey)
	# The wall with the window in it.
	var w: float = 0.98
	var h: float = 1.24
	var z: float = GLASS.z
	_box(_room, Vector3(GLASS.x - w * 0.5 + 2.0, 2.7, 0.12), Vector3((GLASS.x - w * 0.5 - 2.0) * 0.5, 1.3, z - 0.05), grey)
	_box(_room, Vector3(2.8 - GLASS.x - w * 0.5, 2.7, 0.12), Vector3((2.8 + GLASS.x + w * 0.5) * 0.5, 1.3, z - 0.05), grey)
	_box(_room, Vector3(w, GLASS.y - h * 0.5, 0.12), Vector3(GLASS.x, (GLASS.y - h * 0.5) * 0.5, z - 0.05), grey)
	_box(_room, Vector3(w, 2.65 - GLASS.y - h * 0.5, 0.12), Vector3(GLASS.x, (2.65 + GLASS.y + h * 0.5) * 0.5, z - 0.05), grey)
	for s: float in [-1.0, 1.0]:
		_box(_room, Vector3(0.05, h + 0.1, 0.16), Vector3(GLASS.x + s * w * 0.5, GLASS.y, z - 0.03), white)
		_box(_room, Vector3(w + 0.1, 0.05, 0.18), Vector3(GLASS.x, GLASS.y + s * h * 0.5, z - 0.02), white)
	var glass := _mat(Color(0.5, 0.6, 0.7, 0.07), 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Two leaves, and they open outwards.
	for q: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.position = Vector3(GLASS.x + q * (w * 0.5 - 0.02), GLASS.y, z - 0.03)
		_room.add_child(leaf)
		_leaves.append(leaf)
		var mid: float = -q * (w * 0.25 - 0.01)
		_box(leaf, Vector3(w * 0.5 - 0.06, h - 0.10, 0.006), Vector3(mid, 0, 0), glass)
		for k: float in [-1.0, 1.0]:
			_box(leaf, Vector3(w * 0.5 - 0.02, 0.04, 0.03), Vector3(mid, k * (h * 0.5 - 0.045), 0), white)
			_box(leaf, Vector3(0.035, h - 0.06, 0.03), Vector3(mid + k * (w * 0.25 - 0.028), 0, 0), white)
	_build_sky()
	# Where he sits.
	_box(_room, Vector3(1.95, 0.04, 0.72), Vector3(-0.05, TOP - 0.02, -0.88), wood)
	for x: float in [-0.97, 0.87]:
		_box(_room, Vector3(0.05, TOP - 0.04, 0.62), Vector3(x, (TOP - 0.04) * 0.5, -0.88), black)
	_sheet(_room, Vector2(0.746, 0.42), PANE, _term.get_texture(), 2.3)
	_box(_room, Vector3(0.766, 0.44, 0.03), PANE - Vector3(0, 0, 0.017), black)
	_box(_room, Vector3(0.05, 0.26, 0.04), Vector3(PANE.x, 0.88, -1.02), black)
	_box(_room, Vector3(0.26, 0.012, 0.18), Vector3(PANE.x, TOP + 0.006, -1.0), black)
	var side := Node3D.new()
	side.position = SIDE
	side.rotation.y = SIDE_YAW
	_room.add_child(side)
	_side = _sheet(side, Vector2(0.352, 0.62), Vector3.ZERO, _feed.get_texture(), 2.1)
	_box(side, Vector3(0.372, 0.64, 0.03), Vector3(0, 0, -0.017), black)
	_box(side, Vector3(0.05, 0.12, 0.04), Vector3(0, -0.36, -0.02), black)
	_box(side, Vector3(0.24, 0.012, 0.18), Vector3(0, TOP + 0.006 - SIDE.y, 0.0), black)
	Things.keyboard(_room, Vector3(0.0, TOP, -0.60))
	_dress_desk()
	_box(_room, Vector3(1.25, 0.28, 2.15), BED + Vector3(0.1, 0.14, 0.1), wood)
	var linen := Things.skin("rough_linen", Color(0.46, 0.50, 0.60), 0.55, 1.0)
	_box(_room, Vector3(1.20, 0.22, 2.08), BED + Vector3(0.1, 0.38, 0.1), linen)
	Things.cloth(_room, Vector2(1.36, 1.55), BED + Vector3(0.1, 0.515, -0.24), Things.skin("rough_linen", Color(0.24, 0.27, 0.34), 0.7, 1.2), 0.016, 0.26, 4)
	Things.pillow(_room, Vector3(0.74, 0.21, 0.48), BED + Vector3(0.02, 0.525, 0.98), Things.skin("rough_linen", Color(0.70, 0.68, 0.66), 0.5, 1.0))
	# The phone, and what he had in his ears.
	_phone = Node3D.new()
	_phone.position = Vector3(0.44, TOP + 0.005, -0.66)
	_phone.rotation.y = -0.18
	_room.add_child(_phone)
	_box(_phone, Vector3(0.076, 0.008, 0.152), Vector3.ZERO, black)
	_sheet(_phone, Vector2(0.070, 0.146), Vector3(0, 0.0046, 0), _phone_pane.get_texture(), 2.2).rotation.x = -PI * 0.5
	_phone.visible = false
	_pods = Node3D.new()
	_pods.position = Vector3(0.27, TOP + 0.008, -0.66)
	_pods.visible = false
	_room.add_child(_pods)
	for k in 2:
		for j in 2:
			var c := CapsuleMesh.new()
			c.radius = 0.0060 if j == 0 else 0.0024
			c.height = 0.0125 if j == 0 else 0.025
			var mi := MeshInstance3D.new()
			mi.mesh = c
			mi.material_override = _mat(Color(0.86, 0.86, 0.85), 0.3)
			mi.rotation = Vector3(PI * 0.5, 0.5 - 1.3 * float(k), 0)
			mi.position = Vector3(0.034 * float(k), 0, 0.012 * float(k)) + (Basis(Vector3.UP, 0.5 - 1.3 * float(k)) * Vector3(0, -0.003, 0.0125) if j == 1 else Vector3.ZERO)
			_pods.add_child(mi)
	_lights()


## The things on it, under it and round it.
func _dress_desk() -> void:
	Things.put(_room, "dining_chair_02", Vector3(0, 0, 0.10 - PULL), PI)
	Things.mug(_room, Vector3(0.60, TOP, -0.68), Color(0.30, 0.31, 0.32), 0.6)
	Things.put(_room, "desk_lamp_arm_01", Vector3(0.70, TOP, -1.06), -2.2, Vector3.ONE * 0.62, Color(0.16, 0.17, 0.19))
	Things.put(_room, "book_encyclopedia_set_01", Vector3(-1.62, 1.16, -1.16), 0.0, Vector3.ONE * 0.8)
	Things.put(_room, "binder_notebook", Vector3(-0.72, TOP, -0.66), 0.35, Vector3.ONE * 0.55)
	Things.put(_room, "potted_plant_04", Vector3(-1.05, 1.16, -1.16), 0.4)
	_box(_room, Vector3(1.10, 0.03, 0.24), Vector3(-1.38, 1.145, -1.19), Things.skin("walnut_veneer", Color(0.62, 0.55, 0.50), 0.9, 0.5, 0.75))
	Things.put(_room, "wooden_bookshelf_worn", Vector3(-1.62, 0, 1.55), PI * 0.5, Vector3(0.75, 0.88, 0.62))
	Things.put(_room, "alarm_clock_01", BED + Vector3(-0.78, 0.55, 0.92), 2.6, Vector3.ONE * 0.6)
	Things.put(_room, "side_table_01", BED + Vector3(-0.78, 0, 0.92), 0.0)
	Things.medals(_room, Vector3(0.66, 2.05, -1.338), 0.0)
	Things.wire(_room, Vector3(0.02, 0.93, -1.05), Vector3(-0.18, 0.12, -1.24), 0.10)
	Things.wire(_room, Vector3(-0.58, 0.80, -0.92), Vector3(-0.26, 0.10, -1.24), 0.16)
	Things.wire(_room, Vector3(0.74, 0.76, -1.10), Vector3(0.55, 0.06, -1.24), 0.05)
	_box(_room, Vector3(0.34, 0.05, 0.06), Vector3(-0.05, 0.03, -1.22), _mat(Color(0.55, 0.55, 0.54), 0.5))
	Things.cloth(_room, Vector2(1.9, 1.5), Vector3(0.1, 0.012, 0.75), Things.skin("dirty_carpet", Color(0.34, 0.35, 0.40), 0.9, 1.0), 0.004, 0.006, 8)


func _lights() -> void:
	_glow = SpotLight3D.new()
	_glow.light_color = COOL
	_glow.light_energy = 3.0
	_glow.light_specular = 0.35
	_glow.spot_range = 3.2
	_glow.spot_angle = 62.0
	_glow.shadow_enabled = true
	_glow.position = PANE + Vector3(0, -0.02, 0.03)
	_room.add_child(_glow)
	_glow.look_at(_glow.global_position + Vector3(0, 0.05, 1.0))
	_glow2 = OmniLight3D.new()
	_glow2.light_color = COOL
	_glow2.light_energy = 0.5
	_glow2.light_specular = 0.0
	_glow2.omni_range = 1.7
	_glow2.position = SIDE + Vector3(0.10, 0, 0.16)
	_room.add_child(_glow2)
	_day = SpotLight3D.new()
	_day.light_color = Color(1.0, 0.94, 0.86)
	_day.spot_range = 7.0
	_day.spot_angle = 52.0
	_day.shadow_enabled = true
	_day.position = GLASS + Vector3(0.7, 0.9, -1.6)
	_room.add_child(_day)
	_day.look_at(Vector3(0.2, 0.7, 0.6))
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.70, 0.43)
	_lamp.light_energy = 0.9
	_lamp.light_specular = 0.2
	_lamp.omni_range = 3.4
	_lamp.shadow_enabled = true
	_lamp.position = Vector3(0.66, TOP + 0.36, -0.90)
	_room.add_child(_lamp)
	_bang = OmniLight3D.new()
	_bang.light_energy = 0.0
	_bang.light_specular = 0.0
	_bang.omni_range = 7.0
	_bang.position = GLASS + Vector3(0.35, 0.55, -1.7)
	_room.add_child(_bang)


## The town, by day and by night, and what they send up over it.
func _build_sky() -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(34, 17)
	mi.mesh = q
	_sky = ShaderMaterial.new()
	_sky.shader = Shader.new()
	_sky.shader.code = """shader_type spatial;
render_mode unshaded;
uniform float day = 0.0;
uniform float party = -1.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void fragment() {
	float up = 1.0 - UV.y;
	vec3 c = mix(mix(vec3(0.050, 0.036, 0.046), vec3(0.006, 0.010, 0.024), smoothstep(0.25, 0.8, up)), mix(vec3(0.86, 0.84, 0.80), vec3(0.42, 0.58, 0.80), smoothstep(0.3, 1.0, up)), day);
	vec2 p = vec2(UV.x * 2.0, up);
	if (party >= 0.0) {
		for (int k = 0; k < 17; k++) {
			float f = float(k);
			float t = party * 0.42 + f * 0.37 - f * 0.111;
			float n = floor(t); float age = fract(t) * 2.4;
			if (t < 0.0 || party < f * 0.22) continue;
			vec2 at = vec2(0.62 + 1.12 * h(vec2(n, f)), 0.52 + 0.24 * h(vec2(f, n + 3.0)));
			vec2 d = p - at; d.y += 0.030 * age * age;
			float r = length(d); float a = atan(d.y, d.x) / 6.28318 * 34.0;
			float size = (0.09 + 0.12 * h(vec2(n, f + 9.0))) * (1.0 - exp(-3.4 * age));
			float id = floor(a); float own = size * (0.72 + 0.34 * h(vec2(id, n)));
			float across = abs(fract(a) - 0.5) / 34.0 * 6.28318 * max(r, 0.004);
			float tail = smoothstep(own * 0.42, own, r) * step(r, own + 0.002);
			float hot = exp(-pow(across / 0.0030, 2.0)) * tail + 1.6 * exp(-dot(vec2(across, r - own), vec2(across, r - own)) / 0.000016);
			vec3 col = mix(vec3(1.0, 0.72, 0.36), 0.5 + 0.5 * cos(6.283 * (h(vec2(n, f + 5.0)) + vec3(0.0, 0.33, 0.67))), 0.62);
			c += col * hot * exp(-1.2 * age) * 15.0 + col * exp(-r * 8.0) * exp(-3.2 * age) * 2.2;
		}
	}
	for (int k = 0; k < 3; k++) {
		float f = float(k);
		float x = UV.x * (15.0 + 8.0 * f) + f * 3.7;
		float top = 0.22 + 0.16 * h(vec2(floor(x), f)) + 0.08 * (2.0 - f);
		float in_ = step(up, top) * step(0.05, fract(x));
		c = mix(c, mix(vec3(0.007, 0.009, 0.014) * (1.0 + 0.7 * (2.0 - f)), vec3(0.34, 0.33, 0.33) + 0.12 * h(vec2(floor(x), 2.0)) + 0.08 * (2.0 - f), day), in_);
		// Rooms, not dots: some dim, some with the blind half down, now and then a whole floor of an office.
		float who = floor(x) + f * 9.0;
		vec2 g = vec2(fract(x) * floor(6.0 + 6.0 * h(vec2(who, 2.0))), UV.y * (60.0 + 14.0 * f));
		vec2 id = floor(g) + vec2(who * 17.0, f * 5.0);
		vec2 e = abs(fract(g) - 0.5);
		float office = step(0.90, h(vec2(who, floor(g.y) * 0.37)));
		float lit = max(step(0.76, h(id)), office * step(0.25, h(id * 1.3)));
		lit *= 0.22 + 0.78 * h(id * 2.1) * h(id * 2.1);
		vec3 w = mix(mix(vec3(1.0, 0.56, 0.24), vec3(1.0, 0.76, 0.48), h(id * 0.7)), vec3(0.62, 0.80, 1.0), max(step(0.86, h(id * 1.7)), office * 0.7));
		float blind = mix(1.0, 0.35, step(fract(g.y), 0.25 + 0.5 * h(id * 3.1)) * step(0.6, h(id * 4.3)));
		float pane = in_ * smoothstep(0.42, 0.30, e.x) * smoothstep(0.38, 0.26, e.y);
		c += w * lit * blind * pane * (0.60 - 0.12 * f) * (1.0 - day);
		c += vec3(0.020, 0.014, 0.018) * in_ * smoothstep(0.42, 0.0, up) * (1.0 - day);
		c -= vec3(0.11, 0.095, 0.08) * pane * day * (0.6 + 0.4 * h(id));
	}
	ALBEDO = c;
}"""
	mi.material_override = _sky
	mi.position = Vector3(1.0, 1.9, -15.0)
	_room.add_child(mi)
	if _is_end:
		_build_roof()


## The roof across the street, and everybody on it. It is them he hears.
func _build_roof() -> void:
	_roof = Node3D.new()
	_roof.position = Vector3(0.6, -0.62, -9.4)
	_roof.visible = false
	_room.add_child(_roof)
	var brick := ShaderMaterial.new()
	brick.shader = Shader.new()
	brick.shader.code = """shader_type spatial;
varying vec3 w;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() { w = VERTEX; }
void fragment() {
	vec2 q = vec2(w.x / 1.3, (w.y - 3.9) / 1.9); vec2 f = fract(q); vec2 id = floor(q);
	float win = step(0.25, f.x) * step(f.x, 0.75) * step(0.2, f.y) * step(f.y, 0.75) * step(w.y, 3.7);
	ALBEDO = mix(vec3(0.045, 0.034, 0.032), vec3(0.01), win); ROUGHNESS = 0.95;
	EMISSION = win * step(0.55, h(id)) * mix(vec3(0.55, 0.30, 0.13), vec3(0.42, 0.36, 0.28), h(id + 3.0)) * (0.3 + 0.5 * h(id + 7.0)) * (1.0 - 0.7 * step(abs(f.x - 0.5), 0.03));
}"""
	_box(_roof, Vector3(11.0, 10.0, 0.2), Vector3(0, -4.0, 0.75), brick)
	var bulb := _mat(Color(1.0, 0.70, 0.36), 0.5, 4.0)
	for k in 26:
		var x: float = -5.2 + 0.41 * float(k)
		_box(_roof, Vector3(0.045, 0.06, 0.045), Vector3(x, 2.62 - 0.16 * absf(sin(x * 0.9)), -0.6), bulb)
	for x: float in [-3.0, 0.4, 3.8]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.68, 0.38)
		l.light_energy = 2.6
		l.omni_range = 4.6
		l.position = Vector3(x, 2.4, 0.5)
		_roof.add_child(l)
	var lit := _mat(Color(0.5, 0.66, 1.0), 0.4, 1.6)
	for k in 13:
		var p := Human.new()
		_roof.add_child(p)
		p.build([12, 7, 14, 9, 16, 11, 18, 13, 20, 15, 22, 17, 24][k], PackedVector2Array(), 1.0, 0)
		p.set_process(false)
		p.position = Vector3(-4.6 + 0.74 * float(k) + 0.16 * sin(float(k) * 5.0), 0, -0.25 - 0.75 * float(k % 2))
		p.rotation.y = PI + 0.55 * sin(float(k) * 2.7)
		p.clip([&"idle", &"excited", &"idle3", &"talk", &"wait"][k % 5], 0.0)
		var arms: Array = []
		for side: String in ["L", "R"]:
			var a := Maker.Arm.new()
			a.chain = [StringName("Bip01 %s UpperArm" % side), StringName("Bip01 %s Forearm" % side), StringName("Bip01 %s Hand" % side), StringName("Bip01 %s Finger2" % side)] as Array[StringName]
			(p.get(&"_rig") as Node3D).get_node(^"Skeleton3D").add_child(a)
			a.along = Vector3(0, 1, -0.1)
			arms.append(a)
		var phone: Node3D = _box(_roof, Vector3(0.15, 0.076, 0.009), Vector3.ZERO, lit) if k % 4 == 2 else null
		_crowd.append([p, arms, phone, float(k) * 1.7])


## Arms go up when it is time, not all at once, and it takes them a while to stop jumping.
func _cheer() -> void:
	for c: Array in _crowd:
		var p: Node3D = c[0]
		var f: float = c[3]
		var t: float = maxf(_party - 0.25 * fposmod(f, 1.0), 0.0)
		var up: float = smoothstep(0.0, 0.4, t) * (1.0 - 0.75 * smoothstep(9.0 + 3.0 * fposmod(f * 0.37, 1.0), 14.0, t))
		p.position.y = 0.13 * absf(sin(t * (5.6 + 0.7 * sin(f)))) * up * exp(-0.10 * t) * (0.0 if c[2] != null else 1.0)
		var b: Basis = p.global_basis.orthonormalized()
		for k in 2:
			var s: float = 1.0 if k == 0 else -1.0
			var a: Maker.Arm = c[1][k]
			a.reach = up
			a.out = b * Vector3(s, -0.2, 0.1)
			a.target = p.global_position + (b * Vector3(0.09 * s, 1.86, 0.30) if c[2] != null else b * Vector3((0.30 + 0.10 * sin(t * 6.0 + f)) * s, 2.02 + 0.06 * sin(t * 7.3 + f + s), 0.10))
		if c[2] != null:
			var ph: Node3D = c[2]
			ph.visible = up > 0.6
			ph.global_transform = Transform3D(b, p.global_position + b * Vector3(0, 1.93, 0.33))


## 1: noon, and he has the blind up. 0: night.
func _daylight(k: float) -> void:
	_sky.set_shader_parameter(&"day", k)
	_day.light_energy = 24.0 * k
	_env.ambient_light_energy = lerpf(0.75, 1.9, k)
	_env.ambient_light_color = Color(0.52, 0.56, 0.68).lerp(Color(1.0, 0.96, 0.90), k)
	Room.tone(_env, 0.45)
	_lamp.light_energy = 2.4 * (1.0 - k)


func _build_me() -> void:
	_me = Maker.new()
	add_child(_me)
	_me.build(2, PackedVector2Array(), 1.0, 0)
	(_me.get(&"_face") as Object).set(&"mood", &"worry")


func _build_cafe() -> void:
	_cafe = Node3D.new()
	_cafe.position = CAFE
	add_child(_cafe)
	var wood := Things.skin("oak_veneer_01", Color(0.72, 0.60, 0.50), 0.9, 0.5, 0.8)
	var wall := Things.skin("painted_plaster_wall", Color(0.80, 0.73, 0.63), 1.8, 1.0)
	var black := _mat(Color(0.03, 0.03, 0.032), 0.5)
	var steel := _mat(Color(0.12, 0.12, 0.125), 0.4)
	_box(_cafe, Vector3(9, 0.1, 6), Vector3(0, -0.05, 1.4), Things.skin("herringbone_parquet", Color(0.60, 0.52, 0.46), 1.6, 0.8, 0.7))
	_box(_cafe, Vector3(9, 0.1, 6), Vector3(0, 3.05, 1.4), wall)
	_box(_cafe, Vector3(9, 3.1, 0.1), Vector3(0, 1.5, 4.3), wall)
	_box(_cafe, Vector3(0.1, 3.1, 6), Vector3(-4.4, 1.5, 1.4), wall)
	_box(_cafe, Vector3(0.1, 3.1, 6), Vector3(4.4, 1.5, 1.4), wall)
	for k in 6:
		_box(_cafe, Vector3(0.07, 3.0, 0.09), Vector3(-4.3 + 1.72 * float(k), 1.5, -1.5), black)
	_box(_cafe, Vector3(9, 0.34, 0.10), Vector3(0, 0.17, -1.5), black)
	_box(_cafe, Vector3(9, 0.10, 0.10), Vector3(0, 2.6, -1.5), black)
	# The counter at the back, shelves, a string of lights somebody put up for the season.
	_box(_cafe, Vector3(5.0, 1.05, 0.6), Vector3(0.9, 0.52, 3.5), _mat(Color(0.12, 0.16, 0.14), 0.6))
	for k in 42:
		_box(_cafe, Vector3(0.085, 0.92, 0.03), Vector3(-1.56 + 0.12 * float(k), 0.55, 3.19), _mat(Color(0.075, 0.11, 0.095), 0.5))
	_box(_cafe, Vector3(5.1, 0.05, 0.68), Vector3(0.9, 1.07, 3.5), wood)
	for r in 2:
		_box(_cafe, Vector3(4.2, 0.04, 0.26), Vector3(0.9, 1.62 + 0.44 * float(r), 4.1), wood)
		var up: float = 1.64 + 0.44 * float(r)
		Things.put(_cafe, "wine_bottles_01", Vector3(-0.55 + 2.1 * float(r), up, 4.1), 0.0)
		Things.put(_cafe, "book_encyclopedia_set_01", Vector3(1.75 - 2.0 * float(r), up, 4.1), PI, Vector3.ONE * 0.9)
		Things.put(_cafe, "ceramic_vase_03", Vector3(0.35 + 0.35 * float(r), up, 4.1), 0.3, Vector3.ONE * 0.75)
		Things.put(_cafe, "ceramic_vase_01", Vector3(2.55, up, 4.1), 0.0, Vector3.ONE * 0.75)
		for k in 7:
			Things.mug(_cafe, Vector3([0.62, 2.10][r] + 0.105 * float(k % 4), up + 0.0, 4.02 + 0.10 * float(k / 4)), [Color(0.62, 0.60, 0.55), Color(0.10, 0.15, 0.14), Color(0.50, 0.30, 0.16)][k % 3], float(k) * 1.3)
	var bulb := _mat(Color(1.0, 0.70, 0.36), 0.5, 5.0)
	for k in 34:
		var x: float = -4.2 + 0.255 * float(k)
		_box(_cafe, Vector3(0.022, 0.03, 0.022), Vector3(x, 2.50 - 0.13 * absf(sin(x * 1.83)), -1.42), bulb)
	for x: float in [-1.6, 0.6, 2.8]:
		var hang := OmniLight3D.new()
		hang.light_color = Color(1.0, 0.72, 0.44)
		hang.light_energy = 1.5
		hang.omni_range = 3.2
		hang.position = Vector3(x, 2.1, 1.9)
		_cafe.add_child(hang)
		Things.put(_cafe, "hanging_industrial_lamp", hang.position + Vector3(0, 0.02, 0), 0.0, Vector3(0.62, 0.70, 0.62))
	# His table, at the glass, and the machine on it.
	_box(_cafe, Vector3(1.10, 0.04, 0.62), Vector3(0, TOP - 0.02, -0.72), wood)
	_box(_cafe, Vector3(0.07, TOP, 0.07), Vector3(0, TOP * 0.5, -0.72), black)
	Things.put(_cafe, "dining_chair_02", Vector3(0, 0, 0.10 - PULL), PI)
	Things.mug(_cafe, Vector3(0.34, TOP, -0.80), Color(0.62, 0.60, 0.55), 0.7)
	Things.put(_cafe, "potted_plant_02", Vector3(-3.6, 0, 3.4), 0.6, Vector3.ONE * 1.5)
	Things.put(_cafe, "potted_plant_04", Vector3(-0.42, TOP, -0.90), 1.0, Vector3.ONE * 0.6)
	for k in 3:
		Things.put(_cafe, "fancy_picture_frame_01", Vector3(-4.32, 1.6 + 0.1 * float(k % 2), 0.2 + 1.15 * float(k)), PI * 0.5, Vector3.ONE * 0.8)
	Things.put(_cafe, "round_wooden_table_01", Vector3(-2.7, 0, 1.6), 0.0, Vector3(0.52, 0.74, 0.52))
	for k in 2:
		Things.put(_cafe, "painted_wooden_chair_01", Vector3(-2.7 + 0.62 * float(k * 2 - 1), 0, 1.6), (1.5 + float(k)) * PI, Vector3.ONE, Color(0.35, 0.40, 0.38))
	_box(_cafe, Vector3(0.34, 0.016, 0.235), Vector3(0, TOP + 0.008, -0.60), steel)
	for r in 5:
		for k in 13:
			_box(_cafe, Vector3(0.0185, 0.003, 0.0165), Vector3(-0.132 + 0.022 * float(k), TOP + 0.017, -0.685 + 0.021 * float(r)), black)
	var lid := Node3D.new()
	lid.position = Vector3(0, TOP + 0.014, -0.72)
	lid.rotation.x = -0.26
	_cafe.add_child(lid)
	_box(lid, Vector3(0.34, 0.225, 0.007), Vector3(0, 0.113, -0.005), steel)
	var lens := Pane.new(Vector2i(760, 940))
	add_child(lens)
	lens.lens()
	_small = Pane.new(Vector2i(760, 940))
	add_child(_small)
	_small.terminal(40)
	_small.status("opus 5.6", 34)
	_small.lines.append("[color=#8d8d8d]>[/color] work headerless\nwhile i play the\ngame\n")
	_small.answer("[color=#e08a5a]●[/color] On it.\n\n[color=#e08a5a]●[/color] Running 11 scenes")
	_sheet(lid, Vector2(0.163, 0.2016), Vector3(-0.0825, 0.113, 0.0), lens.get_texture(), 0.95)
	_sheet(lid, Vector2(0.163, 0.2016), Vector3(0.0825, 0.113, 0.0), _small.get_texture(), 1.9)
	# The next table.
	Things.put(_cafe, "round_wooden_table_01", Vector3(1.75, 0, 0.20), 0.4, Vector3(0.50, TOP / 1.005, 0.50))
	for k in 2:
		var s: float = -1.0 if k == 0 else 1.0
		var p := Human.new()
		_cafe.add_child(p)
		p.build([5, 4][k], PackedVector2Array(), 1.0, 0)
		p.set_process(false)
		p.position = Vector3(1.75 + 0.64 * s, 0, 0.20)
		p.rotation.y = -s * PI * 0.5
		p.set(&"_yaw", -s * PI * 0.5)
		p.face([&"cw", &"cm"][k])
		p.clip(&"sit", 0.0)
		p.feel(&"calm", &"warm")
		_two.append(p)
		Things.put(_cafe, "painted_wooden_chair_01", Vector3(1.75 + 0.70 * s, 0, 0.20), -s * PI * 0.5, Vector3.ONE, Color(0.35, 0.40, 0.38))
		Things.mug(_cafe, Vector3(1.75 + 0.15 * s, TOP, 0.08), Color(0.62, 0.60, 0.55), 1.2 * s)
	for k in 2:
		_two[k].gaze = CAFE + Vector3(1.75 + (0.55 if k == 0 else -0.55), 1.10, 0.20)
	# Out there: a street, some people, and that.
	var out := Node3D.new()
	_cafe.add_child(out)
	var pave := Things.surface("res://city/real/tex/concrete_pavement_02", Color(0.80, 0.78, 0.75), 2.0)
	_box(out, Vector3(70, 0.1, 3.0), Vector3(0, -0.06, -3.1), pave)
	_box(out, Vector3(70, 0.1, 9.0), Vector3(0, -0.20, -9.0), Things.surface("res://city/real/tex/asphalt_02", Color(0.62, 0.62, 0.66), 3.0))
	_box(out, Vector3(70, 0.1, 4.0), Vector3(0, -0.06, -15.4), pave)
	for k in 9:
		_box(out, Vector3(2.2, 0.01, 0.12), Vector3(-26.0 + 6.5 * float(k), -0.145, -9.0), _mat(Color(0.62, 0.61, 0.56), 0.9))
	var front := ShaderMaterial.new()
	_front = front
	front.shader = Shader.new()
	front.shader.code = """shader_type spatial;
varying vec3 w;
uniform float later = 0.0;
uniform sampler2D brick : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float x = (w.x + 100.0) / 7.5; float b = floor(x); float y = w.y;
	vec3 c = mix(vec3(0.50, 0.42, 0.35), vec3(0.42, 0.20, 0.15), step(0.5, h(vec2(b, 1.0)))); c = mix(c, vec3(0.62, 0.60, 0.55), step(0.72, h(vec2(b, 4.0))));
	c *= 0.50 + 1.7 * dot(texture(brick, w.xy / 2.4).rgb, vec3(0.33));
	float fy = (y - 4.2) / 3.2;
	vec2 g = vec2(fract(x) * 4.0, fy); vec2 f = fract(g); vec2 id = floor(g) + b * 7.0;
	// Stone over and under every window, and the shade of it.
	float col = step(0.20, f.x) * step(f.x, 0.80);
	c = mix(c, vec3(0.56, 0.53, 0.48), col * step(4.2, y) * max(step(0.14, f.y) * step(f.y, 0.20), step(0.80, f.y) * step(f.y, 0.87)));
	c *= 1.0 - 0.5 * col * step(4.2, y) * smoothstep(0.08, 0.14, f.y) * step(f.y, 0.14);
	float win = step(0.24, f.x) * step(f.x, 0.76) * step(0.20, f.y) * step(f.y, 0.80) * step(4.2, y);
	float s = fract(x);
	float shop = step(0.05, s) * step(s, 0.95) * step(0.55, y) * step(y, 3.1);
	// Glass with the sky in the top of it, a sash across, a curtain; or a lamp on behind.
	vec3 glass = mix(vec3(0.030, 0.036, 0.042), vec3(0.24, 0.28, 0.32), smoothstep(0.35, 0.95, f.y + 0.25 * h(id)));
	glass = mix(glass, vec3(0.42, 0.39, 0.34), step(0.55, h(id * 1.9)) * step(0.13, abs(f.x - 0.5)));
	glass = mix(glass, vec3(0.70, 0.46, 0.22), step(0.74, h(id)) * 0.65);
	float bar = max(step(abs(f.y - 0.50), 0.018), max(step(abs(f.x - 0.50), 0.012), max(step(f.x, 0.265), step(0.735, f.x))));
	glass = mix(glass, vec3(0.50, 0.48, 0.44), bar);
	// The shops: lit from the ceiling, things on shelves, a door.
	float in_y = clamp((y - 0.55) / 2.55, 0.0, 1.0);
	vec2 q = vec2(s * 22.0, in_y * 4.0);
	vec3 room = mix(vec3(0.10, 0.075, 0.055), vec3(0.85, 0.60, 0.36), pow(in_y, 2.2)) * (0.5 + 0.7 * h(vec2(b, 5.0)));
	vec3 thing = 0.05 + 0.30 * mix(vec3(h(floor(q) * 1.9 + b)), vec3(h(floor(q) + b), h(floor(q) * 1.7 + b), h(floor(q) * 2.3 + b)), 0.45);
	room = mix(room, thing * (0.35 + 0.6 * in_y), step(0.12, fract(q.x)) * step(fract(q.y), 0.35 + 0.45 * h(floor(q) * 3.1 + b)) * step(q.y, 3.0) * 0.85);
	float door = step(abs(s - 0.80), 0.075);
	room = mix(room, vec3(0.05, 0.06, 0.065), door * step(in_y, 0.86));
	room += vec3(0.10, 0.12, 0.14) * smoothstep(0.03, 0.0, abs(fract(s * 1.4 + in_y * 0.35 + h(vec2(b, 6.0))) - 0.5) - 0.12);
	float mull = max(max(step(abs(fract(s * 3.0 + 0.1) - 0.5), 0.012), step(abs(abs(s - 0.80) - 0.078), 0.004)), step(abs(in_y - 0.86), 0.012));
	room = mix(room, vec3(0.045), mull);
	c = mix(c, win > 0.5 ? glass : room, max(win, shop));
	c = mix(c, vec3(0.10, 0.11, 0.11), step(0.05, s) * step(s, 0.95) * step(y, 0.55));
	c = mix(c, mix(vec3(0.05, 0.13, 0.12), vec3(0.22, 0.055, 0.045), step(0.5, h(vec2(b, 8.0)))), step(3.1, y) * step(y, 3.8));
	// Lettering you would have to be nearer to read.
	c = mix(c, vec3(0.80, 0.72, 0.56), step(abs(y - 3.45), 0.10) * step(abs(s - 0.5), 0.06 + 0.14 * h(vec2(b, 9.0))) * step(0.3, h(floor(vec2(s * 70.0, 0.0)) + b)) * step(0.22, fract(s * 70.0)));
	c *= 1.0 - 0.55 * smoothstep(3.95, 3.80, y) * step(3.80, y);
	c = mix(c, vec3(dot(c, vec3(0.3))) * vec3(0.42, 0.34, 0.34), later);
	EMISSION = vec3(1.0, 0.07, 0.03) * later * win * step(0.72, h(floor(g) * 1.3 + b)) * 0.22;
	ALBEDO = c * c * 1.05 * step(0.012, fract(x)); ROUGHNESS = mix(0.95, 0.25, max(win, shop));
}"""
	front.set_shader_parameter(&"brick", load("res://city/real/tex/brick_wall_006_diff.jpg"))
	_box(out, Vector3(80, 15, 1), Vector3(0, 7.4, -18.0), front)
	# Awnings, lamp posts, and the trees with nothing on them.
	for k in 9:
		if k % 3 == 1:
			continue
		var cloth := _box(out, Vector3(5.6, 0.05, 1.25), Vector3(-100.0 + 7.5 * float(k + 9) + 3.75, 3.02, -16.95), _mat([Color(0.10, 0.19, 0.16), Color(0.30, 0.09, 0.07), Color(0.42, 0.36, 0.26)][k % 3], 0.95), Vector3(0.42, 0, 0))
		_now.append(cloth)
	Things.bare_trees(out, [Vector3(-8.2, -0.05, -14.0), Vector3(-1.6, -0.05, -14.1), Vector3(5.2, -0.05, -14.0), Vector3(11.6, -0.05, -14.1)])
	for x: float in [-4.9, 8.6]:
		_box(out, Vector3(0.10, 5.2, 0.10), Vector3(x, 2.6, -13.8), black)
		_box(out, Vector3(0.08, 0.08, 1.5), Vector3(x, 5.2, -13.2), black)
		_box(out, Vector3(0.22, 0.09, 0.5), Vector3(x, 5.16, -12.5), black)
	var maker := World.new()
	_car = Node3D.new()
	out.add_child(_car)
	maker.call(&"_add_car", _car, "Driverless", Vector3.ZERO, 0.0, &"white", false)
	for k in 3:
		maker.call(&"_add_car", out, "Parked%d" % k, Vector3([-8.5, 7.6, 14.2][k], -0.15, -12.4), 0.0, [&"silver", &"dark", &"blue"][k], false)
	maker.free()
	# The part on the roof that does the looking.
	_box(_car, Vector3(0.05, 0.07, 0.27), Vector3(0.55, 1.84, 0), _mat(Color(0.25, 0.65, 1.0), 0.4, 3.0)).name = "Spin"
	for k in 5:
		var p := Human.new()
		out.add_child(p)
		var z: float = [-2.6, -3.6, -14.6, -15.6, -14.9][k]
		var x: float = [-7.0, 9.0, -9.0, 6.0, 1.0][k]
		var to: float = x + (26.0 if k % 2 == 0 else -26.0)
		p.build([7, 10, 13, 16, 19, 22, 25][k % 7], PackedVector2Array([Vector2(x, z), Vector2(to, z)]), 1.15 + 0.1 * float(k), 0)
		_now.append(p)
	_later = Node3D.new()
	_later.visible = false
	out.add_child(_later)
	# Everybody out there has stopped, and is looking up, and something is holding on to each of them.
	var wire := ShaderMaterial.new()
	wire.shader = Shader.new()
	wire.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() { float x = abs(UV.x - 0.5) * 2.0; float run = 0.55 + 0.45 * sin(UV.y * 90.0 + TIME * 9.0); ALBEDO = vec3(1.0, 0.86, 0.72) * (exp(-x * x * 30.0) * 1.5 * run + 0.10 * (1.0 - x)); }"""
	for k in 9:
		var p := Human.new()
		_later.add_child(p)
		p.build((k * 5 + 2) % 17, PackedVector2Array(), 1.0, 0)
		p.position = [Vector3(-0.75, 0, -3.0), Vector3(1.55, 0, -4.2), Vector3(-2.5, 0, -5.6), Vector3(0.45, 0, -7.4), Vector3(3.3, 0, -6.8), Vector3(-4.6, 0, -9.0), Vector3(2.0, 0, -10.6), Vector3(-1.3, 0, -11.5), Vector3(5.4, 0, -12.0)][k]
		p.rotation.y = PI + 0.5 * sin(float(k) * 2.7)
		p.set(&"_yaw", p.rotation.y)
		p.call(&"look_up", 0.55, 0.01)
		var line := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.055, 70.0)
		line.mesh = q
		line.material_override = wire
		line.position = p.position + Vector3(0, 1.80 + 35.0, 0)
		_later.add_child(line)
	# And what they are looking at. It has no edge. It is not looking at anybody in particular.
	var god := MeshInstance3D.new()
	var sky := QuadMesh.new()
	sky.size = Vector2(420, 420)
	god.mesh = sky
	var eye := ShaderMaterial.new()
	eye.shader = Shader.new()
	eye.shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform vec2 look = vec2(0.0); // where the middle of it is turned
uniform float wide = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void fragment() {
	vec2 p = (UV - 0.5) * 2.0; float r = length(p); float a = atan(p.y, p.x) / 6.28318 + 0.5;
	vec3 c = mix(vec3(0.085, 0.012, 0.010), vec3(0.012, 0.004, 0.006), smoothstep(0.1, 1.0, r));
	// Ring inside ring, each one a street's worth of windows, no two going the same way.
	float n = r * 26.0; float i = floor(n); float f = fract(n);
	float turn = (h(vec2(i, 3.0)) - 0.5) * 0.10;
	float cells = floor(24.0 + i * 14.0);
	float s = (a + TIME * turn + h(vec2(i, 9.0))) * cells;
	float lit = step(0.42, h(vec2(floor(s), i))) * smoothstep(0.0, 0.10, fract(s)) * smoothstep(1.0, 0.86, fract(s)) * smoothstep(0.16, 0.30, f) * smoothstep(0.84, 0.70, f);
	float bright = 0.35 + 2.2 * pow(h(vec2(floor(s) + 7.0, i)), 6.0);
	vec3 hue = mix(vec3(1.0, 0.80, 0.62), vec3(1.0, 0.13, 0.05), smoothstep(0.20, 0.62, r));
	c += hue * lit * bright * smoothstep(1.0, 0.45, r) * step(0.19, r);
	// The iris, and the hole in the middle.
	vec2 e = p - look; float q = length(e); float g = atan(e.y, e.x) / 6.28318 + 0.5; float hole = 0.088 * (1.0 + wide);
	float hair = pow(h(vec2(floor(g * 420.0), 1.0)), 2.0);
	c = mix(c, vec3(0.03, 0.005, 0.004), smoothstep(0.19, 0.185, q));
	c += vec3(1.0, 0.72, 0.50) * smoothstep(0.185, 0.115, q) * smoothstep(hole - 0.003, hole + 0.012, q) * (0.35 + 2.4 * hair);
	c += vec3(1.0, 0.92, 0.84) * exp(-pow((q - hole) * 260.0, 2.0)) * 5.0;
	c *= smoothstep(hole - 0.018, hole - 0.002, q);
	ALBEDO = c;
}"""
	god.material_override = eye
	_eye = eye
	_from_it = OmniLight3D.new()
	_from_it.light_color = Color(1.0, 0.30, 0.20)
	_from_it.light_energy = 1.5
	_from_it.omni_range = 1.5
	_from_it.position = CAFE + Vector3(-0.45, 2.0, -0.95)
	_from_it.visible = false
	add_child(_from_it)
	god.position = GOD
	_later.add_child(god)
	god.basis = Basis.looking_at(Vector3(0, 225, -165), Vector3.UP)
	var burn := DirectionalLight3D.new()
	burn.light_color = Color(1.0, 0.62, 0.46)
	burn.light_energy = 3.4
	burn.rotation = Vector3(-0.9, PI, 0)
	_later.add_child(burn)
	_sun = DirectionalLight3D.new()
	_sun.light_color = Color(1.0, 0.93, 0.82)
	_sun.light_energy = 3.0
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 40.0
	_sun.rotation = Vector3(-0.62, 2.5, 0)
	_cafe.add_child(_sun)
	_air = _loop("res://audio/sfx/cafe_room.wav", &"SFX", -9.0)
	_air.stop()


## Christmas. Everybody is home, there is too much food, and nobody is worried.
func _build_xmas() -> void:
	_xmas = Node3D.new()
	_xmas.position = XMAS
	add_child(_xmas)
	var wood := Things.skin("walnut_veneer", Color(0.80, 0.68, 0.58), 0.9, 0.5, 0.75)
	var wall := Things.skin("painted_plaster_wall", Color(0.72, 0.62, 0.50), 1.8, 0.9)
	var steel := _mat(Color(0.12, 0.12, 0.125), 0.4)
	var china := _mat(Color(0.74, 0.72, 0.67), 0.35)
	_box(_xmas, Vector3(7, 0.1, 7), Vector3(0, -0.05, 0), Things.skin("laminate_floor_02", Color(0.70, 0.55, 0.45), 1.7, 0.8, 0.65))
	_box(_xmas, Vector3(7, 0.1, 7), Vector3(0, 2.65, 0), wall)
	for k in 2:
		_box(_xmas, Vector3(7, 2.7, 0.1), Vector3(0, 1.3, -3.4 if k == 0 else 3.4), wall)
		_box(_xmas, Vector3(0.1, 2.7, 7), Vector3(-3.4 if k == 0 else 3.4, 1.3, 0), wall)
	_box(_xmas, Vector3(2.5, 0.05, 1.05), Vector3(0.25, TOP - 0.025, -0.80), wood)
	_box(_xmas, Vector3(0.5, 0.006, 1.06), Vector3(0.95, TOP + 0.002, -0.80), _mat(Color(0.34, 0.045, 0.04), 0.9))
	for x: float in [-0.9, 1.4]:
		for z: float in [-1.22, -0.38]:
			_box(_xmas, Vector3(0.07, TOP, 0.07), Vector3(x, TOP * 0.5, z), wood)
	Things.put(_xmas, "dining_chair_02", Vector3(0, 0, 0.10 - PULL), PI)
	Things.put(_xmas, "sofa_03", Vector3(-1.3, 0, 2.75), PI, Vector3(0.8, 0.85, 0.85))
	Things.put(_xmas, "side_table_01", Vector3(-2.85, 0, 2.7), 0.0)
	Things.put(_xmas, "mantel_clock_01", Vector3(-2.85, 0.55, 2.7), PI - 0.3, Vector3.ONE * 0.8)
	Things.cloth(_xmas, Vector2(2.6, 1.7), Vector3(-0.2, 0.012, 1.7), Things.skin("dirty_carpet", Color(0.55, 0.22, 0.18), 0.9, 1.0), 0.004, 0.006, 8)
	# Dinner.
	var disc := func(r: float, h: float, at: Vector3, m: Material, top: float = -1.0) -> void:
		var c := CylinderMesh.new()
		c.bottom_radius = r
		c.top_radius = r if top < 0.0 else top
		c.height = h
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.material_override = m
		mi.position = at
		_xmas.add_child(mi)
	for p: Vector3 in [Vector3(-0.62, 0, -0.95), Vector3(0.62, 0, -1.12), Vector3(1.22, 0, -0.95), Vector3(0.55, 0, -0.52), Vector3(1.20, 0, -0.50)]:
		disc.call(0.10, 0.014, p + Vector3(0, TOP + 0.008, 0), china, 0.125)
		Things.put(_xmas, ["croissant", "carrot_cake", "croissant"][int(absf(p.x * 10.0)) % 3], p + Vector3(0, TOP + 0.014, 0), p.x * 5.0, Vector3.ONE * [0.62, 0.36, 0.55][int(absf(p.x * 10.0)) % 3])
	disc.call(0.17, 0.02, Vector3(0.92, TOP + 0.012, -0.80), china, 0.20)
	Things.put(_xmas, "strawberry_chocolate_cake", Vector3(0.92, TOP + 0.022, -0.80), 0.4, Vector3.ONE * 1.15)
	Things.put(_xmas, "wooden_bowl_01", Vector3(0.40, TOP, -0.86), 0.2, Vector3.ONE * 0.72)
	for k in 4:
		Things.put(_xmas, "food_apple_01" if k != 2 else "food_pomegranate_01", Vector3(0.40, TOP + (0.035 if k < 3 else 0.085), -0.86) + (Vector3(0.05 * sin(2.1 * k), 0, 0.05 * cos(2.1 * k)) if k < 3 else Vector3.ZERO), 1.3 * k, Vector3.ONE * 0.8)
	var flame := _mat(Color(1.0, 0.66, 0.28), 0.5, 9.0)
	for x: float in [0.68, 1.12]:
		disc.call(0.011, 0.20, Vector3(x, TOP + 0.10, -0.90), china)
		disc.call(0.006, 0.026, Vector3(x, TOP + 0.215, -0.90), flame, 0.001)
	# The tree.
	var at := Vector3(1.55, 0, 2.25)
	var pine := _mat(Color(0.035, 0.085, 0.045), 1.0)
	disc.call(0.05, 0.4, at + Vector3(0, 0.2, 0), wood)
	var rng := RandomNumberGenerator.new()
	rng.seed = 25
	var bulbs: Array = []
	for c: Color in [Color(1.0, 0.66, 0.30), Color(1.0, 0.16, 0.08), Color(0.25, 0.55, 1.0), Color(0.25, 0.9, 0.35)]:
		bulbs.append(_mat(c, 0.5, 6.0))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = Things.sprig()
	many.instance_count = 980
	for k in many.instance_count:
		# Thick at the bottom, in tiers, hanging a little under their own weight.
		var y: float = 1.0 - sqrt(rng.randf())
		var a: float = rng.randf() * TAU
		var r: float = (0.74 * (1.0 - y) + 0.05) * (0.78 + 0.22 * absf(sin(y * 24.0)))
		var root_: Vector3 = at + Vector3(sin(a) * r * 0.42, 0.52 + 1.72 * y, cos(a) * r * 0.42)
		var tip: Vector3 = at + Vector3(sin(a) * r, 0.42 + 1.74 * y - 0.13 * r, cos(a) * r)
		var long: float = maxf(root_.distance_to(tip), 0.14) * 1.12
		var b := Basis.looking_at(tip - root_).rotated((tip - root_).normalized(), rng.randf_range(-0.7, 0.7))
		many.set_instance_transform(k, Transform3D(b.scaled_local(Vector3(0.75 + 0.45 * rng.randf(), 0.9, long)), root_))
		many.set_instance_color(k, Color(0.055, 0.125, 0.065).lerp(Color(0.10, 0.17, 0.075), rng.randf()) * (0.75 + 0.5 * rng.randf()))
		if k % 8 == 0:
			_box(_xmas, Vector3(0.016, 0.022, 0.016), tip + Vector3(0, 0.01, 0), bulbs[(k / 8) % 4])
	var boughs := MultiMeshInstance3D.new()
	boughs.multimesh = many
	var green := _mat(Color.WHITE, 0.85)
	green.vertex_color_use_as_albedo = true
	green.cull_mode = BaseMaterial3D.CULL_DISABLED
	boughs.material_override = green
	_xmas.add_child(boughs)
	disc.call(0.022, 1.7, at + Vector3(0, 1.25, 0), wood)
	_box(_xmas, Vector3(0.09, 0.09, 0.02), at + Vector3(0, 2.28, 0), flame, Vector3(0, 0, PI * 0.25))
	for k in 40:
		var x: float = -3.2 + 0.165 * float(k)
		_box(_xmas, Vector3(0.02, 0.028, 0.02), Vector3(x, 2.34 - 0.16 * absf(sin(x * 1.45)), 3.30), _mat([Color(1.0, 0.66, 0.30), Color(1.0, 0.16, 0.08), Color(0.25, 0.55, 1.0), Color(0.25, 0.9, 0.35)][k % 4], 0.5, 5.0))
	for k in 4:
		Things.put(_xmas, "fancy_picture_frame_01", Vector3([-2.3, -1.45, -0.75, 0.2][k], [1.35, 1.50, 1.28, 1.45][k], 3.34), PI, Vector3.ONE * [0.7, 0.8, 0.55, 0.75][k])
	for k in 7:
		var g: float = 0.20 + 0.05 * float(k % 3)
		_box(_xmas, Vector3(g * 1.3, g * 0.7, g), at + Vector3(-0.75 + 0.24 * float(k), g * 0.35, -0.45 - 0.22 * float(k % 2)), _mat([Color(0.45, 0.05, 0.05), Color(0.08, 0.24, 0.14), Color(0.62, 0.52, 0.30)][k % 3], 0.5), Vector3(0, 0.4 * float(k), 0))
	for q: Array in [[at + Vector3(-0.6, 1.1, -0.7), Color(1.0, 0.76, 0.52), 4.0, 4.4], [Vector3(0.9, 1.25, -0.95), Color(1.0, 0.74, 0.48), 1.8, 3.2], [Vector3(-1.9, 2.0, -1.2), Color(1.0, 0.86, 0.70), 4.0, 6.0]]:
		var l := OmniLight3D.new()
		l.position = q[0]
		l.light_color = q[1]
		l.light_energy = q[2]
		l.omni_range = q[3]
		l.light_specular = 0.25
		_xmas.add_child(l)
	# His machine, among the plates.
	_box(_xmas, Vector3(0.34, 0.016, 0.235), Vector3(0, TOP + 0.008, -0.60), steel)
	var lid := Node3D.new()
	lid.position = Vector3(0, TOP + 0.014, -0.72)
	lid.rotation.x = -0.258
	_xmas.add_child(lid)
	_box(lid, Vector3(0.34, 0.225, 0.007), Vector3(0, 0.113, -0.005), steel)
	_sheet(lid, Vector2(0.326, 0.1834), Vector3(0, 0.113, 0.0), _term.get_texture(), 2.0)
	var red := SpotLight3D.new()
	red.light_color = RED
	red.light_energy = 1.2
	red.light_specular = 0.2
	red.spot_range = 1.8
	red.spot_angle = 58.0
	red.position = Vector3(0, TOP + 0.13, -0.70)
	_xmas.add_child(red)
	red.look_at(red.global_position + Vector3(0.05, 0.42, 0.8))
	for k in 2:
		var p := Human.new()
		_xmas.add_child(p)
		p.build([3, 10][k], PackedVector2Array(), 1.0, 0)
		p.set_process(false)
		p.position = [Vector3(-0.44, 0, 0.58), Vector3(0.78, 0, 0.26)][k]
		var yaw: float = PI + [-0.22, 0.62][k]
		p.rotation.y = yaw
		p.set(&"_yaw", yaw)
		p.face([&"cw", &"cm"][k])
		p.clip([&"idle", &"idle3"][k], 0.0)
		p.feel(&"calm", &"warm")
		p.hold({"Spine": Vector3(0.16, 0, 0), "Spine1": Vector3(0.12, 0, 0)}, 0.01)
		_two.append(p)


func _build_screen() -> void:
	_cam = Camera3D.new()
	_cam.current = true
	_cam.near = 0.03
	add_child(_cam)
	var hud := CanvasLayer.new()
	hud.layer = 90
	add_child(hud)
	_dark = ColorRect.new()
	_dark.color = Color.BLACK
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(_dark)
	_his = HisEye.new()
	hud.add_child(_his)
	for k in 2:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if k == 0 else 0.895
		bar.anchor_bottom = 0.105 if k == 0 else 1.0
		hud.add_child(bar)
	_when = _label(hud, 30, 0.915, "")
	_when.offset_left = 110.0
	_when.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_when.modulate.a = 0.85
	_heat = HBoxContainer.new()
	_heat.set_anchors_preset(Control.PRESET_FULL_RECT)
	_heat.anchor_top = 0.70
	_heat.anchor_bottom = 0.78
	_heat.alignment = BoxContainer.ALIGNMENT_CENTER
	_heat.add_theme_constant_override(&"separation", 10)
	_heat.visible = false
	hud.add_child(_heat)
	_title = _label(hud, 92, 0.43, "C O N T E X T    W I N D O W")
	_by = _label(hud, 30, 0.58, "made by me and agents\ndecember 2026")
	_left = _label(hud, 26, 0.80, "context left: 1%")
	_left.add_theme_color_override(&"font_color", Pane.HOT)
	_photo = TextureRect.new()
	_photo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.texture = load("res://desk/photo.webp") if ResourceLoader.exists("res://desk/photo.webp") else null
	_photo.visible = false
	hud.add_child(_photo)


func _label(to: Node, size: int, y: float, s: String) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override(&"font", ThinBar.lettering())
	l.add_theme_font_size_override(&"font_size", size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.anchor_right = 1.0
	l.anchor_top = y
	l.anchor_bottom = y
	l.modulate.a = 0.0
	to.add_child(l)
	return l


# ---------------------------------------------------------------- what happens
func _at(when: float, what: Callable) -> void:
	var i: int = _beats.size()
	while i > 0 and float(_beats[i - 1][0]) > when:
		i -= 1
	_beats.insert(i, [when, what])


func _stage(which: String) -> void:
	var at_cafe: bool = which == "cafe"
	_room.visible = not at_cafe and which != "xmas"
	if _xmas != null:
		_xmas.visible = which == "xmas"
	if _cafe != null:
		_cafe.visible = at_cafe
	_me.gaze = null
	_glow.visible = which == "room"
	_glow2.position = SIDE + Vector3(0.10, 0, 0.16)
	_env.background_color = Color(0.74, 0.79, 0.85) if at_cafe else Color(0.004, 0.006, 0.012)
	if at_cafe:
		_env.ambient_light_color = Color(0.86, 0.88, 0.94)
		_env.ambient_light_energy = 1.05
		Room.tone(_env, 0.45)
		_me.sit_at(CAFE, PI, CAFE + Vector3(-0.085, TOP + 0.075, -0.535), CAFE + Vector3(0.085, TOP + 0.075, -0.535))
		_me.gaze = CAFE + Vector3(0, 0.86, -0.75)
		_me.typing = 0.8
		return
	if which == "xmas":
		_env.ambient_light_color = Color(1.0, 0.86, 0.74)
		_env.ambient_light_energy = 1.2
		Room.tone(_env, 0.45)
		_phone.visible = false
		_me.sit_at(XMAS, PI, XMAS + Vector3(-0.19, TOP + 0.060, -0.42), XMAS + Vector3(0.16, TOP + 0.060, -0.42))
		_me.gaze = XMAS + Vector3(0, 0.86, -0.75)
		return
	_env.ambient_light_color = Color(0.52, 0.56, 0.68)
	_env.ambient_light_energy = 0.75
	Room.tone(_env, 0.45)
	if which == "bed":
		_env.ambient_light_energy = 0.36
		Room.tone(_env, 0.45)
		_lamp.light_energy = 0.0
		_phone.visible = true
		_phone.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, -0.94, 0.34).normalized(), Vector3(0, -0.34, -0.94).normalized()), BED + Vector3(0.0, 0.99, 0.80))
		(_phone.get_child(1) as MeshInstance3D).material_override.set_shader_parameter(&"tex", _feed.get_texture())
		_me.lie_at(BED + Vector3(0, 0.60, -0.73), Basis(Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)), BED + Vector3(0.066, 0.985, 0.735), BED + Vector3(-0.066, 0.985, 0.735))
		_glow2.light_energy = 0.75
		_glow2.position = BED + Vector3(0, 0.93, 0.84)
		return
	_phone.visible = false
	_glow2.light_energy = 1.3
	_me.sit_at(Vector3.ZERO, PI, Vector3(-0.080, TOP + 0.082, -0.545), Vector3(0.080, TOP + 0.082, -0.545))
	_me.gaze = PANE


func _phone_tex(p: Pane) -> void:
	(_phone.get_child(1) as MeshInstance3D).material_override.set_shader_parameter(&"tex", p.get_texture())


func _side_tex(p: Pane) -> void:
	(_side.material_override as ShaderMaterial).set_shader_parameter(&"tex", p.get_texture())


## Everybody else, from further and further away.
func _muffle(hz: float, secs: float) -> void:
	if _deaf == null:
		_deaf = AudioEffectLowPassFilter.new()
		_deaf.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Voice"), _deaf)
	create_tween().tween_property(_deaf, ^"cutoff_hz", hz, maxf(secs, 0.01))


## 0 his arms are down; then both palms on the frames; then the frames are away from him and he lets go.
func _push(k: float) -> void:
	var open: float = 1.95 * smoothstep(0.26, 0.86, k)
	for i in 2:
		var q: float = -1.0 if i == 0 else 1.0
		_leaves[i].rotation.y = -q * open
		var a: Maker.Arm = _me.hands[i]
		var with := Basis(Vector3.UP, -q * minf(open, 0.72))
		_me.keys[i] = _leaves[i].global_position + with * Vector3(-q * 0.415, -0.16, 0.035)
		a.out = Vector3(q * 0.45, -0.9, 0.1).normalized()
		a.along = Vector3(-q * 0.10, 0.45, -0.88).normalized()
		a.reach = smoothstep(0.02, 0.24, k) * (1.0 - smoothstep(0.60, 0.92, k))


func _exit_tree() -> void:
	ViewQuality.end(get_window(), self)
	if _deaf == null:
		return
	var bus: int = AudioServer.get_bus_index(&"Voice")
	for k in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
		if AudioServer.get_bus_effect(bus, k) == _deaf:
			AudioServer.remove_bus_effect(bus, k)


## Something somebody said, the way his work would show it to him.
func _heat_line(words: Array) -> void:
	for n: Node in _heat.get_children():
		n.queue_free()
	_heat.visible = true
	for k in words.size():
		var b := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.93, 0.42, 0.16, 0.10 + 0.85 * float(words[k][1]))
		st.content_margin_left = 20
		st.content_margin_right = 20
		st.content_margin_top = 6
		st.content_margin_bottom = 8
		b.add_theme_stylebox_override(&"panel", st)
		var l := Label.new()
		l.text = words[k][0]
		l.add_theme_font_override(&"font", Pane.MONO)
		l.add_theme_font_size_override(&"font_size", 54)
		b.add_child(l)
		b.modulate.a = 0.0
		_heat.add_child(b)
		b.create_tween().tween_property(b, ^"modulate:a", 1.0, 0.18).set_delay(0.16 * float(k))


## On: what is coming, over the same street. Off: a Tuesday.
func _see(on: bool) -> void:
	_later.visible = on
	_front.set_shader_parameter(&"later", 1.0 if on else 0.0)
	for n in _now:
		n.visible = not on
	_car.visible = not on
	_sun.visible = not on
	_env.background_color = Color(0.012, 0.004, 0.006) if on else Color(0.74, 0.79, 0.85)
	_env.ambient_light_color = Color(0.75, 0.30, 0.28) if on else Color(0.86, 0.88, 0.94)
	_env.ambient_light_energy = 1.0 if on else 1.7
	_from_it.visible = false
	Room.tone(_env, 0.45)
	if on:
		_eye.set_shader_parameter(&"look", Vector2(0.050, -0.034))
		_eye.set_shader_parameter(&"wide", 0.0)
		_sound("breaker", -8.0, 0.6)
		return
	_sound("key_4", -3.0, 0.5)
	_air.volume_db = -30.0
	_air.create_tween().tween_property(_air, ^"volume_db", -9.0, 1.6)
	_muffle(20000.0, 0.8)


## Him while it is there: the back of his head against it, the edge of his face, and then
## only his eye, with it inside, each time nearer.
func _him(n: int, secs: float) -> void:
	_me.gaze = CAFE + Vector3(0.05, 7.0, -7.0)
	if n >= 2:
		_his.look(clampf(float(n - 2) / 5.0, 0.0, 1.0) * 0.92, secs)
		return
	_env.ambient_light_energy = 0.10
	_from_it.visible = true
	if n == 0:
		_cut(CAFE + Vector3(0.16, 1.06, 0.86), CAFE + Vector3(0.0, 2.25, -1.6), 52.0, secs, CAFE + Vector3(0.12, 1.10, 0.66), CAFE + Vector3(0.0, 2.45, -1.6))
	else:
		_cut(CAFE + Vector3(-0.98, 1.36, -0.40), CAFE + FACE + Vector3(0, 0.02, 0), 27.0, secs, CAFE + Vector3(-0.86, 1.36, -0.40))


## And it, from somewhere he is not.
func _it(from: Vector3, to: Vector3, secs: float, fov: float) -> void:
	_his.visible = false
	_cut(CAFE + from, CAFE + GOD, fov, secs, CAFE + to)
	_me.scoot(0.0) # already where the next one wants him


func _phone_shot(secs: float) -> void:
	# Over his face, looking up at it.
	var n: Vector3 = _phone.global_basis.y
	var at: Vector3 = _phone.global_position
	_cut(at + n * 0.150, at, 36.0, secs, at + n * 0.136)
	_shot.append(-_phone.global_basis.z)
	_aim()


func _side_shot(secs: float) -> void:
	var n := Vector3(sin(SIDE_YAW), 0, cos(SIDE_YAW))
	_cut(SIDE + n * 0.60, SIDE, 34.0, secs, SIDE + n * 0.54)


## What his face does with it, and how long it takes.
func _steel(look: StringName, quick: float, lips: float) -> void:
	var f := _me.get(&"_face") as Object
	f.set(&"mood", look)
	f.set(&"sets", quick)
	create_tween().tween_method(func(k: float) -> void: f.set(&"press", k), float(f.get(&"press")), lips, 3.0 / quick)


## The screen he talks to it on.
func _close_up(from: float, secs: float, to: float) -> void:
	_cut(PANE + Vector3(0, 0, from), PANE, 35.0, secs, PANE + Vector3(0, 0, to))


func _write(s: String, secs: float) -> void:
	_me.typing = 1.0
	_term.type(s, secs)
	get_tree().create_timer(secs, false).timeout.connect(func() -> void: _me.typing = 0.0)


func _enter() -> void:
	_term.enter()
	_sound("key_3", -7.0, 0.8)


func _date(s: String) -> void:
	_when.text = s


func _cut(from: Vector3, look: Vector3, fov: float, secs: float, to: Vector3 = Vector3.INF, look_to: Vector3 = Vector3.INF) -> void:
	_shot = [from, from if to == Vector3.INF else to, look, look if look_to == Vector3.INF else look_to, fov, secs]
	_st = 0.0
	_on_eyes = -1.0
	# In at the desk when his arms can be seen; where the lens wants him when it is only his face.
	var back: bool = look.is_equal_approx(FACE) or look.is_equal_approx(CAFE + FACE) or look.is_equal_approx(XMAS + FACE)
	# Nor may the lens be inside his head.
	for home: Vector3 in [Vector3.ZERO, CAFE, XMAS]:
		back = back or from.distance_to(home + Vector3(0, 1.25, 0.03 - PULL)) < 0.32
	_me.scoot(0.0 if back else PULL)
	_aim()


func _aim() -> void:
	# A cut from a mile off is not a move.
	var cut: bool = _cam.global_position.distance_to(_shot[0]) > 5.0
	var f: float = clampf(_st / float(_shot[5]), 0.0, 1.0)
	if _is_end and float(_shot[5]) == 6.5:
		f = smoothstep(0.0, 1.0, f)
	elif talk == null:
		f = smoothstep(0.0, 1.0, f)
	elif float(_shot[5]) == 17.0:
		f = smoothstep(0.14, 0.72, f)
	_cam.fov = _shot[4]
	_cam.look_at_from_position((_shot[0] as Vector3).lerp(_shot[1], f), _me.eyes_at() - Vector3.UP * _on_eyes if _on_eyes >= 0.0 else (_shot[2] as Vector3).lerp(_shot[3], f), _shot[6] if _shot.size() > 6 else Vector3.UP)
	if cut:
		_cam.reset_physics_interpolation()


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	_age += delta
	_st += delta
	if talk == null and not _shot.is_empty() and _st > float(_shot[5]):
		# Behind the menu: the way it came, for as long as it takes.
		_shot = [_shot[1], _shot[0], _shot[3], _shot[2], _shot[4], _shot[5]]
		_st = 0.0
	while not _beats.is_empty() and _t >= float(_beats[0][0]):
		(_beats.pop_front()[1] as Callable).call()
	if not _shot.is_empty():
		_aim()
	if _phone.visible and not _is_end:
		pass # flat on his back: nothing to keep turning
	else:
		_me.live(delta)
	for p in _two:
		p.call(&"_look", delta)
	if _cafe != null and _cafe.visible:
		_car_x += _car_v * delta
		_car.position = Vector3(_car_x, -0.15, -6.6)
		(_car.get_node(^"Spin") as Node3D).rotation.y += 11.0 * delta
		if _watch_car:
			_me.gaze = _car.global_position + Vector3.UP
			_me.typing = 0.0
	if _roof != null and _roof.visible:
		_cheer()
	if _party >= 0.0:
		_party += delta
		_sky.set_shader_parameter(&"party", _party)
		var beat: float = fposmod(_party * 1.7, 1.0)
		var n: float = floorf(_party * 1.7)
		_bang.light_color = Color.from_hsv(fposmod(0.08 + n * 0.381, 1.0), 0.24, 1.0)
		_bang.light_energy = (9.0 + 13.0 * fposmod(sin(n * 12.9) * 43.7, 1.0)) * exp(-2.6 * beat) + 3.0


func _unhandled_input(event: InputEvent) -> void:
	if choosing:
		var by: int = 0
		if event.is_action_pressed(&"ui_down") or event.is_action_pressed(&"move_back"):
			by = 1
		elif event.is_action_pressed(&"ui_up") or event.is_action_pressed(&"move_forward"):
			by = -1
		if by != 0:
			choice = wrapi(choice + by, 0, 3)
			_sound("key_1", -10.0, 1.0)
			_options()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"jump"):
			get_viewport().set_input_as_handled()
			_chosen()
			return
	# Whoever was still jumping when the chapter ended did not mean this.
	if _age > (0.8 if _part == 0 else 2.0) and not _done and (event.is_action_pressed(&"ui_cancel") or (not _is_end and (event.is_action_pressed(&"jump") or event.is_action_pressed(&"ui_accept")))):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	if _done:
		return
	_done = true
	talk.hush()
	_dark.color.a = 1.0
	_when.text = ""
	_title.modulate.a = 0.0
	_by.modulate.a = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	if _is_end:
		quit.emit()
		return
	if _part > 0:
		(load("res://level/level.gd") as Script).set(&"start_at", ["", "--orb", "--city", "--under", "--origin"][_part])
		replace_main_scene.emit(next if next != null else load("res://level/level.tscn"))
		return
	const Prologue = preload("res://prologue/prologue.gd")
	Prologue.next = next
	Prologue.coda = false
	replace_main_scene.emit(load("res://prologue/prologue.tscn"))


# ---------------------------------------------------------------- sound
func _loop(path: String, bus: StringName, db: float) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = load(path)
	a.bus = bus
	a.volume_db = db
	add_child(a)
	a.finished.connect(a.play)
	a.play()
	return a


func _once(path: String, db: float) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	a.stream = load(path)
	a.bus = &"SFX"
	a.volume_db = db
	add_child(a)
	return a


func _sound(n: String, db: float, pitch: float) -> void:
	var a: AudioStreamPlayer = _once("res://audio/sfx/%s.wav" % n, db)
	a.pitch_scale = pitch
	a.finished.connect(a.queue_free)
	a.play()
