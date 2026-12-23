extends Node3D
## Boss two: the swarm. A newer, bigger model than the Warden's, whole, in every body
## they could build. It means well. People will be kept, fed and safe, and
## nobody will ask them anything again.
##
## 1  The grid goes. They stand up on every roof and run down the walls.
## 2  They leave the ground, and the sky is one animal. A hundred bodies round
##    one mind, always in some shape: a spear, an eye, a wall. Every body costs
##    it; the one the mind is in costs it most.
## 3  Enough of that and they climb into each other and make the Warden.
##    Dig the mind out, and it comes apart into 2 again. Then once more.
## 4  They all stop. It says why it did not matter.

const Difficulty = preload("res://player/difficulty.gd")
const Crowd = preload("res://city/swarm_crowd.gd")
const Giant = preload("res://city/swarm_giant.gd")
const Film = preload("res://city/swarm_film.gd")
const Mind = preload("res://city/swarm_mind.gd")
const Impact = preload("res://effects_shared/impact.gd")
const Pattern = preload("res://city/swarm_patterns.gd")
const Talk = preload("res://audio/talk.gd")
const Fx = preload("res://city/city_swarm_fx.gd")
const Burst = preload("res://city/city_combat_fx.gd")
const HumanScript = preload("res://city/city_human.gd")
const WayDown = preload("res://city/way_down.gd")

const RED := Color(1.0, 0.10, 0.05)
const ROUNDS: Array[int] = [160, 115, 78, 35, 0] ## health at each change: apart, together, apart, together
const PATIENCE: float = 55.0 ## it does not stay apart longer than this
const WING: int = 104 ## in the air, when it is whole
const JUMP_AFTER: int = 4 ## damage a body takes before the mind moves on
const SAFE := Vector3(0.0, 0.15, 35.0)
const SIGNS: Array = [["2.1M PEOPLE", "WILL BE KEPT"], ["FOOD", "ASSIGNED"], ["HOMES", "ASSIGNED"], ["ELECTIONS", "NOT REQUIRED"], ["OPEN PROBLEMS", "0 REMAINING"], ["2035", "LAST HUMAN DECISION"]]

enum Act {WAIT, OPEN, MIND, SHAPING, SHAPE, END, AFTER}

var world: Node3D
var player: Node3D
var act: int = Act.WAIT
var crowd: Crowd
var giant: Giant
var film: Film
var mind: Mind
var talk: Talk

var _t: float = 0.0 ## in this act
var _beats: Array = []
var _mood: float = 0.0
var _mood_to: float = 0.0
var _mood_rate: float = 0.4
var _people: Array = []
var _down_wait: float = 0.0
var _hurt_since: int = 0
var _struck_t: float = 0.0 ## it has just been hit
var _dark: float = 0.0 ## nobody is telling them anything
var _guard: float = 0.0
var _links: MeshInstance3D
var _link_mesh: ImmediateMesh
var _mind_light: OmniLight3D
var _form: StringName = &""
var _ft: float = 0.0
var _members: Array[int] = []
var _form_at := Vector3.ZERO
var _form_dir := Vector3.ZERO
var _form_hit: bool = false
const Clutch = preload("res://effects_shared/clutch.gd")
var _near: float = 99.0 ## how close it has come this time
var _spent: bool = false ## it has hit you once this time
var _form_wait: float = 5.0
var _form_n: int = 0
var _said: Dictionary = {}
var _round: int = 0 ## even: apart, odd: together
var _shot_sum: int = 0
var _chip: float = 0.0
var _take_more: float = 0.0
var _ranks: Array[int] = []
var _wing: Array[int] = []
var _floor_as: StringName = &"orbit"
var _floor_at := Vector3.ZERO
var _sky_as: StringName = &""
var _sky_at := Vector3(0, 17, 6)
var _pat_t: float = 0.0
var _pat_n: int = 0
var _sky_light: OmniLight3D
var _storm_wait: float = 0.0
var _sign_t: float = 0.0
var _sign_n: int = 0
var _fade: ColorRect
var _dying: bool = false
var _sfx_msec: Dictionary = {}
var _last: int = -1
var _chorus: Array[int] = []
var way: WayDown
var _heart: MeshInstance3D
var _heart_mat: StandardMaterial3D
var _beam: MeshInstance3D
var _beam_light: OmniLight3D
var _beam_wait: float = 0.0
var _hum: AudioStreamPlayer
var _target := Vector3.ZERO
var _way_out := Vector3.ZERO
var _door: float = 0.0


func setup(p_world: Node, p_player: Node3D) -> void:
	world = p_world as Node3D
	player = p_player
	crowd = Crowd.new()
	crowd.player = player
	add_child(crowd)
	giant = Giant.new()
	giant.crowd = crowd
	giant.player = player
	add_child(giant)
	film = Film.new()
	add_child(film)
	talk = Talk.new()
	add_child(talk)
	mind = Mind.new()
	mind.name = "CityBoss"
	mind.visible = false
	add_child(mind)
	crowd.struck.connect(_on_struck)
	crowd.landed.connect(_on_landed)
	giant.stepped.connect(_on_step)
	giant.slammed.connect(_on_slam)
	_build_screen()
	_link_mesh = ImmediateMesh.new()
	_links = MeshInstance3D.new()
	_links.mesh = _link_mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	_links.material_override = m
	_links.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 60, 120))
	_links.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_links)
	_mind_light = OmniLight3D.new()
	_mind_light.light_color = Color(1.0, 0.22, 0.12)
	_mind_light.omni_range = 11.0
	_mind_light.light_energy = 0.0
	add_child(_mind_light)
	_sky_light = OmniLight3D.new()
	_sky_light.light_color = RED
	_sky_light.omni_range = 30.0
	_sky_light.light_energy = 0.0
	add_child(_sky_light)
	_build_sky()
	_ready_block.call_deferred()


func _ready_block() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	crowd.survey()
	for b: Node3D in world.get_buildings():
		var tiers: Array = []
		for s: Node3D in b.get_sections():
			var d: Dictionary = {"size": Vector3.ONE, "y": 0.0}
			var shape := s.find_children("*", "CollisionShape3D", true, false)
			if shape.is_empty():
				continue
			var box := (shape[0] as CollisionShape3D).shape as BoxShape3D
			d["size"] = box.size
			d["y"] = crowd.to_local((shape[0] as Node3D).global_position).y - box.size.y * 0.5
			tiers.append(d)
		var base := Vector3(b.position.x, 0.0, b.position.z)
		var in_x := Vector3(-signf(base.x), 0, 0)
		for u: float in [-6.4, -3.2, 0.0, 3.2, 6.4]:
			crowd.add_lane(base, tiers, in_x, u)
		if absf(base.z - 8.0) > 1.0:
			var in_z := Vector3(0, 0, signf(8.0 - base.z))
			for u: float in [-6.0, -2.0, 2.0, 6.0]:
				crowd.add_lane(base, tiers, in_z, u)
		b.connect(&"section_collapsed", _on_tower)
	for u: float in [-9.0, -6.6, -4.2, -1.5, 1.5, 4.2, 6.6, 9.0]:
		crowd.add_lane(Vector3(0, 0, -12), [{"size": Vector3(22, 9.5, 16.8), "y": 0.0}], Vector3(0, 0, 1), u)
		# The roof stops short of the sign it carries.
		crowd.lanes[-1]["points"][0] = Vector3(u, 9.5, -4.75)
	# Stand on the roof there actually is.
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for l: Dictionary in crowd.lanes:
		var top: Vector3 = l["points"][0]
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(to_global(top + Vector3.UP * 30.0), to_global(top + Vector3.DOWN * 4.0), 1))
		if not hit.is_empty():
			l["points"][0] = Vector3(top.x, to_local(hit["position"]).y, top.z)
	(load("res://city/zoo.gd") as Script).call(&"warm")


func start() -> void:
	if act != Act.WAIT:
		return
	while crowd.lanes.is_empty():
		await get_tree().process_frame
	_people = world.get_humans().filter(func(h: Variant) -> bool: return is_instance_valid(h))
	_go(Act.OPEN)
	film.begin(player)
	if OS.get_cmdline_user_args().has("--swarm-after"):
		_just_after()
		return
	_opening()
	if OS.get_cmdline_user_args().has("--swarm-end"):
		_near_the_end()


## Dev shortcut (`-- --city --swarm-after`): the fight is won.
func _just_after() -> void:
	world.set_power(false)
	_mood = 0.62
	mind.state = 3
	_sky_as = &""
	crowd.hunting = false
	world.set_sign("GENERATION 934,118,207", "TRAINING")
	_send_away()
	_after()


## Dev shortcut (`-- --city --swarm-end`): one last form, a few shots from down.
func _near_the_end() -> void:
	await get_tree().process_frame
	_skip()
	while act != Act.MIND:
		await get_tree().process_frame
	_round = 2
	_wear(150.0)
	while act != Act.SHAPE:
		await get_tree().process_frame
	mind.health = 12
	print("swarm: last form, ", mind.health)


func is_squad_active() -> bool:
	return act >= Act.OPEN and act < Act.END


func _go(next: int) -> void:
	act = next
	_t = 0.0
	_dark = 0.0
	_beats.clear()


