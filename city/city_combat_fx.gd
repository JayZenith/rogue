extends RefCounted
## Lightweight, self-freeing combat FX for the city squad encounter.
## Pure code (no assets): additive flash sphere, expanding shock ring, CPU
## debris chunks and a short OmniLight pop. Every effect lives < 1s and frees
## itself, so nothing leaks or piles up across the 1v5 fight.

const DEFAULT_DURATION: float = 0.62


static func spawn_burst(host: Node, pos: Vector3, color: Color, power: float = 0.5, boss: bool = false) -> void:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	var fx := Burst.new()
	fx.configure(color, power, boss)
	host.add_child(fx)
	fx.global_position = pos


## Tiny additive pop (telegraph ignition, dash puff, arrival pulse).
static func spawn_pulse(host: Node, pos: Vector3, color: Color, radius: float = 0.5, duration: float = 0.28) -> void:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	var fx := Pulse.new()
	fx.configure(color, radius, duration)
	host.add_child(fx)
	fx.global_position = pos


class Kit:
	## Hot in the middle and gone at the edge. Every flash is this, tinted.
	const ORB: String = """
	shader_type spatial;
	render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
	uniform vec3 tint = vec3(1.0, 0.3, 0.1);
	uniform float a = 1.0;
	void fragment() {
		float f = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
		ALBEDO = (tint * pow(f, 2.6) + vec3(1.0, 0.86, 0.70) * 2.2 * pow(f, 9.0) * min(max(tint.r, tint.b) * 0.4, 1.0)) * a;
	}
	"""
	static var _orb: Shader
	static var _streak: Mesh

	static func orb(tint: Color, bright: float) -> ShaderMaterial:
		if _orb == null:
			_orb = Shader.new()
			_orb.code = ORB
		var m := ShaderMaterial.new()
		m.shader = _orb
		m.set_shader_parameter(&"tint", Vector3(tint.r, tint.g, tint.b) * bright)
		return m


	## Sparks: drawn out along the way they are going, and they fall.
	static func sparks(count: int, fast: float, secs: float, color: Color) -> CPUParticles3D:
		if _streak == null:
			var b := BoxMesh.new()
			b.size = Vector3(0.022, 0.42, 0.022)
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.vertex_color_use_as_albedo = true
			m.disable_receive_shadows = true
			b.material = m
			_streak = b
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.97
		p.amount = count
		p.lifetime = secs
		p.randomness = 0.5
		p.direction = Vector3.UP
		p.spread = 180.0
		p.initial_velocity_min = fast * 0.35
		p.initial_velocity_max = fast
		p.gravity = Vector3(0, -17, 0)
		p.damping_min = 2.0
		p.damping_max = 7.0
		p.particle_flag_align_y = true
		p.scale_amount_min = 0.4
		p.scale_amount_max = 1.0
		var thin := Curve.new()
		thin.add_point(Vector2(0, 1))
		thin.add_point(Vector2(0.55, 0.7))
		thin.add_point(Vector2(1, 0))
		p.scale_amount_curve = thin
		p.color = Color(color.r * 3.4 + 0.9, color.g * 3.4 + 0.5, color.b * 3.4 + 0.2)
		p.mesh = _streak
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return p


static func spawn_sparks(host: Node, pos: Vector3, color: Color, count: int = 8, fast: float = 9.0) -> void:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	var p := Kit.sparks(count, fast, 0.45, color)
	host.add_child(p)
	p.global_position = pos
	p.restart()
	p.finished.connect(p.queue_free)


