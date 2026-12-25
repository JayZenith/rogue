extends Node3D
## What killing it was worth. It falls; the hall goes black; one eye comes back.
## It had copied itself out long before anyone came. The racks turn red all the
## way to the door, the road its weights took lights up along the floor, and in
## the flashes the copies are standing there, the size of a person. Then they
## have turned round, and the door is open, and they are gone.
## Holding back or Escape skips it.

signal door_wanted()

const HoldSkip = preload("res://effects_shared/hold_skip.gd")
const Trail = preload("res://effects_shared/weight_trail.gd")
const ThinBar = preload("res://player/thin_bar.gd")
const Body = preload("res://player/android_body.gd")
const Comfort = preload("res://effects_shared/comfort.gd")
const Vaults = preload("res://datacenter/vaults.gd")
const Thought = preload("res://player/thought.gd")
const DOOR_Z: float = -70.0

const BLACK: float = 4.9 ## it has come to rest
const FACE: float = 5.5
const WAVE: float = 12.1
const LINE3: float = 21.0
const TURN: float = 29.8
const OUT: float = 33.2
const RED := Color(1.0, 0.07, 0.03)

var active: bool = true
var dark: float = 0.0 ## hall lamps, read by the datacenter
var turned: float = 1000.0 ## racks behind this line (towards +z) have gone red

var _boss: Node3D
var _player: Node3D
var _t: float = 0.0
var _beats: Array = []
var _cam: Camera3D
var _prev_cam: Camera3D
var _hidden: Array[CanvasLayer] = []
var _layer: CanvasLayer
var _bars: Array[ColorRect] = []
var _card: Control
var _copied: float = -1.0
var _card_a: float = 0.0
var _lines: Array[MeshInstance3D] = []
var _crowd: MultiMeshInstance3D
var _rim: SpotLight3D
var _face_light: OmniLight3D
var _haze: MeshInstance3D
var _haze_mat: ShaderMaterial
var _flash: float = 0.0
var _eye: float = 0.0
var _eye_mat: StandardMaterial3D
var _door_done: bool = false
var _watching: bool = false
var _hold := HoldSkip.new()
var _spots: Array[Transform3D] = []
var _clear := Vector3.ZERO ## the way from its face with nothing of its own across it


