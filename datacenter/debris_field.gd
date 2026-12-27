extends Node3D
## Owns the physics debris chunks + pooled destruction VFX for the datacenter.
##
## Debris: caps live RigidBody3D chunks globally (freeing the oldest when over
## budget), lets physics put settled bodies to sleep, and fades + frees chunks
## after their lifetime.
## VFX: pooled flash lights, dust emitters, spark emitters and scorch marks so
## rapid multi-destruction (boss blast / laser sweep) reuses a small fixed set
## of nodes instead of spawning hundreds of temporary nodes per frame.

# --- Debris budget ---------------------------------------------------------
const MAX_CHUNKS: int = 96
const SHRINK_TIME: float = 0.45
const DEFAULT_LIFE: float = 5.0
const LENS: float = 2.3 ## metres in front of the view that stay clear

# --- Pooled FX budgets -----------------------------------------------------
const MAX_FLASH_LIGHTS: int = 4
const MAX_DUST_EMITTERS: int = 12
const MAX_SPARK_EMITTERS: int = 10
const MAX_SCORCH_MARKS: int = 24
const DUST_LIFETIME: float = 1.35
const SCORCH_FADE_IN: float = 0.28
const SCORCH_HOLD: float = 11.0
const SCORCH_FADE_OUT: float = 1.8

static var _fx_shared_built: bool = false
static var _dust_mesh: QuadMesh
static var _spark_meshes: Dictionary = {}
static var _scorch_mesh: PlaneMesh
static var _scorch_pool_material: StandardMaterial3D

var _last_collapse_frame: int = -1
var _chunks: Array[Dictionary] = []

var _flash_pool: Array[Dictionary] = []
var _dust_pool: Array[CPUParticles3D] = []
var _spark_pool: Array[CPUParticles3D] = []
var _scorch_pool: Array[MeshInstance3D] = []
var _scorch_tweens: Array[Tween] = []
var _dust_cursor: int = 0
var _spark_cursor: int = 0
var _scorch_cursor: int = 0
var _scorch_layer: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 20261219
	_ensure_fx_shared()
	_build_pools()
	set_process(false)


# ---------------------------------------------------------------------------
# Debris chunks
# ---------------------------------------------------------------------------

## Keep isolated collapses detailed and coalesce rubble during simultaneous hits.
func use_coarse_fragments() -> bool:
	var frame := Engine.get_process_frames()
	var simultaneous := frame == _last_collapse_frame
	_last_collapse_frame = frame
	return simultaneous


## Registers a freshly spawned RigidBody3D chunk and enforces the global cap.
func add_chunk(body: RigidBody3D, life: float = DEFAULT_LIFE) -> void:
	if body == null or not is_instance_valid(body):
		return
	if body.get_parent() == null:
		add_child(body)
	if not body.tree_exiting.is_connected(_on_chunk_exiting):
		body.tree_exiting.connect(_on_chunk_exiting.bind(body))
	for m: Node in body.get_children():
		if m is MeshInstance3D:
			(m as MeshInstance3D).layers = 1 # it may have been in the way in its last life
	_chunks.append({
		"body": body,
		"life": maxf(life, SHRINK_TIME + 0.5),
		"meshes": _collect_mesh_children(body),
	})
	set_process(true)
	# Free the oldest chunks when over the global debris budget.
	while _chunks.size() > MAX_CHUNKS:
		var oldest: Dictionary = _chunks.pop_front()
		var old_body: RigidBody3D = oldest.get("body")
		if old_body != null and is_instance_valid(old_body):
			old_body.queue_free()


func _collect_mesh_children(body: RigidBody3D) -> Array:
	var out: Array = []
	for ch in body.get_children():
		if ch is MeshInstance3D:
			out.append(ch)
	return out