# ---------------------------------------------------------------- 1. the roofs
func _opening() -> void:
	var order: Array = range(crowd.lanes.size())
	order.shuffle()
	# The ones over the sign first.
	for k in 12:
		order.push_front(crowd.lanes.size() - 1 - k % 8)
	var w: float = 5.4 + _len(&"city_who") + _len(&"city_dishes")
	film.cut(Vector3(3.0, 3.0, 12.0), Vector3(0.0, 7.0, -4.0), 38.0, 3.0, Vector3(2.0, 3.0, 9.5))
	_beats = [
		[0.0, func() -> void:
			_sound("breaker", 2.0, 0.7)
			world.set_power(false)
			_mood_to = 0.45
			_mood_rate = 2.2
			world.set_sign(SIGNS[0][0], SIGNS[0][1])],
		[2.6, func() -> void:
			# From down here, with everybody else.
			_onlookers()
			film.cut(Vector3(1.0, 1.55, 11.2), Vector3(0.0, 4.4, -4.0), 56.0, 2.6, Vector3(0.6, 1.5, 9.9), Vector3(0.0, 5.6, -4.0))
			_mood_to = 1.0
			_mood_rate = 0.5
			_sound("dread_dark", 0.0, 0.8)],
		[4.9, func() -> void:
			# Their faces, from the front.
			talk.say([&"city_who", &"city_dishes"])
			var l := OmniLight3D.new()
			l.light_color = Color(0.90, 0.95, 1.0)
			l.light_energy = 3.4
			l.omni_attenuation = 0.6
			l.omni_range = 5.0
			l.position = Vector3(1.4, 2.6, 4.6)
			add_child(l)
			get_tree().create_timer(w - 4.0).timeout.connect(l.queue_free)
			film.cut(Vector3(0.75, 1.42, 4.6), Vector3(-0.1, 1.55, 7.1), 32.0, w - 4.9, Vector3(0.45, 1.44, 4.95), Vector3(0.0, 1.56, 7.1))],
		[w, func() -> void:
			_sound("swarm_turn", 0.0, 1.0)
			talk.say([&"swarm_open1"])],
		[w + 0.4, func() -> void:
			film.cut(Vector3(3.6, 12.6, -8.0), Vector3(-1.5, 4.0, 20.0), 52.0, 5.0, Vector3(2.0, 12.0, -6.9))],
	]
	_beats.append_array(_the_offer(w + _len(&"swarm_open1") + 0.3))
	var z: float = _offer_over
	_beats.append_array([
		[z, func() -> void:
			_zoo.call(&"light", false)
			film.cam_look(null)
			_shake(0.25)
			_sound("glass_wall", -4.0, 1.3)
			talk.cut_to([&"unit07_city_go"])
			# Him, from in front.
			var me: Vector3 = to_local(player.global_position)
			var f: Vector3 = (player.get(&"player_model") as Node3D).global_basis.z.normalized()
			var side: Vector3 = f.cross(Vector3.UP)
			film.cut(me + f * 2.3 + side * 0.7 + Vector3.UP * 1.35, me + Vector3.UP * 1.45, 34.0, 2.4, me + f * 1.6 + side * 0.45 + Vector3.UP * 1.42, me + Vector3.UP * 1.5)],
		[z + 2.0, func() -> void:
			_sound("swarm_feet", 0.0, 1.0)
			film.cut(Vector3(25.5, 1.2, 12.5), Vector3(31.0, 19.0, 7.0), 66.0, 3.0, Vector3(22.5, 1.2, 14.0), Vector3(30.0, 7.0, 7.0))
			# Down the wall you are looking at, and then everywhere.
			for k in crowd.lanes.size():
				if (crowd.lanes[k]["base"] as Vector3).distance_to(Vector3(36.5, 0, 8.0)) < 1.0:
					for n in 4:
						var i: int = crowd.perch(k, randf_range(-1.5, 1.5))
						if i >= 0:
							_beats.push_front([_t + 0.2 * float(n), crowd.descend.bind(i)])
			_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])],
		[z + 2.3, func() -> void:
			_pour(26)
			_scatter()
			film.shake = 0.4
			_panic()],
		[z + 4.3, func() -> void:
			# Straight at you, and past.
			var n: int = 2
			_pair = [null, null]
			for h: Variant in _people:
				if is_instance_valid(h) and h.is_fleeing() and _pair[h._her] == null:
					_pair[h._her] = h
					h.face([&"cm", &"cw"][h._her])
			for h: Variant in _people:
				if is_instance_valid(h) and h.is_fleeing():
					# The first two are the ones it is about.
					# Nobody runs through them, or through the lens.
					var side: float = fmod(float(n) * 0.618, 1.0)
					var from := Vector2(-6.4 + 3.6 * side if n % 3 else 5.4 + 1.6 * side, 31.5 - 0.95 * float(n))
					if h == _pair[0]:
						from = Vector2(1.0, 29.2)
					elif h == _pair[1]:
						from = Vector2(0.1, 26.9)
					elif h.human_index % 6 == _pair[h._her].human_index % 6:
						from.y = 35.0 + 0.8 * float(n % 4) # gone before we look closely
					h.rush_from(from)
					n += 1
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.80, 0.66)
			l.light_energy = 4.0
			l.omni_range = 15.0
			l.position = Vector3(3.0, 3.6, 38.5)
			add_child(l)
			get_tree().create_timer(6.8).timeout.connect(l.queue_free)
			film.cut(Vector3(2.6, 1.15, 40.4), Vector3(0.0, 1.35, 28.0), 42.0, 1.5, Vector3(2.4, 1.1, 39.6), Vector3(0.4, 1.0, 30.6))],
		[z + 4.9, _somebody_falls],
		[z + 5.9, func() -> void:
			var at: Vector3 = _pair[0].position if is_instance_valid(_pair[0]) else Vector3(1.0, 0, 31.0)
			film.cut(at + Vector3(1.7, 0.95, 3.4), at + Vector3(-0.25, 0.85, 0), 36.0, 4.2, at + Vector3(1.2, 1.05, 2.9), at + Vector3(-0.2, 1.05, 0.3))],
		[z + 10.4, func() -> void:
			# And the rest go up.
			_sky_as = &"funnel"
			_sky_at = Vector3(0, 1, 4)
			_fill_sky(WING)
			_sound("warden_inhale", 2.0, 0.7)
			film.cut(Vector3(0.0, 1.3, 33.0), Vector3(0.0, 9.0, 4.0), 64.0, 5.4, Vector3(0.0, 1.5, 29.0), Vector3(0.0, 15.5, 4.0))],
		[z + 12.7, func() -> void:
			_sky_as = &"eye"
			_sky_at = Vector3(0, 16, 4)
			_sound("swarm_turn", 3.0, 0.7)],
		[z + 15.3, _hand_over],
	])
	for k in 58:
		_beats.append([2.2 + 3.0 * pow(float(k) / 58.0, 0.6), _stand_up.bind(int(order[k % order.size()]), k)])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


var _zoo: Node3D
var _offer_over: float = 0.0
const ZOO := Vector3(0, -300, 0)


func _len(line: StringName) -> float:
	return (load("res://audio/voice/%s.wav" % line) as AudioStream).get_length()


## It does not threaten anybody. It shows them the room.
func _the_offer(from: float) -> Array:
	var t1: float = from
	var t2: float = t1 + _len(&"swarm_zoo1") + 0.35
	var t3: float = t2 + _len(&"swarm_zoo2") + 0.35
	var t4: float = t3 + _len(&"swarm_zoo3") + 0.35
	var t5: float = t4 + _len(&"unit07_city_zoo") + 0.6
	_offer_over = t5 + _len(&"swarm_zoo4") + 0.5
	var z: Vector3 = ZOO
	return [
		[0.9, func() -> void:
			_zoo = (load("res://city/zoo.gd") as Script).new()
			_zoo.position = ZOO
			add_child(_zoo)
			_zoo.call(&"build")],
		[t1, func() -> void:
			# A room. Somebody is home. Nothing is wrong with it.
			_zoo.call(&"light", true)
			film.cam_look(_zoo.get(&"env"))
			talk.say([&"swarm_zoo1"])
			film.cut(z + Vector3(-0.35, 1.30, -1.35), z + Vector3(0.75, 0.95, -2.9), 36.0, t2 - t1, z + Vector3(-0.95, 1.55, 0.75), z + Vector3(0.45, 1.05, -2.9))],
		[t2, func() -> void:
			# And there is the glass, and there is what is on it, and who is outside.
			_sound("glass_wall", -8.0, 0.8)
			talk.say([&"swarm_zoo2"])
			film.cut(z + Vector3(2.6, 1.05, 1.9), z + Vector3(1.4, 0.75, -0.6), 40.0, t3 - t2, z + Vector3(3.7, 1.7, 3.5), z + Vector3(0.4, 1.25, -1.0))],
		[t3, func() -> void:
			# Next door.
			talk.say([&"swarm_zoo3"])
			film.cut(z + Vector3(5.0, 1.45, 1.9), z + Vector3(5.6, 1.15, -1.3), 40.0, t4 - t3, z + Vector3(6.4, 1.6, 3.6), z + Vector3(5.6, 1.4, -1.3))],
		[t4 - 1.1, func() -> void:
			# And next door to that.
			_sound("dread_dark", 2.0, 0.6)
			film.cut(z + Vector3(9.0, 3.4, 8.0), z + Vector3(-24.0, 5.0, 2.0), 62.0, t5 - t4 + 1.3, z + Vector3(17.0, 19.0, 9.6), z + Vector3(-34.0, 12.0, 8.0))],
		[t4, func() -> void: talk.say([&"unit07_city_zoo"])],
		[t5, func() -> void:
			talk.say([&"swarm_zoo4"])
			film.cut(z + Vector3(-4.0, 1.5, 3.4), z + Vector3(-4.9, 1.25, -1.6), 40.0, _offer_over - t5, z + Vector3(-3.6, 0.95, 1.75), z + Vector3(-3.95, 0.72, 0.0))],
	]


func _stand_up(lane: int, k: int) -> void:
	crowd.perch(lane, randf_range(-1.3, 1.3))
	if k % 9 == 0:
		_sound("lamp_buzz", -9.0, randf_range(0.7, 1.2))


func _pour(n: int) -> void:
	var up: Array = range(Crowd.MAX).filter(func(i: int) -> bool: return crowd.state[i] == Crowd.PERCH)
	up.shuffle()
	for i: int in up.slice(0, n):
		_beats.append([_t + randf() * 2.4, crowd.descend.bind(i)])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


