extends RefCounted
## The Warden behind a rack wall. All of it stays in the wall's shadow except what
## it lets out: its head, on a neck that is longer than it should be, and the
## fingers of one hand round the end or of both over the top. It keeps to the line
## of your eye along the edge, so wherever you go there is as much of it as before.
##
## And once, in the black, it is not behind anything. It stands at the far end of
## somewhere with its hands up, and does nothing at all.

const Vaults = preload("res://datacenter/vaults.gd")
const Difficulty = preload("res://player/difficulty.gd")

enum How { CORNER, TOP, STANDS }

const HALF: float = Vaults.HALF
const REACH: float = 10.2 ## how far the neck goes
const OFF: float = 8.2 ## the middle of it, from the middle of the wall
const OFF_TOP: float = 7.6

var sly: bool = false ## only its eyes: no hand on the edge
var b: Node3D ## the Warden
var on: bool = false
var spot: Dictionary = {}
var show: float = 0.0 ## 0 nothing, 1 half its face
var want: float = 0.0
var quick: float = 0.5 ## how fast it goes from one to the other
var grips: float = 0.0
var tilt: float = 0.0
var low: float = 1.0 ## how far down on all fours
var _h := Vector3.INF
var _t: float = 0.0
var _lean_to: float = 0.4
var _lean_cd: float = 2.0
var _door: Node3D
var _door_t: float = 99.0
var _door_way: float = 1.0
var _col: CollisionShape3D


# ---------------------------------------------------------------- where
func eye() -> Vector3:
	var cam: Camera3D = b.get_viewport().get_camera_3d()
	if cam != null and is_instance_valid(b.player) and cam.global_position.distance_to(b.player.global_position) < 14.0:
		return cam.global_position
	return b.player.global_position + Vector3.UP * 2.4


static func _spot(r: Rect2, him: Vector3, how: How, d: float) -> Dictionary:
	var long: bool = r.size.y > r.size.x
	var a: Vector3 = Vector3(0, 0, 1) if long else Vector3(1, 0, 0)
	var x: Vector3 = Vector3(1, 0, 0) if long else Vector3(0, 0, 1)
	var c := Vector3(r.get_center().x, 0.0, r.get_center().y)
	var m: float = (him - c).dot(x)
	var half: float = maxf(r.size.x, r.size.y) * 0.5
	return {"how": how, "wall": r, "c": c, "along": a * d, "across": x * (1.0 if m >= 0.0 else -1.0), "half": half, "far": absf(m),
		"n": clampf((him - c).dot(a * d) + randf_range(1.0, 7.0), 4.5 - half, half - 4.5)}


## The end of the wall it looks round, or the middle of what it looks over.
static func edge(s: Dictionary) -> Vector3:
	if s.how == How.STANDS:
		return s.c
	return s.c + s.along * (s.half if s.how == How.CORNER else s.n)


static func stand(s: Dictionary) -> Vector3:
	if s.how == How.STANDS:
		return s.c
	return s.c + s.along * (maxf(s.half - 7.6, -1.0) if s.how == How.CORNER else s.n) - s.across * (OFF if s.how == How.CORNER else OFF_TOP)


## The less of it there is to see, the further in along the wall the rest of it is.
func _tucked() -> Vector3:
	if spot.how != How.CORNER:
		return stand(spot)
	return stand(spot) - spot.along * clampf(spot.half - 5.5, 0.0, lerpf(4.2, 1.2, show))


