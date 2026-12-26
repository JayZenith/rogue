extends Node
## WATCH, on the menu: nobody has the controls. He plays it himself, with the same
## buttons, one scene after another, until somebody goes back to the menu.

const Cue = preload("res://level/cue.gd")
const D = preload("res://player/difficulty.gd")

var main: Node
var lv: Node
var p: Player
var pad: Node
var W: Node
var E: Node
var K: Node
var F: Node
var boss_name: String = "" ## who he is fighting, if anybody
var held: Dictionary = {}
var _was_level: int = 1
var _fr: int = 0
var _play: float = 0.0
var _log: bool = false
var _t: float = 0.0
var _said: String = ""


func _ready() -> void:
	name = "Watcher"
	process_priority = -10
	_log = OS.get_cmdline_user_args().has("--log")
	_was_level = D.level
	D.level = 0
	Cue.watching = true


func _exit_tree() -> void:
	_let_go()
	D.level = _was_level
	Cue.watching = false


func _let_go() -> void:
	for a: StringName in held.keys():
		_b(a, false)


func _process(delta: float) -> void:
	_fr += 1
	_t += delta
	var now: Node = main.get(&"_scene")
	if now == null or not is_instance_valid(now):
		return
	if now != lv:
		_let_go()
		lv = now
		p = null
		boss_name = ""
		if _log:
			print("WATCH %.1f scene %s" % [_t, lv.name])
		if now.name == &"Menu" or now.scene_file_path.ends_with("menu.tscn"):
			queue_free()
			return
	if not lv.has_method(&"setup_datacenter_scene"):
		# The desk and the lab go by themselves, but for one question.
		_b(&"jump", _asked())
		return
	if p == null or not is_instance_valid(p):
		p = _find("player/player.gd") as Player
		return
	pad = p.player_input
	if _fr % 30 == 0:
		_who_now()
	elif boss_name != "" and not _still():
		_who_now()
	if _log:
		var s: String = boss_name + (" scripted" if pad.scripted else "") + (" dead" if p._dead else "")
		if s != _said or _fr % 600 == 0:
			_said = s
			print("WATCH %.1f %s hp %.0f at %s left %s" % [_t, s, p.health, p.global_position, _left()])
			if boss_name != "":
				var wd: Object = _ward()
				print("WATCH   lock %s held %s ward %s way %s boss %s mags %d %d ch %d" % [pad.is_locked_on(), held.keys().filter(func(k: StringName) -> bool: return held[k]), "%s %.1f" % [wd.on(), wd.n] if wd != null else "-", pad.lock_point, _boss_at(), p.right_mag.left, p.left_mag.left, p.charge_state])
	if p.health < 45.0 and not p._dead:
		p.health = 90.0 # nobody sees this one die
	if not pad.scripted and boss_name == "" and pad.camera_camera != null and not pad.camera_camera.current:
		return # the picture is still on its way back to him
	if pad.scripted or boss_name == "" or p._dead or _paused():
		for a: StringName in held.keys():
			if a != &"jump" and not (a == &"move_forward" and _origin_walk()):
				_b(a, false)
		if _asked() or boss_name != "" or pad.scripted:
			_b(&"jump", _asked())
		if _origin_walk():
			_b(&"move_forward", true)
		elif boss_name == "" and not pad.scripted and not p._dead:
			_walk_on()
		return
	_b(&"jump", false)
	_play += delta
	_drive(_play, delta, _fr)


func _b(a: StringName, on: bool) -> void:
	if held.get(a, false) == on:
		return
	held[a] = on
	if on:
		Input.action_press(a)
	else:
		Input.action_release(a)


func _find(file: String) -> Node:
	for q in lv.find_children("*", "CharacterBody3D", true, false):
		if q.get_script() != null and q.get_script().resource_path.ends_with(file):
			return q
	return null


## Whoever it was is still there to be fought.
func _still() -> bool:
	match boss_name:
		"warden": return is_instance_valid(W) and not W._dead
		"swarm": return is_instance_valid(E) and E.act < E.Act.END
		"keeper": return is_instance_valid(K)
	return is_instance_valid(F)


func _asked() -> bool:
	for q in get_tree().root.find_children("ScreenFinish*", "CanvasLayer", true, false):
		if q.get("_hold") is float and q.get("_hold") >= 0.0: return true
	return F != null and is_instance_valid(F) and F.phase in [F.P.ASK, F.P.SMALL]
