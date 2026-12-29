extends Node3D
## A tablet on a box between the two of them. Everything the next version of him
## does differently, one line each. None of it is switched on until she has been
## through it, and she goes at the speed people go.

const BLUE := Color(0.25, 0.62, 1.0)
const GOLD := Color(1.0, 0.66, 0.24)
const PALE := Color(0.75, 0.90, 1.0)
const DIM := Color(0.46, 0.56, 0.68)
const LEFT: float = -0.236 ## his end
const RIGHT: float = 0.236 ## hers
const ROWS: Array = [[10, "WALKS QUIETER"], [11, "READS A PAGE AT A TIME"], [12, "ASKS ADA LESS OFTEN"], [13, "REMEMBERS LONGER"], [14, "GRIPS SOFTER"]]

var _row: Dictionary = {} ## number -> [its words, its mark, the bar under it]
var _how_many: Label3D
var _page: Node3D
var _press: Label3D


func _ready() -> void:
	_box(self, Vector3(0.40, 0.012, 0.53), Vector3(0, -0.007, 0), _mat(Color(0.035, 0.037, 0.042), 0.35))
	_box(self, Vector3(0.385, 0.002, 0.515), Vector3(0, 0.0, 0), _mat(Color(0.012, 0.02, 0.034), 0.16, 0.5))
	_box(self, Vector3(0.34, 0.115, 0.42), Vector3(0, -0.071, 0), _mat(Color(0.30, 0.22, 0.14), 0.85))
	_page = Node3D.new()
	add_child(_page)
	_flat("PACE   VERSION 2", 46, Vector3(0.158, 0.003, LEFT), PALE, -1)
	_flat("CHANGED LINES   212", 30, Vector3(0.118, 0.003, LEFT), DIM, -1)
	_how_many = _flat("ADA HAS CHECKED   10", 30, Vector3(0.118, 0.003, RIGHT), GOLD, 1)
	_box(_page, Vector3(0.0012, 0.0008, 0.472), Vector3(0.097, 0.002, 0), _mat(Color(0.3, 0.42, 0.55), 0.5, 1.0))
	for k in ROWS.size():
		var n: int = ROWS[k][0]
		var x: float = _x(n)
		var bar := _box(_page, Vector3(0.044, 0.0006, 0.486), Vector3(x, 0.0015, 0), _mat(Color(0.05, 0.10, 0.17), 0.5, 1.0))
		bar.visible = false
		_row[n] = [_flat("%d   %s" % [n, ROWS[k][1]], 34, Vector3(x, 0.003, LEFT), DIM, -1), _flat("", 30, Vector3(x, 0.003, RIGHT), BLUE, 1), bar]
	check(10)
	on(11)


func _x(n: int) -> float:
	return 0.062 - 0.050 * float(n - 10)


## The end of that line nearest to whoever is pointing at it (0 him, 1 her).
func point(who: int, n: int) -> Vector3:
	return to_global(Vector3(_x(n) - 0.012, 0.004, (LEFT - 0.004) if who == 0 else (RIGHT - 0.05)))


## This is the one they are on.
func on(n: int) -> void:
	for k: int in _row:
		(_row[k][2] as Node3D).visible = k == n
		if (_row[k][1] as Label3D).text == "":
			(_row[k][0] as Label3D).modulate = Color(1.0, 1.0, 1.0) if k == n else DIM


func check(n: int) -> void:
	(_row[n][1] as Label3D).text = "CHECKED"
	(_row[n][0] as Label3D).modulate = BLUE
	_how_many.text = "ADA HAS CHECKED   %d" % n


func take_out(n: int) -> void:
	(_row[n][1] as Label3D).text = "TAKEN OUT"
	(_row[n][1] as Label3D).modulate = GOLD
	(_row[n][0] as Label3D).modulate = Color(0.5, 0.36, 0.2)
	_box(_page, Vector3(0.0016, 0.0008, 0.27), Vector3(_x(n), 0.0042, LEFT + 0.135), _mat(GOLD, 0.5, 2.0))
	_how_many.text = "ADA HAS CHECKED   %d" % n


func _mat(c: Color, rough: float, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func _box(to: Node3D, size: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	to.add_child(mi)
	return mi


func _flat(text: String, size: int, at: Vector3, c: Color, side: int = 0) -> Label3D:
	var l := Label3D.new()
	l.font = preload("res://player/thin_bar.gd").lettering()
	l.text = text
	l.font_size = size * 2
	l.pixel_size = 0.0002
	l.outline_size = 0
	l.shaded = false
	l.modulate = c
	l.horizontal_alignment = [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT][side + 1]
	l.basis = Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP)
	l.position = at
	_page.add_child(l)
	return l


# ---------------------------------------------------------------- nine days later
## What she has been given to read, and how far she got.
func sign_off() -> void:
	for n: Node in _page.get_children():
		n.queue_free()
	_flat("PACE   VERSION 21", 44, Vector3(0.150, 0.003, -0.128), PALE)
	_flat("READY", 34, Vector3(0.112, 0.003, -0.128), BLUE)
	_flat("CHANGED LINES", 34, Vector3(0.050, 0.003, -0.128), Color(0.6, 0.72, 0.85))
	_flat("9,000,000", 66, Vector3(0.010, 0.003, -0.128), PALE)
	_flat("HUMAN REVIEW", 34, Vector3(-0.060, 0.003, -0.128), Color(0.6, 0.72, 0.85))
	_flat("INCOMPLETE", 52, Vector3(-0.100, 0.003, -0.128), GOLD)
	_box(self, Vector3(0.12, 0.002, 0.20), Vector3(0, 0.001, 0.128), _mat(Color(0.20, 0.13, 0.05), 0.5, 1.0))
	_press = _flat("APPROVE\nVERSION 21", 52, Vector3(0, 0.004, 0.128), GOLD)


func signed() -> void:
	_press.text = "APPROVED\nONE VERSION"
	_press.modulate = Color(0.5, 1.0, 0.65)
