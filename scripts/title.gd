extends "res://scripts/spring_page.gd"
## The first page: a path of lights down through the cave. The prologue, the eight
## stages and the big cave; each stage wears its light orbs as a ring. When the last
## stage is won the eight lights rise into the Leyline Heart, and the cave gets a sky.

const TINTS: Array[Color] = [Color("a8f5e5"), Color("63d8ff"), Color("ffcf7a"), Color("b7d4ff"),
	Color("e59bff"), Color("7af0c0"), Color("8f8dff"), Color("fff0b8")]
const PROLOGUE := 0
const CAVE := 9
const ENDING_LENGTH := 24.0
const MELT := 0.9  # the ending dissolves into the lit cave, then the path comes out of it

var at := 1
var _game: Node
var _slime := Vector2.ZERO
var _hop := 1.0
var _refuse := 0.0
var _leaving := -1.0
var _ending := -1.0
var _melting := -1.0
var _path_since := 0.0
var _rung := 0
var _swimmers := 0   # how many have crossed the page
var _next_swim := 3.0
var _next_giant := 7.0
var _all_home := false


func _ready() -> void:
	super._ready()
	get_tree().paused = false
	heading = "幽 光 洞 窟"
	_game = get_node("/root/Game")
	at = _game.title_place
	if at < 0:
		at = _game.first_uncleared() + 1
		if at == 1 and not FileAccess.file_exists("user://village_crossed.cfg"):
			at = PROLOGUE
	_all_home = range(StageDefs.count()).all(func(i: int) -> bool: return _game.is_cleared(i))
	if _game.ending:
		_game.ending = false
		_ending = 0.0
		_next_swim = 4.0
		_next_giant = 0.0


func _place(i: int) -> Vector2:
	var u := i / float(CAVE)
	return Vector2(lerpf(0.09, 0.91, u) * size.x, size.y * 0.47 + sin(i * 1.25 + 0.4) * 44.0 + u * 22.0)


## The page looks out on the part of the cave the slime stands before.
func _view_from(i: int) -> String:
	if i == PROLOGUE:
		return "ruins"
	return "crossroads" if i == CAVE else StageDefs.get_stage(i - 1).zones[-1][0]


func _open(i: int) -> bool:
	return i == PROLOGUE or i == CAVE or (_game.is_unlocked(i - 1) and StageDefs.has_map(i - 1))


## Once all eight lights are home the old swimmers are at home on this page too.
func _let_swim(delta: float) -> void:
	if _ending >= 0.0 and _ending < 6.0 or _ending < 0.0 and not _all_home:
		return
	_next_giant -= delta
	if _next_giant <= 0.0:
		_next_giant = 58.0
		_back.giant(-1.0 if _ending < 0.0 and _swimmers % 2 == 1 else 1.0, 26.0, 0.36)
	_next_swim -= delta
	if _next_swim > 0.0:
		return
	var i := _swimmers
	_swimmers += 1
	_next_swim = 5.2 if _ending >= 0.0 else 13.0
	var way := 1.0 if i % 2 == 0 else -1.0
	var wide := size.x * (0.40 - 0.09 * (i % 3))
	var high := 0.38 + 0.13 * ((i * 2) % 3)
	if _ending >= 0.0:  # the giant has the sky to itself: they come in low, over the water
		wide *= 0.72
		high = 0.62 + 0.07 * (i % 2)
	_back.swim((i / 2) % 2 if i > 0 else 0, Vector2(size.x * (0.5 - way * (0.34 - 0.08 * (i % 3))), size.y * high),
		way, 13.0, wide, TINTS[(i * 3 + 1) % 8], size.y * 0.81)


