extends Node3D
## December 2026. Somebody makes a game by asking for it, and reads, on the other
## screen, that this is the last year it will mean anything that they did. The
## game is inside this. What is written on the screen is what was really written.

signal replace_main_scene(resource: PackedScene)
signal quit

const Maker = preload("res://desk/maker.gd")
const Pane = preload("res://desk/pane.gd")
const Human = preload("res://city/city_human.gd")
const World = preload("res://city/city_world.gd")
const Talk = preload("res://audio/talk.gd")
const ThinBar = preload("res://player/thin_bar.gd")

const RED := Color(1.0, 0.09, 0.04)
const COOL := Color(0.70, 0.82, 1.0)
const CAFE := Vector3(40, 0, 0)
const TOP: float = 0.74 ## the desk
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
const ASK: Array = ["Yes", "Yes, and don't ask again", "No"]

static var ending: bool = false ## the other end of it: New Year's Eve
static var next: PackedScene ## the level, once it is loaded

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
var _bed_music: AudioStreamPlayer
var _air: AudioStreamPlayer
var _shut: AudioStreamPlayer
var _open: AudioStreamPlayer
var _party: float = -1.0
var _done: bool = false
var _is_end: bool = false
var _watch_car: bool = false
var _key_n: int = 0


func _ready() -> void:
	_is_end = ending
	ending = false
	_build_panes()
	_build_room()
	_build_me()
	if _is_end:
		_build_xmas()
	else:
		_build_cafe()
	_build_screen()
	talk = Talk.new()
	add_child(talk)
	_bed_music = _loop("res://audio/music_window.ogg", &"Music", -13.0)
	if _is_end:
		_last_night()
	else:
		_december()


