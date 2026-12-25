extends Node
const Comfort = preload("res://effects_shared/comfort.gd")
## OVERCLOCK DIRECTOR
## Owns three things the rest of the fight hooks into:
##   1. Time: hit-stop, slow-mo on perfect dodges, kill-cam on deaths.
##   2. Screen: a post-process layer (chromatic split, glitch slices, slow-mo
##      grade, danger pulse) driven by what is happening in the fight.

signal adaptation_unlocked(id: StringName)

const OVERCLOCK_TIME: float = 4.0
const OVERCLOCK_DAMAGE_MULT: int = 2

const POST_SHADER: String = """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float aberration = 0.0;
uniform float glitch = 0.0;
uniform float slowmo = 0.0;
uniform float danger = 0.0;
uniform float overclock = 0.0;
uniform float flash = 0.0;
uniform float seed = 0.0;
uniform float dread = 0.0;
uniform float scare = 0.0;
uniform float still = 0.0;
uniform float sway = 1.0; // the player's say over how much the picture moves
float h(float n) { return fract(sin(n * 91.345 + seed) * 47453.5453); }
void fragment() {
	vec2 uv = SCREEN_UV;
	// A jump scare snaps the picture in on its face.
	uv = 0.5 + (uv - 0.5) * (1.0 - 0.30 * scare);
	uv += (vec2(sin(TIME * 41.0), sin(TIME * 33.0 + 1.0))) * 0.003 * scare * sway;
	vec2 c = uv - 0.5;
	float r = length(c);
	// Glitch: horizontal slice displacement in random bands.
	float band = floor(uv.y * mix(18.0, 60.0, h(floor(TIME * 6.0))));
	float slice = step(1.0 - glitch * 0.55, h(band + floor(TIME * 6.0)));
	uv.x += (h(band * 3.1 + floor(TIME * 6.0)) - 0.5) * 0.045 * glitch * slice * sway;
	// Slow-mo: subtle radial zoom smear toward the centre.
	vec2 zoom = c * slowmo * 0.012;
	float ab = (aberration + slowmo * 0.35 + overclock * 0.15) * 0.012 * (0.35 + r * 1.6);
	vec2 dir = normalize(c + 1e-5);
	vec3 col;
	col.r = texture(screen, uv + dir * ab - zoom * 0.5).r;
	col.g = texture(screen, uv - zoom).g;
	col.b = texture(screen, uv - dir * ab - zoom * 1.5).b;
	// Slow-mo grade: crush toward a cold cyan duotone, keep highlights hot.
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 duo = mix(vec3(0.01, 0.03, 0.07), vec3(0.55, 0.95, 1.25), smoothstep(0.0, 0.9, lum));
	col = mix(col, max(duo, col * vec3(1.25, 0.5, 0.4) * step(0.85, lum)), slowmo * 0.72);
	// Scanlines + digital noise ride on the glitch.
	col *= 1.0 - glitch * 0.18 * step(0.5, fract(SCREEN_UV.y * 270.0));
	col += (h(dot(floor(SCREEN_UV * vec2(320.0, 180.0)), vec2(1.0, 57.0)) + TIME) - 0.5) * 0.08 * glitch;
	// Danger: red pulse that breathes in from the edges.
	float edge = smoothstep(0.32, 0.78, r);
	col = mix(col, vec3(0.9, 0.05, 0.03), edge * edge * danger * (0.16 + 0.08 * sin(TIME * 7.0)));
	// Overclock: electric cyan rim.
	col += vec3(0.1, 0.7, 1.0) * edge * edge * overclock * (0.45 + 0.2 * sin(TIME * 8.0));
	// Fear: colour drains to the reds, the corners close in, the image gets grainy.
	float grey = dot(col, vec3(0.299, 0.587, 0.114));
	float red = clamp((col.r - max(col.g, col.b)) * 4.0, 0.0, 1.0);
	col = mix(col, vec3(grey) * vec3(0.95, 1.0, 1.04), dread * 0.55 * (1.0 - red));
	col *= 1.0 - dread * 0.55 * smoothstep(0.36, 0.90, length((SCREEN_UV - 0.5) * vec2(1.15, 1.0)));
	// Dead hall: all that is left is a little grey, and anything burning red.
	col *= 1.0 - still * 0.80 * (1.0 - red * smoothstep(0.35, 0.8, col.r));
	col += (h(dot(floor(FRAGCOORD.xy * 0.75), vec2(1.0, 0.7371)) + fract(TIME) * 7.0) - 0.5) * 0.030 * dread;
	// The burn left on the eye by a face that close.
	col = mix(col, vec3(dot(col, vec3(0.4, 0.4, 0.2)) * 1.5) * vec3(1.15, 0.40, 0.34), scare * 0.22);
	col = mix(col, vec3(1.0), flash);
	COLOR = vec4(col, 1.0);
}
"""