func _process(delta: float) -> void:
	super._process(delta)
	_refuse = maxf(_refuse - delta * 2.5, 0.0)
	_hop = minf(_hop + delta * 3.4, 1.0)
	_back.zone = _view_from(at)
	_let_swim(delta)
	var home := _place(at) + Vector2(0.0, -62.0)
	_slime = home if elapsed < 0.1 else _slime.lerp(home, 1.0 - exp(-9.0 * delta))
	if _melting >= 0.0:
		_melting += delta
		if _melting >= MELT and _ending >= 0.0:
			_ending = -1.0
			_path_since = elapsed
		if _melting >= MELT * 2.0:
			_melting = -1.0
		self_modulate.a = absf(cos(clampf(_melting / MELT, 0.0, 2.0) * PI * 0.5)) if _melting >= 0.0 else 1.0
	if _ending >= 0.0:
		_ending += delta
		while _rung < 8 and _ending > 1.0 + _rung * 0.35:
			get_node("/root/SFX").play_orb_chime(_rung)
			_rung += 1
		if _ending > ENDING_LENGTH - MELT and _melting < 0.0:
			_melting = 0.0
		return
	if _leaving >= 0.0:
		_leaving += delta
		return
	if Input.is_action_just_pressed("move_left"):
		_step(-1)
	elif Input.is_action_just_pressed("move_right"):
		_step(1)
	elif Input.is_action_just_pressed("jump") and elapsed > 0.3:
		_choose()


func _step(by: int) -> void:
	var to := clampi(at + by, PROLOGUE, CAVE)
	if to != at:
		at = to
		_hop = 0.0
		get_node("/root/SFX").play("drip", -6.0, 1.0 + at * 0.05)


func _choose() -> void:
	if _open(at):
		_leaving = 0.0
		get_node("/root/SFX").play("goal", -9.0, 0.75)
		# The page itself is stirred into a whirl and takes the slime with it.
		var way := Passage.open(self, _view_from(at), _slime / size)
		var tw := create_tween()
		way.ride(tw, 0.5, 0.65, 0.34)
		way.close(tw, 0.3)
		tw.tween_callback(_go)
	else:
		_refuse = 1.0
		get_node("/root/SFX").play("bump", -7.0, 0.7)


func _go() -> void:
	match at:
		PROLOGUE: _game.goto_prologue()
		CAVE: _game.goto_explore()
		_: _game.start_stage(at - 1)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: Key = event.physical_keycode
	if _ending >= 0.0:
		if key in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE] and _ending > 1.0 and _melting < 0.0:
			_melting = 0.0
		return
	if _leaving >= 0.0:
		return
	match key:
		KEY_ENTER, KEY_KP_ENTER:
			_choose()
		KEY_M:
			get_node("/root/SFX").toggle_mute()
		KEY_Q:
			get_tree().quit()


func _draw() -> void:
	_motes()
	var won: bool = _game.is_cleared(StageDefs.count() - 1)
	var warm := 0.0
	if _ending >= 0.0:
		warm = maxf(smoothstep(4.6, 8.0, _ending), smoothstep(0.0, MELT, _melting) if won else 0.0)
	elif won:
		warm = 1.0
	_cave(size * 0.5, size.y * 0.5 + 200.0, warm)
	_water(size.y * 0.5 + 222.0, 0.5 + 0.6 * warm)
	if _ending >= 0.0:
		_draw_ending(size * 0.5)
	else:
		_draw_path()
	var dark := 1.0 - smoothstep(0.0, 0.6, elapsed)
	if dark > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.03, 0.05, dark))


func _draw_path() -> void:
	PageBack.crest(self, Vector2(size.x * 0.5, size.y * 0.20), heading.replace(" ", ""), 62, GOLD, elapsed - _path_since)
	for i in CAVE:
		var a := _place(i)
		var b := _place(i + 1)
		var lit := _open(i) and _open(i + 1)
		for k in range(4, 13):
			var p := a.lerp(b, k / 16.0) + Vector2(0.0, sin(k / 16.0 * PI) * 9.0)
			var run := 0.35 + 0.65 * pow(maxf(0.0, sin(_t * 1.6 - k * 0.4 - i * 1.2)), 4.0)
			draw_circle(p, 1.9, Color(MINT, run if lit else 0.13), true, -1.0, true)
	for i in CAVE + 1:
		_draw_place(i)
	var shake := Vector2(sin(_refuse * 26.0) * 7.0 * _refuse, 0.0)
	_drop(_slime + shake + Vector2(0.0, -26.0 * sin(_hop * PI) + sin(_t * 2.0) * 2.0), 21.0,
		0.0 if fmod(_t, 4.1) < 0.12 else 1.0, 0.1)
	_draw_caption()


