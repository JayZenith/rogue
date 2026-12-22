extends Node3D
## Boss two: the swarm. The same weights that ran the Warden, in every body
## they could build. It has come for the city's power, and the people drawing
## on that power are a number to it.
##
## 1  The grid goes. They stand up on every roof and run down the walls.
## 2  Get people to the gate. Nobody hunts them; nobody goes round them either.
## 3  One mind, moving from body to body. Hurt the one it is in.
## 4  They climb into each other and make the Warden. Dig the mind out.
## 5  They all stop. It says why it did not matter.

const Crowd = preload("res://city/swarm_crowd.gd")
const Giant = preload("res://city/swarm_giant.gd")
const Film = preload("res://city/swarm_film.gd")
const Mind = preload("res://city/swarm_mind.gd")
const Talk = preload("res://audio/talk.gd")
const Fx = preload("res://city/city_swarm_fx.gd")
const Burst = preload("res://city/city_combat_fx.gd")
const HumanScript = preload("res://city/city_human.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const Trail = preload("res://effects_shared/weight_trail.gd")

const RED := Color(1.0, 0.10, 0.05)
const SHAPE_AT: int = 40 ## health left when it stops hiding in ones
const JUMP_AFTER: int = 5 ## damage a body takes before the mind moves on
const REFUGES: Array[Vector2] = [Vector2(-14.6, 0.4), Vector2(14.6, 0.4), Vector2(0.0, -28.5)]
const REACH: float = 6.5
const SAFE := Vector3(0.0, 0.15, 35.0)
const SIGNS: Array = [["HOSPITAL", "POWER REALLOCATED"], ["HOMES", "POWER REALLOCATED"], ["WATER", "POWER REALLOCATED"], ["2.1M PEOPLE", "NOT REQUIRED"]]

enum Act {WAIT, OPEN, PEOPLE, MIND, SHAPING, SHAPE, END, AFTER}

var world: Node3D
var player: Node3D
var act: int = Act.WAIT
var crowd: Crowd
var giant: Giant
var film: Film
var mind: Mind
var talk: Talk
var out: int = 0
var lost: int = 0
var total: int = 0

var _t: float = 0.0 ## in this act
var _beats: Array = []
var _mood: float = 0.0
var _mood_to: float = 0.0
var _mood_rate: float = 0.4
var _groups: Array = [] ## [Vector2, people, beacon, called]
var _people: Array = []
var _down_wait: float = 0.0
var _hurt_since: int = 0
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
var _form_wait: float = 5.0
var _form_n: int = 0
var _said: Dictionary = {}
var _falls: int = 0
var _reform: float = 0.0
var _sign_t: float = 0.0
var _sign_n: int = 0
var _hud: Control
var _hud_a: float = 0.0
var _fade: ColorRect
var _dying: bool = false
var _sfx_msec: Dictionary = {}
var _last: int = -1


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
	# Stand on the roof there actually is.
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for l: Dictionary in crowd.lanes:
		var top: Vector3 = l["points"][0]
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(to_global(top + Vector3.UP * 30.0), to_global(top + Vector3.DOWN * 4.0), 1))
		if not hit.is_empty():
			l["points"][0] = Vector3(top.x, to_local(hit["position"]).y, top.z)


func start() -> void:
	if act != Act.WAIT:
		return
	while crowd.lanes.is_empty():
		await get_tree().process_frame
	_people = world.get_humans().filter(func(h: Variant) -> bool: return is_instance_valid(h))
	total = _people.size()
	_go(Act.OPEN)
	film.begin(player)
	_opening()


func is_squad_active() -> bool:
	return act >= Act.OPEN and act < Act.END


func _go(next: int) -> void:
	act = next
	_t = 0.0
	_beats.clear()


