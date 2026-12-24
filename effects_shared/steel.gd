extends RefCounted
## Cut and folded steel: plates with a real edge, housings, tubes. Add the shapes
## you want to one of these, then ask for arrays(). Corners sharper than CREASE
## stay sharp, everything flatter is smooth, and shared points are shared.
##
## Colours tell the shader in android_kit.gd what a face is made of.

const PLATE := Color(1.0, 0.0, 1.0)
const EDGE := Color(0.64, 0.0, 1.0) ## a bevel, worn bright
const COPPER := Color(1.0, 0.5, 1.0)
const DARK := Color(0.0, 0.0, 1.0)
const GLOW := Color(0.0, 1.0, 1.0)
const GLASS := Color(0.0, 0.0, 0.0)
## Rows of little lights the shader fills from the bottom: UV.y is how far up.
const MAG_L := Color(0.0, 0.0, 0.2)
const MAG_R := Color(0.0, 0.0, 0.4)
const SPINE := Color(0.0, 0.0, 0.6)
const CREASE: float = 0.80 ## cosine

var v := PackedVector3Array()
var c := PackedColorArray()
var u := PackedVector2Array()


## Wound so that it faces `out`.
func tri(a: Vector3, b: Vector3, d: Vector3, col: Color, ua := Vector2.ZERO, ub := Vector2.ZERO, ud := Vector2.ZERO) -> void:
	v.append(a)
	v.append(b)
	v.append(d)
	u.append(ua)
	u.append(ub)
	u.append(ud)
	for i in 3:
		c.append(col)


func quad(p00: Vector3, p10: Vector3, p11: Vector3, p01: Vector3, col: Color, a := Vector2.ZERO, b := Vector2.ONE) -> void:
	tri(p00, p11, p10, col, a, b, Vector2(b.x, a.y))
	tri(p00, p01, p11, col, a, Vector2(a.x, b.y), b)


## Turned inside out if it was built that way.
func _face_out(from: int) -> void:
	var mid := Vector3.ZERO
	for i in range(from, v.size()):
		mid += v[i]
	mid /= maxf(v.size() - from, 1.0)
	var vol: float = 0.0
	for i in range(from, v.size(), 3):
		vol += (v[i] - mid).dot((v[i + 2] - mid).cross(v[i + 1] - mid))
	if vol < 0.0:
		_flip(from)


func _flip(from: int) -> void:
	for i in range(from, v.size(), 3):
		var p: Vector3 = v[i + 1]
		v[i + 1] = v[i + 2]
		v[i + 2] = p
		var q: Vector2 = u[i + 1]
		u[i + 1] = u[i + 2]
		u[i + 2] = q


## Closed loops of the same length, one after the other. `cols`: one for each
## span between two of them. The ends are closed unless you say not to.
func loft(loops: Array, cols: Array, cap_a: bool = true, cap_b: bool = true) -> void:
	var from: int = v.size()
	var n: int = (loops[0] as PackedVector3Array).size()
	for i in loops.size() - 1:
		var a: PackedVector3Array = loops[i]
		var b: PackedVector3Array = loops[i + 1]
		for j in n:
			var k: int = (j + 1) % n
			quad(a[j], a[k], b[k], b[j], cols[mini(i, cols.size() - 1)], Vector2(float(j) / n, float(i) / loops.size()), Vector2(float(j + 1) / n, float(i + 1) / loops.size()))
	for e in 2:
		if not (cap_a if e == 0 else cap_b):
			continue
		var l: PackedVector3Array = loops[0 if e == 0 else -1]
		var mid := Vector3.ZERO
		for p in l:
			mid += p
		mid /= n
		var col: Color = cols[0 if e == 0 else mini(loops.size() - 2, cols.size() - 1)]
		for j in n:
			var k: int = (j + 1) % n
			if e == 0:
				tri(mid, l[j], l[k], col)
			else:
				tri(mid, l[k], l[j], col)
	_face_out(from)


