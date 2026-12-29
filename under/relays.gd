extends Node3D
## The relays, in rows: a cabinet every eighty centimetres, shut, and awake. Red
## lamps are what the copy is saying. `wave` runs down a row and turns them up.

const LONG: float = 0.82 ## one cabinet to the next
const CODE: String = """
shader_type spatial;
uniform float wave = -1.0;
uniform float zero = 0.0;
uniform vec3 half_size = vec3(0.4, 1.05, 0.39);
varying vec3 lp;
varying vec3 ln;
varying float n;
varying float on;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
void vertex() {
	lp = VERTEX; ln = NORMAL;
	n = h(MODEL_MATRIX[3].xz + float(INSTANCE_ID) * 0.37);
	on = smoothstep(0.0, 1.6, wave - (zero - MODEL_MATRIX[3].z) + 5.0 * n);
}
void fragment() {
	// Both long sides are doors: there is an aisle on one, and nobody sees the other.
	float side = step(0.5, abs(ln.x));
	float px = fwidth(lp.y) + 0.0005;
	float near = 1.0 - smoothstep(0.006, 0.05, px);
	float shelf = (lp.y + half_size.y) / 0.142;
	float fy = fract(shelf);
	vec3 c = vec3(0.075, 0.080, 0.090) * (0.85 + 0.3 * n);
	float lip = smoothstep(0.02, 0.05 + px * 7.0, fy) * smoothstep(1.0, 0.93 - px * 7.0, fy);
	vec2 mesh = abs(fract(vec2(lp.z * 95.0, lp.y * 95.0)) - 0.5);
	float hole = (1.0 - smoothstep(0.26, 0.34, length(mesh))) * near * step(fy, 0.62) * step(0.08, fy);
	c *= mix(1.0, (0.35 + 0.65 * lip) * (1.0 - 0.75 * hole), side);
	float edge = half_size.z - abs(lp.z);
	c = mix(c, vec3(0.15, 0.155, 0.17), side * (1.0 - smoothstep(0.018, 0.020 + px, edge)));
	vec2 cell = vec2(floor(lp.z * 34.0), floor(shelf));
	vec2 f = vec2(fract(lp.z * 34.0), fy);
	float lamp = step(max(abs(f.x - 0.5) - 0.26, abs(f.y - 0.80) - 0.05), 0.0) * step(0.55, h(cell + n * 40.0)) * step(0.05, edge);
	float blink = 0.45 + 0.55 * step(0.35, fract(TIME * (0.5 + 1.6 * h(cell + 3.0)) + h(cell + n)));
	vec3 tone = mix(vec3(0.22, 0.56, 1.0), vec3(1.0, 0.10, 0.04), step(0.5, h(cell + 9.0)));
	ALBEDO = c;
	METALLIC = 0.35;
	ROUGHNESS = 0.45;
	EMISSION = tone * lamp * side * blink * (1.8 + 3.0 * on);
	// What spills out of the bottom of the door, onto the water.
	EMISSION += vec3(1.0, 0.12, 0.05) * side * 0.05 * (1.0 + 2.0 * on) * exp(-(lp.y + half_size.y) * 5.0);
}"""

var _mat: ShaderMaterial


func _init() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = CODE


## How far down they have come on, metres from where the first row begins.
func wave(m: float) -> void:
	_mat.set_shader_parameter(&"wave", m)


## Along one side of something, from one z down to another. `x` is the middle of them.
func racks(x: float, from: float, to: float, y: float = 0.0) -> void:
	const STRETCH: int = 24
	var n: int = int((from - to) / LONG)
	if is_inside_tree():
		_mat.set_shader_parameter(&"zero", global_position.z + from)
	var box := BoxMesh.new()
	box.size = Vector3(0.80, 2.10, 0.78)
	box.material = _mat
	var rail := BoxMesh.new()
	rail.size = Vector3(0.16, 0.05, LONG)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.13, 0.135, 0.145)
	steel.metallic = 0.6
	steel.roughness = 0.45
	rail.material = steel
	# In stretches, so that what is behind him is not drawn.
	for c in ceili(float(n) / STRETCH):
		var some: int = mini(STRETCH, n - c * STRETCH)
		for m: Array in [[box, 1.05], [rail, 2.28]]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = m[0]
			mm.instance_count = some
			for k in some:
				mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(x, y + float(m[1]), from - LONG * (float(c * STRETCH + k) + 0.5))))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
