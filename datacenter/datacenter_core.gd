extends StaticBody3D
## The machine the copy ran on, at the far end of the datacenter. It cannot be
## broken and does not need to be: it goes dark when somebody walks up to it, and
## there is nobody in it. `activated` is the Warden coming up from underneath.

signal activated()

var is_activated: bool = false
var power: float = 1.0 ## 1 running, 0 dead

var _core_mat: StandardMaterial3D
var _orb_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D
var _base_ring_mat: StandardMaterial3D
var _armor_mat: StandardMaterial3D

var _shell: MeshInstance3D
var _orb: MeshInstance3D
var _light: OmniLight3D
var _spinners: Array[Node3D] = []
var _spin_speeds: Array[float] = []

var _t: float = 0.0
var _dying: Tween


func _ready() -> void:
	_build()


func _build() -> void:
	collision_layer = 1
	collision_mask = 0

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

	# Armor panels.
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


## Every light in it goes out, not quite all at once.
func go_dark(secs: float = 1.2) -> void:
	if _dying != null:
		return
	_dying = create_tween()
	for step: Array in [[0.35, 0.12], [0.85, 0.10], [0.25, 0.18], [0.55, 0.12], [0.0, 0.48]]:
		_dying.tween_property(self, ^"power", step[0], secs * float(step[1]))


## The floor under it opens.
func _activate() -> void:
	is_activated = true
	set_deferred("collision_layer", 0)
	go_dark(0.3)
	activated.emit()


func _process(delta: float) -> void:
	_t += delta
	for i in _spinners.size():
		_spinners[i].rotate_y(_spin_speeds[i] * power * delta)
	_core_mat.emission_energy_multiplier = (2.2 + 0.35 * sin(_t * 2.4)) * power
	_orb_mat.emission_energy_multiplier = (4.5 + 0.6 * sin(_t * 3.1)) * power
	_ring_mat.emission_energy_multiplier = (3.2 + 0.9 * sin(_t * 4.0)) * power
	_base_ring_mat.emission_energy_multiplier = (2.4 + 0.5 * sin(_t * 2.0)) * power
	_light.light_energy = (4.0 + 0.6 * sin(_t * 2.5)) * power
	_orb.rotate_y(delta * 0.25 * power)
