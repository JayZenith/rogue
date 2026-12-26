extends StaticBody3D
## Destructible datacenter structure: data rack unit, structural pillar or cover crate.
## Solid on collision layer 1 so the player, the giant robot and bullets all collide
## with it until destroyed. Any bullet hit (`hit()` RPC) or damage fully destroys the
## structure: colliders are disabled immediately and the visuals are replaced by real
## RigidBody3D debris chunks (layer 0 / mask 1: invisible to gameplay, colliding with
## the static world) that topple / crumble / burst directionally, then settle and fade.

signal destroyed(obstacle: Node3D)

const GROUP: StringName = &"destructible_obstacles"
const KIND_RACK: StringName = &"rack"
const KIND_PILLAR: StringName = &"pillar"
const Vaults = preload("res://datacenter/vaults.gd")
## Pillars hold the roof up. Nothing brings one down but the Warden pulling it out, or swinging one into another.
static var pillars_give: bool = false
const KIND_CRATE: StringName = &"crate"
const HIT_DAMAGE: float = 1.0
const COLLISION_LAYER: int = 1
const RACK_BAY_LENGTH: float = 1.5
const CHUNK_LIFE_PILLAR: float = 6.0
const CHUNK_LIFE_RACK: float = 5.0
const CHUNK_LIFE_CRATE: float = 4.2
const MAX_CHUNK_HORIZONTAL_SPEED: float = 12.5

static var _shared_built: bool = false
static var _explosion_stream: AudioStream
static var _mats: Dictionary = {}
static var _mesh_cache: Dictionary = {}
static var _shape_cache: Dictionary = {}
static var _physics_mat: PhysicsMaterial
static var _last_audio_cue_ms: int = -1000

var kind: StringName = KIND_RACK
var max_hp: float = 5.0
var hp: float = 5.0
var hits_taken: int = 0
## World-space horizontal hint for the direction the structure topples in
## (toward the aisle); also used as the fallback push direction.
var topple_dir: Vector3 = Vector3.ZERO

var _cut: float = INF ## a pillar: nothing above this is ours any more
var _coarse_fragments := false
var _destroyed: bool = false
var _visual_root: Node3D = null
var _shape_nodes: Array[CollisionShape3D] = []
var _aabb_min: Vector3 = Vector3.ZERO
var _aabb_max: Vector3 = Vector3.ZERO
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _mm_visuals: Array[Dictionary] = []
## Spatial-query stamp (owned by datacenter's grid query) and static caches.
var _last_query_id: int = 0
var _inv_xform: Transform3D = Transform3D.IDENTITY
var _inv_xform_valid: bool = false
var _world_aabb: AABB = AABB()
var _world_aabb_valid: bool = false


## Must be called before adding the node to the tree.
## `shape_defs` is an Array of [size: Vector3, local_center: Vector3] pairs.
## The body origin is at the base center on the floor.
func configure(p_kind: StringName, p_max_hp: float, ground_pos: Vector3, rot_y: float, shape_defs: Array, p_topple_dir: Vector3 = Vector3.ZERO) -> void:
	kind = p_kind
	max_hp = maxf(p_max_hp, 0.01)
	hp = max_hp
	topple_dir = p_topple_dir
	position = ground_pos
	rotation = Vector3(0.0, rot_y, 0.0)
	collision_layer = COLLISION_LAYER
	collision_mask = 0
	_rng.seed = int(absf(ground_pos.x * 7919.0 + ground_pos.z * 104729.0 + float(hash(kind)) * 31.0)) + 17

	var first: bool = true
	for def in shape_defs:
		var size: Vector3 = def[0]
		var local_center: Vector3 = def[1]
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		cs.position = local_center
		add_child(cs)
		_shape_nodes.append(cs)
		var lo: Vector3 = local_center - size * 0.5
		var hi: Vector3 = local_center + size * 0.5
		if first:
			_aabb_min = lo
			_aabb_max = hi
			first = false
		else:
			_aabb_min = Vector3(minf(_aabb_min.x, lo.x), minf(_aabb_min.y, lo.y), minf(_aabb_min.z, lo.z))
			_aabb_max = Vector3(maxf(_aabb_max.x, hi.x), maxf(_aabb_max.y, hi.y), maxf(_aabb_max.z, hi.z))
	if first:
		_aabb_max = Vector3(1.0, 1.0, 1.0)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualPivot"
	add_child(_visual_root)


func _ready() -> void:
	if not is_in_group(GROUP):
		add_to_group(GROUP)
	collision_layer = COLLISION_LAYER
	collision_mask = 0
	_post(true)


## Keep cached inverse transform / world AABB correct if the body is ever moved.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_inv_xform_valid = false
		_world_aabb_valid = false


## Visual children (meshes / lights) are added under this pivot, in local
## coordinates where the origin is the base center on the floor.
func get_visual_root() -> Node3D:
	return _visual_root


## Registers batched MultiMesh visuals (index list into a shared hall-wide
## MultiMeshInstance3D) so destroying this obstacle can clear just its pieces.
func register_multimesh_visual(mmi: MultiMeshInstance3D, indices: Array) -> void:
	if mmi == null or not is_instance_valid(mmi):
		return
	_mm_visuals.append({"mmi": mmi, "indices": indices})


