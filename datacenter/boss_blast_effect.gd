extends Node3D
## One-shot visual effect for the giant robot's huge AOE blast:
## expanding additive shockwave sphere, bright inner flash, ground shock
## rings (layered on the floor below the blast center), a big fading light,
## and a burst of hot spark particles. Purely cosmetic; gameplay damage is
## applied by the boss script when it releases the blast.

var radius: float = 21.0
var ground_y: float = 0.0
var duration: float = 1.25

var _t: float = 0.0
var _shell: MeshInstance3D
var _flash: MeshInstance3D
var _ring_outer: MeshInstance3D
var _ring_inner: MeshInstance3D
var _light: OmniLight3D
var _sparks: GPUParticles3D
var _shell_mat: StandardMaterial3D
var _flash_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _ring_inner_mat: StandardMaterial3D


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
	_shell_mat = _make_fx_mat(Color(1.0, 0.55, 0.18), 8.0)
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

	_flash_mat = _make_fx_mat(Color(1.0, 0.88, 0.58), 20.0)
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

	_ring_mat = _make_fx_mat(Color(1.0, 0.52, 0.16), 7.0)
	_ring_outer = MeshInstance3D.new()
	_ring_outer.name = "ShockRingOuter"
	_ring_outer.mesh = _make_ring_mesh(_ring_mat)
	_ring_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_outer)

	_ring_inner_mat = _make_fx_mat(Color(1.0, 0.9, 0.65), 10.0)
	_ring_inner = MeshInstance3D.new()
	_ring_inner.name = "ShockRingInner"
	_ring_inner.mesh = _make_ring_mesh(_ring_inner_mat)
	_ring_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring_inner)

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
	_sparks.amount = 180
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
	pm.scale_min = 0.5
	pm.scale_max = 1.7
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
	quad.size = Vector2(0.9, 0.9)
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	spark_mat.billboard_keep_scale = true
	spark_mat.vertex_color_use_as_albedo = true
	spark_mat.albedo_color = Color(1.0, 0.85, 0.55, 1.0)
	spark_mat.disable_receive_shadows = true
	quad.material = spark_mat
	_sparks.draw_pass_1 = quad
	add_child(_sparks)
	_sparks.emitting = true

	# Apply the first frame immediately so the effect starts visible.
	_update_fx(0.0)


func _process(delta: float) -> void:
	_t += delta
	_update_fx(delta)
	if _t >= duration:
		queue_free()


func _update_fx(_delta: float) -> void:
	var k: float = clampf(_t / duration, 0.0, 1.0)
	var ease_out: float = 1.0 - pow(1.0 - k, 3.0)
	var fade: float = pow(maxf(1.0 - k, 0.0), 1.6)

	# Expanding translucent shockwave shell.
	var shell_radius: float = radius * (0.06 + 0.94 * ease_out)
	_shell.scale = Vector3.ONE * shell_radius
	_shell_mat.albedo_color = Color(1.0, 0.55, 0.18, 0.30 * fade)
	_shell_mat.emission_energy_multiplier = 1.6 + 5.2 * fade

	# Bright inner core flash.
	var flash_radius: float = 2.4 + 8.0 * ease_out
	_flash.scale = Vector3.ONE * flash_radius
	_flash_mat.albedo_color = Color(1.0, 0.88, 0.58, 0.80 * fade)
	_flash_mat.emission_energy_multiplier = 3.0 + 17.0 * fade

	# Ground shock rings layered at the blast floor height.
	var local_ground_y: float = ground_y + 0.25 - global_position.y
	_ring_outer.position.y = local_ground_y
	var ring_radius: float = maxf(0.02, radius * ease_out)
	_ring_outer.scale = Vector3(ring_radius, 1.0, ring_radius)
	_ring_mat.albedo_color = Color(1.0, 0.52, 0.16, 0.55 * fade)
	_ring_mat.emission_energy_multiplier = 3.0 + 6.0 * fade

	var k_inner: float = clampf((_t - 0.1) / duration, 0.0, 1.0)
	var ease_inner: float = 1.0 - pow(1.0 - k_inner, 3.0)
	var fade_inner: float = pow(maxf(1.0 - k_inner, 0.0), 1.8)
	_ring_inner.position.y = local_ground_y + 0.12
	var ring_inner_radius: float = maxf(0.02, radius * 0.72 * ease_inner)
	_ring_inner.scale = Vector3(ring_inner_radius, 1.0, ring_inner_radius)
	_ring_inner_mat.albedo_color = Color(1.0, 0.9, 0.65, 0.5 * fade_inner)
	_ring_inner_mat.emission_energy_multiplier = 4.0 + 9.0 * fade_inner

	# Big orange light washing over the hall.
	_light.light_energy = 30.0 * pow(maxf(1.0 - k, 0.0), 2.2) + 2.0 * fade
	_light.omni_range = radius * 2.6
