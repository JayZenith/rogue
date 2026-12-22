extends Node3D
## The turning point. He finds them; nobody is waiting to be rescued.
## Slow down (pace). Each learns something the other could not (raise). And then
## he asks, and they answer (decide). In that order, because it is the order.

signal go_down()

const Station = preload("res://under/deep_station.gd")
const Film = preload("res://city/swarm_film.gd")
const Talk = preload("res://audio/talk.gd")
const Human = preload("res://city/city_human.gd")
const WayDown = preload("res://city/way_down.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const UP: float = Station.UP
const GOLD := Color(1.0, 0.56, 0.17)
const BLUE := Color(0.30, 0.62, 1.0)
const START := Vector3(-5.0, 0.15, 47.0)
const H := Vector3(-0.5, UP, 7.2) ## where he stands to be looked at
const EYE: float = 1.52
## [who, where]. Maya, Ray, two you work with, the one who will not wear it, everyone else.
const CAST: Array = [[1, Vector2(-0.35, 4.75)], [4, Vector2(0.75, 4.2)], [5, Vector2(2.3, 3.0)], [0, Vector2(-1.5, 3.3)], [3, Vector2(2.6, 4.5)],
	[2, Vector2(0.2, 2.6)], [8, Vector2(3.6, 2.2)], [9, Vector2(-1.4, 1.7)], [7, Vector2(1.0, 0.8)], [12, Vector2(3.4, 0.2)], [11, Vector2(-0.6, -0.2)],
	[16, Vector2(4.8, 1.2)], [6, Vector2(5.4, -3.0)], [10, Vector2(4.0, -4.2)], [14, Vector2(6.8, -12.6)], [15, Vector2(5.4, -14.2)]]
const MAYA: int = 0
const RAY: int = 1
const BEA: int = 2
const SAM: int = 3
const NO: int = 4 ## keeps her own head
## Who has the other handle.
const WITH: Array = [RAY, BEA, SAM]
const BEAT: Array = [1.5, 1.15, 0.0] ## seconds between closings; the last one is yours

enum Act { WALK, MEET, WORK, DOOR, LEAVE }

var act: int = Act.WALK
var station: Station
var player: Node3D
var film: Film
var talk: Talk
var _who: Array[Node3D] = []
var _on: Array[float] = [] ## how much of a thread there is to each
var _deck: Node3D
var _gone: bool = false ## the film has been skipped
var _t: float = 0.0
var _pulse: float = 0.0
var _rate: float = 0.5
var _rush: float = 0.0 ## him, thinking at his own speed
var _threads: ImmediateMesh
var _bright: float = 1.0
var _job: int = -1
var _at_it: bool = false
var _ring: float = -1.0
var _hits: int = 0
var _taps: Array[float] = []
var _echo: float = -1.0
var _flash: float = 0.0
var _missed: int = 0
var _hud: CanvasLayer
var _fade: ColorRect
var _hint: Label
var _dial: Control
var _air: AudioStreamPlayer
var _near: OmniLight3D
var _torch: Array[SpotLight3D] = []
var _left: bool = false


func setup(p_player: Node3D) -> void:
	player = p_player
	station = Station.new()
	add_child(station)
	station.build()
	film = Film.new()
	add_child(film)
	talk = Talk.new()
	add_child(talk)
	_deck = Node3D.new()
	_deck.position.y = UP
	add_child(_deck)
	for k in CAST.size():
		var h: Node3D = Human.new()
		_deck.add_child(h)
		var at: Vector2 = CAST[k][1]
		h.call(&"build", CAST[k][0], PackedVector2Array([at]), 1.4, 0)
		h.set(&"stop_at_end", true)
		h.set(&"face_at", Vector2(H.x, H.z))
		_who.append(h)
		_on.append(0.0)
		if k >= 12:
			h.call(&"clip", &"crouch")
	var mi := MeshInstance3D.new()
	_threads = ImmediateMesh.new()
	mi.mesh = _threads
	mi.extra_cull_margin = 200.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	mi.material_override = m
	add_child(mi)
	_near = OmniLight3D.new()
	_near.light_color = Color(0.55, 0.78, 1.0)
	_near.omni_range = 5.5
	_near.light_energy = 0.9
	_near.light_specular = 0.6
	add_child(_near)
	for k in 2:
		var s := SpotLight3D.new()
		s.light_color = Color(1.0, 0.95, 0.85)
		s.light_energy = 0.0
		s.spot_range = 22.0
		s.spot_angle = 17.0
		s.shadow_enabled = k == 0
		s.position = Vector3(0.75 + 1.5 * float(k), UP + 1.35, 4.2 - 1.2 * float(k))
		add_child(s)
		s.look_at_from_position(s.position, Vector3(-2.6, 1.6, 11.0))
		_torch.append(s)
	_build_hud()
	_air = AudioStreamPlayer.new()
	var st := load("res://audio/sfx/under_air.wav") as AudioStreamWAV
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_end = int(st.get_length() * st.mix_rate)
	_air.stream = st
	_air.bus = &"SFX"
	_air.volume_db = -9.0
	add_child(_air)


func start() -> void:
	_air.play()
	player.global_position = to_global(START)
	player.set(&"velocity", Vector3.ZERO)
	player.set(&"_knockback_velocity", Vector3.ZERO)
	player.set(&"_invulnerability", 2.0)
	player.call(&"set_respawn_position", to_global(START))
	player.reset_physics_interpolation()
	_turn(PI)
	_fade.color.a = 1.0
	_fade.create_tween().tween_property(_fade, ^"color:a", 0.0, 2.2)
	_walk_the_line()


## Down the middle of a dead line, with the water moving.
func _walk_the_line() -> void:
	_gone = false
	film.begin(player)
	_walk(-0.42)
	_cut(Vector3(-3.7, 0.45, 37.5), Vector3(-5.0, 1.15, 47.0), 42.0, 5.0, Vector3(-3.9, 0.5, 36.5), Vector3(-5.0, 1.2, 43.0))
	await _wait(4.6)
	_cut(Vector3(-4.2, 2.5, 48.5), Vector3(-5.0, 1.5, 20.0), 50.0, 3.4, Vector3(-4.4, 2.3, 45.6))
	await _wait(3.2)
	_walk(0.0)
	film.finish(Vector3(-4.0, 1.8, 10.0))
	_say_hint("FIND THEM", 5.0)


# ---------------------------------------------------------------- 1. found
func _meet() -> void:
	act = Act.MEET
	_gone = false
	_say_hint("", 0.0)
	film.begin(player)
	player.global_position = to_global(Vector3(-4.6, 0.15, 14.6))
	player.reset_physics_interpolation()
	_turn(PI)
	var maya: Node3D = _who[MAYA]
	var ray: Node3D = _who[RAY]
	for h in _who.slice(0, 12):
		h.set(&"face_at", Vector2(-4.0, 13.0))
	for k in [2, 5, 6, 9]:
		_who[k].call(&"hold", {"Spine1": Vector3(0.18, 0, 0), "Neck": Vector3(0.1, 0, 0)}, 0.2)
	maya.position = Vector3(3.0, 0.02, -3.0)
	maya.call(&"go", PackedVector2Array([Vector2(3.0, -2.9)]), 1.0, Vector2(-4.0, 13.0))
	# What they see: two blue eyes in a tunnel.
	_cut(Vector3(-2.3, 2.5, 6.4), Vector3(-4.6, 1.35, 14.6), 34.0, 3.8, Vector3(-2.6, 2.4, 7.4))
	_sound("robot_walk", -4.0, 0.8)
	await _wait(0.7)
	_sound("breaker", -8.0, 1.6)
	for s in _torch:
		s.look_at(to_global(Vector3(-4.5, 1.3, 14.6)))
		s.light_energy = 34.0
	var bar: Node3D = _bar(ray)
	talk.say([&"under_who"])
	ray.call(&"hold", {"R UpperArm": Vector3(-1.9, 0, 0.25), "R Forearm": Vector3(-0.5, 0, 0)}, 0.3)
	await _wait(1.5)
	# What he sees.
	_cut(Vector3(-3.0, 1.75, 11.6), Vector3(0.6, UP + 1.35, 3.6), 36.0, 3.0, Vector3(-2.8, 1.8, 11.2))
	await _until_quiet()
	_cut(Vector3(-3.5, 1.75, 11.9), Vector3(-4.6, 1.62, 14.6), 30.0, 3.0, Vector3(-3.6, 1.72, 12.2))
	await _say([&"unit07_under_not"])
	# And through the middle of them:
	maya.call(&"go", PackedVector2Array([Vector2(1.7, 2.0), Vector2(-0.1, 4.9)]), 2.1, Vector2(-4.6, 14.0))
	_cut(Vector3(-1.7, 2.5, 7.4), Vector3(1.4, UP + 1.45, 2.0), 40.0, 5.0, Vector3(-1.5, 2.5, 7.0), Vector3(0.2, UP + 1.45, 4.4))
	await _wait(0.9)
	talk.say([&"under_stop"])
	await _wait(1.6)
	ray.call(&"hold", {}, 0.9)
	get_tree().create_timer(0.8).timeout.connect(func() -> void:
		bar.queue_free()
		_sound("hall_knock", -12.0, 1.9))
	for s in _torch:
		s.create_tween().tween_property(s, ^"light_energy", 1.6, 1.4)
	await _until_quiet()
	for k in [2, 5, 6, 9]:
		_who[k].call(&"hold", {}, 0.8)
	# Up onto the platform. Nobody backs away.
	player.global_position = to_global(H + Vector3(0, 0.02, 1.0))
	player.reset_physics_interpolation()
	_face_him()
	_walk(-0.35)
	_near.light_energy = 1.5
	_cut(Vector3(2.7, UP + 1.45, 7.4), Vector3(-0.45, UP + 1.38, 6.5), 50.0, 5.0, Vector3(2.2, UP + 1.45, 6.6), Vector3(-0.42, UP + 1.38, 5.9))
	await _wait(1.0)
	_walk(0.0)
	_place()
	await _say([&"unit07_under_lost"])
	_on_maya(5.0)
	await _say([&"under_river"], MAYA)
	_on_hero(2.4)
	await _say([&"unit07_under_walk"])
	_on_maya(1.4, 0.5)
	await _wait(1.3)
	await _link_up()


# ---------------------------------------------------------------- 2. slower
func _link_up() -> void:
	var maya: Node3D = _who[MAYA]
	# The case, and what is in it.
	var bands: Node3D = _case()
	_cut(Vector3(0.75, UP + 1.0, 6.7), Vector3(0.05, UP + 0.50, 5.45), 34.0, 6.8, Vector3(0.45, UP + 1.05, 6.45))
	_sound("maya_box", -6.0, 0.9)
	await _say([&"under_case"], MAYA)
	_on_hero(3.2)
	await _say([&"unit07_under_fast"])
	_on_maya(3.2, 0.35)
	await _say([&"under_show"], MAYA)
	# She puts one on.
	WayDown.wear(maya, 0)
	bands.get_child(0).visible = false
	maya.call(&"clip", &"idle")
	_cut(Vector3(0.75, UP + 1.62, 5.85), Vector3(-0.33, UP + 1.60, 4.75), 24.0, 3.4, Vector3(0.62, UP + 1.62, 5.75))
	_sound("lamp_on", -6.0, 1.5)
	await _wait(1.5)
	# All of it at once, the way he always has.
	_on[MAYA] = 1.0
	_rush = 1.0
	_rate = 4.5
	_sound("link_open", 2.0, 1.7)
	_sound("warden_gaze", -14.0, 2.0)
	film.shake = 0.35
	maya.call(&"hold", {"Head": Vector3(0.30, 0, 0.12), "Neck": Vector3(0.16, 0, 0), "Spine1": Vector3(0.10, 0, 0), "R UpperArm": Vector3(-0.7, 0, 0.2), "R Forearm": Vector3(-1.5, 0, 0)}, 0.25)
	await _wait(0.7)
	_side(3.4)
	await _say([&"under_wait"], MAYA)
	# So he does the thing he learned on the floor of a small room.
	_on_hero(4.2)
	_calm(3.0)
	await _wait(1.8)
	_sound("link_tune", -7.0, 0.85)
	maya.call(&"hold", {}, 1.8)
	await _wait(1.6)
	_cut(Vector3(0.45, UP + 1.60, 5.95), Vector3(-0.35, UP + 1.57, 4.75), 26.0, 4.6, Vector3(0.28, UP + 1.60, 5.75))
	_sound("link_open", -4.0, 0.9)
	maya.call(&"look_up", 0.08, 1.4)
	await _wait(0.8)
	await _say([&"under_there"], MAYA)
	_side(3.0)
	await _say([&"under_mine"], MAYA)
	# It goes the other way.
	_sound("link_send", 3.0, 0.8)
	_pulse = 0.0
	_rate = -0.8
	await _wait(0.8)
	station.think(Vector3(-0.4, UP + 1.5, 4.8), 5.0)
	_sound("link_open", 0.0, 0.7)
	_cut(Vector3(-1.5, UP + 1.15, 9.9), Vector3(0.6, UP + 1.9, -6.0), 62.0, 4.6, Vector3(-1.3, UP + 1.5, 10.3), Vector3(0.6, UP + 2.6, -16.0))
	await _wait(2.6)
	await _say([&"unit07_under_what"])
	_on_maya(2.6, 0.3)
	await _say([&"under_me"], MAYA)
	_rate = 0.5
	# Ray has been listening.
	_cut(Vector3(-0.2, UP + 1.55, 5.95), Vector3(0.75, UP + 1.55, 4.2), 32.0, 6.2, Vector3(-0.05, UP + 1.55, 5.75))
	await _say([&"under_ray1"], RAY)
	_put_on(RAY, 1)
	bands.get_child(1).visible = false
	station.know(0)
	_cut(Vector3(3.6, UP + 1.5, 5.6), Vector3(8.8, UP + 1.3, 1.0), 40.0, 5.0, Vector3(4.6, UP + 1.5, 4.8))
	_sound("link_send", 2.0, 1.0)
	await _say([&"unit07_under_see"])
	film.finish(Station.SWITCH[0] + Vector3(0, 1.3, 0))
	for s in _torch:
		s.light_energy = 0.0
	act = Act.WORK
	_give(0)


# ---------------------------------------------------------------- 3. two handles
func _give(k: int) -> void:
	_job = k
	_at_it = false
	_hits = 0
	_missed = 0
	_taps.clear()
	_echo = -1.0
	_ring = -1.0
	_bright = 0.35
	var p: int = WITH[k]
	_put_on(p, p)
	station.know(k)
	var at: Vector3 = Station.SWITCH[k]
	_who[p].call(&"go", _route(p, Vector2(at.x - 0.75, at.z - 1.35)), 3.6, Vector2(at.x, at.z - 1.35))
	# The rest come on behind, further into the light each time.
	if k > 0:
		for i in _who.size():
			if i != p and i < 12:
				var to := Vector2(fmod(float(i) * 1.7, 5.4) + 1.9, at.z + 5.4 + fmod(float(i) * 1.13, 4.6))
				_who[i].call(&"go", _route(i, to), 1.5 + 0.08 * float(i), Vector2(at.x, at.z))
				if i % 3 == 0:
					_put_on(i, i)
	_say_hint("TAKE THE OTHER HANDLE", 0.0)


func _route(i: int, to: Vector2) -> PackedVector2Array:
	var from := Vector2(_who[i].position.x, _who[i].position.z)
	# Inside of the columns, not through them.
	var pts := PackedVector2Array()
	if from.x < 2.2 and to.x > 2.2:
		pts.append(Vector2(2.7, round((from.y - 5.0) / 6.0) * 6.0 + 5.0))
	pts.append(to)
	return pts


func _work(delta: float) -> void:
	var at: Vector3 = Station.SWITCH[_job]
	var me: Vector3 = to_local(player.global_position)
	var mine := Vector3(at.x - 0.75, UP, at.z + 1.35)
	var p: Node3D = _who[WITH[_job]]
	if not _at_it:
		if Vector2(me.x - mine.x, me.z - mine.z).length() < 1.5 and absf(me.y - UP) < 0.6 and player.get(&"_dead") != true:
			if not p.call(&"settled"):
				return # They are coming. There is no hurry.
			_at_it = true
			var pad: Node = player.get(&"player_input")
			pad.set(&"scripted", true)
			pad.set(&"at_ease", true)
			pad.set(&"scripted_motion", Vector2.ZERO)
			pad.set(&"lock_point", to_global(at + Vector3(0, 1.4, 0)))
			player.create_tween().tween_property(player, ^"global_position", to_global(mine), 0.35)
			_turn(PI * 0.5)
			_ring = -1.6
			film.begin(player)
			film.can_skip = false
			_gone = false
			_hud.visible = true
			_cut(at + Vector3(-3.5, 1.62, 2.3), at + Vector3(-0.5, 1.25, -0.1), 46.0, 9.0, at + Vector3(-3.0, 1.55, 1.6))
			p.call(&"clip", &"idle")
			p.call(&"hold", REACH, 0.5)
			_reach(1.0)
			_say_hint("SPACE     TOGETHER" if _job < 2 else "SPACE     THREE TIMES.  THEY WILL FOLLOW", 0.0)
			_dial.visible = true
		return
	_turn(PI * 0.5)
	_dial.queue_redraw()
	_flash = move_toward(_flash, 0.0, delta * 2.2)
	var hit: bool = Input.is_action_just_pressed(&"jump")
	if _auto():
		hit = absf(_ring) < 0.05 and (_missed > 0 or OS.get_environment("ROGUE_UNDER") != "miss") if _job < 2 else _taps.size() < 3 and _t > (_taps[-1] + 0.6 if not _taps.is_empty() else 0.0)
	if _job == 2:
		_lead(hit, delta)
		return
	# It closes at their speed. Wait for it.
	_ring += delta / BEAT[_job]
	if hit and _ring > -0.85:
		if absf(_ring) < 0.20:
			_pull(_hits)
			_ring = -1.0
			return
		_miss()
	elif _ring > 0.30:
		_miss()


const REACH: Dictionary = {"L UpperArm": Vector3(-1.15, 0, 0), "R UpperArm": Vector3(-1.15, 0, 0), "Spine1": Vector3(0.10, 0, 0)}
var _arms: SkeletonModifier3D

## His hands on it too.
func _reach(k: float) -> void:
	if _arms == null:
		_arms = Human.Bend.new()
		(player.get(&"player_model") as Node).find_children("*", "Skeleton3D", true, false)[0].add_child(_arms)
		_arms.set(&"turn", {&"upper_arm.L": Vector3(-0.95, 0, 0), &"upper_arm.R": Vector3(-0.95, 0, 0), &"forearm.L": Vector3(-0.25, 0, 0), &"forearm.R": Vector3(-0.25, 0, 0)})
		_arms.set(&"k", 0.0)
	create_tween().tween_property(_arms, ^"k", k, 0.4)


func _miss() -> void:
	_ring = -1.25
	_missed += 1
	_sound("lamp_buzz", -10.0, 1.3)
	if not talk.busy():
		talk.say([[&"under_miss", &"under_miss2", &"under_miss3"][_job]])


## Yours first, and then the same thing back.
func _lead(hit: bool, delta: float) -> void:
	if _echo < 0.0:
		if hit:
			_taps.append(_t)
			_flash = 1.0
			_sound("link_send", 0.0, 0.8 + 0.12 * float(_taps.size()))
			if _taps.size() == 3:
				_echo = 0.0
				_hits = 0
		return
	_echo += delta
	if _echo > 0.75 + (_taps[_hits] - _taps[0]):
		_pull(_hits)


func _pull(k: int) -> void:
	_hits = k + 1
	_flash = 1.0
	_sound("breaker", 0.0, 0.8 + 0.12 * float(k))
	_sound("link_send", -3.0, 1.0 + 0.12 * float(k))
	var from: float = float(k) / 3.0
	create_tween().tween_method(func(f: float) -> void:
		station.throw(_job, 0, f)
		station.throw(_job, 1, f), from, float(_hits) / 3.0, 0.16)
	if _hits == 3:
		_thrown()


func _thrown() -> void:
	var k: int = _job
	_job = -1
	_dial.visible = false
	_say_hint("", 0.0)
	station.know(k, false)
	await get_tree().create_timer(0.35).timeout
	# Back, to see it go.
	var at: Vector3 = Station.SWITCH[k]
	_turn(PI * 0.5)
	if k < 2:
		_cut(at + Vector3(-5.4, 1.5, 5.6), at + Vector3(-5.0, 2.2, -8.0), 58.0, 2.6, at + Vector3(-5.3, 1.9, 6.2), at + Vector3(-5.0, 2.8, -14.0))
	else:
		_cut(at + Vector3(-6.0, 1.7, 7.5), Station.DOOR + Vector3(0, 2.2, 0), 52.0, 2.6, at + Vector3(-5.8, 1.9, 6.6))
	_sound("under_power", 2.0, 1.0 + 0.05 * float(k))
	station.light_banks([0, 2, 3][k], [2, 3, 5][k])
	await get_tree().create_timer(2.3).timeout
	_who[WITH[k]].call(&"hold", {}, 0.5)
	_reach(0.0)
	film.can_skip = true
	film.finish(Station.SWITCH[mini(k + 1, 2)] + Vector3(-1.5, 1.4, 0))
	if k == 2:
		_door()
		return
	_who[WITH[k + 1]].call(&"speak", true)
	talk.say([[&"under_two", &"under_three"][k]])
	_give(k + 1)


# ---------------------------------------------------------------- 4. the door, and the question
func _door() -> void:
	act = Act.DOOR
	_gone = false
	film.begin(player)
	_bright = 0.55
	var d: Vector3 = Station.DOOR
	var me := Vector3(d.x - 0.2, UP, d.z + 7.6)
	player.global_position = to_global(me)
	player.reset_physics_interpolation()
	_turn(PI)
	# Everyone, in the light, for the first time.
	for i in _who.size():
		var h: Node3D = _who[i]
		if i != NO:
			_put_on(i, i)
		var row: int = i / 5
		var x: float = (float(i % 5) - 2.0) * 1.25 + 0.3 * float(row % 2)
		var to := Vector2(d.x + x + (0.9 if absf(x) < 0.4 and row == 0 else 0.0), d.z + 9.0 + 1.15 * float(row))
		if i == MAYA:
			to = Vector2(me.x + 1.15, me.z - 0.15)
		h.position = Vector3(to.x, 0.02, to.y)
		h.call(&"go", PackedVector2Array([to]), 1.2, Vector2(me.x, me.z) if i != MAYA else Vector2(me.x, me.z - 0.4))
	_cut(me + Vector3(-4.9, 1.0, 1.2), me + Vector3(0.6, 1.35, 3.2), 50.0, 5.6, me + Vector3(-3.6, 1.35, -1.6), me + Vector3(0.4, 1.35, 2.4))
	await _wait(1.0)
	await _say([&"unit07_under_how"])
	_cut(me + Vector3(1.9, 1.62, -1.5), me + Vector3(1.15, 1.56, -0.15), 28.0, 2.8, me + Vector3(1.75, 1.62, -1.35))
	await _say([&"under_all"], MAYA)
	_sound("link_tune", -5.0, 1.0)
	_sound("link_open", -3.0, 0.8)
	_cut(me + Vector3(0.5, 1.9, -3.2), me + Vector3(0.4, 1.5, 3.0), 52.0, 4.0, me + Vector3(0.4, 3.3, -4.4), me + Vector3(0.4, 1.3, 4.0))
	await _wait(3.6)
	# Two tons of door.
	_cut(me + Vector3(-1.35, 0.9, 0.95), d + Vector3(0.2, 2.0, 0), 50.0, 2.4, me + Vector3(-1.25, 0.95, 0.6))
	await _say([&"unit07_under_lift"])
	_cut(me + Vector3(0.1, 1.68, -1.3), me + Vector3(1.15, 1.55, -0.15), 30.0, 3.0, me + Vector3(0.2, 1.68, -1.15))
	await _say([&"under_watch"], MAYA)
	await _heave(d, me)
	await _ask(d, me)


func _heave(d: Vector3, me: Vector3) -> void:
	var on_it: Array[int] = [RAY, BEA, SAM, NO, 5, 6, 7, 8]
	for n in on_it.size():
		var side: float = -1.0 if n % 2 == 0 else 1.0
		var deep: int = n / 2
		# On the two bars, one behind the other, each side leaning out.
		var at := Vector2(d.x + side * (0.30 + 0.72 * float(deep % 2)), d.z + 1.25 + 0.62 * float(deep / 2))
		var h: Node3D = _who[on_it[n]]
		if _gone:
			h.position = Vector3(at.x, 0.02, at.y)
		h.call(&"go", PackedVector2Array([at]), 3.4, Vector2(at.x + side * 6.0, d.z + 0.6))
	_cut(me + Vector3(-2.8, 1.2, -1.4), d + Vector3(0, 1.6, 0), 48.0, 3.6, me + Vector3(-2.3, 1.2, -2.4))
	await _wait(2.6)
	for n in on_it.size():
		_who[on_it[n]].call(&"clip", &"idle")
		_who[on_it[n]].call(&"hold", {"Spine": Vector3(0.30, 0, 0), "Spine1": Vector3(0.22, 0, 0), "L UpperArm": Vector3(-1.05, 0, 0), "R UpperArm": Vector3(-1.05, 0, 0), "Head": Vector3(-0.25, 0, 0)}, 0.5)
	await _wait(0.7)
	var far: Array[float] = [0.0, 0.16, 0.16, 1.0]
	for k in 3:
		match k:
			0: _cut(d + Vector3(-1.9, 1.45, 3.0), d + Vector3(0.1, 1.35, 1.0), 40.0, 2.6, d + Vector3(-1.7, 1.45, 2.8))
			1: _cut(me + Vector3(-0.95, 1.6, -1.35), me + Vector3(0.0, EYE, 0), 30.0, 2.6, me + Vector3(-0.8, 1.6, -1.2))
			2: _cut(me + Vector3(0.9, 1.75, 2.3), d + Vector3(0, 1.7, 0), 48.0, 5.0, me + Vector3(0.7, 1.8, 1.5))
		talk.say([&"under_again"])
		_pulse = 0.0
		await _wait(0.45)
		_sound("under_heave", 2.0, 0.92 + 0.05 * float(k))
		film.shake = 0.3
		var from: float = far[k]
		create_tween().tween_method(station.part, from, far[k + 1], 1.5 if k < 2 else 2.6).set_trans(Tween.TRANS_QUAD)
		if k == 2:
			for n in on_it.size():
				var h: Node3D = _who[on_it[n]]
				var side: float = -1.0 if n % 2 == 0 else 1.0
				h.create_tween().tween_property(h, ^"position:x", h.position.x + side * 1.7, 2.6).set_trans(Tween.TRANS_QUAD)
			_sound("warden_scrape", -5.0, 0.55)
		await _wait(1.9 if k < 2 else 2.8)
	station.part(1.0)
	station.unblock()
	for i in on_it:
		_who[i].call(&"hold", {}, 0.7)


func _ask(d: Vector3, me: Vector3) -> void:
	# A half circle, and he is part of it.
	for i in _who.size():
		var a: float = lerpf(-1.75, 1.75, (float(i) + 0.5) / float(_who.size()))
		var r: float = 2.7 + 0.9 * float(i % 2)
		var to := Vector2(me.x + sin(a) * r, me.z + cos(a) * r)
		match i:
			MAYA: to = Vector2(me.x + 1.0, me.z + 1.15)
			RAY: to = Vector2(me.x - 1.05, me.z + 1.35)
			NO: to = Vector2(me.x - 0.1, me.z + 2.1)
		if _gone:
			_who[i].position = Vector3(to.x, 0.02, to.y)
		_who[i].call(&"go", PackedVector2Array([to]), 2.2, Vector2(me.x, me.z))
	_cut(me + Vector3(1.0, 1.55, 2.5), me + Vector3(0, 1.5, -1.0), 38.0, 3.6, me + Vector3(0.85, 1.55, 2.2))
	await _wait(1.4)
	_turn(0.0)
	_near.light_energy = 1.2
	await _say([&"unit07_city_faster"])
	var her := Vector3(me.x + 1.0, UP, me.z + 1.15)
	_cut(me + Vector3(0.80, 1.62, -0.60), her + Vector3(0, 1.52, 0), 28.0, 3.4, me + Vector3(0.82, 1.61, -0.42))
	await _say([&"city_idea"], MAYA)
	_cut(me + Vector3(1.8, 1.3, 0.2), d + Vector3(0, 1.9, -7.0), 46.0, 3.8, me + Vector3(1.2, 1.35, -0.8))
	_sound("dread_groan", -5.0, 0.6)
	await _say([&"city_under"], MAYA)
	_cut(me + Vector3(-0.80, 1.62, -0.65), me + Vector3(-1.05, 1.56, 1.35), 30.0, 5.4, me + Vector3(-0.85, 1.62, -0.40))
	await _say([&"city_gens"], RAY)
	# This is the one.
	_air.create_tween().tween_property(_air, ^"volume_db", -17.0, 1.5)
	_cut(me + Vector3(0.95, 1.60, 1.75), me + Vector3(0, EYE, 0), 28.0, 6.4, me + Vector3(0.6, 1.58, 1.25))
	await _wait(0.4)
	await _say([&"unit07_under_ask"])
	_cut(me + Vector3(-3.3, 1.65, -0.4), me + Vector3(-1.2, 1.5, 2.4), 40.0, 3.4, me + Vector3(-2.2, 1.6, -0.9), me + Vector3(1.6, 1.5, 2.0))
	await _wait(1.7)
	await _say([&"under_ifno"], RAY)
	_on_him(me, 2.0)
	await _say([&"unit07_under_no"])
	await _wait(0.5)
	var hers := Vector3(me.x - 0.1, UP, me.z + 2.1)
	_cut(hers + Vector3(0.75, 1.58, -1.35), hers + Vector3(0, 1.52, 0), 28.0, 5.0, hers + Vector3(0.6, 1.58, -1.15))
	await _say([&"under_hat"], NO)
	_on_him(me, 2.6)
	await _say([&"unit07_under_hat"])
	_cut(hers + Vector3(0.55, 1.58, -1.10), hers + Vector3(0, 1.53, 0), 26.0, 3.0, hers + Vector3(0.45, 1.58, -1.0))
	await _wait(0.6)
	await _say([&"under_vote"], NO)
	_cut(me + Vector3(0.70, 1.62, -0.45), her + Vector3(0, 1.54, 0), 26.0, 4.0, me + Vector3(0.76, 1.61, -0.25))
	await _say([&"under_go"], MAYA)
	_sound("link_open", 0.0, 1.0)
	_sound("link_tune", -4.0, 1.12)
	_cut(me + Vector3(0.2, 1.0, -4.6), me + Vector3(0.1, 1.5, 1.0), 44.0, 6.0, me + Vector3(0.1, 1.3, -5.6))
	await _say([&"city_breakers"], MAYA)
	# They make way.
	act = Act.LEAVE
	_bright = 0.30
	for i in _who.size():
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var k: float = float(i / 2)
		_who[i].call(&"go", PackedVector2Array([Vector2(d.x + side * (2.0 + 0.35 * fmod(k, 2.0)), d.z + 3.0 + 0.85 * k)]), 1.6, Vector2(d.x, d.z + 1.0))
	film.finish(d + Vector3(0, 1.6, -4.0))
	_turn(PI)
	_say_hint("GO", 4.0)


# ---------------------------------------------------------------- shots
func _on_him(me: Vector3, secs: float) -> void:
	_cut(me + Vector3(0.70, 1.60, 1.45), me + Vector3(0, EYE, 0), 28.0, secs, me + Vector3(0.6, 1.59, 1.32))


## Over his shoulder, on her.
func _on_maya(secs: float, near: float = 0.0) -> void:
	_cut(Vector3(-1.35, UP + 1.72, 7.9 - near), Vector3(-0.35, UP + 1.52, 4.75), 32.0 - 8.0 * near, secs, Vector3(-1.25, UP + 1.70, 7.65 - near))


func _on_hero(secs: float) -> void:
	_cut(Vector3(0.45, UP + 1.62, 4.75), H + Vector3(0, EYE, 0), 29.0, secs, Vector3(0.33, UP + 1.60, 5.0))


func _side(secs: float) -> void:
	_cut(Vector3(2.5, UP + 1.5, 6.3), Vector3(-0.42, UP + 1.42, 5.95), 34.0, secs, Vector3(2.2, UP + 1.5, 6.2))


func _cut(from: Vector3, look: Vector3, fov: float, secs: float, to: Vector3 = Vector3.INF, look_to: Vector3 = Vector3.INF) -> void:
	if not _gone and film.on:
		film.cut(from, look, fov, secs, to, look_to)


# ---------------------------------------------------------------- how a scene is told
## Every step of these goes by at once if the film is skipped, so the place ends
## up the same either way.
func _wait(secs: float) -> void:
	var left: float = secs
	while left > 0.0 and not _over_it():
		await get_tree().process_frame
		left -= get_process_delta_time()


func _over_it() -> bool:
	if film.skipped and not _gone:
		_gone = true
		talk.hush()
	return _gone


func _until_quiet(after: float = 0.25) -> void:
	var most: float = 11.0 # never stuck behind a sound that will not end
	while talk.busy() and most > 0.0 and not _over_it():
		await get_tree().process_frame
		most -= get_process_delta_time()
	await _wait(after)


func _say(lines: Array, who: int = -1) -> void:
	if _over_it():
		return
	talk.say(lines)
	if who >= 0:
		_who[who].call(&"speak", true)
	await _until_quiet()
	if who >= 0:
		_who[who].call(&"speak", false)


func _face_him() -> void:
	for h in _who:
		h.set(&"face_at", Vector2(H.x, H.z))


## Whoever they were, they are where the talking is.
func _place() -> void:
	player.global_position = to_global(H)
	player.set(&"velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	_turn(PI)
	var m: Node3D = _who[MAYA]
	var at: Vector2 = CAST[MAYA][1]
	m.position = Vector3(at.x, 0.02, at.y)
	m.call(&"go", PackedVector2Array([at]), 1.2, Vector2(H.x, H.z))


func _walk(k: float) -> void:
	var pad: Node = player.get(&"player_input")
	pad.set(&"scripted_motion", Vector2(0, k))
	pad.set(&"lock_point", to_global(Vector3(to_local(player.global_position).x, 1.6, -20.0)))


func _turn(yaw: float) -> void:
	var o: Transform3D = player.get(&"orientation")
	o.basis = Basis(Vector3.UP, yaw)
	player.set(&"orientation", o)
	(player.get(&"player_model") as Node3D).global_transform.basis = o.basis


func _put_on(i: int, kit: int) -> void:
	if i == NO or _on[i] > 0.0:
		return
	WayDown.wear(_who[i], kit)
	_on[i] = 0.01
	create_tween().tween_method(func(f: float) -> void: _on[i] = f, 0.01, 1.0, 1.4)
	_sound("link_send", -8.0, 0.9 + 0.05 * float(i % 6))


## He slows down.
func _calm(secs: float) -> void:
	create_tween().tween_method(func(f: float) -> void:
		_rush = f
		_rate = lerpf(0.5, 4.5, f), 1.0, 0.0, secs).set_trans(Tween.TRANS_SINE)


## Whatever was nearest.
func _bar(h: Node3D) -> Node3D:
	var hand := BoneAttachment3D.new()
	hand.bone_name = "Bip01 R Hand"
	h.find_child("Skeleton3D", true, false).add_child(hand)
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.016
	c.bottom_radius = 0.016
	c.height = 0.85
	mi.mesh = c
	mi.material_override = station._mat(Color(0.35, 0.33, 0.31), 0.8, 0.4)
	hand.add_child(mi)
	mi.position = Vector3(0.09, 0.0, 0.0)
	mi.rotation.x = PI * 0.5
	return hand


func _case() -> Node3D:
	var box := Node3D.new()
	add_child(box)
	box.position = Vector3(0.05, UP, 5.45)
	var l := station._lamp(Vector3(0.35, UP + 1.0, 6.0), Color(1.0, 0.80, 0.55), 1.0, 2.2)
	l.name = "CaseLight"
	box.rotation.y = 0.35
	station._box(Vector3(0.62, 0.38, 0.44), Vector3(0, 0.19, 0), station._mat(Color(0.07, 0.075, 0.08), 0.3, 0.5), Vector3.ZERO, box)
	station._box(Vector3(0.56, 0.02, 0.38), Vector3(0, 0.385, 0), station._mat(Color(0.02, 0.02, 0.022), 0.0, 1.0), Vector3.ZERO, box)
	station._box(Vector3(0.62, 0.40, 0.04), Vector3(0, 0.56, -0.26), station._mat(Color(0.07, 0.075, 0.08), 0.3, 0.5), Vector3(-0.25, 0, 0), box)
	var rows := Node3D.new()
	box.add_child(rows)
	box.move_child(rows, 0)
	for k in 6:
		var hoop := TorusMesh.new()
		hoop.inner_radius = 0.066
		hoop.outer_radius = 0.078
		var mi := MeshInstance3D.new()
		mi.mesh = hoop
		mi.material_override = station._mat(Color(0.35, 0.33, 0.30), 0.8, 0.3)
		mi.position = Vector3(-0.18 + 0.18 * float(k % 3), 0.42, -0.09 + 0.18 * float(k / 3))
		mi.rotation = Vector3(0.5, 0.3 * float(k), 0)
		rows.add_child(mi)
		var dot := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.011
		s.height = 0.022
		dot.mesh = s
		dot.material_override = station._glow(GOLD, 1.4)
		dot.position = Vector3(0.072, 0.0, 0.02)
		mi.add_child(dot)
	return rows


# ---------------------------------------------------------------- every frame
func _process(delta: float) -> void:
	if not is_instance_valid(player) or _left:
		return
	_t += delta
	_pulse += delta * _rate
	var me: Vector3 = to_local(player.global_position)
	_near.position = me + Vector3(0, 1.5, 0) + (player.get(&"orientation") as Transform3D).basis.z * 0.9
	match act:
		Act.WALK:
			if not film.on and me.z < 17.5:
				_meet()
		Act.WORK:
			if _job >= 0:
				_work(delta)
		Act.LEAVE:
			if not film.on and me.z < Station.DOOR.z - 4.5:
				_leave()
	_draw_threads()


func _leave() -> void:
	_left = true
	if _arms != null:
		_arms.queue_free()
	talk.hush()
	_sound("whoosh", -2.0, 0.6)
	player.set(&"_invulnerability", 5.0)
	var tw := create_tween()
	tw.tween_property(_fade, ^"color:a", 1.0, 0.6)
	tw.tween_callback(func() -> void: go_down.emit())


## A thin line between two people, and something going along it.
func _draw_threads() -> void:
	_threads.clear_surfaces()
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye: Vector3 = to_local(cam.global_position)
	var a: Vector3 = to_local(player.global_position) + Vector3(0, 1.32, 0)
	var any: bool = false
	for i in _who.size():
		var k: float = _on[i] * _bright
		if _job >= 0 and i == WITH[_job]:
			k = _on[i] * 0.9
		if k < 0.02:
			continue
		if not any:
			_threads.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			any = true
		var b: Vector3 = _deck.position + _who[i].position + Vector3(0, 1.66, 0)
		var sag: float = minf(0.05 * a.distance_to(b), 0.35)
		var hot: Color = GOLD.lerp(Color(0.75, 0.88, 1.0), _rush) if i == MAYA else GOLD
		var last: Vector3 = a
		for s in range(1, 33):
			var f: float = float(s) / 32.0
			var p: Vector3 = a.lerp(b, f) - Vector3(0, sag * 4.0 * f * (1.0 - f), 0)
			if _rush > 0.02 and i == MAYA:
				p += Vector3(sin(f * 25.0 + _t * 47.0), sin(f * 19.0 - _t * 61.0), 0) * 0.022 * _rush * sin(PI * f)
			var run: float = exp(-pow(fposmod(f - _pulse - 0.17 * float(i), 1.0) - 0.5, 2.0) * 60.0)
			var shy: float = 1.0 if i == MAYA and act < Act.DOOR else smoothstep(1.0, 0.80, f) * smoothstep(0.7, 2.2, eye.distance_to(p))
			var w: float = 0.0035 + 0.006 * run + 0.006 * _rush * float(i == MAYA)
			w = minf(w, 0.0022 * eye.distance_to(p))
			var side: Vector3 = (p - last).cross(eye - p).normalized() * w
			_threads.surface_set_color(Color(hot.r, hot.g, hot.b, 1.0) * (0.35 + 2.6 * run + 1.2 * _rush * float(i == MAYA)) * k * shy)
			for v: Vector3 in [last - side, last + side, p + side, last - side, p + side, p - side]:
				_threads.surface_add_vertex(v)
			last = p
	if any:
		_threads.surface_end()


# ---------------------------------------------------------------- on the glass
func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 95
	add_child(_hud)
	_dial = Control.new()
	_dial.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.visible = false
	_dial.draw.connect(_draw_dial)
	_hud.add_child(_dial)
	_hint = Label.new()
	_hint.add_theme_font_override(&"font", ThinBar.lettering())
	_hint.add_theme_font_size_override(&"font_size", 34)
	_hint.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.6))
	_hint.add_theme_constant_override(&"outline_size", 5)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.anchor_right = 1.0
	_hint.anchor_top = 0.80
	_hint.anchor_bottom = 0.80
	_hint.modulate.a = 0.0
	_hud.add_child(_hint)
	var top := CanvasLayer.new()
	top.name = &"ScreenFinish" # a film leaves this one alone
	top.layer = 110
	add_child(top)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.add_child(_fade)


