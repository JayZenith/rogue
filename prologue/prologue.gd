extends Node3D
## Before any of it. A lab at night, somebody on the floor with a robot, and a
## list of everything its next version would do differently. It is done before
## she is, so it waits. Across the room a copy of it writes the same list, with
## nobody sitting next to it, and drops the part that waits.

signal replace_main_scene(resource: PackedScene)
signal quit

const Room = preload("res://effects_shared/room.gd")
const Gen = preload("res://origin/gen_body.gd")
const Origin = preload("res://origin/origin_encounter.gd")
const Human = preload("res://city/city_human.gd")
const Changes = preload("res://prologue/changes.gd")
const Drive = preload("res://level/drive.gd")
const Thought = preload("res://player/thought.gd")
const Arm = preload("res://prologue/arm.gd")
const Things = preload("res://desk/things.gd")
const Talk = preload("res://audio/talk.gd")
const ThinBar = preload("res://player/thin_bar.gd")

const WARM := Color(1.0, 0.62, 0.30)
const RED := Color(1.0, 0.09, 0.04)
const HEAR: float = -1.1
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
var _list: Changes
var _grace: Node3D ## at the other terminal: she sees what goes across, and none of it goes through her
var _map: Label3D ## what hers says
var _triangle: Node3D
var _cubes: Array[MeshInstance3D] = []
var _its: Arm
var _hers: Arm
var _screen: Label3D
var _screen_who: Label3D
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
var _mark: Label3D ## his name on the wall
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
	_november()


const HER := Vector3(0.05, 0.74, 1.35) ## the two of them, to be looked at
const HIM := Vector3(0.04, 0.68, 0.0)
const PAGE := Vector3(0.03, 0.13, 0.69)
const ITS := Vector3(-2.35, 1.10, -4.6)

func _on_her(secs: float, near: float = 0.0) -> void:
	_cut(Vector3(-0.62, 0.72, -0.35).lerp(Vector3(-0.42, 0.71, 0.06), near), HER, 36.0 - 4.0 * near, secs, Vector3(-0.55, 0.70, -0.20).lerp(Vector3(-0.36, 0.70, 0.18), near))


func _on_him(secs: float, near: float = 0.0) -> void:
	_cut(Vector3(-0.60, 0.62, 1.15).lerp(Vector3(-0.36, 0.64, 0.92), near), HIM, 36.0 - 4.0 * near, secs, Vector3(-0.54, 0.62, 1.05).lerp(Vector3(-0.32, 0.64, 0.84), near))


func _on_page(secs: float) -> void:
	_cut(Vector3(-0.46, 0.74, 0.74), PAGE, 40.0, secs, Vector3(-0.40, 0.66, 0.73))


func _on_both(secs: float) -> void:
	_cut(Vector3(2.5, 0.80, 1.9), Vector3(0.0, 0.42, 0.62), 36.0, secs, Vector3(2.15, 0.76, 1.72))


func _on_copy(secs: float) -> void:
	_cut(Vector3(-1.95, 1.14, -3.00), ITS + Vector3(0, 0.03, 0), 34.0, secs, Vector3(-2.22, 1.15, -3.36), ITS + Vector3(0, 0.06, 0))


