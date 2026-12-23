extends Node3D
## Where the globe lands: a white-blue core, a shell of air, a ring along the floor.

const EnergyFx = preload("res://effects_shared/energy_fx.gd")
const FxHelpers = preload("res://datacenter/fx_helpers.gd")
const SoftParticleTexture = preload("res://player/particle_soft_texture.gd")
const BLUE := Color(0.22, 0.58, 1.0)
const BLAST_R: float = 6.0

var size: float = 1.0
var _t: float = 0.0
var _ball: MeshInstance3D
var _shell: MeshInstance3D
var _floor: MeshInstance3D
var _l: OmniLight3D
const LIFE: float = 0.75

func _ready() -> void:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 32
	s.rings = 16
	_ball = _mesh(s, EnergyFx.material(&"fireball", {"hot": Color(0.95, 0.99, 1.0), "mid": Color(0.25, 0.6, 1.0), "cool": Color(0.02, 0.08, 0.5), "intensity": 2.4, "turbulence": 3.0}))
	_shell = _mesh(s, EnergyFx.material(&"shock", {"color": BLUE, "intensity": 1.7, "edge_power": 4.2}))
	var p := PlaneMesh.new()
	p.size = Vector2.ONE * 2.0
	_floor = _mesh(p, EnergyFx.material(&"ground_ring", {"color": BLUE, "intensity": 1.8, "ring_width": 0.020, "fill": 0.16}))
	_floor.scale = Vector3.ONE * BLAST_R * 1.3 * size
	_l = OmniLight3D.new()
	_l.light_color = Color(0.5, 0.78, 1.0)
	_l.omni_range = 22.0 * size
	_l.shadow_enabled = false
	add_child(_l)
	for spec: Array in [[90, 0.9, 7.0, 24.0], [40, 1.3, 2.0, 9.0]]:
		var sp := FxHelpers.make_sparks(spec[0], spec[1], BLUE, 0.4, spec[2], spec[3])
		(sp.process_material as ParticleProcessMaterial).spread = 180.0
		tint(sp)
		add_child(sp)
		sp.emitting = true
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3, global_position + Vector3.DOWN * 5.0, 1)
	var got: Dictionary = {}
	await get_tree().physics_frame
	q.from = global_position + Vector3.UP * 0.3
	q.to = global_position + Vector3.DOWN * 5.0
	got = get_world_3d().direct_space_state.intersect_ray(q)
	_floor.visible = not got.is_empty()
	if not got.is_empty():
		_floor.global_position = got.position + Vector3.UP * 0.06

func _mesh(m: Mesh, mat: Material) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = m
	i.material_override = mat
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(i)
	return i

func _process(delta: float) -> void:
	_t += delta
	var f: float = clampf(_t / LIFE, 0.0, 1.0)
	var o: float = 1.0 - pow(1.0 - f, 4.0)
	_ball.scale = Vector3.ONE * size * lerpf(0.6, 2.3, 1.0 - pow(1.0 - clampf(_t / 0.4, 0.0, 1.0), 3.0))
	_ball.material_override.set_shader_parameter(&"fade", pow(1.0 - clampf(_t / 0.4, 0.0, 1.0), 1.4))
	_shell.scale = Vector3.ONE * size * lerpf(0.5, BLAST_R, o)
	_shell.material_override.set_shader_parameter(&"fade", pow(1.0 - f, 2.0))
	_floor.material_override.set_shader_parameter(&"ring_pos", 0.1 + 0.85 * o)
	_floor.material_override.set_shader_parameter(&"fade", pow(1.0 - f, 1.5))
	_l.light_energy = 10.0 * pow(1.0 - f, 2.5)
	if _t > 1.6:
		queue_free()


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