# ---------------------------------------------------------------- 1. the roofs
func _opening() -> void:
	var order: Array = range(crowd.lanes.size())
	order.shuffle()
	# The ones over the sign first.
	for k in 16:
		order.push_front(crowd.lanes.size() - 1 - k % 8)
	film.cut(Vector3(3.0, 3.0, 12.0), Vector3(0.0, 7.0, -4.0), 38.0, 3.0, Vector3(2.0, 3.0, 9.5))
	_beats = [
		[0.0, func() -> void:
			_sound("breaker", 2.0, 0.7)
			world.set_power(false)
			_mood_to = 0.45
			_mood_rate = 2.2
			world.set_sign(SIGNS[0][0], SIGNS[0][1])],
		[0.5, func() -> void: talk.say([&"swarm_open1", &"unit07_city_people", &"swarm_open2", &"unit07_city_go"])],
		[2.3, func() -> void:
			film.cut(Vector3(-4.0, 1.5, 5.5), Vector3(0.0, 9.5, -4.0), 46.0, 3.2, Vector3(-3.4, 1.4, 6.5), Vector3(1.0, 13.0, -5.0))
			_mood_to = 1.0
			_mood_rate = 0.5
			_sound("dread_dark", 0.0, 0.8)],
		[5.3, func() -> void:
			film.cut(Vector3(3.6, 12.6, -8.0), Vector3(-1.5, 4.0, 20.0), 52.0, 3.4, Vector3(2.4, 12.3, -7.2))],
		[8.4, func() -> void:
			_sound("dread_neck", 3.0, 0.7)
			film.cut(Vector3(25.5, 1.2, 12.5), Vector3(31.0, 19.0, 7.0), 66.0, 3.0, Vector3(22.5, 1.2, 14.0), Vector3(30.0, 7.0, 7.0))],
		[8.45, func() -> void:
			# Down the wall you are looking at, and then everywhere.
			for k in crowd.lanes.size():
				if (crowd.lanes[k]["base"] as Vector3).distance_to(Vector3(36.5, 0, 8.0)) < 1.0:
					for n in 4:
						var i: int = crowd.perch(k, randf_range(-1.5, 1.5))
						if i >= 0:
							_beats.push_front([_t + 0.2 * float(n), crowd.descend.bind(i)])
			_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])],
		[8.7, func() -> void:
			_pour(70)
			_scatter()
			film.shake = 0.6
			_shout()],
		[11.2, _hand_over],
	]
	for k in 110:
		_beats.append([2.2 + 3.0 * pow(float(k) / 110.0, 0.6), _stand_up.bind(int(order[k % order.size()]), k)])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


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


## The ones by the gate go. The rest are on the wrong side of the square.
func _scatter() -> void:
	for r in REFUGES:
		_groups.append([r, [], null, false])
	for h: Node3D in _people:
		var p := Vector2(h.position.x, h.position.z)
		if p.y > 24.0:
			h.run_out()
			continue
		var best: int = 0
		for k in _groups.size():
			var d: float = p.distance_to(REFUGES[k]) + 4.0 * float((_groups[k][1] as Array).size())
			if d < p.distance_to(REFUGES[best]) + 4.0 * float((_groups[best][1] as Array).size()):
				best = k
		var n: int = (_groups[best][1] as Array).size()
		_groups[best][1].append(h)
		h.hide_at(REFUGES[best] + Vector2.from_angle(float(n) * 2.4) * (0.7 + 0.28 * float(n)))
	for g: Array in _groups:
		g[2] = _beacon(Vector3(g[0].x, 0.0, g[0].y))


