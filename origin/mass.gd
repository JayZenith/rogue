extends Node3D
## What it is made of now. Hundreds of pieces of the city, and it has all of
## them at once: a ring behind it, a blade as long as a street, a hand, a roof.
## It is always one of these, so there is always one thing to look at, and while
## it is hitting you with them they are not in front of it.
##
## A shape is a list of places in a few moving frames. Every piece flies to its
## own place at its own pace, so one shape pours into the next.

const Gen = preload("res://origin/gen_body.gd")

const MOST: int = 380
const BLADE: float = 24.0 ## how long the blade is
const HAND: float = 3.7 ## half as wide as the hand
const ROOF := Vector2(20, 14) ## pieces; 1.55 m apart
const GIANT: float = 10.5

const LOOK: String = """shader_type spatial;
uniform vec3 tint = vec3(1.0, 0.07, 0.03);
varying vec3 lp; varying vec3 ln; varying vec3 wn; varying vec3 size; varying flat vec4 id;
float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void vertex() {
	id = INSTANCE_CUSTOM;
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	lp = VERTEX * size; ln = NORMAL;
	wn = normalize(mat3(MODEL_MATRIX) * (NORMAL / (size * size)));
}
void fragment() {
	vec2 w = vec2(abs(ln.x) > 0.5 ? lp.z : lp.x, abs(ln.y) > 0.5 ? lp.z : lp.y) / vec2(0.30, 0.42);
	vec2 f = fract(w); float r = h21(floor(w) + id.x * 91.0);
	float vis = 1.0 - smoothstep(0.3, 0.9, max(fwidth(w.x), fwidth(w.y)));
	float pane = step(0.14, f.x) * step(f.x, 0.86) * step(0.24, f.y) * step(f.y, 0.78);
	float on = step(0.80, r) * step(abs(ln.y), 0.5);
	vec3 e = 0.5 * size - abs(lp);
	float gap = min(min(e.x + step(0.5, abs(ln.x)) * 9.0, e.y + step(0.5, abs(ln.y)) * 9.0), e.z + step(0.5, abs(ln.z)) * 9.0);
	// It holds its own cold light, so that there is a lit side and a dark one.
	float day = clamp(0.30 + 0.45 * wn.y + 0.35 * wn.z, 0.0, 1.0);
	float edge = smoothstep(0.05 + fwidth(gap), 0.012, gap) / (1.0 + fwidth(gap) * 14.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = vec3(0.055, 0.057, 0.066) * (1.0 - 0.45 * pane * vis);
	ROUGHNESS = 0.26; SPECULAR = 0.6; METALLIC = 0.2;
	EMISSION = vec3(1.0, 0.80, 0.58) * mix(0.12, pane * on, vis) * 0.9
		+ tint * edge * (0.34 + id.y * 3.2) + tint * id.y * id.y * 0.34 + mix(vec3(0.115, 0.135, 0.18), tint * 0.16, 0.30) * day * (0.75 + 0.5 * id.x) * (1.0 - 0.6 * pane * vis) + mix(vec3(0.10, 0.13, 0.19), tint * 0.22, 0.35) * rim;
}"""

var on: bool = false
var form: StringName = &""
var many: int = 0
var heat: float = 0.0 ## how hot its edges are: about to land
var rate: float = 7.0 ## how hard they pull to their places
var frame := Transform3D.IDENTITY ## where the shape is
var _mm: MultiMesh
var _mi: MultiMeshInstance3D
var _mat: ShaderMaterial
var _t: float = 0.0
var _own := PackedFloat32Array()
var _p := PackedVector3Array()
var _q: Array[Quaternion] = []
var _s := PackedVector3Array()
var _v := PackedVector3Array()
var _gone := PackedFloat32Array() ## since when it has been falling, or -1
var _lp := PackedVector3Array() ## the place of each ...
var _lq: Array[Quaternion] = []
var _ls := PackedVector3Array()
var _in := PackedInt32Array() ## ... and in which frame
var _hot := PackedFloat32Array()
var _frames: Array[Transform3D] = []
var _bones: Dictionary = {} ## the giant, worked out once
var _late: float = 0.0