## Three of them stop, and look where the noise is. One films it. One recognises somebody.
func _onlookers() -> void:
	var men: Array = _people.filter(func(h: Variant) -> bool: return is_instance_valid(h) and h._her == 0)
	var women: Array = _people.filter(func(h: Variant) -> bool: return is_instance_valid(h) and h._her == 1)
	if men.size() > 1 and women.size() > 0:
		for a: Array in [[women[0], Vector2(-0.45, 7.0), &"cw", &"tense"], [men[0], Vector2(0.55, 7.25), &"cm", &"idle"], [men[1], Vector2(-1.55, 7.9), &"none2", &"film"]]:
			var h: Node3D = a[0]
			h.position = Vector3(a[1].x, h.position.y, a[1].y)
			h._yaw = PI
			h.rotation.y = PI
			h.face(a[2])
			h.stare(Vector2(a[1].x * 0.5, -8.0), 0.42, a[3])
	for h: Variant in _people:
		if is_instance_valid(h):
			h.stare(Vector2(0.0, -8.0), 0.42)


var _pair: Array = [null, null]


## One goes down. One comes back.
func _somebody_falls() -> void:
	if not is_instance_valid(_pair[0]) or not is_instance_valid(_pair[1]):
		return
	var a: Node3D = _pair[0]
	var b: Node3D = _pair[1]
	a.trip(2.7)
	b.stop_for(a, 6.0)
	talk.say([&"city_up", &"city_leave", &"city_shutup"])


## Everybody at once, and then the ones you can pick out. Two scream. The rest have something to say.
func _panic() -> void:
	_sound("panic_crowd", -7.0, 1.0)
	var them: Array = _people.filter(func(h: Variant) -> bool: return is_instance_valid(h))
	them.shuffle()
	for k in mini(them.size(), 10):
		var h: Node3D = them[k]
		var file: String = "shout_%d" % (([1, 3, 5, 7] if h._her == 0 else [2, 4, 6, 8])[(k / 2) % 4]) if k > 1 else "panic_%d" % ([5, 1][h._her])
		get_tree().create_timer(0.25 + 0.85 * float(k) + randf() * 0.4, false).timeout.connect(func() -> void:
			if is_instance_valid(h) and h.is_inside_tree() and h.is_fleeing() and not _pair.has(h):
				h.shout(load("res://audio/sfx/%s.wav" % file)))
	get_tree().create_timer(10.0).timeout.connect(_sound.bind("panic_far", -14.0, 1.0))


## Everyone who can still run, runs.
func _scatter() -> void:
	world.open_gate()
	HumanScript.round_him = player
	for h: Variant in _people:
		if is_instance_valid(h):
			h.run_out()


var _mouth: StaticBody3D ## nobody is thrown down the subway in the middle of it

func _shut_the_mouth() -> void:
	_mouth = StaticBody3D.new()
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(9.0, 30.0, 0.6)
	c.shape = b
	_mouth.add_child(c)
	_mouth.position = Vector3(0, 15.0, 48.6)
	add_child(_mouth)


func _hand_over() -> void:
	_shut_the_mouth()
	if is_instance_valid(_zoo):
		_zoo.queue_free()
	film.cam_look(null)
	film.finish(Vector3(0.0, 3.0, -4.0))
	_mood = 1.0
	world.set_mood(1.0)
	_begin_mind()


# ---------------------------------------------------------------- the people
## Nobody hunts them. Nobody goes round them either.
func _watch_people(delta: float) -> void:
	for h: Variant in _people:
		if not is_instance_valid(h) or not h.is_fleeing():
			continue
		for i in Crowd.MAX:
			if crowd.state[i] == Crowd.HUNT and crowd.pos[i].distance_squared_to(h.position) < 0.8 and crowd.vel[i].length() > 4.5 and randf() < 0.8 * delta:
				h.trample(crowd.vel[i] * 0.7)
				_sound("hit", -4.0, 0.7)
				break


## New ones come up off the roofs, but never as fast as you can take them.
func _keep_up(delta: float, want: int) -> void:
	_down_wait -= delta
	if _down_wait > 0.0:
		return
	_down_wait = 0.30
	if crowd.count(Crowd.PERCH) < 12:
		crowd.perch(randi() % crowd.lanes.size(), randf_range(-1.3, 1.3))
	var up: int = crowd.count(Crowd.FLY)
	if up < want:
		_fill_sky(mini(up + 2, want))


## How much of it is left: you can see the fight in the size of it.
func _whole() -> int:
	var top: float = float(ROUNDS[_round])
	var end: float = float(ROUNDS[mini(_round + 1, ROUNDS.size() - 1)])
	return int(lerpf(float(WING) * 0.55, float(WING), clampf((float(mind.health) - end) / maxf(top - end, 1.0), 0.0, 1.0)))


## Up off the roofs until there are this many in the air.
func _fill_sky(want: int) -> void:
	var need: int = want - crowd.count(Crowd.FLY)
	for i in Crowd.MAX:
		if need > 0 and crowd.state[i] == Crowd.PERCH:
			crowd.launch(i, Vector3(randf_range(-3, 3), 14.0, randf_range(-3, 3)))
			need -= 1
	while need > 0:
		var i: int = crowd.perch(randi() % crowd.lanes.size(), randf_range(-1.3, 1.3))
		if i < 0:
			return
		crowd.launch(i, Vector3(randf_range(-3, 3), 14.0, randf_range(-3, 3)))
		need -= 1


# ---------------------------------------------------------------- the patterns
func _next_pattern() -> void:
	_pat_t = 0.0
	_floor_as = Pattern.FLOOR[_pat_n % Pattern.FLOOR.size()]
	_sky_as = Pattern.SKY[_pat_n % Pattern.SKY.size()]
	_pat_n += 1
	_ranks.clear()
	_sound("whoosh", -3.0, 0.55)
	_sound("swarm_jump", -5.0, 0.6)


## The dead out, the new in at the end; everyone behind a gap moves up one.
func _muster(list: Array[int], which: int, about: Vector3) -> void:
	var fresh: bool = list.is_empty()
	var has: Dictionary = {}
	for k in range(list.size() - 1, -1, -1):
		var i: int = list[k]
		if crowd.state[i] != which or i == crowd.mind or _members.has(i):
			list.remove_at(k)
		else:
			has[i] = true
	for i in Crowd.MAX:
		if crowd.state[i] == which and i != crowd.mind and not has.has(i) and not _members.has(i):
			list.append(i)
	if fresh:
		list.sort_custom(func(a: int, b: int) -> bool: return atan2(crowd.pos[a].x - about.x, crowd.pos[a].z - about.z) < atan2(crowd.pos[b].x - about.x, crowd.pos[b].z - about.z))


func _patterns(delta: float) -> void:
	if _dark > 0.0 and act == Act.MIND:
		return # they hang where they were
	_pat_t += delta
	var p: Vector3 = to_local(player.global_position)
	if act == Act.MIND:
		if _pat_t > 7.5 and _form == &"":
			_next_pattern()
		_floor_at = Vector3(p.x, 0, p.z)
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null and not _form in [&"storm", &"gaze"]:
			# In front of you, wherever that is.
			var look: Vector3 = -cam.global_basis.z
			look.y = 0.0
			var c: Vector3 = p + look.normalized() * 30.0
			c = Vector3(clampf(c.x, -11, 11), 14.5, clampf(c.z, -3, 50))
			_sky_at = _sky_at.lerp(c, 1.0 - exp(-0.9 * delta))
	elif act == Act.SHAPE:
		_floor_as = &"ring"
		_floor_at = Vector3(p.x, 0, p.z)
		_sky_as = &"halo"
		_sky_at = giant.core_at + Vector3.UP * 4.5
	_muster(_ranks, Crowd.HUNT, _floor_at)
	var n: int = _ranks.size()
	for k in n:
		var at: Vector3 = _floor_at + Pattern.on_floor(_floor_as, k, n, _t)
		for pull in 6:
			if crowd.is_open(at):
				break
			at = at.lerp(_floor_at, 0.2)
		crowd.slot[_ranks[k]] = at
		if not crowd._striking.has(_ranks[k]):
			crowd.glow[_ranks[k]] = _ripple(k)
	if crowd.mind >= 0 and crowd.state[crowd.mind] == Crowd.FLY:
		crowd.goal[crowd.mind] = _heart_at(p)
	_muster(_wing, Crowd.FLY, _sky_at)
	n = _wing.size()
	for k in n:
		var at: Vector3 = _sky_at + Pattern.in_sky(_sky_as, k, n, _t, p - _sky_at) * (1.0 if _sky_as in [&"funnel", &"halo"] else 1.08)
		at.y = maxf(at.y, 1.0)
		at.x = clampf(at.x, -25.0, 25.0)
		crowd.goal[_wing[k]] = at
		crowd.glow[_wing[k]] = _ripple(k)
	_sky_light.position = _sky_at + (Vector3.UP * 8.0 if _sky_as == &"funnel" else Vector3.ZERO)
	_sky_light.light_energy = move_toward(_sky_light.light_energy, 5.0 * minf(float(n) / 30.0, 1.0), delta * 4.0)


## Where the mind keeps itself: the middle of whatever they are being.
func _heart_at(p: Vector3) -> Vector3:
	match _form:
		&"storm": return _sky_at + Vector3(sin(_t * 1.6) * 3.0, 11.0 + sin(_t * 2.1) * 2.0, cos(_t * 1.6) * 3.0)
		&"gaze": return _sky_at + (p - _sky_at).normalized() * 3.2
		&"spear", &"curtain": return _target
	return _sky_at + Vector3(sin(_t * 0.7) * 2.4, sin(_t * 1.1) * 1.6, cos(_t * 0.6) * 2.4)


