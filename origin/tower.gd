extends AnimatableBody3D
## One building, used as a fist: up out of the floor, or down from the streets
## overhead. The square it will fill is drawn first.

const LOOK: String = """
shader_type spatial;
uniform vec3 size;
uniform float heat = 0.0;
varying vec3 lp; varying vec3 ln;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void vertex() { lp = VERTEX * size; ln = NORMAL; }
void fragment() {
	ALBEDO = vec3(0.016, 0.017, 0.02); ROUGHNESS = 0.2; SPECULAR = 0.6;
	vec2 w = vec2(abs(ln.x) > 0.5 ? lp.z : lp.x, lp.y) / vec2(0.62, 0.9);
	vec2 f = fract(w); float r = h21(floor(w));
	float pane = step(0.18, f.x) * step(f.x, 0.82) * step(0.25, f.y) * step(f.y, 0.75) * (1.0 - step(0.5, abs(ln.y)));
	vec3 e = 0.5 * size - abs(lp);
	float edge = smoothstep(0.07, 0.02, min(min(e.x + step(0.5, abs(ln.x)), e.y + step(0.5, abs(ln.y))), e.z + step(0.5, abs(ln.z))));
	EMISSION = mix(vec3(0.75, 0.86, 1.0), vec3(1.0, 0.09, 0.04), step(0.8, fract(r * 7.0)) ) * pane * step(0.6, r) * (0.10 + 0.25 * heat) + vec3(1.0, 0.07, 0.03) * edge * (0.35 + heat * 2.0);
}
"""
const MARK: String = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform float f = 0.0;
void fragment() {
	vec2 d = 0.5 - abs(UV - 0.5);
	float m = min(d.x, d.y);
	ALBEDO = vec3(1.0, 0.07, 0.03) * (smoothstep(0.035, 0.0, m) * 2.5 + step(max(abs(UV.x - 0.5), abs(UV.y - 0.5)), 0.5 * f) * 0.55);
}
"""
const WARN: float = 1.0

signal struck(at: Vector3, half: float)

var busy: bool = false
var from_above: bool = false
var up: bool = false ## solid, and in the way
var half: float = 1.6
var _t: float = 0.0
var _stay: float = 6.0
var _high: float = 5.0
var _mesh: MeshInstance3D
var _mark: MeshInstance3D
var _mat: ShaderMaterial
var _mark_mat: ShaderMaterial
var _shape: BoxShape3D
var _col: CollisionShape3D
var _hit: bool = false


func _ready() -> void:
	sync_to_physics = false
	collision_layer = 1
	collision_mask = 0
	_shape = BoxShape3D.new()
	_col = CollisionShape3D.new()
	_col.shape = _shape
	_col.disabled = true
	add_child(_col)
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = LOOK
	_mesh = MeshInstance3D.new()
	_mesh.mesh = BoxMesh.new()
	_mesh.material_override = _mat
	add_child(_mesh)
	_mark_mat = ShaderMaterial.new()
	_mark_mat.shader = Shader.new()
	_mark_mat.shader.code = MARK
	_mark = MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	_mark.mesh = q
	_mark.material_override = _mark_mat
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mark)
	visible = false
	set_physics_process(false)


func strike(at: Vector3, above: bool, stay: float, wide: float, high: float) -> void:
	busy = true
	up = false
	_hit = false
	from_above = above
	_t = 0.0
	_stay = stay
	_high = high
	half = wide * 0.5
	position = Vector3(at.x, 0, at.z)
	var size := Vector3(wide, high, wide)
	_shape.size = size
	_mesh.scale = size
	_mat.set_shader_parameter(&"size", size)
	_mark.scale = Vector3(wide, 1, wide)
	_mark.position.y = 0.03
	_mark.visible = true
	visible = true
	_place(0.0)
	set_physics_process(true)


func clear() -> void:
	if busy and _t < WARN + _stay:
		_t = WARN + _stay


func _place(k: float) -> void:
	var y: float = lerpf(105.0, _high * 0.5, k) if from_above else lerpf(-_high * 0.5 - 0.05, _high * 0.5 - 0.05, k)
	_mesh.position.y = y
	_col.position.y = y


func _physics_process(delta: float) -> void:
	_t += delta
	if _t < WARN:
		_mark_mat.set_shader_parameter(&"f", _t / WARN)
		_mesh.visible = from_above and _t > WARN - 0.28
		if _mesh.visible:
			_place(pow(1.0 - (WARN - _t) / 0.28, 2.0))
		return
	_mesh.visible = true
	var s: float = _t - WARN
	if not _hit:
		_hit = true
		up = true
		_mark.visible = false
		struck.emit(position, half)
	if s < _stay:
		_place(1.0 if from_above else minf(1.0, s / 0.16))
		_mat.set_shader_parameter(&"heat", exp(-s * 2.5))
		_col.disabled = not from_above and s < 0.10
		return
	var out: float = (s - _stay) / (0.9 if from_above else 0.7)
	_col.disabled = true
	up = false
	_place(1.0 - out * out)
	if out >= 1.0:
		busy = false
		visible = false
		set_physics_process(false)