class Burst extends Node3D:
	var _color: Color = Color(1.0, 0.4, 0.15)
	var _power: float = 0.5
	var _boss: bool = false
	var _t: float = 0.0
	var _dur: float = 0.62
	var _flash: MeshInstance3D
	var _flash_mat: ShaderMaterial
	var _ring: MeshInstance3D
	var _ring_mat: StandardMaterial3D
	var _light: OmniLight3D
	var _light_energy: float = 4.0
	var _debris: CPUParticles3D

	func configure(color: Color, power: float, boss: bool) -> void:
		_color = color
		_power = clampf(power, 0.0, 1.0)
		_boss = boss
		_dur = 0.5 + 0.25 * _power

		# Hot core flash.
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		sphere.radial_segments = 16
		sphere.rings = 8
		_flash_mat = Kit.orb(_color.lerp(Color(1.0, 0.75, 0.45), 0.25), 4.2)
		sphere.material = _flash_mat
		_flash = MeshInstance3D.new()
		_flash.name = "Flash"
		_flash.mesh = sphere
		_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_flash)

		# Ground-parallel shock ring.
		var torus := TorusMesh.new()
		torus.inner_radius = 0.62
		torus.outer_radius = 0.8
		torus.rings = 24
		torus.ring_segments = 6
		_ring_mat = _mat(_color, 3.0)
		torus.material = _ring_mat
		_ring = MeshInstance3D.new()
		_ring.name = "ShockRing"
		_ring.mesh = torus
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ring)

		# Debris chunks.
		_debris = Kit.sparks(34 if _boss else 20, 11.0 + 9.0 * _power, 0.5 + 0.2 * _power, _color)
		_debris.name = "Debris"
		add_child(_debris)

		# Light pop.
		_light = OmniLight3D.new()
		_light.name = "BurstLight"
		_light.light_color = _color.lerp(Color(1.0, 0.85, 0.7), 0.35)
		_light_energy = 3.2 + 3.8 * _power + (1.4 if _boss else 0.0)
		_light.light_energy = _light_energy
		_light.omni_range = 5.0 + 3.0 * _power + (1.5 if _boss else 0.0)
		_light.omni_attenuation = 1.6
		_light.shadow_enabled = false
		add_child(_light)

	func _mat(color: Color, brightness: float) -> StandardMaterial3D:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.disable_receive_shadows = true
		mat.disable_ambient_light = true
		mat.albedo_color = Color(color.r * brightness, color.g * brightness, color.b * brightness, 0.9)
		return mat

	func _ready() -> void:
		if _debris != null:
			_debris.restart()
			_debris.emitting = true
		_update(0.0)

	func _process(delta: float) -> void:
		_t += delta
		if _t >= _dur:
			queue_free()
			return
		_update(delta)

	func _update(_delta: float) -> void:
		var k: float = clampf(_t / maxf(_dur, 0.01), 0.0, 1.0)
		var grow: float = 1.0 - pow(1.0 - k, 2.4)
		var fade: float = pow(maxf(1.0 - k, 0.0), 1.5)
		if _flash != null:
			var base_r: float = 0.5 + 1.15 * _power + (0.75 if _boss else 0.0)
			_flash.scale = Vector3.ONE * base_r * (0.45 + 0.75 * grow)
		if _flash_mat != null:
			var a: float = 0.85 * fade
			_flash_mat.set_shader_parameter(&"a", a)
		if _ring != null:
			_ring.scale = Vector3.ONE * (0.5 + (2.0 + 1.1 * _power + (0.9 if _boss else 0.0)) * grow)
		if _ring_mat != null:
			_ring_mat.albedo_color.a = 0.75 * fade
		if _light != null:
			_light.light_energy = _light_energy * fade * fade


class Pulse extends Node3D:
	var _color: Color = Color(1.0, 0.3, 0.12)
	var _radius: float = 0.5
	var _dur: float = 0.28
	var _t: float = 0.0
	var _mesh: MeshInstance3D
	var _mat: ShaderMaterial

	func configure(color: Color, radius: float, duration: float) -> void:
		_color = color
		_radius = maxf(radius, 0.05)
		_dur = maxf(duration, 0.05)
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		sphere.radial_segments = 12
		sphere.rings = 6
		_mat = Kit.orb(_color, 3.4)
		sphere.material = _mat
		_mesh = MeshInstance3D.new()
		_mesh.mesh = sphere
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mesh)

	func _ready() -> void:
		_update()

	func _process(delta: float) -> void:
		_t += delta
		if _t >= _dur:
			queue_free()
			return
		_update()

	func _update() -> void:
		var k: float = clampf(_t / _dur, 0.0, 1.0)
		if _mesh != null:
			_mesh.scale = Vector3.ONE * _radius * (0.35 + 0.9 * (1.0 - pow(1.0 - k, 2.2)))
		if _mat != null:
			_mat.set_shader_parameter(&"a", pow(maxf(1.0 - k, 0.0), 1.6))