func _origin_walk() -> bool:
	return lv.origin != null and is_instance_valid(lv.origin) and int(lv.origin.act) == lv.origin.Act.WALK
func _left() -> String:
	match boss_name:
		"warden": return str(W.health)
		"swarm": return "act %d %s giant" % [E.act, E.mind.health]
		"keeper": return str(K.boss.health)
		"origin", "osw", "owa": return "phase %d round %d %s back %d shape %d" % [F.phase, F.round_, F.boss.health, F._back, F._shape]
	return ""
## Who he is fighting, if anybody.
func _who_now() -> void:
	boss_name = ""
	W = null; E = null; K = null; F = null
	if lv.origin != null and is_instance_valid(lv.origin):
		F = lv.origin.fight
		if F.phase == F.P.FIGHT and F.boss.state == 2: boss_name = "origin"
		elif F.phase in [F.P.LAST, F.P.TOGETHER]: boss_name = "owa" if F._shape == F.S.WARDEN else "osw" if F._shape == F.S.SWARM else "origin"
	elif lv.under != null and is_instance_valid(lv.under):
		K = lv.under.keeper
		if int(lv.under.act) == lv.under.Act.HUNT: boss_name = "keeper"
	elif lv.city_world != null and is_instance_valid(lv.city_world):
		E = lv.city_world.get_node_or_null("CityEncounter")
		if E != null and E.act > E.Act.OPEN and E.act < E.Act.END: boss_name = "swarm"
	elif lv.datacenter != null and is_instance_valid(lv.datacenter):
		var b: Variant = lv.datacenter.boss
		W = b if is_instance_valid(b) else null
		if W != null and W.state in [1, 2] and not W._dead: boss_name = "warden"
		else: W = null
## Nothing to fight: on to the next thing.
func _walk_on() -> void:
	var to := Vector3.INF; var me: Vector3 = p.global_position; var fast := true
	if lv.under != null and is_instance_valid(lv.under):
		var u = lv.under; var l: Vector3 = u.to_local(me); to = u.to_global(Vector3(-5.0 if l.z > 26.0 else 0.0 if u.act != u.Act.LEAVE and u.act != u.Act.CROSS else u.station.DOOR.x, l.y, l.z - 6.0))
	elif lv.city_world != null and is_instance_valid(lv.city_world):
		if E != null and E.act >= E.Act.END: to = E.to_global(Vector3(0, 0, 60))
		else: fast = false; to = lv.city_world.to_global(Vector3(-1.5, 0, 16)) if lv.city_world.to_local(me).z > 18.0 else Vector3.INF
	elif lv._in_legacy_world:
		if lv._station != null and lv._station._sled != null: to = lv._station._sled.global_position
	elif lv.datacenter != null and is_instance_valid(lv.datacenter):
		var dc = lv.datacenter; var l: Vector3 = dc.to_local(me)
		if dc.boss_was_defeated: to = lv.legacy_portal.get_trigger_world_center() - Vector3(0, 0, 3)
		else: to = dc.core.global_position + Vector3(0, 0, 9.5); fast = false # In front of it. He used to run round and round it.
	if to == Vector3.INF:
		for a in held.keys(): _b(a, false)
		return
	var left: float = ((to - me) * Vector3(1, 0, 1)).length()
	var way: Vector3 = (_next(me, to) - me) * Vector3(1, 0, 1)
	if left < 0.5 or way.length() < 0.05:
		_go_way(Vector3.ZERO)
		return
	# Something in the way that the floor does not know about: over it.
	if me.distance_to(_was_at) > 0.4:
		_was_at = me
		_stuck_t = _t
	_b(&"jump", _t - _stuck_t > 1.2 and fmod(_t - _stuck_t, 1.0) > 0.5)
	# In the world, not in his own turned-round one: the picture was from in front of him all the way.
	pad.camera_base.global_rotation.y = lerp_angle(pad.camera_base.global_rotation.y, atan2(way.x, way.z), 0.05)
	_go_way(way.normalized())
	_b(&"glide", fast and left > 6.0)