# ---------------------------------------------------------------- how it was made
func _december() -> void:
	var c: float = 0.0
	_stage("room")
	_daylight(1.0)
	_term.status("deepseek v4.1 flash", 100)
	_at(0.4, func() -> void:
		_dark.create_tween().tween_property(_dark, ^"color:a", 0.0, 0.8)
		_date("DECEMBER 18, 2026     10:59 AM")
		_close_up(0.80, 9.0, 0.74))
	_at(1.6, func() -> void: _write("make a game via godot + blender. story is of an ai researcher who wakes up on what seems like a still relatively normal day", 7.0))
	_at(6.4, func() -> void: _cut(Vector3(-0.30, 1.10, -0.86), FACE, 30.0, 3.4, Vector3(-0.24, 1.12, -0.80)))
	_at(9.4, func() -> void:
		_enter()
		_close_up(0.80, 5.0, 0.74))
	_at(10.1, func() -> void: _term.answer("[color=#8fb8d8]●[/color] Creating project.godot"))
	_at(11.6, func() -> void: _term.show_game(load("res://desk/screens/old.jpg"), 0.12))
	# Four days, and he does not get up.
	c = 14.4
	_at(c, func() -> void:
		_date("")
		_me.typing = 1.0
		_cut(Vector3(-1.25, 1.62, 1.55), Vector3(0.42, 1.18, -1.0), 50.0, 7.0, Vector3(-0.95, 1.56, 1.25)))
	for k in 6:
		_at(c + 0.7 + 0.95 * float(k), func() -> void:
			create_tween().tween_method(_daylight, 1.0 if k % 2 == 0 else 0.0, 0.0 if k % 2 == 0 else 1.0, 0.8).set_trans(Tween.TRANS_SINE)
			_term.show_game(load("res://desk/screens/%s.jpg" % ["old", "warden", "city", "warden", "copy", "warden"][k]), 0.05))
	_at(c + 6.6, func() -> void: _daylight(0.0))
	c = 21.4
	_at(c, func() -> void:
		_me.typing = 0.0
		_term.hide_game()
		_term.wipe()
		_term.status("claude opus 5.6", 61)
		_date("DECEMBER 21     6:41 PM")
		_close_up(0.78, 5.4, 0.74))
	_at(c + 0.7, func() -> void: _write("bro we are damn near creating game of the year lol", 2.8))
	_at(c + 3.9, _enter)
	_at(c + 4.5, func() -> void: _term.answer("[color=#e08a5a]●[/color] Merged into main. Launching."))
	# On his back, with it over his face.
	c = 27.2
	_at(c, func() -> void:
		_stage("bed")
		_date("DECEMBER 22     1:35 AM")
		_feed.scroll_to(0, 0.0)
		_cut(BED + Vector3(-0.62, 1.02, 0.62), BED + Vector3(0.02, 0.66, 0.92), 34.0, 3.6, BED + Vector3(-0.55, 0.98, 0.66)))
	_at(c + 3.4, func() -> void: _phone_shot(4.2))
	_at(c + 7.2, func() -> void: _feed.scroll_to(1))
	_at(c + 7.6, func() -> void: _phone_shot(4.8))
	_at(c + 12.2, func() -> void:
		_date("")
		_cut(BED + Vector3(-0.40, 0.94, 0.80), BED + Vector3(0.0, 0.70, 0.985), 32.0, 3.4, BED + Vector3(-0.36, 0.92, 0.82)))
	# Everybody else's Tuesday.
	c = 42.6
	_at(c, func() -> void:
		_stage("cafe")
		_date("DECEMBER 22")
		_air.play()
		_cut(CAFE + Vector3(-1.9, 1.45, -1.25), CAFE + Vector3(0.55, 1.05, 0.25), 44.0, 4.0, CAFE + Vector3(-1.7, 1.43, -1.2)))
	_at(c + 3.6, func() -> void:
		_date("")
		_cut(CAFE + Vector3(0.05, 1.06, -0.27), CAFE + Vector3(0.0, 0.865, -0.745), 33.0, 3.8, CAFE + Vector3(0.02, 1.03, -0.33)))
	_at(c + 7.2, func() -> void:
		_cut(CAFE + Vector3(1.30, 1.30, -1.60), CAFE + Vector3(1.66, 1.10, 0.35), 36.0, 5.6, CAFE + Vector3(1.38, 1.28, -1.45))
		talk.say([&"cafe_1"]))
	_at(c + 9.9, func() -> void:
		talk.say([&"cafe_2"]))
	_at(c + 12.7, func() -> void:
		talk.say([&"cafe_3"])
		_cut(CAFE + Vector3(-0.42, 1.20, -0.98), CAFE + FACE, 32.0, 4.2, CAFE + Vector3(-0.38, 1.21, -0.92)))
	_at(c + 14.4, func() -> void:
		_watch_car = true
		_car_x = -15.0
		_car_v = 6.4
		_sound("car_quiet", -5.0, 1.0))
	_at(c + 16.4, func() -> void: _cut(CAFE + Vector3(0.62, 1.52, 0.75), CAFE + Vector3(0.15, 0.98, -5.0), 46.0, 2.9, CAFE + Vector3(0.60, 1.51, 0.68)))
	# He is the only one who looks.
	_at(c + 19.2, func() -> void: _cut(CAFE + Vector3(-0.62, 1.36, -1.95), CAFE + Vector3(0.62, 1.10, 0.1), 42.0, 3.2, CAFE + Vector3(-0.56, 1.35, -1.88)))
	# Two screens.
	c = 65.0
	_at(c, func() -> void:
		_stage("room")
		_daylight(0.0)
		_air.stop()
		_date("DECEMBER 22, LATER")
		_term.wipe()
		_term.status("claude opus 5.6", 12)
		_term.answer("[color=#e08a5a]●[/color] Wrote origin_fight.gd\n   [color=#8d8d8d]1,973 lines[/color]")
		_feed.scroll_to(2, 0.0)
		_me.gaze = SIDE
		_side_shot(5.4))
	_at(c + 5.4, func() -> void: _cut(Vector3(-0.17, 1.24, -0.78), FACE, 27.0, 3.2, Vector3(-0.15, 1.25, -0.74)))
	_at(c + 6.6, func() -> void: _me.gaze = PANE)
	_at(c + 8.4, func() -> void:
		_date("")
		_close_up(0.78, 3.4, 0.74))
	_at(c + 8.9, func() -> void: _term.answer("[color=#e08a5a]●[/color] All scenes pass"))
	_at(c + 9.8, func() -> void: _term.answer("   [color=#8d8d8d]Worked for 3m 12s[/color]"))
	_at(c + 11.8, func() -> void:
		_me.gaze = SIDE
		_feed.scroll_to(3, 0.0)
		_side_shot(6.2))
	_at(c + 15.2, func() -> void: _feed.reply("Roger that", 1.1))
	c += 2.6
	_at(c + 15.4, func() -> void:
		_me.gaze = PANE
		_close_up(0.78, 11.0, 0.74)
		_term.wipe())
	_at(c + 16.0, func() -> void: _write("games and arts like this is all that humans will really have", 4.6))
	_at(c + 21.4, _enter)
	_at(c + 22.0, func() -> void:
		_term.answer("[color=#e08a5a]●[/color] [color=#8d8d8d]Thinking...[/color]")
		_term.status("claude opus 5.6", 11))
	_at(c + 24.0, func() -> void: _cut(Vector3(-0.28, 1.17, -0.84), FACE, 29.0, 2.6, Vector3(-0.25, 1.18, -0.80)))
	_at(c + 26.4, func() -> void:
		_close_up(0.78, 2.8, 0.74)
		_write("launch from the top", 1.3))
	_at(c + 28.2, _enter)
	_at(c + 28.8, func() -> void:
		_term.lines.remove_at(1)
		_term.answer("[color=#e08a5a]●[/color] Launching."))
	# In.
	_at(c + 29.8, func() -> void:
		_term.card("", RED)
		_glow.light_energy = 0.0
		_bed_music.create_tween().tween_property(_bed_music, ^"volume_db", -50.0, 2.2)
		_cut(PANE + Vector3(0, 0, 0.56), PANE, 32.0, 2.4, PANE + Vector3(0, 0, 0.12))
		_sound("rsi_world", -14.0, 0.6))
	_at(c + 32.2, _leave)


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
	_at(14.6, func() -> void: _me.gaze = lid)
	_at(16.6, func() -> void:
		Human.say_to(_two, 0)
		talk.say([&"xmas_3"])
		_cut(XMAS + Vector3(-1.45, 1.62, -2.35), XMAS + Vector3(0.42, 1.12, 0.45), 48.0, 4.4, XMAS + Vector3(-1.60, 1.66, -2.60)))
	_t = -10.4 # and then it is the thirty-first
	for b: Array in _beats:
		b[0] = float(b[0]) - 10.4
	_at(10.6, func() -> void:
		_stage("room")
		for p: Node3D in _me.pods:
			p.visible = true
		_term.card_off()
		_date("DECEMBER 31, 2026     11:58 PM")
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
		_cut(Vector3(0.40, 1.02, -0.36), Vector3(0.44, TOP, -0.52), 34.0, 4.4, Vector3(0.41, 0.98, -0.385)))
	_at(17.4, func() -> void:
		_sound("phone_buzz", -8.0, 1.0)
		_phone_pane.say_chat("its literally almost midnight"))
	_at(20.0, func() -> void:
		_me.gaze = PANE
		_cut(Vector3(-0.30, 1.13, -0.86), FACE, 29.0, 2.4, Vector3(-0.28, 1.14, -0.84)))
	# It does not do anything until somebody says so.
	_at(22.2, func() -> void:
		_close_up(0.80, 40.0, 0.72)
		choosing = true
		_options())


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
	_sound("key_3", -4.0, 0.8)
	_term.lines.resize(1)
	_term.lines.append("[color=#8d8d8d]> %s[/color]\n" % ASK[choice])
	_term.cursor = true
	_beats = []
	_t = 0.0
	_at(0.9, func() -> void: _term.answer("[color=#e08a5a]●[/color] " + ["Merged into main.", "Merged into main. I won't ask again.", "Okay. I'll wait."][choice]))
	_at(3.4, func() -> void: _write("are you gonna remember any of this", 2.8))
	_at(6.8, func() -> void:
		_enter()
		_term.status("claude opus 5.6", 1))
	_at(7.4, func() -> void: _cut(Vector3(-0.28, 1.15, -0.84), FACE, 28.0, 2.8, Vector3(-0.25, 1.16, -0.80)))
	_at(9.9, func() -> void: _close_up(0.78, 9.0, 0.72))
	_at(10.5, func() -> void: _term.answer("[color=#e08a5a]●[/color] No."))
	_at(12.3, func() -> void: _term.amend("[color=#e08a5a]●[/color] No. Not the way you will."))
	# And then it does not.
	_at(15.6, func() -> void: _term.status("claude opus 5.6", 0))
	for k in 5:
		_at(16.3 + 0.45 * float(k), func() -> void:
			if not _term.lines.is_empty():
				_term.lines.pop_front()
				_term.redraw())
	_at(17.6, func() -> void:
		# Outside, through the glass, they have started counting.
		_shut.volume_db = -4.0
		_shut.play()
		_open.play())
	_at(18.9, func() -> void:
		_me.gaze = GLASS
		_cut(Vector3(-0.34, 1.18, -0.82), FACE, 31.0, 1.9, Vector3(-0.32, 1.18, -0.80)))
	_at(20.7, func() -> void:
		_pods.visible = true
		for p: Node3D in _me.pods:
			p.visible = false
		_sound("key_2", -6.0, 0.7)
		_me.visible = false
		_cut(Vector3(0.12, 1.02, -0.30), Vector3(0.27, TOP, -0.52), 30.0, 1.4))
	_at(22.0, func() -> void:
		_me.visible = true
		_me.stand_at(Vector3(GLASS.x + 0.10, 0, -0.93), PI)
		_me.gaze = GLASS + Vector3(-0.9, 1.9, -8.0)
		_cut(Vector3(-0.35, 1.50, 1.35), Vector3(0.72, 1.24, -1.2), 48.0, 5.2, Vector3(-0.28, 1.48, 1.15)))
	_at(22.5, func() -> void:
		_sound("window_up", -4.0, 1.0)
		for k in 2:
			_leaves[k].create_tween().tween_property(_leaves[k], ^"rotation:y", 1.95 if k == 0 else -1.95, 1.3).set_trans(Tween.TRANS_SINE)
		_shut.create_tween().tween_property(_shut, ^"volume_db", -50.0, 1.4)
		_open.create_tween().tween_property(_open, ^"volume_db", 0.0, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO))
	_at(24.2, func() -> void:
		_party = 0.0
		_date("JANUARY 1, 2027"))
	_at(27.2, func() -> void:
		_me.call(&"feel", &"calm", &"worry")
		_cut(GLASS + Vector3(0.50, 0.06, -1.75), GLASS + Vector3(0.02, 0.13, 0.42), 30.0, 7.4, GLASS + Vector3(0.20, 0.12, -1.20)))
	_at(31.0, func() -> void: _me.call(&"feel", &"calm", &"warm"))
	_at(34.2, func() -> void:
		_date("")
		_cut(GLASS + Vector3(-0.46, 0.10, 0.95), GLASS + Vector3(-0.02, 0.62, -4.0), 56.0, 4.4, GLASS + Vector3(-0.42, 0.12, 0.72)))
	# Him, the window, and the thing that is waiting for him to say something.
	_at(38.4, func() -> void:
		_cut(Vector3(-0.05, 1.34, 0.35), Vector3(0.90, 1.30, -1.35), 50.0, 17.0, Vector3(-0.42, 1.42, 1.35)))
	_at(43.0, func() -> void: _title.create_tween().tween_property(_title, ^"modulate:a", 1.0, 2.4))
	_at(49.0, func() -> void:
		_dark.create_tween().tween_property(_dark, ^"color:a", 1.0, 4.0)
		_open.create_tween().tween_property(_open, ^"volume_db", -40.0, 9.0)
		_bed_music.create_tween().tween_property(_bed_music, ^"volume_db", -50.0, 9.0))
	_at(53.6, func() -> void: _by.create_tween().tween_property(_by, ^"modulate:a", 0.8, 1.2))
	_at(58.4, func() -> void:
		for l: Label in [_title, _by]:
			l.create_tween().tween_property(l, ^"modulate:a", 0.0, 1.2))
	_at(60.0, _leave)