## Round, along +Y: [y, radius, colour of what follows].
func turned(at: Transform3D, prof: Array, segs: int, flute: float = 0.0) -> void:
	var loops: Array = []
	var cols: Array = []
	for p: Array in prof:
		var l := PackedVector3Array()
		for j in segs:
			var a: float = TAU * float(j) / float(segs)
			var r: float = p[1] * (1.0 - (flute if j % 2 == 1 else 0.0))
			l.append(at * Vector3(sin(a) * r, p[0], cos(a) * r))
		loops.append(l)
		cols.append(p[2] if p.size() > 2 else PLATE)
	loft(loops, cols)


## A tube bent through these points.
func hose(pts: Array, r: float, segs: int, col: Color) -> void:
	var loops: Array = []
	var side := Vector3.ZERO
	for i in pts.size():
		var way: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		if side == Vector3.ZERO:
			side = way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		side = (side - way * side.dot(way)).normalized()
		var up: Vector3 = way.cross(side)
		var l := PackedVector3Array()
		for j in segs:
			var a: float = TAU * float(j) / float(segs)
			l.append((pts[i] as Vector3) + (side * cos(a) + up * sin(a)) * r)
		loops.append(l)
	loft(loops, [col])


## A box with its edges taken off, standing on y0 in `at`. `top` shrinks its far end.
func box(at: Transform3D, hx: float, hz: float, y0: float, y1: float, bevel: float, col: Color, top: float = 1.0) -> void:
	var loops: Array = []
	for r: Array in [[y0, bevel, 1.0], [y0 + bevel, 0.0, 1.0], [y1 - bevel, 0.0, top], [y1, bevel, top]]:
		loops.append(_oblong(at, (hx - 0.0) * r[2] - r[1], hz * r[2] - r[1], r[0], bevel))
	loft(loops, [EDGE if col == PLATE else col, col, EDGE if col == PLATE else col])


func _oblong(at: Transform3D, hx: float, hz: float, y: float, b: float) -> PackedVector3Array:
	var l := PackedVector3Array()
	for p: Vector2 in [Vector2(hx - b, hz), Vector2(hx, hz - b), Vector2(hx, b - hz), Vector2(hx - b, -hz), Vector2(b - hx, -hz), Vector2(-hx, b - hz), Vector2(-hx, hz - b), Vector2(b - hx, hz)]:
		l.append(at * Vector3(p.x, y, p.y))
	return l


## A four-sided outline with round corners, narrower at the top: x right, y up, at one depth.
static func trap(top: float, bottom: float, y0: float, y1: float, r: float, segs: int, z: float) -> PackedVector3Array:
	var l := PackedVector3Array()
	var cn: Array = [[Vector2(top, y1), 0.0], [Vector2(-top, y1), PI * 0.5], [Vector2(-bottom, y0), PI], [Vector2(bottom, y0), PI * 1.5]]
	for k: Array in cn:
		var o: Vector2 = k[0]
		var in_: Vector2 = o - Vector2(signf(o.x) * r, r if o.y > (y0 + y1) * 0.5 else -r)
		for i in segs + 1:
			var a: float = k[1] + PI * 0.5 * float(i) / float(segs)
			l.append(Vector3(in_.x + cos(a) * r, in_.y + sin(a) * r, z))
	return l


