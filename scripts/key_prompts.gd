class_name KeyPrompts
extends Control
## Wordless controls: key caps and picture signs floating at the place where they are
## needed. Two ways to use it:
##   prompts   a fixed list [Rect2i area in map cells, Vector2 cell to float at, tokens],
##             shown while the slime is in the area;
##   offer()   called every frame for as long as a sign should stay up.
##
## Tokens: a key ("J", "Shift", "Space", "Tab", "up"...), "*J" the same key held and let
## go, ">" then, "@bell" a picture (see Glyphs), "@firefly#63ebff" a coloured one, and
## "=3/6" a bare number.

const ACTIONS := {
	"left": "move_left", "right": "move_right", "up": "move_up", "down": "move_down",
	"Space": "jump", "Shift": "tentacle", "J": "attack",
	"1": "form_normal", "2": "form_elastic", "3": "form_hard",
}
const ARROWS := {"left": Vector2.LEFT, "right": Vector2.RIGHT, "up": Vector2.UP, "down": Vector2.DOWN}
const H := 34.0
const GAP := 7.0
const INK := Color("dffaff")

var prompts: Array = []
var player: Player
var active := true
var _fade: Array[float] = []
var _offers := {}
var _card: Array = []
var _card_left := 0.0
var _card_fade := 0.0
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.resize(prompts.size())
	_fade.fill(0.0)


## Keeps a sign up at a place in the world for this frame.
func offer(id: String, world: Vector3, tokens: Array) -> void:
	var o: Dictionary = _offers.get(id, {"fade": 0.0})
	o.world = world
	o.tokens = tokens
	o.live = true
	_offers[id] = o


## A large sign low in the picture: what the slime has just learned.
func show_card(tokens: Array, seconds: float) -> void:
	_card = tokens
	_card_left = seconds


func _process(delta: float) -> void:
	_t += delta
	if player:
		var c := player._center()
		var cell := Vector2i(floori((c.x - CaveLevel.X0) / CaveLevel.CELL), floori((CaveLevel.Y_TOP - c.y) / CaveLevel.CELL))
		for i in prompts.size():
			var on := active and (prompts[i][0] as Rect2i).has_point(cell)
			_fade[i] = move_toward(_fade[i], 1.0 if on else 0.0, delta * 3.2)
	for id: String in _offers.keys():
		var o: Dictionary = _offers[id]
		o.fade = move_toward(o.fade, 1.0 if o.live and active else 0.0, delta * 3.2)
		if not o.live and o.fade <= 0.0:
			_offers.erase(id)
		o.live = false
	_card_left = maxf(0.0, _card_left - delta)
	_card_fade = move_toward(_card_fade, 1.0 if _card_left > 0.0 else 0.0, delta * 2.6)
	queue_redraw()


func _draw() -> void:
	if player == null:
		return
	for i in prompts.size():
		var at: Vector2 = prompts[i][1]
		_sign(Vector3(CaveLevel.X0 + at.x * CaveLevel.CELL, CaveLevel.Y_TOP - at.y * CaveLevel.CELL, 0.0),
			prompts[i][2], _fade[i], float(i))
	for o: Dictionary in _offers.values():
		_sign(o.world, o.tokens, o.fade, 0.5)
	if _card_fade > 0.0:
		var k := smoothstep(0.0, 1.0, _card_fade)
		var mid := Vector2(size.x * 0.5, size.y * 0.76 + (1.0 - k) * 16.0)
		draw_set_transform(mid, 0.0, Vector2.ONE * 1.7)
		draw_keys(self, Vector2.ZERO, _card, k, _t)
		draw_set_transform(Vector2.ZERO)


func _sign(world: Vector3, tokens: Array, fade: float, phase: float) -> void:
	if fade <= 0.0 or player.camera.is_position_behind(world):
		return
	var p := player.camera.unproject_position(world) + Vector2(0.0, sin(_t * 1.7 + phase) * 3.0 + (1.0 - fade) * 10.0)
	var half := row_width(tokens) * 0.5 + 12.0
	p.x = clampf(p.x, half, maxf(half, size.x - half))
	draw_keys(self, p, tokens, smoothstep(0.0, 1.0, fade), _t)


