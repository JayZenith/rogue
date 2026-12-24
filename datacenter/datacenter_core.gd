extends StaticBody3D
## "Genesis Core": shootable circular core machine at the far end of the datacenter.
## Player bullets collide with this StaticBody3D (layer 1) and call `hit()`
## through the bullet script's `collider.hit.rpc()`. After `hits_required`
## hits the machine opens up and emits `activated`, which wakes the giant robot.

signal hit_taken(hits_taken: int, hits_required: int)
signal activated()

@export var hits_required: int = 10

var hits_taken: int = 0
var is_activated: bool = false
var activation_time: float = 0.0

var _core_mat: StandardMaterial3D
var _orb_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _base_ring_mat: StandardMaterial3D
var _led_on_mat: StandardMaterial3D
var _led_off_mat: StandardMaterial3D
var _armor_mat: StandardMaterial3D

var _shell: MeshInstance3D
var _orb: MeshInstance3D
var _light: OmniLight3D
var _spinners: Array[Node3D] = []
var _spin_speeds: Array[float] = []
var _panels: Array[Node3D] = []
var _panel_angles: Array[float] = []
var _indicators: Array[MeshInstance3D] = []

var _t: float = 0.0
var _flicker: float = 0.0
var _charge_sound: AudioStreamPlayer3D


func _ready() -> void:
	_build()
	_update_damage_visuals()


