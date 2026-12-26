extends Node3D
## Half dead, it takes hold of the building. It drops beside a pillar, stands all
## the way up, gets both hands round it and tears the top half out of the roof,
## with the piece of ceiling and the lamps still on the end of it. Then it brings
## that down on you. Twice with the lights on. The third time every light in the
## hall goes out except the one on the end of the pillar, and all there is to
## watch is that light, very high up, and then not.
## A lane on the floor always says where. The rack walls stop it.
## The last blow breaks the pillar, and its balance: it is down, and it is yours.

const Vaults = preload("res://datacenter/vaults.gd")
const CityFx = preload("res://city/city_swarm_fx.gd")
const Difficulty = preload("res://player/difficulty.gd")

enum Ph { NONE, LEAP, GRIP, TEAR, HOLD, DROP, LAND, RAISE, DOWN }

const GRIP_Y: float = 23.5 ## how high up the pillar it takes hold
const LONG: float = 18.0 ## from its hands to the lump of roof
const BACK: float = 101.0 ## degrees: straight up, and a little over its shoulder
const HOLDS: Array[float] = [0.95, 0.70, 1.70]
const COMMIT: float = 0.52 ## from here the lane does not move
const DROP_TIME: float = 0.36
const WIDE: float = 3.5 ## half the lane
const HURT: float = 44.0
const DOWN_TIME: float = 3.0
## How long it is held up before each blow. The hard one waits when you have already moved, and then does not.
const HARD_HOLDS: Array[float] = [0.80, 1.55, 0.62, 1.60]
const RED := Color(1.0, 0.13, 0.05)

var b: Node3D ## the Warden
var on: bool = false
var ph: Ph = Ph.NONE
var grip: float = 0.0 ## how much of the arms is this
var swing: float = 0.0 ## -1 leaning back under it, 1 bent over after it
var blows: int = 0
var done: int = 0 ## how many times all of this has happened
var hits: int = 0

var _t: float = 0.0
var _at := Vector3.ZERO ## the pillar
var _obs: Node3D
var _aim: float = 0.0
var _deg: float = 90.0
var _from: float = 90.0
var _stop: float = -14.0
var _on_wall: bool = false
var _hands := Vector3.ZERO
var _torn: bool = false
var _lane: Node3D
var _lamps: StandardMaterial3D
var _body: Node3D
var _hole: Node3D
var _holes: Array[Node3D] = []
var _cd: float = 0.0
var _light: OmniLight3D
var _light_home: Node3D
var _light_at := Vector3.ZERO


func _last_blow() -> int:
	return 3 if Difficulty.hard else 2


func _down_for() -> float:
	return Difficulty.pick(4.5, DOWN_TIME, DOWN_TIME)


func want(delta: float) -> bool:
	_cd -= delta
	if on or _cd > 0.0:
		return on
	_cd = 0.4
	var spot: Array = _choose()
	if spot.is_empty():
		return false
	_begin(spot[0], spot[1])
	return true


## A pillar still standing, with you in the open on the other side of it.
func _choose() -> Array:
	var hall: Node = b.get_parent()
	if not hall.has_method(&"get_destructible_obstacles") or not is_instance_valid(b.player):
		return []
	var you: Vector3 = b.player.global_position * Vector3(1, 0, 1)
	var best: Array = []
	var least: float = INF
	for o: Node3D in hall.call(&"get_destructible_obstacles"):
		if o.get(&"kind") != &"pillar":
			continue
		var p: Vector3 = o.global_position * Vector3(1, 0, 1)
		var gap: float = p.distance_to(you)
		if gap < 6.0 or gap > 34.0:
			continue
		var stand: Vector3 = p + ((p - you) * Vector3(0.35, 0, 1)).normalized() * 6.5
		stand.x = clampf(stand.x, -5.0, 5.0)
		stand.z = clampf(stand.z, -62.0, 62.0)
		if stand.distance_to(p) < 3.0 or stand.distance_to(you) < 12.0 or Vaults.blocked(stand + Vector3.UP * 3.0, you + Vector3.UP * 1.5):
			continue
		var score: float = absf(stand.distance_to(you) - 20.0) + 0.3 * stand.distance_to(b.global_position)
		if score < least:
			least = score
			best = [o, stand]
	return best


