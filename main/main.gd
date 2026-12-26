extends Node

const FADE_LAYER: int = 128
const FADE_TIME: float = 0.32
const FADE_COLOR := Color(0.008, 0.016, 0.028, 1.0)
const MENU_SCENE_PATH: String = "res://menu/menu.tscn"
## Cinematic finishing layer: sits above the 3D world but below every HUD
## (objective HUD layer 5, player HUD layer 10, fades 126/128). Single unshaded
## quad with pure ALU edge shading — no texture reads, negligible GPU cost.
const FINISH_LAYER: int = 4
const FINISH_SHADER_CODE: String = """
shader_type canvas_item;
render_mode unshaded;
uniform vec3 edge_tint : source_color = vec3(0.008, 0.02, 0.045);
uniform float vignette_strength : hint_range(0.0, 0.6) = 0.32;
uniform float top_scrim_strength : hint_range(0.0, 0.5) = 0.16;
uniform float grain = 0.055;
uniform float bottom_scrim_strength : hint_range(0.0, 0.5) = 0.20;
void fragment() {
	vec2 uv = UV;
	vec2 c = uv - vec2(0.5);
	float r = length(c * vec2(1.12, 1.0));
	float vig = smoothstep(0.36, 0.80, r);
	vig *= vig;
	float top = smoothstep(0.22, 0.0, uv.y);
	float bottom = smoothstep(0.78, 1.0, uv.y);
	float alpha = max(vig * vignette_strength, max(top * top_scrim_strength, bottom * bottom_scrim_strength));
	alpha = clamp(alpha, 0.0, 0.85);
	// Grain, a new roll of it every twenty-fourth of a second.
	vec2 g = floor(FRAGCOORD.xy / 1.6) + floor(TIME * 24.0) * vec2(37.0, 17.0);
	float n = fract(sin(dot(mod(g, 1024.0), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	float ga = abs(n) * grain;
	float a = 1.0 - (1.0 - alpha) * (1.0 - ga);
	COLOR = vec4((edge_tint * alpha * (1.0 - ga) + vec3(step(0.0, n)) * ga) / max(a, 0.0001), a);
}
"""

var _scene: Node = null
var _fade_layer: CanvasLayer = null
var _fade_rect: ColorRect = null
var _fade_tween: Tween = null
var _finish_layer: CanvasLayer = null
var _finish_rect: ColorRect = null
var _finish_material: ShaderMaterial = null
var _is_headless: bool = false


func _ready() -> void:
	_is_headless = DisplayServer.get_name() == "headless"
	multiplayer.server_relay = false
	if _is_headless:
		Engine.max_fps = 60
	else:
		if RenderingServer.get_current_rendering_method() != "forward_plus":
			push_warning(
				"Rogue: Forward+ renderer unavailable (running '%s'). Advanced effects use reduced fallback settings."
				% RenderingServer.get_current_rendering_method()
			)
		_create_fade_overlay()
		_create_finish_overlay()
	randomize()
	Settings.apply_display_mode(get_window(), int(Settings.config_file.get_value("video", "display_mode")))
	# The menu does this too. Straight into a scene there is no menu, and it has to look the same.
	Settings.apply_graphics_settings(get_window(), Environment.new(), self)
	if OS.get_environment("ROGUE_BOSS_TEST") != "":
		var harness: Node = load("res://tools/boss_test.gd").new()
		add_child(harness)
		return
	if user_args_watch():
		return
	# Dev shortcuts: `-- --city` (downtown arena) and `-- --orb` (restored
	# original station right at the orb portal) skip the menu and load the
	# level straight away; level.gd jumps to the requested sector.
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	if user_args.has("--coda"):
		(load("res://prologue/prologue.gd") as Script).set(&"coda", true)
	for k in range(1, 5):
		if user_args.has("--desk%d" % k):
			(load("res://desk/desk.gd") as Script).set(&"part", k)
			call_deferred(&"change_scene_to_packed", load("res://desk/desk.tscn"))
			return
	if user_args.has("--desk") or user_args.has("--midnight"):
		(load("res://desk/desk.gd") as Script).set(&"ending", user_args.has("--midnight"))
		call_deferred(&"change_scene_to_packed", load("res://desk/desk.tscn"))
		return
	if user_args.has("--prologue") or user_args.has("--coda"):
		call_deferred(&"change_scene_to_packed", load("res://prologue/prologue.tscn"))
		return
	if user_args.has("--city") or user_args.has("--origin") or user_args.has("--under") or user_args.has("--orb") or user_args.has("--legacy") or Array(user_args).any(func(a: String) -> bool: return a.begins_with("--scene=")):
		var lvl: PackedScene = ResourceLoader.load("res://level/level.tscn", "", ResourceLoader.CACHE_MODE_REUSE) as PackedScene
		if lvl != null:
			call_deferred(&"change_scene_to_packed", lvl)
			return
	go_to_main_menu()


## `-- --watch=N`: the Nth scene on the menu, and he plays it himself.
func user_args_watch() -> bool:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--watch="):
			var s: Array = (load("res://level/cue.gd") as Script).get(&"SCENES")[int(a.get_slice("=", 1))]
			watch.call_deferred(s)
			return true
	return false


