extends Node3D
## Destructible downtown skyscraper / mid-rise for the metropolitan arena.
##
## A building is assembled from stacked structural tiers. Every tier is a
## `Section` (StaticBody3D, collision layer 1, `@rpc("call_local") func hit()`
## + `take_damage()` / `destroy()`): player bullets, charged shots, explosions
## and scripted impacts all route through those methods. Destroying a tier
## disables its collider immediately (no invisible walls), hides its visuals and
## replaces them with physics debris (RigidBody3D chunks, layer 0 / mask 1 so
## they bounce off the world without blocking the player or enemies), dust,
## sparks, a flash light and GameAudio `collapse` / `explosion` hooks.
##
## Collapse cascades upward: any tier above a destroyed one loses support and
## topples a fraction of a second later, so a hit near the base brings the
## whole tower down in a staged, dramatic chain. The controller also exposes
## rack-like `hit()` / `take_damage()` / `destroy()` / `is_destroyed()` for
## scripted callers (boss blasts, tests).
##
## Debris chunks are globally capped and pooled (`Chunk.MAX_CHUNKS`), recycled
## oldest-first when the budget is exceeded, fade out after their lifetime
## and free themselves.

signal section_collapsed(building: Node3D, tier_index: int)
signal building_collapsed(building: Node3D)

const Visuals = preload("res://city/city_visuals.gd")
const Details = preload("res://city/city_details.gd")
const Real = preload("res://city/city_real.gd")
const ViewQuality = preload("res://effects_shared/view_quality.gd")

const SECTION_GROUP: StringName = &"city_destructible_sections"
const BUILDING_GROUP: StringName = &"city_destructible_buildings"
const COLLISION_LAYER: int = 1
## Delay between a tier collapsing and the next unsupported tier above it.
const CASCADE_DELAY: float = 0.07
## Upper tiers topple a little softer than the base.
const CASCADE_FORCE_FALLOFF: float = 0.86

const CHUNK_CONCRETE: StringName = &"concrete"
const CHUNK_FACADE: StringName = &"facade"
const CHUNK_GLASS: StringName = &"glass"
const CHUNK_BEAM: StringName = &"beam"
const CHUNK_RUBBLE: StringName = &"rubble"

static var _last_audio_ms: int = -1000

# ---------------------------------------------------------------------------
# Debris chunk (pooled RigidBody3D that fades and frees itself)
# ---------------------------------------------------------------------------
class Chunk extends RigidBody3D:
	const MAX_CHUNKS: int = 140
	const FADE_TIME: float = 1.15
	const MIN_LIFE: float = 1.6
	static var _live: Array = []
	static var _broken: Array[ArrayMesh] = []
	static var _shape_cache: Dictionary = {}
	static var _phys_mat: PhysicsMaterial = null
	var age: float = 0.0
	var life: float = 6.0
	var fading: bool = false
	var mesh_node: MeshInstance3D = null
	var shape_node: CollisionShape3D = null

	static func _prune() -> void:
		var i: int = _live.size() - 1
		while i >= 0:
			var c: Variant = _live[i]
			if c == null or not is_instance_valid(c) or not (c is Chunk) or (c as Chunk).is_queued_for_deletion():
				_live.remove_at(i)
			i -= 1

	static func live_count() -> int:
		_prune()
		return _live.size()

	## Returns a chunk body already parented under `container`, recycling the
	## oldest live chunk when the global budget is full.
	static func acquire(container: Node) -> Chunk:
		_prune()
		var body: Chunk = null
		while body == null and _live.size() >= MAX_CHUNKS and _live.size() > 0:
			body = _live.pop_front() as Chunk
			if body != null and (not is_instance_valid(body) or body.is_queued_for_deletion()):
				body = null
		if body == null:
			body = Chunk.new()
			body.name = "CityDebrisChunk"
			body.collision_layer = 0
			body.collision_mask = 1
			body.gravity_scale = 1.0
			body.linear_damp = 0.08
			body.angular_damp = 0.35
			body.can_sleep = true
			body.continuous_cd = false
			body.contact_monitor = false
			if _phys_mat == null:
				_phys_mat = PhysicsMaterial.new()
				_phys_mat.friction = 0.86
				_phys_mat.bounce = 0.04
			body.physics_material_override = _phys_mat
			body.mesh_node = MeshInstance3D.new()
			body.mesh_node.name = "Mesh"
			body.add_child(body.mesh_node)
			body.shape_node = CollisionShape3D.new()
			body.shape_node.name = "Shape"
			body.add_child(body.shape_node)
		if body.get_parent() != container:
			if body.get_parent() != null:
				body.get_parent().remove_child(body)
			container.add_child(body)
		return body

	## (Re)launches this chunk as a tumbling piece of rubble.
	func launch(world_xform: Transform3D, p_size: Vector3, p_material: Material, p_mass: float, lin_vel: Vector3, ang_vel: Vector3, p_life: float) -> void:
		age = 0.0
		life = maxf(p_life, MIN_LIFE + FADE_TIME + 0.2)
		fading = false
		if _broken.is_empty():
			for k in 6:
				_broken.append(_break(k))
		mesh_node.mesh = _broken[randi() % _broken.size()]
		mesh_node.material_override = p_material
		mesh_node.scale = p_size
		mesh_node.transparency = 0.0
		mesh_node.visible = true
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if maxf(p_size.x, maxf(p_size.y, p_size.z)) >= 0.7 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var skey: String = "%0.2f_%0.2f_%0.2f" % [p_size.x * 0.94, p_size.y * 0.94, p_size.z * 0.94]
		var shape: BoxShape3D = _shape_cache.get(skey) as BoxShape3D
		if shape == null:
			shape = BoxShape3D.new()
			shape.size = p_size * 0.94
			_shape_cache[skey] = shape
		shape_node.shape = shape
		shape_node.disabled = false
		mass = clampf(p_mass, 2.0, 900.0)
		freeze = false
		scale = Vector3.ONE
		global_transform = world_xform
		reset_physics_interpolation()
		linear_velocity = lin_vel
		angular_velocity = ang_vel
		sleeping = false
		if not _live.has(self):
			_live.append(self)
		set_process(true)

	## A piece of a building, one unit each way: a slab with its edges gone.
	static func _break(k: int) -> ArrayMesh:
		var fn := FastNoiseLite.new()
		fn.seed = 40 + k
		fn.frequency = 1.1
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		const N: int = 4
		var at := func(p: Vector3) -> Vector3:
			var q: Vector3 = p
			# Most of the damage is at the ends; the faces stay nearly flat.
			var edge: float = pow(maxf(absf(p.x), absf(p.z)) * 2.0, 4.0)
			q.x += fn.get_noise_3d(p.x * 3.0, p.y * 2.0, p.z * 3.0) * 0.42 * edge
			q.z += fn.get_noise_3d(p.z * 3.0 + 9.0, p.y * 2.0, p.x * 3.0) * 0.42 * edge
			q.y += fn.get_noise_3d(p.x * 2.0, 5.0, p.z * 2.0) * 0.16
			return q
		for axis in 3:
			for s: float in [-0.5, 0.5]:
				for i in N:
					for j in N:
						var c: Array[Vector3] = []
						for d: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
							var v := Vector3.ZERO
							v[axis] = s
							v[(axis + 1) % 3] = (float(i) + d.x) / float(N) - 0.5
							v[(axis + 2) % 3] = (float(j) + d.y) / float(N) - 0.5
							c.append(at.call(v))
						for t: int in ([0, 2, 1, 0, 3, 2] if s > 0.0 else [0, 1, 2, 0, 2, 3]):
							st.add_vertex(c[t])
		st.generate_normals()
		return st.commit()

	func _process(delta: float) -> void:
		age += delta
		if age >= life:
			_live.erase(self)
			queue_free()
			return
		var fade_start: float = life - FADE_TIME
		if age >= fade_start:
			fading = true
			var k: float = clampf((age - fade_start) / FADE_TIME, 0.0, 1.0)
			if mesh_node != null and is_instance_valid(mesh_node):
				mesh_node.transparency = k

	func _exit_tree() -> void:
		_live.erase(self)