func _build() -> void:
	collision_layer = 1
	collision_mask = 0

	# Shootable collision: big cylinder around the glowing core.
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 5.3
	shape.height = 10.5
	col.shape = shape
	col.position = Vector3(0.0, 5.25, 0.0)
	add_child(col)

	_core_mat = _emissive_mat(Color(0.05, 0.5, 0.7), Color(0.1, 0.8, 1.0), 2.2, 0.35)
	_orb_mat = _emissive_mat(Color(0.6, 0.95, 1.0), Color(0.55, 0.92, 1.0), 4.5, 0.1)
	_ring_mat = _emissive_mat(Color(0.02, 0.2, 0.3), Color(0.15, 0.75, 1.0), 3.2, 0.6)
	_base_ring_mat = _emissive_mat(Color(0.02, 0.12, 0.2), Color(0.12, 0.65, 1.0), 2.4, 0.7)
	_armor_mat = StandardMaterial3D.new()
	_armor_mat.albedo_color = Color(0.06, 0.07, 0.09)
	_armor_mat.metallic = 0.85
	_armor_mat.roughness = 0.3

	_led_on_mat = _emissive_mat(Color(1.0, 0.25, 0.1), Color(1.0, 0.2, 0.06), 7.0, 0.2)
	_led_off_mat = _emissive_mat(Color(0.05, 0.06, 0.08), Color(0.1, 0.2, 0.3), 0.15, 0.75)

	# Base plinth and glowing floor ring.
	_add_cylinder(8.2, 8.6, 0.36, Vector3(0.0, 0.18, 0.0), _armor_mat)
	_add_cylinder(7.3, 7.3, 0.08, Vector3(0.0, 0.4, 0.0), _base_ring_mat)
	_add_cylinder(6.9, 6.9, 0.1, Vector3(0.0, 0.44, 0.0), _armor_mat)

	# Main glowing shell.
	_shell = MeshInstance3D.new()
	var shell_mesh := CylinderMesh.new()
	shell_mesh.top_radius = 4.1
	shell_mesh.bottom_radius = 4.8
	shell_mesh.height = 9.0
	shell_mesh.radial_segments = 40
	shell_mesh.rings = 4
	shell_mesh.material = _core_mat
	_shell.mesh = shell_mesh
	_shell.position = Vector3(0.0, 4.9, 0.0)
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shell)

	# Bright inner orb.
	_orb = MeshInstance3D.new()
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 3.1
	orb_mesh.height = 6.2
	orb_mesh.radial_segments = 40
	orb_mesh.rings = 20
	orb_mesh.material = _orb_mat
	_orb.mesh = orb_mesh
	_orb.position = Vector3(0.0, 6.4, 0.0)
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_orb)

	# Rotating emissive rings around the core.
	var ring_defs: Array = [
		[5.3, 5.62, Vector3(0.45, 0.0, 0.25), 0.35],
		[6.1, 6.32, Vector3(-0.35, 0.0, 0.55), -0.25],
		[6.9, 7.08, Vector3(0.15, 0.0, -0.5), 0.18],
	]
	for def in ring_defs:
		var pivot := Node3D.new()
		pivot.position = Vector3(0.0, 5.6, 0.0)
		pivot.rotation = def[2]
		add_child(pivot)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = def[0]
		torus.outer_radius = def[1]
		torus.rings = 64
		torus.ring_segments = 12
		torus.material = _ring_mat
		ring.mesh = torus
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(ring)
		_spinners.append(ring)
		_spin_speeds.append(def[3])

	# Armor panels that swing open on activation.
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(3.5, 7.6, 0.9)
	panel_mesh.material = _armor_mat
	var panel_strip_mesh := BoxMesh.new()
	panel_strip_mesh.size = Vector3(2.2, 0.34, 0.14)
	panel_strip_mesh.material = _ring_mat
	for i in 6:
		var angle: float = TAU * float(i) / 6.0
		var pivot := Node3D.new()
		pivot.position = Vector3(0.0, 5.0, 0.0)
		pivot.rotation.y = angle
		add_child(pivot)
		var panel := MeshInstance3D.new()
		panel.mesh = panel_mesh
		panel.position = Vector3(0.0, 0.0, 5.0)
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(panel)
		for side in [-1.0, 1.0]:
			var strip := MeshInstance3D.new()
			strip.mesh = panel_strip_mesh
			strip.position = Vector3(0.0, 2.5 * side, 5.47)
			strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(strip)
		_panels.append(pivot)
		_panel_angles.append(angle)

	# Indicator lights: one per hit required (10), turn red as the core takes damage.
	var led_mesh := BoxMesh.new()
	led_mesh.size = Vector3(0.8, 0.26, 0.18)
	for i in hits_required:
		var angle: float = TAU * float(i) / float(hits_required)
		var led := MeshInstance3D.new()
		led.mesh = led_mesh
		led.material_override = _led_off_mat
		led.position = Vector3(sin(angle) * 8.95, 0.78, cos(angle) * 8.95)
		led.rotation.y = angle
		led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(led)
		_indicators.append(led)

	# A small post on top for silhouette.
	_add_cylinder(0.8, 1.2, 2.0, Vector3(0.0, 10.3, 0.0), _armor_mat)
	_add_cylinder(0.35, 0.35, 1.6, Vector3(0.0, 12.0, 0.0), _ring_mat)

	_light = OmniLight3D.new()
	_light.position = Vector3(0.0, 7.5, 2.5)
	_light.light_color = Color(0.2, 0.78, 1.0)
	_light.light_energy = 4.0
	_light.omni_range = 30.0
	_light.omni_attenuation = 1.3
	_light.shadow_enabled = false
	add_child(_light)

	_charge_sound = AudioStreamPlayer3D.new()
	_charge_sound.bus = &"SFX"
	_charge_sound.unit_size = 26.0
	_charge_sound.max_distance = 140.0
	var sound_path: String = "res://enemies/red_robot/audio/charge.wav"
	if ResourceLoader.exists(sound_path):
		_charge_sound.stream = load(sound_path)
	add_child(_charge_sound)


