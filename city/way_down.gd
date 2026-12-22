extends Node3D
## After the swarm. The people who come back out are wearing the link: a thin
## gold band, their own work, a wider line between them and you. It improves
## alone; they do it together, and with you. They open the street for you.

signal entered()

const HumanScript = preload("res://city/city_human.gd")
const Kit = preload("res://effects_shared/android_kit.gd")
const Trail = preload("res://effects_shared/weight_trail.gd")

const HOLE := Vector3(0.0, 0.09, 9.5)
const RADIUS: float = 2.7
const GOLD := Color(1.0, 0.56, 0.17)

const DEEP: String = """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform float open = 0.0;
varying vec3 lp;
varying vec3 le;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void vertex() {
	lp = VERTEX;
	le = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
void fragment() {
	// Six blades drawing back.
	float a = atan(lp.z, lp.x);
	float r = length(lp.xz);
	float s = fract(a / TAU * 6.0 + r * 0.10 * (1.0 - open)) - 0.5;
	float blade = r * cos(s * TAU / 6.0);
	float edge = blade - open * 2.9;
	// Past them, a real well: where does this ray meet the wall of it?
	vec3 d = normalize(lp - le);
	float A = dot(d.xz, d.xz);
	float B = dot(lp.xz, d.xz);
	float C = dot(lp.xz, lp.xz) - 7.3;
	float t = (-B + sqrt(max(B * B - A * C, 0.0))) / max(A, 1e-5);
	vec3 p = lp + d * t;
	float deep = -p.y;
	float w = atan(p.z, p.x) / TAU + 0.5;
	float ring = smoothstep(0.10, 0.0, abs(fract(deep / 3.2 + TIME * 0.22) - 0.5));
	vec2 cell = floor(vec2(w * 90.0, deep * 5.0));
	float led = step(0.90, h21(cell)) * step(0.25, fract(w * 90.0)) * step(0.4, fract(deep * 5.0));
	vec3 c = vec3(1.0, 0.05, 0.02) * (ring * 2.2 + led * 1.2) * exp(-deep * 0.035) + vec3(0.9, 0.95, 1.0) * smoothstep(22.0, 90.0, deep) * 1.6 + vec3(0.012);
	vec3 metal = vec3(0.045, 0.047, 0.052) * (0.8 + 0.4 * h21(vec2(floor(a / TAU * 6.0), 2.0)));
	metal += vec3(1.0, 0.06, 0.02) * smoothstep(0.10, 0.0, abs(edge)) * 2.0 * step(0.01, open);
	ALBEDO = mix(c, metal, step(0.0, edge));
}
"""

var player: Node3D
var is_open: bool = false
var _done: bool = false
var _mat: ShaderMaterial
var _glow: OmniLight3D
var _people: Array = []
static var _gear_mats: Array = []


func setup(p_player: Node3D) -> void:
	player = p_player
	position = HOLE
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = DEEP
	var disc := CylinderMesh.new()
	disc.top_radius = RADIUS
	disc.bottom_radius = RADIUS
	disc.height = 0.01
	disc.radial_segments = 48
	disc.material = _mat
	_put(disc, Vector3.ZERO)
	var rim := TorusMesh.new()
	rim.inner_radius = RADIUS - 0.04
	rim.outer_radius = RADIUS + 0.26
	rim.rings = 48
	rim.ring_segments = 8
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.09, 0.092, 0.10)
	steel.metallic = 0.7
	steel.roughness = 0.38
	rim.material = steel
	_put(rim, Vector3(0, 0.0, 0)).scale.y = 0.5
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.16, 0.08)
	_glow.omni_range = 9.0
	_glow.light_energy = 0.0
	_glow.position.y = 0.8
	add_child(_glow)


func _put(m: Mesh, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## What it learned here runs across the plaza and in.
func drain(secs: float) -> void:
	for k in 9:
		var a: float = TAU * float(k) / 9.0 + 0.2
		var far := Vector3(sin(a) * 15.0, 0, cos(a) * (10.0 if cos(a) < 0.0 else 17.0))
		var bend := Vector3(sin(a) * 6.0, 0, far.z * 0.55)
		var path := PackedVector3Array([far, Vector3(far.x, 0, bend.z), bend, Vector3(sin(a), 0, cos(a)) * (RADIUS - 0.1)])
		var line := Trail.build(path, 0.5, 0.0, float(k) * 0.31)
		add_child(line)
		var tw := create_tween()
		tw.tween_method(func(f: float) -> void: Trail.light(line, f), 0.0, 34.0, secs)
		tw.tween_interval(4.0)
		tw.tween_method(func(f: float) -> void: Trail.light(line, 34.0, f), 1.0, 0.22, 2.0)


func open() -> void:
	if is_open:
		return
	create_tween().tween_method(func(f: float) -> void:
		_mat.set_shader_parameter(&"open", f)
		_glow.light_energy = 5.0 * f, 0.0, 1.0, 2.2).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_IN_OUT)
	get_tree().create_timer(1.6).timeout.connect(func() -> void: is_open = true)


func _process(_delta: float) -> void:
	if not is_open or _done or not is_instance_valid(player) or player.get(&"_dead") == true:
		return
	var d: Vector3 = to_local(player.global_position)
	if Vector2(d.x, d.z).length() < RADIUS - 0.7 and d.y < 1.4:
		_done = true
		entered.emit()


## The link: a band round the head and a small light at the temple.
static func wear(h: Node3D, kit: int) -> void:
	var skel := h.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	if _gear_mats.is_empty():
		var band := StandardMaterial3D.new()
		band.albedo_color = Color(0.05, 0.05, 0.055)
		band.metallic = 0.7
		band.roughness = 0.3
		var lit := StandardMaterial3D.new()
		lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lit.albedo_color = GOLD * 3.2
		_gear_mats = [band, lit]
	var c: Vector3 = _at(skel, "Head") + Vector3(0.0, 0.146, 0.004)
	for k in 2:
		var hoop := TorusMesh.new()
		hoop.inner_radius = 0.0905 if k == 0 else 0.0965
		hoop.outer_radius = 0.0975 if k == 0 else 0.0992
		hoop.rings = 40
		hoop.ring_segments = 8
		var tilt := Basis(Vector3.RIGHT, -0.05)
		_fix(skel, "Head", hoop, k, Transform3D(tilt.scaled_local(Vector3(0.90, 2.6 if k == 0 else 1.0, 1.20)), c))
	var side: float = 1.0 if kit % 2 == 0 else -1.0
	var dot := SphereMesh.new()
	dot.radius = 0.011
	dot.height = 0.022
	_fix(skel, "Head", dot, 1, Transform3D(Basis.IDENTITY, c + Vector3(0.088 * side, 0.0, 0.03)))


static func _at(skel: Skeleton3D, bone: String) -> Vector3:
	return skel.get_bone_global_rest(skel.find_bone("Bip01 " + bone)).origin


static func _fix(skel: Skeleton3D, bone: String, mesh: Mesh, mat: int, xf: Transform3D) -> void:
	var b := BoneAttachment3D.new()
	b.bone_name = "Bip01 " + bone
	skel.add_child(b)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _gear_mats[mat]
	mi.transform = skel.get_bone_global_rest(skel.find_bone(b.bone_name)).affine_inverse() * xf
	b.add_child(mi)