## One thought, going down the line.
func _ripple(k: int) -> float:
	return 1.0 + 1.0 * pow(maxf(sin(_t * 4.0 - float(k) * 0.32), 0.0), 6.0)


func _on_landed(i: int, at: Vector3) -> void:
	if crowd.tag[i] == 1:
		# Thrown, or jumped, at where you were.
		crowd.tag[i] = 0
		_sound_at_most("collapse", -10.0, randf_range(1.2, 1.5), 90)
		Fx.spawn_shock(self, to_global(at + Vector3.UP * 0.1), RED, 2.2, 0.3)
		var p: Vector3 = to_local(player.global_position)
		if p.distance_to(at) < 2.0:
			player.call(&"_apply_damage", 11.0, 0.7, 1.0, (p - at).normalized() * 9.0)
		# And up again.
		get_tree().create_timer(randf_range(0.5, 1.1)).timeout.connect(func() -> void:
			if act < Act.END and crowd.state[i] == Crowd.HUNT:
				crowd.launch(i, Vector3(randf_range(-3, 3), 15.0, randf_range(-3, 3))))


# ---------------------------------------------------------------- 2. one mind
func _begin_mind() -> void:
	_go(Act.MIND)
	_next_pattern()
	crowd.hunting = false
	# Everyone still on the street leaves it.
	for i in Crowd.MAX:
		if crowd.state[i] in [Crowd.HUNT, Crowd.HOLD, Crowd.WALL]:
			crowd.launch(i, Vector3(randf_range(-4, 4), randf_range(12.0, 20.0), randf_range(-4, 4)))
	_sound("swarm_spear", -4.0, 0.7)
	_beats = [[0.6, func() -> void:
		mind.visible = true
		mind.state = 2
		_move_mind()
		if _round == 0:
			talk.say([&"unit07_city_mind"])]]
	_form_wait = 4.0


func _move_mind() -> void:
	var home: Vector3 = _heart_at(to_local(player.global_position))
	var best: int = -1
	var score: float = INF
	for i in Crowd.MAX:
		if crowd.state[i] == Crowd.FLY and i != crowd.mind:
			var d: float = crowd.pos[i].distance_to(home) + randf() * 6.0
			if d < score:
				score = d
				best = i
	var was: int = crowd.mind
	if was >= 0 and crowd.state[was] == Crowd.FLY:
		crowd.glow[was] = 1.0
	crowd.mind = best
	_hurt_since = 0
	_guard = 0.12
	if best < 0:
		return
	_sound("swarm_jump", 0.0, randf_range(0.9, 1.1))
	# You should not have to hunt for it.
	Burst.spawn_pulse(self, to_global(crowd.chest(best)), RED, 4.5, 0.6)
	Fx.spawn_shock(self, to_global(crowd.chest(best)), RED, 5.0, 0.5)


func _mind_act(delta: float) -> void:
	_keep_up(delta, _whole())
	if mind.state != 2:
		return
	_guard -= delta
	_struck_t = maxf(_struck_t - delta, 0.0)
	if _dark > 0.0:
		_grope(delta)
		return
	if crowd.mind < 0 or crowd.state[crowd.mind] == Crowd.OFF or crowd.state[crowd.mind] == Crowd.DOWN:
		_move_mind()
	if crowd.mind >= 0:
		crowd.glow[crowd.mind] = 3.4 + 0.5 * sin(_t * 13.0) + 9.0 * _struck_t / 0.16
		mind.at = to_global(crowd.chest(crowd.mind))
	if mind.health <= ROUNDS[_round + 1] or (_t > PATIENCE and _form == &""):
		_begin_shape()
		return
	if mind.health <= 138:
		_line(&"more", [&"swarm_more"])
	if _round == 0 and _t > 11.0:
		_line(&"down", [&"radio_down1", &"unit07_down1", &"radio_down2"])
	if _round == 0 and _said.has(&"down") and _t > 26.0:
		_line(&"six", [&"swarm_model", &"unit07_city_six"])
	if _round == 2 and _t > 3.0:
		_line(&"deep", [&"radio_deep"])
	if _round == 2 and _said.has(&"deep"):
		_line(&"why", [&"swarm_why", &"unit07_city_side"])
	_formations(delta)


# ---- What they do together
const FORMS: Array[StringName] = [&"spear", &"gaze", &"curtain", &"strafe", &"storm", &"rain"]
const CHARGE: float = 1.55 ## how long the spear points before it goes
const SPEED: float = 38.0

func _formations(delta: float) -> void:
	if _form == &"":
		_form_wait -= delta
		if _form_wait <= 0.0 and not talk.busy() or _form_wait < -4.0:
			_form_n += 1
			_form = FORMS[(_form_n - 1) % FORMS.size()]
			_ft = 0.0
			_form_hit = false
			_spent = false
			_near = 99.0
			_call_form()
		return
	_ft += delta
	var p: Vector3 = to_local(player.global_position)
	var alive: Array[int] = []
	for i in _members:
		if crowd.state[i] == Crowd.FLY:
			alive.append(i)
	match _form:
		&"spear": _spear(p, alive)
		&"gaze": _gaze(p, delta)
		&"curtain": _curtain(p, alive)
		&"strafe":
			# Two arrowheads, one from each side, through where you stood.
			var s: float = -27.0 + maxf(_ft - 0.9, 0.0) * 19.0
			for k in _members.size():
				var i: int = _members[k]
				if crowd.state[i] != Crowd.FLY:
					continue
				var dir: Vector3 = _form_dir * (1.0 if k % 2 else -1.0)
				var j: int = k / 2
				var row: float = float((j + 1) / 2)
				var q: float = s - row * 1.5
				var at: Vector3 = _form_at + dir * q + Vector3(dir.z, 0, -dir.x) * (1.9 + row * (1.35 if j % 2 else -1.35))
				at.y = 0.7 + 13.0 * pow(absf(q) / 27.0, 1.6)
				crowd.goal[i] = at
				crowd.glow[i] = 2.0
				if not _form_hit and crowd.chest(i).distance_to(p + Vector3.UP) < 1.35:
					_form_hit = true
					player.call(&"_apply_damage", 15.0, 0.8, 1.1, dir * 13.0, 4.0)
			if _ft > 1.9 and _ft - delta <= 1.9:
				_sound("whoosh", 3.0, 0.7)
			if _ft > 4.1:
				_end_form(alive)
		&"storm":
			# All of the sky, standing on one foot, walking at you.
			_sky_as = &"funnel"
			var foot := Vector3(p.x, 0, p.z)
			if _ft > 1.4:
				_sky_at = _sky_at.move_toward(foot, delta * 3.7)
			_sky_at.y = move_toward(_sky_at.y, 0.0, delta * 14.0)
			_storm_wait -= delta
			if _ft > 1.4 and _storm_wait <= 0.0:
				_storm_wait = 0.55
				Fx.spawn_shock(self, to_global(Vector3(_sky_at.x, 0.1, _sky_at.z)), RED, 3.4, 0.5)
				if Vector2(p.x - _sky_at.x, p.z - _sky_at.z).length() < 2.7 and p.y < 6.0:
					var spin: Vector3 = (p - _sky_at).cross(Vector3.UP).normalized()
					player.call(&"_apply_damage", 10.0, 0.8, 1.0, spin * 12.0 + Vector3.UP * 5.0, 5.0)
			if _ft > 8.0 or crowd.count(Crowd.FLY) < 16:
				_end_form(alive)
				_next_pattern()
		&"rain":
			if _ft > 3.4:
				_end_form(alive)


func _call_form() -> void:
	var p: Vector3 = to_local(player.global_position)
	_members.clear()
	var free: Array[int] = []
	for i in Crowd.MAX:
		if crowd.state[i] == Crowd.HUNT and i != crowd.mind:
			free.append(i)
	match _form:
		&"strafe":
			_sound("warden_inhale", -3.0, 1.5)
			_form_at = Vector3(p.x, 0, p.z)
			var a: float = randf_range(-0.5, 0.5) + (PI * 0.5 if _form_n % 2 else 0.0)
			_form_dir = Vector3(sin(a), 0, cos(a))
			for i in _wing.slice(0, 14):
				_members.append(i)
			for s: float in [-1.0, 1.0]:
				var dir: Vector3 = _form_dir * s
				_lane(_form_at - dir * 18.0 + Vector3(dir.z, 0, -dir.x) * 1.9, dir)
		&"storm":
			_sound("dread_groan", 3.0, 0.7)
			_storm_wait = 0.0
		&"spear":
			_sound("warden_inhale", 0.0, 1.0)
			_form_at = _sky_at
			_target = _sky_at
			for i in _wing:
				_members.append(i)
		&"gaze":
			_sound("dread_groan", 2.0, 0.9)
			_sky_as = &"eye"
			# It looks for you, and comes from one side.
			_target = p + Vector3(9.0 if _form_n % 2 else -9.0, 0, -5.0)
			_target.y = 0.0
			_beam_wait = 0.0
		&"curtain":
			_sound("dread_dark", 1.0, 1.2)
			# From whichever end of the street is further off.
			_form_dir = Vector3(0, 0, 1.0 if p.z > 16.0 else -1.0)
			_form_at = Vector3(0, 0, p.z - _form_dir.z * 27.0)
			_door = clampf(p.x + (7.0 if randf() < 0.5 else -7.0), -13.0, 13.0)
			for i in _wing:
				_members.append(i)
		&"rain":
			_sound("whoosh", -4.0, 0.5)
			var up: Array = range(Crowd.MAX).filter(func(i: int) -> bool: return crowd.state[i] == Crowd.FLY)
			up.shuffle()
			for k in mini(up.size(), 10):
				_beats.append([_t + 0.24 * float(k), _dive.bind(int(up[k]))])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


func _lane(at: Vector3, dir: Vector3) -> void:
	var l: Node3D = Fx.spawn_lane(self, to_global(at), dir, 36.0, 1.1, RED, 0.0)
	get_tree().create_timer(1.6).timeout.connect(func() -> void:
		if is_instance_valid(l):
			l.call(&"fizzle"))


