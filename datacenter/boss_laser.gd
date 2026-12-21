extends Node3D
## Anchored jump-rope laser sweep for the datacenter boss.
## The beam physically originates from an emitter mount on the big robot,
## follows the boss transform every frame, fires out to the boss's LEFT side,
## then sweeps ~190 degrees through its front to its right at low height
## (~0.85 m) so the player must jump over it like a jump rope.
## Telegraph (~0.75 s) shows a charging emitter on the boss, a glowing preview
## beam at the left-start line and a direction label. One sweep can hit the
## player once; hit detection is geometry-aware (segment vs player capsule and
## low beam vertical band, so feet clearing the beam height are safe).
## During the sweep, destructible structures touched by the beam are destroyed
## via the datacenter helper (with a group fallback).

signal laser_fired()
signal laser_hit_player()
## Player cleared the beam by jumping over it (once per pass).
signal laser_jumped()
## Emitted when the effect ends; `was_hit` is whether any pass connected.
signal laser_finished(was_hit: bool)

const PHASE_CHARGE: int = 0
const PHASE_FIRE: int = 1
const PHASE_FADE: int = 2

const CHARGE_TIME: float = 0.75
const SWEEP_TIME: float = 1.75
const FADE_TIME: float = 0.25
const BEAM_Y: float = 0.85
const BEAM_LENGTH: float = 42.0
const SWEEP_START_DEG: float = 100.0 # boss-left, slightly behind the left axis
const SWEEP_END_DEG: float = -90.0 # boss-right (190 degree sweep through front)
const BEAM_RADIUS: float = 0.28
const GLOW_RADIUS: float = 0.85
const HIT_HALF_THICKNESS: float = 0.58
const HIT_HALF_WIDTH: float = 0.58
const PLAYER_RADIUS: float = 0.55
const PLAYER_HEIGHT: float = 2.0
const DESTROY_HALF_WIDTH: float = 1.2
const DESTROY_FORCE: float = 18.0

# Configured by the boss before add_child().
var boss_node: Node3D = null
var emitter_local: Vector3 = Vector3(2.5, 0.85, 2.6)
var host_node: Node = null
var floor_y: float = 0.0
var damage: float = 24.0
var target_player: Node3D = null
## Adaptive extras set by the boss brain: sweep back after the first pass.
var return_sweep: bool = false
var return_speed: float = 1.0
var sweep_speed: float = 1.0
var _returning: bool = false
var _jumped_this_pass: bool = false
var _any_hit: bool = false

# Readable state for tests/debugging.
var phase: int = PHASE_CHARGE
var elapsed: float = 0.0
var hit_player: bool = false
var beam_origin: Vector3 = Vector3.ZERO
var beam_end: Vector3 = Vector3.ZERO
var beam_angle_deg: float = SWEEP_START_DEG

var _world_floor_y: float = 0.0
var _last_emitter: Vector3 = Vector3.ZERO
var _last_yaw: float = 0.0
var _sweep_tangent: Vector3 = Vector3(0.0, 0.0, 1.0)
var _find_player_cd: float = 0.0
var _prev_fire_theta: float = 0.0
var _prev_fire_valid: bool = false

var _emitter_root: Node3D
var _emitter_orb: MeshInstance3D
var _emitter_mat: StandardMaterial3D
var _emitter_column: MeshInstance3D
var _emitter_column_mat: StandardMaterial3D
var _beacon_ring: MeshInstance3D
var _beacon_mat: StandardMaterial3D
var _emitter_light: OmniLight3D

var _preview_root: Node3D
var _preview_mi: MeshInstance3D
var _preview_mat: StandardMaterial3D
var _preview_floor_mi: MeshInstance3D
var _preview_floor_mat: StandardMaterial3D
var _direction_label: Label3D
var _arc_root: Node3D
var _arc_markers: Array[MeshInstance3D] = []
var _arc_mat: StandardMaterial3D

var _beam_root: Node3D
var _core_mi: MeshInstance3D
var _core_mat: StandardMaterial3D
var _glow_mi: MeshInstance3D
var _glow_mat: StandardMaterial3D
var _halo_mi: MeshInstance3D
var _halo_mat: StandardMaterial3D
var _wash_mi: MeshInstance3D
var _wash_mat: StandardMaterial3D
var _muzzle_flash: MeshInstance3D
var _muzzle_mat: StandardMaterial3D
var _lights: Array[OmniLight3D] = []
var _sparks: GPUParticles3D
var _flow_mi: MeshInstance3D
var _flow_mat: ShaderMaterial
var _tip_fire_mat: ShaderMaterial

