extends RefCounted
## What the Warden's body knows about the room. Where a hand or a foot can be
## put down, how high it has to ride to get over something, which way round a
## thing to go, and which way an elbow has to turn to stay out of it.

const Vaults = preload("res://datacenter/vaults.gd")

const TOP: float = Vaults.HEIGHT + 0.22 ## of a rack wall, with what is bolted along it
const SIDE: float = 40.2 ## the hall's own walls
const POST: float = 0.72
const MOUTH: float = 8.6 ## of the shaft
const RIDE: float = TOP + 1.28 ## how high the middle of it goes over a rack wall
const LIMB: float = 1.35
const WIDE: float = 5.8 ## from the middle of it to the outside of a tucked shoulder, and a pillar's half
const PALM: float = 2.3 ## it stands on its fingertips
const CELL: float = 2.0
const LONG: float = preload("res://datacenter/boss_sculpt.gd").LONG

enum Way { STRAIGHT, OVER, ROUND }

var b: Node3D
var shaft: bool = false ## still coming up out of the floor
var mouth := Vector3.ZERO
var near: Array[AABB] = []
var posts: Array[Vector2] = []
var things: Array = [] ## what can be broken, close by

var hidden: bool = false ## there is something between it and him
var walls: bool = false ## and it is a rack wall
var cover_t: float = 0.0 ## how long there has been
var way: Way = Way.STRAIGHT
var _last_way: Way = Way.ROUND
var _grid: AStarGrid2D
var _posts_in: int = -1
var _path := PackedVector2Array()
var _path_cd: float = 0.0
var _round: float = 1.0
var _bump: float = 0.0
var _bump_cd: float = 0.0
var breaks: Array[float] = [] ## how long each one kept it off him


# ---------------------------------------------------------------- what is there
func look() -> void:
	near.clear()
	posts.clear()
	things.clear()
	if b.open:
		return
	var at: Vector3 = b.global_position
	for r in Vaults.WALLS:
		if Vaults.gap(r, at.x, at.z) < 24.0:
			near.append(AABB(Vector3(r.position.x, -1.0, r.position.y), Vector3(r.size.x, TOP + 1.0, r.size.y)))
	for q in Vaults.posts:
		if Vector2(at.x, at.z).distance_to(q) < 24.0:
			posts.append(q)
			near.append(AABB(Vector3(q.x - POST, -1.0, q.y - POST), Vector3(POST * 2.0, 60.0, POST * 2.0)))
	var hall: Node = b._get_effect_parent()
	if hall != null and hall.has_method(&"_grid_collect"):
		for o: Variant in hall.call(&"_grid_collect", floori((at.x - 13.0) / hall.GRID_CELL), floori((at.x + 13.0) / hall.GRID_CELL), floori((at.z - 13.0) / hall.GRID_CELL), floori((at.z + 13.0) / hall.GRID_CELL)):
			if is_instance_valid(o) and not o.is_destroyed() and o.kind != &"pillar":
				things.append(o)


## How far inside something a ball at `p` is. 0: clear of all of it.
func depth(p: Vector3, r: float, ignore_posts: bool = false) -> float:
	var d: float = 0.0
	if shaft:
		var off: float = Vector2(p.x - mouth.x, p.z - mouth.z).length()
		if p.y < 0.0:
			d = maxf(off + r - MOUTH, 0.0)
		elif off > MOUTH:
			d = maxf(r - p.y, 0.0)
		return d
	d = maxf(r - p.y, 0.0)
	if b.open:
		return d
	d += maxf(absf(p.x) + r - SIDE, 0.0)
	for box in near:
		if ignore_posts and box.size.x < 2.0:
			continue
		var q: AABB = box.grow(r)
		if q.has_point(p):
			d += minf(minf(p.x - q.position.x, q.end.x - p.x), minf(minf(p.z - q.position.z, q.end.z - p.z), q.end.y - p.y))
	return d


