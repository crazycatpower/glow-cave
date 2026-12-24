class_name PageBack
extends ColorRect
## The painted cave behind the title, the story pages and the talent tree. It lies
## behind whatever its parent draws.

var zone := "crossroads"
var _weights := Vector4(1, 0, 0, 0)
var _moods := Vector2.ZERO
var _fresh := true


static func put_behind(page: Control, where: String, light := 0.62) -> PageBack:
	var back := PageBack.new()
	back.zone = where
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/page_vista.gdshader")
	mat.set_shader_parameter("vistas", preload("res://materials/spring_vistas.png"))
	mat.set_shader_parameter("light", light)
	back.material = mat
	back.show_behind_parent = true
	back.mouse_filter = MOUSE_FILTER_IGNORE
	page.add_child(back)
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return back


func put(id: String, value: Variant) -> void:
	(material as ShaderMaterial).set_shader_parameter(id, value)


func _process(delta: float) -> void:
	var view: Array = CaveBackdrop.vista_of(zone)
	var k := 1.0 if _fresh else 1.0 - exp(-3.0 * delta)
	_fresh = false
	_weights = _weights.lerp(view[0], k)
	_moods = _moods.lerp(view[1], k)
	put("biomes", _weights)
	put("moods", _moods)


## One of the cave's old swimmers glides across the painting, over the still water at `pool`.
func swim(which: int, from: Vector2, toward: float, seconds: float, wide: float, hue: Color, pool: float) -> void:
	for mirrored: bool in [false, true]:
		var body := ColorRect.new()
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/spirit_page.gdshader")
		mat.set_shader_parameter("kind", which)
		mat.set_shader_parameter("hue", Vector3(hue.r, hue.g, hue.b))
		mat.set_shader_parameter("mirrored", mirrored)
		mat.set_shader_parameter("strength", 0.22 if mirrored else 1.0)
		mat.set_shader_parameter("show", 0.0)
		body.material = mat
		body.mouse_filter = MOUSE_FILTER_IGNORE
		body.size = Vector2(wide, wide * 0.5)
		body.pivot_offset = body.size * 0.5
		body.scale.x = toward
		add_child(body)
		body.create_tween().tween_method(func(k: float) -> void:
			var at := from + Vector2(k * seconds * wide * 0.115 * toward, wide * 0.035 * sin(k * 9.0 + from.x))
			body.position = Vector2(at.x, 2.0 * pool - at.y if mirrored else at.y) - body.size * 0.5
			mat.set_shader_parameter("show", smoothstep(0.0, 0.2, k) * (1.0 - smoothstep(0.8, 1.0, k))), 0.0, 1.0, seconds) \
			.finished.connect(body.queue_free)


## The giant of the cave crosses the world outside, all its lamps burning.
func giant(toward: float, seconds: float, high: float) -> void:
	create_tween().tween_method(func(k: float) -> void:
		var there := smoothstep(0.0, 0.10, k) * (1.0 - smoothstep(0.90, 1.0, k))
		put("giant_at", Vector4(0.5 + lerpf(-1.0, 1.0, k) * toward, high - 0.03 * sin(k * PI), toward, 0.95 * there))
		var wink := (k - 0.40) * seconds
		put("giant_lid", smoothstep(0.0, 0.5, wink) * (1.0 - smoothstep(0.8, 1.5, wink))), 0.0, 1.0, seconds)


## A round light without rings: bright heart, long soft edge. `r` is the heart's radius.
static func glow(on: CanvasItem, p: Vector2, r: float, col: Color, a := 1.0) -> void:
	var reach := r * 5.6
	on.draw_texture_rect(_halo(), Rect2(p - Vector2.ONE * reach, Vector2.ONE * reach * 2.0), false, Color(col, a))


static var _halo_texture: GradientTexture2D

static func _halo() -> GradientTexture2D:
	if _halo_texture == null:
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.13, 0.20, 0.27, 0.45, 0.70, 1.0])
		fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.62), Color(1, 1, 1, 0.34),
			Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.04), Color(1, 1, 1, 0)])
		_halo_texture = GradientTexture2D.new()
		_halo_texture.gradient = fade
		_halo_texture.fill = GradientTexture2D.FILL_RADIAL
		_halo_texture.fill_from = Vector2(0.5, 0.5)
		_halo_texture.fill_to = Vector2(1.0, 0.5)
		_halo_texture.width = 256
		_halo_texture.height = 256
	return _halo_texture