func _begin(o: Node3D, stand: Vector3) -> void:
	on = true
	blows = 0
	_torn = false
	_obs = o
	_at = o.global_position * Vector3(1, 0, 1)
	b._dread.still = 0.0
	b._dread._quieten()
	b._dread._enter(b.DreadScript.Mode.NONE)
	b._flat = b.global_position * Vector3(1, 0, 1)
	b._walled = true
	b._frame = Transform3D(Basis.IDENTITY, b.global_position + Vector3.UP * b._lift)
	b._begin_leap(stand)
	b._dread.dark = 0.25
	b._play_sfx(&"warden_roar", 3.0, 0.8)
	_wide(1.0)
	_go(Ph.LEAP)


## All of it has to be in the picture, and the floor in front of him as well.
func _wide(much: float) -> void:
	if is_instance_valid(b.player):
		b.player.player_input.grand = much


func _go(p: Ph) -> void:
	ph = p
	_t = 0.0
	_from = _deg


## Called every tick of the fight while this is on. False when it has finished.
func tick(delta: float, you_live: bool) -> bool:
	if not on:
		return false
	_t += delta
	b.velocity = Vector3.ZERO
	b._vx_vel = 0.0
	b._vz_vel = 0.0
	b._twist = 0.0
	var d: Node = b._dread
	d.crawl = false
	d.limp = false
	d.crouch = 0.0
	d.frozen = false
	d.stutter = false
	d.eye = 1.8
	d.mouth = b._head.global_position
	if not you_live and ph != Ph.LEAP:
		let_go()
		return false
	var dark: float = 0.12
	match ph:
		Ph.LEAP:
			b._wall_t += delta
			if b._fly():
				b._touch_down()
				_turn(_yaw_to(_at), 100.0)
				_go(Ph.GRIP)
		Ph.GRIP:
			_turn(_yaw_to(_at), delta * 6.0)
			grip = smoothstep(0.10, 0.62, _t)
			_hands = _at + Vector3.UP * GRIP_Y
			if _t > 0.70:
				b._on_footstep(b.global_position, 1.0, true)
				b._play_sfx(&"dread_groan", 4.0, 0.7)
				_go(Ph.TEAR)
		Ph.TEAR:
			_tear(delta)
			dark = 0.55 if _t > 0.42 and fmod(_t, 0.26) < 0.13 else 0.12
		Ph.HOLD:
			dark = _hold(delta)
		Ph.DROP:
			dark = 1.0 if blows == _last_blow() else 0.12
			var k: float = clampf(_t / DROP_TIME, 0.0, 1.0)
			_deg = lerpf(_from, _stop, pow(k, 2.3))
			swing = lerpf(-1.0, 1.0, smoothstep(0.0, 0.8, k))
			_place_hands()
			if k >= 1.0:
				_land(you_live)
				dark = 0.0
		Ph.LAND:
			swing = 1.0
			_place_hands()
			if _t > 0.42:
				b._play_sfx(&"warden_scrape", 2.0, 0.8)
				_go(Ph.RAISE)
		Ph.RAISE:
			var k: float = clampf(_t / 0.72, 0.0, 1.0)
			_deg = lerpf(_from, BACK, k * k * (3.0 - 2.0 * k))
			swing = lerpf(1.0, -1.0, smoothstep(0.1, 1.0, k))
			_place_hands()
			_follow(delta)
			if k >= 1.0:
				_go(Ph.HOLD)
		Ph.DOWN:
			# Everything it had went into that.
			grip = move_toward(grip, 0.0, delta * 3.0)
			swing = move_toward(swing, 0.0, delta * 2.0)
			d.crawl = true
			d.limp = _t < _down_for() - 0.5
			d.eye = 0.25 if d.limp else 2.0
			dark = 0.0
			if _t > _down_for():
				_finish()
	d.dark = move_toward(d.dark, dark, delta * (9.0 if dark > d.dark else 7.0))
	b.global_position = b._inside(b.global_position + b.velocity * delta, 34.0, -60.0, 62.0)
	b.rotation.y = b._yaw
	return on


func _yaw_to(p: Vector3) -> float:
	var to: Vector3 = p - b.global_position
	return atan2(to.x, to.z)


