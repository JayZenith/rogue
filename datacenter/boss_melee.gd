extends Node3D
## Two ways it gets to you, in place of the two that kept you away.
##  SWEEP   you are near: an arm goes back along the floor and comes all the way
##          round. Jump it, or be out of its reach. Hurt, it brings it back again.
##  POUNCE  you are far: it folds up, dead still, and then it is where you were.
##          The hand comes down straight after.
## The floor says where, both times, before it moves.

const Vaults = preload("res://datacenter/vaults.gd")
const CityFx = preload("res://city/city_swarm_fx.gd")
const Difficulty = preload("res://player/difficulty.gd")
const RED := Color(1.0, 0.12, 0.05)

const REACH: float = 16.0 ## how far out the hand gets you
const HAND: float = 12.5 ## where the hand itself goes round
const WIDE: float = 1.45 ## radians either side of straight ahead
const HIGH: float = 1.7 ## over this you have jumped it
const BACK: float = 0.72 ## arm going back
const CROSS: float = 0.44 ## and round
const AGAIN: float = 0.62 ## between one way and the other
const SWEPT: float = 34.0
const FOLD: float = 0.72 ## before it leaves the floor
const AIMS: float = 0.24 ## how much of that it is still following you
const LANDS: float = 9.5 ## as far as it hurts
const CROUCH: float = 0.9

var b: Node3D ## the Warden
var t: float = -1.0 ## the sweep
var hand: int = 0
var fold: float = -1.0 ## the pounce
var unlit: bool = false ## out of the dark
var mark := Vector3.ZERO
var sweeps: int = 0
var pounces: int = 0
var hits: int = 0
var _side: float = 1.0
var _left: int = 0
var _from := Vector3.ZERO
var _yaw: float = 0.0
var _was: float = 0.0
var _hurt: bool = false
var _chew: float = 0.0
var _arc: MeshInstance3D


func on() -> bool:
	return t >= 0.0 or fold >= 0.0


## Its feet are planted and it has stopped turning.
func set_in() -> bool:
	return t >= _back() * 0.55 or fold >= 0.0


func _back() -> float:
	return BACK * Difficulty.warn()


func sweep() -> void:
	var right: Vector3 = Basis(Vector3.UP, b._yaw).x
	# From the side you are not on, so it has all the way round to come.
	hand = 0 if (b.player.global_position - b.global_position).dot(right) > 0.0 else 1
	_left = int(Difficulty.pick(0, 1 if b._phase2 else 0, 1))
	sweeps += 1
	_wind()
	b._play_sfx(&"warden_inhale", 3.0, 0.85)


func _wind() -> void:
	t = 0.0
	_side = 1.0 if hand == 1 else -1.0
	_from = b._hands[hand].pos
	_hurt = false
	_chew = 0.0
	_was = WIDE


func pounce(from_dark: bool = false) -> void:
	fold = 0.0
	unlit = from_dark
	pounces += 1
	mark = _where()
	b._play_sfx(&"dread_groan", 4.0, 1.15)


## Where you will be, a little short of it: it wants to land in front of you, not on its own feet behind you.
func _where() -> Vector3:
	var v: Vector3 = b.player.get(&"velocity")
	var to: Vector3 = b.player.global_position + (v * Vector3(1, 0, 1)).limit_length(11.0) * float(Difficulty.pick(0.15, 0.35, 0.5))
	var off: Vector3 = (to - b.global_position) * Vector3(1, 0, 1)
	var p: Vector3 = b.global_position + off.normalized() * maxf(off.length() - 4.5, 4.0)
	return Vaults.off_posts(b._inside(p, 34.0, -60.0, 60.0), b.POST_ROOM - 0.5) * Vector3(1, 0, 1) if not b.open else b._inside(p, 34.0, -60.0, 60.0) * Vector3(1, 0, 1)


func tick(delta: float, you_live: bool) -> void:
	if on() and not you_live:
		let_go()
		return
	if fold >= 0.0:
		_folded(delta)
	elif t >= 0.0:
		_swept(delta)


func _folded(delta: float) -> void:
	var was: float = fold
	fold += delta
	var aims: float = AIMS * Difficulty.warn()
	if fold < aims:
		mark = _where()
	elif was < aims:
		CityFx.spawn_timed(b._get_effect_parent(), mark + Vector3.UP * 0.05, RED, LANDS, FOLD * Difficulty.warn() - fold + b.LEAP_TIME)
		b._play_sfx(&"warden_inhale", 3.0, 1.2)
	if fold >= FOLD * Difficulty.warn():
		fold = -1.0
		b._flat = b.global_position * Vector3(1, 0, 1)
		b._walled = true
		b._knocked = false
		b._frame = Transform3D(Basis.IDENTITY, b.global_position + Vector3.UP * b._lift)
		b._begin_leap(mark)
		b._dread.dark = 1.0 if unlit else 0.25
		b._play_sfx(&"warden_roar", 4.0, 1.05)


## The angle the arm is at, from +WIDE (all the way back) to -WIDE (all the way round).
func _angle() -> float:
	var k: float = clampf((t - _back()) / CROSS, 0.0, 1.0)
	return lerpf(WIDE, -WIDE, k * k * (3.0 - 2.0 * k))


