extends RefCounted
## Shared lightweight VFX builders for player/boss polish effects.
## Nodes are persistent and reused (restart()) to avoid per-event node churn.


static func _billboard_material(color: Color, additive: bool = true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	mat.albedo_texture = preload("res://player/particle_soft_texture.gd").get_texture()
	mat.disable_receive_shadows = true
	return mat


static func _quad_mesh(size: float, color: Color, additive: bool) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = _billboard_material(color, additive)
	return quad


static func make_dust(amount: int = 18, lifetime: float = 0.55, color: Color = Color(0.68, 0.82, 1.0), radius: float = 0.35, speed_min: float = 0.8, speed_max: float = 3.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.9
	p.randomness = 0.55
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 78.0
	pm.initial_velocity_min = speed_min
	pm.initial_velocity_max = speed_max
	pm.gravity = Vector3(0.0, -1.8, 0.0)
	pm.damping_min = 1.2
	pm.damping_max = 2.8
	pm.scale_min = 0.28
	pm.scale_max = 0.75
	pm.color = Color(color.r, color.g, color.b, 0.65)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	grad.colors = PackedColorArray([
		Color(color.r, color.g, color.b, 0.58),
		Color(color.r * 0.85, color.g * 0.9, color.b, 0.34),
		Color(color.r * 0.7, color.g * 0.8, color.b, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	p.process_material = pm
	p.draw_pass_1 = _quad_mesh(0.42, color, false)
	return p


static func make_sparks(amount: int = 28, lifetime: float = 0.45, color: Color = Color(1.0, 0.62, 0.24), radius: float = 0.9, speed_min: float = 6.0, speed_max: float = 18.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.95
	p.randomness = 0.65
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 85.0
	pm.initial_velocity_min = speed_min
	pm.initial_velocity_max = speed_max
	pm.gravity = Vector3(0.0, -15.0, 0.0)
	pm.damping_min = 1.5
	pm.damping_max = 4.0
	pm.scale_min = 0.12
	pm.scale_max = 0.42
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.97, 0.86, 1.0),
		Color(color.r, color.g, color.b, 0.95),
		Color(color.r * 0.8, color.g * 0.2, 0.02, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	p.process_material = pm
	p.draw_pass_1 = _quad_mesh(0.42, Color(1.0, 0.9, 0.65), true)
	return p


static func make_ring_mesh(inner: float, outer: float, color: Color, energy: float = 5.0) -> TorusMesh:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.disable_receive_shadows = true
	var torus := TorusMesh.new()
	torus.inner_radius = inner
	torus.outer_radius = outer
	torus.rings = 40
	torus.ring_segments = 8
	torus.material = mat
	return torus
