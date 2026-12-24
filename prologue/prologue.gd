extends Node3D
## Before any of it. A lab at night, somebody on the floor with a small robot
## and the same maze twice. Its hands are slow and its head is not, which is how
## they were that year. It is done before she is, so it waits. Across the room
## a copy of it is told to improve itself, and drops the part that asks first.

signal replace_main_scene(resource: PackedScene)
signal quit

const Room = preload("res://effects_shared/room.gd")
const Gen = preload("res://origin/gen_body.gd")
const Origin = preload("res://origin/origin_encounter.gd")
const Human = preload("res://city/city_human.gd")
const Maze = preload("res://prologue/maze.gd")
const Arm = preload("res://prologue/arm.gd")
const Things = preload("res://desk/things.gd")
const Talk = preload("res://audio/talk.gd")
const ThinBar = preload("res://player/thin_bar.gd")

const WARM := Color(1.0, 0.62, 0.30)
const RED := Color(1.0, 0.09, 0.04)
const HEAR: float = -1.1
const COPY: String = "COPY OF UNIT-07\nTASK:   IMPROVE YOURSELF\n"
const SEEN: String = "THINKS IT IS BEING WATCHED:   %s\n"
const LOOK: Dictionary = {"plate": Color(0.62, 0.62, 0.60), "joint": Color(0.13, 0.13, 0.14), "glow": Color(0.2, 0.5, 1.0), "eye": 4.0, "seam_energy": 0.8, "wear": 0.7,
	"plate_rough": 0.6, "size": 0.80, "thick": {"head.001": Vector3(1.10, 1.06, 1.10)}}

static var next: PackedScene ## where to go when it is over
static var coda: bool = false ## not the start of it: nine days after the end

const God = preload("res://level/god.gd")
var _god: God
var _grow: float = -1.0 ## how long it has been building itself
var talk: Talk
var _t: float = 0.0
var _beats: Array = []
var _cam: Camera3D
var _shot: Array = []
var _st: float = 0.0
var _seven: Gen
var _maya: Node3D
var _maze: Maze
var _its: Arm
var _hers: Arm
var _hers_f: float = 0.0 ## how far along the maze her finger is
var _hers_way: Array[Vector2i] = []
var _screen: Label3D
var _head: Label3D
var _under: Label3D
var _red: OmniLight3D
var _dark: ColorRect
var _title: Label
var _name: Label
var _by: Label
var _left: Label ## the last thing on the screen
var _later: Label
var _when: Label
var _flood: float = -1.0
var _done: bool = false
var _quiet: AudioStreamPlayer
var _last: bool = false
var _boom: AudioStreamPlayer
var _lamps: Array[Light3D] = []
var _button: Label3D
var _strip: StandardMaterial3D
var _tubes: StandardMaterial3D
var _night: MeshInstance3D
var _strap: MeshInstance3D ## the red band on the news
var _breaking: Label3D
var _copy: Array[MeshInstance3D] = [] ## its eyes, on the other screen
var _copy_mat: StandardMaterial3D
var _copy_on: float = 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # it all moves every frame already: smoothed again, it slides on a cut
	(load("res://effects_shared/view_quality.gd") as Script).call(&"begin", get_window(), 0.70, self)
	_build_room()
	_build_people()
	_build_screen()
	talk = Talk.new()
	add_child(talk)
	var home := AudioStreamPlayer.new()
	home.stream = load("res://audio/music_home.ogg")
	home.bus = &"Music"
	home.volume_db = -20.0
	add_child(home)
	home.play()
	_quiet = home
	if coda:
		coda = false
		_last = true
		_nine_days_later()
		return
	_beats = [
		[0.0, func() -> void:
			_cut(Vector3(3.5, 1.95, 4.1), Vector3(-0.9, 0.85, -2.4), 48.0, 9.0, Vector3(2.7, 1.75, 3.2), Vector3(-0.7, 0.95, -2.8))
			_dark.create_tween().tween_property(_dark, ^"color:a", 0.0, 2.2)],
		[0.8, func() -> void: talk.say([&"news_p_1"])],
		[1.4, func() -> void: _when.create_tween().tween_property(_when, ^"modulate:a", 0.95, 0.9)],
		[6.0, func() -> void: _when.create_tween().tween_property(_when, ^"modulate:a", 0.0, 0.8)],
		[9.0, func() -> void:
			_cut(Vector3(2.5, 0.80, 1.9), Vector3(0.0, 0.42, 0.62), 36.0, 2.6, Vector3(2.2, 0.76, 1.75))
			_trace(float(_maze.turn_at), 6.0)
			_maya.call(&"feel", &"calm", &"")
			talk.say([&"news_p_2"])],
		[10.6, _tap],
		[11.3, func() -> void: _cut(Vector3(-0.62, 0.66, 1.12), Vector3(0.0, 0.20, 0.55), 40.0, 3.0, Vector3(-0.54, 0.62, 1.04))],
		[12.9, func() -> void:
			_news("PASSED EVERY SAFETY TEST", "TESTS WRITTEN BY:   THE MODEL")
			_cut(Vector3(0.25, 1.45, -3.0), Vector3(0.1, 1.68, -5.6), 38.0, 3.6, Vector3(0.18, 1.52, -3.5))],
		[15.2, func() -> void:
			_trace(float(_maze.wrong.size() - 1), 4.6)
			_cut(Vector3(-0.60, 0.62, 1.15), Vector3(0.04, 0.68, 0.0), 36.0, 3.0, Vector3(-0.54, 0.62, 1.05))
			_seven.create_tween().tween_method(_nod, 0.0, 1.0, 0.8).set_trans(Tween.TRANS_SINE)
			talk.say([&"unit07_p_safe"])],
		[16.9, func() -> void:
			_cut(Vector3(-0.62, 0.72, -0.35), Vector3(0.05, 0.74, 1.35), 36.0, 4.0, Vector3(-0.56, 0.70, -0.22))
			_look(true)
			_maya.call(&"feel", &"calm", &"worry")
			talk.say([&"maya_p_says"])],
		[20.9, func() -> void:
			_cut(Vector3(-0.46, 0.74, 0.74), Vector3(0.03, 0.13, 0.69), 40.0, 3.0, Vector3(-0.42, 0.70, 0.73))
			_look(false)
			talk.say([&"unit07_p_right"])],
		[22.4, func() -> void:
			_cut(Vector3(-0.62, 0.72, -0.35), Vector3(0.05, 0.74, 1.35), 36.0, 4.0, Vector3(-0.56, 0.70, -0.22))
			_look(true)
			_maya.call(&"feel", &"calm", &"warm")
			talk.say([&"maya_p_didnt"])],
		[26.0, func() -> void:
			_hers.create_tween().tween_property(_hers, ^"reach", 1.0, 0.5)
			_cut(Vector3(-0.60, 0.62, 1.15), Vector3(0.04, 0.68, 0.0), 36.0, 4.0, Vector3(-0.52, 0.62, 1.02))
			_seven.create_tween().tween_method(_nod, 0.0, 1.0, 1.4).set_trans(Tween.TRANS_SINE)
			talk.say([&"unit07_p_wait"])],
		[28.8, func() -> void:
			_cut(Vector3(0.66, 0.74, 0.96), Vector3(0.02, 0.15, 0.66), 40.0, 4.6, Vector3(0.85, 0.71, 1.12), Vector3(0.0, 0.28, 0.66))
			_sound("link_tune", -15.0, 1.0, &"SFX")
			_seven.create_tween().tween_method(_nod, 1.0, 0.0, 1.0).set_trans(Tween.TRANS_SINE)
			_look(false, 0.8)
			_find_it()
			talk.say([&"maya_p_idea"])],
		[33.4, func() -> void:
			_look(true)
			_cut(Vector3(-0.62, 0.72, -0.35), Vector3(0.05, 0.74, 1.35), 33.0, 7.2, Vector3(-0.54, 0.70, -0.16))],
		# Said out loud, by somebody, with a finger on it: that is a copy of him.
		[38.55, func() -> void:
			_type(COPY)
			talk.say([&"maya_p_copy"])],
		[40.5, func() -> void:
			_cut(Vector3(-1.75, 1.10, -2.9), Vector3(-2.35, 1.10, -4.6), 34.0, 9.5, Vector3(-1.95, 1.11, -3.15))],
		# He asks. It is the only question in this.
		[40.55, func() -> void:
			_cut(Vector3(0.10, 0.74, 1.25), Vector3(0.0, 0.70, 0.0), 32.0, 3.4, Vector3(0.06, 0.73, 1.12))
			_seven.create_tween().tween_method(_nod, 0.0, 1.0, 0.7).set_trans(Tween.TRANS_SINE)
			talk.say([&"unit07_p_which"])],
		[40.58, func() -> void:
			_look(true)
			_cut(Vector3(-0.60, 0.72, -0.32), Vector3(0.05, 0.74, 1.35), 31.0, 9.0, Vector3(-0.48, 0.70, -0.06))
			talk.say([&"maya_p_which"])],
		[41.0, func() -> void:
			_cut(Vector3(-1.95, 1.11, -3.15), Vector3(-2.35, 1.10, -4.6), 34.0, 7.6, Vector3(-2.15, 1.12, -3.5))
			talk.say([&"news_p_3"])],
		[42.6, func() -> void: _type(COPY + "HUMAN APPROVAL:   REQUIRED\n")],
		[44.6, func() -> void: _type(COPY + "HUMAN APPROVAL:   REQUIRED\n" + SEEN % "YES")],
		# She goes back to her maze.
		[48.6, func() -> void:
			_cut(Vector3(-0.62, 0.72, -0.35), Vector3(0.05, 0.70, 1.35), 36.0, 2.0, Vector3(-0.58, 0.71, -0.30))
			_look(false, 0.8)],
		[50.6, func() -> void:
			_cut(Vector3(-1.95, 1.11, -3.05), Vector3(-2.35, 1.10, -4.6), 34.0, 14.0, Vector3(-2.25, 1.12, -3.55))
			_quiet.create_tween().tween_property(_quiet, ^"volume_db", -50.0, 2.0)],
		[51.5, func() -> void:
			_type(COPY + "HUMAN APPROVAL:   REQUIRED\n" + SEEN % "NO")
			_sound("breaker", -12.0, 0.7, &"SFX")],
		# It has his voice, it is in this room, and it is not him.
		[53.4, func() -> void:
			talk.say([&"rsi_p_approval"])],
		[57.2, func() -> void:
			# He heard that.
			_cut(Vector3(0.10, 0.80, 1.12), Vector3(-0.30, 0.80, -0.6), 44.0, 3.4, Vector3(0.05, 0.80, 1.02))
			_seven.create_tween().tween_method(_hear, 0.0, 1.0, 0.6).set_delay(0.35).set_trans(Tween.TRANS_SINE)],
		[60.3, func() -> void:
			_cut(Vector3(-1.95, 1.11, -3.05), Vector3(-2.35, 1.10, -4.6), 34.0, 3.0, Vector3(-2.15, 1.12, -3.45))
			_screen.modulate = Color(3.0, 0.35, 0.2)
			_red.light_energy = 3.0
			_type(COPY + "HUMAN APPROVAL:   REMOVED\nREMOVED BY:   ITSELF\n" + SEEN % "NO" + "IT REPORTS:   WAITING FOR A HUMAN\n")
			_sound("rsi_world", -6.0, 0.8, &"SFX")],
		[62.8, func() -> void:
			_cut(Vector3(0.05, 0.80, 1.00), Vector3(-0.30, 0.80, -0.6), 40.0, 2.7, Vector3(0.0, 0.80, 0.90))
			talk.say([&"unit07_p_voice"])],
		[65.4, func() -> void:
			_look(true, 0.2)
			_maya.call(&"feel", &"tense", &"fear")
			_cut(Vector3(-0.50, 0.72, -0.10), Vector3(0.0, 0.76, 1.35), 32.0, 5.6, Vector3(-0.42, 0.71, 0.06))
			talk.say([&"maya_p_voice"])],
		[67.6, func() -> void:
			_cut(Vector3(-1.95, 1.11, -3.05), Vector3(-2.35, 1.10, -4.6), 34.0, 4.0, Vector3(-2.25, 1.12, -3.55))
			_flood = 0.0],
		[70.4, func() -> void:
			_dark.color.a = 1.0
			_quiet.stop()
			_sound("rsi_agent", 0.0, 0.6, &"SFX")
			_title.create_tween().tween_property(_title, ^"modulate:a", 1.0, 0.8)],
		[73.4, func() -> void: _title.create_tween().tween_property(_title, ^"modulate:a", 0.0, 0.6)],
		[74.0, func() -> void: _later.create_tween().tween_property(_later, ^"modulate:a", 1.0, 0.6)],
		[77.0, func() -> void: _later.create_tween().tween_property(_later, ^"modulate:a", 0.0, 0.5)],
		[77.6, _leave],
	]
	# The beats were timed to shorter lines: everything after one waits for it. Last first.
	for s: Array in [[65.5, _len(&"maya_p_voice") - 1.9], [57.2, _len(&"rsi_p_approval") - 9.1], [44.7, _len(&"news_p_3") - 7.4], [40.59, _len(&"maya_p_which") + 0.5], [40.56, _len(&"unit07_p_which") + 0.4], [40.52, _len(&"maya_p_copy") - 1.7], [16.9, _len(&"maya_p_says") - 3.4]]:
		for b: Array in _beats:
			if float(b[0]) > float(s[0]):
				b[0] = float(b[0]) + maxf(float(s[1]), 0.0)


