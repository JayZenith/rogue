extends RefCounted
## Shared-mesh, shared-material VFX for the city swarm maneuvers.
##
## One additive/unshaded material per (role colour, intensity) plus a handful
## of unit meshes (box, torus, disc, sphere) are reused by every telegraph
## marker, lane strip, relay link, shock ring and suppression wave. Instances
## fade through GeometryInstance3D.transparency, so nothing clones materials at
## runtime (Intel Iris Xe friendly). Every node frees itself; cancel paths call
## fizzle()/release() so nothing lingers after a maneuver is broken.
##
## All factory functions take the host node and a world-space ground position;
## nodes are added to the host and positioned in global space, so they work
## with any parent transform (CityEncounter is a child of CityWorld at 2400,0,0).

const GROUP_FX: StringName = &"city_swarm_fx"

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}

# --- Shared resource caches -------------------------------------------------
static func release_caches() -> void:
	_mats.clear()
	_looks.clear()
	_meshes.clear()


static func mat(color: Color, style: StringName = &"mid") -> StandardMaterial3D:
	var key: String = "%d:%s" % [color.to_rgba32(), String(style)]
	if _mats.has(key):
		return _mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	m.disable_ambient_light = true
	var br: float = 1.9
	var alpha: float = 0.55
	var c: Color = color
	match style:
		&"dim":
			br = 1.2
			alpha = 0.30
		&"fill":
			br = 1.1
			alpha = 0.20
		&"mid":
			br = 1.9
			alpha = 0.55
		&"bright":
			br = 3.0
			alpha = 0.92
		&"white":
			br = 4.2
			alpha = 0.96
			c = color.lerp(Color(1.0, 0.97, 0.9), 0.55)
		&"col":
			br = 2.4
			alpha = 0.30
	m.albedo_color = Color(c.r * br, c.g * br, c.b * br, alpha)
	_mats[key] = m
	return m


static func unit_plane() -> PlaneMesh:
	if not _meshes.has(&"plane"):
		var m := PlaneMesh.new()
		m.size = Vector2.ONE
		_meshes[&"plane"] = m
	return _meshes[&"plane"] as PlaneMesh


const HEAD: String = "shader_type spatial;\nrender_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;\nuniform float k = 0.0;\nvoid fragment() {\n"
static var _looks: Dictionary = {}

static func _look(key: StringName, body: String) -> ShaderMaterial:
	if not _looks.has(key):
		var sh := Shader.new()
		sh.code = HEAD + body + "}"
		_looks[key] = sh
	var m := ShaderMaterial.new()
	m.shader = _looks[key]
	return m


## A shadow: round, or a long one.
static func gloom(long: bool) -> ShaderMaterial:
	if long:
		return _look(&"long", "	float d = abs(UV.x - 0.5) * 2.0;\n	ALBEDO = vec3(0.0);\n	ALPHA = 0.86 * k * smoothstep(1.0, 0.25, d) * smoothstep(0.0, 0.06, UV.y) * smoothstep(1.0, 0.90, UV.y);\n")
	return _look(&"round", "	float d = length(UV - 0.5) * 2.0;\n	ALBEDO = vec3(0.0);\n	ALPHA = 0.90 * k * smoothstep(1.0, mix(0.1, 0.55, k), d);\n")


static func dust() -> ShaderMaterial:
	return _look(&"dust", "	vec2 p = (UV - 0.5) * 2.0;\n	float d = length(p);\n	float a = atan(p.y, p.x);\n	float torn = 0.72 + 0.16 * sin(a * 7.0 + d * 5.0) + 0.12 * sin(a * 17.0 - d * 9.0);\n	ALBEDO = vec3(0.30, 0.28, 0.27);\n	ALPHA = 0.42 * k * k * torn * smoothstep(0.35, 0.80, d) * smoothstep(1.0, 0.84, d);\n")


