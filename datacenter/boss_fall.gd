extends Node
## It comes down under its own weight. Fifteen joints with mass, held together by
## its bones; one leg gives before the other, and the rest is gravity, the floor,
## and whatever was standing there. Nothing here is played back.

const Vaults = preload("res://datacenter/vaults.gd")
const CityFx = preload("res://city/city_swarm_fx.gd")

enum P { HIPS, NECK, HEAD, SHO_L, SHO_R, ELB_L, ELB_R, HAN_L, HAN_R, HIP_L, HIP_R, KNE_L, KNE_R, ANK_L, ANK_R, N }

const SIZE: Array[float] = [3.7, 3.6, 2.3, 2.2, 2.2, 1.9, 1.9, 1.4, 1.4, 2.4, 2.4, 2.1, 2.1, 1.9, 1.9]
const HEAVY: Array[float] = [5.0, 4.0, 2.0, 2.5, 2.5, 1.0, 1.0, 0.8, 0.8, 3.0, 3.0, 1.4, 1.4, 1.2, 1.2]
const PULL: float = 17.0 ## it is very big, so it seems slow
const SETTLED: float = 5.0

var b: Node3D
var _at := PackedVector3Array()
var _was := PackedVector3Array()
var _down := PackedByteArray()
var _bones: Array = [] ## [a, b, length, how stiff]
var _apart: Array = [] ## [a, b, least]
var _legs: Array[float] = [0.0, 0.0] ## how long each one still holds
var _reach: Array[float] = [0.0, 0.0]
var _t: float = 0.0
var _side: float = 1.0
var _k: float = 1.0
var _hit_cd: float = 0.0
var _thud: float = 0.0
var _chest_turn := Vector3.ZERO


## The ends of its horns and its jaw: as far as they go, its head cannot lie any lower.
var _horns: Array = []
var _prop: float = 0.0


func _find_horns() -> void:
	for m: MeshInstance3D in b._head.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or m.mesh.get_surface_count() == 0:
			continue
		var box: AABB = m.mesh.get_aabb()
		for i in 8:
			_horns.append([m, box.get_center() + (box.get_endpoint(i) - box.get_center()) * 0.8])


func _hold_up_head() -> void:
	var floor_y: float = b.global_position.y if b.open else 0.0
	var low: float = INF
	for h: Array in _horns:
		if is_instance_valid(h[0]):
			low = minf(low, (h[0].global_transform * (h[1] as Vector3)).y - floor_y)
	if low < INF:
		_prop = clampf(_prop - clampf(low, -0.25, 0.05), 0.0, 4.5)


