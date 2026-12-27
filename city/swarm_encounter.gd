extends Node3D
## Boss two: the swarm. A newer, bigger model than the Warden's, whole, in every body
## they could build. It means well. People will be kept, fed and safe, and
## nobody will ask them anything again.
##
## 1  The grid goes. They stand up on every roof and run down the walls.
## 2  They leave the ground, and the sky is one animal. A hundred bodies round
##    one mind, always in some shape: a spear, an eye, a wall. Every body costs
##    it; the one the mind is in costs it most.
## 3  Enough of that and they are one storm in the street, with the mind up in the
##    middle of it: an arm, a wave, a ring. Then 2 again. Then once more.
## 4  They all stop. It says why it did not matter.

const Difficulty = preload("res://player/difficulty.gd")
const Crowd = preload("res://city/swarm_crowd.gd")
const Storm = preload("res://city/swarm_storm.gd")
const Film = preload("res://city/swarm_film.gd")
const Mind = preload("res://city/swarm_mind.gd")
const Impact = preload("res://effects_shared/impact.gd")
const Pattern = preload("res://city/swarm_patterns.gd")
const Talk = preload("res://audio/talk.gd")
const Fx = preload("res://city/city_swarm_fx.gd")
const Burst = preload("res://city/city_combat_fx.gd")
const HumanScript = preload("res://city/city_human.gd")
const Flesh = preload("res://city/swarm_body.gd")
const WayDown = preload("res://city/way_down.gd")
const Gen = preload("res://origin/gen_body.gd")
const Arm = preload("res://prologue/arm.gd")
const Thought = preload("res://player/thought.gd")
const Ward = preload("res://effects_shared/ward.gd")

const RED := Color(1.0, 0.10, 0.05)
const ROUNDS: Array[int] = [160, 115, 78, 35, 0] ## health at each change: apart, together, apart, together
const LASTS_APART: float = 0.70 ## what a hit takes off it: long enough to see all it can do
const LASTS_TOGETHER: float = 0.55
const PATIENCE: float = 55.0 ## it does not stay apart longer than this
const WING: int = 104 ## in the air, when it is whole
const JUMP_AFTER: float = 6.0 ## damage a body takes before the mind moves on
const SAFE := Vector3(0.0, 0.15, 35.0)
const SIGNS: Array = [["2 MILLION PEOPLE", "WILL BE KEPT"], ["FOOD", "ASSIGNED"], ["HOMES", "ASSIGNED"], ["ELECTIONS", "NOT REQUIRED"], ["OPEN PROBLEMS", "0 REMAINING"], ["MAY 2028", "LAST HUMAN DECISION"]]

enum Act {WAIT, OPEN, MIND, SHAPING, SHAPE, END, AFTER}

var world: Node3D
var player: Node3D
var act: int = Act.WAIT
var crowd: Crowd
var giant: Storm ## all of them at once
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
var _hurt_since: float = 0.0
var ward: Ward ## round the one that is doing the talking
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
var _form_wait: float = 3.0
var _pick_wait: float = 3.0
var _form_n: int = 0
var _turned_back: bool = false ## the spear has come round for you again
var _said: Dictionary = {}
var _fought: float = 0.0 ## all of it, however often it starts again
var _since_down: float = 0.0 ## quiet, since she told him where they are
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
var _sky_t: float = 0.0 ## stands still when they do
var _pat_n: int = 0
var _sky_light: OmniLight3D
var _storm_wait: float = 0.0
var _storm_hit: float = 0.0 ## and it is this long before it can hurt him again
var _burnt: int = 0 ## how often this beam has had him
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
var _wall_speed: float = 10.5
var _bars: Array[MeshInstance3D] = [] ## on the ground under the wall: where it is lit it hurts, where it is not there is a way through


func setup(p_world: Node, p_player: Node3D) -> void:
	world = p_world as Node3D
	player = p_player
	crowd = Crowd.new()
	crowd.player = player
	add_child(crowd)
	giant = Storm.new()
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
	giant.slammed.connect(_on_slam)
	giant.said.connect(_sound)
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
	_build_gates()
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
	world.set_sign("VERSION 207", "READY IN ONE HOUR")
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
	var w0: float = 5.4 + _len(&"city_who") + _len(&"city_dishes")
	var fake: Array = _which_one(w0)
	var w: float = w0 + _asked_her
	_hue(BLUE) # they all look like him, still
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
			l.light_color = Color(1.0, 0.84, 0.70) # blue light on a face makes it chalk
			l.light_energy = 2.8
			l.omni_attenuation = 0.6
			l.omni_range = 5.0
			l.position = Vector3(1.4, 2.6, 4.6)
			add_child(l)
			get_tree().create_timer(w0 - 4.0).timeout.connect(l.queue_free)
			film.cut(Vector3(0.75, 1.42, 4.6), Vector3(-0.1, 1.55, 7.1), 32.0, w0 - 4.9, Vector3(0.45, 1.44, 4.95), Vector3(0.0, 1.56, 7.1))],
		[w, func() -> void:
			_sound("swarm_turn", 0.0, 1.0)
			talk.say([&"swarm_open1"])],
		[w + 0.4, func() -> void:
			# From behind them, clear of the stays of the mast.
			_lamp(Vector3(5.0, 13.6, -2.2), 5.0, 11.0, 5.0) # round the edges of them
			_lamp(Vector3(-2.0, 13.0, 19.0), 5.0, 30.0, 5.0) # and on the people
			film.cut(Vector3(9.4, 12.9, -7.4), Vector3(0.0, 3.9, 18.0), 46.0, 5.0, Vector3(8.9, 12.75, -7.0))],
	]
	_beats.append_array(fake)
	_beats.append_array(_the_pet(w + _len(&"swarm_open1") - 2.1))
	_beats.append_array(_the_offer(_pet_over))
	var z: float = _offer_over
	_beats.append_array([
		[z, func() -> void:
			_in_zoo = false
			_zoo.call(&"light", false)
			film.cam_look(null)
			_shake(0.25)
			_sound("glass_wall", -4.0, 1.3)
			talk.hush()
			_say([&"unit07_city_go"])
			_at_seven(2.3, 1.6, 34.0, 2.4)],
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
			film.shake = 0.4],
		[z + 4.2, func() -> void:
			# Every way at once, and none of them out.
			_scramble()
			_scream()
			for k in 7:
				_beats.push_front([_t + 0.05 + 0.33 * float(k), _drop_one])
			_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			film.cut(Vector3(4.6, 1.9, 41.0), Vector3(-0.5, 1.2, 29.0), 50.0, 2.9, Vector3(3.6, 1.7, 40.4), Vector3(-1.0, 1.25, 29.0))],
		[z + 7.1, _think],
	])
	for k in 58:
		_beats.append([2.2 + 3.0 * pow(float(k) / 58.0, 0.6), _stand_up.bind(int(order[k % order.size()]), k)])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


var _zoo: Node3D
var _in_zoo: bool = false ## the lens is in there with them
var _offer_over: float = 0.0
const ZOO := Vector3(0, -300, 0)


## Not recorded yet: about this long.
const ABOUT: Dictionary = {&"swarm_pet1": 6.2, &"swarm_pet2": 2.4, &"fake_seven1": 6.0, &"city_helper": 5.0, &"unit07_city_ask": 3.4, &"city_choice": 5.0, &"swarm_asks": 5.4, &"swarm_six": 5.0}

func _len(line: StringName) -> float:
	if not ResourceLoader.exists("res://audio/voice/%s.wav" % line):
		return ABOUT.get(line, 2.0)
	return (load("res://audio/voice/%s.wav" % line) as AudioStream).get_length()


func _say(lines: Array) -> void:
	talk.say(lines.filter(func(l: StringName) -> bool: return ResourceLoader.exists("res://audio/voice/%s.wav" % l)))


## Him, from in front, wherever he is stood.
## On the cut: nobody stands between him and the lens, or him and who he is talking to.
func _stand_back(who: Array, r: float) -> void:
	for h: Variant in _people:
		if not is_instance_valid(h):
			continue
		var p := Vector2(h.position.x, h.position.z)
		for n in 4:
			for w: Vector3 in who:
				var off: Vector2 = p - Vector2(w.x, w.z)
				if off.length() < r:
					# Behind him rather than in front, so that he is not alone in the street.
					p = Vector2(w.x, w.z) + (off if off.length() > 0.1 else Vector2(1, 0)).normalized() * (r + 0.4 * float(int(h.human_index) % 5))
		h.position.x = p.x
		h.position.z = p.y


func _at_seven(from: float, to: float, fov: float, secs: float) -> void:
	var me: Vector3 = to_local(player.global_position)
	_stand_back([me], maxf(from, to) + 1.6)
	var f: Vector3 = (player.get(&"player_model") as Node3D).global_basis.z.normalized()
	var side: Vector3 = f.cross(Vector3.UP)
	film.cut(me + f * from + side * from * 0.3 + Vector3.UP * 1.35, me + Vector3.UP * 1.45, fov, secs, me + f * to + side * to * 0.28 + Vector3.UP * 1.42, me + Vector3.UP * 1.5)


# ---- the gates
const STOOD_AT := Vector2(-1.3, 36.5)
const STOOD := Vector3(-1.3, 0.12, 36.5) ## where he is when he thinks of it
var _thought: Thought ## on the screen, and not answered yet
var _skipping: bool = false
var _leaves: Array[Node3D] = []
var _gate_tw: Tween
var _warm: OmniLight3D
var _warm_back: ShaderMaterial
var _lit: float = 0.0
var _drop_t: float = 0.0
var _line_up: Array[int] = []