func _draw_place(i: int) -> void:
	var p := _place(i)
	var here := i == at
	var big := 1.18 if here else 1.0
	if i == PROLOGUE or i == CAVE:
		if here:
			PageBack.glow(self, p, 11.0, MINT, 0.35)
		Glyphs.draw(self, "wave" if i == PROLOGUE else "map", p, 17.0 * big, Color(MINT, 1.0 if here else 0.7), _t)
		return
	var tint := TINTS[i - 1]
	if not _open(i):
		Glyphs.draw(self, "lock", p, 11.0 * big, Color(tint, 0.5 if here else 0.28), _t)
		return
	# Every stage is a flower: a petal for each echo in it, golden once it was found.
	var rec: Dictionary = _game.record(i - 1)
	var total := int(rec.get("orbs_total", 8))
	var cleared: bool = _game.is_cleared(i - 1)
	var beat := 0.5 + 0.5 * sin(_t * 2.6)
	var wide := (1.0 if cleared else 0.80 + 0.04 * beat) * big
	for k in total:
		var dir := Vector2.from_angle(-PI * 0.5 + TAU * k / total)
		var found := k < int(rec.get("orbs", 0))
		var half := 27.0 * wide * minf(0.30, 2.0 / total)
		if found:
			OrbPips.petal(self, p + dir * 6.0 * wide, dir, 25.0 * wide, half, Color(GOLD, 0.50), Color(GOLD, 0.95), 1.3)
		else:
			OrbPips.petal(self, p + dir * 6.0 * wide, dir, 25.0 * wide, half, Color(tint, 0.10 if cleared else 0.05), Color(tint, 0.62 if cleared else 0.40), 1.2)
	if cleared:
		_glow(p, 7.5 * big, tint)
	else:
		draw_circle(p, 4.0 + beat, Color(tint, 0.8), true, -1.0, true)


## The one place with words: where the slime stands.
func _draw_caption() -> void:
	var font := ThemeDB.fallback_font
	var text := "潮 痕"
	var tint := MINT
	var under := ""
	if at == CAVE:
		text = "大 洞 窟"
	elif at != PROLOGUE:
		var stage := StageDefs.get_stage(at - 1)
		text = stage.title
		tint = TINTS[at - 1]
		var rec: Dictionary = _game.record(at - 1)
		if rec.has("time"):
			under = _game.format_time(float(rec.time))
	var open := _open(at)
	var y := size.y * 0.72
	PageBack.words(self, y, size.x, text, 28, Color(tint, 1.0 if open else 0.5))
	if under != "":
		PageBack.words(self, y + 30.0, size.x, under, 18, Color(GOLD, 0.85))
	KeyPrompts.draw_keys(self, Vector2(size.x * 0.5, size.y - 52.0), ["left", "right", ">", "Enter"], 1.0 if open else 0.45, 2.0)
	KeyPrompts.draw_keys(self, Vector2(48.0, size.y - 52.0), ["Q"], 0.6, 2.0)
	draw_string(font, Vector2(76.0, size.y - 46.0), "離開", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(MINT, 0.6))