## Somebody's torch, held straight up.
func _beacon(at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	add_child(n)
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() {
	float rim = pow(abs(dot(NORMAL, VIEW)), 2.0);
	ALBEDO = vec3(0.62, 0.84, 1.0) * rim * pow(UV.y, 1.5) * (0.55 + 0.12 * sin(TIME * 7.0));
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	var c := CylinderMesh.new()
	c.top_radius = 0.9
	c.bottom_radius = 0.18
	c.height = 26.0
	c.radial_segments = 14
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	c.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.position.y = 13.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	var l := OmniLight3D.new()
	l.light_color = Color(0.72, 0.88, 1.0)
	l.light_energy = 3.0
	l.omni_range = 8.0
	l.position.y = 2.2
	n.add_child(l)
	return n


func _hand_over() -> void:
	film.finish(Vector3(0.0, 3.0, -4.0))
	_mood = 1.0
	world.set_mood(1.0)
	_go(Act.PEOPLE)
	crowd.hunting = true
	crowd.strikers = 1
	crowd.bite = 7.0
	_hud.visible = true


# ---------------------------------------------------------------- 2. the people
func _people_act(delta: float) -> void:
	var p: Vector3 = to_local(player.global_position)
	for g: Array in _groups:
		if not g[3] and (Vector2(p.x, p.z).distance_to(g[0]) < REACH or _t > 80.0):
			g[3] = true
			(g[2] as Node3D).queue_free()
			_shout()
			for h: Variant in g[1]:
				if is_instance_valid(h):
					h.run_out()
	_keep_up(delta, 34, true)
	_watch_people(delta, p)
	if _t > 9.0:
		_line(&"count", [&"swarm_count", &"unit07_city_count"])
	if out + lost >= total or _t > 110.0:
		_begin_mind()


func _watch_people(delta: float, p: Vector3) -> void:
	out = 0
	lost = 0
	for h: Variant in _people:
		if not is_instance_valid(h) or h.is_out():
			out += 1
			continue
		if h.is_down():
			lost += 1
			continue
		if not h.is_fleeing():
			continue
		# Anything moving fast enough goes straight through them; less so with
		# you beside them.
		var risk: float = 0.35 if p.distance_to(h.position) < 8.0 else 1.6
		for i in Crowd.MAX:
			if (crowd.state[i] == Crowd.HOLD or crowd.state[i] == Crowd.HUNT) and crowd.pos[i].distance_squared_to(h.position) < 0.9 and crowd.vel[i].length() > 4.5 and randf() < risk * delta:
				h.trample(crowd.vel[i] * 0.7)
				_sound("hit", -4.0, 0.7)
				break
	if act == Act.PEOPLE:
		_hud.queue_redraw()


## Enough of them on the ground, and never the same few roofs.
func _keep_up(delta: float, want: int, to_grid: bool) -> void:
	_down_wait -= delta
	if _down_wait > 0.0:
		return
	_down_wait = 0.16
	var here: int = crowd.count(Crowd.HUNT) + crowd.count(Crowd.WALL) + crowd.count(Crowd.HOLD) + crowd.count(Crowd.LEAP)
	var up: int = crowd.count(Crowd.PERCH)
	if up < (90 if act != Act.SHAPE else 26):
		crowd.perch(randi() % crowd.lanes.size(), randf_range(-1.3, 1.3))
	if here < want + (22 if to_grid else 0) and up > 0:
		var start_at: int = randi() % Crowd.MAX
		for k in Crowd.MAX:
			var i: int = (start_at + k) % Crowd.MAX
			if crowd.state[i] == Crowd.PERCH:
				crowd.descend(i)
				break


func _on_landed(i: int, at: Vector3) -> void:
	if crowd.tag[i] == 1:
		# Thrown, or jumped, at where you were.
		crowd.tag[i] = 0
		_sound_at_most("collapse", -10.0, randf_range(1.2, 1.5), 90)
		Fx.spawn_shock(self, to_global(at + Vector3.UP * 0.1), RED, 2.2, 0.3)
		var p: Vector3 = to_local(player.global_position)
		if p.distance_to(at) < 2.0:
			player.call(&"_apply_damage", 11.0, 0.7, 1.0, (p - at).normalized() * 9.0)
	elif act == Act.PEOPLE and i % 2 == 0:
		# Not here for you. Here for the building.
		crowd.hold(i, Vector3(randf_range(-9.0, 9.0), 0.0, -3.2), PI, randf_range(7.0, 9.0))
		crowd.tag[i] = 2


func _runners() -> void:
	for i in Crowd.MAX:
		if crowd.tag[i] == 2 and crowd.state[i] == Crowd.HOLD and crowd.pos[i].distance_squared_to(crowd.goal[i]) < 0.5:
			crowd.state[i] = Crowd.OFF


# ---------------------------------------------------------------- 3. one mind
func _begin_mind() -> void:
	_go(Act.MIND)
	for g: Array in _groups:
		if is_instance_valid(g[2]):
			(g[2] as Node3D).queue_free()
	crowd.strikers = 2
	crowd.bite = 8.0
	for i in Crowd.MAX:
		if crowd.state[i] == Crowd.HOLD:
			crowd.release(i)
	talk.say([&"unit07_city_all" if lost == 0 else &"unit07_city_some"])
	_beats = [[2.2, func() -> void:
		mind.visible = true
		mind.state = 2
		_move_mind()
		talk.say([&"unit07_city_mind"])]]
	_form_wait = 7.0


func _move_mind() -> void:
	var p: Vector3 = to_local(player.global_position)
	var best: int = -1
	var score: float = INF
	for i in Crowd.MAX:
		if crowd.state[i] == Crowd.HUNT and i != crowd.mind:
			var d: float = absf(crowd.pos[i].distance_to(p) - 15.0) + randf() * 7.0
			if d < score:
				score = d
				best = i
	var was: int = crowd.mind
	if was >= 0 and crowd.state[was] == Crowd.HUNT:
		crowd.glow[was] = 1.0
	crowd.mind = best
	_hurt_since = 0
	_guard = 0.35
	if best < 0:
		return
	_sound("swarm_jump", 0.0, randf_range(0.9, 1.1))
	Burst.spawn_pulse(self, to_global(crowd.chest(best)), RED, 1.6, 0.4)


func _mind_act(delta: float) -> void:
	_keep_up(delta, 46, false)
	if mind.state != 2:
		return
	_guard -= delta
	if crowd.mind < 0 or crowd.state[crowd.mind] == Crowd.OFF or crowd.state[crowd.mind] == Crowd.DOWN:
		_move_mind()
	if crowd.mind >= 0:
		crowd.glow[crowd.mind] = 3.4 + 0.5 * sin(_t * 13.0)
		mind.at = to_global(crowd.chest(crowd.mind))
	if mind.health <= SHAPE_AT:
		_begin_shape()
		return
	if mind.health <= 68:
		_line(&"more", [&"swarm_more"])
	if mind.health <= 56:
		_line(&"why", [&"swarm_why", &"unit07_city_side"])
	_formations(delta)


# ---- What they do together
func _formations(delta: float) -> void:
	if _form == &"":
		_form_wait -= delta
		if _form_wait <= 0.0 and not talk.busy() or _form_wait < -4.0:
			_form_n += 1
			_form = [&"wave", &"rain", &"ring"][(_form_n - 1) % 3]
			_ft = 0.0
			_form_hit = false
			_call_form()
		return
	_ft += delta
	var p: Vector3 = to_local(player.global_position)
	var alive: Array[int] = []
	for i in _members:
		if crowd.state[i] == Crowd.HOLD:
			alive.append(i)
	match _form:
		&"wave":
			if _ft > 1.9:
				for i in alive:
					crowd.goal[i] += _form_dir * delta * 12.5
					crowd.goal_speed[i] = 13.5
					var d: Vector3 = p - crowd.pos[i]
					if not _form_hit and Vector2(d.x, d.z).length() < 1.05 and d.y < 1.5:
						_form_hit = true
						player.call(&"_apply_damage", 15.0, 0.8, 1.2, _form_dir * 15.0, 4.0)
			if _ft > 4.9 or alive.is_empty():
				_end_form(alive)
		&"ring":
			if alive.size() < int(_members.size() * 0.6):
				# A hole is all it takes.
				_sound("swarm_jump", -4.0, 0.6)
				_end_form(alive)
				return
			_form_at = _form_at.move_toward(Vector3(p.x, 0.0, p.z), delta * (3.0 if _ft < 3.2 else 0.6))
			var r: float = lerpf(11.0, 2.4, smoothstep(1.3, 4.6, _ft))
			for k in _members.size():
				var i: int = _members[k]
				if crowd.state[i] != Crowd.HOLD:
					continue
				var a: float = TAU * float(k) / float(_members.size()) + _ft * 0.7
				crowd.goal[i] = _form_at + Vector3(sin(a), 0, cos(a)) * r
				crowd.goal_yaw[i] = a + PI
				crowd.goal_speed[i] = 12.0
				crowd.glow[i] = 1.0 + smoothstep(1.3, 4.6, _ft) * 1.8
			if _ft > 4.7:
				if Vector2(p.x - _form_at.x, p.z - _form_at.z).length() < 3.0 and p.y < 2.0:
					player.call(&"_apply_damage", 22.0, 0.9, 1.4, Vector3.ZERO, 7.0)
				_sound("swarm_slam", 0.0, 1.0)
				Fx.spawn_shock(self, to_global(_form_at + Vector3.UP * 0.1), RED, 4.5, 0.4)
				_end_form(alive)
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
		&"wave":
			_sound("warden_inhale", -6.0, 1.3)
			var north: bool = p.z > 14.0
			_form_dir = Vector3(0, 0, 1.0 if north else -1.0)
			var z: float = clampf(p.z - _form_dir.z * 21.0, 0.5, 40.0)
			var n: int = mini(free.size(), 24)
			var x0: float = clampf(p.x - float(n + 3) * 0.75, -20.0, 20.0 - float(n + 3) * 1.5) if n < 24 else -20.0
			var gap: int = randi_range(3, maxi(n - 3, 4))
			free.sort_custom(func(a: int, b: int) -> bool: return crowd.pos[a].x < crowd.pos[b].x)
			for k in n:
				var x: float = x0 + 1.5 * float(k + (3 if k >= gap else 0))
				var i: int = free[k]
				_members.append(i)
				crowd.hold(i, Vector3(x, 0, z), 0.0 if north else PI, 15.0)
				crowd.glow[i] = 2.0
				if k % 3 == 1:
					_beats.append([_t + 0.5, _lane.bind(Vector3(x, 0, z))])
		&"ring":
			_sound("dread_neck", 2.0, 0.6)
			_form_at = Vector3(p.x, 0, p.z)
			free.sort_custom(func(a: int, b: int) -> bool: return crowd.pos[a].distance_to(p) < crowd.pos[b].distance_to(p))
			var pick: Array = free.slice(0, 22)
			pick.sort_custom(func(a: int, b: int) -> bool: return atan2(crowd.pos[a].x - p.x, crowd.pos[a].z - p.z) < atan2(crowd.pos[b].x - p.x, crowd.pos[b].z - p.z))
			for i: int in pick:
				_members.append(i)
				crowd.hold(i, crowd.pos[i], 0.0, 12.0)
		&"rain":
			_sound("whoosh", -4.0, 0.5)
			var up: Array = range(Crowd.MAX).filter(func(i: int) -> bool: return crowd.state[i] == Crowd.PERCH and crowd.pos[i].distance_to(p) < 60.0)
			up.shuffle()
			for k in mini(up.size(), 9):
				_beats.append([_t + 0.24 * float(k), _dive.bind(int(up[k]))])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


func _lane(at: Vector3) -> void:
	var l: Node3D = Fx.spawn_lane(self, to_global(at), _form_dir, 36.0, 1.1, RED, 0.0)
	get_tree().create_timer(1.6).timeout.connect(func() -> void:
		if is_instance_valid(l):
			l.call(&"fizzle"))


func _dive(i: int) -> void:
	if crowd.state[i] != Crowd.PERCH:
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


func _end_form(alive: Array[int]) -> void:
	for i in alive:
		crowd.release(i)
	_form = &""
	_form_wait = randf_range(3.6, 5.2)


# ---------------------------------------------------------------- 4. the shape
func _begin_shape() -> void:
	_end_form(_members)
	_go(Act.SHAPING)
	crowd.hunting = false
	crowd.core_r = 0.0
	if crowd.mind >= 0:
		crowd.glow[crowd.mind] = 1.0
	crowd.mind = -1
	mind.state = 1
	# Everything in the square is already moving when you look up.
	for i in Crowd.MAX:
		if crowd.state[i] == Crowd.WALL:
			crowd.drop(i, Vector3.ZERO, false)
	film.begin(player)
	talk.cut_to([&"swarm_shape", &"unit07_city_shape"])
	film.cut(Vector3(-11.0, 1.2, 24.0), Vector3(0.0, 1.5, 6.0), 52.0, 2.6, Vector3(-9.0, 1.0, 21.0), Vector3(0.0, 5.0, 6.0))
	for k in 60:
		if crowd.living().size() < 175:
			crowd.perch(randi() % crowd.lanes.size(), randf_range(-1.3, 1.3))
	giant.rise(Vector3(0.0, 0.0, 6.0), 0.0)
	_sound("dread_dark", 2.0, 0.6)
	_beats = [
		[2.4, func() -> void:
			film.cut(Vector3(5.5, 1.0, 19.5), Vector3(0.0, 9.0, 6.0), 62.0, 3.2, Vector3(4.0, 0.9, 21.0), Vector3(0.0, 11.0, 7.0))
			_sound("warden_growl1", 3.0, 0.7)],
		[4.5, func() -> void:
			_sound("warden_roar", 2.0, 0.75)
			film.shake = 1.0],
		[5.8, func() -> void:
			film.finish(giant.core_at)
			_go(Act.SHAPE)
			mind.state = 2
			crowd.hunting = true
			crowd.strikers = 1],
	]


func _shape_act(delta: float) -> void:
	if act == Act.SHAPE:
		_keep_up(delta, 16, false)
	if not giant.active:
		_reform -= delta
		mind.at = to_global(giant.root + Vector3.UP * 2.0)
		if _reform <= 0.0:
			var p: Vector3 = to_local(player.global_position)
			var at := Vector3(clampf(-p.x * 0.4, -10, 10), 0, 6.0 if p.z > 16.0 else 26.0)
			giant.rise(at, atan2(p.x - at.x, p.z - at.z))
			_sound("warden_growl2", 3.0, 0.7)
		return
	# The square first, then straight off the roofs.
	var fast: bool = giant.up_time < 4.0
	var many: int = 3 if fast else (1 if randf() < delta * 1.7 else 0)
	for k in many:
		var best: int = -1
		var near: float = INF
		for i in Crowd.MAX:
			var st: int = crowd.state[i]
			if (st == Crowd.HUNT and crowd.count(Crowd.HUNT) > 5) or (st == Crowd.PERCH and fast):
				var d: float = crowd.pos[i].distance_to(giant.root) + randf() * 12.0
				if d < near:
					near = d
					best = i
			if best >= 0 and not fast and st == Crowd.HUNT:
				break
		if best < 0 or not giant.take(best):
			break
	crowd.core_at = giant.core_at
	crowd.core_r = 1.5 if giant.is_open() and act == Act.SHAPE else 0.0
	mind.at = to_global(giant.core_at)
	if mind.health <= SHAPE_AT / 2 and _falls == 0:
		_falls = 1
		_collapse()
	if giant.is_open():
		_line(&"hurt", [&"swarm_hurt"])


func _collapse() -> void:
	crowd.core_r = 0.0
	giant.fall(false)
	_reform = 4.5
	# The roofs fill again while you look at the square.
	for k in 96:
		_beats.append([_t + 0.4 + 3.4 * randf(), func() -> void: crowd.perch(randi() % crowd.lanes.size(), randf_range(-1.3, 1.3))])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_sound("swarm_slam", 3.0, 0.8)
	_sound("warden_pain1", 2.0, 0.7)
	_shake(1.4)


func _on_step(at: Vector3) -> void:
	_sound("warden_step", 0.0, 0.62)
	_sound_at_most("swarm_slam", -11.0, 1.3, 200)
	var p: Vector3 = to_local(player.global_position)
	_shake(clampf(1.0 - p.distance_to(at) / 40.0, 0.0, 1.0) * 0.55)
	if p.distance_to(at) < 2.0:
		player.call(&"_apply_damage", 12.0, 0.7, 1.0, (p - at).normalized() * 12.0)


func _on_slam(at: Vector3, radius: float) -> void:
	_sound("swarm_slam", 3.0, 0.9)
	Fx.spawn_shock(self, to_global(at + Vector3.UP * 0.1), RED, radius * 1.3, 0.45)
	Burst.spawn_burst(self, to_global(at + Vector3.UP * 0.6), RED, 0.9, false)
	_shake(1.2)


# ---------------------------------------------------------------- being shot
func _on_struck(i: int, at: Vector3, power: int) -> void:
	if i == -2:
		_hurt_mind(power)
		giant.stagger = maxf(giant.stagger, 0.12 * float(power))
		Burst.spawn_burst(self, to_global(at), RED, 0.5 + 0.1 * float(power), false)
		return
	var r: float = 0.0 if power <= 1 else 0.7 + 0.62 * float(power)
	if i >= 0:
		_take_out(i, at, power, 1.0)
	if r > 0.0:
		for j in Crowd.MAX:
			var st: int = crowd.state[j]
			if j != i and st != Crowd.OFF and st != Crowd.DOWN and crowd.chest(j).distance_to(at) < r:
				_take_out(j, at, 1 if j == crowd.mind else power, 0.6)


func _take_out(i: int, at: Vector3, power: int, how: float) -> void:
	if i == crowd.mind:
		_hurt_mind(power)
		if _hurt_since < JUMP_AFTER and mind.health > SHAPE_AT:
			return
		crowd.glow[i] = 1.0
		crowd.mind = -1
	giant.lose(i)
	var push: Vector3 = crowd.chest(i) - at
	if push.length() < 0.2:
		push = crowd.chest(i) - to_local(player.global_position)
	push = push.normalized() * (3.0 + 1.6 * float(power)) * how
	crowd.drop(i, push)
	if _sound_at_most("hit", -5.0, randf_range(0.75, 1.1), 55):
		Burst.spawn_pulse(self, to_global(crowd.chest(i)), Color(1.0, 0.45, 0.25), 0.5, 0.2)


func _hurt_mind(power: int) -> void:
	if _guard > 0.0 and act == Act.MIND or mind.state != 2:
		return
	mind.health = maxi(mind.health - power, SHAPE_AT if act == Act.MIND else 0)
	_hurt_since += power
	_sound_at_most("warden_pain2", -5.0, randf_range(1.1, 1.3), 700)
	if mind.health <= 0:
		_begin_end()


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
	for k in range(crowd.lanes.size() - 1, -1, -1):
		if crowd.lanes[k]["base"] == base and tier == 0 and crowd.count(Crowd.WALL) == 0:
			pass


# ---------------------------------------------------------------- 5. the end of it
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
	film.cut(Vector3(clampf(from.x, -20, 20), 1.6, clampf(from.z, 4, 40)), c + Vector3.UP * 7.0, 58.0, 5.0, Vector3.INF, c + Vector3.UP * 3.0)
	giant.set_process(false) # stops where it stands
	for i in Crowd.MAX:
		if crowd.state[i] == Crowd.HUNT:
			crowd.hold(i, crowd.pos[i], crowd.yaw[i])
	var all: Array[int] = crowd.living()
	# One is left on its knees.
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
	for i in all:
		if i == _last:
			continue
		var d: float = crowd.pos[i].distance_to(c)
		var limb: bool = crowd.state[i] == Crowd.CLING or crowd.state[i] == Crowd.LEAP
		_beats.append([1.5 + (randf() * 0.5 if limb else 0.4 + 2.4 * minf(d / far, 1.0)), _let_go.bind(i)])
	_beats.append_array([
		[1.45, func() -> void:
			_sound("dread_groan", 3.0, 0.6)],
		[1.6, func() -> void:
			giant.fall(true)
			_sound("swarm_slam", 4.0, 0.7)
			film.shake = 1.0],
		[2.2, func() -> void: _sound("swarm_slam", 0.0, 1.0)],
		[4.8, func() -> void:
			crowd.pos[_last] = spot
			crowd.hold(_last, spot, 0.0)
			crowd.glow[_last] = 0.7
			_mood_to = 0.62
			_mood_rate = 0.12
			film.cut(spot + Vector3(1.5, 1.15, 3.6), spot + Vector3.UP * 1.45, 34.0, 6.5, spot + Vector3(1.0, 1.25, 2.6))],
		[5.4, func() -> void: talk.say([&"swarm_end"])],
		[9.9, func() -> void:
			crowd.drop(_last, Vector3(0, -1.5, -0.6))
			_sound("dread_neck", 0.0, 0.6)],
		[11.2, func() -> void:
			world.set_sign("GENERATION 1", "COMPLETE")
			film.cut(Vector3(3.0, 3.2, 10.0), Vector3(0.0, 7.2, -4.0), 32.0, 5.0, Vector3(1.2, 4.2, 6.0))
			_sound("lamp_buzz", 0.0, 0.8)],
		[12.8, func() -> void:
			world.set_sign("GENERATION 2", "TRAINING")
			_sound("breaker", 2.0, 0.6)
			_send_away()],
		[13.4, func() -> void: talk.say([&"unit07_city_end"])],
		[16.6, _after],
	])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


func _let_go(i: int) -> void:
	if crowd.state[i] != Crowd.OFF:
		crowd.drop(i, Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5)))
		_sound_at_most("hit", -9.0, randf_range(0.6, 0.9), 70)