func _emissive_mat(albedo: Color, emission: Color, energy: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = 0.3
	mat.emission_enabled = true
	mat.emission = emission
	mat.emission_energy_multiplier = energy
	return mat


func _add_cylinder(top_r: float, bottom_r: float, height: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = 40
	mesh.rings = 2
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Called by player bullets (`collider.hit.rpc()` in bullet.gd).
@rpc("call_local")
func hit() -> void:
	if not multiplayer.is_server():
		return
	if is_activated:
		return
	hits_taken += 1
	_flicker = 1.0
	_update_damage_visuals()
	hit_taken.emit(hits_taken, hits_required)
	if hits_taken >= hits_required:
		_activate()


func get_damage_ratio() -> float:
	return clampf(float(hits_taken) / float(maxi(hits_required, 1)), 0.0, 1.0)


func _update_damage_visuals() -> void:
	var ratio: float = get_damage_ratio()
	var col := Color(0.1, 0.8, 1.0)
	if ratio <= 0.5:
		col = col.lerp(Color(1.0, 0.62, 0.1), ratio * 2.0)
	else:
		col = Color(1.0, 0.62, 0.1).lerp(Color(1.0, 0.12, 0.05), (ratio - 0.5) * 2.0)
	_core_mat.emission = col
	_ring_mat.emission = col
	_base_ring_mat.emission = col
	_orb_mat.emission = col.lerp(Color(1.0, 0.9, 0.75), 0.35)
	_light.light_color = col
	_led_on_mat.emission = Color(1.0, 0.2, 0.06)
	for i in _indicators.size():
		_indicators[i].material_override = _led_on_mat if i < hits_taken else _led_off_mat


func _activate() -> void:
	is_activated = true
	activation_time = 0.0
	set_deferred("collision_layer", 0)
	_light.light_color = Color(1.0, 0.35, 0.15)

	# Swing armor panels outward to "open" the machine.
	for i in _panels.size():
		var pivot: Node3D = _panels[i]
		var angle: float = _panel_angles[i]
		var dir := Vector3(sin(angle), 0.0, cos(angle))
		var tween := create_tween().set_parallel(true)
		tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(pivot, ^"position", dir * 4.4, 2.6)
		var sign_dir: float = 1.0 if i % 2 == 0 else -1.0
		tween.tween_property(pivot, ^"rotation:y", angle + 0.75 * sign_dir, 2.6)

	# Retract shell and orb so the giant robot can rise out of the core.
	var inner := create_tween().set_parallel(true)
	inner.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	inner.tween_property(_shell, ^"scale", Vector3(0.12, 0.8, 0.12), 1.8)
	inner.tween_property(_orb, ^"scale", Vector3(0.12, 0.12, 0.12), 1.5)
	inner.tween_property(_shell, ^"position:y", 2.6, 1.8)

	if _charge_sound.stream != null:
		_charge_sound.play()

	activated.emit()


func _process(delta: float) -> void:
	_t += delta
	_flicker = maxf(0.0, _flicker - delta * 4.5)

	if is_activated:
		activation_time += delta
		var speed_scale: float = 1.0 + minf(activation_time * 1.8, 12.0)
		for i in _spinners.size():
			_spinners[i].rotate_y(_spin_speeds[i] * speed_scale * delta)
		var pulse: float = 0.5 + 0.5 * sin(_t * 9.0)
		var fade: float = clampf(1.0 - activation_time * 0.3, 0.0, 1.0)
		_core_mat.emission_energy_multiplier = 1.0 + 2.5 * fade + _flicker * 6.0
		_orb_mat.emission_energy_multiplier = 1.5 + 5.0 * fade + _flicker * 9.0
		_ring_mat.emission_energy_multiplier = 4.0 + 2.5 * pulse + _flicker * 6.0
		_base_ring_mat.emission_energy_multiplier = 3.0 + pulse
		_light.light_energy = 5.0 + 2.5 * pulse + _flicker * 6.0
		_light.light_color = Color(1.0, 0.28 + 0.12 * pulse, 0.12)
	else:
		for i in _spinners.size():
			_spinners[i].rotate_y(_spin_speeds[i] * delta)
		var ratio: float = get_damage_ratio()
		_core_mat.emission_energy_multiplier = 2.2 + 0.35 * sin(_t * 2.4) + _flicker * 9.0
		_orb_mat.emission_energy_multiplier = 4.5 + 0.6 * sin(_t * 3.1) + _flicker * 12.0
		_ring_mat.emission_energy_multiplier = 3.2 + 0.9 * sin(_t * 4.0 + ratio * 8.0) + _flicker * 7.0
		_base_ring_mat.emission_energy_multiplier = 2.4 + 0.5 * sin(_t * 2.0) + _flicker * 4.0
		_light.light_energy = 4.0 + 0.6 * sin(_t * 2.5) + _flicker * 8.0
		_orb.rotate_y(delta * 0.25)