func start(who: Node3D) -> void:
	b = who
	_find_horns()
	_k = b._rig.global_basis.get_scale().y
	var rig: Transform3D = b._rig.global_transform
	_at.resize(P.N)
	_at[P.HIPS] = rig * Vector3(0.0, b.TORSO_Y + 1.5, 0.0)
	_at[P.SHO_L] = b._arm_l.global_position
	_at[P.SHO_R] = b._arm_r.global_position
	_at[P.NECK] = (_at[P.SHO_L] + _at[P.SHO_R]) * 0.5
	_at[P.HEAD] = b._head.global_transform * Vector3(0.0, 0.7, 0.1)
	_at[P.ELB_L] = b._elbow_l.global_position
	_at[P.ELB_R] = b._elbow_r.global_position
	_at[P.HAN_L] = b._elbow_l.global_transform * Vector3(0.0, -b.FOREARM, 0.0)
	_at[P.HAN_R] = b._elbow_r.global_transform * Vector3(0.0, -b.FOREARM, 0.0)
	_at[P.HIP_L] = b._leg_l.global_position
	_at[P.HIP_R] = b._leg_r.global_position
	_at[P.KNE_L] = b._knee_l.global_position
	_at[P.KNE_R] = b._knee_r.global_position
	_at[P.ANK_L] = b._ankle_l.global_position
	_at[P.ANK_R] = b._ankle_r.global_position
	_down.resize(P.N)
	for i in P.N:
		_down[i] = 1 if _at[i].y < SIZE[i] + 0.6 else 0
	_chest_turn = b._chest.rotation
	for pair: Array in [
		[P.HIPS, P.HIP_L, 1.0], [P.HIPS, P.HIP_R, 1.0], [P.HIP_L, P.HIP_R, 1.0], [P.HIPS, P.NECK, 1.0],
		[P.NECK, P.SHO_L, 1.0], [P.NECK, P.SHO_R, 1.0], [P.SHO_L, P.SHO_R, 1.0], [P.HIPS, P.SHO_L, 0.8], [P.HIPS, P.SHO_R, 0.8],
		[P.NECK, P.HEAD, 1.0], [P.HEAD, P.SHO_L, 0.12], [P.HEAD, P.SHO_R, 0.12], [P.HEAD, P.HIPS, 0.10],
		[P.HIP_L, P.SHO_L, 0.10], [P.HIP_R, P.SHO_R, 0.10], [P.HIP_L, P.NECK, 0.14], [P.HIP_R, P.NECK, 0.14],
		[P.SHO_L, P.ELB_L, 1.0], [P.SHO_R, P.ELB_R, 1.0], [P.ELB_L, P.HAN_L, 1.0], [P.ELB_R, P.HAN_R, 1.0],
		[P.HIP_L, P.KNE_L, 1.0], [P.HIP_R, P.KNE_R, 1.0], [P.KNE_L, P.ANK_L, 1.0], [P.KNE_R, P.ANK_R, 1.0]]:
		_bones.append([pair[0], pair[1], _at[pair[0]].distance_to(_at[pair[1]]), pair[2]])
	var limb: float = b.THIGH + b.SHIN
	var arm: float = b.UPPER_ARM + b.FOREARM
	_apart = [
		[P.HIP_L, P.ANK_L, limb * 0.42 * _k], [P.HIP_R, P.ANK_R, limb * 0.42 * _k],
		[P.SHO_L, P.HAN_L, arm * 0.40 * _k], [P.SHO_R, P.HAN_R, arm * 0.40 * _k],
		[P.ANK_L, P.ANK_R, 3.4], [P.KNE_L, P.KNE_R, 3.2], [P.HAN_L, P.HAN_R, 2.6],
		[P.ELB_L, P.HIPS, 4.2], [P.ELB_R, P.HIPS, 4.2], [P.HAN_L, P.HIPS, 4.0], [P.HAN_R, P.HIPS, 4.0],
		[P.HAN_L, P.HEAD, 3.6], [P.HAN_R, P.HEAD, 3.6], [P.KNE_L, P.NECK, 5.5], [P.KNE_R, P.NECK, 5.5], [P.HEAD, P.HIPS, 7.0]]
	for leg in 2:
		_reach[leg] = _at[P.HIP_L + leg].distance_to(_at[P.ANK_L + leg])
	# Towards you, and past you on the side of the leg that goes first. Never onto your head.
	var away: Vector3 = b.global_basis.z * -1.0
	if is_instance_valid(b.player):
		away = ((b.global_position - b.player.global_position) * Vector3(1, 0, 1)).normalized()
	_side = 1.0 if randf() < 0.5 else -1.0
	if not b.open and absf(b.global_position.x) > 3.0:
		_side = signf(b.global_basis.x.x) * -signf(b.global_position.x)
		_side = 1.0 if _side == 0.0 else _side
	_legs[0] = 0.30 if _side < 0.0 else 0.78
	_legs[1] = 0.78 if _side < 0.0 else 0.30
	_was = _at.duplicate()
	var dt: float = 1.0 / 120.0
	var lean: Vector3 = (away * 1.8 if b.open else away * -5.6) + b.global_basis.x.normalized() * _side * (4.2 if b.open else 3.0)
	for i in P.N:
		var high: float = clampf(_at[i].y / 22.0, 0.0, 1.3)
		_was[i] -= (lean * high * high + Vector3(b.velocity.x, 0.0, b.velocity.z) * 0.5) * dt
	# The shot that did it goes through the chest.
	for i: int in [P.NECK, P.SHO_L, P.SHO_R]:
		_was[i] -= away * (3.0 if b.open else 0.8) * dt


func _physics_process(delta: float) -> void:
	if not is_instance_valid(b):
		return
	_t += delta
	_hit_cd -= delta
	_thud = maxf(_thud - delta * 2.4, 0.0)
	if b._dread != null and _t < 2.5:
		# Every lamp in the place sags when it lands.
		b._dread.dark = _thud
	b.watch_it(_at[P.NECK].lerp(_at[P.HIPS], 0.5), _t < 4.3)
	if _t > SETTLED:
		set_physics_process(false)
		return
	for s in 2:
		_step(1.0 / 120.0)
	_break_things(delta)
	_pose()