## Called by obstacles before spawning a chunk. While under budget returns null
## (caller creates a fresh RigidBody3D); once at budget it hands back the oldest
## live body for in-place re-use (pool/recycle) so big blasts stop allocating
## hundreds of nodes. Recycled bodies still expire and free normally.
func acquire_chunk() -> RigidBody3D:
	if _chunks.size() < MAX_CHUNKS:
		return null
	while not _chunks.is_empty():
		var oldest: Dictionary = _chunks.pop_front()
		var old_body: RigidBody3D = oldest.get("body")
		if old_body != null and is_instance_valid(old_body) and old_body.is_inside_tree() and not old_body.is_queued_for_deletion():
			return old_body
	return null


func get_active_chunk_count() -> int:
	return _chunks.size()


func get_active_chunks() -> Array:
	var out: Array = []
	for e in _chunks:
		var b: RigidBody3D = e.get("body")
		if b != null and is_instance_valid(b):
			out.append(b)
	return out


## Frees every live chunk immediately (does not touch pooled FX).
func clear_all() -> void:
	for e in _chunks:
		var b: RigidBody3D = e.get("body")
		if b != null and is_instance_valid(b):
			b.queue_free()
	_chunks.clear()


func _on_chunk_exiting(body: RigidBody3D) -> void:
	for i in range(_chunks.size() - 1, -1, -1):
		if _chunks[i].get("body") == body:
			_chunks.remove_at(i)
			return


# ---------------------------------------------------------------------------
# Pooled destruction VFX
# ---------------------------------------------------------------------------

## Reuses one of a few pooled flash lights for a destruction flash.
func spawn_flash(world_pos: Vector3, color: Color, energy: float, light_range: float, duration: float) -> void:
	if _flash_pool.is_empty():
		return
	var best: Dictionary = _flash_pool[0]
	var best_score: float = -1.0
	for e in _flash_pool:
		var t: float = float(e.t)
		var dur: float = maxf(float(e.dur), 0.001)
		if t >= dur:
			best = e
			best_score = 2.0 # idle slot wins immediately
			break
		var score: float = t / dur
		if score > best_score:
			best_score = score
			best = e
	var light: OmniLight3D = best.light
	light.global_position = world_pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.visible = true
	best.t = 0.0
	best.dur = maxf(duration, 0.05)
	best.energy = energy
	set_process(true)


## Off: big soft puffs read as white haze over the fight. Chunks, sparks and marks carry the hits.
const CLOUDS: bool = false


## Reuses a pooled dust emitter (fixed 16 puffs) for a dust/smoke burst.
func spawn_dust(world_pos: Vector3, puffs_scale: float, tint: Color) -> void:
	if not CLOUDS:
		return
	if _dust_pool.is_empty():
		return
	var e: CPUParticles3D = _dust_pool[_dust_cursor]
	_dust_cursor = (_dust_cursor + 1) % _dust_pool.size()
	e.scale_amount_min = 0.9 * puffs_scale
	e.scale_amount_max = 1.9 * puffs_scale
	e.emission_sphere_radius = 0.85 * puffs_scale
	e.color = tint
	e.visible = true
	e.global_position = world_pos
	e.restart()
	e.emitting = true


## Reuses a pooled spark emitter (fixed 24 sparks) for impact/collapse sparks.
func spawn_sparks(world_pos: Vector3, kind: StringName, speed_scale: float, life: float, push: Vector3) -> void:
	if _spark_pool.is_empty():
		return
	var e: CPUParticles3D = _spark_pool[_spark_cursor]
	_spark_cursor = (_spark_cursor + 1) % _spark_pool.size()
	e.mesh = _spark_meshes.get(kind, _spark_meshes.get(&"crate", null))
	e.lifetime = clampf(life, 0.2, 1.2)
	e.speed_scale = clampf(speed_scale, 0.5, 1.5)
	var dir: Vector3 = push * 0.8 + Vector3.UP * 0.7
	e.direction = dir.normalized() if dir.length_squared() > 0.01 else Vector3.UP
	e.visible = true
	e.global_position = world_pos
	e.restart()
	e.emitting = true


