extends Node
## What a hit leaves behind: a moment where nothing moves, sparks that fly like
## metal, a puff of smoke, and a mark that glows and goes out.

const EnergyFx = preload("res://effects_shared/energy_fx.gd")
const MARKS: int = 28

static var _stop: Node = null
static var _marks: Array[MeshInstance3D] = []
static var _burn: Shader
static var _spark: ParticleProcessMaterial
static var _streak: QuadMesh
static var _smoke: ParticleProcessMaterial
static var _puff: QuadMesh

var _until: int = 0 ## by the wall clock; everybody else plays with the other one
var _hold: bool = false
var _after: float = 1.0 ## what somebody else has asked for in the meantime
var _begun: bool = false


## Everything stops for this many real seconds. Never on top of a slowdown that
## is already going on.
static func stop(by: Node, secs: float) -> void:
	if by == null or not by.is_inside_tree():
		return
	if is_instance_valid(_stop):
		_stop._until = maxi(_stop._until, Time.get_ticks_msec() + int(secs * 1000.0))
		return
	if Engine.time_scale < 0.95:
		return
	_stop = (load("res://effects_shared/impact.gd") as Script).new()
	_stop._until = Time.get_ticks_msec() + int(secs * 1000.0)
	_stop._hold = true
	_stop.process_priority = 1000
	by.get_tree().root.add_child(_stop)


static func stopped() -> bool:
	return is_instance_valid(_stop)


func _process(_delta: float) -> void:
	if not _hold:
		return
	if absf(Engine.time_scale - 0.04) > 0.001 and Engine.time_scale > 0.0:
		_after = Engine.time_scale if _begun else 1.0
	_begun = true
	if Time.get_ticks_msec() >= _until:
		_hold = false
		_stop = null
		Engine.time_scale = _after
		queue_free()
	else:
		Engine.time_scale = 0.04


func _exit_tree() -> void:
	if _hold:
		_hold = false
		_stop = null
		Engine.time_scale = 1.0


## Against something: `power` 0 a tap, 1 a full charge, more for the globe.
static func land(host: Node, at: Vector3, out: Vector3, power: float, hot: Color, on: Object) -> void:
	if host == null or not host.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_make()
	out = out.normalized() if out.length_squared() > 0.001 else Vector3.UP
	var face := Basis(Quaternion(Vector3.UP, out)) if out.y > -0.999 else Basis(Vector3.RIGHT, PI)
	var p := GPUParticles3D.new()
	p.amount = 10 + int(26.0 * power)
	p.lifetime = 0.42 + 0.25 * power
	p.one_shot = true
	p.explosiveness = 1.0
	p.randomness = 0.6
	p.fixed_fps = 0
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	p.process_material = _spark
	p.draw_pass_1 = _streak
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(p)
	p.global_transform = Transform3D(face, at)
	p.emitting = true
	p.finished.connect(p.queue_free)
	_flash(host, at + out * 0.06, 0.55 + 0.75 * power, hot)
	if power >= 0.0:
		var s := GPUParticles3D.new()
		s.amount = 3 + int(8.0 * power)
		s.lifetime = 0.9 + 0.5 * power
		s.one_shot = true
		s.explosiveness = 0.9
		s.process_material = _smoke
		s.draw_pass_1 = _puff
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(s)
		s.global_transform = Transform3D(face, at + out * 0.1)
		s.emitting = true
		s.finished.connect(s.queue_free)
	# A mark, only on what stays where it is.
	if not on is StaticBody3D and not on is CSGShape3D or on.has_method(&"hit"):
		return
	while _marks.size() >= MARKS:
		var old: Variant = _marks.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * (0.24 + 0.75 * power)
	q.orientation = PlaneMesh.FACE_Y
	m.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = _burn
	mat.set_shader_parameter(&"hot", Vector3(hot.r, hot.g, hot.b))
	mat.set_shader_parameter(&"seed", randf() * 50.0)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(m)
	m.global_transform = Transform3D(face.rotated(out, randf() * TAU), at + out * 0.012)
	_marks.append(m)
	var tw := m.create_tween()
	tw.tween_method(func(k: float) -> void: mat.set_shader_parameter(&"age", k), 0.0, 1.0, 5.0 + 3.0 * power)
	tw.tween_callback(m.queue_free)


static var _blood: ParticleProcessMaterial
static var _drop: QuadMesh
static var _scrape: ParticleProcessMaterial


static func _burst(host: Node, at: Vector3, out: Vector3, n: int, secs: float, how: ParticleProcessMaterial, what: Mesh) -> void:
	var p := GPUParticles3D.new()
	p.amount = n
	p.lifetime = secs
	p.one_shot = true
	p.explosiveness = 0.96
	p.randomness = 0.5
	p.fixed_fps = 0
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	p.process_material = how
	p.draw_pass_1 = what
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(p)
	out = out.normalized()
	p.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, out)) if out.y > -0.999 else Basis(Vector3.RIGHT, PI), at)
	p.emitting = true
	p.finished.connect(p.queue_free)