# ---------------------------------------------------------------------------
# Destructible tier collider
# ---------------------------------------------------------------------------
class Section extends StaticBody3D:
	var building: Node3D = null
	var tier_index: int = 0
	var tier_name: String = ""
	var max_hp: float = 1.0
	var hp: float = 1.0
	var destroyed: bool = false
	var shape_node: CollisionShape3D = null
	var visual_root: Node3D = null

	func _ready() -> void:
		collision_layer = 1
		collision_mask = 0
		if not is_in_group(&"city_destructible_sections"):
			add_to_group(&"city_destructible_sections")

	## Called by player bullets (`collider.hit.rpc()`): any hit topples the tier.
	@rpc("call_local")
	func hit() -> void:
		if not multiplayer.is_server():
			return
		if destroyed:
			return
		destroy(Vector3.ZERO, Vector3.ZERO, 0.0)

	## Any positive damage destroys the tier as well (boss blasts, tests, ...).
	func take_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO) -> void:
		if destroyed or amount <= 0.0:
			return
		hits_taken += 1
		hp = maxf(0.0, hp - amount)
		destroy(hit_pos, Vector3.ZERO, amount)

	var hits_taken: int = 0

	## `impact_point` = bullet / blast position (world), `impulse_dir` = push
	## direction hint, `force` = blast strength (0 = plain bullet hit).
	func destroy(impact_point: Vector3 = Vector3.ZERO, impulse_dir: Vector3 = Vector3.ZERO, force: float = 0.0) -> void:
		if destroyed:
			return
		if building != null and is_instance_valid(building) and building.has_method(&"_on_section_hit"):
			building.call(&"_on_section_hit", tier_index, impact_point, impulse_dir, force)
		else:
			disable_self()

	## Immediately drops the collider (no invisible wall left behind).
	func disable_self() -> void:
		destroyed = true
		hp = 0.0
		collision_layer = 0
		collision_mask = 0
		if shape_node != null and is_instance_valid(shape_node):
			shape_node.set_deferred(&"disabled", true)

	func is_destroyed() -> bool:
		return destroyed

	func get_health() -> float:
		return hp

	func get_max_health() -> float:
		return max_hp

	func get_tier_index() -> int:
		return tier_index

	func get_center_world() -> Vector3:
		return global_position

	func get_visual_root() -> Node3D:
		return visual_root

# ---------------------------------------------------------------------------
# Controller state
# ---------------------------------------------------------------------------
var building_name: String = ""
var variant: int = 0
var _debris_parent: Node = null
var _fx_parent: Node = null
var _lean: Vector3 = Vector3.RIGHT
var _face_dir: Vector3 = Vector3.BACK
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _tiers: Array[Dictionary] = []
var _sections: Array = []
var _visual_roots: Array = []
var _pending: Dictionary = {}
var _collapsed: bool = false
var _collapsed_emitted: bool = false


func _ready() -> void:
	if not is_in_group(BUILDING_GROUP):
		add_to_group(BUILDING_GROUP)
	set_process(false)