## Place/reuse a pooled scorch mark on the floor.
func spawn_scorch(world_pos: Vector3, radius: float) -> void:
	if _scorch_pool.is_empty():
		return
	var idx: int = _scorch_cursor
	_scorch_cursor = (_scorch_cursor + 1) % _scorch_pool.size()
	var mi: MeshInstance3D = _scorch_pool[idx]
	_scorch_layer = (_scorch_layer + 1) % 6
	# Soft fade-in, long hold, soft fade-out (tween bound to the pooled mesh so
	# it needs no per-frame tracking and dies cleanly with the pool).
	if idx < _scorch_tweens.size():
		var old_tw: Tween = _scorch_tweens[idx]
		if old_tw != null and old_tw.is_valid():
			old_tw.kill()
	mi.global_position = Vector3(world_pos.x, 0.018 + float(_scorch_layer) * 0.002, world_pos.z)
	mi.rotation.y = _rng.randf() * TAU
	var sx: float = radius * _rng.randf_range(1.45, 2.05)
	var sz: float = radius * _rng.randf_range(1.45, 2.05)
	mi.scale = Vector3(sx, 1.0, sz)
	mi.transparency = 0.82
	mi.visible = true
	var tw: Tween = mi.create_tween()
	tw.tween_property(mi, ^"transparency", 0.0, SCORCH_FADE_IN).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(SCORCH_HOLD)
	tw.tween_property(mi, ^"transparency", 1.0, SCORCH_FADE_OUT).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.hide)
	if idx < _scorch_tweens.size():
		_scorch_tweens[idx] = tw


## Snapshot of FX pool usage (tests / debugging).
func get_fx_stats() -> Dictionary:
	var active_flashes: int = 0
	for e in _flash_pool:
		if float(e.t) < float(e.dur):
			active_flashes += 1
	var scorch_visible: int = 0
	for s in _scorch_pool:
		if s.visible:
			scorch_visible += 1
	return {
		"chunks": _chunks.size(),
		"flash_pool": _flash_pool.size(),
		"flashes_active": active_flashes,
		"dust_pool": _dust_pool.size(),
		"spark_pool": _spark_pool.size(),
		"scorch_pool": _scorch_pool.size(),
		"scorch_visible": scorch_visible,
	}


func _build_pools() -> void:
	for i in MAX_FLASH_LIGHTS:
		var light := OmniLight3D.new()
		light.name = "PoolFlash%d" % i
		light.visible = false
		light.light_energy = 0.0
		light.shadow_enabled = false
		light.omni_attenuation = 1.3
		light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(light)
		_flash_pool.append({"light": light, "t": 1.0, "dur": 0.0, "energy": 0.0})

	for i in MAX_DUST_EMITTERS:
		var p := CPUParticles3D.new()
		p.name = "PoolDust%d" % i
		p.mesh = _dust_mesh
		p.amount = 16
		p.lifetime = DUST_LIFETIME
		p.one_shot = true
		p.explosiveness = 0.85
		p.randomness = 0.6
		p.local_coords = false
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 1.0
		p.direction = Vector3.UP
		p.spread = 85.0
		p.initial_velocity_min = 0.8
		p.initial_velocity_max = 3.2
		p.gravity = Vector3(0.0, 0.35, 0.0)
		p.damping_min = 2.0
		p.damping_max = 3.2
		p.scale_amount_min = 1.2
		p.scale_amount_max = 2.2
		p.angle_min = 0.0
		p.angle_max = 360.0
		p.color = Color(0.42, 0.47, 0.55, 0.42)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		p.emitting = false
		p.visible = false
		add_child(p)
		_dust_pool.append(p)

	for i in MAX_SPARK_EMITTERS:
		var p := CPUParticles3D.new()
		p.name = "PoolSparks%d" % i
		p.mesh = _spark_meshes[&"rack"]
		p.amount = 24
		p.lifetime = 0.65
		p.one_shot = true
		p.explosiveness = 0.95
		p.randomness = 0.55
		p.local_coords = false
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.3
		p.direction = Vector3.UP
		p.spread = 75.0
		p.initial_velocity_min = 3.5
		p.initial_velocity_max = 9.5
		p.gravity = Vector3(0.0, -16.0, 0.0)
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.1
		p.particle_flag_align_y = true
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		p.emitting = false
		p.visible = false
		add_child(p)
		_spark_pool.append(p)

	for i in MAX_SCORCH_MARKS:
		var mi := MeshInstance3D.new()
		mi.name = "PoolScorch%d" % i
		mi.mesh = _scorch_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mi.transparency = 0.0
		add_child(mi)
		_scorch_pool.append(mi)
		_scorch_tweens.append(null)