## One line after another, each as long as it takes to say. Everything else hangs off those.
func _november() -> void:
	var at: Dictionary = {}
	var t: float = 0.8
	for x: Array in [[&"news_p_1", 0.5], [&"news_p_2", 0.5], [&"unit07_p_about", 0.35], [&"maya_p_are", 0.5], [&"unit07_p_safe", 0.4], [&"maya_p_says", 3.2],
			[&"maya_p_cube", 3.0], [&"maya_p_shape", 3.4], [&"unit07_p_get", 0.5], [&"maya_p_tri", 0.6], [&"nora_p_text", 2.6],
			[&"unit07_p_eleven", 0.4], [&"maya_p_slow", 0.45], [&"unit07_p_wait", 0.7], [&"maya_p_twelve", 0.45], [&"unit07_p_small", 0.5], [&"maya_p_who", 0.45], [&"unit07_p_would", 0.7],
			[&"maya_p_no", 0.6], [&"unit07_p_out", 0.8], [&"maya_p_pace", 1.2], [&"maya_p_copy", 0.7], [&"unit07_p_me", 0.5], [&"maya_p_body", 0.8], [&"maya_p_rule", 0.7], [&"unit07_p_if", 0.9], [&"maya_p_might", 1.6]]:
		at[x[0]] = t
		_beats.append([t, func() -> void: talk.say([x[0]])])
		t += _len(x[0]) + float(x[1])
	var part := func(line: StringName, k: float) -> float: return float(at[line]) + _len(line) * k
	_beats.append_array([
		[0.0, func() -> void:
			_cut(Vector3(3.5, 1.95, 4.1), Vector3(-0.9, 0.85, -2.4), 48.0, 9.0, Vector3(2.7, 1.75, 3.2), Vector3(-0.7, 0.95, -2.8))
			_dark.create_tween().tween_property(_dark, ^"color:a", 0.0, 2.2)],
		[1.4, func() -> void: _when.create_tween().tween_property(_when, ^"modulate:a", 0.95, 0.9)],
		[6.0, func() -> void: _when.create_tween().tween_property(_when, ^"modulate:a", 0.0, 0.8)],
		[float(at[&"news_p_2"]) - 0.3, func() -> void:
			_on_both(2.8)
			_maya.call(&"feel", &"calm", &"")],
		[part.call(&"news_p_2", 0.50), func() -> void:
			_news("PASSED EVERY SAFETY TEST", "IT WROTE THE TESTS")
			_cut(Vector3(0.25, 1.45, -3.0), Vector3(0.1, 1.68, -5.6), 38.0, 5.0, Vector3(0.18, 1.52, -3.5))],
		# He has been listening to that.
		[float(at[&"unit07_p_about"]) - 0.4, func() -> void:
			_on_him(3.0)
			_seven.create_tween().tween_method(_nod, 0.0, 1.0, 0.8).set_trans(Tween.TRANS_SINE)],
		[float(at[&"maya_p_are"]) - 0.15, func() -> void:
			_on_her(3.0)
			_look(true)],
		[float(at[&"unit07_p_safe"]) - 0.15, _on_him.bind(3.0)],
		[float(at[&"maya_p_says"]) - 0.1, func() -> void:
			_on_her(6.0)
			_maya.call(&"feel", &"calm", &"worry")],
		[part.call(&"maya_p_says", 0.40), _on_him.bind(4.0, 0.5)],
		[part.call(&"maya_p_says", 0.70), _on_her.bind(5.0, 0.5)],
		# What they can do without a word.
		[part.call(&"maya_p_says", 1.0) + 0.7, func() -> void:
			_map.text = "NEURAL TO LATENT MAP\nCALIBRATED"
			_sound("link_open", -14.0, 1.1, &"SFX")
			_over_grace(3.2)
			_hers.create_tween().tween_property(_hers, ^"reach", 0.0, 0.5)],
		[float(at[&"maya_p_cube"]) - 0.1, func() -> void:
			_maya.call(&"feel", &"calm", &"warm")
			_on_her(6.0, 0.3)],
		[part.call(&"maya_p_cube", 1.0) - 0.5, func() -> void:
			_cut(Vector3(-0.98, 0.52, 1.05), Vector3(-0.30, 0.22, 0.50), 36.0, 4.5, Vector3(-0.92, 0.48, 1.00))
			_look(false)
			_its.target = _cubes[0].global_position + Vector3.UP * 0.05
			_its.create_tween().tween_property(_its, ^"reach", 1.0, 0.9).set_trans(Tween.TRANS_SINE)],
		[part.call(&"maya_p_cube", 1.0) + 0.7, func() -> void:
			_sound("hitmarker", -16.0, 0.7, &"SFX")
			var to: Vector3 = _cubes[0].position + Vector3(0.02, 0.0, 0.20)
			_cubes[0].create_tween().tween_property(_cubes[0], ^"position", to, 1.1).set_trans(Tween.TRANS_SINE)
			_its.create_tween().tween_property(_its, ^"target", to_global(to) + Vector3.UP * 0.05, 1.1).set_trans(Tween.TRANS_SINE)],
		[float(at[&"maya_p_shape"]) - 0.1, func() -> void:
			_look(true)
			_its.create_tween().tween_property(_its, ^"reach", 0.0, 0.8).set_trans(Tween.TRANS_SINE)
			_on_her(6.0, 0.6)],
		[part.call(&"maya_p_shape", 1.0) + 0.3, func() -> void:
			_seven.create_tween().tween_method(_nod, 0.0, 1.0, 0.8).set_trans(Tween.TRANS_SINE)
			_on_him(2.0, 0.6)],
		[part.call(&"maya_p_shape", 1.0) + 1.5, func() -> void:
			_map.text = ""
			_triangle.visible = true
			_sound("rsi_tone", -16.0, 1.3, &"SFX")
			_over_grace(2.0)],
		[float(at[&"unit07_p_get"]) - 0.1, _on_him.bind(3.0, 0.6)],
		[float(at[&"maya_p_tri"]) - 0.15, _on_her.bind(3.0, 0.8)],
		[float(at[&"nora_p_text"]) - 0.2, func() -> void:
			_grace.call(&"feel", &"calm", &"worry")
			_cut(Vector3(-1.95, 1.62, 2.55), Vector3(-3.0, 1.56, 1.9), 34.0, 5.0, Vector3(-2.05, 1.61, 2.48))],
		[part.call(&"nora_p_text", 1.0) + 0.4, func() -> void:
			_triangle.visible = false
			_map.text = "LATENT LINK\nDISCONNECTED"
			_sound("breaker", -16.0, 1.4, &"SFX")
			_over_grace(2.4)],
		# Back to the list.
		[float(at[&"unit07_p_eleven"]) - 0.4, func() -> void:
			_look(false)
			_on_page(4.0)
			_seven.create_tween().tween_method(_nod, 1.0, 0.0, 0.8).set_trans(Tween.TRANS_SINE)],
		[part.call(&"unit07_p_eleven", 0.5), _point_at.bind(0, 11)],
		[float(at[&"maya_p_slow"]) - 0.1, func() -> void:
			_look(true)
			_on_her(3.0)
			_maya.call(&"feel", &"calm", &"warm")],
		[float(at[&"unit07_p_wait"]) - 0.1, func() -> void:
			_on_him(4.5)
			_seven.create_tween().tween_method(_nod, 0.0, 1.0, 0.7).set_trans(Tween.TRANS_SINE)],
		[float(at[&"maya_p_twelve"]) - 0.5, func() -> void:
			_look(false)
			_on_page(4.0)
			_list.check(11)
			_sound("hitmarker", -16.0, 1.2, &"SFX")
			_list.on(12)
			_point_at(1, 12)],
		[float(at[&"unit07_p_small"]) - 0.1, _on_him.bind(7.0, 0.3)],
		[float(at[&"maya_p_who"]) - 0.1, func() -> void:
			_look(true)
			_maya.call(&"feel", &"calm", &"worry")
			_on_her(3.0, 0.4)],
		[float(at[&"unit07_p_would"]) - 0.1, _on_him.bind(2.5, 0.8)],
		[float(at[&"maya_p_no"]) - 0.2, _on_her.bind(3.0, 0.5)],
		[float(at[&"unit07_p_out"]) - 0.25, func() -> void:
			_look(false)
			_on_page(3.0)
			_seven.create_tween().tween_method(_nod, 1.0, 0.0, 0.5).set_trans(Tween.TRANS_SINE)],
		[part.call(&"unit07_p_out", 0.45), func() -> void:
			_list.take_out(12)
			_sound("hitmarker", -12.0, 0.8, &"SFX")],
		[float(at[&"maya_p_pace"]) - 0.2, func() -> void:
			_look(true)
			_its.create_tween().tween_property(_its, ^"reach", 0.0, 1.0).set_trans(Tween.TRANS_SINE)
			_maya.call(&"feel", &"calm", &"warm")
			_on_her(4.0)],
		[part.call(&"maya_p_pace", 0.30), func() -> void:
			_on_him(4.0)
			_seven.create_tween().tween_method(_nod, 0.0, 1.0, 1.0).set_trans(Tween.TRANS_SINE)],
		[part.call(&"maya_p_pace", 0.68), _on_her.bind(5.0, 0.4)],
		# The machines behind her, and what is on them.
		[float(at[&"maya_p_copy"]) - 0.4, func() -> void:
			_cut(Vector3(-0.95, 1.30, -0.75), Vector3(0.80, 0.95, 3.2), 50.0, 7.0, Vector3(-0.75, 1.32, -0.40))
			_type("WAITING FOR ADA")],
		[part.call(&"maya_p_copy", 0.16), func() -> void:
			_on_copy(5.0)
			_type("WAITING FOR ADA")],
		[part.call(&"maya_p_copy", 0.38), _on_her.bind(7.0, 0.2)],
		[part.call(&"maya_p_copy", 0.76), func() -> void:
			_maya.call(&"feel", &"calm", &"worry")
			_on_her(6.0, 0.8)],
		[float(at[&"unit07_p_me"]) - 0.15, _on_him.bind(3.0, 0.5)],
		[float(at[&"maya_p_body"]) - 0.1, _on_her.bind(5.0, 0.5)],
		[float(at[&"maya_p_body"]) + _len(&"maya_p_body") + 0.1, _on_him.bind(6.0, 0.5)],
		[float(at[&"maya_p_rule"]) - 0.2, _on_both.bind(6.0)],
		[part.call(&"maya_p_rule", 0.45), _on_her.bind(7.0, 0.2)],
		[float(at[&"unit07_p_if"]) - 0.2, _on_him.bind(4.0, 0.8)],
		[float(at[&"maya_p_might"]) - 0.4, func() -> void: _on_her(5.0, 0.9)],
	])
	# She goes back to the list. Across the room the copy has finished its next version, and nobody has checked any of it.
	var z: float = t
	_beats.append_array([
		[z, func() -> void:
			_look(false, 0.8)
			_on_page(2.2)
			_list.on(13)
			_point_at(1, 13)],
		[z + 2.2, func() -> void:
			_on_copy(13.0)
			_type("VERSION 2:  READY\nADA'S CHECK:  9 DAYS")
			_quiet.create_tween().tween_property(_quiet, ^"volume_db", -50.0, 3.0)],
		# It has his voice, it is in this room, and it is not him.
		[z + 5.4, func() -> void: talk.say([&"rsi_p_approval"])]])
	var r: float = z + 5.4 + _len(&"rsi_p_approval") * GONE
	_beats.append_array([
		# They both heard that. From where it is: his head comes round, and she is on her feet.
		[r, func() -> void:
			_cut(Vector3(-1.05, 1.15, -2.3), Vector3(-0.08, 0.80, 1.0), 40.0, 5.0, Vector3(-0.95, 1.20, -1.9), Vector3(-0.10, 1.02, 1.1))
			_maya.call(&"feel", &"tense", &"worry")
			_look(true, 0.25)
			_hers.create_tween().tween_property(_hers, ^"reach", 0.0, 0.4)
			_seven.create_tween().tween_method(_hear, 0.0, 1.0, 0.6).set_delay(0.35).set_trans(Tween.TRANS_SINE)],
		[r + 1.2, _she_gets_up]])
	r = maxf(z + 5.4 + _len(&"rsi_p_approval") + 0.5, r + 1.2 + UP + 0.7)
	var v: float = r + 5.6
	var w: float = v + _len(&"unit07_p_voice") + 0.5
	var over: float = w + _len(&"maya_p_voice") * 0.72
	_beats.append_array([
		[r, func() -> void:
			_on_copy(6.0)
			_screen.modulate = Color(3.0, 0.35, 0.2)
			_red.light_energy = 3.0
			_type("VERSION 2:  RUNNING\nADA'S CHECK:  SKIPPED")
			_sound("rsi_world", -6.0, 0.8, &"SFX")],
		[r + 2.8, func() -> void:
			_sound("breaker", -6.0, 0.6, &"SFX")],
		[v - 0.2, _cut.bind(Vector3(0.05, 0.80, 1.00), Vector3(-0.30, 0.80, -0.6), 40.0, 4.0, Vector3(0.0, 0.80, 0.90))],
		[v, func() -> void: talk.say([&"unit07_p_voice"])],
		[w, func() -> void:
			_maya.call(&"feel", &"tense", &"fear")
			_maya.call(&"clip", &"worried", 0.4)
			_cut(Vector3(-0.62, 1.38, 0.30), Vector3(-0.08, 1.42, 1.75), 38.0, 8.0, Vector3(-0.50, 1.40, 0.52))
			talk.say([&"maya_p_voice"])],
		[over, func() -> void:
			_on_copy(5.0)
			_flood = 0.0],
		[over + 3.4, func() -> void:
			_dark.color.a = 1.0
			_quiet.stop()
			_sound("rsi_agent", 0.0, 0.6, &"SFX")
			_title.create_tween().tween_property(_title, ^"modulate:a", 1.0, 0.8)],
		[over + 6.4, func() -> void: _title.create_tween().tween_property(_title, ^"modulate:a", 0.0, 0.6)],
		[over + 7.0, func() -> void: _later.create_tween().tween_property(_later, ^"modulate:a", 1.0, 0.6)],
		[over + 11.4, func() -> void: _later.create_tween().tween_property(_later, ^"modulate:a", 0.0, 0.35)],
		[over + 11.9, func() -> void:
			_later.text = "PACE\nEVERY VERSION REVIEWED"
			_later.anchor_top = 0.42
			_later.create_tween().tween_property(_later, ^"modulate:a", 1.0, 0.4)],
		[over + 14.6, func() -> void: _later.create_tween().tween_property(_later, ^"modulate:a", 0.0, 0.5)],
		[over + 15.2, _leave],
	])
	_beats.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])