const EnergyFx = preload("res://effects_shared/energy_fx.gd")


func _ready() -> void:
	_world_floor_y = floor_y
	_build()
	_refresh_anchor()
	_update_emitter_visuals(0.0)
	_update_preview_visuals(0.0)
	_play_audio(&"warden_gaze", 1.0, 1.0)


func _play_audio(sfx: StringName, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var ga: Node = get_tree().root.get_node_or_null(^"GameAudio")
	if ga != null and ga.has_method(&"play_sfx"):
		ga.call(&"play_sfx", sfx, volume_db, pitch)


func _make_fx_mat(color: Color, alpha: float, energy: float, additive: bool = true, unshaded: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	if alpha < 1.0 or additive:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.5
	mat.metallic = 0.0
	mat.disable_receive_shadows = true
	mat.disable_ambient_light = true
	return mat


## Cylinder of `length` running along local +Z, centered at z = length / 2.
func _make_beam_mesh(radius: float, length: float, mat: StandardMaterial3D, segments: int = 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = segments
	mesh.rings = 1
	mesh.material = mat
	mi.mesh = mesh
	mi.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	mi.position = Vector3(0.0, 0.0, length * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build() -> void:
	# ---- Boss emitter mount (always anchored to the robot) ----
	_emitter_root = Node3D.new()
	_emitter_root.name = "BossEmitter"
	_emitter_root.top_level = true
	add_child(_emitter_root)

	_emitter_mat = _make_fx_mat(Color(1.0, 0.55, 0.18), 0.9, 12.0, true, false)
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 1.0
	orb_mesh.height = 2.0
	orb_mesh.radial_segments = 28
	orb_mesh.rings = 14
	orb_mesh.material = _emitter_mat
	_emitter_orb = MeshInstance3D.new()
	_emitter_orb.name = "EmitterOrb"
	_emitter_orb.mesh = orb_mesh
	_emitter_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_emitter_root.add_child(_emitter_orb)

	_emitter_column_mat = _make_fx_mat(Color(1.0, 0.38, 0.1), 0.22, 5.0, true, true)
	var column_mesh := CylinderMesh.new()
	column_mesh.top_radius = 0.22
	column_mesh.bottom_radius = 0.62
	column_mesh.height = 5.5
	column_mesh.radial_segments = 18
	column_mesh.rings = 1
	column_mesh.material = _emitter_column_mat
	_emitter_column = MeshInstance3D.new()
	_emitter_column.name = "EmitterChargeColumn"
	_emitter_column.mesh = column_mesh
	_emitter_column.position = Vector3(0.0, 2.75, 0.0)
	_emitter_column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_emitter_root.add_child(_emitter_column)

	_beacon_mat = _make_fx_mat(Color(1.0, 0.7, 0.3), 0.7, 8.0, true, true)
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 1.15
	ring_mesh.outer_radius = 1.45
	ring_mesh.rings = 48
	ring_mesh.ring_segments = 10
	ring_mesh.material = _beacon_mat
	_beacon_ring = MeshInstance3D.new()
	_beacon_ring.name = "EmitterBeaconRing"
	_beacon_ring.mesh = ring_mesh
	_beacon_ring.position = Vector3(0.0, 0.05 - BEAM_Y, 0.0)
	_beacon_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_emitter_root.add_child(_beacon_ring)

	_emitter_light = OmniLight3D.new()
	_emitter_light.name = "EmitterChargeLight"
	_emitter_light.position = Vector3(0.0, 0.6, 0.0)
	_emitter_light.light_color = Color(1.0, 0.42, 0.12)
	_emitter_light.light_energy = 0.0
	_emitter_light.omni_range = 34.0
	_emitter_light.omni_attenuation = 1.0
	_emitter_light.shadow_enabled = false
	_emitter_root.add_child(_emitter_light)

	# ---- Telegraph preview beam at the boss's left-start line ----
	_preview_root = Node3D.new()
	_preview_root.name = "PreviewTelegraph"
	_preview_root.top_level = true
	add_child(_preview_root)

	_preview_mat = _make_fx_mat(Color(1.0, 0.32, 0.08), 0.75, 7.0, true, true)
	_preview_mi = _make_beam_mesh(1.0, BEAM_LENGTH, _preview_mat, 10)
	_preview_mi.name = "PreviewLine"
	_preview_mi.scale = Vector3(0.08, 1.0, 0.08)
	_preview_root.add_child(_preview_mi)

	_preview_floor_mat = _make_fx_mat(Color(1.0, 0.42, 0.12), 0.45, 4.0, true, true)
	_preview_floor_mi = MeshInstance3D.new()
	_preview_floor_mi.name = "PreviewFloorStrip"
	var strip_mesh := BoxMesh.new()
	strip_mesh.size = Vector3(0.85, 0.06, BEAM_LENGTH)
	strip_mesh.material = _preview_floor_mat
	_preview_floor_mi.mesh = strip_mesh
	_preview_floor_mi.position = Vector3(0.0, 0.05 - BEAM_Y, BEAM_LENGTH * 0.5)
	_preview_floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_preview_root.add_child(_preview_floor_mi)

	_direction_label = Label3D.new()
	_direction_label.name = "SweepDirectionLabel"
	_direction_label.text = "JUMP-ROPE LASER // JUMP TO EVADE"
	_direction_label.font_size = 96
	_direction_label.pixel_size = 0.0115
	_direction_label.modulate = Color(1.0, 0.68, 0.28)
	_direction_label.outline_size = 14
	_direction_label.outline_modulate = Color(0.06, 0.01, 0.0, 0.95)
	_direction_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# Always draw the telegraph text on top of the boss forearms/cannons so
	# the ends of the callout are never occluded by the raised arms.
	_direction_label.no_depth_test = true
	# Preview root is rotated to the sweep-start angle; this local offset
	# cancels that rotation so the billboard floats centred in front of the
	# boss (about 4.6 m ahead, ~11.5 m up) for any facing. That height lands
	# above the third-person player silhouette and below the ceiling, readable
	# at combat distances without sliding off-screen as the boss turns.
	_direction_label.position = Vector3(0.2, 10.7, -4.1)
	_direction_label.visible = false
	_preview_root.add_child(_direction_label)

	# Floor arc chevrons around the boss showing the left -> right sweep path.
	_arc_root = Node3D.new()
	_arc_root.name = "SweepArcMarkers"
	_arc_root.top_level = true
	_arc_root.visible = false
	add_child(_arc_root)
	_arc_mat = _make_fx_mat(Color(1.0, 0.55, 0.16), 0.75, 6.0, true, true)
	var arc_mesh := BoxMesh.new()
	arc_mesh.size = Vector3(1.8, 0.06, 0.34)
	arc_mesh.material = _arc_mat
	for i in 14:
		var marker := MeshInstance3D.new()
		marker.name = "ArcMarker%02d" % i
		marker.mesh = arc_mesh
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_arc_root.add_child(marker)
		_arc_markers.append(marker)

	# ---- Firing beam (anchored, rotating like a giant jump rope) ----
	_beam_root = Node3D.new()
	_beam_root.name = "LaserBeam"
	_beam_root.top_level = true
	_beam_root.visible = false
	add_child(_beam_root)

	_core_mat = _make_fx_mat(Color(1.0, 0.94, 0.78), 1.0, 22.0, false, true)
	_core_mi = _make_beam_mesh(BEAM_RADIUS * 1.3, BEAM_LENGTH, _core_mat, 20)
	_core_mi.name = "BeamCore"
	_beam_root.add_child(_core_mi)

	_glow_mat = _make_fx_mat(Color(1.0, 0.28, 0.08), 0.5, 12.0, true, true)
	_glow_mi = _make_beam_mesh(GLOW_RADIUS * 1.25, BEAM_LENGTH, _glow_mat, 20)
	_glow_mi.name = "BeamGlow"
	_beam_root.add_child(_glow_mi)

	_halo_mat = _make_fx_mat(Color(1.0, 0.12, 0.04), 0.22, 6.0, true, true)
	_halo_mi = _make_beam_mesh(GLOW_RADIUS * 2.35, BEAM_LENGTH, _halo_mat, 18)
	_halo_mi.name = "BeamHalo"
	_beam_root.add_child(_halo_mi)

	# Turbulent plasma sheath that streams outward along the beam.
	_flow_mat = EnergyFx.material(&"beam", {"color": Color(1.0, 0.22, 0.06), "intensity": 3.5, "flow": 22.0})
	var flow_mesh := CylinderMesh.new()
	flow_mesh.top_radius = GLOW_RADIUS * 1.5
	flow_mesh.bottom_radius = GLOW_RADIUS * 1.5
	flow_mesh.height = BEAM_LENGTH
	flow_mesh.radial_segments = 24
	flow_mesh.rings = 1
	flow_mesh.cap_top = false
	flow_mesh.cap_bottom = false
	_flow_mi = MeshInstance3D.new()
	_flow_mi.name = "BeamFlow"
	_flow_mi.mesh = flow_mesh
	_flow_mi.material_override = _flow_mat
	_flow_mi.rotation.x = PI * 0.5
	_flow_mi.position = Vector3(0.0, 0.0, BEAM_LENGTH * 0.5)
	_flow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_root.add_child(_flow_mi)

	_wash_mat = _make_fx_mat(Color(1.0, 0.34, 0.08), 0.34, 5.0, true, true)
	_wash_mi = MeshInstance3D.new()
	_wash_mi.name = "BeamFloorWash"
	var wash_mesh := BoxMesh.new()
	wash_mesh.size = Vector3(3.6, 0.07, BEAM_LENGTH)
	wash_mesh.material = _wash_mat
	_wash_mi.mesh = wash_mesh
	_wash_mi.position = Vector3(0.0, 0.05 - BEAM_Y, BEAM_LENGTH * 0.5)
	_wash_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_root.add_child(_wash_mi)

	_muzzle_mat = _make_fx_mat(Color(1.0, 0.75, 0.35), 0.55, 14.0, true, true)
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 1.75
	flash_mesh.height = 3.5
	flash_mesh.radial_segments = 20
	flash_mesh.rings = 10
	flash_mesh.material = _muzzle_mat
	_muzzle_flash = MeshInstance3D.new()
	_muzzle_flash.name = "BeamTipFlash"
	_muzzle_flash.mesh = flash_mesh
	_muzzle_flash.position = Vector3(0.0, 0.0, BEAM_LENGTH)
	_muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam_root.add_child(_muzzle_flash)
	# Boiling impact fireball where the beam terminates.
	_tip_fire_mat = EnergyFx.material(&"fireball", {"intensity": 4.0, "turbulence": 2.4,
		"mid": Color(1.0, 0.3, 0.06), "cool": Color(0.5, 0.03, 0.01)})
	var tip_fire := MeshInstance3D.new()
	var tip_mesh := SphereMesh.new()
	tip_mesh.radius = 1.0
	tip_mesh.height = 2.0
	tip_mesh.radial_segments = 24
	tip_mesh.rings = 12
	tip_fire.mesh = tip_mesh
	tip_fire.material_override = _tip_fire_mat
	tip_fire.scale = Vector3.ONE * 1.4
	_muzzle_flash.add_child(tip_fire)

	for lz in [7.0, 19.0, 33.0]:
		var light := OmniLight3D.new()
		light.name = "BeamLight"
		light.position = Vector3(0.0, 1.5, lz)
		light.light_color = Color(1.0, 0.42, 0.14)
		light.light_energy = 0.0
		light.omni_range = 28.0
		light.omni_attenuation = 1.0
		light.shadow_enabled = false
		_beam_root.add_child(light)
		_lights.append(light)

	_sparks = _make_beam_sparks()
	_sparks.position = Vector3(0.0, 0.05 - BEAM_Y, BEAM_LENGTH * 0.5)
	_beam_root.add_child(_sparks)


func _make_beam_sparks() -> GPUParticles3D:
	var sparks := GPUParticles3D.new()
	sparks.name = "BeamFloorSparks"
	sparks.amount = 260
	sparks.lifetime = 0.55
	sparks.one_shot = false
	sparks.explosiveness = 0.0
	sparks.randomness = 0.65
	sparks.local_coords = false
	sparks.emitting = false
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.42, 0.06, BEAM_LENGTH * 0.5)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 55.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 9.0
	pm.gravity = Vector3(0.0, -13.0, 0.0)
	pm.scale_min = 0.12
	pm.scale_max = 0.42
	pm.color = Color(1.0, 0.78, 0.4, 1.0)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.98, 0.86, 1.0),
		Color(1.0, 0.56, 0.16, 0.95),
		Color(1.0, 0.14, 0.03, 0.0),
	])
	var ramp := GradientTexture1D.new()
	ramp.gradient = grad
	pm.color_ramp = ramp
	sparks.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.0, 0.82, 0.5, 1.0)
	mat.disable_receive_shadows = true
	quad.material = mat
	sparks.draw_pass_1 = quad
	return sparks