func _turn(want_yaw: float, step: float) -> void:
	b._yaw = wrapf(b._yaw + clampf(angle_difference(b._yaw, want_yaw), -step, step), -PI, PI)


## It gives ground if you run in under it, and comes on if you run away.
func _follow(delta: float) -> void:
	if not is_instance_valid(b.player):
		return
	_turn(_yaw_to(b.player.global_position), delta * 2.6)
	var to: Vector3 = (b.player.global_position - b.global_position) * Vector3(1, 0, 1)
	var gap: float = to.length()
	var go: float = clampf(gap - 23.0, 0.0, 1.0) * 9.0 - clampf(15.0 - gap, 0.0, 1.0) * 8.0
	var step: Vector3 = to.normalized() * go
	if Vaults.nearest(b.global_position.x + step.x * 0.6, b.global_position.z + step.z * 0.6) > 4.5:
		b.velocity = Vaults.round_posts(b.global_position, step, 6.2)


func _tear(delta: float) -> void:
	_deg = 90.0 + 3.0 * sin(_t * 23.0) * smoothstep(0.0, 0.3, _t)
	_hands = _at + Vector3.UP * GRIP_Y
	swing = -0.5 * smoothstep(0.0, 0.5, _t)
	if not _torn and _t > 0.42:
		_torn = true
		_build()
		if is_instance_valid(_obs) and _obs.has_method(&"tear"):
			_obs.call(&"tear", GRIP_Y - 1.0, (b.player.global_position - _at) * Vector3(1, 0, 1))
		b._play_sfx(&"collapse", 3.0, 0.8)
		b._spine_vel += Vector3(-2.5, 0.0, 1.2)
		_shake(0.45)
		_dust(_at + Vector3.UP * 43.0, 5.0)
		_dust(_at + Vector3.UP * GRIP_Y, 3.0)
		_sparks(_at + Vector3.UP * 44.0)
	if _t > 0.62:
		# It comes away.
		var k: float = smoothstep(0.62, 1.35, _t)
		_deg = lerpf(90.0, BACK, k)
		swing = lerpf(-0.5, -1.0, k)
		var own: Vector3 = _held()
		_hands = (_at + Vector3.UP * GRIP_Y).lerp(own, k)
		if is_instance_valid(b.player):
			_turn(_yaw_to(b.player.global_position), delta * 2.0 * k)
	if _t > 1.35:
		b._play_sfx(&"warden_roar", 5.0, 0.9)
		_go(Ph.HOLD)


func _hold(delta: float) -> float:
	var last: bool = blows == _last_blow()
	var long: float = HARD_HOLDS[blows] if Difficulty.hard else HOLDS[blows] * Difficulty.warn()
	var left: float = long - _t
	swing = -1.0
	# The whole weight of it trembling, then still.
	_deg = BACK + 1.2 * sin(_t * 19.0) * clampf(left - 0.4, 0.0, 1.0) + 7.0 * smoothstep(0.35, 0.0, left)
	_place_hands()
	if left > COMMIT:
		_follow(delta)
	elif _lane == null:
		if is_instance_valid(b.player):
			var v: Vector3 = b.player.get(&"velocity")
			var lead: Vector3 = b.player.global_position + (v * Vector3(1, 0, 1)).limit_length(9.0) * float(Difficulty.pick(0.10, 0.24, 0.28))
			_turn(_yaw_to(lead), 0.35)
		_aim = b._yaw
		_measure()
		var way := Vector3(sin(_aim), 0.0, cos(_aim))
		# The shadow of it, all the way along.
		_lane = Node3D.new()
		b.add_child(_lane)
		for i in 6:
			b.shade(b.global_position + way * (8.0 + 4.0 * float(i)), WIDE * 1.15, left + DROP_TIME)
		b._play_sfx(&"warden_inhale", 3.0, 1.2)
	if last and _t - delta < 0.25 and _t >= 0.25:
		b._play_sfx(&"breaker", 4.0, 0.7)
	if left <= 0.0:
		b._play_sfx(&"whoosh", 4.0, 0.45)
		_go(Ph.DROP)
	return 1.0 if last and _t > 0.25 else 0.12


func _held() -> Vector3:
	var f := Vector3(sin(b._yaw), 0.0, cos(b._yaw))
	return b.global_position + f * 1.1 + Vector3.UP * 25.1