const CELL: float = 0.8
var _path: PackedVector3Array = []
var _path_to := Vector3.INF
var _path_t: float = -99.0
var _was_at := Vector3.INF
var _stuck_t: float = 0.0
var _body := CapsuleShape3D.new()


## The next corner on the way there. Straight at it if there is no way that he can see.
func _next(me: Vector3, to: Vector3) -> Vector3:
	if _path_to.distance_to(to) > 7.0 or _t - _path_t > 5.0:
		_path = _find_way(me, to)
		_path_to = to
		_path_t = _t
		if _log:
			print("WATCH   way of ", _path.size())
	while _path.size() > 0 and ((_path[0] - me) * Vector3(1, 0, 1)).length() < 0.9:
		_path.remove_at(0)
	return _path[0] if _path.size() > 0 else to


## Feeling along the floor, a step at a time, nearest first.
func _find_way(from: Vector3, to: Vector3) -> PackedVector3Array:
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	_body.radius = 0.42
	_body.height = 1.3
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	ray.exclude = [p.get_rid()]
	var fit := PhysicsShapeQueryParameters3D.new()
	fit.shape = _body
	fit.collision_mask = 1
	fit.exclude = [p.get_rid()]
	var floor_: Dictionary = {Vector2i.ZERO: from.y}
	var came: Dictionary = {}
	var cost: Dictionary = {Vector2i.ZERO: 0.0}
	var shut: Dictionary = {}
	var open: Array = [[0.0, Vector2i.ZERO]] # kept in order, last is best
	var best := Vector2i.ZERO
	var best_d: float = INF
	var spent: int = 0
	while not open.is_empty() and spent < 9000:
		var c: Vector2i = open.pop_back()[1]
		if shut.has(c):
			continue
		shut[c] = true
		var at := Vector3(from.x + CELL * c.x, floor_[c], from.z + CELL * c.y)
		var d: float = Vector2(to.x - at.x, to.z - at.z).length()
		if d < best_d:
			best_d = d
			best = c
		if d < CELL:
			break
		for n: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var q: Vector2i = c + n
			if shut.has(q):
				continue
			if not floor_.has(q):
				spent += 1
				var x: float = from.x + CELL * q.x
				var z: float = from.z + CELL * q.y
				ray.from = Vector3(x, at.y + 1.0, z)
				ray.to = Vector3(x, at.y - 7.0, z) # down off a ledge is fine
				var hit: Dictionary = space.intersect_ray(ray)
				if hit.is_empty() or (hit.normal as Vector3).y < 0.6:
					continue
				fit.transform = Transform3D(Basis.IDENTITY, (hit.position as Vector3) + Vector3(0, 1.08, 0))
				if not space.intersect_shape(fit, 1).is_empty():
					shut[q] = true
					continue
				floor_[q] = (hit.position as Vector3).y
			# A rail is thinner than a step.
			fit.transform = Transform3D(Basis.IDENTITY, Vector3((at.x + from.x + CELL * q.x) * 0.5, maxf(at.y, floor_[q]) + 1.08, (at.z + from.z + CELL * q.y) * 0.5))
			spent += 1
			if not space.intersect_shape(fit, 1).is_empty():
				continue
			if float(floor_[q]) - at.y > 0.75:
				continue
			var g: float = cost[c] + Vector2(n).length()
			if g < float(cost.get(q, INF)):
				cost[q] = g
				came[q] = c
				var f: float = g + Vector2(to.x - from.x - CELL * q.x, to.z - from.z - CELL * q.y).length() / CELL
				var k: int = open.bsearch_custom(f, func(a: Array, v: float) -> bool: return a[0] > v)
				open.insert(k, [f, q])
	var out: PackedVector3Array = []
	var w: Vector2i = best
	while came.has(w):
		out.append(Vector3(from.x + CELL * w.x, floor_[w], from.z + CELL * w.y))
		w = came[w]
	out.reverse()
	return out


func _loading() -> bool:
	var r: Variant = p.get(&"reload")
	return r.on() if r != null else p.right_mag.reload > 0.0 or p.left_mag.reload > 0.0
func _paused() -> bool:
	if F != null: return F.phase not in [F.P.FIGHT, F.P.LAST, F.P.TOGETHER]
	return false
func _ward() -> Object:
	var h = W if W != null else E if E != null else K if K != null else F
	if boss_name == "owa": h = F.enc.get(&"_warden")
	return h.get(&"ward") as Object