## Oil, dark and wet, thrown the way the blow went.
static func bleed(host: Node, at: Vector3, out: Vector3, power: float) -> void:
	if host == null or not host.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	if _blood == null:
		_blood = ParticleProcessMaterial.new()
		_blood.direction = Vector3.UP
		_blood.spread = 26.0
		_blood.initial_velocity_min = 1.5
		_blood.initial_velocity_max = 9.0
		_blood.gravity = Vector3(0, -15.0, 0)
		_blood.scale_min = 0.4
		_blood.scale_max = 1.5
		_drop = QuadMesh.new()
		_drop.size = Vector2(0.034, 0.20)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.035, 0.022, 0.016, 0.95)
		m.albedo_texture = (load("res://player/particle_soft_texture.gd") as Script).call(&"get_texture")
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.12
		m.metallic_specular = 0.9
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_drop.material = m
	_burst(host, at, out, 14 + int(46.0 * power), 0.65, _blood, _drop)


## Metal feet dragged over a floor.
static func skid(host: Node, at: Vector3, way: Vector3) -> void:
	if host == null or not host.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_make()
	if _scrape == null:
		_scrape = _spark.duplicate()
		_scrape.spread = 20.0
		_scrape.initial_velocity_min = 1.5
		_scrape.initial_velocity_max = 6.0
	_burst(host, at, way + Vector3.UP * 0.30, 12, 0.34, _scrape, _streak)


## One bright instant where it touched.
static func _flash(host: Node, at: Vector3, size: float, hot: Color) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	m.mesh = q
	var mat: ShaderMaterial = EnergyFx.material(&"flare", {"color": hot, "intensity": 3.0, "seed": randf() * 20.0})
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(m)
	m.global_position = at
	m.scale = Vector3.ONE * size
	var tw := m.create_tween()
	tw.tween_method(func(k: float) -> void: mat.set_shader_parameter(&"fade", k * k), 1.0, 0.0, 0.10)
	tw.parallel().tween_property(m, ^"scale", Vector3.ONE * size * 0.6, 0.10)
	tw.tween_callback(m.queue_free)


static func _make() -> void:
	if _burn != null:
		return
	_burn = Shader.new()
	_burn.code = """shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;
uniform vec3 hot = vec3(1.0, 0.5, 0.2);
uniform float age = 0.0;
uniform float seed = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = atan(p.y, p.x);
	float r = length(p) * (1.0 + 0.55 * (n(vec2(a * 3.0 + 9.0, seed)) - 0.5)) + 0.22 * (n(p * 7.0) - 0.5);
	float soot = smoothstep(1.0, 0.15, r);
	float ember = smoothstep(0.50, 0.05, r + age * 1.6) * (0.4 + 0.9 * n(p * 11.0 + 3.0));
	float quick = exp(-age * 16.0);
	ALBEDO = hot * (ember * 7.0 * quick + ember * 1.2);
	ALPHA = clamp(soot * 0.80 + ember, 0.0, 1.0) * smoothstep(1.0, 0.65, age);
}"""
	_spark = ParticleProcessMaterial.new()
	_spark.direction = Vector3.UP
	_spark.spread = 58.0
	_spark.initial_velocity_min = 3.0
	_spark.initial_velocity_max = 13.0
	_spark.gravity = Vector3(0, -17.0, 0)
	_spark.damping_min = 0.5
	_spark.damping_max = 3.0
	_spark.scale_min = 0.5
	_spark.scale_max = 1.3
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	g.colors = PackedColorArray([Color(5.0, 4.6, 3.6), Color(4.5, 2.4, 0.8), Color(1.8, 0.45, 0.08), Color(0.2, 0.02, 0.0, 0.0)])
	var gt := GradientTexture1D.new()
	gt.use_hdr = true
	gt.gradient = g
	_spark.color_ramp = gt
	_streak = QuadMesh.new()
	_streak.size = Vector2(0.014, 0.22)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.vertex_color_use_as_albedo = true
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_streak.material = sm
	_smoke = ParticleProcessMaterial.new()
	_smoke.direction = Vector3.UP
	_smoke.spread = 40.0
	_smoke.initial_velocity_min = 0.4
	_smoke.initial_velocity_max = 1.8
	_smoke.gravity = Vector3(0, 0.5, 0)
	_smoke.damping_min = 1.0
	_smoke.damping_max = 2.0
	_smoke.angle_min = -180.0
	_smoke.angle_max = 180.0
	_smoke.scale_min = 0.5
	_smoke.scale_max = 1.2
	var c := CurveTexture.new()
	var cu := Curve.new()
	cu.add_point(Vector2(0, 0.35))
	cu.add_point(Vector2(1, 1.0))
	c.curve = cu
	_smoke.scale_curve = c
	var g2 := Gradient.new()
	g2.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	g2.colors = PackedColorArray([Color(0.30, 0.27, 0.25, 0.0), Color(0.22, 0.21, 0.21, 0.30), Color(0.14, 0.14, 0.15, 0.0)])
	var gt2 := GradientTexture1D.new()
	gt2.gradient = g2
	_smoke.color_ramp = gt2
	_puff = QuadMesh.new()
	_puff.size = Vector2.ONE * 0.8
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.vertex_color_use_as_albedo = true
	pm.albedo_texture = (load("res://player/particle_soft_texture.gd") as Script).call(&"get_texture")
	_puff.material = pm
