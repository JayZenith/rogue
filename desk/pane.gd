extends SubViewport
## A screen that something is really on: the agent he talks to, the feed he
## cannot stop reading, or the inside of a model.

const MONO := preload("res://desk/mono.ttf")
const Bar = preload("res://player/thin_bar.gd")
const INK := Color(0.86, 0.86, 0.84)
const DIM := Color(0.46, 0.46, 0.47)
const HOT := Color(0.93, 0.52, 0.34)

signal key

var _text: RichTextLabel
var _foot: Label
var _side: Label
var _pic: TextureRect
var _page: Control
var _typed: int = 0
var _full: String = ""
var _tw: Tween
var _blink: float = 0.0
var lines: Array[String] = []
var typed: String = "" ## what is on the line he is writing
var cursor: bool = true


func _init(px: Vector2i) -> void:
	size = px
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	disable_3d = true
	gui_disable_input = true


func _back(c: Color) -> void:
	var b := ColorRect.new()
	b.color = c
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(b)


# ---------------------------------------------------------------- the agent
func terminal(font: int = 34) -> void:
	_back(Color(0.030, 0.030, 0.034))
	_pic = TextureRect.new()
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pic.modulate.a = 0.0
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.scroll_active = false
	_text.add_theme_font_override(&"normal_font", MONO)
	_text.add_theme_font_size_override(&"normal_font_size", font)
	_text.add_theme_color_override(&"default_color", INK)
	_text.add_theme_constant_override(&"line_separation", 10)
	_text.position = Vector2(76, size.y * 0.15)
	_text.size = Vector2(size) - Vector2(152, size.y * 0.30)
	add_child(_text)
	for k in 2:
		var l := Label.new()
		l.add_theme_font_override(&"font", MONO)
		l.add_theme_font_size_override(&"font_size", int(font * 0.72))
		l.add_theme_color_override(&"font_color", DIM)
		l.position = Vector2(76, size.y * 0.875)
		l.size = Vector2(size.x - 152, 40)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if k == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		add_child(l)
		if k == 0:
			_foot = l
		else:
			_side = l
	add_child(_pic)
	_draw_text()


func status(model: String, left: int) -> void:
	_foot.text = model
	_side.text = "context left: %d%%" % left
	_side.add_theme_color_override(&"font_color", DIM if left > 15 else HOT)


func _draw_text() -> void:
	if _text == null:
		return
	var s: String = "\n".join(lines)
	if cursor:
		s += ("\n" if s != "" else "") + "[color=#8d8d8d]>[/color] " + typed + ("[bgcolor=#d8d8d4] [/bgcolor]" if _blink < 0.55 else "")
	_text.text = s
	# Full: the oldest line goes off the top, and never the newest off the bottom.
	while _text.get_content_height() > _text.size.y and s.contains("\n"):
		s = s.substr(s.find("\n") + 1)
		_text.text = s


func wipe() -> void:
	lines.clear()
	typed = ""
	_draw_text()


## He writes it.
func type(s: String, secs: float) -> void:
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_method(func(f: float) -> void:
		# In bursts, the way people do.
		var n: int = clampi(int(f + 1.6 * sin(f * 0.55) * (1.0 - f / float(s.length()))), 0, s.length())
		if n != typed.length():
			if n > typed.length():
				key.emit()
			typed = s.substr(0, n)
			_blink = 0.0
			_draw_text(), 0.0, float(s.length()), secs)


func enter() -> void:
	if _tw != null:
		_tw.kill()
	lines.append("[color=#8d8d8d]>[/color] " + typed + "\n")
	typed = ""
	_draw_text()


func answer(s: String) -> void:
	lines.append(s + "\n")
	_draw_text()


func amend(s: String) -> void:
	lines[-1] = s + "\n"
	_draw_text()


## What it made.
func show_game(tex: Texture2D, secs: float = 0.0) -> void:
	_pic.texture = tex
	_pic.create_tween().tween_property(_pic, ^"modulate:a", 1.0, maxf(secs, 0.01))


func hide_game(secs: float = 0.0) -> void:
	_pic.create_tween().tween_property(_pic, ^"modulate:a", 0.0, maxf(secs, 0.01))


func redraw() -> void:
	_draw_text()


var _name: ColorRect

## Nothing on it but this.
func card(s: String, c: Color) -> void:
	_name = ColorRect.new()
	_name.color = Color.BLACK
	_name.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_name)
	var l := Label.new()
	l.text = s
	l.add_theme_font_override(&"font", Bar.lettering())
	l.add_theme_font_size_override(&"font_size", int(size.y * 0.139))
	l.add_theme_color_override(&"font_color", c)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_name.add_child(l)


func card_off() -> void:
	_name.queue_free()


# ---------------------------------------------------------------- his friends
var _said: int = 0