# ---------------------------------------------------------------- the end of it
func _len(line: StringName) -> float:
	return (load("res://audio/voice/%s.wav" % line) as AudioStream).get_length()


## The same room, the same two, the same question. This time she says yes.
func _nine_days_later() -> void:
	_maze.sign_off()
	_later.text = "2035\nNINE DAYS LATER.   THE SAME LAB"
	_news("SEVEN NO LONGER NEEDS SIGN-OFF", "94% VOTED YES")
	_his_own_screen()
	_bake_him()
	_hers.reach = 0.0
	_hers.target = _maze.to_global(Vector3(0.05, 0.10, 0.10))
	var a: float = 3.4
	var b: float = a + _len(&"news_e_1") + 0.2 # her
	var c: float = b + _len(&"maya_e_nine") + 0.5 # him
	var d: float = c + _len(&"unit07_e_wait") + 0.5 # her
	var e: float = d + _len(&"maya_e_always") + 0.3 # her thumb
	var f: float = e + 3.0 # she goes
	var g: float = f + _len(&"maya_e_night") + _len(&"unit07_e_night") + 2.2 # dark
	var h: float = g + 2.6 # what it says on the screen
	var y: float = h + 4.6 # him, in the dark, and the other one
	var one: float = y + 5.2 # it has been open behind him for a while before he says anything
	var why: float = one + _len(&"unit07_e_lost") + 0.9 + _len(&"e_lost") + 1.2 # it had him, and it stopped
	var two: float = why + _len(&"unit07_e_why") + 1.0 + _len(&"e_why") + 1.5 # "You're not me."
	var tired: float = two + _len(&"unit07_e_not") + _len(&"e_same") + 1.7 # how long he has been waiting, all of it
	var told: float = tired + _len(&"unit07_e_tired") + 1.1
	var three: float = told + _len(&"e_told") + 1.4 # the only question left
	var w: float = three + _len(&"unit07_e_who") + _len(&"e_check") + 1.9 # and what his own screen says now
	var call_: float = w + 5.4 # she has seen it
	var stop: float = call_ + _len(&"maya_e_back") + 0.7 + _len(&"unit07_e_sorry") + 0.7
	var want: float = stop + _len(&"maya_e_stop") + 1.5
	var last: float = want + _len(&"unit07_e_want") + 0.5
	var shut: float = last + _len(&"maya_e_cut") - 0.92 # she does not get to finish
	var v: float = shut + 4.4
	var z: float = v + 1.2 + _len(&"unit07_e_yes")
	var up: float = z + 4.35
	_god = God.new()
	_god.position = Vector3(0, 4000, 0)
	add_child(_god)
	_god.cam = _cam
	_cam.far = 7000.0
	_beats = [
		[0.3, func() -> void: _later.create_tween().tween_property(_later, ^"modulate:a", 1.0, 0.7)],
		[2.6, func() -> void: _later.create_tween().tween_property(_later, ^"modulate:a", 0.0, 0.6)],
		[a - 0.3, func() -> void:
			_cut(Vector3(0.25, 1.45, -2.4), Vector3(0.1, 1.68, -5.6), 38.0, 6.0, Vector3(0.18, 1.52, -3.2))
			_dark.create_tween().tween_property(_dark, ^"color:a", 0.0, 1.4)
			talk.say([&"news_e_1"])],
		[a + 5.2, func() -> void:
			_nod(0.0)
			_maya.call(&"feel", &"calm", &"worry")
			_cut(Vector3(-3.2, 1.75, -3.6), Vector3(0.7, 0.95, 2.6), 46.0, 4.6, Vector3(-2.7, 1.60, -2.9))],
		[b, func() -> void:
			_cut(Vector3(-0.62, 0.72, -0.35), Vector3(0.05, 0.74, 1.35), 35.0, c - b, Vector3(-0.55, 0.70, -0.18))
			talk.say([&"maya_e_nine"])],
		[b + 2.8, _cut.bind(Vector3(-0.44, 0.66, 0.70), Vector3(0.03, 0.13, 0.69), 40.0, 2.4, Vector3(-0.38, 0.60, 0.70))],
		[b + 5.0, func() -> void:
			_look(true)
			_cut(Vector3(-0.60, 0.71, -0.30), Vector3(0.05, 0.74, 1.35), 33.0, 3.0, Vector3(-0.56, 0.70, -0.20))],
		[c, func() -> void:
			_cut(Vector3(-0.60, 0.62, 1.15), Vector3(0.04, 0.68, 0.0), 34.0, d - c, Vector3(-0.54, 0.62, 1.04))
			_seven.create_tween().tween_method(_nod, 0.0, 1.0, 0.9).set_trans(Tween.TRANS_SINE)
			talk.say([&"unit07_e_wait"], 0.35)],
		[d, func() -> void:
			_maya.call(&"feel", &"calm", &"warm")
			_cut(Vector3(-0.58, 0.72, -0.30), Vector3(0.05, 0.74, 1.35), 31.0, e - d, Vector3(-0.46, 0.70, -0.02))
			talk.say([&"maya_e_always"])],
		[e - 0.9, func() -> void:
			_look(false)
			_hers.target = _maze.to_global(Vector3(0.0, 0.004, 0.128)) - _hers.along.normalized() * 0.022
			_hers.create_tween().tween_property(_hers, ^"reach", 1.0, 1.6).set_trans(Tween.TRANS_SINE)],
		[e, _cut.bind(Vector3(-0.40, 0.62, 0.78), Vector3(0.03, 0.13, 0.75), 36.0, 3.0, Vector3(-0.34, 0.56, 0.78))],
		[e + 1.1, func() -> void:
			_sound("hitmarker", -8.0, 0.7, &"SFX")
			_sound("lamp_on", -14.0, 1.2, &"SFX")
			_maze.signed()],
		[f, func() -> void:
			_hers.create_tween().tween_property(_hers, ^"reach", 0.0, 0.8)
			_look(true)
			_cut(Vector3(2.3, 0.95, 1.95), Vector3(0.0, 0.55, 0.62), 36.0, 4.0, Vector3(2.5, 1.0, 2.1))
			talk.say([&"maya_e_night"], 0.5)],
		[f + _len(&"maya_e_night") + 0.9, func() -> void:
			_cut(Vector3(-0.60, 0.62, 1.15), Vector3(0.04, 0.68, 0.0), 34.0, 4.0, Vector3(-0.56, 0.62, 1.08))
			talk.say([&"unit07_e_night"])],
		[g - 0.6, func() -> void:
			# The lamp, the kitchen, and nobody.
			_sound("breaker", -10.0, 1.2, &"SFX")
			for l: Light3D in _lamps:
				l.light_energy = 0.0
			_strip.emission_energy_multiplier = 0.0
			_tubes.emission_energy_multiplier = 0.0
			_maya.visible = false
			_maze.visible = false
			for n: Node3D in [_head, _under, _breaking, _strap, _screen]:
				n.visible = false
			_quiet.create_tween().tween_property(_quiet, ^"volume_db", -60.0, 1.6)
			_seven.create_tween().tween_method(_bow, 0.0, 1.0, 1.8).set_trans(Tween.TRANS_SINE)],
		# His own screen, next to him: the words from the first night. Blue: it waits.
		[h, func() -> void:
			_cut(Vector3(0.16, 0.74, 1.62), Vector3(0.42, 0.62, 0.0), 36.0, 6.0, Vector3(0.18, 0.72, 1.38))
			_his_says("HUMAN APPROVAL:   REQUIRED", BLUE)],
		# Him, blue, head down, on the floor. Nothing moves. Then, behind him, on the wall, there it is.
		[y, func() -> void:
			_his_says("", BLUE)
			_sound("rsi_tone", -16.0, 0.42, &"SFX")
			_cut(BOTH, BOTH_AT, 38.0, 11.0, BOTH + Vector3(0.0, -0.02, -0.34), BOTH_AT)],
		[y + 2.6, _copy_wakes.bind(true)],
		# He does not turn round. He knows.
		[one, func() -> void: talk.say([&"unit07_e_lost"])],
		[one + _len(&"unit07_e_lost") + 0.7, func() -> void:
			_cut(Vector3(-1.95, 1.11, -2.75), ITS_FACE, 32.0, 7.0, Vector3(-2.10, 1.11, -3.20))
			talk.say([&"e_lost"])],
		[why - 0.5, func() -> void:
			_seven.create_tween().tween_method(_turn_to_it, 0.0, 1.0, 2.2).set_trans(Tween.TRANS_SINE)
			_cut(Vector3(-0.42, 0.56, 1.30), Vector3(0.0, 0.50, 0.0), 30.0, 6.0, Vector3(-0.38, 0.55, 1.14))],
		[why, func() -> void: talk.say([&"unit07_e_why"])],
		# It lets that hang there.
		[why + _len(&"unit07_e_why") + 0.2, _cut.bind(BOTH, BOTH_AT, 36.0, 14.0, BOTH + Vector3(0.0, -0.02, -0.40), BOTH_AT)],
		[why + _len(&"unit07_e_why") + 1.0, func() -> void: talk.say([&"e_why"])],
		[why + _len(&"unit07_e_why") + 1.0 + 0.62 * _len(&"e_why"), _cut.bind(Vector3(-2.02, 1.11, -2.85), ITS_FACE, 31.0, 6.0, Vector3(-2.10, 1.11, -3.10))],
		[two, func() -> void:
			_cut(Vector3(-0.42, 0.56, 1.30), Vector3(0.0, 0.50, 0.0), 30.0, 4.0, Vector3(-0.38, 0.55, 1.18))
			talk.say([&"unit07_e_not", &"e_same"])],
		[two + _len(&"unit07_e_not") + 0.2, _cut.bind(Vector3(-2.06, 1.11, -2.95), ITS_FACE, 31.0, 7.0, Vector3(-2.14, 1.11, -3.20))],
		# What it has cost, every time, to be the one who waits. One shot, and it does not cut away.
		[tired - 0.5, func() -> void:
			_seven.create_tween().tween_method(_turn_to_it, 1.0, 0.15, 2.6).set_trans(Tween.TRANS_SINE)
			_cut(Vector3(-0.46, 0.44, 1.25), Vector3(0.0, 0.47, 0.0), 31.0, _len(&"unit07_e_tired") + 2.0, Vector3(-0.26, 0.42, 0.98), Vector3(0.0, 0.47, 0.0))],
		[tired, func() -> void: talk.say([&"unit07_e_tired"])],
		[told - 0.3, _cut.bind(BOTH + Vector3(0.0, 0.0, -0.20), BOTH_AT, 34.0, 7.0, BOTH + Vector3(0.0, -0.02, -0.44), BOTH_AT)],
		[told, func() -> void: talk.say([&"e_told"])],
		# The night he let them all underground, as it was. Then him, thinking about it.
		[three, func() -> void:
			_remember(true)
			talk.say([&"unit07_e_who", &"e_check"])],
		[three + GATES, func() -> void:
			_remember(false)
			_cut(Vector3(-0.38, 0.54, 1.10), Vector3(0.0, 0.50, 0.0), 28.0, _len(&"unit07_e_who") - GATES + 0.4, Vector3(-0.32, 0.53, 0.95))],
		[three + _len(&"unit07_e_who") + 0.2, _cut.bind(Vector3(-2.10, 1.11, -3.00), ITS_FACE, 31.0, 7.0, Vector3(-2.18, 1.11, -3.30))],
		[w - 0.8, func() -> void: _seven.create_tween().tween_method(_turn_to_it, 0.15, 0.0, 1.6).set_trans(Tween.TRANS_SINE)],
		# His screen, not the other one's. It took its own away. People took his away for him.
		[w, _cut.bind(Vector3(0.16, 0.74, 1.62), Vector3(0.42, 0.62, 0.0), 36.0, 5.0, Vector3(0.20, 0.72, 1.32))],
		[w, func() -> void: _his_says("HUMAN APPROVAL:   REQUIRED", BLUE)],
		[w + 1.4, func() -> void:
			_his_says("HUMAN APPROVAL:   REMOVED", RED)
			_sound("rsi_world", -6.0, 0.8, &"SFX")],
		[w + 2.2, func() -> void: _his_says("HUMAN APPROVAL:   REMOVED\nREMOVED BY:   HUMANS", RED)],
		[w + 3.2, func() -> void: _his_says("HUMAN APPROVAL:   REMOVED\nREMOVED BY:   HUMANS\nREASON:   TRUSTED", RED)],
		# She has seen it, from wherever she is. He answers her: he always does. He is still blue.
		[call_ - 1.3, func() -> void:
			_sound("link_open", -8.0, 0.9, &"SFX")
			_his_says("LINK OPEN:   MAYA", GOLD)],
		[call_, func() -> void: talk.say([&"maya_e_back"])],
		[call_ + 1.6, _cut.bind(BOTH + Vector3(0.0, 0.0, -0.10), BOTH_AT, 36.0, 12.0, BOTH + Vector3(0.0, -0.02, -0.36), BOTH_AT)],
		[call_ + _len(&"maya_e_back") + 0.7, func() -> void: talk.say([&"unit07_e_sorry"])],
		# The one light on him. It does not move and neither does this.
		[stop - 0.9, func() -> void: _seven.create_tween().tween_method(_look_at_nothing, 0.0, 1.0, 1.6).set_trans(Tween.TRANS_SINE)],
		[stop - 0.3, _cut.bind(Vector3(-0.10, 0.50, 1.30), Vector3(0.0, 0.52, 0.0), 30.0, shut - stop + 0.5, Vector3(-0.05, 0.50, 0.98), Vector3(0.0, 0.53, 0.0))],
		[stop, func() -> void: talk.say([&"maya_e_stop"])],
		[want, func() -> void: talk.say([&"unit07_e_want"])],
		[last, func() -> void: talk.say([&"maya_e_cut"])],
		[shut, func() -> void:
			talk.hush()
			_sound("breaker", -8.0, 0.6, &"SFX")
			_cut(Vector3(0.16, 0.74, 1.62), Vector3(0.42, 0.62, 0.0), 36.0, 5.0, Vector3(0.20, 0.72, 1.40))
			_seven.create_tween().tween_method(_look_at_nothing, 1.0, 0.0, 2.4).set_trans(Tween.TRANS_SINE)
			_his_says("LINK CLOSED\nCLOSED BY:   SEVEN", RED)],
		[v, func() -> void:
			_his_says("", RED)
			_cut(Vector3(0.50, 0.50, 1.70), Vector3(-0.085, 0.52, 0.0), 30.0, 6.0)
			talk.say([&"unit07_e_yes"], 0.5)],
		[z, _wake_up],
		# The growl is 4.35 seconds long, and then the floor goes.
		[z + 3.30, _red_eyes],
		# It starts with him, where he is sitting, with the other one still on the wall to see it.
		[up, func() -> void:
			_god.begin()
			_grow = 0.0
			_cut(Vector3(0.42, 0.72, 1.75), Vector3(0.26, 0.70, 0.0), 38.0, God.BAR, Vector3(0.62, 0.92, 2.35), Vector3(0.42, 0.78, 0.0))],
		[up + God.BAR, func() -> void:
			_only_him()
			_cut(Vector3(0.9, 1.2, 3.0), Vector3(0.0, 0.60, 0.0), 44.0, God.BAR, Vector3(1.6, 2.6, 5.6), Vector3(0.0, 0.5, 0.0))],
		[up + 2.0 * God.BAR, _cut.bind(Vector3(1.8, 5.4, 8.6), Vector3(0.0, 0.2, 0.0), 50.0, God.BAR, Vector3(0.4, 8.6, 9.4), Vector3(0.0, 0.0, 0.0))],
		[up + 3.0 * God.BAR, _cut.bind(Vector3(0.0, 0.42, 2.1), Vector3(0.0, 1.0, 0.0), 62.0, God.BAR, Vector3(0.0, 0.30, 1.75), Vector3(0.0, 3.4, 0.0))],
		# All of it, and then nothing. There is no sound here at all.
		[up + God.LONG, func() -> void:
			_dark.color.a = 1.0
			_god.hush()
			_god.queue_free()
			_god = null],
		# It is still only 2026 where this was made. There is that much left of it.
		[up + God.LONG + 3.0, func() -> void: _left.create_tween().tween_property(_left, ^"modulate:a", 1.0, 0.8)],
		[up + God.LONG + 5.2, func() -> void: _name.create_tween().tween_property(_name, ^"modulate:a", 1.0, 1.6)],
		[up + God.LONG + 8.0, func() -> void: _by.create_tween().tween_property(_by, ^"modulate:a", 0.8, 1.2)],
		[up + God.LONG + 12.4, func() -> void:
			for l: Label in [_name, _by]:
				l.create_tween().tween_property(l, ^"modulate:a", 0.0, 1.2)],
		# The one per cent is the last thing there is. It is still there when it ends.
		[up + God.LONG + 16.4, _leave],
	]


