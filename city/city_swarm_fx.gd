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
	m.setup(radius, duration, mat(color, &"fill"), mat(color, &"mid"), mat(color, &"bright"), mat(color, &"white"), unit_torus(), unit_disc(), fill)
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
	n.setup(length, width, mat(color, &"dim"), mat(color, &"mid"), mat(color, &"white"), unit_box())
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
	n.setup(radius, duration, mat(color, &"bright"), mat(color, &"white"), mat(color, &"col"), unit_torus(), unit_box(), column, col_height)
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
class GroundMarker extends Node3D:
	var _radius: float = 1.0
	var _dur: float = 1.0
	var _t: float = 0.0
	var _state: int = 0  # 0 telegraph, 1 detonate flash, 2 fizzle
	var _flash_t: float = 0.0
	var _flash_dur: float = 0.26
	var _ring: MeshInstance3D
	var _close: MeshInstance3D
	var _fill: MeshInstance3D
	var _m_white: Material

	func setup(radius: float, duration: float, m_fill: Material, m_ring: Material, m_bright: Material, m_white: Material, torus: Mesh, disc: Mesh, with_fill: bool) -> void:
		_radius = maxf(radius, 0.2)
		_dur = maxf(duration, 0.05)
		_m_white = m_white
		_t = 0.0
		_state = 0
		_flash_t = 0.0
		if with_fill:
			_fill = MeshInstance3D.new()
			_fill.mesh = disc
			_fill.material_override = m_fill
			_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_fill.scale = Vector3(_radius * 0.95, 0.02, _radius * 0.95)
			_fill.position = Vector3(0.0, 0.035, 0.0)
			_fill.transparency = 0.30
			add_child(_fill)
		_ring = MeshInstance3D.new()
		_ring.mesh = torus
		_ring.material_override = m_ring
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.scale = Vector3(_radius, 2.2, _radius)
		_ring.position = Vector3(0.0, 0.06, 0.0)
		add_child(_ring)
		_close = MeshInstance3D.new()
		_close.mesh = torus
		_close.material_override = m_bright
		_close.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_close.scale = Vector3(_radius * 1.6, 2.2, _radius * 1.6)
		_close.position = Vector3(0.0, 0.075, 0.0)
		add_child(_close)

	func _ready() -> void:
		add_to_group(&"city_swarm_fx")
		_update_telegraph(0.0)

	func _process(delta: float) -> void:
		match _state:
			0:
				_t += delta
				_update_telegraph(delta)
			1:
				_flash_t += delta
				var f: float = clampf(_flash_t / _flash_dur, 0.0, 1.0)
				if _ring != null:
					var s: float = _radius * (1.0 + 0.5 * (f * (2.0 - f)))
					_ring.scale = Vector3(s, 2.6, s)
					_ring.transparency = f
				if _close != null:
					_close.transparency = f
				if f >= 1.0:
					queue_free()
			2:
				_flash_t += delta
				var g: float = clampf(_flash_t / 0.16, 0.0, 1.0)
				if _ring != null:
					_ring.transparency = g
				if _close != null:
					_close.transparency = g
				if g >= 1.0:
					queue_free()

	func _update_telegraph(_delta: float) -> void:
		var k: float = clampf(_t / _dur, 0.0, 1.0)
		var pulse: float = 0.5 + 0.5 * sin(_t * 16.0)
		if _close != null:
			var s: float = _radius * lerpf(1.62, 1.0, k)
			_close.scale = Vector3(s, 2.2, s)
			_close.transparency = clampf(0.30 * (1.0 - k) + 0.08 * pulse, 0.0, 1.0)
		if _ring != null:
			_ring.transparency = clampf(0.08 + 0.22 * pulse, 0.0, 1.0)
		if _fill != null:
			_fill.transparency = clampf(0.30 + 0.40 * (1.0 - k), 0.0, 1.0)

	## True while still in the telegraph (no flash / fizzle started).
	func is_telegraphing() -> bool:
		return _state == 0

	func detonate() -> void:
		if _state != 0:
			return
		_state = 1
		_flash_t = 0.0
		if _fill != null:
			_fill.visible = false
		if _close != null:
			_close.visible = false
		if _ring != null:
			_ring.material_override = _m_white
			_ring.transparency = 0.0
			_ring.scale = Vector3(_radius, 2.6, _radius)

	func fizzle() -> void:
		if _state != 0:
			return
		_state = 2
		_flash_t = 0.0
		if _fill != null:
			_fill.visible = false
		if _close != null:
			_close.visible = false