## The nearest place to `p` that a ball fits.
func clear(p: Vector3, r: float, ignore_posts: bool = false) -> Vector3:
	if shaft:
		return p
	if not b.open:
		p.x = clampf(p.x, -SIDE + r, SIDE - r)
		for box in near:
			if ignore_posts and box.size.x < 2.0:
				continue
			var q: AABB = box.grow(r)
			if not q.has_point(p):
				continue
			var xs: float = minf(p.x - q.position.x, q.end.x - p.x)
			var zs: float = minf(p.z - q.position.z, q.end.z - p.z)
			var up: float = q.end.y - p.y
			if up <= minf(xs, zs):
				p.y = q.end.y
			elif xs < zs:
				p.x = q.position.x if p.x - q.position.x < q.end.x - p.x else q.end.x
			else:
				p.z = q.position.z if p.z - q.position.z < q.end.z - p.z else q.end.z
	p.y = maxf(p.y, r)
	return p


## How high the thing under this spot is.
func surf(p: Vector3) -> float:
	return TOP if not b.open and Vaults.nearest(p.x, p.z) <= 0.0 else 0.0


## Somewhere near `p` that will take its weight: on the floor clear of
## everything, or properly on top of a rack wall.
func hold(p: Vector3, room: float) -> Vector3:
	if b.open:
		return p
	p.x = clampf(p.x, -SIDE + 1.6, SIDE - 1.6)
	p.z = clampf(p.z, -67.0, 67.0)
	p = Vaults.off_posts(p, 2.6)
	for r in Vaults.WALLS:
		var d: float = Vaults.gap(r, p.x, p.z)
		if d < room:
			var c: Rect2 = r.grow(-1.0)
			p = Vector3(clampf(p.x, c.position.x, c.end.x), p.y, clampf(p.z, c.position.y, c.end.y))
			break
	return p


## A palm goes where the talons in front of it have room too.
func span(p: Vector3, ahead: Vector3) -> Vector3:
	if b.open:
		return p
	var tip: Vector3 = p + ahead
	var fits: Vector3 = Vaults.off_posts(tip, 2.4)
	fits.x = clampf(fits.x, -SIDE + 1.0, SIDE - 1.0)
	return p + (fits - tip) * Vector3(1, 0, 1)


## How high the body has to be at `p`, facing `yaw`, for its belly and its chest to
## clear what is under them. The chest is a long way out in front.
func rise(p: Vector3, yaw: float, crawl: float) -> float:
	if b.open:
		return 0.0
	var f := Vector3(sin(yaw), 0.0, cos(yaw))
	var want: float = 0.0
	for k: Array in [[-1.5, RIDE], [2.5, RIDE - 0.8], [6.0 * crawl, RIDE - 2.6], [9.5 * crawl, RIDE - 4.4]]:
		var q: Vector3 = p + f * float(k[0])
		want = maxf(want, float(k[1]) * smoothstep(5.6, 1.9, Vaults.nearest(q.x, q.z)))
	return want * lerpf(0.35, 1.0, crawl)


## Room for all of it to come down in.
func landing(p: Vector3) -> Vector3:
	if b.open:
		return p
	for n in 3:
		p = Vaults.off_posts(p, b.POST_ROOM - 0.4)
		for r in Vaults.WALLS:
			var d: float = Vaults.gap(r, p.x, p.z)
			if d >= 5.2:
				continue
			var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.z, r.position.y, r.end.y))
			var away := Vector2(p.x, p.z) - q
			if away.length() < 0.05:
				away = Vector2(signf(p.x - r.get_center().x), 0.0) if r.size.x < r.size.y else Vector2(0.0, signf(p.z - r.get_center().y))
				q = Vector2(p.x, p.z) + away * (minf(r.size.x, r.size.y) * 0.5)
			q += away.normalized() * 5.2
			p = Vector3(q.x, p.y, q.y)
	p.x = clampf(p.x, -31.5, 31.5)
	p.z = clampf(p.z, -60.0, 60.0)
	return p


## How much higher than usual it has to jump from `a` to land on `c`.
func arch(a: Vector3, c: Vector3, bend: Vector3) -> float:
	var most: float = 0.0
	for i in range(1, 16):
		var k: float = float(i) / 16.0
		var p: Vector3 = a.lerp(c, k) + bend * sin(PI * k)
		var high: float = p.y + 5.0 * sin(PI * k) * (1.0 - k)
		var need: float = (TOP + 1.0 + 4.0 * sin(PI * k)) * smoothstep(6.5, 2.5, Vaults.nearest(p.x, p.z))
		if need > 0.01:
			most = maxf(most, (need - high) / (4.0 * k * (1.0 - k)))
	return minf(most, 14.0)


