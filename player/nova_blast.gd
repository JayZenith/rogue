extends Node3D
## Where the globe lands.

const EnergyFx = preload("res://effects_shared/energy_fx.gd")
const FxHelpers = preload("res://datacenter/fx_helpers.gd")
const SoftParticleTexture = preload("res://player/particle_soft_texture.gd")
const Impact = preload("res://effects_shared/impact.gd")
const BLUE := Color(0.22, 0.58, 1.0)
const BLAST_R: float = 6.0
const LIFE: float = 2.6
const BOLTS: int = 11

var size: float = 1.0
var _t: float = 0.0
var _core: MeshInstance3D
var _ball: MeshInstance3D
var _shell: MeshInstance3D
var _floor: MeshInstance3D
var _l: OmniLight3D
var _arcs: MeshInstance3D
var _arc_t: float = 0.0
var _ends: Array[Vector3] = [] ## where the lightning goes to ground
var _marks: Array = [] ## [mesh, material]: what it leaves on whatever was near
static var _scar: Shader


## Everything it does, in order: a point too bright to look at, and it is gone; a ball
## of blue fire that tears itself open; lightning to everything near; and then the
## places that was, still lit in the cracks, going out one after another.
func _ready() -> void:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 40
	s.rings = 20
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_core = _mesh(q, EnergyFx.material(&"flare", {"color": Color(0.75, 0.90, 1.0), "intensity": 3.2, "seed": randf() * 20.0}))
	_ball = _mesh(s, _fire())
	_shell = _mesh(s, EnergyFx.material(&"shock", {"color": BLUE, "intensity": 1.5, "edge_power": 5.5}))
	var p := PlaneMesh.new()
	p.size = Vector2.ONE * 2.0
	_floor = _mesh(p, EnergyFx.material(&"ground_ring", {"color": BLUE, "intensity": 1.9, "ring_width": 0.014, "fill": 0.06}))
	_floor.scale = Vector3.ONE * BLAST_R * 1.3 * size
	_l = OmniLight3D.new()
	_l.light_color = Color(0.45, 0.74, 1.0)
	_l.omni_range = 24.0 * size
	_l.shadow_enabled = false
	add_child(_l)
	_arcs = MeshInstance3D.new()
	_arcs.mesh = ImmediateMesh.new()
	var am := StandardMaterial3D.new()
	am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	am.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	am.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.albedo_color = Color(1.4, 2.6, 4.6)
	_arcs.material_override = am
	_arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arcs.top_level = true
	add_child(_arcs)
	_throw(70, 0.75, 14.0, 34.0, 9.0, 0.045, 0.85)
	_throw(46, 1.5, 4.0, 15.0, 17.0, 0.03, 0.34)
	await get_tree().physics_frame
	_reach_out()


## Streaks, not dots: they are going somewhere.
func _throw(n: int, secs: float, slow: float, fast: float, heavy: float, wide: float, long: float) -> void:
	var g := GPUParticles3D.new()
	g.amount = n
	g.lifetime = secs
	g.one_shot = true
	g.explosiveness = 0.97
	g.randomness = 0.5
	g.fixed_fps = 0
	g.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.visibility_aabb = AABB(Vector3.ONE * -20.0, Vector3.ONE * 40.0)
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 180.0
	m.initial_velocity_min = slow * size
	m.initial_velocity_max = fast * size
	m.gravity = Vector3(0, -heavy, 0)
	m.damping_min = 6.0
	m.damping_max = 16.0
	m.scale_min = 0.4
	m.scale_max = 1.25
	var r := Gradient.new()
	r.offsets = PackedFloat32Array([0.0, 0.18, 0.6, 1.0])
	r.colors = PackedColorArray([Color(4.2, 5.0, 6.0), Color(1.2, 3.0, 6.0), Color(0.15, 0.7, 3.4, 0.9), Color(0.02, 0.08, 0.8, 0.0)])
	var t := GradientTexture1D.new()
	t.use_hdr = true
	t.gradient = r
	m.color_ramp = t
	g.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(wide, long)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = SoftParticleTexture.get_texture()
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = sm
	g.draw_pass_1 = q
	add_child(g)
	g.emitting = true


