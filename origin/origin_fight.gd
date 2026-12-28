extends Node3D
## The last fight. It learns you: which way you go, how you shoot, how far off
## you like to stand. Beaten, it gets up again knowing it. The people above can
## read what it is thinking, and tell you, and it works; and then it turns out
## that it has known that the whole time. So nobody reads it and nobody plans:
## twenty thousand people, each shooting where they like. It falls apart.
## It could have won. It would rather be believed to have lost.
##
## (Real: a Go program nobody could beat had only ever played itself. A second
## program found the hole, people learned it off that, and then people could win.)

const Bite = preload("res://effects_shared/bite.gd")
const Clutch = preload("res://effects_shared/clutch.gd")
const Difficulty = preload("res://player/difficulty.gd")
const Gen = preload("res://origin/gen_body.gd")
const Rival = preload("res://origin/rival.gd")
const Comfort = preload("res://effects_shared/comfort.gd")
const Cue = preload("res://level/cue.gd")
const Tower = preload("res://origin/tower.gd")
const Human = preload("res://city/city_human.gd")
const Mass = preload("res://origin/mass.gd")
const ViewQuality = preload("res://effects_shared/view_quality.gd")
const Kit = preload("res://city/city_combat_fx.gd")
const Drive = preload("res://level/drive.gd")
const Beds = preload("res://under/beds.gd")
const Ward = preload("res://effects_shared/ward.gd")

enum P { OFF, FIGHT, DOWN, LAST, ASK, TOGETHER, SMALL, END }

const LIFE: Array[int] = [66, 90, 105]
## How much of the city it has in its hands, each time it gets up.
const PIECES: Array[int] = [96, 240, 380]
const HANG: float = 6.2 ## how high the hand waits, held up between you and it
const FIRST: int = 207 ## the version it is when you walk in
## Seconds to the next one, each time it gets up. It was a day this morning.
const EVERY: Array[float] = [11.0, 5.0, 2.0]
const GOLD := Color(1.0, 0.56, 0.17)
const RED := Color(1.0, 0.10, 0.04)
const COLD := Color(0.80, 0.90, 1.0)
const HUES: Array[Color] = [Color(0.80, 0.90, 1.0), Color(1.0, 0.55, 0.42), Color(1.0, 0.12, 0.05)]
## Its way back: [which look, what it was, its number]. The two you have met come back as what they were, and by name.
const BACK: Array = [[4, "THE SWARM", "206"], [5, "THE WARDEN", "205"], [3, "", "90"], [2, "", "17"], [1, "", "2"]]
## What the distance is made of, each time. Cold while it is only the two of you.
const MOODS: Array[Color] = [Color(0.105, 0.135, 0.190), Color(0.108, 0.054, 0.042), Color(0.105, 0.024, 0.021)]
const TOGETHER_MOOD := Color(0.112, 0.073, 0.041)
enum S { ONE, SWARM, WARDEN }
const FLOCK: int = 260 ## of them, round the bright one
## What a landing sends out: a low wall of light. As high as you have to jump.
const WAVE: String = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint = vec3(1.0);
uniform float gone = 0.0;
varying float up;
void vertex() { up = VERTEX.y + 0.5; }
void fragment() {
	float base = smoothstep(0.16, 0.0, up) * 1.5;
	float veil = (1.0 - up) * (1.0 - up) * 0.55;
	float lip = smoothstep(0.86, 0.97, up) * 0.5;
	// The floor's own dust, pushed out ahead of the blow. No colour in it.
	ALBEDO = vec3(0.46, 0.47, 0.50);
	ALPHA = clamp((base * 0.45 + veil + lip * 0.7) * 0.85, 0.0, 0.8) * (1.0 - gone) * smoothstep(1.0, 4.0, -VERTEX.z);
}"""
## White inside, its colour at the edge, thin at the back. Not across the lens on the way past.
const BOLT: String = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform vec3 tint = vec3(1.0);
varying float along;
void vertex() { along = 0.5 - VERTEX.z / 0.9; VERTEX.xy *= mix(0.35, 1.25, along); }
void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = (tint * (0.35 + 1.9 * face) + vec3(1.1) * face * face * face * along) * (0.25 + 0.75 * along) * smoothstep(1.2, 4.5, -VERTEX.z);
}"""
const FIGURES: int = 72
var THREADS: int = 72 if ViewQuality.high else 24

var enc: Node3D ## origin_encounter
var world: Node3D
var player: Node3D
var talk: Node
var film: Node3D
var boss: Rival
var mass: Mass
var phase: int = P.OFF
var round_: int = 0
var _ver: int = FIRST ## which one of it this is, by now
var _ver_t: float = 0.0
var _drive: Drive
var _beds: Beds ## all of them, down in the tunnels

# What it knows.
var _went := Vector2.ZERO ## seconds going left, right, while being shot at
var _taps: int = 0
var _charged: int = 0
var _far: float = 0.0
var _far_n: float = 0.0
var _bias: float = 0.0 ## -1 you go left, 1 right
var _knows_charge: bool = false

var _t: float = 0.0
var _beats: Array = []
var _body: Gen
var _bodies: Array[Gen] = []
var _me: Gen ## you, sat down
var _vel := Vector3.ZERO
var _orbit: float = 1.0
var _orbit_t: float = 0.0
var _height: float = 0.0
var _step_t: float = 0.0
var _step_v := Vector3.ZERO
var _step_wait: float = 0.0
var _wait: float = 2.5
var _move: StringName = &""
var _mt: float = 0.0
var _m_to := Vector3.ZERO
var _m_from := Vector3.ZERO
var _near: float = 99.0
var _m_hit: bool = false
var _last_move: StringName = &""
var _bolts: Array = [] ## [node, velocity, life, whose]
var _rings: Array = [] ## [node, radius, hit, reach]
var _bullets: Array = []
var _towers: Array[Tower] = []
var _strip: MeshInstance3D
var _strip_mat: ShaderMaterial
var _lamps: Array = [] ## the link: [node, light, wait, lost, how far down, core, strand]
var _threads: MultiMeshInstance3D ## from their hands to it
var _heat := PackedFloat32Array()
var _pool: MeshInstance3D ## the floor it is standing on, lit
var _haze: MeshInstance3D ## something for it to be a shape against
var _haze_mat: ShaderMaterial
var _hop := Vector3.ZERO
var _hopping: bool = false
var _hop_t: float = 1.6
var _learn_t: float = 0.0 ## how long this one has lasted
var _me0 := Vector3.ZERO ## where you were when it made up its mind ...
var _right0 := Vector3.ZERO ## ... and which way was right
var _open: float = 0.0 ## it guessed wrong, and it is open
# The one thing to understand in all of this. Half the floor goes gold: that is
# what they can read in it. It is right, and it is right, and then it is not.
var _call_t: float = 0.0 ## until the next one
var _call_n: int = 0 ## how many this round
var _call_side: float = 1.0 ## which half is gold, 1 your right
var _call_fell: bool = false
var _floor: MeshInstance3D
var _floor_mat: ShaderMaterial
var _step_side: float = 1.0 ## it always goes the same way
var _figures: MultiMeshInstance3D
var _held: MultiMeshInstance3D
var _spots: Array[Vector3] = []
var _shown: int = 0
var _back: int = 0
var _shape: int = S.ONE
var _flock_at := Vector3.ZERO ## the middle of them, a little behind the bright one
var _flock_t: float = 0.0
var _off := PackedFloat32Array() ## when each of them was shot out of it, or -1
var _off_at: Array[Vector3] = []
var _post := Vector3.ZERO ## where the Warden is standing
var _beam_way: float = 1.0 ## which way the blade is going round
var _apart: float = 1.0 ## how far back everybody is standing
var only: StringName = &"" ## for the test that films one of them
# Hand to hand.
var _pass: int = 0 ## how many it still has in it
var _pass_n: int = 0 ## out of how many
var _beat: float = 1.0 ## how long it waits before this one
var _passes: int = 0 ## how many times it has done this to you
var _leg: int = 0 ## 0 low and still, 1 going through you, 2 turning round
var _way := Vector3.FORWARD
var _went_side: float = 0.0 ## which way you got out of the last one
var _arc: MeshInstance3D
var _arc_mat: ShaderMaterial
var _answered: float = 0.0 ## until it can meet another of yours
var _stepped: bool = false
var _palm: MeshInstance3D ## the light in its hand
var _palm_mat: ShaderMaterial
var _knelt: float = 0.0
var _guard: float = 0.0 ## its pieces are in front of it
var ward: Ward ## and this is when it has had enough of the small ones
var _bare: float = 0.0 ## the storm has just been thrown at you, and has not closed round the bright one again
var _next: StringName = &"" ## what it does next, whatever it was going to do
var _yaw: float = 0.0 ## the blade: which way it falls ...
var _lay: float = 0.0 ## ... and how far down it is, 0 up, 1 on the floor
var _cut_n: int = 0 ## blows left in this one
var _swept: float = 0.0
var _hand_mark: MeshInstance3D
var _hand_mat: ShaderMaterial
var _lane := Vector3.FORWARD
var _roof := Vector3.ZERO
var _chain: int = 0 ## how many more times it comes straight back
var _spear: float = 0.0 ## 0 a storm standing up, 1 the same storm on its side, coming at you
var _spear_from := Vector3.ZERO
var _spear_way := Vector3.FORWARD
var _spear_run: float = 0.0 ## how far its point has gone
var _spear_len: float = 0.0
var _joined: float = 0.0 ## since they last fired when you did
var _scrape: float = 0.0 ## since the storm last touched you
var _hud: CanvasLayer
var _note: Label
var _hint: Label
var _hint_fade: Tween
var _title: Label
var _under: Label
var _dark: ColorRect
var _bar: ColorRect
var _hold: float = 0.0
var _found: OmniLight3D ## everyone's light, on it
var _music: AudioStreamPlayer
var _dying: bool = false
var _linking: bool = false
var _chip: float = 0.0
var _sfx: Dictionary = {}
var _shook: int = -1000
var _flinched: int = -1000
var _asking: Array[Tween] = []
static var _asked: bool = false ## they have seen the whole of it once
static var _bolt_look: Shader
static var _wave: CylinderMesh
static var _wave_look: Shader


func setup(p_enc: Node3D) -> void:
	add_to_group(&"aimed_at")
	enc = p_enc
	world = enc.get(&"world")
	player = enc.get(&"player")
	talk = enc.get(&"talk")
	film = enc.get(&"film")
	boss = Rival.new()
	boss.name = "CityBoss"
	add_child(boss)
	for i in 2:
		var b := Gen.new()
		add_child(b)
		var look: Dictionary = (enc.get(&"LAST") as Dictionary).duplicate()
		look["glow"] = HUES[i + 1]
		look["eye"] = 7.0
		look["seam_energy"] = 1.6 + float(i)
		if i == 1:
			look["plate"] = Color(0.42, 0.012, 0.012)
			look["joint"] = Color(0.75, 0.75, 0.75)
		b.build(look)
		b.visible = false
		_bodies.append(b)
	mass = Mass.new()
	add_child(mass)
	var mine: Dictionary = (enc.get(&"LOOKS") as Array)[2]
	mass.ready_for(_bodies[0])
	_me = Gen.new()
	add_child(_me)
	_me.build(mine)
	_me.give_voice()
	_me.visible = false
	for i in 18:
		var t := Tower.new()
		add_child(t)
		t.struck.connect(_on_tower)
		_towers.append(t)
	_found = OmniLight3D.new()
	_found.light_color = Color(1.0, 0.72, 0.42)
	_found.omni_range = 7.0
	_found.light_energy = 0.0
	_found.light_specular = 0.0 # no lamp on the floor where there is no lamp
	add_child(_found)
	_build_strip()
	_build_arc()
	_build_floor()
	_build_figures()
	_build_threads()
	_build_screen()
	_music = AudioStreamPlayer.new()
	_music.bus = &"Music"
	add_child(_music)
	get_tree().node_added.connect(_on_node)


# ---------------------------------------------------------------- building
func _build_strip() -> void:
	_strip = MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(1, 1)
	_strip.mesh = q
	_strip_mat = ShaderMaterial.new()
	_strip_mat.shader = Shader.new()
	_strip_mat.shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform float f = 0.0;
uniform vec3 tint = vec3(0.0);
uniform vec2 wide_long = vec2(1.9, 12.0);
void fragment() {
	// The shadow of what is about to come along it, and it draws in.
	float a = abs(UV.x - 0.5) * 2.0;
	float d = 1.0 - UV.y;
	ALBEDO = vec3(0.0);
	ALPHA = (0.25 + 0.65 * f) * smoothstep(1.0, mix(0.2, 0.6, f), a) * smoothstep(0.0, 0.08, d) * smoothstep(1.0, 0.88, d);
}"""
	_strip.material_override = _strip_mat
	_strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_strip.visible = false
	add_child(_strip)


## The edge of its hand, where it has just been. And the light it keeps in it.
func _build_arc() -> void:
	_arc = MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const MANY_: int = 28
	for i in MANY_:
		for q: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			var u: float = float(i + int(q[0])) / float(MANY_)
			var a: float = lerpf(-2.0, 1.5, u)
			var rad: float = lerpf(1.15, 2.35, float(q[1]))
			st.set_uv(Vector2(u, float(q[1])))
			st.add_vertex(Vector3(sin(a) * rad, 0.25 * sin(a * 0.8), cos(a) * rad))
	_arc.mesh = st.commit()
	_arc_mat = ShaderMaterial.new()
	_arc_mat.shader = Shader.new()
	_arc_mat.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint = vec3(1.0);
uniform float f = 0.0; // how far round it has come; past 1 it goes out from the back
void fragment() {
	float head = smoothstep(f, f - 0.03, UV.x);
	float tail = smoothstep(f - 0.85, f - 0.05, UV.x);
	float edge = pow(UV.y, 7.0) * 3.4 + pow(UV.y, 2.0) * 0.55;
	ALBEDO = (tint * edge + vec3(1.0) * pow(UV.y, 16.0) * 1.6) * head * tail * tail * smoothstep(0.0, 0.10, UV.x) * smoothstep(1.0, 0.93, UV.y) * smoothstep(0.8, 2.5, -VERTEX.z);
}"""
	_arc.material_override = _arc_mat
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc.visible = false
	add_child(_arc)
	_palm = MeshInstance3D.new()
	var b := SphereMesh.new()
	b.radius = 0.5
	b.height = 1.0
	b.radial_segments = 16
	b.rings = 8
	_palm.mesh = b
	_palm_mat = ShaderMaterial.new()
	_palm_mat.shader = Shader.new()
	_palm_mat.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform vec3 tint = vec3(1.0);
void fragment() { float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0); ALBEDO = tint * pow(f, 2.5) * 1.6 + vec3(1.0) * pow(f, 9.0) * 3.0; }"""
	_palm.material_override = _palm_mat
	_palm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_palm.visible = false
	add_child(_palm)


## People, as light: whoever stood up, standing here.
func _build_floor() -> void:
	_floor = MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(30, 60)
	_floor.mesh = q
	_floor_mat = ShaderMaterial.new()
	_floor_mat.shader = Shader.new()
	_floor_mat.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint = vec3(1.0);
uniform float on = 0.0;
void fragment() {
	// Its edge is the line you cross. Everything on it runs away from that line.
	float x = UV.x * 30.0; float z = (UV.y - 0.5) * 60.0;
	float line = exp(-x * 5.0) * 2.6;
	float run = pow(0.5 + 0.5 * sin((x + abs(fract(z / 6.0) - 0.5) * 5.0) * 2.1 - TIME * 11.0), 6.0);
	float far = smoothstep(30.0, 9.0, x) * smoothstep(30.0, 14.0, abs(z));
	ALBEDO = tint * (line + 0.13 + 0.38 * run) * far * on;
}"""
	_floor.material_override = _floor_mat
	_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_floor.visible = false
	add_child(_floor)


func _build_figures() -> void:
	var parts := SurfaceTool.new()
	parts.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h: Node3D = Human.new()
	add_child(h)
	h.call(&"build", 1, PackedVector2Array([Vector2.ZERO, Vector2(0, 1)]), 1.0, 0)
	h.call(&"_stand")
	h.set_process(false)
	for a: AnimationPlayer in h.find_children("*", "AnimationPlayer", true, false):
		var clip: StringName = a.current_animation
		if clip != &"":
			a.stop()
			a.play(clip, 0.0)
		a.advance(0.4)
	for n in h.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.skin != null and mi.visible:
			_stiffen(mi, h, parts)
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, parts.commit_to_arrays())
	im.generate_lods(60.0, 60.0, [])
	var m := im.get_mesh()
	h.queue_free()
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type spatial;
render_mode blend_add, depth_draw_always, unshaded, shadows_disabled;
varying float up; varying float id;
void vertex() { up = VERTEX.y; id = INSTANCE_CUSTOM.x; float k = INSTANCE_CUSTOM.y; VERTEX.x += sin(TIME * 0.9 + id * 40.0) * 0.012 * up; if (k < 0.01) { VERTEX = vec3(0.0, -9.0, 0.0); } id = k; }
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	float lamp = exp(-abs(up - 1.02) * 2.6);
	ALBEDO = vec3(1.0, 0.56, 0.17) * (rim * 0.85 + 0.07 + lamp * 0.28) * id * smoothstep(-0.1, 0.5, up) * smoothstep(2.5, 6.0, -VERTEX.z);
}"""
	_figures = _many(m, mat)
	var ball := SphereMesh.new()
	ball.radius = 0.055
	ball.height = 0.11
	ball.radial_segments = 10
	ball.rings = 6
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(4.0, 2.4, 0.9)
	bm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	bm.distance_fade_min_distance = 2.5
	bm.distance_fade_max_distance = 6.0
	_held = _many(ball, bm)
	for i in FIGURES:
		# Behind you first, then all the way round.
		var row: int = 0 if i < 5 else 1 + (i - 5) / 16
		var k: int = i if i < 5 else (i - 5) % 16
		var n: int = 5 if i < 5 else 16
		var spread: float = 1.0 if i < 5 else lerpf(2.2, TAU, minf(1.0, float(row - 1) / 2.0))
		var a: float = (float(k) + 0.5 * float(row % 2)) / float(n) * spread - spread * 0.5 + 0.03 * sin(float(i) * 5.0)
		var r: float = 15.0 + 2.6 * float(row) + 0.5 * sin(float(i) * 9.0)
		_spots.append(Vector3(sin(a) * r, 0.0, cos(a) * r))
	_place_figures(0)


## The mesh as it stands this moment, without its bones.
static func _stiffen(mi: MeshInstance3D, root: Node3D, into: SurfaceTool) -> void:
	var sk := mi.get_node(mi.skeleton) as Skeleton3D
	var up: Transform3D = root.global_transform.affine_inverse() * sk.global_transform
	var bones: Array[Transform3D] = []
	for i in mi.skin.get_bind_count():
		var b: int = mi.skin.get_bind_bone(i)
		if b < 0:
			b = sk.find_bone(mi.skin.get_bind_name(i))
		bones.append(up * sk.get_bone_global_pose(maxi(b, 0)) * mi.skin.get_bind_pose(i))
	for s in mi.mesh.get_surface_count():
		var arr: Array = mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var bi: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var bw: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per: int = bi.size() / v.size()
		for i in v.size():
			var p := Vector3.ZERO
			var q := Vector3.ZERO
			for k in per:
				var w: float = bw[i * per + k]
				if w > 0.0:
					var x: Transform3D = bones[bi[i * per + k]]
					p += (x * v[i]) * w
					q += (x.basis * nn[i]) * w
			v[i] = p
			nn[i] = q.normalized()
		var out: Array = []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = v
		out[Mesh.ARRAY_NORMAL] = nn
		out[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
		into.append_from(m, 0, Transform3D.IDENTITY)


func _many(m: Mesh, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = m
	mm.instance_count = FIGURES
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 8, 80))
	mi.visible = false
	add_child(mi)
	return mi


## How many are standing here. The new ones come up out of nothing.
func _place_figures(n: int) -> void:
	var from: int = _shown
	_shown = n
	_figures.visible = n > 0
	_held.visible = n > 0
	for i in FIGURES:
		_figure(i, 1.0 if i < mini(from, n) else 0.0)
	if n > from:
		create_tween().tween_method(func(f: float) -> void:
			for i in range(from, n):
				_figure(i, clampf(f * 2.0 - float(i - from) / float(n - from), 0.0, 1.0)), 0.0, 1.0, 1.6)


func _figure(i: int, k: float) -> void:
	var at: Vector3 = _spots[i] * _apart
	var size: float = 0.90 + 0.12 * fposmod(float(i) * 0.618, 1.0)
	if i % 7 == 3:
		size *= 0.72 # someone's child
	var face := Basis(Vector3.UP, atan2(-at.x, -at.z)).scaled(Vector3.ONE * size)
	_figures.multimesh.set_instance_transform(i, Transform3D(face, at))
	_figures.multimesh.set_instance_custom_data(i, Color(float(i) / float(FIGURES), k, 0, 0))
	_held.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(k, 0.001)), at + face * Vector3(0.0, 1.02, 0.28)))


## Everybody's light, on it. One line each, and the lines all end in the same place,
## so there is only ever one place to look.
func _build_threads() -> void:
	_heat.resize(THREADS)
	var b := BoxMesh.new()
	b.size = Vector3.ONE
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
varying float k;
varying float along;
void vertex() { k = INSTANCE_CUSTOM.x; along = VERTEX.z + 0.5; }
void fragment() { ALBEDO = vec3(1.0, 0.60, 0.22) * k * mix(0.35, 1.0, along) * smoothstep(2.5, 5.0, -VERTEX.z); }"""
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = b
	mm.instance_count = THREADS
	_threads = MultiMeshInstance3D.new()
	_threads.multimesh = mm
	_threads.material_override = m
	_threads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_threads.custom_aabb = AABB(Vector3(-40, -2, -40), Vector3(80, 12, 80))
	_threads.visible = false
	add_child(_threads)
	_pool = MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(11, 11)
	_pool.mesh = q
	var pm := ShaderMaterial.new()
	pm.shader = Shader.new()
	pm.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform vec3 tint = vec3(0.4);
void fragment() { float d = length(UV - 0.5) * 2.0; ALBEDO = tint * pow(max(1.0 - d, 0.0), 1.6); }"""
	_pool.material_override = pm
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pool.visible = false
	add_child(_pool)
	_haze = MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(17, 10)
	_haze.mesh = hq
	_haze_mat = ShaderMaterial.new()
	_haze_mat.shader = Shader.new()
	_haze_mat.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
uniform vec3 tint = vec3(0.1);
void fragment() { float d = length((UV - 0.5) * vec2(2.0, 2.0)); ALBEDO = tint * pow(max(1.0 - d, 0.0), 1.7); }"""
	_haze.material_override = _haze_mat
	_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_haze.visible = false
	add_child(_haze)