func _process(delta: float) -> void:
	# ---- Debris lifetimes / shrink-out / cleanup ----
	var cam: Camera3D = get_viewport().get_camera_3d()
	var eye: Vector3 = cam.global_position if cam != null else Vector3.INF
	var see: Vector3 = -cam.global_basis.z if cam != null else Vector3.FORWARD
	var i: int = _chunks.size() - 1
	while i >= 0:
		var e: Dictionary = _chunks[i]
		var b: RigidBody3D = e.get("body")
		if b == null or not is_instance_valid(b) or not b.is_inside_tree():
			_chunks.remove_at(i)
			i -= 1
			continue
		e.life = float(e.life) - delta
		var remaining: float = e.life
		if remaining <= 0.0:
			_chunks.remove_at(i)
			b.queue_free()
			i -= 1
			continue
		_out_of_the_way(e, b, eye, see)
		if remaining <= SHRINK_TIME:
			# Fade the visuals while rubble continues to settle on the floor.
			var k: float = remaining / SHRINK_TIME
			var fade: float = 1.0 - k
			var meshes: Array = e.meshes
			for m in meshes:
				if is_instance_valid(m):
					(m as MeshInstance3D).transparency = fade
		i -= 1

	# ---- Pooled flash lights ----
	var flash_active: bool = false
	for fe in _flash_pool:
		var light: OmniLight3D = fe.light
		if light == null or not is_instance_valid(light):
			continue
		var t: float = float(fe.t)
		var dur: float = float(fe.dur)
		if t < dur:
			t += delta
			fe.t = t
			if t >= dur:
				light.visible = false
				light.light_energy = 0.0
			else:
				flash_active = true
				var k: float = 1.0 - t / dur
				light.light_energy = float(fe.energy) * k * k
	# Idle sleep: no per-frame work when there is no debris or active flash.
	if _chunks.is_empty() and not flash_active:
		set_process(false)


## What lies between here and there goes now, the way it would have later.
func clear_between(from: Vector3, to: Vector3) -> void:
	var a := Vector2(from.x, from.z)
	var z := Vector2(to.x, to.z)
	for e: Dictionary in _chunks:
		var b: RigidBody3D = e.get("body")
		if b == null or not is_instance_valid(b):
			continue
		var at := Vector2(b.global_position.x, b.global_position.z)
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, z)) < 7.0:
			e.life = minf(float(e.life), SHRINK_TIME)


## Nothing solid between the lens and him: a piece that is about to fill the
## picture is only its shadow until it has gone by.
func _out_of_the_way(e: Dictionary, b: RigidBody3D, eye: Vector3, see: Vector3) -> void:
	var to: Vector3 = b.global_position - eye
	var hide: bool = false
	if to.length_squared() < 42.0:
		if not e.has("half"):
			var mi: MeshInstance3D = e.meshes[0] if not e.meshes.is_empty() else null
			e.half = mi.mesh.get_aabb().size * 0.5 if mi != null and mi.mesh != null else Vector3.ONE * 0.5
		# How far along the view it comes nearest, and how far it then is from the piece.
		var half: Vector3 = e.half
		var at: Vector3 = b.global_transform.affine_inverse() * (eye + see * clampf(to.dot(see), 0.0, LENS))
		hide = (at - at.clamp(-half, half)).length() < (0.95 if e.get("hid", false) else 0.70)
	if hide == bool(e.get("hid", false)):
		return
	e.hid = hide
	for m: Variant in e.meshes:
		if is_instance_valid(m):
			(m as MeshInstance3D).layers = 0 if hide else 1