func _refresh_anchor() -> void:
	# Follow the boss transform every frame; fall back to last known anchor.
	if boss_node != null and is_instance_valid(boss_node) and boss_node.is_inside_tree():
		_last_yaw = boss_node.global_rotation.y
		var p: Vector3 = boss_node.global_transform * emitter_local
		_last_emitter = Vector3(p.x, _world_floor_y + BEAM_Y, p.z)
	if _emitter_root == null:
		return
	_emitter_root.global_position = _last_emitter
	_emitter_root.rotation = Vector3.ZERO


func _world_yaw_for_theta(theta: float) -> float:
	return _last_yaw + theta


func _place_anchored(node: Node3D, theta: float) -> void:
	node.global_position = _last_emitter
	node.rotation = Vector3(0.0, _world_yaw_for_theta(theta), 0.0)


func _update_beam_segment(theta: float) -> void:
	_place_anchored(_beam_root, theta)
	var dir := Vector3(sin(_world_yaw_for_theta(theta)), 0.0, cos(_world_yaw_for_theta(theta)))
	beam_origin = _last_emitter
	beam_end = beam_origin + dir * BEAM_LENGTH
	beam_angle_deg = rad_to_deg(theta)
	# Tangential sweep direction (theta decreases from boss-left to boss-right).
	var tan_angle: float = _world_yaw_for_theta(theta + (PI * 0.5 if _returning else -PI * 0.5))
	_sweep_tangent = Vector3(sin(tan_angle), 0.0, cos(tan_angle)).normalized()