func _ready() -> void:
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	_mm.mesh = BoxMesh.new()
	_mm.instance_count = MOST
	_mm.visible_instance_count = 0
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = LOOK
	_mi = MultiMeshInstance3D.new()
	_mi.multimesh = _mm
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.custom_aabb = AABB(Vector3(-70, -5, -70), Vector3(140, 90, 140))
	_mi.visible = false
	add_child(_mi)
	_own.resize(MOST)
	_gone.resize(MOST)
	_hot.resize(MOST)
	_p.resize(MOST)
	_s.resize(MOST)
	_v.resize(MOST)
	_lp.resize(MOST)
	_ls.resize(MOST)
	_in.resize(MOST)
	_q.resize(MOST)
	_lq.resize(MOST)
	for i in MOST:
		_own[i] = fposmod(float(i) * 0.754878, 1.0)
		_q[i] = Quaternion.IDENTITY
		_lq[i] = Quaternion.IDENTITY
		_gone[i] = -1.0


func colour(c: Color) -> void:
	_mat.set_shader_parameter(&"tint", Vector3(c.r, c.g, c.b))


## Down out of the streets overhead, `n` of them, to where it is standing.
func gather(n: int, at: Vector3) -> void:
	var from: int = many if on else 0
	on = true
	visible = true
	_mi.visible = true
	many = mini(n, MOST)
	frame.origin = at
	_mm.visible_instance_count = many
	_in.fill(0)
	for i in many:
		if i < from and _gone[i] < 0.0:
			continue
		_gone[i] = -1.0
		var a: float = float(i) * 2.399963
		_p[i] = at + Vector3(sin(a) * (12.0 + 22.0 * _own[i]), 46.0 + 26.0 * _own[i], cos(a) * (12.0 + 22.0 * _own[i]))
		_q[i] = Quaternion.from_euler(Vector3(a, a * 1.7, a * 0.6))
		_s[i] = Vector3.ONE * 2.2
	form = &""
	_late = 1.6


## Whatever was holding them up has let go.
func let_go(all: bool = true, keep: float = 0.0) -> void:
	for i in many:
		if _gone[i] >= 0.0 or not all and _own[i] < keep:
			continue
		_gone[i] = 0.0
		var a: float = float(i) * 2.399963
		_v[i] = Vector3(sin(a) * 3.5, 1.0 + 4.0 * _own[i], cos(a) * 3.5)
	if all:
		get_tree().create_timer(4.2).timeout.connect(func() -> void:
			for i in many:
				if _gone[i] < 0.0:
					return # it has them again
			drop())


func drop() -> void:
	on = false
	many = 0
	form = &""
	_mi.visible = false


func piece(k: int) -> Vector3:
	return _p[k % maxi(many, 1)]


func _put(i: int, at: Vector3, size: Vector3, turn: Quaternion = Quaternion.IDENTITY, f: int = 0, hot: float = 0.0) -> void:
	_lp[i] = at
	_ls[i] = size
	_lq[i] = turn
	_in[i] = f
	_hot[i] = hot


func take(what: StringName, body: Gen = null) -> void:
	if not on or form == what:
		return
	form = what
	match what:
		&"ring": _as_ring()
		&"giant": _as_giant(body)
		&"blade": _as_blade()
		&"hand": _as_hand()
		&"ram": _as_ram()
		&"roof": _as_roof()
		&"guard": _as_guard()