## A plate lying on a surface. `on`: (angle, height) -> point. `cn`: its four
## corners as (angle, height): lower left, lower right, upper right, upper left.
func plate(on: Callable, cn: Array, nu: int, nv: int, lift: float, bevel: float, col: Color = PLATE, at := Transform3D.IDENTITY) -> void:
	var from: int = v.size()
	var wide: float = maxf(((on.call(cn[0]) as Vector3) - (on.call(cn[1]) as Vector3)).length(), 0.01)
	var high: float = maxf(((on.call(cn[0]) as Vector3) - (on.call(cn[3]) as Vector3)).length(), 0.01)
	var ps: Array = _steps(nu, minf(bevel / wide, 0.3))
	var qs: Array = _steps(nv, minf(bevel / high, 0.3))
	var pts: Array = []
	for q: Vector2 in qs:
		var row := PackedVector3Array()
		for p: Vector2 in ps:
			var s: Vector2 = (cn[0] as Vector2).lerp(cn[1], p.x).lerp((cn[3] as Vector2).lerp(cn[2], p.x), q.x)
			var o: Vector3 = on.call(s)
			var n: Vector3 = ((on.call(s + Vector2(0, 0.01)) as Vector3) - o).cross((on.call(s + Vector2(0.02, 0)) as Vector3) - o).normalized()
			var up: float = minf(p.y, q.y)
			row.append(at * (o - n * (lift - bevel * (1.0 - up) if up > -0.5 else -0.004)))
		pts.append(row)
	for i in qs.size() - 1:
		for j in ps.size() - 1:
			var wall: bool = i == 0 or j == 0 or i == qs.size() - 2 or j == ps.size() - 2
			var bev: bool = i == 1 or j == 1 or i == qs.size() - 3 or j == ps.size() - 3
			quad(pts[i][j], pts[i][j + 1], pts[i + 1][j + 1], pts[i + 1][j], DARK if wall else ((EDGE if col == PLATE else Color(0.64, col.g, 1.0)) if bev else col),
				Vector2((ps[j] as Vector2).x, (qs[i] as Vector2).x), Vector2((ps[j + 1] as Vector2).x, (qs[i + 1] as Vector2).x))
	# Its middle looks away from the middle of what it lies on.
	_face_out_from(from, pts, on, cn, at)


func _face_out_from(from: int, pts: Array, on: Callable, cn: Array, at: Transform3D) -> void:
	var mid: Vector2 = ((cn[0] as Vector2) + (cn[1] as Vector2) + (cn[2] as Vector2) + (cn[3] as Vector2)) * 0.25
	var axis: Vector3 = at * (((on.call(mid) as Vector3) + (on.call(mid + Vector2(PI, 0)) as Vector3)) * 0.5)
	var i: int = pts.size() / 2
	var j: int = (pts[0] as PackedVector3Array).size() / 2
	var a: Vector3 = pts[i - 1][j - 1]
	var n: Vector3 = ((pts[i][j] as Vector3) - a).cross((pts[i - 1][j] as Vector3) - a)
	if n.dot(a - axis) > 0.0:
		_flip(from)


static func _steps(n: int, e: float) -> Array:
	var out: Array = [Vector2(0, -1), Vector2(0, 0)]
	for i in n + 1:
		out.append(Vector2(lerpf(e, 1.0 - e, float(i) / float(n)), 1))
	out.append(Vector2(1, 0))
	out.append(Vector2(1, -1))
	return out


## [points, normals, colours, uvs, indices]
func arrays() -> Array:
	var at: Dictionary = {}
	var ns := PackedVector3Array()
	var tris: int = v.size() / 3
	var keys: Array[Vector3i] = []
	keys.resize(v.size())
	for t in tris:
		var a: Vector3 = v[t * 3]
		var n: Vector3 = (v[t * 3 + 2] - a).cross(v[t * 3 + 1] - a)
		ns.append(n)
		for i in 3:
			var k := Vector3i((v[t * 3 + i] * 5000.0).round())
			keys[t * 3 + i] = k
			if at.has(k):
				(at[k] as Array).append(t)
			else:
				at[k] = [t]
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var oc := PackedColorArray()
	var ou := PackedVector2Array()
	var oi := PackedInt32Array()
	var seen: Dictionary = {}
	for i in v.size():
		var t: int = i / 3
		var me: Vector3 = ns[t]
		if me.length_squared() < 1e-16:
			continue
		var unit: Vector3 = me.normalized()
		var sum := Vector3.ZERO
		for o: int in at[keys[i]]:
			var other: Vector3 = ns[o]
			if other.length_squared() > 1e-16 and other.normalized().dot(unit) > CREASE:
				sum += other
		sum = sum.normalized()
		var id: Array = [keys[i], Vector3i((sum * 60.0).round()), c[i], Vector2i((u[i] * 200.0).round()) if c[i].b < 0.9 else Vector2i.ZERO]
		if not seen.has(id):
			seen[id] = ov.size()
			ov.append(v[i])
			on.append(sum)
			oc.append(c[i])
			ou.append(u[i])
		oi.append(seen[id])
	return [ov, on, oc, ou, oi]
