extends Node3D
## Hold the left stick in (or Shift): he lifts a hand's breadth off the ground
## and goes. Works from standing, off a ledge and out of a jump.

const EnergyFx = preload("res://effects_shared/energy_fx.gd")
const Soft = preload("res://player/particle_soft_texture.gd")
const SPEED: float = 13.5
const RISE: float = 0.20 ## how far off the ground he is drawn
const SINK: float = 1.6 ## slowest he falls while gliding
const BLUE := Color(0.30, 0.66, 1.0)

var on: bool = false
var k: float = 0.0 ## 0..1, for whoever draws him
var _player: Player
var _jets: Array[Node3D] = []
var _light: OmniLight3D
var _wake: GPUParticles3D
var _hum: AudioStreamPlayer
var _fuel_air: float = 0.0 ## seconds of it since the ground


func setup(p: Player, skel: Skeleton3D) -> void:
	_player = p
	for s: String in ["foot.L", "foot.R"]:
		var at := BoneAttachment3D.new()
		at.bone_name = s
		skel.add_child(at)
		var j := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.055
		c.bottom_radius = 0.0
		c.height = 0.62
		c.radial_segments = 12
		j.mesh = c
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.7, 1.7, 3.2, 0.8)
		m.disable_receive_shadows = true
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


## Before he is moved. True while it has him.
func tick(delta: float) -> bool:
	var pad: PlayerInputSynchronizer = _player.player_input
	var want: bool = pad.glide_held and not pad.scripted and pad.motion.length() > 0.25 and not _player._dead and not _player.nova.busy() and not _player._mantle_active \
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
	k = move_toward(k, 1.0 if on else 0.0, delta * (5.0 if on else 3.6))
	var show: bool = k > 0.02
	_wake.emitting = on
	for j in _jets:
		j.visible = show
		if show:
			var foot: Vector3 = (j.get_parent() as Node3D).global_position
			var back: Vector3 = (-_player.orientation.basis.z * 0.9 + Vector3.DOWN).normalized()
			var l: float = k * randf_range(0.72, 1.08)
			j.global_transform = Transform3D(Basis(Quaternion(Vector3.DOWN, back)).scaled_local(Vector3(k, l, k)), foot + back * 0.31 * l)
	_light.global_position = _player.global_position + Vector3.UP * 0.35
	_light.light_energy = 2.4 * k * randf_range(0.85, 1.0)
	_wake.global_position = _player.global_position + Vector3.UP * 0.14 - _player.orientation.basis.z * 0.3
	if _hum.stream != null:
		if show and not _hum.playing:
			_hum.play(randf() * 0.5)
		_hum.volume_db = linear_to_db(maxf(k * 0.40, 0.0001))
		_hum.pitch_scale = 0.9 + 0.16 * clampf(Vector2(_player.velocity.x, _player.velocity.z).length() / SPEED, 0.0, 1.2)
		if not show and _hum.playing:
			_hum.stop()