# ---------------------------------------------------------------------------
# LaneMarker
# ---------------------------------------------------------------------------
class LaneMarker extends Node3D:
	var _outer: MeshInstance3D
	var _core: MeshInstance3D
	var _m_core: Material
	var _m_white: Material
	var _t: float = 0.0
	var _state: int = 0  # 0 telegraph, 1 bloom, 2 fizzle
	var _ft: float = 0.0
	var _fade: float = 0.45
	var _hold: float = 0.10

	func setup(length: float, width: float, m_outer: Material, m_core: Material, m_white: Material, box: Mesh) -> void:
		_m_core = m_core
		_m_white = m_white
		length = maxf(length, 0.5)
		_outer = MeshInstance3D.new()
		_outer.mesh = box
		_outer.material_override = m_outer
		_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_outer.scale = Vector3(width, 0.03, length)
		_outer.position = Vector3(0.0, 0.0, length * 0.5)
		add_child(_outer)
		_core = MeshInstance3D.new()
		_core.mesh = box
		_core.material_override = m_core
		_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_core.scale = Vector3(maxf(width * 0.26, 0.1), 0.045, length)
		_core.position = Vector3(0.0, 0.012, length * 0.5)
		add_child(_core)

	func _ready() -> void:
		add_to_group(&"city_swarm_fx")
		_pulse()

	func _pulse() -> void:
		if _state != 0:
			return
		var a: float = 0.5 + 0.5 * sin(_t * 13.0)
		if _outer != null:
			_outer.transparency = clampf(0.16 + 0.30 * a, 0.0, 1.0)
		if _core != null:
			_core.transparency = clampf(0.02 + 0.44 * (0.5 + 0.5 * sin(_t * 13.0 + 0.8)), 0.0, 1.0)

	func _process(delta: float) -> void:
		match _state:
			0:
				_t += delta
				_pulse()
			1:
				_ft += delta
				if _ft <= _hold:
					return
				var k: float = clampf((_ft - _hold) / maxf(_fade, 0.05), 0.0, 1.0)
				if _core != null:
					_core.transparency = k
				if _outer != null:
					_outer.transparency = k
				if k >= 1.0:
					queue_free()
			2:
				_ft += delta
				var g: float = clampf(_ft / 0.16, 0.0, 1.0)
				if _core != null:
					_core.transparency = g
				if _outer != null:
					_outer.transparency = g
				if g >= 1.0:
					queue_free()

	func is_telegraphing() -> bool:
		return _state == 0

	## Fired: white-hot flash that fades over `fade` seconds.
	func bloom(fade: float = 0.45) -> void:
		if _state != 0:
			return
		_state = 1
		_ft = 0.0
		_fade = maxf(fade, 0.08)
		if _core != null:
			_core.material_override = _m_white
			_core.transparency = 0.0
		if _outer != null:
			_outer.material_override = _m_core
			_outer.transparency = 0.0

	func fizzle() -> void:
		if _state != 0:
			return
		_state = 2
		_ft = 0.0
		if _core != null:
			_core.visible = false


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
class Shock extends Node3D:
	var _ring: MeshInstance3D
	var _col: MeshInstance3D
	var _radius: float = 1.0
	var _dur: float = 0.42
	var _t: float = 0.0
	var _has_col: bool = false
	var _col_w: float = 0.75
	var _col_h: float = 5.2

	func setup(radius: float, duration: float, m_ring: Material, m_white: Material, m_col: Material, torus: Mesh, box: Mesh, column: bool, col_height: float) -> void:
		_radius = maxf(radius, 0.3)
		_dur = maxf(duration, 0.1)
		_has_col = column
		_col_h = maxf(col_height, 1.0)
		_ring = MeshInstance3D.new()
		_ring.mesh = torus
		_ring.material_override = m_ring
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.position = Vector3(0.0, 0.09, 0.0)
		add_child(_ring)
		if column:
			_col = MeshInstance3D.new()
			_col.mesh = box
			_col.material_override = m_col
			_col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_col.position = Vector3(0.0, _col_h * 0.5, 0.0)
			add_child(_col)
		_col_h = maxf(col_height, 1.0)

	func _ready() -> void:
		add_to_group(&"city_swarm_fx")
		_update()

	func _process(delta: float) -> void:
		_t += delta
		if _t >= _dur:
			queue_free()
			return
		_update()

	func _update() -> void:
		var k: float = clampf(_t / _dur, 0.0, 1.0)
		var eased: float = 1.0 - pow(1.0 - k, 2.2)
		if _ring != null:
			var s: float = _radius * (0.22 + 0.85 * eased)
			_ring.scale = Vector3(s, 2.5, s)
			_ring.transparency = clampf(k * 0.95, 0.0, 1.0)
		if _has_col and _col != null:
			var w: float = _col_w * (0.5 + 1.15 * eased)
			_col.scale = Vector3(w, _col_h, w)
			_col.transparency = clampf(pow(k, 0.75), 0.0, 1.0)