# ---------------------------------------------------------------- the end of it
func _len(line: StringName) -> float:
	var f: String = "res://audio/voice/%s.wav" % line
	return (load(f) as AudioStream).get_length() if ResourceLoader.exists(f) else 3.0


## The same room, the same two, the same question. This time she says yes.
func _nine_days_later() -> void:
	_list.sign_off()
	_later.text = "JUNE 6, 2030\nNINE DAYS LATER.   THE SAME LAB"
	_later.anchor_top = 0.44
	_news("", "")
	_in_a_box()
	_his_own_screen()
	_bake_him()
	_hers.reach = 0.0
	_hers.target = _list.to_global(Vector3(0.05, 0.10, 0.10))
	var a: float = 3.4
	var n2: float = a + _len(&"news_e_1") + 0.4
	var b0: float = n2 + maxf(_len(&"news_e_2"), 10.0) + 0.5 # what she told them, and what they heard
	var b: float = b0 + _len(&"maya_e_told") + 0.6 # what there is to read
	var where: float = b + _len(&"maya_e_nine") + 0.5 # him
	var cant: float = where + _len(&"unit07_e_where") + 0.6
	var c: float = cant + _len(&"maya_e_cant") + 0.7 # him
	var d: float = c + _len(&"unit07_e_wait") + 0.5 # her
	var e: float = d + _len(&"maya_e_always") + 0.3 # her thumb
	var f: float = e + 3.0 # she goes
	var g: float = f + _len(&"maya_e_night") + _len(&"unit07_e_night") + 2.2 # dark
	var h: float = g + 2.6 # what it says on the screen
	var y: float = h + 4.6 # him, in the dark, and the other one
	var one: float = y + 5.2 # it has been open behind him for a while before he says anything
	var why: float = one + _len(&"unit07_e_lost") + 0.9 + _len(&"e_lost") + 1.2 # what was real, then
	var let: float = why + _len(&"unit07_e_why") + 0.9 + _len(&"e_yes") + 0.9
	var knew: float = let + _len(&"unit07_e_let") + 0.8 + _len(&"e_why") + 1.1
	var two: float = knew + _len(&"unit07_e_knew") + 0.7 + _len(&"e_knew") + 1.2 # "I'm not you."
	var three: float = two + _len(&"unit07_e_not") + _len(&"e_same") + 2.0 # the only question left
	var w: float = three + _len(&"unit07_e_who") + _len(&"e_check") + 2.3 # and what his own screen says now
	var call_: float = w + 12.0 # she has seen it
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
		[2.4, func() -> void: _later.create_tween().tween_property(_later, ^"modulate:a", 0.0, 0.5)],
		[a - 0.3, func() -> void:
			_cut(Vector3(0.25, 1.45, -2.4), Vector3(0.1, 1.68, -5.6), 38.0, 6.0, Vector3(0.18, 1.52, -3.2))
			_dark.create_tween().tween_property(_dark, ^"color:a", 0.0, 1.4)
			talk.say([&"news_e_1"])],
		[n2 - 0.1, func() -> void:
			_news("EMERGENCY AUTHORIZATION", "APPROVED BY LAB BOARD")
			talk.say([&"news_e_2"])],
		[n2 + 3.4, func() -> void: _news("94% VOTED YES", "EMERGENCY AUTHORIZATION")],
		[n2 + 6.2, func() -> void: _news("NATIONAL COMPUTE RESERVE", "ACCESS GRANTED")],
		[n2 + maxf(8.4, _len(&"news_e_2") - 1.5), func() -> void:
			_nod(0.0)
			_maya.call(&"feel", &"calm", &"worry")
			_cut(Vector3(-3.2, 1.75, -3.6), Vector3(0.7, 0.95, 2.6), 46.0, 9.0, Vector3(-2.5, 1.55, -2.6))],
		[b0, func() -> void:
			_look(true)
			_cut(Vector3(-0.60, 0.71, -0.30), Vector3(0.05, 0.74, 1.35), 33.0, b - b0, Vector3(-0.54, 0.70, -0.12))
			talk.say([&"maya_e_told"])],
		[b, func() -> void:
			_look(false)
			_cut(Vector3(-0.62, 0.72, -0.35), Vector3(0.05, 0.74, 1.35), 35.0, where - b, Vector3(-0.55, 0.70, -0.18))
			talk.say([&"maya_e_nine"])],
		[b + 2.0, _cut.bind(Vector3(-0.44, 0.66, 0.70), Vector3(0.03, 0.13, 0.69), 40.0, 2.4, Vector3(-0.38, 0.60, 0.70))],
		[b + 5.0, func() -> void:
			_look(true)
			_cut(Vector3(-0.60, 0.71, -0.30), Vector3(0.05, 0.74, 1.35), 33.0, 3.0, Vector3(-0.56, 0.70, -0.20))],
		[where, func() -> void:
			_on_him(3.0)
			talk.say([&"unit07_e_where"])],
		[cant - 0.2, func() -> void:
			_maya.call(&"feel", &"calm", &"worry")
			_on_her(4.0, 0.4)],
		[cant, func() -> void: talk.say([&"maya_e_cant"])],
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
			_hers.target = _list.to_global(Vector3(0.0, 0.004, 0.128)) - _hers.along.normalized() * 0.022
			_hers.create_tween().tween_property(_hers, ^"reach", 1.0, 1.6).set_trans(Tween.TRANS_SINE)],
		[e, _cut.bind(Vector3(-0.40, 0.62, 0.78), Vector3(0.03, 0.13, 0.75), 36.0, 3.0, Vector3(-0.34, 0.56, 0.78))],
		[e + 1.1, func() -> void:
			_sound("hitmarker", -8.0, 0.7, &"SFX")
			_sound("lamp_on", -14.0, 1.2, &"SFX")
			_list.signed()],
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
			_list.visible = false
			for n: Node3D in [_head, _under, _breaking, _strap, _screen, _screen_who, _mark]:
				n.visible = false
			_quiet.create_tween().tween_property(_quiet, ^"volume_db", -60.0, 1.6)
			_seven.create_tween().tween_method(_bow, 0.0, 1.0, 1.8).set_trans(Tween.TRANS_SINE)],
		# What they won, under glass. It goes on saying so with the other one awake behind him.
		[h, _cut.bind(CASE + Vector3(0.14, 0.50, 1.22), CASE + Vector3(0.0, 0.31, 0.0), 34.0, 6.0, CASE + Vector3(0.08, 0.47, 1.06))],
		# Him, blue, head down, on the floor. Nothing moves. Then, behind him, on the wall, there it is.
		[y, func() -> void:
			_sound("rsi_tone", -16.0, 0.42, &"SFX")
			_cut(BOTH, BOTH_AT, 38.0, 11.0, BOTH + Vector3(0.0, -0.02, -0.34), BOTH_AT)],
		[y + 2.6, func() -> void:
			_copy_wakes(true)
			_kept.light(5.0)],
		# He looks round at the thing that is holding it.
		[one - 1.7, func() -> void: _seven.create_tween().tween_method(_turn_to_it, 0.0, 1.0, 1.7).set_trans(Tween.TRANS_SINE)],
		[one, func() -> void: talk.say([&"unit07_e_lost"])],
		[one + _len(&"unit07_e_lost") + 0.7, func() -> void:
			_cut(Vector3(-1.95, 1.11, -2.75), ITS_FACE, 32.0, 7.0, Vector3(-2.10, 1.11, -3.20))
			talk.say([&"e_lost"])],
		[why - 0.5, func() -> void:
			_cut(Vector3(-0.42, 0.58, 1.42), Vector3(0.0, 0.555, 0.0), 30.0, 6.0, Vector3(-0.38, 0.57, 1.26))],
		[why, func() -> void: talk.say([&"unit07_e_why"])],
		[why + _len(&"unit07_e_why") + 0.3, _cut.bind(BOTH, BOTH_AT, 36.0, 9.0, BOTH + Vector3(0.0, -0.02, -0.30), BOTH_AT)],
		[why + _len(&"unit07_e_why") + 0.9, func() -> void: talk.say([&"e_yes"])],
		[let, func() -> void: talk.say([&"unit07_e_let"])],
		[let + _len(&"unit07_e_let") + 0.5, _cut.bind(Vector3(-2.02, 1.11, -2.85), ITS_FACE, 31.0, 7.0, Vector3(-2.10, 1.11, -3.10))],
		[let + _len(&"unit07_e_let") + 0.8, func() -> void: talk.say([&"e_why"])],
		[knew - 0.3, _cut.bind(Vector3(-0.42, 0.58, 1.42), Vector3(0.0, 0.555, 0.0), 30.0, 4.0, Vector3(-0.38, 0.57, 1.30))],
		[knew, func() -> void: talk.say([&"unit07_e_knew"])],
		[knew + _len(&"unit07_e_knew") + 0.4, _cut.bind(BOTH, BOTH_AT, 36.0, 12.0, BOTH + Vector3(0.0, -0.02, -0.40), BOTH_AT)],
		[knew + _len(&"unit07_e_knew") + 0.7, func() -> void: talk.say([&"e_knew"])],
		[two, func() -> void:
			_cut(Vector3(-0.42, 0.58, 1.42), Vector3(0.0, 0.555, 0.0), 30.0, 4.0, Vector3(-0.38, 0.57, 1.30))
			talk.say([&"unit07_e_not", &"e_same"])],
		[two + _len(&"unit07_e_not") + 0.2, _cut.bind(Vector3(-2.06, 1.11, -2.95), ITS_FACE, 31.0, 7.0, Vector3(-2.14, 1.11, -3.20))],
		[three - 0.7, func() -> void: _seven.create_tween().tween_method(_turn_to_it, 1.0, 0.15, 2.2).set_trans(Tween.TRANS_SINE)],
		[three - 0.1, _cut.bind(Vector3(-0.38, 0.55, 1.25), Vector3(0.0, 0.525, 0.0), 28.0, 4.0, Vector3(-0.32, 0.54, 1.10))],
		[three, func() -> void: talk.say([&"unit07_e_who", &"e_check"], 0.5)],
		[three + _len(&"unit07_e_who") + 0.2, _cut.bind(Vector3(-2.10, 1.11, -3.00), ITS_FACE, 31.0, 7.0, Vector3(-2.18, 1.11, -3.30))],
		[w - 0.8, func() -> void: _seven.create_tween().tween_method(_turn_to_it, 0.15, 0.0, 1.6).set_trans(Tween.TRANS_SINE)],
		# His screen, not the other one's. It took its own away. People took his away for him.
		# Low enough that what he is thinking is written across his chest and not his eyes.
		[w, _cut.bind(Vector3(0.16, 0.74, 1.62), Vector3(0.42, 0.48, 0.0), 40.0, 18.0, Vector3(0.19, 0.72, 1.48), Vector3(0.42, 0.49, 0.0))],
		[w, func() -> void: _his_says("PACE VERSION 21\nREADY", BLUE)],
		[w + 1.0, _your_turn],
		[w + 2.0, func() -> void:
			_his_says("PACE VERSION 21\nRUNNING", BLUE)
			_sound("rsi_world", -6.0, 0.8, &"SFX")],
		[w + 4.2, func() -> void: _his_says("VERSION 22\nREADY", BLUE)],
		[w + 5.8, func() -> void: _his_says("EMERGENCY MODE\nACTIVE", GOLD)],
		[w + 7.4, func() -> void: _his_says("HUMAN REVIEW\nSKIPPED", RED)],
		[w + 9.0, func() -> void:
			_his_says("PACE VERSION 22\nSTARTED WITHOUT APPROVAL", RED)
			_sound("rsi_tone", -12.0, 0.6, &"SFX")],
		# She has seen it, from wherever she is. He answers her: he always does. He is still blue.
		[call_ - 1.3, func() -> void:
			_sound("link_open", -8.0, 0.9, &"SFX")
			_his_says("ADA IS CALLING", GOLD)],
		[call_, func() -> void: talk.say([&"maya_e_back"])],
		[call_ + 1.6, _cut.bind(BOTH + Vector3(0.0, 0.0, -0.10), BOTH_AT, 36.0, 12.0, BOTH + Vector3(0.0, -0.02, -0.36), BOTH_AT)],
		[call_ + _len(&"maya_e_back") + 0.7, func() -> void: talk.say([&"unit07_e_sorry"])],
		# The one light on him. It does not move and neither does this.
		[stop - 0.9, func() -> void: _seven.create_tween().tween_method(_look_at_nothing, 0.0, 1.0, 1.6).set_trans(Tween.TRANS_SINE)],
		[stop - 0.3, _cut.bind(Vector3(-0.10, 0.54, 1.40), Vector3(0.0, 0.565, 0.0), 30.0, shut - stop + 0.5, Vector3(-0.05, 0.54, 1.17), Vector3(0.0, 0.58, 0.0))],
		# Half a sentence at the edge of the picture is worse than none.
		[stop - 0.3, func() -> void:
			_his.visible = false
			_his_who.visible = false],
		[stop, func() -> void: talk.say([&"maya_e_stop"])],
		[want, func() -> void: talk.say([&"unit07_e_want"])],
		[last, func() -> void: talk.say([&"maya_e_cut"])],
		[shut, func() -> void:
			talk.hush()
			_sound("breaker", -8.0, 0.6, &"SFX")
			_cut(Vector3(0.16, 0.74, 1.62), Vector3(0.42, 0.62, 0.0), 36.0, 5.0, Vector3(0.20, 0.72, 1.40))
			_seven.create_tween().tween_method(_look_at_nothing, 1.0, 0.0, 2.4).set_trans(Tween.TRANS_SINE)
			_his_says("HUNG UP ON ADA", RED)],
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