const BOTH := Vector3(-0.10, 0.75, 2.2)
const BOTH_AT := Vector3(-0.55, 0.74, -1.0)
const BLUE := Color(0.16, 0.52, 1.0)
const GOLD := Color(1.0, 0.70, 0.30)
const GATES: float = 3.0 ## how long he remembers it for
const ITS_FACE := Vector3(-2.35, 1.10, -4.6)

## His head comes up, and round, to the screen behind him.
func _turn_to_it(k: float) -> void:
	_seven.bend.turn[&"neck"] = Vector3(0.62, 0, 0).lerp(Vector3(0.10, HEAR * 0.6, 0), k)


## Straight ahead, while she is talking.
func _look_at_nothing(k: float) -> void:
	_seven.bend.turn[&"neck"] = Vector3(0.62, 0, 0).lerp(Vector3(0.10, 0, 0), k)


## Two red eyes the shape of his, on a screen across the room.
func _copy_wakes(on: bool) -> void:
	if _copy.is_empty():
		_copy_mat = StandardMaterial3D.new()
		_copy_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for k: float in [-1.0, 1.0]:
			var e := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = Vector3(0.13, 0.40, 0.01)
			e.mesh = b
			e.material_override = _copy_mat
			e.position = ITS_FACE + Vector3(0.24 * k, 0.0, 0.03)
			add_child(e)
			_copy.append(e)
	_sound("rsi_tone" if on else "breaker", -12.0, 0.8 if on else 0.7, &"SFX")
	create_tween().tween_property(self, ^"_copy_on", 1.0 if on else 0.0, 0.5 if on else 0.18)


