extends Node3D
## What kept them here. It is made of everything he is, so it goes where his
## shot is not; it does not walk, it is on a wall and then on another. He sees a
## bend in the dark. Anybody on the link sees *it*, and then so does he.

signal hurt(power: int)
signal moved()

const Bite = preload("res://effects_shared/bite.gd")
const Gen = preload("res://origin/gen_body.gd")
const Rival = preload("res://origin/rival.gd")
const Ward = preload("res://effects_shared/ward.gd")
const Difficulty = preload("res://player/difficulty.gd")
const Burst = preload("res://city/city_combat_fx.gd")
const GOLD := Color(1.0, 0.56, 0.17)
const SIZE: float = 1.3
## [where, which way is off the wall]
const PERCH: Array = [
	[Vector3(4.6, 6.6, 1.0), Vector3.DOWN], [Vector3(8.75, 4.2, -3.5), Vector3.LEFT], [Vector3(1.75, 4.3, -4.0), Vector3.RIGHT],
	[Vector3(-4.1, 4.35, -2.0), Vector3.UP], [Vector3(5.6, 6.5, -7.5), Vector3.DOWN], [Vector3(8.75, 3.9, 5.0), Vector3.LEFT],
	[Vector3(-0.6, 6.7, -6.0), Vector3.DOWN], [Vector3(-4.1, 4.35, -9.0), Vector3.UP], [Vector3(1.75, 4.6, -10.0), Vector3.RIGHT],
	# Wherever he goes, there is something over him for it to be on: the near end,
	[Vector3(4.8, 6.6, 11.0), Vector3.DOWN], [Vector3(-3.6, 6.6, 8.0), Vector3.DOWN], [Vector3(0.85, 4.3, 2.0), Vector3.LEFT],
	# the far end, down to the door,
	[Vector3(5.2, 6.6, -14.0), Vector3.DOWN], [Vector3(0.85, 4.4, -16.0), Vector3.LEFT], [Vector3(8.75, 5.5, -18.0), Vector3.LEFT], [Vector3(-4.1, 4.35, -17.0), Vector3.UP],
	[Vector3(4.4, 6.6, -22.0), Vector3.DOWN], [Vector3(1.75, 4.5, -22.0), Vector3.RIGHT], [Vector3(-0.6, 6.7, -25.0), Vector3.DOWN], [Vector3(8.75, 5.5, -28.0), Vector3.LEFT],
	[Vector3(-4.1, 4.35, -27.0), Vector3.UP], [Vector3(5.0, 6.6, -32.0), Vector3.DOWN], [Vector3(0.85, 4.4, -28.0), Vector3.LEFT],
	# round the back of the train,
	[Vector3(-8.35, 4.9, 0.5), Vector3.RIGHT], [Vector3(-8.35, 4.9, -8.0), Vector3.RIGHT], [Vector3(-8.35, 4.9, -17.0), Vector3.RIGHT], [Vector3(-8.35, 4.9, -26.0), Vector3.RIGHT],
	# and back up the tunnel he came down.
	[Vector3(-5.0, 4.4, 17.0), Vector3.DOWN], [Vector3(-5.0, 4.4, 24.0), Vector3.DOWN], [Vector3(-5.0, 4.4, 32.0), Vector3.DOWN], [Vector3(-5.0, 4.4, 40.0), Vector3.DOWN],
	[Vector3(-5.0, 4.4, 48.0), Vector3.DOWN], [Vector3(-5.0, 4.4, 57.0), Vector3.DOWN], [Vector3(-5.0, 4.4, 66.0), Vector3.DOWN], [Vector3(-5.0, 4.4, 75.0), Vector3.DOWN],
	[Vector3(-5.0, 4.4, 84.0), Vector3.DOWN], [Vector3(-5.0, 4.4, 93.0), Vector3.DOWN], [Vector3(-5.0, 4.4, 102.0), Vector3.DOWN], [Vector3(-5.0, 4.4, 110.0), Vector3.DOWN]]

