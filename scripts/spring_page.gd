extends Control
## The story's pages, told as small moving pictures with only a title: the promise at
## the spring, the three endings, and the growth page (I) with what the slime has learned.
const INK := Color("081723")
const MINT := Color("a8f5e5")
const GOLD := Color("ffdb91")
## Where each firefly went: west, east, north.
const AWAY := [Vector2(-1.0, -0.12), Vector2(1.0, -0.2), Vector2(0.28, -1.0)]

var heading: String
var story := ""
## Every firefly's colour, and whether it is back.
var fireflies: Array[Color] = []
var found: Array[bool] = []
var lights: Array[Color] = []   # the colours of those found
var orbs := 0
var orbs_total := 36
var growth := false
var learned: Array[bool] = []
var names: Array[String] = []
var cards: Array = []           # per ability: tokens shown when learned
var needs: Array = []           # per ability: tokens showing what is missing
var hearts := 0
var reach := 0.0
var elapsed := 0.0
var _t := 0.0
var _back: PageBack


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_back = PageBack.put_behind(self, {"promise": "ruins", "glimmer": "grotto", "stars": "star_dome"}.get(story, "crossroads"),
		0.30 if growth else 0.62)


func _process(delta: float) -> void:
	elapsed += delta
	_t += delta
	queue_redraw()


func _glow(p: Vector2, r: float, col: Color, a := 1.0) -> void:
	PageBack.glow(self, p, r, col, a)


func _ripple(p: Vector2, age: float, col: Color) -> void:
	if age < 0.0 or age > 2.4:
		return
	var k := age / 2.4
	draw_set_transform(p, 0.0, Vector2(1.0, 0.24))
	draw_arc(Vector2.ZERO, 14.0 + 190.0 * ease(k, 0.5), 0.0, TAU, 64, Color(col, 0.7 * (1.0 - k)), 2.0, true)
	draw_set_transform(Vector2.ZERO)


func _drop(p: Vector2, r: float, awake := 1.0, up := 0.3) -> void:
	PageBack.slime(self, p, r, awake, up)


## The painted cave behind the page: `warm` is the gold dawn after an ending.
func _cave(_c: Vector2, _pool_y: float, warm := 0.0) -> void:
	_back.put("warm", warm)


func _water(y: float, bright := 1.0) -> void:
	_back.put("pool", y / size.y)
	_back.put("water", bright)


## Spores that drift up through the light.
func _motes() -> void:
	for i in 46:
		var p := Vector2(fmod(i * 541.1 + 26.0 * sin(_t * 0.3 + i), size.x), size.y - fmod(i * i * 13.4 + _t * (5.0 + i % 7), size.y))
		PageBack.glow(self, p, 0.9 + 0.5 * (i % 3), MINT, 0.30 + 0.25 * sin(_t * 0.8 + i * 1.7))


func _draw() -> void:
	_motes()
	if growth:
		_growth()
		return
	_cave(size * 0.5, size.y * 0.5 + 118.0, {"stars": 1.0, "home": 0.6}.get(story, 0.0))
	var a := smoothstep(0.2, 1.4, elapsed)
	PageBack.words(self, size.y * 0.17, size.x, heading, 32, Color(GOLD, a))
	var c := size * 0.5
	match story:
		"promise": _promise(c)
		"glimmer": _glimmer(c)
		"home": _home(c)
		"stars": _stars(c)
	KeyPrompts.draw_keys(self, Vector2(c.x, size.y - 52.0), ["Enter"], 0.35 + 0.65 * smoothstep(7.0, 8.0, elapsed), 2.0)