func _step(dt: float) -> void:
	var damp: float = 0.998 if _t < 2.2 else 0.965
	var ahead: Vector3 = _forward()
	for i in P.N:
		var v: Vector3 = (_at[i] - _was[i]) * damp
		_was[i] = _at[i]
		_at[i] += v.limit_length(0.5) + Vector3.DOWN * PULL * dt * dt
	# Knees go forwards and elbows go out, for as long as it is upright enough to matter.
	if _t < 1.6:
		for i: int in [P.KNE_L, P.KNE_R]:
			_at[i] += ahead * 16.0 * dt * dt
	for n in 9:
		for c: Array in _bones:
			_pull(c[0], c[1], c[2], c[3], 0)
		for c: Array in _apart:
			_pull(c[0], c[1], c[2], 0.7, 1)
		for leg in 2:
			var hold: float = 1.0 - smoothstep(_legs[leg] * 0.5, _legs[leg] + 0.30, _t)
			if hold > 0.0:
				_pull(P.HIP_L + leg, P.ANK_L + leg, _reach[leg] * lerpf(0.55, 1.0, hold), 0.35 * hold, 1)
		for i in P.N:
			_keep_out(i)
	for c: Array in _bones:
		if c[3] == 1.0:
			_pull(c[0], c[1], c[2], 1.0, 0)


## Bring two joints to `length` apart. `only` 1: push, never pull.
func _pull(i: int, j: int, length: float, stiff: float, only: int) -> void:
	var d: Vector3 = _at[j] - _at[i]
	var l: float = d.length()
	if l < 0.001 or (only == 1 and l >= length):
		return
	var wi: float = 1.0 / HEAVY[i]
	var wj: float = 1.0 / HEAVY[j]
	var off: Vector3 = d * ((l - length) / l * stiff / (wi + wj))
	_at[i] += off * wi
	_at[j] -= off * wj


func _keep_out(i: int) -> void:
	var r: float = SIZE[i] + (_prop if i == P.HEAD else 0.0)
	var p: Vector3 = _at[i]
	var floor_y: float = b.global_position.y if b.open else 0.0
	if p.y < floor_y + r:
		if _down[i] == 0:
			_down[i] = 1
			_landed(i, (_was[i].y - p.y) * 120.0)
		p.y = floor_y + r
		# It drags: a floor is not ice.
		_was[i] = _was[i].lerp(p, 0.16)
	if b.open:
		_at[i] = p
		return
	if is_instance_valid(b.player):
		# A hand's breadth from him is near enough.
		var by: Vector3 = (p - b.player.global_position) * Vector3(1, 0, 1)
		var least: float = r + 3.2
		if p.y < 9.0 and by.length() < least:
			p += (by.normalized() if by.length() > 0.1 else b.global_basis.x * _side) * (least - by.length()) * 0.5
	p.x = clampf(p.x, -41.0 + r, 41.0 - r)
	p.z = clampf(p.z, -69.0 + r, 69.0 - r)
	for q in Vaults.posts:
		var by := Vector2(p.x, p.z) - q
		if by.length() < r + 0.7:
			by = (by.normalized() if by.length() > 0.05 else Vector2.RIGHT) * (r + 0.7)
			p = Vector3(q.x + by.x, p.y, q.y + by.y)
	for w: Rect2 in Vaults.WALLS:
		var box: Rect2 = w.grow(r * 0.8)
		if p.y > Vaults.HEIGHT + r or not box.has_point(Vector2(p.x, p.z)):
			continue
		# Out by the nearest way: over the top, or off the side.
		var ups: float = Vaults.HEIGHT + r - p.y
		var xs: float = minf(p.x - box.position.x, box.end.x - p.x)
		var zs: float = minf(p.z - box.position.y, box.end.y - p.z)
		if ups < minf(xs, zs) + 1.5:
			if _down[i] == 0:
				_down[i] = 1
				_landed(i, (_was[i].y - p.y) * 120.0)
			p.y = Vaults.HEIGHT + r
		elif xs < zs:
			p.x = box.position.x if p.x - box.position.x < box.end.x - p.x else box.end.x
		else:
			p.z = box.position.y if p.z - box.position.y < box.end.y - p.z else box.end.y
		_was[i] = _was[i].lerp(p, 0.16)
	_at[i] = p


## Part of it has reached the floor.
func _landed(i: int, fast: float) -> void:
	if fast < 4.0 or _t < 0.15:
		return
	var big: bool = i in [P.HIPS, P.NECK, P.SHO_L, P.SHO_R, P.HIP_L, P.HIP_R]
	var host: Node = b._get_effect_parent()
	var field: Node = host.get(&"debris_field") if host != null else null
	var at := Vector3(_at[i].x, maxf(_at[i].y - SIZE[i], 0.0) + 0.4, _at[i].z)
	if field != null:
		field.call(&"spawn_dust", at, 5.0 if big else 2.6, Color(0.42, 0.41, 0.42, 0.45))
	if _hit_cd > 0.0:
		return
	_hit_cd = 0.16 if big else 0.10
	var hard: float = clampf(fast / 18.0, 0.25, 1.0)
	if big:
		_thud = maxf(_thud, 0.75 * hard)
		b._play_sfx(&"swarm_slam", 3.0 + 3.0 * hard, 0.5)
		b.thump(&"land", b.global_position, 2.0 + 4.0 * hard, 0.85)
		b._play_sfx(&"collapse", 1.0, 0.7)
		CityFx.spawn_shock(host, at, Color(0.75, 0.70, 0.66), 13.0 * hard, 0.55)
	else:
		b.thump(&"slam", b.global_position, 3.0 * hard, 0.85)
	if is_instance_valid(b.player) and b.player.has_method(&"add_camera_shake_trauma"):
		b.player.rpc(&"add_camera_shake_trauma", (0.75 if big else 0.25) * hard)