## What is near enough gets the lightning, and keeps the mark.
func _reach_out() -> void:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var ways: Array[Vector3] = [Vector3.DOWN]
	for i in BOLTS * 2:
		# Even all round, a little more of it downward: that is where there is usually something.
		var y: float = 0.75 - 1.7 * float(i) / float(BOLTS * 2)
		var a: float = float(i) * 2.399963 + randf() * 0.5
		var flat: float = sqrt(maxf(0.0, 1.0 - y * y))
		ways.append(Vector3(cos(a) * flat, y, sin(a) * flat).normalized())
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.UP, 1)
	var out: Array[Vector3] = []
	_floor.visible = false
	for w: Vector3 in ways:
		ray.from = global_position + Vector3.UP * 0.25
		ray.to = ray.from + w * BLAST_R * size * 1.15
		var got: Dictionary = space.intersect_ray(ray)
		if got.is_empty():
			out.append(global_position + w * BLAST_R * size * randf_range(0.45, 0.8))
			continue
		_ends.append(got.position)
		if w == Vector3.DOWN:
			_floor.visible = true
			_floor.global_position = got.position + Vector3.UP * 0.06
		if got.collider is StaticBody3D and not got.collider.has_method(&"hit") and _marks.size() < 7:
			_mark(got.position, got.normal, (2.8 if w == Vector3.DOWN else randf_range(0.45, 0.95)) * size)
	while _ends.size() < BOLTS and not out.is_empty():
		_ends.append(out.pop_back())


func _mark(at: Vector3, up: Vector3, wide: float) -> void:
	if _scar == null:
		_scar = Shader.new()
		_scar.code = SCAR
	var mat := ShaderMaterial.new()
	mat.shader = _scar
	mat.set_shader_parameter(&"seed", randf() * 40.0)
	var p := PlaneMesh.new()
	p.size = Vector2.ONE * 2.0
	var m := _mesh(p, mat)
	m.global_transform = Transform3D((Basis(Quaternion(Vector3.UP, up)) if up.y > -0.999 else Basis(Vector3.RIGHT, PI)).rotated(up, randf() * TAU).scaled_local(Vector3.ONE * wide), at + up * randf_range(0.015, 0.03))
	_marks.append([m, mat, randf_range(0.8, 1.25)])


## Black glass, and what is left of it running in the cracks.
const SCAR: String = """
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;
uniform float age = 0.0;
uniform float seed = 0.0;
vec2 h2(vec2 p) { p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3))); return fract(sin(p + seed) * 43758.5453); }
float cracks(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	float a = 8.0; float b = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		float d = length(g + h2(i + g) - f);
		if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
	}
	return b - a;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ragged = r + 0.30 * (cracks(p * 2.2 + 4.0) - 0.3);
	float soot = smoothstep(1.0, 0.25, ragged);
	float c = 1.0 - smoothstep(0.0, 0.07 + 0.09 * (1.0 - r), cracks(p * 4.0));
	float left = smoothstep(1.25, 0.1, r + age * 1.2);
	float beat = 0.8 + 0.2 * sin(TIME * 9.0 + r * 8.0);
	ALBEDO = mix(vec3(0.10, 0.45, 2.2), vec3(1.6, 3.0, 4.6), left * left) * c * left * beat * 2.6;
	ALPHA = clamp(soot * 0.72 + c * left, 0.0, 1.0) * smoothstep(1.0, 0.6, age) * smoothstep(1.0, 0.85, r);
}
"""