## Three lights over the water; the rock breaks and they fly off; one last drop falls,
## looks up, and far away three lights still wink.
func _promise(c: Vector2) -> void:
	var pool := c + Vector2(0, 118)
	var gone := smoothstep(2.6, 4.6, elapsed)
	_water(pool.y, 1.0 - 0.72 * gone)
	var split := smoothstep(2.2, 2.9, elapsed)
	if split > 0.0:
		# The bed of the pool opens: seams of light that run outward, seen through the water.
		PageBack.glow(self, pool + Vector2(0, 74), 46.0, Color("ff9b6b"), 0.30 * split * (1.0 - 0.5 * smoothstep(4.0, 7.0, elapsed)))
		for branch in 7:
			var way := Vector2.from_angle(branch * TAU / 7.0 + 0.3)
			var pts := PackedVector2Array([pool + Vector2(0, 74)])
			for k in 6:
				var kink := way.orthogonal() * sin(k * 2.3 + branch * 1.9) * 15.0
				pts.append(pts[-1] + (way * (34.0 - k * 3.0) + kink) * Vector2(1.0, 0.30) * split)
			for k in pts.size() - 1:
				draw_line(pts[k], pts[k + 1], Color("ff9b6b", 0.12 * split), 9.0 - k * 1.2, true)
				draw_line(pts[k], pts[k + 1], Color("ffc48f", (0.7 - k * 0.1) * split), 2.2 - k * 0.3, true)
	for i in fireflies.size():
		var orbit := c + Vector2(cos(_t * 1.1 + i * TAU / 3.0) * 78.0, -52.0 + sin(_t * 1.1 + i * TAU / 3.0) * 30.0)
		var far := c + Vector2(AWAY[i].x * 430.0, -20.0 + AWAY[i].y * 150.0)
		var k := smoothstep(2.5 + i * 0.25, 4.5 + i * 0.25, elapsed)
		var arc := Vector2(0.0, -110.0 * sin(k * PI))
		var wink := 1.0 if k < 0.95 else 0.2 + 0.8 * pow(maxf(0.0, sin(_t * 1.8 - i * 1.3)), 3.0)
		_glow(orbit.lerp(far, k) + arc, lerpf(12.0, 7.0, k), fireflies[i], wink)
	var fall := clampf((elapsed - 5.2) / 0.8, 0.0, 1.0)
	if elapsed > 5.0:
		var y := lerpf(c.y - 170.0, pool.y - 30.0, fall * fall)
		var wake := smoothstep(6.6, 7.0, elapsed) * (0.0 if fmod(_t, 4.1) < 0.12 else 1.0)
		_drop(Vector2(c.x, y), lerpf(12.0, 38.0, smoothstep(0.7, 1.0, fall)), wake, smoothstep(7.2, 7.8, elapsed))
		_ripple(Vector2(c.x, pool.y), elapsed - 6.0, MINT)
		_ripple(Vector2(c.x, pool.y), elapsed - 6.5, MINT)
	var deep := smoothstep(7.6, 9.0, elapsed)
	if deep > 0.0:  # and below, the heart that waits for all of them
		Glyphs.draw(self, "heart", Vector2(c.x, pool.y + 108.0), 15.0 + sin(_t * 2.0), Color(GOLD, deep * 0.8), _t)


## The slime lends the heart its beat: three knocks go out, and those still lost answer.
func _glimmer(c: Vector2) -> void:
	_water(c.y + 118.0)
	Glyphs.draw(self, "heart", c + Vector2(0, -28), 44.0 * (1.0 + 0.06 * sin(_t * 3.4)), Color(GOLD, 0.9), _t)
	_drop(c + Vector2(0, 86), 36.0, 1.0, 1.0)
	for k in 3:
		_ripple(c + Vector2(0, 118), fmod(elapsed, 5.0) - 0.6 - k * 0.45, MINT)
	for i in fireflies.size():
		if found[i]:
			_glow(c + Vector2((i - 1) * 74.0, 20.0 + sin(_t * 2.0 + i) * 7.0), 10.0, fireflies[i])
		else:
			var answer := pow(maxf(0.0, sin((fmod(elapsed, 5.0) - 2.2 - i * 0.4) * 2.2)), 2.0) if fmod(elapsed, 5.0) > 2.2 + i * 0.4 else 0.0
			_glow(c + Vector2(AWAY[i].x * 430.0, -20.0 + AWAY[i].y * 150.0), 5.0, fireflies[i], 0.18 + 0.82 * answer)


## All three settle beside the slime, water wells up, and the orbs still missing show as
## empty rings.
func _home(c: Vector2) -> void:
	var rise := smoothstep(2.4, 5.0, elapsed)
	_water(c.y + 118.0 - 14.0 * rise, 0.35 + rise)
	_drop(c + Vector2(0, 78), 38.0, 0.12 if elapsed > 3.4 and fmod(_t, 5.0) < 1.6 else 1.0, 0.6)
	for i in fireflies.size():
		var k := ease(clampf((elapsed - 0.4 - i * 0.45) / 1.6, 0.0, 1.0), 0.4)
		var from := c + Vector2(AWAY[i].x * 430.0, -20.0 + AWAY[i].y * 150.0)
		_glow(from.lerp(c + Vector2((i - 1) * 84.0, 4.0 + absf(i - 1) * 22.0 + sin(_t * 2.0 + i) * 4.0), k), 12.0, fireflies[i])
	for k in 3:
		_ripple(c + Vector2(0, 104), elapsed - 2.4 - k * 0.45, GOLD)
	_tally(c, smoothstep(4.6, 6.0, elapsed))