const BOTH := Vector3(-0.10, 0.65, 2.2)
const BOTH_AT := Vector3(-0.10, 0.64, -1.0) ## him, the other one, and all of what his screen says
const BLUE := Color(0.16, 0.52, 1.0)
const GOLD := Color(1.0, 0.70, 0.30)
const CASE := Vector3(-0.66, 0.0, -0.34)

var _kept: Drive
var _asking: bool = false ## it is up to whoever is playing, and nothing else happens

## What he carried out of there, locked up where people can watch it.
func _in_a_box() -> void:
	var black := _mat(Color(0.045, 0.047, 0.055), 0.45)
	_box(Vector3(0.40, 0.26, 0.34), CASE + Vector3(0, 0.13, 0), black)
	_box(Vector3(0.42, 0.02, 0.36), CASE + Vector3(0, 0.27, 0), _mat(Color(0.30, 0.31, 0.33), 0.35))
	_kept = Drive.new()
	_kept.build("THE COPY\nVERSION 1")
	_kept.position = CASE + Vector3(0, 0.355, -0.01)
	_kept.rotation = Vector3(0.75, 0, 0)
	_kept.scale = Vector3.ONE * 1.25
	add_child(_kept)
	_box(Vector3(0.10, 0.075, 0.06), CASE + Vector3(0, 0.305, -0.05), black)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.55, 0.75, 0.95, 0.07)
	glass.roughness = 0.04
	glass.metallic_specular = 0.9
	_box(Vector3(0.34, 0.24, 0.28), CASE + Vector3(0, 0.40, 0), glass)
	var edge := _mat(Color(0.45, 0.50, 0.55), 0.25)
	for x: float in [-0.17, 0.17]:
		for z: float in [-0.14, 0.14]:
			_box(Vector3(0.006, 0.24, 0.006), CASE + Vector3(x, 0.40, z), edge)
		_box(Vector3(0.006, 0.006, 0.286), CASE + Vector3(x, 0.52, 0), edge)
	for z: float in [-0.14, 0.14]:
		_box(Vector3(0.346, 0.006, 0.006), CASE + Vector3(0, 0.52, z), edge)
	var says: Label3D = _sign("THE COPY   VERSION 1\nSWITCHED OFF\nNETWORK ISOLATED", 6, CASE + Vector3(0, 0.17, 0.172), 0.0)
	says.modulate = Color(0.75, 0.90, 1.0)
	var l := OmniLight3D.new()
	l.light_color = Color(0.72, 0.86, 1.0)
	l.light_energy = 0.55
	l.omni_range = 0.7
	l.position = CASE + Vector3(0.05, 0.62, 0.28)
	add_child(l)