## Builds the tower from a recipe of tiers:
##   {"size": Vector3(width, height, depth), "y": base_y, "roof": bool}
## The controller origin is the footprint centre on the ground. Call after the
## building has been added under the city world (or before; both work).
func build(p_debris_parent: Node, p_fx_parent: Node, p_tiers: Array, p_variant: int, p_lean: Vector3, p_seed: int, p_face_dir: Vector3 = Vector3.ZERO, p_name: String = "") -> void:
	_debris_parent = p_debris_parent
	_fx_parent = p_fx_parent
	variant = p_variant
	building_name = p_name if p_name != "" else String(name)
	var lean_h := Vector3(p_lean.x, 0.0, p_lean.z)
	_lean = lean_h.normalized() if lean_h.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)
	var face_h := Vector3(p_face_dir.x, 0.0, p_face_dir.z)
	_face_dir = face_h.normalized() if face_h.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)
	_rng.seed = 9041 + p_seed * 977
	_tiers.clear()
	_sections.clear()
	_visual_roots.clear()
	_pending.clear()
	_collapsed = false
	_collapsed_emitted = false
	if not is_in_group(BUILDING_GROUP):
		add_to_group(BUILDING_GROUP)

	var facade_mat: Material = Visuals.facade(p_variant)
	var trim_mat: Material = Visuals.facade_trim(p_variant)
	for i in p_tiers.size():
		var def: Dictionary = p_tiers[i]
		var size: Vector3 = def["size"]
		var base_y: float = float(def.get("y", 0.0))
		var cx: float = float(def.get("x", 0.0))
		var cz: float = float(def.get("z", 0.0))
		var center_local := Vector3(cx, base_y + size.y * 0.5, cz)
		var is_roof: bool = bool(def.get("roof", i == p_tiers.size() - 1))

		var sec := Section.new()
		sec.name = "Tier%d" % i
		sec.building = self
		sec.tier_index = i
		sec.tier_name = String(def.get("name", "tier%d" % i))
		sec.position = center_local
		sec.max_hp = 1.0
		sec.hp = 1.0
		var cs := CollisionShape3D.new()
		cs.name = "TierShape"
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		sec.shape_node = cs
		sec.add_child(cs)
		add_child(sec)

		var visual_root := Node3D.new()
		visual_root.name = "Visual%d" % i
		visual_root.position = center_local
		add_child(visual_root)
		sec.visual_root = visual_root

		var mi := MeshInstance3D.new()
		mi.name = "Facade"
		var bm := BoxMesh.new()
		bm.size = size
		bm.material = facade_mat
		mi.mesh = bm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		visual_root.add_child(mi)

		# Cornice / ledge band at the top of the tier hides setbacks cleanly.
		_add_visual_box(visual_root, "Ledge", Vector3(size.x + 0.55, 0.46, size.z + 0.55), Vector3(0.0, size.y * 0.5 - 0.23, 0.0), trim_mat, true)
		if i == 0:
			_add_base_dressing(visual_root, size, trim_mat)
		Details.dress_tier(visual_root, size, i, p_variant, _face_dir, global_position + center_local)
		if is_roof:
			_add_roof_dressing(visual_root, size, i, trim_mat)
			if p_variant == 0 or p_variant == 3:
				Details.water_tank(visual_root, Vector3(size.x * 0.24, size.y * 0.5, size.z * 0.24), 0.8)

		_tiers.append({"size": size, "center": center_local, "base_y": base_y, "height": size.y})
		_sections.append(sec)
		_visual_roots.append(visual_root)
	set_process(false)


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

func get_sections() -> Array:
	return _sections.duplicate()


func get_building_name() -> String:
	return building_name


func get_tier_count() -> int:
	return _sections.size()


func get_remaining_tiers() -> int:
	var n: int = 0
	for sec in _sections:
		if sec != null and is_instance_valid(sec) and not (sec as Section).destroyed:
			n += 1
	return n


func get_destroyed_tiers() -> int:
	return _sections.size() - get_remaining_tiers()


func is_destroyed() -> bool:
	return get_remaining_tiers() == 0 and _sections.size() > 0


func is_collapsed() -> bool:
	return is_destroyed()


func is_tier_destroyed(index: int) -> bool:
	if index < 0 or index >= _sections.size():
		return false
	var sec: Variant = _sections[index]
	return sec == null or not is_instance_valid(sec) or (sec as Section).destroyed


func get_center_world() -> Vector3:
	if _tiers.is_empty():
		return global_position
	var c: Vector3 = _tiers[0]["center"] as Vector3
	return global_transform * Vector3(0.0, c.y, 0.0)


func get_height() -> float:
	var top: float = 0.0
	for t in _tiers:
		top = maxf(top, float(t["base_y"]) + float(t["height"]))
	return top


## Shared controller-level hit (rack-compatible): brings the tower down from
## its lowest surviving tier. Player bullets normally hit the tier Sections.
func hit() -> void:
	if not multiplayer.is_server():
		return
	destroy(Vector3.ZERO, Vector3.ZERO, 0.0)


func take_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0.0 or is_destroyed():
		return
	var tier: int = _lowest_alive_tier()
	if hit_pos != Vector3.ZERO:
		var best: float = INF
		for i in _sections.size():
			if is_tier_destroyed(i):
				continue
			var sec: Section = _sections[i] as Section
			var d: float = sec.global_position.distance_squared_to(hit_pos)
			if d < best:
				best = d
				tier = i
	if tier >= 0:
		_on_section_hit(tier, hit_pos, Vector3.ZERO, amount)


## Scripted destruction: starts from the lowest surviving tier (or the tier
## nearest `impulse_dir`'s origin) and cascades up. `impulse_dir` is the
## horizontal push direction, `force` scales chunk launch speed.
func destroy(impact_point: Vector3 = Vector3.ZERO, impulse_dir: Vector3 = Vector3.ZERO, force: float = 0.0) -> void:
	if is_destroyed():
		return
	var tier: int = _lowest_alive_tier()
	if tier >= 0:
		_on_section_hit(tier, impact_point, impulse_dir, force)


## Collapses every surviving tier immediately (test / cinematic helper).
func collapse_all(impulse_dir: Vector3 = Vector3.ZERO, force: float = 0.0) -> void:
	for i in _sections.size():
		var sec: Variant = _sections[i]
		if sec != null and is_instance_valid(sec) and not (sec as Section).destroyed:
			_collapse_tier(i, Vector3.ZERO, impulse_dir, force)


func get_pending_collapse_count() -> int:
	return _pending.size()


func _lowest_alive_tier() -> int:
	for i in _sections.size():
		if not is_tier_destroyed(i):
			return i
	return -1


static func live_debris_count() -> int:
	return Chunk.live_count()


static func max_debris_chunks() -> int:
	return Chunk.MAX_CHUNKS


# ---------------------------------------------------------------------------
# Collapse cascade
# ---------------------------------------------------------------------------

