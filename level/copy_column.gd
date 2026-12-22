extends Node3D
## The last few copies, still on their way out. They walk the red road ahead of
## you in single file, never look round, never let you catch up, and go into the
## light one after another.

const Body = preload("res://player/android_body.gd")
const ROOT := ^"Robot_Skeleton/Skeleton3D:root"
const COUNT: int = 5
const GAP: float = 2.6
const LEAD: float = 15.0 ## the last of them stays at least this far ahead
const WALK: float = 1.7

var _path: PackedVector3Array
var _road: PackedFloat32Array
var _them: Array[Node3D] = []
var _anims: Array[AnimationPlayer] = []
var _tail: float = LEAD
var _player_at: float = 0.0


func start(path: PackedVector3Array, road: PackedFloat32Array) -> void:
	_path = path
	_road = road
	var scene: PackedScene = load("res://player/model/player.glb")
	for i in COUNT:
		var model: Node3D = scene.instantiate()
		add_child(model)
		var skel := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		Body.build(skel, {"plate": Color(0.03, 0.03, 0.034), "joint": Color(0.05, 0.05, 0.055), "glow": Color(1.0, 0.07, 0.03)})
		var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		ap.root_motion_track = ROOT
		ap.play(&"walking_nogun")
		ap.advance(0.31 * float(i))
		_them.append(model)
		_anims.append(ap)
	_place()


func keep_ahead(player_at: float) -> void:
	_player_at = player_at


func _process(delta: float) -> void:
	if _them.is_empty():
		return
	# Unhurried, unless you are gaining on them.
	var gap: float = _tail - _player_at
	var speed: float = lerpf(9.0, WALK, smoothstep(LEAD - 3.0, LEAD + 6.0, gap)) * (1.0 if gap < 45.0 else 0.0)
	_tail += speed * delta
	for ap in _anims:
		var want: StringName = &"running_nogun" if speed > 4.0 else &"walking_nogun" if speed > 0.1 else &"Idle"
		if ap.current_animation != want:
			ap.play(want, 0.25)
		ap.speed_scale = clampf(speed / (6.0 if speed > 4.0 else WALK), 0.7, 1.6) if speed > 0.1 else 1.0
	_place()


func _place() -> void:
	for i in range(_them.size() - 1, -1, -1):
		var d: float = _tail + GAP * float(i)
		if d > _road[-1] - 1.0:
			_them[i].queue_free()
			_them.remove_at(i)
			_anims.remove_at(i)
			continue
		var k: int = clampi(_road.bsearch(d), 1, _path.size() - 1)
		var a: Vector3 = _path[k - 1]
		var b: Vector3 = _path[k]
		_them[i].position = a.lerp(b, clampf((d - _road[k - 1]) / maxf(_road[k] - _road[k - 1], 0.001), 0.0, 1.0)) + Vector3.DOWN * 0.05
		var along: Vector3 = b - a
		if Vector2(along.x, along.z).length() > 0.05:
			_them[i].rotation.y = lerp_angle(_them[i].rotation.y, atan2(along.x, along.z), 0.15)