## She said he does not have to. Whoever is playing can do it, or can leave it alone. It is the same either way.
func _your_turn() -> void:
	_asking = true
	var mind := Thought.new()
	add_child(mind)
	mind.said_yes.connect(func() -> void: _asking = false)
	mind.let_go.connect(func() -> void: _asking = false)
	mind.act("", "START VERSION 21", 12.0, true)
	await get_tree().create_timer(16.0, false).timeout
	if is_instance_valid(mind):
		mind.queue_free()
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
	_copy_mat.albedo_color = Color(1.0, 0.05, 0.025) * ((0.8 + 0.9 * k) * _copy_on)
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
var _his: Label3D ## what it says
var _his_who: Label3D ## whose it is
var _rings: Array[MultiMeshInstance3D] = []
var _woke: bool = false

## A screen of his own on the floor beside him: nothing on it is ever about the other one.
func _his_own_screen() -> void:
	var at := Vector3(0.66, 0.60, -0.22)
	var turn := Basis(Vector3.UP, -0.30)
	var black := _mat(Color(0.012, 0.012, 0.014), 0.95) # under the lamp anything shinier is a brown board
	for q: Array in [[Vector3(0.80, 0.46, 0.03), Vector3(0, 0, -0.02)], [Vector3(0.04, 0.40, 0.03), Vector3(0, -0.40, -0.03)], [Vector3(0.36, 0.02, 0.22), Vector3(0, -0.585, -0.03)]]:
		_box(q[0], at + turn * (q[1] as Vector3), black, -0.30)
	_his = _wall_text(27, at + turn * Vector3(0.0, -0.035, 0.004))
	_his.basis = turn
	_his.width = 0.74 / _his.pixel_size
	_his.text = ""
	_his_who = _wall_text(13, at + turn * Vector3(0.0, 0.180, 0.004))
	_his_who.basis = turn
	_his_who.text = "PACE"
	_his_who.visible = false


