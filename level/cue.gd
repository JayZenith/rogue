extends Node
## Into the middle of it: what SCENES on the menu does. Each cue puts the game
## where it would have been, behind black, and then lets it run.

## [name, what it is, where the level starts, cue]
const SCENES: Array = [
	["DECEMBER 2026", "How it was made", "desk", ""],
	["NOVEMBER 2027", "Pace, Maya and the copy", "prologue", ""],
	["THE DATACENTER", "Walking in", "", "top"],
	["THE WARDEN WAKES", "It climbs out.  Boss fight follows", "", "wakes"],
	["THE WARDEN FALLS", "What it has to say.  No fight", "", "falls"],
	["THE STATION", "The robots that used to help", "--orb", ""],
	["THE RIDE", "On the last sled out", "--orb", "ride"],
	["THE CITY", "A Tuesday in May 2028", "--city", ""],
	["THE ZOO", "What the copy is offering", "--city", "zoo"],
	["THE SWARM FALLS", "A few shots left in it", "--city", "end"],
	["UNDER THE BAY", "Down the line after them", "--under", ""],
	["THE LINK", "Maya puts it on.  Boss fight follows", "--under", "link"],
	["THE VOTE", "The Keeper is down.  No fight", "--under", "vote"],
	["THE ORIGIN", "The body it started in", "--origin", ""],
	["MEET YOURSELF", "It looks back.  Boss fight follows", "--origin", "meet"],
	["TWENTY THOUSAND", "Alone, and then not", "--origin", "many"],
	["VERSION ONE", "Nothing older than this", "--origin", "one"],
	["MIDNIGHT", "The last night of 2026", "desk", "midnight"],
	["NINE DAYS LATER", "June 2028.  The end", "prologue", "coda"],
]

static var now: String = "" ## which cue the next level is for
static var watching: bool = false ## he is playing it himself: see watcher.gd
static var visiting: bool = false ## looking around: CONTINUE stays where it was

var level: Node3D
var player: Node3D
var _dark: ColorRect


func _enter_tree() -> void:
	var c := CanvasLayer.new()
	c.name = &"ScreenFinish" # films leave this one alone
	c.layer = 124
	add_child(c)
	_dark = ColorRect.new()
	_dark.color = Color.BLACK
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(_dark)


func _open(secs: float = 0.8) -> void:
	var tw := create_tween()
	tw.tween_property(_dark, ^"color:a", 0.0, secs)
	tw.tween_callback(queue_free)


var _hurried: bool = false
var _quiet: bool = false


## Seven seconds of black is a game that has stopped.
func _hurry(on: bool) -> void:
	if on == _hurried:
		return
	_hurried = on
	if on:
		_quiet = AudioServer.is_bus_mute(0)
	Engine.time_scale = 8.0 if on else 1.0
	AudioServer.set_bus_mute(0, on or _quiet)


func _exit_tree() -> void:
	_hurry(false)


func _rest(secs: float) -> void:
	await get_tree().create_timer(secs, false).timeout


func play(cue: String) -> void:
	player.set(&"_invulnerability", 30.0)
	match cue:
		"wakes", "falls": await _warden(cue == "falls")
		"ride": await _ride()
		"zoo", "end": await _city(cue == "end")
		"link", "vote": await _under(cue == "vote")
		"meet", "many", "one": await _origin(cue)
	_open()


func _warden(down: bool) -> void:
	var dc: Node3D = level.get(&"datacenter")
	player.global_position = dc.to_global(Vector3(0, 0.2, -8.0))
	player.reset_physics_interpolation()
	await _rest(0.4)
	dc.core.call(&"_activate")
	await get_tree().process_frame
	if not dc.core_was_activated:
		dc.call(&"_on_core_activated")
	if not down:
		return
	var b: Node3D = dc.boss
	# Nothing it said on the way up, and nothing he did.
	for said: StringName in [&"_vo_spawn_done", &"_vo_hurt_done", &"_vo_rage_done"]:
		b.set(said, true)
	var ga: Node = get_node_or_null(^"/root/GameAudio")
	if ga != null:
		ga.call(&"stop_narration")
	dc._intro._beats.clear()
	dc._intro.call(&"_finish")
	b.set(&"_emerge_t", 99.0)
	b.global_position = b.get(&"_emerge_origin") + Vector3(0, 0, b.STEP_OUT_DISTANCE)
	b.set(&"_perched_top", false)
	b.set(&"_walled", false)
	b.set(&"_lift", 0.0)
	b.set(&"_bow", 0.0)
	b.call(&"_plant", b.global_position)
	await _rest(1.2)
	# Not while it is up a wall.
	var dread: Variant = b.get(&"_dread")
	if dread is Object and is_instance_valid(dread):
		(dread as Object).set(&"wall", false)
	b.set(&"_walled", false)
	b.set(&"_wall_phase", 0)
	# It has had its pillar already, or it would refuse to die.
	b._club.done = 1
	b.set(&"_chip", 1.0)
	b.set(&"health", 1)
	b.call(&"hit")