## Behind it, standing up, turning: one wheel of them, and then wheels in wheels.
func _as_ring() -> void:
	var wheels: int = 1 if many < 120 else 3
	for i in many:
		var w: int = 0 if wheels == 1 else (0 if i * 100 < many * 24 else (1 if i * 100 < many * 58 else 2))
		var r: float = [2.9, 4.5, 6.5][w]
		var a: float = float(i) * 2.399963
		var out := Vector3(cos(a), sin(a), 0.0)
		var long: float = 0.9 + 1.5 * _own[i]
		_put(i, out * (r + 0.35 * long) + Vector3(0, 0, -0.5 * float(w)), Vector3(0.34 + 0.22 * _own[i], long, 0.34), Quaternion(Vector3.BACK, a - PI * 0.5), w, 0.0)


## Along +Y from the hilt. Broad at the shoulder, and it comes to a point.
func _as_blade() -> void:
	var across: int = 3 if many < 120 else (4 if many < 300 else 5)
	var rows: int = ceili(float(many) / float(across))
	for i in many:
		var row: int = i / across
		var f: float = float(row) / float(rows)
		var wide: float = lerpf(2.5, 1.5, f) * smoothstep(1.02, 0.86, f) + 0.12
		var x: float = (float(i % across) + 0.5) / float(across) * 2.0 - 1.0
		var step: float = BLADE / float(rows)
		var edge: float = float(i % across == 0)
		_put(i, Vector3(x * wide * 0.5, 1.4 + f * (BLADE - 1.4) + 0.3 * step * (_own[i] - 0.5), 0.0), Vector3(wide / float(across) * 1.02, step * 1.12, 0.95 - 0.55 * absf(x)), Quaternion(Vector3.UP, 0.12 * (_own[i] - 0.5)), 0, edge * 0.5)


## Palm down, fingers towards +Z, and the arm it hangs from going up and back.
func _as_hand() -> void:
	var fingers: Array = [[-2.7, 1.0, 2.6, -0.16], [-0.95, 1.6, 3.4, -0.05], [0.85, 1.6, 3.3, 0.05], [2.5, 1.1, 2.7, 0.17]]
	var arm: int = many * 34 / 100
	var palm: int = many * 34 / 100
	var side: int = maxi(3, ceili(sqrt(float(palm) / 2.0)))
	for i in many:
		if i < palm:
			var n: int = side * side
			var k: int = i % n
			var cell: float = 5.6 / float(side)
			_put(i, Vector3((float(k % side) + 0.5) * cell - 2.8, 0.55 + 0.75 * float(i / n), (float(k / side) + 0.5) * cell - 3.4), Vector3(cell * 0.96, 0.9, cell * 0.96), Quaternion.IDENTITY, 0, 0.4 if i < n else 0.0)
		elif i < palm + arm:
			var f: float = float(i - palm) / float(arm)
			var a: float = float(i) * 2.399963
			var r: float = lerpf(1.3, 2.3, f)
			_put(i, Vector3(sin(a) * r, 1.4 + 17.0 * f, -2.4 - 9.0 * f + cos(a) * r), Vector3(1.0, 1.9, 1.0), Quaternion(Vector3.RIGHT, -0.48))
		else:
			var j: int = i - palm - arm
			var each: int = maxi(1, (many - palm - arm) / 5)
			var w: int = mini(j / each, 4)
			var f: float = float(j - w * each) / float(each)
			if w < 4:
				var g: Array = fingers[w]
				var bent: float = f * f * 0.9 # tips down
				_put(i, Vector3(float(g[0]) * (1.0 + 0.18 * f) + 0.45 * (float(j % 2) - 0.5), 1.05 - bent, 2.1 + f * float(g[2])), Vector3(0.95, 0.85, maxf(0.8, 2.4 * float(g[2]) / float(each))), Quaternion(Vector3.UP, float(g[3])), 0, 0.7 * step_(0.7, f))
			else:
				_put(i, Vector3(-3.0 - 1.9 * f, 0.9 - 0.4 * f, -1.6 + 2.3 * f), Vector3(1.0, 0.9, 1.1), Quaternion(Vector3.UP, -0.7))


static func step_(a: float, x: float) -> float:
	return 1.0 if x >= a else 0.0