## Round its shoulders in a circle, from over its head to past its knees.
func _place_hands() -> void:
	var f := Vector3(sin(b._yaw), 0.0, cos(b._yaw))
	var k: float = clampf(inverse_lerp(BACK, -14.0, _deg), 0.0, 1.0)
	var a: float = deg_to_rad(lerpf(84.0, -44.0, k))
	_hands = b.global_position + f * (lerpf(0.2, 3.4, k) + 8.2 * cos(a)) + Vector3.UP * (lerpf(16.5, 14.0, k) + 8.6 * sin(a))


## How far down it gets: to the floor, or to the top of a rack wall.
func _measure() -> void:
	var f := Vector3(sin(_aim), 0.0, cos(_aim))
	var c: Vector3 = b.global_position + f * 9.3 + Vector3.UP * 8.0
	var least: float = -rad_to_deg(asin(clampf((c.y - 1.9) / LONG, 0.0, 0.9)))
	_stop = 60.0
	_on_wall = false
	while _stop > least:
		var way: Vector3 = f * cos(deg_to_rad(_stop)) + Vector3.UP * sin(deg_to_rad(_stop))
		for i in 13:
			var p: Vector3 = c + way * (LONG * float(i + 1) / 13.0)
			if p.y < Vaults.HEIGHT + 1.2 and Vaults.nearest(p.x, p.z) < 1.4:
				_on_wall = true
		if _on_wall:
			return
		_stop -= 1.5
	_stop = least


func _land(you_live: bool) -> void:
	var f := Vector3(sin(_aim), 0.0, cos(_aim))
	var root: Vector3 = b.global_position * Vector3(1, 0, 1)
	var tip: Vector3 = _tip()
	var host: Node = b._get_effect_parent()
	var last: bool = blows == _last_blow()
	if is_instance_valid(_lane):
		_lane.queue_free()
	_lane = null
	_from = _stop
	_deg = _stop
	if host != null and host.has_method(&"destroy_obstacles_along_segment"):
		var Post: Script = preload("res://datacenter/destructible_obstacle.gd")
		Post.pillars_give = true
		host.call(&"destroy_obstacles_along_segment", root + f * 7.0 + Vector3.UP * 1.0, tip * Vector3(1, 0, 1) + Vector3.UP * 1.0, 2.6, f)
		Post.pillars_give = false
	if you_live and not _on_wall and is_instance_valid(b.player):
		var off: Vector3 = (b.player.global_position - root) * Vector3(1, 0, 1)
		var along: float = off.dot(f)
		var wide: float = (off - f * along).length()
		if along > 4.0 and along < 31.0 and wide < WIDE and b.player.global_position.y < 3.2:
			hits += 1
			var out: Vector3 = off - f * along
			b.strike_him(HURT, b.player.global_position - out * 0.8 - f * 0.4, 5.0, (out.normalized() + f * 0.3) * 13.0, 6.0)
	b._on_footstep(tip * Vector3(1, 0, 1), 1.7)
	b.thump(&"land", tip, 3.0, 0.85)
	b._play_sfx(&"collapse", 2.0, 0.95)
	_shake(0.75 if last else 0.6)
	if b._dir() != null:
		b._dir().hit_stop(0.07)
		b._dir().pulse(tip, Color(1.0, 0.5, 0.2), 1.2)
	if not _on_wall:
		b._crater(tip * Vector3(1, 0, 1), 5.0)
	for i in 3:
		_dust(root + f * (13.0 + 8.0 * float(i)) + Vector3.UP * (Vaults.HEIGHT if _on_wall else 0.6), 3.2)
	_sparks(tip)
	blows += 1
	if blows <= _last_blow():
		_go(Ph.LAND)
		return
	_break(f)
	_go(Ph.DOWN)
	b._dread.pain()


func _tip() -> Vector3:
	return _body.global_transform * Vector3(0.0, LONG, 0.0) if is_instance_valid(_body) else _hands


