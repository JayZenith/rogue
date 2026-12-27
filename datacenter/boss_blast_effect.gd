extends Node3D
## One-shot visual effect for the giant robot's huge AOE blast:
## expanding additive shockwave sphere, bright inner flash, ground shock
## rings (layered on the floor below the blast center), a big fading light,
## and a burst of hot spark particles. Purely cosmetic; gameplay damage is
## applied by the boss script when it releases the blast.

var radius: float = 17.0
var ground_y: float = 0.0
var duration: float = 1.25
var scorch: bool = true
# Optional lighter variants (used by the boss's staggered death bursts) so
# small secondary bursts don't stack full pillars/smoke/lights.
var pillar: bool = true
var smoke: bool = false
var light_mult: float = 1.0
var sparks_scale: float = 1.0

var _t: float = 0.0
var _shell: MeshInstance3D
var _flash: MeshInstance3D
var _ring_outer: MeshInstance3D
var _ring_inner: MeshInstance3D
var _light: OmniLight3D
var _sparks: GPUParticles3D
var _shell_mat: ShaderMaterial
var _flash_mat: ShaderMaterial
var _ring_mat: ShaderMaterial
var _ring_inner_mat: ShaderMaterial
var _shell2: MeshInstance3D
var _shell2_mat: ShaderMaterial
var _pillar: MeshInstance3D
var _pillar_mat: ShaderMaterial
var _smoke: GPUParticles3D

const EnergyFx = preload("res://effects_shared/energy_fx.gd")


func _ready() -> void:
	_build()


func _make_fx_mat(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.5
	mat.metallic = 0.0
	mat.disable_receive_shadows = true
	mat.disable_ambient_light = true
	return mat


func _make_ring_mesh(mat: StandardMaterial3D) -> TorusMesh:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.84
	torus.outer_radius = 1.0
	torus.rings = 72
	torus.ring_segments = 12
	torus.material = mat
	return torus


func _build() -> void:
	_shell_mat = EnergyFx.material(&"shock", {"color": Color(1.0, 0.5, 0.16), "intensity": 4.4, "noise_scale": 2.2})
	var shell_mesh := SphereMesh.new()
	shell_mesh.radius = 1.0
	shell_mesh.height = 2.0
	shell_mesh.radial_segments = 40
	shell_mesh.rings = 20
	shell_mesh.material = _shell_mat
	_shell = MeshInstance3D.new()
	_shell.name = "ShockwaveShell"
	_shell.mesh = shell_mesh
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shell)

	_flash_mat = EnergyFx.material(&"fireball", {"intensity": 4.8, "turbulence": 1.6})
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 1.0
	flash_mesh.height = 2.0
	flash_mesh.radial_segments = 28
	flash_mesh.rings = 14
	flash_mesh.material = _flash_mat
	_flash = MeshInstance3D.new()
	_flash.name = "CoreFlash"
	_flash.mesh = flash_mesh
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flash)

	# Secondary inner shock shell (distorted, delayed) for depth.
	_shell2_mat = EnergyFx.material(&"shock", {"color": Color(1.0, 0.72, 0.35), "intensity": 4.0, "noise_scale": 4.5, "edge_power": 1.6, "scroll": -2.5})
	var shell2_mesh := SphereMesh.new()
	shell2_mesh.radius = 1.0
	shell2_mesh.height = 2.0
	shell2_mesh.radial_segments = 32
	shell2_mesh.rings = 16
	shell2_mesh.material = _shell2_mat
	_shell2 = MeshInstance3D.new()
	_shell2.mesh = shell2_mesh
	_shell2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shell2)

	# Ground shock fronts drawn as procedural ring quads on the floor.
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	_ring_mat = EnergyFx.material(&"ground_ring", {"color": Color(1.0, 0.5, 0.14), "intensity": 5.0, "ring_width": 0.05, "fill": 0.35})
	_ring_outer = MeshInstance3D.new()
	_ring_outer.name = "ShockRingOuter"
	_ring_outer.mesh = plane
	_ring_outer.material_override = _ring_mat
	_ring_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_outer)

	_ring_inner_mat = EnergyFx.material(&"ground_ring", {"color": Color(1.0, 0.85, 0.55), "intensity": 6.0, "ring_width": 0.025, "fill": 0.0})
	_ring_inner = MeshInstance3D.new()
	_ring_inner.name = "ShockRingInner"
	_ring_inner.mesh = plane
	_ring_inner.material_override = _ring_inner_mat
	_ring_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_inner)

	# Vertical energy column punching up from the blast.
	if pillar:
		_pillar_mat = EnergyFx.material(&"beam", {"color": Color(1.0, 0.45, 0.12), "intensity": 3.2, "flow": -14.0})
		var col := CylinderMesh.new()
		col.top_radius = 0.6
		col.bottom_radius = 1.0
		col.height = 1.0
		col.radial_segments = 24
		col.rings = 1
		col.cap_top = false
		col.cap_bottom = false
		col.material = _pillar_mat
		_pillar = MeshInstance3D.new()
		_pillar.mesh = col
		_pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_pillar)


	_light = OmniLight3D.new()
	_light.name = "BlastFlashLight"
	_light.light_color = Color(1.0, 0.62, 0.28)
	_light.light_energy = 30.0
	_light.omni_range = radius * 2.6
	_light.omni_attenuation = 0.9
	_light.shadow_enabled = false
	add_child(_light)

	_sparks = GPUParticles3D.new()
	_sparks.name = "BlastSparks"
	_sparks.amount = maxi(24, int(round(220.0 * clampf(sparks_scale, 0.1, 1.5))))
	_sparks.lifetime = 0.95
	_sparks.one_shot = true
	_sparks.explosiveness = 0.92
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 2.0
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 14.0
	pm.initial_velocity_max = 36.0
	pm.gravity = Vector3(0.0, -11.0, 0.0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	pm.particle_flag_align_y = true
	pm.damping_min = 4.0
	pm.damping_max = 9.0
	pm.color = Color(1.0, 0.8, 0.45, 1.0)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.96, 0.8, 1.0),
		Color(1.0, 0.62, 0.2, 0.95),
		Color(1.0, 0.16, 0.04, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	_sparks.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 1.8)
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	spark_mat.billboard_keep_scale = true
	spark_mat.vertex_color_use_as_albedo = true
	spark_mat.albedo_color = Color(4.0, 2.6, 1.4, 1.0)
	spark_mat.disable_receive_shadows = true
	quad.material = spark_mat
	_sparks.draw_pass_1 = quad
	add_child(_sparks)
	_sparks.emitting = true

	# Apply the first frame immediately so the effect starts visible.
	_update_fx(0.0)