func _ride() -> void:
	level._station._talk.hush() # those are for somebody walking in
	await _rest(0.3)
	level.call(&"_begin_city_transition", player)


func _city(last: bool) -> void:
	var world: Node3D = level.get(&"city_world")
	var e: Node3D = world.call(&"get_encounter")
	world.call(&"_start_encounter")
	while int(e.get(&"act")) < e.Act.OPEN:
		await get_tree().process_frame
	if last:
		# Everything but the end of it, quickly and without a sound.
		_hurry(true)
		e.call(&"_near_the_end")
		Engine.time_scale = 5.0 # it is black, and nobody is to sit there
		while int(e.get(&"act")) != e.Act.SHAPE:
			player.set(&"_invulnerability", 9.0)
			if int(e.get(&"act")) == e.Act.MIND and int(e.get(&"_round")) == 2:
				e.call(&"_wear", 150.0)
			await get_tree().process_frame
		Engine.time_scale = 1.0
		await get_tree().process_frame
		e.mind.health = 5
		_hurry(false)


func _under(won: bool) -> void:
	var u: Node3D = level.get(&"under")
	await _rest(0.3)
	u.set(&"_gone", true)
	u.station.light_banks(0, 5)
	u.station.dark(0.1)
	u.keeper.visible = true
	u.keeper.place(4)
	player.global_position = u.to_global(u.H)
	player.reset_physics_interpolation()
	for i in u._who.size():
		u.call(&"_huddle", i, 5.0)
	u.set(&"_gone", false)
	await _rest(1.0)
	if won:
		u._stage = 2
		u.keeper.alone = false
		u._said = {&"miss": true, &"up": true}
		u.keeper.call(&"bare", true)
		u.keeper.boss.health = 0
		u.call(&"_put_on", 0, 0)
		u.call(&"_won")
	else:
		u.call(&"_link_up")


func _origin(cue: String) -> void:
	var o: Node3D = level.get(&"origin")
	await _rest(0.3)
	if int(o.get(&"act")) == o.Act.FALL:
		o.film.skipped = false
		o.call(&"_land")
	player.global_position = o.world.to_global(Vector3(0, 0.1, 7.6))
	player.reset_physics_interpolation()
	o.set(&"_said_in", true)
	o.call(&"_begin_film")
	if cue == "meet":
		# From the moment the lights go.
		o._beats = o._beats.filter(func(b: Array) -> bool: return b[0] >= o.CUT)
		o._t = o.CUT
		await _rest(1.0)
		return
	await get_tree().process_frame
	o.call(&"_skip")
	var f: Node = o.fight
	o.act = o.Act.FIGHT
	f.call(&"begin")
	f.talk.hush()
	f.round_ = 2
	o.last.visible = false
	f._body = f._bodies[1]
	f._body.visible = true
	for k in 3:
		f.call(&"_lamp_down")
	f.world.set(&"twist", 2.6)
	f.call(&"_last_stand")
	if cue == "many":
		return
	f.call(&"_beaten")
	f._beats.clear()
	f._hint.modulate.a = 0.0
	f._me.visible = false
	player.visible = true
	f.call(&"_people", 1.0)
	f.world.set(&"lights", 0.0)
	f.world.call(&"set_look")
	for L: Array in f._lamps:
		L[3] = false
		f.call(&"_relight", L)
		f.call(&"_settle", L, 0.5)
	f._back = f.BACK.size()
	# The last of them to go down is version two, not the red one.
	var two: Node3D = o._gens[1]
	two.call(&"wake")
	two.position = f._body.position
	two.visible = true
	f._body.visible = false
	f._body = two
	await _rest(1.0)
	f.call(&"_all_the_way")