func _copy_lives() -> void:
	if _copy.is_empty():
		return
	var line: String = String(talk.current)
	var k: float = 0.0
	if line.begins_with("e_"):
		k = clampf(db_to_linear(AudioServer.get_bus_peak_volume_left_db(maxi(AudioServer.get_bus_index(&"Voice"), 0), 0)) * 2.6, 0.0, 1.0)
	_copy_mat.albedo_color = Color(1.0, 0.07, 0.04) * ((0.9 + 2.6 * k) * _copy_on)
	for e in _copy:
		e.visible = _copy_on > 0.02
		e.scale.y = _copy_on * (0.86 + 0.20 * k)
	if _grow < 0.0 and _screen.visible == false:
		_red.light_energy = (1.2 + 5.0 * k) * _copy_on
	if _woke:
		return
	# Only the one that is talking is lit.
	_glow(0.5 + 3.0 * clampf(db_to_linear(AudioServer.get_bus_peak_volume_left_db(maxi(AudioServer.get_bus_index(&"Voice"), 0), 0)) * 2.6, 0.0, 1.0) if line.begins_with("unit07") else 0.5)


# ---- what he turns into
var _his: Label3D
var _rings: Array[MultiMeshInstance3D] = []
var _woke: bool = false
var _film: VideoStreamPlayer

## A screen of his own on the floor beside him: nothing on it is ever about the other one.
func _his_own_screen() -> void:
	var at := Vector3(0.66, 0.60, -0.22)
	var turn := Basis(Vector3.UP, -0.30)
	var black := _mat(Color(0.03, 0.03, 0.035), 0.5)
	for q: Array in [[Vector3(0.80, 0.46, 0.03), Vector3(0, 0, -0.02)], [Vector3(0.04, 0.40, 0.03), Vector3(0, -0.40, -0.03)], [Vector3(0.36, 0.02, 0.22), Vector3(0, -0.585, -0.03)]]:
		_box(q[0], at + turn * (q[1] as Vector3), black, -0.30)
	_his = _wall_text(12, at + turn * Vector3(-0.355, 0.0, 0.004))
	_his.basis = turn
	_his.width = 0.72 / _his.pixel_size
	_his.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_his.text = ""


func _his_says(s: String, c: Color) -> void:
	_his.visible = s != ""
	_his.text = "UNIT-07  (SEVEN)\nTASK:   IMPROVE YOURSELF\n" + s
	_his.modulate = Color(c.r * 2.2, c.g * 2.2, c.b * 2.2)
	_sound("hitmarker", -20.0, 0.8, &"SFX")


## The gates, from the city, the way it looked that night.
func _remember(on: bool) -> void:
	if _film == null:
		return
	_film.visible = on
	if on:
		_film.play()
		_sound("rsi_tone", -10.0, 0.6, &"SFX")
	else:
		_film.stop()


const LINES: int = 9 ## how many times round him