func _state() -> String:
	match boss_name:
		"warden", "owa":
			var w = W if W != null else F.enc._warden
			return "club" if w._club.on else "sweep" if w._melee.t >= 0.0 else "land" if w._wall_phase != 0 or w._dread._t < 0.2 and w._dread.mode == 15 else "swipe" if w._swipe_t >= 0.0 else "laser" if is_instance_valid(w._active_laser) else "touch"
		"swarm": return String(E._form) if E.act == E.Act.MIND and E._form != &"" else "dive" if E.act == E.Act.MIND else "giant"
		"keeper": return K._busy
	return String(F._move) if F._move != &"" else "bolts"
var _stepped := -9.0
var _dir := 1.0
var _charge := 0.0
func _step(t: float) -> void:
	if t - _stepped > 0.5: _stepped = t
## world-space way to go and whether to step / jump now
func _drive(t: float, dt: float, fr: int) -> void:
	_b(&"lock_on", not pad.is_locked_on() and fr % 20 < 2)
	var c: Vector3 = _boss_at(); var me: Vector3 = p.global_position; var off: Vector3 = (c - me) * Vector3(1, 0, 1); var dist := off.length(); var fwd := off.normalized(); var side := fwd.cross(Vector3.UP)
	if fmod(t, 5.0) < dt: _dir = -_dir
	var way: Vector3 = side * _dir + fwd * clampf((dist - 11.0) * 0.25, -0.8, 0.8)
	# ---- somebody who has learned it
	var danger := false; var jump := false; var step := false
	match boss_name:
		"warden", "owa":
			var w = W if W != null else F.enc._warden
			if w._club.on and w._club.ph in [5, 4, 7, 6]:
				danger = true
				var a: float = w._club._aim; var ln := Vector3(sin(a), 0, cos(a)); var pr: Vector3 = ln.cross(Vector3.UP); var o: float = (me - w.global_position).dot(pr); way = pr * (1.0 if o >= 0.0 else -1.0)
				if absf(o) > 6.5: way = Vector3.ZERO; danger = false
				elif w._club.ph == 5: step = true
			elif w._melee.fold >= 0.24 or w._airborne:
				var o: Vector3 = (me - (w._melee.mark if w._melee.fold >= 0.0 else w._flat)) * Vector3(1, 0, 1)
				if o.length() < 10.5: danger = true; way = o.normalized() if o.length() > 0.3 else -fwd; step = true
			elif w._swipe_t >= w._swipe_up and w._swipe_t < w._swipe_at:
				var o: Vector3 = (me - w._swipe_mark) * Vector3(1, 0, 1)
				if o.length() < 6.5: danger = true; way = o.normalized() if o.length() > 0.4 else side; step = true
			if w._melee.t >= w._melee._back() - 0.05: jump = p.is_on_floor()
		"swarm":
			if E.act == E.Act.MIND:
				if E._form == &"spear": danger = true; way = side * _dir; step = E._ft > E._charge + 0.05 and E._near > 3.0 and _spear_close(me)
				elif E._form == &"gaze": danger = true; way = side * _dir
				elif E._form == &"storm": danger = true; way = ((me - p.get_parent().to_global(E._sky_at)) * Vector3(1, 0, 1)).normalized()
				for i in 200:
					if i < E.crowd.state.size() and E.crowd.glow[i] > 1.5 and i != E.crowd.mind and E.crowd.state[i] != 0:
						if E.to_global(E.crowd.chest(i)).distance_to(me + Vector3.UP) < 6.0: danger = true; step = true; break
			else:
				var G = E.giant
				var gr: Vector3 = (me - E.to_global(G.root)) * Vector3(1, 0, 1)
				var ga := gr.normalized()
				if gr.length() < 11.0: way = ga + side * _dir; danger = gr.length() < 9.0
				if G.mode == G.M.REACH: danger = true; way = side * _dir; step = G._t > G.REAR - 0.05
				elif G.mode == G.M.WAVE and G._t > G.HEAP:
					var gap: float = (me - E.to_global(G._from)).dot(G._dir) - G.ROLL * (G._t - G.HEAP)
					danger = gap > -1.0 and gap < 8.0; way = side * _dir; jump = gap > 0.0 and gap < 4.5
				elif G.mode == G.M.RING and G._t > G.CLOSE: danger = true; way = ga; step = true
				for i in E.crowd.state.size():
					if E.crowd.state[i] == E.crowd.HUNT:
						var o: Vector3 = (me - E.to_global(E.crowd.chest(i))) * Vector3(1, 0, 1)
						if o.length() < 3.2: danger = true; way = o.normalized(); step = true; break
		"keeper":
			if K._busy == "wind": danger = true; way = side * _dir; step = false
			elif K._busy == "lunge": danger = true; way = side * _dir; step = K._t > K._secs * 0.35
		_:
			var m: StringName = F._move
			if m == &"pass": danger = true; way = side * _dir; step = F._leg == 1 or F._leg == 0 and F._mt > 0.7 and dist < 3.0
			elif m == &"blade": danger = true; way = side * _dir; step = F._lay > 0.05
			elif m == &"leap": danger = true; way = side * _dir - fwd * 0.3
			elif m == &"hand" or m == &"dive":
				var o: Vector3 = (F.to_global(F._m_to) - me) * Vector3(-1, 0, -1); danger = true
				way = o.normalized() if o.length() > 0.5 else side * _dir
				var set_t: float = [1.25, 1.0, 0.85][mini(F.round_, 2)] if m == &"hand" else D.pick(2.0, 1.6, 1.4) - 0.42
				step = F._mt > set_t + 0.12 and o.length() < 5.0
				if o.length() > 6.0: danger = false; way = side * _dir
			elif m == &"lane":
				danger = false; way = side * _dir
				if F._mt >= D.pick(1.75, 1.45, 1.25):
					var run: float = -F._flat(F._body.position, F._m_from) + 1.5 + F._spear_run; var al: float = ((F.to_local(me) - F._m_from) * Vector3(1, 0, 1)).dot(F._lane)
					jump = al - run < 4.5 and al - run > 0.0
			elif m == &"dash" or m == &"spear":
				danger = true
				var from: Vector3 = F.to_global(F._m_from if m == &"dash" else F._spear_from); var ln: Vector3 = ((F.to_global(F._m_to) - from) * Vector3(1, 0, 1)).normalized() if m == &"dash" else F._spear_way
				var o: Vector3 = (me - from) * Vector3(1, 0, 1); var pr := ln.cross(Vector3.UP); var bs := o.dot(pr); way = pr * (1.0 if bs >= 0.0 else -1.0)
				var warn: float = [0.62, 0.54, 0.46][mini(F.round_, 2)] if m == &"dash" else D.pick(1.35, 1.0, 0.88)
				step = F._mt > warn - 0.18 and absf(bs) < 3.0
				if absf(bs) > 3.6: danger = false
			elif m == &"call":
				danger = true; var kind: int = F._call_kind(); var red: float = 1.5 if kind == 0 else 1.35; var falls: float = -F._call_side if kind == 0 else F._call_side
				way = F._right0 * (F._call_side if F._mt < red + 0.15 else -falls); step = F._mt > red + 0.2
			for b in F._bolts:
				if is_instance_valid(b[0]) and b[3] != 3 and (b[0].global_position as Vector3).distance_to(me + Vector3.UP) < 3.0: step = true
			if boss_name == "osw" and dist < 6.0: way = -fwd + side * _dir
	if boss_name == "warden" and not pad.is_locked_on():
		_look_for(dt)
	# A wall between them: round it, and no shooting at the wall.
	_blind = _blind + dt if boss_name == "warden" and _walled(me) else 0.0
	if _blind > 0.6 and not danger:
		way = ((_next(me, c) - me) * Vector3(1, 0, 1)).normalized()
	_go_way(way); _b(&"glide", false)
	if step and t - _stepped > 0.46: _stepped = t
	_b(&"sidestep", t - _stepped < 0.04); _b(&"jump", jump and fr % 6 < 3)
	# bursts; the big one when it is shut or has nothing in front of it; loads when nothing is coming
	var wd: Object = _ward(); var shut: bool = wd != null and wd.on(); var near_shut: bool = wd != null and wd.n >= wd.most() - 1.5
	var left: int = p.right_mag.left + p.left_mag.left; var full: bool = p.right_mag.get_script().SHOTS * 2 == left; var loading: bool = _loading()
	var open: bool = _opening()
	if InputMap.has_action(&"reload"): _b(&"reload", not danger and not open and left <= 4 and not loading and fr % 10 < 3)
	var can_big: bool = not loading and (p.right_mag.left > 0)
	# The big one is wound up while it is busy, and let go when it is open.
	var busy: bool = boss_name in ["osw", "origin"] and F._move in [&"spear", &"dash", &"dive", &"hand", &"blade", &"pass"] or boss_name == "keeper" and K._busy in ["wind", "lunge"] or boss_name == "swarm"
	if can_big and (_charge > 0.0 or shut or near_shut or open or busy):
		_charge += dt
		var let_go: bool = _charge > 1.25 and (open or shut or not busy or boss_name == "swarm") or _charge > 5.0
		_b(&"shoot", false); _b(&"shoot_left", not shut and not near_shut and not (danger and step)); _b(&"charge", not let_go)
		if let_go: _charge = 0.0
		if p.charge_state == 0 and _charge > 0.4: _charge = 0.0; _b(&"charge", false)
	else:
		_charge = 0.0
		_b(&"charge", false); var fire: bool = _blind < 0.6 and not near_shut and not (danger and step); _b(&"shoot", fire); _b(&"shoot_left", fire)
