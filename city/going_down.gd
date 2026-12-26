extends MultiMeshInstance3D
## Everybody else, seen from high up: out of every side street and down the same
## stairs. Nobody is running. It asked, and they are going.

const MANY: int = 640
const PACE_: float = 1.45
const CODE: String = """
shader_type spatial;
varying vec3 coat;
void vertex() {
	float ph = TIME * 6.4 + INSTANCE_CUSTOM.x * 6.283;
	float leg = step(VERTEX.y, 0.86) * sign(VERTEX.x);
	float arm = step(0.86, VERTEX.y) * step(0.21, abs(VERTEX.x)) * sign(VERTEX.x);
	VERTEX.z += sin(ph) * (leg * (0.86 - VERTEX.y) * 0.42 - arm * (1.42 - VERTEX.y) * 0.34);
	VERTEX.y *= 0.92 + 0.14 * INSTANCE_CUSTOM.y;
	float w = INSTANCE_CUSTOM.z;
	vec3 c = w < 0.35 ? vec3(0.05, 0.06, 0.08) : w < 0.55 ? vec3(0.16, 0.15, 0.14) : w < 0.7 ? vec3(0.10, 0.14, 0.22) : w < 0.8 ? vec3(0.28, 0.10, 0.08) : w < 0.9 ? vec3(0.30, 0.27, 0.22) : vec3(0.10, 0.16, 0.12);
	coat = VERTEX.y > 1.44 ? mix(vec3(0.05, 0.035, 0.03), vec3(0.34, 0.22, 0.16), step(0.0, NORMAL.z)) : VERTEX.y < 0.8 ? vec3(0.045, 0.05, 0.065) : c;
}
void fragment() { ALBEDO = coat; ROUGHNESS = 0.9; SPECULAR = 0.2; }"""

var _ways: Array[Curve3D] = []
var _of: PackedInt32Array = []
var _at: PackedFloat32Array = []
var _off: PackedVector2Array = []


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Up the avenue on both sides, and in from the two side streets.
	for w: Array in [[Vector3(-7, 0, 8), Vector3(-4.6, 0, 30), Vector3(-1.4, 0, 45), Vector3(-1.0, 0, 51)], [Vector3(7, 0, 8), Vector3(4.6, 0, 30), Vector3(1.4, 0, 45), Vector3(1.0, 0, 51)],
		[Vector3(-44, 0, 24), Vector3(-16, 0, 30), Vector3(-4.0, 0, 41), Vector3(-1.2, 0, 46.5), Vector3(-1.0, 0, 51)], [Vector3(44, 0, 24), Vector3(16, 0, 30), Vector3(4.0, 0, 41), Vector3(1.2, 0, 46.5), Vector3(1.0, 0, 51)]]:
		var c := Curve3D.new()
		for k in w.size():
			var way: Vector3 = ((w[mini(k + 1, w.size() - 1)] as Vector3) - (w[maxi(k - 1, 0)] as Vector3)) * 0.18
			c.add_point(w[k], -way, way)
		_ways.append(c)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _somebody()
	multimesh.instance_count = MANY
	for i in MANY:
		var k: int = i % 4
		_of.append(k)
		_at.append(rng.randf() * _ways[k].get_baked_length())
		_off.append(Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(0.92, 1.08)))
		multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), 0))
	custom_aabb = AABB(Vector3(-50, -1, 0), Vector3(100, 5, 56))
	_process(0.0)


func _process(delta: float) -> void:
	for i in MANY:
		var c: Curve3D = _ways[_of[i]]
		var long: float = c.get_baked_length()
		_at[i] = fmod(_at[i] + delta * PACE_ * _off[i].y, long)
		var p: Vector3 = c.sample_baked(_at[i])
		var n: Vector3 = (c.sample_baked(minf(_at[i] + 0.4, long)) - c.sample_baked(maxf(_at[i] - 0.4, 0.0))).normalized()
		# Wide in the street, and close together at the stairs.
		p += n.cross(Vector3.UP) * _off[i].x * lerpf(3.6, 0.9, smoothstep(0.55, 0.92, _at[i] / long))
		p.y -= maxf(0.0, p.z - 49.0) * 0.55
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(n.x, n.z)), p))


func _somebody() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b: Array in [[Vector3(0.15, 0.86, 0.17), Vector3(-0.095, 0.43, 0)], [Vector3(0.15, 0.86, 0.17), Vector3(0.095, 0.43, 0)], [Vector3(0.40, 0.60, 0.23), Vector3(0, 1.14, 0)],
		[Vector3(0.10, 0.58, 0.12), Vector3(-0.26, 1.13, 0)], [Vector3(0.10, 0.58, 0.12), Vector3(0.26, 1.13, 0)]]:
		var m := BoxMesh.new()
		m.size = b[0]
		st.append_from(m, 0, Transform3D(Basis.IDENTITY, b[1]))
	var h := SphereMesh.new()
	h.radius = 0.115
	h.height = 0.27
	h.radial_segments = 8
	h.rings = 4
	st.append_from(h, 0, Transform3D(Basis.IDENTITY, Vector3(0, 1.60, 0)))
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = CODE
	var out: ArrayMesh = st.commit()
	out.surface_set_material(0, mat)
	return out