## Whatever the sky is doing, it stands in its own light, in front of a little mist.
func _show_it() -> void:
	var on: bool = phase in [P.FIGHT, P.LAST, P.TOGETHER, P.SMALL] and _body != null and not film.get(&"on")
	_haze.visible = on
	_pool.visible = on
	if not on:
		return
	var at: Vector3 = _body.position
	_pool.position = Vector3(at.x, 0.03, at.z)
	var tint: Vector3 = Vector3(0.10, 0.13, 0.19)
	if phase == P.TOGETHER:
		tint = Vector3(0.26, 0.16, 0.07)
	elif phase == P.SMALL:
		tint = Vector3(0.17, 0.12, 0.075)
	elif round_ == 1:
		tint = Vector3(0.095, 0.062, 0.058)
	elif round_ == 2:
		tint = Vector3(0.12, 0.15, 0.22) # it is red now, so what is behind it is not
	((_pool.material_override) as ShaderMaterial).set_shader_parameter(&"tint", tint * 2.4)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye: Vector3 = to_local(cam.global_position)
	var off: Vector3 = (at - eye) * Vector3(1, 0, 1)
	if off.length() < 0.5:
		return
	# Close to, it would only be glare.
	_haze_mat.set_shader_parameter(&"tint", tint * lerpf(0.25, 1.0, smoothstep(3.0, 11.0, off.length())))
	_haze.position = at + off.normalized() * 3.5 + Vector3.UP * (1.6 + _height * 0.6)
	_haze.rotation.y = atan2(-off.x, -off.z)


## The last of them does not fight. It stands there and lets you. Nobody remarks on it until it is over.
func _lets_you() -> bool:
	return phase == P.TOGETHER and _back >= BACK.size()


## It steps to where it thinks you will not be looking. With all of them on the line, it is usually wrong.
func _foresee(delta: float) -> void:
	_learn_t += delta
	_hop_t -= delta
	if _lets_you():
		_hopping = false
		if boss.state == 2 and _learn_t > 16.0:
			_one_back() # you would not do it. It lies down by itself.
		return
	if _shape == S.WARDEN:
		return
	if boss.state != 2:
		_hopping = false
		_hop_t = 0.5
		return
	var quick: float = lerpf(0.75, 0.4, float(_back) / float(BACK.size()))
	if _hop_t <= quick and not _hopping:
		var me: Vector3 = _here()
		var out: Vector3 = (_body.position - me) * Vector3(1, 0, 1)
		var turn: float = randf_range(0.35, 0.65) * (1.0 if randf() < 0.5 else -1.0)
		_hop = _keep_out(me + out.normalized().rotated(Vector3.UP, turn) * clampf(out.length(), 8.0, 12.0))
		_hop.y = 0.0
		_hopping = true
		_sound_at_most("link_open", -16.0, 1.7, 200)
	if _hop_t <= 0.0:
		_hopping = false
		_hop_t = lerpf(2.1, 1.1, float(_back) / float(BACK.size()))
		_step_t = 0.16
		_step_v = (_hop - _body.position) / 0.16
		_sound_at_most("whoosh", -9.0, 1.6, 120)


func _keep_threads(delta: float) -> void:
	_threads.visible = phase == P.TOGETHER and _shown > 0
	if not _threads.visible:
		return
	# Every one of them ends in him. None of them ever touches it.
	var me: Vector3 = _here() + Vector3.UP * 1.15
	for i in THREADS:
		_heat[i] = move_toward(_heat[i], 0.0, delta * 3.2)
		var j: int = (i * maxi(_shown / THREADS, 1)) if _shown > THREADS else i
		if j >= _shown:
			_threads.multimesh.set_instance_custom_data(i, Color(0, 0, 0, 0))
			continue
		var from: Vector3 = _spots[j] * _apart + Vector3.UP * 1.02
		var to: Vector3 = me + (from - me).normalized() * 0.35
		var mid: Vector3 = (from + to) * 0.5
		var wide: float = 0.030 + 0.034 * _heat[i]
		_threads.multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(from - to, Vector3.UP).scaled_local(Vector3(wide, wide, from.distance_to(to))), mid))
		_threads.multimesh.set_instance_custom_data(i, Color(0.50 + 1.4 * _heat[i], 0, 0, 0))


## You pull the trigger, and some of them light up: it was them you got it from. Never the same ones.
func _with_you() -> void:
	var n: int = clampi(2 + _shown / 12, 2, 7)
	for k in n:
		_heat[randi() % mini(THREADS, maxi(_shown, 1))] = 1.0


## One of yours, and it did not see it coming.
func _landed(worth: int) -> void:
	if boss.state != 2 or _dying:
		return
	boss.health -= worth
	if mass.on and _back == 0:
		mass.let_go(false, float(boss.health) / float(boss.max_health))
	_flash(_body)
	if _shape == S.WARDEN:
		(enc.get(&"_warden") as Node).set(&"_hit_flash", 0.7)
	if boss.health <= 0:
		if _shape == S.SWARM:
			_clash()
		else:
			_one_back()


const LANCE: int = 330
var _lance: MultiMeshInstance3D
var _clash_t: float = -1.0
var _mid := Vector3.ZERO ## where the two of them meet
var _him := Vector3.ZERO