## Called by a Section (bullet hit / damage / scripted destroy).
func _on_section_hit(tier_index: int, impact_point: Vector3, impulse_dir: Vector3, force: float) -> void:
	if tier_index < 0 or tier_index >= _sections.size():
		return
	if is_tier_destroyed(tier_index):
		return
	if _collapsed_emitted and get_remaining_tiers() == 0:
		return
	# This tier lets go right now.
	_collapse_tier(tier_index, impact_point, impulse_dir, force)
	# Everything stacked above it loses support and follows in a short chain.
	for i in range(tier_index + 1, _sections.size()):
		if is_tier_destroyed(i):
			continue
		var d: float = CASCADE_DELAY * float(i - tier_index)
		if not _pending.has(i) or d < float(_pending[i]["delay"]):
			_pending[i] = {
				"delay": d,
				"impact": impact_point,
				"dir": impulse_dir,
				"force": force * pow(CASCADE_FORCE_FALLOFF, float(i - tier_index)),
			}
	set_process(true)


## What has let go does not vanish. It comes down: slowly at first, all of it
## together, leaning the way it was pushed, floor into floor into the ground.
var _falling: Array[Dictionary] = [] ## {tier, y, v, down_to, crushed}
var _hinge := Vector3.ZERO
var _over: float = 0.0
var _over_v: float = 0.0
var _axis: float = 0.0
const HEAVY: float = 10.5

func _let_fall(tier_index: int, push: Vector3, speed_k: float) -> void:
	var tier: Dictionary = _tiers[tier_index]
	if _falling.is_empty():
		var size: Vector3 = tier["size"]
		_hinge = global_position + push * minf(size.x, size.z) * 0.45 + Vector3.UP * float(tier["base_y"])
		_axis = atan2(-push.x, push.z)
		_over = 0.0
		_over_v = 0.0
	var ground: float = _hinge.y - global_position.y
	_falling.append({"tier": tier_index, "y": 0.0, "v": 1.4, "far": float(tier["base_y"]) - ground, "tall": float(tier["height"]), "push": push, "k": speed_k, "hit": false, "bits": 0.0})
	set_process(true)


func _fall(delta: float) -> void:
	_over_v = minf(_over_v + 0.10 * delta, 0.16)
	_over = minf(_over + _over_v * delta, 0.30)
	var turn := Basis(Vector3(cos(_axis), 0, sin(_axis)), _over)
	for k in range(_falling.size() - 1, -1, -1):
		var f: Dictionary = _falling[k]
		var i: int = f["tier"]
		# Every floor it goes through takes a little of the speed off it.
		var in_it: bool = float(f["y"]) > float(f["far"])
		f["v"] = minf(float(f["v"]) + (HEAVY * (0.55 if in_it else 1.0)) * delta, 17.0)
		f["y"] = float(f["y"]) + float(f["v"]) * delta
		var y: float = f["y"]
		var root: Node3D = _visual_roots[i]
		var rest: Vector3 = global_transform * (_tiers[i]["center"] as Vector3)
		root.global_transform = Transform3D(turn * global_basis, _hinge + turn * (rest - _hinge) + Vector3.DOWN * y)
		for g: Node in root.get_children():
			if g is GeometryInstance3D:
				(g as GeometryInstance3D).set_instance_shader_parameter(&"drop", Vector4(0, -y, 0, _over))
				(g as GeometryInstance3D).set_instance_shader_parameter(&"hinge", Vector4(_hinge.x, _hinge.y, _hinge.z, _axis))
		if in_it:
			var size: Vector3 = _tiers[i]["size"]
			var foot := Vector3(rest.x - global_position.x, _hinge.y - global_position.y, rest.z - global_position.z)
			if not bool(f["hit"]):
				f["hit"] = true
				_ground_burst(global_transform * foot, size, f["push"])
				if i > 0:
					_play_collapse_sfx(i, f["k"])
			f["bits"] = float(f["bits"]) + delta * 22.0
			while float(f["bits"]) >= 1.0:
				f["bits"] = float(f["bits"]) - 1.0
				_spit(foot, size, f["push"], f["k"])
		if y > float(f["far"]) + float(f["tall"]) + 1.5:
			root.visible = false
			_falling.remove_at(k)


## Thrown out from under it as it goes in.
func _spit(foot: Vector3, size: Vector3, push: Vector3, speed_k: float) -> void:
	if _debris_parent == null or not is_instance_valid(_debris_parent):
		return
	var a: float = _rng.randf() * TAU
	var out := Vector3(cos(a), 0, sin(a))
	var at := foot + Vector3(out.x * size.x * 0.46, _rng.randf_range(0.6, 2.6), out.z * size.z * 0.46)
	var big: bool = _rng.randf() < 0.35
	var piece := Vector3(_rng.randf_range(1.5, 3.2), _rng.randf_range(0.35, 0.7), _rng.randf_range(1.2, 2.4)) if big else Vector3(_rng.randf_range(0.35, 1.1), _rng.randf_range(0.3, 0.8), _rng.randf_range(0.35, 1.0))
	var v: Vector3 = (out * _rng.randf_range(2.5, 7.5) + push * 2.0) * speed_k + Vector3.UP * _rng.randf_range(1.0, 5.0)
	var chunk: Chunk = Chunk.acquire(_debris_parent)
	chunk.launch(Transform3D(Basis.from_euler(Vector3(_rng.randf(), _rng.randf() * TAU, _rng.randf())), global_transform * at), piece, _chunk_material(CHUNK_FACADE if big else CHUNK_RUBBLE), 200.0 if big else 70.0, v, Vector3(_rng.randf_range(-3, 3), _rng.randf_range(-3, 3), _rng.randf_range(-3, 3)), _rng.randf_range(11.0, 17.0))