# ---------------------------------------------------------------- limbs
## Which way round to swing a knee or an elbow so that it is in nothing. `joint`
## gives where it would be for an angle.
func swivel(root: Vector3, end: Vector3, joint: Callable, was: float, ignore_posts: bool = false) -> float:
	var best: float = was
	var least: float = INF
	for a: float in [0.0, 0.4, -0.4, 0.85, -0.85, 1.35, -1.35, 1.9, -1.9, 2.5, -2.5]:
		var j: Vector3 = joint.call(a)
		var bad: float = 1.6 * depth(j, LIMB + 0.3, ignore_posts) + depth(root.lerp(j, 0.5), LIMB, ignore_posts) + depth(j.lerp(end, 0.35), LIMB, ignore_posts) + depth(j.lerp(end, 0.7), LIMB * 0.8, ignore_posts)
		bad += 0.14 * absf(a - was) + 0.10 * absf(a)
		if bad < least:
			least = bad
			best = a
	return best


## How little room there is beside a pillar for a shoulder. 0..1
func tight(p: Vector3) -> float:
	var t: float = 0.0
	for q in posts:
		t = maxf(t, smoothstep(4.6, 2.4, Vector2(p.x, p.z).distance_to(q)))
	return t


## Anything breakable that this part of it is pushing through gives way there and then.
func shove(from: Vector3, to: Vector3, wide: float, hard: float) -> void:
	for i in range(things.size() - 1, -1, -1):
		var o: Node3D = things[i]
		if not is_instance_valid(o) or o.call(&"is_destroyed"):
			things.remove_at(i)
			continue
		var box: AABB = o.call(&"get_aabb_world").grow(wide)
		var hit: Variant = from if box.has_point(from) else box.intersects_segment(from, to)
		if hit == null:
			continue
		var push: Vector3 = ((o.global_position - b.global_position) * Vector3(1, 0, 1)).normalized()
		o.call(&"destroy", hit as Vector3, push, hard)
		b.smashed += 1
		things.remove_at(i)
		bump()


## It has walked into something. It feels that.
func bump() -> void:
	if _bump_cd <= 0.0:
		_bump_cd = 1.3
		_bump = 0.45


# ---------------------------------------------------------------- getting to him
## Once a frame, while it is on its feet.
func tick(delta: float, him: Node3D) -> void:
	_bump = maxf(_bump - delta, 0.0)
	_bump_cd -= delta
	_path_cd -= delta
	if him == null or b.open:
		hidden = false
		return
	var me: Vector3 = b.global_position * Vector3(1, 0, 1)
	var you: Vector3 = him.global_position * Vector3(1, 0, 1)
	walls = Vaults.blocked(me + Vector3.UP * 1.5, you + Vector3.UP * 1.5)
	var now: bool = walls or Vaults.post_between(me, you, 0.9)
	if now and not hidden:
		_choose(me, you)
	elif hidden and not now:
		breaks.append(cover_t)
		if breaks.size() > 60:
			breaks.pop_front()
		way = Way.STRAIGHT
	cover_t = cover_t + delta if now else 0.0
	hidden = now
	if hidden and walls and way == Way.ROUND and _path_cd <= 0.0:
		_path_cd = 0.35
		_find(me, you)


## It has just lost sight of him. Never the same way twice running, if there is a choice.
func _choose(me: Vector3, you: Vector3) -> void:
	_round = 1.0 if randf() < 0.5 else -1.0
	way = Way.OVER
	if walls and _last_way == Way.OVER:
		_find(me, you)
		var far: float = 0.0
		for i in range(1, _path.size()):
			far += _path[i].distance_to(_path[i - 1])
		if _path.size() > 1 and far < 34.0:
			way = Way.ROUND
	if walls:
		_last_way = way


## It is busy with whatever is in the way, and he is safe behind it for this long and no longer.
func busy() -> bool:
	return hidden and cover_t < 3.0 and b._dread.mode not in b.DreadScript.ALONE