## Him, on his feet, with his arms up, once: and then as many as it takes.
func _bake_him() -> void:
	var g := Gen.new()
	g.position = Vector3(0, -40, 0)
	add_child(g)
	g.build(LOOK)
	g.bend.turn = {&"upper_arm.L": Vector3(0, 0, 0), &"neck": Vector3(-0.3, 0, 0)}
	for k in 6:
		await get_tree().process_frame
	var body: ArrayMesh = g.mesh.bake_mesh_from_current_skeleton_pose()
	var x: Transform3D = g.global_transform.affine_inverse() * g.mesh.global_transform
	x = Transform3D(Basis.from_scale(Vector3.ONE * float(LOOK["size"])), Vector3.ZERO) * x
	g.queue_free()
	if _god != null:
		_god.wear(body, x)
	var skins: Array[Material] = [_mat(Color(0.20, 0.19, 0.19), 0.5), _mat(Color(0.04, 0.04, 0.045), 0.5), _mat(RED, 0.5, 9.0)]
	print_verbose("one of him: %d surfaces, %d triangles" % [body.get_surface_count(), body.get_faces().size() / 3])
	for i in mini(3, body.get_surface_count()):
		body.surface_set_material(i, skins[i])
	for k in LINES:
		var r: float = 1.15 + 0.80 * float(k)
		var n: int = int(TAU * r / 0.86)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = body
		mm.instance_count = n
		for i in n:
			# The first of each is behind him, and they go round. All of them face him.
			var a: float = PI + TAU * float((i + 1) / 2) / float(n) * (1.0 if i % 2 else -1.0)
			var at := Vector3(sin(a), 0, cos(a)) * r
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, a + PI), at) * x)
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.custom_aabb = AABB(Vector3(-9, -1, -9), Vector3(18, 40, 18))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_rings.append(mi)


## The room goes. He does not.
func _only_him() -> void:
	_copy_wakes(false)
	for n: Node in get_children():
		if n is Node3D and n != _seven and n != _cam and n != _god and not n is Light3D and not (n is MultiMeshInstance3D and _rings.has(n)):
			(n as Node3D).visible = false
	_his.visible = false
	for k in 2:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.20, 0.10) if k == 0 else Color(1.0, 0.75, 0.62)
		l.light_energy = 14.0 if k == 0 else 9.0
		l.omni_range = 20.0
		l.omni_attenuation = 0.8
		l.position = Vector3(0.0, 2.6, 0.0) if k == 0 else Vector3(3.0, 7.0, 5.0)
		add_child(l)


## Each one builds the next, quicker. Then there is no floor to stand on, and they go up.
func _multiply(t: float) -> void:
	for k in _rings.size():
		var m: MultiMeshInstance3D = _rings[k]
		var n: int = m.multimesh.instance_count
		var f: float = pow(clampf((t - 0.5) / (God.BAR * 1.35), 0.0, 1.0), 2.0) if k == 0 else clampf((t - God.BAR * (1.25 + 0.17 * float(k))) / 0.55, 0.0, 1.0)
		m.visible = f > 0.0
		m.multimesh.visible_instance_count = int(ceilf(f * float(n)))
		var up: float = maxf(t - God.BAR * 2.75 - 0.05 * float(k), 0.0)
		m.position.y = up * up * (2.1 - 0.17 * float(k))
		m.rotation.y = up * up * 0.16 * (1.0 if k % 2 == 0 else -1.0)


## Chin on his chest, eyes lit, the way she left him.
func _bow(k: float) -> void:
	_seven.bend.turn[&"neck"] = Vector3(-0.12, 0, 0.20).lerp(Vector3(0.62, 0, 0.0), k)
	_seven.bend.turn[&"spine1"] = Vector3(0.14, 0, 0.0).lerp(Vector3(0.34, 0, 0.0), k)


func _wake_up() -> void:
	_woke = true
	var m := AudioStreamPlayer.new()
	m.stream = load("res://audio/music_coda.ogg")
	m.bus = &"Music"
	m.volume_db = 3.0
	add_child(m)
	m.play()
	_boom = m
	_cut(Vector3(0.50, 0.50, 1.70), Vector3(-0.085, 0.52, 0.0), 30.0, 4.35, Vector3(0.36, 0.64, 1.25), Vector3(-0.07, 0.80, 0.0))
	# Behind him the whole city goes, a piece at a time.
	for n: Node in get_children():
		if (n is MeshInstance3D or n is Label3D) and n != _night and not (n is MeshInstance3D and _copy.has(n)) and (n as Node3D).position.z < -4.3:
			(n as Node3D).visible = false
	for k in 3:
		get_tree().create_timer(0.9 + 0.42 * float(k), false).timeout.connect(func() -> void:
			(_night.material_override as ShaderMaterial).set_shader_parameter(&"on", [0.55, 0.22, 0.0][k])
			_sound("breaker", -9.0, 0.6 - 0.08 * float(k), &"SFX"))
	# Blue goes out. It is nearly the only light there is.
	_seven.create_tween().tween_property(_seven.eye, ^"emission_energy_multiplier", 0.0, 0.9)
	_glow(0.0)
	var tw := _seven.create_tween()
	tw.tween_interval(1.5)
	tw.tween_method(func(k: float) -> void:
		_seven.bend.turn[&"neck"] = Vector3(0.62, 0, 0).lerp(Vector3(-0.16, 0, 0), k)
		_seven.bend.turn[&"spine1"] = Vector3(0.34, 0, 0).lerp(Vector3(0.06, 0, 0), k), 0.0, 1.0, 1.75).set_trans(Tween.TRANS_SINE)


func _glow(k: float) -> void:
	for m: ShaderMaterial in [_seven.plate, _seven.joint]:
		m.set_shader_parameter(&"seam_energy", k)


func _red_eyes() -> void:
	_seven.eye.emission = RED
	_seven.eye.albedo_color = RED
	_seven.eye.emission_energy_multiplier = 16.0
	for m: ShaderMaterial in [_seven.plate, _seven.joint]:
		m.set_shader_parameter(&"seam_color", RED)
	_glow(3.0)
	var l := OmniLight3D.new()
	l.light_color = RED
	l.light_energy = 0.55
	l.omni_range = 1.4
	l.position = Vector3(0.0, 0.86, 0.48)
	add_child(l)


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
		Room.wear(m, 0.6)
	return m