static func unit_box() -> BoxMesh:
	if _meshes.has(&"box"):
		return _meshes[&"box"] as BoxMesh
	var m := BoxMesh.new()
	m.size = Vector3.ONE
	_meshes[&"box"] = m
	return m


static func unit_torus() -> TorusMesh:
	if _meshes.has(&"torus"):
		return _meshes[&"torus"] as TorusMesh
	var m := TorusMesh.new()
	m.inner_radius = 0.9
	m.outer_radius = 1.0
	m.rings = 28
	m.ring_segments = 5
	_meshes[&"torus"] = m
	return m


static func unit_disc() -> CylinderMesh:
	if _meshes.has(&"disc"):
		return _meshes[&"disc"] as CylinderMesh
	var m := CylinderMesh.new()
	m.top_radius = 1.0
	m.bottom_radius = 1.0
	m.height = 1.0
	m.radial_segments = 28
	m.rings = 1
	_meshes[&"disc"] = m
	return m


static func unit_sphere() -> SphereMesh:
	if _meshes.has(&"sphere"):
		return _meshes[&"sphere"] as SphereMesh
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 12
	m.rings = 6
	_meshes[&"sphere"] = m
	return m


static func _mi(mesh: Mesh, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _valid(host: Node) -> bool:
	return host != null and is_instance_valid(host) and host.is_inside_tree()


# --- Factories --------------------------------------------------------------
## Ground telegraph: dim fill disc + outer ring + a bright ring that closes in
## on the edge as detonation approaches. detonate() flashes & frees; fizzle()
## just fades out (cancel path).
static func spawn_marker(host: Node, pos: Vector3, color: Color, radius: float, duration: float, fill: bool = true) -> GroundMarker:
	if not _valid(host):
		return null
	var m := GroundMarker.new()
	m.setup(radius, duration, gloom(false), unit_plane())
	host.add_child(m)
	m.global_position = Vector3(pos.x, pos.y, pos.z)
	return m


## A marker that goes off by itself when its time is up.
static func spawn_timed(host: Node, pos: Vector3, color: Color, radius: float, duration: float) -> void:
	var m := spawn_marker(host, pos, color, radius, duration)
	if m != null:
		m.create_tween().tween_callback(m.detonate).set_delay(duration)


## Ground lane telegraph: additive strip with a hot core line. bloom() flashes
## on fire and fades; fizzle() fades out on cancel.
static func spawn_lane(host: Node, from: Vector3, dir: Vector3, length: float, width: float, color: Color, ground_y: float) -> LaneMarker:
	if not _valid(host):
		return null
	var d: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if d.length_squared() < 0.0001:
		d = Vector3(0.0, 0.0, 1.0)
	d = d.normalized()
	var n := LaneMarker.new()
	n.setup(length, width, gloom(true), unit_plane())
	host.add_child(n)
	n.global_position = Vector3(from.x, ground_y + 0.085, from.z)
	n.rotation.y = atan2(d.x, d.z)
	return n


## Thin additive beam between two world points (command/relay link).
static func spawn_link(host: Node, a: Vector3, b: Vector3, color: Color, thickness: float = 0.07) -> LinkBeam:
	if not _valid(host):
		return null
	var n := LinkBeam.new()
	n.setup(thickness, mat(color, &"mid"), unit_box())
	host.add_child(n)
	n.set_points(a, b)
	return n


## Expanding ground shock ring with optional vertical energy column.
static func spawn_shock(host: Node, pos: Vector3, color: Color, radius: float, duration: float = 0.42, column: bool = false, col_height: float = 5.2) -> Shock:
	if not _valid(host):
		return null
	var n := Shock.new()
	n.setup(radius, duration, dust(), unit_plane())
	host.add_child(n)
	n.global_position = Vector3(pos.x, pos.y, pos.z)
	return n


## Rolling suppression wave visual (vertical wall + core + ground bar).
static func spawn_wave(host: Node, pos: Vector3, dir: Vector3, color: Color, half_width: float, height: float, ground_y: float) -> WaveVisual:
	if not _valid(host):
		return null
	var d: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if d.length_squared() < 0.0001:
		d = Vector3(0.0, 0.0, 1.0)
	d = d.normalized()
	var n := WaveVisual.new()
	n.setup(half_width, height, mat(color, &"mid"), mat(color, &"bright"), mat(color, &"dim"), unit_box())
	host.add_child(n)
	n.global_position = Vector3(pos.x, ground_y, pos.z)
	n.rotation.y = atan2(d.x, d.z)
	return n


# ---------------------------------------------------------------------------
# GroundMarker
# ---------------------------------------------------------------------------
## Nothing is drawn on the floor for you. What is coming down has a shadow, and
## it gathers under it. That is all there is to go by, and it is enough.
class GroundMarker extends Node3D:
	var _dur: float = 1.0
	var _t: float = 0.0
	var _over: float = -1.0
	var _m: ShaderMaterial

	func setup(radius: float, duration: float, look: ShaderMaterial, plane: Mesh) -> void:
		_dur = maxf(duration, 0.05)
		_m = look
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.material_override = _m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3(radius * 2.7, 1.0, radius * 2.7)
		mi.position.y = 0.07
		add_child(mi)

	func _ready() -> void:
		add_to_group(&"city_swarm_fx")

	func _process(delta: float) -> void:
		_t += delta
		var k: float = minf(_t / _dur, 1.0)
		if _over >= 0.0:
			_over += delta
			if _over > 0.25:
				queue_free()
				return
			k *= 1.0 - _over / 0.25
		_m.set_shader_parameter(&"k", k)

	func is_telegraphing() -> bool:
		return _over < 0.0

	func detonate() -> void:
		if _over < 0.0:
			_over = 0.0

	func fizzle() -> void:
		detonate()


# ---------------------------------------------------------------------------
# LaneMarker
# ---------------------------------------------------------------------------
class LaneMarker extends Node3D:
	var _t: float = 0.0
	var _over: float = -1.0
	var _m: ShaderMaterial

	func setup(length: float, width: float, look: ShaderMaterial, plane: Mesh) -> void:
		length = maxf(length, 0.5)
		_m = look
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.material_override = _m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3(width * 2.4, 1.0, length)
		mi.position.z = length * 0.5
		add_child(mi)

	func _ready() -> void:
		add_to_group(&"city_swarm_fx")

	func _process(delta: float) -> void:
		_t += delta
		var k: float = minf(_t / 0.35, 1.0)
		if _over >= 0.0:
			_over += delta
			if _over > 0.35:
				queue_free()
				return
			k *= 1.0 - _over / 0.35
		_m.set_shader_parameter(&"k", k)

	func is_telegraphing() -> bool:
		return _over < 0.0

	func bloom(_fade: float = 0.45) -> void:
		fizzle()

	func fizzle() -> void:
		if _over < 0.0:
			_over = 0.0


# ---------------------------------------------------------------------------
# LinkBeam
# ---------------------------------------------------------------------------
class LinkBeam extends Node3D:
	var _mi: MeshInstance3D
	var _releasing: bool = false
	var _ft: float = 0.0
	var _fade: float = 0.25

	func setup(thickness: float, material: Material, box: Mesh) -> void:
		_mi = MeshInstance3D.new()
		_mi.mesh = box
		_mi.material_override = material
		_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mi.scale = Vector3(maxf(thickness, 0.02), maxf(thickness, 0.02), 1.0)
		add_child(_mi)

	func _ready() -> void:
		add_to_group(&"city_swarm_fx")

	func set_points(a: Vector3, b: Vector3) -> void:
		var d: Vector3 = b - a
		var l: float = d.length()
		if l < 0.05:
			visible = false
			return
		visible = true
		global_position = (a + b) * 0.5
		var up: Vector3 = Vector3.UP if absf(d.y / l) < 0.95 else Vector3.FORWARD
		look_at(b, up)
		scale = Vector3(1.0, 1.0, l)

	func release(fade: float = 0.25) -> void:
		if _releasing:
			return
		_releasing = true
		_ft = 0.0
		_fade = maxf(fade, 0.05)

	func _process(delta: float) -> void:
		if not _releasing:
			return
		_ft += delta
		var k: float = clampf(_ft / _fade, 0.0, 1.0)
		if _mi != null:
			_mi.transparency = k
		if k >= 1.0:
			queue_free()


# ---------------------------------------------------------------------------
# WaveVisual (rolling suppression wave)
# ---------------------------------------------------------------------------
class WaveVisual extends Node3D:
	var _wall: MeshInstance3D
	var _core: MeshInstance3D
	var _base: MeshInstance3D
	var _releasing: bool = false
	var _ft: float = 0.0
	var _fade: float = 0.25

	func setup(half_width: float, height: float, m_mid: Material, m_bright: Material, m_dim: Material, box: Mesh) -> void:
		var w: float = maxf(half_width, 0.3) * 2.0
		var h: float = maxf(height, 0.5)
		_wall = MeshInstance3D.new()
		_wall.mesh = box
		_wall.material_override = m_mid
		_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_wall.scale = Vector3(w, h * 0.96, 0.32)
		_wall.position = Vector3(0.0, h * 0.48, 0.0)
		add_child(_wall)
		_core = MeshInstance3D.new()
		_core.mesh = box
		_core.material_override = m_bright
		_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_core.scale = Vector3(w * 0.78, h * 0.6, 0.2)
		_core.position = Vector3(0.0, h * 0.32, 0.02)
		add_child(_core)
		_base = MeshInstance3D.new()
		_base.mesh = box
		_base.material_override = m_dim
		_base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_base.scale = Vector3(w * 1.06, 0.05, 1.25)
		_base.position = Vector3(0.0, 0.04, 0.0)
		add_child(_base)

	func _ready() -> void:
		add_to_group(&"city_swarm_fx")

	func set_alpha(t: float) -> void:
		var v: float = clampf(t, 0.0, 1.0)
		if _wall != null:
			_wall.transparency = v
		if _core != null:
			_core.transparency = v
		if _base != null:
			_base.transparency = v

	func release(fade: float = 0.25) -> void:
		if _releasing:
			return
		_releasing = true
		_ft = 0.0
		_fade = maxf(fade, 0.05)

	func _process(delta: float) -> void:
		if not _releasing:
			return
		_ft += delta
		var k: float = clampf(_ft / _fade, 0.0, 1.0)
		set_alpha(k)
		if k >= 1.0:
			queue_free()


# ---------------------------------------------------------------------------
# Shock (expanding ring + optional vertical column)
# ---------------------------------------------------------------------------
## Dust, thrown outwards along the ground.
class Shock extends Node3D:
	var _radius: float = 1.0
	var _dur: float = 0.42
	var _t: float = 0.0
	var _m: ShaderMaterial
	var _mesh: MeshInstance3D

	func setup(radius: float, duration: float, look: ShaderMaterial, plane: Mesh) -> void:
		_radius = maxf(radius, 0.3)
		_dur = maxf(duration, 0.1) * 1.7
		_m = look
		_mesh = MeshInstance3D.new()
		_mesh.mesh = plane
		_mesh.material_override = _m
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh.position.y = 0.10
		_mesh.scale = Vector3.ONE * 0.2
		add_child(_mesh)

	func _ready() -> void:
		add_to_group(&"city_swarm_fx")

	func _process(delta: float) -> void:
		_t += delta
		var k: float = _t / _dur
		if k >= 1.0:
			queue_free()
			return
		var s: float = _radius * 2.4 * (0.25 + 0.75 * (1.0 - pow(1.0 - k, 3.0)))
		_mesh.scale = Vector3(s, 1.0, s)
		_m.set_shader_parameter(&"k", 1.0 - k)


