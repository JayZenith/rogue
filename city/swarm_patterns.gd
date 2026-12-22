extends RefCounted
## The shapes the swarm makes: where number `k` of `n` belongs at time `t`.
## Floor ones are offsets from whoever is in the middle, sky ones from a point
## in the air. Nobody in it decides anything; there is only the pattern.

const FLOOR: Array[StringName] = [&"orbit", &"serpent", &"galaxy", &"star"]
const SKY: Array[StringName] = [&"cross", &"eye", &"zeta", &"helix", &"bloom", &"loop", &"globe"]
const GOLDEN: float = 2.39996


static var _curve := PackedVector2Array()


## Zeta up the critical line, 0 to 50i: loop after loop, each one through zero.
static func _zeta(tau: float) -> Vector2:
	if _curve.is_empty():
		for m in 501:
			var y: float = float(m) * 0.1
			var sum := Vector2.ZERO
			for q in range(1, 30):
				sum += Vector2.from_angle(-y * log(float(q))) / sqrt(float(q))
			# Euler-Maclaurin for the rest of it: N^(1-s)/(s-1) + N^-s/2 + s N^(-s-1)/12.
			var big := Vector2.from_angle(-y * log(30.0)) / sqrt(30.0)
			var below := Vector2(-0.5, -y) / (0.25 + y * y)
			sum += _mul(big, below) * 30.0 + big * 0.5 + _mul(big, Vector2(0.5, y)) / 360.0
			_curve.append(sum)
	var at: float = clampf(tau, 0.0, 49.9) * 10.0
	return _curve[int(at)].lerp(_curve[int(at) + 1], fposmod(at, 1.0))


static func _mul(a: Vector2, b: Vector2) -> Vector2:
	return Vector2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x)


static func on_floor(name_: StringName, k: int, n: int, t: float) -> Vector3:
	var a: float = 0.0
	var r: float = 6.0
	match name_:
		&"orbit":
			# Two rings against each other, starting and stopping as one.
			var go: float = t + 0.45 * sin(t * 2.0)
			var inner: int = mini(10, n)
			if k < inner:
				a = TAU * float(k) / float(inner) + go * 0.75
				r = 5.0
			else:
				a = TAU * float(k - inner) / float(maxi(n - inner, 1)) - go * 0.55
				r = 8.6
		&"serpent":
			a = t * 0.85 - float(k) * 0.175
			r = 7.0 + 2.0 * sin(a * 3.0 + t * 0.3)
		&"galaxy":
			var j: int = k / 4
			a = float(k % 4) * PI * 0.5 - float(j) * 0.28 + t * 0.62
			r = 4.8 + float(j) * 1.25
		&"star":
			# Round and round the five long edges.
			var s: float = fposmod(float(k) / float(maxi(n, 1)) + t * 0.05, 1.0) * 5.0
			var e: int = int(s)
			var p0: float = float(e) * TAU * 0.4
			var p1: float = float(e + 1) * TAU * 0.4
			return Vector3(sin(p0), 0, cos(p0)).lerp(Vector3(sin(p1), 0, cos(p1)), s - float(e)) * 10.5
		&"ring":
			a = TAU * float(k) / float(maxi(n, 1)) + t * 0.4
			r = 11.0
	return Vector3(sin(a) * r, 0.0, cos(a) * r)


