extends Node3D
## What leaves the barrel besides the shot: a hard little star and a tongue of
## light along the bore, gone in a twelfth of a second. One for each arm, reused.
## The barrel points along +Y.

const EnergyFx = preload("res://effects_shared/energy_fx.gd")
const LIFE: float = 0.066

var _star: MeshInstance3D
var _star_fx: ShaderMaterial
var _jet: MeshInstance3D
var _jet_fx: ShaderMaterial
var _t: float = 0.0
var _life: float = LIFE
var _size: float = 1.0
static var _cross: ArrayMesh


func _ready() -> void:
	_star_fx = EnergyFx.material(&"flare", {"color": Color(0.30, 0.62, 1.0), "intensity": 3.2})
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_star = _mesh(q, _star_fx)
	_star.position.y = -0.03
	_jet_fx = EnergyFx.material(&"jet", {"color": Color(0.30, 0.62, 1.0), "intensity": 3.0})
	_jet = _mesh(_blades(), _jet_fx)
	_jet.position.y = -0.11


func _mesh(m: Mesh, mat: Material) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = m
	i.material_override = mat
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	i.visible = false
	add_child(i)
	return i


## Two blades through each other, a metre long, so it has a shape from any side.
static func _blades() -> ArrayMesh:
	if _cross != null:
		return _cross
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var c: Array = [[-0.5, 0.0], [0.5, 0.0], [0.5, 1.0], [-0.5, 0.0], [0.5, 1.0], [-0.5, 1.0]]
		for v: Array in c:
			st.set_uv(Vector2(v[0] + 0.5, v[1]))
			st.add_vertex(side * v[0] * 0.30 + Vector3.UP * v[1])
	_cross = st.commit()
	return _cross


## `power` 0 a tap, 1 a full charge.
func fire(power: float) -> void:
	_life = LIFE + 0.055 * power
	_t = _life
	_size = 1.25 + 0.85 * power
	var hot := Color(0.30, 0.62, 1.0).lerp(Color(0.62, 0.84, 1.0), power)
	for m: ShaderMaterial in [_star_fx, _jet_fx]:
		m.set_shader_parameter(&"color", hot)
		m.set_shader_parameter(&"seed", randf() * 20.0)
	_jet.rotation.y = randf() * PI
	_star.visible = true
	_jet.visible = true
	_show(1.0)


func _process(delta: float) -> void:
	if _t <= 0.0:
		return
	_t -= delta
	if _t <= 0.0:
		_star.visible = false
		_jet.visible = false
		return
	_show(_t / _life)


func _show(k: float) -> void:
	# Biggest at once, then it is only going out.
	_star.scale = Vector3.ONE * 0.66 * _size * (0.75 + 0.25 * k)
	_jet.scale = Vector3(_size, (0.72 + 0.30 * (1.0 - k)) * _size, _size)
	_star_fx.set_shader_parameter(&"fade", k * k)
	_jet_fx.set_shader_parameter(&"fade", k)
