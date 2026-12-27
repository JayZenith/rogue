extends RefCounted
## The hardened rack walls: two cabinets thick, four high, framed in steel.
## Nothing in the fight breaks them. They stop bullets, the laser and the blast,
## cut the hall into lanes with blind corners, and the Warden goes over the top.

const TIERS: int = 4 ## his highest jump, held all the way down, just gets him up there
const HEIGHT: float = 3.17 * TIERS + 0.39
const HALF: float = 1.55 # half the thickness
## Footprints on the floor: x, z, size along x, size along z.
const WALLS: Array[Rect2] = [
	# Either side of the nave, broken by staggered openings.
	Rect2(-14.55, -41.0, 3.1, 18.0), Rect2(-14.55, -11.5, 3.1, 19.5), Rect2(-14.55, 19.0, 3.1, 25.5),
	Rect2(11.45, -34.0, 3.1, 18.0), Rect2(11.45, -4.0, 3.1, 19.5), Rect2(11.45, 27.0, 3.1, 24.0),
	# The outer lanes.
	Rect2(-29.05, -32.0, 3.1, 24.0), Rect2(-29.05, 5.0, 3.1, 25.5),
	Rect2(25.95, -48.0, 3.1, 21.0), Rect2(25.95, -16.0, 3.1, 22.5), Rect2(25.95, 18.0, 3.1, 22.5),
	# Baffles across the nave: the core cannot be seen from the door.
	Rect2(-11.45, 33.0, 13.5, 3.1), Rect2(-2.05, 9.5, 13.5, 3.1),
	# Dead ends out in the dark.
	Rect2(-40.0, -9.0, 10.5, 3.1), Rect2(29.5, 8.0, 10.5, 3.1),
]


static func gap(r: Rect2, x: float, z: float) -> float:
	return Vector2(maxf(maxf(r.position.x - x, x - r.end.x), 0.0), maxf(maxf(r.position.y - z, z - r.end.y), 0.0)).length()


## Distance from a point on the floor to the nearest wall.
static func nearest(x: float, z: float) -> float:
	var best: float = 1000.0
	for r in WALLS:
		best = minf(best, gap(r, x, z))
	return best


## The pillars still standing: x, z. Each one keeps itself in here (destructible_obstacle.gd). Only the Warden's own hands bring one down.
static var posts: Array[Vector2] = []
const POST: float = 1.0 # half of one, about


## Is one of them in the way.
static func post_between(a: Vector3, b: Vector3, wide: float = POST) -> bool:
	for q in posts:
		if Geometry2D.get_closest_point_to_segment(q, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(q) < wide:
			return true
	return false


## Walls and pillars both.
static func covered(a: Vector3, b: Vector3) -> bool:
	return blocked(a, b) or post_between(a, b)


## The same place, moved so it is at least `r` from every one of them.
static func off_posts(p: Vector3, r: float) -> Vector3:
	for q in posts:
		var d := Vector2(p.x - q.x, p.z - q.y)
		if d.length() < r:
			d = (d.normalized() if d.length() > 0.01 else Vector2(-signf(q.x), 0.0)) * r
			p = Vector3(q.x + d.x, p.y, q.y + d.y)
	return p


## Going this way from here, round them instead of into them.
static func round_posts(p: Vector3, v: Vector3, r: float) -> Vector3:
	for q in posts:
		var to := Vector3(q.x - p.x, 0.0, q.y - p.z)
		var d: float = to.length()
		if d > r + 2.5 or d < 0.01 or v.dot(to) <= 0.0:
			continue
		var n: Vector3 = to / d
		var into: float = v.dot(n)
		var along := Vector3(-n.z, 0.0, n.x)
		var k: float = smoothstep(r + 2.5, r, d)
		v += (along * (1.0 if v.dot(along) >= 0.0 else -1.0) * 0.9 - n) * into * k
	return v


## The nearest place on top of a wall, if this is hard up against one.
static func grip(p: Vector3, near: float) -> Vector3:
	for r in WALLS:
		var d: float = gap(r, p.x, p.z)
		if d > 0.0 and d < near:
			var c: Rect2 = r.grow(-0.75)
			return Vector3(clampf(p.x, c.position.x, c.end.x), p.y, clampf(p.z, c.position.y, c.end.y))
	return p


## Where something put down at x, z would come to rest.
static func top(x: float, z: float) -> float:
	return HEIGHT * smoothstep(0.7, 0.0, nearest(x, z))


static func _box(r: Rect2) -> AABB:
	return AABB(Vector3(r.position.x, 0.0, r.position.y), Vector3(r.size.x, HEIGHT, r.size.y))


static func blocked(a: Vector3, b: Vector3) -> bool:
	for r in WALLS:
		if _box(r).intersects_segment(a, b) != null:
			return true
	return false


## How far a ray gets. Walls it starts inside do not count.
static func reach(from: Vector3, dir: Vector3, far: float) -> float:
	for r in WALLS:
		var box: AABB = _box(r)
		if box.has_point(from):
			continue
		var hit: Variant = box.intersects_segment(from, from + dir * far)
		if hit != null:
			far = minf(far, from.distance_to(hit))
	for q in posts:
		var to := Vector2(q.x - from.x, q.y - from.z)
		var along: float = to.dot(Vector2(dir.x, dir.z))
		var aside: float = absf(to.cross(Vector2(dir.x, dir.z)))
		if along > POST and aside < POST:
			far = minf(far, along - sqrt(POST * POST - aside * aside))
	return far


## Somewhere out of the player's sight: behind a wall, or lying along the top of one.
static func hiding_place(player: Vector3, near: float, far: float) -> Vector3:
	var spots: Array[Vector3] = []
	for r in WALLS:
		for k in 3:
			var on := Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y))
			var mid: Vector2 = r.get_center()
			var p: Vector2 = on
			if k > 0:
				# The far side of it, hard up against the steel.
				if r.size.x < r.size.y:
					p.x = mid.x + (r.size.x * 0.5 + 6.0) * (1.0 if player.x < mid.x else -1.0)
				else:
					p.y = mid.y + (r.size.y * 0.5 + 6.0) * (1.0 if player.z < mid.y else -1.0)
			var d: float = p.distance_to(Vector2(player.x, player.z))
			if d > near and d < far and absf(p.x) < 35.0 and absf(p.y) < 60.0:
				spots.append(Vector3(p.x, 0.0, p.y))
	return spots.pick_random() if not spots.is_empty() else Vector3.INF


