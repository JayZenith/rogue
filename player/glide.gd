extends Node3D
## Hold the left stick in (or Shift): he lifts a hand's breadth off the ground
## and goes. Works from standing, off a ledge and out of a jump.
## Circle (or Ctrl) and a way to go: all of that in a fifth of a second, and
## nothing touches him while it lasts.

const EnergyFx = preload("res://effects_shared/energy_fx.gd")
const Soft = preload("res://player/particle_soft_texture.gd")
const Difficulty = preload("res://player/difficulty.gd")
const SPEED: float = 13.5
const RISE: float = 0.20 ## how far off the ground he is drawn
const SINK: float = 1.6 ## slowest he falls while gliding
const STEP: float = 0.21 ## seconds a quick step takes
const STEP_SPEED: float = 23.0
const STEP_AGAIN: float = 0.44 ## from one to the next
const BLUE := Color(0.30, 0.66, 1.0)

## A flame, not a blade: white in the middle, nothing at its edge or its end.
const FLAME: String = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, cull_back;
varying float along;
void vertex() { along = clamp(0.5 - VERTEX.y / 0.62, 0.0, 1.0); }
void fragment() {
	float f = abs(dot(NORMAL, VIEW));
	float beat = 0.85 + 0.15 * sin(along * 26.0 - TIME * 90.0);
	float k = smoothstep(0.05, 0.9, f) * pow(1.0 - along, 1.6) * smoothstep(0.0, 0.06, along) * beat;
	ALBEDO = mix(vec3(0.12, 0.42, 1.0), vec3(1.0, 1.4, 1.9), pow(f, 3.0) * (1.0 - along)) * 2.4;
	ALPHA = k;
}"""
static var _flame: Shader

var on: bool = false
var k: float = 0.0 ## 0..1, for whoever draws him
var _player: Player
var _jets: Array[Node3D] = []
var _light: OmniLight3D
var _wake: GPUParticles3D
var _hum: AudioStreamPlayer
var _fuel_air: float = 0.0 ## seconds of it since the ground
var _step_t: float = 9.0 ## since the last quick step
var _step_way := Vector3.ZERO
var _step_air: bool = false ## one of them in the air, until he lands


func setup(p: Player, skel: Skeleton3D) -> void:
	_player = p
	for s: String in ["foot.L", "foot.R"]:
		var at := BoneAttachment3D.new()
		at.bone_name = s
		skel.add_child(at)
		var j := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.062
		c.bottom_radius = 0.0
		c.height = 0.62
		c.radial_segments = 14
		c.rings = 1
		c.cap_top = false
		c.cap_bottom = false
		j.mesh = c
		if _flame == null:
			_flame = Shader.new()
			_flame.code = FLAME
		var m := ShaderMaterial.new()
		m.shader = _flame
		j.material_override = m
		j.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		j.top_level = true
		j.visible = false
		at.add_child(j)
		_jets.append(j)
	_light = OmniLight3D.new()
	_light.light_color = BLUE
	_light.omni_range = 4.5
	_light.light_energy = 0.0
	add_child(_light)
	_wake = GPUParticles3D.new()
	_wake.amount = 34
	_wake.lifetime = 0.55
	_wake.emitting = false
	_wake.top_level = true
	_wake.visibility_aabb = AABB(Vector3(-12, -3, -12), Vector3(24, 6, 24))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.16
	pm.direction = Vector3.UP
	pm.spread = 70.0
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0, 0.4, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	g.colors = PackedColorArray([Color(0.4, 0.8, 1.0, 0.0), Color(0.35, 0.7, 1.0, 0.34), Color(0.1, 0.25, 0.6, 0.0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	_wake.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.34, 0.34)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.billboard_keep_scale = true
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = Soft.get_texture()
	q.material = qm
	_wake.draw_pass_1 = q
	add_child(_wake)
	_hum = AudioStreamPlayer.new()
	var st := load("res://audio/sfx/glide_loop.wav") as AudioStreamWAV
	if st != null:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = int(st.get_length() * st.mix_rate)
		_hum.stream = st
	_hum.bus = &"SFX"
	add_child(_hum)


## How fast a quick step is taking him, or nothing. `way`: where the stick points, in the world.
func step(delta: float, way: Vector3) -> Vector3:
	var pad: PlayerInputSynchronizer = _player.player_input
	_step_t += delta
	if _player.is_on_floor():
		_step_air = false
	if pad.step_asked > 0.0 and _step_t >= STEP_AGAIN and not _step_air and not pad.scripted and not _player._dead and not _player.nova.busy() and not _player._mantle_active:
		pad.step_asked = 0.0
		_step_t = 0.0
		_step_air = not _player.is_on_floor()
		# With the stick let go he gives ground.
		if way.length() < 0.25:
			way = -pad.get_camera_rotation_basis().z
		_step_way = (way * Vector3(1, 0, 1)).normalized()
		_player._invulnerability = maxf(_player._invulnerability, untouched())
		_player._cancel_jump_charge()
		k = maxf(k, 0.3) # the rest of the way in a few frames, and not in none
		_wake.amount_ratio = 1.0
		_player._play_sfx(&"whoosh", -3.0, randf_range(1.5, 1.65))
		_player._play_sfx(&"glide_start", -5.0, randf_range(1.35, 1.45))
		pad.add_fov_kick(2.2)
	if _step_t >= STEP:
		return Vector3.ZERO
	var f: float = _step_t / STEP
	return _step_way * STEP_SPEED * (1.0 - 0.62 * f * f)


## Seconds from the press in which nothing lands. STORY lets him be early; it is never less than the step itself.
static func untouched() -> float:
	return STEP + float(Difficulty.pick(0.13, 0.03, 0.03))


func stepping() -> bool:
	return _step_t < STEP


## Before he is moved. True while it has him.
func tick(delta: float) -> bool:
	var pad: PlayerInputSynchronizer = _player.player_input
	var want: bool = pad.glide_held and not pad.scripted and pad.motion.length() > 0.25 and not _player._dead and not _player.nova.busy() and not _player._mantle_active and not _player.guns_up() and not _player.reload.on() \
		and _player.jump_charge_state == 0
	if _player.is_on_floor():
		_fuel_air = 0.0
	else:
		_fuel_air += delta if on else 0.0
		if _fuel_air > 1.4:
			want = false
	if want and not on:
		_player._play_sfx(&"glide_start", 2.0, randf_range(0.97, 1.03))
		pad.add_fov_kick(-3.0)
	on = want
	return on


func _process(delta: float) -> void:
	if _player == null:
		return
	if _player._dead:
		on = false
		_step_t = 9.0
	k = move_toward(k, 1.0 if on or stepping() else 0.0, delta * (14.0 if stepping() else (5.0 if on else 3.6)))
	var show: bool = k > 0.02
	_wake.emitting = on or stepping()
	for j in _jets:
		j.visible = show
		if show:
			var foot: Vector3 = (j.get_parent() as Node3D).global_position
			var back: Vector3 = (-_player.orientation.basis.z * 0.9 + Vector3.DOWN).normalized()
			var l: float = k * randf_range(0.72, 1.08)
			var kick: float = clampf(1.0 - (_step_t - STEP * 0.6) / 0.16, 0.0, 1.0)
			if kick > 0.0:
				# Straight out behind him, whichever way that is, and twice as long.
				back = back.lerp((-_step_way + Vector3.DOWN * 0.30).normalized(), kick).normalized()
				l *= 1.0 + 1.9 * kick
			j.global_transform = Transform3D(Basis(Quaternion(Vector3.DOWN, back)).scaled_local(Vector3(k * (1.0 + 0.7 * kick), l, k * (1.0 + 0.7 * kick))), foot + back * 0.31 * l)
	_light.global_position = _player.global_position + Vector3.UP * 0.35
	_light.light_energy = (7.0 if stepping() else 2.4) * k * randf_range(0.85, 1.0)
	_wake.global_position = _player.global_position + Vector3.UP * 0.14 - _player.orientation.basis.z * 0.3
	if _hum.stream != null:
		if show and not _hum.playing:
			_hum.play(randf() * 0.5)
		_hum.volume_db = linear_to_db(maxf(k * 0.40, 0.0001))
		_hum.pitch_scale = 0.9 + 0.16 * clampf(Vector2(_player.velocity.x, _player.velocity.z).length() / SPEED, 0.0, 1.2)
		if not show and _hum.playing:
			_hum.stop()