## The fireflies dive in and every lamp of the cave lights up in turn.
func _stars(c: Vector2) -> void:
	_water(c.y + 118.0, 1.3)
	for i in orbs_total:
		var u := (i + 0.5) / orbs_total * 2.0 - 1.0
		var on := smoothstep(0.0, 0.5, elapsed - 2.2 - i * 0.09)
		var p := c + Vector2(u * 500.0, -96.0 - 74.0 * cos(u * 2.6) + 34.0 * sin(i * 2.4))
		if i > 0 and on > 0.0:
			var v := (i - 0.5) / orbs_total * 2.0 - 1.0
			draw_line(c + Vector2(v * 500.0, -96.0 - 74.0 * cos(v * 2.6) + 34.0 * sin((i - 1) * 2.4)), p, Color(MINT, 0.16 * on), 1.2, true)
		_glow(p, 3.4, GOLD, on * (0.75 + 0.25 * sin(_t * 2.0 + i)))
	for i in fireflies.size():
		var k := clampf((elapsed - 0.5 - i * 0.5) / 1.1, 0.0, 1.0)
		var p := c + Vector2((i - 1) * 150.0, 14.0 - 110.0 * sin(k * PI) + 100.0 * k * k)
		if k < 1.0:
			_glow(p, 8.0, fireflies[i])
		else:
			_glow(c + Vector2((i - 1) * 104.0, (92.0 if i != 1 else -14.0) + sin(_t * 2.0 + i) * 5.0), 11.0, fireflies[i])
		_ripple(c + Vector2((i - 1) * 150.0, 118), elapsed - 1.6 - i * 0.5, fireflies[i])
	_drop(c + Vector2(0, 76), 38.0, 0.12 if fmod(_t, 5.0) < 2.0 else 1.0, 0.8)


func _tally(c: Vector2, a: float) -> void:
	for i in orbs_total:
		var p := Vector2(c.x + (i - (orbs_total - 1) * 0.5) * 19.0, c.y + 216.0)
		if i < orbs:
			_glow(p, 3.6, GOLD, a)
		else:
			draw_arc(p, 4.0, 0.0, TAU, 20, Color(GOLD, 0.45 * a), 1.3, true)


func _growth() -> void:
	_back.put("light", 0.30)
	var c := size * 0.5
	for i in fireflies.size():
		var p := Vector2(c.x + (i - 1) * 78.0, c.y - 196.0 + absf(i - 1) * 24.0 + sin(_t * 2.0 + i) * 4.0)
		if found[i]:
			_glow(p, 5.0, fireflies[i], 0.5)
		Glyphs.draw(self, "firefly", p, 15.0, Color(fireflies[i], 1.0 if found[i] else 0.32), _t)
	_drop(Vector2(c.x, c.y - 132.0 + sin(_t * 2.0) * 3.0), 25.0, 1.0, 0.8)
	var w := 232.0
	for i in cards.size():
		var box := Rect2(c.x + (i - cards.size() * 0.5) * (w + 16.0) + 8.0, c.y - 62.0, w, 176.0)
		var tint := MINT if learned[i] else Color("8ea6b6")
		var mid := box.position + Vector2(w * 0.5, 46.0)
		PageBack.ink(self, mid + Vector2(0.0, 42.0), Vector2(150.0, 142.0), 0.55)
		if learned[i]:
			_glow(mid, 11.0, tint, 0.30)
		PageBack.flower(self, mid, 66.0, 9, tint, 1.0 if learned[i] else 0.0, _t + i)
		var ids: Array = Glyphs.ABILITY.values()
		Glyphs.draw(self, ids[i], mid, 21.0, tint, _t)
		draw_string(ThemeDB.fallback_font, box.position + Vector2(0, 137), names[i], HORIZONTAL_ALIGNMENT_CENTER, w, 20, tint)
		KeyPrompts.draw_keys(self, box.position + Vector2(w * 0.5, 170.0), cards[i] if learned[i] else needs[i], 1.0 if learned[i] else 0.8, _t)
	var y := c.y + 186.0
	for i in hearts:
		Glyphs.draw(self, "life", Vector2(c.x - 280.0 + i * 25.0, y), 10.0, Color("73ffe0"), _t)
	KeyPrompts.draw_keys(self, Vector2(c.x + 220.0, y), ["@grip", "=%.1f m" % reach], 1.0, _t)
	if orbs < orbs_total:  # lights still to find before the next heart
		for i in 12:
			var p := Vector2(c.x - 280.0 + i * 16.0, y + 30.0)
			if i < orbs % 12:
				_glow(p, 3.2, GOLD)
			else:
				draw_arc(p, 3.6, 0.0, TAU, 18, Color(GOLD, 0.4), 1.2, true)
	KeyPrompts.draw_keys(self, Vector2(c.x, size.y - 52.0), ["I"], 1.0, 2.0)