## Somewhere `near`..`far` from him with all of it out of his sight. `lit`: where he can see it look.
func find(near: float, far: float, lit: bool, kinds: Array, but: Rect2 = Rect2()) -> Dictionary:
	var him: Vector3 = b.player.global_position * Vector3(1, 0, 1)
	var from: Vector3 = eye()
	var look: Vector3 = (b._in_view(1.0) - him).normalized()
	var best: Dictionary = {}
	var most: float = -INF
	for r in Vaults.WALLS:
		if r == but:
			continue
		for how: How in kinds:
			for d: float in [-1.0, 1.0]:
				var s: Dictionary = _spot(r, him, how, d)
				if s.far < (10.0 if how == How.TOP else 5.0) or s.half < (7.0 if how == How.TOP else 5.0):
					continue
				var e: Vector3 = edge(s)
				var gap: float = e.distance_to(him)
				var at: Vector3 = stand(s)
				if gap < near or gap > far or not _fits(s, at) or not covered(s, from):
					continue
				var ahead: float = (e - him).normalized().dot(look)
				var worth: float = randf_range(0.0, 1.0) - 0.02 * gap
				if lit:
					# He has to be able to see it doing it, and it cannot hang half its body out to manage that.
					if how == How.CORNER and absf(_past(s, from)) > 3.6 or Vaults.covered(from, _peep(s, from, 1.0) + Vector3.UP * 1.6 + s.along * (1.1 if how == How.CORNER else 0.0)):
						continue
					worth += 0.9 * ahead - 0.03 * maxf(gap - 14.0, 0.0) - 0.07 * at.distance_to(b.global_position)
				else:
					# Never where he is already looking: he has to turn round for it.
					worth -= 1.2 * maxf(ahead, 0.0)
					# But somewhere a lamp can get to, once he has turned round to it.
					s["fair"] = _fair(s, him, e)
					if near >= 26.0:
						# The far end of the place: he has to come all the way for it, and there is time to walk round.
						worth += 0.12 * gap
					elif not s.fair:
						worth -= 4.0
				if worth > most:
					most = worth
					best = s
	return best


## Would its eye be in plain sight of him, and of the camera behind him, with him facing it.
func _fair(s: Dictionary, him: Vector3, e: Vector3) -> bool:
	var back: Vector3 = (him - e).normalized() * 3.0
	for k: Vector3 in [him + Vector3.UP * 1.75, him + back + Vector3.UP * 2.6]:
		if s.how == How.CORNER and absf(_past(s, k)) > 4.0:
			return false
		var peep: Vector3 = _peep(s, k, 0.7) + s.along * 1.9 if s.how == How.CORNER else _peep(s, k, 0.9) + Vector3.UP * 1.8
		if Vaults.covered(k, peep):
			return false
	return true


## The far end of whatever he is looking down.
func far_off() -> Dictionary:
	var him: Vector3 = b.player.global_position * Vector3(1, 0, 1)
	var from: Vector3 = eye()
	var look: Vector3 = (b._in_view(1.0) - him).normalized()
	var best: Dictionary = {}
	var most: float = -INF
	for i in 90:
		var turn: float = randf_range(-0.55, 0.55) if i < 60 else randf_range(-PI, PI)
		var gap: float = randf_range(30.0, 42.0)
		var p: Vector3 = him + look.rotated(Vector3.UP, turn) * gap
		if absf(p.x) > 32.0 or absf(p.z) > 60.0 or Vaults.nearest(p.x, p.z) < 4.0 or Vaults.off_posts(p, 5.0) != p:
			continue
		var wide: Vector3 = (p - him).normalized().cross(Vector3.UP) * 6.5
		var hid: bool = false
		for q: Vector3 in [Vector3.UP * 2.0, Vector3.UP * 16.0, wide + Vector3.UP * 13.0, Vector3.UP * 13.0 - wide]:
			hid = hid or Vaults.covered(from, p + q) or Vaults.covered(him + Vector3.UP * 1.75, p + q)
		if hid:
			continue
		var worth: float = -absf(turn) * 14.0 + minf(gap, 37.0) * 0.2
		if worth > most:
			most = worth
			var to: Vector3 = (him - p).normalized()
			best = {"how": How.STANDS, "wall": Rect2(), "c": p, "along": to.cross(Vector3.UP), "across": to, "half": 0.0, "far": gap, "n": 0.0}
	return best