func _swept(delta: float) -> void:
	var back: float = _back()
	var was: float = t
	t += delta
	if was < back * 0.55 and t >= back * 0.55:
		_yaw = b._yaw
		_draw(back * 0.45 + CROSS)
	if t >= back * 0.55:
		_show(clampf((t - back * 0.55) / (back * 0.45), 0.0, 1.0))
	if t < back:
		return
	if was < back:
		b._play_sfx(&"whoosh", 5.0, 0.6)
		b._on_footstep(b._hands[hand].pos, 0.7, true)
	var now: float = _angle()
	var at: Vector3 = spot(now)
	b._touch_cd = 0.9
	_chew -= delta
	if _chew <= 0.0 and t < back + CROSS:
		_chew = 0.07
		var host: Node = b._get_effect_parent()
		if host != null and host.has_method(&"destroy_obstacles_in_radius"):
			host.call(&"destroy_obstacles_in_radius", at, 3.0, b.global_position, 13.0)
	if not _hurt and t < back + CROSS + delta:
		var off: Vector3 = (b.player.global_position - b.global_position) * Vector3(1, 0, 1)
		# Yours, measured the way the arm is.
		var you: float = angle_difference(_yaw, atan2(off.x, off.z)) * _side
		if off.length() < REACH and you <= _was + 0.10 and you >= now - 0.10 and b.player.global_position.y - b.global_position.y < HIGH and not Vaults.blocked(b.global_position + Vector3.UP * 1.4, b.player.global_position + Vector3.UP * 1.4):
			_hurt = true
			hits += 1
			# From the side it came from: it carries you with it.
			var way: Vector3 = Vector3(cos(_yaw), 0.0, -sin(_yaw)) * _side
			b.player.rpc(&"apply_blast_damage", SWEPT, b.player.global_position + way.rotated(Vector3.UP, -you * _side) * 0.6, 6.0, 21.0)
			b._play_sfx(&"swarm_slam", 3.0, 0.9)
	_was = now
	if was < back + CROSS and t >= back + CROSS:
		b._on_footstep(at, 1.2, true)
		b._play_sfx(&"warden_scrape", 2.0, 1.1)
		_wipe()
	if t >= back + CROSS + 0.30:
		if _left > 0:
			# The other arm, back the other way.
			_left -= 1
			hand = 1 - hand
			_wind()
			t = maxf(back - AGAIN, 0.0)
			return
		t = -1.0
		b._hands[hand].t = 0.0
		b._hands[hand].from = b._hands[hand].pos


func spot(a: float) -> Vector3:
	var yaw: float = _yaw + a * _side
	return b.global_position * Vector3(1, 0, 1) + Vector3(sin(yaw), 0.0, cos(yaw)) * HAND


## Where the hand is, for the arms.
func hand_at() -> Vector3:
	var back: float = _back()
	if t < back:
		if t < back * 0.55:
			_yaw = b._yaw
		var k: float = smoothstep(0.0, back * 0.75, t)
		return _from.lerp(spot(WIDE + 0.25 * k), k) + Vector3.UP * (3.5 * sin(PI * k) + 1.6 * k)
	return spot(_angle()) + Vector3.UP * 0.7


## The floor it is going to cross.
func _draw(_secs: float) -> void:
	_wipe()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 40
	for i in n:
		var a0: float = _yaw + _side * lerpf(WIDE, -WIDE, float(i) / float(n))
		var a1: float = _yaw + _side * lerpf(WIDE, -WIDE, float(i + 1) / float(n))
		for q: Array in [[a0, 0.0], [a1, 0.0], [a1, 1.0], [a0, 0.0], [a1, 1.0], [a0, 1.0]]:
			var r: float = lerpf(5.0, REACH, q[1])
			st.set_uv(Vector2((float(i) if q[0] == a0 else float(i + 1)) / float(n), q[1]))
			st.add_vertex(Vector3(sin(q[0]), 0.0, cos(q[0])) * r)
	_arc = MeshInstance3D.new()
	_arc.mesh = st.commit()
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = _shader()
	_arc.material_override = m
	b._get_effect_parent().add_child(_arc)
	_arc.global_position = b.global_position * Vector3(1, 0, 1) + Vector3.UP * 0.07
	_arc.reset_physics_interpolation()


func _show(k: float) -> void:
	if is_instance_valid(_arc):
		(_arc.material_override as ShaderMaterial).set_shader_parameter(&"k", k)


func _wipe() -> void:
	if is_instance_valid(_arc):
		_arc.queue_free()
	_arc = null


static var _made: Shader

static func _shader() -> Shader:
	if _made == null:
		_made = Shader.new()
		_made.code = "shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float k = 0.0;
void fragment() {
	// fills from the side it comes from; the outer edge is bright from the start
	float edge = smoothstep(0.93, 0.97, UV.y);
	float full = 1.0 - smoothstep(k * 1.05 - 0.05, k * 1.05, UV.x);
	float lines = 0.75 + 0.25 * step(0.5, fract(UV.x * 20.0));
	float a = 0.07 + 0.17 * full * lines * smoothstep(0.0, 0.6, UV.y) + 0.9 * edge;
	ALBEDO = vec3(1.0, 0.11, 0.04) * 1.5;
	ALPHA = a * smoothstep(0.0, 0.03, UV.x) * smoothstep(1.0, 0.97, UV.x);
}"
	return _made


func let_go() -> void:
	t = -1.0
	fold = -1.0
	_left = 0
	_wipe()


func _exit_tree() -> void:
	_wipe()