## It comes once more, all of it. And this time so do they.
func _clash() -> void:
	boss.state = 0
	boss.health = 0
	_clear_air()
	_move = &"clash"
	_clash_t = 0.0
	mass.visible = false # what is left of the big one, on the floor
	if _hand_mark != null:
		_hand_mark.visible = false
	var me: Vector3 = _here() * Vector3(1, 0, 1)
	var way: Vector3 = (me - _body.position) * Vector3(1, 0, 1)
	way = way.normalized() if way.length() > 1.0 else Vector3.BACK
	if me.length() > 12.0:
		me = me.limit_length(12.0)
	_him = me
	player.global_position = to_global(me + Vector3.UP * 0.05)
	player.set(&"velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	_spear_way = way
	_spear_from = me - way * 21.0
	_spear_run = 0.0
	_mid = me - way * 8.5 + Vector3.UP * 1.7
	if _lance == null:
		_build_lance()
	_lance.visible = true
	film.call(&"begin", player)
	film.set(&"can_skip", false)
	_hud.visible = true
	var side: Vector3 = way.cross(Vector3.UP)
	film.call(&"cut", me + side * 8.0 + way * 5.0 + Vector3.UP * 0.8, me - way * 6.0 + Vector3.UP * 2.6, 58.0, 2.4, me + side * 8.4 + way * 1.0 + Vector3.UP * 0.8, me - way * 7.5 + Vector3.UP * 2.0)
	_face_it(to_global(_mid), 0.35)
	_heat.fill(1.0)
	world.call(&"felt", 1.6)
	_sound("warden_inhale", 4.0, 0.9)
	_sound("swarm_turn", 3.0, 0.6)
	_sound_on("link_tune", 0.0, 0.8, &"SFX")


func _build_lance() -> void:
	var b := BoxMesh.new()
	b.size = Vector3(0.05, 0.05, 1.5)
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
varying flat float k; varying flat float its; varying float along;
void vertex() { k = INSTANCE_CUSTOM.x; its = INSTANCE_CUSTOM.y; along = VERTEX.z / 1.5 + 0.5; }
void fragment() { ALBEDO = (mix(vec3(1.0, 0.56, 0.17), vec3(1.0, 0.07, 0.03), its) * mix(0.75, 2.2, its) + vec3(0.5, 0.36, 0.2) * pow(1.0 - along, 6.0) * (1.0 - its)) * k * mix(1.0, 0.15, along) * smoothstep(1.5, 4.0, -VERTEX.z); }"""
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = b
	mm.instance_count = LANCE
	_lance = MultiMeshInstance3D.new()
	_lance.multimesh = mm
	_lance.material_override = m
	_lance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lance.custom_aabb = AABB(Vector3(-70, -5, -70), Vector3(140, 80, 140))
	add_child(_lance)


## He turns to it, gun up, wherever he was looking.
func _face_it(goal: Vector3, secs: float) -> void:
	var pad: Node = player.get(&"player_input")
	pad.set(&"at_ease", false)
	pad.set(&"lock_point", goal)
	pad.set(&"scripted", true)
	var o: Transform3D = player.get(&"orientation")
	var to: Vector3 = (goal - player.global_position) * Vector3(1, 0, 1)
	var want := Basis.looking_at(-to.normalized(), Vector3.UP).get_rotation_quaternion()
	var from: Quaternion = o.basis.get_rotation_quaternion()
	create_tween().tween_method(func(k: float) -> void:
		var x: Transform3D = player.get(&"orientation")
		x.basis = Basis(from.slerp(want, k))
		player.set(&"orientation", x), 0.0, 1.0, secs).set_trans(Tween.TRANS_SINE)


const GO: float = 1.15 ## he fires
const MEET_: float = 1.45 ## point to point
const GIVES: float = 2.25 ## and it goes

## Two of them, turning against each other, and neither moves. Then one of them does.
func _clashing(delta: float) -> void:
	var was: float = _clash_t
	_clash_t += delta
	var t: float = _clash_t
	var push: float = smoothstep(GIVES, GIVES + 0.85, t)
	push *= push
	var grind: float = smoothstep(MEET_, MEET_ + 0.1, t) * (1.0 - push)
	# The red one: how far its point has got.
	var gap: float = 12.5 - 0.5 * sin(t * 31.0) * grind * 0.5
	_spear_run = lerpf(0.0, gap, pow(clampf((t - GO + 0.12) / (MEET_ - GO + 0.12), 0.0, 1.0), 2.0))
	_body.position = _spear_from + _spear_way * (_spear_run - 14.0 + 3.0 * push) + Vector3.UP * 1.7
	if was < GO and t >= GO:
		(player.get(&"fire_cooldown") as Timer).stop()
		player.call(&"_fire_shot", true, 1.0)
		_sound("whoosh", 6.0, 0.5)
		_sound("swarm_spear", 4.0, 0.7)
		world.call(&"felt", 2.0)
	if was < MEET_ and t >= MEET_:
		_sound("swarm_slam", 6.0, 0.8)
		_sound("laser_hit", 4.0, 0.5)
		_shake(0.6)
		Kit.spawn_pulse(self, to_global(_mid), Color(1.0, 0.75, 0.4), 3.4, 0.35)
	if grind > 0.3 and int(t * 24.0) != int(was * 24.0):
		enc.call(&"_spark", _mid + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.8, Color(1.0, 0.7, 0.35) if randf() < 0.6 else Color(1.0, 0.25, 0.1), 22)
	if was < GIVES and t >= GIVES:
		_sound("big_explosion", 0.0, 0.8)
		_sound("swarm_tear", 4.0, 0.8)
		_shake(0.8)
		world.call(&"felt", 2.6)
	if push > 0.0:
		# From the point back, and each of them goes where it was turning.
		for i in FLOCK:
			var g: float = float(i) / float(FLOCK)
			if _off[i] < 0.0 and g < push * 1.1:
				_off[i] = _flock_t
	# The gold one, out of everybody, through his hand.
	var gun: Vector3 = _him - _spear_way * 0.7 + Vector3.UP * 1.45
	var tip: float = lerpf(0.0, 7.8, pow(clampf((t - GO) / (MEET_ - GO), 0.0, 1.0), 0.7)) + 34.0 * push
	var out: Vector3 = -_spear_way
	var across: Vector3 = Vector3.UP.cross(out)
	var over: Vector3 = out.cross(across)
	var gone: float = 1.0 - smoothstep(GIVES + 0.75, GIVES + 1.3, t)
	for i in LANCE:
		if i % 5 < 2:
			_its_own(i, t, push)
			continue
		var f: float = float(i) / float(LANCE)
		var own: float = fposmod(float(i) * 0.754878, 1.0)
		var g: float = fposmod(f + t * 0.9, 1.0)
		var b: float = float(i % 4) * TAU / 4.0 - g * 9.0 + t * 15.0
		var long: float = minf(tip, 9.0 + 24.0 * push)
		var thick: float = 0.10 + (0.35 + 0.9 * smoothstep(GO, MEET_, t)) * pow(g, 0.7) * (0.8 + 0.4 * own) * (1.0 - smoothstep(tip - 1.8, tip, g * long) * 0.0)
		var on: Vector3 = gun + out * (tip - long * g) + (across * sin(b) + over * cos(b)) * thick
		# Until he fires it is still on its way to him.
		var from: Vector3 = _spots[i % FIGURES] * (1.0 + 0.5 * own) + Vector3.UP * (1.1 + 7.0 * own * float(i % 3))
		var in_: float = smoothstep(0.0, 1.0, clampf((t - 0.55 * own) / (GO - 0.45), 0.0, 1.0))
		in_ *= in_
		var at: Vector3 = from.lerp(gun + Vector3(sin(b), cos(b), sin(b * 1.7)) * 0.35, in_) if t < GO else on
		var way: Vector3 = (from - gun) if t < GO else out - (across * cos(b) - over * sin(b)) * 0.55
		if way.length() < 0.01:
			way = out
		_lance.multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(way.normalized() * (-1.0 if t < GO else 1.0), Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT), at))
		_lance.multimesh.set_instance_custom_data(i, Color((0.5 + 0.8 * in_) * gone, 0, 0, 0))
	if was < GIVES + 0.2 and t >= GIVES + 0.2:
		var side: Vector3 = _spear_way.cross(Vector3.UP)
		film.call(&"cut", _him + _spear_way * 3.6 + side * 2.0 + Vector3.UP * 0.9, _mid + Vector3.UP * 1.2, 70.0, 1.5, _him + _spear_way * 4.6 + side * 2.4 + Vector3.UP * 0.8, _mid - _spear_way * 8.0 + Vector3.UP * 3.0)
	if t > GIVES + 1.3:
		_clash_t = -1.0
		_lance.visible = false
		_spear = 0.0
		film.set(&"can_skip", true)
		film.call(&"finish", _mid)
		_one_back()


## The red one has an edge on it too.
func _its_own(i: int, t: float, push: float) -> void:
	var own: float = fposmod(float(i) * 0.754878, 1.0)
	var g: float = fposmod(float(i) * 0.618034 + t * 1.1, 1.0)
	var a: float = float(i % 3) * TAU / 3.0 + g * 13.0 - t * 15.0
	var across: Vector3 = Vector3.UP.cross(_spear_way)
	var over: Vector3 = _spear_way.cross(across)
	var at: Vector3 = _spear_from + Vector3.UP * 1.7 + _spear_way * (_spear_run - 14.0 * g) + (across * sin(a) + over * cos(a)) * (0.1 + 2.0 * pow(g, 0.7) * (0.9 + 0.3 * own)) * (1.0 + 3.0 * push)
	var way: Vector3 = (_spear_way + (across * cos(a) - over * sin(a)) * 0.6).normalized()
	_lance.multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(way, Vector3.UP), at))
	_lance.multimesh.set_instance_custom_data(i, Color(smoothstep(0.1, 0.9, t) * (1.0 - smoothstep(0.0, 0.35, push)), 1.0, 0, 0))


func _build_screen() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 124
	add_child(_hud)
	_dark = ColorRect.new()
	_dark.color = Color(0, 0, 0, 0)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.add_child(_dark)
	_note = _label(24, 0.130, Color(1.0, 0.42, 0.34))
	_hint = _label(20, 0.80, Color(1.0, 0.86, 0.66))
	_title = _label(104, 0.72, Color(1, 1, 1))
	_under = _label(20, 0.55, Color(1, 1, 1))
	_bar = ColorRect.new()
	_bar.color = GOLD
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.anchor_left = 0.5
	_bar.anchor_right = 0.5
	_bar.anchor_top = 0.85
	_bar.anchor_bottom = 0.85
	_hud.add_child(_bar)


func _label(size: int, y: float, c: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override(&"font", enc.get(&"ThinBar").lettering())
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", c)
	l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override(&"outline_size", 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.anchor_right = 1.0
	l.anchor_top = y
	l.anchor_bottom = y
	l.modulate.a = 0.0
	_hud.add_child(l)
	return l


func _say_note(s: String, secs: float = 3.4) -> void:
	if phase in [P.FIGHT, P.LAST, P.TOGETHER, P.SMALL]:
		return
	_note.text = s
	var tw := create_tween()
	tw.tween_property(_note, ^"modulate:a", 1.0, 0.25)
	tw.tween_interval(secs)
	tw.tween_property(_note, ^"modulate:a", 0.0, 0.8)


# ---------------------------------------------------------------- the rounds
## No captions over a fight, nor while it gets up for the next round.
func in_fight() -> bool:
	return phase in [P.FIGHT, P.DOWN]


func begin() -> void:
	add_to_group(&"fights")
	_body = enc.get(&"last")
	_height = 0.0
	_go(P.FIGHT)
	world.call(&"lamps", 17.0, 24.0)
	# The city keeps its voice down. There is one thing here to look at.
	create_tween().tween_method(func(f: float) -> void:
		world.set(&"hush", f)
		world.call(&"set_look"), 0.0, 0.45, 2.0)
	round_ = 0
	_ver = FIRST
	_ver_t = 0.0
	boss.title = "VERSION %d" % _ver
	world.call(&"mood", MOODS[0], 2.0)
	mass.colour(Color(0.62, 0.80, 1.0))
	_wake(LIFE[0])
	_play("music_rsi", -7.0, true)
	talk.call(&"say", [&"rsi_f1"])
	_passes = 0
	_wait = 1.5


## It stays in his hand, whatever the hand does. The label is up, and toward whoever is looking.
var _grip: BoneAttachment3D
var _wrist: BoneAttachment3D

func _hold_it() -> void:
	if _drive == null or not _drive.visible:
		return
	# Where the arm has been bent to, not where the clip has it.
	if _grip == null:
		for b: String in ["hand.L", "forearm.L"]:
			var on_it := BoneAttachment3D.new()
			on_it.bone_name = b
			_me.skel.add_child(on_it)
			_grip = on_it if _grip == null else _grip
			_wrist = on_it
	var hand: Vector3 = to_local(_grip.global_position)
	var on: Vector3 = (hand - to_local(_wrist.global_position)).normalized()
	var f: Vector3 = (_small() as Node3D).basis.z.normalized()
	_drive.position = hand + on * 0.09 + Vector3.UP * 0.215 + f * 0.02 # on top of the thumb, or it hides the label
	_drive.basis = Basis.looking_at(-f, Vector3.UP) * Basis(Vector3.RIGHT, 0.30)


## A new one of it every so often, and sooner every time.
func _go_up(delta: float) -> void:
	if _dying or not (phase == P.FIGHT or phase == P.LAST):
		return
	_ver_t += delta
	var each: float = 0.22 if phase == P.LAST else EVERY[mini(round_, 2)]
	if _ver_t < each:
		return
	_ver_t = 0.0
	_ver += 1
	boss.title = "VERSION %d" % _ver


func _wake(life: int) -> void:
	boss.max_health = life
	boss.health = life
	boss.state = 2


func _go(p: int) -> void:
	phase = p
	_t = 0.0
	_beats.clear()
	_move = &""


func _at(when: float, what: Callable) -> void:
	_beats.append([when, what])
	_beats.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


## It has one more in it. It has you, and you can both see that it does.
func _nearly() -> void:
	if round_ == 2:
		_round_over()
		return
	boss.health = 1
	_go(P.DOWN)
	_clear_air()
	_open = 0.0
	_leg = 0
	_vel = Vector3.ZERO
	_step_t = 0.0
	_mt = 0.0
	_knelt = 0.0
	_arc.visible = false
	_drop_it()
	create_tween().tween_property(_music, ^"volume_db", -30.0, 0.35)
	_shake(0.45)
	var pad: Node = player.get(&"player_input")
	if not pad.call(&"is_locked_on"):
		pad.call(&"_assign_lock_target", boss, to_global(_body.position + Vector3.UP * 1.25)) # nobody misses this
	if round_ == 0:
		_body.hold(&"spent", 0.12)
		_at(0.42, func() -> void:
			_body.hold(&"aim", 0.16)
			var to: Vector3 = (_here() - _body.position) * Vector3(1, 0, 1)
			if to.length() > 3.8:
				create_tween().tween_property(_body, ^"position", _keep_out(_body.position * Vector3(1, 0, 1) + to.normalized() * (to.length() - 3.4)), 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				_sound("whoosh", 2.0, 0.9)
			_sound("laser_charge2", 2.0, 0.8))
	else:
		_yaw = _body.rotation.y
		mass.rate = 13.0
		mass.take(&"blade")
		_arm(-2.7, 0.3)
		_sound("warden_inhale", 4.0, 0.7)
		_sound("warden_scrape", 0.0, 0.5)
	_at(HAD[mini(round_, 1)], _round_over)


const HAD: Array[float] = [2.15, 2.0] ## seconds, from the last hit to the floor

func _had_you(delta: float) -> void:
	if ward != null:
		ward.clear() # or it hangs there, half closed, over a thing that has fallen
		ward.tick(delta, boss.at)
	if boss.state != 2:
		return
	var me: Vector3 = _here()
	var to: Vector3 = (me - _body.position) * Vector3(1, 0, 1)
	_mt += delta
	boss.at = to_global(_body.position + Vector3.UP * 1.25 * _body.scale.y)
	boss.position = _body.position
	if round_ == 0:
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(to.x, to.z), 1.0 - exp(-delta * 16.0))
		# It fills up, all the way. It is on you. And then there is nothing in it.
		var full: float = smoothstep(0.45, 1.15, _mt) * (1.0 - smoothstep(1.52, 1.72, _mt))
		_light_palm(full)
		_body.eye.emission_energy_multiplier = lerpf(_body.eye_energy, 24.0, full)
		if _mt >= 1.52 and _mt - delta < 1.52:
			_body.hold(&"", 0.55)
			_sound("link_open", -14.0, 0.5)
		return
	_body.rotation.y = lerp_angle(_body.rotation.y, atan2(to.x, to.z), 1.0 - exp(-delta * 9.0))
	if _mt < 1.2:
		_yaw = lerp_angle(_yaw, atan2(to.x, to.z), 1.0 - exp(-delta * 8.0))
	var way := Vector3(sin(_yaw), 0, cos(_yaw))
	var at: Vector3 = _body.position * Vector3(1, 0, 1)
	# Up, over, and it stops a yard above your head.
	_lay = 0.60 * smoothstep(1.05, 1.22, _mt)
	_draw_strip(at + way * 1.5, at + way * Mass.BLADE, 3.0)
	_strip_mat.set_shader_parameter(&"f", smoothstep(0.1, 1.15, _mt))
	mass.rate = 13.0 if _mt < 1.05 else 40.0
	mass.heat = smoothstep(0.1, 1.1, _mt) * (1.0 - smoothstep(1.55, 1.95, _mt))
	mass.frame = Transform3D(Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _lay * PI * 0.5 + 0.06), at + way * 0.8 + Vector3.UP * 1.6)
	if _mt >= 1.05 and _mt - delta < 1.05:
		_sound("whoosh", 4.0, 0.4)


## The light in its hand, 0 to 1.
func _light_palm(k: float) -> void:
	_palm.visible = k > 0.01
	if not _palm.visible:
		return
	_palm.position = to_local(_body.at_bone("hand.R"))
	_palm.scale = Vector3.ONE * (0.10 + 0.55 * k)
	var c: Color = HUES[mini(round_, 2)]
	_palm_mat.set_shader_parameter(&"tint", Vector3(c.r, c.g, c.b) * k)


## It is only ever down for as long as it takes to be better.
func _round_over() -> void:
	boss.state = 3
	_palm.visible = false
	_go(P.DOWN)
	_clear_air()
	if round_ == 2:
		_last_stand()
		return
	_learn()
	var old: Gen = _body
	mass.let_go()
	old.position.y = 0.0
	old.drop(-1.0, 1.0)
	enc.call(&"_spark", old.position + Vector3.UP)
	_sound("swarm_slam", 0.0, 0.7)
	_sound("dread_groan", 0.0, 0.8)
	_shake(0.5)
	create_tween().tween_property(_music, ^"volume_db", -24.0, 0.8)
	if round_ == 0:
		_at(0.6, func() -> void: talk.call(&"say", [&"rsi_f1b", &"city_fin1", &"city_fin1b"]))
		_at(5.6, _link_scene)
		_at(11.6, _rise)
	else:
		_at(0.6, func() -> void: talk.call(&"say", [&"rsi_f2b", &"city_fin2"]))
		_at(0.9, _down_again)
		_at(3.4, _lamp_down)
		_at(4.8, _lamp_down)
		_at(6.9, _link_done)
		_at(7.5, _rise)


## Everything it took down about you, and it says so.
func _learn() -> void:
	_bias = 0.0
	if _went.x + _went.y > 1.5:
		_bias = clampf((_went.y - _went.x) / (_went.x + _went.y) * 2.2, -1.0, 1.0)
		if absf(_bias) < 0.35:
			_bias = 0.35 if _bias >= 0.0 else -0.35
	_knows_charge = _charged * 3 > _taps # you can fire about three of the small ones in the time
	_went *= 0.3
	_taps = 0
	_charged = 0


func _knows() -> Array:
	var out: Array = []
	out.append(&"rsi_left" if _bias < 0.0 else &"rsi_right")
	out.append(&"rsi_charge" if _knows_charge else &"rsi_tap")
	return out


func _rise() -> void:
	var old: Gen = _body
	round_ += 1
	_body = _bodies[round_ - 1]
	_body.visible = true
	_body.position = Vector3(old.position.x, 0, old.position.z)
	_body.rotation = Vector3(0, old.rotation.y, 0)
	_body.scale = Vector3(0.9, 0.5, 0.9)
	world.call(&"mood", MOODS[round_], 2.4)
	_body.create_tween().tween_property(_body, ^"scale", Vector3.ONE * (1.0 + 0.10 * float(round_)), 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	enc.call(&"_spark", _body.position + Vector3.UP)
	mass.colour(Color(1.0, 0.30, 0.10) if round_ == 1 else RED)
	_body.hold(&"", 0.0)
	mass.gather(PIECES[round_], _body.position)
	_sound("collapse", 0.0, 1.0)
	_sound("swarm_wings", -2.0, 0.6)
	_sound("warden_inhale", 2.0, 1.1)
	_ver += 1
	_ver_t = 0.0
	boss.title = "VERSION %d" % _ver
	var k: Array = _knows()
	_open = 0.0
	_call_n = 0
	_call_t = 9.0 if round_ == 1 else 7.0
	# And the place with it.
	create_tween().tween_method(func(f: float) -> void:
		world.set(&"lights", fposmod(f, 1.0) if f < 1.0 else 1.0)
		world.set(&"twist", lerpf(0.0 if round_ == 1 else 1.1, 1.1 if round_ == 1 else 2.6, smoothstep(0.0, 1.0, f)))
		world.set(&"hush", smoothstep(0.55, 1.0, f) * 0.85)
		world.call(&"set_look"), 0.0, 1.0, 3.2)
	world.call(&"lamps", 13.0, 24.0)
	create_tween().tween_property(_music, ^"volume_db", -6.0, 1.5)
	_music.pitch_scale = 1.0 + 0.05 * float(round_)
	_go(P.FIGHT)
	_wake(LIFE[round_])
	_wait = 2.6
	talk.call(&"say", [k[round_ - 1]])


## The first one gets a moment to itself, and then it is out of your eyes.
func _link_scene() -> void:
	var me: Vector3 = _here()
	var f: Vector3 = world.global_basis.inverse() * (player.get(&"orientation") as Transform3D).basis.z
	f = Vector3(f.x, 0, f.z).normalized()
	var s: Vector3 = Vector3.UP.cross(f)
	_linking = true
	film.call(&"begin", player)
	film.call(&"cut", me - f * 3.4 + s * 1.5 + Vector3.UP * 0.7, me + Vector3.UP * 5.5, 54.0, 3.0, me - f * 2.9 + s * 1.2 + Vector3.UP * 1.0, me + Vector3.UP * 1.5)
	_lamp_down()
	_at(8.5, func() -> void:
		film.call(&"cut", me - f * 1.7 + s * 0.85 + Vector3.UP * 1.75, me + Vector3.UP * 1.35, 34.0, 2.6, me - f * 1.4 + s * 0.6 + Vector3.UP * 1.65))
	_at(11.0, _link_done)


## The second one, on its back in front of you. He was standing in the way of it.
func _down_again() -> void:
	var me: Vector3 = _here() * Vector3(1, 0, 1)
	var it: Vector3 = _body.position * Vector3(1, 0, 1)
	var d: Vector3 = (me - it).normalized() if me.distance_to(it) > 0.5 else Vector3.BACK
	var s: Vector3 = Vector3.UP.cross(d)
	_linking = true
	film.call(&"begin", player)
	film.call(&"cut", it - d * 2.6 + s * 2.4 + Vector3.UP * 1.0, it + d * 1.2 + Vector3.UP * 0.6, 50.0, 2.6, it - d * 2.3 + s * 2.0 + Vector3.UP * 0.9)
	_at(3.3, func() -> void:
		film.call(&"cut", me - d * 2.6 + s * 1.3 + Vector3.UP * 1.2, me + Vector3.UP * 1.7, 48.0, 3.6, me - d * 2.2 + s * 1.0 + Vector3.UP * 1.3, me + Vector3.UP * 1.45))


func _link_done() -> void:
	if not _linking:
		return
	_linking = false
	film.call(&"finish", _body.position + Vector3.UP * 1.2)


## Where it sits: between his shoulders, one beside the other.
func _socket(i: int) -> Vector3:
	if phase == P.END and _me.visible:
		# Sat down, he still has them on his back.
		var m: Basis = (global_basis.inverse() * _me.global_basis).orthonormalized()
		return _me.position + m.z * -0.30 + m.x * (float(i) - float(_lamps.size() - 1) * 0.5) * 0.10 + Vector3.UP * 0.50
	var b: Basis = world.global_basis.inverse() * (player.get(&"orientation") as Transform3D).basis
	return _here() + b.z * -0.21 + b.x * (float(i) - float(_lamps.size() - 1) * 0.5) * 0.10 + Vector3.UP * 1.36


## The link, let down from the city: one thread of light, and somebody on it.
func _lamp_down() -> void:
	var first: bool = _lamps.is_empty()
	var node := Node3D.new()
	add_child(node)
	var core := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.05 if first else 0.036
	s.height = s.radius * 2.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(5.0, 3.0, 1.1)
	s.material = m
	core.mesh = s
	node.add_child(core)
	var l := OmniLight3D.new()
	l.light_color = GOLD
	l.omni_range = 6.0
	l.light_energy = 2.4
	l.light_specular = 0.3
	node.add_child(l)
	var strand := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(1, 1)
	q.orientation = PlaneMesh.FACE_Z
	q.subdivide_depth = 90
	strand.mesh = q
	var sm := ShaderMaterial.new()
	sm.shader = _strand_shader()
	sm.set_shader_parameter(&"seed", float(_lamps.size()) * 2.1)
	sm.set_shader_parameter(&"wide", 0.030 if first else 0.018)
	strand.material_override = sm
	strand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strand.custom_aabb = AABB(Vector3(-8, 0, -8), Vector3(16, 62, 16))
	node.add_child(strand)
	node.position = _here() + Vector3(0, 46.0, 0)
	var rec: Array = [node, l, 2.5, false, 0.0, core, strand]
	_lamps.append(rec)
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void: rec[4] = f, 0.0, 1.0, 3.4 if first else 1.6).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.5 if first else 0.0)
	tw.tween_callback(_settle.bind(rec, 1.2))
	if first:
		_sound_on("link_tune", -5.0, 1.0, &"SFX")
	get_tree().create_timer(2.6).timeout.connect(func() -> void:
		if is_instance_valid(player) and player.get(&"_dead") != true:
			var most: float = player.get(&"max_health")
			player.set(&"health", minf(most, float(player.get(&"health")) + 55.0) if Difficulty.hard else most)
			player.call(&"_update_health_hud")
			_sound_on("link_open", -4.0, 1.0 if first else 1.18, &"SFX"))


## Home. The thread lets go of the eye, and it is only a small light on his back.
func _settle(L: Array, secs: float) -> void:
	if L[3]:
		return
	_strand(L, 0.0, secs)
	create_tween().tween_property(L[1], ^"light_energy", 0.35, secs)
	(L[1] as OmniLight3D).omni_range = 2.6
	var core := L[5] as MeshInstance3D
	create_tween().tween_property(core, ^"scale", Vector3.ONE * 0.5, secs)
	create_tween().tween_property((core.mesh as SphereMesh).material, ^"albedo_color", Color(1.7, 0.98, 0.34), secs)


## Drawn facing whoever looks, swaying, with whatever they are sending running
## down it. `wake` is how much of it is there.
static func _strand_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform float seed = 0.0;
uniform float wide = 0.03;
uniform float wake = 1.0;
uniform float talk = 0.0;
varying float h;
vec3 line(float y) {
	float k = min(y * 0.10, 1.0);
	return vec3(sin(y * 0.21 + TIME * 0.7 + seed) * 1.1, y, cos(y * 0.17 + TIME * 0.5 + seed * 1.7) * 1.1) * vec3(k, 1.0, k);
}
void vertex() {
	h = (0.5 + VERTEX.y) * 60.0;
	vec3 o = (MODELVIEW_MATRIX * vec4(line(h), 1.0)).xyz;
	vec3 u = (MODELVIEW_MATRIX * vec4(line(h + 0.5), 1.0)).xyz;
	vec3 side = normalize(cross(u - o, o));
	float w = max(wide, -o.z * 0.0016);
	VERTEX = o + side * VERTEX.x * 2.0 * w * 3.0;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	float a = abs(UV.x - 0.5) * 2.0;
	float body = exp(-a * a * 22.0) + 0.16 * (1.0 - a);
	float run = pow(max(sin(h * 0.7 + TIME * 9.0 + seed), 0.0), 10.0);
	float there = smoothstep(wake - 0.12, wake, 1.0 - h / 60.0);
	ALBEDO = vec3(1.0, 0.56, 0.17) * body * (0.75 + run * (1.2 + 4.0 * talk)) * (1.0 - there * step(wake, 0.999)) * smoothstep(60.0, 40.0, h) * step(0.001, wake);
}"""
	return sh


func _keep_lamps(delta: float) -> void:
	var up: bool = talk != null and String(talk.get(&"current")).get_slice("_", 0) in ["maya", "city"]
	for i in _lamps.size():
		var L: Array = _lamps[i]
		((L[6] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter(&"talk", 1.0 if up else 0.0)
		(L[6] as MeshInstance3D).global_rotation = Vector3.ZERO
		if L[3]:
			continue
		var node: Node3D = L[0]
		node.visible = player.visible or _me.visible # never hanging in the air with nobody under them
		var home: Vector3 = _socket(i)
		var f: float = L[4]
		if f < 1.0:
			node.position = home + Vector3.UP * 44.0 * (1.0 - f)
			continue
		node.position = home
		L[2] -= delta
		if L[2] <= 0.0 and phase == P.FIGHT and boss.is_alive() and _t > 2.0:
			L[2] = 1.7
			_link_shot(node.position, to_local(boss.at))


const LINK: float = 0.4 ## they help. They do not do it for him

func _link_shot(from: Vector3, at: Vector3) -> void:
	_bolt(from, (at - from).normalized() * 30.0, GOLD, 1)
	_sound_at_most("link_shot", -13.0, randf_range(0.95, 1.1), 80)


# ---------------------------------------------------------------- how it fights
func _here() -> Vector3:
	return to_local(player.global_position)


func _keep_ward(delta: float) -> void:
	if ward == null:
		ward = Ward.new()
		add_child(ward)
		ward.setup(1.7)
		ward.spent.connect(_come_for_you)
		ward.broke.connect(func() -> void:
			if phase == P.FIGHT and _move in [&"", &"volley"] and not _dying:
				_give(1.5))
	var up: bool = boss.state == 2 and not _dying and (phase == P.FIGHT or phase == P.TOGETHER and _shape == S.SWARM)
	if not up:
		ward.clear()
	ward.tick(delta, boss.at)
	_bare = maxf(0.0, _bare - delta) if _shape == S.SWARM else 0.0
	if up and _move == &"" and _open <= 0.0 and _wait < 1.3 and (player.get(&"reload") as RefCounted).call(&"seen_by", self):
		_come_for_you() # both your hands are busy


func _come_for_you() -> void:
	if phase != P.FIGHT and not (phase == P.TOGETHER and _shape == S.SWARM) or _dying or _open > 0.0:
		return
	if _bare > 0.0:
		return
	_wait = minf(_wait, 0.12)
	_next = &"pass" if phase == P.FIGHT else [&"spear", &"dash"].pick_random()


func _fight(delta: float) -> void:
	var me: Vector3 = _here()
	_keep_ward(delta)
	if _shape == S.WARDEN:
		_as_warden(delta, me)
		return
	var flying: bool = _move in [&"dash", &"leap", &"spear", &"pass", &"dive"]
	_answered -= delta
	var pos: Vector3 = _body.position
	var to: Vector3 = me - pos
	to.y = 0.0
	var dist: float = to.length()
	var fwd: Vector3 = to / dist if dist > 0.05 else Vector3.BACK
	var side: Vector3 = Vector3.UP.cross(fwd)
	_watch(delta, -fwd, dist)
	_step_wait -= delta
	_open = maxf(0.0, _open - delta)
	_guard = maxf(0.0, _guard - delta)
	match _move:
		&"pass": _passing(delta, me)
		&"blade": _blade(delta, me)
		&"hand": _hand(delta, me)
		&"lane": _lane_on(delta, me)
		&"dash": _dash(delta, me)
		&"leap": _leap(delta, me)
		&"volley": _volley(me, fwd, side)
		&"call": _call(delta, me)
		&"spear": _spear_on(delta, me)
		&"dive": _dive_on(delta, me)
	if round_ == 0 and phase == P.FIGHT and _move != &"":
		_height = maxf(0.0, _height - delta * 9.0)
	if not flying:
		_orbit_t -= delta
		if _orbit_t <= 0.0:
			_orbit_t = randf_range(1.4, 3.6)
			_orbit = -1.0 if randf() < 0.5 else 1.0
		# It stands where you do not like it to.
		var likes: float = _far / _far_n if _far_n > 1.0 else 11.0
		var want: float = 5.6 if round_ == 0 else (7.0 if likes > 11.5 else 10.5)
		var speed: float = 6.8 # as fast as he is
		if phase == P.TOGETHER:
			want = 8.5
			speed = lerpf(4.0, 2.2, float(_back) / float(BACK.size()))
			if _shape == S.SWARM:
				# It comes to you.
				want = 7.0
				speed = Difficulty.pick(5.0, 6.4, 7.2)
		var go: Vector3 = side * _orbit + fwd * clampf((dist - want) * 0.4, -1.2, 1.2)
		if _open > 0.0 or _move == &"call" or _move == &"blade" or _move == &"lane" or _lets_you():
			speed = 0.0
		if round_ == 0 and phase == P.FIGHT and _open <= 0.0 and _move == &"":
			go = _same(me, side, fwd, go)
		_vel = _vel.lerp(go.limit_length(1.0) * speed, 1.0 - exp(-delta * 5.0))
		if _step_t > 0.0:
			_step_t -= delta
			pos += _step_v * delta
		pos += _vel * delta
		_wait -= delta
		_call_t -= delta
		if _move == &"" and not _dying and phase == P.FIGHT and round_ > 0 and _call_t <= 0.0 and _open <= 0.0:
			_begin_call(me)
		elif _wait <= 0.0 and _open <= 0.0 and _move == &"" and not _dying and not _lets_you():
			_choose(dist)
	pos = _keep_out(pos if not flying and _move != &"spear" else _body.position)
	pos.y = _height
	if _shape == S.SWARM:
		pos.y = 1.7 if _move != &"dive" else _body.position.y
	_body.position = pos
	_keep_mass(delta, fwd)
	if _move == &"blade":
		_body.rotation.y = lerp_angle(_body.rotation.y, _yaw, 1.0 - exp(-delta * 14.0))
	elif _move == &"pass":
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(_way.x, _way.z), 1.0 - exp(-delta * 22.0))
	elif _open > 0.0 and _knelt > 0.0:
		pass # it cannot get round to you
	elif _move != &"dash":
		_body.rotation.y = lerp_angle(_body.rotation.y, atan2(fwd.x, fwd.z), 1.0 - exp(-delta * 12.0))
	_walk()
	if _knelt > 0.0:
		_knelt -= delta
		if _knelt <= 0.0 and _move != &"pass":
			_body.hold(&"", 0.28)
	boss.position = pos
	if _move == &"dive":
		# It is over his head. He keeps looking where he was looking, so that he can see the floor.
		if _dive_way == Vector3.ZERO:
			_dive_way = ((to_local(boss.at) - me) * Vector3(1, 0, 1)).normalized()
		boss.at = to_global(me * Vector3(1, 0, 1) + _dive_way * 9.0 + Vector3.UP * 2.2)
	else:
		_dive_way = Vector3.ZERO
		boss.at = to_global(pos + Vector3.UP * 1.25 * _body.scale.y)
	world.call(&"light_on", Vector3(pos.x, 0, pos.z), fwd)
	(enc.get(&"_mine") as OmniLight3D).position = me + Vector3(0, 2.4, 0) + fwd * 1.3
	_found.light_energy = move_toward(_found.light_energy, 34.0 if _bare > 0.0 else 15.0 if phase == P.TOGETHER else 7.0 if round_ > 0 else 0.0, delta * (40.0 if _bare > 0.0 else 12.0))
	_found.light_color = Color(0.86, 0.92, 1.0) if phase == P.FIGHT else Color(1.0, 0.72, 0.42)
	_found.position = pos + Vector3(0, 2.6, 0) + fwd * 2.2


func _walk() -> void:
	_body.bend.breathe = 1.0 if _body.held() == &"spent" else 0.0
	_body.stride(_height <= 0.3 and _shape != S.SWARM, get_process_delta_time())


func _keep_out(p: Vector3) -> Vector3:
	for t in _towers:
		if not t.up or t.from_above:
			continue
		var d := Vector2(p.x - t.position.x, p.z - t.position.z)
		var r: float = t.half + 0.5
		if absf(d.x) < r and absf(d.y) < r:
			if absf(d.x) > absf(d.y):
				p.x = t.position.x + r * (1.0 if d.x >= 0.0 else -1.0)
			else:
				p.z = t.position.z + r * (1.0 if d.y >= 0.0 else -1.0)
	var flat := Vector2(p.x, p.z).limit_length(30.0)
	return Vector3(flat.x, p.y, flat.y)


## `view`: the way you are looking when you look at it.
func _watch(delta: float, view: Vector3, dist: float) -> void:
	if phase != P.FIGHT:
		return
	var v: Vector3 = player.get(&"velocity")
	var right: float = v.dot(view.cross(Vector3.UP))
	if absf(right) > 1.5 and not _bolts.is_empty():
		if right < 0.0:
			_went.x += delta
		else:
			_went.y += delta
	_far += dist * delta
	_far_n += delta


func _choose(dist: float) -> void:
	var list: Array[StringName] = [&"volley", &"pass", &"blade"]
	if round_ > 0:
		list.append_array([&"hand", &"lane", &"pass"] as Array[StringName])
	elif _passes == 0:
		list.assign([&"pass"]) # the first thing it does to you is walk through you
	elif not mass.on:
		list.assign([&"volley", &"pass"])
	if phase == P.TOGETHER:
		list.assign([&"volley", &"volley", &"leap"] if _back < 4 else [&"volley"])
		if _shape == S.SWARM:
			list.assign([&"spear", &"dive", &"spear", &"dash", &"volley"]) # all of them, at you
	list.erase(_last_move if list.size() > 1 else &"")
	if dist > 16.0:
		list.erase(&"leap")
	if dist > Mass.BLADE - 3.0:
		list.erase(&"blade")
	_move = list[randi() % list.size()] if not list.is_empty() else &"volley"
	if _next != &"":
		_move = _next
		_next = &""
	if only != &"":
		_move = only
	_last_move = _move
	_mt = 0.0
	_m_hit = false
	var me: Vector3 = _here()
	_me0 = me
	_right0 = ((_body.position - me) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)
	match _move:
		&"pass":
			_passes += 1
			# Once, so that you see it. Then twice, then three, and the last of them is late.
			_pass = mini(_passes, 3) if round_ == 0 else 3
			_pass = Difficulty.pick(1, _pass, mini(_passes + 1, 4) if round_ == 0 else 4)
			_pass_n = _pass
			_went_side = 0.0
			_wind(me)
		&"dash":
			_chain = 0 if _shape != S.SWARM else Difficulty.pick(0, 2, 3)
			_aim_dash(me)
		&"spear":
			_chain = Difficulty.pick(0, 0, 1) if boss.health * 2 > boss.max_health else Difficulty.pick(0, 1, 2)
			_aim_spear(me)
		&"dive": _aim_dive(me)
		&"volley":
			if _shape == S.ONE and not _lets_you():
				_body.hold(&"aim", 0.20)
		&"leap":
			_m_from = _body.position
			_m_to = me + Vector3(player.get(&"velocity")) * Vector3(0.35, 0, 0.35)
			_m_to = _keep_out(Vector3(_m_to.x, 0, _m_to.z))
			_sound("player_jump", 0.0, 0.7)
		&"blade":
			_cut_n = Difficulty.pick(1, 1 if round_ == 0 else 2, 2 if round_ < 2 else 3)
			_lay = 0.0
			_swept = 0.0
			mass.take(&"blade")
			_sound("warden_scrape", -4.0, 0.6)
			_sound("swarm_turn", 0.0, 0.7)
			_arm(-2.7, 0.3)
		&"hand":
			_cut_n = Difficulty.pick(1, 1 if round_ == 0 else 2, 2 if round_ < 2 else 3)
			mass.take(&"hand")
			_m_to = me
			_sound("warden_inhale", 0.0, 0.8)
			_sound("swarm_turn", 0.0, 0.6)
		&"lane": _aim_lane(me)


## Where all of it is, when nobody is being hit with it.
func _keep_mass(delta: float, fwd: Vector3) -> void:
	if not mass.on or phase != P.FIGHT and not (phase == P.TOGETHER and _shape == S.ONE):
		return
	var at: Vector3 = _body.position * Vector3(1, 0, 1)
	if _move in [&"blade", &"hand", &"lane", &"call"]:
		return
	mass.heat = move_toward(mass.heat, 0.0, delta * 2.5)
	if _guard > 0.0:
		mass.rate = 24.0
		return
	mass.rate = 6.5
	if _open > 0.0:
		mass.rate = 2.0 # they hang
	var face := Basis(Vector3.UP, atan2(fwd.x, fwd.z))
	if round_ < 2 and phase == P.FIGHT:
		# It stands in the middle of the wheel, against the dark, and the bottom of it goes round under the floor.
		mass.frame = Transform3D(face, at - fwd * 1.8 + Vector3.UP * 1.5 * _body.scale.y)
		mass.take(&"ring")
	else:
		# Twice: once your size, and once the size of the street behind it.
		mass.frame = Transform3D(face, at - fwd * 9.0)
		mass.heat = maxf(mass.heat, 0.25)
		mass.take(&"giant", _body)


## It moves its hand, and they go.
func _arm(up: float, secs: float) -> void:
	enc.call(&"_bend", _body, {&"upper_arm.R": Vector3(up, 0.0, 0.0), &"forearm.R": Vector3(up * 0.12, 0.0, 0.0)}, secs)


const LIFT: Array[float] = [1.15, 0.95, 0.85] ## how long the blade stands over you

## Whatever you do, it is doing it. Round when you go round, up when you go up, and it steps when you step.
func _same(me: Vector3, side: Vector3, fwd: Vector3, go: Vector3) -> Vector3:
	var v: Vector3 = player.get(&"velocity")
	var across: float = v.dot(side)
	if absf(across) > 1.2:
		go = -side * clampf(across / 5.0, -1.0, 1.0) + fwd * go.dot(fwd)
	_height = lerpf(_height, clampf(me.y, 0.0, 3.0), 0.45) if me.y > 0.25 else maxf(0.0, _height - 0.22)
	var glide: Node = player.get(&"glide")
	var now: bool = glide != null and glide.call(&"stepping")
	if now and not _stepped and _step_t <= 0.0:
		_step_t = 0.17
		_step_v = (-side * signf(across) * absf(across) + fwd * v.dot(fwd) * -0.6).limit_length(14.0)
		_sound_at_most("whoosh", -10.0, 1.45, 120)
	_stepped = now
	return go


const WIND: Array[float] = [0.86, 0.72, 0.64] ## the first of them, seconds; the ones after it are quicker
const THROUGH: float = 30.0

## Down low, the hand back, and the line it is going to take on the floor. It is looking at where you go.
func _wind(me: Vector3) -> void:
	_leg = 0
	_beat = 1.0
	if _pass < _pass_n:
		_beat = 0.66 if _pass > 1 or _passes < 3 and round_ == 0 else 1.15 # the last one waits for you to go early
		if Difficulty.hard:
			_beat = 1.3 if _pass == 1 or randf() < 0.3 else 0.66 # and so may any of them
	_mt = 0.0
	_m_hit = false
	_near = 99.0
	_vel = Vector3.ZERO
	_height = 0.0
	_body.position.y = 0.0
	_m_from = _body.position
	_way = ((me - _m_from) * Vector3(1, 0, 1)).normalized()
	_knelt = 0.0
	_body.hold(&"coil", 0.20)
	_sound("swarm_turn", -4.0, 1.25)
	_sound("laser_charge2", -10.0, 1.3)


## Through you, round, and through you again. It hits like something your own weight.
func _passing(delta: float, me: Vector3) -> void:
	_mt += delta
	var first: bool = _pass == _pass_n
	var warn: float = maxf(0.42, WIND[mini(round_, 2)] * Difficulty.pick(1.35, 1.0, 0.9) * _beat)
	match _leg:
		0:
			var to: Vector3 = (me - _body.position) * Vector3(1, 0, 1)
			if _mt < warn - 0.20:
				# You went that way last time.
				var lead: Vector3 = to.normalized().cross(Vector3.UP) * _went_side * (1.9 if not first else 0.0)
				_way = _way.slerp((to + lead).normalized(), 1.0 - exp(-delta * 12.0)).normalized() if to.length() > 0.3 else _way
			_m_to = _body.position + _way * minf(to.length() + 3.6, 20.0)
			_draw_strip(_body.position + _way * 0.8, _m_to, 2.3)
			_strip_mat.set_shader_parameter(&"f", smoothstep(0.0, 1.0, _mt / warn))
			_light_palm(smoothstep(0.1, 1.0, _mt / warn) * 0.6)
			_body.eye.emission_energy_multiplier = lerpf(_body.eye_energy, 28.0, _mt / warn)
			if _mt >= warn:
				_leg = 1
				_mt = 0.0
				_strip.visible = false
				_m_from = _body.position
				_m_to = _keep_out(_m_to)
				_me0 = me
				_body.hold(&"strike", 0.09)
				_sound("whoosh", 3.0, 0.75)
				_kick_up(_body.position, -_way, 16)
		1:
			var far: float = _flat(_m_from, _m_to)
			var gone: float = minf(_mt * THROUGH, far)
			var was: Vector3 = _body.position
			_body.position = _m_from + _way * gone
			_light_palm(0.75)
			var d: float = _flat(Geometry3D.get_closest_point_to_segment(me * Vector3(1, 0, 1), was, _body.position), me)
			_near = minf(_near, d)
			if not _arc.visible and (_flat(_body.position, me) < 3.6 or gone >= far * 0.6):
				_swing()
			if _arc.visible:
				_arc.position = _body.position + Vector3.UP * 1.05
				_arc.rotation.y = atan2(_way.x, _way.z)
			if not _m_hit and d < 1.30 and me.y < 1.5:
				_m_hit = true
				_hurt([17.0, 19.0, 21.0][mini(round_, 2)], _way)
				enc.call(&"_spark", me + Vector3.UP * 1.1, Color(1.0, 0.75, 0.5), 22)
				_shake(0.4)
			if gone >= far:
				if not _m_hit and _near < 2.9:
					Clutch.near(player)
				var off: float = ((me - _me0) * Vector3(1, 0, 1)).dot(_way.cross(Vector3.UP))
				_went_side = signf(off) if absf(off) > 0.7 else 0.0
				_leg = 2
				_mt = 0.0
				_pass -= 1
				_kick_up(_body.position, _way, 26)
				_sound("warden_scrape", -7.0, 1.6)
				if _pass <= 0:
					_body.hold(&"spent", 0.16)
		2:
			# It cannot stop dead either.
			_light_palm(0.0)
			_body.position = _keep_out(_body.position + _way * 9.0 * maxf(0.0, 1.0 - _mt / 0.30) * delta)
			if _arc.visible and _mt > 0.12:
				_arc.visible = false
			if _pass > 0:
				if _mt > 0.10:
					_way = _way.slerp(((me - _body.position) * Vector3(1, 0, 1)).normalized(), 1.0 - exp(-delta * 18.0)).normalized()
				if _mt > 0.26:
					_wind(me)
			elif _mt > 0.30:
				_give(1.9 if round_ == 0 else 1.6)


func _swing() -> void:
	_arc.visible = true
	var c: Color = HUES[mini(round_, 2)]
	_arc_mat.set_shader_parameter(&"tint", Vector3(c.r, c.g, c.b))
	_arc.create_tween().tween_method(func(f: float) -> void: _arc_mat.set_shader_parameter(&"f", f), 0.1, 1.85, 0.30)
	_sound("swarm_spear", -3.0, 1.35)


## Grit off the floor, the way it is sliding.
func _kick_up(at: Vector3, way: Vector3, many: int) -> void:
	enc.call(&"_spark", at + way * 0.3 + Vector3.UP * 0.08, Color(0.75, 0.85, 1.0) if round_ == 0 else Color(1.0, 0.5, 0.25), many)


## It has nothing in front of it, and it cannot get up yet. This is when.
func _give(secs: float) -> void:
	secs *= Difficulty.pick(1.4, 1.0, 0.85)
	_open = secs
	_knelt = secs
	_body.hold(&"spent", 0.16)
	_body.eye.emission_energy_multiplier = _body.eye_energy
	_arc.visible = false
	_palm.visible = false
	_done(1.0)
	_wait = maxf(_wait, secs + 0.35)
	if round_ == 0 and _passes == 2 and not mass.on:
		# Enough of being the same size.
		get_tree().create_timer(secs + 0.1, false).timeout.connect(func() -> void:
			if phase == P.FIGHT and round_ == 0 and not mass.on:
				mass.gather(PIECES[0], _body.position)
				_sound("collapse", -4.0, 1.1)
				_wait = maxf(_wait, 1.9))


## You hit it while it was still making up its mind. All of that weight, and nowhere for it to go.
func _break_it() -> void:
	_strip.visible = false
	_way = ((_here() - _body.position) * Vector3(1, 0, 1)).normalized()
	_vel = -_way * 9.0
	_sound("laser_hit", 0.0, 0.7)
	_sound("swarm_slam", -4.0, 1.3)
	Clutch.near(player)
	_shake(0.4)
	_give(2.2)


## Yours, and one of its own, and they meet. It had it on the way before you had finished pulling the trigger.
func _answer(b: Node3D, from: Vector3) -> void:
	_answered = 1.2 if round_ == 0 else 1.6
	var g: Gen = _body
	if g.held() == &"":
		g.hold(&"aim", 0.05)
		get_tree().create_timer(0.30, false).timeout.connect(func() -> void:
			if is_instance_valid(g) and g.held() == &"aim" and phase == P.FIGHT:
				g.hold(&"", 0.25))
	var out: Vector3 = g.position + Vector3.UP * 1.3 * g.scale.y + (from - g.position).normalized() * 0.7
	_bolt(out, (from - out).normalized() * 30.0, HUES[mini(round_, 2)], 3)
	_bolts[-1].append(b)
	_sound_at_most("laser_fire2", -7.0, 1.35, 60)


## All of it, end to end: up, and down on you. The last time it also comes round, along the floor.
func _blade(delta: float, me: Vector3) -> void:
	_mt += delta
	var at: Vector3 = _body.position * Vector3(1, 0, 1)
	var warn: float = LIFT[mini(round_, 2)] * Difficulty.pick(1.25, 1.0, 0.9) * (1.0 if _swept == 0.0 else 0.8)
	var stop: float = warn - 0.34
	var to: Vector3 = (me - at) * Vector3(1, 0, 1)
	if _mt < stop:
		# The second one is for where you go.
		var lead: float = _bias * 1.6 if round_ > 0 and _cut_n == 1 else 0.0
		var aim: Vector3 = to + to.normalized().cross(Vector3.UP) * -lead
		_yaw = lerp_angle(_yaw, atan2(aim.x, aim.z), 1.0 - exp(-delta * (30.0 if _mt < 0.1 else 9.0)))
	var way := Vector3(sin(_yaw), 0, cos(_yaw))
	if _mt < warn:
		_draw_strip(at + way * 1.5, at + way * Mass.BLADE, 3.0)
		_strip_mat.set_shader_parameter(&"f", smoothstep(0.15, 1.0, _mt / warn))
		_lay = move_toward(_lay, 0.0, delta * 3.4)
		mass.rate = 11.0
		mass.heat = _mt / warn
	elif _lay < 1.0:
		_strip.visible = false
		mass.rate = 46.0
		if _mt - delta < warn:
			_arm(0.35, 0.12)
			_sound("whoosh", 6.0, 0.45)
		_lay = minf(1.0, _lay + delta / 0.13)
		if _lay >= 1.0:
			_mt = warn # from here it is counted from the blow
			_land_blade(at, way, me)
	elif round_ >= 2 and _cut_n <= 1 and _swept >= 0.0:
		_sweep_blade(delta, at, me, warn)
	elif _mt > warn + (0.35 if _cut_n > 1 else 0.7):
		_cut_n -= 1
		if _cut_n <= 0:
			_arm(0.0, 0.2)
			mass.heat = 0.0
			_give(1.1) # all of that went into the floor
			return
		_mt = 0.0
		_swept = 0.001 if _swept == 0.0 else _swept
		_arm(-2.7, 0.25)
		_sound("warden_scrape", -4.0, 0.7)
	else:
		mass.heat = maxf(0.0, mass.heat - delta * 1.6)
	way = Vector3(sin(_yaw), 0, cos(_yaw))
	var tip: float = _lay * PI * 0.5 + 0.10 * (1.0 - _lay)
	mass.frame = Transform3D(Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, tip), at + way * 0.8 + Vector3.UP * lerpf(1.6, 0.35, _lay))


func _land_blade(at: Vector3, way: Vector3, me: Vector3) -> void:
	_sound("swarm_slam", 5.0, 0.6)
	_sound("collapse", 0.0, 1.0)
	_shake(0.5)
	for k in 4:
		enc.call(&"_spark", at + way * (4.0 + 5.0 * float(k)) + Vector3.UP * 0.3, Color(1.0, 0.55, 0.25), 18)
	var off: Vector3 = (me - at) * Vector3(1, 0, 1)
	var side: float = off.dot(way.cross(Vector3.UP))
	if off.dot(way) < 0.0 or off.length() > Mass.BLADE:
		return
	if absf(side) < 1.35 and me.y < 3.0:
		_hurt([22.0, 25.0, 28.0][mini(round_, 2)], way.cross(Vector3.UP) * signf(side))
	elif absf(side) < 2.7:
		Clutch.near(player)


## It is lying there, and then it comes round after you, a foot off the ground. You jump it.
func _sweep_blade(delta: float, at: Vector3, me: Vector3, warn: float) -> void:
	const HOLD_: float = 0.55
	var s: float = _mt - warn
	var to: Vector3 = (me - at) * Vector3(1, 0, 1)
	var gap: float = angle_difference(_yaw, atan2(to.x, to.z))
	if s < HOLD_:
		_beam_way = 1.0 if gap >= 0.0 else -1.0
		mass.heat = 0.4 + s / HOLD_
		if _mt - delta - warn < 0.1 and s >= 0.1:
			_sound("warden_inhale", 3.0, 1.2)
		_m_hit = false
		return
	if s - delta < HOLD_:
		_sound("whoosh", 6.0, 0.4)
		_sound("warden_scrape", 0.0, 0.5)
	mass.rate = 30.0
	mass.heat = 1.0
	var turn: float = delta * 2.3
	_yaw += _beam_way * turn
	_swept += turn
	var now: float = angle_difference(_yaw, atan2(to.x, to.z))
	if not _m_hit and to.length() < Mass.BLADE and gap * _beam_way >= 0.0 and now * _beam_way < 0.0 and absf(gap) < 1.0:
		_m_hit = true
		if me.y < 0.75:
			_hurt(26.0, Vector3.UP.cross(to.normalized()) * _beam_way)
		else:
			Clutch.near(player)
	if _swept > 2.3:
		_swept = -1.0 # and that is the whole of it
		_mt = warn


## A hand, as wide as a room. It stays over you, it stops, and then it comes down.
func _hand(delta: float, me: Vector3) -> void:
	_mt += delta
	var follow: float = [1.25, 1.0, 0.85][mini(round_, 2)]
	var hold: float = Difficulty.pick(0.72, 0.52, 0.45)
	var falls: float = follow + hold
	if _hand_mark == null:
		_make_hand_mark()
	if _mt < follow:
		var v: Vector3 = player.get(&"velocity")
		_m_to = _m_to.lerp(me + Vector3(v.x, 0, v.z) * 0.18, 1.0 - exp(-delta * 7.0))
		_m_to.y = 0.0
	elif _mt - delta < follow:
		_sound("laser_charge2", -3.0, 0.6)
	var way: Vector3 = ((_m_to - _body.position) * Vector3(1, 0, 1)).normalized()
	var y: float = HANG
	if _mt >= follow:
		y += 1.6 * smoothstep(0.0, hold, _mt - follow)
	var down: float = clampf((_mt - falls) / 0.13, 0.0, 1.0)
	y = lerpf(y, 0.0, down * down)
	mass.rate = 9.0 if _mt < follow else (14.0 if down <= 0.0 else 46.0)
	mass.heat = 0.25 if _mt < follow else 1.0
	# Up and open, palm to you, where you can see it. Then over, and flat.
	var over: float = 1.0 - smoothstep(0.0, 0.9, down)
	mass.frame = Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)) * Basis(Vector3.RIGHT, -0.95 * over), _m_to - way * 5.5 * over + Vector3.UP * y)
	_hand_mark.visible = _mt < falls + 0.13
	_hand_mark.position = _m_to + Vector3.UP * 0.05
	_hand_mark.rotation.y = atan2(way.x, way.z)
	_hand_mat.set_shader_parameter(&"wide", Vector3(3.5, 4.8, 0.9))
	_hand_mat.set_shader_parameter(&"f", clampf(_mt / falls, 0.0, 1.0))
	_hand_mat.set_shader_parameter(&"set_", 1.0 if _mt >= follow else 0.0)
	if down >= 1.0 and not _m_hit:
		_m_hit = true
		_sound("swarm_slam", 6.0, 0.5)
		_sound("collapse", 2.0, 0.8)
		_shake(0.6)
		var off: Vector3 = (me - _m_to) * Vector3(1, 0, 1)
		# As it is: wider than it is deep, and longer where the fingers are.
		var to_: Vector3 = Basis(Vector3.UP, atan2(way.x, way.z)).inverse() * off
		var hit_: bool = false
		var in_: float = Vector2(to_.x / 3.5, (to_.z - 0.9) / 4.8).length()
		if in_ < 1.0 and me.y < 4.0:
			_hurt([24.0, 27.0, 30.0][mini(round_, 2)], off.normalized())
			hit_ = true
		else:
			if in_ < 1.4:
				Clutch.near(player)
		if round_ > 0 and not hit_: # not both, one on top of the other
			# A breath to land in, and then you jump.
			get_tree().create_timer(0.38, false).timeout.connect(_ring.bind(_m_to))
	mass.heat = maxf(0.0, 1.0 - (_mt - falls) * 3.0) if down >= 1.0 else mass.heat
	if _mt > falls + (0.75 if _cut_n <= 1 else 0.45):
		_cut_n -= 1
		if _cut_n <= 0:
			mass.heat = 0.0
			_hand_mark.visible = false
			_done(1.6)
			return
		_mt = follow * 0.35
		_m_hit = false


