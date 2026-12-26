extends "res://city/city_human.gd"
## Whoever is making this. Cap on backwards, one thing in each ear, up too late.

## His own shape and clothes, measured and cut outside the game: tools/film/me.
const Arm = preload("res://prologue/arm.gd")
const SHAPE: String = "res://desk/me_head.bin"
const CLOTHES: String = "res://desk/me_body.bin"
## Wool, six panels, and the gap over the forehead with the strap that closes it.
const CAP: String = "shader_type spatial;
render_mode cull_disabled;
float grain(vec2 p) { return fract(sin(dot(floor(p), vec2(12.99, 78.23))) * 43758.5); }
void fragment() {
	float a = UV.x > PI ? UV.x - TAU : UV.x;
	float e = UV.y;
	vec3 c = vec3(0.034, 0.032, 0.040) * (0.8 + 0.4 * grain(UV * vec2(190.0, 330.0)));
	ROUGHNESS = 0.95;
	SPECULAR = 0.12;
	float hole = pow(abs(a) / 0.56, 2.6) + pow(max(e - 0.13, 0.0) / 0.25, 2.0);
	bool strap = abs(a) < 0.58 && e < 0.125;
	if (hole < 1.0 && !strap) discard;
	if (strap) {
		c = vec3(0.022, 0.022, 0.021);
		ROUGHNESS = 0.6;
		SPECULAR = 0.2;
		vec2 h = vec2(fract(a * 14.0) - 0.5, (e - 0.065) * 9.0);
		if (length(h) < 0.16 && abs(a) < 0.5) c *= 0.15;
		if (abs(abs(a) - 0.22) < 0.006 && e > 0.04) c *= 0.3;
		if (e > 0.117) c *= 3.0;
		if (abs(a - 0.56) < 0.025 && e > 0.02 && e < 0.11) c = vec3(0.16);
	} else {
		if (hole < 1.10) c *= 1.9;
		float seam = abs(fract(UV.x * 3.0 / PI) - 0.5);
		c *= 1.0 - 0.45 * smoothstep(0.488, 0.497, seam);
		if (e < 0.075) c *= 0.88 + 0.12 * step(0.004, abs(e - 0.066));
	}
	ALBEDO = c;
	if (FRONT_FACING) { ALBEDO = vec3(0.006, 0.005, 0.005); SPECULAR = 0.0; }
}"
const CAP_TALL: float = 0.094 ## it sits down on his head
const HEAD: Array = ["Male_Adult_08", "m014"]

var cap: Node3D
var pods: Array[Node3D] = []
var hands: Array = [] ## left, right
var fingers: Array = []
var _sat := Vector3.INF
var typing: float = 0.0 ## 0 resting on the keys, 1 going
var keys: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## where each hand lives
var _k: float = 0.0
var _going: float = 0.0 ## typing, but hands do not start or stop in no time


var _eyes: Array[BoneAttachment3D] = []