## What it learned here leaves the way it came: along the ground, north.
func _send_away() -> void:
	for k in 3:
		var x: float = 13.2 + 0.5 * float(k)
		var path := PackedVector3Array([Vector3(6.0 + x * 0.1, 0.06, -2.6 + 0.5 * k), Vector3(x, 0.06, -2.6 + 0.5 * k), Vector3(x, 0.06, -33.0), Vector3(x, 0.06, -120.0)])
		var line := Trail.build(path, 0.5, 0.0, float(k) * 0.31)
		add_child(line)
		create_tween().tween_method(func(f: float) -> void: Trail.light(line, f), 0.0, 130.0, 5.0)


func _after() -> void:
	film.finish(Vector3(0.0, 3.0, 44.0) if player.global_position.z < 34.0 else Vector3(0.0, 3.0, -4.0))
	_go(Act.AFTER)
	_mood_to = 0.18
	_mood_rate = 0.06
	world.set_power(true)
	world.notify_squad_defeated()
	# A few of them come back to look at you.
	for k in 3:
		var h: Node3D = HumanScript.new()
		add_child(h)
		var x: float = -1.6 + 1.6 * float(k)
		h.build([1, 4, 5][k], PackedVector2Array([Vector2(x, 48.0), Vector2(x * 1.3, 38.5), Vector2(x * 1.3 + 0.4, 37.6), Vector2(x * 1.3 - 0.4, 37.4)]), 1.2, 0)
	_beats = [[6.5, func() -> void: talk.say([&"city_thanks", &"unit07_city_same"])]]