var player: Node3D = null
var boss: Node3D = null

# ---------------------------------------------------------------- adaptive state (inert)
var generation: int = 1
var prior_kills: int = 0
var prior_losses: int = 0
var strafe_bias: float = 0.0
var strafe_conf: float = 0.0
var jump_skill: float = 0.0
var escape_skill: float = 0.0
var _unlocked: Dictionary = {}

# ---------------------------------------------------------------- time
var _slow_until: int = 0
var _slow_scale: float = 1.0
var _stop_until: int = 0
var _time_scale: float = 1.0

# ---------------------------------------------------------------- fx state
var _ab: float = 0.0
var _glitch: float = 0.0
var _slowfx: float = 0.0
var _flash: float = 0.0
var _overclock_t: float = 0.0
var _hits_this_frame: int = 0
var _last_health: float = -1.0
var _player_dead_seen: bool = false
var _boss_dead_seen: bool = false
var _phase2: bool = false

var _layer: CanvasLayer
var _post: ColorRect
var _post_mat: ShaderMaterial
var _callout: Label
var _callout_sub: Label
var _callout_t: float = 0.0
var _term: Label
var _term_lines: Array[String] = []
var _term_typed: int = 0
var _term_full: String = ""
var _oc_label: Label
var _fade: ColorRect
var _reviving: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() != "headless" and OS.get_environment("ROGUE_NO_POST") == "":
		_build_ui()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"rk_boss", Vector4(0, -100, 0, -1))
	RenderingServer.global_shader_parameter_set(&"rk_wave", Vector4(0, 0, 0, -1))
	RenderingServer.global_shader_parameter_set(&"rk_player", Vector4(0, -100, 0, 0))
	Engine.time_scale = 1.0


# ================================================================ rack link
const GLOBALS: Array[StringName] = [&"rk_boss", &"rk_wave", &"rk_wave_col", &"rk_player"]
var _wave_origin: Vector3 = Vector3.ZERO
var _wave_age: float = -1.0
var _wave_col: Color = Color(0, 0, 0, 0)


## Global uniforms the rack shaders read; must exist before they compile.
static var _globals_ready: bool = false


static func ensure_globals() -> void:
	if _globals_ready:
		return
	_globals_ready = true
	for n in GLOBALS:
		RenderingServer.global_shader_parameter_add(n, RenderingServer.GLOBAL_VAR_TYPE_VEC4, Vector4(0, -100, 0, -1))


## Send a shockwave of light through every rack in the hall.
func pulse(origin: Vector3, col: Color, strength: float = 1.0) -> void:
	_wave_origin = origin
	_wave_age = 0.0
	_wave_col = Color(col.r, col.g, col.b, strength)


func _update_racks(dt: float) -> void:
	var bw: float = -1.0
	var bp: Vector3 = Vector3(0, -100, 0)
	if boss != null and is_instance_valid(boss) and boss.get(&"state") == 2:
		bp = boss.global_position
		bw = (0.6 if _phase2 else 0.15) + 0.6 * clampf(float(boss.get(&"_blast_charge_t")) / 0.85, 0.0, 1.0) * float(boss.get(&"_blast_charging") == true)
	RenderingServer.global_shader_parameter_set(&"rk_boss", Vector4(bp.x, bp.y, bp.z, bw))
	var pp: Vector3 = player.global_position if player != null and is_instance_valid(player) else Vector3(0, -100, 0)
	RenderingServer.global_shader_parameter_set(&"rk_player", Vector4(pp.x, pp.y, pp.z, clampf(_overclock_t / 0.6, 0.0, 1.0)))
	if _wave_age >= 0.0:
		_wave_age += dt
		if _wave_age > 6.0:
			_wave_age = -1.0
	RenderingServer.global_shader_parameter_set(&"rk_wave", Vector4(_wave_origin.x, _wave_origin.y, _wave_origin.z, _wave_age))
	RenderingServer.global_shader_parameter_set(&"rk_wave_col", Vector4(_wave_col.r, _wave_col.g, _wave_col.b, _wave_col.a))


