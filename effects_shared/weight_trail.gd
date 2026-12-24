extends RefCounted
## The road the copied weights took: a braid of red light laid along a path.
## `front` is how many metres of it have been lit so far.

const CODE: String = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float front = 0.0;
uniform float strength = 1.0;
void fragment() {
	float d = UV.x;
	float across = abs(UV.y * 2.0 - 1.0);
	float core = smoothstep(0.24, 0.0, across);
	float halo = pow(1.0 - across, 2.0) * 0.22;
	// Packets running down the line.
	float run = fract(d * 0.085 - TIME * 0.9 + COLOR.r);
	float packet = smoothstep(0.80, 0.99, run) * step(run, 0.995);
	float head = exp(-max(front - d, 0.0) * 0.45) * 2.5;
	float on = step(d, front);
	vec3 red = vec3(1.0, 0.035, 0.015);
	ALBEDO = red * (core * (0.30 + 2.4 * packet + head) + halo * (0.5 + 2.0 * packet + head)) * on * strength;
}
"""

static var _shader: Shader


## Flat ribbon along `path`; `offset` shifts it sideways, `phase` (0..1) staggers its packets.
static func build(path: PackedVector3Array, width: float, offset: float = 0.0, phase: float = 0.0) -> MeshInstance3D:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var d: float = 0.0
	for i in path.size():
		var along: Vector3 = path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
		var side: Vector3 = along.cross(Vector3.UP)
		side = side.normalized() if side.length() > 0.05 else Vector3.RIGHT
		if i > 0:
			d += path[i].distance_to(path[i - 1])
		for k: float in [-0.5, 0.5]:
			st.set_color(Color(phase, 0, 0))
			st.set_uv(Vector2(d, k + 0.5))
			st.add_vertex(path[i] + side * (offset + k * width))
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func light(line: MeshInstance3D, front: float, strength: float = 1.0) -> void:
	var mat := line.material_override as ShaderMaterial
	mat.set_shader_parameter(&"front", front)
	mat.set_shader_parameter(&"strength", strength)