func _physics_process(delta: float) -> void:
	elapsed += delta
	if _find_player_cd > 0.0:
		_find_player_cd = maxf(0.0, _find_player_cd - delta)
	match phase:
		PHASE_CHARGE:
			var k: float = clampf(elapsed / CHARGE_TIME, 0.0, 1.0)
			_refresh_anchor()
			_place_anchored(_preview_root, deg_to_rad(SWEEP_START_DEG))
			_update_emitter_visuals(k)
			_update_preview_visuals(k)
			if elapsed >= CHARGE_TIME:
				_enter_fire()
		PHASE_FIRE:
			var sweep_t: float = SWEEP_TIME / (return_speed if _returning else sweep_speed)
			var k: float = clampf(elapsed / sweep_t, 0.0, 1.0)
			_refresh_anchor()
			var theta: float = lerp(deg_to_rad(SWEEP_START_DEG), deg_to_rad(SWEEP_END_DEG), (1.0 - k) if _returning else k)
			_update_beam_segment(theta)
			_update_emitter_visuals(1.0, true)
			_update_fire_visuals(k)
			_check_laser_hit()
			_prev_fire_theta = theta
			_prev_fire_valid = true
			_destroy_along_beam()
			if elapsed >= sweep_t:
				if return_sweep and not _returning:
					# Double-dutch: brief hang at the far end, then sweep back.
					_returning = true
					elapsed = -0.18
					hit_player = false
					_jumped_this_pass = false
					_play_audio(&"warden_beam", 0.0, 1.15)
				elif elapsed >= sweep_t:
					_enter_fade()
		PHASE_FADE:
			var k: float = clampf(elapsed / FADE_TIME, 0.0, 1.0)
			_refresh_anchor()
			_update_beam_segment(deg_to_rad(SWEEP_END_DEG))
			_update_fade_visuals(k)
			if elapsed >= FADE_TIME:
				queue_free()