func _process(delta: float) -> void:
	if not _falling.is_empty():
		_fall(minf(delta, 0.05))
	if _pending.is_empty():
		if _falling.is_empty():
			set_process(false)
		return
	var due: Array = []
	for k in _pending.keys():
		var entry: Dictionary = _pending[k]
		entry["delay"] = float(entry["delay"]) - delta
		if float(entry["delay"]) <= 0.0:
			due.append(k)
	if due.is_empty():
		return
	# Lowest tiers first so upper ones drop onto the collapsing rubble below.
	due.sort()
	for k in due:
		var entry: Dictionary = _pending[k]
		_pending.erase(k)
		_collapse_tier(int(k), entry["impact"] as Vector3, entry["dir"] as Vector3, float(entry["force"]))


func _resolve_push(impact: Vector3, impulse_dir: Vector3) -> Vector3:
	var d := Vector3(impulse_dir.x, 0.0, impulse_dir.z)
	if d.length_squared() > 0.0004:
		return d.normalized()
	if impact != Vector3.ZERO:
		var center: Vector3 = get_center_world()
		var from_hit := Vector3(center.x - impact.x, 0.0, center.z - impact.z)
		if from_hit.length_squared() > 0.04:
			# Continue past the building centre a little: hit the facade, it
			# caves inward / topples away from the shooter.
			return (from_hit.normalized() * 0.55 + _lean * 0.65).normalized()
	return _lean


func _collapse_tier(tier_index: int, impact_point: Vector3, impulse_dir: Vector3, force: float) -> void:
	if tier_index < 0 or tier_index >= _sections.size():
		return
	var sec: Section = _sections[tier_index] as Section
	if sec == null or not is_instance_valid(sec) or sec.destroyed:
		return
	var tier: Dictionary = _tiers[tier_index]
	var size: Vector3 = tier["size"] as Vector3
	var center_local: Vector3 = tier["center"] as Vector3
	var push: Vector3 = _resolve_push(impact_point, impulse_dir)
	var power: float = maxf(force, 1.0)
	var speed_k: float = clampf(sqrt(power), 0.72, 1.9)

	# 1) The collider goes now (no invisible walls); what you see of it falls.
	sec.disable_self()
	_let_fall(tier_index, push, speed_k)

	# 2) Replace the tier with physics debris.
	_spawn_tier_debris(tier_index, size, center_local, push, speed_k)

	# 3) Dust / sparks / flash + audio.
	var center_world: Vector3 = global_transform * center_local
	var radius_xz: float = minf(size.x, size.z) * 0.5
	_spawn_collapse_fx(center_world, size, radius_xz, push, tier_index, power)
	_play_collapse_sfx(tier_index, speed_k)

	section_collapsed.emit(self, tier_index)
	if get_remaining_tiers() == 0:
		_collapsed = true
		if not _collapsed_emitted:
			_collapsed_emitted = true
			building_collapsed.emit(self)


# ---------------------------------------------------------------------------
# Debris generation
# ---------------------------------------------------------------------------

func _chunk_material(kind: StringName) -> Material:
	match kind:
		CHUNK_FACADE:
			return Real.solid("brick_wall_006", Color(0.95, 0.9, 0.88), 1.9, false) if variant == 3 else Real.solid("concrete_wall_008", Color(0.86, 0.82, 0.75), 2.6, false)
		CHUNK_GLASS:
			return Visuals.col(Color(0.24, 0.46, 0.64), 0.72, 0.12)
		CHUNK_BEAM:
			return Visuals.col(Color(0.19, 0.21, 0.25), 0.75, 0.38)
		CHUNK_RUBBLE:
			return Real.solid("concrete_wall_008", Color(0.62, 0.60, 0.57), 2.0, false)
		_:
			return Real.solid("concrete_wall_008", Color(0.74, 0.73, 0.70), 2.6, false)