## The eight lights rise and each becomes a petal of one great flower; it opens and beats, and every orb brought home becomes a
## star. Those still down there stay hollow.
func _draw_ending(c: Vector2) -> void:
	var t := _ending
	var heart := c + Vector2(0.0, -20.0)
	var full := smoothstep(4.0, 5.0, t)
	for k in 3:
		_ripple(c + Vector2(0.0, 222.0), t - 4.6 - k * 0.5, GOLD)
	PageBack.glow(self, heart, 70.0 * full + 1.0, GOLD, 0.30 * full)
	var beat := 1.0 + 0.035 * sin(_t * 2.2) * full
	var turn := _t * 0.05
	# Behind them, once all eight are there, a wide crown of gold unfolds.
	var crown := 1.0 - pow(1.0 - clampf((t - 4.2) / 1.8, 0.0, 1.0), 3.0)
	if crown > 0.0:
		for ring in 2:
			for i in 16:
				var dir := Vector2.from_angle(TAU * (i + 0.5 * ring) / 16.0 - turn * (1.0 + ring))
				OrbPips.petal(self, heart + dir * 16.0, dir, (118.0 - 26.0 * ring) * crown * beat, 15.0 * crown,
					Color(GOLD, (0.07 + 0.05 * ring) * crown), Color(GOLD, (0.30 + 0.16 * ring) * crown), 1.4)
	for i in 8:
		var k := smoothstep(1.0 + i * 0.35, 2.6 + i * 0.35, t)
		var from := _place(i + 1)
		var dir := Vector2.from_angle(-PI * 0.5 + i * TAU / 8.0 + turn)
		var tip := heart + dir * 56.0
		var here := smoothstep(2.4 + i * 0.35, 3.3 + i * 0.35, t)  # it has arrived: the light spreads into a petal
		if here > 0.0:
			var long := 64.0 * (0.25 + 0.75 * here) * beat
			OrbPips.petal(self, heart + dir * 7.0, dir, long, 17.0 * here * beat, Color(TINTS[i], 0.42 * here), Color(TINTS[i].lerp(Color.WHITE, 0.45), 0.95 * here), 1.8)
			OrbPips.petal(self, heart + dir * 9.0, dir, long * 0.62, 7.0 * here, Color(1.0, 0.96, 0.86, 0.26 * here), Color.TRANSPARENT)
		if here < 1.0:
			_glow(from.lerp(tip, k) + Vector2(0.0, -70.0 * sin(k * PI)), 7.0, TINTS[i], 1.0 - here)
	PageBack.glow(self, heart, 13.0 * full + 0.1, Color(1.0, 0.93, 0.76), 0.95 * full)
	if full > 0.0:
		for i in 10:
			var a := i * TAU / 10.0 - turn * 4.0
			draw_circle(heart + Vector2.from_angle(a) * (15.0 + 2.0 * sin(_t * 2.0 + i)), 1.7, Color(1.0, 0.95, 0.80, 0.9 * full), true, -1.0, true)
	var n := 0
	for i in 8:
		var rec: Dictionary = _game.record(i)
		var total := int(rec.get("orbs_total", 8))
		for j in total:
			var on := smoothstep(0.0, 0.6, t - 5.2 - n * 0.05)
			var u := (n + 0.5) / 64.0 * 2.0 - 1.0
			var p := Vector2(c.x + u * size.x * 0.44, size.y * 0.24 - 46.0 * cos(u * 2.4) + 34.0 * sin(n * 2.4))
			if j < int(rec.get("orbs", 0)):
				_glow(p, 3.0, TINTS[i], on * (0.75 + 0.25 * sin(_t * 2.0 + n)))
			else:
				draw_arc(p, 3.0, 0.0, TAU, 16, Color(TINTS[i], 0.35 * on), 1.1, true)
			n += 1
	_drop(c + Vector2(0.0, 186.0), 30.0, 0.12 if t > 9.0 and fmod(_t, 5.0) < 2.4 else 1.0, 1.0)
	KeyPrompts.draw_keys(self, Vector2(c.x, size.y - 40.0), ["Enter"], smoothstep(8.5, 9.5, t), 2.0)