func _find(me: Vector3, you: Vector3) -> void:
	if _grid == null or _posts_in != Vaults.posts.size():
		_posts_in = Vaults.posts.size()
		_grid = AStarGrid2D.new()
		_grid.region = Rect2i(-17, -31, 35, 63)
		_grid.cell_size = Vector2(CELL, CELL)
		_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_grid.update()
		for x in range(-17, 18):
			for z in range(-31, 32):
				var p := Vector2(x, z) * CELL
				var by: float = Vaults.nearest(p.x, p.y)
				var post: float = 99.0
				for q in Vaults.posts:
					post = minf(post, q.distance_to(p))
				_grid.set_point_solid(Vector2i(x, z), by < 2.9 or post < 3.9)
				_grid.set_point_weight_scale(Vector2i(x, z), 1.0 + 1.5 * smoothstep(6.0, 3.0, by) + 2.0 * smoothstep(6.5, 4.0, post))
	var a: Vector2i = _open_cell(me)
	var c: Vector2i = _open_cell(you)
	_path = _grid.get_point_path(a, c, true)


func _open_cell(p: Vector3) -> Vector2i:
	var c := Vector2i(clampi(roundi(p.x / CELL), -17, 17), clampi(roundi(p.z / CELL), -31, 31))
	for r in 4:
		var best := c
		var least: float = INF
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				var q := Vector2i(clampi(c.x + x, -17, 17), clampi(c.y + z, -31, 31))
				if not _grid.is_point_solid(q):
					var d: float = (Vector2(q) * CELL).distance_to(Vector2(p.x, p.z))
					if d < least:
						least = d
						best = q
		if least < INF:
			return best
	return c


## The way to go from here, as a velocity, when there is something between them.
## `fast`: what it would have done on open floor.
func steer(fast: float) -> Vector3:
	var me: Vector3 = b.global_position * Vector3(1, 0, 1)
	var you: Vector3 = b.player.global_position * Vector3(1, 0, 1)
	var to: Vector3 = you - me
	# It has been kept waiting.
	fast *= 1.0 + 0.6 * smoothstep(1.6, 3.2, cover_t)
	if way == Way.ROUND and cover_t > 2.6 and to.length() < 16.0:
		way = Way.OVER
	if not walls:
		# Only a pillar. Round it, keeping its face to him.
		var side: Vector3 = to.normalized().cross(Vector3.UP) * _round
		return (side + to.normalized() * clampf((to.length() - 10.0) * 0.2, -0.6, 0.6)).normalized() * clampf(fast, 7.5, 13.0)
	if way == Way.ROUND and _path.size() > 1:
		var next := Vector3(_path[_path.size() - 1].x, 0.0, _path[_path.size() - 1].y)
		for i in range(_path.size() - 1, 0, -1):
			var p := Vector3(_path[i].x, 0.0, _path[i].y)
			if (p - me).length() < 9.0 or i == 1:
				next = p
				if not Vaults.blocked(me + Vector3.UP, p + Vector3.UP):
					break
		return ((next - me) * Vector3(1, 0, 1)).normalized() * clampf(fast, 10.5, 17.0)
	# Up, and over, and down on his side. Quick to it, and then it has to climb.
	var on_it: float = smoothstep(7.5, 4.5, Vaults.nearest(me.x, me.z))
	return to.normalized() * lerpf(clampf(fast, 9.0, 17.0), 7.4 + 3.0 * smoothstep(1.8, 3.2, cover_t), on_it)


## Everything that is solid pushes back: on the middle of it, and on the chest and head out in front.
func shoulder(v: Vector3, yaw: float, crawl: float, delta: float) -> Vector3:
	if b.open:
		return v
	if _bump > 0.0:
		v *= 0.35
	var me: Vector3 = b.global_position
	var f := Vector3(sin(yaw), 0.0, cos(yaw))
	var tip: Vector3 = me + f * (1.0 + 9.0 * crawl)
	var push := Vector3.ZERO
	for q in posts:
		var c: Vector2 = Geometry2D.get_closest_point_to_segment(q, Vector2(me.x, me.z), Vector2(tip.x, tip.z))
		var away: Vector2 = c - q
		var d: float = away.length()
		if d < WIDE:
			if d < 0.05:
				away = Vector2(f.z, -f.x)
			away = away.normalized() * (WIDE - d) * 4.0
			push += Vector3(away.x, 0.0, away.y)
	push = push.limit_length(9.0)
	if push.length() > 0.01:
		# What it is pushed by, it stops pressing against.
		var n: Vector3 = push.normalized()
		v -= n * minf(v.dot(n), 0.0) * clampf(push.length() / 3.0, 0.0, 1.0)
	v += push
	# Facing the side of the hall, it needs the length of itself.
	var s: float = signf(me.x)
	var most: float = 32.5 - 6.5 * crawl * maxf(f.x * s, 0.0)
	var over: float = absf(me.x) - most
	if over > -1.5:
		if v.x * s > 0.0:
			v.x *= clampf(-over / 1.5, 0.0, 1.0)
		if over > 0.0:
			v.x -= s * minf(over * 4.0, 9.0)
	return v