## Out of his sight he turns to where it is, or in the dark to where he hears it.
func _look_for(dt: float) -> void:
	var at: Vector3 = _boss_at()
	if W._hide.on: at = W._hide.edge(W._hide.spot)
	elif W._dread.mode in W._dread.ALONE: at = W._dread.mouth
	var to: Vector3 = (at - p.global_position) * Vector3(1, 0, 1)
	if to.length() > 1.0:
		var up: float = 0.0 if W._dread.mode in W._dread.ALONE else clampf(atan2(9.0, to.length()), 0.1, 0.5)
		pad.camera_rot.rotation.x = lerpf(pad.camera_rot.rotation.x, -up, 1.0 - exp(-2.2 * dt))
		pad.camera_base.global_rotation.y = lerp_angle(pad.camera_base.global_rotation.y, atan2(to.x, to.z), 1.0 - exp(-2.2 * dt))
var _blind: float = 0.0
func _walled(me: Vector3) -> bool:
	if W._hide.on or W._dread.mode in W._dread.ALONE: return false
	var q := PhysicsRayQueryParameters3D.create(me + Vector3.UP * 1.6, W._chest.global_position, 1, [p.get_rid(), W.get_rid()])
	var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and not W.is_ancestor_of(hit.collider)
func _laser_near(w) -> bool:
	var l = w._active_laser
	var a: float = l.aim_yaw if &"aim_yaw" in l else 0.0
	var d: Vector3 = p.global_position - w.global_position; var mine := atan2(d.x, d.z)
	return absf(angle_difference(a, mine)) < 0.35
