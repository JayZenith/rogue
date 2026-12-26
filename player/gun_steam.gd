extends BoneAttachment3D
## The hot end of one gun: a breath out of the back of it after a shot, and when
## it is thrown open, a jet, and the spent cell comes out and falls on the floor.

const Impact = preload("res://effects_shared/impact.gd")
const Soft = preload("res://player/particle_soft_texture.gd")
static var _fog: ParticleProcessMaterial
static var _quad: QuadMesh
static var _cell: Mesh
static var _dark: StandardMaterial3D
static var _hot: StandardMaterial3D
var _jet: GPUParticles3D
var _breath: GPUParticles3D


static func _make() -> void:
	if _fog != null:
		return
	_fog = ParticleProcessMaterial.new()
	_fog.direction = Vector3(0, 0, 1)
	_fog.spread = 9.0
	_fog.initial_velocity_min = 1.2
	_fog.initial_velocity_max = 5.5
	_fog.gravity = Vector3(0, 0.7, 0)
	_fog.damping_min = 5.0
	_fog.damping_max = 8.0
	_fog.angle_min = -180.0
	_fog.angle_max = 180.0
	_fog.scale_min = 0.5
	_fog.scale_max = 1.0
	var cu := Curve.new()
	cu.add_point(Vector2(0, 0.22))
	cu.add_point(Vector2(1, 1.0))
	var ct := CurveTexture.new()
	ct.curve = cu
	_fog.scale_curve = ct
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.08, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.72, 0.45, 0.0), Color(0.86, 0.80, 0.76, 0.34), Color(0.62, 0.68, 0.76, 0.16), Color(0.55, 0.6, 0.66, 0.0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	_fog.color_ramp = gt
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE * 0.20
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Soft.get_texture()
	_quad.material = m
	var c := CylinderMesh.new()
	c.top_radius = 0.030
	c.bottom_radius = 0.030
	c.height = 0.13
	c.radial_segments = 8
	_cell = c
	_dark = StandardMaterial3D.new()
	_dark.albedo_color = Color(0.16, 0.17, 0.19)
	_dark.metallic = 0.8
	_dark.roughness = 0.4
	_hot = StandardMaterial3D.new()
	_hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hot.albedo_color = Color(1.7, 0.50, 0.12)


func _ready() -> void:
	_make()
	_jet = _spout(34, 0.50)
	_breath = _spout(7, 0.34)


func _spout(many: int, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = many
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.75
	p.emitting = false
	p.local_coords = false
	p.fixed_fps = 0
	p.process_material = _fog
	p.draw_pass_1 = _quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _aim(p: GPUParticles3D, out: Vector3) -> void:
	# The back of the housing: beside the wrist, a little up the forearm.
	var at: Vector3 = global_position - global_basis.y.normalized() * 0.10
	p.global_transform = Transform3D(Basis.looking_at(-out.normalized(), Vector3.UP if absf(out.normalized().y) < 0.95 else Vector3.RIGHT), at + out.normalized() * 0.06)


## After a shot. `k` 0 a small one, 1 a full charge.
func puff(k: float) -> void:
	_breath.amount_ratio = 0.7 + 0.3 * k
	_aim(_breath, Vector3.UP * 1.0 - global_basis.y.normalized() * 0.5)
	_breath.restart()


func throw_open(p: Player) -> void:
	var out: Vector3 = _away(p)
	_aim(_jet, out + Vector3.UP * 0.35)
	_jet.restart()
	var host: Node = p.get_parent()
	if host == null or DisplayServer.get_name() == "headless":
		return
	var c := Node3D.new()
	var b := MeshInstance3D.new()
	b.mesh = _cell
	b.material_override = _dark
	c.add_child(b)
	var h := MeshInstance3D.new()
	h.mesh = _cell
	h.material_override = _hot
	h.scale = Vector3(1.06, 0.30, 1.06)
	c.add_child(h)
	host.add_child(c)
	c.global_position = global_position + out * 0.08
	var from: Vector3 = c.global_position
	var v: Vector3 = out * randf_range(1.1, 1.5) + Vector3.UP * randf_range(1.6, 2.1) + p.velocity * 0.4
	var spin := Vector3(randf_range(6, 11), randf_range(-4, 4), randf_range(-9, 9))
	var ground: float = p.global_position.y + 0.035
	var tw := c.create_tween()
	tw.tween_method(func(t: float) -> void:
		var at: Vector3 = from + v * t + Vector3.DOWN * 6.0 * t * t
		var down: float = 0.0
		if at.y < ground:
			# One low hop, and it lies there.
			var hit: float = (v.y + sqrt(maxf(v.y * v.y + 24.0 * (from.y - ground), 0.0))) / 12.0
			down = t - hit
			at.y = ground + maxf(0.0, 1.1 * down - 6.0 * down * down)
			at.x = from.x + v.x * (hit + minf(down, 0.18) * 0.5)
			at.z = from.z + v.z * (hit + minf(down, 0.18) * 0.5)
		c.global_position = at
		var s: float = t - maxf(0.0, down - 0.18)
		c.rotation = spin * s if down < 0.18 else Vector3(PI * 0.5, spin.y * s, 0.0), 0.0, 1.5, 1.5)
	tw.tween_property(c, ^"scale", Vector3.ONE * 0.01, 0.25)
	tw.tween_callback(c.queue_free)


func knock() -> void:
	Impact.land(get_tree().current_scene, global_position, Vector3.UP, -0.30, Color(0.55, 0.80, 1.0), self)


## Out to its own side of him.
func _away(p: Player) -> Vector3:
	var o: Vector3 = (global_position - p.global_position) * Vector3(1, 0, 1)
	return o.normalized() if o.length() > 0.05 else p.global_basis.x