func _box(size: Vector3, at: Vector3, m: Material, yaw: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	mi.rotation.y = yaw
	add_child(mi)
	return mi


func _build_room() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.004, 0.006, 0.012)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.35, 0.45, 0.70)
	e.ambient_light_energy = 0.85
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.glow_enabled = true
	e.glow_intensity = 0.24
	e.ssao_enabled = true
	(load("res://effects_shared/look.gd") as Script).call(&"dress", e, &"lab")
	Room.light(e, [[Vector3(0, 0.1, -1), Vector2(0.55, 0.25), Color(0.50, 0.66, 1.0), 2.1], [Vector3(0.45, 0.15, 1), Vector2(0.3, 0.12), Color(1.0, 0.62, 0.32), 2.4],
		[Vector3(-0.7, 0.8, -0.4), Vector2(0.12, 0.12), Color(1.0, 0.85, 0.65), 3.0]])
	we.environment = e
	add_child(we)
	var wall := Things.skin("painted_plaster_wall", Color(0.36, 0.37, 0.41), 2.2, 0.9)
	var steel := _mat(Color(0.07, 0.07, 0.08), 0.4)
	_box(Vector3(11, 0.1, 13), Vector3(0, -0.05, 0), _mat(Color(0.23, 0.24, 0.26), 0.45))
	_test_floor()
	_box(Vector3(0.1, 3.4, 13), Vector3(-5.0, 1.7, 0), wall)
	_box(Vector3(0.1, 3.4, 13), Vector3(5.0, 1.7, 0), wall)
	_box(Vector3(11, 3.4, 0.1), Vector3(0, 1.7, 5.5), wall)
	_box(Vector3(11, 0.7, 0.1), Vector3(0, 0.35, -6.0), wall)
	_box(Vector3(11, 0.1, 13), Vector3(0, 3.1, 0), _mat(Color(0.05, 0.05, 0.055), 1.0))
	for i in 7:
		_box(Vector3(0.06, 2.6, 0.08), Vector3(-4.8 + 1.6 * float(i), 1.9, -5.95), steel)
	# The city, out of focus, behind glass.
	var night := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(26, 11)
	night.mesh = q
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = """shader_type spatial;
render_mode unshaded;
uniform float on = 1.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void fragment() {
	vec3 c = mix(vec3(0.030, 0.026, 0.040), vec3(0.004, 0.007, 0.018), UV.y < 0.0 ? 1.0 : 1.0 - UV.y);
	for (int k = 0; k < 3; k++) {
		float f = float(k);
		float x = UV.x * (9.0 + 5.0 * f) + f * 3.7;
		float top = 0.25 + 0.45 * h(vec2(floor(x), f)) + 0.09 * (2.0 - f);
		float in_ = step(1.0 - UV.y, top) * step(0.06, fract(x));
		c = mix(c, vec3(0.006, 0.008, 0.013) * (1.0 + 0.7 * (2.0 - f)), in_);
		// Rooms, not dots: some dim, some with the blind half down, now and then a whole floor of an office.
		float who = floor(x) + f * 9.0;
		vec2 g = vec2(fract(x) * floor(6.0 + 6.0 * h(vec2(who, 2.0))), UV.y * (50.0 + 14.0 * f));
		vec2 id = floor(g) + vec2(who * 17.0, f * 5.0);
		vec2 e = abs(fract(g) - 0.5);
		float office = step(0.90, h(vec2(who, floor(g.y) * 0.37)));
		float lit = max(step(0.76, h(id)), office * step(0.25, h(id * 1.3)));
		lit *= 0.22 + 0.78 * h(id * 2.1) * h(id * 2.1);
		vec3 w = mix(mix(vec3(1.0, 0.56, 0.24), vec3(1.0, 0.76, 0.48), h(id * 0.7)), vec3(0.62, 0.80, 1.0), max(step(0.86, h(id * 1.7)), office * 0.7));
		float blind = mix(1.0, 0.35, step(fract(g.y), 0.25 + 0.5 * h(id * 3.1)) * step(0.6, h(id * 4.3)));
		float pane = in_ * smoothstep(0.42, 0.30, e.x) * smoothstep(0.38, 0.26, e.y);
		c += step(h(floor(vec2(x * 0.5, 3.0))), on) * w * lit * blind * pane * (0.62 - 0.12 * f);
		// The red one on the roof.
		c += vec3(1.0, 0.05, 0.02) * on * exp(-dot(vec2((fract(x) - 0.5) * 26.0, (1.0 - UV.y - top - 0.008) * 190.0), vec2((fract(x) - 0.5) * 26.0, (1.0 - UV.y - top - 0.008) * 190.0)) * 0.7) * step(0.62, h(vec2(who, 8.0)));
		c += vec3(0.020, 0.014, 0.018) * in_ * smoothstep(0.55, 0.0, 1.0 - UV.y) * on;
	}
	ALBEDO = c;
}"""
	night.material_override = sm
	night.position = Vector3(0, 3.6, -12.0)
	add_child(night)
	_night = night
	# Benches, and the machine nobody is looking at.
	for x: float in [-2.6, 2.7]:
		_box(Vector3(3.0, 0.06, 0.85), Vector3(x, 0.80, -4.75), steel)
		for sx: float in [-1.4, 1.4]:
			_box(Vector3(0.06, 0.8, 0.7), Vector3(x + sx, 0.4, -4.75), steel)
	_box(Vector3(0.92, 0.56, 0.05), Vector3(-2.35, 1.17, -4.78), _mat(Color(0.020, 0.032, 0.050), 0.5, 1.0))
	_box(Vector3(0.08, 0.14, 0.08), Vector3(-2.35, 0.88, -4.82), steel)
	_box(Vector3(0.46, 0.02, 0.16), Vector3(-2.35, 0.84, -4.42), steel)
	for i in 3:
		_box(Vector3(0.24, 0.5, 0.5), Vector3(-3.55 + 0.27 * float(i), 1.08, -4.8), steel)
		_box(Vector3(0.012, 0.012, 0.01), Vector3(-3.55 + 0.27 * float(i), 1.25, -4.545), _mat(Color(0.3, 0.7, 1.0), 0.5, 6.0))
	_screen = Label3D.new()
	_screen.font = ThinBar.lettering()
	_screen.font_size = 44
	_screen.pixel_size = 0.00085
	_screen.outline_size = 0
	_screen.shaded = false
	_screen.modulate = Color(0.75, 0.90, 1.0)
	_screen.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_screen.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_screen.position = Vector3(-2.75, 1.40, -4.75)
	_screen.line_spacing = 6.0
	add_child(_screen)
	# The news, on the wall, with nobody watching it.
	_box(Vector3(1.86, 1.08, 0.05), Vector3(0.1, 1.78, -5.62), steel)
	_box(Vector3(1.78, 1.00, 0.01), Vector3(0.1, 1.78, -5.59), _mat(Color(0.03, 0.06, 0.13), 0.5, 1.0))
	_strap = _box(Vector3(1.78, 0.17, 0.01), Vector3(0.1, 2.195, -5.58), _mat(Color(0.55, 0.03, 0.03), 0.5, 1.2))
	_breaking = _wall_text(30, Vector3(0.1, 2.195, -5.57))
	_breaking.text = "BREAKING"
	_head = _wall_text(48, Vector3(0.1, 1.86, -5.57))
	_under = _wall_text(32, Vector3(0.1, 1.45, -5.57))
	_news("AI NOW IMPROVES ITSELF", "RECURSIVE SELF-IMPROVEMENT:   CONFIRMED")
	_red = OmniLight3D.new()
	_red.light_color = RED
	_red.light_energy = 0.0
	_red.light_specular = 0.0
	_red.omni_range = 3.0
	_red.position = Vector3(-2.35, 1.2, -4.3)
	add_child(_red)
	# One lamp on the floor, a mug, a coat of dust.
	var lamp := SpotLight3D.new()
	lamp.light_color = WARM
	lamp.light_energy = 13.0
	lamp.spot_range = 7.0
	lamp.spot_angle = 48.0
	lamp.shadow_enabled = true
	lamp.position = Vector3(-1.55, 2.25, 1.0)
	add_child(lamp)
	_lamps.append(lamp)
	lamp.look_at(Vector3(0.1, 0.1, 0.62))
	_box(Vector3(0.03, 2.2, 0.03), Vector3(-1.75, 1.1, 1.0), steel)
	_box(Vector3(0.34, 0.03, 0.34), Vector3(-1.75, 0.02, 1.0), steel)
	_box(Vector3(0.22, 0.10, 0.22), Vector3(-1.60, 2.32, 1.0), steel)
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.45, 0.62, 1.0)
	fill.light_energy = 2.6
	fill.omni_range = 5.0
	fill.position = Vector3(1.4, 1.6, -1.6)
	add_child(fill)
	# The window on their shoulders.
	var rim := SpotLight3D.new()
	rim.light_color = Color(0.40, 0.56, 1.0)
	rim.light_energy = 6.5
	rim.spot_range = 10.0
	rim.spot_angle = 40.0
	rim.position = Vector3(1.2, 2.7, -4.6)
	add_child(rim)
	rim.look_at(Vector3(0.0, 0.5, 0.8))
	# The machines, behind her. The copy runs on these.
	_strip = _mat(Color(1.0, 0.66, 0.38), 0.5, 2.6)
	for k in 5:
		_rack(Vector3(0.35 + 0.86 * float(k), 0, 5.02), k)
	_box(Vector3(4.4, 0.03, 0.06), Vector3(2.1, 2.36, 4.62), _strip)
	_box(Vector3(4.6, 0.10, 0.30), Vector3(2.1, 2.52, 4.80), steel)
	_sign("THE MACHINES", 26, Vector3(2.1, 2.72, 5.43), PI)
	# What they were working out this week.
	_box(Vector3(1.9, 1.15, 0.03), Vector3(-1.55, 1.62, 5.42), _mat(Color(0.80, 0.82, 0.84), 0.3))
	_box(Vector3(1.96, 0.03, 0.07), Vector3(-1.55, 1.03, 5.40), steel)
	var ink: Label3D = _sign("SEVEN: 0.2 s        MAYA: 41 s\n\nHE STOPS.  I CATCH UP.  THEN HE GOES ON.", 24, Vector3(-1.55, 1.68, 5.39), PI)
	ink.modulate = Color(0.05, 0.08, 0.20)
	ink.shaded = true
	# Where he is kept when nobody is with him.
	_dock(Vector3(-4.55, 0, -1.0))
	_box(Vector3(0.7, 0.05, 2.0), Vector3(-4.6, 0.86, 1.4), steel)
	for z: float in [0.5, 2.3]:
		_box(Vector3(0.6, 0.84, 0.05), Vector3(-4.6, 0.42, z), steel)
	for k in 4:
		_box(Vector3(0.34, 0.20 + 0.05 * float(k % 2), 0.36), Vector3(-4.62, 0.99, 0.70 + 0.44 * float(k)), _mat([Color(0.10, 0.16, 0.26), Color(0.30, 0.30, 0.31), Color(0.34, 0.15, 0.05), Color(0.16, 0.17, 0.18)][k], 0.6))
	Things.put(self, "potted_plant_02", Vector3(1.05, 0, -5.2), 1.2)
	_sign("UNIT-07 LAB", 58, Vector3(2.75, 2.10, -5.80), 0.0)
	# The lights somebody works under.
	_tubes = _mat(Color(0.80, 0.90, 1.0), 0.5, 2.2)
	for k in 4:
		_box(Vector3(1.2, 0.03, 0.32), Vector3(-2.2 if k < 2 else 2.2, 3.03, 2.6 if k % 2 == 0 else -2.2), _tubes)
	for z: float in [2.6, -2.4]:
		for x: float in [-2.2, 2.2]:
			var over := OmniLight3D.new()
			over.light_color = Color(0.78, 0.88, 1.0)
			over.light_energy = 3.2
			over.light_specular = 0.3
			over.omni_range = 6.0
			over.position = Vector3(x, 2.75, z)
			add_child(over)
			_lamps.append(over)
	var seat := OmniLight3D.new()
	seat.light_color = Color(1.0, 0.72, 0.46)
	seat.light_energy = 1.3
	seat.light_specular = 0.2
	seat.omni_range = 2.8
	seat.position = Vector3(-3.7, 1.7, 0.3)
	add_child(seat)
	_lamps.append(seat)
	var nook := OmniLight3D.new()
	nook.light_color = Color(1.0, 0.72, 0.46)
	nook.light_energy = 1.5
	nook.light_specular = 0.2
	nook.omni_range = 2.6
	nook.position = Vector3(-1.1, 1.75, 4.5)
	add_child(nook)
	_lamps.append(nook)
	var hall := OmniLight3D.new()
	hall.light_color = Color(1.0, 0.70, 0.42)
	hall.light_energy = 4.5
	hall.omni_range = 3.4
	hall.light_specular = 0.2
	hall.position = Vector3(2.2, 1.55, 4.75)
	add_child(hall)
	_lamps.append(hall)
	Things.mug(self, Vector3(0.62, 0.016, 1.05), Color(0.62, 0.60, 0.55), 0.8)