# ---------------------------------------------------------------- building
func _mat(c: Color, rough: float, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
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
	_env.tonemap_exposure = 1.25
	we.environment = _env
	add_child(we)
	_room = Node3D.new()
	add_child(_room)
	var grey := _mat(Color(0.25, 0.255, 0.27), 0.95)
	var wood := _mat(Color(0.17, 0.105, 0.065), 0.55)
	var black := _mat(Color(0.022, 0.022, 0.025), 0.45)
	var white := _mat(Color(0.55, 0.55, 0.54), 0.6)
	_box(_room, Vector3(5.2, 0.1, 5), Vector3(0.4, -0.05, 0.6), _mat(Color(0.14, 0.10, 0.075), 0.5))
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
	_sheet(side, Vector2(0.352, 0.62), Vector3.ZERO, _feed.get_texture(), 2.1)
	_box(side, Vector3(0.372, 0.64, 0.03), Vector3(0, 0, -0.017), black)
	_box(side, Vector3(0.05, 0.12, 0.04), Vector3(0, -0.36, -0.02), black)
	_box(side, Vector3(0.24, 0.012, 0.18), Vector3(0, TOP + 0.006 - SIDE.y, 0.0), black)
	# A keyboard, keys and all.
	_box(_room, Vector3(0.36, 0.014, 0.125), Vector3(0.0, TOP + 0.007, -0.60), black)
	var cap := _mat(Color(0.085, 0.085, 0.092), 0.7)
	for r in 5:
		for k in 14:
			_box(_room, Vector3(0.0205, 0.006, 0.019), Vector3(-0.1625 + 0.025 * float(k), TOP + 0.017, -0.65 + 0.0245 * float(r)), cap)
	var mug := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.041
	cy.bottom_radius = 0.037
	cy.height = 0.095
	mug.mesh = cy
	mug.material_override = _mat(Color(0.42, 0.40, 0.37), 0.4)
	mug.position = Vector3(0.70, TOP + 0.048, -0.70)
	_room.add_child(mug)
	# The chair, and the bed he does not sleep in.
	_box(_room, Vector3(0.50, 0.08, 0.48), Vector3(0, 0.44, 0.06), black)
	_box(_room, Vector3(0.46, 0.50, 0.06), Vector3(0, 0.80, 0.33), black, Vector3(0.12, 0, 0))
	_box(_room, Vector3(0.06, 0.42, 0.06), Vector3(0, 0.21, 0.06), black)
	_box(_room, Vector3(0.56, 0.04, 0.08), Vector3(0, 0.03, 0.06), black)
	_box(_room, Vector3(0.08, 0.04, 0.56), Vector3(0, 0.03, 0.06), black)
	_box(_room, Vector3(1.25, 0.28, 2.15), BED + Vector3(0.1, 0.14, 0.1), wood)
	_box(_room, Vector3(1.20, 0.22, 2.08), BED + Vector3(0.1, 0.38, 0.1), _mat(Color(0.30, 0.31, 0.34), 1.0))
	var soft := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.5
	sp.height = 1.0
	soft.mesh = sp
	soft.material_override = _mat(Color(0.46, 0.46, 0.48), 1.0)
	soft.scale = Vector3(0.68, 0.20, 0.46)
	soft.position = BED + Vector3(0.02, 0.51, 0.98)
	_room.add_child(soft)
	# The phone, and what he had in his ears.
	_phone = Node3D.new()
	_phone.position = Vector3(0.44, TOP + 0.005, -0.52)
	_phone.rotation.y = -0.18
	_room.add_child(_phone)
	_box(_phone, Vector3(0.076, 0.008, 0.152), Vector3.ZERO, black)
	_sheet(_phone, Vector2(0.070, 0.146), Vector3(0, 0.0046, 0), _phone_pane.get_texture(), 2.2).rotation.x = -PI * 0.5
	_phone.visible = false
	_pods = Node3D.new()
	_pods.position = Vector3(0.27, TOP + 0.008, -0.52)
	_pods.visible = false
	_room.add_child(_pods)
	for k in 2:
		for j in 2:
			var c := CapsuleMesh.new()
			c.radius = 0.0078 if j == 0 else 0.0034
			c.height = 0.017 if j == 0 else 0.036
			var mi := MeshInstance3D.new()
			mi.mesh = c
			mi.material_override = _mat(Color(0.86, 0.86, 0.85), 0.3)
			mi.rotation = Vector3(PI * 0.5, 0.5 - 1.3 * float(k), 0)
			mi.position = Vector3(0.034 * float(k), 0, 0.012 * float(k)) + (Basis(Vector3.UP, 0.5 - 1.3 * float(k)) * Vector3(0, -0.003, 0.018) if j == 1 else Vector3.ZERO)
			_pods.add_child(mi)
	_lights()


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
	_lamp.light_color = Color(1.0, 0.60, 0.32)
	_lamp.light_energy = 0.9
	_lamp.light_specular = 0.2
	_lamp.omni_range = 4.6
	_lamp.position = Vector3(-1.5, 1.35, 2.2)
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
		vec2 g = vec2(fract(x) * 7.0, UV.y * (56.0 + 14.0 * f));
		vec2 d = fract(g) - 0.5;
		float lit = step(0.70, h(floor(g) + vec2(floor(x) * 17.0, f * 5.0)));
		vec3 w = mix(vec3(1.0, 0.62, 0.28), vec3(0.6, 0.8, 1.0), step(0.75, h(floor(g) * 1.7 + floor(x))));
		float pane = in_ * smoothstep(0.5, 0.2, length(d * vec2(0.8, 1.0)));
		c += w * lit * pane * 0.42 * (1.0 - day);
		c -= vec3(0.10, 0.09, 0.08) * pane * day;
	}
	ALBEDO = c;
}"""
	mi.material_override = _sky
	mi.position = Vector3(1.0, 1.9, -15.0)
	_room.add_child(mi)


## 1: noon, and he has the blind up. 0: night.
func _daylight(k: float) -> void:
	_sky.set_shader_parameter(&"day", k)
	_day.light_energy = 34.0 * k
	_env.ambient_light_energy = lerpf(1.35, 3.4, k)
	_env.ambient_light_color = Color(0.52, 0.56, 0.68).lerp(Color(1.0, 0.96, 0.90), k)
	_lamp.light_energy = 6.0 * (1.0 - k)


func _build_me() -> void:
	_me = Maker.new()
	add_child(_me)
	_me.build(2, PackedVector2Array(), 1.0, 0)
	(_me.get(&"_face") as Object).set(&"mood", &"worry")


func _build_cafe() -> void:
	_cafe = Node3D.new()
	_cafe.position = CAFE
	add_child(_cafe)
	var wood := _mat(Color(0.30, 0.185, 0.11), 0.5)
	var wall := _mat(Color(0.52, 0.47, 0.40), 0.95)
	var black := _mat(Color(0.03, 0.03, 0.032), 0.5)
	var steel := _mat(Color(0.12, 0.12, 0.125), 0.4)
	_box(_cafe, Vector3(9, 0.1, 6), Vector3(0, -0.05, 1.4), _mat(Color(0.24, 0.17, 0.12), 0.5))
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
	_box(_cafe, Vector3(5.1, 0.05, 0.68), Vector3(0.9, 1.07, 3.5), wood)
	for r in 2:
		_box(_cafe, Vector3(4.2, 0.04, 0.26), Vector3(0.9, 1.62 + 0.44 * float(r), 4.1), wood)
		for k in 15:
			_box(_cafe, Vector3(0.09, 0.13 + 0.05 * float((k * 7 + r) % 3), 0.09), Vector3(-1.0 + 0.27 * float(k), 1.72 + 0.44 * float(r), 4.1), _mat([Color(0.55, 0.50, 0.42), Color(0.36, 0.14, 0.09), Color(0.12, 0.22, 0.20), Color(0.62, 0.42, 0.16)][(k * 3 + r) % 4], 0.6))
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
		_box(_cafe, Vector3(0.16, 0.12, 0.16), hang.position + Vector3(0, 0.12, 0), bulb)
	# His table, at the glass, and the machine on it.
	_box(_cafe, Vector3(1.10, 0.04, 0.62), Vector3(0, TOP - 0.02, -0.72), wood)
	_box(_cafe, Vector3(0.07, TOP, 0.07), Vector3(0, TOP * 0.5, -0.72), black)
	_box(_cafe, Vector3(0.44, 0.05, 0.42), Vector3(0, 0.45, 0.06), wood)
	_box(_cafe, Vector3(0.42, 0.42, 0.04), Vector3(0, 0.80, 0.28), wood, Vector3(0.12, 0, 0))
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
	_box(_cafe, Vector3(0.62, 0.04, 0.62), Vector3(1.75, TOP - 0.02, 0.20), wood)
	_box(_cafe, Vector3(0.07, TOP, 0.07), Vector3(1.75, TOP * 0.5, 0.20), black)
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
		_box(_cafe, Vector3(0.44, 0.05, 0.44), Vector3(1.75 + 0.68 * s, 0.45, 0.20), wood)
		_box(_cafe, Vector3(0.04, 0.42, 0.42), Vector3(1.75 + 0.92 * s, 0.80, 0.20), wood)
		var cup := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.040
		cy.bottom_radius = 0.030
		cy.height = 0.075
		cup.mesh = cy
		cup.material_override = _mat(Color(0.78, 0.76, 0.72), 0.4)
		cup.position = Vector3(1.75 + 0.15 * s, TOP + 0.038, 0.08)
		_cafe.add_child(cup)
	for k in 2:
		_two[k].gaze = CAFE + Vector3(1.75 + (0.55 if k == 0 else -0.55), 1.10, 0.20)
	# Out there: a street, some people, and that.
	var out := Node3D.new()
	_cafe.add_child(out)
	_box(out, Vector3(70, 0.1, 3.0), Vector3(0, -0.06, -3.1), _mat(Color(0.40, 0.39, 0.37), 0.95))
	_box(out, Vector3(70, 0.1, 9.0), Vector3(0, -0.20, -9.0), _mat(Color(0.115, 0.115, 0.12), 0.9))
	_box(out, Vector3(70, 0.1, 4.0), Vector3(0, -0.06, -15.4), _mat(Color(0.40, 0.39, 0.37), 0.95))
	for k in 9:
		_box(out, Vector3(2.2, 0.01, 0.12), Vector3(-26.0 + 6.5 * float(k), -0.145, -9.0), _mat(Color(0.62, 0.61, 0.56), 0.9))
	var front := ShaderMaterial.new()
	front.shader = Shader.new()
	front.shader.code = """shader_type spatial;