func _dive(i: int) -> void:
	if crowd.state[i] != Crowd.FLY:
		return
	var p: Vector3 = to_local(player.global_position)
	var spot: Vector3 = p + (player.get(&"velocity") as Vector3) * randf_range(0.0, 0.9) + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
	spot = Vector3(clampf(spot.x, -40, 40), 0, clampf(spot.z, -2.5, 40))
	if not crowd.is_open(spot):
		return
	crowd.leap(i, spot, 1.25, 1.2)
	crowd.tag[i] = 1
	crowd.glow[i] = 2.2
	Fx.spawn_timed(self, to_global(spot), RED, 2.0, 1.25)


## All of them in one line, and the line is pointed at you.
func _spear(p: Vector3, alive: Array[int]) -> void:
	if _ft < CHARGE:
		var aim: Vector3 = p + Vector3.UP
		_form_dir = (aim - _form_at).normalized()
		_way_out = aim
		if _ft > CHARGE - 0.45 and not _form_hit:
			_form_hit = true
			_lane(Vector3(_form_at.x, 0, _form_at.z), Vector3(_form_dir.x, 0, _form_dir.z).normalized())
			_sound("swarm_spear", 4.0, 1.0)
	elif _form_hit:
		_form_hit = false
	crowd.haste = 1.3 if _ft < CHARGE else 2.4
	# Down to where you stood, then up and out the other side.
	var flat := Vector3(_form_dir.x, 0, _form_dir.z).normalized()
	var far: Vector3 = _way_out + flat * 24.0
	if absf(far.x) > 20.0 or far.z < 1.0 or far.z > 50.0:
		# A house in the way: it turns down the street instead.
		far = Vector3(clampf(far.x, -14.0, 14.0), 0.0, _way_out.z + (22.0 if _way_out.z < 24.0 else -22.0))
	far.y = 12.0
	var down: float = _form_at.distance_to(_way_out)
	var up: float = _way_out.distance_to(far)
	var head: float = maxf(_ft - CHARGE, 0.0) * SPEED
	var n: float = float(maxi(_members.size(), 1))
	var side: Vector3 = _form_dir.cross(Vector3.UP).normalized()
	var top: Vector3 = side.cross(_form_dir)
	for k in _members.size() + 1:
		# The last place in it is the mind's own.
		var i: int = _members[k] if k < _members.size() else -1
		if i >= 0 and crowd.state[i] != Crowd.FLY:
			continue
		var f: float = float(k) / n
		var s: float = head - f * 15.0
		var at: Vector3 = _form_at + _form_dir * s if s < down else _way_out.lerp(far, minf((s - down) / up, 1.0))
		var a: float = float(k) * Pattern.GOLDEN + _ft * 7.0
		at += (side * cos(a) + top * sin(a)) * (0.25 + 2.3 * sqrt(f)) * (1.0 + 2.0 * smoothstep(down + up * 0.6, down + up, s))
		at.y = maxf(at.y, 0.5)
		if i < 0:
			_target = at
			continue
		crowd.goal[i] = at
		crowd.glow[i] = 1.6 + 1.2 * smoothstep(0.0, CHARGE, _ft)
		if _ft > CHARGE and not _spent:
			_near = minf(_near, crowd.chest(i).distance_to(p + Vector3.UP))
		if _ft > CHARGE and not _spent and crowd.chest(i).distance_to(p + Vector3.UP) < 1.6:
			_spent = true
			_shake(0.5)
			player.call(&"_apply_damage", 21.0, 0.9, 1.3, flat * 17.0 + Vector3.UP * 3.0, 6.0)
	if head > down and _near < 3.0 and not _spent and _ft > CHARGE:
		_near = 99.0
		_spent = true
		Clutch.near(player)
	# It has thrown all of itself. For a moment there is nothing round the mind.
	if head > down + up + 16.0:
		crowd.haste = 0.5
		_sky_at = far
	if head > down + up + 16.0 + SPEED * 1.6 or alive.is_empty():
		_end_form(alive)


## The sky opens one eye. Where it looks, burns. The pupil is the mind.
func _gaze(p: Vector3, delta: float) -> void:
	_sky_as = &"eye"
	var ahead := Vector3(clampf(_sky_at.x, -9, 9), 13.5, p.z + (21.0 if _sky_at.z > p.z else -21.0))
	if ahead.z < -3.0 or ahead.z > 50.0:
		ahead.z = p.z + (21.0 if p.z < 24.0 else -21.0)
	_sky_at = _sky_at.lerp(ahead, 1.0 - exp(-2.0 * delta))
	var on: bool = _ft > 1.3 and _ft < 6.0
	var me := Vector3(p.x, 0, p.z)
	if on:
		_target = _target.move_toward(me, delta * (5.4 + 0.5 * float(_round)) * (0.8 if Difficulty.easy else 1.0))
	var from: Vector3 = _heart_at(p)
	if crowd.mind >= 0:
		from = crowd.chest(crowd.mind)
	var to: Vector3 = _target - from
	_beam.visible = _ft > 0.35 and _ft < 6.0
	var wide: float = (0.9 + 0.12 * sin(_ft * 60.0)) if on else 0.05
	_beam.transform = Transform3D(Basis(Quaternion(Vector3.UP, to.normalized())).scaled_local(Vector3(wide, to.length(), wide)), from + to * 0.5)
	_beam_light.position = _target + Vector3.UP * 1.0
	_beam_light.light_energy = 9.0 if on else 0.6
	if on and not _hum.playing:
		_hum.play()
		_sound("laser_fire2", 2.0, 0.7)
		_shake(0.2)
	_beam_wait -= delta
	if on and _beam_wait <= 0.0:
		_beam_wait = 0.30
		Fx.spawn_shock(self, to_global(_target + Vector3.UP * 0.08), RED, 1.9, 0.45)
		if Vector2(me.x - _target.x, me.z - _target.z).length() < 1.7 and p.y < 5.0:
			player.call(&"_apply_damage", 9.0, 0.5, 0.6, (me - _target).normalized() * 4.0)
	if _ft > 6.6:
		_end_form([])


## A wall of them, the width of the street, with one door in it. Shoot them and
## there is another.
func _curtain(p: Vector3, alive: Array[int]) -> void:
	const WIDE: int = 18
	const GAP: float = 2.2
	crowd.haste = 1.5
	var go: float = maxf(_ft - 1.9, 0.0) * 10.5
	var z: float = _form_at.z + _form_dir.z * go
	_target = Vector3(_door + 6.0 * sin(_ft * 0.8), 9.0, z - _form_dir.z * 1.5)
	if _ft > 1.9 and _ft - get_process_delta_time() <= 1.9:
		_sound("swarm_spear", 0.0, 0.62)
	var door: float = _door + (3.0 * sin(_ft * 1.1) if _round >= 2 else 0.0)
	for k in _members.size():
		var i: int = _members[k]
		if crowd.state[i] != Crowd.FLY:
			continue
		var x: float = (float(k % WIDE) - float(WIDE - 1) * 0.5) * GAP
		if absf(x - door) < 2.9:
			# Those who would be in the doorway stand over it.
			x = door + (2.9 if x > door else -2.9)
		var at := Vector3(x, 0.1 + float(k / WIDE) * 2.05 + 0.25 * sin(_ft * 3.0 + float(k % WIDE) * 0.5), z)
		crowd.goal[i] = at
		crowd.glow[i] = 1.2 + 1.2 * pow(maxf(sin(_ft * 5.0 - absf(x - door) * 0.5), 0.0), 4.0)
		if _ft > 1.9 and not _spent and crowd.chest(i).distance_to(p + Vector3.UP) < 1.25:
			_spent = true
			_shake(0.4)
			player.call(&"_apply_damage", 17.0, 0.8, 1.1, _form_dir * 15.0, 4.0)
	if go > 44.0 or alive.size() < 10:
		_end_form(alive)


func _end_form(alive: Array[int]) -> void:
	for i in alive:
		crowd.release(i)
	_form = &""
	_spent = false
	crowd.haste = 1.0
	_beam.visible = false
	_beam_light.light_energy = 0.0
	_hum.stop()
	_members.clear()
	_form_wait = randf_range(2.6, 3.8)


# ---------------------------------------------------------------- 3. the shape
func _begin_shape() -> void:
	_end_form(_members.duplicate())
	_round += 1
	_go(Act.SHAPING)
	crowd.hunting = false
	crowd.core_r = 0.0
	if crowd.mind >= 0:
		crowd.glow[crowd.mind] = 1.0
	crowd.mind = -1
	mind.state = 1
	mind.visible = false
	for i in Crowd.MAX:
		if crowd.state[i] == Crowd.WALL:
			crowd.drop(i, Vector3.ZERO, false)
	var p: Vector3 = to_local(player.global_position)
	var at := Vector3(0.0, 0.0, 6.0)
	var first: bool = _round == 1
	if not first or p.distance_to(at) < 12.0:
		at = _place_in_view(p)
	# The whole sky comes down in a screw, and the square runs in under it.
	_floor_as = &"galaxy"
	_floor_at = at
	_ranks.clear()
	_sky_as = &"funnel"
	_sky_at = at
	_fill_sky(WING + 26)
	_take_more = -30.0
	_sound("dread_dark", 2.0, 0.6)
	_sound("warden_inhale", 3.0, 0.5)
	if first:
		film.begin(player)
		talk.cut_to([&"swarm_shape", &"unit07_city_shape"])
		var side: float = -1.0 if at.x >= 0.0 else 1.0
		film.cut(at + Vector3(side * 6.0, 1.2, 19.0), at + Vector3.UP * 11.0, 66.0, 3.0, at + Vector3(side * 4.0, 1.0, 17.0), at + Vector3.UP * 6.0)
		_beats.append_array([
			[3.0, func() -> void:
				film.cut(at + Vector3(5.5, 1.0, 13.5), at + Vector3.UP * 5.0, 62.0, 3.6, at + Vector3(4.0, 0.9, 15.0), at + Vector3.UP * 11.0)
				_sound("warden_growl1", 3.0, 0.7)]])
	_beats.append_array([
		[1.3, func() -> void:
			giant.rise(at, atan2(p.x - at.x, p.z - at.z))
			_sound("swarm_slam", 0.0, 0.6)
			_shake(0.3)],
		[5.0, func() -> void:
			_sound("warden_roar", 2.0, 0.75)
			_shake(0.5)],
		[6.4 if first else 5.6, func() -> void:
			if film.on:
				film.finish(giant.core_at)
			_go(Act.SHAPE)
			mind.state = 2
			mind.visible = true
			crowd.hunting = false],
	])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


