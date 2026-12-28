extends Node3D
## The power shot. Hold NOVA: it runs down both his arms and builds between his hands,
## in front of his chest, pushing them apart. Let go: he drives it out with both of them. It then takes a few seconds to come back.

const EnergyFx = preload("res://effects_shared/energy_fx.gd")
const FxHelpers = preload("res://datacenter/fx_helpers.gd")
const SoftParticleTexture = preload("res://player/particle_soft_texture.gd")
const Arms = preload("res://player/nova_arms.gd")
const Blast = preload("res://player/nova_blast.gd")
const Hud = preload("res://player/nova_hud.gd")
const BulletScene: PackedScene = preload("res://player/bullet/bullet.tscn")

enum S { IDLE, BUILD, THROW }

const BUILD_TIME: float = 1.15
const LEAST: float = 0.4 ## let go before this and nothing leaves his hands
const RELEASE_AT: float = 0.17
const THROW_TIME: float = 0.55
const REST: float = 9.0
const SPEED: float = 30.0
const HITS_MIN: int = 4
const HITS_MAX: int = 8
const R_MIN: float = 0.24
const R_MAX: float = 0.5
const BLAST_R: float = 6.0
const BLUE := Color(0.22, 0.58, 1.0)

const GLOBE: String = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_back, depth_draw_never, shadows_disabled;
uniform float power = 0.0;
uniform float heat = 1.0;
varying vec3 lp;
float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
vec3 turn(vec3 p, float a) { float c = cos(a); float s = sin(a); return vec3(c * p.x + s * p.z, p.y, c * p.z - s * p.x); }
// Bright threads where two folds of noise meet.
float threads(vec3 p) { float n = noise(p) * 0.65 + noise(p * 2.1 + 5.0) * 0.35; return pow(1.0 - abs(n * 2.0 - 1.0), 7.0); }
void vertex() { lp = normalize(VERTEX); }
void fragment() {
	// Glass, with weather in it. You can see through all of it but the wire and the heart.
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float spin = TIME * (0.8 + power * 1.6);
	vec3 a = turn(lp, spin);
	vec3 b = turn(lp.yxz, -spin * 0.6);
	float outer = threads(a * 2.3 + vec3(0.0, TIME * 0.5, 0.0));
	outer *= outer;
	float inner = threads(b * 3.6 * (0.55 + 0.45 * f) - vec3(TIME * 0.7)) * f;
	float rim = pow(1.0 - f, 3.0);
	float wire = pow(1.0 - f, 9.0);
	float heart = exp(-(1.0 - f * f) * (26.0 - 12.0 * power));
	float haze = exp(-(1.0 - f * f) * 4.5) * (0.10 + 0.16 * power);
	vec3 c = vec3(0.03, 0.17, 0.80) * (rim * 1.1 + haze);
	c += vec3(0.08, 0.34, 1.0) * inner * (0.35 + 0.5 * power);
	c += vec3(0.22, 0.58, 1.0) * outer * (0.6 + 1.3 * power);
	c += vec3(0.45, 0.78, 1.0) * wire * 1.8;
	c += vec3(0.80, 0.92, 1.0) * heart * (0.6 + 2.6 * power * power);
	// What is behind it goes a shade deeper, more towards the edge.
	float see = clamp(0.10 + rim * 0.45 + outer * 0.45 + heart * 0.8, 0.0, 0.95);
	ALBEDO = min(c * heat / see, vec3(30.0));
	ALPHA = see;
}
"""

var state: S = S.IDLE
var k: float = 0.0 ## how built it is
var rest: float = 0.0
var weight: float = 0.0 ## how much of his arms this owns
var hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## where the arms really ended up
var shoulders: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var elbows: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var swing: float = 0.0 ## 0 held at his chest, 1 driven out
var _t: float = 0.0
var _thrown: bool = false
var _latched: bool = false
var _said_full: bool = false
var _player: Player
var _skel: Skeleton3D
var _chest: int = -1
var _globe: MeshInstance3D
var _halo: MeshInstance3D
var _in: GPUParticles3D
var _light: OmniLight3D
var _arcs: MeshInstance3D
var _arc_t: float = 0.0
static var _shader: Shader


func setup(p: Player, skel: Skeleton3D, hud: Node) -> void:
	_player = p
	_skel = skel
	_chest = skel.find_bone("chest")
	var arms := Arms.new()
	arms.name = "NovaArms"
	skel.add_child(arms)
	arms.setup(self, skel)
	top_level = true
	_globe = make_globe()
	add_child(_globe)
	_halo = make_halo()
	add_child(_halo)
	_light = OmniLight3D.new()
	_light.light_color = BLUE.lightened(0.25)
	_light.omni_range = 9.0
	_light.omni_attenuation = 1.3
	_light.shadow_enabled = false
	add_child(_light)
	_in = FxHelpers.make_sparks(40, 0.5, BLUE, 1.0, 0.0, 0.3)
	_in.one_shot = false
	_in.explosiveness = 0.0
	_in.local_coords = true
	var pm := _in.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	pm.emission_sphere_radius = 1.35
	pm.gravity = Vector3.ZERO
	pm.radial_accel_min = -15.0
	pm.radial_accel_max = -11.0
	pm.tangential_accel_min = 4.0
	pm.tangential_accel_max = 7.0
	pm.damping_min = 0.0
	pm.damping_max = 0.0
	pm.scale_min = 0.035
	pm.scale_max = 0.085
	Blast.tint(_in)
	add_child(_in)
	_arcs = MeshInstance3D.new()
	_arcs.mesh = ImmediateMesh.new()
	_arcs.material_override = glow_material(Color(0.55, 0.82, 1.0) * 3.0)
	_arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arcs.top_level = true
	add_child(_arcs)
	_hide_all()
	var h := Hud.new()
	h.name = "NovaHud"
	h.nova = self
	hud.add_child(h)


func busy() -> bool:
	return state != S.IDLE


func ready_to_go() -> bool:
	return state == S.IDLE and rest <= 0.0


func radius() -> float:
	return lerpf(0.05, R_MAX, 1.0 - pow(1.0 - k, 2.0))


func drop() -> void:
	state = S.IDLE
	k = 0.0
	_latched = true
	_hide_all()


## Runs before his gun is looked at. Returns true while his hands are full.
func tick(delta: float) -> bool:
	rest = maxf(0.0, rest - delta)
	var pad: PlayerInputSynchronizer = _player.player_input
	var mine: bool = pad.get_multiplayer_authority() == multiplayer.get_unique_id()
	var held: bool = mine and not pad.scripted and pad.nova_held
	if not held:
		_latched = false
	match state:
		S.IDLE:
			if held and not _latched and rest <= 0.0:
				state = S.BUILD
				_player._cancel_jump_charge()
				k = 0.0
				swing = 0.0
				_said_full = false
				_in.emitting = true
				_player._play_sfx(&"laser_charge", -6.0, 0.62)
		S.BUILD:
			k = minf(1.0, k + delta / BUILD_TIME)
			if k >= 1.0 and not _said_full:
				_said_full = true
				_player._play_sfx(&"hitmarker", -5.0, 0.5)
				_player.gait.give(0.5)
			if pad.scripted:
				drop()
			elif not held:
				if k < LEAST:
					drop()
				else:
					state = S.THROW
					_t = 0.0
					_thrown = false
					_in.emitting = false
					_player._play_sfx(&"whoosh", -3.0, 0.7)
		S.THROW:
			_t += delta
			# Back a touch, then all of it forward.
			swing = -0.22 * sin(clampf(_t / 0.1, 0.0, 1.0) * PI * 0.5) if _t < 0.1 else lerpf(-0.22, 1.0, ease(clampf((_t - 0.1) / 0.14, 0.0, 1.0), 0.6))
			if _t >= RELEASE_AT and not _thrown:
				_thrown = true
				_throw()
			if _t >= THROW_TIME:
				state = S.IDLE
				k = 0.0
				rest = REST
	return busy()


func _process(delta: float) -> void:
	if _player == null:
		return
	if _player._dead and busy():
		drop()
	var want: float = 1.0 if state == S.BUILD or (state == S.THROW and _t < THROW_TIME - 0.22) else 0.0
	weight = move_toward(weight, want, delta * (7.0 if want > weight else 4.5))
	_player.player_input.nova_pull = lerpf(_player.player_input.nova_pull, k if state == S.BUILD else 0.0, 1.0 - exp(-5.0 * delta))
	if state == S.IDLE or (state == S.THROW and _thrown):
		if _globe.visible:
			_hide_all()
		return
	var shiver: Vector3 = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.022 * k
	global_position = centre() + shiver
	var r: float = radius()
	var beat: float = 1.0 + 0.03 * sin(Time.get_ticks_msec() * 0.02) * k
	_globe.visible = true
	_halo.visible = true
	_light.visible = true
	_arcs.visible = true
	_globe.scale = Vector3.ONE * r * beat
	(_globe.material_override as ShaderMaterial).set_shader_parameter(&"power", k)
	_halo.scale = Vector3.ONE * r * 4.6
	_light.light_energy = 1.0 + 4.5 * k + randf() * 0.5 * k
	_arc_t -= delta
	if _arc_t <= 0.0:
		_arc_t = 0.045
		_draw_arcs(r)


## Where it hangs: between his hands, in front of his chest. Drawn in before it goes, then out as far as he reaches.
func centre() -> Vector3:
	var at: Transform3D = _skel.global_transform * _skel.get_bone_global_pose(_chest)
	var fwd: Vector3 = _player.orientation.basis.z.normalized()
	var reach: float = 0.36 + radius() * 0.80 + (swing * 0.55 if swing < 0.0 else swing * 0.42)
	return at.origin + fwd * reach + Vector3.UP * (0.03 + 0.10 * maxf(swing, 0.0))

## From his chest to what the reticle is on. Things beside or behind him don't count.
func aim() -> Vector3:
	var pad: PlayerInputSynchronizer = _player.player_input
	var ahead: Vector3 = -pad.camera_camera.global_basis.z
	var way: Vector3 = pad.shoot_target - (_player.global_position + Vector3.UP * 1.3)
	if Vector2(way.x, way.z).length() < 1.2 or way.normalized().dot(ahead) < 0.5:
		return ahead
	return way.normalized()


## Him turned to it. The model faces +Z.
func facing() -> Quaternion:
	var way: Vector3 = aim()
	way.y = 0.0
	if way.length() < 0.05:
		return _player.orientation.basis.get_rotation_quaternion()
	return Basis.looking_at(-way.normalized()).get_rotation_quaternion()


func _throw() -> void:
	var pad: PlayerInputSynchronizer = _player.player_input
	var from: Vector3 = centre()
	var way: Vector3 = pad.shoot_target - from
	if way.length_squared() < 1.0:
		way = -pad.camera_camera.global_basis.z
	way = way.normalized()
	var b: CharacterBody3D = BulletScene.instantiate()
	b.set("shooter", _player)
	b.set("player_owned", true)
	b.set("nova", lerpf(R_MIN, R_MAX, k))
	b.set("charge_hits", roundi(lerpf(HITS_MIN, HITS_MAX, k)))
	b.set("charge_ratio", 1.0)
	b.set("heavy", true)
	b.set("bullet_speed", SPEED)
	_player.get_parent().add_child(b, true)
	b.global_position = from
	b.look_at(from + way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT)
	b.add_collision_exception_with(_player)
	_player._play_sfx(&"laser_fire", 0.0, 0.55)
	_player._play_sfx(&"player_shoot", 0.0, 0.5)
	_player.add_camera_shake_trauma(0.45)
	_player.gait.jolt_v += Vector3(5.0, 0.0, 0.0)
	_player.gait.give(1.1)
	_player.set(&"_last_shot_ratio", 1.0)
	(_player.player_input as Object).get(&"camera_camera").call(&"kick", 0.055)
	pad.add_fov_kick(-6.0)
	_player.sound_effect_shoot.pitch_scale = 0.5
	_player.sound_effect_shoot.volume_db = 2.0
	_player.sound_effect_shoot.play()
	_hide_all()


func _hide_all() -> void:
	for n: Node3D in [_globe, _halo, _light, _arcs]:
		if n != null:
			n.visible = false
	if _in != null:
		_in.emitting = false


## Little lightning from his hands and around the globe.
func _draw_arcs(r: float) -> void:
	var im := _arcs.mesh as ImmediateMesh
	im.clear_surfaces()
	_arcs.global_transform = Transform3D.IDENTITY
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null or k < 0.12:
		return
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var c: Vector3 = global_position
	for i in hands.size():
		var h: Vector3 = hands[i]
		for n in 2:
			_arc(im, h, c + (h - c).normalized().rotated(Vector3.UP, randf_range(-0.9, 0.9)) * r, cam, 0.007 + 0.005 * k)
		# Down the whole arm, and more of it the longer he holds.
		var w: float = 0.004 + 0.007 * k
		for n in 1 + int(2.0 * k):
			var off: Vector3 = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.16
			_arc(im, shoulders[i], elbows[i] + off, cam, w * 0.8)
			_arc(im, elbows[i] + off, h, cam, w)
	# From one palm to the other, before there is anything between them.
	if k < 0.45:
		_arc(im, hands[0], hands[1], cam, 0.012 * (1.0 - k))
	for n in int(1 + 3 * k):
		var a := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5).normalized()
		var b: Vector3 = (a + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 1.6).normalized()
		_arc(im, c + a * r, c + b * r * randf_range(1.2, 1.9), cam, 0.006 + 0.005 * k)
	im.surface_end()


static func _arc(im: ImmediateMesh, a: Vector3, b: Vector3, cam: Camera3D, w: float) -> void:
	var last: Vector3 = a
	var d: float = a.distance_to(b)
	var side: Vector3 = (b - a).cross(cam.global_position - a).normalized()
	for i in range(1, 8):
		var f: float = float(i) / 7.0
		var p: Vector3 = a.lerp(b, f)
		if i < 7:
			p += Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * d * 0.32
		var w0: float = w * (1.0 - (f - 1.0 / 7.0) * 0.7)
		var w1: float = w * (1.0 - f * 0.7)
		for v: Vector3 in [last - side * w0, last + side * w0, p + side * w1, last - side * w0, p + side * w1, p - side * w1]:
			im.surface_add_vertex(v)
		last = p


# ---- Shared looks: the one in his hands and the one in the air are the same thing ----

static func make_globe() -> MeshInstance3D:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = GLOBE
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 40
	s.rings = 20
	m.mesh = s
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


static func glow_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	m.albedo_color = c
	return m


static func make_halo() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	m.mesh = q
	var mat := glow_material(Color(0.06, 0.22, 0.75, 0.26))
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_texture = SoftParticleTexture.get_texture()
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## Dress a bullet as the globe.
static func dress(b: Node3D, r: float) -> void:
	var g := make_globe()
	g.name = "NovaGlobe"
	g.scale = Vector3.ONE * r
	(g.material_override as ShaderMaterial).set_shader_parameter(&"power", 1.0)
	b.add_child(g)
	var h := make_halo()
	h.scale = Vector3.ONE * r * 5.5
	b.add_child(h)
	var l := OmniLight3D.new()
	l.light_color = BLUE.lightened(0.25)
	l.light_energy = 5.0
	l.omni_range = 10.0
	l.shadow_enabled = false
	b.add_child(l)
	var tr := FxHelpers.make_sparks(60, 0.55, BLUE, r * 0.8, 0.2, 1.4)
	tr.one_shot = false
	tr.explosiveness = 0.0
	(tr.process_material as ParticleProcessMaterial).gravity = Vector3.ZERO
	(tr.process_material as ParticleProcessMaterial).spread = 180.0
	Blast.tint(tr)
	b.add_child(tr)
	tr.emitting = true


## It lands. Everything near it feels it.
static func burst(b: CharacterBody3D, r: float, direct: Object, who: Node) -> void:
	var host: Node = b.get_parent()
	var at: Vector3 = b.global_position
	var size: float = r / R_MAX
	var fx := Blast.new()
	fx.size = size
	host.add_child(fx)
	fx.global_position = at
	if who is Player:
		var d: float = (who as Player).global_position.distance_to(at)
		(who as Player).add_camera_shake_trauma(clampf(1.0 - d / 45.0, 0.2, 0.6))
		(who as Player)._play_sfx(&"big_explosion", 1.0, 0.8)
		(who as Player)._play_sfx(&"explosion", -2.0, 0.6)
	if not b.multiplayer.is_server():
		return
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = BLAST_R * size
	q.shape = ball
	q.transform = Transform3D(Basis.IDENTITY, at)
	q.exclude = [b.get_rid()]
	var seen: Array = [direct, who]
	for h: Dictionary in b.get_world_3d().direct_space_state.intersect_shape(q, 32):
		var n: Object = h.collider
		if n == null or seen.has(n) or not n.has_method(&"hit"):
			continue
		seen.append(n)
		for i in 3:
			if is_instance_valid(n) and not b._is_target_depleted(n):
				n.hit.rpc()