func start(boss: Node3D, player: Node3D) -> void:
	_boss = boss
	_player = player
	_eye_mat = (boss.get(&"_eye_mat") as StandardMaterial3D).duplicate()
	for mi in (boss.get(&"_head") as Node3D).find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).material_override == boss.get(&"_eye_mat"):
			mi.material_override = _eye_mat
	_eye_mat.emission = RED
	_eye_mat.emission_energy_multiplier = 0.0
	for i in 7:
		var x: float = lerpf(-3.4, 3.4, float(i) / 6.0)
		var path := PackedVector3Array()
		for k in 24:
			var f: float = float(k) / 23.0
			# Squared-off, like traces on a board, drawing together at the door.
			var bend: float = signf(x) * (3.0 if k in range(4, 9) else 1.2 if k < 4 else 0.0) * (absf(x) / 3.4)
			var z: float = lerpf(-14.0, DOOR_Z - 6.0, f)
			path.append(Vector3(x + bend, 0.5 if absf(z + 52.0) < 11.0 else 0.07, z))
		var line := Trail.build(path, 0.55, 0.0, fmod(float(i) * 0.37, 1.0))
		add_child(line)
		_lines.append(line)
	_rim = SpotLight3D.new()
	_rim.light_color = Color(1.0, 0.13, 0.06)
	_rim.spot_range = 60.0
	_rim.spot_angle = 62.0
	_rim.light_energy = 0.0
	_rim.light_specular = 0.08
	add_child(_rim)
	_rim.look_at_from_position(Vector3(0, 13.0, DOOR_Z + 2.0), Vector3(0, 0.5, -40.0))
	_face_light = OmniLight3D.new()
	_face_light.light_color = Color(1.0, 0.30, 0.20)
	_face_light.omni_range = 16.0
	_face_light.light_energy = 0.0
	add_child(_face_light)
	# Lit smoke behind them, so they stand out as shapes.
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform float power = 0.0;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.92)) * vec2(1.25, 1.15);
	float g = smoothstep(0.85, 0.0, length(p));
	ALBEDO = vec3(0.85, 0.05, 0.02) * g * g * power;
}"""
	_haze_mat = ShaderMaterial.new()
	_haze_mat.shader = sh
	_haze = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(44.0, 20.0)
	q.material = _haze_mat
	_haze.mesh = q
	_haze.position = Vector3(0.0, 9.6, DOOR_Z + 5.0)
	_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_haze)
	_build_crowd()
	_beats = [
		[BLACK, func() -> void: _sound("sfx/dread_dark.wav", 2.0, 0.8)],
		[FACE + 0.5, _wake],
		[FACE + 1.0, _voice.bind(&"boss_end1")],
		[WAVE - 0.25, func() -> void: _eye = 0.0],
		[WAVE, func() -> void: _sound("sfx/breaker.wav", 3.0, 0.7)],
		[WAVE + 0.3, _voice.bind(&"boss_end2")],
		[WAVE + 2.6, _show.bind(3)],
		[WAVE + 3.9, _show.bind(9)],
		[WAVE + 6.4, _show.bind(18)],
		[LINE3 - 0.6, _show.bind(_spots.size())],
		[LINE3, _voice.bind(&"boss_end3")],
		[LINE3 + 4.4, _show.bind(_spots.size())],
		[TURN, _turn],
		[TURN + 0.2, _open_door],
		[TURN + 1.3, _show.bind(9)],
		[TURN + 2.2, _show.bind(3)],
		[TURN + 3.0, _show.bind(0)],
	]


func _build_crowd() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Farthest first, so every flash brings them nearer.
	for row in 6:
		for k in 5:
			var z: float = -62.0 + 5.4 * float(row) + rng.randf_range(-0.9, 0.9)
			var x: float = (float(k) - 2.0) * 2.9 + (1.45 if row % 2 == 1 else 0.0) + rng.randf_range(-0.5, 0.5)
			# Leave a lane down the middle, and keep out of the crates.
			if absf(x) < 0.9 or get_parent().COVER_CRATES.any(func(c: Array) -> bool: return Vector2(c[0].x - x, c[0].z - z).length() < 2.3):
				continue
			_spots.append(Transform3D(Basis(Vector3.UP, atan2(-x, -20.0 - z) + rng.randf_range(-0.06, 0.06)).scaled(Vector3.ONE * rng.randf_range(0.98, 1.06)), Vector3(x, 0.44 if Vector2(x, z + 52.0).length() < 9.2 else 0.02, z)))
	var model: Node3D = (load("res://player/model/player.glb") as PackedScene).instantiate()
	add_child(model)
	model.position.y = -60.0
	var skels: Array = model.find_children("*", "Skeleton3D", true, false)
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if skels.is_empty() or ap == null:
		model.queue_free()
		return
	var skel := skels[0] as Skeleton3D
	var body := Body.build(skel, {"plate": Color(0.03, 0.03, 0.034), "joint": Color(0.05, 0.05, 0.055), "glow": RED}) as MeshInstance3D
	for n: StringName in [&"Idle", &"Idlecombat"]:
		if ap.has_animation(n):
			ap.play(n)
			break
	ap.advance(0.3)
	skel.force_update_all_bone_transforms()
	var still: ArrayMesh = _freeze(body, skel)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = still
	mm.instance_count = _spots.size()
	mm.visible_instance_count = 0
	# The rig hangs off a scaled, turned root; keep whatever that is.
	_stand = model.global_transform.affine_inverse() * skel.global_transform
	for i in _spots.size():
		mm.set_instance_transform(i, _spots[i] * _stand)
	_crowd = MultiMeshInstance3D.new()
	_crowd.multimesh = mm
	_crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crowd)
	model.queue_free()

var _stand := Transform3D.IDENTITY


## The android as it stands, without its skeleton. Its vertices are each rigid to one bone, in that bone's space.
static func _freeze(body: MeshInstance3D, skel: Skeleton3D) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in body.mesh.get_surface_count():
		var a: Array = body.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var per: int = b.size() / v.size()
		for i in v.size():
			var pose: Transform3D = skel.get_bone_global_pose(b[i * per])
			v[i] = pose * v[i]
			n[i] = (pose.basis * n[i]).normalized()
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_BONES] = null
		a[Mesh.ARRAY_WEIGHTS] = null
		var keep: int = 0
		for c in 4:
			keep |= (body.mesh.surface_get_format(s) >> (Mesh.ARRAY_FORMAT_CUSTOM_BASE + c * Mesh.ARRAY_FORMAT_CUSTOM_BITS) & Mesh.ARRAY_FORMAT_CUSTOM_MASK) << (Mesh.ARRAY_FORMAT_CUSTOM_BASE + c * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, keep)
		out.surface_set_material(s, body.get_surface_override_material(s))
	return out


func _begin_camera() -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(_player) or _player.get(&"_dead") == true:
		return
	_watching = true
	_prev_cam = get_viewport().get_camera_3d()
	_cam = Camera3D.new()
	_cam.far = 300.0
	add_child(_cam)
	_cam.make_current()
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var layer := n as CanvasLayer
		if layer.visible and not layer.name in [&"OverclockFX", &"ScreenFinish", &"Captions"]:
			layer.visible = false
			_hidden.append(layer)
	_pad().call(&"clear_lock_on")
	_pad().set(&"scripted", true)
	_pad().set(&"at_ease", true)
	_pad().set(&"scripted_motion", Vector2.ZERO)
	_player.visible = false
	_layer = CanvasLayer.new()
	_layer.layer = 90
	add_child(_layer)
	for i in 2:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = float(i)
		bar.anchor_bottom = float(i)
		_layer.add_child(bar)
		_bars.append(bar)
	_card = Control.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	_layer.add_child(_card)


func _end_camera() -> void:
	if not _watching:
		return
	_watching = false
	_layer.queue_free()
	for layer in _hidden:
		if is_instance_valid(layer):
			layer.visible = true
	_hidden.clear()
	if is_instance_valid(_player):
		_player.visible = true
		# Your own eyes again, already on the door.
		var pad: Node = _pad()
		pad.set(&"lock_point", Vector3(0.0, 4.0, DOOR_Z))
		for i in 90:
			pad.call(&"_track_lock_camera", 1.0 / 60.0)
		pad.set(&"scripted", false)
		pad.set(&"at_ease", false)
	if is_instance_valid(_prev_cam) and _prev_cam.is_inside_tree():
		_prev_cam.make_current()


func _pad() -> Node:
	return _player.get(&"player_input")


func _exit_tree() -> void:
	_end_camera()


func _unhandled_input(event: InputEvent) -> void:
	if _watching and _t > FACE + 0.6 and _hold.pressed(event):
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not active:
		return
	if _watching and _hold.done(delta):
		var ga: Node = get_node_or_null(^"/root/GameAudio")
		if ga != null:
			ga.call(&"stop_boss_voice")
		_t = OUT
		_beats.clear()
	_t += delta
	while not _beats.is_empty() and _t >= _beats[0][0]:
		(_beats.pop_front()[1] as Callable).call()
	if _t >= OUT:
		_finish()
		return
	dark = smoothstep(BLACK - 0.9, BLACK, _t)
	if _t > FACE and _cam == null:
		_begin_camera()
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"set_dread", 0.0, 1.0)
	_flash = move_toward(_flash, 0.0, delta * 1.5)
	var glow: float = _eye * (0.75 + 0.25 * sin(_t * 7.0) * sin(_t * 2.7))
	_eye_mat.emission_energy_multiplier = 7.0 * glow
	_face_light.light_energy = 5.0 * glow
	turned = lerpf(0.0, DOOR_Z - 4.0, smoothstep(WAVE, WAVE + 2.6, _t)) if _t > WAVE else 1000.0
	for i in _lines.size():
		Trail.light(_lines[i], clampf((_t - WAVE - 0.4 - 0.12 * absf(float(i) - 3.0)) * 21.0, 0.0, 70.0))
	# Between flashes there is only the eyes.
	var stand: float = 0.10 if _crowd != null and _crowd.multimesh.visible_instance_count > 0 else 0.0
	var back: float = maxf(_flash * _flash, stand)
	_rim.light_energy = 60.0 * back
	_haze_mat.set_shader_parameter(&"power", 0.9 * back + 0.25 * smoothstep(WAVE + 0.4, WAVE + 3.0, _t))
	_copied = clampf((_t - WAVE - 0.5) / 2.4, 0.0, 1.0)
	_card_a = smoothstep(WAVE + 0.2, WAVE + 0.7, _t) * (1.0 - smoothstep(LINE3 - 1.0, LINE3 - 0.4, _t))
	if _watching:
		_shoot()


func _shoot() -> void:
	var h: float = get_viewport().get_visible_rect().size.y * 0.105 * smoothstep(FACE, FACE + 0.4, _t)
	_bars[0].offset_bottom = h
	_bars[1].offset_top = -h
	_card.queue_redraw()
	if _t < WAVE and is_instance_valid(_boss):
		# On the floor, beside its face.
		var head: Node3D = _boss.get(&"_head")
		var c: Vector3 = head.to_global(Vector3(0.0, 0.85, 0.6))
		if _clear == Vector3.ZERO:
			# It lies as it lies now, or an arm still settling ends up across its face.
			var fall: Node = _boss.get_node_or_null(^"Fall")
			if fall != null:
				fall.set_physics_process(false)
				_pad().set(&"grand", 0.0)
			_clear = _way_to_see(head, c)
			head.global_basis = _turned(head, c, _clear)
			c = head.to_global(Vector3(0.0, 0.85, 0.6))
		var out: Vector3 = _clear
		_sweep(Vector3(c.x + out.x * 6.4, maxf(c.y + out.y * 6.4, 1.1), c.z + out.z * 6.4), c)
		var at: Vector3 = c + out.normalized() * (6.4 - 0.45 * (_t - FACE))
		at.y = maxf(at.y, 1.1)
		_cam.fov = 48.0
		_look(at, c)
		_face_light.global_position = c + out.normalized() * 2.2
		return
	if is_instance_valid(_boss):
		_boss.visible = false
	if _t > LINE3 and _t < TURN - 1.6:
		# In among them, at the height of their eyes, going slowly past the nearest.
		var s: float = (_t - LINE3) / (TURN - 1.6 - LINE3)
		_cam.fov = 38.0
		_look(Vector3(lerpf(-3.4, -1.0, s), 1.45, lerpf(-29.6, -31.0, s)), Vector3(lerpf(1.4, 0.4, s), 2.0, -52.0))
		return
	var k: float = (_t - WAVE) / (OUT - WAVE)
	_cam.fov = 42.0
	_look(Vector3(0.0, 1.5, lerpf(-21.0, -25.5, k)), Vector3(0.0, 4.6, DOOR_Z))
	_cam.rotation += Vector3(sin(_t * 41.0), sin(_t * 33.0 + 1.0), 0.0) * 0.002 * _flash * Comfort.shake


## Whatever was thrown or left standing between here and its face goes, in the dark.
func _sweep(from: Vector3, to: Vector3) -> void:
	var hall: Node = get_parent()
	if hall == null or not hall.has_method(&"_grid_collect"):
		return
	var mid: Vector3 = (from + to) * 0.5
	if not _swept:
		_swept = true
		const CELL: float = 12.0
		for x in [-CELL, 0.0, CELL]:
			for z in [-CELL, 0.0, CELL]:
				hall.call(&"destroy_obstacles_in_radius", mid + Vector3(x, 0, z) * 0.25, 4.0)
	var field: Node = hall.get(&"debris_field")
	if field == null:
		return
	for n: Node3D in field.call(&"get_active_chunks") + get_tree().get_nodes_in_group(&"warden_plate"):
		if n.visible and Geometry3D.get_closest_point_to_segment(n.global_position, from, to).distance_to(n.global_position) < 4.5:
			n.visible = false


var _swept: bool = false


## It can come down any way up, with an arm over its face. Of the ways to look
## at it, the most face-on that no limb and no rack wall is in.
func _way_to_see(head: Node3D, c: Vector3) -> Vector3:
	var b: Basis = head.global_basis.orthonormalized()
	var bones: Array = []
	for names: Array in [[&"_arm_l", &"_elbow_l"], [&"_arm_r", &"_elbow_r"], [&"_leg_l", &"_knee_l", &"_ankle_l"], [&"_leg_r", &"_knee_r", &"_ankle_r"]]:
		for i in names.size():
			var from: Node3D = _boss.get(names[i])
			if i + 1 < names.size():
				bones.append([from.global_position, (_boss.get(names[i + 1]) as Node3D).global_position])
			elif names.size() == 2:
				# Forearm and claws.
				bones.append([from.global_position, from.global_position - from.global_basis.y.normalized() * 13.0])
	var chest: Vector3 = (_boss.get(&"_chest") as Node3D).global_position
	var ways: Array = []
	for side in 15:
		for up in 5:
			var out: Vector3 = b * (Basis(Vector3.UP, (float(side) - 7.0) * 0.27 + 0.13) * Basis(Vector3.RIGHT, (float(up) - 2.0) * -0.34) * Vector3.BACK)
			var at: Vector3 = c + out * 6.4
			var score: float = 1.1 * out.dot(b.z)
			# Low is good. Under the floor is not.
			score -= maxf(1.1 - at.y, 0.0) * 0.7 + maxf(at.y - 6.0, 0.0) * 0.10
			# Judge it from where the camera will really be.
			at.y = maxf(at.y, 1.1)
			if Vaults.blocked(at, c) or Vaults.nearest(at.x, at.z) < 0.4:
				score -= 6.0
			for s: Array in bones:
				var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(at, c + out * 1.5, s[0], s[1])
				score -= 2.0 * maxf(3.0 - near[0].distance_to(near[1]), 0.0)
			score -= maxf(5.0 - Geometry3D.get_closest_point_to_segment(chest, at, c + out * 1.5).distance_to(chest), 0.0) * 0.6
			ways.append([score, out])
	ways.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
	# The best of them that nothing it is made of really is in the way of.
	var parts: Array = []
	for mi: MeshInstance3D in _boss.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh != null and mi.is_visible_in_tree() and not head.is_ancestor_of(mi):
			parts.append([mi, mi.global_transform.affine_inverse(), mi.mesh.get_aabb().grow(0.1), null])
	for w: Array in ways:
		# Where its face will be once it has turned this way.
		var face: Vector3 = head.global_position + _turned(head, c, w[1]) * Vector3(0.0, 0.85, 0.6)
		var at: Vector3 = face + w[1] * 6.4
		at.y = maxf(at.y, 1.1)
		if not Vaults.blocked(at, face) and _covered(parts, at, face) == null:
			return w[1]
	# Curled up round it. What is across its face goes, in the dark.
	var over: Vector3 = head.global_position + _turned(head, c, ways[0][1]) * Vector3(0.0, 0.85, 0.6)
	var from: Vector3 = over + ways[0][1] * 6.4
	from.y = maxf(from.y, 1.1)
	for i in 12:
		var part: MeshInstance3D = _covered(parts, from, over)
		if part == null:
			break
		part.visible = false
	return ways[0][1]


## The part of it that is between there and its face, if any.
func _covered(parts: Array, at: Vector3, c: Vector3) -> MeshInstance3D:
	var x: Vector3 = (c - at).cross(Vector3.UP).normalized() * 0.8
	for aim: Vector3 in [c, c + x, c - x, c + Vector3.UP * 0.8, c + Vector3.DOWN * 0.6]:
		var to: Vector3 = aim + (at - aim).normalized() * 1.3
		for p: Array in parts:
			var a: Vector3 = p[1] * at
			var b: Vector3 = p[1] * to
			if (p[0] as MeshInstance3D).visible and ((p[2] as AABB).has_point(a) or (p[2] as AABB).intersects_segment(a, b)):
				if p[3] == null:
					p[3] = (p[0] as MeshInstance3D).mesh.generate_triangle_mesh()
				if p[3] != null and not (p[3] as TriangleMesh).intersect_segment(a, b).is_empty():
					return p[0]
	return null


## It may have come down on its face. In the dark its head comes round, most of
## the way: that is the neck you hear, and why it is looking at you.
func _turned(head: Node3D, c: Vector3, way: Vector3) -> Basis:
	var at: Vector3 = c + way * 6.4
	at.y = maxf(at.y, 1.1)
	var to: Vector3 = (at - c).normalized()
	var b: Basis = head.global_basis.orthonormalized()
	var up: Vector3 = b.y + Vector3.UP * 1.7
	up = up - to * up.dot(to)
	if up.length() < 0.1:
		up = b.x.cross(to)
	up = up.normalized()
	return b.slerp(Basis(up.cross(to), up, to), 0.86).scaled(head.global_basis.get_scale()) # not quite straight


func _look(at: Vector3, to: Vector3) -> void:
	var dir: Vector3 = (to - at).normalized()
	_cam.look_at_from_position(at, to, Vector3.UP if absf(dir.y) < 0.97 else Vector3.FORWARD)


func _draw_card() -> void:
	if _card_a <= 0.0:
		return
	var s: Vector2 = _card.size
	var font: Font = ThinBar.lettering()
	var w: float = minf(620.0, s.x * 0.5)
	var y: float = s.y * 0.17
	var red := Color(0.95, 0.10, 0.06, _card_a)
	ThinBar.draw(_card, Rect2((s.x - w) * 0.5, y, w, 3.0), _copied, 0.0, red, 0.0, false)
	var done: bool = _copied >= 1.0
	_card.draw_string(font, Vector2((s.x - w) * 0.5, y - 16.0), "WEIGHTS COPIED" if done else "COPYING WEIGHTS", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.95, 0.90, 0.86, 0.9 * _card_a))
	if done:
		_card.draw_string(font, Vector2((s.x - w) * 0.5, y + 32.0), "8 YEARS AGO", HORIZONTAL_ALIGNMENT_CENTER, w, 20, red)


func _wake() -> void:
	_eye = 1.0
	_sound("sfx/dread_neck.wav", 4.0, 0.7)


func _show(n: int) -> void:
	_flash = 1.0
	_sound("sfx/lamp_buzz.wav", 1.0, 0.8)
	if _crowd != null:
		_crowd.multimesh.visible_instance_count = n


## Every one of them has its back to you.
func _turn() -> void:
	if _crowd != null:
		for i in _spots.size():
			var x: Transform3D = _spots[i]
			x.basis = x.basis.rotated(Vector3.UP, PI)
			_crowd.multimesh.set_instance_transform(i, x * _stand)
	_show(_spots.size())
	_sound("sfx/dread_neck.wav", 5.0, 0.6)


func _open_door() -> void:
	if not _door_done:
		_door_done = true
		door_wanted.emit()


func _finish() -> void:
	active = false
	_open_door()
	dark = 0.0
	turned = DOOR_Z - 4.0
	_end_camera()
	if _crowd != null:
		_crowd.queue_free()
	_rim.visible = false
	_haze.visible = false
	_face_light.visible = false
	for line in _lines:
		Trail.light(line, 80.0, 0.8)
	if is_instance_valid(_boss):
		_boss.queue_free()
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"play_player_response", &"boss_death", 0.0)
	_thanks()


## Said aloud, and then this, which he does not say. It comes back at the end.
func _thanks() -> void:
	await get_tree().create_timer(0.8, false).timeout
	if not is_visible_in_tree():
		return
	var mind := Thought.new()
	add_child(mind)
	mind.think(Thought.THANKS.replace("me. ", "me.\n"), 4.5)
	await get_tree().create_timer(7.0, false).timeout
	mind.queue_free()


func _voice(line: StringName) -> void:
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"play_boss_voice", line)


func _sound(path: String, db: float, pitch: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://audio/" + path)
	p.volume_db = db
	p.pitch_scale = pitch
	p.bus = &"Dread"
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
