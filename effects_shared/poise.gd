extends RefCounted
## The rig's idles heave like somebody out of breath: seven centimetres of
## chest, several times a clip. A machine stands still. Every key is drawn in
## towards the clip's own average pose; walks and runs are left alone.

const KEEP: Dictionary = {&"Idle": 0.40, &"Idlecombat": 0.16, &"Idlecombatrest": 0.16}


static func settle(ap: AnimationPlayer) -> void:
	for clip: StringName in KEEP:
		if not ap.has_animation(clip):
			continue
		var an: Animation = ap.get_animation(clip)
		if an.has_meta(&"settled"):
			continue
		an.set_meta(&"settled", true)
		var k: float = KEEP[clip]
		for t in an.get_track_count():
			var n: int = an.track_get_key_count(t)
			if n < 2 or an.track_is_compressed(t):
				continue
			match an.track_get_type(t):
				Animation.TYPE_POSITION_3D:
					var mid := Vector3.ZERO
					for i in n:
						mid += an.track_get_key_value(t, i) / float(n)
					for i in n:
						an.track_set_key_value(t, i, mid.lerp(an.track_get_key_value(t, i), k))
				Animation.TYPE_ROTATION_3D:
					var first: Quaternion = an.track_get_key_value(t, 0)
					var sum := Vector4.ZERO
					for i in n:
						var q: Quaternion = an.track_get_key_value(t, i)
						if q.dot(first) < 0.0:
							q = -q
						sum += Vector4(q.x, q.y, q.z, q.w)
					sum = sum.normalized()
					var mid := Quaternion(sum.x, sum.y, sum.z, sum.w)
					for i in n:
						an.track_set_key_value(t, i, mid.slerp(an.track_get_key_value(t, i), k))