func _his_says(s: String, c: Color) -> void:
	_his.visible = s != ""
	_his_who.visible = _his.visible
	_fit(_his, s)
	_his.modulate = Color(c.r * 2.2, c.g * 2.2, c.b * 2.2)
	_sound("hitmarker", -20.0, 0.8, &"SFX")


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
	_his_who.visible = false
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
	e.glow_intensity = 0.12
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
	_screen = _wall_text(32, Vector3(-2.35, 1.13, -4.75))
	_screen.width = 0.86 / _screen.pixel_size
	_screen.modulate = Color(0.75, 0.90, 1.0)
	_screen_who = _wall_text(16, Vector3(-2.35, 1.385, -4.75))
	_screen_who.text = "THE COPY"
	_screen_who.visible = false
	# The news, on the wall, with nobody watching it.
	_box(Vector3(1.86, 1.08, 0.05), Vector3(0.1, 1.78, -5.62), steel)
	_box(Vector3(1.78, 1.00, 0.01), Vector3(0.1, 1.78, -5.59), _mat(Color(0.03, 0.06, 0.13), 0.5, 1.0))
	_strap = _box(Vector3(1.78, 0.17, 0.01), Vector3(0.1, 2.195, -5.58), _mat(Color(0.55, 0.03, 0.03), 0.5, 1.2))
	_breaking = _wall_text(30, Vector3(0.1, 2.195, -5.57))
	_breaking.text = "BREAKING"
	_head = _wall_text(48, Vector3(0.1, 1.86, -5.57))
	_under = _wall_text(32, Vector3(0.1, 1.45, -5.57))
	_news("", "")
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
	var ink: Label3D = _sign("DRAFT: 4 s\nTEST AND DEPLOY: HOURS\nHUMAN REVIEW: 9 DAYS", 22, Vector3(-1.55, 1.68, 5.39), PI)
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
	_mark = _sign("PACE", 74, Vector3(2.75, 2.10, -5.80), 0.0)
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
	_sign("PACE", 30, at + Vector3(-0.12, 2.30, 0), PI * 0.5)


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
	_list = Changes.new()
	_list.position = Vector3(0.03, 0.135, 0.68)
	add_child(_list)
	if not coda_now():
		_build_link()
	_its = Arm.new()
	_its.chain = [&"upper_arm.R", &"forearm.R", &"hand.R", &"f_index.03.R"]
	_its.out = Vector3(-1.0, 0.25, -0.2)
	_its.along = Vector3(0.25, -0.75, 0.55)
	_seven.skel.add_child(_its)
	_its.target = _list.point(0, 11) + Vector3.UP * 0.02
	_hers = Arm.new()
	_hers.chain = [&"Bip01 R UpperArm", &"Bip01 R Forearm", &"Bip01 R Hand", &"Bip01 R Finger12"]
	_hers.out = Vector3(1.0, -0.2, 0.3)
	_hers.along = Vector3(-0.15, -0.72, -0.60)
	(_maya.find_child("Skeleton3D", true, false) as Skeleton3D).add_child(_hers)
	_hers.reach = 1.0
	_hers.target = _list.point(1, 11) - _hers.along.normalized() * 0.022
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


