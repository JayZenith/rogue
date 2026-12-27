extends Node3D
## All of it coming down at once. One knock of the camera, down and back: not a shake.
## The floor breaks where it lands, and stays broken for a while.

const CRASHES: Array = [preload("res://audio/sfx/w_crash1.wav"), preload("res://audio/sfx/w_crash2.wav"), preload("res://audio/sfx/w_crash3.wav")]

var _snd: AudioStreamPlayer
var _bits: CPUParticles3D
var _ring: CPUParticles3D
var _cracks: Array[MeshInstance3D] = []
var _next: int = 0
var _was: int = -1


func _ready() -> void:
	top_level = true
	_snd = AudioStreamPlayer.new()
	_snd.bus = &"Weight"
	add_child(_snd)
	_bits = CPUParticles3D.new()
	var lump := SphereMesh.new() # five sides and no two alike to look at, once they are turning
	lump.radius = 0.36
	lump.height = 0.46
	lump.radial_segments = 5
	lump.rings = 1
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.20, 0.205, 0.22)
	stone.roughness = 0.95
	lump.material = stone
	_bits.mesh = lump
	_bits.amount = 54
	_bits.lifetime = 1.5
	_bits.explosiveness = 1.0
	_bits.one_shot = true
	_bits.emitting = false
	_bits.local_coords = false
	_bits.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_bits.emission_ring_axis = Vector3.UP
	_bits.emission_ring_radius = 4.6
	_bits.emission_ring_inner_radius = 1.6
	_bits.emission_ring_height = 0.2
	_bits.direction = Vector3.UP
	_bits.spread = 38.0
	_bits.initial_velocity_min = 5.0
	_bits.initial_velocity_max = 15.0
	_bits.gravity = Vector3(0, -24, 0)
	_bits.angular_velocity_min = -420.0
	_bits.angular_velocity_max = 420.0
	_bits.particle_flag_rotate_y = true
	_bits.scale_amount_min = 0.35
	_bits.scale_amount_max = 1.7
	add_child(_bits)
	_ring = CPUParticles3D.new()
	var puff := QuadMesh.new()
	puff.size = Vector2(3.4, 3.4)
	var dust := StandardMaterial3D.new()
	dust.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dust.vertex_color_use_as_albedo = true
	dust.roughness = 1.0
	dust.proximity_fade_enabled = true
	dust.proximity_fade_distance = 1.4
	var soft := GradientTexture2D.new()
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	soft.gradient = fade
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	dust.albedo_texture = soft
	puff.material = dust
	_ring.mesh = puff
	_ring.amount = 40
	_ring.lifetime = 1.7
	_ring.explosiveness = 1.0
	_ring.one_shot = true
	_ring.emitting = false
	_ring.local_coords = false
	_ring.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_ring.emission_ring_axis = Vector3.UP
	_ring.emission_ring_radius = 4.0
	_ring.emission_ring_inner_radius = 3.0
	_ring.emission_ring_height = 0.5
	_ring.direction = Vector3.UP
	_ring.spread = 12.0
	_ring.initial_velocity_min = 0.6
	_ring.initial_velocity_max = 1.6
	_ring.radial_accel_min = 26.0
	_ring.radial_accel_max = 38.0
	_ring.damping_min = 9.0
	_ring.damping_max = 13.0
	_ring.gravity = Vector3.ZERO
	_ring.scale_amount_min = 0.7
	_ring.scale_amount_max = 1.7
	var thin := Gradient.new()
	thin.set_color(0, Color(0.46, 0.47, 0.50, 0.72))
	thin.set_color(1, Color(0.42, 0.43, 0.46, 0.0))
	_ring.color_ramp = thin
	add_child(_ring)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	black.albedo_color = Color(0.004, 0.004, 0.006, 0.92)
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 4:
		var m := MeshInstance3D.new()
		m.mesh = _broken(i)
		m.material_override = black.duplicate()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_cracks.append(m)


## Cracks running out from the middle, each one narrower as it goes, some of them splitting.
static func _broken(seed_: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 71 + seed_
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arms: int = 11
	for i in arms:
		var a: float = TAU * (float(i) + rng.randf_range(-0.35, 0.35)) / float(arms)
		_run(st, rng, Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.6, 1.6), a, rng.randf_range(4.5, 9.5), rng.randf_range(0.14, 0.30), 1)
	return st.commit()


static func _run(st: SurfaceTool, rng: RandomNumberGenerator, from: Vector3, way: float, long: float, wide: float, splits: int) -> void:
	var p: Vector3 = from
	var n: int = maxi(3, int(long / 0.8))
	for k in n:
		way += rng.randf_range(-0.42, 0.42)
		var q: Vector3 = p + Vector3(cos(way), 0, sin(way)) * long / float(n)
		var s: Vector3 = Vector3(-sin(way), 0, cos(way))
		var w0: float = wide * (1.0 - float(k) / float(n))
		var w1: float = wide * (1.0 - float(k + 1) / float(n))
		for v: Vector3 in [p - s * w0, p + s * w0, q + s * w1, p - s * w0, q + s * w1, q - s * w1]:
			st.add_vertex(v)
		if splits > 0 and k > 0 and rng.randf() < 0.30:
			_run(st, rng, q, way + (0.8 if rng.randf() < 0.5 else -0.8), long * 0.4, w1, splits - 1)
		p = q


func hit(at: Vector3, him: Node3D) -> void:
	var gap: float = 60.0
	if him != null and is_instance_valid(him):
		gap = ((him.global_position - at) * Vector3(1, 0, 1)).length()
	var near: float = 1.0 - smoothstep(7.0, 42.0, gap)
	var k: int = randi() % CRASHES.size()
	if k == _was:
		k = (k + 1) % CRASHES.size()
	_was = k
	_snd.stream = CRASHES[k]
	_snd.volume_db = lerpf(-9.0, 4.0, near)
	_snd.pitch_scale = randf_range(0.93, 1.03)
	_snd.play()
	for p: CPUParticles3D in [_bits, _ring]:
		p.global_position = at + Vector3.UP * 0.3
		p.restart()
		p.emitting = true
	var m: MeshInstance3D = _cracks[_next]
	_next = (_next + 1) % _cracks.size()
	m.global_position = Vector3(at.x, 0.035 + 0.002 * float(_next), at.z)
	m.rotation.y = randf() * TAU
	m.visible = true
	var mat: StandardMaterial3D = m.material_override
	mat.albedo_color.a = 0.92
	var tw: Tween = m.create_tween()
	if m.has_meta(&"tw") and is_instance_valid(m.get_meta(&"tw")):
		(m.get_meta(&"tw") as Tween).kill()
	m.set_meta(&"tw", tw)
	tw.tween_interval(14.0)
	tw.tween_property(mat, ^"albedo_color:a", 0.0, 4.0)
	tw.tween_callback(m.hide)
	if him != null and is_instance_valid(him) and near > 0.02:
		var cam: Node = him.player_input.camera_camera
		cam.call(&"drop", near)