## Straight into scene `s` with nobody at the controls.
func watch(s: Array) -> void:
	const Cue = preload("res://level/cue.gd")
	var level := load("res://level/level.tscn") as PackedScene
	var first: PackedScene = level
	Cue.now = ""
	Cue.visiting = true
	if s[2] == "desk":
		var desk := load("res://desk/desk.gd") as Script
		desk.set(&"next", level)
		desk.set(&"part", 0)
		desk.set(&"ending", s[3] == "midnight")
		first = load("res://desk/desk.tscn")
	elif s[2] == "prologue":
		var lab := load("res://prologue/prologue.gd") as Script
		lab.set(&"next", level)
		lab.set(&"coda", s[3] == "coda")
		first = load("res://prologue/prologue.tscn")
	else:
		var lv := load("res://level/level.gd") as Script
		lv.set(&"start_at", s[2])
		lv.set(&"from_the_top", false)
		Cue.now = s[3]
	change_scene_to_packed(first)
	var w: Node = (load("res://level/watcher.gd") as Script).new()
	w.set(&"main", self)
	add_child(w)


func _create_fade_overlay() -> void:
	# Persistent overlay kept above every scene so scene swaps never reallocate it.
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "SceneFade"
	_fade_layer.layer = FADE_LAYER
	_fade_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.name = "Fade"
	_fade_rect.color = FADE_COLOR
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_rect)
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.visible = false


func _create_finish_overlay() -> void:
	_finish_layer = CanvasLayer.new()
	_finish_layer.name = "ScreenFinish"
	_finish_layer.layer = FINISH_LAYER
	_finish_layer.visible = false
	add_child(_finish_layer)
	_finish_rect = ColorRect.new()
	_finish_rect.name = "Finish"
	_finish_rect.color = Color.WHITE
	_finish_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = FINISH_SHADER_CODE
	_finish_material = ShaderMaterial.new()
	_finish_material.shader = shader
	_finish_rect.material = _finish_material
	_finish_layer.add_child(_finish_rect)
	_finish_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _update_finish_for_scene(scene_root: Node) -> void:
	if _finish_layer == null:
		return
	# Only 3D gameplay gets the cinematic edge shading; the menu owns its own
	# terminal-style backdrop and stays crisp.
	_finish_layer.visible = scene_root.has_method(&"setup_datacenter_scene") or scene_root.name == &"Prologue" or scene_root.name == &"Desk"


func go_to_main_menu() -> void:
	var menu: PackedScene = ResourceLoader.load(MENU_SCENE_PATH, "", ResourceLoader.CACHE_MODE_REUSE)
	if menu == null:
		push_error("Rogue: failed to load main menu scene.")
		return
	# Always restore the OS cursor for the menu (gameplay captures it; the death
	# path returns here directly without going through level quit).
	if not _is_headless:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	change_scene_to_packed(menu)


func replace_main_scene(resource: PackedScene) -> void:
	call_deferred("change_scene_to_packed", resource)


func change_scene_to_packed(resource: PackedScene) -> void:
	if resource == null:
		push_error("Rogue: tried to switch to a null scene.")
		return
	var node: Node = resource.instantiate()
	if _scene != null and is_instance_valid(_scene):
		if _scene.get_parent() == self:
			remove_child(_scene)
		_scene.queue_free()
	_scene = node
	add_child(node)
	_polish_scene_overlays(node)
	_update_finish_for_scene(node)
	if node.has_signal(&"quit"):
		node.quit.connect(go_to_main_menu)
	if node.has_signal(&"replace_main_scene"):
		node.replace_main_scene.connect(replace_main_scene)
	_play_scene_fade_in()


## Keeps the gameplay scene's built-in debug readout legible over bright
## environments: wider right-aligned box, subtle tint and a dark outline so it
## doesn't get lost in glow/light beams. Content and toggle behavior are untouched.
func _polish_scene_overlays(scene_root: Node) -> void:
	var dbg: Node = scene_root.get_node_or_null(^"Debug")
	if not (dbg is Label):
		return
	var lbl: Label = dbg as Label
	var scr: Script = lbl.get_script() as Script
	if scr == null or String(scr.resource_path) != "res://level/debug.gd":
		return
	lbl.offset_left = -300.0
	lbl.offset_right = -18.0
	lbl.offset_top = 14.0
	lbl.add_theme_font_size_override(&"font_size", 16)
	lbl.add_theme_color_override(&"font_color", Color(0.8, 0.9, 1.0, 0.82))
	lbl.add_theme_color_override(&"font_outline_color", Color(0.01, 0.03, 0.06, 0.88))
	lbl.add_theme_constant_override(&"outline_size", 4)


## Brief dark-to-scene fade after each scene swap hides the pop of fullscreen
## transitions, shader warm-up and the player model spawn. Purely cosmetic.
func _play_scene_fade_in() -> void:
	if _is_headless or _fade_rect == null or _scene.get(&"_is_end") == true:
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_rect.color = FADE_COLOR
	_fade_rect.visible = true
	_fade_tween = create_tween()
	_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fade_tween.tween_property(_fade_rect, "color:a", 0.0, FADE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade_tween.tween_callback(_finish_scene_fade)


func _finish_scene_fade() -> void:
	if is_instance_valid(_fade_rect):
		_fade_rect.visible = false