## Bent light, with the edges of a body in it.
const CLOAK: String = """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float stir = 0.0;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	vec2 off = NORMAL.xy * vec2(-0.045, 0.045) * (0.6 + 0.8 * stir);
	vec3 c = textureLod(screen, clamp(SCREEN_UV + off, 0.001, 0.999), 0.0).rgb;
	c.r = mix(c.r, textureLod(screen, clamp(SCREEN_UV + off * 1.5, 0.001, 0.999), 0.0).r, 0.7);
	ALBEDO = c * (0.88 + 0.25 * rim) + vec3(0.10, 0.17, 0.20) * rim * (0.10 + 0.9 * stir);
}
"""
## How they see it: through anything.
const SEEN: String = """
shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float k = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.7);
	float band = smoothstep(0.75, 1.0, sin(wp.y * 26.0 - TIME * 9.0));
	ALBEDO = vec3(1.0, 0.50, 0.13) * (rim * 1.7 + 0.10 + band * 0.22) * k;
}
"""

var body: Gen
var boss: Rival
var player: Node3D
var hunting: bool = false
var alone: bool = true ## nobody has told him where it is
var marked: float = 0.0 ## how plainly he sees it
var lit: bool = false ## somebody has a lamp on it
var at := Vector3.ZERO ## the middle of it
var perch: int = 0
var _busy: String = ""
var _t: float = 0.0
var _wait: float = 1.2
var _again: bool = false
var _twice: bool = false
var _from: Transform3D
var _to: Transform3D
var _mid := Vector3.ZERO
var _secs: float = 0.4
var _goal := Vector3.ZERO
var _hit: bool = false
var _blocked: int = 0 ## times running it has had something in the way
var _hold: float = 0.0 ## how much it has taken on this wall
var ward: Ward
var _stung: bool = false ## shot off that wall: it comes back for you from the next one
var _cloak: ShaderMaterial
var _seen: ShaderMaterial
var _real: Array[Material] = []
var _bare: float = 0.0
var _eyes: OmniLight3D
var _bullets: Array = []
var _flick: float = 0.0
var stare: float = 0.0 ## its face, all the way round over its own back, on whoever is looking
var _chip: float = 0.0 ## what is left over of a hit
var _jolt := Vector3.ZERO ## knocked, and coming back
var _flail: float = 0.0
var _last := Vector3.ZERO ## where anybody last saw it: he keeps looking there


func setup(p_player: Node3D) -> void:
	add_to_group(&"aimed_at")
	player = p_player
	boss = Rival.new()
	boss.name = "CityBoss"
	boss.title = "THE KEEPER   VERSION 206"
	boss.health = 45
	boss.max_health = 45
	add_child(boss)
	body = Gen.new()
	add_child(body)
	# His own shape. That is the point of it.
	body.build({"plate": Color(0.46, 0.46, 0.47), "joint": Color(0.10, 0.10, 0.11), "glow": Color(1.0, 0.09, 0.04), "size": SIZE, "eye": 9.0, "seam_energy": 2.0})
	body.play(&"jump_3_midair", 0.0, 0.6)
	_cloak = _mat(CLOAK)
	_seen = _mat(SEEN)
	_seen.render_priority = 5
	for i in 3:
		_real.append(body.mesh.get_surface_override_material(i))
	_eyes = OmniLight3D.new()
	_eyes.light_color = Color(1.0, 0.10, 0.05)
	_eyes.omni_range = 5.0
	_eyes.light_energy = 0.0
	add_child(_eyes)
	ward = Ward.new()
	add_child(ward)
	ward.setup(1.35)
	ward.spent.connect(func() -> void: _wait = minf(_wait, 0.1))
	ward.broke.connect(func() -> void:
		if _busy == "":
			_wait = maxf(_wait, 1.8)) # it hangs on, and that is all it can do
	bare(false)
	visible = false
	get_tree().node_added.connect(func(n: Node) -> void:
		if hunting and n is CharacterBody3D and &"charge_hits" in n and n.get(&"player_owned") == true:
			_bullets.append([n, Vector3.INF]))