func _clear_multimesh_visuals() -> void:
	if _mm_visuals.is_empty():
		return
	var hidden := Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -200.0, 0.0))
	for entry in _mm_visuals:
		var mmi: MultiMeshInstance3D = entry.get("mmi")
		if mmi == null or not is_instance_valid(mmi):
			continue
		var mm: MultiMesh = mmi.multimesh
		if mm == null:
			continue
		var rid: RID = mm.get_rid()
		var were: Array = []
		for idx in entry.get("indices", []):
			were.append(RenderingServer.multimesh_instance_get_transform(rid, int(idx)))
			RenderingServer.multimesh_instance_set_transform(rid, int(idx), hidden)
		entry["were"] = were


## Whole again, where it was: the fight starts over.
func stand_up() -> void:
	if not _destroyed:
		return
	_destroyed = false
	_post(true)
	hp = max_hp
	hits_taken = 0
	_cut = INF
	collision_layer = COLLISION_LAYER
	for s in _shape_nodes:
		s.set_deferred(&"disabled", false)
	_visual_root.visible = true
	for entry in _mm_visuals:
		var mmi: MultiMeshInstance3D = entry.get("mmi")
		if not is_instance_valid(mmi) or mmi.multimesh == null or not entry.has("were"):
			continue
		var idxs: Array = entry["indices"]
		for i in idxs.size():
			RenderingServer.multimesh_instance_set_transform(mmi.multimesh.get_rid(), int(idxs[i]), entry["were"][i])
		entry.erase("were")
	add_to_group(GROUP)


func is_destroyed() -> bool:
	return _destroyed


func get_health() -> float:
	return hp


func get_max_health() -> float:
	return max_hp


## World-space center of the collision bounds (used by FX and blast helpers).
func get_center_world() -> Vector3:
	return global_transform * ((_aabb_min + _aabb_max) * 0.5)


## Cached inverse world transform: obstacles are static after spawn, so bounds
## queries (laser sweep every tick, blasts) never need a matrix inversion.
func _inv() -> Transform3D:
	if not _inv_xform_valid:
		_inv_xform = global_transform.affine_inverse()
		_inv_xform_valid = true
	return _inv_xform


## World-space axis-aligned bounding box enclosing this structure's collision
## box (computed once on first query, then cached).
func get_aabb_world() -> AABB:
	if _world_aabb_valid:
		return _world_aabb
	var xf: Transform3D = global_transform
	var mn := Vector3(INF, INF, INF)
	var mx := Vector3(-INF, -INF, -INF)
	for i in 8:
		var corner := Vector3(
			_aabb_max.x if (i & 1) != 0 else _aabb_min.x,
			_aabb_max.y if (i & 2) != 0 else _aabb_min.y,
			_aabb_max.z if (i & 4) != 0 else _aabb_min.z)
		var w: Vector3 = xf * corner
		mn = Vector3(minf(mn.x, w.x), minf(mn.y, w.y), minf(mn.z, w.z))
		mx = Vector3(maxf(mx.x, w.x), maxf(mx.y, w.y), maxf(mx.z, w.z))
	_world_aabb = AABB(mn, mx - mn)
	_world_aabb_valid = true
	return _world_aabb


## Distance from a world point to this structure's collision box (0 when inside).
func distance_to_point(world_point: Vector3) -> float:
	var p: Vector3 = _inv() * world_point
	var c := Vector3(
		clampf(p.x, _aabb_min.x, _aabb_max.x),
		clampf(p.y, _aabb_min.y, _aabb_max.y),
		clampf(p.z, _aabb_min.z, _aabb_max.z))
	return p.distance_to(c)


## Exact minimum distance between the world-space segment a-b and this
## structure's oriented collision box (0 when they intersect).
func distance_to_segment(a: Vector3, b: Vector3) -> float:
	var inv: Transform3D = _inv()
	var la: Vector3 = inv * a
	var lb: Vector3 = inv * b
	return _segment_aabb_distance(la, lb, _aabb_min, _aabb_max)


## Fast boolean version of distance_to_segment(a, b) <= half_width with a cheap
## AABB reject first; used by the boss laser sweep every physics tick.
func intersects_segment(a: Vector3, b: Vector3, half_width: float) -> bool:
	var inv: Transform3D = _inv()
	var la: Vector3 = inv * a
	var lb: Vector3 = inv * b
	var hw: float = maxf(half_width, 0.0)
	var smin := Vector3(minf(la.x, lb.x) - hw, minf(la.y, lb.y) - hw, minf(la.z, lb.z) - hw)
	var smax := Vector3(maxf(la.x, lb.x) + hw, maxf(la.y, lb.y) + hw, maxf(la.z, lb.z) + hw)
	if smax.x < _aabb_min.x or smin.x > _aabb_max.x:
		return false
	if smax.y < _aabb_min.y or smin.y > _aabb_max.y:
		return false
	if smax.z < _aabb_min.z or smin.z > _aabb_max.z:
		return false
	return _segment_aabb_distance(la, lb, _aabb_min, _aabb_max) <= hw


# ---------------------------------------------------------------------------
# Damage / destruction API
# ---------------------------------------------------------------------------

## Called by bullets (`collider.hit.rpc()` in bullet.gd). Any bullet hit fully
## destroys the structure immediately.
@rpc("call_local")
func hit() -> void:
	if not multiplayer.is_server():
		return
	if _destroyed:
		return
	destroy(_surface_point(), Vector3.ZERO, 0.0)