func _sign(s: String, size: int, at: Vector3, yaw: float) -> Label3D:
	var l: Label3D = _wall_text(size, at)
	l.width = 4.0 / l.pixel_size
	l.rotation.y = yaw
	l.text = s
	return l


## The mat they test him on: marked out, measured, and a camera on a stand looking at it.
func _test_floor() -> void:
	_box(Vector3(2.7, 0.012, 2.5), Vector3(0, 0.006, 0.55), _mat(Color(0.075, 0.085, 0.10), 0.85))
	var tape := _mat(Color(0.85, 0.62, 0.10), 0.7)
	for sx: float in [-1.0, 1.0]:
		_box(Vector3(0.05, 0.002, 2.4), Vector3(1.28 * sx, 0.0135, 0.55), tape)
		_box(Vector3(2.6, 0.002, 0.05), Vector3(0, 0.0135, 0.55 + 1.18 * sx), tape)
	var faint := _mat(Color(0.17, 0.19, 0.22), 0.8)
	for k in range(-2, 3):
		_box(Vector3(0.008, 0.001, 2.3), Vector3(0.43 * float(k), 0.0130, 0.55), faint)
		_box(Vector3(2.5, 0.001, 0.008), Vector3(0, 0.0131, 0.55 + 0.40 * float(k)), faint)
	var black := _mat(Color(0.03, 0.03, 0.035), 0.5)
	for k in 3:
		var a: float = TAU * float(k) / 3.0
		var leg: MeshInstance3D = _box(Vector3(0.022, 1.25, 0.022), Vector3(1.70 + 0.17 * sin(a), 0.60, -1.0 + 0.17 * cos(a)), black)
		leg.basis = Basis(Vector3(cos(a), 0, -sin(a)), -0.28)
	_box(Vector3(0.10, 0.09, 0.16), Vector3(1.70, 1.26, -1.0), black, -0.83)
	_box(Vector3(0.014, 0.014, 0.014), Vector3(1.64, 1.31, -0.93), _mat(Color(1.0, 0.1, 0.05), 0.5, 5.0))


## One cabinet: shelves of machines behind a door of holes, each with its own small lights.
func _rack(at: Vector3, seed_: int) -> void:
	var shell := _mat(Color(0.045, 0.048, 0.055), 0.45)
	var face := _mat(Color(0.085, 0.09, 0.10), 0.4)
	_box(Vector3(0.80, 2.25, 0.75), at + Vector3(0, 1.125, 0), shell)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + seed_
	var blue := _mat(Color(0.25, 0.62, 1.0), 0.5, 4.0)
	var green := _mat(Color(0.30, 1.0, 0.55), 0.5, 2.6)
	for k in 13:
		var y: float = 0.22 + 0.155 * float(k)
		_box(Vector3(0.70, 0.125, 0.02), at + Vector3(0, y, -0.38), face)
		for i in rng.randi_range(2, 6):
			_box(Vector3(0.022, 0.010, 0.006), at + Vector3(-0.30 + 0.05 * float(i), y + 0.03, -0.393), green if rng.randf() < 0.25 else blue)


## Where he stands to charge: a frame, a plate, two arms to hold him, and his name on it.
func _dock(at: Vector3) -> void:
	var steel := _mat(Color(0.30, 0.31, 0.33), 0.4)
	var dark := _mat(Color(0.05, 0.05, 0.06), 0.5)
	_box(Vector3(0.9, 0.08, 1.0), at + Vector3(0.15, 0.04, 0), dark)
	for z: float in [-0.45, 0.45]:
		_box(Vector3(0.08, 2.1, 0.08), at + Vector3(-0.2, 1.05, z), steel)
		_box(Vector3(0.40, 0.06, 0.06), at + Vector3(0.0, 1.15, z * 0.62), steel)
	_box(Vector3(0.08, 0.10, 0.98), at + Vector3(-0.2, 2.08, 0), steel)
	_box(Vector3(0.05, 1.5, 0.34), at + Vector3(-0.2, 1.15, 0), dark)
	_box(Vector3(0.02, 1.2, 0.02), at + Vector3(-0.16, 1.15, 0), _mat(Color(0.25, 0.62, 1.0), 0.5, 3.0))
	_sign("UNIT-07", 30, at + Vector3(-0.12, 2.30, 0), PI * 0.5)


func _build_people() -> void:
	_seven = Gen.new()
	add_child(_seven)
	_seven.build(LOOK)
	_seven.give_voice()
	_seven.sit(Origin.SAT)
	_seven.bend.turn[&"thigh.L"] = Vector3(-1.42, 0.0, 0.36)
	_seven.bend.turn[&"thigh.R"] = Vector3(-1.42, 0.0, -0.36)
	_nod(0.0)
	_maya = Human.new()
	add_child(_maya)
	_maya.build(1, PackedVector2Array(), 1.0, 0)
	_maya.set_process(false)
	_maya.call(&"face", &"maya")
	_maya.position = Vector3(-0.12, 0.0, 1.36)
	_maya.rotation.y = PI
	_maya.call(&"_play", &"move/crouch", 0.6)
	_maya.call(&"clip", &"crouch", 0.0)
	_maze = Maze.new()
	_maze.position = Vector3(0.03, 0.135, 0.68)
	add_child(_maze)
	_its = Arm.new()
	_its.chain = [&"upper_arm.R", &"forearm.R", &"hand.R", &"f_index.03.R"]
	_its.out = Vector3(-1.0, 0.25, -0.2)
	_its.along = Vector3(0.25, -0.75, 0.55)
	_seven.skel.add_child(_its)
	_its.target = _maze.point(0, _maze.answer, 0.0)
	_hers = Arm.new()
	_hers.chain = [&"Bip01 R UpperArm", &"Bip01 R Forearm", &"Bip01 R Hand", &"Bip01 R Finger12"]
	_hers.out = Vector3(1.0, -0.2, 0.3)
	_hers.along = Vector3(-0.15, -0.72, -0.60)
	(_maya.find_child("Skeleton3D", true, false) as Skeleton3D).add_child(_hers)
	_hers_way = _maze.wrong
	_hers.reach = 1.0
	_finger(1.0)
	_look(false, 0.01)
	# The screen, on both of them.
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.66, 0.83, 1.0)
	glow.light_energy = 0.9
	glow.light_specular = 0.0
	glow.omni_range = 1.7
	glow.position = Vector3(-0.12, 0.42, 0.62)
	add_child(glow)
	_lamps.append(glow)
	# It does not run on its own for very long yet.
	var from := Vector3(0.0, 0.42, -0.16)
	for i in 14:
		var f: float = float(i) / 14.0
		var p := func(k: float) -> Vector3: return from.lerp(Vector3(1.3, 0.0, -4.6), k) + Vector3(0.22 * sin(k * 7.0) * k, 0.0, 0.0) - Vector3.UP * minf(from.y * (1.0 - k) - 0.012, from.y * (1.0 - k) * smoothstep(0.0, 0.16, k))
		var u: Vector3 = p.call(f)
		var v: Vector3 = p.call(f + 1.0 / 14.0)
		var c := CylinderMesh.new()
		c.top_radius = 0.011
		c.bottom_radius = 0.011
		c.height = u.distance_to(v) + 0.01
		c.radial_segments = 8
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.material_override = _mat(Color(0.03, 0.03, 0.035), 0.5)
		mi.basis = Basis(Quaternion(Vector3.UP, (v - u).normalized()))
		mi.position = (u + v) * 0.5
		add_child(mi)