func _boss_pos() -> Vector3:
	return boss.global_position if boss != null and is_instance_valid(boss) else Vector3.ZERO


# ================================================================ public API
func attach_player(p: Node3D) -> void:
	player = p


func attach_boss(b: Node3D) -> void:
	boss = b


## Called when the boss finishes emerging.
func on_fight_start() -> void:
	pass


func is_overclocked() -> bool:
	return _overclock_t > 0.0


func boss_damage_mult() -> int:
	return OVERCLOCK_DAMAGE_MULT if _overclock_t > 0.0 else 1


func register_boss_hit() -> void:
	_hits_this_frame += 1
	_ab = maxf(_ab, 0.35)


func enter_phase2() -> void:
	if _phase2:
		return
	_phase2 = true
	hit_stop(0.22)
	_glitch = 0.6
	# No words for it. It goes and gets a pillar.
	pulse(_boss_pos(), Color(1.0, 0.1, 0.03), 1.6)


func perfect_dodge(kind: String) -> void:
	_overclock_t = OVERCLOCK_TIME
	_flash = maxf(_flash, 0.2)
	_ab = 1.0
	if player != null and is_instance_valid(player):
		pulse(player.global_position, Color(0.1, 0.9, 1.0), 1.2)
	_show_callout("PERFECT DODGE", "OVERCLOCK  //  x%d DAMAGE" % OVERCLOCK_DAMAGE_MULT, Color(0.45, 0.95, 1.0))


func slowmo(scale: float, real_seconds: float) -> void:
	_slow_scale = minf(scale, _slow_scale) if Time.get_ticks_msec() < _slow_until else scale
	_slow_until = maxi(_slow_until, Time.get_ticks_msec() + int(real_seconds * 1000.0))


func hit_stop(real_seconds: float) -> void:
	_stop_until = maxi(_stop_until, Time.get_ticks_msec() + int(real_seconds * 1000.0))


# ---------------------------------------------------------------- learning (inert)
## Called every physics tick by the boss while it is fighting.
func observe(_boss_pos: Vector3, _delta: float) -> void:
	pass


func learn_laser_result(_hit: bool) -> void:
	pass


func learn_blast_result(_escaped: bool) -> void:
	pass


func has(_id: StringName) -> bool:
	return false


## How far ahead (seconds of the player's velocity) the boss should lead shots.
func lead_factor() -> float:
	return 0.10


func habit_offset(_boss_pos: Vector3) -> Vector3:
	return Vector3.ZERO


func _unlock(_id: StringName) -> void:
	pass


## Where the two of them stand when it starts.
const ITS_PLACE := Vector3(0.0, 0.0, -36.0)
const HIS_PLACE := Vector3(0.0, 0.15, -7.0)
var _again: Tween


## Killed here, the fight starts over: all of it, whole, and him in front of it.
## Runs on the wall clock, well inside the time the player waits for the menu.
func on_player_killed() -> void:
	if _reviving:
		return
	if _won():
		_get_up()
		return
	_reviving = true
	var label: Label = player.get(&"_death_label")
	if label != null:
		label.text = "UNIT-07 OFFLINE\nREBOOTING"
	if _fade == null:
		var over := CanvasLayer.new()
		over.layer = 80
		add_child(over)
		_fade = ColorRect.new()
		_fade.color = Color(0, 0, 0, 0)
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		over.add_child(_fade)
	_again = create_tween().set_ignore_time_scale(true).set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_again.tween_interval(1.0)
	_again.tween_property(_fade, ^"color:a", 1.0, 0.4)
	_again.tween_callback(_put_back)
	_again.tween_interval(0.25)
	_again.tween_property(_fade, ^"color:a", 0.0, 0.5)


func _won() -> bool:
	return boss != null and is_instance_valid(boss) and boss.get(&"_dead") == true


## It was already falling, or his last shot got there after he did. That is a win:
## he is on his feet where he is.
func _get_up() -> void:
	_reviving = false
	if _again != null:
		_again.kill()
	if _fade != null:
		_fade.color.a = 0.0
	_slow_until = 0
	player.call(&"revive", 8.0)