func _fits(s: Dictionary, at: Vector3) -> bool:
	if absf(at.x) > 36.0 or absf(at.z) > 61.0:
		return false
	var probe: Array[Vector3] = [at, at + s.along * 5.0]
	if s.how == How.CORNER:
		probe.append(edge(s) + s.along * 3.0)
	for p in probe:
		for r: Rect2 in Vaults.WALLS:
			if r != s.wall and Vaults.gap(r, p.x, p.z) < (4.2 if p == at else 2.6):
				return false
		for q in Vaults.posts:
			if q.distance_to(Vector2(p.x, p.z)) < 3.6:
				return false
	return absf(probe[-1].x) < 38.0 and absf(probe[-1].z) < 64.0


## Is the wall between him and the whole of its body.
func covered(s: Dictionary, from: Vector3) -> bool:
	if s.how == How.STANDS:
		return false
	var at: Vector3 = stand(s)
	for q: Vector3 in [Vector3(-4.5, 2.0, -1.0), Vector3(3.5, 2.0, -3.0), Vector3(3.0, 2.0, 3.0), Vector3(0.0, 8.0, 0.0), Vector3(-4.5, 6.0, 1.0), Vector3(4.0, 7.0, 0.0)]:
		if not Vaults.blocked(from, at + s.along * q.x + s.across * q.z + Vector3.UP * q.y):
			return false
	return true


# ---------------------------------------------------------------- going in and out
## `snap`: it is there now, and was never seen going.
func take(s: Dictionary, snap: bool) -> void:
	spot = s
	sly = false
	on = true
	show = 0.0
	want = 0.0
	quick = 0.5
	grips = 0.0
	low = [1.0, 0.5, 0.0][s.how]
	tilt = 0.0
	_h = Vector3.INF
	_t = randf() * 10.0
	_lean_to = 0.35
	_lean_cd = randf_range(2.5, 4.5)
	if s.how == How.STANDS:
		show = 1.0
		want = 1.0
		grips = 1.0
		tilt = 0.62
		_lean_to = 0.62
		b._crouch = 0.9
	b.velocity = Vector3.ZERO
	b._vx_vel = 0.0
	b._vz_vel = 0.0
	b._melee.let_go()
	if snap:
		b._lift = 0.0
		b._twist = 0.0
		b._crawl = low
		b._yaw = _facing()
		b.rotation.y = b._yaw
		b.global_position = _tucked()
		b._plant(b.global_position)
		b._crane = Vector3.ZERO
		b.reset_physics_interpolation()


func let_go() -> void:
	on = false
	show = 0.0
	want = 0.0
	if _col != null:
		_col.disabled = true


func _facing() -> float:
	var f: Vector3 = spot.along if spot.how == How.CORNER else spot.across
	return atan2(f.x, f.z)


## Out from behind it, to come from: over the top of the wall it was behind, or round the other end of it.
func strike(over: bool) -> Vector3:
	if spot.is_empty() or spot.how == How.STANDS:
		return Vector3.INF
	var him: Vector3 = b.player.global_position * Vector3(1, 0, 1)
	if over:
		var n: float = clampf((him - spot.c).dot(spot.along), 3.0 - spot.half, spot.half - 3.0)
		var p: Vector3 = spot.c + spot.along * n
		var gap: float = p.distance_to(him)
		if gap > 9.0 and gap < 19.0:
			return p
	for a: float in [-3.5, 3.5, -7.0, 7.0]:
		for d: float in [-1.0, 1.0]:
			var p: Vector3 = spot.c + spot.along * d * (spot.half + 5.5) + spot.across * a
			var gap: float = p.distance_to(him)
			if gap > 10.0 and gap < 19.0 and absf(p.x) < 34.0 and absf(p.z) < 60.0 and Vaults.nearest(p.x, p.z) > 4.5 and Vaults.off_posts(p, 5.0) == p and not Vaults.covered(him + Vector3.UP * 2.0, p + Vector3.UP * 6.0):
				return p
	return Vector3.INF