## Collision, shadow and dressing. Returns the body.
static func build(hall: Node3D, rack: Material, steel: Material, trim: Material, hazard: Material, lamp: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Vaults"
	body.collision_layer = 1
	body.collision_mask = 0
	var bay := BoxMesh.new()
	bay.size = Vector3(1.5, 3.1, 1.08)
	bay.material = rack
	var bays: Array = []
	for r in WALLS:
		var c := Vector3(r.get_center().x, HEIGHT * 0.5, r.get_center().y)
		var size := Vector3(r.size.x, HEIGHT, r.size.y)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size + Vector3.UP * 0.2 # he stands on the pipes along the top, not in them
		shape.shape = box
		shape.position = c + Vector3.UP * 0.1
		body.add_child(shape)
		# One solid block for the lamp to throw a shadow from.
		var block := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size - Vector3(0.12, 0.05, 0.12)
		block.mesh = bm
		block.position = c
		block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		body.add_child(block)
		var long: bool = r.size.y > r.size.x
		var run: float = maxf(r.size.x, r.size.y)
		var turn := Basis.IDENTITY if long else Basis(Vector3.UP, PI * 0.5)
		var base := Vector3(c.x, 0.0, c.z)
		var n: int = int(run / 1.14)
		for i in n:
			var s: float = (float(i) + 0.5) * run / float(n) - run * 0.5
			for tier in TIERS:
				for side in [-0.76, 0.76]:
					bays.append(Transform3D(turn, base + turn * Vector3(side, 0.2 + 1.55 + 3.17 * float(tier), s)))
		var put := func(sz: Vector3, at: Vector3, m: Material) -> void:
			hall.call(&"_queue_static_box", sz if long else Vector3(sz.z, sz.y, sz.x), base + turn * at, m)
		# Frame: uprights, belts, a plate over the top, a kick plate.
		var posts: int = maxi(2, int(round(run / 4.6)))
		for i in posts + 1:
			var s: float = clampf(run * float(i) / float(posts) - run * 0.5, -run * 0.5 + 0.14, run * 0.5 - 0.14)
			for side in [-1.0, 1.0]:
				put.call(Vector3(0.16, HEIGHT, 0.28), Vector3(side * (HALF + 0.02), HEIGHT * 0.5, s), steel)
				put.call(Vector3(0.20, 1.1, 0.30), Vector3(side * (HALF + 0.03), 0.75, s), hazard)
		for side in [-1.0, 1.0]:
			for tier in range(1, TIERS):
				put.call(Vector3(0.12, 0.17, run), Vector3(side * (HALF + 0.01), 0.16 + 3.17 * float(tier), 0.0), steel)
			put.call(Vector3(0.14, 0.2, run), Vector3(side * (HALF + 0.01), 0.10, 0.0), trim)
			# End plates close the cabinets off.
			put.call(Vector3(3.1, HEIGHT - 0.1, 0.10), Vector3(0.0, HEIGHT * 0.5, side * (run * 0.5 + 0.02)), steel)
			put.call(Vector3(0.10, HEIGHT - 4.7, 0.05), Vector3(0.0, HEIGHT * 0.5 - 0.35, side * (run * 0.5 + 0.09)), lamp)
			put.call(Vector3(3.14, 0.35, 0.05), Vector3(0.0, 1.35, side * (run * 0.5 + 0.08)), hazard)
		put.call(Vector3(3.3, 0.14, run + 0.2), Vector3(0.0, HEIGHT - 0.07, 0.0), trim)
		for k in 3:
			put.call(Vector3(0.22 + 0.1 * float(k % 2), 0.22, run), Vector3(-0.8 + 0.75 * float(k), HEIGHT + 0.10, 0.0), steel)
	hall.add_child(body)
	var mmi: MultiMeshInstance3D = hall.call(&"_add_multimesh", bay, bays, false, AABB(), "VaultBays")
	mmi.name = "VaultBays"
	return body