func _put_back() -> void:
	_reviving = false
	if not is_instance_valid(player):
		return
	if _won():
		_get_up()
		return
	_slow_until = 0
	_stop_until = 0
	_time_scale = 1.0
	Engine.time_scale = 1.0
	_overclock_t = 0.0
	_phase2 = false
	_callout_t = 0.0
	_wave_age = -1.0
	_glitch = 0.0
	_ab = 0.0
	player.global_position = HIS_PLACE
	player.velocity = Vector3.ZERO
	player.set(&"_knockback_velocity", Vector3.ZERO)
	player.call(&"set_respawn_position", HIS_PLACE)
	player.reset_physics_interpolation()
	get_parent().call(&"put_back")
	if boss != null and is_instance_valid(boss):
		boss.call(&"begin_again", ITS_PLACE, player)
	player.call(&"revive", 3.0)
	# Looking at it, and settled before the picture is back.
	var pad: Node = player.get(&"player_input")
	pad.set(&"scripted", true)
	pad.set(&"lock_point", ITS_PLACE + Vector3.UP * 5.0)
	for i in 90:
		pad.call(&"_track_lock_camera", 1.0 / 60.0)
	pad.set(&"scripted", false)


# ---------------------------------------------------------------- said once, when it is needed
## What, on keys, on a pad, and with which button.
const LESSONS: Array = [
	["fire", "HOLD   E     FIRE", "HOLD   %s     FIRE", "right"],
	["charge", "HOLD   C     CHARGE THE SHOT", "HOLD   %s     CHARGE THE SHOT", "charge"],
	["left", "HOLD   F     FIRE THE LEFT ARM TOO", "HOLD   %s     FIRE THE LEFT ARM TOO", "left"],
	["lock", "Q     LOCK ON", "%s     LOCK ON", "lock"],
	["step", "CTRL + DIRECTION     QUICK STEP", "%s + STICK     QUICK STEP", "step"],
]
const LESSON_TIME: float = 6.0
var _lesson: int = 0
var _lesson_t: float = 0.0
var _hint: Label


func _teach(dt: float) -> void:
	if _hint == null or _lesson >= LESSONS.size() or player == null or not is_instance_valid(player):
		if _hint != null:
			_hint.modulate.a = move_toward(_hint.modulate.a, 0.0, dt * 3.0)
		return
	var pad: Node = player.get(&"player_input")
	var hall: Node = get_parent()
	var opened: bool = hall.get(&"core_was_activated") == true
	var ready: bool = false
	var learnt: bool = false
	match _lesson:
		0:
			ready = not opened and player.global_position.z < -8.0
			learnt = pad.get(&"shooting") == true or opened
		1:
			ready = not opened
			learnt = float(player.get(&"charge_ratio")) > 0.35 or opened
		2:
			ready = not opened
			learnt = pad.get(&"left_shooting") == true or opened
		3:
			ready = boss != null and is_instance_valid(boss) and boss.get(&"state") == 2
			learnt = ready and pad.get(&"locked_on") == true
		4:
			ready = boss != null and is_instance_valid(boss) and boss.get(&"state") == 2
			learnt = ready and (player.get(&"glide") as Node).call(&"stepping") == true
	ready = ready and pad.get(&"scripted") != true and player.get(&"_dead") != true
	if ready:
		_lesson_t += dt
		_hint.text = LESSONS[_lesson][2] % Comfort.named(LESSONS[_lesson][3]) if Comfort.pad else LESSONS[_lesson][1]
	_hint.modulate.a = move_toward(_hint.modulate.a, 0.9 if ready and not learnt else 0.0, dt * 3.0)
	if learnt or _lesson_t > LESSON_TIME:
		if _hint.modulate.a <= 0.0 or not ready:
			_lesson += 1
			_lesson_t = 0.0
		elif _lesson_t > LESSON_TIME:
			_hint.modulate.a = move_toward(_hint.modulate.a, 0.0, dt * 6.0)


func on_boss_killed() -> void:
	pass