## Turning, its head would go through a pillar: it does not turn any further that way.
func turn(from: float, to: float, crawl: float) -> float:
	if b.open or crawl < 0.3:
		return to
	var me := Vector2(b.global_position.x, b.global_position.z)
	for q in posts:
		if me.distance_to(q) > 13.5:
			continue
		var d := func(y: float) -> float: return Geometry2D.get_closest_point_to_segment(q, me, me + Vector2(sin(y), cos(y)) * (1.0 + 9.0 * crawl)).distance_to(q)
		var now: float = d.call(to)
		if now < 4.9 and now < float(d.call(from)):
			return from
	return to


# ---------------------------------------------------------------- hands
func _shut(from: Vector3, way_: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var c := Vector2(from.x + way_.x, from.z + way_.z)
	for q in posts:
		if a.distance_to(q) < 9.0 and Geometry2D.get_closest_point_to_segment(q, a, c).distance_to(q) < POST + 0.5:
			return true
	return from.y < TOP + 0.5 and not b.open and (absf(c.x) > SIDE and not b._walled or Vaults.nearest(c.x, c.y) < 0.2)


## Fingers down on whatever the hand is over. `n`: up from it. `o`: a place on it.
func fingers(chains: Array, out: Vector3, inside: Vector3, o: Vector3, n: Vector3, k: float) -> void:
	for f in chains.size():
		var chain: Array = chains[f]
		var base: Node3D = chain[0]
		var big: float = base.global_basis.get_scale().y
		var high: float = (base.global_position - o).dot(n)
		var sure: float = 1.0 - smoothstep(5.0, 8.0, high)
		if sure <= 0.0:
			continue
		var thumb: bool = f == 4
		var lens: Array[float] = [0.85 * LONG, 0.75 * LONG, 1.2 * LONG]
		if not thumb:
			lens = [(1.35 - 0.10 * absf(float(f) - 1.5)) * LONG, 1.15 * LONG, 1.70 * LONG]
		var claw: float = smoothstep(1.2, 2.1, high)
		var ends: Array[float] = [high + lerpf(0.05, 0.30, claw) * lens[0] * big, lerpf(0.55, 0.80 * lens[2] * big, claw), 0.10]
		ends[1] = maxf(ends[1], ends[0] - lens[1] * big * 0.97)
		var toward: Vector3 = (inside if thumb else out)
		# No room in front of it: it hooks back under the palm.
		var up: Basis = (base.get_parent() as Node3D).global_basis.orthonormalized()
		var flat: Vector3 = up * Vector3(cos(base.rotation.z), sin(base.rotation.z), 0.0)
		var along: Vector3 = toward - flat * toward.dot(flat)
		if not shaft and _shut(base.global_position, along.normalized() * (lens[0] + lens[1] + lens[2] * 0.6) * big):
			toward = -toward
		for j in 3:
			var node: Node3D = chain[j]
			var p: Basis = (node.get_parent() as Node3D).global_basis.orthonormalized()
			var rise_: float = clampf((ends[j] - (node.global_position - o).dot(n)) / (lens[j] * big), -0.999, 0.999)
			var vx: float = sin(node.rotation.z)
			var vy: float = -cos(node.rotation.z)
			var c: float = n.dot(p.y)
			var s: float = n.dot(p.z)
			var r: float = maxf(sqrt(c * c + s * s), 0.05)
			var mid: float = atan2(s, c)
			var open: float = acos(clampf((rise_ - n.dot(p.x) * vx) / vy / r, -1.0, 1.0))
			var best: float = mid
			var most: float = -INF
			for t: float in [mid + open, mid - open]:
				var score: float = (p * Vector3(vx, vy * cos(t), vy * sin(t))).dot(toward)
				if score > most:
					most = score
					best = t
			node.rotation.x = lerp_angle(node.rotation.x, best, k * sure)