## Nothing that can break stops it.
func _break_things(_delta: float) -> void:
	var host: Node = b._get_effect_parent()
	if host == null or not host.has_method(&"destroy_obstacles_in_radius") or _t > 3.0:
		return
	for i: int in [P.HIPS, P.NECK, P.HEAD, P.ELB_L, P.ELB_R, P.KNE_L, P.KNE_R]:
		var v: Vector3 = (_at[i] - _was[i]) * 120.0
		if v.length() > 3.5:
			host.call(&"destroy_obstacles_in_radius", _at[i], SIZE[i] + 0.4, _at[i] - v.normalized() * 2.0, clampf(v.length() * 0.6, 3.0, 9.0))


func _forward() -> Vector3:
	var x: Vector3 = (_at[P.HIP_R] - _at[P.HIP_L]).normalized()
	return x.cross((_at[P.NECK] - _at[P.HIPS]).normalized()).normalized()


static func _frame(x: Vector3, y: Vector3) -> Basis:
	y = y.normalized()
	var z: Vector3 = x.cross(y).normalized()
	return Basis(y.cross(z).normalized(), y, z)


## The body, hung back on the joints.
func _pose() -> void:
	var hips: Basis = _frame(_at[P.HIP_R] - _at[P.HIP_L], _at[P.HIPS] - (_at[P.HIP_L] + _at[P.HIP_R]) * 0.5)
	var rig: Node3D = b._rig
	var big := Vector3.ONE * _k
	rig.global_transform = Transform3D(hips.scaled(big), _at[P.HIPS] - hips * Vector3(0.0, b.TORSO_Y + 1.5, 0.0) * _k)
	var trunk: Basis = _frame(_at[P.SHO_R] - _at[P.SHO_L], _at[P.NECK] - b._torso.global_position)
	b._torso.global_basis = trunk.scaled(big)
	_chest_turn = _chest_turn.lerp(Vector3.ZERO, 0.08)
	b._chest.rotation = _chest_turn
	for side in 2:
		var arm: Node3D = b._arm_l if side == 0 else b._arm_r
		var elbow: Node3D = b._elbow_l if side == 0 else b._elbow_r
		_limb(arm, _at[P.ELB_L + side] - _at[P.SHO_L + side], trunk, big)
		_limb(elbow, _at[P.HAN_L + side] - _at[P.ELB_L + side], trunk, big)
		var hip: Node3D = b._leg_l if side == 0 else b._leg_r
		var knee: Node3D = b._knee_l if side == 0 else b._knee_r
		var foot: Node3D = b._ankle_l if side == 0 else b._ankle_r
		_limb(hip, _at[P.KNE_L + side] - _at[P.HIP_L + side], hips, big)
		_limb(knee, _at[P.ANK_L + side] - _at[P.KNE_L + side], hips, big)
		foot.quaternion = foot.quaternion.slerp(Quaternion(Vector3.RIGHT, 0.55), 0.04)
		# Its toes come to rest on what is under them, not in it.
		var toe: Vector3 = foot.global_basis.orthonormalized().z
		if _down[P.ANK_L + side] and Vector2(toe.x, toe.z).length() > 0.1:
			var out: Vector3 = Vector3(toe.x, 0.0, toe.z).normalized()
			foot.global_basis = foot.global_basis.orthonormalized().slerp(Basis(Vector3.UP.cross(out), Vector3.UP, out), 0.14).scaled(big)
	var face: Basis = _frame(trunk.x, _at[P.HEAD] - b._head.global_position)
	b._head.global_basis = b._head.global_basis.orthonormalized().slerp(face, 0.22).scaled(big * 1.3)
	b._jaw.rotation.x = lerpf(b._jaw.rotation.x, 0.62, 0.05)
	_hold_up_head()
	b._put_fingers_down(0.5)


static func _limb(n: Node3D, down: Vector3, body: Basis, big: Vector3) -> void:
	var y: Vector3 = -down.normalized()
	var x: Vector3 = body.x
	# Whichever way it lies, it never spins about its own length.
	if absf(x.dot(y)) > 0.92:
		x = body.y * signf(-x.dot(y))
	var z: Vector3 = x.cross(y).normalized()
	n.global_basis = Basis(y.cross(z).normalized(), y, z).scaled(big)