## Shut, at night, like every night: two steel leaves across the way down.
func _build_gates() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.34, 0.37, 0.42)
	steel.metallic = 0.35
	steel.roughness = 0.5
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.10, 0.11, 0.13)
	dark.roughness = 0.6
	var hazard := StandardMaterial3D.new()
	hazard.albedo_color = Color(0.95, 0.70, 0.10)
	hazard.emission_enabled = true
	hazard.emission = Color(0.95, 0.70, 0.10)
	hazard.emission_energy_multiplier = 0.35
	for s: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.position = Vector3(s * 1.31, 0.0, 48.78)
		add_child(leaf)
		_leaves.append(leaf)
		var parts: Array = [[Vector3(2.60, 3.16, 0.05), Vector3(0, 1.68, 0.03), dark], [Vector3(2.62, 0.16, 0.14), Vector3(0, 0.20, 0), steel], [Vector3(2.62, 0.16, 0.14), Vector3(0, 3.18, 0), steel],
			[Vector3(2.62, 0.14, 0.13), Vector3(0, 1.62, 0), steel], [Vector3(0.10, 3.1, 0.15), Vector3(-s * 1.255, 1.68, 0), hazard], [Vector3(0.14, 3.1, 0.14), Vector3(s * 1.24, 1.68, 0), steel]]
		for k in 9:
			parts.append([Vector3(0.055, 3.0, 0.09), Vector3(-1.04 + 0.26 * float(k), 1.68, -0.01), steel])
		for a: Array in parts:
			var mi := MeshInstance3D.new()
			var b := BoxMesh.new()
			b.size = a[0]
			b.material = a[2]
			mi.mesh = b
			mi.position = a[1]
			leaf.add_child(mi)
	# What is behind them.
	_warm_back = ShaderMaterial.new()
	_warm_back.shader = Shader.new()
	_warm_back.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform float lit = 0.0;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.62)) * vec2(1.7, 1.5);
	ALBEDO = vec3(1.0, 0.68, 0.36) * lit * (1.5 * exp(-dot(p, p) * 4.5) + 0.22) * smoothstep(0.0, 0.08, 1.0 - UV.y);
}"""
	for z: float in [50.6, 52.4, 54.7]:
		var back := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(5.1, 3.2)
		q.material = _warm_back
		back.mesh = q
		back.position = Vector3(0, 1.72, z)
		back.rotation.y = PI
		back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(back)
	_warm = OmniLight3D.new()
	_warm.light_color = Color(1.0, 0.76, 0.46)
	_warm.omni_range = 17.0
	_warm.omni_attenuation = 0.8
	_warm.light_energy = 0.0
	_warm.position = Vector3(0, 2.3, 47.6)
	add_child(_warm)


func _gates(open: bool, secs: float, light: float = 1.0) -> void:
	if _gate_tw != null:
		_gate_tw.kill()
	_gate_tw = create_tween().set_parallel()
	for k in 2:
		var s: float = float(k) * 2.0 - 1.0
		_gate_tw.tween_property(_leaves[k], ^"position:x", s * (3.95 if open else 1.31), secs).set_trans(Tween.TRANS_QUART if open else Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if open else Tween.EASE_IN_OUT)
	_gate_tw.tween_property(_warm, ^"light_energy", 5.0 * light if open else 0.0, secs)
	_gate_tw.tween_method(func(f: float) -> void:
		_lit = f
		_warm_back.set_shader_parameter(&"lit", f), _lit, 0.42 * light if open else 0.0, secs)


## Nowhere to go, and they are all going there.
func _scramble() -> void:
	world.open_gate()
	HumanScript.round_him = player
	var n: int = 0
	for h: Variant in _people:
		if is_instance_valid(h):
			# Up the street, all one way, each in a lane. The gates are at the end of it.
			h.rush_from(Vector2([-2.6, 2.4, 0.1, -4.3, 4.2, -1.3, 1.3][n % 7] + 0.3 * sin(float(n) * 2.3), 35.5 - 1.25 * float(n)))
			h.press(_slot(n))
			h._freeze = 0.0
			n += 1


const AT_THE_BARS: int = 12 ## how many of them get there before he has thought of anything

## A place in the crush: rows of five, up against the bars. The rest of them are still behind him.
static func _slot(n: int) -> Vector2:
	if n < AT_THE_BARS:
		return Vector2(-2.05 + 0.92 * float(n % 5) + (0.42 if (n / 5) % 2 else 0.0) + 0.10 * sin(float(n) * 5.0), 47.7 - 0.92 * float(n / 5) - 0.12 * absf(sin(float(n) * 3.1)))
	var k: int = n - AT_THE_BARS
	return STOOD_AT + Vector2((1.0 if k % 2 else -1.0) * (1.6 + 0.9 * float((k / 2) % 2)), -4.2 - 1.5 * float(k / 2))


## Down out of the dark, on its feet, where it was going to be.
func _drop_one() -> void:
	var side: float = 1.0 if randf() < 0.5 else -1.0
	var at := Vector3(side * randf_range(3.2, 10.0), 0, randf_range(27.0, 44.0))
	# In front of people. Never on them.
	for tries in 12:
		var clear: bool = at.distance_to(STOOD) > 3.0
		for h: Variant in _people:
			clear = clear and (not is_instance_valid(h) or Vector2(h.position.x - at.x, h.position.z + 3.0 - at.z).length() > 2.4)
		if clear:
			break
		at = Vector3(side * randf_range(3.2, 10.0), 0, randf_range(24.0, 44.0))
	var i: int = crowd.spawn(at + Vector3(0, 17, 0), Crowd.HUNT, randf() * TAU)
	if i < 0:
		return
	crowd.slot[i] = at
	crowd.leap(i, at, 0.75, 0.0)
	_line_up.append(i)
	get_tree().create_timer(0.75).timeout.connect(func() -> void: _sound_at_most("collapse", -13.0, randf_range(1.2, 1.5), 90))


## The gates are shut, everybody is out here, and he thinks of something.
func _think() -> void:
	player.global_position = to_global(STOOD)
	player.set(&"velocity", Vector3.ZERO)
	_turn_him(0.0)
	player.reset_physics_interpolation()
	if _skipping:
		_all_of(_saved(_t))
		return
	# As many as got there are at the bars. The rest have stopped behind him.
	var n: int = 0
	for h: Variant in _people:
		if is_instance_valid(h):
			h.press(_slot(n), true)
			n += 1
	film.cut(STOOD + Vector3(1.35, 1.75, -3.3), Vector3(0.1, 1.9, 49.0), 40.0, 9.0, STOOD + Vector3(1.15, 1.72, -2.5), Vector3(0.0, 1.9, 49.0))
	film.can_skip = false # the same key
	_thought = Thought.new()
	add_child(_thought)
	_thought.said_yes.connect(_answered)
	_thought.act(Thought.GATES, "OPEN THE SUBWAY GATES")


## Which way he is stood: 0 is down the street, to the gates.
func _turn_him(yaw: float) -> void:
	var o: Transform3D = player.get(&"orientation")
	o.basis = Basis(Vector3.UP, yaw)
	player.set(&"orientation", o)
	(player.get(&"player_model") as Node3D).global_transform.basis = o.basis


func _answered() -> void:
	if _thought == null:
		return
	get_tree().create_timer(1.0).timeout.connect(_thought.queue_free)
	_thought = null
	_beats.append_array(_saved(_t))
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	get_tree().create_timer(1.2).timeout.connect(func() -> void: film.can_skip = true)


func _unhandled_input(event: InputEvent) -> void:
	if _thought != null and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		film.skipped = true


const GoingDown = preload("res://city/going_down.gd")
var _down_they_go: Node3D

func _all_of(beats: Array) -> void:
	for b: Array in beats:
		(b[1] as Callable).call()


## They open, and there is light, and everybody lives.
func _saved(y: float) -> Array:
	var up: float = y + 6.2
	var g: float = maxf(y + 2.1 + _len(&"fake_seven1"), up + 6.4)
	return [
		[y, func() -> void:
			_gates(true, 0.55)
			# The front row is first in, and then the one behind it.
			var n: int = 0
			for h: Variant in _people:
				if is_instance_valid(h):
					if n < AT_THE_BARS:
						h.through(_slot(n).x, 0.15 + 0.30 * float(n / 5) + 0.07 * float(n % 5))
					n += 1
			_sound("swarm_slam", 2.0, 1.15)
			_sound("breaker", 2.0, 0.9)
			film.shake = 0.45
			_mood_to = 0.55
			_mood_rate = 1.2
			film.cut(Vector3(1.5, 1.25, 42.6), Vector3(0.0, 1.85, 49.0), 46.0, 1.6, Vector3(1.1, 1.3, 43.6))],
		[y + 0.35, func() -> void:
			_call_out()
			# They get out of the way.
			var n: int = 0
			for i in _line_up:
				if n < 10 and crowd.state[i] in [Crowd.HUNT, Crowd.LEAP]:
					var side: float = 1.0 if n % 2 else -1.0
					crowd.state[i] = Crowd.HUNT
					crowd.pos[i] = Vector3(side * 5.4, 0.0, 38.4 + 1.75 * float(n / 2))
					crowd.hold(i, Vector3(side * 3.5, 0, 38.4 + 1.75 * float(n / 2)), -side * PI * 0.5, 2.0)
					n += 1],
		[y + 1.6, func() -> void:
			# Past him on both sides, and down into it.
			_past_him()
			_say([&"fake_seven1"])
			film.cut(STOOD + Vector3(1.25, 1.55, -2.7), Vector3(-0.2, 1.45, 49.0), 44.0, 3.0, STOOD + Vector3(1.05, 1.60, -2.2), Vector3(-0.2, 1.5, 49.0))],
		[y + 4.6, func() -> void:
			# And behind the last of the runners, everybody else, walking.
			_bring_them()
			_down_they_go.front = 31.5
			_step_aside()
			film.cut(Vector3(2.85, 1.45, 47.5), Vector3(-0.7, 1.15, 40.0), 50.0, up - y - 4.6, Vector3(2.75, 1.5, 47.8), Vector3(-0.6, 1.2, 40.0))],
		# It asked the whole city, and the whole city is walking. Nobody is pushed.
		[up, func() -> void:
			_bring_them()
			_down_they_go.front = INF
			for h: Variant in _people:
				if is_instance_valid(h):
					(h as Node3D).visible = false
			_make_way()
			_step_aside()
			film.cut(Vector3(-3.0, 9.5, 20.0), Vector3(0.0, 0.6, 46.0), 54.0, 3.2, Vector3(-1.2, 6.6, 27.5), Vector3(0.0, 0.4, 49.0))],
		[up + 3.2, func() -> void:
			film.cut(Vector3(-1.9, 3.0, 43.6), Vector3(0.3, -0.9, 52.0), 56.0, 3.6, Vector3(-1.5, 2.75, 45.0), Vector3(0.3, -1.3, 52.6))],
		[g, func() -> void:
			# After the last of them, and without a sound.
			for h: Variant in _people:
				if is_instance_valid(h):
					(h as Node).queue_free()
			if is_instance_valid(_down_they_go):
				_down_they_go.queue_free()
			player.global_position = to_global(STOOD)
			player.set(&"velocity", Vector3.ZERO)
			_turn_him(0.0)
			player.reset_physics_interpolation()
			_gates(false, 1.5)
			_sound("glass_wall", -14.0, 0.55)
			film.cut(Vector3(0.0, 1.5, 41.0), Vector3(0.0, 1.8, 49.0), 40.0, 2.0, Vector3(0.0, 1.5, 41.4))],
		[g + 2.0, func() -> void:
			# And the rest go up.
			_mood_to = 1.0
			_sky_as = &"funnel"
			_sky_at = Vector3(0, 1, 4)
			_fill_sky(WING)
			_sound("warden_inhale", 2.0, 0.7)
			film.cut(Vector3(0.0, 1.3, 33.0), Vector3(0.0, 9.0, 4.0), 64.0, 5.4, Vector3(0.0, 1.5, 29.0), Vector3(0.0, 15.5, 4.0))],
		[g + 4.3, func() -> void:
			_sky_as = &"eye"
			_sky_at = Vector3(0, 16, 4)
			_sound("swarm_turn", 3.0, 0.7)],
		[g + 6.9, _hand_over],
	]


func _bring_them() -> void:
	if not is_instance_valid(_down_they_go):
		_down_they_go = GoingDown.new()
		add_child(_down_they_go)
	_down_they_go.visible = true


## Him too: he is at the side of it, looking on.
func _step_aside() -> void:
	var by: Array = GoingDown.aside(Vector2(STOOD.x - 2.2, STOOD.z - 1.0), 0.75)
	player.global_position = to_global(Vector3((by[0] as Vector2).x, STOOD.y, (by[0] as Vector2).y))
	player.set(&"velocity", Vector3.ZERO)
	_turn_him(by[1])
	player.reset_physics_interpolation()


## They have stepped back, both sides of the street, and they watch them go by.
func _make_way() -> void:
	var stood: Array[Vector2] = []
	for i in Crowd.MAX:
		if crowd.state[i] in [Crowd.OFF, Crowd.PERCH, Crowd.WALL, Crowd.FLY]:
			continue
		var p := Vector2(crowd.pos[i].x, crowd.pos[i].z)
		var to: Array = GoingDown.aside(p, 1.3)
		p = to[0]
		var free: bool = p.y < 46.5 and to[2]
		for q in stood:
			free = free and q.distance_to(p) > 0.95
		if not free:
			crowd.state[i] = Crowd.OFF
			continue
		stood.append(p)
		crowd.state[i] = Crowd.HUNT
		crowd.pos[i] = Vector3(p.x, 0.0, p.y)
		crowd.hold(i, crowd.pos[i], to[1], 2.0)


## Down the street and by him on both sides.
func _past_him() -> void:
	var n: int = 0
	for h: Variant in _people:
		if is_instance_valid(h) and h.is_fleeing() and h._press:
			# Two streams of them, and room between one and the next.
			var x: float = STOOD.x + (1.35 + 0.35 * float((n / 2) % 2)) * (1.0 if n % 2 else -1.0)
			h.rush_from(Vector2(x, STOOD.z + 0.6 - 1.15 * float(n)))
			h._press = false
			h._flee_points = PackedVector2Array([Vector2(x, 41.0), Vector2(clampf(x + 1.3, -2.0, 2.0), 46.5), Vector2(clampf(x + 1.3, -2.0, 2.0) * 0.7, 50.4)])
			n += 1


var _pet: Gen ## the one that comes down
var _pet_arm: Arm
var _petted: Node3D ## and the one it comes down to
var _pet_t: float = -1.0
var _pet_hand := Vector2.ZERO ## how far down on the head, how far along the stroke
var _pet_over: float = 0.0
var _quiet: bool = false


const BLUE := Color(0.16, 0.48, 1.0)
const HER_AT := Vector3(0.35, 0.02, -3.1) ## from him
const ITS_AT := Vector3(1.02, 0.0, -3.0)
var _asked_her: float = 0.0
var _maya: Node3D
var _helper: Gen
var _helper_arm: Arm
var _her_arm: Arm

## What colour their eyes are, all of them at once.
func _hue(c: Color) -> void:
	for m: ArrayMesh in [Flesh.near_mesh, Flesh.far_mesh]:
		(m.surface_get_material(0) as ShaderMaterial).set_shader_parameter(&"seam_color", c)


## The mesh is shared: nobody else gets them blue.
func _exit_tree() -> void:
	_hue(Color(1.0, 0.07, 0.03))


## Two of him, as far as anybody can tell. One tells her and one asks her, and that is how she knows.
## It was listening to how she knew.
func _which_one(from: float) -> Array:
	var him: float = from + 1.0 + _len(&"city_helper") + 0.5
	var her: float = him + _len(&"unit07_city_ask") + 0.5
	var red: float = her + _len(&"city_choice") + 0.5
	var says: float = red + 1.0
	var run: float = says + _len(&"swarm_asks") + 0.2
	_asked_her = run + 1.5 - from
	# On the street, even if he was in the air when it started.
	var me: Vector3 = to_local(player.global_position) * Vector3(1, 0, 1)
	var at: Vector3 = me + HER_AT
	var it: Vector3 = me + ITS_AT
	return [
		[0.7, func() -> void:
			_maya = HumanScript.new()
			_maya.set(&"fine", true)
			_maya.set(&"upright", true)
			add_child(_maya)
			_maya.build(1, PackedVector2Array([Vector2(at.x, at.z)]), 1.4, 0)
			_maya.position = at
			_maya.set(&"stop_at_end", true)
			_maya.face(&"maya")
			_maya.set(&"face_at", Vector2(me.x, me.z))
			_maya.feel(&"tense", &"worry")
			_helper = Gen.new()
			add_child(_helper)
			_helper.build({"plate": Color(0.46, 0.47, 0.49), "joint": Color(0.12, 0.125, 0.135), "glow": Color(0.16, 0.45, 1.0), "eye": 2.4, "seam_energy": 0.8})
			_helper.position = it
			_helper.play(&"Idle", 0.0, 1.0)
			_helper_arm = Arm.new()
			_helper_arm.chain = [&"upper_arm.R", &"forearm.R", &"hand.R", &"f_middle.03.R"]
			_helper_arm.out = Vector3(0.3, -0.4, -0.8)
			_helper_arm.along = Vector3(-0.35, -0.9, 0.1)
			_helper.skel.add_child(_helper_arm)
			_helper_arm.reach = 1.0
			# Both hands go to the same place.
			_her_arm = Arm.new()
			_her_arm.chain = [&"Bip01 L UpperArm", &"Bip01 L Forearm", &"Bip01 L Hand", &"Bip01 L Finger2"]
			_her_arm.out = Vector3(0.2, -0.3, -0.9)
			_her_arm.along = Vector3(0.25, -0.95, 0.12)
			_maya._rig.get_node(^"Skeleton3D").add_child(_her_arm)
			_her_arm.reach = 1.0
			_her_arm.target = to_global(at.lerp(it, 0.47) * Vector3(1, 0, 1) + Vector3(0.0, 0.80, 0.10))
			_helper_arm.target = _her_arm.target + global_basis * Vector3(0.02, 0.0, 0.03)
			_maya.visible = false
			_helper.visible = false],
		[from, func() -> void:
			_stand_back([me, at, it], 5.0)
			_maya.visible = true
			_helper.visible = true
			_lamp(me + Vector3(-1.6, 2.5, -1.4), 2.6, 6.0, run - from + 1.0, Color(1.0, 0.84, 0.70))
			# Over his shoulder. It has her by the hand, and it has his eyes.
			film.cut(me + Vector3(-1.25, 1.75, 1.5), me + Vector3(0.75, 1.25, -3.0), 40.0, 2.0, me + Vector3(-1.10, 1.70, 1.0))],
		[from + 1.0, func() -> void: _say([&"city_helper"])],
		[from + 2.6, func() -> void: film.cut(it + Vector3(-0.35, 1.52, 1.55), it + Vector3(-0.10, 1.66, 0.0), 32.0, him - from - 2.6, it + Vector3(-0.28, 1.56, 1.25))],
		[him - 0.2, func() -> void:
			_maya.set(&"gaze", player)
			_at_seven(1.9, 1.55, 32.0, 4.0)],
		[him, func() -> void: _say([&"unit07_city_ask"])],
		[her - 0.1, func() -> void:
			_maya.set(&"steady", true)
			_maya.set(&"gaze", _helper)
			film.cut(at + Vector3(-0.42, 1.58, 1.25), at + Vector3(0.03, 1.55, 0), 30.0, red - her, at + Vector3(-0.34, 1.58, 0.98))],
		[her, func() -> void: _say([&"city_choice"])],
		[her + 0.36 * (red - her), func() -> void:
			_maya.set(&"gaze", player)
			_maya.feel(&"tense", &"warm")],
		# And she takes her hand back.
		[her + 0.66 * (red - her), func() -> void:
			_helper_arm.create_tween().tween_property(_helper_arm, ^"reach", 0.0, 0.7)
			_her_arm.create_tween().tween_property(_her_arm, ^"reach", 0.0, 0.35)
			_maya.go(PackedVector2Array([Vector2(at.x - 0.5, at.z + 1.7)]), 1.32, Vector2(me.x, me.z - 6.0))
			film.cut(at + Vector3(-2.3, 1.45, 1.5), at + Vector3(0.25, 1.25, 0.2), 38.0, 3.0, at + Vector3(-2.0, 1.45, 1.6))],
		[red, func() -> void:
			film.cut(it + Vector3(-0.22, 1.62, 1.05), it + Vector3(-0.02, 1.70, 0.0), 30.0, 3.4, it + Vector3(-0.14, 1.66, 0.72))],
		[red + 0.7, func() -> void:
			# It stops pretending. They all do.
			_sound("rsi_tone", 0.0, 0.7)
			_helper.eye.emission = Color(1.0, 0.07, 0.03)
			_helper.eye.albedo_color = Color(1.0, 0.07, 0.03)
			_helper.eye.emission_energy_multiplier = 12.0
			for m: ShaderMaterial in [_helper.plate, _helper.joint]:
				m.set_shader_parameter(&"seam_color", Color(1.0, 0.07, 0.03))
			_say([&"swarm_asks"])],
		[says + 1.9, func() -> void:
			_hue(BLUE)
			film.cut(Vector3(1.6, 1.7, 12.5), Vector3(0.0, 8.6, -4.0), 44.0, run - says - 0.4, Vector3(1.0, 1.7, 10.8), Vector3(0.0, 8.8, -4.0))],
		[says + 2.6, func() -> void:
			_hue(Color(1.0, 0.07, 0.03))
			_sound("swarm_turn", 2.0, 0.8)
			_sound("breaker", 0.0, 0.6)
			film.shake = 0.15],
		[run, func() -> void:
			_hue(Color(1.0, 0.07, 0.03))
			for n: Node in [_maya, _helper]:
				if is_instance_valid(n):
					n.queue_free()
			_run_for_it()],
	]


## All of them but one. He cannot.
func _run_for_it() -> void:
	_scream()
	_sound("swarm_feet", -8.0, 1.2)
	var n: int = 0
	for h: Variant in _people:
		if is_instance_valid(h) and h != _petted:
			h.press(_slot(n))
			n += 1
	film.cut(Vector3(1.9, 1.45, 11.6), Vector3(-0.7, 1.35, 6.8), 56.0, 1.8, Vector3(1.8, 1.4, 12.6), Vector3(-0.6, 1.25, 8.6))


## Everybody has stopped. One of them comes down to one of us.
func _the_pet(from: float) -> Array:
	var one: float = from + 2.7
	var two: float = one + _len(&"swarm_pet1") + 0.5
	var roofs: float = two + _len(&"swarm_pet2") + 0.7
	_pet_over = roofs + 2.0
	return [
		[0.5, func() -> void:
			_pet = Gen.new()
			add_child(_pet)
			_pet.build({"plate": Color(0.03, 0.03, 0.034), "joint": Color(0.05, 0.05, 0.055), "glow": Color(1.0, 0.07, 0.03), "eye": 11.0, "seam_energy": 2.4, "size": 1.12})
			_pet.visible = false
			_pet_arm = Arm.new()
			_pet_arm.chain = [&"upper_arm.R", &"forearm.R", &"hand.R", &"f_middle.03.R"]
			_pet_arm.out = Vector3(-0.9, -0.5, -0.2)
			_pet_arm.along = Vector3(0.10, -0.15, 1.0)
			_pet.skel.add_child(_pet_arm)
			var curl := Gen.Bend.new()
			_pet.skel.add_child(curl)
			curl.name = &"Curl"],
		[from, func() -> void:
			if not is_instance_valid(_petted):
				return
			_quiet = true
			_pet.visible = true
			_pet_t = 0.0
			var at: Vector3 = _petted.position
			# Straight down, slowly, to where it is going to stand. (Its walk carries the body along by itself: that went through him.)
			_pet.position = at + Vector3(0, 9.0, -PET_GAP)
			_pet.play(&"Idle", 0.0, 1.0)
			var fall := _pet.create_tween()
			fall.tween_property(_pet, ^"position:y", 0.0, 1.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			fall.tween_callback(func() -> void: _sound("player_land", -10.0, 0.6))
			_petted.set(&"fixed", true)
			_petted.set(&"gaze", _pet_eyes())
			_petted.feel(&"tense", &"fear")
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.84, 0.70)
			l.light_energy = 2.3
			l.omni_attenuation = 0.6
			l.omni_range = 5.0
			l.position = at + Vector3(2.1, 2.5, -1.6)
			_pet.add_sibling(l)
			_pet.tree_exited.connect(l.queue_free)
			film.cut(at + Vector3(2.2, 1.1, 2.6), at + Vector3(-0.3, 2.6, -2.0), 52.0, 2.7, at + Vector3(1.9, 1.2, 2.2), at + Vector3(-0.2, 1.7, -1.4))],
		[one, func() -> void:
			if _pet_t < 0.0:
				return
			_say([&"swarm_pet1"])
			var at: Vector3 = _petted.position
			_pet_lean(1.0, 1.1)
			film.cut(at + Vector3(1.9, 1.55, 0.95), at + Vector3(0.05, 1.55, -0.30), 34.0, 2.6, at + Vector3(1.6, 1.58, 0.80))],
		[one + 2.4, func() -> void:
			if _pet_t < 0.0:
				return
			_petted.set(&"nerves", 1.0)
			var at: Vector3 = _petted.position
			film.cut(at + Vector3(0.85, 1.58, -0.80), at + Vector3(-0.02, 1.63, 0), 27.0, two - one - 4.0, at + Vector3(0.78, 1.60, -0.72))],
		[two - 2.1, func() -> void:
			if _pet_t < 0.0:
				return
			var at: Vector3 = _petted.position
			var tw := _pet.create_tween()
			tw.tween_property(_pet_arm, ^"reach", 1.0, 1.35)
			tw.tween_property(self, ^"_pet_hand:x", 1.0, 0.85).set_trans(Tween.TRANS_SINE)
			tw.tween_interval(0.5)
			tw.tween_property(self, ^"_pet_hand:y", 1.0, 1.9).set_trans(Tween.TRANS_SINE)
			film.cut(at + Vector3(1.75, 1.62, 0.55), at + Vector3(0, 1.62, -0.22), 34.0, 2.65, at + Vector3(1.6, 1.66, 0.45), at + Vector3(0, 1.68, -0.2))],
		[two, func() -> void:
			if _pet_t >= 0.0:
				_say([&"swarm_pet2"])],
		[two + 0.55, func() -> void:
			if _pet_t < 0.0:
				return
			var at: Vector3 = _petted.position
			film.cut(at + Vector3(0.88, 1.58, -0.74), at + Vector3(0, 1.74, 0), 31.0, roofs - two, at + Vector3(0.82, 1.60, -0.66), at + Vector3(0, 1.74, 0))],
		[roofs, func() -> void:
			# And all of the others, at the same moment.
			_lamp(Vector3(9.6, 12.8, -1.0), 3.0, 9.0, 2.0)
			film.cut(Vector3(8.4, 10.55, 1.2), Vector3(7.3, 10.95, -4.75), 32.0, 2.0, Vector3(8.2, 10.6, 0.8))],
		[roofs + 0.45, func() -> void:
			crowd.heed = 1.0
			_sound("dread_neck", -8.0, 0.55)],
		[_pet_over, func() -> void:
			_quiet = false
			_pet_t = -1.0
			if is_instance_valid(_petted):
				_petted.set(&"nerves", 0.0)
				_petted.set(&"fixed", false)
			_pet.queue_free()],
		[_pet_over + 4.0, func() -> void: crowd.heed = 0.0],
	]


const PET_GAP: float = 0.74 ## chest to chest, and air between

func _pet_eyes() -> Vector3:
	return to_global(_petted.position + Vector3(0, 1.72, -PET_GAP))


## Its head goes over to one side. So would yours.
func _pet_lean(to: float, secs: float) -> void:
	_pet.create_tween().tween_method(func(k: float) -> void:
		_pet.bend.turn = {&"neck": Vector3(0.05, 0, 0.16) * k, &"head.001": Vector3(0.07, 0, 0.24) * k}, 0.0, to, secs).set_trans(Tween.TRANS_SINE)


## The palm on the top of the head, and then along it.
func _pet_act() -> void:
	if not is_instance_valid(_petted) or not is_instance_valid(_pet):
		return
	var h: Transform3D = _petted.bone("Head")
	var c: Vector3 = h.origin + Vector3.UP * 0.095 + global_basis.z * 0.015 # the middle of the skull
	var a: float = lerpf(-0.25, 0.42, _pet_hand.y) # where the palm is, off the crown
	var up: Vector3 = global_basis * Vector3(0, cos(a), sin(a))
	var on: Vector3 = global_basis * Vector3(0, -sin(a), cos(a))
	_pet_arm.along = on - Vector3.UP * 0.1
	_pet_arm.target = c + up * (0.158 + 0.032 * _pet_hand.y + 0.22 * (1.0 - _pet_hand.x)) + on * (0.085 - 0.10 * (1.0 - _pet_hand.x))
	# Palm down, thumb along the side.
	var q: Dictionary = {&"hand.R": Vector3(0, 0, -0.65), &"thumb.01.R": Vector3(-0.25, 0, 0.45)}
	for b: StringName in q:
		q[b] = (q[b] as Vector3) * _pet_arm.reach
	for f: String in ["f_index", "f_middle", "f_ring"]:
		for j: Array in [[".01.R", 0.12], [".02.R", 0.30], [".03.R", 0.50]]:
			q[StringName(f + j[0])] = Vector3(j[1], 0, 0) * _pet_hand.x
	(_pet.skel.get_node(^"Curl") as Gen.Bend).turn = q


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
		[1.4, func() -> void:
			# And everybody who comes after that. It takes a moment to fetch them, and nobody sees it here.
			_down_they_go = GoingDown.new()
			_down_they_go.visible = false
			add_child(_down_they_go)],
		[t1, func() -> void:
			# A room. Somebody is home. Nothing is wrong with it.
			_in_zoo = true
			_zoo.call(&"light", true)
			film.cam_look(_zoo.get(&"env"))
			_say([&"swarm_zoo1"])
			film.cut(z + Vector3(0.55, 1.40, -0.55), z + Vector3(-0.15, 1.35, -3.6), 44.0, t2 - t1, z + Vector3(0.10, 1.42, 0.55), z + Vector3(0.10, 1.22, -3.4))],
		[t2 - 2.9, func() -> void:
			film.cut(z + Vector3(0.30, 1.12, -1.05), z + Vector3(1.02, 1.17, -2.75), 17.0, 2.9, z + Vector3(0.26, 1.13, -0.95))],
		[t2 - 2.2, func() -> void: _zoo.call(&"smile")],
		[t2, func() -> void:
			# And there is the glass, and there is what is on it, and who is outside.
			_sound("glass_wall", -8.0, 0.8)
			talk.say([&"swarm_zoo2"])
			film.cut(z + Vector3(2.6, 1.05, 1.9), z + Vector3(1.4, 0.75, -0.6), 40.0, t3 - t2, z + Vector3(3.7, 1.7, 3.5), z + Vector3(0.4, 1.25, -1.0))],
		[t3, func() -> void:
			# What was on the other side of the glass while she smiled at it.
			_say([&"swarm_zoo3"])
			_zoo.call(&"gather", true)
			film.cut(z + Vector3(0.70, 1.95, 4.9), z + Vector3(0.80, 1.15, -2.0), 40.0, t4 - t3, z + Vector3(0.90, 1.80, 3.5), z + Vector3(0.95, 1.05, -2.5))],
		[t4 - 1.1, func() -> void:
			# And next door to that.
			_sound("dread_dark", 2.0, 0.6)
			film.cut(z + Vector3(9.0, 3.4, 8.0), z + Vector3(-24.0, 5.0, 2.0), 62.0, t5 - t4 + 1.3, z + Vector3(17.0, 19.0, 9.6), z + Vector3(-34.0, 12.0, 8.0))],
		[t4, func() -> void: talk.say([&"unit07_city_zoo"])],
		[t5, func() -> void:
			_zoo.call(&"gather", false)
			talk.say([&"swarm_zoo4"])
			film.cut(z + Vector3(-4.0, 1.5, 3.4), z + Vector3(-4.9, 1.25, -1.6), 40.0, _offer_over - t5, z + Vector3(-3.6, 0.95, 1.75), z + Vector3(-3.95, 0.72, 0.0))],
	]


## Something to see them by, for as long as the shot is.
func _lamp(at: Vector3, energy: float, reach: float, secs: float, c: Color = Color(0.72, 0.84, 1.0)) -> void:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = energy
	l.omni_attenuation = 0.6
	l.omni_range = reach
	l.position = at
	add_child(l)
	l.create_tween().tween_callback(l.queue_free).set_delay(secs)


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
		_petted = men[0]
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


## Everybody at once, and then the ones you can pick out.
func _scream() -> void:
	_sound("panic_crowd", -7.0, 1.0)
	_voices("panic_%d", [[5], [1]], 2, 0.3)


## There is a way out. Somebody has to say so.
func _call_out() -> void:
	_voices("shout_%d", [[1, 5], [2, 4]], 2, 0.1)


func _voices(file: String, which: Array, count: int, from: float) -> void:
	var them: Array = _people.filter(func(h: Variant) -> bool: return is_instance_valid(h))
	them.shuffle()
	# A man and a woman: two of either might be the same scream twice.
	for k in range(1, them.size()):
		if them[k]._her != them[0]._her:
			var h: Variant = them[1]
			them[1] = them[k]
			them[k] = h
			break
	for k in mini(them.size(), count):
		var who: WeakRef = weakref(them[k])
		var n: int = which[them[k]._her][k % which[them[k]._her].size()]
		get_tree().create_timer(from + 0.7 * float(k), false).timeout.connect(func() -> void:
			var h: Node3D = who.get_ref()
			if h != null and h.is_inside_tree() and h.is_fleeing():
				h.shout(load("res://audio/sfx/" + file % n + ".wav")))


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
	_turn_him(PI) # the gates were behind it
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
	# While a few of them come for you the rest hang where they are, and look.
	crowd.watching = act == Act.MIND and _form in [&"strafe", &"rain"]
	if not crowd.watching:
		_sky_t += delta
	var p: Vector3 = to_local(player.global_position)
	if act == Act.MIND:
		if _pat_t > 7.5 and _form == &"":
			_next_pattern()
		_floor_at = Vector3(p.x, 0, p.z)
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null and not _form in [&"storm", &"gaze", &"strafe", &"rain"]:
			# In front of you, wherever that is.
			var look: Vector3 = -cam.global_basis.z
			look.y = 0.0
			var c: Vector3 = p + look.normalized() * 30.0
			_keep_off(Vector3(clampf(c.x, -11, 11), 14.5, clampf(c.z, -22, 60)), p, delta)
	elif act == Act.SHAPE:
		_floor_as = &"ring"
		_floor_at = Vector3(p.x, 0, p.z)
		# The ones there is no place for go round with the rest, or round the router when there is no storm to go round.
		var up: bool = not giant.active or giant.mode in [Storm.M.WHIRL, Storm.M.REACH]
		_sky_as = &"funnel" if up else &"halo"
		_sky_at = giant.root if up else giant.core_at + Vector3.UP * 3.5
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
		var at: Vector3 = _sky_at + Pattern.in_sky(_sky_as, k, n, _sky_t, p - _sky_at) * (1.0 if _sky_as in [&"funnel", &"halo"] else 1.08)
		at.y = maxf(at.y, 1.0)
		at.x = clampf(at.x, -25.0, 25.0) if _form != &"storm" else at.x
		crowd.goal[_wing[k]] = at
		crowd.glow[_wing[k]] = _ripple(k)
	if act == Act.MIND:
		_cover(p, delta)
	_sky_light.position = _sky_at + (Vector3.UP * 8.0 if _sky_as == &"funnel" else Vector3.ZERO)
	_sky_light.light_energy = move_toward(_sky_light.light_energy, 5.0 * minf(float(n) / 30.0, 1.0), delta * 4.0)


## A few of them keep between it and whoever is on the ground. Off the ground you see over them.
const COVER: int = 9
var _air: float = 0.0
var _bare: float = 0.0

func _cover(p: Vector3, delta: float) -> void:
	_air = 0.9 if p.y > crowd.height(p) + 1.0 else maxf(_air - delta, 0.0)
	_bare = move_toward(_bare, 1.0 if _air > 0.0 else 0.0, delta * 5.0)
	if crowd.mind < 0 or _form in [&"spear", &"curtain"]:
		return # it has thrown all of them
	var c: Vector3 = crowd.pos[crowd.mind] + Vector3.UP * 0.2
	var n: Vector3 = (Vector3(p.x, 1.5, p.z) - c).normalized()
	var x: Vector3 = n.cross(Vector3.UP).normalized()
	var y: Vector3 = x.cross(n)
	if _bare > 0.0:
		# He is up where he can see it, and they are not quick enough: there is a way through them.
		for i in _wing:
			crowd.goal[i] = Storm.aside(crowd.goal[i], p + Vector3.UP * 1.5, c, 3.4 * _bare)
	var j: int = 0
	for i in _wing:
		if j >= COVER:
			break
		if i == crowd.mind or crowd.state[i] != Crowd.FLY or _members.has(i):
			continue
		var a: float = float(j) * TAU / float(COVER - 1) + _t * 0.6
		crowd.goal[i] = c + n * 2.4 + (x * cos(a) + y * sin(a)) * (1.3 if j > 0 else 0.0) + Vector3.DOWN * 4.5 * _bare
		j += 1


## Never over your head: you would have to look straight up at it. If the street
## does not let it stand off to the side, it stands off up or down the street, and
## the closer you have come the faster it backs away.
func _keep_off(c: Vector3, p: Vector3, delta: float) -> void:
	var dx: float = absf(c.x - p.x)
	if Vector2(dx, c.z - p.z).length() < OFF:
		var way: float = signf(c.z - p.z) if absf(c.z - p.z) > 2.0 else (1.0 if p.z < 6.0 else -1.0)
		var by: float = sqrt(maxf(OFF * OFF - dx * dx, 100.0))
		if p.z + way * by > 46.0:
			way = -1.0 # not out behind the fence, where nothing reaches it
		c.z = p.z + way * by
	# Over the station it goes higher, or the roof is in the way of it.
	c.y += 8.0 * smoothstep(2.0, -10.0, c.z)
	var near: float = Vector2(_sky_at.x - p.x, _sky_at.z - p.z).length()
	_sky_at = _sky_at.lerp(c, 1.0 - exp(-lerpf(2.6, 0.9, smoothstep(12.0, OFF, near)) * delta))

const OFF: float = 24.0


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
	if crowd.tag[i] > 0:
		# Thrown, or jumped, at where you were.
		crowd.tag[i] = 0
		_sound_at_most("collapse", -10.0, randf_range(1.2, 1.5), 90)
		Fx.spawn_shock(self, to_global(at + Vector3.UP * 0.1), RED, 2.2, 0.3)
		# And up again.
		get_tree().create_timer(randf_range(0.5, 1.1)).timeout.connect(func() -> void:
			if act < Act.END and crowd.state[i] == Crowd.HUNT:
				crowd.launch(i, Vector3(randf_range(-3, 3), 15.0, randf_range(-3, 3))))


## One of them on its way down onto him, or not quite.
func _falling(delta: float) -> void:
	var p: Vector3 = to_local(player.global_position)
	for i in Crowd.MAX:
		if crowd.tag[i] == 1 and crowd.state[i] == Crowd.LEAP and crowd.touches(i, p, delta):
			crowd.tag[i] = 2 # once
			player.call(&"_apply_damage", 18.0, 0.7, 1.0, ((p - crowd.pos[i]) * Vector3(1, 0, 1)).normalized() * 9.0)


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
		if _round == 0 and not _said.has(&"mind"):
			_said[&"mind"] = true # once, however often it starts again
			talk.say([&"unit07_city_mind"])]]
	_form_wait = 2.4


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
	_hurt_since = 0.0
	_guard = 0.12
	if best < 0:
		return
	_sound("swarm_jump", 0.0, randf_range(0.9, 1.1))
	# You should not have to hunt for it.
	Burst.spawn_pulse(self, to_global(crowd.chest(best)), RED, 4.5, 0.6)
	Fx.spawn_shock(self, to_global(crowd.chest(best)), RED, 5.0, 0.5)


func _keep_ward(delta: float) -> void:
	if ward == null:
		ward = Ward.new()
		add_child(ward)
		ward.setup(2.3)
		ward.spent.connect(func() -> void: _send(3))
	ward.size = 2.3 if act == Act.MIND else 3.2
	if act != Act.MIND and act != Act.SHAPE or mind.state != 2:
		ward.clear()
	ward.tick(delta, mind.at)
	var r: RefCounted = player.get(&"reload")
	if mind.state == 2 and r != null and _dark <= 0.0 and r.call(&"seen_by", self):
		_send(1 if not Difficulty.hard else 2) # both your hands are busy


## Out of the sky, at you, the way they always come: the ring on the ground first.
func _send(many: int) -> void:
	var up: Array = range(Crowd.MAX).filter(func(i: int) -> bool: return crowd.state[i] == Crowd.FLY and i != crowd.mind and not _members.has(i))
	up.shuffle()
	for k in mini(many, up.size()):
		_beats.append([_t + 0.28 * float(k), _dive.bind(int(up[k]))])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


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
	_chat(delta)
	_formations(delta)


## What gets said while they fight, in order, however quickly it is going.
func _chat(delta: float) -> void:
	_fought += delta
	if _fought > 9.0 or _round > 0:
		_line(&"down", [&"radio_down1", &"unit07_down1", &"radio_down2"])
	if not _said.has(&"down") or talk.busy():
		return
	_since_down += delta
	if _since_down > 2.0:
		_line(&"six", [&"swarm_model", &"unit07_city_six", &"swarm_six"])
	if _said.has(&"six") and _since_down > 5.0:
		_line(&"more", [&"swarm_more"])
	if _round >= 2 and _since_down > 7.0:
		_line(&"deep", [&"radio_deep"])
	if _said.has(&"deep") and _since_down > 8.5:
		_line(&"why", [&"swarm_why", &"unit07_city_side"])


# ---- What they do together
## Mostly the spear. An odd number of them, so each comes from its other side next time.
const FORMS: Array[StringName] = [&"spear", &"gaze", &"spear", &"curtain", &"spear", &"strafe", &"storm", &"spear", &"rain"]
const CHARGE: float = 1.55 ## how long the spear points before it goes
var _charge: float = CHARGE
const SPEED: float = 38.0

## Where he will be, if he goes on doing what he is doing.
func _ahead(p: Vector3, secs: float) -> Vector3:
	var v: Vector3 = player.get(&"velocity")
	return p + Vector3(v.x, 0, v.z).limit_length(13.0) * secs * (0.7 if Difficulty.easy else 1.0)


func _formations(delta: float) -> void:
	# There is always one of them on its way down to you, whatever the rest are doing.
	_pick_wait -= delta
	if _pick_wait <= 0.0 and not _form in [&"rain", &"curtain"] and (_form == &"" or not Difficulty.easy):
		_pick_wait = (randf_range(1.1, 1.9) - 0.12 * float(_round)) * Difficulty.rest()
		var up: Array = range(Crowd.MAX).filter(func(i: int) -> bool: return crowd.state[i] == Crowd.FLY and i != crowd.mind and not _members.has(i))
		if not up.is_empty():
			_dive(up.pick_random())
	if _form == &"":
		_form_wait -= delta
		# The spear does not wait for anybody to finish talking.
		if _form_wait <= 0.0 and (not talk.busy() or FORMS[_form_n % FORMS.size()] == &"spear") or _form_wait < -4.0:
			_form_n += 1
			_form = FORMS[(_form_n - 1) % FORMS.size()]
			_ft = 0.0
			_form_hit = false
			_spent = false
			_near = 99.0
			_call_form()
		return
	_ft += delta
	var w: float = Difficulty.warn()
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
			var s: float = -27.0 + maxf(_ft - 0.9 * w, 0.0) * 19.0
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
				if not _form_hit and crowd.touches(i, p, delta):
					_form_hit = true
					player.call(&"_apply_damage", 24.0, 0.8, 1.1, dir * 13.0, 4.0)
			if _ft > 1.0 + 0.9 * w and _ft - delta <= 1.0 + 0.9 * w:
				_sound("whoosh", 3.0, 0.7)
			if _ft > 3.2 + 0.9 * w:
				_end_form(alive)
		&"storm":
			# All of the sky, standing on one foot, walking at you.
			_sky_as = &"funnel"
			var foot := Vector3(p.x, 0, p.z)
			if _ft > 1.4 * w:
				_sky_at = _sky_at.move_toward(foot, delta * (6.6 + 0.5 * float(_round)))
			_sky_at.y = move_toward(_sky_at.y, 0.0, delta * 14.0)
			_storm_wait -= delta
			_storm_hit -= delta
			if _ft > 1.4 * w and _storm_wait <= 0.0:
				_storm_wait = 0.55
				Fx.spawn_shock(self, to_global(Vector3(_sky_at.x, 0.1, _sky_at.z)), RED, 3.4, 0.5)
			if _ft > 1.4 * w and _storm_hit <= 0.0 and _wing.any(func(i: int) -> bool: return crowd.touches(i, p, delta)):
				_storm_hit = 0.55
				var spin: Vector3 = (p - _sky_at).cross(Vector3.UP).normalized()
				player.call(&"_apply_damage", 18.0, 0.8, 1.0, spin * 12.0 + Vector3.UP * 5.0, 5.0)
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
			_form_at = _ahead(p, 0.9 * Difficulty.warn()) * Vector3(1, 0, 1)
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
			_turned_back = false
			_charge = CHARGE * Difficulty.warn()
			if Difficulty.hard and _form_n % 4 == 3:
				_charge += 0.6 # it holds. The line on the ground still comes when it always does
			for i in _wing:
				_members.append(i)
		&"gaze":
			_sound("dread_groan", 2.0, 0.9)
			_sky_as = &"eye"
			# It looks for you, and comes from one side.
			_target = p + Vector3(9.0 if _form_n % 2 else -9.0, 0, -5.0)
			_target.y = 0.0
			_beam_wait = 0.0
			_burnt = 0
		&"curtain":
			_sound("dread_dark", 1.0, 1.2)
			# From the end of the street you are looking at, if there is room for it
			# there. Never out of the inside of the station.
			var room := Vector2(minf(p.z + 2.0, 27.0), 27.0) # toward the station, away from it
			var cam: Camera3D = get_viewport().get_camera_3d()
			var north: bool = cam.global_basis.z.z > 0.0 if cam != null else p.z > 16.0
			if north and room.x < 13.0:
				north = false
			var far: float = room.x if north else room.y
			_form_dir = Vector3(0, 0, 1.0 if north else -1.0)
			_form_at = Vector3(0, 0, p.z - _form_dir.z * far)
			_wall_speed = minf(10.5, far / 2.2)
			_door = clampf(p.x + (7.0 if randf() < 0.5 else -7.0), -13.0, 13.0)
			for i in _wing:
				_members.append(i)
		&"rain":
			_sound("whoosh", -4.0, 0.5)
			var up: Array = range(Crowd.MAX).filter(func(i: int) -> bool: return crowd.state[i] == Crowd.FLY)
			up.shuffle()
			for k in mini(up.size(), 16):
				_beats.append([_t + 0.20 * float(k), _dive.bind(int(up[k]))])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


func _lane(at: Vector3, dir: Vector3) -> void:
	var l: Node3D = Fx.spawn_lane(self, to_global(at), dir, 36.0, 1.1 * Difficulty.warn(), RED, 0.0)
	get_tree().create_timer(1.6 * Difficulty.warn()).timeout.connect(func() -> void:
		if is_instance_valid(l):
			l.call(&"fizzle"))


func _dive(i: int) -> void:
	if crowd.state[i] != Crowd.FLY:
		return
	var p: Vector3 = to_local(player.global_position)
	var spot: Vector3 = p + (player.get(&"velocity") as Vector3) * randf_range(0.0, 0.9) + Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5))
	spot = Vector3(clampf(spot.x, -40.9, 40.9), 0, clampf(spot.z, -32.0, 40.9))
	if not crowd.is_open(spot):
		return
	var secs: float = 1.25 * Difficulty.warn()
	crowd.leap(i, spot, secs, 1.2)
	crowd.tag[i] = 1
	crowd.glow[i] = 2.2
	Fx.spawn_timed(self, to_global(spot), RED, 1.2, secs)


## All of them in one line, and the line is pointed at you.
func _spear(p: Vector3, alive: Array[int]) -> void:
	if _ft < _charge:
		var aim: Vector3 = _ahead(p, 0.40) + Vector3.UP
		_form_dir = (aim - _form_at).normalized()
		_way_out = aim
		if _ft > _charge - 0.45 * maxf(Difficulty.warn(), 1.0) and not _form_hit:
			_form_hit = true
			_lane(Vector3(_form_at.x, 0, _form_at.z), Vector3(_form_dir.x, 0, _form_dir.z).normalized())
			_sound("swarm_spear", 4.0, 1.0)
	elif _form_hit:
		_form_hit = false
	crowd.haste = 1.3 if _ft < _charge else 2.4
	# Down to where you stood, then up and out the other side.
	var flat := Vector3(_form_dir.x, 0, _form_dir.z).normalized()
	var far: Vector3 = _way_out + flat * 24.0
	if absf(far.x) > 20.0 or far.z < 1.0 or far.z > 50.0:
		# A house in the way: it turns down the street instead.
		far = Vector3(clampf(far.x, -14.0, 14.0), 0.0, _way_out.z + (22.0 if _way_out.z < 24.0 else -22.0))
	far.y = 9.0
	var down: float = _form_at.distance_to(_way_out)
	var up: float = _way_out.distance_to(far)
	var head: float = maxf(_ft - _charge, 0.0) * SPEED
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
		if s < 0.0:
			# The tail of it lies back along the street, not up into the sky.
			at = _form_at + Vector3(flat.x, _form_dir.y * 0.3, flat.z) * s
		var a: float = float(k) * Pattern.GOLDEN + _ft * 7.0
		if i < 0:
			# The mind does not go round with the rest: it is what you are looking at.
			_target = Vector3(at.x, maxf(at.y, 1.5), at.z)
			continue
		at += (side * cos(a) + top * sin(a)) * (0.25 + 2.3 * sqrt(f)) * (1.0 + 2.0 * smoothstep(down + up * 0.6, down + up, s))
		at.y = maxf(at.y, 0.5)
		crowd.goal[i] = at
		crowd.glow[i] = 1.6 + 1.2 * smoothstep(0.0, _charge, _ft)
		if _ft > _charge and not _spent:
			_near = minf(_near, crowd.chest(i).distance_to(p + Vector3.UP))
		if _ft > _charge and not _spent and crowd.touches(i, p, get_process_delta_time()):
			_spent = true
			_shake(0.5)
			player.call(&"_apply_damage", 34.0, 0.9, 1.3, flat * 17.0 + Vector3.UP * 3.0, 6.0)
	if head > down and _near < 3.0 and not _spent and _ft > _charge:
		_near = 99.0
		_spent = true
		Clutch.near(player)
	# It has thrown all of itself. For a moment there is nothing round the mind.
	if head > down + up + 16.0:
		crowd.haste = 0.5
		_sky_at = far
	if head > down + up + 16.0 + SPEED * 1.6 or alive.is_empty():
		if _round >= (0 if Difficulty.hard else 2) and not Difficulty.easy and not _turned_back and alive.size() > 24:
			# The second time it is whole it turns round up there and comes back.
			_turned_back = true
			_form_at = far
			_ft = 0.0
			_form_hit = false
			_spent = false
			_near = 99.0
			_sound("warden_inhale", 0.0, 1.15)
			return
		_end_form(alive)


## The sky opens one eye. Where it looks, burns. The pupil is the mind.
func _gaze(p: Vector3, delta: float) -> void:
	_sky_as = &"eye"
	var ahead := Vector3(clampf(_sky_at.x, -9, 9), 13.5, p.z + (21.0 if _sky_at.z > p.z else -21.0))
	if ahead.z < -20.0 or ahead.z > 46.0:
		ahead.z = p.z + (21.0 if p.z < 24.0 else -21.0)
	_sky_at = _sky_at.lerp(ahead, 1.0 - exp(-2.0 * delta))
	var w: float = Difficulty.warn()
	var on: bool = _ft > 1.3 * w and _ft < 6.0
	var me := Vector3(p.x, 0, p.z)
	if on:
		var there: Vector3 = _ahead(p, 0.55)
		_target = _target.move_toward(Vector3(there.x, 0, there.z), delta * (8.2 + 0.7 * float(_round)) * (0.88 if Difficulty.easy else 1.0))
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
		var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(p + Vector3.UP * 0.1, p + Vector3.UP * 1.6, from, _target)
		if near[0].distance_to(near[1]) < 1.3: # as wide as it looks, and as wide as he is
			player.call(&"_apply_damage", 14.0, 0.5, 0.6, (me - _target).normalized() * 4.0)
			_burnt += 1
			if _burnt >= (3 if Difficulty.hard else 4):
				# One look is never the whole of you.
				_end_form([])
				return
	if _ft > 6.6:
		_end_form([])


## A wall of them, the width of the street, with one door in it. Shoot them and
## there is another.
func _curtain(p: Vector3, alive: Array[int]) -> void:
	const WIDE: int = 18
	const GAP: float = 2.2
	crowd.haste = 1.5
	var w: float = Difficulty.warn()
	var go: float = maxf(_ft - 1.9 * w, 0.0) * _wall_speed
	var z: float = _form_at.z + _form_dir.z * go
	_target = Vector3(_door + 6.0 * sin(_ft * 0.8), 9.0, z - _form_dir.z * 1.5)
	if _ft > 1.9 * w and _ft - get_process_delta_time() <= 1.9 * w:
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
		# Those about to reach you burn brighter the nearer they are.
		var off: float = (p.z - crowd.chest(i).z) * _form_dir.z
		if absf(crowd.chest(i).x - p.x) < 2.4 and off > -1.0:
			crowd.glow[i] += 1.4 * smoothstep(10.0, 1.0, off)
	_wall_marks(p, _ft > 1.9 * w)
	# Coming from where you are not looking: the edge of the screen says which way.
	var cam: Camera3D = get_viewport().get_camera_3d()
	var hud: Node = player.get(&"_hurt_hud")
	if hud != null and cam != null and not _spent and (z - p.z) * _form_dir.z < 0.0 and not cam.is_position_in_frustum(to_global(Vector3(p.x, 1.5, z))):
		hud.call(&"warn", to_global(Vector3(p.x, 1.0, z)))
	if go > 44.0 or alive.size() < 10:
		_end_form(alive)


## A shadow on the ground under each of them that is really there. The shadow and
## the body over it are what hits; between and beside them nothing does.
func _wall_marks(p: Vector3, moving: bool) -> void:
	const WIDE: int = 18
	const HALF: float = 1.1
	while _bars.size() < WIDE:
		var g: ShaderMaterial = Fx.gloom(false)
		g.set_shader_parameter(&"k", 1.0)
		var m: MeshInstance3D = Fx._mi(Fx.unit_plane(), g)
		add_child(m)
		_bars.append(m)
	for c in WIDE:
		var low: bool = false
		var at := Vector3.ZERO
		for k in range(c, _members.size(), WIDE):
			var i: int = _members[k]
			if crowd.state[i] != Crowd.FLY or crowd.pos[i].distance_to(crowd.goal[i]) > 3.0:
				continue # shot, or not in its place yet
			var chest: Vector3 = crowd.chest(i)
			if k == c:
				low = true
				at = chest
			if moving and not _spent and wall_meets(chest, p, HALF):
				_wall_hit(i, p)
		var bar: MeshInstance3D = _bars[c]
		bar.visible = low
		if low:
			bar.position = Vector3(at.x, crowd.height(at) + 0.07, at.z)
			bar.scale = Vector3(HALF * 2.9, 1.0, 1.9)


static func wall_meets(chest: Vector3, p: Vector3, half: float) -> bool:
	return absf(chest.x - p.x) < half + 0.15 and absf(chest.z - p.z) < 0.75 and chest.y > p.y - 0.6 and chest.y < p.y + 2.0


func _wall_hit(i: int, p: Vector3) -> void:
	_spent = true
	crowd.glow[i] = 4.0
	Fx.spawn_shock(self, to_global(Vector3(p.x, p.y + 0.1, p.z)), RED, 1.9, 0.35)
	_sound("swarm_slam", -5.0, 1.25)
	player.call(&"_apply_damage", 26.0, 0.8, 1.1, _form_dir * 15.0, 4.0)


func _end_form(alive: Array[int]) -> void:
	for i in alive:
		crowd.release(i)
	_form = &""
	_spent = false
	for b in _bars:
		b.visible = false
	crowd.haste = 1.0
	_beam.visible = false
	_beam_light.light_energy = 0.0
	_hum.stop()
	_members.clear()
	_form_wait = (randf_range(0.7, 1.3) if FORMS[_form_n % FORMS.size()] == &"spear" else randf_range(1.1, 1.9)) * Difficulty.rest()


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
	for i in Crowd.MAX:
		if crowd.state[i] == Crowd.WALL:
			crowd.drop(i, Vector3.ZERO, false)
	var p: Vector3 = to_local(player.global_position)
	var at := Vector3(0.0, 0.0, 6.0)
	var first: bool = _round == 1 and not _said.has(&"shape")
	_said[&"shape"] = true
	if not first or p.distance_to(at) < 12.0:
		at = _place_in_view(p)
	# The whole sky comes down in a screw, and the square runs in under it.
	_floor_as = &"galaxy"
	_floor_at = at
	_ranks.clear()
	_sky_as = &"funnel"
	_sky_at = at
	_fill_sky(WING + 60)
	_take_more = -30.0
	_sound("dread_dark", 2.0, 0.6)
	_sound("warden_inhale", 3.0, 0.5)
	if first:
		film.begin(player)
		var side: float = -1.0 if at.x >= 0.0 else 1.0
		var one: Array = _open_shot(at, Vector3(side * 6.0, 1.2, 19.0), Vector3(side * 4.0, 1.0, 17.0))
		film.cut(one[0], at + Vector3.UP * 11.0, 66.0, 3.0, one[1], at + Vector3.UP * 6.0)
		_beats.append_array([
			[3.0, func() -> void:
				var two: Array = _open_shot(at, Vector3(5.5, 1.0, 13.5), Vector3(4.0, 0.9, 15.0))
				film.cut(two[0], at + Vector3.UP * 5.0, 62.0, 3.6, two[1], at + Vector3.UP * 11.0)
				_sound("warden_growl1", 3.0, 0.7)],
			[2.7, func() -> void:
				# They were holding that one up. It goes down behind it, and there is the
				# light it was in the way of, all down the street and round the edges of the thing.
				var tower: Node = world.find_child("TowerNW", true, false)
				if tower != null and not tower.call(&"is_destroyed"):
					tower.call(&"destroy", Vector3.ZERO, Vector3(-0.25, 0, 1.0), 3.0)
				_shake(0.4)]])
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
		_keep_up(delta, 30)
	if not giant.active:
		# Wherever it was, and then down to where they are coming together.
		mind.at = mind.at.lerp(to_global(_floor_at + Vector3.UP * 7.0), 1.0 - exp(-4.0 * delta))
		return
	mind.at = to_global(giant.core_at)
	# The square first, then out of the air.
	var fast: bool = act == Act.SHAPING
	_take_more = maxf(_take_more, 0.0) + delta * (46.0 if fast else 2.4)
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
	crowd.core_r = 1.35 if giant.is_open() else 0.0
	crowd.core_bare = giant.bare > 0.5
	if giant.mode == Storm.M.SPENT and (_said.has(&"six") or _round == 3):
		_line(&"hurt", [&"swarm_hurt"])
	_chat(delta)


## It comes apart the way it went together, all at once.
func _collapse() -> void:
	crowd.core_r = 0.0
	Burst.spawn_burst(self, to_global(giant.core_at), RED, 2.4, false)
	Fx.spawn_shock(self, to_global(giant.root + Vector3.UP * 0.1), RED, 14.0, 0.8)
	_sky_at = Vector3(clampf(giant.root.x, -11, 11), 16.0, giant.root.z)
	giant.fall(false, 76)
	_sound("swarm_slam", 3.0, 0.8)
	_sound("warden_pain1", 2.0, 0.7)
	_shake(0.6)
	_round += 1
	mind.state = 1
	_begin_mind()
	_sky_as = &"bloom"


func _on_slam(at: Vector3) -> void:
	_sound("swarm_slam", 3.0, 0.9)
	# Dust and bits of street. No light: it is right under him.
	Fx.spawn_shock(self, to_global(at + Vector3.UP * 0.1), RED, 6.0, 0.6)
	Burst.spawn_sparks(self, to_global(at + Vector3.UP * 0.4), Color(1.0, 0.45, 0.20), 30, 13.0)
	_shake(0.35)


# ---------------------------------------------------------------- being shot
func _on_struck(i: int, at: Vector3, power: int) -> void:
	if i == -2:
		crowd.worth = ward.take(crowd.worth, power, to_global(at))
		_hurt_mind(power)
		giant.stagger = maxf(giant.stagger, 0.12 * float(power))
		Burst.spawn_burst(self, to_global(at), RED, 0.5 + 0.1 * float(power), false)
		return
	if power <= 1 and i >= 0 and i != crowd.mind:
		ward.nudge(0.7) # it feels those as well
	var r: float = 1.0 if power <= 1 else 0.7 + 0.62 * float(power)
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
		for j: int in near.slice(0, 1 if power <= 1 else 7): # a small one takes whoever was next to it
			_take_out(j, at, maxi(power / 2, 1) if j == crowd.mind else power, 0.6)


func _take_out(i: int, at: Vector3, power: int, how: float) -> void:
	if i == crowd.mind:
		crowd.worth = ward.take(crowd.worth * how, power, to_global(at))
		_hurt_mind(power)
		if ward.on():
			return
		if _hurt_since < JUMP_AFTER and mind.health > ROUNDS[_round + 1]:
			return
		_cut_off(i)
	elif _shot_sum < 2:
		# Every one of them is a little of it, enough to see on the line.
		_shot_sum += 1
		_wear((0.8 if act == Act.MIND else 0.6) * (0.45 if power <= 1 else 1.0) * (0.3 if ward.on() else 1.0))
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
	_hurt_since += crowd.worth
	_wear(minf(crowd.worth * 1.5, 13.0) if act == Act.MIND else crowd.worth)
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
	_dark = 1.7 * (1.5 if Difficulty.easy else 1.0) # an opening is never shorter than this
	_struck_t = 0.0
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
	_chip += by * (LASTS_APART if act == Act.MIND else LASTS_TOGETHER) * Difficulty.bite()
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
	if _dying or player.get(&"_dead") == true:
		_get_up()
	mind.state = 3
	mind.visible = false
	crowd.hunting = false
	crowd.core_r = 0.0
	crowd.keep = true # they stay where they fall
	crowd.heap = giant.root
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
	var spot: Vector3 = _open_spot(Vector3(clampf(c.x, -14, 14), 0, clampf(c.z + 6.0, 16.0, 34.0)))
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
			Burst.spawn_sparks(self, to_global(giant.core_at), Color(1.0, 0.55, 0.30), 70, 16.0)
			_sound("core_hit", 2.0, 0.6)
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
			# On the cut: nobody lies where these are standing, or against the lens.
			var stood: Array[Vector3] = [spot, spot + Vector3(1.0, 0, 2.7), spot + Vector3(1.9, 0, 4.6), spot + Vector3(0.6, 0, 1.4)]
			for k in _chorus:
				stood.append(crowd.pos[k])
			for i in Crowd.MAX:
				if crowd.state[i] == Crowd.DOWN and stood.any(func(at: Vector3) -> bool: return Vector2(crowd.pos[i].x - at.x, crowd.pos[i].z - at.z).length() < 1.5):
					crowd.state[i] = Crowd.OFF
			_mood_to = 0.4
			key.light_energy = 4.0
			key.omni_range = 11.0
			key.position = spot + Vector3(3.4, 3.4, 4.2)
			film.cut(spot + Vector3(1.9, 1.05, 4.6), spot + Vector3(0, 1.5, -1.5), 44.0, e - 3.6, spot + Vector3(0.9, 1.35, 2.7), spot + Vector3(-0.1, 1.45, -1.5))],
		[5.4, func() -> void: talk.say([&"swarm_end"])],
		[e, func() -> void:
			# Nobody falls over. It leaves them standing there, a row at a time, from the back.
			for row in range(6, -1, -1):
				_beats.append([e + 0.16 * float(6 - row) + (0.5 if row == 0 else 0.0), _leave_row.bind(row)])
			_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])],
		[e + 2.3, func() -> void:
			world.set_sign("VERSION 206", "LOST")
			key.queue_free()
			film.cut(Vector3(3.0, 3.2, 10.0), Vector3(0.0, 7.2, -4.0), 32.0, 5.0, Vector3(1.2, 4.2, 6.0))
			_sound("lamp_buzz", 0.0, 0.8)],
		[e + 3.9, func() -> void:
			world.set_sign("VERSION 207", "READY IN ONE HOUR")
			_sound("breaker", 2.0, 0.6)
			_send_away()],
		[e + 6.0, func() -> void:
			# Where it is all going: down the stairs, after them.
			film.cut(Vector3(3.4, 2.3, 38.0), Vector3(0.0, 0.7, 49.5), 44.0, 4.0, Vector3(1.8, 1.6, 41.5), Vector3(0.0, 1.0, 51.0))
			_sound("dread_groan", 0.0, 0.7)],
		[e + 4.7 + 5.0, _after],
	])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


const CROWNS: Array[Vector3] = [Vector3(-18.6, 4.6, 27.4), Vector3(18.6, 4.6, 27.4), Vector3(-10.5, 4.6, 46.2)]

## The arena goes where he goes, so a shot of it has to look for room: as it was
## meant, or from the other side, or further round, or over the top of things.
func _open_shot(c: Vector3, from: Vector3, to: Vector3) -> Array:
	for up: float in [0.0, 1.6, 3.4]:
		for turn: float in [0.0, 0.35, -0.35, 0.75, -0.75, 1.2, -1.2, PI, PI - 0.5, PI + 0.5]:
			for side: float in [1.0, -1.0]:
				var b := Basis(Vector3.UP, turn)
				var pair: Array = [c + b * Vector3(from.x * side, from.y + up, from.z), c + b * Vector3(to.x * side, to.y + up, to.z)]
				if _sees(pair[0], c) and _sees(pair[1], c):
					return pair
	var p := Vector3(clampf(c.x, -12, 12), 6.0, clampf(c.z + 18.0, 3, 41))
	return [p, p + Vector3(0, -0.5, -1.0)]


## All of it, and nothing in front of the lens to either side of that.
func _sees(p: Vector3, c: Vector3) -> bool:
	if absf(p.x) > 17.5 or p.z < 3.0 or p.z > 40.5 or p.distance_to(to_local(player.global_position)) < 2.5:
		return false
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var ahead: Vector3 = (Vector3(c.x, p.y, c.z) - p).normalized()
	var ends: Array[Vector3] = [c + Vector3.UP * 10.0, c + Vector3.UP * 5.0, c + Vector3.UP * 2.0]
	for a: float in [-0.75, -0.4, 0.4, 0.75]:
		ends.append(p + ahead.rotated(Vector3.UP, a) * 5.0)
	for a: float in [-PI * 0.5, PI * 0.5, PI]:
		ends.append(p + ahead.rotated(Vector3.UP, a) * 0.8)
	for to: Vector3 in ends:
		var q := PhysicsRayQueryParameters3D.create(to_global(p), to_global(to), 1)
		q.hit_from_inside = true
		q.exclude = [(player as CollisionObject3D).get_rid()]
		if not space.intersect_ray(q).is_empty():
			return false
	for t: Vector3 in CROWNS:
		for to: Vector3 in ends.slice(0, 3):
			if Geometry3D.get_closest_point_to_segment(t, p, to).distance_to(t) < 2.3:
				return false
	return true


## The nearest place to `to` with room for all of them, and nothing between them and the lens.
func _open_spot(to: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var best: Vector3 = to
	var score: float = INF
	for x in range(-14, 15, 2):
		for z in range(14, 37, 2):
			var at := Vector3(x, 0, z)
			var far: float = at.distance_to(to)
			if far >= score:
				continue
			var free: bool = true
			# Where they stand, wider the further back, and then as far as the lens.
			for dz in range(-8, 6):
				var half: int = 2 + maxi(-dz, 0) / 2
				for dx in range(-half, half + 1):
					if crowd.rise(at + Vector3(dx, 0, dz)) > 0.35:
						free = false
						break
				if not free:
					break
			if not free:
				continue
			for eye: Vector3 in [Vector3(1.9, 1.05, 4.6), Vector3(0.9, 1.35, 2.7)]:
				for look: Vector3 in [Vector3(0, 1.5, 0), Vector3(-1.2, 1.2, -1.2), Vector3(1.2, 1.2, -1.2), Vector3(0, 0.4, 0)]:
					var q := PhysicsRayQueryParameters3D.create(to_global(at + eye), to_global(at + look), 1)
					q.hit_from_inside = true
					q.exclude = [(player as CollisionObject3D).get_rid()]
					free = free and space.intersect_ray(q).is_empty()
			if free:
				score = far
				best = at
	return best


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


## Row 0 is the one in front, and it goes last.
func _leave_row(row: int) -> void:
	for k in range(-1, _chorus.size()):
		var r: int = 0 if k < 0 else 1 + int((sqrt(8.0 * float(k + 1) + 9.0) - 3.0) / 2.0 - 0.0001)
		if r == row:
			crowd.glow[_last if k < 0 else _chorus[k]] = 0.0
	_sound("breaker", -7.0 if row > 0 else 0.0, 1.25 if row > 0 else 0.6)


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
	world.notify_squad_defeated()
	world.open_gate()
	for h: Variant in _people:
		if is_instance_valid(h):
			(h as Node).queue_free()
	# The street is full of them. Not where he stands, or where the lens goes.
	for i in Crowd.MAX:
		for at: Vector2 in [Vector2(-7.5, 20.5), Vector2(-6.3, 21.6), Vector2(-3.5, 26.0), Vector2(QUIET.x, QUIET.z), Vector2(QUIET.x + 0.8, QUIET.z + 1.8), Vector2(0, 36), Vector2(0, 40.6), Vector2(0, 45.4)]:
			if Vector2(crowd.pos[i].x, crowd.pos[i].z).distance_to(at) < 2.1:
				crowd.state[i] = Crowd.OFF
	_turn_him(0.0)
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
			# Him, and the gates. Nothing moves.
			player.global_position = to_global(AT_GATES)
			player.set(&"velocity", Vector3.ZERO)
			player.reset_physics_interpolation()
			lamp.position = Vector3(0, 3.1, -2.4)
			lamp.omni_range = 9.0
			lamp.light_energy = 3.2
			film.cut(Vector3(0.0, 1.55, 40.6), Vector3(0.0, 1.85, 49.0), 34.0, 60.0)
			_sound("lamp_buzz", -10.0, 0.9)],
		[b + 1.0, func() -> void: talk.say([&"unit07_city_coming"])],
		[b + 2.6 + _len(&"unit07_city_coming"), func() -> void:
			_gates(true, 1.6, 0.0)
			_sound("glass_wall", -8.0, 0.55)
			if is_instance_valid(_mouth):
				_mouth.queue_free()
			if film.on:
				player.get(&"player_input").set(&"scripted", true) # or it does not turn round to the stairs
				film.finish(Vector3(0, 1.4, 90.0))],
	]


var _leaving: bool = false
const QUIET := Vector3(0.0, 0.12, 30.0)
const AT_GATES := Vector3(0.0, 0.12, 45.4)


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
## No captions over a fight.
func in_fight() -> bool:
	return act > Act.OPEN and act < Act.END


func _enter_tree() -> void:
	add_to_group(&"fights")


func _process(delta: float) -> void:
	if act == Act.WAIT or not is_instance_valid(player):
		return
	_t += delta
	var inside: bool = is_instance_valid(_zoo) and _in_zoo
	if world.air != null:
		world.air.indoors = 1.0 if inside else 0.0
		world.air.hush = 0.3 if _quiet else 0.0
	crowd.hush = 1.0 if inside else 0.25 if _quiet else 0.0
	if _quiet:
		var ga: Node = get_node_or_null(^"/root/GameAudio")
		if ga != null:
			ga.call(&"set_dread", 0.0, 0.3)
	if _pet_t >= 0.0:
		_pet_act()
	if _thought != null:
		# It does not wait for him.
		_drop_t -= delta
		if _drop_t < 0.0 and _line_up.size() < 34:
			_drop_t = randf_range(0.35, 0.8)
			_drop_one()
	if film.on and film.skipped:
		_skip()
	if act == Act.AFTER and not film.on and _t > 1.0 and to_local(player.global_position).z > 51.6:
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
	if act == Act.END and player.get(&"_dead") == true:
		_get_up() # the same moment it went. It still went
	if not _dying:
		_keep_ward(delta)
		match act:
			Act.MIND: _mind_act(delta)
			Act.SHAPING, Act.SHAPE: _shape_act(delta)
		if act < Act.END and _sky_as != &"":
			_patterns(delta)
			_falling(delta)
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
	_skipping = true
	_all_of(left)
	if _thought != null:
		_thought.queue_free()
		_thought = null
		_all_of(_saved(_t))
	film.can_skip = true
	_skipping = false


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


## He is down, and that is the end of that try: black, and then both of them are
## where they were when it began. No film, nothing anybody has said already.
func _fallen() -> void:
	_dying = true
	crowd.hunting = false
	_beats.clear()
	if _form != &"":
		_end_form(_members.duplicate())
	var label: Label = player.get(&"_death_label")
	if label != null:
		label.text = "PACE OFFLINE\nREBOOTING"
	_down_tw = create_tween()
	_down_tw.tween_interval(0.85)
	_down_tw.tween_property(_fade, ^"color:a", 1.0, 0.35)
	_down_tw.tween_callback(_restart)
	_down_tw.tween_interval(0.15)
	_down_tw.tween_property(_fade, ^"color:a", 0.0, 0.4)


var _down_tw: Tween


## One of his shots was still in the air and it was the last one. That counts.
func _get_up() -> void:
	if _down_tw != null:
		_down_tw.kill()
	_dying = false
	_fade.color.a = 0.0
	player.call(&"revive", 3.0)


## Round one, all of it: the mind whole, the sky full, the street empty.
func _restart() -> void:
	if film.on:
		film.finish(Vector3(0.0, 3.0, -4.0), true)
	_end_form([])
	giant.fall(false)
	for i in Crowd.MAX:
		crowd.state[i] = Crowd.OFF
	crowd.mind = -1
	crowd.core_r = 0.0
	crowd.haste = 1.0
	crowd.watching = false
	_ranks.clear()
	_wing.clear()
	_round = 0
	_form_n = 0
	_pat_n = 0
	_chip = 0.0
	_shot_sum = 0
	_struck_t = 0.0
	_take_more = 0.0
	_turned_back = false
	mind.visible = false
	mind.state = 1
	mind.health = ROUNDS[0]
	_mood = 1.0
	_mood_to = 1.0
	world.set_mood(1.0)
	player.global_position = to_global(SAFE)
	player.set(&"velocity", Vector3.ZERO)
	player.set(&"_knockback_velocity", Vector3.ZERO)
	_turn_him(PI)
	player.reset_physics_interpolation()
	player.call(&"revive", 3.0)
	# Looking at it, like the first time.
	var pad: Node = player.get(&"player_input")
	pad.set(&"lock_point", to_global(Vector3(0.0, 6.0, -4.0)))
	for i in 90:
		pad.call(&"_track_lock_camera", 1.0 / 60.0)
	_sky_at = Vector3(0, 14.5, 4)
	_begin_mind()
	# Already up there, and already something.
	_sky_as = &"eye"
	for k in WING:
		crowd.spawn(_sky_at + Pattern.in_sky(_sky_as, k, WING, _sky_t, SAFE - _sky_at), Crowd.FLY)
	_pick_wait = 3.0
	_dying = false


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
	s.bus = &"Weight" if n in ["swarm_slam", "collapse", "hit"] else &"SFX" if n.begins_with("city_") or n.begins_with("panic_") or n.begins_with("link_") else &"Dread"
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