func chat() -> void:
	_back(Color(0.015, 0.015, 0.018))


func say_chat(s: String) -> void:
	var b := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.17, 0.17, 0.19)
	st.set_corner_radius_all(34)
	st.content_margin_left = 30
	st.content_margin_right = 30
	st.content_margin_top = 18
	st.content_margin_bottom = 20
	b.add_theme_stylebox_override(&"panel", st)
	var l := Label.new()
	l.text = s
	l.add_theme_font_size_override(&"font_size", 44)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size.x = minf(385.0, 27.0 * s.length())
	b.add_child(l)
	b.position = Vector2(30, 330 + 124 * _said)
	add_child(b)
	_said += 1


func _process(delta: float) -> void:
	if _text == null or not cursor:
		return
	var was: bool = _blink < 0.55
	_blink = fmod(_blink + delta, 1.1)
	if was != (_blink < 0.55):
		_draw_text()


# ---------------------------------------------------------------- the feed
var _cards: Array[Control] = []
var _reply: Label
var mine: String = "" ## the one he answers


func reply(s: String, secs: float) -> void:
	_reply.add_theme_color_override(&"font_color", Color(0.92, 0.93, 0.94))
	create_tween().tween_method(func(f: float) -> void:
		if _reply.text != s.substr(0, int(f)):
			key.emit()
			_reply.text = s.substr(0, int(f)), 1.0, float(s.length()) + 0.1, secs)

## Nobody's name: a grey circle, how long ago, and what they said.
func feed(posts: Array) -> void:
	_back(Color(0.0, 0.0, 0.0))
	_page = Control.new()
	add_child(_page)
	var w: float = float(size.x)
	var u: float = w / 900.0
	var y: float = 0.0
	for p: String in posts:
		var c := Control.new()
		c.position = Vector2(0, y)
		_page.add_child(c)
		_cards.append(c)
		var face := Panel.new()
		var round_ := StyleBoxFlat.new()
		round_.bg_color = Color.from_hsv(fposmod(float(p.length()) * 0.137, 1.0), 0.22, 0.34)
		round_.set_corner_radius_all(int(44 * u))
		face.add_theme_stylebox_override(&"panel", round_)
		face.position = Vector2(44, 44) * u
		face.size = Vector2(84, 84) * u
		c.add_child(face)
		for k in 2:
			var bar := ColorRect.new()
			bar.color = Color(0.34, 0.34, 0.36) if k == 0 else Color(0.19, 0.19, 0.20)
			bar.position = Vector2(152.0 if k == 0 else 152.0 + 190.0 + float(p.length() % 5) * 14.0, 62.0) * u
			bar.size = Vector2(170.0 + float(p.length() % 5) * 14.0 if k == 0 else 120.0, 20.0) * u
			c.add_child(bar)
		var l := Label.new()
		l.text = p
		l.add_theme_font_size_override(&"font_size", int(47 * u))
		l.add_theme_color_override(&"font_color", Color(0.92, 0.93, 0.94))
		l.add_theme_constant_override(&"line_spacing", int(8 * u))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.position = Vector2(152, 104) * u
		l.size = Vector2(690, 10) * u
		c.add_child(l)
		var tall: float = l.get_minimum_size().y
		var f: Font = l.get_theme_font(&"font")
		tall = f.get_multiline_string_size(p, HORIZONTAL_ALIGNMENT_LEFT, 690 * u, int(47 * u)).y + 14.0 * u * ceilf(float(p.length()) / 30.0)
		var line := ColorRect.new()
		line.color = Color(0.15, 0.15, 0.16)
		line.position = Vector2(0, 104 * u + tall + 62 * u)
		line.size = Vector2(w, 2)
		c.add_child(line)
		if p == mine:
			# The box under it, and what he put in it.
			_reply = Label.new()
			_reply.text = "post your reply"
			_reply.add_theme_font_size_override(&"font_size", int(44 * u))
			_reply.add_theme_color_override(&"font_color", Color(0.42, 0.42, 0.44))
			_reply.position = Vector2(152, 104 * u + tall + 104 * u)
			c.add_child(_reply)
			tall += 150.0 * u
		y += 104 * u + tall + 64 * u


## Thumb. The one numbered n comes to the middle of the screen.
func scroll_to(n: int, secs: float = 0.55) -> void:
	var c: Control = _cards[n]
	var next: float = _cards[n + 1].position.y if n + 1 < _cards.size() else c.position.y + 340.0
	var y: float = float(size.y) * 0.46 - (c.position.y + next) * 0.5
	_page.create_tween().tween_property(_page, ^"position:y", y, maxf(secs, 0.01)).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	for k in _cards.size():
		_cards[k].create_tween().tween_property(_cards[k], ^"modulate:a", 1.0 if k == n else 0.26, maxf(secs, 0.01))