var _late_built: bool = false


func _process(delta: float) -> void:
	if not _late_built:
		# Needs the final global position assigned by the spawner.
		_late_built = true
		if smoke:
			_build_smoke()
		if scorch:
			_spawn_scorch()
	_t += delta
	if _t < duration:
		_update_fx(delta)
	elif _t < duration + 0.85:
		# Ring/fireball finished; let the short smoke/spark tail clear, then
		# free promptly so encounters never accumulate dormant FX nodes.
		for c in [_shell, _shell2, _flash, _ring_outer, _ring_inner, _pillar, _light]:
			if c != null:
				c.visible = false
		if _smoke != null:
			_smoke.emitting = false
	else:
		queue_free()


func _update_fx(_delta: float) -> void:
	var k: float = clampf(_t / duration, 0.0, 1.0)
	var ease_out: float = 1.0 - pow(1.0 - k, 3.0)
	var fade: float = pow(maxf(1.0 - k, 0.0), 1.6)

	# Expanding shockwave shell: bright fresnel edge, see-through centre.
	var shell_radius: float = radius * (0.06 + 0.94 * ease_out)
	_shell.scale = Vector3.ONE * shell_radius
	_shell_mat.set_shader_parameter(&"fade", fade)
	var k2: float = clampf((_t - 0.08) / duration, 0.0, 1.0)
	_shell2.scale = Vector3.ONE * maxf(0.01, radius * 0.8 * (1.0 - pow(1.0 - k2, 2.5)))
	_shell2_mat.set_shader_parameter(&"fade", pow(maxf(1.0 - k2, 0.0), 2.0) * 0.8)

	# Turbulent fireball core that swells then burns out.
	var fk: float = clampf(_t / (duration * 0.7), 0.0, 1.0)
	var flash_radius: float = 2.0 + 7.5 * (1.0 - pow(1.0 - fk, 2.0))
	_flash.scale = Vector3.ONE * flash_radius
	_flash_mat.set_shader_parameter(&"fade", pow(maxf(1.0 - fk, 0.0), 1.3))
	_flash_mat.set_shader_parameter(&"intensity", 2.2 + 4.6 * pow(maxf(1.0 - fk, 0.0), 2.0))

	# Ground shock fronts.
	var local_ground_y: float = ground_y + 0.08 - global_position.y
	_ring_outer.position.y = local_ground_y
	_ring_outer.scale = Vector3.ONE * radius * 1.1
	_ring_mat.set_shader_parameter(&"ring_pos", maxf(0.01, ease_out / 1.1))
	_ring_mat.set_shader_parameter(&"fade", fade)
	var k_inner: float = clampf((_t - 0.12) / duration, 0.0, 1.0)
	var ease_inner: float = 1.0 - pow(1.0 - k_inner, 3.0)
	_ring_inner.position.y = local_ground_y + 0.04
	_ring_inner.scale = Vector3.ONE * radius * 1.1
	_ring_inner_mat.set_shader_parameter(&"ring_pos", maxf(0.01, 0.72 * ease_inner / 1.1))
	_ring_inner_mat.set_shader_parameter(&"fade", pow(maxf(1.0 - k_inner, 0.0), 1.8))

	# Energy column: shoots up fast, thins out.
	if _pillar != null:
		var pk: float = clampf(_t / 0.6, 0.0, 1.0)
		var ph: float = radius * (0.18 + 1.3 * (1.0 - pow(1.0 - pk, 3.0)))
		var pw: float = radius * 0.105 * (1.0 - pk * 0.75)
		_pillar.scale = Vector3(pw, ph, pw)
		_pillar.position.y = local_ground_y + ph * 0.5
		_pillar_mat.set_shader_parameter(&"fade", pow(maxf(1.0 - pk, 0.0), 1.5))

	# Big orange light washing over the hall.
	_light.light_energy = (minf(1.0, radius / 20.0) * 30.0 * pow(maxf(1.0 - k, 0.0), 2.2) + 2.0 * fade) * light_mult
	_light.omni_range = radius * 2.6