func _update_emitter_visuals(k: float, firing: bool = false) -> void:
	var pulse: float = 0.5 + 0.5 * sin(elapsed * 26.0)
	var flicker: float = 0.82 + 0.18 * sin(elapsed * 41.0)
	var charge_scale: float = (0.42 + 1.1 * k) * (0.92 + 0.08 * flicker)
	if firing:
		charge_scale = 1.16 + 0.10 * flicker
	_emitter_orb.scale = Vector3.ONE * charge_scale
	_emitter_mat.albedo_color = Color(1.0, 0.55, 0.18, 0.42 + 0.48 * k)
	_emitter_mat.emission_energy_multiplier = 3.0 + (14.0 if not firing else 16.0) * k * flicker

	_emitter_column.visible = not firing
	_emitter_column.scale = Vector3(0.7 + 0.6 * k, 0.35 + 0.65 * k, 0.7 + 0.6 * k)
	_emitter_column_mat.albedo_color = Color(1.0, 0.38, 0.1, 0.08 + 0.26 * k)
	_emitter_column_mat.emission_energy_multiplier = 2.0 + 8.0 * k * flicker

	_beacon_ring.scale = Vector3.ONE * (0.7 + 0.9 * k + 0.08 * pulse)
	_beacon_mat.albedo_color = Color(1.0, 0.7, 0.3, 0.35 + 0.5 * k)
	_beacon_mat.emission_energy_multiplier = 3.0 + 10.0 * k * flicker
	_beacon_ring.rotation.y = elapsed * 2.4

	_emitter_light.light_energy = (3.0 + 22.0 * k) * flicker
	_emitter_light.omni_range = 24.0 + 22.0 * k