## `to` is the way from the pattern to the player.
static func in_sky(name_: StringName, k: int, n: int, t: float, to: Vector3) -> Vector3:
	var f: float = float(k) / float(maxi(n, 1))
	match name_:
		&"cross":
			# Six arrowheads through one point at the same moment.
			var wing: int = k % 6
			var j: int = k / 6
			var a: float = float(wing) * PI / 3.0 + 0.3
			var dir := Vector3(sin(a), 0.0, cos(a))
			var ph: float = t * 1.05
			var s: float = -cos(ph) * 21.0
			var fwd: float = signf(sin(ph))
			var row: float = float((j + 1) / 2)
			var side: float = row * (1.0 if j % 2 else -1.0)
			return dir * (s - fwd * row * 1.5) + Vector3(dir.z, 0, -dir.x) * side * 1.5 + Vector3.UP * (float(wing) * 1.3 - 3.0 + 5.0 * pow(absf(s) / 21.0, 2.0))
		&"eye":
			var look: Vector3 = to.normalized()
			var right: Vector3 = Vector3.UP.cross(look).normalized()
			var up: Vector3 = look.cross(right)
			var blink: float = 1.0 - 0.95 * smoothstep(0.93, 1.0, sin(t * 1.7))
			var lids: int = int(float(n) * 0.52)
			var ring: int = int(float(n) * 0.30)
			if k < lids:
				var g: float = float(k / 2) / float(maxi((lids - 1) / 2, 1)) * 2.0 - 1.0
				return right * g * 12.0 + up * (1.0 - g * g) * 5.6 * blink * (1.0 if k % 2 else -1.0)
			var drift: Vector3 = right * sin(t * 0.8) * 1.2
			if k < lids + ring:
				var b: float = TAU * float(k - lids) / float(ring) + t * 1.5
				return drift + look * 1.0 + right * cos(b) * 3.9 + up * sin(b) * 3.9 * blink
			var c: float = TAU * float(k - lids - ring) / float(maxi(n - lids - ring, 1)) - t * 3.0
			return drift + look * 2.0 + right * cos(c) * 1.3 + up * sin(c) * 1.3 * blink
		&"zeta":
			var look: Vector3 = to.normalized()
			var right: Vector3 = Vector3.UP.cross(look).normalized()
			var z: Vector2 = _zeta(pingpong(8.0 + t * 1.5 + float(k) * 0.42, 49.0))
			return (right * (z.x - 1.0) + look.cross(right) * z.y) * 4.4 + look * (f - 0.5) * 5.0
		&"helix":
			var h: float = float(k / 2) / float(maxi(n / 2, 1))
			var a: float = h * TAU * 1.7 + t * 1.7 + float(k % 2) * PI
			return Vector3(cos(a) * 5.2, (h - 0.42) * 21.0 + sin(t * 0.9) * 1.5, sin(a) * 5.2)
		&"bloom":
			var y: float = 1.0 - 2.0 * (f + 0.5 / float(maxi(n, 1)))
			var a: float = float(k) * GOLDEN + t * 0.5
			var r: float = 1.5 + 11.5 * pow(absf(sin(t * 1.15)), 0.7)
			var w: float = sqrt(1.0 - y * y)
			return Vector3(cos(a) * w, y * 0.75, sin(a) * w) * r
		&"loop":
			# One long ribbon, chasing its own tail.
			var u: float = t * 1.15 - f * TAU * 0.86
			var tube: float = float(k) * GOLDEN + t * 4.0
			return Vector3(16.0 * sin(u), 5.5 * sin(u * 2.0) + sin(tube) * 0.9, 9.0 * cos(u) + cos(tube) * 0.9)
		&"globe":
			var ball: int = int(float(n) * 0.62)
			if k < ball:
				var y: float = 1.0 - 2.0 * (float(k) + 0.5) / float(ball)
				var a: float = float(k) * GOLDEN + t * 0.9
				var w: float = sqrt(1.0 - y * y)
				return Vector3(cos(a) * w, y, sin(a) * w) * 6.0
			var b: float = TAU * float(k - ball) / float(maxi(n - ball, 1)) - t * 1.5
			return Vector3(cos(b) * 11.5, sin(b + t * 0.4) * 3.4, sin(b) * 11.5)
		&"funnel":
			# Its foot is the origin.
			var a: float = float(k) * GOLDEN + t * (5.0 - 2.8 * f)
			var r: float = 1.1 + 8.5 * pow(f, 1.5)
			return Vector3(cos(a) * r + sin(t * 1.3 + f * 3.0) * f * 2.0, 0.8 + f * 21.0, sin(a) * r)
		&"halo":
			var a: float = TAU * f + t * 1.3
			return Vector3(cos(a) * 6.5, sin(a * 2.0 + t) * 0.7, sin(a) * 6.5)
	return Vector3.ZERO