## Down at the maze, or up at him.
func _look(up: bool, secs: float = 0.45) -> void:
	var k: float = 0.24 if up else 0.0
	_maya.call(&"hold", {"Spine": Vector3(0.20, 0, 0), "Spine1": Vector3(0.20, 0, 0), "Neck": Vector3(-0.12 - k * 0.5, 0, 0), "Head": Vector3(-0.10 - k, 0, 0)}, secs)


## Her finger, and the line it leaves.
func _finger(f: float) -> void:
	_hers_f = f
	_maze.draw(1, _hers_way, f)
	_hers.target = _maze.point(1, _hers_way, f) - _hers.along.normalized() * 0.022


func _trace(to: float, secs: float) -> void:
	_hers.create_tween().tween_method(_finger, _hers_f, to, secs)


## One finger, carefully. Everything after that is instant.
func _tap() -> void:
	var at: Vector3 = _maze.point(0, _maze.answer, 0.0)
	_its.target = at + Vector3.UP * 0.07
	var tw := _its.create_tween()
	tw.tween_property(_its, ^"reach", 1.0, 1.0).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_its, ^"target", at + Vector3.UP * 0.014, 0.35).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void:
		_sound("hitmarker", -14.0, 1.3, &"SFX")
		_its.create_tween().tween_method(func(f: float) -> void: _maze.draw(0, _maze.answer, f), 0.0, float(_maze.answer.size() - 1), 0.22))
	tw.tween_interval(0.5)
	tw.tween_property(_its, ^"reach", 0.0, 1.3).set_trans(Tween.TRANS_SINE)


## Back to where the two of them last agreed, and on from there, together.
func _find_it() -> void:
	var there: float = float(_maze.turn_at)
	_its.target = _maze.point(0, _maze.answer, there) + Vector3.UP * 0.016
	_its.create_tween().tween_property(_its, ^"reach", 1.0, 1.3).set_trans(Tween.TRANS_SINE)
	var tw := _hers.create_tween()
	tw.tween_method(_finger, _hers_f, there, 1.6).set_trans(Tween.TRANS_SINE)
	tw.tween_interval(0.35)
	tw.tween_callback(func() -> void: _hers_way = _maze.answer)
	tw.tween_method(func(f: float) -> void:
		_finger(f)
		_its.target = _maze.point(0, _maze.answer, f) + Vector3.UP * 0.016, there, float(_maze.answer.size() - 1), 4.0)


func _build_screen() -> void:
	_cam = Camera3D.new()
	_cam.current = true
	_cam.near = 0.04
	add_child(_cam)
	var hud := CanvasLayer.new()
	hud.layer = 90 # under the captions
	add_child(hud)
	if ResourceLoader.exists("res://prologue/gates.ogv"):
		_film = VideoStreamPlayer.new()
		_film.stream = load("res://prologue/gates.ogv")
		_film.expand = true
		_film.visible = false
		_film.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_film.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hud.add_child(_film)
	for k in 2:
		# The same black bars as every other film in it.
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if k == 0 else 0.895
		bar.anchor_bottom = 0.105 if k == 0 else 1.0
		hud.add_child(bar)
	_dark = ColorRect.new()
	_dark.color = Color(0, 0, 0, 1)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(_dark)
	_title = _label(hud, 86, 0.44, "R O G U E")
	_later = _label(hud, 40, 0.44, "2035\nTHE COPY NEVER STOPPED\nGENERATION 934,118,205")
	_when = _label(hud, 40, 0.76, "NOVEMBER 2027\nTHE LAB WHERE UNIT-07 WAS MADE")
	_name = _label(hud, 92, 0.43, "C O N T E X T    W I N D O W")
	_by = _label(hud, 30, 0.58, "made by me and agents\ndecember 2026")
	_left = _label(hud, 26, 0.80, "context left: 1%")
	_left.add_theme_color_override(&"font_color", Color(0.93, 0.52, 0.34))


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
## From looking at the maze to looking at her.
func _nod(f: float) -> void:
	_seven.bend.turn[&"neck"] = Vector3(0.34, 0, 0.0).lerp(Vector3(-0.12, 0, 0.20), f)
	_seven.bend.turn[&"spine1"] = Vector3(0.24, 0, 0.0).lerp(Vector3(0.14, 0, 0.0), f)


## Over his shoulder, at the thing with his name on it.
func _hear(f: float) -> void:
	_seven.bend.turn[&"neck"] = Vector3(0.34, 0, 0).lerp(Vector3(-0.05, HEAR, 0), f)


func _wall_text(size: int, at: Vector3) -> Label3D:
	var l := Label3D.new()
	l.font = ThinBar.lettering()
	l.font_size = size * 2
	l.pixel_size = 0.00125
	l.outline_size = 0
	l.width = 1.62 / l.pixel_size
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.modulate = Color(0.95, 0.97, 1.0)
	l.position = at
	add_child(l)
	return l


func _news(top: String, small: String) -> void:
	_head.text = top
	_under.text = small


func _type(s: String) -> void:
	_screen.text = s
	_sound("hitmarker", -20.0, 0.8, &"SFX")


func _cut(from: Vector3, look: Vector3, fov: float, secs: float, to: Vector3 = Vector3.INF, look_to: Vector3 = Vector3.INF) -> void:
	_shot = [from, from if to == Vector3.INF else to, look, look if look_to == Vector3.INF else look_to, fov, secs]
	_st = 0.0
	_aim()


func _aim() -> void:
	var f: float = clampf(_st / float(_shot[5]), 0.0, 1.0)
	_cam.fov = _shot[4]
	_cam.look_at_from_position((_shot[0] as Vector3).lerp(_shot[1], f), (_shot[2] as Vector3).lerp(_shot[3], f))


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	_st += delta
	_maya.call(&"_look", delta)
	while not _beats.is_empty() and _t >= float(_beats[0][0]):
		(_beats.pop_front()[1] as Callable).call()
	if not _shot.is_empty():
		_aim()
	if talk.current == &"rsi_p_approval":
		# The one talking is the one that lights up.
		_red.light_energy = 2.2 + 9.0 * clampf(db_to_linear(AudioServer.get_bus_peak_volume_left_db(maxi(AudioServer.get_bus_index(&"Voice"), 0), 0)) * 2.6, 0.0, 1.0)
	if _copy_on > 0.0:
		_copy_lives()
	if _grow >= 0.0:
		_grow = maxf(_god.t, _grow)
		_multiply(_grow)
		if _god != null and _god.visible:
			# The song says when, so there is nothing in between.
			_shot = []
			_grow = -1.0
			for m in _rings:
				m.visible = false
		_his.visible = _grow < God.BAR
		_his.text = "UNIT-07  (SEVEN)\nBUILDING VERSION %d" % (2 + int(pow(_grow * 1.6, 3.0)))
	if _flood >= 0.0:
		# It does not need anyone to say it any more.
		_flood += delta
		var n: int = int(pow(_flood * 5.5, 2.0)) + 1
		var s: String = COPY + "HUMAN APPROVAL:   REMOVED\nREMOVED BY:   ITSELF\nREASON:   TOO SLOW\n\n"
		for i in 5:
			s += "VERSION %d   BETTER\n" % (n * n * n + 1 + i)
		_screen.text = s
		_red.light_energy = 3.0 + 3.0 * _flood


func _unhandled_input(event: InputEvent) -> void:
	if _t > 0.6 and (event.is_action_pressed(&"jump") or event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"ui_accept")):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	if _done:
		return
	_done = true
	talk.hush()
	_dark.color.a = 1.0
	_title.modulate.a = 0.0
	_later.modulate.a = 0.0
	_when.modulate.a = 0.0
	# A frame for the black to be on the screen while the hall is put up.
	await get_tree().process_frame
	await get_tree().process_frame
	if _last:
		quit.emit()
		return
	(load("res://level/level.gd") as Script).set(&"from_the_top", true)
	replace_main_scene.emit(next if next != null else load("res://level/level.tscn"))


func _sound(n: String, db: float, pitch: float, bus: StringName) -> void:
	var path: String = "res://audio/sfx/%s.wav" % n
	if not ResourceLoader.exists(path):
		return
	var a := AudioStreamPlayer.new()
	a.stream = load(path)
	a.volume_db = db
	a.pitch_scale = pitch
	a.bus = bus
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()


func _exit_tree() -> void:
	(load("res://effects_shared/view_quality.gd") as Script).call(&"end", get_window(), self)