# ---------------------------------------------------------------- while it is there
## Where its head has to be for `show` of it to be past the edge, from where he is looking.
func _head_at() -> Vector3:
	if spot.how == How.STANDS:
		# Hung out in front, and lower than the shoulders.
		return b._chest_off.global_transform * b.HEAD_REST + spot.across * 1.8 + Vector3.DOWN * 3.0
	# His eye and his lamp are not in the same place, and it wants to be in both.
	var a: Vector3 = _peep(spot, eye(), show)
	var c: Vector3 = _peep(spot, b.player.global_position + Vector3.UP * 1.75, show)
	return (a if (a - c).dot(out()) > 0.0 else c) + Vector3.UP * 0.2 * sin(_t * 0.5)


## How far past the end of the wall the line from `k` runs, where its head would be.
static func _past(s: Dictionary, from: Vector3) -> float:
	var k: Vector3 = from - s.c
	var km: float = maxf(k.dot(s.across), HALF + 1.5)
	var kn: float = k.dot(s.along) - s.half
	var m: float = -(HALF + 2.0)
	return maxf(kn - kn * (km - m) / (km - HALF), kn - kn * (km - m) / (km + HALF))


static func _peep(s: Dictionary, from: Vector3, much: float) -> Vector3:
	var k: Vector3 = from - s.c
	if s.how == How.TOP:
		var m: float = -(HALF + 1.7)
		var km: float = maxf(k.dot(s.across), HALF + 1.5)
		var line: float = k.y + (Vaults.HEIGHT + 0.2 - k.y) * (km - m) / (km - HALF)
		return s.c + s.along * s.n + s.across * m + Vector3.UP * (minf(line, Vaults.HEIGHT + 7.0) + lerpf(-7.5, -0.95, much))
	return s.c + s.along * (s.half + clampf(_past(s, from), -4.0, 5.5) + lerpf(-4.8, 0.7, much)) - s.across * (HALF + 2.0) + Vector3.UP * 6.4


func tick(delta: float) -> void:
	_t += delta
	var ease_: float = 1.0 - exp(-3.2 * delta)
	show = move_toward(show, want, delta * quick)
	# The hand is there before the face is, and after it.
	grips = move_toward(grips, 0.0 if sly else 1.0 if want > 0.05 or show > 0.12 else 0.0, delta * (1.6 if want > 0.05 else 1.1 * maxf(quick, 0.6)))
	if spot.how == How.TOP:
		# It goes along with you, behind there. Not fast.
		var at: float = (b.player.global_position - spot.c).dot(spot.along)
		spot.n = move_toward(spot.n, clampf(at + 2.0, 4.5 - spot.half, spot.half - 4.5), delta * 1.3)
	var h: Vector3 = _head_at()
	_h = h if _h == Vector3.INF or _h.distance_to(h) > 14.0 else _h.lerp(h, 1.0 - exp(-(3.0 + 8.0 * quick) * delta))
	# The body follows underneath it.
	var to: Vector3 = _tucked()
	b.global_position = b.global_position.lerp(Vector3(to.x, 0.0, to.z), ease_)
	b.velocity = Vector3.ZERO
	b._twist = move_toward(b._twist, 0.0, delta * 7.0)
	b._yaw = lerp_angle(b._yaw, _facing(), ease_)
	b.rotation.y = b._yaw
	var high: float = _h.y - 5.0
	low = lerpf(low, 1.0 if spot.how == How.CORNER else 0.0 if spot.how == How.STANDS else clampf(remap(high, 19.0, 8.5, 0.12, 0.95), 0.12, 0.95), ease_)
	var rest: Vector3 = b._chest_off.global_transform * b.HEAD_REST
	b._crane = b._crane.lerp((_h - rest).limit_length(REACH), 1.0 - exp(-14.0 * delta))
	# Nothing else on it moves. The head goes over, slowly, further than a head goes.
	_lean_cd -= delta
	if _lean_cd <= 0.0:
		_lean_cd = randf_range(3.0, 5.5)
		_lean_to = [0.3, 0.75, 1.15].pick_random() if spot.how == How.CORNER else [-0.75, -0.4, 0.4, 0.75].pick_random()
	var side: float = 1.0
	if spot.how == How.CORNER:
		side = -signf(Vector3.UP.cross(spot.across).dot(spot.along))
	tilt = lerpf(tilt, _lean_to * side * smoothstep(0.1, 0.8, show), 1.0 - exp(-1.5 * delta))
	_collide(show > 0.3)


