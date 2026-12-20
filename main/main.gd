extends Node

const FADE_LAYER: int = 128
const FADE_TIME: float = 0.32
const FADE_COLOR := Color(0.008, 0.016, 0.028, 1.0)
const MENU_SCENE_PATH: String = "res://menu/menu.tscn"

var _scene: Node = null
var _fade_layer: CanvasLayer = null
var _fade_rect: ColorRect = null
var _fade_tween: Tween = null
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
	randomize()
	Settings.apply_display_mode(get_window(), int(Settings.config_file.get_value("video", "display_mode")))
	go_to_main_menu()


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
	if _is_headless or _fade_rect == null:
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