# ---------------------------------------------------------------------------
# Shared FX resources
# ---------------------------------------------------------------------------

static func _make_glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


static func _make_spark_mesh(color: Color, size: Vector3 = Vector3(0.055, 0.32, 0.055)) -> BoxMesh:
	var mat := _make_glow_mat(color, 6.0)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	return mesh


static func _make_dust_texture() -> ImageTexture:
	var size: int = 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		var v: float = (float(y) + 0.5) / float(size) * 2.0 - 1.0
		for x in size:
			var u: float = (float(x) + 0.5) / float(size) * 2.0 - 1.0
			var r: float = sqrt(u * u + v * v)
			var base: float = clampf(1.0 - r, 0.0, 1.0)
			var wisps: float = 0.74 + 0.26 * sin(u * 7.3 + v * 4.1) * sin(v * 6.7 - u * 3.2)
			var a: float = clampf(pow(base, 1.55) * wisps, 0.0, 1.0) * 0.9
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static func _make_scorch_texture() -> ImageTexture:
	var size: int = 96
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		var v: float = (float(y) + 0.5) / float(size) * 2.0 - 1.0
		for x in size:
			var u: float = (float(x) + 0.5) / float(size) * 2.0 - 1.0
			var r: float = sqrt(u * u + v * v)
			var ang: float = atan2(v, u)
			var streak: float = 0.78 + 0.14 * sin(ang * 9.0 + r * 5.0) + 0.08 * sin(ang * 23.0 + 1.7)
			var edge: float = clampf(1.0 - r, 0.0, 1.0)
			var a: float = clampf(pow(edge, 1.4) * streak * 1.25, 0.0, 1.0) * 0.86
			# Dark charred core wrapped in a warm ash/soot burn ring so blasts and
			# laser cuts stay readable on the dark navy floor tiles.
			var ring: float = smoothstep(0.28, 0.56, r) * (1.0 - smoothstep(0.64, 0.92, r))
			var col: Color = Color(0.012, 0.011, 0.013).lerp(Color(0.22, 0.13, 0.07), clampf(ring * (0.55 + 0.45 * streak), 0.0, 1.0))
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return ImageTexture.create_from_image(img)


static func _ensure_fx_shared() -> void:
	if _fx_shared_built:
		return
	_fx_shared_built = true
	# Soft billboarded smoke puff (radial-alpha texture) instead of hard low-poly
	# spheres: reads as diffuse dust/smoke and blends smoothly over the scene.
	var dust_quad := QuadMesh.new()
	dust_quad.size = Vector2(1.0, 1.0)
	var dust_mat := StandardMaterial3D.new()
	dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.vertex_color_use_as_albedo = true
	dust_mat.albedo_texture = _make_dust_texture()
	dust_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dust_mat.billboard_keep_scale = true
	dust_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dust_mat.disable_receive_shadows = true
	dust_mat.proximity_fade_enabled = false
	dust_quad.material = dust_mat
	_dust_mesh = dust_quad

	_spark_meshes = {
		&"rack": _make_spark_mesh(Color(0.3, 0.82, 1.0)),
		&"pillar": _make_spark_mesh(Color(1.0, 0.62, 0.22)),
		&"crate": _make_spark_mesh(Color(1.0, 0.62, 0.22)),
		&"steel": _make_spark_mesh(Color(1.0, 0.66, 0.30), Vector3(0.014, 0.13, 0.014)),
	}

	# Scorch decal-like floor quad with generated radial soot texture.
	_scorch_pool_material = StandardMaterial3D.new()
	_scorch_pool_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_scorch_pool_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_scorch_pool_material.albedo_texture = _make_scorch_texture()
	_scorch_pool_material.albedo_color = Color(1.0, 1.0, 1.0, 0.88)
	_scorch_pool_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_scorch_pool_material.disable_receive_shadows = true
	_scorch_pool_material.render_priority = 1
	_scorch_mesh = PlaneMesh.new()
	_scorch_mesh.size = Vector2(1.0, 1.0)
	_scorch_mesh.material = _scorch_pool_material
