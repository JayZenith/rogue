extends RefCounted
## One android, made cheap enough to be a crowd. The rig's clips are sampled
## once into a small texture of bone poses, and the vertex shader does the rest,
## so a few hundred of them cost two draw calls. `near` is the real body, `far`
## the same body with a tenth of the triangles.

const Body = preload("res://player/android_body.gd")
const Kit = preload("res://effects_shared/android_kit.gd")
const FPS: float = 20.0
## Our name for it: [clip in the rig, seconds of it].
const CLIPS: Dictionary = {
	&"idle": [&"Idle", 3.0], &"ready": [&"Idlecombatrest", 2.0], &"walk": [&"walking_nogun", 0.0], &"run": [&"running_nogun", 0.0],
	&"air": [&"jump_3_midair", 0.0], &"crouch": [&"jump_5_hardlanding", 0.12], &"hurt": [&"flinch_heavy", 0.0]}

const VERTEX: String = """
uniform float reach = 0.0; // far off, the eyes are drawn larger so they never go out
uniform sampler2D bones : filter_nearest, repeat_disable;
varying float glow;
void fetch(int b, float f, out vec4 a0, out vec4 a1, out vec4 a2) {
	int r = int(f); float k = fract(f);
	a0 = mix(texelFetch(bones, ivec2(b, r), 0), texelFetch(bones, ivec2(b, r + 1), 0), k);
	a1 = mix(texelFetch(bones, ivec2(b + 1, r), 0), texelFetch(bones, ivec2(b + 1, r + 1), 0), k);
	a2 = mix(texelFetch(bones, ivec2(b + 2, r), 0), texelFetch(bones, ivec2(b + 2, r + 1), 0), k);
}
void vertex() {
	vc = COLOR; uvv = UV; op = VERTEX; glow = INSTANCE_CUSTOM.w;
	int b = int(UV2.x + 0.5) * 3;
	vec4 a0; vec4 a1; vec4 a2;
	fetch(b, INSTANCE_CUSTOM.x, a0, a1, a2);
	if (INSTANCE_CUSTOM.z > 0.01) {
		vec4 b0; vec4 b1; vec4 b2;
		fetch(b, INSTANCE_CUSTOM.y, b0, b1, b2);
		a0 = mix(a0, b0, INSTANCE_CUSTOM.z); a1 = mix(a1, b1, INSTANCE_CUSTOM.z); a2 = mix(a2, b2, INSTANCE_CUSTOM.z);
	}
	vec4 v = vec4(VERTEX, 1.0);
	VERTEX = vec3(dot(a0, v), dot(a1, v), dot(a2, v));
	NORMAL = normalize(vec3(dot(a0.xyz, NORMAL), dot(a1.xyz, NORMAL), dot(a2.xyz, NORMAL)));
	// Never a body across the lens.
	if (distance((MODEL_MATRIX * vec4(0.0, 1.1, 0.0, 1.0)).xyz, CAMERA_POSITION_WORLD) < 1.5) { VERTEX = vec3(0.0); }
	else if (COLOR.a < 0.5) { VERTEX += NORMAL * reach * length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz); }
}
"""
## Glow under nothing: burning away, from no particular place, with a hot edge.
const BURN: String = """void fragment() {
	float burning = 0.0;
	if (glow < 0.0) {
		vec3 bq = floor(op * 60.0);
		float bh = fract(sin(dot(bq, vec3(12.99, 78.23, 37.7))) * 43758.5) * 0.40 + 0.60 * (0.5 + 0.5 * sin(op.x * 31.0 + op.y * 23.0 + 3.0 * sin(op.z * 27.0)));
		if (bh < -glow * 1.05) discard;
		burning = smoothstep(0.16, 0.0, bh + glow * 1.05);
	}"""