## Its head can be shot, and it is a long way from the rest of it.
func _collide(yes: bool) -> void:
	if _col == null:
		_col = CollisionShape3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 2.3
		_col.shape = ball
		b.add_child(_col)
	_col.disabled = not yes
	if yes:
		_col.global_position = b._head.global_transform * Vector3(0.0, 0.6, 0.2)


## Kept to its own side of the wall.
func keep_out(p: Vector3) -> Vector3:
	if spot.how == How.STANDS:
		return p
	var m: float = (p - spot.c).dot(spot.across)
	if m > -(HALF + 1.4):
		p += spot.across * (-(HALF + 1.4) - m)
	p.x = clampf(p.x, -38.6, 38.6)
	return p


# ---------------------------------------------------------------- hands
## Too smooth, and there is nothing it could be doing it to.
func sway() -> float:
	return 0.05 * sin(_t * 0.62) if on and spot.how == How.STANDS else 0.0


## Which way the loose ends of it drift: out past the edge, before the rest of it.
func drift() -> Vector3:
	if not on:
		return Vector3.ZERO
	if spot.how == How.STANDS:
		return spot.along * 0.55
	return out() * 0.75 + spot.across * 0.15


## How much of hand `i` has hold of the edge.
func grip(i: int) -> float:
	if not on or spot.how == How.CORNER and i != _near():
		return 0.0
	return smoothstep(0.0, 1.0, grips)


func _near() -> int:
	return 1 if Basis(Vector3.UP, _facing()).x.dot(spot.across) > 0.0 else 0


## Out past the edge, from behind it.
func out() -> Vector3:
	return spot.along if spot.how == How.CORNER else Vector3.UP


func palm(i: int) -> Vector3:
	if spot.how == How.STANDS:
		# Held up either side of it, open. Not a wave. Not anything.
		var arm: Node3D = b._arm_l if i == 0 else b._arm_r
		return arm.global_position + Basis(Vector3.UP, _facing()).x * (-5.2 if i == 0 else 5.2) + spot.across * 4.0 + Vector3.UP * (-0.8 if i == 0 else 0.6)
	if spot.how == How.CORNER:
		return spot.c + spot.along * (spot.half + 0.25) - spot.across * (HALF + 0.7) + Vector3.UP * 5.0
	var right: Vector3 = Basis(Vector3.UP, _facing()).x
	return spot.c + spot.along * spot.n - spot.across * (HALF + 0.7) + right * (-5.7 if i == 0 else 5.7) + Vector3.UP * (Vaults.HEIGHT + 0.95)


## Across the edge, and the last joint hooked down the side you can see.
func curl(chains: Array, k: float) -> void:
	var u: Vector3 = out()
	var a: Vector3 = spot.across
	for f in chains.size():
		var chain: Array = chains[f]
		# One after another, they let go and take hold again.
		var tap: float = pow(maxf(sin(_t * 1.1 - float(f) * 0.55), 0.0), 24.0) if show > 0.5 else 0.0
		var hold: float = smoothstep(0.15 + 0.12 * float(f), 0.55 + 0.12 * float(f), grips)
		var ways: Array[Vector3] = [a + u * (0.16 + 0.10 * tap), a + u * (-0.10 + 0.25 * tap), a * lerpf(0.02, 0.9, tap) - u]
		if spot.how == How.STANDS:
			var fan: float = 0.05 * float(f)
			ways = [u + a * 0.10, u + a * (0.22 + fan), u + a * (0.45 + fan)]
		elif f == 4:
			ways = [a * 0.4 - u * 0.5, a * 0.3 - u, a * 0.5 - u]
		for j in 3:
			var node: Node3D = chain[j]
			var d: Vector3 = (node.get_parent() as Node3D).global_basis.orthonormalized().inverse() * ways[j].normalized()
			node.rotation.x = lerp_angle(node.rotation.x, lerpf(-0.25, atan2(-d.z, -d.y), hold), k)