## The slime as it is in the cave: a soft green cube of jelly with a light inside.
## `awake` opens its eyes, `up` raises them.
static func slime(on: CanvasItem, p: Vector2, r: float, awake := 1.0, up := 0.3) -> void:
	glow(on, p, r * 0.75, Color(0.36, 0.95, 0.66), 0.34)
	var now := Time.get_ticks_msec() * 0.001
	var breath := Vector2(1.0 + 0.012 * sin(now * 2.1), 1.0 - 0.012 * sin(now * 2.1))
	var box := Vector2.ONE * r * 1.2 * breath
	on.draw_texture_rect(_jelly(), Rect2(p - box + Vector2(0.0, r - r * breath.y), box * 2.0), false)
	# Bubbles on their way up.
	for i in 5:
		var h := fposmod(sin(i * 91.7) * 43.7, 1.0)
		var life := fposmod(now * (0.09 + 0.07 * h) + h * 7.0, 1.0)
		var b := p + Vector2((fposmod(h * 17.3, 1.0) - 0.5) * 1.3 + 0.05 * sin(now * 1.7 + i), 0.72 - 1.40 * life) * r
		on.draw_arc(b, r * (0.035 + 0.045 * h), 0.0, TAU, 12, Color(0.85, 1.0, 0.88, 0.55 * sin(life * PI)), maxf(0.8, r * 0.022), true)
	for side: float in [-1.0, 1.0]:
		var e := p + Vector2(side * 0.27, 0.12 - up * 0.28) * r
		var open := maxf(0.10, awake)
		on.draw_set_transform(e, 0.0, Vector2(0.62, open))
		on.draw_circle(Vector2.ZERO, r * 0.27, Color(0.95, 1.0, 0.97), true, -1.0, true)
		if awake > 0.3:
			on.draw_set_transform(e + Vector2(-side * 0.03, -up * 0.04) * r, 0.0, Vector2(0.60, open))
			on.draw_circle(Vector2.ZERO, r * 0.18, Color(0.02, 0.05, 0.06), true, -1.0, true)
			on.draw_set_transform(e + Vector2(-0.03, -0.09) * r)
			on.draw_circle(Vector2.ZERO, r * 0.045, Color.WHITE, true, -1.0, true)
		on.draw_set_transform(Vector2.ZERO)


static var _ink_texture: GradientTexture2D

## A pool of dark with no edge to write on, `half` its reach to the sides.
static func ink(on: CanvasItem, mid: Vector2, half: Vector2, a := 0.85) -> void:
	if _ink_texture == null:
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.42, 0.60, 0.80, 1.0])
		fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.94), Color(1, 1, 1, 0.66), Color(1, 1, 1, 0.20), Color(1, 1, 1, 0)])
		_ink_texture = GradientTexture2D.new()
		_ink_texture.gradient = fade
		_ink_texture.fill = GradientTexture2D.FILL_RADIAL
		_ink_texture.fill_from = Vector2(0.5, 0.5)
		_ink_texture.fill_to = Vector2(1.0, 0.5)
		_ink_texture.width = 256
		_ink_texture.height = 256
	on.draw_texture_rect(_ink_texture, Rect2(mid - half, half * 2.0), false, Color(0.004, 0.022, 0.034, a))


## A flower seen from above with something written in its middle: open when `full` is 1.
static func flower(on: CanvasItem, p: Vector2, r: float, petals: int, col: Color, full: float, t: float) -> void:
	for ring in 2:
		for i in petals:
			var dir := Vector2.from_angle(TAU * (i + 0.5 * ring) / petals - PI * 0.5 + 0.03 * sin(t * 0.8 + ring))
			var long := r * lerpf(0.62, 1.0 - 0.18 * ring, full) * (1.0 + 0.02 * sin(t * 1.7 + i))
			OrbPips.petal(on, p + dir * r * 0.42, dir, long * 0.62, r * 0.17, Color(col, lerpf(0.02, 0.17, full)), Color(col, lerpf(0.20, 0.62, full) * (1.0 - 0.35 * ring)), 1.3)


static var _jelly_texture: ImageTexture