# ================================================================ frame
func _process(_delta: float) -> void:
	var real_dt: float = minf(get_process_delta_time() / maxf(Engine.time_scale, 0.01), 0.1)
	var now: int = Time.get_ticks_msec()
	# Parked (city / legacy world took over): hide every overlay and release time.
	var host := get_parent() as Node3D
	var parked: bool = host != null and not host.is_visible_in_tree()
	if _layer != null:
		_layer.visible = not parked
		var hud := get_node_or_null(^"OverclockHUD") as CanvasLayer
		if hud != null:
			hud.visible = not parked
	if parked:
		if Engine.time_scale != 1.0:
			Engine.time_scale = 1.0
		return

	if _hits_this_frame >= 2:
		hit_stop(0.05 + 0.018 * _hits_this_frame)
	_hits_this_frame = 0

	_watch_player()
	_watch_boss()
	_teach(real_dt)

	# Time scale: hit-stop beats slow-mo beats normal; ease back out of slow-mo.
	var target: float = 1.0
	if now < _stop_until:
		target = 0.03
	elif now < _slow_until:
		target = _slow_scale
	if target < _time_scale:
		_time_scale = target
	else:
		_time_scale = lerpf(_time_scale, target, 1.0 - exp(-real_dt * 7.0))
	Engine.time_scale = _time_scale

	_overclock_t = maxf(0.0, _overclock_t - real_dt * Engine.time_scale)
	var slow_target: float = 1.0 if now < _slow_until else 0.0
	_slowfx = lerpf(_slowfx, slow_target, 1.0 - exp(-real_dt * (14.0 if slow_target > _slowfx else 4.0)))
	_ab = lerpf(_ab, 0.0, 1.0 - exp(-real_dt * 5.0))
	_glitch = lerpf(_glitch, 0.0, 1.0 - exp(-real_dt * 4.0))
	_flash = lerpf(_flash, 0.0, 1.0 - exp(-real_dt * 9.0))
	_update_racks(get_process_delta_time())
	_update_ui(real_dt)


func _watch_player() -> void:
	if player == null or not is_instance_valid(player):
		return
	var hp: Variant = player.get(&"health")
	if typeof(hp) != TYPE_FLOAT:
		return
	var health: float = hp
	if _last_health >= 0.0 and health < _last_health - 0.01:
		var dmg: float = _last_health - health
		_glitch = maxf(_glitch, clampf(dmg / 28.0, 0.25, 1.0))
		_ab = maxf(_ab, clampf(dmg / 20.0, 0.3, 1.2))
		if dmg >= 15.0:
			hit_stop(0.09)
	if health <= 0.0 and not _player_dead_seen:
		_player_dead_seen = true
		slowmo(0.2, 0.3) # the blow; then he falls as fast as he would
		_glitch = 1.0
		on_player_killed()
	elif health > 0.0:
		_player_dead_seen = false
	_last_health = health


func _watch_boss() -> void:
	if boss == null or not is_instance_valid(boss) or _boss_dead_seen:
		return
	if boss.get(&"_dead") == true:
		_boss_dead_seen = true
		if _reviving:
			_get_up()
		# One beat to see it was that shot. Then all of it comes down at its own speed.
		hit_stop(0.14)
		slowmo(0.45, 0.55)
		_flash = 0.18
		pulse(_boss_pos(), Color(1.0, 0.8, 0.35), 2.0)
		on_boss_killed()