func _paint(tex: String, part: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(tex)
	m.roughness = 0.62 if part == "head" else 0.86
	m.metallic_specular = 0.32
	m.cull_mode = BaseMaterial3D.CULL_DISABLED # the inside of the collar
	# Painted for a flat light; these rooms have real ones.
	m.albedo_color = Color(0.66, 0.65, 0.65) if part == "head" else Color(0.60, 0.59, 0.58)
	if part == "head":
		m.subsurf_scatter_enabled = true
		m.subsurf_scatter_strength = 0.18
		m.subsurf_scatter_skin_mode = true
		# Hair takes no sheen off the lights, or black goes gray.
		m.metallic = 1.0
		m.metallic_texture = load("res://desk/me_hair.png")
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return m


## That person's bones, his face, his clothes.
func _keep(mi: MeshInstance3D) -> void:
	var from: Mesh = mi.mesh
	var to := ArrayMesh.new()
	for i in from.get_surface_count():
		var part: String = from.surface_get_material(i).resource_name.get_slice("_", 1)
		var a: Array = from.surface_get_arrays(i)
		if part == "head":
			var was: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			a[Mesh.ARRAY_VERTEX] = _flat(_vectors(FileAccess.get_file_as_bytes(SHAPE)))
			a[Mesh.ARRAY_NORMAL] = _round(a, was)
			a[Mesh.ARRAY_TANGENT] = null
		elif part == "body":
			a = _clothes()
		else:
			continue
		to.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		to.surface_set_material(to.get_surface_count() - 1, _paint("res://desk/me_%s.jpg" % part, part))
	mi.mesh = to


static func _vectors(b: PackedByteArray) -> PackedVector3Array:
	var f: PackedFloat32Array = b.to_float32_array()
	var out := PackedVector3Array()
	out.resize(f.size() / 3)
	for i in out.size():
		out[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
	return out


## Points, normals, uvs, bones, weights, triangles, one after another.
static func _clothes() -> Array:
	var b: PackedByteArray = FileAccess.get_file_as_bytes(CLOTHES)
	var n: int = b.decode_s32(0)
	var faces: int = b.decode_s32(4)
	var per: int = b.decode_s32(8)
	var at: int = 12
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _vectors(b.slice(at, at + n * 12))
	at += n * 12
	a[Mesh.ARRAY_NORMAL] = _vectors(b.slice(at, at + n * 12))
	at += n * 12
	var f: PackedFloat32Array = b.slice(at, at + n * 8).to_float32_array()
	var uv := PackedVector2Array()
	for i in n:
		uv.append(Vector2(f[i * 2], f[i * 2 + 1]))
	a[Mesh.ARRAY_TEX_UV] = uv
	at += n * 8
	a[Mesh.ARRAY_BONES] = b.slice(at, at + n * per * 4).to_int32_array()
	at += n * per * 4
	a[Mesh.ARRAY_WEIGHTS] = b.slice(at, at + n * per * 4).to_float32_array()
	at += n * per * 4
	a[Mesh.ARRAY_INDEX] = b.slice(at, at + faces * 4).to_int32_array()
	return a


## Which way it faces now that it has moved: the old way, turned by as much as
## the surface has.
func _round(a: Array, was: PackedVector3Array) -> PackedVector3Array:
	var now: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var t: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var by: Dictionary = {}
	for i in range(0, t.size(), 3):
		var f0: Vector3 = (was[t[i + 2]] - was[t[i]]).cross(was[t[i + 1]] - was[t[i]])
		var f1: Vector3 = (now[t[i + 2]] - now[t[i]]).cross(now[t[i + 1]] - now[t[i]])
		for k in 3:
			var at: Vector3i = Vector3i(was[t[i + k]] * 20000.0)
			var e: Array = by.get(at, [Vector3.ZERO, Vector3.ZERO])
			by[at] = [e[0] + f0, e[1] + f1]
	var out := n.duplicate()
	for i in n.size():
		var e: Array = by.get(Vector3i(was[i] * 20000.0), [Vector3.ZERO, Vector3.ZERO])
		if (e[0] as Vector3).length() > 0.0 and (e[1] as Vector3).length() > 0.0:
			out[i] = (n[i] + (e[1] as Vector3).normalized() - (e[0] as Vector3).normalized()).normalized()
	return out


## Hat hair: nothing up there sticks out past the inside of the cap.
func _flat(v: PackedVector3Array) -> PackedVector3Array:
	var mid := Vector3(-0.0098, 1.7117, 0.0165)
	var tilt := Basis(Vector3.RIGHT, -0.13)
	for i in v.size():
		var d: Vector3 = tilt.inverse() * (Vector3(v[i].x, v[i].z, -v[i].y) - mid) # it was made lying on its back
		if d.y < 0.004:
			continue
		var k: float = (d / Vector3(0.0845, 0.0820, 0.1040)).length()
		if k > 1.0:
			var to: Vector3 = mid + tilt * (d / k)
			v[i] = Vector3(to.x, -to.z, to.y)
	return v


func _build_body() -> void:
	_her = 0
	_rig = (load(PEOPLE + "%s/%s.fbx" % [HEAD[0], HEAD[0]]) as PackedScene).instantiate() as Node3D
	add_child(_rig)
	var skel := _rig.get_node(^"Skeleton3D") as Skeleton3D
	for n in _rig.find_children("*", "MeshInstance3D", true, false):
		_keep(n)
	_anim = _rig.get_node(^"AnimationPlayer") as AnimationPlayer
	if not _libs.has(false):
		_libs[false] = load(PEOPLE + "moves/m.res")
	_anim.add_animation_library(&"move", _libs[false])
	_bend = Neck.new()
	skel.add_child(_bend)
	for side: String in ["L", "R"]:
		var a := Arm.new()
		a.chain = [StringName("Bip01 %s UpperArm" % side), StringName("Bip01 %s Forearm" % side), StringName("Bip01 %s Hand" % side), StringName("Bip01 %s Finger2" % side)]
		skel.add_child(a)
		hands.append(a)
		var f := Fingers.new()
		f.side = side
		skel.add_child(f)
		fingers.append(f)
	_face = Face.new()
	skel.add_child(_face)
	_face.mood = &"alert"
	_face.hood = 0.55
	for b: String in ["Bip01 LEye", "Bip01 REye"]:
		var e := BoneAttachment3D.new()
		e.bone_name = b
		skel.add_child(e)
		_eyes.append(e)
	_dress(skel)
	_pace = walk_speed


## The cap, the right way round for him. Made in the head's own upright space.
func _dress(skel: Skeleton3D) -> void:
	var on := BoneAttachment3D.new()
	on.bone_name = "Bip01 Head"
	skel.add_child(on)
	var up := Node3D.new()
	up.basis = skel.get_bone_global_rest(skel.find_bone("Bip01 Head")).basis.orthonormalized().inverse()
	on.add_child(up)
	cap = Node3D.new()
	cap.position = Vector3(0.0, 0.135, 0.006)
	cap.rotation.x = -0.27
	up.add_child(cap)
	var black := ShaderMaterial.new()
	black.shader = Shader.new()
	black.shader.code = CAP
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var N: int = 72
	var M: int = 22
	var p := func(i: int, j: int) -> Vector3:
		var a: float = TAU * float(i) / N
		var e: float = -0.10 + (PI * 0.5 + 0.10) * float(j) / M
		# Six panels: it creases a little where they are sewn.
		var seam: float = 1.0 - 0.010 * pow(absf(cos(a * 3.0)), 24.0) * cos(e)
		var c: float = pow(maxf(cos(e), 0.0), 0.80)
		var low: float = -0.018 * sin(a) * sin(a) * (1.0 - clampf(e / 0.5, 0.0, 1.0))
		return Vector3(0.0955 * sin(a) * c, CAP_TALL * pow(maxf(sin(maxf(e, 0.0)), 0.0), 0.92) + minf(e, 0.0) * 0.098 + low, (0.117 if cos(a) > 0.0 else 0.114) * cos(a) * c) * seam
	for i in N:
		for j in M:
			for q: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var v: Vector3 = p.call(i + int(q[0]), j + int(q[1]))
				st.set_uv(Vector2((float(i + int(q[0])) / N - 0.0) * TAU, float(j + int(q[1])) / M))
				st.set_normal((v / Vector3(0.0085, 0.0096, 0.0125)).normalized())
				st.add_vertex(v)
	# His own hair, where the strap lets you see it.
	var under := MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 0.5
	dome.height = 1.0
	under.mesh = dome
	under.scale = Vector3(0.1815, 0.1815, 0.2235)
	under.position = Vector3(0, 0.0, 0.0015)
	var hair := ShaderMaterial.new()
	hair.shader = Shader.new()
	hair.shader.code = """shader_type spatial;
render_mode cull_disabled;
varying vec3 p;
float h(vec2 q) { return fract(sin(dot(floor(q), vec2(12.99, 78.23))) * 43758.5); }
void vertex() { p = VERTEX; }
void fragment() {
	if (p.y < 0.035) discard; // only what the gap in the cap shows
	// Combed forward and flattened by the hat.
	float s = p.x * 150.0 + sin(p.z * 22.0 + p.x * 9.0) * 6.0 + sin(p.z * 41.0 + p.x * 14.0) * 2.5;
	float k = mix(h(vec2(s, 1.0)), h(vec2(s * 2.7, 4.0)), 0.5);
	ALBEDO = vec3(0.0036, 0.0030, 0.0030) * (0.75 + 0.5 * k);
	NORMAL = normalize(NORMAL + vec3((k - 0.5) * 0.5, 0.0, 0.0));
	ROUGHNESS = 0.80; SPECULAR = 0.10;
}"""
	under.material_override = hair
	cap.add_child(under)
	_locks()
	# The brim, down the back of his neck.
	var b := func(u: float, w: float) -> Vector3:
		var a: float = PI + u * 0.92
		var out: float = 0.074 * w * sqrt(maxf(1.0 - u * u * 0.82, 0.0))
		return Vector3(0.092 * sin(a), -0.006 - 0.016 * u * u - 0.32 * out, 0.112 * cos(a) - out)
	for i in 24:
		for j in 6:
			for q: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				st.set_uv(Vector2(PI, 0.5))
				st.set_normal(Vector3(0, 1, -0.3).normalized())
				st.add_vertex(b.call(-1.0 + 2.0 * float(i + int(q[0])) / 24.0, float(j + int(q[1])) / 6.0))
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = black
	cap.add_child(m)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.86, 0.86, 0.85)
	white.roughness = 0.3
	for s: float in [-1.0, 1.0]:
		var pod := Node3D.new()
		pod.position = Vector3(0.0838 * s, 0.074, 0.016)
		pod.rotation = Vector3(-0.16, 0, 0.10 * s)
		up.add_child(pod)
		pods.append(pod)
		var bud := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.5
		ball.height = 1.0
		bud.mesh = ball
		bud.scale = Vector3(0.0078, 0.0128, 0.0118)
		bud.material_override = white
		pod.add_child(bud)
		var stem := MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.radius = 0.0024
		c.height = 0.024
		stem.mesh = c
		stem.material_override = white
		stem.position = Vector3(0.0010 * s, -0.0125, 0.0042)
		stem.rotation.x = -0.10
		pod.add_child(stem)


## It is wavy, and a little of it gets out through the gap in the cap.
func _locks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var on := func(a: float, e: float) -> Vector3:
		var c: float = pow(cos(e), 0.80)
		return Vector3(0.0955 * sin(a) * c, CAP_TALL * sin(e), 0.117 * cos(a) * c)
	var all: Array = [] # root angle, height, which way it falls, how long, how wide
	for k in 46:
		var a: float = lerpf(-0.60, 0.60, (float(k) + rng.randf()) / 46.0)
		var row: float = float(k % 3)
		all.append([a, (0.27 + 0.05 * row) * (1.0 - 0.75 * a * a), 0.95 + 0.5 * a + rng.randf_range(-0.22, 0.22), rng.randf_range(0.011, 0.016) + 0.003 * row, rng.randf_range(0.0030, 0.0048)])
	for l: Array in all:
		var root: Vector3 = (on.call(l[0], l[1]) as Vector3) * (0.95 if float(l[1]) > 0.0 else 0.985)
		var out: Vector3 = Vector3(root.x, root.y * 0.8, root.z).normalized()
		var side: Vector3 = Vector3.UP.cross(out).normalized()
		var fall: Vector3 = (Vector3.DOWN + side * float(l[2]) * 0.8).normalized()
		var lift: float = 0.0065
		var turn: float = float(l[0]) * 7.0 + rng.randf_range(-0.5, 0.5) # it waves together
		var waves: float = rng.randf_range(4.6, 6.0)
		var N: int = 13
		var line := PackedVector3Array()
		for i in N:
			var u: float = float(i) / float(N - 1)
			var w: float = float(l[3]) * 0.13 * u
			var q: Vector3 = root + fall * float(l[3]) * u + out * (lift * sin(minf(u * 2.6, PI * 0.8)) + w * cos(turn + waves * u)) + side * w * sin(turn + waves * u) * 1.3
			# Over the skull, never into it.
			var r: float = Vector3(q.x / 0.0915, maxf(q.y, 0.0) / (CAP_TALL - 0.003), q.z / 0.1125).length()
			if r < 1.0 and q.y > -0.004:
				q = Vector3(q.x / r, q.y, q.z / r) if q.y < 0.02 else q / r
			line.append(q)
		for i in N - 1:
			for f in 6:
				for tri: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
					var j: int = i + int(tri[0])
					var th: float = TAU * float(f + int(tri[1])) / 6.0
					var way: Vector3 = (line[mini(j + 1, N - 1)] - line[maxi(j - 1, 0)]).normalized()
					var x: Vector3 = way.cross(out).normalized()
					var y: Vector3 = x.cross(way).normalized()
					var u: float = float(j) / float(N - 1)
					var thick: float = float(l[4]) * pow(1.0 - u, 0.70) * (0.55 + 0.45 * minf(u * 4.0, 1.0))
					var n: Vector3 = x * cos(th) + y * sin(th) * 0.30
					st.set_uv(Vector2(float(f + int(tri[1])) / 6.0, u))
					st.set_normal(n.normalized())
					st.add_vertex(line[j] + n * thick)
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
render_mode cull_disabled;
float h(float q) { return fract(sin(floor(q) * 12.99) * 43758.5); }
void fragment() {
	float k = mix(h(UV.x * 30.0 + UV.y * 2.0), h(UV.x * 77.0 + 5.0), 0.5);
	if (UV.y > 0.30 && k < (UV.y - 0.30) * 1.15) discard; // it ends in ends
	ALBEDO = vec3(0.0060, 0.0048, 0.0046) * (0.40 + 1.2 * k);
	NORMAL = normalize(NORMAL + vec3(k - 0.5, 0.0, 0.0) * 0.6);
	ROUGHNESS = 0.62; SPECULAR = 0.22;
}"""
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	cap.add_child(mi)


## What the fingers do: over the keys, going down one at a time.
class Fingers extends SkeletonModifier3D:
	var side: String = "L"
	var on: float = 0.0 ## 0 leave them alone, 1 curled over the keys
	var typing: float = 0.0
	var t: float = 0.0

	func _turn(s: Skeleton3D, i: int, axis: Vector3, by: float) -> void:
		var x: Transform3D = s.get_bone_global_pose(i)
		x.basis = Basis(axis, by) * x.basis
		s.set_bone_global_pose(i, x)

	func _process_modification_with_delta(d: float) -> void:
		if on <= 0.001:
			return
		t += d
		var s: Skeleton3D = get_skeleton()
		var n: String = "Bip01 %s " % side
		var hand: int = s.find_bone(n + "Hand")
		var down: Vector3 = (s.global_basis.inverse() * Vector3.DOWN).normalized()
		var at := func(b: String) -> Vector3: return s.get_bone_global_pose(s.find_bone(n + b)).origin
		# Palm to the desk, a little open to the thumb.
		var way: Vector3 = (at.call("Finger2") - s.get_bone_global_pose(hand).origin).normalized()
		var over: Vector3 = at.call("Finger1") - at.call("Finger4")
		over = (over - way * over.dot(way)).normalized()
		var flat: Vector3 = way.cross(down).normalized()
		if flat.dot(over) < 0.0:
			flat = -flat
		flat = (flat - down * 0.16).normalized()
		_turn(s, hand, way, over.signed_angle_to(flat, way) * on)
		for f in range(1, 5):
			var q: float = t * (5.6 + 0.9 * float(f % 3)) + float(f * f) * 1.7 + (2.2 if side == "L" else 0.0)
			var hit: float = pow(maxf(sin(q), 0.0), 7.0) * typing
			var lift: float = pow(maxf(sin(q - 0.55), 0.0), 3.0) * typing * 0.16
			var a: Vector3 = at.call("Finger%d" % f)
			var axis: Vector3 = (at.call("Finger%d1" % f) - a).cross(down).normalized()
			var bow: Array = [0.24 + hit * 0.26 - lift, 0.62 + hit * 0.10, 0.34]
			for k in 3:
				_turn(s, s.find_bone(n + "Finger%d%s" % [f, "" if k == 0 else str(k)]), axis, float(bow[k]) * on)
		# The thumb rests on the space bar.
		var th: Vector3 = (at.call("Finger01") - at.call("Finger0")).cross(down).normalized()
		_turn(s, s.find_bone(n + "Finger0"), th, 0.20 * on)
		_turn(s, s.find_bone(n + "Finger02"), th, 0.18 * on)


## Closer to the desk, or back from it.
func eyes_at() -> Vector3:
	return (_eyes[0].global_position + _eyes[1].global_position) * 0.5


func scoot(z: float) -> void:
	if _sat != Vector3.INF:
		position = _sat + global_basis.z.normalized() * z


## Sat here, facing this way, hands on that.
func sit_at(at: Vector3, yaw: float, left: Vector3, right: Vector3) -> void:
	transform = Transform3D(Basis(Vector3.UP, yaw), at)
	_sat = at
	_held = {&"Bip01 Spine": Vector3(0.05, 0, 0), &"Bip01 Spine1": Vector3(0.05, 0, 0), &"Bip01 Neck": Vector3(-0.05, 0, 0)}
	_yaw = yaw
	keys = [left, right]
	set_process(false)
	clip(&"sit", 0.0)
	_lean()
	for k in 2:
		var a: Arm = hands[k]
		a.out = (global_basis * Vector3(0.42 if k == 0 else -0.42, -0.85, -0.25)).normalized()
		a.along = (global_basis * Vector3(-0.12 if k == 0 else 0.12, -0.06, 1.0)).normalized()
		a.reach = 1.0
		a.target = keys[k]
		(fingers[k] as Fingers).on = 1.0


## Most of this clip leans right over. The start of it does not: there and back in that, for as long as it takes.
func _lean() -> void:
	_anim.speed_scale = 0.0
	_anim.seek(0.4 + (0.8 if steady else 1.7) * (1.0 - cos(_k * 0.55)), true)


const EYE_UP := Vector3(0, 0.08, 0) ## his eyes, over where the others have theirs sitting down. Any more and his lids come down

## Every frame: eyes, breath, fingers.
func live(delta: float) -> void:
	var at: Variant = gaze
	if _sat != Vector3.INF:
		_lean()
		if at is Vector3:
			gaze = at - EYE_UP
	_look(delta)
	gaze = at
	_k += delta
	_going = move_toward(_going, typing, delta * 3.5)
	for k in 2:
		var f: float = float(k) * 2.4
		var go := Vector3(sin(_k * 2.3 + f) * 0.016 + sin(_k * 1.1 + f) * 0.012, absf(sin(_k * 5.0 + f)) * 0.005, sin(_k * 1.9 + f * 2.0) * 0.012)
		(hands[k] as Arm).target = keys[k] + global_basis * go * _going
		(fingers[k] as Fingers).typing = _going


## On his back, that way up, with something held over his face.
func lie_at(at: Vector3, b: Basis, left: Vector3, right: Vector3) -> void:
	set_process(false)
	clip(&"idle", 0.0)
	transform = Transform3D(b, at)
	_sat = Vector3.INF
	for f: Fingers in fingers:
		f.on = 0.0
	keys = [left, right]
	typing = 0.0
	_head = Vector2(0, -0.34)
	_held = {&"Bip01 L Thigh": Vector3(-0.5, 0, 0), &"Bip01 L Calf": Vector3(0.9, 0, 0)}
	_pose()
	_face.eyes = Vector2.ZERO
	for k in 2:
		var a: Arm = hands[k]
		a.out = b * Vector3(0.9 if k == 0 else -0.9, -0.4, 0.0)
		a.along = b * Vector3(-0.35 if k == 0 else 0.35, 0.55, 0.65).normalized()
		a.reach = 1.0
		a.target = keys[k]


## Up, and over there.
func stand_at(at: Vector3, yaw: float) -> void:
	set_process(false)
	transform = Transform3D(Basis(Vector3.UP, yaw), at)
	_yaw = yaw
	typing = 0.0
	_held = {}
	_sat = Vector3.INF
	for f: Fingers in fingers:
		f.on = 0.0
	for a: Arm in hands:
		a.reach = 0.0
	clip(&"idle3", 0.0)