## The body, painted once: lamp in the middle, darker skin, bright thin edge, wet shine.
static func _jelly() -> ImageTexture:
	if _jelly_texture == null:
		var n := 176
		var img := Image.create(n, n, true, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var q := Vector2(x + 0.5, y + 0.5) / n * 2.4 - Vector2(1.2, 1.2)
				var v := pow(pow(absf(q.x / (1.0 + 0.04 * q.y)), 4.6) + pow(absf(q.y / 0.97), 4.6), 1.0 / 4.6)
				var body := smoothstep(1.012, 0.985, v)
				if body <= 0.0:
					img.set_pixel(x, y, Color(0.4, 0.9, 0.6, 0.0))
					continue
				var lamp := exp(-(q - Vector2(0.0, 0.08)).length_squared() * 2.1)
				var c := Color(0.055, 0.27, 0.17).lerp(Color(0.13, 0.52, 0.30), smoothstep(0.9, -0.9, q.y))
				c = c.lerp(Color(0.52, 0.95, 0.52), lamp * 0.72)
				var rim := smoothstep(0.80, 0.99, v)
				c = c.lerp(Color(0.55, 1.0, 0.76), rim * rim * (0.62 - 0.30 * q.y))
				# Light through the jelly gathers low on the far side; a wet shine sits high on the near one.
				c = c.lerp(Color(0.66, 1.0, 0.62), 0.30 * exp(-(q - Vector2(0.38, 0.60)).length_squared() * 7.0))
				var s := (q - Vector2(-0.46, -0.70)) * Vector2(1.0, 3.6)
				c = c.lerp(Color.WHITE, 0.72 * smoothstep(0.42, 0.10, s.length()))
				c.a = body * lerpf(0.84, 0.97, maxf(rim, lamp))
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		_jelly_texture = ImageTexture.create_from_image(img)
	return _jelly_texture


## The name of the game: letters of light that wake one after another, a slow gleam
## passing over them, and a thread of light with a drop in the middle underneath.
static func crest(on: CanvasItem, mid: Vector2, text: String, px: int, col: Color, t: float) -> void:
	var font := ThemeDB.fallback_font
	var gap := px * 1.42
	var left := mid.x - gap * (text.length() - 1) * 0.5
	for i in text.length():
		var wake := smoothstep(0.0, 1.0, (t - 0.25 - i * 0.22) / 0.9)
		if wake <= 0.0:
			continue
		var gleam := pow(maxf(0.0, sin(t * 0.8 - i * 0.55)), 8.0)
		var flash := (1.0 - wake) * 1.2 + gleam * 0.45
		var w := font.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var at := Vector2(left + i * gap - w * 0.5, mid.y + (1.0 - wake) * 14.0)
		glow(on, at + Vector2(w * 0.5, -px * 0.36), px * 0.42, col, (0.16 + 0.22 * flash) * wake)
		on.draw_string_outline(font, at, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, 16, Color(0.01, 0.04, 0.06, 0.20 * wake))
		on.draw_string_outline(font, at, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, Color(col.r * 0.55, col.g * 0.42, col.b * 0.25, 0.55 * wake))
		on.draw_string(font, at, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(col.lerp(Color.WHITE, clampf(0.12 + flash, 0.0, 0.9)), wake))
	var line := smoothstep(0.9, 2.0, t)
	if line > 0.0:
		var y := mid.y + px * 0.46
		for side: float in [-1.0, 1.0]:
			var far := gap * text.length() * 0.62 * line
			on.draw_polyline_colors(PackedVector2Array([Vector2(mid.x + side * 16.0, y), Vector2(mid.x + side * far, y)]),
				PackedColorArray([Color(col, 0.65 * line), Color(col, 0.0)]), 1.6, true)
		glow(on, Vector2(mid.x, y), 3.4, col, 0.8 * line)
		on.draw_colored_polygon(PackedVector2Array([Vector2(mid.x, y - 7), Vector2(mid.x + 4.5, y + 1), Vector2(mid.x, y + 5), Vector2(mid.x - 4.5, y + 1)]), Color(col, line))


## Words that stay readable on the painting without a box around them.
static func words(on: CanvasItem, y: float, width: float, text: String, px: int, col: Color) -> void:
	var font := ThemeDB.fallback_font
	on.draw_string_outline(font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, width, px, 14, Color(0.01, 0.04, 0.06, 0.16 * col.a))
	on.draw_string_outline(font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, width, px, 7, Color(0.01, 0.04, 0.06, 0.35 * col.a))
	on.draw_string(font, Vector2(0.0, y), text, HORIZONTAL_ALIGNMENT_CENTER, width, px, col)