## Fire that comes apart from the outside in, instead of fading.
const TEAR: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float age = 0.0;
uniform float seed = 0.0;
varying vec3 lp;
float h(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float n(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h(i), h(i + vec3(1, 0, 0)), f.x), mix(h(i + vec3(0, 1, 0)), h(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h(i + vec3(0, 0, 1)), h(i + vec3(1, 0, 1)), f.x), mix(h(i + vec3(0, 1, 1)), h(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
float folds(vec3 p) { return n(p) * 0.55 + n(p * 2.2) * 0.28 + n(p * 4.7) * 0.17; }
void vertex() {
	lp = normalize(VERTEX);
	VERTEX += NORMAL * (folds(lp * 2.4 + seed + TIME * 0.8) - 0.5) * (0.55 + 0.9 * age);
}
void fragment() {
	float v = folds(lp * 3.0 + seed + vec3(0.0, TIME * 1.3, 0.0));
	float hole = age * 1.05 - 0.12;
	float there = smoothstep(hole, hole + 0.05, v);
	float lip = there * (1.0 - smoothstep(hole + 0.04, hole + 0.16, v));
	float face = abs(dot(NORMAL, VIEW));
	vec3 c = mix(vec3(0.002, 0.012, 0.16), vec3(0.03, 0.17, 0.75), smoothstep(0.35, 0.68, v)) * (0.2 + 0.8 * face);
	c += vec3(0.16, 0.62, 1.9) * lip * lip * 1.3;
	c += vec3(0.7, 1.1, 1.6) * pow(1.0 - age, 9.0) * face * face;
	ALBEDO = c * there * (1.0 - smoothstep(0.75, 1.0, age));
}
"""
static var _tear: Shader


static func _fire() -> ShaderMaterial:
	if _tear == null:
		_tear = Shader.new()
		_tear.code = TEAR
	var m := ShaderMaterial.new()
	m.shader = _tear
	m.set_shader_parameter(&"seed", randf() * 30.0)
	return m


func _mesh(m: Mesh, mat: Material) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = m
	i.material_override = mat
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(i)
	return i


func _process(delta: float) -> void:
	_t += delta
	var c: float = clampf(_t / 0.13, 0.0, 1.0)
	_core.visible = c < 1.0
	_core.scale = Vector3.ONE * size * lerpf(4.6, 1.5, c)
	_core.material_override.set_shader_parameter(&"fade", 1.0 - c)
	var b: float = clampf(_t / 0.62, 0.0, 1.0)
	_ball.visible = b < 1.0
	_ball.scale = Vector3.ONE * size * lerpf(0.5, 3.1, 1.0 - pow(1.0 - b, 4.0))
	_ball.material_override.set_shader_parameter(&"age", b)
	var f: float = clampf(_t / 0.42, 0.0, 1.0)
	var o: float = 1.0 - pow(1.0 - f, 3.0)
	_shell.visible = f < 1.0
	_shell.scale = Vector3.ONE * size * lerpf(0.6, BLAST_R, o)
	_shell.material_override.set_shader_parameter(&"fade", pow(1.0 - f, 1.6))
	_floor.material_override.set_shader_parameter(&"ring_pos", 0.1 + 0.85 * o)
	_floor.material_override.set_shader_parameter(&"fade", pow(1.0 - f, 1.3))
	# One hard push of light, and then only what the lightning gives.
	var live: float = clampf(1.0 - _t / 0.85, 0.0, 1.0)
	_l.light_energy = 13.0 * pow(1.0 - clampf(_t / 0.35, 0.0, 1.0), 2.0) + 2.2 * live
	_arc_t -= delta
	if _arc_t <= 0.0:
		_arc_t = 0.05
		_lightning(live)
	for m: Array in _marks:
		var age: float = clampf(_t / (LIFE * float(m[2]) * 0.8), 0.0, 1.0)
		(m[1] as ShaderMaterial).set_shader_parameter(&"age", age)
	if _t > LIFE:
		queue_free()


func _lightning(live: float) -> void:
	var im := _arcs.mesh as ImmediateMesh
	im.clear_surfaces()
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or live <= 0.0 or _ends.is_empty():
		return
	_arcs.global_transform = Transform3D.IDENTITY
	var Nova: GDScript = load("res://player/nova.gd")
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var some: bool = false
	for e: Vector3 in _ends:
		if randf() > live * 1.25:
			continue
		some = true
		var from: Vector3 = global_position + (e - global_position) * randf_range(0.0, 0.25)
		Nova._arc(im, from, e, cam, 0.05 * live * size)
		# And it splits.
		var mid: Vector3 = from.lerp(e, randf_range(0.4, 0.7))
		Nova._arc(im, mid, mid + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 3.0 * size, cam, 0.024 * live * size)
	if not some:
		Nova._arc(im, global_position, _ends[0], cam, 0.0)
	im.surface_end()


## make_sparks cools to red. These stay blue.
static func tint(p: GPUParticles3D) -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	g.colors = PackedColorArray([Color(0.85, 0.95, 1.0, 1.0), Color(0.35, 0.7, 1.0, 0.95), Color(0.08, 0.2, 0.9, 0.0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	(p.process_material as ParticleProcessMaterial).color_ramp = t
	var q := p.draw_pass_1 as QuadMesh
	if q != null and q.material is StandardMaterial3D:
		var mat := (q.material as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.albedo_color = Color(1.6, 1.8, 2.2)
		mat.albedo_texture = SoftParticleTexture.get_texture()
		mat.emission_enabled = false
		var q2 := q.duplicate() as QuadMesh
		q2.material = mat
		p.draw_pass_1 = q2