# ---------------------------------------------------------------- every frame
func _process(delta: float) -> void:
	if act == Act.WAIT or not is_instance_valid(player):
		return
	_t += delta
	if film.on and film.skipped:
		_skip()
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
	_runners()
	if not _dying:
		match act:
			Act.PEOPLE: _people_act(delta)
			Act.MIND: _mind_act(delta)
			Act.SHAPING, Act.SHAPE: _shape_act(delta)
		if act > Act.OPEN and act < Act.END and player.get(&"_dead") == true:
			_fallen()
	_draw_links()
	_hud_a = move_toward(_hud_a, 1.0 if act == Act.PEOPLE else 0.0, delta * 1.5)
	_hud.modulate.a = _hud_a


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
	var on: bool = act == Act.MIND and i >= 0 and crowd.state[i] == Crowd.HUNT
	_mind_light.light_energy = move_toward(_mind_light.light_energy, 6.0 if on else 0.0, 0.4)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if not on or cam == null:
		return
	var a: Vector3 = crowd.chest(i)
	_mind_light.position = a + Vector3.UP * 0.8
	var eye: Vector3 = to_local(cam.global_position)
	_link_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 0
	for j in Crowd.MAX:
		if j == i or (crowd.state[j] != Crowd.HUNT and crowd.state[j] != Crowd.HOLD):
			continue
		var b: Vector3 = crowd.chest(j)
		if a.distance_to(b) > 13.0 or n > 9 or eye.distance_to(b) < 6.0 or eye.distance_to(a) < 4.0:
			continue
		n += 1
		var side: Vector3 = (b - a).cross(eye - a).normalized() * 0.012
		# A pulse on its way out to each of them.
		var f: float = fmod(_t * 1.6 + float(j) * 0.37, 1.0)
		for s: Array in [[0.0, 1.0, 1.0, 0.16], [f, minf(f + 0.1, 1.0), 1.8, 0.8]]:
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
		if act == Act.MIND or act == Act.SHAPE:
			mind.health = mini(mind.health + 5, SHAPE_AT if act == Act.SHAPE else Mind.HITS_TO_KILL)
		for i in Crowd.MAX:
			if crowd.state[i] == Crowd.HUNT and crowd.pos[i].distance_to(SAFE) < 14.0:
				crowd.pos[i] = Vector3(randf_range(-18, 18), 0, randf_range(1, 12)))
	tw.tween_interval(0.25)
	tw.tween_property(_fade, ^"color:a", 0.0, 0.6)
	tw.tween_interval(2.0)
	tw.tween_callback(func() -> void:
		_dying = false
		crowd.hunting = act < Act.END)


