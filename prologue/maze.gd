extends Node3D
## A tablet on a box, with the same maze on it twice: one end each.

const W: int = 11
const H: int = 7
const CELL: float = 0.0265
const BLUE := Color(0.25, 0.62, 1.0)
const GOLD := Color(1.0, 0.66, 0.24)

var answer: Array[Vector2i] = [] ## the way through
var wrong: Array[Vector2i] = [] ## the way she goes first
var turn_at: int = 0 ## how far along both agree
var _open: Dictionary = {}
var _line: Array[MeshInstance3D] = []
var _half: Array[Node3D] = []


func _ready() -> void:
	_carve()
	var dark := _mat(Color(0.035, 0.037, 0.042), 0.35)
	_box(self, Vector3(0.40, 0.012, 0.53), Vector3(0, -0.007, 0), dark)
	_box(self, Vector3(0.385, 0.002, 0.515), Vector3(0, 0.0, 0), _mat(Color(0.012, 0.02, 0.034), 0.16, 0.5))
	_box(self, Vector3(0.34, 0.115, 0.42), Vector3(0, -0.071, 0), _mat(Color(0.30, 0.22, 0.14), 0.85))
	_box(self, Vector3(0.33, 0.0008, 0.0012), Vector3(0, 0.0016, 0), _mat(Color(0.3, 0.42, 0.55), 0.5, 1.0))
	for k in 2:
		var half := Node3D.new()
		half.position = Vector3(0, 0.0018, -0.128 if k == 0 else 0.128)
		half.rotation.y = PI if k == 0 else 0.0
		add_child(half)
		_half.append(half)
		_walls(half)
		var mi := MeshInstance3D.new()
		mi.mesh = ImmediateMesh.new()
		mi.material_override = _mat(BLUE if k == 0 else GOLD, 0.5, 3.2)
		mi.position.y = 0.0008
		half.add_child(mi)
		_line.append(mi)
		for e: Vector2i in [answer[0], answer[-1]]:
			var ring := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.0068
			c.bottom_radius = 0.0068
			c.height = 0.0008
			ring.mesh = c
			ring.material_override = _mat(Color(0.85, 0.92, 1.0), 0.5, 1.4)
			ring.position = _spot(e)
			half.add_child(ring)