## Called after the arms are solved: it is wherever its hands really are.
func carry(left: Vector3, right: Vector3) -> void:
	if not is_instance_valid(_body):
		return
	var at: Vector3 = (left + right) * 0.5
	var yaw: float = b._yaw
	if ph == Ph.TEAR:
		at = _hands.lerp(at, smoothstep(0.62, 1.35, _t))
	var f := Vector3(sin(yaw), 0.0, cos(yaw))
	var up: Vector3 = f * cos(deg_to_rad(_deg)) + Vector3.UP * sin(deg_to_rad(_deg))
	var side: Vector3 = Vector3.UP.cross(f)
	_body.global_transform = Transform3D(Basis(side, up, side.cross(up)), at)
	var burn: float = 1.0 if blows == _last_blow() and ph in [Ph.HOLD, Ph.DROP] else 0.7
	burn *= 0.86 + 0.14 * sin(_t * 31.0) * sin(_t * 7.0)
	_lamps.emission_energy_multiplier = 14.0 * burn
	if _light != null:
		_light.global_position = _tip() - up * 1.5 + f * 2.6
		_light.light_energy = 34.0 * burn
		_light.omni_range = 44.0


## Where hand `i` belongs: one above the other on it.
func hand(i: int) -> Vector3:
	var f := Vector3(sin(b._yaw), 0.0, cos(b._yaw))
	var up: Vector3 = f * cos(deg_to_rad(_deg)) + Vector3.UP * sin(deg_to_rad(_deg))
	return _hands + up * (1.3 if i == 0 else -1.3) + Vector3.UP.cross(f) * (-0.9 if i == 0 else 0.9)


func _build() -> void:
	var hall: Node = b.get_parent()
	_body = Node3D.new()
	_body.name = "Torn"
	add_child(_body)
	var stone: Material = hall.get(&"_concrete")
	var iron: Material = hall.get(&"_dark_metal")
	_lamps = StandardMaterial3D.new()
	_lamps.albedo_color = Color(1.0, 0.80, 0.55)
	_lamps.emission_enabled = true
	_lamps.emission = Color(1.0, 0.72, 0.42)
	_box(Vector3(1.6, LONG + 2.6, 1.6), Vector3(0.0, LONG * 0.5 - 1.3, 0.0), Vector3.ZERO, stone)
	# Broken where it was held up, broken where it was held down.
	_box(Vector3(1.25, 1.4, 1.1), Vector3(0.15, -3.0, 0.1), Vector3(0.2, 0.5, 0.15), stone)
	_box(Vector3(3.6, 3.0, 3.4), Vector3(0.0, LONG - 0.4, 0.0), Vector3(0.05, 0.3, 0.04), stone)
	_box(Vector3(7.4, 0.9, 5.6), Vector3(0.6, LONG + 1.3, 0.2), Vector3(0.10, 0.2, -0.12), iron)
	_box(Vector3(4.2, 0.8, 7.2), Vector3(-0.9, LONG + 1.9, -0.4), Vector3(-0.08, 0.6, 0.10), stone)
	_box(Vector3(0.45, 0.45, 9.5), Vector3(1.9, LONG + 0.6, 0.0), Vector3(0.12, 0.1, 0.0), iron)
	_box(Vector3(0.8, 0.35, 5.0), Vector3(-1.4, LONG + 0.55, 1.1), Vector3(0.10, 0.35, -0.15), _lamps)
	_box(Vector3(0.8, 0.35, 4.0), Vector3(2.7, LONG + 0.5, -0.8), Vector3(-0.12, 0.1, 0.12), _lamps)
	for i in 7:
		var a: float = float(i) * 0.9
		_box(Vector3(0.10, 2.6 + 0.5 * float(i % 3), 0.10), Vector3(cos(a) * 0.55, -3.4, sin(a) * 0.55), Vector3(0.35 * sin(a * 2.0), 0.0, 0.35 * cos(a * 3.0)), iron)
	_body.global_transform = Transform3D(Basis.IDENTITY, _at + Vector3.UP * GRIP_Y)
	_body.reset_physics_interpolation()
	# What is left up there.
	_hole = MeshInstance3D.new()
	var q := BoxMesh.new()
	q.size = Vector3(6.4, 0.10, 5.6)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.002, 0.002, 0.003)
	q.material = black
	(_hole as MeshInstance3D).mesh = q
	hall.add_child(_hole)
	_holes.append(_hole)
	_hole.global_position = _at + Vector3.UP * 45.84
	_hole.rotation.y = 0.3
	# The light it already carries in its chest is out there now.
	_light = b._blast_light
	if _light != null and _light_home == null:
		_light_home = _light.get_parent()
		_light_at = _light.position
	if _light != null:
		_light.top_level = true
		_light.light_color = Color(1.0, 0.74, 0.46)