func _spawn_tier_debris(tier_index: int, size: Vector3, center_local: Vector3, push: Vector3, speed_k: float) -> void:
	if _debris_parent == null or not is_instance_valid(_debris_parent):
		return
	# Bigger tiers shed more chunks; small top tiers stay light on the budget.
	var volume: float = size.x * size.y * size.z
	var count: int = clampi(int(round(volume / 260.0)), 5, 9)
	var order: Array[StringName] = [
		CHUNK_FACADE, CHUNK_GLASS, CHUNK_CONCRETE, CHUNK_FACADE, CHUNK_BEAM,
		CHUNK_GLASS, CHUNK_RUBBLE, CHUNK_CONCRETE, CHUNK_FACADE, CHUNK_GLASS,
		CHUNK_RUBBLE, CHUNK_BEAM, CHUNK_CONCRETE, CHUNK_FACADE, CHUNK_GLASS, CHUNK_RUBBLE,
	]
	var xform: Transform3D = global_transform
	var basis: Basis = xform.basis.orthonormalized()
	for n in count:
		var kind: StringName = order[(n + tier_index * 3) % order.size()]
		var csize: Vector3 = Vector3.ZERO
		var mass: float = 120.0
		var rot_y: float = 0.0
		match kind:
			CHUNK_FACADE:
				csize = Vector3(_rng.randf_range(2.4, 3.7), _rng.randf_range(1.9, 2.8), _rng.randf_range(0.32, 0.46))
				mass = 240.0
				rot_y = 0.0 if _rng.randf() < 0.5 else PI * 0.5
			CHUNK_GLASS:
				csize = Vector3(_rng.randf_range(1.7, 2.7), _rng.randf_range(1.5, 2.2), _rng.randf_range(0.12, 0.18))
				mass = 65.0
				rot_y = _rng.randf_range(-0.3, 0.3)
			CHUNK_BEAM:
				csize = Vector3(_rng.randf_range(3.0, 4.6), 0.36, 0.36)
				mass = 170.0
				rot_y = 0.0 if _rng.randf() < 0.5 else PI * 0.5
			CHUNK_CONCRETE:
				csize = Vector3(_rng.randf_range(2.2, 3.4), _rng.randf_range(0.5, 0.9), _rng.randf_range(1.5, 2.4))
				mass = 360.0
				rot_y = _rng.randf_range(-0.4, 0.4)
			_:
				csize = Vector3(_rng.randf_range(0.8, 1.4), _rng.randf_range(0.65, 1.1), _rng.randf_range(0.8, 1.3))
				mass = 95.0
				rot_y = _rng.randf_range(-PI, PI)
		# Keep chunks inside the tier volume.
		csize.x = minf(csize.x, maxf(size.x - 0.6, 0.5))
		csize.z = minf(csize.z, maxf(size.z - 0.6, 0.5))
		csize.y = minf(csize.y, maxf(size.y - 0.6, 0.45))
		var local_off := Vector3(
			_rng.randf_range(-size.x * 0.5 + csize.x * 0.5, size.x * 0.5 - csize.x * 0.5),
			_rng.randf_range(-size.y * 0.5 + csize.y * 0.5, size.y * 0.5 - csize.y * 0.5),
			_rng.randf_range(-size.z * 0.5 + csize.z * 0.5, size.z * 0.5 - csize.z * 0.5)
		)
		# Bias pieces up and toward the arena so the collapse visibly pours out.
		local_off.y = lerpf(local_off.y, size.y * 0.25, 0.35)
		var world_pos: Vector3 = xform * (center_local + local_off)
		# Radial scatter around the tier centre.
		var radial := Vector3(world_pos.x - (xform * center_local).x, 0.0, world_pos.z - (xform * center_local).z)
		if radial.length_squared() > 0.04:
			radial = radial.normalized()
		else:
			radial = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized() if _rng.randf() < 0.5 else push
		# Topple velocity: leaning into the arena, tumbling down and outward.
		var horizontal: Vector3 = push * _rng.randf_range(2.2, 6.8) + radial * _rng.randf_range(0.4, 2.2)
		horizontal += Vector3(_rng.randf_range(-0.5, 0.5), 0.0, _rng.randf_range(-0.5, 0.5))
		horizontal *= speed_k
		var h_speed: float = horizontal.length()
		if h_speed > 10.5:
			horizontal = horizontal * (10.5 / h_speed)
		var up_speed: float = _rng.randf_range(0.2, 3.0) * speed_k
		if kind == CHUNK_GLASS:
			up_speed += _rng.randf_range(0.4, 1.6)
		elif kind == CHUNK_RUBBLE:
			up_speed *= 0.5
		var lin_vel: Vector3 = horizontal + Vector3.UP * up_speed
		var axis := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
		if axis.length_squared() < 0.02:
			axis = Vector3.RIGHT
		var spin: float = _rng.randf_range(0.7, 3.0) * (3.4 if kind == CHUNK_GLASS else 1.0) * speed_k
		var ang_vel: Vector3 = axis.normalized() * spin
		var chunk_basis: Basis = Basis(Vector3.UP, rot_y) * basis
		var life: float = _rng.randf_range(11.0, 16.0)
		if kind == CHUNK_RUBBLE:
			life *= 0.86
		var chunk: Chunk = Chunk.acquire(_debris_parent)
		chunk.launch(Transform3D(chunk_basis, world_pos), csize, _chunk_material(kind), mass, lin_vel, ang_vel, life)


# ---------------------------------------------------------------------------
# Collapse FX (one-shot dust, sparks, flash, ground burst) + audio
# ---------------------------------------------------------------------------

func _spawn_collapse_fx(center_world: Vector3, size: Vector3, radius_xz: float, push: Vector3, tier_index: int, power: float) -> void:
	var fx_parent: Node = _fx_parent
	if fx_parent == null or not is_instance_valid(fx_parent) or not fx_parent.is_inside_tree():
		return
	var local_center: Vector3 = (fx_parent as Node3D).to_local(center_world) if fx_parent is Node3D else center_world
	var heavy: float = clampf(power * 0.25, 0.6, 1.6)
	var ext := Vector3(maxf(radius_xz * 0.85, 1.0), maxf(size.y * 0.32, 0.8), maxf(radius_xz * 0.85, 1.0))

	# Dust / smoke plume.
	var dust := CPUParticles3D.new()
	dust.name = "CollapseDust"
	dust.amount = 34 if ViewQuality.high else 14
	dust.lifetime = 4.6 if ViewQuality.high else 3.4
	dust.one_shot = true
	dust.explosiveness = 0.72
	dust.randomness = 0.55
	dust.local_coords = false
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = ext
	dust.direction = Vector3(push.x * 0.55, -0.2, push.z * 0.55)
	if dust.direction.length_squared() < 0.01:
		dust.direction = Vector3(0.0, -0.2, 0.1)
	dust.spread = 78.0
	dust.initial_velocity_min = 1.0
	dust.initial_velocity_max = 4.6
	dust.gravity = Vector3(0.0, -0.9, 0.0)
	dust.damping_min = 0.6
	dust.damping_max = 1.4
	dust.scale_amount_min = 0.55
	dust.scale_amount_max = 1.75
	dust.color = Color(0.62, 0.59, 0.55, 0.88)
	_billow(dust)
	var cgrad := Gradient.new()
	cgrad.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	cgrad.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
	dust.color_ramp = cgrad
	var dust_mesh := QuadMesh.new()
	dust_mesh.size = Vector2(6.0, 6.0)
	dust_mesh.material = Visuals.dust()
	dust.mesh = dust_mesh
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.visibility_aabb = AABB(Vector3(-30.0, -24.0, -30.0), Vector3(60.0, 52.0, 60.0))
	fx_parent.add_child(dust)
	dust.position = local_center
	dust.emitting = true
	dust.restart()
	_free_after(dust, 6.5)

	# Sparks / electrical arcs.
	var sparks := CPUParticles3D.new()
	sparks.name = "CollapseSparks"
	sparks.amount = 22
	sparks.lifetime = 0.9
	sparks.one_shot = true
	sparks.explosiveness = 0.96
	sparks.randomness = 0.6
	sparks.local_coords = false
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = ext * Vector3(0.8, 0.7, 0.8)
	sparks.direction = Vector3(0.0, 1.0, 0.0)
	sparks.spread = 180.0
	sparks.initial_velocity_min = 2.5
	sparks.initial_velocity_max = 10.5
	sparks.gravity = Vector3(0.0, -12.0, 0.0)
	sparks.scale_amount_min = 0.45
	sparks.scale_amount_max = 1.25
	sparks.color = Color(1.0, 0.74, 0.32, 1.0)
	var sgrad := Gradient.new()
	sgrad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	sgrad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 0.7, 0.35, 0.85), Color(0.9, 0.25, 0.1, 0.0)])
	sparks.color_ramp = sgrad
	var spark_mesh := QuadMesh.new()
	spark_mesh.size = Vector2(0.22, 0.22)
	spark_mesh.material = Visuals.soft(Color(1.0, 0.86, 0.6, 1.0), true)
	sparks.mesh = spark_mesh
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.visibility_aabb = AABB(Vector3(-26.0, -20.0, -26.0), Vector3(52.0, 44.0, 52.0))
	fx_parent.add_child(sparks)
	sparks.position = local_center
	sparks.emitting = true
	sparks.restart()
	_free_after(sparks, 1.8)

	# Warm impact flash (no shadows; quick decay).
	var flash := OmniLight3D.new()
	flash.name = "CollapseFlash"
	flash.light_color = Color(1.0, 0.62, 0.34)
	flash.light_energy = 7.5 * heavy
	flash.omni_range = 30.0
	flash.omni_attenuation = 1.2
	flash.shadow_enabled = false
	fx_parent.add_child(flash)
	flash.position = local_center + Vector3(push.x, 0.6, push.z) * 2.0
	var ftw: Tween = flash.create_tween()
	ftw.tween_property(flash, ^"light_energy", 0.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).set_delay(0.06)
	ftw.tween_callback(flash.queue_free)