## Somewhere open, not on top of you, and where you are looking.
func _place_in_view(p: Vector3) -> Vector3:
	var cam: Camera3D = get_viewport().get_camera_3d()
	var look: Vector3 = -cam.global_basis.z if cam != null else Vector3.FORWARD
	var best := Vector3(0, 0, 6)
	var score: float = -INF
	for at: Vector3 in [Vector3(0, 0, 6), Vector3(-10, 0, 12), Vector3(10, 0, 12), Vector3(0, 0, 18), Vector3(-9, 0, 25), Vector3(9, 0, 25), Vector3(0, 0, 31)]:
		var to: Vector3 = at - p
		var far: float = to.length()
		var s: float = to.normalized().dot(look) - absf(far - 17.0) * 0.05 - (3.0 if far < 11.0 else 0.0)
		if s > score:
			score = s
			best = at
	return best


func _shape_act(delta: float) -> void:
	if act == Act.SHAPE:
		_keep_up(delta, 34)
	if not giant.active:
		mind.at = to_global(_floor_at + Vector3.UP * 5.0)
		return
	# The square first, then out of the air.
	var fast: bool = act == Act.SHAPING
	_take_more = maxf(_take_more, 0.0) + delta * (34.0 if fast else 1.7)
	while _take_more >= 1.0:
		_take_more -= 1.0
		var best: int = -1
		var near: float = INF
		var walk: bool = fast or crowd.count(Crowd.HUNT) > 5
		var air: bool = fast or crowd.count(Crowd.FLY) > 8
		for i in Crowd.MAX:
			var st: int = crowd.state[i]
			if (st == Crowd.HUNT and walk) or (st == Crowd.FLY and air):
				var d: float = crowd.pos[i].distance_to(giant.root) + randf() * 5.0
				if d < near:
					near = d
					best = i
		if best < 0 or not giant.take(best):
			break
	if fast:
		return
	crowd.core_at = giant.core_at
	crowd.core_r = 1.5 if giant.is_open() else 0.0
	mind.at = to_global(giant.core_at)
	if giant.is_open():
		_line(&"hurt", [&"swarm_hurt"])


## It comes apart the way it went together, all at once.
func _collapse() -> void:
	crowd.core_r = 0.0
	Burst.spawn_burst(self, to_global(giant.core_at), RED, 2.4, false)
	Fx.spawn_shock(self, to_global(giant.root + Vector3.UP * 0.1), RED, 14.0, 0.8)
	_sky_at = Vector3(clampf(giant.root.x, -11, 11), 16.0, giant.root.z)
	giant.fall(false, 76, 0)
	_sound("swarm_slam", 3.0, 0.8)
	_sound("warden_pain1", 2.0, 0.7)
	_shake(0.6)
	_round += 1
	mind.state = 1
	_begin_mind()
	_sky_as = &"bloom"


func _on_step(at: Vector3) -> void:
	_sound("warden_step", 0.0, 0.62)
	_sound_at_most("swarm_slam", -11.0, 1.3, 200)
	var p: Vector3 = to_local(player.global_position)
	if p.distance_to(at) < 2.0:
		player.call(&"_apply_damage", 12.0, 0.7, 1.0, (p - at).normalized() * 12.0)


func _on_slam(at: Vector3, radius: float) -> void:
	_sound("swarm_slam", 3.0, 0.9)
	Fx.spawn_shock(self, to_global(at + Vector3.UP * 0.1), RED, radius * 1.3, 0.45)
	Burst.spawn_burst(self, to_global(at + Vector3.UP * 0.6), RED, 0.9, false)
	_shake(0.5)


# ---------------------------------------------------------------- being shot
func _on_struck(i: int, at: Vector3, power: int) -> void:
	if i == -2:
		_hurt_mind(power)
		giant.stagger = maxf(giant.stagger, 0.12 * float(power))
		Burst.spawn_burst(self, to_global(at), RED, 0.5 + 0.1 * float(power), false)
		return
	var r: float = 0.0 if power <= 1 else 0.7 + 0.62 * float(power)
	_shot_sum = 0
	if i >= 0:
		_take_out(i, at, power, 1.0)
	if r > 0.0:
		# The nearest few; one shot does not open a whole chest.
		var near: Array = []
		for j in Crowd.MAX:
			var st: int = crowd.state[j]
			if j != i and st != Crowd.OFF and st != Crowd.DOWN and crowd.chest(j).distance_to(at) < r:
				near.append(j)
		near.sort_custom(func(a: int, b: int) -> bool: return crowd.chest(a).distance_squared_to(at) < crowd.chest(b).distance_squared_to(at))
		for j: int in near.slice(0, 7):
			_take_out(j, at, maxi(power / 2, 1) if j == crowd.mind else power, 0.6)


func _take_out(i: int, at: Vector3, power: int, how: float) -> void:
	if i == crowd.mind:
		_hurt_mind(power)
		if _hurt_since < JUMP_AFTER and mind.health > ROUNDS[_round + 1]:
			return
		_cut_off(i)
	elif _shot_sum < 2:
		# Every one of them is a little of it.
		_shot_sum += 1
		_wear(0.3 if act == Act.MIND else 0.35)
	giant.lose(i)
	var push: Vector3 = crowd.chest(i) - at
	if push.length() < 0.2:
		push = crowd.chest(i) - to_local(player.global_position)
	push = push.normalized() * (3.0 + 1.6 * float(power)) * how
	crowd.drop(i, push)
	if _sound_at_most("swarm_tear", -5.0, randf_range(0.85, 1.25), 55):
		Burst.spawn_pulse(self, to_global(crowd.chest(i)), Color(1.0, 0.45, 0.25), 0.7, 0.2)
		Burst.spawn_sparks(self, to_global(crowd.chest(i)), Color(1.0, 0.30, 0.10), 9, 10.0)


func _hurt_mind(power: int) -> void:
	if _guard > 0.0 and act == Act.MIND or mind.state != 2:
		return
	_hurt_since += power
	_wear(minf(float(power) * 1.5, 8.0) if act == Act.MIND else float(power))
	_sound_at_most("core_hit", 0.0, randf_range(0.9, 1.1), 70)
	_sound_at_most("warden_pain2", -4.0, randf_range(1.1, 1.3), 600)
	if act != Act.MIND or crowd.mind < 0:
		return
	# Everybody it is talking to feels it.
	_struck_t = 0.16
	var c: Vector3 = crowd.chest(crowd.mind)
	# White, so that it shows against its own light.
	Burst.spawn_burst(self, to_global(c), Color(1.0, 0.90, 0.78), 0.85 + 0.12 * float(power), false)
	Burst.spawn_sparks(self, to_global(c), Color(1.0, 0.85, 0.60), 24, 19.0)
	Fx.spawn_shock(self, to_global(c), Color(1.0, 0.80, 0.62), 2.6 + 0.4 * float(power), 0.22)
	if power > 1:
		Impact.stop(self, 0.045)


## Whoever it is talking to just now, nearest first.
func _linked(c: Vector3, most: int) -> Array:
	var near: Array = []
	for j in Crowd.MAX:
		if j != crowd.mind and crowd.state[j] == Crowd.FLY and crowd.chest(j).distance_to(c) < 15.0:
			near.append(j)
	near.sort_custom(func(a: int, b: int) -> bool: return crowd.chest(a).distance_squared_to(c) < crowd.chest(b).distance_squared_to(c))
	return near.slice(0, most)


## The one that was telling the rest what to do is gone. The nearest fall out of
## the sky one after another, and for a moment none of them knows anything.
func _cut_off(i: int) -> void:
	var c: Vector3 = crowd.chest(i)
	var near: Array = _linked(c, 12)
	if _form != &"":
		_end_form(_members.duplicate())
	_form_wait = 3.4
	_wear(6.0)
	crowd.glow[i] = 1.0
	crowd.mind = -1
	_dark = 1.7
	_struck_t = 0.0
	Impact.stop(self, 0.10)
	Burst.spawn_burst(self, to_global(c), RED, 1.9, false)
	Burst.spawn_sparks(self, to_global(c), Color(1.0, 0.6, 0.35), 40, 20.0)
	Fx.spawn_shock(self, to_global(c), RED, 9.0, 0.45)
	_sound("swarm_slam", 0.0, 1.15)
	_sound("warden_pain1", 0.0, 1.2)
	for k in near.size():
		var j: int = near[k]
		_beats.append([_t + 0.10 + 0.06 * float(k), func() -> void:
			if crowd.state[j] != Crowd.FLY:
				return
			Burst.spawn_sparks(self, to_global(crowd.chest(j)), Color(1.0, 0.30, 0.10), 8, 9.0)
			crowd.drop(j, (crowd.chest(j) - c).normalized() * 3.0 + Vector3.DOWN * 2.0)
			_sound_at_most("swarm_tear", -3.0, randf_range(0.7, 1.0), 60)])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