## Low, and as wide as the lane it comes down. Rolling.
func _as_ram() -> void:
	for i in many:
		var a: float = float(i) * 2.399963
		var r: float = 0.5 * sqrt(_own[i])
		_put(i, Vector3((float(i) + 0.5) / float(many) * 6.0 - 3.0, sin(a) * r, cos(a) * r), Vector3(0.62, 0.5, 0.5), Quaternion(Vector3.RIGHT, a), 0, 0.6)


## Half the floor, overhead.
func _as_roof() -> void:
	var nx: int = int(ROOF.x) if many > 300 else 17
	var nz: int = ceili(float(many) / float(nx))
	for i in many:
		var x: float = (float(i % nx) + 0.5) / float(nx) * 2.0 - 1.0
		var z: float = (float(i / nx) + 0.5) / float(nz) * 2.0 - 1.0
		_put(i, Vector3(x * 15.0, 1.2 + 1.6 * _own[i], z * 13.0), Vector3(30.0 / float(nx) * 0.94, 2.4 + 3.2 * _own[i], 26.0 / float(nz) * 0.94), Quaternion.IDENTITY, 0, 0.35)


## In front of it, where the shot is going.
func _as_guard() -> void:
	for i in many:
		var a: float = float(i) * 2.399963
		var r: float = 2.3 * sqrt((float(i) + 0.5) / float(many))
		var out := Vector3(cos(a), sin(a), 0.0)
		_put(i, out * r + Vector3(0, 0, 0.9 - 0.12 * r * r), Vector3(0.42, 0.42, 0.22) * (1.0 if many < 120 else 0.85), Quaternion(Vector3.BACK, a), 0, 0.25)


## Done early, so that nothing waits for it.
func ready_for(body: Gen) -> void:
	if _bones.is_empty():
		_measure(body)


## Itself, as high as a building, doing whatever it does.
func _as_giant(body: Gen) -> void:
	ready_for(body)
	var pts: Array = _bones["at"]
	for i in many:
		var r: Array = pts[i % pts.size()]
		var big: float = 0.085 + 0.035 * _own[i]
		_put(i, r[1], Vector3(big, big * (1.0 + 0.7 * _own[(i * 7) % MOST]), big), Quaternion.IDENTITY, r[0], 0.12 + 2.4 * float(r[2]))


## Points all over its surface, as many to a square foot everywhere, each with the bone it hangs from.
func _measure(body: Gen) -> void:
	var skin: Skin = body.mesh.skin
	var sk: Skeleton3D = body.skel
	var names: Array[int] = []
	var bind_of: Array[Transform3D] = []
	var rest: Array[Transform3D] = []
	for k in skin.get_bind_count():
		var b: int = skin.get_bind_bone(k)
		if b < 0:
			b = sk.find_bone(skin.get_bind_name(k))
		names.append(maxi(b, 0))
		bind_of.append(skin.get_bind_pose(k))
		rest.append(sk.get_bone_global_rest(maxi(b, 0)) * bind_of[k])
	var tri := PackedVector3Array() # as it stands
	var own := PackedVector3Array() # next to its bone
	var bone := PackedInt32Array()
	var sum := PackedFloat32Array()
	var hot := PackedByteArray()
	var total: float = 0.0
	for s in body.mesh.mesh.get_surface_count():
		var arr: Array = body.mesh.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bi: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var bw: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var per: int = bi.size() / v.size()
		for t in range(0, ix.size() - 2, 3):
			var a: int = ix[t]
			var best: int = 0
			for k in range(1, per):
				if bw[a * per + k] > bw[a * per + best]:
					best = k
			var b: int = bi[a * per + best]
			var p0: Vector3 = rest[b] * v[a]
			var p1: Vector3 = rest[b] * v[ix[t + 1]]
			var p2: Vector3 = rest[b] * v[ix[t + 2]]
			total += (p1 - p0).cross(p2 - p0).length() * (3.0 if s == 2 else 1.0)
			sum.append(total)
			tri.append((p0 + p1 + p2) / 3.0)
			own.append(bind_of[b] * ((v[a] + v[ix[t + 1]] + v[ix[t + 2]]) / 3.0))
			bone.append(b)
			hot.append(1 if s == 2 else 0)
	# Far more than it needs, and then only the ones that are not on top of each other.
	var all: Array = []
	var kept := PackedVector3Array()
	var apart: float = 0.125
	while all.size() < MOST and apart > 0.02:
		for n in 1100:
			var k: int = mini(sum.bsearch(fposmod(float(n) * 0.618034, 1.0) * total), bone.size() - 1)
			var clear: bool = true
			for q in kept:
				if q.distance_squared_to(tri[k]) < apart * apart:
					clear = false
					break
			if clear:
				kept.append(tri[k])
				all.append([bone[k], own[k], float(hot[k])])
				if all.size() >= MOST:
					break
		apart *= 0.86
	_bones = {"bone": names, "at": all}