func _mat(c: Color, rough: float, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func _box(to: Node3D, size: Vector3, at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	to.add_child(mi)


func _carve() -> void:
	var rng := RandomNumberGenerator.new()
	for s in 400:
		rng.seed = 2027 + s
		_open.clear()
		var seen: Dictionary = {Vector2i.ZERO: true}
		var trail: Array[Vector2i] = [Vector2i.ZERO]
		while not trail.is_empty():
			var c: Vector2i = trail[-1]
			var ways: Array[Vector2i] = []
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = c + d
				if n.x >= 0 and n.y >= 0 and n.x < W and n.y < H and not seen.has(n):
					ways.append(n)
			if ways.is_empty():
				trail.pop_back()
				continue
			var to: Vector2i = ways[rng.randi() % ways.size()]
			seen[to] = true
			_open[[c, to]] = true
			_open[[to, c]] = true
			trail.append(to)
		answer = _way(Vector2i(0, H - 1), Vector2i(W - 1, 0))
		# It wants a wrong turning in the middle that goes on long enough to believe in.
		if answer.size() < 21 or answer.size() > 34:
			continue
		for y in H:
			for x in W:
				var w: Array[Vector2i] = _way(answer[0], Vector2i(x, y))
				var same: int = 0
				while same < w.size() and same < answer.size() and w[same] == answer[same]:
					same += 1
				if same > answer.size() / 3 and same < answer.size() * 2 / 3 and w.size() - same >= 5 and w.size() - same <= 9:
					wrong = w
					turn_at = same - 1
					return


func _way(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var back: Dictionary = {from: from}
	var next: Array[Vector2i] = [from]
	while not next.is_empty():
		var c: Vector2i = next.pop_front()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if _open.has([c, c + d]) and not back.has(c + d):
				back[c + d] = c
				next.append(c + d)
	var out: Array[Vector2i] = [to]
	while out[0] != from:
		out.push_front(back[out[0]])
	return out


func _spot(c: Vector2i) -> Vector3:
	return Vector3((float(c.x) - float(W - 1) * 0.5) * CELL, 0.0, (float(c.y) - float(H - 1) * 0.5) * CELL)


func _walls(to: Node3D) -> void:
	var m := _mat(Color(0.42, 0.56, 0.70), 0.5, 0.75)
	for y in range(-1, H):
		for x in range(-1, W):
			var c := Vector2i(x, y)
			var at: Vector3 = _spot(c)
			if x >= 0 and (y == -1 or y == H - 1 or not _open.has([c, c + Vector2i.DOWN])):
				_box(to, Vector3(CELL + 0.002, 0.0006, 0.002), at + Vector3(0, 0, CELL * 0.5), m)
			if y >= 0 and (x == -1 or x == W - 1 or not _open.has([c, c + Vector2i.RIGHT])):
				_box(to, Vector3(0.002, 0.0006, CELL + 0.002), at + Vector3(CELL * 0.5, 0, 0), m)


## Where along `way` (in cells) in the world, on the end belonging to `who` (0 it, 1 her).
func point(who: int, way: Array[Vector2i], f: float) -> Vector3:
	var i: int = clampi(int(f), 0, way.size() - 1)
	return _half[who].to_global(_spot(way[i]).lerp(_spot(way[mini(i + 1, way.size() - 1)]), clampf(f - float(i), 0.0, 1.0)))


func draw(who: int, way: Array[Vector2i], f: float) -> void:
	var im: ImmediateMesh = _line[who].mesh
	im.clear_surfaces()
	if f <= 0.01:
		return
	const R: float = 0.0034
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in mini(ceili(f), way.size() - 1):
		var a: Vector3 = _spot(way[i])
		var b: Vector3 = a.lerp(_spot(way[i + 1]), clampf(f - float(i), 0.0, 1.0))
		var lo := Vector3(minf(a.x, b.x) - R, 0, minf(a.z, b.z) - R)
		var hi := Vector3(maxf(a.x, b.x) + R, 0, maxf(a.z, b.z) + R)
		for v: Vector3 in [lo, Vector3(hi.x, 0, lo.z), hi, lo, hi, Vector3(lo.x, 0, hi.z)]:
			im.surface_set_normal(Vector3.UP)
			im.surface_add_vertex(v)
	im.surface_end()


# ---------------------------------------------------------------- nine days later: not a maze
var _press: Label3D


func _flat(text: String, size: int, at: Vector3, c: Color) -> Label3D:
	var l := Label3D.new()
	l.font = preload("res://player/thin_bar.gd").lettering()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.0004
	l.outline_size = 0
	l.shaded = false
	l.modulate = c
	l.basis = Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP)
	l.position = at
	add_child(l)
	return l


## What she has been given to read, and how far she got.
func sign_off() -> void:
	for h: Node3D in _half:
		h.visible = false
	_flat("UNIT-07   VERSION 2", 44, Vector3(0.135, 0.003, -0.128), Color(0.75, 0.90, 1.0))
	_flat("CHANGES TO REVIEW", 34, Vector3(0.060, 0.003, -0.128), Color(0.6, 0.72, 0.85))
	_flat("9,104,226", 66, Vector3(0.020, 0.003, -0.128), Color(0.75, 0.90, 1.0))
	_flat("READ BY A HUMAN", 34, Vector3(-0.055, 0.003, -0.128), Color(0.6, 0.72, 0.85))
	_flat("212", 66, Vector3(-0.095, 0.003, -0.128), GOLD)
	_box(self, Vector3(0.12, 0.002, 0.20), Vector3(0, 0.001, 0.128), _mat(Color(0.20, 0.13, 0.05), 0.5, 1.0))
	_press = _flat("APPROVE", 74, Vector3(0, 0.004, 0.128), GOLD)


func signed() -> void:
	_press.text = "APPROVED"
	_press.modulate = Color(0.5, 1.0, 0.65)