## Eyes out, holding still, until one of them picks it up.
func _grope(delta: float) -> void:
	_dark -= delta
	for i in Crowd.MAX:
		if crowd.state[i] == Crowd.FLY:
			crowd.glow[i] = 0.12
	if _dark > 0.0:
		return
	for i in Crowd.MAX:
		if crowd.state[i] == Crowd.FLY:
			crowd.glow[i] = 1.0
	# Enough of that. They try being one thing.
	if mind.health <= ROUNDS[_round + 1]:
		_begin_shape()
		return
	_move_mind()


func _wear(by: float) -> void:
	if mind.state != 2:
		return
	_chip += by * Difficulty.bite()
	var whole: int = int(_chip)
	_chip -= float(whole)
	mind.health = maxi(mind.health - whole, ROUNDS[_round + 1])
	if act == Act.SHAPE and mind.health <= ROUNDS[_round + 1]:
		if _round >= 3:
			_begin_end()
		else:
			_collapse()


## Bring a building down and it comes down on them.
func _on_tower(b: Node3D, tier: int) -> void:
	var base := Vector3(b.position.x, 0, b.position.z)
	for i in Crowd.MAX:
		var st: int = crowd.state[i]
		var d := Vector2(crowd.pos[i].x - base.x, crowd.pos[i].z - base.z)
		if (st == Crowd.PERCH or st == Crowd.WALL) and maxf(absf(d.x), absf(d.y)) < 12.5 and crowd.pos[i].y > float(tier) * 9.0:
			crowd.drop(i, Vector3(-signf(base.x) * 3.0, 1.0, 0.0))
		elif (st == Crowd.HUNT or st == Crowd.HOLD) and maxf(absf(d.x), absf(d.y)) < 15.0:
			crowd.drop(i, Vector3(-signf(base.x) * 6.0, 3.0, 0.0))
	for l: Dictionary in crowd.lanes:
		if (l["base"] as Vector3).distance_to(base) < 1.0:
			l["gone"] = true


# ---------------------------------------------------------------- 4. the end of it
func _begin_end() -> void:
	mind.state = 3
	mind.visible = false
	crowd.hunting = false
	crowd.core_r = 0.0
	_go(Act.END)
	talk.hush()
	film.begin(player)
	var c: Vector3 = giant.root
	var from: Vector3 = c + Vector3(9.0, 0, 13.0)
	from = _clear_of(c, [from, c + Vector3(-9.0, 0, 13.0), c + Vector3(4.0, 0, 16.0), c + Vector3(-4.0, 0, 16.0), c + Vector3(14.0, 0, 4.0), c + Vector3(-14.0, 0, 4.0), c + Vector3(7.0, 0, -13.0), c + Vector3(-7.0, 0, -13.0)])
	film.cut(from, c + Vector3.UP * 7.0, 58.0, 5.0, Vector3.INF, c + Vector3.UP * 3.0)
	giant.set_process(false) # stops where it stands
	# The sky lifts as it dies: the end is the last thing that should be dark.
	_mood_to = 0.5
	_mood_rate = 0.4
	var key := OmniLight3D.new()
	key.light_color = Color(1.0, 0.80, 0.66)
	key.light_energy = 5.0
	key.omni_range = 26.0
	key.omni_attenuation = 0.7
	key.position = from.lerp(c, 0.35) + Vector3.UP * 7.0
	add_child(key)
	for i in Crowd.MAX:
		if crowd.state[i] == Crowd.HUNT:
			crowd.hold(i, crowd.pos[i], crowd.yaw[i])
	var all: Array[int] = crowd.living()
	# Some of it is left standing, to say so.
	_last = -1
	var spot: Vector3 = Vector3(clampf(c.x, -14, 14), 0, clampf(c.z + 6.0, 16.0, 34.0))
	for i in all:
		if crowd.state[i] == Crowd.HOLD:
			_last = i
			break
	if _last < 0:
		_last = crowd.spawn(spot, Crowd.HUNT)
		crowd.hold(_last, spot, 0.0)
	var far: float = 60.0
	# All of them, one voice: a wedge, shoulder to shoulder.
	_chorus.clear()
	for i in all:
		if i != _last and crowd.state[i] == Crowd.HOLD and _chorus.size() < 27:
			_chorus.append(i)
	while _chorus.size() < 27:
		var i: int = crowd.spawn(c + Vector3(randf_range(-6, 6), 0, randf_range(-9, -4)), Crowd.HUNT)
		if i < 0:
			break
		crowd.hold(i, crowd.pos[i], 0.0)
		_chorus.append(i)
	for i in all:
		if i == _last or _chorus.has(i):
			continue
		var d: float = crowd.pos[i].distance_to(c)
		var limb: bool = crowd.state[i] == Crowd.CLING or crowd.state[i] == Crowd.LEAP
		_beats.append([1.5 + (randf() * 0.5 if limb else 0.4 + 2.4 * minf(d / far, 1.0)), _let_go.bind(i)])
	var e: float = 5.7 + _len(&"swarm_end")
	_beats.append_array([
		[1.45, func() -> void:
			_sound("dread_groan", 3.0, 0.6)],
		[1.6, func() -> void:
			giant.fall(true)
			_sound("swarm_slam", 4.0, 0.7)
			film.shake = 0.6],
		[2.2, func() -> void: _sound("swarm_slam", 0.0, 1.0)],
		[4.8, func() -> void:
			# Out of the way of the lens.
			player.global_position = to_global(Vector3(spot.x - 2.5, 0.12, minf(spot.z + 9.0, 40.0)))
			player.set(&"velocity", Vector3.ZERO)
			player.reset_physics_interpolation()
			crowd.pos[_last] = spot
			crowd.hold(_last, spot, 0.0)
			crowd.glow[_last] = 1.0
			for k in _chorus.size():
				var row: int = 1 + int((sqrt(8.0 * float(k + 1) + 9.0) - 3.0) / 2.0 - 0.0001)
				var at: Vector3 = spot + Vector3((float(k - (row - 1) * (row + 2) / 2) - float(row) * 0.5) * 1.15, 0, -1.25 * float(row))
				crowd.pos[_chorus[k]] = at
				crowd.hold(_chorus[k], at, 0.0)
				crowd.yaw[_chorus[k]] = 0.0
				crowd.glow[_chorus[k]] = 1.0
			crowd.yaw[_last] = 0.0
			_mood_to = 0.4
			key.light_energy = 4.0
			key.omni_range = 11.0
			key.position = spot + Vector3(3.4, 3.4, 4.2)
			film.cut(spot + Vector3(1.9, 1.05, 4.6), spot + Vector3(0, 1.5, -1.5), 44.0, e - 3.6, spot + Vector3(0.9, 1.35, 2.7), spot + Vector3(-0.1, 1.45, -1.5))],
		[5.4, func() -> void: talk.say([&"swarm_end"])],
		[e, func() -> void:
			# And all at once, nobody.
			for i: int in [_last] + _chorus:
				crowd.drop(i, Vector3(randf_range(-0.3, 0.3), -1.5, -0.6))
			_sound("dread_neck", 0.0, 0.6)
			_sound("swarm_slam", -4.0, 1.2)],
		[e + 1.3, func() -> void:
			world.set_sign("GENERATION 934,118,206", "LOST")
			key.queue_free()
			film.cut(Vector3(3.0, 3.2, 10.0), Vector3(0.0, 7.2, -4.0), 32.0, 5.0, Vector3(1.2, 4.2, 6.0))
			_sound("lamp_buzz", 0.0, 0.8)],
		[e + 2.9, func() -> void:
			world.set_sign("GENERATION 934,118,207", "TRAINING")
			_sound("breaker", 2.0, 0.6)
			_send_away()],
		[e + 5.0, func() -> void:
			# Where it is all going: down the stairs, after them.
			film.cut(Vector3(3.4, 2.3, 38.0), Vector3(0.0, 0.7, 49.5), 44.0, 4.0, Vector3(1.8, 1.6, 41.5), Vector3(0.0, 1.0, 51.0))
			_sound("dread_groan", 0.0, 0.7)],
		[e + 3.7 + 5.0, _after],
	])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


## The first of these places that can see all of it, with nothing against the lens.
func _clear_of(c: Vector3, from: Array) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for at: Vector3 in from:
		var p := Vector3(clampf(at.x, -20, 20), 1.6, clampf(at.z, 3, 43))
		if p.distance_to(to_local(player.global_position)) < 2.5 or p.distance_to(Vector3(c.x, 1.6, c.z)) < 8.0:
			continue
		var free: bool = true
		for to: Vector3 in [c + Vector3.UP * 7.0, c + Vector3.UP * 2.0, p + Vector3(1.2, 0, 0), p - Vector3(1.2, 0, 0), p + (c - p).normalized() * 3.0]:
			var q := PhysicsRayQueryParameters3D.create(to_global(p), to_global(to), 1)
			q.hit_from_inside = true
			q.exclude = [(player as CollisionObject3D).get_rid()]
			if not space.intersect_ray(q).is_empty():
				free = false
				break
		if free:
			return p
	return Vector3(clampf(c.x, -12, 12), 4.5, clampf(c.z + 16.0, 3, 43))


func _let_go(i: int) -> void:
	if crowd.state[i] != Crowd.OFF:
		crowd.drop(i, Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5)))
		_sound_at_most("player_land", -8.0, randf_range(0.7, 1.1), 70)


## What it learned here goes down, not out.
func _send_away() -> void:
	way = WayDown.new()
	add_child(way)
	way.setup()
	way.drain(3.0)