func _make_hand_mark() -> void:
	_hand_mark = MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(12.0, 12.0)
	_hand_mark.mesh = q
	_hand_mat = ShaderMaterial.new()
	_hand_mat.shader = Shader.new()
	_hand_mat.shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform float f = 0.0;
uniform float set_ = 0.0;
uniform vec3 wide = vec3(3.5, 4.8, 0.9); // half across, half along, and how far forward the middle of it is
void fragment() {
	// Its shadow, and nothing else.
	vec2 p = (UV - 0.5) * 12.0;
	float d = length(vec2(p.x, p.y - wide.z) / wide.xy);
	ALBEDO = vec3(0.0);
	ALPHA = smoothstep(1.15, mix(0.25, 0.75, max(f, set_)), d) * (0.30 + 0.62 * max(f, set_));
}"""
	_hand_mark.material_override = _hand_mat
	_hand_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_hand_mark)


const LANE_RUN: float = 17.0

## You have been going round it. So the floor stands up on both sides of you, and it sends the rest down the middle.
func _aim_lane(me: Vector3) -> void:
	_lane = ((me - _body.position) * Vector3(1, 0, 1)).normalized()
	var side: Vector3 = _lane.cross(Vector3.UP)
	_cut_n = Difficulty.pick(1, 1 if round_ == 1 else 2, 2)
	_m_from = me
	_spear_run = 0.0
	for s: float in [-1.0, 1.0]:
		for k in 4:
			_strike(me + side * s * 4.9 + _lane * 3.7 * (float(k) - 2.0), false, 3.0 if round_ == 1 else 4.4, 3.6, 1.35 + 0.25 * float((k * 3 + int(s)) % 3), 0.05 * float(k)) # low enough to see over
	mass.take(&"ram")
	_sound("warden_scrape", -2.0, 0.6)


func _lane_on(delta: float, me: Vector3) -> void:
	_mt += delta
	var ready_: float = Difficulty.pick(1.75, 1.45, 1.25)
	var from: float = -_flat(_body.position, _m_from) + 1.5
	var run: float = from
	if _mt >= ready_:
		if _mt - delta < ready_:
			_sound("swarm_slam", 2.0, 0.9)
			_sound("whoosh", 4.0, 0.5)
			_spear_run = 0.0
			_m_hit = false
		_spear_run += delta * LANE_RUN * Difficulty.pick(0.85, 1.0, 1.1)
		run = from + _spear_run
		mass.heat = 1.0
		mass.rate = 26.0
	else:
		mass.heat = _mt / ready_
		mass.rate = 10.0
	mass.frame = Transform3D(Basis(Vector3.UP, atan2(_lane.x, _lane.z)) * Basis(Vector3.RIGHT, _spear_run * 1.6), _m_from * Vector3(1, 0, 1) + _lane * run + Vector3.UP * 0.55)
	var off: Vector3 = (me - _m_from) * Vector3(1, 0, 1)
	if _mt >= ready_ and not _m_hit and absf(off.dot(_lane) - run) < 0.85 and absf(off.dot(_lane.cross(Vector3.UP))) < 3.3:
		_m_hit = true
		if me.y < 0.85:
			_hurt(24.0, _lane)
		else:
			Clutch.near(player)
	if run > 13.0:
		_cut_n -= 1
		if _cut_n <= 0:
			mass.heat = 0.0
			_done(1.5)
			return
		_mt = ready_ - 0.75
		_spear_run = 0.0


func _aim_dash(me: Vector3) -> void:
	_mt = 0.0
	_m_hit = false
	_m_from = _body.position
	var d: Vector3 = me - _m_from
	d.y = 0.0
	# Where you will be, if you do what you do.
	d += _right0 * _bias * 1.7
	_m_to = _m_from + d.normalized() * minf(d.length() + 6.0, 26.0)
	_draw_strip(_m_from, _m_to)
	_body.eye.emission_energy_multiplier = 26.0
	_sound("laser_charge2", -8.0, 1.5)


## The whole storm lies down on its side, and comes point first.
func _aim_spear(me: Vector3) -> void:
	_spear_from = _body.position * Vector3(1, 0, 1)
	var d: Vector3 = (me - _spear_from) * Vector3(1, 0, 1)
	_spear_way = d.normalized() if d.length() > 0.5 else Vector3.BACK
	_spear_len = minf(d.length() + 10.0, 30.0)
	_spear_run = 0.0
	_draw_strip(_spear_from, _spear_from + _spear_way * _spear_len, 3.6)
	_body.eye.emission_energy_multiplier = 40.0
	_sound("warden_inhale", 0.0, 1.3)
	_sound("swarm_turn", 2.0, 0.7)


func _spear_on(delta: float, me: Vector3) -> void:
	_mt += delta
	var warn: float = Difficulty.pick(1.35, 1.0, 0.88)
	_strip_mat.set_shader_parameter(&"f", minf(1.0, _mt / warn))
	_step_v = Vector3.ZERO
	if _mt < warn:
		return
	if _mt - delta < warn:
		_strip.visible = false
		_sound("whoosh", 4.0, 0.55)
		_sound("swarm_wings", 3.0, 1.2)
		_shake(0.35)
	_spear_run += delta * 40.0
	_body.position = _spear_from + _spear_way * minf(_spear_run, _spear_len) + Vector3.UP * 1.7
	if _spear_run < _spear_len + 6.0:
		# It takes the floor up with it.
		_plough -= delta
		if _plough <= 0.0:
			_plough = 0.045
			enc.call(&"_spark", _spear_from + _spear_way * minf(_spear_run, _spear_len) + Vector3.UP * 0.1, Color(1.0, 0.42, 0.16), 14)
	var off: Vector3 = (me - _spear_from) * Vector3(1, 0, 1)
	var along: float = off.dot(_spear_way)
	var beside: float = (off - _spear_way * along).length()
	if not _m_hit and along < minf(_spear_run, _spear_len) + 0.5 and along > _spear_run - 15.0:
		if beside < 1.75:
			_m_hit = true
			_hurt(34.0, _spear_way)
		elif beside < 3.2:
			_m_hit = true
			Clutch.near(player)
	if _spear_run >= _spear_len + 9.0:
		_body.eye.emission_energy_multiplier = 30.0
		if _chain > 0:
			# Round, and through again from there.
			_chain -= 1
			_mt = 0.25
			_m_hit = false
			_aim_spear(me)
			return
		_done(1.5)


var _plough: float = 0.0
var _thin: float = 0.0 ## how far back they are standing from it
var _dive_way := Vector3.ZERO

## Straight up, all of them, out of the top of the picture. And then the same thing, down.
func _aim_dive(me: Vector3) -> void:
	if _hand_mark == null:
		_make_hand_mark()
	_hand_mat.set_shader_parameter(&"wide", Vector3(3.0, 3.0, 0.0))
	_m_to = me * Vector3(1, 0, 1)
	_spear_way = Vector3.DOWN
	_spear_from = _body.position * Vector3(1, 0, 1) + Vector3.UP * 17.0
	_spear_run = 0.0
	_spear_len = 17.0
	_body.eye.emission_energy_multiplier = 40.0
	_sound("warden_inhale", 2.0, 1.1)
	_sound("swarm_turn", 3.0, 0.6)


func _dive_on(delta: float, me: Vector3) -> void:
	_mt += delta
	var warn: float = Difficulty.pick(2.0, 1.6, 1.4)
	var stop: float = warn - 0.42
	if _mt < stop:
		var v: Vector3 = player.get(&"velocity")
		_m_to = _m_to.lerp((me + v * 0.15) * Vector3(1, 0, 1), 1.0 - exp(-delta * 6.0))
	elif _mt - delta < stop:
		_sound("laser_charge2", 0.0, 0.7)
	if _spear_run <= 0.0:
		_spear_from = _spear_from.lerp(_m_to + Vector3.UP * 17.0, 1.0 - exp(-delta * 7.0))
	_hand_mark.visible = _mt < warn + 0.3 and _spear_run < 17.0
	_hand_mark.position = _m_to + Vector3.UP * 0.05
	_hand_mat.set_shader_parameter(&"f", clampf(_mt / warn, 0.0, 1.0))
	_hand_mat.set_shader_parameter(&"set_", 1.0 if _mt >= stop else 0.0)
	if _mt >= warn:
		if _mt - delta < warn:
			_sound("whoosh", 5.0, 0.45)
			_sound("swarm_wings", 3.0, 1.2)
		_spear_run += delta * 62.0
		if _spear_run >= 17.0 and not _m_hit:
			_m_hit = true
			_sound("swarm_slam", 6.0, 0.6)
			_sound("collapse", 0.0, 0.9)
			_shake(0.6)
			var off: Vector3 = (me - _m_to) * Vector3(1, 0, 1)
			if off.length() < 3.0:
				_hurt(34.0, off.normalized())
			elif off.length() < 4.6:
				Clutch.near(player)
			for k in 5:
				enc.call(&"_spark", _m_to + Vector3(sin(k * 1.257), 0.05, cos(k * 1.257)) * 1.6, Color(1.0, 0.42, 0.16), 20)
			_ring(_m_to)
	var y: float = maxf(1.7, 17.0 - _spear_run) if _mt >= warn else lerpf(1.7, 15.0, smoothstep(0.0, 0.8, _mt))
	_body.position = _body.position.lerp(_m_to, 1.0 - exp(-delta * 7.0)) * Vector3(1, 0, 1) + Vector3.UP * y
	if _spear_run > 17.0 + 26.0:
		_hand_mark.visible = false
		_body.eye.emission_energy_multiplier = 30.0
		_done(1.6)


## 0: they read it, and it is so. 1: they read what it wrote for them, and it is
## all of it over the gold. 2: everybody knows that.
func _call_kind() -> int:
	return 0 if round_ == 1 else (1 if _call_n <= 1 else 2)


## Everything stops. Half the floor goes gold, and it goes up to bring the city down on the other half.
func _begin_call(me: Vector3) -> void:
	_clear_air()
	_move = &"call"
	_mt = 0.0
	_call_n += 1
	_call_fell = false
	_vel = Vector3.ZERO
	_me0 = me
	_right0 = ((_body.position - me) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)
	mass.take(&"roof")
	_sound("collapse", -2.0, 0.55)
	var kind: int = _call_kind()
	_call_side = 1.0 if kind == 1 or randf() < 0.5 else -1.0
	# Never towards the edge of the floor.
	if kind != 1 and (me + _right0 * _call_side * 9.0).length() > 27.0:
		_call_side = -_call_side
	var out: Vector3 = _right0 * _call_side
	_floor.visible = true
	_floor.position = me + out * 15.0 + Vector3.UP * 0.05
	_floor.position.y = 0.05
	_floor.rotation.y = atan2(-out.z, out.x)
	_floor_mat.set_shader_parameter(&"tint", Vector3(GOLD.r, GOLD.g, GOLD.b))
	_floor_mat.set_shader_parameter(&"on", 0.0)
	_body.eye.emission_energy_multiplier = 26.0
	_music.create_tween().tween_property(_music, ^"volume_db", -20.0, 0.25)
	_sound("warden_inhale", 3.0, 0.8)
	_sound_on("link_open", -5.0, 1.25, &"SFX")
	if kind == 2:
		# Nobody calls this one, and its gold is wrong from the start.
		_floor_mat.set_shader_parameter(&"tint", Vector3(GOLD.r, GOLD.g, GOLD.b).lerp(Vector3(RED.r, RED.g, RED.b), 0.45))
		if _call_n == 2:
			talk.call(&"say", [&"rsi_read"])
	else:
		talk.call(&"cut_to", [&"maya_go_right" if _call_side > 0.0 else &"maya_go_left"])


func _call(delta: float, me: Vector3) -> void:
	_mt += delta
	var kind: int = _call_kind()
	var red: float = 1.5 if kind == 0 else 1.35 # when the floor says where it is really coming down
	# When it lied there is only just time, if you are quick.
	var lands: float = red + (Difficulty.pick(1.2, 0.95, 0.85) if kind != 1 else Difficulty.pick(0.85, 0.62, 0.62))
	var falls: float = -_call_side if kind == 0 else _call_side
	_height = 4.2 * smoothstep(0.0, 0.9, _mt) if not _call_fell else maxf(0.0, _height - delta * 26.0)
	# All of it goes up over both halves, and then it chooses.
	var over: Vector3 = _me0 if _mt < red else _me0.lerp(_roof, smoothstep(0.0, 0.38, _mt - red))
	var y: float = lerpf(15.0, 0.0, pow(clampf((_mt - lands + 0.16) / 0.16, 0.0, 1.0), 2.0))
	mass.rate = 6.0 if _mt < red else (16.0 if y > 14.9 else 46.0)
	mass.heat = 0.0 if _mt < red else 1.0
	mass.frame = Transform3D(Basis(Vector3.UP, atan2(-_right0.z, _right0.x)), over * Vector3(1, 0, 1) + Vector3.UP * y)
	_floor_mat.set_shader_parameter(&"on", smoothstep(0.0, 0.25, _mt) * (0.8 + 0.2 * sin(_mt * 14.0)))
	if _mt >= red and _mt - delta < red:
		var out: Vector3 = _right0 * falls
		_roof = _me0 + out * 15.0
		if kind != 0:
			_shake(0.2)
		_sound("laser_charge2", 0.0, 0.7)
		if kind > 0:
			# It was never for them to read.
			_floor_mat.set_shader_parameter(&"tint", Vector3(RED.r, RED.g, RED.b))
			if kind == 1:
				_sound("scare_hit", -3.0, 0.8)
	if _mt >= lands and not _call_fell:
		_call_fell = true
		_floor.visible = false
		_sound("swarm_slam", 4.0, 0.55)
		_sound("collapse", 0.0, 0.7)
		_shake(0.55)
		_music.create_tween().tween_property(_music, ^"volume_db", -5.0, 0.12)
		var hit: bool = (me - _me0).dot(_right0) * falls > 0.4
		if hit:
			# Not out, but you will not trust it again.
			_hurt(minf(58.0, maxf(18.0, (float(player.get(&"health")) - 12.0) / Difficulty.harm())) if kind == 1 else 34.0, -_right0 * falls)
		else:
			_all_in()
		if kind == 1:
			_found_out()
	if _mt >= lands + 0.35:
		_height = 0.0
		_body.eye.emission_energy_multiplier = _body.eye_energy
		# After the lie, as long as it takes her to say so.
		_call_t = 8.0 if round_ == 1 else (_len(&"maya_lied") + 0.6 if kind == 1 else 6.5)
		_done(1.2)


## It put everything it had into the wrong half of the floor. All of them take the shot.
func _all_in() -> void:
	Clutch.near(player)
	_open = 2.4
	_wait = maxf(_wait, 2.4)
	_sound("warden_scrape", -4.0, 1.4)
	_knelt = 2.4
	_body.hold(&"spent", 0.24)
	for k in 5:
		get_tree().create_timer(0.12 + 0.10 * float(k)).timeout.connect(func() -> void:
			if phase == P.FIGHT and boss.state == 2 and not _dying and not _lamps.is_empty():
				_link_shot((_lamps[k % _lamps.size()][0] as Node3D).position, to_local(boss.at)))


## It thought left, and it went right.
func _found_out() -> void:
	talk.call(&"cut_to", [&"maya_lied"])
	create_tween().tween_method(func(f: float) -> void:
		for i in _lamps.size():
			(_lamps[i][1] as Light3D).light_energy = 3.0 * (1.0 - f) + 0.6 * f, 0.0, 1.0, 2.0)


func _done(wait: float) -> void:
	if _shape == S.SWARM and _move in [&"spear", &"dive", &"dash"]:
		_bare = Difficulty.pick(2.6, 2.0, 1.8)
		_sound("swarm_wings", 0.0, 0.7)
	_move = &""
	if _body.held() == &"aim":
		_body.hold(&"", 0.3)
	_wait = wait * [1.0, 0.85, 0.72][mini(round_, 2)] * randf_range(0.8, 1.2) * Difficulty.pick(1.1, 0.75, 0.5)
	if phase == P.TOGETHER:
		_wait = wait * (lerpf(1.0, 2.0, float(_back) / float(BACK.size())) if _shape == S.ONE else Difficulty.pick(1.3, 0.6, 0.42))


## Shots at where you are, and from the second time on, at where you go.
func _volley(me: Vector3, fwd: Vector3, _side: Vector3) -> void:
	var gap: float = [0.34, 0.26, 0.20][mini(round_, 2)]
	var n: int = [3, 5, 7][mini(round_, 2)] + int(Difficulty.pick(-1, 0, 2))
	if phase == P.TOGETHER:
		n = maxi(1, 5 - _back)
		gap = 0.42
		if _shape != S.ONE:
			n = Difficulty.pick(3, 7, 9)
			gap = Difficulty.pick(0.38, 0.24, 0.21)
	_mt += get_process_delta_time()
	if _mt < 0.35:
		return
	var i: int = int(_m_to.y) if _m_hit else 0
	if not _m_hit:
		_m_hit = true
		_m_to.y = 0.0
	if _mt >= 0.35 + gap * float(i):
		_m_to.y = float(i + 1)
		var from: Vector3 = _body.position + Vector3(0, 1.35 * _body.scale.y, 0) + fwd * 0.6
		if _body.held() == &"aim":
			from = to_local(_body.at_bone("hand.R")) + fwd * 0.2
		if mass.on and phase == P.FIGHT and _guard <= 0.0:
			# From all round it, one after another, and they all come to where you are.
			from = mass.piece(i * 37 + 11)
			if from.distance_to(_body.position) > 9.0 or from.y > 11.0:
				from = _body.position + (from - _body.position).limit_length(9.0)
			from.y = maxf(from.y, 0.8)
		var speed: float = [15.0, 18.0, 20.0][mini(round_, 2)]
		speed *= Difficulty.pick(0.88, 1.0, 1.08)
		if phase == P.TOGETHER:
			speed = lerpf(15.0, 8.0, float(_back) / float(BACK.size())) if _shape == S.ONE else Difficulty.pick(14.0, 19.0, 21.0)
		var v: Vector3 = player.get(&"velocity")
		var at: Vector3 = me + Vector3.UP * 1.1
		var secs: float = from.distance_to(at) / speed
		if i % 2 == 1 and round_ > 0:
			# Your right is its left.
			at += fwd.cross(Vector3.UP) * -_bias * (2.0 + 1.4 * float(i / 2))
		else:
			at += Vector3(v.x, 0, v.z) * secs * (0.45 if round_ == 0 else 0.8)
		_bolt(from, (at - from).normalized() * speed, HUES[mini(round_, 2)], 0)
		_sound_at_most("laser_fire2", -9.0, randf_range(1.15, 1.3), 60)
	if i + 1 >= n and _m_to.y >= float(n):
		_done(1.7)


func _draw_strip(a: Vector3, b: Vector3, wide: float = 1.9) -> void:
	var d: Vector3 = b - a
	_strip.visible = true
	_strip.position = (a + b) * 0.5 + Vector3.UP * 0.04
	_strip.rotation.y = atan2(d.x, d.z)
	_strip.scale = Vector3(wide, 1, d.length())
	_strip_mat.set_shader_parameter(&"f", 0.0)
	_strip_mat.set_shader_parameter(&"wide_long", Vector2(wide, d.length()))
	_strip_mat.set_shader_parameter(&"tint", Vector3(1.0, 0.09, 0.04))


func _dash(delta: float, me: Vector3) -> void:
	_mt += delta
	var warn: float = [0.62, 0.54, 0.46][mini(round_, 2)]
	_strip_mat.set_shader_parameter(&"f", minf(1.0, _mt / warn * 1.2))
	var d: Vector3 = _m_to - _m_from
	_body.rotation.y = lerp_angle(_body.rotation.y, atan2(d.x, d.z), 1.0 - exp(-delta * 16.0))
	if _mt < warn:
		_step_v = Vector3.ZERO
		return
	if _mt - delta < warn:
		_sound("whoosh", 2.0, 0.8)
	_strip.visible = false
	var s: float = (_mt - warn) * 34.0
	_step_v = d.normalized() * 12.0
	_body.position = _keep_out(_m_from + d.normalized() * minf(s, d.length()))
	if not _m_hit and _flat(_body.position, me) < 1.35 and me.y < 1.3:
		_m_hit = true
		_hurt(20.0, d.normalized())
	if not _m_hit and _mt >= warn:
		_near = minf(_near, _flat(_body.position, me))
	if s >= d.length():
		if not _m_hit and _near < 2.7:
			Clutch.near(player)
		_near = 99.0
		_body.eye.emission_energy_multiplier = _body.eye_energy
		_step_v = Vector3.ZERO
		if _chain > 0:
			_chain -= 1
			_aim_dash(me)
			return
		_done(1.5)


func _leap(delta: float, _me_at: Vector3) -> void:
	_mt += delta
	var f: float = minf(_mt / 0.85, 1.0)
	_height = sin(f * PI) * 5.0
	var p: Vector3 = _m_from.lerp(_m_to, f)
	_body.position = Vector3(p.x, _height, p.z)
	if f >= 1.0:
		_height = 0.0
		_ring(_m_to)
		if round_ >= 2:
			get_tree().create_timer(0.55).timeout.connect(_ring.bind(_m_to))
		_done(1.9)


func _ring(at: Vector3) -> void:
	if phase == P.DOWN or phase >= P.ASK and phase != P.TOGETHER:
		return
	var mi := MeshInstance3D.new()
	if _wave == null:
		_wave = CylinderMesh.new()
		_wave.top_radius = 1.0
		_wave.bottom_radius = 1.0
		_wave.height = 1.0
		_wave.radial_segments = 72
		_wave.rings = 1
		_wave.cap_top = false
		_wave.cap_bottom = false
	var m := ShaderMaterial.new()
	if _wave_look == null:
		_wave_look = Shader.new()
		_wave_look.code = WAVE
	m.shader = _wave_look
	var c: Color = HUES[mini(round_, 2)]
	m.set_shader_parameter(&"tint", Vector3(c.r, c.g, c.b))
	mi.mesh = _wave
	mi.material_override = m
	mi.position = at + Vector3.UP * 0.36
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_rings.append([mi, 0.6, false, 19.0])
	_sound("swarm_slam", 0.0, 1.0)
	_shake(0.3)


## The floor stands up, on the side you run to.
func _walls(me: Vector3) -> void:
	var to: Vector3 = _body.position - me
	to.y = 0.0
	to = to.normalized()
	var right: Vector3 = to.cross(Vector3.UP)
	var lead: float = _bias if absf(_bias) > 0.1 else (1.0 if randf() < 0.5 else -1.0)
	var spots: Array[Vector3] = [me, me + right * lead * 4.2, me + right * lead * 7.6 + to * 2.0]
	for k in 3 + round_:
		var a: float = randf() * TAU
		spots.append(me + Vector3(sin(a), 0, cos(a)) * randf_range(6.0, 12.0))
	for i in spots.size():
		_strike(spots[i], false, 7.0, randf_range(2.4, 3.4), randf_range(1.9, 3.6), 0.10 * float(i))
	_sound("warden_scrape", -6.0, 0.7)


func _strike(at: Vector3, above: bool, stay: float, wide: float, high: float, wait: float) -> void:
	if Vector2(at.x, at.z).length() > 31.0:
		return
	for t in _towers:
		if not t.busy:
			if wait <= 0.0:
				t.strike(at, above, stay, wide, high)
			else:
				t.busy = true
				get_tree().create_timer(wait).timeout.connect(t.strike.bind(at, above, stay, wide, high))
			return


func _on_tower(at: Vector3, half: float) -> void:
	var me: Vector3 = _here()
	_sound_at_most("swarm_slam", -4.0, randf_range(0.8, 1.1), 90)
	if _flat(at, me) < 5.0:
		_shake(0.35)
	if absf(me.x - at.x) < half + 0.35 and absf(me.z - at.z) < half + 0.35 and me.y < 3.0:
		var out: Vector3 = me - at
		out.y = 0.0
		out = out.normalized() if out.length() > 0.1 else Vector3.RIGHT
		# Put aside, never left inside it.
		var tw := player.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		tw.tween_property(player, ^"global_position", to_global(at + out * (half * 1.45 + 0.6) + Vector3.UP * maxf(me.y, 0.05)), 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		if _move != &"call":
			_hurt(18.0, out)


# ---------------------------------------------------------------- shots
func _bolt(from: Vector3, vel: Vector3, c: Color, whose: int) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _bolt_mesh(c)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = from
	if vel.length() > 0.1 and absf(vel.normalized().y) < 0.99:
		mi.look_at(to_global(from + vel), Vector3.UP)
	_bolts.append([mi, vel, 3.2, whose])


static var _meshes: Dictionary = {}
static func _bolt_mesh(c: Color) -> Mesh:
	if not _meshes.has(c):
		var s := SphereMesh.new()
		s.radius = 0.10
		s.height = 0.9
		s.radial_segments = 8
		s.rings = 4
		var arr := s.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i] = Vector3(v[i].x, v[i].z, v[i].y)
		arr[Mesh.ARRAY_VERTEX] = v
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if _bolt_look == null:
			_bolt_look = Shader.new()
			_bolt_look.code = BOLT
		var mat := ShaderMaterial.new()
		mat.shader = _bolt_look
		mat.set_shader_parameter(&"tint", Vector3(c.r, c.g, c.b))
		m.surface_set_material(0, mat)
		_meshes[c] = m
	return _meshes[c]


func _air(delta: float) -> void:
	var me: Vector3 = _here()
	for i in range(_bolts.size() - 1, -1, -1):
		var b: Array = _bolts[i]
		var n: Node3D = b[0]
		var was: Vector3 = n.position
		b[2] -= delta
		var gone: bool = b[2] <= 0.0
		if b[3] != 0 and b[3] != 3 and boss.state == 2:
			# These find it.
			var want: Vector3 = (to_local(boss.at) - was).normalized() * (b[1] as Vector3).length()
			b[1] = (b[1] as Vector3).lerp(want, 1.0 - exp(-delta * 9.0))
		if b[3] == 3:
			var hers: Node3D = b[4] if is_instance_valid(b[4]) else null
			if hers == null or not hers.is_inside_tree() or hers.get(&"hit") == true:
				gone = true
			else:
				var there: Vector3 = to_local(hers.global_position)
				b[1] = (there - was).normalized() * 30.0
				if was.distance_to(there) < 30.0 * delta + 0.9:
					# In the air between you, exactly half way.
					hers.set(&"hit", true)
					hers.call(&"explode")
					enc.call(&"_spark", there, Color(0.8, 0.9, 1.0), 20)
					Kit.spawn_pulse(self, to_global(there), HUES[mini(round_, 2)] * 0.9, 0.9, 0.22)
					_sound_at_most("laser_hit", -4.0, 1.5, 60)
					gone = true
		n.position = was + (b[1] as Vector3) * delta
		if b[3] == 0:
			if Geometry3D.get_closest_point_to_segment(me + Vector3.UP * 1.05, was, n.position).distance_to(me + Vector3.UP * 1.05) < 0.62:
				_hurt([13.0, 15.0, 17.0][mini(round_, 2)], (b[1] as Vector3).normalized())
				gone = true
		elif b[3] != 3 and boss.state == 2 and n.position.distance_to(to_local(boss.at)) < 0.8:
			_worth = LINK # not whatever his last one was worth
			_wound(b[3], n.position)
			if _bolts.is_empty():
				return # that was the one that put it down
			gone = true
		for t in _towers:
			if t.up and absf(n.position.x - t.position.x) < t.half and absf(n.position.z - t.position.z) < t.half and b[3] != 2:
				gone = true
		if n.position.y < 0.05:
			gone = true
		if gone:
			n.queue_free()
			_bolts.remove_at(i)
	for i in range(_rings.size() - 1, -1, -1):
		var r: Array = _rings[i]
		r[1] += delta * 13.0
		var n: MeshInstance3D = r[0]
		n.scale = Vector3(r[1], 0.72, r[1])
		(n.material_override as ShaderMaterial).set_shader_parameter(&"gone", smoothstep(float(r[3]) * 0.7, float(r[3]), r[1]))
		if not r[2] and absf(_flat(n.position, me) - r[1]) < 0.55:
			if me.y < 0.75:
				r[2] = true
				_hurt(22.0, (me - n.position).normalized())
		if r[1] > r[3]:
			n.queue_free()
			_rings.remove_at(i)


func _clear_air() -> void:
	for b: Array in _bolts:
		(b[0] as Node).queue_free()
	_bolts.clear()
	for r: Array in _rings:
		(r[0] as Node).queue_free()
	_rings.clear()
	for t in _towers:
		t.clear()
	_strip.visible = false
	_arc.visible = false
	_palm.visible = false
	if _hand_mark != null:
		_hand_mark.visible = false
	mass.heat = 0.0
	_floor.visible = false
	_height = 0.0


func _hurt(amount: float, way: Vector3) -> void:
	if film.get(&"on") or _dying:
		return
	if phase != P.FIGHT and not (phase == P.TOGETHER and _shape != S.ONE and not Difficulty.easy):
		# It can put you down now, but not out. Except the two that nearly did it before.
		amount = minf(amount, (float(player.get(&"health")) - 8.0) / Difficulty.harm())
	if amount > 0.0:
		player.call(&"_apply_damage", amount, 0.55, 0.6, Vector3(way.x, 0, way.z) * 7.0, 1.0)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _on_node(n: Node) -> void:
	if phase != P.OFF and n is CharacterBody3D and &"charge_hits" in n and n.get(&"player_owned") == true:
		_bullets.append([n, Vector3.INF, false])


## Where a line of sight meets it.
func aim_at(from: Vector3, to: Vector3) -> Vector3:
	if phase == P.OFF or _body == null or boss.state != 2 or _shape == S.WARDEN and phase == P.TOGETHER:
		return Vector3.INF
	var c0: Vector3 = to_global(_body.position + Vector3.UP * 1.2 * _body.scale.y)
	var c: Vector3 = Geometry3D.get_closest_point_to_segment(c0, from, to)
	return c if c.distance_to(c0) < 0.72 else Vector3.INF


## Your shots: it sees them leave.
func _your_shots() -> void:
	for k in range(_bullets.size() - 1, -1, -1):
		var b: Node3D = _bullets[k][0] if is_instance_valid(_bullets[k][0]) else null
		if b == null or not b.is_inside_tree() or b.name == &"BulletCache" or b.get(&"hit") == true:
			_bullets.remove_at(k)
			continue
		var at: Vector3 = to_local(b.global_position)
		var was: Vector3 = _bullets[k][1]
		_bullets[k][1] = at
		var power: int = b.get(&"charge_hits")
		if not _bullets[k][2]:
			_bullets[k][2] = true
			if power > 1:
				_charged += 1
			else:
				_taps += 1
			_on_fired(power, at)
			if phase == P.FIGHT and power < 3 and _answered <= 0.0 and _open <= 0.0 and _guard <= 0.0 and not ward.on() and _move == &"" and at.distance_to(_body.position) > 4.0 and randf() < (0.62 if round_ == 0 else 0.35) * Difficulty.pick(0.6, 1.0, 1.2):
				_answer(b, at)
			was = at
		if was == Vector3.INF:
			was = at
		var goal: Vector3 = _body.position + Vector3.UP * 1.2 * _body.scale.y if _body != null else Vector3.INF
		if _guard > 0.0 and phase == P.FIGHT and Geometry3D.get_closest_point_to_segment(mass.frame.origin, was, at).distance_to(mass.frame.origin) < 2.1:
			# It had them there before the shot was.
			enc.call(&"_spark", at, Color(0.55, 0.70, 1.0), 14)
			_sound_at_most("laser_hit", -12.0, 0.6, 70)
			mass.heat = 1.0
			_burst(b)
			_bullets.remove_at(k)
			continue
		if phase == P.SMALL:
			goal = _small_at() + Vector3.UP * 0.6
		if _shape == S.WARDEN and phase == P.TOGETHER:
			if float(enc.get(&"_warden").call(&"gap_to", to_global(was), to_global(at))) > 0.0:
				continue
			goal = at
		elif Geometry3D.get_closest_point_to_segment(goal, was, at).distance_to(goal) > 0.72 + 0.06 * float(power):
			continue
		if phase == P.SMALL:
			continue
		if boss.state != 2:
			continue
		_bullets.remove_at(k)
		if phase == P.LAST:
			_glance(goal, at - was)
			continue
		_worth = b.call(&"worth")
		if phase == P.TOGETHER and _shape == S.WARDEN:
			_worth *= float(enc.get(&"_warden").call(&"bitten", b.global_position, -b.global_basis.z))
		else:
			_worth *= _bitten(was, at)
		_burst(b)
		_wound(power, goal)


## Nothing you have can hurt it now, and it looks like that: the shot slides off
## it, cold, and goes on past. No mark, no flash.
func _glance(at: Vector3, way: Vector3) -> void:
	enc.call(&"_spark", at - way.normalized() * 0.35, Color(0.34, 0.42, 0.55), 10)


func _burst(b: Node3D) -> void:
	b.set(&"hit", true)
	b.call(&"explode")
	player.call(&"on_bullet_hit", null, b.global_position, false)


func _on_fired(power: int, from: Vector3) -> void:
	if phase == P.TOGETHER:
		if power > 1 or _t - _joined > 0.42 or _t < _joined:
			_joined = _t
			_with_you()
			world.call(&"felt", 1.0 if power > 1 else 0.55)
		return
	if phase == P.LAST:
		_slip(from, 1.0)
		return
	# While it is hitting you with them, they are not in front of it.
	if phase != P.FIGHT or _step_wait > 0.0 or _open > 0.0 or ward.on() or _move != &"" and _move != &"volley":
		return
	var charged: bool = power > 1
	var p: float = 0.12
	if round_ > 0:
		# The way you did it last time is the way it is ready for.
		p = (0.78 if round_ == 1 else 0.86) if charged == _knows_charge else 0.16
	_slip(from, p)


func _slip(from: Vector3, p: float) -> void:
	if randf() > (p * 0.8 if Difficulty.easy and phase == P.FIGHT else p):
		return
	if phase == P.FIGHT and round_ > 0 and mass.on:
		_guard = 0.55
		_step_wait = 1.25
		var to: Vector3 = ((from - _body.position) * Vector3(1, 0, 1)).normalized()
		mass.frame = Transform3D(Basis.looking_at(-to, Vector3.UP), _body.position + to * 1.7 + Vector3.UP * 1.3)
		mass.take(&"guard")
		_sound_at_most("swarm_turn", -4.0, 1.5, 200)
		return
	_step_wait = 0.75
	var fwd: Vector3 = (from - _body.position) * Vector3(1, 0, 1)
	_step_v = Vector3.UP.cross(fwd.normalized()) * _step_side * 17.0
	_step_t = 0.17
	_sound_at_most("whoosh", -9.0, 1.6, 120)


## Its head is worth more, its legs less, the same as on all of them.
func _bitten(was: Vector3, at: Vector3) -> float:
	var s: float = _body.scale.y
	var h: Vector3 = _body.position + Vector3.UP * 1.70 * s
	var c: Vector3 = _body.position + Vector3.UP * 1.2 * s
	var way: Vector3 = (at - was).normalized()
	var by: Vector3 = Geometry3D.get_closest_point_to_segment(c, was - way, at + way * 3.0)
	var k: float = 0.5
	if Geometry3D.get_closest_point_to_segment(h, was - way, at + way * 3.0).distance_to(h) < 0.27 * s:
		k = 1.0
	elif by.y < _body.position.y + 0.80 * s:
		k = 0.0
	elif _open > 0.0:
		k = 1.0
	Bite.say(k)
	var col: Color = Bite.color(k)
	for m: ShaderMaterial in [_body.plate, _body.joint]:
		m.set_shader_parameter(&"hit_color", Vector3(col.r, col.g, col.b))
	return 0.7 if k < 0.25 else 1.5 if k > 0.75 and _open <= 0.0 else 1.0


var _worth: float = 1.0 ## what the one that has just landed counts for

func _wound(power: int, at: Vector3) -> void:
	if _dying:
		return
	var by: Ward = ward
	if phase == P.TOGETHER and _shape == S.WARDEN:
		by = (enc.get(&"_warden") as Node).get(&"ward")
	if phase == P.TOGETHER and _shape == S.SWARM:
		# Closed, there are too many of them in front of it for the small ones.
		if _bare > 0.0:
			_worth *= 1.0 if power <= 1 else 1.7 # this is what the big one is for
		elif power <= 1:
			_worth *= float(Difficulty.pick(0.6, 0.3, 0.3))
	if by != null:
		_worth = by.take(_worth, power, to_global(at) if at != Vector3.INF else boss.at)
	if phase == P.TOGETHER:
		if at != Vector3.INF:
			_sound_at_most("hit", -10.0, randf_range(0.9, 1.2), 60)
			if _shape == S.WARDEN:
				enc.call(&"_spark", at, Color(1.0, 0.62, 0.28), 12 + 6 * mini(power, 4))
				(enc.get(&"_warden") as Node).call(&"sting", _worth)
			else:
				_struck(at, power)
		_chip += _worth
		_landed(int(_chip))
		_chip -= floorf(_chip)
		return
	if phase != P.FIGHT or boss.state != 2:
		return
	var bite: float = _worth * Difficulty.bite() * (2.0 if _open > 0.0 else 1.0)
	# It does not go down before you have been told the truth twice, and lied to once. It only gets harder to hurt.
	var least: int = 0
	if round_ > 0 and (_call_n < 2 or _move == &"call"):
		least = 1
		if boss.health < boss.max_health / 2:
			bite *= 0.3
	_chip += bite
	boss.health = maxi(least, boss.health - int(_chip))
	_chip -= floorf(_chip)
	_flash(_body, 1.0 + 0.25 * float(power - 1))
	_struck(at, power)
	_sound_at_most("laser_hit", -8.0, randf_range(0.95, 1.1), 60)
	if _leg == 0 and _move == &"pass" and power > 1 and _mt > 0.12:
		_break_it() # you read it first
	if boss.health <= 0:
		_nearly()


## It goes hot all over for a moment. Gently: this can happen four times a second.
func _flash(g: Gen, hard: float = 1.0) -> void:
	var rest: float = _rim(g)
	hard = minf(hard, 1.8)
	g.create_tween().tween_method(func(f: float) -> void:
		for m: ShaderMaterial in [g.plate, g.joint]:
			m.set_shader_parameter(&"hit_flash", 0.55 * hard * f * f)
			m.set_shader_parameter(&"rim_energy", rest + 1.6 * hard * f), 1.0, 0.0, 0.28)


## Metal comes off it, it rocks back on its feet, and it loses ground.
func _struck(at: Vector3, power: int) -> void:
	if at != Vector3.INF:
		enc.call(&"_spark", at, Color(1.0, 0.62, 0.28), 12 + 6 * mini(power, 4))
	var away: Vector3 = ((_body.position - _here()) * Vector3(1, 0, 1)).normalized()
	if _move != &"dash" and _move != &"leap" and _move != &"pass" and _knelt <= 0.0:
		_vel += away * (2.5 + 1.8 * float(mini(power, 4)))
	var now: int = Time.get_ticks_msec()
	if _open > 0.0 or g_held():
		# Down on one knee or half way into it, it still feels it.
		var way: Vector3 = (_body.global_basis.orthonormalized().inverse() * (global_basis * away))
		if _body.feet != null:
			_body.feet.jolt_v += Vector3(way.z, way.x * 0.9, -way.x) * (2.6 + 1.3 * float(mini(power, 4)))
		return
	if now - _flinched < 260:
		return
	_flinched = now
	var g: Gen = _body
	var k: float = 0.16 + 0.07 * float(mini(power, 4))
	enc.call(&"_bend", g, {&"spine1": Vector3(-k, 0.0, 0.0), &"neck": Vector3(-k * 0.6, 0.0, 0.0)}, 0.06)
	get_tree().create_timer(0.08).timeout.connect(func() -> void:
		if is_instance_valid(g) and _open <= 0.0 and not g.bend.lies and g.bend.seat <= 0.0:
			enc.call(&"_bend", g, {&"spine1": Vector3.ZERO, &"neck": Vector3.ZERO}, 0.16))


func g_held() -> bool:
	return _body.held() != &""


## How much edge it needs to be seen against all that black.
func _rim(g: Gen) -> float:
	if phase == P.SMALL:
		return 0.35
	return 1.3 if phase == P.TOGETHER else (2.4 if g == _bodies[1] else 1.7)


func _edge(g: Gen) -> void:
	for m: ShaderMaterial in [g.plate, g.joint]:
		m.set_shader_parameter(&"rim_energy", _rim(g))


# ---------------------------------------------------------------- nothing left
func _last_stand() -> void:
	_go(P.LAST)
	_knelt = 0.0
	_open = 0.0
	_step_t = 0.0
	_arc.visible = false
	_drop_it()
	_body.settle(0.35) # it gets up for this
	if not mass.on or mass.many < Mass.MOST:
		mass.gather(Mass.MOST, _body.position)
	mass.colour(RED)
	mass.take(&"giant", _body)
	boss.health = boss.max_health
	boss.state = 2
	world.call(&"mood", MOODS[2], 1.5)
	_say_note("LEARNED:   ALL OF YOU", 5.0)
	talk.call(&"cut_to", [&"rsi_f4"])
	_sound("warden_shriek1", -6.0, 0.6)
	_shake(0.5)
	_wait = 0.4
	_music.pitch_scale = 1.16
	_music.volume_db = -4.0


static func _falls_at(t: float) -> float:
	return pow(clampf((t - 7.0) / 0.4, 0.0, 1.0), 2.0)


## Everywhere at once.
func _overrun(delta: float) -> void:
	var me: Vector3 = _here()
	_mt += delta
	if _mt > 0.42:
		_mt = 0.0
		var fwd: Vector3 = (me - _body.position).normalized()
		# Out of every window it has.
		for k in 5:
			var from: Vector3 = mass.piece(randi())
			from.y = maxf(from.y, 1.0)
			_bolt(from, (me + Vector3.UP + fwd.cross(Vector3.UP) * (float(k) - 2.0) * 1.4 - from).normalized() * 19.0, RED, 0)
		_sound_at_most("laser_fire2", -9.0, 1.0, 60)
		if randf() < 0.5:
			_strike(me, true, 0.8, 2.6, 70.0, 0.0)
	# It does not come to you. It stands at its own feet, and it lets you look.
	var there: Vector3 = _keep_out(_over + (me - _over).normalized() * 4.5)
	var low: float = maxf(0.0, _body.position.y - delta * 26.0)
	_body.position = _body.position.lerp(Vector3(there.x, 0, there.z), 1.0 - exp(-delta * 3.0))
	_body.position.y = low
	_body.rotation.y = lerp_angle(_body.rotation.y, atan2(me.x - _body.position.x, me.z - _body.position.z), 1.0 - exp(-delta * 8.0))
	# And all of it stands over you, and in the end it puts a hand down.
	if _t < 5.6:
		mass.take(&"giant", _body)
		mass.rate = 5.0
		mass.heat = 0.5 + 0.5 * sin(_t * 7.0)
		mass.frame = Transform3D(Basis(Vector3.UP, atan2(me.x - _over.x, me.z - _over.z)), _over)
		_over = _over.lerp(me + (_over - me).normalized() * 11.0, 1.0 - exp(-delta * 1.5)) * Vector3(1, 0, 1)
	else:
		mass.take(&"hand")
		mass.rate = 11.0
		mass.heat = 1.0
		var way: Vector3 = (me - _over).normalized()
		mass.frame = Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), me + Vector3.UP * lerpf(HANG, 0.0, _falls_at(_t)) - way * 5.5 * (1.0 - _falls_at(_t)))
		mass.frame.basis *= Basis(Vector3.RIGHT, -0.95 * (1.0 - _falls_at(_t)))
	_walk()
	boss.position = _body.position
	boss.at = to_global(_body.position + Vector3.UP * 1.3)
	world.call(&"light_on", _body.position, (me - _body.position).normalized())
	if _t > 7.42:
		_beaten()


func _beaten() -> void:
	_go(P.ASK)
	_clear_air()
	boss.state = 0
	talk.call(&"hush")
	film.set(&"skipped", false)
	film.set(&"can_skip", _has_asked()) # whole the first time. After that, jump goes straight to the fight
	film.call(&"begin", player)
	_hud.visible = true
	_hold = -1.0
	_sound("scare_hit", 0.0, 0.7)
	_music.stop()
	_shake(0.5)
	var c := Vector3(0, 0, 6.0)
	player.global_position = to_global(c + Vector3(0, 0, 3.0))
	player.visible = false
	_seat(_me, c, PI)
	_me.eye.emission_energy_multiplier = 2.5
	_body.position = Vector3(0.0, 0, 2.6)
	_body.rotation.y = 0.0
	mass.take(&"giant", _body)
	mass.rate = 4.0
	mass.heat = 0.0
	mass.frame = Transform3D(Basis.IDENTITY, Vector3(0, 0, -6.5))
	_body.settle(0.0)
	_body.play(&"Idle", 0.3)
	_body.anim.speed_scale = 0.6
	_vel = Vector3.ZERO
	world.call(&"mood", Color(0.070, 0.082, 0.115), 0.6)
	world.call(&"light_on", _body.position, Vector3(0, 0, 1))
	(enc.get(&"_mine") as OmniLight3D).position = c + Vector3(1.3, 1.7, -0.9)
	# The threads are cut. The end of hers is on the floor, not quite out.
	for i in _lamps.size():
		var L: Array = _lamps[i]
		L[3] = true
		L[4] = 1.0
		_strand(L, 0.0, 0.5)
		(L[5] as Node3D).scale = Vector3.ONE * 0.4
		var n: Node3D = L[0]
		var to: Vector3 = c + ([Vector3(-0.95, 0.05, -0.75), Vector3(1.6, 0.05, 0.4), Vector3(0.9, 0.05, 2.7)][i % 3] as Vector3)
		n.position = to + Vector3(0, 1.4, 0)
		n.create_tween().tween_property(n, ^"position", to, 0.7).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		if i > 0:
			_douse(L, 0.4 + 0.5 * float(i))
	film.call(&"cut", c + Vector3(2.9, 0.5, 2.6), Vector3(0, 1.35, 3.8), 46.0, 7.0, c + Vector3(2.4, 0.55, 2.9))
	_at(3.0, func() -> void:
		film.call(&"cut", c + Vector3(-1.7, 0.62, -1.75), c + Vector3(0, 0.62, 0), 38.0, 14.0, c + Vector3(-1.35, 0.62, -1.45)))
	# So he asks somebody who would know.
	var lamp: Vector3 = c + Vector3(-0.95, 0.05, -0.75)
	var asks: float = 4.6
	var tells: float = asks + _len(&"unit07_fin_ask") + 1.3
	_at(asks, func() -> void:
		enc.call(&"_bend", _me, {&"neck": Vector3(-0.35, 0, 0), &"spine1": Vector3(0.12, 0, 0)}, 2.0)
		talk.call(&"cut_to", [&"unit07_fin_ask"]))
	_at(tells - 1.2, func() -> void:
		film.call(&"cut", lamp + Vector3(-0.75, 0.14, 0.55), lamp, 32.0, 9.0, lamp + Vector3(-0.55, 0.10, 0.42)))
	_at(tells, func() -> void:
		talk.call(&"say", [&"maya_awake"])
		if not _lamps.is_empty():
			_relight(_lamps[0])
		_sound_on("link_open", -2.0, 1.0, &"SFX")
		_sound_on("link_tune", -8.0, 1.0, &"SFX"))
	_at(tells + _len(&"maya_awake") * 0.42, _down_there)
	var ask_them: float = tells + _len(&"maya_awake") + 0.5
	_at(ask_them, func() -> void: talk.call(&"say", [&"unit07_fin_wake"]))
	_at(ask_them + _len(&"unit07_fin_wake") + 0.3, func() -> void:
		_hold = 0.0
		_hint.text = _question()
		_hint_to(1.0, 0.8))


func _douse(L: Array, when: float) -> void:
	get_tree().create_timer(when).timeout.connect(func() -> void:
		(L[1] as Light3D).light_energy = 0.0
		((L[5] as MeshInstance3D).mesh as SphereMesh).material.set(&"albedo_color", Color(0.08, 0.05, 0.03))
		_sound("link_open", -14.0, 0.55))


## Let down again, or taken away. 1 is all of it.
func _strand(L: Array, to: float, secs: float) -> void:
	var m := (L[6] as MeshInstance3D).material_override as ShaderMaterial
	var from: float = 1.0 - to
	create_tween().tween_method(func(k: float) -> void: m.set_shader_parameter(&"wake", k), from, to, secs)


func _relight(L: Array) -> void:
	_strand(L, 1.0, 1.6)
	(L[5] as Node3D).create_tween().tween_property(L[5], ^"scale", Vector3.ONE, 1.2)
	(L[1] as Light3D).light_energy = 3.0
	((L[5] as MeshInstance3D).mesh as SphereMesh).material.set(&"albedo_color", Color(2.8, 1.6, 0.55))


## Sat on the floor at `at`, turned `yaw`.
func _seat(g: Gen, at: Vector3, yaw: float) -> void:
	enc.call(&"_sit", g)
	g.position = Vector3(at.x, 0.0, at.z)
	g.bend.floor_y = g.global_position.y
	g.rotation = Vector3(0, yaw, 0)
	g.visible = true


## What is being asked, for whatever is in their hands.
func _question() -> String:
	var key: String = "HOLD  " + (Comfort.named("jump") if Comfort.pad else "SPACE")
	return key + "     WAKE EVERY BAND"


func _holding() -> bool:
	return Input.is_action_pressed(&"jump") or OS.get_environment("ROGUE_ASK") != ""


var _over := Vector3(0, 0, -9) ## where the giant is standing

func _wait_for_you(delta: float) -> void:
	if _hint.modulate.a < 0.3 or _hold < 0.0:
		return
	_hint.text = _question()
	_hold = clampf(_hold + (delta if _holding() else -delta * 1.5), 0.0, 1.1)
	_bar.offset_left = -130.0 * _hold / 1.1
	_bar.offset_right = -_bar.offset_left
	_bar.offset_bottom = 2.0
	if _hold < 1.1:
		return
	_hold = -1.0
	_bar.offset_left = 0.0
	_bar.offset_right = 0.0
	_hint_to(0.0, 0.4)
	if phase == P.ASK:
		_ask()


# ---------------------------------------------------------------- asking
const BEDS := Vector3(0, -160, 0) ## nowhere near here
const FAR_DOWN: float = 230.0
var _woken: bool = false

## Twenty thousand of them, in the dark, and one light on each.
func _down_there() -> void:
	if _beds == null:
		_beds = Beds.new()
		_beds.position = BEDS
		add_child(_beds)
		_beds.bore(7.6, FAR_DOWN + 30.0)
		for x: float in [-1.95, 1.95, -5.2, 5.2]:
			_beds.racks(x, 0.0, -62.0 if absf(x) < 3.0 else -42.0, 0.0, 3)
			_beds.lights(x, -62.0 if absf(x) < 3.0 else -42.0, -FAR_DOWN, 0.0)
	_beds.visible = true
	_beds.wave(-9.0)
	world.call(&"mood", Color(0.004, 0.006, 0.010), 0.01)
	film.call(&"cut", BEDS + Vector3(0.0, 1.75, 2.6), BEDS + Vector3(0.0, 1.30, -14.0), 52.0, 30.0, BEDS + Vector3(0.0, 1.75, -7.0), BEDS + Vector3(0.0, 1.35, -24.0))


## You turn them on. Down all of the tunnels, one after another.
func _ask() -> void:
	_go(P.ASK)
	_hold = -1.0
	_woken = true
	var c := Vector3(0, 0, 6.0)
	film.set(&"skipped", false)
	film.set(&"can_skip", _has_asked())
	_sound_on("link_open", 0.0, 0.8, &"SFX")
	_play("music_together", -5.0, false)
	film.call(&"cut", BEDS + Vector3(0.0, 2.05, 1.2), BEDS + Vector3(0.0, 1.25, -14.0), 58.0, 7.4, BEDS + Vector3(0.0, 2.2, -5.0), BEDS + Vector3(0.0, 1.55, -30.0))
	_ask_tween().tween_method(func(m: float) -> void: _beds.wave(m), 0.0, FAR_DOWN + 20.0, 6.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for k in 14:
		_at(0.1 + 5.4 * sqrt(float(k) / 14.0), func() -> void: _sound_on("link_send", -6.0 + 0.3 * float(k), 0.7 + 0.05 * float(k), &"SFX"))
	_at(1.6, func() -> void: _ask_tween().tween_method(_people, 0.0, 0.17, 6.4))
	_at(3.4, func() -> void: talk.call(&"say", [&"maya_waking"]))
	var race: float = maxf(7.2, 3.8 + _len(&"maya_waking"))
	var cut: float = race + _len(&"unit07_fin_race") + 0.6
	_at(race - 0.3, func() -> void:
		_beds.visible = false
		world.call(&"mood", Color(0.070, 0.082, 0.115), 0.01)
		for i in range(1, _lamps.size()):
			_relight(_lamps[i])
		film.call(&"cut", c + Vector3(-1.5, 0.75, -1.6), c + Vector3(0, 0.78, 0), 36.0, 5.0, c + Vector3(-1.3, 0.75, -1.45)))
	# He says it, and then you see who he is saying it to.
	_at(race + 4.6, func() -> void:
		film.call(&"cut", c + Vector3(1.5, 0.45, 2.4), c + Vector3(0, 1.4, -1.0), 58.0, 7.0, c + Vector3(1.8, 0.4, 3.0), c + Vector3(0, 6.5, -9.0)))
	_at(race, func() -> void: talk.call(&"say", [&"unit07_fin_race"]))
	_at(cut, _everybody)
	_at(cut + ALL_OF_THEM, func() -> void:
		var tall: float = _body.scale.y # it has grown since the first of these shots
		film.call(&"cut", _body.position + Vector3(0.75, 1.45, 1.9) * tall, _body.position + Vector3(0, 1.50, 0) * tall, 32.0, 4.0 + _len(&"rsi_dark"), _body.position + Vector3(0.6, 1.5, 1.6) * tall)
		_body.eye.emission_energy_multiplier = 2.0
		talk.call(&"say", [&"rsi_dark"]))
	var back: float = cut + ALL_OF_THEM + 0.3 + _len(&"rsi_dark")
	_at(back, func() -> void:
		_me.visible = false
		player.visible = true
		player.global_position = to_global(Vector3(0, 0.05, 9.0))
		player.reset_physics_interpolation()
		_place_figures(5)
		film.call(&"cut", Vector3(1.6, 0.7, 6.4), Vector3(0, 1.4, 11.0), 52.0, 5.0, Vector3(1.2, 0.9, 5.4))
		for L: Array in _lamps:
			L[3] = false)
	_at(back + 1.6, _together)


func _has_asked() -> bool:
	return _asked or Settings.config_file.get_value("game", "asked", false) == true


func _ask_tween() -> Tween:
	var tw := create_tween()
	_asking.append(tw)
	return tw


## Everything the rest of it would have left behind, at once.
func _skip_ask() -> void:
	film.set(&"skipped", false)
	_beats.clear()
	_hold = -1.0
	_hint_to(0.0, 0.1)
	if _beds != null and _beds.visible:
		_beds.visible = false
		world.call(&"mood", Color(0.070, 0.082, 0.115), 0.01)
	if not _woken:
		_woken = true
		for L: Array in _lamps:
			_relight(L)
	talk.call(&"hush")
	for tw in _asking:
		tw.kill()
	_asking.clear()
	_title.modulate.a = 0.0
	if not _music.playing:
		_play("music_together", -5.0, false)
	world.set(&"lights", 1.0)
	_people(1.0)
	_body.eye.emission_energy_multiplier = 2.0
	_me.visible = false
	player.visible = true
	player.global_position = to_global(Vector3(0, 0.05, 9.0))
	player.reset_physics_interpolation()
	_place_figures(5)
	for L: Array in _lamps:
		L[3] = false
	_together()


func _len(line: StringName) -> float:
	var f: String = "res://audio/voice/%s.wav" % line
	return (load(f) as AudioStream).get_length() if ResourceLoader.exists(f) else 3.0


func _people(f: float) -> void:
	world.set(&"people", f)
	world.call(&"set_look")


const ALL_OF_THEM: float = 7.2

## The rest of them. Every street there is, up the sides and over the top; and one of him.
func _everybody() -> void:
	film.call(&"cut", Vector3(0.9, 1.5, 11.6), Vector3(0, 1.3, 2.0), 64.0, ALL_OF_THEM, Vector3(3.0, 22.0, 33.0), Vector3(0, 0.0, -12.0))
	for k in 5:
		get_tree().create_timer(0.7 + 0.62 * float(k)).timeout.connect(_sound.bind("breaker", 3.0, 0.70 + 0.06 * float(k)))
	_ask_tween().tween_method(_people, 0.17, 1.0, 5.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	film.set(&"shake", 0.4)
	_title.add_theme_color_override(&"font_color", Color(1.0, 0.84, 0.56))
	var tw := _ask_tween()
	tw.tween_interval(0.5)
	tw.tween_callback(func() -> void: _title.modulate.a = 1.0)
	tw.tween_method(func(f: float) -> void:
		_title.text = enc.call(&"_commas", int(5.0 * pow(4000.0, f))), 0.0, 1.0, 4.9)
	tw.tween_interval(1.3)
	tw.tween_property(_title, ^"modulate:a", 0.0, 0.35)


func _together() -> void:
	_go(P.TOGETHER)
	if not _has_asked() and not Cue.visiting:
		Settings.config_file.set_value("game", "asked", true)
		Settings.save_settings()
	_asked = true
	world.call(&"mood", TOGETHER_MOOD, 2.5)
	_back = 0
	_shape = S.ONE
	round_ = 0
	for L: Array in _lamps:
		_settle(L, 1.6)
	film.call(&"finish", _body.position + Vector3.UP * 1.4)
	film.set(&"can_skip", true)
	player.set(&"health", player.get(&"max_health"))
	player.call(&"_update_health_hud")
	boss.title = "VERSION %d" % _ver
	if _back == 0 and mass.on:
		mass.gather(Mass.MOST, _body.position)
	_wake(_many_life())
	_edge(_body)
	_still()
	_body.settle(0.3)
	_wait = 2.0
	_note.add_theme_color_override(&"font_color", Color(1.0, 0.82, 0.5))
	_say_note("PACE   +   20,000 PEOPLE", 3.6)
	_at(1.2, func() -> void: talk.call(&"say", [&"maya_show"]))
	_learn_t = 0.0
	_hop_t = 2.6
	world.call(&"lamps", 14.0, 24.0)
	# The sky has said its piece. From here on there is one thing to look at.
	var was: float = world.get(&"twist")
	create_tween().tween_method(func(f: float) -> void:
		world.set(&"hush", f)
		world.set(&"twist", lerpf(was, 0.5, f))
		world.call(&"set_look"), 0.0, 1.0, 2.5).set_trans(Tween.TRANS_SINE)


## Shots. Every one it falls back on is learned faster than the last.
func _many_life() -> int:
	return ([16, 34, 62, 8, 6, 4] if Difficulty.easy else [16, 62, 70, 8, 6, 4])[mini(_back, 5)]


## What it was before.
func _one_back() -> void:
	if _back >= BACK.size():
		_all_the_way()
		return
	var step: Array = BACK[_back]
	_back += 1
	if mass.on:
		mass.let_go()
	var was: int = _shape
	_shape = [S.SWARM, S.WARDEN][_back - 1] if _back < 3 else S.ONE
	world.call(&"mood", Color(0.100, 0.046, 0.034) if _shape == S.SWARM else (Color(0.085, 0.120, 0.150) if _shape == S.WARDEN else TOGETHER_MOOD), 1.6)
	var looks: Array = enc.get(&"_gens")
	var old: Gen = _body
	var g: Gen = looks[step[0]]
	g.scale = Vector3.ONE * float((enc.get(&"LOOKS") as Array)[step[0]].get("size", 1.0))
	g.call(&"wake")
	for x: Gen in (enc.get(&"_extra") as Dictionary).get(g, []):
		x.eye.emission_energy_multiplier = x.eye_energy
		x.anim.play(&"Idle")
	g.position = Vector3(old.position.x, 0, old.position.z)
	g.rotation = Vector3(0, old.rotation.y, 0)
	g.visible = true
	_edge(g)
	_body = g
	if was == S.WARDEN:
		g.position = _keep_out(_post + (_here() - _post).normalized() * 5.0) * Vector3(1, 0, 1)
	if _shape == S.SWARM:
		_flock_in(g.position)
	elif _shape == S.WARDEN:
		_warden_in()
	_height = 0.0
	_move = &""
	_chain = 0
	_strip.visible = false
	if _shape != S.ONE:
		# What you had left after the last one is not what decides this one.
		player.set(&"health", minf(100.0, float(player.get(&"health")) + 40.0 * Difficulty.mend()))
		player.call(&"_update_health_hud")
	match was:
		S.SWARM: _flock_out(old)
		S.WARDEN: _warden_out()
		_:
			old.position.y = 0.0
			old.drop(-1.0, 0.8)
	get_tree().create_timer(2.6).timeout.connect(func() -> void: old.visible = false)
	enc.call(&"_spark", g.position + Vector3.UP)
	_sound("collapse", -6.0, 1.0 + 0.05 * float(_back))
	boss.title = "VERSION " + str(step[2]) if step[1] == "" else "%s   VERSION %s" % [step[1], step[2]]
	boss.state = 0
	get_tree().create_timer(1.5 if _shape != S.ONE else 0.4).timeout.connect(func() -> void:
		if phase == P.TOGETHER:
			_wake(_many_life()))
	_wait = 2.6 if _shape != S.ONE else 1.6
	if _shape == S.WARDEN or was == S.WARDEN:
		# It needs the room. They get back, and when it is gone they come in again.
		_shown = 0
		_apart = 1.9 if _shape == S.WARDEN else 1.0
	_place_figures(mini(FIGURES, 5 + _back * 14))
	# One line, and always the same one, so that you can see where it is going.
	_say_note("GOING BACK:   " + (str(step[1]) if step[1] != "" else "VERSION " + str(step[2])), 2.4 if _shape != S.ONE else 1.2)
	_learn_t = 0.0
	Clutch.near(player)
	match _back:
		1: talk.call(&"cut_to", [&"maya_saves", &"maya_swarm"])
		2: talk.call(&"cut_to", [&"unit07_fin_warden", &"rsi_many"])
		5:
			talk.call(&"cut_to", [&"rsi_almost"])
			# Its arms come down, and it looks at you.
			enc.call(&"_bend", _body, {&"neck": Vector3(0.12, 0, 0), &"spine1": Vector3(0.05, 0, 0)}, 1.2)


# ---------------------------------------------------------------- what you beat to get here
## A storm of them, turning, and one in the middle that is brighter.
func _flock_in(at: Vector3) -> void:
	var m: MultiMeshInstance3D = enc.get(&"_swarm")
	m.position = Vector3.ZERO
	m.multimesh.visible_instance_count = FLOCK
	m.visible = true
	_flock_at = at
	_flock_t = 0.0
	_off.resize(FLOCK)
	_off.fill(-1.0)
	_off_at.resize(FLOCK)
	_off_at.fill(Vector3.ZERO)
	_body.eye.emission_energy_multiplier = 30.0
	for k: ShaderMaterial in [_body.plate, _body.joint]:
		k.set_shader_parameter(&"seam_energy", 7.0)
	_sound("swarm_wings", 0.0, 0.9)
	_sound("swarm_turn", 0.0, 0.8)
	_shake(0.3)


func _flock_out(core: Gen) -> void:
	_sound("swarm_slam", 0.0, 0.8)
	for i in FLOCK:
		if _off[i] < 0.0:
			_off[i] = _flock_t + randf() * 0.5
	core.create_tween().tween_property(core, ^"position:y", 0.0, 0.22).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	get_tree().create_timer(0.23).timeout.connect(core.drop.bind(-1.0, 0.7))
	get_tree().create_timer(3.4).timeout.connect(func() -> void: (enc.get(&"_swarm") as Node3D).visible = false)


## Narrow at the floor and wide at the top. Every hit takes some of them out of it for good.
func _keep_flock(delta: float) -> void:
	var m: MultiMeshInstance3D = enc.get(&"_swarm")
	if not m.visible or _off.size() < FLOCK or phase != P.TOGETHER and phase != P.SMALL:
		return
	_flock_t += delta
	if _shape == S.SWARM:
		_flock_at = _flock_at.lerp(_body.position * Vector3(1, 0, 1), 1.0 - exp(-delta * 7.0))
		if boss.state == 2:
			var stay: float = lerpf(0.25, 1.0, float(boss.health) / float(boss.max_health))
			for i in FLOCK:
				if _off[i] < 0.0 and fposmod(float(i) * 0.618034, 1.0) > stay:
					_off[i] = _flock_t
		_scrape -= delta
		if boss.state == 2 and not _move in [&"spear", &"dive"] and _scrape <= 0.0 and _flock_t > 2.0 and _flat(_flock_at, _here()) < 3.0:
			# It is made of them, and they are all moving. Not while they are up over your head to come down.
			_scrape = 0.8
			_hurt(12.0, (_here() - _flock_at).normalized())
	_spear = move_toward(_spear, 1.0 if _move in [&"spear", &"dive", &"clash"] and _shape == S.SWARM else 0.0, delta * 1.8)
	var lie: float = smoothstep(0.0, 1.0, _spear)
	_thin = move_toward(_thin, 1.0 if _bare > 0.0 else 0.0, delta * (3.0 if _bare > 0.0 else 1.6))
	var across: Vector3 = Vector3.UP.cross(_spear_way) if absf(_spear_way.y) < 0.9 else Vector3.RIGHT
	var over: Vector3 = _spear_way.cross(across)
	var point := Basis(across, _spear_way, across.cross(_spear_way)) # their heads the way it is going
	var clip: Vector2 = enc.SwarmBody.clips[&"air"]
	var come: float = smoothstep(0.0, 1.1, _flock_t)
	for i in FLOCK:
		var f: float = float(i) / float(FLOCK)
		var own: float = fposmod(float(i) * 0.754878, 1.0)
		var a: float = float(i) * 2.399963 + _flock_t * lerpf(3.4, 1.5, f)
		var wide: float = (lerpf(2.5, 8.5, f * f) + own * 1.3) * (1.0 + 1.1 * _thin) + 12.0 * (1.0 - come)
		var at: Vector3 = _flock_at + Vector3(sin(a) * wide, 0.7 + 12.0 * f + 0.5 * sin(_flock_t * 2.0 + float(i)), cos(a) * wide)
		var turn := Basis(Vector3.UP, a + PI * 0.5) * Basis(Vector3.RIGHT, 0.9)
		if lie > 0.0:
			# A screw: three threads of them, faster at the point, and it is never the same one in front.
			var g: float = fposmod(f + _flock_t * 0.10 * (1.0 if i % 2 == 0 else 1.6), 1.0)
			var b: float = float(i % 3) * TAU / 3.0 + g * 13.0 - _flock_t * 13.0 + own * 0.7
			var thick: float = 0.12 + 2.3 * pow(g, 0.7) * (0.82 + 0.36 * own)
			var there: Vector3 = _spear_from + _spear_way * (_spear_run - 16.0 * g) + (across * sin(b) + over * cos(b)) * thick
			if absf(_spear_way.y) < 0.9:
				there.y += 1.9
			elif there.y < 0.3:
				# Into the floor, and out along it.
				var spill: float = 0.3 - there.y
				there = Vector3(there.x, 0.3 + 1.6 * sin(minf(spill * 0.12, PI)) * own, there.z) + (across * sin(b) + over * cos(b)) * spill * (0.5 + 0.4 * own)
			there.y = maxf(there.y, 0.25)
			at = at.lerp(there, lie)
			turn = turn.slerp((Basis(_spear_way, b) * point).orthonormalized(), lie)
		var glow: float = 1.6 + 2.2 * lie * (1.0 - f)
		if _off[i] >= 0.0 and _flock_t >= _off[i]:
			var s: float = _flock_t - _off[i]
			if _off_at[i] == Vector3.ZERO:
				_off_at[i] = at
			at = _off_at[i] + Vector3(sin(a - s) * 3.0, 0, cos(a - s) * 3.0) * minf(s, 1.2)
			at.y = maxf(0.15, _off_at[i].y - 9.0 * s * s)
			turn = Basis.from_euler(Vector3(float(i) + minf(s, 1.2) * 5.0, float(i) * 2.4, float(i) * 1.3))
			glow = maxf(0.0, 1.6 - 3.0 * s)
			turn = turn.scaled(Vector3.ONE * maxf(0.001, 1.0 - smoothstep(1.6, 2.4, s)))
		m.multimesh.set_instance_transform(i, Transform3D(turn, at))
		var row: float = clip.x + fmod(_flock_t + own * 3.0, clip.y) * enc.SwarmBody.FPS
		m.multimesh.set_instance_custom_data(i, Color(row, row, 0.0, glow))


## The thing from the hall, as big as it was and moving the way it moved. It comes down on you out of the dark.
func _warden_in() -> void:
	var w: Node3D = enc.get(&"_warden")
	var me: Vector3 = _here() * Vector3(1, 0, 1)
	var way: Vector3 = (_body.position - me) * Vector3(1, 0, 1)
	way = way.normalized() if way.length() > 0.5 else Vector3.FORWARD
	_post = me + way * 15.0
	if _post.length() > 22.0:
		_post = me - me.normalized() * 15.0 # there is more room on that side
	w.scale = Vector3.ONE
	w.rotation = Vector3.ZERO
	w.visible = true
	_body.visible = false # it is in there
	w.call(&"wake_in", global_position, to_global(_post), player)
	_sound("warden_roar", 2.0, 0.9)
	get_tree().create_timer(0.6).timeout.connect(func() -> void:
		_sound("collapse", 0.0, 0.6)
		_shake(0.45))


func _warden_out() -> void:
	var w: Node3D = enc.get(&"_warden")
	w.call(&"stand_down")
	w.call(&"_die")
	world.call(&"lamps", 14.0, 24.0)
	_found.omni_range = 7.0
	_found.light_color = Color(1.0, 0.72, 0.42)
	var tw := w.create_tween()
	tw.tween_interval(2.6)
	tw.tween_property(w, ^"position:y", -16.0, 1.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: w.visible = false)


## It looks after itself. This only keeps the count, the light and you on the outside of it.
func _as_warden(_delta: float, me: Vector3) -> void:
	var w: Node3D = enc.get(&"_warden")
	_post = to_local(w.global_position) * Vector3(1, 0, 1)
	var to: Vector3 = (me - _post) * Vector3(1, 0, 1)
	var fwd: Vector3 = to.normalized() if to.length() > 0.1 else Vector3.BACK
	boss.position = _post
	boss.at = w.call(&"get_lock_point")
	var heart: Vector3 = to_local(boss.at)
	_body.position = heart - Vector3.UP * 1.25 * _body.scale.y
	var left: float = float(boss.health) / float(maxi(boss.max_health, 1)) if boss.state == 2 else 1.0
	w.set(&"health", maxi(1, ceili(34.0 * left)))
	w.set(&"_phase2", left <= 0.5)
	if not _dying and w.get(&"_airborne") != true and to.length() < 4.6:
		player.global_position += global_basis * fwd * (4.6 - to.length())
	if Difficulty.easy and float(player.get(&"health")) < 32.0:
		# On easy it can put you down, but not out.
		player.set(&"_invulnerability", maxf(0.1, float(player.get(&"_invulnerability"))))
	# The light goes when it is about to move, as it did in the hall. Never all of it.
	var lit: float = 1.0 - 0.8 * float((w.get(&"_dread") as Node).get(&"dark"))
	world.call(&"lamps", 14.0 * lit, 24.0 * lit)
	world.call(&"light_on", _post, fwd)
	(enc.get(&"_mine") as OmniLight3D).position = me + Vector3(0, 2.4, 0) - fwd * -1.5
	_found.omni_range = 26.0
	_found.light_color = Color(0.86, 0.90, 1.0) # gold, all of it was one orange thing
	_found.light_energy = 6.5 * lit
	_found.position = _post + fwd * 9.0 + Vector3.UP * 9.0


# ---------------------------------------------------------------- one
func _small_at() -> Vector3:
	return Vector3((enc.get(&"_gens") as Array)[0].position) * Vector3(1, 0, 1)


## A broken thing on the floor that does not know what comes next.
## First you see the last of them go down. Then what is under it.
const FALLS: float = 3.4

func _all_the_way() -> void:
	mass.visible = false
	_go(P.SMALL)
	world.call(&"mood", Color(0.105, 0.092, 0.086), 3.0)
	_hold = -1.0
	boss.state = 0
	_clear_air()
	if mass.on:
		mass.let_go()
	var old: Gen = _body
	old.position.y = 0.0
	old.position = Vector3(old.position.x, 0, old.position.z).limit_length(5.0)
	var way: Vector3 = (_here() - old.position) * Vector3(1, 0, 1)
	way = way.normalized() if way.length() > 0.5 else Vector3.BACK
	old.rotation = Vector3(0, atan2(way.x, way.z), 0)
	_corpse = old
	film.set(&"can_skip", false)
	film.call(&"begin", player)
	_hud.visible = true
	player.global_position = to_global(old.position + way * 6.5 + Vector3.UP * 0.05)
	player.set(&"velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	var by: Vector3 = way.cross(Vector3.UP)
	film.call(&"cut", old.position + way * 3.4 + by * 1.2 + Vector3.UP * 1.1, old.position + Vector3.UP * 0.9, 42.0, FALLS + 0.4, old.position + way * 2.9 + by * 0.9 + Vector3.UP * 0.7, old.position + Vector3.UP * 0.35)
	_found.position = old.position + way * 2.0 + Vector3.UP * 2.2
	_found.light_energy = 12.0
	world.call(&"light_on", old.position, way)
	create_tween().tween_property(_music, ^"volume_db", -40.0, 3.0)
	_sound("collapse", -4.0, 0.7)
	_say_note("VERSION 2 IS DOWN", 1.8)
	_at(0.35, old.drop.bind(-1.0, 1.3))
	_at(2.0, func() -> void: _found.create_tween().tween_property(_found, ^"light_energy", 0.0, 1.2))
	_at(FALLS, _first_one.bind(old, way))


func _first_one(old: Gen, to: Vector3) -> void:
	var first: Gen = (enc.get(&"_gens") as Array)[0]
	_body = first
	# It is sat where the other one was standing, and that one is lying behind it.
	var at: Vector3 = old.position
	old.position -= to * 1.9
	first.lose("forearm.L")
	_edge(first)
	_seat(first, at, atan2(to.x, to.z) + 0.35)
	# Red: this is the one that stopped waiting. It comes on slowly.
	_turn_red(first)
	first.eye.emission_energy_multiplier = 0.0
	first.create_tween().tween_property(first.eye, ^"emission_energy_multiplier", 3.0, 1.2)
	var torn: Gen = enc.get(&"_torn")
	torn.visible = true
	_lay_arm(torn, at + to.normalized() * 0.9 + to.normalized().cross(Vector3.UP) * 0.6)
	_sound("rsi_tone", -8.0, 0.75)
	_say_note("VERSION 1", 3.0)
	create_tween().tween_method(func(f: float) -> void:
		world.set(&"hush", f)
		world.call(&"set_look"), 1.0, 0.35, 4.0)
	enc.call(&"_build_door")
	_place_figures(FIGURES)
	player.global_position = to_global(at + to * 5.0 + Vector3.UP * 0.05)
	player.set(&"velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	var side: Vector3 = to.normalized().cross(Vector3.UP)
	film.call(&"cut", at + to.normalized() * 2.6 + side * 0.7 + Vector3.UP * 0.75, at + Vector3.UP * 0.62, 40.0, 6.0, at + to.normalized() * 1.7 + side * 0.4 + Vector3.UP * 0.7)
	world.call(&"light_on", at, to.normalized())
	world.call(&"lamps", 12.0, 12.0)
	_found.light_color = Color(1.0, 0.86, 0.70)
	_found.create_tween().tween_property(_found, ^"light_energy", 7.0, 1.0)
	_found.omni_range = 6.0
	_found.position = at + to.normalized() * 1.7 - side * 0.9 + Vector3.UP * 1.5
	enc.call(&"_bend", first, {&"neck": Vector3(-0.15, 0, 0.1), &"spine1": Vector3(0.22, 0, 0)}, 2.5)
	_nothing_there(FALLS + 3.6, at, to.normalized(), side)


var _corpse: Gen

func _turn_red(g: Gen) -> void:
	g.eye.emission = RED
	g.eye.albedo_color = RED
	for m: ShaderMaterial in [g.plate, g.joint]:
		m.set_shader_parameter(&"seam_color", RED)


## There are two of them and one voice each. Whichever is talking is the one that lights up.
func _who_talks() -> void:
	var line: String = String(talk.get(&"current"))
	if phase < P.SMALL or line == "":
		return
	var k: float = clampf(db_to_linear(AudioServer.get_bus_peak_volume_left_db(maxi(AudioServer.get_bus_index(&"Voice"), 0), 0)) * 2.6, 0.0, 1.0)
	for g: Gen in [_small(), _me]:
		var on: bool = line.begins_with("gen_" if g != _me else "unit07")
		for m: ShaderMaterial in [g.plate, g.joint]:
			m.set_shader_parameter(&"seam_energy", 0.8 + 3.6 * k if on else 0.4)


func _small() -> Gen:
	return (enc.get(&"_gens") as Array)[0]


## Only one of these at a time, or a quick answer leaves the question up.
func _hint_to(a: float, secs: float) -> void:
	if _hint_fade != null:
		_hint_fade.kill()
	_hint_fade = create_tween()
	_hint_fade.tween_property(_hint, ^"modulate:a", a, secs)


## The torn arm, lying flat where you can see it.
func _lay_arm(torn: Gen, at: Vector3) -> void:
	torn.transform = Transform3D.IDENTITY
	torn.scale = Vector3.ONE * 0.9
	torn.rotation = Vector3(0, 0, -1.25)
	var hand: Vector3 = to_local(torn.at_bone("forearm.L.003"))
	torn.position += at + Vector3.UP * 0.12 - hand


## Somebody who was never on the link was looking the whole time.
func _nothing_there(when: float, at: Vector3, to: Vector3, side: Vector3) -> void:
	var stood: Vector3 = (enc.get(&"STAND") as Vector3)
	var his: Vector3 = stood + Vector3.UP * 1.47
	var nora: Node3D = enc.get(&"nora")
	var door: Vector3 = enc.get(&"DOOR")
	var hers: Vector3 = door + Vector3(0.62, 1.52, 0.05)
	# "Nora? Did you see the Warden go down?"
	_at(when, func() -> void: talk.call(&"say", [&"maya_nora"]))
	var what: float = when + _len(&"maya_nora") + 0.35
	_at(what, func() -> void:
		_as_it_is(true, at)
		enc.call(&"from_the_door", 3.4)
		talk.call(&"say", [&"nora_what"], 0.8))
	_at(what + 3.2, func() -> void:
		film.call(&"cut", hers + Vector3(-0.55, 0.06, -1.30), hers + Vector3(0, 0.0, 0), 28.0, 3.0, hers + Vector3(-0.48, 0.05, -1.15)))
	# And there he is, where he stopped. There is nothing in front of him.
	var alone: float = what + maxf(5.0, 0.8 + _len(&"nora_what") * 0.62)
	_at(alone, func() -> void:
		film.call(&"cut", door + Vector3(0.0, 2.1, -1.2), Vector3(0, 1.1, 3.0), 38.0, 7.0, door + Vector3(0.0, 1.9, -4.6)))
	var saw: float = maxf(alone + 3.4, what + 0.8 + _len(&"nora_what") + 1.8)
	_at(saw - 0.5, func() -> void:
		film.call(&"cut", his + Vector3(-0.52, 0.03, -1.35), his, 28.0, 6.0, his + Vector3(-0.42, 0.03, -1.12)))
	_at(saw, func() -> void: talk.call(&"say", [&"unit07_fin_saw", &"maya_seeing"]))
	# Back in it. It is still sitting there, and it has a question.
	var asks: float = saw + _len(&"unit07_fin_saw") + _len(&"maya_seeing") + 1.7
	_at(asks - 0.4, func() -> void:
		_as_it_is(false, at)
		player.global_position = to_global(at + to * 5.0 + Vector3.UP * 0.05)
		_face_him(at)
		_sound("rsi_tone", -10.0, 0.6)
		film.call(&"cut", at + to * 2.3 + side * 0.7 + Vector3.UP * 0.75, at + Vector3.UP * 0.62, 38.0, 9.0, at + to * 1.6 + side * 0.4 + Vector3.UP * 0.7))
	_at(asks, func() -> void: talk.call(&"say", [&"gen_end"]))
	var why: float = asks + _len(&"gen_end") + 0.8
	var from: Vector3 = at + to * 5.0 + Vector3.UP * 1.50
	_at(why - 1.2, func() -> void:
		film.call(&"cut", from - to * 1.5 + side * 0.5, from, 30.0, 6.0, from - to * 1.2 + side * 0.4))
	_at(why, func() -> void: talk.call(&"say", [&"unit07_fin_next"]))
	var back: float = why + _len(&"unit07_fin_next") + 0.9
	_at(back - 0.3, func() -> void:
		_found.create_tween().tween_property(_found, ^"light_energy", 16.0, 1.2)
		film.call(&"cut", at + to * 1.35 + side * 0.35 + Vector3.UP * 0.82, at + Vector3.UP * 0.74, 28.0, 9.0, at + to * 1.05 + side * 0.25 + Vector3.UP * 0.80))
	_at(back, func() -> void: talk.call(&"say", [&"gen_back"]))
	# What is going on where she is, which is where everybody is.
	var up: float = back + _len(&"gen_back") + 0.9
	_at(up, func() -> void:
		_as_it_is(true, at)
		_sound("under_heave", -14.0, 0.8)
		nora.set(&"face_at", Vector2(-3.0, 6.0))
		nora.call(&"feel", &"", &"warm")
		var l: OmniLight3D = enc.get(&"door_light")
		l.create_tween().tween_property(l, ^"light_energy", 9.0, 4.0)
		film.call(&"cut", hers + Vector3(-1.5, -0.05, -2.2), hers + Vector3(-0.15, -0.1, 0), 34.0, 8.0, hers + Vector3(-1.25, 0.0, -1.8))
		talk.call(&"say", [&"nora_doors", &"maya_yourself", &"nora_over"], 0.7))
	var sees: float = up + 0.7 + _len(&"nora_doors") + _len(&"maya_yourself") + 0.5
	_at(sees, func() -> void:
		film.call(&"cut", hers + Vector3(-0.95, 0.05, 0.95), hers, 28.0, 8.0, hers + Vector3(-0.80, 0.05, 0.80)))
	var home: float = sees + _len(&"nora_over") + 1.0
	_at(home, func() -> void:
		_as_it_is(false, at)
		_beside(at)
		_play("music_home", -8.0, false)
		var f: Vector3 = _body.global_basis.z.normalized()
		var s: Vector3 = f.cross(Vector3.UP)
		_morning(at, f, 1.0)
		film.call(&"cut", at - f * 3.0 - s * 0.45 + Vector3.UP * 0.75, at - s * 0.45 + f * 4.0 + Vector3.UP * 1.0, 46.0, 12.0, at - f * 5.5 - s * 0.45 + Vector3.UP * 1.2, at - s * 0.45 + f * 5.0 + Vector3.UP * 1.5)
		talk.call(&"say", [&"maya_home"], 1.6))
	# He carries it out himself.
	var takes: float = home + 1.6 + _len(&"maya_home") + 1.6
	_at(takes, func() -> void:
		var h: Vector3 = _me.position + Vector3.UP * 0.80
		var g: Vector3 = _me.global_basis.z.normalized()
		film.call(&"cut", h + g * 1.35 + g.cross(Vector3.UP) * 0.30, h, 34.0, 6.0, h + g * 1.15 + g.cross(Vector3.UP) * 0.26)
		_drive.visible = true
		_drive.light(5.0)
		talk.call(&"say", [&"unit07_fin_bring"], 0.5))
	var held: float = takes + 0.5 + _len(&"unit07_fin_bring") + 0.3
	_at(held, func() -> void:
		var d: Vector3 = _drive.position
		var f: Vector3 = _body.global_basis.z.normalized()
		var s: Vector3 = f.cross(Vector3.UP)
		film.call(&"cut", d + f * 0.34 + s * 0.10 + Vector3.UP * 0.40, d, 34.0, 5.0, d + f * 0.27 + s * 0.06 + Vector3.UP * 0.34)
		_body.create_tween().tween_property(_body.eye, ^"emission_energy_multiplier", 0.0, 1.2)
		enc.call(&"_bend", _body, {&"neck": Vector3(0.40, 0, 0.12), &"spine1": Vector3(0.20, 0, 0.06)}, 2.0)
		talk.call(&"say", [&"maya_lab"], 0.9))
	_at(held + 0.9 + _len(&"maya_lab") + 1.6, _close)


## Sat down next to it.
func _beside(at: Vector3) -> void:
	var f: Vector3 = _body.global_basis.z.normalized()
	var s: Vector3 = f.cross(Vector3.UP)
	player.visible = false
	player.global_position = to_global(at - f * 4.0)
	_seat(_me, at - s * 0.97 - f * 0.05, _body.rotation.y - 0.30)
	enc.call(&"_bend", _me, {&"neck": Vector3(0.10, -0.50, 0), &"spine1": Vector3(0.24, -0.06, 0), &"upper_arm.L": Vector3(-0.35, 0, 0.05), &"forearm.L": Vector3(-1.10, 0, 0)}, 0.05)
	(enc.get(&"_mine") as OmniLight3D).position = at + f * 1.6 + Vector3.UP * 1.8
	_drive = Drive.new()
	_drive.build("VERSION 1")
	_drive.visible = false
	add_child(_drive)


## The room, with only what is really in it. Then what the link puts there.
var _kept: Dictionary = {}

func _as_it_is(real: bool, at: Vector3) -> void:
	var torn: Node3D = enc.get(&"_torn")
	var only: Array = [_body, torn, _corpse, _me, _figures, _held, _found, _threads]
	for L: Array in _lamps:
		only.append(L[0])
	if real:
		_kept = {}
		for n: Variant in only:
			if n is Node3D and is_instance_valid(n):
				_kept[n] = (n as Node3D).visible
				(n as Node3D).visible = false
		for k: StringName in [&"grow", &"fold", &"dark", &"lights", &"twist", &"people", &"hush", &"dawn"]:
			_kept[k] = world.get(k)
			world.set(k, 0.0)
		world.call(&"set_look")
		world.call(&"lamps", 0.0, 0.0)
		_hud.visible = false
		player.global_position = to_global((enc.get(&"STAND") as Vector3))
		_face_him(Vector3.ZERO)
		_music.volume_db = -60.0
		return
	for k: Variant in _kept:
		if k is Node3D:
			if is_instance_valid(k):
				(k as Node3D).visible = _kept[k]
		else:
			world.set(k, _kept[k])
	world.call(&"set_look")
	world.call(&"lamps", 12.0, 12.0)
	world.call(&"light_on", at, _body.global_basis.z.normalized())
	_hud.visible = true


## Which way he is stood, now.
func _face_him(at: Vector3) -> void:
	var me: Vector3 = to_local(player.global_position)
	var o: Transform3D = player.get(&"orientation")
	o.basis = global_basis.orthonormalized() * Basis(Vector3.UP, atan2(at.x - me.x, at.z - me.z))
	player.set(&"orientation", o)
	(player.get(&"player_model") as Node3D).global_transform.basis = o.basis
	player.set(&"velocity", Vector3.ZERO)
	(player.get(&"player_input") as Node).set(&"lock_point", to_global(at + Vector3.UP * 1.3))
	player.reset_physics_interpolation()


## The city lies down flat again, and there is a sky.
func _morning(_where: Vector3, _f: Vector3, warm: float) -> void:
	_place_figures(FIGURES)
	for i in range(1, _lamps.size()):
		_lamps[i][3] = true
		(_lamps[i][0] as Node3D).visible = false
	_found.create_tween().tween_property(_found, ^"light_energy", 1.5, 8.0)
	create_tween().tween_property(_music, ^"volume_db", -4.0, 4.0)
	create_tween().tween_method(func(k: float) -> void:
		world.set(&"fold", 1.0 - smoothstep(0.0, 0.85, k))
		world.set(&"twist", 2.6 * (1.0 - smoothstep(0.0, 0.7, k)))
		world.set(&"dark", 1.0 - 0.82 * smoothstep(0.25, 1.0, k))
		world.set(&"dawn", warm)
		world.set(&"lights", 0.0)
		world.call(&"set_look")
		world.call(&"lamps", 7.0 * (1.0 - k), 14.0 * (1.0 - k)), 0.0, 1.0, 13.0)


## It looks like the end. It is the end of the game he made: next, that is on his screen.
func _close() -> void:
	var tw := create_tween()
	tw.tween_property(_dark, ^"color:a", 1.0, 2.6)
	tw.parallel().tween_property(_music, ^"volume_db", -50.0, 2.6)
	tw.tween_interval(0.6)
	tw.tween_callback(func() -> void:
		get_parent().get_parent().get_parent().call(&"_reached", 0)
		var main: Node = player.call(&"_find_main_menu_handler")
		const Desk = preload("res://desk/desk.gd")
		Desk.ending = true
		if main != null and main.has_method(&"change_scene_to_packed"):
			main.call_deferred(&"change_scene_to_packed", load("res://desk/desk.tscn"))
		else:
			player.call(&"_return_to_main_menu"))


# ---------------------------------------------------------------- every frame
func _process(delta: float) -> void:
	if phase == P.OFF or not is_instance_valid(player):
		return
	_t += delta
	if _linking and film.get(&"skipped"):
		_link_done()
	if phase == P.ASK and film.get(&"skipped"):
		_skip_ask()
	while not _beats.is_empty() and _t >= float(_beats[0][0]):
		(_beats.pop_front()[1] as Callable).call()
	_your_shots()
	_air(delta)
	_keep_lamps(delta)
	_keep_threads(delta)
	_keep_flock(delta)
	if _body != null:
		mass.tick(delta, _body)
	_who_talks()
	_show_it()
	(player.get(&"player_input") as Node).set(&"grand", _how_big())
	_go_up(delta)
	_hold_it()
	match phase:
		P.FIGHT:
			if not _dying:
				_fight(delta)
			if round_ == 2:
				# It cannot keep still any more.
				world.set(&"twist", 2.6 + 0.45 * sin(_t * 0.16))
				world.call(&"set_look")
		P.TOGETHER:
			if _clash_t >= 0.0:
				_clashing(delta)
			elif not _dying:
				_foresee(delta)
				_fight(delta)
			if player.get(&"_dead") != true:
				player.set(&"health", minf(100.0, float(player.get(&"health")) + delta * (3.0 if _shape == S.ONE else Difficulty.pick(3.0, 0.6, 0.3))))
		P.DOWN: _had_you(delta)
		P.LAST: _overrun(delta)
		P.ASK, P.SMALL: _wait_for_you(delta)
	if player.get(&"_dead") == true and not _dying:
		if boss.state == 2 and boss.health > 0 and (phase == P.FIGHT or phase == P.TOGETHER and _shape != S.ONE):
			_fallen()
		else:
			_get_up()
	if phase == P.ASK and not _woken and not _lamps.is_empty():
		(_lamps[0][1] as Light3D).light_energy = 0.5 + 0.9 * absf(sin(_t * 4.0) * sin(_t * 1.7))


## How much has to fit in the picture. When it is only its hand and yours, nothing but the two of you.
func _how_big() -> float:
	if round_ == 0 and phase in [P.FIGHT, P.DOWN] and not _move in [&"blade", &"hand"]:
		return -0.4 # nearer
	if phase == P.TOGETHER and _shape == S.WARDEN:
		return 1.0 # its head is a long way up
	if not mass.on or not phase in [P.FIGHT, P.LAST, P.TOGETHER, P.DOWN]:
		return 0.0
	if phase == P.LAST or phase == P.TOGETHER or _move in [&"blade", &"hand", &"call"] or phase == P.DOWN and round_ > 0:
		return 1.0
	return [0.0, 0.25, 0.5][mini(round_, 2)]


## It waits for you to get up. It wants to see what you do next.
## You went down as it did. It is still down, and you get up.
func _get_up() -> void:
	player.call(&"revive", 2.0)


## This one again, from the beginning. Only this one: what you have already beaten stays beaten.
func _fallen() -> void:
	_dying = true
	_clear_air()
	_still()
	_body.settle(0.3)
	_music.create_tween().tween_property(_music, ^"volume_db", -6.0, 1.5)
	_body.eye.emission_energy_multiplier = _body.eye_energy
	var label: Label = player.get(&"_death_label")
	if label != null:
		label.text = "PACE OFFLINE\nREBOOTING"
	talk.call(&"cut_to", [&"rsi_again"])
	_drop_it()
	var tw := create_tween()
	tw.tween_interval(1.0)
	tw.tween_property(_dark, ^"color:a", 1.0, 0.4)
	tw.tween_callback(_from_the_top)
	tw.tween_interval(0.2)
	tw.tween_property(_dark, ^"color:a", 0.0, 0.5)
	tw.tween_callback(func() -> void:
		_dying = false
		_wait = 1.5)


## Down off wherever it was, and its legs stop.
func _drop_it() -> void:
	_height = 0.0
	if _shape != S.ONE:
		return
	_walk()
	if _body.position.y > 0.02:
		_body.create_tween().tween_property(_body, ^"position:y", 0.0, clampf(_body.position.y / 26.0, 0.05, 0.2))


## Nothing it was in the middle of.
func _still() -> void:
	_move = &""
	_leg = 0
	_pass = 0
	_chain = 0
	_chip = 0.0
	_knelt = 0.0
	_open = 0.0
	_guard = 0.0
	_spear = 0.0
	_step_t = 0.0
	_vel = Vector3.ZERO
	_hopping = false
	_call_fell = false
	if round_ != 2:
		_call_n = 0 # the last one has told you its lie, and it only tells it once
	_call_t = 9.0 if round_ == 1 else 7.0


func _from_the_top() -> void:
	_clear_air()
	_still()
	var up_at := Vector3(0, 0.1, 12.0 if _shape == S.WARDEN else 13.0)
	player.global_position = to_global(up_at)
	player.set(&"velocity", Vector3.ZERO)
	player.set(&"_knockback_velocity", Vector3.ZERO)
	player.reset_physics_interpolation()
	player.call(&"revive", 3.0)
	_body.position = Vector3(0, 0, 2.0)
	_body.settle(0.0)
	_learn_t = 0.0
	if phase == P.FIGHT:
		_passes = 0
		mass.drop()
		if round_ > 0:
			mass.gather(PIECES[round_], _body.position)
		_wake(LIFE[round_])
		return
	_wake(_many_life())
	match _shape:
		S.SWARM: _flock_in(_body.position)
		S.WARDEN:
			var w: Node3D = enc.get(&"_warden")
			w.call(&"stand_down")
			w.set(&"_knocked", false)
			w.set(&"_wall_hits", 0)
			_body.position = Vector3.ZERO
			_warden_in()


# ---------------------------------------------------------------- bits
func _play(n: String, db: float, loop: bool) -> void:
	var st: AudioStreamOggVorbis = load("res://audio/%s.ogg" % n)
	st.loop = loop
	_music.stream = st
	_music.volume_db = db
	_music.pitch_scale = 1.0
	_music.play()


## Only for what lands, and never two on top of each other.
func _shake(k: float) -> void:
	var now: int = Time.get_ticks_msec()
	if now - _shook < 700:
		return
	_shook = now
	player.call(&"add_camera_shake_trauma", k)
	film.set(&"shake", maxf(film.get(&"shake"), k))


func _sound(n: String, db: float, pitch: float) -> void:
	enc.call(&"_sound", n, db, pitch)


func _sound_on(n: String, db: float, pitch: float, bus: StringName) -> void:
	var s := AudioStreamPlayer.new()
	s.stream = load("res://audio/sfx/%s.wav" % n)
	s.volume_db = db
	s.pitch_scale = pitch
	s.bus = bus
	add_child(s)
	s.finished.connect(s.queue_free)
	s.play()


func _sound_at_most(n: String, db: float, pitch: float, msec: int) -> void:
	var now: int = Time.get_ticks_msec()
	if now - int(_sfx.get(n, -10000)) >= msec:
		_sfx[n] = now
		_sound(n, db, pitch)