## Any positive damage destroys the structure as well (boss blast fallback,
## tests, etc.). Returns nothing; `is_destroyed()` reports the result.
func take_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO) -> void:
	if _destroyed or amount <= 0.0 or _holds():
		return
	hits_taken += 1
	hp = maxf(0.0, hp - amount)
	var impact: Vector3 = hit_pos
	var dir := Vector3.ZERO
	if hit_pos != Vector3.ZERO:
		var c: Vector3 = get_center_world()
		dir = c - hit_pos
		dir.y = 0.0
	else:
		impact = _surface_point()
	destroy(impact, dir, clampf(amount * 0.45, 0.0, 10.0))


## The top half has been taken. What was under `cut` metres comes down.
func tear(cut: float, push: Vector3) -> void:
	_cut = cut
	destroy(global_position + Vector3.UP * cut * 0.7, push, 2.0)


func _holds() -> bool:
	return kind == KIND_PILLAR and _cut == INF and not pillars_give


func _exit_tree() -> void:
	_post(false)


## Everything that has to walk round it, or can hide behind it, asks Vaults.
func _post(up: bool) -> void:
	if kind != KIND_PILLAR:
		return
	var at := Vector2(global_position.x, global_position.z)
	Vaults.posts.erase(at)
	if up:
		Vaults.posts.append(at)


## Fully destroys this structure. `impact_point` is the bullet hit / blast
## origin / beam cut point, `impulse_dir` the directional push (world-space,
## horizontal part used), `force` the blast strength (0 = plain bullet hit).
func destroy(impact_point: Vector3 = Vector3.ZERO, impulse_dir: Vector3 = Vector3.ZERO, force: float = 0.0) -> void:
	if _destroyed or _holds():
		return
	_destroyed = true
	_post(false)
	hp = 0.0
	var center: Vector3 = get_center_world()
	var impact: Vector3 = impact_point if impact_point != Vector3.ZERO else _surface_point()
	var push: Vector3 = _resolve_push_dir(impact, impulse_dir)
	var power: float = force if force > 0.0 else 1.0
	var speed_k: float = clampf(sqrt(maxf(power, 0.25)), 0.5, 3.6)
	var xform: Transform3D = global_transform
	var extents: Vector3 = _aabb_max - _aabb_min

	_disable_collision()
	destroyed.emit(self)

	var parent: Node = _fx_parent()
	var field: Node = _get_debris_field()
	# FX first (uses our own transform / surface helpers while still alive) and
	# clears this unit's batched MultiMesh visuals.
	_spawn_destruction_fx(center, impact, extents, push, power, parent, field)

	# Replace the visuals with real physics debris.
	_clear_multimesh_visuals()
	if _visual_root != null:
		_visual_root.visible = false
	var chunk_parent: Node = field if field != null else parent
	_coarse_fragments = field != null and field.has_method(&"use_coarse_fragments") and field.use_coarse_fragments()
	match kind:
		KIND_PILLAR:
			_spawn_pillar_chunks(xform, push, impact, speed_k, chunk_parent, field)
		KIND_RACK:
			_spawn_rack_chunks(xform, push, impact, speed_k, chunk_parent, field)
		_:
			_spawn_crate_chunks(xform, push, impact, speed_k, chunk_parent, field)

	# Out of everybody's way, but kept: if he dies it stands here again. The
	# debris is owned by the debris field, not by us.
	remove_from_group(GROUP)


func _disable_collision() -> void:
	collision_layer = 0
	collision_mask = 0
	for s in _shape_nodes:
		if is_instance_valid(s):
			s.set_deferred(&"disabled", true)


func _resolve_push_dir(impact: Vector3, impulse_dir: Vector3) -> Vector3:
	var d := Vector3(impulse_dir.x, 0.0, impulse_dir.z)
	if d.length_squared() < 0.0001:
		var center: Vector3 = get_center_world()
		d = Vector3(center.x - impact.x, 0.0, center.z - impact.z)
	if d.length_squared() < 0.04:
		d = Vector3(topple_dir.x, 0.0, topple_dir.z)
	if d.length_squared() < 0.0001:
		var f: float = fposmod(sin(global_position.x * 12.9898 + global_position.z * 78.233) * 43758.5453, 1.0)
		var a: float = f * TAU
		d = Vector3(cos(a), 0.0, sin(a))
	return d.normalized()


# ---------------------------------------------------------------------------
# Geometry helpers (bounds / segment queries)
# ---------------------------------------------------------------------------

func _closest_point_world(world_point: Vector3) -> Vector3:
	var p: Vector3 = global_transform.affine_inverse() * world_point
	var c := Vector3(
		clampf(p.x, _aabb_min.x, _aabb_max.x),
		clampf(p.y, _aabb_min.y, _aabb_max.y),
		clampf(p.z, _aabb_min.z, _aabb_max.z))
	return global_transform * c


## A visible point on the structure's surface facing the hall / aisle, used for
## spark bursts when `hit()` has no explicit impact position.
func _surface_point() -> Vector3:
	var center_local: Vector3 = (_aabb_min + _aabb_max) * 0.5
	if topple_dir.length_squared() > 0.01:
		center_local.y = minf(center_local.y, 5.0)
		var ld: Vector3 = global_transform.basis.inverse() * topple_dir.normalized()
		ld.y = 0.0
		if ld.length_squared() > 0.001:
			ld = ld.normalized()
			var t: float = INF
			for axis in 3:
				if absf(ld[axis]) > 0.001:
					var half: float = (_aabb_max[axis] - _aabb_min[axis]) * 0.5
					t = minf(t, half / absf(ld[axis]))
			if t < INF:
				return global_transform * (center_local + ld * (t + 0.08))
	return global_transform * Vector3(center_local.x, _aabb_max.y, center_local.z)