const FAR: String = """
shader_type spatial;
uniform vec3 seam_color : source_color = vec3(1.0, 0.07, 0.03);
varying vec3 op;
varying vec4 vc;
varying vec2 uvv;
%s
void fragment() {
	ALBEDO = mix(vec3(0.016), vec3(0.035, 0.034, 0.037), step(0.5, vc.r));
	ROUGHNESS = 0.42;
	METALLIC = 0.45;
	float eye = 1.0 - vc.a;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = vec3(3.2, 0.62, 0.14) * burning + (seam_color * (smoothstep(0.72, 0.9, vc.g) * 2.4 + eye * 14.0) + vec3(0.5, 0.05, 0.03) * rim * 0.12) * max(glow, 0.0) + vec3(1.0, 0.75, 0.6) * max(glow - 2.0, 0.0) * (0.10 + rim * 0.8);
}
"""

static var near_mesh: ArrayMesh
static var far_mesh: ArrayMesh
static var clips: Dictionary = {} ## name -> Vector2(first row, seconds)


static func bake() -> void:
	if near_mesh != null:
		return
	var model: Node3D = (load("res://player/model/player.glb") as PackedScene).instantiate()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(model)
	var skel := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var body := Body.build(skel, {"plate": Color(0.03, 0.03, 0.034), "joint": Color(0.05, 0.05, 0.055), "glow": Color(1.0, 0.07, 0.03)}) as MeshInstance3D
	var rest: Array[Transform3D] = []
	for b in skel.get_bone_count():
		rest.append(skel.get_bone_global_pose(b))

	# Which bones carry any of the body at all.
	var slot: Dictionary = {}
	for s in 3:
		var a: Array = body.mesh.surface_get_arrays(s)
		var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var per: int = bo.size() / (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for i in range(0, bo.size(), per):
			if not slot.has(bo[i]):
				slot[bo[i]] = slot.size()

	var rows: Array[PackedFloat32Array] = []
	var root: int = skel.find_bone("root")
	var stand: Transform3D = model.global_transform.affine_inverse() * skel.global_transform
	for n: StringName in CLIPS:
		var an: Animation = ap.get_animation(CLIPS[n][0])
		var secs: float = CLIPS[n][1] if CLIPS[n][1] > 0.0 else an.length
		var count: int = maxi(int(secs * FPS), 2)
		clips[n] = Vector2(rows.size(), float(count) / FPS)
		ap.play(CLIPS[n][0])
		var held: Vector3 = Vector3.INF
		for f in count + 1:
			ap.seek(fmod(float(f) / float(count) * secs, an.length), true)
			# On the spot: whoever moves them does the travelling.
			if root >= 0:
				if held == Vector3.INF:
					held = skel.get_bone_pose_position(root)
				var at: Vector3 = skel.get_bone_pose_position(root)
				skel.set_bone_pose_position(root, Vector3(held.x, at.y, held.z))
			var row := PackedFloat32Array()
			row.resize(slot.size() * 12)
			for b: int in slot:
				var x: Transform3D = stand * skel.get_bone_global_pose(b)
				var o: int = int(slot[b]) * 12
				for r in 3:
					row[o + r * 4] = x.basis.x[r]
					row[o + r * 4 + 1] = x.basis.y[r]
					row[o + r * 4 + 2] = x.basis.z[r]
					row[o + r * 4 + 3] = x.origin[r]
			rows.append(row)
	var data := PackedFloat32Array()
	for r in rows:
		data.append_array(r)
	var tex := ImageTexture.create_from_image(Image.create_from_data(slot.size() * 3, rows.size(), false, Image.FORMAT_RGBAF, data.to_byte_array()))

	near_mesh = _merge(body, slot, rest, [0, 0, 0])
	far_mesh = _merge(body, slot, rest, [3, 4, 1])
	var fine := ShaderMaterial.new()
	fine.shader = Shader.new()
	fine.shader.code = Kit.SHADER.replace("void vertex() { vc = COLOR; uvv = UV; op = baked ? CUSTOM0.xyz : VERTEX; }", VERTEX) \
		.replace("EMISSION = seam_color * seam_energy * glow", "float seam = glow_band * 1.0; float eye = 1.0 - vc.a;\n\tEMISSION = vec3(3.2, 0.62, 0.14) * burning + (seam_color * (seam_energy * seam + eye * 11.0)) * max(glow, 0.0) + vec3(1.0, 0.75, 0.6) * max(glow - 2.0, 0.0) * (0.10 + rim * 0.8)") \
		.replace("float glow = smoothstep(0.72, 0.9, vc.g);", "float glow_band = smoothstep(0.72, 0.9, vc.g);") \
		.replace("void fragment() {", BURN)
	fine.set_shader_parameter(&"plate_color", Color(0.03, 0.03, 0.034))
	fine.set_shader_parameter(&"suit_color", Color(0.012, 0.012, 0.014))
	fine.set_shader_parameter(&"seam_color", Color(1.0, 0.07, 0.03))
	fine.set_shader_parameter(&"rim_color", Color(1.0, 0.16, 0.08))
	fine.set_shader_parameter(&"rim_energy", 0.12)
	fine.set_shader_parameter(&"seam_energy", 2.6)
	fine.set_shader_parameter(&"plate_rough", 0.36)
	fine.set_shader_parameter(&"plate_metal", 0.5)
	fine.set_shader_parameter(&"clearcoat_amount", 0.35)
	var coarse := ShaderMaterial.new()
	coarse.shader = Shader.new()
	coarse.shader.code = (FAR % VERTEX).replace("void fragment() {", BURN)
	for m: ShaderMaterial in [fine, coarse]:
		m.set_shader_parameter(&"bones", tex)
	coarse.set_shader_parameter(&"reach", 0.0014)
	near_mesh.surface_set_material(0, fine)
	far_mesh.surface_set_material(0, coarse)
	model.queue_free()


## All three surfaces in one, each at its own level of detail. Vertices stay in
## the space of the one bone that carries them.
static func _merge(body: MeshInstance3D, slot: Dictionary, rest: Array[Transform3D], lods: Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for s in 3:
		var a: Array = body.mesh.surface_get_arrays(s)
		var sv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var sn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var sc: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var su: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var per: int = bo.size() / sv.size()
		var use: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		if lods[s] > 0:
			# Simplified as it stands, or the parts would be cut to nothing.
			var posed: Array = []
			posed.resize(Mesh.ARRAY_MAX)
			var pv := PackedVector3Array()
			var pn := PackedVector3Array()
			for i in sv.size():
				var x: Transform3D = rest[bo[i * per]]
				pv.append(x * sv[i])
				pn.append((x.basis * sn[i]).normalized())
			posed[Mesh.ARRAY_VERTEX] = pv
			posed[Mesh.ARRAY_NORMAL] = pn
			posed[Mesh.ARRAY_INDEX] = use
			var im := ImporterMesh.new()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, posed)
			im.generate_lods(60.0, 60.0, [])
			var k: int = mini(lods[s], im.get_surface_lod_count(0)) - 1
			if k >= 0:
				use = im.get_surface_lod_indices(0, k)
		var moved: Dictionary = {}
		for i in use:
			if not moved.has(i):
				moved[i] = v.size()
				v.append(sv[i])
				n.append(sn[i])
				var col: Color = sc[i] if i < sc.size() else Color(0, 0, 1)
				c.append(Color(col.r, col.g, col.b, 0.0 if s == 2 else 1.0))
				u.append(su[i] if i < su.size() else Vector2.ZERO)
				u2.append(Vector2(slot[bo[i * per]], 0.0))
			idx.append(moved[i])
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_COLOR] = c
	out[Mesh.ARRAY_TEX_UV] = u
	out[Mesh.ARRAY_TEX_UV2] = u2
	out[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return mesh