func _build_smoke() -> void:
	_smoke = GPUParticles3D.new()
	_smoke.name = "BlastSmoke"
	_smoke.amount = 40
	_smoke.lifetime = 1.9
	_smoke.one_shot = true
	_smoke.explosiveness = 0.95
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 3.0
	pm.emission_ring_inner_radius = 1.0
	pm.emission_ring_height = 0.5
	pm.direction = Vector3(1.0, 0.15, 0.0)
	pm.spread = 180.0
	pm.flatness = 0.85
	pm.initial_velocity_min = 16.0
	pm.initial_velocity_max = 26.0
	pm.damping_min = 9.0
	pm.damping_max = 13.0
	pm.gravity = Vector3(0.0, 0.6, 0.0)
	pm.scale_min = 3.0
	pm.scale_max = 6.0
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.4))
	sc.add_point(Vector2(1.0, 1.0))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	grad.colors = PackedColorArray([Color(1.0, 0.55, 0.25, 0.7), Color(0.25, 0.2, 0.2, 0.45), Color(0.1, 0.1, 0.12, 0.0)])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	_smoke.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	var g2 := Gradient.new()
	g2.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var soft := GradientTexture2D.new()
	soft.gradient = g2
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.width = 64
	soft.height = 64
	mat.albedo_texture = soft
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 1.5
	quad.material = mat
	_smoke.draw_pass_1 = quad
	add_child(_smoke)
	_smoke.position.y = ground_y + 0.6 - global_position.y
	_smoke.emitting = true


func _spawn_scorch() -> void:
	var host := get_parent()
	if host == null:
		return
	var decal := Decal.new()
	decal.name = "BlastScorch"
	decal.texture_albedo = EnergyFx.scorch_texture()
	decal.size = Vector3(radius * 0.9, 4.0, radius * 0.9)
	decal.albedo_mix = 1.0
	decal.upper_fade = 0.2
	decal.lower_fade = 0.2
	decal.cull_mask = 1
	host.add_child(decal)
	decal.global_position = Vector3(global_position.x, ground_y, global_position.z)
	var tw := decal.create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(decal, ^"modulate:a", 0.0, 3.0)
	tw.tween_callback(decal.queue_free)