func _update_preview_visuals(k: float) -> void:
	var pulse: float = 0.5 + 0.5 * sin(elapsed * 26.0)
	var flicker: float = 0.82 + 0.18 * sin(elapsed * 41.0)
	var thick: float = 0.09 + 0.15 * k + 0.04 * pulse * k
	_preview_mi.scale = Vector3(thick, 1.0, thick)
	_preview_mat.albedo_color = Color(1.0, 0.32, 0.08, 0.38 + 0.52 * k)
	_preview_mat.emission_energy_multiplier = 3.0 + 12.0 * k * flicker
	_preview_floor_mat.albedo_color = Color(1.0, 0.42, 0.12, 0.14 + 0.42 * k)
	_preview_floor_mat.emission_energy_multiplier = 1.5 + 5.5 * k
	var label_col: Color = _direction_label.modulate
	label_col.a = 0.55 + 0.45 * k
	_direction_label.modulate = label_col
	_update_arc_markers(k)


func _update_arc_markers(k: float) -> void:
	if _arc_root == null:
		return
	_arc_root.visible = true
	_arc_mat.emission_energy_multiplier = 2.0 + 7.0 * k
	_arc_mat.albedo_color = Color(1.0, 0.55, 0.16, 0.28 + 0.48 * k)
	var count: int = _arc_markers.size()
	if count <= 0:
		return
	var start_rad: float = deg_to_rad(SWEEP_START_DEG)
	var end_rad: float = deg_to_rad(SWEEP_END_DEG)
	var floor_local_y: float = _world_floor_y + 0.075
	for i in count:
		var frac: float = float(i) / float(maxi(count - 1, 1))
		var theta: float = lerpf(start_rad, end_rad, frac)
		var a: float = _last_yaw + theta
		var radius: float = 10.5
		var pos := _last_emitter + Vector3(sin(a), 0.0, cos(a)) * radius
		pos.y = floor_local_y
		var marker: MeshInstance3D = _arc_markers[i]
		marker.global_position = pos
		# Align the long bar along the sweep tangent, pulsing in a traveling wave.
		marker.rotation = Vector3(0.0, PI + a, 0.0)
		var wave: float = 0.55 + 0.45 * sin(elapsed * 8.5 - float(i) * 0.7)
		marker.scale = Vector3(0.8 + 0.55 * wave, 1.0, 0.8 + 0.5 * wave)


func _enter_fire() -> void:
	phase = PHASE_FIRE
	elapsed = 0.0
	_prev_fire_valid = false
	_preview_root.visible = false
	_arc_root.visible = false
	_beam_root.visible = true
	_sparks.emitting = true
	_play_audio(&"warden_beam", 0.0, 1.0)
	laser_fired.emit()
	_refresh_anchor()
	_update_beam_segment(deg_to_rad(SWEEP_START_DEG))
	_update_emitter_visuals(1.0, true)
	_update_fire_visuals(0.0)
	_check_laser_hit()
	_destroy_along_beam()


func _update_fire_visuals(_k: float) -> void:
	var flicker: float = 0.86 + 0.14 * sin(elapsed * 47.0)
	# Short eased ignition: the beam blooms from a thin core to full thickness
	# and its tip flash swells in, so firing never pops on abruptly.
	var ik: float = clampf(elapsed / 0.16, 0.0, 1.0)
	var ignite: float = ik * ik * (3.0 - 2.0 * ik)
	var thick: float = 0.32 + 0.68 * ignite
	_core_mi.scale = Vector3(thick, 1.0, thick)
	var glow_thick: float = 0.45 + 0.55 * ignite
	_glow_mi.scale = Vector3(glow_thick, 1.0, glow_thick)
	var halo_thick: float = 0.55 + 0.45 * ignite
	_halo_mi.scale = Vector3(halo_thick, 1.0, halo_thick)
	_core_mat.emission_energy_multiplier = (16.0 + 12.0 * flicker) * (0.45 + 0.55 * ignite)
	_glow_mat.emission_energy_multiplier = (8.0 + 7.0 * flicker) * (0.45 + 0.55 * ignite)
	_glow_mat.albedo_color = Color(1.0, 0.28, 0.08, 0.42 + 0.16 * flicker)
	_halo_mat.emission_energy_multiplier = (4.0 + 3.0 * flicker) * (0.45 + 0.55 * ignite)
	_wash_mat.albedo_color = Color(1.0, 0.34, 0.08, 0.28 + 0.14 * flicker)
	_wash_mat.emission_energy_multiplier = 3.5 + 3.0 * flicker
	_muzzle_mat.emission_energy_multiplier = (10.0 + 9.0 * flicker) * (0.45 + 0.55 * ignite)
	_muzzle_flash.scale = Vector3.ONE * (0.85 + 0.2 * flicker) * (0.35 + 0.65 * ignite)
	for light in _lights:
		light.light_energy = (17.0 + 7.0 * flicker) * (0.55 + 0.45 * ignite)
	_flow_mat.set_shader_parameter(&"fade", ignite)
	_flow_mi.scale = Vector3(glow_thick, 1.0, glow_thick)
	_tip_fire_mat.set_shader_parameter(&"fade", ignite)