func _spear_close(me: Vector3) -> bool:
	for i in E._members:
		if E.to_global(E.crowd.chest(i)).distance_to(me + Vector3.UP) < 11.0: return true
	return false
func _opening() -> bool:
	match boss_name:
		"warden", "owa":
			var w = W if W != null else F.enc._warden
			return w.is_stuck() or w._club.on and w._club.ph == 8
		"swarm": return E.act == E.Act.SHAPE and E.giant.is_open()
		"keeper": return K._busy == "rest"
	return F._open > 0.4 or boss_name == "osw" and F.get(&"_bare") != null and F._bare > 0.4
func _boss_at() -> Vector3:
	if boss_name == "warden": return W.global_position
	if boss_name == "swarm": return E.mind.at
	if boss_name == "keeper": return K.to_global(K.at)
	return F.boss.at
func _go_way(way: Vector3) -> void:
	# The rig looks along its own +z.
	var cb: Basis = pad.get_camera_rotation_basis()
	var r: Vector3 = -(cb.x * Vector3(1, 0, 1)).normalized()
	var f: Vector3 = (cb.z * Vector3(1, 0, 1)).normalized()
	way = way.limit_length(1.0)
	var x: float = way.dot(r)
	var y: float = way.dot(f)
	_b(&"move_right", x > 0.35)
	_b(&"move_left", x < -0.35)
	_b(&"move_forward", y > 0.35)
	_b(&"move_back", y < -0.35)