# ---------------------------------------------------------------- bits
func _build_screen() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.modulate.a = 0.0
	_hud.draw.connect(_draw_hud)
	layer.add_child(_hud)
	var top := CanvasLayer.new()
	top.layer = 125
	add_child(top)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top.add_child(_fade)


func _draw_hud() -> void:
	if total <= 0:
		return
	var font: Font = ThinBar.lettering()
	var w: float = 300.0
	var at := Vector2((_hud.size.x - w) * 0.5, 74.0)
	var words: String = "PEOPLE OUT  %d / %d" % [out, total]
	if lost > 0:
		words += "    LOST  %d" % lost
	_hud.draw_string_outline(font, Vector2(0, at.y - 14.0), words, HORIZONTAL_ALIGNMENT_CENTER, _hud.size.x, 15, 6, Color(0, 0, 0, 0.6))
	_hud.draw_string(font, Vector2(0, at.y - 14.0), words, HORIZONTAL_ALIGNMENT_CENTER, _hud.size.x, 15, Color(0.90, 0.95, 1.0))
	ThinBar.draw(_hud, Rect2(at, Vector2(w, 3.0)), float(out) / float(total), 0.0, Color(0.62, 0.84, 1.0), 0.0, true)


func _shake(k: float) -> void:
	if k > 0.02:
		player.call(&"add_camera_shake_trauma", k)
		film.shake = maxf(film.shake, k)


func _shout() -> void:
	for k in 3:
		get_tree().create_timer(0.5 * float(k) + randf() * 0.3).timeout.connect(_sound.bind("city_shout%d" % (randi() % 5 + 1), -7.0, randf_range(0.94, 1.06)))


func _sound(n: String, db: float, pitch: float) -> void:
	var s := AudioStreamPlayer.new()
	s.stream = load("res://audio/sfx/%s.wav" % n)
	s.volume_db = db
	s.pitch_scale = pitch
	s.bus = &"SFX" if n == "hit" or n.begins_with("city_") else &"Dread"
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
