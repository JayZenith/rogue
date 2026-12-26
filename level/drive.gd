extends Node3D
## All of it, on something you can hold. Trillions of numbers, and a label.

const Bar = preload("res://player/thin_bar.gd")
const RED := Color(1.0, 0.10, 0.04)

var _led: StandardMaterial3D
var _say: Label3D


## `lines` is what it says about itself.
func build(lines: String) -> void:
	_box(Vector3(0.115, 0.020, 0.165), Vector3.ZERO, _mat(Color(0.055, 0.058, 0.065), 0.75, 0.34))
	_box(Vector3(0.121, 0.010, 0.171), Vector3.ZERO, _mat(Color(0.20, 0.21, 0.23), 0.85, 0.28))
	_box(Vector3(0.034, 0.012, 0.016), Vector3(0, 0, 0.088), _mat(Color(0.5, 0.42, 0.2), 0.9, 0.3))
	_box(Vector3(0.098, 0.002, 0.120), Vector3(0, 0.0108, -0.012), _mat(Color(0.20, 0.195, 0.18), 0.0, 1.0))
	_led = _mat(Color(0.05, 0.01, 0.01), 0.0, 0.5)
	_led.emission_enabled = true
	_led.emission = RED
	_led.emission_energy_multiplier = 0.0
	_box(Vector3(0.010, 0.004, 0.010), Vector3(0.042, 0.011, 0.064), _led)
	_say = Label3D.new()
	_say.font = Bar.lettering()
	_say.font_size = 96
	_say.pixel_size = 0.000105
	_say.modulate = Color(0.0, 0.0, 0.0)
	_say.outline_size = 0
	_say.text = lines
	_say.position = Vector3(0, 0.0125, -0.012)
	_say.rotation = Vector3(-PI * 0.5, 0, 0)
	add_child(_say)


func write(lines: String) -> void:
	_say.text = lines


func light(k: float) -> void:
	_led.emission_energy_multiplier = k


func _mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


func _box(size: Vector3, at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	add_child(mi)