func _mat(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m


## Its own skin, or the dark's.
func bare(on: bool) -> void:
	lit = on
	for i in 2:
		body.mesh.set_surface_override_material(i, _real[i] if on else _cloak)
	body.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Flat to the wall, head towards you.
func _on_wall(p: Vector3, n: Vector3) -> Transform3D:
	var to: Vector3 = to_local(player.global_position) + Vector3.UP - p
	var up: Vector3 = to - n * to.dot(n)
	if up.length() < 0.2:
		up = Vector3.BACK if absf(n.z) < 0.9 else Vector3.UP
	return _pose(p + n * 0.30, up.normalized(), -n)


## `mid`: where its chest goes. `head`: which way the top of it points.
func _pose(mid: Vector3, head: Vector3, face: Vector3) -> Transform3D:
	var z: Vector3 = (face - head * face.dot(head)).normalized()
	var b := Basis(head.cross(z).normalized(), head, z)
	return Transform3D(b, mid - head * 1.0 * SIZE)


func _put(x: Transform3D) -> void:
	body.transform = Transform3D(x.basis.scaled_local(Vector3.ONE * SIZE), x.origin)
	at = x.origin + x.basis.y * 1.0 * SIZE
	_eyes.position = at + x.basis.y * 0.7 + (x.basis.z * 0.3 if not lit else x.basis.z * -1.5)


## All of it back, and nothing it was in the middle of.
func fresh() -> void:
	bare(false)
	boss.health = boss.max_health
	marked = 0.0
	_busy = ""
	_hold = 0.0
	ward.clear()
	_chip = 0.0
	_again = false
	_twice = false
	_hit = false
	_flail = 0.0
	_bullets.clear()
	_last = Vector3.ZERO


func place(k: int) -> void:
	perch = k
	_from = _on_wall(PERCH[k][0], PERCH[k][1])
	_to = _from
	_put(_from)
	_crawl(0.0)


## Arms wide, knees out, head up off the wall and looking at you.
func _crawl(k: float) -> void:
	var s: float = sin(Time.get_ticks_msec() * 0.0021) * 0.06
	body.bend.turn = {&"neck": Vector3(-0.75 * (1.0 - k) + s - 1.05 * stare, s, 0), &"spine1": Vector3(-0.40 * stare, 0, 0), &"upper_arm.L": Vector3(-1.1 * (1.0 - k), 0, 0.75), &"upper_arm.R": Vector3(-1.5 * (1.0 - k), 0, -0.65),
		&"thigh.L": Vector3(-0.8 * (1.0 - k), 0, 0.6), &"thigh.R": Vector3(-0.4 * (1.0 - k), 0, -0.7)}


## Somewhere else. Not where you are looking, if it can help it.
func leap(to: int = -1, secs: float = 0.42) -> void:
	if to < 0:
		var me: Vector3 = to_local(player.global_position)
		var best: float = -1e9
		for k in PERCH.size():
			if k == perch:
				continue
			var d: float = (PERCH[k][0] as Vector3).distance_to(me)
			var s: float = randf() * 7.0 - absf(d - 9.0) + minf((PERCH[k][0] as Vector3).distance_to(at), 7.0) * 0.6
			if d > 19.0:
				continue
			s -= 6.0 * maxf(0.0, 1.0 - _behind(PERCH[k][0]) / 4.0)
			if not _open((PERCH[k][0] as Vector3) + (PERCH[k][1] as Vector3) * 0.4):
				s -= 14.0
			if s > best:
				best = s
				to = k
		if to < 0: # he is a long way off: the nearest there is
			for k in PERCH.size():
				if k != perch and (to < 0 or (PERCH[k][0] as Vector3).distance_to(me) < (PERCH[to][0] as Vector3).distance_to(me)):
					to = k
	perch = to
	_hold = 0.0
	_begin("leap", secs)
	_to = _on_wall(PERCH[to][0], PERCH[to][1])
	_mid = (at + (PERCH[to][0] as Vector3)) * 0.5 + Vector3(0, 0.8, 0)
	_flick = 1.0
	moved.emit()
	_sound(["dread_click", "warden_claw1", "warden_claw2"].pick_random(), -5.0, randf_range(1.0, 1.35))


## How much room there is at his back when he looks up at it from where he is.
func _behind(p: Vector3) -> float:
	var me: Vector3 = to_local(player.global_position) + Vector3.UP * 1.5
	var back: Vector3 = ((me - p) * Vector3(1, 0, 1)).normalized() * 4.0
	var q := PhysicsRayQueryParameters3D.create(to_global(me), to_global(me + back), 1, [(player as CollisionObject3D).get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	return 4.0 if hit.is_empty() else player.global_position.distance_to(hit.position)


## Nothing solid between there and him.
func _open(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(to_global(p), player.global_position + Vector3.UP * 1.1, 1, [(player as CollisionObject3D).get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## How long it gathers itself. The hard one does not always keep the same time.
func _tell() -> float:
	return Difficulty.pick(1.05, 0.80, 0.62 if randf() < 0.6 else 1.05)


## What it lands on knows about it.
func _thump(hard: float) -> void:
	Burst.spawn_sparks(self, to_global(at), Color(0.75, 0.62, 0.45), int(18.0 * hard), 6.0 + 5.0 * hard)
	if to_local(player.global_position).distance_to(at) < 9.0:
		player.call(&"add_camera_shake_trauma", 0.38 * hard)


func _begin(what: String, secs: float) -> void:
	_busy = what
	_t = 0.0
	_secs = secs
	_from = body.transform.orthonormalized()


func _process(delta: float) -> void:
	if not visible:
		return
	_flick = move_toward(_flick, 0.0, delta * 1.6)
	if stare > 0.0:
		if hunting:
			stare = move_toward(stare, 0.0, delta * 2.0)
		else:
			_crawl(0.0)
	_cloak.set_shader_parameter(&"stir", maxf(minf(_flick, 1.0), 0.24))
	_seen.set_shader_parameter(&"k", marked * (1.0 + 1.6 * _bare))
	_bare = move_toward(_bare, 0.0, delta * 6.0)
	body.mesh.material_overlay = _seen if marked > 0.02 or _bare > 0.0 else null
	var hot: float = 1.0 if _busy in ["wind", "lunge"] else 0.0
	_eyes.light_color = Color(1.0, 0.10, 0.05) if hot > 0.0 or not lit else Color(1.0, 0.95, 0.86)
	_eyes.light_energy = move_toward(_eyes.light_energy, 5.0 if hot > 0.0 else 4.0 if lit else 3.0 * stare, delta * 20.0)
	body.eye.emission_energy_multiplier = move_toward(body.eye.emission_energy_multiplier, 16.0 if hot > 0.0 else 9.0 if lit else maxf(1.2, 20.0 * stare), delta * 40.0)
	if marked > 0.4 or lit or alone or _last == Vector3.ZERO or _busy == "wind" or _busy == "lunge":
		_last = _last.lerp(at, 1.0 - exp(-delta * 10.0)) if _last != Vector3.ZERO else at
	boss.at = to_global(_last)
	if boss.health > 0 and hunting:
		boss.state = 2
		boss.through = not alone # somebody else's eyes: no wall is in the way of those
	if _busy != "":
		_step(delta)
	elif hunting:
		if not alone and (player.get(&"reload") as RefCounted).call(&"seen_by", self):
			_wait = minf(_wait, 0.15) # both his hands are busy
		_put(_put_still(delta))
		_crawl(0.0)
		_wait -= delta
		if _wait <= 0.0:
			if to_local(player.global_position).distance_to(at) < 15.0 and player.get(&"_dead") != true and (_open(at) or _blocked > 1):
				_blocked = 0
				_begin("wind", 0.70 if alone else _tell())
				_sound("warden_inhale", -1.0, 1.35)
			else:
				_blocked += 1
				leap()
				_wait = 0.5
	# Knocked off its hold for a moment, all of it.
	_jolt = _jolt.lerp(Vector3.ZERO, 1.0 - exp(-9.0 * delta))
	_flail = move_toward(_flail, 0.0, delta * 3.2)
	if _flail > 0.0 and boss.health > 0:
		body.position += _jolt
		for b: StringName in [&"upper_arm.L", &"upper_arm.R", &"thigh.L", &"thigh.R"]:
			body.bend.turn[b] = (body.bend.turn.get(b, Vector3.ZERO) as Vector3) + Vector3(1.1, 0, 0.7 if String(b).ends_with("L") else -0.7) * _flail
		body.bend.turn[&"neck"] = (body.bend.turn.get(&"neck", Vector3.ZERO) as Vector3) + Vector3(0.9, 0.4, 0) * _flail
	ward.tick(delta, to_global(at))
	if hunting:
		_shots()


func _put_still(delta: float) -> Transform3D:
	var want: Transform3D = _on_wall(PERCH[perch][0], PERCH[perch][1])
	return body.transform.orthonormalized().interpolate_with(want, 1.0 - exp(-4.0 * delta))


func _step(delta: float) -> void:
	_t += delta
	var f: float = clampf(_t / _secs, 0.0, 1.0)
	match _busy:
		"leap":
			var x: Transform3D = _from.interpolate_with(_to, smoothstep(0.0, 1.0, f))
			x.origin += Vector3.UP * sin(PI * f) * 0.7
			_put(x)
			_crawl(sin(PI * f))
			if f >= 1.0:
				_busy = ""
				_wait = maxf(_wait, randf_range(1.3, 2.2) * Difficulty.rest())
				if _stung and not alone:
					_wait = Difficulty.pick(1.0, 0.45, 0.45) # holding the triggers does not hold it off
				_stung = false
				if _again:
					_again = false
					_wait = 0.15 # straight off that wall as well
				_sound("warden_step", -4.0, randf_range(1.2, 1.4))
				_thump(0.5)
		"wind":
			_put(_put_still(delta))
			# It lets go of the wall with its back and hangs out over you by its hands and feet. Then in flat, and it comes.
			var out: float = smoothstep(0.0, 0.55, f) - smoothstep(0.80, 0.98, f)
			_crawl(-0.75 * out - 0.25 * f)
			body.position += (PERCH[perch][1] as Vector3) * 0.62 * out + Vector3(randf(), randf(), randf()) * 0.02 * f
			if f >= 1.0:
				# It goes where he is about to be, if he keeps on as he is. A step, or a turn, and he is not there.
				var v: Vector3 = player.get(&"velocity")
				_goal = to_local(player.global_position) + Vector3.UP * 0.9
				var secs: float = clampf(at.distance_to(_goal) / 24.0, 0.28, 0.55)
				_goal += Vector3(v.x, 0, v.z).limit_length(8.0) * secs * float(Difficulty.pick(0.5, 0.8, 0.95))
				_hit = false
				_begin("lunge", secs)
				_was = at
				var way: Vector3 = (_goal - at).normalized()
				_to = _pose(_goal, way, Vector3.DOWN if absf(way.y) < 0.9 else Vector3.BACK)
				_flick = 1.0
				_sound("warden_shriek2", -2.0, 1.2)
		"lunge":
			_put(_from.interpolate_with(_to, f * f))
			_crawl(1.0)
			_touch()
			if f >= 1.0:
				_sound("swarm_slam", 0.0, 1.0)
				_thump(1.0)
				# All that weight, and it has to stop. On the floor, where he can get at it.
				_begin("rest", 0.6 if alone else Difficulty.pick(1.8, 1.25, 1.0))
				_to = _skid()
		"rest":
			# Along the floor on its front, and there it lies until it has its hands under it.
			var k: float = 1.0 - pow(1.0 - clampf(_t / 0.38, 0.0, 1.0), 3.0)
			_put(_from.interpolate_with(_to, k))
			_crawl(lerpf(1.0, 0.55, k) - 0.55 * smoothstep(_secs - 0.35, _secs, _t))
			if _t < 0.12:
				_touch()
			if not alone and not lit:
				marked = maxf(marked, 0.85)
			if f >= 1.0:
				_wait = randf_range(0.8, 1.6) * Difficulty.rest()
				# Two of them, now and then, and never three.
				_twice = Difficulty.hard and not alone and not _twice and randf() < 0.55
				_again = _twice
				leap()


var _was := Vector3.ZERO ## the middle of it, last time it was looked at

## Only what is really there hits him: from its hips to over its head, against him from his shins to his face.
func _touch() -> void:
	var from: Vector3 = _was
	_was = at
	if _hit:
		return
	var up: Vector3 = body.transform.basis.y.normalized()
	var him: Vector3 = to_local(player.global_position)
	for k in 4:
		var c: Vector3 = from.lerp(at, float(k + 1) / 4.0)
		var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(c - up * 0.6, c + up * 1.05, him + Vector3.UP * 0.3, him + Vector3.UP * 1.5)
		if near[0].distance_to(near[1]) < 0.78:
			_hit = true
			player.call(&"_apply_damage", 27.0, 0.6, 0.8, ((him - from) * Vector3(1, 0, 1)).normalized() * 9.0)
			_sound("hit", 0.0, 0.7)
			return


## Where it comes to a stop: flat, on whatever is under it, a little further on.
func _skid() -> Transform3D:
	var way: Vector3 = _from.basis.y * Vector3(1, 0, 1)
	if way.length() < 0.15:
		way = (to_local(player.global_position) - at) * Vector3(1, 0, 1)
	way = way.normalized() if way.length() > 0.05 else Vector3.BACK
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var not_him: Array[RID] = [(player as CollisionObject3D).get_rid()]
	var long: float = 1.3
	var wall: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(to_global(at), to_global(at + way * (long + 1.5)), 1, not_him))
	if not wall.is_empty():
		long = clampf(at.distance_to(to_local(wall.position)) - 1.5, -0.8, long)
	var to: Vector3 = at + way * long
	var under: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(to_global(to + Vector3.UP * 0.3), to_global(to + Vector3.DOWN * 7.0), 1, not_him))
	if not under.is_empty():
		to.y = to_local(under.position).y + 0.36
	return _pose(to, way, Vector3.DOWN)


## Where a line of sight meets it, if there is anything to see.
func aim_at(from: Vector3, to: Vector3) -> Vector3:
	if not hunting or marked < 0.4 and not lit:
		return Vector3.INF
	var c: Vector3 = Geometry3D.get_closest_point_to_segment(to_global(at), from, to)
	return c if c.distance_to(to_global(at)) < 0.95 else Vector3.INF


## His shots. Alone, it is gone before they get there.
func _shots() -> void:
	for k in range(_bullets.size() - 1, -1, -1):
		var b: Node3D = _bullets[k][0] if is_instance_valid(_bullets[k][0]) else null
		if b == null or not b.is_inside_tree() or b.name == &"BulletCache" or b.get(&"hit") == true:
			_bullets.remove_at(k)
			continue
		var now: Vector3 = to_local(b.global_position)
		var was: Vector3 = _bullets[k][1] if _bullets[k][1] != Vector3.INF else now
		_bullets[k][1] = now
		var near: float = Geometry3D.get_closest_point_to_segment(at, was, now).distance_to(at)
		if marked < 0.4 and not lit:
			# Ahead of itself: it moves for the shot, not for the bullet.
			var ahead: float = Geometry3D.get_closest_point_to_segment(at, now, now + (now - was).normalized() * 7.0).distance_to(at)
			if ahead < 1.8 and _busy not in ["leap", "lunge"]:
				_bullets.clear()
				# Nothing there: a cold ring in the air, and no mark on it.
				Burst.spawn_pulse(self, to_global(at), Color(0.03, 0.09, 0.13), 1.1, 0.35)
				leap(-1, 0.30)
				_sound("dread_neck", -6.0, 1.5)
				return
			continue
		if near > 0.95:
			continue
		_bullets.remove_at(k)
		b.set(&"hit", true)
		b.call(&"explode")
		# On the floor after it has missed you, red. On the wall it hardly feels it.
		var much: float = 0.0 if ward.on() else 1.0 if _busy == "rest" or ward.open > 0.0 else 0.25
		Bite.say(much)
		_glow(Bite.color(much))
		player.call(&"on_bullet_hit", null, b.global_position, false)
		var power: int = maxi(b.get(&"charge_hits"), 1)
		_bare = 1.0
		# On the wall it takes it in its stride. On the floor, after it has come at you, it does not.
		var worth: float = ward.take(b.call(&"worth"), power, to_global(at)) * ((1.1 if power <= 1 else 1.7) if _busy == "rest" else 0.5)
		_hold += worth
		_chip += worth * Difficulty.bite()
		boss.health = maxi(boss.health - int(_chip), 0)
		_chip -= floorf(_chip)
		_flail = 1.0
		_jolt = (now - was).normalized() * (0.30 + 0.10 * float(mini(power, 4)))
		var hot: Vector3 = to_global(at - (now - was).normalized() * 0.4)
		Burst.spawn_pulse(self, hot, Bite.color(much), 0.8, 0.2)
		Burst.spawn_sparks(self, hot, Bite.color(much), 16 + 4 * mini(power, 4), 13.0)
		_sound("warden_pain%d" % (1 + randi() % 2), -5.0, randf_range(1.15, 1.4))
		hurt.emit(power)
		if boss.health <= 0:
			return
		if _hold >= 3.0 and _busy not in ["lunge", "wind", "rest"] and not ward.on() and ward.open <= 0.0:
			_stung = power <= 1
			leap()
			return


func _glow(c: Color) -> void:
	var mats: Array = [body.plate, body.joint]
	for m: ShaderMaterial in mats:
		m.set_shader_parameter(&"hit_color", Vector3(c.r, c.g, c.b))
	create_tween().tween_method(func(f: float) -> void:
		for m: ShaderMaterial in mats:
			m.set_shader_parameter(&"hit_flash", 0.8 * f * f), 1.0, 0.0, 0.30)


## Off the ceiling, on its back, in the open. All of it can be seen now.
func fall(to: Vector3) -> void:
	hunting = false
	boss.state = 3
	marked = 0.0
	bare(true)
	_bullets.clear()
	_busy = ""
	var from: Transform3D = body.transform.orthonormalized()
	var end := _pose(to + Vector3.UP * 0.26, Vector3(0.25, 0, 1.0).normalized(), Vector3.UP)
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		var x: Transform3D = from.interpolate_with(end, minf(f * 1.3, 1.0))
		x.origin.y = lerpf(from.origin.y, end.origin.y, f * f)
		_put(x)
		_crawl(f), 0.0, 1.0, 0.75)
	body.bend.limbs = Gen.sprawl(3.0)
	tw.parallel().tween_property(body.bend, ^"limp", 1.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		_sound("swarm_slam", 2.0, 1.0)
		_sound("collapse", -6.0, 1.3)
		body.play(&"Idle", 0.4, 0.25)
		body.bend.turn = {&"neck": Vector3(0.12, 0.35, 0)}
		body.bend.floor_y = to_global(to).y
		body.bend.floor_of = body)


func go_dark() -> void:
	var tw := create_tween().set_parallel()
	set_process(false)
	tw.tween_property(body.eye, ^"emission_energy_multiplier", 0.0, 1.1)
	tw.tween_property(_eyes, ^"light_energy", 0.0, 1.0)
	for m: Material in _real.slice(0, 2):
		tw.tween_property(m, ^"shader_parameter/seam_energy", 0.0, 0.9)


func _sound(n: String, db: float, pitch: float) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = load("res://audio/sfx/%s.wav" % n)
	a.volume_db = db + 6.0
	a.unit_size = 9.0
	a.pitch_scale = pitch
	a.bus = &"Weight" if n in ["swarm_slam", "collapse", "hit", "warden_step"] else &"SFX"
	add_child(a)
	a.position = at
	a.finished.connect(a.queue_free)
	a.play()
