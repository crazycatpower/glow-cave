class_name QuestHud
extends Control
## Top-right of the big cave: light orbs found, a compass whose needle points along the
## way to the current goal, and the talent key while there are points to spend.

var orbs := 0:
	set(v):
		if v > orbs:
			_pop = 1.0
		orbs = v
var orbs_total := 0
var points := 0
var goal := ""          # glyph name, "" for none
var goal_color := Color.WHITE
var heading := Vector2.ZERO
var _needle := 0.0
var _pop := 0.0
var _nudge := 0.0
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Something new is on the map: the Tab key glows for a while.
func nudge_map() -> void:
	_nudge = 6.0


func _process(delta: float) -> void:
	_t += delta
	_pop = maxf(0.0, _pop - delta * 1.8)
	_nudge = maxf(0.0, _nudge - delta)
	if heading != Vector2.ZERO:
		_needle = lerp_angle(_needle, heading.angle(), 1.0 - exp(-6.0 * delta))
	queue_redraw()


func _draw() -> void:
	var c := Vector2(size.x - 58.0, 62.0)
	draw_circle(c, 32.0, Color(0.015, 0.05, 0.08, 0.6), true, -1.0, true)
	draw_arc(c, 32.0, 0.0, TAU, 64, Color(0.38, 0.80, 0.92, 0.4), 1.4, true)
	if goal != "":
		Glyphs.draw(self, goal, c, 15.0, goal_color, _t)
		if heading != Vector2.ZERO:
			var d := Vector2.from_angle(_needle)
			var n := d.orthogonal()
			var tip := c + d * (43.0 + sin(_t * 3.0) * 1.8)
			draw_colored_polygon(PackedVector2Array([tip, tip - d * 11.0 + n * 7.0, tip - d * 8.0, tip - d * 11.0 - n * 7.0]), goal_color)
	Glyphs.draw(self, "orb", c + Vector2(-66.0, -10.0), 11.0 * (1.0 + _pop * 0.8), Glyphs.INK, _t)
	draw_string(ThemeDB.fallback_font, c + Vector2(-166.0, -3.0), str(orbs), HORIZONTAL_ALIGNMENT_RIGHT, 84.0, 21, Color("dffaff"))
	for i in orbs_total:  # a thin tally under the number
		draw_circle(c + Vector2(-54.0 - (orbs_total - 1 - i) * 3.2, 14.0), 1.2, Color(Glyphs.INK, 0.95 if i < orbs else 0.22))
	var tab := 0.45 + (0.55 * (0.6 + 0.4 * sin(_t * 6.0)) if _nudge > 0.0 else 0.0)
	KeyPrompts.draw_keys(self, c + Vector2(0.0, 66.0), ["Tab"], tab, _t)
	if points > 0:
		var beat := 0.75 + 0.25 * sin(_t * 2.6)
		KeyPrompts.draw_keys(self, c + Vector2(-68.0, 66.0), ["@star#ffdc9e", "T"], beat, _t)
