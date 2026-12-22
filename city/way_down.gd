extends Node3D
## After the swarm. The people who stayed took what it left behind and wear it:
## its arms, its shoulders, its eyes, running blue instead of red. It improves
## alone; they do it together, and with you. They open the street for you.

signal entered()

const HumanScript = preload("res://city/city_human.gd")
const Kit = preload("res://effects_shared/android_kit.gd")
const Trail = preload("res://effects_shared/weight_trail.gd")

const HOLE := Vector3(0.0, 0.09, 9.5)
const RADIUS: float = 2.7
const BLUE := Color(0.16, 0.55, 1.0)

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


## One of them, in borrowed parts. Which parts is up to `kit`.
static func wear(h: Node3D, kit: int) -> void:
	var skel := h.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	if _gear_mats.is_empty():
		var plate := Kit.material(Color(0.035, 0.036, 0.042), Color(0.014, 0.014, 0.016), BLUE, 3.4, 0.34, 0.5)
		var eye := StandardMaterial3D.new()
		eye.albedo_color = Color(0.02, 0.05, 0.08)
		eye.emission_enabled = true
		eye.emission = BLUE
		eye.emission_energy_multiplier = 6.0
		_gear_mats = [plate, eye]
	var arms: Array = [["L"], ["R"], ["L", "R"], ["L"], ["R"]][kit % 5]
	for s: String in arms:
		var up: Vector3 = _at(skel, s + " UpperArm")
		var el: Vector3 = _at(skel, s + " Forearm")
		var hand: Vector3 = _at(skel, s + " Hand")
		var arm: Array = Kit.limb(up.distance_to(el) * 0.92, 0.066, 0.074, 0.35, 0.056, 1.0, 1.0, 0.0, true, 9)
		_fix(skel, s + " UpperArm", Kit.loft(arm, 18), 0, Kit.along(up + (el - up) * 0.06, el, Vector3.FORWARD))
		var fore: Array = Kit.limb(el.distance_to(hand) * 0.98, 0.056, 0.068, 0.3, 0.044, 1.0, 1.0, 0.0, true, 9)
		_fix(skel, s + " Forearm", Kit.loft(fore, 18), 0, Kit.along(el, hand, Vector3.FORWARD))
		_fix(skel, s + " Forearm", Kit.loft([Kit.ring(-0.05, 0.02, 0.02), Kit.ring(-0.03, 0.062, 0.062), Kit.ring(0.03, 0.062, 0.062), Kit.ring(0.05, 0.02, 0.02)], 16), 0, Kit.along(el, hand, Vector3.FORWARD))
		var pad: Array = []
		for i in 7:
			var t: float = float(i) / 6.0
			var r: float = 0.088 * sin(t * PI * 0.55 + 0.30)
			pad.append(Kit.ring(t * 0.15, r, r, 0.0, 1.0, 1.0 if i == 4 else 0.0))
		_fix(skel, s + " UpperArm", Kit.loft(pad, 20), 0, Kit.along(up + Vector3(0, 0.055, 0), up + (el - up) * 0.5, Vector3.FORWARD))
		# A light down the outside of it.
		var out: Vector3 = Vector3(signf(up.x), 0.25, 0.0).normalized() * 0.066
		_fix(skel, s + " Forearm", Kit.loft([Kit.ring(0.0, 0.0, 0.0), Kit.ring(0.01, 0.008, 0.008), Kit.ring(0.15, 0.008, 0.008), Kit.ring(0.16, 0.0, 0.0)], 8), 1, Kit.along(el.lerp(hand, 0.15) + out, hand + out, Vector3.FORWARD))
	if kit % 2 == 0:
		# One eye of theirs over one of his own.
		var hd: Vector3 = _at(skel, "Head")
		var e: Vector3 = hd + Vector3(0.034, 0.088, 0.108)
		_fix(skel, "Head", Kit.loft([Kit.ring(0.0, 0.026, 0.021), Kit.ring(0.018, 0.024, 0.019), Kit.ring(0.022, 0.016, 0.012)], 14), 0, Kit.along(e, e + Vector3(0, 0, 1), Vector3.UP))
		_fix(skel, "Head", Kit.loft([Kit.ring(0.0, 0.0, 0.0), Kit.ring(0.001, 0.012, 0.010), Kit.ring(0.006, 0.012, 0.010), Kit.ring(0.007, 0.0, 0.0)], 12), 1, Kit.along(e + Vector3(0, 0, 0.020), e + Vector3(0, 0, 1), Vector3.UP))
		_fix(skel, "Head", Kit.loft([Kit.ring(0.0, 0.007, 0.012), Kit.ring(0.13, 0.007, 0.012)], 8), 0, Kit.along(e + Vector3(0.024, 0, 0.0), hd + Vector3(0.088, 0.10, 0.0), Vector3.UP))
	if kit % 3 != 1:
		var ch: Vector3 = _at(skel, "Spine2")
		_fix(skel, "Spine2", Kit.loft(Kit.limb(0.30, 0.07, 0.085, 0.5, 0.06, 0.55, 1.0, 0.0, true, 9), 16), 0, Kit.along(ch + Vector3(0, -0.10, -0.15), ch + Vector3(0, 0.4, -0.15), Vector3.FORWARD))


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