# ---------------------------------------------------------------- what it leaves behind
## Fresh marks round the end of a wall, and a cabinet door still swinging. It has been here.
func leave_marks(s: Dictionary, secs: float, door: bool) -> void:
	var e: Vector3 = edge(s)
	var up := Vector3.UP
	if s.how == How.CORNER:
		b.gouge_on(Transform3D(Basis(up.cross(s.along).normalized(), s.along, up).orthonormalized(), e + s.along * 0.1 + up * randf_range(3.0, 4.6)), secs)
		b.gouge_on(Transform3D(Basis(up.cross(s.across).normalized(), s.across, up).orthonormalized(), e - s.along * 1.7 + s.across * HALF + up * randf_range(2.4, 5.0)), secs)
	else:
		for d: float in [-3.6, 3.8]:
			b.gouge_on(Transform3D(Basis(up.cross(s.across).normalized(), s.across, up).orthonormalized(), e + s.along * d + s.across * HALF + up * (Vaults.HEIGHT - 2.6)), secs)
	if door:
		_hang_door(e - s.along * (2.2 if s.how == How.CORNER else 0.0) + s.across * (HALF + 0.1), s)


func _hang_door(at: Vector3, s: Dictionary) -> void:
	if _door == null:
		_door = Node3D.new()
		_door.top_level = true
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.05, 2.9, 0.07)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.17, 0.18, 0.20)
		mat.metallic = 0.7
		mat.roughness = 0.42
		box.material = mat
		m.mesh = box
		m.position = Vector3(0.53, 1.68, 0.0)
		_door.add_child(m)
		var bar := MeshInstance3D.new()
		var rod := BoxMesh.new()
		rod.size = Vector3(0.05, 0.7, 0.10)
		rod.material = mat
		bar.mesh = rod
		bar.position = Vector3(0.94, 1.7, 0.06)
		_door.add_child(bar)
		b.add_child(_door)
	# Hinged on the side the end of the wall is.
	_door_way = 1.0 if Vector3.UP.cross(s.across).dot(s.along) > 0.0 else -1.0
	_door.global_transform = Transform3D(Basis(Vector3.UP.cross(s.across).normalized(), Vector3.UP, s.across).orthonormalized(), at)
	_door_t = 0.0


## The door goes on swinging whatever it is doing.
func swing(delta: float) -> void:
	if _door == null or _door_t > 14.0 or spot.is_empty():
		return
	var was: float = sin(_door_t * 2.1)
	_door_t += delta
	var face: float = _door.global_position.y
	var m: Node3D = _door.get_child(0)
	var a: float = -0.75 - 0.55 * exp(-_door_t * 0.22) * sin(_door_t * 2.1)
	m.transform = Transform3D(Basis(Vector3.UP, a), Vector3(0.0, 1.68 + face, 0.0) + Basis(Vector3.UP, a) * Vector3(0.53, 0.0, 0.0))
	var bar: Node3D = _door.get_child(1)
	bar.transform = Transform3D(Basis(Vector3.UP, a), Vector3(0.0, 1.7 + face, 0.0) + Basis(Vector3.UP, a) * Vector3(0.94, 0.0, 0.06))
	if was < 0.0 and sin(_door_t * 2.1) >= 0.0 and _door_t < 9.0:
		b.thump(&"groan", _door.global_position + Vector3.UP * 1.7, -6.0 - _door_t, 1.7)