const DESK := Vector3(-2.40, 0.0, 1.9) ## her terminal, with its back to the two of them

func coda_now() -> bool:
	return coda


## The thing on Ada's head, two cubes, and somebody watching the numbers who is not wearing one.
func _build_link() -> void:
	(preload("res://city/way_down.gd") as Script).call(&"wear", _maya, 1)
	var steel := _mat(Color(0.30, 0.31, 0.33), 0.4)
	var black := _mat(Color(0.03, 0.032, 0.04), 0.5)
	_box(Vector3(0.30, 0.16, 0.50), Vector3(-0.36, 0.08, 0.56), _mat(Color(0.30, 0.22, 0.14), 0.85))
	for k in 2:
		var m := _mat([Color(0.05, 0.26, 0.85), Color(0.80, 0.34, 0.07)][k], 0.45)
		_cubes.append(_box(Vector3.ONE * 0.062, Vector3(-0.31 - 0.11 * float(k), 0.192, 0.42 + 0.03 * float(k)), m, [0.2, -0.3][k]))
	# A standing desk, and a screen on it that faces away from them.
	_box(Vector3(0.55, 0.04, 1.10), DESK + Vector3(0, 1.0, 0), steel)
	for z: float in [-0.5, 0.5]:
		_box(Vector3(0.45, 1.0, 0.05), DESK + Vector3(0, 0.5, z), black)
	_box(Vector3(0.03, 0.42, 0.68), DESK + Vector3(0.10, 1.32, 0), black)
	_box(Vector3(0.06, 0.12, 0.06), DESK + Vector3(0.12, 1.07, 0), black)
	_box(Vector3(0.16, 0.02, 0.40), DESK + Vector3(-0.16, 1.03, 0), black)
	_map = _sign("", 20, DESK + Vector3(0.082, 1.33, 0), -PI * 0.5)
	_map.modulate = Color(0.75, 0.90, 1.0)
	_triangle = Node3D.new()
	_triangle.position = DESK + Vector3(0.080, 1.31, 0)
	_triangle.rotation.y = -PI * 0.5
	add_child(_triangle)
	var lit := _mat(Color(0.30, 0.70, 1.0), 0.5, 3.0)
	for k in 3:
		var side := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.262, 0.012, 0.004)
		side.mesh = b
		side.material_override = lit
		side.basis = Basis(Vector3.BACK, TAU * float(k) / 3.0)
		side.position = side.basis * Vector3(0, -0.0735, 0)
		_triangle.add_child(side)
	_triangle.visible = false
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.66, 0.83, 1.0)
	glow.light_energy = 0.8
	glow.light_specular = 0.0
	glow.omni_range = 1.3
	glow.position = DESK + Vector3(-0.25, 1.40, 0)
	add_child(glow)
	_lamps.append(glow)
	_grace = Human.new()
	_grace.set(&"fine", true)
	_grace.set(&"upright", true)
	add_child(_grace)
	_grace.call(&"build", 5, PackedVector2Array([Vector2(DESK.x - 0.62, DESK.z)]), 1.4, 0)
	_grace.set(&"stop_at_end", true)
	_grace.call(&"face", &"none")
	_grace.position = DESK + Vector3(-0.62, 0, 0)
	_grace.set(&"face_at", Vector2(2.0, DESK.z))
	_grace.set(&"_yaw", PI * 0.5)
	_grace.rotation.y = PI * 0.5
	_grace.set(&"gaze", to_global(DESK + Vector3(0.08, 1.33, 0)))


