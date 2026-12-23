extends SubViewport
## The graphics card builds each effect the first time it is drawn, and the game
## stands still while it does. So everything a fight will show is drawn once,
## small and far under the floor, before anybody has to dodge.

const DEEP := Vector3(0.0, -900.0, 0.0)
const FRAMES: int = 24

static var _kept: Array[Resource] = [] ## let go of the last one and it is built again

var _stand: Node3D
var _n: int = 0


static func draw(by: Node3D, boss: bool = false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var v: SubViewport = (load("res://effects_shared/warm_fx.gd") as Script).new()
	v.set_meta(&"boss", boss)
	by.add_child.call_deferred(v)


func _ready() -> void:
	var main: Viewport = get_parent().get_viewport()
	size = Vector2i(64, 64)
	world_3d = main.find_world_3d()
	# Built for this picture means built for that one, if they are set the same.
	msaa_3d = main.msaa_3d
	screen_space_aa = main.screen_space_aa
	use_taa = main.use_taa
	use_debanding = main.use_debanding
	use_hdr_2d = main.use_hdr_2d
	scaling_3d_mode = main.scaling_3d_mode
	scaling_3d_scale = main.scaling_3d_scale
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var cam := Camera3D.new()
	cam.far = 80.0
	add_child(cam)
	cam.global_position = DEEP + Vector3(0.0, 1.0, 14.0)
	cam.make_current()
	_stand = Node3D.new()
	add_child(_stand)
	_stand.global_position = DEEP
	var floor_ := StaticBody3D.new()
	_stand.add_child(floor_)
	var B: Script = load("res://player/bullet/bullet.gd")
	var Hit: Script = load("res://effects_shared/impact.gd")
	for power: float in [0.0, 1.0]:
		var sparks: Node3D = B.ImpactSparks.new()
		_stand.add_child(sparks)
		sparks.call(&"setup", Color(0.34, 0.66, 1.0), power, Vector3.UP, true)
		var burst: Node3D = B.ChargedBurst.new()
		_stand.add_child(burst)
		burst.call(&"setup", power)
		Hit.call(&"land", _stand, DEEP, Vector3.UP, power, Color(0.34, 0.66, 1.0), floor_)
	_stand.add_child((load("res://player/nova_blast.gd") as Script).new())
	# One of each thing that flies: a tap, a full charge, the globe, one of theirs.
	for kind: Array in [[true, 1, 0.0], [true, 5, 0.0], [true, 1, 1.0], [false, 1, 0.0]]:
		var b: CharacterBody3D = (load("res://player/bullet/bullet.tscn") as PackedScene).instantiate()
		b.set(&"player_owned", kind[0])
		b.set(&"charge_hits", kind[1])
		b.set(&"nova", kind[2])
		_stand.add_child(b)
		b.set_physics_process(false)
		(b.get_node(^"CollisionShape3D") as CollisionShape3D).disabled = true
	if get_meta(&"boss", false):
		var blast: Node3D = (load("res://datacenter/boss_blast_effect.gd") as Script).new()
		blast.set(&"radius", 5.0)
		blast.set(&"ground_y", DEEP.y)
		_stand.add_child(blast)
		var laser: Node3D = (load("res://datacenter/boss_laser.gd") as Script).new()
		laser.call(&"_build")
		for part: Node in laser.get_children():
			laser.remove_child(part)
			(part as Node3D).top_level = false
			(part as Node3D).visible = true
			_stand.add_child(part)
			(part as Node3D).position = Vector3.ZERO
		laser.free()


func _process(_delta: float) -> void:
	_n += 1
	if _n == 6 and _kept.size() < 400:
		for n: Node in _stand.find_children("*", "VisualInstance3D", true, false):
			for r: Variant in [n.get(&"material_override"), n.get(&"mesh"), n.get(&"process_material"), n.get(&"draw_pass_1")]:
				if r is Resource and not _kept.has(r):
					_kept.append(r)
	if _n >= FRAMES:
		queue_free()