func _say_hint(s: String, secs: float) -> void:
	var tw := _hint.create_tween()
	if s == "":
		tw.tween_property(_hint, ^"modulate:a", 0.0, 0.3)
		return
	_hint.text = s
	tw.tween_property(_hint, ^"modulate:a", 0.9, 0.4)
	if secs > 0.0:
		tw.tween_interval(secs)
		tw.tween_property(_hint, ^"modulate:a", 0.0, 0.8)


## Theirs is gold and it is on its way. Yours is blue and it is waiting.
func _draw_dial() -> void:
	var c := Vector2(_dial.size.x * 0.5, _dial.size.y * 0.62)
	var r: float = _dial.size.y * 0.085
	_dial.draw_circle(c, r * 1.02, Color(0, 0, 0, 0.45))
	_dial.draw_arc(c, r, 0, TAU, 64, Color(BLUE, 0.85).lerp(Color(1, 1, 1), _flash), 6.0 + 6.0 * _flash, true)
	for k in 3:
		_dial.draw_circle(c + Vector2((float(k) - 1.0) * r * 0.45, 0), r * 0.11, Color(GOLD, 1.0) if k < _hits else Color(BLUE, 1.0) if k < _taps.size() else Color(1, 1, 1, 0.22))
	if _job < 2 and _ring > -1.0:
		var q: float = r * (1.0 - _ring * 1.6)
		_dial.draw_arc(c, maxf(q, 2.0), 0, TAU, 64, Color(GOLD, clampf(1.0 + _ring, 0.0, 1.0)), 7.0, true)


func _auto() -> bool:
	return OS.get_environment("ROGUE_UNDER") != ""


func _sound(n: String, db: float, pitch: float) -> void:
	if _gone and film.on:
		return
	var a := AudioStreamPlayer.new()
	a.stream = load("res://audio/sfx/%s.wav" % n)
	a.volume_db = db
	a.pitch_scale = pitch
	a.bus = &"SFX"
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()