# ================================================================ UI
func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "OverclockFX"
	_layer.layer = 3
	add_child(_layer)
	_post = ColorRect.new()
	_post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_post_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = POST_SHADER
	_post_mat.shader = sh
	_post.material = _post_mat
	_layer.add_child(_post)

	var hud := CanvasLayer.new()
	hud.name = "OverclockHUD"
	hud.layer = 6
	add_child(hud)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(root)

	_callout = _make_label(root, 64, Color(0.45, 0.95, 1.0))
	_callout.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_callout.offset_top = -190
	_callout.offset_bottom = -110
	_callout.offset_left = -800
	_callout.offset_right = 800
	_callout_sub = _make_label(root, 22, Color(0.8, 0.9, 1.0))
	_callout_sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_callout_sub.offset_top = -108
	_callout_sub.offset_bottom = -78
	_callout_sub.offset_left = -800
	_callout_sub.offset_right = 800
	for l in [_callout, _callout_sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.modulate.a = 0.0
		l.visible = false

	_term = _make_label(root, 15, Color(0.45, 1.0, 0.7))
	_term.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_term.offset_left = -520
	_term.offset_right = -28
	_term.offset_top = 150
	_term.offset_bottom = 330
	_term.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_term.visible = false

	_hint = _make_label(root, 34, Color(1, 1, 1))
	_hint.add_theme_font_override(&"font", preload("res://player/thin_bar.gd").lettering())
	_hint.anchor_right = 1.0
	_hint.anchor_top = 0.80
	_hint.anchor_bottom = 0.80
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.modulate.a = 0.0

	_oc_label = _make_label(root, 20, Color(0.45, 0.95, 1.0))
	_oc_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_oc_label.offset_top = -150
	_oc_label.offset_bottom = -120
	_oc_label.offset_left = -300
	_oc_label.offset_right = 300
	_oc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_oc_label.visible = false


func _make_label(parent: Control, size_px: int, col: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", maxi(4, size_px / 6))
	parent.add_child(l)
	return l


func _show_callout(title: String, sub: String, col: Color) -> void:
	if _callout == null:
		return
	_callout.visible = false
	_callout_sub.visible = false
	_callout.text = title
	_callout_sub.text = sub
	_callout.add_theme_color_override("font_color", col)
	_callout_t = 1.6


func _log(line: String) -> void:
	_term_lines.append(line)
	while _term_lines.size() > 7:
		_term_lines.pop_front()
	var prev_len: int = _term_full.length()
	_term_full = "\n".join(_term_lines)
	_term_typed = clampi(_term_typed - (prev_len - _term_full.length() + line.length() + 1), 0, _term_full.length())
	_glitch = maxf(_glitch, 0.25)


var _type_accum: float = 0.0
var _dread_fx: float = 0.0
var _scare_fx: float = 0.0


func scare() -> void:
	_scare_fx = 1.0
	_ab = maxf(_ab, 1.2)
	_glitch = maxf(_glitch, 0.6)


func _update_ui(real_dt: float) -> void:
	if _post_mat == null:
		return
	var danger: float = 0.0
	if player != null and is_instance_valid(player):
		var hp: Variant = player.get(&"health")
		if typeof(hp) == TYPE_FLOAT:
			danger = clampf(1.0 - float(hp) / 30.0, 0.0, 1.0)
	if _phase2 and not _boss_dead_seen:
		danger = maxf(danger, 0.3)
	_post_mat.set_shader_parameter("aberration", _ab)
	_post_mat.set_shader_parameter("glitch", _glitch)
	_post_mat.set_shader_parameter("slowmo", _slowfx)
	_post_mat.set_shader_parameter("danger", danger)
	_post_mat.set_shader_parameter("overclock", clampf(_overclock_t / 0.6, 0.0, 1.0))
	var fear: float = 0.0
	if boss != null and is_instance_valid(boss) and not _boss_dead_seen and boss.visible:
		fear = 0.45 + 0.55 * boss._dread.dark
	_dread_fx = move_toward(_dread_fx, fear, real_dt * 1.5)
	_scare_fx = move_toward(_scare_fx, 0.0, real_dt * 1.7)
	_post_mat.set_shader_parameter("dread", _dread_fx)
	_post_mat.set_shader_parameter("still", boss._dread.still if fear > 0.0 and boss._dread.mode not in [13, 14] else 0.0)
	_post_mat.set_shader_parameter("scare", _scare_fx * _scare_fx)
	_post_mat.set_shader_parameter("flash", _flash)
	_post_mat.set_shader_parameter("seed", floorf(Time.get_ticks_msec() / 170.0))
	_post_mat.set_shader_parameter("sway", Comfort.shake)

	_callout_t = maxf(0.0, _callout_t - real_dt)
	var a: float = clampf(_callout_t / 0.35, 0.0, 1.0)
	var pop: float = 1.0 + 0.25 * clampf((_callout_t - 1.35) / 0.25, 0.0, 1.0)
	_callout.modulate.a = a
	_callout_sub.modulate.a = a
	_callout.pivot_offset = _callout.size * 0.5
	_callout.scale = Vector2.ONE * pop

	_type_accum += real_dt * 90.0
	var steps: int = int(_type_accum)
	_type_accum -= steps
	_term_typed = mini(_term_typed + steps, _term_full.length())
	var cursor: String = "_" if int(Time.get_ticks_msec() / 300) % 2 == 0 else " "
	_term.text = _term_full.substr(0, _term_typed) + (cursor if _term_full != "" else "")

	_oc_label.text = ""