func _enter_fade() -> void:
	laser_finished.emit(_any_hit)
	phase = PHASE_FADE
	elapsed = 0.0
	_sparks.emitting = false


func _update_fade_visuals(k: float) -> void:
	var fade: float = clampf(1.0 - k, 0.0, 1.0)
	_core_mat.albedo_color = Color(1.0, 0.94, 0.78, fade)
	_core_mat.emission_energy_multiplier = 22.0 * fade
	_glow_mat.albedo_color = Color(1.0, 0.28, 0.08, 0.5 * fade)
	_glow_mat.emission_energy_multiplier = 12.0 * fade
	_halo_mat.albedo_color = Color(1.0, 0.12, 0.04, 0.22 * fade)
	_halo_mat.emission_energy_multiplier = 6.0 * fade
	_wash_mat.albedo_color = Color(1.0, 0.34, 0.08, 0.34 * fade)
	_muzzle_mat.albedo_color = Color(1.0, 0.75, 0.35, 0.55 * fade)
	_muzzle_mat.emission_energy_multiplier = 14.0 * fade
	_muzzle_flash.scale = Vector3.ONE * maxf(0.04, 0.95 * fade)
	_core_mi.scale = Vector3(maxf(0.15, fade), 1.0, maxf(0.15, fade))
	_glow_mi.scale = Vector3(maxf(0.15, fade), 1.0, maxf(0.15, fade))
	_halo_mi.scale = Vector3(maxf(0.15, fade), 1.0, maxf(0.15, fade))
	_flow_mat.set_shader_parameter(&"fade", fade)
	_tip_fire_mat.set_shader_parameter(&"fade", fade)
	for light in _lights:
		light.light_energy = 22.0 * fade * 0.5
	_emitter_orb.scale = Vector3.ONE * maxf(0.2, 1.2 * fade)
	_emitter_mat.albedo_color = Color(1.0, 0.55, 0.18, 0.9 * fade)
	_emitter_mat.emission_energy_multiplier = 22.0 * fade
	_beacon_mat.albedo_color = Color(1.0, 0.7, 0.3, 0.7 * fade)
	_beacon_mat.emission_energy_multiplier = 8.0 * fade
	_emitter_light.light_energy = 22.0 * fade * 0.5


func _closest_point_on_beam_xz(origin: Vector3, beam_end_pos: Vector3, ppos: Vector3) -> Vector2:
	var a := Vector2(origin.x, origin.z)
	var b := Vector2(beam_end_pos.x, beam_end_pos.z)
	var p := Vector2(ppos.x, ppos.z)
	var ab: Vector2 = b - a
	var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return a + ab * t


func _check_laser_hit() -> void:
	if hit_player or phase != PHASE_FIRE:
		return
	if target_player == null or not is_instance_valid(target_player):
		# Throttle tree-wide player searches so a missing target never causes a
		# per-tick traversal hitch.
		if _find_player_cd > 0.0:
			return
		_find_player_cd = 0.5
		target_player = _find_player()
	if target_player == null or not is_instance_valid(target_player):
		return
	if not target_player.is_inside_tree():
		return
	var ppos: Vector3 = target_player.global_position
	# Vertical capsule vs low beam band. Player origin is the capsule bottom.
	var feet_y: float = ppos.y
	var head_y: float = feet_y + PLAYER_HEIGHT
	var beam_center_y: float = beam_origin.y
	var beam_top_y: float = beam_center_y + HIT_HALF_THICKNESS
	var beam_bottom_y: float = beam_center_y - HIT_HALF_THICKNESS
	if feet_y >= beam_top_y:
		# Airborne over the beam line: a clean jump if the beam is under us.
		if not _jumped_this_pass and feet_y < beam_top_y + 2.6:
			var cpj: Vector2 = _closest_point_on_beam_xz(beam_origin, beam_end, ppos)
			if Vector2(ppos.x, ppos.z).distance_to(cpj) <= HIT_HALF_WIDTH + PLAYER_RADIUS + 0.9:
				_jumped_this_pass = true
				laser_jumped.emit()
		return
	if head_y <= beam_bottom_y:
		return
	# Closest point on the current horizontal beam segment to the player (XZ).
	var cp: Vector2 = _closest_point_on_beam_xz(beam_origin, beam_end, ppos)
	if Vector2(ppos.x, ppos.z).distance_to(cp) > HIT_HALF_WIDTH + PLAYER_RADIUS:
		# Fast sweeps travel ~1.3 m per tick near max range, so also test the
		# previous tick's beam angle; this closes any angular tunnelling gap
		# between physics samples.
		var prev_hit := false
		if _prev_fire_valid:
			var pdir := Vector3(sin(_world_yaw_for_theta(_prev_fire_theta)), 0.0, cos(_world_yaw_for_theta(_prev_fire_theta)))
			var prev_end: Vector3 = _last_emitter + pdir * BEAM_LENGTH
			var cp_prev: Vector2 = _closest_point_on_beam_xz(_last_emitter, prev_end, ppos)
			if Vector2(ppos.x, ppos.z).distance_to(cp_prev) <= HIT_HALF_WIDTH + PLAYER_RADIUS:
				prev_hit = true
				cp = cp_prev
		if not prev_hit:
			return
	hit_player = true
	_any_hit = true
	# Origin sits just behind the beam along its sweep direction for knockback.
	var hit_origin: Vector3 = Vector3(cp.x, beam_center_y, cp.y) - _sweep_tangent * 2.4
	if target_player.has_method(&"apply_laser_damage"):
		target_player.rpc(&"apply_laser_damage", damage, hit_origin)
	_play_audio(&"laser_hit", -5.0, 1.0)
	laser_hit_player.emit()