## It reaches the ground, and the street fills with it.
func _ground_burst(at: Vector3, size: Vector3, push: Vector3) -> void:
	var fx_parent: Node = _fx_parent
	if fx_parent == null or not is_instance_valid(fx_parent) or not fx_parent.is_inside_tree():
		return
	var roll := CPUParticles3D.new()
	roll.name = "CollapseGroundRoll"
	roll.amount = 44 if ViewQuality.high else 16
	roll.lifetime = 5.5 if ViewQuality.high else 3.6
	roll.one_shot = true
	roll.explosiveness = 0.8
	roll.randomness = 0.6
	roll.local_coords = false
	roll.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	roll.emission_box_extents = Vector3(maxf(size.x * 0.45, 1.5), 0.5, maxf(size.z * 0.45, 1.5))
	roll.direction = Vector3(push.x, 0.12, push.z)
	roll.spread = 180.0
	roll.flatness = 0.92
	roll.initial_velocity_min = 5.0
	roll.initial_velocity_max = 15.0
	roll.gravity = Vector3(0.0, 0.25, 0.0)
	roll.damping_min = 1.4
	roll.damping_max = 2.4
	roll.scale_amount_min = 0.7
	roll.scale_amount_max = 2.0
	roll.color = Color(0.66, 0.63, 0.59, 0.92)
	_billow(roll)
	var rgrad := Gradient.new()
	rgrad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	rgrad.colors = PackedColorArray([Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.0)])
	roll.color_ramp = rgrad
	var roll_mesh := QuadMesh.new()
	roll_mesh.size = Vector2(7.0, 7.0)
	roll_mesh.material = Visuals.dust()
	roll.mesh = roll_mesh
	roll.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roll.visibility_aabb = AABB(Vector3(-34.0, -10.0, -34.0), Vector3(68.0, 30.0, 68.0))
	fx_parent.add_child(roll)
	roll.global_position = at + Vector3.UP * 1.2
	roll.emitting = true
	roll.restart()
	_free_after(roll, 7.5)


## Small when it leaves, big when it has been in the air a while, no two turned the same way.
static func _billow(p: CPUParticles3D) -> void:
	var c := Curve.new()
	c.add_point(Vector2(0, 0.35))
	c.add_point(Vector2(0.35, 0.8))
	c.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = c
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -14.0
	p.angular_velocity_max = 14.0


func _free_after(node: Node, seconds: float) -> void:
	var tw: Tween = node.create_tween()
	tw.tween_interval(seconds)
	tw.tween_callback(node.queue_free)


func _play_collapse_sfx(tier_index: int, speed_k: float) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _last_audio_ms < 150:
		return
	_last_audio_ms = now
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga == null or not ga.has_method(&"play_sfx"):
		return
	var pitch: float = clampf(1.12 - float(tier_index) * 0.06 + _rng.randf_range(-0.04, 0.04), 0.72, 1.25)
	ga.call(&"play_sfx", &"collapse", -2.5, pitch)
	if tier_index == 0 and _rng.randf() < 0.75:
		ga.call(&"play_sfx", &"explosion", -6.5, clampf(0.86 - (speed_k - 1.0) * 0.06, 0.72, 0.95))


# ---------------------------------------------------------------------------
# Visual dressing helpers
# ---------------------------------------------------------------------------