static func _point_aabb_dist_sq(p: Vector3, mn: Vector3, mx: Vector3) -> float:
	var c := Vector3(
		clampf(p.x, mn.x, mx.x),
		clampf(p.y, mn.y, mx.y),
		clampf(p.z, mn.z, mx.z))
	return p.distance_squared_to(c)


static func _segment_segment_dist_sq(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var d1: Vector3 = q1 - p1
	var d2: Vector3 = q2 - p2
	var r: Vector3 = p1 - p2
	var a: float = d1.dot(d1)
	var e: float = d2.dot(d2)
	var f: float = d2.dot(r)
	var s: float = 0.0
	var t: float = 0.0
	if a <= 1e-9 and e <= 1e-9:
		return r.length_squared()
	if a <= 1e-9:
		s = 0.0
		t = clampf(f / e, 0.0, 1.0)
	else:
		var c: float = d1.dot(r)
		if e <= 1e-9:
			t = 0.0
			s = clampf(-c / a, 0.0, 1.0)
		else:
			var b: float = d1.dot(d2)
			var denom: float = a * e - b * b
			if denom > 1e-9:
				s = clampf((b * f - c * e) / denom, 0.0, 1.0)
			else:
				s = 0.0
			t = (b * s + f) / e
			if t < 0.0:
				t = 0.0
				s = clampf(-c / a, 0.0, 1.0)
			elif t > 1.0:
				t = 1.0
				s = clampf((b - c) / a, 0.0, 1.0)
	var c1: Vector3 = p1 + d1 * s
	var c2: Vector3 = p2 + d2 * t
	return c1.distance_squared_to(c2)


## Exact distance between segment a-b and axis-aligned box mn..mx (in the box's
## local space). Returns 0 when the segment intersects the box.
static func _segment_aabb_distance(a: Vector3, b: Vector3, mn: Vector3, mx: Vector3) -> float:
	# 1) Slab test for segment/box intersection.
	var tmin: float = 0.0
	var tmax: float = 1.0
	var intersects: bool = true
	for axis in 3:
		var orig: float = a[axis]
		var dir: float = b[axis] - orig
		var lo: float = mn[axis]
		var hi: float = mx[axis]
		if absf(dir) < 1e-8:
			if orig < lo or orig > hi:
				intersects = false
				break
		else:
			var inv: float = 1.0 / dir
			var t1: float = (lo - orig) * inv
			var t2: float = (hi - orig) * inv
			if t1 > t2:
				var tmp: float = t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				intersects = false
				break
	if intersects:
		return 0.0
	# 2) Endpoints to box.
	var best_sq: float = minf(_point_aabb_dist_sq(a, mn, mx), _point_aabb_dist_sq(b, mn, mx))
	if best_sq <= 1e-10:
		return 0.0
	# 3) Segment to each of the 12 box edges.
	for axis in 3:
		var ax1: int = (axis + 1) % 3
		var ax2: int = (axis + 2) % 3
		for c1 in 2:
			for c2 in 2:
				var e0 := Vector3.ZERO
				var e1 := Vector3.ZERO
				e0[axis] = mn[axis]
				e1[axis] = mx[axis]
				e0[ax1] = mx[ax1] if c1 != 0 else mn[ax1]
				e1[ax1] = e0[ax1]
				e0[ax2] = mx[ax2] if c2 != 0 else mn[ax2]
				e1[ax2] = e0[ax2]
				var d_sq: float = _segment_segment_dist_sq(a, b, e0, e1)
				if d_sq < best_sq:
					best_sq = d_sq
					if best_sq <= 1e-10:
						return 0.0
	return sqrt(best_sq)


# ---------------------------------------------------------------------------
# Physics debris chunks
# ---------------------------------------------------------------------------

func _get_debris_field() -> Node:
	var p: Node = get_parent()
	if p != null and p.has_method(&"get_debris_field"):
		var f: Variant = p.call(&"get_debris_field")
		if f is Node and is_instance_valid(f):
			return f as Node
	return null


func _spawn_chunk_from_def(xform: Transform3D, def: Dictionary, push: Vector3, radial_origin: Vector3, speed_k: float, chunk_parent: Node, field: Node, dir_base: float, radial_base: float, up_base: float, life: float) -> void:
	var local_center: Vector3 = def["center"]
	var size: Vector3 = def["size"]
	var world_pos: Vector3 = xform * local_center
	var radial_r: Vector3 = world_pos - radial_origin
	radial_r.y = 0.0
	var radial: Vector3 = radial_r.normalized() if radial_r.length_squared() > 0.04 else push
	var d_boost: float = float(def.get("d_boost", 1.0))
	var jitter := Vector3(_rng.randf_range(-0.35, 0.35), 0.0, _rng.randf_range(-0.35, 0.35))

	# Horizontal launch velocity: directional topple/burst + radial scatter.
	var horizontal: Vector3 = push * (dir_base * d_boost * _rng.randf_range(0.82, 1.18)) + radial * (radial_base * _rng.randf_range(0.55, 1.3)) + jitter
	horizontal *= speed_k
	var h_speed: float = horizontal.length()
	if h_speed > MAX_CHUNK_HORIZONTAL_SPEED:
		horizontal = horizontal * (MAX_CHUNK_HORIZONTAL_SPEED / h_speed)
	var up_speed: float = float(def.get("up", 1.0)) * up_base * _rng.randf_range(0.75, 1.25) * clampf(speed_k, 0.7, 2.0)
	var lin_vel: Vector3 = horizontal + Vector3.UP * maxf(up_speed, 0.0)

	var spin_mag: float = float(def.get("spin", 2.5)) * _rng.randf_range(0.7, 1.3) * clampf(speed_k, 0.7, 2.0)
	var spin_axis := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
	if spin_axis.length_squared() < 0.01:
		spin_axis = Vector3.RIGHT
	var ang_vel: Vector3 = spin_axis.normalized() * spin_mag

	var extras: Array = def.get("extras", [])
	_create_chunk(chunk_parent, field, Transform3D(xform.basis, world_pos), size, def["mat"], float(def.get("mass", 40.0)), lin_vel, ang_vel, life, extras)


func _create_chunk(chunk_parent: Node, field: Node, world_xform: Transform3D, size: Vector3, mat_key: StringName, mass: float, lin_vel: Vector3, ang_vel: Vector3, life: float, extras: Array = []) -> RigidBody3D:
	_ensure_shared()
	# Reuse the oldest live chunk body when the debris budget is full: the node
	# and its Mesh/Shape/Detail children are re-configured in place instead of
	# allocating and freeing hundreds of nodes during big blasts. Recycled
	# bodies are still freed normally once their new lifetime runs out.
	var body: RigidBody3D = null
	if field != null and is_instance_valid(field) and field.has_method(&"acquire_chunk"):
		var acquired: Variant = field.call(&"acquire_chunk")
		if acquired is RigidBody3D and is_instance_valid(acquired):
			body = acquired as RigidBody3D
	if body == null:
		body = RigidBody3D.new()
		body.name = "DebrisChunk"
	# Gameplay-invisible: layer 0, collides only with static layer-1 world.
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = clampf(mass, 1.0, 600.0)
	body.gravity_scale = 1.0
	body.linear_damp = 0.12
	body.angular_damp = 0.4
	body.can_sleep = true
	body.continuous_cd = false
	body.contact_monitor = false
	body.physics_material_override = _physics_mat
	body.freeze = false
	body.scale = Vector3.ONE

	# Reuse existing child visuals/collision if this body is recycled.
	var mesh_mi: MeshInstance3D = null
	var cs: CollisionShape3D = null
	var detail_nodes: Array = []
	for ch in body.get_children():
		if ch is MeshInstance3D:
			if String(ch.name) == "Mesh":
				mesh_mi = ch
			elif String(ch.name).begins_with("Detail"):
				if not ch.is_queued_for_deletion():
					detail_nodes.append(ch)
		elif ch is CollisionShape3D:
			cs = ch
	if mesh_mi == null:
		mesh_mi = MeshInstance3D.new()
		mesh_mi.name = "Mesh"
		body.add_child(mesh_mi)
	mesh_mi.mesh = _get_box_mesh(size, mat_key)
	mesh_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if maxf(size.x, maxf(size.y, size.z)) >= 0.45 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_mi.transparency = 0.0
	mesh_mi.visible = true

	for i in extras.size():
		var ex: Array = extras[i]
		var em: MeshInstance3D = null
		if i < detail_nodes.size():
			em = detail_nodes[i]
		else:
			em = MeshInstance3D.new()
			em.name = "Detail%d" % i
			body.add_child(em)
			detail_nodes.append(em)
		em.mesh = _get_box_mesh(ex[0], ex[1])
		em.position = ex[2]
		em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		em.transparency = 0.0
		em.visible = true
	for i in range(extras.size(), detail_nodes.size()):
		var hidden_detail: MeshInstance3D = detail_nodes[i]
		hidden_detail.visible = false
		hidden_detail.transparency = 0.0

	if cs == null:
		cs = CollisionShape3D.new()
		cs.name = "Shape"
		body.add_child(cs)
	cs.shape = _get_box_shape(size * 0.96)
	cs.disabled = false

	if body.get_parent() == null:
		chunk_parent.add_child(body)
	body.global_transform = world_xform
	body.reset_physics_interpolation()
	body.linear_velocity = lin_vel
	body.angular_velocity = ang_vel
	body.sleeping = false
	if field != null and is_instance_valid(field) and field.has_method(&"add_chunk"):
		field.call(&"add_chunk", body, life)
	else:
		# Standalone fallback (no DebrisField owner): self-contained lifetime tween.
		var tw: Tween = body.create_tween()
		tw.tween_interval(life)
		tw.tween_callback(body.queue_free)
	return body


## Rack unit -> server-cabinet pieces (lower/upper cabinet + cable tray per bay).
func _spawn_rack_chunks(xform: Transform3D, push: Vector3, radial_origin: Vector3, speed_k: float, chunk_parent: Node, field: Node) -> int:
	var unit_len: float = _aabb_max.z - _aabb_min.z
	var bays: int = maxi(int(round(unit_len / RACK_BAY_LENGTH)), 1)
	if _coarse_fragments:
		bays = 1
	var bay_len: float = (unit_len / float(bays)) * 0.94
	var aisle_sign: float = signf(topple_dir.x) if absf(topple_dir.x) > 0.01 else -1.0
	var count: int = 0
	for b in bays:
		var zc: float = _aabb_min.z + (float(b) + 0.5) * (unit_len / float(bays))
		var glow: StringName = &"glow_cyan" if b % 2 == 0 else &"glow_amber"
		var defs: Array = [
			{
				"size": Vector3(1.42, 1.72, bay_len),
				"center": Vector3(0.0, 0.86, zc),
				"mat": &"rack_body" if b % 2 == 0 else &"rack_panel",
				"mass": 60.0,
				"d_boost": 0.75,
				"up": 0.35,
				"spin": 2.0,
				"extras": [
					[Vector3(0.06, 0.24, bay_len * 0.62), glow, Vector3(aisle_sign * 0.72, 0.32, 0.0)],
					[Vector3(0.05, 0.12, bay_len * 0.5), &"glow_amber", Vector3(aisle_sign * 0.72, -0.3, 0.0)],
				],
			},
			{
				"size": Vector3(1.42, 1.30, bay_len),
				"center": Vector3(0.0, 2.36, zc),
				"mat": &"rack_panel" if b % 2 == 0 else &"rack_body",
				"mass": 42.0,
				"d_boost": 1.45,
				"up": 0.85,
				"spin": 3.3,
				"extras": [
					[Vector3(0.06, 0.2, bay_len * 0.7), &"glow_cyan", Vector3(aisle_sign * 0.72, 0.05, 0.0)],
				],
			},
			{
				# Top ledger slab (the parkour walkway top) + its edge light.
				"size": Vector3(1.94, 0.28, bay_len * 0.97),
				"center": Vector3(0.0, 3.24, zc),
				"mat": &"pillar_shaft",
				"mass": 22.0,
				"d_boost": 2.15,
				"up": 1.35,
				"spin": 4.6,
				"extras": [
					[Vector3(0.04, 0.09, bay_len * 0.86), &"glow_cyan", Vector3(aisle_sign * 0.975, 0.0, 0.0)],
				],
			},
		]
		for def in defs:
			_spawn_chunk_from_def(xform, def, push, radial_origin, speed_k, chunk_parent, field, 2.3, 1.15, 1.1, CHUNK_LIFE_RACK)
			count += 1
	return count


## Pillar -> heavy base plinth + 7 shaft segments + top capital. Segments higher
## up are thrown further along the collapse direction so the tower topples like a
## felled chimney and scatters along the floor; the base stays as a broken stump.
func _spawn_pillar_chunks(xform: Transform3D, push: Vector3, radial_origin: Vector3, speed_k: float, chunk_parent: Node, field: Node) -> int:
	var h: float = _aabb_max.y
	var aisle_sign: float = signf(topple_dir.x) if absf(topple_dir.x) > 0.01 else 1.0
	var count: int = 0

	# Base plinth.
	_spawn_chunk_from_def(xform, {
		"size": Vector3(1.95, 1.1, 1.95),
		"center": Vector3(0.0, 0.55, 0.0),
		"mat": &"pillar_armor",
		"mass": 280.0,
		"d_boost": 0.22,
		"up": 0.2,
		"spin": 1.1,
	}, push, radial_origin, speed_k, chunk_parent, field, 1.9, 0.55, 0.9, CHUNK_LIFE_PILLAR)
	count += 1

	# Shaft segments.
	var seg_count: int = 3 if _coarse_fragments else 7
	var y0: float = 1.1
	# Capital sits flush under the ceiling (center h - 0.5, half height 0.4), so
	# the shaft pieces must reach its underside at h - 0.9 (works for any ceiling height).
	var y1: float = h - 0.9
	var seg_h: float = (y1 - y0) / float(seg_count)
	for i in seg_count:
		var cy: float = y0 + (float(i) + 0.5) * seg_h
		if cy > _cut:
			continue
		var extras: Array = []
		if i % 2 == 0 and _cut == INF:
			extras.append([Vector3(0.06, seg_h * 0.62, 0.26), &"glow_cyan" if i < 4 else &"glow_amber", Vector3(aisle_sign * 0.68, 0.0, 0.0)])
		# Horizontal launch speed ~ sqrt(height) so pieces land in a long line
		# downrange as they fall (classic toppling column silhouette).
		_spawn_chunk_from_def(xform, {
			"size": Vector3(1.3, seg_h * 0.985, 1.3),
			"center": Vector3(0.0, cy, 0.0),
			"mat": &"pillar_shaft" if i % 2 == 0 else &"pillar_dark",
			"mass": lerpf(155.0, 85.0, float(i) / float(seg_count - 1)),
			"d_boost": 0.18 + 0.95 * sqrt(cy),
			"up": 0.12,
			"spin": 0.75 + 2.2 * (cy / maxf(h, 1.0)),
			"extras": extras,
		}, push, radial_origin, speed_k, chunk_parent, field, 1.9, 0.55, 0.9, CHUNK_LIFE_PILLAR)
		count += 1

	# Top capital (flush with the shaft top / ceiling).
	var cap_cy: float = h - 0.5
	if cap_cy > _cut:
		return count
	_spawn_chunk_from_def(xform, {
		"size": Vector3(1.8, 0.8, 1.8),
		"center": Vector3(0.0, cap_cy, 0.0),
		"mat": &"pillar_armor",
		"mass": 120.0,
		"d_boost": 0.18 + 0.95 * sqrt(cap_cy),
		"up": 0.35,
		"spin": 3.1,
	}, push, radial_origin, speed_k, chunk_parent, field, 1.9, 0.55, 0.9, CHUNK_LIFE_PILLAR)
	count += 1
	return count


## Crate -> 2 heavy inner cores + 4 side panels + top lid burst outward.
func _spawn_crate_chunks(xform: Transform3D, push: Vector3, radial_origin: Vector3, speed_k: float, chunk_parent: Node, field: Node) -> int:
	var sx: float = _aabb_max.x - _aabb_min.x
	var sy: float = _aabb_max.y - _aabb_min.y
	var sz: float = _aabb_max.z - _aabb_min.z
	var hx: float = sx * 0.5
	var hz: float = sz * 0.5
	var cy: float = sy * 0.5
	var pt: float = 0.2
	var defs: Array = [
		# Heavy inner core blocks.
		{
			"size": Vector3(sx * 0.58, sy * 0.8, sz * 0.42),
			"center": Vector3(0.0, cy, hz * 0.36),
			"mat": &"crate_core", "mass": 52.0, "d_boost": 0.75, "up": 0.7, "spin": 2.2, "extras": [],
		},
		{
			"size": Vector3(sx * 0.58, sy * 0.8, sz * 0.42),
			"center": Vector3(0.0, cy, -hz * 0.36),
			"mat": &"crate_core", "mass": 52.0, "d_boost": 0.75, "up": 0.7, "spin": 2.2, "extras": [],
		},
		# Side panels (front/back/left/right).
		{
			"size": Vector3(sx * 0.92, sy * 0.92, pt),
			"center": Vector3(0.0, cy, hz - pt * 0.5),
			"mat": &"crate_body", "mass": 26.0, "d_boost": 1.05, "up": 0.95, "spin": 3.2, "extras": [],
		},
		{
			"size": Vector3(sx * 0.92, sy * 0.92, pt),
			"center": Vector3(0.0, cy, -hz + pt * 0.5),
			"mat": &"crate_body", "mass": 26.0, "d_boost": 1.05, "up": 0.95, "spin": 3.2, "extras": [],
		},
		{
			"size": Vector3(pt, sy * 0.92, sz * 0.92),
			"center": Vector3(hx - pt * 0.5, cy, 0.0),
			"mat": &"crate_body", "mass": 26.0, "d_boost": 1.05, "up": 0.95, "spin": 3.2, "extras": [],
		},
		{
			"size": Vector3(pt, sy * 0.92, sz * 0.92),
			"center": Vector3(-hx + pt * 0.5, cy, 0.0),
			"mat": &"crate_body", "mass": 26.0, "d_boost": 1.05, "up": 0.95, "spin": 3.2, "extras": [],
		},
		# Top lid with status light strip.
		{
			"size": Vector3(sx * 0.94, pt, sz * 0.94),
			"center": Vector3(0.0, sy - pt * 0.5, 0.0),
			"mat": &"crate_trim", "mass": 20.0, "d_boost": 0.9, "up": 1.55, "spin": 4.2,
			"extras": [[Vector3(sx * 0.42, 0.06, 0.12), &"glow_amber", Vector3(0.0, pt * 0.5 + 0.03, hz * 0.5)]],
		},
	]
	var count: int = 0
	for index in defs.size():
		if _coarse_fragments and index in [1, 3, 4, 5]:
			continue
		var def: Dictionary = defs[index]
		_spawn_chunk_from_def(xform, def, push, radial_origin, speed_k, chunk_parent, field, 2.6, 2.2, 1.0, CHUNK_LIFE_CRATE)
		count += 1
	return count


# ---------------------------------------------------------------------------
# Destruction FX: pooled flash / sparks / dust / scorch + audio
# ---------------------------------------------------------------------------

func _fx_parent() -> Node:
	var p: Node = get_parent()
	if p != null and is_instance_valid(p) and p.is_inside_tree():
		return p
	return self


func _spawn_destruction_fx(center: Vector3, impact: Vector3, extents: Vector3, push: Vector3, power: float, parent: Node, field: Node) -> void:
	var heavy: bool = power >= 4.0
	var base_pos: Vector3 = global_position
	var flash_col: Color = Color(1.0, 0.68, 0.3)
	var flash_energy: float = 10.0
	var flash_range: float = 15.0
	var spark_speed: float = 1.0
	var spark_life: float = 0.65
	match kind:
		KIND_PILLAR:
			flash_col = Color(1.0, 0.62, 0.3)
			flash_energy = 16.0
			flash_range = 28.0
			spark_speed = 1.25
			spark_life = 0.8
		KIND_RACK:
			flash_col = Color(0.55, 0.86, 1.0)
			flash_energy = 10.0
			flash_range = 15.0
			spark_speed = 1.0
			spark_life = 0.62
		_:
			flash_col = Color(1.0, 0.68, 0.3)
			flash_energy = 8.0
			flash_range = 12.0
			spark_speed = 0.95
			spark_life = 0.55
	var bubble_scale: float = 1.0 + clampf(power - 1.0, 0.0, 8.0) * 0.06
	if field != null and is_instance_valid(field) and field.has_method(&"spawn_flash"):
		# Pooled FX path (debris field): fixed node budgets, no per-destroy nodes.
		field.call(&"spawn_flash", center, flash_col, flash_energy * bubble_scale, flash_range * bubble_scale, 0.36)
		var spark_pos: Vector3 = _surface_point() if kind == KIND_PILLAR else _closest_point_world(impact)
		field.call(&"spawn_sparks", spark_pos, kind, spark_speed, spark_life, push)
		match kind:
			KIND_PILLAR:
				var plume_h: float = maxf(extents.y, 8.0)
				field.call(&"spawn_dust", base_pos + Vector3(0.0, 0.9, 0.0), 3.2, Color(0.34, 0.38, 0.46, 0.5))
				field.call(&"spawn_dust", base_pos + Vector3(0.0, plume_h * 0.36, 0.0), 2.6, Color(0.3, 0.34, 0.42, 0.44))
				field.call(&"spawn_dust", base_pos + Vector3(0.0, plume_h * 0.72, 0.0), 2.2, Color(0.28, 0.32, 0.4, 0.4))
			KIND_RACK:
				field.call(&"spawn_dust", base_pos + Vector3(0.0, minf(extents.y * 0.4, 1.6), 0.0), 1.6, Color(0.31, 0.36, 0.45, 0.48))
			_:
				field.call(&"spawn_dust", base_pos + Vector3(0.0, minf(extents.y * 0.45, 1.5), 0.0), 1.4, Color(0.36, 0.33, 0.3, 0.48))
		# Bullet hits leave a small scorch at the structure's footprint; blast and
		# beam helpers paint their own larger scorches.
		if not heavy and field.has_method(&"spawn_scorch"):
			var scorch_r: float = 1.1
			if kind == KIND_PILLAR:
				scorch_r = 2.0
			elif kind == KIND_CRATE:
				scorch_r = 1.5
			field.call(&"spawn_scorch", base_pos, scorch_r)
	_play_destruction_audio(center, 3.0 if kind == KIND_PILLAR else (0.0 if kind == KIND_RACK else -2.0), 0.82 if kind == KIND_PILLAR else (1.0 if kind == KIND_RACK else 1.12), heavy, parent)


func _game_audio() -> Node:
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	return tree.root.get_node_or_null(^"GameAudio")


func _free_after(node: Node, seconds: float) -> void:
	if not is_instance_valid(node):
		return
	var tw: Tween = node.create_tween()
	tw.tween_interval(seconds)
	tw.tween_callback(node.queue_free)


func _play_destruction_audio(world_pos: Vector3, volume_db: float, pitch: float, heavy: bool, parent: Node) -> void:
	# Throttle cue spam when dozens of structures collapse in the same frame.
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_audio_cue_ms < 15:
		return
	_last_audio_cue_ms = now_ms
	# Prefer the GameAudio autoload (collapse + explosion cues) when available.
	var ga: Node = _game_audio()
	if ga != null and ga.has_method(&"play_sfx"):
		ga.call(&"play_sfx", [&"w_crash1", &"w_crash2", &"w_crash3"].pick_random(), volume_db, pitch * randf_range(0.92, 1.08))
		if heavy:
			ga.call(&"play_sfx", &"explosion")
		return
	# Fallback: positional explosion.wav from the project assets.
	_ensure_shared()
	if _explosion_stream == null:
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = _explosion_stream
	player.bus = &"Boom"
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.unit_size = 18.0
	player.max_distance = 80.0
	parent.add_child(player)
	player.global_position = world_pos
	player.play()
	_free_after(player, 3.5)


# ---------------------------------------------------------------------------
# Shared static resources (built once, reused by every obstacle / chunk).
# ---------------------------------------------------------------------------

static func _make_std_mat(albedo: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	return mat


static func _make_glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.55)
	mat.metallic = 0.2
	mat.roughness = 0.35
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


static func _get_box_mesh(size: Vector3, mat_key: StringName) -> BoxMesh:
	_ensure_shared()
	var key: String = "%s|%.2f|%.2f|%.2f" % [String(mat_key), size.x, size.y, size.z]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as BoxMesh
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mats.get(mat_key, _mats[&"rack_body"])
	_mesh_cache[key] = mesh
	return mesh


## Shared BoxShape3D resources keyed by size; avoids allocating a new shape per chunk.
static func _get_box_shape(size: Vector3) -> BoxShape3D:
	_ensure_shared()
	var key: String = "%.2f|%.2f|%.2f" % [size.x, size.y, size.z]
	if _shape_cache.has(key):
		return _shape_cache[key] as BoxShape3D
	var shape := BoxShape3D.new()
	shape.size = size
	_shape_cache[key] = shape
	return shape


static func _ensure_shared() -> void:
	if _shared_built:
		return
	_shared_built = true
	_mats = {
		&"rack_body": _make_std_mat(Color(0.075, 0.1, 0.145), 0.35, 0.5),
		&"rack_panel": _make_std_mat(Color(0.13, 0.17, 0.235), 0.3, 0.45),
		&"rack_trim": _make_std_mat(Color(0.19, 0.23, 0.3), 0.35, 0.42),
		&"glow_cyan": _make_glow_mat(Color(0.1, 0.78, 1.0), 3.2),
		&"glow_amber": _make_glow_mat(Color(1.0, 0.58, 0.14), 2.8),
		&"pillar_armor": _make_std_mat(Color(0.27, 0.31, 0.4), 0.35, 0.4),
		&"pillar_shaft": _make_std_mat(Color(0.2, 0.24, 0.32), 0.35, 0.42),
		&"pillar_dark": _make_std_mat(Color(0.12, 0.145, 0.19), 0.3, 0.5),
		&"crate_body": _make_std_mat(Color(0.36, 0.38, 0.39), 0.15, 0.55),
		&"crate_trim": _make_std_mat(Color(0.1, 0.12, 0.16), 0.3, 0.5),
		&"crate_core": _make_std_mat(Color(0.16, 0.17, 0.2), 0.4, 0.45),
	}
	_physics_mat = PhysicsMaterial.new()
	_physics_mat.friction = 0.85
	_physics_mat.bounce = 0.12
	if ResourceLoader.exists("res://enemies/red_robot/audio/explosion.wav"):
		_explosion_stream = load("res://enemies/red_robot/audio/explosion.wav") as AudioStream