func _destroy_along_beam() -> void:
	if phase != PHASE_FIRE:
		return
	var impulse_dir: Vector3 = _sweep_tangent.normalized()
	var host: Node = host_node
	if host == null or not is_instance_valid(host):
		host = null
		if boss_node != null and is_instance_valid(boss_node):
			host = boss_node.get_parent()
	if host == null or not is_instance_valid(host):
		host = get_parent()
	if host != null and is_instance_valid(host) and host.has_method(&"destroy_obstacles_along_segment"):
		host.call(&"destroy_obstacles_along_segment", beam_origin, beam_end, DESTROY_HALF_WIDTH, impulse_dir)
		return
	# Also look up the ancestor chain (owner / datacenter) before falling back.
	var ancestor: Node = host
	while ancestor != null:
		if ancestor.has_method(&"destroy_obstacles_along_segment"):
			ancestor.call(&"destroy_obstacles_along_segment", beam_origin, beam_end, DESTROY_HALF_WIDTH, impulse_dir)
			return
		ancestor = ancestor.get_parent()
	_destroy_along_beam_fallback(impulse_dir)


func _destroy_along_beam_fallback(impulse_dir: Vector3) -> void:
	if not is_inside_tree():
		return
	var a := Vector2(beam_origin.x, beam_origin.z)
	var b := Vector2(beam_end.x, beam_end.z)
	var ab: Vector2 = b - a
	var len2: float = maxf(ab.length_squared(), 0.0001)
	for node in get_tree().get_nodes_in_group(&"destructible_obstacles"):
		if node == null or not is_instance_valid(node) or not (node is Node3D):
			continue
		if node.has_method(&"is_destroyed") and node.is_destroyed():
			continue
		var n3d: Node3D = node as Node3D
		var center: Vector3
		if n3d.has_method(&"get_center_world"):
			center = n3d.call(&"get_center_world")
		else:
			center = n3d.global_position + Vector3(0.0, 1.5, 0.0)
		var q := Vector2(center.x, center.z)
		var t: float = clampf((q - a).dot(ab) / len2, 0.0, 1.0)
		var cp2: Vector2 = a + ab * t
		var probe := Vector3(cp2.x, center.y, cp2.y)
		var dist: float
		if n3d.has_method(&"distance_to_point"):
			dist = n3d.distance_to_point(probe)
		else:
			dist = probe.distance_to(center)
		if dist > DESTROY_HALF_WIDTH + 0.2:
			continue
		var impact := Vector3(cp2.x, minf(center.y, 1.6), cp2.y)
		if n3d.has_method(&"destroy"):
			n3d.call(&"destroy", impact, impulse_dir, DESTROY_FORCE)
		elif n3d.has_method(&"take_damage"):
			n3d.call(&"take_damage", 100000.0, impact)


func _find_player() -> Node3D:
	if not is_inside_tree():
		return null
	return _find_player_recursive(get_tree().root)


func _find_player_recursive(node: Node) -> Node3D:
	if node is Player:
		return node
	for child in node.get_children():
		var found: Node3D = _find_player_recursive(child)
		if found != null:
			return found
	return null
