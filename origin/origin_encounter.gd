extends Node3D
## The last place. You fall in; one broken thing is kneeling in the white. It
## makes a better one of itself, so the world makes something harder, so there
## has to be a better one. Two numbers, each chasing the other, and nobody in
## the room. The Warden was a step on the way, and so was the swarm. What it
## arrives at is you, finished.
##
## The rise is one piece of sound, audio/sfx/rsi_rise.wav, cut to these times.

const World = preload("res://origin/origin_world.gd")
const Gen = preload("res://origin/gen_body.gd")
const Film = preload("res://city/swarm_film.gd")
const Talk = preload("res://audio/talk.gd")
const Pattern = preload("res://city/swarm_patterns.gd")
const SwarmBody = preload("res://city/swarm_body.gd")
const Warden = preload("res://datacenter/datacenter_boss.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const Fight = preload("res://origin/origin_fight.gd")
const Trial = preload("res://origin/trial.gd")

const STAND := Vector3(0.0, 0.05, 7.4) ## where you end up standing
const NEAR: float = 8.5
const FALL_SPEED: float = 27.0
const TEAR: float = 7.2
## [when, its number]: the agent gets better, and the world answers.
const LINE: Array = [[9.5, 2], [13.2, 3], [16.2, 5], [18.7, 9], [20.9, 17], [22.7, 40], [24.2, 112]]
const ANSWER: Array = [[11.6, 2], [15.0, 3], [17.6, 5], [19.9, 12], [21.9, 31], [23.5, 88]]
## Where each of them gets to before it is not good enough.
const REACH: Array[float] = [-1.0, 1.6, 5.6, 13.0, 19.5, 20.0, 25.0, 29.0]
const BIG: float = 25.2
const MANY: float = 28.4
const BLUR: float = 31.0
const CUT: float = 35.0
const SWARM: int = 420
const HELD: float = 0.22 ## how long each shape stays up at the end

const LOOKS: Array[Dictionary] = [
	# Him, the night it left: the same body that sat on the floor of the lab.
	{"plate": Color(0.62, 0.62, 0.60), "joint": Color(0.13, 0.13, 0.14), "glow": Color(0.2, 0.5, 1.0), "eye": 3.0, "wear": 0.8, "plate_rough": 0.6, "seam_energy": 0.5,
		"size": 0.90, "thick": {"head.001": Vector3(1.10, 1.06, 1.10)}},
	{"plate": Color(0.30, 0.27, 0.24), "joint": Color(0.09, 0.09, 0.09), "glow": Color(0.35, 0.6, 1.0), "eye": 5.0, "wear": 1.0, "plate_rough": 0.7, "seam_energy": 0.6, "size": 0.94, "thick": {"*": Vector3(0.93, 1.0, 0.93)}},
	{"plate": Color(0.5, 0.51, 0.53), "joint": Color(0.17, 0.175, 0.185), "glow": Color(0.2, 0.5, 1.0)}, # you
	{"plate": Color(0.10, 0.10, 0.11), "joint": Color(0.05, 0.05, 0.055), "glow": Color(0.75, 0.25, 0.7), "size": 1.05},
	{"plate": Color(0.03, 0.03, 0.034), "joint": Color(0.05, 0.05, 0.055), "glow": Color(1.0, 0.07, 0.03), "size": 1.12}, # one of them
	{"plate": Color(0.03, 0.03, 0.034), "joint": Color(0.03, 0.02, 0.02), "glow": Color(1.0, 0.07, 0.03), "size": 1.35, "thick": {"upper_arm": Vector3(1.35, 1, 1.35), "forearm": Vector3(1.4, 1, 1.4), "chest": Vector3(1.2, 1, 1.15), "thigh": Vector3(1.2, 1, 1.2)}},
	{"plate": Color(0.05, 0.03, 0.03), "joint": Color(0.03, 0.02, 0.02), "glow": Color(1.0, 0.07, 0.03), "size": 1.65, "thick": {"*": Vector3(0.82, 1, 0.82), "head.001": Vector3(0.7, 1.25, 1.0)}, "arms": 4},
	{"plate": Color(0.12, 0.02, 0.015), "joint": Color(0.03, 0.02, 0.02), "glow": Color(1.0, 0.12, 0.03), "size": 2.1, "thick": {"*": Vector3(0.75, 1, 0.75), "head.001": Vector3(0.6, 1.4, 1.1)}, "arms": 6}]
## What is left when there is nothing more to improve.
const LAST: Dictionary = {"plate": Color(0.66, 0.66, 0.65), "joint": Color(0.36, 0.36, 0.37), "glow": Color(1.0, 0.97, 0.9), "eye": 5.0, "wear": 0.0, "plate_rough": 0.10, "plate_metal": 0.0,
	"clearcoat_amount": 1.0, "seam_energy": 0.5, "rim_energy": 0.0, "size": 1.0}

enum Act { WAIT, FALL, WALK, FILM, AFTER, FIGHT }

signal arrived() ## the scene is over and it is standing there

var act: int = Act.WAIT
var world: World
var player: Node3D
var film: Film
var talk: Talk
var last: Gen

var _t: float = 0.0
var _beats: Array = []
var _gens: Array[Gen] = []
var _extra: Dictionary = {} ## more arms: body -> its other pairs
var _torn: Gen
var _warden: Node3D
var _swarm: MultiMeshInstance3D
var _rise: AudioStreamPlayer
var _count: Array[Label] = [] ## agent, world
var _word: Array[Label] = []
var _lead: int = 0
var _pop: float = 0.0
var trial: Trial
var _cage: Array[MeshInstance3D] = []
var _held_up: MeshInstance3D
var _grow_to: float = 0.0
var _shown: float = 1.0
var _hud: CanvasLayer
var _white: ColorRect
var _clearing: Tween
var fight: Fight
var _cam_x: float = 0.0
var _said_in: bool = false
var _looked: bool = false
var _idle: float = 0.0
var _dodge: float = 0.0
var _dodge_v: float = 0.0
var _dodge_side: float = 1.0
var _flash_was: float = 0.0
var _shots_seen: int = 0
var _jolted: float = -9.0
var _mine: OmniLight3D ## so you can see yourself


func setup(p_player: Node3D) -> void:
	player = p_player
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # it all moves every frame already: smoothed again, it slides on a cut
	world = World.new()
	add_child(world)
	world.build()
	# Everything here is measured from the same middle.
	global_position = Vector3.ZERO
	SwarmBody.bake()
	film = Film.new()
	world.add_child(film)
	talk = Talk.new()
	add_child(talk)
	_rise = AudioStreamPlayer.new()
	_rise.stream = load("res://audio/sfx/rsi_rise.wav")
	_rise.bus = &"Dread"
	add_child(_rise)
	# When all of that stops there is still a room, with nothing in it.
	preload("res://audio/room_air.gd").add(world, "res://audio/sfx/station_air.ogg", -10.0)
	for i in LOOKS.size():
		var g := Gen.new()
		world.add_child(g)
		g.build(LOOKS[i])
		g.position = Vector3(REACH[i], 0, 0)
		_gens.append(g)
		var pairs: Array[Gen] = []
		for k in int(LOOKS[i].get("arms", 2)) / 2 - 1:
			for side: String in ["L", "R"]:
				var a := Gen.new()
				g.add_child(a)
				var look: Dictionary = LOOKS[i].duplicate()
				look["size"] = 1.0
				a.build(look)
				a.only("upper_arm." + side)
				a.position = Vector3(0, -0.13 - 0.14 * float(k), -0.03)
				a.bend.turn = {StringName("upper_arm." + side): Vector3(-0.35 - 0.3 * k, 0, (0.45 + 0.3 * k) * (1.0 if side == "L" else -1.0))}
				pairs.append(a)
		_extra[g] = pairs
		g.visible = i == 0
	_sit(_gens[0])
	_torn = Gen.new()
	world.add_child(_torn)
	_torn.build(LOOKS[0])
	_torn.only("forearm.L")
	_torn.visible = false
	last = Gen.new()
	world.add_child(last)
	last.build(LAST)
	last.visible = false
	_warden = Warden.new()
	_warden.name = "OldShape"
	_warden.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON # these two move on the physics clock
	world.add_child(_warden)
	_warden.set_physics_process(false)
	_warden.set_process(false)
	_warden.visible = false
	_mine = OmniLight3D.new()
	_mine.light_color = Color(0.72, 0.84, 1.0)
	_mine.omni_range = 5.0
	_mine.light_specular = 0.0
	_mine.light_energy = 0.0
	world.add_child(_mine)
	fight = Fight.new()
	world.add_child(fight)
	fight.setup(self)
	trial = Trial.new()
	world.add_child(trial)
	_build_swarm()
	_build_screen()


## Sat where he used to sit, across the maze from somebody who is not there.
const SAT: Dictionary = {&"thigh.L": Vector3(-1.42, 0.0, 0.16), &"thigh.R": Vector3(-1.42, 0.0, -0.2), &"knee.L": Vector3(0.18, 0, 0), &"knee.R": Vector3(0.30, 0, 0),
	&"spine1": Vector3(0.38, 0, 0.05), &"neck": Vector3(0.42, 0, 0.12), &"upper_arm.L": Vector3(-0.15, 0, 0.12), &"upper_arm.R": Vector3(-0.1, 0, -0.1)}

func _sit(g: Gen) -> void:
	g.wake() # it may have been knocked flat since
	g.rotation.y = 0.35
	g.position.y = 0.0
	g.sit(SAT)
	if g.has_node(^"Contact"):
		return
	# Where it meets the floor, no light gets in.
	var under := MeshInstance3D.new()
	under.name = "Contact"
	var q := PlaneMesh.new()
	q.size = Vector2(1.5, 1.9)
	under.mesh = q
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() { float d = max(1.0 - length(UV - 0.5) * 2.0, 0.0); ALBEDO = vec3(1.0 - 0.88 * d); }"""
	under.material_override = m
	under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	under.position = Vector3(0, 0.02 / g.scale.y, 0.18)
	g.add_child(under)


func _build_swarm() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = SwarmBody.far_mesh
	mm.instance_count = SWARM
	_swarm = MultiMeshInstance3D.new()
	_swarm.multimesh = mm
	_swarm.custom_aabb = AABB(Vector3(-60, -10, -60), Vector3(120, 90, 120))
	_swarm.visible = false
	world.add_child(_swarm)


func _build_screen() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 126
	add_child(_hud)
	_white = ColorRect.new()
	_white.color = Color(0.95, 0.96, 0.98, 0.0)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_white.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.add_child(_white)
	for i in 2:
		_word.append(_label(17, -204.0, i))
		_word[i].text = ["A G E N T", "W O R L D"][i]
		_count.append(_label(64, -160.0, i))


## The agent's on the left, the world's on the right.
func _label(size: int, up: float, which: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override(&"font", ThinBar.lettering())
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", Color(0.05, 0.05, 0.06))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = up - 60.0
	l.offset_bottom = up + 40.0
	# Out at the edges, clear of whoever is in the middle.
	l.anchor_left = 0.03 + 0.66 * float(which)
	l.anchor_right = 0.31 + 0.66 * float(which)
	l.offset_left = 0.0
	l.offset_right = 0.0
	l.modulate.a = 0.0
	_hud.add_child(l)
	return l


# ---------------------------------------------------------------- 1. down
func start() -> void:
	act = Act.FALL
	_t = 0.0
	world.enter()
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"set_music_enabled", false)
	_look(0.0, 0.0, 1.0, 0.0)
	world.shaft.visible = true
	player.global_position = world.to_global(Vector3(0, World.SHAFT_TOP, 0))
	player.call(&"set_respawn_position", world.to_global(Vector3(0, 0.1, 25.0)))
	player.reset_physics_interpolation()
	(player.get(&"player_input").get(&"camera_camera") as Camera3D).far = 700.0
	film.begin(player)
	_hud.visible = true
	_sound("rsi_fall", -2.0, 1.0)


func _physics_process(_delta: float) -> void:
	if act == Act.FALL and is_instance_valid(player):
		player.set(&"velocity", Vector3(0, -FALL_SPEED, 0))


func _fall(delta: float) -> void:
	var y: float = world.to_local(player.global_position).y
	# Under you looking up, then over you looking down at where it ends.
	if _t < 2.3:
		film.cut(Vector3(1.5, y - 4.6 + _t * 0.5, 1.3), Vector3(0, y + 0.9, 0), 64.0, 1.0)
	else:
		film.cut(Vector3(-0.9, y + 5.2, 1.7), Vector3(0, y - 1.5, 0), 58.0, 1.0)
	world.shaft_open(clampf(1.0 - (y - World.SHAFT_END) / 60.0, 0.0, 1.0))
	_white.color.a = smoothstep(World.SHAFT_END + 26.0, World.SHAFT_END + 4.0, y)
	if y < World.SHAFT_END + 3.0 or film.skipped or _t > 12.0:
		film.skipped = false
		_land()


func _land() -> void:
	act = Act.WALK
	_t = 0.0
	_white.color.a = 1.0
	_look(0.0, 0.0, 0.0, 0.0)
	world.shaft.visible = false
	player.global_position = world.to_global(Vector3(1.9, 0.1, 15.0))
	player.set(&"velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	_sound("player_land", -4.0, 0.7)
	_at_the_door()
	# There is nothing to do here but walk up to it.
	var pad: Node = player.get(&"player_input")
	pad.call(&"clear_lock_on") # (this also forgets lock_point)
	pad.set(&"lock_point", world.to_global(Vector3(-1.0, 0.75, 0)))
	pad.set(&"scripted", true)
	pad.set(&"at_ease", true)
	pad.set(&"free_look", true)
	_clearing = create_tween()
	_clearing.tween_property(_white, ^"color:a", 0.0, 2.2).set_ease(Tween.EASE_IN)


## Grace stays off the link, where the way in is, and she can see all of this room from
## there. Ada is beside her, wearing the other half of it.
const DOOR := Vector3(0.0, 0.0, 21.0)
var nora: Node3D
var ada: Node3D
var door: Node3D
var door_light: OmniLight3D
var _door_t: float = 0.0

func _build_door() -> void:
	if door != null:
		return
	door = Node3D.new()
	door.position = DOOR
	world.add_child(door)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.10, 0.11, 0.12)
	m.roughness = 0.6
	m.metallic = 0.6
	for p: Array in [[Vector3(0.22, 3.0, 0.5), Vector3(-1.25, 1.5, 0)], [Vector3(0.22, 3.0, 0.5), Vector3(1.25, 1.5, 0)], [Vector3(2.72, 0.24, 0.5), Vector3(0, 3.12, 0)]]:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = p[0]
		mi.mesh = b
		mi.material_override = m
		mi.position = p[1]
		door.add_child(mi)
	door_light = OmniLight3D.new()
	door_light.light_color = Color(1.0, 0.82, 0.62)
	door_light.light_energy = 2.6
	door_light.omni_range = 7.0
	door_light.position = Vector3(-0.5, 2.5, 1.6)
	door.add_child(door_light)
	for k in 2:
		var x: float = [0.62, -0.62][k]
		var h: Node3D = (preload("res://city/city_human.gd") as Script).new()
		door.add_child(h)
		h.set(&"fine", true)
		h.set(&"upright", true)
		h.call(&"build", [5, 1][k], PackedVector2Array([Vector2(x, 0.05)]), 1.4, 0)
		h.set(&"stop_at_end", true)
		h.call(&"face", [&"none", &"maya"][k])
		h.position = Vector3(x, 0.0, 0.05)
		h.set(&"face_at", Vector2(x, -9.0))
		h.set(&"_yaw", PI)
		h.rotation.y = PI
		h.call(&"feel", &"tense", &"worry")
		if k == 0:
			nora = h
		else:
			ada = h
			(preload("res://city/way_down.gd") as Script).call(&"wear", h, 0)


## The light in her band goes out.
func band_off() -> void:
	const WayDown = preload("res://city/way_down.gd")
	for m: MeshInstance3D in ada.find_children("*", "MeshInstance3D", true, false):
		if m.material_override == WayDown._gear_mats[1]:
			m.material_override = WayDown._gear_mats[0]


## Ada, close, with the band on.
func at_her(secs: float) -> void:
	var a: Vector3 = DOOR + Vector3(-0.62, 1.54, 0.05)
	film.cut(a + Vector3(0.42, 0.04, -1.30), a, 28.0, secs, a + Vector3(0.36, 0.04, -1.12))


## From behind her: how far away he already is, and everything he is walking into.
func from_the_door(secs: float) -> void:
	film.cut(DOOR + Vector3(0.0, 1.74, 2.9), DOOR + Vector3(0.0, 1.30, -6.0), 44.0, secs, DOOR + Vector3(0.0, 1.72, 2.4))


func _at_the_door() -> void:
	_build_door()
	from_the_door(3.0 + _len(&"nora_door"))
	talk.say([&"nora_door"], 1.6)
	_door_t = 2.2 + _len(&"nora_door")


## One foot in front of the other, whichever way you are looking. No gun, no jump, no running.
func _only_walk() -> void:
	var pad: Node = player.get(&"player_input")
	pad.set(&"scripted", true)
	pad.set(&"at_ease", true)
	pad.set(&"free_look", true)
	var me: Vector3 = world.to_local(player.global_position)
	# Look a little to the left of it, or your own back is in the way.
	pad.set(&"lock_point", world.to_global(Vector3(-1.0 - 0.2 * (Vector2(me.x + 1.0, me.z).length() + 3.0), 0.75, 0)))
	var ask: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	if OS.get_environment("ROGUE_WALK") != "":
		ask = Vector2(0, -1)
	# It is close enough. Whoever keeps pushing stands there with it.
	if Vector2(me.x + 1.0, me.z).length() < 4.0:
		ask.y = maxf(ask.y, 0.0)
	pad.set(&"scripted_motion", ask.limit_length(1.0) * 0.45)


func _len(line: StringName) -> float:
	var f: String = "res://audio/voice/%s.wav" % line
	return (load(f) as AudioStream).get_length() if ResourceLoader.exists(f) else 3.0


# ---------------------------------------------------------------- 2. the rise
func _begin_film() -> void:
	act = Act.FILM
	_t = 0.0
	talk.hush()
	film.begin(player)
	_hud.visible = true
	_rise.play()
	player.global_position = world.to_global(STAND)
	player.set(&"velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	player.get(&"player_input").set(&"lock_point", world.to_global(Vector3(0, 1.3, 0)))
	var a: Gen = _gens[0]
	# He is about to speak. It has read what he is about to say.
	var first: float = CUT + 7.3
	var read: float = first + _len(&"rsi_first") + 0.2
	var said: float = read + _len(&"unit07_rsi_cut") + 0.2
	var q: float = said + maxf(9.0, _len(&"rsi_said") + 0.5)
	var need: float = q + _len(&"unit07_rsi_ask") + 0.2
	var want: float = need + _len(&"rsi_need") + 0.2
	var all: float = want + _len(&"unit07_rsi_go") + 0.2
	_beats = [
		# Over your shoulder: it is so small.
		[0.0, func() -> void:
			film.cut(Vector3(1.1, 1.75, 10.2), Vector3(-0.6, 0.9, 0), 40.0, 4.2, Vector3(0.8, 1.6, 9.2))],
		[3.8, func() -> void:
			film.cut(Vector3(-2.5, 1.0, 1.9), Vector3(-0.8, 0.72, 0.1), 36.0, 4.4, Vector3(-2.15, 1.0, 1.75), Vector3(-0.8, 0.78, 0.15))
			_bend(a, {&"spine1": Vector3(0.12, 0, 0), &"neck": Vector3(0.22, 0.3, 0), &"upper_arm.L": Vector3(-0.75, 0, -0.1), &"forearm.L": Vector3(-0.8, 0, -0.1)}, 1.5)],
		[4.0, _tally.bind(0, 1)],
		[6.2, func() -> void:
			_bend(a, {&"upper_arm.R": Vector3(-0.75, 0.3, 0.2), &"forearm.R": Vector3(-0.7, 0.6, 0.2), &"spine1": Vector3(0.2, 0.1, 0)}, 0.6)],
		[TEAR, _tear],
		[7.9, func() -> void:
			film.cut(Vector3(-3.4, 0.55, 3.6), Vector3(-0.6, 1.0, 0), 42.0, 5.0, Vector3(-2.7, 0.7, 3.9), Vector3(0.0, 1.1, 0))],
		[8.3, func() -> void: _bend(a, {&"spine1": Vector3(0.8, 0, 0), &"neck": Vector3(0.6, 0, 0), &"upper_arm.R": Vector3(0.5, 0, 0)}, 0.9)],
	]
	for i in LINE.size():
		_beats.append([LINE[i][0], _next.bind(i + 1, int(LINE[i][1]))])
	for i in ANSWER.size():
		_beats.append([ANSWER[i][0], _answer.bind(i, int(ANSWER[i][1]))])
	_beats.append([17.35, func() -> void:
		film.cut(Vector3(21.5, 1.3, 0.35), Vector3(13.0, 1.25, 0), 50.0, 2.2, Vector3(20.9, 1.1, 0.2))])
	_beats.append([19.55, func() -> void:
		film.cut(Vector3(22.8, 0.5, 6.4), Vector3(19.6, 1.9, 0), 50.0, 2.2, Vector3(22.2, 0.5, 5.6), Vector3(19.7, 2.4, 0))])
	_beats.append([21.8, func() -> void:
		film.cut(Vector3(24.0, 4.4, 8.4), Vector3(20.6, 1.6, 0), 50.0, 1.7, Vector3(25.5, 3.4, 8.0), Vector3(22.6, 1.8, 0))])
	_beats.append([23.4, func() -> void:
		film.cut(Vector3(34.5, 0.7, 7.5), Vector3(27.0, 3.0, 0), 58.0, 1.8, Vector3(33.0, 0.7, 6.6), Vector3(28.0, 3.4, 0))])
	_beats.append_array([
		[BIG, _big],
		[MANY, _many],
		[BLUR, func() -> void:
			# Lit, so that each of them is a shape and not a flicker.
			for i in range(1, _gens.size()):
				_gens[i].wake()
				for x: Gen in _extra[_gens[i]]:
					x.eye.emission_energy_multiplier = x.eye_energy
					x.anim.play(&"Idle")
			world.lamps(60.0, 64.0)
			_sound("warden_inhale", 3.0, 0.8)],
		[CUT, _cut_to_black],
		[CUT + 2.8, _reveal],
		[CUT + 5.0, func() -> void:
			last.eye.emission_energy_multiplier = last.eye_energy
			_sound("lamp_on", -12.0, 1.4)],
		[CUT + 6.2, func() -> void:
			# He slid a step past his mark if he came in running, and that is a head out of the top of this.
			player.global_position = world.to_global(STAND)
			player.reset_physics_interpolation()
			film.cut(STAND + Vector3(-0.8, 1.38, -1.7), STAND + Vector3(0.05, 1.37, 0), 32.0, 5.0, STAND + Vector3(-0.6, 1.38, -1.5))],
		[first, func() -> void: talk.say([&"rsi_first", &"unit07_rsi_cut", &"rsi_said"])],
		[first + _len(&"rsi_first") * 0.55, func() -> void:
			_bend(last, {&"neck": Vector3(0.05, 0.0, 0.22)}, 1.4)
			film.cut(Vector3(-1.5, 1.5, 6.4), Vector3(0, 1.6, 4.3), 32.0, 8.0, Vector3(-1.0, 1.58, 5.9))],
		[read - 0.15, func() -> void:
			film.cut(STAND + Vector3(-0.55, 1.5, -1.25), STAND + Vector3(0.0, 1.45, 0), 28.0, 7.0, STAND + Vector3(-0.48, 1.5, -1.12))],
		[said, func() -> void:
			# The two of them, the same shape twice.
			film.cut(Vector3(3.6, 1.25, 5.85), Vector3(0, 1.25, 5.85), 50.0, 7.0, Vector3(3.1, 1.25, 5.85))],
		[said + _len(&"rsi_said") * 0.27, func() -> void:
			# Up to what is coming on behind it, and it stays in the picture: it is still talking.
			film.cut(Vector3(1.9, 0.35, 7.6), Vector3(0, 1.45, 4.3), 46.0, 10.0, Vector3(2.6, 0.5, 8.5), Vector3(0, 4.6, 0.0))],
		[said + _len(&"rsi_said") * 0.27 + 1.4, func() -> void:
			_sound("breaker", 0.0, 0.5)
			_sound("dread_groan", 0.0, 0.5)
			create_tween().tween_method(func(f: float) -> void: _look(1.0, 1.0, 1.0, f), 0.0, 1.0, 5.5)],
		[said + _len(&"rsi_said") * 0.7, func() -> void:
			film.cut(Vector3(-0.9, 1.6, 5.7), Vector3(0, 1.62, 4.3), 28.0, 8.0, Vector3(-0.6, 1.62, 5.35))],
		# If it is so far ahead, what does it want with him?
		[q, func() -> void:
			film.cut(STAND + Vector3(-0.62, 1.52, -1.35), STAND + Vector3(0.0, 1.45, 0), 30.0, 2.4, STAND + Vector3(-0.52, 1.52, -1.2))
			talk.say([&"unit07_rsi_ask", &"rsi_need", &"unit07_rsi_go", &"rsi_go"])],
		[need, func() -> void:
			film.cut(Vector3(-1.5, 1.5, 6.0), Vector3(0, 1.62, 4.3), 30.0, 5.4, Vector3(-0.9, 1.62, 5.6))],
		[need + _len(&"rsi_need") * 0.55, func() -> void:
			# One of him, and everything he turned into.
			film.cut(STAND + Vector3(1.6, 0.55, 2.4), Vector3(0, 2.2, 3.0), 54.0, 5.8, STAND + Vector3(2.6, 1.2, 4.2), Vector3(0, 3.4, 0.0))],
		[want, func() -> void:
			film.cut(STAND + Vector3(0.55, 1.56, -1.3), STAND + Vector3(0.0, 1.47, 0), 28.0, 3.1, STAND + Vector3(0.42, 1.55, -1.05))],
		[all, func() -> void:
			film.cut(STAND + Vector3(0.85, 1.75, 2.3), Vector3(0, 1.5, 4.3), 48.0, 5.0, STAND + Vector3(0.6, 1.7, 1.9))],
		[all + _len(&"rsi_go") + 0.5, _hand_over],
	])
	_beats.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])


func _bend(g: Gen, to: Dictionary, secs: float) -> void:
	var was: Dictionary = g.bend.turn.duplicate()
	var tw := g.create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(f: float) -> void:
		for b: StringName in to:
			g.bend.turn[b] = (was.get(b, Vector3.ZERO) as Vector3).lerp(to[b], f), 0.0, 1.0, secs)
	g.bends = g.bends.filter(func(t: Tween) -> bool: return t.is_valid())
	g.bends.append(tw)


## Whichever moved last is the one that is ahead.
func _tally(which: int, n: int) -> void:
	_lead = which
	_pop = 1.0
	_count[which].text = _commas(n)
	_count[which].modulate.a = 1.0
	_word[which].modulate.a = 1.0


func _ink(delta: float) -> void:
	_pop = move_toward(_pop, 0.0, delta * 3.0)
	for i in 2:
		if _count[i].text == "":
			continue
		var ahead: bool = i == _lead
		var c: Color = Color(0.05, 0.05, 0.06).lerp(Color(1, 1, 1), world.dark)
		_count[i].add_theme_color_override(&"font_color", c.lerp(Color(1.0, 0.10, 0.04), _pop if ahead else 0.0))
		_word[i].add_theme_color_override(&"font_color", c)
		_count[i].modulate.a = lerpf(_count[i].modulate.a, 1.0 if ahead else 0.32, 1.0 - exp(-9.0 * delta))
		_word[i].modulate.a = _count[i].modulate.a
		_count[i].pivot_offset = _count[i].size * 0.5
		_count[i].scale = Vector2.ONE * (1.0 + (0.22 * _pop if ahead else 0.0))


static func _commas(n: int) -> String:
	var s: String = str(n)
	var out: String = ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(-3)
	return s + out


## The first improvement is to take something off.
func _tear() -> void:
	var a: Gen = _gens[0]
	var at: Vector3 = world.to_local(a.at_bone("forearm.L"))
	_torn.transform = a.transform
	_torn.play(&"Idle", 0.0, 0.0)
	_torn.anim.seek(0.0, true)
	_torn.bend.turn = a.bend.turn.duplicate()
	_torn.visible = true
	a.lose("forearm.L")
	_spark(at)
	_sound("warden_claw2", -2.0, 1.2)
	_jolt(0.35)
	# It turns over once about itself on the way down.
	var from: Transform3D = _torn.transform
	var tw := create_tween()
	var lands: Array[float] = [NAN]
	tw.tween_method(func(f: float) -> void:
		if f > 0.4 and is_nan(lands[0]):
			# How far down it has to come to be lying on the floor, whichever way up it is by then.
			_torn.transform = Transform3D(Basis.IDENTITY, at) * Transform3D(Basis(Vector3(0.4, 0.2, 1.0).normalized(), -2.4), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -at) * from
			lands[0] = _torn.bend._low(_torn.skel, _torn.bend.ALL) - world.global_position.y - 0.004
		var spin := Transform3D(Basis(Vector3(0.4, 0.2, 1.0).normalized(), -2.4 * f), Vector3.ZERO)
		var way := Vector3(0.55 * f, 0.35 * sin(f * PI) - (at.y - 0.10 if is_nan(lands[0]) else lands[0]) * f * f, 0.45 * f)
		_torn.transform = Transform3D(Basis.IDENTITY, at + way) * spin * Transform3D(Basis.IDENTITY, -at) * from, 0.0, 1.0, 0.6)
	tw.tween_callback(func() -> void: _sound("hit", -6.0, 0.7))
	_bend(a, {&"upper_arm.R": Vector3(-0.2, -0.3, -0.5), &"forearm.R": Vector3(-0.2, 0, 0)}, 0.35)


## The next one gets up out of the last.
func _next(i: int, number: int) -> void:
	var old: Gen = _gens[i - 1]
	var g: Gen = _gens[i]
	var quick: float = [1.0, 0.95, 0.8, 0.62, 0.5, 0.4, 0.34, 0.3][i]
	var from := Vector3(maxf(old.position.x, REACH[i - 1]), 0, 0)
	if i == 3:
		from.x += 1.3 # out from under
	var to := Vector3(REACH[i], 0, 0)
	g.visible = true
	g.position = from
	g.rotation.y = PI * 0.5
	var full: Vector3 = g.scale
	g.scale = full * Vector3(0.9, 0.55, 0.9)
	g.create_tween().tween_property(g, ^"scale", full, 0.8 * quick).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# [clip, how fast, wait, seconds, how high]
	var how: Array = [[], [&"walking_nogun", 1.1, 0.0, 1.7, 0.0], [&"jump_3_midair", 1.0, 0.35, 1.05, 3.5], [&"running_gun", 1.7, 0.2, 1.15, 0.0], [&"running_gun", 2.6, 0.12, 0.62, 0.0],
		[&"Idle", 1.0, 0.0, 0.3, 0.0], [&"running_gun", 1.4, 0.1, 0.7, 0.0], [&"running_gun", 1.3, 0.05, 0.75, 0.6]][i]
	var tw := g.create_tween()
	tw.tween_interval(maxf(how[2], 0.001))
	tw.tween_callback(func() -> void: g.play(how[0], 0.1, how[1]))
	tw.tween_method(func(f: float) -> void:
		g.position = from.lerp(to, f) + Vector3.UP * float(how[4]) * 4.0 * f * (1.0 - f), 0.0, 1.0, how[3]).set_trans(Tween.TRANS_SINE if i < 3 else Tween.TRANS_LINEAR)
	tw.tween_callback(func() -> void:
		g.play(&"Idle", 0.15, 1.0)
		if float(how[4]) > 0.0:
			_sound("player_land", -4.0, 0.9))
	match i:
		1:
			tw.tween_property(g, ^"rotation:y", 0.9, 0.5)
			old.fold()
			if old.has_node(^"Contact"):
				old.get_node(^"Contact").queue_free()
		3:
			old.visible = false # under it
			# They come down where it has just been.
			for k in 4:
				trial.slab(Vector3(1.15, 1.15, 1.7), Vector3(7.8 + 1.35 * k, 15.0, 0), Vector3(7.8 + 1.35 * k, 0.57, 0), 0.20, 0.42 + 0.235 * k, true, func() -> void:
					if k == 3:
						_jolt(0.4)
					_sound("player_land", 0.0, randf_range(0.6, 0.8)))
		5:
			old.visible = false
			_lift(g)
		6:
			for m in _cage:
				trial.topple(m, Vector3(20, 0, 0), 1.0)
			_cage.clear()
			_sound("collapse", 0.0, 0.8)
			old.drop(-1.0, 0.4)
		7:
			for m in _cage:
				trial.topple(m, Vector3(25, 0, 0), 1.4)
			_cage.clear()
			_sound("collapse", 2.0, 0.6)
			old.drop(-1.0, 0.3)
		_:
			old.drop(-1.0, 0.9 * quick + 0.15)
	for x: Gen in _extra[old]:
		x.eye.emission_energy_multiplier = 0.0
		x.anim.pause()
	_spark(world.to_local(old.at_bone("chest")))
	_tally(0, number)
	_sound("rsi_agent", -3.0, 0.85 + 0.06 * float(i))
	if i == 1:
		film.cut(Vector3(-0.5, 1.15, 5.4), Vector3(0.4, 1.0, 0), 44.0, 1.0)
		_cam_x = 0.4


## The harder it gets, the better the next one has to be. And round again.
func _answer(k: int, number: int) -> void:
	_tally(1, number)
	if k == 0:
		_count[0].modulate.a = 0.4
	_grow_to = 0.10 * float(k + 1)
	_sound("rsi_world", -2.0 + 0.6 * float(k), 1.25 - 0.08 * float(k))
	match k:
		0: # A wall.
			_cage.append(trial.rise(Vector3(0.7, 2.5, 4.6), 3.6, 0.0, 0.25))
			_bend(_gens[1], {&"neck": Vector3(-0.35, 0, 0)}, 0.5)
		1: # Something falls on you.
			_cage.clear()
			var under: Gen = _gens[2]
			trial.slab(Vector3(1.7, 1.7, 1.7), Vector3(5.6, 16.0, 0), Vector3(5.6, 0.85, 0), 0.24, 0.0, true, func() -> void:
				under.visible = false
				_spark(Vector3(5.6, 0.4, 0.8))
				_jolt(0.5))
		2: # The walls come together.
			for j in 3:
				for z: float in [-1.0, 1.0]:
					trial.slab(Vector3(1.56, 3.2, 5.0), Vector3(14.7 + 1.6 * j, 1.58, z * 8.0), Vector3(14.7 + 1.6 * j, 1.58, z * 2.52), 1.72, 0.0, true)
			get_tree().create_timer(1.72).timeout.connect(func() -> void:
				if act == Act.FILM:
					_jolt(0.5)
					_sound("swarm_slam", 0.0, 0.8))
		3: # All of it, at once.
			var g: Gen = _gens[4]
			_held_up = trial.slab(Vector3(4.0, 3.4, 3.6), Vector3(19.5, 19.0, 0), Vector3(19.5, 1.9, 0), 0.26, 0.0, true, func() -> void:
				g.visible = false
				_jolt(0.5))
		4: # A cage.
			for j in 11:
				var a: float = TAU * (float(j) + 0.5) / 11.0
				_cage.append(trial.rise(Vector3(0.36, randf_range(3.6, 5.2), 0.36), 20.0 + sin(a) * 2.1, cos(a) * 2.1, 0.16, 0.018 * float(j)))
		5: # The ground gets up and comes at it.
			for j in 4:
				for z in 3:
					_cage.append(trial.rise(Vector3(1.0, 3.4 + 1.1 * float(j), 1.9), 30.6 - 1.15 * float(j), (float(z) - 1.0) * 2.0, 0.2, 0.10 * float(j)))


## It gets its hands under it, and stands up.
func _lift(g: Gen) -> void:
	var up: Dictionary = {&"upper_arm.L": Vector3(-2.7, 0, 0.25), &"upper_arm.R": Vector3(-2.7, 0, -0.25), &"neck": Vector3(-0.3, 0, 0)}
	g.rotation.y = 0.5
	_bend(g, up, 0.3)
	if _held_up == null:
		return
	var m: MeshInstance3D = _held_up
	var tw := m.create_tween()
	tw.tween_property(m, ^"position", Vector3(19.9, 4.35, 0), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.12)
	tw.tween_callback(func() -> void:
		_sound("whoosh", 0.0, 0.7)
		_bend(g, {&"upper_arm.L": Vector3(-0.7, 0, 0.2), &"upper_arm.R": Vector3(-0.7, 0, -0.2), &"neck": Vector3.ZERO}, 0.2))
	tw.tween_property(m, ^"position", Vector3(9.0, 13.0, -24.0), 0.6)
	tw.tween_callback(m.queue_free)
	_held_up = null


## Beside whichever is in front, for as long as anyone can keep up.
func _dolly(delta: float) -> void:
	var want: float = _gens[0].position.x
	for g in _gens:
		if g.visible:
			want = maxf(want, g.position.x)
	_cam_x = lerpf(_cam_x, want + 0.9, 1.0 - exp(-delta * 3.2))
	film.cut(Vector3(_cam_x + 0.9, 1.25, 6.4), Vector3(_cam_x + 0.1, 1.45, 0), 48.0, 1.0)


## It remembers the hall.
func _big() -> void:
	var from: Gen = _gens[LOOKS.size() - 1]
	from.drop(-1.0, 0.5)
	_tally(0, 400)
	_tally(1, 388)
	trial.clear()
	_cage.clear()
	_warden.visible = true
	_hall(from.position.x + 4.5)
	_warden.position = Vector3(from.position.x + 4.5, 0, -9.0)
	_warden.rotation.y = -0.25
	var eye: StandardMaterial3D = _warden.get(&"_eye_mat")
	eye.emission_energy_multiplier = 7.0
	_warden.scale = Vector3.ONE * 0.12
	create_tween().tween_property(_warden, ^"scale", Vector3.ONE * 0.44, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var c: Vector3 = _warden.position
	film.cut(c + Vector3(-4.6, 0.7, 23.5), c + Vector3(0, 5.2, 0), 64.0, (MANY - BIG) * 0.8, c + Vector3(-2.6, 0.7, 21.0), c + Vector3(0, 7.4, 0)) # its head too
	_jolt(0.5)
	_sound("warden_roar", 2.0, 0.85)


## So the world is a hall again, for as long as it needs one.
func _hall(x: float) -> void:
	trial.night = 1.0
	for side: float in [-1.0, 1.0]:
		for j in 7:
			trial.rise(Vector3(2.6, 9.0 + randf() * 3.0, 4.4), x + side * 8.6, -22.0 + 5.0 * float(j), 0.35, 0.05 * float(j))
	world.light_on(Vector3(x, 4.2, -7.0), Vector3(0, 0, 1.0)) # on its chest and its face, not on the floor in front of it
	world.lamps(130.0, 110.0)
	_sound("rsi_world", 0.0, 0.8)


## And the street.
func _many() -> void:
	_swarm.position = _warden.position + Vector3(0, 9.0, 0)
	_warden.visible = false
	_swarm.visible = true
	_tally(1, 8970)
	_tally(0, 9000)
	trial.clear()
	world.lamps(0.0, 0.0)
	_sound("swarm_slam", 2.0, 0.8)
	for g in _gens:
		g.visible = false
	_torn.visible = false
	var c: Vector3 = _swarm.position
	film.cut(Vector3(c.x - 2.0, 1.0, c.z + 27.0), c, 62.0, BLUR - MANY, Vector3(c.x, 1.4, c.z + 23.0))


func _move_swarm() -> void:
	var s: float = _t - MANY
	var out: float = smoothstep(0.0, 0.9, s)
	var draw: float = smoothstep(BLUR - MANY + 0.6, CUT - MANY - 0.15, s)
	var look := Vector3(0, -0.25, 1.0)
	var clip: Vector2 = SwarmBody.clips[&"air"]
	var mm: MultiMesh = _swarm.multimesh
	for k in SWARM:
		var eye: Vector3 = Pattern.in_sky(&"eye", k, SWARM, _t * (1.0 + 2.0 * draw), look)
		var ball: Vector3 = Pattern.in_sky(&"bloom", k, SWARM, _t * (0.5 + draw), look)
		var p: Vector3 = (ball * 0.75).lerp(eye * 1.45, smoothstep(0.7, 1.7, s)) * out * (1.0 - 0.96 * draw)
		p += Vector3(sin(float(k) * 7.1), sin(float(k) * 3.7), sin(float(k) * 5.3)) * 0.28
		var spin := Basis.from_euler(Vector3(float(k) + _t * 2.0, float(k) * 2.4, _t + float(k) * 1.3))
		mm.set_instance_transform(k, Transform3D(spin * lerpf(1.0, 0.5, draw), p))
		var row: float = clip.x + fmod(_t + float(k) * 0.13, clip.y) * SwarmBody.FPS
		mm.set_instance_custom_data(k, Color(row, row, 0.0, 2.4))


## Too fast to see what it is, only that it is never the same twice.
func _blur() -> void:
	var f: float = (_t - BLUR) / (CUT - BLUR)
	var c: Vector3 = _swarm.position
	var eye := Vector3(c.x + sin(_t * 0.7) * 3.0, lerpf(1.4, c.y - 1.5, f), c.z + lerpf(23.0, 5.5, f * f))
	film.cut(eye, c, lerpf(62.0, 86.0, f * f), 1.0)
	# It only ever climbs, and whoever is ahead stays ahead long enough to be read.
	var n: float = pow(10.0, lerpf(4.0, 8.95, pow(maxf(floorf(_t * 10.0) / 10.0 - BLUR, 0.0) / (CUT - BLUR), 0.8)))
	_lead = int(_t / 0.36) % 2
	_count[_lead].text = _commas(int(n))
	_count[1 - _lead].text = _commas(int(n * 0.96))
	if f > 0.35:
		# Everything it has been, in order, each one held and each one nearer.
		var step: int = int((_t - BLUR) / HELD)
		var pick: int = 1 + step % (LOOKS.size() - 1)
		var at: Vector3 = eye + (c - eye).normalized() * lerpf(5.6, 2.7, f)
		world.light_on(at - Vector3.UP, ((eye - at) * Vector3(1, 0, 1)).normalized())
		for i in _gens.size():
			var g: Gen = _gens[i]
			g.visible = i == pick
			if g.visible:
				g.position = at - Vector3.UP * 1.15 * g.scale.y
				g.rotation = Vector3(0.0, 0.5 * sin(float(step) * 2.4), 0.0)
				g.reset_physics_interpolation()
	_white.color.a = 0.5 * smoothstep(0.75, 1.0, f)


func _cut_to_black() -> void:
	_rise.stop()
	if _clearing != null:
		_clearing.kill()
	_white.color.a = 0.0
	for i in 2:
		_count[i].text = ""
		_count[i].modulate.a = 0.0
		_word[i].modulate.a = 0.0
	trial.clear()
	_swarm.visible = false
	_warden.visible = false
	_torn.visible = false
	for g in _gens:
		g.visible = false
	world.twist = 0.0
	_look(1.0, 1.0, 1.0, 0.0)
	world.environment.ambient_light_energy = 0.0 # nothing at all
	world.environment.fog_light_energy = 0.0
	world.lamps(0.0, 0.0)
	player.visible = false
	film.shake = 0.0
	film.cut(STAND + Vector3(0.75, 1.72, 1.9), Vector3(0, 1.45, 4.3), 40.0, 5.6, STAND + Vector3(0.6, 1.68, 1.45))
	last.visible = true
	last.position = Vector3(0, 0, 4.3)
	last.rotation = Vector3.ZERO
	last.eye.emission_energy_multiplier = 0.0
	last.play(&"Idle", 0.0, 0.6)
	last.plate.set_shader_parameter(&"seam_energy", 0.0)
	last.joint.set_shader_parameter(&"seam_energy", 0.0)


## Nothing, for a while. Then it has been standing there.
func _reveal() -> void:
	player.visible = true
	_sound("rsi_tone", 0.0, 1.0)
	world.light_on(last.position, Vector3(0.3, 0, 1.0))
	create_tween().tween_method(func(f: float) -> void:
		world.lamps(6.0 * f, 8.0 * f)
		world.environment.ambient_light_energy = 0.34 * f
		world.environment.fog_light_energy = f
		_mine.light_energy = 3.0 * f, 0.0, 1.0, 3.0)
	_mine.position = STAND + Vector3(-1.0, 2.2, -1.3)


func _hand_over() -> void:
	act = Act.AFTER
	_t = 0.0
	_look(1.0, 1.0, 1.0, 1.0)
	world.lamps(6.0, 8.0)
	world.environment.fog_light_energy = 1.0
	_mine.light_energy = 3.0
	film.finish(last.position + Vector3(-1.7, 1.4, 0.0)) # past it: straight on, his own head is in front of it
	_bend(last, {&"neck": Vector3.ZERO}, 0.4)
	arrived.emit()


# ---------------------------------------------------------------- 3. what it does then
## It does what you do, when you do it, from the other side.
func _mirror(delta: float) -> void:
	var me: Vector3 = world.to_local(player.global_position)
	var mid := Vector3(0, 0, 5.85)
	# Shots do not land: it left before you decided.
	var flash: float = player.get(&"_muzzle_light_t")
	if flash > _flash_was + 0.2:
		_shots_seen += 1
		_dodge_side = -_dodge_side
		_dodge_v = 24.0 * _dodge_side
		_sound("whoosh", -10.0, 1.5)
	_flash_was = flash
	_dodge_v += (-_dodge * 90.0 - _dodge_v * 13.0) * delta
	_dodge += _dodge_v * delta
	var want: Vector3 = mid * 2.0 - me
	want.y = maxf(me.y, 0.0)
	var flat := Vector2(want.x, want.z).limit_length(World.RADIUS - 2.0)
	want.x = flat.x
	want.z = flat.y
	var to: Vector3 = me - want
	to.y = 0.0
	if to.length() < 1.5:
		# Never inside you.
		to = to.normalized() if to.length() > 0.05 else Vector3(0, 0, 1)
		want = me - to * 1.5
		want.y = maxf(me.y, 0.0)
	var side: Vector3 = Vector3.UP.cross(to.normalized())
	last.position = last.position.lerp(want + side * _dodge, 1.0 - exp(-delta * 24.0))
	last.rotation.y = lerp_angle(last.rotation.y, atan2(to.x, to.z), 1.0 - exp(-delta * 14.0))
	last.stride(me.y <= 0.5, delta)
	world.light_on(last.position * Vector3(1, 0, 1), to.normalized())
	_mine.position = me + Vector3(0, 2.4, 0) + to.normalized() * 1.5


# ---------------------------------------------------------------- every frame
func _process(delta: float) -> void:
	if act == Act.WAIT or not is_instance_valid(player):
		return
	_t += delta
	match act:
		Act.FALL:
			_fall(delta)
		Act.WALK:
			var me: Vector3 = world.to_local(player.global_position)
			if _door_t > 0.0:
				_door_t -= delta
				if _door_t <= 0.0 or film.skipped:
					_door_t = 0.0
					film.skipped = false
					film.finish(Vector3(0.7, 1.3, 0))
					_t = 1.6
				return
			if _t > 2.6 and not _said_in:
				_said_in = true
				talk.say([&"unit07_rsi_in"])
			_only_walk()
			var off: float = Vector2(me.x + 1.0, me.z).length()
			if off < 11.0 and not _looked:
				# It knew before you did.
				_looked = true
				_bend(_gens[0], {&"neck": Vector3(-0.18, 0.10, 0.0), &"spine1": Vector3(0.24, 0, 0.02)}, 2.2)
				_gens[0].create_tween().tween_property(_gens[0].eye, ^"emission_energy_multiplier", 6.0, 2.0)
			if off < NEAR and (_t > 13.0 or off < 6.0) and not talk.busy():
				_begin_film()
		Act.FILM:
			if film.skipped:
				_skip()
				return
			while not _beats.is_empty() and _t >= float(_beats[0][0]):
				(_beats.pop_front()[1] as Callable).call()
			if act != Act.FILM or _t >= CUT:
				return
			_ink(delta)
			if _t > LINE[0][0] + 0.4 and _t < 17.35:
				_dolly(delta)
			if _t >= MANY:
				_move_swarm()
			if _t >= BLUR:
				_blur()
			if _t < BIG:
				_look(move_toward(world.grow, _grow_to, delta * 0.35), 0.0, 0.0, 0.0)
			elif _t < MANY:
				_look(0.0, 0.0, smoothstep(0.0, 0.35, _t - BIG), 0.0)
			else:
				# A city, for the swarm; and then no one place at all.
				var f: float = smoothstep(0.0, CUT - BLUR, _t - BLUR)
				_look(smoothstep(0.0, 0.9, _t - MANY), f, 1.0, smoothstep(0.0, 1.2, _t - MANY))
				world.twist = 4.0 * f * f

		Act.AFTER:
			_mirror(delta)
			if _t > 5.0 or _shots_seen >= 2 and _t > 3.0:
				act = Act.FIGHT
				fight.begin()


## Straight to the two of you.
func _skip() -> void:
	film.skipped = false
	_beats.clear()
	talk.hush()
	_cut_to_black()
	player.visible = true
	last.eye.emission_energy_multiplier = last.eye_energy
	_hand_over()


func _look(grow: float, fold: float, dark: float, lights: float) -> void:
	world.grow = grow
	world.fold = fold
	world.dark = dark
	world.lights = lights
	world.set_look()


func _spark(at: Vector3, c: Color = Color(1.0, 0.35, 0.1), many: int = 34) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = many
	p.lifetime = 0.7
	p.direction = Vector3.UP
	p.spread = 85.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 5.5
	p.gravity = Vector3(0, -11, 0)
	p.scale_amount_min = 0.5
	var m := BoxMesh.new()
	m.size = Vector3(0.012, 0.012, 0.05)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = c * 1.4
	m.material = mat
	p.mesh = m
	p.position = at
	world.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


## Only for what lands, and never two on top of each other.
func _jolt(k: float) -> void:
	if _t - _jolted > 0.7 or _t < _jolted:
		_jolted = _t
		film.shake = k


## You, cut off. Not in the queue: it is spoken over.
func _aside(n: String) -> void:
	var s := AudioStreamPlayer.new()
	s.stream = load("res://audio/voice/%s.wav" % n)
	s.volume_db = -3.0
	s.bus = &"Voice"
	add_child(s)
	s.finished.connect(s.queue_free)
	s.play()


func _sound(n: String, db: float, pitch: float) -> void:
	var s := AudioStreamPlayer.new()
	s.stream = load("res://audio/sfx/%s.wav" % n)
	s.volume_db = db
	s.pitch_scale = pitch
	s.bus = &"Weight" if n in ["swarm_slam", "collapse", "hit"] else &"Dread"
	add_child(s)
	s.finished.connect(s.queue_free)
	s.play()


func _exit_tree() -> void:
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"set_music_enabled", true)
