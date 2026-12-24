class_name StageResult
extends Control
## The end of a stage, almost without words: the slime rests by still water in the zone it
## just woke. The lotuses of the stage open over it one by one, each with its
## reflection (missing ones stay closed), then the time, then the two keys that go on.

const GOLD := Color("ffd98a")
const LIGHT := Color("9ff6ff")
const POOL := 0.70

var got := 0
var total := 0
var time_text := ""
var best := false
var zone := "crossroads"
var ready_for_input := false
var _t := -0.7
var _rung := 0
var _back: PageBack
var _swum := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back = PageBack.put_behind(self, zone, 0.0)
	_back.put("pool", POOL)


func _process(delta: float) -> void:
	_t += delta
	while _rung < got and _t > _rung * 0.16:
		get_node("/root/SFX").play_orb_chime(_rung)
		_rung += 1
	ready_for_input = _t > 0.3
	# With nothing left behind, one of the old swimmers comes to look.
	if not _swum and total > 0 and got == total and _t > total * 0.16 + 0.3:
		_swum = true
		_back.swim(got % 2 if zone in ["fungal", "abyss"] else 0, Vector2(size.x * 0.16, size.y * 0.42), 1.0, 13.0, size.x * 0.42, LIGHT.lerp(GOLD, 0.35), size.y * POOL)
	# Every orb found brings a little more light back to the picture.
	var lit := clampf(_t / maxf(0.16 * total, 0.5), 0.0, 1.0) * float(got) / maxf(total, 1.0)
	_back.put("light", 0.46 + 0.26 * lit)
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var shore := size.y * POOL
	var here := smoothstep(-0.5, 0.4, _t)
	var cheer := smoothstep(0.0, 0.4, _t - got * 0.16) if got > 0 else 0.0
	var hop := absf(sin(maxf(0.0, _t - got * 0.16) * 6.0)) * exp(-maxf(0.0, _t - got * 0.16) * 2.2) * 22.0 * cheer
	draw_set_transform(Vector2.ZERO)
	modulate.a = here
	PageBack.glow(self, Vector2(c.x, shore + 34.0), 26.0, Color(0.36, 0.95, 0.66), 0.20)
	PageBack.slime(self, Vector2(c.x, shore - 26.0 - hop), 34.0, 1.0, 0.8)

	var step := minf(66.0, size.x * 0.7 / maxf(total, 1.0))
	for i in total:
		var k := clampf((_t - i * 0.16) / 0.45, 0.0, 1.0)
		if k <= 0.0:
			continue
		var u := (i - (total - 1) * 0.5) / maxf((total - 1) * 0.5, 1.0)
		var p := Vector2(c.x + u * (total - 1) * 0.5 * step, size.y * 0.30 + 34.0 * u * u + sin(_t * 1.5 + i * 0.7) * 4.0)
		var mirror := Vector2(p.x + sin(_t * 2.0 + i) * 3.0, 2.0 * shore - p.y * 0.55 - shore * 0.38)
		if i < got:
			var e := 1.0 - pow(1.0 - k, 3.0)
			var pop := 1.0 + 1.6 * (1.0 - e)
			var wide := lerpf(0.35, 1.12, e) + 0.05 * sin(_t * 1.3 + i)
			PageBack.glow(self, p + Vector2(0, -3), 8.0 * pop, LIGHT, 0.40 * e)
			OrbPips.lotus(self, p, wide, 17.0 + 5.0 * (pop - 1.0), Color(LIGHT, e), true)
			PageBack.glow(self, mirror, 9.0, LIGHT, 0.16 * e)
			draw_set_transform(mirror, 0.0, Vector2(1.0, -0.6))
			OrbPips.lotus(self, Vector2.ZERO, wide, 16.0, Color(LIGHT, 0.20 * e), true)
			draw_set_transform(Vector2.ZERO)
			if k < 1.0:
				draw_arc(p, 10.0 + 46.0 * e, 0.0, TAU, 48, Color(LIGHT, 0.5 * (1.0 - k)), 1.6, true)
		else:
			OrbPips.lotus(self, p, 0.38, 14.0, Color(LIGHT, 0.42 * k), false)
	var after := _t - total * 0.16
	var a := smoothstep(0.1, 0.7, after)
	if a > 0.0:
		var ink := GOLD if best else LIGHT
		PageBack.words(self, size.y * 0.30 + 118.0, size.x, time_text, 34, Color(ink, a))
		var y := size.y * 0.30 + 142.0
		for side: float in [-1.0, 1.0]:
			draw_line(Vector2(c.x + side * 14.0, y), Vector2(c.x + side * 130.0 * a, y), Color(ink, 0.40 * a), 1.2, true)
		draw_colored_polygon(PackedVector2Array([Vector2(c.x, y - 5), Vector2(c.x + 5, y), Vector2(c.x, y + 5), Vector2(c.x - 5, y)]), Color(ink, a))
	var b := smoothstep(0.8, 1.4, after)
	if b > 0.0:
		var low := size.y - 84.0
		KeyPrompts.draw_keys(self, Vector2(c.x - 90.0, low), ["Enter"], b, 2.0)
		KeyPrompts.draw_keys(self, Vector2(c.x + 76.0, low), ["R"], b, 2.0)
		# What each does, as signs: onward, and again.
		var ink := Color(LIGHT, 0.8 * b)
		var go := Vector2(c.x - 90.0, low + 36.0)
		draw_polyline(PackedVector2Array([go + Vector2(-4, -7), go + Vector2(4, 0), go + Vector2(-4, 7)]), ink, 2.4, true)
		var again := Vector2(c.x + 76.0, low + 36.0)
		draw_arc(again, 7.5, -0.4, 4.6, 24, ink, 2.2, true)
		draw_colored_polygon(PackedVector2Array([again + Vector2(3, -8), again + Vector2(12, -7), again + Vector2(7, 1)]), ink)