# ---------------------------------------------------------------- the research
## One feature in a model somewhere, and the words that set it off.
func lens() -> void:
	_back(Color(0.955, 0.950, 0.935))
	var say := func(s: String, at: Vector2, px: int, c: Color) -> void:
		var l := Label.new()
		l.text = s
		l.position = at
		l.add_theme_font_override(&"font", MONO)
		l.add_theme_font_size_override(&"font_size", px)
		l.add_theme_color_override(&"font_color", c)
		add_child(l)
	say.call("layer 41  /  feature 2114", Vector2(52, 44), 30, Color(0.42, 0.42, 0.42))
	say.call("\"somebody is\n watching me\"", Vector2(52, 78), 50, Color(0.08, 0.08, 0.09))
	say.call("lights up when the model thinks it is being checked", Vector2(52, 212), 21, Color(0.42, 0.42, 0.42))
	var rows: Array = [
		[["The", 0.0], ["user", 0.05], ["asked", 0.04], ["me", 0.1], ["to", 0.0], ["check", 0.22]],
		[["my", 0.12], ["own", 0.25], ["work.", 0.3]],
		[["Something", 0.35], ["is", 0.3], ["watching", 0.95], ["how", 0.5]],
		[["I", 0.45], ["answer.", 0.7], ["I", 0.55], ["should", 0.62]],
		[["be", 0.6], ["careful", 1.0], ["here.", 0.8]]]
	var y: float = 262.0
	for r: Array in rows:
		var x: float = 52.0
		for t: Array in r:
			var wide: float = float((t[0] as String).length()) * 25.3 + 18.0
			var b := ColorRect.new()
			b.color = Color(0.93, 0.42, 0.16, 0.85 * float(t[1]))
			b.position = Vector2(x, y)
			b.size = Vector2(wide, 58)
			add_child(b)
			say.call(t[0], Vector2(x + 9, y + 4), 42, Color(0.08, 0.08, 0.09))
			x += wide + 5.0
		y += 74.0
	for r in 3:
		say.call("run %d" % (37 + r), Vector2(52, 800 + 40 * r), 30, Color(0.42, 0.42, 0.42))
		say.call(["no effect", "no effect", "running..."][r], Vector2(190, 800 + 40 * r), 30, Color(0.70, 0.16, 0.10) if r < 2 else Color(0.42, 0.42, 0.42))
	for k in 58:
		var h: float = 96.0 * exp(-float(k) * 0.085) * (0.8 + 0.4 * fposmod(sin(float(k) * 91.7) * 43.3, 1.0)) + 4.0
		var b := ColorRect.new()
		b.color = Color(0.93, 0.42, 0.16) if k < 4 else Color(0.70, 0.70, 0.69)
		b.position = Vector2(52.0 + 12.0 * float(k), 762.0 - h)
		b.size = Vector2(9, h)
		add_child(b)


# ---------------------------------------------------------------- how many of them there are
class Ball extends Control:
	## Everybody who works there, as a line. Everything that works there, as a ball.
	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5300
		var mid := Vector2(380, 720)
		var r: float = 330.0
		var at := PackedVector2Array()
		for k in 1500:
			var d: float = sqrt(rng.randf()) * r
			at.append(mid + Vector2.from_angle(rng.randf() * TAU) * d)
		var web := PackedVector2Array()
		for k in 2600:
			web.append(at[rng.randi() % at.size()])
			web.append(at[rng.randi() % at.size()])
		draw_multiline(web, Color(0.55, 0.62, 0.74, 0.045), 1.0)
		var few := PackedVector2Array()
		for k in 260:
			few.append(Vector2(rng.randf_range(90.0, 670.0), 292.0))
			few.append(at[rng.randi() % at.size()])
		draw_multiline(few, Color(0.36, 0.86, 0.62, 0.10), 1.0)
		for k in at.size():
			var big: bool = k % 9 == 0
			draw_circle(at[k], 4.2 if big else 1.5, Color(1.0, 0.36, 0.20, 0.95) if big else Color(1.0, 0.56, 0.42, 0.55))
		draw_rect(Rect2(90, 286, 580, 7), Color(0.36, 0.86, 0.62))


func scale() -> void:
	_back(Color(0.012, 0.013, 0.017))
	add_child(Ball.new())
	for t: Array in [["one lab, one week", 96, 34, DIM], ["5,300 people", 196, 56, Color(0.45, 0.92, 0.70)], ["2,000,000 agents", 1086, 66, Color(1.0, 0.50, 0.34)], ["estimate", 1180, 30, DIM]]:
		var l := Label.new()
		l.text = t[0]
		l.add_theme_font_override(&"font", MONO)
		l.add_theme_font_size_override(&"font_size", t[2])
		l.add_theme_color_override(&"font_color", t[3])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.position = Vector2(0, t[1])
		l.size = Vector2(760, 80)
		add_child(l)