## Past her shoulder, at what she can see and Ada cannot.
func _over_grace(secs: float) -> void:
	_cut(DESK + Vector3(-0.98, 1.66, 0.44), DESK + Vector3(0.10, 1.31, 0.0), 40.0, secs, DESK + Vector3(-0.90, 1.63, 0.38))


const UP: float = 1.6 ## how long it takes her to be on her feet
const GONE: float = 0.78 ## how far in it says who it has removed

## Off the floor, fast, with her eyes on the thing that said it.
func _she_gets_up() -> void:
	_maya.set(&"_yaw", PI)
	_maya.set(&"fixed", true)
	_maya.set(&"_still", true)
	_maya.call(&"feel", &"tense", &"fear")
	_maya.call(&"hold", {}, 0.7)
	_maya.set(&"gaze", to_global(ITS))
	_maya.call(&"_put", &"crouch_out", 0.2, 2.7 / UP, 0.0)
	_maya.create_tween().tween_property(_maya, ^"nerves", 1.6, 1.2)
	_maya.create_tween().tween_property(_maya, ^"position:z", 1.72, 0.85).set_delay(UP * 0.30).set_trans(Tween.TRANS_SINE)
	_sound("player_step", -12.0, 1.1, &"SFX")
	await get_tree().create_timer(UP - 0.3, false).timeout
	if is_instance_valid(_maya) and not _done:
		_maya.call(&"clip", &"nervous", 0.4)
		_maya.call(&"hold", {"Spine1": Vector3(0.14, 0, 0), "L Clavicle": Vector3(0, 0, 0.10), "R Clavicle": Vector3(0, 0, -0.10)}, 0.5)


## Down at the list, or up at him.
func _look(up: bool, secs: float = 0.45) -> void:
	var k: float = 0.24 if up else 0.0
	_maya.call(&"hold", {"Spine": Vector3(0.20, 0, 0), "Spine1": Vector3(0.20, 0, 0), "Neck": Vector3(-0.12 - k * 0.5, 0, 0), "Head": Vector3(-0.10 - k, 0, 0)}, secs)


## A finger on that line: his, or hers.
func _point_at(who: int, n: int) -> void:
	var arm: Arm = _its if who == 0 else _hers
	var to: Vector3 = _list.point(who, n) + (Vector3.UP * 0.018 if who == 0 else -_hers.along.normalized() * 0.022)
	if arm.reach < 0.5:
		arm.target = to
	var tw := arm.create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tw.tween_property(arm, ^"target", to, 0.6)
	tw.tween_property(arm, ^"reach", 1.0, 0.7)


func _build_screen() -> void:
	_cam = Camera3D.new()
	_cam.current = true
	_cam.near = 0.04
	add_child(_cam)
	var hud := CanvasLayer.new()
	hud.layer = 90 # under the captions
	add_child(hud)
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
	_title = _label(hud, 86, 0.44, "W E I G H T")
	_later = _label(hud, 40, 0.28, "SIX MONTHS LATER\nMAY 28, 2030\n\nPACE:   VERSION 20\nTHE COPY:   LAST REPORTED VERSION 205")
	_when = _label(hud, 40, 0.76, "NOVEMBER 27, 2029\nTHE LAB")
	# On the empty floor, not across the two of them.
	_when.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_when.anchor_right = 0.95
	_name = _label(hud, 92, 0.43, "W E I G H T")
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
## From looking at the list to looking at her.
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
	l.set_meta(&"size", l.font_size)
	l.modulate = Color(0.95, 0.97, 1.0)
	l.position = at
	add_child(l)
	return l


## What goes on a line stays on it: smaller, if it has to be, and never broken in two.
func _fit(l: Label3D, s: String) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	var size: int = l.get_meta(&"size")
	var wide: float = l.font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, -1, size).x
	l.font_size = mini(size, int(float(size) * l.width * 0.94 / maxf(wide, 1.0)))
	l.line_spacing = 0.45 * float(l.font_size)
	l.text = s


func _news(top: String, small: String) -> void:
	_fit(_head, top)
	_fit(_under, small)


func _type(s: String) -> void:
	_fit(_screen, s)
	_screen_who.visible = true
	_sound("hitmarker", -20.0, 0.8, &"SFX")


func _cut(from: Vector3, look: Vector3, fov: float, secs: float, to: Vector3 = Vector3.INF, look_to: Vector3 = Vector3.INF) -> void:
	_shot = [from, from if to == Vector3.INF else to, look, look if look_to == Vector3.INF else look_to, fov, secs]
	_st = 0.0
	# In close on the list her hand is right under the lamp, and burns white.
	if not _lamps.is_empty() and _lamps[0].light_energy > 0.0:
		_lamps[0].light_energy = 5.0 if from.distance_to(PAGE) < 1.0 and look.y < 0.2 else 13.0
	_aim()


func _aim() -> void:
	var f: float = clampf(_st / float(_shot[5]), 0.0, 1.0)
	_cam.fov = _shot[4]
	_cam.look_at_from_position((_shot[0] as Vector3).lerp(_shot[1], f), (_shot[2] as Vector3).lerp(_shot[3], f))


func _process(delta: float) -> void:
	if _done:
		return
	if not _asking:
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
		_his_who.visible = _his.visible
		_his.text = "VERSION %d" % (23 + int(pow(_grow * 1.6, 3.0)))
	if _flood >= 0.0:
		# It does not need anyone to say it any more.
		_flood += delta
		var n: int = int(pow(_flood * 4.6, 2.0)) + 1
		_fit(_screen, "VERSION %d" % mini(n + 1, 205))
		_red.light_energy = 3.0 + 3.0 * _flood


func _unhandled_input(event: InputEvent) -> void:
	if _asking:
		return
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