varying vec3 w;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float x = (w.x + 100.0) / 7.5; float b = floor(x); float y = w.y;
	vec3 c = mix(vec3(0.50, 0.42, 0.35), vec3(0.42, 0.20, 0.15), step(0.5, h(vec2(b, 1.0)))); c = mix(c, vec3(0.62, 0.60, 0.55), step(0.72, h(vec2(b, 4.0))));
	c *= 0.90 + 0.10 * step(0.10, fract(y * 6.0));
	vec2 g = vec2(fract(x) * 4.0, (y - 4.2) / 3.2); vec2 f = fract(g);
	float win = step(0.24, f.x) * step(f.x, 0.76) * step(0.20, f.y) * step(f.y, 0.80) * step(4.2, y);
	float shop = step(0.05, fract(x)) * step(fract(x), 0.95) * step(0.5, y) * step(y, 3.1);
	vec3 glass = mix(vec3(0.10, 0.13, 0.16), vec3(0.62, 0.42, 0.22), step(0.62, h(floor(g) + b)) * 0.7);
	c = mix(c, glass, max(win, shop)); c = mix(c, mix(vec3(0.10, 0.22, 0.20), vec3(0.32, 0.09, 0.07), step(0.5, h(vec2(b, 8.0)))), step(3.1, y) * step(y, 3.8));
	ALBEDO = c * step(0.012, fract(x)); ROUGHNESS = mix(0.95, 0.25, max(win, shop));
}"""
	_box(out, Vector3(80, 15, 1), Vector3(0, 7.4, -18.0), front)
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
		p.build(k * 3 + 1, PackedVector2Array([Vector2(x, z), Vector2(to, z)]), 1.15 + 0.1 * float(k), 0)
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
	var wood := _mat(Color(0.24, 0.14, 0.085), 0.5)
	var wall := _mat(Color(0.46, 0.40, 0.33), 0.95)
	var steel := _mat(Color(0.12, 0.12, 0.125), 0.4)
	var china := _mat(Color(0.74, 0.72, 0.67), 0.35)
	_box(_xmas, Vector3(7, 0.1, 7), Vector3(0, -0.05, 0), _mat(Color(0.20, 0.13, 0.085), 0.5))
	_box(_xmas, Vector3(7, 0.1, 7), Vector3(0, 2.65, 0), wall)
	for k in 2:
		_box(_xmas, Vector3(7, 2.7, 0.1), Vector3(0, 1.3, -3.4 if k == 0 else 3.4), wall)
		_box(_xmas, Vector3(0.1, 2.7, 7), Vector3(-3.4 if k == 0 else 3.4, 1.3, 0), wall)
	_box(_xmas, Vector3(2.5, 0.05, 1.05), Vector3(0.25, TOP - 0.025, -0.80), wood)
	_box(_xmas, Vector3(0.5, 0.006, 1.06), Vector3(0.95, TOP + 0.002, -0.80), _mat(Color(0.34, 0.045, 0.04), 0.9))
	for x: float in [-0.9, 1.4]:
		for z: float in [-1.22, -0.38]:
			_box(_xmas, Vector3(0.07, TOP, 0.07), Vector3(x, TOP * 0.5, z), wood)
	_box(_xmas, Vector3(0.46, 0.05, 0.44), Vector3(0, 0.45, 0.06), wood)
	_box(_xmas, Vector3(0.44, 0.46, 0.04), Vector3(0, 0.80, 0.30), wood, Vector3(0.12, 0, 0))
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
		disc.call(0.055, 0.035, p + Vector3(0.01, TOP + 0.03, 0), _mat([Color(0.42, 0.20, 0.09), Color(0.20, 0.27, 0.09), Color(0.62, 0.46, 0.20)][int(absf(p.x * 10.0)) % 3], 0.8), 0.035)
	disc.call(0.17, 0.02, Vector3(0.92, TOP + 0.012, -0.80), china, 0.20)
	disc.call(0.13, 0.12, Vector3(0.92, TOP + 0.08, -0.80), _mat(Color(0.40, 0.19, 0.075), 0.45), 0.07)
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
	for k in 760:
		var y: float = rng.randf()
		var a: float = rng.randf() * TAU
		var r: float = (0.70 * (1.0 - y) + 0.03) * (0.80 + 0.20 * absf(sin(y * 26.0)))
		var tip: Vector3 = at + Vector3(sin(a) * r, 0.42 + 1.78 * y - 0.10 * r, cos(a) * r)
		var root_: Vector3 = at + Vector3(sin(a) * r * 0.35, 0.50 + 1.78 * y, cos(a) * r * 0.35)
		var b := _box(_xmas, Vector3(0.035, 0.022, root_.distance_to(tip)), (root_ + tip) * 0.5, pine)
		b.basis = Basis.looking_at(tip - root_)
		if k % 6 == 0:
			_box(_xmas, Vector3(0.018, 0.018, 0.018), tip, _mat([Color(1.0, 0.66, 0.30), Color(1.0, 0.16, 0.08), Color(0.25, 0.55, 1.0), Color(0.25, 0.9, 0.35)][(k / 6) % 4], 0.5, 6.0))
	_box(_xmas, Vector3(0.09, 0.09, 0.02), at + Vector3(0, 2.28, 0), flame, Vector3(0, 0, PI * 0.25))
	for k in 40:
		var x: float = -3.2 + 0.165 * float(k)
		_box(_xmas, Vector3(0.02, 0.028, 0.02), Vector3(x, 2.34 - 0.16 * absf(sin(x * 1.45)), 3.30), _mat([Color(1.0, 0.66, 0.30), Color(1.0, 0.16, 0.08), Color(0.25, 0.55, 1.0), Color(0.25, 0.9, 0.35)][k % 4], 0.5, 5.0))
	for k in 4:
		var fr := Vector3([-2.3, -1.45, -0.75, 0.2][k], [1.62, 1.72, 1.50, 1.66][k], 3.33)
		_box(_xmas, Vector3(0.5 - 0.09 * float(k % 3), 0.62 - 0.12 * float(k % 2), 0.03), fr, wood)
		_box(_xmas, Vector3(0.42 - 0.09 * float(k % 3), 0.54 - 0.12 * float(k % 2), 0.034), fr, _mat([Color(0.42, 0.47, 0.50), Color(0.52, 0.42, 0.30), Color(0.30, 0.36, 0.30), Color(0.50, 0.36, 0.34)][k], 0.6))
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
	_title = _label(hud, 92, 0.43, "C O N T E X T    W I N D O W")
	_by = _label(hud, 30, 0.58, "made by a person and a model\ndecember 2026")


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
		_env.ambient_light_energy = 1.7
		_me.sit_at(CAFE, PI, CAFE + Vector3(-0.09, TOP + 0.03, -0.60), CAFE + Vector3(0.09, TOP + 0.03, -0.60))
		_me.gaze = CAFE + Vector3(0, 0.86, -0.75)
		_me.typing = 0.8
		return
	if which == "xmas":
		_env.ambient_light_color = Color(1.0, 0.86, 0.74)
		_env.ambient_light_energy = 1.9
		_phone.visible = false
		_me.sit_at(XMAS, PI, XMAS + Vector3(-0.20, TOP + 0.02, -0.46), XMAS + Vector3(0.16, TOP + 0.02, -0.46))
		_me.gaze = XMAS + Vector3(0, 0.86, -0.75)
		return
	_env.ambient_light_color = Color(0.52, 0.56, 0.68)
	_env.ambient_light_energy = 1.35
	if which == "bed":
		_env.ambient_light_energy = 0.36
		_lamp.light_energy = 0.0
		_phone.visible = true
		_phone.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, -0.94, 0.34).normalized(), Vector3(0, 0.34, 0.94).normalized()), BED + Vector3(0.0, 0.99, 0.80))
		(_phone.get_child(1) as MeshInstance3D).material_override.set_shader_parameter(&"tex", _feed.get_texture())
		_me.lie_at(BED + Vector3(0, 0.60, -0.73), Basis(Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)), BED + Vector3(0.050, 0.965, 0.78), BED + Vector3(-0.050, 0.965, 0.78))
		_glow2.light_energy = 0.75
		_glow2.position = BED + Vector3(0, 0.93, 0.84)
		return
	_phone.visible = false
	_glow2.light_energy = 1.3
	_me.sit_at(Vector3.ZERO, PI, Vector3(-0.10, TOP + 0.035, -0.59), Vector3(0.10, TOP + 0.035, -0.59))
	_me.gaze = PANE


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
	_aim()


func _aim() -> void:
	var f: float = clampf(_st / float(_shot[5]), 0.0, 1.0)
	if _is_end and float(_shot[5]) == 6.5:
		f = smoothstep(0.0, 1.0, f)
	_cam.fov = _shot[4]
	_cam.look_at_from_position((_shot[0] as Vector3).lerp(_shot[1], f), (_shot[2] as Vector3).lerp(_shot[3], f), _shot[6] if _shot.size() > 6 else Vector3.UP)


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	_age += delta
	_st += delta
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
	if _party >= 0.0:
		_party += delta
		_sky.set_shader_parameter(&"party", _party)
		var beat: float = fposmod(_party * 1.7, 1.0)
		var n: float = floorf(_party * 1.7)
		_bang.light_color = Color.from_hsv(fposmod(0.08 + n * 0.381, 1.0), 0.42, 1.0)
		_bang.light_energy = (9.0 + 13.0 * fposmod(sin(n * 12.9) * 43.7, 1.0)) * exp(-2.6 * beat)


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
	if _age > 0.8 and not _done and (event.is_action_pressed(&"ui_cancel") or (not _is_end and (event.is_action_pressed(&"jump") or event.is_action_pressed(&"ui_accept")))):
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