static func _width(token: String) -> float:
	if token.begins_with("="):
		return ThemeDB.fallback_font.get_string_size(token.trim_prefix("="), HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 6.0
	match token.trim_prefix("*"):
		">": return 12.0
		"Space": return 92.0
		"Shift", "Enter": return 62.0
		"Tab", "Esc": return 50.0
	return H


static func row_width(tokens: Array) -> float:
	var total := -GAP
	for token: String in tokens:
		total += _width(token) + GAP
	return total


## Draws a centred row of tokens on any CanvasItem. `reveal` counts the tokens already
## uncovered, so a row can appear one picture after another.
static func draw_keys(on: CanvasItem, center: Vector2, tokens: Array, alpha: float, t: float, reveal := 99.0) -> void:
	var x := center.x - row_width(tokens) * 0.5
	for i in tokens.size():
		var token: String = tokens[i]
		var w := _width(token)
		var a := alpha * clampf(reveal - i, 0.0, 1.0)
		if a > 0.0:
			_key(on, Rect2(x, center.y - H * 0.5, w, H), token, a, t)
		x += w + GAP


static func _key(on: CanvasItem, box: Rect2, token: String, alpha: float, t: float) -> void:
	var ink := Color(INK, alpha)
	var mid := box.get_center()
	if token == ">":
		on.draw_polyline(PackedVector2Array([mid + Vector2(-3, -6), mid + Vector2(3, 0), mid + Vector2(-3, 6)]), Color(INK, alpha * 0.6), 2.0, true)
		return
	if token.begins_with("@"):
		var part := token.trim_prefix("@").split("#")
		var tint := Color(part[1]) if part.size() > 1 else Glyphs.INK
		on.draw_circle(mid, H * 0.62, Color(0.015, 0.05, 0.08, alpha * 0.55), true, -1.0, true)
		Glyphs.draw(on, part[0], mid, H * 0.42, Color(tint, alpha), t)
		return
	var font := ThemeDB.fallback_font
	if token.begins_with("="):
		on.draw_string_outline(font, Vector2(box.position.x, mid.y + 7.0), token.trim_prefix("="), HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 20, 5, Color(0.015, 0.05, 0.08, alpha * 0.8))
		on.draw_string(font, Vector2(box.position.x, mid.y + 7.0), token.trim_prefix("="), HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 20, ink)
		return
	var hold := token.begins_with("*")
	var key := token.trim_prefix("*")
	var pressed: bool = ACTIONS.has(key) and Input.is_action_pressed(ACTIONS[key])
	# Hold keys show the gesture: press, fill, let go.
	var cycle := fposmod(t, 2.4) / 2.4
	var charge := clampf(cycle / 0.62, 0.0, 1.0) if hold and cycle < 0.7 else 0.0
	if pressed or charge > 0.0:
		box.position.y += 3.0
		mid.y += 3.0
	else:
		# The side of the cap, so it reads as something to press.
		var side := StyleBoxFlat.new()
		side.bg_color = Color(0.10, 0.27, 0.34, alpha * 0.9)
		side.set_corner_radius_all(9)
		on.draw_style_box(side, Rect2(box.position + Vector2(0, 4), box.size))
	var cap := StyleBoxFlat.new()
	cap.bg_color = Color(0.30, 0.80, 0.78, alpha * 0.92) if pressed else Color(0.025, 0.075, 0.11, alpha * 0.86)
	cap.border_color = Color(0.55, 0.95, 1.0, alpha * 0.75)
	cap.set_border_width_all(2)
	cap.set_corner_radius_all(9)
	cap.shadow_color = Color(0.2, 0.8, 0.9, alpha * 0.16)
	cap.shadow_size = 9
	on.draw_style_box(cap, box)
	if charge > 0.0:
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(1.0, 0.80, 0.42, alpha * 0.62)
		fill.set_corner_radius_all(6)
		on.draw_style_box(fill, Rect2(box.position + Vector2(4, 4), Vector2((box.size.x - 8.0) * charge, box.size.y - 8.0)))
	if pressed:
		ink = Color(0.02, 0.10, 0.13, alpha)
	if ARROWS.has(key):
		var d: Vector2 = ARROWS[key]
		var n := d.orthogonal()
		on.draw_colored_polygon(PackedVector2Array([mid + d * 8.0, mid - d * 5.0 + n * 7.5, mid - d * 5.0 - n * 7.5]), ink)
	elif key == "Space":
		on.draw_polyline(PackedVector2Array([mid + Vector2(-22, -3), mid + Vector2(-22, 5), mid + Vector2(22, 5), mid + Vector2(22, -3)]), ink, 2.5, true)
	elif key == "Shift":
		on.draw_polyline(PackedVector2Array([mid + Vector2(0, -10), mid + Vector2(10, 0), mid + Vector2(5, 0), mid + Vector2(5, 9),
			mid + Vector2(-5, 9), mid + Vector2(-5, 0), mid + Vector2(-10, 0), mid + Vector2(0, -10)]), ink, 2.2, true)
	elif key == "Enter":
		on.draw_polyline(PackedVector2Array([mid + Vector2(12, -8), mid + Vector2(12, 3), mid + Vector2(-10, 3)]), ink, 2.4, true)
		on.draw_colored_polygon(PackedVector2Array([mid + Vector2(-15, 3), mid + Vector2(-6, -3), mid + Vector2(-6, 9)]), ink)
	else:
		on.draw_string(font, Vector2(box.position.x, mid.y + 7.0), key, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 17 if key.length() > 1 else 19, ink)