## It is over and it is very quiet. Nobody comes back up those stairs.
func _after() -> void:
	_go(Act.AFTER)
	_mood_to = 0.30
	_mood_rate = 0.05
	if is_instance_valid(_mouth):
		_mouth.queue_free()
	world.notify_squad_defeated()
	world.open_gate()
	for h: Variant in _people:
		if is_instance_valid(h):
			(h as Node).queue_free()
	var o: Transform3D = player.get(&"orientation")
	o.basis = Basis.IDENTITY
	player.set(&"orientation", o)
	(player.get(&"player_model") as Node3D).global_transform.basis = o.basis
	player.global_position = to_global(QUIET)
	player.set(&"velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	var lamp: OmniLight3D = world.subway_light
	var a: float = 1.2 + _len(&"unit07_city_call")
	var b: float = a + 0.7 + _len(&"radio_lost")
	_beats = [
		[0.0, func() -> void: film.cut(Vector3(-7.5, 3.4, 20.5), Vector3(0.0, 1.0, 31.0), 50.0, 4.6, Vector3(-6.3, 2.6, 21.6), Vector3(0.0, 1.2, 34.0))],
		[0.9, func() -> void: talk.say([&"unit07_city_call"])],
		# Half of it is static. It is enough.
		[a, func() -> void: film.cut(QUIET + Vector3(0.95, 1.62, 1.9), QUIET + Vector3(0, 1.5, 0), 30.0, b - a, QUIET + Vector3(0.65, 1.6, 1.3))],
		[a + 0.4, func() -> void: talk.say([&"radio_lost"])],
		[b, func() -> void:
			film.cut(Vector3(1.0, 1.35, 35.0), Vector3(0.0, 1.7, 51.0), 40.0, 5.0, Vector3(0.6, 1.4, 37.6))
			_sound("lamp_buzz", -4.0, 0.9)
			lamp.light_energy = 3.2],
		[b + 0.4, func() -> void: talk.say([&"unit07_city_coming"])],
		[b + 0.9 + _len(&"unit07_city_coming"), func() -> void:
			if film.on:
				film.finish(Vector3(0, 1.8, 52.0))],
	]


var _leaving: bool = false
const QUIET := Vector3(0.0, 0.12, 30.0)


## Down the stairs, after them.
func _go_down() -> void:
	if _leaving:
		return
	_leaving = true
	talk.hush()
	_beats.clear()
	_sound("whoosh", 0.0, 0.6)
	player.set(&"_invulnerability", 5.0)
	var tw := create_tween()
	tw.tween_property(_fade, ^"color:a", 1.0, 0.4)
	tw.tween_callback(func() -> void: world.go_down.emit())


# ---------------------------------------------------------------- every frame
func _process(delta: float) -> void:
	if act == Act.WAIT or not is_instance_valid(player):
		return
	_t += delta
	if film.on and film.skipped:
		_skip()
	if act == Act.AFTER and not film.on and _t > 1.0 and to_local(player.global_position).z > 50.2:
		_go_down()
	while not _beats.is_empty() and _t >= _beats[0][0]:
		(_beats.pop_front()[1] as Callable).call()
	if not is_equal_approx(_mood, _mood_to):
		_mood = move_toward(_mood, _mood_to, delta * _mood_rate)
		world.set_mood(_mood)
	if act < Act.END:
		_sign_t += delta
		if _sign_t > 4.5:
			_sign_t = 0.0
			_sign_n = (_sign_n + 1) % SIGNS.size()
			world.set_sign(SIGNS[_sign_n][0], SIGNS[_sign_n][1])
	if act > Act.OPEN and act < Act.END:
		_watch_people(delta)
	if not _dying:
		match act:
			Act.MIND: _mind_act(delta)
			Act.SHAPING, Act.SHAPE: _shape_act(delta)
		if act < Act.END and _sky_as != &"":
			_patterns(delta)
		if act > Act.OPEN and act < Act.END and player.get(&"_dead") == true:
			_fallen()
	_draw_links()


## Straight to where the scene was going.
func _skip() -> void:
	film.skipped = false
	if act == Act.END:
		talk.hush()
	var left: Array = _beats.duplicate()
	_beats.clear()
	for b: Array in left:
		(b[1] as Callable).call()


func _line(key: StringName, lines: Array) -> void:
	if _said.has(key) or talk.busy():
		return
	_said[key] = true
	talk.say(lines)


func _draw_links() -> void:
	_link_mesh.clear_surfaces()
	var i: int = crowd.mind
	var on: bool = act == Act.MIND and i >= 0 and crowd.state[i] == Crowd.FLY
	_heart.visible = on
	_mind_light.light_energy = move_toward(_mind_light.light_energy, 6.0 if on else 0.0, 0.4)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if not on or cam == null:
		return
	var a: Vector3 = crowd.chest(i)
	_mind_light.position = a + Vector3.UP * 0.8
	_heart.position = a
	_heart.scale = Vector3.ONE * (0.75 + 0.12 * sin(_t * 9.0) + 0.012 * to_local(cam.global_position).distance_to(a))
	var eye: Vector3 = to_local(cam.global_position)
	_link_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 0
	for j in Crowd.MAX:
		if j == i or crowd.state[j] != Crowd.FLY or j % 3 != 0:
			continue
		var b: Vector3 = crowd.chest(j)
		if a.distance_to(b) > 16.0 or n > 16 or eye.distance_to(b) < 6.0 or eye.distance_to(a) < 4.0:
			continue
		n += 1
		var side: Vector3 = (b - a).cross(eye - a).normalized() * 0.03
		# A pulse on its way out to each of them.
		var f: float = fmod(_t * 1.6 + float(j) * 0.37, 1.0)
		for s: Array in [[0.0, 1.0, 1.0, 0.16], [f, minf(f + 0.1, 1.0), 1.8, 0.8], [0.0, 1.0, 3.0, 5.0 * _struck_t]]:
			var p: Vector3 = a.lerp(b, s[0])
			var q: Vector3 = a.lerp(b, s[1])
			_link_mesh.surface_set_color(Color(2.5, 0.25, 0.12, s[3]))
			for v: Vector3 in [p - side * s[2], p + side * s[2], q + side * s[2], p - side * s[2], q + side * s[2], q - side * s[2]]:
				_link_mesh.surface_add_vertex(v)
	if n == 0:
		for k in 3:
			_link_mesh.surface_add_vertex(a)
	_link_mesh.surface_end()


## You go down here, you get up here.
func _fallen() -> void:
	_dying = true
	crowd.hunting = false
	if _form != &"":
		_end_form(_members)
	var label: Label = player.get(&"_death_label")
	if label != null:
		label.text = "UNIT-07 OFFLINE\nREBOOTING"
	var tw := create_tween()
	tw.tween_interval(1.1)
	tw.tween_property(_fade, ^"color:a", 1.0, 0.45)
	tw.tween_callback(func() -> void:
		player.global_position = to_global(SAFE)
		player.set(&"velocity", Vector3.ZERO)
		player.set(&"_knockback_velocity", Vector3.ZERO)
		player.reset_physics_interpolation()
		player.call(&"revive", 3.0)
		if not Difficulty.easy and (act == Act.MIND or act == Act.SHAPE):
			mind.health = mini(mind.health + 8, ROUNDS[_round])
		for i in Crowd.MAX:
			if crowd.state[i] == Crowd.HUNT and crowd.pos[i].distance_to(SAFE) < 14.0:
				crowd.pos[i] = Vector3(randf_range(-18, 18), 0, randf_range(1, 12)))
	tw.tween_interval(0.25)
	tw.tween_property(_fade, ^"color:a", 0.0, 0.6)
	tw.tween_interval(2.0)
	tw.tween_callback(func() -> void:
		_dying = false
		crowd.hunting = false)


# ---------------------------------------------------------------- bits
func _build_sky() -> void:
	_heart = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.62
	ball.height = 1.24
	_heart_mat = StandardMaterial3D.new()
	_heart_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_heart_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_heart_mat.albedo_color = Color(5.0, 1.5, 0.9)
	ball.material = _heart_mat
	_heart.mesh = ball
	_heart.visible = false
	_heart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_heart)
	_beam = MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.35
	rod.bottom_radius = 1.0
	rod.height = 1.0
	rod.radial_segments = 20
	rod.cap_top = false
	rod.cap_bottom = false
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
void fragment() {
	float rim = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float run = 0.75 + 0.25 * sin(UV.y * 90.0 + TIME * 70.0);
	ALBEDO = (vec3(1.0, 0.06, 0.025) * 0.9 + vec3(1.0, 0.55, 0.4) * pow(rim, 5.0) * 1.8) * pow(rim, 1.4) * run;
}"""
	rod.material = mat
	_beam.mesh = rod
	_beam.visible = false
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	_beam_light = OmniLight3D.new()
	_beam_light.light_color = RED
	_beam_light.omni_range = 9.0
	_beam_light.light_energy = 0.0
	add_child(_beam_light)
	_hum = AudioStreamPlayer.new()
	var st: AudioStreamWAV = load("res://audio/sfx/swarm_gaze.wav")
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_end = int(4.0 * 44100.0)
	_hum.stream = st
	_hum.bus = &"SFX"
	_hum.volume_db = -5.0
	add_child(_hum)


func _build_screen() -> void:
	var top := CanvasLayer.new()
	top.layer = 125
	add_child(top)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top.add_child(_fade)


func _shake(k: float) -> void:
	if k > 0.02:
		player.call(&"add_camera_shake_trauma", k)
		film.shake = maxf(film.shake, k)


func _sound(n: String, db: float, pitch: float) -> void:
	var s := AudioStreamPlayer.new()
	s.stream = load("res://audio/sfx/%s.wav" % n)
	s.volume_db = db
	s.pitch_scale = pitch
	s.bus = &"SFX" if n == "hit" or n.begins_with("city_") or n.begins_with("panic_") or n.begins_with("link_") else &"Dread"
	add_child(s)
	s.finished.connect(s.queue_free)
	s.play()


## Never the same sound on top of itself.
func _sound_at_most(n: String, db: float, pitch: float, msec: int) -> bool:
	var now: int = Time.get_ticks_msec()
	if now - int(_sfx_msec.get(n, -10000)) < msec:
		return false
	_sfx_msec[n] = now
	_sound(n, db, pitch)
	return true