func _giant_frames(body: Gen) -> void:
	var sk: Skeleton3D = body.skel
	var root: Transform3D = frame * Transform3D(Basis.from_scale(Vector3.ONE * GIANT), Vector3.ZERO) * (body.global_transform.affine_inverse() * sk.global_transform)
	var names: Array[int] = _bones["bone"]
	_frames.resize(names.size())
	for i in names.size():
		_frames[i] = root * sk.get_bone_global_pose(names[i])


func tick(delta: float, body: Gen) -> void:
	if not on:
		return
	_t += delta
	_late = maxf(0.0, _late - delta)
	if form == &"giant":
		_giant_frames(body)
	elif form == &"ring":
		_frames.resize(3)
		for w in 3:
			_frames[w] = frame * Transform3D(Basis(Vector3.BACK, _t * [0.5, -0.32, 0.2][w]), Vector3.ZERO)
	else:
		_frames.resize(1)
		_frames[0] = frame
	var turns: Array[Quaternion] = []
	for f in _frames:
		turns.append(f.basis.get_rotation_quaternion())
	var grow: float = GIANT if form == &"giant" else 1.0
	var cam: Camera3D = get_viewport().get_camera_3d()
	var eye: Vector3 = to_local(cam.global_position) if cam != null else Vector3.INF
	var pull: float = rate * (0.3 if _late > 0.0 else 1.0)
	for i in many:
		if _gone[i] >= 0.0:
			_fall(i, delta)
			continue
		var k: float = 1.0 - exp(-delta * pull * (0.65 + 0.8 * _own[i]))
		var j: int = _in[i]
		_p[i] = _p[i].lerp(_frames[j] * _lp[i], k)
		_q[i] = _q[i].slerp(turns[j] * _lq[i], k)
		_s[i] = _s[i].lerp(_ls[i] * grow, k)
		_mm.set_instance_transform(i, Transform3D(Basis(_q[i]).scaled_local(_s[i] * clampf(_p[i].distance_to(eye) * 0.5 - 1.3, 0.001, 1.0)), _p[i])) # not across the lens
		_mm.set_instance_custom_data(i, Color(_own[i], maxf(_hot[i] * (0.4 + heat), heat * 0.5), 0, 0))


func _fall(i: int, delta: float) -> void:
	_gone[i] += delta
	_v[i].y -= 26.0 * delta
	_p[i] += _v[i] * delta
	var low: float = minf(_s[i].x, _s[i].y) * 0.45
	if _p[i].y < low:
		_p[i].y = low
		_v[i] = _v[i] * Vector3(0.4, -0.18, 0.4)
	else:
		_q[i] = (_q[i] * Quaternion(Vector3(1, 0.4, 0.2).normalized(), delta * 3.0 * _own[i])).normalized()
	var left: float = maxf(0.001, 1.0 - smoothstep(2.4, 3.8, _gone[i]))
	_mm.set_instance_transform(i, Transform3D(Basis(_q[i]).scaled_local(_s[i] * left), _p[i]))
	_mm.set_instance_custom_data(i, Color(_own[i], 0, 0, 0))