func _box(size: Vector3, at: Vector3, turn: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	m.mesh = mesh
	m.material_override = mat
	m.position = at
	m.rotation = turn
	_body.add_child(m)


## In pieces, along the floor it hit.
func _break(f: Vector3) -> void:
	if not is_instance_valid(_body):
		return
	for m: MeshInstance3D in _body.get_children():
		var size: Vector3 = (m.mesh as BoxMesh).size
		if size.x * size.y * size.z < 0.5 and m.material_override != _lamps:
			continue
		var n: int = 5 if size.y > 10.0 else 1
		for i in n:
			var part: Vector3 = size / Vector3(1.0, float(n), 1.0) * (0.55 if size.x > 3.0 else 1.0)
			var r := RigidBody3D.new()
			r.collision_layer = 0
			r.collision_mask = 1
			r.mass = 90.0
			var show := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = part * Vector3(1.0, 0.97, 1.0)
			show.mesh = mesh
			show.material_override = m.material_override
			r.add_child(show)
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = part * 0.9
			shape.shape = box
			r.add_child(shape)
			b._get_effect_parent().add_child(r)
			r.add_to_group(&"warden_plate")
			r.global_transform = m.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * ((float(i) + 0.5) / float(n) - 0.5), 0.0))
			r.global_position.y = maxf(r.global_position.y, part.x * 0.6)
			r.reset_physics_interpolation()
			r.add_collision_exception_with(b)
			r.linear_velocity = Vector3.UP.cross(f) * randf_range(-6.0, 6.0) + f * randf_range(-3.0, 1.0) + Vector3.UP * randf_range(1.5, 4.5)
			r.angular_velocity = Vector3(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0), randf_range(-2.0, 2.0))
			var tw := r.create_tween()
			tw.tween_interval(9.0)
			tw.tween_property(show, ^"scale", Vector3.ONE * 0.01, 0.8)
			tw.tween_callback(r.queue_free)
	_body.queue_free()
	_body = null
	_give_light_back()


func _give_light_back() -> void:
	if _light != null and is_instance_valid(_light):
		_light.top_level = false
		_light.position = _light_at
		_light.light_energy = 0.0
		_light.light_color = Color(1.0, 0.6, 0.22)
	_light = null


## None of it has happened yet.
func forget() -> void:
	let_go()
	for h in _holes:
		if is_instance_valid(h):
			h.queue_free()
	_holes.clear()
	done = 0
	hits = 0
	_cd = 0.0


## It died, or you did. Whatever it was holding, it is not holding now.
func let_go() -> void:
	if not on:
		return
	if is_instance_valid(_lane):
		_lane.queue_free()
	_lane = null
	if b._walled:
		b._touch_down()
	_break(Vector3(sin(b._yaw), 0.0, cos(b._yaw)))
	_finish()


func _finish() -> void:
	on = false
	ph = Ph.NONE
	grip = 0.0
	swing = 0.0
	done += 1
	_cd = 38.0 * Difficulty.rest()
	_wide(0.0)
	b._dread.limp = false
	b._dread._enter(b.DreadScript.Mode.NONE)
	b._laser_cd = maxf(b._laser_cd, 2.0)
	b._blast_cd = maxf(b._blast_cd, 1.5)


func _shake(much: float) -> void:
	if is_instance_valid(b.player) and b.player.has_method(&"add_camera_shake_trauma"):
		b.player.rpc(&"add_camera_shake_trauma", much)


func _dust(at: Vector3, size: float) -> void:
	var field: Node = b.get_parent().get(&"debris_field")
	if field != null:
		field.call(&"spawn_dust", at, size, Color(0.42, 0.42, 0.44, 0.45))


func _sparks(at: Vector3) -> void:
	var field: Node = b.get_parent().get(&"debris_field")
	if field != null:
		field.call(&"spawn_sparks", at, &"rack", 1.3, 1.1, Vector3.DOWN)
		field.call(&"spawn_flash", at, Color(1.0, 0.78, 0.5), 14.0, 30.0, 0.35)