func _add_visual_box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material, cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_base_dressing(visual_root: Node3D, size: Vector3, trim_mat: Material) -> void:
	# Plinth band + entrance canopy on the face pointing toward the arena.
	_add_visual_box(visual_root, "Plinth", Vector3(size.x + 0.26, 0.95, size.z + 0.26), Vector3(0.0, -size.y * 0.5 + 0.48, 0.0), trim_mat, false)
	_add_visual_box(visual_root, "UpperBand", Vector3(size.x + 0.18, 0.32, size.z + 0.18), Vector3(0.0, size.y * 0.5 - 4.35, 0.0), trim_mat, false)
	var dark_mat: Material = Visuals.col(Color(0.10, 0.11, 0.12), 0.2, 0.12, Color(0.42, 0.36, 0.27), 0.30)
	var glow_mat: Material = Visuals.col(Color(0.95, 0.78, 0.45), 0.1, 0.4, Color(1.0, 0.82, 0.5), 1.3)
	var xface: bool = absf(_face_dir.x) > absf(_face_dir.z)
	if xface:
		var side: float = signf(_face_dir.x) if absf(_face_dir.x) > 0.01 else 1.0
		var fx: float = side * (size.x * 0.5)
		# Door slab + canopy
		_add_visual_box(visual_root, "EntranceDoor", Vector3(0.22, 3.1, 3.2), Vector3(fx + side * 0.06, -size.y * 0.5 + 1.56, 0.0), dark_mat, false)
		_add_visual_box(visual_root, "EntranceCanopy", Vector3(1.9, 0.28, 4.8), Vector3(fx + side * 0.85, -size.y * 0.5 + 3.55, 0.0), trim_mat, true)
		_add_visual_box(visual_root, "EntranceSign", Vector3(0.14, 0.42, 3.0), Vector3(fx + side * 1.82, -size.y * 0.5 + 3.42, 0.0), glow_mat, false)
	else:
		var side: float = signf(_face_dir.z) if absf(_face_dir.z) > 0.01 else 1.0
		var fz: float = side * (size.z * 0.5)
		_add_visual_box(visual_root, "EntranceDoor", Vector3(3.2, 3.1, 0.22), Vector3(0.0, -size.y * 0.5 + 1.56, fz + side * 0.06), dark_mat, false)
		_add_visual_box(visual_root, "EntranceCanopy", Vector3(4.8, 0.28, 1.9), Vector3(0.0, -size.y * 0.5 + 3.55, fz + side * 0.85), trim_mat, true)
		_add_visual_box(visual_root, "EntranceSign", Vector3(3.0, 0.42, 0.14), Vector3(0.0, -size.y * 0.5 + 3.42, fz + side * 1.82), glow_mat, false)


func _add_roof_dressing(visual_root: Node3D, size: Vector3, tier_index: int, trim_mat: Material) -> void:
	# Parapet frame, mechanical penthouse, antenna mast + beacon, roof vents.
	var top_y: float = size.y * 0.5
	var roof_mat: Material = Visuals.col(Color(0.3, 0.31, 0.34), 0.15, 0.85)
	var metal_mat: Material = Visuals.col(Color(0.36, 0.39, 0.44), 0.7, 0.4)
	var beacon_mat: Material = Visuals.col(Color(0.8, 0.12, 0.1), 0.1, 0.4, Color(1.0, 0.2, 0.14), 4.0)
	# Parapet rails.
	var rail_h: float = 0.9
	_add_visual_box(visual_root, "ParapetFront", Vector3(size.x + 0.1, rail_h, 0.35), Vector3(0.0, top_y + rail_h * 0.5, -size.z * 0.5 + 0.12), trim_mat, true)
	_add_visual_box(visual_root, "ParapetBack", Vector3(size.x + 0.1, rail_h, 0.35), Vector3(0.0, top_y + rail_h * 0.5, size.z * 0.5 - 0.12), trim_mat, true)
	_add_visual_box(visual_root, "ParapetLeft", Vector3(0.35, rail_h, size.z - 0.5), Vector3(-size.x * 0.5 + 0.12, top_y + rail_h * 0.5, 0.0), trim_mat, true)
	_add_visual_box(visual_root, "ParapetRight", Vector3(0.35, rail_h, size.z - 0.5), Vector3(size.x * 0.5 - 0.12, top_y + rail_h * 0.5, 0.0), trim_mat, true)
	# Mechanical penthouse.
	var ph_w: float = clampf(size.x * 0.36, 3.2, 6.4)
	var ph_d: float = clampf(size.z * 0.3, 2.8, 5.2)
	var ph_h: float = 2.6
	_add_visual_box(visual_root, "Penthouse", Vector3(ph_w, ph_h, ph_d), Vector3(-size.x * 0.14, top_y + ph_h * 0.5, -size.z * 0.12), roof_mat, true)
	_add_visual_box(visual_root, "PenthouseCap", Vector3(ph_w + 0.5, 0.22, ph_d + 0.5), Vector3(-size.x * 0.14, top_y + ph_h + 0.11, -size.z * 0.12), trim_mat, true)
	# Vents / AC units.
	for k in 2:
		var vx: float = size.x * (0.2 + 0.16 * float(k))
		var vz: float = size.z * (0.22 - 0.1 * float(k))
		_add_visual_box(visual_root, "RoofUnit%d" % k, Vector3(1.5, 0.9, 1.2), Vector3(vx, top_y + 0.45, vz), metal_mat, true)
	# Antenna mast + crossbars + aviation beacon.
	var mast_x: float = size.x * 0.26
	var mast_z: float = -size.z * 0.2
	var mast_h: float = 7.5 + float((tier_index * 3 + variant * 5) % 4) * 1.6
	var mast := MeshInstance3D.new()
	mast.name = "AntennaMast"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.07
	cyl.bottom_radius = 0.16
	cyl.height = mast_h
	cyl.radial_segments = 8
	cyl.rings = 1
	cyl.material = metal_mat
	mast.mesh = cyl
	mast.position = Vector3(mast_x, top_y + mast_h * 0.5, mast_z)
	mast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual_root.add_child(mast)
	_add_visual_box(visual_root, "MastBarA", Vector3(1.7, 0.08, 0.08), Vector3(mast_x, top_y + mast_h * 0.72, mast_z), metal_mat, false)
	_add_visual_box(visual_root, "MastBarB", Vector3(1.1, 0.08, 0.08), Vector3(mast_x, top_y + mast_h * 0.86, mast_z), metal_mat, false)
	if variant != 3:
		(load("res://city/city_details.gd") as GDScript).living_roof(visual_root, size)
	var beacon := MeshInstance3D.new()
	beacon.name = "Beacon"
	var sphere := SphereMesh.new()
	sphere.radius = 0.2
	sphere.height = 0.4
	sphere.radial_segments = 10
	sphere.rings = 5
	sphere.material = beacon_mat
	beacon.mesh = sphere
	beacon.position = Vector3(mast_x, top_y + mast_h + 0.12, mast_z)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual_root.add_child(beacon)
